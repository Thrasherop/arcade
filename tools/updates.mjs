#!/usr/bin/env node
// Finds newer releases of the games in games.json.
//   node tools/updates.mjs                      list them, one line each: <package> <listed version> <new version>
//   node tools/updates.mjs --apply <package>    write the new version into games.json
// The daily workflow turns each line into one pull request. Nothing changes until that is merged.
import fs from 'node:fs'; import path from 'node:path'; import { resolveImage, listTags } from './registry.mjs';
const ROOT = path.resolve(import.meta.dirname, '..'), file = path.join(ROOT, 'games.json'), text = fs.readFileSync(file, 'utf8'), only = process.argv[process.argv.indexOf('--apply') + 1], apply = process.argv.includes('--apply');
const mine = path.join(ROOT, 'games.local.json'), local = fs.existsSync(mine) && !process.argv.includes('--no-local') ? JSON.parse(fs.readFileSync(mine, 'utf8')) : {};
const order = (a, b) => { const [x, y] = [a, b].map((v) => v.split('.').map(Number)); return x[0] - y[0] || x[1] - y[1] || x[2] - y[2]; }, real = (l) => l.filter((v) => /^\d+\.\d+\.\d+$/.test(v)).sort(order);
let out = text;
for (const g of JSON.parse(text).games.filter((g) => !apply || g.from === only)) try {
  let next = null, digest = null;
  if (g.version === 'latest') { digest = (await resolveImage(`${g.from}:latest`)).digest; next = digest === g.digest ? null : 'latest'; }       // no version numbers: the exact image is what counts
  else { const l = real(local[g.from] ? fs.readdirSync(path.join(ROOT, local[g.from])) : await listTags(g.from)).pop(); if (l && order(l, g.version) > 0) next = l; }
  if (!next) continue; console.log(`${g.from} ${g.version === 'latest' ? g.digest.slice(7, 19) : g.version} ${digest ? digest.slice(7, 19) : next}`);
  // Only this one value changes, so the pull request is one line.
  out = out.split('\n').map((l) => l.includes(`"from": "${g.from}"`) ? digest ? l.replace(g.digest, digest) : l.replace(`"version": "${g.version}"`, `"version": "${next}"`) : l).join('\n');
} catch (e) { console.error(`  ${e.message}`); }
if (apply && out !== text) fs.writeFileSync(file, out);
