class_name NeonSign
extends Node2D
## Napis na szyldzie rysowany fontem (łatwa zmiana tekstu, per-litera on/off):
## - tryb neon (pub „Pod Kuflem”): różowe rurki z poświatą, litera „K” co 6–12 s gaśnie z zacinaniem,
##   gag: chwilowo „OSTATNIA RUNDA!” (miganie);
## - tryb malowany (kebab): ciemne litery na żółtej desce + żarówki dookoła zapalane po kolei; gag: litera odpada.
## Przerysowanie tylko przy zmianie stanu (nie co klatkę).

var text := "POD KUFLEM"
var neon := true
var fs := 30
var col := Color("ff4f9a")
var box := Vector2(184, 38)     # obszar deski (żarówki po obwodzie)
var bulbs := false
var flicker_idx := 4            # litera, która „siada” (K)

var alt := ""
var _off := {}                  # indeks litery -> zgaszona
var _gone := {}                 # indeks litery -> odpadła (kebab)
var _seq: Array = []            # [czas, Callable]
var _t := 0.0
var _next := 0.0
var _bulb_t := 0.0
var _rng := RandomNumberGenerator.new()
var glow: Sprite2D
var _bulbs: _Bulbs

func _ready() -> void:
	_rng.seed = hash(text)
	if bulbs:
		# żarówki w osobnym węźle: zmiana co 0,16 s przerysowuje same kółka, nie napis
		_bulbs = _Bulbs.new()
		_bulbs.box = box
		_bulbs.show_behind_parent = true
		add_child(_bulbs)
	_next = _rng.randf_range(3.0, 7.0)
	if neon:
		glow = BoardArt.sprite("glow_warm", self)
		glow.modulate = Color(col, 0.55)
		glow.scale = Vector2(box.x / 150.0, box.y / 90.0)
		glow.show_behind_parent = true

func _process(delta: float) -> void:
	_t += delta
	if bulbs:
		_bulb_t += delta
		if _bulb_t > 0.16 and _bulbs:
			_bulb_t = 0.0
			_bulbs.step += 1
			_bulbs.queue_redraw()
	if not _seq.is_empty():
		while not _seq.is_empty() and _t >= _seq[0][0]:
			var step: Array = _seq.pop_front()
			step[1].call()
		return
	if neon and _t >= _next and alt == "":
		_t = 0.0
		_next = _rng.randf_range(6.0, 12.0)
		_stutter(flicker_idx, _rng.randf_range(0.6, 1.6))

## Litera zacina się (on/off) i gaśnie na chwilę.
func _stutter(i: int, hold: float) -> void:
	var t := _t
	var ks := [0.0, 0.07, 0.15, 0.22, 0.3]
	for j in ks.size():
		var off := j % 2 == 0
		_seq.append([t + ks[j], func(): _set_off(i, off)])
	_seq.append([t + 0.3 + hold, func(): _set_off(i, false)])
	_seq.append([t + 0.36 + hold, func(): _set_off(i, true)])
	_seq.append([t + 0.42 + hold, func(): _set_off(i, false)])

func _set_off(i: int, off: bool) -> void:
	if off:
		_off[i] = true
	else:
		_off.erase(i)
	if glow:
		glow.modulate.a = 0.55 * (1.0 - 0.6 * float(_off.size()) / maxf(1.0, text.length()))
	queue_redraw()

## Gag: chwilowy inny napis z miganiem (np. „OSTATNIA RUNDA!”).
func flash_text(t: String, dur := 2.6) -> void:
	alt = t
	_seq.clear()
	var t0 := _t
	for k in 7:   # nieparzysta liczba kroków: miganie kończy się zapalonym napisem
		var on := k % 2 == 0
		_seq.append([t0 + k * 0.12, func(): visible_text(on)])
	_seq.append([t0 + dur, func():
		alt = ""
		_off.clear()
		queue_redraw()])
	queue_redraw()

func visible_text(on: bool) -> void:
	if glow:
		glow.modulate.a = 0.6 if on else 0.15
	modulate.a = 1.0 if on else 0.55
	queue_redraw()

