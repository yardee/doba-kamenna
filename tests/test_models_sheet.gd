extends Node3D
## Contact sheet. Args after --: <mode> <out.png> [view: side|quarter|front] [subject] [action] [time] [speed]
const Animal = preload("res://scripts/models/animal_model.gd")

func _ready() -> void:
	get_tree().paused = false
	var a := OS.get_cmdline_user_args()
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color("9fb4bd")
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color("a9bccb")
	e.ambient_light_energy = 0.55
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	e.ssao_enabled = true
	env.environment = e
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, 48, 0)
	sun.light_energy = 1.25
	sun.light_color = Color("fff0da")
	sun.shadow_enabled = true
	add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color("6f7a4a")
	gm.roughness = 1.0
	pm.material = gm
	ground.mesh = pm
	add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 30
	add_child(cam)
	var mode := a[0]
	var view := a[2] if a.size() > 2 else "side"
	var yaw: float = {"side": PI * 0.5, "quarter": PI * 0.82, "front": PI, "back": -0.6}[view]
	var time := float(a[5]) if a.size() > 5 else 1.0
	var width := 6.0
	var mid := 0.8
	if mode == "animals":
		var x := 0.0
		for pair: Array in [["zajic", 0.8], ["vlk", 1.6], ["divocak", 1.6], ["jelen", 2.1], ["lev", 2.5], ["medved", 2.5], ["mamut", 5.4]]:
			x += float(pair[1]) * 0.5
			_animal(pair[0], Vector3(x, 0, 0), yaw, a)
			x += float(pair[1]) * 0.5
		width = x
		mid = 1.6
		cam.position = Vector3(x * 0.5, 2.3, 30)
	elif mode == "one":
		var s: String = a[3]
		var m := _animal(s, Vector3.ZERO, yaw, a)
		var h: float = m.body_height()
		width = h * 3.4 if s != "zajic" else 1.2
		mid = h * 0.55
		cam.position = Vector3(0, h * 0.9, width * 2.0)
	elif mode == "head":
		var s: String = a[3]
		var m := _animal(s, Vector3.ZERO, yaw, a)
		var hp: Vector3 = m._s["head_p"] + Vector3(0, 0, -0.12) * m.body_height()
		var q: Vector3 = m.basis * hp
		width = m.body_height() * 1.6
		mid = q.y
		cam.position = Vector3(q.x, q.y + 0.05, q.z + width * 2.5)
	elif mode == "gait":
		var s: String = a[3]
		for k in 8:
			var m := _animal(s, Vector3.ZERO, yaw, a)
			var h: float = m.body_height()
			var w: float = h * 2.4 if s != "zajic" else 0.85
			m.position = Vector3((k % 4 - 1.5) * w, (1 - k / 4) * w * 0.68, 0)
			m._phase = k / 8.0
			m._time = 0.0
			width = w * 4.0
			mid = w * 0.6
		ground.visible = false
		for k in 2:
			var bar := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(width, 0.01, 0.6)
			bm.material = gm
			bar.mesh = bm
			bar.position = Vector3(0, k * width / 4.0 * 0.68 - 0.005, 0)
			add_child(bar)
		cam.position = Vector3(0, mid, 40)
	elif has_method("_mode_" + mode):
		var r: Array = call("_mode_" + mode, a, yaw)
		width = r[0]
		mid = r[1]
		cam.position = r[2]
	cam.fov = 2.0 * rad_to_deg(atan(width * 0.5 / cam.position.distance_to(Vector3(cam.position.x, mid, 0)) * 9.0 / 16.0))
	cam.look_at(Vector3(cam.position.x, mid, 0))
	await get_tree().create_timer(time).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(a[1])
	get_tree().quit()

func _animal(s: String, pos: Vector3, yaw: float, a: PackedStringArray) -> Node3D:
	var m := Animal.new()
	add_child(m)
	m.setup(s)
	m.position = pos
	m.rotation.y = yaw
	if a.size() > 4 and a[4] != "":
		m.play(a[4])
	if a.size() > 6:
		m.set_motion(float(a[6]))
	return m

const Tool = preload("res://scripts/models/tool_model.gd")

func _mode_tools(_a: PackedStringArray, _yaw: float) -> Array:
	var x := 0.0
	for id: String in ["klin", "sekera", "ostep", "harpuna", "pochoden"]:
		var t := Tool.build(id)
		add_child(t)
		t.position = Vector3(x, 1.0, 0)
		t.rotation.y = 1.2
		if id == "pochoden":
			t.add_child(Tool.make_flame())
		x += 0.35
	var i := 0
	for id: String in ["klacek", "drevo", "kamen", "pazourek", "vlakno", "kuze", "plast", "vak", "kost", "bobule", "maso", "maso_pecene", "ryba", "ryba_pecena"]:
		var t := Tool.build(id)
		add_child(t)
		t.position = Vector3(x + 0.15 + (i % 5) * 0.42, 1.9 - (i / 5) * 0.75, 0)
		t.rotation = Vector3(0.4, 0.9, 0) if id != "ryba" and id != "ryba_pecena" else Vector3(0, 1.3, 1.2)
		i += 1
	return [4.0, 1.1, Vector3(1.8, 1.3, 9)]

