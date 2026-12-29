extends "res://tests/playtest_perf.gd"
## Screenshots of the real game through the day, the seasons and all menus. godot --always-on-top --path . -s tests/playtest_shots.gd -- size=1600x900 [part=a|b|c]

var n := 0
var part := "a"

func snap(id: String) -> void:
	await wait(0.05)
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("res://shots/pt/%s.png" % id)
	print("shot %s  day %d %.1f h  at %s  cam %s len %.2f prompt '%s' fuel %.0f" % [id, game.day, game.hour, player.global_position.snapped(Vector3.ONE * 0.1) if is_instance_valid(player) else "-", player.view.camera.global_position.snapped(Vector3.ONE * 0.1), player.view._length, player.current_prompt, game.fire.fuel])

func aim(p: Vector3) -> void:
	var to: Vector3 = p - player.view.camera.global_position
	player.view.yaw = atan2(-to.x, -to.z)
	player.view.pitch = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -1.1, 0.9)

func tap(code: Key, s := 0.08) -> void:
	key(code, true)
	await wait(s)
	key(code, false)

func click(s := 0.1) -> void:
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait(s)
	mouse(MOUSE_BUTTON_LEFT, false)

func _run() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="):
			part = a.substr(5)
	await wait(2.5)
	await call("_part_" + part)

func _part_a() -> void:
	await snap("a01_start")
	player.view.yaw = 0.0
	await wait(1.5)
	await snap("a02_cave_deep")
	await walk(world.ground_point(0, -30), 7, false)
	await snap("a03_leaving")
	await walk(world.ground_point(4, -4), 7)
	aim(world.ground_point(2, -30) + Vector3.UP * 4)
	await wait(0.6)
	await snap("a04_cave_from_river")
	var shore: Vector3 = world.nearest_shore(Vector3(10, 0, 0))
	put(shore.x, shore.z)
	aim(Vector3(20, -0.5, 6))
	await wait(1.0)
	await snap("a05_river_morning")
	key(KEY_W, true)
	await wait(2.5)
	await snap("a06_wading")
	await wait(2.5)
	await snap("a07_swim")
	key(KEY_W, false)
	put(40, -10)
	game.hour = 12.0
	player.view.yaw = 2.6
	await wait(1.0)
	await snap("a08_meadow_noon")
	await walk(world.ground_point(60, 20), 3)
	await snap("a09_meadow_run")
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 3, "harpuna": 1, "pochoden": 1, "bobule": 8, "maso": 2, "kuze": 2, "klacek": 5}})
	put(-30, 40)
	player.equip("sekera")
	await walk(Vector3(-60, 0, 80), 4)
	await snap("a10_forest")
	var tree: Node3D = world.nearest_resource("tree", player.global_position, 60)
	player.global_position = world.ground_point(tree.global_position.x + 1.2, tree.global_position.z) + Vector3.UP * 0.1
	aim(tree.global_position + Vector3.UP)
	await wait(0.5)
	aim(tree.global_position + Vector3.UP)
	await click()
	await wait(0.25)
	await snap("a11_chop")
	for i in 12:
		await click()
		await wait(0.65)
		if tree.is_depleted():
			break
	await wait(0.5)
	await snap("a12_felling")
	for k in ["bush", "flint", "rock", "reed", "deadwood"]:
		var r: Node3D = world.nearest_resource(k, player.global_position, 200)
		player.global_position = world.ground_point(r.global_position.x + 1.3, r.global_position.z + 0.3) + Vector3.UP * 0.1
		await wait(0.3)
		aim(r.global_position + Vector3.UP * 0.3)
		await wait(0.2)
		aim(r.global_position + Vector3.UP * 0.3)
		await wait(0.3)
		await snap("a13_" + k)

