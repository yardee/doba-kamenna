extends CharacterBody3D
## The player's body: movement, water, tools, picking things up and staying alive.
const Items = preload("res://scripts/core/items.gd")
const Inventory = preload("res://scripts/core/inventory.gd")
const Vitals = preload("res://scripts/core/vitals.gd")
const Humanoid = preload("res://scripts/models/humanoid.gd")
const FollowCamera = preload("res://scripts/player/follow_camera.gd")
const Projectile = preload("res://scripts/player/projectile.gd")
const Bundle = preload("res://scripts/player/bundle.gd")

signal damaged(amount: float)

const TOOL_ORDER := ["klin", "sekera", "ostep", "harpuna", "pochoden", "hul"]
const KEYS := {
	"p_forward": KEY_W, "p_back": KEY_S, "p_left": KEY_A, "p_right": KEY_D, "p_sprint": KEY_SHIFT, "p_jump": KEY_SPACE,
	"p_use": KEY_E, "p_eat": KEY_Q, "p_slot1": KEY_1, "p_slot2": KEY_2, "p_slot3": KEY_3, "p_slot4": KEY_4, "p_slot5": KEY_5, "p_slot6": KEY_6,
}
const BUTTONS := {"p_attack": MOUSE_BUTTON_LEFT, "p_aim": MOUSE_BUTTON_RIGHT}

const WALK := 3.5
const SPRINT := 6.3
const AIM_WALK := 1.7
const SWIM := 1.9
const ACCEL := 15.0
const BRAKE := 19.0
const AIR_ACCEL := 4.0
const GRAVITY := 19.0
const JUMP := 6.4
const SWIM_IN := 1.3
const SWIM_OUT := 1.12
const FLOAT_LINE := 1.3
## Landing speed the knees still absorb, about 3.8 m of free fall.
const SAFE_LANDING := 12.0
const FALL_DAMAGE := 8.5
const EXHAUSTED_UNTIL := 25.0
const DROWN_PER_SECOND := 7.0
const DRY_SECONDS := 110.0
const SLEEP_NEEDS := 0.35
const TORCH_WARMTH := 5.0
const MOUSE_SPEED := 0.0021
const DRINK_AMOUNT := 35.0
const THIRSTY := 60.0
const CLIMB_SECONDS := 0.8

const SWING_COST := {"": 5.0, "klin": 5.0, "sekera": 8.0, "ostep": 7.0, "harpuna": 6.0, "pochoden": 5.0, "hul": 6.0}
const FIST := {"damage": 6.0, "reach": 1.7}
const SPEARING_ODDS := {"harpuna": 0.88, "ostep": 0.5}
const SPEARING_REACH := {"harpuna": 3.6, "ostep": 3.0}

var inventory := Inventory.new(30.0)
var vitals := Vitals.new()
var equipped := ""
var worn := ""
## Keys 1 to 6: always the same tool on the same key, "" when it is missing.
var hotbar: Array = ["", "", "", "", ""]
var current_prompt := ""
## What the prompt asks for: "E", "mouse" (left button) or "" when nothing can be done now.
var prompt_key := "E"
var hold_progress := 0.0
var aiming := false
var wet := false
## 0 dry, 1 soaked.
var wetness := 0.0
var torch_left: float:
	get:
		return float(inventory.wear.get("pochoden", Inventory.full_uses("pochoden")))
	set(value):
		if inventory.has("pochoden"):
			inventory.wear["pochoden"] = value
var swimming := false
var sleeping := false

var model: Humanoid
var view: FollowCamera

var _visual := Node3D.new()
var _was := Transform3D()
var _now := Transform3D()
var _torch_lit := false
var _dead := false
var _exhausted := false
var _sprinting := false
var _heading := 0.0
var _submerged := 0.0
var _air_time := 0.0
var _jump_buffer := 0.0
var _fall_speed := 0.0
var _swing := ""
var _swing_buffer := 0.0
var _swing_tree: Node3D
var _attack_live := false
var _since_playing := 0.0
var _throw_id := ""
var _regrip := ""
var _target: Node3D
var _water_target := false
var _scan := 0.0
var _hold_target: Node3D
var _hold_time := 0.0
var _hold_total := 0.0
var _hold_anim := ""
var _meal := 0.0
var _warned := {}
var _had_cloak := false
var _stroke := 0.0
var _in_pit := false
var _climb_left := 0.0
var _climb_from := Vector3.ZERO
var _climb_to := Vector3.ZERO

func _ready() -> void:
	add_to_group("player")
	_bind_keys()
	collision_layer = 2
	collision_mask = 3
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.4
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.34
	capsule.height = 1.74
	shape.shape = capsule
	shape.position.y = 0.88
	add_child(shape)

	_visual.top_level = true
	add_child(_visual)
	model = Humanoid.new()
	model.setup({"skin": Color("b78a68"), "hair": Color("2e2018"), "fur": Color("80593a"), "beard": true, "height": 1.78})
	_visual.add_child(model)
	model.action_hit.connect(_on_action_hit)
	model.footstep.connect(_on_footstep)

	view = FollowCamera.new()
	view.body_visual = model
	view.exclude = [get_rid()]
	add_child(view)

	vitals.died.connect(_die)
	inventory.changed.connect(_on_inventory_changed)
	Game.state_changed.connect(_on_state_changed)
	rotation.y = PI
	_heading = PI
	_snap_visual()

func _bind_keys() -> void:
	for action: String in KEYS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var e := InputEventKey.new()
			e.physical_keycode = KEYS[action]
			InputMap.action_add_event(action, e)
	for action: String in BUTTONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var e := InputEventMouseButton.new()
			e.button_index = BUTTONS[action]
			InputMap.action_add_event(action, e)

