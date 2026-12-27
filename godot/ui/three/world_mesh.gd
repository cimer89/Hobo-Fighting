class_name WorldMesh
extends RefCounted
## Prosty budowniczy siatek low-poly dla rynku (toon 3D): bryły z płaskimi normalnymi i kolorem wierzchołków,
## wszystko do JEDNEJ siatki (= 1 materiał, 1 draw call). Obrys „odwróconą skorupą” jest geometrią w tej samej siatce:
## powiększona kopia bryły z odwróconą kolejnością wierzchołków i kolorem atramentu (COLOR.a = 0 → shader rysuje
## czysty atrament, bez światła). Kanał UV2: x = wypalone ciepłe światło latarni (0..1), y = emisja (okna, neon, płomień).
## Kanał UV: współrzędne świata xz/4 (bruk na ziemi) – reszta brył ich nie używa.

const INK := Color(0.10, 0.07, 0.06, 0.0)

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
var uv2s := PackedVector2Array()
var uvs := PackedVector2Array()
## wypalanie światła latarni: [Vector3 pozycja, promień, siła]
var lights: Array = []
var emit := 0.0                   # bieżąca emisja dla dodawanych brył
var outline := 0.035              # grubość obrysu (jednostki świata); 0 = bez obrysu
var bake := true                  # czy liczyć ciepłe światło dla dodawanych wierzchołków
var _ctr := Vector3.ZERO          # środek bieżącej bryły (orientacja ścian)
var _orient := 0                  # 0 = jak podano, 1 = ściany na zewnątrz, -1 = do środka (obrys)

func _begin(c: Vector3, o: int) -> void:
	_ctr = c; _orient = o

func _end() -> void:
	_orient = 0

func tri_count() -> int:
	return verts.size() / 3

func _warm(p: Vector3) -> float:
	if not bake:
		return 0.0
	var w := 0.0
	for l in lights:
		var d: float = p.distance_to(l[0])
		var r: float = l[1]
		if d < r:
			var k := 1.0 - d / r
			w += k * k * float(l[2])
	return minf(w, 1.3)

func _push(p: Vector3, n: Vector3, c: Color) -> void:
	verts.append(p); norms.append(n); cols.append(c)
	uv2s.append(Vector2(_warm(p + n * 0.05) if c.a > 0.0 else 0.0, emit if c.a > 0.0 else 0.0))
	uvs.append(Vector2(p.x, p.z) * 0.7)

## trójkąt (kolejność zgodna z ruchem wskazówek zegara patrząc od frontu – konwencja Godot)
func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var n := (b - a).cross(c - a).normalized() * -1.0
	if _orient != 0:
		# bryły wypukłe: front zawsze na zewnątrz (skorupa obrysu: do środka) – bez ręcznego pilnowania kolejności
		var out := ((a + b + c) / 3.0 - _ctr).dot(n) >= 0.0
		if out != (_orient > 0):
			var t := b; b = c; c = t
			n = -n
	_push(a, n, col); _push(b, n, col); _push(c, n, col)

## czworokąt a-b-c-d (wypukły, w jednej płaszczyźnie), front tam, gdzie kolejność a→b→c jest zgodna z zegarem
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col); tri(a, c, d, col)

## wielokąt wypukły (wachlarz)
func poly(pts: Array, col: Color) -> void:
	for i in range(1, pts.size() - 1):
		tri(pts[0], pts[i], pts[i + 1], col)

# ——————————————————————————————————————— bryły (z obrysem)
## Ściany bryły podanej przez 8 narożników (dół: 0..3, góra: 4..7, przeciwnie do zegara patrząc z góry).
func _hexa(p: Array, col: Color, top_col := Color(0, 0, 0, -1), skip_bottom := true) -> void:
	var tc := col if top_col.a < 0 else top_col
	# boki
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i], p[j], p[j + 4], p[i + 4], _side_tint(col, p[i], p[j]))
	quad(p[7], p[6], p[5], p[4], tc)
	if not skip_bottom:
		quad(p[0], p[1], p[2], p[3], col.darkened(0.3))

