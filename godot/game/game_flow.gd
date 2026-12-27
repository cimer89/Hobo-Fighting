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
func _show_menu() -> void:
	hud.visible = false
	Sfx.music("music_menu")
	_set_overlay(Screens.menu(_pick))
	var v = "online" if OnlineScreens.take_link() else await _ask("menu")   # NET: link ?pokoj=KOD – od razu gra online
	if v == "online":   # NET: lobby i wybór postaci w ui/online_screens.gd, potem zwykła partia
		net = await OnlineScreens.run(self)
		if net == null:
			_show_menu()
			return
		fog_mode = bool(net.room.start_info().fog)
		_start_match()
		return
	if v == "quick":
		n_players = 2; teams = false; human = [true, false, false, false]
		_start_selection()
	else:
		_show_setup()

func _show_setup() -> void:
	while true:
		_set_overlay(Screens.setup(_pick, n_players, teams, human, fog_mode))
		var v = await _ask("setup")
		if v is Array:
			match v[0]:
				"n":
					n_players = v[1]
					if n_players != 4:
						teams = false
				"teams":
					teams = v[1]
				"fog":
					fog_mode = v[1]
				"human":
					human[v[1]] = v[2]
		elif v == "back":
			_show_menu()
			return
		elif v == "next":
			break
	Sfx.play("confirm")
	_start_selection()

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
			_set_overlay(Screens.select(_pick, "GRACZ %d WYBIERA" % (i + 1), sel, taken, _team_of(i)))
			var v = await _ask("select", {"taken": taken, "sel": sel})
			if v is Array and v[0] == "ch":
				sel = v[1]
				Sfx.play("select", 0.7)
			elif v == "ok" and not taken.has(sel):
				picks[i] = sel
				Sfx.play("confirm")
				break
	_start_match()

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

## Rozstawienie: każdy człowiek w tajemnicy wybiera pole na brzegu planszy, boty – Bot.start_choice (Match.auto_place).
func _placement() -> void:
	var hc := 0
	for p in m.players:
		if not p.is_bot and (net == null or net.is_local(p.id)):   # NET: online liczy się tylko lokalny gracz
			hc += 1
	var ring := Eng.board(m.br).filter(func(h): return Eng.hlen(h) == m.br)
	for p in m.players:
		if p.is_bot or (net and not net.should_ask_place(p.id)):   # NET: zdalni rozstawiają się u siebie
			continue
		if hc > 1:
			for u in units.values():
				u.visible = false      # rozstawienie jest tajne
			await _handover(p.name, p.ch, "Ustawi się w tajemnicy na planszy.", _ring_of(p))
		hud.set_round(m.round, m.zone(), m.br)
		hud.bottom_clear()
		hud.bottom_add(HoboTheme.title("ROZSTAWIENIE", 44))
		hud.bottom_add(HoboTheme.label("%s (%s): dotknij pola startowego na brzegu planszy." % [p.name, Eng.short_name(p.ch)], 28, HoboTheme.INK))
		hud.bottom_add(HoboTheme.label("Wybór jest tajny – kilku graczy może wybrać to samo pole.", 22, HoboTheme.MUTE))
		_set_opts(ring, HoboTheme.HL_PICK)
		var v = await _ask("place", {"p": p})
		_clear_opts()
		m.place(p.id, v[1])
		var u := _spawn_unit(p)
		await u.pop_in()
		Sfx.play("jump", 0.6)
		await _wait(0.35)
	if net:   # NET: zobowiązanie, czekanie na wszystkich, wspólne rozstawienie reszty
		await net.sync_placement(self)
	else:
		m.auto_place(rnd)
	# odsłonięcie wszystkich pozycji
	hud.bottom_clear()
	for p in m.players:
		if units.has(p.id):
			units[p.id].visible = true
			continue
		var u := _spawn_unit(p)
		u.pop_in()
		Sfx.play("step", 0.5)
		await _wait(0.12)
	if net and net.fog:   # NET: Mgła – widać tylko swoich
		await _wait(0.2)
		net.fog_planning(self)
	hud.show_banner("POZYCJE STARTOWE", HoboTheme.GOLD, 0.8)
	var go := HoboTheme.button("ZACZYNAMY", "go", 110, 36)
	go.pressed.connect(_pick.bind("go"))
	hud.bottom_add(HoboTheme.label(",  ".join(m.players.map(func(p): return "%s: %s" % [_tag_of(p), Eng.short_name(p.ch)])), 24, HoboTheme.INK))
	hud.bottom_add(go)
	await _ask("reveal")
	hud.bottom_clear()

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
				m.plans[p.id] = net.bot_plan(m, p) if net else Bot.plan(m, p, rnd)   # NET: boty deterministycznie u wszystkich
			elif net == null or (net.is_local(p.id) and net.need_plan(m)):   # NET: zdalni gracze planują u siebie
				humans.append(p)
		for p in humans:
			if humans.size() > 1:
				await _handover(p.name, p.ch, "Zaplanuje rundę %d." % m.round, _ring_of(p))
			await _plan_for(p)
		if net:   # NET: commit-reveal – czekamy na plany wszystkich
			await net.sync_plans(self)
		await _resolve_and_animate()
		if m.over():
			break
		m.next_round()
	await _end_screen()

