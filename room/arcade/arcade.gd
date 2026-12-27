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
const ROTUNDA := 7.0                 # how deep the first room is, when there is a showpiece
const HERO := Vector2(2.72, 1.7)     # the showpiece's screen
const M := "res://arcade/models/"
const NIGHT := {"main": "0f1f44", "accent": "ffb13d", "dark": "150b26", "plum": "2a1547", "glow_a": "ff4fd8", "glow_b": "36e2ec", "glow_c": "ffd27a"}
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
var crown: Node3D                    # the planets over the showpiece
var sunlight: OmniLight3D
var in_front := true
var pixel: Font = preload("res://arcade/fonts/PressStart2P-Regular.ttf")
var neon: Font = preload("res://arcade/fonts/Monoton-Regular.ttf")
var plain: Font = preload("res://kit/fonts/Righteous-Regular.ttf")

func inside(p: Vector3) -> bool: return absf(p.x) < HALF and p.z < 0.2 and p.z > z_end - 0.2 and p.y > -1.0 and p.y < 4.0
func mood() -> Dictionary:
	if z_start < 0.0 and in_front: return {"sky": Color(0.02, 0.01, 0.05), "ambient": Color(0.74, 0.7, 1.0), "energy": 0.95, "fog": Color(0.03, 0.03, 0.12), "fog_density": 0.01}
	return {"sky": Color(0.02, 0.01, 0.05), "ambient": Color(0.72, 0.6, 1.0), "energy": 1.15, "fog": Color(0.09, 0.03, 0.16), "fog_density": 0.018}

func build(h: Node3D, d: Dictionary) -> void:
	host = h; data = d; name = "Arcade"
	live_tex = ImageTexture.create_from_image(Image.create(LIVE_SIZE.x, LIVE_SIZE.y, false, Image.FORMAT_RGBA8))
	var front: Array = []; var by_entry := {}; var hero := {}
	for g: Dictionary in d.get("games", []):
		if g.get("showpiece", false): hero = g
		elif g.group: by_entry[g.id] = g
		else: front.append(g)
	if not hero.is_empty(): z_start = -ROTUNDA; _showpiece(hero)
	while front.size() < (4 if hero.is_empty() else 2) or front.size() % 2: front.append({})
	var z := z_start - (2.4 if hero.is_empty() else 1.6)
	z = _row(front, z)
	var cmp: Variant = d.get("compare")
	if cmp is Dictionary:
		z = _arch(z - 0.2, "MODEL VS MODEL")
		for p: Dictionary in cmp.prompts:
			var list: Array = []
			for e: Dictionary in cmp.entries:
				if e.prompt == p.id: var g: Dictionary = by_entry.get(e.id, {}); list.append({"id": g.get("id", ""), "entry": e.id, "title": e.title, "tagline": str(g.get("tagline", e.get("note", ""))), "model": e.model, "cover": e.cover, "colors": g.colors if g.get("colors") else _model_colors(e.model), "live": g.get("live", false)})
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

