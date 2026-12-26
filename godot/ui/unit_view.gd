class_name UnitView
extends Node2D
## Postać na planszy (sprite 2D z 8 klatek). JEDNO źródło kierunku: `dir` ustawiane wyłącznie wywołaniem face_*()
## przez odtwarzacz zdarzeń (patrz na cel akcji: atak, ruch, szarża, rzut). Brak autoobracania w trakcie i po animacji;
## zmiana kierunku = natychmiastowa podmiana klatki/odbicia + krótkie przykucnięcie (bez efektu „karty”).
## Tabela klatek i kotwice: Facing (assets/ref/facing.json). Animacje wg 12 zasad (docs/art/ZASADY_ANIMACJI.md):
## węzły self (stopy, cień) → lift (wysokość skoku) → rig (tweeny: zapowiedź, cios, odrzut) → pose (oddech) → body.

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

## Tempo postaci (zasada 9 – różny rytm): [zapowiedź s, cios s, powrót s, oddech rad/s, ciężar]
## Byku i Owca wolniejsi i ciężsi, Żyleta i Truchel szybcy i nerwowi.
const TEMPO := {
	"Byku": [0.17, 0.09, 0.34, 1.7, 1.35], "Owca": [0.14, 0.09, 0.3, 2.0, 1.2],
	"Wiatrak": [0.13, 0.08, 0.27, 2.3, 1.0], "Długi": [0.14, 0.07, 0.26, 2.1, 1.0],
	"Żyleta": [0.09, 0.05, 0.2, 2.9, 0.8], "Ciotka": [0.15, 0.1, 0.3, 2.2, 1.0],
	"Pasterz": [0.14, 0.08, 0.28, 2.0, 1.05], "Truchel": [0.08, 0.06, 0.2, 3.1, 0.8],
	"Sierżant Przemo": [0.11, 0.06, 0.24, 2.5, 0.95]}
## Styl ataku (poza i ruch ciała; broń i smugi rysuje FxLayer)
const STYLE := {"Wiatrak": "swing", "Długi": "thrust", "Żyleta": "shoot", "Sierżant Przemo": "shoot", "Ciotka": "cast",
	"Pasterz": "staff", "Truchel": "throw", "Byku": "punch", "Owca": "punch"}
const GHOSTS := 3

static var _tex_cache := {}
## licznik wymuszonych powrotów do spoczynku (test tempa: przy ×1/×2/POMIŃ animacje mają kończyć się same)
static var settle_fixes := 0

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

var dir := 0                # 0 SE, 1 S, 2 SW, 3 NW, 4 N, 5 NE (jedyne źródło kierunku)
var fx := 1                 # 1 = jak narysowano, -1 = lustro
var attacking := false
var fog_hidden := false     # tryb Mgła: postać niewidoczna dla oglądającego

var lift: Node2D            # wysokość nad ziemią (skok, podskok) – cień zostaje na ziemi
var rig: Node2D             # animacje (tweeny): przesunięcie, skala, obrót – punkt obrotu w stopach
var pose: Node2D            # oddech i przykucnięcie przy zmianie kierunku (w _process) – nie koliduje z tweenami
var body: Sprite2D
var hud: _Hud
var _ghosts: Array[Sprite2D] = []
var _ghost_xf: Array[Transform2D] = []   # położenie duchów w układzie rodzica (plansza)
var _gi := 0
var _tw: Tween
var _flash_tw: Tween
var _t := 0.0
var _hop := 0.0             # wysokość podskoku (cień)
var _breath := true
var _crouch := 0.0          # 0..1, krótkie przykucnięcie przy zmianie kierunku
var _tempo: Array = [0.13, 0.08, 0.27, 2.3, 1.0]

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
	_tempo = TEMPO.get(ch, _tempo)
	# różna faza oddechu dla każdej postaci (stała dla id – powtarzalne zrzuty)
	_t = float(abs(hash(p_id + p_ch)) % 1000) / 1000.0 * TAU
	for i in GHOSTS:
		var g := Sprite2D.new(); g.centered = false; g.visible = false
		add_child(g); _ghosts.append(g); _ghost_xf.append(Transform2D.IDENTITY)
	lift = Node2D.new(); add_child(lift)
	rig = Node2D.new(); lift.add_child(rig)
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

