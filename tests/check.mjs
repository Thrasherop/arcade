#!/usr/bin/env node
// Opens every game and page in a headless browser and fails if one doesn't start.
//   npm ci && node tests/check.mjs [http://localhost:8124] [game-id ...]
// CHROME can point at another Chrome or Edge. Screenshots go to tests/shots/.
import fs from 'node:fs'; import os from 'node:os'; import path from 'node:path'; import puppeteer from 'puppeteer-core';
const [base = 'http://localhost:8124', ...only] = process.argv.slice(2);
const exe = process.env.CHROME ?? (process.platform === 'win32' ? 'C:/Program Files/Google/Chrome/Application/chrome.exe' : '/usr/bin/google-chrome');
const shots = path.join(import.meta.dirname, 'shots'); fs.mkdirSync(shots, { recursive: true });
const sleep = (ms) => new Promise((r) => setTimeout(r, ms)); let failed = 0;
const say = (ok, name, extra = '') => { if (!ok) failed++; console.log(`${ok ? 'ok  ' : 'FAIL'} ${name}${extra ? '  ' + extra : ''}`); };

const head = async (p, h = {}) => fetch(base + p, { headers: h, redirect: 'manual' });
const cat = await (await head('/catalog.json')).json();
say((await head('/healthz')).status === 200, 'health check');
say((await head('/play/orrery')).status === 308, 'missing slash redirects');
say((await head('/play/orrery/missing.js')).status === 404, 'missing file is a 404');
const eng = cat.games.find((g) => g.engine === 'godot').engineId, w = await head(`/engine/${eng}/godot.wasm`, { 'Accept-Encoding': 'br' });
say(w.headers.get('content-encoding') === 'br' && /immutable/.test(w.headers.get('cache-control')), 'engine is sent as brotli and cached for good', `${(+w.headers.get('content-length') / 1e6).toFixed(1)} MB`);
const c1 = await head('/catalog.json'); say((await head('/catalog.json', { 'If-None-Match': c1.headers.get('etag') })).status === 304, 'unchanged file is a 304');

const profile = fs.mkdtempSync(path.join(os.tmpdir(), 'arcade-check-'));
const b = await puppeteer.launch({ executablePath: exe, headless: true, userDataDir: profile, protocolTimeout: 180000,
  args: ['--enable-gpu', '--ignore-gpu-blocklist', ...(process.platform === 'win32' ? ['--use-angle=d3d11'] : []), '--mute-audio', '--no-first-run'], defaultViewport: { width: 1280, height: 720 } });
