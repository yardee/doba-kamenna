extends SceneTree
## Regression checks for playtest findings in player, HUD, fire and core, played in the real main scene.
## godot --headless --fixed-fps 60 --path . -s tests/test_fixes.gd [-- _step ...]
const Items = preload("res://scripts/core/items.gd")
const STEPS := ["_focus", "_focus_menu", "_focus_sleep", "_focus_loading", "_torch", "_wear", "_wear_break", "_goal", "_winter_goals", "_aim_menu", "_badges", "_rival_fire", "_dying", "_spring", "_keys",
	"_warn_sleep", "_last_spear", "_texts", "_end_text", "_reeds", "_skinning", "_close", "_leave", "_stone", "_cloak", "_picture"]
const S := "user://save.json"

var game: Node
var p: Node3D
var fails := 0
var said := PackedStringArray()

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game")
	game.pause_when_away = true
	var saved := FileAccess.get_file_as_string(S) if game.has_save() else ""
	game.message.connect(func(t: String, _k: String) -> void: said.append(t))
	var only := OS.get_cmdline_user_args()
	for step in STEPS if only.is_empty() else Array(only):
		print("== ", step)
		await fresh()
		await call(step)
		for c: Key in [KEY_E, KEY_W]:
			key(c, false)
		for b: MouseButton in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			mouse(b, false)
		root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	if saved != "":
		FileAccess.open(S, FileAccess.WRITE).store_string(saved)
	else:
		game.delete_save()
	print("FIXES: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	fails += 0 if ok else 1

func fresh() -> void:
	game.new_game()
	await ticks(30)
	p = game.player
	game.animals.process_mode = Node.PROCESS_MODE_DISABLED
	said.clear()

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

func aim(at: Vector3) -> void:
	var c: Vector3 = at - p.view.camera.global_position
	p.view.yaw = atan2(-c.x, -c.z)
	p.view.pitch = clampf(atan2(c.y, Vector2(c.x, c.z).length()), -1.1, 0.9)

func stand_by(n: Node3D, away := 1.3) -> void:
	p.global_position = game.world.ground_point(n.global_position.x + away, n.global_position.z) + Vector3.UP * 0.2
	for i in 4:
		await ticks(12)
		aim(n.global_position + Vector3.UP * 0.3)
	await ticks(10)

func away() -> void:
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)

func evening_by_fire() -> void:
	game.hour = 21.0
	p.global_position = game.fire.global_position + Vector3(0, 0.3, 2.0)
	await ticks(20)
	game.hud.start_sleep()
	await ticks(30)

func _focus() -> void:
	away()
	var h: float = game.hour
	await ticks(120)
	check(game.state == "paused" and is_equal_approx(game.hour, h), "switching to another app pauses: %s, clock moved %.2f h" % [game.state, game.hour - h])
	root.propagate_notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await tap(KEY_ESCAPE)
	check(game.state == "playing", "Esc plays on")
	p.take_damage(1000.0, null)
	away()
	await ticks(200)
	check(game.state == "dead", "a dying player is not paused: " + game.state)

func _focus_menu() -> void:
	game.hud.open_inventory()
	await ticks(3)
	away()
	await ticks(5)
	check(game.state == "paused", "pauses over the bag too: " + game.state)

func _focus_sleep() -> void:
	await evening_by_fire()
	away()
	await ticks(30)
	check(game.hud.is_sleeping(), "sleep goes on without focus")
	game.hud.wake("Vlk!", "danger")
	await ticks(5)
	check(game.state == "paused", "whoever wakes up unattended waits in the pause menu: " + game.state)

func _focus_loading() -> void:
	game.new_game()
	away()
	await ticks(60)
	p = game.player
	check(game.state == "paused", "focus lost while loading: " + game.state)

func _torch() -> void:
	p.inventory.add("pochoden", 1)
	p.light_torch()
	p.torch_left = 8.0
	await ticks(5)
	p.inventory.transfer("pochoden", 1, game.stash)
	p.inventory.add("pochoden", 1)
	p.light_torch()
	check(p.torch_left > 179.0, "a new torch burns for %.0f s" % p.torch_left)
	p.inventory.transfer("pochoden", 1, game.stash)
	check(game.stash.transfer("pochoden", 2, p.inventory) == 2 and p.torch_left < 8.0, "the burnt one comes back as it was: %.1f" % p.torch_left)
	check(p.inventory.durability_ratio("pochoden") < 0.1, "the bag knows it is nearly burnt")
	game.save_game()
	game.continue_game()
	await ticks(30)
	p = game.player
	check(p.torch_left < 8.0 and p.torch_left > 7.0, "and the save too: %.1f" % p.torch_left)
	p.light_torch()
	p.torch_left = 0.2
	await ticks(30)
	check(p.inventory.count("pochoden") == 1 and p.torch_left > 100.0, "the second torch is whole: %.0f" % p.torch_left)

