"""Runs an ordinary pygame program in the browser without changing its files.

A desktop game loops forever and never gives the browser a turn. Here pygame.display.flip()
pauses the whole Python program until the next animation frame (this needs JSPI, see the page).
"""
import os, runpy, sys, types
os.environ["SDL_MOUSE_FOCUS_CLICKTHROUGH"] = "1"      # the click that brings the window to the front also counts
import js, pygame
from pyodide.ffi import run_sync

W = H = 0
_set_mode, _flip = pygame.display.set_mode, pygame.display.flip
_is_gl = False


def set_mode(size=(0, 0), flags=0, *a, **k):
    global _is_gl
    if size[0] == 0: size = (1280, 720)
    _is_gl = bool(flags & pygame.OPENGL)
    js.arcadeSize(int(size[0]), int(size[1]))
    return _set_mode(size, 0)      # a plain window for input; the 3D goes to its own canvas


def flip():
    if not _is_gl: _flip()
    elif 'OpenGL.GL' in sys.modules: sys.modules['OpenGL.GL'].glFlush()
    run_sync(js.arcadeFrame())


pygame.display.set_mode, pygame.display.flip = set_mode, flip
pygame.display.update = lambda *a: flip()
pygame.display.gl_set_attribute = lambda *a: None
_Info = pygame.display.Info


class Clock:                       # the browser already limits the frame rate, so tick() only measures
    def __init__(self): self.last = js.performance.now(); self.ms = 16; self._fps = 60.0
    def tick(self, fps=0):
        now = js.performance.now(); self.ms = max(1, round(now - self.last)); self.last = now
        self._fps += (1000.0 / self.ms - self._fps) * 0.05; return self.ms
    tick_busy_loop = tick
    def get_time(self): return self.ms
    def get_rawtime(self): return self.ms
    def get_fps(self): return self._fps


pygame.time.Clock = Clock

# A browser has no installed fonts. These free ones answer to the names the games ask for: Selawik has the same
# letter widths as Segoe UI, and Liberation Sans the same as Arial (Arial Black has no such twin). Any other name gets pygame's own font, as on a computer without it.
_FONTS = {"arial": ("LiberationSans-Regular.ttf",) * 2, "arialblack": (None, None), "segoeui": ("selawk.ttf", "selawkb.ttf"), "selawik": ("selawk.ttf", "selawkb.ttf"),
          "consolas": ("DejaVuSansMono.ttf", "DejaVuSansMono-Bold.ttf"), "dejavusansmono": ("DejaVuSansMono.ttf", "DejaVuSansMono-Bold.ttf")}


def match_font(name, bold=False, italic=False):
    for n in name.split(",") if isinstance(name, str) else name or ():
        n = (n.decode() if isinstance(n, bytes) else n).lower().replace(" ", "").replace("-", "")
        if n in _FONTS: f = _FONTS[n][bool(bold)]; return f and "/arcade/fonts/" + f
    return None


def SysFont(name, size, bold=False, italic=False, constructor=None):
    path = match_font(name, bold, italic); f = (constructor or (lambda p, s, *a: pygame.font.Font(p, s)))(path, int(size), bold, italic)
    if bold and not path: f.set_bold(True)
    if italic: f.set_italic(True)
    return f


pygame.font.match_font, pygame.font.SysFont = match_font, SysFont
pygame.time.wait = pygame.time.delay = lambda ms: (run_sync(js.arcadeSleep(ms)), ms)[1]


def run(main="main.py", args=()):
    os.chdir("/game"); sys.path.insert(0, "/game"); sys.argv = [main, *args]
    try: runpy.run_path("/game/" + main, run_name="__main__")
    except SystemExit as e:
        if e.code not in (None, 0): raise