func _on_state_changed(state: String) -> void:
	_since_playing = 0.0
	_attack_live = false
	_swing_buffer = 0.0
	_jump_buffer = 0.0
	if state == "playing":
		view.camera.make_current()
	else:
		_stop_aiming()
		_cancel_hold()
		current_prompt = ""

func _stop_aiming() -> void:
	aiming = false
	model.set_aiming(false)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Game.state == "playing" and not sleeping:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or DisplayServer.get_name() == "headless":
			view.turn(event.screen_relative * MOUSE_SPEED * (0.6 if aiming else 1.0))

func _in_control() -> bool:
	return Game.state == "playing" and not _dead and not sleeping

# --- frame -------------------------------------------------------------

func _process(delta: float) -> void:
	if (_now.origin - _was.origin).length_squared() > 9.0 or (global_position - _now.origin).length_squared() > 9.0:
		_snap_visual()
	var f := Engine.get_physics_interpolation_fraction()
	_visual.global_transform = Transform3D(Basis(_was.basis.get_rotation_quaternion().slerp(_now.basis.get_rotation_quaternion(), f)), _was.origin.lerp(_now.origin, f))
	if swimming:
		model.water_line = clampf(Game.world.WATER_Y - _visual.global_position.y, 0.9, 1.45)
	var tight: bool = Game.world != null and Game.world.is_in_cave(global_position)
	var low := 0.0
	if _dead:
		low = 1.0
	elif swimming:
		low = 0.15
	elif model.action == "warm" or model.action == "sleep":
		low = 0.45
	view.update(delta, _visual.global_position, aiming, tight, 1.0 if _sprinting else 0.0, low)

func _snap_visual() -> void:
	_now = global_transform
	_was = _now
	_visual.global_transform = _now

func _physics_process(delta: float) -> void:
	_was = _now
	_since_playing += delta
	_sense_water()
	if _in_control():
		_read_actions(delta)
		_update_target(delta)
		_update_hold(delta)
	else:
		_stop_aiming()
		current_prompt = ""
	_follow_swing()
	_sense_pit()
	if _climb_left > 0.0:
		_climb(delta)
	else:
		_move(delta)
	if Game.state == "playing" or Game.state == "menu":
		_live(delta)
	_meal = maxf(0.0, _meal - delta)
	if _meal <= 0.0 and model.held != _in_hand():
		_grip()
	_now = global_transform

func _in_hand() -> String:
	if sleeping or _dead or swimming:
		return ""
	if is_instance_valid(_hold_target) and _hold_target.is_in_group("animals") and inventory.has("klin") and not is_torch_lit():
		return "klin"
	return equipped

func _pressed(action: String) -> bool:
	return _since_playing > 0.12 and Input.is_action_just_pressed(action)

func _read_actions(delta: float) -> void:
	_jump_buffer = 0.14 if _pressed("p_jump") else maxf(0.0, _jump_buffer - delta)
	for i in TOOL_ORDER.size():
		if _pressed("p_slot%d" % (i + 1)) and hotbar[i] != "":
			equip("" if equipped == hotbar[i] else hotbar[i])
	if _pressed("p_eat"):
		eat_best()
	if _jump_buffer > 0.0 and Game.world:
		var pit: Node3D = Game.world.pits.holding(global_position)
		if pit:
			_jump_buffer = 0.0
			climb_out(pit)
	if _pressed("p_aim") and not Items.prop(equipped, "throwable", false):
		Game.say("Na hod vezmi do ruky oštěp nebo harpunu.", "info")
	aiming = Input.is_action_pressed("p_aim") and Items.prop(equipped, "throwable", false) and not swimming and _hold_target == null and _meal <= 0.0
	model.set_aiming(aiming)
	if _pressed("p_attack"):
		_attack_live = true
		_swing_buffer = 0.3
	elif not Input.is_action_pressed("p_attack"):
		_attack_live = false
	_swing_buffer = maxf(0.0, _swing_buffer - delta)
	if (_swing_buffer > 0.0 or (_attack_live and not aiming)) and _swing == "" and _hold_target == null:
		_start_swing()

# --- pits ---------------------------------------------------------------

## Breaks through a covered pit and lands on its stakes.
func _sense_pit() -> void:
	if Game.world == null or _climb_left > 0.0:
		return
	var trap: Node3D = Game.world.pits.breaking(global_position)
	if trap:
		trap.collapse()
		_cancel_hold()
	var pit: Node3D = Game.world.pits.holding(global_position)
	var landed: bool = pit != null and is_on_floor()
	if landed and not _in_pit and pit.stakes and pit.is_dug() and not _dead:
		_injure(pit.PLAYER_DAMAGE, "jáma")
		Game.say("Nabodl ses na kůly. Vylez ven.", "danger")
	_in_pit = landed or pit != null and _in_pit

func climb_out(pit: Node3D) -> void:
	if _climb_left > 0.0 or _dead:
		return
	_cancel_hold()
	_climb_from = global_position
	_climb_to = pit.rim_point(global_position) + Vector3.UP * 0.05
	_climb_left = CLIMB_SECONDS
	velocity = Vector3.ZERO
	_fall_speed = 0.0
	_face(_climb_to)

