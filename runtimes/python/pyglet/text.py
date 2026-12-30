import pygame
from .gl import *
from OpenGL.GL import _fixed as F

_made = {}          # (text, font, pixels) -> (texture, width, height, height above the line, below it)


def _picture(text, name, px):
    k = (text, name, px)
    if k not in _made:
        if len(_made) > 60: glDeleteTextures([_made.pop(next(iter(_made)))[0]])
        pygame.font.init(); f = pygame.font.SysFont(name, px); s = f.render(text, True, (255, 255, 255)); w, h = s.get_size(); t = glGenTextures(1); glBindTexture(GL_TEXTURE_2D, t)
        glTexImage2D(GL_TEXTURE_2D, 0, GL_RGBA, w, h, 0, GL_RGBA, GL_UNSIGNED_BYTE, pygame.image.tobytes(s, "RGBA", True)); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MIN_FILTER, GL_LINEAR); glTexParameteri(GL_TEXTURE_2D, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        _made[k] = (t, w, h, f.get_ascent(), abs(f.get_descent()))
    return _made[k]


class Label:
    """One line of text. Sizes and places are worked out like pyglet does."""
    def __init__(self, text="", font_name=None, font_size=12, x=0, y=0, anchor_x="left", anchor_y="baseline", color=(255, 255, 255, 255)):
        self.text, self.font_name, self.font_size, self.x, self.y, self.anchor_x, self.anchor_y, self.color = text, font_name, font_size, x, y, anchor_x, anchor_y, color
    def draw(self):
        if not self.text: return
        t, w, h, up, down = _picture(self.text, self.font_name, self.font_size * 96 // 72)
        x = self.x - {"left": 0, "center": w // 2, "right": w}[self.anchor_x]
        y = self.y + {"top": 0, "baseline": up, "bottom": h, "center": up // 2 + down // 4}[self.anchor_y] - h
        was, blend, textured = F.color, F.blend, F.caps[GL_TEXTURE_2D]
        glEnable(GL_BLEND); glBlendFunc(GL_SRC_ALPHA, GL_ONE_MINUS_SRC_ALPHA); glEnable(GL_TEXTURE_2D); glBindTexture(GL_TEXTURE_2D, t); glColor4f(*(c / 255 for c in self.color))
        glBegin(GL_QUADS)
        for u, v in ((0, 0), (1, 0), (1, 1), (0, 1)): glTexCoord2f(u, v); glVertex2f(x + u * w, y + v * h)
        glEnd(); glColor4f(*was)
        if not textured: glDisable(GL_TEXTURE_2D)
        if not blend: glDisable(GL_BLEND)
