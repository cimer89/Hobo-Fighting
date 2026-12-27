class_name Board3D
extends BoardView
## Plansza 3D (styl 3: toon) z tym samym API co BoardView – GameFlow przełącza się jedną linijką (# 3D).
## Świat 3D renderuje się w SubViewport (rozdzielczość = ekran × jakość) i jest rysowany jako pierwszy element planszy;
## warstwy 2D (etykiety pól, efekty FxLayer, onomatopeje, HP nad głowami, dymki gagów) leżą nad nim.
## Układ 2D planszy = rzut kamery: pos_of(h) zwraca punkt ekranu środka pola (względem środka planszy), hex_at() robi
## odwrotny rzut na płaszczyznę płyt – dotyk, efekty i postacie (Unit3D) zgadzają się z obrazem 3D co do piksela.
## Zoom „na akcję” = skala całej planszy (3D + 2D razem), wstrząs = przesunięcie (robi GameFlow) – nic się nie rozjeżdża.

const R := 1.0                 # promień heksa w jednostkach świata
const PLATE_H := 0.26          # wysokość płyty (wierzch pól)
const PITCH := 46.0            # nachylenie kamery (stopnie od poziomu)
const FOV_W := 50.0            # poziomy kąt widzenia (KEEP_WIDTH)
const SH_OVER := "res://assets/world3d/hex_overlay.gdshader"
const SH_BLOB := "res://assets/world3d/blob.gdshader"

## Jakość: 0 = niska (render 3D w 0,75 ekranu, bez MSAA, mniej kłębów mgły), 1 = wysoka (pełna rozdzielczość, MSAA 2×),
## −1 = automatycznie: niska na telefonie (słabe GPU typu PowerVR GE8320), wysoka na komputerze. UI 2D zawsze ostre.
static var quality := -1

static func q() -> int:
	if quality < 0:
		return 0 if OS.has_feature("mobile") else 1
	return quality
## Płaska plansza 2D zamiast 3D (zapas) – ustawia GameFlow.USE_3D.

var vp: SubViewport
var view: Sprite2D
var world3: WorldView
var cam: Camera3D
var root3: Node3D
var units3: Node3D
var plates_mi: MeshInstance3D
var zone_mi: MeshInstance3D
var hl_mm: MultiMeshInstance3D
var fog_mm: MultiMeshInstance3D
var pud_mm: MultiMeshInstance3D
var blob_mm: MultiMeshInstance3D
var gags3: WorldGags

var vs := Vector2(720, 1440)   # rozmiar ekranu (px)
var cam_pos := Vector3.ZERO
var cam_basis := Basis.IDENTITY
var focal := 1000.0
var base := Vector2.ZERO       # punkt ekranu środka planszy (pozycja węzła świata w GameFlow)
var _hl_dirty := false
var _blobs: Array = []         # Unit3D zarejestrowane (cienie i pierścienie)
var _fog_clear := {}           # klucz pola -> rozwianie 0..1 (tween)
var _kick_tw: Tween
var _zone_built := -1

func _init() -> void:
	super._init()
	# scena 2D (StreetStage, ZoneTape) nie jest potrzebna – rynek i taśma są w 3D
	for n in [stage, zone_tape]:
		remove_child(n)
		n.free()
	stage = null
	zone_tape = null
	vp = SubViewport.new()
	vp.name = "Vp3D"
	vp.own_world_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.size = Vector2i(720, 1440)
	vp.msaa_3d = Viewport.MSAA_2X if q() >= 1 else Viewport.MSAA_DISABLED
	vp.positional_shadow_atlas_size = 0
	add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("1d2350")
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	# jedno światło kierunkowe bez cieni – tylko dla malowanych postaci (painted_toon); rynek ma światło w shaderze
	# (toon_env, unshaded), więc kierunek = ten sam „zmierzch” co tam (sun_dir)
	var sun := DirectionalLight3D.new()
	sun.name = "Zmierzch"
	sun.basis = Basis.looking_at(-Vector3(-0.45, 0.8, 0.55).normalized(), Vector3.UP)
	sun.light_color = Color(1.0, 0.9, 0.82)
	sun.light_energy = 1.15
	sun.shadow_enabled = false
	vp.add_child(sun)
	root3 = Node3D.new()
	root3.name = "Swiat"
	vp.add_child(root3)
	world3 = WorldView.new()
	root3.add_child(world3)
	world3.build()
	cam = Camera3D.new()
	cam.keep_aspect = Camera3D.KEEP_WIDTH
	cam.fov = FOV_W
	cam.near = 0.5
	cam.far = 160.0
	cam.current = true
	vp.add_child(cam)
	plates_mi = MeshInstance3D.new(); plates_mi.name = "Plyty"
	plates_mi.material_override = WorldView.env_material()
	root3.add_child(plates_mi)
	zone_mi = MeshInstance3D.new(); zone_mi.name = "Tasma"
	zone_mi.material_override = WorldView.env_material()
	root3.add_child(zone_mi)
	pud_mm = _overlay("Kaluze", 0.012)
	hl_mm = _overlay("Podswietlenia", 0.02)
	fog_mm = _overlay("MglaPol", 0.05)
	blob_mm = _make_blobs()
	units3 = Node3D.new(); units3.name = "Postacie"
	root3.add_child(units3)
	gags3 = WorldGags.new()
	gags3.name = "Gagi3D"
	gags3.board = self
	root3.add_child(gags3)
	view = Sprite2D.new()
	view.name = "Widok3D"
	view.centered = false
	view.texture = vp.get_texture()
	view.show_behind_parent = true
	add_child(view)
	move_child(view, 0)
	move_child(vp, 0)
	set_process(true)

