extends SceneTree
## Windowed performance playtest of the real game.
## godot --always-on-top --path . -s tests/playtest_perf.gd -- [size=1600x900] [settings]
var game: Node
var player: Node3D
var world: Node3D
var frames := PackedFloat32Array()
var gpu := PackedFloat32Array()
var cpu := PackedFloat32Array()
var last := 0
var label := ""
var last_pipes := [0, 0, 0, 0, 0]
var last_nodes := 0
var results := []
var hold_pos := false

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game")
	var size := Vector2i(1600, 900)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("size="):
			size = Vector2i(int(a.substr(5).split("x")[0]), int(a.substr(5).split("x")[1]))
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
	if size.x > 2000:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(size)
	DisplayServer.window_set_position(Vector2i(0, 0))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	print("window %s, texture %s, gpu %s" % [DisplayServer.window_get_size(), root.get_texture().get_size(), RenderingServer.get_video_adapter_name()])
	process_frame.connect(_on_frame)
	label = "LOAD"
	var t := Time.get_ticks_msec()
	game.new_game()
	while game.player == null or game.state != "playing":
		await process_frame
	print("load to playing: %d ms; world parts %s" % [Time.get_ticks_msec() - t, game.world.build_ms])
	player = game.player
	world = game.world
	if OS.get_cmdline_user_args().has("rounds"):
		await _rounds()
	elif OS.get_cmdline_user_args().has("sleep"):
		await _sleep()
	elif OS.get_cmdline_user_args().has("break"):
		await _break()
	elif OS.get_cmdline_user_args().has("settings"):
		await _settings()
	else:
		await _run()
	print("PLAYTEST PERF DONE")
	quit()

func pipes() -> Array:
	var o := []
	for i in [RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_CANVAS, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_MESH, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SURFACE, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_DRAW, RenderingServer.RENDERING_INFO_PIPELINE_COMPILATIONS_SPECIALIZATION]:
		o.append(RenderingServer.get_rendering_info(i))
	return o

func _on_frame() -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - last) / 1000.0
	if last > 0:
		frames.append(ms)
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid()))
		cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(root.get_viewport_rid()) + RenderingServer.get_frame_setup_time_cpu())
		var p := pipes()
		var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
		if ms > 40.0:
			print("  HITCH t=%.1fs " % ((now) / 1e6), "%-14s %6.1f ms | process %.1f physics %.1f render cpu %.1f gpu %.1f | nodes %+d | new pipelines canvas/mesh/surface/draw/spec %s" % [label, ms, Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, cpu[-1], gpu[-1], n - last_nodes, range(5).map(func(i): return p[i] - last_pipes[i])])
		last_pipes = p
		last_nodes = n
	last = now
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if player and is_instance_valid(player):
		player.vitals.health = 100.0
		player.vitals.stamina = 100.0
		player.vitals.warmth = 100.0

static func pct(a: PackedFloat32Array, p: float) -> float:
	var s := a.duplicate()
	s.sort()
	return s[clampi(int(s.size() * p), 0, s.size() - 1)]

static func avg(a: PackedFloat32Array) -> float:
	var t := 0.0
	for v in a:
		t += v
	return t / maxf(1, a.size())

func wait(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000)
	while Time.get_ticks_msec() < end:
		await process_frame

func start(l: String, warm := 1.2) -> void:
	label = l + "(warm)"
	await wait(warm)
	label = l
	frames.clear()
	gpu.clear()
	cpu.clear()

func report() -> void:
	var worst := frames.duplicate()
	worst.sort()
	var n := maxi(1, worst.size() / 100)
	var slow := 0.0
	for i in n:
		slow += worst[worst.size() - 1 - i]
	print("%-22s avg %5.0f fps (%.2f ms)  1%%low %5.0f  max %.1f ms  gpu %.2f  rcpu %.2f  proc %.2f phys %.2f  draws %d prims %.2fM" % [label, 1000.0 / avg(frames), avg(frames), 1000.0 / (slow / n), worst[-1], avg(gpu), avg(cpu), Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6])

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

func put(x: float, z: float) -> void:
	player.global_position = world.ground_point(x, z) + Vector3.UP * 0.2
	player.velocity = Vector3.ZERO

func walk(to: Vector3, secs: float, run := true) -> void:
	var path: PackedVector3Array = world.find_path(player.global_position, to)
	key(KEY_W, true)
	key(KEY_SHIFT, run)
	var i := 0
	var end := Time.get_ticks_msec() + int(secs * 1000)
	while Time.get_ticks_msec() < end and i < path.size():
		if Vector2(path[i].x - player.global_position.x, path[i].z - player.global_position.z).length() < 0.9:
			i += 1
			continue
		var d: Vector3 = path[i] - player.global_position
		player.view.yaw = lerp_angle(player.view.yaw, atan2(-d.x, -d.z), 0.05)
		player.view.pitch = -0.1
		await process_frame
	key(KEY_W, false)
	key(KEY_SHIFT, false)

