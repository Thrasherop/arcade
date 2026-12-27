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
| `showpiece` | `true` for the one game that stands alone in the rotunda at the entrance. Without one, the arcade starts with its first row. |
| `optional` | Skip it with a note if it can't be read. Without this, the build stops, so a registry problem can't quietly remove a game. |
| `digest`, `manifest` | Only for Orrery, which publishes no version numbers: the exact image, and a folder here with its `arcade.json` and cover. |

**3.** `node tools/build.mjs`, then `node tests/check.mjs http://localhost:8124 my-game`.

## Updating, and going back

A daily workflow looks for new releases and opens a pull request that changes one version number. Merge it to update. To go back, list the older version. `node tools/updates.mjs` shows what's new.

## Trying a game before it's released

`games.local.json` (not committed) can point a package at a folder: a game repo's `releases/`, where the listed version is picked, or its `build/` for work in progress.

```json
{ "ghcr.io/thrasherop/my-game": "../games/my-game/build" }
```

`":transcripts": "<folder>"` there shows cleaned transcripts that aren't approved yet, with a note saying so. They never reach the published site.
