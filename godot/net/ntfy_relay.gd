class_name NtfyRelay
extends NetRelay
## Przekaźnik przez publiczny serwer ntfy.sh (HTTPS, bez konta i konfiguracji) – działa w buildzie web i na Androidzie.
##   publikacja:  POST https://ntfy.sh/<temat>   (treść = tekst ≤ 3500 B; większe ntfy zamienia w załączniki)
##   historia:    GET  https://ntfy.sh/<temat>/json?poll=1&since=12h   (ntfy.sh trzyma wiadomości 12 h)
##   na żywo:     WebSocket wss://ntfy.sh/<temat>/ws?since=<ostatnie id>   (po zerwaniu – ponowne połączenie od ostatniego id)
## Limit ntfy.sh: ok. 60 publikacji serią, potem ~1 na 5 s na adres IP – łączeniem wiadomości zajmuje się NetChannel.
## HTTPClient i WebSocketPeer są „odpytywane” w poll(), więc klasa nie potrzebuje węzłów sceny.

const HOST := "https://ntfy.sh"
const WS_HOST := "wss://ntfy.sh"
const HTTP_TIMEOUT := 20000
const WATCHDOG := 80000        # ntfy wysyła keepalive co 45 s; cisza dłużej = zerwane połączenie
const MAX_TRIES := 5

var host := HOST
var ws_host := WS_HOST
var _hist := _Http.new()
var _pub := _Http.new()
var _ws: WebSocketPeer
var _ws_state := "none"         # none | connecting | open | wait
var _ws_retry_at := 0
var _ws_backoff := 1000
var _last_id := ""
var _since_time := 0            # gdy brak id: od kiedy (unix s)
var _last_rx := 0
var _hist_state := "none"       # none | run | done | wait
var _hist_retry_at := 0
var _queue := []                # treści do wysłania
var _tries := 0
var _pub_retry_at := 0
var _got := []
var _now := 0

func _init(h := HOST, wsh := WS_HOST) -> void:
	host = h
	ws_host = wsh
	_hist.host = host
	_pub.host = host

func open(t: String) -> void:
	close()
	topic = t
	status = "connecting"
	error_text = ""
	history_loaded = false
	_last_id = ""
	_since_time = int(Time.get_unix_time_from_system()) - 12 * 3600
	_hist_state = "none"
	_ws_state = "none"
	_queue.clear()

func close() -> void:
	if _ws:
		_ws.close()
	_ws = null
	_ws_state = "none"
	_hist.abort()
	_pub.abort()
	status = "off"
	topic = ""

func publish(body: String) -> void:
	_queue.append(body)

func can_publish() -> bool:
	return _queue.is_empty() and _pub.state != "run"

func poll(now_ms: int) -> Array:
	_now = now_ms
	if topic == "":
		return []
	_step_history()
	_step_ws()
	_step_publish()
	var out := _got
	_got = []
	return out

# ——— historia (raz na początku) ———
func _step_history() -> void:
	match _hist_state:
		"none":
			_hist_state = "run"
			_hist.start(HTTPClient.METHOD_GET, "/%s/json?poll=1&since=12h" % topic, "", _now)
		"wait":
			if _now >= _hist_retry_at:
				_hist_state = "none"
		"run":
			_hist.poll(_now)
			if _hist.state == "done":
				if _hist.code == 200:
					for line in _hist.resp.get_string_from_utf8().split("\n"):
						_on_json(line)
					_hist_state = "done"
					history_loaded = true
					if _last_id == "":
						_since_time = int(Time.get_unix_time_from_system()) - 10
				else:
					_fail_hist("HTTP %d" % _hist.code)
			elif _hist.state == "error":
				_fail_hist(_hist.err)

func _fail_hist(why: String) -> void:
	status = "error"
	error_text = "Brak połączenia z serwerem gry (%s). Sprawdź internet." % why
	_hist_state = "wait"
	_hist_retry_at = _now + 4000

# ——— na żywo: WebSocket ———
func _step_ws() -> void:
	if _hist_state != "done":
		return
	match _ws_state:
		"none":
			_ws = WebSocketPeer.new()
			_ws.inbound_buffer_size = 1 << 20
			_ws.max_queued_packets = 8192
			var since := _last_id if _last_id != "" else str(_since_time)
			var e := _ws.connect_to_url("%s/%s/ws?since=%s" % [ws_host, topic, since])
			if e != OK:
				_ws_wait("błąd %d" % e)
				return
			_ws_state = "connecting"
			_last_rx = _now
			if status != "error":
				status = "connecting"
		"wait":
			if _now >= _ws_retry_at:
				_ws_state = "none"
		"connecting", "open":
			_ws.poll()
			var st := _ws.get_ready_state()
			if st == WebSocketPeer.STATE_OPEN:
				if _ws_state != "open":
					_ws_state = "open"
					_ws_backoff = 1000
				if status != "online" and _tries < MAX_TRIES:
					status = "online"
					error_text = ""
				while _ws.get_available_packet_count() > 0:
					_last_rx = _now
					_on_json(_ws.get_packet().get_string_from_utf8())
				if _now - _last_rx > WATCHDOG:
					_ws.close()
					_ws_wait("cisza")
			elif st == WebSocketPeer.STATE_CLOSED:
				_ws_wait("zamknięte %d" % _ws.get_close_code())
			elif _ws_state == "connecting" and _now - _last_rx > HTTP_TIMEOUT:
				_ws.close()
				_ws_wait("timeout")

