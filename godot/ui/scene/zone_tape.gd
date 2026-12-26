class_name ZoneTape
extends Node2D
## Granica strefy jako taśma straży miejskiej „NIE PRZEKRACZAĆ” (Line2D z powtarzaną teksturą) + koguty na rogach
## (miganie czerwony/niebieski). Pola poza strefą rysuje BoardView czerwonawymi płytami z pasami.
## Zmniejszenie strefy: taśma rozwija się wokół nowej granicy (1,2 s, hamowanie). Tylko dekoracja.

var board: BoardView
var _lines: Array[Line2D] = []
var _loops: Array = []          # zamknięte pętle punktów granicy
var _beacons: Array[Node2D] = []
var _tw: Tween

# krawędź heksa dla kierunku Hexes.DIRS[d] (wierzchołki hex_poly): SE, NE, N, NW, SW, S
const EDGE := [[0, 1], [5, 0], [4, 5], [3, 4], [2, 3], [1, 2]]

func rebuild(animate: bool) -> void:
	for l in _lines:
		l.queue_free()
	_lines.clear()
	for b in _beacons:
		b.queue_free()
	_beacons.clear()
	if _tw and _tw.is_valid():
		_tw.kill()
	var z := board.zone
	if z >= board.br or board.cells.is_empty():
		return
	_loops = _boundary(z)
	var tape := BoardArt.file_tex("tape")
	for loop in _loops:
		# cień taśmy + taśma
		var sh := Line2D.new()
		sh.width = maxf(6.0, board.s * 0.16)
		sh.default_color = Color(0.1, 0.06, 0.03, 0.35)
		sh.joint_mode = Line2D.LINE_JOINT_ROUND
		sh.closed = true
		sh.position = Vector2(2, 4)
		add_child(sh)
		_lines.append(sh)
		var l := Line2D.new()
		l.texture = tape
		l.texture_mode = Line2D.LINE_TEXTURE_TILE
		l.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		l.width = maxf(8.0, board.s * 0.19)
		l.joint_mode = Line2D.LINE_JOINT_ROUND
		l.closed = true
		l.position = Vector2(0, -2)
		add_child(l)
		_lines.append(l)
	# koguty na 6 rogach granicy (środek zewnętrznej krawędzi pola narożnego)
	for i in 6:
		var d: Array = Hexes.DIRS[i]
		var corner := [d[0] * z, d[1] * z]
		var a := deg_to_rad(30.0 - 60.0 * i)
		var p := board.pos_of(corner) + Vector2(cos(a), sin(a) * BoardView.SQ) * board.s * 0.87
		if z == 0:
			p = board.pos_of([0, 0]) + Vector2(cos(a), sin(a) * BoardView.SQ) * board.s * 0.87
		_beacons.append(_beacon(p, i))
	if animate:
		_set_progress(0.0)
		_tw = create_tween()
		_tw.tween_method(_set_progress, 0.0, 1.0, 1.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(0.5)
		for k in _beacons.size():
			var b := _beacons[k]
			b.scale = Vector2.ZERO
			var t2 := b.create_tween()
			t2.tween_interval(0.6 + 0.18 * k)
			# zapowiedź (przysiad) -> wyskok z rozciągnięciem -> lądowanie ze zgnieceniem -> spoczynek
			t2.tween_property(b, "scale", Vector2(1.25, 0.6), 0.08)
			t2.tween_property(b, "scale", Vector2(0.85, 1.25), 0.12).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			t2.tween_property(b, "scale", Vector2(1.15, 0.85), 0.08)
			t2.tween_property(b, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		_set_progress(1.0)

## Rozwijanie taśmy: część obwodu pętli (0..1).
func _set_progress(k: float) -> void:
	for li in _loops.size():
		var pts: PackedVector2Array = _loops[li]
		var out := PackedVector2Array()
		var total := 0.0
		for i in pts.size():
			total += pts[i].distance_to(pts[(i + 1) % pts.size()])
		var want := total * k
		var acc := 0.0
		out.append(pts[0])
		for i in pts.size():
			var a := pts[i]; var b := pts[(i + 1) % pts.size()]
			var d := a.distance_to(b)
			if acc + d <= want:
				out.append(b); acc += d
			else:
				if d > 0.0:
					out.append(a.lerp(b, (want - acc) / d))
				break
		for j in 2:
			var l := _lines[li * 2 + j]
			l.closed = k >= 0.999
			l.points = pts if k >= 0.999 else out

## Krawędzie między polami w strefie i poza nią, połączone w zamknięte pętle.
func _boundary(z: int) -> Array:
	var segs := []
	for h in board.cells:
		if Eng.hlen(h) > z:
			continue
		var poly := board.hex_poly(board.pos_of(h))
		for d in 6:
			var nb := [h[0] + Hexes.DIRS[d][0], h[1] + Hexes.DIRS[d][1]]
			if Eng.hlen(nb) > z:
				segs.append([poly[EDGE[d][0]], poly[EDGE[d][1]]])
	var loops := []
	while not segs.is_empty():
		var seg: Array = segs.pop_back()
		var loop := PackedVector2Array([seg[0], seg[1]])
		var guard := 0
		while guard < 400:
			guard += 1
			var last := loop[loop.size() - 1]
			var found := -1
			for i in segs.size():
				if segs[i][0].distance_to(last) < 0.5 or segs[i][1].distance_to(last) < 0.5:
					found = i
					break
			if found < 0:
				break
			var sg: Array = segs[found]
			segs.remove_at(found)
			loop.append(sg[1] if sg[0].distance_to(last) < 0.5 else sg[0])
		if loop.size() > 2 and loop[0].distance_to(loop[loop.size() - 1]) < 0.5:
			loop.remove_at(loop.size() - 1)
		loops.append(loop)
	return loops

func _beacon(p: Vector2, i: int) -> Node2D:
	var n := Node2D.new()
	n.position = p
	add_child(n)
	var sc := clampf(board.s / 64.0, 0.8, 1.2)
	var base := BoardArt.sprite("beacon", n)
	base.scale = Vector2(sc, sc)
	var glow := BoardArt.sprite("glow_red" if i % 2 == 0 else "glow_blue", n, Vector2(0, -16 * sc))   # kolor w teksturze, nie w modulate (łączenie wywołań)
	glow.scale = Vector2(1.3, 1.0) * sc
	var red := i % 2 == 0
	if is_inside_tree():
		# miganie: twarde przełączenie kolorów (jak prawdziwy kogut), ruch drugorzędny – pulsowanie łuny
		var t := n.create_tween().set_loops()
		t.tween_callback(func():
			base.texture = BoardArt.tex("beacon_red" if red else "beacon_blue")
			base.offset = -BoardArt.anchor("beacon_red")
			glow.texture = BoardArt.tex("glow_red" if red else "glow_blue"))
		t.tween_property(glow, "scale", Vector2(1.6, 1.2) * sc, 0.25).set_trans(Tween.TRANS_SINE)
		t.tween_property(glow, "scale", Vector2(1.2, 0.9) * sc, 0.25).set_trans(Tween.TRANS_SINE)
		t.tween_callback(func():
			base.texture = BoardArt.tex("beacon_blue" if red else "beacon_red")
			glow.texture = BoardArt.tex("glow_blue" if red else "glow_red"))
		t.tween_property(glow, "scale", Vector2(1.6, 1.2) * sc, 0.25).set_trans(Tween.TRANS_SINE)
		t.tween_property(glow, "scale", Vector2(1.2, 0.9) * sc, 0.25).set_trans(Tween.TRANS_SINE)
	else:
		base.texture = BoardArt.tex("beacon_red" if red else "beacon_blue")
	return n