## Zwrot w stronę punktu planszy. Kąt liczony w układzie nie spłaszczonym (jak heksy), bez poprawek z JS.
## Na granicy dwóch sektorów (±4°) zostaje obecny kierunek, jeśli jest jednym z nich – bez drgania.
func face_point(p: Vector2) -> void:
	var v := p - position
	if v.length() < 1.0:
		return
	face_dir(Facing.dir_stable(v, dir))

## Zwrot w stronę heksa (dokładnie wg tabeli z facing.md: d = (6 − dir_index) % 6, gdy cel leży na prostej).
func face_hex(from_h, to_h) -> void:
	var d := Facing.dir_of_hex(from_h, to_h)
	if d >= 0:
		face_dir(d)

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
	# kotwica_x w punkcie 0 – odbicie (scale.x < 0) obraca obraz wokół tego punktu, stopy zostają na heksie
	body.offset = Vector2(-t.get_width() * ax, -t.get_height() * an.y)
	body.scale = Vector2(k * fx, k)

func frame_index() -> int:
	return int(Facing.entry(ch, attacking, dir)[0])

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

## Środek sylwetki (do efektów trafienia).
func mid_pos() -> Vector2:
	return position + Vector2(0, -height_px() * 0.5 - _hop)

# ——— cień i podstawka ———
func _draw() -> void:
	if dead:
		return
	var sh := clampf(1.0 - _hop / (base_w * 1.5), 0.35, 1.0)
	draw_set_transform(Vector2.ZERO, 0, Vector2(1, 0.36))
	draw_circle(Vector2.ZERO, base_w * 0.46 * sh, Color(0.12, 0.08, 0.04, 0.34 * sh))
	draw_arc(Vector2.ZERO, base_w * 0.46, 0, TAU, 32, ring_col, maxf(4.0, base_w * 0.08), true)
	draw_set_transform(Vector2.ZERO)

func _process(delta: float) -> void:
	for i in GHOSTS:
		if _ghosts[i].visible:
			_ghosts[i].transform = position_xf().affine_inverse() * _ghost_xf[i]
	if dead or not _breath:
		return
	# żywy bezruch: oddech (skala Y ±1,8%) + powolne przenoszenie ciężaru; tempo zależne od postaci
	_t += delta
	var b := sin(_t * _tempo[3])
	_crouch = maxf(0.0, _crouch - delta / 0.1)
	var c := sin(_crouch * PI) * 0.08
	pose.scale = Vector2(1.0 - 0.01 * b + c * 0.6, 1.0 + 0.018 * b - c)
	pose.rotation = 0.012 * sin(_t * _tempo[3] * 0.41 + 1.3)

# ——— narzędzia ———
func _new_tween() -> Tween:
	if _tw and _tw.is_valid():
		_tw.kill()
	_tw = create_tween()
	return _tw

func _set_hop(v: float) -> void:
	_hop = v
	lift.position.y = -v
	queue_redraw()

func position_xf() -> Transform2D:
	return Transform2D(0.0, position)

func _fxl() -> FxLayer:
	var f := FxLayer.current
	return f if f != null and is_instance_valid(f) and f.is_inside_tree() else null

## Duch (smuga ruchu): kopia bieżącej klatki, która zanika w miejscu – smear / rozmycie ruchu, unik, szarża.
func _ghost(alpha := 0.45, dur := 0.18, tint := Color.WHITE) -> void:
	if body.texture == null or fog_hidden:
		return
	var g := _ghosts[_gi]
	_gi = (_gi + 1) % GHOSTS
	g.texture = body.texture
	g.offset = body.offset
	# duch zostaje w miejscu (układ rodzica), gdy postać biegnie dalej – pozycję poprawia _process
	_ghost_xf[_ghosts.find(g)] = position_xf() * (lift.transform * rig.transform * pose.transform * body.transform)
	g.transform = lift.transform * rig.transform * pose.transform * body.transform
	g.self_modulate = Color(tint, alpha)
	g.visible = true
	var tw := g.create_tween()
	tw.tween_property(g, "self_modulate:a", 0.0, dur)
	tw.tween_callback(g.hide)