## Lekkie zróżnicowanie ścian (toon: ramp robi resztę) – nic, zostawione dla czytelności.
func _side_tint(c: Color, _a: Vector3, _b: Vector3) -> Color:
	return c

func _box_pts(c: Vector3, s: Vector3, rot: float, grow := 0.0) -> Array:
	var h := s * 0.5 + Vector3.ONE * grow
	var b := Basis(Vector3.UP, rot)
	var o := []
	for y in [-h.y, h.y]:
		for xz in [Vector2(-h.x, -h.z), Vector2(h.x, -h.z), Vector2(h.x, h.z), Vector2(-h.x, h.z)]:
			o.append(c + b * Vector3(xz.x, y, xz.y))
	# kolejność: przeciwnie do zegara z góry (x w prawo, z do kamery): (-,-) (+,-) (+,+) (-,+) – to jest ZGODNIE
	# z zegarem patrząc z góry na osi z w dół ekranu, więc odwracamy, by boki miały front na zewnątrz
	return [o[0], o[3], o[2], o[1], o[4], o[7], o[6], o[5]]

## Prostopadłościan o środku c (środek bryły), rozmiarze s, obrocie wokół Y.
func box(c: Vector3, s: Vector3, col: Color, rot := 0.0, top_col := Color(0, 0, 0, -1), ol := -1.0) -> void:
	_begin(c, 1)
	_hexa(_box_pts(c, s, rot), col, top_col, c.y - s.y * 0.5 < 0.01)
	var g := outline if ol < 0.0 else ol
	if g > 0.0:
		_begin(c, -1)
		_hull(_box_pts(c, s, rot, g))
	_end()

## Skorupa obrysu: te same ściany odwrócone (widoczne tylko od środka → za bryłą = kontur).
func _hull(p: Array) -> void:
	var e := emit
	emit = 0.0
	for i in 4:
		var j := (i + 1) % 4
		quad(p[i + 4], p[j + 4], p[j], p[i], INK)
	quad(p[4], p[5], p[6], p[7], INK)
	quad(p[3], p[2], p[1], p[0], INK)
	emit = e

## Graniastosłup trójkątny (dach dwuspadowy): podstawa w (c, szer. w wzdłuż X, głęb. d), wysokość h, kalenica wzdłuż X.
func gable(c: Vector3, w: float, d: float, h: float, col: Color, rot := 0.0, end_col := Color(0, 0, 0, -1), ol := -1.0, over := 0.0) -> void:
	var b := Basis(Vector3.UP, rot)
	var ec := col if end_col.a < 0 else end_col
	for pass_i in 2:
		_begin(c + Vector3(0, h / 3.0, 0), 1 if pass_i == 0 else -1)
		var g := 0.0
		if pass_i == 1:
			g = outline if ol < 0.0 else ol
			if g <= 0.0:
				break
		var hw := w * 0.5 + g + over
		var hd := d * 0.5 + g + over
		var a0 := c + b * Vector3(-hw, -g, -hd); var a1 := c + b * Vector3(hw, -g, -hd)
		var a2 := c + b * Vector3(hw, -g, hd); var a3 := c + b * Vector3(-hw, -g, hd)
		var t0 := c + b * Vector3(-hw, h + g, 0); var t1 := c + b * Vector3(hw, h + g, 0)
		if pass_i == 0:
			quad(a3, a2, t1, t0, col)            # połać przednia (do kamery)
			quad(a1, a0, t0, t1, col.darkened(0.08))   # tylna
			tri(a0, a3, t0, ec)                  # szczyty
			tri(a2, a1, t1, ec)
		else:
			var e := emit; emit = 0.0
			quad(t0, t1, a2, a3, INK); quad(t1, t0, a0, a1, INK); tri(t0, a3, a0, INK); tri(t1, a1, a2, INK)
			emit = e
	_end()

