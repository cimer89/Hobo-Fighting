class_name NetStore
extends RefCounted
## Trwała pamięć gracza online: tożsamość (uid), nick, sekrety zobowiązań (sól + plan) i numer ostatniej wiadomości w pokoju.
## Dzięki temu po odświeżeniu strony / ponownym uruchomieniu aplikacji wracamy do pokoju jako ten sam gracz.
##   web      – sessionStorage karty przeglądarki (dwie karty = dwóch graczy, odświeżenie zachowuje gracza); nick w localStorage
##   Android  – plik user://online.json
##   testy    – pamięć (NetStore.memory())

const FILE := "user://online.json"
const KEY := "hfgd_online"
const NICK_KEY := "hfgd_nick"

var backend := "file"      # file | web | memory
var data := {}

static func memory(uid := "") -> NetStore:
	var s := NetStore.new()
	s.backend = "memory"
	s.data = {"uid": uid if uid != "" else _new_uid(), "nick": "", "rooms": {}}
	return s

static func open() -> NetStore:
	var s := NetStore.new()
	s.backend = "web" if OS.has_feature("web") else "file"
	s._load()
	return s

static func _new_uid() -> String:
	var c := Crypto.new()
	return "u" + c.generate_random_bytes(6).hex_encode()

func _load() -> void:
	var txt := ""
	if backend == "web":
		var v = JavaScriptBridge.eval("(function(){try{return sessionStorage.getItem('%s')||''}catch(e){return ''}})()" % KEY, true)
		txt = str(v) if v != null else ""
	elif FileAccess.file_exists(FILE):
		var f := FileAccess.open(FILE, FileAccess.READ)
		if f:
			txt = f.get_as_text()
	var d = JSON.parse_string(txt) if txt != "" else null
	data = d if d is Dictionary else {}
	if not data.has("uid") or str(data.uid) == "":
		data["uid"] = _new_uid()
	if not data.has("rooms") or not (data.rooms is Dictionary):
		data["rooms"] = {}
	if backend == "web":
		var n = JavaScriptBridge.eval("(function(){try{return localStorage.getItem('%s')||''}catch(e){return ''}})()" % NICK_KEY, true)
		if n != null and str(n) != "":
			data["nick"] = str(n)
	if not data.has("nick"):
		data["nick"] = ""
	_prune()
	save()

## Stare pokoje (ponad 2 doby) wylatują – ntfy.sh i tak trzyma wiadomości 12 h.
func _prune() -> void:
	var now := int(Time.get_unix_time_from_system())
	for code in data.rooms.keys():
		if now - int(data.rooms[code].get("t", 0)) > 2 * 86400:
			data.rooms.erase(code)

func save() -> void:
	var txt := JSON.stringify(data)
	match backend:
		"web":
			JavaScriptBridge.eval("(function(){try{sessionStorage.setItem('%s',%s)}catch(e){}})()" % [KEY, JSON.stringify(txt)], true)
			JavaScriptBridge.eval("(function(){try{localStorage.setItem('%s',%s)}catch(e){}})()" % [NICK_KEY, JSON.stringify(str(data.nick))], true)
		"file":
			var f := FileAccess.open(FILE, FileAccess.WRITE)
			if f:
				f.store_string(txt)

var uid: String:
	get: return str(data.uid)

var nick: String:
	get: return str(data.get("nick", ""))
	set(v):
		data["nick"] = v
		save()

func room(code: String) -> Dictionary:
	if not data.rooms.has(code):
		data.rooms[code] = {"sec": {}, "n": 0, "done": false, "t": int(Time.get_unix_time_from_system())}
	return data.rooms[code]

func set_secret(code: String, key: String, j: String, salt: String) -> void:
	room(code).sec[key] = {"j": j, "s": salt}
	save()

func secret(code: String, key: String):
	return room(code).sec.get(key)

func set_seq(code: String, n: int) -> void:
	room(code)["n"] = n
	room(code)["t"] = int(Time.get_unix_time_from_system())
	save()

func seq(code: String) -> int:
	return int(room(code).get("n", 0))

## Ostatni pokój, do którego można wrócić (gra nie skończona).
func last_room() -> String:
	var c := str(data.get("last", ""))
	if c != "" and data.rooms.has(c) and not data.rooms[c].get("done", false):
		return c
	return ""

func set_last(code: String) -> void:
	data["last"] = code
	room(code)
	save()

func set_done(code: String) -> void:
	room(code)["done"] = true
	save()
