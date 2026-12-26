class_name FxLayer
extends Node2D
## Efekty walki rysowane w jednym węźle (+ węzeł cząsteczek FxParticles z dwiema warstwami: zwykłą i addytywną).
## Wszystko z puli (stała liczba obiektów) – brak alokacji węzłów w trakcie animacji.
## Komiksowe onomatopeje (font Bangers z assets/fx), liczby obrażeń, smugi broni (wachlarz, pchnięcie, cięcie kija),
## tracery strzałów i błyski lufy, pociski po łuku (butelka, kula magii), bańka tarczy, linie pędu, gwiazdki KO,
## błyski pól, hit-stop. Styl i czasy: docs/art/BIBLIA_STYLU.md §6 (efekt mówi, co się stało, w 0,3–0,6 s).

const POOL := 64
const INK := Color("2b1b10")
const PAPER := Color("f7eedc")
const BANG := Color("ffd23f")
const FONT_PATH := "res://assets/fx/Bangers-Regular.ttf"

enum { TEXT, CELL, LINE, RING_K, REVEAL, ONO, NUM, SMEAR, THRUST, TRACER, PROJ, BUBBLE, SPEED, STARS, FLASH, LASER }
enum { PROJ_BOTTLE, PROJ_ORB, PROJ_BULLET }

## Aktualna warstwa efektów (jedna plansza naraz) – postacie (UnitView) dokładają kurz, duchy itp.
static var current: FxLayer
static var font_comic: Font
## „Ogranicz efekty” (biblia §6): wyłącza wstrząs, hit-stop i błyski.
static var reduced := false
## suma efektów/cząsteczek usuniętych przez clear_all (test: ile „wisiało” po rundzie)
static var leftover := 0

class Fx:
	var on := false
	var kind := 0
	var t := 0.0
	var dur := 1.0
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var c := Vector2.ZERO          # dodatkowe parametry (np. kąty smugi, wysokość łuku)
	var col := Color.WHITE
	var txt := ""
	var size := 40.0
	var seed := 0
	var sub := 0
	var node: Node2D

var board: BoardView
var parts: FxParticles
## pozycja sprawcy ostatniego ataku (kierunek odrzutu przy obrażeniach) – ustawia odtwarzacz zdarzeń
var src := Vector2.INF
var _pool: Array[Fx] = []

func _init() -> void:
	for i in POOL:
		_pool.append(Fx.new())
	parts = FxParticles.new()
	parts.name = "Parts"
	add_child(parts)
	set_process(false)

func _enter_tree() -> void:
	current = self

func _exit_tree() -> void:
	if current == self:
		current = null

static func comic_font() -> Font:
	if font_comic == null:
		font_comic = load(FONT_PATH) if ResourceLoader.exists(FONT_PATH) else null
		if font_comic == null:
			HoboTheme.fonts()
			font_comic = HoboTheme.font_title
	return font_comic

## skala efektów względem rozmiaru heksa (projekt: heks s≈60 px)
func unit() -> float:
	return (board.s if board else 60.0) / 60.0

func _take() -> Fx:
	for f in _pool:
		if not f.on:
			return f
	var old := _pool[0]
	for f in _pool:
		if f.t / f.dur > old.t / old.dur:
			old = f
	return old

func _start(kind: int, dur: float) -> Fx:
	var f := _take()
	f.on = true; f.kind = kind; f.t = 0.0; f.dur = maxf(0.01, dur); f.seed = randi(); f.sub = 0; f.node = null
	f.txt = ""; f.size = 1.0; f.c = Vector2.ZERO
	set_process(true)
	return f

## Czy coś jeszcze trwa (test: po rundzie nic nie zostaje na ekranie).
func busy() -> bool:
	for f in _pool:
		if f.on:
			return true
	return parts.busy()

func active_count() -> int:
	var n := 0
	for f in _pool:
		if f.on:
			n += 1
	return n

# ——————————————————————————————— API (stare: text, flash_cell, line, burst, ring, reveal, clear_all)
## Napis wylatujący nad punktem (czcionka komiksowa, obrys atramentem).
func text(p: Vector2, s: String, col: Color, size := 52.0, dur := 1.1) -> void:
	var f := _start(TEXT, dur)
	f.a = p; f.txt = s; f.col = col; f.size = size * clampf(unit(), 0.75, 1.3)

