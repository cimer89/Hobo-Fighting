class_name NetRoom
extends RefCounted
## Pokój gry online (lockstep) – logika bez interfejsu i bez węzłów: wołaj tick(now_ms) co klatkę.
##
## Stan pokoju = zbiór „faktów” od graczy (NetChannel łączy je w koperty). Fakty bez „~” są niezmienne
## (pierwszy wygrywa), fakty z „~” – zmienne (wygrywa późniejszy numer koperty nadawcy). Dzięki temu kolejność
## dostarczenia i powtórzenia wiadomości nie mają znaczenia, a po odświeżeniu stan odtwarza się z historii tematu.
##
##   room          {t}                        – założyciel pokoju = gospodarz
##   ~hi           {nk, gone?}                – nick (obecność w lobby)
##   ~hb           licznik                    – „żyję” (co ~25 s, gdy nic innego nie wysyłamy)
##   ~cfg          {n, tm, fog, bots, pl[], team{}}   – ustawienia lobby (tylko gospodarz)
##   start         {seed, seats[{u,nk,tm,st}], teams, fog}  – początek partii (gospodarz; u="" = bot)
##   ~want         postać                     – życzenie gracza
##   ~picks        {"<miejsce>": postać}      – przydział postaci (gospodarz rozstrzyga konflikty)
##   c<r>          skrót SHA-256(sól|klucz|plan)   – zobowiązanie (r = 0: rozstawienie, r ≥ 1: plan rundy)
##   p<r>          {j, s} / {lost:1}           – ujawnienie (po zobowiązaniu wszystkich żywych albo po blokadzie)
##   L<r>          {uid: skrót | ""}           – blokada gospodarza: czyje zobowiązania wchodzą do rundy ("" = AFK)
##   d<r>|<klucz>  wartość                    – decyzja w trakcie rundy (Ciotka: push:<id>, Refleks: dodge:<id>) – wysyła właściciel
##   x<r>|<klucz>  wartość                    – decyzja domyślna gospodarza, gdy właściciel nie odpowiada (rozłączony)
##   h<r>          skrót stanu po rundzie r   – kontrola zgodności (rozjazd = komunikat)

const TOPIC_PREFIX := "hobofight-gd1-"
const ALPHABET := "ACDEFHJKLMNPRTUVWXY"      # bez mylących: B/8, G/6, I/1, O/Q/0, S/5, Z/2
const AFK_MS := 60000
const HOST_GRACE_MS := 15000
const DEC_HOST_MS := 90000
const HEARTBEAT_MS := 25000
const OFFLINE_MS := 65000
const MAX_PLAYERS := 4

var store: NetStore
var relay: NetRelay
var ch: NetChannel
var code := ""
var uid := ""
var creating := false
var collision := false           # przy zakładaniu: pokój o tym kodzie już istnieje
var facts := {}                  # uid -> {klucz: wartość}
var _mseq := {}                  # uid -> {klucz: numer koperty}
var order := []                  # uid w kolejności pierwszego pojawienia się
var last_seen := {}              # uid -> ms
var cheat := {}                  # uid -> true (ujawniony plan nie pasuje do zobowiązania)
var desync := {}                 # runda -> [uid] (inny skrót stanu)
var ver := 0                     # rośnie przy każdej zmianie (odświeżanie UI)
var now := 0
var _rounds := {}                # r -> {exp[], wait_key, wait_t, afk_self, revealed}
var _decs := {}                  # "r|klucz" -> {owner, def, t}
var _hashes := {}                # r -> mój skrót
var _last_sent := 0
var _hb := 0

static func topic_of(c: String) -> String:
	return TOPIC_PREFIX + c.to_lower()

static func new_code(rng: RandomNumberGenerator = null) -> String:
	var r := rng if rng else RandomNumberGenerator.new()
	if rng == null:
		r.randomize()
	var s := ""
	for i in 4:
		s += ALPHABET[r.randi() % ALPHABET.length()]
	return s

static func clean_code(s: String) -> String:
	var out := ""
	for c in s.to_upper():
		if ALPHABET.contains(c):
			out += c
	return out.substr(0, 4)

static func sha(s: String) -> String:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(s.to_utf8_buffer())
	return h.finish().hex_encode()

## Liczby całkowite z JSON (float) z powrotem na int – silnik porównuje heksy jako tablice int.
static func norm(v):
	if v is float and v == floor(v):
		return int(v)
	if v is Array:
		var a := []
		for x in v:
			a.append(norm(x))
		return a
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = norm(v[k])
		return d
	return v

