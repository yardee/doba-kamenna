extends Node3D
## Everything the hearth looks like. fire.gd only feeds it strength, ember heat and events.
const FLAME := preload("res://scripts/fire/flame.gdshader")
const HEARTH := preload("res://scripts/fire/hearth.gdshader")

const LIGHT_COLOR := Color(1.0, 0.62, 0.32)
const LIGHT_LOW := Color(1.0, 0.43, 0.17)
const HALF_BOX := Vector3(1.0, 1.35, 1.0)
const LOGS := 8

var strength := 0.0
var ember := 0.0
var smoulder := 0.0

var _noise: ImageTexture3D
var _flame: ShaderMaterial
var _flame_mesh: MeshInstance3D
var _materials: Array[ShaderMaterial] = []
var _logs: Array[MeshInstance3D] = []
var _log_rest: Array[Transform3D] = []
var _log_count := 0
var _light: OmniLight3D
var _glow: OmniLight3D
var _smoke: GPUParticles3D
var _wisp: GPUParticles3D
var _sparks: GPUParticles3D
var _burst: GPUParticles3D
var _clock := 0.0
var _flare := 0.0
var _flicker := FastNoiseLite.new()
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	_rng.seed = 41
	_flicker.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_flicker.frequency = 1.0
	_noise = _noise_volume()
	_build_ground()
	_build_stones()
	_build_coals()
	_build_logs()
	_build_flame()
	_build_lights()
	_build_particles()

func _process(delta: float) -> void:
	_clock += delta * lerpf(0.75, 1.1, strength)
	_flare = move_toward(_flare, 0.0, delta * 0.9)
	_flame.set_shader_parameter("clock", _clock)
	_flame.set_shader_parameter("strength", strength)
	_flame.set_shader_parameter("flare", _flare)
	_flame_mesh.visible = strength > 0.005
	for m in _materials:
		m.set_shader_parameter("clock", _clock)
		m.set_shader_parameter("ember", ember)

	var slow := _flicker.get_noise_2d(_clock * 1.7, 3.0)
	var fast := _flicker.get_noise_2d(_clock * 6.5, 11.0)
	var shiver := 1.0 + slow * 0.2 + fast * 0.17 * lerpf(1.6, 1.0, strength)
	_light.visible = strength > 0.005
	_light.light_energy = (lerpf(1.1, 7.0, strength) * smoothstep(0.0, 0.08, strength) + _flare * 2.2) * shiver
	_light.omni_range = lerpf(6.0, 17.0, strength)
	_light.light_color = LIGHT_LOW.lerp(LIGHT_COLOR, smoothstep(0.05, 0.5, strength))
	_light.position = Vector3(_flicker.get_noise_2d(_clock * 2.6, 20.0) * 0.1, lerpf(0.6, 1.15, strength) + fast * 0.05, _flicker.get_noise_2d(_clock * 2.6, 40.0) * 0.1)
	_glow.visible = ember > 0.02
	_glow.light_energy = ember * (0.75 + slow * 0.2)

	_smoke.amount_ratio = lerpf(0.35, 1.0, strength)
	_smoke.emitting = strength > 0.02
	_sparks.amount_ratio = clampf(strength * strength + _flare * 0.4, 0.05, 1.0)
	_sparks.emitting = strength > 0.1
	_wisp.emitting = strength <= 0.02 and smoulder > 0.02
	_wisp.amount_ratio = clampf(smoulder, 0.15, 1.0)

## fuel_ratio 0..1 decides how many logs still lie on the fire and how burnt they are.
func set_logs(fuel_ratio: float, animate: bool) -> void:
	var wanted := clampi(int(ceil(sqrt(fuel_ratio) * LOGS)), 2, LOGS)
	if wanted == _log_count and animate:
		_char_logs(fuel_ratio)
		return
	for i in LOGS:
		var node := _logs[i]
		var show_it := i < wanted
		if show_it and i >= _log_count and animate:
			node.visible = true
			node.transform = _log_rest[i].translated(Vector3(0, 0.55, 0))
			node.scale = Vector3.ONE * 0.9
			var tween := create_tween()
			tween.tween_property(node, "transform", _log_rest[i], 0.32).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		elif show_it != node.visible:
			node.visible = show_it
			node.transform = _log_rest[i]
	_log_count = wanted
	_char_logs(fuel_ratio)