func flash_cell(h, col: Color, dur := 0.6, delay := 0.0) -> void:
	if board == null:
		return
	var f := _start(CELL, dur + delay)
	f.a = board.pos_of(h); f.col = col; f.c = Vector2(delay, 0)

func line(a: Vector2, b: Vector2, col: Color, width := 10.0, dur := 0.45) -> void:
	var f := _start(LINE, dur)
	f.a = a; f.b = b; f.col = col; f.size = width

## Wybuch odłamków/iskier (preset „hit” w kolorze).
func burst(p: Vector2, col: Color, size := 1.0, _dur := 0.55) -> void:
	parts.k = unit() * 0.9
	parts.play("hit", p, {"scale": size, "cols": [Color.WHITE, col, col.darkened(0.4)]})

func ring(p: Vector2, col: Color, size := 1.0, dur := 0.5) -> void:
	var f := _start(RING_K, dur)
	f.a = p; f.col = col; f.size = size

## Tryb Mgła: krótki błysk „odsłonięcia” pola.
func reveal(h, dur := 0.9) -> void:
	if board == null:
		return
	var f := _start(REVEAL, dur)
	f.a = board.pos_of(h); f.col = HoboTheme.REVEAL

func clear_all() -> void:
	leftover += active_count() + parts.count()
	for f in _pool:
		f.on = false
		f.node = null
	parts.clear()
	queue_redraw()
	set_process(false)

# ——————————————————————————————— nowe efekty
## Preset cząsteczek (biblioteka Game_Assets/06): hit, shield, dust, land, impact, fan, muzzle, explosion, toxic,
## wool, teleport, gas, dice, build, ko + splash, magic, trail_magic, chips, step, poof.
func play(name: String, p: Vector2, opts := {}) -> void:
	parts.k = unit() * 0.9
	parts.play(name, p, opts)

func trail(name: String, a: Vector2, b: Vector2, dur: float, opts := {}) -> void:
	parts.k = unit() * 0.9
	parts.trail(name, a, b, dur, opts)

## Onomatopeja komiksowa: postrzępiona gwiazda + napis (Bangers), wyskok z przesadą, krótki bezruch, zanik.
func ono(p: Vector2, s: String, col := BANG, size_k := 1.0, dur := 0.75) -> void:
	# inscenizacja: jedna onomatopeja na miejsce – nowa w pobliżu świeżej (<0,2 s) zostaje pominięta
	for o in _pool:
		if o.on and o.kind == ONO and o.t < 0.2 and o.a.distance_to(p) < 90.0 * unit():
			return
	var f := _start(ONO, dur)
	f.a = p; f.txt = s; f.col = col; f.size = size_k

## Liczba obrażeń: skok po łuku do góry i w bok, wyskok skali, zanik.
func number(p: Vector2, s: String, col := HoboTheme.HIT, dur := 1.0) -> void:
	var f := _start(NUM, dur)
	f.a = p; f.txt = s; f.col = col; f.c = Vector2(randf_range(-1.0, 1.0), 0)

## Smuga łuku (wachlarz Wiatraka, kij Pasterza): pasmo wokół `center` od kąta a0 do a1 (radiany, kąt w układzie
## nie spłaszczonym), promienie r0..r1. Rysowane ze spłaszczeniem planszy.
func smear(center: Vector2, a0: float, a1: float, r0: float, r1: float, col: Color, dur := 0.32) -> void:
	var f := _start(SMEAR, dur)
	f.a = center; f.b = Vector2(r0, r1); f.c = Vector2(a0, a1); f.col = col

## Pchnięcie (włócznia Długiego): klin wystrzeliwuje z a do b i cofa się.
func thrust(a: Vector2, b: Vector2, col: Color, dur := 0.3) -> void:
	var f := _start(THRUST, dur)
	f.a = a; f.b = b; f.col = col

## Tracer pocisku a→b (Żyleta, Przemo) + zanikający ślad.
func tracer(a: Vector2, b: Vector2, col: Color, dur := 0.32, width := 5.0) -> void:
	var f := _start(TRACER, dur)
	f.a = a; f.b = b; f.col = col; f.size = width

## Błysk lufy / uderzenia: gwiazda w kierunku `dir`.
func flash(p: Vector2, dir: float, col := Color("fff3b0"), size := 1.0, dur := 0.12) -> void:
	var f := _start(FLASH, dur)
	f.a = p; f.c = Vector2(dir, 0); f.col = col; f.size = size

