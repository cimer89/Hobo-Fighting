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

static func _btn2(text: String, sub: String, kind: String, h: int) -> Button:
	var b := HoboTheme.button(text + ("\n" + sub if sub != "" else ""), kind, h, 30)
	b.clip_text = false
	return b

# ——— menu ———
static func menu(pick: Callable) -> Control:
	var r := _root()
	var v := _column(r, HoboTheme.SAFE_TOP + 40)
	var logo := HoboTheme.panel(Color("1a110a"))
	logo.add_theme_stylebox_override("panel", HoboTheme.sb(Color("1a110a"), HoboTheme.GOLD, 26, 5, 0))
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", -10)
	lv.add_child(HoboTheme.title("BLIND", 140))
	lv.add_child(HoboTheme.title("INSTINCT", 100, HoboTheme.INK))
	logo.add_child(lv)
	v.add_child(logo)
	v.add_child(HoboTheme.label("Taktyczna bijatyka na heksach", 28, HoboTheme.MUTE))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	g.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	for ch in Eng.ALL_CH:
		var c := _Circle.new()
		c.tex = art(ch); c.ring = Eng.color(ch)
		c.custom_minimum_size = Vector2(140, 140)
		g.add_child(c)
	v.add_child(g)
	_spacer(v)
	var b1 := _btn2("GRAJ NA JEDNYM TELEFONIE", "2–4 graczy, boty, 2 na 2", "go", 124)
	b1.pressed.connect(pick.bind("hot"))
	v.add_child(b1)
	var b2 := HoboTheme.button("SZYBKA GRA Z BOTEM", "normal", 104)
	b2.pressed.connect(pick.bind("quick"))
	v.add_child(b2)
	var b3 := _btn2("GRA ONLINE", "2–4 graczy, każdy na swoim telefonie", "normal", 104)
	b3.pressed.connect(pick.bind("online"))   # NET: ui/online_screens.gd
	v.add_child(b3)
	return r

