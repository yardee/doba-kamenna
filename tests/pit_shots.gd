extends "res://tests/playtest_shots.gd"
## Pit pictures: only=a|b
func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/pit"))
	var part_ := "a"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("part="): part_ = a.substr(5)
	game.animals.auto_spawn = false
	for a in game.animals.living.duplicate():
		game.animals.living.erase(a)
		a.queue_free()
	for m in game.tribe.members: m.set_physics_process(false)
	await wait(1.5)
	game.hour = 11.0
	await call("_p" + part_)

func snap(id: String) -> void:
	await wait(0.05)
	RenderingServer.force_draw(false)
	root.get_texture().get_image().save_png("res://shots/pit/%s.png" % id)
	print("shot ", id, " ", player.current_prompt)

func site() -> Vector3:
	for r in 60:
		for k in 16:
			var at := Vector2(-52, 44) + Vector2.from_angle(k * TAU / 16.0) * r
			var c := Vector2i(roundi(at.x), roundi(at.y))
			if world.pits.refusal(c) == "":
				return Vector3(c.x, 0, c.y)
	return Vector3.ZERO

func view_at(c: Vector3, off: Vector3, up := 0.0) -> void:
	put(c.x + off.x, c.z + off.z)
	for i in 5:
		aim(world.ground_point(c.x, c.z) + Vector3.UP * up)
		await wait(0.25)

func _pa() -> void:
	var c := site()
	player.inventory.load_data({"items": {"hul": 1, "klacek": 20, "ostep": 3, "klin": 1, "sekera": 1}})
	player.equip("hul")
	await view_at(c, Vector3(3.3, 0, 0.3))
	await snap("01_spot")
	var pit: Node3D = world.pits.start(Vector2i(roundi(c.x), roundi(c.z)))
	pit.work(15.0)
	await view_at(c, Vector3(3.6, 0, 1.0), -1.0)
	await snap("02_half")
	pit.work(1000.0)
	await view_at(c, Vector3(3.2, 0, 1.0), -2.0)
	await snap("03_dug")
	pit.set_stakes(true)
	await view_at(c, Vector3(3.0, 0, 1.0), -2.2)
	await snap("04_stakes")
	pit.set_cover(true)
	await view_at(c, Vector3(4.2, 0, 1.5), -0.5)
	await snap("05_cover")
	game.day = 9
	await wait(2.0)
	await view_at(c, Vector3(4.2, 0, 1.5), -0.5)
	await snap("06_cover_snow")
	pit.collapse()
	await wait(0.8)
	await snap("07_open_snow")
	put(c.x, c.z)
	await wait(1.0)
	await snap("08_inside")

func _pb() -> void:
	var c := site()
	player.inventory.load_data({"items": {"hul": 1, "klacek": 20, "ostep": 3, "klin": 1}})
	player.equip("ostep")
	var pit: Node3D = world.pits.start(Vector2i(roundi(c.x), roundi(c.z)))
	pit.work(1000.0)
	pit.set_stakes(true)
	pit.set_cover(true)
	await view_at(c, Vector3(6.5, 0, 2.0), 0.5)
	var m: Node3D = game.animals.spawn("mamut", c + Vector3(0.5, 0, -0.5))
	await wait(0.1)
	m.fall_into(pit)
	await wait(0.35)
	await snap("10_falling")
	await wait(1.5)
	await view_at(c, Vector3(6.5, 0, 2.0), 1.0)
	await snap("11_trapped")
	await view_at(c, Vector3(-3.5, 0, 7.0), 1.0)
	await snap("12_trapped_side")
	m.take_damage(1000.0, player)
	await wait(2.5)
	await view_at(c, Vector3(3.2, 0, 1.5), 0.0)
	await snap("13_carcass")
	await tap(KEY_TAB)
	await wait(0.6)
	await snap("14_bag")
	await tap(KEY_TAB)
	game.hud.open_controls()
	await wait(0.5)
	await snap("15_controls")
