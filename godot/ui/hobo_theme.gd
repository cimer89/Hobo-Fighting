class_name HoboTheme
## Motyw UI w jednym miejscu: kolory, czcionki, style przycisków i paneli.
## Etap 2 (nowa oprawa) podmienia tylko ten plik – logika ekranów z niego korzysta, niczego nie rysuje „na sztywno”.

# ——— paleta ———
const BG := Color("1f150e")
const BG2 := Color("2b1d13")
const PANEL := Color("3a2819")
const PANEL_EDGE := Color("140c06")
const INK := Color("f1ebdd")
const MUTE := Color("b8a58e")
const GOLD := Color("f5bb36")
const GO := Color("f5bb36")
const OK := Color("3ddc84")
const HIT := Color("ff5a4f")
const INFO := Color("7fd4ff")
const MAGIC := Color("b36cff")
const POISON := Color("8fe03a")
const TEAM := {"A": Color("e5484d"), "B": Color("3e8ef7")}   # jak Rules.TEAM_COLORS
const TEAM_NAME := {"A": "Drużyna A", "B": "Drużyna B"}
# bezpieczne marginesy (wycięcie aparatu / pasek gestów)
const SAFE_TOP := 80
const SAFE_BOTTOM := 48

# kolory planszy (tymczasowe – w etapie 2 „starówka przy pubie”)
const TILE := Color("a39c8e")
const TILE_ALT := Color("aca597")
const TILE_EDGE := Color("4a3f33")
const TILE_SIDE := Color("6b5f50")
const TILE_LINE := Color("e8e0cc", 0.5)
const ZONE := Color("d0574b")
const HL_MOVE := Color("3ddc84")
const HL_ATK := Color("ff5a4f")
const HL_PICK := Color("ffd84a")
const HL_MAGIC := Color("b36cff")
const HL_INFO := Color("7fd4ff")
const FOG := Color(0.12, 0.13, 0.18, 0.45)      # zasłona mgły na polach
const REVEAL := Color("fff3c4")                # błysk ujawnionego pola

# rozmiary pod kciuk (px w układzie 720×1440)
const BTN_H := 96
const BTN_H_SMALL := 72
const RADIUS := 18
const PAD := 20

static var _theme: Theme
static var font_title: Font
static var font_bold: Font
static var font_body: Font

static func fonts() -> void:
	if font_title:
		return
	font_title = load("res://assets/fonts/Anton-Regular.ttf")
	font_bold = load("res://assets/fonts/Poppins-Bold.ttf")
	font_body = load("res://assets/fonts/Poppins-Medium.ttf")

static func sb(col: Color, edge: Color = PANEL_EDGE, radius: int = RADIUS, border: int = 4, shadow: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 0
	s.shadow_offset = Vector2(0, shadow)
	if shadow > 0:
		s.border_width_bottom = border + shadow / 2
	s.content_margin_left = 18; s.content_margin_right = 18
	s.content_margin_top = 10; s.content_margin_bottom = 10
	s.anti_aliasing = true
	return s

static func theme() -> Theme:
	if _theme:
		return _theme
	fonts()
	var t := Theme.new()
	t.default_font = font_body
	t.default_font_size = 30
	# przyciski
	for kind in ["Button"]:
		t.set_stylebox("normal", kind, sb(Color("54402d")))
		t.set_stylebox("hover", kind, sb(Color("634c36")))
		t.set_stylebox("pressed", kind, sb(Color("3d2e20"), PANEL_EDGE, RADIUS, 4, 2))
		t.set_stylebox("disabled", kind, sb(Color("2e2218"), Color("1a120b")))
		t.set_stylebox("focus", kind, StyleBoxEmpty.new())
		t.set_color("font_color", kind, INK)
		t.set_color("font_hover_color", kind, INK)
		t.set_color("font_pressed_color", kind, GOLD)
		t.set_color("font_disabled_color", kind, Color(MUTE, 0.5))
		t.set_font("font", kind, font_bold)
		t.set_font_size("font_size", kind, 30)
	t.set_stylebox("panel", "PanelContainer", sb(PANEL))
	t.set_stylebox("panel", "Panel", sb(PANEL))
	t.set_color("font_color", "Label", INK)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.85))
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 14)
	t.set_constant("h_separation", "GridContainer", 12)
	t.set_constant("v_separation", "GridContainer", 12)
	_theme = t
	return t

# ——— fabryki widżetów ———
static func button(text: String, kind := "normal", h := BTN_H, fs := 32) -> Button:
	theme()
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_size_override("font_size", fs)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	match kind:
		"go": _btn_col(b, GO, PANEL_EDGE, Color("2a1606"))
		"ok": _btn_col(b, Color("2f9e5b"), PANEL_EDGE, INK)
		"danger": _btn_col(b, Color("b8382f"), PANEL_EDGE, INK)
		"ghost": _btn_col(b, Color("3a2819"), Color("5a4430"), MUTE)
	return b

static func color_button(b: Button, col: Color, on := false) -> void:
	_btn_col(b, col.darkened(0.25) if not on else col, GOLD if on else PANEL_EDGE, INK)

static func _btn_col(b: Button, col: Color, edge: Color, font: Color) -> void:
	b.add_theme_stylebox_override("normal", sb(col, edge))
	b.add_theme_stylebox_override("hover", sb(col.lightened(0.08), edge))
	b.add_theme_stylebox_override("pressed", sb(col.darkened(0.15), edge, RADIUS, 4, 2))
	b.add_theme_stylebox_override("disabled", sb(col.darkened(0.55), edge.darkened(0.3)))
	b.add_theme_color_override("font_color", font)
	b.add_theme_color_override("font_hover_color", font)
	b.add_theme_color_override("font_pressed_color", font)

static func label(text: String, fs := 30, col := INK, align := HORIZONTAL_ALIGNMENT_CENTER, bold := false) -> Label:
	theme()
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	if bold:
		l.add_theme_font_override("font", font_bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func title(text: String, fs := 72, col := GOLD) -> Label:
	var l := label(text, fs, col)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF      # tytuły w jednej linii (w HBox nie zwężają się do zera)
	l.add_theme_font_override("font", font_title)
	l.add_theme_constant_override("outline_size", maxi(8, fs / 7))
	l.add_theme_color_override("font_outline_color", PANEL_EDGE)
	return l

static func panel(col := PANEL) -> PanelContainer:
	theme()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", sb(col))
	return p
