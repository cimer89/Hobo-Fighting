class_name WorldRynek
extends RefCounted
## Rynek starego polskiego miasta nocą (styl 3: toon / cel-shading) – geometria proceduralna, 1 materiał.
## Wynik: słownik siatek {"world": ArrayMesh (kamienice, ratusz, pub, rekwizyty, niebo), "ground": ArrayMesh (bruk),
## "glows": [[Vector3, rozmiar, Color], ...] (fałszywe światło latarni – billboardy), "anchors": {nazwa: Vector3}
## (punkty zaczepienia gagów: okno babci, ławka, kosz z kotem, szyld pubu, wjazd strażnika…)}.
## Jednostka = promień heksa planszy. Środek planszy w (0, 0, 0), kamera od południa (+z), północ = −z.
## Wszystko deterministyczne (stałe ziarno) – można wypiec do assets/world3d/rynek.res (world_bake.gd).

const SQ_X := 7.8           # pół-szerokość rynku (pierzeje wschód/zachód)
const SQ_N := -12.4          # pierzeja północna
const SQ_S := 11.5           # pierzeja południowa (pod panelem akcji – tylko narożniki)
const FLOOR := 1.2          # wysokość kondygnacji
const GROUND_F := 1.45       # parter (z podcieniami)

const FACADES := ["e9d6aa", "e7a985", "a9c99e", "f0d48a", "e6aaa6", "a9c1d9", "dcb070", "d7c3e6", "f2e2c4", "b8d3c0"]
const ROOFS := ["b4533a", "9a4232", "c06a45", "8a3c30", "6a6f80"]
const TRIM := Color("f3ead8")
const STONE := Color("b9ae9b")
const STONE_D := Color("8f8577")
const WOOD := Color("7a5236")
const WOOD_D := Color("5a3a25")
const IRON := Color("2e2c33")
const LIT := Color("ffd27e")
const DARKWIN := Color("3a4258")

var b := WorldMesh.new()       # bryły z obrysem
var g := WorldMesh.new()       # ziemia (bruk)
var glows: Array = []
var anchors := {}
var lamps: Array = []          # pozycje głów latarni (wypalanie światła)
var rng := RandomNumberGenerator.new()

func build() -> Dictionary:
	rng.seed = 7041
	_plan_lamps()
	b.lights = []
	for p in lamps:
		b.lights.append([p, 6.5, 0.9])
	b.lights.append([Vector3(2.15, 1.2, SQ_N + 1.6), 5.5, 1.0])     # drzwi i okna pubu
	b.lights.append([Vector3(-4.8, 1.5, -9.8), 5.0, 0.55])    # stragany (lampki)
	g.lights = b.lights
	_sky()
	_skyline()
	_ground()
	_north()
	_west()
	_east()
	_south()
	_props()
	var world := b.commit()
	var ground := g.commit()
	return {"world": world, "ground": ground, "glows": glows, "anchors": anchors,
		"tris": b.tri_count() + g.tri_count()}

# ——————————————————————————————————————— niebo i dalekie dachy
func _sky() -> void:
	# pionowy gradient za miastem (UV2.y = 2 → bez światła i mgły)
	b.emit = 2.0
	b.bake = false
	var z := -70.0
	var cols := [Color("0f1430"), Color("1d2350"), Color("3b3a72"), Color("7a5a86"), Color("c98a7a")]
	var ys := [60.0, 34.0, 18.0, 8.0, -4.0]
	for i in cols.size() - 1:
		var y0: float = ys[i]; var y1: float = ys[i + 1]
		var c0: Color = cols[i]; var c1: Color = cols[i + 1]
		var a := Vector3(-90, y0, z); var bb := Vector3(90, y0, z)
		var c := Vector3(90, y1, z); var d := Vector3(-90, y1, z)
		# czworokąt z gradientem: dwa trójkąty z różnymi kolorami wierzchołków
		_grad_quad(a, bb, c, d, c0, c1)
	# gwiazdy (małe romby)
	for i in 70:
		var p := Vector3(rng.randf_range(-80, 80), rng.randf_range(16, 58), z + 0.5)
		var s := rng.randf_range(0.12, 0.3)
		var col := Color(1, 0.95, 0.85).lerp(Color("aab8ff"), rng.randf())
		b.panel(p, s, s, Vector3(0, 0, 1), col)
	# księżyc
	b.cyl(Vector3(26, 38, z + 1.0), 3.2, 0.1, Color("fff1c8"), 16, Color(0, 0, 0, -1), 0.0)
	_disc(Vector3(26, 38, z + 1.2), 3.0, Color("fff4d6"))
	_disc(Vector3(27.1, 38.6, z + 1.3), 0.6, Color("eadfba"))
	_disc(Vector3(24.8, 37.2, z + 1.3), 0.45, Color("eadfba"))
	b.emit = 0.0
	b.bake = true

func _disc(c: Vector3, r: float, col: Color, n := 14) -> void:
	var pts := []
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector3(cos(a) * r, sin(a) * r, 0))
	b._begin(c - Vector3(0, 0, 1), 1)
	b.poly(pts, col)
	b._end()

func _grad_quad(a: Vector3, bb: Vector3, c: Vector3, d: Vector3, c0: Color, c1: Color) -> void:
	var n := Vector3(0, 0, 1)
	for t in [[a, bb, c, c0, c0, c1], [a, c, d, c0, c1, c1]]:
		b._begin(t[0] - n, 1)
		var p0: Vector3 = t[0]; var p1: Vector3 = t[1]; var p2: Vector3 = t[2]
		var nn := (p1 - p0).cross(p2 - p0).normalized() * -1.0
		if nn.dot(n) < 0:
			b._push(p0, n, t[3]); b._push(p2, n, t[5]); b._push(p1, n, t[4])
		else:
			b._push(p0, n, t[3]); b._push(p1, n, t[4]); b._push(p2, n, t[5])
		b._end()

