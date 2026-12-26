## Silnik walki – port 1:1 z src/js/engine/combat.js (Combat.run, Combat.shape, Combat.rng).
## Funkcja czysta: ten sam stan początkowy + plany + ziarno = zawsze identyczny wynik (jak w JS).
## Model danych jak w JS: słowniki i tablice o tych samych kluczach, heks = [q, r].
##
## Wejście run():
## { round, seed, rules:{tb,pnb,zone,br,selfLand,zylR,zyl2},
##   fighters:[{id,ch,pos,hp,plan,sh,dmgb,drone,sheep,dg,tm}], pushes:{id:[q,r]}, puddles:[{k,o,r0,b}] }
## Wynik: { fighters:[{id,ch,pos,hp,log,out,sh,shUsed,dmgb,dmgbUsed,moved,cancel3,drone,pts:{d,m},tm}],
##          ev, pend, sheep:{id:[q,r]}, droneOn:{id:n}, pudNew, pudAll, journal }
## Kolejność rozpatrywania – patrz komentarz na początku combat.js.
class_name Combat

const D := [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]]
const STEPS := ["ruch", "przygotowanie", "unik", "kolizje", "dron", "strzał snajperski", "kij pasterski", "ataki", "kałuże", "szarża Byka", "szarża owcy", "manipulacja", "trucizna", "eliminacje", "anulowanie"]
const M32 := 0xFFFFFFFF


static func _dist(q: int, r: int) -> int:
	return maxi(absi(q), maxi(absi(r), absi(q + r)))


static func _k(q: int, r: int) -> String:
	return str(q) + "," + str(r)


## Math.imul na liczbach 32-bitowych bez znaku (wynik & 0xFFFFFFFF); bez przepełnienia int64.
static func _imul(a: int, b: int) -> int:
	a &= M32
	b &= M32
	return (a * (b & 0xFFFF) + (((a * (b >> 16)) & 0xFFFF) << 16)) & M32


## Kody znaków UTF-16 (jak String.charCodeAt w JS).
static func _utf16(s: String) -> PackedInt32Array:
	var out := PackedInt32Array()
	for i in s.length():
		var c := s.unicode_at(i)
		if c > 0xFFFF:
			c -= 0x10000
			out.append(0xD800 + (c >> 10))
			out.append(0xDC00 + (c & 0x3FF))
		else:
			out.append(c)
	return out


## Generator losowy: FNV-1a z tekstu ziarna + mulberry32. Zwraca Callable dający float w [0, 1).
static func rng(seed: String) -> Callable:
	var h := 2166136261
	for c in _utf16(seed):
		h = _imul(h ^ c, 16777619)
	var state := [h]
	return func() -> float:
		state[0] = (state[0] + 0x6D2B79F5) & M32
		var t: int = state[0]
		t = Combat._imul(t ^ (t >> 15), t | 1)
		t = t ^ ((t + Combat._imul(t ^ (t >> 7), t | 61)) & M32)
		return float((t ^ (t >> 14)) & M32) / 4294967296.0


## Kształt ataku: tablica [q, r, obrażenia] (obrażenia: int albo "»" / "☠" jak w JS).
static func shape(ch: String, p: Array, d: int, ph: int, rules: Dictionary) -> Array:
	var out := []
	var dq: int = D[d][0]
	var dr: int = D[d][1]
	var br: int = rules.get("br", 3)
	var p0: int = p[0]
	var p1: int = p[1]
	if rules.get("tb", false):
		if ch == "Ciotka":
			for k in range(1, 4):
				var q := p0 + dq * k
				var r := p1 + dr * k
				if _dist(q, r) > br:
					break
				out.append([q, r, 2])
			return out
		if ch == "Wiatrak":
			_fan(out, p0, p1, d, br)
			var d1: Array = D[(d + 1) % 6]
			var d5: Array = D[(d + 5) % 6]
			for o in [[2 * dq, 2 * dr], [dq + d1[0], dr + d1[1]], [dq + d5[0], dr + d5[1]]]:
				var q: int = p0 + o[0]
				var r: int = p1 + o[1]
				if _dist(q, r) <= br:
					out.append([q, r, 1])
			return out
		if ch == "Żyleta":
			var zr: int = rules.get("zylR", 9)
			var z2: int = rules.get("zyl2", 2)
			for k in range(1, zr + 1):
				var q := p0 + dq * k
				var r := p1 + dr * k
				if _dist(q, r) > br:
					break
				out.append([q, r, 2 if k <= z2 else 1])
			return out
		if ch == "Długi":
			for k in range(1, 4):
				var q := p0 + dq * k
				var r := p1 + dr * k
				if _dist(q, r) > br:
					break
				out.append([q, r, 1 if k == 1 else 2])
			return out
	if ch == "Wiatrak":
		_fan(out, p0, p1, d, br)
	elif ch == "Długi":
		_line(out, p0, p1, dq, dr, 3, br, -1)
	elif ch == "Żyleta":
		_line(out, p0, p1, dq, dr, 9, br, 2)
	elif ch == "Ciotka":
		_line(out, p0, p1, dq, dr, 3, br, 2 if ph == 0 else 1)
	elif ch == "Byku":
		_line(out, p0, p1, dq, dr, 9, br, "»")
	elif ch == "Sierżant Przemo":
		_line(out, p0, p1, dq, dr, 9, br, 1)
	elif ch == "Truchel":
		var q := p0 + dq
		var r := p1 + dr
		if _dist(q, r) <= br:
			out.append([q, r, "☠"])
	return out


