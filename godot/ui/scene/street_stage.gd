class_name StreetStage
extends Node2D
## Scena „Starówka – przed pubem Pod Kuflem” wokół planszy (tylko dekoracja, zero wpływu na zasady).
## Statyczne tło (niebo, pierzeja, chodnik, krawężnik, kostka) rysowane RAZ w _draw – przerysowanie tylko przy zmianie
## układu. Elementy animowane to osobne sprite'y z atlasu (BoardArt) z pętlami Tween (bez _process na klatkę).
## Warstwy: ten węzeł leży POD płytami planszy (show_behind_parent); wysokie dekoracje boczne (latarnie, ławka, śmietnik,
## wózek, ogródek) trafiają do board.units (sortowanie po y razem z postaciami); dymki gagów – do board.front.
## Rozmieszczenie liczone z geometrii planszy (BoardView.top_edge_at / bottom_edge_at) – dekoracje nie wchodzą na pola.

var board: BoardView
var gags: StreetGags
static var disabled := false   # pomiar wydajności: plansza bez sceny starówki

# geometria (układ planszy)
var base_y := 0.0          # linia chodnika = dół elewacji
var walk_h := 0.0          # wysokość pasa chodnika
var curb_y := 0.0
var fac_pos := Vector2.ZERO
var fac_k := 1.0
var k := 1.0               # skala dekoracji (zależna od wielkości heksa)

# węzły
var deco: Node2D           # dekoracje za planszą (dzieci tego węzła)
var props: Node2D          # dekoracje sortowane z postaciami (w board.units)
var neon: NeonSign
var kebab: NeonSign
var win := {}              # okno babci: babcia, skrzydła, parapet, rect
var barman: Sprite2D
var fans: Array[Sprite2D] = []
var cable: Line2D
var cable_pts := PackedVector2Array()
var shoes: Sprite2D
var pigeons: Array = []    # [{node: Sprite2D, home: Vector2, flip: bool, tw: Tween}]
var lamps: Array = []      # [{node, head_glow, ground_glow, head: Vector2}]
var bench := {}            # node, sleeper, paper, zzz
var bin := {}              # node, lid, peek, tail, jump, nose
var cart: Node2D
var cone: Node2D
var table := {}            # node, umbrella, mugs[], spill
var bottles: Array[Sprite2D] = []
var manhole := {}          # node, lid, puff
var _built := false

func _init() -> void:
	texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED   # kafle bruku i chodnika w _draw

func _ready() -> void:
	if _built:
		_start_ambient()

## (Prze)budowa sceny wg aktualnej geometrii planszy.
func build() -> void:
	if deco:
		deco.queue_free()
	if props:
		props.queue_free()
	pigeons.clear(); lamps.clear(); fans.clear(); bottles.clear()
	if board.cells.is_empty() or disabled:
		return
	var vr := board.view_rect
	k = clampf(board.s / 64.0, 0.9, 1.15)
	# pas między HUD a górą planszy: chodnik tylko gdy jest miejsce, reszta = elewacje
	var top_edge := board.top_edge_at(-board.s * 0.5, board.s * 0.5)
	var room := top_edge - board.hud_y
	walk_h = clampf(room - 150.0, 0.0, 44.0)
	base_y = top_edge - walk_h - 2.0
	curb_y = base_y + walk_h - 4.0
	fac_k = vr.size.x / 720.0 * 1.05          # zapas na wstrząs kamery
	var fs: Dictionary = BoardArt.man().files.get("facades", {})
	var fsz: Array = fs.get("size", [720, 512])
	fac_pos = Vector2(-fsz[0] * fac_k / 2.0, base_y - fsz[1] * fac_k)
	deco = Node2D.new(); deco.name = "Deco"
	deco.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	add_child(deco)
	props = Node2D.new(); props.name = "StreetProps"; props.y_sort_enabled = true
	props.texture_repeat = CanvasItem.TEXTURE_REPEAT_DISABLED
	board.units.add_child(props)
	_build_facade_parts()
	_build_side_props()
	# napisy (tekstura fontu) na koniec warstwy: sprite'y atlasu idą jednym ciągiem = mniej wywołań rysowania
	for n in [kebab, neon]:
		if n:
			deco.move_child(n, -1)
	if gags == null:
		gags = StreetGags.new()
		gags.name = "Gags"
		gags.stage = self
		add_child(gags)
	gags.rebuilt()
	_built = true
	queue_redraw()
	if is_inside_tree():
		_start_ambient()

