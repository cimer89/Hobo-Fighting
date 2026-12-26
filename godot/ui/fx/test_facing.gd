extends SceneTree
## Test kierunków postaci (headless):
##   godot --headless --path godot --script res://ui/fx/test_facing.gd
## Dla każdej postaci i każdego z 6 kierunków heksa sprawdza: kierunek (d = (6 − dir_index) % 6), wybraną klatkę i odbicie
## w spoczynku i w ataku wobec tabeli z assets/ref/facing.json (czytanej tu niezależnie), kotwicę (punkt kotwica_x
## klatki ląduje dokładnie w stopach przy obu odbiciach – brak przeskoku), histerezę na granicy sektorów
## oraz że po ZAKOŃCZONEJ akcji (atak, czar, ruch, skok, szarża, teleport, unik, trafienie) kierunek się nie zmienia.

var fails := 0
var checks := 0

func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		fails += 1
		printerr("BŁĄD: ", msg)

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string("res://assets/ref/facing.json"))
	var tab: Dictionary = data.tabela
	var board := BoardView.new()
	root.add_child(board)
	board.setup(3, 700.0, 800.0)
	var fxl := FxLayer.new()
	fxl.board = board
	board.add_child(fxl)
	Engine.time_scale = 4.0
	var names := ["Wiatrak", "Długi", "Żyleta", "Byku", "Ciotka", "Pasterz", "Truchel", "Sierżant Przemo", "Owca"]
	var origin := [0, 0]
	for ch in names:
		var u := UnitView.new()
		u.setup("t_" + ch, ch, Color.WHITE, Color.WHITE, board.s * 0.95)
		board.units.add_child(u)
		u.hex = origin
		u.position = board.pos_of(origin)
		var texs := UnitView.textures(ch)
		var per: Dictionary = data.get(ch, {})
		for i in 6:
			var exp_d := (6 - i) % 6
			for dist in [1, 2, 3]:
				var tgt := [Hexes.DIRS[i][0] * dist, Hexes.DIRS[i][1] * dist]
				u.face_dir((exp_d + 3) % 6)
				u.face_point(board.pos_of(tgt))
				_ok(u.dir == exp_d, "%s: face_point dir_index %d (odl. %d) -> %d, oczekiwano %d" % [ch, i, dist, u.dir, exp_d])
				u.face_dir((exp_d + 3) % 6)
				u.face_hex(origin, tgt)
				_ok(u.dir == exp_d, "%s: face_hex dir_index %d -> %d" % [ch, i, u.dir])
			for atk in [false, true]:
				u.face_dir(exp_d)
				u.set_pose_attack(atk)
				var e: Array = tab["atak" if atk else "stoi"][str(exp_d)]
				var frame := int(e[0])
				var flip := int(e[1])
				_ok(u.body.texture == texs[frame], "%s d%d %s: klatka %s, oczekiwano %d" % [ch, exp_d, "atak" if atk else "stoi", u.body.texture.resource_path.get_file(), frame])
				_ok(int(signf(u.body.scale.x)) == flip, "%s d%d %s: odbicie %d, oczekiwano %d" % [ch, exp_d, "atak" if atk else "stoi", int(signf(u.body.scale.x)), flip])
				# kotwica: punkt (kotwica_x · szer., dol_y · wys.) tekstury musi trafić w stopy (0,0) węzła body
				var fr: Dictionary = per.get(str(frame), {})
				var ax := float(fr.get("kotwica_x", -1.0))
				var ay := float(fr.get("dol_y", 1.0))
				if ax >= 0.0:
					var t: Texture2D = u.body.texture
					var pt := u.body.transform * (Vector2(t.get_width() * ax, t.get_height() * ay) + u.body.offset)
					_ok(pt.length() < 0.01, "%s klatka %d: kotwica poza stopami (%.3f, %.3f)" % [ch, frame, pt.x, pt.y])
			u.set_pose_attack(false)
		# histereza: cel „pomiędzy” sektorami ([1,1] – dokładnie na granicy d0/d1) nie przestawia obecnego kierunku
		u.face_dir(0); u.face_point(board.pos_of([1, 1]))
		_ok(u.dir == 0, "%s: histereza [1,1] z d0 -> %d" % [ch, u.dir])
		u.face_dir(1); u.face_point(board.pos_of([1, 1]))
		_ok(u.dir == 1, "%s: histereza [1,1] z d1 -> %d" % [ch, u.dir])
		u.queue_free()
	await process_frame
	# —— po zakończonej akcji kierunek się nie zmienia (i postać wraca do spoczynku)
	var acts := ["attack", "cast", "walk", "jump", "charge", "teleport", "dodge", "hit_after_attack"]
	for ch in names:
		# wszystkie kierunki i akcje jednej postaci naraz (szybciej), każda na osobnym egzemplarzu
		var runs := []
		for i in 6:
			var exp_d := (6 - i) % 6
			for act in acts:
				var u := UnitView.new()
				u.setup("a_%s_%d_%s" % [ch, i, act], ch, Color.WHITE, Color.WHITE, board.s * 0.95)
				board.units.add_child(u)
				u.hex = origin
				u.position = board.pos_of(origin)
				u.face_dir((exp_d + 2) % 6)
				var tgt := board.pos_of([Hexes.DIRS[i][0] * 2, Hexes.DIRS[i][1] * 2])
				var r := {"u": u, "d": exp_d, "act": act, "impact": -1}
				runs.append(r)
				_act(r, tgt)
		await create_timer(2.6).timeout     # akcje + bezwładność i powrót w tle
		for r in runs:
			var u: UnitView = r.u
			var exp_d: int = r.d
			_ok(r.impact == exp_d, "%s %s d%d: kierunek w chwili akcji %d" % [ch, r.act, exp_d, r.impact])
			_ok(u.dir == exp_d, "%s %s d%d: kierunek po akcji %d (obrót po akcji!)" % [ch, r.act, exp_d, u.dir])
			var e: Array = Facing.entry(ch, false, exp_d)
			_ok(u.frame_index() == int(e[0]) and int(signf(u.body.scale.x)) == int(e[1]), "%s %s d%d: klatka spoczynku %d/%d" % [ch, r.act, exp_d, u.frame_index(), int(signf(u.body.scale.x))])
			_ok(u.at_rest(), "%s %s d%d: postać nie wróciła do spoczynku (rig %s %s %.2f)" % [ch, r.act, exp_d, u.rig.position, u.rig.scale, u.rig.rotation])
			u.queue_free()
	await create_timer(2.0).timeout
	_ok(not fxl.busy(), "efekty nie wygasły po akcjach (aktywne %d, cząsteczki %d)" % [fxl.active_count(), fxl.parts.count()])
	Engine.time_scale = 1.0
	print("TEST_FACING: %d/%d OK" % [checks - fails, checks])
	quit(1 if fails > 0 else 0)

func _act(r: Dictionary, tgt: Vector2) -> void:
	var u: UnitView = r.u
	match r.act:
		"attack": await u.attack(tgt)
		"cast": await u.cast(tgt)
		"walk": await u.walk_to(tgt)
		"jump": await u.jump_to(tgt, true)
		"charge": await u.charge_to(tgt, 0.5)
		"teleport": await u.teleport_to(tgt)
		"dodge": await u.dodge_to(tgt)
		"hit_after_attack":
			await u.attack(tgt)
			u.hit(u.position + (tgt - u.position) * 2.0, 2.0)
	r.impact = u.dir
