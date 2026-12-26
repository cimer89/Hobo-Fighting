class_name WeaponFx
## Efekty broni i trafień dobrane do postaci / przyczyny obrażeń (wywoływane z odtwarzacza zdarzeń, game_flow `# ANIM`).
## Jeden główny efekt na zdarzenie (inscenizacja), reszta drobna. Czasy: biblia stylu §6.

## Onomatopeje po polsku wg przyczyny obrażeń (pole `w` zdarzenia dmg).
const WORDS := {
	"atak Wiatrak": ["ŁUP!", "ŚWIST!", "PAC!"], "atak Długi": ["DŹGU!", "CIACH!"], "atak Żyleta": ["BACH!", "PAF!"],
	"strzał snajperski": ["BACH!", "BANG!"], "atak Ciotka": ["ZZZAP!", "PUF!"], "kij pasterski": ["ŁUP!", "BĘC!"],
	"atak Sierżant Przemo": ["PIF-PAF!", "BACH!"], "dron": ["BUM!", "KRACH!"], "szarża Byka": ["ŁUBUDU!", "KRACH!"],
	"lądowanie Byka": ["BUM!", "ŁUP!"], "ścisk": ["CHRUP!"], "zderzenie z owcą": ["BEEE!", "BĘC!"], "szarża owcy": ["BEEE!", "BĘC!"],
	"trucizna": ["PSSST", "BLURP!"], "strefa": ["AUĆ!", "BZZT!"], "ściana strefy": ["AUĆ!", "BĘC!"]}
## Kolory smug broni (jak COLS w particles.js)
const COLS := {"Wiatrak": Color("7fd8ff"), "Długi": Color("ffb347"), "Żyleta": Color("ff5a7a"), "Ciotka": Color("d68cff"),
	"Sierżant Przemo": Color("9bd35a"), "Pasterz": Color("f2e6c9"), "Truchel": Color("8fe03a"), "Byku": Color("ff9a3c")}

static func word(w: String) -> String:
	var list: Array = WORDS.get(w, [])
	if list.is_empty():
		list = ["BĘC!"] if w.begins_with("kolizja") else ["ŁUP!", "BACH!", "KRACH!"]
	return list[randi() % list.size()]

static func word_col(w: String) -> Color:
	if w == "trucizna":
		return Color("c6f56a")
	if w.begins_with("strefa") or w == "ściana strefy":
		return Color("ff8a6a")
	if w == "atak Ciotka":
		return Color("e6c2ff")
	return FxLayer.BANG

## Wysokość „broni/rąk” nad stopami (punkt wylotu smugi).
static func hand(u: UnitView) -> Vector2:
	return u.position + Vector2(0, -u.height_px() * 0.48)

