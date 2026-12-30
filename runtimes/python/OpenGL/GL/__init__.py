"""PyOpenGL calls -> WebGL.

New-style calls (shaders, buffers, textures) map almost one to one and live here; old-style drawing is in _fixed.py.
A call that isn't covered raises a clear error naming it, so gaps are easy to find.
"""
import re
import numpy as np
import js
from pyodide.ffi import to_js
from . import _fixed as F
from ._fixed import *        # glBegin, glTranslatef, ...
from ._fixed import _setcolor

gl = js.arcadeGL
GL2 = bool(getattr(js, "arcadeGL2", False))
_objs = [None]                # OpenGL uses numbers, WebGL uses objects
_locs = [None]
_program = 0; _array = 0
_shader_kind = {}; _prog_fixed = {}; _shader_fixed = {}

for _n in dir(gl):            # constants have the same values in WebGL
    if _n.isupper() or _n.replace("_", "").isalnum() and _n[0].isupper():
        _v = getattr(gl, _n)
        if isinstance(_v, (int, float)) and _n == _n.upper(): globals()["GL_" + _n] = int(_v)
GL_FALSE, GL_TRUE = 0, 1
GL_POINTS, GL_LINES, GL_LINE_LOOP, GL_LINE_STRIP, GL_TRIANGLES, GL_TRIANGLE_STRIP, GL_TRIANGLE_FAN, GL_QUADS, GL_QUAD_STRIP, GL_POLYGON = range(10)
GL_MODELVIEW, GL_PROJECTION, GL_TEXTURE = 0x1700, 0x1701, 0x1702
GL_COMPILE, GL_COMPILE_AND_EXECUTE = 0x1300, 0x1301
GL_FOG, GL_LIGHTING, GL_COLOR_MATERIAL, GL_NORMALIZE, GL_TEXTURE_2D, GL_MULTISAMPLE = 0x0B60, 0x0B50, 0x0B57, 0x0BA1, 0x0DE1, 0x809D
GL_RESCALE_NORMAL, GL_ALPHA_TEST, GL_LINE_SMOOTH, GL_POINT_SMOOTH = 0x803A, 0x0BC0, 0x0B20, 0x0B10
GL_FOG_MODE, GL_FOG_DENSITY, GL_FOG_START, GL_FOG_END, GL_FOG_COLOR, GL_FOG_HINT = 0x0B65, 0x0B62, 0x0B63, 0x0B64, 0x0B66, 0x0C54
GL_EXP, GL_EXP2 = 0x0800, 0x0801
for _i in range(8): globals()[f"GL_LIGHT{_i}"] = 0x4000 + _i
GL_AMBIENT, GL_DIFFUSE, GL_SPECULAR, GL_POSITION, GL_EMISSION, GL_SHININESS, GL_AMBIENT_AND_DIFFUSE = 0x1200, 0x1201, 0x1202, 0x1203, 0x1600, 0x1601, 0x1602
GL_LIGHT_MODEL_AMBIENT, GL_FLAT, GL_SMOOTH = 0x0B53, 0x1D00, 0x1D01
GL_PERSPECTIVE_CORRECTION_HINT, GL_LINE_SMOOTH_HINT, GL_POINT_SMOOTH_HINT, GL_NICEST, GL_FASTEST = 0x0C50, 0x0C52, 0x0C51, 0x1102, 0x1101
GL_CLAMP, GL_RGBA8, GL_LINE, GL_FILL, GL_MODELVIEW_MATRIX, GL_PROJECTION_MATRIX = 0x2900, 0x8058, 0x1B01, 0x1B02, 0x0BA6, 0x0BA7


def _new(o): _objs.append(o); return len(_objs) - 1
def _off(p): return int(getattr(p, "value", p) or 0)      # ctypes.c_void_p or a number
def _bytes(d): return to_js(memoryview(d.tobytes() if hasattr(d, "tobytes") else d).cast("B"))
def _floats(a): return js.Float32Array.new(_bytes(a).buffer)


# Old GLSL reads built-in variables; WebGL has none, so swap in our own.
_BUILTIN = {"gl_ModelViewProjectionMatrix": "(ar_P)", "gl_ModelViewMatrix": "mat4(1.0)", "gl_ProjectionMatrix": "ar_P", "gl_NormalMatrix": "mat3(1.0)",
            "gl_Vertex": "ar_pos", "gl_Normal": "ar_n", "gl_Color": "ar_col", "gl_MultiTexCoord0": "vec4(ar_uv,0.0,1.0)", "ftransform()": "(ar_P*ar_pos)"}