func _dir_to(target: Vector2) -> Vector2:
	var v := target - position
	return v.normalized() if v.length() > 1.0 else Vector2(fx, 0)

## Rozciągnięcie wzdłuż kierunku (zachowuje objętość): poziomo dla ruchu w bok, pionowo dla góra/dół.
static func _stretch(v: Vector2, s: float) -> Vector2:
	if absf(v.x) >= absf(v.y) * 0.8:
		return Vector2(1.0 + s, 1.0 - s * 0.6)
	return Vector2(1.0 - s * 0.5, 1.0 + s)

## Przywraca pozę spoczynkową (po pominięciu animacji / na koniec rundy). Kierunek się NIE zmienia.
func settle() -> void:
	if _tw and _tw.is_valid():
		_tw.kill()
	if _flash_tw and _flash_tw.is_valid():
		_flash_tw.kill()
	if dead:
		return
	if not at_rest():
		settle_fixes += 1
	if not _breath:
		# KO w toku – dokończ od razu (postać znika, nie zostaje leżąca na planszy)
		dead = true
		visible = false
		queue_redraw()
		return
	rig.position = Vector2.ZERO; rig.scale = Vector2.ONE; rig.rotation = 0.0
	_set_hop(0.0)
	body.self_modulate = Color.WHITE
	for g in _ghosts:
		g.visible = false
	set_pose_attack(false)
	if not fog_hidden:
		modulate.a = 1.0

## Czy postać jest w spoczynku (test: po zakończonej akcji nic się nie kręci ani nie wisi).
func at_rest() -> bool:
	var busy := _tw != null and _tw.is_valid() and _tw.is_running()
	return not busy and not attacking and rig.position.length() < 0.5 and absf(rig.rotation) < 0.01 \
		and rig.scale.distance_to(Vector2.ONE) < 0.01 and _hop < 0.5

# ——— ruch ———
func walk_to(p: Vector2, dur := 0.55, hop := 0.18) -> void:
	face_point(p)
	var a := position
	var f := _fxl()
	if f:
		f.play("step", position + Vector2(0, 4))
	var sx := signf(p.x - a.x) if absf(p.x - a.x) > 1.0 else float(fx)
	var tw := _new_tween()
	# zapowiedź: krótkie ugięcie
	tw.tween_property(rig, "scale", Vector2(1.06, 0.94), 0.06)
	tw.tween_method(func(k: float):
		var e := ease_in_out(k)
		position = a.lerp(p, e)
		_set_hop(absf(sin(PI * k * 2.0)) * base_w * hop * 0.6 + sin(PI * k) * base_w * hop * 0.4)
		rig.rotation = sx * 0.05 * sin(PI * k)              # przechył w stronę ruchu
		rig.scale = Vector2(1.06, 0.94).lerp(Vector2(0.97, 1.03), sin(PI * k)), 0.0, 1.0, dur)
	tw.tween_callback(func():
		_set_hop(0)
		var f2 := _fxl()
		if f2:
			f2.play("step", position + Vector2(0, 4)))
	tw.tween_property(rig, "scale", Vector2(1.08, 0.93), 0.05)
	tw.parallel().tween_property(rig, "rotation", 0.0, 0.08)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	_set_hop(0)

## Unik: szybki odskok z duchami, bez zapowiedzi (reakcja).
func dodge_to(p: Vector2, dur := 0.26) -> void:
	face_point(p)
	var a := position
	var sx := signf(p.x - a.x) if absf(p.x - a.x) > 1.0 else float(fx)
	var tw := _new_tween()
	var last := [-1.0]
	tw.tween_method(func(k: float):
		position = a.lerp(p, 1.0 - pow(1.0 - k, 3.0))
		_set_hop(sin(PI * k) * base_w * 0.35)
		rig.rotation = -sx * 0.18 * sin(PI * k)
		rig.scale = _stretch(p - a, 0.16 * sin(PI * k))
		if k - last[0] > 0.22:
			last[0] = k
			_ghost(0.5, 0.22, Color(0.75, 0.6, 1.0)), 0.0, 1.0, dur)
	tw.tween_property(rig, "scale", Vector2(1.12, 0.88), 0.05)
	tw.parallel().tween_property(rig, "rotation", 0.0, 0.05)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	_set_hop(0)

