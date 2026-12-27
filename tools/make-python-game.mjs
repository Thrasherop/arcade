#!/usr/bin/env node
// Wraps an ordinary pygame + PyOpenGL game as a web page. The game's files are not changed.
//   node tools/make-python-game.mjs <game folder> <output folder> "<title>" [main.py] [args as JSON]
// The Python runtime is shared by all such games: see runtimes/python/README.md.
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url'; import { zipDir } from './zip.mjs';
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const [src, out, title, main = 'main.py', args = '[]'] = process.argv.slice(2);
if (!title) { console.error('usage: make-python-game.mjs <game folder> <output folder> "<title>" [main.py] [args]'); process.exit(1); }
fs.mkdirSync(out, { recursive: true });
fs.writeFileSync(path.join(out, 'game.zip'), zipDir(src, (f) => !/(^|\/)(__pycache__|\.git|\.venv|venv|tests|build|dist)(\/|$)|\.(cmd|bat|exe|pyc|md)$/i.test(f)));
// GLSL 1.30 and later needs WebGL 2; older shaders and old-style drawing use WebGL 1.
const texts = fs.readdirSync(src, { recursive: true }).filter((f) => /\.(py|vert|frag|glsl|vs|fs)$/i.test(f) && !/venv|__pycache__/.test(f)).map((f) => fs.readFileSync(path.join(src, f), 'utf8'));
const gl2 = texts.some((t) => /#version\s+(1[3-9]\d|[2-9]\d\d)|import moderngl/.test(t));
const esc = (s) => s.replace(/[&<]/g, (c) => ({ '&': '&amp;', '<': '&lt;' })[c]);
let html = fs.readFileSync(path.join(ROOT, 'runtimes/python/index.html'), 'utf8').replaceAll('__TITLE__', esc(title)).replaceAll('__RUNTIME__/', '../../engine/python/')
  .replace('__GL2__', gl2).replace('__PACKAGES__', JSON.stringify(['numpy', 'pygame-ce'])).replace('__ARGS__', () => `'${main}', ${args}`);
fs.writeFileSync(path.join(out, 'index.html'), html); console.log('wrote', out);
