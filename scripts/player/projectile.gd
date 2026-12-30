extends Node3D
## A thrown spear or harpoon: flies, sticks, falls out of a fleeing animal, floats to the bank, and never gets lost.
const Items = preload("res://scripts/core/items.gd")
const Tool = preload("res://scripts/models/tool_model.gd")

const SPEED := 26.0
const GRAVITY := 9.8
const FISH_ODDS := {"harpuna": 0.9, "ostep": 0.55}
const FISH_RADIUS := 0.55
## How long a wounded animal carries the spear before it works loose.
const CARRY_SECONDS := 2.5
const FLOAT_DEPTH := 0.45

enum {FLY, STUCK, CARRIED, REST, FLOAT}

var item_id := "ostep"
var uses := 0
var fish := 0
var state := FLY
var velocity := Vector3.ZERO
var thrower: Node3D

var _tip := 1.2
var _host: Node3D
var _host_offset := Transform3D()
var _time := 0.0
var _wobble := 0.0
var _model: Node3D
var _catch: Node3D
var _wet := false
var _launched := false
var _tried := {}
var _shape := SphereShape3D.new()

func setup(id: String, p_uses: int, p_fish := 0) -> void:
	item_id = id
	uses = p_uses
	fish = p_fish

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("loose")
	_shape.radius = 0.24
	_model = Tool.build(item_id)
	add_child(_model)
	_show_fish()

func launch(from: Vector3, dir: Vector3, who: Node3D) -> void:
	thrower = who
	velocity = dir * SPEED
	global_transform = Transform3D(_along(dir), from)

static func _along(dir: Vector3) -> Basis:
	var side := dir.cross(Vector3.UP)
	side = side.normalized() if side.length() > 0.01 else Vector3.RIGHT
	return Basis(side, dir, side.cross(dir))

func tip() -> Vector3:
	return global_position + global_basis.y * _tip

func _process(delta: float) -> void:
	if _wobble > 0.0:
		_wobble = maxf(0.0, _wobble - delta * 2.2)
		_model.rotation.x = sin(_time * 55.0) * 0.045 * _wobble * _wobble
	if state != FLY:
		_time += delta

func _physics_process(delta: float) -> void:
	match state:
		FLY:
			_time += delta
			_fly(delta)
		CARRIED:
			_ride()
		FLOAT:
			_drift(delta)
		STUCK:
			if _host and (not is_instance_valid(_host) or (_host.has_method("is_depleted") and _host.is_depleted())):
				_fall()

func _fly(delta: float) -> void:
	var world := Game.world
	velocity.y -= GRAVITY * delta
	var under: bool = world != null and tip().y < world.WATER_Y and world.is_water(tip().x, tip().z)
	if under:
		velocity *= exp(-2.6 * delta)
		if not _wet:
			_wet = true
			_sound("splash", -2.0)
	var from := tip()
	var step := velocity * delta
	_try_fish(from, from + step)
	var space := get_world_3d().direct_space_state
	var skip: Array[RID] = []
	if thrower is CollisionObject3D:
		skip.append(thrower.get_rid())
	var behind := from - velocity.normalized() * (0.35 if _launched else _tip)
	_launched = true
	for i in 4:
		var q := PhysicsRayQueryParameters3D.create(behind, from + step, 3, skip)
		q.hit_from_inside = false
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			break
		var body: Node3D = hit["collider"]
		if body.is_in_group("tribe") or body.is_in_group("player") or (body.has_method("is_dead") and body.is_dead()):
			skip.append(hit["rid"])
			continue
		if body.is_in_group("animals"):
			_strike(body, hit["position"])
		else:
			_land(body, hit["position"], hit["normal"])
		return
	var prey := _brush_animal(space, from + step * 0.5, skip)
	if prey:
		_strike(prey, from + step * 0.5)
		return
	global_position += step
	if velocity.length() > 0.5:
		global_basis = _along(velocity.normalized())
	if world and tip().y < world.height_at(tip().x, tip().z) - 1.5 and not _over_cave(tip()):
		_fall()
	elif _time > 7.0:
		_fall()

func _over_cave(p: Vector3) -> bool:
	return Game.world.is_in_cave(p)

