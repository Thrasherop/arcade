# Adding a game

Every game lives in its own repo and publishes numbered releases. The arcade lists which release it uses.

**1. The game's repo.** Start it from the `game-templates` repo: `single` for one game, `comparison` for a group of similar games by different AI models. Its README says the rest. An implementation for an existing group is one more folder there, and nothing changes here.

**2. In this repo**, one line in `games.json`:

```json
{ "from": "ghcr.io/thrasherop/my-game", "version": "1.0.0" }
```

| Field | Meaning |
|---|---|
| `from` | The public package. Its GitHub page must say "Public". |
| `version` | Exactly this release. |
| `showpiece` | `true` for the one game that gets the entrance to itself. It needs a box of its own that is a table (see [CABINET.md](CABINET.md)); without one it stands in the first row. |
| `optional` | Skip it with a note if it can't be read. Without this, the build stops, so a registry problem can't quietly remove a game. |
| `digest`, `manifest` | Only for Orrery, which publishes no version numbers: the exact image, and a folder here with its `arcade.json` and cover. |

**3.** `node tools/build.mjs`, then `node tests/check.mjs http://localhost:8124 my-game`.

## A table of high scores

Only if the game keeps its own best score in the browser: one line in `scores.json` says where, and the highest score to believe. The game itself needs no change. The tables show up in the mall when its shared service runs; without it, nothing of this is used.

## Its box

A release can bring the 3D box the game stands in: `cabinet` in its `arcade.json`, made by whoever made the game. [CABINET.md](CABINET.md) says what it may be and how to check it; the same page is in `game-templates`. The build refuses a box that breaks a rule and says why. For a game whose repo can't have one, put `cabinet.glb` into its folder in `manifests/`, as for Orrery.

## Updating, and going back

A daily workflow looks for new releases and opens a pull request that changes one version number. Merge it to update. To go back, list the older version. `node tools/updates.mjs` shows what's new.

## Trying a game before it's released

`games.local.json` (not committed) can point a package at a folder: a game repo's `releases/`, where the listed version is picked, or its `build/` for work in progress.

```json
{ "ghcr.io/thrasherop/my-game": "../games/my-game/build" }
```

`":transcripts": "<folder>"` there shows cleaned transcripts that aren't approved yet, with a note saying so. They never reach the published site.

## What the information panel shows

`I` at a cabinet, or "Everything about it" on the compare page. For a comparison all of it comes from the group's `metadata.json`, through its release: model and setting and how they are known, dates, where it was run, messages, thinking and working time, how the prompt's wording differed, what was changed by hand, known problems. What isn't recorded says "unknown". The prompt and the transcript have tabs of their own. Releases made before these facts existed show a shorter list.

A transcript is shown only if its game's id is under `approved` in `compare/transcripts.json`. Add an id there after a person has read the cleaned text. A release that contains an unapproved transcript is fine: the build leaves the file out.
