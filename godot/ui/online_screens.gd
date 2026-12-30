class_name OnlineScreens
## Ekrany gry online (wygląd jak ui/screens.gd, motyw HoboTheme, cele dotykowe ≥ 88 px) i przebieg przed partią:
## menu GRA ONLINE → załóż pokój / dołącz (kod) → lobby (kod do przekazania, gracze, ustawienia gospodarza) →
## wybór postaci (unikalne – rozstrzyga gospodarz) → start partii w GameFlow (flow.net = sesja).
## Przyciski wołają pick.call(wartość); sesja budzi ekran wartością "net" przy każdej zmianie w pokoju.

const MIN_TAP := 96

## Cały przebieg przed partią. Zwraca sesję gotową do gry albo null (powrót do menu).
## first = "join": od razu ekran dołączania kodem (przycisk „Dołącz kodem” w menu).
static func run(flow, first := "") -> NetSession:
	var store := NetSession.store_for(flow)
	var code_hint := _url_code()
	while true:
		var resume := store.last_room()
		var v
		if code_hint != "" and store.data.rooms.has(code_hint) and not store.data.rooms[code_hint].get("done", false):
			v = ["resume", store.nick]    # link do pokoju, w którym już jestem (np. odświeżona karta gospodarza)
			resume = code_hint
			code_hint = ""
		elif code_hint != "":
			v = ["join", store.nick]      # link z kodem (?pokoj=ABCD) – od razu dołączanie
		elif first == "join":
			v = ["join", store.nick]      # „Dołącz kodem” z menu
			first = ""
		else:
			flow._set_overlay(menu(flow._pick, store.nick, resume, store))
			v = await flow._ask("online_menu")
		if str(v) == "back":
			return null
		if not (v is Array) or not (v[0] in ["create", "join", "resume"]):
			continue
		var nk := str(v[1]).strip_edges().substr(0, 14)
		if nk != "":
			store.nick = nk
		var code := ""
		var host := false
		match v[0]:
			"create":
				code = NetRoom.new_code()
				host = true
			"resume":
				code = resume
			"join":
				if code_hint != "" and store.nick != "":
					code = code_hint          # z linku i ze znanym nickiem – bez dodatkowego ekranu
				else:
					code = await _ask_code(flow, code_hint, store)
				code_hint = ""
				if code == "":
					continue
		if store.nick == "":
			store.nick = "Gracz"
		var s := NetSession.create(null, store, flow)
		flow.add_child(s)
		s.attach(flow)
		var ok = await _connect(flow, s, code, host)
		if ok == "retry_code":
			s.close()
			s.queue_free()
			# kolizja kodu przy zakładaniu – nowy kod
			var s2 := NetSession.create(null, store, flow)
			flow.add_child(s2)
			s2.attach(flow)
			s = s2
			ok = await _connect(flow, s, NetRoom.new_code(), true)
		if ok != "ok":
			s.close(true)
			s.queue_free()
			continue
		var res = await _lobby(flow, s)
		if res == "game":
			return s
		s.close(true)
		s.queue_free()
	return null

static func _url_code() -> String:
	if not OS.has_feature("web"):
		return ""
	var q = JavaScriptBridge.eval("(function(){try{return new URLSearchParams(location.search).get('pokoj')||''}catch(e){return ''}})()", true)
	return NetRoom.clean_code(str(q)) if q != null else ""

static func _ask_code(flow, hint: String, store: NetStore) -> String:
	var txt := hint
	while true:
		flow._set_overlay(join(flow._pick, txt, store))
		var v = await flow._ask("online_join")
		if v is Array and v[0] == "code":
			var c := NetRoom.clean_code(str(v[1]))
			if v.size() > 2 and str(v[2]).strip_edges() != "":
				store.nick = str(v[2]).strip_edges().substr(0, 14)
			if c.length() == 4:
				return c
			txt = c
		elif str(v) == "back":
			return ""
	return ""

