## Test gry online (lockstep): 2–4 symulowanych klientów na LoopbackRelay rozgrywa pełne partie.
## Sprawdza: identyczny stan u wszystkich (skrót po każdej rundzie), 2v2, Mgłę, boty gospodarza, zmienioną kolejność
## i opóźnienia wiadomości, zgubione publikacje, rozłączenie i powrót, odświeżenie strony (nowy klient z tą samą pamięcią),
## AFK (własny klient po 60 s i blokada gospodarza dla rozłączonego), oszustwo (zmiana planu po zobowiązaniu),
## brak wycieku planów przed własnym zobowiązaniem, kodek (kompresja / dzielenie dużych wiadomości).
## Uruchom: godot --headless --path godot --script res://tests/test_online.gd
extends SceneTree

const STEP := 50          # ms symulowanego zegara na krok

var errors := []
var now := 0

func fail(msg: String) -> void:
	if errors.size() < 30:
		print("BŁĄD: ", msg)
	errors.append(msg)

# ——————————————————————————————— symulowany klient (to samo, co robi GameFlow, bez animacji)
class Client extends RefCounted:
	var name := ""
	var store: NetStore
	var relay   # LoopbackRelay (albo NtfyRelay w test_ntfy_mock)
	var room: NetRoom
	var hub
	var state := "lobby"
	var m: Match
	var mem := {}
	var dec := {}
	var res := {}
	var want_list := []
	var idle_from := -1          # od tej rundy klient „odchodzi od telefonu” (nie planuje)
	var idle_to := -1
	var cheat_round := -1
	var leak := false
	var hashes := {}             # runda -> skrót
	var log := []
	var decisions := 0
	var afk_seen := 0
	var rng := RandomNumberGenerator.new()
	var bonus := 0

	func _init(nm: String, h, st: NetStore, lat: int, jit: int) -> void:
		name = nm
		hub = h
		store = st
		relay = LoopbackRelay.new(h, lat, jit)
		room = NetRoom.new(store, relay)
		rng.seed = hash(nm)

	func me() -> String:
		return NetGame.pid_of(room.start_info(), room.uid) if room.started() else ""

	func step(now: int) -> void:
		room.tick(now)
		if not room.ready():
			return
		match state:
			"lobby":
				if room.started():
					state = "pick"
			"pick":
				if room.my_seat() >= 0 and not room.picks().has(str(room.my_seat())) and (room.mine("~want") == null or room.picks().values().has(room.mine("~want"))):
					# życzenie: pierwsza wolna z listy (listy celowo kolidują – rozstrzyga gospodarz)
					var taken: Array = room.picks().values()
					for c in want_list:
						if not taken.has(c):
							if room.mine("~want") != c:
								room.want_pick(c)
							break
				if room.picks_done():
					m = NetGame.make_match(room.start_info(), room.picks())
					for p in m.players:      # tylko testy: wszyscy z bonusem (6 = Refleks → decyzje uniku przez sieć)
						if bonus > 0:
							p.bonus = bonus
							p.bonus_round = 0
					room.begin_round(0, NetGame.expected(m, room.start_info()))
					state = "place"
			"place":
				if room.my_seat() >= 0 and not room.committed(0):
					var ring := Hexes.board(m.br).filter(func(h): return Hexes.len(h) == m.br)
					room.commit(0, ring[rng.randi() % ring.size()])
				var v = room.values(0)
				if v != null:
					NetGame.apply_placement(m, room.start_info(), v)
					_hash(0)
					_begin()
			"plan":
				var me_p = m.player(me()) if me() != "" else null
				var idle := m.round >= idle_from and m.round <= idle_to
				if me_p != null and me_p.alive and not room.committed(m.round) and not room.afk_self(m.round) and not idle:
					_check_leak()
					var plan := Bot.plan(m, me_p, Combat.rng(name + str(m.round)))
					room.commit(m.round, plan)
					if m.round == cheat_round:
						# oszustwo: plan zmieniony po zobowiązaniu (inne ujawnienie niż skrót)
						var s = room.store.secret(room.code, str(m.round))
						store.set_secret(room.code, str(m.round), JSON.stringify([{"t": "move", "m": me_p.pos, "d": null}]), s.s)
				if room.afk_self(m.round):
					afk_seen += 1
				var v = room.values(m.round)
				if v != null:
					NetGame.apply_plans(m, room.start_info(), v)
					for p in m.alive_players():
						if p.is_bot:
							m.plans[p.id] = NetGame.bot_plan(m, p, room.start_info().fog, mem)
					dec = Match.new_decisions()
					res = m.resolve(dec)
					state = "resolve"
			"resolve":
				for guard in 10:
					var od := m.open_decisions(res, dec)
					if od.is_empty():
						NetGame.observe(m, res, room.start_info().fog, mem)
						m.apply(res, dec)
						_hash(m.round)
						if m.over():
							state = "over"
							return
						m.next_round()
						_begin()
						return
					var d: Dictionary = od[0]
					var owner := NetGame.dec_owner(d)
					var key := NetGame.dec_key(d)
					var def = NetGame.dec_default(m, d, res, room.start_info().fog, mem)
					var u := NetGame.uid_of(room.start_info(), owner)
					var v = def
					if u != "":
						if u == room.uid and room.fact(u, "d%d|%s" % [m.round, key]) == null:
							room.send_decision(m.round, key, def)
							decisions += 1
						var r := room.decision(m.round, key, u, def)
						if not r.ok:
							return
						v = r.v if NetGame.dec_valid(d, r.v) else def
					if d.kind == "push":
						dec.pushes[d.by] = v
					else:
						dec.dodges[d.id] = v
					res = m.resolve(dec)

	func _begin() -> void:
		room.begin_round(m.round, NetGame.expected(m, room.start_info()))
		state = "plan"

	func _hash(r: int) -> void:
		hashes[r] = NetGame.state_hash(m)
		room.report_hash(r, hashes[r])

	## Przed moim zobowiązaniem nie mogę znać cudzych planów tej rundy (chyba że gospodarz uznał mnie za AFK).
	func _check_leak() -> void:
		var r := m.round
		var l = room.lock(r)
		if l != null and l.has(room.uid) and str(l[room.uid]) == "":
			return
		for u in room.facts:
			if u != room.uid and room.facts[u].has("p%d" % r):
				leak = true

