"""Old-style OpenGL (glBegin, matrix stacks, display lists, fog, simple lights) on top of WebGL.

Nothing is drawn right away. Vertices are moved into eye space with numpy and sent in one batch whenever
something that affects drawing changes, because thousands of tiny calls from Python to the browser would be slow.
"""
import math
import numpy as np

IDENT = [1., 0, 0, 0, 0, 1., 0, 0, 0, 0, 1., 0, 0, 0, 0, 1.]
gl = None; hooks = None                      # set by __init__
stacks = {0x1700: [IDENT[:]], 0x1701: [IDENT[:]], 0x1702: [IDENT[:]]}
mode = 0x1700
color = (1., 1., 1., 1.); normal = (0., 0., 1.); uv = (0., 0.)
verts = None; prim = 0; colored = False
rec = None; rec_id = 0; lists = {}
queue = []                                   # (kind, block, matrix, tint)
caps = {0x0B60: False, 0x0DE1: False, 0x0B50: False, 0x0B57: False}   # fog, texture, lighting, color material
fog = {"mode": 0x0800, "density": 1.0, "start": 0.0, "end": 1.0, "color": (0, 0, 0, 0)}
lights = {i: {"on": False, "pos": (0., 0., 1., 0.), "amb": (0, 0, 0, 1), "dif": (1, 1, 1, 1) if i == 0 else (0, 0, 0, 1)} for i in range(8)}
ambient = (.2, .2, .2, 1.); depth_test = False; blend = False; program = 0; program_uses_fixed = False
_prog = None; _buf = None; _u = {}


def recordable(f):
    def g(*a):
        if rec is not None: rec.append((f, a))
        else: f(*a)
    return g


# ---- matrices (column-major lists; plain Python is faster than numpy for these)
def cur(): return stacks[mode][-1]
def mul(m, n): return [m[r] * n[c * 4] + m[4 + r] * n[c * 4 + 1] + m[8 + r] * n[c * 4 + 2] + m[12 + r] * n[c * 4 + 3] for c in range(4) for r in range(4)]
def _proj():
    if mode == 0x1701: flush()
@recordable
def glMatrixMode(m):
    global mode; mode = m
@recordable
def glPushMatrix(): stacks[mode].append(cur()[:])
@recordable
def glPopMatrix(): _proj(); len(stacks[mode]) > 1 and stacks[mode].pop()
@recordable
def glLoadIdentity(): _proj(); stacks[mode][-1] = IDENT[:]
def _flat(m):
    a = np.asarray(m, float); return [float(x) for x in a.reshape(-1)]
@recordable
def glLoadMatrixf(m): _proj(); stacks[mode][-1] = _flat(m)
@recordable
def glMultMatrixf(m): _proj(); stacks[mode][-1] = mul(cur(), _flat(m))
@recordable
def glTranslatef(x, y, z):
    _proj(); m = cur()
    for i in range(4): m[12 + i] += m[i] * x + m[4 + i] * y + m[8 + i] * z
@recordable
def glScalef(x, y, z):
    _proj(); m = cur()
    for i in range(4): m[i] *= x; m[4 + i] *= y; m[8 + i] *= z
@recordable
def glRotatef(a, x, y, z):
    _proj(); n = math.sqrt(x * x + y * y + z * z) or 1.0; x /= n; y /= n; z /= n
    c = math.cos(math.radians(a)); s = math.sin(math.radians(a)); t = 1 - c
    stacks[mode][-1] = mul(cur(), [x*x*t+c, y*x*t+z*s, x*z*t-y*s, 0, x*y*t-z*s, y*y*t+c, y*z*t+x*s, 0, x*z*t+y*s, y*z*t-x*s, z*z*t+c, 0, 0, 0, 0, 1])