func _climb(delta: float) -> void:
	_climb_left = maxf(0.0, _climb_left - delta)
	var t := 1.0 - _climb_left / CLIMB_SECONDS
	global_position = Vector3(0, lerpf(_climb_from.y, _climb_to.y, smoothstep(0.0, 0.7, t)), 0) + (_climb_from * Vector3(1, 0, 1)).lerp(_climb_to * Vector3(1, 0, 1), smoothstep(0.4, 1.0, t))
	_turn(Vector3.ZERO, delta)
	model.set_motion(1.2, true)

# --- water and movement --------------------------------------------------

func _sense_water() -> void:
	_submerged = 0.0
	var depth := 0.0
	if Game.world:
		depth = Game.world.water_depth(global_position.x, global_position.z)
		if depth > 0.0:
			_submerged = maxf(0.0, Game.world.WATER_Y - global_position.y)
	if _submerged < 0.02 and not swimming:
		return
	if not swimming and depth > SWIM_IN and _submerged > SWIM_IN - 0.25:
		_set_swimming(true)
	elif swimming and depth < SWIM_OUT:
		_set_swimming(false)

func _set_swimming(on: bool) -> void:
	swimming = on
	model.set_swimming(on)
	if on:
		_play("splash", 0.0)
		_cancel_hold()
		_swing = ""
		if model.action != "die":
			model.stop_action()
		if _torch_lit:
			_torch_lit = false
			model.set_torch_lit(false)
			Game.say("Pochodeň zhasla ve vodě.", "warn")

func _wish() -> Vector3:
	if not _in_control() or _hold_target != null or model.action == "drink":
		return Vector3.ZERO
	var v := Input.get_vector("p_left", "p_right", "p_forward", "p_back")
	return Basis(Vector3.UP, view.yaw) * Vector3(v.x, 0, v.y)

func _move(delta: float) -> void:
	var wish := _wish()
	var moving := wish.length() > 0.05
	var on_floor := is_on_floor()
	_sprinting = moving and not aiming and not swimming and not _exhausted and _swing == "" and _submerged < 0.7 and _in_control() and Input.is_action_pressed("p_sprint") and vitals.stamina > 0.0
	var speed := SPRINT if _sprinting else (AIM_WALK if aiming else WALK)
	if swimming:
		speed = SWIM * (0.55 if _exhausted else 1.0)
	else:
		speed *= lerpf(1.0, 0.4, smoothstep(0.12, 1.15, _submerged))
		if _swing != "":
			speed *= 0.4
		if _meal > 0.0:
			speed *= 0.6
	var load_ratio := inventory.weight() / inventory.max_weight()
	speed *= 0.6 if load_ratio > 1.001 else lerpf(1.0, 0.86, load_ratio * load_ratio)
	if vitals.health < 20.0:
		speed *= 0.85

	var flat := Vector3(velocity.x, 0, velocity.z)
	var rate := AIR_ACCEL
	if swimming:
		rate = 4.5
	elif on_floor:
		rate = ACCEL if moving else BRAKE
	flat = flat.move_toward(wish * speed, rate * delta)
	velocity.x = flat.x
	velocity.z = flat.z

	if swimming:
		var line: float = Game.world.WATER_Y - (FLOAT_LINE + (0.18 if _exhausted else 0.0))
		velocity.y = lerpf(velocity.y, clampf((line - global_position.y) * 5.0, -2.5, 2.5), 1.0 - exp(-6.0 * delta))
		_fall_speed = 0.0
		_air_time = 0.0
	else:
		_air_time = 0.0 if on_floor else _air_time + delta
		if _jump_buffer > 0.0 and _air_time < 0.12 and vitals.stamina > 6.0 and _hold_target == null and _submerged < 0.9 and model.action != "drink":
			velocity.y = JUMP * lerpf(1.0, 0.75, smoothstep(0.1, 0.9, _submerged))
			vitals.stamina -= 6.0
			_jump_buffer = 0.0
			_air_time = 1.0
			_play("step", 2.0)
		elif not on_floor:
			velocity.y = maxf(velocity.y - GRAVITY * delta, -45.0)
		_fall_speed = maxf(0.0, -velocity.y) if not on_floor else _fall_speed
	_turn(wish, delta)
	var fast := _fall_speed
	move_and_slide()
	if not swimming and is_on_floor() and not on_floor:
		_land(fast)
	if is_on_floor():
		_fall_speed = 0.0
	if Game.world and global_position.y < Game.world.height_at(global_position.x, global_position.z) - 3.0:
		global_position = Game.world.ground_point(global_position.x, global_position.z) + Vector3.UP * 0.2
		velocity = Vector3.ZERO
	var shown := Vector2(get_real_velocity().x, get_real_velocity().z).length()
	model.set_motion(minf(shown, speed + 0.5) if moving or shown > 0.6 else 0.0, _air_time < 0.14)

func _turn(wish: Vector3, delta: float) -> void:
	var rate := 9.0
	if _dead or sleeping:
		return
	if aiming or _swing == "throw":
		_heading = view.yaw
		rate = 16.0
	elif _swing in ["attack", "chop"]:
		rate = 18.0
	elif wish.length() > 0.05:
		_heading = atan2(-wish.x, -wish.z)
		rate = 5.0 if swimming else 10.0
	rotation.y = lerp_angle(rotation.y, _heading, 1.0 - exp(-rate * delta))

func _face(point: Vector3) -> void:
	var d := point - global_position
	if Vector2(d.x, d.z).length() > 0.05:
		_heading = atan2(-d.x, -d.z)

func _land(speed: float) -> void:
	if speed < 3.0:
		return
	view.dip(clampf((speed - 3.0) * 0.022, 0.0, 0.3))
	if _submerged > 0.4:
		_play("splash", -4.0)
		return
	_play("step", clampf(speed - 4.0, 0.0, 8.0))
	if speed > SAFE_LANDING:
		_injure((speed - SAFE_LANDING) * FALL_DAMAGE, "pád")

