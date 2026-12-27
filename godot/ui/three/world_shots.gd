extends SceneTree
## Zrzuty planszy 3D w trakcie prawdziwej partii (robot) + pomiar wydajności. Wymaga okna (xvfb):
## xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot
##   --script res://ui/three/world_shots.gd -- [n_graczy] [mgla:0/1] [przedrostek] [jakosc 0/1]
## PNG: res://docs/screens/rynek3d_<przedrostek>_<nn>_<nazwa>.png; na końcu: średni czas klatki, draw calle, trójkąty.

const OUT := "res://docs/screens/"
var _flow: GameFlow
var _seen := {}
var _n := 0
var _pre := "gra"
var _ft: Array = []
var _dc: Array = []
var _tri: Array = []
var _measure := false

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var n := int(a[0]) if a.size() > 0 else 4
	var fog := a.size() > 1 and a[1] == "1"
	_pre = a[2] if a.size() > 2 else "gra"
	Board3D.quality = int(a[3]) if a.size() > 3 else 1
	GameFlow.auto_cfg = {"n": n, "teams": false, "human": [true, false, false, false], "robot": true, "speed": 1.0,
		"robot_delay": 0.6, "seed": "rynek3d", "fog": fog, "from_menu": _pre == "mgla"}
	_flow = load("res://ui/main.tscn").instantiate()
	_flow.screen_ready.connect(_on_screen)
	_flow.anim_event.connect(_on_anim)
	_flow.game_finished.connect(_on_end)
	root.add_child(_flow)
	create_timer(240.0).timeout.connect(func(): _report(); quit(0))

func _on_screen(name: String) -> void:
	if name in ["menu", "place", "plan", "summary"] and not _seen.has(name):
		_seen[name] = true
		_shot(name, 0.8)
		if name == "plan":
			_measure = true

func _on_anim(k: String) -> void:
	if k in ["atk", "dmg", "charge", "out", "summon", "puddle", "drone", "jump", "tele"] and not _seen.has("anim_" + k):
		_seen["anim_" + k] = true
		_shot("anim_" + k, 0.25)

func _process(delta: float) -> bool:
	if _measure and _flow and _flow.board is Board3D:
		_ft.append(delta * 1000.0)
		var st: Dictionary = (_flow.board as Board3D).render_stats()
		_dc.append(int(st.get("draw_calls", 0)) + int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)) * 0)
		_tri.append(int(st.get("tris", 0)))
	return false

func _shot(name: String, delay: float) -> void:
	await create_timer(delay).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	_n += 1
	var path := OUT + "rynek3d_%s_%02d_%s.png" % [_pre, _n, name]
	img.save_png(ProjectSettings.globalize_path(path))
	print("ZRZUT: ", path)

func _report() -> void:
	if _ft.is_empty():
		print("POMIAR: brak danych")
		return
	var s := 0.0
	for v in _ft:
		s += v
	var dcm := 0; var trm := 0
	for v in _dc:
		dcm = maxi(dcm, v)
	for v in _tri:
		trm = maxi(trm, v)
	var tot := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("POMIAR: klatek %d, średnio %.2f ms, draw calle 3D maks %d (cały ekran teraz %d), trójkąty 3D maks %d" % [_ft.size(), s / _ft.size(), dcm, tot, trm])

func _on_end(_r: String) -> void:
	await create_timer(2.5).timeout
	await _shot("koniec", 0.1)
	_report()
	quit(0)
