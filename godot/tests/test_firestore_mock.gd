## Test FirestoreRelay (HTTPClient) na lokalnej atrapie Firebase (bez internetu): logowanie anonimowe (signUp),
## odświeżanie tokenu (securetoken, w tym po wymuszonym 401), PATCH własnego dokumentu (reguły: tylko własny uid,
## tylko pola j/t/exp, j < 300 000), runQuery z filtrem t > …, odświeżenie strony gracza (ten sam refresh token =
## ten sam dokument). 3 klientów rozgrywa partię (NetRoom), stan musi być identyczny; liczymy odczyty.
## Uruchom: godot --headless --path godot --script res://tests/test_firestore_mock.gd
extends SceneTree

const PORT := 18941

var http := TCPServer.new()
var conns := []
var docs := {}             # "rooms/g-X/players/UID" -> {fields, t, upd}
var users := 0
var tokens := {}           # idToken -> uid
var refresh := {}          # refreshToken -> uid
var reads := 0
var writes := 0
var queries := 0
var force_401 := 0
var errors := []

func fail(s: String) -> void:
	print("BŁĄD: ", s)
	errors.append(s)

func _initialize() -> void:
	if http.listen(PORT, "127.0.0.1") != OK:
		print("Nie mogę otworzyć portu – pomijam")
		quit(0)
		return
	_run()

func _now_ms() -> int:
	return int(Time.get_unix_time_from_system() * 1000.0)

func _rfc(ms: int) -> String:
	return Time.get_datetime_string_from_unix_time(ms / 1000) + ".%03d123Z" % (ms % 1000)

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
		var txt: String = c.buf.get_string_from_ascii()
		var he := txt.find("\r\n\r\n")
		if he < 0:
			continue
		var head := txt.substr(0, he).split("\r\n")
		var line := head[0].split(" ")
		var clen := 0
		var auth := ""
		for h in head:
			if h.to_lower().begins_with("content-length:"):
				clen = int(h.substr(15).strip_edges())
			if h.to_lower().begins_with("authorization: bearer "):
				auth = h.substr(22).strip_edges()
		if c.buf.size() < he + 4 + clen:
			continue
		var body: String = c.buf.slice(he + 4, he + 4 + clen).get_string_from_utf8()
		c.buf = c.buf.slice(he + 4 + clen)
		_handle(tcp, line[0], line[1], body, auth)

func _handle(tcp: StreamPeerTCP, method: String, path: String, body: String, auth: String) -> void:
	if path.begins_with("/v1/accounts:signUp"):
		users += 1
		var uid := "fb%d" % users
		var tok := "tok%d_%d" % [users, randi()]
		tokens[tok] = uid
		refresh["rt" + uid] = uid
		_respond(tcp, 200, {"idToken": tok, "refreshToken": "rt" + uid, "localId": uid, "expiresIn": "3600"})
		return
	if path.begins_with("/v1/token"):
		var rt := body.get_slice("refresh_token=", 1).uri_decode()
		if not refresh.has(rt):
			_respond(tcp, 400, {"error": "INVALID_REFRESH_TOKEN"})
			return
		var tok := "tok_%s_%d" % [refresh[rt], randi()]
		tokens[tok] = refresh[rt]
		_respond(tcp, 200, {"id_token": tok, "refresh_token": rt, "user_id": refresh[rt], "expires_in": "3600"})
		return
	if not tokens.has(auth):
		_respond(tcp, 401, {"error": "UNAUTHENTICATED"})
		return
	if force_401 > 0:
		force_401 -= 1
		tokens.erase(auth)       # „token wygasł”
		_respond(tcp, 401, {"error": "UNAUTHENTICATED"})
		return
	var base := "/v1/projects/%s/databases/(default)/documents/" % FirestoreRelay.PROJECT
	if not path.begins_with(base):
		_respond(tcp, 404, {})
		return
	var rest := path.substr(base.length())
	if method == "PATCH":
		var parts := rest.split("/")
		if parts.size() != 4 or parts[2] != "players" or not parts[1].begins_with("g-"):
			_respond(tcp, 400, {})
			return
		if parts[3] != tokens[auth]:
			_respond(tcp, 403, {"error": "PERMISSION_DENIED"})
			fail("zapis do cudzego dokumentu")
			return
		var d = JSON.parse_string(body)
		var f: Dictionary = d.fields
		for k in f:
			if not k in ["j", "t", "exp"]:
				_respond(tcp, 403, {})
				fail("niedozwolone pole " + k)
				return
		if str(f.j.stringValue).length() >= 300000:
			fail("j za długie")
		writes += 1
		docs[rest] = {"fields": f, "t": int(f.t.integerValue), "upd": _now_ms()}
		_respond(tcp, 200, {"name": "projects/x/" + rest, "fields": f})
		return
	if method == "POST" and rest.ends_with(":runQuery"):
		queries += 1
		var coll := rest.trim_suffix(":runQuery") + "/players/"
		var q = JSON.parse_string(body).structuredQuery
		var thr := -1
		if q.has("where"):
			thr = int(q.where.fieldFilter.value.integerValue)
		var out := []
		var rt := _rfc(_now_ms())
		for k in docs:
			if k.begins_with(coll) and docs[k].t > thr:
				out.append({"document": {"name": "projects/x/databases/(default)/documents/" + k, "fields": docs[k].fields,
					"updateTime": _rfc(docs[k].upd)}, "readTime": rt})
		reads += maxi(1, out.size())
		if out.is_empty():
			out.append({"readTime": rt})
		_respond(tcp, 200, out)
		return
	_respond(tcp, 404, {})

