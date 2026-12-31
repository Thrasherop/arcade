extends Node3D
## The arcade, as a zone of the room kit: two floors, open in the middle, with its own escalators. Its ways in are at z = 0 on the
## ground floor and at z = 1.6 upstairs, and it runs towards -Z. It stands alone at the arcade's own address, and the mall puts
## the very same zone behind its shopfronts. What stands where comes from catalog.json (made from layout.json), so adding a game
## or moving a machine never means editing this.

const Build := preload("res://kit/build.gd")
const Ride := preload("res://kit/ride.gd")
const Fun := preload("res://arcade/fun.gd")
const UP := 4.6                      # the upper floor
const LOW := 4.2                     # the ground floor's ceiling
const TOP := 3.6                     # and the upper floor's, above it
const OUT := 1.6                     # how much nearer the entrances the upper floor begins
const STEP := 1.75                   # a machine's place
const SCREEN := Vector2(0.76, 0.475)
const LIVE_SIZE := Vector2i(637, 359)   # an odd size, so live.js can recognise this texture
const WALL := -0.56                  # where the wall is, behind a machine
const WAYS := {1: Vector2(2.2, 2.8), 2: Vector2(2.0, 2.05)}      # the ways in: as wide and high as the shopfronts'
const M := "res://arcade/models/"
const DARK := {"dark": "150b26", "plum": "2a1547", "main": "3a1f6b", "accent": "ffb13d", "glow_a": "ff4fd8", "glow_b": "36e2ec", "glow_c": "ffd27a"}

var host: Node3D
var data := {}
var half := 7.4
var deep := 24.0
var plan := {}
var covers := {}                     # url -> the materials waiting for it
var live_tex: ImageTexture
var live_id := ""
var live_mats := {}
var lights: Array[OmniLight3D] = []
var boxes: Array[Dictionary] = []     # machines whose own box is still to be fetched, see docs/CABINET.md
var fetching := 0
var table := {}                      # the table at the entrance: its picture turns to whoever stands at it
var pixel: Font = preload("res://arcade/fonts/PressStart2P-Regular.ttf")
var neon: Font = preload("res://arcade/fonts/Monoton-Regular.ttf")
var plain: Font = preload("res://kit/fonts/Righteous-Regular.ttf")
var wide: Font = preload("res://arcade/fonts/Audiowide-Regular.ttf")

func inside(p: Vector3) -> bool: return absf(p.x) < half and p.z < (OUT if p.y > UP - 1.0 else 0.2) and p.z > -deep - 0.2 and p.y > -1.0 and p.y < UP + TOP + 0.3
func mood() -> Dictionary: return {"sky": Color(0.02, 0.01, 0.05), "ambient": Color(0.74, 0.63, 1.0), "energy": 1.32, "fog": Color(0.09, 0.03, 0.16), "fog_density": 0.012}

func build(h: Node3D, d: Dictionary) -> void:
	host = h; data = d; name = "Arcade"; plan = d.layout; half = plan.half; deep = plan.deep
	live_tex = ImageTexture.create_from_image(Image.create(LIVE_SIZE.x, LIVE_SIZE.y, false, Image.FORMAT_RGBA8))
	var known := {}; var cmp: Variant = d.get("compare")
	for g: Dictionary in d.get("games", []): known[str(g.id)] = g
	if cmp is Dictionary:
		for e: Dictionary in cmp.entries:
			var g: Dictionary = known.get(e.id, {}); known["entry:" + str(e.id)] = {"id": g.get("id", ""), "entry": e.id, "title": e.title, "tagline": str(g.get("tagline", e.get("note", ""))), "model": e.model, "cover": e.cover, "colors": g.colors if g.get("colors") else _model_colors(e.model), "live": g.get("live", false), "cabinet": e.get("cabinet")}
	_shell()
	for p: Dictionary in plan.places:
		var c := _node(p); var g: Dictionary = known.get(str(p.id), {}) if p.id else {}
		if p.get("table", false) and _own_box(g) and g.cabinet.kind == "table": _table(c, g)
		else: _cabinet(c, g)
	for p: Dictionary in plan.spines: Build.solid(_part("spine", p), Vector3(0, 1.31, 0), Vector3(STEP, 2.62, 0.5))      # the machines before it stop one too, but a place can be empty
	for p: Dictionary in plan.ends: var e := _part("spine_end", p); Build.solid(e, Vector3(0.15, 1.3, 0), Vector3(0.3, 2.6, 1.3))
	for p: Dictionary in plan.pillars: Build.solid(_part("pillar", p), Vector3(0, 2.1, 0), Vector3(1.3, 4.2, 1.3))
	for p: Dictionary in plan.props: _prop(p)
	for p: Dictionary in plan.signs: _sign(p)
	_people_and_light()

