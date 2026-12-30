from types import SimpleNamespace
import pygame
import arcade_window as W
from . import app
from .gl import glClear

# Letters and digits have the same numbers in pygame and pyglet.
key = SimpleNamespace(ESCAPE=0xff1b, ENTER=0xff0d, RETURN=0xff0d, SPACE=0x20, **{chr(65 + i): 97 + i for i in range(26)})
mouse = SimpleNamespace(LEFT=1, MIDDLE=2, RIGHT=4)
_KEYS = {pygame.K_ESCAPE: key.ESCAPE, pygame.K_RETURN: key.ENTER}


class Window:
    """One difference from pyglet: there, Esc also closes the window unless the game's own handler returns True.
    In the arcade Esc never ends a game by itself; only the game's own close() does."""
    def __init__(self, width=640, height=480, caption="", resizable=False, config=None):
        self.width, self.height = width, height; self._handlers = {}; self._exclusive = False; W.open(width, height); app.windows.append(self)
    def event(self, f): self._handlers[f.__name__] = f; return f
    def dispatch_event(self, name, *args): f = self._handlers.get(name); return f(*args) if f else None
    def set_vsync(self, on): pass
    def set_exclusive_mouse(self, on=True): self._exclusive = bool(on); W.capture(on)
    def clear(self): glClear(0x4100)
    def close(self): app.windows.remove(self) if self in app.windows else None
    def dispatch_events(self):
        for e in W.events():
            if e.type in (pygame.KEYDOWN, pygame.KEYUP): self.dispatch_event("on_key_press" if e.type == pygame.KEYDOWN else "on_key_release", _KEYS.get(e.key, e.key), 0)
            elif e.type == pygame.MOUSEMOTION:
                at = (0, 0) if self._exclusive else (e.pos[0], self.height - e.pos[1]); held = sum(b for b, on in zip((1, 2, 4), e.buttons) if on)
                if held: self.dispatch_event("on_mouse_drag", *at, e.rel[0], -e.rel[1], held, 0)
                else: self.dispatch_event("on_mouse_motion", *at, e.rel[0], -e.rel[1])
            elif e.type in (pygame.MOUSEBUTTONDOWN, pygame.MOUSEBUTTONUP) and e.button <= 3:
                self.dispatch_event("on_mouse_press" if e.type == pygame.MOUSEBUTTONDOWN else "on_mouse_release", e.pos[0], self.height - e.pos[1], 1 << (e.button - 1), 0)