## Pocisk po łuku (butelka Truchla, kula Ciotki, kula pistoletu) – czas `dur`, wysokość łuku `h` px.
func projectile(a: Vector2, b: Vector2, h: float, dur: float, kind := PROJ_BOTTLE, col := Color.WHITE) -> void:
	var f := _start(PROJ, dur)
	f.a = a; f.b = b; f.c = Vector2(h, 0); f.sub = kind; f.col = col

## Bańka tarczy wokół postaci.
func bubble(p: Vector2, r: float, col := HoboTheme.INFO, dur := 0.6) -> void:
	var f := _start(BUBBLE, dur)
	f.a = p; f.size = r; f.col = col

## Linie pędu za postacią (szarża) – podążają za węzłem.
func speed_lines(n: Node2D, dir: Vector2, dur: float, col := Color(1, 1, 1, 0.9)) -> void:
	var f := _start(SPEED, dur)
	f.node = n; f.b = dir.normalized(); f.col = col

## Gwiazdki i ptaszki krążące nad głową (KO, ogłuszenie po zderzeniu).
## `offset` – położenie gwiazdek względem stóp (domyślnie nad głową stojącej postaci).
func ko_stars(n: Node2D, dur := 1.4, offset := Vector2.INF) -> void:
	var f := _start(STARS, dur)
	f.node = n
	f.b = offset

## Celownik lasera drona na polu.
func laser(p: Vector2, dur := 0.4) -> void:
	var f := _start(LASER, dur)
	f.a = p

## Hit-stop: zamrożenie gry na `sec` sekund czasu rzeczywistego (40–80 ms). Pomijany przy przyspieszeniu ×3+ (POMIŃ).
func hitstop(sec := 0.06) -> void:
	if reduced or Engine.time_scale > 2.5 or Engine.time_scale <= 0.06:
		return
	_freeze(sec)

## Statyczne (bez odwołania do węzła) – przywrócenie tempa zadziała nawet, gdy plansza zostanie w międzyczasie usunięta.
static func _freeze(sec: float) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null:
		return
	var prev := Engine.time_scale
	var frozen := 0.05
	Engine.time_scale = frozen
	var tm := tree.create_timer(sec / maxf(1.0, prev), true, false, true)
	tm.timeout.connect(func():
		# przywróć tylko, jeśli nikt w międzyczasie nie zmienił tempa (×2 / POMIŃ)
		if is_equal_approx(Engine.time_scale, frozen):
			Engine.time_scale = prev)

# ——————————————————————————————— pętla
func _process(delta: float) -> void:
	var any := false
	for f in _pool:
		if f.on:
			f.t += delta
			if f.t >= f.dur or (f.node != null and not is_instance_valid(f.node)):
				f.on = false
				f.node = null
			else:
				any = true
	queue_redraw()
	if not any:
		set_process(false)

static func _ease_out(k: float) -> float:
	return 1.0 - pow(1.0 - clampf(k, 0.0, 1.0), 3.0)

static func _back_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.70158 * 1.4
	return 1.0 + (c1 + 1.0) * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)

func _comic_text(p: Vector2, s: String, fs: int, col: Color, al: float, rot := 0.0, sc := 1.0) -> void:
	var font := comic_font()
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_set_transform(p, rot, Vector2(sc, sc))
	var o := Vector2(-w / 2.0, fs * 0.36)
	draw_string_outline(font, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, maxi(6, fs / 5), Color(INK, al))
	draw_string(font, o, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(col, al))
	draw_set_transform(Vector2.ZERO)

func _draw() -> void:
	var t0 := Time.get_ticks_usec()
	_draw_fx()
	FxParticles.prof_draw += Time.get_ticks_usec() - t0

