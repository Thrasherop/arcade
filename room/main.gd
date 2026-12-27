extends Node3D
## The arcade room. Everything in it comes from catalog.json, so adding a game never means editing this.
## The web page around it (shell.html) opens and closes games; the two talk through window.arcadeRoom.

enum { FREE, GOING, PLAYING, LEAVING }
const HALF := 4.4          # half the hall's width
const STEP := 1.75         # distance between cabinets
const EYE := 1.6
const LIVE_SIZE := Vector2i(637, 359)  # an odd size, so shell.html can recognise this texture

var state := FREE
var cat: Dictionary = {}
var cabs: Array[Cabinet] = []
var cam: Camera3D
var yaw := 0.0
var pitch := -0.05
var hall_end := -10.0
var target: Cabinet = null
var at_door := false
var live_cab: Cabinet = null
var live_tex: ImageTexture
var js: JavaScriptObject
var _cbs: Array = []
var home: Transform3D
var pixel: Font = preload("res://fonts/PressStart2P-Regular.ttf")
var neon: Font = preload("res://fonts/Monoton-Regular.ttf")
var hint: Label
var sub: Label
var cross: Label
var touch_from := Vector2.ZERO
var touch_moved := 0.0
var sfx: AudioStreamPlayer
var tween: Tween
var glide: Tween

func _ready() -> void:
	js = JavaScriptBridge.get_interface("arcadeRoom") if OS.has_feature("web") else null
	var text: String = JavaScriptBridge.eval("JSON.stringify(window.arcadeRoom.catalog)") if js else FileAccess.get_file_as_string("res://../dist/catalog.json")
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary: cat = parsed
	_environment(); _hud(); _build()
	cam = Camera3D.new(); cam.fov = 68; cam.near = 0.04; cam.far = 90; add_child(cam)
	cam.position = Vector3(0, EYE, 1.7)
	sfx = AudioStreamPlayer.new(); sfx.volume_db = -14; add_child(sfx)
	live_tex = ImageTexture.create_from_image(Image.create(LIVE_SIZE.x, LIVE_SIZE.y, false, Image.FORMAT_RGBA8))
	if js:
		for pair: Array in [["onClosed", _on_closed], ["onGrown", _on_grown], ["onGoto", _on_goto]]:
			var cb := JavaScriptBridge.create_callback(pair[1]); _cbs.append(cb); js[pair[0]] = cb
		var spot: Variant = js.spot
		if spot: _stand_at(str(spot))
	_load_covers()
	if js: js.ready()

func _environment() -> void:
	var e := Environment.new(); e.background_mode = Environment.BG_COLOR; e.background_color = Color(0.02, 0.01, 0.05)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR; e.ambient_light_color = Color(0.72, 0.6, 1.0); e.ambient_light_energy = 1.25
	e.fog_enabled = true; e.fog_light_color = Color(0.09, 0.03, 0.16); e.fog_density = 0.018
	e.glow_enabled = true; e.glow_intensity = 0.7; e.glow_bloom = 0.08; e.glow_hdr_threshold = 0.95
	var w := WorldEnvironment.new(); w.environment = e; add_child(w)

func _hud() -> void:
	var layer := CanvasLayer.new(); add_child(layer)
	var root := Control.new(); root.set_anchors_preset(Control.PRESET_FULL_RECT); root.mouse_filter = Control.MOUSE_FILTER_IGNORE; layer.add_child(root)
	var box := VBoxContainer.new(); box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE); box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.offset_bottom = -34; box.mouse_filter = Control.MOUSE_FILTER_IGNORE; root.add_child(box)
	hint = _text(20, Color(1, 0.86, 0.45)); hint.add_theme_font_override("font", pixel); box.add_child(hint)
	sub = _text(18, Color(0.94, 0.9, 1)); box.add_child(sub)
	cross = _text(22, Color(1, 1, 1, 0.55)); cross.text = "+"; cross.set_anchors_and_offsets_preset(Control.PRESET_CENTER); cross.visible = false; root.add_child(cross)

func _text(size: int, col: Color) -> Label:
	var l := Label.new(); l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER; l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if size == 18 else TextServer.AUTOWRAP_OFF
	l.add_theme_font_size_override("font_size", size); l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.03, 0.01, 0.08)); l.add_theme_constant_override("outline_size", 8); return l

