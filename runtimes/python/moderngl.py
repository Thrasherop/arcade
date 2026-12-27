"""A small stand-in for moderngl that draws with WebGL 2. Only what the arcade's Python games use."""
import re
import numpy as np
import js
from pyodide.ffi import to_js
from OpenGL.GL import _glsl

gl = js.arcadeGL
NOTHING, BLEND, DEPTH_TEST, CULL_FACE, RASTERIZER_DISCARD, PROGRAM_POINT_SIZE = 0, 1, 2, 4, 8, 16
POINTS, LINES, LINE_LOOP, LINE_STRIP, TRIANGLES, TRIANGLE_STRIP, TRIANGLE_FAN = range(7)
NEAREST, LINEAR = 0x2600, 0x2601
NEAREST_MIPMAP_NEAREST, LINEAR_MIPMAP_NEAREST, NEAREST_MIPMAP_LINEAR, LINEAR_MIPMAP_LINEAR = 0x2700, 0x2701, 0x2702, 0x2703
ZERO, ONE, SRC_COLOR, ONE_MINUS_SRC_COLOR, SRC_ALPHA, ONE_MINUS_SRC_ALPHA, DST_ALPHA, ONE_MINUS_DST_ALPHA = 0, 1, 0x300, 0x301, 0x302, 0x303, 0x304, 0x305
DEFAULT_BLENDING = (SRC_ALPHA, ONE_MINUS_SRC_ALPHA); ADDITIVE_BLENDING = (ONE, ONE)
_CAPS = ((BLEND, 0x0BE2), (DEPTH_TEST, 0x0B71), (CULL_FACE, 0x0B44))
_FORMATS = {1: (0x8229, 0x1903), 2: (0x822B, 0x8227), 3: (0x8051, 0x1907), 4: (0x8058, 0x1908)}


class Error(Exception): pass


def _raw(d): return memoryview(d.tobytes() if hasattr(d, "tobytes") else d).cast("B")
def _js(d): return to_js(_raw(d))


class _Object:
    _free = None
    def release(self):
        if self._free and self.glo is not None: self._free(self.glo); self.glo = None
    def __hash__(self): return id(self)


class Buffer(_Object):
    def __init__(self, data, reserve, dynamic):
        self.glo = gl.createBuffer(); self._free = gl.deleteBuffer; self.usage = 0x88E8 if dynamic else 0x88E4
        gl.bindBuffer(0x8892, self.glo); self.size = reserve or len(_raw(data)); gl.bufferData(0x8892, reserve if data is None else _js(data), self.usage)
    def write(self, data, offset=0): gl.bindBuffer(0x8892, self.glo); gl.bufferSubData(0x8892, offset, _js(data))
    def orphan(self, size=-1): self.size = size if size > 0 else self.size; gl.bindBuffer(0x8892, self.glo); gl.bufferData(0x8892, self.size, self.usage)


_SET = {0x1406: ("f", 1), 0x8B50: ("f", 2), 0x8B51: ("f", 3), 0x8B52: ("f", 4), 0x1404: ("i", 1), 0x8B53: ("i", 2), 0x8B54: ("i", 3), 0x8B55: ("i", 4), 0x8B56: ("i", 1)}
class Uniform:
    def __init__(self, prog, name, kind, count, loc):
        self.prog, self.name, self.kind, self.count, self.loc, self._v = prog, name, kind, count, loc, None
        self.mat = {0x8B5A: 2, 0x8B5B: 3, 0x8B5C: 4}.get(kind); self.type, self.n = _SET.get(kind, ("i", 1))
    @property
    def value(self): return self._v
    @value.setter
    def value(self, v):
        self._v = v; a = np.asarray(v, np.float32 if self.mat or self.type == "f" else np.int32); self.write(a.reshape(-1))
    def write(self, data):
        gl.useProgram(self.prog.glo); raw = _js(np.ascontiguousarray(data) if hasattr(data, "tobytes") else data)
        if self.mat: getattr(gl, f"uniformMatrix{self.mat}fv")(self.loc, False, js.Float32Array.new(raw.buffer))
        else: getattr(gl, f"uniform{self.n}{self.type}v")(self.loc, (js.Float32Array if self.type == "f" else js.Int32Array).new(raw.buffer))


