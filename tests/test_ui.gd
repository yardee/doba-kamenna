extends Node3D
## Headless: logic checks. Windowed: godot --path . --resolution 1600x900 res://tests/test_ui.tscn -- shots <prefix>
const Hud = preload("res://scripts/ui/hud.gd")
const Inventory = preload("res://scripts/core/inventory.gd")
const Vitals = preload("res://scripts/core/vitals.gd")
const Items = preload("res://scripts/core/items.gd")

class MockWorld extends Node3D:
	const CAVE_ENTRANCE := Vector3(0, 1, -8)
	func height_at(_x: float, _z: float) -> float:
		return 0.0
	func is_in_cave(_p: Vector3) -> bool:
		return true

class MockFire extends Node3D:
	signal went_out
	signal lit
	var fuel := 240.0
	func is_lit() -> bool:
		return fuel > 0.0
	func heat_at(_p: Vector3) -> float:
		return 26.0
	func add_fuel(id: String) -> bool:
		if fuel >= 590.0:
			return false
		fuel = minf(600.0, fuel + float(Items.prop(id, "fuel", 0.0)))
		return true
	func cook(id: String) -> String:
		return Items.prop(id, "cooks_to", "") if is_lit() else ""

class MockPlayer extends Node3D:
	signal damaged(amount: float)
	var inventory := Inventory.new(30.0)
	var vitals := Vitals.new()
	var equipped := "ostep"
	var hotbar := ["klin", "sekera", "ostep", "harpuna", "pochoden"]
	var current_prompt := ""
	var hold_progress := 0.0
	var aiming := false
	var torch := false
	var sleeping := false
	func is_dead() -> bool:
		return vitals.dead
	func equip(id: String) -> void:
		equipped = id
	func eat(id: String) -> void:
		if inventory.remove(id, 1):
			vitals.eat(id)
	func drop(id: String, n: int) -> void:
		inventory.remove(id, n)
	func is_torch_lit() -> bool:
		return torch
	func light_torch() -> void:
		torch = true
	func set_sleeping(on: bool) -> void:
		sleeping = on

class MockMan extends Node3D:
	var display_name := ""
	var vitals := Vitals.new()
	var job := "drevo"
	var status := ""
	func set_job(id: String) -> void:
		job = id
	func status_text() -> String:
		return status
	func is_dead() -> bool:
		return vitals.dead

class MockTribe extends Node3D:
	var members := []
	func alive_count() -> int:
		return members.filter(func(m) -> bool: return not m.is_dead()).size()

class MockAnimals extends Node3D:
	var wolf: Node3D
	func nearest(pos: Vector3, max_dist: float, _filter: Array[String] = []) -> Node3D:
		return wolf if wolf and wolf.position.distance_to(pos) <= max_dist else null

var hud: CanvasLayer
var fails := 0
var checks := 0
var _saved := ""

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	if Game.has_save():
		_saved = FileAccess.get_file_as_string(Game.SAVE_PATH)
	Game.reset()
	_scenery()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "shots":
		await _shots(args[1])
	elif args.size() > 0 and args[0] == "perf":
		await _perf()
	else:
		await _logic()
	if _saved != "":
		FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string(_saved)
	else:
		Game.delete_save()
	get_tree().quit(1 if fails > 0 else 0)

func _scenery() -> void:
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_SKY
	env.environment.sky = Sky.new()
	env.environment.sky.sky_material = ProceduralSkyMaterial.new()
	add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 40, 0)
	add_child(sun)
	for d in [[Vector3(200, 1, 200), Vector3(0, -0.5, 0), Color("6f7a3c")], [Vector3(30, 9, 8), Vector3(0, 4, -16), Color("7d7466")], [Vector3(3, 5, 3), Vector3(9, 2, 0), Color("5d4a30")], [Vector3(4, 7, 3), Vector3(-10, 3, -4), Color("66733a")]]:
		var m := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = d[0]
		m.mesh = b
		var mat := StandardMaterial3D.new()
		mat.albedo_color = d[2]
		m.material_override = mat
		m.position = d[1]
		add_child(m)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 3, 12)
	add_child(cam)
	Game.world = MockWorld.new()
	add_child(Game.world)

