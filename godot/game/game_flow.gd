class_name GameFlow
extends Control
## Przebieg gry trybu klasycznego (hotseat + boty), funkcjonalnie jak wersja przeglądarkowa:
## menu → ustawienia → wybór postaci → przekaż telefon → rozstawienie → planowanie faz → odtwarzanie zdarzeń
## (decyzje Ciotki i Refleksu w trakcie) → podsumowanie rundy → [koło bonusów] → kolejna runda / koniec gry.
## Logika tutaj; wygląd w ui/ (HoboTheme, BoardView, UnitView, FxLayer, Hud, Screens).

signal picked(v)                  # odpowiedź gracza (przycisk / dotknięte pole)
signal screen_ready(name: String) # do zrzutów ekranu i testów
signal game_finished(result: String)
signal anim_event(k: String)      # do zrzutów ekranu w trakcie odtwarzania

## Koło bonusów jest wyłączone w aktualnej wersji przeglądarkowej (screens.js revCore: const trig=[]).
## Ekran koła działa – włączenie = zmiana tej jednej stałej.
const WHEEL_ENABLED := false
const TOP_RES := 200.0           # górny pasek (z safe area)
const BOTTOM_RES := 500.0        # dolny panel pod kciuk (z safe area)
## Plansza 3D (rynek toon, ui/three/) – false = stary widok 2D (zapas). # 3D
static var USE_3D := true   # 3D

## Konfiguracja dla testów automatycznych (dev_autoplay / dev_screens): {n, teams, human:[...], robot, speed, seed}
static var auto_cfg := {}
## Rewanż: te same ustawienia i postacie po przeładowaniu sceny.
static var rematch := {}
## Licznik ścieżek odwiedzonych w testach (dev_autoplay): decyzje, zdarzenia.
static var stats := {}

var board_input: Control
var world: Node2D
var board: BoardView
var fly: Node2D
var fxl: FxLayer
var hud: Hud
var overlay: Control
var sfx: Sfx

var m: Match
var rnd: Callable
var rng := RandomNumberGenerator.new()
var units := {}          # id -> UnitView
var sheep := {}          # id Pasterza -> UnitView (Owca)
var drones := {}         # id -> _Drone
var vis_puddles := {}    # klucz -> {h, active}
var anim_hp := {}
var robot := false       # „ludzie” sterowani automatem (testy całej ścieżki UI)
var base_scale := 1.0
var fast := false
var _world_base := Vector2.ZERO
var _shake_tw: Tween
var _hex_opts := {}      # klucz -> heks (pola, które można teraz dotknąć)
var _press_pos := Vector2.ZERO
var _pressed := false
var _robot_state := {}

# ustawienia nowej gry
var n_players := 2
var teams := false
var fog_mode := false    # tryb Mgła (widoczność liczy core/fog.gd – integracja, gdy API będzie gotowe)
var human := [true, false, false, false]
var picks := ["", "", "", ""]
var net: NetSession = null   # NET: gra online – źródło planów/decyzji graczy zdalnych (null = gra lokalna)
var fogv: FogView = null     # FOG: warstwa widoku Mgły (lokalnie własna, online = net.fv); null = tryb klasyczny

# ——————————————————————————————————————————— start
func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = HoboTheme.theme()
	rng.randomize()
	var bg := ColorRect.new()
	bg.color = HoboTheme.BG
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	board_input = Control.new()
	board_input.set_anchors_preset(Control.PRESET_FULL_RECT)
	board_input.mouse_filter = Control.MOUSE_FILTER_STOP
	board_input.gui_input.connect(_on_board_input)
	add_child(board_input)
	world = Node2D.new()
	board_input.add_child(world)
	hud = Hud.new()
	hud.visible = false
	hud.menu_pressed.connect(_go_menu)
	add_child(hud)
	overlay = Control.new()
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(overlay)
	sfx = Sfx.new()
	add_child(sfx)
	get_viewport().size_changed.connect(_layout)
	if not auto_cfg.is_empty():
		robot = auto_cfg.get("robot", false)
		base_scale = auto_cfg.get("speed", 1.0)
		Engine.time_scale = base_scale
		n_players = auto_cfg.get("n", 2)
		teams = auto_cfg.get("teams", false)
		fog_mode = auto_cfg.get("fog", false)
		human = auto_cfg.get("human", [false, false, false, false]).duplicate()
		if auto_cfg.has("seed"):
			rng.seed = hash(str(auto_cfg.seed))
		if auto_cfg.get("from_menu", false):
			_show_menu.call_deferred()
		else:
			_start_selection.call_deferred()
	elif not rematch.is_empty():
		fog_mode = rematch.get("fog", false)
		n_players = rematch.n; teams = rematch.teams; human = rematch.human.duplicate(); picks = rematch.picks.duplicate()
		rematch = {}
		_start_match.call_deferred()
	else:
		_show_menu.call_deferred()

func _vp() -> Vector2:
	return get_viewport_rect().size

func _layout() -> void:
	if m == null or board == null:
		return
	var vs := _vp()
	_world_base = board.fit_screen(m.br, vs, TOP_RES, BOTTOM_RES)   # PLANSZA-LAYOUT: plansza jak największa nad panelem
	world.position = _world_base
	for u in units.values():
		u.set_base_w(board.s * 0.95)
		u.position = board.pos_of(u.hex)
	for id in sheep:
		var sv: UnitView = sheep[id]
		sv.set_base_w(board.s * 0.95)
		sv.position = board.pos_of(sv.hex)

# ——————————————————————————————————————————— odpowiedzi gracza
func _pick(v) -> void:
	picked.emit(v)

## Czeka na wybór gracza. W trybie robota odpowiada automat (testy całej ścieżki interfejsu).
func _ask(kind: String, ctx := {}):
	screen_ready.emit(kind)
	if robot:
		await get_tree().create_timer(auto_cfg.get("robot_delay", 0.15)).timeout
		return _robot(kind, ctx)
	return await picked

func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout

func _set_overlay(c: Control) -> void:
	for ch in overlay.get_children():
		overlay.remove_child(ch)
		ch.queue_free()
	if c:
		overlay.add_child(c)

# ——— dotyk planszy: dokładna geometria heksa, tolerancja przesunięcia palca ———
func _on_board_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if e.pressed:
			_pressed = true
			_press_pos = e.position
		elif _pressed:
			_pressed = false
			if e.position.distance_to(_press_pos) < 48.0:
				_tap(e.position)

func _tap(p: Vector2) -> void:
	if board == null or _hex_opts.is_empty():
		return
	var h := board.hex_at(board.to_local(p))
	if h.is_empty():
		return
	var k := Eng.key(h)
	if _hex_opts.has(k):
		Sfx.play("select", 0.6)
		_pick(["hex", h])

func _set_opts(list: Array, col: Color) -> void:
	_hex_opts.clear()
	for h in list:
		_hex_opts[Eng.key(h)] = Eng.hx(h)
		board.set_hl(h, col)

func _clear_opts() -> void:
	_hex_opts.clear()
	if board:
		board.clear_hl()

# ——————————————————————————————————————————— ekrany przed partią
## Menu jak w wersji przeglądarkowej, w krokach: 1 tryb (Klasyczny / Mgła) → 2 rodzaj walki (każdy na każdego / 2 na 2)
## → 3 jak gracie (jeden telefon / z botem / online / dołącz kodem) → [gracze] → wybór postaci. „← Wróć” na każdym kroku.
var _menu_prev := 1

func _show_menu() -> void:
	hud.visible = false
	Sfx.music("menu")
	var step := 1
	var link := OnlineScreens.take_link()   # NET: link ?pokoj=KOD – od razu gra online
	while true:
		var v
		if link:
			v = "online"
			link = false
		else:
			_set_overlay(Screens.menu(_pick, {"step": step, "fog": fog_mode, "teams": teams, "muted": Sfx.I != null and Sfx.I.muted, "dir": signi(step - _menu_prev)}))
			_menu_prev = step
			v = await _ask(["menu", "menu_fight", "menu_how"][step - 1])
		match str(v):
			"online", "join":   # NET: lobby i wybór postaci w ui/online_screens.gd, potem zwykła partia
				net = await OnlineScreens.run(self, "join" if str(v) == "join" else "")
				if net == null:
					_show_menu()
					return
				fog_mode = bool(net.room.start_info().fog)
				_start_match()
				return
			"sound":
				Sfx.set_muted(not (Sfx.I and Sfx.I.muted))
			"back":
				step = maxi(1, step - 1)
			"classic", "fog":
				fog_mode = str(v) == "fog"
				step = 2
				Sfx.play("select", 0.6)
			"ffa", "teams":
				teams = str(v) == "teams"
				step = 3
				Sfx.play("select", 0.6)
			"quick":   # zgodność: szybka gra z botem
				n_players = 2; teams = false; human = [true, false, false, false]
				_start_selection()
				return
			"hot", "bot":
				if not robot or not auto_cfg.has("n"):
					if str(v) == "hot":
						n_players = 4 if teams else 2
						human = [true, true, true, true]
					else:
						n_players = 4 if teams else 2
						human = [true, false, false, false]
				elif step == 1:   # robot testów: ustawienia z auto_cfg
					teams = auto_cfg.get("teams", false)
				Sfx.play("confirm", 0.6)
				if await _show_setup(str(v)):
					_start_selection()
					return

## Krok „Gracze”: liczba graczy i człowiek / bot. false = „← Wróć” (do menu).
func _show_setup(how := "hot") -> bool:
	while true:
		_set_overlay(Screens.setup(_pick, n_players, teams, human, fog_mode, how))
		var v = await _ask("setup")
		if v is Array:
			match v[0]:
				"n":
					n_players = v[1]
					if teams:
						n_players = 4
				"human":
					human[v[1]] = v[2]
		elif str(v) == "back":
			_menu_prev = 4
			return false
		elif str(v) == "sound":
			Sfx.set_muted(not (Sfx.I and Sfx.I.muted))
		elif str(v) == "next":
			break
	Sfx.play("confirm")
	return true

func _team_of(i: int) -> String:
	return ("A" if i % 2 == 0 else "B") if teams else ""

func _humans_count() -> int:
	var c := 0
	for i in n_players:
		if human[i]:
			c += 1
	return c

## Wybór postaci po kolei (hotseat); boty dostają losowe wolne postacie.
func _start_selection() -> void:
	picks = ["", "", "", ""]
	var hc := _humans_count()
	for i in n_players:
		if not human[i]:
			continue
		if hc > 1:
			await _handover("Gracz %d" % (i + 1), "", "Wybierze postać.", HoboTheme.TEAM.get(_team_of(i), HoboTheme.GOLD))
		var taken := picks.filter(func(x): return x != "")
		var sel := ""
		for ch in Eng.ALL_CH:
			if not taken.has(ch):
				sel = ch
				break
		_robot_state["sel_tries"] = 0
		while true:
			_set_overlay(Screens.select(_pick, "GRACZ %d WYBIERA" % (i + 1), sel, taken, _team_of(i), i + 1))
			var v = await _ask("select", {"taken": taken, "sel": sel})
			if v is Array and v[0] == "ch":
				sel = v[1]
				Sfx.play("select", 0.7)
			elif v == "ok" and not taken.has(sel):
				picks[i] = sel
				Sfx.play("confirm")
				break
	# boty dostają losowe wolne postacie już teraz – ekran VS pokazuje wszystkich
	var free := Eng.ALL_CH.filter(func(c): return not picks.has(c))
	for i in n_players:
		if picks[i] == "":
			picks[i] = free[rng.randi() % free.size()]
			free.erase(picks[i])
	await _vs_screen()
	_start_match()

