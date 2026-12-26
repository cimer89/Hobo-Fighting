class_name BoardView
extends Node2D
## Plansza heksów flat-top na chodniku starówki przed pubem „Pod Kuflem”: x = 1,5·s·q, y = √3·s·SQ·(r + q/2)
## (rzut lekko z góry, ~53°, SQ = 0,80 – wg docs/art/MAPA_STAROWKA.md).
## Tylko widok: płyty pól (tekstury z atlasu, rysowane raz – przerysowanie tylko przy zmianie strefy/mgły), strefa
## (czerwonawe płyty z pasami + taśma straży miejskiej i koguty), mgła, podświetlenia, kałuże; zamienia dotyk na heks.
## Scena starówki (tło, dekoracje, gagi): ui/scene/street_stage.gd, ui/scene/street_gags.gd – zero wpływu na zasady.
## Warstwy (kolejność dzieci): Stage (za planszą) → płyty (_draw) → Zone → Puddles → Hl → Units (sortowanie po y,
## razem z wysokimi dekoracjami bocznymi) → Front (dymki i lecące elementy gagów) → [Fly, Fx – dokłada GameFlow].

const SQ := 0.80               # spłaszczenie osi Y (rzut z góry ~53°); zgodne z grafiką płyt (manifest.sq)
const DEPTH := 0.1375          # grubość płyty (ułamek s) – jak w grafice (11 px przy s = 80)
const HEAD := 2.12             # miejsce nad środkiem górnego pola na najwyższą postać (Byku), w s
const TAG_PX := 46.0           # etykieta gracza i pipsy HP nad głową (px)
const S_MAX := 80.0            # heks nie większy niż przy promieniu 2 (UI_MOBILE: ~80)

var br := 3
var s := 60.0                  # promień heksa w px
var zone := 3
var fog := false               # tryb Mgła: przyciemnienie wszystkich pól (ujawnienia rysuje FxLayer.reveal)
var cells: Array = []
var view_rect := Rect2(-360, -720, 720, 1440)   # ekran w układzie planszy (do tła)
var hud_y := -560.0            # dolna krawędź górnego HUD w układzie planszy
var _hl := {}                  # key -> {"col": Color, "txt": String, "ring": bool}
var _puddles := []             # [{"h": [q,r], "active": bool}]

var stage: StreetStage
var zone_tape: ZoneTape
var units: Node2D
var front: Node2D
var fx: Node2D
var _hl_layer: Node2D
var _pud_layer: Node2D

func _init() -> void:
	stage = StreetStage.new()
	stage.name = "Stage"
	stage.board = self
	stage.show_behind_parent = true      # tło starówki pod płytami planszy
	add_child(stage)
	zone_tape = ZoneTape.new()
	zone_tape.name = "Zone"
	zone_tape.board = self
	add_child(zone_tape)
	_pud_layer = _Layer.new(self, "_draw_puddles"); _pud_layer.name = "Puddles"; add_child(_pud_layer)
	_hl_layer = _Layer.new(self, "_draw_hl"); _hl_layer.name = "Hl"; add_child(_hl_layer)
	units = Node2D.new(); units.name = "Units"; units.y_sort_enabled = true; add_child(units)
	front = Node2D.new(); front.name = "Front"; add_child(front)

## Układ na ekran telefonu: heks tak duży, jak pozwala szerokość i miejsce między górnym HUD (top) a dolnym panelem
## (bottom = rezerwa na najwyższy panel akcji). Zwraca pozycję środka planszy na ekranie (dla węzła świata).
func fit_screen(radius: int, vs: Vector2, top: float, bottom: float) -> Vector2:
	br = radius
	cells = Eng.board(br)
	var r3 := sqrt(3.0)
	var sw := (vs.x - 12.0) / (3.0 * br + 2.0)
	var span := HEAD + 2.0 * br * r3 * SQ + 0.866 * SQ + DEPTH      # od czubka głowy w górnym rzędzie do dołu płyt
	var avail := vs.y - top - bottom
	var sh := (avail - TAG_PX) / span
	s = minf(minf(sw, sh), S_MAX)
	# zapas w pionie (gdy ogranicza szerokość): 65% w górę (więcej starówki), 35% pod planszę
	var slack := maxf(0.0, avail - TAG_PX - span * s)
	var bottom_edge := br * r3 * s * SQ + 0.866 * s * SQ + DEPTH * s
	var cy := vs.y - bottom - slack * 0.35 - bottom_edge
	view_rect = Rect2(-vs.x / 2.0, -cy, vs.x, vs.y)
	hud_y = top - 14.0 - cy
	_rebuild()
	return Vector2(vs.x / 2.0, cy)