def _glsl(src, kind):
    src = src.decode() if isinstance(src, bytes) else src if isinstance(src, str) else "".join(s.decode() if isinstance(s, bytes) else s for s in src)
    v = re.search(r"#version\s+(\d+)", src); v = int(v.group(1)) if v else 120; body = re.sub(r"^\s*#version.*$", "", src, flags=re.M)
    prec = "precision highp float;\nprecision highp int;\n"
    if v >= 130: return "#version 300 es\n" + prec + "precision highp sampler2D;\nprecision highp sampler2DArray;\n" + body, False
    ext = "#extension GL_OES_standard_derivatives : enable\n" if re.search(r"\b(dFdx|dFdy|fwidth)\b", body) else ""
    used = kind == 0x8B31 and any(k in body for k in _BUILTIN); fogged = "gl_Fog" in body
    if used:
        for k in sorted(_BUILTIN, key=len, reverse=True): body = body.replace(k, _BUILTIN[k])
        body = "attribute vec4 ar_pos; attribute vec3 ar_n; attribute vec4 ar_col; attribute vec2 ar_uv; uniform mat4 ar_P;\n" + body
    if fogged:
        body = "struct ArFog { vec4 color; float density; float start; float end; float scale; }; uniform ArFog ar_fog;\n" + body.replace("gl_Fog", "ar_fog")
    return ext + prec + body, used


def glCreateShader(kind): i = _new(gl.createShader(kind)); _shader_kind[i] = kind; return i
def glShaderSource(s, src): t, _shader_fixed[s] = _glsl(src, _shader_kind[s]); gl.shaderSource(_objs[s], t)
def glCompileShader(s): gl.compileShader(_objs[s])
def glGetShaderiv(s, what): return int(gl.getShaderParameter(_objs[s], what))
def glGetShaderInfoLog(s): return gl.getShaderInfoLog(_objs[s]) or ""
def glDeleteShader(s): gl.deleteShader(_objs[s])
def glCreateProgram(): return _new(gl.createProgram())
def glAttachShader(p, s):
    gl.attachShader(_objs[p], _objs[s])
    if _shader_fixed.get(s): _prog_fixed[p] = True
def glBindAttribLocation(p, i, name): gl.bindAttribLocation(_objs[p], i, name if isinstance(name, str) else name.decode())
def glLinkProgram(p):
    if _prog_fixed.get(p):
        for i, n in enumerate(("ar_pos", "ar_n", "ar_col", "ar_uv")): gl.bindAttribLocation(_objs[p], i, n)
    gl.linkProgram(_objs[p])
def glGetProgramiv(p, what): return int(gl.getProgramParameter(_objs[p], what))
def glGetProgramInfoLog(p): return gl.getProgramInfoLog(_objs[p]) or ""
def glDeleteProgram(p): gl.deleteProgram(_objs[p])
def glUseProgram(p):
    global _program
    F.flush(); _program = int(p); F.program_uses_fixed = bool(_prog_fixed.get(_program)); gl.useProgram(_objs[_program])
def glGetAttribLocation(p, n): return gl.getAttribLocation(_objs[p], n)


_known = {}
def glGetUniformLocation(p, name):
    name = name.decode() if isinstance(name, bytes) else name; k = (p, name)
    if k not in _known:
        loc = gl.getUniformLocation(_objs[p], name)
        if loc is None: _known[k] = -1
        else: _locs.append(loc); _known[k] = len(_locs) - 1
    return _known[k]
def _fixed_uniforms(P):
    gl.useProgram(_objs[_program]); g = lambda n: _u(glGetUniformLocation(_program, n)); f = F.fog
    gl.uniformMatrix4fv(g("ar_P"), False, P)
    gl.uniform4f(g("ar_fog.color"), *(tuple(f["color"]) + (1.0,) * 4)[:4]); gl.uniform1f(g("ar_fog.start"), f["start"]); gl.uniform1f(g("ar_fog.end"), f["end"])
    gl.uniform1f(g("ar_fog.scale"), 1.0 / ((f["end"] - f["start"]) or 1.0)); gl.uniform1f(g("ar_fog.density"), f["density"])


def _u(l): return _locs[l] if l > 0 else None
def glUniform1i(l, a): F.flush(); gl.uniform1i(_u(l), int(a))
def glUniform1f(l, a): F.flush(); gl.uniform1f(_u(l), float(a))
def glUniform2f(l, a, b): F.flush(); gl.uniform2f(_u(l), float(a), float(b))
def glUniform3f(l, a, b, c): F.flush(); gl.uniform3f(_u(l), float(a), float(b), float(c))
def glUniform4f(l, a, b, c, d): F.flush(); gl.uniform4f(_u(l), float(a), float(b), float(c), float(d))
def glUniform3fv(l, n, v): F.flush(); gl.uniform3fv(_u(l), _floats(np.ascontiguousarray(v, np.float32)))
def glUniform4fv(l, n, v): F.flush(); gl.uniform4fv(_u(l), _floats(np.ascontiguousarray(v, np.float32)))
def glUniformMatrix4fv(l, count, transpose, m):
    a = np.asarray(m, np.float32).reshape(-1, 4, 4)
    if transpose: a = a.transpose(0, 2, 1)       # WebGL 1 can't transpose for us
    F.flush(); gl.uniformMatrix4fv(_u(l), False, _floats(np.ascontiguousarray(a)))


