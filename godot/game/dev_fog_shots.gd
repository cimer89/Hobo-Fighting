extends SceneTree
## Zrzuty trybu MGŁA w prawdziwej partii (robot): rozstawienie, pozycje startowe, przekazanie telefonu, planowanie
## gracza 1 i 2 (inni ukryci), ujawnienie przy ataku, po rundzie (planowanie rundy 2), podsumowanie. Wymaga okna:
## xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot
##   --script res://game/dev_fog_shots.gd [-- bot]
## „bot” – jeden człowiek z botami (widok człowieka), domyślnie jeden telefon: 2 ludzi + 2 boty.
## PNG: res://docs/screens/mgla_NN_nazwa.png; w konsoli: kto jest widoczny na każdym zrzucie (kontrola Mgły).

const OUT := "res://docs/screens/mgla_"
var _flow: GameFlow
var _n := 0
var _cnt := {}
var _pre := ""
var _after_ho := false

func _initialize() -> void:
	var bot := "bot" in OS.get_cmdline_user_args()
	_pre = "bot_" if bot else ""
	for f in DirAccess.get_files_at("res://docs/screens/"):
		if f.begins_with("mgla_" + _pre) and (bot or not f.begins_with("mgla_bot_")):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("res://docs/screens/" + f))
	Board3D.quality = 0
	GameFlow.auto_cfg = {"n": 4, "teams": false, "human": [true, false, false, false] if bot else [true, true, false, false],
		"robot": true, "speed": 1.0, "robot_delay": 0.9, "seed": "mgla3", "fog": true,
		"picks": ["Wiatrak", "Długi", "Byku", "Żyleta"]}
	_flow = load("res://ui/main.tscn").instantiate()
	_flow.screen_ready.connect(_on_screen)
	_flow.anim_event.connect(_on_anim)
	root.add_child(_flow)
	create_timer(200.0).timeout.connect(func(): quit(0))

func _visible_ids() -> Array:
	var out := []
	for id in _flow.units:
		var u = _flow.units[id]
		if u.visible and not u.dead and u.modulate.a > 0.05:
			out.append("%s(%s)" % [id, u.ch])
	return out

func _on_screen(name: String) -> void:
	var want := {"place": 1, "reveal": 1, "handover": 2, "plan": 2, "summary": 1}
	var c := int(_cnt.get(name + str(_flow.m.round if _flow.m else 0), 0)) + 1
	_cnt[name + str(_flow.m.round if _flow.m else 0)] = c
	if _flow.m and _flow.m.round >= 3:
		quit(0)
		return
	if name == "handover":
		_after_ho = true
	if name == "plan" and c != 1 and not _after_ho:
		return
	if name == "plan":
		_after_ho = false
	if name == "plan" or (want.has(name) and c <= int(want[name]) and (_flow.m == null or _flow.m.round == 1)):
		_shot("r%d_%s" % [_flow.m.round if _flow.m else 0, name], 1.0)

func _on_anim(k: String) -> void:
	if k in ["atk", "charge", "puddle"] and int(_cnt.get("anim", 0)) < 3:
		_cnt["anim"] = int(_cnt.get("anim", 0)) + 1
		_shot("r%d_ujawnienie_%s" % [_flow.m.round, k], 0.3)

func _shot(name: String, delay: float) -> void:
	await create_timer(delay).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	_n += 1
	var path := OUT + _pre + "%02d_%s.png" % [_n, name]
	img.save_png(ProjectSettings.globalize_path(path))
	print("ZRZUT: ", path, "  widoczni: ", _visible_ids())
