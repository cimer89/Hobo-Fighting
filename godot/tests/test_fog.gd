## Test trybu „Mgła”: scenariusze widoczności (Fog) + losowe partie botów w mgle (BotFog) + brak wycieku ukrytych pozycji.
## Uruchamianie: godot --headless --path godot --script res://tests/test_fog.gd [-- liczba_partii]
extends SceneTree

var errors := []
var checks := 0


func fail(msg: String) -> void:
	if errors.size() < 30:
		print("BŁĄD: ", msg)
	errors.append(msg)


func ok(c: bool, msg: String) -> void:
	checks += 1
	if not c:
		fail(msg)


## Wejście Combat.run: fs = [[id, ch, pos, plan, extra?]] (extra: sheep, drone, tm, hp).
func inp(fs: Array, br := 3, round := 1) -> Dictionary:
	var fighters := []
	for f in fs:
		var x := {"id": f[0], "ch": f[1], "pos": f[2], "hp": 5, "plan": f[3], "sh": false, "dmgb": false, "drone": 0, "sheep": null, "tm": null}
		if f.size() > 4:
			for k in f[4]:
				x[k] = f[4][k]
		fighters.append(x)
	return {"round": round, "seed": "fog-test", "rules": Rules.rules(round, br), "fighters": fighters, "pushes": {}, "puddles": []}


func mv(h: Array) -> Dictionary:
	return {"t": "move", "m": h, "d": null}


func atk(d: int) -> Dictionary:
	return {"t": "atk", "m": null, "d": d}


func has_cell(cells: Array, h: Array) -> bool:
	for c in cells:
		if Hexes.eq(c, h):
			return true
	return false


func entries(tl: Array, k: String) -> Array:
	var out := []
	for t in tl:
		if t.k == k:
			out.append(t)
	return out


