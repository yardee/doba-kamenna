extends RefCounted
## Global shader parameters shared by terrain, flora, water and sky. Must exist before any shader using them is loaded.

const DEFAULTS := {"w_snow": 0.0, "w_autumn": 0.0, "w_leaf_drop": 0.0, "w_wind": 0.5, "w_night": 0.0}
static var ready := false

static func ensure() -> void:
	if ready:
		return
	ready = true
	for key: String in DEFAULTS:
		RenderingServer.global_shader_parameter_add(key, RenderingServer.GLOBAL_VAR_TYPE_FLOAT, DEFAULTS[key])
	RenderingServer.global_shader_parameter_add("w_player", RenderingServer.GLOBAL_VAR_TYPE_VEC3, Vector3(0, -100, 0))

static func put(key: String, value: Variant) -> void:
	ensure()
	RenderingServer.global_shader_parameter_set(key, value)

static func material(shader: String, params := {}) -> ShaderMaterial:
	ensure()
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/world/shaders/%s.gdshader" % shader)
	for k: String in params:
		m.set_shader_parameter(k, params[k])
	return m