func _overlay(nm: String, lift: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _hex_flat_mesh()
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = nm
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(SH_OVER)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position.y = PLATE_H + lift
	root3.add_child(mi)
	return mi

func _make_blobs() -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var pm := PlaneMesh.new()
	pm.size = Vector2(2, 2)
	mm.mesh = pm
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = "Cienie"
	mi.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(SH_BLOB)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(mi)
	return mi

static func _hex_flat_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	for i in 6:
		var a0 := i * PI / 3.0; var a1 := (i + 1) * PI / 3.0
		v.append(Vector3.ZERO)
		v.append(Vector3(cos(a1), 0, sin(a1)))
		v.append(Vector3(cos(a0), 0, sin(a0)))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

# ——————————————————————————————————————— kamera i rzut
## Środek pola w świecie (wierzch płyty).
static func hex3(h) -> Vector3:
	var a := Eng.hx(h)
	if a.size() < 2:
		return Vector3.ZERO
	return Vector3(1.5 * R * a[0], PLATE_H, sqrt(3.0) * R * (a[1] + a[0] / 2.0))

## Punkt świata -> piksel ekranu (pełna rozdzielczość, przed zoomem/wstrząsem planszy).
func project(w: Vector3) -> Vector2:
	var d := w - cam_pos
	var z := -d.dot(cam_basis.z)
	if z < 0.01:
		z = 0.01
	return Vector2(vs.x * 0.5 + focal * d.dot(cam_basis.x) / z, vs.y * 0.5 - focal * d.dot(cam_basis.y) / z)

## Piksel ekranu -> punkt na płaszczyźnie y = plane_y.
func unproject(px: Vector2, plane_y := PLATE_H) -> Vector3:
	var dir := cam_basis.x * (px.x - vs.x * 0.5) / focal + cam_basis.y * (vs.y * 0.5 - px.y) / focal - cam_basis.z
	if absf(dir.y) < 1e-5:
		return Vector3.ZERO
	var t := (plane_y - cam_pos.y) / dir.y
	return cam_pos + dir * t

## Układ planszy (2D, względem środka) <-> świat.
func to_world(local: Vector2, plane_y := PLATE_H) -> Vector3:
	return unproject(local + base, plane_y)

func to_board(w: Vector3) -> Vector2:
	return project(w) - base

## Piksele na jednostkę świata w danym punkcie (poziomo) – do przeliczania wysokości skoku, rozmiarów.
## Wyrównanie perspektywy dla postaci: dalsze nieco większe (50%), żeby wszystkie były czytelne na małym ekranie.
func depth_comp(w: Vector3) -> float:
	var c := px_per_unit(Vector3(0, PLATE_H, 0))
	return lerpf(1.0, c / maxf(1.0, px_per_unit(w)), 0.5)

func px_per_unit(w: Vector3) -> float:
	return project(w + cam_basis.x * 0.5).distance_to(project(w - cam_basis.x * 0.5))

func _place_cam(target: Vector3, dist: float) -> void:
	var p := deg_to_rad(PITCH)
	var back := Vector3(0, sin(p), cos(p))
	cam_basis = Basis(Vector3(1, 0, 0), Vector3(0, cos(p), -sin(p)), back)
	cam_pos = target + back * dist
	focal = (vs.x * 0.5) / tan(deg_to_rad(FOV_W) * 0.5)

## Prostokąt ekranu zajmowany przez planszę (płyty + głowy postaci w górnym rzędzie).
func _board_bounds() -> Rect2:
	var r := Rect2(project(Vector3.ZERO), Vector2.ZERO)
	for h in cells:
		var c := hex3(h)
		for i in 6:
			var a := i * PI / 3.0
			r = r.expand(project(c + Vector3(cos(a), 0, sin(a)) * R))
			r = r.expand(project(c + Vector3(cos(a), -PLATE_H, sin(a)) * R))
		r = r.expand(project(c + Vector3(0, 2.15, 0)))
	return r

func fit_screen(radius: int, p_vs: Vector2, top: float, bottom: float) -> Vector2:
	br = radius
	cells = Eng.board(br)
	vs = p_vs
	var y0 := top + 30.0
	var y1 := vs.y - bottom - 6.0
	var xm := 10.0
	# szukanie odległości kamery i przesunięcia celu: plansza jak największa, wyśrodkowana w pasie [y0, y1]
	var tz := 0.0
	var lo := 8.0; var hi := 60.0
	var dist := 20.0
	for it in 28:
		dist = (lo + hi) * 0.5
		for k in 6:
			_place_cam(Vector3(0, 0, tz), dist)
			var bb := _board_bounds()
			# zapas w pionie: więcej nad planszą byłoby pustym brukiem pod nią – środek w 56% pasa (bliżej panelu)
			var slack := maxf(0.0, (y1 - y0) - bb.size.y)
			var err := bb.position.y - (y0 + slack * 0.62)
			tz += err / maxf(1.0, px_per_unit(Vector3(0, 0, tz))) * 0.9
		_place_cam(Vector3(0, 0, tz), dist)
		var b2 := _board_bounds()
		var fits := b2.size.y <= (y1 - y0) and b2.position.x >= xm and b2.end.x <= vs.x - xm
		if fits:
			hi = dist
		else:
			lo = dist
	_place_cam(Vector3(0, 0, tz), hi)
	base = project(Vector3(0, PLATE_H, 0))
	s = px_per_unit(Vector3(0, PLATE_H, 0)) * R
	view_rect = Rect2(-base, vs)
	hud_y = top - 14.0 - base.y
	cam.transform = Transform3D(cam_basis, cam_pos)
	var k := 0.75 if q() == 0 else 1.0
	vp.size = Vector2i(int(vs.x * k), int(vs.y * k))
	view.position = -base
	view.scale = Vector2.ONE / k
	WorldView.set_board_radius(float(br) * 1.5 + 1.2)
	world3.set_mist_ring(float(br) * 1.5 + 1.0, 18 if q() == 0 else 26)
	_rebuild()
	return base

func setup(radius: int, width: float, height: float) -> void:
	fit_screen(radius, Vector2(720, 1440), 200.0, 1440.0 - 200.0 - height)
	if width < 0:
		pass

func _rebuild() -> void:
	_build_plates()
	_build_zone()
	_hl_dirty = true
	_update_fog()
	_hl_layer.queue_redraw()
	_pud_layer.queue_redraw()

# ——————————————————————————————————————— API BoardView
func pos_of(h) -> Vector2:
	if Eng.hx(h).size() < 2:
		return Vector2.ZERO
	return project(hex3(h)) - base

func hex_at(local: Vector2) -> Array:
	var w := to_world(local)
	var qf := 2.0 / 3.0 * w.x / R
	var rf := (-1.0 / 3.0 * w.x + sqrt(3.0) / 3.0 * w.z) / R
	var h := _round(qf, rf)
	return h if Eng.hlen(h) <= br else []

## Obrys pola na ekranie (efekty 2D: błysk pola, odsłonięcie mgły) – rzut narożników heksa 3D.
func hex_poly(c: Vector2, k := 1.0, dy := 0.0) -> PackedVector2Array:
	var w := to_world(c)
	var p := PackedVector2Array()
	for i in 6:
		var a := i * PI / 3.0
		p.append(to_board(w + Vector3(cos(a), 0, sin(a)) * R * k) + Vector2(0, dy))
	return p

func half_h() -> float:
	return s * 0.866 * sin(deg_to_rad(PITCH))

func set_fog(on: bool) -> void:
	if on != fog:
		fog = on
		_update_fog()

func set_zone(z: int) -> void:
	if z == zone:
		return
	var old := mini(zone, br)
	zone = z
	var shrink := mini(z, br) < old
	if shrink and is_inside_tree() and gags3:
		gags3.on_zone(old, mini(z, br))
		# taśma przesuwa się po wjeździe strażnika
		get_tree().create_timer(1.3, false).timeout.connect(func(): _build_plates(); _build_zone())
	else:
		_build_plates()
		_build_zone()

func on_event(e: Dictionary) -> void:
	if gags3:
		gags3.on_event(e)

func on_game_end() -> void:
	if gags3:
		gags3.on_game_end()

func clear_hl() -> void:
	if _hl.is_empty():
		return
	super.clear_hl()
	_hl_dirty = true

func set_hl(h, col: Color, txt := "", ring := false, fill := -1.0) -> void:
	super.set_hl(h, col, txt, ring, fill)
	_hl_dirty = true

func set_puddles(list: Array) -> void:
	super.set_puddles(list)
	var mm := pud_mm.multimesh
	mm.instance_count = list.size()
	for i in list.size():
		var p: Dictionary = list[i]
		var c := hex3(p.h)
		var k := 0.95 if p.active else 0.6
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 1.7).scaled(Vector3.ONE * k), Vector3(c.x, 0, c.z)))
		mm.set_instance_color(i, Color(HoboTheme.POISON, 0.95 if p.active else 0.55))
		mm.set_instance_custom_data(i, Color(3, float(i) * 3.1, 0, 0))

