extends CharacterBody3D
## Body of a land animal: movement over the walkable grid, attacks, wounds and the carcass. brain.gd decides what it does.
## Movement is kinematic (grid + ground height), so an animal can neither fall through the terrain nor wedge into it.

const Species = preload("res://scripts/animals/species.gd")
const Items = preload("res://scripts/core/items.gd")
const Model = preload("res://scripts/models/animal_model.gd")
const Meshes = preload("res://scripts/models/animal_meshes.gd")
const Brain = preload("res://scripts/animals/brain.gd")

signal died(animal: Node3D)

const FIRE_RING := 12.0
const SPOIL_DAYS := 1.0
const VANISH_DAYS := 1.7
## Seconds of the victim's movement a lunge anticipates: circling at one pace gets you bitten, a change of direction saves you.
const AIM_LEAD := 0.22
## Tribe members cannot dodge the way a player can, so predators hurt them less.
const TRIBE_MERCY := 0.6
const GRAVITY_SNAP := 14.0
## How long a beast that survived the stakes needs to dig its way out of a pit.
const PIT_SECONDS := 120.0
const PIT_WARNING := 25.0
const SCRAMBLE_SECONDS := 1.8
const SCRAMBLE_REACH := 5.0

var species := ""
var data := {}
var hp := 1.0
var max_hp := 1.0
## calm, graze, alert, flee, stalk, circle, warn, charge, windup, attack, recover, feed, trapped, dead
var state := "calm"
var state_time := 0.0
var target: Node3D
var group: Dictionary = {}
var home := Vector3.ZERO
var hunger := 0.5
var yaw := 0.0
var brain: Brain
var model: Model
var manager: Node3D
## Set by the manager from the distance to the player: 0 every frame, 1 every 3rd, 2 every 10th.
var lod := 0
var lod_debt := 0.0
var think_in := 0.0
var size_scale := 1.0

var loot := {}
var skinned := false
var died_at := 0.0
var spoiled := false
var killed_by_player := false

var speed := 0.0
var goal := Vector3.ZERO
var moving := false
var want_speed := 0.0
## Facing used while standing still or strafing; ZERO means along the movement.
var face_dir := Vector3.ZERO
var may_enter_cave := false
var cornered := 0.0
## The pit this animal lies in, null elsewhere.
var pit: Node3D
var pit_left := 0.0

var _path := PackedVector3Array()
var _path_i := 0
var _path_goal := Vector3.INF
var _path_age := 100.0
var _heading := Vector3.ZERO
var _blocked := 0.0
var _turn_error := 0.0
var _hit_at := 0.0
var _attack_len := 0.0
var _hit_done := true
var _lunge_dir := Vector3.ZERO
var _shape: CollisionShape3D
var _tilt := Vector2.ZERO
var _last_player_hit := -100.0
var _bleed := 0.0
var _bleed_drop := 0.0
var _was_wet := false
var _clock := 0.0
var _sinking := false
var _fall_speed := 0.0
var _landed := false
var _lash_in := 0.0

func setup(new_species: String, at: Vector3, new_manager: Node3D) -> void:
	species = new_species
	manager = new_manager
	data = Species.DATA[species]
	max_hp = data["hp"]
	hp = max_hp
	home = at
	yaw = randf() * TAU
	size_scale = randf_range(0.93, 1.07)
	think_in = randf() * 0.3
	hunger = randf_range(0.35, 0.8)
	brain = Brain.new(self)
	collision_layer = 2
	collision_mask = 0
	position = at
	rotation.y = yaw

func _ready() -> void:
	add_to_group("animals")
	model = Model.new()
	add_child(model)
	model.setup(species)
	model.scale = Vector3.ONE * size_scale
	model.footstep.connect(_on_footstep)
	var b: Array = data["body"]
	var width: float = b[0]
	var length: float = b[1]
	var tall: float = b[2]
	_shape = CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(width * 2.0, tall * 0.72, length * 2.0) * size_scale
	_shape.shape = box
	_shape.position.y = tall * 0.6 * size_scale
	add_child(_shape)