## Dalekie dachy i wieże kościołów (sylwetki we mgle – głębia).
func _skyline() -> void:
	var ol := b.outline
	b.outline = 0.0
	var col := Color("4a4a6e")
	for i in 22:
		var x := -44.0 + i * 4.2 + rng.randf_range(-1, 1)
		var z := rng.randf_range(-30, -24)
		var h := rng.randf_range(6, 11)
		var w := rng.randf_range(3.2, 4.4)
		b.box(Vector3(x, h * 0.5, z), Vector3(w, h, 3.5), col.lightened(rng.randf_range(-0.05, 0.08)))
		b.gable(Vector3(x, h, z), w, 3.5, rng.randf_range(1.6, 2.6), Color("3a3656"))
	# wieże kościoła Mariackiego „na niby” (dwie nierówne) i dalsza wieża
	_spire(Vector3(-20, 0, -34), 3.4, 20.0, 9.0, Color("454566"), Color("2f4a4a"))
	_spire(Vector3(-14.5, 0, -33), 3.0, 16.0, 4.0, Color("454566"), Color("2f4a4a"))
	_spire(Vector3(22, 0, -36), 2.6, 15.0, 7.0, Color("44446a"), Color("34405a"))
	b.outline = ol

func _spire(c: Vector3, w: float, h: float, sh: float, col: Color, roof: Color) -> void:
	b.box(c + Vector3(0, h * 0.5, 0), Vector3(w, h, w), col)
	b.pyramid(c + Vector3(0, h, 0), w * 1.05, w * 1.05, sh, roof, PI / 8.0, -1.0, 8)

# ——————————————————————————————————————— ziemia
func _ground() -> void:
	# siatka tylko jako nośnik wierzchołków: kolor liczony W WIERZCHOŁKU (płynny, bez losowania na kratkę),
	# kamienie rysuje shader (toon_env: cobble_k – kocie łby w łukach), więc żadnych kwadratów
	g.outline = 0.0
	var x0 := -26; var x1 := 26; var z0 := -32; var z1 := 18
	var n := Vector3.UP
	for zi in range(z0, z1):
		for xi in range(x0, x1):
			var p0 := Vector3(xi, 0, zi); var p1 := Vector3(xi + 1, 0, zi)
			var p2 := Vector3(xi + 1, 0, zi + 1); var p3 := Vector3(xi, 0, zi + 1)
			for v in [p0, p1, p2, p0, p2, p3]:
				g._push(v, n, _ground_col(Vector2(v.x, v.z)))

## Kolor bruku w punkcie: ciepła szarość, ciemniejsze rynsztoki przy pierzejach, łagodne plamy (szum wartości).
func _ground_col(p: Vector2) -> Color:
	var base := Color("8f8376")
	var gut := clampf((absf(p.x) - (SQ_X - 1.6)) / 1.2, 0.0, 1.0)
	gut = maxf(gut, clampf(((SQ_N + 1.6) - p.y) / 1.2, 0.0, 1.0))
	base = base.lerp(Color("74695e"), gut * 0.8)
	var nz := sin(p.x * 0.37 + p.y * 0.21) * 0.5 + sin(p.x * 0.13 - p.y * 0.41 + 1.7) * 0.5
	var k := nz * 0.035
	return Color(base.r + k, base.g + k, base.b + k * 0.8)