func jump_to(p: Vector2, far := false, dur := 0.62) -> void:
	face_point(p)
	var a := position
	var hgt := base_w * (1.35 if far else 0.9)
	var tw := _new_tween()
	# zapowiedź: głęboki przysiad (ciężar)
	tw.tween_property(rig, "scale", Vector2(1.18, 0.78), _tempo[0])
	tw.tween_callback(func():
		var f := _fxl()
		if f:
			f.play("dust", position + Vector2(0, 6)))
	tw.tween_method(func(k: float):
		position = a.lerp(p, ease_in_out(k))
		_set_hop(sin(PI * k) * hgt)
		# wybicie – rozciągnięcie, w szczycie neutralnie, przed lądowaniem znowu rozciągnięcie
		var s := absf(cos(PI * k)) * 0.14
		rig.scale = Vector2(1.0 - s * 0.6, 1.0 + s), 0.0, 1.0, dur)
	tw.tween_callback(func():
		_set_hop(0)
		var f := _fxl()
		if f:
			f.play("land", position + Vector2(0, 8), {"scale": 1.1 if far else 0.9})
			f.ring(position, Color("c9b58a"), 0.8, 0.4))
	# lądowanie: zgniecenie i powrót z odbiciem
	tw.tween_property(rig, "scale", Vector2(1.24, 0.74), 0.06)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	_set_hop(0)