func radius() -> float:
	return float(data["body"][0]) + 0.15

func forward() -> Vector3:
	return Vector3(-sin(yaw), 0, -cos(yaw))

func is_dead() -> bool:
	return state == "dead"

func is_carcass() -> bool:
	return state == "dead" and not _sinking

func is_predator() -> bool:
	return Species.is_predator(species)

func set_state(s: String) -> void:
	if state == "dead" or state == "trapped" and s != "dead":
		return
	state = s
	state_time = 0.0

# --- per tick ---

func tick(delta: float) -> void:
	_clock += delta
	if state == "dead":
		return
	state_time += delta
	_path_age += delta
	think_in -= delta
	if think_in <= 0.0:
		var step := 0.14 if lod == 0 else (0.35 if lod == 1 else 0.8)
		think_in = step * randf_range(0.85, 1.15)
		brain.think(step)
		if state == "dead":
			return
	if _bleed > 0.0:
		_tick_bleeding(delta)
		if state == "dead":
			return
	match state:
		"windup": _tick_windup(delta)
		"attack": _tick_attack(delta)
		"trapped": _tick_trapped(delta)
		_: _tick_walk(delta)
	model.set_motion(speed)
	if lod < 2 and state != "trapped":
		_align(delta)

func go_to(p: Vector3, move_speed: float) -> void:
	if not moving or p.distance_squared_to(goal) > 0.2:
		goal = p
	want_speed = move_speed
	moving = true
	_heading = Vector3.ZERO
	face_dir = Vector3.ZERO

## Moves straight along a direction, used for fleeing and strafing.
func head(dir: Vector3, move_speed: float) -> void:
	_heading = dir
	want_speed = move_speed
	moving = true
	_path_goal = Vector3.INF
	face_dir = Vector3.ZERO

func halt() -> void:
	moving = false
	want_speed = 0.0
	_heading = Vector3.ZERO

func arrived() -> bool:
	return not moving

func _tick_walk(delta: float) -> void:
	var dir := Vector3.ZERO
	var target_speed := 0.0
	if moving:
		dir = _heading if _heading != Vector3.ZERO else _path_dir()
		if dir != Vector3.ZERO:
			target_speed = want_speed * wound_factor()
	var look := dir if dir != Vector3.ZERO else face_dir
	var error := 0.0
	if look != Vector3.ZERO:
		var want_yaw := atan2(-look.x, -look.z)
		error = angle_difference(yaw, want_yaw)
		var rate: float = float(data["turn"]) * (1.0 if speed > 0.4 or species == "zajic" else 0.6)
		yaw += clampf(error, -rate * delta, rate * delta)
	_turn_error = absf(error)
	target_speed *= clampf(1.25 - absf(error) * 0.75, 0.12, 1.0)
	speed = move_toward(speed, target_speed, delta * (4.0 + float(data["run"]) * 1.6))
	if speed > 0.02:
		_advance(forward() * speed * delta, delta)
	elif lod < 2:
		_settle(delta)

func wound_factor() -> float:
	return lerpf(0.62, 1.0, smoothstep(0.15, 0.6, hp / max_hp)) if species == "jelen" else 1.0

func _path_dir() -> Vector3:
	var pos := global_position
	var to := goal - pos
	to.y = 0.0
	if to.length() < maxf(0.45, speed * 0.12):
		moving = false
		return Vector3.ZERO
	var stale := _path_goal.distance_to(goal) > (1.5 if to.length() < 12.0 else 4.0)
	if stale and _path_age > 0.35 or _path_age > 6.0:
		if is_clear(pos, goal):
			_path = PackedVector3Array([goal])
			_path_i = 0
			_path_goal = goal
			_path_age = 0.0
		elif manager.take_path_budget():
			_path = Game.world.find_path(pos, goal)
			_path_i = 0
			_path_goal = goal
			_path_age = 0.0
			if _path.is_empty():
				moving = false
				return Vector3.ZERO
	while _path_i < _path.size():
		var w := _path[_path_i] - pos
		w.y = 0.0
		if w.length() > maxf(0.5, speed * 0.14):
			return w.normalized()
		_path_i += 1
	if not _path.is_empty() and _path_goal.distance_to(goal) < 1.5:
		moving = false
	return Vector3.ZERO if _path.is_empty() else to.normalized() * float(moving)

