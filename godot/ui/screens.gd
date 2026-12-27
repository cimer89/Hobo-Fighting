class_name Screens
## Pełnoekranowe ekrany (menu, ustawienia, wybór postaci, przekaż telefon, koło bonusów, podsumowanie, koniec gry).
## Tylko wygląd: każdy przycisk wywołuje `pick.call(wartość)`, a o przebiegu decyduje GameFlow.

const STAT_NAMES := ["Atak", "Zasięg", "Wytrzymałość"]
const WHEEL_COLS := [Color("4cc96b"), Color("e5484d"), Color("3e8ef7"), Color("c9cbd3"), Color("f5bb36"), Color("c79cf2")]

static func _root(col := HoboTheme.BG) -> Control:
	var r := Control.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_STOP     # pełny ekran zasłania planszę pod spodem
	r.theme = HoboTheme.theme()
	var bg := ColorRect.new()
	bg.color = col
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(bg)
	return r

static func _column(r: Control, top := HoboTheme.SAFE_TOP + 20, sep := 18) -> VBoxContainer:
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 36)
	m.add_theme_constant_override("margin_right", 36)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_bottom", HoboTheme.SAFE_BOTTOM + 24)
	r.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	return v

static func _spacer(v: Control, h := 0.0) -> Control:
	var s := Control.new()
	s.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if h > 0:
		s.custom_minimum_size = Vector2(0, h)
	else:
		s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(s)
	return s

static func art(ch: String) -> Texture2D:
	return load("res://assets/chars/%s/art.webp" % Eng.CH_KEY.get(ch, "byku"))

static func avatar(ch: String) -> Texture2D:
	return load("res://assets/chars/%s/avatar.jpg" % Eng.CH_KEY.get(ch, "byku"))

static func _tex_rect(t: Texture2D, sz: Vector2, cover := true) -> TextureRect:
	var r := TextureRect.new()
	r.texture = t
	r.custom_minimum_size = sz
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED if cover else TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r

static func _nowrap(l: Label) -> Label:
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

static func _btn2(text: String, sub: String, kind: String, h: int) -> Button:
	var b := HoboTheme.button(text + ("\n" + sub if sub != "" else ""), kind, h, 30)
	b.clip_text = false
	return b

# ——— menu (od nowa: grafika tytułowa, logo BLIND INSTINCT rysowane w Godot, kroki jak w wersji przeglądarkowej) ———
const KEYART := "res://assets/ui/gen/tla/menu_keyart.webp"
const MENU_STEPS := ["Krok 1 z 3 · Wybierz tryb gry", "Krok 2 z 3 · Rodzaj walki", "Krok 3 z 3 · Jak gracie?"]

## Tło z grafiką: KEEP_ASPECT_COVERED + przyciemnienie dołu (pod przyciski) i lekko góry (pod logo).
static func _keyart_bg(r: Control, dark := 0.0) -> void:
	var t := TextureRect.new()
	t.texture = load(KEYART)
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(t)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.42, 0.62, 1.0])
	g.colors = PackedColorArray([Color(0.05, 0.03, 0.02, 0.55 + dark * 0.4), Color(0, 0, 0, 0.0 + dark * 0.5), Color(0, 0, 0, 0.05 + dark * 0.5),
		Color(0.06, 0.04, 0.02, 0.72 + dark * 0.2), Color(0.06, 0.04, 0.02, 0.94)])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	gt.width = 4
	gt.height = 256
	var ov := TextureRect.new()
	ov.texture = gt
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ov.stretch_mode = TextureRect.STRETCH_SCALE
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(ov)

