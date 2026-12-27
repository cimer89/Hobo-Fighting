class_name WorldBaked
extends Resource
## Wypieczony rynek (WorldRynek.build) – ładowany zamiast budowania w locie (szybszy start na telefonie).
## Odświeżenie: godot --headless --path godot --script res://ui/three/world_bake.gd

@export var world: ArrayMesh
@export var ground: ArrayMesh
@export var glows: Array = []
@export var anchors: Dictionary = {}
@export var tris := 0