func _mocks() -> void:
	Game.fire = MockFire.new()
	add_child(Game.fire)
	Game.player = MockPlayer.new()
	Game.player.position = Vector3(2, 0, 2)
	add_child(Game.player)
	Game.animals = MockAnimals.new()
	add_child(Game.animals)
	Game.tribe = MockTribe.new()
	add_child(Game.tribe)
	for d in [["Bor", "drevo", "Nese dřevo do jeskyně"], ["Ura", "sber", "Sbírá bobule u potoka za velkým kamenem"], ["Tama", "ohen", "Hlídá oheň"], ["Kel", "lov", "Stopuje jelena"]]:
		var m := MockMan.new()
		m.display_name = d[0]
		m.job = d[1]
		m.status = d[2]
		Game.tribe.members.append(m)
		add_child(m)

func _new_hud() -> void:
	if hud:
		hud.queue_free()
		await get_tree().process_frame
	hud = Hud.new()
	Game.hud = hud
	add_child(hud)

func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout

func _key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame

func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		fails += 1
		push_error("FAIL " + what)
		print("FAIL ", what)

func _buttons(node: Node, text: String) -> Array:
	return node.find_children("*", "Button", true, false).filter(func(b) -> bool: return b.text == text)

func _logic() -> void:
	await _new_hud()
	await _wait(0.1)
	_check(hud.is_menu_open(), "title is shown")
	Game.set_state("playing")
	await _wait(0.3)
	_check(not hud.is_menu_open(), "playing without any system")
	hud.open_inventory()
	await _wait(0.1)
	_check(Game.state == "menu", "bag opens without a player")
	hud.close_menus()
	hud.open_fire(null)
	hud.open_tribesman(null)
	hud.open_stash()
	await _wait(0.1)
	hud.close_menus()
	_check(Game.state == "playing", "closed")

	_mocks()
	await _wait(0.4)
	await _key(KEY_TAB)
	_check(Game.state == "menu" and hud.is_menu_open(), "Tab opens bag")
	await _key(KEY_TAB)
	_check(Game.state == "playing" and not hud.is_menu_open(), "Tab closes bag")
	await _key(KEY_ESCAPE)
	_check(Game.state == "paused" and get_tree().paused, "Esc pauses")
	hud.open_controls()
	await _key(KEY_ESCAPE)
	_check(Game.state == "paused" and hud.is_menu_open(), "Esc leaves controls first")
	await _key(KEY_ESCAPE)
	_check(Game.state == "playing" and not get_tree().paused, "Esc resumes")

	var inv = Game.player.inventory
	inv.add("klacek", 3)
	await _wait(0.5)
	_check(hud._overlay.goals.is_done("sticks"), "goal sticks")
	inv.add("pazourek", 1)
	hud.open_inventory()
	await _wait(0.1)
	_check(hud._screen.sources().size() == 2, "stash counts near the fire")
	var made: int = Game.stats["crafted"]
	hud._screen._craft("klin")
	_check(inv.has("klin") and not Game.stash.has("pazourek"), "klin from bag and stash flint")
	_check(int(Game.stats["crafted"]) == made + 1, "crafted counted")
	hud._screen._craft("sekera")
	_check(int(Game.stats["crafted"]) == made + 1, "no craft without parts")
	Game.player.position = Vector3(30, 0, 0)
	_check(hud._screen.sources().size() == 1, "stash far away")
	Game.player.position = Vector3(2, 0, 2)
	hud._screen.selected = "bobule"
	inv.add("bobule", 5)
	await _wait(0.2)
	Game.player.vitals.food = 50.0
	_buttons(hud._screen, "Sníst")[0].pressed.emit()
	_check(inv.count("bobule") == 4 and Game.player.vitals.food > 50.0, "eat")
	await _wait(0.1)
	_buttons(hud._screen, "Zahodit vše")[0].pressed.emit()
	_check(inv.count("bobule") == 0, "drop all")
	hud.close_menus()

	hud.open_stash()
	await _wait(0.1)
	hud._screen._move(inv, Game.stash, "klacek", 1)
	_check(inv.count("klacek") == 2, "one to stash")
	hud._screen._move(Game.stash, inv, "klacek", 99999)
	_check(Game.stash.count("klacek") == 0, "all from stash")
	Game.stash.add("kamen", 60)
	hud._screen._move(Game.stash, inv, "kamen", 99999)
	_check(inv.weight() <= inv.max_weight() + 0.01 and Game.stash.count("kamen") > 0, "weight limit")
	hud._screen._dump()
	_check(inv.count("kamen") == 0 and inv.has("klin"), "dump keeps tools")
	hud.close_menus()

	Game.stash.add("maso", 3)
	Game.fire.fuel = 100.0
	hud.open_fire(Game.fire)
	await _wait(0.1)
	var sticks: int = Game.stash.count("klacek")
	hud._screen._feed("klacek", 5)
	_check(Game.stash.count("klacek") == sticks - 5 and absf(Game.fire.fuel - 225.0) < 1.0, "feed five")
	_check(hud._overlay.goals.is_done("feed"), "goal feed")
	hud._screen._cook("maso", 3)
	_check(inv.count("maso_pecene") == 3 and Game.stash.count("maso") == 0, "cook all")
	inv.add("pochoden", 1)
	hud._screen._light()
	_check(Game.player.torch and Game.state == "playing", "torch lit")

	hud.open_tribesman(Game.tribe.members[0])
	await _wait(0.1)
	hud._screen._assign("ryby")
	_check(Game.tribe.members[0].job == "ryby" and Game.state == "playing", "job assigned")

	Game.hour = 12.0
	_check(hud.sleep_blocker() != "", "no sleep at noon")
	Game.player.vitals.stamina = 10.0
	_check(hud.sleep_blocker() == "", "nap when exhausted")
	Game.hour = 21.0
	Game.day = 3
	Game.fire.fuel = 400.0
	_check(hud.sleep_blocker() == "", "sleep in the evening")
	Game.animals.wolf = Node3D.new()
	add_child(Game.animals.wolf)
	Game.animals.wolf.position = Vector3(12, 0, 2)
	_check(hud.sleep_blocker() != "", "no sleep near a wolf")
	Game.animals.wolf.position = Vector3(60, 0, 0)
	hud.start_sleep()
	_check(Game.player.sleeping and hud.is_menu_open(), "sleeping")
	await _wait(1.6)
	_check(Game.time_scale > 15.0, "time runs fast")
	Game.player.damaged.emit(5.0)
	_check(Game.time_scale == 1.0 and Game.state == "playing" and not Game.player.sleeping, "damage wakes")
	_check(Game.has_save(), "waking saves")
	hud.start_sleep()
	await _wait(1.0)
	Game.fire.fuel = 0.0
	Game.fire.went_out.emit()
	_check(not hud.is_sleeping() and Game.time_scale == 1.0, "fire out wakes")
	Game.fire.fuel = 400.0
	hud.start_sleep()
	await _wait(0.6)
	Game.animals.wolf.position = Vector3(6, 0, 2)
	await _wait(0.3)
	_check(not hud.is_sleeping(), "wolf wakes")
	Game.animals.wolf.position = Vector3(60, 0, 0)
	hud.start_sleep()
	await _wait(0.6)
	await _key(KEY_ESCAPE)
	_check(not hud.is_sleeping() and Game.state == "playing", "Esc wakes")
	Game.hour = 23.0
	hud.start_sleep()
	for i in 200:
		if not hud.is_sleeping():
			break
		await _wait(0.1)
	_check(Game.day == 4 and absf(Game.hour - 6.0) < 0.5, "wakes at six: day %d hour %.2f" % [Game.day, Game.hour])
	_check(hud._overlay.goals.is_done("sleep"), "goal sleep")

	Game.day = 14
	Game.hour = 23.95
	hud.start_sleep()
	await _wait(1.5)
	_check(hud.is_sleeping() and Game.day == 15, "winter ends while asleep")
	hud.wake("")
	await _wait(1.8)
	_check(Game.state == "paused" and hud.is_menu_open(), "celebration after waking")
	hud.finish_celebration()
	_check(Game.state == "playing", "play on")
	hud.open_stash()
	Game.end_game("vlk")
	_check(not hud.is_menu_open(), "death closes menus")
	await _wait(1.8)
	_check(hud.is_menu_open() and Game.state == "dead", "death screen")
	await _key(KEY_ESCAPE)
	hud.close_menus()
	_check(hud.is_menu_open() and Game.state == "dead", "death cannot be dismissed")
	print("UI: %d checks, %d failed" % [checks, fails])