func _on_footstep() -> void:
	if _submerged > 0.02 or is_on_floor():
		_play("step", 0.0 if _sprinting else -5.0)

func _play(sound: String, db := 0.0) -> void:
	if Game.audio and is_inside_tree():
		Game.audio.play(sound, global_position, db)

# --- staying alive ---------------------------------------------------------

func felt_temperature() -> float:
	var t: float = Game.temperature_at(global_position)
	if swimming:
		t = minf(t, lerpf(9.0, 1.0, Game.winter()))
	if is_torch_lit():
		t += TORCH_WARMTH
	return t

func _live(delta: float) -> void:
	if _dead:
		return
	var dt: float = delta * Game.time_scale
	var here := felt_temperature()
	if swimming or _submerged > 0.8:
		wetness = 1.0
	else:
		wetness = maxf(0.0, wetness - dt * (1.0 / DRY_SECONDS + clampf(here - 15.0, 0.0, 25.0) * 0.0022))
	wet = wetness > 0.15
	var effort := 0.0
	var moving := Vector2(velocity.x, velocity.z).length() > 0.5
	if _sprinting:
		effort = 1.0
	elif swimming:
		effort = 0.5
	elif moving:
		effort = 0.2
	var breath := vitals.stamina
	vitals.tick(dt, here, wet, effort, SLEEP_NEEDS if sleeping else 1.0)
	if _dead:
		return
	if swimming:
		vitals.stamina = maxf(0.0, breath - (6.5 if moving else 2.5) * dt)
		if vitals.stamina <= 0.0:
			vitals.hurt(DROWN_PER_SECOND * dt, "utonutí")
			_warn("drown", true, "Topíš se! Rychle na břeh.", "danger")
		_stroke -= delta
		if _stroke <= 0.0 and moving:
			_stroke = 1.1
			_play("splash", -13.0)
	elif _swing != "":
		vitals.stamina = minf(vitals.stamina, breath)
	else:
		_warned.erase("drown")
	if vitals.stamina <= 0.5:
		_exhausted = true
	elif vitals.stamina > EXHAUSTED_UNTIL:
		_exhausted = false
	_burn_torch(dt)
	_warn("food", vitals.food < 20.0, "Kručí ti v břiše. Sežeň něco k jídlu.")
	_warn("water", vitals.water < 20.0, "Máš žízeň. Napij se z řeky.")
	_warn("warmth", vitals.warmth < 30.0, "Třeseš se zimou. Běž k ohni.")

func _warn(key: String, on: bool, text: String, kind := "warn") -> void:
	if sleeping:
		return
	if on and not _warned.has(key):
		_warned[key] = true
		Game.say(text, kind)
	elif not on:
		_warned.erase(key)

func take_damage(amount: float, from: Node3D) -> void:
	if _dead or amount <= 0.0:
		return
	var cause := "zranění"
	if is_instance_valid(from):
		if from.get("species") is String:
			cause = from.get("species")
		var push := global_position - from.global_position
		push.y = 0.0
		if push.length() > 0.01 and not swimming:
			velocity += push.normalized() * clampf(amount * 0.16, 1.0, 6.0)
	_injure(amount, cause)

func _injure(amount: float, cause: String) -> void:
	vitals.hurt(amount, cause)
	damaged.emit(amount)
	view.shake(clampf(amount / 45.0, 0.25, 0.9))
	if _dead:
		return
	_play("hurt")
	_cancel_hold()
	if _swing == "" and not sleeping:
		model.play("hurt")

func is_dead() -> bool:
	return _dead

func _die(cause: String) -> void:
	if _dead:
		return
	_dead = true
	_cancel_hold()
	_stop_aiming()
	_swing = ""
	_swing_buffer = 0.0
	current_prompt = ""
	_target = null
	Game.delete_save()
	if Game.hud and (Game.hud.is_menu_open() or sleeping):
		Game.hud.close_menus()
	sleeping = false
	if _torch_lit:
		_torch_lit = false
	model.set_swimming(false)
	model.stop_action()
	model.play("die")
	if Game.audio:
		Game.audio.play("death")
	await get_tree().create_timer(2.0, false, true).timeout
	if is_inside_tree():
		Game.end_game(cause)

func set_sleeping(on: bool) -> void:
	if on == sleeping or _dead:
		return
	sleeping = on
	_cancel_hold()
	_swing = ""
	if on:
		if _torch_lit:
			_put_out_torch()
		if Game.fire and Game.fire.global_position.distance_to(global_position) < 9.0:
			_face(Game.fire.global_position)
			rotation.y = _heading + PI * 0.5
		model.play("sleep")
	else:
		model.stop_action()
	_grip()

# --- things in the bag --------------------------------------------------------

func _on_inventory_changed() -> void:
	hotbar = TOOL_ORDER.map(func(id: String) -> String: return id if inventory.has(id) else "")
	if equipped != "" and not inventory.has(equipped):
		equip("")
	var cloak := inventory.has("plast")
	if cloak and not _had_cloak and worn == "":
		_had_cloak = true
		wear("plast")
		Game.say("Oblékl sis kožešinový plášť. Hřeje.", "good")
	_had_cloak = cloak
	if worn != "" and not cloak:
		wear("")

func equip(id: String) -> void:
	if id == "plast":
		wear(id)
		return
	if id != "" and (not inventory.has(id) or not Items.prop(id, "tool", false)):
		return
	if id == equipped:
		return
	if equipped == "pochoden" and _torch_lit:
		_put_out_torch()
	equipped = id
	_swing = ""
	_regrip = ""
	_stop_aiming()
	_grip()

