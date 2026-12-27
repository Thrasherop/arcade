class_name Cabinet
extends Node3D
## One arcade machine, built in code from a catalog entry. It faces +Z.

const SCREEN := Vector2(0.76, 0.475)
const BODY: Array[Vector2] = [Vector2(-0.42, 0), Vector2(0.34, 0), Vector2(0.34, 0.86), Vector2(0.4, 0.92), Vector2(0.14, 1.0), Vector2(0.03, 1.56), Vector2(0.24, 1.62), Vector2(0.24, 1.88), Vector2(-0.42, 1.88)]
const SIDE: Array[Vector2] = [Vector2(-0.45, 0), Vector2(0.38, 0), Vector2(0.38, 0.84), Vector2(0.46, 0.94), Vector2(0.3, 1.06), Vector2(0.16, 1.5), Vector2(0.3, 1.6), Vector2(0.3, 1.94), Vector2(-0.45, 1.94)]

static var body_mat: StandardMaterial3D
var info: Dictionary
var screen: MeshInstance3D
var screen_mat: ShaderMaterial
var cover: Texture2D

static func _extrude(st: SurfaceTool, pts: Array[Vector2], x0: float, x1: float, col: Color) -> void:
	var packed := PackedVector2Array(pts)
	var tri := Geometry2D.triangulate_polygon(packed)
	for s: float in [x0, x1]:
		st.set_normal(Vector3(signf(s - (x0 + x1) * 0.5), 0, 0)); st.set_color(col)
		for i in tri: st.add_vertex(Vector3(s, pts[i].y, pts[i].x))
	for i in pts.size():
		var a := pts[i]; var b := pts[(i + 1) % pts.size()]; var e := (b - a).normalized()
		st.set_normal(Vector3(0, -e.x, e.y)); st.set_color(col)
		for v: Vector3 in [Vector3(x0, a.y, a.x), Vector3(x1, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, a.y, a.x), Vector3(x1, b.y, b.x), Vector3(x0, b.y, b.x)]: st.add_vertex(v)

