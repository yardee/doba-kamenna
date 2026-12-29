extends Node3D
## One fish. Holds against the current in the river and shallows, keeps loosely to its school, darts from quick movement.

const ToolModel = preload("res://scripts/models/tool_model.gd")
const Gen = preload("res://scripts/world/terrain_gen.gd")

const SCHOOLS := 5
const CALM_SPEED := 0.45
const DART_SPEED := 4.6
const MIN_DEPTH := 0.3
const HOME_X := [2.0, 22.0, -16.0, 44.0, -60.0]
const CATCH_CALM := 0.95
const CATCH_SCARED := 0.4

static var _shader: Shader

var manager: Node3D
var school := 0
var gone_for := 0.0

var _mesh: MeshInstance3D
var _mat: ShaderMaterial
var _yaw := 0.0
var _speed := 0.0
var _want_yaw := 0.0
var _phase := 0.0
var _think := 0.0
var _scare := 0.0
var _goal := Vector3.ZERO
var _leap := -1.0
var _leap_in := 0.0
var _size := 1.0

func setup(new_manager: Node3D, index: int) -> void:
	manager = new_manager
	school = index % SCHOOLS
	_size = randf_range(1.5, 2.3)
	_leap_in = randf_range(8.0, 90.0)

func _ready() -> void:
	add_to_group("fish")
	if _shader == null:
		_shader = load("res://scripts/animals/fish.gdshader")
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mesh = MeshInstance3D.new()
	_mesh.mesh = ToolModel.mesh_for("ryba")
	_mesh.material_override = _mat
	_mesh.basis = (Basis(Vector3.RIGHT, -PI * 0.5) * Basis(Vector3.UP, PI)).scaled(Vector3.ONE * _size)
	_mesh.visibility_range_end = 45.0
	_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mesh)
	_place()

func is_available() -> bool:
	return visible and _leap < 0.0

func _place() -> void:
	for i in 30:
		var p := _spot(HOME_X[school] + randf_range(-9.0, 9.0))
		if Game.world.water_depth(p.x, p.z) > MIN_DEPTH + 0.1:
			position = p
			break
	_goal = position
	_yaw = randf() * TAU
	position.y = _swim_height()

## A place in the river at a given x, more often near the banks where people can reach.
func _spot(x: float) -> Vector3:
	var half: float = Gen.river_half(x) * 0.93
	var off := half * lerpf(0.35, 0.95, sqrt(randf())) * (1.0 if randf() < 0.5 else -1.0)
	return Vector3(x, 0, Gen.river_z(x) + off)

func _swim_height() -> float:
	var depth: float = Game.world.water_depth(position.x, position.z)
	return -clampf(depth * 0.5, 0.13, 0.42)

func _physics_process(delta: float) -> void:
	if gone_for > 0.0:
		gone_for -= delta * maxf(1.0, Game.time_scale)
		if gone_for <= 0.0:
			_place()
			visible = true
		return
	var center: Vector3 = Game.player.global_position if is_instance_valid(Game.player) and Game.player.is_inside_tree() else Game.world.PLAYER_SPAWN
	if absf(position.x - center.x) > 60.0 or absf(position.z - center.z) > 60.0:
		return
	if _leap >= 0.0:
		_fly(delta)
		return
	_scare = maxf(0.0, _scare - delta)
	_think -= delta
	if _think <= 0.0:
		_think = randf_range(0.12, 0.2)
		_decide()
	_leap_in -= delta
	if _leap_in <= 0.0:
		_leap_in = randf_range(35.0, 140.0)
		if Game.winter() < 0.5 and Game.world.water_depth(position.x, position.z) > 0.5:
			_leap = 0.0
			manager.splash(position, 0.35)
			return
	_swim(delta)