func _grip() -> void:
	var id := _in_hand()
	model.hold(id)
	if id == "pochoden":
		model.set_torch_lit(_torch_lit)
	view.refresh_body()

## Puts the cloak on, or takes it off with "".
func wear(id: String) -> void:
	if id != "" and (id != "plast" or not inventory.has(id)):
		return
	worn = id
	vitals.insulation = float(Items.prop(id, "insulation", 0.0)) if id != "" else 0.0
	model.set_cloak(id == "plast")

func is_wearing_cloak() -> bool:
	return worn == "plast"

func eat(id: String) -> void:
	if _dead or not inventory.has(id) or float(Items.prop(id, "food", 0.0)) <= 0.0:
		return
	if vitals.food > 97.0:
		Game.say("Teď nemáš hlad.", "info")
		return
	inventory.remove(id, 1)
	var harm := float(Items.prop(id, "harm", 0.0))
	vitals.eat(id)
	_play("eat")
	if _dead:
		return
	if harm > 0.0:
		view.shake(0.2)
		Game.say("Syrové ti neudělalo dobře. Příště ho upeč.", "warn")
	if not swimming and _swing == "" and not sleeping:
		_cancel_hold()
		_meal = model.action_length("eat")
		model.hold(id)
		view.refresh_body()
		model.play("eat")

## Cooked food first, the piece that wastes least; raw only when starving.
func eat_best() -> void:
	if _meal > 0.0:
		return
	var best := ""
	var best_score := -INF
	var raw := false
	for id: String in inventory.items:
		var value := float(Items.prop(id, "food", 0.0))
		if value <= 0.0:
			continue
		if float(Items.prop(id, "harm", 0.0)) > 0.0:
			raw = true
			if vitals.food > 15.0:
				continue
			value -= 100.0
		var score := value - 1.5 * maxf(0.0, vitals.food + value - 100.0)
		if score > best_score:
			best_score = score
			best = id
	if best != "":
		eat(best)
	elif raw:
		Game.say("Máš jen syrové jídlo. Upeč ho na ohništi.", "warn")
	else:
		Game.say("Nemáš nic k jídlu.", "warn")

## Adds to the bag as much as fits and says so. Returns how many were taken.
func take_item(id: String, n: int, uses := 0) -> int:
	var got := inventory.add(id, n)
	if got > 0:
		inventory.mark(id, [uses])
		_took(id, got)
	return got

## The same out of another container, with the wear of every piece.
func take_from(source: Inventory, id: String) -> int:
	var got := source.transfer(id, source.count(id), inventory)
	if got > 0:
		_took(id, got)
	return got

func _took(id: String, got: int) -> void:
	Game.say("+%d %s" % [got, Items.item_name(id)], "loot")
	if id == _regrip and equipped == "":
		equip(id)

## Hands over a harvest: what does not fit is left on the ground at the given place.
func give(items: Dictionary, at: Vector3) -> void:
	var rest := {}
	for id: String in items:
		var got := take_item(id, int(items[id]))
		if got < int(items[id]):
			rest[id] = int(items[id]) - got
	if not rest.is_empty():
		drop_at(rest, at)
		Game.say("Víc už neuneseš, zbytek leží na zemi.", "warn")

func drop(id: String, n: int) -> void:
	n = mini(n, inventory.count(id))
	if n <= 0:
		return
	drop_at({id: n}, global_position - global_basis.z * 0.9, {id: inventory.take(id, n)})
	_play("pickup", -6.0)

## Leaves a bundle on the ground, joining one that already lies there. Deep water carries it to the bank.
func drop_at(items: Dictionary, at: Vector3, uses := {}) -> void:
	var p := at
	if Game.world:
		if Game.world.water_depth(p.x, p.z) > 0.5:
			p = Game.world.nearest_shore(p)
			Game.say("Voda to odnesla ke břehu.", "info")
		elif not Game.world.is_walkable(p.x, p.z) and absf(Game.world.height_at(p.x, p.z) - global_position.y) > 1.0:
			p = global_position
		p = Game.world.ground_point(p.x, p.z)
	for b: Node3D in get_tree().get_nodes_in_group("loose"):
		if b is Bundle and b.global_position.distance_to(p) < 1.0:
			b.put(items, uses)
			return
	var bundle := Bundle.new()
	bundle.put(items, uses)
	bundle.position = p
	bundle.rotation.y = randf() * TAU
	get_parent().add_child(bundle)

# --- torch ----------------------------------------------------------------------

func is_torch_lit() -> bool:
	return _torch_lit and equipped == "pochoden"

func light_torch() -> void:
	if not inventory.has("pochoden"):
		Game.say("Nemáš pochodeň. Vyrob ji z klacku a lýka.", "warn")
		return
	if Game.fire and not Game.fire.is_lit():
		Game.say("Oheň nehoří, pochodeň není o co zapálit.", "warn")
		return
	equip("pochoden")
	_torch_lit = true
	model.set_torch_lit(true)
	_play("ignite", -4.0)
	Game.say("Pochodeň hoří. Šelmy se jí bojí.", "good")

func _put_out_torch() -> void:
	_torch_lit = false
	model.set_torch_lit(false)
	_play("fire_out", -10.0)

func _burn_torch(dt: float) -> void:
	if not _torch_lit:
		return
	torch_left -= dt
	_warn("torch", torch_left < 25.0, "Pochodeň dohořívá.")
	if torch_left <= 0.0:
		_put_out_torch()
		inventory.take("pochoden")
		Game.say("Pochodeň dohořela.", "warn")

