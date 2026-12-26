## Zasady wokół silnika (tryb klasyczny): postacie, strefa, fazy, dozwolone akcje i pola, opisy.
## Odpowiednik GameRules.cs; tam gdzie się różnią – zgodnie z aktualnym JS (actDefs, actTxt, planTap, zoneR).
class_name Rules

const MAX_HP := 5

## Dane postaci: nazwa, krótka nazwa, rola, kolor, statystyki [atak, zasięg, wytrzymałość], opis (characters/data.js).
const CHARS := {
	"Wiatrak": {"name": "Wiatrak", "short": "Wiatrak", "role": "Obszar", "color": "#3b6fd4", "stats": [4, 1, 2],
		"desc": "Wachlarz 3 pól: środek 2 DMG, boki po 1 DMG."},
	"Długi": {"name": "Długi", "short": "Długi", "role": "Zasięg · 3 fazy", "color": "#6b8f3e", "stats": [3, 3, 2],
		"desc": "Linia 3 pól: 1 – 1 – 2 DMG. Ma 3 fazy w rundzie (anulowana, gdy ktoś go przesunie)."},
	"Żyleta": {"name": "Żyleta", "short": "Żyleta", "role": "Snajperka", "color": "#e0a81c", "stats": [3, 5, 2],
		"desc": "Linia do końca planszy, trafia pierwszą postać, 2 DMG."},
	"Byku": {"name": "Byku", "short": "Byku", "role": "Szarża", "color": "#e07a1a", "stats": [5, 2, 4],
		"desc": "Skok o 1 pole albo w miejscu: lądowanie na przeciwniku = 3 DMG (także gdy ktoś wejdzie na pole Byka). Dalszy skok (o 2 pola) = 1 DMG. Szarża (faza II): na wprost do pierwszej postaci, 1 DMG i odrzucenie o 1 pole."},
	"Ciotka": {"name": "Ciotka", "short": "Ciotka", "role": "Kontrola", "color": "#8a4fc7", "stats": [2, 3, 2],
		"desc": "Linia 3 pól. Faza I: 2 DMG. Faza II: 1 DMG + przesunięcie o 1."},
	"Pasterz": {"name": "Pasterz", "short": "Pasterz", "role": "Przywoływacz", "color": "#c8a26b", "stats": [1, 4, 3],
		"desc": "Owca (1 HP): przywołaj, poruszaj, szarżuj nią (2 DMG). Osłania przed strzałami. Jedna owca na planszy."},
	"Truchel": {"name": "Truchel", "short": "Truchel", "role": "Trucizna", "color": "#19b5a5", "stats": [2, 1, 5],
		"desc": "Teleport na dowolne pole. Zamiast ataku tworzy kałużę trucizny (3 rundy, obrażenia na koniec każdej fazy)."},
	"Sierżant Przemo": {"name": "Sierżant Przemo", "short": "Przemo", "role": "Wsparcie", "color": "#d9544f", "stats": [2, 5, 2],
		"desc": "Pistolet 1 DMG (jak Żyleta). Dron: 3 akcje – dwie aktywacje (można na raty, w różnych fazach i rundach), trzecia akcja wysyła drona: 2 DMG najbliższej postaci."},
}
const CHAR_ORDER := ["Wiatrak", "Długi", "Żyleta", "Byku", "Ciotka", "Pasterz", "Truchel", "Sierżant Przemo"]
const TEAM_COLORS := {"A": "#e5484d", "B": "#3e8ef7"}
const TEAM_NAMES := {"A": "Drużyna A", "B": "Drużyna B"}
const PHASE_NAMES := ["I", "II", "III"]
## Koło bonusów: 1 +1 HP, 2 +1 DMG, 3 dodatkowy ruch, 4 tarcza, 5 wybór 1–4, 6 Refleks.
const BONUS_NAMES := ["", "+1 HP", "+1 DMG", "Dodatkowy ruch", "Tarcza", "Wybór 1–4", "Refleks"]


static func max_hp(_ch: String) -> int:
	return MAX_HP


static func short_name(ch: String) -> String:
	return "Przemo" if ch == "Sierżant Przemo" else ch


static func phases(ch: String) -> int:
	return 3 if ch == "Długi" else 2


## Plansza: 2 graczy (bez drużyn) – promień 2, inaczej 3 (board/small_board.js).
static func board_radius(players: int, teams: bool) -> int:
	return 2 if players == 2 and not teams else 3


