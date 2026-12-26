extends Control
# Tymczasowy ekran startowy – zastępowany przez właściwe menu (agent UI).
func _ready() -> void:
	var l := Label.new(); l.text = "HOBO FIGHTING"; l.add_theme_font_size_override("font_size", 64)
	l.set_anchors_and_offsets_preset(Control.PRESET_CENTER); add_child(l)