## The best scores of every game: { "skyhop": [{ "name", "score", "date" }] }. The mall sends them when its shared service is there, and an
## empty list when it goes. Each machine then says who is first.
func scores(all: Dictionary) -> void:
	for t: Dictionary in host.targets:
		var l: Variant = all.get(str(t.get("id", ""))); if not is_instance_valid(t.node) or not is_ancestor_of(t.node) or not (l is Array or t.has("plain")): continue
		if not t.has("plain"): t["plain"] = str(t.get("text", ""))
		t.text = str(t.plain) + ("\nHigh score: %s %s" % [l[0].name, _thousands(int(l[0].score))] if l is Array and not l.is_empty() else "")

func _thousands(n: int) -> String:
	var s := str(n); var i := s.length() - 3
	while i > 0: s = s.insert(i, ","); i -= 3
	return s

func _model_colors(m: String) -> Array:
	var l := m.to_lower()
	return ["#5b2f22", "#ff9e6b"] if "claude" in l else ["#2b2f4a", "#a9b8ff"] if "oss" in l else ["#0f3d38", "#6be8c0"]

## An empty node at a place of the plan.
func _node(p: Dictionary) -> Node3D: var c := Node3D.new(); c.position = Vector3(p.at[0], UP if int(p.floor) == 2 else 0.0, p.at[1]); c.rotation.y = deg_to_rad(float(p.get("turn", 0.0))); add_child(c); return c
func _part(n: String, p: Dictionary, tint := DARK) -> Node3D: var c := _node(p); c.add_child(Build.piece(M + n + ".glb", tint, Vector3(0.5, 1.0, 0.5))); return c

func _prop(p: Dictionary) -> void:
	var c := _part(str(p.model), p); var mid := Vector3(p.middle[0], 0, p.middle[1]) if p.get("middle") else Vector3.ZERO; Build.solid(c, mid + Vector3(0, p.size[1] * 0.5, 0), Vector3(p.size[0], p.size[1], p.size[2])); Build.shade(c, mid, Vector2(p.size[0], p.size[2]), 0.6)
	if p.model in ["soda", "hoops", "claw"]: var fun := Fun.new(); Build.moves(fun); c.add_child(fun); fun.setup(host, str(p.model), c.get_child(0))
	if p.model == "stool": host.add_seat(c, [Vector3(0, 0.7, 0)], {"title": "Stool"})
	if p.model == "booth_bench": Build.solid(c, Vector3(0, 0.76, -0.2), Vector3(1.6, 0.58, 0.24)); host.add_seat(c, [Vector3(-0.4, 0.46, -0.05), Vector3(0.4, 0.46, -0.05)])
	var at := c.find_child("sign", true, false) as Node3D
	if at and p.get("sign"): var l := Build.label(str(p.sign), neon, p.size[0] * 0.62, 0.24 if p.size[0] > 1.5 else 0.12, Color.html("ffd27a"), 1.2); l.position = at.position + Vector3(0, 0, 0.012); c.add_child(l)

## A neon frame with a group's name, hanging over it.
func _sign(p: Dictionary) -> void:
	var c := _part("sign_big", p); c.position.y += float(p.y)
	for side: Array in [["sign", 0.0], ["sign_back", PI]]:
		if side[1] > 0.0 and not p.get("both", false): continue
		var at := c.find_child(side[0], true, false) as Node3D; if at == null: continue
		var l := Build.label(str(p.text), plain, 4.6, 0.3, Color.html("8ff4ff"), 1.15); l.position = at.position + Vector3(0, 0, 0.012 if side[1] == 0.0 else -0.012); l.rotation.y = side[1]; c.add_child(l)

# ---------------------------------------------------------------- the machines

func _own_box(d: Dictionary) -> bool: return d.get("cabinet") is Dictionary