## Duży przycisk menu: ikona, tytuł i podpis (cel dotykowy ≥ 110 px).
static func _menu_btn(title_txt: String, sub: String, val, pick: Callable, kind := "normal", icon := "") -> Button:
	var b := HoboTheme.button("", kind, 118, 30)
	b.clip_text = false
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 22; h.offset_right = -18; h.offset_top = 6; h.offset_bottom = -10
	h.add_theme_constant_override("separation", 16)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if icon != "":
		var ic := _tex_rect(WorldUiIcons.tex(icon), Vector2(78, 78), false)
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(ic)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ink := Color("2a1606") if kind == "go" else HoboTheme.INK
	var tl := HoboTheme.label(title_txt, 34, ink, HORIZONTAL_ALIGNMENT_LEFT, true)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(tl)
	if sub != "":
		v.add_child(HoboTheme.label(sub, 19, Color(ink, 0.8), HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(v)
	b.add_child(h)
	b.pressed.connect(pick.bind(val))
	return b

## st: {step: 1..3, fog, teams, muted}
static func menu(pick: Callable, st := {}) -> Control:
	var step := int(st.get("step", 1))
	var r := _root(Color("140c06"))
	_keyart_bg(r)
	var logo := _Logo.new()
	logo.set_anchors_preset(Control.PRESET_TOP_WIDE)
	logo.offset_top = HoboTheme.SAFE_TOP - 10
	logo.offset_bottom = HoboTheme.SAFE_TOP + 330
	r.add_child(logo)
	var m := MarginContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_theme_constant_override("margin_left", 34)
	m.add_theme_constant_override("margin_right", 34)
	m.add_theme_constant_override("margin_top", HoboTheme.SAFE_TOP + 340)
	m.add_theme_constant_override("margin_bottom", HoboTheme.SAFE_BOTTOM + 10)
	r.add_child(m)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(v)
	_spacer(v)
	var crumbs := []
	if step >= 2:
		crumbs.append("Mgła" if st.get("fog", false) else "Klasyczny")
	if step >= 3:
		crumbs.append("2 na 2" if st.get("teams", false) else "Każdy na każdego")
	if not crumbs.is_empty():
		var cl := HoboTheme.label(" · ".join(crumbs), 22, HoboTheme.GOLD)
		v.add_child(cl)
	var sl := HoboTheme.label(MENU_STEPS[step - 1], 26, HoboTheme.INK)
	sl.add_theme_constant_override("outline_size", 8)
	v.add_child(sl)
	match step:
		1:
			v.add_child(_menu_btn("KLASYCZNY", "Plan 2–3 faz w tajemnicy, wszyscy widzą wszystkich.", "classic", pick, "go", "ik_tryb_klasyczny"))
			v.add_child(_menu_btn("MGŁA", "Po rozstawieniu nikt nikogo nie widzi – ujawnia dopiero atak.", "fog", pick, "normal", "ik_tryb_mgla"))
		2:
			v.add_child(_menu_btn("Każdy na każdego", "2–4 graczy. Wygrywa ostatni na polu.", "ffa", pick, "go", "ik_atak"))
			v.add_child(_menu_btn("2 na 2", "Dwie drużyny po dwóch. Ataki nie ranią sojusznika.", "teams", pick, "normal", "ik_zwyciestwo_kufel"))
		3:
			v.add_child(_menu_btn("Jeden telefon", "Przekazujemy telefon – każdy planuje w tajemnicy.", "hot", pick, "go", "ik_przekaz_telefon"))
			v.add_child(_menu_btn("Z botem", "Ty kontra komputer.", "bot", pick, "normal", "ik_szarza"))
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 12)
			var b1 := _btn2("Online – załóż pokój", "", "normal", 96)
			b1.add_theme_font_size_override("font_size", 24)
			b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b1.pressed.connect(pick.bind("online"))   # NET: ui/online_screens.gd
			row.add_child(b1)
			var b2 := _btn2("Dołącz kodem", "", "normal", 96)
			b2.add_theme_font_size_override("font_size", 24)
			b2.custom_minimum_size.x = 230
			b2.pressed.connect(pick.bind("join"))   # NET
			row.add_child(b2)
			v.add_child(row)
	var nav := HBoxContainer.new()
	nav.add_theme_constant_override("separation", 12)
	if step > 1:
		var back := HoboTheme.button("← Wróć", "ghost", 84, 26)
		back.custom_minimum_size.x = 180
		back.add_theme_color_override("font_color", HoboTheme.INK)
		back.pressed.connect(pick.bind("back"))
		nav.add_child(back)
	else:
		var jb := HoboTheme.button("Dołącz kodem", "ghost", 84, 24)
		jb.custom_minimum_size.x = 230
		jb.add_theme_color_override("font_color", HoboTheme.INK)
		jb.pressed.connect(pick.bind("join"))   # NET
		nav.add_child(jb)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav.add_child(sp)
	var snd := HoboTheme.button("Dźwięk: " + ("WYŁ" if st.get("muted", false) else "WŁ"), "ghost", 84, 24)
	snd.custom_minimum_size.x = 210
	snd.add_theme_color_override("font_color", HoboTheme.INK)
	snd.pressed.connect(pick.bind("sound"))
	nav.add_child(snd)
	v.add_child(nav)
	return r

# ——— gracze (krok 4: liczba graczy, człowiek / bot) ———
## how: "hot" (jeden telefon) albo "bot" (z botem)
static func setup(pick: Callable, n: int, teams: bool, human: Array, fog := false, how := "hot") -> Control:
	var r := _root(Color("140c06"))
	_keyart_bg(r, 0.85)
	var v := _column(r, HoboTheme.SAFE_TOP + 30, 16)
	v.add_child(HoboTheme.title("GRACZE", 72))
	v.add_child(HoboTheme.label(("Mgła" if fog else "Klasyczny") + " · " + ("2 na 2" if teams else "Każdy na każdego") + " · " + ("jeden telefon" if how == "hot" else "z botem"), 24, HoboTheme.GOLD))
	if not teams:
		v.add_child(HoboTheme.label("Ilu graczy gra na tym telefonie?" if how == "hot" else "Ilu przeciwników (boty)?", 28, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
		var row := HBoxContainer.new()
		for k in ([2, 3, 4] if how == "hot" else [1, 2, 3]):
			var nn: int = k if how == "hot" else k + 1
			var b := HoboTheme.button(str(k), "go" if nn == n else "normal", 100, 44)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(pick.bind(["n", nn]))
			row.add_child(b)
		v.add_child(row)
	else:
		v.add_child(HoboTheme.label("2 na 2: czterech graczy, drużyny A (czerwona) i B (niebieska).", 24, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
	v.add_child(HoboTheme.label("Kto gra? (dotknij, żeby zamienić człowieka na bota)", 22, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	for i in n:
		var team := ("A" if i % 2 == 0 else "B") if teams else ""
		var p := HoboTheme.panel(HoboTheme.PANEL)
		p.add_theme_stylebox_override("panel", HoboTheme.sb(Color(HoboTheme.PANEL, 0.92), HoboTheme.TEAM[team] if team != "" else HoboTheme.PANEL_EDGE, 18, 5, 0))
		var h := HBoxContainer.new()
		var lv := VBoxContainer.new()
		lv.add_theme_constant_override("separation", 0)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv.add_child(HoboTheme.label("Gracz %d" % (i + 1), 32, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		if team != "":
			lv.add_child(HoboTheme.label(HoboTheme.TEAM_NAME[team], 20, HoboTheme.TEAM[team], HORIZONTAL_ALIGNMENT_LEFT))
		h.add_child(lv)
		for hum in [true, false]:
			var b := HoboTheme.button("CZŁOWIEK" if hum else "BOT", "go" if human[i] == hum else "normal", 84, 24)
			b.custom_minimum_size.x = 170
			b.pressed.connect(pick.bind(["human", i, hum]))
			h.add_child(b)
		p.add_child(h)
		v.add_child(p)
	_spacer(v)
	var nav := HBoxContainer.new()
	var back := HoboTheme.button("← Wróć", "ghost", 100, 28)
	back.custom_minimum_size.x = 200
	back.add_theme_color_override("font_color", HoboTheme.INK)
	back.pressed.connect(pick.bind("back"))
	nav.add_child(back)
	var go := HoboTheme.button("DALEJ: WYBÓR POSTACI", "go", 100, 28)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(pick.bind("next"))
	nav.add_child(go)
	v.add_child(nav)
	return r

# ——— wybór postaci (jak w wersji przeglądarkowej: pełnoekranowa ilustracja, odznaka, paski, siatka 8 kafelków) ———
const SEL_STATS := ["Siła", "Zasięg", "Ruch"]
## Kadr ilustracji (BGPOS z select_screen_init.js): [x, y] w ułamkach.
const BGPOS := {"Wiatrak": [0.40, 0.30], "Długi": [0.35, 0.30], "Żyleta": [0.45, 0.22], "Byku": [0.55, 0.25], "Ciotka": [0.50, 0.18],
	"Pasterz": [0.58, 0.26], "Truchel": [0.55, 0.28], "Sierżant Przemo": [0.50, 0.22]}
## Lista akcji postaci („Zobacz akcje”): [akcja (napis z Rules.actions), opis].
const ACTIONS_INFO := {
	"Wiatrak": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Atak", "Wachlarz 3 pól przed sobą: środek 2 DMG, boki po 1 DMG."]],
	"Długi": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Atak", "Linia 3 pól: 1 – 1 – 2 DMG."], ["", "Ma 3 fazy w rundzie. Faza III przepada, gdy ktoś go przesunie."]],
	"Żyleta": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Atak", "Strzał w linii do końca planszy – trafia pierwszą postać, 2 DMG."]],
	"Byku": [["Skok", "O 1 pole albo w miejscu: lądowanie na przeciwniku 3 DMG. Skok o 2 pola: 1 DMG."], ["Szarża", "Od fazy II: na wprost do pierwszej postaci – 1 DMG i odrzucenie o 1 pole."]],
	"Ciotka": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Atak", "Linia 3 pól. Faza I: 2 DMG. Faza II: 1 DMG i przesunięcie trafionego o 1 pole (ty wybierasz dokąd)."]],
	"Pasterz": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Przywołaj", "Owca (1 HP) na sąsiednim polu. Jedna owca na planszy – osłania przed strzałami."], ["Ruch owcy", "Owca o 1 pole."], ["Szarża owcy", "Owca biegnie na wprost do pierwszej postaci: 2 DMG."]],
	"Truchel": [["Teleport", "Na dowolne pole planszy (także zajęte)."], ["Kałuża", "Trucizna na sąsiednim polu przez 3 rundy – obrażenia na koniec każdej fazy."]],
	"Sierżant Przemo": [["Ruch", "O 1 pole albo zostań na miejscu."], ["Pistolet", "Strzał w linii, trafia pierwszą postać: 1 DMG."], ["Dron", "Dwie aktywacje (można na raty), trzecia akcja: dron leci nad wskazane pole i atakuje najbliższą postać – 2 DMG."]],
}

static func bgart(ch: String) -> Texture2D:
	var p := "res://assets/chars/%s/bgart.jpg" % Eng.CH_KEY.get(ch, "byku")
	return load(p) if ResourceLoader.exists(p) else art(ch)

static func tile_art(ch: String) -> Texture2D:
	var p := "res://assets/chars/%s/cha.jpg" % Eng.CH_KEY.get(ch, "byku")
	return load(p) if ResourceLoader.exists(p) else avatar(ch)

## pnum: numer gracza (znacznik P1/P2 na kafelku i „GRACZ N”); 0 = bez numeru (online).
static func select(pick: Callable, header: String, sel: String, taken: Array, team: String, pnum := 0) -> Control:
	var col := Eng.color(sel)
	var r := _root(Color("0b0806"))
	var bg := _BgArt.new()
	bg.tex = bgart(sel)
	bg.focus = BGPOS.get(sel, [0.45, 0.22])
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(bg)
	var v := _column(r, HoboTheme.SAFE_TOP - 10, 10)
	v.get_parent().add_theme_constant_override("margin_left", 22)
	v.get_parent().add_theme_constant_override("margin_right", 22)
	# góra: GRACZ N + WYBIERZ POSTAĆ
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pc: Color = HoboTheme.TEAM[team] if team != "" else HoboTheme.GOLD
	if pnum > 0:
		var pill := PanelContainer.new()
		var psb := HoboTheme.sb(pc, HoboTheme.PANEL_EDGE, 30, 3, 0)
		psb.content_margin_top = 2; psb.content_margin_bottom = 2
		pill.add_theme_stylebox_override("panel", psb)
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(_nowrap(HoboTheme.label("GRACZ %d" % pnum, 26, Color("1a0f06"), HORIZONTAL_ALIGNMENT_CENTER, true)))
		pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(pill)
	var tt := HoboTheme.title("WYBIERZ POSTAĆ" if pnum > 0 else header, 50, HoboTheme.INK)
	tt.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	top.add_child(tt)
	v.add_child(top)
	_spacer(v)
	# informacje o postaci
	var info := HBoxContainer.new()
	info.add_theme_constant_override("separation", 14)
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 0)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge := PanelContainer.new()
	var bsb := HoboTheme.sb(col, Color("0b0806"), 8, 3, 0)
	bsb.content_margin_top = 0; bsb.content_margin_bottom = 0; bsb.content_margin_left = 12; bsb.content_margin_right = 12
	badge.add_theme_stylebox_override("panel", bsb)
	badge.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(_nowrap(HoboTheme.label(Eng.role(sel).to_upper(), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT, true)))
	left.add_child(badge)
	var nm := HoboTheme.title(sel.to_upper(), 76 if sel.length() <= 9 else 58, Color.WHITE)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	left.add_child(nm)
	info.add_child(left)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 4)
	bars.size_flags_vertical = Control.SIZE_SHRINK_END
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var stv := Eng.stats(sel)
	for i in 3:
		var sr := HBoxContainer.new()
		sr.add_theme_constant_override("separation", 8)
		var sl := HoboTheme.label(SEL_STATS[i], 20, HoboTheme.INK, HORIZONTAL_ALIGNMENT_RIGHT, true)
		sl.custom_minimum_size.x = 84
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sr.add_child(sl)
		var b := _Bars.new()
		b.n = int(stv[i]); b.col = Color("3e8ef7")
		b.custom_minimum_size = Vector2(150, 16)
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.add_child(b)
		bars.add_child(sr)
	info.add_child(bars)
	v.add_child(info)
	var desc := HoboTheme.label(Eng.desc(sel), 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT)
	desc.add_theme_constant_override("outline_size", 6)
	v.add_child(desc)
	# „Zobacz akcje” – lista akcji z opisami (okienko nad ekranem)
	var pop := _actions_popup(sel)
	var seeb := HoboTheme.button("▶  Zobacz akcje", "go", 64, 24)
	seeb.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	seeb.custom_minimum_size.x = 260
	seeb.pressed.connect(func(): pop.visible = true)
	v.add_child(seeb)
	# siatka 8 kafelków
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	for ch in Eng.ALL_CH:
		var card := Button.new()
		card.focus_mode = Control.FOCUS_NONE
		card.custom_minimum_size = Vector2(0, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var ccol := Eng.color(ch)
		var is_taken: bool = taken.has(ch)
		var on: bool = ch == sel
		var st := HoboTheme.sb(Color("140c06"), pc if on else ccol.darkened(0.35), 12, 6 if on else 3, 0)
		st.set_content_margin_all(0)
		for s in ["normal", "hover", "pressed", "disabled"]:
			card.add_theme_stylebox_override(s, st)
		card.disabled = is_taken
		card.pressed.connect(pick.bind(["ch", ch]))
		var t := _tex_rect(tile_art(ch), Vector2.ZERO)
		t.set_anchors_preset(Control.PRESET_FULL_RECT)
		t.offset_left = 4; t.offset_top = 4; t.offset_right = -4; t.offset_bottom = -4
		if is_taken:
			t.modulate = Color(0.32, 0.32, 0.32)
		card.add_child(t)
		var nl := HoboTheme.label(Eng.short_name(ch), 20, Color.WHITE, HORIZONTAL_ALIGNMENT_CENTER, true)
		nl.add_theme_constant_override("outline_size", 7)
		nl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		nl.offset_top = -34; nl.offset_bottom = -4
		card.add_child(nl)
		if is_taken:
			var tk := HoboTheme.title("ZAJĘTA", 30, HoboTheme.HIT)
			tk.set_anchors_preset(Control.PRESET_CENTER)
			tk.rotation = -0.2
			tk.position = Vector2(-50, -24)
			tk.size = Vector2(100, 40)
			tk.pivot_offset = Vector2(50, 20)
			card.add_child(tk)
		if on and pnum > 0:
			var pm := _nowrap(HoboTheme.label("P%d" % pnum, 18, Color("1a0f06"), HORIZONTAL_ALIGNMENT_CENTER, true))
			var pp := PanelContainer.new()
			var ppsb := HoboTheme.sb(pc, HoboTheme.PANEL_EDGE, 6, 2, 0)
			ppsb.content_margin_left = 6; ppsb.content_margin_right = 6; ppsb.content_margin_top = 0; ppsb.content_margin_bottom = 0
			pp.add_theme_stylebox_override("panel", ppsb)
			pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pp.add_child(pm)
			pp.position = Vector2(4, 4)
			card.add_child(pp)
		g.add_child(card)
	v.add_child(g)
	var go := HoboTheme.button("WYBIERAM", "go", 104, 40)
	go.add_theme_font_override("font", HoboTheme.font_title)
	go.disabled = taken.has(sel)
	go.pressed.connect(pick.bind("ok"))
	v.add_child(go)
	r.add_child(pop)
	return r

static func _actions_popup(ch: String) -> Control:
	var pop := Control.new()
	pop.set_anchors_preset(Control.PRESET_FULL_RECT)
	pop.mouse_filter = Control.MOUSE_FILTER_STOP
	pop.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop.add_child(dim)
	pop.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			pop.visible = false)
	var cc := CenterContainer.new()
	cc.set_anchors_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pop.add_child(cc)
	var card := HoboTheme.panel(Color("3a2819"))
	card.add_theme_stylebox_override("panel", HoboTheme.sb(Color("3a2819"), Eng.color(ch), 20, 5, 0))
	card.custom_minimum_size = Vector2(640, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cc.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	v.add_child(HoboTheme.title("AKCJE: " + Eng.short_name(ch).to_upper(), 48))
	for a in ACTIONS_INFO.get(ch, []):
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		if a[0] != "":
			var ic := _tex_rect(WorldUiIcons.for_action({"label": a[0], "t": ""}), Vector2(64, 64), false)
			ic.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			h.add_child(ic)
		var tv := VBoxContainer.new()
		tv.add_theme_constant_override("separation", 0)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if a[0] != "":
			tv.add_child(HoboTheme.label(a[0], 28, HoboTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT, true))
		tv.add_child(HoboTheme.label(a[1], 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
		h.add_child(tv)
		v.add_child(h)
	v.add_child(HoboTheme.label("Dotknij, aby zamknąć", 20, HoboTheme.MUTE))
	return pop

# ——— VS (po wyborze wszystkich): ilustracje graczy – 2 obok siebie, 3–4 w siatce ———
## entries: [{ch, label, col}]
static func vs(pick: Callable, entries: Array, title_txt: String) -> Control:
	var r := _root(Color("0b0806"))
	var n := entries.size()
	var cols := 2
	var rows := 1 if n <= 2 else 2
	var area := Control.new()
	area.set_anchors_preset(Control.PRESET_FULL_RECT)
	area.offset_top = HoboTheme.SAFE_TOP + 70
	area.offset_bottom = -(HoboTheme.SAFE_BOTTOM + 140)
	area.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(area)
	var g := GridContainer.new()
	g.columns = cols
	g.set_anchors_preset(Control.PRESET_FULL_RECT)
	g.add_theme_constant_override("h_separation", 8)
	g.add_theme_constant_override("v_separation", 8)
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area.add_child(g)
	for i in n:
		var e: Dictionary = entries[i]
		var cell := Control.new()
		cell.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cell.size_flags_vertical = Control.SIZE_EXPAND_FILL
		cell.clip_contents = true
		cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if n == 3 and i == 2:
			cell.size_flags_stretch_ratio = 1.0
		var bg := _BgArt.new()
		bg.tex = bgart(e.ch)
		bg.focus = BGPOS.get(e.ch, [0.45, 0.22])
		bg.edge = e.col
		bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		cell.add_child(bg)
		var pl := _nowrap(HoboTheme.label(e.label, 22, Color("1a0f06"), HORIZONTAL_ALIGNMENT_CENTER, true))
		var pp := PanelContainer.new()
		var ppsb := HoboTheme.sb(e.col, HoboTheme.PANEL_EDGE, 6, 2, 0)
		ppsb.content_margin_top = 0; ppsb.content_margin_bottom = 0
		pp.add_theme_stylebox_override("panel", ppsb)
		pp.add_child(pl)
		pp.position = Vector2(10, 10)
		pp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cell.add_child(pp)
		var nm := HoboTheme.title(Eng.short_name(e.ch).to_upper(), 54 if rows == 1 else 44, Color.WHITE)
		nm.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		nm.offset_top = -80; nm.offset_bottom = -8
		cell.add_child(nm)
		g.add_child(cell)
	if n == 3:
		var filler := Control.new()
		filler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
		filler.mouse_filter = Control.MOUSE_FILTER_IGNORE
		g.add_child(filler)
	var vsl := _VsMark.new()
	vsl.set_anchors_preset(Control.PRESET_CENTER)
	vsl.size = Vector2(320, 220)
	vsl.position = Vector2(-160, -110)
	area.add_child(vsl)
	var tt := HoboTheme.title(title_txt, 46, HoboTheme.INK)
	tt.set_anchors_preset(Control.PRESET_TOP_WIDE)
	tt.offset_top = HoboTheme.SAFE_TOP
	tt.offset_bottom = HoboTheme.SAFE_TOP + 64
	r.add_child(tt)
	var go := HoboTheme.button("ROZSTAWIENIE", "go", 108, 44)
	go.add_theme_font_override("font", HoboTheme.font_title)
	go.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	go.offset_left = 30; go.offset_right = -30
	go.offset_top = -(HoboTheme.SAFE_BOTTOM + 124); go.offset_bottom = -(HoboTheme.SAFE_BOTTOM + 16)
	go.pressed.connect(pick.bind("go"))
	r.add_child(go)
	return r

# ——— przekaż telefon ———
static func handover(pick: Callable, who: String, ch: String, what: String, col: Color) -> Control:
	var r := _root(Color("170f09"))
	var bgp := "res://assets/ui/gen/tla/bg_przekaz_telefon.webp"
	if ResourceLoader.exists(bgp):
		var bt := _tex_rect(load(bgp), Vector2.ZERO)
		bt.set_anchors_preset(Control.PRESET_FULL_RECT)
		bt.modulate = Color(0.32, 0.3, 0.3)
		r.add_child(bt)
	var v := _column(r, HoboTheme.SAFE_TOP + 110, 24)
	v.add_child(HoboTheme.title("PRZEKAŻ TELEFON", 78))
	_spacer(v, 20)
	if ch != "":
		var av := _Circle.new()
		av.tex = art(ch); av.ring = col
		av.custom_minimum_size = Vector2(300, 300)
		av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(av)
	v.add_child(HoboTheme.title((who + (" (%s)" % Eng.short_name(ch) if ch != "" else "")).to_upper(), 54, HoboTheme.INK))
	v.add_child(HoboTheme.label(what, 30, HoboTheme.INK))
	v.add_child(HoboTheme.label("Reszta niech nie podgląda!", 26, HoboTheme.MUTE))
	_spacer(v)
	var hb := HoldButton.new()
	hb.custom_minimum_size = Vector2(260, 260)
	hb.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	hb.done.connect(pick.bind("go"))
	v.add_child(hb)
	v.add_child(HoboTheme.label("Przytrzymaj, żeby odsłonić", 22, HoboTheme.MUTE))
	return r

# ——— koło bonusów ———
static func wheel(who: String, ch: String, why: String) -> Control:
	var r := _root(Color(0.06, 0.04, 0.03, 0.95))
	var v := _column(r, HoboTheme.SAFE_TOP + 30, 18)
	v.add_child(HoboTheme.title("KOŁO BONUSÓW", 64))
	var w := WheelView.new()
	w.name = "Wheel"
	w.custom_minimum_size = Vector2(580, 620)
	w.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(w)
	var who_row := HBoxContainer.new()
	who_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var av := _Circle.new(); av.tex = avatar(ch); av.ring = Eng.color(ch)
	av.custom_minimum_size = Vector2(80, 80)
	who_row.add_child(av)
	var wl := HoboTheme.label(who + " kręci kołem" + ("\n" + why if why != "" else ""), 26, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who_row.add_child(wl)
	v.add_child(who_row)
	var res := HoboTheme.title("", 54, HoboTheme.GOLD)
	res.name = "Result"
	v.add_child(res)
	var box := VBoxContainer.new()
	box.name = "Box"
	v.add_child(box)
	return r

# ——— podsumowanie rundy (round_summary.js) ———
## rows: [{name, ch, col, h0, h1, ko, dealt}]; journal: wpisy dziennika rundy; auto_s: czas do automatycznego przejścia.
## Dotknięcie karty = dalej („next”); otwarcie dziennika = „keep” (bez automatycznego przejścia).
static func summary(pick: Callable, rnd: int, rows: Array, journal: Array = [], auto_s := 5.2) -> Control:
	var r := _root(Color(0.03, 0.05, 0.08, 0.62))
	var m := CenterContainer.new()
	m.set_anchors_preset(Control.PRESET_FULL_RECT)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(m)
	var card := HoboTheme.panel(Color("4a3020"))
	card.custom_minimum_size = Vector2(640, 0)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	m.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var tl0 := HoboTheme.title("KONIEC RUNDY %d" % rnd, 56)
	tl0.pivot_offset = Vector2(300, 30)
	v.add_child(tl0)
	v.add_child(HoboTheme.label("Podsumowanie", 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_CENTER, true))
	var ri := 0
	for row in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", HoboTheme.sb(Color(0, 0, 0, 0.28), Color(0, 0, 0, 0), 14, 0, 0))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var h := HBoxContainer.new()
		var av := _Circle.new(); av.tex = avatar(row.ch); av.ring = row.col
		av.custom_minimum_size = Vector2(64, 64)
		h.add_child(av)
		var mid := VBoxContainer.new()
		mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid.add_theme_constant_override("separation", 4)
		mid.add_child(HoboTheme.label(row.name, 24, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		var bar := _HpBar.new()
		bar.h0 = row.h0; bar.h1 = row.h1
		bar.custom_minimum_size = Vector2(0, 16)
		mid.add_child(bar)
		h.add_child(mid)
		var lost: int = row.h0 - row.h1
		var txt := "ODPADA" if row.ko else ("−%d HP" % lost if lost > 0 else ("+%d HP" % -lost if lost < 0 else "bez strat"))
		var rv := VBoxContainer.new()
		rv.add_theme_constant_override("separation", 0)
		var tl := HoboTheme.title(txt, 30, HoboTheme.HIT if (row.ko or lost > 0) else (HoboTheme.OK if lost < 0 else HoboTheme.MUTE))
		tl.custom_minimum_size.x = 150
		rv.add_child(tl)
		if row.dealt > 0:
			rv.add_child(HoboTheme.label("⚔ zadał %d" % row.dealt, 20, HoboTheme.GOLD, HORIZONTAL_ALIGNMENT_CENTER, true))
		h.add_child(rv)
		p.add_child(h)
		# wejście wierszy po kolei (od lewej) – inscenizacja jak w round_summary.js
		p.modulate.a = 0.0
		var delay := 0.2 + ri * 0.12
		p.ready.connect(func():
			var t2 := p.create_tween()
			t2.tween_interval(delay)
			t2.tween_property(p, "modulate:a", 1.0, 0.25))
		ri += 1
		v.add_child(p)
	var jl := VBoxContainer.new()
	if not journal.is_empty():
		var jb := HoboTheme.button("Dziennik rundy (%d) ▾" % journal.size(), "ghost", 64, 22)
		jb.add_theme_color_override("font_color", HoboTheme.INK)
		v.add_child(jb)
		var sc := ScrollContainer.new()
		sc.custom_minimum_size = Vector2(0, 300)
		sc.visible = false
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var jp := PanelContainer.new()
		jp.add_theme_stylebox_override("panel", HoboTheme.sb(Color(0, 0, 0, 0.35), Color(0, 0, 0, 0), 10, 0, 0))
		jp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		jl.add_theme_constant_override("separation", 4)
		for e in journal:
			jl.add_child(HoboTheme.label(str(e), 17, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
		jp.add_child(jl)
		sc.add_child(jp)
		v.add_child(sc)
		jb.pressed.connect(func():
			sc.visible = not sc.visible
			pick.call("keep"))
	v.add_child(HoboTheme.label("Dotknij, aby kontynuować", 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_CENTER, true))
	var prog := _Progress.new()
	prog.dur = auto_s
	prog.custom_minimum_size = Vector2(0, 8)
	prog.name = "Auto"
	v.add_child(prog)
	r.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			pick.call("next"))
	return r

# ——— wyniki rundy (hRevH w screens.js) ———
## rows: [{name, ch, col, hp, alive, pts, plan, log, hurt, bonus}]
static func results(pick: Callable, rnd: int, rows: Array) -> Control:
	var r := _root(Color(0.06, 0.04, 0.03, 0.93))
	var v := _column(r, HoboTheme.SAFE_TOP + 20, 12)
	v.add_child(HoboTheme.title("Runda %d: wyniki" % rnd, 56))
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lv := VBoxContainer.new()
	lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lv.add_theme_constant_override("separation", 10)
	sc.add_child(lv)
	v.add_child(sc)
	for row in rows:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", HoboTheme.sb(HoboTheme.PANEL, row.col, 16, 3, 0))
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		var av := _Circle.new(); av.tex = avatar(row.ch); av.ring = row.col
		av.custom_minimum_size = Vector2(72, 72)
		av.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		if not row.alive:
			av.modulate = Color(0.45, 0.45, 0.45)
		h.add_child(av)
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 4)
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var top := HBoxContainer.new()
		var nl := HoboTheme.label(row.name, 26, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
		nl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nl)
		top.add_child(HoboTheme.title("%d pkt" % row.pts, 30, HoboTheme.GOLD))
		mv.add_child(top)
		var pp: Control = Hud._Pips.new()
		pp.hp = row.hp
		pp.custom_minimum_size = Vector2(200, 14)
		pp.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		mv.add_child(pp)
		mv.add_child(HoboTheme.label(row.plan, 19, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
		mv.add_child(HoboTheme.label(("Odpadł. " if not row.alive else "") + row.log, 19, HoboTheme.HIT if row.hurt else HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
		if row.bonus != "":
			mv.add_child(HoboTheme.label("Bonus: " + row.bonus, 19, HoboTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT))
		h.add_child(mv)
		p.add_child(h)
		lv.add_child(p)
	var go := HoboTheme.button("Następna runda", "go", 104, 36)
	go.pressed.connect(pick.bind("next"))
	v.add_child(go)
	return r

# ——— koniec gry ———
## rows: [{name, ch, col, d, m, last, total, alive}] posortowane malejąco
static func end_screen(pick: Callable, winner_txt: String, win_ch: String, rows: Array, note: String) -> Control:
	var r := _root()
	var v := _column(r, HoboTheme.SAFE_TOP + 20, 12)
	v.add_child(HoboTheme.title("KONIEC GRY", 60, HoboTheme.INK))
	if win_ch != "":
		v.add_child(_tex_rect(art(win_ch), Vector2(0, 330), false))
	# długi napis zwycięzcy: zawijanie i mniejsza czcionka – nie wychodzi poza ekran
	var wt := winner_txt.to_upper() + "!"
	var wl := HoboTheme.title(wt, 50 if wt.length() <= 20 else (40 if wt.length() <= 30 else 34))
	wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	wl.custom_minimum_size = Vector2(100, 0)
	v.add_child(wl)
	var i := 0
	for row in rows:
		i += 1
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", HoboTheme.sb(HoboTheme.PANEL, HoboTheme.GOLD if i == 1 else HoboTheme.PANEL_EDGE, 16, 4 if i == 1 else 3, 0))
		var h := HBoxContainer.new()
		var n := HoboTheme.title(str(i), 40, HoboTheme.INK)
		n.custom_minimum_size.x = 44
		h.add_child(n)
		var av := _Circle.new(); av.tex = avatar(row.ch); av.ring = row.col
		av.custom_minimum_size = Vector2(64, 64)
		if not row.alive:
			av.modulate = Color(0.55, 0.55, 0.55)
		h.add_child(av)
		var mv := VBoxContainer.new()
		mv.add_theme_constant_override("separation", 0)
		mv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mv.add_child(HoboTheme.label(Eng.short_name(row.ch), 28, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
		mv.add_child(HoboTheme.label("%s · obr. %d · wiel. %d · ost. %d" % [row.name, row.d, row.m, row.last], 18, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
		h.add_child(mv)
		h.add_child(HoboTheme.title("%d pkt" % row.total, 34, HoboTheme.GOLD))
		p.add_child(h)
		v.add_child(p)
	v.add_child(HoboTheme.label(note, 18, HoboTheme.MUTE))
	_spacer(v)
	var nav := HBoxContainer.new()
	var mb := HoboTheme.button("MENU", "normal", 104)
	mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mb.pressed.connect(pick.bind("menu"))
	nav.add_child(mb)
	var rb := HoboTheme.button("REWANŻ", "go", 104)
	rb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rb.pressed.connect(pick.bind("again"))
	nav.add_child(rb)
	v.add_child(nav)
	return r

# ——— drobne kontrolki rysowane ———
## Logo „BLIND INSTINCT” rysowane w Godot: czcionka tytułowa, gruby obrys, złoto + kość słoniowa, cień i mgła.
## Wejście (raz na uruchomienie) wg 12 zasad: zapowiedź (uniesienie), opadanie z przyspieszeniem, zgniecenie przy
## lądowaniu i odbicie, INSTINCT z opóźnieniem (nakładanie ruchów) i przestrzeleniem; potem żywy bezruch (oddech, mgła).
class _Logo extends Control:
	static var played := false
	var t := 0.0
	var _start := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_start = 0.0 if not played else 10.0
		played = true
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	static func _bounce(k: float) -> float:
		# 0..1: opadanie (ease-in), lądowanie, małe odbicie
		if k < 0.55:
			var a := k / 0.55
			return -1.0 + a * a
		var b := (k - 0.55) / 0.45
		return -sin(b * PI) * 0.08 * (1.0 - b)
	func _word(txt: String, fs: int, c: Vector2, fill: Color, sq: Vector2, alpha: float) -> void:
		var f := HoboTheme.font_title
		var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_set_transform(c, 0.0, sq)
		var p := Vector2(-w / 2.0, fs * 0.36)
		draw_string_outline(f, p + Vector2(0, fs * 0.08), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.2), Color(0.05, 0.03, 0.02, 0.6 * alpha))
		draw_string_outline(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, int(fs * 0.16), Color(0.17, 0.1, 0.05, alpha))
		draw_string(f, p, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(fill, alpha))
		# górny połysk: jaśniejszy pas na literach (przycięty prostokątem przez drugi napis z modulacją)
		draw_string(f, p + Vector2(0, -fs * 0.02), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1, 1, 1, 0.12 * alpha))
		draw_set_transform(Vector2.ZERO)
	func _draw() -> void:
		HoboTheme.fonts()
		var tt := t + _start
		var cx := size.x / 2.0
		# mgła za logo – kilka miękkich kłębów, powolny dryf
		for i in 7:
			var ph := float(i) * 1.7
			var mp := Vector2(cx + sin(tt * 0.25 + ph) * 160.0 + (i - 3) * 70.0, size.y * 0.55 + cos(tt * 0.31 + ph) * 30.0)
			var rr := 90.0 + 30.0 * sin(ph * 2.0)
			for k in 4:
				draw_circle(mp, rr * (1.0 - k * 0.22), Color(0.85, 0.88, 1.0, 0.035 * clampf(tt - 0.6, 0.0, 1.0)))
		var breath := 1.0 + 0.012 * sin(tt * 2.2)
		# BLIND: zapowiedź (0–0,12 s uniesienie), opadanie, zgniecenie przy lądowaniu
		var k1 := clampf((tt - 0.15) / 0.55, 0.0, 1.0)
		var y1 := size.y * 0.32 + _bounce(k1) * 260.0
		var sq1 := Vector2.ONE
		if k1 >= 0.55 and k1 < 0.8:
			var s := sin((k1 - 0.55) / 0.25 * PI)
			sq1 = Vector2(1.0 + 0.16 * s, 1.0 - 0.2 * s)
		elif k1 < 0.55:
			sq1 = Vector2(1.0 - 0.08 * k1, 1.0 + 0.12 * k1)
		_word("BLIND", 168, Vector2(cx, y1), HoboTheme.GOLD, sq1 * breath, clampf(k1 * 3.0, 0.0, 1.0))
		# INSTINCT: z opóźnieniem, wyskok ze skali z przestrzeleniem
		var k2 := clampf((tt - 0.5) / 0.45, 0.0, 1.0)
		var sc := 1.0
		if k2 < 1.0:
			sc = lerpf(1.7, 1.0, k2) + sin(k2 * PI) * -0.12
		_word("INSTINCT", 112, Vector2(cx, size.y * 0.32 + 128.0), Color("f4ead2"), Vector2(sc, sc) * breath, clampf(k2 * 2.5, 0.0, 1.0))
		var k3 := clampf((tt - 0.95) / 0.4, 0.0, 1.0)
		var sub := "Taktyczna bijatyka na rynku"
		var fs := 26
		var w := HoboTheme.font_bold.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var sp := Vector2(cx - w / 2.0, size.y * 0.32 + 216.0 + (1.0 - k3) * 14.0)
		draw_string_outline(HoboTheme.font_bold, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 8, Color(0.08, 0.05, 0.03, 0.9 * k3))
		draw_string(HoboTheme.font_bold, sp, sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(HoboTheme.INK, k3))

## Pełnoekranowa ilustracja postaci (cover wg punktu kadru) z przyciemnieniem góry i dołu; wejście: lekki najazd.
class _BgArt extends Control:
	static var _sh: GradientTexture2D
	static func _shade() -> GradientTexture2D:
		if _sh == null:
			var g := Gradient.new()
			g.offsets = PackedFloat32Array([0.0, 0.18, 0.4, 0.62, 0.8, 1.0])
			var k := Color(0.02, 0.02, 0.03)
			g.colors = PackedColorArray([Color(k, 0.6), Color(k, 0.0), Color(k, 0.0), Color(k, 0.6), Color(k, 0.9), Color(k, 0.94)])
			_sh = GradientTexture2D.new()
			_sh.gradient = g
			_sh.fill_to = Vector2(0, 1)
			_sh.width = 4
			_sh.height = 256
		return _sh
	var tex: Texture2D
	var focus := [0.45, 0.22]
	var edge := Color(0, 0, 0, 0)
	var _k := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _ready() -> void:
		var tw := create_tween()
		tw.tween_property(self, "_k", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	func _process(_d: float) -> void:
		if _k < 1.0:
			queue_redraw()
	func _draw() -> void:
		if tex == null:
			return
		var ts := tex.get_size()
		var sc := maxf(size.x / ts.x, size.y / ts.y) * lerpf(1.06, 1.0, _k)
		var ds := ts * sc
		var off := Vector2((size.x - ds.x) * float(focus[0]), (size.y - ds.y) * float(focus[1]) * 0.6)
		off.x += (1.0 - _k) * 24.0
		draw_texture_rect(tex, Rect2(off, ds), false, Color(1, 1, 1, clampf(_k * 2.0, 0.0, 1.0)))
		# przyciemnienie: góra (napis) i dół od 40% (informacje, kafelki) – gładki gradient
		draw_texture_rect(_shade(), Rect2(Vector2.ZERO, size), false)
		if edge.a > 0.0:
			draw_rect(Rect2(Vector2.ZERO, size), edge, false, 6.0)

## Napis VS z błyskiem przy wejściu.
class _VsMark extends Control:
	var t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(d: float) -> void:
		t += d
		if t < 2.0:
			queue_redraw()
	func _draw() -> void:
		HoboTheme.fonts()
		var k := clampf(t / 0.35, 0.0, 1.0)
		var sc := lerpf(2.4, 1.0, k * k) + sin(k * PI) * -0.1
		var f := HoboTheme.font_title
		var fs := 170
		var w := f.get_string_size("VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_set_transform(size / 2.0, -0.08, Vector2(sc, sc))
		var p := Vector2(-w / 2.0, fs * 0.36)
		draw_string_outline(f, p + Vector2(0, 10), "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 30, Color(0, 0, 0, 0.6 * k))
		draw_string_outline(f, p, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 24, Color(0.17, 0.1, 0.05, k))
		draw_string(f, p, "VS", HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(HoboTheme.GOLD, k))
		draw_set_transform(Vector2.ZERO)
		if t < 0.6:
			draw_rect(Rect2(-size.x, -size.y * 4, size.x * 3, size.y * 9), Color(1, 1, 1, 0.5 * (1.0 - t / 0.6)))

class _Bars extends Control:
	var n := 3
	var col := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x / 5.0
		for i in 5:
			draw_rect(Rect2(i * w + 2, 0, w - 4, size.y), col if i < n else Color(1, 1, 1, 0.12))

## Pasek automatycznego przejścia (maleje do zera w `dur` s).
class _Progress extends Control:
	var dur := 5.2
	var t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.15))
		draw_rect(Rect2(0, 0, size.x * clampf(1.0 - t / dur, 0.0, 1.0), size.y), HoboTheme.GOLD)

class _HpBar extends Control:
	var h0 := 5
	var h1 := 5
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), Color("140c06"))
		var k := size.x / Rules.MAX_HP
		draw_rect(Rect2(0, 0, k * maxi(0, h0), size.y), HoboTheme.HIT)
		draw_rect(Rect2(0, 0, k * maxi(0, h1), size.y), HoboTheme.OK)

class _Circle extends Control:
	var tex: Texture2D
	var ring := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := minf(size.x, size.y) / 2.0
		var c := size / 2.0
		draw_circle(c, r, Color("140c06"))
		if tex:
			var pts := PackedVector2Array(); var uvs := PackedVector2Array()
			for i in 48:
				var a := TAU * i / 48.0
				var v := Vector2(cos(a), sin(a))
				pts.append(c + v * (r - 5)); uvs.append(Vector2(0.5, 0.5) + v * 0.5)
			draw_colored_polygon(pts, Color.WHITE, uvs, tex)
		draw_arc(c, r - 3, 0, TAU, 48, ring, maxf(4.0, r * 0.06), true)

## Przycisk „przytrzymaj” (0,6 s) – chroni przed przypadkowym odsłonięciem planu w hotseat.
class HoldButton extends Control:
	signal done
	const HOLD := 0.6
	var _t := 0.0
	var _down := false
	var _fired := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		set_process(false)
	func _gui_input(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
			_down = e.pressed
			if not _down and not _fired:
				_t = 0.0
			set_process(true)
			queue_redraw()
	func _process(delta: float) -> void:
		if _down and not _fired:
			_t += delta
			if _t >= HOLD:
				_fired = true
				done.emit()
		elif not _down:
			set_process(false)
		queue_redraw()
	func _draw() -> void:
		HoboTheme.fonts()
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0 - 10
		draw_circle(c, r, Color("2a1b10"))
		draw_arc(c, r, 0, TAU, 64, Color(1, 1, 1, 0.25), 12.0, true)
		draw_arc(c, r, -PI / 2, -PI / 2 + TAU * clampf(_t / HOLD, 0, 1), 64, HoboTheme.GOLD, 12.0, true)
		var s := "PRZYTRZYMAJ"
		var fs := 30
		var w := HoboTheme.font_title.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(HoboTheme.font_title, c + Vector2(-w / 2, fs * 0.35), s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, HoboTheme.GOLD)

## Koło 6 pól (1..6 zgodnie z ruchem wskazówek od góry) z animacją obrotu.
class WheelView extends Control:
	var angle := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func spin_to(v: int, dur: float) -> Tween:
		# środek pola v jest pod kątem (v-1)*60+30 od góry; wskazówka jest na górze
		var target := TAU * 5.0 - deg_to_rad((v - 1) * 60.0 + 30.0)
		var tw := create_tween()
		tw.tween_method(func(a: float):
			angle = a
			queue_redraw(), 0.0, target, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return tw
	func _draw() -> void:
		HoboTheme.fonts()
		var c := Vector2(size.x / 2.0, size.y / 2.0 + 20)
		var r := minf(size.x, size.y - 40) / 2.0 - 6
		draw_circle(c + Vector2(0, 8), r + 6, Color(0, 0, 0, 0.4))
		for j in 6:
			var a0 := angle + deg_to_rad(j * 60.0 - 90.0)
			var a1 := a0 + deg_to_rad(60.0)
			var pts := PackedVector2Array([c])
			for i in 17:
				var a := lerpf(a0, a1, i / 16.0)
				pts.append(c + Vector2(cos(a), sin(a)) * r)
			draw_colored_polygon(pts, WHEEL_COLS[j])
			pts.append(c)
			draw_polyline(pts, HoboTheme.PANEL_EDGE, 5.0, true)
			var am := (a0 + a1) / 2.0
			var txt: String = Rules.BONUS_NAMES[j + 1]
			var fs := 26
			var tp := c + Vector2(cos(am), sin(am)) * r * 0.62
			var lines: PackedStringArray = txt.replace("Dodatkowy ", "Dodatkowy\n").replace("Wybór ", "Wybór\n").split("\n")
			for li in lines.size():
				var w := HoboTheme.font_bold.get_string_size(lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
				draw_string(HoboTheme.font_bold, tp + Vector2(-w / 2, fs * 0.35 + (li - (lines.size() - 1) / 2.0) * fs), lines[li], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("1a110a"))
		draw_circle(c, r * 0.14, Color("2a1b10"))
		draw_arc(c, r, 0, TAU, 64, HoboTheme.PANEL_EDGE, 8.0, true)
		var tip := PackedVector2Array([c + Vector2(-26, -r - 34), c + Vector2(26, -r - 34), c + Vector2(0, -r + 12)])
		draw_colored_polygon(tip, HoboTheme.HIT)
		tip.append(tip[0])
		draw_polyline(tip, HoboTheme.PANEL_EDGE, 4.0, true)
