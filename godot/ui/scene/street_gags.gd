class_name StreetGags
extends Node
## Gagi otoczenia reagujące na zdarzenia silnika (ev.k) – wyłącznie dekoracja, zero wpływu na zasady i czasy gry
## (nic tu nie czeka na gagi: odtwarzanie rundy w GameFlow idzie dalej swoim tempem).
## Inscenizacja: najwyżej JEDEN duży gag naraz, odnowienie każdego gagu ≥ 8 s, przerwa między dużymi ≥ 2,5 s.
## Małe akcenty (neon, latarnia, mandat, litera z szyldu, kibice) nie blokują – są krótkie i nie zasłaniają pól.
## Tryb Mgła: gagi zależne od pozycji reagują tylko na zdarzenia, które i tak są ujawniane (obrażenia, KO) –
## dekoracja nie może zdradzić ruchu niewidocznej postaci.
## Animacje wg 12 zasad: zapowiedź → akcja z rozciągnięciem → zgniecenie przy lądowaniu → wygaszenie (ease).

const CD := 8.0            # odnowienie gagu (s czasu gry)
const GAP := 2.5           # przerwa między dużymi gagami
static var force := false  # testy: gagi także przy szybkim odtwarzaniu
static var enabled := true # ustawienie „Dekoracje animowane”

var stage: StreetStage
var grandma_busy := false
var _time := 0.0
var _busy_until := 0.0
var _ready_at := {}        # nazwa gagu -> czas gotowości
var _first_hit := true
var _outs := 0
var _units0 := 0
var _round := 0
var _resets: Array = []    # [runda, Callable] – sprzątanie w kolejnej rundzie (kapeć, pachołek, wózek…)
var _rng := RandomNumberGenerator.new()
var last_gag := ""         # do testów / zrzutów

func _ready() -> void:
	_rng.randomize()

func _process(delta: float) -> void:
	_time += delta

func rebuilt() -> void:
	_resets.clear()

func _fog() -> bool:
	return stage.board.fog

func _fast() -> bool:
	return Engine.time_scale > 2.5 and not force

func _units() -> Array:
	var out := []
	for c in stage.board.units.get_children():
		if c is UnitView and c.ch != "Owca":
			out.append(c)
	return out

func _unit(id) -> UnitView:
	for c in stage.board.units.get_children():
		if c is UnitView and str(c.id) == str(id):
			return c
	return null

## Próba uruchomienia dużego gagu (zwraca true, gdy ruszył).
func _try(name: String, dur: float, prio := false) -> bool:
	if not enabled or _fast():
		return false
	if _time < float(_ready_at.get(name, 0.0)):
		return false
	if _time < _busy_until and not prio:
		return false
	_busy_until = _time + dur + GAP
	_ready_at[name] = _time + CD + dur
	last_gag = name
	return true

## Dźwięk gagu: ciszej niż walka (bus „Otoczenie” wg MAPA_STAROWKA: −6 dB ≈ 0,5).
func _sfx(n: String, vol := 0.5) -> void:
	if enabled and not _fast():
		Sfx.play(n, vol)

## HAK na głosy postaci tła (ElevenLabs, dojdą później): Sfx.play("vo_<nazwa>") – brak pliku = cisza.
func _voice(n: String, vol := 0.6) -> void:
	_sfx("vo_" + n, vol)

func _small(name: String, cd := 3.0) -> bool:
	if not enabled or _fast() or _time < float(_ready_at.get(name, 0.0)):
		return false
	_ready_at[name] = _time + cd
	return true

# ——————————————————————————————————————— wejście: zdarzenia silnika
func on_event(e: Dictionary) -> void:
	if stage == null or not is_inside_tree():
		return
	var k := str(e.get("k", ""))
	match k:
		"phase":
			if int(e.get("ph", 0)) == 0:
				_new_round()
		"out":
			_outs += 1
			_neon_ko()
			_update_fans()
			if not _try("babcia", 3.2, true):
				if not _try("lawka", 2.6):
					pass
				else:
					_delay(0.5, gag_sleeper)
			else:
				_delay(0.55, gag_grandma)
		"dmg":
			if str(e.get("w", "")) == "strefa":
				var u := _unit(e.get("id"))
				if u:
					_delay(0.1, func(): gag_ticket(u))
				return
			if _first_hit:
				_first_hit = false
				_delay(0.25, func(): stage.kebab.drop_letter(stage.kebab.text.length() - 1, stage.board.front) if stage.kebab else null)
			var n := int(e.get("n", 1))
			var u := _unit(e.get("id"))
			if n >= 2 and u and _near_bin(u) and _try("kot", 2.0):
				_delay(0.2, gag_cat)
			elif n >= 3 and _try("kufel", 1.6):
				_delay(0.2, gag_mug)
		"charge":
			if _fog():
				return
			if not e.get("hit", false) and e.get("crash", true):
				_lamp_flicker(0)
				if _rng.randf() < 0.3 and _try("babcia", 3.2):
					_delay(0.8, func(): gag_grandma("CO ZA HAŁAS?!"))
					return
			var to = e.get("to")
			if to != null and Eng.hlen(to) == stage.board.br and _try("pacholek", 1.6):
				_delay(0.4, gag_cone)
			elif _try("golebie", 2.0):
				_delay(0.15, gag_pigeons)
		"scharge":
			if not _fog() and _try("golebie", 2.0):
				_delay(0.15, gag_pigeons)
		"drone":
			if e.get("none", false) or e.get("to") == null:
				return
			# wybuch drona następuje ~1,1 s po starcie animacji
			_delay(1.15, func():
				_lamp_flicker(1)
				_shoe_drop())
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
		"knock", "push":
			if _fog():
				return
			var u := _unit(e.get("id"))
			var to = e.get("to")
			var p := stage.board.pos_of(to) if to != null else (u.position if u else Vector2.ZERO)
			var vr := stage.board.view_rect
			if p.x < vr.position.x * 0.45 and p.y > -stage.board.s and _try("wozek", 1.6):
				_delay(0.35, gag_cart)
			elif p.y > stage.board.s * 1.2 and _try("butelki", 1.8):
				_delay(0.35, gag_bottles)
			elif Eng.hlen(to if to != null else [0, 0]) == stage.board.br and _try("pacholek", 1.6):
				_delay(0.35, gag_cone)
		"puddle":
			if _fog() or e.get("none", false):
				return
			if _try("kot", 2.0):
				_delay(0.6, gag_cat_nose)
			elif _try("studzienka", 1.4):
				_delay(0.6, gag_steam)
		"summon":
			if not _fog() and _try("pies", 3.0):
				_delay(0.4, gag_dog)