func _char_logs(fuel_ratio: float) -> void:
	var level := sqrt(fuel_ratio) * LOGS
	for i in _log_count:
		var fresh := clampf((level - i) / 3.0, 0.0, 1.0)
		_logs[i].set_instance_shader_parameter("charring", 1.0 if level <= 2.0 else lerpf(1.0, 0.45, fresh))

func flare_up(amount: float) -> void:
	_flare = minf(1.0, _flare + amount)
	_burst.amount_ratio = clampf(amount, 0.2, 1.0)
	_burst.restart()

func _noise_volume() -> ImageTexture3D:
	var fractal := FastNoiseLite.new()
	fractal.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fractal.frequency = 0.075
	fractal.fractal_octaves = 3
	fractal.seed = 7
	var size := 48
	var tex := ImageTexture3D.new()
	tex.create(Image.FORMAT_L8, size, size, size, false, fractal.get_seamless_image_3d(size, size, size))
	return tex

func _material(params: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = HEARTH
	m.set_shader_parameter("noise_tex", _noise)
	m.set_shader_parameter("hearth", global_position)
	for key in params:
		m.set_shader_parameter(key, params[key])
	_materials.append(m)
	return m

func _add_mesh(mesh: Mesh, material: Material, shadows := true) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node

func _build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 9
	var sides := 36
	for r in rings + 1:
		var k := float(r) / rings
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var radius := k * 0.78
			var bump := _flicker.get_noise_2d(cos(a) * radius * 4.0, sin(a) * radius * 4.0) * 0.022
			var h := 0.075 * (1.0 - smoothstep(0.0, 0.6, radius)) + bump * (1.0 - k) + lerpf(0.012, -0.02, smoothstep(0.85, 1.0, k))
			var ash := smoothstep(0.75, 0.25, radius)
			var tint := Color(0.2, 0.17, 0.15).lerp(Color(0.44, 0.42, 0.4), ash * 0.85)
			tint.a = smoothstep(0.42, 0.05, radius) * 0.85
			st.set_color(tint)
			st.add_vertex(Vector3(cos(a) * radius, h, sin(a) * radius))
	for r in rings:
		for s in sides:
			var i := r * (sides + 1) + s
			for k in [i, i + sides + 1, i + 1, i + 1, i + sides + 1, i + sides + 2]:
				st.add_index(k)
	st.generate_normals()
	_add_mesh(st.commit(), _material({"detail": 1.9}), false)
	_build_soot()

## Scorched floor around the ring. Follows the cave floor when the world is there.
func _build_soot() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cells := 14
	for z in cells + 1:
		for x in cells + 1:
			var uv := Vector2(x, z) / cells
			var p := Vector3(uv.x - 0.5, 0, uv.y - 0.5) * 3.0
			if Game.world and Game.world.has_method("height_at"):
				var at := to_global(p)
				p.y = Game.world.height_at(at.x, at.z) - global_position.y
			st.set_uv(uv)
			st.set_normal(Vector3.UP)
			st.add_vertex(p + Vector3.UP * 0.012)
	for z in cells:
		for x in cells:
			var i := z * (cells + 1) + x
			for k in [i, i + 1, i + cells + 1, i + 1, i + cells + 2, i + cells + 1]:
				st.add_index(k)
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = _soot_texture()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	mat.render_priority = -1
	_add_mesh(st.commit(), mat, false)

func _soot_texture() -> ImageTexture:
	var size := 128
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) / size * 2.0 - Vector2.ONE
			var n := _flicker.get_noise_2d(p.x * 2.6, p.y * 2.6 + 30.0) * 0.5 + _flicker.get_noise_2d(p.x * 9.0 + 7.0, p.y * 9.0) * 0.3
			var a := smoothstep(0.95, 0.42, p.length() + n * 0.3) * 0.82
			img.set_pixel(x, y, Color(0.1, 0.085, 0.075).lerp(Color(0.3, 0.28, 0.26), clampf(n + 0.25, 0.0, 1.0)) * Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _build_stones() -> void:
	var material := _material({"detail": 2.4, "glow_gain": 0.0})
	var count := 12
	for i in count:
		var a := TAU * i / count + _rng.randf_range(-0.08, 0.08)
		var ring := _rng.randf_range(0.71, 0.84)
		var size := Vector3(_rng.randf_range(0.17, 0.29), _rng.randf_range(0.1, 0.22), _rng.randf_range(0.13, 0.2))
		var at := Vector3(cos(a) * ring, size.y * 0.42, sin(a) * ring)
		var tint: Color = [Color(0.5, 0.46, 0.4), Color(0.42, 0.41, 0.4), Color(0.53, 0.44, 0.35), Color(0.38, 0.38, 0.39)][i % 4]
		var turn := Basis(Vector3.UP, -a + PI * 0.5 + _rng.randf_range(-0.35, 0.35)) * Basis(Vector3.BACK, _rng.randf_range(-0.22, 0.22))
		var node := _add_mesh(_stone_mesh(size, tint, turn.inverse() * -Vector3(cos(a), 0, sin(a)), i), material)
		node.transform = Transform3D(turn, at)

func _stone_mesh(size: Vector3, tint: Color, inward: Vector3, index: int) -> ArrayMesh:
	var sphere := SphereMesh.new()
	sphere.radius = 1.0
	sphere.height = 2.0
	sphere.radial_segments = 14
	sphere.rings = 8
	var source: PackedVector3Array = sphere.get_mesh_arrays()[Mesh.ARRAY_VERTEX]
	var indices: PackedInt32Array = sphere.get_mesh_arrays()[Mesh.ARRAY_INDEX]
	var planes: Array[Plane] = []
	for i in 11:
		planes.append(Plane(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.3, 1), _rng.randf_range(-1, 1)).normalized(), _rng.randf_range(0.58, 0.82)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for v in source:
		var p := v
		for plane in planes:
			var over := plane.distance_to(p)
			if over > 0.0:
				p -= plane.normal * over * 0.96
		p *= 1.0 + _flicker.get_noise_3d(v.x * 1.3 + index * 9.0, v.y * 1.3, v.z * 1.3) * 0.16
		var soot := smoothstep(-0.15, 0.6, p.dot(inward) + _flicker.get_noise_3d(v.x * 2.5, v.y * 2.5 + index * 4.0, v.z * 2.5) * 0.3)
		var c := tint.lerp(Color(0.15, 0.135, 0.13), soot * 0.92)
		c.a = 0.0
		st.set_color(c)
		st.add_vertex(p * size)
	for i in indices:
		st.add_index(i)
	st.generate_normals()
	return st.commit()

func _build_coals() -> void:
	var lump := SphereMesh.new()
	lump.radius = 0.5
	lump.height = 0.8
	lump.radial_segments = 6
	lump.rings = 3
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = lump
	multi.instance_count = 110
	for i in multi.instance_count:
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf()) * 0.52
		var size := _rng.randf_range(0.045, 0.115)
		var turn := Basis.from_euler(Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU).scaled(Vector3(size, size * 0.75, size * 1.15))
		var h := 0.075 * (1.0 - smoothstep(0.0, 0.6, r)) + size * 0.2
		multi.set_instance_transform(i, Transform3D(turn, Vector3(cos(a) * r, h, sin(a) * r)))
		var c := Color(0.17, 0.15, 0.145).lerp(Color(0.5, 0.48, 0.46), _rng.randf() * _rng.randf())
		c.a = _rng.randf_range(0.5, 1.25)
		multi.set_instance_color(i, c)
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = _material({"detail": 1.2})
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)

