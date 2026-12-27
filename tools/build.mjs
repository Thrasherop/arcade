#!/usr/bin/env node
// Assembles the finished site into dist/. Needs Node 20+ and tar; nothing to install.
//   node tools/build.mjs            everything, compressed (what the image uses)
//   node tools/build.mjs --fast     skip compression, for quick local changes
import fs from 'node:fs'; import path from 'node:path'; import zlib from 'node:zlib';
import { createHash } from 'node:crypto'; import { fileURLToPath } from 'node:url';
import { resolveImage, extractImage } from './registry.mjs';
import { zipDir } from './zip.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DIST = path.join(ROOT, 'dist'), CACHE = path.join(ROOT, '.cache');
const FAST = process.argv.includes('--fast');
const R = (...p) => path.join(ROOT, ...p), D = (...p) => path.join(DIST, ...p);
const json = (f) => JSON.parse(fs.readFileSync(f, 'utf8'));
const sha = (b) => createHash('sha256').update(b).digest('hex');
const problems = [], notes = [];

const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);

function checkManifest(m, id) {
  const bad = (s) => problems.push(`${id}: arcade.json: ${s}`);
  if (m.id !== id) bad(`id is "${m.id}" but games.json says "${id}"`);
  if (!/^[a-z0-9][a-z0-9-]{1,40}$/.test(id)) bad('id must be lowercase letters, digits and dashes');
  for (const k of ['title', 'tagline', 'engine', 'cover']) if (typeof m[k] !== 'string' || !m[k]) bad(`"${k}" is missing`);
  if (!['light', 'medium', 'heavy'].includes(m.weight)) bad('"weight" must be light, medium or heavy');
  if (typeof m.phone !== 'boolean') bad('"phone" must be true or false');
}

// Every Godot game of the same version ships an identical ~40 MB engine. Keep one copy at
// engine/<hash>/, so a visitor downloads it once however many games they open.
function shareGodotEngine(dir, html, id) {
  const m = /const GODOT_CONFIG = (\{.*?\});/s.exec(html);
  if (!m) return { html };
  const cfg = JSON.parse(m[1]), exe = cfg.executable, own = ['.js', '.wasm', '.audio.worklet.js', '.audio.position.worklet.js'];
  if (/[/\\]/.test(exe) || !own.slice(0, 2).every((x) => fs.existsSync(path.join(dir, exe + x)))) return { html };
  const hash = sha(Buffer.concat(own.map((x) => path.join(dir, exe + x)).filter(fs.existsSync).map((f) => fs.readFileSync(f)))).slice(0, 12);
  const to = D('engine', hash); fs.mkdirSync(to, { recursive: true });
  for (const x of own) for (const z of ['', '.br', '.gz']) {
    const f = path.join(dir, exe + x + z); if (!fs.existsSync(f)) continue;
    const t = path.join(to, 'godot' + x + z); if (!fs.existsSync(t)) fs.copyFileSync(f, t); fs.rmSync(f);
  }
  const base = `../../engine/${hash}/godot`, sizes = {};
  for (const [k, v] of Object.entries(cfg.fileSizes ?? {})) sizes[k === exe + '.wasm' ? base + '.wasm' : k] = v;
  Object.assign(cfg, { executable: base, mainPack: cfg.mainPack ?? exe + '.pck', fileSizes: sizes });
  // onExit makes a game's own Quit button return to the arcade instead of leaving a dead screen.
  html = html.replace(m[0], () => `const GODOT_CONFIG = Object.assign(${JSON.stringify(cfg)}, { onExit: () => window.roomkit && window.roomkit.leave() });`)
    .replace(`src="${exe}.js"`, `src="${base}.js"`);
  if (cfg.ensureCrossOriginIsolationHeaders && /GODOT_THREADS_ENABLED = true/.test(html)) problems.push(`${id}: exported with threads. Turn off "Thread Support" in the Web export (see docs/MAKE-A-GAME.md).`);
  return { html, engine: hash };
}

