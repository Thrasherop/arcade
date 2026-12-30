# The Arcade

A website of browser games: a 3D arcade room to walk around in, a plain menu for phones and slow computers, and a page that compares the same game made by different AI models.

- [PLAN.md](PLAN.md): how it fits together
- [docs/ADD-A-GAME.md](docs/ADD-A-GAME.md): adding, updating and going back. How to make a game is in the `game-templates` repo.
- [docs/LAYOUT.md](docs/LAYOUT.md): where the machines stand, and how to move them
- [docs/TECHNOLOGY.md](docs/TECHNOLOGY.md): what was tried and measured
- [docs/DEPLOY.md](docs/DEPLOY.md): putting it on the server

## Run it here

Needs Node 20 or newer, `tar`, Caddy, and Godot 4.7.2 with web export templates (only when the room changes).

```sh
npm ci                                          # the room kit, and the browser for the checks
GODOT=/path/to/godot sh tools/build-room.sh     # exports the 3D room
node tools/build.mjs                            # collects everything into dist/
ARCADE_BIND=127.0.0.1 ARCADE_PORT=8124 ARCADE_ROOT=dist caddy run --config Caddyfile
node tests/check.mjs                            # opens every game in a headless browser
```

The room kit (cursor, menu, walking) comes from [its own repo](https://github.com/Thrasherop/roomkit), at the exact commit in `package-lock.json`. `npm run kit -- ../roomkit` builds with a folder beside this one instead, for trying changes; `npm run kit -- released` goes back.

`games.local.json` (not committed) maps a game's package to a folder, to try it before it's published.

With Docker: `docker build -t arcade . && docker run --rm -p 8124:80 arcade`

## Credits

Fonts: Press Start 2P, Monoton and Audiowide, under the SIL Open Font License (texts in `room/arcade/fonts`). For Python games: Selawik and Liberation Sans (SIL Open Font License) and DejaVu Sans Mono (Bitstream Vera licence), texts in `runtimes/python/fonts`. Python in the browser: Pyodide (MPL 2.0) and pygame-ce (LGPL).
