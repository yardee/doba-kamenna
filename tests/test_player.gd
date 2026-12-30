extends Node3D
## Plays the real world with simulated keys and mouse.
## Headless: godot --headless --fixed-fps 60 --path . res://tests/test_player.tscn
## Pictures: godot --path . --resolution 1600x900 res://tests/test_player.tscn -- shots
const SYSTEMS := [["world", "world/world"], ["sky", "world/sky"], ["fire", "fire/fire"], ["player", "player/player"], ["audio", "audio/audio"], ["hud", "ui/hud"]]
const Projectile = preload("res://scripts/player/projectile.gd")
const Bundle = preload("res://scripts/player/bundle.gd")

class Dummy extends CharacterBody3D:
	var species := "vlk"
	var hp := 1000.0
	var taken: Array[float] = []
	func _ready() -> void:
		add_to_group("animals")
		collision_layer = 2
		collision_mask = 0
		var s := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = Vector3(0.5, 0.9, 1.2)
		s.shape = b
		s.position.y = 0.45
		add_child(s)
	func take_damage(a: float, _from: Node3D) -> void:
		hp -= a
		taken.append(a)
	func is_dead() -> bool:
		return hp <= 0.0

class Fish extends Node3D:
	var caught := false
	func _ready() -> void:
		add_to_group("fish")
	func catch_fish() -> bool:
		caught = true
		queue_free()
		return true

var player: CharacterBody3D
var world: Node3D
var fails := 0
var shots := false
var said := PackedStringArray()
var _saved := ""
var _keys := {}

func _ready() -> void:
	shots = OS.get_cmdline_user_args().has("shots")
	if Game.has_save():
		_saved = FileAccess.get_file_as_string(Game.SAVE_PATH)
	Game.reset()
	Game.pending = "new"
	Game.message.connect(func(t: String, _k: String) -> void: said.append(t))
	for e: Array in SYSTEMS:
		var n: Node = load("res://scripts/%s.gd" % e[1]).new()
		n.name = e[0].capitalize()
		Game.set(e[0], n)
		if e[0] == "fire":
			n.position = Game.world.FIRE_POS
		elif e[0] == "player":
			n.position = Game.world.PLAYER_SPAWN
		add_child(n)
	player = Game.player
	world = Game.world
	Game.pending = ""
	Game.set_state("playing")
	Game.state_changed.emit("playing")
	await _run()
	if _saved != "":
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(_saved)
	else:
		Game.delete_save()
	print("PLAYER: %d failed" % fails)
	get_tree().quit(1 if fails > 0 else 0)

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1

func ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func key(code: Key, down: bool) -> void:
	if _keys.get(code, false) == down:
		return
	_keys[code] = down
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func tap(code: Key, hold := 4) -> void:
	key(code, true)
	await ticks(hold)
	key(code, false)
	await ticks(2)

func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	e.position = Vector2(800, 450)
	Input.parse_input_event(e)

func click(hold := 4) -> void:
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(hold)
	mouse(MOUSE_BUTTON_LEFT, false)
	await ticks(2)

func look_at_point(p: Vector3, down := true) -> void:
	var d: Vector3 = p - player.global_position
	player.view.yaw = atan2(-d.x, -d.z)
	if down:
		player.view.pitch = -0.28

func snap(id: String) -> void:
	if not shots:
		return
	await ticks(2)
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/pl_%s.png" % id)

func flat(p: Vector3) -> float:
	return Vector2(p.x - player.global_position.x, p.z - player.global_position.z).length()

## Walks with W along the world's own path; the camera steers.
func walk_to(goal: Vector3, near: float, run := false, limit := 2400) -> bool:
	var path: PackedVector3Array = world.find_path(player.global_position, goal)
	path.append(goal)
	var i := 0
	key(KEY_SHIFT, run)
	while limit > 0 and flat(goal) > near and i < path.size():
		if flat(path[i]) < 0.5 and i < path.size() - 1:
			i += 1
		look_at_point(path[i], false)
		key(KEY_W, true)
		await get_tree().physics_frame
		limit -= 1
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	await ticks(12)
	return flat(goal) <= near + 0.6