func turn(secs: float) -> void:
	var end := Time.get_ticks_msec() + int(secs * 1000)
	var l := Time.get_ticks_usec()
	while Time.get_ticks_msec() < end:
		var n := Time.get_ticks_usec()
		player.view.yaw += (n - l) / 1e6 * 1.2
		l = n
		await process_frame

func _run() -> void:
	await start("cave_fire_tribe", 2.0)
	player.view.yaw = 0.0
	await turn(6.0)
	report()
	for m in [["bag", KEY_TAB]]:
		await start("menu_bag", 0.1)
		key(KEY_TAB, true)
		key(KEY_TAB, false)
		await wait(1.5)
		report()
		key(KEY_TAB, true)
		key(KEY_TAB, false)
	await start("menu_fire", 0.4)
	game.hud.open_fire(game.fire)
	await wait(1.0)
	report()
	game.hud.close_menus()
	player.inventory.load_data({"items": {"sekera": 1, "klin": 1, "ostep": 3, "pochoden": 1, "harpuna": 1}})
	put(0, -34)
	game.hour = 10.0
	await start("cave_to_river")
	await walk(world.ground_point(4, -6), 8)
	report()
	put(40, -10)
	await start("meadow")
	await walk(world.ground_point(60, 20), 8)
	report()
	put(-30, 40)
	await start("dense_forest")
	await walk(world.random_land_point(Vector3(-60, 0, 80), 0, 8), 9)
	report()
	var tree: Node3D = world.nearest_resource("tree", player.global_position, 60)
	if tree:
		player.global_position = tree.global_position + Vector3(1.1, 0.3, 0)
		player.equip("sekera")
		player.view.yaw = PI / 2
		player.view.pitch = -0.2
		await start("chop_tree", 0.5)
		for i in 14:
			mouse(MOUSE_BUTTON_LEFT, true)
			await wait(0.1)
			mouse(MOUSE_BUTTON_LEFT, false)
			await wait(0.6)
		report()
		print("   tree depleted: ", tree.is_depleted())
	var shore: Vector3 = world.nearest_shore(Vector3(10, 0, 0))
	put(shore.x, shore.z)
	player.view.yaw = PI
	await start("river")
	await turn(5.5)
	report()
	put(10, 0)
	await start("throw_spear", 0.3)
	player.equip("ostep")
	mouse(MOUSE_BUTTON_RIGHT, true)
	await wait(0.6)
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait(0.1)
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait(1.5)
	mouse(MOUSE_BUTTON_RIGHT, false)
	report()
	put(-20, 30)
	game.hour = 23.0
	player.inventory.load_data({"items": {"pochoden": 1, "sekera": 1}})
	await start("night_no_torch")
	await turn(3)
	report()
	player.global_position = game.fire.global_position + Vector3(1.5, 0.3, 0)
	player.view.yaw = PI / 2
	player.equip("pochoden")
	await wait(0.6)
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait(0.1)
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait(1.0)
	if not player.is_torch_lit():
		label = "light_torch"
		player.light_torch()
		await wait(0.6)
	print("   torch lit: ", player.is_torch_lit())
	put(-30, 40)
	await start("night_torch")
	await walk(world.random_land_point(Vector3(-60, 0, 80), 0, 8), 8)
	report()
	put(40, 60)
	player.equip("sekera")
	await start("wolf_fight", 0.3)
	for k in 4:
		game.animals.spawn("vlk", world.ground_point(36 + k * 3.0, 50))
	for t in 16:
		var w: Node3D = game.animals.nearest(player.global_position, 14.0, ["vlk"] as Array[String])
		if w:
			player.view.yaw = atan2(player.global_position.x - w.global_position.x, player.global_position.z - w.global_position.z)
		mouse(MOUSE_BUTTON_LEFT, true)
		await wait(0.1)
		mouse(MOUSE_BUTTON_LEFT, false)
		await wait(0.5)
	report()
	print("   killed ", game.stats["killed"])
	for a in get_nodes_in_group("animals"):
		if a.species == "vlk" and not a.is_dead():
			a.take_damage(1000, player)
	game.day = 9
	game.hour = 11.0
	put(40, -10)
	await start("winter_snowfall")
	await walk(world.ground_point(60, 20), 8)
	print("   snowfall %.2f" % game.sky.snowfall)
	report()
	for sp in ["zajic", "jelen", "divocak", "medved", "lev", "mamut"]:
		await start("spawn_kill_" + sp, 0.2)
		var a: Node3D = game.animals.spawn(sp, player.global_position + player.view.flat_forward() * 7.0)
		await wait(0.6)
		a.take_damage(20.0, player)
		await wait(0.5)
		a.take_damage(5000.0, player)
		await wait(1.2)
		report()
	for a in get_nodes_in_group("animals"):
		if not a.is_dead():
			a.take_damage(5000, player)
	player.global_position = game.fire.global_position + Vector3(1.8, 0.3, 0)
	game.hour = 19.0
	game.fire.fuel = 600.0
	game.fire.ignite()
	await start("sleep_x20", 0.5)
	game.hud.start_sleep()
	await wait(6.0)
	print("   sleeping ", game.hud.is_sleeping(), " scale ", game.time_scale)
	report()
	game.hud.wake("")
	await start("save", 0.2)
	game.save_game()
	await wait(0.5)
	report()

