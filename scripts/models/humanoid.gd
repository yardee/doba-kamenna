extends Node3D
## Animated person. Feet follow the ground by IK, the rest is a channel pose blended with keyed actions.

signal action_hit
signal action_finished(action: String)
signal footstep

const Parts = preload("res://scripts/models/human_meshes.gd")
const Tool = preload("res://scripts/models/tool_model.gd")
const MB = preload("res://scripts/models/mesh_builder.gd")
const BODY_SHADER = preload("res://scripts/models/body.gdshader")

const WALK_SPEED := 1.6
const RUN_SPEED := 5.5

# Pose channels, degrees unless noted. R*/L* arms (X raise forward, Y inward, Z outward, E elbow), S* spine,
# H* head, DROP hips down m, BZ hips back m, TOOL absolute pitch of the held item (0 forward, 90 up),
# PX/ROLL whole body when lying, LAY 0..1 legs from IK to RT/RK/LT/LK, STANCE right foot back m.
enum {RX, RY, RZ, RE, LX, LY, LZ, LE, SX, SY, SZ, HX, HY, DROP, BZ, TOOL, PX, ROLL, LAY, LAY_Y, RT, RK, LT, LK, STANCE, COUNT}

## Lengths and hit moments in seconds; hold actions stay in their last key until stop_action().
const ACTIONS := {
	"attack": {"len": 0.62, "hit": 0.3, "rate": 34.0, "keys": {
		RX: [[0.0, 20], [0.17, 158], [0.31, 50], [0.42, 22], [0.62, 8]], RE: [[0.0, 40], [0.17, 80], [0.31, 12], [0.62, 30]],
		RZ: [[0.0, 8], [0.17, 24], [0.31, 0], [0.62, 7]], RY: [[0.0, 0], [0.17, -12], [0.31, 22], [0.44, 38], [0.62, 0]],
		LX: [[0.0, 5], [0.17, 52], [0.33, -18], [0.62, 3]], LE: [[0.0, 20], [0.17, 55], [0.33, 60], [0.62, 15]],
		SX: [[0.0, 0], [0.17, 9], [0.31, -24], [0.44, -20], [0.62, 0]], SY: [[0.0, 0], [0.17, -32], [0.31, 26], [0.44, 30], [0.62, 0]],
		HX: [[0.0, 0], [0.31, 12], [0.62, 0]], HY: [[0.0, 0], [0.17, 26], [0.31, -20], [0.62, 0]],
		TOOL: [[0.0, 50], [0.17, 165], [0.31, 5], [0.42, -38], [0.62, 20]], STANCE: [[0.0, 0.05], [0.17, 0.16], [0.31, 0.3], [0.62, 0.0]],
		BZ: [[0.0, 0], [0.17, 0.05], [0.31, -0.14], [0.62, 0]], DROP: [[0.0, 0], [0.17, 0.02], [0.31, 0.1], [0.62, 0]]}},
	"thrust": {"len": 0.62, "hit": 0.29, "rate": 34.0, "keys": {
		RX: [[0.0, 5], [0.16, -42], [0.3, 62], [0.4, 60], [0.62, 12]], RE: [[0.0, 70], [0.16, 108], [0.3, 12], [0.4, 18], [0.62, 70]],
		RY: [[0.0, 0], [0.3, 16], [0.62, 0]], RZ: [[0.0, 8], [0.16, 12], [0.3, 0], [0.62, 7]],
		LX: [[0.0, 20], [0.16, 52], [0.3, 42], [0.62, 3]], LE: [[0.0, 30], [0.16, 40], [0.3, 78], [0.62, 15]], LY: [[0.0, 0], [0.16, 34], [0.3, 24], [0.62, 0]],
		SX: [[0.0, 0], [0.16, -4], [0.3, -24], [0.62, 0]], SY: [[0.0, 0], [0.16, -38], [0.3, 28], [0.4, 26], [0.62, 0]],
		HX: [[0.0, 0], [0.3, 14], [0.62, 0]], HY: [[0.0, 0], [0.16, 34], [0.3, -24], [0.62, 0]],
		TOOL: [[0.0, 30], [0.12, 4], [0.4, -4], [0.62, 70]], STANCE: [[0.0, 0.1], [0.16, 0.22], [0.3, 0.42], [0.62, 0.0]],
		BZ: [[0.0, 0], [0.16, 0.08], [0.3, -0.2], [0.62, 0]], DROP: [[0.0, 0], [0.16, 0.05], [0.3, 0.15], [0.62, 0]]}},
	"throw": {"len": 0.75, "hit": 0.36, "rate": 34.0, "keys": {
		RX: [[0.0, 90], [0.2, 172], [0.36, 98], [0.48, 40], [0.75, 8]], RE: [[0.0, 80], [0.2, 84], [0.36, 10], [0.48, 15], [0.75, 30]],
		RZ: [[0.0, 10], [0.2, 20], [0.36, 4], [0.75, 7]], RY: [[0.0, 0], [0.36, 6], [0.5, 34], [0.75, 0]],
		LX: [[0.0, 40], [0.2, 88], [0.4, -22], [0.75, 3]], LE: [[0.0, 20], [0.2, 10], [0.4, 40], [0.75, 15]],
		SX: [[0.0, 0], [0.2, 14], [0.38, -28], [0.5, -26], [0.75, 0]], SY: [[0.0, -10], [0.2, -44], [0.38, 30], [0.75, 0]],
		HY: [[0.0, 10], [0.2, 40], [0.38, -24], [0.75, 0]], HX: [[0.2, 0], [0.4, 14], [0.75, 0]],
		TOOL: [[0.0, 30], [0.15, 6], [0.36, 0], [0.75, 20]], STANCE: [[0.0, 0.15], [0.2, 0.34], [0.4, 0.3], [0.75, 0.0]],
		BZ: [[0.0, 0], [0.2, 0.1], [0.38, -0.18], [0.75, 0]], DROP: [[0.0, 0], [0.2, 0.06], [0.38, 0.12], [0.75, 0]]}},
	"chop": {"len": 0.9, "hit": 0.5, "rate": 30.0, "keys": {
		RX: [[0.0, 40], [0.32, 150], [0.5, 60], [0.62, 58], [0.9, 40]], RE: [[0.0, 45], [0.32, 72], [0.5, 14], [0.9, 45]], RY: [[0.0, 14], [0.32, 4], [0.5, 24], [0.9, 14]],
		LX: [[0.0, 38], [0.32, 132], [0.5, 54], [0.62, 52], [0.9, 38]], LE: [[0.0, 60], [0.32, 78], [0.5, 34], [0.9, 60]], LY: [[0.0, 30], [0.32, 26], [0.5, 32], [0.9, 30]],
		SX: [[0.0, -6], [0.32, 10], [0.5, -32], [0.62, -28], [0.9, -6]], SY: [[0.0, 0], [0.32, -30], [0.5, 18], [0.9, 0]],
		HX: [[0.0, 0], [0.32, -4], [0.5, 16], [0.9, 0]], HY: [[0.0, 0], [0.32, 26], [0.5, -14], [0.9, 0]],
		TOOL: [[0.0, 60], [0.32, 165], [0.5, 8], [0.62, 10], [0.9, 60]], STANCE: [[0.0, 0.22], [0.9, 0.22]], DROP: [[0.0, 0.05], [0.32, 0.02], [0.5, 0.15], [0.9, 0.05]],
		BZ: [[0.0, 0.0], [0.32, 0.06], [0.5, -0.05], [0.9, 0.0]]}},
	"gather": {"len": 1.15, "hit": 0.6, "rate": 14.0, "keys": {
		DROP: [[0.0, 0], [0.4, 0.42], [0.75, 0.42], [1.15, 0]], BZ: [[0.0, 0], [0.4, 0.1], [0.75, 0.1], [1.15, 0]], STANCE: [[0.0, 0], [0.4, 0.3], [0.75, 0.3], [1.15, 0]],
		SX: [[0.0, 0], [0.45, -64], [0.7, -60], [1.15, 0]], HX: [[0.0, 0], [0.45, 20], [1.15, 0]], SY: [[0.0, 0], [0.45, 12], [0.7, 4], [1.15, 0]],
		RX: [[0.0, 5], [0.45, 66], [0.6, 74], [0.8, 58], [1.15, 5]], RE: [[0.0, 15], [0.45, 8], [0.6, 6], [0.8, 60], [1.15, 15]],
		LX: [[0.0, 5], [0.45, 72], [0.75, 72], [1.15, 5]], LE: [[0.0, 15], [0.45, 60], [0.75, 60], [1.15, 15]], TOOL: [[0.0, 10], [0.45, -20], [1.15, 20]]}},
	"eat": {"len": 1.7, "hit": 0.5, "rate": 14.0, "keys": {
		RX: [[0.0, 10], [0.4, 52], [0.65, 44], [0.9, 53], [1.1, 46], [1.3, 52], [1.7, 6]], RE: [[0.0, 20], [0.4, 128], [0.65, 118], [0.9, 129], [1.1, 119], [1.3, 128], [1.7, 15]], RY: [[0.0, 0], [0.4, 34], [1.3, 34], [1.7, 0]],
		LX: [[0.0, 5], [0.4, 28], [1.3, 28], [1.7, 3]], LE: [[0.0, 15], [0.4, 88], [1.3, 88], [1.7, 15]], LY: [[0.0, 0], [0.4, 26], [1.3, 26], [1.7, 0]],
		HX: [[0.0, 0], [0.4, -12], [0.65, -4], [0.9, -12], [1.1, -4], [1.3, -10], [1.7, 0]], SX: [[0.0, 0], [0.4, -5], [1.7, 0]], TOOL: [[0.0, 20], [0.4, 82], [1.3, 82], [1.7, 20]]}},
	"drink": {"len": 2.0, "hit": 1.0, "rate": 12.0, "keys": {
		DROP: [[0.0, 0], [0.45, 0.46], [1.5, 0.46], [2.0, 0]], BZ: [[0.0, 0], [0.45, 0.12], [1.5, 0.12], [2.0, 0]], STANCE: [[0.0, 0], [0.45, 0.3], [1.5, 0.3], [2.0, 0]],
		SX: [[0.0, 0], [0.5, -66], [0.7, -66], [1.05, -26], [1.4, -28], [2.0, 0]], HX: [[0.0, 0], [0.5, 10], [1.0, -4], [1.4, 12], [2.0, 0]],
		RX: [[0.0, 5], [0.5, 72], [0.7, 74], [1.05, 58], [1.4, 58], [2.0, 5]], RE: [[0.0, 15], [0.5, 8], [0.7, 14], [1.05, 126], [1.4, 126], [2.0, 15]], RY: [[0.0, 0], [0.5, 10], [1.05, 26], [1.4, 26], [2.0, 0]],
		LX: [[0.0, 5], [0.5, 72], [0.7, 74], [1.05, 58], [1.4, 58], [2.0, 5]], LE: [[0.0, 15], [0.5, 8], [0.7, 14], [1.05, 126], [1.4, 126], [2.0, 15]], LY: [[0.0, 0], [0.5, 10], [1.05, 26], [1.4, 26], [2.0, 0]]}},
	"hurt": {"len": 0.45, "hit": -1.0, "rate": 30.0, "keys": {
		SX: [[0.0, 0], [0.1, 15], [0.45, 0]], SY: [[0.0, 0], [0.1, 18], [0.45, 0]], HX: [[0.0, 0], [0.1, -18], [0.45, 0]], SZ: [[0.0, 0], [0.1, 9], [0.45, 0]],
		LX: [[0.0, 5], [0.12, 52], [0.45, 5]], LE: [[0.0, 15], [0.12, 92], [0.45, 15]], LY: [[0.0, 0], [0.12, 30], [0.45, 0]],
		DROP: [[0.0, 0], [0.1, 0.1], [0.45, 0]], BZ: [[0.0, 0], [0.1, 0.1], [0.45, 0]], STANCE: [[0.0, 0], [0.1, 0.18], [0.45, 0]]}},
	"warm": {"len": 0.8, "hit": -1.0, "rate": 7.0, "hold": true, "keys": {
		DROP: [[0.0, 0], [0.8, 0.53]], BZ: [[0.0, 0], [0.8, 0.17]], STANCE: [[0.0, 0], [0.8, 0.1]], SX: [[0.0, 0], [0.8, -27]], HX: [[0.0, 0], [0.8, 12]],
		RX: [[0.0, 0], [0.8, 74]], RE: [[0.0, 10], [0.8, 26]], RY: [[0.0, 0], [0.8, 10]], RZ: [[0.0, 7], [0.8, 4]],
		LX: [[0.0, 0], [0.8, 74]], LE: [[0.0, 10], [0.8, 26]], LY: [[0.0, 0], [0.8, 10]], LZ: [[0.0, 7], [0.8, 4]], TOOL: [[0.0, 40], [0.8, 40]]}},
	"sleep": {"len": 1.6, "hit": -1.0, "rate": 6.0, "hold": true, "keys": {
		DROP: [[0.0, 0], [0.7, 0.5]], SX: [[0.0, 0], [0.6, -25], [1.6, -22]], HX: [[0.0, 0], [1.6, -16]], PX: [[0.5, 0], [1.6, 88]], ROLL: [[0.6, 0], [1.6, 82]], LAY: [[0.4, 0], [1.3, 1]], LAY_Y: [[0.0, 0.5], [0.5, 0.42], [1.6, 0.215]],
		RT: [[0.0, 0], [1.4, 62]], RK: [[0.0, 0], [1.4, -88]], LT: [[0.0, 0], [1.4, 46]], LK: [[0.0, 0], [1.4, -70]],
		RX: [[0.0, 0], [1.4, 62]], RE: [[0.0, 0], [1.4, 82]], RY: [[0.0, 0], [1.4, 20]], LX: [[0.0, 0], [1.4, 84]], LE: [[0.0, 0], [1.4, 118]], LY: [[0.0, 0], [1.4, 4]], TOOL: [[0.0, 0], [1.6, 0]]}},
	"die": {"len": 1.5, "hit": -1.0, "rate": 16.0, "hold": true, "keys": {
		DROP: [[0.0, 0], [0.45, 0.38], [1.0, 0.5]], SX: [[0.0, 0], [0.12, 14], [0.45, -22], [1.0, 6]], HX: [[0.0, 0], [0.45, -20], [1.1, 14]], HY: [[0.5, 0], [1.2, 38]], SZ: [[0.0, 0], [1.1, 6]],
		PX: [[0.35, 0], [1.0, 86], [1.1, 82], [1.2, 87]], LAY: [[0.4, 0], [0.95, 1]], LAY_Y: [[0.0, 0.5], [0.45, 0.46], [1.0, 0.135]],
		RT: [[0.4, 40], [1.1, 24]], RK: [[0.4, -90], [1.1, -50]], LT: [[0.4, 40], [1.1, 4]], LK: [[0.4, -90], [1.1, -10]],
		RX: [[0.0, 5], [0.4, 40], [1.0, 4]], RZ: [[0.0, 7], [1.0, 58]], RE: [[0.0, 20], [0.4, 60], [1.0, 24]], LX: [[0.0, 5], [0.3, 70], [1.0, 6]], LZ: [[0.0, 7], [1.0, 42]], LE: [[0.0, 20], [0.3, 100], [1.0, 18]], TOOL: [[0.0, 20], [1.0, 20]]}},
	"aim": {"len": 0.25, "hit": -1.0, "rate": 16.0, "hold": true, "keys": {
		RX: [[0.25, 168]], RE: [[0.25, 86]], RZ: [[0.25, 20]], RY: [[0.25, 0]], LX: [[0.25, 84]], LE: [[0.25, 12]], LY: [[0.25, 6]], SX: [[0.25, 6]], SY: [[0.25, -38]], HY: [[0.25, 36]],
		TOOL: [[0.25, 5]], STANCE: [[0.25, 0.3]], DROP: [[0.25, 0.05]], BZ: [[0.25, 0.06]]}},
}

