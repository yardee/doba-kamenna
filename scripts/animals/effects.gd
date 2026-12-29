extends Node3D
## Small pooled effects of the wildlife: blood, splashes and rings on the water.

const SPOTS := 28
const RINGS := 10
const SPOT_SECONDS := 90.0

var _spots: Array[Decal] = []
var _spot_age := PackedFloat32Array()
var _next_spot := 0
var _rings: Array[MeshInstance3D] = []
var _ring_age := PackedFloat32Array()
var _ring_size := PackedFloat32Array()
var _next_ring := 0
var _bursts: Array[CPUParticles3D] = []
var _next_burst := 0
var _drops: Array[CPUParticles3D] = []
var _next_drops := 0

func _ready() -> void:
	var stain := _stain_texture()
	for i in SPOTS:
		var d := Decal.new()
		d.texture_albedo = stain
		d.size = Vector3(0.5, 0.7, 0.5)
		d.visible = false
		d.distance_fade_enabled = true
		d.distance_fade_begin = 28.0
		d.distance_fade_length = 8.0
		add_child(d)
		_spots.append(d)
		_spot_age.append(SPOT_SECONDS)
	var ring_mesh := PlaneMesh.new()
	ring_mesh.size = Vector2(2, 2)
	for i in RINGS:
		var m := MeshInstance3D.new()
		m.mesh = ring_mesh
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://scripts/animals/ring.gdshader")
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.visible = false
		add_child(m)
		_rings.append(m)
		_ring_age.append(1.0)
		_ring_size.append(1.0)
	for i in 4:
		_bursts.append(_emitter(14, 0.035, Color(0.24, 0.01, 0.01), 0.55, 2.4, 0.5))
		_drops.append(_emitter(34, 0.024, Color(0.72, 0.82, 0.86, 0.6), 0.6, 3.2, 0.95))

func _emitter(count: int, size: float, color: Color, life: float, speed: float, up: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.emitting = false
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = count
	p.lifetime = life
	p.direction = Vector3.UP
	p.spread = 80.0 - 40.0 * up
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector3(0, -9.0, 0)
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.5
	var s := SphereMesh.new()
	s.radius = size * 0.5
	s.height = size
	s.radial_segments = 6
	s.rings = 3
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.35
	if color.a < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	s.material = m
	p.mesh = s
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _stain_texture() -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = 5
	n.frequency = 0.09
	var img := Image.create(64, 64, true, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var d := Vector2(x - 31.5, y - 31.5).length() / 31.5
			var v := 1.0 - d + n.get_noise_2d(x, y) * 0.75 - 0.25
			var alpha := smoothstep(0.1, 0.22, v) * (1.0 - smoothstep(0.85, 1.0, d))
			img.set_pixel(x, y, Color(0.26, 0.015, 0.01, alpha * 0.9))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _process(delta: float) -> void:
	for i in RINGS:
		if _ring_age[i] < 1.0:
			_ring_age[i] += delta / 1.3
			var m := _rings[i]
			m.visible = _ring_age[i] < 1.0
			m.scale = Vector3.ONE * _ring_size[i] * (0.25 + _ring_age[i] * 1.1)
			(m.material_override as ShaderMaterial).set_shader_parameter("age", _ring_age[i])
	for i in SPOTS:
		if _spot_age[i] < SPOT_SECONDS:
			_spot_age[i] += delta
			_spots[i].albedo_mix = 1.0 - smoothstep(SPOT_SECONDS * 0.7, SPOT_SECONDS, _spot_age[i])
			_spots[i].visible = _spot_age[i] < SPOT_SECONDS

func ring(pos: Vector3, size: float) -> void:
	var m := _rings[_next_ring]
	m.global_position = Vector3(pos.x, Game.world.WATER_Y + 0.015, pos.z)
	_ring_age[_next_ring] = 0.0
	_ring_size[_next_ring] = size
	_next_ring = (_next_ring + 1) % RINGS

func splash(pos: Vector3, size: float) -> void:
	ring(pos, size * 1.4)
	var p := _drops[_next_drops]
	_next_drops = (_next_drops + 1) % _drops.size()
	p.global_position = Vector3(pos.x, Game.world.WATER_Y + 0.03, pos.z)
	p.initial_velocity_max = 2.0 + size * 2.0
	p.restart()
	if Game.audio:
		Game.audio.play("splash", pos, -10.0 + minf(size, 1.5) * 6.0)

func blood_burst(pos: Vector3, amount: float) -> void:
	var p := _bursts[_next_burst]
	_next_burst = (_next_burst + 1) % _bursts.size()
	p.global_position = pos
	p.scale = Vector3.ONE * (0.7 + amount * 0.5)
	p.restart()
	blood_spot(pos)

func blood_spot(pos: Vector3) -> void:
	var d := _spots[_next_spot]
	_spot_age[_next_spot] = 0.0
	_next_spot = (_next_spot + 1) % SPOTS
	d.global_position = Game.world.ground_point(pos.x, pos.z)
	d.rotation.y = randf() * TAU
	var s := randf_range(0.28, 0.6)
	d.size = Vector3(s, 0.7, s * randf_range(0.7, 1.2))
	d.visible = true