## Zgodność wstecz (testy): skaluje pola do szerokości/wysokości, tło liczone dla ekranu 720×1440.
func setup(radius: int, width: float, height: float) -> void:
	br = radius
	cells = Eng.board(br)
	var sw := width / (3.0 * br + 2.1)
	var sh := height / (sqrt(3.0) * SQ * (2 * br + 1) + DEPTH + 1.9)
	s = minf(minf(sw, sh), S_MAX)
	view_rect = Rect2(-360, -height * 0.5 - 200, 720, 1440)
	hud_y = view_rect.position.y + 186
	_rebuild()

func _rebuild() -> void:
	stage.build()
	zone_tape.rebuild(false)
	queue_redraw(); _hl_layer.queue_redraw(); _pud_layer.queue_redraw()

func set_fog(on: bool) -> void:
	if on != fog:
		fog = on
		queue_redraw()

## Strefa (promień); zmniejszenie = animacja taśmy + gag strażnika (dekoracja).
func set_zone(z: int) -> void:
	if z == zone:
		return
	var old := mini(zone, br)
	zone = z
	queue_redraw()
	var shrink := mini(z, br) < old
	zone_tape.rebuild(shrink and is_inside_tree())
	if shrink:
		stage.on_zone(old, mini(z, br))

## Zdarzenie silnika z odtwarzania rundy -> gagi otoczenia (tylko dekoracja).
func on_event(e: Dictionary) -> void:
	if stage and stage.gags:
		stage.gags.on_event(e)

## Koniec partii -> gagi końcowe (barman z tacą, śpiący klaszcze).
func on_game_end() -> void:
	if stage and stage.gags:
		stage.gags.on_game_end()

func in_zone(h) -> bool:
	return Eng.hlen(h) <= zone

func pos_of(h) -> Vector2:
	var a := Eng.hx(h)
	if a.size() < 2:
		return Vector2.ZERO
	return Vector2(1.5 * s * a[0], sqrt(3.0) * s * SQ * (a[1] + a[0] / 2.0))

func half_h() -> float:
	return s * SQ * 0.866

## Połowa wysokości heksa w odległości poziomej dx od środka (-1 poza heksem).
func _ext(c: Vector2, x: float) -> float:
	var dx := absf(x - c.x)
	if dx >= s:
		return -1.0
	return half_h() if dx <= s * 0.5 else half_h() * (s - dx) / (s * 0.5)

## Najwyższa górna krawędź pól w pasie x0..x1 (INF, gdy brak pól) – do stawiania dekoracji bez nachodzenia na pola.
func top_edge_at(x0: float, x1: float) -> float:
	var best := INF
	for h in cells:
		var c := pos_of(h)
		var e := _ext(c, clampf(c.x, x0, x1))
		if e >= 0.0:
			best = minf(best, c.y - e)
	return best

## Najniższa dolna krawędź pól (z grubością płyty) w pasie x0..x1 (-INF, gdy brak pól).
func bottom_edge_at(x0: float, x1: float) -> float:
	var best := -INF
	for h in cells:
		var c := pos_of(h)
		var e := _ext(c, clampf(c.x, x0, x1))
		if e >= 0.0:
			best = maxf(best, c.y + e + DEPTH * s)
	return best

## Punkt w układzie planszy -> heks [q, r] (albo [] poza planszą). Dokładna geometria, bez wielokątów z SVG.
func hex_at(local: Vector2) -> Array:
	var x := local.x / s
	var y := local.y / (s * SQ)
	var qf := 2.0 / 3.0 * x
	var rf := -1.0 / 3.0 * x + sqrt(3.0) / 3.0 * y
	var h := _round(qf, rf)
	return h if Eng.hlen(h) <= br else []