func _advance(step: Vector3, delta: float) -> void:
	var p := global_position
	var n := p + step
	if not _may_step(p, n):
		var along := Vector3(step.x, 0, 0)
		var across := Vector3(0, 0, step.z)
		if absf(step.x) < absf(step.z):
			var swap := along
			along = across
			across = swap
		if along.length() > step.length() * 0.3 and _may_step(p, p + along):
			n = p + along
		elif across.length() > step.length() * 0.3 and _may_step(p, p + across):
			n = p + across
		else:
			speed *= 0.5
			if _turn_error > 0.4 and state != "attack":
				return
			_blocked += delta
			if _blocked > 0.35:
				_unblock()
			return
	_blocked = maxf(0.0, _blocked - delta)
	n = _keep_off_people(p, n)
	n.y = lerpf(p.y, Game.world.height_at(n.x, n.z), 1.0 - exp(-GRAVITY_SNAP * delta))
	velocity = (n - p) / maxf(delta, 0.0001)
	global_position = n
	_wade()
	if species != "zajic":
		var trap: Node3D = Game.world.pits.breaking(n + forward() * float(data["body"][1]) * 0.5)
		if trap:
			fall_into(trap)

func _settle(delta: float) -> void:
	var p := global_position
	velocity = Vector3.ZERO
	global_position.y = lerpf(p.y, Game.world.height_at(p.x, p.z), 1.0 - exp(-GRAVITY_SNAP * delta))

func _unblock() -> void:
	_blocked = 0.0
	_heading = Vector3.ZERO
	_path_goal = Vector3.INF
	_path_age = 100.0
	brain.on_blocked()

## Walks around people instead of through them; stops when there is no room.
func _keep_off_people(p: Vector3, n: Vector3) -> Vector3:
	if lod > 0:
		return n
	var gap: float = float(data["body"][1]) * 0.9 + 0.35
	for m: Node3D in manager.people:
		var off := n - m.global_position
		var high := absf(off.y)
		off.y = 0.0
		var before := p - m.global_position
		before.y = 0.0
		if high > 2.0 or off.length() >= gap or off.length() >= before.length():
			continue
		if state in ["windup", "attack"] or m == target:
			return p
		var out := before.normalized()
		var side := out.rotated(Vector3.UP, PI * 0.5)
		if side.dot(n - p) < 0.0:
			side = -side
		var around := p + (side + out * 0.3).normalized() * n.distance_to(p)
		if can_stand(around):
			return around
		around = p + (out * 0.3 - side).normalized() * n.distance_to(p)
		return around if can_stand(around) else p
	return n

func can_stand(p: Vector3) -> bool:
	var w := Game.world
	if not w.is_walkable(p.x, p.z):
		return false
	if w.scrapes_rock(p.x, p.z):
		return false
	if not may_enter_cave and w.is_in_cave(Vector3(p.x, 3.5, p.z)):
		var here := global_position
		return w.is_in_cave(Vector3(here.x, 3.5, here.z))
	if fire_blocks(p):
		return false
	if may_enter_cave and Vector2(p.x - w.FIRE_POS.x, p.z - w.FIRE_POS.z).length() < 1.3:
		return Vector2(global_position.x - w.FIRE_POS.x, global_position.z - w.FIRE_POS.z).length() < 1.4
	var c: float = data["clear"]
	if c > 0.6 and _path_i >= _path.size():
		return w.is_walkable(p.x + c, p.z) and w.is_walkable(p.x - c, p.z) and w.is_walkable(p.x, p.z + c) and w.is_walkable(p.x, p.z - c)
	return true

