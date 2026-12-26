## Test partii: boty rozgrywają wiele pełnych partii (2–4 graczy, FFA i 2v2) na Match + Bot + Combat.
## Sprawdza niezmienniki (HP 0..5, pozycje na planszy, owce/drony, zwycięzca) i brak nieskończonych pętli.
## Uruchamianie: godot --headless --path godot --script res://tests/test_match.gd [-- liczba_partii]
extends SceneTree

var errors := []


func fail(msg: String) -> void:
	if errors.size() < 20:
		print("BŁĄD: ", msg)
	errors.append(msg)


func check(m: Match, g: int) -> void:
	for p in m.players:
		var tag := "partia %d runda %d %s (%s)" % [g, m.round, p.id, p.ch]
		if p.hp < 0 or p.hp > Rules.max_hp(p.ch):
			fail(tag + ": HP poza 0..5: " + str(p.hp))
		if p.alive and p.hp <= 0:
			fail(tag + ": żyje z HP " + str(p.hp))
		if not p.alive and p.hp > 0 and m.round <= Match.MAX_ROUNDS:
			fail(tag + ": wyeliminowany z HP " + str(p.hp))
		if p.alive and (p.pos == null or Hexes.len(p.pos) > m.br):
			fail(tag + ": pozycja poza planszą " + str(p.pos))
		if p.sheep != null and (p.ch != "Pasterz" or Hexes.len(p.sheep) > m.br or not p.alive):
			fail(tag + ": zła owca " + str(p.sheep))
		if p.drone < 0 or p.drone > 2 or (p.drone > 0 and p.ch != "Sierżant Przemo"):
			fail(tag + ": zły dron " + str(p.drone))
		if p.bonus < 0 or p.bonus > 6 or p.bonus == 1 or p.bonus == 5:
			fail(tag + ": zły bonus " + str(p.bonus))


func _init() -> void:
	var games := 300
	var ua := OS.get_cmdline_user_args()
	if ua.size() > 0:
		games = int(ua[0])
	var rnd := Combat.rng("test-partii")
	var stats := {"rundy": 0, "remisy": 0, "druzynowe": 0, "przesuniecia": 0, "uniki": 0, "rzuty": 0, "przepadle": 0,
		"dodatkowe_ruchy": 0, "eliminacje": 0, "limit_rund": 0, "run": 0}
	var wins := {}
	var by_n := {2: 0, 3: 0, 4: 0}
	var t_run := 0
	var t0 := Time.get_ticks_msec()
	for g in games:
		var n := 2 + (g % 3)
		var team := n == 4 and (g / 3) % 2 == 0
		var pool: Array = Rules.CHAR_ORDER.duplicate()
		for i in range(pool.size() - 1, 0, -1):
			var j := int(floor(rnd.call() * (i + 1)))
			var tmp = pool[i]
			pool[i] = pool[j]
			pool[j] = tmp
		var cfg := []
		for i in n:
			cfg.append({"ch": pool[i], "bot": true, "team": ("A" if i % 2 == 0 else "B") if team else null, "name": "Bot " + str(i + 1),
				"strat": Bot.STRATS[int(floor(rnd.call() * Bot.STRATS.size()))]})
		var m := Match.create(cfg, "partia:" + str(g))
		m.auto_place(rnd)
		by_n[n] += 1
		if team:
			stats.druzynowe += 1
		check(m, g)
		var guard := 0
		while not m.over():
			guard += 1
			if guard > Match.MAX_ROUNDS + 5:
				fail("partia %d: pętla rund się nie kończy" % g)
				break
			for p in m.alive_players():
				m.plans[p.id] = Bot.plan(m, p, rnd)
			var dec := Match.new_decisions()
			var t1 := Time.get_ticks_usec()
			var res := m.resolve(dec)
			t_run += Time.get_ticks_usec() - t1
			stats.run += 1
			var it := 0
			while true:
				var od := m.open_decisions(res, dec)
				if od.is_empty():
					break
				it += 1
				if it > 10:
					fail("partia %d runda %d: decyzje się nie kończą %s" % [g, m.round, str(od)])
					break
				for d in od:
					if d.kind == "push":
						dec.pushes[d.by] = Bot.push_choice(m, d, res, rnd)
						stats.przesuniecia += 1
					else:
						var c = Bot.dodge_choice(m, d.id)
						dec.dodges[d.id] = c
						if c != null:
							stats.uniki += 1
				t1 = Time.get_ticks_usec()
				res = m.resolve(dec)
				t_run += Time.get_ticks_usec() - t1
				stats.run += 1
			var out := m.apply(res, dec)
			stats.eliminacje += out.eliminated.size()
			stats.przepadle += out.lost.size()
			for id in out.rollers:
				var v := 1 + int(floor(rnd.call() * 6))
				if v == 5:
					v = Bot.wheel_choice(m.player(id))
				m.apply_roll(id, v)
				stats.rzuty += 1
			for p in m.players:
				if m.can_extra_move(p.id):
					var to := Bot.extra_move_choice(m, p.id)
					var ok := false
					for c in m.extra_move_targets(p.id) + [p.pos]:
						if Hexes.eq(c, to):
							ok = true
					if not ok:
						fail("partia %d: zły dodatkowy ruch" % g)
					m.extra_move(p.id, to)
					stats.dodatkowe_ruchy += 1
			check(m, g)
			m.next_round()
			stats.rundy += 1
		# zwycięzca
		var w := m.winner()
		var al := m.alive_players()
		if m.round > Match.MAX_ROUNDS:
			stats.limit_rund += 1
		if w.is_empty():
			stats.remisy += 1
			if not team and al.size() == 1:
				fail("partia %d: jeden żywy, a brak zwycięzcy" % g)
		elif w.has("team"):
			for p in al:
				if p.team != w.team:
					fail("partia %d: żyje gracz innej drużyny niż zwycięska" % g)
			wins["drużyna " + w.team] = wins.get("drużyna " + w.team, 0) + 1
		else:
			if al.size() != 1 or al[0].id != w.id:
				fail("partia %d: zwycięzca niezgodny z żywymi" % g)
			var ch: String = m.player(w.id).ch
			wins[ch] = wins.get(ch, 0) + 1
		if m.winner_text() == "":
			fail("partia %d: pusty tekst zwycięzcy" % g)
	var dt := Time.get_ticks_msec() - t0
	print("partie: ", games, " (2 graczy: ", by_n[2], ", 3: ", by_n[3], ", 4: ", by_n[4], ", w tym 2v2: ", stats.druzynowe, ")")
	print("rundy łącznie: ", stats.rundy, ", średnio na partię: %.1f" % (float(stats.rundy) / games))
	print("remisy: ", stats.remisy, ", limit rund: ", stats.limit_rund, ", eliminacje: ", stats.eliminacje)
	print("przesunięcia Ciotki: ", stats.przesuniecia, ", uniki (Refleks): ", stats.uniki, ", rzuty kołem: ", stats.rzuty,
		", przepadłe rzuty: ", stats.przepadle, ", dodatkowe ruchy: ", stats.dodatkowe_ruchy)
	print("zwycięstwa: ", wins)
	print("Combat.run w partiach: ", stats.run, " wywołań, średnio %.3f ms" % (t_run / 1000.0 / maxi(1, stats.run)))
	print("czas całości: ", dt, " ms (%.1f ms na partię, z botami)" % (float(dt) / games))
	print("błędy: ", errors.size())
	print("WYNIK: ", "OK" if errors.is_empty() else "BŁĘDY")
	quit(0 if errors.is_empty() else 1)