static var _lids: ArrayMesh

## Height of the water surface above the origin at which the swimming body is posed.
var water_line := 1.3
var action := ""
var held := ""
var _speed := 0.0
var _target_speed := 0.0
var _on_floor := true
var _air := 0.0
var _swimming := false
var _swim := 0.0
var _aiming := false
var _phase := 0.0
var _moving := 0.0
var _time := randf() * 60.0
var _act_t := 0.0
var _hit_done := true
var _act: Dictionary = {}
var _pose := PackedFloat32Array()
var _goal := PackedFloat32Array()
var _scale := 1.0
var _cloak_on := false
var _blink := 2.0

var _rig: Node3D
var _hips: Node3D
var _spine: Node3D
var _head: Node3D
var _cloak: Node3D
var _flap_f: Node3D
var _flap_b: Node3D
var _lid: Node3D
var _arm: Array[Node3D] = []
var _elbow: Array[Node3D] = []
var _hand: Array[Node3D] = []
var _thigh: Array[Node3D] = []
var _knee: Array[Node3D] = []
var _foot: Array[Node3D] = []
var _stance: Array[bool] = [true, true]
var _tool: Node3D
var _mat: ShaderMaterial

func _init() -> void:
	_pose.resize(COUNT)
	_goal.resize(COUNT)
	_pose[LAY_Y] = 0.5

