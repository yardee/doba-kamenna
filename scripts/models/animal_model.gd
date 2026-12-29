extends Node3D
## Animated animal. Legs are solved with IK against the ground, so planted feet do not slide at any speed.

signal action_hit
signal action_finished(action: String)
signal footstep

const Meshes = preload("res://scripts/models/animal_meshes.gd")
const BODY_SHADER = preload("res://scripts/models/body.gdshader")
const DURATION := {"hurt": 0.4, "die": 1.3, "eat": 3.2, "alert": 1.8}
const DETAIL := {"zajic": 60.0, "jelen": 26.0, "divocak": 34.0, "medved": 20.0, "lev": 30.0, "mamut": 9.0, "vlk": 32.0}

static var _materials := {}
static var _glow_frame := -100

var species := ""
var action := ""
var _s := {}
var _speed := 0.0
var _target_speed := 0.0
var _phase := 0.0
var _moving := 0.0
var _time := 0.0
var _act_t := 0.0
var _act_len := 0.0
var _hit_done := true
var _dead := false
var _skip := 0
var _pending_delta := 0.0
var _swipe := 1.0

var _body: Node3D
var _neck: Node3D
var _head: Node3D
var _jaw: Node3D
var _tail: Node3D
var _trunk: Array[Node3D] = []
var _legs: Array[Dictionary] = []
var _mat: ShaderMaterial

# Smoothed pose offsets: neck pitch, neck yaw, head pitch, jaw, body pitch, body y, body z, body roll, paws, limp, trunk, swing
const NP := 0
const NY := 1
const HP := 2
const JAW := 3
const BP := 4
const BY := 5
const BZ := 6
const ROLL := 7
const PAWS := 8
const LIMP := 9
const TRUNK := 10
const SWING := 11
var _pose := PackedFloat32Array()
var _goal := PackedFloat32Array()

## Builds and caches the geometry of all species, to avoid a hitch at the first spawn.
static func preload_all() -> void:
	for id: String in ["zajic", "jelen", "divocak", "vlk", "medved", "lev", "mamut"]:
		Meshes.get_spec(id)

func setup(new_species: String) -> void:
	species = new_species
	_s = Meshes.get_spec(species)
	if _body:
		remove_child(_body)
		_body.queue_free()
	_legs.clear()
	_trunk.clear()
	_pose.resize(12)
	_goal.resize(12)
	_pose.fill(0.0)
	_time = randf() * 40.0
	_phase = randf()
	_dead = false
	action = ""
	if not _materials.has(species):
		var m := ShaderMaterial.new()
		m.shader = BODY_SHADER
		m.set_shader_parameter("detail", DETAIL.get(species, 26.0))
		_materials[species] = m
	_mat = _materials[species]
	var pivot: Vector3 = _s["pivot"]
	_body = _joint(self, pivot, Vector3.ZERO, _s["torso"])
	_neck = _joint(_body, _s["neck_p"], pivot, _s["neck"])
	_head = _joint(_neck, _s["head_p"], _s["neck_p"], _s["head"])
	_jaw = _joint(_head, _s["jaw_p"], _s["head_p"], _s["jaw"])
	_tail = _joint(_body, _s["tail_p"], pivot, _s["tail"])
	if _s.has("trunk"):
		var parent := _head
		var from: Vector3 = _s["head_p"]
		for k in 4:
			var node := _joint(parent, _s["trunk_p"][k], from, _s["trunk"][k])
			from = _s["trunk_p"][k]
			parent = node
			_trunk.append(node)
	for k in 4:
		var hind := k < 2
		var side := -1.0 if k % 2 == 0 else 1.0
		var hip: Vector3 = _s["hip"] if hind else _s["sho"]
		hip.x *= side
		var lens: Array = _s["hl"] if hind else _s["fl"]
		var set_: Array = _s["hind"] if hind else _s["fore"]
		var up := _joint(_body, hip, pivot, set_[0])
		var low := _joint(up, Vector3(0, -lens[0], 0), Vector3.ZERO, set_[1])
		var meta := _joint(low, Vector3(0, -lens[1], 0), Vector3.ZERO, set_[2])
		var toe := _joint(meta, Vector3(0, -lens[2], 0), Vector3.ZERO, set_[3])
		_legs.append({"up": up, "low": low, "meta": meta, "toe": toe, "hind": hind, "side": side, "hip": hip - pivot,
			"l1": float(lens[0]), "l2": float(lens[1]), "l3": float(lens[2]), "toe_h": float(lens[3]),
			"alpha": float(_s["ha"] if hind else _s["fa"]), "z": float(_s["hz"] if hind else _s["fz"]), "stance": true})
	_animate(0.0)