func _build_logs() -> void:
	var material := _material({"detail": 2.2, "grain_stretch": 0.22})
	for i in LOGS:
		var a := i * 2.4 + 0.5
		var out := Vector3(cos(a), 0, sin(a))
		var radius := _rng.randf_range(0.045, 0.075)
		var foot: Vector3
		var head: Vector3
		if i < 3:
			var side := Vector3(-out.z, 0, out.x) * (i - 1) * 0.13
			foot = out * 0.5 + side + Vector3.UP * (0.1 + i * 0.05)
			head = -out * 0.47 + side + Vector3.UP * (0.12 + i * 0.06)
		else:
			foot = out * _rng.randf_range(0.46, 0.55) + Vector3.UP * 0.08
			head = -out * 0.09 + Vector3.UP * _rng.randf_range(0.5, 0.64)
		var axis := (head - foot).normalized()
		var side_axis := axis.cross(Vector3.UP).normalized()
		var node := _add_mesh(_log_mesh(foot.distance_to(head), radius, i), material, false)
		node.transform = Transform3D(Basis(side_axis, axis, side_axis.cross(axis)), foot)
		node.visible = false
		_logs.append(node)
		_log_rest.append(node.transform)

func _log_mesh(length: float, radius: float, index: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 9
	var sides := 10
	var bark: Color = [Color(0.46, 0.34, 0.24), Color(0.52, 0.4, 0.28), Color(0.4, 0.31, 0.23)][index % 3]
	bark.a = 1.0
	var bend := Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1)) * 0.035
	for r in rings + 1:
		var k := float(r) / rings
		for s in sides + 1:
			var a := TAU * (s % sides) / sides
			var bump := 1.0 + 0.24 * _flicker.get_noise_3d(cos(a) * 1.6 + index * 5.0, k * 2.2, sin(a) * 1.6)
			var w := radius * bump * lerpf(1.06, 0.82, k)
			st.set_color(bark)
			st.add_vertex(Vector3(cos(a) * w, k * length, sin(a) * w) + bend * sin(k * PI))
	for r in rings:
		for s in sides:
			var i := r * (sides + 1) + s
			for k in [i, i + 1, i + sides + 1, i + 1, i + sides + 2, i + sides + 1]:
				st.add_index(k)
	st.generate_normals()
	var mesh := st.commit()
	var caps := SurfaceTool.new()
	caps.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cut := Color(0.74, 0.58, 0.4, 1.0)
	for end in 2:
		var y := float(end) * length
		var up := 1.0 if end == 1 else -1.0
		for s in sides:
			var points := [Vector3(0, y + up * 0.012, 0)]
			for t: int in [s, s + 1]:
				var a := TAU * (t % sides) / sides
				var bump := 1.0 + 0.24 * _flicker.get_noise_3d(cos(a) * 1.6 + index * 5.0, end * 2.2, sin(a) * 1.6)
				var w := radius * bump * (0.82 if end == 1 else 1.06)
				points.append(Vector3(cos(a) * w, y, sin(a) * w))
			if end == 0:
				points = [points[0], points[2], points[1]]
			for p in points:
				caps.set_color(cut)
				caps.set_normal(Vector3(0, up, 0))
				caps.add_vertex(p)
	caps.commit(mesh)
	return mesh

