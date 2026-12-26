## Stan partii (tryb klasyczny, FFA lub 2v2, hotseat i boty): gracze, rundy, kałuże, owce, drony, bonusy z koła, punkty.
## Odpowiednik Match.cs oraz resolve()/applyRoll()/zapisu stanu na kolejną rundę z wersji przeglądarkowej.
##
## Przebieg rundy (UI albo boty):
##   1. plans[id] = plan każdego żyjącego gracza (Rules.new_plan / Bot.plan)
##   2. dec = Match.new_decisions(); res = resolve(dec)
##   3. dopóki open_decisions(res, dec) nie jest puste: gracz Ciotki wybiera pole przesunięcia (dec.pushes[ciotka_id] = hex),
##      gracz z Refleksem trafiony w fazie II wybiera unik (dec.dodges[id] = hex albo null = zostaje); res = resolve(dec)
##   4. out = apply(res, dec)  -> {res, hp_before, rollers, lost, eliminated}
##   5. rzuty kołem: apply_roll(id, v) dla out.rollers (v = 1..6; przy 5 gracz wybiera 1–4 i podaje wybraną wartość)
##   6. dodatkowy ruch: can_extra_move(id) -> extra_move(id, hex) (pola: extra_move_targets(id))
##   7. next_round(); koniec gry: over(), winner_text()
class_name Match
extends RefCounted

const MAX_ROUNDS := 40

var players: Array = []      # [{id,ch,team,name,is_bot,strat,pos,hp,alive,sheep,drone,bonus,bonus_round,pts_d,pts_m}]
var puddles: Array = []      # wszystkie kałuże [{k,o,r0,b}]
var round: int = 1
var br: int = 3
var teams: bool = false
var seed: String = "godot"
var plans: Dictionary = {}   # id -> plan (tablica akcji {t,m,d,bd?})
var last_rolls: Dictionary = {}  # id -> wartość rzutu w tej rundzie (dla interfejsu)


## cfg: [{ch, bot, team, name, strat?}]; team = "A"/"B" albo null/"" (FFA).
static func create(cfg: Array, seed_: String) -> Match:
	var m := Match.new()
	m.seed = seed_
	for c in cfg:
		var t = c.get("team")
		if t != null and str(t) != "":
			m.teams = true
	m.br = Rules.board_radius(cfg.size(), m.teams)
	for i in cfg.size():
		var c: Dictionary = cfg[i]
		var t = c.get("team")
		if t != null and str(t) == "":
			t = null
		m.players.append({"id": "p" + str(i), "ch": c.ch, "team": t if m.teams else null, "name": c.get("name", "Gracz " + str(i + 1)),
			"is_bot": c.get("bot", false), "strat": c.get("strat", "przewidujący"), "pos": null, "hp": Rules.max_hp(c.ch), "alive": true,
			"sheep": null, "drone": 0, "bonus": 0, "bonus_round": -1, "pts_d": 0, "pts_m": 0})
	return m


static func new_decisions() -> Dictionary:
	return {"pushes": {}, "dodges": {}}


func player(id: String):
	for p in players:
		if p.id == id:
			return p
	return null


func alive_players() -> Array:
	var out := []
	for p in players:
		if p.alive:
			out.append(p)
	return out


func zone() -> int:
	return Rules.zone_r(round, br)


func bonus_usable(p: Dictionary) -> bool:
	return p.bonus != 0 and p.bonus_round < round


## Rozstawienie: pole startowe gracza.
func place(id: String, hex: Array) -> void:
	player(id).pos = [hex[0], hex[1]]


## Rozstawia wszystkich bez pozycji (boty i „automatycznie”), jak najdalej od zajętych pól na krawędzi planszy.
func auto_place(rnd: Callable) -> void:
	var taken := []
	for p in players:
		if p.pos != null:
			taken.append(p.pos)
	for p in players:
		if p.pos == null:
			p.pos = Bot.start_choice(self, p, taken, rnd)
			taken.append(p.pos)


## Kałuże działające w tej rundzie (postawione w jednej z 2 poprzednich rund).
func active_puddles() -> Array:
	var out := []
	for p in puddles:
		if p.r0 < round and round - p.r0 <= 2:
			out.append(p)
	return out


func build_input(dec) -> Dictionary:
	var fighters := []
	for p in players:
		if not p.alive:
			continue
		var usable := bonus_usable(p)
		var f := {"id": p.id, "ch": p.ch, "pos": p.pos, "hp": p.hp, "plan": plans.get(p.id, []),
			"sh": usable and p.bonus == 4, "dmgb": usable and p.bonus == 2, "drone": p.drone, "sheep": p.sheep,
			"tm": p.team if teams else null}
		if dec != null and dec.dodges.has(p.id) and dec.dodges[p.id] != null:
			f["dg"] = dec.dodges[p.id]
		fighters.append(f)
	var pushes := {}
	if dec != null:
		for k in dec.pushes:
			pushes[k] = dec.pushes[k]
	return {"round": round, "seed": seed + ":d:" + str(round), "rules": Rules.rules(round, br), "fighters": fighters,
		"pushes": pushes, "puddles": active_puddles()}


func resolve(dec) -> Dictionary:
	return Combat.run(build_input(dec))


func fighter_of(res: Dictionary, id: String):
	for x in res.fighters:
		if x.id == id:
			return x
	return null