## Teleport (Truchel): ugięcie → rozciągnięcie w górę i zniknięcie w dymie → pojawienie z rozciągnięciem i zgnieceniem.
func teleport_to(p: Vector2) -> void:
	face_point(p)
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(1.16, 0.82), 0.08)
	tw.tween_callback(func():
		var f1 := _fxl()
		if f1:
			f1.play("poof", position + Vector2(0, -height_px() * 0.4))
			f1.play("teleport", position + Vector2(0, -20), {"cols": [Color("e6fff2"), Color("5fd39c"), Color("1c7a5a")]})
			f1.ono(position + Vector2(0, -height_px() * 0.9), "PSSST", Color("bff5d6"), 0.8, 0.6))
	tw.tween_property(rig, "scale", Vector2(0.25, 1.7), 0.14).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(rig, "position:y", -base_w * 0.3, 0.14)
	tw.parallel().tween_property(body, "self_modulate:a", 0.0, 0.14)
	tw.tween_callback(func():
		position = p
		rig.position = Vector2(0, -base_w * 0.3)
		var f2 := _fxl()
		if f2:
			f2.play("poof", position + Vector2(0, -height_px() * 0.4)))
	tw.tween_interval(0.06)
	tw.tween_property(rig, "scale", Vector2(0.6, 1.4), 0.08)
	tw.parallel().tween_property(body, "self_modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(rig, "position:y", 0.0, 0.08)
	tw.tween_property(rig, "scale", Vector2(1.2, 0.84), 0.07)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	body.self_modulate.a = 1.0

## Odrzut / przesunięcie: ślizg z łukiem, bez obrotu (kierunek patrzenia zostaje), kurz przy lądowaniu.
func slide_to(p: Vector2, dur := 0.42, hop := 0.35) -> void:
	var a := position
	var sx := signf(p.x - a.x) if absf(p.x - a.x) > 1.0 else 0.0
	var tw := _new_tween()
	tw.tween_method(func(k: float):
		position = a.lerp(p, 1.0 - pow(1.0 - k, 2.0))
		_set_hop(sin(PI * k) * base_w * hop)
		rig.rotation = sx * 0.2 * sin(PI * k), 0.0, 1.0, dur)
	tw.tween_callback(func():
		_set_hop(0)
		var f := _fxl()
		if f:
			f.play("land", position + Vector2(0, 8), {"scale": 0.7}))
	tw.tween_property(rig, "scale", Vector2(1.16, 0.84), 0.05)
	tw.parallel().tween_property(rig, "rotation", 0.0, 0.06)
	tw.tween_property(rig, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await tw.finished
	_set_hop(0)

# ——— atak ———
## Atak: zapowiedź (cofnięcie / przysiad / wzniesienie – zależnie od stylu), szybki cios z rozciągnięciem i duchem;
## zwraca w CHWILI TRAFIENIA. Bezwładność (przelot za punkt) i powrót dzieją się w tle. Kierunek: na cel, raz.
func attack(target: Vector2, lunge := 0.22) -> void:
	face_point(target)
	var v := _dir_to(target)
	var sx := signf(v.x) if absf(v.x) > 0.2 else float(fx)
	var st: String = STYLE.get(ch, "punch")
	var an: float = _tempo[0]
	var sk: float = _tempo[1]
	var tw := _new_tween()
	match st:
		"shoot":
			# celowanie: krótki przysiad, potem odrzut broni (ruch DO TYŁU) w chwili strzału
			tw.tween_property(rig, "scale", Vector2(1.06, 0.94), an)
			tw.parallel().tween_property(rig, "position", -v * base_w * 0.03, an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_interval(0.05)
			tw.tween_callback(_ghost.bind(0.35, 0.12))
			tw.tween_property(rig, "position", -v * base_w * 0.14, sk).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "rotation", -sx * 0.1, sk)
			tw.parallel().tween_property(rig, "scale", Vector2(0.95, 1.05), sk)
		"cast":
			# czar: wzniesienie na palcach (rozciągnięcie w górę), potem wyrzut rąk do przodu
			tw.tween_property(rig, "scale", Vector2(0.9, 1.12), an).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_method(_set_hop, 0.0, base_w * 0.12, an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_callback(_ghost.bind(0.4, 0.16, Color(0.85, 0.6, 1.0)))
			tw.tween_property(rig, "position", v * base_w * 0.12, sk).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", _stretch(v, 0.12), sk)
			tw.parallel().tween_method(_set_hop, base_w * 0.12, 0.0, sk)
		"throw":
			# rzut: zamach w tył (przechył), wyrzut z obrotem tułowia do przodu
			tw.tween_property(rig, "rotation", -sx * 0.2, an).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "position", -v * base_w * 0.07, an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_callback(_ghost.bind(0.4, 0.14))
			tw.tween_property(rig, "rotation", sx * 0.16, sk).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "position", v * base_w * 0.1, sk)
		"staff", "swing":
			# zamach: odchylenie i przysiad, cięcie po łuku – obrót tułowia w stronę celu
			var rot := 0.24 if st == "swing" else 0.2
			tw.tween_property(rig, "rotation", -sx * rot * 0.8, an).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", Vector2(1.08, 0.9), an)
			tw.parallel().tween_property(rig, "position", -v * base_w * 0.08, an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_callback(_ghost.bind(0.45, 0.16))
			tw.tween_property(rig, "rotation", sx * rot, sk).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "position", v * base_w * lunge, sk).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", _stretch(v, 0.14), sk)
		"thrust":
			# pchnięcie: cofnięcie całego ciała, wypad z dużym rozciągnięciem wzdłuż włóczni
			tw.tween_property(rig, "position", -v * base_w * 0.14, an).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", _stretch(v, -0.1), an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_callback(_ghost.bind(0.45, 0.16))
			tw.tween_property(rig, "position", v * base_w * (lunge + 0.14), sk).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", _stretch(v, 0.2), sk)
			tw.parallel().tween_property(rig, "rotation", sx * 0.08, sk)
		_:
			# cios: przysiad i cofnięcie, wybuchowy wypad
			tw.tween_property(rig, "position", -v * base_w * 0.1, an).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", Vector2(1.12, 0.86), an)
			tw.tween_callback(set_pose_attack.bind(true))
			tw.tween_callback(_ghost.bind(0.45, 0.16))
			tw.tween_property(rig, "position", v * base_w * lunge, sk).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(rig, "scale", _stretch(v, 0.16), sk)
			tw.parallel().tween_property(rig, "rotation", sx * 0.1, sk)
	await tw.finished
	_recover(0.4)

## Bezwładność i powrót: krótki przelot za punkt, zatrzymanie pozy, spokojny powrót do spoczynku (kierunek bez zmian).
func _recover(hold: float) -> void:
	var tw := _new_tween()
	var p0 := rig.position
	tw.tween_property(rig, "position", p0 * 1.12, 0.06).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE.lerp(rig.scale, 0.4), 0.08)
	tw.tween_interval(hold)
	tw.tween_property(rig, "position", Vector2.ZERO, _tempo[2]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE, _tempo[2]).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "rotation", 0.0, _tempo[2]).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.parallel().tween_method(_set_hop, _hop, 0.0, _tempo[2] * 0.6)
	tw.tween_callback(set_pose_attack.bind(false))