func _cabinet(c: Node3D, d: Dictionary) -> void:
	if d.is_empty():
		_block(c, 1.94, 0.46); var w := Build.piece(M + "cabinet_worn.glb", {"main": "2a2733", "accent": "4a4558"}, Vector3(0.94, 1.94, 0.8)); c.add_child(w); var at := w.find_child("text", true, false) as Node3D
		if at: var t := Build.label("YOUR GAME\nHERE", plain, 0.4, 0.2, Color.html("2a2733")); t.transform = at.transform.orthonormalized().translated_local(Vector3(0, 0, 0.006)); t.basis = Basis(Vector3.RIGHT, Vector3(0, 0.9813, -0.1927), Vector3(0, 0.1927, 0.9813)); c.add_child(t)
		return
	var accent := Color.html((d.colors if d.get("colors") else ["#222233", "#ff4fd8"])[1]); var mat := _screen_mat(accent, d.get("cover")); var spot := {}
	if _own_box(d):
		var k: Dictionary = d.cabinet; _block(c, k.max[1], k.max[2]); _own(c, d, k, mat, spot); _pool(c, accent, float(k.max[2]) + 0.45)
	else: _block(c, 1.94, 0.46); _standard(c, d, mat, spot); _pool(c, accent, 0.95)
	var id: String = d.id if d.get("id", "") != "" else "entry:" + str(d.entry); var playable: bool = d.get("id", "") != "" and d.get("url", "here") != null
	var t := {"id": id, "node": c, "at": Vector3(0, clampf(spot.screen.position.y, 1.2, 1.45), maxf(spot.screen.position.z, 0.3)), "reach": 2.7, "title": str(d.title), "text": str(d.get("tagline", "")) if d.get("tagline") else "", "verb": "play" if playable else "",
		"info": func() -> void: if host.js: host.js.info(id)}
	if playable:
		t["act"] = func() -> void: _coin(); _live(""); host.play({"id": id}, spot.screen, spot.size)
		t["warm"] = func() -> void: if host.js: host.js.warm(id)
	else:
		t["verb"] = "read about it"; t["act"] = t["info"]; t["info"] = null
	if d.get("live") and playable: live_mats[id] = [mat, c]
	host.add_target(t)

## Solid from the wall to the machine's front and as wide as its place, so nobody gets stuck beside or behind one. High enough not to be jumped onto.
func _block(c: Node3D, high: float, front: float) -> void:
	var h := maxf(high, 1.3); Build.solid(c, Vector3(0, h * 0.5, (WALL + front) * 0.5), Vector3(STEP, h, front - WALL))

func _screen_mat(accent: Color, cover: Variant) -> ShaderMaterial:
	var mat := ShaderMaterial.new(); mat.shader = preload("res://arcade/shaders/screen.gdshader")
	var g := Gradient.new(); g.set_color(0, accent * 0.35); g.set_color(1, Color(0.02, 0.01, 0.05)); var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_to = Vector2(0, 1); gt.width = 8; gt.height = 32; mat.set_shader_parameter("tex", gt)
	if cover: covers.get_or_add(str(cover), []).append(mat)
	return mat

func _screen(parent: Node3D, at: Transform3D, size: Vector2, mat: Material, spot: Dictionary) -> void:
	var m := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = size; m.mesh = q; m.transform = at; m.material_override = mat; parent.add_child(m); spot.screen = m; spot.size = size

func _pool(c: Node3D, accent: Color, z: float) -> void:
	var pool := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(1.7, 1.5); pool.mesh = pm; pool.position = Vector3(0, 0.015, z); var ps := StandardMaterial3D.new(); ps.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; ps.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var pg := Gradient.new(); pg.set_color(0, accent * 0.34); pg.set_color(1, Color.BLACK); var pt := GradientTexture2D.new(); pt.gradient = pg; pt.fill = GradientTexture2D.FILL_RADIAL; pt.fill_from = Vector2(0.5, 0.35); pt.fill_to = Vector2(0.5, 0.95); pt.width = 64; pt.height = 64; ps.albedo_texture = pt; pool.material_override = ps; c.add_child(pool)

## The cabinet of a game that brings none.
func _standard(c: Node3D, d: Dictionary, mat: Material, spot: Dictionary) -> void:
	var look: Array = d.colors if d.get("colors") else ["#222233", "#ff4fd8"]; var accent: String = look[1]
	var m := Build.piece(M + "cabinet.glb", {"main": look[0], "accent": accent, "glow_a": accent}, Vector3(0.94, 1.94, 0.8)); c.add_child(m)
	var old := m.find_child("screen", true, false) as Node3D; if old: old.visible = false
	_screen(c, Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0.9813, -0.1927), Vector3(0, 0.1927, 0.9813)), Vector3(0, 1.28, 0.095)), SCREEN, mat, spot)
	var title := Build.label(str(d.title).to_upper(), pixel, 0.72, 0.085, Color.html(accent).lightened(0.2), 1.25); title.position = Vector3(0, 1.755, 0.262); c.add_child(title)
	if d.get("model"): var by := Build.label(d.model, plain, 0.7, 0.05, Color.WHITE); by.position = Vector3(0, 1.66, 0.262); c.add_child(by)