func _settings() -> void:
	await wait(3.0)
	game.hour = 10.0
	for spot in [["forest", -45, 58, 0.6], ["river", 14, -9, 2.6], ["cave", 1, -46, 0.0]]:
		put(spot[1], spot[2])
		player.view.yaw = spot[3]
		player.view.pitch = -0.1
		await wait(1.5)
		for s in [
			["msaa2 native", 1, 0, 1.0], ["msaa off native", 0, 0, 1.0], ["msaa4 native", 2, 0, 1.0], ["off+fxaa native", 0, 0, 1.0, 1],
			["msaa2 bilinear .67", 1, 0, 0.67], ["msaa2 fsr1 .77", 1, 1, 0.77], ["msaa2 fsr1 .67", 1, 1, 0.67], ["msaa2 fsr1 .59", 1, 1, 0.59],
			["fsr2 .67", 0, 2, 0.67], ["msaa2 metalfx-s .67", 1, 3, 0.67], ["msaa2 metalfx-s .59", 1, 3, 0.59], ["metalfx-t .67", 0, 4, 0.67]]:
			root.msaa_3d = s[1]
			root.scaling_3d_mode = s[2]
			root.scaling_3d_scale = s[3]
			root.screen_space_aa = s[4] if s.size() > 4 else 0
			await start("%s %s" % [spot[0], s[0]], 0.8)
			await wait(1.5)
			report()
			if spot[0] != "cave" and OS.get_cmdline_user_args().has("snap"):
				RenderingServer.force_draw(false)
				root.get_texture().get_image().save_png("res://shots/pt/set_%s.png" % label.replace(" ", "_"))
		root.scaling_3d_mode = 0
		root.scaling_3d_scale = 1.0
		root.msaa_3d = 1
		root.screen_space_aa = 0
		for f in ["ssao", "glow", "shadow", "shadow2048", "grass"]:
			var e: Environment = game.sky.env
			match f:
				"ssao": e.ssao_enabled = false
				"glow": e.glow_enabled = false
				"shadow": game.sky.sun.shadow_enabled = false
				"shadow2048": RenderingServer.directional_shadow_atlas_set_size(2048, true)
				"grass":
					for c in world.get_children():
						if String(c.name).begins_with("Cover"):
							c.visible = false
			await start("%s msaa2 no-%s" % [spot[0], f], 0.8)
			await wait(1.2)
			report()
			e.ssao_enabled = true
			e.glow_enabled = true
			game.sky.sun.shadow_enabled = true
			RenderingServer.directional_shadow_atlas_set_size(4096, true)
			for c in world.get_children():
				if String(c.name).begins_with("Cover"):
					c.visible = true

func _vis(names: Array, on: bool) -> void:
	for c in world.get_children():
		for n: String in names:
			if String(c.name).begins_with(n):
				c.visible = on

func _try(l: String, off: Callable, on: Callable) -> void:
	off.call()
	await start(l, 0.6)
	await wait(1.3)
	report()
	on.call()

