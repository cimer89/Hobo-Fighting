class_name ModernTheme
## Nowoczesna oprawa ścieżki menu (krok 1–3, Gracze): paleta, typografia i widżety „glass”.
## Reszta gry (plansza, panel planowania) korzysta dalej z HoboTheme.
## Jeden akcent w całym menu: bursztyn ACCENT. Tło: key art z gradientem do grafitowej czerni, winieta, mgła.

const BG := Color("0d0f14")
const ACCENT := Color("f5b83d")
const ACCENT_INK := Color("1a1206")
const TEXT := Color("f2f4f8")
const SUB := Color("a7aebb")
const GLASS := Color(0.07, 0.08, 0.11, 0.58)
const GLASS_HI := Color(0.12, 0.13, 0.17, 0.7)
const EDGE := Color(1, 1, 1, 0.16)
const RADIUS := 24
const KEYART := "res://assets/ui/gen/tla/menu_keyart.webp"
const STAGGER := 0.05

static func f_title() -> Font:
	HoboTheme.fonts()
	return HoboTheme.font_title
static func f_bold() -> Font:
	HoboTheme.fonts()
	return HoboTheme.font_bold
static func f_body() -> Font:
	HoboTheme.fonts()
	return HoboTheme.font_body

static func sb(fill: Color, edge := EDGE, radius := RADIUS, border := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fill
	s.border_color = edge
	s.set_border_width_all(border)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	s.content_margin_left = 20; s.content_margin_right = 20
	s.content_margin_top = 12; s.content_margin_bottom = 12
	return s

static func label(t: String, fs := 26, col := TEXT, bold := false, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_override("font", f_bold() if bold else f_body())
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

## Wciśnięcie: skala 0,97 + rozjaśnienie (rozpędzanie/hamowanie, krótko – sterowanie ma pierwszeństwo).
static func press_fx(b: BaseButton) -> void:
	b.resized.connect(func(): b.pivot_offset = b.size / 2.0)
	b.button_down.connect(func():
		var t := b.create_tween()
		t.tween_property(b, "scale", Vector2(0.97, 0.97), 0.07).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(b, "modulate", Color(1.12, 1.12, 1.12), 0.07))
	b.button_up.connect(func():
		var t := b.create_tween()
		t.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		t.parallel().tween_property(b, "modulate", Color.WHITE, 0.16))

static func _style_button(b: Button, fill: Color, edge: Color, radius := RADIUS) -> void:
	b.add_theme_stylebox_override("normal", sb(fill, edge, radius))
	b.add_theme_stylebox_override("hover", sb(fill.lightened(0.06), edge, radius))
	b.add_theme_stylebox_override("pressed", sb(fill.lightened(0.1), edge, radius))
	b.add_theme_stylebox_override("disabled", sb(Color(fill, fill.a * 0.4), Color(edge, 0.08), radius))
	var fo := sb(fill, Color(ACCENT, 0.9), radius, 2)
	b.add_theme_stylebox_override("focus", fo)
	b.focus_mode = Control.FOCUS_NONE

## Karta wyboru: okrągły badge z ikoną, tytuł + podpis; primary = wypełniona akcentem.
static func card(title: String, sub: String, icon: String, primary: bool, pick: Callable, val) -> Button:
	var b := Button.new()
	b.custom_minimum_size = Vector2(0, 116)
	_style_button(b, ACCENT if primary else GLASS, Color(1, 1, 1, 0.35) if primary else EDGE)
	var h := HBoxContainer.new()
	h.set_anchors_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 18; h.offset_right = -22
	h.add_theme_constant_override("separation", 18)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge := _Badge.new()
	badge.tex = WorldUiIcons.tex(icon) if icon != "" else null
	badge.fill = Color(0, 0, 0, 0.22) if primary else Color(1, 1, 1, 0.07)
	badge.custom_minimum_size = Vector2(76, 76)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(badge)
	var v := VBoxContainer.new()
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl := label(title, 32, ACCENT_INK if primary else TEXT, true)
	tl.autowrap_mode = TextServer.AUTOWRAP_OFF
	v.add_child(tl)
	if sub != "":
		v.add_child(label(sub, 19, Color(ACCENT_INK, 0.75) if primary else SUB))
	h.add_child(v)
	var chev := label("›", 46, ACCENT_INK if primary else Color(TEXT, 0.5), true)
	chev.autowrap_mode = TextServer.AUTOWRAP_OFF
	h.add_child(chev)
	b.add_child(h)
	b.pressed.connect(pick.bind(val))
	press_fx(b)
	return b

## Mały przycisk tekstowy (szkło).
static func pill_button(t: String, pick: Callable, val, primary := false, h := 88) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, h)
	b.add_theme_font_override("font", f_bold())
	b.add_theme_font_size_override("font_size", 26)
	var c := ACCENT_INK if primary else TEXT
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, c)
	_style_button(b, ACCENT if primary else GLASS, Color(1, 1, 1, 0.3) if primary else EDGE, h / 2)
	b.pressed.connect(pick.bind(val))
	press_fx(b)
	return b