func _draw_fx() -> void:
	var u := unit()
	var SQ := BoardView.SQ
	for f in _pool:
		if not f.on:
			continue
		var k := f.t / f.dur
		match f.kind:
			TEXT:
				var pop := 1.0 + 0.5 * maxf(0.0, 1.0 - k * 6.0)
				var p := f.a + Vector2(0, -60.0 * u * _ease_out(k))
				var al := 1.0 if k < 0.7 else (1.0 - (k - 0.7) / 0.3)
				_comic_text(p, f.txt, int(f.size), f.col, al, 0.0, pop)
			CELL:
				var d := f.c.x
				if f.t < d or board == null:
					continue
				var kk := (f.t - d) / (f.dur - d)
				var al := sin(PI * minf(1.0, kk * 1.4)) * 0.7
				var pl := board.hex_poly(f.a, 0.9 + 0.06 * sin(PI * kk))
				draw_colored_polygon(pl, Color(f.col, al))
				pl.append(pl[0])
				draw_polyline(pl, Color(1, 1, 1, al), 4.0)
			LINE:
				var e := minf(1.0, k * 2.2)
				var al := 1.0 if k < 0.55 else (1.0 - (k - 0.55) / 0.45)
				draw_line(f.a, f.a.lerp(f.b, e), Color(f.col, al), f.size)
				draw_line(f.a, f.a.lerp(f.b, e), Color(1, 1, 1, al * 0.8), f.size * 0.35)
			RING_K:
				draw_set_transform(f.a, 0, Vector2(1, 0.5))
				draw_arc(Vector2.ZERO, 20.0 + 90.0 * f.size * k * u, 0, TAU, 24, Color(f.col, 1.0 - k), 8.0 * (1.0 - k) + 1.0)
				draw_set_transform(Vector2.ZERO)
			REVEAL:
				if board == null:
					continue
				var al := (1.0 - k) * 0.8
				draw_colored_polygon(board.hex_poly(f.a, 0.95), Color(f.col, al * 0.55))
				var pl := board.hex_poly(f.a, 0.95 + 0.2 * k); pl.append(pl[0])
				draw_polyline(pl, Color(f.col, al), 5.0)
			ONO:
				_draw_ono(f, k, u)
			NUM:
				# wyskok: w górę po łuku, lekko w bok; skala z przesadą na starcie
				var up := 70.0 * u * _ease_out(minf(1.0, k * 1.6))
				var fall := 18.0 * u * maxf(0.0, k - 0.6) / 0.4
				var p := f.a + Vector2(f.c.x * 26.0 * u * k, -up + fall)
				var sc := 0.3 + 0.95 * _back_out(minf(1.0, k * 5.0))
				var al := 1.0 if k < 0.75 else (1.0 - (k - 0.75) / 0.25)
				_comic_text(p, f.txt, int(62 * clampf(u, 0.8, 1.3)), f.col, al, -0.08 * f.c.x, sc)
			SMEAR:
				_draw_smear(f, k, SQ)
			THRUST:
				var ext := _ease_out(minf(1.0, k * 2.6))
				var back := maxf(0.0, (k - 0.55) / 0.45)
				var tip := f.a.lerp(f.b, ext)
				var tail := f.a.lerp(f.b, back * 0.85)
				var n := (f.b - f.a).normalized().orthogonal()
				var al := 1.0 - back * 0.8
				var w := 11.0 * u * (1.0 - back * 0.5)
				draw_colored_polygon(PackedVector2Array([tail + n * w, tip, tail - n * w]), Color(f.col, al * 0.75))
				draw_colored_polygon(PackedVector2Array([tail + n * w * 0.4, tip, tail - n * w * 0.4]), Color(1, 1, 1, al))
				for i in 3:
					var off := n * (i - 1) * w * 1.6
					var s0 := tail.lerp(tip, 0.25 + i * 0.12) + off
					draw_line(s0, s0 + (f.b - f.a).normalized() * 26.0 * u, Color(1, 1, 1, al * 0.6), 2.0)
			TRACER:
				var head_k := _ease_out(minf(1.0, k * 2.8))
				var head := f.a.lerp(f.b, head_k)
				var L := 140.0 * u
				var dirv := (f.b - f.a).normalized()
				var tail := head - dirv * minf(L, head.distance_to(f.a))
				var fade := 1.0 if k < 0.4 else (1.0 - (k - 0.4) / 0.6)
				draw_line(f.a, head, Color(f.col, 0.35 * fade), f.size * 0.5)          # zanikający ślad
				if k < 0.45:
					draw_line(tail, head, Color(f.col, 0.95), f.size)
					draw_line(tail.lerp(head, 0.5), head, Color(1, 1, 1, 1), f.size * 0.5)
					draw_circle(head, f.size * 0.9, Color(1, 1, 0.85, 1))
			PROJ:
				_draw_proj(f, k, u)
			BUBBLE:
				var sc := _back_out(minf(1.0, k * 3.5)) if k < 0.3 else 1.0 + 0.1 * (k - 0.3)
				var al := 1.0 if k < 0.55 else (1.0 - (k - 0.55) / 0.45)
				var r := f.size * maxf(0.05, sc)
				draw_set_transform(f.a, 0, Vector2(1, 1))
				draw_circle(Vector2.ZERO, r, Color(f.col, 0.22 * al))
				draw_arc(Vector2.ZERO, r, 0, TAU, 32, Color(1, 1, 1, 0.9 * al), 4.0 * u)
				draw_arc(Vector2.ZERO, r * 0.97, 0, TAU, 32, Color(f.col, 0.9 * al), 2.5 * u)
				draw_arc(Vector2.ZERO, r * 0.72, -2.5, -1.7, 8, Color(1, 1, 1, 0.85 * al), 5.0 * u)
				draw_set_transform(Vector2.ZERO)
			SPEED:
				if f.node == null:
					continue
				var c0 := f.node.position + Vector2(0, -f.node.call("height_px") * 0.45)
				var n := f.b.orthogonal()
				var rng := RandomNumberGenerator.new(); rng.seed = f.seed + int(f.t * 30.0)
				var al := 1.0 if k < 0.8 else (1.0 - (k - 0.8) / 0.2)
				for i in 6:
					var lat := (i - 2.5) * 13.0 * u + rng.randf_range(-4, 4)
					var st := c0 - f.b * (28.0 + rng.randf() * 30.0) * u + n * lat
					var ln := (40.0 + rng.randf() * 60.0) * u
					draw_line(st, st - f.b * ln, Color(f.col, al * (0.5 + 0.5 * rng.randf())), 3.0 * u)
			STARS:
				if f.node == null:
					continue
				var hp: Vector2 = f.node.position + (Vector2(0, -f.node.call("height_px") * 0.8) if f.b == Vector2.INF else f.b)
				var al := 1.0 if k < 0.75 else (1.0 - (k - 0.75) / 0.25)
				for i in 5:
					var a := f.t * 5.5 + i * TAU / 5.0
					var p := hp + Vector2(cos(a) * 34.0 * u, sin(a) * 11.0 * u)
					var front := sin(a) > 0.0
					if i % 2 == 0:
						UnitView.draw_star(self, p, (9.0 if front else 7.0) * u, Color(HoboTheme.GOLD, al))
					else:
						# ptaszek: dwa łuki
						var w := 7.0 * u
						var flap := sin(f.t * 22.0 + i) * 2.5 * u
						draw_polyline(PackedVector2Array([p + Vector2(-w, -flap), p + Vector2(-w * 0.4, -2 * u), p, p + Vector2(w * 0.4, -2 * u), p + Vector2(w, -flap)]), Color(PAPER, al), 3.0 * u)
			FLASH:
				var s := f.size * u * (0.6 + 0.8 * _ease_out(k))
				var al := 1.0 - k
				var pts := PackedVector2Array()
				for i in 8:
					var a := f.c.x + i * TAU / 8.0
					var r := (34.0 if i == 0 else (12.0 if i % 2 == 1 else 18.0)) * s
					pts.append(f.a + Vector2(cos(a), sin(a)) * r)
				draw_colored_polygon(pts, Color(f.col, al))
				draw_circle(f.a, 7.0 * s, Color(1, 1, 1, al))
			LASER:
				var pul := 0.6 + 0.4 * sin(f.t * 40.0)
				var r := 16.0 * u * (1.4 - k * 0.6)
				draw_set_transform(f.a, 0, Vector2(1, SQ))
				draw_arc(Vector2.ZERO, r, 0, TAU, 20, Color(1, 0.2, 0.15, pul), 3.0 * u)
				draw_set_transform(Vector2.ZERO)
				draw_line(f.a + Vector2(-r * 1.3, 0), f.a + Vector2(r * 1.3, 0), Color(1, 0.2, 0.15, pul), 2.0)
				draw_line(f.a + Vector2(0, -r), f.a + Vector2(0, r), Color(1, 0.2, 0.15, pul), 2.0)
				draw_circle(f.a, 4.0 * u, Color(1, 0.3, 0.2, 1))

