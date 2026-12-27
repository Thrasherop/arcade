import math
from .GL import _fixed as F


def gluPerspective(fovy, aspect, near, far):
    t = near * math.tan(math.radians(fovy) / 2); F.glFrustum(-t * aspect, t * aspect, -t, t, near, far)
def gluOrtho2D(l, r, b, t): F.glOrtho(l, r, b, t, -1, 1)
def gluLookAt(ex, ey, ez, cx, cy, cz, ux, uy, uz):
    f = (cx - ex, cy - ey, cz - ez); n = math.sqrt(sum(a * a for a in f)) or 1; f = [a / n for a in f]
    s = (f[1] * uz - f[2] * uy, f[2] * ux - f[0] * uz, f[0] * uy - f[1] * ux); n = math.sqrt(sum(a * a for a in s)) or 1; s = [a / n for a in s]
    u = (s[1] * f[2] - s[2] * f[1], s[2] * f[0] - s[0] * f[2], s[0] * f[1] - s[1] * f[0])
    F.glMultMatrixf([s[0], u[0], -f[0], 0, s[1], u[1], -f[1], 0, s[2], u[2], -f[2], 0, 0, 0, 0, 1]); F.glTranslatef(-ex, -ey, -ez)
def gluNewQuadric(): return object()
def gluDeleteQuadric(q): pass
def gluQuadricNormals(q, n): pass
def gluQuadricTexture(q, n): pass
def gluQuadricDrawStyle(q, n): pass


def _grid(point, slices, stacks):
    for j in range(stacks):
        F.glBegin(8)
        for i in range(slices + 1):
            for k in (j, j + 1):
                (p, n) = point(i / slices, k / stacks); F.glNormal3f(*n); F.glVertex3f(*p)
        F.glEnd()
def gluSphere(q, r, slices, stacks):
    def pt(a, b):
        th = a * 2 * math.pi; ph = b * math.pi; n = (math.sin(ph) * math.cos(th), math.sin(ph) * math.sin(th), math.cos(ph)); return [r * c for c in n], n
    _grid(pt, slices, stacks)
def gluCylinder(q, base, top, h, slices, stacks):
    def pt(a, b):
        th = a * 2 * math.pi; r = base + (top - base) * b; return (r * math.cos(th), r * math.sin(th), h * b), (math.cos(th), math.sin(th), 0)
    _grid(pt, slices, stacks)
def gluDisk(q, inner, outer, slices, loops):
    _grid(lambda a, b: (((inner + (outer - inner) * b) * math.cos(a * 2 * math.pi), (inner + (outer - inner) * b) * math.sin(a * 2 * math.pi), 0), (0, 0, 1)), slices, loops)
def gluErrorString(e): return b""
