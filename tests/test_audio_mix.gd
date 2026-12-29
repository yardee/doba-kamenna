extends Node3D
## Headless: runs the audio system against mock systems and measures what each bus and the master put out.
const AudioSystem = preload("res://scripts/audio/audio.gd")

class World extends Node3D:
	func is_in_cave(p: Vector3) -> bool: return p.z < -20.0
	func nearest_shore(p: Vector3) -> Vector3: return Vector3(p.x, 0, 15)
	func is_water(_x: float, z: float) -> bool: return z > 15.0

class Fire extends Node3D:
	func is_lit() -> bool: return true
	func strength() -> float: return 0.8

class Animals extends Node3D:
	var danger := 0.0
	func danger_level() -> float: return danger

var _failures := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", what)

func _peak(seconds: float, noisy := false) -> Array:
	var top := {}
	var until := Time.get_ticks_msec() + int(seconds * 1000)
	var i := 0
	while Time.get_ticks_msec() < until:
		await get_tree().process_frame
		if noisy:
			i += 1
			Game.audio.play(["chop", "roar", "tree_fall", "growl", "splash", "hit"][i % 6], Vector3(randf(), 0, 1), 3.0)
		for b in AudioServer.bus_count:
			var n := AudioServer.get_bus_name(b)
			top[n] = maxf(top.get(n, -200.0), AudioServer.get_bus_peak_volume_left_db(b, 0))
	return [top, _levels()]

func _levels() -> Dictionary:
	var out := {}
	for l in Game.audio._loops:
		if Game.audio._loops[l].playing:
			out[l] = snappedf(Game.audio._gains[l], 0.01)
	return out

func _ready() -> void:
	Game.reset()
	Game.state = "playing"
	Game.set_process(false)
	Game.world = World.new()
	Game.fire = Fire.new()
	var beasts := Animals.new()
	Game.animals = beasts
	Game.fire.position = Vector3(0, 0, -25)
	for n in [Game.world, Game.fire, Game.animals]:
		add_child(n)
	var camera := Camera3D.new()
	add_child(camera)
	var leaver: Node = AudioSystem.new()
	add_child(leaver)
	leaver.free()
	Game.audio = AudioSystem.new()
	add_child(Game.audio)
	while not Game.audio.is_bank_ready():
		await get_tree().process_frame
	camera.position = Vector3(0, 1.7, 0)
	Game.hour = 8.0
	print("day outside  ", await _peak(5.0))
	camera.position = Vector3(0, 1.7, -22)
	Game.hour = 23.0
	print("night cave   ", await _peak(5.0))
	check(Game.audio._loops["loop_crickets"].playing and Game.audio._loops["loop_fire"].playing, "night loops")
	Game.day = 10
	camera.position = Vector3(0, 1.7, 0)
	beasts.danger = 1.0
	print("winter danger", await _peak(5.0))
	check(Game.audio._loops["loop_drums"].playing and Game.audio._loops["loop_blizzard"].playing and not Game.audio._loops["loop_crickets"].playing, "winter loops")
	var worst: Array = await _peak(4.0, true)
	print("everything   ", worst)
	check(worst[0]["Master"] <= -0.9, "master stays under the limiter ceiling")
	Game.audio.free()
	Game.audio = AudioSystem.new()
	add_child(Game.audio)
	check(Game.audio.is_bank_ready() and Game.audio._jobs.is_empty(), "bank reused after a rebuild")
	print("RESULT ", "OK" if _failures == 0 else "%d failures" % _failures)
	get_tree().quit(_failures)
