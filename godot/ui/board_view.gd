class_name BoardView
extends Node2D
## Plansza heksów flat-top jak w wersji przeglądarkowej (board2d.js): x = 1,5·s·q, y = √3·s·sin40°·(r + q/2).
## Tylko widok: rysuje pola, strefę, podświetlenia, kałuże; zamienia dotyk na heks. Wygląd bierze z HoboTheme.
## Węzły dzieci (warstwy): Puddles → Hl → Units (sortowanie po y) → Fx.

const SQ := 0.6427876          # sin(40°): spłaszczenie perspektywy
const DEPTH := 0.30            # grubość płyty (ułamek s)

var br := 3
var s := 60.0                  # promień heksa w px
var zone := 3
var fog := false               # tryb Mgła: przyciemnienie wszystkich pól (ujawnienia rysuje FxLayer.reveal)
var cells: Array = []
var _hl := {}                  # key -> {"col": Color, "txt": String, "ring": bool}
var _puddles := []             # [{"h": [q,r], "active": bool}]

var units: Node2D
var fx: Node2D
var _hl_layer: Node2D
var _pud_layer: Node2D
var _props: Array[Sprite2D] = []

func _init() -> void:
	_pud_layer = _Layer.new(self, "_draw_puddles"); _pud_layer.name = "Puddles"; add_child(_pud_layer)
	_hl_layer = _Layer.new(self, "_draw_hl"); _hl_layer.name = "Hl"; add_child(_hl_layer)
	units = Node2D.new(); units.name = "Units"; units.y_sort_enabled = true; add_child(units)

## Ustawia planszę: promień i szerokość dostępna w px (skaluje pola do szerokości telefonu).
func setup(radius: int, width: float, height: float) -> void:
	br = radius
	cells = Eng.board(br)
	# szerokość planszy flat-top: (3·br + 2)·s; wysokość: √3·SQ·(2·br+1)·s + grubość + zapas na postacie
	var sw := width / (3.0 * br + 2.1)
	var sh := height / (sqrt(3.0) * SQ * (2 * br + 1) + DEPTH + 1.9)
	s = minf(sw, sh)
	_place_props()
	queue_redraw(); _hl_layer.queue_redraw(); _pud_layer.queue_redraw()

func set_fog(on: bool) -> void:
	if on != fog:
		fog = on
		queue_redraw()

func set_zone(z: int) -> void:
	if z != zone:
		zone = z
		queue_redraw()

func pos_of(h) -> Vector2:
	var a := Eng.hx(h)
	if a.size() < 2:
		return Vector2.ZERO
	return Vector2(1.5 * s * a[0], sqrt(3.0) * s * SQ * (a[1] + a[0] / 2.0))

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

# ——— rysowanie (raz, potem tylko przy zmianie) ———
func _draw() -> void:
	var order := cells.duplicate()
	order.sort_custom(func(a, b): return pos_of(a).y < pos_of(b).y)
	var d := s * DEPTH
	# cień pod płytą
	draw_set_transform(Vector2(0, d * 1.6), 0, Vector2(1, SQ))
	draw_circle(Vector2.ZERO, s * (1.5 * br + 1.35), Color(0, 0, 0, 0.28))
	draw_set_transform(Vector2.ZERO)
	# boki płyty (pseudo-3D)
	for h in order:
		if Eng.hlen(h) == br:
			var c := pos_of(h)
			draw_colored_polygon(hex_poly(c, 1.0, d), HoboTheme.TILE_SIDE)
			draw_polyline(_closed(hex_poly(c, 1.0, d)), HoboTheme.TILE_EDGE, 3.0, true)
	for h in order:
		var c := pos_of(h)
		var col: Color = HoboTheme.TILE if posmod(h[0] - h[1], 3) != 0 else HoboTheme.TILE_ALT
		draw_colored_polygon(hex_poly(c), col)
		draw_colored_polygon(hex_poly(c, 0.82, -s * 0.03), col.lightened(0.05))
		if Eng.hlen(h) > zone:
			draw_colored_polygon(hex_poly(c, 0.98), Color(HoboTheme.ZONE, 0.42))
		if fog:
			draw_colored_polygon(hex_poly(c, 1.0), HoboTheme.FOG)
	for h in order:
		var c := pos_of(h)
		draw_polyline(_closed(hex_poly(c)), HoboTheme.TILE_EDGE, maxf(2.0, s * 0.06), true)
		draw_polyline(_closed(hex_poly(c, 0.93)), HoboTheme.TILE_LINE if Eng.hlen(h) <= zone else Color(1, 0.6, 0.5, 0.6), maxf(1.5, s * 0.025), true)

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
		ci.draw_polyline(_closed(hex_poly(c, 0.9)), Color(col, 0.95), maxf(3.0, s * 0.07), true)
		if e.txt != "":
			var fs := int(s * 0.42)
			var w := HoboTheme.font_title.get_string_size(e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ci.draw_string_outline(HoboTheme.font_title, c + Vector2(-w / 2, fs * 0.36), e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, HoboTheme.PANEL_EDGE)
			ci.draw_string(HoboTheme.font_title, c + Vector2(-w / 2, fs * 0.36), e.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HoboTheme.INK)

## Kilka rekwizytów wokół planszy (tymczasowo – w etapie 2 starówka/pub).
func _place_props() -> void:
	for p in _props:
		p.queue_free()
	_props.clear()
	var names := ["barrel", "crate", "tires", "bush", "rock", "crate", "barrel", "bush2"]
	var spots := [[br + 1, -br - 1], [-br - 1, br + 1], [br + 1, -1], [-br - 1, 1], [1, br], [-1, -br]]
	var i := 0
	for sp in spots:
		if Eng.hlen(sp) <= br:
			continue
		var tex: Texture2D = load("res://assets/board/%s.webp" % names[i % names.size()])
		i += 1
		if tex == null:
			continue
		var spr := Sprite2D.new()
		spr.texture = tex
		spr.centered = false
		var k := s * 1.15 / tex.get_height()
		spr.scale = Vector2(k, k)
		spr.offset = Vector2(-tex.get_width() / 2.0, -tex.get_height() * 0.95)
		spr.position = pos_of(sp) + Vector2(0, -s * 0.1)
		spr.modulate = Color(0.85, 0.82, 0.8)
		units.add_child(spr)
		_props.append(spr)

## Pomocnicza warstwa rysująca przez funkcję właściciela (bez przebudowy węzłów).
class _Layer extends Node2D:
	var owner_view: Node2D
	var fn: String
	func _init(o: Node2D, f: String) -> void:
		owner_view = o; fn = f
	func _draw() -> void:
		owner_view.call(fn, self)
