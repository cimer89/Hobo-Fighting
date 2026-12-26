class_name NetChannel
extends RefCounted
## Kanał nad przekaźnikiem: łączy „fakty” w koperty, pilnuje limitu ntfy.sh, rozmiaru wiadomości i ponowień.
##   koperta:  {"u": uid, "n": numer, "f": [[klucz, wartość], …]}  (kompaktowy JSON)
##   > 3500 B: "Z" + base64(deflate(JSON)); nadal za duża – dzielimy fakty na kilka kopert, a pojedynczy wielki fakt
##             na części "K<uid>|<n>|<i>|<ile>|<kawałek>" (składane po stronie odbiorcy).
## Limit: wiadro żetonów (seria 30, potem 1 na 5 s – bezpiecznie poniżej ntfy.sh), fakty czekające w kolejce łączą się
## w jedną publikację. Fakty „leniwe” (np. skrót stanu) nie wywołują publikacji same – jadą z najbliższą albo po 8 s.
## Niezawodność: własna koperta, która nie wróciła echem w 12 s, jest wysyłana ponownie (ten sam numer = bez duplikatów).

const MAX_BYTES := 3500
const COALESCE_MS := 150
const LAZY_MS := 8000
const RESEND_MS := 12000
const RESEND_TRIES := 8
const BUCKET := 30.0
const REFILL_MS := 5000.0

var relay: NetRelay
var uid := ""
var seq := 0                     # ostatnio użyty numer koperty
var on_seq: Callable             # zapis numeru (NetStore), żeby po odświeżeniu nie zaczynać od zera
var tokens := BUCKET
var publishes := 0               # licznik publikacji (testy / diagnostyka)
var max_body := 0
var _tok_t := -1
var _urgent := []
var _lazy := []
var _urgent_t := 0
var _lazy_t := 0
var _unacked := {}               # n -> {body, t, tries}
var _seen := {}                  # "uid:n" -> true
var _chunks := {}                # "uid:n" -> {cnt, parts{}}
var _now := 0

func _init(r: NetRelay, my_uid: String) -> void:
	relay = r
	uid = my_uid

## Fakt do wysłania. urgent=false: poczeka na najbliższą publikację (maks. LAZY_MS).
func send(k: String, v, urgent := true) -> void:
	if urgent:
		if _urgent.is_empty():
			_urgent_t = _now
		_urgent.append([k, v])
	else:
		if _lazy.is_empty():
			_lazy_t = _now
		_lazy.append([k, v])

func pending() -> int:
	return _urgent.size() + _lazy.size() + _unacked.size()

## Zwraca odebrane koperty [{u, n, f}] (także własne – echo).
func poll(now_ms: int) -> Array:
	_now = now_ms
	if _tok_t < 0:
		_tok_t = now_ms
	tokens = minf(BUCKET, tokens + (now_ms - _tok_t) / REFILL_MS) if relay.rate_limited else BUCKET
	_tok_t = now_ms
	var out := []
	for body in relay.poll(now_ms):
		var env = _decode(str(body))
		if env == null:
			continue
		var key := "%s:%d" % [env.u, int(env.n)]
		if _seen.has(key):
			continue
		_seen[key] = true
		if str(env.u) == uid:
			_unacked.erase(int(env.n))
			if int(env.n) > seq:
				seq = int(env.n)
		out.append(env)
	_flush()
	_resend()
	return out

func _can_send() -> bool:
	return tokens >= 1.0 and relay.can_publish() and _now >= relay.throttled_until and relay.status != "off" and relay.history_loaded

func _flush() -> void:
	if _urgent.is_empty() and _lazy.is_empty():
		return
	var wait := COALESCE_MS if tokens >= 6.0 else 1500
	var due := (not _urgent.is_empty() and _now - _urgent_t >= wait) or (not _lazy.is_empty() and _now - _lazy_t >= LAZY_MS)
	if not due or not _can_send():
		return
	var facts := _urgent + _lazy
	_urgent = []
	_lazy = []
	for body in _pack(facts):
		_publish(body)

func _publish(body: String) -> void:
	relay.publish(body)
	tokens -= 1.0
	publishes += 1
	max_body = maxi(max_body, body.to_utf8_buffer().size())

func _resend() -> void:
	if not _can_send():
		return
	for n in _unacked.keys():
		var u: Dictionary = _unacked[n]
		if _now - int(u.t) >= RESEND_MS and int(u.tries) < RESEND_TRIES:
			u.t = _now
			u.tries = int(u.tries) + 1
			for b in u.bodies:
				_publish(b)
			return     # jedna na raz – oszczędzamy limit

func _next_n() -> int:
	seq += 1
	if on_seq.is_valid():
		on_seq.call(seq)
	return seq

## Fakty -> treści do opublikowania (każda ≤ MAX_BYTES).
func _pack(facts: Array) -> Array:
	var n := _next_n()
	var env := {"u": uid, "n": n, "f": facts}
	var bodies := _encode(env)
	if bodies.is_empty():
		seq -= 1
		if facts.size() > 1:
			var h := facts.size() / 2
			return _pack(facts.slice(0, h)) + _pack(facts.slice(h))
		bodies = _chunk(env)
	_unacked[n] = {"bodies": bodies, "t": _now, "tries": 0}
	return bodies

func _encode(env: Dictionary) -> Array:
	var plain := JSON.stringify(env)
	if plain.to_utf8_buffer().size() <= MAX_BYTES:
		return [plain]
	var z := "Z" + Marshalls.raw_to_base64(plain.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
	if z.length() <= MAX_BYTES:
		return [z]
	return []

func _chunk(env: Dictionary) -> Array:
	var z := "Z" + Marshalls.raw_to_base64(JSON.stringify(env).to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
	var part := MAX_BYTES - 64
	var cnt := ceili(float(z.length()) / part)
	var out := []
	for i in cnt:
		out.append("K%s|%d|%d|%d|%s" % [uid, int(env.n), i, cnt, z.substr(i * part, part)])
	return out

func _decode(body: String):
	if body.begins_with("K"):
		var p := body.substr(1).split("|", true, 4)
		if p.size() != 5:
			return null
		var key := "%s:%s" % [p[0], p[1]]
		if _seen.has(key):
			return null
		if not _chunks.has(key):
			_chunks[key] = {"cnt": int(p[3]), "parts": {}}
		var c: Dictionary = _chunks[key]
		c.parts[int(p[2])] = p[4]
		if c.parts.size() < int(c.cnt):
			return null
		var z := ""
		for i in int(c.cnt):
			z += str(c.parts.get(i, ""))
		_chunks.erase(key)
		return _decode(z)
	var txt := body
	if body.begins_with("Z"):
		var raw := Marshalls.base64_to_raw(body.substr(1))
		if raw.is_empty():
			return null
		txt = raw.decompress_dynamic(1 << 22, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()
	elif not body.begins_with("{"):
		return null
	var env = JSON.parse_string(txt)
	if not (env is Dictionary) or not env.has("u") or not env.has("n") or not (env.get("f") is Array):
		return null
	return env
