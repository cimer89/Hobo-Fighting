extends SceneTree
## Sprawdzenie: tryb Mgła wybrany w menu (robot) + gra z botem → czy widok ukrywa bota.
var _flow: GameFlow
var _n := 0
func _initialize() -> void:
	GameFlow.auto_cfg = {"n": 2, "teams": false, "human": [true, false, false, false], "robot": true, "speed": 4.0,
		"robot_delay": 0.05, "seed": "fm1", "fog": true, "from_menu": true}
	_flow = load("res://ui/main.tscn").instantiate()
	_flow.screen_ready.connect(_on_screen)
	root.add_child(_flow)
	create_timer(120.0).timeout.connect(func(): quit(0))
func _on_screen(name: String) -> void:
	if name == "plan" and _n < 3:
		_n += 1
		var vis := []
		for id in _flow.units:
			vis.append("%s:%s" % [id, "UKRYTY" if _flow.units[id].fog_hidden else "widoczny"])
		print("PLAN round=", _flow.m.round, " fog_mode=", _flow.fog_mode, " fogv=", _flow.fogv != null, " ", vis)
		if _n == 3:
			quit(0)