## Punkt na obrazku elewacji -> układ planszy.
func fp(x: float, y: float) -> Vector2:
	return fac_pos + Vector2(x, y) * fac_k

# ——————————————————————————————————————— elewacja: neon, kebab, babcia, barman, kibice, kabel
func _build_facade_parts() -> void:
	var vr := board.view_rect
	# łuna ciepłego światła spod drzwi pubu i z witryn (addytywnie, na chodniku)
	var door = BoardArt.facade_anchor("pub_door")
	if door:
		var g := BoardArt.sprite("glow_warm", deco, fp(door[0], door[1]) + Vector2(0, 10))
		g.scale = Vector2(1.5, 0.5); g.modulate = Color(1, 0.75, 0.4, 0.55)
	var na = BoardArt.facade_anchor("neon")
	if na:
		neon = NeonSign.new()
		neon.text = "POD KUFLEM"; neon.neon = true; neon.fs = int(29 * fac_k)
		neon.box = Vector2(188, 38) * fac_k
		neon.position = fp(na[0], na[1])
		deco.add_child(neon)
	var ka = BoardArt.facade_anchor("kebab_sign")
	if ka:
		kebab = NeonSign.new()
		kebab.text = "KEBAB U ZBYCHA"; kebab.neon = false; kebab.bulbs = true; kebab.fs = int(20 * fac_k)
		kebab.box = Vector2(122, 30) * fac_k
		kebab.position = fp(ka[0], ka[1])
		deco.add_child(kebab)
	# okno babci: babcia (wysuwa się) -> skrzydła okna -> parapet z pelargoniami
	var gw = BoardArt.facade_anchor("grandma_window")
	if gw:
		var r := Rect2(fp(gw[0], gw[1]), Vector2(gw[2], gw[3]) * fac_k)
		win.rect = r
		var gm := BoardArt.sprite("grandma", deco, Vector2(r.get_center().x, r.end.y + 2))
		gm.scale = Vector2(fac_k, 0.0)
		gm.visible = false
		win.grandma = gm
		var cl := BoardArt.sprite("casement_l", deco, r.position)
		var cr := BoardArt.sprite("casement_r", deco, Vector2(r.end.x, r.position.y))
		var ck := Vector2(r.size.x / 2.0 / 30.0, r.size.y / 58.0)
		cl.scale = ck; cr.scale = ck
		win.cl = cl; win.cr = cr; win.ck = ck
		var sl := BoardArt.sprite("sill", deco, Vector2(r.get_center().x, r.end.y - 2))
		sl.scale = Vector2(fac_k, fac_k)
		win.sill = sl
	# barman w drzwiach pubu (schowany)
	if door:
		barman = BoardArt.sprite("barman", deco, fp(door[0], door[1] - 1))
		barman.scale = Vector2(fac_k, fac_k) * 0.95
		barman.visible = false
		barman.set_meta("home", barman.position)
	# kibice w witrynach pubu (pojawiają się, gdy ubywa graczy)
	var pw = BoardArt.facade_anchor("pub_windows")
	if pw:
		var i := 0
		for w in pw:
			for j in 2:
				var f := BoardArt.sprite("fan_a" if (i + j) % 2 == 0 else "fan_b", deco, fp(w[0] + w[2] * (0.27 + 0.46 * j), w[1] + w[3] + 1))
				f.scale = Vector2(fac_k, fac_k) * 0.95
				f.visible = false
				fans.append(f)
			i += 1
	# kabel nad ulicą z butami (gołębie siadają tu w czasie gagu)
	cable = Line2D.new()
	cable.width = 2.5
	cable.default_color = Color("1e1612")
	var y0 := base_y - 128.0 * fac_k
	cable_pts = PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		cable_pts.append(Vector2(lerpf(vr.position.x - 20, vr.end.x + 20, t), y0 + 6.0 * t + 10.0 * sin(PI * t)))
	cable.points = cable_pts
	deco.add_child(cable)
	shoes = BoardArt.sprite("shoes", deco, cable_at(vr.size.x * 0.36))
	shoes.scale = Vector2(k, k) * 0.9
	# gołębie: na chodniku / bruku nad planszą, z dala od pól
	var spots := [-0.30, -0.25, 0.20, 0.25] if walk_h < 16.0 else [-0.06, -0.01, 0.05, 0.31]
	for i in spots.size():
		var x: float = vr.size.x * spots[i]
		var y := minf(base_y + walk_h * 0.65 + 4.0, board.top_edge_at(x - 14, x + 14) - 4.0)
		var pg := BoardArt.sprite("pigeon_stand", deco, Vector2(x, y))
		pg.scale = Vector2(k, k) * 0.85
		var flip := i % 2 == 1
		if flip:
			pg.scale.x = -pg.scale.x
		pigeons.append({"node": pg, "home": Vector2(x, y), "flip": flip, "away": 0, "tw": null})

