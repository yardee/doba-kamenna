extends Node3D
## Staged encounters: godot --path . --resolution 1600x900 tests/test_animals_view.tscn -- [name ...]   writes shots/animals_<name>.png

const SYSTEMS := [["world", "world/world"], ["sky", "world/sky"], ["fire", "fire/fire"], ["animals", "animals/animal_manager"], ["tribe", "tribe/tribe"], ["player", "player/player"]]

var cam := Camera3D.new()
var field: Vector3

func _ready() -> void:
	Game.reset()
	seed(4)
	for e: Array in SYSTEMS:
		var node: Node3D = load("res://scripts/%s.gd" % e[1]).new()
		Game.set(e[0], node)
		if e[0] == "fire":
			node.position = Game.world.FIRE_POS
		elif e[0] == "player":
			node.position = Game.world.PLAYER_SPAWN
		add_child(node)
	Game.set_state("playing")
	add_child(cam)
	cam.fov = 60.0
	await get_tree().process_frame
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	field = Game.world.ground_point(-50, 44)
	var names := OS.get_cmdline_user_args()
	var all := names.is_empty()
	for n: String in ["deer", "hare", "boar", "wolves", "bear", "lion", "mammoth", "carcass", "fish", "fishclose", "perf"]:
		if all or names.has(n):
			_clear()
			await call("_" + n)
	get_tree().quit()

func _clear() -> void:
	var m := Game.animals
	m.auto_spawn = false
	for a: Node3D in m.living + m.carcasses:
		m.remove_child(a)
		a.queue_free()
	m.living.clear()
	m.carcasses.clear()
	m.groups.clear()
	Game.player.vitals.health = 100.0

func _put(at: Vector3, look: float) -> void:
	Game.player.global_position = Game.world.ground_point(at.x, at.z) + Vector3.UP * 0.05
	Game.player.velocity = Vector3.ZERO
	Game.player.rotation.y = look

func _look(from: Vector3, height: float, at: Vector3) -> void:
	var p: Vector3 = Game.world.ground_point(from.x, from.z) + Vector3.UP * height
	cam.look_at_from_position(p, at)
	cam.make_current()

func _wait(s: float) -> void:
	for i in int(s * 60.0):
		await get_tree().physics_frame

## Draws explicitly, because nothing is drawn while another window covers this one.
func _shoot(label: String) -> void:
	for i in 4:
		await get_tree().process_frame
		RenderingServer.force_draw(false, 0.016)
	get_viewport().get_texture().get_image().save_png("res://shots/animals_%s.png" % label)

func _until(a: Node3D, states: Array, limit := 20.0) -> void:
	for i in int(limit * 60.0):
		if a.state in states:
			return
		Game.player.vitals.health = 100.0
		await get_tree().physics_frame

func _deer() -> void:
	Game.hour = 8.0
	_put(field + Vector3(60, 0, 20), 0)
	for i in 5:
		Game.animals.spawn("jelen", Game.world.random_land_point(field, 1.0, 8.0))
	_look(field + Vector3(9, 0, 11), 1.8, field + Vector3.UP * 1.0)
	await _wait(14.0)
	await _shoot("deer")
	_put(field + Vector3(6, 0, 8), 0.6)
	await _wait(1.6)
	await _shoot("deer_flee")

func _hare() -> void:
	_put(field, 0)
	var h: Node3D = Game.animals.spawn("zajic", field + Vector3(3, 0, 1))
	_look(field + Vector3(3, 0, 3), 0.9, field + Vector3(6, 0.2, 1))
	await _wait(0.35)
	cam.look_at(h.global_position + Vector3.UP * 0.2)
	await _shoot("hare")

func _boar() -> void:
	Game.hour = 10.0
	_put(field, 0.0)
	var b: Node3D = Game.animals.spawn("divocak", field + Vector3(0, 0, -7))
	Game.animals.spawn("divocak", field + Vector3(3, 0, -9))
	await _until(b, ["charge"])
	for i in 200:
		if b.flat_distance(field) < 3.4:
			break
		await get_tree().physics_frame
	_look(field + Vector3(3.2, 0, 0.5), 1.3, field + Vector3(0, 0.7, -1.7))
	await _shoot("boar")

func _wolves() -> void:
	Game.day = 4
	Game.hour = 20.7
	_put(field, 0.0)
	Game.player.inventory.add("ostep", 1)
	Game.player.equip("ostep")
	var w: Array[Node3D] = []
	for i in 4:
		w.append(Game.animals.spawn("vlk", field + Vector3(12.0 + i, 0, -8.0 + i * 2)))
	w[0].brain._start_hunt(Game.player)
	await _until(w[0], ["circle"])
	await _wait(5.0)
	_look(Game.player.global_position + Vector3(5.5, 0, 8.0), 2.6, Game.player.global_position + Vector3.UP * 0.8)
	await _wait(0.3)
	await _shoot("wolves")
	Game.hour = 23.5
	for i in 900:
		await get_tree().physics_frame
		Game.player.vitals.health = 100.0
		if w.any(func(a: Node3D) -> bool: return a.state == "attack" and a.state_time > 0.2):
			break
	_look(Game.player.global_position + Vector3(4.5, 0, 5.0), 2.0, Game.player.global_position + Vector3.UP * 0.8)
	await _shoot("wolves_night")
	Game.day = 1