## Efekt broni w chwili ciosu. Zwraca czas lotu do celu (s) – pocisk ma dolecieć, zanim pojawi się trafienie.
static func strike(f: FxLayer, u: UnitView, e: Dictionary, aim: Vector2, board: BoardView) -> float:
	if f == null or u == null:
		return 0.0
	var ch := u.ch
	var col: Color = COLS.get(ch, Color("ffe066"))
	var from := hand(u)
	var to := aim + Vector2(0, -34.0 * f.unit())
	var ang := (to - from).angle()
	var s := board.s if board else 60.0
	match ch:
		"Wiatrak":
			# wachlarz: szerokie cięcie po łuku przez pola kształtu + podmuch
			var c := u.position + Vector2(0, -u.height_px() * 0.35)
			var a := atan2((aim.y - u.position.y) / BoardView.SQ, aim.x - u.position.x)
			var side := 1.0 if u.fx > 0 else -1.0
			f.smear(c, a - side * 1.25, a + side * 1.25, s * 0.5, s * 1.9, col, 0.34)
			f.play("fan", c, {"dir": ang})
			return 0.05
		"Długi":
			var far := aim if e.get("end") == null else board.pos_of(e.end)
			f.thrust(from, far + Vector2(0, -30.0 * f.unit()), col, 0.32)
			f.play("muzzle", far + Vector2(0, -30.0 * f.unit()), {"dir": ang, "scale": 0.6, "cols": [Color.WHITE, col]})
			return 0.06
		"Żyleta", "Sierżant Przemo":
			var snipe := bool(e.get("snipe", false))
			var muzzle := from + (to - from).normalized() * s * 0.45
			f.flash(muzzle, ang, Color("fff3b0"), 1.3 if snipe else 1.0, 0.1)
			f.play("muzzle", muzzle, {"dir": ang})
			f.tracer(muzzle, to, col if not snipe else Color("ffe066"), 0.36 if snipe else 0.28, 6.0 if snipe else 4.5)
			if ch == "Sierżant Przemo":
				# druga, krótsza seria „PIF-PAF”
				f.tracer(muzzle + Vector2(0, 4), to + Vector2(6, 2), Color("ffe066"), 0.32, 3.5)
			return 0.1
		"Ciotka":
			var hgt := s * 0.5
			f.play("magic", from, {"scale": 0.6})
			f.projectile(from, to, hgt, 0.3, FxLayer.PROJ_ORB, col)
			f.trail("trail_magic", from + Vector2(0, -hgt * 0.5), to, 0.28)
			return 0.3
		"Pasterz":
			col = Color("fff0c8")
			var c := u.position + Vector2(0, -u.height_px() * 0.55)
			var a := atan2((aim.y - u.position.y) / BoardView.SQ, aim.x - u.position.x)
			var side := 1.0 if u.fx > 0 else -1.0
			f.smear(c, a - side * 1.6, a + side * 0.2, s * 0.6, s * 1.25, col, 0.3)
			return 0.05
		_:
			f.thrust(from, to, col, 0.26)
			return 0.05

## Trafienie w chwili ciosu (iskry, błysk) – mocniejsze dla +1 DMG.
static func impact(f: FxLayer, aim: Vector2, ch: String, bd: bool) -> void:
	if f == null:
		return
	var p := aim + Vector2(0, -34.0 * f.unit())
	var col: Color = COLS.get(ch, Color.WHITE)
	f.play("hit", p, {"scale": 1.3 if bd else 1.0})
	f.flash(p, randf() * TAU, Color(1, 1, 1), 1.2, 0.1)
	if ch == "Ciotka":
		f.play("magic", p)
	f.ring(aim, col, 0.6, 0.35)

## Reakcja na obrażenia (dla jednej postaci): efekt wg przyczyny, onomatopeja, liczba. Zwraca siłę (do wstrząsu).
static func damage(f: FxLayer, u: UnitView, n: int, w: String) -> float:
	if f == null or u == null:
		return 1.0
	var p := u.mid_pos()
	match w:
		"trucizna":
			f.play("toxic", u.position + Vector2(0, -10))
		"strefa", "ściana strefy":
			f.play("gas", u.position + Vector2(0, -10))
		"ścisk":
			f.play("dust", u.position + Vector2(0, 6), {"scale": 1.3})
		"dron":
			pass
		_:
			if w.begins_with("kolizja"):
				f.play("dust", u.position + Vector2(0, 6), {"scale": 1.3})
	f.play("hit", p, {"scale": minf(1.6, 0.8 + 0.25 * n)})
	# onomatopeja nad głową, po stronie odwrotnej do sprawcy (nie zasłania sylwetki trafionego); liczba po drugiej stronie
	var side := 1.0 if randf() < 0.5 else -1.0
	if f.src != Vector2.INF and absf(u.position.x - f.src.x) > 2.0:
		side = signf(u.position.x - f.src.x)
	f.ono(u.head_pos() + Vector2(side * u.base_w * 0.55, -6), word(w), word_col(w), clampf(0.8 + 0.1 * n, 0.8, 1.25), 0.7)
	f.number(u.head_pos() + Vector2(-side * u.base_w * 0.4, -14), "−%d" % n, HoboTheme.HIT, 1.0)
	return float(n)