func _ws_wait(why: String) -> void:
	_ws_state = "wait"
	_ws_retry_at = _now + _ws_backoff
	_ws_backoff = mini(_ws_backoff * 2, 15000)
	status = "connecting"
	error_text = "Utracono połączenie (%s) – łączę ponownie…" % why

func _on_json(line: String) -> void:
	line = line.strip_edges()
	if line == "":
		return
	var m = JSON.parse_string(line)
	if not (m is Dictionary):
		return
	if m.has("id") and str(m.get("event", "")) == "message":
		_last_id = str(m.id)
	if str(m.get("event", "")) == "message" and m.has("message"):
		_got.append(str(m.message))

# ——— publikacja ———
func _step_publish() -> void:
	if _pub.state == "run":
		_pub.poll(_now)
		if _pub.state == "done":
			if _pub.code >= 200 and _pub.code < 300:
				_queue.pop_front()
				_tries = 0
				if status == "error" and _hist_state == "done":
					status = "online" if _ws_state == "open" else "connecting"
					error_text = ""
			elif _pub.code == 429:
				throttled_until = _now + 10000
				_pub_retry_at = throttled_until
			else:
				_pub_fail("HTTP %d" % _pub.code)
		elif _pub.state == "error":
			_pub_fail(_pub.err)
		return
	if _queue.is_empty() or _now < _pub_retry_at or _hist_state != "done":
		return
	_pub.start(HTTPClient.METHOD_POST, "/" + topic, _queue[0], _now)

func _pub_fail(why: String) -> void:
	_tries += 1
	if _tries >= MAX_TRIES:
		# poddajemy się z tą wiadomością – NetChannel ponowi ją, jeśli nie wróci echem
		_queue.pop_front()
		_tries = 0
		status = "error"
		error_text = "Nie udało się wysłać ruchu (%s). Sprawdź internet." % why
	_pub_retry_at = _now + 1500 * maxi(1, _tries)


## Jedno zapytanie HTTP naraz na jednym HTTPClient (połączenie keep-alive używane ponownie).
class _Http extends RefCounted:
	var c := HTTPClient.new()
	var host := ""
	var state := "idle"     # idle | run | done | error
	var phase := ""         # connecting | requesting | body
	var method := 0
	var path := ""
	var body := ""
	var code := 0
	var resp := PackedByteArray()
	var err := ""
	var t0 := 0
	var headers := PackedStringArray()   # puste = domyślne (text/plain przy POST)
	var _conn_host := ""

	func start(m: int, p: String, b: String, now: int, hd := PackedStringArray()) -> void:
		method = m; path = p; body = b; headers = hd
		code = 0; resp = PackedByteArray(); err = ""; t0 = now
		state = "run"
		c.poll()
		if c.get_status() == HTTPClient.STATUS_CONNECTED and _conn_host == host:
			_send()
		else:
			c.close()
			# "https://ntfy.sh" albo "http://127.0.0.1:18931" (atrapa w testach)
			var h := host
			var port := -1
			var sch := h.find("://")
			var rest := h.substr(sch + 3) if sch >= 0 else h
			if rest.contains(":"):
				port = int(rest.get_slice(":", 1))
				h = h.substr(0, h.length() - rest.length()) + rest.get_slice(":", 0)
			_conn_host = host
			var e := c.connect_to_host(h, port)
			if e != OK:
				_err("connect %d" % e)
			else:
				phase = "connecting"

	func abort() -> void:
		c.close()
		state = "idle"

	func _send() -> void:
		var hd := headers
		if hd.is_empty() and method == HTTPClient.METHOD_POST:
			hd = PackedStringArray(["Content-Type: text/plain"])
		var e := c.request(method, path, hd, body)
		if e != OK:
			_err("request %d" % e)
		else:
			phase = "requesting"

	func _err(s: String) -> void:
		err = s
		state = "error"
		c.close()

	func poll(now: int) -> void:
		if state != "run":
			return
		if now - t0 > NtfyRelay.HTTP_TIMEOUT:
			_err("timeout")
			return
		c.poll()
		var st := c.get_status()
		if st in [HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR]:
			_err("status %d" % st)
			return
		match phase:
			"connecting":
				if st == HTTPClient.STATUS_CONNECTED:
					_send()
				elif st == HTTPClient.STATUS_DISCONNECTED:
					_err("rozłączono")
			"requesting":
				if st == HTTPClient.STATUS_BODY:
					code = c.get_response_code()
					phase = "body"
					_read()
				elif st == HTTPClient.STATUS_CONNECTED:
					code = c.get_response_code()
					state = "done"
				elif st == HTTPClient.STATUS_DISCONNECTED:
					_err("rozłączono")
			"body":
				_read()

	func _read() -> void:
		while c.get_status() == HTTPClient.STATUS_BODY:
			var ch := c.read_response_body_chunk()
			if ch.is_empty():
				c.poll()
				if c.get_status() == HTTPClient.STATUS_BODY:
					return    # czekamy na resztę
				break
			resp.append_array(ch)
		state = "done"