## A game's own box. Where its screen and signs are is in the catalog, so everything works before the model itself has arrived.
func _own(c: Node3D, d: Dictionary, k: Dictionary, mat: Material, spot: Dictionary) -> void:
	var body := Node3D.new(); body.visible = false; Build.moves(body); c.add_child(body); _screen(body, _plate(k.screen), Vector2(k.screen.w, k.screen.h), mat, spot)
	var accent := Color.html((d.colors if d.get("colors") else ["#222233", "#ff4fd8"])[1]); var f: Font = {"neon": neon, "round": plain, "wide": wide}.get(str(k.get("font")), pixel); var tint := Color.html(k.title_color) if k.get("title_color") else accent.lightened(0.2)
	for n: String in ["title", "title_back"]: if k.get(n): _letter(body, k[n], str(d.title).to_upper(), f, tint, 1.25)
	if k.get("maker") and d.get("model"): _letter(body, k.maker, str(d.model), plain, Color.html(k.maker_color) if k.get("maker_color") else Color.WHITE, 1.0)
	boxes.append({"url": str(k.url), "c": c, "body": body, "d": d, "mat": mat, "spot": spot})

func _v(a: Array) -> Vector3: return Vector3(a[0], a[1], a[2])
func _plate(p: Dictionary) -> Transform3D: return Transform3D(Basis(_v(p.right), _v(p.up), _v(p.out)), _v(p.at))
func _letter(to: Node3D, p: Dictionary, t: String, f: Font, col: Color, glow: float) -> void: var l := Build.label(t, f, p.w, p.h, col, glow); l.transform = _plate(p); to.add_child(l)

## Fetches the boxes, the nearest first and three at a time.
func _fetch_boxes(p: Vector3) -> void:
	while fetching < 3 and not boxes.is_empty():
		var best := 0
		for i in boxes.size(): if (boxes[i].c as Node3D).position.distance_squared_to(p) < (boxes[best].c as Node3D).position.distance_squared_to(p): best = i
		var b: Dictionary = boxes.pop_at(best); fetching += 1; var r := HTTPRequest.new(); r.accept_gzip = false; r.download_chunk_size = 1 << 23; add_child(r)      # the browser has unpacked it already
		r.request_completed.connect(func(_a: int, code: int, _h: PackedStringArray, bytes: PackedByteArray) -> void: r.queue_free(); fetching -= 1; _arrived(b, _model(bytes) if code == 200 else null))
		if r.request(host.js.absolute(str(data.get("base", "../")) + b.url)) != OK: r.queue_free(); fetching -= 1; _arrived(b, null)

func _model(bytes: PackedByteArray) -> Node3D:
	var doc := GLTFDocument.new(); var state := GLTFState.new(); if doc.append_from_buffer(bytes, "", state) != OK: return null
	var m := doc.generate_scene(state) as Node3D; if m == null: return null
	for n: String in ["screen", "title", "title_back", "maker"]: var o := m.find_child(n, true, false) as Node3D; if o: o.visible = false
	for o: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		for i in o.mesh.get_surface_count():
			var s := o.mesh.surface_get_material(i) as StandardMaterial3D; if s == null: continue
			s.cull_mode = BaseMaterial3D.CULL_DISABLED; s.metallic = minf(s.metallic, 0.6); s.roughness = maxf(s.roughness, 0.3)      # nothing to mirror in here: real metal would be black
			if s.resource_name.begins_with("glow"): s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; s.albedo_color = s.albedo_color * 1.1; s.disable_fog = true
			else: s.emission_enabled = true; s.emission = s.albedo_color; s.emission_texture = s.albedo_texture; s.emission_energy_multiplier = 0.32      # keeps its colours in the purple light
	return m

## The box is here. If it couldn't be fetched, the standard one stands in.
func _arrived(b: Dictionary, m: Node3D) -> void:
	if m: b.body.add_child(m); m.set_meta("joins", true); b.body.visible = true; host.join(m); return
	if b.d.cabinet.kind == "table": b.body.visible = true; b.body.add_child(Build.box(Vector3(0, 0.38, 0), Vector3(b.d.cabinet.max[0] * 2.0, 0.7, b.d.cabinet.max[2] * 2.0), "plum", DARK)); return
	b.body.queue_free(); _standard(b.c, b.d, b.mat, b.spot)

