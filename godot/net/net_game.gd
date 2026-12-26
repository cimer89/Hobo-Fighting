class_name NetGame
## Deterministyczne elementy partii online – identyczne u wszystkich klientów (gra i testy używają tych samych funkcji).
## Losowość silnika: Match.seed (wspólne ziarno od gospodarza) → Combat.run bierze ziarno "<seed>:d:<runda>".
## Boty, automatyczne rozstawienie i decyzje domyślne – własne generatory z tego samego ziarna i znacznika
## (niezależne od kolejności wywołań w interfejsie).

## Partia z faktu „start” i przydziału postaci.
static func make_match(start: Dictionary, picks: Dictionary) -> Match:
	var cfg := []
	for i in start.seats.size():
		var s: Dictionary = start.seats[i]
		cfg.append({"ch": str(picks.get(str(i), Rules.CHAR_ORDER[i])), "bot": str(s.u) == "",
			"team": str(s.tm) if start.teams else null, "name": str(s.nk), "strat": str(s.get("st", "przewidujący"))})
	return Match.create(cfg, str(start.seed))

static func rnd(m: Match, tag: String) -> Callable:
	return Combat.rng("%s:%s" % [m.seed, tag])

## Id gracza w partii (p0..p3) -> uid (""= bot).
static func uid_of(start: Dictionary, pid: String) -> String:
	var i := int(pid.substr(1))
	return str(start.seats[i].u) if i < start.seats.size() else ""

static func pid_of(start: Dictionary, u: String) -> String:
	for i in start.seats.size():
		if str(start.seats[i].u) == u:
			return "p%d" % i
	return ""

## Uid żywych ludzi (oczekiwani w rundzie).
static func expected(m: Match, start: Dictionary) -> Array:
	var out := []
	for p in m.alive_players():
		var u := uid_of(start, p.id)
		if u != "":
			out.append(u)
	return out

## Rozstawienie: wybory ludzi (null = AFK) + automatyczne dla reszty.
static func apply_placement(m: Match, start: Dictionary, vals: Dictionary) -> void:
	for p in m.players:
		var u := uid_of(start, p.id)
		var h = vals.get(u)
		if u != "" and h is Array and h.size() == 2 and Hexes.len([int(h[0]), int(h[1])]) == m.br:
			m.place(p.id, [int(h[0]), int(h[1])])
	m.auto_place(rnd(m, "place"))

## Plany ludzi z ujawnień (AFK / oszustwo = pusty plan) – walidacja kształtu, żeby zły plan nie wywrócił silnika.
static func apply_plans(m: Match, start: Dictionary, vals: Dictionary) -> void:
	for p in m.alive_players():
		var u := uid_of(start, p.id)
		if u == "":
			continue
		m.plans[p.id] = sanitize(vals.get(u), Rules.phases(p.ch))

static func sanitize(v, phases: int) -> Array:
	if not (v is Array) or v.size() > phases:
		return []
	var out := []
	for a in v:
		if not (a is Dictionary):
			return []
		var t = a.get("t")
		if t != null and not (t is String):
			return []
		var x := {"t": t, "m": _hex_or_null(a.get("m")), "d": int(a.d) if a.get("d") is int else null}
		if a.has("bd"):
			x["bd"] = a.bd
		out.append(x)
	return out

static func _hex_or_null(h):
	if h is Array and h.size() == 2 and h[0] is int and h[1] is int:
		return [h[0], h[1]]
	return null

## Plan bota (w Mgle – BotFog z pamięcią prowadzoną przez observe()).
static func bot_plan(m: Match, p: Dictionary, fog: bool, mem: Dictionary) -> Array:
	var r := rnd(m, "bot:%d:%s" % [m.round, p.id])
	if fog:
		if not mem.has(p.id):
			mem[p.id] = Fog.new_memory()
		return BotFog.plan(m, p, mem[p.id], r)
	return Bot.plan(m, p, r)

## Pamięć botów w Mgle – po rozstrzygnięciu, przed apply().
static func observe(m: Match, res: Dictionary, fog: bool, mem: Dictionary) -> void:
	if not fog:
		return
	for p in m.players:
		if p.is_bot:
			if not mem.has(p.id):
				mem[p.id] = Fog.new_memory()
			Fog.observe(mem[p.id], res, m, Fog.viewers(m, p.id), m.round)

## Klucz decyzji i jej właściciel (pid).
static func dec_key(d: Dictionary) -> String:
	return ("push:%s" if d.kind == "push" else "dodge:%s") % str(d.by if d.kind == "push" else d.id)

static func dec_owner(d: Dictionary) -> String:
	return str(d.by if d.kind == "push" else d.id)

## Decyzja domyślna (bot albo AFK właściciela).
static func dec_default(m: Match, d: Dictionary, res: Dictionary, fog: bool, mem: Dictionary):
	if d.kind == "push":
		var pp := {"by": d.by, "id": d.id, "pos": d.pos}
		var r := rnd(m, "push:%d:%s" % [m.round, str(d.by)])
		if fog and mem.has(str(d.by)):
			return BotFog.push_choice(m, pp, res, mem[str(d.by)], r)
		return Bot.push_choice(m, pp, res, r)
	if fog and mem.has(str(d.id)):
		return BotFog.dodge_choice(m, str(d.id), mem[str(d.id)], rnd(m, "dodge:%d:%s" % [m.round, str(d.id)]))
	return Bot.dodge_choice(m, str(d.id))

## Walidacja decyzji z sieci (musi być jednym z dozwolonych pól; unik może być null).
static func dec_valid(d: Dictionary, v) -> bool:
	if v == null:
		return d.kind == "dodge"
	if not (v is Array) or v.size() != 2:
		return false
	for t in d.targets:
		if int(t[0]) == int(v[0]) and int(t[1]) == int(v[1]):
			return true
	return false

## Skrót stanu partii (kontrola zgodności między klientami).
static func state_hash(m: Match) -> String:
	var s := "r%d|" % m.round
	for p in m.players:
		s += "%s:%s:%d:%s:%s:%s:%d:%d:%d:%d:%d|" % [p.id, p.ch, int(p.hp), str(p.alive), _h(p.pos), _h(p.sheep), int(p.drone),
			int(p.bonus), int(p.bonus_round), int(p.pts_d), int(p.pts_m)]
	for q in m.puddles:
		s += "%s/%d/%s;" % [str(q.k), int(q.r0), str(q.get("o", ""))]
	return NetRoom.sha(s).substr(0, 16)

static func _h(h) -> String:
	if h == null:
		return "-"
	return "%d,%d" % [int(h[0]), int(h[1])]