## Ekran VS (vsH w screens.js): ilustracje graczy, „ROZSTAWIENIE”.
func _vs_screen() -> void:
	var entries := []
	for i in n_players:
		var col: Color = HoboTheme.TEAM.get(_team_of(i), Eng.color(picks[i]))
		entries.append({"ch": picks[i], "label": ("GRACZ %d" if human[i] else "BOT %d") % (i + 1) + ((" · " + _team_of(i)) if teams else ""), "col": col})
	Sfx.play("phase", 0.8)
	_set_overlay(Screens.vs(_pick, entries, "DRUŻYNA A KONTRA DRUŻYNA B" if teams else "WSZYSCY NA WSZYSTKICH"))
	while true:
		var v = await _ask("vs")
		if str(v) == "go":
			break
	Sfx.play("confirm")
	_set_overlay(null)

func _handover(who: String, ch: String, what: String, col: Color) -> void:
	_clear_opts()
	_set_overlay(Screens.handover(_pick, who, ch, what, col))
	while true:
		var v = await _ask("handover")
		if v == "go":
			break
	_set_overlay(null)

# ——————————————————————————————————————————— partia
func _start_match() -> void:
	var free := Eng.ALL_CH.filter(func(c): return not picks.has(c))
	var cfg := []
	for i in n_players:
		var ch: String = picks[i]
		if ch == "":
			ch = free[rng.randi() % free.size()]
			free.erase(ch)
			picks[i] = ch
		var team = _team_of(i) if teams else null
		cfg.append({"ch": ch, "bot": not human[i], "team": team, "name": ("Gracz %d" if human[i] else "Bot %d") % (i + 1),
			"strat": ["agresywny", "przewidujący", "ostrożny"][rng.randi() % 3]})
	var seed_txt := "g%d" % rng.randi()
	m = Match.create(cfg, seed_txt)
	if net:   # NET: partia z faktu „start” gospodarza (wspólne ziarno, miejsca, postacie)
		m = net.make_match(); seed_txt = m.seed; n_players = m.players.size(); teams = m.teams
	rnd = Combat.rng(seed_txt + ":ui")
	fogv = null   # FOG
	if fog_mode:   # FOG: online – wspólna warstwa z NetSession (oś widoczności lokalnego gracza)
		fogv = net.fv if net else FogView.new()   # FOG
	if auto_cfg.get("bonus", 0) > 0:   # tylko testy: wszyscy zaczynają z bonusem (np. 6 = Refleks)
		for p in m.players:
			p.bonus = auto_cfg.bonus
			p.bonus_round = 0
	_build_battle()
	Sfx.music("music_battle")
	await _placement()
	await _round_loop()

func _build_battle() -> void:
	_set_overlay(null)
	if board:
		board.queue_free()
	units.clear(); sheep.clear(); drones.clear(); vis_puddles.clear()
	board = Board3D.new() if USE_3D else BoardView.new()   # 3D
	world.add_child(board)
	fly = Node2D.new()
	fly.name = "Fly"
	board.add_child(fly)
	fxl = Fx3D.new() if USE_3D else FxLayer.new()   # 3D
	fxl.board = board
	fxl.name = "Fx"
	board.add_child(fxl)
	hud.visible = true
	hud.bottom_clear()
	hud.build_portraits(m.players, _ring_of)
	_layout()
	board.set_zone(m.zone())
	board.set_fog(fog_mode)
	hud.fog_tag = fog_mode   # FOG: znacznik trybu w pasku
	hud.set_round(m.round, m.zone(), m.br)

func _ring_of(p) -> Color:
	if m.teams and p.team != null:
		return HoboTheme.TEAM.get(str(p.team), Color.WHITE)
	return Eng.color(p.ch)

func _tag_of(p) -> String:
	var i := int(str(p.id).substr(1))
	return ("G%d" if not p.is_bot else "B%d") % (i + 1)

func _nm(id) -> String:
	var p = m.player(str(id))
	return Eng.short_name(p.ch) if p else str(id)

func _spawn_unit(p) -> UnitView:
	var u: UnitView = Unit3D.new() if USE_3D else UnitView.new()   # 3D
	u.setup(p.id, p.ch, Eng.color(p.ch), _ring_of(p), board.s * 0.95, _tag_of(p))
	u.hex = Eng.hx(p.pos)
	u.position = board.pos_of(u.hex)
	u.set_hp(p.hp)
	board.units.add_child(u)
	units[p.id] = u
	# kierunek początkowy: w stronę środka planszy (dalej zmienia go tylko odtwarzacz zdarzeń)
	u.face_point(Vector2.ZERO)
	return u

## Rozstawienie (jak w wersji przeglądarkowej, main.js: st.start=[q,r] – dowolne pole planszy): każdy człowiek
## w tajemnicy dotyka pola, postać staje tam (podgląd, można zmienić), „Zatwierdź start”. Boty – Bot.start_choice
## (Match.auto_place). Na koniec ekran „Pozycje startowe” z listą graczy i „Zaczynamy planowanie”.
func _placement() -> void:
	var hc := 0
	for p in m.players:
		if not p.is_bot and (net == null or net.is_local(p.id)):   # NET: online liczy się tylko lokalny gracz
			hc += 1
	var all_cells := Eng.board(m.br)
	for p in m.players:
		if p.is_bot or (net and not net.should_ask_place(p.id)):   # NET: zdalni rozstawiają się u siebie
			continue
		if hc > 1:
			for u in units.values():
				u.visible = false      # rozstawienie jest tajne
			await _handover(p.name, p.ch, "Ustawi się w tajemnicy na planszy.", _ring_of(p))
		hud.set_round(m.round, m.zone(), m.br)
		var sel = null
		var u: UnitView = null
		while true:
			_place_panel(p, sel)
			_clear_opts()
			for h in all_cells:
				board.set_hl(h, Color(HoboTheme.HL_PICK, 0.55), "", true)
			if sel != null:
				board.set_hl(sel, _ring_of(p), "", false, 0.55)
			for h in all_cells:
				_hex_opts[Eng.key(h)] = Eng.hx(h)
			var v = await _ask("place" if sel == null else "place_confirm", {"p": p, "sel": sel})
			if v is Array and v[0] == "hex":
				sel = Eng.hx(v[1])
				m.place(p.id, sel)
				if u == null:
					u = _spawn_unit(p)
					u.pop_in()
					Sfx.play("jump", 0.6)
				else:
					u.hex = Eng.hx(sel)
					u.walk_to(board.pos_of(sel), 0.35)
					u.face_point(Vector2.ZERO)
			elif str(v) == "ok" and sel != null:
				Sfx.play("confirm")
				break
			elif str(v) == "net_afk" and sel != null:   # NET
				break
		_clear_opts()
		m.place(p.id, sel)
		if u:
			await _await_rest(u)
			u.hex = Eng.hx(sel)
			u.position = board.pos_of(sel)
			u.face_point(Vector2.ZERO)
		hud.bottom_clear()
		await _wait(0.25)
	if net:   # NET: zobowiązanie, czekanie na wszystkich, wspólne rozstawienie reszty
		await net.sync_placement(self)
	else:
		if fogv:   # FOG: boty w Mgle nie znają pól przeciwników
			for p in m.players:
				if p.pos == null:
					m.place(p.id, BotFog.start_choice(m, p, rnd))
		m.auto_place(rnd)
	# odsłonięcie wszystkich pozycji
	hud.bottom_clear()
	var fog_vis0 := Fog.visible_start(m, _fog_play_viewers()) if fogv else {}   # FOG: po rozstawieniu widać tylko swoich
	for p in m.players:
		if units.has(p.id):
			units[p.id].visible = true
			if fogv and not fog_vis0.has(p.id):   # FOG
				units[p.id].set_fog_hidden(true, true)   # FOG
			continue
		var u := _spawn_unit(p)
		if fogv and not fog_vis0.has(p.id):   # FOG: cudzy – od razu we mgle (bez pojawienia się i dźwięku)
			u.set_fog_hidden(true, true)   # FOG
			continue   # FOG
		u.pop_in()
		Sfx.play("step", 0.5)
		await _wait(0.12)
	if fogv:   # FOG / NET: Mgła – widać tylko swoich
		await _wait(0.2)
		fogv.apply_view(self, fog_vis0)   # FOG
	hud.show_banner("POZYCJE STARTOWE", HoboTheme.GOLD, 0.8)
	hud.bottom_add(HoboTheme.title("Pozycje startowe", 46, HoboTheme.INK))
	for i in m.players.size():
		var p = m.players[i]
		hud.bottom_add(_player_row(p, "%s: %s%s" % [p.name, Eng.short_name(p.ch), (" · " + HoboTheme.TEAM_NAME.get(str(p.team), "")) if m.teams and p.team != null else ""]))
	var go := HoboTheme.button("Zaczynamy planowanie", "go", 100, 32)
	go.pressed.connect(_pick.bind("go"))
	hud.bottom_add(go)
	await _ask("reveal")
	hud.bottom_clear()

## Panel rozstawienia (startPanelH w screens.js): portret, postać, „Dotknij pola…” / „Start: pole q, r”, „Zatwierdź start”.
func _place_panel(p, sel) -> void:
	hud.bottom_clear()
	var card := PlanPanel._card()
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 12)
	h.add_child(PlanPanel._avatar(p.ch, _ring_of(p), 84))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 2)
	v.add_child(HoboTheme.label("%s · %s" % [Eng.short_name(p.ch), p.name], 28, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true))
	var txt := "Dotknij pola na mapie, żeby wybrać start (w tajemnicy)." if sel == null else "Start: pole %d, %d. Możesz dotknąć innego pola." % [sel[0], sel[1]]
	v.add_child(HoboTheme.label(txt, 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT))
	h.add_child(v)
	card.add_child(h)
	hud.bottom_add(HoboTheme.title("ROZSTAWIENIE", 40))
	hud.bottom_add(card)
	hud.bottom_add(HoboTheme.label("Wybór jest tajny – kilku graczy może wybrać to samo pole.", 20, HoboTheme.MUTE))
	var ok := HoboTheme.button("Zatwierdź start", "go", 100, 34)
	ok.disabled = sel == null
	ok.pressed.connect(_pick.bind("ok"))
	hud.bottom_add(ok)

## Wiersz gracza (lista: pozycje startowe) – pasek w kolorze, portret, tekst.
func _player_row(p, txt: String) -> Control:
	var card := PlanPanel._card(Color("2a1a0f"), _ring_of(p))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.add_child(PlanPanel._avatar(p.ch, _ring_of(p), 52))
	var l := HoboTheme.label(txt, 24, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT, true)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(l)
	card.add_child(h)
	return card

