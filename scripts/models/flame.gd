extends Node3D
## Small living flame with sparks, smoke and a flickering light, for torches.

static var _flame_mat: StandardMaterial3D
static var _smoke_mat: StandardMaterial3D
static var _quad: QuadMesh
static var _smoke_quad: QuadMesh
static var _tex: GradientTexture2D

var light: OmniLight3D
var energy := 2.6
var _t := randf() * 50.0

func _ready() -> void:
	if _tex == null:
		_prepare()
	add_child(_particles(_quad, 26, 0.55, Vector3(0, 2.6, 0), 0.035, 0.2, [Color(1.0, 0.9, 0.55, 0.0), Color(1.0, 0.72, 0.28, 0.9), Color(1.0, 0.33, 0.06, 0.7), Color(0.5, 0.08, 0.02, 0.0)]))
	var smoke := _particles(_smoke_quad, 10, 1.7, Vector3(0.15, 0.9, 0), 0.03, 0.35, [Color(0.25, 0.23, 0.21, 0.0), Color(0.22, 0.2, 0.19, 0.22), Color(0.3, 0.29, 0.28, 0.0)])
	smoke.position.y = 0.22
	add_child(smoke)
	var sparks := _particles(_quad, 5, 0.9, Vector3(0, 1.2, 0), 0.05, 0.014, [Color(1, 0.8, 0.4, 1), Color(1, 0.4, 0.1, 0.9), Color(1, 0.2, 0.0, 0)])
	sparks.spread = 60.0
	sparks.initial_velocity_max = 1.1
	add_child(sparks)
	light = OmniLight3D.new()
	light.light_color = Color(1.0, 0.62, 0.3)
	light.omni_range = 11.0
	light.omni_attenuation = 1.3
	light.light_energy = energy
	light.shadow_enabled = false
	light.position.y = 0.2
	add_child(light)

func _process(delta: float) -> void:
	_t += delta
	light.light_energy = energy * (0.88 + 0.1 * sin(_t * 11.0) * sin(_t * 7.3) + 0.08 * sin(_t * 23.0))

static func _prepare() -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.45), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.45, 1.0])
	_tex = GradientTexture2D.new()
	_tex.gradient = g
	_tex.fill = GradientTexture2D.FILL_RADIAL
	_tex.fill_from = Vector2(0.5, 0.5)
	_tex.fill_to = Vector2(0.5, 0.0)
	_tex.width = 64
	_tex.height = 64
	_flame_mat = _material(BaseMaterial3D.BLEND_MODE_ADD)
	_smoke_mat = _material(BaseMaterial3D.BLEND_MODE_MIX)
	_quad = QuadMesh.new()
	_quad.material = _flame_mat
	_smoke_quad = QuadMesh.new()
	_smoke_quad.material = _smoke_mat

static func _material(blend: BaseMaterial3D.BlendMode) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = blend
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = _tex
	return m

func _particles(mesh: Mesh, amount: int, life: float, gravity: Vector3, radius: float, size: float, colors: Array) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = mesh
	p.amount = amount
	p.lifetime = life
	p.gravity = gravity
	p.local_coords = false
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = 0.1
	p.initial_velocity_max = 0.4
	p.scale_amount_min = size * 0.7
	p.scale_amount_max = size * 1.2
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(0.25, 1.0))
	curve.add_point(Vector2(1, 0.25 if mesh == _quad else 2.2))
	curve.max_value = 2.5
	p.scale_amount_curve = curve
	var ramp := Gradient.new()
	var offsets := PackedFloat32Array()
	for i in colors.size():
		offsets.append(float(i) / (colors.size() - 1))
	ramp.offsets = offsets
	ramp.colors = PackedColorArray(colors)
	p.color_ramp = ramp
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return p