# --- looking at things and using them -----------------------------------------------

func look_target() -> Object:
	return _target if is_instance_valid(_target) else null

func _update_target(delta: float) -> void:
	if _hold_target != null:
		return
	_scan -= delta
	if _scan > 0.0 and (is_instance_valid(_target) or _target == null):
		return
	_scan = 0.08
	var old := _target if is_instance_valid(_target) else null
	_target = null
	_water_target = false
	current_prompt = ""
	if swimming or aiming or _meal > 0.0 or model.action == "drink":
		return
	var forward := view.flat_forward()
	var sight := view.forward()
	var eye := view.camera.global_position
	var best := INF
	for n: Node3D in get_tree().get_nodes_in_group("interactable"):
		var d := n.global_position - global_position
		if d.x * d.x + d.z * d.z > 36.0 or absf(d.y) > 2.9:
			continue
		var dist := Vector2(d.x, d.z).length()
		if dist > float(n.interact_radius()):
			continue
		var facing := 1.0 if dist < 0.5 else forward.dot(Vector3(d.x, 0, d.z) / dist)
		var seen := sight.dot((n.global_position + Vector3.UP * 0.35 - eye).normalized())
		if facing < -0.3 and dist > 1.1 and seen < 0.75:
			continue
		var text: String = n.get_prompt(self)
		if text == "":
			continue
		var score := dist * 0.5 + (1.0 - facing) + 2.0 * (1.0 - seen)
		if n.has_method("needs_tool") and n.needs_tool() != "":
			score += 1.0
		# A kill or a dropped thing often lies among reeds and sticks that grow back anyway.
		if n.is_in_group("loose") or n.is_in_group("animals"):
			score -= 0.8
		if n == old:
			score -= 0.15
		if score < best:
			best = score
			_target = n
			current_prompt = text
	var shore := _water_ahead(forward)
	# Reeds at the feet would otherwise leave stretches of the bank where a thirsty man cannot drink.
	var thirsty := vitals.water < THIRSTY and _target != null and _target.is_in_group("resource")
	if shore >= 0.0 and (thirsty or shore * 0.5 + 0.6 < best):
		_target = null
		_water_target = true
		current_prompt = "Napít se z řeky"
	prompt_key = _key_for(_target) if _target else "E"

func _key_for(n: Node3D) -> String:
	if n.has_method("prompt_key"):
		return n.prompt_key(self)
	if n.has_method("is_depleted") and n.is_depleted():
		return ""
	var tool_id: String = n.needs_tool() if n.has_method("needs_tool") else ""
	if tool_id != "":
		return "mouse" if equipped == tool_id else ""
	if n.is_in_group("animals") and n.hold_time(self) <= 0.0:
		return ""
	return "E"

## Distance to water that can be reached with the hands, -1 when there is none.
func _water_ahead(forward: Vector3) -> float:
	if Game.world == null:
		return -1.0
	if _submerged > 0.05:
		return 0.2
	if global_position.y > Game.world.WATER_Y + 1.3:
		return -1.0
	for dir: Vector3 in [forward, -global_basis.z]:
		for step: float in [0.5, 0.9, 1.3]:
			var p := global_position + dir * step
			if Game.world.water_depth(p.x, p.z) > 0.03:
				return step
	return -1.0

func _update_hold(delta: float) -> void:
	if _hold_target != null:
		if not is_instance_valid(_hold_target) or not Input.is_action_pressed("p_use") or _hold_target.get_prompt(self) == "" or _hold_target.hold_time(self) <= 0.0 or _flat_distance(_hold_target) > float(_hold_target.interact_radius()) + 0.4:
			_cancel_hold()
			return
		_hold_time += delta
		hold_progress = clampf(_hold_time / _hold_total, 0.0, 1.0)
		if model.action == "":
			model.play(_hold_anim)
		if hold_progress >= 1.0:
			var done := _hold_target
			_cancel_hold()
			done.interact(self)
			_scan = 0.0
		return
	if not _pressed("p_use") or _swing != "":
		return
	_scan = 0.0
	_update_target(0.0)
	if _water_target:
		_start_drink()
	elif is_instance_valid(_target):
		_use(_target)

func _flat_distance(n: Node3D) -> float:
	return Vector2(n.global_position.x - global_position.x, n.global_position.z - global_position.z).length()

func _use(target: Node3D) -> void:
	if target.has_method("is_depleted") and target.is_depleted():
		return
	var seconds := float(target.hold_time(self))
	if seconds <= 0.0:
		var picks := target.is_in_group("loose")
		if picks or target.is_in_group("tribe") or not target.is_in_group("resource"):
			_face(target.global_position)
		target.interact(self)
		if picks:
			_play("pickup")
			model.play("gather")
		_scan = 0.0
		return
	_hold_target = target
	_hold_time = 0.0
	_hold_total = seconds
	_hold_anim = "warm" if target == Game.fire else "gather"
	_face(target.global_position)
	model.play(_hold_anim)

func _cancel_hold() -> void:
	hold_progress = 0.0
	_hold_time = 0.0
	if _hold_target == null:
		return
	_hold_target = null
	if model.action == _hold_anim:
		model.stop_action()

func _start_drink() -> void:
	_swing = "drink"
	var forward := view.flat_forward()
	for dir: Vector3 in [forward, -global_basis.z]:
		var p := global_position + dir * 1.3
		if Game.world.is_water(p.x, p.z):
			_face(p)
			break
	model.play("drink")

