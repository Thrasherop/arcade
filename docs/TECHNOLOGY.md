# What was tried

Tested December 26, 2026 with headless Chrome 159 on an ordinary gaming laptop, while other work was running on it. Nobody has played it with a real mouse and speakers yet. Firefox, Safari and real phones were not tested.

## Three ways to play from the room

| Way | Worked? | What I saw |
|---|---|---|
| **Go to the game's page** | Yes, HTML and Godot | Simplest and lightest. Coming back takes about 1 second and puts you at the same cabinet. It breaks the feeling of being in the arcade. |
| **Frame lined up with the screen, then grows** (picked) | Yes, HTML, Godot and Python | Lines up exactly. Keyboard, mouse capture and sound all go to the game. The room stops drawing while the game covers it. |
| **Live picture on the 3D cabinet** | Yes, HTML and Godot | The game is copied onto the cabinet 60 times a second. A Godot game cost 0.03 ms a frame, a plain canvas game 2.5 ms. You can play it with the keyboard, but mouse clicks don't reach it, and two 3D engines run at full speed. |

**The pick:** the frame for playing, and the live picture only as a silent preview for light games. A light game can play itself on its cabinet when you walk up. Try the others with `room/?mode=page` and `room/?mode=texture`.

## The things to look out for

- **Saves: a real problem, now fixed.** All Godot games on one site share one save database. With two open, playing Please Leave a Gap **deleted Dear Odile's save**, even though the games have different names. The arcade now gives every game its own database; the same test keeps both.
- **Mouse capture** works inside the frame. How the cursor is passed between room, menu and game is described and tested in the room kit.
- **Getting out:** F8, the bar at the top, or the game's own Quit. (Holding Esc was dropped: many games use Esc for their menu.)
- **Sound** starts by itself after you press E, because that counts as a click. The test shows the audio running; I couldn't listen to it.
- **Threads:** Godot games must be exported with threads off, which is the default. A threaded game in a frame only starts if the arcade's own pages send two special headers as well.
- **Games made for the desktop renderer** can lose effects. Dear Odile loses its ink outlines. GNOMON looks right.

> The numbers below are from the first version. The way games open is the same; the room now also comes as a 0.2 MB pack that the mall loads while people walk.

## Loading

Godot's engine is about 40 MB, sent as 6 to 7 MB. The build keeps one copy per Godot version, so it's downloaded once.

| First visit, then in this order | Download | 50 Mbps | 10 Mbps |
|---|---|---|---|
| Plain menu | 0.3 MB | 4 s | 4 s |
| 3D room | 7.1 MB | 18 s | 22 s |
| Please Leave a Gap (same engine) | 1.9 MB | 8 s | 10 s |
| Orrery (older engine, its own copy) | 13.1 MB | 11 s | 17 s |
| First Python game | 10.1 MB | 9 s | 16 s |
| Second Python game | under 0.1 MB | 4 s | 4 s |
| Room again | under 0.1 MB | 2 s | 2 s |

Much of the time is the busy laptop starting the engine, not the download.

## Memory

| Open | Page | Graphics |
|---|---|---|
| Room | 320 MB | 240 MB |
| Room + GNOMON | 550 MB | 680 MB |
| GNOMON and Dear Odile side by side, both 60 fps | 710 MB | 1,120 MB |
| After opening and closing six games | 690 MB | 450 MB |

Fine on a normal computer, too much for many phones. Closing a game now frees its graphics memory straight away; before that, three games left 900 MB behind. GNOMON ran at 45 to 50 fps over the room and 60 on its own page.

## Phones

Phones get the plain menu. In a phone-sized test the menu and compare page fit, Orrery responds to touch, and the 3D room works too (drag to look, tap a cabinet), though it's a heavy way in. The platformers need a keyboard, and the menu says so.

## The Python games

They were written for the desktop, but they **do run in the browser**, with their files unchanged. Pyodide runs Python in the page, and small stand-ins written here (`runtimes/python`) turn their OpenGL and moderngl calls into WebGL and answer for the GLFW and pyglet window libraries. High scores and settings are kept.

| Game | In the browser |
|---|---|
| SKYBOUND, SKYHOP, SKYHOP v2, Skybound (Opus 5.6) and its v2, Astra Sky Runner | Plays at about 60 fps |
| SKYBOUND v2 | Plays, 37 to 54 fps |
| Claude Sonnet 4, Claude (May 2025) | Plays |
| GPT-5 (pyglet) | Plays at about 60 fps. It is the copy with two changed lines, because the original doesn't start on Python 3.11 or newer. |
| gpt-oss-20b from LM Studio (GLFW) | Plays at about 60 fps |
| Claude 4, o3 | Runs, but nearly empty, as on the desktop. No Play button. |
| gpt-oss-20b from Ollama (GLFW) | Can't be played, here or on the desktop: its camera never follows the player and every platform is drawn in the same spot, so walking changes nothing you see. In a trial it ran at 60 fps with the same picture. No Play button, and what it alone needs was left out. |
| ChatGPT (July 2025) | Not done. It draws with tkinter, which has no browser version. Would need video or a rewrite. |
| o4-mini and the unfinished Claude one | Never ran anywhere |

"Plays" means it opened, started a level and responded to keys; I didn't play them through.

**GPT-5's and gpt-oss-20b's games** were added on December 29, 2026. They were compared with hidden desktop windows showing the same level, then played by a test bot with real key presses in headless Chrome, on the graphics card (not software rendering): 7 and 4 minutes, 58 to 60 fps, no errors, no growing memory. It finished levels in both. Three things differ from the desktop:

- **Esc.** The browser keeps the Esc that frees the mouse, so the stand-in passes it on and the game pauses. On the desktop, GPT-5's game closes when you press Esc, because it never tells pyglet that it handled the key. Here it shows its own pause screen, since Esc must not end an arcade game.
- **Gaps don't count.** If the page gets no frames for a while (another tab), game time stands still. Otherwise gpt-oss-20b's player falls through the floor.
- **Arial** is Liberation Sans, which has the same letter widths.

**The catch:** they need a browser feature called JSPI. Chrome and Edge have it. Firefox has announced it; Safari's status is unclear. Other browsers get a message saying so.

Other options: a hand-made WebGL port of each game (a rewrite that would no longer be the model's own work), or video and a download (always works, but isn't playable). pygbag would have needed the same OpenGL stand-ins, plus changes to each game's main loop.

Sources: [Chrome's JSPI announcement](https://groups.google.com/a/chromium.org/g/blink-dev/c/w_jCD4gf7Bc), [Firefox's](https://groups.google.com/a/mozilla.org/g/dev-platform/c/8cOxM-dWaNs), [browser support table](https://caniuse.com/wf-wasm-jspi).

## Changes from the rough plan

- "A unique game name keeps saves separate" isn't enough (see Saves).
- One `COPY` line per game became one line in `games.json`, so the engine can be shared and the menu written automatically.
- Its `no-cache` advice is right for games. Engine files are now cached for good, under names that change with their contents.
- Files that didn't change keep their identity between builds, so visitors don't download everything again after each rebuild.
- `index.wasm` for Orrery is 6.3 MB compressed, not 9.
- The `orrery_game` image is already public.

## Docker

The image builds in about 2 minutes and is 98 MB with only Orrery and one small game. It ran with the settings in `deploy/compose.yaml` (read-only disk, almost no privileges), used about 20 MB of memory, and every check passed. All 16 games also passed through the same container with the local files mounted in.

## Not tested

The GitHub workflow, the nginx file, Firefox, Safari, real phones, and playing by hand.