# ---------------------------------------------------------------- building

func _build() -> void:
	var z := -2.6
	var main: Array = []; var by_entry := {}
	for g: Dictionary in cat.get("games", []):
		if g.compare: by_entry[g.compare] = g
		else: main.append(g)
	while main.size() < 4 or main.size() % 2: main.append({})
	z = _row(main, z)
	var cmp: Variant = cat.get("compare")
	if cmp is Dictionary:
		z = _arch(z, "MODEL VS MODEL")
		for p: Dictionary in cmp.prompts:
			var list: Array = []
			for e: Dictionary in cmp.entries:
				if e.prompt != p.id: continue
				var g: Dictionary = by_entry.get(e.id, {})
				list.append({"id": g.get("id", ""), "entry": e.id, "title": e.title, "tagline": g.get("tagline", e.get("note", "")), "model": e.model, "cover": e.cover,
					"colors": g.get("colors", _model_colors(e.model)), "url": g.get("url", ""), "live": g.get("live", false)})
			if list.is_empty(): continue
			_sign(p.title, Vector3(0, 2.75, z + 0.2), 0.0038, Color(0.35, 0.95, 1), null)
			z = _row(list, z - 0.7) - 0.5
	hall_end = z - 0.6
	_shell()

func _model_colors(m: String) -> Array:
	var l := m.to_lower()
	if "claude" in l: return ["#5b2f22", "#ff9e6b"]
	if "oss" in l: return ["#2b2f4a", "#a9b8ff"]
	return ["#0f3d38", "#6be8c0"]

func _row(list: Array, z: float) -> float:
	for i in list.size():
		var c := Cabinet.new(); add_child(c)
		var d: Dictionary = list[i]
		if d.has("entry") and d.id == "": d = d.duplicate(); d.id = "entry:" + str(d.entry)
		c.setup(d, pixel); var left := i % 2 == 0
		c.position = Vector3(-HALF + 0.62 if left else HALF - 0.62, 0, z - floorf(i / 2.0) * STEP); c.rotation.y = PI / 2 if left else -PI / 2
		cabs.append(c)
	return z - ceilf(list.size() / 2.0) * STEP

func _arch(z: float, t: String) -> float:
	var zz := z - 0.1
	for s: float in [-1.0, 1.0]: _block(Vector3(s * (HALF - 0.55), 1.6, zz), Vector3(1.1, 3.2, 0.3), Color(0.1, 0.05, 0.18))
	_block(Vector3(0, 2.95, zz), Vector3(HALF * 2 - 2.2, 0.5, 0.3), Color(0.1, 0.05, 0.18))
	_tube(Vector3(0, 2.68, zz + 0.17), Vector3(HALF * 2 - 2.2, 0.035, 0.035), Color(1, 0.3, 0.85))
	for s: float in [-1.0, 1.0]: _tube(Vector3(s * (HALF - 1.1), 1.35, zz + 0.17), Vector3(0.035, 2.68, 0.035), Color(1, 0.3, 0.85))
	_sign(t, Vector3(0, 2.95, zz + 0.18), 0.0042, Color(1, 0.55, 0.9), neon)
	return zz - 1.3

func _sign(t: String, p: Vector3, px: float, c: Color, f: Font) -> void:
	var l := Label3D.new(); l.text = t; l.font_size = 72; l.pixel_size = px; l.position = p; l.modulate = c * 1.15; l.outline_size = 0 if f else 10
	l.outline_modulate = Color(0.02, 0.0, 0.06)
	if f: l.font = f
	add_child(l)

func _block(p: Vector3, s: Vector3, c: Color) -> void:
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = s; m.mesh = b; m.position = p
	var mat := StandardMaterial3D.new(); mat.albedo_color = c; mat.roughness = 0.85; m.material_override = mat; add_child(m)

func _tube(p: Vector3, s: Vector3, c: Color) -> void:
	var m := MeshInstance3D.new(); var b := BoxMesh.new(); b.size = s; m.mesh = b; m.position = p
	var mat := StandardMaterial3D.new(); mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; mat.albedo_color = c * 1.35; m.material_override = mat; add_child(m)