func scenarios() -> void:
	var I: Dictionary
	var res: Dictionary
	var v: Dictionary
	var tl: Array
	# 1. atak w fazie I, ruch w fazie II -> chowa się
	I = inp([["p0", "Wiatrak", [0, 0], [atk(0), mv([-1, 0])]], ["p1", "Długi", [3, -3], [mv([3, -3]), mv([3, -3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p1"])
	ok(not v.has("p0"), "1: atak w I + ruch w II powinien schować")
	ok(v.has("p1") and v.size() == 1, "1: widz widzi tylko siebie " + str(v))
	tl = Fog.timeline(res, I, ["p1"])
	ok(tl.size() == res.ev.size(), "1: długość osi czasu")
	var a := entries(tl, "atk")
	ok(a.size() == 1 and a[0].mode == Fog.SHOW and a[0].units.has("p0") and has_cell(a[0].cells, [1, 0]), "1: atak pokazany z polami " + str(a))
	var m1 := entries(tl, "move")
	ok(m1.size() == 1 and m1[0].mode == Fog.VANISH and not m1[0].units.has("p0") and m1[0].hidden.has("p0"), "1: ruch ujawnionego = zniknięcie " + str(m1))
	# ruch niewidocznej postaci jest ukryty
	I = inp([["p0", "Wiatrak", [0, 0], [mv([1, 0]), mv([2, 0])]], ["p1", "Długi", [-3, 0], [mv([-3, 0]), mv([-3, 0])]]])
	res = Combat.run(I)
	tl = Fog.timeline(res, I, ["p1"])
	for t in entries(tl, "move"):
		ok(t.mode == Fog.SKIP and not t.units.has("p0"), "1b: ruch niewidocznego ukryty")
	ok(Fog.visible_after_round(res, ["p1"]).size() == 1, "4: nikt nie atakował -> widać tylko siebie")
	ok(Fog.visible_after_round(res, []).is_empty(), "4: wspólny ekran -> nikogo")
	# 2. atak w fazie II -> widoczny
	I = inp([["p0", "Wiatrak", [0, 0], [mv([1, 0]), atk(3)]], ["p1", "Długi", [3, -3], [mv([3, -3]), mv([3, -3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p1"])
	ok(v.has("p0") and Hexes.eq(v.p0, [1, 0]), "2: atak w II -> widoczny na polu ataku " + str(v))
	# trafiony (bez ataku) widoczny tylko w odtwarzaniu
	I = inp([["p0", "Wiatrak", [0, 0], [mv([0, 0]), atk(0)]], ["p1", "Długi", [1, 0], [mv([1, 0]), mv([1, 0])]], ["p2", "Żyleta", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	tl = Fog.timeline(res, I, ["p2"])
	var dm := entries(tl, "dmg")
	ok(dm.size() > 0 and dm[0].mode == Fog.SHOW and dm[0].units.has("p1"), "2b: obrażenia trafionego pokazane")
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("p0") and not v.has("p1"), "2b: trafiony nie jest widoczny w planowaniu " + str(v))
	# 3. atak i odrzut -> widoczny na nowym polu (szarża Byka; Byku też widoczny)
	I = inp([["p0", "Wiatrak", [1, 0], [mv([1, 0]), atk(0)]], ["p1", "Byku", [-2, 0], [mv([-2, 0]), atk(0)]], ["p2", "Żyleta", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("p0") and Hexes.eq(v.p0, [2, 0]), "3: odrzucony atakujący widoczny na nowym polu " + str(v))
	ok(v.has("p1") and Hexes.eq(v.p1, [1, 0]), "3/6: Byku widoczny na końcu szarży " + str(v))
	tl = Fog.timeline(res, I, ["p2"])
	var ch := entries(tl, "charge")
	ok(ch.size() == 1 and has_cell(ch[0].cells, [-1, 0]) and has_cell(ch[0].cells, [1, 0]) and ch[0].units.has("p0"), "6: szarża ujawnia linię i trafionego " + str(ch))
	var kn := entries(tl, "knock")
	ok(kn.size() == 1 and kn[0].mode == Fog.SHOW and Hexes.eq(kn[0].units.p0, [2, 0]), "3: odrzut pokazany")
	# 6b. szarża: trafiony bez ataku -> niewidoczny w planowaniu, nawet po odrzucie
	I = inp([["p0", "Wiatrak", [1, 0], [mv([1, 0]), mv([1, 0])]], ["p1", "Byku", [-2, 0], [mv([-2, 0]), atk(0)]], ["p2", "Żyleta", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(not v.has("p0") and v.has("p1"), "6b: odrzucony bez ataku niewidoczny " + str(v))
	# 5. Długi – 3 fazy
	I = inp([["p0", "Długi", [0, 0], [mv([0, 0]), atk(0), mv([-1, 0])]], ["p1", "Wiatrak", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	ok(not Fog.visible_after_round(res, ["p1"]).has("p0"), "5: Długi atak w II, ruch w III -> chowa się")
	I = inp([["p0", "Długi", [0, 0], [atk(0), mv([-1, 0]), atk(3)]], ["p1", "Wiatrak", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p1"])
	ok(v.has("p0") and Hexes.eq(v.p0, [-1, 0]), "5: Długi ruch w II, atak w III -> widoczny " + str(v))
	tl = Fog.timeline(res, I, ["p1"])
	ok(entries(tl, "phase").size() == 3, "5: trzy fazy w osi czasu")
	# 7. owca: szarża ujawnia owcę (i pola), nie Pasterza
	I = inp([["p0", "Pasterz", [0, 0], [mv([-1, 0]), atk(0)], {"sheep": [0, 1]}], ["p1", "Wiatrak", [3, 1], [mv([3, 0]), mv([3, 0])]], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("sheep:p0") and not v.has("p0"), "7: owca widoczna, Pasterz nie " + str(v))
	tl = Fog.timeline(res, I, ["p2"])
	var sc := entries(tl, "scharge")
	ok(sc.size() == 1 and sc[0].units.has("sheep:p0") and not sc[0].units.has("p0") and sc[0].cells.size() > 0, "7: szarża owcy w odtwarzaniu " + str(sc))
	ok(entries(tl, "move")[0].mode == Fog.SKIP, "7: ruch Pasterza ukryty")
	# owca po szarży, w II ruch owcy -> owca się chowa
	I = inp([["p0", "Pasterz", [0, 0], [atk(0), {"t": "smove", "m": [2, 0], "d": null}], {"sheep": [0, 1]}], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	ok(not Fog.visible_after_round(res, ["p2"]).has("sheep:p0"), "7b: ruch owcy po szarży chowa owcę")
	ok(Fog.visible_after_round(res, ["p0"]).has("sheep:p0"), "7b: właściciel widzi swoją owcę")
	# 8. dron: ujawnia drona i pole, nie Przemo
	I = inp([["p0", "Sierżant Przemo", [0, 0], [{"t": "drone", "m": [2, 0], "d": null}, mv([0, 1])], {"drone": 2}], ["p1", "Wiatrak", [2, 0], [mv([2, 0]), mv([2, 0])]], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	tl = Fog.timeline(res, I, ["p2"])
	var dr := entries(tl, "drone")
	ok(dr.size() == 1 and dr[0].units.has("drone:p0") and not dr[0].units.has("p0") and has_cell(dr[0].cells, [2, 0]) and dr[0].units.has("p1"), "8: dron " + str(dr))
	ok(not Fog.visible_after_round(res, ["p2"]).has("p0"), "8: Przemo niewidoczny po ataku drona")
	var after: Dictionary = tl[tl.size() - 1]
	ok(not after.units.has("drone:p0"), "8: dron znika po ataku")
	# 9. kałuża: pole kałuży i Truchel
	I = inp([["p0", "Truchel", [0, 0], [mv([2, -1]), atk(3)]], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("p0") and Hexes.eq(v.p0, [2, -1]), "9: Truchel widoczny po kałuży " + str(v))
	tl = Fog.timeline(res, I, ["p2"])
	var pu := entries(tl, "puddle")
	ok(pu.size() == 1 and has_cell(pu[0].cells, [1, -1]), "9: pole kałuży ujawnione")
	ok(entries(tl, "move")[0].mode == Fog.SKIP, "9: teleport niewidocznego ukryty")
	# 10. 2v2: partner widoczny zawsze, przeciwnik nie
	var m := Match.create([{"ch": "Wiatrak", "team": "A"}, {"ch": "Długi", "team": "B"}, {"ch": "Żyleta", "team": "A"}, {"ch": "Ciotka", "team": "B"}], "fog-2v2")
	m.place("p0", [-3, 0]); m.place("p1", [3, 0]); m.place("p2", [0, -3]); m.place("p3", [0, 3])
	var vw := Fog.viewers(m, "p0")
	ok(vw.size() == 2 and vw.has("p2"), "10: drużyna widza " + str(vw))
	var s := Fog.planning_view(m, null, vw)
	ok(s.has("p0") and s.has("p2") and not s.has("p1") and not s.has("p3"), "10: start – swoi " + str(s))
	for p in m.players:
		m.plans[p.id] = [mv(p.pos), mv(p.pos)]
	m.plans["p1"] = [mv([2, 0]), atk(3)]
	res = m.resolve(Match.new_decisions())
	tl = Fog.timeline(res, m, vw)
	for t in tl:
		ok(t.units.has("p2") and t.units.has("p0"), "10: partner widoczny w każdym zdarzeniu")
	v = Fog.visible_after_round(res, vw)
	ok(v.has("p2") and v.has("p1") and not v.has("p3"), "10: po rundzie " + str(v))
	# 11. strefa – tylko HUD, gdy niewidoczny
	I = inp([["p0", "Wiatrak", [3, 0], [mv([3, 0]), mv([3, 0])]], ["p1", "Długi", [0, 0], [mv([0, 0]), mv([0, 0])]]], 3, 4)
	res = Combat.run(I)
	tl = Fog.timeline(res, I, ["p1"])
	var zd := entries(tl, "dmg")
	ok(zd.size() == 1 and zd[0].mode == Fog.HUD and zd[0].ph == 3 and not zd[0].units.has("p0"), "11: strefa -> HUD " + str(zd))
	tl = Fog.timeline(res, I, ["p0"])
	ok(entries(tl, "dmg")[0].mode == Fog.SHOW, "11: własna strata w strefie pokazana")
	# 12. przesunięcie Ciotki i unik nie chowają
	I = inp([["p0", "Wiatrak", [0, 0], [atk(0), mv([0, 0])]], ["p1", "Ciotka", [-2, 0], [mv([-2, 0]), atk(0)]], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	I.pushes = {"p1": [0, -1]}
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("p0") and Hexes.eq(v.p0, [0, -1]) and v.has("p1"), "12: przesunięty atakujący widoczny na nowym polu " + str(v))
	I = inp([["p0", "Wiatrak", [0, 0], [atk(0), mv([0, 0])], {"dg": [0, -1]}], ["p2", "Długi", [-3, 3], [mv([-3, 3]), mv([-3, 3])]]])
	res = Combat.run(I)
	v = Fog.visible_after_round(res, ["p2"])
	ok(v.has("p0") and Hexes.eq(v.p0, [0, -1]), "12: unik nie chowa " + str(v))
	# 13. pamięć bota: widziany w trakcie, potem zniknął -> rozkład wokół ostatniej pozycji
	I = inp([["p0", "Wiatrak", [0, 0], [atk(0), mv([-1, 0])]], ["p1", "Długi", [3, -3], [mv([3, -3]), mv([3, -3])]]])
	m = Match.create([{"ch": "Wiatrak"}, {"ch": "Długi"}, {"ch": "Żyleta"}], "mem")
	m.place("p0", [0, 0]); m.place("p1", [3, -3]); m.place("p2", [-3, 3])
	m.plans = {"p0": [atk(0), mv([-1, 0])], "p1": [mv([3, -3]), mv([3, -3])], "p2": [mv([-3, 3]), mv([-3, 3])]}
	res = m.resolve(Match.new_decisions())
	var mem := Fog.new_memory()
	Fog.observe(mem, res, m, ["p1"], m.round)
	m.apply(res, null)
	m.next_round()
	var kb := Fog.known_for_bot(mem, m, ["p1"])
	ok(kb.p0.pos != null and Hexes.eq(kb.p0.pos, [0, 0]) and not kb.p0.exact and kb.p0.steps == 1, "13: pamięć – ostatnio widziany " + str(kb.p0))
	ok(kb.p0.cells.size() == 7, "13: rozkład = 7 pól zasięgu " + str(kb.p0.cells.size()))
	ok(kb.p2.pos == null and kb.p2.cells.size() > 0, "13: nigdy niewidziany – rozkład z krawędzi")


func shuffle(a: Array, rnd: Callable) -> void:
	for i in range(a.size() - 1, 0, -1):
		var j := int(floor(rnd.call() * (i + 1)))
		var t = a[i]
		a[i] = a[j]
		a[j] = t


## Stan publiczny dla porównań planów (kopia gracza bez pozycji przeciwników).
func random_games(games: int) -> Dictionary:
	var rnd := Combat.rng("test-mgly")
	var st := {"rundy": 0, "zdarzenia": 0, "ujawnienia_po_rundzie": 0, "przecieki_test": 0, "vanish": 0}
	for g in games:
		var n := 2 + (g % 3)
		var team := n == 4 and (g / 3) % 2 == 0
		var pool: Array = Rules.CHAR_ORDER.duplicate()
		shuffle(pool, rnd)
		var cfg := []
		for i in n:
			cfg.append({"ch": pool[i], "bot": true, "team": ("A" if i % 2 == 0 else "B") if team else null, "name": "Bot " + str(i + 1),
				"strat": Bot.STRATS[int(floor(rnd.call() * Bot.STRATS.size()))]})
		var m := Match.create(cfg, "mgla:" + str(g))
		for p in m.players:
			m.place(p.id, BotFog.start_choice(m, p, rnd))
		var mem := {}
		for p in m.players:
			mem[p.id] = Fog.new_memory()
		var guard := 0
		while not m.over():
			guard += 1
			if guard > Match.MAX_ROUNDS + 5:
				fail("partia %d: pętla rund" % g)
				break
			for p in m.alive_players():
				m.plans[p.id] = BotFog.plan(m, p, mem[p.id], rnd)
			# test braku wycieku: zmiana ukrytych pozycji przeciwników nie zmienia planu
			if st.rundy % 7 == 0:
				leak_check(m, mem, g)
				st.przecieki_test += 1
			var dec := Match.new_decisions()
			var res := m.resolve(dec)
			var it := 0
			while true:
				var od := m.open_decisions(res, dec)
				if od.is_empty():
					break
				it += 1
				if it > 10:
					fail("partia %d: decyzje się nie kończą" % g)
					break
				for d in od:
					if d.kind == "push":
						dec.pushes[d.by] = BotFog.push_choice(m, d, res, mem[d.by], rnd)
					else:
						dec.dodges[d.id] = BotFog.dodge_choice(m, d.id, mem[d.id], rnd)
				res = m.resolve(dec)
			st.zdarzenia += res.ev.size()
			check_round(m, res, g, st)
			for p in m.players:
				if p.alive:
					Fog.observe(mem[p.id], res, m, Fog.viewers(m, p.id), m.round)
			m.apply(res, dec)   # koło bonusów wyłączone – bez rzutów
			m.next_round()
			st.rundy += 1
	return st


## Porównanie: plan bota przy prawdziwych pozycjach vs przy przesuniętych pozycjach przeciwników (ten sam seed).
func leak_check(m: Match, mem: Dictionary, g: int) -> void:
	for p in m.alive_players():
		var vw := Fog.viewers(m, p.id)
		var a := BotFog.plan(m, p, mem[p.id], Combat.rng("leak:%d:%d:%s" % [g, m.round, p.id]))
		var saved := {}
		for o in m.players:
			if not vw.has(o.id):
				saved[o.id] = [o.pos, o.sheep, o.drone, o.bonus]
				o.pos = [0, 0] if o.pos == null or not Hexes.eq(o.pos, [0, 0]) else [1, 0]
				o.sheep = [0, 1] if o.ch == "Pasterz" else null
				o.drone = 1 if o.ch == "Sierżant Przemo" else 0
				o.bonus = 4
		var b := BotFog.plan(m, m.player(p.id), mem[p.id], Combat.rng("leak:%d:%d:%s" % [g, m.round, p.id]))
		for id in saved:
			var o = m.player(id)
			o.pos = saved[id][0]
			o.sheep = saved[id][1]
			o.drone = saved[id][2]
			o.bonus = saved[id][3]
		ok(str(a) == str(b), "partia %d runda %d: plan bota %s zależy od ukrytych pozycji" % [g, m.round, p.id])


func check_round(m: Match, res: Dictionary, g: int, st: Dictionary) -> void:
	var views := [[]]
	for p in m.players:
		if p.alive:
			views.append(Fog.viewers(m, p.id))
	var fin := {}
	for x in res.fighters:
		fin[x.id] = x
	# kto zaatakował i czy potem wykonał własny ruch (niezależne liczenie)
	var attacked := {}
	for e in res.ev:
		if e.k == "atk" or e.k == "charge" or e.k == "puddle":
			attacked[e.id] = true
		elif e.k == "move" and not e.get("dodge", false) and not e.get("stay", false):
			attacked.erase(e.id)
	for vw in views:
		var tl := Fog.timeline(res, m, vw)
		if tl.size() != res.ev.size():
			fail("partia %d: długość osi czasu" % g)
		for t in tl:
			if not (t.mode in [Fog.SHOW, Fog.HUD, Fog.VANISH, Fog.SKIP]):
				fail("partia %d: zły tryb %s" % [g, t.mode])
			if t.mode == Fog.VANISH:
				st.vanish += 1
			for id in vw:
				var p = m.player(id)
				if fin.has(id) and not t.units.has(id) and p.alive and t.k != "out":
					# swój żyje do własnego `out`
					var dead_before := false
					for j in t.i:
						if res.ev[j].k == "out" and res.ev[j].id == id:
							dead_before = true
					if not dead_before:
						fail("partia %d: widz nie widzi swojego %s w zdarzeniu %d" % [g, id, t.i])
		# ostatni wpis: widoczni = zgodni z pozycjami końcowymi
		if tl.size() > 0:
			var last: Dictionary = tl[tl.size() - 1].units
			for k in last:
				if k.begins_with("sheep:") or k.begins_with("drone:"):
					continue
				if fin.has(k) and not fin[k].out and not Hexes.eq(last[k], fin[k].pos):
					fail("partia %d runda %d: pozycja %s w osi czasu %s != %s" % [g, m.round, k, str(last[k]), str(fin[k].pos)])
		var v := Fog.visible_after_round(res, vw)
		for k in v:
			if k.begins_with("sheep:"):
				if not res.sheep.has(Fog.owner_of(k)) or not Hexes.eq(res.sheep[Fog.owner_of(k)], v[k]):
					fail("partia %d: zła owca w widoku %s" % [g, k])
				continue
			if not fin.has(k) or fin[k].out:
				fail("partia %d: martwy/nieznany widoczny %s" % [g, k])
				continue
			if not Hexes.eq(v[k], fin[k].pos):
				fail("partia %d: pozycja widoczna %s" % [g, k])
			if not vw.has(k) and not attacked.has(k):
				fail("partia %d runda %d: %s widoczny bez ataku (lub po własnym ruchu)" % [g, m.round, k])
			if not vw.has(k):
				st.ujawnienia_po_rundzie += 1
		for id in attacked:
			if fin.has(id) and not fin[id].out and not v.has(id):
				fail("partia %d runda %d: %s zaatakował i stał, a niewidoczny" % [g, m.round, id])
		for id in vw:
			if fin.has(id) and not fin[id].out and not v.has(id):
				fail("partia %d: widz nie widzi siebie/partnera %s" % [g, id])


func _init() -> void:
	var games := 200
	var ua := OS.get_cmdline_user_args()
	if ua.size() > 0:
		games = int(ua[0])
	var t0 := Time.get_ticks_msec()
	scenarios()
	print("scenariusze: ", checks, " sprawdzeń, błędy: ", errors.size())
	var st := random_games(games)
	print("partie w mgle: ", games, ", rundy: ", st.rundy, ", zdarzenia: ", st.zdarzenia, ", ujawnienia w planowaniu: ", st.ujawnienia_po_rundzie,
		", zniknięcia (vanish): ", st.vanish, ", testy wycieku (rundy): ", st.przecieki_test)
	print("sprawdzeń łącznie: ", checks, ", czas: ", Time.get_ticks_msec() - t0, " ms")
	print("błędy: ", errors.size())
	print("WYNIK: ", "OK" if errors.is_empty() else "BŁĘDY")
	quit(0 if errors.is_empty() else 1)
