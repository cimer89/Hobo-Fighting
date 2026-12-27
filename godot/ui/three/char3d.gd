class_name Char3D
extends Node3D
## Postać 3D „ręcznie malowana” (BLIND INSTINCT): model GLB ze szkieletem + animacje + shader painted_toon.
## Opis API: res://ui/three/CHAR3D.md.  Szybko:
##   var c := Char3D.new(); add_child(c); c.load_char("wiatrak")      # albo setup("Wiatrak") / setup("Sierżant Przemo")
##   c.play("attack")              # klipy: idle walk attack hit ko dodge block victory (+ jump/charge Byku, teleport Truchel,
##                                 # drone Przemo, bleat baran); nieznane nazwy mają zamienniki (cast->attack itd.)
##   c.face_dir(Vector3(1,0,0))    # płynny obrót (przód modelu = +Z)
##   c.set_team_color(Color.RED); c.flash_hit(); c.set_fog_hidden(true)
##   c.get_attach("muzzle")        # Node3D przypięty do kości (hand_r, hand_l, muzzle, head_top)
signal anim_event(anim: String, event: String)   # np. ("attack", "hit"), ("attack", "release"), ("jump", "land")
signal anim_finished(anim: String)

const DIR := "res://assets/chars3d/"
const TOON := preload("res://ui/three/painted_toon.gdshader")
const OUTLINE := preload("res://ui/three/painted_outline.gdshader")
const ALIAS := {"cast": "attack", "spell": "attack", "shoot": "attack", "throw": "attack", "run": "walk",
	"move": "walk", "stun": "hit", "dmg": "hit", "out": "ko", "die": "ko", "win": "victory"}
const FALLBACK := {"jump": "dodge", "charge": "walk", "teleport": "dodge", "drone": "attack", "bleat": "attack",
	"block": "hit"}
const ATTACH := {"hand_r": "RightHand", "hand_l": "LeftHand", "muzzle": "Muzzle", "head_top": "HeadTop"}
const ATTACH_OWCA := {"hand_r": "Muzzle", "hand_l": "Muzzle", "muzzle": "Muzzle", "head_top": "HeadTop"}
const BLEND := 0.14            # przenikanie klipów (s) – bez przeskoków póz
const TURN_T := 0.09           # stała czasowa obrotu face_dir (s)

static var outline := false     # true = dodatkowy obrys inverted hull (painted_outline; uwaga: przebija cienkie płaty)
static var _manifest: Dictionary = {}
static var _scenes: Dictionary = {}

var kto := ""
var model: Node3D
var skel: Skeleton3D
var ap: AnimationPlayer
var meshes: Array[MeshInstance3D] = []
var mats: Array[ShaderMaterial] = []      # [toon, outline, toon, outline, ...]
var info: Dictionary = {}
var anim := ""
var _yaw := 0.0
var _yaw_to := 0.0
var _turning := false
var _fade := 1.0
var _fade_tw: Tween
var _flash := Color(1, 1, 1, 0)
var _flash_tw: Tween
var _attach := {}
var _ev_done := {}
var _ring: MeshInstance3D

# ——— wczytywanie
static func manifest() -> Dictionary:
	if _manifest.is_empty():
		var f := FileAccess.open(DIR + "manifest.json", FileAccess.READ)
		if f:
			_manifest = JSON.parse_string(f.get_as_text())
	return _manifest

## Nazwa postaci z gry (np. "Żyleta", "Sierżant Przemo", "Owca") -> klucz pliku ("zyleta", "przemo", "owca").
static func key_of(ch: String) -> String:
	var s := ch.to_lower()
	for p in [["ż", "z"], ["ź", "z"], ["ł", "l"], ["ó", "o"], ["ą", "a"], ["ę", "e"], ["ś", "s"], ["ć", "c"], ["ń", "n"]]:
		s = s.replace(p[0], p[1])
	for k in ["wiatrak", "dlugi", "zyleta", "byku", "ciotka", "pasterz", "truchel", "przemo", "owca", "baran"]:
		if s.find(k) >= 0:
			return "owca" if k == "baran" else k
	return s.strip_edges()

