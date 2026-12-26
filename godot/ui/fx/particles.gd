class_name FxParticles
extends Node2D
## Lekki silnik cząsteczek (port src/js/fx/particles.js) rysowany w DWÓCH węzłach: zwykłym i addytywnym („lighter”).
## Bez tworzenia węzłów w trakcie gry: stała pula cząsteczek (BUDGET), presety z res://assets/fx/particles.json
## (te same dane co biblioteka Game_Assets/06_Efekty_czasteczkowe) + kilka własnych (rozprysk, magia, wełna...).
## Cząsteczki poza ekranem nie są rysowane. Pełna pula = nowe cząsteczki są pomijane (licznik `dropped`).

const BUDGET := 300                 # maks. cząsteczek naraz (Redmi 9C)
const PRESETS_PATH := "res://assets/fx/particles.json"
const SOFT_PATH := "res://assets/fx/soft.png"
const DOT_PATH := "res://assets/fx/dot.png"

enum { SPARK, GLOW, RING, CIRCLE, SHARD, SMOKE, BUBBLE, STAR }
const SHAPES := {"spark": SPARK, "glow": GLOW, "ring": RING, "circle": CIRCLE, "shard": SHARD, "smoke": SMOKE, "bubble": BUBBLE, "star": STAR}

## Dodatkowe presety (w formacie biblioteki JS)
const EXTRA := {
	"splash": [
		{"shape": "circle", "n": 14, "speed": [140, 360], "angle": [190, 350], "life": [0.35, 0.7], "size": [8, 2], "grav": 900, "col": ["#d8ff9a", "#8fe03a", "#3f7a12"]},
		{"shape": "shard", "n": 8, "speed": [160, 320], "angle": [200, 340], "life": [0.3, 0.55], "size": [7, 2], "grav": 1000, "spin": [-14, 14], "col": ["#e8fff4", "#9ad7c6"], "blend": "lighter"},
		{"shape": "ring", "n": 1, "speed": [0, 0], "life": [0.4, 0.4], "size": [10, 80], "width": 6, "col": ["#eaffc8", "#8fe03a"], "alpha": [0.9, 0], "flat": 0.45}],
	"magic": [
		{"shape": "star", "n": 10, "speed": [80, 260], "life": [0.4, 0.8], "size": [9, 2], "grav": -120, "spin": [-8, 8], "col": ["#ffffff", "#e3b6ff", "#b36cff"], "blend": "lighter"},
		{"shape": "glow", "n": 1, "speed": [0, 0], "life": [0.3, 0.3], "size": [20, 90], "col": ["#f3e4ff", "#9d4dff"], "alpha": [0.9, 0], "blend": "lighter"},
		{"shape": "ring", "n": 1, "speed": [0, 0], "life": [0.35, 0.35], "size": [10, 70], "width": 5, "col": ["#ffffff", "#b36cff"], "alpha": [0.9, 0], "blend": "lighter"}],
	"trail_magic": [
		{"shape": "star", "n": 2, "speed": [10, 60], "life": [0.25, 0.45], "size": [6, 1], "spin": [-8, 8], "col": ["#ffffff", "#c98cff"], "blend": "lighter"}],
	"chips": [
		{"shape": "shard", "n": 7, "speed": [160, 340], "angle": [200, 340], "life": [0.35, 0.6], "size": [6, 2], "grav": 1000, "spin": [-14, 14], "col": ["#8b7a60", "#4a3a26"]}],
	"step": [
		{"shape": "smoke", "n": 3, "speed": [20, 70], "angle": [180, 360], "life": [0.35, 0.6], "size": [8, 22], "grav": -20, "drag": 2, "col": ["#d8c7a0", "#a8936a"], "alpha": [0.45, 0], "flat": 0.5}],
	"poof": [
		{"shape": "smoke", "n": 10, "speed": [60, 200], "life": [0.4, 0.8], "size": [16, 46], "grav": -60, "drag": 3, "col": ["#d9ffe8", "#5fd39c", "#1c7a5a"], "alpha": [0.75, 0]},
		{"shape": "spark", "n": 10, "speed": [120, 300], "life": [0.25, 0.5], "size": [3, 1], "len": 0.04, "col": ["#ffffff", "#8fe0b0"], "blend": "lighter"}],
}