func _joint(parent: Node3D, at: Vector3, parent_at: Vector3, mesh: Mesh) -> Node3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = _mat
	node.position = at - parent_at
	parent.add_child(node)
	return node

func set_motion(speed: float) -> void:
	_target_speed = maxf(speed, 0.0)

## Playing "eat" again while eating prolongs it without a visible restart.
func play(new_action: String) -> void:
	if _dead:
		return
	if new_action == "eat" and action == "eat":
		_act_len = _act_t + float(DURATION["eat"])
		return
	action = new_action
	_act_t = 0.0
	_hit_done = new_action != "attack"
	_act_len = _s["attack_time"] if new_action == "attack" else float(DURATION.get(new_action, 0.5))
	_swipe = -_swipe
	if new_action == "die":
		_dead = true
		_target_speed = 0.0

func stop_action() -> void:
	if not _dead:
		action = ""

## Puts a freshly created model straight into the carcass pose, for loaded games.
func set_dead_pose() -> void:
	play("die")
	_act_t = _act_len
	_goals()
	for i in _goal.size():
		_pose[i] = _goal[i]
	_moving = 0.0
	_animate(0.0)

func body_height() -> float:
	return _s["size"]

func _process(delta: float) -> void:
	if _s.is_empty():
		return
	_pending_delta += delta
	_skip -= 1
	if _skip > 0:
		return
	_skip = 1
	var cam := get_viewport().get_camera_3d()
	if cam:
		var d := cam.global_position.distance_to(global_position)
		_skip = 1 if d < 45.0 else (2 if d < 90.0 else 4)
		if d > 15.0 and cam.is_position_behind(global_position):
			_skip = 6
	if _s["eyes"] and Engine.get_process_frames() - _glow_frame > 30:
		_glow_frame = Engine.get_process_frames()
		_update_eye_glow()
	_animate(minf(_pending_delta, 0.2))
	_pending_delta = 0.0

## Predators' eyes shine in the dark.
func _update_eye_glow() -> void:
	var game := get_node_or_null("/root/Game")
	var dark: float = 1.0 - float(game.call("daylight")) if game else 0.0
	for id: String in _materials:
		if id == "vlk" or id == "lev" or id == "medved":
			(_materials[id] as ShaderMaterial).set_shader_parameter("eye_glow", dark * 1.6)

func _key(t: float, keys: Array) -> float:
	var prev: Array = keys[0]
	for k: Array in keys:
		if t < k[0]:
			return lerpf(prev[1], k[1], smoothstep(prev[0], k[0], t))
		prev = k
	return prev[1]

