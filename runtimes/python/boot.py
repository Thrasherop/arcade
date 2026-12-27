"""Runs an ordinary pygame program in the browser without changing its files.

A desktop game loops forever and never gives the browser a turn. Here pygame.display.flip()
pauses the whole Python program until the next animation frame (this needs JSPI, see the page).
"""
import os, runpy, sys, types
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
pygame.time.wait = pygame.time.delay = lambda ms: (run_sync(js.arcadeSleep(ms)), ms)[1]


def run(main="main.py", args=()):
    os.chdir("/game"); sys.path.insert(0, "/game"); sys.argv = [main, *args]
    try: runpy.run_path("/game/" + main, run_name="__main__")
    except SystemExit as e:
        if e.code not in (None, 0): raise
