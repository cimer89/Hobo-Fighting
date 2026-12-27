extends Node3D
## Podgląd postaci 3D (BLIND INSTINCT): wszystkie postacie w siatce 3×3, kamera jak w grze (~45° z góry).
## Sterowanie: ←/→ albo dotyk = następny klip dla wszystkich, spacja = pauza, 1–9 = zbliżenie na postać, 0 = wszyscy.
## Zrzuty + pomiar (xvfb, opengl3):
##   xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot \
##     res://ui/three/char_preview.tscn -- --shots
## PNG -> res://docs/screens/chars3d_*.png, pomiar -> res://docs/screens/chars3d_perf.json

const ORDER := ["wiatrak", "dlugi", "zyleta", "byku", "ciotka", "pasterz", "truchel", "przemo", "owca"]
const ANIMS := ["idle", "walk", "attack", "hit", "dodge", "block", "ko", "victory", "special"]
const SPECIAL := {"byku": "jump", "truchel": "teleport", "przemo": "drone", "owca": "bleat", "wiatrak": "attack",
	"dlugi": "attack", "zyleta": "attack", "ciotka": "attack", "pasterz": "attack"}
const TEAM := [Color(0.9, 0.25, 0.2), Color(0.25, 0.5, 0.95), Color(0.3, 0.8, 0.35), Color(0.95, 0.8, 0.2)]

var chars: Array[Char3D] = []
var cam: Camera3D
var ai := 0
var focus := -1
var _cam_home := Transform3D()
var label: Label

func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.16, 0.15, 0.2))
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.2, 0.19, 0.24)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.5, 0.5, 0.6)
	e.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.light_color = Color(1.0, 0.94, 0.84)
	sun.light_energy = 1.0
	sun.rotation_degrees = Vector3(-52, -35, 0)
	sun.shadow_enabled = false
	add_child(sun)
	_ground()
	for i in ORDER.size():
		var c := Char3D.new()
		c.name = ORDER[i]
		add_child(c)
		c.load_char(ORDER[i])
		var gx := (i % 3) - 1
		var gz := (i / 3) - 1
		c.position = Vector3(gx * 1.7, 0, gz * 1.8)
		c.face_dir(0.35 * (1 if i % 2 == 0 else -1), true)
		c.set_team_color(TEAM[i % 4], 0.3)
		chars.append(c)
	cam = Camera3D.new()
	cam.fov = 38
	add_child(cam)
	_cam_home = _look(Vector3(0, 0.8, 0.3), 15.5, 50)
	cam.transform = _cam_home
	var ui := CanvasLayer.new(); add_child(ui)
	label = Label.new(); label.position = Vector2(16, 16); label.add_theme_font_size_override("font_size", 28)
	ui.add_child(label)
	_set_anim(0)
	if "--shots" in OS.get_cmdline_user_args():
		_shots()

func _look(target: Vector3, dist: float, pitch := 48.0, yaw := 0.0) -> Transform3D:
	var dir := Vector3(0, sin(deg_to_rad(pitch)), cos(deg_to_rad(pitch))).rotated(Vector3.UP, deg_to_rad(yaw))
	var t := Transform3D(Basis(), target + dir * dist)
	return t.looking_at(target, Vector3.UP)

func _ground() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new(); pm.size = Vector2(14, 14)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.47, 0.4)
	mi.material_override = m
	add_child(mi)
	# heksy-płyty pod postaciami (tylko odniesienie skali: 1 heks ≈ 1,7 m)
	for i in 9:
		var h := MeshInstance3D.new()
		var cm := CylinderMesh.new(); cm.top_radius = 0.8; cm.bottom_radius = 0.84; cm.height = 0.04; cm.radial_segments = 6
		h.mesh = cm
		var hm := StandardMaterial3D.new(); hm.albedo_color = Color(0.72, 0.66, 0.56)
		h.material_override = hm
		h.position = Vector3(((i % 3) - 1) * 1.7, 0.0, ((i / 3) - 1) * 1.8)
		add_child(h)

func _anim_for(c: Char3D, a: String) -> String:
	return SPECIAL.get(c.kto, "attack") if a == "special" else a

func _set_anim(i: int) -> void:
	ai = posmod(i, ANIMS.size())
	for c in chars:
		c.play(_anim_for(c, ANIMS[ai]))
	label.text = "klip: %s  (←/→)" % ANIMS[ai]

func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed:
		match ev.keycode:
			KEY_RIGHT: _set_anim(ai + 1)
			KEY_LEFT: _set_anim(ai - 1)
			KEY_SPACE:
				for c in chars: c.ap.active = not c.ap.active
			KEY_0: focus = -1; cam.transform = _cam_home
			_:
				var n: int = ev.keycode - KEY_1
				if n >= 0 and n < chars.size():
					focus = n; cam.transform = _look(chars[n].position + Vector3(0, chars[n].height() * 0.5, 0), 3.6, 30)
	elif ev is InputEventScreenTouch and ev.pressed:
		_set_anim(ai + 1)

# ——— zrzuty i pomiar
func _shot(name: String) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	var p := "res://docs/screens/chars3d_%s.png" % name
	img.save_png(ProjectSettings.globalize_path(p))
	print("ZRZUT ", p)