func _part_b() -> void:
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 3, "harpuna": 1, "pochoden": 1, "bobule": 8, "maso": 2, "ryba": 1, "kuze": 2, "klacek": 5, "vlakno": 4, "plast": 1}})
	await tap(KEY_TAB)
	await wait(0.6)
	await snap("b01_bag")
	await tap(KEY_TAB)
	await wait(0.3)
	game.hud.open_fire(game.fire)
	await wait(0.6)
	await snap("b02_fire_menu")
	game.hud.close_menus()
	game.hud.open_stash()
	await wait(0.6)
	await snap("b03_stash")
	game.hud.close_menus()
	game.hud.open_tribesman(game.tribe.members[1])
	await wait(0.6)
	await snap("b04_tribesman")
	game.hud.close_menus()
	await tap(KEY_ESCAPE)
	await wait(0.6)
	await snap("b05_pause")
	game.hud.open_controls()
	await wait(0.4)
	await snap("b06_controls")
	await tap(KEY_ESCAPE)
	await wait(0.2)
	await tap(KEY_ESCAPE)
	await wait(0.3)
	put(40, -10)
	game.hour = 19.6
	player.view.yaw = 1.4
	await wait(1.2)
	await snap("b07_dusk")
	put(-20, 30)
	game.hour = 23.0
	player.view.yaw = 0.3
	await wait(1.5)
	await snap("b08_night_dark")
	player.equip("pochoden")
	player.light_torch()
	await wait(1.0)
	await snap("b09_night_torch")
	put(2, -30)
	aim(game.fire.global_position + Vector3.UP * 2)
	await wait(1.0)
	await snap("b10_night_mouth")
	player.global_position = game.fire.global_position + Vector3(0.5, 0.2, 5)
	aim(game.fire.global_position + Vector3.UP)
	await wait(4.0)
	await snap("b11_night_tribe")
	game.hud.start_sleep()
	await wait(2.5)
	await snap("b12_sleep")
	game.hud.wake("")
	put(20, 60)
	game.hour = 13.0
	player.equip("ostep")
	for v in [["zajic", 5], ["jelen", 7], ["divocak", 6], ["medved", 7], ["lev", 7], ["mamut", 12]]:
		player.view.yaw = PI
		player.view.pitch = -0.08
		await wait(0.2)
		var g: Vector3 = player.global_position + player.view.flat_forward() * float(v[1])
		var a: Node3D = game.animals.spawn(v[0], world.ground_point(g.x, g.z))
		await wait(0.8)
		aim(a.global_position + Vector3.UP * 0.6)
		await wait(0.12)
		await snap("b13_" + v[0])
		a.take_damage(5000, player)
		if v[0] == "jelen":
			await wait(2.5)
			var q: Vector3 = a.global_position
			player.global_position = world.ground_point(q.x + 1.4, q.z) + Vector3.UP * 0.1
			await wait(0.3)
			aim(q + Vector3.UP * 0.2)
			await wait(0.5)
			key(KEY_E, true)
			await wait(1.0)
			await snap("b14_skinning")
			key(KEY_E, false)
			put(20, 60)

func _part_c() -> void:
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 3, "harpuna": 1, "pochoden": 1, "plast": 1}})
	player.equip("sekera")
	game.day = 5
	game.hour = 15.0
	put(-40, 45)
	player.view.yaw = 0.8
	await wait(1.6)
	await snap("c01_autumn")
	game.day = 9
	game.hour = 11.0
	put(40, -10)
	player.view.yaw = 2.6
	await wait(1.6)
	await walk(world.ground_point(60, 20), 3)
	await snap("c02_winter_run")
	var shore: Vector3 = world.nearest_shore(Vector3(10, 0, 0))
	put(shore.x, shore.z)
	aim(Vector3(24, -0.3, 6))
	await wait(1.2)
	await snap("c03_winter_river")
	put(0, -28)
	aim(game.fire.global_position + Vector3.UP * 3)
	await wait(1.2)
	await snap("c04_winter_mouth")
	put(40, 60)
	game.hour = 23.0
	player.view.yaw = 0.0
	await wait(1.0)
	for k in 4:
		game.animals.spawn("vlk", world.ground_point(36 + k * 3.0, 50))
	var shots_left := 4
	for t in 60:
		var w: Node3D = game.animals.nearest(player.global_position, 20.0, ["vlk"] as Array[String])
		if w:
			player.view.yaw = atan2(player.global_position.x - w.global_position.x, player.global_position.z - w.global_position.z)
			player.view.pitch = -0.2
			if w.global_position.distance_to(player.global_position) < 2.6:
				await click()
				await wait(0.2)
				if shots_left > 0:
					await snap("c05_wolves_%d" % shots_left)
					shots_left -= 1
		await wait(0.3)
	print("killed ", game.stats["killed"])
	game.day = 15
	game.hour = 9.0
	put(40, -10)
	player.view.yaw = 2.6
	await wait(1.6)
	await snap("c06_spring")
	for a in get_nodes_in_group("animals"):
		if not a.is_dead():
			a.take_damage(5000, player)
	var f: Node3D
	for x: Node3D in get_nodes_in_group("fish"):
		if world.water_depth(x.global_position.x, x.global_position.z) < 1.1:
			f = x
			break
	if f:
		player.equip("harpuna")
		var bank: Vector3 = world.nearest_shore(f.global_position)
		player.global_position = bank + Vector3.UP * 0.2
		await wait(0.3)
		aim(f.global_position)
		await wait(0.3)
		await click()
		await wait(0.2)
		await snap("c07_fishing")
	# camera against walls and at corners of the cave
	var k := 0
	for q in [[-3.5, -55.5, 0.7], [3.2, -56.0, 2.6], [-3.8, -47.0, -1.4], [0.8, -42.0, 0.0], [4.0, -50.0, 1.5]]:
		player.global_position = world.ground_point(q[0], q[1]) + Vector3.UP * 0.1
		player.view.yaw = q[2]
		player.view.pitch = -0.1
		await wait(0.8)
		await snap("c08_cavecam_%d" % k)
		k += 1
	player.view.pitch = 0.6
	await wait(0.5)
	await snap("c09_lookup")
	player = null
	var p: Node3D = game.player
	p.take_damage(500.0, game.animals.spawn("vlk", p.global_position + Vector3(1.5, 0, 0)))
	await wait(0.8)
	player = p
	await snap("c10_dying")
	await wait(2.5)
	await snap("c11_dead")
	game.to_title()
	await wait(4.0)
	player = game.player
	await snap("c12_title")

