class_name FirestoreRelay
extends NetRelay
## Przekaźnik przez Firebase Firestore (REST) – domyślny transport gry online (web i Android).
## Projekt jak w wersji JS (src/js/online/config.js). Pokój = kolekcja rooms/g-<KOD>/players, każdy gracz ma JEDEN
## dokument (id = uid Firebase) z polami: j – JSON listy wszystkich jego treści (kopert NetChannel; „Z”+deflate+base64,
## gdy duży), t – czas zapisu (ms, zegar serwera szacowany z readTime), exp – wygaśnięcie (+2 dni, TTL sprząta).
## Reguły pozwalają pisać tylko do własnego dokumentu i tylko pola j, t, exp (j < 300 000 znaków).
##   logowanie:  anonimowe (identitytoolkit accounts:signUp), odświeżanie tokenu (securetoken) – refresh token w NetStore,
##               więc po odświeżeniu karty to ten sam dokument
##   wysyłka:    PATCH własnego dokumentu (łączenie co ~0,3 s; lista treści tylko rośnie)
##   odbiór:     runQuery t > (ostatni readTime − 4 s), co interval_ms (NetSession: 1 s czekanie / 2,5 s planowanie /
##               rzadziej przy ukrytej karcie); co 20 s pełne zapytanie (zabezpieczenie); pusty wynik = 1 odczyt

const API_KEY := "AIzaSyDMFaOYCo92QBrqqDyqHbKEtTPgUsGdu8Q"
const PROJECT := "hobo-fighting-74cc3"
const FS := "https://firestore.googleapis.com"
const AUTH := "https://identitytoolkit.googleapis.com"
const TOKEN := "https://securetoken.googleapis.com"
const PREFIX := "g-"
const MARGIN_MS := 4000
const FULL_EVERY_MS := 20000
const WRITE_GAP_MS := 300
const MAX_J := 290000

var store: NetStore
var room_doc := ""                # rooms/g-XXXX
var fb_uid := ""
var _id_token := ""
var _token_exp := 0
var _auth := NtfyRelay._Http.new()
var _read := NtfyRelay._Http.new()
var _write := NtfyRelay._Http.new()
var _auth_state := "none"         # none | run | ok | wait
var _auth_retry := 0
var _mine := []                   # moje treści (lista w dokumencie)
var _mine_set := {}
var _pending := []                # wysłane przed odczytem historii
var _dirty := false
var _last_write := -100000
var _write_tries := 0
var _write_retry := 0
var _seen := {}                   # id dokumentu -> ile treści już oddano
var _next_poll := 0
var _last_full := -100000
var _read_ms := 0                 # ostatni readTime serwera (ms)
var _offset := 0                  # zegar serwera − mój zegar (ms)
var _offset_ok := false
var _query_full := false
var _got := []
var _now := 0

var auth_host := AUTH
var token_host := TOKEN

## fs/auth/token – tylko testy (atrapa serwera); domyślnie prawdziwe adresy Google.
func _init(st: NetStore, fs := FS, auth := AUTH, token := TOKEN) -> void:
	store = st
	rate_limited = false
	auth_host = auth
	token_host = token
	_auth.host = auth
	_read.host = fs
	_write.host = fs

func open(t: String) -> void:
	topic = t
	room_doc = "rooms/" + PREFIX + t.trim_prefix(NetRoom.TOPIC_PREFIX).to_upper()
	status = "connecting"
	error_text = ""
	history_loaded = false
	_mine.clear(); _mine_set.clear(); _pending.clear(); _seen.clear()
	_dirty = false
	_next_poll = 0
	_last_full = -100000

func close() -> void:
	_read.abort()
	_write.abort()
	status = "off"
	topic = ""

func can_publish() -> bool:
	return true

func publish(body: String) -> void:
	if _mine_set.has(body):
		return
	if not history_loaded:
		_pending.append(body)
		return
	_mine_set[body] = true
	_mine.append(body)
	_dirty = true