# ——————————————————————————————————————— kamienice
## Kamienica: front (środek parteru) w o, front skierowany w f (xz), szerokość w, piętra n.
## styl: "attyka" (polska attyka z grzebieniem i sterczynami), "szczyt" (barokowy szczyt frontowy), "dach" (kalenica wzdłuż).
func _house(o: Vector3, f: Vector3, w: float, n: int, col: Color, roof: Color, style: String, arcade := false, depth := 4.4, tag := "") -> void:
	var yaw := atan2(f.x, f.z)
	var B := Basis(Vector3.UP, yaw)
	var P := func(x: float, y: float, z: float) -> Vector3: return o + B * Vector3(x, y, z)
	var h_body := GROUND_F + FLOOR * n
	# korpus (z podcieniami: parter cofnięty, filary na linii frontu)
	if arcade:
		var rec := 1.0
		b.box(P.call(0, GROUND_F * 0.5, -depth * 0.5 - rec * 0.5), Vector3(w, GROUND_F, depth - rec), col.darkened(0.25), yaw)
		b.box(P.call(0, GROUND_F + FLOOR * n * 0.5, -depth * 0.5), Vector3(w, FLOOR * n, depth), col, yaw)
		var arches := maxi(2, int(round(w / 1.6)))
		for i in arches + 1:
			var x := -w * 0.5 + 0.18 + (w - 0.36) * float(i) / arches
			b.box(P.call(x, GROUND_F * 0.5, -0.2), Vector3(0.36, GROUND_F, 0.4), col.lightened(0.05), yaw)
		for i in arches:
			var x := -w * 0.5 + 0.18 + (w - 0.36) * (float(i) + 0.5) / arches
			var aw := (w - 0.36) / arches - 0.36
			# łuk (uproszczony: belka z klińcami) i ciemna głębia podcienia
			b.box(P.call(x, GROUND_F - 0.22, -0.2), Vector3(aw, 0.44, 0.36), col.lightened(0.05), yaw, Color(0, 0, 0, -1), 0.0)
			b.box(P.call(x, GROUND_F - 0.5, -0.25), Vector3(aw * 0.55, 0.14, 0.3), col.lightened(0.05), yaw, Color(0, 0, 0, -1), 0.0)
			# drzwi / witryna w głębi
			if rng.randf() < 0.6:
				_win(P.call(x, 0.75, -rec - 0.02), B * Vector3(0, 0, 1), aw * 0.5, 1.3, rng.randf() < 0.55)
	else:
		b.box(P.call(0, h_body * 0.5, -depth * 0.5), Vector3(w, h_body, depth), col, yaw)
		# parter: witryna i drzwi
		var nd := maxi(2, int(w / 1.3))
		for i in nd:
			var x := -w * 0.5 + w * (float(i) + 0.5) / nd
			var door := i == nd / 2
			if door:
				b.box(P.call(x, 0.65, 0.02), Vector3(0.7, 1.3, 0.12), WOOD_D, yaw, Color(0, 0, 0, -1), 0.02)
			else:
				_win(P.call(x, 0.9, 0.03), B * Vector3(0, 0, 1), 0.75, 0.9, rng.randf() < 0.5)
		# cokół
		b.box(P.call(0, 0.15, 0.04), Vector3(w + 0.04, 0.3, 0.12), STONE_D, yaw, Color(0, 0, 0, -1), 0.0)
	# gzyms nad parterem
	b.box(P.call(0, GROUND_F, 0.05), Vector3(w + 0.12, 0.14, 0.18), TRIM, yaw, Color(0, 0, 0, -1), 0.02)
	# okna pięter
	var nw := maxi(2, int(round(w / 1.15)))
	for fl in n:
		var y := GROUND_F + FLOOR * fl + FLOOR * 0.55
		for i in nw:
			var x := -w * 0.5 + w * (float(i) + 0.5) / nw
			var key := "%s_%d_%d" % [tag, fl, i]
			var lit := rng.randf() < 0.42
			if tag != "" and anchors.has("babcia_okno") == false and key == tag + "_1_1":
				# okno babci: zgaszone (zasłonka) – gag otwiera je i zapala światło
				anchors["babcia_okno"] = P.call(x, y, 0.05)
				anchors["babcia_n"] = B * Vector3(0, 0, 1)
				lit = false
			_win(P.call(x, y, 0.03), B * Vector3(0, 0, 1), 0.62, 0.92, lit)
	# gzyms wieńczący
	b.box(P.call(0, h_body - 0.05, 0.08), Vector3(w + 0.2, 0.22, 0.26), TRIM, yaw, Color(0, 0, 0, -1), 0.025)
	# zwieńczenie
	match style:
		"attyka":
			var ah := 0.9
			b.box(P.call(0, h_body + ah * 0.5, -0.15), Vector3(w, ah, 0.3), col.lightened(0.08), yaw)
			# blendy attyki
			var na := maxi(3, int(w / 0.8))
			for i in na:
				var x := -w * 0.5 + w * (float(i) + 0.5) / na
				b.panel(P.call(x, h_body + ah * 0.45, 0.01), w / na * 0.55, ah * 0.5, B * Vector3(0, 0, 1), col.darkened(0.18))
			# grzebień ze sterczynami
			for i in na + 1:
				var x := -w * 0.5 + w * float(i) / na
				b.pyramid(P.call(x, h_body + ah, -0.15), 0.26, 0.26, 0.55 if i % 2 == 0 else 0.35, TRIM, yaw, 0.02)
			# dach pulpitowy za attyką (widoczny z góry)
			b.gable(P.call(0, h_body, -depth * 0.5 - 0.1), w - 0.1, depth - 0.4, 1.3, roof, yaw)
		"szczyt":
			# dach z kalenicą prostopadłą do frontu, barokowy szczyt (schodki + wolutki) i okrągłe okienko
			var rh := 2.4
			b.gable(P.call(0, h_body, -depth * 0.5), depth, w + 0.1, rh, roof, yaw + PI * 0.5, col, -1.0, 0.12)
			var steps := 3
			for i in steps:
				var t := float(i) / steps
				var sw := w * (1.0 - t * 0.78)
				b.box(P.call(0, h_body + rh * t + rh / steps * 0.5, 0.04), Vector3(sw, rh / steps, 0.22), col.lightened(0.04), yaw, Color(0, 0, 0, -1), 0.025)
				# wolutki (kulki) na stopniach
				b.cyl(P.call(sw * 0.5, h_body + rh * t + rh / steps, 0.04), 0.12, 0.22, TRIM, 6, Color(0, 0, 0, -1), 0.015)
				b.cyl(P.call(-sw * 0.5, h_body + rh * t + rh / steps, 0.04), 0.12, 0.22, TRIM, 6, Color(0, 0, 0, -1), 0.015)
			b.box(P.call(0, h_body + rh + 0.2, 0.04), Vector3(0.5, 0.4, 0.22), TRIM, yaw, Color(0, 0, 0, -1), 0.02)
			_win(P.call(0, h_body + rh * 0.42, 0.17), B * Vector3(0, 0, 1), 0.42, 0.42, rng.randf() < 0.5)
		_:
			b.gable(P.call(0, h_body, -depth * 0.5), w + 0.05, depth, 1.9, roof, yaw, col.darkened(0.05), -1.0, 0.15)
			# lukarna
			if w > 3.0:
				b.box(P.call(0, h_body + 0.55, -0.9), Vector3(0.9, 0.9, 0.8), col, yaw)
				b.gable(P.call(0, h_body + 1.0, -0.9), 0.9, 0.8, 0.45, roof, yaw + PI * 0.5, col, -1.0, 0.06)
				_win(P.call(0, h_body + 0.55, -0.48), B * Vector3(0, 0, 1), 0.4, 0.5, rng.randf() < 0.4)
	# komin
	if rng.randf() < 0.75:
		var cx := rng.randf_range(-w * 0.3, w * 0.3)
		b.box(P.call(cx, h_body + 1.6, -depth * 0.62), Vector3(0.45, 1.5, 0.45), Color("8d5a45"), yaw)
		b.box(P.call(cx, h_body + 2.4, -depth * 0.62), Vector3(0.6, 0.14, 0.6), STONE_D, yaw, Color(0, 0, 0, -1), 0.02)