## Whoever already stands where nobody should may walk on until the ground is good again.
func _may_step(p: Vector3, n: Vector3) -> bool:
	if can_stand(n):
		return true
	var w := Game.world
	if not w.is_walkable(p.x, p.z):
		return true
	return w.scrapes_rock(p.x, p.z) and w.is_walkable(n.x, n.z) and not fire_blocks(n)

## A burning hearth keeps predators out of its ring. One caught inside by a new fire may move freely, the brain leads it out.
func fire_blocks(p: Vector3) -> bool:
	if not is_predator() or Game.fire == null or not Game.fire.is_lit():
		return false
	var f: Vector3 = Game.world.FIRE_POS
	var d := Vector2(p.x - f.x, p.z - f.z).length()
	return d < FIRE_RING and d < flat_distance(f) and not in_fire_ring()

func in_fire_ring() -> bool:
	if not is_predator() or Game.fire == null or not Game.fire.is_lit():
		return false
	return flat_distance(Game.world.FIRE_POS) < FIRE_RING - 0.3

func is_clear(from: Vector3, to: Vector3) -> bool:
	var d := to - from
	d.y = 0.0
	var length := d.length()
	if length > 30.0:
		return false
	var side := d.normalized().rotated(Vector3.UP, PI * 0.5) * maxf(0.35, float(data["clear"]))
	var n := int(length / 0.9) + 1
	for i in range(1, n + 1):
		var p := from + d * (float(i) / n)
		if not Game.world.is_walkable(p.x + side.x, p.z + side.z) or not Game.world.is_walkable(p.x - side.x, p.z - side.z):
			return false
	return true

## How far the ground stays open in a direction, up to limit.
func open_distance(dir: Vector3, limit: float) -> float:
	var d := 1.3
	while d <= limit:
		if not can_stand(global_position + dir * d):
			return d - 1.3
		d += 1.3
	return limit

func _align(delta: float) -> void:
	rotation.y = yaw
	var w := Game.world
	var p := global_position
	var f := forward() * float(data["body"][1]) * 0.8
	var s := Vector3(-f.z, 0, f.x).normalized() * 0.5
	var pitch := atan2(w.gen.height_at(p.x + f.x, p.z + f.z) - w.gen.height_at(p.x - f.x, p.z - f.z), f.length() * 2.0)
	var roll := atan2(w.gen.height_at(p.x - s.x, p.z - s.z) - w.gen.height_at(p.x + s.x, p.z + s.z), 1.0)
	var k := 1.0 - exp(-7.0 * delta)
	_tilt = _tilt.lerp(Vector2(clampf(pitch, -0.5, 0.5) * 0.85, clampf(roll, -0.35, 0.35) * 0.45), k)
	model.rotation = Vector3(_tilt.x, 0, _tilt.y)

func _wade() -> void:
	if lod > 0:
		return
	var wet: bool = Game.world.water_depth(global_position.x, global_position.z) > 0.12
	if wet and speed > 2.5 and (not _was_wet or randf() < 0.03):
		manager.splash(global_position, 0.5 + float(data["body"][0]))
	_was_wet = wet

func _on_footstep() -> void:
	if lod > 0 or not Game.audio:
		return
	var weight: float = {"mamut": 9.0, "medved": 0.0, "lev": -7.0, "jelen": -5.0, "divocak": -4.0}.get(species, -11.0)
	Game.audio.play("step", global_position, weight)

func sound(sound_name: String, db := 0.0) -> void:
	if Game.audio:
		Game.audio.play(sound_name, global_position + Vector3.UP * float(data["body"][2]) * 0.8, db)

# --- pits ---

func fall_into(trap: Node3D) -> void:
	halt()
	speed = 0.0
	velocity = Vector3.ZERO
	model.stop_action()
	set_state("trapped")
	pit = trap
	pit.occupant = self
	pit_left = PIT_SECONDS
	_landed = false
	_fall_speed = 0.0
	_lash_in = 2.5
	trap.collapse()