func _draw_ono(f: Fx, k: float, u: float) -> void:
	var rng := RandomNumberGenerator.new(); rng.seed = f.seed
	# wyskok (0–18%) z przesadą, bezruch, na końcu lekki wzrost i zanik
	var sc := _back_out(minf(1.0, k / 0.18)) if k < 0.18 else 1.0 + 0.08 * maxf(0.0, k - 0.75) / 0.25
	var al := 1.0 if k < 0.75 else (1.0 - (k - 0.75) / 0.25)
	var rot := rng.randf_range(-0.22, 0.22)
	var r := 46.0 * u * f.size * sc
	if r <= 1.0:
		return
	var pts := PackedVector2Array()
	var n := 14
	for i in n:
		var a := i * TAU / n + rng.randf_range(-0.1, 0.1)
		var rr := r * (1.0 if i % 2 == 0 else rng.randf_range(0.55, 0.7))
		pts.append(f.a + Vector2(cos(a + rot) * rr * 1.25, sin(a + rot) * rr))
	var outline := pts.duplicate(); outline.append(pts[0])
	draw_colored_polygon(pts, Color(f.col, al))
	draw_polyline(outline, Color(INK, al), 4.0 * u)
	_comic_text(f.a, f.txt, int(34.0 * u * f.size), Color("e8322a") if f.col.v > 0.6 else PAPER, al, rot, sc)