# WebGL has no texture swizzle, so each sampler2D is read through a small function that reorders the colours.
_IDENT = [1., 0, 0, 0, 0, 1., 0, 0, 0, 0, 1., 0, 0, 0, 0, 1.]
_units = {}                  # texture unit -> Texture last bound there
def _swizzled(src):
    names = re.findall(r"^[ 	]*uniform\s+(?:(?:lowp|mediump|highp)\s+)?sampler2D\s+(\w+)\s*;", src, re.M)
    for n in names:
        src = re.sub(rf"\b(?:texture|texture2D)\s*\(\s*{n}\s*,", f"arTex_{n}(", src)
        src = re.sub(rf"(^[ 	]*uniform[^;]*sampler2D\s+{n}\s*;)", rf"\1 uniform mat4 arSw_{n}; vec4 arTex_{n}(vec2 p){{ return arSw_{n}*texture({n},p); }} vec4 arTex_{n}(vec2 p, float b){{ return arSw_{n}*texture({n},p,b); }}", src, count=1, flags=re.M)
    return src
def _matrix(order):          # column-major: result[row] = colour[order[row]]
    m = [0.] * 16
    for row, ch in enumerate(order.upper()):
        if ch in "RGBA": m["RGBA".index(ch) * 4 + row] = 1.
    return m


class Program(_Object):
    def __init__(self, vertex_shader, fragment_shader):
        fragment_shader = _swizzled(fragment_shader)
        self.glo = gl.createProgram(); self._free = gl.deleteProgram
        for kind, src in ((0x8B31, vertex_shader), (0x8B30, fragment_shader)):
            s = gl.createShader(kind); gl.shaderSource(s, _glsl(src, kind)[0]); gl.compileShader(s)
            if not gl.getShaderParameter(s, 0x8B81): raise Error(gl.getShaderInfoLog(s))
            gl.attachShader(self.glo, s)
        gl.linkProgram(self.glo)
        if not gl.getProgramParameter(self.glo, 0x8B82): raise Error(gl.getProgramInfoLog(self.glo))
        self._u = {}; self._sw = {}
        for i in range(gl.getProgramParameter(self.glo, 0x8B86)):
            u = gl.getActiveUniform(self.glo, i); n = u.name.removesuffix("[0]")
            if n.startswith("arSw_"): self._sw[n[5:]] = [gl.getUniformLocation(self.glo, n), None]; continue
            self._u[n] = Uniform(self, n, u.type, u.size, gl.getUniformLocation(self.glo, u.name))
    def _swizzles(self):     # just before drawing: match each sampler to the texture it will read
        for n, s in self._sw.items():
            u = self._u.get(n); t = _units.get((u._v if u else 0) or 0); order = t.swizzle if t else "RGBA"
            if s[1] != order: s[1] = order; gl.uniformMatrix4fv(s[0], False, js.Float32Array.new(to_js(_matrix(order))))
    def __getitem__(self, k): return self._u[k]
    def __setitem__(self, k, v): self._u[k].value = v
    def __contains__(self, k): return k in self._u
    def __iter__(self): return iter(self._u)
    def get(self, k, d=None): return self._u.get(k, d)


class VertexArray(_Object):
    def __init__(self, program, content, index_buffer=None):
        self.program = program; self.glo = gl.createVertexArray(); self._free = gl.deleteVertexArray; self.vertices = -1; self.instances = 1; gl.bindVertexArray(self.glo)
        for buf, fmt, *names in content:
            per = 0; m = re.search(r"/([ivr])$", fmt.strip())
            if m: per = 1 if m.group(1) == "i" else 0; fmt = fmt.strip()[:-2]
            parts = [(int(n or 1), t, int(s or {"f": 4, "i": 4, "u": 4, "x": 1}[t])) for n, t, s in re.findall(r"(\d*)([fiux])(\d?)", fmt)]
            stride = sum(n * s for n, _, s in parts); at = 0; names = list(names); gl.bindBuffer(0x8892, buf.glo)
            for n, t, s in parts:
                if t != "x":
                    loc = gl.getAttribLocation(program.glo, names.pop(0))
                    if loc >= 0:
                        gl.enableVertexAttribArray(loc)
                        if t == "f": gl.vertexAttribPointer(loc, n, {4: 0x1406, 2: 0x140B, 1: 0x1401}[s], s == 1, stride, at)
                        else: gl.vertexAttribIPointer(loc, n, {("i", 4): 0x1404, ("u", 4): 0x1405, ("i", 2): 0x1402, ("u", 2): 0x1403, ("i", 1): 0x1400, ("u", 1): 0x1401}[t, s], stride, at)
                        if per: gl.vertexAttribDivisor(loc, per)
                at += n * s
            if not per: self.vertices = buf.size // stride if self.vertices < 0 else min(self.vertices, buf.size // stride)
        self.index = index_buffer
        if index_buffer: gl.bindBuffer(0x8893, index_buffer.glo); self.vertices = index_buffer.size // 4
        gl.bindVertexArray(None)
    def render(self, mode=TRIANGLES, vertices=-1, first=0, instances=-1):
        n = self.vertices if vertices < 0 else vertices; k = self.instances if instances < 0 else instances
        if n <= 0 or k <= 0: return
        gl.useProgram(self.program.glo); self.program._swizzles(); gl.bindVertexArray(self.glo)
        if self.index: gl.drawElementsInstanced(mode, n, 0x1405, first * 4, k)
        else: gl.drawArraysInstanced(mode, first, n, k)
        gl.bindVertexArray(None)


