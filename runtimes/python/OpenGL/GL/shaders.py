from . import *
from . import glCreateShader, glShaderSource, glCompileShader, glGetShaderiv, glGetShaderInfoLog, glCreateProgram, glAttachShader, glLinkProgram, glGetProgramiv, glGetProgramInfoLog, GL_COMPILE_STATUS, GL_LINK_STATUS


def compileShader(source, kind):
    s = glCreateShader(kind); glShaderSource(s, source); glCompileShader(s)
    if not glGetShaderiv(s, GL_COMPILE_STATUS): raise RuntimeError(glGetShaderInfoLog(s))
    return s


def compileProgram(*shaders, **_):
    p = glCreateProgram()
    for s in shaders: glAttachShader(p, s)
    glLinkProgram(p)
    if not glGetProgramiv(p, GL_LINK_STATUS): raise RuntimeError(glGetProgramInfoLog(p))
    return p