// Python games all use one copy of Python (Pyodide) plus our OpenGL layer, in engine/python-<hash>/.
let pythonDir = null;
async function pythonRuntime() {
  if (pythonDir) return pythonDir;
  const rt = json(R('runtimes/python/runtime.json')), cache = path.join(CACHE, 'pyodide'); fs.mkdirSync(cache, { recursive: true });
  const layer = zipDir(R('runtimes/python'), (f) => f.endsWith('.py') && !f.includes('__pycache__'));
  const name = `python-${sha(JSON.stringify(rt.files) + sha(layer)).slice(0, 12)}`, to = D('engine', name); fs.mkdirSync(to, { recursive: true });
  for (const [f, want] of Object.entries(rt.files)) {
    const c = path.join(cache, want);
    if (!fs.existsSync(c)) {
      const r = await fetch(rt.from + f); if (!r.ok) throw new Error(`Pyodide ${f}: ${r.status}`);
      const b = Buffer.from(await r.arrayBuffer()); if (sha(b) !== want) throw new Error(`Pyodide ${f}: wrong hash, not using it`);
      fs.writeFileSync(c, b);
    }
    fs.copyFileSync(c, path.join(to, f));
  }
  fs.writeFileSync(path.join(to, 'arcade.zip'), layer);
  return (pythonDir = name);
}