func _ready() -> void:
	if _rig == null:
		setup({})

func setup(look: Dictionary) -> void:
	if _rig:
		remove_child(_rig)
		_rig.queue_free()
		for list: Array in [_arm, _elbow, _hand, _thigh, _knee, _foot]:
			list.clear()
		_tool = null
	var female: bool = look.get("female", false)
	var beard: bool = look.get("beard", not female) and not female
	var skin: Color = look.get("skin", Color("b98a66"))
	var hair: Color = look.get("hair", Color("3a281b"))
	var fur: Color = look.get("fur", Color("7d5a3a"))
	_mat = ShaderMaterial.new()
	_mat.shader = BODY_SHADER
	_mat.set_shader_parameter("skin_tint", skin)
	_mat.set_shader_parameter("hair_tint", hair)
	_mat.set_shader_parameter("fur_tint", fur)
	_mat.set_shader_parameter("detail", 42.0)
	_scale = float(look.get("height", 1.65 if female else 1.76)) / 1.75
	var d := Parts.get_parts(female, beard)
	_rig = Node3D.new()
	_rig.scale = Vector3.ONE * _scale
	add_child(_rig)
	var hip_c := Vector3(0, Parts.HIP.y, 0)
	_hips = _part(_rig, hip_c, d["pelvis"])
	_spine = _part(_hips, Parts.SPINE_P - hip_c, d["torso"])
	_head = _part(_spine, Parts.HEAD_P - Parts.SPINE_P, d["head"])
	_lid = _part(_head, Vector3.ZERO, _lid_mesh())
	_lid.visible = false
	_flap_f = _part(_hips, Vector3(0, 0.03, -0.128), d["flap"])
	_flap_b = _part(_hips, Vector3(0, 0.03, 0.142), d["flap"])
	for k in 2:
		var side := 1.0 if k == 0 else -1.0
		var sh := Parts.SHOULDER - Parts.SPINE_P
		sh.x *= side * (0.93 if female else 1.0)
		var arm := _part(_spine, sh, d["upper"])
		var elbow := _part(arm, Vector3(0, -Parts.UPPER_ARM, 0), d["fore"])
		_arm.append(arm)
		_elbow.append(elbow)
		_hand.append(_part(elbow, Vector3(0, -Parts.FOREARM, 0), d["hand_r"] if k == 0 else d["hand_l"]))
		var thigh := _part(_hips, Vector3(Parts.HIP.x * side, -0.005, 0), d["thigh"])
		var knee := _part(thigh, Vector3(0, -Parts.THIGH, 0), d["shin"])
		_thigh.append(thigh)
		_knee.append(knee)
		_foot.append(_part(knee, Vector3(0, -Parts.SHIN, 0), d["foot"]))
	_cloak = _part(_spine, Vector3(0, 1.42, 0.05) - Parts.SPINE_P, d["cloak"])
	_cloak.visible = _cloak_on
	var keep := held
	held = ""
	hold(keep)
	_animate(0.0)