## Okno: rama (jasna) + szyba (świecąca albo ciemna) + parapet. Bez obrysu (drobne – obrys zrobiłby szum).
func _win(c: Vector3, n: Vector3, w: float, h: float, lit: bool) -> void:
	var ol := b.outline
	b.outline = 0.0
	b.panel(c + n * 0.01, w + 0.14, h + 0.14, n, TRIM.darkened(0.05))
	if lit:
		b.emit = 1.0
		b.panel(c + n * 0.03, w, h, n, LIT.lerp(Color("ffb860"), rng.randf() * 0.6))
		b.emit = 0.0
	else:
		b.panel(c + n * 0.03, w, h, n, DARKWIN)
	# szprosy
	b.panel(c + n * 0.04, 0.05, h, n, TRIM.darkened(0.1))
	b.panel(c + n * 0.04 + Vector3(0, h * 0.12, 0), w, 0.05, n, TRIM.darkened(0.1))
	# parapet
	var side := Vector3.UP.cross(n).normalized()
	b.box(c + n * 0.08 + Vector3(0, -h * 0.5 - 0.05, 0), Vector3(w + 0.2, 0.08, 0.16) if absf(n.z) > 0.5 else Vector3(0.16, 0.08, w + 0.2), TRIM)
	b.outline = ol
	if side == Vector3.ZERO:
		pass

func _col(i: int) -> Color:
	return Color(FACADES[i % FACADES.size()])

func _roof(i: int) -> Color:
	return Color(ROOFS[i % ROOFS.size()])

## Pierzeja północna: ratusz z wieżą (lewa część), kamienica z oknem babci, pub „Pod Kuflem”, kamienice.
func _north() -> void:
	_ratusz(Vector3(-8.6, 0, SQ_N))
	_house(Vector3(-2.75, 0, SQ_N), Vector3(0, 0, 1), 3.7, 3, _col(4), _roof(0), "szczyt", false, 4.4, "babcia")
	_pub(Vector3(2.15, 0, SQ_N), Vector3(0, 0, 1), 6.0)
	var x := 5.2
	var i := 0
	var styles := ["attyka", "szczyt", "dach", "attyka"]
	while x < SQ_X + 6.0:
		var w := rng.randf_range(3.3, 4.2)
		_house(Vector3(x + w * 0.5, 0, SQ_N), Vector3(0, 0, 1), w, 3 if i % 2 == 0 else 2, _col(i + 2), _roof(i + 1), styles[i % styles.size()], i % 2 == 1)
		x += w + 0.04
		i += 1

