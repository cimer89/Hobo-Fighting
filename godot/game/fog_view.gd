class_name FogView
extends RefCounted
## Tryb „Mgła” – warstwa WIDOKU wspólna dla gry lokalnej (jeden telefon / z botem) i online (NetSession.fv).
## Logika widoczności jest w core/fog.gd (Fog.timeline, Fog.planning_view, …) – tu tylko: kogo pokazać / schować
## na planszy GameFlow (f.units, f.sheep, f.drones) i które pola odsłonić (f.fxl.reveal → Board3D.fog_reveal).
##
## Przebieg (GameFlow, oznaczenia # FOG):
##   rozstawienie: spawn ukrytych (visible_start), planowanie: planning(f, viewers gracza),
##   przekazanie telefonu: hide_all(f), rozgrywka: set_timeline → before / skip / after dla każdego zdarzenia,
##   po rundzie: observe (pamięć botów) + after_round(f, res, viewers), koniec gry: show_all(f).

var mem := {}         # pamięć botów (BotFog): id bota -> Fog.new_memory()
var last_res = null   # wynik poprzedniej rundy (widok planowania)
var tl := []          # oś widoczności bieżącego wyniku (Fog.timeline)


# ——— planowanie / stany stałe
## Widok planowania gracza (viewer_ids = Fog.viewers(m, id); wspólny ekran = []).
func planning(f, viewer_ids: Array, instant := false) -> void:
	apply_view(f, Fog.planning_view(f.m, last_res, viewer_ids), instant)

## Po rundzie (po apply): widać swoich i tych, którzy zaatakowali i potem się nie ruszyli.
func after_round(f, res: Dictionary, viewer_ids: Array) -> void:
	last_res = res
	apply_view(f, Fog.planning_view(f.m, res, viewer_ids))

## Ekran przekazania telefonu: nic nie zostaje na planszy.
func hide_all(f) -> void:
	apply_view(f, {}, true)

## Koniec partii – mgła opada, widać wszystkich.
func show_all(f) -> void:
	for id in f.units:
		if not f.units[id].dead:
			f.units[id].set_fog_hidden(false)
	for id in f.sheep:
		f.sheep[id].set_fog_hidden(false)
	for id in f.drones:
		f.drones[id].visible = true

## Pokazuje dokładnie obiekty z `view` ({klucz: pozycja}), resztę chowa (płynne rozpłynięcie we mgle).
func apply_view(f, view: Dictionary, instant := false) -> void:
	for id in f.units:
		var u = f.units[id]
		if u.dead:
			continue
		var vis: bool = view.has(id)
		if vis and not Eng.same(u.hex, view[id]) and u.fog_hidden:
			u.hex = Eng.hx(view[id])
			u.position = f.board.pos_of(u.hex)
		u.set_fog_hidden(not vis, instant or not u.has_meta("fogv"))
		u.set_meta("fogv", true)
	for id in f.sheep:
		var sv = f.sheep[id]
		var k := Fog.sheep_key(id)
		var vis2: bool = view.has(k)
		if vis2 and sv.fog_hidden and not Eng.same(sv.hex, view[k]):
			sv.hex = Eng.hx(view[k])
			sv.position = f.board.pos_of(sv.hex)
		# owca, której jeszcze nie pokazywaliśmy (np. po _sync_units) – chowana od razu, bez mignięcia
		sv.set_fog_hidden(not vis2, instant or not sv.has_meta("fogv"))
		sv.set_meta("fogv", true)
	for id in f.drones:
		f.drones[id].visible = view.has(id) or view.has(Fog.drone_key(id))


# ——— odtwarzanie rundy
func set_timeline(m, res: Dictionary, viewer_ids: Array) -> void:
	tl = Fog.timeline(res, m, viewer_ids)

func clear_timeline() -> void:
	tl = []

func _t(i: int):
	return tl[i] if i >= 0 and i < tl.size() else null

## Czy zdarzenie i animujemy normalnie.
func show(i: int) -> bool:
	var t = _t(i)
	return t == null or t.mode == Fog.SHOW

## Przed animacją widocznego zdarzenia: odsłonięte pola (mgła się rozwiewa) i postacie, które właśnie się ujawniają
## (atakujący – na polu, z którego atakuje; trafieni na odsłoniętych polach).
func before(f, i: int, e: Dictionary) -> void:
	var t = _t(i)
	if t == null:
		return
	for c in t.cells:
		f.fxl.reveal(c)
	var eid := str(e.get("id", ""))
	for k in t.revealed:
		if str(k).begins_with("drone:"):
			continue
		var sheep_k := str(k).begins_with("sheep:")
		var id := Fog.owner_of(k)
		var u = f.sheep.get(id) if sheep_k else f.units.get(k)
		if u == null or u.dead or not u.fog_hidden:
			continue
		var pos = t.units[k]
		# szarża: przed animacją postać / owca stoi jeszcze na polu startowym
		if id == eid and e.get("from") != null and ((e.k == "charge" and not sheep_k) or (e.k == "scharge" and sheep_k)):
			pos = e.from
		u.hex = Eng.hx(pos)
		u.position = f.board.pos_of(u.hex)
		u.set_fog_hidden(false)

## Zdarzenie niewidoczne dla widza: stan widoku zmienia się po cichu, bez animacji, dźwięku i gagów.
## true = pomiń animację.
func skip(f, i: int, e: Dictionary) -> bool:
	if show(i):
		return false
	var t: Dictionary = tl[i]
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
				if t.mode == Fog.VANISH:
					sv.set_fog_hidden(true)
				else:
					sv.position = f.board.pos_of(sv.hex)
		"summon":
			var sv2 = f._ensure_sheep(id, Eng.hx(e.to))
			sv2.set_fog_hidden(true, true)
			sv2.set_meta("fogv", true)
		"sheephit":
			f._remove_sheep(id)
		"dmg":
			var n := int(e.get("n", 1))
			f.anim_hp[id] = int(f.anim_hp.get(id, 5)) - n
			if u:
				u.set_hp(maxi(0, f.anim_hp[id]))
			f.hud.set_portrait_hp(id, maxi(0, f.anim_hp[id]))
			f._log("%s −%d (we mgle)" % [f._nm(id), n])
		"out":
			f._log(f._nm(id) + " odpada z gry")
			f._remove_drone(id)
			if u:
				# eliminacja niewidocznej postaci: bez KO na planszy (zdradziłoby pole) – tylko HUD
				u.dead = true
				u.visible = false
	after(f, i)
	return true

## Po zdarzeniu: kto jest teraz widoczny (reszta rozpływa się we mgle).
func after(f, i: int) -> void:
	var t = _t(i)
	if t == null:
		return
	apply_view(f, t.units)