func _snap(prefix: String, id: String, wait := 0.5) -> void:
	await _wait(wait)
	RenderingServer.force_draw(false)
	get_viewport().get_texture().get_image().save_png("res://shots/ui_%s_%s.png" % [prefix, id])

func _perf() -> void:
	await _new_hud()
	_mocks()
	Game.set_state("playing")
	Game.player.inventory.add("ostep", 1)
	for on in [false, true]:
		hud.visible = on
		hud.process_mode = PROCESS_MODE_ALWAYS if on else PROCESS_MODE_DISABLED
		await _wait(0.5)
		var rid := get_viewport().get_viewport_rid()
		RenderingServer.viewport_set_measure_render_time(rid, true)
		var sums := [0.0, 0.0, 0.0]
		for i in 240:
			await get_tree().process_frame
			sums[0] += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0 / 240.0
			sums[1] += RenderingServer.viewport_get_measured_render_time_cpu(rid) / 240.0
			sums[2] += RenderingServer.viewport_get_measured_render_time_gpu(rid) / 240.0
		print("hud %s: process %.2f ms, render cpu %.2f ms, gpu %.2f ms" % [on, sums[0], sums[1], sums[2]])

func _shots(prefix: String) -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://shots"))
	FileAccess.open(Game.SAVE_PATH, FileAccess.WRITE).store_string("{}")
	await _new_hud()
	await _snap(prefix, "title", 1.8)
	hud._screen._ask(true)
	await _snap(prefix, "confirm")
	hud.open_controls()
	await _snap(prefix, "controls")
	hud.close_controls()
	_mocks()
	var p = Game.player
	Game.set_state("playing")
	await _snap(prefix, "play_start", 0.6)
	p.inventory.load_data({"items": {"klacek": 7, "vlakno": 5, "pazourek": 1, "klin": 1, "ostep": 2, "pochoden": 1, "bobule": 14, "maso": 2, "ryba": 1, "kuze": 2, "kost": 3}, "wear": {"klin": 21, "ostep": 45}})
	p.vitals.load_data({"health": 82.0, "food": 61.0, "water": 18.0, "warmth": 47.0, "stamina": 70.0})
	Game.stash.load_data({"items": {"klacek": 23, "drevo": 8, "kamen": 6, "pazourek": 4, "vlakno": 9, "bobule": 31, "maso": 5, "ryba": 3, "maso_pecene": 4, "ryba_pecena": 2, "kost": 5, "kuze": 1, "sekera": 1, "harpuna": 1}})
	Game.tribe.members[1].vitals.food = 20.0
	Game.tribe.members[1].vitals.warmth = 20.0
	Game.tribe.members[1].vitals.health = 60.0
	Game.tribe.members[2].vitals.health = 22.0
	Game.tribe.members[3].vitals.hurt(200.0, "vlk")
	p.current_prompt = "Stáhnout jelena"
	p.hold_progress = 0.62
	p.aiming = true
	Game.hour = 16.5
	Game.day = 4
	Game.say("Sebral jsi klacek")
	Game.say("Vyrobeno: Oštěp", "good")
	Game.say("Oheň dohořívá, přilož.", "warn")
	Game.say("Vlci jsou u jeskyně!", "danger")
	await _snap(prefix, "play", 0.8)
	p.current_prompt = ""
	p.aiming = false
	Game.day = 9
	Game.hour = 22.5
	Game.fire.fuel = 0.0
	p.vitals.warmth = 8.0
	p.vitals.health = 14.0
	hud._pending_day = 7
	await _wait(2.0)
	p.damaged.emit(24.0)
	await _snap(prefix, "play_night", 0.1)
	Game.fire.fuel = 310.0
	p.vitals.warmth = 80.0
	p.vitals.health = 82.0
	hud._vignette.reset()
	hud.open_inventory()
	hud._screen.selected = "ostep"
	hud._screen.mark()
	await _snap(prefix, "bag", 1.6)
	hud.close_menus()
	hud.open_stash()
	await _snap(prefix, "stash")
	hud.close_menus()
	hud.open_fire(Game.fire)
	await _snap(prefix, "fire")
	hud.close_menus()
	hud.open_tribesman(Game.tribe.members[1])
	await _snap(prefix, "job")
	hud.close_menus()
	await _key(KEY_ESCAPE)
	await _snap(prefix, "pause")
	hud.close_menus()
	hud.start_sleep()
	await _snap(prefix, "sleep", 2.2)
	hud.wake("")
	Game.stats["killed"] = 7
	Game.stats["fish"] = 12
	Game.stats["crafted"] = 9
	Game.day = 15
	Game.winter_survived.emit()
	await _snap(prefix, "win", 2.5)
	hud.finish_celebration()
	Game.end_game("vlk")
	await _snap(prefix, "death", 4.4)