# ——————————————————————————————— scenariusze
func make_clients(n: int, hub, lat: int, jit: int) -> Array:
	var cl := []
	var pool: Array = Rules.CHAR_ORDER.duplicate()
	var sr := RandomNumberGenerator.new()
	sr.seed = hub.rng.seed
	for i in range(pool.size() - 1, 0, -1):
		var j := sr.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for i in n:
		var c := Client.new("K%d" % i, hub, NetStore.memory("u%02d%s" % [i, "abcdef"]), lat, jit)
		c.store.nick = "Gracz%d" % i
		c.want_list = pool.duplicate()
		if i % 2 == 1:
			c.want_list.reverse()
		cl.append(c)
	return cl

## Jedna partia. opts: n (miejsca), humans, teams, fog, bots, lat, jit, fail, offline:[klient, od_ms, do_ms],
## refresh:[klient, przy_ms], idle:[klient, od_rundy, do_rundy], cheat:[klient, runda], limit_ms
func play(title: String, opts: Dictionary) -> Dictionary:
	now = 0
	var hub := LoopbackRelay.Hub.new(hash(title))
	var humans: int = opts.get("humans", opts.get("n", 2))
	var cl := make_clients(humans, hub, opts.get("lat", 60), opts.get("jit", 0))
	for c in cl:
		c.relay.fail_rate = opts.get("fail", 0.0)
		c.bonus = opts.get("bonus", 0)
	var code := NetRoom.new_code()
	cl[0].room.open(code, true)
	var joined := 1
	var started := false
	var off: Array = opts.get("offline", [])
	var refreshed := false
	var off_at := -1
	var limit: int = opts.get("limit_ms", 3600 * 1000)
	if opts.has("idle"):
		cl[opts.idle[0]].idle_from = opts.idle[1]
		cl[opts.idle[0]].idle_to = opts.idle[2]
	if opts.has("cheat"):
		cl[opts.cheat[0]].cheat_round = opts.cheat[1]
	while now < limit:
		now += STEP
		# dołączanie kolejnych graczy co 0,5 s
		if joined < cl.size() and now > joined * 500:
			cl[joined].room.open(code, false)
			joined += 1
		# gospodarz ustawia i startuje
		var h: Client = cl[0]
		if not started and h.room.ready() and h.room.cfg().pl.size() == humans:
			var c := h.room.cfg()
			if int(c.n) != opts.get("n", 2):
				h.room.host_set("n", opts.get("n", 2))
			elif bool(c.tm) != opts.get("teams", false):
				h.room.host_set("tm", opts.get("teams", false))
			elif bool(c.fog) != opts.get("fog", false):
				h.room.host_set("fog", opts.get("fog", false))
			elif bool(c.bots) != opts.get("bots", false):
				h.room.host_set("bots", opts.get("bots", false))
			elif h.room.can_start() == "":
				started = h.room.host_start()
			elif opts.get("teams", false) and not opts.get("bots", false):
				# 2v2: wyrównanie drużyn
				var a := []
				for u in c.pl:
					if str(c.team[u]) == "A":
						a.append(u)
				if a.size() > 2:
					h.room.host_toggle_team(a[a.size() - 1])
				elif a.size() < 2:
					for u in c.pl:
						if str(c.team[u]) == "B":
							h.room.host_toggle_team(u)
							break
		# rozłączenie: [klient, od rundy, na ile ms]
		if off.size() == 3:
			var oc: Client = cl[off[0]]
			if off_at < 0 and oc.m != null and oc.m.round >= off[1] and oc.state == "plan":
				off_at = now
			oc.relay.offline = off_at >= 0 and now < off_at + off[2]
		# odświeżenie strony: nowy klient, ta sama pamięć (uid, sekrety)
		if opts.has("refresh") and not refreshed and cl[opts.refresh[0]].m != null and cl[opts.refresh[0]].m.round >= opts.refresh[1]:
			refreshed = true
			var i: int = opts.refresh[0]
			var old: Client = cl[i]
			var nc := Client.new(old.name, hub, old.store, opts.get("lat", 60), opts.get("jit", 0))
			nc.want_list = old.want_list
			nc.bonus = old.bonus
			nc.room.open(code, false)
			cl[i] = nc
		var done := true
		for c in cl:
			if c.room.ch != null:
				c.step(now)
			if c.state != "over":
				done = false
		if done:
			break
	# ——— weryfikacja
	var out := {"title": title, "ms": now, "rounds": 0, "pub": hub.publishes}
	var ref: Client = cl[0]
	for c in cl:
		if c.state != "over":
			fail("%s: %s nie skończył partii (stan %s, runda %s)" % [title, c.name, c.state, str(c.m.round if c.m else -1)])
			continue
		if c.leak:
			fail("%s: %s poznał cudzy plan przed własnym zobowiązaniem" % [title, c.name])
		if NetGame.state_hash(c.m) != NetGame.state_hash(ref.m):
			fail("%s: różny stan końcowy %s vs %s" % [title, c.name, ref.name])
		for r in c.hashes:
			if ref.hashes.has(r) and ref.hashes[r] != c.hashes[r]:
				fail("%s: rozjazd po rundzie %d u %s" % [title, r, c.name])
				break
		for r in c.hashes:
			if not c.room.check_hash(r).is_empty():
				fail("%s: NetRoom zgłasza rozjazd w rundzie %d u %s" % [title, r, c.name])
				break
		out["max_body"] = maxi(out.get("max_body", 0), c.room.ch.max_body)
		out["pub_max"] = maxi(out.get("pub_max", 0), c.room.ch.publishes)
	if ref.m:
		out.rounds = ref.m.round
		out["winner"] = ref.m.winner_text()
		out["players"] = ref.m.players.map(func(p): return "%s%s" % [Eng.short_name(p.ch), "(bot)" if p.is_bot else ""])
	var cheats := {}
	var afk := 0
	var decs := 0
	for c in cl:
		for u in c.room.cheat:
			cheats[u] = true
		afk += c.afk_seen
		decs += c.decisions
	out["cheat"] = cheats.keys()
	var xd := 0
	for k in ref.room.facts.get(ref.room.host_uid(), {}):
		if str(k).begins_with("x"):
			xd += 1
	out["xdef"] = xd
	out["afk"] = afk
	out["decisions"] = decs
	out["clients"] = cl
	print("  %s: %d rund, %.0f s symulacji, publikacji %d (maks. %d na klienta), maks. %d B, %s %s%s" % [title, out.rounds, now / 1000.0,
		out.pub, out.get("pub_max", 0), out.get("max_body", 0), out.get("winner", "?"), str(out.get("players", [])),
		(" oszuści: " + str(out.cheat)) if not out.cheat.is_empty() else ""])
	return out

