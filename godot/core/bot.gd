## Boty (port dev/bots.js, struktura jak Bot.cs): agresywny, przewidujący, ostrożny, losowy.
##   agresywny    – atakuje tam, gdzie przeciwnik stoi teraz; gdy nie ma kogo trafić, idzie do najbliższego,
##   przewidujący – zakłada, że przeciwnik może się ruszyć, i celuje w pola, na których najpewniej będzie,
##   ostrożny     – trzyma dystans i pilnuje strefy, atakuje tylko z dobrą szansą,
##   losowy       – dowolne poprawne akcje.
## rnd = Callable zwracający float [0,1) (np. Combat.rng("ziarno")).
class_name Bot

const STRATS := ["agresywny", "przewidujący", "ostrożny", "losowy"]


static func _enemies(m: Match, me: Dictionary) -> Array:
	var out := []
	for o in m.players:
		if o.alive and o.id != me.id and (not m.teams or o.team != me.team):
			out.append(o)
	return out


## Gdzie może być przeciwnik po ruchu: [[hex, waga], …].
static func _guess(o: Dictionary, strat: String, br: int) -> Array:
	if strat == "agresywny":
		return [[o.pos, 1.0]]
	var nb := Hexes.neighbors(o.pos, br)
	var st := 0.4
	var each := (1.0 - st) / maxi(1, nb.size())
	var l := [[o.pos, st]]
	for c in nb:
		l.append([c, each])
	return l


static func _nearest(enemies: Array, from: Array):
	var b = null
	var bd := 1000000000
	for o in enemies:
		var d := Hexes.dist(o.pos, from)
		if d < bd:
			bd = d
			b = o
	return b


static func _pick(a: Array, rnd: Callable):
	return a[int(floor(rnd.call() * a.size()))]


static func _move_score(m: Match, me: Dictionary, enemies: Array, c: Array, strat: String) -> float:
	var zp := -3.0 if Hexes.len(c) > m.zone() else 0.0
	var e = _nearest(enemies, c)
	var d: int = Hexes.dist(e.pos, c) if e != null else 5
	if me.ch == "Byku" and e != null and Hexes.eq(e.pos, c):
		return (2.0 if strat == "ostrożny" else 3.2) + zp
	if strat == "ostrożny":
		return zp + (0.6 if d >= 2 and d <= 3 else (-0.8 if d < 2 else 0.2)) - Hexes.len(c) * 0.05
	return zp - d * 0.35


## Oczekiwane obrażenia ataku w kierunku d.
static func _atk_value(m: Match, me: Dictionary, enemies: Array, from: Array, d: int, ph: int, strat: String) -> float:
	var br := m.br
	var v := 0.0
	if me.ch == "Byku":
		if ph < 1:
			return -1.0
		var c := from
		while true:
			c = Hexes.add(c, Hexes.DIRS[d])
			if Hexes.len(c) > br:
				break
			var hit := 0.0
			for o in enemies:
				for g in _guess(o, strat, br):
					if Hexes.eq(g[0], c):
						hit += g[1]
			if hit > 0.0:
				v += hit
				break
		return v
	if me.ch == "Truchel":
		var c := Hexes.add(from, Hexes.DIRS[d])
		if Hexes.len(c) > br:
			return -1.0
		for o in enemies:
			if Hexes.dist(o.pos, c) <= 1:
				v += 0.6
		return v
	var sh := Combat.shape(me.ch, from, d, ph, Rules.rules(m.round, br))
	var first: bool = me.ch == "Żyleta" or me.ch == "Ciotka" or me.ch == "Sierżant Przemo"
	for o in enemies:
		for g in _guess(o, strat, br):
			for k in sh.size():
				if sh[k][0] == g[0][0] and sh[k][1] == g[0][1]:
					var dm: float = float(sh[k][2]) if typeof(sh[k][2]) == TYPE_INT else 1.0
					v += g[1] * dm * (pow(0.85, k) if first else 1.0)
					break
	return v