## Link z kodem (?pokoj=ABCD): GameFlow od razu otwiera grę online (raz na uruchomienie).
static var _link_used := false
static func take_link() -> bool:
	if _link_used:
		return false
	_link_used = true
	return _url_code() != ""

## Web: prawdziwe pole <input> przeglądarki nałożone dokładnie na LineEdit.
## Dotknięcie trafia wprost w element strony, więc klawiatura telefonu (też iPhone/Safari) otwiera się
## natywnie; tekst wraca do LineEdit (text_changed) co klatkę. (prompt() bywał blokowany na iOS.)
static func _web_input(ed: LineEdit, title: String) -> void:
	if not OS.has_feature("web"):
		return
	var wf := _WebField.new()
	wf.ed = ed
	wf.title = title
	ed.add_child(wf)

class _WebField extends Node:
	var ed: LineEdit
	var title := ""
	var id := ""
	var _last := ""
	var _push := false

	func _ready() -> void:
		id = "hfin%d" % get_instance_id()
		var upper := ed.max_length == 4
		var js := """(function(){
var i=document.createElement('input');i.id=%s;i.type='text';i.autocomplete='off';i.setAttribute('autocorrect','off');
i.autocapitalize=%s;i.spellcheck=false;i.maxLength=%d;i.value=%s;i.placeholder=%s;i.enterKeyHint='done';
var s=i.style;s.position='fixed';s.zIndex='1000';s.background='transparent';s.border='none';s.outline='none';
s.color='#F4EEE4';s.textAlign='center';s.fontWeight='800';s.fontFamily='system-ui,-apple-system,Segoe UI,Roboto,sans-serif';
s.padding='0';s.margin='0';s.boxSizing='border-box';s.webkitAppearance='none';s.borderRadius='0';s.caretColor='#F5B83D';
s.letterSpacing=%s;s.display='none';
i.addEventListener('keydown',function(e){if(e.key==='Enter'){i.blur();}});
document.body.appendChild(i);})()""" % [JSON.stringify(id), JSON.stringify("characters" if upper else "words"),
			ed.max_length if ed.max_length > 0 else 64, JSON.stringify(ed.text),
			JSON.stringify(ed.placeholder_text if ed.placeholder_text != "" else title),
			JSON.stringify("0.18em" if upper else "normal")]
		JavaScriptBridge.eval(js, true)
		_last = ed.text
		ed.editable = false
		ed.focus_mode = Control.FOCUS_NONE
		ed.add_theme_color_override("font_color", Color(0, 0, 0, 0))
		ed.add_theme_color_override("font_uneditable_color", Color(0, 0, 0, 0))
		ed.add_theme_color_override("font_placeholder_color", Color(0, 0, 0, 0))
		ed.add_theme_color_override("caret_color", Color(0, 0, 0, 0))

	func _process(_d: float) -> void:
		if ed == null or id == "":
			return
		var shown := ed.is_visible_in_tree()
		var xf := ed.get_viewport().get_final_transform() * ed.get_global_transform_with_canvas()
		var tl: Vector2 = xf * Vector2.ZERO
		var br: Vector2 = xf * ed.size
		var fs := float(ed.get_theme_font_size("font_size")) * xf.get_scale().y
		# wpisz bieżący tekst LineEdit z powrotem do pola (np. po zamianie na wielkie litery)
		var js := """(function(){var i=document.getElementById(%s);if(!i)return null;
if(!%s){i.style.display='none';return i.value;}
var c=document.querySelector('canvas');var r=c.getBoundingClientRect();var k=r.width/(c.width||r.width);
i.style.display='block';i.style.left=(r.left+%f*k)+'px';i.style.top=(r.top+%f*k)+'px';
i.style.width=(%f*k)+'px';i.style.height=(%f*k)+'px';i.style.fontSize=Math.max(16,%f*k*0.9)+'px';
var want=%s;if(want!==null&&i.value!==want){i.value=want;}
return i.value;})()""" % [JSON.stringify(id), "true" if shown else "false", tl.x, tl.y, br.x - tl.x, br.y - tl.y, fs,
			JSON.stringify(ed.text) if (_push or ed.text != _last) else "null"]
		_push = false
		var v = JavaScriptBridge.eval(js, true)
		if v is String and v != _last:
			var t: String = v
			if ed.max_length > 0:
				t = t.substr(0, ed.max_length)
			_last = t
			ed.text = t
			ed.text_changed.emit(t)
			if ed.text != t:
				_push = true   # obsługa text_changed zmieniła tekst (np. wielkie litery) – odeślij do pola
			_last = ed.text

	func _exit_tree() -> void:
		if id != "":
			JavaScriptBridge.eval("(function(){var i=document.getElementById(%s);if(i){i.blur();i.remove();}})()" % JSON.stringify(id), true)
			id = ""