func _decide() -> void:
	for p: Node3D in manager.people:
		var d := Vector2(p.global_position.x - position.x, p.global_position.z - position.z).length()
		if d > 7.0:
			continue
		var pace: float = manager.speed_of(p)
		if d < 0.7 + 2.0 * smoothstep(0.8, 2.6, pace) + 3.4 * smoothstep(2.8, 5.5, pace):
			scare(p.global_position)
			return
	if _scare > 0.0:
		return
	if Vector2(_goal.x - position.x, _goal.z - position.z).length() < 0.5 or randf() < 0.02:
		var x := clampf(position.x + randf_range(-5.0, 5.0), HOME_X[school] - 13.0, HOME_X[school] + 13.0)
		_goal = _spot(x)
	var to := _goal - position
	_want_yaw = atan2(-to.x, -to.z)
	_speed = CALM_SPEED * (0.3 + 0.9 * absf(sin(manager.clock * 0.4 + get_index())))

func scare(from: Vector3) -> void:
	if _scare <= 0.4:
		_scare = randf_range(1.6, 2.6)
		var away := position - from
		_want_yaw = atan2(-away.x, -away.z) + randf_range(-0.5, 0.5)
		if randf() < 0.3:
			manager.splash(position, 0.25)
		_goal = position + Vector3(signf(away.x) * 6.0, 0, 0)

func _swim(delta: float) -> void:
	var fast := smoothstep(0.0, 1.2, _scare)
	var v := lerpf(_speed, DART_SPEED, fast)
	var turn := lerpf(1.6, 9.0, fast) * delta
	_yaw += clampf(angle_difference(_yaw, _want_yaw), -turn, turn)
	var dir := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var next := position + dir * v * delta
	var probe := position + dir * (0.35 + v * 0.16)
	if Game.world.water_depth(probe.x, probe.z) < MIN_DEPTH:
		var along := Vector3(1, 0, Gen.river_slope(position.x)).normalized()
		if along.dot(dir) < 0.0:
			along = -along
		var inward := Vector3(0, 0, signf(Gen.river_z(position.x) - position.z))
		var d := along + inward * 0.7
		_want_yaw = atan2(-d.x, -d.z)
		if Game.world.water_depth(next.x, next.z) < MIN_DEPTH - 0.06:
			next = position + inward * minf(v, 1.0) * delta
			_goal = position
	next.y = lerpf(position.y, _swim_height() - fast * 0.05, 1.0 - exp(-delta * 2.5))
	position = next
	rotation = Vector3(0, _yaw, 0)
	_phase = fposmod(_phase + delta * (4.0 + v * 7.0), TAU)
	_mat.set_shader_parameter("phase", _phase)
	_mat.set_shader_parameter("wag", 0.7 + 0.8 * fast)

func _fly(delta: float) -> void:
	_leap += delta / 0.75
	var dir := Vector3(-sin(_yaw), 0, -cos(_yaw))
	var next := position + dir * 1.3 * delta
	if Game.world.water_depth(next.x, next.z) > MIN_DEPTH:
		position.x = next.x
		position.z = next.z
	position.y = -0.2 + sin(clampf(_leap, 0.0, 1.0) * PI) * 0.75
	rotation = Vector3(cos(clampf(_leap, 0.0, 1.0) * PI) * 1.0, _yaw, 0)
	_phase = fposmod(_phase + delta * 26.0, TAU)
	_mat.set_shader_parameter("phase", _phase)
	if _leap >= 1.0:
		_leap = -1.0
		manager.splash(position, 0.45)

## One attempt with a harpoon, a spear or bare hands. A startled fish mostly escapes. The caller adds the item.
func catch_fish() -> bool:
	if not visible or gone_for > 0.0:
		return false
	var chance := CATCH_SCARED if _scare > 0.0 else CATCH_CALM
	if _leap >= 0.0:
		chance = 0.1
	if randf() > chance:
		_scare = 0.0
		scare(position + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)))
		return false
	manager.splash(position, 0.6)
	visible = false
	_leap = -1.0
	_scare = 0.0
	gone_for = randf_range(110.0, 200.0) * (1.0 + 0.8 * Game.winter())
	return true