func _pose_all(a: String, frac: float) -> void:
	for c in chars:
		var an := _anim_for(c, a)
		var r := c.resolve(an)
		var t := c.event_time(an, "hit")
		if t < 0.0: t = c.event_time(an, "impact")
		if t < 0.0: t = c.event_time(an, "takeoff") + 0.12 if c.event_time(an, "takeoff") > 0 else -1.0
		if t < 0.0: t = c.anim_length(r) * frac
		c.pose_at(r, t)

## Siatka 3×3 zbliżeń: każda postać osobno (reszta ukryta), kadr 240×300, kamera ~40° z góry, 3/4 z przodu.
func _grid(name: String, a: String, frac: float, pitch := 38.0, yaw := 28.0) -> void:
	var out := Image.create(720, 900, false, Image.FORMAT_RGBA8)
	for i in chars.size():
		for j in chars.size(): chars[j].visible = j == i
		var c := chars[i]
		if a != "":
			var an := _anim_for(c, a)
			var r := c.resolve(an)
			var t := c.event_time(an, "hit")
			if t < 0.0: t = c.event_time(an, "impact")
			if t < 0.0 and c.event_time(an, "takeoff") > 0.0: t = c.event_time(an, "takeoff") + 0.12
			if t < 0.0: t = c.anim_length(r) * frac
			if a == "ko": t = c.anim_length(r)
			c.pose_at(r, t)
		var h := c.height()
		cam.transform = _look(c.position + Vector3(0, h * 0.55, 0), maxf(2.6, h * 2.3), pitch, yaw)
		await get_tree().process_frame
		await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var crop := img.get_region(Rect2i(0, 270, 720, 900))
		crop.resize(240, 300, Image.INTERPOLATE_LANCZOS)
		out.blit_rect(crop, Rect2i(0, 0, 240, 300), Vector2i((i % 3) * 240, (i / 3) * 300))
	for c in chars: c.visible = true
	var p := "res://docs/screens/chars3d_%s.png" % name
	out.save_png(ProjectSettings.globalize_path(p))
	print("ZRZUT ", p)

func _shots() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/screens"))
	label.visible = false
	await get_tree().create_timer(0.6).timeout
	await _shot("01_plansza")
	await _grid("02_idle", "", 0.0)
	for a in ["attack", "walk", "hit", "ko", "dodge", "block", "victory", "special"]:
		await _grid("02_" + a, a, 0.3 if a == "walk" else 0.45)
	await _grid("03_front", "idle", 0.0, 12.0, 0.0)
	await _grid("03_back", "idle", 0.0, 25.0, 180.0)
	# sekwencje ataku (klatki) – zapowiedź, przelot, follow-through
	for idx in [0, 3, 6]:
		var c := chars[idx]
		var L := c.anim_length("attack")
		var out := Image.create(720, 600, false, Image.FORMAT_RGBA8)
		for j in chars.size(): chars[j].visible = j == idx
		cam.transform = _look(c.position + Vector3(0, c.height() * 0.5, 0), c.height() * 2.1, 40, 60)
		for k in 6:
			c.pose_at("attack", L * k / 5.0)
			await get_tree().process_frame
			await get_tree().process_frame
			var img := get_viewport().get_texture().get_image().get_region(Rect2i(0, 270, 720, 900))
			img.resize(240, 300, Image.INTERPOLATE_LANCZOS)
			out.blit_rect(img, Rect2i(0, 0, 240, 300), Vector2i((k % 3) * 240, (k / 3) * 300))
		out.save_png(ProjectSettings.globalize_path("res://docs/screens/chars3d_04_%s_attack.png" % c.kto))
		print("ZRZUT 04 ", c.kto)
	for c in chars: c.visible = true; c.play("idle")
	# pomiar: 4 postacie animowane naraz (reszta ukryta), kamera jak w grze
	cam.transform = _cam_home
	for i in chars.size():
		chars[i].visible = i in [0, 3, 4, 7]
		chars[i].play("walk" if i % 2 == 0 else "idle")
	label.visible = false
	await get_tree().create_timer(1.0).timeout
	var frames := 0
	var t0 := Time.get_ticks_usec()
	var dc_sum := 0.0
	var prim_sum := 0.0
	var worst := 0.0
	var last := t0
	while Time.get_ticks_usec() - t0 < 4_000_000:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		worst = maxf(worst, (now - last) / 1000.0)
		last = now
		frames += 1
		dc_sum += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prim_sum += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var dt := (Time.get_ticks_usec() - t0) / 1000.0 / frames
	var res := {"chars_visible": 4, "frames": frames, "avg_frame_ms": snappedf(dt, 0.01), "worst_frame_ms": snappedf(worst, 0.01),
		"draw_calls": snappedf(dc_sum / frames, 0.1), "primitives": int(prim_sum / frames),
		"process_ms": snappedf(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.01),
		"video_mem_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1),
		"renderer": RenderingServer.get_video_adapter_name(), "note": "xvfb/llvmpipe (CPU) – wartości względne"}
	var f := FileAccess.open("res://docs/screens/chars3d_perf.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(res, "  ")); f.close()
	print("PERF ", JSON.stringify(res))
	await _shot("05_perf4")
	get_tree().quit()
