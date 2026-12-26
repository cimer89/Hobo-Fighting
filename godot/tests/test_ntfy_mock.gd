## Test NtfyRelay (HTTPClient + WebSocketPeer) na lokalnej atrapie serwera ntfy (bez internetu):
## historia (GET …/json?poll=1), publikacja (POST), na żywo (WebSocket …/ws?since=<id>), zerwanie połączenia
## i ponowne połączenie od ostatniego id, odpowiedź 429 (limit). Na tym 2–3 klientów rozgrywa partię (NetRoom).
## Uruchom: godot --headless --path godot --script res://tests/test_ntfy_mock.gd
extends SceneTree

const HTTP_PORT := 18931
const WS_PORT := 18932

var http := TCPServer.new()
var wss := TCPServer.new()
var conns := []          # [{tcp, buf}]
var wsc := []            # [{ws, topic, since, sent_hdr}]
var msgs := {}           # topic -> [{id, body, time}]
var next_id := 1
var posts := 0
var throttle_once := true
var kicked := 0
var errors := []

func fail(s: String) -> void:
	print("BŁĄD: ", s)
	errors.append(s)

func _initialize() -> void:
	if http.listen(HTTP_PORT, "127.0.0.1") != OK or wss.listen(WS_PORT, "127.0.0.1") != OK:
		print("Nie mogę otworzyć portów – pomijam")
		quit(0)
		return
	_run()

# ——— atrapa serwera ———
func _serve() -> void:
	while http.is_connection_available():
		conns.append({"tcp": http.take_connection(), "buf": PackedByteArray()})
	for c in conns.duplicate():
		var tcp: StreamPeerTCP = c.tcp
		tcp.poll()
		if tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			conns.erase(c)
			continue
		var n := tcp.get_available_bytes()
		if n > 0:
			c.buf.append_array(tcp.get_data(n)[1])
		var txt: String = c.buf.get_string_from_utf8()
		var he := txt.find("\r\n\r\n")
		if he < 0:
			continue
		var head := txt.substr(0, he).split("\r\n")
		var line := head[0].split(" ")
		var clen := 0
		for h in head:
			if h.to_lower().begins_with("content-length:"):
				clen = int(h.substr(15).strip_edges())
		var body_bytes: PackedByteArray = c.buf.slice(he + 4)
		if body_bytes.size() < clen:
			continue
		c.buf = c.buf.slice(he + 4 + clen)
		var path: String = line[1]
		var topic := path.substr(1).split("/")[0].split("?")[0]
		if line[0] == "GET":
			var out := ""
			for m in msgs.get(topic, []):
				out += JSON.stringify({"id": str(m.id), "time": m.time, "event": "message", "topic": topic, "message": m.body}) + "\n"
			_respond(tcp, 200, out)
		elif line[0] == "POST":
			if throttle_once and posts == 3:
				throttle_once = false
				_respond(tcp, 429, "{\"error\":\"limit\"}")
				continue
			posts += 1
			var body := body_bytes.slice(0, clen).get_string_from_utf8()
			if body.to_utf8_buffer().size() > 4096:
				fail("wiadomość > 4096 B")
			var m := {"id": next_id, "body": body, "time": int(Time.get_unix_time_from_system())}
			next_id += 1
			if not msgs.has(topic):
				msgs[topic] = []
			msgs[topic].append(m)
			for w in wsc:
				if w.topic == topic and w.ws.get_ready_state() == WebSocketPeer.STATE_OPEN:
					w.ws.send_text(JSON.stringify({"id": str(m.id), "time": m.time, "event": "message", "topic": topic, "message": body}))
			_respond(tcp, 200, JSON.stringify({"id": str(m.id)}))
	# WebSocket
	while wss.is_connection_available():
		var ws := WebSocketPeer.new()
		ws.accept_stream(wss.take_connection())
		wsc.append({"ws": ws, "topic": "", "since": "", "open": false})
	for w in wsc.duplicate():
		var ws: WebSocketPeer = w.ws
		ws.poll()
		var st := ws.get_ready_state()
		if st == WebSocketPeer.STATE_CLOSED:
			wsc.erase(w)
			continue
		if st == WebSocketPeer.STATE_OPEN and not w.open:
			w.open = true
			var url := ws.get_requested_url()
			var q := url.substr(url.find("/") if not url.begins_with("ws") else url.find("/", 8))
			w.topic = q.substr(1).split("/")[0]
			var since := q.substr(q.find("since=") + 6) if q.find("since=") >= 0 else ""
			ws.send_text(JSON.stringify({"id": "x", "event": "open", "topic": w.topic}))
			# zaległe po id (albo po czasie)
			for m in msgs.get(w.topic, []):
				var newer: bool = (m.id > int(since)) if since.is_valid_int() and int(since) < 1000000 else (since.is_valid_int() and m.time >= int(since))
				if newer:
					ws.send_text(JSON.stringify({"id": str(m.id), "time": m.time, "event": "message", "topic": w.topic, "message": m.body}))