## Okrągły przycisk-ikona (← Wróć, dźwięk) w rogu.
static func icon_button(kind: String, pick: Callable, val, muted := false) -> Button:
	var b := _IconBtn.new()
	b.kind = kind
	b.muted = muted
	b.custom_minimum_size = Vector2(88, 88)
	_style_button(b, GLASS, EDGE, 44)
	b.pressed.connect(pick.bind(val))
	press_fx(b)
	return b

## Tło: key art (cover) z lekkim „oddechem”, gradient do BG u dołu, winieta, dryfująca mgła.
static func background(r: Control) -> void:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.clip_contents = true
	r.add_child(holder)
	var t := TextureRect.new()
	t.texture = load(KEYART)
	t.set_anchors_preset(Control.PRESET_FULL_RECT)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.modulate = Color(0.78, 0.8, 0.9)
	holder.add_child(t)
	t.resized.connect(func(): t.pivot_offset = Vector2(t.size.x * 0.5, t.size.y * 0.4))
	t.ready.connect(func():
		var tw := t.create_tween().set_loops()
		tw.tween_property(t, "scale", Vector2(1.04, 1.04), 7.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tw.tween_property(t, "scale", Vector2.ONE, 7.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT))
	r.add_child(_grad_rect([0.0, 0.22, 0.42, 0.6, 1.0], [Color(BG, 0.7), Color(BG, 0.1), Color(BG, 0.15), Color(BG, 0.86), Color(BG, 0.98)]))
	var mist := _Mist.new()
	mist.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.add_child(mist)
	var vg := GradientTexture2D.new()
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.55, 1.0])
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0.6)])
	vg.gradient = g
	vg.fill = GradientTexture2D.FILL_RADIAL
	vg.fill_from = Vector2(0.5, 0.45)
	vg.fill_to = Vector2(1.05, 1.0)
	vg.width = 128; vg.height = 256
	var vr := TextureRect.new()
	vr.texture = vg
	vr.set_anchors_preset(Control.PRESET_FULL_RECT)
	vr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vr.stretch_mode = TextureRect.STRETCH_SCALE
	vr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(vr)

static func _grad_rect(offs: Array, cols: Array) -> TextureRect:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(offs)
	g.colors = PackedColorArray(cols)
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill_to = Vector2(0, 1)
	gt.width = 4; gt.height = 256
	var ov := TextureRect.new()
	ov.texture = gt
	ov.set_anchors_preset(Control.PRESET_FULL_RECT)
	ov.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ov.stretch_mode = TextureRect.STRETCH_SCALE
	ov.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return ov