## The game at the entrance: a table you walk around, with the game lying in its top.
func _table(c: Node3D, d: Dictionary) -> void:
	var k: Dictionary = d.cabinet; var spot := {}; var mat := _screen_mat(Color.html(d.colors[1]), d.get("cover")); mat.set_shader_parameter("scan", 0.0)
	_own(c, d, k, mat, spot); var low := _v(k.min); var high := _v(k.max); Build.solid(c, Vector3((low.x + high.x) * 0.5, 0.65, (low.z + high.z) * 0.5), Vector3(high.x - low.x, 1.3, high.z - low.z)); Build.shade(c, Vector3.ZERO, Vector2(high.x - low.x, high.z - low.z), 0.8)
	table = {"screen": spot.screen, "base": spot.screen.transform, "c": c, "back": false, "mat": mat}
	# a long lamp over it, as over a billiard table, on rods from the ceiling of the floor above
	c.add_child(Build.box(Vector3(0, 3.0, 0), Vector3(1.7, 0.12, 0.34), "dark", DARK)); c.add_child(Build.box(Vector3(0, 2.925, 0), Vector3(1.6, 0.02, 0.26), "glow_c", {"glow_c": "ffe2b0"})); for s: float in [-0.7, 0.7]: c.add_child(Build.box(Vector3(s, (UP + TOP + 2.88) * 0.5, 0), Vector3(0.02, UP + TOP - 3.06, 0.02), "dark", DARK))
	_light(c.position + Vector3(0, 2.7, 0), 5.0, 1.9, Color.html("ffe2b8"))
	var id: String = d.id
	host.add_target({"id": id, "node": c, "at": Vector3(0, high.y, 0), "reach": 3.0, "title": str(d.title), "text": str(d.tagline), "verb": "play", "act": func() -> void: _coin(); _live(""); host.play({"id": id}, spot.screen, spot.size),
		"info": func() -> void: if host.js: host.js.info(id), "warm": func() -> void: if host.js: host.js.warm(id)})

## Whoever stands behind the table sees the picture the right way up too: it fades, turns and comes back.
func _turn_table(p: Vector3) -> void:
	var off: float = ((table.c as Node3D).transform.affine_inverse() * p).z; var back: bool = off < (0.25 if table.back else -0.25)
	if back == table.back: return
	table.back = back; var goal: Transform3D = table.base * Transform3D(Basis(Vector3.BACK, PI if back else 0.0), Vector3.ZERO); var t := create_tween()
	t.tween_method(func(v: float) -> void: table.mat.set_shader_parameter("power", v), 1.0, 0.0, 0.18); t.tween_callback(func() -> void: table.screen.transform = goal); t.tween_method(func(v: float) -> void: table.mat.set_shader_parameter("power", v), 0.0, 1.0, 0.25)

# ---------------------------------------------------------------- the building

func _light(p: Vector3, far: float, much: float, c: Color) -> void: var o := OmniLight3D.new(); o.position = p; o.omni_range = far; o.light_energy = much; o.light_color = c; o.light_specular = 0.3; add_child(o); lights.append(o)

## Floor and ceiling around the openings: the rectangle cut into pieces along every opening's edges.
func _around(z0: float, z1: float) -> Array[Rect2]:
	var xs := [-half, half]; var zs := [z0, z1]; var out: Array[Rect2] = []
	for o: Dictionary in plan.openings: xs.append_array([float(o.x[0]), float(o.x[1])]); zs.append_array([float(o.z[0]), float(o.z[1])])
	xs.sort(); zs.sort()
	for i in zs.size() - 1:
		var from := INF; var y: float = zs[i]; var deep_: float = zs[i + 1] - y
		if deep_ < 0.001: continue
		for j in xs.size():
			var gone := j == xs.size() - 1 or _open(Vector2((xs[j] + xs[mini(j + 1, xs.size() - 1)]) * 0.5, y + deep_ * 0.5))
			if not gone and from == INF: from = xs[j]
			if gone and from != INF: if xs[j] - from > 0.001: out.append(Rect2(from, y, xs[j] - from, deep_)); from = INF
	return out
func _open(p: Vector2) -> bool:
	for o: Dictionary in plan.openings: if p.x > o.x[0] and p.x < o.x[1] and p.y > o.z[0] and p.y < o.z[1]: return true
	return false

func _flat(r: Rect2, y: float, mat: Material, down := false) -> void:
	var m := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = r.size; m.mesh = pm; m.position = Vector3(r.get_center().x, y, r.get_center().y); m.material_override = mat; add_child(m)
	if down: m.rotation.x = PI

func _tiles(n: String, count: int, at: Callable) -> void:
	for i in count:
		var t: Transform3D = at.call(i)
		if t.basis.x == Vector3.ZERO: continue
		var m := MeshInstance3D.new(); m.mesh = Build.mesh_of(M + n + ".glb", DARK) if i == 0 or not has_meta(n) else get_meta(n); set_meta(n, m.mesh); m.transform = t; add_child(m)