## Gracze z Refleksem trafieni w fazie II, którzy jeszcze nie zdecydowali o uniku.
func dodge_candidates(res: Dictionary, dec: Dictionary) -> Array:
	var hit2 := {}
	for e in res.ev:
		if e.k == "hit" and e.get("ph") == 1:
			hit2[e.id] = true
	var out := []
	for p in players:
		if p.alive and bonus_usable(p) and p.bonus == 6 and hit2.has(p.id) and not dec.dodges.has(p.id):
			out.append(p.id)
	return out


## Decyzje do podjęcia przed zapisem rundy: [{kind:"push", by, id, pos, targets}] i [{kind:"dodge", id, from, targets}].
func open_decisions(res: Dictionary, dec: Dictionary) -> Array:
	var out := []
	for pp in res.pend:
		if not dec.pushes.has(pp.by):
			out.append({"kind": "push", "by": pp.by, "id": pp.id, "pos": pp.pos, "targets": Hexes.neighbors(pp.pos, br)})
	for id in dodge_candidates(res, dec):
		var from := dodge_from(id)
		out.append({"kind": "dodge", "id": id, "from": from, "targets": Hexes.neighbors(from, br)})
	return out


## Pole, z którego gracz robi unik: pozycja po planowanych ruchach faz I–II (posPh2 w JS).
func dodge_from(id: String) -> Array:
	var p = player(id)
	var pl: Array = plans.get(id, [])
	return Rules.pos_at(p.pos, pl, mini(2, pl.size()))


## Zapisuje wynik rundy w stanie partii. Zwraca {res, hp_before, rollers, lost, eliminated}.
## rollers – kto zdobył rzut kołem (wyzwalacz postaci); lost – wyzwalacz przepadł, bo gracz ma już bonus.
func apply(res: Dictionary, dec) -> Dictionary:
	var o := {"res": res, "hp_before": {}, "rollers": [], "lost": [], "eliminated": []}
	for p in players:
		o.hp_before[p.id] = p.hp
	# unik zużywa Refleks (w JS w chwili wyboru pola)
	if dec != null:
		for id in dec.dodges:
			var p = player(id)
			if p != null and dec.dodges[id] != null and p.bonus == 6:
				p.bonus = 0
	# rzuty: bonus sprawdzany przed zdjęciem zużytej tarczy / +1 DMG (jak w JS – zdejmowane przy „Następna runda”)
	var had_bonus := {}
	for p in players:
		had_bonus[p.id] = p.bonus != 0
	for x in res.fighters:
		var p = player(x.id)
		p.hp = maxi(0, x.hp)
		p.pos = x.pos.duplicate()
		p.pts_d += x.pts.d
		p.pts_m += x.pts.m
		if x.out or p.hp <= 0:
			if p.alive:
				o.eliminated.append(p.id)
			p.alive = false
		p.sheep = res.sheep[p.id].duplicate() if res.sheep.has(p.id) else null
		p.drone = res.droneOn.get(p.id, 0)
		if bonus_usable(p) and ((p.bonus == 4 and x.shUsed) or (p.bonus == 2 and x.dmgbUsed)):
			p.bonus = 0
	for q in res.pudNew:
		puddles.append(q.duplicate())
	for e in res.ev:
		if e.k != "trig":
			continue
		var p = player(e.id)
		if p == null or not p.alive or o.rollers.has(p.id) or o.lost.has(p.id):
			continue
		if had_bonus[p.id]:
			o.lost.append(p.id)
		else:
			o.rollers.append(p.id)
	return o


## Wynik koła (1–6; 5 = wybór 1–4 – podaj wybraną wartość). Bonus działa od następnej rundy.
func apply_roll(id: String, v: int) -> void:
	var p = player(id)
	if p == null or not p.alive:
		return
	last_rolls[id] = v
	if v == 1:
		p.hp = mini(Rules.max_hp(p.ch), p.hp + 1)
	elif v >= 2 and v <= 6 and v != 5:
		p.bonus = v
		p.bonus_round = round


## Bonus „Dodatkowy ruch”: przesunięcie o 1 pole po rundzie (zużywa bonus).
func can_extra_move(id: String) -> bool:
	var p = player(id)
	return p != null and p.alive and p.bonus == 3 and p.bonus_round < round


func extra_move_targets(id: String) -> Array:
	var p = player(id)
	return Hexes.neighbors(p.pos, br)


func extra_move(id: String, to: Array) -> void:
	var p = player(id)
	p.pos = [to[0], to[1]]
	p.bonus = 0


func next_round() -> void:
	round += 1
	plans.clear()
	last_rolls.clear()


func over() -> bool:
	if round > MAX_ROUNDS:
		return true
	var al := alive_players()
	if teams:
		var ts := {}
		for p in al:
			ts[p.team] = true
		return ts.size() <= 1
	return al.size() <= 1


## Zwycięzca: {"team": "A"} w 2v2, {"id": "p0"} w FFA, {} przy remisie.
func winner() -> Dictionary:
	var al := alive_players()
	if teams:
		var ts := {}
		for p in al:
			ts[p.team] = true
		if ts.size() == 1:
			return {"team": ts.keys()[0]}
		return {}
	if al.size() == 1:
		return {"id": al[0].id}
	return {}


func winner_text() -> String:
	var w := winner()
	if w.has("team"):
		return "Wygrywa " + Rules.TEAM_NAMES.get(w.team, "drużyna " + str(w.team))
	if w.has("id"):
		var p = player(w.id)
		return "Wygrywa " + str(p.name) + " (" + p.ch + ")"
	return "Remis"


func points(id: String) -> int:
	var p = player(id)
	return p.pts_d + p.pts_m