func _process(_d: float) -> void:
	if _hl_dirty:
		_hl_dirty = false
		_update_hl()
	_update_blobs()

func _update_hl() -> void:
	var mm := hl_mm.multimesh
	mm.instance_count = _hl.size()
	var i := 0
	for k in _hl:
		var e: Dictionary = _hl[k]
		var c := hex3(e.h)
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c.x, 0, c.z)))
		mm.set_instance_color(i, e.col)
		mm.set_instance_custom_data(i, Color(1.0 if e.ring else 0.0, float(i) * 0.7, 0, maxf(0.0, float(e.get("fill", -1.0)))))
		i += 1

# ——————————————————————————————————————— mgła pól (tryb MGŁA)
func _update_fog() -> void:
	var mm := fog_mm.multimesh
	if not fog:
		mm.instance_count = 0
		return
	mm.instance_count = cells.size()
	for i in cells.size():
		var c := hex3(cells[i])
		mm.set_instance_transform(i, Transform3D(Basis(), Vector3(c.x, 0, c.z)))
		mm.set_instance_color(i, Color(0.42, 0.45, 0.58, 0.85))
		mm.set_instance_custom_data(i, Color(2, float(i) * 1.37, _fog_clear.get(Eng.key(cells[i]), 0.0), 0))

## Odsłonięcie pola: mgła rozwiewa się od środka i po chwili wraca (FxLayer.reveal → tu).
func fog_reveal(h, dur := 0.9) -> void:
	if not fog:
		return
	var k := Eng.key(h)
	var idx := -1
	for i in cells.size():
		if Eng.key(cells[i]) == k:
			idx = i
			break
	if idx < 0:
		return
	var tw := create_tween()
	tw.tween_method(func(v: float): _set_fog_clear(idx, k, v), 0.0, 1.0, dur * 0.35).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tw.tween_interval(dur * 0.9)
	tw.tween_method(func(v: float): _set_fog_clear(idx, k, v), 1.0, 0.0, dur * 0.8).set_ease(Tween.EASE_IN_OUT)