func _cabinet(c: Node3D, d: Dictionary) -> void:
	Build.solid(c, Vector3(0, 0.97, 0), Vector3(STEP, 1.94, 0.92))      # as wide as its place, so nobody gets stuck between two
	if d.is_empty():
		var w := Build.piece(M + "cabinet_worn.glb", {"main": "2a2733", "accent": "4a4558"}, Vector3(0.94, 1.94, 0.8)); c.add_child(w); var at := w.find_child("text", true, false) as Node3D
		if at: var t := Build.label("YOUR GAME\nHERE", plain, 0.4, 0.2, Color.html("2a2733")); t.transform = at.transform.orthonormalized().translated_local(Vector3(0, 0, 0.006)); t.basis = Basis(Vector3.RIGHT, Vector3(0, 0.9813, -0.1927), Vector3(0, 0.1927, 0.9813)); c.add_child(t)
		return
	var look: Array = d.colors if d.get("colors") else ["#222233", "#ff4fd8"]; var main: String = look[0]; var accent: String = look[1]
	var m := Build.piece(M + "cabinet.glb", {"main": main, "accent": accent, "glow_a": accent}, Vector3(0.94, 1.94, 0.8)); c.add_child(m)
	for n in ["screen", "marquee"]: var o := m.find_child(n, true, false) as Node3D; if o and n == "screen": o.visible = false
	var screen := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = SCREEN; screen.mesh = q; screen.transform = Transform3D(Basis(Vector3.RIGHT, Vector3(0, 0.9813, -0.1927), Vector3(0, 0.1927, 0.9813)), Vector3(0, 1.28, 0.095)); c.add_child(screen)
	var mat := ShaderMaterial.new(); mat.shader = preload("res://arcade/shaders/screen.gdshader"); screen.material_override = mat
	var g := Gradient.new(); g.set_color(0, Color.html(accent) * 0.35); g.set_color(1, Color(0.02, 0.01, 0.05)); var gt := GradientTexture2D.new(); gt.gradient = g; gt.fill_to = Vector2(0, 1); gt.width = 8; gt.height = 32; mat.set_shader_parameter("tex", gt)
	if d.get("cover"): covers.get_or_add(str(d.cover), []).append(mat)
	var title := Build.label(str(d.title).to_upper(), pixel, 0.72, 0.085, Color.html(accent).lightened(0.2), 1.25); title.position = Vector3(0, 1.755, 0.262); c.add_child(title)
	if d.get("model"): var by := Build.label(d.model, plain, 0.7, 0.05, Color.WHITE); by.position = Vector3(0, 1.66, 0.262); c.add_child(by)
	var pool := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(1.7, 1.5); pool.mesh = pm; pool.position = Vector3(0, 0.015, 0.95); var ps := StandardMaterial3D.new(); ps.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; ps.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var pg := Gradient.new(); pg.set_color(0, Color.html(accent) * 0.34); pg.set_color(1, Color.BLACK); var pt := GradientTexture2D.new(); pt.gradient = pg; pt.fill = GradientTexture2D.FILL_RADIAL; pt.fill_from = Vector2(0.5, 0.35); pt.fill_to = Vector2(0.5, 0.95); pt.width = 64; pt.height = 64; ps.albedo_texture = pt; pool.material_override = ps; c.add_child(pool)
	var id: String = d.id if d.get("id", "") != "" else "entry:" + str(d.entry); var playable: bool = d.get("id", "") != "" and d.get("url", "here") != null
	var t := {"id": id, "node": c, "at": Vector3(0, 1.35, 0.3), "reach": 2.7, "title": str(d.title), "text": str(d.get("tagline", "")) if d.get("tagline") else "", "verb": "play" if playable else "",
		"info": func() -> void: if host.js: host.js.info(id)}
	if playable:
		t["act"] = func() -> void: _coin(); _live(""); host.play({"id": id}, screen, SCREEN)
		t["warm"] = func() -> void: if host.js: host.js.warm(id)
	else:
		t["verb"] = "read about it"; t["act"] = t["info"]; t["info"] = null
	if d.get("live") and playable: live_mats[id] = [mat, c]
	host.add_target(t)

## The one game that gets the whole first room: a brass orrery over the biggest screen in the place.
func _showpiece(d: Dictionary) -> void:
	add_child(Build.piece(M + "rotunda.glb", NIGHT, Vector3(0.1, 0.1, 0.1))); Build.solid(self, Vector3(0, 4.45, z_start * 0.5), Vector3(HALF * 2 + 1, 0.5, ROTUNDA))
	var c := Node3D.new(); c.position = Vector3(0, 0, -4.3); add_child(c)
	c.add_child(Build.piece(M + "showpiece.glb", NIGHT, Vector3(3.6, 2.7, 0.3))); Build.solid(c, Vector3(0, 1.4, -0.3), Vector3(3.8, 2.8, 2.2))
	var old := c.find_child("screen", true, false) as Node3D; if old: old.visible = false
	var screen := MeshInstance3D.new(); var q := QuadMesh.new(); q.size = HERO; screen.mesh = q; screen.position = Vector3(0, 1.78, 0.105); c.add_child(screen)
	var mat := ShaderMaterial.new(); mat.shader = preload("res://arcade/shaders/hero.gdshader"); screen.material_override = mat; covers.get_or_add(str(d.cover), []).append(mat)
	var name_ := str(d.title).to_upper(); var show: Font = preload("res://arcade/fonts/Audiowide-Regular.ttf")
	for side: Array in [["sign", 0.0, 2.2, 0.2], ["sign_back", PI, 1.7, 0.26]]:
		var at := c.find_child(side[0], true, false) as Node3D
		if at: var l := Build.label(name_, show, side[2], side[3], Color.html("ffd27a"), 1.25); l.position = at.position + Vector3(0, 0, 0.012 if side[1] == 0.0 else -0.012); l.rotation.y = side[1]; c.add_child(l)
	crown = Build.piece(M + "planets.glb", NIGHT, Vector3(1.0, 0.1, 1.0)); crown.position = Vector3(0, 3.36, -0.3); crown.rotation = Vector3(0.2, 0, 0.1); c.add_child(crown)
	sunlight = OmniLight3D.new(); sunlight.position = Vector3(0, 3.1, 0.9); sunlight.omni_range = 7.0; sunlight.light_energy = 2.0; sunlight.light_color = Color.html("ffd9a0"); c.add_child(sunlight)
	for s: float in [-1.0, 1.0]: var o := OmniLight3D.new(); o.position = Vector3(s * 3.0, 1.6, -1.6 if s > 0 else -5.6); o.omni_range = 5.5; o.light_energy = 1.7; o.light_color = Color.html("ff6fdc") if s < 0 else Color.html("6fd8ff"); add_child(o); lights.append(o)
	var stars := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(HALF * 2, ROTUNDA); stars.mesh = pm; stars.position = Vector3(0, 0.012, z_start * 0.5); var sm := ShaderMaterial.new(); sm.shader = preload("res://arcade/shaders/starlight.gdshader"); stars.material_override = sm; add_child(stars)
	var ring := Build.piece(M + "marquee_ring.glb", NIGHT, Vector3(0.1, 0.1, 0.1)); ring.position = Vector3(0, 3.18, z_start - 0.45); add_child(ring)
	for side: Array in [["sign", 0.0, "MORE GAMES"], ["sign_back", PI, name_]]:
		var at := ring.find_child(side[0], true, false) as Node3D
		if at: var l := Build.label(side[2], neon if side[1] == 0.0 else show, 2.8, 0.34, Color.html("ff9be8") if side[1] == 0.0 else Color.html("ffd27a"), 1.25); l.position = at.position + Vector3(0, 0, 0.012 if side[1] == 0.0 else -0.012); l.rotation.y = side[1]; ring.add_child(l)
	var id: String = d.id
	host.add_target({"id": id, "node": c, "at": Vector3(0, 1.6, 0.1), "reach": 4.6, "front": true, "title": str(d.title), "text": str(d.tagline), "verb": "play", "act": func() -> void: _coin(); _live(""); host.play({"id": id}, screen, HERO),
		"info": func() -> void: if host.js: host.js.info(id), "warm": func() -> void: if host.js: host.js.warm(id)})