for (const g of cat.games.filter((g) => g.url && (!only.length || only.includes(g.id)))) {
  const p = await b.newPage(), errors = []; p.on('pageerror', (e) => errors.push(e.message.split('\n')[0])); p.on('response', (r) => { if (r.status() >= 400) errors.push(`${r.status()} ${r.url()}`); });
  const t = Date.now(); let ok = true, fps = 0;
  try {
    await p.goto(`${base}/${g.url}`, { waitUntil: 'domcontentloaded' });
    await p.waitForFunction(() => { const s = document.getElementById('status'); return document.querySelector('canvas')?.width && (!s || s.style.visibility === 'hidden' || getComputedStyle(s).display === 'none'); }, { timeout: 90000 });
    const ready = Date.now() - t; await sleep(2500);
    fps = await p.evaluate(() => new Promise((r) => { let n = 0; const t0 = performance.now(); (function k() { n++; performance.now() - t0 < 2000 ? requestAnimationFrame(k) : r(n / 2); })(); }));
    await p.screenshot({ path: path.join(shots, g.id + '.png') }); say(!errors.length, g.id, `ready in ${(ready / 1000).toFixed(1)} s, ${fps.toFixed(0)} fps${errors.length ? '; ' + errors.slice(0, 3).join('; ') : ''}`);
  } catch (e) { ok = false; say(false, g.id, [e.message.split('\n')[0], ...errors].slice(0, 4).join('; ')); }
  await p.goto('about:blank').catch(() => {}); await p.close();
}
for (const [name, url, test] of [['menu', '/list/', () => document.querySelectorAll('.card').length], ['compare', '/compare/', () => document.querySelectorAll('.card').length], ...(cat.room ? [['room', '/room/', () => window.room?.started]] : [])]) {
  const p = await b.newPage(); try { await p.goto(base + url); await p.waitForFunction(test, { timeout: 60000 }); await sleep(1500); await p.screenshot({ path: path.join(shots, `page-${name}.png`) }); say(true, `page: ${name}`); } catch (e) { say(false, `page: ${name}`, e.message); } await p.close();
}
// The information panel: every entry of a comparison has the whole record, on the compare page and at its console in the room.
const st = await (await head('/stations.json')).json(), cmp = Object.values(st).filter((x) => x.about.facts?.some(([k]) => k === 'Model')), NEED = ['Model', 'Reasoning setting', 'Made', 'Where it was run', 'Messages until it ran', 'Thinking time', 'The prompt’s wording', 'Changed by hand', 'Known problems and notes', 'Transcript'];
if (cmp.length) {
  const full = cmp.some((x) => x.about.facts.some(([k]) => k === 'Where it was run')), thin = !full ? [] : cmp.filter((x) => !x.about.brief).filter((x) => !x.about.prompt || !x.about.controls || NEED.some((k) => !x.about.facts.some(([a, v]) => a === k && v))); if (full) say(!thin.length, `all ${cmp.filter((x) => !x.about.brief).length} compared games have the whole record`, thin.map((x) => x.id).join(', ')); else console.log('      (this comparison release has only the short record)');
  { const short = cmp.filter((x) => x.about.brief), odd = short.filter((x) => !x.about.controls || !['Model', 'Made', 'Rounds'].every((k) => x.about.facts.some(([a, v]) => a === k && v)) || x.about.facts.some(([, v]) => /^unknown$/i.test(v))); if (short.length) say(!odd.length, `${short.length} more say only what is known`, odd.map((x) => x.id).join(', ')); }
  const approved = JSON.parse(fs.readFileSync(path.join(import.meta.dirname, '../compare/transcripts.json'), 'utf8')).approved, early = []; for (const x of cmp) if (!x.about.unreviewed && !approved.includes(x.id)) { if (x.about.transcript) early.push(x.id); for (const u of [`/play/${x.id}/transcript.json`, `/compare/transcripts/${x.id}.json`]) if ((await head(u)).status !== 404) early.push(u); }
  say(!early.length, 'no transcript is served before it is approved', early.join(', ')); const drafts = cmp.filter((x) => x.about.unreviewed).length; if (drafts) console.log(`      (${drafts} show local drafts: this build is only for this computer)`);
  const p = await b.newPage(), text = () => p.evaluate(() => document.querySelector('.rk-panel')?.innerText ?? ''), opened = () => p.waitForFunction(() => document.querySelector('.rk-x'), { timeout: 15000 }); const mine = cmp[0];
  try {
    await p.goto(base + '/compare/'); await p.waitForFunction(() => document.querySelectorAll('.card').length); const n = await p.evaluate(() => { const l = [...document.querySelectorAll('.card button')].filter((x) => /Everything about it/.test(x.textContent)); l[0]?.click(); return l.length; }); await opened(); await sleep(600);
    const t = await text(); await p.screenshot({ path: path.join(shots, 'info-compare.png') }); await p.keyboard.press('Escape'); await sleep(500); say(n && n === await p.evaluate(() => document.querySelectorAll('.card').length) && /Model/.test(t) && /Reasoning/.test(t) && await p.evaluate(() => !document.querySelector('.rk-x')), 'compare page: the record opens, and Esc closes it', `${n} buttons`);
  } catch (e) { say(false, 'compare page: the record', e.message); }
  if (cat.room) try {
    await p.goto(base + '/room/'); await p.waitForFunction(() => window.room?.started, { timeout: 60000 }); await sleep(1500); await p.mouse.click(640, 360); await sleep(700); const key = Object.keys(st).find((k) => st[k] === mine); await p.evaluate((k) => room.ask(k, 2.2), key); await sleep(1500);
    await p.screenshot({ path: path.join(shots, 'info-hint.png') }); await p.keyboard.press('KeyI'); await opened(); await sleep(1200); const t = await text(); await p.screenshot({ path: path.join(shots, 'info-room.png') });
    await p.keyboard.press('Escape'); await sleep(1200); const after = await p.evaluate(() => ({ gone: !document.querySelector('.rk-x'), mode: room.ask().mode })); say(/Model/.test(t) && /Reasoning/.test(t) && after.gone && after.mode === 'look', 'room: I opens the record at a console, Esc closes it and you go on looking', JSON.stringify(after));
  } catch (e) { say(false, 'room: the record at a console', e.message.split('\n')[0]); }
  await p.close();
}
// The building: every machine has its place, the escalators work both ways, and every place can be reached and used.
if (cat.room) {
  const p = await b.newPage(), L = cat.layout, ask = (...a) => p.evaluate((a) => room.ask(...a), a), title = Object.fromEntries([...cat.games.map((g) => [g.id, g.title]), ...(cat.compare?.entries ?? []).map((e) => ['entry:' + e.id, e.title])]);
  try {
    await p.goto(base + '/room/'); await p.waitForFunction(() => window.room?.started, { timeout: 60000 }); await sleep(3000); await p.mouse.click(640, 360); await sleep(700);
    const want = [...cat.games.filter((g) => !g.group).map((g) => g.id), ...(cat.compare?.entries ?? []).map((e) => 'entry:' + e.id)], have = L.places.map((x) => x.id).filter(Boolean); say(want.length === have.length && want.every((x) => have.includes(x)), `all ${want.length} games have a place`, want.filter((x) => !have.includes(x)).join(', '));
    const off = []; for (const q of L.places.filter((x) => x.id)) { const t = q.turn * Math.PI / 180, far = q.table ? 2 : 1.7, x = q.at[0] + Math.sin(t) * far, z = q.at[1] + Math.cos(t) * far, y = q.floor === 2 ? 4.65 : 0.05; await ask(x, y, z, t, -0.12); await sleep(350); const s = await ask(); if (s.target !== title[q.id] || Math.hypot(s.x - x, s.z - z) > 0.15 || Math.abs(s.y - y) > 0.2) off.push(`${title[q.id]} (${s.target}, ${s.x.toFixed(1)} ${s.y.toFixed(1)} ${s.z.toFixed(1)})`); } say(!off.length, 'you can stand before every one of them, and it is the one you see', off.join('; '));
    const ride = async (x, z, yaw, y0) => { await ask(x, y0, z, yaw); await sleep(300); await p.keyboard.down('KeyW'); await sleep(900); await p.keyboard.up('KeyW'); let s; for (let i = 0; i < 40; i++) { await sleep(500); s = await ask(); if (y0 < 2 ? s.y > 4.5 : s.y < 0.2) break; } await p.keyboard.down('KeyW'); await sleep(900); await p.keyboard.up('KeyW'); return ask(); };
    const u = await ride(L.ride.x + 0.75, L.ride.z + 1, 0, 0.05); say(u.y > 4.5 && u.z < L.ride.z - 11.4, 'the escalator goes up by itself', `to ${u.y.toFixed(1)} m`); const w = await ride(L.ride.x - 0.75, L.ride.z - 12.4, Math.PI, 4.65); say(w.y < 0.3 && w.z > L.ride.z, 'and the other one down', `to ${w.y.toFixed(1)} m`);
    const o = L.openings.at(-1); await ask((o.x[0] + o.x[1]) / 2, 4.65, o.z[1] + 1, 0); await sleep(200); await p.keyboard.down('KeyW'); await sleep(1800); const f = await ask(); say(f.y > 4.55 && f.y < 4.7, 'walking into the railing stops you', `${f.y.toFixed(1)} m`); await p.keyboard.press('Space'); await sleep(2200); await p.keyboard.up('KeyW'); await sleep(300); const g = await ask(); say(g.y < 3 && g.floor, 'jumping gets you over it, down to the floor below', `${g.y.toFixed(1)} m`);
  } catch (e) { say(false, 'the building', e.message.split('\n')[0]); }
  await p.close();
}