func test_codec() -> void:
	var hub := LoopbackRelay.Hub.new(7)
	var a := LoopbackRelay.new(hub, 10, 30)
	var b := LoopbackRelay.new(hub, 10, 30)
	a.open("t"); b.open("t")
	var ca := NetChannel.new(a, "ua")
	var cb := NetChannel.new(b, "ub")
	ca.poll(0); cb.poll(0)
	# mały, średni (kompresja) i ogromny nieściśliwy fakt (dzielenie na części)
	var big := ""
	var r := RandomNumberGenerator.new()
	r.seed = 3
	for i in 12000:
		big += char(65 + r.randi() % 26)
	ca.send("a", 1)
	var mid := []
	for i in 200:
		mid.append({"t": "move", "m": [i % 3, -1], "d": null})
	ca.send("b", mid)
	ca.send("c", big)
	var got := {}
	var t := 0
	while t < 30000 and got.size() < 3:
		t += 50
		ca.poll(t)
		for env in cb.poll(t):
			for f in env.f:
				got[f[0]] = f[1]
	if got.get("a") != 1.0 or got.get("b", []).size() != 200 or got.get("c") != big:
		fail("kodek: fakty nie dotarły w całości (%s)" % str(got.keys()))
	if ca.max_body > NetChannel.MAX_BYTES:
		fail("kodek: wiadomość %d B > limit" % ca.max_body)
	# limit publikacji: 100 pilnych faktów jeden po drugim nie może dać 100 publikacji
	var pub0 := ca.publishes
	for i in 100:
		ca.send("x%d" % i, i)
		t += 20
		ca.poll(t)
	t += 2000
	ca.poll(t)
	print("  kodek: ok (maks. %d B, 100 faktów w %d publikacjach)" % [ca.max_body, ca.publishes - pub0])
	if ca.publishes - pub0 > 40:
		fail("kodek: za dużo publikacji (%d)" % (ca.publishes - pub0))
	# kod pokoju
	for i in 50:
		var c := NetRoom.new_code()
		if c.length() != 4 or NetRoom.clean_code(c.to_lower() + "-0") != c:
			fail("kod pokoju: " + c)
	if NetRoom.clean_code("ab1o") != "A":
		fail("clean_code: " + NetRoom.clean_code("ab1o"))