func _build_flame() -> void:
	var box := BoxMesh.new()
	box.size = HALF_BOX * 2.0
	_flame = ShaderMaterial.new()
	_flame.shader = FLAME
	_flame.render_priority = 1
	_flame.set_shader_parameter("noise_tex", _noise)
	_flame.set_shader_parameter("half_box", HALF_BOX)
	var arrays := box.get_mesh_arrays()
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	for i in points.size():
		points[i] += Vector3.UP * HALF_BOX.y
	arrays[Mesh.ARRAY_VERTEX] = points
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_flame_mesh = _add_mesh(mesh, _flame, false)
	_flame_mesh.position.y = 0.05

func _build_lights() -> void:
	_light = OmniLight3D.new()
	_light.shadow_enabled = true
	_light.omni_attenuation = 0.85
	_light.light_size = 0.12
	_light.shadow_bias = 0.06
	_light.shadow_blur = 1.6
	_light.light_volumetric_fog_energy = 0.6
	add_child(_light)
	_glow = OmniLight3D.new()
	_glow.light_color = Color(1.0, 0.27, 0.07)
	_glow.omni_range = 2.4
	_glow.position.y = 0.4
	add_child(_glow)

func _build_particles() -> void:
	_smoke = _smoke_emitter(26, 4.6, 0.13, Vector2(0.45, 1.5))
	_smoke.position.y = 1.0
	_wisp = _smoke_emitter(12, 4.2, 0.17, Vector2(0.09, 0.55))
	_wisp.position.y = 0.16
	_sparks = _spark_emitter(26, 1.9)
	_burst = _spark_emitter(60, 1.5)
	_burst.one_shot = true
	_burst.explosiveness = 0.85
	_burst.emitting = false

func _curve_texture(points: Array) -> CurveTexture:
	var curve := Curve.new()
	for p in points:
		curve.add_point(p)
	var tex := CurveTexture.new()
	tex.curve = curve
	return tex