## Promień strefy (−1 HP poza strefą na koniec rundy); na małej planszy strefa zaczyna działać od promienia < br.
static func zone_r(round: int, br: int) -> int:
	var z := 3 if round <= 3 else (2 if round <= 6 else (1 if round <= 9 else 0))
	return 3 if z >= br else z


## Zasady przekazywane do Combat.run (tryb klasyczny).
static func rules(round: int, br: int) -> Dictionary:
	return {"tb": false, "pnb": false, "zone": zone_r(round, br), "br": br, "selfLand": false, "zylR": 9, "zyl2": 3}


static func new_plan(ch: String) -> Array:
	var a := []
	for i in phases(ch):
		a.append({"t": null, "m": null, "d": null})
	return a


## Pozycja na początku fazy ph (ruchy z wcześniejszych faz planu).
static func pos_at(pos: Array, plan: Array, ph: int) -> Array:
	var p := pos
	for i in mini(ph, plan.size()):
		var x = plan[i]
		if x != null and x.get("t") == "move" and x.get("m") != null:
			p = x.m
	return p


## Gdzie będzie owca na początku fazy ph (wg planu Pasterza); null = brak owcy.
static func sheep_at(start, plan: Array, ph: int, br: int):
	var s = start.duplicate() if start != null else null
	for i in mini(ph, plan.size()):
		var x = plan[i]
		if x == null:
			continue
		var t = x.get("t")
		if t == "summon" and x.get("m") != null:
			s = x.m.duplicate()
		elif t == "smove" and x.get("m") != null and s != null:
			s = x.m.duplicate()
		elif t == "atk" and x.get("d") != null and s != null:
			var dd: Array = Hexes.DIRS[x.d]
			var cur: Array = s
			while true:
				var n := [cur[0] + dd[0], cur[1] + dd[1]]
				if Hexes.len(n) > br:
					break
				cur = n
			s = cur
	return s


## Liczba aktywacji drona (0–2) na początku fazy ph: stan z początku rundy + wcześniej zaplanowane akcje drona.
static func drone_at(start: int, plan: Array, ph: int) -> int:
	var d := start
	for i in mini(ph, plan.size()):
		var x = plan[i]
		if x != null and x.get("t") == "drone":
			d = 0 if d >= 2 else d + 1
	return d


## Przyciski akcji w fazie (characters/actions.js actDefs).
static func actions(ch: String, ph: int, sheep_now, drone_now: int) -> Array:
	var l := []
	if ch == "Byku":
		l.append({"t": "move", "label": "Skok", "disabled": false})
		l.append({"t": "atk", "label": "Szarża", "disabled": ph < 1})
	elif ch == "Pasterz":
		var has: bool = sheep_now != null
		l.append({"t": "move", "label": "Ruch", "disabled": false})
		l.append({"t": "smove", "label": "Ruch owcy", "disabled": not has})
		l.append({"t": "summon", "label": "Przywołaj", "disabled": has})
		l.append({"t": "atk", "label": "Szarża owcy", "disabled": not has})
	elif ch == "Truchel":
		l.append({"t": "move", "label": "Teleport", "disabled": false})
		l.append({"t": "atk", "label": "Kałuża", "disabled": false})
	elif ch == "Sierżant Przemo":
		l.append({"t": "move", "label": "Ruch", "disabled": false})
		l.append({"t": "atk", "label": "Pistolet", "disabled": false})
		l.append({"t": "drone", "label": "Dron: atak (3/3)" if drone_now >= 2 else "Dron: aktywuj (" + str(drone_now + 1) + "/3)", "disabled": false})
	else:
		l.append({"t": "move", "label": "Ruch", "disabled": false})
		l.append({"t": "atk", "label": "Atak", "disabled": false})
	return l


## Pola, które gracz może wskazać dla akcji t (ui/planning.js planTap). Pusta tablica = akcja bez celu
## (aktywacja drona) albo akcja niedostępna.
static func targets(ch: String, t: String, from: Array, ph: int, sheep_now, drone_now: int, br: int) -> Array:
	var out := []
	match t:
		"move":
			if ch == "Truchel":
				return Hexes.board(br)
			var rng := 2 if ch == "Byku" else 1
			for h in Hexes.board(br):
				if Hexes.dist(h, from) <= rng:
					out.append(h)
		"atk":
			if ch == "Pasterz":
				if sheep_now != null:
					return Hexes.neighbors(sheep_now, br)
				return []
			if ch == "Byku" and ph < 1:
				return []
			return Hexes.neighbors(from, br)
		"smove":
			if sheep_now != null:
				for h in Hexes.board(br):
					if Hexes.dist(h, sheep_now) <= 1:
						out.append(h)
		"summon":
			if sheep_now == null:
				return Hexes.neighbors(from, br)
		"drone":
			if drone_now >= 2:
				return Hexes.board(br)
	return out


