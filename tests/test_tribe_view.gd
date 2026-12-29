extends Node3D
## Pictures of the tribe at work: godot --path . --resolution 1600x900 tests/test_tribe_view.tscn -- fire sleep chop carry fish pick cook drink hunt fight dead

var main: Node3D
var cam: Camera3D

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	seed(5)
	Game.reset()
	Game.pending = "new"
	main = load("res://scenes/main.tscn").instantiate()
	main.process_mode = PROCESS_MODE_PAUSABLE
	add_child(main)
	for e: Array in [["sekera", 2], ["harpuna", 1], ["ostep", 4], ["klacek", 12], ["drevo", 6], ["maso", 5], ["maso_pecene", 4]]:
		Game.stash.add(e[0], e[1])
	cam = Camera3D.new()
	cam.fov = 55.0
	add_child(cam)
	await get_tree().process_frame
	Game.hud.hide()
	for shot in OS.get_cmdline_user_args():
		await _take(shot)
	get_tree().quit()

func _process(_d: float) -> void:
	if cam:
		cam.make_current()
	if Game.player:
		Game.player.vitals.load_data({})

func _until(cond: Callable, limit := 40.0, speed := 8.0) -> void:
	Game.time_scale = speed
	var t := 0.0
	while t < limit and not cond.call():
		await get_tree().physics_frame
		t += 1.0 / 60.0
	Game.time_scale = 1.0
	if t >= limit:
		print("  condition not met")
		for m in Game.tribe.members:
			print("  ", m.display_name, " ", m.task, m._phase, " ", m.global_position, " to ", m._path_to, " seat ", m._seat)

func _wait(s: float) -> void:
	await get_tree().create_timer(s, false).timeout

func _look(m: Node3D, offset: Vector3, h := 0.9) -> void:
	var at := m.global_position + Vector3.UP * h
	cam.global_position = at + m.global_basis * offset
	var g: float = Game.world.height_at(cam.global_position.x, cam.global_position.z)
	cam.global_position.y = maxf(cam.global_position.y, g + 0.6)
	cam.look_at(at)

func _take(shot: String) -> void:
	var bor: Node3D = Game.tribe.members[0]
	var kel: Node3D = Game.tribe.members[3]
	var tama: Node3D = Game.tribe.members[2]
	var ura: Node3D = Game.tribe.members[1]
	Game.player.global_position = Vector3(6.5, 3.2, -44.0)
	match shot:
		"fire":
			Game.hour = 19.6
			Game.fire.fuel = 420.0
			for m in Game.tribe.members:
				m.vitals.food = 95.0
				m.vitals.water = 95.0
				m.bag.load_data({})
				m._start("rest")
			Game.stash.remove("maso", Game.stash.count("maso"))
			await _until(func() -> bool: return Game.tribe.members.all(func(m) -> bool: return m.task == "rest" and m._phase == 1), 20.0, 1.0)
			Game.hour = 21.3
			for m in Game.tribe.members:
				m._timer = 20.0
			cam.global_position = Vector3(1.4, 4.9, -45.6)
			cam.look_at(Vector3(-0.2, 3.6, -51.0))
			await _wait(2.5)
		"sleep":
			Game.hour = 22.5
			await _until(func() -> bool: return Game.tribe.members.all(func(m) -> bool: return m.task == "sleep" and m._phase == 1), 20.0)
			cam.global_position = Vector3(1.0, 5.2, -52.6)
			cam.look_at(Vector3(-3.6, 3.0, -56.6))
			await _wait(2.5)
		"chop":
			Game.hour = 9.0
			bor.set_job("drevo")
			await _until(func() -> bool: return bor.task == "gather" and bor._phase == 2 and bor._kind == "tree")
			await _wait(1.0)
			_look(bor, Vector3(3.0, 0.8, -0.6))
			await _until(func() -> bool: return bor._swung, 3.0, 1.0)
		"carry":
			Game.hour = 10.0
			await _until(func() -> bool: return bor.task == "deliver" and bor._home_distance() > 25.0)
			await _wait(1.0)
			_look(bor, Vector3(2.2, 0.8, -2.8))
		"fish":
			Game.hour = 11.0
			kel.set_job("ryby")
			await _until(func() -> bool: return kel.task == "fish" and kel._phase == 2)
			await _wait(1.0)
			_look(kel, Vector3(3.2, 1.0, 1.6))
			await _until(func() -> bool: return kel._swung, 15.0, 1.0)
			await _wait(0.25)
		"pick":
			Game.hour = 12.0
			tama._end_task()
			tama.bag.load_data({})
			tama._begin_gather("bush")
			await _until(func() -> bool: return tama.task == "gather" and tama._phase == 2 and tama._kind == "bush")
			await _wait(0.65)
			_look(tama, Vector3(2.6, 0.7, -1.2), 0.7)
		"cook":
			Game.hour = 13.0
			ura.set_job("odpocinek")
			await _until(func() -> bool: return ura.task == "cook" and ura._phase == 2)
			await _wait(1.5)
			_look(ura, Vector3(2.4, 0.7, 1.4), 0.7)
		"drink":
			Game.hour = 13.0
			tama.vitals.water = 20.0
			await _until(func() -> bool: return tama.task == "drink" and tama._phase == 2)
			await _wait(1.0)
			_look(tama, Vector3(3.0, 0.9, -1.0), 0.7)
		"hunt":
			Game.hour = 9.0
			kel._end_task()
			kel.job = "lov"
			Game.animals.spawn("jelen", Game.world.ground_point(8, -20))
			await _until(func() -> bool: return kel.task == "hunt" and kel._phase == 3, 60.0, 1.0)
			await _wait(0.45)
			_look(kel, Vector3(2.0, 1.3, 4.5), 1.2)
		"fight":
			Game.hour = 15.0
			for m in Game.tribe.members:
				m.global_position = Game.world.ground_point(-3.0 + m.index * 1.5, -28.0)
				m._end_task()
				m.bag.load_data({"items": {"ostep": 1}})
			await _wait(0.5)
			var bear: Node3D = Game.animals.spawn("medved", Game.world.ground_point(1.0, -16.0))
			await _until(func() -> bool: return Game.tribe.members.filter(func(m) -> bool: return m._timer > 0.2 and m.task == "fight").size() >= 2, 14.0, 1.0)
			cam.global_position = bear.global_position + Vector3(4.6, 2.4, 1.0)
			cam.look_at(bear.global_position + Vector3(0, 0.8, -1.2))
		"menu":
			Game.hour = 12.0
			Game.hud.show()
			tama.global_position = Vector3(1.0, 3.0, -44.0)
			tama._start("rest")
			await _wait(0.6)
			tama.interact(Game.player)
			_look(tama, Vector3(1.0, 0.6, -3.5), 1.2)
			await _wait(0.8)
		"nap":
			Game.hour = 23.0
			await _until(func() -> bool: return ura.task == "sleep" and ura._phase == 1, 20.0)
			await _wait(2.5)
			cam.global_position = ura.global_position + Vector3(2.0, 1.9, 1.2)
			cam.look_at(ura.global_position)
		"dead":
			Game.hour = 14.0
			bor.vitals.hurt(500.0, "vlk")
			await _wait(2.5)
			_look(bor, Vector3(2.6, 1.3, 1.5), 0.2)
	get_tree().paused = true
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	get_tree().paused = false
	get_viewport().get_texture().get_image().save_png("res://shots/tribe_%s.png" % shot)
	var line := shot + ": "
	for m in Game.tribe.members:
		line += "%s=%s " % [m.display_name, m.status_text()]
	print(line)
