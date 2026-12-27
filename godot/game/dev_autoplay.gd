extends SceneTree
## Test całej pętli UI w przyspieszeniu (headless): kilka partii z animacjami do końca.
## „Ludzie” sterowani automatem przez te same ekrany co gracz (wybór postaci, rozstawienie, planowanie, decyzje).
## Uruchom: godot --headless --path godot --script res://game/dev_autoplay.gd [-- liczba_partii [2d] [mgla]]
## „mgla” – wszystkie partie w trybie MGŁA (widok wg core/fog.gd, boty BotFog).

const CONFIGS := [
	{"n": 2, "teams": false, "human": [true, false, false, false]},
	{"n": 4, "teams": true, "human": [true, false, true, false]},
	{"n": 3, "teams": false, "human": [false, false, false, false]},
	{"n": 4, "teams": false, "human": [true, true, true, true]},
	{"n": 4, "teams": false, "human": [true, false, true, false], "bonus": 6},   # Refleks: ścieżka uniku
	{"n": 3, "teams": false, "human": [true, true, false, false], "bonus": 4},   # tarcza
]
const SPEED := 12.0
const LIMIT_S := 900.0   # bezpiecznik: maks. czas rzeczywisty jednej partii

var _game := 0
var _games := 4
var _flow: Node
var _t0 := 0
var _results := []
var _fog := false

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0].is_valid_int():
		_games = int(args[0])
	if "2d" in args:   # zapasowy widok 2D (GameFlow.USE_3D = false)
		GameFlow.USE_3D = false
	_fog = "mgla" in args
	_next()

func _next() -> void:
	if _flow:
		_flow.queue_free()
		_flow = null
	if _game >= _games:
		print("AUTOPLAY OK: ", _results.size(), " partii: ", _results)
		print("AUTOPLAY ścieżki: ", GameFlow.stats)
		Engine.time_scale = 1.0
		await process_frame
		await process_frame
		quit(0)
		return
	var cfg: Dictionary = CONFIGS[_game % CONFIGS.size()].duplicate(true)
	cfg["robot"] = true
	cfg["speed"] = SPEED
	cfg["seed"] = "auto%d" % _game
	if _fog:
		cfg["fog"] = true
	GameFlow.auto_cfg = cfg
	_game += 1
	_t0 = Time.get_ticks_msec()
	var scn: PackedScene = load("res://ui/main.tscn")
	_flow = scn.instantiate()
	_flow.game_finished.connect(_on_done)
	root.add_child(_flow)
	print("AUTOPLAY: partia %d %s" % [_game, str(cfg)])

func _on_done(result: String) -> void:
	var m = _flow.m
	_results.append("%s (rund %d)" % [result, m.round])
	print("AUTOPLAY: koniec – %s, rund %d, %.1f s" % [result, m.round, (Time.get_ticks_msec() - _t0) / 1000.0])
	_next.call_deferred()

func _process(_delta: float) -> bool:
	if _flow and Time.get_ticks_msec() - _t0 > LIMIT_S * 1000.0:
		push_error("AUTOPLAY: przekroczony czas partii")
		quit(1)
	return false
