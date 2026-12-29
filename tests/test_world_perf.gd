extends Node3D
## Frame cost of the parts of the world: godot --path . --resolution 1600x900 tests/test_world_perf.tscn

func measure(label: String) -> void:
	for i in 25:
		await get_tree().process_frame
	var v := []
	for i in 120:
		var t := Time.get_ticks_usec()
		await get_tree().process_frame
		v.append((Time.get_ticks_usec() - t) / 1000.0)
	v.sort()
	print("%-22s median %.2f  p10 %.2f" % [label, v[60], v[12]])

func _ready() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var w: Node3D = load("res://scripts/world/world.gd").new()
	Game.world = w
	add_child(w)
	var s: Node3D = load("res://scripts/world/sky.gd").new()
	Game.sky = s
	add_child(s)
	Game.hour = 10.0
	var cam := Camera3D.new()
	add_child(cam)
	cam.look_at_from_position(Vector3(-4, 3.6, -10), Vector3(14, 1.2, 6))
	await measure("warmup")
	await measure("all")
	for part: String in ["Cover_grass", "Cover_grass_far", "River"]:
		w.get_node(part).visible = false
		await measure("no " + part)
		w.get_node(part).visible = true
	s.env.ssao_enabled = false
	await measure("no ssao")
	s.env.ssao_enabled = true
	s.sun.shadow_enabled = false
	await measure("no shadows")
	s.sun.shadow_enabled = true
	s.env.glow_enabled = false
	await measure("no glow")
	s.env.glow_enabled = true
	for r: Node3D in w.by_kind["tree"]:
		r.visible = false
	await measure("no trees")
	get_tree().quit()