func _shell() -> void:
	var carpet := ShaderMaterial.new(); carpet.shader = preload("res://arcade/shaders/carpet.gdshader"); var wide := half * 2.0; var long := deep + OUT
	# ground floor
	_flat(Rect2(-half, -deep, wide, deep), 0.0, carpet); Build.solid(self, Vector3(0, -0.25, -deep * 0.5), Vector3(wide + 1, 0.5, deep + 1))
	# the floor above it, with its edges
	for r in _around(-deep, OUT): _flat(r, UP, carpet); Build.solid(self, Vector3(r.get_center().x, UP - 0.2, r.get_center().y), Vector3(r.size.x, 0.4, r.size.y))
	for o: Dictionary in plan.openings:
		var x0: float = o.x[0]; var x1: float = o.x[1]; var z0: float = o.z[0]; var z1: float = o.z[1]
		for e: Array in [[Vector2(x0, z0), Vector2(x1, z0), Vector2(0, 1)], [Vector2(x0, z1), Vector2(x1, z1), Vector2(0, -1)], [Vector2(x0, z0), Vector2(x0, z1), Vector2(1, 0)], [Vector2(x1, z0), Vector2(x1, z1), Vector2(-1, 0)]]:
			var a: Vector2 = e[0]; var b: Vector2 = e[1]; var n: Vector2 = e[2]; var mid := (a + b) * 0.5; 
			if absf(mid.x) > half - 0.05: add_child(Build.box(Vector3(mid.x + n.x * 0.05, (LOW + UP) * 0.5, mid.y), Vector3(0.1, UP - LOW + 0.02, absf(b.y - a.y)), "main", DARK)); continue      # along the wall: a band between the two floors
			var size := Vector3(absf(b.x - a.x), 0.0, absf(b.y - a.y)); var p := mid + n * 0.015      # 3 cm under the carpet, so no crack is left along the edge
			var round_ := Vector2(minf(half, b.x + 0.03 * absf(n.y)) - maxf(-half, a.x - 0.03 * absf(n.y)), b.y - a.y + 0.06 * absf(n.x)); p.x += (minf(half, b.x + 0.03 * absf(n.y)) + maxf(-half, a.x - 0.03 * absf(n.y))) * 0.5 - mid.x      # and round the corner, but not into a wall
			add_child(Build.box(Vector3(p.x, UP - 0.212, p.y), Vector3(round_.x + 0.09 * absf(n.x), 0.42, round_.y + 0.09 * absf(n.y)), "main", DARK)); p = mid + n * 0.07; add_child(Build.box(Vector3(p.x, UP - 0.2, p.y), size + Vector3(0.02 * absf(n.x), 0.05, 0.02 * absf(n.y)), "glow_a", DARK))
			_rails(a, b, mid)
	# ceilings, in tiles where a whole one fits
	var cols := roundi(wide / 3.7); var rows := roundi(deep / 4.0); var w := wide / cols; var d := deep / rows; var under := Build.mat("dark", DARK)
	for r in _around(-deep, 0.0): _flat(r, LOW - 0.004, under, true)
	_tiles("ceiling", cols * rows, func(i: int) -> Transform3D:
		var x := -half + (i % cols + 0.5) * w; var z := -(floorf(i / float(cols)) + 0.5) * d
		return Transform3D(Basis.from_scale(Vector3(w / 4.0, 1, d / 4.0) * (0.0 if _open(Vector2(x, z)) else 1.0)), Vector3(x, LOW - 0.012, z)))
	for o: Dictionary in plan.openings:      # one that begins past the grid's line leaves a strip in front of it: narrower tiles
		var line := -floorf(-float(o.z[1]) / d) * d; var strip := line - float(o.z[1])
		if strip > 0.05 and strip < d * 0.5: _tiles("ceiling", cols, func(i: int) -> Transform3D: var x := -half + (i + 0.5) * w; return Transform3D(Basis.from_scale(Vector3(w / 4.0, 1, strip / 4.0) * (1.0 if x > o.x[0] and x < o.x[1] else 0.0)), Vector3(x, LOW - 0.012, line - strip * 0.5)))
	var rows_up := roundi(long / 4.0); var du := long / rows_up; _flat(Rect2(-half, -deep, wide, long), UP + TOP + 0.02, under, true); Build.solid(self, Vector3(0, UP + TOP + 0.25, (OUT - deep) * 0.5), Vector3(wide + 1, 0.5, long + 1))
	_tiles("ceiling", cols * rows_up, func(i: int) -> Transform3D: return Transform3D(Basis.from_scale(Vector3(w / 4.0, 1, du / 4.0)), Vector3(-half + (i % cols + 0.5) * w, UP + TOP, OUT - (floorf(i / float(cols)) + 0.5) * du)))
	# walls: the sides, and the back
	for s: float in [-1.0, 1.0]:
		_tiles("wall_low", rows, func(i: int) -> Transform3D: return Transform3D(Basis(Vector3.UP, -s * PI / 2).scaled_local(Vector3(d / 4.0, 1, 1)), Vector3(s * half, 0, -(i + 0.5) * d)))
		_tiles("wall_up", rows_up, func(i: int) -> Transform3D: return Transform3D(Basis(Vector3.UP, -s * PI / 2).scaled_local(Vector3(du / 4.0, 1, 1)), Vector3(s * half, UP, OUT - (i + 0.5) * du)))
		Build.solid(self, Vector3(s * (half + 0.17), 4.1, (OUT - deep) * 0.5), Vector3(0.5, 8.6, long))
	_tiles("wall_low", cols, func(i: int) -> Transform3D: return Transform3D(Basis.from_scale(Vector3(w / 4.0, 1, 1)), Vector3(-half + (i + 0.5) * w, 0, -deep)))
	_tiles("wall_up", cols, func(i: int) -> Transform3D: return Transform3D(Basis.from_scale(Vector3(w / 4.0, 1, 1)), Vector3(-half + (i + 0.5) * w, UP, -deep)))
	Build.solid(self, Vector3(0, 4.1, -deep - 0.09), Vector3(wide, 8.6, 0.5))
	var ride := Ride.new(); add_child(ride); ride.position = Vector3(plan.ride.x, 0, plan.ride.z); ride.setup(host, {"cream": "2a1547", "teal": "36e2ec", "coral": "ff4fd8", "brass": "ff4fd8"})
	_front(1, 0.0, LOW); _front(2, OUT, TOP)