func _shell() -> void:
	var z0 := 2.4; var depth := z0 - hall_end; var mid := (z0 + hall_end) * 0.5
	var fl := MeshInstance3D.new(); var pm := PlaneMesh.new(); pm.size = Vector2(HALF * 2, depth); fl.mesh = pm; fl.position = Vector3(0, 0, mid)
	var fm := ShaderMaterial.new(); fm.shader = preload("res://shaders/carpet.gdshader"); fl.material_override = fm; add_child(fl)
	_block(Vector3(0, 3.25, mid), Vector3(HALF * 2, 0.1, depth), Color(0.045, 0.03, 0.09))
	for s: float in [-1.0, 1.0]:
		_block(Vector3(s * (HALF + 0.05), 1.6, mid), Vector3(0.1, 3.2, depth), Color(0.12, 0.06, 0.24))
		_tube(Vector3(s * (HALF - 0.02), 2.35, mid), Vector3(0.03, 0.03, depth), Color(1, 0.25, 0.8) if s < 0 else Color(0.2, 0.85, 1))
		_tube(Vector3(s * (HALF - 0.02), 2.48, mid), Vector3(0.03, 0.03, depth), Color(1, 0.7, 0.2))
	for zz: float in [z0 + 0.05, hall_end - 0.05]: _block(Vector3(0, 1.6, zz), Vector3(HALF * 2, 3.2, 0.1), Color(0.12, 0.06, 0.24))
	_sign(str(cat.get("title", "Arcade")).to_upper(), Vector3(0, 2.3, hall_end + 0.02), 0.011, Color(1, 0.45, 0.85), neon)
	# the way out: a door behind you. Where it leads is set in site.json, so the room can be one store in a bigger place.
	_block(Vector3(0, 1.1, z0 - 0.02), Vector3(1.9, 2.2, 0.06), Color(0.25, 0.16, 0.1))
	for s: float in [-0.46, 0.46]: _block(Vector3(s, 1.25, z0 - 0.06), Vector3(0.72, 1.6, 0.02), Color(0.35, 0.55, 0.75))
	_tube(Vector3(0, 2.24, z0 - 0.07), Vector3(2.0, 0.04, 0.04), Color(0.4, 1, 0.6))
	var l := Label3D.new(); l.text = str((cat.get("door", {}) as Dictionary).get("label", "EXIT")).to_upper(); l.font = pixel; l.font_size = 48; l.pixel_size = 0.005; l.modulate = Color(0.5, 1, 0.65); l.position = Vector3(0, 2.5, z0 - 0.06); l.rotation.y = PI; add_child(l)
	var zz2 := -1.0
	while zz2 > hall_end:
		var o := OmniLight3D.new(); o.position = Vector3(0, 2.7, zz2); o.omni_range = 8.0; o.light_energy = 2.4
		o.light_color = Color(1, 0.55, 0.9) if int(-zz2 / 5.0) % 2 == 0 else Color(0.5, 0.75, 1); add_child(o); zz2 -= 5.0

