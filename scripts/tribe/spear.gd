extends Node3D
## A spear thrown by a tribesman. Its owner steps it, so it keeps up with accelerated time.
const Tool = preload("res://scripts/models/tool_model.gd")
const SPEED := 21.0

var landed := false
var _from := Vector3.ZERO
var _to := Vector3.ZERO
var _victim: Node3D
var _t := 0.0
var _lift := 0.5
var _flight := 0.5

func launch(from: Vector3, to: Vector3, victim: Node3D, lift := 0.5) -> void:
	add_child(Tool.build("ostep"))
	_from = from
	_to = to
	_victim = victim
	_lift = lift
	_flight = maxf(0.12, from.distance_to(to) / SPEED)
	_place(0.0)

## True in the single step in which it lands.
func step(dt: float) -> bool:
	if landed:
		return false
	_t = minf(_t + dt, _flight)
	if is_instance_valid(_victim):
		_to = _victim.global_position + Vector3.UP * _lift
	_place(_t / _flight)
	landed = _t >= _flight
	return landed

func _place(k: float) -> void:
	var arc := 0.12 * _from.distance_to(_to)
	var p := _from.lerp(_to, k) + Vector3.UP * arc * 4.0 * k * (1.0 - k)
	var dir := (_to - _from + Vector3.UP * arc * 4.0 * (1.0 - 2.0 * k)).normalized()
	global_position = p
	global_basis = Basis(Quaternion(Vector3.UP, dir))
