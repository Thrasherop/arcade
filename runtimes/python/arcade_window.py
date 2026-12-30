"""What the GLFW and pyglet stand-ins share: the window, its events and its clock, on top of boot.py's pygame."""
import time
import js, pygame
from pyodide.ffi import create_proxy

closed = False
_captured = _had = _lost = False      # the game wants the mouse; it had it; the browser took it back
_last = time.perf_counter(); _clock = 0.0


def open(width, height):
    pygame.display.init(); pygame.display.set_mode((width, height), pygame.OPENGL)
    js.document.addEventListener("pointerlockchange", create_proxy(_lock_changed))


def capture(on):
    global _captured
    _captured = bool(on); pygame.event.set_grab(_captured); pygame.mouse.set_visible(not _captured)


def _lock_changed(_):
    global _had, _lost
    has = bool(js.document.pointerLockElement)
    if _had and not has and _captured and js.document.hasFocus(): _lost = True
    _had = has


def events():
    """pygame's events. The browser keeps the Esc that frees the mouse to itself, so that one is added here."""
    global _lost, closed
    if _lost:
        _lost = False
        for kind in (pygame.KEYDOWN, pygame.KEYUP): yield pygame.event.Event(kind, key=pygame.K_ESCAPE, scancode=pygame.KSCAN_ESCAPE, mod=0)
    for e in pygame.event.get():
        if e.type == pygame.QUIT: closed = True
        else: yield e


def frame(): pygame.display.flip()


def now():
    """Seconds. A page nobody looks at gets no frames, and the first one is slow; such gaps don't count, or the player would fall through the floor."""
    global _last, _clock
    t = time.perf_counter(); _clock += t - _last if t - _last < 0.25 else 1 / 60; _last = t; return _clock
