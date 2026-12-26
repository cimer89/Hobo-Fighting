extends SceneTree
## Pomiar kosztu klatki z planszą starówki (boty grają same, tempo 1×, 25 s od startu partii).
## Headless (czas _process):   godot --headless --path godot --script res://ui/scene/dev_stage_bench.gd [-- off]
## Z renderem (draw calle, pamięć tekstur; llvmpipe – czasy GPU nie są miarodajne):
##   xvfb-run -s "-screen 0 720x1440x24" godot --rendering-driver opengl3 --resolution 720x1440 --path godot --script res://ui/scene/dev_stage_bench.gd
## „off” = plansza bez sceny starówki (porównanie: koszt samych dekoracji i gagów).

const DUR := 25.0
var _flow: GameFlow
var _proc: Array[float] = []
var _draw: Array[float] = []
var _obj: Array[float] = []
var _t := 0.0
var _started := false
var _off := false

func _initialize() -> void:
	_off = OS.get_cmdline_user_args().has("off")
	StreetStage.disabled = _off
	StreetGags.force = true
	GameFlow.auto_cfg = {"n": 4, "teams": false, "human": [false, false, false, false], "robot": true, "speed": 1.0, "seed": "bench", "fog": false}
	_flow = load("res://ui/main.tscn").instantiate()
	root.add_child(_flow)

func _process(delta: float) -> bool:
	if not _started:
		_started = _flow.board != null and _flow.m != null
		return false
	_t += delta
	_proc.append(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	_draw.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	_obj.append(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME))
	if _t >= DUR:
		_report()
		return true
	return false

func _stat(a: Array[float]) -> String:
	if a.is_empty():
		return "-"
	var s := a.duplicate()
	s.sort()
	var sum := 0.0
	for v in s:
		sum += v
	return "śr %.3f  p95 %.3f  maks %.3f" % [sum / s.size(), s[int(s.size() * 0.95)], s[s.size() - 1]]

func _report() -> void:
	var st := _flow.board.stage
	var n_nodes := 0
	if st.deco:
		n_nodes += _count(st.deco)
	if st.props:
		n_nodes += _count(st.props)
	print("BENCH %s: klatek %d, węzłów dekoracji %d, ostatni gag: %s" % ["BEZ starówki" if _off else "ze starówką", _proc.size(), n_nodes, st.gags.last_gag if st.gags else "-"])
	print("BENCH czas _process [ms]: ", _stat(_proc))
	print("BENCH draw calle/klatkę: ", _stat(_draw))
	print("BENCH obiekty/klatkę: ", _stat(_obj))
	print("BENCH pamięć tekstur [MB]: %.1f, pamięć statyczna [MB]: %.1f" % [Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0])

func _count(n: Node) -> int:
	var c := 1
	for ch in n.get_children():
		c += _count(ch)
	return c