## The arrow-thin ray would slip past an animal's legs too often.
func _brush_animal(space: PhysicsDirectSpaceState3D, at: Vector3, skip: Array[RID]) -> Node3D:
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = _shape
	q.transform.origin = at
	q.collision_mask = 2
	q.exclude = skip
	for h in space.intersect_shape(q, 4):
		var b: Node3D = h["collider"]
		if b.is_in_group("animals") and not (b.has_method("is_dead") and b.is_dead()):
			return b
	return null

func _strike(animal: Node3D, at: Vector3) -> void:
	_sound("hit")
	if is_instance_valid(thrower) and thrower.has_method("on_throw_hit"):
		thrower.on_throw_hit(at)
	animal.take_damage(float(Items.prop(item_id, "throw_damage", 30.0)), thrower)
	uses -= 1
	if uses <= 0:
		Game.say("%s se při zásahu zlomil%s." % [Items.item_name(item_id), "a" if item_id == "harpuna" else ""], "warn")
		_give_up_fish()
		queue_free()
		return
	global_position = at + velocity.normalized() * 0.12 - global_basis.y * _tip
	_host = animal
	_host_offset = animal.global_transform.affine_inverse() * global_transform
	_enter(CARRIED)
	_wobble = 1.0

func _give_up_fish() -> void:
	if fish > 0 and is_instance_valid(thrower) and thrower.has_method("drop_at"):
		thrower.drop_at({"ryba": fish}, global_position)

func _ride() -> void:
	if not is_instance_valid(_host) or not _host.is_inside_tree():
		_fall()
		return
	global_transform = (_host.global_transform * _host_offset).orthonormalized()
	var dead: bool = _host.has_method("is_dead") and _host.is_dead()
	if _time > (1.2 if dead else CARRY_SECONDS):
		_fall()

func _land(body: Node3D, at: Vector3, normal: Vector3) -> void:
	var dir := velocity.normalized()
	var ground: float = Game.world.height_at(at.x, at.z) if Game.world else at.y
	var depth: float = Game.world.water_depth(at.x, at.z) if Game.world else 0.0
	var stone: bool = body.name == "Boulders" or (Game.world and at.y > ground + 0.6 and not body.is_in_group("resource"))
	_sound("stone" if stone else "chop", -6.0)
	global_position = at + dir * 0.14 - dir * _tip
	if stone or dir.dot(-normal) < 0.07:
		global_position = at + normal * 0.6
		_step_back(dir)
		_fall()
		return
	if depth > FLOAT_DEPTH:
		_enter(FLOAT)
		return
	_host = body if body.is_in_group("resource") else null
	_enter(STUCK)
	_wobble = 1.0

## Off a rock the spear slides back to where a person can walk.
func _step_back(dir: Vector3) -> void:
	var flat := Vector3(dir.x, 0, dir.z).normalized() * 0.5
	for i in 12:
		var p := global_position + global_basis.y * _tip * 0.5
		if Game.world == null or Game.world.is_walkable(p.x, p.z):
			return
		global_position -= flat

func _enter(s: int) -> void:
	state = s
	_time = 0.0
	velocity = Vector3.ZERO

func _fall() -> void:
	# A beast in a pit would bury the spear under itself.
	var pit: Node3D = _host.get("pit") if is_instance_valid(_host) else null
	_host = null
	_enter(REST)
	var world := Game.world
	if world == null:
		return
	var p := global_position + global_basis.y * _tip * 0.5
	p.x = clampf(p.x, -134.0, 134.0)
	p.z = clampf(p.z, -134.0, 134.0)
	if world.water_depth(p.x, p.z) > FLOAT_DEPTH:
		global_position = Vector3(p.x, world.WATER_Y, p.z)
		_enter(FLOAT)
		return
	if pit:
		p = pit.rim_point(thrower.global_position if is_instance_valid(thrower) else p, 3.4)
	_lie_down(p, 0.35)