## Decyzja domyślna gospodarza, gdy właściciel decyzji milczy (rozłączony) DEC_HOST_MS.
func test_decision_default() -> void:
	var hub := LoopbackRelay.Hub.new(11)
	var a := NetRoom.new(NetStore.memory("uhost"), LoopbackRelay.new(hub, 30, 50))
	var b := NetRoom.new(NetStore.memory("uobs"), LoopbackRelay.new(hub, 30, 50))
	var c := NetRoom.new(NetStore.memory("uown"), LoopbackRelay.new(hub, 30, 50))
	a.open("TEST", true); b.open("TEST", false); c.open("TEST", false)
	var t := 0
	var ra := {}
	var rb := {}
	while t < 120000:
		t += 100
		a.tick(t); b.tick(t)
		if t < 1000:
			c.tick(t)   # właściciel był, potem znika
		ra = a.decision(3, "dodge:p2", "uown", [1, -1])
		rb = b.decision(3, "dodge:p2", "uown", [1, -1])
		if ra.ok and rb.ok:
			break
	if not (ra.ok and rb.ok) or rb.v != [1, -1]:
		fail("decyzja domyślna gospodarza: %s / %s" % [str(ra), str(rb)])
	elif t < NetRoom.DEC_HOST_MS:
		fail("decyzja domyślna za wcześnie (%d ms)" % t)
	else:
		print("  decyzja domyślna gospodarza po %.0f s: ok" % (t / 1000.0))
	# właściciel wraca i wysyła swoją decyzję – po decyzji gospodarza obowiązuje gospodarza tylko, gdy właściciela brak:
	# tu sprawdzamy, że decyzja właściciela (gdy jest) ma pierwszeństwo u nowego obserwatora
	c.send_decision(4, "push:p2", [0, 1])
	for i in 20:
		t += 100
		a.tick(t); b.tick(t); c.tick(t)
	var r4 := b.decision(4, "push:p2", "uown", [9, 9])
	if not r4.ok or r4.v != [0, 1]:
		fail("decyzja właściciela nie dotarła: %s" % str(r4))

