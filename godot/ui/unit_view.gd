class_name UnitView
extends Node2D
## Postać na planszy (sprite 2D z 8 klatek). JEDNO źródło kierunku: `dir` ustawiane wyłącznie wywołaniem face_*()
## przez przebieg gry (patrz na cel akcji). Brak autoobracania w trakcie animacji; zmiana kierunku = natychmiastowa
## podmiana klatki/odbicia (bez efektu „karty”). Tabela klatek: Facing (assets/ref/facing.json).

const MAX_HP := 5
## wysokość postaci względem szerokości podstawki (sprites2d.js: SZ)
const SZ := {"Owca": 1.5, "Byku": 2.2, "Sierżant Przemo": 2.05, "Długi": 2.1, "Wiatrak": 2.1, "Żyleta": 2.0, "Ciotka": 1.95, "Truchel": 1.92, "Pasterz": 2.1}
## kotwice stóp (x) i poprawki wysokości klatek (assets.js: SPRA)
const SPRA := {
	"Wiatrak": [0.441, 0.442, 0.484, 0.49, 0.072, 0.537, 0.537, 0.5, 1.0, 0.984, 0.853, 0.892, 0.885, 1.015, 1.0, 1.0],
	"Długi": [0.521, 0.479, 0.298, 0.479, 0.083, 0.498, 0.541, 0.489, 1.0, 1.0, 0.797, 0.947, 0.855, 1.009, 1.0, 0.987],
	"Żyleta": [0.4, 0.455, 0.341, 0.52, 0.339, 0.559, 0.429, 0.57, 1.0, 1.006, 0.921, 0.912, 0.9, 1.03, 1.0, 0.998],
	"Byku": [0.499, 0.49, 0.305, 0.416, 0.229, 0.508, 0.506, 0.509, 1.0, 0.996, 0.794, 0.81, 0.816, 0.998, 1.0, 0.998],
	"Ciotka": [0.578, 0.556, 0.446, 0.52, 0.415, 0.504, 0.571, 0.475, 1.0, 0.981, 0.925, 0.93, 0.921, 0.969, 1.0, 0.989],
	"Pasterz": [0.438, 0.487, 0.338, 0.538, 0.355, 0.238, 0.497, 0.441, 1.0, 0.996, 0.851, 0.856, 0.856, 0.975, 1.0, 0.994],
	"Truchel": [0.502, 0.505, 0.322, 0.498, 0.314, 0.267, 0.523, 0.467, 1.0, 1.008, 0.854, 0.865, 0.865, 1.029, 1.0, 0.995],
	"Sierżant Przemo": [0.486, 0.49, 0.441, 0.498, 0.394, 0.486, 0.496, 0.491, 1.0, 1.006, 0.907, 0.916, 0.92, 0.998, 1.0, 1.002],
	"Owca": [0.449, 0.389, 0.689, 0.481, 0.198, 0.245, 0.446, 0.419, 1.0, 1.0, 0.873, 0.889, 0.913, 1.0, 1.0, 1.014]}

static var _tex_cache := {}

var id := ""
var ch := ""
var hex: Array = []
var hp := MAX_HP
var bonus := 0
var tag := ""
var col := Color.WHITE
var ring_col := Color.WHITE
var dead := false
var base_w := 60.0          # szerokość podstawki w px (z planszy)

var dir := 0                # 0 SE, 1 S, 2 SW, 3 NW, 4 N, 5 NE
var fx := 1                 # 1 = jak narysowano, -1 = lustro
var attacking := false
var fog_hidden := false     # tryb Mgła: postać niewidoczna dla oglądającego

var rig: Node2D            # animacje (tweeny): pozycja, skala, obrót
var pose: Node2D           # oddech i przykucnięcie przy obrocie (w _process) – nie koliduje z tweenami
var body: Sprite2D
var hud: _Hud
var _tw: Tween
var _flash_tw: Tween
var _t := 0.0
var _hop := 0.0             # wysokość podskoku (wpływa na cień)
var _breath := true
var _crouch := 0.0          # 0..1, krótkie przykucnięcie przy zmianie kierunku

