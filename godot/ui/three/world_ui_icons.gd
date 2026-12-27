class_name WorldUiIcons
extends RefCounted
## Ikony akcji (ElevenLabs, assets/ui/gen/ikony – styl kreskówkowy z grubym konturem, pasuje do toon 3D) na przyciskach
## panelu akcji. Ikona nad napisem, max 44 px – przycisk zostaje tej samej wysokości (PLANSZA-LAYOUT bez zmian).

const DIR := "res://assets/ui/gen/ikony/"
## napis akcji (Rules.actions) -> plik ikony
const BY_LABEL := {"Ruch": "ik_ruch", "Skok": "ik_skok", "Szarża": "ik_szarza", "Ruch owcy": "ik_owca_ruch",
	"Przywołaj": "ik_owca_przywolaj", "Szarża owcy": "ik_owca_szarza", "Teleport": "ik_teleport", "Kałuża": "ik_kaluza",
	"Pistolet": "ik_atak", "Atak": "ik_atak"}
const BY_TYPE := {"move": "ik_ruch", "atk": "ik_atak", "drone": "ik_dron", "summon": "ik_owca_przywolaj", "smove": "ik_owca_ruch"}

static var _cache := {}

static func tex(name: String) -> Texture2D:
	if not _cache.has(name):
		var p := DIR + name + ".png"
		_cache[name] = load(p) if ResourceLoader.exists(p) else null
	return _cache[name]

static func for_action(a: Dictionary) -> Texture2D:
	var lab := str(a.get("label", ""))
	if lab.begins_with("Dron"):
		return tex("ik_dron")
	if BY_LABEL.has(lab):
		return tex(BY_LABEL[lab])
	return tex(BY_TYPE.get(str(a.get("t", "")), "ik_atak"))

## Ikona na przycisku (nad napisem). Wyłączony przycisk – ikona przygaszona przez motyw przycisku.
static func decorate(b: Button, t: Texture2D, px := 44) -> void:
	if t == null or b == null:
		return
	b.icon = t
	b.expand_icon = false
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	b.add_theme_constant_override("icon_max_width", px)
	b.add_theme_color_override("icon_disabled_color", Color(1, 1, 1, 0.35))