func _round(qf: float, rf: float) -> Array:
	var sf := -qf - rf
	var q := roundi(qf); var r := roundi(rf); var ss := roundi(sf)
	var dq := absf(q - qf); var dr := absf(r - rf); var ds := absf(ss - sf)
	if dq > dr and dq > ds:
		q = -r - ss
	elif dr > ds:
		r = -q - ss
	return [q, r]

func hex_poly(c: Vector2, k := 1.0, dy := 0.0) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in 6:
		var a := i * PI / 3.0
		p.append(c + Vector2(cos(a) * s * k, sin(a) * s * k * SQ + dy))
	return p

# ——— podświetlenia ———
func clear_hl() -> void:
	if _hl.is_empty():
		return
	_hl.clear(); _hl_layer.queue_redraw()

func set_hl(h, col: Color, txt := "", ring := false) -> void:
	var k := Eng.key(h)
	if k == "":
		return
	_hl[k] = {"h": Eng.hx(h), "col": col, "txt": txt, "ring": ring}
	_hl_layer.queue_redraw()

func hl_many(list: Array, col: Color) -> void:
	for h in list:
		set_hl(h, col)

func set_puddles(list: Array) -> void:
	_puddles = list; _pud_layer.queue_redraw()

# ——— rysowanie płyt (raz, potem tylko przy zmianie strefy/mgły) ———
func _draw() -> void:
	if cells.is_empty():
		return
	var order := cells.duplicate()
	order.sort_custom(func(a, b): return pos_of(a).y < pos_of(b).y)
	var pm: Dictionary = BoardArt.man().get("plate", {})
	var k := s / float(pm.get("ref_s", 80.0))
	for h in order:
		var c := pos_of(h)
		var out := Eng.hlen(h) > zone
		var nm := ("plate_red_%d" if out else "plate_%d") % posmod(h[0] - h[1], 3)
		var t := BoardArt.tex(nm)
		if t:
			var an := BoardArt.anchor(nm)
			draw_texture_rect(t, Rect2(c - an * k, t.get_size() * k), false)
		else:
			draw_colored_polygon(hex_poly(c), HoboTheme.ZONE if out else HoboTheme.TILE)
		if fog:
			draw_colored_polygon(hex_poly(c, 0.97), HoboTheme.FOG)

func _closed(p: PackedVector2Array) -> PackedVector2Array:
	var q := p.duplicate(); q.append(p[0]); return q

func _draw_puddles(ci: Node2D) -> void:
	for p in _puddles:
		var c := pos_of(p.h)
		var k := 0.78 if p.active else 0.45
		ci.draw_colored_polygon(hex_poly(c, k), Color(HoboTheme.POISON, 0.55 if p.active else 0.35))
		ci.draw_colored_polygon(hex_poly(c, k * 0.55, -s * 0.05), Color(0.8, 1, 0.5, 0.35))
		ci.draw_polyline(_closed(hex_poly(c, k)), Color("2f5a12"), 3.0, true)

func _draw_hl(ci: Node2D) -> void:
	HoboTheme.fonts()
	for k in _hl:
		var e: Dictionary = _hl[k]
		var c := pos_of(e.h)
		var col: Color = e.col
		if not e.ring:
			ci.draw_colored_polygon(hex_poly(c, 0.9), Color(col, 0.38))
		ci.draw_polyline(_closed(hex_poly(c, 0.9)), Color(HoboTheme.PANEL_EDGE, 0.6), maxf(5.0, s * 0.1), true)
		ci.draw_polyline(_closed(hex_poly(c, 0.9)), Color(col, 0.95), maxf(3.0, s * 0.065), true)
		if e.txt != "":
			var fs := int(s * 0.42)
			var w := HoboTheme.font_title.get_string_size(e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ci.draw_string_outline(HoboTheme.font_title, c + Vector2(-w / 2, fs * 0.36), e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, HoboTheme.PANEL_EDGE)
			ci.draw_string(HoboTheme.font_title, c + Vector2(-w / 2, fs * 0.36), e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HoboTheme.INK)

## Pomocnicza warstwa rysująca przez funkcję właściciela (bez przebudowy węzłów).
class _Layer extends Node2D:
	var owner_view: Node2D
	var fn: String
	func _init(o: Node2D, f: String) -> void:
		owner_view = o; fn = f
	func _draw() -> void:
		owner_view.call(fn, self)
