class_name WorldView
extends Node3D
## Scena 3D rynku (styl 3: toon): statyczna geometria z WorldRynek (wypieczona w assets/world3d/rynek.res albo
## budowana w locie), fałszywe światła (billboardy addytywne), mgła na brzegach, szyld pubu, niebo.
## Budżet: rynek = 2 draw calle (świat + bruk) + 1 (światła) + 1 (mgła) + 2 (napisy).

const BAKED := "res://assets/world3d/rynek.res"
const SH_ENV := "res://ui/three/toon_env.gdshader"
const SH_GLOW := "res://assets/world3d/glow.gdshader"
const SH_MIST := "res://assets/world3d/mist.gdshader"
const FONT := "res://assets/fx/Bangers-Regular.ttf"

static var _mat_env: ShaderMaterial
static var _mat_ground: ShaderMaterial
static var _cache := {}

var data := {}
var anchors := {}
var glow_mm: MultiMeshInstance3D
var mist_mm: MultiMeshInstance3D
var neon: Label3D
var sign_lbl: Label3D
var neon_glow := -1
var _glow_base: Array = []        # [Color] bazowe kolory instancji (gagi: migotanie latarni)

static func env_material() -> ShaderMaterial:
	if _mat_env == null:
		_mat_env = ShaderMaterial.new()
		_mat_env.shader = load(SH_ENV)
	return _mat_env

static func ground_material() -> ShaderMaterial:
	if _mat_ground == null:
		_mat_ground = ShaderMaterial.new()
		_mat_ground.shader = load(SH_ENV)
		_mat_ground.set_shader_parameter("cobble", _cobble_tex())
		_mat_ground.set_shader_parameter("cobble_k", 0.75)
	return _mat_ground

## Ustawienia wspólne dla wszystkich materiałów toon (mgła wokół planszy o promieniu r).
static func set_board_radius(r: float) -> void:
	for m in [env_material(), ground_material()]:
		m.set_shader_parameter("board_r", r)
		m.set_shader_parameter("fog_r0", r + 3.5)

## Tekstura bruku 128 px (kocie łby): generowana raz, w pamięci (bez pliku).
static func _cobble_tex() -> Texture2D:
	if _cache.has("cobble"):
		return _cache.cobble
	var n := 128
	var img := Image.create(n, n, true, Image.FORMAT_L8)
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	# komórki Woronoja na siatce 8×8 (zawijane) – kamień jasny w środku, ciemna fuga
	var cells := 8
	var pts := []
	for y in cells:
		for x in cells:
			pts.append(Vector2(x + rng.randf_range(0.2, 0.8), y + rng.randf_range(0.2, 0.8)) * (float(n) / cells))
	var shade := []
	for i in pts.size():
		shade.append(rng.randf_range(0.8, 0.97))
	for y in n:
		for x in n:
			var p := Vector2(x, y)
			var d1 := 1e9; var d2 := 1e9; var id := 0
			var cx := int(x * cells / n); var cy := int(y * cells / n)
			for oy in range(-1, 2):
				for ox in range(-1, 2):
					var gx := posmod(cx + ox, cells); var gy := posmod(cy + oy, cells)
					var q: Vector2 = pts[gy * cells + gx] + Vector2(float((cx + ox) - gx) * n / cells, float((cy + oy) - gy) * n / cells)
					var d := p.distance_to(q)
					if d < d1:
						d2 = d1; d1 = d; id = gy * cells + gx
					elif d < d2:
						d2 = d
			var edge := clampf((d2 - d1) / 3.0, 0.0, 1.0)
			var v: float = shade[id] * (0.62 + 0.38 * edge) * (1.0 - 0.12 * clampf(d1 / 9.0, 0.0, 1.0))
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_cache.cobble = t
	return t

static func load_data() -> Dictionary:
	if _cache.has("data"):
		return _cache.data
	var d := {}
	if ResourceLoader.exists(BAKED):
		var res = load(BAKED)
		if res is WorldBaked:
			d = {"world": res.world, "ground": res.ground, "glows": res.glows, "anchors": res.anchors, "tris": res.tris}
	if d.is_empty():
		d = WorldRynek.new().build()
	_cache.data = d
	return d

func build() -> void:
	data = load_data()
	anchors = data.anchors
	var mi := MeshInstance3D.new()
	mi.name = "Rynek"
	mi.mesh = data.world
	mi.material_override = env_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var gi := MeshInstance3D.new()
	gi.name = "Bruk"
	gi.mesh = data.ground
	gi.material_override = ground_material()
	gi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gi)
	_build_glows()
	_build_mist()
	_build_signs()

func _build_glows() -> void:
	var gl: Array = data.glows
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = gl.size()
	for i in gl.size():
		var e: Array = gl[i]
		var s: float = absf(e[1])
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), e[0]))
		mm.set_instance_color(i, e[2])
		_glow_base.append(e[2])
		mm.set_instance_custom_data(i, Color(1.0 if e[1] < 0 else 0.0, randf(), 0.0, 0.0))
	glow_mm = MultiMeshInstance3D.new()
	glow_mm.name = "Swiatla"
	glow_mm.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(SH_GLOW)
	glow_mm.material_override = m
	glow_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(glow_mm)