func _break() -> void:
	await wait(3.0)
	game.hour = 11.0
	# torch first use, twice
	label = "torch equip 1st"
	player.inventory.load_data({"items": {"pochoden": 1, "sekera": 1, "harpuna": 1, "ostep": 1, "klin": 1}})
	for id in ["pochoden", "", "sekera", "harpuna", "ostep", "klin", "pochoden"]:
		label = "equip " + id
		player.equip(id)
		await wait(0.5)
	label = "light torch"
	player.light_torch()
	await wait(0.6)
	player.equip("")
	print("world children: ", world.get_children().map(func(c): return c.name).slice(0, 400).filter(func(n): return not String(n).begins_with("@")).slice(0, 40))
	var nop := func() -> void: pass
	var trees := func(on: bool) -> void:
		for r: Node3D in world.resources:
			r.visible = on
	player.global_position = game.fire.global_position + Vector3(0.6, 0.2, 5.0)
	for v in [["cave in", 0.0, 11.0, 1], ["cave in winter night", 0.0, 23.0, 10], ["cave out", PI, 11.0, 1]]:
		player.view.yaw = v[1]
		game.hour = v[2]
		game.day = v[3]
		game.fire.fuel = 600.0
		await _try(v[0] + " base", nop, nop)
		await _try(v[0] + " no cover", _vis.bind(["Cover"], false), _vis.bind(["Cover"], true))
		await _try(v[0] + " no resources", trees.bind(false), trees.bind(true))
		await _try(v[0] + " no cover+res", func() -> void: trees.call(false); _vis(["Cover"], false), func() -> void: trees.call(true); _vis(["Cover"], true))
	player.global_position = game.fire.global_position + Vector3(1.8, 0.3, 0)
	player.view.yaw = PI / 2
	for h in [11.0, 23.0]:
		game.hour = h
		var n := "at fire %02d " % int(h)
		await _try(n + "base", nop, nop)
		await _try(n + "no flakes", func() -> void: game.sky.set_process(false); game.sky._flakes.visible = false, func() -> void: game.sky.set_process(true))
		await _try(n + "sky frozen", func() -> void: game.sky.set_process(false), func() -> void: game.sky.set_process(true))
		await _try(n + "x20 no-op clock", func() -> void: game.time_scale = 20.0, func() -> void: game.time_scale = 1.0)
		game.hour = h
		var parts: Array = game.fire.find_children("*", "", true, false)
		for cls in ["GPUParticles3D", "CPUParticles3D", "MeshInstance3D", "MultiMeshInstance3D", "FogVolume", "Decal"]:
			var some: Array = parts.filter(func(x): return x.is_class(cls) and x.visible)
			if some.size():
				await _try(n + "no %s x%d" % [cls, some.size()], func() -> void: for x in some: x.visible = false, func() -> void: for x in some: x.visible = true)
		var lights: Array = parts.filter(func(x): return x is Light3D and x.shadow_enabled)
		await _try(n + "no fire shadow x%d" % lights.size(), func() -> void: for x in lights: x.shadow_enabled = false, func() -> void: for x in lights: x.shadow_enabled = true)

func _rounds() -> void:
	await wait(3.0)
	var sets := [["msaa2 native", 1, 0, 1.0], ["msaa off native", 0, 0, 1.0], ["msaa2 fsr1 .77", 1, 1, 0.77], ["msaa2 fsr1 .67", 1, 1, 0.67], ["msaa2 fsr1 .59", 1, 1, 0.59],
		["msaa2 bilinear .67", 1, 0, 0.67], ["msaa2 metalfx-s .67", 1, 3, 0.67], ["msaa2 native no-ssao", 1, 0, 1.0], ["msaa2 fsr1 .67 no-ssao", 1, 1, 0.67]]
	var sums := {}
	for spot in [["forest", -45, 58, 0.6], ["river", 14, -9, 2.6], ["cave", 1, -46, 0.0]]:
		put(spot[1], spot[2])
		player.view.yaw = spot[3]
		for r in 3:
			for s in sets:
				game.hour = 10.0
				root.msaa_3d = s[1]
				root.scaling_3d_mode = s[2]
				root.scaling_3d_scale = s[3]
				game.sky.env.ssao_enabled = not String(s[0]).contains("no-ssao")
				label = "switch"
				await wait(0.7)
				frames.clear()
				await wait(1.4)
				var k := "%s %s" % [spot[0], s[0]]
				if not sums.has(k):
					sums[k] = []
				sums[k].append([avg(frames), pct(frames, 0.99)])
	for k in sums:
		var a: Array = sums[k].map(func(x): return x[0])
		a.sort()
		print("%-32s median %.2f ms = %.0f fps  runs %s  p99 %s" % [k, a[1], 1000.0 / a[1], a.map(func(x): return snappedf(x, 0.1)), sums[k].map(func(x): return snappedf(x[1], 0.1))])

func _sleep() -> void:
	await wait(3.0)
	for d in [1, 9]:
		game.day = d
		game.hour = 20.5
		player.vitals.food = 100.0
		player.vitals.water = 100.0
		game.fire.fuel = 600.0
		player.global_position = game.fire.global_position + Vector3(1.8, 0.3, 0)
		await start("day %d before sleep" % d, 1.0)
		await wait(1.5)
		report()
		game.hud.start_sleep()
		for i in 5:
			await start("day %d sleep %d" % [d, i], 0.01)
			await wait(1.5)
			if not game.hud.is_sleeping():
				print("awake")
				break
			report()
		if game.hud.is_sleeping():
			game.hud._screens.visible = false
			await start("day %d sleep, screen hidden" % d, 0.3)
			await wait(1.0)
			report()
			game.hud._screens.visible = true
			game.hud.wake("")
		await start("day %d after" % d, 1.0)
		await wait(1.5)
		report()