func _ratusz(o: Vector3) -> void:
	var col := Color("d9c7a1")
	var w := 7.6; var d := 5.0; var h := 5.0
	b.box(o + Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, d), col)
	b.box(o + Vector3(0, 0.2, 0.05), Vector3(w + 0.1, 0.4, 0.2), STONE_D, 0.0, Color(0, 0, 0, -1), 0.0)
	# arkady parteru
	for i in 5:
		var x := -w * 0.5 + w * (float(i) + 0.5) / 5.0
		b.box(o + Vector3(x, 1.0, 0.02), Vector3(0.9, 2.0, 0.12), Color("4a3b33"), 0.0, Color(0, 0, 0, -1), 0.0)
		b.cyl(o + Vector3(x, 2.0, 0.08), 0.45, 0.1, Color("4a3b33"), 8, Color(0, 0, 0, -1), 0.0)
		_win(o + Vector3(x, 3.0, 0.03), Vector3(0, 0, 1), 0.7, 1.0, i % 2 == 0)
		_win(o + Vector3(x, 4.25, 0.03), Vector3(0, 0, 1), 0.6, 0.6, i != 2)
	b.box(o + Vector3(0, 2.55, 0.08), Vector3(w + 0.1, 0.16, 0.2), TRIM, 0.0, Color(0, 0, 0, -1), 0.02)
	b.box(o + Vector3(0, h, 0.1), Vector3(w + 0.25, 0.26, 0.3), TRIM)
	# attyka ratusza z grzebieniem
	b.box(o + Vector3(0, h + 0.55, -0.15), Vector3(w, 0.9, 0.3), col.lightened(0.06))
	for i in 9:
		b.pyramid(o + Vector3(-w * 0.5 + w * i / 8.0, h + 1.0, -0.15), 0.3, 0.3, 0.6 if i % 2 == 0 else 0.4, TRIM, 0.0, 0.02)
	b.gable(o + Vector3(0, h, -d * 0.5), w, d - 0.5, 1.6, Color("a14a36"))
	# wieża (po prawej części ratusza, wysunięta)
	var t := o + Vector3(1.6, 0, -1.2)
	var tw := 2.6
	b.box(t + Vector3(0, 7.5, 0), Vector3(tw, 15.0, tw), col.darkened(0.04))
	for y in [4.0, 7.5, 11.0]:
		b.box(t + Vector3(0, y, 0), Vector3(tw + 0.16, 0.16, tw + 0.16), TRIM, 0.0, Color(0, 0, 0, -1), 0.02)
	_win(t + Vector3(0, 8.8, tw * 0.5 + 0.03), Vector3(0, 0, 1), 0.5, 1.1, true)
	_win(t + Vector3(0, 5.8, tw * 0.5 + 0.03), Vector3(0, 0, 1), 0.5, 1.1, false)
	# zegar (tarcza świeci lekko) – front i bok
	_clock(t + Vector3(0, 12.9, tw * 0.5 + 0.05), Vector3(0, 0, 1))
	_clock(t + Vector3(tw * 0.5 + 0.05, 12.9, 0), Vector3(1, 0, 0))
	anchors["zegar"] = t + Vector3(0, 12.9, tw * 0.5 + 0.1)
	b.box(t + Vector3(0, 15.1, 0), Vector3(tw + 0.4, 0.3, tw + 0.4), TRIM)
	# galeria i hełm (zielona miedź) z latarnią
	b.cyl(t + Vector3(0, 15.25, 0), 1.05, 1.5, Color("cdb98f"), 8)
	b.pyramid(t + Vector3(0, 16.75, 0), 2.3, 2.3, 1.1, Color("3f7a66"), PI / 8.0, -1.0, 8)
	b.cyl(t + Vector3(0, 17.85, 0), 0.4, 0.9, Color("cdb98f"), 8)
	b.pyramid(t + Vector3(0, 18.75, 0), 0.95, 0.95, 2.6, Color("3f7a66"), PI / 8.0, -1.0, 8)
	b.cyl(t + Vector3(0, 21.3, 0), 0.06, 0.7, Color("e6c050"), 4)
	b.emit = 1.0
	b.cyl(t + Vector3(0, 16.0, 0), 0.55, 0.6, Color("ffcf7a"), 8, Color(0, 0, 0, -1), 0.0)
	b.emit = 0.0
	glows.append([t + Vector3(0, 16.3, 0.6), 1.6, Color(1.0, 0.75, 0.4, 0.5)])

func _clock(c: Vector3, n: Vector3) -> void:
	var ol := b.outline
	b.outline = 0.0
	var pts := []
	var right := Vector3.UP.cross(n).normalized()
	for i in 12:
		var a := TAU * i / 12.0
		pts.append(c + right * cos(a) * 0.95 + Vector3.UP * sin(a) * 0.95)
	b._begin(c - n, 1)
	b.poly(pts, Color("2e2a2a"))
	b._end()
	var p2 := []
	for i in 12:
		var a := TAU * i / 12.0
		p2.append(c + n * 0.03 + right * cos(a) * 0.8 + Vector3.UP * sin(a) * 0.8)
	b.emit = 0.7
	b._begin(c - n, 1)
	b.poly(p2, Color("f5ecd0"))
	b._end()
	b.emit = 0.0
	# wskazówki (za pięć dwunasta – „ostatnia runda”)
	b.panel(c + n * 0.06 + Vector3.UP * 0.28, 0.08, 0.56, n, IRON)
	b.panel(c + n * 0.07 + Vector3.UP * 0.18 - right * 0.08, 0.07, 0.4, n, IRON)
	b.outline = ol

## Pierzeja zachodnia: kamienice z podcieniami, w narożniku południowym pub „Pod Kuflem”.
func _west() -> void:
	var z := SQ_N + 4.6
	var i := 0
	var styles := ["dach", "szczyt", "attyka", "dach", "szczyt"]
	while z < SQ_S:
		var w := rng.randf_range(3.4, 4.2)
		_house(Vector3(-SQ_X, 0, z + w * 0.5), Vector3(1, 0, 0), w, 3 if i % 2 == 0 else 2, _col(i + 5), _roof(i + 1), styles[i % styles.size()], i % 2 == 1)
		z += w + 0.04
		i += 1