# --- tools ---------------------------------------------------------------------------

func _follow_swing() -> void:
	if _swing != "" and model.action != _swing:
		_swing = ""
		_swing_tree = null

func _start_swing() -> void:
	_swing_buffer = 0.0
	if swimming or _meal > 0.0 or model.action == "drink":
		return
	var cost := 11.0 if aiming else float(SWING_COST.get(equipped, 6.0))
	if vitals.stamina < cost * 0.6:
		_warn("breath", true, "Popadáš dech.", "info")
		_attack_live = false
		return
	_warned.erase("breath")
	vitals.stamina = maxf(0.0, vitals.stamina - cost)
	_heading = view.yaw
	if aiming:
		_swing = "throw"
		_throw_id = equipped
		model.play("throw")
		return
	_swing_tree = _trunk_ahead() if equipped in ["sekera", "klin"] else null
	var prey := _prey_ahead(_reach() + 1.4, 0.45)
	if prey:
		_swing_tree = null
		_face(prey.global_position)
	elif _swing_tree:
		_face(_swing_tree.global_position)
	_swing = "chop" if _swing_tree and equipped == "sekera" else "attack"
	model.play(_swing)
	if prey and prey.get("pit") == null and _flat_distance(prey) > 1.6 and is_on_floor():
		velocity += Vector3(-sin(_heading), 0, -cos(_heading)) * 2.4
	if _swing == "attack":
		_play("whoosh", -6.0)

func _reach() -> float:
	return float(Items.prop(equipped, "reach", FIST["reach"])) if equipped != "" else float(FIST["reach"])

func _aimed() -> Vector3:
	return Vector3(-sin(_heading), 0, -cos(_heading))

func _trunk_ahead() -> Node3D:
	var best: Node3D
	var best_score := INF
	var look := view.flat_forward()
	for n: Node3D in get_tree().get_nodes_in_group("resource"):
		var d := n.global_position - global_position
		if absf(d.x) > 3.0 or absf(d.z) > 3.0 or not n.kind in ["tree", "deadwood"] or n.is_depleted():
			continue
		var dist := Vector2(d.x, d.z).length()
		var facing := look.dot(Vector3(d.x, 0, d.z).normalized())
		if dist > _reach() + 0.3 or absf(d.y) > 2.0 or facing < 0.35:
			continue
		var score := dist + (1.0 - facing) * 2.0 + (0.0 if n.kind == "tree" else 0.6)
		if score < best_score:
			best_score = score
			best = n
	return best

## Living animals inside the arc, best aligned first. Uses the bodies themselves, so a mammoth is hit on its flank.
func _in_arc(reach: float, min_facing: float, dir: Vector3) -> Array[Node3D]:
	var ball := SphereShape3D.new()
	ball.radius = reach
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = ball
	q.transform.origin = global_position + Vector3.UP * 0.8
	q.collision_mask = 2
	q.exclude = [get_rid()]
	var space := get_world_3d().direct_space_state
	var found := []
	for h in space.intersect_shape(q, 24):
		var b := h["collider"] as Node3D
		if b == null or not b.is_in_group("animals") or b.is_dead():
			continue
		var d := b.global_position - global_position
		d.y = 0.0
		var facing := 1.0 if d.length() < 0.6 else dir.dot(d.normalized())
		if facing < min_facing:
			var front := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.8, global_position + Vector3.UP * 0.8 + dir * reach, 2, [get_rid()])
			var hit := space.intersect_ray(front)
			if hit.is_empty() or hit["collider"] != b:
				continue
			facing = 1.0
		found.append([facing - d.length() * 0.05, b])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out: Array[Node3D] = []
	for f: Array in found:
		out.append(f[1])
	return out

func _prey_ahead(reach: float, min_facing: float) -> Node3D:
	var all := _in_arc(reach, min_facing, view.flat_forward())
	return all[0] if not all.is_empty() else null

func _on_action_hit() -> void:
	if _dead:
		return
	match _swing:
		"throw":
			_throw()
		"attack", "chop":
			_strike()
		"drink":
			vitals.drink(DRINK_AMOUNT)
			_play("drink")
			if Game.hud and Game.hud.has_method("complete_goal"):
				Game.hud.complete_goal("drink")
			if Game.winter() > 0.5:
				vitals.warmth = maxf(0.0, vitals.warmth - 3.0)

func _strike() -> void:
	var tool_id := equipped
	var victims := _in_arc(_reach(), 0.3, _aimed())
	if not victims.is_empty():
		var damage := float(Items.prop(tool_id, "damage", FIST["damage"])) if tool_id != "" else float(FIST["damage"])
		if vitals.stamina < 8.0:
			damage *= 0.65
		for i in mini(victims.size(), 2 if tool_id == "sekera" else 1):
			victims[i].take_damage(damage if i == 0 else damage * 0.5, self)
		_play("hit")
		view.shake(0.3)
		_wear_tool(tool_id)
		return
	if SPEARING_ODDS.has(tool_id) and _spear_fish(tool_id):
		return
	if is_instance_valid(_swing_tree) and not _swing_tree.is_depleted() and tool_id in ["sekera", "klin"]:
		var trunk := _swing_tree
		var side := (global_position - trunk.global_position).normalized()
		_puff(trunk.global_position + Vector3(side.x, 0, side.z) * 0.32 + Vector3.UP * 0.95, Color("c9a06a"), 14)
		view.shake(0.22)
		var got: Dictionary = trunk.harvest(tool_id)
		if not got.is_empty():
			give(got, trunk.global_position + Vector3(side.x, 0, side.z) * 0.8)
		_wear_tool(tool_id)

