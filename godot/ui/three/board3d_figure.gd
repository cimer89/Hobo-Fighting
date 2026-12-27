class_name Board3DFigure
extends Node3D
## Wygląd postaci w świecie 3D – za jednym interfejsem, żeby łatwo podmienić model:
##  • jeśli istnieje res://ui/three/char3d.gd (agent „Postacie 3D”: malowany model 3D ze szkieletem) – używa go,
##  • inaczej figurka zastępcza: malowany sprite z gry (8 klatek z kierunkami, jak UnitView) jako płaszczyzna
##    zwrócona do kamery, z tymi samymi zgnieceniami, przechyłami i skokami (animacje liczy UnitView).
## Hierarchia: self (stopy na ziemi + wysokość skoku) → lean (przechył w płaszczyźnie ekranu) → squash (skala) →
## turn (obrót do celu – tylko model 3D) → model.  Interfejs (wołany przez Unit3D):
##   setup(ch, col), set_yaw(rad), set_frame(tex, flip, foot_px, height_units), set_flash(Color), set_alpha(a),
##   set_attack(on), play(anim), set_fog_hidden(h), height() -> jednostki świata

const CHAR3D := "res://ui/three/char3d.gd"

var ch := ""
var lean: Node3D
var squash: Node3D
var turn: Node3D
var model: Node3D             # Char3D (gdy jest)
var sprite: Sprite3D          # figurka zastępcza
var _h := 1.9
var _alpha := 1.0
var _flash := Color.WHITE
var _cam_basis := Basis.IDENTITY

const MODEL_SCALE := 0.9   # postacie względem heksa – sąsiedzi nie mogą na siebie nachodzić

static func has_char3d() -> bool:
	return ResourceLoader.exists(CHAR3D)

func setup(p_ch: String, col: Color, cam_basis: Basis) -> void:
	ch = p_ch
	_cam_basis = cam_basis
	lean = Node3D.new(); lean.name = "Lean"; add_child(lean)
	squash = Node3D.new(); squash.name = "Squash"; lean.add_child(squash)
	turn = Node3D.new(); turn.name = "Turn"; squash.add_child(turn)
	if has_char3d():
		var scr = load(CHAR3D)
		if scr:
			model = scr.new()
			turn.add_child(model)
			if model.has_method("setup"):
				model.call("setup", ch)
			turn.scale = Vector3.ONE * MODEL_SCALE
			if model.has_method("height"):
				_h = float(model.call("height")) * MODEL_SCALE
			if model.has_method("set_team_color") and p_ch != "Owca":
				model.call("set_team_color", col, 0.3, false)
			return
	sprite = Sprite3D.new()
	sprite.name = "Figurka"
	sprite.shaded = false
	sprite.double_sided = true
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	sprite.centered = true
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	squash.add_child(sprite)

func is_model() -> bool:
	return model != null

func height() -> float:
	return _h

## Kierunek patrzenia (model 3D obraca się płynnie – wygładzanie robi Unit3D).
func set_yaw(y: float) -> void:
	turn.rotation.y = y

## Klatka figurki zastępczej: tekstura, odbicie, punkt stóp (px od lewego górnego rogu), wysokość w jednostkach.
func set_frame(tex: Texture2D, flip: bool, foot: Vector2, h_units: float) -> void:
	if sprite == null or tex == null:
		return
	_h = h_units
	sprite.texture = tex
	sprite.flip_h = flip
	var sz := tex.get_size()
	sprite.pixel_size = h_units / sz.y
	var fx := foot.x if not flip else sz.x - foot.x
	sprite.offset = Vector2(sz.x * 0.5 - fx, foot.y - sz.y * 0.5)

## Ustawia pozę na ten kadr: przechył (oś = kierunek patrzenia kamery w poziomie), skala (x = szerokość, y = wysokość).
func set_pose(lean_angle: float, sq: Vector2) -> void:
	lean.basis = Basis(_view_axis(), -lean_angle)
	if sprite:
		# figurka: płaszczyzna zwrócona do kamery, skala w osiach ekranu
		squash.basis = _cam_basis * Basis.from_scale(Vector3(sq.x, sq.y, 1.0))
	else:
		squash.basis = Basis.from_scale(Vector3(sq.x, sq.y, sq.x))

## Skala bez zgniatania (model 3D z własną animacją: zgniecenia UnitView tłumione, zostaje wyrównanie perspektywy).
func set_scale_only(k: float) -> void:
	squash.basis = Basis.from_scale(Vector3.ONE * k)

func _view_axis() -> Vector3:
	var f := -_cam_basis.z
	f.y = 0.0
	return f.normalized() if f.length() > 0.01 else Vector3(0, 0, -1)

func set_flash(c: Color) -> void:
	if c == _flash:
		return
	_flash = c
	if sprite:
		# sprite bez cieniowania nie rozjaśni się ponad teksturę – biały błysk = brak tintu, czerwony = tint
		var k := maxf(1.0, maxf(c.r, maxf(c.g, c.b)))
		sprite.modulate = Color(c.r / k, c.g / k, c.b / k, _alpha)
	if model and model.has_method("set_flash"):
		model.call("set_flash", c)

func set_alpha(a: float) -> void:
	if is_equal_approx(a, _alpha):
		return
	_alpha = a
	visible = a > 0.01
	if sprite:
		sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD if a > 0.99 else SpriteBase3D.ALPHA_CUT_DISABLED
		var m := sprite.modulate
		sprite.modulate = Color(m.r, m.g, m.b, a)
	if model and model.has_method("set_alpha"):
		model.call("set_alpha", a)

func set_attack(on: bool) -> void:
	if model and model.has_method("set_attack"):
		model.call("set_attack", on)

## Klip animacji modelu 3D (figurka zastępcza animuje się zgnieceniami z UnitView).
func play(anim: String, speed := 1.0) -> void:
	if model and model.has_method("play"):
		model.call("play", anim, speed)

## Czas zdarzenia klipu modelu (s) albo −1 (figurka zastępcza / brak).
func event_time(anim: String, ev: String) -> float:
	if model and model.has_method("event_time"):
		return float(model.call("event_time", anim, ev))
	return -1.0

func set_fog_hidden(_h: bool) -> void:
	# przenikanie robi Unit3D przez set_alpha (modulate.a z UnitView) – jedno źródło, bez walki dwóch tweenów
	pass