## Interfejs Board3DFigure.
func setup(ch: String) -> void:
	load_char(key_of(ch))

func load_char(p_kto: String) -> bool:
	kto = p_kto
	var m := manifest()
	info = m.get("chars", {}).get(kto, {})
	if not _scenes.has(kto):
		var path := DIR + kto + ".glb"
		if not ResourceLoader.exists(path):
			push_warning("Char3D: brak modelu " + path)
			return false
		_scenes[kto] = ResourceLoader.load(path)
	if model:
		model.queue_free()
	model = (_scenes[kto] as PackedScene).instantiate()
	model.name = "Model"
	add_child(model)
	skel = model.find_child("Skeleton3D", true, false) as Skeleton3D
	ap = model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	meshes.clear(); mats.clear(); _attach.clear()
	for n in model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		meshes.append(mi)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var src := mi.mesh.surface_get_material(0) as BaseMaterial3D
		var toon := ShaderMaterial.new(); toon.shader = TOON
		if src:
			toon.set_shader_parameter("albedo_tex", src.albedo_texture)
		var ol := ShaderMaterial.new(); ol.shader = OUTLINE
		ol.set_shader_parameter("width_px", 1.6 if kto != "owca" else 1.3)
		if outline:
			toon.next_pass = ol
		mi.material_override = toon
		mats.append(toon); mats.append(ol)
	if ap:
		for a in ap.get_animation_list():
			var an := ap.get_animation(a)
			var loop: bool = info.get("anims", {}).get(a, {}).get("loop", a in ["idle", "walk", "charge", "victory"])
			an.loop_mode = Animation.LOOP_LINEAR if loop else Animation.LOOP_NONE
		ap.animation_finished.connect(_on_finished)
	if is_inside_tree():
		_enter_tree()
	play("idle")
	if ap:  # rozsynchronizuj oddech postaci
		ap.seek(randf() * ap.current_animation_length, true)
	return true

func height() -> float:
	return float(info.get("height", 1.8))

func has_anim(a: String) -> bool:
	return ap != null and ap.has_animation(a)

func anim_length(a: String) -> float:
	var r := resolve(a)
	return ap.get_animation(r).length if r != "" else 0.0

## Czas zdarzenia klipu (s, przy speed 1), np. event_time("attack", "hit"). -1 gdy brak.
func event_time(a: String, ev: String) -> float:
	return float(info.get("anims", {}).get(resolve(a), {}).get("events", {}).get(ev, -1.0))

func resolve(a: String) -> String:
	if ap == null:
		return ""
	if ap.has_animation(a):
		return a
	var b: String = ALIAS.get(a, a)
	if ap.has_animation(b):
		return b
	b = FALLBACK.get(b, "idle")
	return b if ap.has_animation(b) else ""

# ——— animacje
## Odtwarza klip (z przenikaniem). speed < 0 odtwarza od końca (np. "teleport" jako pojawienie się).
## Klipy jednorazowe (attack, hit, dodge, block, jump, teleport, drone, bleat) wracają same do idle; ko zostaje.
func play(a: String, speed := 1.0, blend := BLEND) -> void:
	var r := resolve(a)
	if r == "":
		return
	anim = r
	_ev_done.clear()
	if r == "ko" or r == "victory":
		blend = minf(blend, 0.08)
	if speed < 0.0:
		ap.play_backwards(r, blend)
		ap.speed_scale = -speed
	else:
		ap.play(r, blend, 1.0)
		ap.speed_scale = speed
	if r == "attack" and kto == "truchel":
		set_prop_visible(true)

func _on_finished(a: StringName) -> void:
	anim_finished.emit(String(a))
	if String(a) in ["ko", "victory"] or ap.speed_scale < 0.0 and String(a) == "teleport":
		return
	if String(a) == anim:
		play("idle", 1.0, 0.2)

## Zatrzymuje animację na danej chwili klipu (podgląd / zrzuty).
func pose_at(a: String, t: float) -> void:
	var r := resolve(a)
	if r == "":
		return
	anim = r
	ap.play(r, 0.0)
	ap.seek(t, true)
	ap.pause()