func _tick_trapped(delta: float) -> void:
	# Leaning back keeps the tusks of a mammoth out of the wall.
	var long: bool = species == "mamut"
	var middle := pit.global_position - forward() * (0.35 if long else 0.0)
	var k := 1.0 - exp(-6.0 * delta)
	global_position.x = lerpf(global_position.x, middle.x, k)
	global_position.z = lerpf(global_position.z, middle.z, k)
	if not _landed:
		_fall_speed += 19.0 * delta
		global_position.y = maxf(pit.floor_height(), global_position.y - _fall_speed * delta)
		if global_position.y <= pit.floor_height() + 0.01:
			_land_in_pit()
		return
	pit_left -= delta
	model.rotation = Vector3(sin(_clock * 2.3) * 0.03 + (0.2 if long else 0.0), 0, sin(_clock * 1.7) * 0.04)
	var warn_at := PIT_WARNING
	if pit_left <= warn_at and pit_left + delta > warn_at:
		sound("trumpet" if species == "mamut" else "roar", 4.0)
		if pit.flat_distance(manager._player_pos()) < 40.0:
			Game.say("%s se hrabe ven z jámy!" % data["name"], "danger")
	if pit_left <= 0.0:
		_scramble(delta)
		return
	_lash_out(delta)
	rotation.y = yaw

func _land_in_pit() -> void:
	_landed = true
	var armed: bool = pit.stakes
	pit.set_stakes(false)
	sound("tree_fall", 0.0)
	if species == "mamut":
		sound("trumpet", 4.0)
	if armed:
		take_damage(pit.STAKE_DAMAGE, null)
	if state == "trapped" and pit.flat_distance(manager._player_pos()) < 40.0:
		Game.say("%s je v jámě! Dobij ho oštěpy a drž se dál od okraje." % data["name"], "good")

## Whoever comes to the edge in front of it gets hit; from the sides and from behind it is safe.
func _lash_out(delta: float) -> void:
	var foe: Node3D = null
	var best := float(data["reach"]) + 0.8
	for m: Node3D in manager.people:
		var d := flat_distance(m.global_position)
		if d < best and not m.is_dead():
			best = d
			foe = m
	if foe:
		var to := foe.global_position - global_position
		yaw += clampf(angle_difference(yaw, atan2(-to.x, -to.z)), -0.6 * delta, 0.6 * delta)
	var before := _lash_in
	_lash_in -= delta
	var spec := Meshes.get_spec(species)
	var hit_at := float(spec["attack_time"]) * float(spec["hit"])
	if before > hit_at + 0.6 and _lash_in <= hit_at + 0.6:
		if foe == null:
			_lash_in = before
			return
		model.play("alert")
		sound("trumpet" if species == "mamut" else "growl", 0.0)
	elif before > hit_at and _lash_in <= hit_at:
		model.stop_action()
		model.play("attack")
	elif _lash_in <= 0.0:
		_lash_in = randf_range(2.6, 3.8)
		_lunge_dir = forward()
		_strike()

func _scramble(delta: float) -> void:
	var before := pit_left + delta
	if before > 0.0:
		_lunge_dir = _way_out()
	var t := clampf(-pit_left / SCRAMBLE_SECONDS, 0.0, 1.0)
	var at := pit.global_position + _lunge_dir * SCRAMBLE_REACH * smoothstep(0.1, 1.0, t)
	yaw += clampf(angle_difference(yaw, atan2(-_lunge_dir.x, -_lunge_dir.z)), -3.0 * delta, 3.0 * delta)
	rotation.y = yaw
	at.y = lerpf(pit.floor_height(), Game.world.gen.height_at(at.x, at.z), smoothstep(0.0, 0.6, t))
	global_position = at
	model.rotation.x = 0.45 * sin(t * PI)
	speed = SCRAMBLE_REACH / SCRAMBLE_SECONDS
	if t >= 1.0:
		_leave_pit()

func _way_out() -> Vector3:
	for i in 12:
		var dir := forward().rotated(Vector3.UP, (i + 1) / 2 * (TAU / 12.0) * (1.0 if i % 2 == 0 else -1.0))
		var p := pit.global_position + dir * SCRAMBLE_REACH
		if Game.world.is_walkable(p.x, p.z):
			return dir
	return forward()