## Wachlarz Wiatraka: środek 2, boki 1 (tylko pola na planszy).
static func _fan(out: Array, p0: int, p1: int, d: int, br: int) -> void:
	for iv in [[d, 2], [(d + 1) % 6, 1], [(d + 5) % 6, 1]]:
		var q: int = p0 + D[iv[0]][0]
		var r: int = p1 + D[iv[0]][1]
		if _dist(q, r) <= br:
			out.append([q, r, iv[1]])


## Linia n pól; dm = -1 oznacza Długiego (1 – 1 – 2).
static func _line(out: Array, p0: int, p1: int, dq: int, dr: int, n: int, br: int, dm) -> void:
	for k in range(1, n + 1):
		var q := p0 + dq * k
		var r := p1 + dr * k
		if _dist(q, r) > br:
			break
		if typeof(dm) == TYPE_INT and dm == -1:
			out.append([q, r, 2 if k == 3 else 1])
		else:
			out.append([q, r, dm])


## Rozpatrzenie rundy (patrz opis na początku pliku). Opcja input.journal=false wyłącza dziennik (szybciej).
static func run(input: Dictionary) -> Dictionary:
	var r := _Run.new()
	return r.go(input)


static func _truthy(v) -> bool:
	if v == null:
		return false
	match typeof(v):
		TYPE_BOOL:
			return v
		TYPE_INT:
			return v != 0
		TYPE_FLOAT:
			return v != 0.0
		TYPE_STRING:
			return v != ""
	return true


