import arcade_window as W

_every, _once = [], []        # [function, seconds between calls, last call], [function, when, scheduled at]


def schedule_interval(f, interval): _every.append([f, interval, W.now()])
def schedule_once(f, delay): _once.append((f, W.now() + delay, W.now()))


def tick():
    now = W.now()
    for item in _every:
        if now - item[2] >= item[1]: dt = now - item[2]; item[2] = now; item[0](dt)
    for item in [i for i in _once if i[1] <= now]: _once.remove(item); item[0](now - item[2])
