class_name PlanPanel
## Dolny panel planowania (jak w wersji przeglądarkowej): karta gracza (portret + pipsy HP), wskaźnik faz I/II/III
## (zrobione zielone, bieżąca złota), karteczka z podpowiedzią, duże przyciski akcji z ikonami (ruch niebieski,
## atak czerwony, specjalne w kolorze postaci), „← Wróć” + „Zatwierdź fazę N”, rząd awatarów graczy.
## Po ostatniej fazie: przegląd planu („Faza I: … · Faza II: …”, „Plan zapisany.”, „Zmień plan” / dalej).
## Tylko wygląd – przyciski wołają pick.call(wartość), przebieg prowadzi GameFlow._plan_for.

const MOVE := Color("2f74e0")
const ATK := Color("d8392e")
const PAPER := Color("f3e6c4")
const PAPER_INK := Color("3a2614")
const DONE := Color("3f9a4f")
const ROM := ["I", "II", "III"]

static func act_color(t: String, ch: String) -> Color:
	match t:
		"move": return MOVE
		"atk": return ATK
	return Eng.color(ch).lerp(Color("8a4fc7"), 0.25)

static func _card(col := Color("2a1a0f"), edge := Color("140c06")) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := HoboTheme.sb(col, edge, 16, 3, 0)
	sb.content_margin_left = 10; sb.content_margin_right = 10
	sb.content_margin_top = 8; sb.content_margin_bottom = 8
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p

static func _avatar(ch: String, ring: Color, px: int) -> Control:
	var av: Control = Screens._Circle.new()
	av.tex = Screens.avatar(ch)
	av.ring = ring
	av.custom_minimum_size = Vector2(px, px)
	av.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return av

static func _pips(hp: int, w := 150) -> Control:
	var pp: Control = Hud._Pips.new()
	pp.hp = hp
	pp.custom_minimum_size = Vector2(w, 16)
	return pp

## Karta gracza: portret, nazwa postaci, HP.
static func player_card(ch: String, name: String, hp: int, ring: Color) -> PanelContainer:
	var c := _card()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(_avatar(ch, ring, 78))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var nl := HoboTheme.label(Eng.short_name(ch), 28, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	nl.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(nl)
	if name != "":
		var sl := HoboTheme.label(name, 17, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT)
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		v.add_child(sl)
	v.add_child(_pips(hp, 120))
	h.add_child(v)
	c.add_child(h)
	return c

## Wskaźnik faz: kółka I/II/III – zrobione zielone, bieżąca złota, kolejne ciemne.
static func phase_card(phases: int, ph: int) -> PanelContainer:
	var c := _card()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(HoboTheme.label("FAZA", 17, HoboTheme.MUTE))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.alignment = BoxContainer.ALIGNMENT_CENTER
	for i in phases:
		var d := _PhaseDot.new()
		d.txt = ROM[i]
		d.state = 2 if i < ph else (1 if i == ph else 0)
		d.custom_minimum_size = Vector2(44, 44)
		h.add_child(d)
	v.add_child(h)
	c.add_child(v)
	return c

## Karteczka z podpowiedzią (papier, ciemny tusz).
static func note(txt: String) -> PanelContainer:
	var c := _card(PAPER, Color("b39b6b"))
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var l := HoboTheme.label(txt, 19 if txt.length() < 70 else 16, PAPER_INK)
	l.custom_minimum_size = Vector2(150, 0)
	c.add_child(l)
	return c

static func header(ch: String, name: String, hp: int, ring: Color, phases: int, ph: int, hint: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.custom_minimum_size = Vector2(0, 118)
	h.add_child(player_card(ch, name, hp, ring))
	h.add_child(phase_card(phases, ph))
	h.add_child(note(hint))
	return h

## Duży przycisk akcji (kolor wg typu, złota obwódka = wybrana).
static func act_button(label: String, col: Color, on: bool, icon: Texture2D, n: int) -> Button:
	var fs := 40 if n <= 2 else (30 if n == 3 else 21)
	if label.length() > 9 and n >= 3:
		fs = mini(fs, 22)
	var b := HoboTheme.button(label, "normal", 112 if n <= 3 else 120, fs)
	if n >= 3:
		b.clip_text = false
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for st in ["normal", "hover", "pressed", "disabled"]:
		var c := col
		if st == "hover": c = col.lightened(0.08)
		elif st == "pressed": c = col.darkened(0.15)
		elif st == "disabled": c = col.darkened(0.6)
		var sb := HoboTheme.sb(c, HoboTheme.GOLD if on else Color("140c06"), 18, 6 if on else 4, 6)
		if on:
			sb.shadow_color = Color(1.0, 0.85, 0.3, 0.55)
			sb.shadow_size = 8
			sb.shadow_offset = Vector2.ZERO
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.35))
	b.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	b.add_theme_constant_override("outline_size", 6)
	if icon:
		WorldUiIcons.decorate(b, icon, 54 if n <= 2 else 40)
		if n <= 2:
			b.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	return b