func _goals() -> void:
	_goal.fill(0.0)
	var run := smoothstep(float(_s["walk"]), float(_s["run"]), _speed)
	_goal[NY] = sin(_time * 0.37) * sin(_time * 0.83 + 1.0) * 0.45 * (1.0 - _moving * 0.8)
	_goal[NP] = sin(_time * 0.9) * 0.025 - run * 0.22
	_goal[HP] = run * 0.16
	if action == "":
		return
	var t := _act_t / maxf(_act_len, 0.01)
	var size: float = _s["size"]
	match action:
		"attack": _attack_goals(t, size)
		"hurt":
			var k := sin(minf(t, 1.0) * PI)
			_goal[BY] = -0.08 * size * k
			_goal[NP] = 0.3 * k
			_goal[NY] = 0.5 * _swipe * k
			_goal[JAW] = 0.35 * k
			_goal[ROLL] = 0.12 * _swipe * k
		"alert":
			_goal[NP] = _key(t, [[0.0, 0.0], [0.2, 0.28], [0.85, 0.28], [1.0, 0.0]])
			_goal[NY] = 0.0
			if _s["eyes"]:
				_goal[NP] = _key(t, [[0.0, 0.0], [0.25, -0.22], [0.85, -0.22], [1.0, 0.0]])
				_goal[HP] = -_goal[NP] * 0.8
				_goal[JAW] = _key(t, [[0.15, 0.0], [0.35, 0.5], [0.8, 0.42], [1.0, 0.0]])
				_goal[BY] = -0.05 * size
			_goal[TRUNK] = _key(t, [[0.0, 0.0], [0.3, 1.0], [0.85, 1.0], [1.0, 0.0]])
		"eat":
			var k := smoothstep(0.0, 0.5, _act_t) * smoothstep(0.0, 0.45, _act_len - _act_t)
			var chew := sin(_time * 7.0)
			var graze: float = _s["graze"]
			_goal[NP] = graze * k + chew * 0.03 * k
			_goal[NY] = sin(_time * 1.1) * 0.12 * k
			_goal[HP] = -graze * (0.1 if species == "jelen" else 0.3) * k
			_goal[JAW] = maxf(0.0, chew) * 0.16 * k
			_goal[BP] = (0.0 if size > 3.0 else (-0.17 if species == "jelen" else -0.1)) * k
			_goal[TRUNK] = -k * (0.55 + 0.45 * sin(_time * 1.6))
		"die":
			_goal[ROLL] = PI * 0.5 * _swipe * _key(t, [[0.0, 0.0], [0.25, 0.08], [0.85, 1.0]])
			var pv: Vector3 = _s["pivot"]
			_goal[BY] = (float(_s["lie"]) - pv.y) * _key(t, [[0.0, 0.0], [0.3, 0.25], [0.85, 1.0]])
			_goal[LIMP] = _key(t, [[0.1, 0.0], [0.8, 1.0]])
			_goal[NP] = -0.35 * smoothstep(0.2, 0.9, t)
			_goal[NY] = 0.0
			_goal[HP] = 0.0
			_goal[JAW] = 0.22 * smoothstep(0.4, 1.0, t)

