extends SceneTree
## Seams between player, HUD, fire and saving. Prints facts: godot --headless --fixed-fps 60 --path . -s tests/test_seams.gd
var game: Node
var p: Node3D
var saved := ""
const STEPS := ["_signals", "_focus", "_torch", "_wear", "_goal", "_aim_menu", "_winter_bush", "_rival_fire", "_tribesman", "_sleep_death", "_menu_death", "_dying_pause", "_spring", "_water_death", "_keys", "_warn_sleep", "_vak", "_last_spear", "_raw_fish", "_end_text", "_overflow"]
const S := "user://save.json"

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game")
	saved = FileAccess.get_file_as_string(S) if game.has_save() else ""
	game.message.connect(func(t: String, k: String) -> void: print("      [%s] %s" % [k, t]))
	var only := OS.get_cmdline_user_args()
	for step in STEPS if only.is_empty() else Array(only):
		print("== ", step)
		await fresh()
		await call(step)
	if saved != "":
		FileAccess.open(S, FileAccess.WRITE).store_string(saved)
	else:
		game.delete_save()
	quit()

func fresh() -> void:
	game.new_game()
	await ticks(30)
	p = game.player

func ticks(n: int) -> void:
	for i in n:
		await physics_frame

func key(c: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = c
	e.pressed = down
	Input.parse_input_event(e)

func tap(c: Key) -> void:
	key(c, true)
	await ticks(3)
	key(c, false)
	await ticks(3)

func mouse(b: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = b
	e.pressed = down
	Input.parse_input_event(e)

func st() -> String:
	var s = game.hud._screen
	return "state=%s screen=%s dead=%s sleeping=%s/%s paused=%s ts=%.1f save=%s" % [game.state, s.get_script().resource_path.get_file() if s else "-", p.is_dead(), p.sleeping, game.hud._sleeping, paused, game.time_scale, game.has_save()]

func _signals() -> void:
	for i in 2:
		await fresh()
	for s in ["message", "day_started", "game_over", "winter_survived", "state_changed"]:
		print("   ", s, " connections ", game.get_signal_connection_list(s).size())
	print("   nodes ", get_node_count(), " orphans ", Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

func _focus() -> void:
	game.animals.process_mode = Node.PROCESS_MODE_DISABLED
	key(KEY_W, true)
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var h: float = game.hour
	await ticks(300)
	key(KEY_W, false)
	print("   5 s after focus out: ", st(), " clock moved %.2f h" % (game.hour - h))

func _torch() -> void:
	p.inventory.add("pochoden", 1)
	p.light_torch()
	p.torch_left = 8.0
	await ticks(5)
	print("   moving nearly burnt torch to stash: ", p.inventory.transfer("pochoden", 1, game.stash), " lit ", p.is_torch_lit())
	p.inventory.add("klacek", 1)
	p.inventory.add("vlakno", 2)
	game.hud.open_inventory()
	await ticks(5)
	game.hud._screen._craft("pochoden")
	game.hud.close_menus()
	p.light_torch()
	print("   brand new torch burns for ", p.torch_left)
	await ticks(60 * 9)
	print("   9 s later in bag: ", p.inventory.count("pochoden"))

func _wear() -> void:
	p.inventory.add("ostep", 1)
	p.inventory.wear["ostep"] = 2
	game.stash.add("ostep", 1)
	game.stash.wear["ostep"] = 30
	p.inventory.transfer("ostep", 1, game.stash)
	print("   two spears 2/50 and 30/50 in the stash: wear ", game.stash.wear, " so total uses ", 50 + int(game.stash.wear.get("ostep", 50)), " instead of 32")
	print("   repaired both ways, worst first: ", game.stash.items)

func _goal() -> void:
	p.vitals.water = 94.0
	await ticks(60)
	p.vitals.drink(35.0)
	await ticks(60)
	print("   drank at 94 water, goal done: ", game.hud._overlay.goals.is_done("drink"))
	p.vitals.water = 80.0
	await ticks(60)
	p.vitals.drink(35.0)
	await ticks(60)
	print("   drank at 80 water, goal done: ", game.hud._overlay.goals.is_done("drink"))

func _aim_menu() -> void:
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	await ticks(10)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(20)
	print("   aiming ", p.aiming, " model ", p.model._aiming)
	await tap(KEY_TAB)
	mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(30)
	print("   bag open: aiming ", p.aiming, " model ", p.model._aiming, " ", st())
	await tap(KEY_ESCAPE)
	print("   ", st())

func _nearest(kind: String) -> Node3D:
	return game.world.nearest_resource(kind, Vector3(0, 0, 20), 200.0)

func _winter_bush() -> void:
	var b := _nearest("bush")
	game.day = 9
	p.global_position = b.global_position + Vector3(1.2, 0.3, 0)
	await ticks(20)
	var c: Vector3 = b.global_position + Vector3.UP * 0.3 - p.view.camera.global_position
	p.view.yaw = atan2(-c.x, -c.z)
	await ticks(20)
	print("   prompt: ", p.current_prompt, " hold ", b.hold_time(p))
	key(KEY_E, true)
	var top := 0.0
	for i in 80:
		await physics_frame
		top = maxf(top, p.hold_progress)
	key(KEY_E, false)
	print("   ring filled to %.2f, berries %d" % [top, p.inventory.count("bobule")])

func _rival_fire() -> void:
	game.fire.fuel = 100.0
	game.fire.extinguish()
	for m in game.tribe.members:
		m.set_physics_process(false)
		m.remove_from_group("interactable")
	game.stash.add("klacek", 3)
	game.stash.add("vlakno", 6)
	p.global_position = game.fire.global_position + Vector3(0, 0.3, 1.9)
	p.view.yaw = 0.0
	await ticks(20)
	print("   prompt ", p.current_prompt)
	key(KEY_E, true)
	await ticks(120)
	game.fire.ignite()
	await ticks(60)
	print("   somebody lit it 1 s ago, still rubbing: %.2f, prompt '%s'" % [p.hold_progress, p.current_prompt])
	await ticks(260)
	key(KEY_E, false)
	print("   ", st())

func _tribesman() -> void:
	var m: Node3D = game.tribe.members[0]
	game.hud.open_tribesman(m)
	await ticks(5)
	print("   ", st())
	m.vitals.hurt(1000, "vlk")
	await ticks(5)
	print("   ", st())
	game.hud.open_tribesman(game.tribe.members[1])
	game.tribe.members[1].queue_free()
	await ticks(5)
	print("   freed: ", st())

func _sleep() -> void:
	game.hour = 21.0
	p.global_position = game.fire.global_position + Vector3(0, 0.3, 2.0)
	await ticks(20)
	print("   blocker '", game.hud.sleep_blocker(), "'")
	game.hud.open_fire(game.fire)
	await ticks(5)
	game.hud.start_sleep()
	await ticks(60)
	print("   ", st())

func _sleep_death() -> void:
	await _sleep()
	await tap(KEY_TAB)
	print("   tab: ", st())
	p.take_damage(1000.0, null)
	await ticks(5)
	print("   killed: ", st())
	await ticks(260)
	print("   ", st())
	await fresh()
	await _sleep()
	await tap(KEY_ESCAPE)
	print("   esc: ", st())

func _menu_death() -> void:
	p.inventory.add("maso", 3)
	p.vitals.health = 5.0
	p.vitals.food = 40.0
	game.hud.open_inventory()
	await ticks(5)
	p.eat("maso")
	await ticks(5)
	print("   ate raw at 5 health: ", st())
	await tap(KEY_TAB)
	print("   tab while dying: ", st())
	await ticks(260)
	print("   ", st())
	await tap(KEY_ESCAPE)
	await tap(KEY_TAB)
	print("   esc, tab on death screen: ", st())
	game.hud.start_new()
	await ticks(90)
	p = game.player
	print("   again: ", st(), " bag ", p.inventory.items)

func _dying_pause() -> void:
	p.take_damage(1000.0, null)
	await ticks(20)
	await tap(KEY_ESCAPE)
	print("   esc while dying: ", st())
	if game.hud._screen:
		game.hud._screen._save()
		print("   save button: ", game.hud._screen._note.text, " ", st())
	game.hud.leave_to_title()
	await ticks(90)
	p = game.player
	print("   title: ", st())
	game.hud.start_continue()
	await ticks(60)
	p = game.player
	print("   continued: ", st())
	await ticks(260)
	print("   ", st())

func _spring() -> void:
	game.save_game()
	game.day = 14
	game.hour = 23.95
	await ticks(200)
	print("   ", st(), " day ", game.day)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(S))
	print("   day in the save while the victory screen shows: ", d["day"])
	game.hud.leave_to_title()
	await ticks(90)
	game.hud.start_continue()
	await ticks(90)
	print("   continue lands on day ", game.day)

func _water_death() -> void:
	var r: Vector3 = game.world.random_river_point()
	for i in 200:
		r = game.world.random_river_point()
		if game.world.water_depth(r.x, r.z) > 1.6: break
	p.inventory.add("pochoden", 1)
	p.light_torch()
	p.global_position = Vector3(r.x, -1.0, r.z)
	await ticks(60)
	print("   swimming ", p.swimming, " torch ", p.is_torch_lit(), " depth %.1f" % game.world.water_depth(r.x, r.z))
	p.vitals.stamina = 0.0
	p.vitals.health = 3.0
	await ticks(60)
	print("   ", st(), " cause ", p.vitals.last_cause)
	await ticks(300)
	print("   ", st(), " action ", p.model.action, " y %.2f" % p.global_position.y)

func _keys() -> void:
	for id in ["klin", "sekera", "ostep"]:
		p.inventory.add(id, 1)
	print("   hotbar ", p.hotbar)
	p.inventory.wear["klin"] = 1
	p.inventory.use_tool("klin")
	print("   klin broke, now key 2 is ", p.hotbar[1])

func _warn_sleep() -> void:
	await _sleep()
	p.vitals.food = 15.0
	await ticks(30)
	await tap(KEY_ESCAPE)
	await ticks(200)
	print("   hungry at %.0f after waking, was a warning printed above?" % p.vitals.food)

func _vak() -> void:
	p.inventory.add("vak", 1)
	p.inventory.add("drevo", 24)
	print("   %.1f of %.1f" % [p.inventory.weight(), p.inventory.max_weight()])
	p.drop("vak", 1)
	print("   without the sack %.1f of %.1f" % [p.inventory.weight(), p.inventory.max_weight()])
	var BagText = load("res://scripts/ui/bag_menu.gd")
	print(BagText.describe(p.inventory, "kamen"), "|", BagText.describe(p.inventory, "pochoden"))

func _last_spear() -> void:
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	p.global_position = game.world.ground_point(6, -28) + Vector3.UP * 0.2
	await ticks(20)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(20)
	mouse(MOUSE_BUTTON_LEFT, true)
	var last := ""
	for i in 90:
		await physics_frame
		if p._swing != last:
			last = p._swing
			print("   tick ", i, " swing '", last, "' in hand '", p.equipped, "'")
	mouse(MOUSE_BUTTON_LEFT, false)
	mouse(MOUSE_BUTTON_RIGHT, false)

func _raw_fish() -> void:
	p.inventory.load_data({"items": {"ryba": 2}})
	p.vitals.food = 50.0
	p.eat_best()

func _texts(n: Node) -> Array:
	var out := []
	if n is Label:
		out.append(n.text)
	for c in n.get_children():
		out += _texts(c)
	return out

func _end_text() -> void:
	game.day = 3
	game.stats["killed"] = 1
	game.stats["fish"] = 2
	p.take_damage(1000.0, null)
	await ticks(260)
	print("   ", _texts(game.hud._screen))
	game.say("Bor je po smrti.", "danger")
	print("   feed visible over the death screen: ", game.hud._overlay.feed.is_visible_in_tree())

func _overflow() -> void:
	p.inventory.add("drevo", 14)
	p.inventory.add("ostep", 1)
	p.inventory.wear["ostep"] = 3
	p.drop("ostep", 1)
	await ticks(3)
	var b: Node3D = get_nodes_in_group("loose")[0]
	p.inventory.add("kost", 4)
	b.interact(p)
	print("   bag ", p.inventory.items, " ground ", b.items, b.bag.wear)
	p.drop("drevo", 2)
	game.save_game()
	game.continue_game()
	await ticks(60)
	p = game.player
	print("   after reload bag ", p.inventory.items, " ground ", get_nodes_in_group("loose").map(func(n): return [n.items, n.bag.wear]))