func _part(parent: Node3D, at: Vector3, mesh: Mesh) -> Node3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat
	node.position = at
	parent.add_child(node)
	return node

static func _lid_mesh() -> ArrayMesh:
	if _lids == null:
		var b := MB.new(3, Parts.HEAD_P)
		for sx: float in [-1.0, 1.0]:
			b.ball(Vector3(sx * 0.0335, 1.6205, -0.0765), Vector3(0.0155, 0.013, 0.0152), MB.flat(Color(0.57, 0.55, 0.53)), MB.SKIN, 14, 10)
		_lids = b.build()
	return _lids

func set_motion(speed: float, on_floor: bool) -> void:
	_target_speed = maxf(speed, 0.0)
	_on_floor = on_floor

func set_swimming(on: bool) -> void:
	_swimming = on

func set_cloak(on: bool) -> void:
	_cloak_on = on
	if _cloak:
		_cloak.visible = on

## Holds the throwing arm cocked with the spear levelled until switched off or thrown.
func set_aiming(on: bool) -> void:
	_aiming = on

func play(new_action: String) -> void:
	if action == "die":
		return
	if action == new_action and _act.get("hold", false):
		return
	var id := new_action
	if id == "attack" and (held == "ostep" or held == "harpuna"):
		id = "thrust"
	if not ACTIONS.has(id):
		return
	action = new_action
	_act = ACTIONS[id]
	_act_t = 0.0
	_hit_done = float(_act["hit"]) < 0.0