static func textures(c: String) -> Array:
	if _tex_cache.has(c):
		return _tex_cache[c]
	var arr := []
	var k: String = Eng.CH_KEY.get(c, "owca")
	for i in 8:
		arr.append(load("res://assets/chars/%s/spr_%d.webp" % [k, i]))
	_tex_cache[c] = arr
	return arr

func setup(p_id: String, p_ch: String, p_col: Color, p_ring: Color, p_base_w: float, p_tag := "") -> void:
	id = p_id; ch = p_ch; col = p_col; ring_col = p_ring; base_w = p_base_w; tag = p_tag
	_t = randf() * 6.0
	rig = Node2D.new(); add_child(rig)
	pose = Node2D.new(); rig.add_child(pose)
	body = Sprite2D.new(); body.centered = false; pose.add_child(body)
	hud = _Hud.new(); hud.unit = self; add_child(hud)
	_apply_frame()

func set_base_w(w: float) -> void:
	base_w = w; _apply_frame(); queue_redraw(); hud.queue_redraw()

# ——— kierunek (jedyne miejsce zmiany) ———
func face_dir(d: int) -> void:
	if d < 0:
		return
	if d != dir:
		_crouch = 1.0       # natychmiastowa podmiana klatki + krótkie przykucnięcie (bez zwężania do zera)
	dir = d
	_apply_frame()

func face_point(p: Vector2) -> void:
	var v := p - position
	if v.length() < 1.0:
		return
	face_dir(Facing.dir_of(v))

func _apply_frame() -> void:
	if body == null:
		return
	var e: Array = Facing.entry(ch, attacking, dir)
	var img: int = e[0]
	if e[1] != 0:
		fx = e[1]
	var texs := textures(ch)
	var t: Texture2D = texs[clampi(img, 0, 7)]
	if t == null:
		t = texs[0]
	if t == null:
		return
	body.texture = t
	var A: Array = SPRA.get(ch, [])
	var ax: float = A[img] if A.size() > img else 0.5
	var hk: float = A[8 + img] if A.size() > 8 + img else 1.0
	var an := Facing.anchor(ch, img)   # kotwica z audytu (assets/ref/facing.json) ma pierwszeństwo
	if an.x >= 0.0:
		ax = an.x
	var hgt: float = SZ.get(ch, 2.1) * base_w * hk
	var k := hgt / t.get_height()
	body.offset = Vector2(-t.get_width() * ax, -t.get_height() * an.y)
	body.scale = Vector2(k * fx, k)

func set_pose_attack(on: bool) -> void:
	if attacking != on:
		attacking = on
		_apply_frame()

# ——— mgła ———
## Chowa / pokazuje postać (tryb Mgła). Krótkie przenikanie, bez zmiany kierunku ani pozycji.
func set_fog_hidden(h: bool, instant := false) -> void:
	if h == fog_hidden and not instant:
		return
	fog_hidden = h
	var a := 0.0 if h else 1.0
	if instant:
		modulate.a = a
		return
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", a, 0.2)

# ——— stan ———
func set_hp(v: int) -> void:
	hp = v; hud.queue_redraw()

func set_bonus(v: int) -> void:
	bonus = v; hud.queue_redraw()

func height_px() -> float:
	return SZ.get(ch, 2.1) * base_w

func head_pos() -> Vector2:
	return position + Vector2(0, -height_px() - 26)

# ——— rysowanie podstawki i cienia ———
func _draw() -> void:
	if dead:
		return
	var sh := clampf(1.0 - _hop / (base_w * 1.5), 0.35, 1.0)
	draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.36))
	draw_circle(Vector2.ZERO, base_w * 0.42 * sh, Color(0, 0, 0, 0.3 * sh))
	draw_arc(Vector2.ZERO, base_w * 0.46, 0, TAU, 32, ring_col, maxf(4.0, base_w * 0.08), true)
	draw_set_transform(Vector2.ZERO)

