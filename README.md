# The Arcade

A website of browser games: a 3D arcade room to walk around in, a plain menu for phones and slow computers, and a page that compares the same game made by different AI models.

- [PLAN.md](PLAN.md): how it fits together and what's still to decide
- [docs/ADD-A-GAME.md](docs/ADD-A-GAME.md): adding a game or an AI comparison entry
- [docs/MAKE-A-GAME.md](docs/MAKE-A-GAME.md): rules for a game that fits, written for an agent
- [docs/TECHNOLOGY.md](docs/TECHNOLOGY.md): what was tried and measured
- [docs/DEPLOY.md](docs/DEPLOY.md): putting it on the server

## Run it here

Needs Node 20 or newer, `tar`, Caddy, and Godot 4.7.2 with web export templates (only when the room changes).

```sh
GODOT=/path/to/godot sh tools/build-room.sh     # exports the 3D room
node tools/build.mjs                            # collects everything into dist/
ARCADE_BIND=127.0.0.1 ARCADE_PORT=8124 ARCADE_ROOT=dist caddy run --config Caddyfile
npm install && node tests/check.mjs             # opens every game in a headless browser
```

`games.local.json` (not committed) maps a game's id to a folder, to try a game before it's published.

With Docker: `docker build --build-arg GAMES=$(node tools/digest.mjs) -t arcade . && docker run --rm -p 8124:80 arcade`

## Credits

Fonts: Press Start 2P and Monoton, both under the SIL Open Font License (texts in `room/fonts`). Python in the browser: Pyodide (MPL 2.0) and pygame-ce (LGPL).