func stop_action() -> void:
	action = ""
	_act = {}

func action_length(id: String) -> float:
	return ACTIONS[id]["len"] if ACTIONS.has(id) else 0.0

func hold(item_id: String) -> void:
	if item_id == held:
		return
	held = item_id
	if _tool:
		_tool.get_parent().remove_child(_tool)
		_tool.queue_free()
		_tool = null
	if item_id == "" or _hand.is_empty():
		return
	_tool = Tool.build(item_id)
	_tool.position = Vector3(-0.007, -0.089, 0)
	_tool.rotation.x = -PI * 0.5
	_hand[0].add_child(_tool)
	if item_id == "pochoden":
		_tool.add_child(Tool.make_flame())

## Shows or hides the flame of a held torch.
func set_torch_lit(on: bool) -> void:
	if held == "pochoden" and _tool:
		var flame := _tool.get_node_or_null("Flame")
		if flame:
			flame.visible = on

## World transform of the held item, for spawning a thrown spear exactly where the hand lets go.
func hand_transform() -> Transform3D:
	return _tool.global_transform if _tool else _hand[0].global_transform

func _process(delta: float) -> void:
	if _rig and is_visible_in_tree():
		_animate(minf(delta, 0.1))

func _key(t: float, keys: Array) -> float:
	var prev: Array = keys[0]
	for k: Array in keys:
		if t < k[0]:
			return lerpf(prev[1], k[1], smoothstep(prev[0], k[0], t))
		prev = k
	return prev[1]

