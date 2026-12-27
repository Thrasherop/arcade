#!/usr/bin/env node
// Turns the private metadata.json into the public compare/entries.json.
//   node tools/import-metadata.mjs path/to/metadata.json
// Only the fields named below are copied. Messages, transcripts, zip names, paths, chat titles and free-text notes stay out;
// public notes are written by hand in compare/extra.json.
import fs from 'node:fs'; import path from 'node:path'; import { fileURLToPath } from 'node:url';
const slug = (s) => s.toLowerCase().replace(/[^a-z0-9]+/g, '-').replace(/^-|-$/g, '');
const isGeneric = (g) => /^(3d platformer|procedural-platformer|platformer|claude-4-test|fps_platformer)/i.test(g.name);
// Built only from the entry itself, so an id never changes when other entries are added.
export const entryId = (g) => { const model = g.model.replace(/[(].*?[)]/g, ''); return slug(isGeneric(g) ? `${model} ${(g.started ?? '').slice(0, 16)}` : `${g.name} ${model}`); };
if (process.argv[1] && fileURLToPath(import.meta.url) === path.resolve(process.argv[1])) run();

function run() {
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..');
const src = JSON.parse(fs.readFileSync(process.argv[2], 'utf8'));
const num = (x) => typeof x === 'number' && isFinite(x) ? x : null;
const sum = (l) => l.some((x) => num(x) != null) ? l.reduce((a, x) => a + (num(x) ?? 0), 0) : null;
const PROMPT = (g) => /^earlier/.test(g) ? 'prompt-0' : /^prompt 1/.test(g) ? 'prompt-1' : /^prompt 2/.test(g) ? 'prompt-2' : slug(g);
const VARIANT = (g) => /follow-up|feedback/.test(g) ? 'second version, after feedback' : /slightly different/.test(g) ? 'prompt worded slightly differently' : null;
const tool = (s) => (s ?? '').split(/ chat "|[,;(]/)[0].trim() || null;   // drops chat titles
const seen = new Set();
const entries = src.games.map((g) => {
  const generic = isGeneric(g), id = entryId(g);
  if (seen.has(id)) { console.error(`Two entries share the id ${id}`); process.exit(1); } seen.add(id);
  const t = g.thinking && typeof g.thinking === 'object' ? g.thinking : {}, rounds = Array.isArray(g.rounds) ? g.rounds : [];
  return {
    id, name: generic ? '3D Platformer' : g.name, prompt: PROMPT(g.prompt_group), variant: VARIANT(g.prompt_group),
    model: g.model, reasoning: g.reasoning_setting, tool: tool(g.made_with), date: (g.started ?? '').slice(0, 10), finished: !!g.finished,
    messages: num(g.messages_total), messages_to_start: num(g.messages_until_it_started),
    work_seconds: num(t.working_seconds) ?? sum(rounds.map((r) => r.reply_seconds)),
    work_is: num(t.working_seconds) != null ? 'agent run' : 'chat replies',
    think_seconds: num(t.thinking_seconds) ?? num(t.thinking_seconds_estimate) ?? sum(t.per_reply_seconds ?? []),
    think_estimated: num(t.thinking_seconds) == null && num(t.thinking_seconds_estimate) != null,
    tool_calls: num(t.tool_calls), output_tokens: num(t.output_tokens),
    lines: num(g.size?.code_lines), files: num(g.size?.code_files), runs: g.runs ?? null
  };
});
const bad = JSON.stringify(entries).match(/[A-Za-z]:\\|\/Users\/|@[a-z]+\.[a-z]|Traceback/); if (bad) { console.error('Refusing: private-looking text in the result:', bad[0]); process.exit(1); }
fs.writeFileSync(path.join(ROOT, 'compare/entries.json'), JSON.stringify({ source: `Imported ${src.written}`, entries }, null, 1) + '\n');
const have = JSON.parse(fs.readFileSync(path.join(ROOT, 'compare/extra.json'), 'utf8')).entries;
console.log(`${entries.length} entries.`); for (const e of entries) console.log(`  ${e.id}${have[e.id] ? '' : '   <- no note in compare/extra.json yet'}`);
}
