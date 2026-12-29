// Turns layout.json (where stands are) into places for the games the arcade has, and checks that people can walk between them.
// The room only draws what comes out of here. How to change it: docs/LAYOUT.md.
export const STEP = 1.75, DEPTH = 1.31, UPPER = 1.6;      // a machine's place: its width, and from its back to its front at most; the upper floor begins this much nearer the entrances
const BACK = 0.56, FORMS = ['table', 'wall', 'island', 'pillar'], AISLE = 1.2, RELIEF = 0.16;
const rad = (d) => (d ?? 0) * Math.PI / 180, r3 = (x) => +x.toFixed(3) || 0;

/** games: [{ id, for: 'showpiece' | 'games' | a prompt's id, title }] in the order they should stand. Returns { problems, notes, data }. */
export function placeGames(L, games, titles = {}) {
  const problems = [], notes = [], places = [], spines = [], ends = [], pillars = [], signs = [], left = new Map(); for (const g of games) (left.get(g.for) ?? left.set(g.for, []).get(g.for)).push(g);
  const names = L.stands.flatMap((s) => s.for); for (const k of left.keys()) if (!names.includes(k) && !names.includes('*')) problems.push(`no stand takes "${k}"`);
  const boxes = [];      // what stands on the floor, as [floor, x0, x1, z0, z1, name]
  const area = (floor, x, z, w, d, turn, name) => { const c = Math.abs(Math.cos(rad(turn))), s = Math.abs(Math.sin(rad(turn))), W = w * c + d * s, D = w * s + d * c; boxes.push([floor, x - W / 2, x + W / 2, z - D / 2, z + D / 2, name]); };
  const fill = (s, n) => { const out = []; for (const f of s.for.filter((f) => f !== '*')) { const q = left.get(f) ?? []; while (q.length && out.length < n) out.push(q.shift()); } return out; };
  const stands = L.stands.map((s) => ({ ...s, n: s.form === 'table' ? 1 : s.places, got: fill(s, s.form === 'table' ? 1 : s.places) }));
  // whatever is left over goes to the stands that take anything ("*"), one kind after the other
  for (const s of stands) if (s.for.includes('*')) for (const q of left.values()) while (q.length && s.got.length < s.n) s.got.push(q.shift());
  for (const [k, q] of left) if (q.length) problems.push(`there is no place left for ${q.map((g) => g.title).join(', ')} ("${k}"): add a stand, or places to one`);
  for (const [i, s] of stands.entries()) {
    const [x0, z0] = s.at, floor = s.floor, t = rad(s.turn), name = `stand ${i + 1} (${s.form})`, at = (x, z) => [r3(x0 + x * Math.cos(t) + z * Math.sin(t)), r3(z0 - x * Math.sin(t) + z * Math.cos(t))];
    if (!FORMS.includes(s.form) || ![1, 2].includes(floor) || !(s.n > 0)) { problems.push(`${name}: "form" must be ${FORMS.join(', ')}, "floor" 1 or 2, "places" at least 1`); continue; }
    if (!s.got.length && !s.open) { if (!s.for.includes('*')) notes.push(`${name} is empty and isn't built`); continue; }
    const put = (k, x, z, turn) => { const g = s.got[k], open = !g && k < s.got.length + (s.open ?? 0); if (g || open) places.push({ floor, at: at(x, z), turn: r3((s.turn ?? 0) + turn), id: g?.id ?? null }); };
    let used = s.got.length + (s.open ?? 0), high = floor === 1 ? 4.2 : 3.6;
    if (s.form === 'table') { places.push({ floor, at: [x0, z0], turn: s.turn ?? 0, id: s.got[0]?.id ?? null, table: true }); area(floor, x0, z0, 3.2, 1.9, s.turn, name); }
    if (s.form === 'wall') { used = Math.min(used, s.n); for (let k = 0; k < used; k++) put(k, (k - (used - 1) / 2) * STEP, RELIEF + BACK, 0); const [cx, cz] = at(0, (RELIEF + DEPTH) / 2); area(floor, cx, cz, used * STEP, RELIEF + DEPTH, s.turn, name); if (s.sign) signs.push({ floor, at: at(0, 1.75), turn: s.turn ?? 0, y: high }); }
    if (s.form === 'island') { const n = Math.ceil(used / 2), off = 0.7; for (let k = 0; k < used; k++) put(k, k < n ? (k - (n - 1) / 2) * STEP : ((n - 1) / 2 - (k - n)) * STEP, k < n ? off : -off, k < n ? 0 : 180);      // along the front, then round the end and back
      for (let k = 0; k < n; k++) spines.push({ floor, at: at((k - (n - 1) / 2) * STEP, 0), turn: s.turn ?? 0 }); for (const e of [-1, 1]) ends.push({ floor, at: at(e * n * STEP / 2, 0), turn: r3((s.turn ?? 0) + (e < 0 ? 180 : 0)) }); area(floor, x0, z0, n * STEP + 0.6, 2 * (off + 0.75), s.turn, name); if (s.sign) signs.push({ floor, at: at(0, 0), turn: s.turn ?? 0, y: high, both: true }); }
    if (s.form === 'pillar') { pillars.push({ floor, at: [x0, z0] }); if (s.n > 4) problems.push(`${name}: four machines fit around a pillar`); for (let k = 0; k < Math.min(used, 4); k++) { const a = k * Math.PI / 2; put(k, Math.sin(a) * 1.14, Math.cos(a) * 1.14, k * 90); } { const far = (k) => s.n > k ? 1.89 : 0.65, w = far(1) + far(3), d = far(0) + far(2); area(floor, x0 + (far(1) - far(3)) / 2, z0 + (far(0) - far(2)) / 2, w, d, 0, name); } }      // front, right, back, left
    if (s.sign) { const f = s.got[0]?.for; signs.at(-1).text = typeof s.sign === 'string' ? s.sign : titles[f] ?? ''; }
  }
  // ---- can people walk?
  const H = L.half, deep = L.deep, ride = L.ride, up = (f) => f === 2 ? UPPER : 0; for (const b of boxes) if (b[1] < -H - 0.01 || b[2] > H + 0.01 || b[3] < -deep - 0.01 || b[4] > up(b[0]) + 0.01) problems.push(`${b[5]} doesn't fit into the room`);
  for (const p of L.props ?? []) { const [w, , d] = p.size, [mx, mz] = p.middle ?? [0, 0], t = rad(p.turn); area(p.floor, p.at[0] + mx * Math.cos(t) + mz * Math.sin(t), p.at[1] - mx * Math.sin(t) + mz * Math.cos(t), w, d, p.turn, `"${p.model}"`); if (p.loose) boxes.pop(); }
  const all = [...boxes]; for (const f of [1, 2]) all.push([f, ride.x - 1.5, ride.x + 1.5, ride.z - 11.4, ride.z, 'the escalators']); for (const o of L.openings) all.push([2, ...o.x, ...o.z, 'an opening in the floor']);
  for (const d of L.doors) all.push([d.floor, d.x - 1.1, d.x + 1.1, up(d.floor) - 1.5, up(d.floor), 'a way in']); all.push([1, ride.x - 1.5, ride.x + 1.5, ride.z, ride.z + 1.6, 'the way onto the escalators'], [2, ride.x - 1.5, ride.x + 1.5, ride.z - 13.4, ride.z - 11.4, 'the way off the escalators']);
  // something else that stands in the gap closes it
  const filled = (a, b, k) => { const from = Math.min(a[k + 1], b[k + 1]), to = Math.max(a[k], b[k]); return boxes.some((c) => c !== a && c !== b && c[0] === a[0] && c[k] < from + 0.3 && c[k + 1] > to - 0.3 && c[4 - k] < Math.min(a[5 - k], b[5 - k]) && c[5 - k] > Math.max(a[4 - k], b[4 - k])); };
  const soft = (n) => /way |escalator|opening/.test(n); for (let i = 0; i < all.length; i++) for (let j = i + 1; j < all.length; j++) { const a = all[i], b = all[j]; if (a[0] !== b[0] || (soft(a[5]) && soft(b[5]))) continue; const gx = Math.max(a[1] - b[2], b[1] - a[2]), gz = Math.max(a[3] - b[4], b[3] - a[4]); if (gx < -0.01 && gz < -0.01) problems.push(`floor ${a[0]}: ${a[5]} and ${b[5]} stand in each other`); else if (Math.max(gx, gz) < AISLE && Math.max(gx, gz) > 0.3 && Math.min(gx, gz) < 0 && !filled(a, b, gx > gz ? 1 : 3)) problems.push(`floor ${a[0]}: only ${Math.max(gx, gz).toFixed(2)} m between ${a[5]} and ${b[5]}; at least ${AISLE} m, or none`); }
  for (const b of boxes) for (const [gap, wall] of [[b[1] + H, 'the left wall'], [H - b[2], 'the right wall'], [b[3] + deep, 'the back wall']]) if (gap > 0.3 && gap < AISLE) problems.push(`floor ${b[0]}: only ${gap.toFixed(2)} m between ${b[5]} and ${wall}; at least ${AISLE} m, or none`);
  return { problems, notes, data: { half: H, deep, doors: L.doors, ride, openings: L.openings, places, spines, ends, pillars, signs, props: L.props ?? [], free: stands.reduce((n, s) => n + s.n - s.got.length, 0) } };
}