func _base_pose(run: float) -> void:
	_goal.fill(0.0)
	_goal[LAY_Y] = 0.5
	var beat := _phase * TAU
	var breath := sin(_time * 1.7)
	var swing := cos(beat) * lerpf(24.0, 46.0, run) * _moving
	_goal[RX] = 2.0 - swing + breath * 0.8
	_goal[LX] = 2.0 + swing + breath * 0.8
	_goal[RZ] = 8.0 + breath * 0.6
	_goal[LZ] = 8.0 + breath * 0.6
	_goal[RE] = 14.0 + lerpf(6.0, 68.0, run) * _moving - minf(swing, 0.0) * 0.25
	_goal[LE] = 14.0 + lerpf(6.0, 68.0, run) * _moving + maxf(swing, 0.0) * 0.25
	_goal[SX] = -2.0 + breath * 0.7 - lerpf(2.0, 13.0, run) * _moving
	_goal[SY] = cos(beat) * lerpf(5.0, 11.0, run) * _moving
	_goal[HX] = 1.0 - breath * 0.4 + lerpf(1.0, 9.0, run) * _moving
	_goal[HY] = -_goal[SY] + sin(_time * 0.31) * sin(_time * 0.77 + 2.0) * 26.0 * (1.0 - _moving)
	_goal[SZ] = sin(_time * 0.6) * 1.2 * (1.0 - _moving)
	_goal[STANCE] = 0.05 * (1.0 - _moving)
	if _cloak_on:
		_goal[RZ] -= 5.0
		_goal[LZ] -= 5.0
	match held:
		"ostep", "harpuna":
			_goal[RX] = lerpf(16.0, -14.0 - swing * 0.3, _moving * run) - swing * 0.15
			_goal[RE] = lerpf(68.0, 40.0, _moving * run)
			_goal[RZ] = 12.0
			_goal[TOOL] = lerpf(86.0, 10.0, smoothstep(0.1, 0.7, _moving * run)) + swing * 0.08
		"pochoden":
			_goal[RX] = 44.0 - swing * 0.1
			_goal[RE] = 68.0
			_goal[RZ] = 16.0
			_goal[RY] = -6.0
			_goal[TOOL] = 80.0
		"":
			_goal[TOOL] = 0.0
		_:
			_goal[RX] = _goal[RX] * 0.6
			_goal[RE] = maxf(_goal[RE], 32.0)
			_goal[TOOL] = 32.0 + swing * 0.2

func _animate(delta: float) -> void:
	_time += delta
	_speed = lerpf(_speed, _target_speed, 1.0 - exp(-10.0 * delta))
	var lying: bool = action == "die" or action == "sleep"
	_moving = move_toward(_moving, 1.0 if _target_speed > 0.08 and not lying else 0.0, delta * 6.0)
	_air = move_toward(_air, 0.0 if _on_floor or _swimming or lying else 1.0, delta * 7.0)
	_swim = move_toward(_swim, 1.0 if _swimming and not lying else 0.0, delta * 3.0)
	var speed := _speed / _scale
	var run := smoothstep(WALK_SPEED * 1.15, RUN_SPEED * 0.85, speed)
	var duty := lerpf(0.62, 0.34, run)
	var sweep := lerpf(0.76 * clampf(speed / WALK_SPEED, 0.45, 1.0), 0.98, smoothstep(WALK_SPEED, RUN_SPEED, speed))
	_phase = fposmod(_phase + (speed * duty / sweep * (1.0 - _swim) + _swim * (0.35 + 0.35 * minf(speed, 1.5))) * delta, 1.0)
	_base_pose(run)
	var rate := 18.0
	if _aiming and action == "":
		_apply(ACTIONS["aim"], 1.0)
	if action != "":
		_act_t += delta
		rate = _act["rate"]
		_apply(_act, _act_t)
		if not _hit_done and _act_t >= float(_act["hit"]):
			_hit_done = true
			action_hit.emit()
		if action != "" and _act_t >= float(_act["len"]) and not _act.get("hold", false):
			var finished := action
			action = ""
			_act = {}
			action_finished.emit(finished)
	if action == "warm":
		var rub := sin(_time * 5.0) * smoothstep(0.3, 0.6, sin(_time * 0.5))
		_goal[RX] += sin(_time * 0.9) * 3.0 + rub * 5.0
		_goal[LX] += sin(_time * 0.9 + 0.6) * 3.0 - rub * 5.0
		_goal[RY] += 6.0 * absf(rub)
		_goal[LY] += 6.0 * absf(rub)
	elif action == "sleep":
		_goal[SX] += sin(_time * 1.1) * 1.8
	if _air > 0.0:
		_goal[RZ] += 26.0 * _air
		_goal[LZ] += 30.0 * _air
		_goal[RE] += 20.0 * _air
		_goal[LE] += 20.0 * _air
	var blend := 1.0 - exp(-rate * delta)
	for i in COUNT:
		_pose[i] = lerpf(_pose[i], _goal[i], blend)
	_blink -= delta
	if _blink < 0.0:
		_blink = randf_range(2.0, 5.5)
	_lid.visible = _blink < 0.11 or (lying and _act_t > 1.0)
	_place(run, duty, sweep, speed)

