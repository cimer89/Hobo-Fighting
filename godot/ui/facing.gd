class_name Facing
## Tabela kierunków sprite'ów: dla każdej z 6 ścian heksa (ekran, y w dół: 0 SE, 1 S, 2 SW, 3 NW, 4 N, 5 NE)
## podaje [nr klatki, odbicie] w spoczynku i w ataku. Odbicie: 1 = jak narysowano, -1 = lustro, 0 = zostaw obecne.
## Źródło: res://assets/ref/facing.json (agent Referencje). Gdy pliku brak – tymczasowa tabela z src/js/fx/sprites2d.js.

const PATH := "res://assets/ref/facing.json"
## spłaszczenie osi Y planszy – zawsze to samo, co rysuje plansza (BoardView.SQ), inaczej kierunki z pikseli się rozjadą
const SIN_EL := BoardView.SQ

## Tymczasowa tabela (sprites2d.js: IDLE / ATK)
const FALLBACK_IDLE := [[0, 1], [6, 0], [0, -1], [1, -1], [7, 0], [1, 1]]
const FALLBACK_ATK := [[2, 1], [3, 0], [2, -1], [4, -1], [5, 0], [4, 1]]

static var _loaded := false
static var from_file := false
static var _tab := {}      # ch ("*" = wszystkie) -> {"idle": [...6], "atk": [...6]}
static var _anchor := {}   # ch -> [Vector2(kotwica_x, dol_y) x8]

static func load_table() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(PATH):
		push_warning("Facing: brak " + PATH + " – tymczasowa tabela z sprites2d.js")
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if typeof(data) != TYPE_DICTIONARY:
		push_warning("Facing: nie mogę odczytać " + PATH)
		return
	var root: Dictionary = data
	# wspólna tabela kierunków: {"tabela": {"stoi": {"0": [klatka, odbicie], ...}, "atak": {...}}}
	_read_tab("*", root.get("tabela"))
	for ch in root.keys():
		if str(ch).begins_with("_") or str(ch).begins_with("tabela"):
			continue
		var e = root[ch]
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var name := _ch_name(str(ch))
		_read_tab(name, e.get("tabela"))
		# kotwice stóp dla klatek 0..7
		var an := []
		for i in 8:
			var f = e.get(str(i))
			if typeof(f) == TYPE_DICTIONARY and f.has("kotwica_x"):
				an.append(Vector2(float(f.kotwica_x), float(f.get("dol_y", 1.0))))
			else:
				an.append(Vector2(-1, 1))
		_anchor[name] = an
	from_file = _tab.has("*")

static func _read_tab(ch: String, t) -> void:
	if typeof(t) != TYPE_DICTIONARY:
		return
	var idle := _norm(_first(t, ["stoi", "idle", "IDLE"]))
	var atk := _norm(_first(t, ["atak", "atk", "ATK"]))
	if idle.size() == 6 or atk.size() == 6:
		_tab[ch] = {"idle": idle if idle.size() == 6 else FALLBACK_IDLE, "atk": atk if atk.size() == 6 else FALLBACK_ATK}

## Kotwica klatki: x = punkt postawienia (0..1 szerokości), y = dół postaci (0..1 wysokości); x < 0 = brak danych.
static func anchor(ch: String, frame: int) -> Vector2:
	load_table()
	var a: Array = _anchor.get(ch, [])
	return a[frame] if frame < a.size() else Vector2(-1, 1)

static func _first(d: Dictionary, keys: Array):
	for k in keys:
		if d.has(k):
			return d[k]
	return null

