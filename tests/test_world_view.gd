extends Node3D
## Screenshots of the world: godot --path . --resolution 1600x900 tests/test_world_view.tscn -- name [name ...]  (or "all", "perf")

const VIEWS := {
	"mouth": [[5.0, 5.0, -19.0], [0.0, 5.0, -40.0], 1, 11.0, 0.0],
	"mouth_close": [[-3.5, 4.8, -30.5], [0.5, 5.0, -45.0], 1, 15.0, 0.0],
	"inside_out": [[1.5, 5.0, -57.0], [0.0, 4.2, -36.0], 1, 11.0, 1.0],
	"inside_day": [[2.5, 5.2, -43.5], [-1.0, 4.4, -56.0], 1, 13.0, 1.0],
	"inside_night": [[3.0, 5.4, -44.0], [-0.5, 4.2, -56.0], 1, 23.5, 1.0],
	"inside_dark": [[3.0, 5.4, -44.0], [-0.5, 4.2, -56.0], 1, 23.5, 0.0],
	"painting": [[0.8, 4.8, -53.2], [0.3, 5.4, -60.0], 1, 22.0, 1.0],
	"stash": [[1.6, 4.9, -52.5], [4.6, 3.3, -55.6], 1, 22.0, 1.0],
	"river": [[-4.0, 2.6, -10.0], [14.0, 0.2, 6.0], 1, 10.0, 0.0],
	"ford": [[12.0, 3.4, -9.0], [22.0, 0.0, 8.0], 1, 14.0, 0.0],
	"forest": [[-52.0, 0.0, -20.0], [-70.0, 0.0, -30.0], 1, 9.5, 0.0],
	"forest2": [[60.0, 0.0, 30.0], [40.0, 0.0, 55.0], 1, 16.0, 0.0],
	"meadow": [[-36.0, 0.0, 26.0], [-60.0, 0.0, 60.0], 1, 12.0, 0.0],
	"dusk": [[8.0, 6.5, -24.0], [-40.0, 7.0, 0.0], 1, 19.2, 0.0],
	"dawn": [[-6.0, 5.0, -22.0], [40.0, 5.0, 10.0], 1, 6.4, 0.0],
	"night": [[4.0, 5.5, -22.0], [-8.0, 5.0, 12.0], 1, 0.0, 0.0],
	"night_mouth": [[6.0, 5.0, -17.0], [0.0, 5.5, -40.0], 1, 23.0, 1.0],
	"autumn": [[-10.0, 6.0, -20.0], [-50.0, 5.0, 10.0], 5, 12.0, 0.0],
	"winter": [[8.0, 6.0, -14.0], [0.0, 6.0, -42.0], 10, 12.0, 1.0],
	"winter_river": [[-8.0, 5.0, -14.0], [20.0, 0.0, 6.0], 10, 10.0, 0.0],
	"bed": [[-2.6, 4.7, -53.0], [-5.6, 3.1, -55.5], 1, 22.0, 1.0],
	"flowers": [[-49.0, 0.0, 40.0], [-51.5, 0.0, 43.0], 1, 11.0, 0.0],
	"woods": [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], 1, 10.5, 0.0],
	"fall": [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], 1, 10.5, 0.0],
	"bird": [[10.0, 95.0, 85.0], [0.0, 0.0, -30.0], 1, 11.0, 0.0],
	"bird_cave": [[24.0, 30.0, -20.0], [0.0, 8.0, -48.0], 1, 12.0, 0.0],
	"horizon": [[-20.0, 9.0, -25.0], [60.0, 12.0, 60.0], 1, 9.0, 0.0],
}

func _ready() -> void:
	var t := Time.get_ticks_msec()
	var w: Node3D = load("res://scripts/world/world.gd").new()
	Game.world = w
	add_child(w)
	var s: Node3D = load("res://scripts/world/sky.gd").new()
	Game.sky = s
	add_child(s)
	print("build ms ", Time.get_ticks_msec() - t, " ", w.build_ms)
	Game.stash.load_data({"items": {"klacek": 12, "drevo": 9, "bobule": 12, "pazourek": 5, "kamen": 6, "kuze": 4, "maso_pecene": 4}})
	var fire := OmniLight3D.new()
	fire.position = w.FIRE_POS + Vector3(0, 0.8, 0)
	fire.light_color = Color(1.0, 0.64, 0.34)
	fire.light_energy = 5.0
	fire.omni_range = 15.0
	fire.shadow_enabled = true
	add_child(fire)
	var cam := Camera3D.new()
	cam.fov = 70.0
	cam.far = 900.0
	add_child(cam)
	cam.make_current()
	var names := OS.get_cmdline_user_args()
	var perf := names.has("perf")
	if names.is_empty() or names.has("all"):
		names = PackedStringArray(VIEWS.keys())
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	for n in names:
		if not VIEWS.has(n):
			continue
		var v: Array = VIEWS[n]
		var a := Vector3(v[0][0], v[0][1], v[0][2])
		var b := Vector3(v[1][0], v[1][1], v[1][2])
		if n == "woods":
			var best := 1e9
			for r: Node3D in w.by_kind["tree"]:
				var d := 0.0
				for q: Node3D in w.by_kind["tree"]:
					d += minf(q.position.distance_to(r.position), 25.0)
				if d < best and w.is_walkable(r.position.x + 2.0, r.position.z):
					best = d
					a = r.position + Vector3(2.0, 0, 0)
			a.y = 0.0
			b = a + Vector3(6, 0, 9)
		if n == "fall":
			var tree: Node3D = w.nearest_resource("tree", Vector3(20, 3, -30), 90.0)
			a = tree.position + Vector3(7, 3, 9)
			b = tree.position + Vector3(0, 2, 0)
			cam.look_at_from_position(a, b)
			for i in 30:
				await get_tree().process_frame
			for i in 5:
				tree.harvest("sekera")
			get_tree().create_timer(1.35).timeout.connect(func() -> void: get_viewport().get_texture().get_image().save_png("res://shots/world_falling.png"))
		if a.y == 0.0:
			a.y = w.height_at(a.x, a.z) + 2.2
			b.y = w.height_at(b.x, b.z) + 2.5
		cam.look_at_from_position(a, b)
		Game.day = v[2]
		Game.hour = v[3]
		w._update_season()
		fire.visible = v[4] > 0.5
		if n == "fall":
			await get_tree().create_timer(2.4).timeout
		for i in 40:
			await get_tree().process_frame
		var gpu := 0.0
		var cpu := 0.0
		var from := Time.get_ticks_usec()
		for i in 30:
			await get_tree().process_frame
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()) / 30.0
			cpu += RenderingServer.viewport_get_measured_render_time_cpu(get_viewport().get_viewport_rid()) / 30.0
		print("%s gpu %.2f ms cpu %.2f ms frame %.2f ms draws %d prims %d" % [n, gpu, cpu, (Time.get_ticks_usec() - from) / 30000.0,
			Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		if not perf:
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_png("res://shots/world_%s.png" % n)
	get_tree().quit()