func _round_loop() -> void:
	while not m.over():
		hud.set_round(m.round, m.zone(), m.br)
		board.set_zone(m.zone())
		_refresh_puddles()
		hud.show_banner("RUNDA %d" % m.round, HoboTheme.GOLD, 0.6)
		Sfx.play("phase", 0.5)
		await _wait(0.8)
		# planowanie
		var humans := []
		if net:   # NET: Mgła – widok planowania mojego gracza
			net.fog_planning(self)
		for p in m.alive_players():
			if p.is_bot:
				m.plans[p.id] = net.bot_plan(m, p) if net else (_fog_bot_plan(p) if fogv else Bot.plan(m, p, rnd))   # NET: boty deterministycznie u wszystkich # FOG: BotFog
			elif net == null or (net.is_local(p.id) and net.need_plan(m)):   # NET: zdalni gracze planują u siebie
				humans.append(p)
		if fogv and net == null and humans.size() <= 1:   # FOG: z botem – widok człowieka (hotseat: po przekazaniu telefonu)
			fogv.planning(self, Fog.viewers(m, humans[0].id) if humans.size() == 1 else _fog_play_viewers())
		for hi in humans.size():
			var p = humans[hi]
			if humans.size() > 1:
				if fogv:   # FOG: przekazanie telefonu – nic z widoku poprzedniego gracza
					fogv.hide_all(self)
				await _handover(p.name, p.ch, "Zaplanuje rundę %d." % m.round, _ring_of(p))
				if fogv and net == null:   # FOG: widok planowania tego gracza (on, drużyna, ujawnieni)
					fogv.planning(self, Fog.viewers(m, p.id), true)
			await _plan_for(p, hi == humans.size() - 1)
		if fogv and net == null and humans.size() > 1:   # FOG: wspólny ekran rozgrywki – tylko to, co jawne dla wszystkich
			fogv.apply_view(self, Fog.visible_start(m, _fog_play_viewers()), true)
		if net:   # NET: commit-reveal – czekamy na plany wszystkich
			await net.sync_plans(self)
		await _resolve_and_animate()
		if m.over():
			break
		m.next_round()
	await _end_screen()

# ——————————————————————————————————————————— planowanie
## Planowanie jak w wersji przeglądarkowej (screens.js / planning.js): faza po fazie – wybór akcji (Ruch / Atak / …),
## dotknięcie celu (znacznik na planszy), „Zatwierdź fazę N” → postać (podgląd) idzie na zaplanowane pole i stamtąd
## planuje się kolejną fazę; „← Wróć” cofa. Po ostatniej fazie przegląd całego planu („Zmień plan” / dalej).
## Po ukryciu planu postać wraca na prawdziwe pole i kierunek – następny gracz nic nie widzi.
## last: ostatni planujący człowiek na tym telefonie („Podsumowanie” zamiast „Ukryj plan i przekaż telefon”).
func _plan_for(p, last := true) -> void:
	var phases := Rules.phases(p.ch)
	var plan := Rules.new_plan(p.ch)
	var ph := 0
	var act := ""
	var reviewing := false
	_robot_state["plan"] = Bot.plan(m, p, rnd) if robot else []
	_robot_state["plan_n"] = 0
	var u: UnitView = units.get(p.id)
	var real := Eng.hx(p.pos)
	var d0: int = u.dir if u else 0
	var yaw0 = u.get("_yaw_to") if u else null
	while true:
		var v
		if reviewing:
			_plan_board(p, plan, phases, "", [])
			_plan_extras(p, plan, phases)
			_review_panel(p, plan, last)
			v = await _ask("plan_review", {"p": p, "plan": plan})
			if str(v) == "edit":
				reviewing = false
				ph = 0
				act = str(plan[0].t) if plan[0].t != null else ""
				Sfx.play("select", 0.5)
				await _pv_walk(p, u, real)
				continue
			if str(v) == "go" or str(v) == "net_afk":
				break
			continue
		var from := Rules.pos_at(real, plan, ph)
		var sheep_now = Rules.sheep_at(p.sheep, plan, ph, m.br)
		var drone_now := Rules.drone_at(int(p.drone), plan, ph)
		var acts := Rules.actions(p.ch, ph, sheep_now, drone_now)
		var targets := Rules.targets(p.ch, act, from, ph, sheep_now, drone_now, m.br) if act != "" else []
		var ok := plan[ph].t != null and str(plan[ph].t) == act and Rules.plan_ok(plan[ph], drone_now)
		_plan_board(p, plan, ph, act, targets)
		_plan_extras(p, plan, ph + (1 if ok else 0))
		_plan_panel(p, plan, ph, act, acts, ok, drone_now, sheep_now)
		v = await _ask("plan", {"p": p, "ph": ph, "act": act, "plan": plan, "from": from, "sheep": sheep_now, "drone": drone_now, "ok": ok})
		if v is Array:
			match v[0]:
				"act":
					var t := str(v[1])
					Sfx.play("select", 0.5)
					act = t
					if plan[ph].t == null or str(plan[ph].t) != t:
						plan[ph] = {"t": null, "m": null, "d": null}
						_clear_after(plan, ph)
						if not Rules.needs_target(p.ch, t, drone_now):
							plan[ph] = Rules.make_action(p.ch, t, from, null, sheep_now)
				"hex":
					if act != "" and _has(targets, v[1]):
						plan[ph] = Rules.make_action(p.ch, act, from, v[1], sheep_now)
						_clear_after(plan, ph)
						# podgląd: postać patrzy w stronę wybranego pola (kierunek ruchu / ataku)
						if u and not Eng.same(v[1], from):
							u.face_point(board.pos_of(v[1]))
		elif str(v) == "ok" and ok:
			Sfx.play("confirm", 0.7)
			if ph < phases - 1:
				ph += 1
				act = str(plan[ph].t) if plan[ph].t != null else ""
				await _pv_walk(p, u, Rules.pos_at(real, plan, ph))
			else:
				reviewing = true
				await _pv_walk(p, u, Rules.pos_at(real, plan, phases))
		elif str(v) == "back" and ph > 0:
			Sfx.play("select", 0.4)
			ph -= 1
			act = str(plan[ph].t) if plan[ph].t != null else ""
			await _pv_walk(p, u, Rules.pos_at(real, plan, ph))
		elif str(v) == "net_afk":   # NET: czas minął (AFK) – postać stoi w miejscu
			break
	m.plans[p.id] = plan
	if net:   # NET: zobowiązanie (skrót planu); plan jawny dopiero, gdy wszyscy się zobowiążą
		net.commit_plan(m, plan)
	_clear_opts()
	hud.bottom_clear()
	await _plan_restore(p, u, d0, yaw0)

## Podgląd: postać przechodzi (Byku skacze) na pole h – plan widać na planszy, prawdziwa pozycja się nie zmienia.
func _pv_walk(p, u: UnitView, h: Array) -> void:
	if u == null:
		return
	_clear_opts()
	var to := board.pos_of(h)
	if u.position.distance_to(to) < 2.0:
		return
	if p.ch == "Byku":
		Sfx.play("jump", 0.5)
		await u.jump_to(to, u.position.distance_to(to) > board.s * 2.2)
	else:
		Sfx.play("step", 0.5)
		await u.walk_to(to, 0.5)

## Czeka, aż trwający ruch podglądu (tween) się skończy (maks. ~1 s) – bez wymuszania spoczynku.
func _await_rest(u: UnitView) -> void:
	for i in 60:
		if u == null or not is_instance_valid(u) or u.at_rest():
			return
		await get_tree().process_frame

## Po ukryciu planu: postać, owca i dron wracają do stanu partii (pole i kierunek sprzed planowania).
func _plan_restore(p, u: UnitView, d0: int, yaw0) -> void:
	if u:
		await _await_rest(u)
		u.position = board.pos_of(u.hex)
		u.face_dir(d0)
		if yaw0 != null:
			u.set("_yaw_to", yaw0)
	if p.sheep != null:
		var sv := _ensure_sheep(p.id, Eng.hx(p.sheep))
		await _await_rest(sv)
		sv.position = board.pos_of(sv.hex)
	else:
		_remove_sheep(p.id)
	if int(p.drone) > 0:
		_ensure_drone(p.id, int(p.drone))
	else:
		_remove_drone(p.id)

## Owca i dron w podglądzie planu: stan po `upto` fazach (przywołana owca pojawia się, ruch owcy – przechodzi).
func _plan_extras(p, plan: Array, upto: int) -> void:
	var sp = Rules.sheep_at(p.sheep, plan, upto, m.br)
	if sp == null:
		_remove_sheep(p.id)
	else:
		var sv: UnitView = sheep.get(p.id)
		if sv == null:
			sv = _ensure_sheep(p.id, Eng.hx(sp))
			sv.pop_in()
			Sfx.play("sheep", 0.4)
		elif not Eng.same(sv.hex, sp):
			sv.hex = Eng.hx(sp)
			sv.walk_to(board.pos_of(sp), 0.4)
	var dn := Rules.drone_at(int(p.drone), plan, upto)
	if dn > 0:
		_ensure_drone(p.id, dn)
	else:
		_remove_drone(p.id)

func _has(list: Array, h) -> bool:
	for x in list:
		if Eng.same(x, h):
			return true
	return false

func _clear_after(plan: Array, ph: int) -> void:
	for i in range(ph + 1, plan.size()):
		plan[i] = {"t": null, "m": null, "d": null}

func _plan_complete(p, plan: Array) -> bool:
	for i in plan.size():
		if not Rules.plan_ok(plan[i], Rules.drone_at(p.drone, plan, i)):
			return false
	return true

func _act_col(t: String) -> Color:
	match t:
		"move": return HoboTheme.HL_MOVE
		"atk": return HoboTheme.HL_ATK
		"drone": return HoboTheme.HL_MAGIC
	return HoboTheme.HL_INFO

