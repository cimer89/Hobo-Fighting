extends SceneTree
## Test integracyjny gry online przez prawdziwy GameFlow (ekrany online, rozstawienie, planowanie, odtwarzanie,
## decyzje): 2–4 instancje GameFlow w jednym drzewie, każda z własną sesją na wspólnym LoopbackRelay.Hub.
## „Ludzie” sterowani automatem (tryb robota GameFlow + odpowiedzi na ekranach online poniżej).
## Uruchom: godot --headless --path godot --script res://game/dev_online.gd [-- liczba_partii]

const CONFIGS := [
	{"n": 2, "humans": 2},
	{"n": 4, "humans": 2, "tm": true, "bots": true, "fog": true},
	{"n": 3, "humans": 3, "fog": true},
	{"n": 4, "humans": 4, "tm": true},
	{"n": 3, "humans": 3, "refresh": 2},     # gracz 2 „odświeża stronę” w 2. rundzie i wraca przez „Wróć do gry”
]
const SPEED := 14.0
const LIMIT_S := 600.0

var hub: LoopbackRelay.Hub
var stores := {}
var flows := []
var code := ""
var cfg := {}
var done := 0
var game := 0
var games := 4
var t0 := 0
var results := []
var failed := false
var refreshed := false

class TestFlow extends GameFlow:
	var idx := 0
	var resume := false
	var test: Object
	func _robot(kind: String, ctx: Dictionary):
		match kind:
			"menu": return "online"
			"online_menu":
				if resume:
					return ["resume", "Gracz%d" % idx]
				return ["create", "Host"] if idx == 0 else (["join", "Gracz%d" % idx] if test.code != "" else "noop")
			"online_join": return ["code", test.code]
			"online_connect", "online_picks", "online_info": return "net"
			"online_lobby":
				return test.lobby_answer(self)
			"place":   # różne pola startowe (zdalnych pozycji robot nie zna)
				var ring := Eng.board(m.br).filter(func(h): return Eng.hlen(h) == m.br)
				return ["hex", ring[(idx * ring.size() / m.players.size() + rng.randi() % 2) % ring.size()]]
			"select":
				var free := Eng.ALL_CH.filter(func(c): return not ctx.taken.has(c))
				if ctx.taken.has(ctx.sel) or rng.randf() < 0.5:
					return ["ch", free[rng.randi() % free.size()]]
				return "ok"
		return super._robot(kind, ctx)

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	if a.size() > 0 and a[0].is_valid_int():
		games = int(a[0])
	NetSession.factory = func(f):
		var i: int = f.idx
		if not stores.has(i):
			stores[i] = NetStore.memory("ut%d%d" % [game, i])
		return {"relay": LoopbackRelay.new(hub, 50, 200), "store": stores[i]}
	_next()

func _next() -> void:
	for f in flows:
		f.queue_free()
	flows.clear()
	if game >= games:
		print(("ONLINE-UI BŁĘDY: " if failed else "ONLINE-UI OK: "), results)
		Engine.time_scale = 1.0
		NetSession.factory = Callable()
		for i in 5:
			await process_frame
		quit(1 if failed else 0)
		return
	cfg = CONFIGS[game % CONFIGS.size()]
	game += 1
	hub = LoopbackRelay.Hub.new(game)
	stores.clear()
	code = ""
	done = 0
	refreshed = false
	t0 = Time.get_ticks_msec()
	GameFlow.auto_cfg = {"robot": true, "speed": SPEED, "from_menu": true, "seed": "on%d" % game, "robot_delay": 0.1}
	print("ONLINE-UI: partia %d %s" % [game, str(cfg)])
	for i in cfg.humans:
		var f := TestFlow.new()
		f.idx = i
		f.test = self
		f.game_finished.connect(_on_done.bind(f))
		root.add_child(f)
		flows.append(f)

func lobby_answer(f) -> Variant:
	var s: NetSession = null
	for c in f.get_children():
		if c is NetSession:
			s = c
	if s == null:
		return "net"
	var r := s.room
	if code == "" and r.code != "":
		code = r.code
	if not r.is_host():
		return "net"
	var c := r.cfg()
	if c.pl.size() < cfg.humans:
		return "net"
	if int(c.n) != cfg.n: return ["n", cfg.n]
	if bool(c.tm) != cfg.get("tm", false): return ["tm", cfg.get("tm", false)]
	if bool(c.fog) != cfg.get("fog", false): return ["fog", cfg.get("fog", false)]
	if bool(c.bots) != cfg.get("bots", false): return ["bots", cfg.get("bots", false)]
	if r.can_start() == "":
		return "start"
	for u in c.pl:   # 2v2: wyrównanie drużyn
		var a: int = c.team.values().count("A")
		if (a > 2 and str(c.team[u]) == "A") or (a < 2 and str(c.team[u]) == "B"):
			return ["team", u]
	return "net"

func _on_done(_txt: String, f) -> void:
	done += 1
	if done < flows.size():
		return
	var h := NetGame.state_hash(flows[0].m)
	for g in flows:
		if NetGame.state_hash(g.m) != h:
			push_error("ONLINE-UI: różny stan końcowy!")
			failed = true
		if not g.net.room.desync.is_empty():
			push_error("ONLINE-UI: rozjazd " + str(g.net.room.desync))
			failed = true
	for p in flows[0].m.players:
		print("   ", p.id, " ", p.ch, " hp=", p.hp, " alive=", p.alive, " pos=", p.pos, " bot=", p.is_bot)
	results.append("%s, rund %d, %.0f s" % [flows[0].m.winner_text(), flows[0].m.round, (Time.get_ticks_msec() - t0) / 1000.0])
	print("ONLINE-UI: koniec – ", results[-1])
	_next.call_deferred()

func _process(_d: float) -> bool:
	if cfg.has("refresh") and not refreshed and flows.size() > 1 and flows[1].m != null and flows[1].m.round >= cfg.refresh:
		refreshed = true
		var old = flows[1]
		var f := TestFlow.new()
		f.idx = 1
		f.resume = true
		f.test = self
		f.game_finished.connect(_on_done.bind(f))
		flows[1] = f
		old.queue_free()
		root.add_child(f)
		print("ONLINE-UI: odświeżenie gracza 1 w rundzie ", cfg.refresh)
	if flows.size() > 0 and Time.get_ticks_msec() - t0 > LIMIT_S * 1000.0:
		push_error("ONLINE-UI: przekroczony czas partii")
		for f in flows:
			print("  flow ", f.idx, " m=", f.m != null, " round=", f.m.round if f.m else -1)
		quit(1)
	return false