static func _box(st: SurfaceTool, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var pts: Array[Vector2] = [Vector2(c.z - h.z, c.y - h.y), Vector2(c.z + h.z, c.y - h.y), Vector2(c.z + h.z, c.y + h.y), Vector2(c.z - h.z, c.y + h.y)]
	_extrude(st, pts, c.x - h.x, c.x + h.x, col)

func setup(entry: Dictionary, pixel: Font) -> void:
	info = entry
	var on: bool = entry.get("id", "") != ""
	var main := Color.html(entry.colors[0]) if on else Color(0.1, 0.09, 0.13)
	var accent := Color.html(entry.colors[1]) if on else Color(0.25, 0.22, 0.32)
	if body_mat == null:
		body_mat = StandardMaterial3D.new()
		body_mat.vertex_color_use_as_albedo = true; body_mat.vertex_color_is_srgb = true
		body_mat.roughness = 0.45; body_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_extrude(st, BODY, -0.41, 0.41, Color(0.12, 0.1, 0.17))
	for s: float in [-1.0, 1.0]:
		_extrude(st, SIDE, s * 0.41, s * 0.46, main)
		# stripe and T-molding along the front edge
		_box(st, Vector3(s * 0.463, 1.0, -0.1), Vector3(0.006, 0.16, 0.5), accent)
		_box(st, Vector3(s * 0.463, 0.78, -0.1), Vector3(0.006, 0.07, 0.5), accent.lerp(main, 0.4))
		_box(st, Vector3(s * 0.435, 0.42, 0.385), Vector3(0.05, 0.84, 0.015), accent)
	_box(st, Vector3(0, 0.45, 0.35), Vector3(0.34, 0.42, 0.02), Color(0.16, 0.15, 0.2))
	for s: float in [-0.08, 0.08]: _box(st, Vector3(s, 0.5, 0.365), Vector3(0.05, 0.09, 0.02), Color(0.9, 0.3, 0.15))
	# controls
	_box(st, Vector3(-0.2, 1.0, 0.27), Vector3(0.018, 0.1, 0.018), Color(0.7, 0.7, 0.75))
	_box(st, Vector3(-0.2, 1.06, 0.27), Vector3(0.05, 0.05, 0.05), Color(0.95, 0.15, 0.25))
	for i in 3: _box(st, Vector3(0.06 + i * 0.1, 0.966 + (0.012 if i == 1 else 0.0), 0.27), Vector3(0.05, 0.025, 0.05), [Color(1, 0.8, 0.2), Color(0.2, 0.9, 0.9), Color(1, 0.3, 0.8)][i])
	var body := MeshInstance3D.new(); body.mesh = st.commit(); body.material_override = body_mat; add_child(body)

	# screen: leans back between the two points of the body's screen face
	var lo := Vector3(0, 1.0, 0.14); var hi := Vector3(0, 1.56, 0.03); var up := (hi - lo).normalized()
	screen = MeshInstance3D.new(); var q := QuadMesh.new(); q.size = SCREEN; screen.mesh = q
	screen_mat = ShaderMaterial.new(); screen_mat.shader = preload("res://shaders/screen.gdshader")
	screen.material_override = screen_mat
	screen.transform = Transform3D(Basis(Vector3.RIGHT, up, Vector3.RIGHT.cross(up)), (lo + hi) * 0.5 + Vector3.RIGHT.cross(up) * 0.008)
	add_child(screen)
	show_text_screen(accent, on)

	var mq := MeshInstance3D.new(); var mm := QuadMesh.new(); mm.size = Vector2(0.8, 0.24); mq.mesh = mm; mq.position = Vector3(0, 1.75, 0.246)
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = main.lerp(accent, 0.12) * (1.5 if on else 0.6); mq.material_override = mat; add_child(mq)
	var title: String = entry.title if on else "YOUR GAME"
	_label(title.to_upper(), pixel, Vector3(0, 1.75, 0.252), 0.72, 0.085, accent if on else Color(0.45, 0.4, 0.55))
	if entry.get("model", "") != "": _label(entry.model, null, Vector3(0, 1.655, 0.254), 0.74, 0.045, Color.WHITE)

	# pool of light on the floor, instead of a real light per machine
	if on:
		var pool := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(1.7, 1.5); pool.mesh = pm; pool.position = Vector3(0, 0.012, 0.95)
		var pmat := StandardMaterial3D.new(); pmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; pmat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		var grad := GradientTexture2D.new(); var g := Gradient.new(); g.set_color(0, accent * 0.34); g.set_color(1, Color.BLACK); grad.gradient = g
		grad.fill = GradientTexture2D.FILL_RADIAL; grad.fill_from = Vector2(0.5, 0.35); grad.fill_to = Vector2(0.5, 0.95); grad.width = 64; grad.height = 64
		pmat.albedo_texture = grad; pool.material_override = pmat; add_child(pool)

func _label(t: String, f: Font, pos: Vector3, max_w: float, max_h: float, col: Color) -> void:
	var l := Label3D.new(); l.text = t; l.font_size = 48; l.outline_size = 0 if f else 6; l.modulate = col; l.position = pos
	if f: l.font = f
	var use: Font = f if f else ThemeDB.fallback_font
	var w := use.get_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1, 48).x
	l.pixel_size = minf(max_w / maxf(w, 1.0), max_h / 48.0); l.double_sided = false
	add_child(l)

func show_text_screen(c: Color, on: bool) -> void:
	var g := Gradient.new(); g.set_color(0, c * (0.35 if on else 0.12)); g.set_color(1, Color(0.02, 0.01, 0.05))
	var t := GradientTexture2D.new(); t.gradient = g; t.fill_to = Vector2(0, 1); t.width = 8; t.height = 32
	cover = t; screen_mat.set_shader_parameter("tex", t)

func set_cover(t: Texture2D) -> void:
	cover = t; screen_mat.set_shader_parameter("tex", t)

func set_live(t: Texture2D) -> void:
	screen_mat.set_shader_parameter("tex", t if t else cover)

func corners() -> Array[Vector3]:
	var h := SCREEN * 0.5; var x := screen.global_transform
	return [x * Vector3(-h.x, h.y, 0), x * Vector3(h.x, h.y, 0), x * Vector3(h.x, -h.y, 0), x * Vector3(-h.x, -h.y, 0)]