## Podpowiedź na karteczce – teksty 1:1 z wersji przeglądarkowej (screens.js render, planning.js planHint).
func _hint(p, act: String, x, drone_now: int, sheep_now = null) -> String:
	var ch: String = p.ch
	var d = x.get("d") if x != null and x.get("t") == "atk" else null
	var dn: String = Hexes.DIR_NAMES[d] if d != null and int(d) >= 0 else ""
	match act:
		"":
			if ch == "Pasterz":
				return "Owca jest już na mapie: rusz siebie, rusz owcę albo szarżuj nią." if sheep_now != null else "Wybierz akcję: ruch albo przywołanie owcy."
			if ch == "Sierżant Przemo":
				return "Wybierz, co robisz w tej fazie: ruch, pistolet albo dron."
			return "Wybierz, co robisz w tej fazie: ruch albo atak."
		"move":
			if ch == "Truchel": return "Teleport: dotknij dowolnego pola (także zajętego)."
			if ch == "Byku": return "Skok o 1 pole albo w miejscu: 3 DMG. Dalszy skok o 2 pola: 1 DMG."
			if ch == "Pasterz": return "Ruch Pasterza o 1 pole lub zostań."
			return "Ruch o 1 pole lub zostań (dotknij własnego pola)."
		"atk":
			if ch == "Pasterz":
				return "Dotknij pola obok owcy, by wybrać kierunek szarży." if dn == "" else "Szarża owcy: %s (2 DMG pierwszej napotkanej postaci)." % dn
			if ch == "Truchel":
				return "Dotknij sąsiedniego pola, na którym powstanie kałuża." if dn == "" else "Kałuża: %s (trucizna przez 3 rundy)." % dn
			if ch == "Sierżant Przemo":
				return "Pistolet: dotknij sąsiedniego pola, by wybrać kierunek (1 DMG)." if dn == "" else "Pistolet: %s (1 DMG, trafia pierwszą postać)." % dn
			if ch == "Byku":
				return "Szarża na wprost do pierwszej postaci lub ściany: dotknij sąsiedniego pola, by wybrać kierunek." if dn == "" else "Szarża: %s (1 DMG i odrzucenie o 1 pole)." % dn
			return "Dotknij sąsiedniego pola, by wybrać kierunek ataku." if dn == "" else "Atak: %s. Liczby to obrażenia." % dn
		"smove": return "Ruch owcy o 1 pole (dotknij pola obok owcy)."
		"summon": return "Dotknij sąsiedniego pola, by przywołać owcę."
		"drone":
			return "Trzecia akcja drona: dotknij pola, nad które lecisz. Dron zaatakuje najbliższą postać (2 DMG)." if drone_now >= 2 else "Składasz drona: aktywacja %d/3. Resztę możesz dokończyć w kolejnych fazach albo rundach – trzecia akcja to atak." % (drone_now + 1)
	return "Wybierz akcję."

func _plan_panel(p, plan: Array, ph: int, act: String, acts: Array, ok: bool, drone_now: int, sheep_now = null) -> void:
	hud.bottom_clear()
	var hint := _hint(p, act, plan[ph], drone_now, sheep_now)
	if m.bonus_usable(p):
		hint += " Bonus: " + Rules.bonus_name(p.bonus) + "."
	hud.bottom_add(PlanPanel.header(p.ch, p.name, int(p.hp), _ring_of(p), plan.size(), ph, hint))
	hud.bottom_add(PlanPanel.action_row(p.ch, acts, act, _pick))
	hud.bottom_add(PlanPanel.confirm_row(ph, ok, _pick))
	hud.bottom_add(PlanPanel.avatars(m.players, str(p.id), _ring_of))

func _review_panel(p, plan: Array, last: bool) -> void:
	hud.bottom_clear()
	var txt := Rules.plan_text(p.ch, Eng.hx(p.pos), plan)
	var status := "Plan zapisany."
	var main := "Podsumowanie" if last else "Ukryj plan i przekaż telefon"
	if net:   # NET: plan idzie do pokoju dopiero po „Wyślij plan”; potem czekamy na pozostałych
		status = "Wyślij plan – potem czekamy na pozostałych graczy."
		main = "Wyślij plan"
	for c in PlanPanel.review(p.ch, int(p.hp), _ring_of(p), txt, status, main, _pick):
		hud.bottom_add(c)

## Plan na planszy (jak board(hl) w screens.js): zakończone fazy słabiej (◉ start, 1/2/3 – pozycje po fazach,
## blade pola ataku z obrażeniami), bieżąca faza – możliwe cele, wybrany cel („→”, „•”, pola ataku z liczbami).
## ph = liczba zakończonych faz (przegląd planu: ph = liczba faz, bez bieżącej).
func _plan_board(p, plan: Array, ph: int, act: String, targets: Array) -> void:
	_clear_opts()
	var real := Eng.hx(p.pos)
	var cc := _ring_of(p)
	var hl := {}
	var labels := {}
	var reviewing := ph >= plan.size()
	if ph > 0:
		_lab(labels, real, "◉")
		for i in mini(ph, plan.size()):
			_lab(labels, Rules.pos_at(real, plan, i + 1), str(i + 1))
			_act_marks(hl, p, plan, i, false)
	if not reviewing:
		var from := Rules.pos_at(real, plan, ph)
		_put(hl, from, Color(cc, 1.0), "", true)
		for h in targets:
			var col := _act_col(act)
			var txt := ""
			var ring := act == "atk"
			if act == "move" and p.ch == "Byku":
				var far := Hexes.dist(h, from) >= 2
				col = Color("f08a24") if far else HoboTheme.HL_MOVE
				txt = "1" if far else "3"
			elif act == "move" and p.ch == "Truchel" or act == "drone":
				col = Color(HoboTheme.HL_MAGIC, 0.7)
			elif act in ["summon", "smove"]:
				col = HoboTheme.HL_MOVE
			_put(hl, h, col, txt, ring)
		if plan[ph].t != null and str(plan[ph].t) == act:
			_act_marks(hl, p, plan, ph, true)
	for k in labels:
		var e: Dictionary = labels[k]
		var cur: Dictionary = hl.get(k, {"h": e.h, "col": Color(cc, 0.8), "ring": false, "fill": 0.3})
		cur["txt"] = "/".join(e.t)
		if not hl.has(k) or cur.ring:
			cur["col"] = Color(cc, 0.8)
			cur["ring"] = false
		hl[k] = cur
	for k in hl:
		var e: Dictionary = hl[k]
		board.set_hl(e.h, e.col, str(e.get("txt", "")), bool(e.get("ring", false)), float(e.get("fill", -1.0)))
	_hex_opts.clear()
	for h in targets:
		_hex_opts[Eng.key(h)] = Eng.hx(h)

func _lab(labels: Dictionary, h: Array, t: String) -> void:
	var k := Eng.key(h)
	if not labels.has(k):
		labels[k] = {"h": Eng.hx(h), "t": []}
	labels[k].t.append(t)

func _put(hl: Dictionary, h, col: Color, txt := "", ring := false, fill := -1.0) -> void:
	hl[Eng.key(h)] = {"h": Eng.hx(h), "col": col, "txt": txt, "ring": ring, "fill": fill}

## Znaczniki akcji fazy i: strong = bieżący wybór (wyraźnie), inaczej blado (zakończone fazy).
func _act_marks(hl: Dictionary, p, plan: Array, i: int, strong: bool) -> void:
	var a = plan[i]
	if a == null or a.t == null:
		return
	var real := Eng.hx(p.pos)
	var from := Rules.pos_at(real, plan, i)
	var al := 1.0 if strong else 0.45
	var fill := 0.72 if strong else 0.22
	match str(a.t):
		"move":
			if strong and a.m != null:
				_put(hl, a.m, HoboTheme.HL_MOVE, "•" if Eng.same(a.m, from) else "→", false, fill)
		"atk":
			if a.d == null or int(a.d) < 0:
				return
			if p.ch == "Pasterz":
				var s0 = Rules.sheep_at(p.sheep, plan, i, m.br)
				if s0 == null:
					return
				var dd: Array = Hexes.DIRS[int(a.d)]
				var cur: Array = s0
				while true:
					var n := [cur[0] + dd[0], cur[1] + dd[1]]
					if Hexes.len(n) > m.br:
						break
					cur = n
					_put(hl, cur, Color(HoboTheme.HL_ATK, al), "»", false, fill)
			else:
				var R := Rules.rules(m.round, m.br)
				for c in Combat.shape(p.ch, from, int(a.d), i, R):
					var dm = c[2] if c.size() > 2 else null
					var t := str(int(dm)) if typeof(dm) in [TYPE_INT, TYPE_FLOAT] else ""
					_put(hl, [c[0], c[1]], Color(HoboTheme.HL_ATK, al), t, false, fill)
		"summon", "smove":
			if a.m != null:
				_put(hl, a.m, Color(HoboTheme.HL_MOVE if strong else HoboTheme.HL_MAGIC, al), "O" if strong else "", false, fill)
		"drone":
			if a.m != null:
				_put(hl, a.m, Color(HoboTheme.HL_MAGIC, al), "✈", false, fill)

# ——————————————————————————————————————————— rozpatrzenie + animacja
func _resolve_and_animate() -> void:
	_clear_opts()
	hud.show_banner("AKCJA!", HoboTheme.HIT, 0.4)
	await _wait(0.6)
	anim_hp.clear()
	var hp0 := {}
	_round_pos0.clear()
	for p in m.players:
		anim_hp[p.id] = p.hp
		hp0[p.id] = p.hp
		_round_pos0[p.id] = Eng.hx(p.pos) if p.pos != null else []
	_round_plans = m.plans.duplicate(true)
	var dec := Match.new_decisions()
	var shown := 0
	var res := {}
	_play_panel()
	for guard in 40:
		res = m.resolve(dec)
		if net:   # NET: Mgła – oś widoczności mojego gracza
			net.fog_timeline(m, res)
		elif fogv:   # FOG: oś widoczności widza (z botem – człowiek, jeden telefon – wspólny ekran)
			fogv.set_timeline(m, res, _fog_play_viewers())
		var ev: Array = res.ev
		var od := m.open_decisions(res, dec)
		var stop := ev.size()
		var d0 = null
		for d in od:
			var idx := -1
			for i in ev.size():
				var e = ev[i]
				if d.kind == "push" and e.k == "pending" and str(e.id) == str(d.id):
					idx = i
					break
				if d.kind == "dodge" and e.k == "phase" and e.get("ph") == 1:
					idx = i     # Refleks: decyzja przed fazą II (unik silnik wstawia na jej początku)
					break
			idx = maxi(idx, shown)
			if idx < stop:
				stop = idx
				d0 = d
		await _animate(ev, shown, stop)
		shown = maxi(shown, stop)
		if d0 == null:
			break
		stats[d0.kind] = int(stats.get(d0.kind, 0)) + 1
		if d0.kind == "push":
			dec.pushes[d0.by] = await _decide_push(d0, res)
		else:
			dec.dodges[d0.id] = await _decide_dodge(d0)
		_play_panel()
	_end_fast()
	hud.bottom_clear()
	if net:   # NET: pamięć botów w Mgle, wynik do widoku planowania
		net.observe(m, res)
	elif fogv:   # FOG: pamięć botów (Fog.observe) – przed apply()
		NetGame.observe(m, res, true, fogv.mem)
	var out := m.apply(res, dec)
	if net:   # NET: skrót stanu (kontrola zgodności klientów)
		net.after_round(m)
	_sync_units()
	if fogv:   # FOG: po rundzie widać swoich i tych, którzy zaatakowali i się nie ruszyli; odsłonięte pola zarastają mgłą
		fogv.clear_timeline()
		fogv.after_round(self, res, _fog_play_viewers())
		if board.has_method("fog_close"):
			board.fog_close()
	await _wait(0.4)
	for uu in units.values():   # ANIM: po rundzie postacie w spoczynku, nic nie zostaje na ekranie
		uu.settle()
	fxl.clear_all()   # ANIM
	await _round_summary(res, hp0)
	if not m.over():
		await _round_results(res)
	if WHEEL_ENABLED:
		for id in out.lost:
			hud.show_popup("Okazja przepadła", "%s ma już aktywny bonus." % _nm(id), 1.2)
			await _wait(1.4)
		for id in out.rollers:
			await _wheel(id)
	for p in m.alive_players():
		if m.can_extra_move(p.id):
			await _extra_move(p)
	hud.update_portraits(m.players)