func _enter_tree() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	if not vp.size_changed.is_connected(_update_screen_h):
		vp.size_changed.connect(_update_screen_h)
	_update_screen_h()

func _update_screen_h() -> void:
	if not is_inside_tree():
		return
	var h := float(get_viewport().get_visible_rect().size.y)
	for i in range(1, mats.size(), 2):
		mats[i].set_shader_parameter("screen_h", h)

# ——— obrót
## Płynny obrót w stronę kierunku (Vector3 w świecie) albo kąta (rad, 0 = +Z). Bez „karcianego” odwracania.
func face_dir(d: Variant, instant := false) -> void:
	if d is Vector3:
		var v: Vector3 = d
		if Vector2(v.x, v.z).length() < 0.001:
			return
		_yaw_to = atan2(v.x, v.z)
	else:
		_yaw_to = float(d)
	if instant:
		_yaw = _yaw_to; rotation.y = _yaw
	_turning = true

func face_point(p: Vector3, instant := false) -> void:
	face_dir(p - global_position, instant)

# ——— wygląd
func _set_all(param: String, v: Variant) -> void:
	for m in mats:
		m.set_shader_parameter(param, v)

## Kolor drużyny: obrys + rim (k = siła), opcjonalnie pierścień pod stopami (Board3D rysuje własne – domyślnie wyłączony).
func set_team_color(c: Color, k := 0.35, ring := false) -> void:
	for i in mats.size():
		var m := mats[i]
		m.set_shader_parameter("team_col", c)
		m.set_shader_parameter("team_k" if i % 2 == 1 else "team_rim", k)
	if ring:
		_make_ring(c)
	elif _ring:
		_ring.visible = false

func _make_ring(c: Color) -> void:
	if _ring == null:
		_ring = MeshInstance3D.new(); _ring.name = "Ring"
		var tm := TorusMesh.new(); tm.inner_radius = 0.42; tm.outer_radius = 0.5; tm.rings = 24; tm.ring_segments = 4
		_ring.mesh = tm; _ring.scale = Vector3(1, 0.08, 1); _ring.position.y = 0.02
		_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_ring)
	var sm := StandardMaterial3D.new(); sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED; sm.albedo_color = c
	_ring.material_override = sm
	_ring.visible = true

## Błysk trafienia: biały (domyślnie) albo czerwony; zanika z hamowaniem.
func flash_hit(c := Color(1, 1, 1), dur := 0.2) -> void:
	if _flash_tw: _flash_tw.kill()
	_apply_flash(Color(c.r, c.g, c.b, 1.0))
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(x: float): _apply_flash(Color(c.r, c.g, c.b, x)), 1.0, 0.0, dur).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)

func _apply_flash(c: Color) -> void:
	_flash = c
	_set_all("flash", c)

## Interfejs Board3DFigure: kolor modulacji sprite'a (biały = nic, >1 = biały błysk, czerwonawy = czerwony błysk).
func set_flash(c: Color) -> void:
	var mx := maxf(c.r, maxf(c.g, c.b))
	if mx > 1.01:
		_apply_flash(Color(1, 1, 1, clampf(mx - 1.0, 0.0, 1.0)))
	elif c.r > c.g + 0.05:
		_apply_flash(Color(1, 0.2, 0.15, clampf(1.0 - minf(c.g, c.b), 0.0, 1.0)))
	elif _flash.a > 0.0 and (_flash_tw == null or not _flash_tw.is_running()):
		_apply_flash(Color(1, 1, 1, 0))

func set_alpha(a: float) -> void:
	_set_fade(a)

func set_attack(_on: bool) -> void:
	pass

## Ukrycie w mgle wojny: rozpuszczenie ditherem (bez sortowania przezroczystości), potem visible = false.
func set_fog_hidden(h: bool, dur := 0.25) -> void:
	if _fade_tw: _fade_tw.kill()
	if h and not visible:
		return
	visible = true
	_fade_tw = create_tween()
	_fade_tw.tween_method(_set_fade, _fade, 0.0 if h else 1.0, dur)
	if h:
		_fade_tw.tween_callback(func(): visible = false)

