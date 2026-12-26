## Współrzędne heksagonalne (osiowe [q, r]) – identyczne jak w wersji przeglądarkowej.
## Heks to zwykła tablica [q, r] (int), klucz tekstowy "q,r".
class_name Hexes

## Kierunki: 0 wschód, 1 płn.-wschód, 2 płn.-zachód, 3 zachód, 4 płd.-zachód, 5 płd.-wschód (jak tablica D w JS).
const DIRS := [[1, 0], [1, -1], [0, -1], [-1, 0], [-1, 1], [0, 1]]
const DIR_NAMES := ["wschód", "płn.-wschód", "płn.-zachód", "zachód", "płd.-zachód", "płd.-wschód"]


static func add(a: Array, b: Array) -> Array:
	return [a[0] + b[0], a[1] + b[1]]


static func sub(a: Array, b: Array) -> Array:
	return [a[0] - b[0], a[1] - b[1]]


## Odległość od środka planszy.
## Uwaga: wewnątrz tej klasy wywołuj _len – samo len() to wbudowana długość tablicy.
static func len(h: Array) -> int:
	return _len(h)


static func _len(h: Array) -> int:
	return maxi(absi(h[0]), maxi(absi(h[1]), absi(h[0] + h[1])))


static func dist(a: Array, b: Array) -> int:
	var q: int = a[0] - b[0]
	var r: int = a[1] - b[1]
	return maxi(absi(q), maxi(absi(r), absi(q + r)))


static func key(h: Array) -> String:
	return str(h[0]) + "," + str(h[1])


static func from_key(k: String) -> Array:
	var p := k.split(",")
	return [int(p[0]), int(p[1])]


static func eq(a, b) -> bool:
	if a == null or b == null:
		return a == null and b == null
	return a[0] == b[0] and a[1] == b[1]


static func inside(h: Array, radius: int) -> bool:
	return _len(h) <= radius


## Wszystkie pola planszy o promieniu radius (kolejność jak w JS: q rosnąco, potem r).
static func board(radius: int) -> Array:
	var out := []
	for q in range(-radius, radius + 1):
		for r in range(-radius, radius + 1):
			if maxi(absi(q), maxi(absi(r), absi(q + r))) <= radius:
				out.append([q, r])
	return out


## Sąsiedzi pola leżący na planszy (kolejność kierunków DIRS).
static func neighbors(h: Array, radius: int) -> Array:
	var out := []
	for d in DIRS:
		var c := [h[0] + d[0], h[1] + d[1]]
		if _len(c) <= radius:
			out.append(c)
	return out


## Indeks kierunku z a do sąsiedniego b (-1 gdy nie są sąsiadami).
static func dir_index(a: Array, b: Array) -> int:
	var dq: int = b[0] - a[0]
	var dr: int = b[1] - a[1]
	for i in 6:
		if DIRS[i][0] == dq and DIRS[i][1] == dr:
			return i
	return -1