## Łączenie z pokojem: czekamy na historię tematu (i fakt założenia pokoju).
static func _connect(flow, s: NetSession, code: String, host: bool) -> String:
	s.open(code, host)
	var t0 := Time.get_ticks_msec()
	while true:
		var r := s.room
		if r.ready():
			if host and r.collision:
				return "retry_code"
			if r.room_exists():
				if r.started() and r.my_seat() < 0:
					flow._set_overlay(info(flow._pick, "POKÓJ " + code, "W tym pokoju gra już trwa.\nZałóż nowy pokój albo poproś o nowy kod.", "WRÓĆ"))
					await flow._ask("online_info")
					return "no"
				if not r.started() and r.cfg().pl.size() >= NetRoom.MAX_PLAYERS and not r.cfg().pl.has(r.uid) and not r.is_host():
					flow._set_overlay(info(flow._pick, "POKÓJ " + code, "Pokój jest pełny (4 graczy).", "WRÓĆ"))
					await flow._ask("online_info")
					return "no"
				return "ok"
		var msg := "Łączę z pokojem %s…" % code
		if r.ready() and not r.room_exists():
			msg = "Nie widzę pokoju %s.\nSprawdź kod – czekam, aż gospodarz się pojawi…" % code
		elif r.relay.status == "error":
			msg = r.relay.error_text
		if Time.get_ticks_msec() - t0 > 4000 and not r.ready():
			msg += "\n(jeśli trwa długo, sprawdź internet)"
		flow._set_overlay(wait_screen(flow._pick, "POKÓJ " + code, msg))
		s.wake = true
		var v = await flow._ask("online_connect")
		if str(v) == "back":
			return "no"
	return "no"

## Lobby + wybór postaci. "game" = partia startuje, "leave" = wyjście.
static func _lobby(flow, s: NetSession) -> String:
	var r := s.room
	while not r.started():
		flow._set_overlay(lobby(flow._pick, r))
		s.wake = true
		var v = await flow._ask("online_lobby")
		if str(v) == "back":
			return "leave"
		if str(v) == "copy":
			DisplayServer.clipboard_set(r.code)
			Sfx.play("select", 0.6)
		elif str(v) == "copy_link":
			DisplayServer.clipboard_set(_link(r.code))
			Sfx.play("select", 0.6)
		elif str(v) == "start":
			if r.host_start():
				Sfx.play("confirm")
		elif v is Array:
			match v[0]:
				"n": r.host_set("n", v[1])
				"tm": r.host_set("tm", v[1])
				"fog": r.host_set("fog", v[1])
				"bots": r.host_set("bots", v[1])
				"team": r.host_toggle_team(v[1])
	# wybór postaci
	var sel := ""
	var note := ""
	while not r.picks_done():
		var seat := r.my_seat()
		var mine = r.picks().get(str(seat))
		var want = r.mine("~want")
		var taken := []
		for k in r.picks():
			if k != str(seat):
				taken.append(r.picks()[k])
		if mine == null and (want == null or taken.has(want)):
			if want != null and taken.has(want):
				note = "%s – ktoś był szybszy. Wybierz inną postać." % Eng.short_name(str(want))
			if sel == "" or taken.has(sel):
				for c in Eng.ALL_CH:
					if not taken.has(c):
						sel = c
						break
			var team := str(r.start_info().seats[seat].tm) if r.start_info().teams else ""
			var scr: Control = Screens.select(flow._pick, "WYBIERZ POSTAĆ", sel, taken, team)
			if note != "":
				var nl := HoboTheme.label(note, 24, HoboTheme.HIT)
				nl.set_anchors_preset(Control.PRESET_TOP_WIDE)
				nl.offset_top = HoboTheme.SAFE_TOP - 40
				nl.offset_bottom = HoboTheme.SAFE_TOP + 10
				scr.add_child(nl)
			flow._set_overlay(scr)
			s.wake = true
			var v = await flow._ask("select", {"taken": taken, "sel": sel})
			if v is Array and v[0] == "ch":
				sel = v[1]
				Sfx.play("select", 0.7)
			elif str(v) == "ok" and not taken.has(sel):
				r.want_pick(sel)
				note = ""
				Sfx.play("confirm")
		else:
			flow._set_overlay(picks_screen(flow._pick, r))
			s.wake = true
			var v2 = await flow._ask("online_picks")
			if str(v2) == "back":
				return "leave"
	s.wake = false
	return "game"

