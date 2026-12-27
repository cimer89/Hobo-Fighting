class_name WorldGags
extends Node3D
## Gagi rynku w 3D (wg docs/art/MAPA_STAROWKA.md) – wyłącznie dekoracja, nic tu nie wstrzymuje odtwarzania rundy.
## Inscenizacja jak w StreetGags: najwyżej JEDEN duży gag naraz, odnowienie ≥ 8 s, przerwa ≥ 2,5 s; małe akcenty
## (neon, latarnia, mandat, Zzz) nie blokują. Tryb Mgła: gagi zależne od pozycji tylko dla zdarzeń i tak ujawnianych.
## Elementy: gołębie (MultiMesh, 1 DC), babcia w oknie (okiennice + babcia, kapeć), kot w koszu, śpioch na ławce,
## barman w drzwiach pubu, kufel na stoliku, strażnik miejski na hulajnodze z kogutem, para ze studzienki,
## migotanie latarni, neon pubu. Dymki i napisy – 2D nad obrazem (pozycja z rzutu kamery).
## Głosy (ElevenLabs): babcia_*, straznik_mandat, spioch_*, barman_kolejka; efekty: sfx_* (Sfx, manifesty w assets/audio).
## Ruch wg 12 zasad: zapowiedź → akcja z rozciągnięciem → zgniecenie przy lądowaniu → wygaszenie.

const CD := 8.0
const GAP := 2.5
const SKIN := Color("f0c6a0")
const SOFT := "res://assets/fx/soft.png"

var board: Board3D
var _time := 0.0
var _busy_until := 0.0
var _ready_at := {}
var _round := 0
var _resets: Array = []
var _rng := RandomNumberGenerator.new()
var last_gag := ""
var _first_hit := true

var A := {}                                  # punkty zaczepienia z WorldRynek
var _pigeons: MultiMeshInstance3D
var _pg: Array = []                          # [{home, pos, yaw, st, t, from, to, ph}]
var _gran: Node3D
var _shutter_l: Node3D
var _shutter_r: Node3D
var _cat: Node3D
var _lid: Node3D
var _sleeper: Node3D
var _paper: Node3D
var _barman: Node3D
var _mug: Node3D
var _guard: Node3D
var _beacon := [-1, -1]
var _steam: CPUParticles3D
var _zzz_t := 0.0
var _neon_t := 3.0
var _neon_hold := 0.0
var _guard_on := false
var grandma_busy := false

func _ready() -> void:
	_rng.randomize()
	if board == null or board.world3 == null:
		return
	A = board.world3.anchors
	_build_pigeons()
	_build_grandma()
	_build_cat()
	_build_sleeper()
	_build_barman()
	_build_guard()
	_build_steam()
	if StreetGags.enabled:
		Sfx.ambient("amb_starowka")
		Sfx.loop_start("chrapanie", "sfx_chrapanie", 0.18)

func _exit_tree() -> void:
	Sfx.ambient("")
	Sfx.loop_stop("chrapanie")
	Sfx.loop_stop("kogut")

func _fog() -> bool:
	return board.fog

func _fast() -> bool:
	return Engine.time_scale > 2.5 and not StreetGags.force

func _try(name: String, dur: float, prio := false) -> bool:
	if not StreetGags.enabled or _fast():
		return false
	if _time < float(_ready_at.get(name, 0.0)):
		return false
	if _time < _busy_until and not prio:
		return false
	_busy_until = _time + dur + GAP
	_ready_at[name] = _time + CD + dur
	last_gag = name
	return true

func _small(name: String, cd := 3.0) -> bool:
	if not StreetGags.enabled or _fast() or _time < float(_ready_at.get(name, 0.0)):
		return false
	_ready_at[name] = _time + cd
	return true

func _sfx(n: String, vol := 0.5) -> void:
	if StreetGags.enabled and not _fast():
		Sfx.play(n, vol)

func _voice(n: String, vol := 0.75) -> void:
	if StreetGags.enabled and not _fast():
		Sfx.voice(n, vol)

func _delay(t: float, f: Callable) -> void:
	get_tree().create_timer(t, false).timeout.connect(f)

# ——————————————————————————————————————— budowa figur (toon, 1 materiał – jak rynek)
func _mesh_node(b: WorldMesh, nm: String, parent: Node3D = self) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = nm
	mi.mesh = b.commit()
	mi.material_override = WorldView.env_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi

func _wm() -> WorldMesh:
	var b := WorldMesh.new()
	b.outline = 0.022
	b.bake = false
	return b

## Postać tła (niska, krępa): kurtka, spodnie, głowa, czapka – w układzie lokalnym, stopy w (0,0,0), front +z.
func _person(b: WorldMesh, coat: Color, pants: Color, hat: Color, h := 1.35) -> void:
	var k := h / 1.35
	b.box(Vector3(-0.11, 0.22, 0) * k, Vector3(0.16, 0.44, 0.18) * k, pants)
	b.box(Vector3(0.11, 0.22, 0) * k, Vector3(0.16, 0.44, 0.18) * k, pants)
	b.box(Vector3(0, 0.68, 0) * k, Vector3(0.48, 0.5, 0.3) * k, coat)
	b.box(Vector3(-0.3, 0.68, 0.02) * k, Vector3(0.13, 0.44, 0.15) * k, coat.darkened(0.1))
	b.box(Vector3(0.3, 0.68, 0.02) * k, Vector3(0.13, 0.44, 0.15) * k, coat.darkened(0.1))
	b.cyl(Vector3(0, 0.93, 0) * k, 0.17 * k, 0.32 * k, SKIN, 8)
	b.box(Vector3(0, 1.0, 0.17) * k, Vector3(0.06, 0.06, 0.04) * k, SKIN.darkened(0.15), 0.0, Color(0, 0, 0, -1), 0.0)
	b.cyl(Vector3(0, 1.22, 0) * k, 0.2 * k, 0.1 * k, hat, 8)