func gather(kind: String, item: String, want: int) -> bool:
	for tries in 14:
		if player.inventory.count(item) >= want:
			return true
		var r: Node3D = world.nearest_resource(kind, player.global_position, 200.0)
		if r == null:
			return false
		if not await walk_to(r.global_position, 1.3):
			print("  could not reach ", kind, " at ", r.global_position, " stuck at ", player.global_position)
			r.claimed_by = world
			continue
		look_at_point(r.global_position)
		await ticks(8)
		if tries == 0:
			await snap("gather_" + kind)
		key(KEY_E, true)
		await ticks(20)
		if tries == 0:
			check(player.hold_progress > 0.0, "%s: hold runs, prompt '%s'" % [kind, player.current_prompt])
		await ticks(80)
		key(KEY_E, false)
		await ticks(4)
	return player.inventory.count(item) >= want

func _run() -> void:
	await ticks(90)
	check(player.is_on_floor(), "stands on the cave floor")
	check(world.is_in_cave(player.view.camera.global_position), "camera stays in the cave")
	await snap("cave")
	player.view.yaw = 0.0
	await ticks(40)
	await snap("cave_fire")
	await _camera_sweep()
	await _walk_and_drink()
	await _collect_and_craft()
	await _chop()
	await _throwing()
	await _melee()
	await _fishing()
	await _bag()
	await _body()
	await _night()
	await _saving()
	await _death()

func _camera_sweep() -> void:
	var bad := 0
	var worst := 10.0
	for spot: Vector3 in [Vector3(-5.5, 3.2, -51), Vector3(5.2, 3.2, -52), Vector3(0, 3.2, -58), Vector3(-6, 3.2, -56), Vector3(0.6, 3.2, -40), Vector3(2.5, 3.2, -38)]:
		player.global_position = spot
		await ticks(10)
		for k in 24:
			player.view.yaw = k * TAU / 24.0
			player.view.pitch = [-0.9, -0.2, 0.5][k % 3]
			await ticks(3)
			var cam: Vector3 = player.view.camera.global_position
			var head: Vector3 = player.global_position + Vector3.UP * 1.5
			var q := PhysicsRayQueryParameters3D.create(head, cam, 1)
			if not get_world_3d().direct_space_state.intersect_ray(q).is_empty():
				bad += 1
			worst = minf(worst, head.distance_to(cam))
			if shots and spot.x == -5.5 and k in [1, 7, 13]:
				await snap("wall_%d" % k)
	check(bad == 0, "camera never behind rock (%d bad, shortest %.2f m)" % [bad, worst])
	player.global_position = world.PLAYER_SPAWN
	player.view.pitch = -0.12
	await ticks(20)

func _walk_and_drink() -> void:
	var from := player.global_position
	key(KEY_SPACE, true)
	await ticks(10)
	key(KEY_SPACE, false)
	check(player.global_position.y > from.y + 0.4, "jumps")
	await ticks(50)
	var breath: float = player.vitals.stamina
	var shore: Vector3 = world.nearest_shore(world.CAVE_ENTRANCE)
	check(await walk_to(world.CAVE_ENTRANCE, 0.8), "walks out of the cave")
	await snap("mouth")
	var t := Time.get_ticks_msec()
	key(KEY_SHIFT, true)
	player.view.yaw = PI
	key(KEY_W, true)
	await ticks(50)
	check(player._sprinting and player.vitals.stamina < breath, "sprint uses breath, %.1f m/s" % player.get_real_velocity().length())
	await snap("sprint")
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	check(await walk_to(shore, 0.8), "reaches the river %s" % shore)
	var into := Vector3(shore.x, 0, world.gen.river_z(shore.x))
	look_at_point(into)
	player.vitals.water = 30.0
	await ticks(12)
	check(player.current_prompt == "Napít se z řeky", "drink prompt: '%s'" % player.current_prompt)
	await tap(KEY_E)
	await ticks(50)
	await snap("drink")
	await ticks(100)
	check(player.vitals.water > 60.0, "drank: %.0f" % player.vitals.water)
	check(player.is_on_floor() and not player.swimming, "standing at the bank")

