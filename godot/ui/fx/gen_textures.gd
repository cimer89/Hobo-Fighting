extends SceneTree
## Generuje małe tekstury cząsteczek do res://assets/fx/ (32×32, RGBA): soft.png (miękka poświata/dym), dot.png (kropka).
## Uruchom: godot --headless --path godot --script res://ui/fx/gen_textures.gd  (potem --import)

func _initialize() -> void:
	FxParticles.make_image(true).save_png(ProjectSettings.globalize_path(FxParticles.SOFT_PATH))
	FxParticles.make_image(false).save_png(ProjectSettings.globalize_path(FxParticles.DOT_PATH))
	print("FX: zapisano ", FxParticles.SOFT_PATH, " i ", FxParticles.DOT_PATH)
	quit(0)
