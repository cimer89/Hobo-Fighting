extends SceneTree
## Sonda wywołań rysowania planszy starówki (narzędzie pomiarowe):
## xvfb-run … godot --rendering-driver opengl3 --path godot --script res://ui/scene/dev_dc_probe.gd -- [wariant]
## warianty: all, nodeco, noprops, nostage (samo tło + płyty), noback (bez tła _draw)
var n := 0
var mode := ""
var b: BoardView
func _initialize() -> void:
	mode = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "all"
	var w := Node2D.new()
	root.add_child(w)
	b = BoardView.new()
	w.add_child(b)
	w.position = b.fit_screen(3, Vector2(720, 1440), 200, 500)
func _process(_d: float) -> bool:
	n += 1
	if n == 5:
		var st := b.stage
		match mode:
			"nodeco": st.deco.visible = false
			"noprops": st.props.visible = false
			"nostage": st.visible = false; st.props.visible = false
			"nozone": b.zone_tape.visible = false
			"zone": b.set_zone(1)
	if n == 40:
		print("PROBE ", mode, " draw calls: ", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		return true
	return false
