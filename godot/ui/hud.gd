class_name Hud
extends Control
## Warstwa interfejsu nad planszą: górny pasek (runda, strefa, portrety z HP), baner, komunikat, dolny panel pod kciuk.
## Ważne: sam Hud i jego kontenery nie łapią dotyku (MOUSE_FILTER_IGNORE) – dotyk łapią tylko widoczne panele
## i przyciski, więc plansza pod spodem zawsze reaguje (błąd z wersji Unity: za duże panele blokowały planszę).

signal menu_pressed

var top: PanelContainer
var round_lbl: Label
var zone_lbl: Label
var portraits: HBoxContainer
var mute_btn: Button
var banner: Label
var popup: PanelContainer
var popup_lbl: Label
var bottom_wrap: MarginContainer
var bottom: PanelContainer
var bottom_box: VBoxContainer
var log_lines: Array[String] = []

var _banner_tw: Tween
var _pop_tw: Tween
var _port := {}   # id -> {"box": Control, "pips": Control}

func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = HoboTheme.theme()

func _ready() -> void:
	# ——— górny pasek ———
	top = HoboTheme.panel(HoboTheme.BG2)
	var sb := HoboTheme.sb(HoboTheme.BG2, HoboTheme.PANEL_EDGE, 0, 0, 0)
	sb.border_width_bottom = 4
	sb.content_margin_top = HoboTheme.SAFE_TOP + 6
	sb.content_margin_bottom = 10
	top.add_theme_stylebox_override("panel", sb)
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(top)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	top.add_child(hb)
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 0)
	rv.custom_minimum_size = Vector2(150, 0)
	round_lbl = HoboTheme.title("RUNDA 1", 40, HoboTheme.INK)
	round_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	zone_lbl = HoboTheme.label("strefa: cała plansza", 20, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT)
	zone_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	rv.add_child(round_lbl); rv.add_child(zone_lbl)
	hb.add_child(rv)
	portraits = HBoxContainer.new()
	portraits.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	portraits.alignment = BoxContainer.ALIGNMENT_CENTER
	portraits.add_theme_constant_override("separation", 8)
	portraits.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(portraits)
	mute_btn = HoboTheme.button("", "ghost", 72, 22)
	mute_btn.custom_minimum_size = Vector2(120, 72)
	mute_btn.pressed.connect(_toggle_mute)
	hb.add_child(mute_btn)
	var mb := HoboTheme.button("Menu", "ghost", 72, 22)
	mb.custom_minimum_size = Vector2(104, 72)
	mb.pressed.connect(func(): menu_pressed.emit())
	hb.add_child(mb)
	_update_mute()

	# ——— baner (np. FAZA II) ———
	banner = HoboTheme.title("", 96)
	banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	banner.position = Vector2(-360, 360)
	banner.size = Vector2(720, 140)
	banner.pivot_offset = Vector2(360, 70)
	banner.visible = false
	add_child(banner)

	# ——— komunikat (np. DODATKOWA AKCJA!) ———
	popup = HoboTheme.panel(HoboTheme.PANEL)
	popup.set_anchors_preset(Control.PRESET_CENTER_TOP)
	popup.position = Vector2(-300, 520)
	popup.custom_minimum_size = Vector2(600, 0)
	popup.mouse_filter = Control.MOUSE_FILTER_IGNORE
	popup.visible = false
	popup_lbl = HoboTheme.label("", 30, HoboTheme.INK)
	popup.add_child(popup_lbl)
	add_child(popup)

	# ——— dolny panel: tylko tak wysoki jak zawartość ———
	bottom_wrap = MarginContainer.new()
	bottom_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.add_theme_constant_override("margin_left", 14)
	bottom_wrap.add_theme_constant_override("margin_right", 14)
	bottom_wrap.add_theme_constant_override("margin_bottom", HoboTheme.SAFE_BOTTOM)
	add_child(bottom_wrap)
	bottom = HoboTheme.panel(HoboTheme.PANEL)
	bottom.mouse_filter = Control.MOUSE_FILTER_STOP
	bottom_wrap.add_child(bottom)
	bottom_box = VBoxContainer.new()
	bottom_box.add_theme_constant_override("separation", 12)
	bottom.add_child(bottom_box)
	bottom.visible = false

var fog_tag := false   # tryb Mgła – widoczny znacznik w pasku

func set_round(r: int, zone: int, br: int) -> void:
	round_lbl.text = "RUNDA %d" % r
	if zone >= br or zone >= 3:
		var nxt := 4 if r <= 3 else (7 if r <= 6 else 10)
		zone_lbl.text = "strefa za %d %s" % [nxt - r, "rundę" if nxt - r == 1 else "rundy"] if Rules.zone_r(nxt, br) < br else "strefa: cała plansza"
	else:
		zone_lbl.text = "strefa: promień %d" % zone
	if fog_tag:
		zone_lbl.text = "MGŁA · " + zone_lbl.text

