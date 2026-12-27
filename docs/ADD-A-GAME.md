# Adding a game

**In the game's repo:** `arcade.json` and a cover (see [MAKE-A-GAME.md](MAKE-A-GAME.md)), and an image with the finished web files in `/srv`. `docs/game-template` has a Dockerfile and a workflow to copy. After the first publish, set the package to public on GitHub.

**In this repo**, one line in `games.json`:

```json
{"id": "my-game", "from": "ghcr.io/thrasherop/my-game:latest"}
```

| Field | Meaning |
|---|---|
| `id` | Same as in the game's `arcade.json`. Also its address: `/play/my-game/`. Don't change it later; saves depend on it. |
| `from` | A public ghcr.io image, or a folder in this repo starting with `./` |
| `path` | Folder inside the image, if not `/srv` |
| `manifest` | A folder here with `arcade.json` and the cover, for games that don't carry their own (Orrery) |
| `compare` | Its entry on the compare page |
| `showpiece` | `true` for the one game that stands alone in the rotunda at the entrance, on the big brass machine. Without one, the arcade starts with its first row. |
| `optional` | Skip it with a note if the image can't be read. Without this, the build stops, so a registry problem can't quietly remove a game. |

Then `node tools/build.mjs` and `node tests/check.mjs http://localhost:8124 my-game`.

To try a game before it's published, add `"my-game": "../path/to/web/files"` to `games.local.json`.

# Prompts and transcripts

The information page of an AI game can show its prompt and the whole conversation. They are never taken straight from the logs:

1. `node tools/clean-transcripts.mjs <source folder> <output folder>` keeps what was asked and answered, drops every command and its output, and replaces paths, names, addresses and keys. It writes `REVIEW.md`: what was replaced, and every line worth a second look.
2. A person reads that part of `REVIEW.md` and the cleaned file.
3. Copy `<entry id>.json` to `compare/transcripts/` and `<entry id>.txt` to `compare/prompts/`, and add the id to `"approved"` in `compare/transcripts.json`.

The build leaves out anything that isn't approved. On your own computer, `":transcripts": "<output folder>"` in `games.local.json` shows them with a note saying they aren't checked. Don't commit unreviewed ones: git remembers them.

# Adding an AI comparison entry

1. `node tools/import-metadata.mjs path/to/metadata.json`. It prints every entry's id. The card and the cabinet appear by themselves.
2. Optional: a public note in `compare/extra.json`, and a picture at `compare/shots/<entry id>.webp`.
3. If it can be played in the browser, add it to `games.json` with `"compare": "<entry id>"`:
   - **Godot:** export for the web (settings in MAKE-A-GAME.md).
   - **Python with pygame and OpenGL or moderngl:** `node tools/make-python-game.mjs <game folder> <output folder> "<title>"`

A new kind of prompt needs one entry in `compare/prompts.json` and one line in `PROMPT` in the import tool.
