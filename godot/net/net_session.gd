class_name NetSession
extends Control
## Sesja online w grze: trzyma NetRoom (przekaźnik ntfy.sh), co klatkę go „tyka”, pokazuje pasek stanu połączenia
## i jest dla GameFlow „źródłem” planów i decyzji graczy zdalnych (lokalny gracz / bot / zdalny gracz).
## GameFlow woła te funkcje w miejscach oznaczonych `# NET` – bez sieci (net == null) gra działa jak dawniej.

signal changed

var store: NetStore
var room: NetRoom
var flow                         # GameFlow
var start := {}
var mem := {}                    # pamięć botów w Mgle (BotFog)
var last_res = null              # wynik poprzedniej rundy (widok planowania w Mgle)
var fog := false
var placed := false
var wake := false                # ekrany online czekają na zmiany pokoju (flow._pick("net"))
var _ver := -1
var _status := ""
var _tick_s := -1
var _bar: Label
var _tl := []                    # oś Mgły dla bieżącego wyniku (Fog.timeline)
var _local_dec := {}             # decyzja lokalna w toku: {t, value}
var _catch := false
var _reported_bad := {}
var _cheat_told := {}
var _last_check := 0

## Tylko testy (game/dev_online.gd): flow -> {relay, store} zamiast ntfy.sh i pamięci na dysku.
static var factory: Callable

static func store_for(flow) -> NetStore:
	if factory.is_valid():
		return factory.call(flow).store
	return NetStore.open()

static func create(relay: NetRelay = null, st: NetStore = null, flow = null) -> NetSession:
	var s := NetSession.new()
	s.store = st if st else NetStore.open()
	if relay == null and factory.is_valid():
		relay = factory.call(flow).relay
	s.room = NetRoom.new(s.store, relay if relay else FirestoreRelay.new(s.store))   # NtfyRelay.new() – alternatywa
	return s

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# poziomy pasek stanu u góry (bez zawijania – inaczej przy zerowej szerokości rysował się litera pod literą)
	_bar = HoboTheme.label("", 19, HoboTheme.INK)
	_bar.autowrap_mode = TextServer.AUTOWRAP_OFF
	_bar.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_bar.clip_text = true
	_bar.add_theme_constant_override("outline_size", 6)
	_bar.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_bar.offset_left = 12
	_bar.offset_right = -12
	_bar.offset_top = maxf(6.0, HoboTheme.SAFE_TOP - 44)
	_bar.offset_bottom = _bar.offset_top + 34
	add_child(_bar)

var _hidden := false
var _hid_t := 0

func _process(_d: float) -> void:
	var now := Time.get_ticks_msec()
	# odpytywanie serwera: częściej, gdy czekamy na innych; rzadziej przy planowaniu i ukrytej karcie (limit odczytów)
	if OS.has_feature("web") and now - _hid_t > 2000:
		_hid_t = now
		_hidden = bool(JavaScriptBridge.eval("document.hidden", true))
	room.relay.interval_ms = 6000 if _hidden else (2500 if _planning else 1000)
	room.tick(now)
	var st := status_text()
	if room.ver != _ver or st != _status:
		_ver = room.ver
		_status = st
		_bar.text = st
		_bar.add_theme_color_override("font_color", status_color())
		changed.emit()
		if wake and flow:
			wake = false
			flow._pick.call_deferred("net")
	if flow and flow.m != null and not start.is_empty():
		_game_tick(now)

func attach(f) -> void:
	flow = f
	if not f.screen_ready.is_connected(_on_screen):
		f.screen_ready.connect(_on_screen)

func _on_screen(kind: String) -> void:
	# przewijanie po powrocie: ekrany „dalej” klikamy sami
	if _catch and kind in ["reveal", "summary", "results"]:
		flow._pick.call_deferred("go" if kind == "reveal" else "next")

func open(code: String, as_host: bool) -> void:
	room.open(code, as_host)

func close(leave := false) -> void:
	room.close(leave)