// Games that bring their own box: it arrives, you can walk up to it, use it and get away again; the standard one stands in if it doesn't come.
const own = [...cat.games, ...(cat.compare?.entries ?? []).filter((e) => !cat.games.some((g) => g.id === e.id)).map((e) => ({ ...e, id: 'entry:' + e.id }))].filter((g) => g.cabinet);
if (cat.room && own.length) {
  const p = await b.newPage(), came = new Map(), wrong = []; p.on('response', (r) => { if (/\.glb$/.test(r.url())) came.set(new URL(r.url()).pathname, r.status()); }); p.on('console', (m) => { if (m.type() === 'error') wrong.push(m.text().split('\n')[0]); }); p.on('pageerror', (e) => wrong.push(e.message.split('\n')[0]));
  const ask = (...a) => p.evaluate((a) => room.ask(...a), a), hold = async (k, ms) => { await p.keyboard.down(k); await sleep(ms); await p.keyboard.up(k); await sleep(250); };
  try {
    await p.goto(base + '/room/'); await p.waitForFunction(() => window.room?.started, { timeout: 60000 }); const t0 = Date.now(), late = () => own.filter((g) => !came.has('/' + g.cabinet.url)); while (late().length && Date.now() - t0 < 45000) await sleep(250);      // three at a time, the nearest first
    const took = Date.now() - t0; await sleep(1500); say(own.every((g) => [200, 304].includes(came.get('/' + g.cabinet.url))) && !wrong.length, `${own.length} boxes of their own arrive`, [`in ${(took / 1000).toFixed(1)} s`, ...late().map((g) => `${g.id} is missing`), ...wrong].slice(0, 4).join('; ')); await p.mouse.click(640, 360); await sleep(700);
    for (const g of own.filter((g) => g.cabinet.kind === 'row')) { await ask(g.id, 1.9); await sleep(300); const s = await ask(); await hold('KeyW', 1500); await hold('KeyD', 900); await hold('KeyA', 1800); await hold('KeyW', 500); const q = await ask(); await hold('KeyS', 1200); const r = await ask(), near = Math.hypot(r.x - q.x, r.z - q.z);
      // Upstairs the railing is 1.4 m behind some of them: there you must be able to walk on along it.
      let far = near; for (const k of ['KeyA', 'KeyD']) if (far <= 1.5) { await hold(k, 1500); const e = await ask(); far = Math.hypot(e.x - q.x, e.z - q.z); }
      say(s.target === g.title && near > 1.2 && far > 1.5, `box: ${g.id}: found, and nobody gets stuck at it`, `${s.target}; walked ${near.toFixed(1)} m away${far > near ? `, then ${far.toFixed(1)} m` : ''}`); }
    const t = own.find((g) => g.cabinet.kind === 'table'); if (t) { await ask(t.id, 2.2); await sleep(300); const here = await ask(), mx = here.x, z = here.z - 2.2, w = t.cabinet.max[0] + 0.7, d = t.cabinet.max[2] + 0.7, bad = [];
      for (const [n, x, dz, yaw] of [['front', 0, d, 0], ['behind', 0, -d, Math.PI], ['left', -w, 0, -Math.PI / 2], ['right', w, 0, Math.PI / 2]]) { await ask(mx + x, 0.05, z + dz, yaw, -0.5); await sleep(400); const s = await ask(); await p.keyboard.down('Space'); await hold('KeyW', 1100); await p.keyboard.up('Space'); await sleep(700); const on = await ask(); await hold('KeyS', 900); const r = await ask(); if (s.target !== t.title || on.y > 0.3 || Math.hypot(r.x - on.x, r.z - on.z) < 1) bad.push(n); } say(!bad.length, `box: ${t.id}: usable from every side of the table, and nobody ends up on it or stuck`, bad.join(', '));
      await ask(t.id, 1.9); await sleep(300); await p.keyboard.press('KeyE'); await p.waitForFunction(() => room.kit.running, { timeout: 90000 }); await sleep(1200); await p.keyboard.press('F8'); await sleep(1800); const r = await ask(); say(r.mode === 'look' && !r.busy && Math.abs(r.z - z - 1.9) < 0.3, `box: ${t.id}: playing leans over the table, leaving stands you up again`, JSON.stringify({ mode: r.mode, z: +(r.z - z).toFixed(2) })); }
    await p.setRequestInterception(true); p.on('request', (r) => /\.glb$/.test(r.url()) ? r.abort() : r.continue()); await p.goto(base + '/room/'); await p.waitForFunction(() => window.room?.started, { timeout: 60000 }); await sleep(2500); const f = own.find((g) => g.cabinet.kind === 'row'); await p.mouse.click(640, 360); await sleep(600); if (f) { await ask(f.id, 1.5); await sleep(500); await p.screenshot({ path: path.join(shots, 'box-missing.png') }); say((await ask()).target === f.title, 'a box that never comes: the standard one stands in, and the game still works'); }
  } catch (e) { say(false, 'boxes', e.message.split('\n')[0]); }
  await p.close();
}
await b.close().catch(() => {}); try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); } catch {} console.log(failed ? `${failed} failed` : 'all good'); process.exit(failed ? 1 : 0);
