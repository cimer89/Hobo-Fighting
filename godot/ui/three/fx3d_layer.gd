class_name Fx3D
extends FxLayer
## Efekty walki dla planszy 3D: wszystko z FxLayer (onomatopeje, liczby, smugi, cząsteczki 2D nad obrazem 3D –
## pozycje z rzutu kamery, więc trafiają w postacie) + dodatki w świecie 3D:
##  • odłamki bruku / drzazgi (CPUParticles3D z puli, kostki z obrysem toon) przy uderzeniach, lądowaniach, wybuchach,
##  • rozwiewanie mgły pola przy odsłonięciu (tryb MGŁA),
##  • błysk światła na płytach przy trafieniu i wybuchu (billboard addytywny).
## Pula stała (bez tworzenia węzłów w trakcie walki). Na GLES3/Compatibility CPUParticles3D = 1 draw call na emiter.

const POOL3 := 6
const KINDS := {
	"impact": {"n": 14, "v": 4.5, "col": Color("b9ae9b"), "s": 0.11, "flash": 1.3},
	"explosion": {"n": 22, "v": 6.5, "col": Color("5a4a3a"), "s": 0.14, "flash": 2.4},
	"land": {"n": 8, "v": 2.6, "col": Color("a89a86"), "s": 0.08, "flash": 0.0},
	"chips": {"n": 10, "v": 3.6, "col": Color("c9bea7"), "s": 0.08, "flash": 0.0},
	"ko": {"n": 12, "v": 3.2, "col": Color("ffd23f"), "s": 0.09, "flash": 1.0},
	"splash": {"n": 12, "v": 3.0, "col": Color("8fe03a"), "s": 0.09, "flash": 0.0},
	"wool": {"n": 10, "v": 2.4, "col": Color("f4f0e6"), "s": 0.12, "flash": 0.0},
}

const FLASH_SH := "shader_type spatial;\nrender_mode unshaded, blend_add, depth_draw_never, cull_disabled;\nuniform float k = 1.0;\nvoid fragment() { float d = length(UV - vec2(0.5)) * 2.0; float a = clamp(1.0 - d, 0.0, 1.0); ALBEDO = vec3(1.0, 0.78, 0.45); ALPHA = a * a * k * 0.8; }\n"

var _p3: Array[CPUParticles3D] = []
var _i3 := 0
var _flash_mi: MeshInstance3D
var _flash_tw: Tween

func _b3() -> Board3D:
	return board as Board3D

func _ready() -> void:
	var b := _b3()
	if b == null:
		return
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	box.material = mat
	for i in POOL3:
		var p := CPUParticles3D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.amount = 24
		p.lifetime = 0.7
		p.mesh = box
		p.direction = Vector3.UP
		p.spread = 70.0
		p.gravity = Vector3(0, -16, 0)
		p.initial_velocity_min = 2.0
		p.initial_velocity_max = 4.0
		p.angular_velocity_min = -540.0
		p.angular_velocity_max = 540.0
		p.scale_amount_min = 0.6
		p.scale_amount_max = 1.2
		var curve := Curve.new()
		curve.add_point(Vector2(0, 1)); curve.add_point(Vector2(0.7, 1)); curve.add_point(Vector2(1, 0))
		p.scale_amount_curve = curve
		p.local_coords = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		b.root3.add_child(p)
		_p3.append(p)
	# błysk na płytach (jedna plama addytywna)
	_flash_mi = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.orientation = PlaneMesh.FACE_Y
	_flash_mi.mesh = q
	var fm := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLASH_SH
	fm.shader = sh
	_flash_mi.material_override = fm
	_flash_mi.visible = false
	b.root3.add_child(_flash_mi)

func play(name: String, p: Vector2, opts := {}) -> void:
	super.play(name, p, opts)
	if KINDS.has(name) and _b3() and not _p3.is_empty() and Engine.time_scale < 3.0:
		_burst3(name, p, float(opts.get("scale", 1.0)))

## Odłamki 3D w punkcie planszy (układ 2D planszy → płyty).
func _burst3(kind: String, p: Vector2, k: float) -> void:
	var b := _b3()
	var d: Dictionary = KINDS[kind]
	var w := b.to_world(p)
	var e := _p3[_i3]
	_i3 = (_i3 + 1) % _p3.size()
	e.restart()
	e.global_position = w + Vector3(0, 0.15, 0)
	e.amount = int(d.n)
	e.initial_velocity_min = float(d.v) * 0.5 * k
	e.initial_velocity_max = float(d.v) * k
	e.scale_amount_min = float(d.s) * 0.6
	e.scale_amount_max = float(d.s) * 1.3
	e.color = d.col
	var gr := Gradient.new()
	gr.set_color(0, (d.col as Color).lightened(0.25))
	gr.set_color(1, (d.col as Color).darkened(0.35))
	e.color_initial_ramp = gr
	e.emitting = true
	if float(d.flash) > 0.0:
		_flash_at(w, float(d.flash) * k)

func _flash_at(w: Vector3, k: float) -> void:
	if FxLayer.reduced or _flash_mi == null:
		return
	if _flash_tw and _flash_tw.is_valid():
		_flash_tw.kill()
	_flash_mi.position = Vector3(w.x, Board3D.PLATE_H + 0.03, w.z)
	_flash_mi.scale = Vector3.ONE * 2.6 * k
	_flash_mi.visible = true
	var m: ShaderMaterial = _flash_mi.material_override
	_flash_tw = create_tween()
	_flash_tw.tween_method(func(a: float): m.set_shader_parameter("k", a), 1.0, 0.0, 0.35).set_ease(Tween.EASE_OUT)
	_flash_tw.tween_callback(func(): _flash_mi.visible = false)

func reveal(h, dur := 0.9) -> void:
	super.reveal(h, dur)
	if _b3():
		_b3().fog_reveal(h, dur)

func clear_all() -> void:
	super.clear_all()
	for e in _p3:
		e.emitting = false
	if _flash_mi:
		_flash_mi.visible = false
