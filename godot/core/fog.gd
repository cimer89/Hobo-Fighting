## Tryb „Mgła” – logika widoczności (docs/TRYB_MGLA.md). Czyste dane, funkcje statyczne.
## Nie zmienia walki: czyta wynik Combat.run (res.ev, res.fighters, res.sheep) i mówi, co widz widzi.
##
## Klucze widocznych obiektów: id gracza ("p0"), owca "sheep:<id Pasterza>", dron "drone:<id Przemo>" (tylko w chwili ataku).
## viewer_ids = gracze, których widz widzi zawsze (on sam + drużyna – Fog.viewers(match, id)); wspólny ekran hotseat = [].
##
## API:
##   Fog.viewers(match, id) -> [id, partnerzy z drużyny]
##   Fog.timeline(res, match_before, viewer_ids) -> [{i, k, ph, mode, units, cells, revealed, hidden}] – po jednym wpisie na zdarzenie res.ev
##   Fog.visible_after_round(res, viewer_ids) -> {klucz: pozycja} – kogo widać w planowaniu następnej rundy
##   Fog.visible_start(match, viewer_ids) -> {klucz: pozycja} – planowanie 1. rundy (tylko swoi)
##   Fog.planning_view(match, last_res, viewer_ids) -> {klucz: pozycja} – widok planowania (start albo po rundzie)
##   Pamięć botów: Fog.new_memory(), Fog.observe(memory, res, match_before, viewer_ids, round), Fog.known_for_bot(memory, match, viewer_ids)
class_name Fog

# ---------------------------------------------------------------------------
# Rozstrzygnięcia przypadków brzegowych (TRYB_MGLA.md „Domyślne rozstrzygnięcia”) – zmieniaj tutaj.
# ---------------------------------------------------------------------------
## Ruch wymuszony (odrzut Byka, przesunięcie Ciotki) NIE chowa postaci – widać ją na nowym polu.
const FORCED_MOVE_HIDES := false
## Unik z Refleksu NIE chowa (traktowany jak ruch wymuszony).
const DODGE_HIDES := false
## Skok Byka w miejscu (zdarzenie move ze stay) nie jest „ruchem, który chowa”.
const STAY_HIDES := false
## Pole docelowe odrzutu / przesunięcia też jest ujawniane (kto tam stoi, jest widoczny – kolizja).
const REVEAL_FORCED_DEST := true
## Szarża owcy ujawnia owcę i pola, ale nie Pasterza.
const SHEEP_CHARGE_REVEALS_OWNER := false
## Atak drona ujawnia drona i pole, ale nie Przemo.
const DRONE_REVEALS_OWNER := false
## Dron leci do celu (najbliższej postaci) – pole trafionego też jest ujawniane.
const DRONE_REVEALS_TARGET := true
## Kałuża poza planszą (atak Truchla w krawędź) – Truchel i tak się ujawnia (wykonał atak).
const PUDDLE_NONE_REVEALS := true
## Kałuże są jawne (postawione na ujawnionym polu), więc obrażenia od trucizny ujawniają trafionego na polu kałuży.
const POISON_REVEALS := true
## Lądowanie Byka na kimś (obrażenia „lądowanie Byka”) to ruch, nie atak – nie ujawnia.
const LANDING_REVEALS := false
## Przywołanie owcy nie ujawnia owcy (to nie atak).
const SUMMON_REVEALS := false
## Trafieni widoczni tylko w trakcie odtwarzania, nie w planowaniu.
const HIT_SEEN_IN_PLANNING := false
## Linie szarż / strzału snajperskiego: false = pola tak jak w zdarzeniu (droga do miejsca zatrzymania, jak błysk w animacji);
## true = ujawnij całą linię do krawędzi planszy.
const EXTEND_LINES_TO_EDGE := false

## Tryby pokazania zdarzenia w odtwarzaniu.
const SHOW := "show"      # animuj normalnie na planszy
const HUD := "hud"        # tylko zmiana na pasku HUD (HP, eliminacja) – bez pozycji
const VANISH := "vanish"  # widoczna postać/owca znika (własny ruch) – zgaś ją na polu `from`, nie pokazuj celu
const SKIP := "skip"      # nic nie pokazuj (ruch niewidocznej postaci, przywołanie cudzej owcy, …)

