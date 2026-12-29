extends Node3D
## Visual check in a rock-walled room: writes shots/fire_<case>.png for several fuel levels and prints frame time.
const Fire = preload("res://scripts/fire/fire.gd")
const CASES := [["full", 600.0, 0.0], ["start", 240.0, 0.0], ["low", 70.0, 0.0], ["dying", 15.0, 0.0], ["out", 0.0, 8.0], ["cold", 0.0, 90.0]]

func _ready() -> void:
	Game.reset()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.02, 0.025, 0.04)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.35, 0.42, 0.6)
	env.environment.ambient_light_energy = 0.12
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment.glow_enabled = true
	add_child(env)
	var rock := StandardMaterial3D.new()
	rock.albedo_color = Color(0.42, 0.37, 0.32)
	rock.roughness = 1.0
	var bump := NoiseTexture2D.new()
	bump.noise = FastNoiseLite.new()
	bump.as_normal_map = true
	bump.seamless = true
	rock.normal_enabled = true
	rock.normal_texture = bump
	rock.uv1_triplanar = true
	rock.uv1_scale = Vector3.ONE * 0.5
	for b in [[Vector3(10, 0.2, 12), Vector3(0, -0.1, 0)], [Vector3(10, 4, 0.3), Vector3(0, 2, -4.5)], [Vector3(0.3, 4, 12), Vector3(-4.5, 2, 0)], [Vector3(0.4, 1.7, 0.4), Vector3(-1.7, 0.85, -1.4)], [Vector3(0.7, 0.6, 0.6), Vector3(1.9, 0.3, -1.2)]]:
		var mesh := BoxMesh.new()
		mesh.size = b[0]
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = rock
		node.position = b[1]
		add_child(node)
	var camera := Camera3D.new()
	add_child(camera)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.visible = false
	add_child(sun)
	var fire := Fire.new()
	Game.fire = fire
	add_child(fire)
	for c in CASES:
		fire.load_data({"fuel": c[1], "lit": c[1] > 0.0, "since_out": c[2]})
		sun.visible = c[1] <= 0.0
		env.environment.ambient_light_energy = 0.12 if c[1] > 0.0 else 0.5
		camera.look_at_from_position(Vector3(1.0, 1.5, 2.4), Vector3(0, 0.6, 0))
		await _shoot(c[0], 2.6)
	sun.visible = false
	env.environment.ambient_light_energy = 0.12
	fire.load_data({"fuel": 400.0, "lit": true})
	camera.look_at_from_position(Vector3(0.5, 0.9, 1.6), Vector3(0, 0.45, 0))
	await _shoot("near", 1.5)
	camera.look_at_from_position(Vector3(0.7, 2.7, 1.5), Vector3(0, 0.2, 0))
	fire.add_fuel("drevo")
	await _shoot("above", 0.35)
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var gpu := 0.0
	for i in 60:
		await get_tree().process_frame
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid())
	print("gpu ms close up: ", gpu / 60.0, "  fps ", Engine.get_frames_per_second())
	get_tree().quit()

func _shoot(label: String, wait: float) -> void:
	await get_tree().create_timer(wait).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("res://shots/fire_%s.png" % label)