## Indeksy instancji świateł latarni (gagi: migotanie / zgaszenie).
func lamp_glow_ids(i: int) -> Array:
	# każda latarnia dodaje 2 instancje (klosz, plama na ziemi) – w kolejności _plan_lamps
	var out := []
	var gl: Array = data.glows
	var lamps: Array = anchors.get("latarnie", [])
	if i < 0 or i >= lamps.size():
		return out
	var lp: Vector3 = lamps[i]
	for k in gl.size():
		var p: Vector3 = gl[k][0]
		if Vector2(p.x, p.z).distance_to(Vector2(lp.x, lp.z)) < 0.05:
			out.append(k)
	return out

func set_glow(k: int, mul: float, flicker := 0.0) -> void:
	if glow_mm == null or k < 0 or k >= _glow_base.size():
		return
	var c: Color = _glow_base[k]
	glow_mm.multimesh.set_instance_color(k, Color(c.r, c.g, c.b, c.a * mul))
	var cd := glow_mm.multimesh.get_instance_custom_data(k)
	glow_mm.multimesh.set_instance_custom_data(k, Color(cd.r, cd.g, flicker, 0))

## Kłęby mgły wokół planszy (promień ustawia Board3D – set_mist_ring).
func _build_mist() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	mm.mesh = q
	mm.instance_count = 0
	mist_mm = MultiMeshInstance3D.new()
	mist_mm.name = "Mgla"
	mist_mm.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = load(SH_MIST)
	mist_mm.material_override = m
	mist_mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mist_mm)

## Pierścień mgły tuż za brzegiem planszy (nie zasłania pól; z przodu niżej i rzadziej – nie zakrywa postaci).
func set_mist_ring(r: float, n := 22, density := 1.0) -> void:
	var mm := mist_mm.multimesh
	mm.instance_count = n
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in n:
		var a := TAU * (float(i) + rng.randf_range(-0.3, 0.3)) / n
		var front := sin(a) > 0.35        # strona kamery (+z)
		var rr := r + rng.randf_range(1.2, 3.2) + (1.2 if front else 0.0)
		var p := Vector3(cos(a) * rr * 1.05, rng.randf_range(0.35, 0.8) * (0.6 if front else 1.0), sin(a) * rr)
		var s := rng.randf_range(2.6, 4.2) * (0.75 if front else 1.0)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), p))
		var al := rng.randf_range(0.28, 0.45) * density * (0.6 if front else 1.0)
		mm.set_instance_color(i, Color(0.80, 0.82, 0.92, al))
		mm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.12, 0.3), 0, 0))

func _build_signs() -> void:
	var font: Font = load(FONT) if ResourceLoader.exists(FONT) else null
	var p: Vector3 = anchors.get("pub_szyld", Vector3(2.0, 2.0, -12.0))
	sign_lbl = Label3D.new()
	sign_lbl.name = "SzyldPub"
	sign_lbl.text = "POD KUFLEM"
	if font:
		sign_lbl.font = font
	sign_lbl.font_size = 96
	sign_lbl.pixel_size = 0.0058
	sign_lbl.modulate = Color("ffd27e")
	sign_lbl.outline_modulate = Color("2b1b10")
	sign_lbl.outline_size = 18
	sign_lbl.shaded = false
	sign_lbl.double_sided = false
	sign_lbl.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	var pn: Vector3 = anchors.get("pub_n", Vector3(0, 0, 1))
	var yaw := atan2(pn.x, pn.z)
	sign_lbl.position = p + pn * 0.03
	sign_lbl.rotation = Vector3(0, yaw, 0)
	add_child(sign_lbl)
	# neon nad drzwiami (różowy, mruga – gagi zmieniają napis przy KO)
	neon = Label3D.new()
	neon.name = "Neon"
	neon.text = "OTWARTE"
	if font:
		neon.font = font
	neon.font_size = 64
	neon.pixel_size = 0.0052
	neon.modulate = Color(1.0, 0.45, 0.8)
	neon.outline_modulate = Color(0.5, 0.05, 0.35)
	neon.outline_size = 12
	neon.shaded = false
	neon.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	neon.position = anchors.get("pub_okno", p) + pn * 0.05
	neon.rotation = Vector3(0, yaw, 0)
	add_child(neon)
	neon_glow = glow_add(neon.position + pn * 0.3, 2.2, Color(1.0, 0.35, 0.75, 0.45))

## Dodatkowe światło (po zbudowaniu) – np. neon. Zwraca indeks instancji.
func glow_add(p: Vector3, s: float, c: Color) -> int:
	var mm := glow_mm.multimesh
	var n := mm.instance_count
	var keep := []
	for i in n:
		keep.append([mm.get_instance_transform(i), mm.get_instance_color(i), mm.get_instance_custom_data(i)])
	mm.instance_count = n + 1
	for i in n:
		mm.set_instance_transform(i, keep[i][0]); mm.set_instance_color(i, keep[i][1]); mm.set_instance_custom_data(i, keep[i][2])
	mm.set_instance_transform(n, Transform3D(Basis().scaled(Vector3.ONE * s), p))
	mm.set_instance_color(n, c)
	mm.set_instance_custom_data(n, Color(0, randf(), 0.15, 0))
	_glow_base.append(c)
	return n

## Przesunięcie światła (np. kogut strażnika jedzie z nim).
func glow_move(k: int, p: Vector3, s := -1.0) -> void:
	if glow_mm == null or k < 0 or k >= glow_mm.multimesh.instance_count:
		return
	var t := glow_mm.multimesh.get_instance_transform(k)
	var sc := t.basis.get_scale().x if s < 0.0 else s
	glow_mm.multimesh.set_instance_transform(k, Transform3D(Basis().scaled(Vector3.ONE * sc), p))