func on_zone(_old: int, _z: int) -> void:
	if not is_inside_tree():
		return
	if _try("straz", 3.4, true):
		_delay(0.2, gag_guard)

func on_game_end() -> void:
	if not is_inside_tree() or not enabled:
		return
	last_gag = "koniec"
	if stage.neon:
		stage.neon.flash_text("NA ZDROWIE!", 4.0)
	_barman(true, 3.6)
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

func _later_round(n: int, f: Callable) -> void:
	_resets.append([_round + n, f])

func _delay(t: float, f: Callable) -> void:
	get_tree().create_timer(t, false).timeout.connect(f)

func _near_bin(u: UnitView) -> bool:
	if stage.bin.is_empty():
		return false
	var b: Vector2 = stage.bin.node.position
	return u.position.distance_to(b) < stage.board.s * 3.2 or (u.position.x > stage.board.s * 2.5 and u.position.y > 0.0)

func _bubble(pos: Vector2, txt: String, dur := 1.1, fs := 30, flip := false) -> void:
	var b := _Bubble.new()
	b.txt = txt; b.fs = fs; b.flip = flip
	# dymek nie może wejść pod górny HUD (niski ekran 720×1440): w razie potrzeby zjeżdża w dół
	pos.y = maxf(pos.y, stage.board.hud_y + 84.0)
	b.position = pos
	b.scale = Vector2.ZERO
	stage.board.front.add_child(b)
	b.modulate.a = 0.92
	var t := b.create_tween()
	# wyskok dymka: rozciągnięcie -> odbicie -> trzymanie -> zniknięcie (krótko, nie zasłania walki)
	t.tween_property(b, "scale", Vector2(1.12, 1.12), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(b, "scale", Vector2.ONE, 0.08)
	t.tween_interval(dur)
	t.tween_property(b, "scale", Vector2(0.6, 0.6), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(b, "modulate:a", 0.0, 0.12)
	t.tween_callback(b.queue_free)

func _text(pos: Vector2, txt: String, col: Color, fs := 22, rise := 26.0, dur := 0.8) -> void:
	var l := _Txt.new()
	l.txt = txt; l.col = col; l.fs = fs
	l.position = pos
	stage.board.front.add_child(l)
	var t := l.create_tween()
	t.tween_property(l, "position", pos + Vector2(0, -rise), dur).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(l, "modulate:a", 0.0, dur).set_delay(dur * 0.5)
	t.tween_callback(l.queue_free)

# ——————————————————————————————————————— gagi
## Babcia w oknie: skrzydła okna otwierają się z trzaskiem, babcia wyskakuje (rozciągnięcie), dymek „CISZEJ!”,
## czasem rzuca kapciem (łuk), chowa się, okno się zamyka.
func gag_grandma(txt := "CISZEJ!") -> void:
	if stage.win.is_empty():
		return
	grandma_busy = true
	var gm: Sprite2D = stage.win.grandma
	var cl: Sprite2D = stage.win.cl
	var cr: Sprite2D = stage.win.cr
	var ck: Vector2 = stage.win.ck
	var fk := stage.fac_k
	var r: Rect2 = stage.win.rect
	gm.visible = true
	gm.modulate = Color.WHITE
	gm.scale = Vector2(fk, 0.0)
	var t := gm.create_tween()
	# zapowiedź: firanki drgną
	t.tween_property(cl, "scale:x", ck.x * 0.85, 0.08)
	t.parallel().tween_property(cr, "scale:x", ck.x * 0.85, 0.08)
	t.tween_property(cl, "scale:x", ck.x, 0.06)
	t.parallel().tween_property(cr, "scale:x", ck.x, 0.06)
	# trzask: skrzydła wychylają się na zewnątrz (skala x < 0) z przestrzeleniem
	t.tween_callback(func(): _sfx("sfx_okno", 0.6))
	t.tween_property(cl, "scale:x", -ck.x * 0.45, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(cr, "scale:x", -ck.x * 0.45, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# babcia wyskakuje zza parapetu: rozciągnięcie -> zgniecenie -> spoczynek
	t.tween_property(gm, "scale", Vector2(fk * 0.9, fk * 1.18), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(gm, "scale", Vector2(fk * 1.08, fk * 0.92), 0.08)
	t.tween_property(gm, "scale", Vector2(fk, fk), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		_bubble(Vector2(r.end.x - 4, r.position.y + 14), txt, 1.0, 30)
		_voice("babcia_ciszej" if txt == "CISZEJ!" else "babcia_halas")
		_shake_node(gm, 3.0, 0.4))
	# wygrażanie: kołysanie po łuku
	t.tween_property(gm, "rotation", 0.08, 0.12).set_trans(Tween.TRANS_SINE)
	t.tween_property(gm, "rotation", -0.08, 0.14).set_trans(Tween.TRANS_SINE)
	t.tween_property(gm, "rotation", 0.06, 0.12).set_trans(Tween.TRANS_SINE)
	t.tween_property(gm, "rotation", 0.0, 0.12).set_trans(Tween.TRANS_SINE)
	if _rng.randf() < 0.6:
		t.tween_callback(func(): _slipper(Vector2(r.get_center().x, r.position.y + 10)))
	t.tween_interval(0.9)
	t.tween_property(gm, "scale", Vector2(fk * 1.1, fk * 0.8), 0.07)
	t.tween_property(gm, "scale", Vector2(fk, 0.0), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(cl, "scale:x", ck.x * 1.06, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(cr, "scale:x", ck.x * 1.06, 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(cl, "scale:x", ck.x, 0.08)
	t.parallel().tween_property(cr, "scale:x", ck.x, 0.08)
	t.tween_callback(func():
		gm.visible = false
		gm.rotation = 0.0
		grandma_busy = false)

func _slipper(from: Vector2) -> void:
	var sp := BoardArt.sprite("slipper", stage.deco, from)
	sp.scale = Vector2(stage.k, stage.k)
	var land := Vector2(from.x + 70.0 * stage.k, stage.base_y + stage.walk_h + 14.0)
	land.y = minf(land.y, stage.board.top_edge_at(land.x - 16, land.x + 16) - 6.0)
	var t := sp.create_tween()
	t.tween_method(func(a: float):
		sp.position = from.lerp(land, a) + Vector2(0, -sin(PI * a) * 60.0)
		sp.rotation = a * TAU * 1.5, 0.0, 1.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	t.tween_callback(func(): _sfx("sfx_kapec", 0.5))
	t.tween_property(sp, "scale", Vector2(stage.k * 1.25, stage.k * 0.7), 0.06)
	t.tween_property(sp, "scale", Vector2(stage.k, stage.k), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_later_round(1, func():
		if is_instance_valid(sp):
			var t2 := sp.create_tween()
			t2.tween_property(sp, "modulate:a", 0.0, 0.4)
			t2.tween_callback(sp.queue_free))

## Gołębie zrywają się (przysiad -> trzepot), lecą po łukach na kabel, gubią pióra; wracają po 2 rundach.
func gag_pigeons() -> void:
	var vr := stage.board.view_rect
	_sfx("sfx_golebie", 0.55)
	for i in stage.pigeons.size():
		var P: Dictionary = stage.pigeons[i]
		if P.away > 0:
			continue
		var pg: Sprite2D = P.node
		if P.tw and P.tw.is_valid():
			P.tw.kill()
		P.away = 1
		var perch := stage.cable_at(vr.position.x + vr.size.x * (0.3 + 0.12 * i)) + Vector2(0, -2)
		var start := pg.position
		var sx := signf(pg.scale.x) * stage.k * 0.85
		var t := pg.create_tween()
		t.tween_interval(i * 0.07)
		# zapowiedź: przysiad
		t.tween_property(pg, "scale", Vector2(sx * 1.15, stage.k * 0.85 * 0.8), 0.07)
		t.tween_callback(func():
			pg.scale = Vector2(signf(perch.x - start.x) * stage.k * 0.85, stage.k * 0.85)
			_flap(pg, 0.95))
		var ctrl := Vector2((start.x + perch.x) / 2.0 + (40.0 if i % 2 == 0 else -40.0), minf(start.y, perch.y) - 70.0)
		t.tween_method(func(a: float):
			var q0 := start.lerp(ctrl, a); var q1 := ctrl.lerp(perch, a)
			pg.position = q0.lerp(q1, a), 0.0, 1.0, 0.95).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t.tween_callback(func():
			pg.texture = BoardArt.tex("pigeon_stand")
			pg.offset = -BoardArt.anchor("pigeon_stand"))
		# lądowanie na kablu: zgniecenie i kołysanie
		t.tween_property(pg, "scale:y", stage.k * 0.85 * 0.8, 0.06)
		t.tween_property(pg, "scale:y", stage.k * 0.85, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		if i < 3:
			_feather(start + Vector2(0, -14))
	_later_round(2, _pigeons_back)

func _flap(pg: Sprite2D, dur: float) -> void:
	var t := pg.create_tween()
	var n := int(dur / 0.08)
	for j in n:
		t.tween_callback(func():
			var nm := "pigeon_fly_a" if j % 2 == 0 else "pigeon_fly_b"
			pg.texture = BoardArt.tex(nm)
			pg.offset = -BoardArt.anchor(nm))
		t.tween_interval(0.08)

func _feather(p: Vector2) -> void:
	var f := BoardArt.sprite("feather", stage.board.front, p)
	f.scale = Vector2(stage.k, stage.k)
	var t := f.create_tween()
	# ruch ciągły: opada wahadłowo, coraz wolniej
	t.tween_method(func(a: float):
		f.position = p + Vector2(sin(a * TAU * 1.5) * 14.0, a * 46.0)
		f.rotation = sin(a * TAU * 1.5) * 0.6, 0.0, 1.0, 1.6)
	t.parallel().tween_property(f, "modulate:a", 0.0, 0.5).set_delay(1.1)
	t.tween_callback(f.queue_free)

func _pigeons_back() -> void:
	for i in stage.pigeons.size():
		var P: Dictionary = stage.pigeons[i]
		if P.away == 0:
			continue
		var pg: Sprite2D = P.node
		var home: Vector2 = P.home
		var a0 := pg.position
		pg.scale = Vector2(signf(home.x - a0.x) * stage.k * 0.85, stage.k * 0.85)
		_flap(pg, 0.8)
		var t := pg.create_tween()
		t.tween_interval(i * 0.15)
		t.tween_method(func(a: float): pg.position = a0.lerp(home, a) + Vector2(0, -sin(PI * a) * 30.0), 0.0, 1.0, 0.8).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		t.tween_callback(func():
			pg.texture = BoardArt.tex("pigeon_stand")
			pg.offset = -BoardArt.anchor("pigeon_stand")
			pg.scale = Vector2((-1.0 if P.flip else 1.0) * stage.k * 0.85, stage.k * 0.85)
			P.away = 0
			stage.peck_loop(i, 0.3))

## Kot w śmietniku: pokrywa podskakuje, kot wyskakuje z sykiem „PSSST!”, chowa się, pokrywa spada z odbiciem.
func gag_cat() -> void:
	var B := stage.bin
	if B.is_empty():
		return
	var lid: Sprite2D = B.lid
	var jump: Sprite2D = B.jump
	var peek: Sprite2D = B.peek
	var home: Vector2 = B.lid_home
	var k := stage.k
	var t := lid.create_tween()
	# zapowiedź: pokrywa drży
	for j in 3:
		t.tween_property(lid, "position", home + Vector2(0, -3), 0.04)
		t.tween_property(lid, "position", home, 0.04)
	t.tween_callback(func():
		peek.visible = false
		jump.visible = true
		jump.scale = Vector2(k * 0.9 * 1.2, k * 0.9 * 0.5))
	t.tween_callback(func(): _sfx("sfx_kot", 0.6))
	t.tween_property(lid, "position", home + Vector2(18 * k, -42 * k), 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(lid, "rotation", 0.9, 0.16)
	t.parallel().tween_property(jump, "scale", Vector2(k * 0.9 * 0.85, k * 0.9 * 1.2), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(jump, "scale", Vector2(k * 0.9, k * 0.9), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(lid, "position", home + Vector2(30 * k, 2 * k), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(lid, "rotation", 1.4, 0.22)
	t.tween_callback(func():
		_bubble(B.node.position + Vector2(-150 * k, -100 * k), "PSSST!", 0.7, 28, true)
		_shake_node(jump, 2.5, 0.35))
	t.tween_interval(0.75)
	t.tween_property(jump, "scale", Vector2(k * 0.9 * 1.15, k * 0.9 * 0.3), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		jump.visible = false
		peek.visible = true)
	# pokrywa „ręką kota” wraca na miejsce
	t.tween_property(lid, "position", home + Vector2(0, -10 * k), 0.18).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(lid, "rotation", -0.22, 0.18)
	t.tween_property(lid, "position", home, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(lid, "position", home + Vector2(0, -3), 0.06)
	t.tween_property(lid, "position", home, 0.06)

## Kot zatyka nos przy kałuży trucizny.
func gag_cat_nose() -> void:
	var B := stage.bin
	if B.is_empty():
		return
	var nose: Sprite2D = B.nose
	var peek: Sprite2D = B.peek
	var k := stage.k
	peek.visible = false
	nose.visible = true
	_sfx("sfx_kot", 0.35)
	nose.scale = Vector2(k * 0.9, 0.1)
	var t := nose.create_tween()
	t.tween_property(nose, "scale", Vector2(k * 0.85, k * 1.05), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(nose, "scale", Vector2(k * 0.9, k * 0.9), 0.1)
	t.tween_callback(func(): _text(B.node.position + Vector2(-20 * k, -96 * k), "FUJ!", Color("c8f060"), 24, 20, 0.9))
	t.tween_interval(1.1)
	t.tween_property(nose, "scale", Vector2(k * 0.9, 0.1), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		nose.visible = false
		peek.visible = true)

## Śpiący na ławce: podskok ze snu, gazeta odlatuje, mamrocze, przewraca się na drugi bok.
func gag_sleeper() -> void:
	var Bn := stage.bench
	if Bn.is_empty():
		return
	var sl: Sprite2D = Bn.sleeper
	var paper: Sprite2D = Bn.paper
	var zzz = Bn.zzz
	var k := stage.k * 0.85
	var home := sl.position
	zzz.on = false
	Sfx.loop_stop("chrapanie")
	var t := sl.create_tween()
	t.tween_property(sl, "scale", Vector2(sl.scale.x * 1.05, k * 0.85), 0.07)
	t.tween_property(sl, "position", home + Vector2(0, -16), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(sl, "scale:y", k * 1.12, 0.12)
	t.tween_callback(func(): _paper_fly(paper, Bn.paper_home, sl))
	t.tween_property(sl, "position", home, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(sl, "scale:y", k, 0.14)
	t.tween_callback(func(): _bubble(Bn.node.position + Vector2(-10, -70 * k), "…już idę, mamo…", 1.0, 17))
	t.tween_interval(1.1)
	# przewrót na drugi bok: zwężenie (obrót bryły) i lustro z lekkim przestrzeleniem
	var sgn := signf(sl.scale.x)
	t.tween_property(sl, "scale:x", 0.06 * sgn, 0.12).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_property(sl, "scale:x", -sgn * k * 1.08, 0.14).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sl, "scale:x", -sgn * k, 0.1)
	t.tween_callback(func():
		zzz.on = true
		stage.snore(true))

func _paper_fly(paper: Sprite2D, home: Vector2, sl: Sprite2D) -> void:
	var a := paper.position
	var b := a + Vector2(-30, 30)
	var t := paper.create_tween()
	t.tween_method(func(x: float):
		paper.position = a.lerp(b, x) + Vector2(sin(x * TAU) * 8.0, -sin(PI * x) * 40.0)
		paper.rotation = -0.2 + x * 2.2, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE)
	t.tween_interval(1.6)
	t.tween_property(paper, "modulate:a", 0.0, 0.3)
	t.tween_callback(func():
		# gazeta wraca na twarz – po przewrocie głowa jest po drugiej stronie ławki
		var flipped := sl.scale.x < 0.0
		paper.position = Vector2(2.0 * sl.position.x - home.x if flipped else home.x, home.y)
		paper.rotation = 0.2 if flipped else -0.2)
	t.tween_property(paper, "modulate:a", 1.0, 0.4)

func _sleeper_claps() -> void:
	var Bn := stage.bench
	if Bn.is_empty():
		return
	var sl: Sprite2D = Bn.sleeper
	var sit: Sprite2D = Bn.sit
	var paper: Sprite2D = Bn.paper
	sl.visible = false; paper.visible = false; Bn.zzz.on = false
	Sfx.loop_stop("chrapanie")
	sit.visible = true
	var base := sit.scale
	var t := sit.create_tween().set_loops(8)
	t.tween_property(sit, "scale", base * Vector2(1.06, 0.94), 0.12)
	t.tween_property(sit, "scale", base, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _text(Bn.node.position + Vector2(0, -80 * stage.k), "klap", Color.WHITE, 16, 16, 0.4))

## Kufel na stoliku: chwieje się, przewraca, piana się rozlewa (do następnej rundy).
func gag_mug() -> void:
	var T := stage.table
	if T.is_empty():
		return
	_sfx("sfx_butelki", 0.35)
	var m: Sprite2D = T.mugs[1]
	var sp: Sprite2D = T.spill
	var k := stage.k * 0.8
	var t := m.create_tween()
	t.tween_property(m, "rotation", -0.2, 0.08)
	t.tween_property(m, "rotation", 0.25, 0.08)
	t.tween_property(m, "rotation", -0.1, 0.07)
	t.tween_property(m, "rotation", 1.4, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func():
		m.rotation = 0.0
		m.texture = BoardArt.tex("mug_tipped"); m.offset = -BoardArt.anchor("mug_tipped")
		sp.visible = true; sp.scale = Vector2(0.0, k))
	t.tween_property(sp, "scale", Vector2(k, k), 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(func(): _text(T.node.position + Vector2(0, -80 * stage.k), "chlup!", Color("f6d98a"), 18, 18, 0.7))
	_later_round(1, func():
		m.texture = BoardArt.tex("mug"); m.offset = -BoardArt.anchor("mug")
		sp.visible = false)

## Pachołek: chwieje się, przewraca i turla po półkolu; w kolejnej rundzie „ktoś” go stawia (odbicie).
func gag_cone() -> void:
	var c := stage.cone
	if c == null:
		return
	var home: Vector2 = c.get_meta("home")
	var t := c.create_tween()
	t.tween_property(c, "rotation", -0.2, 0.08)
	t.tween_property(c, "rotation", 0.15, 0.08)
	t.tween_property(c, "rotation", 1.57, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_callback(func(): _sfx("sfx_pacholek", 0.55))
	t.tween_property(c, "position", home + Vector2(6, 4), 0.05)
	t.tween_method(func(a: float):
		c.position = home + Vector2(6 + sin(a * PI) * 18.0, 4 + (1.0 - cos(a * PI)) * 6.0)
		c.rotation = 1.57 + a * 0.6, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_later_round(1, func():
		var t2 := c.create_tween()
		t2.tween_property(c, "position", home, 0.2).set_trans(Tween.TRANS_SINE)
		t2.parallel().tween_property(c, "rotation", -0.15, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		t2.tween_property(c, "rotation", 0.0, 0.15))

## Wózek odjeżdża sam kawałek, obraca się i staje (hamowanie); wraca w następnej rundzie.
func gag_cart() -> void:
	var c := stage.cart
	if c == null:
		return
	var home: Vector2 = c.get_meta("home")
	var t := c.create_tween()
	t.tween_property(c, "position", home + Vector2(3, 0), 0.08)
	t.tween_callback(func(): _sfx("sfx_wozek", 0.5))
	t.tween_property(c, "position", home + Vector2(-26, 16), 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(c, "rotation", -0.25, 0.7).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(c, "rotation", -0.21, 0.1)
	t.tween_callback(func(): _text(c.position + Vector2(0, -70), "skrzyp…", Color(1, 1, 1), 16, 14, 0.7))
	_later_round(1, func():
		var t2 := c.create_tween()
		t2.tween_property(c, "position", home, 0.6).set_trans(Tween.TRANS_SINE)
		t2.parallel().tween_property(c, "rotation", 0.0, 0.6))

## Butelki turlają się z brzękiem i zatrzymują (obrót = droga / promień, hamowanie).
func gag_bottles() -> void:
	var i := 0
	for b in stage.bottles:
		var a := b.position
		var d := (40.0 + 20.0 * i) * (1 if i != 1 else -1)
		var r0 := b.rotation
		var t := b.create_tween()
		t.tween_interval(i * 0.06)
		t.tween_method(func(x: float):
			b.position = a + Vector2(d * x, -absf(sin(x * PI * 3.0)) * 2.0 * (1.0 - x))
			b.rotation = r0 + d * x / 5.0, 0.0, 1.0, 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		i += 1
	_sfx("sfx_butelki", 0.55)
	_text(stage.bottles[0].position + Vector2(10, -18), "dzyń!", Color("c8f0d0"), 18, 16, 0.7)
	_later_round(1, func():
		for b in stage.bottles:
			var t2 := b.create_tween()
			t2.tween_property(b, "position", b.get_meta("home"), 0.5).set_trans(Tween.TRANS_SINE)
			t2.parallel().tween_property(b, "rotation", float(b.get_meta("rot")), 0.5))

## Studzienka: pokrywa grzechocze i podskakuje, buch pary.
func gag_steam() -> void:
	var M := stage.manhole
	if M.is_empty():
		return
	var lid: Sprite2D = M.lid
	var k := stage.k
	var t := lid.create_tween()
	for j in 3:
		t.tween_property(lid, "position", Vector2(-1.5, -2), 0.04)
		t.tween_property(lid, "position", Vector2(1.5, 0), 0.04)
	t.tween_property(lid, "position", Vector2(0, -16 * k), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(lid, "rotation", 0.3, 0.12)
	t.tween_callback(func():
		_sfx("sfx_para", 0.55)
		for j in 3:
			var p := BoardArt.sprite("puff", stage.deco, M.node.position + Vector2((j - 1) * 14 * k, -6))
			p.scale = Vector2(k, k) * 0.5
			p.modulate.a = 0.85
			var t2 := p.create_tween()
			t2.tween_property(p, "position", p.position + Vector2((j - 1) * 18 * k, -60 * k), 0.9).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t2.parallel().tween_property(p, "scale", Vector2(k, k) * 1.1, 0.9)
			t2.parallel().tween_property(p, "modulate:a", 0.0, 0.5).set_delay(0.4)
			t2.tween_callback(p.queue_free))
	t.tween_property(lid, "position", Vector2.ZERO, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(lid, "rotation", 0.0, 0.14)
	t.tween_property(lid, "position", Vector2(0, -4), 0.06)
	t.tween_property(lid, "position", Vector2.ZERO, 0.06)

## Strażnik miejski na hulajnodze przejeżdża wzdłuż chodnika, gwiżdże przy nowej taśmie.
func gag_guard() -> void:
	var vr := stage.board.view_rect
	var k := stage.k
	var y := minf(stage.base_y + stage.walk_h + 4.0, stage.board.top_edge_at(-40, 40) - 2.0)
	var g := BoardArt.sprite("guard", stage.deco, Vector2(vr.end.x + 60, y))
	g.scale = Vector2(-k, k) * 0.9          # jedzie w lewo
	var mid := Vector2(vr.position.x + vr.size.x * 0.62, y)
	if enabled and not _fast():
		Sfx.loop_start("kogut", "sfx_kogut", 0.3)
	var t := g.create_tween()
	t.tween_property(g, "position", mid, 1.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	# hamowanie: przechył do przodu i powrót
	t.parallel().tween_property(g, "rotation", 0.08, 0.3).set_delay(0.8)
	t.tween_property(g, "rotation", -0.03, 0.12)
	t.tween_property(g, "rotation", 0.0, 0.1)
	t.tween_callback(func():
		_bubble(mid + Vector2(-26, -96 * k), "FIUUU! STREFA!", 0.9, 22)
		_sfx("sfx_gwizdek", 0.6))
	t.tween_interval(1.1)
	# zapowiedź odjazdu: odepchnięcie nogą
	t.tween_property(g, "position", mid + Vector2(6, 0), 0.1)
	t.tween_property(g, "position", Vector2(vr.position.x - 80, y), 1.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(g, "rotation", -0.06, 0.3)
	t.tween_callback(func():
		Sfx.loop_stop("kogut")
		g.queue_free())

## Mandat nad głową postaci, która dostała obrażenia od strefy.
func gag_ticket(u: UnitView) -> void:
	if not is_instance_valid(u) or not enabled:
		return
	var p := u.position + Vector2(0, -u.height_px() - 70)
	var tk := _Ticket.new()
	tk.position = p + Vector2(0, 20)
	tk.scale = Vector2.ZERO
	tk.rotation = -0.3
	stage.board.front.add_child(tk)
	var t := tk.create_tween()
	t.tween_property(tk, "scale", Vector2(1.1, 1.1) * stage.k, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(tk, "position", p, 0.14)
	t.parallel().tween_property(tk, "rotation", -0.08, 0.2)
	t.tween_property(tk, "scale", Vector2.ONE * stage.k, 0.08)
	t.tween_interval(0.7)
	t.tween_property(tk, "position", p + Vector2(10, 30), 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(tk, "rotation", 0.4, 0.35)
	t.parallel().tween_property(tk, "modulate:a", 0.0, 0.35)
	t.tween_callback(tk.queue_free)

## Jamnik przebiega chodnikiem i szczeka na owcę.
func gag_dog() -> void:
	var vr := stage.board.view_rect
	var k := stage.k
	var y := minf(stage.base_y + stage.walk_h + 2.0, stage.board.top_edge_at(-30, 30) - 2.0)
	var d := BoardArt.sprite("dog", stage.deco, Vector2(vr.position.x - 40, y))
	d.scale = Vector2(k, k) * 0.9
	var mid := Vector2(-stage.board.s * 1.2, y)
	var t := d.create_tween()
	t.tween_method(func(a: float): d.position = Vector2(lerpf(vr.position.x - 40, mid.x, a), y - absf(sin(a * PI * 6.0)) * 4.0), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for j in 2:
		t.tween_property(d, "scale", Vector2(k * 0.9 * 1.1, k * 0.9 * 0.85), 0.06)
		t.tween_property(d, "scale", Vector2(k * 0.9, k * 0.9), 0.1)
		t.tween_callback(func(): _text(d.position + Vector2(24, -36), "HAU!", Color.WHITE, 22, 18, 0.5))
		t.tween_interval(0.25)
	t.tween_callback(func(): d.scale.x = -d.scale.x)
	t.tween_method(func(a: float): d.position = Vector2(lerpf(mid.x, vr.position.x - 60, a), y - absf(sin(a * PI * 6.0)) * 4.0), 0.0, 1.0, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t.tween_callback(d.queue_free)

# ——— małe akcenty ———
func _neon_ko() -> void:
	if not enabled or _fast():
		return
	if stage.neon and _small("neon", 4.0):
		stage.neon.flash_text("OSTATNIA RUNDA!", 2.4)
		_sfx("sfx_neon", 0.4)
	if _small("barman", 6.0):
		_delay(0.3, func(): _barman(false, 1.6))

func _barman(tray: bool, hold: float) -> void:
	var b := stage.barman
	if b == null:
		return
	var home: Vector2 = b.get_meta("home")
	var fk := stage.fac_k * 0.95
	b.texture = BoardArt.tex("barman_tray" if tray else "barman")
	b.offset = -BoardArt.anchor("barman_tray" if tray else "barman")
	b.visible = true
	b.position = home + Vector2(-14, 0)
	b.scale = Vector2(fk * 0.9, fk * 0.9)
	b.modulate.a = 0.0
	var t := b.create_tween()
	t.tween_property(b, "modulate:a", 1.0, 0.1)
	t.parallel().tween_property(b, "position", home, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(b, "scale", Vector2(fk, fk), 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	# kiwa głową z uznaniem (2 razy, łuk)
	for j in 2:
		t.tween_property(b, "rotation", 0.1, 0.14).set_trans(Tween.TRANS_SINE)
		t.tween_property(b, "rotation", -0.04, 0.16).set_trans(Tween.TRANS_SINE)
	t.tween_property(b, "rotation", 0.0, 0.1)
	t.tween_interval(hold)
	t.tween_property(b, "position", home + Vector2(-14, 0), 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(b, "modulate:a", 0.0, 0.18)
	t.tween_callback(func(): b.visible = false)

func _lamp_flicker(i: int) -> void:
	if stage.lamps.is_empty() or not _small("latarnia", 3.0):
		return
	var L: Dictionary = stage.lamps[i % stage.lamps.size()]
	var hg: Sprite2D = L.head_glow
	var gg: Sprite2D = L.ground_glow
	var lp: Sprite2D = L.lamp
	_sfx("sfx_neon", 0.3)
	var t := hg.create_tween()
	for a in [0.0, 0.5, 0.0, 0.35, 0.0]:
		t.tween_callback(func():
			hg.visible = a > 0.0; gg.visible = a > 0.0
			lp.modulate = Color(1, 1, 1) if a > 0.0 else Color(0.7, 0.7, 0.8))
		t.tween_interval(0.07)
	t.tween_interval(0.5)
	t.tween_callback(func():
		hg.visible = true; gg.visible = true; lp.modulate = Color.WHITE
		_text(L.node.position + L.head + Vector2(16, -6), "bzzt", Color("fff3c4"), 16, 12, 0.6))

func _shoe_drop() -> void:
	if stage.shoes == null or not _small("but", 999.0):
		return
	var from := stage.shoes.position + Vector2(8, 24)
	var x := from.x + 20.0
	var land := Vector2(x, minf(stage.base_y + stage.walk_h + 10.0, stage.board.top_edge_at(x - 14, x + 14) - 6.0))
	var sh := BoardArt.sprite("shoe", stage.deco, from)
	sh.scale = Vector2(stage.k, stage.k)
	var t := sh.create_tween()
	t.tween_property(sh, "position", land, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.parallel().tween_property(sh, "rotation", 3.6, 0.5)
	t.tween_property(sh, "position", land + Vector2(6, -10), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(sh, "position", land + Vector2(10, 0), 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

## Kibice w witrynach pubu: im mniej graczy, tym więcej kibiców (pojawienie z odbiciem).
func _update_fans() -> void:
	if _units0 == 0:
		_units0 = maxi(2, _units().size() + _outs - 1)
	var want := clampi(_outs * 2, 0, stage.fans.size())
	for i in stage.fans.size():
		var f := stage.fans[i]
		if i < want and not f.visible:
			f.visible = true
			var sc := f.scale
			f.scale = Vector2(sc.x, 0.0)
			var t := f.create_tween()
			t.tween_interval(0.4 + i * 0.12)
			t.tween_property(f, "scale", Vector2(sc.x * 0.9, sc.y * 1.15), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t.tween_property(f, "scale", sc, 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			# machanie szalikiem (pętla)
			var t2 := f.create_tween().set_loops()
			t2.tween_interval(0.2 * i)
			t2.tween_property(f, "rotation", 0.08, 0.3).set_trans(Tween.TRANS_SINE)
			t2.tween_property(f, "rotation", -0.08, 0.3).set_trans(Tween.TRANS_SINE)

func _shake_node(n: Node2D, px: float, dur: float) -> void:
	var p0 := n.position
	var t := n.create_tween()
	var steps := int(dur / 0.05)
	for j in steps:
		var a := px * (1.0 - float(j) / steps)
		t.tween_property(n, "position", p0 + Vector2(a if j % 2 == 0 else -a, 0), 0.05)
	t.tween_property(n, "position", p0, 0.05)

# ——————————————————————————————————————— pomocnicze węzły rysowane
class _Bubble extends Node2D:
	var txt := ""
	var fs := 30
	var flip := false
	func _draw() -> void:
		var tex := BoardArt.tex("bubble")
		if tex == null:
			return
		HoboTheme.fonts()
		var f := HoboTheme.font_title
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var an := BoardArt.anchor("bubble")
		var sz := tex.get_size()
		var sx := maxf(1.0, (w + 40.0) / 168.0) * (-1.0 if flip else 1.0)
		draw_set_transform(Vector2.ZERO, 0, Vector2(sx, 1))
		draw_texture(tex, -an)
		draw_set_transform(Vector2.ZERO)
		var cx := (-an.x + sz.x / 2.0) * sx
		var cy := -an.y + 32.0
		draw_string(f, Vector2(cx - w / 2.0, cy + fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("2b1b10"))

class _Txt extends Node2D:
	var txt := ""
	var col := Color.WHITE
	var fs := 20
	func _draw() -> void:
		HoboTheme.fonts()
		var f := HoboTheme.font_title
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, Vector2(-w / 2, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color("2b1b10"))
		draw_string(f, Vector2(-w / 2, 0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)

class _Ticket extends Node2D:
	func _draw() -> void:
		var tex := BoardArt.tex("ticket")
		if tex == null:
			return
		var an := BoardArt.anchor("ticket")
		draw_texture(tex, -an)
		HoboTheme.fonts()
		var f := HoboTheme.font_title
		var s := "MANDAT −1"
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		draw_string(f, Vector2(-w / 2, -an.y + 33), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("b8241c"))
