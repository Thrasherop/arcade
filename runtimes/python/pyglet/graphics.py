from .gl import glBegin, glEnd, glVertex2f


def draw(count, mode, *data):
    (fmt, v), = data
    if fmt not in ("v2i", "v2f"): raise NotImplementedError(f"pyglet.graphics.draw with {fmt} is not in the arcade's pyglet layer yet")
    glBegin(mode)
    for i in range(count): glVertex2f(v[2 * i], v[2 * i + 1])
    glEnd()