func poll(now_ms: int) -> Array:
	_now = now_ms
	if topic == "":
		return []
	_step_auth()
	if _auth_state == "ok":
		_step_read()
		_step_write()
	var out := _got
	_got = []
	return out

func _base() -> String:
	return "/v1/projects/%s/databases/(default)/documents" % PROJECT

func _hdr() -> PackedStringArray:
	return PackedStringArray(["Content-Type: application/json", "Authorization: Bearer " + _id_token])

# ——————————————————————————— logowanie anonimowe
func _step_auth() -> void:
	match _auth_state:
		"none":
			var rt := str(store.data.get("fb_rt", ""))
			_auth_state = "run"
			if rt != "":
				_auth.host = token_host
				_auth.start(HTTPClient.METHOD_POST, "/v1/token?key=" + API_KEY, "grant_type=refresh_token&refresh_token=" + rt.uri_encode(),
					_now, PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]))
			else:
				_auth.host = auth_host
				_auth.start(HTTPClient.METHOD_POST, "/v1/accounts:signUp?key=" + API_KEY, "{\"returnSecureToken\":true}",
					_now, PackedStringArray(["Content-Type: application/json"]))
		"run":
			_auth.poll(_now)
			if _auth.state == "done":
				var d = JSON.parse_string(_auth.resp.get_string_from_utf8())
				if _auth.code == 200 and d is Dictionary:
					_id_token = str(d.get("idToken", d.get("id_token", "")))
					var rt2 := str(d.get("refreshToken", d.get("refresh_token", "")))
					fb_uid = str(d.get("localId", d.get("user_id", "")))
					_token_exp = _now + (int(d.get("expiresIn", d.get("expires_in", "3600"))) - 300) * 1000
					store.data["fb_rt"] = rt2
					store.data["fb_uid"] = fb_uid
					store.save()
					_auth_state = "ok"
				elif _auth.host == token_host and _auth.code >= 400 and _auth.code < 500:
					# token unieważniony – nowe konto anonimowe
					store.data["fb_rt"] = ""
					_auth_state = "none"
				else:
					_auth_fail("logowanie HTTP %d" % _auth.code)
			elif _auth.state == "error":
				_auth_fail("logowanie: " + _auth.err)
		"wait":
			if _now >= _auth_retry:
				_auth_state = "none"
		"ok":
			if _now >= _token_exp:
				_auth_state = "none"     # odświeżenie tokenu (refresh token)

func _auth_fail(why: String) -> void:
	status = "error"
	error_text = "Brak połączenia z serwerem gry (%s). Sprawdź internet." % why
	_auth_state = "wait"
	_auth_retry = _now + 4000

# ——————————————————————————— odbiór
func _step_read() -> void:
	if _read.state == "run":
		_read.poll(_now)
		if _read.state == "done":
			if _read.code == 200:
				_on_query(_read.resp.get_string_from_utf8())
			elif _read.code == 401 or _read.code == 403:
				_auth_state = "none"
				_set_err("odczyt HTTP %d" % _read.code)
			else:
				_set_err("odczyt HTTP %d" % _read.code)
			_next_poll = _now + interval_ms
		elif _read.state == "error":
			_set_err("odczyt: " + _read.err)
			_next_poll = _now + maxi(interval_ms, 2000)
		return
	if _now < _next_poll:
		return
	_query_full = not history_loaded or _now - _last_full >= FULL_EVERY_MS or not _offset_ok
	var q := {"from": [{"collectionId": "players"}]}
	if not _query_full:
		q["where"] = {"fieldFilter": {"field": {"fieldPath": "t"}, "op": "GREATER_THAN", "value": {"integerValue": str(_read_ms - MARGIN_MS)}}}
	_read.start(HTTPClient.METHOD_POST, "%s/%s:runQuery" % [_base(), room_doc], JSON.stringify({"structuredQuery": q}), _now, _hdr())

func _set_err(why: String) -> void:
	status = "connecting"
	error_text = "Problem z połączeniem (%s) – ponawiam…" % why