func _build_pigeons() -> void:
	var b := _wm()
	b.outline = 0.012
	var c := Color("8b90a6")
	b.box(Vector3(0, 0.12, 0), Vector3(0.16, 0.14, 0.28), c)
	b.box(Vector3(0, 0.2, 0.15), Vector3(0.1, 0.11, 0.11), Color("6f7590"))
	b.box(Vector3(0, 0.19, 0.22), Vector3(0.035, 0.03, 0.05), Color("e0a040"), 0.0, Color(0, 0, 0, -1), 0.0)
	b.box(Vector3(0, 0.13, -0.18), Vector3(0.12, 0.04, 0.12), Color("5d6278"))
	b.box(Vector3(0.09, 0.13, -0.02), Vector3(0.03, 0.08, 0.18), Color("a6abc0"), 0.0, Color(0, 0, 0, -1), 0.0)
	b.box(Vector3(-0.09, 0.13, -0.02), Vector3(0.03, 0.08, 0.18), Color("a6abc0"), 0.0, Color(0, 0, 0, -1), 0.0)
	b.box(Vector3(0, 0.03, 0.02), Vector3(0.08, 0.06, 0.03), Color("d06a50"), 0.0, Color(0, 0, 0, -1), 0.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = b.commit()
	var home: Vector3 = A.get("golebie", Vector3(-2, 0, -7))
	var n := 5
	mm.instance_count = n
	for i in n:
		var p := home + Vector3(_rng.randf_range(-1.4, 1.4), 0, _rng.randf_range(-0.6, 0.6))
		_pg.append({"home": p, "pos": p, "yaw": _rng.randf() * TAU, "st": "peck", "t": _rng.randf() * 3.0, "ph": _rng.randf() * TAU,
			"from": p, "to": p, "dur": 1.0})
	_pigeons = MultiMeshInstance3D.new()
	_pigeons.name = "Golebie"
	_pigeons.multimesh = mm
	_pigeons.material_override = WorldView.env_material()
	_pigeons.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_pigeons)

func _build_grandma() -> void:
	var w: Vector3 = A.get("babcia_okno", Vector3(-2.75, 3.5, -12.3))
	var n: Vector3 = A.get("babcia_n", Vector3(0, 0, 1))
	var yaw := atan2(n.x, n.z)
	var holder := Node3D.new()
	holder.name = "OknoBabci"
	holder.position = w
	holder.rotation.y = yaw
	add_child(holder)
	# okiennice na zawiasach (zamknięte zasłaniają okno)
	for side in [-1, 1]:
		var piv := Node3D.new()
		piv.position = Vector3(side * 0.38, 0, 0.1)
		holder.add_child(piv)
		var b := _wm()
		b.box(Vector3(-side * 0.19, 0, 0), Vector3(0.37, 0.98, 0.06), Color("4f7a52"))
		b.box(Vector3(-side * 0.19, 0.2, 0.035), Vector3(0.26, 0.05, 0.02), Color("3b5c3e"), 0.0, Color(0, 0, 0, -1), 0.0)
		b.box(Vector3(-side * 0.19, -0.2, 0.035), Vector3(0.26, 0.05, 0.02), Color("3b5c3e"), 0.0, Color(0, 0, 0, -1), 0.0)
		_mesh_node(b, "Okiennica", piv)
		if side < 0:
			_shutter_l = piv
		else:
			_shutter_r = piv
	# babcia (górna połowa) – schowana w oknie
	_gran = Node3D.new()
	_gran.name = "Babcia"
	_gran.position = Vector3(0, -0.5, -0.5)
	holder.add_child(_gran)
	var g := _wm()
	g.box(Vector3(0, 0.0, 0), Vector3(0.5, 0.5, 0.3), Color("8a4f8c"))
	g.cyl(Vector3(0, 0.25, 0), 0.17, 0.3, SKIN, 8)
	g.pyramid(Vector3(0, 0.42, 0), 0.44, 0.42, 0.26, Color("d0453c"), 0.0, -1.0, 6)
	g.box(Vector3(0, 0.36, 0.16), Vector3(0.22, 0.05, 0.03), Color("f4efe4"), 0.0, Color(0, 0, 0, -1), 0.0)
	g.box(Vector3(0.0, 0.33, 0.17), Vector3(0.18, 0.05, 0.02), Color("2b2b33"), 0.0, Color(0, 0, 0, -1), 0.0)   # okulary
	g.box(Vector3(0.32, 0.25, 0.08), Vector3(0.12, 0.42, 0.12), Color("8a4f8c"), 0.3)
	g.box(Vector3(0.38, 0.5, 0.1), Vector3(0.16, 0.08, 0.26), Color("c8373a"))     # kapeć w ręce
	_mesh_node(g, "BabciaMesh", _gran)
	_gran.visible = false