## Wejście elementów: zanikanie + przesunięcie (dir: 1 z prawej, −1 z lewej, 0 z dołu), stagger 50 ms.
static func enter(items: Array, dir := 0) -> void:
	for i in items.size():
		var c: Control = items[i]
		c.modulate.a = 0.0
		var d := float(i) * STAGGER
		c.ready.connect(func():
			await c.get_tree().process_frame
			var p0 := c.position
			c.position = p0 + (Vector2(40.0 * dir, 0) if dir != 0 else Vector2(0, 24))
			var t := c.create_tween()
			t.tween_interval(d)
			t.tween_property(c, "modulate:a", 1.0, 0.25).set_ease(Tween.EASE_OUT)
			t.parallel().tween_property(c, "position", p0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT), CONNECT_ONE_SHOT)

# ——— kontrolki rysowane ———
class _Badge extends Control:
	var tex: Texture2D
	var fill := Color(1, 1, 1, 0.08)
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _draw() -> void:
		var c := size / 2.0
		var r := minf(size.x, size.y) / 2.0
		draw_circle(c, r, fill)
		draw_arc(c, r - 0.5, 0, TAU, 48, Color(1, 1, 1, 0.14), 1.5, true)
		if tex:
			var s := r * 1.25
			draw_texture_rect(tex, Rect2(c - Vector2(s, s) / 2.0, Vector2(s, s)), false)

class _IconBtn extends Button:
	var kind := "back"
	var muted := false
	func _draw() -> void:
		var c := size / 2.0
		var col := ModernTheme.TEXT
		if kind == "back":
			draw_line(c + Vector2(14, 0), c + Vector2(-12, 0), col, 4.0, true)
			draw_polyline(PackedVector2Array([c + Vector2(-2, -11), c + Vector2(-13, 0), c + Vector2(-2, 11)]), col, 4.0, true)
		else:
			# głośnik: prostokąt + lejek + fale / przekreślenie
			var p := PackedVector2Array([c + Vector2(-16, -6), c + Vector2(-8, -6), c + Vector2(2, -15), c + Vector2(2, 15), c + Vector2(-8, 6), c + Vector2(-16, 6)])
			draw_colored_polygon(p, col)
			if muted:
				draw_line(c + Vector2(8, -8), c + Vector2(20, 8), ModernTheme.ACCENT, 3.5, true)
				draw_line(c + Vector2(20, -8), c + Vector2(8, 8), ModernTheme.ACCENT, 3.5, true)
			else:
				draw_arc(c + Vector2(2, 0), 9, -0.9, 0.9, 12, col, 3.0, true)
				draw_arc(c + Vector2(2, 0), 16, -0.9, 0.9, 16, Color(col, 0.6), 3.0, true)

## Mgła: miękkie kłęby dryfujące poziomo w dolnej połowie (nawiązanie do „Blind”).
class _Mist extends Control:
	var t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	func _draw() -> void:
		for i in 9:
			var ph := float(i) * 2.13
			var x := fposmod(float(i) * 140.0 + t * (10.0 + i * 2.5), size.x + 400.0) - 200.0
			var y := size.y * (0.5 + 0.06 * float(i % 4)) + sin(t * 0.4 + ph) * 18.0
			var r := 150.0 + 40.0 * sin(ph)
			for k in 5:
				draw_circle(Vector2(x, y), r * (1.0 - k * 0.18), Color(0.78, 0.84, 0.95, 0.018))

