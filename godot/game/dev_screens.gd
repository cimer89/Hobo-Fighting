extends SceneTree
## Zrzuty ekranów kluczowych widoków (wymaga okna – uruchamiać przez xvfb-run):
## xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://game/dev_screens.gd
## PNG trafiają do res://docs/screens/.

const OUT := "res://docs/screens/"
var _flow: GameFlow
var _seen := {}
var _n := 0
var _busy := false

func _initialize() -> void:
	GameFlow.auto_cfg = {"n": 4, "teams": false, "human": [true, true, false, false], "robot": true, "speed": 1.0,
		"robot_delay": 1.2, "from_menu": true, "seed": "zrzuty3", "fog": true}
	_flow = load("res://ui/main.tscn").instantiate()
	_flow.screen_ready.connect(_on_screen)
	_flow.anim_event.connect(_on_anim)
	_flow.game_finished.connect(_on_end)
	root.add_child(_flow)

func _on_screen(name: String) -> void:
	if name == "plan" and _seen.has("plan") and not _seen.has("plan2"):
		name = "plan2"
	if _seen.has(name):
		return
	_seen[name] = true
	_shot(name, 0.7)

func _on_anim(k: String) -> void:
	if k == "atk" and not _seen.has("fog_reveal"):
		# pokaz warstwy mgły: schowaj wszystkich poza G1 i odsłoń pola wokół G1 (sama logika mgły – core/fog.gd)
		_seen["fog_reveal"] = true
		var me: String = _flow.m.players[0].id
		_flow.fog_show_only([me], true)
		_flow.fog_reveal(Eng.neighbors(_flow.m.players[0].pos, _flow.m.br))
		_shot("fog_reveal", 0.25)
		await create_timer(1.0).timeout
		_flow.fog_show_only(_flow.units.keys(), true)
		return
	if k in ["atk", "dmg", "charge", "out", "summon", "puddle"] and not _seen.has("anim_" + k):
		_seen["anim_" + k] = true
		_shot("anim_" + k, 0.32)

func _shot(name: String, delay: float) -> void:
	await create_timer(delay).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	_n += 1
	var path := OUT + "%02d_%s.png" % [_n, name]
	img.save_png(ProjectSettings.globalize_path(path))
	print("ZRZUT: ", path, " ", img.get_size())

func _on_end(_r: String) -> void:
	await create_timer(2.0).timeout
	await process_frame
	# ekran koła bonusów (w grze wyłączony stałą WHEEL_ENABLED – tu pokazujemy sam ekran)
	var p = _flow.m.players[0]
	p.alive = true
	_flow._wheel(p.id)
	_shot("wheel_spin", 1.0)
	await create_timer(4.0).timeout
	_shot("wheel_result", 0.1)
	await create_timer(2.0).timeout
	quit(0)
