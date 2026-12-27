#!/usr/bin/env node
// Opens every game and page in a headless browser and fails if one doesn't start.
//   npm install && node tests/check.mjs [http://localhost:8124] [game-id ...]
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
await b.close().catch(() => {}); try { fs.rmSync(profile, { recursive: true, force: true, maxRetries: 5 }); } catch {} console.log(failed ? `${failed} failed` : 'all good'); process.exit(failed ? 1 : 0);