## Logo: BLIND biały, INSTINCT w akcencie, szeroki odstęp liter, cienka linia, delikatna poświata.
## Wejście (raz na uruchomienie): zanikanie + uniesienie z hamowaniem (ease-out), linia rozwija się od środka.
class Logo extends Control:
	static var played := false
	var t := 0.0
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		t = 0.0 if not played else 5.0
		played = true
	func _process(d: float) -> void:
		t += d
		queue_redraw()
	static func _ease(k: float) -> float:
		k = clampf(k, 0.0, 1.0)
		return 1.0 - pow(1.0 - k, 3.0)
	func _tracked(txt: String, fs: int, track: float, center: Vector2, col: Color, glow: Color) -> void:
		var f := ModernTheme.f_title()
		var w := 0.0
		var ws := []
		for ch in txt:
			var cw := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			ws.append(cw)
			w += cw + track
		w -= track
		var x := center.x - w / 2.0
		var y := center.y + fs * 0.36
		for i in txt.length():
			for g in 3:
				var o := float(g + 1) * 2.5
				for dv in [Vector2(o, 0), Vector2(-o, 0), Vector2(0, o), Vector2(0, -o)]:
					draw_string(f, Vector2(x, y) + dv, txt[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(glow, glow.a / (g + 1)))
			draw_string(f, Vector2(x, y), txt[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
			x += float(ws[i]) + track
	func _draw() -> void:
		var cx := size.x / 2.0
		var breath := sin(t * 1.6) * 0.5 + 0.5
		var k1 := _ease((t - 0.05) / 0.5)
		var k2 := _ease((t - 0.2) / 0.5)
		var k3 := _ease((t - 0.45) / 0.45)
		_tracked("BLIND", 150, 14.0, Vector2(cx, size.y * 0.34 + (1.0 - k1) * 26.0), Color(ModernTheme.TEXT, k1), Color(1, 1, 1, 0.05 * k1))
		_tracked("INSTINCT", 74, 22.0, Vector2(cx, size.y * 0.34 + 118.0 + (1.0 - k2) * 20.0), Color(ModernTheme.ACCENT, k2), Color(ModernTheme.ACCENT, (0.08 + 0.05 * breath) * k2))
		var lw := 300.0 * k3
		var ly := size.y * 0.34 + 178.0
		draw_line(Vector2(cx - lw / 2.0, ly), Vector2(cx + lw / 2.0, ly), Color(ModernTheme.ACCENT, 0.85 * k3), 2.0, true)
		var sub := "TAKTYCZNA BIJATYKA NA RYNKU"
		var fs := 20
		var f := ModernTheme.f_bold()
		var w := f.get_string_size(sub, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + sub.length() * 3.0
		var x := cx - w / 2.0
		for ch in sub:
			draw_string(f, Vector2(x, ly + 40.0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(ModernTheme.SUB, k3))
			x += f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 3.0

## Wskaźnik kroków: paski (bieżący i zrobione w akcencie) + „1/3”.
class Steps extends Control:
	var step := 1
	var total := 3
	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(200, 40)
	func _draw() -> void:
		if total <= 0:
			return
		var bw := 44.0
		var gap := 10.0
		var w := total * bw + (total - 1) * gap
		var x0 := size.x / 2.0 - w / 2.0 - 30.0
		for i in total:
			var col := ModernTheme.ACCENT if i < step else Color(1, 1, 1, 0.22)
			var r := Rect2(x0 + i * (bw + gap), size.y / 2.0 - 3.0, bw, 6.0)
			draw_rect(r, col)
		var f := ModernTheme.f_bold()
		draw_string(f, Vector2(x0 + w + 16.0, size.y / 2.0 + 8.0), "%d/%d" % [step, total], HORIZONTAL_ALIGNMENT_LEFT, -1, 22, ModernTheme.SUB)

## Przełącznik Człowiek/Bot (toggle) – stan zmienia przebieg (pick), widżet tylko rysuje.
class Switch extends Button:
	var on := true
	func _init() -> void:
		focus_mode = Control.FOCUS_NONE
		custom_minimum_size = Vector2(96, 56)
		flat = true
	func _draw() -> void:
		var r := Rect2(Vector2(4, (size.y - 48.0) / 2.0), Vector2(size.x - 8.0, 48.0))
		var sbx := ModernTheme.sb(ModernTheme.ACCENT if on else Color(1, 1, 1, 0.14), Color(1, 1, 1, 0.2), 24)
		sbx.draw(get_canvas_item(), r)
		var kx := r.end.x - 24.0 if on else r.position.x + 24.0
		draw_circle(Vector2(kx, r.get_center().y), 19.0, Color.WHITE if on else Color("cfd4dc"))
