#!/usr/bin/env node
// Assembles the finished site into dist/. Needs Node 20+ and tar, and the room kit (npm ci).
//   node tools/build.mjs            everything, compressed (what the image uses)
//   node tools/build.mjs --fast     skip compression, for quick local changes
import fs from 'node:fs'; import path from 'node:path'; import zlib from 'node:zlib';
import { createHash } from 'node:crypto'; import { fileURLToPath } from 'node:url'; import { execFileSync } from 'node:child_process';
import { resolveImage, extractImage } from './registry.mjs';
import { zipDir } from './zip.mjs';
import { readCabinet, cabinetInfo } from './cabinet.mjs';
import { placeGames } from './layout.mjs';

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const DIST = path.join(ROOT, 'dist'), CACHE = path.join(ROOT, '.cache');
const FAST = process.argv.includes('--fast');
const R = (...p) => path.join(ROOT, ...p), D = (...p) => path.join(DIST, ...p);
const json = (f) => JSON.parse(fs.readFileSync(f, 'utf8'));
const sha = (b) => createHash('sha256').update(b).digest('hex');
const problems = [], notes = [], SCORES = json(R('scores.json')).games;

const walk = (d) => fs.readdirSync(d, { withFileTypes: true }).flatMap((e) => e.isDirectory() ? walk(path.join(d, e.name)) : [path.join(d, e.name)]);