@recordable
def glOrtho(l, r, b, t, n, f):
    _proj(); stacks[mode][-1] = mul(cur(), [2/(r-l), 0, 0, 0, 0, 2/(t-b), 0, 0, 0, 0, -2/(f-n), 0, -(r+l)/(r-l), -(t+b)/(t-b), -(f+n)/(f-n), 1])
@recordable
def glFrustum(l, r, b, t, n, f):
    _proj(); stacks[mode][-1] = mul(cur(), [2*n/(r-l), 0, 0, 0, 0, 2*n/(t-b), 0, 0, (r+l)/(r-l), (t+b)/(t-b), -(f+n)/(f-n), -1, 0, 0, -2*f*n/(f-n), 0])


# ---- vertices
def _setcolor(c):
    global color, colored; color = c; colored = True
@recordable
def _reccolor(c): _setcolor(c)
def glColor4f(r, g, b, a=1.0):
    c = (float(r), float(g), float(b), float(a))
    if verts is not None or rec is None: _setcolor(c)
    else: _reccolor(c); _setcolor(c)
glColor3f = glColor4f
def glColor3fv(c): glColor4f(c[0], c[1], c[2])
def glColor4fv(c): glColor4f(*c[:4])
def glColor3ub(r, g, b): glColor4f(r / 255, g / 255, b / 255)
def glColor4ub(r, g, b, a): glColor4f(r / 255, g / 255, b / 255, a / 255)
def glNormal3f(x, y, z):
    global normal; normal = (x, y, z)
def glNormal3fv(v): glNormal3f(*v)
def glTexCoord2f(u, v):
    global uv; uv = (u, v)
def glVertex3f(x, y, z): verts.append((x, y, z, *normal, *color, *uv))
def glVertex2f(x, y): verts.append((x, y, 0.0, *normal, *color, *uv))
def glVertex3fv(v): glVertex3f(v[0], v[1], v[2])
def glVertex2fv(v): glVertex2f(v[0], v[1])
glVertex3d = glVertex3f; glVertex2d = glVertex2i = glVertex2f; glVertex3i = glVertex3f


def glBegin(p):
    global verts, prim, colored; verts = []; prim = p; colored = rec is None


def _triangles(p, n):
    if p == 4: return "t", range(n - n % 3)
    if p == 7: return "t", [i + k for i in range(0, n - 3, 4) for k in (0, 1, 2, 0, 2, 3)]
    if p in (6, 9): return "t", [k for i in range(1, n - 1) for k in (0, i, i + 1)]
    if p == 5: return "t", [k for i in range(n - 2) for k in ((i, i + 1, i + 2) if i % 2 == 0 else (i + 1, i, i + 2))]
    if p == 8: return "t", [k for i in range(0, n - 3, 2) for k in (i, i + 1, i + 3, i, i + 3, i + 2)]
    if p == 1: return "l", range(n - n % 2)
    if p == 3: return "l", [k for i in range(n - 1) for k in (i, i + 1)]
    if p == 2: return "l", [k for i in range(n) for k in (i, (i + 1) % n)]
    return "p", range(n)


def glEnd():
    global verts
    v, verts = verts, None
    if not v: return
    kind, idx = _triangles(prim, len(v))
    a = np.array(v, np.float32)[np.fromiter(idx, np.int32)]
    if not len(a): return
    if rec is not None: rec.append((draw_block, (kind, a, not colored)))
    else: draw_block(kind, a, False)


def draw_block(kind, a, tinted): queue.append((kind, a, stacks[0x1700][-1][:], color if tinted else None))


def glNewList(i, how):
    global rec, rec_id; rec = []; rec_id = i
def glEndList():
    global rec; lists[rec_id] = rec; rec = None
def glCallList(i):
    if rec is not None: rec.append((glCallList, (i,))); return
    for f, a in lists.get(i, ()): f(*a)
def glGenLists(n):
    b = max(lists, default=0) + 1
    for k in range(n): lists.setdefault(b + k, [])
    return b