func _init(st: NetStore, r: NetRelay) -> void:
	store = st
	relay = r
	uid = st.uid

## Wejście do pokoju (as_host = zakładam pokój).
func open(c: String, as_host: bool) -> void:
	code = c
	creating = as_host
	collision = false
	facts.clear(); _mseq.clear(); order.clear(); last_seen.clear(); cheat.clear(); desync.clear()
	_rounds.clear(); _decs.clear(); _hashes.clear()
	ch = NetChannel.new(relay, uid)
	ch.seq = store.seq(code)
	ch.on_seq = func(n): store.set_seq(code, n)
	relay.open(topic_of(code))
	store.set_last(code)
	if as_host:
		_send("room", {"t": int(Time.get_unix_time_from_system())})
	if store.nick != "":
		_send("~hi", {"nk": store.nick})

func close(leave := false) -> void:
	if leave and ch and relay.status == "online":
		_send("~hi", {"nk": store.nick, "gone": 1})
		ch.poll(now + 1000)
	relay.close()

func set_nick(nk: String) -> void:
	store.nick = nk
	if code != "":
		_send("~hi", {"nk": nk})

# ——————————————————————————————— fakty
func _send(k: String, v, urgent := true) -> void:
	_put(uid, k, v, ch.seq + 1, true)
	ch.send(k, v, urgent)
	_last_sent = now

func _put(u: String, k: String, v, n: int, local := false) -> bool:
	if not facts.has(u):
		facts[u] = {}
		_mseq[u] = {}
		order.append(u)
	var f: Dictionary = facts[u]
	if k.begins_with("~"):
		if f.has(k) and int(_mseq[u].get(k, 0)) > n:
			return false
		if f.has(k) and not local and u == uid and int(_mseq[u].get(k, 0)) > n:
			return false
		f[k] = v
		_mseq[u][k] = n
	else:
		if f.has(k):
			return false
		f[k] = v
	ver += 1
	return true

## Historia pokoju odczytana – dopiero wtedy wolno się zobowiązywać (po odświeżeniu nie wolno nadpisać starego planu).
func ready() -> bool:
	return ch != null and relay.history_loaded

func fact(u: String, k: String, def = null):
	return facts.get(u, {}).get(k, def)

func mine(k: String, def = null):
	return fact(uid, k, def)

# ——————————————————————————————— pętla
func tick(now_ms: int) -> void:
	now = now_ms
	if ch == null:
		return
	for env in ch.poll(now_ms):
		var u := str(env.u)
		last_seen[u] = now_ms
		for f in env.f:
			if f is Array and f.size() == 2:
				_put(u, str(f[0]), f[1], int(env.n))
	if not relay.history_loaded:
		return
	if creating and not collision and host_uid() != uid and host_uid() != "":
		collision = true
	if is_host():
		_host_lobby()
		_host_picks()
	for r in _rounds:
		_round_tick(int(r))
	for k in _decs:
		_dec_tick(k)
	if now - _last_sent > HEARTBEAT_MS and relay.status == "online":
		_hb += 1
		_send("~hb", _hb, false)

# ——————————————————————————————— lobby
## Gospodarz = autor faktu „room” (przy kilku – najwcześniejszy, potem najmniejszy uid).
func host_uid() -> String:
	var best := ""
	var bt := 0
	for u in facts:
		var r = facts[u].get("room")
		if r == null:
			continue
		var t := int(r.get("t", 0))
		if best == "" or t < bt or (t == bt and u < best):
			best = u
			bt = t
	return best

func is_host() -> bool:
	return host_uid() == uid

func room_exists() -> bool:
	return host_uid() != ""

func nick_of(u: String) -> String:
	if u == "":
		return "Bot"
	var h = fact(u, "~hi")
	var s := str(h.get("nk", "")) if h is Dictionary else ""
	return s if s != "" else "Gracz " + u.substr(1, 3).to_upper()

func online(u: String) -> bool:
	return u == uid or now - int(last_seen.get(u, -OFFLINE_MS * 2)) < OFFLINE_MS

func cfg() -> Dictionary:
	var c = fact(host_uid(), "~cfg")
	if c is Dictionary:
		return c
	return {"n": 2, "tm": false, "fog": false, "bots": false, "pl": [host_uid()] if host_uid() != "" else [], "team": {}}

