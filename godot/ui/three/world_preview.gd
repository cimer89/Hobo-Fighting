extends SceneTree
## Podgląd rynku 3D bez gry (zrzut): xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3
## --resolution 720x1440 --path godot --script res://ui/three/world_preview.gd -- [promień] [plik]
var b: Board3D
func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var br := int(args[0]) if args.size() > 0 else 3
	var out := args[1] if args.size() > 1 else "res://docs/screens/rynek3d_preview.png"
	var w := Node2D.new()
	root.add_child(w)
	b = Board3D.new()
	w.add_child(b)
	var vs := Vector2(720, 1440)
	w.position = b.fit_screen(br, vs, 200.0, 500.0)
	b.set_hl([0, 0], HoboTheme.HL_PICK, "", true)
	for h in Eng.neighbors([0, 0], br):
		b.set_hl(h, HoboTheme.HL_MOVE)
	b.set_hl([2, -1], HoboTheme.HL_ATK)
	b.set_puddles([{"h": [-2, 1], "active": true}])
	if args.size() > 2 and args[2] == "fog":
		b.set_fog(true)
	if args.size() > 2 and args[2] == "zone":
		b.set_zone(br - 1)
	for i in 30:
		await process_frame
	if args.size() > 2 and args[2] == "gagi":
		StreetGags.force = true
		var g := b.gags3
		var shots := [["babcia", func(): g.gag_grandma()], ["golebie", func(): g.gag_pigeons()], ["kot", func(): g.gag_cat()],
			["straz", func(): g.gag_guard()], ["spioch", func(): g.gag_sleeper()], ["koniec", func(): g.on_game_end()]]
		for sh in shots:
			sh[1].call()
			await create_timer(0.75 if sh[0] != "straz" else 1.6).timeout
			root.get_texture().get_image().save_png(ProjectSettings.globalize_path(out.replace(".png", "_" + sh[0] + ".png")))
			await create_timer(2.5).timeout
		quit()
		return
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(out))
	print("stats ", b.render_stats(), " fps ", Engine.get_frames_per_second())
	quit()