static func _link(code: String) -> String:
	if OS.has_feature("web"):
		var href = JavaScriptBridge.eval("location.origin+location.pathname", true)
		if href != null:
			return "%s?pokoj=%s" % [str(href), code]
	return code

# ——————————————————————————————— ekrany
static func _modern_root(title: String, sub: String) -> Array:
	var r := Screens._root(ModernTheme.BG)
	ModernTheme.background(r)
	r.add_child(ModernTheme._grad_rect([0.0, 1.0], [Color(ModernTheme.BG, 0.72), Color(ModernTheme.BG, 0.92)]))
	var v := Screens._column(r, HoboTheme.SAFE_TOP + 70, 18)
	v.get_parent().add_theme_constant_override("margin_left", 32)
	v.get_parent().add_theme_constant_override("margin_right", 32)
	v.add_child(ModernTheme.label("GRA ONLINE", 18, ModernTheme.ACCENT, true))
	v.add_child(ModernTheme.label(title, 56, ModernTheme.TEXT, true))
	if sub != "":
		v.add_child(ModernTheme.label(sub, 22, ModernTheme.SUB))
	return [r, v]

static func menu(pick: Callable, nick: String, resume: String, store: NetStore = null) -> Control:
	var rv := _modern_root("Graj ze znajomymi", "2–4 graczy na swoich telefonach, także 2 na 2. Bez kont i konfiguracji – wystarczy kod pokoju.")
	var r: Control = rv[0]
	var v: VBoxContainer = rv[1]
	var back := ModernTheme.icon_button("back", pick, "back")
	back.position = Vector2(24, HoboTheme.SAFE_TOP - 50)
	r.add_child(back)
	Screens._spacer(v, 10)
	v.add_child(ModernTheme.label("Twój nick", 22, ModernTheme.SUB))
	var ed := LineEdit.new()
	ed.text = nick
	ed.placeholder_text = "np. Piotr"
	ed.max_length = 14
	ed.custom_minimum_size = Vector2(0, 100)
	ed.add_theme_font_size_override("font_size", 40)
	ed.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ed.virtual_keyboard_enabled = true
	ed.select_all_on_focus = true
	_style_edit(ed)
	_web_input(ed, "Twój nick")
	if store:
		ed.text_changed.connect(func(t: String): store.nick = t.strip_edges().substr(0, 14))
	v.add_child(ed)
	Screens._spacer(v)
	var nop := func(_v): pass
	var items := []
	if resume != "":
		var b0 := ModernTheme.card("Wróć do gry  %s" % resume, "po rozłączeniu / odświeżeniu", "ik_cofnij", false, nop, null)
		b0.pressed.connect(func(): pick.call(["resume", ed.text]))
		items.append(b0)
	var b1 := ModernTheme.card("Załóż pokój", "dostaniesz kod dla znajomych", "ik_przekaz_telefon", true, nop, null)
	b1.pressed.connect(func(): pick.call(["create", ed.text]))
	items.append(b1)
	var b2 := ModernTheme.card("Dołącz do pokoju", "wpisz kod od gospodarza", "ik_ruch", false, nop, null)
	b2.pressed.connect(func(): pick.call(["join", ed.text]))
	items.append(b2)
	for it in items:
		v.add_child(it)
	ModernTheme.enter(items, 1)
	return r

