extends Node3D
## Over-the-shoulder camera. Rock stops it hard, a tree trunk only pulls it in softly so that running through a forest stays calm.

const RADIUS := 0.24
const PITCH_MIN := -1.15
const PITCH_MAX := 0.95
const HEAD := 1.56
## Bodies closer than this to the lens are left out of the picture; their shadow stays.
const HIDE_DISTANCE := 0.85
const HIDDEN_LAYER := 1 << 19

var yaw := PI
var pitch := -0.12
var camera := Camera3D.new()
var body_visual: Node3D
var exclude: Array[RID] = []

var _length := 3.4
var _distance := 3.4
var _shoulder := 0.58
var _lift := 0.14
var _height := HEAD
var _trauma := 0.0
var _dip := 0.0
var _hidden := false
var _shape := SphereShape3D.new()
var _query := PhysicsShapeQueryParameters3D.new()
var _time := 0.0

func _ready() -> void:
	top_level = true
	_shape.radius = RADIUS
	_query.shape = _shape
	_query.collision_mask = 1
	camera.fov = 68.0
	camera.near = 0.06
	camera.far = 900.0
	camera.cull_mask = 0xfffff & ~HIDDEN_LAYER
	add_child(camera)
	camera.make_current()

func turn(by: Vector2) -> void:
	yaw = wrapf(yaw - by.x, -PI, PI)
	pitch = clampf(pitch - by.y, PITCH_MIN, PITCH_MAX)

func shake(amount: float) -> void:
	_trauma = minf(1.0, _trauma + amount)

func dip(amount: float) -> void:
	_dip = minf(0.35, _dip + amount)

func flat_forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))

func forward() -> Vector3:
	return -Basis.from_euler(Vector3(pitch, yaw, 0.0)).z

## Where the ray through the middle of the screen lands, starting beyond the character's own body.
func aim_point(reach := 90.0) -> Vector3:
	var dir := forward()
	var from := camera.global_position + dir * (_length + 0.2)
	var q := PhysicsRayQueryParameters3D.create(from, from + dir * reach, 3, exclude)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return hit["position"] if hit else from + dir * reach

func update(delta: float, feet: Vector3, aiming: bool, tight: bool, sprint: float, low: float) -> void:
	_time += delta
	var ease_in := 1.0 - exp(-9.0 * delta)
	_distance = lerpf(_distance, 1.75 if aiming else (2.7 if tight else 3.5), ease_in)
	_shoulder = lerpf(_shoulder, 0.72 if aiming else 0.58, ease_in)
	_lift = lerpf(_lift, 0.24 if aiming else 0.14, ease_in)
	_height = lerpf(_height, HEAD - low, 1.0 - exp(-5.0 * delta))
	camera.fov = lerpf(camera.fov, 47.0 if aiming else 68.0 + 5.0 * sprint, 1.0 - exp(-7.0 * delta))
	_dip = lerpf(_dip, 0.0, 1.0 - exp(-8.0 * delta))

	var focus := feet + Vector3.UP * (_height - _dip)
	var basis_ := Basis.from_euler(Vector3(pitch, yaw, 0.0))
	var arm := basis_ * Vector3(_shoulder, _lift, _distance)
	var full := arm.length()
	var limits := _clearance(focus, arm)
	var hard: float = limits[0] * full
	var want := minf(hard, limits[1] * full)
	_length = lerpf(_length, want, 1.0 - exp(-(16.0 if want < _length else 4.5) * delta))
	_length = minf(_length, hard)
	var at := focus + arm / full * _length
	if Game.world and Game.world.is_water(at.x, at.z):
		var raise: float = Game.world.WATER_Y + 0.35 - at.y
		if raise > 0.0:
			at.y += raise
			if not aiming:
				basis_ = Basis.from_euler(Vector3(pitch - atan2(raise, _length), yaw, 0.0))
	_trauma = maxf(0.0, _trauma - delta * 1.7)
	var s := _trauma * _trauma
	camera.global_transform = Transform3D(basis_ * Basis.from_euler(Vector3(sin(_time * 47.0), sin(_time * 39.0 + 1.0), sin(_time * 53.0 + 2.0)) * s * 0.055), at)
	_hide_body(_length < HIDE_DISTANCE)

## Free share of the arm as [rock, trunks].
func _clearance(from: Vector3, arm: Vector3) -> Array[float]:
	var space := get_world_3d().direct_space_state
	var skip := exclude.duplicate()
	var soft := 1.0
	for i in 4:
		_query.exclude = skip
		_query.transform = Transform3D(Basis.IDENTITY, from)
		_query.motion = arm
		var free := space.cast_motion(_query)
		if free[0] >= 1.0:
			return [1.0, soft]
		_query.transform.origin = from + arm * minf(1.0, free[1] + 0.01)
		_query.motion = Vector3.ZERO
		var trunk := false
		var hits := space.intersect_shape(_query, 4)
		for h in hits:
			trunk = h["collider"] is Node and h["collider"].is_in_group("resource")
			if not trunk:
				break
		if not trunk:
			return [free[0], soft]
		soft = minf(soft, free[0])
		for h in hits:
			skip.append(h["rid"])
	return [soft, soft]

func _hide_body(on: bool) -> void:
	if on == _hidden or body_visual == null:
		return
	_hidden = on
	refresh_body()

## Call after the held item changes, its new meshes start on the normal layer.
func refresh_body() -> void:
	if body_visual:
		_set_layer(body_visual, HIDDEN_LAYER if _hidden else 1)

func _set_layer(n: Node, bits: int) -> void:
	if n is VisualInstance3D and not n is Light3D:
		n.layers = bits
	for c in n.get_children():
		_set_layer(c, bits)