def glDeleteLists(i, n): [lists.pop(k, None) for k in range(i, i + n)]


# ---- state
def cap(c, on):
    """Returns True when the capability only exists in old OpenGL."""
    global depth_test, blend
    if rec is not None: rec.append((hooks["enable" if on else "disable"], (c,))); return True
    if c == 0x0B71 and depth_test != on: flush(); depth_test = on
    if c == 0x0BE2 and blend != on: flush(); blend = on
    if c in caps:
        if caps[c] != on: flush(); caps[c] = on
        return True
    if 0x4000 <= c < 0x4008:
        if lights[c - 0x4000]["on"] != on: flush(); lights[c - 0x4000]["on"] = on
        return True
    return c in (0x0B20, 0x0B10, 0x0B41, 0x0BA1, 0x8037 - 0x5000, 0x803A, 0x809D)


def _fog(k, v):
    k = {0x0B65: "mode", 0x0B62: "density", 0x0B63: "start", 0x0B64: "end", 0x0B66: "color"}.get(k)
    if k and fog[k] != v: flush(); fog[k] = v
def glFogi(k, v): _fog(k, v)
def glFogf(k, v): _fog(k, float(v))
def glFogfv(k, v): _fog(k, tuple(float(x) for x in v))
glFogiv = glFogfv
def glLightfv(l, k, v):
    flush(); v = tuple(float(x) for x in v); d = lights[l - 0x4000]
    if k == 0x1203:
        m = stacks[0x1700][-1]; d["pos"] = tuple(m[r] * v[0] + m[4 + r] * v[1] + m[8 + r] * v[2] + m[12 + r] * v[3] for r in range(4))
    elif k == 0x1200: d["amb"] = v
    elif k == 0x1201: d["dif"] = v
def glLightModelfv(k, v):
    global ambient; flush(); ambient = tuple(float(x) for x in v)
def glLightf(*a): pass
def glLightModeli(*a): pass
def glColorMaterial(*a): pass
def glMaterialfv(l, k, v): k in (0x1201, 0x1602) and glColor4f(*v)
def glMaterialf(*a): pass
def glShadeModel(*a): pass
def glLineWidth(*a): pass
def glPointSize(*a): pass
def glHint(*a): pass
def glAlphaFunc(*a): pass
def glPolygonMode(*a): pass


VS = """attribute vec4 a_pos; attribute vec3 a_n; attribute vec4 a_col; attribute vec2 a_uv; uniform mat4 P; varying vec4 c; varying vec2 t; varying float z;
void main(){ c=a_col; t=a_uv; z=-a_pos.z; gl_PointSize=3.0; gl_Position=P*a_pos; }"""
FS = """precision highp float; varying vec4 c; varying vec2 t; varying float z; uniform sampler2D s; uniform float useTex; uniform vec4 fogColor; uniform vec4 f;
void main(){ vec4 o=c; if(useTex>0.5) o*=texture2D(s,t);
 float k=f.x<0.5?1.0:f.x<1.5?clamp((f.w-z)/(f.w-f.z),0.0,1.0):f.x<2.5?exp(-f.y*z):exp(-f.y*f.y*z*z);
 gl_FragColor=vec4(mix(fogColor.rgb,o.rgb,clamp(k,0.0,1.0)),o.a); }"""


def _setup():
    global _prog, _buf
    p = gl.createProgram()
    for k, s in ((gl.VERTEX_SHADER, VS), (gl.FRAGMENT_SHADER, FS)):
        o = gl.createShader(k); gl.shaderSource(o, s); gl.compileShader(o); gl.attachShader(p, o)
    for i, n in enumerate(("a_pos", "a_n", "a_col", "a_uv")): gl.bindAttribLocation(p, i, n)
    gl.linkProgram(p); _prog = p; _buf = gl.createBuffer()
    for n in ("P", "useTex", "fogColor", "f"): _u[n] = gl.getUniformLocation(p, n)


