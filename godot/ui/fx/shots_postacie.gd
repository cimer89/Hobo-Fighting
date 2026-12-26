extends SceneTree
## Zrzuty klatek kluczowych animacji postaci i efektów (scena ustawiona, bez przebiegu gry) → arkusze PNG.
## xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --fixed-fps 60 --path godot --script res://ui/fx/shots_postacie.gd
## (--fixed-fps 60: każda klatka = 1/60 s czasu gry, więc chwile zrzutów są dokładne mimo wolnego renderu programowego)
## Wynik: res://docs/screens/postacie_*.png (każdy arkusz: wiersz = scena, kolumny = kolejne chwile).

const OUT := "res://docs/screens/"
const CROP := 420
const CELL := 280

var world: Node2D
var board: BoardView
var fxl: FxLayer
var label: Label
var rows := {}         # arkusz -> [[Image...], ...]

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var bg := ColorRect.new(); bg.color = HoboTheme.BG; bg.size = Vector2(720, 1440)
	root.add_child(bg)
	world = Node2D.new(); world.position = Vector2(360, 760)
	root.add_child(world)
	board = BoardView.new(); world.add_child(board)
	board.setup(3, 704.0, 760.0)
	fxl = FxLayer.new(); fxl.board = board; board.add_child(fxl)
	label = Label.new()
	label.add_theme_font_override("font", FxLayer.comic_font())
	label.add_theme_font_size_override("font_size", 30)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", 8)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	root.add_child(label)
	await _frames(3)
	# ataki – każda postać: zapowiedź, cios (smuga/strzał), trafienie (onomatopeja, liczba, odrzut)
	for ch in ["Wiatrak", "Długi", "Żyleta", "Sierżant Przemo", "Ciotka", "Pasterz"]:
		await _attack_scene(ch, "postacie_ataki_1" if ch in ["Wiatrak", "Długi", "Żyleta"] else "postacie_ataki_2")
	await _truchel_scene()
	await _charge_scene()
	await _jump_scene()
	await _ko_scene()
	await _tele_dodge_shield()
	for sheet in rows:
		_save_sheet(sheet, rows[sheet])
	quit(0)

func _frames(n: int) -> void:
	for i in n:
		await process_frame

func _unit(ch: String, h: Array, tag := "") -> UnitView:
	var u := UnitView.new()
	u.setup("s_" + ch + str(h), ch, Eng.color(ch), Eng.color(ch), board.s * 0.95, tag)
	u.hex = h
	u.position = board.pos_of(h)
	board.units.add_child(u)
	return u

func _clear_units() -> void:
	for c in board.units.get_children():
		if c is UnitView:
			c.queue_free()
	fxl.clear_all()

## Zrzut wycinka wokół punktu planszy `c` (układ planszy) do wiersza `row` arkusza.
func _grab(sheet: String, row: int, c: Vector2, txt: String) -> void:
	var sp := world.position + c
	var r := Rect2i(int(sp.x - CROP / 2.0), int(sp.y - CROP * 0.62), CROP, CROP)
	r.position.x = clampi(r.position.x, 0, 720 - CROP)
	r.position.y = clampi(r.position.y, 0, 1440 - CROP)
	label.text = txt
	label.position = Vector2(r.position) + Vector2(10, 4)
	await process_frame
	await process_frame
	var img := root.get_viewport().get_texture().get_image()
	var crop := img.get_region(r)
	crop.resize(CELL, CELL, Image.INTERPOLATE_BILINEAR)
	if not rows.has(sheet):
		rows[sheet] = []
	while rows[sheet].size() <= row:
		rows[sheet].append([])
	rows[sheet][row].append(crop)

func _wait(t: float) -> void:
	await create_timer(t).timeout

func _row(sheet: String) -> int:
	return rows[sheet].size() if rows.has(sheet) else 0

