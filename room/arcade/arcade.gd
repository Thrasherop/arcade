extends Node3D
## The arcade, as a zone of the room kit. Its way in is at z = 0 and it runs towards -Z.
## It stands alone at the arcade's own address, and the mall puts the very same zone behind its shopfront.
## Everything in it comes from catalog.json, so adding a game never means editing this.

const Build := preload("res://kit/build.gd")
const HALF := 4.4
const HIGH := 3.2
const STEP := 1.75                   # between cabinets
const BAY := 3.5
const SCREEN := Vector2(0.76, 0.475)
const LIVE_SIZE := Vector2i(637, 359)   # an odd size, so live.js can recognise this texture
const FOYER := 7.0                   # how much of the room the table at the entrance gets, when there is one
const WALL := -0.56                  # where the wall is, behind a machine
const M := "res://arcade/models/"
const DARK := {"dark": "150b26", "plum": "2a1547", "glow_a": "ff4fd8", "glow_b": "36e2ec"}

var host: Node3D
var data := {}
var z_end := -10.0
var covers := {}                     # url -> the materials waiting for it
var live_tex: ImageTexture
var live_id := ""
var live_mats := {}
var lights: Array[OmniLight3D] = []
var z_start := 0.0                   # where the rows of cabinets begin
var boxes: Array[Dictionary] = []     # machines whose own box is still to be fetched, see docs/CABINET.md
var fetching := 0
var table := {}                      # the table at the entrance: its picture turns to whoever stands at it
var pixel: Font = preload("res://arcade/fonts/PressStart2P-Regular.ttf")
var neon: Font = preload("res://arcade/fonts/Monoton-Regular.ttf")
var plain: Font = preload("res://kit/fonts/Righteous-Regular.ttf")
var wide: Font = preload("res://arcade/fonts/Audiowide-Regular.ttf")

func inside(p: Vector3) -> bool: return absf(p.x) < HALF and p.z < 0.2 and p.z > z_end - 0.2 and p.y > -1.0 and p.y < 4.0
func mood() -> Dictionary:
	return {"sky": Color(0.02, 0.01, 0.05), "ambient": Color(0.72, 0.6, 1.0), "energy": 1.15, "fog": Color(0.09, 0.03, 0.16), "fog_density": 0.018}

func build(h: Node3D, d: Dictionary) -> void:
	host = h; data = d; name = "Arcade"
	live_tex = ImageTexture.create_from_image(Image.create(LIVE_SIZE.x, LIVE_SIZE.y, false, Image.FORMAT_RGBA8))
	var front: Array = []; var by_entry := {}; var hero := {}
	for g: Dictionary in d.get("games", []):
		if g.get("showpiece", false) and _own_box(g) and g.cabinet.kind == "table": hero = g
		elif g.group: by_entry[g.id] = g
		else: front.append(g)
	if not hero.is_empty(): z_start = -FOYER; _table(hero)
	while front.size() < (4 if hero.is_empty() else 2) or front.size() % 2: front.append({})
	var z := z_start - (2.4 if hero.is_empty() else 1.6)
	z = _row(front, z)
	var cmp: Variant = d.get("compare")
	if cmp is Dictionary:
		z = _arch(z - 0.2, "MODEL VS MODEL")
		for p: Dictionary in cmp.prompts:
			var list: Array = []
			for e: Dictionary in cmp.entries:
				if e.prompt == p.id: var g: Dictionary = by_entry.get(e.id, {}); list.append({"id": g.get("id", ""), "entry": e.id, "title": e.title, "tagline": str(g.get("tagline", e.get("note", ""))), "model": e.model, "cover": e.cover, "colors": g.colors if g.get("colors") else _model_colors(e.model), "live": g.get("live", false), "cabinet": e.get("cabinet")})
			if list.is_empty(): continue
			var l := Build.label(p.title, plain, 5.2, 0.2, Color.html("8ff4ff"), 1.1); l.position = Vector3(0, 2.72, z + 0.3); add_child(l)
			z = _row(list, z - 0.7) - 0.5
	z_end = z - 0.8
	_shell()

func _model_colors(m: String) -> Array:
	var l := m.to_lower()
	return ["#5b2f22", "#ff9e6b"] if "claude" in l else ["#2b2f4a", "#a9b8ff"] if "oss" in l else ["#0f3d38", "#6be8c0"]