func _build_cat() -> void:
	var p: Vector3 = A.get("kosz", Vector3(7, 0.95, 1))
	_cat = Node3D.new()
	_cat.name = "Kot"
	_cat.position = p + Vector3(0, -0.35, 0)
	add_child(_cat)
	var b := _wm()
	b.box(Vector3(0, 0.18, 0), Vector3(0.36, 0.32, 0.3), Color("e08a3c"))
	b.pyramid(Vector3(-0.11, 0.34, 0), 0.1, 0.08, 0.14, Color("e08a3c"), 0.0, 0.015, 4)
	b.pyramid(Vector3(0.11, 0.34, 0), 0.1, 0.08, 0.14, Color("e08a3c"), 0.0, 0.015, 4)
	b.box(Vector3(-0.08, 0.22, 0.155), Vector3(0.07, 0.07, 0.02), Color("c8f060"), 0.0, Color(0, 0, 0, -1), 0.0)
	b.box(Vector3(0.08, 0.22, 0.155), Vector3(0.07, 0.07, 0.02), Color("c8f060"), 0.0, Color(0, 0, 0, -1), 0.0)
	b.box(Vector3(0, 0.15, 0.16), Vector3(0.05, 0.04, 0.02), Color("f0a0a0"), 0.0, Color(0, 0, 0, -1), 0.0)
	_mesh_node(b, "KotMesh", _cat)
	_lid = Node3D.new()
	_lid.name = "Pokrywa"
	_lid.position = p
	add_child(_lid)
	var l := _wm()
	l.cyl(Vector3.ZERO, 0.5, 0.08, Color("2e4436"), 8)
	l.box(Vector3(0, 0.12, 0), Vector3(0.2, 0.06, 0.06), Color("1e2e24"))
	_mesh_node(l, "PokrywaMesh", _lid)
	# uszy kota czasem wystają spod pokrywy (spoczynek)
	_cat.visible = false

func _build_sleeper() -> void:
	var p: Vector3 = A.get("lawka", Vector3(-7, 0.55, 4.4))
	_sleeper = Node3D.new()
	_sleeper.name = "Spioch"
	_sleeper.position = p
	add_child(_sleeper)
	# leży wzdłuż ławki (oś z), głowa na północ; pivot przy biodrach (siadanie = obrót)
	var b := _wm()
	b.box(Vector3(0, 0.12, -0.1), Vector3(0.42, 0.26, 0.7), Color("6b7f4a"))     # tułów (kurtka)
	b.box(Vector3(0, 0.1, 0.55), Vector3(0.36, 0.2, 0.6), Color("3e4a66"))       # nogi
	b.box(Vector3(0, 0.08, 0.95), Vector3(0.3, 0.16, 0.2), Color("2d2622"))      # buty
	b.cyl(Vector3(0, 0.02, -0.62), 0.17, 0.3, SKIN, 8)                           # głowa (leży)
	b.box(Vector3(0, 0.3, -0.55), Vector3(0.36, 0.04, 0.3), Color("4a3a30"))     # czapka na twarzy
	_mesh_node(b, "SpiochMesh", _sleeper)
	_paper = Node3D.new()
	_paper.position = Vector3(0, 0.3, -0.15)
	_sleeper.add_child(_paper)
	var pp := _wm()
	pp.outline = 0.012
	pp.box(Vector3.ZERO, Vector3(0.5, 0.03, 0.38), Color("ece6d6"))
	pp.box(Vector3(0, 0.02, -0.08), Vector3(0.36, 0.01, 0.06), Color("7a7368"), 0.0, Color(0, 0, 0, -1), 0.0)
	_mesh_node(pp, "Gazeta", _paper)

func _build_barman() -> void:
	var d: Vector3 = A.get("pub_drzwi", Vector3(2.15, 0, -12.2))
	var n: Vector3 = A.get("pub_n", Vector3(0, 0, 1))
	_barman = Node3D.new()
	_barman.name = "Barman"
	_barman.position = d - n * 0.5
	_barman.rotation.y = atan2(n.x, n.z)
	add_child(_barman)
	var b := _wm()
	_person(b, Color("f2ede2"), Color("2d2a30"), Color("2d2a30"))
	b.box(Vector3(0, 0.62, 0.16), Vector3(0.4, 0.4, 0.02), Color("7a3b2a"), 0.0, Color(0, 0, 0, -1), 0.0)   # fartuch
	b.box(Vector3(0, 1.08, 0.12), Vector3(0.22, 0.05, 0.05), Color("4a2e20"), 0.0, Color(0, 0, 0, -1), 0.0)   # wąs
	b.emit = 0.4
	b.cyl(Vector3(0.34, 0.86, 0.12), 0.08, 0.2, Color("f2b13a"), 6, Color("fffbe8"))
	_mesh_node(b, "BarmanMesh", _barman)
	_barman.visible = false
	var kp: Vector3 = A.get("kufel", Vector3(0.35, 0.91, -11.1))
	_mug = Node3D.new()
	_mug.name = "Kufel"
	_mug.position = kp
	add_child(_mug)
	var m := _wm()
	m.outline = 0.01
	m.emit = 0.5
	m.cyl(Vector3.ZERO, 0.08, 0.2, Color("f2b13a"), 6, Color("fffbe8"))
	m.emit = 0.0
	m.box(Vector3(0.1, 0.1, 0), Vector3(0.04, 0.12, 0.03), Color("e8e2d0"))
	_mesh_node(m, "KufelMesh", _mug)

