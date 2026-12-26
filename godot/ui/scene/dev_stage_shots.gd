extends SceneTree
## Zrzuty planszy starówki (układ, panele, gagi, strefa). Wymaga okna:
## xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://ui/scene/dev_stage_shots.gd -- 4
## Argument: liczba graczy (4 = promień 3, 2 = promień 2), opcjonalnie wysokość ekranu (np. 1600). PNG: res://docs/screens/plansza_*.png

const OUT := "res://docs/screens/"
var _flow: GameFlow
var _n := 4
var _tag := "r3"
var _plans := 0
var _seen := {}
var _gags_done := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_int():
		_n = int(args[0])
	if args.size() > 1 and args[1].is_valid_int():
		root.get_window().size = Vector2i(720, int(args[1]))
		root.content_scale_size = Vector2i(720, 1440)
		_tag = "h" + args[1]
	else:
		_tag = "r3" if _n > 2 else "r2"
	StreetGags.force = true
	if args.has("pasterz"):
		# ścieżka rewanżu: stałe postacie (Pasterz = 4 akcje w panelu, Długi = 3 fazy), „ludzie” sterowani automatem
		_tag = "pasterz"
		GameFlow.rematch = {"n": 4, "teams": false, "human": [true, true, true, false], "picks": ["Pasterz", "Długi", "Byku", "Truchel"], "fog": false}
		_flow = load("res://ui/main.tscn").instantiate()
		_flow.screen_ready.connect(_on_screen)
		_flow.game_finished.connect(func(_r): _finish())
		root.add_child(_flow)
		_flow.robot = true
		create_timer(40.0, true, false, true).timeout.connect(_finish)
		return
	GameFlow.auto_cfg = {"n": _n, "teams": false, "human": [true, true, true, true] if _n > 2 else [true, true, false, false],
		"robot": true, "speed": 1.0, "robot_delay": 0.9, "seed": "plansza" + str(_n), "fog": false}
	_flow = load("res://ui/main.tscn").instantiate()
	_flow.screen_ready.connect(_on_screen)
	_flow.anim_event.connect(_on_anim)
	_flow.game_finished.connect(func(_r): _finish())
	root.add_child(_flow)
	create_timer(70.0, true, false, true).timeout.connect(_finish)

func _on_screen(name: String) -> void:
	if name != "plan":
		return
	_plans += 1
	if _plans <= (6 if _tag == "pasterz" else 4):
		var ch := ""
		for p in _flow.m.players:
			if not p.is_bot:
				ch = Eng.short_name(p.ch) if ch == "" else ch
		_shot("%s_plan%d" % [_tag, _plans], 0.35)
	if _plans == 1 and not _gags_done and _n > 2:
		_gags_done = true
		_gag_shots()

func _gag_shots() -> void:
	await create_timer(0.6, true, false, true).timeout
	var g: StreetGags = _flow.board.stage.gags
	g.gag_grandma()
	await _shot("%s_gag_babcia" % _tag, 0.75)
	g.gag_pigeons()
	await _shot("%s_gag_golebie" % _tag, 0.55)
	g.gag_cat()
	await _shot("%s_gag_kot" % _tag, 0.5)
	_flow.board.set_zone(1)
	await _shot("%s_strefa_wjazd" % _tag, 1.5)
	await _shot("%s_strefa" % _tag, 1.6)
	g.gag_sleeper()
	g._neon_ko()
	await _shot("%s_gag_lawka_neon" % _tag, 0.6)
	# pozostałe gagi (pokrycie ścieżek kodu + zrzut zbiorczy)
	g.gag_cart(); g.gag_cone(); g.gag_bottles(); g.gag_steam(); g.gag_mug(); g._lamp_flicker(0); g._shoe_drop()
	var u: UnitView = _flow.units.values()[0]
	g.gag_ticket(u)
	await _shot("%s_gag_inne" % _tag, 0.45)
	g.gag_cat_nose(); g.gag_dog(); g.gag_guard(); g._update_fans(); g._outs = 2; g._update_fans()
	for i in 3:
		g._new_round()
	await _shot("%s_gag_pies_kibice" % _tag, 1.0)
	g.on_game_end()
	await _shot("%s_koniec" % _tag, 1.2)

func _on_anim(k: String) -> void:
	if k in ["atk", "dmg", "out"] and not _seen.has(k):
		_seen[k] = true
		_shot("%s_anim_%s" % [_tag, k], 0.3)

func _shot(name: String, delay: float) -> void:
	await create_timer(delay, true, false, true).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var path := OUT + "plansza_%s.png" % name
	img.save_png(ProjectSettings.globalize_path(path))
	print("ZRZUT: ", path, " ", img.get_size())

func _finish() -> void:
	await create_timer(0.5, true, false, true).timeout
	quit(0)