func total(inv: RefCounted, id: String) -> int:
	var copy: RefCounted = inv.get_script().new(0.0)
	copy.load_data(inv.save_data())
	var n := 0
	while copy.has(id):
		copy.use_tool(id)
		n += 1
	return n

func _wear() -> void:
	p.inventory.add("ostep", 1)
	p.inventory.wear["ostep"] = 2
	game.stash.add("ostep", 1)
	game.stash.wear["ostep"] = 30
	p.inventory.transfer("ostep", 1, game.stash)
	check(game.stash.count("ostep") == 2 and total(game.stash, "ostep") == 32, "two worn spears keep 32 uses: %d" % total(game.stash, "ostep"))
	game.stash.transfer("ostep", 2, p.inventory)
	check(total(p.inventory, "ostep") == 32, "both ways: %d" % total(p.inventory, "ostep"))
	p.inventory.add("ostep", 1)
	p.drop("ostep", 1)
	p.drop("ostep", 1)
	await ticks(3)
	check(total(p.inventory, "ostep") == 50, "a whole one is left: %d" % total(p.inventory, "ostep"))
	game.save_game()
	game.continue_game()
	await ticks(30)
	p = game.player
	var b: Node3D = get_nodes_in_group("loose")[0]
	b.interact(p)
	check(p.inventory.count("ostep") == 3 and total(p.inventory, "ostep") == 82, "bundles keep every wear: %d" % total(p.inventory, "ostep"))
	p.take_item("ostep", 1, 7)
	check(total(p.inventory, "ostep") == 89, "a thrown spear too: %d" % total(p.inventory, "ostep"))

func _wear_break() -> void:
	var inv: RefCounted = p.inventory
	inv.load_data({"items": {"klin": 3}, "wear": {"klin": 1}, "spare": {"klin": [5]}})
	check(inv.use_tool("klin") and inv.count("klin") == 2 and int(inv.wear.get("klin", 60)) == 5, "after a break the next worn tool is on top")
	inv.remove("klin", 1)
	check(inv.count("klin") == 1 and total(inv, "klin") == 5, "removing takes the whole one first")
	inv.remove("klin", 1)
	inv.add("klin", 1)
	check(total(inv, "klin") == 60, "no wear left behind")

func _goal() -> void:
	var shore: Vector3 = game.world.nearest_shore(Vector3(0, 0, -20))
	p.global_position = shore + Vector3.UP * 0.2
	p.view.yaw = PI
	p.vitals.water = 96.0
	await ticks(30)
	check(p.current_prompt == "Napít se z řeky", "at the river: " + p.current_prompt)
	await tap(KEY_E)
	await ticks(120)
	check(game.hud._overlay.goals.is_done("drink"), "drinking with 96 water counts")

func _winter_goals() -> void:
	var g: Control = game.hud._overlay.goals
	for e: Array in g.LIST.slice(0, 8):
		g.complete(e[0])
	await ticks(30)
	check(not g.all_done() and not g.is_done("cloak"), "winter goals follow the first steps")
	p.inventory.add("plast", 1)
	game.stash.add("drevo", 30)
	game.stash.add("maso_pecene", 20)
	await ticks(40)
	check(g.is_done("cloak") and g.is_done("wood") and g.is_done("larder") and not g.is_done("cloaks"), "cloak, wood and food tick off")
	game.stash.add("plast", 4)
	await ticks(40)
	check(g.is_done("cloaks"), "cloaks for everybody")
	var lion: Node3D = game.animals.spawn("lev", game.world.ground_point(10, 30))
	await ticks(3)
	lion.take_damage(5000.0, p)
	await ticks(40)
	check(g.is_done("beast") and g.all_done(), "the big hunt")

func _aim_menu() -> void:
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	await ticks(10)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(20)
	check(p.model._aiming, "aims")
	await tap(KEY_TAB)
	mouse(MOUSE_BUTTON_RIGHT, false)
	await ticks(5)
	check(not p.aiming and not p.model._aiming, "opening the bag lowers the spear")

