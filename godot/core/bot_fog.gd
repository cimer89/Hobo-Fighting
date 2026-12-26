## Boty w trybie „Mgła”: planują wyłącznie na podstawie pamięci (Fog.observe / Fog.known_for_bot).
## Logika decyzji = Bot (bez zmian w bot.gd): bot dostaje „widoczną” kopię partii, w której przeciwnicy stoją
## na polach wylosowanych z rozkładu wiedzy (pewna pozycja, obszar zasięgu od ostatnio widzianej albo krawędź planszy).
##
## Użycie (dla każdego bota osobna pamięć):
##   var mem := Fog.new_memory()
##   plan:       m.plans[id] = BotFog.plan(m, m.player(id), mem, rnd)
##   po rundzie: Fog.observe(mem, res, stan_sprzed_apply, Fog.viewers(m, id), m.round)   # przed m.apply / m.next_round
##   decyzje:    BotFog.push_choice(m, d, res, mem, rnd), BotFog.dodge_choice(m, id, mem, rnd)
##   rozstawienie: BotFog.start_choice(m, p, rnd)
class_name BotFog


static func plan(m: Match, me: Dictionary, memory: Dictionary, rnd: Callable) -> Array:
	var vm := visible_match(m, me.id, memory, rnd)
	return Bot.plan(vm, vm.player(me.id), rnd)


## Kopia partii z punktu widzenia gracza `id`: swoi bez zmian, przeciwnicy na zgadywanych polach.
## Z prawdziwej partii czyta o przeciwnikach tylko dane jawne (żyje, postać, HP, drużyna).
static func visible_match(m: Match, id: String, memory: Dictionary, rnd: Callable) -> Match:
	var viewer := Fog.viewers(m, id)
	var known := Fog.known_for_bot(memory, m, viewer)
	var vm := Match.new()
	vm.br = m.br
	vm.round = m.round
	vm.teams = m.teams
	vm.seed = m.seed
	vm.puddles = m.puddles.duplicate(true)
	for p in m.players:
		if viewer.has(p.id):
			vm.players.append(p.duplicate(true))
			if m.plans.has(p.id):
				vm.plans[p.id] = m.plans[p.id].duplicate(true)
			continue
		var q := {"id": p.id, "ch": p.ch, "team": p.team, "name": p.name, "is_bot": p.is_bot, "strat": p.strat,
			"pos": [0, 0], "hp": p.hp, "alive": p.alive, "sheep": null, "drone": 0, "bonus": 0, "bonus_round": -1,
			"pts_d": p.pts_d, "pts_m": p.pts_m}
		if p.alive and known.has(p.id):
			var kn: Dictionary = known[p.id]
			q.pos = sample(kn.cells, rnd) if not kn.exact else kn.pos.duplicate()
			q.sheep = kn.sheep
		vm.players.append(q)
	return vm


## Losowanie pola z rozkładu [[hex, waga], …].
static func sample(cells: Array, rnd: Callable) -> Array:
	if cells.is_empty():
		return [0, 0]
	var r: float = rnd.call()
	var acc := 0.0
	for c in cells:
		acc += c[1]
		if r < acc:
			return c[0].duplicate()
	return cells[cells.size() - 1][0].duplicate()


## Ciotka w mgle: przesunięty jest widoczny (trafiony), reszta na zgadywanych polach.
static func push_choice(m: Match, pp: Dictionary, res: Dictionary, memory: Dictionary, rnd: Callable) -> Array:
	var vm := visible_match(m, str(pp.by), memory, rnd)
	var fr := []
	for p in vm.players:
		if not p.alive:
			continue
		var pos: Array = p.pos
		if p.id == pp.id:
			pos = pp.pos
		elif Fog.viewers(m, str(pp.by)).has(p.id):
			var x = m.fighter_of(res, p.id)
			if x != null:
				pos = x.pos
		fr.append({"id": p.id, "pos": pos, "out": false})
	return Bot.push_choice(m, pp, {"fighters": fr}, rnd)


## Refleks w mgle: unik liczony od zgadywanych pozycji przeciwników.
static func dodge_choice(m: Match, id: String, memory: Dictionary, rnd: Callable):
	var vm := visible_match(m, id, memory, rnd)
	return Bot.dodge_choice(vm, id)


## Rozstawienie w mgle: nie zna pól przeciwników – tylko pola swoich (drużyna).
static func start_choice(m: Match, p: Dictionary, rnd: Callable) -> Array:
	var taken := []
	for o in m.players:
		if o.id != p.id and o.pos != null and m.teams and o.team == p.team:
			taken.append(o.pos)
	return Bot.start_choice(m, p, taken, rnd)