func _set_fog_clear(idx: int, k: String, v: float) -> void:
	_fog_clear[k] = v
	var mm := fog_mm.multimesh
	if idx < mm.instance_count:
		var cd := mm.get_instance_custom_data(idx)
		mm.set_instance_custom_data(idx, Color(cd.r, cd.g, v, 0))

# ——————————————————————————————————————— płyty i taśma strefy
func _build_plates() -> void:
	var b := WorldMesh.new()
	b.lights = []
	for l in (world3.anchors.get("latarnie", []) as Array):
		b.lights.append([l, 6.5, 0.9])
	b.outline = 0.03
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var tones := [Color("ddd2bb"), Color("d2c6ad"), Color("e6dcc6")]
	# podest pod planszą (ciemniejszy kamień) + opaska z granitu: pierścień heksów tuż za planszą, niższy i chłodniejszy –
	# plansza czyta się jak wyróżniony fragment rynku na podeście, a nie naklejka na bruku
	for h in cells:
		var c := hex3(h)
		_hex_prism(b, Vector3(c.x, 0.0, c.z), R * 1.0, 0.1, Color("6f6659"), Color("7d7466"))
	for h in cells:
		# opaska: granitowe heksy większe o ~15% pod każdym polem – na zewnątrz zostaje wąski krawężnik wzdłuż obrysu planszy
		var c := hex3(h)
		_hex_prism(b, Vector3(c.x, 0.0, c.z), R * 1.16, 0.07, Color("5d6068"), Color("7a7d85"))
	for h in cells:
		var c := hex3(h)
		var out := Eng.hlen(h) > zone
		var t: Color = tones[posmod(h[0] - h[1], 3)]
		var n := rng.randf_range(-0.03, 0.03)
		t = Color(t.r + n, t.g + n, t.b + n)
		if out:
			t = t.lerp(Color("c46a58"), 0.55)
		# płyta: bok ciemniejszy, wierzch z fazą (mniejszy heks wyżej)
		_hex_prism(b, Vector3(c.x, 0.0, c.z), R * 0.94, PLATE_H - 0.04, t.darkened(0.3), t.darkened(0.05))
		var ol := b.outline
		b.outline = 0.0
		_hex_prism(b, Vector3(c.x, PLATE_H - 0.04, c.z), R * 0.86, 0.04, t.darkened(0.05), t)
		b.outline = ol
		# rysa/łata na niektórych płytach
		if rng.randf() < 0.3:
			b.outline = 0.0
			b.flat(Vector3(c.x + rng.randf_range(-0.3, 0.3), PLATE_H + 0.003, c.z + rng.randf_range(-0.3, 0.3)), rng.randf_range(0.2, 0.45), 0.05, t.darkened(0.25), rng.randf() * PI)
			b.outline = ol
	plates_mi.mesh = b.commit()