# ——————————————————————————————— stan połączenia
func status_text() -> String:
	var r := room.relay
	if room.code == "":
		return ""
	match r.status:
		"online":
			var s := "● Pokój %s · połączono" % room.code
			if not room.desync.is_empty():
				s += " · ROZJAZD STANU!"
			if _planning and flow and flow.m != null:
				var w := room.waiting(flow.m.round)
				if w.who == [room.uid] and int(w.left) >= 0:
					s = "⏱ Wszyscy czekają na twój plan – %d s do AFK" % int(w.left)
			return s
		"connecting":
			return "◌ Pokój %s · łączenie…" % room.code + (" (" + r.error_text + ")" if r.error_text != "" else "")
		"error":
			return "✖ " + r.error_text
	return ""

func status_color() -> Color:
	match room.relay.status:
		"online": return HoboTheme.OK if room.desync.is_empty() else HoboTheme.HIT
		"connecting": return HoboTheme.GOLD
		"error": return HoboTheme.HIT
	return HoboTheme.MUTE

# ——————————————————————————————— partia
func make_match() -> Match:
	start = room.start_info()
	fog = bool(start.fog)
	var m := NetGame.make_match(start, room.picks())
	room.begin_round(0, NetGame.expected(m, start))
	return m

func local_pid() -> String:
	return NetGame.pid_of(start, room.uid)

func is_local(pid: String) -> bool:
	return pid == local_pid()

func viewers(m: Match) -> Array:
	return Fog.viewers(m, local_pid()) if fog and local_pid() != "" else []

func _game_tick(now: int) -> void:
	var m: Match = flow.m
	if placed and not m.over():
		room.begin_round(m.round, NetGame.expected(m, start))
	# AFK: własny gracz nie zdążył – przerwij planowanie
	if placed and room.afk_self(m.round) and flow.has_method("_pick") and _planning:
		_planning = false
		flow._pick("net_afk")
	# lokalna decyzja (Ciotka / Refleks) – po AFK_MS wybór domyślny
	if not _local_dec.is_empty() and now - int(_local_dec.t) >= NetRoom.AFK_MS:
		var v = _local_dec.value
		_local_dec = {}
		flow._pick(["hex", v] if v != null else "stay")
	# przewijanie rund rozegranych pod nieobecność (po odświeżeniu / powrocie)
	var catching := placed and room.mine("h%d" % m.round) != null and not _reported.has(m.round)
	if catching:
		Engine.time_scale = 40.0
		_catch = true
	elif _catch:
		_catch = false
		Engine.time_scale = flow.base_scale
	if now - _last_check > 2000:
		_last_check = now
		for r in range(maxi(0, m.round - 3), m.round + 1):
			var bad := room.check_hash(r)
			if not bad.is_empty() and not _reported_bad.has(r):
				_reported_bad[r] = true
				flow.hud.show_popup("ROZJAZD STANU GRY", "Inny wynik rundy %d u: %s" % [r, ", ".join(bad.map(func(u): return room.nick_of(u)))], 4.0)

var _reported := {}

func catching_up() -> bool:
	return _catch

var _planning := false

## Rozstawienie: czy pytać lokalnego gracza (po odświeżeniu – już wybrał).
func should_ask_place(pid: String) -> bool:
	return is_local(pid) and not room.committed(0) and not room.afk_self(0)

## Po rozstawieniu lokalnym: zobowiązanie, czekanie na wszystkich, rozstawienie ludzi + automatyczne dla reszty.
func sync_placement(f) -> void:
	var m: Match = f.m
	var me = m.player(local_pid())
	if me != null and me.pos != null and not room.committed(0):
		room.commit(0, me.pos)
	var vals = await _wait_values(f, 0, "ROZSTAWIENIE")
	for p in m.players:
		p.pos = null
	NetGame.apply_placement(m, start, vals)
	if me != null and f.units.has(me.id):
		var u = f.units[me.id]
		if not Eng.same(u.hex, me.pos):
			u.hex = Eng.hx(me.pos)
			u.position = f.board.pos_of(u.hex)
	_reported[0] = true
	room.report_hash(0, NetGame.state_hash(m))
	placed = true

## Mgła po rozstawieniu / na początku planowania: widać tylko swoich (i to, co ujawniła poprzednia runda).
func fog_planning(f) -> void:
	if not fog:
		return
	var view := Fog.planning_view(f.m, last_res, viewers(f.m))
	_apply_view(f, view, true)