func _respond(tcp: StreamPeerTCP, code: int, body: String) -> void:
	var b := body.to_utf8_buffer()
	var hdr := "HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: keep-alive\r\n\r\n" % [code, b.size()]
	tcp.put_data(hdr.to_utf8_buffer())
	tcp.put_data(b)

# ——— klienci ———
func _run() -> void:
	var T = load("res://tests/test_online.gd")
	var hub := LoopbackRelay.Hub.new(1)    # tylko do konstruktora Client
	var cl := []
	for i in 3:
		var c = T.Client.new("N%d" % i, hub, NetStore.memory("um%d" % i), 0, 0)
		c.store.nick = "Mock%d" % i
		c.relay = NtfyRelay.new("http://127.0.0.1:%d" % HTTP_PORT, "ws://127.0.0.1:%d" % WS_PORT)
		c.room = NetRoom.new(c.store, c.relay)
		c.want_list = Rules.CHAR_ORDER.duplicate()
		if i == 1:
			c.want_list.reverse()
		cl.append(c)
	var code := "MOCK"
	cl[0].room.open(code, true)
	var t0 := Time.get_ticks_msec()
	var joined := 1
	var started := false
	var kicked_at := false
	var state_log := ""
	while Time.get_ticks_msec() - t0 < 90000:
		await process_frame
		_serve()
		var now := Time.get_ticks_msec() - t0
		if joined < 3 and now > joined * 700:
			cl[joined].room.open(code, false)
			joined += 1
		var h = cl[0]
		if not started and h.room.ready() and h.room.cfg().pl.size() == 3:
			if int(h.room.cfg().n) != 3:
				h.room.host_set("n", 3)
			elif h.room.can_start() == "":
				started = h.room.host_start()
		# zerwanie wszystkich WebSocketów w trakcie partii
		if not kicked_at and cl[0].m != null and cl[0].m.round >= 2:
			kicked_at = true
			for w in wsc:
				w.ws.close()
			kicked += 1
		var done := true
		for c in cl:
			if c.room.ch != null:
				c.step(Time.get_ticks_msec())
			if c.state != "over":
				done = false
		if done:
			break
	for c in cl:
		if c.state != "over":
			fail("%s nie skończył (stan %s, runda %s, relay %s %s)" % [c.name, c.state, str(c.m.round if c.m else -1), c.relay.status, c.relay.error_text])
		elif NetGame.state_hash(c.m) != NetGame.state_hash(cl[0].m):
			fail("różny stan " + c.name)
	if not kicked_at:
		fail("partia nie doszła do rundy 2 – brak testu ponownego połączenia")
	print("ntfy-atrapa: publikacji %d, wiadomości %d, zerwania WS %d, %.1f s, wynik: %s" % [posts, next_id - 1, kicked,
		(Time.get_ticks_msec() - t0) / 1000.0, cl[0].m.winner_text() if cl[0].m else "?"])
	for c in cl:
		c.room.close()
	print("TEST NTFY-ATRAPA " + ("OK" if errors.is_empty() else "BŁĘDY: %d" % errors.size()))
	quit(0 if errors.is_empty() else 1)
