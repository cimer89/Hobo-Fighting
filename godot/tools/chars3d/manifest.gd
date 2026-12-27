extends SceneTree
## Manifest postaci 3D: godot --headless --path godot --script res://tools/chars3d/manifest.gd  (lub ścieżka bezwzględna)
## Łączy dane z GLB (trójkąty, długości klipów, kości, punkty) z metadanymi z Blendera (zdarzenia, prędkości).
const DIR := "res://assets/chars3d/"
const META := "/home/claude/hobo-fighting/godot/tools/chars3d/meta/"
const CHARS := ["wiatrak", "dlugi", "zyleta", "byku", "ciotka", "pasterz", "truchel", "przemo", "owca"]

func _initialize() -> void:
	var out := {"version": 1, "fps": 30, "forward": "+Z", "unit": "m",
		"note": "Modele 3D malowane (Hunyuan3D -> remesh/decymacja -> bake tekstury 1024 + filtr olejny). Przód = +Z. Stopy w (0,0,0).",
		"attach": {"hand_r": "RightHand", "hand_l": "LeftHand", "muzzle": "Muzzle", "head_top": "HeadTop"},
		"props": {}, "chars": {}}
	for k in CHARS:
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(META + k + "_anim.json"))
		var bmeta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(META + k + "_base.json"))
		var sc: Node = (load(DIR + k + ".glb") as PackedScene).instantiate()
		var ap := sc.find_child("AnimationPlayer", true, false) as AnimationPlayer
		var sk := sc.find_child("Skeleton3D", true, false) as Skeleton3D
		var tris := 0
		var tex := 0
		var meshes := []
		for mi in sc.find_children("*", "MeshInstance3D", true, false):
			var m: Mesh = (mi as MeshInstance3D).mesh
			for s in m.get_surface_count():
				var arr := m.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				tris += idx.size() / 3 if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
				var mat := m.surface_get_material(s) as BaseMaterial3D
				if mat and mat.albedo_texture: tex = mat.albedo_texture.get_width()
			meshes.append(String(mi.name))
		var anims := {}
		for a in ap.get_animation_list():
			var an := ap.get_animation(a)
			var md: Dictionary = meta["anims"].get(a, {})
			anims[a] = {"len": snappedf(an.length, 0.001), "loop": md.get("loop", false), "events": md.get("events", {})}
		var pts := {}
		var amap := {"hand_r": "RightHand", "hand_l": "LeftHand", "muzzle": "Muzzle", "head_top": "HeadTop"}
		if k == "owca": amap = {"hand_r": "Muzzle", "hand_l": "Muzzle", "muzzle": "Muzzle", "head_top": "HeadTop"}
		for p in amap:
			var bi := sk.find_bone(amap[p])
			if bi >= 0:
				var o := sk.get_bone_global_rest(bi).origin
				pts[p] = {"bone": amap[p], "rest": [snappedf(o.x, 0.001), snappedf(o.y, 0.001), snappedf(o.z, 0.001)]}
		var e := {"file": k + ".glb", "tris": tris, "texture_px": tex, "bones": sk.get_bone_count(), "meshes": meshes,
			"height": bmeta.get("H", 1.8), "bytes": FileAccess.get_file_as_bytes(DIR + k + ".glb").size(),
			"walk_speed": meta.get("walk_speed", 1.0), "anims": anims, "points": pts}
		if meta.has("charge_speed"): e["charge_speed"] = meta["charge_speed"]
		out["chars"][k] = e
		sc.free()
	out["props"] = {"dron": {"file": "dron.glb", "rotors": ["rotor_0", "rotor_1", "rotor_2", "rotor_3"]},
		"fiolka": {"file": "fiolka.glb"}}
	var f := FileAccess.open(DIR + "manifest.json", FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "  "))
	f.close()
	print("MANIFEST ok")
	quit()