func _hex_prism(b: WorldMesh, c: Vector3, r: float, h: float, side: Color, top: Color) -> void:
	b.cyl(c, r, h, side, 6, top)

func _build_zone() -> void:
	var z := mini(zone, br)
	if z == _zone_built and zone_mi.mesh != null:
		return
	_zone_built = z
	var b := WorldMesh.new()
	b.outline = 0.025
	if z >= br:
		zone_mi.mesh = b.commit()
		return
	# taśma biało-czerwona na słupkach wzdłuż granicy strefy (krawędzie między polami w strefie i poza nią)
	var inside := {}
	for h in cells:
		if Eng.hlen(h) <= z:
			inside[Eng.key(h)] = true
	var posts := {}
	for h in cells:
		if not inside.has(Eng.key(h)):
			continue
		var c := hex3(h)
		for d in 6:
			var nb := [h[0] + Eng.DIRS[d][0], h[1] + Eng.DIRS[d][1]]
			if inside.has(Eng.key(nb)):
				continue
			var cn := hex3(nb)
			var mid := (c + cn) * 0.5
			var dirv := (cn - c).normalized()
			var side := Vector3(-dirv.z, 0, dirv.x)
			var e0 := mid + side * R * 0.5
			var e1 := mid - side * R * 0.5
			for e in [e0, e1]:
				var pk := "%d,%d" % [roundi(e.x * 10), roundi(e.z * 10)]
				posts[pk] = e
			_tape(b, e0 + Vector3(0, 0.55, 0), e1 + Vector3(0, 0.55, 0))
	for pk in posts:
		var p: Vector3 = posts[pk]
		b.cyl(Vector3(p.x, PLATE_H, p.z), 0.05, 0.7, Color("e9e2d2"), 5)
		b.cyl(Vector3(p.x, PLATE_H + 0.3, p.z), 0.055, 0.12, Color("d23b2f"), 5, Color(0, 0, 0, -1), 0.0)
	zone_mi.mesh = b.commit()