func _collect_and_craft() -> void:
	check(await gather("deadwood", "klacek", 6), "sticks: %d" % player.inventory.count("klacek"))
	check(await gather("flint", "pazourek", 4), "flint: %d" % player.inventory.count("pazourek"))
	check(await gather("rock", "kamen", 1), "stone: %d" % player.inventory.count("kamen"))
	player.vitals.water = 100.0
	check(await gather("reed", "vlakno", 6), "bast: %d" % player.inventory.count("vlakno"))
	await tap(KEY_TAB)
	await ticks(20)
	check(Game.hud.is_menu_open() and Game.state == "menu", "bag opens")
	for id in ["klin", "sekera", "ostep"]:
		Game.hud._screen._craft(id)
	await ticks(5)
	await tap(KEY_TAB)
	await ticks(20)
	check(player.hotbar == ["klin", "sekera", "ostep", "", "", ""], "hotbar %s" % [player.hotbar])
	await tap(KEY_2)
	check(player.equipped == "sekera", "key 2 takes the axe")

func _chop() -> void:
	player.inventory.remove("kamen", player.inventory.count("kamen"))
	var tree: Node3D = world.nearest_resource("tree", player.global_position, 200.0)
	check(await walk_to(tree.global_position, 1.5), "reaches a tree")
	look_at_point(tree.global_position)
	await ticks(10)
	mouse(MOUSE_BUTTON_LEFT, true)
	await ticks(28)
	await snap("chop")
	await ticks(400)
	mouse(MOUSE_BUTTON_LEFT, false)
	check(tree.is_depleted(), "holding the button fells the tree")
	check(player.inventory.count("drevo") == 3, "wood: %d" % player.inventory.count("drevo"))
	check(int(player.inventory.wear.get("sekera", 0)) == 85, "axe wear %s" % [player.inventory.wear])
	await snap("felled")

func _throwing() -> void:
	player.global_position = world.ground_point(6, -27)
	await ticks(20)
	await tap(KEY_3)
	check(player.equipped == "ostep", "spear in hand")
	var d := Dummy.new()
	add_child(d)
	d.global_position = world.ground_point(6, -17)
	d.look_at(d.global_position + Vector3.RIGHT)
	look_at_point(d.global_position)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(40)
	check(player.aiming, "aims")
	player.view.camera.look_at(d.global_position + Vector3.UP * 0.5)
	var to: Vector3 = d.global_position + Vector3.UP * 0.5 - player.view.camera.global_position
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await ticks(10)
	await snap("aim")
	await click()
	for i in 40:
		if player.inventory.count("ostep") == 0:
			break
		await get_tree().physics_frame
	check(player.inventory.count("ostep") == 0, "spear left the bag")
	await ticks(4)
	await snap("flight")
	await ticks(40)
	mouse(MOUSE_BUTTON_RIGHT, false)
	check(d.taken.size() == 1 and d.taken[0] == 50.0, "thrown spear hits at 10 m: %s" % [d.taken])
	await ticks(200)
	var spear := _find_loose(Projectile)
	check(spear != null and spear.state == spear.REST and spear.uses == 49, "spear works loose and lies on the ground")
	d.queue_free()
	await ticks(5)
	await walk_to(spear.global_position, 1.0)
	look_at_point(spear.global_position)
	await ticks(10)
	await snap("spear_ground")
	check(player.current_prompt == "Zvednout: Oštěp", "prompt '%s'" % player.current_prompt)
	await tap(KEY_E)
	check(player.inventory.count("ostep") == 1 and player.equipped == "ostep" and int(player.inventory.wear["ostep"]) == 49, "picked up, in hand, wear kept")
	await ticks(80)
	player.global_position = world.ground_point(6, -28)
	await ticks(20)
	await _throw_at(world.ground_point(6, -18))
	spear = _find_loose(Projectile)
	check(spear != null and spear.state == spear.STUCK, "sticks in the ground: %s" % [spear.save_state()])
	if spear:
		look_at_point(spear.global_position)
		await snap("stuck")
		await walk_to(spear.global_position, 1.2)
		look_at_point(spear.global_position)
		await ticks(10)
		await tap(KEY_E)
		await ticks(80)
	var bank: Vector3 = world.nearest_shore(Vector3(-20, 0, -8))
	player.global_position = bank + Vector3.UP * 0.2
	await ticks(20)
	await _throw_at(Vector3(bank.x, -1.0, world.gen.river_z(bank.x)))
	spear = _find_loose(Projectile)
	check(spear != null and spear.state == spear.FLOAT, "floats in deep water: %s, state %d, depth %.2f, from %s" % [spear.save_state(), spear.state, world.water_depth(spear.global_position.x, spear.global_position.z), bank])
	await ticks(1500)
	check(spear.state == spear.REST and world.water_depth(spear.global_position.x, spear.global_position.z) < 0.5, "drifts to the bank")
	player.global_position = spear.global_position + Vector3(0.6, 0.3, 0)
	await ticks(20)
	look_at_point(spear.global_position)
	await ticks(10)
	await tap(KEY_E)
	check(player.inventory.has("ostep"), "fished out of the river, prompt was '%s'" % player.current_prompt)
	await ticks(80)