## Plan bota na całą rundę (tablica akcji {t, m, d}).
static func plan(m: Match, me: Dictionary, rnd: Callable) -> Array:
	var br := m.br
	var enemies := _enemies(m, me)
	var strat: String = me.get("strat", "przewidujący")
	var pl := []
	var from: Array = me.pos
	for ph in Rules.phases(me.ch):
		var sheep = Rules.sheep_at(me.sheep, pl, ph, br)
		var dc := Rules.drone_at(me.drone, pl, ph)
		var mv := Rules.targets(me.ch, "move", from, ph, sheep, dc, br)
		if strat == "losowy":
			var atk: bool = rnd.call() < 0.5 and not (me.ch == "Byku" and ph < 1) and me.ch != "Pasterz"
			if atk:
				pl.append({"t": "atk", "m": null, "d": int(floor(rnd.call() * 6))})
				continue
			var m0: Array = _pick(mv, rnd)
			pl.append({"t": "move", "m": m0, "d": null})
			from = m0
			continue
		var opts := []
		for c in mv:
			opts.append([{"t": "move", "m": c, "d": null}, _move_score(m, me, enemies, c, strat)])
		if me.ch == "Pasterz":
			if sheep == null:
				var e = _nearest(enemies, from)
				var nb := Hexes.neighbors(from, br)
				if nb.size() > 0:
					var best_c: Array = nb[0]
					if e != null:
						var bd := 1000000000
						for c in nb:
							var dd := Hexes.dist(c, e.pos)
							if dd < bd:
								bd = dd
								best_c = c
					opts.append([{"t": "summon", "m": best_c, "d": null}, 1.2])
			else:
				for d in 6:
					var c: Array = sheep
					var v := 0.0
					while true:
						c = Hexes.add(c, Hexes.DIRS[d])
						if Hexes.len(c) > br:
							break
						for o in enemies:
							for g in _guess(o, strat, br):
								if Hexes.eq(g[0], c):
									v += g[1]
					if v > 0.0:
						opts.append([{"t": "atk", "m": null, "d": d}, v])
		elif me.ch == "Sierżant Przemo":
			# dron: dwie aktywacje (na raty), trzecia akcja = atak 2 DMG
			if dc < 2:
				opts.append([{"t": "drone", "m": null, "d": null}, 0.75])
			else:
				var e = _nearest(enemies, from)
				if e != null:
					opts.append([{"t": "drone", "m": e.pos.duplicate(), "d": null}, 2.2])
		if me.ch != "Pasterz":
			for d in 6:
				var v := _atk_value(m, me, enemies, from, d, ph, strat)
				if v > 0.0:
					opts.append([{"t": "atk", "m": null, "d": d}, v * (0.9 if strat == "ostrożny" else 1.1)])
		var top := -1.0e18
		for o in opts:
			top = maxf(top, o[1])
		var best := []
		for o in opts:
			if o[1] >= top - 1e-9:
				best.append(o[0])
		var ch: Dictionary = _pick(best, rnd)
		pl.append(ch)
		if ch.t == "move":
			from = ch.m
	return pl


## Ciotka: pole przesunięcia trafionego (najchętniej poza strefę albo na innego gracza).
static func push_choice(m: Match, pp: Dictionary, res: Dictionary, rnd: Callable) -> Array:
	var z := m.zone()
	var nb := Hexes.neighbors(pp.pos, m.br)
	if nb.is_empty():
		return pp.pos
	var best: Array = nb[0]
	var bs := -1.0e18
	for c in nb:
		var occ := false
		for x in res.fighters:
			if x.id != pp.id and not x.out and Hexes.eq(x.pos, c):
				occ = true
				break
		var s: float = (2.0 if Hexes.len(c) > z else 0.0) + (1.5 if occ else 0.0) + rnd.call() * 0.1
		if s > bs:
			bs = s
			best = c
	return best


## Refleks: unik na sąsiednie pole najdalej od przeciwników (null = zostaje).
static func dodge_choice(m: Match, id: String):
	var from := m.dodge_from(id)
	var me = m.player(id)
	var nb := Hexes.neighbors(from, m.br)
	if nb.is_empty():
		return null
	var best = null
	var bs := -1.0e18
	for c in nb:
		var md := 1000000000
		for o in m.players:
			if o.alive and o.id != id:
				md = mini(md, Hexes.dist(o.pos, c))
		if md == 1000000000:
			md = 3
		var s := float(md) - (3.0 if Hexes.len(c) > m.zone() else 0.0)
		if s > bs:
			bs = s
			best = c
	return best


## Wybór na kole przy wyniku 5 (bot bierze +1 DMG, a gdy ma mało HP – +1 HP).
static func wheel_choice(p: Dictionary) -> int:
	return 1 if p.hp <= 2 else 2


## Dodatkowy ruch: pole obok (albo zostaje) najbliżej środka, w strefie następnej rundy.
static func extra_move_choice(m: Match, id: String) -> Array:
	var p = m.player(id)
	var nb := Hexes.neighbors(p.pos, m.br)
	nb.append(p.pos)
	var z := Rules.zone_r(m.round + 1, m.br)
	var best: Array = nb[0]
	var bs := 1000000000
	for c in nb:
		var s := (10 if Hexes.len(c) > z else 0) + Hexes.len(c)
		if s < bs:
			bs = s
			best = c
	return best


## Pole startowe: krawędź planszy, jak najdalej od już zajętych.
static func start_choice(m: Match, _p: Dictionary, taken: Array, rnd: Callable) -> Array:
	var ring := []
	for h in Hexes.board(m.br):
		if Hexes.len(h) == m.br and not _has(taken, h):
			ring.append(h)
	if ring.is_empty():
		for h in Hexes.board(m.br):
			if not _has(taken, h):
				ring.append(h)
	var best: Array = ring[0]
	var bs := -1.0e18
	for h in ring:
		var md := 0
		if not taken.is_empty():
			md = 1000000000
			for t in taken:
				md = mini(md, Hexes.dist(t, h))
		var s: float = md + rnd.call() * 0.5
		if s > bs:
			bs = s
			best = h
	return best


static func _has(list: Array, h: Array) -> bool:
	for x in list:
		if Hexes.eq(x, h):
			return true
	return false