func _ramp(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array(stops.map(func(s): return s[0]))
	g.colors = PackedColorArray(stops.map(func(s): return s[1]))
	var tex := GradientTexture1D.new()
	tex.gradient = g
	return tex

func _smoke_emitter(amount: int, lifetime: float, alpha: float, size: Vector2) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.preprocess = lifetime * 0.6
	p.emitting = false
	p.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 6, 5))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = size.x * 0.3
	m.direction = Vector3.UP
	m.spread = 9.0
	m.initial_velocity_min = 0.5
	m.initial_velocity_max = 0.8
	m.gravity = Vector3(0, 0.02, 0)
	m.damping_min = 0.06
	m.damping_max = 0.12
	m.angle_min = -180.0
	m.angle_max = 180.0
	m.angular_velocity_min = -14.0
	m.angular_velocity_max = 14.0
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 0.35
	m.turbulence_noise_scale = 2.2
	m.turbulence_influence_min = 0.02
	m.turbulence_influence_max = 0.07
	m.scale_min = 0.8
	m.scale_max = 1.2
	m.scale_curve = _curve_texture([Vector2(0, size.x / size.y), Vector2(1, 1)])
	var tint := Color(0.42, 0.39, 0.37)
	m.color_ramp = _ramp([[0.0, Color(tint, 0.0)], [0.14, Color(tint, alpha)], [0.55, Color(tint, alpha * 0.55)], [1.0, Color(tint, 0.0)]])
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * size.y
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	mat.albedo_texture = _smoke_texture()
	mat.proximity_fade_enabled = true
	mat.proximity_fade_distance = 0.5
	mat.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	mat.distance_fade_min_distance = 0.4
	mat.distance_fade_max_distance = 1.6
	mat.disable_receive_shadows = true
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p

func _smoke_texture() -> ImageTexture:
	var size := 96
	var img := Image.create(size, size, true, Image.FORMAT_RGBA8)
	for y in size:
		for x in size:
			var p := Vector2(x + 0.5, y + 0.5) / size * 2.0 - Vector2.ONE
			var n := _flicker.get_noise_2d(p.x * 1.7 + 5.0, p.y * 1.7) * 0.5 + _flicker.get_noise_2d(p.x * 4.0, p.y * 4.0 + 9.0) * 0.28
			var a := smoothstep(1.0, 0.1, p.length() + n * 0.45) * smoothstep(1.0, 0.8, p.length())
			img.set_pixel(x, y, Color(1, 1, 1, a * (0.8 + n * 0.5)))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _dot_texture() -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	g.colors = PackedColorArray([Color.WHITE, Color(0.8, 0.8, 0.8, 0.8), Color(0, 0, 0, 0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 16
	tex.height = 16
	return tex

func _spark_emitter(amount: int, lifetime: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.randomness = 0.7
	p.position.y = 0.3
	p.visibility_aabb = AABB(Vector3(-2.5, -0.5, -2.5), Vector3(5, 5, 5))
	var m := ParticleProcessMaterial.new()
	m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	m.emission_sphere_radius = 0.24
	m.direction = Vector3.UP
	m.spread = 24.0
	m.initial_velocity_min = 0.9
	m.initial_velocity_max = 2.5
	m.gravity = Vector3(0, 0.25, 0)
	m.damping_min = 0.4
	m.damping_max = 0.9
	m.lifetime_randomness = 0.6
	m.turbulence_enabled = true
	m.turbulence_noise_strength = 2.2
	m.turbulence_noise_scale = 3.0
	m.turbulence_influence_min = 0.05
	m.turbulence_influence_max = 0.16
	m.scale_min = 0.45
	m.scale_max = 1.3
	m.scale_curve = _curve_texture([Vector2(0, 1), Vector2(0.7, 0.8), Vector2(1, 0.1)])
	m.color_ramp = _ramp([[0.0, Color(5.5, 3.2, 1.1)], [0.45, Color(4.2, 1.3, 0.22)], [1.0, Color(1.1, 0.1, 0.01)]])
	p.process_material = m
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.034
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = _dot_texture()
	mat.disable_fog = true
	mat.render_priority = 2
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true
	quad.material = mat
	p.draw_pass_1 = quad
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	return p