func _throw_at(p: Vector3) -> void:
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(40)
	var to: Vector3 = p - player.view.camera.global_position
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = atan2(to.y, Vector2(to.x, to.z).length())
	await ticks(5)
	await click()
	await ticks(150)
	mouse(MOUSE_BUTTON_RIGHT, false)

func _find_loose(script: Script) -> Node3D:
	for n in get_tree().get_nodes_in_group("loose"):
		if n.get_script() == script and not n.is_queued_for_deletion():
			return n
	return null

func _melee() -> void:
	player.global_position = world.ground_point(6, -27)
	player.view.yaw = PI
	player.view.pitch = -0.1
	player.vitals.stamina = 100.0
	await ticks(30)
	var d := Dummy.new()
	add_child(d)
	d.global_position = world.ground_point(6.3, -24.8)
	var behind := Dummy.new()
	add_child(behind)
	behind.global_position = world.ground_point(6, -28.8)
	player.equip("ostep")
	await click()
	await ticks(60)
	check(d.taken.size() == 1 and d.taken[0] == 34.0, "stab: %s" % [d.taken])
	player.equip("")
	await click()
	await ticks(60)
	check(d.taken.size() == 2 and d.taken[1] == 6.0, "fist: %s" % [d.taken])
	check(behind.taken.is_empty(), "nothing behind the back is hit")
	var hp: float = player.vitals.health
	player.take_damage(15.0, d)
	await ticks(3)
	check(is_equal_approx(player.vitals.health, hp - 15.0) or absf(player.vitals.health - hp + 15.0) < 0.2, "takes damage")
	check(player.vitals.last_cause == "vlk", "remembers the wolf")
	d.queue_free()
	behind.queue_free()
	await ticks(40)

func _fishing() -> void:
	var bank: Vector3 = world.nearest_shore(Vector3(-20, 0, -8))
	player.global_position = bank + Vector3.UP * 0.2
	await ticks(20)
	look_at_point(Vector3(bank.x, 0, world.gen.river_z(bank.x)))
	player.inventory.add("harpuna", 1)
	player.equip("harpuna")
	for i in 12:
		if player.inventory.has("ryba"):
			break
		player.vitals.stamina = 100.0
		var f := Fish.new()
		add_child(f)
		f.global_position = player.global_position + player.view.flat_forward() * 2.4 + Vector3.DOWN * 0.4
		await click()
		await ticks(16)
		if i == 0:
			await snap("fishing")
		await ticks(40)
		if is_instance_valid(f):
			f.queue_free()
	check(player.inventory.count("ryba") == 1 and int(Game.stats["fish"]) == 1, "speared a fish")
	check(player.inventory.wear.has("harpuna"), "harpoon wears")