func _row(list: Array, z: float) -> float:
	for i in list.size():
		var left := i % 2 == 0; var c := Node3D.new(); c.position = Vector3(-HALF + 0.56 if left else HALF - 0.56, 0, z - floorf(i / 2.0) * STEP); c.rotation.y = PI / 2 if left else -PI / 2; add_child(c); _cabinet(c, list[i])
	return z - ceilf(list.size() / 2.0) * STEP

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
	var body := Node3D.new(); body.visible = false; c.add_child(body); _screen(body, _plate(k.screen), Vector2(k.screen.w, k.screen.h), mat, spot)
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
		var b: Dictionary = boxes.pop_at(best); fetching += 1; var r := HTTPRequest.new(); r.accept_gzip = false; add_child(r)      # the browser has unpacked it already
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
	if m: b.body.add_child(m); b.body.visible = true; return
	if b.d.cabinet.kind == "table": b.body.visible = true; b.body.add_child(Build.box(Vector3(0, 0.38, 0), Vector3(b.d.cabinet.max[0] * 2.0, 0.7, b.d.cabinet.max[2] * 2.0), "plum", DARK)); return
	b.body.queue_free(); _standard(b.c, b.d, b.mat, b.spot)

## The game at the entrance: a table you walk around, with the game lying in its top.
func _table(d: Dictionary) -> void:
	var k: Dictionary = d.cabinet; var c := Node3D.new(); c.position = Vector3(0, 0, z_start * 0.5); add_child(c); var spot := {}; var mat := _screen_mat(Color.html(d.colors[1]), d.get("cover")); mat.set_shader_parameter("scan", 0.0)
	_own(c, d, k, mat, spot); var low := _v(k.min); var high := _v(k.max); Build.solid(c, Vector3((low.x + high.x) * 0.5, 0.65, (low.z + high.z) * 0.5), Vector3(high.x - low.x, 1.3, high.z - low.z)); Build.shade(c, Vector3.ZERO, Vector2(high.x - low.x, high.z - low.z), 0.8)
	table = {"screen": spot.screen, "base": spot.screen.transform, "z": c.position.z, "back": false, "mat": mat}
	# a long lamp low over it, as over a billiard table
	c.add_child(Build.box(Vector3(0, 2.42, 0), Vector3(1.7, 0.12, 0.34), "dark", DARK)); c.add_child(Build.box(Vector3(0, 2.355, 0), Vector3(1.6, 0.02, 0.26), "glow_c", {"glow_c": "ffe2b0"})); for s: float in [-0.7, 0.7]: c.add_child(Build.box(Vector3(s, 2.84, 0), Vector3(0.02, 0.72, 0.02), "dark", DARK))
	var o := OmniLight3D.new(); o.position = c.position + Vector3(0, 2.2, 0); o.omni_range = 4.5; o.light_energy = 1.8; o.light_color = Color.html("ffe2b8"); add_child(o); lights.append(o)
	for s: float in [-1.0, 1.0]: var w := OmniLight3D.new(); w.position = Vector3(s * 3.2, 2.5, c.position.z); w.omni_range = 5.0; w.light_energy = 1.2; w.light_color = Color(1, 0.55, 0.9) if s < 0 else Color(0.5, 0.75, 1); add_child(w); lights.append(w)
	var id: String = d.id
	host.add_target({"id": id, "node": c, "at": Vector3(0, high.y, 0), "reach": 3.0, "title": str(d.title), "text": str(d.tagline), "verb": "play", "act": func() -> void: _coin(); _live(""); host.play({"id": id}, spot.screen, spot.size),
		"info": func() -> void: if host.js: host.js.info(id), "warm": func() -> void: if host.js: host.js.warm(id)})

## Whoever stands behind the table sees the picture the right way up too: it fades, turns and comes back.
func _turn_table(p: Vector3) -> void:
	var off: float = p.z - table.z; var back: bool = off < (0.25 if table.back else -0.25)
	if back == table.back: return
	table.back = back; var goal: Transform3D = table.base * Transform3D(Basis(Vector3.BACK, PI if back else 0.0), Vector3.ZERO); var t := create_tween()
	t.tween_method(func(v: float) -> void: table.mat.set_shader_parameter("power", v), 1.0, 0.0, 0.18); t.tween_callback(func() -> void: table.screen.transform = goal); t.tween_method(func(v: float) -> void: table.mat.set_shader_parameter("power", v), 0.0, 1.0, 0.25)

func _arch(z: float, t: String) -> float:
	var a := Build.piece(M + "arcade_arch.glb", DARK, Vector3(8.8, 3.2, 0.3)); a.position = Vector3(0, 0, z); add_child(a); var at := a.find_child("sign", true, false) as Node3D
	var l := Build.label(t, neon, 4.7, 0.36, Color.html("ff9be8"), 1.2); l.position = (at.position if at else Vector3(0, 2.93, 0.18)) + Vector3(0, 0, 0.02); a.add_child(l)
	for s: float in [-1.0, 1.0]: Build.solid(self, Vector3(s * 3.8, 1.6, z), Vector3(1.2, 3.2, 0.35))
	return z - 1.3