func _build_guard() -> void:
	_guard = Node3D.new()
	_guard.name = "Straznik"
	add_child(_guard)
	var b := _wm()
	_person(b, Color("2f3e66"), Color("27304a"), Color("1c2440"), 1.3)
	b.box(Vector3(0, 0.75, 0.16), Vector3(0.3, 0.08, 0.02), Color("e8e04a"), 0.0, Color(0, 0, 0, -1), 0.0)   # odblask
	# hulajnoga
	b.box(Vector3(0, 0.06, 0.05), Vector3(0.18, 0.05, 0.8), Color("444a55"))
	b.cyl(Vector3(0, 0.0, 0.42), 0.07, 0.06, Color("1a1a1a"), 6)
	b.cyl(Vector3(0, 0.0, -0.32), 0.07, 0.06, Color("1a1a1a"), 6)
	b.box(Vector3(0, 0.5, 0.42), Vector3(0.05, 0.9, 0.05), Color("444a55"))
	b.box(Vector3(0, 0.95, 0.42), Vector3(0.4, 0.04, 0.04), Color("444a55"))
	_mesh_node(b, "StraznikMesh", _guard)
	_guard.visible = false
	_beacon[0] = board.world3.glow_add(Vector3(0, -50, 0), 0.9, Color(1.0, 0.15, 0.1, 0.0))
	_beacon[1] = board.world3.glow_add(Vector3(0, -50, 0), 0.9, Color(0.2, 0.4, 1.0, 0.0))

func _build_steam() -> void:
	_steam = CPUParticles3D.new()
	_steam.name = "Para"
	_steam.emitting = false
	_steam.one_shot = true
	_steam.amount = 14
	_steam.lifetime = 1.4
	_steam.explosiveness = 0.7
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = load(SOFT) if ResourceLoader.exists(SOFT) else null
	q.material = mat
	_steam.mesh = q
	_steam.direction = Vector3.UP
	_steam.spread = 18.0
	_steam.gravity = Vector3(0, 0.6, 0)
	_steam.initial_velocity_min = 1.2
	_steam.initial_velocity_max = 2.2
	_steam.scale_amount_min = 0.6
	_steam.scale_amount_max = 1.4
	var gr := Gradient.new()
	gr.set_color(0, Color(0.95, 0.96, 1.0, 0.75))
	gr.set_color(1, Color(0.8, 0.82, 0.9, 0.0))
	_steam.color_ramp = gr
	_steam.position = A.get("studzienka", Vector3(-4.6, 0.05, 7.2))
	_steam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_steam)

# ——————————————————————————————————————— pętla spoczynku (żywy bezruch)
func _process(delta: float) -> void:
	_time += delta
	_update_pigeons(delta)
	# Zzz nad śpiochem
	if _sleeper and _sleeper.rotation.x == 0.0 and StreetGags.enabled:
		_zzz_t -= delta
		if _zzz_t <= 0.0:
			_zzz_t = 2.4
			_text3(_sleeper.position + Vector3(0, 0.5, -0.5), "Zzz", Color("dfe6ff"), 20, 30.0, 1.4)
		# oddech: gazeta faluje
		_paper.position.y = 0.3 + sin(_time * 1.6) * 0.025
	# neon: losowe mrugnięcia (litera „gaśnie”)
	var nn := board.world3.neon
	if nn:
		if _neon_hold > 0.0:
			_neon_hold -= delta
			if _neon_hold <= 0.0:
				nn.text = "OTWARTE"
				nn.modulate = Color(1.0, 0.45, 0.8)
		_neon_t -= delta
		if _neon_t <= 0.0:
			_neon_t = _rng.randf_range(6.0, 12.0)
			_blink_neon(nn)
	if _guard_on and _guard.visible:
		var on := fmod(_time, 0.4) < 0.2
		var gp := _guard.global_position + Vector3(0, 1.55, 0)
		board.world3.glow_move(_beacon[0], gp + Vector3(-0.12, 0, 0))
		board.world3.glow_move(_beacon[1], gp + Vector3(0.12, 0, 0))
		board.world3.set_glow(_beacon[0], 0.0 if not on else 1.0)
		board.world3.set_glow(_beacon[1], 1.0 if not on else 0.0)
		board.world3._glow_base[_beacon[0]] = Color(1.0, 0.15, 0.1, 0.9)
		board.world3._glow_base[_beacon[1]] = Color(0.2, 0.4, 1.0, 0.9)

func _blink_neon(nn: Label3D) -> void:
	var t := create_tween()
	for i in 3:
		t.tween_callback(func(): nn.modulate.a = 0.25)
		t.tween_interval(0.06 + 0.04 * i)
		t.tween_callback(func(): nn.modulate.a = 1.0)
		t.tween_interval(0.08)