func _leave_pit() -> void:
	pit.occupant = null
	pit = null
	state = "calm"
	state_time = 0.0
	model.rotation = Vector3.ZERO
	global_position.y = Game.world.height_at(global_position.x, global_position.z)
	brain.on_escape()

# --- attack ---

## Telegraph first, then a lunge in a direction that is fixed when it starts, so a side step avoids it.
func begin_attack(victim: Node3D) -> void:
	target = victim
	halt()
	if float(data["windup"]) <= 0.0:
		_launch()
		return
	set_state("windup")
	model.play("alert")
	sound("roar" if species == "lev" else "growl", 2.0)

func _tick_windup(delta: float) -> void:
	if not is_instance_valid(target) or target.is_dead():
		set_state("recover")
		return
	var to := target.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	to += manager.velocity_of(target) * AIM_LEAD
	var error := angle_difference(yaw, atan2(-to.x, -to.z))
	yaw += clampf(error, -delta * 4.5, delta * 4.5)
	var follow := clampf(manager.speed_of(target), 0.0, 5.5) if dist > float(data["reach"]) + 0.4 else 0.0
	speed = move_toward(speed, follow, delta * 14.0)
	if speed > 0.02:
		_advance(forward() * speed * delta, delta)
	if state_time >= float(data["windup"]):
		_launch()

func _launch() -> void:
	set_state("attack")
	var spec := Meshes.get_spec(species)
	_attack_len = spec["attack_time"]
	_hit_at = _attack_len * float(spec["hit"])
	_hit_done = false
	_lunge_dir = forward()
	model.play("attack")
	if species == "divocak":
		sound("growl", 1.0)

func _tick_attack(delta: float) -> void:
	if state_time < _hit_at:
		var close := is_instance_valid(target) and flat_distance(target.global_position) < float(data["reach"]) * 0.8
		speed = 0.0 if close else float(data["dash"])
		if speed > 0.0:
			_advance(_lunge_dir * speed * delta, delta)
	else:
		if not _hit_done:
			_hit_done = true
			_strike()
		speed = move_toward(speed, 0.0, delta * 16.0)
		if speed > 0.05:
			_advance(_lunge_dir * speed * delta, delta)
	if state_time >= _attack_len:
		set_state("recover")
		brain.on_attack_done()

func _strike() -> void:
	var reach: float = data["reach"]
	var victims: Array[Node3D] = []
	for m: Node3D in manager.people:
		victims.append(m)
	if is_instance_valid(target) and target.is_in_group("animals"):
		victims.append(target)
	var hit := false
	for v in victims:
		if v.is_dead():
			continue
		var to := v.global_position - global_position
		if absf(to.y) > 1.7 + float(data["body"][2]) * 0.3:
			continue
		to.y = 0.0
		var d := to.length()
		if d > reach or (d > 0.7 and to.normalized().dot(_lunge_dir) < 0.62) or species != "mamut" and _shielded(v):
			continue
		if hit and species in ["vlk", "divocak"]:
			break
		hit = true
		var amount: float = float(data["damage"]) * (2.2 if v.is_in_group("animals") else 1.0)
		if v.is_in_group("tribe") and is_predator():
			amount *= TRIBE_MERCY
		v.take_damage(amount, self)
		if species in ["vlk", "divocak"]:
			break
	if hit:
		sound("hit")
	elif species != "vlk":
		sound("whoosh", -4.0)
	brain.on_strike(hit)

