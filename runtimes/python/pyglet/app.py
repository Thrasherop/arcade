import arcade_window as W
from . import clock

windows = []


def run():
    for w in windows: w.dispatch_event("on_resize", w.width, w.height)
    while windows and not W.closed:
        for w in list(windows): w.dispatch_events()
        clock.tick()
        for w in windows: w.dispatch_event("on_draw")
        W.frame()