# ——— ustawienia nowej gry ———
static func setup(pick: Callable, n: int, teams: bool, human: Array, fog := false) -> Control:
	var r := _root()
	var v := _column(r)
	v.add_child(HoboTheme.title("NOWA GRA", 64, HoboTheme.INK))
	v.add_child(HoboTheme.label("Liczba graczy", 28, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	var row := HBoxContainer.new()
	for k in [2, 3, 4]:
		var b := HoboTheme.button(str(k), "go" if k == n else "normal", 100, 44)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(pick.bind(["n", k]))
		row.add_child(b)
	v.add_child(row)
	v.add_child(HoboTheme.label("Tryb", 28, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	var row2 := HBoxContainer.new()
	for t in [false, true]:
		var b := HoboTheme.button("DRUŻYNY 2 NA 2" if t else "KAŻDY NA KAŻDEGO", "go" if t == teams else "normal", 90, 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.disabled = t and n != 4
		b.pressed.connect(pick.bind(["teams", t]))
		row2.add_child(b)
	v.add_child(row2)
	if n != 4:
		v.add_child(HoboTheme.label("Tryb 2 na 2 tylko przy 4 graczach.", 22, HoboTheme.MUTE))
	v.add_child(HoboTheme.label("Rodzaj gry", 28, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	var row3 := HBoxContainer.new()
	for f in [false, true]:
		var b := HoboTheme.button("MGŁA" if f else "KLASYCZNY", "go" if f == fog else "normal", 90, 26)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.pressed.connect(pick.bind(["fog", f]))
		row3.add_child(b)
	v.add_child(row3)
	if fog:
		v.add_child(HoboTheme.label("Mgła: po rozstawieniu nikt nikogo nie widzi – ujawnia dopiero atak.", 22, HoboTheme.MUTE))
	for i in n:
		var team := ("A" if i % 2 == 0 else "B") if teams else ""
		var p := HoboTheme.panel(HoboTheme.PANEL)
		p.add_theme_stylebox_override("panel", HoboTheme.sb(HoboTheme.PANEL, HoboTheme.TEAM[team] if team != "" else HoboTheme.PANEL_EDGE, 18, 5, 0))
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
	var back := HoboTheme.button("WRÓĆ", "ghost", 100)
	back.custom_minimum_size.x = 200
	back.pressed.connect(pick.bind("back"))
	nav.add_child(back)
	var go := HoboTheme.button("DALEJ: WYBÓR POSTACI", "go", 100, 28)
	go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	go.pressed.connect(pick.bind("next"))
	nav.add_child(go)
	v.add_child(nav)
	return r

# ——— wybór postaci ———
static func select(pick: Callable, header: String, sel: String, taken: Array, team: String) -> Control:
	var r := _root()
	var v := _column(r, HoboTheme.SAFE_TOP + 10, 14)
	v.add_child(HoboTheme.title(header, 56, HoboTheme.TEAM[team] if team != "" else HoboTheme.INK))
	var g := GridContainer.new()
	g.columns = 4
	g.add_theme_constant_override("h_separation", 10)
	g.add_theme_constant_override("v_separation", 10)
	for ch in Eng.ALL_CH:
		var card := Button.new()
		card.focus_mode = Control.FOCUS_NONE
		card.custom_minimum_size = Vector2(150, 200)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var col := Eng.color(ch)
		var is_taken: bool = taken.has(ch)
		var on: bool = ch == sel
		var st := HoboTheme.sb(col.darkened(0.15) if not is_taken else Color("2a2018"), HoboTheme.GOLD if on else HoboTheme.PANEL_EDGE, 14, 8 if on else 4, 0)
		st.set_content_margin_all(4)
		for s in ["normal", "hover", "pressed", "disabled"]:
			card.add_theme_stylebox_override(s, st)
		card.disabled = is_taken
		card.pressed.connect(pick.bind(["ch", ch]))
		var cv := VBoxContainer.new()
		cv.set_anchors_preset(Control.PRESET_FULL_RECT)
		cv.offset_left = 6; cv.offset_right = -6; cv.offset_top = 6; cv.offset_bottom = -4
		cv.add_theme_constant_override("separation", 0)
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var t := _tex_rect(art(ch), Vector2.ZERO)
		t.size_flags_vertical = Control.SIZE_EXPAND_FILL
		if is_taken:
			t.modulate = Color(0.35, 0.35, 0.35)
		cv.add_child(t)
		var nl := HoboTheme.title(Eng.short_name(ch), 26, HoboTheme.INK)
		nl.add_theme_constant_override("outline_size", 6)
		cv.add_child(nl)
		cv.add_child(HoboTheme.label("ZAJĘTY" if is_taken else Eng.role(ch), 15, HoboTheme.HIT if is_taken else Color(1, 1, 1, 0.85)))
		card.add_child(cv)
		g.add_child(card)
	v.add_child(g)
	# karta wybranej postaci
	var col := Eng.color(sel)
	var info := HoboTheme.panel(HoboTheme.PANEL)
	info.add_theme_stylebox_override("panel", HoboTheme.sb(HoboTheme.PANEL, col, 20, 5, 0))
	info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var outer := VBoxContainer.new()
	var ih := HBoxContainer.new()
	ih.add_child(_tex_rect(art(sel), Vector2(240, 240), false))
	var iv := VBoxContainer.new()
	iv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	iv.add_theme_constant_override("separation", 6)
	var nm := HoboTheme.title(sel.to_upper(), 50, col.lightened(0.3))
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	iv.add_child(nm)
	iv.add_child(HoboTheme.label("%s · %d HP · %d fazy" % [Eng.role(sel), Rules.max_hp(sel), Rules.phases(sel)], 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
	var stv := Eng.stats(sel)
	for i in 3:
		var sr := HBoxContainer.new()
		var sl := HoboTheme.label(STAT_NAMES[i], 20, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT)
		sl.custom_minimum_size.x = 150
		sl.autowrap_mode = TextServer.AUTOWRAP_OFF
		sr.add_child(sl)
		var bars := _Bars.new()
		bars.n = int(stv[i]); bars.col = col.lightened(0.1)
		bars.custom_minimum_size = Vector2(150, 18)
		bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		sr.add_child(bars)
		iv.add_child(sr)
	ih.add_child(iv)
	outer.add_child(ih)
	outer.add_child(HoboTheme.label(Eng.desc(sel), 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
	outer.add_child(HoboTheme.label("Rzut kołem bonusów: " + Rules.trigger_why(sel) + ".", 20, HoboTheme.GOLD, HORIZONTAL_ALIGNMENT_LEFT))
	info.add_child(outer)
	v.add_child(info)
	var go := HoboTheme.button("WYBIERAM: " + Eng.short_name(sel).to_upper(), "go", 110, 34)
	go.disabled = taken.has(sel)
	go.pressed.connect(pick.bind("ok"))
	v.add_child(go)
	return r

# ——— przekaż telefon ———
static func handover(pick: Callable, who: String, ch: String, what: String, col: Color) -> Control:
	var r := _root(Color("170f09"))
	var v := _column(r, HoboTheme.SAFE_TOP + 110, 24)
	v.add_child(HoboTheme.title("PRZEKAŻ TELEFON", 78))
	_spacer(v, 20)
	if ch != "":
		var av := _Circle.new()
		av.tex = art(ch); av.ring = col
		av.custom_minimum_size = Vector2(300, 300)
		av.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(av)
	v.add_child(HoboTheme.title(who.to_upper(), 54, HoboTheme.INK))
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
## rows: [{name, ch, col, h0, h1, ko, dealt}]
static func summary(pick: Callable, rnd: int, rows: Array) -> Control:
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
	v.add_child(HoboTheme.title("KONIEC RUNDY %d" % rnd, 56))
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
			rv.add_child(HoboTheme.label("zadał %d" % row.dealt, 20, HoboTheme.GOLD))
		h.add_child(rv)
		p.add_child(h)
		v.add_child(p)
	v.add_child(HoboTheme.label("Dotknij, aby kontynuować", 22, HoboTheme.MUTE))
	r.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			pick.call("next"))
	return r

# ——— koniec gry ———
## rows: [{name, ch, col, d, m, last, total, alive}] posortowane malejąco
static func end_screen(pick: Callable, winner_txt: String, win_ch: String, rows: Array, note: String) -> Control:
	var r := _root()
	var v := _column(r, HoboTheme.SAFE_TOP + 20, 12)
	v.add_child(HoboTheme.title("KONIEC GRY", 60, HoboTheme.INK))
	if win_ch != "":
		v.add_child(_tex_rect(art(win_ch), Vector2(0, 330), false))
	v.add_child(HoboTheme.title(winner_txt.to_upper() + "!", 50))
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
class _Bars extends Control:
	var n := 3
	var col := Color.WHITE
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x / 5.0
		for i in 5:
			draw_rect(Rect2(i * w + 2, 0, w - 4, size.y), col if i < n else Color(1, 1, 1, 0.12))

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