class Texture(_Object):
    def __init__(self, size, components, data=None, target=0x0DE1):
        self.size, self.components, self.target = size, components, target; self.glo = gl.createTexture(); self._free = gl.deleteTexture; self._bind()
        inner, fmt = _FORMATS[components]; gl.pixelStorei(0x0CF5, 1); d = None if data is None else _js(data)
        if target == 0x0DE1: gl.texImage2D(target, 0, inner, *size, 0, fmt, 0x1401, d)
        else: gl.texImage3D(target, 0, inner, *size, 0, fmt, 0x1401, d)
        self.filter = (LINEAR, LINEAR); self.repeat_x = self.repeat_y = True
    def _bind(self): gl.activeTexture(0x84C0 + 15); gl.bindTexture(self.target, self.glo)
    def _par(self, k, v): self._bind(); gl.texParameteri(self.target, k, v)
    filter = property(lambda s: s._f, lambda s, v: (setattr(s, "_f", v), s._par(0x2801, v[0]), s._par(0x2800, v[1])))
    repeat_x = property(lambda s: s._rx, lambda s, v: (setattr(s, "_rx", v), s._par(0x2802, 0x2901 if v else 0x812F)))
    repeat_y = property(lambda s: s._ry, lambda s, v: (setattr(s, "_ry", v), s._par(0x2803, 0x2901 if v else 0x812F)))
    anisotropy = 1.0; swizzle = "RGBA"
    width = property(lambda s: s.size[0]); height = property(lambda s: s.size[1])
    def build_mipmaps(self, *a): self._bind(); gl.generateMipmap(self.target); self.filter = (LINEAR_MIPMAP_LINEAR, LINEAR)
    def write(self, data, viewport=None):
        self._bind(); gl.pixelStorei(0x0CF5, 1); x, y, w, h = (0, 0, *self.size[:2]) if viewport is None else ((0, 0, *viewport) if len(viewport) == 2 else viewport)
        gl.texSubImage2D(self.target, 0, x, y, w, h, _FORMATS[self.components][1], 0x1401, _js(data))
    def use(self, location=0): _units[location] = self; gl.activeTexture(0x84C0 + location); gl.bindTexture(self.target, self.glo)


class Framebuffer(_Object):
    def __init__(self, ctx, color=(), depth=None, screen=False):
        self.ctx = ctx; self.glo = None if screen else gl.createFramebuffer(); self._free = None if screen else gl.deleteFramebuffer; self.color_attachments = tuple(color)
        if screen: return
        gl.bindFramebuffer(0x8D40, self.glo); self.size = color[0].size[:2]
        for i, c in enumerate(color):
            if isinstance(c, Texture): gl.framebufferTexture2D(0x8D40, 0x8CE0 + i, 0x0DE1, c.glo, 0)
            else: gl.framebufferRenderbuffer(0x8D40, 0x8CE0 + i, 0x8D41, c.glo)
        if depth: gl.framebufferRenderbuffer(0x8D40, 0x8D00, 0x8D41, depth.glo)
        gl.bindFramebuffer(0x8D40, None)
    def use(self): gl.bindFramebuffer(0x8D40, self.glo); self.ctx.fbo = self
    def clear(self, *a, **k): self.use(); self.ctx.clear(*a, **k)
    def read(self, viewport=None, components=3, **k):
        w, h = self.size; out = js.Uint8Array.new(w * h * 4); gl.bindFramebuffer(0x8D40, self.glo); gl.readPixels(0, 0, w, h, 0x1908, 0x1401, out)
        return np.asarray(out.to_py(), np.uint8).reshape(-1, 4)[:, :components].tobytes()