## A railing along one side of an opening, except where the escalators arrive.
func _rails(a: Vector2, b: Vector2, mid: Vector2) -> void:
	var parts: Array = [[a, b]]; var top: float = float(plan.ride.z) - 11.4
	if a.y == b.y and absf(a.y - top) < 0.05:
		var l: float = plan.ride.x - 1.5; var r: float = plan.ride.x + 1.5; parts = [[a, Vector2(l, a.y)], [Vector2(r, a.y), b]]
	for q: Array in parts:
		var from: Vector2 = q[0]; var to: Vector2 = q[1]; var long := from.distance_to(to)
		if long < 0.05: continue
		var along := (to - from) / long; var n := maxi(1, roundi(long)); var turn := 0.0 if absf(along.x) > 0.5 else PI / 2; var c := (from + to) * 0.5
		for i in n: var p := from + along * (i + 0.5) * long / n; var m := MeshInstance3D.new(); m.mesh = get_meta("rail") if has_meta("rail") else Build.mesh_of(M + "rail.glb", DARK); set_meta("rail", m.mesh); m.transform = Transform3D(Basis(Vector3.UP, turn).scaled_local(Vector3(long / n, 1, 1)), Vector3(p.x, UP + 0.004, p.y)); add_child(m)
		for p: Vector2 in [from, to]: if absf(p.x) < half - 0.1: var post := Build.piece(M + "rail_post.glb", DARK, Vector3(0.12, 1.1, 0.12)); post.position = Vector3(p.x, UP + 0.006, p.y); add_child(post)
		Build.rail(self, Vector3(c.x, UP, c.y), Vector2(long if turn == 0.0 else 0.12, 0.12 if turn == 0.0 else long))

## The wall with the ways in. When another room is on the other side they are openings, exactly as wide as the way there; alone, they are doors.
func _front(level: int, z: float, high: float) -> void:
	var y := UP if level == 2 else 0.0; var way: Vector2 = WAYS[level]; var x := -half; var t := 0.12; var walls: Array = []; var open: bool = data.get("open_front", false)
	for d: Dictionary in plan.doors:
		if int(d.floor) != level: continue
		var wide_: float = way.x * 0.5 - 0.002; walls.append([x, d.x - wide_, 0.0]); walls.append([d.x - wide_, d.x + wide_, way.y - 0.002]); x = d.x + wide_      # 2 mm narrower than the way there, and 5 mm into it, so no slit can show between the two
		if not open: _door(Vector3(d.x, y, z - t), way, level)
	walls.append([x, half, 0.0])
	for w: Array in walls:
		var c: float = (w[0] + w[1]) * 0.5; var long: float = w[1] - w[0]; var low: float = w[2]; add_child(Build.box(Vector3(c, y + (low + high) * 0.5, z - t * 0.5 + 0.0025), Vector3(long, high - low, t + 0.005), "plum", DARK)); Build.solid(self, Vector3(c, y + (low + high) * 0.5, z - t * 0.5), Vector3(long, high - low, t + 0.1))
		if low < 2.7: for g: Array in [[2.745, "glow_b"], [2.885, "glow_a"]]: add_child(Build.box(Vector3(c, y + g[0], z - t - 0.01), Vector3(long, 0.05, 0.02), g[1], DARK))
	var l := Build.label("THE ARCADE", neon, 3.0 if level == 1 else 4.4, 0.5, Color.html("ff7fdc"), 1.2); l.position = Vector3(0, y + (2.2 if level == 1 else 1.9), z - t - 0.03); l.rotation.y = PI; add_child(l)

