extends SceneTree
## Pomiar kosztu klatki efektów (z rysowaniem – uruchamiać przez xvfb):
## xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://ui/fx/bench_fx.gd
## Faza 1: plansza + 4 postacie w spoczynku. Faza 2: „bójka” – co 0,2 s atak z bronią, trafienie, onomatopeja, wybuch,
## pula cząsteczek pod budżetem. Wynik: średni koszt process (ms), CPU renderu (ms), wywołania rysowania, cząsteczki.

var board: BoardView
var fxl: FxLayer
var units: Array[UnitView] = []
var vp: RID

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	var world := Node2D.new(); world.position = Vector2(360, 760)
	root.add_child(world)
	board = BoardView.new(); world.add_child(board)
	board.setup(3, 704.0, 760.0)
	fxl = FxLayer.new(); fxl.board = board; board.add_child(fxl)
	var chars := ["Wiatrak", "Żyleta", "Byku", "Ciotka"]
	var hexes := [[-2, 1], [2, -1], [0, -2], [0, 2]]
	for i in 4:
		var u := UnitView.new()
		u.setup("b%d" % i, chars[i], Eng.color(chars[i]), Eng.color(chars[i]), board.s * 0.95, "G%d" % (i + 1))
		u.hex = hexes[i]; u.position = board.pos_of(hexes[i])
		board.units.add_child(u); units.append(u)
	vp = root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for i in 30:
		await process_frame
	var idle := await _measure(180, false)
	var fight := await _measure(480, true, 0.2)
	var flood := await _measure(300, true, 0.05)
	print("BENCH spoczynek: ", idle)
	print("BENCH bójka:     ", fight)
	print("BENCH pełna pula:", flood)
	quit(0)

func _measure(n: int, fight: bool, every := 0.2) -> Dictionary:
	var acc := {"process_ms": 0.0, "render_cpu_ms": 0.0, "draw_calls": 0.0, "frame_ms": 0.0}
	var pmax := 0
	var psum := 0
	var t_next := 0.0
	var clock := 0.0
	var last := Time.get_ticks_usec()
	FxParticles.prof_sim = 0
	FxParticles.prof_draw = 0
	for i in n:
		await process_frame
		var now := Time.get_ticks_usec()
		acc.frame_ms += (now - last) / 1000.0
		last = now
		clock += 1.0 / 60.0
		if fight and clock >= t_next:
			t_next = clock + every
			_brawl()
		acc.process_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		acc.render_cpu_ms += RenderingServer.viewport_get_measured_render_time_cpu(vp)
		acc.draw_calls += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		pmax = maxi(pmax, fxl.parts.count())
		psum += fxl.parts.count()
	for k in acc:
		acc[k] = snappedf(acc[k] / n, 0.001)
	acc["fx_sim_ms"] = snappedf(FxParticles.prof_sim / 1000.0 / n, 0.001)
	acc["fx_draw_build_ms"] = snappedf(FxParticles.prof_draw / 1000.0 / n, 0.001)
	acc["particles_avg"] = psum / n
	acc["particles_max"] = pmax
	acc["fx_dropped"] = fxl.parts.dropped
	return acc

func _brawl() -> void:
	var a: UnitView = units[randi() % 4]
	var v: UnitView = units[randi() % 4]
	if a == v:
		v = units[(units.find(a) + 1) % 4]
	fxl.src = a.position
	a.attack(v.position)
	WeaponFx.strike(fxl, a, {"ch": a.ch, "end": v.hex, "snipe": true}, v.position, board)
	WeaponFx.impact(fxl, v.position, a.ch, true)
	v.hit(a.position, 2.0)
	WeaponFx.damage(fxl, v, 2, "atak " + a.ch)
	if randf() < 0.3:
		fxl.play("explosion", v.mid_pos())
	fxl.flash_cell(v.hex, Eng.color(a.ch), 0.6)