func _process(delta: float) -> void:
	if dead or not _breath:
		return
	# oddech (ruch drugorzędny, bardzo subtelny)
	_t += delta
	var b := sin(_t * 2.4)
	_crouch = maxf(0.0, _crouch - delta / 0.12)
	var c := sin(_crouch * PI) * 0.08
	pose.scale = Vector2(1.0 - 0.01 * b + c * 0.6, 1.0 + 0.018 * b - c)

# ——— animacje (zwracają po zakończeniu; await w przebiegu gry) ———
func _new_tween() -> Tween:
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	return _tw

func _set_hop(v: float) -> void:
	_hop = v
	rig.position.y = -v
	queue_redraw()

func walk_to(p: Vector2, dur := 0.55, hop := 0.18) -> void:
	face_point(p)
	var a := position
	var tw := _new_tween()
	tw.tween_method(func(k: float):
		var e := ease_in_out(k)
		position = a.lerp(p, e)
		_set_hop(sin(PI * k) * base_w * hop), 0.0, 1.0, dur)
	await tw.finished
	_set_hop(0)

func jump_to(p: Vector2, far := false, dur := 0.62) -> void:
	face_point(p)
	var a := position
	var tw := _new_tween()
	# zapowiedź: przysiad
	tw.tween_property(rig, "scale", Vector2(1.14, 0.82), 0.09)
	tw.tween_method(func(k: float):
		position = a.lerp(p, ease_in_out(k))
		_set_hop(sin(PI * k) * base_w * (1.25 if far else 0.8))
		rig.scale = Vector2(0.9, 1.12).lerp(Vector2.ONE, k), 0.0, 1.0, dur)
	# lądowanie: zgniecenie i powrót
	tw.tween_property(rig, "scale", Vector2(1.18, 0.8), 0.06)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	_set_hop(0)

func teleport_to(p: Vector2) -> void:
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(0.2, 1.6), 0.16).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.16)
	tw.tween_callback(func(): position = p)
	tw.tween_property(rig, "scale", Vector2(1.2, 0.85), 0.14).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(self, "modulate:a", 1.0, 0.14)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.12)
	await tw.finished

## Atak: zapowiedź (cofnięcie), wypad w stronę celu; zwraca w chwili trafienia, powrót dzieje się w tle.
func attack(target: Vector2, lunge := 0.22) -> void:
	face_point(target)
	var v := (target - position)
	v = v.normalized() if v.length() > 1 else Vector2(fx, 0)
	var tw := _new_tween()
	tw.tween_property(rig, "position", -v * base_w * 0.08, 0.1).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2(1.06, 0.92), 0.1)
	tw.tween_callback(set_pose_attack.bind(true))
	tw.tween_property(rig, "position", v * base_w * lunge, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2(0.94, 1.06), 0.1)
	await tw.finished
	_recover(0.45)

func _recover(hold: float) -> void:
	var tw := _new_tween()
	tw.tween_interval(hold)
	tw.tween_property(rig, "position", Vector2.ZERO, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE, 0.22)
	tw.tween_callback(set_pose_attack.bind(false))

## Rzut / czar: krótka poza ataku bez wypadu.
func cast(target: Vector2) -> void:
	face_point(target)
	var v := (target - position).normalized()
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(1.08, 0.9), 0.1)
	tw.tween_callback(set_pose_attack.bind(true))
	tw.tween_property(rig, "position", v * base_w * 0.08, 0.12)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE, 0.12)
	await tw.finished
	_recover(0.35)

## Szarża po linii (Byku): pozostaje w pozie ataku przez cały bieg.
func charge_to(p: Vector2, dur: float) -> void:
	face_point(p)
	set_pose_attack(true)
	var a := position
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(1.12, 0.86), 0.08)
	tw.tween_method(func(k: float):
		position = a.lerp(p, k * k * (3.0 - 2.0 * k))
		_set_hop(absf(sin(k * PI * 6.0)) * base_w * 0.05), 0.0, 1.0, dur)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE, 0.15)
	await tw.finished
	_set_hop(0)
	_recover(0.3)