func _on_query(txt: String) -> void:
	var arr = JSON.parse_string(txt)
	if not (arr is Array):
		_set_err("zła odpowiedź")
		return
	for it in arr:
		if not (it is Dictionary):
			continue
		if it.has("readTime"):
			var rt := _ms(str(it.readTime))
			if rt > 0:
				_read_ms = maxi(_read_ms, rt)
				_offset = rt - Time.get_ticks_msec() if not _offset_ok else int(lerp(float(_offset), float(rt - Time.get_ticks_msec()), 0.2))
				_offset_ok = true
		var doc = it.get("document")
		if not (doc is Dictionary):
			continue
		var name := str(doc.get("name", ""))
		var id := name.get_slice("/", name.get_slice_count("/") - 1)
		var j := str(doc.get("fields", {}).get("j", {}).get("stringValue", ""))
		var list = _unpack(j)
		if not (list is Array):
			continue
		var from := int(_seen.get(id, 0))
		if list.size() < from:
			from = 0
		for k in range(from, list.size()):
			_got.append(str(list[k]))
		_seen[id] = list.size()
		if id == fb_uid and not history_loaded:
			for b in list:
				if not _mine_set.has(str(b)):
					_mine_set[str(b)] = true
					_mine.append(str(b))
	if _query_full:
		_last_full = _now
	if not history_loaded:
		history_loaded = true
		for b in _pending:
			publish(b)
		_pending.clear()
	status = "online"
	error_text = ""

static func _unpack(j: String):
	if j == "":
		return []
	var txt := j
	if j.begins_with("Z"):
		var raw := Marshalls.base64_to_raw(j.substr(1))
		txt = raw.decompress_dynamic(1 << 24, FileAccess.COMPRESSION_DEFLATE).get_string_from_utf8()
	return JSON.parse_string(txt)

## "2026-12-26T21:03:04.123456Z" -> ms od epoki
static func _ms(s: String) -> int:
	var main := s.get_slice(".", 0).trim_suffix("Z")
	var frac := s.get_slice(".", 1).trim_suffix("Z") if s.contains(".") else "0"
	var sec := int(Time.get_unix_time_from_datetime_string(main))
	return sec * 1000 + int((frac + "000").substr(0, 3))

# ——————————————————————————— wysyłka
func _step_write() -> void:
	if _write.state == "run":
		_write.poll(_now)
		if _write.state == "done":
			if _write.code >= 200 and _write.code < 300:
				_write_tries = 0
			else:
				_write_failed("zapis HTTP %d" % _write.code)
				if _write.code == 401 or _write.code == 403:
					_auth_state = "none"
		elif _write.state == "error":
			_write_failed("zapis: " + _write.err)
		return
	if not _dirty or not history_loaded or _now - _last_write < WRITE_GAP_MS or _now < _write_retry or not _offset_ok:
		return
	_dirty = false
	_last_write = _now
	var j := JSON.stringify(_mine)
	if j.length() > 60000:
		j = "Z" + Marshalls.raw_to_base64(j.to_utf8_buffer().compress(FileAccess.COMPRESSION_DEFLATE))
	if j.length() > MAX_J:
		status = "error"
		error_text = "Za dużo danych w pokoju (limit dokumentu)."
		return
	var t := Time.get_ticks_msec() + _offset
	var exp := Time.get_datetime_string_from_unix_time(int(Time.get_unix_time_from_system()) + 2 * 86400) + "Z"
	var body := {"fields": {"j": {"stringValue": j}, "t": {"integerValue": str(t)}, "exp": {"timestampValue": exp}}}
	_write.start(HTTPClient.METHOD_PATCH, "%s/%s/players/%s" % [_base(), room_doc, fb_uid], JSON.stringify(body), _now, _hdr())

func _write_failed(why: String) -> void:
	_dirty = true
	_write_tries += 1
	_write_retry = _now + mini(1000 * _write_tries, 8000)
	if _write_tries >= 3:
		status = "error"
		error_text = "Nie udało się wysłać ruchu (%s). Ponawiam…" % why