## Portrety graczy w górnym pasku (budowane raz na partię, potem tylko aktualizacja).
func build_portraits(players: Array, ring_of: Callable) -> void:
	for c in portraits.get_children():
		c.queue_free()
	_port.clear()
	for p in players:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 2)
		box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var av := _Avatar.new()
		av.tex = load("res://assets/chars/%s/avatar.jpg" % Eng.CH_KEY.get(p.ch, "byku"))
		av.ring = ring_of.call(p)
		av.custom_minimum_size = Vector2(60, 60)
		box.add_child(av)
		var pips := _Pips.new()
		pips.custom_minimum_size = Vector2(60, 10)
		box.add_child(pips)
		portraits.add_child(box)
		_port[p.id] = {"av": av, "pips": pips}
	update_portraits(players)

func update_portraits(players: Array) -> void:
	for p in players:
		var e = _port.get(p.id)
		if e == null:
			continue
		e.pips.hp = p.hp if p.alive else 0
		e.pips.queue_redraw()
		e.av.dead = not p.alive
		e.av.queue_redraw()

func set_portrait_hp(id: String, hp: int) -> void:
	var e = _port.get(id)
	if e:
		e.pips.hp = hp
		e.pips.queue_redraw()

func show_banner(text: String, col := HoboTheme.GOLD, dur := 0.9) -> void:
	banner.text = text
	banner.add_theme_color_override("font_color", col)
	banner.visible = true
	banner.modulate.a = 1.0
	banner.scale = Vector2(2.0, 2.0)
	if _banner_tw and _banner_tw.is_valid():
		_banner_tw.kill()
	_banner_tw = create_tween()
	_banner_tw.tween_property(banner, "scale", Vector2(0.95, 0.95), 0.18).set_ease(Tween.EASE_OUT)
	_banner_tw.tween_property(banner, "scale", Vector2.ONE, 0.08)
	_banner_tw.tween_interval(dur)
	_banner_tw.tween_property(banner, "modulate:a", 0.0, 0.25)
	_banner_tw.tween_callback(func(): banner.visible = false)

func show_popup(title_txt: String, sub := "", dur := 1.0) -> void:
	popup_lbl.text = title_txt + ("\n" + sub if sub != "" else "")
	popup.visible = true
	popup.modulate.a = 0.0
	if _pop_tw and _pop_tw.is_valid():
		_pop_tw.kill()
	_pop_tw = create_tween()
	_pop_tw.tween_property(popup, "modulate:a", 1.0, 0.15)
	_pop_tw.tween_interval(dur)
	_pop_tw.tween_property(popup, "modulate:a", 0.0, 0.2)
	_pop_tw.tween_callback(func(): popup.visible = false)

# ——— dolny panel ———
func bottom_clear() -> void:
	for c in bottom_box.get_children():
		bottom_box.remove_child(c)
		c.queue_free()
	bottom.visible = false

func bottom_add(c: Control) -> Control:
	bottom_box.add_child(c)
	bottom.visible = true
	return c

func bottom_row(buttons: Array, cols := 0) -> Control:
	var n := buttons.size()
	if cols <= 0:
		cols = n if n <= 3 else 2
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 12)
	g.add_theme_constant_override("v_separation", 12)
	for b in buttons:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		g.add_child(b)
	return bottom_add(g)

## Dziennik zdarzeń w trakcie odtwarzania (3 ostatnie linie).
func log_add(s: String) -> void:
	log_lines.append(s)
	while log_lines.size() > 3:
		log_lines.pop_front()

func log_text() -> String:
	return "\n".join(log_lines)

func _toggle_mute() -> void:
	Sfx.set_muted(not (Sfx.I and Sfx.I.muted))
	_update_mute()

func _update_mute() -> void:
	mute_btn.text = "Cisza" if Sfx.I and Sfx.I.muted else "Dźwięk"

class _Avatar extends Control:
	var tex: Texture2D
	var ring := Color.WHITE
	var dead := false
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var r := size.x / 2.0
		var c := size / 2.0
		draw_circle(c, r, HoboTheme.PANEL_EDGE)
		if tex:
			# portret w kole: rysujemy teksturę i maskujemy wieloboku koła (tanio, bez shadera)
			var pts := PackedVector2Array(); var uvs := PackedVector2Array()
			for i in 32:
				var a := TAU * i / 32.0
				var v := Vector2(cos(a), sin(a))
				pts.append(c + v * (r - 4)); uvs.append(Vector2(0.5, 0.5) + v * 0.5)
			draw_colored_polygon(pts, Color(0.35, 0.35, 0.35) if dead else Color.WHITE, uvs, tex)
		draw_arc(c, r - 2, 0, TAU, 32, Color(0.4, 0.4, 0.4) if dead else ring, 4.0, true)
		if dead:
			draw_line(c + Vector2(-r * 0.6, -r * 0.6), c + Vector2(r * 0.6, r * 0.6), HoboTheme.HIT, 5.0)
			draw_line(c + Vector2(r * 0.6, -r * 0.6), c + Vector2(-r * 0.6, r * 0.6), HoboTheme.HIT, 5.0)

class _Pips extends Control:
	var hp := 5
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var w := size.x / 5.0
		var col := HoboTheme.OK if hp > 2 else (Color("f0a020") if hp > 1 else HoboTheme.HIT)
		for i in 5:
			draw_rect(Rect2(i * w + 1, 0, w - 2, size.y), col if i < hp else Color(1, 1, 1, 0.12))