func _bag() -> void:
	player.global_position = world.ground_point(6, -27)
	await ticks(20)
	var had: int = player.inventory.count("drevo")
	player.drop("drevo", had)
	var b := _find_loose(Bundle)
	check(b != null and player.inventory.count("drevo") == 0, "drop makes a bundle")
	player.drop("ryba", 1)
	await ticks(5)
	look_at_point(b.global_position)
	await ticks(10)
	await snap("bundle")
	check(b.items == {"drevo": had, "ryba": 1}, "bundles join: %s" % [b.items])
	var room := int((player.inventory.max_weight() - player.inventory.weight()) / 1.5)
	player.inventory.add("kamen", room)
	var before: float = player.inventory.count("drevo") + b.items["drevo"]
	await tap(KEY_E)
	check(player.inventory.count("drevo") + int(b.items.get("drevo", 0)) == before, "nothing lost when it does not fit, left %s" % [b.items])
	player.inventory.remove("kamen", player.inventory.count("kamen"))
	await ticks(75)
	await tap(KEY_E)
	await ticks(5)
	check(player.inventory.count("drevo") == had and _find_loose(Bundle) == null, "picked up the rest")
	player.give({"kamen": 100}, player.global_position)
	var left: int = _find_loose(Bundle).items["kamen"]
	check(left + player.inventory.count("kamen") == 100, "give leaves %d stones on the ground" % left)
	_find_loose(Bundle).queue_free()
	player.inventory.remove("kamen", player.inventory.count("kamen"))

func _body() -> void:
	player.inventory.add("maso_pecene", 1)
	player.inventory.add("maso", 1)
	player.vitals.food = 40.0
	await tap(KEY_Q)
	check(player.vitals.food > 75.0 and not player.inventory.has("maso_pecene"), "Q eats the cooked meat")
	await ticks(35)
	await snap("eat")
	await ticks(100)
	await tap(KEY_Q)
	check(player.inventory.has("maso"), "raw meat is refused")
	player.inventory.add("plast", 1)
	await ticks(5)
	check(player.vitals.insulation == 10.0 and player.is_wearing_cloak(), "cloak goes on")
	player.view.yaw = PI * 0.8
	await ticks(20)
	await snap("cloak")
	player.wear("")
	check(player.vitals.insulation == 0.0, "cloak comes off")
	player.wear("plast")
	player.drop("plast", 1)
	check(player.vitals.insulation == 0.0 and not player.is_wearing_cloak(), "dropped cloak does not warm")
	var hp: float = player.vitals.health
	player.global_position = world.ground_point(6, -27) + Vector3.UP * 3.0
	await ticks(60)
	check(absf(player.vitals.health - hp) < 1.5, "3 m fall is safe")
	hp = player.vitals.health
	player.global_position = world.ground_point(6, -27) + Vector3.UP * 7.0
	await ticks(80)
	check(player.vitals.health < hp - 15.0, "7 m fall hurts: %.0f" % (hp - player.vitals.health))
	player.vitals.health = 100.0
	await _swim()

