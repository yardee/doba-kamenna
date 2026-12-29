extends SceneTree
## Real main scene through title, new game, pause, title and continue:
## godot --path . --resolution 1600x900 -s tests/test_ui_flow.gd [-- shots]

var _shots := false
var fails := 0

func _initialize() -> void:
	_shots = OS.get_cmdline_user_args().has("shots")
	var game := root.get_node("Game")
	var saved := FileAccess.get_file_as_string("user://save.json") if game.has_save() else ""
	change_scene_to_file("res://scenes/main.tscn")
	await _wait(3.0)
	_check(game.state == "title" and game.hud.is_menu_open(), "title")
	game.hud.start_new()
	await _wait(4.0)
	_check(game.state == "playing" and not game.hud.is_menu_open(), "new game plays")
	await _snap("play")
	game.hud.open_inventory()
	await _wait(0.6)
	await _snap("bag")
	game.hud.close_menus()
	if game.tribe:
		game.hud.open_tribesman(game.tribe.members[0])
		await _wait(0.6)
		await _snap("job")
		game.hud.close_menus()
	game.hud.open_fire(game.fire)
	await _wait(0.6)
	await _snap("fire")
	game.hud.close_menus()
	game.hour = 21.0
	var can_save: bool = game.save_game()
	print("save: ", can_save)
	if game.player:
		game.hud.start_sleep()
		_check(game.hud.is_sleeping(), "sleeps: " + game.hud.sleep_blocker())
		for i in 200:
			if not game.hud.is_sleeping():
				break
			await _wait(0.1)
		print("woke at day %d %.2f" % [game.day, game.hour])
		_check(game.time_scale == 1.0, "time scale reset")
		await _wait(0.6)
		await _snap("morning")
	game.hud.leave_to_title()
	await _wait(4.0)
	_check(game.state == "title" and game.hud.is_menu_open(), "back to title")
	if can_save:
		game.hud.start_continue()
		await _wait(4.0)
		_check(game.state == "playing", "continue plays")
		game.player.take_damage(1000.0, null)
		await _wait(6.0)
		_check(game.state == "dead" and game.hud.is_menu_open(), "death screen")
		await _snap("death")
	if saved != "":
		FileAccess.open("user://save.json", FileAccess.WRITE).store_string(saved)
	else:
		game.delete_save()
	print("UI flow: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout

func _check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	if not ok:
		fails += 1

func _snap(id: String) -> void:
	if _shots:
		RenderingServer.force_draw(false)
		root.get_texture().get_image().save_png("res://shots/ui_real_%s.png" % id)
