"""A small stand-in for GLFW. Only what the arcade's Python games use."""
import pygame
import arcade_window as W

CONTEXT_VERSION_MAJOR, CONTEXT_VERSION_MINOR, OPENGL_PROFILE, OPENGL_COMPAT_PROFILE = 0x22002, 0x22003, 0x22008, 0x32002
CURSOR, CURSOR_NORMAL, CURSOR_DISABLED = 0x33001, 0x34001, 0x34003
RELEASE, PRESS = 0, 1
KEY_UNKNOWN, KEY_SPACE, KEY_ESCAPE = -1, 32, 256
for _i in range(26): globals()["KEY_" + chr(65 + _i)] = 65 + _i
# GLFW names a key after its place on a US keyboard, like SDL's scancodes.
_KEYS = {pygame.KSCAN_SPACE: KEY_SPACE, pygame.KSCAN_ESCAPE: KEY_ESCAPE, **{pygame.KSCAN_A + i: 65 + i for i in range(26)}}


class _Window: size = (0, 0); key = move = None; x = y = 0.0
_window = None


def init(): return True
def terminate(): pass
def window_hint(hint, value): pass
def swap_interval(n): pass
def make_context_current(window): pass
def destroy_window(window): pass
def create_window(width, height, title, monitor, share):
    global _window
    W.open(width, height); _window = _Window(); _window.size = (width, height); return _window
def get_framebuffer_size(window): return window.size
def set_framebuffer_size_callback(window, f): pass       # the picture keeps its size; the page scales it
def set_key_callback(window, f): window.key = f
def set_cursor_pos_callback(window, f): window.move = f
def set_input_mode(window, mode, value):
    if mode == CURSOR: W.capture(value == CURSOR_DISABLED)
def window_should_close(window): return W.closed
def get_time(): return W.now()
def swap_buffers(window): W.frame()


def poll_events():
    w = _window
    for e in W.events():
        if e.type in (pygame.KEYDOWN, pygame.KEYUP):
            down = e.type == pygame.KEYDOWN; k = _KEYS.get(e.scancode, KEY_UNKNOWN)
            if w.key: w.key(w, k, e.scancode, PRESS if down else RELEASE, 0)
        elif e.type == pygame.MOUSEMOTION and w.move: w.x += e.rel[0]; w.y += e.rel[1]; w.move(w, w.x, w.y)


def __getattr__(name):
    if name.startswith("__"): raise AttributeError(name)
    raise AttributeError(f"{name} is not in the arcade's GLFW layer yet (runtimes/python/glfw.py)")