func _shell() -> void:
	var bays := ceili(-z_end / BAY)
	for i in bays:
		for s in 2: var b := Build.piece(M + "arcade_bay.glb", DARK, Vector3(0.1, 0.1, 0.1)); b.position = Vector3(0, 0, -BAY * (i + 0.5)); b.rotation.y = PI * s; add_child(b)
	z_end = -BAY * bays; var mid := z_end * 0.5
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(HALF * 2, -z_end); fl.mesh = pm; fl.position = Vector3(0, 0, z_end * 0.5); var fm := ShaderMaterial.new(); fm.shader = preload("res://arcade/shaders/carpet.gdshader"); fl.material_override = fm; add_child(fl)
	Build.solid(self, Vector3(0, -0.25, z_end * 0.5), Vector3(HALF * 2 + 1, 0.5, -z_end)); Build.solid(self, Vector3(0, HIGH + 0.25, mid), Vector3(HALF * 2 + 1, 0.5, -z_end))
	for s: float in [-1.0, 1.0]: Build.solid(self, Vector3(s * (HALF + 0.25), 1.6, z_end * 0.5), Vector3(0.5, 3.4, -z_end))
	add_child(Build.box(Vector3(0, 1.6, z_end + 0.02), Vector3(HALF * 2, 3.2, 0.08), "plum", DARK)); Build.solid(self, Vector3(0, 1.6, z_end - 0.2), Vector3(HALF * 2, 3.4, 0.5))
	var end := Build.label("THE ARCADE", neon, 6.0, 0.8, Color.html("ff7fdc"), 1.2); end.position = Vector3(0, 2.0, z_end + 0.08); add_child(end)
	var z := z_start - 2.5 if z_start < 0.0 else -2.5
	while z > z_end:
		var o := OmniLight3D.new(); o.position = Vector3(0, 2.7, z); o.omni_range = 7.5; o.light_energy = 2.2; o.light_color = Color(1, 0.55, 0.9) if lights.size() % 2 == 0 else Color(0.5, 0.75, 1); add_child(o); lights.append(o); z -= 5.0
	# the way in: an opening when another room is on the other side, a door when this room stands alone
	if data.get("open_front", false):
		for s: float in [-1.0, 1.0]: add_child(Build.box(Vector3(s * 2.78, 1.6, -0.06), Vector3(3.26, 3.2, 0.12), "plum", DARK)); Build.solid(self, Vector3(s * 2.78, 1.6, -0.06), Vector3(3.26, 3.2, 0.2))
		add_child(Build.box(Vector3(0, 3.02, -0.06), Vector3(2.4, 0.36, 0.12), "plum", DARK)); return
	add_child(Build.box(Vector3(0, 1.6, -0.02), Vector3(HALF * 2, 3.2, 0.08), "plum", DARK)); Build.solid(self, Vector3(0, 1.6, 0.2), Vector3(HALF * 2, 3.4, 0.5))
	var door := Node3D.new(); door.position = Vector3(0, 0, -0.08); door.rotation.y = PI; add_child(door)
	door.add_child(Build.box(Vector3(0, 1.1, 0), Vector3(1.9, 2.2, 0.06), "walnut", {"walnut": "4a2a1c"})); for s: float in [-0.46, 0.46]: door.add_child(Build.box(Vector3(s, 1.25, 0.04), Vector3(0.72, 1.6, 0.02), "dark", {"dark": "1a2a3e"}))
	door.add_child(Build.box(Vector3(0, 2.24, 0.05), Vector3(2.0, 0.04, 0.04), "glow_a", {"glow_a": "66ff99"}))
	var way: Dictionary = data.get("door", {}); var l := Build.label(str(way.get("label", "EXIT")).to_upper(), pixel, 1.9, 0.22, Color.html("80ffa6"), 1.1); l.position = Vector3(0, 2.5, 0.05); door.add_child(l)
	host.add_target({"id": "door", "node": door, "at": Vector3(0, 1.3, 0), "reach": 2.6, "title": str(way.get("label", "Exit")).capitalize(), "text": "", "verb": "go out", "act": func() -> void: if host.js: host.js.go("door")})

func watch(p: Vector3, is_here: bool) -> void:
	var near := p.z < 11.0 and p.z > z_end - 6.0 and absf(p.x) < 9.0; visible = near      # nothing is drawn while you are elsewhere
	if near and not boxes.is_empty() and host.js: _fetch_boxes(p)
	if near and not covers.is_empty() and host.js: _fetch_covers()
	if near and not table.is_empty() and not host.busy: _turn_table(p)
	for l in lights: l.visible = near and absf(l.position.z - p.z) < 14.0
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