func _badges() -> void:
	var near := Vector3(0, 0, 20)
	var w: Node3D = game.world
	await stand_by(w.nearest_resource("deadwood", near, 200.0), 1.0)
	check(p.current_prompt == "Sebrat klacky" and p.prompt_key == "E", "sticks: E")
	var tree: Node3D = w.nearest_resource("tree", near, 200.0)
	await stand_by(tree, 1.4)
	check(p.look_target() == tree and p.prompt_key == "", "tree without an axe: no key, '%s'" % p.current_prompt)
	p.inventory.add("sekera", 1)
	p.equip("sekera")
	await ticks(20)
	check(p.look_target() == tree and p.prompt_key == "mouse", "tree with an axe: mouse, '%s'" % p.current_prompt)
	var bush: Node3D = w.nearest_resource("bush", near, 200.0)
	game.day = 9
	await stand_by(bush)
	check(p.look_target() == bush and p.prompt_key == "", "winter bush: no key, '%s'" % p.current_prompt)
	key(KEY_E, true)
	await ticks(30)
	check(p.hold_progress == 0.0, "nothing to hold on a bare bush: %.2f" % p.hold_progress)
	key(KEY_E, false)
	var hare: Node3D = game.animals.spawn("zajic", w.ground_point(10, 30))
	await ticks(3)
	hare.take_damage(5000.0, p)
	await stand_by(hare, 0.9)
	check(p.look_target() == hare and p.prompt_key == "", "carcass without a blade: no key, '%s'" % p.current_prompt)
	p.inventory.add("klin", 1)
	await ticks(20)
	check(p.prompt_key == "E", "carcass with a blade: E, '%s'" % p.current_prompt)

func quiet_tribe() -> void:
	for m in game.tribe.members:
		m.set_physics_process(false)
		m.remove_from_group("interactable")

func _rival_fire() -> void:
	game.fire.extinguish()
	quiet_tribe()
	game.stash.add("klacek", 3)
	game.stash.add("vlakno", 6)
	p.global_position = game.fire.global_position + Vector3(0, 0.3, 1.9)
	p.view.yaw = 0.0
	await ticks(20)
	key(KEY_E, true)
	await ticks(90)
	check(p.hold_progress > 0.1, "rubs")
	game.fire.ignite()
	await ticks(5)
	check(p.hold_progress == 0.0, "stops when somebody else lit it")
	await ticks(400)
	check(not game.hud.is_menu_open(), "and no menu opens by itself")

func _dying() -> void:
	game.save_game()
	p.take_damage(1000.0, null)
	await ticks(10)
	await tap(KEY_ESCAPE)
	check(game.state == "playing", "no pause while dying: " + game.state)
	await tap(KEY_TAB)
	check(not game.hud.is_menu_open(), "no bag while dying")
	check(not game.save_game() and not game.has_save(), "a dying man is not saved")
	await ticks(150)
	check(game.state == "dead", "then the end")
	check(not game.hud.EndScreen.cause_text("zranění").begins_with("Příčina"), "plain injuries have a sentence")

func _spring() -> void:
	game.save_game()
	game.day = 14
	game.hour = 23.95
	await ticks(200)
	check(game.state == "paused" and game.hud.is_menu_open(), "victory screen")
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(S))
	check(int(d["day"]) == 15, "victory is saved: day %d" % d["day"])

func _keys() -> void:
	for id in ["klin", "sekera", "ostep"]:
		p.inventory.add(id, 1)
	p.inventory.wear["klin"] = 1
	p.inventory.use_tool("klin")
	await tap(KEY_2)
	check(p.equipped == "sekera", "key 2 is the axe even without a hand axe: '%s'" % p.equipped)
	await tap(KEY_1)
	check(p.equipped == "sekera", "a missing tool changes nothing")
	await tap(KEY_3)
	check(p.equipped == "ostep", "key 3 is the spear")

func _warn_sleep() -> void:
	await evening_by_fire()
	p.vitals.food = 15.0
	await ticks(20)
	await tap(KEY_ESCAPE)
	await ticks(30)
	check("Kručí ti v břiše. Sežeň něco k jídlu." in said, "hunger that came in sleep is announced")

func _last_spear() -> void:
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	p.global_position = game.world.ground_point(6, -28) + Vector3.UP * 0.2
	await ticks(20)
	mouse(MOUSE_BUTTON_RIGHT, true)
	await ticks(20)
	mouse(MOUSE_BUTTON_LEFT, true)
	var punches := 0
	for i in 90:
		await physics_frame
		punches += int(p._swing == "attack")
	check(not p.inventory.has("ostep") and punches == 0, "no punching after the last spear: %d ticks" % punches)