func _update_pigeons(delta: float) -> void:
	if _pigeons == null:
		return
	var mm := _pigeons.multimesh
	for i in _pg.size():
		var g: Dictionary = _pg[i]
		g.t += delta
		var pos: Vector3 = g.pos
		var tilt := 0.0
		var sc := Vector3.ONE
		match g.st:
			"peck":
				# dziobanie (pochylenie) i drobne kroki
				var ph: float = g.t * 2.2 + g.ph
				tilt = maxf(0.0, sin(ph * 2.0)) * 0.55 if fmod(ph, 4.0) < 2.0 else 0.0
				if fmod(g.t + g.ph, 3.5) < delta * 1.5:
					g.yaw += _rng.randf_range(-1.2, 1.2)
				pos += Vector3(sin(g.yaw), 0, cos(g.yaw)) * delta * 0.12 * (1.0 if fmod(ph, 4.0) >= 2.0 else 0.0)
				var hv: Vector3 = g.home
				if pos.distance_to(hv) > 1.6:
					g.yaw = atan2(hv.x - pos.x, hv.z - pos.z)
			"fly", "back":
				var k: float = clampf(g.t / float(g.dur), 0.0, 1.0)
				var e := k * k * (3.0 - 2.0 * k)
				var a: Vector3 = g.from
				var bb: Vector3 = g.to
				pos = a.lerp(bb, e) + Vector3(0, sin(PI * k) * 2.2, 0)
				g.yaw = atan2(bb.x - a.x, bb.z - a.z)
				# trzepot: skrzydła „na skalę” (rozciąganie w osi x)
				var f := absf(sin(g.t * 26.0))
				sc = Vector3(1.0 + f * 0.9, 1.0 - f * 0.15, 1.0)
				tilt = -0.3
				if k >= 1.0:
					g.st = "perch" if g.st == "fly" else "peck"
					g.t = 0.0
			"perch":
				tilt = sin(g.t * 1.3 + g.ph) * 0.1
		g.pos = pos
		var basis := Basis(Vector3.UP, g.yaw) * Basis(Vector3.RIGHT, tilt)
		mm.set_instance_transform(i, Transform3D(basis.scaled(sc), pos))

# ——————————————————————————————————————— 2D nad 3D: dymki i napisy
func _screen(p: Vector3) -> Vector2:
	return board.to_board(p)