class P:
	var x := 0.0
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var g := 0.0
	var dr := 0.0
	var t := 0.0
	var life := 1.0
	var s0 := 1.0
	var s1 := 0.0
	var a0 := 1.0
	var a1 := 0.0
	var shape := 0
	var ln := 0.04
	var w := 3.0
	var rot := 0.0
	var spin := 0.0
	var fl := 1.0
	var cols: PackedColorArray
	var add := false

static var _lib := {}
## profil (µs, narastająco): symulacja i budowanie poleceń rysowania – do pomiarów (bench_fx.gd)
static var prof_sim := 0
static var prof_draw := 0
static var _soft: Texture2D
static var _dot: Texture2D

var k := 1.0                        # skala efektów (px na jednostkę biblioteki) – ustawia FxLayer z rozmiaru heksa
var dropped := 0                    # licznik pominiętych (pełna pula)
var _live: Array[P] = []
var _free: Array[P] = []
var _pending: Array = []            # [czas, emiter(Dictionary), pozycja, opcje] – emitery z opóźnieniem (stagger, trail)
var _clock := 0.0
var _norm: _Layer
var _add: _Layer
var _view := Rect2()
var _star := PackedVector2Array()
var _shard := PackedVector2Array()
var _ring := PackedVector2Array()
var _no_uv3 := PackedVector2Array()

func _init() -> void:
	for i in BUDGET:
		_free.append(P.new())
	for j in 10:
		var r := 1.0 if j % 2 == 0 else 0.42
		var a := j * PI / 5.0
		_star.append(Vector2(cos(a), sin(a)) * r)
	_shard = PackedVector2Array([Vector2(0, -1), Vector2(0.6, 0.5), Vector2(-0.6, 0.5)])
	for j in 17:
		_ring.append(Vector2(cos(j * TAU / 16.0), sin(j * TAU / 16.0)))
	_norm = _Layer.new(self, false); add_child(_norm)
	_add = _Layer.new(self, true); add_child(_add)
	var m := CanvasItemMaterial.new()
	m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_add.material = m
	set_process(false)

static func lib() -> Dictionary:
	if _lib.is_empty():
		var raw := {}
		if FileAccess.file_exists(PRESETS_PATH):
			var d = JSON.parse_string(FileAccess.get_file_as_string(PRESETS_PATH))
			if typeof(d) == TYPE_DICTIONARY:
				raw = d
		for kk in EXTRA:
			raw[kk] = EXTRA[kk]
		for name in raw:
			var arr := []
			for em in raw[name]:
				arr.append(_prep(em))
			_lib[name] = arr
	return _lib

static func _prep(em: Dictionary) -> Dictionary:
	var e := em.duplicate(true)
	var cols := PackedColorArray()
	for c in em.get("col", ["#ffffff"]):
		cols.append(Color(str(c)))
	e["_cols"] = cols
	e["_shape"] = SHAPES.get(str(em.get("shape", "circle")), CIRCLE)
	e["_add"] = str(em.get("blend", "")) == "lighter"
	return e

static func textures() -> void:
	if _soft:
		return
	_soft = _load_or_make(SOFT_PATH, true)
	_dot = _load_or_make(DOT_PATH, false)

## Małe tekstury generowane proceduralnie (zapisane w assets/fx przez ui/fx/gen_textures.gd; tu awaryjnie w pamięci).
static func _load_or_make(path: String, soft: bool) -> Texture2D:
	if ResourceLoader.exists(path):
		var t = load(path)
		if t is Texture2D:
			return t
	return ImageTexture.create_from_image(make_image(soft))