func _respond(tcp: StreamPeerTCP, code: int, obj) -> void:
	var b := JSON.stringify(obj).to_utf8_buffer()
	tcp.put_data(("HTTP/1.1 %d X\r\nContent-Type: application/json\r\nContent-Length: %d\r\nConnection: keep-alive\r\n\r\n" % [code, b.size()]).to_utf8_buffer())
	tcp.put_data(b)

func _relay(st: NetStore) -> FirestoreRelay:
	var h := "http://127.0.0.1:%d" % PORT
	var r := FirestoreRelay.new(st, h, h, h)
	r.interval_ms = 300
	return r

func _run() -> void:
	var T = load("res://tests/test_online.gd")
	var hub := LoopbackRelay.Hub.new(1)
	var cl := []
	for i in 3:
		var c = T.Client.new("F%d" % i, hub, NetStore.memory("uf%d" % i), 0, 0)
		c.store.nick = "Fire%d" % i
		c.relay = _relay(c.store)
		c.room = NetRoom.new(c.store, c.relay)
		c.want_list = Rules.CHAR_ORDER.duplicate()
		if i == 1:
			c.want_list.reverse()
		cl.append(c)
	var code := "FKRT"
	cl[0].room.open(code, true)
	var t0 := Time.get_ticks_msec()
	var joined := 1
	var started := false
	var refreshed := false
	var forced := false
	while Time.get_ticks_msec() - t0 < 120000:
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
		if not forced and cl[0].m != null and cl[0].m.round >= 1:
			forced = true
			force_401 = 2
		# odświeżenie strony gracza 2 (ta sama pamięć = ten sam refresh token i uid)
		if not refreshed and cl[2].m != null and cl[2].m.round >= 2:
			refreshed = true
			var old = cl[2]
			var nc = T.Client.new(old.name, hub, old.store, 0, 0)
			nc.want_list = old.want_list
			nc.relay = _relay(old.store)
			nc.room = NetRoom.new(old.store, nc.relay)
			nc.room.open(code, false)
			cl[2] = nc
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
	if users != 3:
		fail("kont anonimowych: %d (po odświeżeniu powinien być ten sam uid)" % users)
	if not refreshed:
		fail("partia nie doszła do rundy 2 – brak testu odświeżenia")
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	print("firestore-atrapa: kont %d, zapisów %d, zapytań %d, odczytów %d (%.1f/s), dokumentów %d, %.1f s, wynik: %s" % [users, writes, queries,
		reads, reads / secs, docs.size(), secs, cl[0].m.winner_text() if cl[0].m else "?"])
	print("TEST FIRESTORE-ATRAPA " + ("OK" if errors.is_empty() else "BŁĘDY: %d" % errors.size()))
	quit(0 if errors.is_empty() else 1)