## Gag kebabu: litera odpada (spada po łuku z obrotem, zostaje dziura w napisie).
func drop_letter(i: int, layer: Node2D) -> void:
	if _gone.has(i) or i < 0 or i >= text.length():
		return
	_gone[i] = true
	queue_redraw()
	var f := HoboTheme.font_title
	var lx := _letter_x(i, f) + f.get_string_size(text[i], HORIZONTAL_ALIGNMENT_LEFT, -1, _fs_for(text)).x / 2.0
	var l := _Letter.new()
	l.ch = text[i]; l.fs = _fs_for(text); l.col = Color("7a1f12")
	l.position = layer.to_local(to_global(Vector2(lx, fs * 0.36)))
	layer.add_child(l)
	var tw := l.create_tween()
	# zapowiedź: litera się chwieje, potem odpada (przyspieszenie), odbija się od bruku i znika
	tw.tween_property(l, "rotation", 0.25, 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_property(l, "rotation", -0.15, 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_property(l, "rotation", 0.3, 0.1)
	var p0 := l.position
	var p1 := p0 + Vector2(22, 70)
	tw.tween_method(func(k: float):
		l.position = p0.lerp(p1, k) + Vector2(0, -sin(PI * k * 0.5) * 6.0)
		l.rotation = 0.3 + k * 2.6, 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(l, "position", p1 + Vector2(10, -12), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "position", p1 + Vector2(16, 0), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_interval(1.4)
	tw.tween_property(l, "modulate:a", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

func _letter_x(i: int, f: Font) -> float:
	var tx := alt if alt != "" else text
	var w := f.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs_for(tx)).x
	return -w / 2.0 + f.get_string_size(tx.substr(0, i), HORIZONTAL_ALIGNMENT_LEFT, -1, _fs_for(tx)).x

func _fs_for(tx: String) -> int:
	var f := HoboTheme.font_title
	var w := f.get_string_size(tx, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	return fs if w <= box.x - 14.0 else int(fs * (box.x - 14.0) / w)

## Rysowanie przebiegami (wszystkie obrysy, potem wszystkie wypełnienia) – kolejne polecenia z tą samą teksturą
## fontu łączą się w jedno wywołanie rysowania (przy rysowaniu litera po literze było ich ~3 na literę).
func _draw() -> void:
	HoboTheme.fonts()
	var f := HoboTheme.font_title
	var tx := alt if alt != "" else text
	var size := _fs_for(tx)
	var x := _letter_x(0, f)
	var y := size * 0.36
	var lit := []
	var dead := []
	for i in tx.length():
		var c := tx[i]
		var p := Vector2(x, y)
		x += f.get_string_size(c, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		if c == " " or (alt == "" and _gone.has(i)):
			continue
		if neon and _off.has(i) and alt == "":
			dead.append([p, c])
		else:
			lit.append([p, c])
	if neon:
		var cc := col if alt == "" else Color("ffd84a")
		for l in lit:
			draw_string_outline(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 12, Color(cc, 0.22))
		for l in lit:
			draw_string_outline(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 5, Color(cc, 0.9))
		for l in dead:
			draw_string_outline(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color("2a1018"))
		for l in lit:
			draw_string(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, cc.lightened(0.7))
		for l in dead:
			draw_string(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("6a2a44"))
	else:
		for l in lit:
			draw_string_outline(f, l[0] + Vector2(1.5, 1.5), l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, 2, Color(0.4, 0.2, 0.05, 0.5))
		for l in lit:
			draw_string(f, l[0], l[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("7a1f12"))

class _Bulbs extends Node2D:
	var box := Vector2(120, 30)
	var step := 0
	func _draw() -> void:
		var pts := []
		var nx := 11; var ny := 2
		for i in nx:
			pts.append(Vector2(-box.x / 2 + box.x * (i + 0.5) / nx, -box.y / 2))
		for i in ny:
			pts.append(Vector2(box.x / 2, -box.y / 2 + box.y * (i + 0.5) / ny))
		for i in nx:
			pts.append(Vector2(box.x / 2 - box.x * (i + 0.5) / nx, box.y / 2))
		for i in ny:
			pts.append(Vector2(-box.x / 2, box.y / 2 - box.y * (i + 0.5) / ny))
		# żarówki = sprite'y z atlasu (jedno wywołanie rysowania; draw_circle dawało osobne wywołanie na kółko)
		var t_on := BoardArt.tex("bulb_on")
		var t_off := BoardArt.tex("bulb_off")
		if t_on == null or t_off == null:
			return
		var off := t_on.get_size() / 2.0
		for i in pts.size():
			draw_texture(t_on if (i + step) % 3 == 0 else t_off, pts[i] - off)

class _Letter extends Node2D:
	var ch := "A"
	var fs := 20
	var col := Color.BLACK
	func _draw() -> void:
		var f := HoboTheme.font_title
		var w := f.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(f, Vector2(-w / 2, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color("f2b632"))
		draw_string(f, Vector2(-w / 2, 0), ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
