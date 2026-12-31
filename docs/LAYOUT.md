# Where things stand

The room has two floors, open in the middle, with escalators. What stands where is in `layout.json`; the room itself never has to be edited for it. The build works out every machine's place, writes it into the catalog, and stops if something doesn't fit: a game without a place, stands in each other or in a doorway, or a gap that people could get stuck in (between 0.3 and 1.2 m).

Metres. `x` runs across, 0 is the middle. `z` runs away from the entrances: 0 is the ground floor's front, the back wall is at -24. Upstairs begins at 1.6, because the shopfronts there are less deep.

| | |
|---|---|
| `doors` | The ways in. They must match the shopfronts in the mall. |
| `ride` | Where one steps onto the escalators. They run 11.4 m towards the back. |
| `openings` | Holes in the upper floor. Railings come by themselves. Keep them on the ceiling's grid (3.7 x 4 m); only the edge nearest the entrances may lie up to 2 m past it, where narrower tiles fill the strip. |
| `stands` | Groups of machines, see below |
| `props` | Things that only stand there: a model from `room/arcade/models`, its size, and the text for its sign. `middle` if the model's own middle isn't where its size counts from, `loose` for a small thing that may stand close to others |

## Stands

| `form` | What it is | `at` |
|---|---|---|
| `table` | One game that is a table | Its middle |
| `wall` | Machines side by side with their backs to a wall | The middle of the row, on the wall |
| `island` | Two rows back to back; the second row goes round the end and back, so the order stays easy to follow | Its middle |
| `pillar` | Up to four around a column: front, right, back, left | The column |

`turn` is in degrees; at 0 the front looks towards the entrances. `places` is how many fit, `open` how many of the free ones show an empty machine ("Your game here"), and `sign` hangs a sign over it: `true` for the comparison's own title, or a text.

`for` says which games a stand takes, in this order: `showpiece` (the table), `games` (single games), the id of a comparison's prompt such as `ai-platformers.prompt-1`, or `*` for whatever is left. A comparison that needs more than one stand continues on the next one that names it. So a new game usually needs no change here. If the build says there is no place left, raise `places` or add a stand.

`node tools/build.mjs` says what's wrong, and `node tests/check.mjs` walks up to every machine and rides the escalators.