func started() -> bool:
	return start_info() != null

func start_info():
	var s = fact(host_uid(), "start")
	return s if s is Dictionary else null

## Moje miejsce w partii (-1 = nie gram / widz).
func my_seat() -> int:
	var s = start_info()
	if s == null:
		return -1
	for i in s.seats.size():
		if str(s.seats[i].u) == uid:
			return i
	return -1

func seat_uid(i: int) -> String:
	var s = start_info()
	return str(s.seats[i].u) if s != null and i < s.seats.size() else ""

func _humans_joined() -> Array:
	var out := []
	var h := host_uid()
	if h != "":
		out.append(h)
	for u in order:
		if u == h or out.size() >= MAX_PLAYERS:
			continue
		var hi = fact(u, "~hi")
		if hi is Dictionary and not hi.get("gone", 0):
			out.append(u)
	return out

func _host_lobby() -> void:
	if started():
		return
	var c := cfg().duplicate(true)
	var pl := _humans_joined()
	var team: Dictionary = c.get("team", {}).duplicate()
	for u in team.keys():
		if not pl.has(u):
			team.erase(u)
	for u in pl:
		if not team.has(u):
			var a := team.values().count("A")
			var b := team.values().count("B")
			team[u] = "A" if a <= b else "B"
	var n := maxi(int(c.get("n", 2)), pl.size())
	if pl != c.get("pl", []) or team != c.get("team", {}) or n != int(c.get("n", 2)) or fact(uid, "~cfg") == null:
		c.pl = pl
		c.team = team
		c.n = n
		if n != 4:
			c.tm = false
		_send("~cfg", c)

func host_set(key: String, v) -> void:
	if not is_host() or started():
		return
	var c := cfg().duplicate(true)
	c[key] = v
	if key == "n":
		c.n = clampi(int(v), maxi(2, c.pl.size()), 4)
		if c.n != 4:
			c.tm = false
	if key == "tm" and int(c.n) != 4:
		c.tm = false
	_send("~cfg", c)

func host_toggle_team(u: String) -> void:
	if not is_host() or started():
		return
	var c := cfg().duplicate(true)
	c.team[u] = "B" if str(c.team.get(u, "A")) == "A" else "A"
	_send("~cfg", c)

## Czy gospodarz może zacząć (i dlaczego nie).
func can_start() -> String:
	var c := cfg()
	var pl: Array = c.pl
	var n := int(c.n)
	if pl.size() < 2:
		return "Potrzeba co najmniej 2 graczy."
	if not c.bots and pl.size() < n:
		return "Czekam na graczy (%d/%d) albo włącz boty." % [pl.size(), n]
	if c.tm:
		var a := 0
		var b := 0
		for u in pl:
			if str(c.team.get(u, "A")) == "A":
				a += 1
			else:
				b += 1
		if a > 2 or b > 2:
			return "W drużynie mogą być najwyżej 2 osoby."
		if not c.bots and (a != 2 or b != 2):
			return "Drużyny muszą mieć po 2 graczy."
	return ""

func host_start() -> bool:
	if not is_host() or started() or can_start() != "":
		return false
	var c := cfg()
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var seats := []
	var n := int(c.n)
	var strats := ["agresywny", "przewidujący", "ostrożny"]
	if c.tm:
		# miejsca naprzemiennie A, B, A, B (jak w grze na jednym telefonie)
		var by := {"A": [], "B": []}
		for u in c.pl:
			by[str(c.team.get(u, "A"))].append(u)
		for i in 4:
			var t := "A" if i % 2 == 0 else "B"
			var u: String = by[t].pop_front() if not by[t].is_empty() else ""
			seats.append({"u": u, "nk": nick_of(u) if u != "" else "Bot %d" % (i + 1), "tm": t, "st": strats[rng.randi() % 3]})
	else:
		for i in n:
			var u: String = c.pl[i] if i < c.pl.size() else ""
			seats.append({"u": u, "nk": nick_of(u) if u != "" else "Bot %d" % (i + 1), "tm": "", "st": strats[rng.randi() % 3]})
	_send("start", {"seed": "o%08x%08x" % [rng.randi(), rng.randi()], "seats": seats, "teams": bool(c.tm), "fog": bool(c.fog)})
	return true

# ——————————————————————————————— wybór postaci
func want_pick(chn: String) -> void:
	_send("~want", chn)