func _apply(act: Dictionary, t: float) -> void:
	var keys: Dictionary = act["keys"]
	for ch: int in keys:
		_goal[ch] = _key(t, keys[ch])

func _place(run: float, duty: float, sweep: float, speed: float) -> void:
	var beat := _phase * TAU
	var lay := maxf(_pose[LAY], _swim)
	var ground := 1.0 - lay
	var stride := _moving * ground * (1.0 - _air)
	var bob := lerpf(-0.014 * cos(beat * 2.0), 0.036 * cos(beat * 2.0 - 0.9) - 0.03, run) * stride
	var hip_y := Parts.HIP.y + 0.006 - lerpf(0.045, 0.075, run) * stride + bob - _pose[DROP]
	var level := minf(speed / 1.2, 1.0)
	var px := deg_to_rad(_pose[PX])
	var hip_pos := Vector3(sin(beat) * -0.014 * stride, lerpf(hip_y, _pose[LAY_Y], _pose[LAY]), _pose[BZ])
	if _swim > 0.0:
		px = lerpf(px, deg_to_rad(lerpf(-14.0, -80.0, level)), _swim)
		var float_y := water_line / _scale + lerpf(-0.6, -0.12, level) + sin(_time * 1.9) * 0.025
		hip_pos.y = lerpf(hip_pos.y, float_y, _swim)
	_hips.position = hip_pos
	_hips.basis = Basis(Vector3.RIGHT, px) * Basis(Vector3.UP, deg_to_rad(_pose[ROLL]) - deg_to_rad(_pose[SY]) * 0.35 * ground) * Basis(Vector3.BACK, sin(beat) * 0.035 * stride)
	var crawl := beat
	var rx := _pose[RX]
	var lx := _pose[LX]
	var re := _pose[RE]
	var le := _pose[LE]
	var rz := _pose[RZ]
	var lz := _pose[LZ]
	if _swim > 0.0:
		var sway := sin(_time * 2.6)
		rx = lerpf(rx, lerpf(52.0 + sway * 14.0, 180.0 - fposmod(rad_to_deg(crawl), 360.0), level), _swim)
		lx = lerpf(lx, lerpf(52.0 - sway * 14.0, 180.0 - fposmod(rad_to_deg(crawl) + 180.0, 360.0), level), _swim)
		re = lerpf(re, lerpf(28.0, 14.0 + 40.0 * maxf(0.0, -sin(crawl)), level), _swim)
		le = lerpf(le, lerpf(28.0, 14.0 + 40.0 * maxf(0.0, sin(crawl)), level), _swim)
		rz = lerpf(rz, lerpf(46.0 + sway * 16.0, 12.0, level), _swim)
		lz = lerpf(lz, lerpf(46.0 + sway * 16.0, 12.0, level), _swim)
	_spine.rotation = Vector3(deg_to_rad(_pose[SX]), deg_to_rad(_pose[SY]) + sin(crawl) * 0.3 * _swim * level, deg_to_rad(_pose[SZ]))
	_head.rotation = Vector3(deg_to_rad(_pose[HX] + 48.0 * _swim * level), deg_to_rad(_pose[HY]), 0)
	_arm[0].rotation = Vector3(deg_to_rad(rx), deg_to_rad(_pose[RY]), deg_to_rad(rz))
	_arm[1].rotation = Vector3(deg_to_rad(lx), -deg_to_rad(_pose[LY]), -deg_to_rad(lz))
	_elbow[0].rotation.x = deg_to_rad(re)
	_elbow[1].rotation.x = deg_to_rad(le)
	_hand[1].rotation.x = 0.1
	if held == "":
		_hand[0].rotation.x = 0.1
	else:
		var sum := _pose[SX] + rx + re
		_hand[0].rotation.x = wrapf(deg_to_rad(_pose[TOOL] - sum), -PI, PI) * (1.0 - maxf(_pose[LAY], _swim))

	var inv := _hips.transform.affine_inverse()
	var angles := [0.0, 0.0]
	for k in 2:
		angles[k] = _solve_leg(k, inv, run, duty, sweep, stride, lay, level)
	_flap_f.rotation.x = clampf(maxf(angles[0], angles[1]) * 0.8 + 0.06, 0.02, 1.7)
	_flap_b.rotation.x = clampf(minf(angles[0], angles[1]) * 0.75 - 0.05, -1.2, 0.25)
	if _cloak_on:
		var lean := deg_to_rad(_pose[SX])
		var flutter := sin(_time * 9.0) * 0.03 * run + sin(_time * 1.3) * 0.012
		_cloak.rotation.x = clampf(-lean * 0.55, -0.1, 0.35) - (0.06 * _moving + 0.34 * run) * (1.0 - lay) + flutter
		_cloak.rotation.z = sin(beat) * 0.03 * stride
		var squat := clampf(_pose[DROP] * 1.05, 0.0, 0.55) * ground
		_cloak.scale = Vector3(1.0 + squat * 0.25, 1.0 - squat * 0.9, 1.0 + squat * 0.3)