async function addGame(g, local) {
  const work = path.join(CACHE, 'work', g.id); fs.rmSync(work, { recursive: true, force: true });
  let src, build = null;
  if (local[g.id]) { src = R(local[g.id]); notes.push(`${g.id}: using the local folder from games.local.json`); }
  else if (/^\.\.?\//.test(g.from)) src = R(g.from);
  else {
    const img = await resolveImage(g.from); build = img.digest;
    src = await extractImage(img, g.path ?? '/srv', work, path.join(CACHE, 'layers'));
  }
  const files = walk(src).map((f) => path.relative(src, f)).filter((f) => !/(^|[\\/])(\.git|node_modules)([\\/]|$)|^Dockerfile$|\.import$/.test(f));
  if (!files.includes('index.html')) throw new Error(`${g.id}: no index.html`);
  const out = D('play', g.id);
  for (const f of files) { fs.mkdirSync(path.dirname(path.join(out, f)), { recursive: true }); fs.copyFileSync(path.join(src, f), path.join(out, f)); }
  if (g.manifest) for (const f of fs.readdirSync(R(g.manifest))) if (!fs.existsSync(path.join(out, f))) fs.copyFileSync(R(g.manifest, f), path.join(out, f));
  if (!fs.existsSync(path.join(out, 'arcade.json'))) throw new Error(`${g.id}: no arcade.json in the game or in manifests/`);
  const m = json(path.join(out, 'arcade.json')); checkManifest(m, g.id);
  if (m.cover && !fs.existsSync(path.join(out, m.cover))) problems.push(`${g.id}: cover "${m.cover}" is missing`);

  const page = path.join(out, 'index.html'); let html = fs.readFileSync(page, 'utf8');
  for (const [, u] of html.matchAll(/(?:src|href)="(\/[^/"][^"]*)"/g)) problems.push(`${g.id}: index.html uses the absolute path ${u}; use a relative one`);
  const r = shareGodotEngine(out, html, g.id); html = r.html;
  if (html.includes('../../engine/python/')) { r.engine = await pythonRuntime(); html = html.replaceAll('../../engine/python/', `../../engine/${r.engine}/`); }
  html = html.replace(/<head[^>]*>/i, (h) => `${h}\n<script src="../../kit/game.js" data-game="${g.id}"></script>`);
  if (!html.includes('kit/game.js')) problems.push(`${g.id}: index.html has no <head>`);
  fs.writeFileSync(page, html); for (const z of ['.br', '.gz']) fs.rmSync(page + z, { force: true });
  const bytes = walk(out).filter((f) => !/\.(br|gz)$/.test(f)).reduce((n, f) => n + fs.statSync(f).size, 0);
  return { id: g.id, title: m.title, tagline: m.tagline, engine: m.engine, controls: m.controls ?? [], phone: m.phone, weight: m.weight,
    live: !!m.live, note: m.note ?? null, colors: m.colors ?? ['#222233', '#ff4fd8'], url: `play/${g.id}/`, cover: `play/${g.id}/${m.cover}`,
    compare: g.compare ?? null, ...(g.showpiece ? { showpiece: true } : {}), build, engineId: r.engine ?? null, bytes, keys: m.keys ?? null, about: m.about ?? null, files: files.filter((f) => /[.](pck|zip)$/.test(f)).map((f) => `play/${g.id}/${f.replaceAll('\\', '/')}`) };
}

function compareData(games) {
  const file = R('compare/entries.json'); if (!fs.existsSync(file)) return null;
  const { entries, source } = json(file), extra = json(R('compare/extra.json')), prompts = json(R('compare/prompts.json')).prompts;
  const byEntry = new Map(games.filter((g) => g.compare).map((g) => [g.compare, g]));
  for (const id of [...byEntry.keys(), ...Object.keys(extra.entries)]) if (!entries.some((e) => e.id === id)) notes.push(`compare: "${id}" is not in compare/entries.json yet, so it has no comparison card (import the newer metadata.json)`);
  const list = entries.map((e) => {
    const g = byEntry.get(e.id), x = extra.entries[e.id] ?? {};
    const shot = ['webp', 'png', 'jpg'].map((t) => `shots/${e.id}.${t}`).find((f) => fs.existsSync(R('compare', f)));
    if (!extra.entries[e.id]) notes.push(`compare: ${e.id} has no line in compare/extra.json yet (fine, it just has no note)`);
    return { ...e, ...x, play: g?.url ?? null, title: g?.title ?? e.name, cover: g?.cover ?? (shot ? `compare/${shot}` : null) };
  });
  if (fs.existsSync(R('compare/shots'))) fs.cpSync(R('compare/shots'), D('compare/shots'), { recursive: true });
  return { source, prompts, entries: list };
}

const PACK = /\.(wasm|js|mjs|html|css|json|svg|pck|txt|webmanifest|py|glsl|data)$/;
function compress(file) {
  const raw = fs.readFileSync(file); if (raw.length < 900) return;
  for (const [ext, name, fn] of [
    ['.br', 'br', () => zlib.brotliCompressSync(raw, { params: { [zlib.constants.BROTLI_PARAM_QUALITY]: 11, [zlib.constants.BROTLI_PARAM_LGWIN]: 24, [zlib.constants.BROTLI_PARAM_SIZE_HINT]: raw.length } })],
    ['.gz', 'gz', () => zlib.gzipSync(raw, { level: 9 })]]) {
    if (fs.existsSync(file + ext)) continue;
    const c = path.join(CACHE, name, sha(raw)); fs.mkdirSync(path.dirname(c), { recursive: true });
    if (!fs.existsSync(c)) fs.writeFileSync(c, fn());
    if (fs.statSync(c).size < raw.length * 0.95) fs.copyFileSync(c, file + ext);
  }
}

// Caddy's ETag is made from size + modified time. Deriving the time from the content means an unchanged
// file keeps its ETag across rebuilds (visitors get a 304), and a changed one always gets a new ETag.
function stampTimes(files) {
  for (const f of files) {
    const h = parseInt(sha(fs.readFileSync(f)).slice(0, 7), 16);   // up to 8.5 years of seconds
    const t = 1500000000 + h; fs.utimesSync(f, t, t);
  }
}

const t0 = Date.now();
fs.rmSync(DIST, { recursive: true, force: true }); fs.mkdirSync(DIST, { recursive: true });
fs.cpSync(R('site'), DIST, { recursive: true });
const local = fs.existsSync(R('games.local.json')) && !process.argv.includes('--no-local') ? json(R('games.local.json')) : {};
const games = [];
for (const g of json(R('games.json')).games) {
  try { games.push(await addGame(g, local)); console.log(`  + ${g.id}`); }
  catch (e) { fs.rmSync(D('play', g.id), { recursive: true, force: true }); if (g.optional) notes.push(`${g.id}: left out (${e.message})`); else problems.push(e.message); }
}
if (games.filter((g) => g.showpiece).length > 1) problems.push('games.json: only one game can be the showpiece');
const room = R('room/build'), kit = fs.readFileSync(R('site/kit/VERSION'), 'utf8').trim();
if (fs.readFileSync(R('room/kit/VERSION'), 'utf8').trim() !== kit) problems.push('site/kit and room/kit are different versions: run sync.mjs in the room kit');
if (fs.existsSync(path.join(room, 'index.html'))) {
  fs.cpSync(room, D('room'), { recursive: true, filter: (f) => !f.endsWith('.import') });
  // The room sits one level down, so give the engine sharing step the same depth as a game by moving it to play-level paths.
  const page = D('room/index.html'); const r = shareGodotEngine(D('room'), fs.readFileSync(page, 'utf8'), 'room');
  fs.writeFileSync(page, r.html.replaceAll('../../engine/', '../engine/'));
  // What another place (the mall) needs to put this room behind one of its doors.
  fs.writeFileSync(D('room.json'), JSON.stringify({ kit, godot: '4.7.2', engine: r.engine, pack: 'room/arcade.pck', packBytes: fs.statSync(D('room/arcade.pck')).size, script: 'res://arcade/arcade.gd', data: 'catalog.json', stations: 'stations.json' }));
} else notes.push('room/build is missing, so only the plain menu is included (run tools/build-room)');
// site.local.json (not committed) can point the door somewhere else while trying things on this computer.
// One page of facts per screen, for the information panel. Prompts and transcripts appear only when they are approved in
// compare/transcripts.json, or, on this computer only, from the folder named in games.local.json as ":transcripts".
const CONTROL = { keyboard: 'keyboard', mouse: 'mouse', touch: 'touch', gamepad: 'gamepad' };
function stations(games, compare) {
  const rules = json(R('compare/transcripts.json')), drafts = local[':transcripts'] ? R(local[':transcripts']) : null, out = {};
  const published = (id, ext, dir) => { const f = R('compare', dir, id + ext), draft = drafts && path.join(drafts, id + ext); const from = rules.approved.includes(id) && fs.existsSync(f) ? f : draft && fs.existsSync(draft) ? draft : null; if (!from) return null; fs.mkdirSync(D('compare', dir), { recursive: true }); fs.copyFileSync(from, D('compare', dir, id + ext)); return { url: `compare/${dir}/${id}${ext}`, draft: from === draft }; };
  const facts = (e) => [['Model', e.model], ['Reasoning', e.reasoning ?? 'not recorded'], ['Made with', e.tool], ['Date', e.date], ['Messages sent', e.messages], ['Messages until it started', e.messages_to_start], ['Work time', e.work_seconds], ['Thinking', e.think_seconds], ['Lines of code', e.lines], ['Commands and edits', e.tool_calls]].filter(([, v]) => v != null && v !== '');
  const how = (g) => g?.keys ?? (g ? [['Plays with', g.controls.map((c) => CONTROL[c] ?? c).join(', ')]] : null);
  for (const e of compare?.entries ?? []) {
    const g = games.find((x) => x.compare === e.id), p = compare.prompts.find((x) => x.id === e.prompt), pr = published(e.id, '.txt', 'prompts'), tr = published(e.id, '.json', 'transcripts');
    out[g ? g.id : 'entry:' + e.id] = { id: g?.id ?? 'entry:' + e.id, title: e.title, url: g?.url ?? null, cover: e.cover, warm: g?.files, about: { title: e.title, sub: e.model, model: e.model, picture: e.cover, text: g?.tagline ?? null, notes: [e.note, e.web_note, e.variant && `This is the ${e.variant}.`, p && `The job was “${p.title}”. ${p.about}`].filter(Boolean), facts: facts(e), controls: how(g), prompt: pr?.url, transcript: tr?.url, unreviewed: !!(pr?.draft || tr?.draft), links: [{ label: 'Compare with other models', url: `compare/#entry=${e.id}` }] } };
  }
  for (const g of games) out[g.id] ??= { id: g.id, title: g.title, url: g.url, cover: g.cover, warm: g.files, about: { title: g.title, picture: g.cover, text: g.tagline, notes: [...(g.about ?? []), g.note].filter(Boolean), controls: how(g) } };
  return out;
}
const site = { ...json(R('site.json')), ...(!process.argv.includes('--no-local') && fs.existsSync(R('site.local.json')) ? json(R('site.local.json')) : {}) };
if (site.door?.url && !(site.door.url.startsWith("https://") || site.door.url.startsWith("http://localhost"))) problems.push("site.json: the address of the door must start with https://");
const cmp = compareData(games);
fs.writeFileSync(D('catalog.json'), JSON.stringify({ ...site, room: fs.existsSync(D('room/index.html')), games, compare: cmp }));
fs.writeFileSync(D('stations.json'), JSON.stringify(stations(games, cmp)));
if (!FAST) for (const f of walk(DIST)) if (PACK.test(f)) compress(f);
stampTimes(walk(DIST));
for (const n of notes) console.log('  note: ' + n);
if (problems.length) { console.error('\nProblems:\n' + problems.map((p) => '  - ' + p).join('\n')); process.exit(1); }
const size = walk(DIST).reduce((n, f) => n + fs.statSync(f).size, 0);
console.log(`Built ${games.length} games into dist/ (${(size / 1e6).toFixed(0)} MB on disk) in ${((Date.now() - t0) / 1000).toFixed(0)} s`);