func _bear() -> void:
	Game.hour = 15.0
	_put(field, 0.0)
	var b: Node3D = Game.animals.spawn("medved", field + Vector3(1, 0, -9))
	b.yaw = PI
	await _until(b, ["warn"])
	await _wait(0.8)
	_look(field + Vector3(1.8, 0, 3.6), 2.1, field + Vector3(0.5, 1.1, -6))
	await _shoot("bear_warn")
	await _until(b, ["attack"])
	await _wait(0.42)
	var mid: Vector3 = (b.global_position + Game.player.global_position) * 0.5
	_look(mid + Vector3(5, 0, 1.0), 1.7, mid + Vector3.UP * 1.0)
	await _shoot("bear_attack")

func _lion() -> void:
	Game.hour = 18.3
	_put(field, 0.0)
	var b: Node3D = Game.animals.spawn("lev", field + Vector3(2, 0, -17))
	b.hunger = 1.0
	await _until(b, ["attack"], 40.0)
	await _wait(0.3)
	var mid: Vector3 = (b.global_position + Game.player.global_position) * 0.5
	_look(mid + Vector3(4.6, 0, 2.0), 1.4, mid + Vector3.UP * 0.9)
	await _shoot("lion")

func _mammoth() -> void:
	Game.hour = 9.0
	_put(field + Vector3(0, 0, 13), 0.0)
	for i in 2:
		Game.animals.spawn("mamut", field + Vector3(i * 7 - 3, 0, -3 * i))
	await _wait(9.0)
	_look(field + Vector3(3, 0, 18), 2.4, field + Vector3(0, 1.8, 0))
	await _shoot("mammoth")
	Game.animals.living[0].take_damage(30.0, Game.player)
	await _until(Game.animals.living[0], ["attack"], 12.0)
	await _wait(0.4)
	_look(Game.player.global_position + Vector3(8, 0, 3), 2.2, Game.player.global_position + Vector3.UP * 1.4)
	await _shoot("mammoth_attack")

func _carcass() -> void:
	Game.hour = 11.0
	_put(field, 0.0)
	var d: Node3D = Game.animals.spawn("jelen", field + Vector3(0, 0, -6))
	d.take_damage(40.0, Game.player)
	await _wait(2.5)
	var trail := d.global_position
	d.take_damage(40.0, Game.player)
	await _wait(2.5)
	_look(d.global_position + (trail - d.global_position).normalized() * 3.5 + Vector3(1.0, 0, 1.0), 2.0, d.global_position + Vector3.UP * 0.2)
	await _wait(0.3)
	await _shoot("carcass")
	var spot: Vector3 = Game.animals._effects._spots[1].global_position
	_look(spot + Vector3(1.5, 0, 1.5), 1.6, spot)
	await _shoot("blood")

func _fish() -> void:
	Game.hour = 12.0
	var f: Node3D = Game.animals.fish[1]
	var shore: Vector3 = Game.world.nearest_shore(f.position)
	_put(shore, 0.0)
	await _wait(2.0)
	shore = Game.world.nearest_shore(f.position)
	var back := (shore - f.position).slide(Vector3.UP).normalized()
	_look(shore + back * 2.0, 2.4, f.position)
	await _wait(0.3)
	await _shoot("fish")

func _fishclose() -> void:
	Game.hour = 12.0
	var f: Node3D = Game.animals.fish[0]
	_put(Game.world.nearest_shore(f.position) + Vector3(5, 0, 0), 0.0)
	await _wait(1.0)
	cam.look_at_from_position(f.position + Vector3(0.9, 1.5, 0.9), f.position)
	cam.make_current()
	await _wait(0.1)
	await _shoot("fishclose")
	f._leap = 0.0
	Game.animals.splash(f.position, 0.35)
	await _wait(0.3)
	cam.look_at_from_position(f.position + Vector3(1.6, 0.9, 1.6), f.position)
	await _shoot("fishleap")

func _perf() -> void:
	Game.hour = 12.0
	_put(field, 0.0)
	for s: String in ["jelen", "jelen", "jelen", "jelen", "divocak", "divocak", "vlk", "vlk", "vlk", "vlk", "medved", "lev", "mamut", "mamut", "zajic", "zajic", "zajic", "zajic"]:
		Game.animals.spawn(s, Game.world.random_land_point(field, 12.0, 26.0))
	_look(field + Vector3(0, 0, 30), 4.0, field)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	await _wait(2.0)
	var vp := get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	for with_animals: bool in [true, false]:
		Game.animals.visible = with_animals
		var draw := 0
		var gpu := 0.0
		for i in 120:
			await get_tree().process_frame
			var from := Time.get_ticks_usec()
			RenderingServer.force_draw(false, 0.016)
			draw += Time.get_ticks_usec() - from
			gpu += RenderingServer.viewport_get_measured_render_time_gpu(vp) / 120.0
			Game.player.vitals.health = 100.0
		print("18 animals visible %s: draw %.2f ms, gpu %.2f ms" % [with_animals, draw / 120000.0, gpu])
	Game.animals.visible = true
	await _shoot("perf")