func _process(dt: float) -> void:
	if crown == null or not visible: return
	for i in 4: var r := crown.find_child("ring_%d" % (i + 1), true, false) as Node3D; if r: r.rotate_y(dt * [0.9, 0.55, 0.34, 0.2][i])
	sunlight.light_energy = 2.0 + 0.25 * sin(Time.get_ticks_msec() * 0.0016)

func _arch(z: float, t: String) -> float:
	var a := Build.piece(M + "arcade_arch.glb", DARK, Vector3(8.8, 3.2, 0.3)); a.position = Vector3(0, 0, z); add_child(a); var at := a.find_child("sign", true, false) as Node3D
	var l := Build.label(t, neon, 4.7, 0.36, Color.html("ff9be8"), 1.2); l.position = (at.position if at else Vector3(0, 2.93, 0.18)) + Vector3(0, 0, 0.02); a.add_child(l)
	for s: float in [-1.0, 1.0]: Build.solid(self, Vector3(s * 3.8, 1.6, z), Vector3(1.2, 3.2, 0.35))
	return z - 1.3

func _shell() -> void:
	var deep := z_start - z_end; var bays := ceili(deep / BAY)
	for i in bays:
		for s in 2: var b := Build.piece(M + "arcade_bay.glb", DARK, Vector3(0.1, 0.1, 0.1)); b.position = Vector3(0, 0, z_start - BAY * (i + 0.5)); b.rotation.y = PI * s; add_child(b)
	z_end = z_start - BAY * bays; var mid := (z_start + z_end) * 0.5
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(HALF * 2, -z_end); fl.mesh = pm; fl.position = Vector3(0, 0, z_end * 0.5); var fm := ShaderMaterial.new(); fm.shader = preload("res://arcade/shaders/carpet.gdshader"); fl.material_override = fm; add_child(fl)
	Build.solid(self, Vector3(0, -0.25, z_end * 0.5), Vector3(HALF * 2 + 1, 0.5, -z_end)); Build.solid(self, Vector3(0, HIGH + 0.25, mid), Vector3(HALF * 2 + 1, 0.5, z_start - z_end))
	for s: float in [-1.0, 1.0]: Build.solid(self, Vector3(s * (HALF + 0.25), 1.6, z_end * 0.5), Vector3(0.5, 3.4, -z_end))
	add_child(Build.box(Vector3(0, 1.6, z_end + 0.02), Vector3(HALF * 2, 3.2, 0.08), "plum", DARK)); Build.solid(self, Vector3(0, 1.6, z_end - 0.2), Vector3(HALF * 2, 3.4, 0.5))
	var end := Build.label("THE ARCADE", neon, 6.0, 0.8, Color.html("ff7fdc"), 1.2); end.position = Vector3(0, 2.0, z_end + 0.08); add_child(end)
	var z := z_start - 2.5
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
	in_front = p.z > z_start - 0.6
	var near := p.z < 11.0 and p.z > z_end - 6.0 and absf(p.x) < 9.0; visible = near      # nothing is drawn while you are elsewhere
	if near and not covers.is_empty() and host.js: _fetch_covers()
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
