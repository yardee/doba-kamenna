extends SceneTree
## The real game with everybody in it: hunting, skinning, talking, fishing, a forest run, wolves and death.
## godot --headless --fixed-fps 60 --path . -s tests/test_player_main.gd   (or windowed with: -- shots)
var game: Node
var player: Node3D
var world: Node3D
var fails := 0
var shots := false

func _initialize() -> void:
	await process_frame
	shots = OS.get_cmdline_user_args().has("shots")
	game = root.get_node("Game")
	var saved := FileAccess.get_file_as_string("user://save.json") if game.has_save() else ""
	game.message.connect(func(t: String, _k: String) -> void: print("   \"", t, "\""))
	game.new_game()
	await ticks(150)
	player = game.player
	world = game.world
	check(game.state == "playing" and player.view.camera.is_current(), "new game, own camera")
	await snap("start")
	await _talk()
	await _forest()
	await _hunt()
	await _fish()
	await _bear()
	_cost()
	await _wolves()
	if saved != "":
		FileAccess.open("user://save.json", FileAccess.WRITE).store_string(saved)
	else:
		game.delete_save()
	print("PLAYER IN GAME: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	fails += 0 if ok else 1

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = down
	Input.parse_input_event(e)

func mouse(button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = button
	e.pressed = down
	Input.parse_input_event(e)

func snap(id: String) -> void:
	if shots:
		await ticks(2)
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png("res://shots/pl_%s.png" % id)

func aim(p: Vector3) -> void:
	var to: Vector3 = p - player.view.camera.global_position
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.9)

func _talk() -> void:
	if game.tribe == null:
		return
	var m: Node3D = game.tribe.members[0]
	player.global_position = m.global_position + Vector3(1.2, 0.2, 0)
	await ticks(5)
	aim(m.global_position + Vector3.UP)
	await ticks(20)
	print("   prompt: ", player.current_prompt)
	aim(m.global_position + Vector3.UP)
	await ticks(6)
	key(KEY_E, true)
	await ticks(4)
	key(KEY_E, false)
	await ticks(20)
	check(game.state == "menu", "E opens a menu with the tribesman or what is closer")
	await snap("talk")
	game.hud.close_menus()
	await ticks(10)

func _forest() -> void:
	player.global_position = world.ground_point(-30, 40) + Vector3.UP * 0.3
	await ticks(20)
	var goal: Vector3 = world.random_land_point(Vector3(-60, 0, 80), 0, 8)
	var path: PackedVector3Array = world.find_path(player.global_position, goal)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	var i := 0
	var worst := 0.0
	var last: float = player.view._length
	for t in 420:
		if i < path.size() and Vector2(path[i].x - player.global_position.x, path[i].z - player.global_position.z).length() < 0.8:
			i += 1
		if i < path.size():
			var d: Vector3 = path[i] - player.global_position
			player.view.yaw = lerp_angle(player.view.yaw, atan2(-d.x, -d.z), 0.12)
			player.view.pitch = -0.15
		await physics_frame
		worst = maxf(worst, absf(player.view._length - last))
		last = player.view._length
		if t in [120, 260]:
			await snap("forest_%d" % t)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	print("   largest camera step per tick %.2f m" % worst)
	await ticks(20)

func _hunt() -> void:
	player.inventory.add("ostep", 3)
	player.inventory.add("klin", 1)
	player.equip("ostep")
	player.global_position = world.ground_point(6, -28) + Vector3.UP * 0.2
	player.view.yaw = PI
	await ticks(20)
	var deer: Node3D = game.animals.spawn("jelen", world.ground_point(6, -16))
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(30)
	for k in 6:
		if deer.is_dead() or not player.inventory.has("ostep"):
			break
		player.vitals.stamina = 100.0
		var d: float = player.global_position.distance_to(deer.global_position)
		var lead: Vector3 = deer.velocity * (0.36 + d / 26.0)
		aim(deer.global_position + lead + Vector3.UP * (0.9 + maxf(0.0, d - 12.0) * 0.12))
		await ticks(2)
		mouse(MOUSE_BUTTON_LEFT, true)
		await ticks(4)
		mouse(MOUSE_BUTTON_LEFT, false)
		await ticks(16)
		if k == 0:
			await snap("throw")
		await ticks(70)
	mouse(MOUSE_BUTTON_RIGHT, false)
	print("   deer hp %.0f, dead %s, spears left %d, loose %d" % [deer.hp, deer.is_dead(), player.inventory.count("ostep"), get_nodes_in_group("loose").size()])
	if not deer.is_dead():
		deer.take_damage(1000.0, player)
	await ticks(150)
	player.global_position = deer.global_position + Vector3(1.4, 0.4, 0)
	await ticks(20)
	for i in 4:
		aim(deer.global_position + Vector3.UP * 0.3)
		await ticks(8)
	if not player.current_prompt.begins_with("Stáhnout"):
		print("   deer at %s, me %s, own prompt '%s', loot %s, radius %.1f, water %.2f, in group %s" % [deer.global_position, player.global_position, deer.get_prompt(player), deer.loot, deer.interact_radius(), world.water_depth(deer.global_position.x, deer.global_position.z), deer.is_in_group("interactable")])
	check(player.current_prompt.begins_with("Stáhnout"), "carcass prompt: " + player.current_prompt)
	key(KEY_E, true)
	await ticks(60)
	await snap("skin")
	await ticks(200)
	key(KEY_E, false)
	check(player.inventory.has("maso") and player.inventory.has("kuze"), "skinned: %s" % [player.inventory.items])
	for n in get_nodes_in_group("loose"):
		n.interact(player)
	check(player.inventory.count("ostep") == 3, "all spears back: %d" % player.inventory.count("ostep"))

func _fish() -> void:
	player.inventory.load_data({"items": {"harpuna": 1}})
	player.equip("harpuna")
	var before := int(game.stats["fish"])
	var stabs := 0
	for k in 40:
		if player.inventory.has("ryba"):
			break
		var best: Node3D
		for f: Node3D in get_nodes_in_group("fish"):
			if f.is_available() and world.water_depth(f.global_position.x, f.global_position.z) < 1.0:
				best = f
				break
		if best == null:
			await ticks(60)
			continue
		var bank: Vector3 = world.nearest_shore(best.global_position)
		player.global_position = best.global_position + (bank - best.global_position).limit_length(2.2)
		player.global_position.y = world.height_at(player.global_position.x, player.global_position.z) + 0.1
		player.velocity = Vector3.ZERO
		aim(best.global_position)
		await ticks(8)
		aim(best.global_position)
		player.vitals.stamina = 100.0
		player.vitals.health = 100.0
		stabs += 1
		mouse(MOUSE_BUTTON_LEFT, true)
		await ticks(4)
		mouse(MOUSE_BUTTON_LEFT, false)
		await ticks(18)
		if k == 0:
			await snap("fish_real")
		await ticks(50)
	check(player.inventory.has("ryba") and int(game.stats["fish"]) == before + 1, "real fish after %d stabs, counted once (%s)" % [stabs, game.stats["fish"]])

func _bear() -> void:
	player.global_position = world.ground_point(6, -24) + Vector3.UP * 0.2
	player.vitals.health = 100.0
	await ticks(10)
	var bear: Node3D = game.animals.spawn("medved", world.ground_point(6, -20))
	bear.take_damage(5.0, player)
	var t := 0
	while t < 900 and player.vitals.health > 98.0:
		t += 1
		await physics_frame
	check(player.vitals.last_cause == "medved" and player.vitals.health < 90.0, "a wounded bear hurts: health %.0f after %d ticks" % [player.vitals.health, t])
	await ticks(3)
	await snap("bear")
	bear.take_damage(5000.0, player)
	player.vitals.health = 100.0

func _cost() -> void:
	var t := Time.get_ticks_usec()
	for i in 200:
		player._scan = 0.0
		player._update_target(0.01)
	var scan := (Time.get_ticks_usec() - t) / 200.0
	t = Time.get_ticks_usec()
	for i in 200:
		player.view.update(0.016, player.global_position, false, false, 0.0, 0.0)
	print("   cost: target scan %.0f us (12x a second), camera %.0f us per frame" % [scan, (Time.get_ticks_usec() - t) / 200.0])

func _wolves() -> void:
	player.global_position = world.ground_point(40, 60) + Vector3.UP * 0.3
	player.vitals.health = 100.0
	player.inventory.load_data({"items": {"sekera": 1, "plast": 1}})
	player.equip("sekera")
	game.day = 4
	game.hour = 23.0
	await ticks(20)
	player.view.yaw = 0.0
	for k in 3:
		game.animals.spawn("vlk", world.ground_point(36 + k * 4.0, 50))
	var seen := false
	for t in 60 * 90:
		if player.is_dead():
			break
		var w: Node3D = game.animals.nearest(player.global_position, 12.0, ["vlk"] as Array[String])
		if w and t % 40 == 0:
			player.view.yaw = lerp_angle(player.view.yaw, atan2(player.global_position.x - w.global_position.x, player.global_position.z - w.global_position.z), 0.9)
			if w.global_position.distance_to(player.global_position) < 2.8:
				mouse(MOUSE_BUTTON_LEFT, true)
		elif t % 40 == 5:
			mouse(MOUSE_BUTTON_LEFT, false)
			if w and not seen and w.global_position.distance_to(player.global_position) < 4.0:
				seen = true
				await snap("wolves")
		await physics_frame
	print("   after the wolves: health %.0f, cause '%s', killed %s" % [player.vitals.health, player.vitals.last_cause, game.stats["killed"]])
	if not player.is_dead():
		player.take_damage(500.0, game.animals.spawn("vlk", player.global_position + Vector3(2, 0, 0)))
	await ticks(260)
	check(game.state == "dead" and player.vitals.last_cause == "vlk", "killed by a wolf")
	await snap("wolf_death")