func _apply_view(f, view: Dictionary, instant := false) -> void:
	for id in f.units:
		var u = f.units[id]
		var vis: bool = view.has(id)
		if vis and not Eng.same(u.hex, view[id]):
			u.hex = Eng.hx(view[id])
			u.position = f.board.pos_of(u.hex)
		u.set_fog_hidden(not vis, instant)
	for id in f.sheep:
		f.sheep[id].set_fog_hidden(not view.has(Fog.sheep_key(id)), instant)
	for id in f.drones:
		f.drones[id].visible = view.has(id) or view.has(Fog.drone_key(id))

## Planowanie: true = lokalny gracz ma jeszcze wybrać plan tej rundy.
func need_plan(m: Match) -> bool:
	room.begin_round(m.round, NetGame.expected(m, start))
	var need := not room.committed(m.round) and not room.afk_self(m.round)
	_planning = need
	return need

func commit_plan(m: Match, plan: Array) -> void:
	_planning = false
	if not room.afk_self(m.round):
		room.commit(m.round, plan)

func bot_plan(m: Match, p: Dictionary) -> Array:
	return NetGame.bot_plan(m, p, fog, mem)

## Czeka na plany wszystkich ludzi (ujawnione i sprawdzone) i wpisuje je do partii.
func sync_plans(f) -> void:
	var m: Match = f.m
	room.begin_round(m.round, NetGame.expected(m, start))
	var vals = await _wait_values(f, m.round, "RUNDA %d" % m.round)
	NetGame.apply_plans(m, start, vals)
	for u in room.cheat:
		if not _cheat_told.has(u):
			_cheat_told[u] = true
			f.hud.show_popup("OSZUSTWO WYKRYTE", "%s zmienił plan po zobowiązaniu – jego ruch przepada." % room.nick_of(u), 3.0)
	for u in vals:
		if vals[u] == null and u != room.uid and not room.cheat.has(u):
			f.hud.show_popup("BRAK RUCHU", "%s nie zdążył (AFK) – stoi w miejscu." % room.nick_of(u), 2.0)
	if vals.get(room.uid, 1) == null:
		f.hud.show_popup("ZA PÓŹNO", "Nie zdążyłeś z planem – twoja postać stoi.", 2.0)

func _wait_values(f, r: int, title: String):
	var shown := ""
	while true:
		var v = room.values(r)
		if v != null:
			f.hud.bottom_clear()
			return v
		var w := room.waiting(r)
		var txt := _wait_text(w)
		if txt != shown:
			shown = txt
			f.hud.bottom_clear()
			f.hud.bottom_add(HoboTheme.title(title, 40))
			var l := HoboTheme.label(txt, 26, HoboTheme.INK)
			l.name = "NetWait"
			f.hud.bottom_add(l)
		await get_tree().create_timer(0.25 * Engine.time_scale).timeout

func _wait_text(w: Dictionary) -> String:
	if w.who.is_empty():
		return "Ujawnianie planów…"
	var names := []
	for u in w.who:
		names.append(room.nick_of(u) + ("" if room.online(u) else " (rozłączony?)"))
	var s := "Czekam na: " + ", ".join(names)
	if int(w.left) >= 0:
		s += "\nAFK za %d s – potem postać stoi w miejscu." % int(w.left)
	return s

# ——————————————————————————————— decyzje (Ciotka / Refleks)
## true = pytamy lokalnego gracza teraz (i odliczamy AFK); false = decyzja przyjdzie z sieci / od bota / z historii.
func ask_local(m: Match, d: Dictionary, res: Dictionary) -> bool:
	var owner := NetGame.dec_owner(d)
	if not is_local(owner):
		return false
	if room.mine("d%d|%s" % [m.round, NetGame.dec_key(d)]) != null:
		return false
	_local_dec = {"t": Time.get_ticks_msec(), "value": NetGame.dec_default(m, d, res, fog, mem)}
	return true

func send_decision(m: Match, d: Dictionary, v) -> void:
	_local_dec = {}
	room.send_decision(m.round, NetGame.dec_key(d), v)