func _set_fade(a: float) -> void:
	_fade = clampf(a, 0.0, 1.0)
	_set_all("fade", _fade)

## Fiolka Truchla w dłoni (chowana przy rzucie – pocisk to osobny model "fiolka").
func set_prop_visible(v: bool) -> void:
	for mi in meshes:
		if mi.name.begins_with("prop_"):
			mi.visible = v

# ——— punkty efektów
## Node3D przypięty do kości: "hand_r", "hand_l", "muzzle" (wylot broni / koniec ostrza / dłoń czaru), "head_top".
func get_attach(p: String) -> Node3D:
	if _attach.has(p):
		return _attach[p]
	if skel == null:
		return self
	var bone: String = (ATTACH_OWCA if kto == "owca" else ATTACH).get(p, p)
	var idx := skel.find_bone(bone)
	if idx < 0:
		return self
	var ba := BoneAttachment3D.new(); ba.name = "at_" + p; ba.bone_name = bone
	skel.add_child(ba)
	_attach[p] = ba
	return ba

## Rekwizyt osobny: "dron" (wirniki się kręcą) albo "fiolka" (pocisk Truchla). Zwraca nowy węzeł (dodaj go sam).
static func make_prop(nm: String) -> Node3D:
	var path := DIR + nm + ".glb"
	if not ResourceLoader.exists(path):
		return Node3D.new()
	var n: Node3D = (ResourceLoader.load(path) as PackedScene).instantiate()
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var src := (mi as MeshInstance3D).mesh.surface_get_material(0) as BaseMaterial3D
		var toon := ShaderMaterial.new(); toon.shader = TOON
		if src:
			toon.set_shader_parameter("albedo_tex", src.albedo_texture)
		toon.set_shader_parameter("rim_k", 0.2)
		if nm == "fiolka":
			toon.set_shader_parameter("flash", Color(0.55, 1.0, 0.35, 0.25))  # lekka poświata trucizny
		var ol := ShaderMaterial.new(); ol.shader = OUTLINE; ol.set_shader_parameter("width_px", 1.2)
		toon.next_pass = ol
		(mi as MeshInstance3D).material_override = toon
		(mi as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if nm == "dron":
		var sp := _Spinner.new(); sp.name = "Spinner"; n.add_child(sp)
	return n

class _Spinner extends Node:
	func _process(dt: float) -> void:
		var p := get_parent()
		for i in 4:
			var r := p.find_child("rotor_%d" % i, true, false) as Node3D
			if r:
				r.rotate_y(dt * 40.0 * (1.0 if i % 3 == 0 else -1.0))
		var body := p.get_child(0) as Node3D  # unoszenie
		if body:
			body.position.y = sin(Time.get_ticks_msec() * 0.004) * 0.03

# ——— pętla
func _process(dt: float) -> void:
	if _turning:
		_yaw = lerp_angle(_yaw, _yaw_to, 1.0 - exp(-dt / TURN_T))
		rotation.y = _yaw
		if absf(angle_difference(_yaw, _yaw_to)) < 0.002:
			_yaw = _yaw_to; rotation.y = _yaw; _turning = false
	if ap and anim != "" and ap.is_playing():
		var evs: Dictionary = info.get("anims", {}).get(anim, {}).get("events", {})
		if not evs.is_empty():
			var t := ap.current_animation_position
			for e in evs:
				var et := float(evs[e])
				var hit := (t >= et) if ap.speed_scale >= 0.0 and not _is_backwards() else (t <= et)
				if hit and not _ev_done.has(e):
					_ev_done[e] = true
					if anim == "attack" and kto == "truchel" and e == "release":
						set_prop_visible(false)
					if e == "flask_back":
						set_prop_visible(true)
					anim_event.emit(anim, e)

func _is_backwards() -> bool:
	return ap.get_playing_speed() < 0.0