static func _norm(v) -> Array:
	## Akceptuje [[klatka, odbicie]...], [{"frame":..,"flip":..}...] albo słownik kierunków {"SE": [..], ...}.
	var out := []
	if typeof(v) == TYPE_DICTIONARY and v.has("0"):
		var arr0 := []
		for i in 6:
			if not v.has(str(i)):
				return []
			arr0.append(v[str(i)])
		v = arr0
	if typeof(v) == TYPE_DICTIONARY:
		var order := ["SE", "S", "SW", "NW", "N", "NE"]
		var arr := []
		for k in order:
			if not v.has(k):
				return []
			arr.append(v[k])
		v = arr
	if typeof(v) != TYPE_ARRAY:
		return out
	for x in v:
		if typeof(x) == TYPE_ARRAY and x.size() >= 2:
			out.append([int(x[0]), int(x[1])])
		elif typeof(x) == TYPE_DICTIONARY:
			var f = _first(x, ["frame", "sprite", "img", "klatka", "i"])
			var m = _first(x, ["flip", "fx", "mirror", "odbicie"])
			if m is bool:
				m = -1 if m else 1
			out.append([int(f if f != null else 0), int(m if m != null else 1)])
		elif typeof(x) == TYPE_FLOAT or typeof(x) == TYPE_INT:
			out.append([int(x), 1])
	return out

static func _ch_name(k: String) -> String:
	for ch in Eng.CH_KEY.keys():
		if Eng.CH_KEY[ch] == k or ch == k:
			return ch
	return k

static func entry(ch: String, attack: bool, dir: int) -> Array:
	load_table()
	var t: Dictionary = _tab.get(ch, _tab.get("*", {}))
	var a: Array = t.get("atk" if attack else "idle", FALLBACK_ATK if attack else FALLBACK_IDLE)
	return a[clampi(dir, 0, 5)]

## Kierunek ekranowy (dx, dy w pikselach planszy) -> ściana heksa 0..5.
## Kąt liczony po zdjęciu spłaszczenia planszy (dy / BoardView.SQ) – bez poprawek z JS (facing.md §3.4).
static func dir_of(v: Vector2) -> int:
	return posmod(roundi((_ang(v) - 30.0) / 60.0), 6)

static func _ang(v: Vector2) -> float:
	return rad_to_deg(atan2(v.y / SIN_EL, v.x))

## Jak dir_of, ale z histerezą: gdy kąt leży ±HYST° od granicy sektorów, a obecny kierunek `cur` jest jednym z dwóch
## sąsiednich – zostaje obecny (brak drgania przy celach „pomiędzy”, np. skok o [1,1]).
const HYST := 4.0
static func dir_stable(v: Vector2, cur: int) -> int:
	var a := _ang(v)
	var x := (a - 30.0) / 60.0
	var d := posmod(roundi(x), 6)
	if d != cur and cur >= 0:
		var frac := x - floorf(x)          # 0.5 = dokładnie na granicy
		if absf(frac - 0.5) * 60.0 <= HYST:
			var lo := posmod(int(floorf(x)), 6)
			var hi := posmod(int(floorf(x)) + 1, 6)
			if cur == lo or cur == hi:
				return cur
	return d

## Kierunek z heksów (facing.md §2): d = (6 − dir_index) % 6, gdy `to` leży na jednej z 6 prostych od `from`;
## inaczej kąt na ekranie (układ planszy flat-top, x = 1,5·q, y = √3·(r + q/2)). −1, gdy to samo pole.
static func dir_of_hex(from_h, to_h) -> int:
	var a := Eng.hx(from_h)
	var b := Eng.hx(to_h)
	if a.size() < 2 or b.size() < 2:
		return -1
	var dq: int = b[0] - a[0]
	var dr: int = b[1] - a[1]
	if dq == 0 and dr == 0:
		return -1
	var n := maxi(absi(dq), maxi(absi(dr), absi(dq + dr)))
	for i in 6:
		var D: Array = Hexes.DIRS[i]
		if D[0] * n == dq and D[1] * n == dr:
			return (6 - i) % 6
	return dir_of(Vector2(1.5 * dq, sqrt(3.0) * (dr + dq / 2.0) * SIN_EL))