func picks() -> Dictionary:
	var p = fact(host_uid(), "~picks")
	return p if p is Dictionary else {}

func picks_done() -> bool:
	var s = start_info()
	return s != null and picks().size() >= s.seats.size()

func _host_picks() -> void:
	var s = start_info()
	if s == null:
		return
	var cur := picks().duplicate()
	var changed := false
	var taken: Array = cur.values()
	var humans_done := true
	for i in s.seats.size():
		var u := str(s.seats[i].u)
		if u == "" or cur.has(str(i)):
			continue
		var w = fact(u, "~want")
		if w != null and Rules.CHAR_ORDER.has(str(w)) and not taken.has(str(w)):
			cur[str(i)] = str(w)
			taken.append(str(w))
			changed = true
		else:
			humans_done = false
	if humans_done:
		var rnd := Combat.rng(str(s.seed) + ":bots")
		for i in s.seats.size():
			if str(s.seats[i].u) == "" and not cur.has(str(i)):
				var free := Rules.CHAR_ORDER.filter(func(c): return not taken.has(c))
				var c: String = free[int(floor(rnd.call() * free.size()))]
				cur[str(i)] = c
				taken.append(c)
				changed = true
	if changed:
		_send("~picks", cur)

# ——————————————————————————————— zobowiązania (r = 0 rozstawienie, r ≥ 1 rundy)
func _ckey(r: int, u: String) -> String:
	return "%s:%d:%s" % [code, r, u]

## Gra mówi, kogo oczekujemy w rundzie r (żywi ludzie – uid).
func begin_round(r: int, expected: Array) -> void:
	if not _rounds.has(r):
		_rounds[r] = {"exp": expected.duplicate(), "wait_key": "", "wait_t": now, "afk_self": false}

## Mój plan (dowolna wartość JSON) – zobowiązanie. Drugi raz w tej samej rundzie nic nie robi.
func commit(r: int, value) -> void:
	if mine("c%d" % r) != null or not ready():
		return
	var j := JSON.stringify(value)
	var salt := Crypto.new().generate_random_bytes(16).hex_encode()
	store.set_secret(code, str(r), j, salt)
	_send("c%d" % r, sha(salt + "|" + _ckey(r, uid) + "|" + j))

func committed(r: int) -> bool:
	return mine("c%d" % r) != null

## Mój zapisany plan (po odświeżeniu strony) albo null.
func my_value(r: int):
	var s = store.secret(code, str(r))
	if s == null or mine("c%d" % r) == null:
		return null
	return norm(JSON.parse_string(str(s.j)))

func lock(r: int):
	var l = fact(host_uid(), "L%d" % r)
	return l if l is Dictionary else null

## Zostałem uznany za nieobecnego (AFK) w rundzie r – moja postać stoi.
func afk_self(r: int) -> bool:
	if not _rounds.has(r):
		return false
	if _rounds[r].afk_self:
		return true
	var l = lock(r)
	return l != null and l.has(uid) and str(l[uid]) == ""

func _round_tick(r: int) -> void:
	var R: Dictionary = _rounds[r]
	var exp: Array = R.exp
	var l = lock(r)
	var missing := []
	for u in exp:
		if fact(u, "c%d" % r) == null:
			missing.append(u)
	# czas oczekiwania liczony od ostatniej zmiany listy brakujących
	var wk := ",".join(missing)
	if wk != R.wait_key:
		R.wait_key = wk
		R.wait_t = now
	var i_am := exp.has(uid)
	# ujawnienie: wszyscy oczekiwani się zobowiązali albo jest blokada gospodarza
	if i_am and committed(r) and mine("p%d" % r) == null and (missing.is_empty() or l != null):
		var s = store.secret(code, str(r))
		_send("p%d" % r, {"j": s.j, "s": s.s} if s != null else {"lost": 1})
	# AFK: wszyscy poza mną gotowi, a ja milczę AFK_MS – pusty plan (to robi mój klient, choćby człowiek odszedł)
	if i_am and not committed(r):
		if l != null:
			R.afk_self = true
		elif missing == [uid] and now - int(R.wait_t) >= AFK_MS:
			R.afk_self = true
			commit(r, [] if r > 0 else null)
	# gospodarz blokuje zestaw zobowiązań
	if is_host() and l == null:
		if missing.is_empty() or now - int(R.wait_t) >= AFK_MS + HOST_GRACE_MS:
			var lk := {}
			for u in exp:
				var c = fact(u, "c%d" % r)
				lk[u] = str(c) if c != null else ""
			_send("L%d" % r, lk)

