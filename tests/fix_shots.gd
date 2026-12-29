extends "res://tests/playtest_shots.gd"
## The views of the visual findings: godot --always-on-top --path . -s tests/fix_shots.gd -- size=1600x900 out=new [only=cave,night]

var out := "new"
var only := ""

func shot(id: String) -> void:
	await wait(0.05)
	RenderingServer.force_draw(false)
	var img := root.get_texture().get_image()
	img.save_png("res://shots/fx/%s_%s.png" % [id, out])
	var sum := 0.0
	var count := 0
	for y in range(img.get_height() / 4, img.get_height() * 3 / 4, 6):
		for x in range(img.get_width() / 4, img.get_width() * 3 / 4, 6):
			sum += img.get_pixel(x, y).get_luminance()
			count += 1
	print("shot %s luminance %.1f prims %.2fM draws %d" % [id, 255.0 * sum / count, Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)])

func look(yaw: float, pitch := -0.12) -> void:
	player.view.yaw = yaw
	player.view.pitch = pitch

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots/fx"))
	for a in OS.get_cmdline_user_args():
		if a.begins_with("out="):
			out = a.substr(4)
		elif a.begins_with("only="):
			only = a.substr(5)
	game.animals.auto_spawn = false
	for a in game.animals.living.duplicate():
		game.animals.living.erase(a)
		a.queue_free()
	await wait(2.0)
	for part_ in ["cave", "river", "forest", "night", "autumn", "winter"]:
		if only == "" or part_ in only.split(","):
			await call("_" + part_)

func _cave() -> void:
	await shot("cave_start")
	look(0.0)
	await wait(1.0)
	await shot("cave_back")
	player.global_position = world.ground_point(0.0, -44.0) + Vector3.UP * 0.1
	look(2.6)
	await wait(0.8)
	await shot("cave_mouth")
	put(9, -26)
	look(0.5)
	await wait(0.8)
	await shot("cave_outside")

func _river() -> void:
	var shore: Vector3 = world.nearest_shore(Vector3(10, 0, 0))
	var reed: Node3D = world.nearest_resource("reed", shore, 60.0)
	put(reed.position.x + 0.6, reed.position.z + 0.6)
	look(2.6)
	await wait(0.8)
	await shot("river_reeds")

func _forest() -> void:
	game.hour = 12.0
	var trees: Array = world.by_kind["tree"].filter(func(t): return t.species == "spruce")
	trees.sort_custom(func(a, b): return a.position.distance_to(Vector3(-46, 0, 65)) < b.position.distance_to(Vector3(-46, 0, 65)))
	for i in 2:
		var t: Vector3 = trees[i].position
		put(t.x + 1.0, t.z)
		look(PI * 0.5, -0.5)
		await wait(0.9)
		await shot("forest_spruce%d" % i)
	put(20, 60)
	look(2.2, 0.1)
	await wait(0.8)
	await shot("forest_edge")
	put(40, -10)
	look(2.6)
	await wait(0.8)
	await shot("forest_meadow")

func _night() -> void:
	player.inventory.load_data({"items": {"sekera": 1, "plast": 1, "pochoden": 1}})
	player.equip("sekera")
	game.day = 4
	game.hour = 22.5
	put(40, 60)
	look(0.0, -0.2)
	for k in 2:
		var w: Node3D = game.animals.spawn("vlk", world.ground_point(39 + k * 3.0, 55.5))
		w.brain.think_off = true
	await wait(1.4)
	await shot("night_open")
	game.hour = 0.5
	await wait(0.5)
	await shot("night_midnight")
	player.equip("pochoden")
	player.light_torch()
	await wait(1.0)
	await shot("night_torch")
	player.equip("sekera")
	for a in game.animals.living.duplicate():
		game.animals.living.erase(a)
		a.queue_free()
	put(-30, 40)
	game.hour = 22.5
	look(0.9)
	await wait(1.2)
	await shot("night_forest")
	player.global_position = game.fire.global_position + Vector3(0.5, 0.2, 5)
	aim(game.fire.global_position + Vector3.UP)
	await wait(1.5)
	await shot("night_cave")

func _autumn() -> void:
	game.day = 5
	game.hour = 13.0
	put(20, 60)
	look(2.2, 0.15)
	await wait(1.4)
	await shot("autumn_edge")

func _winter() -> void:
	game.day = 9
	game.hour = 11.0
	put(47, -2)
	look(2.75, 0.0)
	await wait(1.6)
	await shot("winter_birch")
	put(20, 60)
	look(2.2, 0.15)
	await wait(0.9)
	await shot("winter_edge")
