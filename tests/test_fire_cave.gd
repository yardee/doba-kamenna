extends Node3D
## Visual check of the hearth inside the real world: shots/fire_cave_*.png. Needs world.gd and sky.gd.

func _ready() -> void:
	Game.reset()
	Game.hour = 21.5
	for entry in [["world", "res://scripts/world/world.gd"], ["sky", "res://scripts/world/sky.gd"], ["fire", "res://scripts/fire/fire.gd"], ["audio", "res://scripts/audio/audio.gd"]]:
		var node: Node = load(entry[1]).new()
		Game.set(entry[0], node)
		if entry[0] == "fire":
			node.position = Game.world.FIRE_POS
		add_child(node)
	AudioServer.set_bus_mute(0, true)
	var at: Vector3 = Game.world.FIRE_POS
	var camera := Camera3D.new()
	add_child(camera)
	camera.make_current()
	camera.look_at_from_position(at + Vector3(1.2, 1.9, 3.8), at + Vector3(0, 0.8, 0))
	Game.set_state("playing")
	await _shoot("night", 4.0)
	camera.look_at_from_position(at + Vector3(2.0, 1.7, -3.2), at + Vector3(0, 1.0, 1.0))
	Game.hour = 12.0
	await _shoot("day", 1.5)
	var t := Time.get_ticks_usec()
	for i in 100:
		Game.audio._look_around()
	print("audio probe us: ", (Time.get_ticks_usec() - t) / 100.0, " floor at fire: ", Game.world.height_at(at.x, at.z), " FIRE_POS ", at, " fps ", Engine.get_frames_per_second())
	get_tree().quit()

func _shoot(label: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/fire_cave_%s.png" % label)
