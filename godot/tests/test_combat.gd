## Test zgodności silnika walki z wersją JS (wektory z tests/vectors/combat_vectors.jsonl).
## Uruchamianie: godot --headless --path godot --script res://tests/test_combat.gd
extends SceneTree

const VECTORS := "res://tests/vectors/combat_vectors.jsonl"
const VECTORS_J := "res://tests/vectors/combat_vectors_journal.jsonl"  # z dziennikiem rundy
const SHOW := 5


## JSON w Godot daje float – liczby całkowite zamieniamy na int (wejście silnika musi mieć int jak w JS).
static func ints(v):
	match typeof(v):
		TYPE_FLOAT:
			if v == floor(v) and absf(v) < 9.0e15:
				return int(v)
			return v
		TYPE_ARRAY:
			var a := []
			for x in v:
				a.append(ints(x))
			return a
		TYPE_DICTIONARY:
			var d := {}
			for k in v:
				d[k] = ints(v[k])
			return d
	return v


## Wynik jak w generatorze (gen_vectors.js): wybrane pola postaci + zdarzenia itd.
static func normalize(S: Dictionary, with_journal: bool) -> Dictionary:
	var fs := []
	for x in S.fighters:
		fs.append({"id": x.id, "pos": x.pos, "hp": x.hp, "out": x.out, "sh": x.sh, "shUsed": x.shUsed, "dmgb": x.dmgb, "dmgbUsed": x.dmgbUsed,
			"moved": x.moved, "cancel3": x.cancel3, "drone": x.drone, "pts": x.pts, "log": x.log})
	var o := {"fighters": fs, "ev": S.ev, "pend": S.pend, "sheep": S.sheep, "droneOn": S.droneOn, "pudNew": S.pudNew, "pudAll": S.pudAll}
	if with_journal:
		o["journal"] = S.journal
	return o


## Porównanie głębokie: liczby wg wartości (int/float obojętne), klucze bez kolejności, tablice z kolejnością.
static func diff(a, b, path: String) -> String:
	var ta := typeof(a)
	var tb := typeof(b)
	var na := ta == TYPE_INT or ta == TYPE_FLOAT
	var nb := tb == TYPE_INT or tb == TYPE_FLOAT
	if na and nb:
		return "" if float(a) == float(b) else path + ": " + str(a) + " != " + str(b)
	if ta != tb:
		return path + ": typ " + type_string(ta) + " (" + str(a) + ") != " + type_string(tb) + " (" + str(b) + ")"
	if ta == TYPE_ARRAY:
		if a.size() != b.size():
			return path + ": długość " + str(a.size()) + " != " + str(b.size()) + "  " + JSON.stringify(a) + " vs " + JSON.stringify(b)
		for i in a.size():
			var r := diff(a[i], b[i], path + "[" + str(i) + "]")
			if r != "":
				return r
		return ""
	if ta == TYPE_DICTIONARY:
		for k in a:
			if not b.has(k):
				return path + "." + str(k) + ": brak w wyniku Godot (" + JSON.stringify(a[k]) + ")"
		for k in b:
			if not a.has(k):
				return path + "." + str(k) + ": nadmiarowe w wyniku Godot (" + JSON.stringify(b[k]) + ")"
		for k in a:
			var r := diff(a[k], b[k], path + "." + str(k))
			if r != "":
				return r
		return ""
	return "" if a == b else path + ": " + str(a) + " != " + str(b)


## Wartości mulberry32 policzone w node z combat.js (Combat.rng).
const RNG_REF := {
	"wektory-hobo": [0.7745308736339211, 0.38829086045734584, 0.40318359062075615, 0.21179998270235956],
	"Żółć🙂:d:3": [0.1739836484193802, 0.000009067123755812645, 0.39144463813863695, 0.8854469286743551],
	"": [0.6112444521859288, 0.4935242917854339, 0.7740248835179955, 0.4122861116193235],
}


func check_rng() -> bool:
	var good := true
	for s in RNG_REF:
		var r := Combat.rng(s)
		for v in RNG_REF[s]:
			var g: float = r.call()
			if absf(g - v) > 1e-15:
				print("RNG różnica dla '", s, "': ", g, " != ", v)
				good = false
	print("rng: ", "zgodny z JS" if good else "NIEZGODNY")
	return good


func run_file(path: String) -> Dictionary:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		print("Brak pliku wektorów: ", path)
		return {"ok": 0, "bad": 1, "n": 0}
	var cases := []
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var j = JSON.parse_string(line)
		if j == null:
			continue
		cases.append({"in": ints(j["in"]), "out": j["out"]})
	var ok := 0
	var bad := 0
	var shown := 0
	var t_total := 0
	for i in cases.size():
		var c: Dictionary = cases[i]
		var inp: Dictionary = c["in"].duplicate(true)
		var t0 := Time.get_ticks_usec()
		var res := Combat.run(inp)
		t_total += Time.get_ticks_usec() - t0
		var d := diff(c["out"], ints(normalize(res, c["out"].has("journal"))), "out")
		if d == "":
			ok += 1
		else:
			bad += 1
			if shown < SHOW:
				shown += 1
				print("RÓŻNICA #", i, " (", c["in"].seed, "): ", d)
	print(path.get_file(), " – zgodne: ", ok, ", różne: ", bad, " (wektorów: ", cases.size(), ")")
	print("  średni czas Combat.run (z dziennikiem): %.3f ms" % (t_total / 1000.0 / maxi(1, cases.size())))
	# czas bez dziennika (tryb dla botów / podglądu); kopie wejść przygotowane przed pomiarem
	var inps := []
	for c in cases:
		var inp: Dictionary = c["in"].duplicate(true)
		inp["journal"] = false
		inps.append(inp)
	var t1 := Time.get_ticks_usec()
	for inp in inps:
		Combat.run(inp)
	print("  średni czas Combat.run (bez dziennika): %.3f ms" % ((Time.get_ticks_usec() - t1) / 1000.0 / maxi(1, cases.size())))
	return {"ok": ok, "bad": bad, "n": cases.size()}


func _init() -> void:
	var rng_ok := check_rng()
	# opcjonalnie inne pliki wektorów: ... --script res://tests/test_combat.gd -- /ścieżka/plik.jsonl
	var paths: Array = [VECTORS, VECTORS_J]
	var ua := OS.get_cmdline_user_args()
	if ua.size() > 0:
		paths = Array(ua)
	var ok := 0
	var bad := 0
	var n := 0
	for p in paths:
		var r := run_file(p)
		ok += r.ok
		bad += r.bad
		n += r.n
	print("zgodne: ", ok, ", różne: ", bad)
	quit(0 if bad == 0 and n > 0 and rng_ok else 1)
