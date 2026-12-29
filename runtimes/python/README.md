# Python games in the browser

- `index.html`: the page around a game. `tools/build.mjs` fills it in.
- `boot.py`: lets an ordinary pygame loop run in a page. `pygame.display.flip()` waits for the next frame.
- `OpenGL/`, `moderngl.py`: stand-ins that draw with WebGL. They cover what the current games use, not everything.
- `glfw.py`, `pyglet/`: stand-ins for those two window libraries, on top of `arcade_window.py`, which they share. Only what GPT-5's and gpt-oss-20b's games use.
- `fonts/`: free fonts for games that ask for Segoe UI, Arial or Consolas.
- `runtime.json`: the Pyodide files and their hashes. The build downloads them once.

The build puts all of this in `engine/python-<hash>/`, shared by every Python game.