## Punkt na kablu (x w układzie planszy).
func cable_at(x: float) -> Vector2:
	for i in cable_pts.size() - 1:
		var a := cable_pts[i]; var b := cable_pts[i + 1]
		if x >= a.x and x <= b.x:
			return a.lerp(b, (x - a.x) / maxf(1.0, b.x - a.x))
	return cable_pts[0]

# ——————————————————————————————————————— dekoracje boczne (poza obrysem pól)
func _build_side_props() -> void:
	var vr := board.view_rect
	var L := vr.position.x
	var R := vr.end.x
	var s := board.s
	# latarnie w górnych rogach
	for side in [-1, 1]:
		var x: float = (L + 28.0) if side < 0 else (R - 28.0)
		var y := minf(curb_y + 6.0, board.top_edge_at(x - 18, x + 18) - 6.0)
		var n := Node2D.new(); n.position = Vector2(x, y); props.add_child(n)
		var gg := BoardArt.sprite("glow_warm", n, Vector2(0, 2))
		gg.scale = Vector2(1.1, 0.36) * k; gg.modulate = Color(1, 0.8, 0.45, 0.5)
		gg.show_behind_parent = true
		var lp := BoardArt.sprite("lamp", n)
		lp.scale = Vector2(k, k)
		var head := Vector2(0, -205.0 * k)
		var hg := BoardArt.sprite("glow_warm", n, head)
		hg.scale = Vector2(0.75, 0.75) * k; hg.modulate = Color(1, 0.82, 0.5, 0.6)
		var moth := BoardArt.sprite("moth", n, head)
		lamps.append({"node": n, "lamp": lp, "head_glow": hg, "ground_glow": gg, "head": head, "moth": moth})
	# ławka ze śpiącym gościem: przy ścianie, między latarnią a górnym polem
	var bx := -s * 2.75
	var bw := 150.0 * k * 0.85
	var by := minf(base_y + walk_h * 0.8 + 2.0, board.top_edge_at(bx - bw / 2, bx + bw / 2) - 4.0)
	var bn := Node2D.new(); bn.position = Vector2(bx, by); props.add_child(bn)
	var bs := BoardArt.sprite("bench", bn); bs.scale = Vector2(k, k) * 0.85
	var sl := BoardArt.sprite("sleeper", bn, Vector2(4, -27.0 * k * 0.85)); sl.scale = Vector2(k, k) * 0.85
	var paper := BoardArt.sprite("newspaper", bn, Vector2(-44.0 * k, -40.0 * k)); paper.scale = Vector2(k, k) * 0.75
	paper.rotation = -0.2
	var sit := BoardArt.sprite("sleeper_sit", bn, Vector2(0, -22.0 * k)); sit.scale = Vector2(k, k) * 0.85; sit.visible = false
	var zzz := _Zzz.new(); zzz.position = Vector2(-40.0 * k, -54.0 * k); bn.add_child(zzz)
	bench = {"node": bn, "sleeper": sl, "paper": paper, "paper_home": paper.position, "sit": sit, "zzz": zzz}
	# ogródek piwny przy pubie (prawy górny róg)
	var tx := s * 3.6
	var ty := minf(base_y + walk_h + 24.0, board.top_edge_at(tx - 50.0 * k, tx + 50.0 * k) - 4.0)
	var tn := Node2D.new(); tn.position = Vector2(tx, ty); props.add_child(tn)
	var tb := BoardArt.sprite("garden_table", tn); tb.scale = Vector2(k, k) * 0.85
	var um := BoardArt.sprite("umbrella", tn, Vector2(0, -44.0 * k * 0.85)); um.scale = Vector2(k, k) * 0.85
	var m1 := BoardArt.sprite("mug", tn, Vector2(-12.0 * k, -48.0 * k)); m1.scale = Vector2(k, k) * 0.8
	var m2 := BoardArt.sprite("mug", tn, Vector2(13.0 * k, -50.0 * k)); m2.scale = Vector2(k, k) * 0.8
	var sp := BoardArt.sprite("foam_spill", tn, Vector2(6.0 * k, -50.0 * k)); sp.scale = Vector2(0, k * 0.8); sp.visible = false
	table = {"node": tn, "umbrella": um, "mugs": [m1, m2], "spill": sp}
	# śmietnik z kotem (prawy dolny róg)
	var nx := R - 44.0 * k
	var ny := board.bottom_edge_at(nx - 34.0 * k, nx + 34.0 * k) + 70.0 * k
	var bnode := Node2D.new(); bnode.position = Vector2(nx, ny); props.add_child(bnode)
	var tail := BoardArt.sprite("cat_tail", bnode, Vector2(-26.0 * k, -40.0 * k)); tail.scale = Vector2(k, k) * 0.9; tail.rotation = -0.5
	var body := BoardArt.sprite("bin", bnode); body.scale = Vector2(k, k)
	var peek := BoardArt.sprite("cat_peek", bnode, Vector2(-2.0 * k, -60.0 * k)); peek.scale = Vector2(k, k) * 0.85
	var jump := BoardArt.sprite("cat_jump", bnode, Vector2(0, -56.0 * k)); jump.scale = Vector2(k, k) * 0.9; jump.visible = false
	var nose := BoardArt.sprite("cat_nose", bnode, Vector2(0, -58.0 * k)); nose.scale = Vector2(k, k) * 0.9; nose.visible = false
	var lid := BoardArt.sprite("bin_lid", bnode, Vector2(4.0 * k, -64.0 * k)); lid.scale = Vector2(k, k); lid.rotation = -0.22
	bin = {"node": bnode, "lid": lid, "lid_home": lid.position, "peek": peek, "tail": tail, "jump": jump, "nose": nose}
	# wózek z marketu (lewy dolny róg) i pachołek
	var cx := L + 46.0 * k
	var cy := board.bottom_edge_at(cx - 40.0 * k, cx + 40.0 * k) + 62.0 * k
	cart = Node2D.new(); cart.position = Vector2(cx, cy); props.add_child(cart)
	var cs := BoardArt.sprite("cart", cart); cs.scale = Vector2(k, k) * 0.9
	cart.set_meta("home", cart.position)
	var ox := L + 112.0 * k
	var oy := board.bottom_edge_at(ox - 16.0 * k, ox + 16.0 * k) + 44.0 * k
	cone = Node2D.new(); cone.position = Vector2(ox, oy); props.add_child(cone)
	var co := BoardArt.sprite("cone", cone); co.scale = Vector2(k, k)
	cone.set_meta("home", cone.position)
	# butelki przy krawężniku pod planszą (płasko) i studzienka
	for i in 3:
		var x := -s * 2.5 + i * 15.0 * k
		var y := board.bottom_edge_at(x - 14, x + 14) + 10.0 + i * 3.0
		var b := BoardArt.sprite("bottle_g" if i != 1 else "bottle_b", deco, Vector2(x, y))
		b.scale = Vector2(k, k)
		b.rotation = [0.3, -0.2, 0.9][i]
		b.set_meta("home", b.position)
		b.set_meta("rot", b.rotation)
		bottles.append(b)
	var mx := s * 2.4
	var my := board.bottom_edge_at(mx - 34.0 * k, mx + 34.0 * k) + 20.0 * k
	var mn := Node2D.new(); mn.position = Vector2(mx, my); deco.add_child(mn)
	var hole := _Hole.new(); hole.r = Vector2(30, 12) * k; mn.add_child(hole)
	var ml := BoardArt.sprite("manhole", mn); ml.scale = Vector2(k, k)
	var puff := BoardArt.sprite("puff", mn, Vector2(0, -4)); puff.scale = Vector2(k, k) * 0.5; puff.modulate.a = 0.0
	manhole = {"node": mn, "lid": ml, "puff": puff}