func _texts() -> void:
	p.inventory.load_data({"items": {"ryba": 2}})
	p.vitals.food = 50.0
	p.eat_best()
	check("Máš jen syrové jídlo. Upeč ho na ohništi." in said, "raw fish is not meat")
	var text: String = load("res://scripts/ui/bag_menu.gd").describe(p.inventory, "pochoden")
	check(not text.contains(", Z") and text.contains(". Zapálíš"), "torch text: " + text)

func labels(n: Node) -> Array:
	var out := []
	if n is Label:
		out.append(n.text)
	for c in n.get_children():
		out += labels(c)
	return out

func _end_text() -> void:
	game.day = 3
	game.stats["killed"] = 1
	game.stats["fish"] = 2
	p.take_damage(1000.0, null)
	await ticks(260)
	var all := labels(game.hud._screen)
	check("dny v divočině" in all and "úlovek" in all and "ryby" in all and "výrobků" in all and "živí z tlupy" in all, "Czech plurals: %s" % [all])

func _reeds() -> void:
	quiet_tribe()
	var dry := 0
	for at: Vector2 in [Vector2(-24.6, 4.0), Vector2(-13.5, 8.9), Vector2(30.4, 11.3)]:
		p.global_position = game.world.ground_point(at.x, at.y) + Vector3.UP * 0.2
		p.vitals.water = 40.0
		var found := false
		for k in 12:
			p.view.yaw = k * TAU / 12.0
			await ticks(12)
			found = found or p.current_prompt == "Napít se z řeky"
		dry += 0 if found else 1
	check(dry == 0, "a thirsty player can drink on reedy banks, %d of 3 dry" % dry)
	p.vitals.water = 100.0
	var reed: Node3D = game.world.nearest_resource("reed", p.global_position, 60.0)
	await stand_by(reed, 0.8)
	check(p.current_prompt.begins_with("Trhat lýko"), "others still pick reeds: " + p.current_prompt)

func _skinning() -> void:
	p.inventory.add("klin", 1)
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	var deer: Node3D = game.animals.spawn("jelen", game.world.ground_point(10, 30))
	await ticks(3)
	deer.take_damage(5000.0, p)
	await stand_by(deer, 1.4)
	key(KEY_E, true)
	await ticks(40)
	check(p.hold_progress > 0.0 and p.model.held == "klin", "skins with the hand axe: %s" % p.model.held)
	key(KEY_E, false)
	await ticks(5)
	check(p.model.held == "ostep" and p.equipped == "ostep", "then the spear is back")

func _close() -> void:
	game.day = 2
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	check(game.has_save(), "closing the window saves")
	game.to_title()
	await ticks(30)
	game.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(S)) if game.has_save() else {}
	check(int(d.get("day", 0)) == 2, "closing the title keeps the save")

func _leave() -> void:
	game.day = 3
	await tap(KEY_ESCAPE)
	game.hud.leave_to_title()
	await ticks(60)
	game.hud.start_continue()
	await ticks(60)
	p = game.player
	check(game.state == "playing" and game.day == 3, "leaving to the menu keeps the progress: day %d" % game.day)

func _stone() -> void:
	var uses := 0
	for r: Dictionary in Items.RECIPES:
		uses += int(r["in"].has("kamen"))
	check(uses > 0, "stone is good for something")

func _cloak() -> void:
	var v: RefCounted = p.vitals.get_script().new()
	v.insulation = Items.prop("plast", "insulation")
	for i in 240:
		v.tick(1.0, -1.0)
	check(v.warmth < 85.0 and v.warmth > 30.0, "four minutes in the snow at noon in a cloak: warmth %.0f" % v.warmth)
	for i in 120:
		v.tick(1.0, 9.0 + 20.0)
	check(v.warmth > 95.0, "the fire warms him up again: %.0f" % v.warmth)

func _picture() -> void:
	var video: Script = load("res://scripts/ui/video.gd") if ResourceLoader.exists("res://scripts/ui/video.gd") else null
	check(video != null, "picture settings exist")
	if video == null:
		return
	check(video.scale_for(1, 900) == 1.0 and video.scale_for(1, 1964) < 0.7 and video.scale_for(0, 1964) == 1.0, "only large windows are scaled")
	video.set_mode(2, root)
	check(not root.find_world_3d().environment.ssao_enabled, "fast picture drops SSAO")
	video.set_mode(1, root)
	check(root.find_world_3d().environment.ssao_enabled, "balanced keeps it")
