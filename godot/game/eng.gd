class_name Eng
## Pomocnicze funkcje interfejsu wokół silnika (core/: Hexes, Combat, Rules, Match, Bot – kontrakt w docs/PLAN.md).
## Normalizuje heksy i czyta dane postaci tak, żeby widok nie zależał od szczegółów implementacji.

# ——— heksy (zawsze [q, r] jako Array[int]) ———
const DIRS := [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]]

static func hx(v) -> Array:
	## Normalizuje heks z silnika (Array, Vector2i, JSON-float) do [int, int]; null zostaje null.
	if v == null:
		return []
	if v is Vector2i or v is Vector2:
		return [int(v.x), int(v.y)]
	if v is Array and v.size() >= 2:
		return [int(v[0]), int(v[1])]
	return []

static func key(h) -> String:
	var a := hx(h)
	return "%d,%d" % [a[0], a[1]] if a.size() == 2 else ""

static func hlen(h) -> int:
	var a := hx(h)
	return maxi(absi(a[0]), maxi(absi(a[1]), absi(a[0] + a[1])))

static func dist(a, b) -> int:
	var x := hx(a); var y := hx(b)
	return hlen([x[0] - y[0], x[1] - y[1]])

static func same(a, b) -> bool:
	var x := hx(a); var y := hx(b)
	return x.size() == 2 and y.size() == 2 and x[0] == y[0] and x[1] == y[1]

static func board(br: int) -> Array:
	var l := []
	for q in range(-br, br + 1):
		for r in range(-br, br + 1):
			if hlen([q, r]) <= br:
				l.append([q, r])
	return l

static func neighbors(h, br: int) -> Array:
	var a := hx(h); var l := []
	for d in DIRS:
		var n := [a[0] + d[0], a[1] + d[1]]
		if hlen(n) <= br:
			l.append(n)
	return l

# ——— dane postaci ———
## Klucz ASCII postaci (folder w assets/chars) – niezależny od silnika.
const CH_KEY := {"Wiatrak": "wiatrak", "Długi": "dlugi", "Żyleta": "zyleta", "Byku": "byku", "Ciotka": "ciotka",
	"Pasterz": "pasterz", "Truchel": "truchel", "Sierżant Przemo": "przemo", "Owca": "owca"}
const ALL_CH := Rules.CHAR_ORDER

static func info(ch: String) -> Dictionary:
	var c: Dictionary = Rules.CHARS.get(ch, {})
	return c

static func _pick(d: Dictionary, keys: Array, def = null):
	for k in keys:
		if d.has(k):
			return d[k]
	return def

static func short_name(ch: String) -> String:
	return str(_pick(info(ch), ["short", "short_name", "shortName", "krotka"], ch))

static func role(ch: String) -> String:
	return str(_pick(info(ch), ["role", "rola"], ""))

static func desc(ch: String) -> String:
	return str(_pick(info(ch), ["desc", "opis", "txt"], ""))

static func stats(ch: String) -> Array:
	return _pick(info(ch), ["stats", "statystyki"], [1, 1, 1])

static func color(ch: String) -> Color:
	var v = _pick(info(ch), ["color", "col", "hex_color", "hexColor", "kolor"], "#888888")
	if v is Color:
		return v
	return Color.html(str(v))

static func phases(ch: String) -> int:
	return Rules.phases(ch)

static func bonus_name(v: int) -> String:
	return Rules.bonus_name(v)

static func trigger_why(w) -> String:
	return Rules.trigger_why(str(w))