## Rzut / czar (przywołanie, kałuża, dron): poza ataku bez wypadu.
func cast(target: Vector2) -> void:
	face_point(target)
	var v := _dir_to(target)
	var sx := signf(v.x) if absf(v.x) > 0.2 else float(fx)
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(1.1, 0.88), _tempo[0])
	tw.parallel().tween_property(rig, "rotation", -sx * 0.12, _tempo[0])
	tw.tween_callback(set_pose_attack.bind(true))
	tw.tween_property(rig, "position", v * base_w * 0.1, _tempo[1] + 0.04).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", _stretch(v, 0.1), _tempo[1] + 0.04)
	tw.parallel().tween_property(rig, "rotation", sx * 0.1, _tempo[1] + 0.04)
	await tw.finished
	_recover(0.3)

## Szarża po linii (Byku, owca): zapowiedź (grzebanie nogą – cofnięcie), pochylenie do przodu, kurz spod nóg,
## linie pędu i duchy; na końcu hamowanie z przelotem. Poza ataku przez cały bieg.
func charge_to(p: Vector2, dur: float) -> void:
	face_point(p)
	var a := position
	var v := _dir_to(p)
	var sx := signf(v.x) if absf(v.x) > 0.2 else float(fx)
	set_pose_attack(true)
	var tw := _new_tween()
	tw.tween_property(rig, "scale", Vector2(1.14, 0.84), _tempo[0] * 0.8)
	tw.parallel().tween_property(rig, "position", -v * base_w * 0.08, _tempo[0] * 0.8)
	tw.parallel().tween_property(rig, "rotation", -sx * 0.06, _tempo[0] * 0.8)
	tw.tween_callback(func():
		var f := _fxl()
		if f:
			f.speed_lines(self, v, dur + 0.05)
			f.play("dust", position + Vector2(0, 6), {"scale": 1.2}))
	var last := [0.0, 0.0]
	tw.tween_method(func(k: float):
		position = a.lerp(p, k * k * (3.0 - 2.0 * k))
		_set_hop(absf(sin(k * PI * 6.0)) * base_w * 0.06)
		rig.position = rig.position.lerp(Vector2.ZERO, 0.3)
		rig.rotation = sx * 0.04            # klatka szarży jest już pochylona – tylko lekki dodatek
		rig.scale = _stretch(v, 0.1)
		if k - last[0] > 0.12:
			last[0] = k
			var f := _fxl()
			if f:
				f.play("step", position + Vector2(0, 6), {"scale": 1.3})
		if k - last[1] > 0.18:
			last[1] = k
			_ghost(0.4, 0.2), 0.0, 1.0, dur)
	# hamowanie: przelot do przodu i zgniecenie
	tw.tween_property(rig, "position", v * base_w * 0.12, 0.06).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2(1.16, 0.86), 0.06)
	await tw.finished
	_set_hop(0)
	_recover(0.25)

