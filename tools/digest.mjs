#!/usr/bin/env node
// Prints one fingerprint for the current versions of all game images. Used by the workflow as the GAMES build argument.
import fs from 'node:fs'; import { createHash } from 'node:crypto'; import { resolveImage } from './registry.mjs';
const { games } = JSON.parse(fs.readFileSync(new URL('../games.json', import.meta.url), 'utf8')), seen = {};
for (const ref of new Set(games.map((g) => g.from).filter((f) => !f.startsWith('.')))) {
  try { seen[ref] = (await resolveImage(ref)).digest; } catch (e) { seen[ref] = 'missing'; }
  console.error(`${ref}  ${seen[ref]}`);
}
console.log(createHash('sha256').update(JSON.stringify(seen)).digest('hex').slice(0, 16));