## Dach czterospadowy / piramida (wieża): podstawa kwadrat s×s w c, wysokość h.
func pyramid(c: Vector3, sx: float, sz: float, h: float, col: Color, rot := 0.0, ol := -1.0, sides := 4) -> void:
	var b := Basis(Vector3.UP, rot)
	for pass_i in 2:
		_begin(c + Vector3(0, h * 0.25, 0), 1 if pass_i == 0 else -1)
		var g := 0.0
		if pass_i == 1:
			g = outline if ol < 0.0 else ol
			if g <= 0.0:
				break
		var top := c + Vector3(0, h + g * 2.0, 0)
		var pts := []
		for i in sides:
			var a := TAU * (float(i) + 0.5) / sides
			pts.append(c + b * Vector3(cos(a) * (sx * 0.5 / cos(PI / sides) + g), -g, sin(a) * (sz * 0.5 / cos(PI / sides) + g)))
		for i in sides:
			var p0: Vector3 = pts[i]; var p1: Vector3 = pts[(i + 1) % sides]
			if pass_i == 0:
				tri(p1, p0, top, col if i % 2 == 0 else col.darkened(0.06))
			else:
				var e := emit; emit = 0.0
				tri(p0, p1, top, INK)
				emit = e
	_end()

## Walec/graniastosłup n-kątny (kolumna, latarnia, beczka, misa fontanny): środek podstawy c, promień r, wysokość h.
func cyl(c: Vector3, r: float, h: float, col: Color, n := 8, top_col := Color(0, 0, 0, -1), ol := -1.0, r_top := -1.0, cap := true) -> void:
	var rt := r if r_top < 0.0 else r_top
	var tc := col if top_col.a < 0 else top_col
	for pass_i in 2:
		_begin(c + Vector3(0, h * 0.5, 0), 1 if pass_i == 0 else -1)
		var g := 0.0
		if pass_i == 1:
			g = outline if ol < 0.0 else ol
			if g <= 0.0:
				break
		var bot := []; var top := []
		for i in n:
			var a := TAU * float(i) / n
			bot.append(c + Vector3(cos(a) * (r + g), -g, sin(a) * (r + g)))
			top.append(c + Vector3(cos(a) * (rt + g), h + g, sin(a) * (rt + g)))
		for i in n:
			var j := (i + 1) % n
			if pass_i == 0:
				quad(bot[j], bot[i], top[i], top[j], col)
			else:
				var e := emit; emit = 0.0
				quad(top[j], top[i], bot[i], bot[j], INK)
				emit = e
		if cap:
			var tp := top.duplicate()
			if pass_i == 0:
				tp.reverse()
				poly(tp, tc)
			else:
				var e2 := emit; emit = 0.0
				poly(tp, INK)
				emit = e2
	_end()

## Płaski prostokąt w płaszczyźnie pionowej skierowany frontem w stronę n (okno, szyld). Bez obrysu.
func panel(c: Vector3, w: float, h: float, n: Vector3, col: Color) -> void:
	var r := Vector3.UP.cross(n).normalized() * -1.0
	var u := Vector3.UP
	var hw := r * w * 0.5; var hh := u * h * 0.5
	_begin(c - n, 1)
	quad(c - hw + hh, c + hw + hh, c + hw - hh, c - hw - hh, col)
	_end()

## Płaski prostokąt poziomy (ziemia, kałuża) – front do góry.
func flat(c: Vector3, sx: float, sz: float, col: Color, rot := 0.0) -> void:
	var b := Basis(Vector3.UP, rot)
	var p0 := c + b * Vector3(-sx * 0.5, 0, -sz * 0.5)
	var p1 := c + b * Vector3(sx * 0.5, 0, -sz * 0.5)
	var p2 := c + b * Vector3(sx * 0.5, 0, sz * 0.5)
	var p3 := c + b * Vector3(-sx * 0.5, 0, sz * 0.5)
	_begin(c - Vector3.UP, 1)
	quad(p0, p1, p2, p3, col)
	_end()

## Gotowa siatka (jedna powierzchnia).
func commit(mesh: ArrayMesh = null) -> ArrayMesh:
	var m := mesh if mesh else ArrayMesh.new()
	if verts.is_empty():
		return m
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func clear() -> void:
	verts.clear(); norms.clear(); cols.clear(); uv2s.clear(); uvs.clear()