func _door(p: Vector3, way: Vector2, level: int) -> void:
	var door := Node3D.new(); door.position = p; door.rotation.y = PI; add_child(door); Build.solid(door, Vector3(0, way.y * 0.5, -0.1), Vector3(way.x, way.y, 0.3))
	door.add_child(Build.box(Vector3(0, way.y * 0.5, -0.06), Vector3(way.x, way.y, 0.06), "walnut", {"walnut": "4a2a1c"})); for s: float in [-0.25, 0.25]: door.add_child(Build.box(Vector3(s * way.x, way.y * 0.54, -0.02), Vector3(way.x * 0.38, way.y * 0.72, 0.02), "dark", {"dark": "1a2a3e"}))
	var to: Dictionary = data.get("door", {}); var l := Build.label(str(to.get("label", "EXIT")).to_upper(), pixel, 1.7, 0.2, Color.html("80ffa6"), 1.1); l.position = Vector3(0, way.y + (0.22 if level == 2 else 0.35), 0.03); door.add_child(l)
	host.add_target({"id": "door" if level == 1 and p.x < 0 else "door%d%s" % [level, "a" if p.x < 0 else "b"], "node": door, "at": Vector3(0, 1.3, 0), "reach": 2.6, "title": str(to.get("label", "Exit")).capitalize(), "text": "", "verb": "go out", "act": func() -> void: if host.js: host.js.go("door")})

func _people_and_light() -> void:
	var pink := Color(1, 0.55, 0.9); var blue := Color(0.5, 0.75, 1)
	for z: float in [-2.5, -9.0, -15.0, -21.0]: _light(Vector3(-4.4, 3.4, z), 8.0, 2.7, pink); _light(Vector3(2.6, 3.4, z), 8.0, 2.5, blue)
	for z: float in [-1.5, -10.8, -16.8, -22.0]: _light(Vector3(-4.8, UP + 3.0, z), 8.0, 1.9, blue); _light(Vector3(2.4, UP + 3.0, z), 8.0, 1.8, pink)
	var wall := Build.label("THE ARCADE", neon, 8.0, 0.75, Color.html("ff7fdc"), 1.3); wall.position = Vector3(0, 3.5, -deep + 0.2); add_child(wall)
	var big := Build.label("MODEL VS MODEL", neon, 6.0, 0.42, Color.html("ff9be8"), 1.2); big.position = Vector3(half - 0.19, UP + 1.75, -22.0); big.rotation.y = -PI / 2; big.pixel_size *= 0.55; add_child(big)

func watch(p: Vector3, is_here: bool) -> void:
	var near := p.z < 14.0 and p.z > -deep - 4.0 and absf(p.x) < half + 8.0; visible = near      # nothing is drawn while you are elsewhere, and from farther across the hall its roof would show above the shopfronts
	if near and not boxes.is_empty() and host.js: _fetch_boxes(p)
	if near and not covers.is_empty() and host.js: _fetch_covers()
	if near and not table.is_empty() and not host.busy: _turn_table(p)
	for l in lights: l.visible = near and l.position.distance_to(p) < 17.0
	var want := ""
	if is_here and not host.busy:
		for id: String in live_mats: if (live_mats[id][1] as Node3D).position.distance_to(p) < 4.2: want = id
	if want != live_id and not host.busy: _live(want)

func _fetch_covers() -> void:
	var todo := covers; covers = {}
	for u: String in todo: Build.picture(self, host.js.absolute(str(data.get("base", "../")) + u), func(t: Texture2D) -> void: for m: ShaderMaterial in todo[u]: m.set_meta("cover", t); m.set_shader_parameter("tex", t))

func _live(id: String) -> void:
	if live_id != "" and live_mats[live_id][0].has_meta("cover"): live_mats[live_id][0].set_shader_parameter("tex", live_mats[live_id][0].get_meta("cover"))
	live_id = id
	if id != "": live_mats[id][0].set_shader_parameter("tex", live_tex)
	if host.js: host.js.live(id)

func _coin() -> void:
	if host.js and bool(host.js.quiet): return
	var rate := 22050; var n := int(rate * 0.5); var bytes := PackedByteArray(); bytes.resize(n * 2)
	for i in n: var t := float(i) / rate; bytes.encode_s16(i * 2, int((1.0 if fmod(t * (988.0 if t < 0.08 else 1319.0), 1.0) < 0.5 else -1.0) * 8000.0 * exp(-t * 6.0)))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.data = bytes; var p := AudioStreamPlayer.new(); p.stream = w; p.volume_db = -16; add_child(p); p.play(); p.finished.connect(p.queue_free)
