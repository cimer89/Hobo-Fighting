extends SceneTree
## Zrzuty nowoczesnego menu (wszystkie kroki): docs/screens/menu_nowoczesne_NN_*.png. Wymaga okna:
## xvfb-run -a -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://game/dev_menu_shots.gd

var _n := 0

func _initialize() -> void:
	var nop := func(_v): pass
	var cases := [
		["krok1_wejscie", func(): return Screens.menu(nop, {"step": 1}), 0.3],
		["krok1_tryb", func(): return Screens.menu(nop, {"step": 1}), 1.4],
		["krok2_rodzaj_walki", func(): return Screens.menu(nop, {"step": 2, "dir": 1}), 1.0],
		["krok3_jak_gracie", func(): return Screens.menu(nop, {"step": 3, "fog": true, "dir": 1}), 1.0],
		["krok3_wyciszony", func(): return Screens.menu(nop, {"step": 3, "teams": true, "muted": true, "dir": -1}), 1.0],
		["gracze_jeden_telefon", func(): return Screens.setup(nop, 3, false, [true, true, false, false], false, "hot"), 1.0],
		["gracze_z_botem", func(): return Screens.setup(nop, 2, false, [true, false, false, false], true, "bot"), 1.0],
		["gracze_2na2", func(): return Screens.setup(nop, 4, true, [true, false, true, false], false, "hot"), 1.0],
		["online", func(): return OnlineScreens.menu(nop, "Piotr", "", null), 1.0],
		["online_dolacz", func(): return OnlineScreens.join(nop, "KR", null), 0.6],
	]
	for c in cases:
		for ch in root.get_children():
			ch.queue_free()
		await process_frame
		var scr: Control = c[1].call()
		root.add_child(scr)
		scr.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await create_timer(c[2]).timeout
		await process_frame
		_n += 1
		var path := "res://docs/screens/menu_nowoczesne_%02d_%s.png" % [_n, c[0]]
		root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path(path))
		print("ZRZUT: ", path)
	quit(0)
