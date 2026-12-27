extends SceneTree
## Wypieka rynek do res://assets/world3d/rynek.res (uruchamiać po każdej zmianie world_rynek.gd):
## godot --headless --path godot --script res://ui/three/world_bake.gd

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var d := WorldRynek.new().build()
	var r := WorldBaked.new()
	r.world = d.world
	r.ground = d.ground
	r.glows = d.glows
	r.anchors = d.anchors
	r.tris = d.tris
	var err := ResourceSaver.save(r, WorldView.BAKED, ResourceSaver.FLAG_COMPRESS)
	print("rynek: %d trójkątów, %d świateł, %d ms, zapis=%s" % [d.tris, d.glows.size(), Time.get_ticks_msec() - t0, error_string(err)])
	quit()