func _attack_scene(ch: String, sheet: String) -> void:
	_clear_units()
	var a := _unit(ch, [-1, 0])
	var tgt_h := [1, 0] if ch != "Żyleta" and ch != "Sierżant Przemo" and ch != "Ciotka" else [2, -1]
	if ch == "Wiatrak" or ch == "Pasterz":
		tgt_h = [0, 0]
	var v := _unit("Byku", tgt_h)
	v.face_hex(tgt_h, [-1, 0])
	await _wait(0.3)
	var row := _row(sheet)
	var mid := (a.position + v.position) / 2.0
	var aim := v.position
	fxl.src = a.position
	a.attack(aim)
	var an := float(UnitView.TEMPO[ch][0])
	await _wait(an * 0.8)
	await _grab(sheet, row, mid, ch + ": zapowiedź")
	await _wait(an * 0.2 + float(UnitView.TEMPO[ch][1]) + 0.05)
	var e := {"ch": ch, "end": tgt_h, "snipe": ch == "Żyleta"}
	var fly := WeaponFx.strike(fxl, a, e, aim, board)
	fxl.flash_cell(tgt_h, Eng.color(ch), 0.6)
	await _wait(0.07)
	await _grab(sheet, row, mid, "cios / broń")
	await _wait(maxf(0.0, fly - 0.07))
	WeaponFx.impact(fxl, aim, ch, false)
	await _wait(0.09)
	v.hit(fxl.src, 1.4)
	WeaponFx.damage(fxl, v, 2, "strzał snajperski" if ch == "Żyleta" else ("kij pasterski" if ch == "Pasterz" else "atak " + ch))
	fxl.hitstop(0.07)
	await _wait(0.1)
	await _grab(sheet, row, mid, "trafienie")
	await _wait(0.35)
	await _grab(sheet, row, mid, "follow-through")
	await _wait(1.2)

func _truchel_scene() -> void:
	var sheet := "postacie_ataki_2"
	_clear_units()
	var a := _unit("Truchel", [-1, 0])
	var v := _unit("Wiatrak", [1, 0])
	await _wait(0.3)
	var row := _row(sheet)
	var mid := (a.position + v.position) / 2.0
	var dest := v.position
	a.cast(dest)
	await _wait(0.07)
	await _grab(sheet, row, mid, "Truchel: zamach")
	await _wait(0.1)
	fxl.projectile(WeaponFx.hand(a), dest, board.s * 1.2, 0.42, FxLayer.PROJ_BOTTLE)
	await _wait(0.2)
	await _grab(sheet, row, mid, "butelka po łuku")
	await _wait(0.22)
	fxl.play("splash", dest)
	fxl.play("toxic", dest, {"scale": 1.2})
	fxl.ono(dest + Vector2(0, -board.s * 0.9), "CHLUP!", Color("c6f56a"), 0.9, 0.6)
	await _wait(0.12)
	await _grab(sheet, row, mid, "rozprysk")
	v.hit(Vector2.INF, 1.0)
	WeaponFx.damage(fxl, v, 1, "trucizna")
	await _wait(0.15)
	await _grab(sheet, row, mid, "trucizna PSSST")
	await _wait(1.0)

func _charge_scene() -> void:
	var sheet := "postacie_ruch"
	_clear_units()
	var a := _unit("Byku", [-2, 1])
	var v := _unit("Długi", [1, -2])
	var dest := board.pos_of([1, -2])
	v.face_hex([1, -2], [-2, 1])
	await _wait(0.3)
	var row := _row(sheet)
	var mid := (a.position + dest) / 2.0
	fxl.src = a.position
	a.charge_to(board.pos_of([0, -1]), 0.8)
	await _wait(0.12)
	await _grab(sheet, row, mid, "Byku: zapowiedź szarży")
	await _wait(0.4)
	await _grab(sheet, row, mid, "szarża: kurz, linie pędu")
	await _wait(0.42)
	fxl.play("impact", dest + Vector2(0, -40))
	fxl.ono(dest + Vector2(0, -a.height_px() * 0.8), "ŁUBUDU!", FxLayer.BANG, 1.25, 0.8)
	v.hit(a.position, 2.0)
	WeaponFx.damage(fxl, v, 1, "szarża Byka")
	await _wait(0.1)
	await _grab(sheet, row, mid, "zderzenie")
	await v.slide_to(board.pos_of([2, -3]), 0.42, 0.8)
	await _grab(sheet, row, mid, "odrzut")
	await _wait(1.0)