## Pub „Pod Kuflem”: front (środek parteru) w o, skierowany w f; szeroki, markiza w pasy, szyld, otwarte drzwi.
func _pub(o: Vector3, f: Vector3, w := 6.0) -> void:
	var yaw := atan2(f.x, f.z)
	var B := Basis(Vector3.UP, yaw)
	var P := func(x: float, y: float, z: float) -> Vector3: return o + B * Vector3(x, y, z)
	var n := B * Vector3(0, 0, 1)
	var d := 4.6; var h := GROUND_F + FLOOR * 2
	var col := Color("e3b98a")
	b.box(P.call(0, h * 0.5, -d * 0.5), Vector3(w, h, d), col, yaw)
	b.box(P.call(0, GROUND_F, 0.06), Vector3(w + 0.1, 0.14, 0.2), TRIM, yaw, Color(0, 0, 0, -1), 0.02)
	b.box(P.call(0, h - 0.05, 0.1), Vector3(w + 0.2, 0.22, 0.3), TRIM, yaw)
	b.gable(P.call(0, h, -d * 0.5), w + 0.1, d, 1.8, Color("8e3b2e"), yaw, col.darkened(0.05), -1.0, 0.15)
	# drewniana boazeria parteru, duże ciepłe okna i otwarte drzwi
	b.box(P.call(0, 0.78, 0.05), Vector3(w - 0.3, 1.56, 0.12), Color("5b3423"), yaw, Color(0, 0, 0, -1), 0.02)
	b.emit = 1.0
	b.panel(P.call(-1.7, 0.85, 0.13), 1.5, 0.9, n, Color("ffc46a"))
	b.panel(P.call(1.75, 0.85, 0.13), 1.4, 0.9, n, Color("ffb85a"))
	b.panel(P.call(0.0, 0.68, 0.13), 0.8, 1.36, n, Color("ffd890"))
	b.emit = 0.0
	for fl in 2:
		for k in 3:
			_win(P.call(-1.9 + k * 1.9, GROUND_F + FLOOR * fl + FLOOR * 0.55, 0.03), n, 0.6, 0.8, rng.randf() < 0.65)
	# markiza w pasy nad oknami
	_awning(P.call(0, GROUND_F - 0.08, 0.12), w - 0.6, 0.9, n, Color("c8373a"), Color("f3ead8"))
	# szyld: deska nad markizą (napis Label3D dokłada WorldView) + wysięgnik z kuflem
	b.box(P.call(0, GROUND_F + 0.62, 0.16), Vector3(3.6, 0.6, 0.12), Color("3c2416"), yaw)
	anchors["pub_szyld"] = P.call(0, GROUND_F + 0.62, 0.24)
	anchors["pub_n"] = n
	anchors["pub_drzwi"] = P.call(0, 0.0, 0.2)
	anchors["pub_okno"] = P.call(-2.45, GROUND_F + 0.62, 0.2)
	b.box(P.call(w * 0.5 - 0.3, GROUND_F + 1.3, 0.55), Vector3(0.07, 0.07, 1.0), IRON, yaw)
	b.box(P.call(w * 0.5 - 0.3, GROUND_F + 0.9, 0.95), Vector3(0.7, 0.7, 0.1), Color("5b3423"), yaw)
	b.emit = 0.6
	b.cyl(P.call(w * 0.5 - 0.3, GROUND_F + 0.72, 1.02), 0.17, 0.36, Color("f0b030"), 6, Color("fff4dc"), 0.015)
	b.emit = 0.0
	# ogródek: beczki i stolik z kuflem
	_barrel(P.call(-w * 0.5 + 0.5, 0, 0.7), 0.34)
	_barrel(P.call(w * 0.5 - 0.4, 0, 0.8), 0.34)
	b.cyl(P.call(-1.8, 0, 1.2), 0.07, 0.85, IRON, 5)
	b.cyl(P.call(-1.8, 0.85, 1.2), 0.5, 0.06, WOOD, 8)
	anchors["kufel"] = P.call(-1.65, 0.91, 1.3)
	glows.append([P.call(0, 1.0, 0.7), 3.4, Color(1.0, 0.7, 0.35, 0.45)])

func _awning(c: Vector3, w: float, depth: float, n: Vector3, c1: Color, c2: Color, stripes := 0) -> void:
	# pasy markizy: skośne płytki (od ściany w dół do przodu)
	var right := Vector3.UP.cross(n).normalized()
	var k := stripes if stripes > 0 else maxi(4, int(w / 0.45))
	for i in k:
		var t0 := -w * 0.5 + w * float(i) / k
		var t1 := -w * 0.5 + w * float(i + 1) / k
		var a := c + right * t0 + Vector3(0, 0.0, 0)
		var bb := c + right * t1
		var cc := bb + n * depth + Vector3(0, -0.55, 0)
		var d := a + n * depth + Vector3(0, -0.55, 0)
		var col := c1 if i % 2 == 0 else c2
		b._begin((a + bb + cc + d) * 0.25 - Vector3(0, 1, 0) + n * 0.3, 1)
		b.quad(a, bb, cc, d, col)
		b._end()
		# spód (widoczny od dołu – ciemniejszy)
		b._begin((a + bb + cc + d) * 0.25 + Vector3(0, 1, 0), 1)
		b.quad(a, bb, cc, d, col.darkened(0.35))
		b._end()
		# falbana
		b._begin((cc + d) * 0.5 - n, 1)
		b.quad(d, cc, cc + Vector3(0, -0.22, 0), d + Vector3(0, -0.22, 0), col)
		b._end()
	# obrys krawędzi markizy (cienka belka atramentu)
	var e0 := c + right * (-w * 0.5) + n * depth + Vector3(0, -0.77, 0)
	var e1 := c + right * (w * 0.5) + n * depth + Vector3(0, -0.77, 0)
	var mid := (e0 + e1) * 0.5
	b.box(mid, Vector3(absf((e1 - e0).x) + 0.04, 0.03, absf((e1 - e0).z) + 0.04), WorldMesh.INK, 0.0, Color(0, 0, 0, -1), 0.0)

## Pierzeja wschodnia.
func _east() -> void:
	var z := SQ_N + 4.5          # przerwa w narożniku = ulica (wjazd strażnika)
	var i := 0
	var styles := ["attyka", "szczyt", "dach", "szczyt", "attyka", "dach"]
	while z < SQ_S - 1.0:
		var w := rng.randf_range(3.3, 4.2)
		_house(Vector3(SQ_X, 0, z + w * 0.5), Vector3(-1, 0, 0), w, 3 if i % 3 != 2 else 2, _col(i + 1), _roof(i + 2), styles[i % styles.size()], i % 2 == 0)
		z += w + 0.04
		i += 1