func _part_d() -> void:
	game.hour = 12.0
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 1}})
	player.equip("sekera")
	var trees: Array = world.by_kind["tree"].duplicate()
	trees.sort_custom(func(a, b): return a.position.distance_to(Vector3(-46, 0, 65)) < b.position.distance_to(Vector3(-46, 0, 65)))
	for i in 5:
		var tree: Node3D = trees[i]
		for ang in [0.0, 2.1]:
			if tree.is_depleted():
				break
			var o := Vector3(cos(ang), 0, sin(ang)) * 1.2
			var p: Vector3 = tree.global_position + o
			player.global_position = world.ground_point(p.x, p.z) + Vector3.UP * 0.1
			await wait(0.3)
			for k in 4:
				aim(tree.global_position + Vector3.UP)
				await wait(0.1)
			var clicks := 0
			for k in 10:
				await click()
				clicks += 1
				await wait(1.1)
				if tree.is_depleted():
					break
			print("tree %d %s ang %.1f: felled %s after %d clicks, prompt '%s', target is tree %s, len %.2f" % [i, tree.species, ang, tree.is_depleted(), clicks, player.current_prompt, player.look_target() == tree, player.view._length])
			await snap("d_tree%d_%d" % [i, int(ang)])

func _part_e() -> void:
	player.inventory.load_data({"items": {"sekera": 1, "plast": 1}})
	player.equip("sekera")
	put(40, 60)
	game.hour = 22.0
	game.day = 4
	await start("wolf_fight_real", 0.5)
	for k in 3:
		game.animals.spawn("vlk", world.ground_point(36 + k * 4.0, 50))
	var shots_left := 5
	var t0 := Time.get_ticks_msec()
	var lastlog := 0
	while Time.get_ticks_msec() - t0 < 60000 and shots_left > -8:
		if shots_left == 0 and label != "wolf_perf":
			await start("wolf_perf", 0.3)
		var w: Node3D = game.animals.nearest(player.global_position, 40.0, ["vlk"] as Array[String])
		if w:
			player.view.yaw = lerp_angle(player.view.yaw, atan2(player.global_position.x - w.global_position.x, player.global_position.z - w.global_position.z), 0.12)
			player.view.pitch = -0.2
			var d := w.global_position.distance_to(player.global_position)
			if Time.get_ticks_msec() - lastlog > 4000:
				lastlog = Time.get_ticks_msec()
				print("  t %.0f nearest wolf %.1f m" % [(lastlog - t0) / 1000.0, d])
			if d < 2.8:
				await click()
				await wait(0.15)
				if shots_left > 0:
					await snap("e_wolves_%d" % shots_left)
				shots_left -= 1
				await wait(0.8)
		await process_frame
	report()
	print("killed ", game.stats["killed"])
	await wait(2.0)
	await snap("e_after")

func _part_f() -> void:
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 3, "harpuna": 1, "pochoden": 1, "bobule": 8, "maso": 2, "ryba": 1, "kuze": 2, "klacek": 5, "vlakno": 4}})
	for z in [Vector2i(1024, 768), Vector2i(1280, 720), Vector2i(2560, 1080), Vector2i(900, 1000), Vector2i(3024, 1964)]:
		DisplayServer.window_set_size(z)
		await wait(0.8)
		var id := "f_%dx%d" % [z.x, z.y]
		await snap(id + "_play")
		game.hud.open_inventory()
		await wait(0.5)
		await snap(id + "_bag")
		game.hud.open_stash()
		await wait(0.5)
		await snap(id + "_stash")
		game.hud.close_menus()
		await wait(0.2)