## Pamięć botów: waga pól poza strefą w rozkładzie zgadywanych pozycji.
const ZONE_OUTSIDE_W := 0.25


## Gracze, których `id` widzi zawsze: on sam + partnerzy z drużyny (2v2).
static func viewers(m, id: String) -> Array:
	var out := [id]
	var me = null
	for p in m.players:
		if p.id == id:
			me = p
	if me != null and m.teams and me.team != null:
		for p in m.players:
			if p.id != id and p.team == me.team:
				out.append(p.id)
	return out


static func sheep_key(id: String) -> String:
	return "sheep:" + id


static func drone_key(id: String) -> String:
	return "drone:" + id


## Właściciel klucza ("sheep:p2" -> "p2").
static func owner_of(k: String) -> String:
	var i := k.find(":")
	return k.substr(i + 1) if i >= 0 else k


# ---------------------------------------------------------------------------
# Odtwarzanie rundy
# ---------------------------------------------------------------------------

## Dla każdego zdarzenia res.ev: co widz widzi po tym zdarzeniu.
##   mode     – SHOW / HUD / VANISH / SKIP
##   units    – {klucz: [q,r]} widoczne teraz (postacie, owce, dron w chwili ataku; eliminowany – jeszcze w swoim zdarzeniu `out`)
##   cells    – pola ujawnione błyskiem tego zdarzenia
##   revealed – klucze, które w tym zdarzeniu stały się widoczne; hidden – które zniknęły
##   ph       – faza (0–2, 3 = strefa na koniec rundy)
## match_before = Match przed apply() albo wejście Combat.run ({fighters:[…]}) albo {players:[…]}.
static func timeline(res: Dictionary, match_before, viewer_ids: Array) -> Array:
	return _walk(res, match_before, viewer_ids).tl


## Kogo widz zobaczy w planowaniu następnej rundy: swoi + ci, którzy zaatakowali i potem nie wykonali własnego ruchu.
## Pozycje = stan po rundzie (res.fighters, res.sheep). Owca: "sheep:<id>" – po szarży, jeśli potem się nie ruszyła.
static func visible_after_round(res: Dictionary, viewer_ids: Array) -> Dictionary:
	var w := _walk(res, null, viewer_ids)
	var out := {}
	for x in res.fighters:
		if x.out:
			continue
		if viewer_ids.has(x.id) or w.atk.has(x.id) or (HIT_SEEN_IN_PLANNING and w.hit.has(x.id)):
			out[x.id] = [x.pos[0], x.pos[1]]
	var sh: Dictionary = res.get("sheep", {})
	for oid in sh:
		var k := sheep_key(oid)
		if viewer_ids.has(oid) or w.atk.has(k) or (HIT_SEEN_IN_PLANNING and w.hit.has(k)):
			out[k] = [sh[oid][0], sh[oid][1]]
	return out


## Planowanie 1. rundy (po rozstawieniu): każdy widzi tylko swoich.
static func visible_start(m, viewer_ids: Array) -> Dictionary:
	var out := {}
	for p in m.players:
		if p.alive and viewer_ids.has(p.id) and p.pos != null:
			out[p.id] = [p.pos[0], p.pos[1]]
			if p.get("sheep") != null:
				out[sheep_key(p.id)] = [p.sheep[0], p.sheep[1]]
	return out


## Widok planowania: last_res = wynik poprzedniej rundy (null w 1. rundzie). Swoi zawsze z bieżącego stanu partii.
static func planning_view(m, last_res, viewer_ids: Array) -> Dictionary:
	var out := visible_start(m, viewer_ids)
	if last_res == null:
		return out
	var v := visible_after_round(last_res, viewer_ids)
	for k in v:
		if viewer_ids.has(owner_of(k)):
			continue
		var p = _player(m, owner_of(k))
		if p != null and p.alive:
			out[k] = v[k]
	return out


# ---------------------------------------------------------------------------
# Rdzeń: przejście po zdarzeniach
# ---------------------------------------------------------------------------

static func _player(m, id: String):
	for p in m.players:
		if p.id == id:
			return p
	return null


static func _start_list(mb) -> Array:
	if mb == null:
		return []
	if mb is Object:
		return mb.players
	if mb.has("fighters"):
		return mb.fighters
	if mb.has("players"):
		return mb.players
	return []