def _gen(n, make): r = [_new(make()) for _ in range(n)]; return r[0] if n == 1 else r
def glGenBuffers(n=1): return _gen(n, gl.createBuffer)
def glGenTextures(n=1): return _gen(n, gl.createTexture)
def glGenVertexArrays(n=1): return _gen(n, gl.createVertexArray)
def _ids(a, b): b = a if b is None else b; return [int(x) for x in (b if hasattr(b, "__iter__") else [b])]
def glDeleteBuffers(a, b=None): [gl.deleteBuffer(_objs[i]) for i in _ids(a, b)]
def glDeleteTextures(a, b=None):
    F.flush()
    for i in _ids(a, b): gl.deleteTexture(_objs[i]); _objs[i] = None; _odd.discard(i)      # some games make new ones every frame
def glDeleteVertexArrays(a, b=None): [gl.deleteVertexArray(_objs[i]) for i in _ids(a, b)]
def glBindVertexArray(v): F.flush(); gl.bindVertexArray(_objs[int(v)])
def glBindBuffer(t, b):
    global _array
    if t == 0x8892: _array = int(b)
    gl.bindBuffer(t, _objs[int(b)])
def glBufferData(target, a, b=None, usage=None):
    if usage is None: size, data, usage = (a, None, b) if isinstance(a, int) else (None, a, b)
    else: size, data = a, b
    gl.bufferData(target, size if data is None else _bytes(data), usage)
def glBufferSubData(target, offset, a, b=None): gl.bufferSubData(target, offset, _bytes(b if b is not None else a))
def glEnableVertexAttribArray(i): gl.enableVertexAttribArray(i)
def glDisableVertexAttribArray(i): gl.disableVertexAttribArray(i)
def glVertexAttribPointer(i, n, t, norm, stride, off): gl.vertexAttribPointer(i, n, t, bool(norm), stride, _off(off))
def glDrawArrays(m, first, n): F.flush(); gl.drawArrays(m, first, n)
def glDrawElements(m, n, t, off): F.flush(); gl.drawElements(m, n, t, _off(off))
def glActiveTexture(t): gl.activeTexture(t)
_bound = 0; _odd = set()       # textures whose size isn't a power of two: WebGL 1 has no mipmaps for those
def glGenerateMipmap(t): _bound in _odd or gl.generateMipmap(t)
def glBindTexture(t, x):
    global _bound
    F.flush(); _bound = int(x); gl.bindTexture(t, _objs[_bound])
def glTexParameteri(t, k, v):
    if _bound in _odd and k == 0x2801 and v >= 0x2700: v = 0x2600 | v & 1       # GL_LINEAR_MIPMAP_LINEAR -> GL_LINEAR
    gl.texParameteri(t, k, 0x812F if v == GL_CLAMP else int(v))
glTexParameterf = glTexParameteri
def glTexEnvi(*a): pass
glTexEnvf = glTexEnvi
def glPixelStorei(k, v):
    if k in (0x0CF5, 0x0D05): gl.pixelStorei(k, v)
def glTexImage2D(t, level, internal, w, h, border, fmt, typ, data=None):
    gl.texImage2D(t, level, fmt, w, h, 0, fmt, typ, None if data is None else _bytes(data))
    if not GL2 and ((w & (w - 1)) or (h & (h - 1))):          # WebGL 1 only samples odd sizes with clamping
        _odd.add(_bound)
        gl.texParameteri(t, gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE); gl.texParameteri(t, gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE)
def glTexSubImage2D(t, level, x, y, w, h, fmt, typ, data): F.flush(); gl.texSubImage2D(t, level, x, y, w, h, fmt, typ, _bytes(data))
def glEnable(c): F.cap(c, True) or gl.enable(c)
def glDisable(c): F.cap(c, False) or gl.disable(c)
def glDepthFunc(f): F.flush(); gl.depthFunc(f)
def glDepthMask(b): F.flush(); gl.depthMask(bool(b))
def glBlendFunc(a, b): F.flush(); gl.blendFunc(a, b)
def glCullFace(f): F.flush(); gl.cullFace(f)
def glFrontFace(f): F.flush(); gl.frontFace(f)
def glPolygonOffset(a, b): F.flush(); gl.polygonOffset(a, b)
def glViewport(x, y, w, h): F.flush(); gl.viewport(x, y, w, h)
def glClearColor(r, g, b, a): gl.clearColor(float(r), float(g), float(b), float(a))
def glClearDepth(d): gl.clearDepth(d)
def glClear(m): F.flush(); gl.clear(m)
def glGetError(): return 0
def glFlush(): F.flush()
def glFinish(): F.flush()
def glGetString(w): return b"2.1 WebGL"
def glGetIntegerv(w): v = gl.getParameter(w); return v if isinstance(v, (int, float, type(None))) else list(v)
def glGetFloatv(w): return np.array(F.stacks[0x1701 if w == GL_PROJECTION_MATRIX else 0x1700][-1], np.float32).reshape(4, 4)
glGetDoublev = glGetFloatv

F.gl = gl
F.hooks = {"enable": glEnable, "disable": glDisable, "floats": _floats, "fixed_uniforms": _fixed_uniforms,
           "buffer": lambda: _objs[_array], "program": lambda: gl.useProgram(_objs[_program])}


def __getattr__(name):
    if name.startswith("__"): raise AttributeError(name)
    raise AttributeError(f"{name} is not in the arcade's OpenGL layer yet (runtimes/python/OpenGL/GL)")