static func _style_edit(ed: LineEdit) -> void:
	ed.add_theme_stylebox_override("normal", ModernTheme.sb(ModernTheme.GLASS_HI, Color(1, 1, 1, 0.22), 22, 1))
	ed.add_theme_stylebox_override("focus", ModernTheme.sb(ModernTheme.GLASS_HI, ModernTheme.ACCENT, 22, 2))
	ed.add_theme_font_override("font", ModernTheme.f_bold())
	ed.add_theme_color_override("font_color", ModernTheme.TEXT)
	ed.add_theme_color_override("font_placeholder_color", Color(ModernTheme.SUB, 0.6))
	ed.add_theme_color_override("caret_color", ModernTheme.ACCENT)

static func join(pick: Callable, txt: String, store: NetStore = null) -> Control:
	var rv := _modern_root("Dołącz do pokoju", "")
	var r: Control = rv[0]
	var v: VBoxContainer = rv[1]
	var nk := LineEdit.new()
	nk.text = store.nick if store else ""
	nk.placeholder_text = "Twój nick"
	nk.max_length = 14
	nk.custom_minimum_size = Vector2(0, 96)
	nk.add_theme_font_size_override("font_size", 40)
	nk.alignment = HORIZONTAL_ALIGNMENT_CENTER
	_style_edit(nk)
	_web_input(nk, "Twój nick")
	v.add_child(ModernTheme.label("Twój nick", 22, ModernTheme.SUB))
	v.add_child(nk)
	v.add_child(ModernTheme.label("Kod pokoju od gospodarza (4 litery)", 22, ModernTheme.SUB))
	var ed := LineEdit.new()
	ed.text = txt
	ed.placeholder_text = "KOD"
	ed.max_length = 4
	ed.custom_minimum_size = Vector2(0, 190)
	ed.add_theme_font_size_override("font_size", 130)
	ed.add_theme_font_override("font", HoboTheme.font_title)
	ed.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ed.virtual_keyboard_enabled = true
	ed.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_DEFAULT
	ed.context_menu_enabled = false
	_style_edit(ed)
	ed.add_theme_font_override("font", HoboTheme.font_title)
	_web_input(ed, "Kod pokoju (4 litery)")
	v.add_child(ed)
	var go := ModernTheme.pill_button("Dołącz", func(_v): pass, null, true, 108)
	go.add_theme_font_size_override("font_size", 34)
	go.disabled = txt.length() != 4
	# wielkie litery, tylko dozwolone znaki (bez mylących I/O/0/1…)
	ed.text_changed.connect(func(t: String):
		var c := NetRoom.clean_code(t)
		if c != t:
			ed.text = c
			ed.caret_column = c.length()
		go.disabled = c.length() != 4)
	ed.text_submitted.connect(func(t: String): pick.call(["code", t, nk.text]))
	go.pressed.connect(func(): pick.call(["code", ed.text, nk.text]))
	v.add_child(go)
	v.add_child(ModernTheme.label("Dotknij pola, żeby wpisać.", 20, ModernTheme.SUB, false, HORIZONTAL_ALIGNMENT_CENTER))
	Screens._spacer(v)
	var back := ModernTheme.icon_button("back", pick, "back")
	back.position = Vector2(24, HoboTheme.SAFE_TOP - 50)
	r.add_child(back)
	return r