# ——————————————————————————————————————————— planowanie
func _default_act(p, ph: int, plan: Array) -> String:
	var acts := Rules.actions(p.ch, ph, Rules.sheep_at(p.sheep, plan, ph, m.br), Rules.drone_at(p.drone, plan, ph))
	for a in acts:
		if not a.disabled:
			return a.t
	return ""

func _plan_for(p) -> void:
	var phases := Rules.phases(p.ch)
	var plan := Rules.new_plan(p.ch)
	var ph := 0
	var act := _default_act(p, 0, plan)
	_robot_state["plan"] = Bot.plan(m, p, rnd) if robot else []
	var u: UnitView = units.get(p.id)
	while true:
		var from := Rules.pos_at(Eng.hx(p.pos), plan, ph)
		var sheep_now = Rules.sheep_at(p.sheep, plan, ph, m.br)
		var drone_now := Rules.drone_at(p.drone, plan, ph)
		var acts := Rules.actions(p.ch, ph, sheep_now, drone_now)
		var targets := Rules.targets(p.ch, act, from, ph, sheep_now, drone_now, m.br) if act != "" else []
		var complete := _plan_complete(p, plan)
		_clear_opts()
		_show_ghost(p, plan, ph)
		board.set_hl(from, HoboTheme.GOLD, "", true)
		if act != "" and not targets.is_empty():
			_set_opts(targets, _act_col(act))
		_plan_panel(p, plan, ph, act, acts, complete, drone_now)
		var v = await _ask("plan", {"p": p, "ph": ph, "act": act, "plan": plan, "from": from, "sheep": sheep_now, "drone": drone_now})
		if v is Array:
			match v[0]:
				"tab":
					ph = v[1]
					act = plan[ph].t if plan[ph].t != null else _default_act(p, ph, plan)
				"act":
					act = v[1]
					Sfx.play("select", 0.5)
					if not Rules.needs_target(p.ch, act, drone_now):
						plan[ph] = Rules.make_action(p.ch, act, from, null, sheep_now)
						_clear_after(plan, ph)
						if ph < phases - 1:
							ph += 1
							act = _default_act(p, ph, plan)
				"hex":
					if act != "" and _has(targets, v[1]):
						plan[ph] = Rules.make_action(p.ch, act, from, v[1], sheep_now)
						_clear_after(plan, ph)
						# postać w planowaniu patrzy w stronę wybranego pola (kierunek ustawiony jawnie)
						if u and not Eng.same(v[1], from):
							u.face_point(board.pos_of(v[1]))
						if ph < phases - 1:
							ph += 1
							act = _default_act(p, ph, plan)
		elif v == "ok" and complete:
			Sfx.play("confirm")
			break
		elif v == "net_afk":   # NET: czas minął (AFK) – postać stoi w miejscu
			break
	m.plans[p.id] = plan
	if net:   # NET: zobowiązanie (skrót planu); plan jawny dopiero, gdy wszyscy się zobowiążą
		net.commit_plan(m, plan)
	_clear_opts()
	hud.bottom_clear()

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

func _hint(p, act: String, drone_now: int) -> String:
	match act:
		"move":
			if p.ch == "Truchel": return "Teleport: dotknij dowolnego pola (także zajętego)."
			if p.ch == "Byku": return "Skok: pole obok lub w miejscu (lądowanie na wrogu 3 DMG), o 2 pola – 1 DMG."
			return "Dotknij zielonego pola, żeby się ruszyć (albo swojego, żeby zostać)."
		"atk":
			if p.ch == "Pasterz": return "Dotknij pola obok owcy, by wybrać kierunek szarży (2 DMG)."
			if p.ch == "Truchel": return "Dotknij sąsiedniego pola, na którym powstanie kałuża (3 rundy)."
			return "Dotknij sąsiedniego pola, by wybrać kierunek ataku."
		"smove": return "Ruch owcy o 1 pole (dotknij pola obok owcy)."
		"summon": return "Dotknij sąsiedniego pola, by przywołać owcę."
		"drone":
			return "Trzecia akcja drona: dotknij pola – dron zaatakuje najbliższą postać (2 DMG)." if drone_now >= 2 else "Składasz drona: aktywacja %d/3." % (drone_now + 1)
	return "Wybierz akcję."