static func make_image(soft: bool) -> Image:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x + 0.5 - n / 2.0, y + 0.5 - n / 2.0).length() / (n / 2.0)
			var a := 0.0
			if soft:
				a = clampf(1.0 - d, 0.0, 1.0)
				a = a * a * (3.0 - 2.0 * a)
			else:
				a = clampf((1.0 - d) * n / 2.0, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return img

func count() -> int:
	return _live.size()

func busy() -> bool:
	return not _live.is_empty() or not _pending.is_empty()

func clear() -> void:
	for p in _live:
		_free.append(p)
	_live.clear()
	_pending.clear()
	_norm.queue_redraw(); _add.queue_redraw()
	set_process(false)

## Odpala efekt z biblioteki w punkcie (układ planszy). opts: dir (rad), power, scale, cols (Array kolorów), jit.
func play(name: String, pos: Vector2, opts := {}) -> void:
	var fx: Array = lib().get(name, [])
	for em in fx:
		var st := float(em.get("stagger", 0.0))
		if st > 0.0:
			for i in int(em.n):
				_pending.append([_clock + i * st, em, pos, opts, 1])
		else:
			_emit(em, pos, opts, int(em.n))
	set_process(true)

## Ślad efektu wzdłuż odcinka a→b przez `dur` sekund (szarża, strzał).
func trail(name: String, a: Vector2, b: Vector2, dur: float, opts := {}) -> void:
	var n := maxi(2, roundi(dur / 0.06))
	for i in n + 1:
		var kk := float(i) / n
		_pending.append([_clock + dur * kk, name, a.lerp(b, kk), opts, 0])
	set_process(true)

func _emit(em: Dictionary, pos: Vector2, o: Dictionary, n: int) -> void:
	var cols: PackedColorArray = em._cols
	if o.has("cols"):
		cols = PackedColorArray()
		for c in o.cols:
			cols.append(c if c is Color else Color(str(c)))
	var sc: float = o.get("scale", 1.0) * k
	var pw: float = o.get("power", 1.0) * k
	var jit: float = o.get("jit", 4.0)
	var spd: Array = em.get("speed", [0, 0])
	var lf: Array = em.get("life", [0.5, 0.5])
	var sz: Array = em.get("size", [4, 0])
	var al: Array = em.get("alpha", [1.0, 0.0])
	var fl := float(em.get("flat", 1.0))
	for i in n:
		if _free.is_empty():
			dropped += n - i
			return
		var p: P = _free.pop_back()
		var a := 0.0
		if o.has("dir"):
			var s := deg_to_rad(float(em.get("spread", 30.0)))
			a = float(o.dir) + randf_range(-s, s)
		elif em.has("angle"):
			a = deg_to_rad(randf_range(float(em.angle[0]), float(em.angle[1])))
		else:
			a = randf() * TAU
		var v := randf_range(float(spd[0]), float(spd[1])) * pw
		p.x = pos.x + randf_range(-jit, jit); p.y = pos.y
		p.vx = cos(a) * v; p.vy = sin(a) * v * fl
		p.g = float(em.get("grav", 0.0)) * k
		p.dr = float(em.get("drag", 0.0))
		p.t = 0.0
		p.life = maxf(0.05, randf_range(float(lf[0]), float(lf[1])))
		p.s0 = float(sz[0]) * sc; p.s1 = float(sz[1]) * sc
		p.a0 = float(al[0]); p.a1 = float(al[1])
		p.shape = em._shape
		p.ln = float(em.get("len", 0.04))
		p.w = float(em.get("width", 4.0)) * sc * 0.7
		p.rot = randf() * TAU
		var spn: Array = em.get("spin", [0, 0])
		p.spin = randf_range(float(spn[0]), float(spn[1]))
		p.fl = fl
		p.cols = cols
		p.add = em._add
		_live.append(p)

func _process(delta: float) -> void:
	var t0 := Time.get_ticks_usec()
	_clock += delta
	if not _pending.is_empty():
		var keep := []
		var fire := []
		for q in _pending:
			if q[0] <= _clock:
				fire.append(q)
			else:
				keep.append(q)
		_pending = keep
		for q in fire:
			if q[4] == 1:
				_emit(q[1], q[2], q[3], 1)
			else:
				play(str(q[1]), q[2], q[3])
	var i := _live.size() - 1
	while i >= 0:
		var p: P = _live[i]
		p.t += delta
		if p.t >= p.life:
			_live[i] = _live[_live.size() - 1]
			_live.pop_back()
			_free.append(p)
		else:
			var d := exp(-p.dr * delta)
			p.vx *= d; p.vy *= d
			p.vy += p.g * delta
			p.x += p.vx * delta; p.y += p.vy * delta
			p.rot += p.spin * delta
		i -= 1
	# widoczny prostokąt w układzie planszy (rysujemy tylko to, co na ekranie)
	var inv := get_global_transform_with_canvas().affine_inverse()
	_view = inv * get_viewport_rect()
	_view = _view.grow(40.0)
	_norm.queue_redraw(); _add.queue_redraw()
	if _live.is_empty() and _pending.is_empty():
		set_process(false)
	prof_sim += Time.get_ticks_usec() - t0

static func _grad(cols: PackedColorArray, t: float) -> Color:
	if cols.size() == 1:
		return cols[0]
	var s := clampf(t, 0.0, 1.0) * (cols.size() - 1)
	var j := mini(cols.size() - 2, int(s))
	return cols[j].lerp(cols[j + 1], s - j)

func _draw_layer(ci: CanvasItem, additive: bool) -> void:
	var t0 := Time.get_ticks_usec()
	_draw_parts(ci, additive)
	prof_draw += Time.get_ticks_usec() - t0

func _draw_parts(ci: CanvasItem, additive: bool) -> void:
	textures()
	# rysowanie pogrupowane wg kształtu: kolejne polecenia tego samego typu łączą się we wsady (mniej wywołań rysowania)
	for shp in [SMOKE, GLOW, CIRCLE, SPARK, SHARD, STAR, RING, BUBBLE]:
		_draw_shape(ci, additive, shp)

func _draw_shape(ci: CanvasItem, additive: bool, shp: int) -> void:
	for p in _live:
		if p.add != additive or p.shape != shp:
			continue
		if not _view.has_point(Vector2(p.x, p.y)):
			continue
		var t := p.t / p.life
		var s := p.s0 + (p.s1 - p.s0) * t
		var a := clampf(p.a0 + (p.a1 - p.a0) * t, 0.0, 1.0)
		if s <= 0.0 or a <= 0.0:
			continue
		var c := _grad(p.cols, t)
		c.a = a
		var pos := Vector2(p.x, p.y)
		match p.shape:
			SPARK:
				ci.draw_line(pos, pos - Vector2(p.vx, p.vy) * p.ln, c, maxf(1.0, s))
			RING:
				var pts := PackedVector2Array()
				pts.resize(_ring.size())
				for j in _ring.size():
					pts[j] = pos + Vector2(_ring[j].x * s, _ring[j].y * s * p.fl)
				ci.draw_polyline(pts, c, maxf(1.0, p.w * (1.0 - t * 0.6)))
			GLOW:
				ci.draw_texture_rect(_soft, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, c)
			SMOKE:
				ci.draw_texture_rect(_soft, Rect2(pos - Vector2(s, s * p.fl), Vector2(s, s * p.fl) * 2.0), false, c)
			BUBBLE:
				ci.draw_arc(pos, s, 0.0, TAU, 12, c, maxf(1.0, s * 0.25))
			SHARD, STAR:
				# punkty przeliczane ręcznie (bez draw_set_transform – nie rozbija wsadów rysowania)
				var src := _shard if p.shape == SHARD else _star
				var cs := cos(p.rot) * s
				var sn := sin(p.rot) * s
				var pts := PackedVector2Array()
				pts.resize(src.size())
				for j in src.size():
					var q := src[j]
					pts[j] = pos + Vector2(q.x * cs - q.y * sn, q.x * sn + q.y * cs)
				# draw_primitive (≤4 punkty) łączy się we wsady, draw_colored_polygon – nie
				var cc := PackedColorArray([c, c, c])
				if p.shape == SHARD:
					ci.draw_primitive(pts, cc, _no_uv3)
				else:
					for j in 5:
						ci.draw_primitive(PackedVector2Array([pts[j * 2], pts[(j * 2 + 1) % 10], pts[(j * 2 + 9) % 10]]), cc, _no_uv3)
					for j in 3:
						ci.draw_primitive(PackedVector2Array([pts[1], pts[3 + j * 2], pts[5 + j * 2]]), cc, _no_uv3)
			_:
				ci.draw_texture_rect(_dot, Rect2(pos - Vector2(s, s), Vector2(s, s) * 2.0), false, c)

class _Layer extends Node2D:
	var owner_p: FxParticles
	var additive := false
	func _init(o: FxParticles, add: bool) -> void:
		owner_p = o; additive = add
	func _draw() -> void:
		owner_p._draw_layer(self, additive)