## Narożniki południowe (pod panelem – widać tylko dachy przy dolnej krawędzi).
func _south() -> void:
	_house(Vector3(6.5, 0, SQ_S + 4.0), Vector3(0, 0, -1), 4.0, 2, _col(3), _roof(1), "szczyt", false)
	_house(Vector3(-2.0, 0, SQ_S + 4.6), Vector3(0, 0, -1), 4.0, 2, _col(7), _roof(0), "dach", false)

# ——————————————————————————————————————— rekwizyty
func _plan_lamps() -> void:
	lamps = [Vector3(-1.1, 2.45, -8.7), Vector3(4.6, 2.45, -8.6), Vector3(-6.9, 2.45, -3.6), Vector3(6.9, 2.45, -1.0),
		Vector3(-6.9, 2.45, 2.6), Vector3(6.9, 2.45, 3.6), Vector3(-6.9, 2.45, 7.8), Vector3(6.9, 2.45, 7.8)]

func _props() -> void:
	for i in lamps.size():
		_lamp(lamps[i], i)
	_fountain(Vector3(-5.8, 0, -6.4))
	_pillory(Vector3(6.4, 0, -6.0))
	_stall(Vector3(-6.6, 0, -10.6), Color("2f6db5"), 1)
	_stall(Vector3(-3.0, 0, -10.3), Color("2f8a4a"), 2)
	_bench(Vector3(-7.0, 0, 4.4), PI * 0.5)
	anchors["lawka"] = Vector3(-7.0, 0.55, 4.4)
	_bench(Vector3(7.0, 0, 5.6), -PI * 0.5)
	_bin(Vector3(7.0, 0, 1.0))
	anchors["kosz"] = Vector3(7.0, 0.95, 1.0)
	# skrzynki i beczki przy planszy (jak w referencji)
	_crate(Vector3(-6.8, 0, -0.4), 0.3)
	_crate(Vector3(-6.6, 0, 0.5), -0.2)
	_crate(Vector3(-6.7, 0.8, 0.05), 0.5)
	_crate(Vector3(6.8, 0, -2.6), 0.15)
	_barrel(Vector3(6.5, 0, -3.6), 0.4)
	_crate(Vector3(-0.9, 0, -10.6), 0.6)
	_crate(Vector3(5.6, 0, -11.4), 0.2)
	# studzienka (kratka)
	var ol := b.outline
	b.outline = 0.0
	b.cyl(Vector3(-4.6, 0.0, 7.2), 0.55, 0.03, IRON, 10)
	b.outline = ol
	anchors["studzienka"] = Vector3(-4.6, 0.05, 7.2)
	anchors["golebie"] = Vector3(-2.2, 0.0, -7.4)
	anchors["straz_start"] = Vector3(SQ_X + 5.0, 0.0, -9.6)
	anchors["straz_stop"] = Vector3(6.8, 0.0, -8.6)
	anchors["fontanna"] = Vector3(-5.8, 0.0, -6.4)
	anchors["latarnie"] = lamps

func _lamp(p: Vector3, _i: int) -> void:
	var base := Vector3(p.x, 0, p.z)
	b.cyl(base, 0.16, 0.3, IRON, 6)
	b.cyl(base + Vector3(0, 0.3, 0), 0.07, p.y - 0.55, IRON, 6, Color(0, 0, 0, -1), 0.025)
	b.cyl(Vector3(p.x, p.y - 0.3, p.z), 0.12, 0.1, IRON, 6)
	# klosz: świecące szkło w czarnej ramie
	b.emit = 1.0
	b.cyl(Vector3(p.x, p.y - 0.22, p.z), 0.16, 0.44, Color("ffe2a0"), 6, Color(0, 0, 0, -1), 0.03, 0.22)
	b.emit = 0.0
	b.pyramid(Vector3(p.x, p.y + 0.22, p.z), 0.5, 0.5, 0.26, IRON, PI / 6.0, 0.02, 6)
	glows.append([Vector3(p.x, p.y, p.z), 2.2, Color(1.0, 0.78, 0.42, 0.7)])
	# łuna na bruku pod latarnią
	glows.append([Vector3(p.x, 0.05, p.z), -3.6, Color(1.0, 0.66, 0.3, 0.38)])

func _fountain(c: Vector3) -> void:
	b.cyl(c, 1.9, 0.18, STONE_D, 10)
	b.cyl(c + Vector3(0, 0.18, 0), 1.7, 0.42, STONE, 10, STONE.lightened(0.1))
	# woda (lekko świecąca turkusem)
	var ol := b.outline
	b.outline = 0.0
	b.emit = 0.35
	b.cyl(c + Vector3(0, 0.52, 0), 1.48, 0.06, Color("5fb6c9"), 10)
	b.emit = 0.0
	b.outline = ol
	b.cyl(c + Vector3(0, 0.5, 0), 0.32, 1.2, STONE, 8)
	b.cyl(c + Vector3(0, 1.65, 0), 0.78, 0.22, STONE, 10, Color("5fb6c9"), -1.0, 0.95)
	b.cyl(c + Vector3(0, 1.87, 0), 0.16, 0.5, STONE, 6)
	b.cyl(c + Vector3(0, 2.37, 0), 0.3, 0.14, STONE, 8)
	# strugi wody (świecące paski)
	b.emit = 0.6
	b.outline = 0.0
	for i in 6:
		var a := TAU * i / 6.0
		var p := c + Vector3(cos(a) * 0.86, 1.2, sin(a) * 0.86)
		b.box(p, Vector3(0.06, 0.62, 0.06), Color("bfe9f2"), -a)
	b.cyl(c + Vector3(0, 2.5, 0), 0.06, 0.4, Color("bfe9f2"), 4)
	b.outline = ol
	b.emit = 0.0