## A trunk or a boulder between the jaws and the victim.
func _shielded(v: Node3D) -> bool:
	var from := global_position + Vector3.UP * minf(1.0, float(data["body"][2]) * 0.7)
	var q := PhysicsRayQueryParameters3D.create(from, v.global_position + Vector3.UP * 0.9, 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	return not hit.is_empty() and hit["collider"].name != "Ground"

func flat_distance(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()

# --- wounds and death ---

func take_damage(amount: float, from: Node3D) -> void:
	if state == "dead" or amount <= 0.0:
		return
	hp -= amount
	var culprit := _culprit(from)
	if culprit and culprit.is_in_group("player"):
		_last_player_hit = _clock
	if lod == 0:
		manager.blood_burst(global_position + Vector3.UP * float(data["body"][2]) * 0.6, 1.0 if amount > 20.0 else 0.6)
	sound("hit", -2.0)
	if hp <= 0.0:
		_die(culprit)
		return
	if hp < max_hp * 0.55 and species in ["jelen", "divocak"]:
		_bleed = 0.7
	if state != "attack":
		model.play("hurt")
	if species in ["vlk", "divocak"] and state == "windup" and state_time < float(data["windup"]) * 0.6:
		set_state("recover")
	brain.on_hurt(culprit, amount)

## A thrown spear may pass itself instead of its thrower.
func _culprit(from: Node3D) -> Node3D:
	if from == null or not is_instance_valid(from):
		return null
	for key: String in ["thrower", "shooter", "owner_body", "source"]:
		var by: Variant = from.get(key)
		if by is Node3D:
			return by
	return from

func _tick_bleeding(delta: float) -> void:
	hp -= _bleed * delta
	_bleed_drop -= delta * maxf(speed, 0.5)
	if _bleed_drop <= 0.0 and lod < 2:
		_bleed_drop = randf_range(2.0, 4.5)
		manager.blood_spot(global_position)
	if hp <= 0.0:
		_die(Game.player if _last_player_hit > -1.0 else null)

func _die(culprit: Node3D) -> void:
	hp = 0.0
	halt()
	speed = 0.0
	velocity = Vector3.ZERO
	killed_by_player = pit != null or culprit != null and culprit.is_in_group("player") or _last_player_hit > _clock - 60.0 and _last_player_hit >= 0.0
	set_state("dead")
	died_at = now()
	loot = (data["loot"] as Dictionary).duplicate()
	if species == "zajic" and randf() < 0.4:
		loot["kuze"] = 1
	model.set_motion(0.0)
	model.play("die")
	sound({"mamut": "trumpet", "medved": "roar", "lev": "roar"}.get(species, "hurt"), -3.0)
	if killed_by_player:
		Game.stats["killed"] = int(Game.stats.get("killed", 0)) + 1
	_become_carcass()
	died.emit(self)
	brain.on_death(culprit)

func _become_carcass() -> void:
	add_to_group("interactable")
	if species == "mamut":
		(_shape.shape as BoxShape3D).size = Vector3(2.6, 1.5, 3.6)
		_shape.position.y = 0.75
	else:
		collision_layer = 0
	rotation.y = yaw

# --- carcass ---

func now() -> float:
	return Game.day + Game.hour / 24.0

## Frost keeps meat fresh twice as long.
func age_days() -> float:
	return (now() - died_at) * lerpf(1.0, 0.5, Game.winter())

## Called by the manager about once a second.
func tick_carcass(_delta: float) -> void:
	if _sinking:
		return
	if not spoiled and age_days() > SPOIL_DAYS:
		spoiled = true
		loot.erase("maso")
	if loot.is_empty() or age_days() > VANISH_DAYS:
		vanish()

func vanish() -> void:
	if _sinking:
		return
	_sinking = true
	remove_from_group("interactable")
	collision_layer = 0
	manager.forget(self)
	if not is_inside_tree():
		queue_free()
		return
	var t := create_tween()
	t.tween_interval(0.8)
	t.tween_property(model, "position:y", -float(data["body"][0]) * 2.6 - 0.3, 2.6).set_ease(Tween.EASE_IN)
	t.tween_callback(queue_free)

## Predators eat from the kill, one piece of meat at a time.
func bite_off() -> bool:
	if int(loot.get("maso", 0)) <= 1:
		return false
	loot["maso"] = int(loot["maso"]) - 1
	return true

func get_prompt(player) -> String:
	if not is_carcass() or loot.is_empty():
		return ""
	if skinned:
		return "Vzít zbytek kořisti"
	if not _has_klin(player):
		return "%s – na stažení potřebuješ pěstní klín" % data["name"]
	return "Stáhnout %s%s" % [data["gen"], " (maso je zkažené)" if spoiled else ""]

func hold_time(player) -> float:
	if skinned:
		return 0.6
	return float(data["skin_time"]) if _has_klin(player) else 0.0

func interact_radius() -> float:
	return maxf(4.2, data["radius"]) if pit else float(data["radius"])

func _has_klin(player) -> bool:
	var bag: Variant = player.get("inventory") if player else null
	return bag != null and bag.has("klin")

func interact(player) -> void:
	if not is_carcass() or loot.is_empty():
		return
	if not skinned and not _has_klin(player):
		Game.say("Bez pěstního klínu kůži nestáhneš. Vyrob si ho z pazourku.", "warn")
		return
	var bag: RefCounted = player.inventory
	if not skinned:
		skinned = true
		if bag.use_tool("klin"):
			Game.say("Pěstní klín se rozlomil.", "warn")
	var got: Array[String] = []
	for id: String in ["kuze", "maso", "kost"]:
		var have := int(loot.get(id, 0))
		var added: int = bag.add(id, have) if have > 0 else 0
		if added > 0:
			got.append("+%d %s" % [added, Items.item_name(id)])
			loot[id] = have - added
			if loot[id] <= 0:
				loot.erase(id)
	if not got.is_empty():
		Game.say(", ".join(got), "loot")
		if Game.audio:
			Game.audio.play("pickup", global_position)
	if loot.is_empty():
		vanish()
	else:
		Game.say("Víc neuneseš. Zbytek zůstal v mršině." if not got.is_empty() else "Víc už neuneseš.", "warn")

## Takes everything at once; used by the tribe. Empty when somebody was faster.
func butcher() -> Dictionary:
	if not is_carcass() or loot.is_empty():
		return {}
	var all := loot.duplicate()
	loot.clear()
	skinned = true
	vanish()
	return all

# --- save ---

func save_data() -> Dictionary:
	var p := global_position
	return {"species": species, "pos": [snappedf(p.x, 0.01), snappedf(p.y, 0.01), snappedf(p.z, 0.01)], "yaw": snappedf(yaw, 0.01),
		"hp": hp, "home": [home.x, home.y, home.z], "hunger": hunger, "scale": size_scale, "bleed": _bleed,
		"dead": state == "dead", "loot": loot.duplicate(), "skinned": skinned, "died_at": died_at, "spoiled": spoiled,
		"in_pit": pit != null, "pit_left": maxf(pit_left, 0.1)}

func load_data(d: Dictionary) -> void:
	yaw = float(d.get("yaw", 0.0))
	rotation.y = yaw
	hp = float(d.get("hp", max_hp))
	hunger = float(d.get("hunger", 0.5))
	_bleed = float(d.get("bleed", 0.0))
	size_scale = float(d.get("scale", 1.0))
	model.scale = Vector3.ONE * size_scale
	var h: Array = d.get("home", [])
	if h.size() == 3:
		home = Vector3(h[0], h[1], h[2])
	if bool(d.get("in_pit", false)):
		pit = Game.world.pits.at(global_position, 1.5)
	if pit:
		pit.occupant = self
		pit_left = float(d.get("pit_left", PIT_SECONDS))
		_landed = not pit.stakes
		global_position.y = pit.floor_height() if _landed else pit.global_position.y
		state = "trapped"
		_lash_in = 2.5
	if bool(d.get("dead", false)):
		state = "dead"
		skinned = bool(d.get("skinned", false))
		spoiled = bool(d.get("spoiled", false))
		died_at = float(d.get("died_at", now()))
		for id: String in d.get("loot", {}):
			loot[id] = int(d["loot"][id])
		model.set_dead_pose()
		_become_carcass()
	if pit == null:
		_align(1.0)