const Human = preload("res://scripts/models/humanoid.gd")
const LOOKS := [
	{"skin": Color("b98a66"), "hair": Color("35251a"), "fur": Color("7d5a3a"), "beard": true, "height": 1.78},
	{"skin": Color("c49873"), "hair": Color("6b3f22"), "fur": Color("9c7a52"), "female": true, "height": 1.65},
	{"skin": Color("a87a58"), "hair": Color("1f1713"), "fur": Color("5b4638"), "female": true, "height": 1.6},
	{"skin": Color("c09070"), "hair": Color("8a8378"), "fur": Color("8f8272"), "beard": true, "height": 1.7}]

func _human(look: int, x: float, yaw: float, item := "", act := "", speed := 0.0, y := 0.0) -> Node3D:
	var h := Human.new()
	add_child(h)
	h.setup(LOOKS[look % 4])
	h.position = Vector3(x, y, 0)
	h.rotation.y = yaw
	h.hold(item)
	h.set_motion(speed, true)
	if act == "swim":
		h.set_swimming(true)
	elif act == "aim":
		h.set_aiming(true)
	elif act != "":
		h.play(act)
	return h

func _mode_people(_a: PackedStringArray, yaw: float) -> Array:
	var i := 0
	for item: String in ["ostep", "sekera", "pochoden", "klin"]:
		_human(i, i * 0.95, yaw, item)
		i += 1
	var c := _human(0, 3.8, yaw)
	c.set_cloak(true)
	var d := _human(1, 4.75, PI * 0.1)
	d.set_cloak(true)
	return [6.0, 1.0, Vector3(2.4, 1.3, 12)]

func _mode_face(a: PackedStringArray, yaw: float) -> Array:
	for i in 4:
		_human(i, i * 0.42, yaw)
	return [1.75, 1.6, Vector3(0.63, 1.62, 6)]

## subject = comma separated actions; each frozen at args time
func _mode_poses(a: PackedStringArray, yaw: float) -> Array:
	var list := a[3].split(",")
	var i := 0
	for e: String in list:
		var parts := e.split(":")
		var h := _human(i, (i % 6) * 1.75, yaw, parts[1] if parts.size() > 1 else "", parts[0] if parts[0] != "walk" else "", float(parts[3]) if parts.size() > 3 else 0.0, (list.size() - 1) / 6 * 2.6 - (i / 6) * 2.6)
		h.set_cloak(parts.size() > 4)
		_freeze(h, float(parts[2]) if parts.size() > 2 else 1.0)
		i += 1
	return [maxf(10.6, ((list.size() - 1) / 6 + 1) * 2.6 * 1.85), 1.0 + (list.size() - 1) / 6 * 1.3, Vector3(4.4, 1.5 + (list.size() - 1) / 6 * 1.3, 40)]

func _freeze(m: Node, t: float) -> void:
	await get_tree().process_frame
	m.set_process(false)
	m.set("_time", 1.0)
	for k in int(t * 60.0):
		m.call("_animate", 1.0 / 60.0)

## subject = species:action:time:speed, comma separated
func _mode_acts(a: PackedStringArray, yaw: float) -> Array:
	var list := a[3].split(",")
	var w := float(a[4])
	var i := 0
	for e: String in list:
		var q := e.split(":")
		var m := Animal.new()
		add_child(m)
		m.setup(q[0])
		m.position = Vector3((i % 4) * w, float((list.size() - 1) / 4 - i / 4) * w * 0.9, 0)
		m.rotation.y = yaw
		m._swipe = -1.0
		m.play(q[1])
		_freeze(m, float(q[2]))
		i += 1
	var rows := (list.size() - 1) / 4 + 1
	return [maxf(w * 4.2, rows * w * 0.9 * 1.85), (rows * 0.9 * w) * 0.5 - 0.1 * w, Vector3(w * 1.5, rows * w * 0.45, 60)]

func _mode_perf(_a: PackedStringArray, _yaw: float) -> Array:
	for i in 28:
		var m := Animal.new()
		add_child(m)
		m.setup(["zajic", "jelen", "divocak", "vlk", "medved", "lev", "mamut"][i % 7])
		m.position = Vector3((i % 7 - 3) * 3.5, 0, -float(i / 7) * 6.0)
		m.set_motion(2.0)
	for i in 5:
		var h := _human(i, (i - 2) * 1.5, 0.0, "pochoden" if i == 0 else "ostep", "", 1.6)
		h.position.z = 4.0
		h.set_cloak(true)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	get_tree().create_timer(4.0).timeout.connect(func() -> void:
		print("PERF fps=", Engine.get_frames_per_second(), " process_ms=", Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0,
			" draws=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), " prims=", Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)))
	return [30.0, 1.5, Vector3(0, 3, 26)]