func _attack_goals(t: float, size: float) -> void:
	_goal[NY] = 0.0
	match _s["attack"]:
		"bite":
			_goal[NP] = _key(t, [[0.0, 0.0], [0.25, 0.3], [0.45, -0.3], [0.65, -0.1], [1.0, 0.0]])
			_goal[HP] = _key(t, [[0.0, 0.0], [0.25, -0.1], [0.45, 0.3], [1.0, 0.0]])
			_goal[JAW] = _key(t, [[0.0, 0.0], [0.3, 0.75], [0.42, 0.7], [0.5, 0.05], [1.0, 0.0]])
			_goal[BZ] = -size * _key(t, [[0.0, 0.0], [0.22, -0.12], [0.45, 0.42], [1.0, 0.0]])
			_goal[BP] = _key(t, [[0.0, 0.0], [0.22, -0.08], [0.45, 0.14], [1.0, 0.0]])
			_goal[NY] = _key(t, [[0.45, 0.0], [0.6, 0.3 * _swipe], [0.75, -0.25 * _swipe], [1.0, 0.0]])
		"pounce":
			_goal[BP] = _key(t, [[0.0, 0.0], [0.2, -0.12], [0.42, 0.5], [0.6, 0.05], [1.0, 0.0]])
			_goal[BY] = -size * _key(t, [[0.0, 0.0], [0.2, 0.16], [0.4, 0.0], [0.6, 0.08], [1.0, 0.0]])
			_goal[BZ] = -size * _key(t, [[0.0, 0.0], [0.2, -0.1], [0.5, 0.5], [1.0, 0.0]])
			_goal[PAWS] = _key(t, [[0.15, 0.0], [0.38, 1.0], [0.55, 0.8], [0.72, 0.0]])
			_goal[SWING] = _key(t, [[0.3, -0.6], [0.5, 1.0], [0.7, 0.2]])
			_goal[JAW] = _key(t, [[0.0, 0.0], [0.3, 0.8], [0.6, 0.7], [0.75, 0.0]])
			_goal[NP] = _key(t, [[0.2, 0.0], [0.45, -0.25], [1.0, 0.0]])
		"rear":
			_goal[BP] = _key(t, [[0.0, 0.0], [0.35, 0.85], [0.52, 0.8], [0.75, 0.1], [1.0, 0.0]])
			_goal[BY] = -size * _key(t, [[0.0, 0.0], [0.3, 0.12], [0.75, 0.05], [1.0, 0.0]])
			_goal[BZ] = -size * _key(t, [[0.0, 0.0], [0.35, 0.0], [0.58, 0.35], [1.0, 0.0]])
			_goal[PAWS] = _key(t, [[0.05, 0.0], [0.3, 1.0], [0.6, 1.0], [0.78, 0.0]])
			_goal[SWING] = _key(t, [[0.25, -1.0], [0.42, -1.0], [0.56, 1.2], [0.75, 0.3]])
			_goal[JAW] = _key(t, [[0.05, 0.0], [0.25, 0.7], [0.65, 0.6], [0.85, 0.0]])
			_goal[NP] = _key(t, [[0.0, 0.0], [0.35, -0.45], [0.7, -0.3], [1.0, 0.0]])
			_goal[HP] = _key(t, [[0.0, 0.0], [0.35, -0.2], [1.0, 0.0]])
		"toss":
			var low := -1.0 if species == "jelen" else -0.38
			_goal[NP] = _key(t, [[0.0, 0.0], [0.3, low], [0.42, low * 0.8], [0.58, 0.45], [1.0, 0.0]])
			_goal[HP] = _key(t, [[0.0, 0.0], [0.3, -0.35], [0.55, 0.3], [1.0, 0.0]])
			_goal[BZ] = -size * _key(t, [[0.0, 0.0], [0.2, -0.1], [0.48, 0.45], [1.0, 0.0]])
			_goal[BP] = _key(t, [[0.0, 0.0], [0.3, -0.12], [0.55, 0.12], [1.0, 0.0]])
			_goal[NY] = _key(t, [[0.35, 0.0], [0.6, 0.35 * _swipe], [1.0, 0.0]])
			_goal[JAW] = _key(t, [[0.1, 0.0], [0.4, 0.3], [0.8, 0.0]])
		"tusks":
			_goal[NP] = _key(t, [[0.0, 0.0], [0.28, -0.3], [0.52, 0.32], [0.75, 0.05], [1.0, 0.0]])
			_goal[NY] = _swipe * _key(t, [[0.0, 0.0], [0.3, 0.45], [0.55, -0.45], [1.0, 0.0]])
			_goal[BZ] = -size * _key(t, [[0.0, 0.0], [0.25, -0.05], [0.52, 0.28], [1.0, 0.0]])
			_goal[BP] = _key(t, [[0.0, 0.0], [0.3, -0.05], [0.52, 0.07], [1.0, 0.0]])
			_goal[TRUNK] = _key(t, [[0.0, 0.0], [0.3, 0.9], [0.7, 0.9], [1.0, 0.0]])