static func _line(from: Array, d: int, steps: int, br: int) -> Array:
	var out := []
	var c := from
	var k := 0
	while true:
		if not EXTEND_LINES_TO_EDGE and k >= steps:
			break
		c = Hexes.add(c, Hexes.DIRS[d])
		if br >= 0 and Hexes.len(c) > br:
			break
		if br < 0 and k >= steps:
			break
		out.append(c)
		k += 1
	return out


static func _walk(res: Dictionary, mb, viewer_ids: Array) -> Dictionary:
	var st := {"pos": {}, "sheep": {}, "dead": {}, "atk": {}, "hit": {}, "mine": {}, "br": -1}
	for id in viewer_ids:
		st.mine[id] = true
		st.mine[sheep_key(id)] = true
	for p in _start_list(mb):
		if p.get("alive", true) == false or p.get("pos") == null:
			continue
		st.pos[p.id] = [p.pos[0], p.pos[1]]
		if p.get("sheep") != null and typeof(p.sheep) == TYPE_ARRAY:
			st.sheep[p.id] = [p.sheep[0], p.sheep[1]]
	if mb != null:
		if mb is Object:
			st.br = mb.br
		elif mb.has("rules"):
			st.br = mb.rules.br
		elif mb.has("br"):
			st.br = mb.br
	var tl := []
	var ph := 0
	var zone_stage := false
	var before := _visible(st, {})
	for i in res.ev.size():
		var e: Dictionary = res.ev[i]
		var k: String = e.k
		var tr := {}           # obiekty widoczne tylko w tym zdarzeniu (dron, eliminowany)
		var cells := []
		var mode := SHOW
		var id: String = str(e.get("id", ""))
		if k == "phase":
			ph = e.ph
			st.hit.clear()
		elif not zone_stage and ((k == "dmg" and e.get("ph") == 3) or (k == "shield" and not e.has("ph"))):
			zone_stage = true
			ph = 3
			st.hit.clear()
		match k:
			"phase":
				mode = SHOW
			"move":
				var was := _vis(st, id)
				var own: bool = not e.get("dodge", false)
				var hides: bool = (own and not (e.get("stay", false) and not STAY_HIDES)) or (not own and DODGE_HIDES)
				st.pos[id] = [e.to[0], e.to[1]]
				if hides:
					st.atk.erase(id)
					st.hit.erase(id)
				mode = _move_mode(st, id, was)
			"smove":
				var sk := sheep_key(id)
				var was := _vis(st, sk)
				st.sheep[id] = [e.to[0], e.to[1]]
				st.atk.erase(sk)
				st.hit.erase(sk)
				mode = _move_mode(st, sk, was)
			"summon":
				st.sheep[id] = [e.to[0], e.to[1]]
				if SUMMON_REVEALS:
					st.hit[sheep_key(id)] = true
					cells = [[e.to[0], e.to[1]]]
				mode = SHOW if _vis(st, sheep_key(id)) else SKIP
			"droneon":
				mode = SHOW if st.mine.has(id) else SKIP
			"drone":
				tr[drone_key(id)] = [e.to[0], e.to[1]]
				cells = [[e.to[0], e.to[1]]]
				var tg = e.get("target")
				if DRONE_REVEALS_TARGET and tg != null and st.pos.has(tg) and not Hexes.eq(st.pos[tg], e.to):
					cells.append(st.pos[tg].duplicate())
				if DRONE_REVEALS_OWNER:
					st.atk[id] = true
				_reveal(st, cells)
			"atk":
				st.atk[id] = true
				for c in e.cells:
					cells.append([c[0], c[1]])
				if EXTEND_LINES_TO_EDGE and e.get("snipe", false) and e.cells.size() > 0:
					var d := Hexes.dir_index(e.from, e.cells[0])
					if d >= 0:
						cells = _line(e.from, d, 99, st.br)
				_reveal(st, cells)
			"charge":
				st.atk[id] = true
				var d: int = e.get("dir", -1)
				if d >= 0:
					cells = _line(e.from, d, e.steps, st.br)
				_reveal(st, cells)
				st.pos[id] = [e.to[0], e.to[1]]
			"scharge":
				if e.get("none", false):
					mode = SKIP
				else:
					var sk := sheep_key(id)
					st.atk[sk] = true
					if SHEEP_CHARGE_REVEALS_OWNER:
						st.atk[id] = true
					st.sheep[id] = [e.from[0], e.from[1]]
					cells = _line(e.from, e.dir, e.steps, st.br)
					_reveal(st, cells)
					st.sheep[id] = [e.to[0], e.to[1]]
			"puddle":
				if e.get("none", false):
					if PUDDLE_NONE_REVEALS:
						st.atk[id] = true
					mode = SHOW if _vis(st, id) else SKIP
				else:
					st.atk[id] = true
					cells = [[e.to[0], e.to[1]]]
					_reveal(st, cells)
			"knock", "push":
				var was := _vis(st, id)
				st.pos[id] = [e.to[0], e.to[1]]
				if FORCED_MOVE_HIDES:
					st.atk.erase(id)
					st.hit.erase(id)
				if REVEAL_FORCED_DEST:
					cells = [[e.to[0], e.to[1]]]
					_reveal(st, cells)
				mode = _move_mode(st, id, was)
			"dmg", "shield":
				var w: String = str(e.get("w", ""))
				if st.pos.has(id) and ((w == "trucizna" and POISON_REVEALS) or (w == "lądowanie Byka" and LANDING_REVEALS)):
					cells = [st.pos[id].duplicate()]
					_reveal(st, cells)
				mode = SHOW if _vis(st, id) else HUD
			"hit", "pending":
				mode = SHOW if _vis(st, id) else SKIP
			"sheephit":
				var sk := sheep_key(id)
				var was := _vis(st, sk)
				if was:
					tr[sk] = st.sheep[id].duplicate() if st.sheep.has(id) else [e.pos[0], e.pos[1]]
				st.sheep.erase(id)
				st.atk.erase(sk)
				st.hit.erase(sk)
				mode = SHOW if was else SKIP
			"out":
				var was := _vis(st, id)
				if was and st.pos.has(id):
					tr[id] = st.pos[id].duplicate()
				st.dead[id] = true
				st.atk.erase(id)
				st.hit.erase(id)
				mode = SHOW if was else HUD
			"trig":
				mode = HUD
			_:
				mode = SHOW if (id != "" and _vis(st, id)) else HUD
		var now := _visible(st, tr)
		var rev := []
		var hid := []
		for kk in now:
			if not before.has(kk):
				rev.append(kk)
		for kk in before:
			if not now.has(kk) and not tr.has(kk):
				hid.append(kk)
		tl.append({"i": i, "k": k, "ph": ph, "mode": mode, "units": now, "cells": cells, "revealed": rev, "hidden": hid})
		before = now.duplicate()
		# po zdarzeniu `out`/`sheephit` obiekt jest jeszcze w units (animacja), w kolejnym już nie
		for kk in tr:
			before.erase(kk)
	return {"tl": tl, "atk": st.atk, "hit": st.hit, "st": st}