func _swim() -> void:
	var bank: Vector3 = world.nearest_shore(Vector3(-20, 0, -14))
	player.global_position = bank + Vector3.UP * 0.2
	player.inventory.add("pochoden", 1)
	player.light_torch()
	await ticks(20)
	check(player.is_torch_lit(), "torch lit")
	player.vitals.stamina = 100.0
	player.vitals.warmth = 100.0
	var wade := 0.0
	var path_z: float = world.gen.river_z(bank.x)
	look_at_point(Vector3(bank.x, 0, path_z))
	key(KEY_W, true)
	var side := signf(path_z - bank.z)
	for i in 600:
		await get_tree().physics_frame
		if player._submerged > 0.6 and player._submerged < 0.8 and wade == 0.0:
			wade = player.get_real_velocity().length()
		if (player.global_position.z - path_z) * side > 0.0:
			break
	check(player.swimming, "swims in the middle, water %.2f, wading %.1f m/s" % [player._submerged, wade])
	check(not player.is_torch_lit() and player.wet, "torch out, soaked")
	await snap("swim")
	player.view.pitch = 0.5
	await ticks(15)
	await snap("swim_low")
	player.view.pitch = -0.2
	for i in 900:
		await get_tree().physics_frame
		if not player.swimming and player._submerged < 0.1:
			break
	key(KEY_W, false)
	check(not player.swimming and player._submerged < 0.15, "climbs out on the other bank, breath %.0f warmth %.0f" % [player.vitals.stamina, player.vitals.warmth])
	player.global_position = Vector3(bank.x, -1.3, path_z)
	player.vitals.stamina = 3.0
	player.vitals.health = 100.0
	await ticks(180)
	check(player.vitals.health < 95.0, "exhausted swimmer drowns: %.0f" % player.vitals.health)
	player.global_position = world.PLAYER_SPAWN
	player.vitals.health = 100.0
	await ticks(30)

func _night() -> void:
	Game.hour = 22.0
	Game.fire.fuel = 600.0
	player.global_position = world.FIRE_POS + Vector3(2.2, 0.2, 0.6)
	player.light_torch()
	player.view.yaw = 2.4
	await ticks(60)
	await snap("night_torch")
	var left: float = player.torch_left
	await ticks(60)
	check(player.torch_left < left - 0.8, "torch burns")
	player.vitals.food = 80.0
	Game.hud.start_sleep()
	check(player.sleeping, "sleeps: " + Game.hud.sleep_blocker())
	await ticks(90)
	Game.hud._screen.visible = false
	await snap("sleep")
	Game.hud._screen.visible = true
	for i in 60 * 40:
		if not player.sleeping:
			break
		await get_tree().physics_frame
	check(not player.sleeping and absf(Game.hour - 6.0) < 0.5, "wakes at %.1f" % Game.hour)
	check(player.vitals.food > 70.0 and player.vitals.food < 76.0, "needs run slower asleep: %.1f" % player.vitals.food)
	player.torch_left = 0.5
	player.light_torch()
	await ticks(45)
	check(not player.inventory.has("pochoden") and not player.is_torch_lit(), "torch burns out")
	Game.fire.extinguish()
	player.inventory.add("klacek", 2)
	player.inventory.add("vlakno", 3)
	look_at_point(world.FIRE_POS)
	await ticks(30)
	key(KEY_E, true)
	await ticks(200)
	await snap("relight")
	check(player.hold_progress > 0.4, "rubs the fire, '%s'" % player.current_prompt)
	await ticks(190)
	key(KEY_E, false)
	check(Game.fire.is_lit(), "fire is lit again")

func _saving() -> void:
	player.equip("ostep")
	player.drop("klacek", 1)
	var where := player.global_position
	var data: Dictionary = JSON.parse_string(JSON.stringify(player.save_data()))
	player.inventory.load_data({})
	player.vitals.food = 1.0
	player.global_position = world.ground_point(20, -25)
	await ticks(5)
	player.load_data(data)
	await ticks(5)
	check(flat(where) < 0.2 and player.equipped == "ostep" and player.vitals.food > 60.0, "save and load")
	check(get_tree().get_nodes_in_group("loose").filter(func(n: Node) -> bool: return not n.is_queued_for_deletion()).size() == data["loose"].size(), "loose things restored: %d" % data["loose"].size())

func _death() -> void:
	player.take_damage(500.0, null)
	await ticks(70)
	check(player.is_dead() and Game.state == "playing", "falls first")
	await snap("death")
	await ticks(80)
	check(Game.state == "dead", "then the game ends")
	await ticks(30)