# ——— reakcje ———
## Trafienie: biały błysk (1 klatka) → czerwony → normalnie, odrzut OD sprawcy, zgniecenie, drżenie.
## NIE zmienia kierunku patrzenia (jedno źródło kierunku – akcje postaci).
func hit(from := Vector2.INF, power := 1.0) -> void:
	if _flash_tw and _flash_tw.is_valid():
		_flash_tw.kill()
	body.self_modulate = Color(3.0, 3.0, 3.0)
	_flash_tw = create_tween()
	_flash_tw.tween_interval(0.05)
	_flash_tw.tween_property(body, "self_modulate", Color(2.0, 0.55, 0.5), 0.02)
	_flash_tw.tween_property(body, "self_modulate", Color.WHITE, 0.32)
	var away := Vector2(-fx, 0)
	if from != Vector2.INF and from.distance_to(position) > 1.0:
		away = (position - from).normalized()
	var pw: float = clampf(power, 0.6, 2.0) / float(_tempo[4])
	var sx := signf(away.x) if absf(away.x) > 0.2 else -float(fx)
	set_pose_attack(false)
	var tw := _new_tween()
	tw.tween_property(rig, "position", away * base_w * 0.16 * pw, 0.05).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2(1.14, 0.86), 0.05)
	tw.parallel().tween_property(rig, "rotation", sx * 0.16 * pw, 0.05)
	for i in 3:
		var j := (5.0 if i % 2 == 0 else -5.0) * (1.0 - i * 0.3)
		tw.tween_property(rig, "position", away * base_w * 0.16 * pw * (0.8 - i * 0.2) + Vector2(j, 0), 0.04)
	tw.tween_property(rig, "position", Vector2.ZERO, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "rotation", 0.0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rig, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Tarcza: błysk bańki, niebieska poświata, mały odrzut.
func shield_fx() -> void:
	var f := _fxl()
	if f:
		f.bubble(mid_pos(), height_px() * 0.62, HoboTheme.INFO, 0.6)
		f.play("shield", mid_pos())
	var tw := create_tween()
	tw.tween_property(body, "self_modulate", Color(1.3, 1.8, 2.6), 0.06)
	tw.tween_property(body, "self_modulate", Color.WHITE, 0.4)
	var t2 := _new_tween()
	t2.tween_property(rig, "scale", Vector2(1.08, 0.92), 0.06)
	t2.tween_property(rig, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## KO: błysk, podrzut i wywrotka OD sprawcy, gwiazdki i ptaszki nad głową, zanik.
func ko(from := Vector2.INF) -> void:
	if dead:
		return
	_breath = false
	var side := -float(fx)
	if from != Vector2.INF and absf(position.x - from.x) > 1.0:
		side = signf(position.x - from.x)
	body.self_modulate = Color(3, 3, 3)
	set_pose_attack(false)
	hud.visible = false
	var f := _fxl()
	if f:
		# gwiazdki nad głową leżącej postaci (głowa ląduje po stronie `side`)
		f.ko_stars(self, 1.6, Vector2(side * height_px() * 0.7, -base_w * 0.45))
	var tw := _new_tween()
	tw.tween_property(body, "self_modulate", Color(1.6, 0.6, 0.55), 0.06)
	tw.tween_property(rig, "scale", Vector2(1.15, 0.85), 0.06)
	tw.tween_method(func(k: float):
		_set_hop(sin(PI * k) * base_w * 0.45)
		rig.rotation = side * 1.5 * ease_in_out(k)
		rig.scale = Vector2(1.15, 0.85).lerp(Vector2.ONE, k), 0.0, 1.0, 0.42)
	tw.tween_callback(func():
		var f2 := _fxl()
		if f2:
			f2.play("land", position + Vector2(side * base_w * 0.5, 6), {"scale": 0.9}))
	tw.tween_property(rig, "rotation", side * 1.42, 0.08)
	tw.tween_property(rig, "rotation", side * 1.5, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(body, "self_modulate", Color(0.8, 0.8, 0.8), 0.3)
	tw.tween_interval(0.55)
	tw.tween_property(self, "modulate:a", 0.0, 0.35)
	await tw.finished
	dead = true
	visible = false
	queue_redraw()

func victory() -> void:
	var tw := _new_tween()
	for i in 3:
		tw.tween_property(rig, "scale", Vector2(1.14, 0.84), 0.08)
		tw.tween_method(func(k: float):
			_set_hop(sin(PI * k) * base_w * 0.5)
			rig.scale = Vector2(0.9, 1.12).lerp(Vector2.ONE, k), 0.0, 1.0, 0.34)
		tw.tween_property(rig, "scale", Vector2(1.12, 0.88), 0.05)
		tw.tween_property(rig, "scale", Vector2.ONE, 0.1)
	await tw.finished
	_set_hop(0)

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