static func _move_mode(st: Dictionary, k: String, was: bool) -> String:
	var now := _vis(st, k)
	if now:
		return SHOW
	if was:
		return VANISH
	return SKIP


static func _exists(st: Dictionary, k: String) -> bool:
	if k.begins_with("sheep:"):
		var o := owner_of(k)
		return st.sheep.has(o) and not st.dead.has(o)
	return not st.dead.has(k)


static func _vis(st: Dictionary, k: String) -> bool:
	if not _exists(st, k):
		return false
	return st.mine.has(k) or st.atk.has(k) or st.hit.has(k)


## Wszyscy stojący na ujawnionych polach (postacie i owce) są w tej chwili widoczni.
static func _reveal(st: Dictionary, cells: Array) -> void:
	if cells.is_empty():
		return
	var ks := {}
	for c in cells:
		ks[Hexes.key(c)] = true
	for id in st.pos:
		if not st.dead.has(id) and ks.has(Hexes.key(st.pos[id])):
			st.hit[id] = true
	for o in st.sheep:
		if not st.dead.has(o) and ks.has(Hexes.key(st.sheep[o])):
			st.hit[sheep_key(o)] = true


static func _visible(st: Dictionary, tr: Dictionary) -> Dictionary:
	var out := {}
	for id in st.pos:
		if _vis(st, id):
			out[id] = st.pos[id].duplicate()
	for o in st.sheep:
		var k := sheep_key(o)
		if _vis(st, k):
			out[k] = st.sheep[o].duplicate()
	for k in tr:
		out[k] = tr[k].duplicate()
	return out