## Czy akcja wymaga wskazania pola (false dla aktywacji drona 1/3 i 2/3).
static func needs_target(ch: String, t: String, drone_now: int) -> bool:
	return not (t == "drone" and drone_now < 2)


## Zamienia wskazane pole na akcję planu {t, m, d}. Dla ataku: kierunek od postaci (u Pasterza od owcy).
static func make_action(ch: String, t: String, from: Array, target, sheep_now) -> Dictionary:
	if t == "atk":
		var origin: Array = sheep_now if ch == "Pasterz" and sheep_now != null else from
		return {"t": "atk", "m": null, "d": Hexes.dir_index(origin, target)}
	if target == null:
		return {"t": t, "m": null, "d": null}
	return {"t": t, "m": [target[0], target[1]], "d": null}


## Czy akcja planu jest kompletna (ui/planning.js planOk).
static func plan_ok(x, drone_now: int) -> bool:
	if x == null:
		return false
	var t = x.get("t")
	if t == "move" or t == "smove" or t == "summon":
		return x.get("m") != null
	if t == "atk":
		return x.get("d") != null and x.d >= 0
	if t == "drone":
		return x.get("m") != null if drone_now >= 2 else true
	return false


## Opis akcji (characters/actions.js actTxt), pos = pozycja postaci na początku fazy.
static func action_text(ch: String, x, pos: Array) -> String:
	if x == null or x.get("t") == null:
		return "stoi"
	var t: String = x.t
	if t == "move":
		if Hexes.eq(x.m, pos):
			return "zostaje"
		return ("skok → " if ch == "Byku" else ("teleport → " if ch == "Truchel" else "ruch → ")) + str(x.m[0]) + ", " + str(x.m[1])
	if t == "smove":
		return "ruch owcy → " + str(x.m[0]) + ", " + str(x.m[1])
	if t == "summon":
		return "przywołuje owcę → " + str(x.m[0]) + ", " + str(x.m[1])
	if t == "drone":
		return ("wysyła drona → " + str(x.m[0]) + ", " + str(x.m[1])) if x.get("m") != null else "aktywuje drona"
	var pre := "atak "
	if ch == "Byku":
		pre = "szarża "
	elif ch == "Pasterz":
		pre = "szarża owcy "
	elif ch == "Truchel":
		pre = "kałuża "
	elif ch == "Sierżant Przemo":
		pre = "pistolet "
	return pre + (Hexes.DIR_NAMES[x.d] if x.get("d") != null and x.d >= 0 else "")


## Cały plan jako tekst: "Faza I: … · Faza II: …" (planTxt).
static func plan_text(ch: String, pos: Array, plan: Array) -> String:
	var parts := []
	var p := pos
	for i in plan.size():
		var x = plan[i]
		parts.append("Faza " + PHASE_NAMES[i] + ": " + action_text(ch, x, p))
		if x != null and x.get("t") == "move" and x.get("m") != null:
			p = x.m
	return " · ".join(parts)


## Powód rzutu kołem (whyTxt).
static func trigger_why(w: String) -> String:
	match w:
		"Wiatrak":
			return "Wiatrak trafił 2+ przeciwników"
		"Długi":
			return "trafienie na najdalszym polu"
		"Żyleta":
			return "trafienie z 4+ heksów"
		"Byku":
			return "udana szarża"
		"Ciotka":
			return "przesunięcie: kolizja lub strefa"
		"Pasterz":
			return "owca trafiła przeciwnika"
		"Truchel":
			return "trucizna zraniła przeciwnika"
		"Sierżant Przemo":
			return "trafienie z 4+ heksów lub dronem"
		"strefa":
			return "zmiana strefy"
	return w


static func bonus_name(k: int) -> String:
	return BONUS_NAMES[k] if k >= 0 and k < BONUS_NAMES.size() else str(k)