func _draw_smear(f: Fx, k: float, sq: float) -> void:
	var a0 := f.c.x
	var a1 := f.c.y
	var head_k := _ease_out(minf(1.0, k * 2.4))
	var tail_k := clampf((k - 0.25) / 0.75, 0.0, 1.0)
	var ah := lerpf(a0, a1, head_k)
	var at := lerpf(a0, a1, tail_k * tail_k)
	if absf(ah - at) < 0.01:
		return
	var seg := 12
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	var r0 := f.b.x
	var r1 := f.b.y
	for i in seg + 1:
		var t := float(i) / seg
		var a := lerpf(at, ah, t)
		var w := lerpf(0.15, 1.0, t)        # grubieje ku głowie
		var rm := (r0 + r1) * 0.5
		var hw := (r1 - r0) * 0.5 * w
		pts.append(f.a + Vector2(cos(a), sin(a) * sq) * (rm + hw))
		cols.append(Color(f.col.lerp(Color.WHITE, t * 0.7), t * 0.95))
	for i in range(seg, -1, -1):
		var t := float(i) / seg
		var a := lerpf(at, ah, t)
		var w := lerpf(0.15, 1.0, t)
		var rm := (r0 + r1) * 0.5
		var hw := (r1 - r0) * 0.5 * w
		pts.append(f.a + Vector2(cos(a), sin(a) * sq) * (rm - hw))
		cols.append(Color(f.col, t * 0.6))
	draw_polygon(pts, cols)
	# kontur krawędzi czołowej (czytelność na jasnym bruku – styl komiksowy)
	var edge := PackedVector2Array()
	for i in range(seg / 2, seg + 1):
		edge.append(pts[i])
	draw_polyline(edge, Color(INK, 0.55 * (1.0 - tail_k)), 3.0)

func _draw_proj(f: Fx, k: float, u: float) -> void:
	var e := k
	var h := f.c.x
	var p := f.a.lerp(f.b, e) + Vector2(0, -sin(PI * e) * h)
	match f.sub:
		PROJ_BOTTLE:
			# cień na ziemi
			var g := f.a.lerp(f.b, e) + Vector2(0, 30.0 * u)
			draw_set_transform(g, 0, Vector2(1, 0.4))
			draw_circle(Vector2.ZERO, 9.0 * u, Color(0, 0, 0, 0.25))
			draw_set_transform(p, e * TAU * 1.5, Vector2(u, u))
			draw_rect(Rect2(-6, -8, 12, 16), Color("3f7a3a"))
			draw_rect(Rect2(-3, -15, 6, 8), Color("2f5e2b"))
			draw_rect(Rect2(-6, -8, 12, 16), INK, false, 2.0)
			draw_rect(Rect2(-4, -3, 8, 8), Color("b8ff6a"))
			draw_set_transform(Vector2.ZERO)
		PROJ_ORB:
			for i in 5:
				var kk := maxf(0.0, e - i * 0.05)
				var q := f.a.lerp(f.b, kk) + Vector2(0, -sin(PI * kk) * h)
				draw_circle(q, (11.0 - i * 1.8) * u, Color(f.col, 0.55 - i * 0.1))
			draw_circle(p, 9.0 * u, Color(1, 1, 1, 0.95))
			draw_arc(p, 13.0 * u, 0, TAU, 16, Color(f.col, 0.9), 3.0 * u)
		_:
			draw_circle(p, 4.0 * u, Color(1, 1, 0.8, 1))