func _load_covers() -> void:
	if js == null: return
	for c in cabs:
		var path: Variant = c.info.get("cover")
		if not path: continue
		var r := HTTPRequest.new(); add_child(r)
		r.request_completed.connect(func(_a: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
			var img := Image.new(); var p := str(path)
			var ok := FAILED
			if code == 200: ok = img.load_webp_from_buffer(body) if p.ends_with("webp") else img.load_png_from_buffer(body) if p.ends_with("png") else img.load_jpg_from_buffer(body)
			if ok == OK: img.generate_mipmaps(); c.set_cover(ImageTexture.create_from_image(img))
			r.queue_free())
		r.request(js.absolute(path))
		await get_tree().process_frame

# ---------------------------------------------------------------- walking

func _process(dt: float) -> void:
	if state == FREE and not (glide and glide.is_running()):
		var f := Input.get_axis("ui_down", "ui_up"); var s := 0.0; var turn := Input.get_axis("ui_right", "ui_left")
		if Input.is_physical_key_pressed(KEY_W): f = 1.0
		if Input.is_physical_key_pressed(KEY_S): f = -1.0
		if Input.is_physical_key_pressed(KEY_D): s += 1.0
		if Input.is_physical_key_pressed(KEY_A): s -= 1.0
		yaw += turn * 2.0 * dt
		var v := Vector3(s, 0, -f).limit_length().rotated(Vector3.UP, yaw) * dt * (5.2 if Input.is_physical_key_pressed(KEY_SHIFT) else 3.0)
		if v != Vector3.ZERO: cam.position = _slide(cam.position, v)
		cam.rotation = Vector3(pitch, yaw, 0)
	if state == FREE: _look()

func _blocked(p: Vector3) -> bool:
	if p.z > 2.0 or p.z < hall_end + 0.5: return true
	if absf(p.x) > HALF - 1.35: return true   # the cabinet rows run along both walls
	return false

func _slide(p: Vector3, v: Vector3) -> Vector3:
	if not _blocked(p + Vector3(v.x, 0, 0)): p.x += v.x
	if not _blocked(p + Vector3(0, 0, v.z)): p.z += v.z
	return p

func _look() -> void:
	var fwd := -cam.global_basis.z; var best := 0.80; var hit: Cabinet = null
	for c in cabs:
		if c.info.get("id", "") == "": continue
		var to := c.global_position + Vector3(0, 1.3, 0) - cam.position
		if to.length() > 3.1: continue
		var d := fwd.dot(to.normalized())
		if d > best: best = d; hit = c
	var door := hit == null and cam.position.z > -0.4 and fwd.z > 0.8
	if hit != target or door != at_door:
		target = hit; at_door = door; _refresh_hint()
	if live_cab and (live_cab.global_position.distance_to(cam.position) > 4.5): _live(null)
	if live_cab == null and target and target.info.get("live", false): _live(target)

func _refresh_hint() -> void:
	if state != FREE: hint.text = ""; sub.text = ""; return
	var tap := js != null and bool(js.touch)
	if target:
		var playable := not str(target.info.id).begins_with("entry:")
		hint.text = ("TAP" if tap else "E") + (" TO PLAY " if playable else " FOR DETAILS")  + (str(target.info.title).to_upper() if playable else "")
		sub.text = str(target.info.get("tagline", "")) if target.info.get("tagline") else ""
	elif at_door: hint.text = ("TAP" if tap else "E") + " TO LEAVE"; sub.text = ""
	elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		hint.text = ""; sub.text = "Drag to look, tap a machine to walk to it" if tap else "WASD to walk, click to look around with the mouse, or click a machine to walk to it"
	else: hint.text = ""; sub.text = ""

func _live(c: Cabinet) -> void:
	if live_cab: live_cab.set_live(null)
	live_cab = c
	if js == null: return
	if c: c.set_live(live_tex); js.live(c.info.id, c.info.url)
	else: js.live("", "")

func _unhandled_input(ev: InputEvent) -> void:
	if state != FREE: return
	if ev is InputEventMouseMotion and (Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or ev.button_mask & MOUSE_BUTTON_MASK_LEFT):
		var k := 0.0023 if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else -0.0035
		yaw -= ev.relative.x * k; pitch = clampf(pitch - ev.relative.y * k, -1.1, 0.9); touch_moved += ev.relative.length()
	elif ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		if ev.pressed: touch_from = ev.position; touch_moved = 0.0
		elif Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: _use()
		elif touch_moved < 12.0:
			var c := _cab_at(ev.position)
			if c and c == target: _use()
			elif c: _walk_to(c)
			elif at_door: _use()
			elif js == null or not bool(js.touch): _capture(true)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.physical_keycode:
			KEY_E, KEY_ENTER, KEY_SPACE: _use()
			KEY_ESCAPE: _capture(false)

func _capture(on: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on else Input.MOUSE_MODE_VISIBLE
	cross.visible = on; _refresh_hint.call_deferred()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and cross and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED: cross.visible = false; _refresh_hint()

func _cab_at(p: Vector2) -> Cabinet:
	var o := cam.project_ray_origin(p); var d := cam.project_ray_normal(p); var best := 99.0; var hit: Cabinet = null
	for c in cabs:
		if c.info.get("id", "") == "": continue
		var r: Variant = AABB(c.position + Vector3(-0.5, 0, -0.5), Vector3(1, 2, 1)).intersects_ray(o, d)
		if r != null and (r as Vector3).distance_to(o) < best: best = (r as Vector3).distance_to(o); hit = c
	return hit

func _front(c: Cabinet, dist: float) -> Transform3D:
	var p := c.global_position + c.global_basis.z * dist; p.y = EYE
	return Transform3D(Basis.looking_at(c.global_position + Vector3(0, 1.3, 0) - p), p)

func _walk_to(c: Cabinet) -> void:
	var t := _front(c, 1.65); var from := cam.global_transform
	var secs := clampf(from.origin.distance_to(t.origin) * 0.22, 0.4, 1.6)
	glide = create_tween(); glide.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_SINE)
	glide.tween_method(func(k: float) -> void: cam.global_transform = from.interpolate_with(t, k), 0.0, 1.0, secs)
	glide.tween_callback(func() -> void: yaw = cam.rotation.y; pitch = cam.rotation.x)

func _stand_at(id: String) -> void:
	for c in cabs:
		if c.info.get("id", "") == id or c.info.get("entry", "") == id:
			cam.global_transform = _front(c, 1.65); yaw = cam.rotation.y; pitch = cam.rotation.x; return

# ---------------------------------------------------------------- playing

func _use() -> void:
	if at_door and target == null:
		if js: js.leave()
		return
	if target == null: return
	var id := str(target.info.id)
	if id.begins_with("entry:"):
		if js: js.details(target.info.entry)
		return
	_coin(); _capture(false); _live(null)
	hint.text = ""; sub.text = ""; state = GOING; home = cam.global_transform
	# Square on to the screen, close enough that it fills about three quarters of the view.
	var view := get_viewport().get_visible_rect().size; var tall := tan(deg_to_rad(cam.fov * 0.5))
	var dist := maxf(Cabinet.SCREEN.y * 0.5 / tall / 0.76, Cabinet.SCREEN.x * 0.5 / (tall * view.x / view.y) / 0.86)
	var s := target.screen.global_transform.orthonormalized(); var goal := Transform3D(s.basis, s.origin + s.basis.z * dist)
	if js: js.prepare(target.info.id, target.info.url)   # start loading while the camera moves
	var from := cam.global_transform
	tween = create_tween(); tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_method(func(k: float) -> void: cam.global_transform = from.interpolate_with(goal, k), 0.0, 1.0, 0.9)
	tween.tween_callback(_arrived)

func _arrived() -> void:
	state = PLAYING
	var a := Vector2(INF, INF); var b := -a
	for p in target.corners(): var s := cam.unproject_position(p); a = a.min(s); b = b.max(s)
	var v := get_viewport().get_visible_rect().size
	if js: js.open(target.info.id, target.info.url, a.x / v.x, a.y / v.y, (b.x - a.x) / v.x, (b.y - a.y) / v.y)
	if js and str(js.mode) == "texture": target.set_live(live_tex)

func _on_grown(_args: Array) -> void:   # the game covers the room now, so stop drawing it
	if state == PLAYING: RenderingServer.render_loop_enabled = false; Engine.max_fps = 5

func _on_closed(_args: Array) -> void:
	RenderingServer.render_loop_enabled = true; Engine.max_fps = 0
	if state != PLAYING: return
	target.set_live(null); state = LEAVING
	var from := cam.global_transform
	tween = create_tween(); tween.set_ease(Tween.EASE_IN_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_method(func(k: float) -> void: cam.global_transform = from.interpolate_with(home, k), 0.0, 1.0, 0.7)
	tween.tween_callback(func() -> void: state = FREE; target = null)

func _on_goto(args: Array) -> void:   # used by the tests and by links such as room/#at=orrery
	if state == FREE: _stand_at(str(args[0]))

func _coin() -> void:
	var rate := 22050; var n := int(rate * 0.5); var data := PackedByteArray(); data.resize(n * 2)
	for i in n:
		var t := float(i) / rate; var hz := 988.0 if t < 0.08 else 1319.0
		data.encode_s16(i * 2, int((1.0 if fmod(t * hz, 1.0) < 0.5 else -1.0) * 9000.0 * exp(-t * 6.0)))
	var w := AudioStreamWAV.new(); w.format = AudioStreamWAV.FORMAT_16_BITS; w.mix_rate = rate; w.data = data; sfx.stream = w; sfx.play()
