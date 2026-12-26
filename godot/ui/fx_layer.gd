class_name FxLayer
extends Node2D
## Lekkie efekty walki rysowane w jednym węźle (bez tworzenia węzłów w trakcie gry):
## błyski pól ataku, linie strzałów, odłamki, wylatujące liczby obrażeń i napisy.
## Wszystkie obiekty z puli (stała liczba), więc brak alokacji w trakcie animacji.

const POOL := 48

class Fx:
	var on := false
	var kind := 0          # 0 tekst, 1 błysk pola, 2 linia, 3 odłamki, 4 pierścień
	var t := 0.0
	var dur := 1.0
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var col := Color.WHITE
	var txt := ""
	var size := 40.0
	var seed := 0

var board: BoardView
var _pool: Array[Fx] = []
var _active := 0

func _init() -> void:
	for i in POOL:
		_pool.append(Fx.new())
	set_process(false)

func _take() -> Fx:
	for f in _pool:
		if not f.on:
			return f
	# pula pełna – nadpisz najstarszy
	var old := _pool[0]
	for f in _pool:
		if f.t / f.dur > old.t / old.dur:
			old = f
	return old

func _start(f: Fx, kind: int, dur: float) -> Fx:
	f.on = true; f.kind = kind; f.t = 0.0; f.dur = dur; f.seed = randi()
	set_process(true)
	return f

## Liczba / napis wylatujący nad punktem.
func text(p: Vector2, s: String, col: Color, size := 52.0, dur := 1.1) -> void:
	var f := _start(_take(), 0, dur)
	f.a = p; f.txt = s; f.col = col; f.size = size

func flash_cell(h, col: Color, dur := 0.6) -> void:
	var f := _start(_take(), 1, dur)
	f.a = board.pos_of(h); f.col = col

func line(a: Vector2, b: Vector2, col: Color, width := 10.0, dur := 0.45) -> void:
	var f := _start(_take(), 2, dur)
	f.a = a; f.b = b; f.col = col; f.size = width

func burst(p: Vector2, col: Color, size := 1.0, dur := 0.55) -> void:
	var f := _start(_take(), 3, dur)
	f.a = p; f.col = col; f.size = size

func ring(p: Vector2, col: Color, size := 1.0, dur := 0.5) -> void:
	var f := _start(_take(), 4, dur)
	f.a = p; f.col = col; f.size = size

## Tryb Mgła: krótki błysk „odsłonięcia” pola (jasne wnętrze + rozchodzący się obrys).
func reveal(h, dur := 0.9) -> void:
	var f := _start(_take(), 5, dur)
	f.a = board.pos_of(h); f.col = HoboTheme.REVEAL

func clear_all() -> void:
	for f in _pool:
		f.on = false
	queue_redraw()

func _process(delta: float) -> void:
	var any := false
	for f in _pool:
		if f.on:
			f.t += delta
			if f.t >= f.dur:
				f.on = false
			else:
				any = true
	queue_redraw()
	if not any:
		set_process(false)

func _draw() -> void:
	HoboTheme.fonts()
	for f in _pool:
		if not f.on:
			continue
		var k := f.t / f.dur
		match f.kind:
			0:
				# wyskok z przesadą, potem unoszenie i zanik
				var pop := 1.0 + 0.6 * maxf(0.0, 1.0 - k * 6.0)
				var fs := int(f.size * pop)
				var p := f.a + Vector2(0, -70.0 * (1.0 - pow(1.0 - k, 2.0)))
				var w := HoboTheme.font_title.get_string_size(f.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				var al := 1.0 if k < 0.7 else (1.0 - (k - 0.7) / 0.3)
				draw_string_outline(HoboTheme.font_title, p + Vector2(-w / 2, 0), f.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(8, fs / 5), Color(HoboTheme.PANEL_EDGE, al))
				draw_string(HoboTheme.font_title, p + Vector2(-w / 2, 0), f.txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(f.col, al))
			1:
				var al := sin(PI * minf(1.0, k * 1.4)) * 0.75
				draw_colored_polygon(board.hex_poly(f.a, 0.92), Color(f.col, al))
				var pl := board.hex_poly(f.a, 0.92); pl.append(pl[0])
				draw_polyline(pl, Color(1, 1, 1, al), 4.0, true)
			2:
				var e := minf(1.0, k * 2.2)
				var al := 1.0 if k < 0.55 else (1.0 - (k - 0.55) / 0.45)
				draw_line(f.a, f.a.lerp(f.b, e), Color(f.col, al), f.size, true)
				draw_line(f.a, f.a.lerp(f.b, e), Color(1, 1, 1, al * 0.8), f.size * 0.35, true)
			3:
				var rng := RandomNumberGenerator.new(); rng.seed = f.seed
				var n := 9
				for i in n:
					var ang := TAU * i / n + rng.randf() * 0.6
					var d := (48.0 + rng.randf() * 52.0) * f.size * (1.0 - pow(1.0 - k, 3.0))
					var r := (5.0 + rng.randf() * 7.0) * (1.0 - k * 0.8) * f.size
					draw_circle(f.a + Vector2(cos(ang), sin(ang) * 0.75) * d, r, Color(f.col if i % 2 == 0 else Color.WHITE, 1.0 - k))
			5:
				var al := (1.0 - k) * 0.8
				draw_colored_polygon(board.hex_poly(f.a, 0.95), Color(f.col, al * 0.55))
				var pl := board.hex_poly(f.a, 0.95 + 0.2 * k); pl.append(pl[0])
				draw_polyline(pl, Color(f.col, al), 5.0, true)
			4:
				draw_set_transform(f.a, 0, Vector2(1, 0.5))
				draw_arc(Vector2.ZERO, 20.0 + 90.0 * f.size * k, 0, TAU, 32, Color(f.col, 1.0 - k), 8.0 * (1.0 - k) + 1.0, true)
				draw_set_transform(Vector2.ZERO)