func _plan_panel(p, plan: Array, ph: int, act: String, acts: Array, complete: bool, drone_now: int) -> void:
	hud.bottom_clear()
	var head := "%s · %s" % [p.name, Eng.short_name(p.ch)]
	if m.bonus_usable(p):
		head += " · bonus: " + Rules.bonus_name(p.bonus)
	# zakładki faz: podgląd planu, dotknięcie = poprawa fazy
	var tabs := []
	var pos := Eng.hx(p.pos)
	for i in plan.size():
		var x = plan[i]
		var sub := "wybierz akcję" if x.t == null else Rules.action_text(p.ch, x, Rules.pos_at(pos, plan, i))
		var b := HoboTheme.button("FAZA %s\n%s" % [Rules.PHASE_NAMES[i], sub], "go" if i == ph else "normal", 92, 22)
		b.clip_text = true
		b.pressed.connect(_pick.bind(["tab", i]))
		tabs.append(b)
	hud.bottom_row(tabs, plan.size())
	var hint := HoboTheme.label(head + "\n" + _hint(p, act, drone_now), 21, HoboTheme.INK)
	hint.custom_minimum_size = Vector2(0, 62)
	hud.bottom_add(hint)
	var btns := []
	for a in acts:
		var b := HoboTheme.button(a.label, "normal", 96 if acts.size() < 4 else 88, 28 if acts.size() < 4 else 17)   # PLANSZA-LAYOUT
		HoboTheme.color_button(b, Eng.color(p.ch), a.t == act)
		WorldUiIcons.decorate(b, WorldUiIcons.for_action(a), 40 if acts.size() < 4 else 34)   # 3D: ikona akcji (ElevenLabs)
		b.disabled = a.disabled
		b.pressed.connect(_pick.bind(["act", a.t]))
		btns.append(b)
	hud.bottom_row(btns, acts.size())   # PLANSZA-LAYOUT: 4 akcje (Pasterz) w jednym rzędzie – panel nie zachodzi na planszę
	var ok := HoboTheme.button("ZATWIERDŹ PLAN", "go", 96, 34)
	if USE_3D:   # 3D: ikona zatwierdzenia przy napisie
		WorldUiIcons.decorate(ok, WorldUiIcons.tex("ik_zatwierdz"), 52)   # 3D
		ok.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER   # 3D
		ok.icon_alignment = HORIZONTAL_ALIGNMENT_LEFT   # 3D
	ok.disabled = not complete
	ok.pressed.connect(_pick.bind("ok"))
	hud.bottom_add(ok)

## Podgląd planu na planszy: cele ruchów z numerem fazy, pola ataku z obrażeniami.
func _show_ghost(p, plan: Array, cur: int) -> void:
	var R := Rules.rules(m.round, m.br)
	var pos := Eng.hx(p.pos)
	for i in plan.size():
		if i == cur:
			continue
		var a = plan[i]
		if a == null or a.t == null:
			continue
		var from := Rules.pos_at(pos, plan, i)
		var lab: String = Rules.PHASE_NAMES[i]
		if a.t == "move" and a.m != null:
			board.set_hl(a.m, HoboTheme.HL_INFO, lab)
		elif a.t == "atk" and a.d != null and a.d >= 0:
			var origin = from
			if p.ch == "Pasterz":
				origin = Rules.sheep_at(p.sheep, plan, i, m.br)
				if origin == null:
					continue
			for c in Combat.shape("Byku" if p.ch == "Pasterz" else p.ch, origin, a.d, i, R):
				board.set_hl([c[0], c[1]], HoboTheme.HL_ATK, str(c[2]) if typeof(c[2]) == TYPE_INT else "", true)
		elif a.m != null:
			board.set_hl(a.m, HoboTheme.HL_MAGIC, lab, true)