func _jump_scene() -> void:
	var sheet := "postacie_ruch"
	_clear_units()
	var a := _unit("Byku", [-1, 1])
	await _wait(0.3)
	var row := _row(sheet)
	var dest := board.pos_of([1, 0])
	var mid := (a.position + dest) / 2.0
	a.jump_to(dest, true)
	await _wait(0.12)
	await _grab(sheet, row, mid, "skok: przysiad")
	await _wait(0.3)
	await _grab(sheet, row, mid, "łuk + cień na ziemi")
	await _wait(0.5)
	await _grab(sheet, row, mid, "lądowanie: kurz")
	await _wait(0.4)
	await _grab(sheet, row, mid, "spoczynek")
	await _wait(0.6)

func _ko_scene() -> void:
	var sheet := "postacie_reakcje"
	_clear_units()
	var a := _unit("Sierżant Przemo", [-1, 0])
	var v := _unit("Pasterz", [1, 0])
	await _wait(0.3)
	var row := _row(sheet)
	var mid := v.position
	fxl.src = a.position
	fxl.play("ko", v.mid_pos(), {"scale": 0.75})
	fxl.ono(v.mid_pos() + Vector2(0, -v.height_px() * 0.3), "K.O.!", HoboTheme.HIT, 1.3, 0.9)
	v.ko(a.position)
	await _wait(0.12)
	await _grab(sheet, row, mid, "KO: błysk")
	await _wait(0.35)
	await _grab(sheet, row, mid, "wywrotka")
	await _wait(0.4)
	await _grab(sheet, row, mid, "gwiazdki i ptaszki")
	await _wait(0.6)
	await _grab(sheet, row, mid, "zniknął")
	await _wait(0.3)

func _tele_dodge_shield() -> void:
	var sheet := "postacie_reakcje"
	_clear_units()
	var t := _unit("Truchel", [-1, 0])
	await _wait(0.3)
	var row := _row(sheet)
	var dest := board.pos_of([1, 0])
	var mid := (t.position + dest) / 2.0
	t.teleport_to(dest)
	await _wait(0.12)
	await _grab(sheet, row, mid, "teleport: znika")
	await _wait(0.12)
	await _grab(sheet, row, mid, "pojawia się")
	await _wait(0.3)
	await _wait(0.6)
	_clear_units()
	var d := _unit("Żyleta", [-1, 0])
	var s := _unit("Ciotka", [1, -1])
	await _wait(0.3)
	d.dodge_to(board.pos_of([-1, 1]))
	await _wait(0.12)
	await _grab(sheet, row, d.position, "unik z duchem")
	await _wait(0.3)
	s.shield_fx()
	fxl.ono(s.mid_pos() + Vector2(0, -s.height_px() * 0.4), "DZYŃ!", HoboTheme.INFO, 1.0, 0.7)
	await _wait(0.12)
	await _grab(sheet, row, s.position, "tarcza: bańka")
	await _wait(1.0)

func _save_sheet(name: String, rws: Array) -> void:
	var cols := 0
	for r in rws:
		cols = maxi(cols, r.size())
	var img := Image.create(cols * CELL + (cols + 1) * 6, rws.size() * CELL + (rws.size() + 1) * 6, false, Image.FORMAT_RGBA8)
	img.fill(Color("140c06"))
	for y in rws.size():
		for x in rws[y].size():
			var c: Image = rws[y][x]
			c.convert(Image.FORMAT_RGBA8)
			img.blit_rect(c, Rect2i(0, 0, CELL, CELL), Vector2i(6 + x * (CELL + 6), 6 + y * (CELL + 6)))
	var path := ProjectSettings.globalize_path(OUT + name + ".png")
	img.save_png(path)
	print("ARKUSZ: ", path, " ", img.get_size())