## Stan jednego rozpatrywania (metody zamiast domknięć – GDScript kopiuje zmienne przechwycone przez lambdy).
class _Run:
	var R: Dictionary
	var L: Array
	var round_: int
	var pd
	var zone: int
	var br: int
	var tb: bool
	var S := []
	var ev := []
	var pend := []
	var journal := []
	var jr := true
	var SHP := []
	var PU := []
	var pud_new := []
	var rnd: Callable
	var ph := 0
	var step := ""

	func IN(q: int, r: int) -> bool:
		return maxi(absi(q), maxi(absi(r), absi(q + r))) <= br

	func ally(i: int, j: int) -> bool:
		if i == j:
			return false
		var a = S[i].tm
		return a != null and a == S[j].tm

	func trig(id: String, why: String) -> void:
		ev.append({"k": "trig", "id": id, "why": why})

	func sheep_of(i: int):
		for s in SHP:
			if s.o == i and s.alive:
				return s
		return null

	func J(e: Dictionary) -> void:
		if not jr:
			return
		e["ph"] = ph
		e["step"] = step
		journal.append(e)

	func kill_sheep(s: Dictionary, by: int) -> void:
		var first: bool = not s.doomed
		s.doomed = true
		if jr:
			J({"k": "sheep", "id": S[s.o].id, "pos": s.pos.duplicate(), "by": S[by].id if by >= 0 else null, "rule": "owca trafiona – zginie po rozpatrzeniu ataków" if first else "owca trafiona ponownie"})

	## Przeciwnicy (nie sojusznicy, nie wyeliminowani) stojący na polu q,r.
	func at(i: int, q: int, r: int) -> Array:
		var out := []
		for j in S.size():
			var y = S[j]
			if j != i and not ally(i, j) and not y.out and y.pos[0] == q and y.pos[1] == r:
				out.append(j)
		return out

	func use_bonus(x: Dictionary) -> void:
		if x.dmgb:
			x.dmgb = false
			x.dmgbUsed = true

	func move(j: int, to: Array, kind: String, by: int, rule: String) -> void:
		var f: Array = S[j].pos
		S[j].pos = [to[0], to[1]]
		if jr:
			J({"k": kind, "id": S[j].id, "from": f.duplicate(), "to": [to[0], to[1]], "by": S[by].id if by >= 0 else null, "rule": rule})

	## Faza III należy wyłącznie do Długiego – plan[2] innych postaci jest ignorowany.
	func plan_of(i: int):
		if ph == 2 and S[i].ch != "Długi":
			return null
		var pl = L[i].get("plan", [])
		if pl == null or ph >= pl.size():
			return null
		return pl[ph]

	## Obrażenia: tarcza zdejmuje 1 punkt, sojusznicy (2v2) nie ranią się atakami. src = -1: bez sprawcy.
	func dmg(i: int, n: int, w: String, src: int = -1) -> void:
		if src >= 0 and ally(src, i):
			return
		var y: Dictionary = S[i]
		if y.sh and n > 0:
			y.sh = false
			y.shUsed = true
			n -= 1
			y.log.append("F" + str(ph + 1) + ": tarcza blokuje")
			ev.append({"k": "shield", "id": y.id, "ph": ph})
			if jr:
				J({"k": "shield", "id": y.id, "cause": w, "by": S[src].id if src >= 0 else null})
		if n <= 0:
			return
		var app := maxi(0, mini(n, y.hp))
		y.hp -= n
		y.log.append("F" + str(ph + 1) + ": −" + str(n) + " " + w)
		ev.append({"k": "dmg", "id": y.id, "n": n, "w": w, "ph": ph})
		if jr:
			J({"k": "dmg", "id": y.id, "n": n, "cause": w, "by": S[src].id if src >= 0 else null, "hp": y.hp})
		if src >= 0 and src != i and app > 0:
			S[src].pts.d += app

	func bonus_of(a, x: Dictionary) -> int:
		return 1 if ((a != null and Combat._truthy(a.get("bd"))) or x.dmgb) else 0

	func go(I: Dictionary) -> Dictionary:
		R = I.rules
		L = I.fighters
		round_ = I.get("round", 1)
		pd = I.get("pushes", {})
		zone = R.get("zone", 3)
		br = R.get("br", 3)
		tb = Combat._truthy(R.get("tb"))
		jr = I.get("journal", true)
		for x in L:
			var dr = x.get("drone", 0)
			var drone := 0
			if typeof(dr) == TYPE_BOOL:
				drone = 2 if dr else 0
			elif dr != null:
				drone = int(dr)
			var tm = x.get("tm")
			if tm == null or (typeof(tm) == TYPE_STRING and tm == ""):
				tm = null
			S.append({"id": x.id, "ch": x.ch, "pos": [int(x.pos[0]), int(x.pos[1])], "hp": int(x.hp), "log": [], "out": false,
				"sh": Combat._truthy(x.get("sh")), "shUsed": false, "dmgb": Combat._truthy(x.get("dmgb")), "dmgbUsed": false,
				"moved": false, "cancel3": false, "drone": drone, "pts": {"d": 0, "m": 0}, "tm": tm})
		for i in L.size():
			var sp = L[i].get("sheep")
			if typeof(sp) == TYPE_ARRAY:
				SHP.append({"o": i, "pos": [sp[0], sp[1]], "alive": true, "doomed": false, "clash": false})
		var pin = I.get("puddles", [])
		if pin != null:
			for p in pin:
				PU.append(p.duplicate())
		rnd = Combat.rng(str(I.get("seed", "")))
		var n := S.size()

		ph = 0
		while ph < 3:
			# dron: 3 akcje – dwie aktywacje, trzecia akcja to atak
			var drone_atk := []
			var act := []
			for i in n:
				var a = plan_of(i)
				drone_atk.append(not S[i].out and a != null and a.t == "drone" and S[i].drone >= 2)
			for i in n:
				act.append(not S[i].out and not (ph == 2 and S[i].cancel3) and plan_of(i) != null)
			if ph == 2:
				var any_d := false
				for i in n:
					if act[i] and S[i].ch == "Długi":
						any_d = true
				if not any_d:
					break
			ev.append({"k": "phase", "ph": ph})

			# 1 ruch
			step = Combat.STEPS[0]
			var mv := []
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				var res := 0
				if not x.out and a != null and a.t == "move":
					var from: Array = x.pos
					var to: Array = [a.m[0], a.m[1]]
					var chg: bool = to[0] != from[0] or to[1] != from[1]
					var far: bool = x.ch == "Byku" and chg and Combat._dist(to[0] - from[0], to[1] - from[1]) >= 2
					x.pos = to
					if chg or x.ch == "Byku":
						ev.append({"k": "move", "id": x.id, "from": from.duplicate(), "to": to.duplicate(), "ph": ph, "jump": x.ch == "Byku", "far": far, "tele": x.ch == "Truchel", "stay": not chg})
						if jr:
							var kind := "ruch"
							if x.ch == "Byku":
								kind = ("skok daleki" if far else "skok") if chg else "skok w miejscu"
							elif x.ch == "Truchel":
								kind = "teleport"
							J({"k": kind, "id": x.id, "from": from.duplicate(), "to": to.duplicate(), "by": x.id, "rule": "plan gracza"})
					res = 2 if far else (1 if chg else 0)
				mv.append(res)

			# 2 przygotowanie: owca i dron
			step = Combat.STEPS[1]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null:
					continue
				if a.t == "smove":
					var s = sheep_of(i)
					if s != null:
						var f: Array = s.pos
						s.pos = [a.m[0], a.m[1]]
						ev.append({"k": "smove", "id": x.id, "from": f.duplicate(), "to": [a.m[0], a.m[1]], "ph": ph})
						if jr:
							J({"k": "ruch owcy", "id": x.id, "from": f.duplicate(), "to": [a.m[0], a.m[1]], "by": x.id, "rule": "plan gracza"})
				elif a.t == "summon" and sheep_of(i) == null:
					SHP.append({"o": i, "pos": [a.m[0], a.m[1]], "alive": true, "doomed": false, "clash": false})
					ev.append({"k": "summon", "id": x.id, "to": [a.m[0], a.m[1]], "ph": ph})
					if jr:
						J({"k": "przywołanie owcy", "id": x.id, "to": [a.m[0], a.m[1]], "by": x.id, "rule": "plan gracza"})
				elif a.t == "drone" and not drone_atk[i]:
					x.drone += 1
					ev.append({"k": "droneon", "id": x.id, "ph": ph, "n": x.drone})
					if jr:
						J({"k": "aktywacja drona", "id": x.id, "by": x.id, "n": x.drone, "rule": "aktywacja " + str(x.drone) + "/3"})

			# 3 unik (bonus Refleks, faza II)
			step = Combat.STEPS[2]
			if ph == 1:
				for i in n:
					var x: Dictionary = S[i]
					var dg = L[i].get("dg")
					if not x.out and typeof(dg) == TYPE_ARRAY:
						var from: Array = x.pos
						x.pos = [dg[0], dg[1]]
						ev.append({"k": "move", "id": x.id, "from": from.duplicate(), "to": [dg[0], dg[1]], "ph": ph, "dodge": true})
						if jr:
							J({"k": "unik", "id": x.id, "from": from.duplicate(), "to": [dg[0], dg[1]], "by": x.id, "rule": "bonus Refleks"})

			# 4 kolizje: lądowanie Byka albo ścisk
			step = Combat.STEPS[3]
			var G := {}
			for i in n:
				var x: Dictionary = S[i]
				if not x.out:
					var kk := Combat._k(x.pos[0], x.pos[1])
					if G.has(kk):
						G[kk].append(i)
					else:
						G[kk] = [i]
			for g in G.values():
				if g.size() < 2:
					continue
				if ph == 2:
					var some := false
					for i in g:
						if act[i]:
							some = true
					if not some:
						continue
				var fj := []
				for i in g:
					if S[i].ch == "Byku":
						var pa = plan_of(i)
						if mv[i] >= 1 or (pa != null and pa.t == "move"):
							fj.append(i)
				if fj.size() > 0:
					var f0: int = fj[0]
					var others := []
					for i in g:
						if not fj.has(i) and not ally(f0, i):
							others.append(i)
					var lx := bonus_of(plan_of(f0), S[f0])
					for i in others:
						dmg(i, (1 if mv[f0] == 2 else 3) + lx, "lądowanie Byka", f0)
					if others.size() > 0:
						use_bonus(S[f0])
					if tb and Combat._truthy(R.get("selfLand")) and others.size() > 0:
						for i in fj:
							dmg(i, 1, "ścisk")
					if others.size() >= 2:
						S[f0].pts.m += others.size() - 1
				else:
					var t0 = S[g[0]].tm
					var every := true
					for i in g:
						if not (S[i].tm != null and S[i].tm == t0):
							every = false
							break
					if not every:
						for i in g:
							dmg(i, 1, "ścisk")

			# 5 dron: najbliższa postać; remis -> najwięcej HP; dalej losowo z ziarna
			step = Combat.STEPS[4]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if not drone_atk[i] or x.out:
					continue
				var to: Array = [a.m[0], a.m[1]] if a.get("m") != null else x.pos.duplicate()
				var best := []
				var bd := 1000000000
				for j in n:
					var y: Dictionary = S[j]
					if j == i or y.out or ally(i, j):
						continue
					var dd := Combat._dist(y.pos[0] - to[0], y.pos[1] - to[1])
					if dd < bd:
						bd = dd
						best = [j]
					elif dd == bd:
						best.append(j)
				if best.size() > 1:
					var mh := -1000000000
					for j in best:
						mh = maxi(mh, S[j].hp)
					var nb := []
					for j in best:
						if S[j].hp == mh:
							nb.append(j)
					best = nb
				var draw := best.size() > 1
				var tgt := -1
				if best.size() > 0:
					tgt = best[int(floor(rnd.call() * best.size()))] if draw else best[0]
				if draw and jr:
					var among := []
					for j in best:
						among.append(S[j].id)
					J({"k": "losowanie", "id": x.id, "among": among, "pick": S[tgt].id, "rule": "remis celów drona"})
				x.drone = 0
				ev.append({"k": "drone", "id": x.id, "to": to, "target": S[tgt].id if tgt >= 0 else null, "ph": ph})
				if jr:
					J({"k": "atak drona", "id": x.id, "to": to.duplicate(), "by": x.id, "rule": "akcja 3/3"})
				if tgt >= 0:
					ev.append({"k": "hit", "id": S[tgt].id, "ph": ph})
					dmg(tgt, 2 + bonus_of(a, x), "dron", i)
					trig(x.id, "Sierżant Przemo")
					use_bonus(x)

			# 6 strzał snajperski (faza II, po celowaniu w fazie I)
			step = Combat.STEPS[5]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "snipe" or ph != 1:
					continue
				var pl0 = L[i].get("plan", [])
				var a0 = pl0[0] if pl0 != null and pl0.size() > 0 else null
				if a0 == null or a0.t != "aim" or a0.get("d") == null:
					continue
				var dd: Array = Combat.D[a0.d]
				var extra := bonus_of(a, x)
				var from: Array = x.pos.duplicate()
				var cs := []
				var cur: Array = x.pos.duplicate()
				var end = null
				var hs := []
				while true:
					var nq: int = cur[0] + dd[0]
					var nr: int = cur[1] + dd[1]
					if not IN(nq, nr):
						break
					cur = [nq, nr]
					cs.append(cur.duplicate())
					var shp = null
					for z in SHP:
						if z.alive and not ally(i, z.o) and z.pos[0] == nq and z.pos[1] == nr:
							shp = z
							break
					if shp != null:
						kill_sheep(shp, i)
						end = cur.duplicate()
						break
					var t := at(i, nq, nr)
					if t.size() > 0:
						hs = [t[0]]
						end = cur.duplicate()
						break
				ev.append({"k": "atk", "id": x.id, "ch": x.ch, "ph": ph, "from": from, "cells": cs, "end": end if end != null else cur.duplicate(), "hit": hs.size() > 0, "line": true, "bd": extra > 0, "snipe": true})
				for j in hs:
					ev.append({"k": "hit", "id": S[j].id, "ph": ph})
					dmg(j, 3 + extra, "strzał snajperski", i)
				if hs.size() > 0:
					use_bonus(x)

			# 7 kij pasterski
			step = Combat.STEPS[6]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "staff" or x.ch != "Pasterz":
					continue
				var dd: Array = Combat.D[a.d]
				var extra := bonus_of(a, x)
				var cs := []
				var hs := []
				for k in range(1, 3):
					var q: int = x.pos[0] + dd[0] * k
					var r: int = x.pos[1] + dd[1] * k
					if not IN(q, r):
						break
					cs.append([q, r])
					for z in SHP:
						if z.alive and z.o != i and not ally(i, z.o) and z.pos[0] == q and z.pos[1] == r:
							kill_sheep(z, i)
					for j in n:
						var y: Dictionary = S[j]
						if j != i and not ally(i, j) and not y.out and y.pos[0] == q and y.pos[1] == r:
							hs.append(j)
				ev.append({"k": "atk", "id": x.id, "ch": x.ch, "ph": ph, "from": x.pos.duplicate(), "cells": cs, "end": cs[cs.size() - 1].duplicate() if cs.size() > 0 else x.pos.duplicate(), "hit": hs.size() > 0, "line": false, "bd": extra > 0})
				for j in hs:
					if ph == 1:
						ev.append({"k": "hit", "id": S[j].id, "ph": ph})
					dmg(j, 2 + extra, "kij pasterski", i)
				if hs.size() >= 2:
					x.pts.m += hs.size() - 1
				if hs.size() > 0:
					use_bonus(x)

			# 8 zwykłe ataki – po kolei wg kolejności graczy
			step = Combat.STEPS[7]
			var pnd := []
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "atk" or x.ch == "Byku" or x.ch == "Pasterz" or x.ch == "Truchel":
					continue
				var cs := Combat.shape(x.ch, x.pos, a.d, ph, R)
				var extra := bonus_of(a, x)
				var hs := []
				var hit_idx := -1
				var sheep_hit := false
				var end = null
				if cs.size() > 0:
					var ce: Array = cs[0 if x.ch == "Wiatrak" else cs.size() - 1]
					end = [ce[0], ce[1]]
				var first: bool = x.ch == "Żyleta" or x.ch == "Ciotka" or x.ch == "Sierżant Przemo"
				if first:
					for k in cs.size():
						var c: Array = cs[k]
						var shp = null
						for s in SHP:
							if s.alive and not ally(i, s.o) and s.pos[0] == c[0] and s.pos[1] == c[1]:
								shp = s
								break
						if shp != null:
							kill_sheep(shp, i)
							sheep_hit = true
							end = [c[0], c[1]]
							break
						var t := at(i, c[0], c[1])
						if t.size() > 0:
							hs.append([t[0], c[2] + extra])
							end = [c[0], c[1]]
							hit_idx = k
							break
				else:
					for k in cs.size():
						var c: Array = cs[k]
						for j in at(i, c[0], c[1]):
							hs.append([j, c[2] + extra])
							if hit_idx < 0:
								hit_idx = k
					for s in SHP:
						if s.alive and not ally(i, s.o):
							for c in cs:
								if c[0] == s.pos[0] and c[1] == s.pos[1]:
									kill_sheep(s, i)
									sheep_hit = true
									break
				if x.ch == "Wiatrak" and hs.size() >= 2:
					trig(x.id, "Wiatrak")
				if x.ch == "Długi" and cs.size() == 3 and at(i, cs[2][0], cs[2][1]).size() > 0:
					trig(x.id, "Długi")
				if (x.ch == "Żyleta" or x.ch == "Sierżant Przemo") and hit_idx >= 3:
					trig(x.id, x.ch)
				var cells := []
				for c in cs:
					cells.append([c[0], c[1]])
				ev.append({"k": "atk", "id": x.id, "ch": x.ch, "ph": ph, "from": x.pos.duplicate(), "cells": cells, "end": end, "hit": hs.size() > 0 or sheep_hit, "line": x.ch != "Wiatrak", "bd": extra > 0})
				var uniq := {}
				for h in hs:
					uniq[h[0]] = true
				for h in hs:
					if ph == 1:
						ev.append({"k": "hit", "id": S[h[0]].id, "ph": ph})
					dmg(h[0], h[1], "atak " + x.ch, i)
				if hs.size() > 0:
					use_bonus(x)
				if uniq.size() >= 2:
					x.pts.m += uniq.size() - 1
				if ph == 1 and x.ch == "Ciotka" and hs.size() > 0:
					pnd.append({"by": x.id, "t": hs[0][0]})

			# 9 kałuże Truchla
			step = Combat.STEPS[8]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "atk" or x.ch != "Truchel":
					continue
				var nq: int = x.pos[0] + Combat.D[a.d][0]
				var nr: int = x.pos[1] + Combat.D[a.d][1]
				if not IN(nq, nr):
					ev.append({"k": "puddle", "id": x.id, "none": true})
					continue
				var p := {"k": Combat._k(nq, nr), "o": x.id, "r0": round_, "b": bonus_of(a, x)}
				PU.append(p)
				pud_new.append(p)
				use_bonus(x)
				ev.append({"k": "puddle", "id": x.id, "to": [nq, nr], "b": p.b, "ph": ph})
				if jr:
					J({"k": "kałuża", "id": x.id, "to": [nq, nr], "by": x.id, "rule": "plan gracza"})

			# 10 szarża Byka
			step = Combat.STEPS[9]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "atk" or x.ch != "Byku":
					continue
				var dd: Array = Combat.D[a.d]
				var extra := bonus_of(a, x)
				var from: Array = x.pos.duplicate()
				var cur: Array = x.pos.duplicate()
				var hit_cell = null
				var steps := 0
				var sh_cl = null
				var crash := false
				while true:
					var nq: int = cur[0] + dd[0]
					var nr: int = cur[1] + dd[1]
					if not IN(nq, nr):
						break
					if tb and zone < 3 and Combat._dist(cur[0], cur[1]) <= zone and Combat._dist(nq, nr) > zone:
						crash = true
						break
					cur = [nq, nr]
					steps += 1
					sh_cl = null
					for z in SHP:
						if z.alive and z.o != i and not ally(i, z.o) and z.pos[0] == nq and z.pos[1] == nr:
							sh_cl = z
							break
					if sh_cl != null:
						break
					var occ := false
					for j in n:
						var y: Dictionary = S[j]
						if j != i and not ally(i, j) and not y.out and y.pos[0] == nq and y.pos[1] == nr:
							occ = true
							break
					if occ:
						hit_cell = cur.duplicate()
						break
				var victims := []
				if hit_cell != null:
					for j in n:
						var y: Dictionary = S[j]
						if j != i and not ally(i, j) and not y.out and y.pos[0] == hit_cell[0] and y.pos[1] == hit_cell[1]:
							victims.append(j)
				ev.append({"k": "charge", "id": x.id, "from": from, "to": cur.duplicate(), "steps": steps, "hit": victims.size() > 0 or sh_cl != null, "dir": a.d, "bd": extra > 0, "crash": crash})
				x.pos = cur.duplicate()
				if jr:
					var rule := "do krawędzi planszy"
					if crash:
						rule = "zatrzymanie na ścianie strefy"
					elif sh_cl != null:
						rule = "zderzenie z owcą"
					elif hit_cell != null:
						rule = "do pierwszej postaci"
					J({"k": "szarża", "id": x.id, "from": from.duplicate(), "to": cur.duplicate(), "by": x.id, "rule": rule})
				if crash:
					ev.append({"k": "hit", "id": x.id, "ph": ph})
					dmg(i, 1, "ściana strefy")
				if sh_cl != null:
					kill_sheep(sh_cl, i)
					var sa = plan_of(sh_cl.o)
					var po: Dictionary = S[sh_cl.o]
					# owca szarżująca naprzeciw Byka: zderzenie – Byku dostaje obrażenia jej szarży, owca dalej nie biegnie
					if sa != null and sa.t == "atk" and po.ch == "Pasterz" and sa.d == (a.d + 3) % 6:
						sh_cl.clash = true
						var sx := bonus_of(sa, po)
						ev.append({"k": "hit", "id": x.id, "ph": ph})
						dmg(i, 2 + sx, "zderzenie z owcą", sh_cl.o)
						use_bonus(po)
				if victims.size() > 0:
					trig(x.id, "Byku")
					use_bonus(x)
					for j in victims:
						if ph == 1:
							ev.append({"k": "hit", "id": S[j].id, "ph": ph})
						dmg(j, 1 + extra, "szarża Byka", i)
					if victims.size() >= 2:
						x.pts.m += victims.size() - 1
					var nq: int = hit_cell[0] + dd[0]
					var nr: int = hit_cell[1] + dd[1]
					var moved := []
					if IN(nq, nr):
						for j in victims:
							var f: Array = S[j].pos.duplicate()
							move(j, [nq, nr], "odrzut", i, "szarża Byka")
							S[j].moved = true
							ev.append({"k": "knock", "id": S[j].id, "from": f, "to": [nq, nr], "ph": ph})
							moved.append(j)
					elif jr:
						J({"k": "brak odrzutu", "id": x.id, "by": x.id, "rule": "za trafionym jest krawędź planszy"})
					if moved.size() > 0:
						var g := []
						for j in n:
							if not S[j].out and S[j].pos[0] == nq and S[j].pos[1] == nr:
								g.append(j)
						if g.size() > 1:
							for j in g:
								dmg(j, 1, "kolizja po odrzuceniu")

			# 11 szarża owcy
			step = Combat.STEPS[10]
			for i in n:
				var x: Dictionary = S[i]
				var a = plan_of(i)
				if x.out or a == null or a.t != "atk" or x.ch != "Pasterz":
					continue
				var s = sheep_of(i)
				if s == null:
					ev.append({"k": "scharge", "id": x.id, "none": true})
					continue
				if s.clash:
					continue
				var dd: Array = Combat.D[a.d]
				var extra := bonus_of(a, x)
				var from: Array = s.pos.duplicate()
				var cur: Array = s.pos.duplicate()
				var victims := []
				var steps := 0
				var pnb := Combat._truthy(R.get("pnb"))
				while true:
					var nq: int = cur[0] + dd[0]
					var nr: int = cur[1] + dd[1]
					if not IN(nq, nr):
						break
					var vs := at(i, nq, nr)
					if vs.size() > 0:
						if pnb:
							victims.append_array(vs)
						else:
							victims = vs
							break
					cur = [nq, nr]
					steps += 1
				s.pos = cur.duplicate()
				ev.append({"k": "scharge", "id": x.id, "from": from, "to": cur.duplicate(), "steps": steps, "hit": victims.size() > 0, "dir": a.d})
				if jr:
					J({"k": "szarża owcy", "id": x.id, "from": from.duplicate(), "to": cur.duplicate(), "by": x.id, "rule": "owca przebiega przez postacie" if pnb else "owca zatrzymuje się na pierwszej postaci"})
				if victims.size() > 0:
					trig(x.id, "Pasterz")
					use_bonus(x)
					for j in victims:
						if ph == 1:
							ev.append({"k": "hit", "id": S[j].id, "ph": ph})
						dmg(j, 2 + extra, "szarża owcy", i)
					if victims.size() >= 2:
						x.pts.m += victims.size() - 1

			# 12 manipulacja: Ciotka przesuwa trafioną postać (pole wybiera gracz po rozpatrzeniu)
			step = Combat.STEPS[11]
			for p in pnd:
				var t: Dictionary = S[p.t]
				var dest = null
				if pd != null and pd.has(p.by):
					dest = pd[p.by]
				t.moved = true
				var by := -1
				for j in n:
					if S[j].id == p.by:
						by = j
						break
				if typeof(dest) == TYPE_ARRAY:
					var from: Array = t.pos.duplicate()
					move(p.t, dest, "przesunięcie", by, "manipulacja Ciotki")
					ev.append({"k": "push", "id": t.id, "from": from, "to": [dest[0], dest[1]]})
					var g := []
					for j in n:
						if not S[j].out and S[j].pos[0] == dest[0] and S[j].pos[1] == dest[1]:
							g.append(j)
					if g.size() > 1:
						trig(p.by, "Ciotka")
						for j in g:
							dmg(j, 1, "kolizja po przesunięciu")
					elif Combat._dist(dest[0], dest[1]) > zone:
						trig(p.by, "Ciotka")
				else:
					pend.append({"by": p.by, "id": t.id, "pos": t.pos.duplicate()})
					ev.append({"k": "pending", "id": t.id, "pos": t.pos.duplicate()})
					if jr:
						J({"k": "czeka na przesunięcie", "id": t.id, "by": p.by, "rule": "gracz Ciotki wybiera pole"})

			# 13 trucizna z kałuż
			step = Combat.STEPS[12]
			var poisoners := {}
			for p in PU:
				var oi := -1
				for j in n:
					if S[j].id == p.o:
						oi = j
						break
				for j in n:
					var y: Dictionary = S[j]
					if y.out or y.id == p.o or Combat._k(y.pos[0], y.pos[1]) != p.k or (oi >= 0 and ally(oi, j)):
						continue
					dmg(j, (2 if Combat._truthy(p.b) else 1) + (1 if tb else 0), "trucizna", oi)
					poisoners[p.o] = true
			for o in poisoners.keys():
				trig(o, "Truchel")

			# 14 eliminacje
			step = Combat.STEPS[13]
			for s in SHP:
				if s.alive and s.doomed:
					s.alive = false
					ev.append({"k": "sheephit", "id": S[s.o].id, "pos": s.pos.duplicate()})
					if jr:
						J({"k": "śmierć owcy", "id": S[s.o].id, "pos": s.pos.duplicate(), "rule": "owca trafiona w tej fazie"})
			for x in S:
				if not x.out and x.hp <= 0:
					x.out = true
					ev.append({"k": "out", "id": x.id})
					if jr:
						J({"k": "eliminacja", "id": x.id, "hp": x.hp, "rule": "HP ≤ 0 na koniec fazy"})
			# owca znika razem z wyeliminowanym Pasterzem
			for s in SHP:
				if s.alive and S[s.o].out:
					s.alive = false
					ev.append({"k": "sheephit", "id": S[s.o].id, "pos": s.pos.duplicate()})
					if jr:
						J({"k": "śmierć owcy", "id": S[s.o].id, "pos": s.pos.duplicate(), "rule": "Pasterz wyeliminowany"})

			# 15 anulowanie fazy III Długiego po przesunięciu
			step = Combat.STEPS[14]
			if ph == 1:
				for i in n:
					var x: Dictionary = S[i]
					var pl = L[i].get("plan", [])
					if x.ch == "Długi" and x.moved and not x.out and pl != null and pl.size() > 2 and pl[2] != null:
						x.cancel3 = true
						ev.append({"k": "cancel", "id": x.id})
						if jr:
							J({"k": "anulowana faza III", "id": x.id, "rule": "Długi przesunięty w fazie II"})
			ph += 1

		# koniec rundy: strefa
		ph = 3
		step = "strefa"
		for x in S:
			if x.out or Combat._dist(x.pos[0], x.pos[1]) <= zone:
				continue
			if x.sh:
				x.sh = false
				x.shUsed = true
				x.log.append("strefa: tarcza blokuje")
				ev.append({"k": "shield", "id": x.id})
				if jr:
					J({"k": "shield", "id": x.id, "cause": "strefa", "by": null})
				continue
			x.hp -= 1
			x.log.append("strefa: −1")
			ev.append({"k": "dmg", "id": x.id, "n": 1, "w": "strefa", "ph": 3})
			if jr:
				J({"k": "dmg", "id": x.id, "n": 1, "cause": "strefa", "by": null, "hp": x.hp})
			if x.hp <= 0:
				x.out = true
				ev.append({"k": "out", "id": x.id})
				if jr:
					J({"k": "eliminacja", "id": x.id, "hp": x.hp, "rule": "HP ≤ 0 po strefie"})
		for s in SHP:
			if S[s.o].out:
				s.alive = false
		var sheep := {}
		for s in SHP:
			if s.alive:
				sheep[S[s.o].id] = s.pos.duplicate()
		var drone_on := {}
		for x in S:
			if x.drone and not x.out:
				drone_on[x.id] = x.drone
		return {"fighters": S, "ev": ev, "pend": pend, "sheep": sheep, "droneOn": drone_on, "pudNew": pud_new, "pudAll": PU, "journal": journal}