# ——————————————————————————————————————————— rozpatrzenie + animacja
func _resolve_and_animate() -> void:
	_clear_opts()
	hud.show_banner("AKCJA!", HoboTheme.HIT, 0.4)
	await _wait(0.6)
	anim_hp.clear()
	var hp0 := {}
	for p in m.players:
		anim_hp[p.id] = p.hp
		hp0[p.id] = p.hp
	var dec := Match.new_decisions()
	var shown := 0
	var res := {}
	_play_panel()
	for guard in 40:
		res = m.resolve(dec)
		if net:   # NET: Mgła – oś widoczności mojego gracza
			net.fog_timeline(m, res)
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
	var out := m.apply(res, dec)
	if net:   # NET: skrót stanu (kontrola zgodności klientów)
		net.after_round(m)
	_sync_units()
	await _wait(0.4)
	for uu in units.values():   # ANIM: po rundzie postacie w spoczynku, nic nie zostaje na ekranie
		uu.settle()
	fxl.clear_all()   # ANIM
	await _round_summary(res, hp0)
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

func _play_panel() -> void:
	hud.bottom_clear()
	var l := HoboTheme.label("", 22, HoboTheme.INK, HORIZONTAL_ALIGNMENT_LEFT)
	l.name = "Log"
	l.custom_minimum_size = Vector2(0, 100)
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	hud.bottom_add(l)
	var b1 := HoboTheme.button("×2" if base_scale < 2.0 else "×1", "normal", 110)
	b1.pressed.connect(func():
		base_scale = 2.0 if base_scale < 2.0 else 1.0
		b1.text = "×2" if base_scale < 2.0 else "×1"
		if not fast:
			Engine.time_scale = base_scale)
	var b2 := HoboTheme.button("POMIŃ", "go", 110)
	b2.pressed.connect(func():
		fast = true
		Engine.time_scale = maxf(base_scale, 10.0))
	hud.bottom_row([b1, b2], 2)
	hud.log_lines.clear()

func _end_fast() -> void:
	fast = false
	Engine.time_scale = base_scale

func _log(s: String) -> void:
	hud.log_add(s)
	var l := hud.bottom_box.get_node_or_null("Log")
	if l:
		l.text = hud.log_text()

func _decide_push(d, res) -> Array:
	var by = m.player(str(d.by))
	_end_fast()
	if net and not net.ask_local(m, d, res):   # NET: decyzja bota / gracza zdalnego / z historii
		return await net.remote_decision(self, d, res)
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
		if net and net.fog_skip(self, i, e):   # NET: Mgła – zdarzenie niewidoczne dla mnie (bez animacji)
			i += 1
			continue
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
					while i + 1 < to and ev[i + 1].k == "move" and ev[i + 1].get("ph") == e.get("ph") and bool(ev[i + 1].get("dodge", false)) == bool(e.get("dodge", false)) and not ev[i + 1].get("tele", false) and (net == null or net.fog_show(i + 1)):   # NET: Mgła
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
				while i + 1 < to and ev[i + 1].k == "dmg" and ev[i + 1].get("ph") == e.get("ph") and ev[i + 1].get("w") == e.get("w") and (net == null or net.fog_show(i + 1)):   # NET: Mgła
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
		if net:   # NET: Mgła – kto jest widoczny po zdarzeniu
			net.fog_after(self, i)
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

## Co widzi gracz `viewer` w planowaniu. Na razie (bez Fog): wszyscy. TODO: Fog.visible_for(m, viewer).
func fog_visible_ids(viewer: String) -> Array:
	return units.keys()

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
	_set_overlay(Screens.summary(_pick, m.round, rows))
	Sfx.play("select", 0.5)
	var timer := get_tree().create_timer(5.2)
	var cb := _pick.bind("next")
	timer.timeout.connect(cb)
	await _ask("summary")
	if timer.timeout.is_connected(cb):
		timer.timeout.disconnect(cb)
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
		"menu": return "hot"
		"setup": return "next"
		"select":
			_robot_state["sel_tries"] = int(_robot_state.get("sel_tries", 0)) + 1
			if _robot_state["sel_tries"] == 1:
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
		"plan":
			var bp: Array = _robot_state.get("plan", [])
			var ph: int = ctx.ph
			if _plan_complete(ctx.p, ctx.plan):
				return "ok"
			var want = bp[ph] if ph < bp.size() else null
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
		"push": return ["hex", Bot.push_choice(m, {"by": ctx.d.by, "id": ctx.d.id, "pos": ctx.d.pos}, ctx.res, rnd)]
		"dodge":
			var h = Bot.dodge_choice(m, ctx.d.id)
			return ["hex", h] if h != null else "stay"
		"wheel_spin": return "spin"
		"wheel_choice": return ["v", Bot.wheel_choice(ctx.p)]
		"extra":
			var h = Bot.extra_move_choice(m, ctx.p.id)
			return ["hex", h] if h != null and not Eng.same(h, ctx.p.pos) else "stay"
		"summary": return "next"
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
