class_name Unit3D
extends UnitView
## Postać na planszy 3D z API UnitView (adapter): cała choreografia (zapowiedź, cios, odrzut, skok, KO – tweeny
## z UnitView wg 12 zasad) liczy się dalej w układzie 2D planszy, a ten węzeł co klatkę przenosi ją na figurę 3D:
##   pozycja 2D → odwrotny rzut na płyty, wysokość skoku (px) → jednostki, rig/pose → przechył i zgniecenie,
##   kierunek → PŁYNNY obrót tylko w stronę celu akcji (face_* woła wyłącznie odtwarzacz zdarzeń; po akcji bez obrotu).
## Pasek HP i etykieta zostają w 2D nad głową (height_px liczone z rzutu modelu). Cień i pierścień – Board3D (1 DC).

const TURN_T := 0.11            # stała czasowa obrotu (s) – szybki, ale płynny zwrot
const DIR_ANG := [30.0, 90.0, 150.0, 210.0, 270.0, 330.0]   # dir 0..5 (SE, S, SW, NW, N, NE) – kąt na ekranie
const CHAR_SCALE := 1.2         # postacie nieco większe niż „realnie” – czytelność na 6" ekranie (jak w referencji)
const MODEL_SQUASH := 0.55      # ile zgniecenia z UnitView dostaje model 3D (resztę robi jego animacja)
const MODEL_LEAN := 0.6         # ile przechyłu (przy KO zero – model sam pada)

var board3: Board3D
var fig: Board3DFigure
var _yaw := 0.0
var _yaw_to := 0.0
var _hpx := -1.0                # wysokość postaci w px (z rzutu; liczona co klatkę)
var _ground := Vector3.ZERO
var _idle_at := -1.0

func setup(p_id: String, p_ch: String, p_col: Color, p_ring: Color, p_base_w: float, p_tag := "") -> void:
	super.setup(p_id, p_ch, p_col, p_ring, p_base_w, p_tag)
	body.visible = false
	_yaw = deg_to_rad(_yaw_of_dir(dir))
	_yaw_to = _yaw

func _enter_tree() -> void:
	var p := get_parent()
	board3 = p.get_parent() as Board3D if p else null
	if board3 == null:
		return
	if fig == null:
		fig = Board3DFigure.new()
		fig.name = "Fig_" + id
		board3.units3.add_child(fig)
		fig.setup(ch, ring_col, board3.cam_basis)
		fig.set_yaw(_yaw)
	board3.register_unit(self)
	_sync(0.0)

func _exit_tree() -> void:
	if board3:
		board3.unregister_unit(self)
	if fig and is_instance_valid(fig):
		fig.visible = false

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and fig and is_instance_valid(fig):
		fig.queue_free()

# ——— brak rysowania 2D (cień, pierścień i duchy są w 3D)
func _draw() -> void:
	pass

func _ghost(_alpha := 0.45, _dur := 0.18, _tint := Color.WHITE) -> void:
	pass

# ——— kierunek: płynny obrót modelu w stronę celu
static func _yaw_of_dir(d: int) -> float:
	var a := deg_to_rad(DIR_ANG[clampi(d, 0, 5)])
	return rad_to_deg(atan2(cos(a), sin(a)))

func face_dir(d: int) -> void:
	super.face_dir(d)
	if d >= 0:
		_yaw_to = deg_to_rad(_yaw_of_dir(d))

func face_point(p: Vector2) -> void:
	super.face_point(p)
	if board3 == null:
		return
	var g := board3.to_world(position)
	var t := board3.to_world(p)
	var v := t - g
	if Vector2(v.x, v.z).length() > 0.05:
		_yaw_to = atan2(v.x, v.z)

# ——— wymiary w px (z rzutu kamery)
func height_px() -> float:
	if board3 == null or fig == null:
		return super.height_px()
	if _hpx < 0.0:
		_measure()
	return _hpx

func _measure() -> void:
	var g := board3.to_world(position)
	_hpx = board3.project(g).y - board3.project(g + Vector3(0, fig.height() * board3.depth_comp(g) * CHAR_SCALE, 0)).y

# ——— synchronizacja z 3D
func _process(delta: float) -> void:
	super._process(delta)
	_sync(delta)
	if _idle_at > 0.0 and Time.get_ticks_msec() * 0.001 >= _idle_at:
		_idle_at = -1.0
		if not dead:
			fig.play("idle")