func _animate(delta: float) -> void:
	_time += delta
	_speed = lerpf(_speed, _target_speed, 1.0 - exp(-8.0 * delta))
	_moving = move_toward(_moving, 1.0 if _target_speed > 0.05 and not _dead else 0.0, delta * 5.0)
	if action != "":
		_act_t += delta
		if not _hit_done and _act_t >= _act_len * float(_s["hit"]):
			_hit_done = true
			action_hit.emit()
		if _act_t >= _act_len and not _dead:
			var finished := action
			action = ""
			action_finished.emit(finished)
	_goals()
	var rate := 26.0 if action == "attack" or action == "hurt" or _dead else 6.0
	var blend := 1.0 - exp(-rate * delta)
	for i in _pose.size():
		_pose[i] = lerpf(_pose[i], _goal[i], blend)

	var walk: float = _s["walk"]
	var trot: float = _s["trot"]
	var run: float = _s["run"]
	var hop := species == "zajic"
	var heavy := species == "mamut"
	var to_trot := smoothstep(walk * 1.1, trot, _speed)
	var gallop := 0.0 if heavy else smoothstep(trot * 1.05, lerpf(trot, run, 0.55), _speed)
	var duty := lerpf(lerpf(0.66, 0.5, to_trot), 0.27, gallop)
	if hop:
		duty = lerpf(0.5, 0.27, gallop)
	var sweep: float = float(_s["sweep"]) * clampf(_speed / walk, 0.45, 1.0)
	sweep = lerpf(sweep, _s["sweep_run"], smoothstep(walk, run, _speed))
	_phase = fposmod(_phase + _speed * duty / maxf(sweep, 0.01) * delta, 1.0)
	var lift: float = float(_s["lift"]) * (0.75 + 0.8 * gallop) * clampf(_speed / walk, 0.5, 1.0)

	var limp := _pose[LIMP]
	var pivot: Vector3 = _s["pivot"]
	var hip: Vector3 = _s["hip"]
	var size: float = _s["size"]
	var reach: float = float(_s["hl"][0]) + float(_s["hl"][1]) + float(_s["hl"][2]) * 0.9
	var drop := maxf(0.0, hip.y - sqrt(maxf(0.01, reach * reach - sweep * sweep * 0.25))) * _moving * 0.8
	var beat := _phase * TAU
	var bob := cos(beat * 2.0) * 0.012 * size * (1.0 - gallop)
	bob += sin(beat + 2.4) * (0.11 if hop else 0.045) * size * (gallop if not hop else maxf(gallop, 0.35))
	var pitch := _pose[BP] + sin(beat + 0.6) * (0.2 if hop else 0.085) * (maxf(gallop, 0.3) if hop else gallop) * _moving
	var breath := sin(_time * (3.4 if size < 0.5 else 1.7)) * (0.0 if _dead else 1.0)
	var roll := _pose[ROLL] + sin(beat) * 0.022 * _moving * (1.0 - gallop) * (1.0 if not heavy else 1.6)
	var rot := Basis(Vector3.BACK, roll) * Basis(Vector3.RIGHT, pitch)
	var hip_rel := Vector3(0, hip.y - pivot.y, hip.z)
	_body.basis = rot
	_body.position = Vector3(0, pivot.y + bob * _moving - drop + _pose[BY] + breath * 0.003 * size, _pose[BZ])
	_body.position += (hip_rel - Basis(Vector3.RIGHT, pitch) * hip_rel) * (1.0 - limp)
	_neck.rotation = Vector3(_pose[NP] - pitch * 0.5 + sin(beat * 2.0 + 0.8) * 0.035 * _moving, _pose[NY] * 0.65, 0)
	_head.rotation = Vector3(_pose[HP] - pitch * 0.35 * (1.0 - limp), _pose[NY] * 0.35, _pose[NY] * 0.12)
	_jaw.rotation.x = -_pose[JAW]
	_tail.rotation = Vector3(0.12 * sin(_time * 1.3) - 0.55 * smoothstep(walk, run, _speed) * (1.0 - limp), sin(_time * 1.9) * 0.22 * (1.0 - limp), 0)
	for k in _trunk.size():
		var idle := sin(_time * 0.9 - k * 0.7) * 0.07
		var tr := _pose[TRUNK]
		var up_curl: float = [0.75, 0.6, 0.45, 0.3][k]
		var down_curl: float = [0.05, -0.1, -0.35, -0.7][k]
		_trunk[k].rotation = Vector3(idle + (up_curl * tr if tr > 0.0 else down_curl * -tr) * (1.0 - limp), 0, sin(_time * 0.63 - k * 0.5) * 0.05)

	var inv := _body.transform.affine_inverse()
	for k in 4:
		_solve_leg(_legs[k], k, inv, pitch, duty, sweep, lift, gallop, to_trot, hop, limp)

