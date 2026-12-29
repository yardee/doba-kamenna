extends SceneTree
## Screenshot of a scene: godot --path . --resolution 1280x720 -s tools/shot.gd -- <scene.tscn> <out.png> [seconds]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	change_scene_to_file(a[0])
	await create_timer(float(a[2]) if a.size() > 2 else 2.0, true).timeout
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(a[1])
	quit()