func _sync(delta: float) -> void:
	if board3 == null or fig == null:
		return
	var vis := is_visible_in_tree() and not dead
	var a := modulate.a if vis else 0.0
	fig.set_alpha(a)
	if a <= 0.01:
		return
	var g := board3.to_world(position)
	_ground = g
	var ppu := maxf(1.0, board3.px_per_unit(g))
	var off := Vector3.ZERO
	if rig.position.length_squared() > 0.25:
		off = board3.to_world(position + rig.position) - g
	fig.position = g + off + Vector3(0, _hop / ppu, 0)
	var dc := board3.depth_comp(g) * CHAR_SCALE
	if fig.is_model():
		# model ma własne klipy (oddech, cios, KO): z tweenów UnitView zostaje przechył i część zgniecenia
		var sq := Vector2.ONE + (rig.scale - Vector2.ONE) * MODEL_SQUASH
		var ln := rig.rotation * (0.0 if not _breath else MODEL_LEAN)
		fig.set_pose(ln, sq * dc)
	else:
		fig.set_pose(rig.rotation + pose.rotation, rig.scale * pose.scale * dc)
	if delta > 0.0:
		_yaw = lerp_angle(_yaw, _yaw_to, 1.0 - exp(-delta / TURN_T))
	fig.set_yaw(_yaw)
	fig.set_flash(body.self_modulate)
	if not fig.is_model() and body.texture:
		# figurka zastępcza: klatka i kotwica stóp jak w UnitView (body.offset = −stopy w px tekstury)
		var t := body.texture
		var hu := absf(body.scale.y) * t.get_height() / maxf(1.0, base_w) * 0.95
		fig.set_frame(t, body.scale.x < 0.0, -body.offset, hu)
	_measure()

## Cień i pierścień (Board3D): [ziemia, skala, siła cienia, kolor pierścienia, krycie pierścienia]
func blob_visible() -> bool:
	return is_visible_in_tree() and not dead and modulate.a > 0.05 and fig != null

func blob_info() -> Array:
	var ppu := maxf(1.0, board3.px_per_unit(_ground))
	var hop_u := _hop / ppu
	var sh := clampf(1.0 - hop_u / 1.6, 0.3, 1.0)
	var ring := 0.0 if ch == "Owca" else 1.0
	return [Vector3(_ground.x, Board3D.PLATE_H, _ground.z), 0.62 * (0.8 + 0.2 * sh), sh * modulate.a, ring_col, ring * modulate.a]

# ——— klipy modelu 3D (figurka zastępcza animuje się samymi tweenami UnitView)
func _clip(n: String, idle_after := -1.0, speed := 1.0) -> void:
	if fig:
		fig.play(n, speed)
	_idle_at = Time.get_ticks_msec() * 0.001 + idle_after if idle_after > 0.0 else -1.0

func walk_to(p: Vector2, dur := 0.55, hop := 0.18) -> void:
	_clip("walk")
	await super.walk_to(p, dur, hop)
	_clip("idle")

func dodge_to(p: Vector2, dur := 0.26) -> void:
	_clip("dodge")
	await super.dodge_to(p, dur)
	_clip("idle")

func jump_to(p: Vector2, far := false, dur := 0.62) -> void:
	_clip("jump")
	await super.jump_to(p, far, dur)
	_clip("idle")

func teleport_to(p: Vector2) -> void:
	_clip("teleport")
	await super.teleport_to(p)
	_clip("idle")

func slide_to(p: Vector2, dur := 0.42, hop := 0.35) -> void:
	_clip("hit")
	await super.slide_to(p, dur, hop)
	_clip("idle")

func attack(target: Vector2, lunge := 0.22) -> void:
	# klip modelu przyspieszony tak, by jego „hit” wypadł w chwili ciosu z UnitView (zapowiedź + cios)
	var et := fig.event_time("attack", "hit") if fig else -1.0
	var t_hit: float = _tempo[0] + _tempo[1] + (0.05 if STYLE.get(ch, "") == "shoot" else 0.0)
	_clip("attack", 1.0, clampf(et / t_hit, 0.7, 3.0) if et > 0.0 else 1.0)
	if board3:
		board3.kick(position.lerp(target, 0.5), 0.035, 0.2)
	await super.attack(target, lunge)

func cast(target: Vector2) -> void:
	var et := fig.event_time("attack", "hit") if fig else -1.0
	_clip("cast", 0.9, clampf(et / (_tempo[0] + _tempo[1] + 0.04), 0.7, 3.0) if et > 0.0 else 1.0)
	await super.cast(target)

func charge_to(p: Vector2, dur: float) -> void:
	_clip("charge")
	if board3:
		board3.kick(p, 0.05, dur * 0.6)
	await super.charge_to(p, dur)
	_clip("idle")

func hit(from := Vector2.INF, power := 1.0) -> void:
	_clip("hit", 0.5)
	super.hit(from, power)

func shield_fx() -> void:
	_clip("block", 0.5)
	super.shield_fx()

func ko(from := Vector2.INF) -> void:
	_clip("ko")
	if board3:
		board3.kick(position, 0.06, 0.4)
	await super.ko(from)

func victory() -> void:
	_clip("victory")
	await super.victory()

func set_fog_hidden(h: bool, instant := false) -> void:
	super.set_fog_hidden(h, instant)
	if fig:
		fig.set_fog_hidden(h)

func settle() -> void:
	super.settle()
	_idle_at = -1.0
	if fig and not dead:
		fig.play("idle")