function checkManifest(m, id) {
  const bad = (s) => problems.push(`${id}: arcade.json: ${s}`), web = m.delivery === 'web';
  if (m.id !== id) bad(`id is "${m.id}", expected "${id}"`);
  if (!/^[a-z0-9][a-z0-9-]{1,40}$/.test(id)) bad('id must be lowercase letters, digits and dashes');
  for (const k of web ? ['title', 'tagline', 'engine', 'cover'] : ['title']) if (typeof m[k] !== 'string' || !m[k]) bad(`"${k}" is missing`);
  if (web && !['light', 'medium', 'heavy'].includes(m.weight)) bad('"weight" must be light, medium or heavy');
  if (web && typeof m.phone !== 'boolean') bad('"phone" must be true or false');
  if (m.link && !/^https:\/\//.test(m.link.url ?? '')) bad('"link" must start with https://');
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
  const layer = zipDir(R('runtimes/python'), (f) => /\.(py|ttf)$/.test(f) && !f.includes('__pycache__'));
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

const size = (f) => { const n = fs.statSync(D(f)).size; return n < 1e6 ? `${Math.ceil(n / 1000)} kB` : `${(n / 1e6).toFixed(1)} MB`; };
// The page around a Python game: the game brings game.zip, the arcade brings Python.
function pythonPage(m) {
  const esc = (s) => s.replace(/[&<]/g, (c) => ({ '&': '&amp;', '<': '&lt;' })[c]);
  return fs.readFileSync(R('runtimes/python/index.html'), 'utf8').replaceAll('__TITLE__', () => esc(m.title)).replaceAll('__RUNTIME__/', '../../engine/python/')
    .replace('__GL2__', String(!!m.python?.gl2)).replace('__SCORE__', JSON.stringify(SCORES[m.id]?.file ?? null)).replace('__ID__', JSON.stringify(m.id)).replace('__PACKAGES__', JSON.stringify(['numpy', 'pygame-ce'])).replace('__ARGS__', () => `${JSON.stringify(m.python?.main ?? 'main.py').replaceAll('"', "'")}, ${JSON.stringify(m.python?.args ?? [])}`);
}

// One line of games.json: a release of a single game or of a whole comparison group. Both hold release.json and a folder per game.
async function addRelease(r, local) {
  const name = r.from.split('/').pop(), work = path.join(CACHE, 'work', name); fs.rmSync(work, { recursive: true, force: true }); let src, build = null;
  if (!/^(\d+\.\d+\.\d+|latest)$/.test(r.version ?? '') || (r.version === 'latest' && !r.digest)) throw new Error(`${r.from}: games.json must name an exact version, like "1.2.0"`);
  if (local[r.from]) {        // a folder of releases (then the listed version is used), or one build that isn't released yet
    const dir = R(local[r.from]), one = path.join(dir, r.version); src = fs.existsSync(one) ? one : dir;
    if (!fs.existsSync(path.join(src, 'release.json'))) throw new Error(`${r.from}: ${local[r.from]} has neither ${r.version}/ nor a release.json`);
    notes.push(`${name}: from the folder in games.local.json`);
  } else { const img = await resolveImage(`${r.from}:${r.version}${r.digest ? '@' + r.digest : ''}`); build = img.digest; src = await extractImage(img, '/srv', work, path.join(CACHE, 'layers')); }
  if (r.manifest) {           // made before the templates: only web files, described by a folder in this repo
    const m = json(R(r.manifest, 'arcade.json')); for (const f of fs.readdirSync(R(r.manifest))) if (!fs.existsSync(path.join(src, f))) fs.copyFileSync(R(r.manifest, f), path.join(src, f));
    return { games: [await addGame(src, m.id, r, { build, version: r.version })], prompts: [] };
  }
  const rel = json(path.join(src, 'release.json')); if (rel.format !== 1) throw new Error(`${name}: this release has format ${rel.format}, which this arcade doesn't know`);
  if (rel.version !== r.version) { if (!local[r.from]) throw new Error(`${name}: games.json says ${r.version} but the release says ${rel.version}`); notes.push(`${name}: using the unreleased build of ${rel.version}`); }
  const group = rel.kind === 'comparison' ? rel.id : null, games = [], prompts = (rel.prompts ?? []).map((p) => ({ ...p, id: `${group}.${p.id}`, group: rel.title, text: p.text ? `compare/${group}/${p.text}` : null }));
  for (const id of rel.games) { if (!/^[a-z0-9-]+$/.test(id)) throw new Error(`${name}: bad game id`); games.push(await addGame(path.join(src, id), id, r, { build, version: rel.version, group })); }
  if (fs.existsSync(path.join(src, 'prompts'))) fs.cpSync(path.join(src, 'prompts'), D('compare', group, 'prompts'), { recursive: true });
  return { games, prompts };
}

async function addGame(src, id, r, { build, version, group = null }) {
  const files = walk(src).map((f) => path.relative(src, f)).filter((f) => !/(^|[\\/])(\.git|node_modules)([\\/]|$)|^Dockerfile$|\.import$/.test(f)), out = D('play', id);
  if (fs.existsSync(out)) throw new Error(`two games are called "${id}"`);
  for (const f of files) { if (f === 'transcript.json') continue; fs.mkdirSync(path.dirname(path.join(out, f)), { recursive: true }); fs.copyFileSync(path.join(src, f), path.join(out, f)); }
  // A conversation leaves the release only when a person has read it and its id is in compare/transcripts.json.
  let transcript = null; if (files.includes('transcript.json')) { if (approved.includes(id)) { fs.mkdirSync(D('compare', 'transcripts'), { recursive: true }); transcript = `compare/transcripts/${id}.json`; fs.copyFileSync(path.join(src, 'transcript.json'), D(transcript)); } else notes.push(`${id}: its transcript is left out until compare/transcripts.json approves it`); }
  const m = json(path.join(out, 'arcade.json')); m.delivery ??= 'web'; checkManifest(m, id); const has = (f) => fs.existsSync(path.join(out, f)) ? `play/${id}/${f}` : null;
  if (m.cover && !has(m.cover)) problems.push(`${id}: cover "${m.cover}" is missing`);
  const cabinet = m.cabinet ? ownCabinet(m.cabinet, id, out, r.showpiece ? 'table' : 'row') : null;
  let engineId = null;
  if (m.delivery === 'web') {
    const page = path.join(out, 'index.html'); if (!fs.existsSync(page) && m.engine === 'python' && has('game.zip')) fs.writeFileSync(page, pythonPage(m));
    if (!fs.existsSync(page)) throw new Error(`${id}: no index.html`); let html = fs.readFileSync(page, 'utf8');
    for (const [, u] of html.matchAll(/(?:src|href)="(\/[^/"][^"]*)"/g)) problems.push(`${id}: index.html uses the absolute path ${u}; use a relative one`);
    ({ html, engine: engineId = null } = shareGodotEngine(out, html, id));
    if (html.includes('../../engine/python/')) { engineId = await pythonRuntime(); html = html.replaceAll('../../engine/python/', `../../engine/${engineId}/`); }
    html = html.replace(/<head[^>]*>/i, (h) => `${h}\n<script src="../../kit/game.js" data-game="${id}"></script>`);
    if (!html.includes('kit/game.js')) problems.push(`${id}: index.html has no <head>`);
    fs.writeFileSync(page, html); for (const z of ['.br', '.gz']) fs.rmSync(page + z, { force: true });
  }
  const bytes = walk(out).filter((f) => !/\.(br|gz)$/.test(f)).reduce((n, f) => n + fs.statSync(f).size, 0), made = m.made ?? null;
  return { id, title: m.title, tagline: m.tagline ?? '', delivery: m.delivery, engine: m.engine ?? null, controls: m.controls ?? [], phone: !!m.phone, weight: m.weight ?? null,
    live: !!m.live, note: m.note ?? null, colors: m.colors ?? null, url: m.delivery === 'web' ? `play/${id}/` : null, link: m.link ?? (has('download.zip') ? { label: `Download (${size(has('download.zip'))})`, url: has('download.zip') } : null), cover: m.cover ? `play/${id}/${m.cover}` : null,
    group, ...(r.showpiece ? { showpiece: true } : {}), version, build, engineId, bytes, keys: m.keys ?? null, about: m.about ?? null, made: made && group ? { ...made, prompt: `${group}.${made.prompt}` } : made,
    files: files.filter((f) => /[.](pck|zip)$/.test(f)).map((f) => `play/${id}/${f.replaceAll('\\', '/')}`), prompt: has('prompt.txt'), transcript, cabinet };
}

// The game's own box: checked again here, because the room trusts what is written about it in the catalog.
function ownCabinet(c, id, out, kind) {
  const { problems: wrong, info } = cabinetInfo(c), f = info && path.join(out, info.file); if (!wrong.length && !fs.existsSync(f)) wrong.push(`"${info.file}" is missing`);
  const box = wrong.length ? null : readCabinet(fs.readFileSync(f), kind); if (box) wrong.push(...box.problems.map((p) => `${info.file}: ${p}`)); if (wrong.length) { problems.push(...wrong.map((p) => `${id}: its box: ${p} (see docs/CABINET.md)`)); return null; }
  const { file, ...rest } = info; return { url: `play/${id}/${file}`, ...rest, ...box.data };
}

// The compare area: every implementation of every group, playable or not, oldest first.
function compareData(all, prompts) {
  const entries = all.filter((g) => g.group).map((g) => ({ id: g.id, ...g.made, details: undefined, title: g.title, tagline: g.tagline, play: g.url, link: g.link, cover: g.cover, cabinet: g.cabinet })).sort((a, b) => (a.date ?? '') < (b.date ?? '') ? -1 : 1);
  return entries.length ? { prompts, entries } : null;
}

const PACK = /\.(glb|wasm|js|mjs|html|css|json|svg|pck|txt|webmanifest|py|glsl|data)$/;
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
const place = R('node_modules/roomkit/roomkit.mjs'); if (fs.existsSync(place)) execFileSync(process.execPath, [place], { cwd: ROOT, stdio: 'inherit' });      // the room kit from package-lock.json, or the folder it was pointed at
if (!fs.existsSync(R('site/kit/VERSION'))) { console.error("The room kit isn't here yet: run npm ci"); process.exit(1); }
fs.rmSync(DIST, { recursive: true, force: true }); fs.mkdirSync(DIST, { recursive: true });
fs.cpSync(R('site'), DIST, { recursive: true });
const local = fs.existsSync(R('games.local.json')) && !process.argv.includes('--no-local') ? json(R('games.local.json')) : {};
const all = [], prompts = [], approved = json(R('compare/transcripts.json')).approved;
for (const r of json(R('games.json')).games) {
  try { const x = await addRelease(r, local); all.push(...x.games); prompts.push(...x.prompts); console.log(`  + ${r.from.split('/').pop()} ${r.version}: ${x.games.length === 1 ? x.games[0].title : `${x.games.filter((g) => g.url).length} to play, ${x.games.length} to compare`}`); }
  catch (e) { if (r.optional) notes.push(`${r.from}: left out (${e.message})`); else problems.push(e.message); }
}
const games = all.filter((g) => !g.group || g.url);      // what stands in the room as something to play or get
if (games.filter((g) => g.showpiece).length > 1) problems.push('games.json: only one game can be the showpiece');
const room = R('room/build'), kit = fs.readFileSync(R('site/kit/VERSION'), 'utf8').trim();
if (fs.readFileSync(R('room/kit/VERSION'), 'utf8').trim() !== kit) problems.push('site/kit and room/kit are different versions: run npm ci');
if (fs.existsSync(path.join(room, 'index.html'))) {
  fs.cpSync(room, D('room'), { recursive: true, filter: (f) => !f.endsWith('.import') });
  // The room sits one level down, so give the engine sharing step the same depth as a game by moving it to play-level paths.
  const page = D('room/index.html'); const r = shareGodotEngine(D('room'), fs.readFileSync(page, 'utf8'), 'room');
  fs.writeFileSync(page, r.html.replaceAll('../../engine/', '../engine/'));
  // What another place (the mall) needs to put this room behind one of its doors.
  fs.writeFileSync(D('room.json'), JSON.stringify({ kit, godot: '4.7.2', engine: r.engine, pack: 'room/arcade.pck', packBytes: fs.statSync(D('room/arcade.pck')).size, script: 'res://arcade/arcade.gd', data: 'catalog.json', stations: 'stations.json' }));
} else notes.push('room/build is missing, so only the plain menu is included (run tools/build-room)');
// site.local.json (not committed) can point the door somewhere else while trying things on this computer.
// One page of facts per screen, for the information panel (site/kit/kit.js draws it). Prompts and transcripts appear only when
// they are approved, or, on this computer only, from the folder named in games.local.json as ":transcripts".
const CONTROL = { keyboard: 'keyboard', mouse: 'mouse', touch: 'touch', gamepad: 'gamepad' }, UNKNOWN = 'unknown';
const span = (s) => s < 90 ? `${+s.toFixed(s < 10 ? 1 : 0)} s` : s < 5400 ? `${Math.round(s / 60)} min` : `${(s / 3600).toFixed(1)} h`, each = (l) => l.map((s) => s == null ? '?' : span(s)).join(', ');
const day = (d) => { const m = /^(\d{4})-(\d\d)-(\d\d)(?: (\d\d:\d\d))?/.exec(d ?? ''); return m ? `${['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August', 'September', 'October', 'November', 'December'][m[2] - 1]} ${+m[3]}, ${m[1]}${m[4] ? `, ${m[4]}` : ''}` : null; };
const many = (n, one, more = one + 's') => `${n.toLocaleString('en-US')} ${n === 1 ? one : more}`, source = (v, s) => s ? `${v} (known from: ${s})` : v;
// What is known about how a game was made. What wasn't recorded says so.
function madeFacts(e, { prompt, transcript }) {
  const d = e.details; if (!d) return [['Model', e.model], ['Reasoning', e.reasoning ?? UNKNOWN], ['Made with', e.tool], ['Date', day(e.date)], ['Messages sent', e.messages], ['Messages until it ran', e.messages_to_start], ['Working time', e.work_seconds != null && span(e.work_seconds)], ['Thinking time', e.think_seconds != null && (e.think_estimated ? 'about ' : '') + span(e.think_seconds)], ['Code', e.lines && many(e.lines, 'line')], ['Commands and edits', e.tool_calls]].filter(([, v]) => v != null && v !== '' && v !== false).map(([k, v]) => [k, String(v)]);      // a release from before these facts
  const n = d.prompt_changes?.length, from = day(d.started), to = day(d.finished), same = from && to && from.slice(0, -7) === to.slice(0, -7);
  const all = [
    ['Model', source(e.model, d.model_source)], ['Reasoning setting', e.reasoning ? source(e.reasoning, d.reasoning_source) : UNKNOWN], ['Made', from ? to && to !== from ? `${from} to ${same ? to.slice(-5) : to}` : from : UNKNOWN], d.rounds_note && ['Rounds', d.rounds_note], ...(d.versions ?? []).map((v) => [v.name, v.text]), ['Where it was run', d.where ?? UNKNOWN],
    ['Messages sent', e.messages != null ? String(e.messages) : UNKNOWN], ['Messages until it ran', e.messages_to_start != null ? String(e.messages_to_start) : e.runs === false ? 'no working start was recorded' : UNKNOWN],
    ['Thinking time', e.think_seconds != null ? `${e.think_estimated ? 'about ' : ''}${span(e.think_seconds)}${d.thinking_source ? `. Source: ${d.thinking_source}` : ''}` : d.thinking_note ?? UNKNOWN], d.thinking_each?.length > 1 && ['Thinking, message by message', each(d.thinking_each)],
    ['Working time', e.work_seconds != null ? span(e.work_seconds) : UNKNOWN], d.working_each && ['Working, message by message', each(d.working_each)],
    ['Text it wrote', d.output_tokens ? `${many(d.output_tokens, 'token')}${d.reasoning_tokens ? `, ${d.reasoning_tokens.toLocaleString('en-US')} of them reasoning` : ''}` : UNKNOWN], ['Commands and edits', e.tool_calls != null ? e.tool_calls.toLocaleString('en-US') : UNKNOWN], ['Code', e.lines != null ? `${many(e.lines, 'line')} in ${many(e.files ?? 1, 'file')}` : UNKNOWN],
    ['The prompt’s wording', n == null ? d.prompt_note ?? UNKNOWN : n === 0 ? 'word for word the same as the others’' : `${many(n, 'difference')} from the others’${prompt ? ', listed under Prompt' : ''}`],
    ['Changed by hand', d.changed_by_hand ? d.changed_by_hand.length ? d.changed_by_hand.join(' ') : 'nothing' : UNKNOWN], ['Does it start?', e.runs == null ? 'not checked' : `${e.runs ? 'yes' : 'no'}${d.checked ? `, checked ${day(d.checked)}` : ''}`],
    ['Known problems and notes', [d.run_notes, e.web_note].filter(Boolean).join(' ') || 'none recorded'], ['Transcript', transcript ? 'in its own tab' : 'not published'],
  ].filter(Boolean);
  // Where a comparison says so, what wasn't recorded isn't mentioned.
  return e.brief ? all.filter(([k, v]) => v !== UNKNOWN && !(k === 'Transcript' && !transcript) && v !== 'none recorded') : all;
}
// Who made the box it stands in.
const boxFacts = (c) => c?.designed_by ? [['The box it stands in', `designed by ${c.designed_by}${c.modelled_by ? `, modelled by ${c.modelled_by}` : ''}`]] : [];
// The prompt as a page of text: first how this one's wording differed, then the whole of it. In a prompt.txt with parts divided
// by lines of ====, the first part is notes, the second is the prompt and the rest are later messages; the notes go last here.
function promptPage(e, text) {
  const d = e.details, l = []; if (!d) return text; const q = (s) => `“${s}”`;
  if (d.prompt_changes?.length) l.push('How this one’s wording differed from the text below:', '', ...d.prompt_changes.map((c) => !c.from ? `  Added: ${q(c.to)}` : !c.to ? `  Left out: ${q(c.from)}` : `  ${q(c.from)} became ${q(c.to)}`)); else l.push(d.prompt_changes ? 'This one got exactly the text below, word for word.' : `How this one’s wording differed: ${d.prompt_note ?? UNKNOWN}`);
  if (d.prompt_changes && d.prompt_note) l.push('', d.prompt_note); const line = ['', '————————————————————', ''], part = text.split(/^={10,}\s*$/m).map((x) => x.trim()), [notes, main, ...more] = part.length > 1 ? part : [null, text.trim()];
  return [...l, ...line, 'THE PROMPT', '', main, ...more.flatMap((x) => [...line, x]), ...(notes ? [...line, 'NOTES KEPT WITH THIS PROMPT', '', notes] : [])].join('\n') + '\n';
}
function stations(all, compare) {
  const drafts = local[':transcripts'] ? R(local[':transcripts']) : null, out = {}; const draft = (g, ext) => { const f = drafts && path.join(drafts, (g.made?.metadata ?? g.id) + ext); return f && fs.existsSync(f) ? f : null; }, put = (dir, name, text) => { fs.mkdirSync(D('compare', dir), { recursive: true }); fs.writeFileSync(D('compare', dir, name), text); return `compare/${dir}/${name}`; };
  const how = (g) => g.keys ?? (g.controls.length ? [['Plays with', g.controls.map((c) => CONTROL[c] ?? c).join(', ')]] : null);
  for (const g of all) {
    const e = g.made, p = g.group && compare.prompts.find((x) => x.id === e.prompt); let unreviewed = false, prompt = g.prompt, transcript = g.transcript;
    if (e && !prompt) { const own = p?.text ? D(p.text) : draft(g, '.txt'); if (own) { unreviewed ||= !p?.text; prompt = put('prompts', g.id + '.txt', promptPage(e, fs.readFileSync(own, 'utf8'))); } }
    if (!transcript) { const f = draft(g, '.json'); if (f) { unreviewed = true; transcript = put('transcripts', g.id + '.json', fs.readFileSync(f)); } }
    const one = e?.model && `Made by ${e.model}${e.reasoning ? ` (${e.reasoning})` : ''}${e.tool ? ` in ${e.tool}` : ''}${day(e.date) ? ` on ${day(e.date)}` : ''}.${e.messages != null ? ` ${e.messages === 1 ? 'One message was enough' : `It took ${many(e.messages, 'message')}`}${e.runs === false && !g.url ? ', but it doesn’t start today' : ''}.` : ''}`;
    out[g.url || !g.group ? g.id : 'entry:' + g.id] = { id: g.id, title: g.title, url: g.url, cover: g.cover, warm: g.files, about: { title: g.title, sub: e?.model, model: e?.model, picture: g.cover, text: g.tagline || null,
      notes: [one, ...(g.about ?? []), g.note, e?.note, !e?.details && e?.web_note, e?.variant && `This is the ${e.variant}.`, p && `The job was “${p.title}”. ${p.about}`, g.url && g.engine === 'python' && 'It runs in the browser with Pyodide (MPL 2.0) and pygame-ce (LGPL).'].filter(Boolean), facts: [...(e?.model ? madeFacts(e, { prompt, transcript }) : []), ...boxFacts(g.cabinet)], controls: how(g) ?? (e?.model ? [['Controls', UNKNOWN]] : null), prompt, transcript, unreviewed, ...(e?.brief ? { brief: true } : {}),
      links: [g.link && { label: g.link.label, url: g.link.url }, g.group && { label: 'Compare with other models', url: `compare/#entry=${g.id}` }].filter(Boolean) } };
  }
  return out;
}
const site = { ...json(R('site.json')), ...(!process.argv.includes('--no-local') && fs.existsSync(R('site.local.json')) ? json(R('site.local.json')) : {}) };
if (site.door?.url && !(site.door.url.startsWith("https://") || site.door.url.startsWith("http://localhost"))) problems.push("site.json: the address of the door must start with https://");
const cmp = compareData(all, prompts);
// Which game stands where. The comparisons keep their own order, oldest first.
const spots = placeGames(json(R('layout.json')), [...games.filter((g) => !g.group).map((g) => ({ id: g.id, for: g.showpiece && g.cabinet?.kind === 'table' ? 'showpiece' : 'games', title: g.title })), ...(cmp?.entries ?? []).map((e) => ({ id: `entry:${e.id}`, for: e.prompt, title: e.title }))], Object.fromEntries((cmp?.prompts ?? []).map((p) => [p.id, p.title])));
problems.push(...spots.problems.map((p) => `layout.json: ${p}`)); notes.push(...spots.notes.map((n) => `layout.json: ${n}`));
// Which games have a table of high scores: for the mall's page, and for the service that keeps them.
const tables = {}; for (const [id, t] of Object.entries(SCORES)) { const g = all.find((x) => x.id === id); if (!Number.isSafeInteger(t.max) || t.max < 1) problems.push(`scores.json: ${id}: "max" must be a whole number`); if (!t.title && !g) { notes.push(`scores.json: ${id} isn't in the arcade`); continue; } tables[id] = { title: t.title ?? g.title, ...t }; }
fs.writeFileSync(D('scores.json'), JSON.stringify(tables));
fs.writeFileSync(D('catalog.json'), JSON.stringify({ ...site, room: fs.existsSync(D('room/index.html')), games, compare: cmp, layout: spots.data }));
fs.writeFileSync(D('stations.json'), JSON.stringify(stations(all, cmp)));
if (!FAST) for (const f of walk(DIST)) if (PACK.test(f)) compress(f);
stampTimes(walk(DIST));
for (const n of notes) console.log('  note: ' + n);
if (problems.length) { console.error('\nProblems:\n' + problems.map((p) => '  - ' + p).join('\n')); process.exit(1); }
const total = walk(DIST).reduce((n, f) => n + fs.statSync(f).size, 0);
console.log(`Built ${games.length} games into dist/ (${(total / 1e6).toFixed(0)} MB on disk) in ${((Date.now() - t0) / 1000).toFixed(0)} s`);