## Plany wszystkich oczekiwanych w rundzie r ({uid: wartość}) albo null, jeśli jeszcze nie ma kompletu.
## AFK = null w wartości (gra zamienia na pusty plan / automatyczne rozstawienie). Oszustwo = null + cheat[uid].
func values(r: int):
	var l = lock(r)
	if l == null:
		return null
	var out := {}
	for u in l:
		var h := str(l[u])
		if h == "":
			out[u] = null
			continue
		var p = fact(u, "p%d" % r)
		if p == null:
			return null
		if p.get("lost", 0):
			out[u] = null
			continue
		var j := str(p.get("j", ""))
		if sha(str(p.get("s", "")) + "|" + _ckey(r, u) + "|" + j) != h:
			cheat[u] = true
			out[u] = null
			continue
		out[u] = norm(JSON.parse_string(j))
	return out

## Na kogo czekamy w rundzie r: {who:[uid], left: sekundy do AFK (-1 = brak odliczania)}.
func waiting(r: int) -> Dictionary:
	if not _rounds.has(r):
		return {"who": [], "left": -1}
	var R: Dictionary = _rounds[r]
	var l = lock(r)
	var who := []
	if l == null:
		for u in R.exp:
			if fact(u, "c%d" % r) == null:
				who.append(u)
	else:
		for u in l:
			if str(l[u]) != "" and fact(u, "p%d" % r) == null:
				who.append(u)
	var left := -1
	if l == null and not who.is_empty():
		var lim := AFK_MS if who.has(uid) or not is_host() else AFK_MS + HOST_GRACE_MS
		left = maxi(0, ceili((lim - (now - int(R.wait_t))) / 1000.0))
	if l == null and who.is_empty():
		who.append(host_uid())     # czekamy już tylko na blokadę gospodarza
	return {"who": who, "left": left}

# ——————————————————————————————— decyzje w trakcie rundy
func send_decision(r: int, key: String, v) -> void:
	_send("d%d|%s" % [r, key], v)

## Decyzja właściciela (albo domyślna gospodarza). {ok: bool, v}
func decision(r: int, key: String, owner: String, def) -> Dictionary:
	var k := "%d|%s" % [r, key]
	var d = facts.get(owner, {})
	if d.has("d" + k):
		_decs.erase(k)
		return {"ok": true, "v": norm(d["d" + k])}
	var x = facts.get(host_uid(), {})
	if x.has("x" + k):
		_decs.erase(k)
		return {"ok": true, "v": norm(x["x" + k])}
	if not _decs.has(k):
		_decs[k] = {"owner": owner, "def": def, "t": now}
	return {"ok": false, "v": null, "left": maxi(0, ceili((DEC_HOST_MS - (now - int(_decs[k].t))) / 1000.0))}

func _dec_tick(k: String) -> void:
	var D: Dictionary = _decs[k]
	if is_host() and now - int(D.t) >= DEC_HOST_MS and fact(uid, "x" + k) == null and fact(str(D.owner), "d" + k) == null:
		_send("x" + k, D.def)

# ——————————————————————————————— zgodność stanu
func report_hash(r: int, h: String) -> void:
	_hashes[r] = h
	if mine("h%d" % r) == null:
		_send("h%d" % r, h, false)

## Gracze, których skrót stanu po rundzie r różni się od mojego.
func check_hash(r: int) -> Array:
	var mh = _hashes.get(r)
	if mh == null:
		return []
	var bad := []
	for u in facts:
		var h = facts[u].get("h%d" % r)
		if h != null and str(h) != str(mh):
			bad.append(u)
	if not bad.is_empty():
		desync[r] = bad
	return bad

## Najdalsza runda, dla której mam już zobowiązanie (do szybkiego odtworzenia po powrocie).
func last_committed_round() -> int:
	var best := -1
	for k in facts.get(uid, {}):
		if str(k).begins_with("c") and str(k).substr(1).is_valid_int():
			best = maxi(best, int(str(k).substr(1)))
	return best

## Czy runda r jest już rozstrzygnięta w historii (skrót stanu od kogokolwiek) – gra przewija animacje.
func round_known(r: int) -> bool:
	for u in facts:
		if facts[u].has("h%d" % r):
			return true
	return false