def _light(c, n, pos):
    out = c[:, :3] * np.array(ambient[:3], np.float32)
    for d in lights.values():
        if not d["on"]: continue
        L = np.array(d["pos"][:3], np.float32)
        L = L[None, :] - pos[:, :3] if d["pos"][3] else np.broadcast_to(L, n.shape)
        L = L / np.maximum(np.linalg.norm(L, axis=1, keepdims=True), 1e-6)
        out = out + c[:, :3] * (np.array(d["amb"][:3], np.float32) + np.array(d["dif"][:3], np.float32) * np.maximum((n * L).sum(1), 0)[:, None])
    return np.minimum(out, 1.0)


def _build(items):
    sizes = [len(b) for _, b, _, _ in items]; total = sum(sizes); out = np.empty((total, 13), np.float32); at = 0
    ordered = blend or not depth_test
    if not ordered: items = sorted(items, key=lambda q: id(q[1]))
    i = 0; lit = caps[0x0B50] and not program_uses_fixed
    while i < len(items):
        j = i + 1; b = items[i][1]
        while j < len(items) and items[j][1] is b: j += 1
        k = j - i; n = len(b)
        M = np.array([q[2] for q in items[i:j]], np.float32).reshape(k, 4, 4)
        o = out[at:at + k * n].reshape(k, n, 13)
        o[:, :, 0:4] = np.einsum("nc,kcr->knr", np.c_[b[:, :3], np.ones(n, np.float32)], M, optimize=False)
        o[:, :, 4:7] = b[None, :, 3:6]
        if lit:
            nn = np.einsum("nc,kcr->knr", b[:, 3:6], M[:, :3, :3]); o[:, :, 4:7] = nn / np.maximum(np.linalg.norm(nn, axis=2, keepdims=True), 1e-6)
        if items[i][3] is None: o[:, :, 7:11] = b[None, :, 6:10]
        else: o[:, :, 7:11] = np.array([q[3] for q in items[i:j]], np.float32)[:, None, :]
        o[:, :, 11:13] = b[None, :, 10:12]
        at += k * n; i = j
    if lit: out[:, 7:10] = _light(out[:, 7:11], out[:, 4:7], out[:, 0:4])
    return out


def flush():
    global queue
    if not queue: return
    q, queue = queue, []
    if _prog is None: _setup()
    P = hooks["floats"](np.array(stacks[0x1701][-1], np.float32))
    if program_uses_fixed: hooks["fixed_uniforms"](P)
    else:
        gl.useProgram(_prog); gl.uniformMatrix4fv(_u["P"], False, P); gl.uniform1f(_u["useTex"], 1.0 if caps[0x0DE1] else 0.0)
        fm = {0x2601: 1.0, 0x0800: 2.0, 0x0801: 3.0}.get(fog["mode"], 0.0) if caps[0x0B60] else 0.0
        gl.uniform4f(_u["fogColor"], *(tuple(fog["color"]) + (1.0,) * 4)[:4]); gl.uniform4f(_u["f"], fm, fog["density"], fog["start"], fog["end"])
    gl.bindBuffer(0x8892, _buf)
    i = 0
    while i < len(q):
        j = i + 1
        while j < len(q) and q[j][0] == q[i][0]: j += 1
        d = _build(q[i:j]); gl.bufferData(0x8892, hooks["floats"](d), 0x88E0)
        for loc, n, off in ((0, 4, 0), (1, 3, 16), (2, 4, 28), (3, 2, 44)): gl.enableVertexAttribArray(loc); gl.vertexAttribPointer(loc, n, 0x1406, False, 52, off)
        gl.drawArrays({"t": 4, "l": 1, "p": 0}[q[i][0]], 0, len(d)); i = j
    for loc in range(4): gl.disableVertexAttribArray(loc)
    gl.bindBuffer(0x8892, hooks["buffer"]()); hooks["program"]()