## Panel odtwarzania (animView w JS): jeden czytelny podpis bieżącej akcji („Wiatrak rusza się”, „Długi atakuje”),
## „×2” i „Pomiń animację”. Duży baner „FAZA I/II/III” – hud.show_banner przy zdarzeniu „phase”.
func _play_panel() -> void:
	hud.bottom_clear()
	var cap := PlanPanel._card()
	var l := HoboTheme.label("", 30, HoboTheme.INK, HORIZONTAL_ALIGNMENT_CENTER, true)
	l.name = "Log"
	l.custom_minimum_size = Vector2(0, 64)
	cap.add_child(l)
	hud.bottom_add(cap)
	var b1 := HoboTheme.button("×2" if base_scale < 2.0 else "×1", "normal", 100)
	b1.size_flags_horizontal = Control.SIZE_FILL
	b1.custom_minimum_size.x = 150
	b1.pressed.connect(func():
		base_scale = 2.0 if base_scale < 2.0 else 1.0
		b1.text = "×2" if base_scale < 2.0 else "×1"
		if not fast:
			Engine.time_scale = base_scale)
	var b2 := HoboTheme.button("Pomiń animację", "go", 100, 32)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.pressed.connect(func():
		fast = true
		Engine.time_scale = maxf(base_scale, 10.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.add_child(b1)
	row.add_child(b2)
	hud.bottom_add(row)
	hud.log_lines.clear()
	_cap = l

var _cap: Label

func _end_fast() -> void:
	fast = false
	Engine.time_scale = base_scale

func _log(s: String) -> void:
	hud.log_add(s)
	if _cap and is_instance_valid(_cap) and _cap.is_inside_tree():
		_cap.text = s.replace("— ", "").replace(" —", "")

func _decide_push(d, res) -> Array:
	var by = m.player(str(d.by))
	_end_fast()
	if net and not net.ask_local(m, d, res):   # NET: decyzja bota / gracza zdalnego / z historii
		return await net.remote_decision(self, d, res)
	if by.is_bot and fogv and fogv.mem.has(str(d.by)):   # FOG: bot w Mgle decyduje z pamięci
		return BotFog.push_choice(m, {"by": d.by, "id": d.id, "pos": d.pos}, res, fogv.mem[str(d.by)], rnd)
	if by.is_bot:
		return Bot.push_choice(m, {"by": d.by, "id": d.id, "pos": d.pos}, res, rnd)
	hud.bottom_clear()
	hud.bottom_add(HoboTheme.title("CIOTKA: DOKĄD PRZESUNĄĆ?", 40))
	hud.bottom_add(HoboTheme.label("%s: przesuń trafioną postać (%s) o 1 pole – dotknij fioletowego pola." % [by.name, _nm(d.id)], 26, HoboTheme.INK))
	_set_opts(d.targets, HoboTheme.HL_MAGIC)
	var v = await _ask("push", {"d": d, "res": res})
	_clear_opts()
	_play_panel()
	if net:   # NET: moja decyzja do pozostałych
		net.send_decision(m, d, v[1])
	return v[1]

func _decide_dodge(d):
	var p = m.player(str(d.id))
	_end_fast()
	if net and not net.ask_local(m, d, {}):   # NET: decyzja bota / gracza zdalnego / z historii
		return await net.remote_decision(self, d, {})
	if p.is_bot and fogv and fogv.mem.has(str(d.id)):   # FOG: bot w Mgle decyduje z pamięci
		return BotFog.dodge_choice(m, str(d.id), fogv.mem[str(d.id)], rnd)
	if p.is_bot:
		return Bot.dodge_choice(m, d.id)
	hud.show_banner("REFLEKS!", HoboTheme.MAGIC, 0.5)
	hud.bottom_clear()
	hud.bottom_add(HoboTheme.label("%s (%s): zaraz dostajesz atak w fazie II. Wskaż pole uniku albo zostań." % [p.name, Eng.short_name(p.ch)], 26, HoboTheme.INK))
	var stay := HoboTheme.button("ZOSTAJĘ (zachowaj bonus)", "normal", 100, 28)
	stay.pressed.connect(_pick.bind("stay"))
	hud.bottom_add(stay)
	_set_opts(d.targets, HoboTheme.HL_MAGIC)
	var v = await _ask("dodge", {"d": d})
	_clear_opts()
	_play_panel()
	if net:   # NET: moja decyzja do pozostałych
		net.send_decision(m, d, v[1] if v is Array else null)
	return v[1] if v is Array else null

# ——— odtwarzanie zdarzeń (kolejność i znaczenie jak fx/anim.js) ———
func _animate(ev: Array, from: int, to: int) -> void:
	var seen_trig := {}
	var i := from
	while i < to and i < ev.size():
		var e: Dictionary = ev[i]
		var u: UnitView = units.get(str(e.get("id", "")))
		if fogv and fogv.skip(self, i, e):   # NET / FOG: Mgła – zdarzenie niewidoczne dla widza (bez animacji)
			i += 1
			continue
		if fogv:   # FOG: odsłonięte pola i ujawniani (atakujący, trafieni) – przed animacją
			fogv.before(self, i, e)
		anim_event.emit(e.k)
		board.on_event(e)   # GAG-HOOK: gagi otoczenia (tylko dekoracja)
		stats["ev_" + str(e.k)] = int(stats.get("ev_" + str(e.k), 0)) + 1
		match e.k:
			"phase":
				hud.show_banner("FAZA " + Rules.PHASE_NAMES[clampi(int(e.ph), 0, 2)], HoboTheme.GOLD, 0.6)
				Sfx.play("phase", 0.7)
				fxl.src = Vector2.INF   # ANIM: nowa faza – brak sprawcy (strefa, trucizna)
				_log("— Faza %s —" % Rules.PHASE_NAMES[clampi(int(e.ph), 0, 2)])
				await _wait(0.9)
			"move":
				if e.get("tele", false):
					if u:
						_log(_nm(e.id) + " teleportuje się")
						Sfx.play("teleport", 0.8)
						u.hex = Eng.hx(e.to)
						await u.teleport_to(board.pos_of(e.to))   # ANIM: dym, „PSSST” i zniknięcie/pojawienie w UnitView
				else:
					# ruchy z tej samej fazy odtwarzane jednocześnie (jak w JS)
					var batch := [e]
					while i + 1 < to and ev[i + 1].k == "move" and ev[i + 1].get("ph") == e.get("ph") and bool(ev[i + 1].get("dodge", false)) == bool(e.get("dodge", false)) and not ev[i + 1].get("tele", false) and (fogv == null or fogv.show(i + 1)):   # NET / FOG: Mgła
						i += 1
						batch.append(ev[i])
					await _anim_moves(batch)
			"smove":
				var sv: UnitView = sheep.get(str(e.id))
				if sv:
					_log(_nm(e.id) + ": ruch owcy")
					sv.hex = Eng.hx(e.to)
					await sv.walk_to(board.pos_of(e.to), 0.5, 0.3)
			"summon":
				_log(_nm(e.id) + " przywołuje owcę")
				if u:
					u.cast(board.pos_of(e.to))
				var sv := _ensure_sheep(str(e.id), Eng.hx(e.to))
				Sfx.play("sheep")
				fxl.play("wool", sv.position + Vector2(0, -20))   # ANIM
				await sv.pop_in()
				await _wait(0.25)
			"droneon":
				if u:
					var dr0 := _ensure_drone(str(e.id), int(e.get("n", 1)))
					fxl.play("build", dr0.position)   # ANIM
					Sfx.play("drone", 0.7)
					fxl.text(u.head_pos(), "Dron %d/3" % int(e.get("n", 1)), HoboTheme.INFO, 34)
					_log(_nm(e.id) + " składa drona (%d/3)" % int(e.get("n", 1)))
					await _wait(0.6)
			"drone":
				await _anim_drone(e, u)
			"atk":
				if u:
					await _anim_attack(e, u)
			"hit":
				pass
			"dmg":
				var batch := [e]
				while i + 1 < to and ev[i + 1].k == "dmg" and ev[i + 1].get("ph") == e.get("ph") and ev[i + 1].get("w") == e.get("w") and (fogv == null or fogv.show(i + 1)):   # NET / FOG: Mgła
					i += 1
					batch.append(ev[i])
				await _anim_dmg(batch)
			"shield":
				if u:
					u.shield_fx()   # ANIM: bańka + odłamki
					fxl.ono(u.mid_pos() + Vector2(0, -u.height_px() * 0.4), "DZYŃ!", HoboTheme.INFO, 1.0, 0.7)   # ANIM
					fxl.text(u.head_pos() + Vector2(0, -30), "TARCZA", HoboTheme.INFO, 40)
					Sfx.play("sfx_tarcza")   # ANIM
					_log(_nm(e.id) + ": tarcza blokuje")
					await _wait(0.7)
			"charge":
				if u:
					var dest := board.pos_of(e.to)
					_log(_nm(e.id) + " szarżuje!")
					var from0 := u.position   # ANIM
					Sfx.play("sfx_szarza")   # ANIM
					u.hex = Eng.hx(e.to)
					await u.charge_to(dest, maxf(0.52, 0.26 * maxi(1, int(e.get("steps", 1)))))   # ANIM: kurz, linie pędu, duchy
					fxl.src = from0   # ANIM: sprawca – trafieni lecą w kierunku szarży
					if e.get("hit", false):
						fxl.play("impact", dest + Vector2(0, -40))   # ANIM
						fxl.ono(dest + Vector2(0, -u.height_px() * 0.8), "ŁUBUDU!", FxLayer.BANG, 1.25, 0.8)   # ANIM
						fxl.hitstop(0.07)   # ANIM
						Sfx.play("sfx_zderzenie")   # ANIM
						Sfx.play("sfx_tlum_ooo", 0.6)   # ANIM
						_shake(14)
						await _wait(0.25)
					else:
						fxl.play("land", dest + Vector2(0, 8))   # ANIM
						fxl.ko_stars(u, 1.0)   # ANIM: gwiazdki po zderzeniu ze ścianą
						fxl.text(dest + Vector2(0, -60), "ŚCIANA", HoboTheme.MUTE, 44)
						Sfx.play("sfx_zderzenie", 0.6)   # ANIM
						_shake(8)
						await _wait(0.7)
			"knock":
				if u:
					_log(_nm(e.id) + " odrzucony")
					Sfx.play("sfx_cios_ciezki", 0.8)   # ANIM
					u.hex = Eng.hx(e.to)
					await u.slide_to(board.pos_of(e.to), 0.42, 0.8)
			"scharge":
				await _anim_scharge(e, u)
			"puddle":
				if not e.get("none", false) and e.get("to") != null:
					var dest := board.pos_of(e.to)
					_log(_nm(e.id) + " tworzy kałużę")
					if u:
						await u.cast(dest)
						# ANIM: butelka leci po łuku i rozbija się
						fxl.projectile(WeaponFx.hand(u), dest, board.s * 1.2, 0.42, FxLayer.PROJ_BOTTLE)
						await _wait(0.42)
					Sfx.play("sfx_kaluza")   # ANIM
					fxl.play("splash", dest)   # ANIM
					fxl.play("toxic", dest, {"scale": 1.2})   # ANIM
					fxl.ono(dest + Vector2(0, -board.s * 0.9), "CHLUP!", Color("c6f56a"), 0.9, 0.6)   # ANIM
					vis_puddles[Eng.key(e.to)] = {"h": Eng.hx(e.to), "active": false}
					board.set_puddles(vis_puddles.values())
					await _wait(0.6)
			"push":
				hud.show_popup("DODATKOWA AKCJA!", "Przesunięcie: " + _nm(e.id) + " o 1 pole", 0.9)
				await _wait(0.9)
				if u:
					_log(_nm(e.id) + " przesunięty")
					u.hex = Eng.hx(e.to)
					await u.slide_to(board.pos_of(e.to), 0.56, 1.0)
			"pending":
				hud.show_popup("DODATKOWA AKCJA!", "Ciotka przesuwa trafioną postać", 1.0)
				await _wait(1.0)
			"sheephit":
				var sv: UnitView = sheep.get(str(e.id))
				var sp := board.pos_of(e.get("pos")) if e.get("pos") != null else (sv.position if sv else Vector2.ZERO)
				fxl.play("wool", sp + Vector2(0, -20), {"scale": 1.4, "power": 1.4})   # ANIM
				fxl.ono(sp + Vector2(0, -60), "BEEE!", Color.WHITE, 1.0, 0.7)   # ANIM
				fxl.text(sp + Vector2(0, -110), "OWCA!", Color.WHITE, 44)
				Sfx.play("sheep")
				_log("Owca " + _nm(e.id) + " zginęła")
				_remove_sheep(str(e.id))
				await _wait(0.8)
			"out":
				if u:
					fxl.play("ko", u.mid_pos(), {"scale": 0.75})   # ANIM
					fxl.ono(u.mid_pos() + Vector2(0, -u.height_px() * 0.3), "K.O.!", HoboTheme.HIT, 1.3, 0.9)   # ANIM
					fxl.text(u.head_pos() + Vector2(0, -40), "ODPADA", HoboTheme.HIT, 50, 1.3)
					fxl.hitstop(0.08)   # ANIM
					_shake(12)
					Sfx.play("sfx_ko")   # ANIM
					_log(_nm(e.id) + " odpada z gry")
					_remove_drone(str(e.id))
					await u.ko(fxl.src)   # ANIM: wywrotka od sprawcy, gwiazdki i ptaszki, zanik
					await _wait(0.3)
			"cancel":
				hud.show_popup("FAZA III ANULOWANA", _nm(e.id) + " został przesunięty przez inną postać", 1.1)
				await _wait(1.2)
			"trig":
				if WHEEL_ENABLED and u and not seen_trig.has(e.id):
					seen_trig[e.id] = true
					fxl.burst(u.position + Vector2(0, -40), HoboTheme.GOLD, 1.2)
					Sfx.play("levelup", 0.7)
					_log(_nm(e.id) + ": rzut kołem po rundzie! (" + Rules.trigger_why(str(e.get("why", ""))) + ")")
					await _wait(0.5)
		if fogv:   # NET / FOG: Mgła – kto jest widoczny po zdarzeniu
			fogv.after(self, i)
		i += 1

func _anim_moves(batch: Array) -> void:
	var names := []
	var longest := 0.0
	for e in batch:
		var u: UnitView = units.get(str(e.id))
		if u == null:
			continue
		names.append(_nm(e.id))
		var to := board.pos_of(e.to)
		u.hex = Eng.hx(e.to)
		if e.get("dodge", false):
			fxl.play("teleport", u.position + Vector2(0, -20), {"scale": 0.7})   # ANIM
			u.dodge_to(to)   # ANIM: szybki odskok z duchami
			longest = maxf(longest, 0.45)
		elif e.get("jump", false):
			Sfx.play("jump", 0.7)
			u.jump_to(to, e.get("far", false))   # ANIM: przysiad, łuk z cieniem, lądowanie z kurzem
			longest = maxf(longest, 1.05)
		else:
			u.walk_to(to)   # ANIM: kurz spod stóp w UnitView
			longest = maxf(longest, 0.62)
	if batch.size() > 0:
		Sfx.play("step", 0.6)
		var e0 = batch[0]
		var what := " robi unik" if e0.get("dodge", false) else (" – ruch" if batch.size() > 1 else (" skacze" if e0.get("jump", false) else " rusza się"))
		_log(", ".join(names) + what)
	await _wait(longest + 0.15)

const ATK_SFX := {"Wiatrak": "sfx_zamach", "Długi": "thrust", "Żyleta": "sniper", "Byku": "punch", "Ciotka": "magic", "Pasterz": "sfx_zamach", "Truchel": "poison", "Sierżant Przemo": "pistol"}

func _anim_attack(e: Dictionary, u: UnitView) -> void:
	var cells: Array = e.get("cells", [])
	var end_h = e.get("end")
	var aim := u.position
	if end_h != null:
		aim = board.pos_of(end_h)
	elif cells.size() > 0:
		var s := Vector2.ZERO
		for c in cells:
			s += board.pos_of(c)
		aim = s / cells.size()
	# kierunek patrzenia: kierunek ataku z heksów (pierwsze pole kształtu), a nie środek ciężkości
	var face_to := aim
	if cells.size() > 0:
		face_to = board.pos_of(cells[0])   # u Wiatraka pierwsze pole wachlarza = środek
	_log(_nm(e.id) + (" atakuje (+1 DMG)" if e.get("bd", false) else " atakuje"))
	Sfx.play(ATK_SFX.get(u.ch, "swing"))
	if not fast and u.ch != "Owca" and rng.randf() < 0.3:   # 3D: okrzyk postaci przy ~30% ataków
		Sfx.voice("okrzyk_" + str(Eng.CH_KEY.get(u.ch, "")), 0.8)   # 3D
	fxl.src = u.position   # ANIM: sprawca (kierunek odrzutu)
	await u.attack(face_to)   # ANIM: zapowiedź → cios (zwraca w chwili ciosu)
	var col := Eng.color(u.ch)
	for ci in cells.size():
		fxl.flash_cell(cells[ci], col, 0.6, ci * 0.04)   # ANIM: błysk pól falą od postaci
	var fly_t := WeaponFx.strike(fxl, u, e, aim, board)   # ANIM: smuga / pchnięcie / tracer / kula magii
	await _wait(maxf(0.35, fly_t))
	if e.get("hit", false):
		WeaponFx.impact(fxl, aim, u.ch, e.get("bd", false))   # ANIM
		await _wait(0.06)
	else:
		fxl.play("chips", aim)   # ANIM: pocisk/cios w bruk
		fxl.text(aim + Vector2(0, -20), "PUDŁO", HoboTheme.MUTE, 44, 0.9)
		Sfx.play("miss", 0.6)
		await _wait(0.6)

func _anim_dmg(batch: Array) -> void:
	await _wait(0.09)
	var power := 0.0   # ANIM
	var parts := []
	for d in batch:
		var u: UnitView = units.get(str(d.id))
		var n := int(d.get("n", 1))
		anim_hp[d.id] = int(anim_hp.get(d.id, 5)) - n
		parts.append("%s −%d" % [_nm(d.id), n])
		if u:
			u.hit(fxl.src, 0.8 + 0.3 * n)   # ANIM: błysk, odrzut od sprawcy, drżenie
			u.set_hp(maxi(0, anim_hp[d.id]))
			power = maxf(power, WeaponFx.damage(fxl, u, n, str(d.get("w", ""))))   # ANIM: onomatopeja, liczba, iskry
		hud.set_portrait_hp(str(d.id), maxi(0, anim_hp[d.id]))
	Sfx.play("sfx_cios_ciezki" if power >= 2.0 else "sfx_cios_lekki")   # ANIM
	if power >= 2.0:
		Sfx.play("sfx_tlum_ooo", 0.6)   # ANIM
		fxl.hitstop(minf(0.08, 0.03 + 0.02 * power))   # ANIM: hit-stop przy mocnych trafieniach
	_shake(minf(14.0, 3.0 + 3.0 * power))   # ANIM: wstrząs dawkowany do siły
	_log(", ".join(parts) + " (" + str(batch[0].get("w", "")) + ")")
	await _wait(0.75)

func _anim_drone(e: Dictionary, u: UnitView) -> void:
	if e.get("none", false) or e.get("to") == null or u == null:
		await _wait(0.2)
		return
	var dr: _Drone = _ensure_drone(str(e.id), 2)
	var to := board.pos_of(e.to) + Vector2(0, -60)
	if fogv and u.fog_hidden:   # FOG: Przemo we mgle – dron spada z nieba nad cel (start nie zdradza jego pola)
		dr.position = to + Vector2(0, -board.s * 4.0)
		dr.visible = true
	u.face_point(board.pos_of(e.to))
	_log(_nm(e.id) + " wysyła drona")
	Sfx.play("drone")
	var a := dr.position
	var tw := create_tween()
	tw.tween_method(func(k: float): dr.position = a.lerp(to, UnitView.ease_in_out(k)) + Vector2(0, -sin(PI * k) * 40.0), 0.0, 1.0, 0.75)
	await tw.finished
	var tgt = e.get("target")
	if tgt != null and units.has(str(tgt)):
		var tp: Vector2 = units[str(tgt)].position + Vector2(0, -60)
		fxl.laser(units[str(tgt)].position, 0.45)   # ANIM: celownik na celu
		fxl.src = dr.position   # ANIM
		var tw2 := create_tween()
		tw2.tween_property(dr, "position", tp, 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		await tw2.finished
		fxl.play("explosion", tp)   # ANIM
		fxl.ono(tp + Vector2(0, -40), "BUM!", Color("ffb347"), 1.3, 0.8)   # ANIM
		fxl.hitstop(0.06)   # ANIM
		Sfx.play("sfx_dron_bum")   # ANIM
		_shake(8)
	_remove_drone(str(e.id))
	await _wait(0.3)

func _anim_scharge(e: Dictionary, u: UnitView) -> void:
	if e.get("none", false):
		_log("Brak owcy do szarży")
		await _wait(0.3)
		return
	var sv: UnitView = sheep.get(str(e.id))
	if sv == null:
		sv = _ensure_sheep(str(e.id), Eng.hx(e.from))
	var a := board.pos_of(e.from)
	var b := board.pos_of(e.to)
	_log(_nm(e.id) + ": szarża owcy!")
	if u:
		u.cast(b)
	Sfx.play("sfx_owca_szarza")   # ANIM
	sv.hex = Eng.hx(e.to)
	await sv.charge_to(b, maxf(0.42, 0.2 * maxi(1, int(e.get("steps", 1)))))
	fxl.src = a   # ANIM
	if e.get("hit", false):
		fxl.play("impact", b + Vector2(0, -30), {"scale": 0.8})   # ANIM
		fxl.ono(b + Vector2(0, -70), "BEEE!", Color.WHITE, 1.1, 0.7)   # ANIM
		_shake(8)
	if e.get("back", false):
		_log(_nm(e.id) + ": pudło, owca wraca")
		sv.hex = Eng.hx(e.from)
		await sv.walk_to(a, maxf(0.38, 0.15 * maxi(1, int(e.get("steps", 1)))), 0.2)
	await _wait(0.25 if e.get("hit", false) else 0.4)

func _shake(px: float) -> void:
	if _shake_tw and _shake_tw.is_valid():
		_shake_tw.kill()
	_shake_tw = create_tween()
	for k in [Vector2(-px, px / 2), Vector2(px, -px / 2), Vector2(-px / 2, 0), Vector2.ZERO]:
		_shake_tw.tween_property(world, "position", _world_base + k, 0.07)

# ——— tryb Mgła: warstwa widoku (logika widoczności: core/fog.gd, osobny agent) ———
## Pokazuje tylko podane postacie (reszta schowana). Owce i drony idą za właścicielem.
func fog_show_only(ids: Array, instant := false) -> void:
	for id in units:
		var hid := not ids.has(id)
		units[id].set_fog_hidden(hid, instant)
		if sheep.has(id):
			sheep[id].set_fog_hidden(hid, instant)
		if drones.has(id):
			drones[id].visible = not hid

## Ujawnienie pól (np. pola ataku): błysk na heksach + chwilowe pokazanie stojących tam postaci.
func fog_reveal(cells: Array, also_ids: Array = []) -> void:
	for c in cells:
		fxl.reveal(c)
	for id in units:
		var u: UnitView = units[id]
		if also_ids.has(id) or _has(cells, u.hex):
			u.set_fog_hidden(false)

## Co widzi gracz `viewer` w planowaniu (Fog.planning_view). # FOG
func fog_visible_ids(viewer: String) -> Array:
	if not fog_mode or m == null:   # FOG
		return units.keys()
	var v := Fog.planning_view(m, fogv.last_res if fogv else null, Fog.viewers(m, viewer))   # FOG
	return units.keys().filter(func(id): return v.has(id))   # FOG

## Widz wspólnego ekranu (rozgrywka, po rundzie): online – mój gracz; z botem – człowiek (i jego drużyna);
## jeden telefon z kilkoma ludźmi różnych drużyn – [] (tylko to, co ujawnione dla wszystkich). # FOG
func _fog_play_viewers() -> Array:
	if net:   # FOG / NET
		return net.viewers(m)
	var hs := m.players.filter(func(p): return not p.is_bot)   # FOG
	if hs.is_empty():   # FOG: same boty (testy) – jak obserwator
		return []
	for p in hs:   # FOG: wszyscy ludzie w jednej drużynie – wspólny widok drużyny
		if hs.size() > 1 and (not m.teams or p.team != hs[0].team):
			return []
	return Fog.viewers(m, hs[0].id)   # FOG

## Plan bota w Mgle: BotFog z własną pamięcią (Fog.observe po każdej rundzie). # FOG
func _fog_bot_plan(p) -> Array:
	if not fogv.mem.has(p.id):   # FOG
		fogv.mem[p.id] = Fog.new_memory()   # FOG
	return BotFog.plan(m, p, fogv.mem[p.id], rnd)   # FOG

# ——— owca, dron, kałuże ———
func _ensure_sheep(id: String, h: Array) -> UnitView:
	var sv: UnitView = sheep.get(id)
	if sv == null:
		sv = Unit3D.new() if USE_3D else UnitView.new()   # 3D
		var p = m.player(id)
		sv.setup(id + "_owca", "Owca", Color.WHITE, _ring_of(p) if p else Color.WHITE, board.s * 0.95)
		board.units.add_child(sv)
		sheep[id] = sv
		if units.has(id):
			sv.face_dir(units[id].dir)
	sv.hex = h
	sv.position = board.pos_of(h)
	return sv

func _remove_sheep(id: String) -> void:
	var sv: UnitView = sheep.get(id)
	if sv:
		sv.queue_free()
	sheep.erase(id)

func _ensure_drone(id: String, n: int) -> _Drone:
	var d: _Drone = drones.get(id)
	if d == null:
		d = _Drone.new()
		d.s = board.s
		fly.add_child(d)
		drones[id] = d
	d.n = n
	if units.has(id):
		d.position = units[id].position + Vector2(board.s * 0.55, -units[id].height_px() - 10)
	return d

func _remove_drone(id: String) -> void:
	var d = drones.get(id)
	if d:
		d.queue_free()
	drones.erase(id)

func _refresh_puddles() -> void:
	vis_puddles.clear()
	for q in m.puddles:
		if m.round - int(q.r0) <= 2:
			vis_puddles[str(q.k)] = {"h": Hexes.from_key(str(q.k)), "active": int(q.r0) < m.round}
	board.set_puddles(vis_puddles.values())

## Po zapisie rundy: widok = stan partii (pozycje, HP, bonusy, owce, drony, kałuże).
func _sync_units() -> void:
	for p in m.players:
		var u: UnitView = units.get(p.id)
		if u == null:
			continue
		u.set_hp(p.hp)
		u.set_bonus(p.bonus if p.alive else 0)
		if p.alive and not Eng.same(u.hex, p.pos):
			u.hex = Eng.hx(p.pos)
			u.position = board.pos_of(u.hex)
		if not p.alive and not u.dead:
			u.ko()
		if p.alive and p.sheep != null:
			_ensure_sheep(p.id, Eng.hx(p.sheep))
		else:
			_remove_sheep(p.id)
		if p.alive and int(p.drone) > 0:
			_ensure_drone(p.id, int(p.drone))
		else:
			_remove_drone(p.id)
	hud.update_portraits(m.players)
	_refresh_puddles()

# ——— podsumowanie rundy, koło, dodatkowy ruch ———
var _round_pos0 := {}
var _round_plans := {}

const JOURNAL_KINDS := ["dmg", "shield", "eliminacja", "odrzut", "przesunięcie", "losowanie", "sheep", "śmierć owcy", "szarża owcy", "anulowana faza III", "szarża", "unik"]

## Wpis dziennika rundy po polsku (Combat.explain z engine/combat.js).
func _explain(e: Dictionary) -> String:
	var f: String = (["I", "II", "III", "koniec"][int(e.get("ph", 0))] if int(e.get("ph", 0)) <= 3 else str(e.get("ph")))
	var st := " [%s]" % str(e.get("step")) if e.get("step") != null else ""
	var by = e.get("by")
	var k := str(e.get("k", ""))
	if k == "dmg":
		return "Faza %s%s: %s −%d HP (%s%s) → %d HP" % [f, st, _nm(e.id), int(e.get("n", 0)), str(e.get("cause", "")), (", sprawca: " + _nm(by)) if by != null and str(by) != str(e.id) else "", int(e.get("hp", 0))]
	if k == "shield":
		return "Faza %s%s: tarcza %s blokuje 1 punkt (%s)" % [f, st, _nm(e.id), str(e.get("cause", ""))]
	if k == "sheep":
		return "Faza %s%s: owca gracza %s trafiona%s – zginie po rozpatrzeniu ataków" % [f, st, _nm(e.id), (" przez " + _nm(by)) if by != null else ""]
	if k == "śmierć owcy":
		return "Faza %s: owca gracza %s ginie" % [f, _nm(e.id)]
	if k == "eliminacja":
		return "Faza %s: %s odpada (%s)" % [f, _nm(e.id), str(e.get("rule", ""))]
	if e.get("from") != null and e.get("to") != null:
		return "Faza %s%s: %s %s %d,%d → %d,%d%s%s" % [f, st, k, _nm(e.id), e.from[0], e.from[1], e.to[0], e.to[1], (" (sprawca: " + _nm(by) + ")") if by != null and str(by) != str(e.id) else "", (" – " + str(e.rule)) if e.get("rule") else ""]
	return "Faza %s%s: %s %s%s" % [f, st, k, _nm(e.id), (" – " + str(e.rule)) if e.get("rule") else ""]

func _journal(res: Dictionary) -> Array:
	var out := []
	for e in res.get("journal", []):
		if fogv and not (str(e.get("k", "")) in ["dmg", "shield", "eliminacja", "śmierć owcy"]):   # FOG: dziennik bez pól i ruchów
			continue
		if str(e.get("k", "")) in JOURNAL_KINDS:
			out.append(_explain(e))
	return out

func _round_summary(res: Dictionary, hp0: Dictionary) -> void:
	var dealt := {}
	var ko := {}
	var cur = null
	for e in res.ev:
		if e.k in ["atk", "charge", "drone", "scharge", "puddle"]:
			cur = e.id
		if e.k == "dmg" and cur != null and cur != e.id and e.get("w") != "strefa" and e.get("w") != "ścisk":
			dealt[cur] = int(dealt.get(cur, 0)) + int(e.get("n", 0))
		if e.k == "out":
			ko[e.id] = true
	var rows := []
	for p in m.players:
		var before := int(hp0.get(p.id, 0))
		if before <= 0 and not ko.has(p.id):
			continue
		rows.append({"name": "%s · %s" % [Eng.short_name(p.ch), p.name], "ch": p.ch, "col": _ring_of(p), "h0": before,
			"h1": 0 if ko.has(p.id) else p.hp, "ko": ko.has(p.id), "dealt": dealt.get(p.id, 0)})
	_set_overlay(Screens.summary(_pick, m.round, rows, _journal(res), 5.2))
	Sfx.play("select", 0.5)
	var timer := get_tree().create_timer(5.2)
	var cb := _pick.bind("next")
	timer.timeout.connect(cb)
	while true:
		var v = await _ask("summary")
		if str(v) == "keep":   # otwarty dziennik rundy – bez automatycznego przejścia
			if timer.timeout.is_connected(cb):
				timer.timeout.disconnect(cb)
			continue
		break
	if timer.timeout.is_connected(cb):
		timer.timeout.disconnect(cb)
	_set_overlay(null)

## Wyniki rundy (hRevH w screens.js): każdy gracz – HP, punkty, plan z tej rundy, co mu się stało; „Następna runda”.
func _round_results(res: Dictionary) -> void:
	var hurt := {}
	for e in res.get("journal", []):
		if str(e.get("k", "")) == "dmg":
			var by = e.get("by")
			var t := "−%d (%s%s)" % [int(e.get("n", 0)), str(e.get("cause", "")), (", " + _nm(by)) if by != null and str(by) != str(e.id) else ""]
			if not hurt.has(str(e.id)):
				hurt[str(e.id)] = []
			hurt[str(e.id)].append(t)
	var rows := []
	for i in m.players.size():
		var p = m.players[i]
		var plan = _round_plans.get(p.id)
		var pos0: Array = _round_pos0.get(p.id, [])
		var ptxt := Rules.plan_text(p.ch, pos0, plan) if plan != null and not pos0.is_empty() else ("odpadł" if not p.alive else "bez planu")
		if fogv and p.alive and not _fog_play_viewers().has(p.id):   # FOG: cudzy plan (pola, ruchy) zostaje we mgle
			ptxt = "plan ukryty we mgle"
		var log_txt := "; ".join(hurt.get(str(p.id), [])) if hurt.has(str(p.id)) else "bez obrażeń"
		rows.append({"name": "%s: %s" % [p.name, Eng.short_name(p.ch)], "ch": p.ch, "col": _ring_of(p), "hp": int(p.hp) if p.alive else 0,
			"alive": p.alive, "pts": int(p.pts_d) + int(p.pts_m), "plan": ptxt, "log": log_txt, "hurt": hurt.has(str(p.id)),
			"bonus": Rules.bonus_name(p.bonus) if p.alive and int(p.bonus) > 0 else ""})
	_set_overlay(Screens.results(_pick, m.round, rows))
	while true:
		var v = await _ask("results")
		if str(v) == "next":
			break
	Sfx.play("confirm", 0.6)
	_set_overlay(null)

func _wheel(id: String) -> void:
	var p = m.player(id)
	if p == null or not p.alive:
		return
	var scr := Screens.wheel("%s (%s)" % [p.name, Eng.short_name(p.ch)], p.ch, "")
	_set_overlay(scr)
	var w: Screens.WheelView = scr.find_child("Wheel", true, false)
	var res_l: Label = scr.find_child("Result", true, false)
	var box: VBoxContainer = scr.find_child("Box", true, false)
	if not p.is_bot:
		var spin := HoboTheme.button("KRĘĆ!", "go", 116, 40)
		spin.pressed.connect(_pick.bind("spin"))
		box.add_child(spin)
		await _ask("wheel_spin")
		for c in box.get_children():
			c.queue_free()
	var v := rng.randi_range(1, 6)
	for k in 12:
		get_tree().create_timer(0.1 + k * 0.22).timeout.connect(func(): Sfx.play("select", 0.35))
	await w.spin_to(v, 3.0).finished
	res_l.text = Rules.bonus_name(v)
	Sfx.play("win", 0.8)
	await _wait(0.5)
	if v == 5:
		var c := 0
		if p.is_bot:
			c = Bot.wheel_choice(p)
		else:
			var g := GridContainer.new()
			g.columns = 2
			for k in [1, 2, 3, 4]:
				var b := HoboTheme.button("%d – %s" % [k, Rules.bonus_name(k)], "normal", 96, 26)
				b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				b.pressed.connect(_pick.bind(["v", k]))
				g.add_child(b)
			box.add_child(g)
			var a = await _ask("wheel_choice", {"p": p})
			c = a[1]
		v = c
		res_l.text = Rules.bonus_name(v)
	m.apply_roll(id, v)
	if units.has(id):
		units[id].set_hp(p.hp)
		units[id].set_bonus(p.bonus)
	if v == 1:
		Sfx.play("heal")
	await _wait(0.9)
	_set_overlay(null)
	hud.update_portraits(m.players)

func _extra_move(p) -> void:
	var to: Array
	if p.is_bot:
		to = Bot.extra_move_choice(m, p.id)
	else:
		hud.bottom_clear()
		hud.bottom_add(HoboTheme.label("%s: dodatkowy ruch – wskaż pole obok albo zachowaj bonus." % p.name, 26, HoboTheme.INK))
		var keep := HoboTheme.button("POMIŃ (zachowaj bonus)", "normal", 100)
		keep.pressed.connect(_pick.bind("stay"))
		hud.bottom_add(keep)
		_set_opts(m.extra_move_targets(p.id), HoboTheme.HL_MOVE)
		var v = await _ask("extra", {"p": p})
		_clear_opts()
		hud.bottom_clear()
		to = v[1] if v is Array else Eng.hx(p.pos)
	if to.is_empty() or Eng.same(to, p.pos):
		return
	m.extra_move(p.id, to)
	var u: UnitView = units[p.id]
	u.hex = Eng.hx(to)
	u.set_bonus(0)
	await u.walk_to(board.pos_of(to))

# ——— koniec gry ———
func _end_screen() -> void:
	hud.bottom_clear()
	var w := m.winner()
	var txt := m.winner_text()
	hud.show_banner(txt.to_upper(), HoboTheme.GOLD, 1.2)
	Sfx.play("win")
	Sfx.play("sfx_tlum_hura", 0.7)   # ANIM: wygrana
	Sfx.music("wygrana" if _local_won(w) else "przegrana")   # 3D: muzyka końca partii
	board.on_game_end()   # GAG-HOOK: barman z tacą, śpiący klaszcze
	if fogv:   # FOG: koniec partii – mgła opada, widać wszystkich
		fogv.show_all(self)
		if board.has_method("set_fog"):
			board.set_fog(false)
	var win_ch := ""
	for p in m.alive_players():
		if units.has(p.id):
			units[p.id].victory()
		if win_ch == "" and ((w.has("id") and w.id == p.id) or (w.has("team") and p.team == w.team)):
			win_ch = p.ch
	await _wait(1.8)
	var rows := []
	for p in m.players:
		var last := 0
		if w.has("id") and w.id == p.id:
			last = 5
		elif w.has("team") and p.team == w.team and p.alive:
			last = 5
		rows.append({"name": p.name, "ch": p.ch, "col": _ring_of(p), "d": p.pts_d, "m": p.pts_m, "last": last,
			"total": p.pts_d + p.pts_m + last, "alive": p.alive})
	rows.sort_custom(func(a, b): return a.total > b.total)
	var note := "1 pkt za 1 obrażenie, +1 za każdego dodatkowego trafionego jednym atakiem, 5 pkt dla " + ("każdego żywego gracza zwycięskiej drużyny." if m.teams else "ostatniego na polu.")
	_set_overlay(Screens.end_screen(_pick, txt, win_ch, rows, note))
	game_finished.emit(txt)
	if net:   # NET: koniec partii online – pokój nie wraca już w „Wróć do gry”
		net.finished()
	var v = await _ask("end")
	if v == "again" and net == null:   # NET: rewanż online = nowy pokój (z menu)
		rematch = {"fog": fog_mode, "n": n_players, "teams": teams, "human": human.duplicate(), "picks": picks.duplicate()}
		_reload()
	elif v == "menu" or net:
		_reload()

## Czy wygrał gracz z tego telefonu (człowiek lokalny) – wybór muzyki końca. # 3D
func _local_won(w: Dictionary) -> bool:   # 3D
	for p in m.players:   # 3D
		var mine: bool = not p.is_bot and (net == null or net.is_local(p.id))   # 3D
		if mine and ((w.has("id") and w.id == p.id) or (w.has("team") and p.team == w.team)):   # 3D
			return true   # 3D
	return false   # 3D

func _go_menu() -> void:
	_reload()

func _reload() -> void:
	if robot:
		return
	Engine.time_scale = 1.0
	get_tree().reload_current_scene()

# ——————————————————————————————————————————— automat „człowieka” (tylko testy)
func _robot(kind: String, ctx: Dictionary):
	match kind:
		"menu": return "fog" if auto_cfg.get("fog", false) else "classic"
		"menu_fight": return "teams" if auto_cfg.get("teams", false) else "ffa"
		"menu_how": return "hot"
		"setup": return "next"
		"vs": return "go"
		"select":
			_robot_state["sel_tries"] = int(_robot_state.get("sel_tries", 0)) + 1
			if _robot_state["sel_tries"] == 1:
				var want_ch: Array = auto_cfg.get("picks", [])   # tylko zrzuty: ustalone postacie
				var ni: int = ctx.taken.size()
				if ni < want_ch.size() and not ctx.taken.has(want_ch[ni]):
					return ["ch", want_ch[ni]]
				var free := Eng.ALL_CH.filter(func(c): return not ctx.taken.has(c))
				return ["ch", free[rng.randi() % free.size()]]
			return "ok"
		"handover", "reveal": return "go"
		"place":
			var taken := []
			for p in m.players:
				if p.pos != null:
					taken.append(p.pos)
			return ["hex", Bot.start_choice(m, ctx.p, taken, rnd)]
		"place_confirm": return "ok"
		"plan":
			var bp: Array = _robot_state.get("plan", [])
			var ph: int = ctx.ph
			_robot_state["plan_n"] = int(_robot_state.get("plan_n", 0)) + 1
			if ctx.ok:
				_robot_state["plan_n"] = 0
				return "ok"
			var want = bp[ph] if ph < bp.size() else null
			if int(_robot_state["plan_n"]) > 6:   # bezpiecznik: plan bota niewykonalny z tego pola – zostań
				return ["hex", ctx.from] if ctx.act == "move" else ["act", "move"]
			if want == null or want.get("t") == null:
				return ["hex", ctx.from] if ctx.act == "move" else ["act", "move"]
			if ctx.act != want.t:
				return ["act", want.t]
			if want.get("m") != null:
				return ["hex", want.m]
			if want.t == "atk" and want.get("d") != null:
				var origin = ctx.sheep if ctx.p.ch == "Pasterz" and ctx.sheep != null else ctx.from
				return ["hex", Hexes.add(origin, Hexes.DIRS[want.d])]
			return ["act", "move"] if ctx.act != "move" else ["hex", ctx.from]
		"plan_review": return "go"
		"push": return ["hex", Bot.push_choice(m, {"by": ctx.d.by, "id": ctx.d.id, "pos": ctx.d.pos}, ctx.res, rnd)]
		"dodge":
			var h = Bot.dodge_choice(m, ctx.d.id)
			return ["hex", h] if h != null else "stay"
		"wheel_spin": return "spin"
		"wheel_choice": return ["v", Bot.wheel_choice(ctx.p)]
		"extra":
			var h = Bot.extra_move_choice(m, ctx.p.id)
			return ["hex", h] if h != null and not Eng.same(h, ctx.p.pos) else "stay"
		"summary", "results": return "next"
		"end": return "end"
	return "go"

## Dron nad Przemem (rysowany, bez tekstur).
class _Drone extends Node2D:
	var n := 1
	var s := 60.0
	var _t := 0.0
	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()
	func _draw() -> void:
		var k := s / 60.0
		var bob := sin(_t * 6.0) * 3.0 * k
		draw_set_transform(Vector2(0, bob))
		draw_rect(Rect2(-14 * k, -5 * k, 28 * k, 10 * k), Color("4a5233"))
		for i in 4:
			var c := Vector2((-1 if i % 2 == 0 else 1) * 16 * k, (-1 if i < 2 else 1) * 7 * k)
			draw_line(Vector2.ZERO, c, Color("222222"), 3.0 * k)
			draw_set_transform(Vector2(0, bob) + c, 0, Vector2(1, 0.35))
			draw_circle(Vector2.ZERO, 9 * k, Color(0.1, 0.1, 0.1, 0.6))
			draw_set_transform(Vector2(0, bob))
		draw_circle(Vector2(0, 4 * k), 3 * k, HoboTheme.HIT if n >= 2 else HoboTheme.INFO)