# ---------------------------------------------------------------------------
# Pamięć botów
# ---------------------------------------------------------------------------
## memory = {"seen": {klucz: {pos, round, ph, exact, steps_left}}}
##   exact = true – pozycja pewna na koniec rundy `round` (widoczny w planowaniu);
##   exact = false – widziany w trakcie rundy (faza ph), potem zniknął: zdążył zrobić jeszcze `steps_left` ruchów.

static func new_memory() -> Dictionary:
	return {"seen": {}}


## Aktualizuje pamięć po rundzie `round` (wywołaj z wynikiem rundy i stanem partii sprzed apply()).
static func observe(memory: Dictionary, res: Dictionary, match_before, viewer_ids: Array, round: int) -> void:
	var seen: Dictionary = memory.seen
	var chs := {}
	for p in _start_list(match_before):
		chs[p.id] = p.ch
	var tl := timeline(res, match_before, viewer_ids)
	for t in tl:
		if t.mode == SKIP:
			continue
		for k in t.units:
			if k.begins_with("drone:") or viewer_ids.has(owner_of(k)):
				continue
			var ph: int = mini(t.ph, 2)
			var left := maxi(1, Rules.phases(chs.get(owner_of(k), "")) - ph)
			seen[k] = {"pos": t.units[k].duplicate(), "round": round, "ph": ph, "exact": false, "steps_left": left}
		if t.k == "sheephit" and t.mode == SHOW:
			seen.erase(sheep_key(res.ev[t.i].id))
	var vis := visible_after_round(res, viewer_ids)
	for k in vis:
		if viewer_ids.has(owner_of(k)):
			continue
		seen[k] = {"pos": vis[k].duplicate(), "round": round, "ph": 2, "exact": true, "steps_left": 0}
	# eliminacje są jawne (HUD)
	for x in res.fighters:
		if x.out:
			seen.erase(x.id)
			seen.erase(sheep_key(x.id))


## Wiedza bota o przeciwnikach na planowanie bieżącej rundy (m.round). Czyta z partii tylko dane jawne:
## kto żyje, postać, HP, drużyna, promień planszy, strefa. Pozycji przeciwników NIE czyta.
## Wynik: {id: {pos (ostatnio widziana albo null), exact (pewna teraz), age (rundy od obserwacji), steps (ile ruchów mógł zrobić),
##              cells: [[hex, waga], …] (rozkład, suma 1), sheep (pewna pozycja owcy albo null)}}
static func known_for_bot(memory: Dictionary, m, viewer_ids: Array) -> Dictionary:
	var out := {}
	var br: int = m.br
	var z: int = Rules.zone_r(m.round, br)
	var seen: Dictionary = memory.get("seen", {})
	for p in m.players:
		if not p.alive or viewer_ids.has(p.id):
			continue
		if m.teams and not viewer_ids.is_empty():
			var mine = _player(m, viewer_ids[0])
			if mine != null and mine.team != null and p.team == mine.team:
				continue
		var phs := Rules.phases(p.ch)
		var e = seen.get(p.id)
		var starts := []
		var steps := 0
		var age := 99
		var exact := false
		var last = null
		if e != null:
			last = e.pos
			age = m.round - 1 - int(e.round)
			steps = int(e.steps_left) + maxi(0, age) * phs
			exact = steps == 0
			starts = [e.pos]
		else:
			# nigdy niewidziany: start na krawędzi planszy, potem (round-1) rund ruchów
			for h in Hexes.board(br):
				if Hexes.len(h) == br:
					starts.append(h)
			steps = (m.round - 1) * phs
		var reach := steps * (2 if p.ch == "Byku" else 1)
		if p.ch == "Truchel" and steps > 0:
			reach = 99
		var cells := []
		var tot := 0.0
		for h in Hexes.board(br):
			var ok := false
			for s in starts:
				if Hexes.dist(s, h) <= reach:
					ok = true
					break
			if not ok:
				continue
			var w := 1.0 if (Hexes.len(h) <= z or exact) else ZONE_OUTSIDE_W
			cells.append([h, w])
			tot += w
		for c in cells:
			c[1] = c[1] / tot
		var sh = null
		var se = seen.get(sheep_key(p.id))
		if se != null and se.exact and int(se.round) == m.round - 1:
			sh = se.pos.duplicate()
		out[p.id] = {"pos": last, "exact": exact, "age": age, "steps": steps, "cells": cells, "sheep": sh}
	return out
