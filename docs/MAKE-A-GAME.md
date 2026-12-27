# Making a game that fits the arcade

Notes for an agent building a game in its own repo.

## Must

- The result is a folder of static files with an `index.html`. No server code.
- **Relative paths only** (`img/a.png`, not `/img/a.png`). The game is served from `/play/<id>/`.
- **Nothing from other sites.** No CDNs, web fonts, analytics or remote APIs; the arcade blocks them. Put everything in the repo.
- Something in the page is a `<canvas>`, or it's a normal HTML page.
- Resize to any window shape.
- **Esc is yours** for menus. **F8 leaves the game**, so don't use F8.
- No local paths, names, emails or keys in any published file.
- `arcade.json` next to `index.html`:

```json
{
  "id": "my-game",
  "title": "My Game",
  "tagline": "One short sentence saying what you do.",
  "engine": "godot",
  "controls": ["keyboard", "mouse", "touch"],
  "phone": false,
  "weight": "medium",
  "cover": "cover.webp",
  "colors": ["#14213d", "#fca311"]
}
```

`engine` is `html`, `godot` or `python`. `weight` is `light`, `medium` or `heavy`. `phone` is true only if it can really be played by touch. The cover is a 640x360 picture of the game being played. `colors` are the cabinet's body and trim.

Optional, for the page people open with I: `"about": ["A sentence or two."]` and `"keys": [["W A S D", "move"], ["Space", "jump"]]`.

## Don't bother with

The arcade adds these itself: a loading screen, a way out, separate saves per game, compression, caching, and sharing the engine. A Quit button works; it returns to the room.

If your game does long work after its page has loaded, say so, or players see a frozen first frame. Only when `window.roomkit` exists:

```js
roomkit.progress(0.4, 'Building the level');   // 0 to 1; the loading screen then waits for one of these:
roomkit.ready();
roomkit.error('No sound device');              // what went wrong, in plain words
```

## HTML games

- Start sound on the first key or click, or the browser blocks it.
- Prefix `localStorage` keys with the game's id. (Only IndexedDB is separated automatically.)
- Optional: `"live": true` shows the game running on its cabinet. It's opened with `?live=1&attract=1`: play itself, silently. Only for light games. `examples/comet-catch` does this.

## Godot games

- Use the **same Godot version as the room (4.7.2)**, so players don't download a second engine.
- Pick the **Compatibility** renderer from the start. The web always uses it, and Forward+ effects such as `hint_normal_roughness_texture`, volumetric fog and SDFGI don't exist there.
- Web export: Thread Support **off**, Extensions Support **off**, Canvas Resize Policy **Adaptive**, file name `index.html`.
- **There are no system fonts on the web.** Symbols missing from your font show as boxes; ship a font that has them.
- `user://` saves work, and are written a moment after the file is closed.
- Capture the mouse in response to a key or click, never at start-up. The player can always free it with Esc, so cope with losing it.
- Keep a 60 fps budget on a modest laptop: directional shadows of 2048 to 4096, and MSAA 2x at most.

## Python games

pygame-ce with PyOpenGL or moderngl works in Chrome and Edge. Keep the usual loop with `pygame.display.flip()`; no async code needed.

- Only the calls in `runtimes/python` exist. A missing one stops with an error naming it, and is usually a line or two to add.
- Shaders: `#version 120`, or `#version 330` without geometry or compute shaders.
- Send geometry in big batches; thousands of small calls per frame are slow.
- Ship your font with the game.

## Check it

Put the folder in the arcade's `games.local.json`, then run `node tools/build.mjs` and `node tests/check.mjs http://localhost:8124 my-game`. It has to start without console errors or missing files. Then open it from the 3D room: play, leave with F8, open it again, and check that your save is still there.