func _solve_leg(leg: Dictionary, k: int, inv: Transform3D, pitch: float, duty: float, sweep: float, lift: float, gallop: float, to_trot: float, hop: bool, limp: float) -> void:
	var off: float
	match k:
		0: off = 0.0
		1: off = 0.06 if hop else lerpf(0.5, 0.12, gallop)
		2: off = 0.46 if hop else lerpf(lerpf(0.25, 0.5, to_trot if species != "mamut" else 0.0), 0.5, gallop)
		_: off = 0.56 if hop else lerpf(lerpf(0.75, 1.0, to_trot if species != "mamut" else 0.0), 0.62, gallop)
	var p := fposmod(_phase + off, 1.0)
	var hind: bool = leg["hind"]
	var hip: Vector3 = leg["hip"]
	var l1: float = leg["l1"]
	var l2: float = leg["l2"]
	var l3: float = leg["l3"]
	var alpha: float = leg["alpha"]
	var rest_z: float = leg["z"]
	var hip_z: float = hip.z
	var z := 0.0
	var y := 0.0
	var fold := 0.0
	var stance := p < duty
	if stance:
		z = lerpf(-0.5, 0.5, p / duty) * sweep
	else:
		var s := (p - duty) / (1.0 - duty)
		z = lerpf(0.5, -0.5, smoothstep(0.0, 1.0, s)) * sweep
		y = sin(PI * pow(s, 0.85)) * lift
		fold = sin(PI * pow(s, 0.7))
	if stance and not leg["stance"] and _moving > 0.5:
		footstep.emit()
	leg["stance"] = stance
	fold *= _moving
	var center := lerpf(rest_z, lerpf(rest_z, hip_z, 0.6), _moving)
	if hop:
		center = lerpf(rest_z, hip_z, _moving * 0.8)
		if hind:
			alpha = lerpf(alpha, 0.75, _moving)
	var foot := Vector3(hip.x, float(leg["toe_h"]) + y * _moving, center + z * _moving)
	var a := alpha - fold * (0.55 if hind else 0.95) * (1.0 + 0.3 * gallop) + (0.35 * _moving * smoothstep(0.55, 1.0, p / duty) if stance else 0.0) * -1.0
	var ankle: Vector3 = inv * (foot + Vector3(0, cos(a), sin(a)) * l3)
	a -= pitch * (1.0 - limp)
	var paws := 0.0 if hind else _pose[PAWS]
	if paws > 0.001:
		var lead := _pose[SWING] if float(leg["side"]) == _swipe else _pose[SWING] * 0.45 - 0.3
		var held := hip + Vector3(0, (0.12 * lead - 0.32) * (l1 + l2), -(0.62 + 0.3 * lead) * (l1 + l2))
		ankle = ankle.lerp(held, paws)
		a = lerpf(a, 0.9 + 0.5 * lead, paws)
	if limp > 0.001:
		var relaxed := hip + Vector3(0, -0.8 * (l1 + l2), (0.3 if hind else -0.35) * (l1 + l2) * (1.0 if k % 2 == 0 else 0.6))
		ankle = ankle.lerp(relaxed, limp)
		a = lerpf(a, alpha + (0.1 if hind else -0.5), limp)
	var dy := ankle.y - hip.y
	var dz := ankle.z - hip.z
	var d := clampf(sqrt(dy * dy + dz * dz), absf(l1 - l2) + 0.01, (l1 + l2) * 0.998)
	var dir := atan2(-dz, -dy)
	var bend := 1.0 if hind else -1.0
	var th := dir + bend * acos(clampf((l1 * l1 + d * d - l2 * l2) / (2.0 * l1 * d), -1.0, 1.0))
	var kn := -bend * (PI - acos(clampf((l1 * l1 + l2 * l2 - d * d) / (2.0 * l1 * l2), -1.0, 1.0)))
	var up: Node3D = leg["up"]
	var droop := 0.0
	if limp > 0.0 and signf(hip.x) == _swipe:
		droop = -0.28 * _swipe * limp
	up.rotation = Vector3(th, 0, droop)
	(leg["low"] as Node3D).rotation.x = kn
	(leg["meta"] as Node3D).rotation.x = wrapf(a - th - kn, -PI, PI)
	(leg["toe"] as Node3D).rotation.x = -(a + pitch * (1.0 - limp)) * (1.0 - 0.6 * fold) * (1.0 - limp * 0.5) * (1.0 - paws * 0.7)