static func wait_screen(pick: Callable, title: String, msg: String) -> Control:
	var r := Screens._root()
	var v := Screens._column(r, HoboTheme.SAFE_TOP + 160, 30)
	v.add_child(HoboTheme.title(title, 78))
	v.add_child(HoboTheme.label(msg, 30, HoboTheme.INK))
	var sp := _Spinner.new()
	sp.custom_minimum_size = Vector2(120, 120)
	sp.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(sp)
	Screens._spacer(v)
	var back := HoboTheme.button("ANULUJ", "ghost", MIN_TAP)
	back.pressed.connect(pick.bind("back"))
	v.add_child(back)
	return r

static func info(pick: Callable, title: String, msg: String, btn: String) -> Control:
	var r := Screens._root()
	var v := Screens._column(r, HoboTheme.SAFE_TOP + 200, 30)
	v.add_child(HoboTheme.title(title, 78))
	v.add_child(HoboTheme.label(msg, 30, HoboTheme.INK))
	Screens._spacer(v)
	var b := HoboTheme.button(btn, "go", 110)
	b.pressed.connect(pick.bind("back"))
	v.add_child(b)
	return r

static func lobby(pick: Callable, room: NetRoom) -> Control:
	var r := Screens._root()
	var v := Screens._column(r, HoboTheme.SAFE_TOP + 10, 14)
	var c := room.cfg()
	var host := room.is_host()
	v.add_child(HoboTheme.label("KOD POKOJU – przekaż znajomym", 24, HoboTheme.MUTE))
	var code_l := HoboTheme.title(" ".join(room.code.split("")), 128, HoboTheme.GOLD)
	v.add_child(code_l)
	var row := HBoxContainer.new()
	var cp := HoboTheme.button("KOPIUJ KOD", "go", MIN_TAP, 30)
	cp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cp.pressed.connect(pick.bind("copy"))
	row.add_child(cp)
	if OS.has_feature("web"):
		var cl := HoboTheme.button("KOPIUJ LINK", "normal", MIN_TAP, 30)
		cl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cl.pressed.connect(pick.bind("copy_link"))
		row.add_child(cl)
	var back := HoboTheme.button("WYJDŹ", "ghost", MIN_TAP, 26)
	back.custom_minimum_size.x = 150
	back.pressed.connect(pick.bind("back"))
	row.add_child(back)
	v.add_child(row)
	# gracze
	var pl: Array = c.get("pl", [])
	v.add_child(HoboTheme.label("Gracze (%d/%d)%s" % [pl.size(), int(c.n), " – dotknij gracza, by zmienić drużynę" if host and c.tm else ""], 24, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	for u in pl:
		var t := str(c.team.get(u, "A"))
		var txt := "%s%s%s" % ["★ " if u == room.host_uid() else "", room.nick_of(u), "  (ty)" if u == room.uid else ""]
		if not room.online(u):
			txt += "  · rozłączony?"
		var b := HoboTheme.button(txt + ("   [%s]" % HoboTheme.TEAM_NAME[t] if c.tm else ""), "normal", 88, 28)
		if c.tm:
			HoboTheme.color_button(b, HoboTheme.TEAM[t], true)
		b.disabled = not (host and c.tm)
		b.pressed.connect(pick.bind(["team", u]))
		v.add_child(b)
	var bots_n := int(c.n) - pl.size()
	if c.bots and bots_n > 0:
		v.add_child(HoboTheme.label("+ %d bot%s gospodarza" % [bots_n, "y" if bots_n > 1 else ""], 24, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
	elif bots_n > 0:
		v.add_child(HoboTheme.label("Czekam na %d graczy…" % bots_n, 24, HoboTheme.MUTE, HORIZONTAL_ALIGNMENT_LEFT))
	Screens._spacer(v)
	if host:
		var r1 := HBoxContainer.new()
		for k in [2, 3, 4]:
			var b := HoboTheme.button("%d GRACZY" % k, "go" if k == int(c.n) else "normal", MIN_TAP, 26)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = k < pl.size()
			b.pressed.connect(pick.bind(["n", k]))
			r1.add_child(b)
		v.add_child(r1)
		var r2 := HBoxContainer.new()
		for t in [false, true]:
			var b := HoboTheme.button("2 NA 2" if t else "KAŻDY NA KAŻDEGO", "go" if t == bool(c.tm) else "normal", MIN_TAP, 24)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.disabled = t and int(c.n) != 4
			b.pressed.connect(pick.bind(["tm", t]))
			r2.add_child(b)
		v.add_child(r2)
		var r3 := HBoxContainer.new()
		for f in [false, true]:
			var b := HoboTheme.button("MGŁA" if f else "KLASYCZNY", "go" if f == bool(c.fog) else "normal", MIN_TAP, 26)
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			b.pressed.connect(pick.bind(["fog", f]))
			r3.add_child(b)
		var bb := HoboTheme.button("BOTY: " + ("TAK" if c.bots else "NIE"), "go" if c.bots else "normal", MIN_TAP, 26)
		bb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bb.pressed.connect(pick.bind(["bots", not c.bots]))
		r3.add_child(bb)
		v.add_child(r3)
		var why := room.can_start()
		if why != "":
			v.add_child(HoboTheme.label(why, 24, HoboTheme.GOLD))
		var st := HoboTheme.button("START", "go", 116, 44)
		st.disabled = why != ""
		st.pressed.connect(pick.bind("start"))
		v.add_child(st)
	else:
		var mode := "%d graczy · %s · %s%s" % [int(c.n), "2 na 2" if c.tm else "każdy na każdego", "MGŁA" if c.fog else "klasyczny", " · boty" if c.bots else ""]
		v.add_child(HoboTheme.label(mode, 28, HoboTheme.INK))
		v.add_child(HoboTheme.label("Czekam, aż gospodarz (%s) rozpocznie grę…" % room.nick_of(room.host_uid()), 26, HoboTheme.MUTE))
	return r

static func picks_screen(pick: Callable, room: NetRoom) -> Control:
	var r := Screens._root()
	var v := Screens._column(r, HoboTheme.SAFE_TOP + 60, 18)
	v.add_child(HoboTheme.title("WYBÓR POSTACI", 72))
	v.add_child(HoboTheme.label("Czekam na pozostałych graczy…", 28, HoboTheme.MUTE))
	var s = room.start_info()
	var p := room.picks()
	for i in s.seats.size():
		var seat: Dictionary = s.seats[i]
		var chn = p.get(str(i))
		var h := HBoxContainer.new()
		var av := Screens._Circle.new()
		if chn != null:
			av.tex = Screens.avatar(str(chn))
			av.ring = Eng.color(str(chn))
		else:
			av.ring = HoboTheme.MUTE
		av.custom_minimum_size = Vector2(96, 96)
		h.add_child(av)
		var who := str(seat.nk) + ("  (ty)" if str(seat.u) == room.uid else "")
		if s.teams:
			who += "  · " + HoboTheme.TEAM_NAME[str(seat.tm)]
		var l := HoboTheme.label("%s\n%s" % [who, Eng.short_name(str(chn)) if chn != null else ("bot – losuje na końcu" if str(seat.u) == "" else "wybiera…")],
			28, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		v.add_child(h)
	Screens._spacer(v)
	var back := HoboTheme.button("WYJDŹ Z POKOJU", "ghost", MIN_TAP, 26)
	back.pressed.connect(pick.bind("back"))
	v.add_child(back)
	return r

class _Spinner extends Control:
	var _t := 0.0
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		var c := size / 2.0
		var rad := minf(size.x, size.y) * 0.4
		for i in 10:
			var a := _t * 5.0 + i * TAU / 10.0
			draw_circle(c + Vector2(cos(a), sin(a)) * rad, 6.0 + i * 0.6, Color(HoboTheme.GOLD, 0.1 + i * 0.09))