func _tape(b: WorldMesh, a: Vector3, c: Vector3) -> void:
	var n := 4
	for i in n:
		var p0 := a.lerp(c, float(i) / n)
		var p1 := a.lerp(c, float(i + 1) / n)
		var sag := 0.06
		p0.y -= sin(PI * float(i) / n) * sag
		p1.y -= sin(PI * float(i + 1) / n) * sag
		var col := Color("d8342b") if i % 2 == 0 else Color("f4efe4")
		var up := Vector3(0, 0.07, 0)
		var dirv := (p1 - p0).normalized()
		var nrm := Vector3(-dirv.z, 0, dirv.x)
		b._begin((p0 + p1) * 0.5 - nrm, 1)
		b.quad(p0 + up, p1 + up, p1 - up, p0 - up, col)
		b._end()
		b._begin((p0 + p1) * 0.5 + nrm, 1)
		b.quad(p0 + up, p1 + up, p1 - up, p0 - up, col.darkened(0.15))
		b._end()

# ——————————————————————————————————————— rysowanie 2D: tylko napisy na polach (wypełnienia są w 3D)
func _draw() -> void:
	pass

func _draw_puddles(_ci: Node2D) -> void:
	pass

func _draw_hl(ci: Node2D) -> void:
	HoboTheme.fonts()
	for k in _hl:
		var e: Dictionary = _hl[k]
		if e.txt == "":
			continue
		# plakietka nieco poniżej środka pola – stopy postaci zostają widoczne nad nią
		BoardView.draw_tag(ci, pos_of(e.h) + Vector2(0, s * 0.22), e.txt, e.col, s)

func top_edge_at(x0: float, x1: float) -> float:
	var best := INF
	for h in cells:
		var c := pos_of(h)
		if c.x + s >= x0 and c.x - s <= x1:
			best = minf(best, c.y - half_h())
	return best

func bottom_edge_at(x0: float, x1: float) -> float:
	var best := -INF
	for h in cells:
		var c := pos_of(h)
		if c.x + s >= x0 and c.x - s <= x1:
			best = maxf(best, c.y + half_h())
	return best

# ——————————————————————————————————————— postacie: cienie i pierścienie (1 draw call)
func register_unit(u: Node) -> void:
	if not _blobs.has(u):
		_blobs.append(u)

func unregister_unit(u: Node) -> void:
	_blobs.erase(u)

func _update_blobs() -> void:
	var mm := blob_mm.multimesh
	var live := []
	for u in _blobs:
		if is_instance_valid(u) and u.blob_visible():
			live.append(u)
	if mm.instance_count != live.size():
		mm.instance_count = live.size()
	for i in live.size():
		var u = live[i]
		var info: Array = u.blob_info()     # [Vector3 ziemia, skala, siła cienia, kolor pierścienia, krycie pierścienia]
		var p: Vector3 = info[0]
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * float(info[1])), p + Vector3(0, 0.015, 0)))
		mm.set_instance_color(i, info[3])
		mm.set_instance_custom_data(i, Color(info[2], info[4], 0, 0))

# ——————————————————————————————————————— kamera: zoom na akcję
## Lekki „najazd” na punkt planszy (układ 2D planszy): skala całej planszy wokół punktu, potem powrót.
func kick(p: Vector2, amount := 0.05, hold := 0.25) -> void:
	if FxLayer.reduced or not is_inside_tree():
		return
	if _kick_tw and _kick_tw.is_valid():
		_kick_tw.kill()
	var k := 1.0 + amount
	# punkt p ma zostać w miejscu częściowo (najazd w jego stronę o 40%)
	var target_pos := -p * (k - 1.0) * 0.6
	_kick_tw = create_tween()
	_kick_tw.tween_property(self, "scale", Vector2(k, k), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_kick_tw.parallel().tween_property(self, "position", target_pos, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_kick_tw.tween_interval(hold)
	_kick_tw.tween_property(self, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_kick_tw.parallel().tween_property(self, "position", Vector2.ZERO, 0.55).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func reset_kick() -> void:
	if _kick_tw and _kick_tw.is_valid():
		_kick_tw.kill()
	scale = Vector2.ONE
	position = Vector2.ZERO

## Stan renderu (pomiar wydajności).
func render_stats() -> Dictionary:
	var rid := vp.get_viewport_rid()
	return {
		"draw_calls": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_DRAW_CALLS_IN_FRAME),
		"objects": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_OBJECTS_IN_FRAME),
		"tris": RenderingServer.viewport_get_render_info(rid, RenderingServer.VIEWPORT_RENDER_INFO_TYPE_VISIBLE, RenderingServer.VIEWPORT_RENDER_INFO_PRIMITIVES_IN_FRAME),
	}