func _init() -> void:
	var t0 := Time.get_ticks_msec()
	print("TEST ONLINE")
	test_codec()
	test_decision_default()
	var R := []
	R.append(play("2 graczy, klasyczny", {"n": 2}))
	R.append(play("3 graczy, opóźnienia+kolejność+zgubione", {"n": 3, "lat": 150, "jit": 900, "fail": 0.25}))
	R.append(play("4 graczy FFA", {"n": 4, "jit": 300}))
	R.append(play("4 graczy, Refleks (decyzje przez sieć)", {"n": 4, "jit": 300, "bonus": 6}))
	var xo: Dictionary = play("Refleks + właściciel decyzji rozłączony", {"n": 3, "jit": 100, "bonus": 6, "offline": [1, 1, 200000]})
	R.append(xo)
	print("    decyzje domyślne gospodarza (właściciel rozłączony): %d" % xo.xdef)
	R.append(play("2 na 2 (4 ludzi)", {"n": 4, "teams": true, "jit": 400}))
	R.append(play("2 na 2 z botami (2 ludzi)", {"n": 4, "humans": 2, "teams": true, "bots": true, "jit": 200}))
	R.append(play("MGŁA 3 graczy", {"n": 3, "fog": true, "jit": 300}))
	R.append(play("MGŁA 2 na 2 + boty", {"n": 4, "humans": 3, "teams": true, "fog": true, "bots": true, "jit": 300}))
	R.append(play("MGŁA 4 FFA, gubione", {"n": 4, "fog": true, "jit": 600, "fail": 0.2}))
	R.append(play("rozłączenie 40 s i powrót", {"n": 3, "jit": 200, "offline": [1, 2, 40000]}))
	var afk1: Dictionary = play("AFK (człowiek nie planuje 2 rundy)", {"n": 2, "idle": [1, 1, 2]})
	R.append(afk1)
	if afk1.afk == 0:
		fail("AFK: klient nie uznał się za nieobecnego")
	var afk2: Dictionary = play("rozłączony 150 s (blokada gospodarza)", {"n": 3, "offline": [2, 1, 150000]})
	R.append(afk2)
	var lk_null := false
	for r in 40:
		var l = afk2.clients[0].room.lock(r)
		if l != null and l.values().has(""):
			lk_null = true
	if not lk_null:
		fail("AFK gospodarza: brak blokady z pustym zobowiązaniem")
	R.append(play("odświeżenie strony gracza", {"n": 3, "jit": 200, "refresh": [1, 2]}))
	R.append(play("odświeżenie strony gospodarza", {"n": 2, "jit": 200, "refresh": [0, 1]}))
	var ch1: Dictionary = play("oszustwo (zmiana planu po zobowiązaniu)", {"n": 3, "cheat": [2, 1]})
	R.append(ch1)
	if not ch1.cheat.has(ch1.clients[2].room.uid):
		fail("oszustwo nie wykryte")
	# losowe partie: różne układy, opóźnienia, gubienie, Refleks
	var rr := RandomNumberGenerator.new()
	rr.seed = 2026
	for g in 24:
		var n := rr.randi_range(2, 4)
		var tm := n == 4 and rr.randf() < 0.5
		var bots := rr.randf() < 0.4
		var hu := rr.randi_range(2, n) if bots else n
		R.append(play("losowa %d" % g, {"n": n, "humans": hu, "teams": tm, "bots": bots, "fog": rr.randf() < 0.4,
			"lat": rr.randi_range(20, 300), "jit": rr.randi_range(0, 1500), "fail": rr.randf() * 0.3, "bonus": 6 if rr.randf() < 0.3 else 0}))
	var dec := 0
	for o in R:
		dec += o.decisions
	print("  decyzji Ciotki/Refleksu przez sieć: %d" % dec)
	print("Czas: %.1f s" % ((Time.get_ticks_msec() - t0) / 1000.0))
	if errors.is_empty():
		print("TEST ONLINE OK: %d partii, 0 błędów" % R.size())
		quit(0)
	else:
		print("TEST ONLINE: %d błędów" % errors.size())
		quit(1)