static func action_row(ch: String, acts: Array, act: String, pick: Callable) -> GridContainer:
	var g := GridContainer.new()
	g.columns = acts.size()
	g.add_theme_constant_override("h_separation", 10)
	for a in acts:
		var b := act_button(a.label, act_color(a.t, ch), a.t == act, WorldUiIcons.for_action(a), acts.size())
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = a.disabled
		b.pressed.connect(pick.bind(["act", a.t]))
		g.add_child(b)
	return g

## „← Wróć” (od fazy II) + „Zatwierdź fazę N” (złoty, gdy wybór kompletny).
static func confirm_row(ph: int, ok: bool, pick: Callable) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	if ph > 0:
		var back := HoboTheme.button("← Wróć", "ghost", 92, 24)
		back.custom_minimum_size.x = 150
		back.add_theme_color_override("font_color", HoboTheme.INK)
		back.pressed.connect(pick.bind("back"))
		h.add_child(back)
	var go := HoboTheme.button("Zatwierdź fazę " + ROM[ph], "go", 92, 36)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.disabled = not ok
	go.add_theme_font_override("font", HoboTheme.font_body)
	go.pressed.connect(pick.bind("ok"))
	h.add_child(go)
	return h

## Rząd awatarów graczy; bieżący gracz powiększony z jasną obwódką.
static func avatars(players: Array, cur_id: String, ring_of: Callable) -> PanelContainer:
	var c := _card(Color("24170d"))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for p in players:
		var on: bool = str(p.id) == cur_id
		var av := _avatar(p.ch, Color.WHITE if on else ring_of.call(p), 66 if on else 52)
		if not p.alive:
			av.modulate = Color(0.4, 0.4, 0.4)
		h.add_child(av)
	c.add_child(h)
	return c

## Przegląd planu: karta gracza w jednej linii, tekst planu, status, „Zmień plan” + przycisk dalej.
static func review(ch: String, hp: int, ring: Color, plan_txt: String, status: String, main_label: String, pick: Callable) -> Array:
	var out := []
	var top := _card()
	var th := HBoxContainer.new()
	th.add_theme_constant_override("separation", 10)
	th.add_child(_avatar(ch, ring, 58))
	var nl := HoboTheme.label(Eng.short_name(ch), 30, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(nl)
	var pp := _pips(hp, 170)
	pp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	th.add_child(pp)
	top.add_child(th)
	out.append(top)
	var mid := _card()
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 2)
	mv.add_child(HoboTheme.label(plan_txt, 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
	var sl := HoboTheme.label(status, 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	sl.name = "Status"
	mv.add_child(sl)
	mid.add_child(mv)
	out.append(mid)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var ed := HoboTheme.button("Zmień plan", "ghost", 100, 28)
	ed.custom_minimum_size.x = 210
	ed.add_theme_color_override("font_color", HoboTheme.INK)
	ed.pressed.connect(pick.bind("edit"))
	row.add_child(ed)
	if main_label != "":
		var go := HoboTheme.button(main_label, "go", 100, 28)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		go.clip_text = false
		go.pressed.connect(pick.bind("go"))
		row.add_child(go)
	out.append(row)
	return out

class _PhaseDot extends Control:
	var txt := "I"
	var state := 0   # 0 przyszła, 1 bieżąca, 2 zrobiona
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		HoboTheme.fonts()
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 2.0
		var fill: Color = [Color("2e2218"), HoboTheme.GOLD, PlanPanel.DONE][state]
		draw_circle(c, r, Color("140c06"))
		draw_circle(c, r - 3.0, fill)
		if state == 1:
			draw_arc(c, r - 1.0, 0, TAU, 32, Color("fff1b0"), 2.5, true)
		var fs := 20
		var w := HoboTheme.font_bold.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var col := Color("2a1606") if state == 1 else (Color.WHITE if state == 2 else HoboTheme.MUTE)
		draw_string(HoboTheme.font_bold, c + Vector2(-w / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