## Decyzja bota / gracza zdalnego / moja z historii.
func remote_decision(f, d: Dictionary, res: Dictionary):
	var m: Match = f.m
	var def = NetGame.dec_default(m, d, res, fog, mem)
	var owner := NetGame.dec_owner(d)
	var u := NetGame.uid_of(start, owner)
	if u == "":
		return def
	var shown := false
	while true:
		var r := room.decision(m.round, NetGame.dec_key(d), u, def)
		if r.ok:
			if shown:
				f._play_panel()
			return r.v if NetGame.dec_valid(d, r.v) else def
		if not shown:
			shown = true
			f.hud.bottom_clear()
			var what := "CIOTKA: PRZESUNIĘCIE" if d.kind == "push" else "REFLEKS: UNIK"
			f.hud.bottom_add(HoboTheme.title(what, 38))
			var l := HoboTheme.label("", 26, HoboTheme.INK)
			l.name = "NetWait"
			f.hud.bottom_add(l)
		var l2 = f.hud.bottom_box.get_node_or_null("NetWait")
		if l2:
			l2.text = "Decyduje %s…%s" % [room.nick_of(u), "" if room.online(u) else " (rozłączony – za %d s wybór automatyczny)" % int(r.get("left", 0))]
		await get_tree().create_timer(0.25 * Engine.time_scale).timeout

# ——————————————————————————————— rozstrzygnięcie i Mgła w odtwarzaniu
## Po każdym m.resolve(dec) (przed animacją): oś widoczności dla mojego gracza.
func fog_timeline(m: Match, res: Dictionary) -> void:
	_tl = Fog.timeline(res, m, viewers(m)) if fog else []

## Przed apply(): pamięć botów w Mgle, wynik do widoku planowania.
func observe(m: Match, res: Dictionary) -> void:
	NetGame.observe(m, res, fog, mem)
	last_res = res

## Po apply(): skrót stanu do kontroli zgodności.
func after_round(m: Match) -> void:
	_reported[m.round] = true
	room.report_hash(m.round, NetGame.state_hash(m))

func fog_show(i: int) -> bool:
	return _tl.is_empty() or i >= _tl.size() or _tl[i].mode == Fog.SHOW

## Zdarzenie niewidoczne dla mnie: stan widoku zmieniam po cichu, bez animacji. true = pomiń animację.
func fog_skip(f, i: int, e: Dictionary) -> bool:
	if fog_show(i):
		return false
	var t: Dictionary = _tl[i]
	var id := str(e.get("id", ""))
	var u = f.units.get(id)
	match e.k:
		"move", "knock", "push", "charge":
			if u and e.get("to") != null:
				u.hex = Eng.hx(e.to)
				if t.mode == Fog.VANISH:
					u.set_fog_hidden(true)
				else:
					u.position = f.board.pos_of(u.hex)
		"smove", "scharge":
			var sv = f.sheep.get(id)
			if sv and e.get("to") != null:
				var to = e.from if e.get("back", false) else e.to
				sv.hex = Eng.hx(to)
				sv.position = f.board.pos_of(sv.hex)
		"summon":
			var sv2 = f._ensure_sheep(id, Eng.hx(e.to))
			sv2.set_fog_hidden(true, true)
		"sheephit":
			f._remove_sheep(id)
		"dmg":
			var n := int(e.get("n", 1))
			f.anim_hp[id] = int(f.anim_hp.get(id, 5)) - n
			if u:
				u.set_hp(maxi(0, f.anim_hp[id]))
			f.hud.set_portrait_hp(id, maxi(0, f.anim_hp[id]))
		"out":
			f._log(f._nm(id) + " odpada z gry")
			f._remove_drone(id)
	fog_after(f, i)
	return true

## Po zdarzeniu: kto jest teraz widoczny + błysk ujawnionych pól.
func fog_after(f, i: int) -> void:
	if _tl.is_empty() or i >= _tl.size():
		return
	var t: Dictionary = _tl[i]
	_apply_view(f, t.units)
	for c in t.cells:
		f.fxl.reveal(c)

func finished() -> void:
	store.set_done(room.code)
