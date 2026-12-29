extends Node3D
## Sun, moon, stars, clouds, fog and snowfall driven by the game clock.
const G = preload("res://scripts/world/wglobals.gd")
const Tex = preload("res://scripts/world/tex.gd")

const SUNRISE := 5.7
const SUNSET := 19.8

var env: Environment
var sun: DirectionalLight3D
var moon: DirectionalLight3D
## 0..1, read-only for others: how strongly it snows right now.
var snowfall := 0.0

var _sky_mat: ShaderMaterial
var _snow_mat: ShaderMaterial
var _flakes: MultiMeshInstance3D
var _drift := 0.0
var _last_key := -1.0

func _ready() -> void:
	G.ensure()
	_sky_mat = G.material("sky", {"t_fbm": Tex.noise("fbm")})
	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.0
	env.tonemap_white = 6.0
	env.ssao_enabled = true
	env.ssao_radius = 1.4
	env.ssao_intensity = 2.2
	env.ssao_power = 1.4
	env.ssao_light_affect = 0.12
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.15
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_height = 1.0
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.04
	env.adjustment_saturation = 1.06
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = _light(true)
	moon = _light(false)
	_build_flakes()
	_update(true)

func _light(main: bool) -> DirectionalLight3D:
	var l := DirectionalLight3D.new()
	l.shadow_enabled = true
	l.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	l.directional_shadow_max_distance = 115.0
	l.directional_shadow_split_1 = 0.07
	l.directional_shadow_split_2 = 0.2
	l.directional_shadow_split_3 = 0.48
	l.directional_shadow_blend_splits = true
	l.directional_shadow_fade_start = 0.85
	l.shadow_bias = 0.05
	l.shadow_normal_bias = 1.3
	l.light_angular_distance = 0.0
	l.shadow_blur = 1.2
	l.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	l.light_specular = 1.0 if main else 0.7
	add_child(l)
	return l

func _build_flakes() -> void:
	_snow_mat = G.material("snowfall")
	var quad := QuadMesh.new()
	quad.size = Vector2(0.01, 0.01)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 6500
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	for i in mm.instance_count:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(rng.randf() * 26.0, rng.randf() * 16.0, rng.randf() * 26.0)))
	mm.custom_aabb = AABB(Vector3(-400, -50, -400), Vector3(800, 200, 800))
	_flakes = MultiMeshInstance3D.new()
	_flakes.multimesh = mm
	_flakes.material_override = _snow_mat
	_flakes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flakes.visible = false
	add_child(_flakes)

func _process(delta: float) -> void:
	_drift += delta * 0.0012 * (1.0 if Game.state != "paused" else 0.0)
	_update(false)

static func _dir(angle: float) -> Vector3:
	return Vector3(cos(angle), sin(angle) * 0.86, sin(angle) * 0.5 + 0.18).normalized()

func sun_angle() -> float:
	var h: float = Game.hour
	if h >= SUNRISE and h <= SUNSET:
		return PI * (h - SUNRISE) / (SUNSET - SUNRISE)
	var night := 24.0 - (SUNSET - SUNRISE)
	return PI + PI * fposmod(h - SUNSET, 24.0) / night