class Renderbuffer(_Object):
    def __init__(self, size, fmt): self.size = size; self.glo = gl.createRenderbuffer(); self._free = gl.deleteRenderbuffer; gl.bindRenderbuffer(0x8D41, self.glo); gl.renderbufferStorage(0x8D41, fmt, *size)


class Context:
    version_code = 330; error = "GL_NO_ERROR"; info = {"GL_RENDERER": "WebGL 2"}
    def __init__(self): self.screen = Framebuffer(self, screen=True); self.screen.size = (gl.drawingBufferWidth, gl.drawingBufferHeight); self.fbo = self.screen; self._vp = (0, 0, *self.screen.size); gl.depthFunc(0x0203); self.extra = None
    viewport = property(lambda s: s._vp, lambda s, v: (setattr(s, "_vp", tuple(v)), gl.viewport(*v)))
    blend_func = property(None, lambda s, v: gl.blendFunc(*v[:2]))
    depth_func = property(None, lambda s, v: gl.depthFunc({"<": 0x201, "<=": 0x203, ">": 0x204, ">=": 0x206, "==": 0x202, "!=": 0x205, "1": 0x207, "0": 0x200}[v]))
    front_face = property(None, lambda s, v: gl.frontFace(0x0900 if v == "cw" else 0x0901))
    cull_face = property(None, lambda s, v: gl.cullFace({"back": 0x0405, "front": 0x0404}.get(v, 0x0408)))
    line_width = point_size = 1.0; multisample = True; wireframe = False
    def enable(self, f): [gl.enable(c) for b, c in _CAPS if f & b]
    def disable(self, f): [gl.disable(c) for b, c in _CAPS if f & b]
    def enable_only(self, f): [(gl.enable if f & b else gl.disable)(c) for b, c in _CAPS]
    def clear(self, red=0.0, green=0.0, blue=0.0, alpha=0.0, depth=1.0, **k): gl.depthMask(True); gl.clearColor(red, green, blue, alpha); gl.clearDepth(depth); gl.clear(0x4100)
    def program(self, vertex_shader, fragment_shader, **k): return Program(vertex_shader, fragment_shader)
    def buffer(self, data=None, reserve=0, dynamic=False): return Buffer(data, reserve, dynamic)
    def vertex_array(self, program, *a, index_buffer=None, **k):
        content = a[0] if len(a) == 1 and isinstance(a[0], (list, tuple)) else a and [(a[0], *_autofmt(program, a[1:]))] or []; return VertexArray(program, content, index_buffer)
    simple_vertex_array = vertex_array
    def texture(self, size, components, data=None, **k): return Texture(tuple(size), components, data)
    def texture_array(self, size, components, data=None, **k): return Texture(tuple(size), components, data, 0x8C1A)
    def renderbuffer(self, size, components=4, samples=0, **k): return Renderbuffer(tuple(size), _FORMATS[components][0])
    def depth_renderbuffer(self, size, samples=0): return Renderbuffer(tuple(size), 0x81A6)
    def framebuffer(self, color_attachments=(), depth_attachment=None): return Framebuffer(self, color_attachments, depth_attachment)
    def copy_framebuffer(self, dst, src):
        gl.bindFramebuffer(0x8CA8, src.glo); gl.bindFramebuffer(0x8CA9, dst.glo); gl.blitFramebuffer(0, 0, *src.size, 0, 0, *dst.size, 0x4000, 0x2600); gl.bindFramebuffer(0x8D40, self.fbo.glo)
    def finish(self): pass
    def release(self): pass


def _autofmt(program, names):
    kinds = {gl.getActiveAttrib(program.glo, i).name: _SET[gl.getActiveAttrib(program.glo, i).type] for i in range(gl.getProgramParameter(program.glo, 0x8B89))}
    return (" ".join(f"{kinds[n][1]}{kinds[n][0]}" for n in names), *names)


def create_context(require=None, **k):
    if not js.arcadeGL2: raise Error("moderngl needs WebGL 2")
    return Context()
create_standalone_context = get_context = create_context