func _pillory(c: Vector3) -> void:
	# pręgierz: schodkowy cokół, kamienna kolumna, kuna (żelazne obręcze) i figurka kata z mieczem na szczycie
	b.box(c + Vector3(0, 0.15, 0), Vector3(1.8, 0.3, 1.8), STONE_D)
	b.box(c + Vector3(0, 0.45, 0), Vector3(1.3, 0.3, 1.3), STONE)
	b.cyl(c + Vector3(0, 0.6, 0), 0.3, 3.2, STONE.lightened(0.05), 8)
	b.box(c + Vector3(0, 3.85, 0), Vector3(0.8, 0.18, 0.8), STONE)
	b.cyl(c + Vector3(0.34, 2.2, 0.0), 0.16, 0.05, IRON, 6, Color(0, 0, 0, -1), 0.02)
	b.cyl(c + Vector3(-0.34, 2.2, 0.0), 0.16, 0.05, IRON, 6, Color(0, 0, 0, -1), 0.02)
	b.box(c + Vector3(0, 4.35, 0), Vector3(0.36, 0.8, 0.26), Color("6b6f7a"))
	b.cyl(c + Vector3(0, 4.75, 0), 0.17, 0.3, Color("6b6f7a"), 6)
	b.box(c + Vector3(0.3, 4.6, 0), Vector3(0.06, 0.9, 0.06), Color("c0c4cc"))

func _stall(c: Vector3, col: Color, i: int) -> void:
	var w := 2.8
	# stół z towarem, słupki, markiza w pasy (przód do planszy)
	b.box(c + Vector3(0, 0.45, 0), Vector3(w, 0.9, 1.1), WOOD)
	b.box(c + Vector3(0, 0.95, 0), Vector3(w + 0.1, 0.1, 1.2), WOOD_D, 0.0, Color(0, 0, 0, -1), 0.02)
	for sx in [-1, 1]:
		for sz in [-1, 1]:
			b.box(c + Vector3(sx * (w * 0.5 - 0.05), 1.2, sz * 0.55), Vector3(0.1, 2.4, 0.1), WOOD_D, 0.0, Color(0, 0, 0, -1), 0.02)
	_awning(c + Vector3(0, 2.45, -0.75), w + 0.3, 1.8, Vector3(0, 0, 1), col, Color("f3ead8"), 6)
	# towar: skrzynki z owocami / warzywami / obwarzankami
	var goods := [[Color("e0482f"), Color("f2a33a"), Color("8cc63f")], [Color("f2c94c"), Color("d9772b"), Color("b44d8b")], [Color("c98a4b"), Color("e8c27a"), Color("6aa84f")]]
	for k in 3:
		var p := c + Vector3(-0.85 + k * 0.85, 1.05, 0.15)
		b.box(p, Vector3(0.72, 0.22, 0.6), WOOD.lightened(0.15), 0.0, Color(0, 0, 0, -1), 0.02)
		var gc: Color = goods[i][k]
		b.box(p + Vector3(0, 0.15, 0), Vector3(0.6, 0.12, 0.48), gc, 0.0, Color(0, 0, 0, -1), 0.0)
		for m in 3:
			b.cyl(p + Vector3(-0.18 + m * 0.18, 0.2, 0.05 * (m - 1)), 0.09, 0.1, gc.lightened(0.15), 5, Color(0, 0, 0, -1), 0.0)
	# lampka straganu
	b.emit = 1.0
	b.cyl(c + Vector3(0, 2.0, 0.2), 0.1, 0.18, Color("ffe2a0"), 6, Color(0, 0, 0, -1), 0.0)
	b.emit = 0.0
	glows.append([c + Vector3(0, 2.0, 0.3), 1.2, Color(1.0, 0.8, 0.45, 0.55)])

func _bench(c: Vector3, rot: float) -> void:
	var B := Basis(Vector3.UP, rot)
	b.box(c + B * Vector3(0, 0.48, 0), Vector3(2.0, 0.1, 0.55), WOOD, rot)
	b.box(c + B * Vector3(0, 0.85, -0.3), Vector3(2.0, 0.45, 0.08), WOOD, rot)
	for sx in [-0.85, 0.85]:
		b.box(c + B * Vector3(sx, 0.24, 0), Vector3(0.1, 0.48, 0.5), IRON, rot, Color(0, 0, 0, -1), 0.02)

func _bin(c: Vector3) -> void:
	b.cyl(c, 0.42, 0.9, Color("3f5a4a"), 8, Color("324a3c"))
	b.cyl(c + Vector3(0, 0.9, 0), 0.47, 0.08, Color("2e4436"), 8)

func _crate(c: Vector3, rot: float) -> void:
	b.box(c + Vector3(0, 0.4, 0), Vector3(0.8, 0.8, 0.8), Color("d8a24a"), rot, Color("e6b85e"))
	b.box(c + Vector3(0, 0.4, 0), Vector3(0.84, 0.12, 0.84), Color("b07a2e"), rot, Color(0, 0, 0, -1), 0.0)

func _barrel(c: Vector3, r: float) -> void:
	b.cyl(c, r, 0.95, Color("8b5a35"), 8, Color("a06a40"))
	var ol := b.outline
	b.outline = 0.0
	b.cyl(c + Vector3(0, 0.18, 0), r + 0.02, 0.08, IRON, 8)
	b.cyl(c + Vector3(0, 0.72, 0), r + 0.02, 0.08, IRON, 8)
	b.outline = ol