func _bubble(p: Vector3, txt: String, dur := 1.1, fs := 28) -> void:
	var bb = StreetGags._Bubble.new()
	bb.txt = txt; bb.fs = fs
	var pos := _screen(p)
	pos.y = maxf(pos.y, board.hud_y + 84.0)
	var vr := board.view_rect
	pos.x = clampf(pos.x, vr.position.x + 40.0, vr.end.x - 40.0 - 12.0 * txt.length())
	bb.position = pos
	bb.scale = Vector2.ZERO
	board.front.add_child(bb)
	bb.modulate.a = 0.92
	var t: Tween = bb.create_tween()
	t.tween_property(bb, "scale", Vector2(1.12, 1.12), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(bb, "scale", Vector2.ONE, 0.08)
	t.tween_interval(dur)
	t.tween_property(bb, "scale", Vector2(0.6, 0.6), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(bb, "modulate:a", 0.0, 0.12)
	t.tween_callback(bb.queue_free)

func _text3(p: Vector3, txt: String, col: Color, fs := 22, rise := 26.0, dur := 0.8) -> void:
	var l = StreetGags._Txt.new()
	l.txt = txt; l.col = col; l.fs = fs
	var pos := _screen(p)
	l.position = pos
	board.front.add_child(l)
	var t: Tween = l.create_tween()
	t.tween_property(l, "position", pos + Vector2(0, -rise), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, dur).set_delay(dur * 0.5)
	t.tween_callback(l.queue_free)

# ——————————————————————————————————————— wejście: zdarzenia silnika
func on_event(e: Dictionary) -> void:
	if not is_inside_tree():
		return
	var k := str(e.get("k", ""))
	match k:
		"phase":
			if int(e.get("ph", 0)) == 0:
				_new_round()
		"out":
			_neon_ko()
			if _try("babcia", 3.2, true):
				_delay(0.55, gag_grandma)
			elif _try("lawka", 2.6):
				_delay(0.5, gag_sleeper)
			elif _try("barman", 2.4):
				_delay(0.4, func(): _barman_out(false, 1.4))
		"dmg":
			if str(e.get("w", "")) == "strefa":
				_delay(0.1, func(): gag_ticket(e.get("id")))
				return
			var n := int(e.get("n", 1))
			if _first_hit:
				_first_hit = false
				_lamp_flicker(_rng.randi() % 8)
			if n >= 2 and _near_bin(e.get("id")) and _try("kot", 2.0):
				_delay(0.2, gag_cat)
			elif n >= 3 and _try("kufel", 1.6):
				_delay(0.2, gag_mug)
		"charge":
			if _fog():
				return
			if not e.get("hit", false) and e.get("crash", true):
				_lamp_flicker(_rng.randi() % 8)
				if _rng.randf() < 0.3 and _try("babcia", 3.2):
					_delay(0.8, func(): gag_grandma("CO ZA HAŁAS?!", "babcia_ludzie_spia"))
					return
			if _try("golebie", 2.0):
				_delay(0.15, gag_pigeons)
		"scharge":
			if not _fog() and _try("golebie", 2.0):
				_delay(0.15, gag_pigeons)
		"drone":
			if e.get("none", false) or e.get("to") == null:
				return
			_delay(1.15, func(): _lamp_flicker(_rng.randi() % 8))
			if not _fog():
				if _try("golebie", 2.0):
					_delay(1.15, gag_pigeons)
				elif _try("lawka", 2.6):
					_delay(1.2, gag_sleeper)
				elif _try("kufel", 1.6):
					_delay(1.2, gag_mug)
		"move":
			if _fog():
				return
			if e.get("tele", false):
				if _try("studzienka", 1.4):
					_delay(0.1, gag_steam)
			elif e.get("jump", false) and _rng.randf() < 0.5 and _try("golebie", 2.0):
				_delay(0.5, gag_pigeons)
		"puddle":
			if _fog() or e.get("none", false):
				return
			if _try("kot", 2.0):
				_delay(0.6, gag_cat_nose)
			elif _try("studzienka", 1.4):
				_delay(0.6, gag_steam)

func on_zone(_old: int, _z: int) -> void:
	if not is_inside_tree():
		return
	if _try("straz", 3.4, true):
		_delay(0.2, gag_guard)

func on_game_end() -> void:
	if not is_inside_tree() or not StreetGags.enabled:
		return
	last_gag = "koniec"
	var nn := board.world3.neon
	if nn:
		nn.text = "NA ZDROWIE!"
		nn.modulate = Color(1.0, 0.85, 0.3)
		_neon_hold = 4.0
	_barman_out(true, 3.4)
	_delay(0.6, func(): _voice("barman_kolejka", 0.8))
	_sleeper_claps()

func _new_round() -> void:
	_round += 1
	var keep := []
	for r in _resets:
		if _round >= int(r[0]):
			r[1].call()
		else:
			keep.append(r)
	_resets = keep

func _near_bin(id) -> bool:
	var u := _unit(id)
	if u == null:
		return false
	var bp: Vector3 = A.get("kosz", Vector3(7, 1, 1))
	var w := board.to_world(u.position)
	return Vector2(w.x - bp.x, w.z - bp.z).length() < 4.2

func _unit(id) -> UnitView:
	for c in board.units.get_children():
		if c is UnitView and str(c.id) == str(id):
			return c
	return null

# ——————————————————————————————————————— gagi
## Babcia: okiennice otwierają się z trzaskiem, babcia wychyla się (rozciągnięcie), dymek, czasem rzut kapciem.
func gag_grandma(txt := "CISZEJ!", vo := "") -> void:
	if _gran == null:
		return
	grandma_busy = true
	_sfx("sfx_okno", 0.55)
	var t := create_tween()
	# zapowiedź: okiennice drgną, potem trzask na zewnątrz z przelotem i odbiciem
	t.tween_property(_shutter_l, "rotation:y", -0.12, 0.06)
	t.parallel().tween_property(_shutter_r, "rotation:y", 0.12, 0.06)
	t.tween_property(_shutter_l, "rotation:y", 1.9, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_shutter_r, "rotation:y", -1.9, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _gran.visible = true; _gran.scale = Vector3(0.9, 1.15, 0.9))
	t.tween_property(_gran, "position", Vector3(0, -0.12, 0.32), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_gran, "scale", Vector3.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_bubble(_gran.global_position + Vector3(0.4, 0.7, 0), txt, 1.1, 30)
		_voice(vo if vo != "" else ["babcia_cisze", "babcia_ja_wam_dam", "babcia_straz"][_rng.randi() % 3]))
	# grożenie pięścią / kapciem: dwa szybkie wychylenia
	for i in 2:
		t.tween_property(_gran, "rotation:x", 0.18, 0.09)
		t.tween_property(_gran, "rotation:x", -0.05, 0.12)
	var throw := _rng.randf() < 0.45
	if throw:
		t.tween_callback(func(): _slipper(_gran.global_position + Vector3(0.38, 0.5, 0.1)))
	t.tween_interval(0.9)
	t.tween_property(_gran, "position", Vector3(0, -0.5, -0.5), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(_gran, "rotation:x", 0.0, 0.18)
	t.tween_callback(func(): _gran.visible = false)
	t.tween_property(_shutter_l, "rotation:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(_shutter_r, "rotation:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): _sfx("sfx_okno", 0.35); grandma_busy = false)

func _slipper(from: Vector3) -> void:
	var b := _wm()
	b.outline = 0.012
	b.box(Vector3.ZERO, Vector3(0.14, 0.07, 0.3), Color("c8373a"))
	var mi := _mesh_node(b, "Kapec")
	mi.position = from
	var to := Vector3(from.x + _rng.randf_range(-1.5, 1.5), Board3D.PLATE_H * 0.0 + 0.04, from.z + _rng.randf_range(4.5, 6.0))
	var t := mi.create_tween()
	t.tween_method(func(k: float):
		mi.position = from.lerp(to, k) + Vector3(0, sin(PI * k) * 1.8, 0)
		mi.rotation = Vector3(k * 9.0, k * 4.0, 0), 0.0, 1.0, 0.7)
	t.tween_callback(func():
		mi.rotation = Vector3(0, mi.rotation.y, 0)
		_sfx("sfx_kapec", 0.55)
		_text3(to + Vector3(0, 0.3, 0), "PLASK!", Color("ffd23f"), 22, 20.0, 0.6))
	# kapeć leży do następnej rundy
	_resets.append([_round + 1, func(): if is_instance_valid(mi): mi.queue_free()])

func gag_pigeons() -> void:
	_sfx("sfx_golebie", 0.55)
	var perch: Vector3 = A.get("babcia_okno", Vector3(-2.75, 3.5, -12.3)) + Vector3(0, 2.2, -0.2)
	for i in _pg.size():
		var g: Dictionary = _pg[i]
		if g.st != "peck":
			continue
		g.st = "fly"; g.t = -0.06 * i
		g.from = g.pos
		g.to = perch + Vector3(-1.2 + i * 0.55, _rng.randf_range(0.0, 0.3), _rng.randf_range(-0.1, 0.1))
		g.dur = _rng.randf_range(0.9, 1.3)
	if FxLayer.current:
		FxLayer.current.play("wool", board.to_board(A.get("golebie", Vector3.ZERO)), {"scale": 0.6})
	_resets.append([_round + 2, _pigeons_back])

func _pigeons_back() -> void:
	for g in _pg:
		if g.st == "perch":
			g.st = "back"; g.t = 0.0
			g.from = g.pos
			g.to = g.home
			g.dur = _rng.randf_range(1.0, 1.5)

func gag_cat() -> void:
	_sfx("sfx_kot", 0.55)
	var p0 := _cat.position
	_cat.visible = true
	_cat.scale = Vector3(0.8, 1.25, 0.8)
	var lid0 := _lid.position
	var t := create_tween()
	t.tween_property(_lid, "position", lid0 + Vector3(0.3, 0.55, 0.2), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_lid, "rotation:z", -0.6, 0.12)
	t.parallel().tween_property(_cat, "position", p0 + Vector3(0, 0.5, 0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_cat, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _text3(_cat.global_position + Vector3(0, 0.8, 0), "PSSST!", Color("ffd23f"), 24, 24.0, 0.8))
	t.tween_property(_cat, "scale", Vector3(1.15, 0.9, 1.15), 0.08)
	t.tween_property(_cat, "scale", Vector3.ONE, 0.1)
	t.tween_interval(0.7)
	t.tween_property(_cat, "position", p0, 0.12).set_ease(Tween.EASE_IN)
	t.tween_property(_lid, "position", lid0, 0.1).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(_lid, "rotation:z", 0.0, 0.1)
	t.tween_callback(func(): _cat.visible = false; _sfx("sfx_pacholek", 0.3))

func gag_cat_nose() -> void:
	var p0 := _cat.position
	_cat.visible = true
	var lid0 := _lid.position
	var t := create_tween()
	t.tween_property(_lid, "position", lid0 + Vector3(0, 0.3, 0), 0.1)
	t.parallel().tween_property(_cat, "position", p0 + Vector3(0, 0.32, 0), 0.14)
	t.tween_callback(func(): _text3(_cat.global_position + Vector3(0, 0.7, 0), "FUJ!", Color("c6f56a"), 22, 20.0, 0.8))
	t.tween_interval(0.8)
	t.tween_property(_cat, "position", p0, 0.12)
	t.tween_property(_lid, "position", lid0, 0.08)
	t.tween_callback(func(): _cat.visible = false)

## Śpioch: podskok, siada (obrót), gazeta spada, mamrocze; potem znowu się kładzie.
func gag_sleeper() -> void:
	Sfx.loop_stop("chrapanie")
	_voice(["spioch_mamo", "spioch_piec_minut"][_rng.randi() % 2], 0.7)
	var t := create_tween()
	t.tween_property(_sleeper, "position:y", _sleeper.position.y + 0.25, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(_sleeper, "position:y", _sleeper.position.y, 0.12).set_ease(Tween.EASE_IN)
	t.tween_property(_sleeper, "rotation:x", -1.1, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_paper, "position", Vector3(0.4, 0.8, 0.3), 0.3).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_paper, "rotation", Vector3(1.2, 0.8, 0.4), 0.3)
	t.tween_callback(func(): _bubble(_sleeper.position + Vector3(0, 1.4, 0), "…już idę, mamo…", 1.0, 22))
	t.tween_interval(1.2)
	t.tween_property(_sleeper, "rotation:x", 0.0, 0.4).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(_paper, "position", Vector3(0, 0.3, -0.15), 0.45)
	t.parallel().tween_property(_paper, "rotation", Vector3.ZERO, 0.45)
	t.tween_callback(func(): Sfx.loop_start("chrapanie", "sfx_chrapanie", 0.18) if StreetGags.enabled else null)

func _sleeper_claps() -> void:
	Sfx.loop_stop("chrapanie")
	var t := create_tween()
	t.tween_property(_sleeper, "rotation:x", -1.1, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 5:
		t.tween_property(_sleeper, "scale", Vector3(1.06, 0.94, 1.0), 0.12)
		t.tween_property(_sleeper, "scale", Vector3.ONE, 0.16)

## Barman w drzwiach pubu: wychyla się z kuflem (KO) albo z tacą (koniec gry), kiwa głową.
func _barman_out(tray: bool, hold: float) -> void:
	if _barman == null:
		return
	var n: Vector3 = A.get("pub_n", Vector3(0, 0, 1))
	var d: Vector3 = A.get("pub_drzwi", Vector3.ZERO)
	_barman.visible = true
	_barman.position = d - n * 0.5
	var t := create_tween()
	t.tween_property(_barman, "position", d + n * (0.55 if tray else 0.25), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	for i in 2:
		t.tween_property(_barman, "rotation:x", 0.15, 0.12)
		t.tween_property(_barman, "rotation:x", 0.0, 0.14)
	if tray:
		t.tween_callback(func(): _bubble(d + n * 0.6 + Vector3(0, 1.8, 0), "KOLEJKA NA KOSZT FIRMY!", 1.6, 22))
	t.tween_interval(hold)
	t.tween_property(_barman, "position", d - n * 0.5, 0.25).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): _barman.visible = false)

func gag_mug() -> void:
	if _mug == null:
		return
	var t := create_tween()
	t.tween_property(_mug, "rotation:z", 0.25, 0.06)
	t.tween_property(_mug, "rotation:z", -1.5, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(_mug, "position:y", _mug.position.y - 0.08, 0.2)
	t.tween_callback(func():
		_sfx("sfx_butelki", 0.4)
		_text3(_mug.global_position + Vector3(0, 0.3, 0), "CHLUP", Color("fff1b0"), 18, 18.0, 0.6))
	_resets.append([_round + 1, func():
		if is_instance_valid(_mug):
			_mug.rotation = Vector3.ZERO
			_mug.position = A.get("kufel", _mug.position)])

## Strażnik miejski: wjeżdża z ulicy na hulajnodze (kogut!), hamuje z przechyłem, gwiżdże, odjeżdża.
func gag_guard() -> void:
	var a: Vector3 = A.get("straz_start", Vector3(13, 0, -9.6))
	var b: Vector3 = A.get("straz_stop", Vector3(6.8, 0, -8.6))
	_guard.position = a
	_guard.rotation.y = atan2(b.x - a.x, b.z - a.z)
	_guard.visible = true
	_guard_on = true
	if StreetGags.enabled and not _fast():
		Sfx.loop_start("kogut", "sfx_kogut", 0.3)
	var t := create_tween()
	t.tween_property(_guard, "position", b, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(_guard, "rotation:x", 0.12, 0.3).set_delay(0.8)
	t.tween_property(_guard, "rotation:x", -0.04, 0.12)
	t.tween_property(_guard, "rotation:x", 0.0, 0.1)
	t.tween_callback(func():
		_bubble(b + Vector3(0, 1.9, 0), "FIUUU! STREFA!", 0.9, 22)
		_sfx("sfx_gwizdek", 0.6))
	t.tween_interval(1.1)
	t.tween_callback(func(): _guard.rotation.y += PI)
	t.tween_property(_guard, "position", a + Vector3(2, 0, 0), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		Sfx.loop_stop("kogut")
		_guard.visible = false
		_guard_on = false
		board.world3.set_glow(_beacon[0], 0.0)
		board.world3.set_glow(_beacon[1], 0.0))

## Mandat nad głową postaci za stanie poza strefą + głos strażnika.
func gag_ticket(id) -> void:
	var u := _unit(id)
	if u == null or not is_instance_valid(u) or not StreetGags.enabled:
		return
	if _small("mandat_vo", 6.0):
		_voice("straznik_mandat", 0.75)
	var p := u.position + Vector2(0, -u.height_px() - 70)
	var tk = StreetGags._Ticket.new()
	tk.position = p + Vector2(0, 20)
	tk.scale = Vector2.ZERO
	tk.rotation = -0.3
	board.front.add_child(tk)
	var k := clampf(board.s / 64.0, 0.7, 1.2)
	var t: Tween = tk.create_tween()
	t.tween_property(tk, "scale", Vector2(1.1, 1.1) * k, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(tk, "position", p, 0.14)
	t.parallel().tween_property(tk, "rotation", -0.08, 0.2)
	t.tween_property(tk, "scale", Vector2.ONE * k, 0.08)
	t.tween_interval(0.7)
	t.tween_property(tk, "position", p + Vector2(10, 30), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(tk, "rotation", 0.4, 0.35)
	t.parallel().tween_property(tk, "modulate:a", 0.0, 0.35)
	t.tween_callback(tk.queue_free)

func gag_steam() -> void:
	if _steam == null:
		return
	_sfx("sfx_para", 0.5)
	_steam.restart()
	_steam.emitting = true
	_text3(_steam.position + Vector3(0, 0.8, 0), "PSSS", Color("e6f0ff"), 20, 22.0, 0.8)

## Latarnia mruga i gaśnie na chwilę, potem zapala się z „bzzt”.
func _lamp_flicker(i: int) -> void:
	if not _small("latarnia", 2.0):
		return
	var ids := board.world3.lamp_glow_ids(i)
	if ids.is_empty():
		return
	_sfx("sfx_neon", 0.35)
	for k in ids:
		board.world3.set_glow(k, 1.0, 1.0)
	_delay(0.5, func():
		for k in ids:
			board.world3.set_glow(k, 0.08, 0.0))
	_delay(1.1, func():
		for k in ids:
			board.world3.set_glow(k, 1.0, 0.0)
		_text3(board.world3.anchors.latarnie[i] + Vector3(0, 0.6, 0), "BZZT", Color("fff3b0"), 16, 16.0, 0.5))

## Neon pubu przy KO: „OSTATNIA RUNDA!”.
func _neon_ko() -> void:
	var nn := board.world3.neon
	if nn == null or not _small("neon", 2.5):
		return
	_sfx("sfx_neon", 0.4)
	nn.text = "OSTATNIA RUNDA!"
	nn.modulate = Color(1.0, 0.35, 0.55)
	_neon_hold = 2.6
	_blink_neon(nn)