func _update(force: bool) -> void:
	var key: float = Game.day * 24.0 + Game.hour + Game.winter() * 0.01
	if not force and absf(key - _last_key) < 0.004:
		return
	_last_key = key
	var a := sun_angle()
	var sd := _dir(a)
	var md := _dir(a + PI)
	var e := sd.y
	var day := smoothstep(-0.10, 0.28, e)
	var night := 1.0 - smoothstep(-0.22, 0.02, e)
	var dusk := smoothstep(-0.24, -0.02, e) * (1.0 - smoothstep(0.08, 0.42, e))
	var winter: float = Game.winter()
	var dawn := smoothstep(4.0, 5.6, Game.hour) * (1.0 - smoothstep(7.4, 9.6, Game.hour))

	sun.visible = e > -0.03
	sun.light_energy = smoothstep(-0.03, 0.22, e) * lerpf(1.75, 1.25, winter)
	sun.light_color = Color(1.0, 0.50, 0.24).lerp(Color(1.0, 0.94, 0.83), smoothstep(0.02, 0.5, e))
	moon.visible = not sun.visible
	moon.light_energy = smoothstep(0.02, 0.3, md.y) * 0.55
	moon.light_color = Color(0.56, 0.70, 1.0)
	sun.basis = Basis.looking_at(-sd, Vector3.UP if absf(sd.y) < 0.98 else Vector3.RIGHT)
	moon.basis = Basis.looking_at(-md, Vector3.UP if absf(md.y) < 0.98 else Vector3.RIGHT)

	var grey := winter * 0.6
	var top := Color(0.010, 0.017, 0.042).lerp(Color(0.125, 0.27, 0.56), day).lerp(Color(0.13, 0.17, 0.36), dusk * 0.55)
	var horizon := Color(0.030, 0.045, 0.085).lerp(Color(0.56, 0.67, 0.77), day).lerp(Color(0.62, 0.42, 0.36), dusk * 0.6)
	top = top.lerp(Color(0.42, 0.48, 0.56) * (0.05 + 0.95 * day), grey * day)
	horizon = horizon.lerp(Color(0.66, 0.70, 0.75) * (0.05 + 0.95 * day), grey * day)
	_sky_mat.set_shader_parameter("sun_dir", sd)
	_sky_mat.set_shader_parameter("moon_dir", md)
	_sky_mat.set_shader_parameter("top_color", _v(top))
	_sky_mat.set_shader_parameter("horizon_color", _v(horizon))
	_sky_mat.set_shader_parameter("glow_color", Vector3(1.0, 0.42, 0.16))
	_sky_mat.set_shader_parameter("glow", dusk * (1.0 - grey * 0.5))
	_sky_mat.set_shader_parameter("stars", night)
	_sky_mat.set_shader_parameter("cover", lerpf(0.44, 0.60, winter))
	_sky_mat.set_shader_parameter("drift", _drift + key * 0.012)
	_sky_mat.set_shader_parameter("sky_angle", key * 0.12)
	_sky_mat.set_shader_parameter("cloud_light", _v(Color(0.045, 0.058, 0.09).lerp(Color(0.98, 0.97, 0.95), day).lerp(Color(1.0, 0.60, 0.42), dusk * 0.7)))
	_sky_mat.set_shader_parameter("cloud_dark", _v(Color(0.018, 0.024, 0.042).lerp(Color(0.50, 0.55, 0.62), day).lerp(Color(0.36, 0.25, 0.32), dusk * 0.7)))

	env.ambient_light_color = Color(0.16, 0.22, 0.38).lerp(Color(0.62, 0.70, 0.82), day)
	env.ambient_light_sky_contribution = lerpf(0.35, 0.85, day)
	env.ambient_light_energy = lerpf(2.1, 0.85, day)

	env.fog_light_color = horizon.lerp(Color(0.80, 0.70, 0.62), dawn * 0.35 * day)
	env.fog_light_energy = 1.0
	env.fog_sun_scatter = 0.12 * day + 0.17 * dusk
	env.fog_density = lerpf(0.0022, 0.0034, winter) + dawn * 0.0045 + night * 0.001
	env.fog_height = lerpf(1.0, 2.6, dawn)
	env.fog_height_density = 0.02 + dawn * 0.20 + night * 0.035
	env.fog_aerial_perspective = 0.35
	env.tonemap_exposure = lerpf(1.25, 1.0, day) - winter * day * 0.2

	snowfall = smoothstep(0.25, 0.8, winter) * (0.35 + 0.65 * smoothstep(-0.2, 0.7, sin(key * 0.55)))
	_flakes.visible = snowfall > 0.01
	_snow_mat.set_shader_parameter("amount", snowfall)
	_snow_mat.set_shader_parameter("tint", _v(Color(0.16, 0.20, 0.30).lerp(Color(0.92, 0.95, 1.0), day)))
	G.put("w_night", night)
	G.put("w_wind", 0.35 + 0.35 * sin(key * 0.7) * sin(key * 0.23) + winter * 0.2)
	if Game.world and Game.world.has_method("set_snow"):
		Game.world.set_snow(smoothstep(0.4, 0.95, winter))
	if Game.world and Game.world.has_method("set_cave_light"):
		Game.world.set_cave_light(Color(0.50, 0.50, 0.58).lerp(Color(0.62, 0.68, 0.76), day), lerpf(2.2, 0.45, day), day)

static func _v(c: Color) -> Vector3:
	return Vector3(c.r, c.g, c.b)