func _lie_down(p: Vector3, seconds: float) -> void:
	var world := Game.world
	var dir := Vector3(global_basis.y.x, 0, global_basis.y.z)
	dir = dir.normalized() if dir.length() > 0.05 else Vector3.FORWARD
	var a: Vector3 = world.ground_point(p.x + dir.x * 0.9, p.z + dir.z * 0.9)
	var b: Vector3 = world.ground_point(p.x - dir.x * 0.9, p.z - dir.z * 0.9)
	var target := Transform3D(_along((a - b).normalized()), Vector3(p.x, maxf(world.height_at(p.x, p.z), (a.y + b.y) * 0.5) + 0.05, p.z))
	if seconds <= 0.0:
		global_transform = target
		return
	var start := global_transform
	create_tween().tween_method(func(t: float) -> void: global_transform = start.interpolate_with(target, t), 0.0, 1.0, seconds).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)

## Wood floats: it rises, lies flat and is carried to the nearest bank.
func _drift(delta: float) -> void:
	var world := Game.world
	var shore: Vector3 = world.nearest_shore(global_position)
	var way := Vector3(shore.x - global_position.x, 0, shore.z - global_position.z)
	if world.water_depth(global_position.x, global_position.z) < 0.2 or way.length() < 0.3:
		_enter(REST)
		_lie_down(global_position, 0.3)
		return
	var flat := Vector3(global_basis.y.x, 0, global_basis.y.z)
	flat = flat.normalized() if flat.length() > 0.05 else Vector3.RIGHT
	global_basis = global_basis.slerp(_along(flat), 1.0 - exp(-2.0 * delta)).orthonormalized()
	global_position += way.normalized() * 0.45 * delta
	global_position.y = lerpf(global_position.y, world.WATER_Y + sin(_time * 1.6) * 0.025, 1.0 - exp(-2.5 * delta))

func _try_fish(a: Vector3, b: Vector3) -> void:
	if Game.world == null or a.y > 1.2 or fish > 0:
		return
	for f: Node3D in get_tree().get_nodes_in_group("fish"):
		if _tried.has(f) or not f.is_inside_tree() or (f.has_method("is_available") and not f.is_available()):
			continue
		var near := Geometry3D.get_closest_point_to_segment(f.global_position, a, b)
		if near.distance_to(f.global_position) > FISH_RADIUS:
			continue
		_tried[f] = true
		if randf() > float(FISH_ODDS.get(item_id, 0.3)):
			continue
		var before := int(Game.stats.get("fish", 0))
		if f.catch_fish():
			if int(Game.stats.get("fish", 0)) == before:
				Game.stats["fish"] = before + 1
			fish += 1
			velocity *= 0.5
			_show_fish()
			_sound("splash")
			Game.say("Trefa! Ryba je na hrotu, dojdi si pro ni.", "good")
			return

func _show_fish() -> void:
	if _catch:
		_catch.queue_free()
		_catch = null
	if fish > 0:
		_catch = Tool.build("ryba")
		_catch.position = Vector3(0, _tip - 0.22, 0)
		_catch.rotation = Vector3(PI * 0.5, 0, 0.3)
		add_child(_catch)

func get_prompt(_player: Node) -> String:
	if state == FLY or state == CARRIED:
		return ""
	return "Zvednout: " + Items.item_name(item_id) + (" s rybou" if fish > 0 else "")

func hold_time(_player: Node) -> float:
	return 0.0

func interact_radius() -> float:
	return 4.4 if Game.world and Game.world.pits.holding(global_position) else 2.3

func interact(player: Node) -> void:
	if fish > 0:
		fish -= player.take_item("ryba", fish)
		_show_fish()
	if fish > 0 or player.take_item(item_id, 1, uses) == 0:
		Game.say("Víc už neuneseš.", "warn")
		return
	remove_from_group("interactable")
	remove_from_group("loose")
	queue_free()

func _sound(sound: String, db := 0.0) -> void:
	if Game.audio:
		Game.audio.play(sound, tip(), db)

func save_state() -> Dictionary:
	return {"type": "projectile", "id": item_id, "uses": uses, "fish": fish, "pos": [global_position.x, global_position.y, global_position.z],
		"up": [global_basis.y.x, global_basis.y.y, global_basis.y.z], "stuck": state == STUCK}

func load_state(d: Dictionary) -> void:
	var p: Array = d["pos"]
	var u: Array = d.get("up", [0, 0, -1])
	global_transform = Transform3D(_along(Vector3(u[0], u[1], u[2]).normalized()), Vector3(p[0], p[1], p[2]))
	if d.get("stuck", false):
		_enter(STUCK)
	else:
		_fall()