# ——————————————————————————————————————— pętle spoczynku (żywy bezruch)
func _start_ambient() -> void:
	# dźwięk tła starówki (gwar pubu, miasto) + chrapanie śpiącego (ciche pętle)
	Sfx.ambient("amb_starowka")
	snore(true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# latarnie: łuna oddycha, ćma krąży po elipsie wokół klosza
	for i in lamps.size():
		var L: Dictionary = lamps[i]
		var hg: Sprite2D = L.head_glow
		var t := hg.create_tween().set_loops()
		t.tween_property(hg, "modulate:a", 0.48, 1.3 + 0.2 * i).set_trans(Tween.TRANS_SINE)
		t.tween_property(hg, "modulate:a", 0.66, 1.3 + 0.2 * i).set_trans(Tween.TRANS_SINE)
		var moth: Sprite2D = L.moth
		var head: Vector2 = L.head
		var mt := moth.create_tween().set_loops()
		mt.tween_method(func(a: float): moth.position = head + Vector2(cos(a) * 20.0, sin(a * 2.0) * 9.0 + sin(a) * 6.0), 0.0, TAU, 2.6 + i * 0.7)
	# parasol faluje (wiatr), kufle stoją
	if table.has("umbrella"):
		var um: Sprite2D = table.umbrella
		var t2 := um.create_tween().set_loops()
		t2.tween_property(um, "rotation", 0.03, 1.6).set_trans(Tween.TRANS_SINE)
		t2.tween_property(um, "rotation", -0.025, 1.8).set_trans(Tween.TRANS_SINE)
	# buty na kablu kołyszą się (bezwładność sznurówek)
	if shoes:
		var t3 := shoes.create_tween().set_loops()
		t3.tween_property(shoes, "rotation", 0.14, 1.4).set_trans(Tween.TRANS_SINE)
		t3.tween_property(shoes, "rotation", -0.12, 1.5).set_trans(Tween.TRANS_SINE)
	# śpiący: gazeta unosi się z oddechem (wolno, ciężko)
	if bench.has("paper"):
		var pp: Sprite2D = bench.paper
		var sc := pp.scale
		var t4 := pp.create_tween().set_loops()
		t4.tween_property(pp, "scale", sc * Vector2(1.04, 0.9), 1.3).set_trans(Tween.TRANS_SINE)
		t4.tween_property(pp, "scale", sc, 1.5).set_trans(Tween.TRANS_SINE)
	# kot: ogon macha (łuk), oczy mrugają
	if bin.has("tail"):
		var tl: Sprite2D = bin.tail
		var t5 := tl.create_tween().set_loops()
		t5.tween_property(tl, "rotation", -0.15, 0.7).set_trans(Tween.TRANS_SINE)
		t5.tween_property(tl, "rotation", -0.65, 0.9).set_trans(Tween.TRANS_SINE)
		var pk: Sprite2D = bin.peek
		var ps := pk.scale
		var t6 := pk.create_tween().set_loops()
		t6.tween_interval(3.1)
		t6.tween_property(pk, "scale", ps * Vector2(1, 0.75), 0.06)
		t6.tween_property(pk, "scale", ps, 0.08)
	# wózek kołysze się na wietrze
	if cart:
		var t7 := cart.create_tween().set_loops()
		t7.tween_property(cart, "rotation", 0.02, 2.0).set_trans(Tween.TRANS_SINE)
		t7.tween_property(cart, "rotation", -0.01, 2.2).set_trans(Tween.TRANS_SINE)
	# studzienka: para co kilka sekund
	if manhole.has("puff"):
		var pf: Sprite2D = manhole.puff
		var t8 := pf.create_tween().set_loops()
		t8.tween_interval(2.5)
		t8.tween_callback(func(): pf.position = Vector2(0, -4); pf.scale = Vector2(k, k) * 0.35; pf.modulate.a = 0.0)
		t8.tween_property(pf, "modulate:a", 0.45, 0.4)
		t8.parallel().tween_property(pf, "position", Vector2(6, -34.0 * k), 1.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		t8.parallel().tween_property(pf, "scale", Vector2(k, k) * 0.7, 1.6)
		t8.tween_property(pf, "modulate:a", 0.0, 0.5)
	# okno babci: firanka drga, czasem sylwetka babci za szybą
	if win.has("cl"):
		var gm: Sprite2D = win.grandma
		var tw := gm.create_tween().set_loops()
		tw.tween_interval(9.0)
		tw.tween_callback(func():
			if gags and gags.grandma_busy:
				return
			gm.visible = true; gm.modulate = Color(0.25, 0.2, 0.3, 0.5); gm.scale = Vector2(fac_k, 0.0))
		tw.tween_property(gm, "scale:y", fac_k * 0.55, 0.5).set_trans(Tween.TRANS_SINE)
		tw.tween_interval(1.2)
		tw.tween_property(gm, "scale:y", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
		tw.tween_callback(func():
			if gags and not gags.grandma_busy:
				gm.visible = false; gm.modulate = Color.WHITE)
	# gołębie dziobią i drepczą (każdy w swoim, nieregularnym rytmie)
	for i in pigeons.size():
		peck_loop(i, rng.randf_range(0.0, 1.0))

func peck_loop(i: int, phase := 0.0) -> void:
	var P: Dictionary = pigeons[i]
	var pg: Sprite2D = P.node
	if P.tw and P.tw.is_valid():
		P.tw.kill()
	var t := pg.create_tween().set_loops()
	P.tw = t
	var home: Vector2 = P.home
	t.tween_interval(0.6 + phase * 1.4 + i * 0.37)
	for j in 2:
		t.tween_callback(func(): pg.texture = BoardArt.tex("pigeon_peck"))
		t.tween_interval(0.14)
		t.tween_callback(func(): pg.texture = BoardArt.tex("pigeon_stand"))
		t.tween_interval(0.22)
	# drepnięcie: krótki podskok po łuku
	var dx := (6.0 if i % 2 == 0 else -6.0) * k
	t.tween_method(func(a: float): pg.position = home + Vector2(dx * a, -sin(PI * fmod(a * 2.0, 1.0)) * 2.5), 0.0, 1.0, 0.35)
	t.tween_interval(1.1 + i * 0.3)
	t.tween_method(func(a: float): pg.position = home + Vector2(dx * (1.0 - a), -sin(PI * fmod(a * 2.0, 1.0)) * 2.5), 0.0, 1.0, 0.35)

func snore(on: bool) -> void:
	if on and not bench.is_empty() and StreetGags.enabled:
		Sfx.loop_start("chrapanie", "sfx_chrapanie", 0.22)
	else:
		Sfx.loop_stop("chrapanie")

func _exit_tree() -> void:
	if _built:
		Sfx.ambient("")
		Sfx.loop_stop("chrapanie")
		Sfx.loop_stop("kogut")

func on_zone(old: int, z: int) -> void:
	if gags:
		gags.on_zone(old, z)

# ——————————————————————————————————————— statyczne tło (raz)
func _draw() -> void:
	if not _built:
		return
	var vr := board.view_rect.grow(40)
	# niebo wieczorne (gradient 2 kolorów) + księżyc i gwiazdy
	var sky_bot := base_y - 200.0
	var cols := PackedColorArray([Color("2e2f5e"), Color("2e2f5e"), Color("6a5a80"), Color("6a5a80")])
	draw_polygon(PackedVector2Array([vr.position, Vector2(vr.end.x, vr.position.y), Vector2(vr.end.x, sky_bot), Vector2(vr.position.x, sky_bot)]), cols)
	draw_rect(Rect2(vr.position.x, sky_bot, vr.size.x, base_y - sky_bot), Color("6a5a80"))
	# gwiazdy jednym poleceniem (krótkie kreski), księżyc z atlasu – mało wywołań rysowania
	var rng := RandomNumberGenerator.new(); rng.seed = 9
	var stars := PackedVector2Array()
	for i in 26:
		var p := Vector2(rng.randf_range(vr.position.x, vr.end.x), rng.randf_range(vr.position.y, sky_bot - 120))
		stars.append(p); stars.append(p + Vector2(2, 0))
	draw_multiline(stars, Color(1, 0.95, 0.85, 0.75), 2.0)
	var moon := BoardArt.tex("moon")
	if moon:
		draw_texture(moon, Vector2(vr.position.x + vr.size.x * 0.78, fac_pos.y - 40) - moon.get_size() / 2.0)
	# kostka brukowa (kafel), chodnik, krawężnik
	var street := BoardArt.file_tex("street_cobble")
	draw_texture_rect(street, Rect2(vr.position.x, curb_y, vr.size.x, vr.end.y - curb_y), true, Color(0.92, 0.9, 0.95))
	if walk_h > 1.0:
		draw_texture_rect(BoardArt.file_tex("sidewalk"), Rect2(vr.position.x, base_y, vr.size.x, walk_h), true)
	var cb := Rect2(vr.position.x, curb_y - 2, vr.size.x, 9)
	draw_rect(cb, Color("c9c0ae"))
	draw_rect(Rect2(cb.position.x, cb.position.y + 6, cb.size.x, 3), Color("8a8272"))
	draw_multiline(PackedVector2Array([cb.position, Vector2(cb.end.x, cb.position.y), Vector2(cb.position.x, cb.end.y), cb.end]), Color(HoboTheme.PANEL_EDGE, 0.8), 2.0)
	var joints := PackedVector2Array()
	var x := cb.position.x
	while x < cb.end.x:
		joints.append(Vector2(x, cb.position.y)); joints.append(Vector2(x, cb.end.y))
		x += 58.0
	draw_multiline(joints, Color(HoboTheme.PANEL_EDGE, 0.5), 1.5)
	# rynsztok: ciemniejszy pas kostki pod krawężnikiem
	draw_rect(Rect2(vr.position.x, cb.end.y, vr.size.x, 8), Color(0.05, 0.04, 0.06, 0.25))
	# pierzeja
	var fac := BoardArt.file_tex("facades")
	draw_texture_rect(fac, Rect2(fac_pos, fac.get_size() * fac_k), false)
	# winieta dołu (sprite'ów nie trzeba – prosty gradient kolorów wierzchołków)
	var vb := vr.end.y
	draw_polygon(PackedVector2Array([Vector2(vr.position.x, vb - 260), Vector2(vr.end.x, vb - 260), Vector2(vr.end.x, vb), Vector2(vr.position.x, vb)]),
		PackedColorArray([Color(0.05, 0.03, 0.06, 0.0), Color(0.05, 0.03, 0.06, 0.0), Color(0.05, 0.03, 0.06, 0.45), Color(0.05, 0.03, 0.06, 0.45)]))

## Ciemny otwór pod pokrywą studzienki.
class _Hole extends Node2D:
	var r := Vector2(30, 12)
	func _draw() -> void:
		draw_set_transform(Vector2.ZERO, 0, Vector2(1, r.y / r.x))
		draw_circle(Vector2.ZERO, r.x, Color("141012"))
		draw_set_transform(Vector2.ZERO)

## „Zzz” śpiącego: 3 litery (rysowane raz) unoszą się po łuku i znikają – animacja samymi transformacjami (Tween),
## sprite z atlasu (łączy się w jedno wywołanie rysowania z resztą dekoracji, bez przerysowywania tekstu).
class _Zzz extends Node2D:
	var on := true:
		set(v):
			on = v
			visible = v
	func _ready() -> void:
		for i in 3:
			var z := BoardArt.sprite("zzz", self)
			z.modulate.a = 0.0
			var t := z.create_tween().set_loops()
			t.tween_interval(i * 0.75)
			t.tween_callback(func(): z.position = Vector2.ZERO; z.scale = Vector2(0.6, 0.6); z.modulate.a = 0.0)
			t.tween_property(z, "modulate:a", 1.0, 0.4)
			t.parallel().tween_method(func(a: float): z.position = Vector2(-sin(a * PI * 1.5) * 10.0 - a * 8.0, -a * 46.0), 0.0, 1.0, 2.2)
			t.parallel().tween_property(z, "scale", Vector2(1.1, 1.1), 2.2)
			t.parallel().tween_property(z, "modulate:a", 0.0, 0.6).set_delay(1.6)
			t.tween_interval(0.05)

