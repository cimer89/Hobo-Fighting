extends SceneTree
## Zrzuty przebiegu w scenariuszu jak na zrzutach starej wersji (docs/screens/stara): Wiatrak kontra Długi na jednym
## telefonie – menu, wybór, VS, rozstawienie, planowanie krok po kroku (ruch → 0,0, atak płn.-wschód; Długi 3× atak
## zachód), przegląd planu, przekazanie, rozegranie, koniec rundy, wyniki. Wymaga okna:
## xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://game/dev_plan_shots.gd
## PNG: res://docs/screens/plan3d_NN_rodzaj.png (zestawienia: tools/porownanie.py)
## Wariant „-- pasterz”: Pasterz (przywołanie owcy, szarża owcy) kontra Byku (skok o 2 pola, szarża) – plan3d_b_*.png.

var OUT := "res://docs/screens/plan3d_"
static var variant := ""
const CAP := {"plan": 12, "plan_review": 2, "handover": 6, "select": 4, "place": 2, "place_confirm": 2}
var _flow: GameFlow
var _count := {}
var _n := 0
var _anim := {}

class ShotFlow extends GameFlow:
	var script_plans := {
		"Wiatrak": [["act", "move"], ["hex", [0, 0]], "ok", ["act", "atk"], ["hex", [1, -1]], "ok", "go"],
		"Długi": [["act", "atk"], ["hex", [0, -1]], "ok", ["act", "atk"], ["hex", [0, -1]], "ok", ["act", "atk"], ["hex", [0, -1]], "ok", "go"],
		"Pasterz": [["act", "summon"], ["hex", [0, 0]], "ok", ["act", "atk"], ["hex", [1, -1]], "ok", "go"],
		"Byku": [["act", "move"], ["hex", [-1, 1]], "ok", ["act", "atk"], ["hex", [0, 1]], "ok", "go"],
	}
	func _robot(kind: String, ctx: Dictionary):
		if kind == "place":
			return ["hex", [-1, 0] if ctx.p.ch in ["Wiatrak", "Pasterz"] else [1, -1]]
		if (kind == "plan" or kind == "plan_review") and m.round == 1:
			var ch: String = ctx.p.ch
			var lst: Array = script_plans.get(ch, [])
			if not lst.is_empty():
				return lst.pop_front()
		return super._robot(kind, ctx)

func _initialize() -> void:
	variant = "pasterz" if "pasterz" in OS.get_cmdline_user_args() else ""
	if variant != "":
		OUT = "res://docs/screens/plan3d_b_"
	for f in DirAccess.get_files_at("res://docs/screens/"):
		if f.begins_with(OUT.get_file()) and (variant != "" or not f.begins_with("plan3d_b_")):
			DirAccess.remove_absolute(ProjectSettings.globalize_path("res://docs/screens/" + f))
	GameFlow.auto_cfg = {"n": 2, "teams": false, "human": [true, true, false, false], "robot": true, "speed": 1.0,
		"robot_delay": 1.3, "from_menu": variant == "", "seed": "stara", "fog": false, "picks": ["Wiatrak", "Długi"] if variant == "" else ["Pasterz", "Byku"]}
	_flow = ShotFlow.new()
	_flow.screen_ready.connect(_on_screen)
	_flow.anim_event.connect(_on_anim)
	_flow.game_finished.connect(_on_end)
	root.add_child(_flow)
	_flow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)   # jak w main.tscn (węzeł z kodu, nie ze sceny)

func _on_screen(name: String) -> void:
	if variant != "" and name in ["summary", "results"]:
		quit(0)
		return
	if variant != "" and not (name in ["plan", "plan_review"]):
		return
	var c := int(_count.get(name, 0)) + 1
	_count[name] = c
	if c > int(CAP.get(name, 1)):
		return
	_shot(name + ("%d" % c if c > 1 else ""), 0.85)

func _on_anim(k: String) -> void:
	if variant != "":
		return
	if k in ["phase", "move", "atk", "dmg"] and not _anim.has(k):
		_anim[k] = true
		_shot("anim_" + k, 0.3 if k != "phase" else 0.2)

func _shot(name: String, delay: float) -> void:
	await create_timer(delay).timeout
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	_n += 1
	var path := OUT + "%02d_%s.png" % [_n, name]
	img.save_png(ProjectSettings.globalize_path(path))
	print("ZRZUT: ", path)

func _on_end(_r: String) -> void:
	await create_timer(2.5).timeout
	_shot("end", 0.1)
	await create_timer(1.0).timeout
	quit(0)