func _solve_leg(k: int, inv: Transform3D, run: float, duty: float, sweep: float, stride: float, lay: float, level: float) -> float:
	var side := 1.0 if k == 0 else -1.0
	var p := fposmod(_phase + 0.5 * k, 1.0)
	var z := 0.0
	var y := 0.0
	var pitch := 0.0
	var planted := p < duty
	if planted:
		var t := p / duty
		z = lerpf(-0.5, 0.5, t) * sweep
		pitch = 0.3 * (1.0 - run) * smoothstep(0.22, 0.0, t) - lerpf(0.72, 0.95, run) * smoothstep(0.5, 1.0, t)
	else:
		var s := (p - duty) / (1.0 - duty)
		z = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s)) * sweep
		y = sin(PI * pow(s, lerpf(0.85, 0.7, run))) * lerpf(0.075, 0.3, run)
		pitch = lerpf(-lerpf(0.72, 0.95, run), 0.3 * (1.0 - run), smoothstep(0.1, 0.85, s)) - sin(PI * s) * 0.5 * run
	if planted and not _stance[k] and stride > 0.5:
		footstep.emit()
	_stance[k] = planted
	z = z * stride + (0.5 * _pose[STANCE] * side + 0.03 * (1.0 - stride)) * (1.0 - stride)
	y = y * stride + 0.13 * _air * (1.0 if k == 0 else 1.7)
	z += 0.1 * _air * side
	pitch = pitch * stride - 0.5 * _air
	var width := lerpf(1.12, 0.75, stride)
	if pitch < 0.0:
		# Heel lifts around the ball of the foot, 11 cm ahead of the ankle.
		y += sin(-pitch) * 0.11
		z -= sin(-pitch) * 0.05
	else:
		y += sin(pitch) * 0.03
	var foot := Vector3(Parts.HIP.x * side * width, Parts.ANKLE_H + y, z)
	if _pose[DROP] > 0.3 and lay < 0.5:
		var heel := smoothstep(0.3, 0.5, _pose[DROP]) * (1.0 if k == 0 else 0.35) * (1.0 - stride)
		foot.y += 0.075 * heel
		pitch -= 0.75 * heel
	var local: Vector3 = inv * foot - _thigh[k].position
	var dist := clampf(Vector2(local.y, local.z).length(), 0.2, (Parts.THIGH + Parts.SHIN) * 0.9985)
	var a := Parts.THIGH
	var b := Parts.SHIN
	var th := atan2(-local.z, -local.y) + acos(clampf((a * a + dist * dist - b * b) / (2.0 * a * dist), -1.0, 1.0))
	var kn := -(PI - acos(clampf((a * a + b * b - dist * dist) / (2.0 * a * b), -1.0, 1.0)))
	var splay := atan2(local.x, maxf(-local.y, 0.3)) if lay < 0.5 else 0.0
	splay = clampf(splay, -0.2, 0.2) + side * 0.16 * smoothstep(0.25, 0.5, _pose[DROP]) * (1.0 - lay)
	var ft := wrapf(pitch - th - kn - _hips.rotation.x, -PI, PI)
	if lay > 0.0:
		var fk_t := deg_to_rad(_pose[RT] if k == 0 else _pose[LT])
		var fk_k := deg_to_rad(_pose[RK] if k == 0 else _pose[LK])
		if _swim > 0.0:
			var kick := sin(_time * lerpf(4.0, 9.0, level) + PI * k)
			fk_t = lerpf(0.55 + kick * 0.35, 0.05 + kick * 0.3, level)
			fk_k = lerpf(-0.8 + kick * 0.35, -0.25 + kick * 0.22, level)
		th = lerpf(th, fk_t, lay)
		kn = lerpf(kn, fk_k, lay)
		ft = lerpf(ft, -0.65, lay)
		splay = lerpf(splay, side * 0.07, lay)
	_thigh[k].rotation = Vector3(th, 0, splay)
	_knee[k].rotation.x = kn
	_foot[k].rotation = Vector3(ft, -side * 0.12 * (1.0 - run), -splay)
	return th