## Trafienie: błysk i drżenie. NIE zmienia kierunku.
func hit() -> void:
	if _flash_tw and _flash_tw.is_valid():
		_flash_tw.kill()
	body.self_modulate = Color(2.6, 2.0, 2.0)
	_flash_tw = create_tween()
	_flash_tw.tween_property(body, "self_modulate", Color.WHITE, 0.35)
	var tw := _new_tween()
	for i in 4:
		tw.tween_property(rig, "position:x", (6.0 if i % 2 == 0 else -6.0) * (1.0 - i * 0.2), 0.04)
	tw.tween_property(rig, "position", Vector2.ZERO, 0.05)
	tw.tween_callback(set_pose_attack.bind(false))

func shield_fx() -> void:
	var tw := create_tween()
	tw.tween_property(body, "self_modulate", Color(1.2, 1.8, 2.6), 0.08)
	tw.tween_property(body, "self_modulate", Color.WHITE, 0.4)

## Odrzut / przesunięcie: ślizg z małym łukiem, bez obrotu.
func slide_to(p: Vector2, dur := 0.42, hop := 0.35) -> void:
	var a := position
	var tw := _new_tween()
	tw.tween_method(func(k: float):
		position = a.lerp(p, 1.0 - pow(1.0 - k, 2.0))
		_set_hop(sin(PI * k) * base_w * hop), 0.0, 1.0, dur)
	await tw.finished
	_set_hop(0)

func ko() -> void:
	if dead:
		return
	_breath = false
	var tw := _new_tween()
	tw.tween_property(rig, "rotation", -fx * 1.35, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(self, "modulate:a", 0.0, 0.9).set_delay(0.3)
	await tw.finished
	dead = true
	visible = false

func victory() -> void:
	var tw := _new_tween()
	for i in 3:
		tw.tween_method(func(k: float): _set_hop(sin(PI * k) * base_w * 0.5), 0.0, 1.0, 0.36)
	await tw.finished

func pop_in() -> void:
	rig.scale = Vector2(0.3, 1.6)
	modulate.a = 0.0
	var tw := _new_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(rig, "scale", Vector2(1.2, 0.82), 0.16).set_ease(Tween.EASE_OUT)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished

static func ease_in_out(k: float) -> float:
	return k * k * (3.0 - 2.0 * k)

## Pasek HP + numer gracza nad głową (osobny węzeł rysowany nad sprite'em).
class _Hud extends Node2D:
	var unit: UnitView
	func _draw() -> void:
		if unit == null or unit.dead or unit.ch == "Owca":
			return
		HoboTheme.fonts()
		var w := unit.base_w * 0.95
		var y := -unit.height_px() - 14.0
		var seg := w / MAX_HP
		draw_rect(Rect2(-w / 2 - 3, y - 3, w + 6, 16), Color(0, 0, 0, 0.75))
		var c := HoboTheme.OK if unit.hp > 2 else (Color("f0a020") if unit.hp > 1 else HoboTheme.HIT)
		for i in MAX_HP:
			var r := Rect2(-w / 2 + i * seg + 1, y, seg - 2, 10)
			draw_rect(r, c if i < unit.hp else Color(1, 1, 1, 0.12))
		if unit.tag != "":
			var fs := 22
			var tw := HoboTheme.font_bold.get_string_size(unit.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var p := Vector2(-tw / 2, y - 8)
			draw_string_outline(HoboTheme.font_bold, p, unit.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, HoboTheme.PANEL_EDGE)
			draw_string(HoboTheme.font_bold, p, unit.tag, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, unit.ring_col.lightened(0.35))
		if unit.bonus > 0:
			UnitView.draw_star(self, Vector2(w / 2 + 16, y + 5), 14.0, HoboTheme.GOLD)

static func draw_star(ci: CanvasItem, c: Vector2, r: float, color: Color) -> void:
	var p := PackedVector2Array()
	for i in 10:
		var a := -PI / 2 + i * PI / 5
		p.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.45))
	ci.draw_colored_polygon(p, color)
	p.append(p[0])
	ci.draw_polyline(p, HoboTheme.PANEL_EDGE, 2.0, true)