func _wear_tool(id: String) -> void:
	if id == "" or not inventory.use_tool(id):
		return
	Game.say("%s se rozpadl%s." % [Items.item_name(id), "a" if id in ["sekera", "harpuna", "hul"] else ""], "warn")
	_play("stone")

## Stabs at the nearest fish in front. True when the point went into water at a fish, hit or miss.
func _spear_fish(tool_id: String) -> bool:
	if Game.world == null:
		return false
	var reach := float(SPEARING_REACH[tool_id])
	var dir := _aimed()
	var best: Node3D
	var best_dist := reach
	for f: Node3D in get_tree().get_nodes_in_group("fish"):
		if f.has_method("is_available") and not f.is_available():
			continue
		var d := f.global_position - global_position
		var dist := Vector2(d.x, d.z).length()
		if dist >= best_dist or absf(d.y) > 2.6 or (dist > 0.7 and dir.dot(Vector3(d.x, 0, d.z).normalized()) < 0.55):
			continue
		best_dist = dist
		best = f
	var at := best.global_position if best else global_position + dir * minf(2.2, reach)
	if not Game.world.is_water(at.x, at.z):
		return false
	at.y = Game.world.WATER_Y
	_puff(at, Color("cfe3e6"), 16)
	if Game.audio:
		Game.audio.play("splash", at, -5.0)
	if best == null:
		return false
	_wear_tool(tool_id)
	var before := int(Game.stats.get("fish", 0))
	if randf() < float(SPEARING_ODDS[tool_id]) and best.catch_fish():
		if int(Game.stats.get("fish", 0)) == before:
			Game.stats["fish"] = before + 1
		give({"ryba": 1}, Game.world.nearest_shore(global_position))
	else:
		Game.say("Ryba ti uklouzla.", "info")
	return true

func _throw() -> void:
	var id := _throw_id
	if id == "" or not inventory.has(id):
		return
	var from := model.hand_transform().origin
	var to := view.aim_point()
	var dist := from.distance_to(to)
	if dist < 1.5:
		to = from + view.forward() * 10.0
		dist = 10.0
	# Up to 12 m the spear lands on the crosshair, further away the player has to aim higher.
	var t := minf(dist, 12.0) / Projectile.SPEED
	to.y += 0.5 * Projectile.GRAVITY * t * t
	var uses := int(inventory.take(id)[0])
	if equipped == "":
		_regrip = id
		_attack_live = false
		_swing_buffer = 0.0
	var spear := Projectile.new()
	spear.setup(id, uses)
	get_parent().add_child(spear)
	spear.launch(from, (to - from).normalized(), self)
	_play("whoosh")
	view.shake(0.12)

func on_throw_hit(_at: Vector3) -> void:
	view.shake(0.15)

func _puff(at: Vector3, color: Color, n: int) -> void:
	var p := CPUParticles3D.new()
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.05, 0.022, 0.035)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mesh.material = mat
	p.mesh = mesh
	p.amount = n
	p.one_shot = true
	p.explosiveness = 0.95
	p.lifetime = 0.7
	p.direction = Vector3.UP
	p.spread = 65.0
	p.initial_velocity_min = 1.2
	p.initial_velocity_max = 3.2
	p.angular_velocity_min = -400.0
	p.angular_velocity_max = 400.0
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.3
	p.gravity = Vector3(0, -9.8, 0)
	get_parent().add_child(p)
	p.global_position = at
	p.emitting = true
	p.finished.connect(p.queue_free)

# --- saving -----------------------------------------------------------------------------

func save_data() -> Dictionary:
	var loose := []
	for n in get_tree().get_nodes_in_group("loose"):
		if not n.is_queued_for_deletion():
			loose.append(n.save_state())
	return {"pos": [global_position.x, global_position.y, global_position.z], "yaw": view.yaw, "pitch": view.pitch, "heading": rotation.y,
		"inventory": inventory.save_data(), "vitals": vitals.save_data(), "equipped": equipped, "worn": worn,
		"torch_lit": _torch_lit, "wetness": wetness, "loose": loose}

func load_data(d: Dictionary) -> void:
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		global_position = Vector3(p[0], p[1], p[2])
	velocity = Vector3.ZERO
	view.yaw = float(d.get("yaw", view.yaw))
	view.pitch = float(d.get("pitch", view.pitch))
	rotation.y = float(d.get("heading", rotation.y))
	_heading = rotation.y
	var bag: Dictionary = d.get("inventory", {})
	_had_cloak = bag.get("items", {}).has("plast")
	inventory.load_data(bag)
	vitals.load_data(d.get("vitals", {}))
	wear(str(d.get("worn", "")))
	equip(str(d.get("equipped", "")))
	wetness = float(d.get("wetness", 0.0))
	if d.get("torch_lit", false) and equipped == "pochoden":
		_torch_lit = true
		model.set_torch_lit(true)
	for n in get_tree().get_nodes_in_group("loose"):
		n.queue_free()
	for e: Dictionary in d.get("loose", []):
		var node: Node3D
		if e["type"] == "projectile":
			node = Projectile.new()
			node.setup(e["id"], int(e["uses"]), int(e.get("fish", 0)))
			get_parent().add_child(node)
			node.load_state(e)
		else:
			node = Bundle.new()
			node.bag.load_data(e)
			node.position = Vector3(e["pos"][0], e["pos"][1], e["pos"][2])
			get_parent().add_child(node)
	_snap_visual()
	if vitals.dead:
		vitals.dead = false
		vitals.hurt(1000.0, "zranění")
