extends SceneTree
## Tempo i wydajność efektów (headless):
##   godot --headless --path godot --script res://ui/fx/test_fx_tempo.gd
## Rozgrywa po 3 rundy partii 4 graczy (automat) przy ×1, ×2 i POMIŃ. Na początku każdego planowania (po rundzie) sprawdza:
## wszystkie postacie w spoczynku (bez tweenów, poza ataku, przesunięć), brak aktywnych efektów i cząsteczek,
## przywrócone tempo gry (hit-stop nie „zawiesił” Engine.time_scale), brak widocznych duchów.
## Mierzy średni i maks. koszt klatki (TIME_PROCESS) w trakcie odtwarzania oraz szczyt cząsteczek / efektów.

const ROUNDS := 3
var modes := [["×1", 1.0, false], ["×2", 2.0, false], ["POMIŃ", 1.0, true]]
var mi := 0
var flow: GameFlow
var fails := 0
var checks := 0
var plans := 0
var playing := false
var st := {}
var report := []

func _ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fails += 1
		printerr("BŁĄD: ", msg)

func _initialize() -> void:
	_start()

func _start() -> void:
	if flow:
		flow.queue_free()
		flow = null
	if mi >= modes.size():
		Engine.time_scale = 1.0
		for r in report:
			print(r)
		print("TEST_FX_TEMPO: %d/%d OK" % [checks - fails, checks])
		quit(1 if fails > 0 else 0)
		return
	var m: Array = modes[mi]
	GameFlow.auto_cfg = {"n": 4, "teams": false, "human": [true, true, true, true], "robot": true, "speed": m[1],
		"robot_delay": 0.0, "seed": "tempo%d" % mi}
	plans = 0
	UnitView.settle_fixes = 0
	FxLayer.leftover = 0
	st = {"frames": 0, "sum": 0.0, "max": 0.0, "parts": 0, "fx": 0, "t0": Time.get_ticks_msec(), "rounds": 0}
	flow = load("res://ui/main.tscn").instantiate()
	flow.screen_ready.connect(_on_screen)
	flow.anim_event.connect(_on_anim)
	root.add_child(flow)

func _on_anim(_k: String) -> void:
	playing = true
	if modes[mi][2] and not flow.fast:
		flow.fast = true                      # jak przycisk POMIŃ
		Engine.time_scale = maxf(flow.base_scale, 10.0)

func _on_screen(name: String) -> void:
	if name == "summary":
		playing = false
	if name != "plan" and name != "end":
		return
	if flow == null or flow.m == null:
		return
	if name == "plan":
		plans += 1
		# pierwsze planowanie rundy (gracz 1) – po zakończonej poprzedniej rundzie
		if flow.m.round <= st.rounds:
			return
		st.rounds = flow.m.round
	if flow.m.round <= 1 and name == "plan":
		return
	var m: Array = modes[mi]
	for id in flow.units:
		var u: UnitView = flow.units[id]
		if u.dead:
			continue
		_ok(u.at_rest(), "%s runda %d: %s nie w spoczynku (rig %s %s %.2f, atak %s)" % [m[0], flow.m.round, u.ch, u.rig.position, u.rig.scale, u.rig.rotation, u.attacking])
		for g in u._ghosts:
			_ok(not g.visible, "%s: widoczny duch %s" % [m[0], u.ch])
	_ok(not flow.fxl.busy(), "%s runda %d: zostały efekty (%d) / cząsteczki (%d)" % [m[0], flow.m.round, flow.fxl.active_count(), flow.fxl.parts.count()])
	_ok(is_equal_approx(Engine.time_scale, flow.base_scale), "%s: tempo %.2f zamiast %.2f (hit-stop?)" % [m[0], Engine.time_scale, flow.base_scale])
	if flow.m.round > ROUNDS or name == "end":
		_ok(UnitView.settle_fixes == 0, "%s: %d postaci trzeba było siłą przywrócić do spoczynku po rundzie" % [m[0], UnitView.settle_fixes])
		var avg: float = st.sum / maxf(1.0, st.frames)
		report.append("%s: rund %d, klatek odtwarzania %d, koszt klatki (process) śr. %.3f ms, maks. %.3f ms, szczyt cząsteczek %d (budżet %d), szczyt efektów %d, pominięte %d, wymuszone spoczynki %d, wygaszone przy podsumowaniu %d" % [
			m[0], flow.m.round - 1, st.frames, avg, st.max, st.parts, FxParticles.BUDGET, st.fx, flow.fxl.parts.dropped, UnitView.settle_fixes, FxLayer.leftover])
		mi += 1
		_start.call_deferred()

func _process(_d: float) -> bool:
	if flow and playing and flow.fxl:
		var t := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		st.frames += 1
		st.sum += t
		st.max = maxf(st.max, t)
		st.parts = maxi(st.parts, flow.fxl.parts.count())
		st.fx = maxi(st.fx, flow.fxl.active_count())
	if flow and Time.get_ticks_msec() - st.get("t0", 0) > 600000:
		printerr("BŁĄD: przekroczony czas")
		quit(1)
	return false
