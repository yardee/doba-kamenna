extends Node3D
## Headless logic test of the hearth.
const Fire = preload("res://scripts/fire/fire.gd")
const Inventory = preload("res://scripts/core/inventory.gd")

class Hud extends CanvasLayer:
	var opened := 0
	func open_fire(_f) -> void:
		opened += 1

class Player extends Node3D:
	var inventory := Inventory.new()

var _failures := 0
var _said: Array[String] = []
var _outs := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		_failures += 1
		printerr("FAIL ", what)

func _ready() -> void:
	Game.message.connect(func(t, _k): _said.append(t))
	Game.reset()
	var hud := Hud.new()
	add_child(hud)
	Game.hud = hud
	var player := Player.new()
	add_child(player)
	var t := Time.get_ticks_usec()
	var fire := Fire.new()
	Game.fire = fire
	add_child(fire)
	print("fire build ms: ", (Time.get_ticks_usec() - t) / 1000.0)
	fire.went_out.connect(func(): _outs += 1)
	check(fire.is_lit() and fire.fuel == 240.0, "start")
	check(absf(fire.heat_at(fire.global_position) - 26.0) < 0.01, "heat centre")
	check(fire.heat_at(Vector3(9.1, 0, 0)) == 0.0 and fire.heat_at(Vector3(4, 0, 0)) > 5.0, "heat falloff")
	for s in ["title", "paused", "dead"]:
		Game.state = s
		fire._process(1.0)
	check(fire.fuel == 240.0, "no burn outside play")
	Game.state = "playing"
	Game.time_scale = 3.0
	fire._process(1.0)
	check(is_equal_approx(fire.fuel, 237.0), "time scale")
	Game.time_scale = 1.0
	Game.day = 10
	fire._process(1.0)
	check(is_equal_approx(fire.fuel, 237.0 - Fire.WINTER_BURN), "winter burn")
	Game.day = 1
	check(fire.add_fuel("drevo") and is_equal_approx(fire.fuel, 327.0 - Fire.WINTER_BURN), "add wood")
	check(not fire.add_fuel("kamen") and not fire.add_fuel("nic"), "stone does not burn")
	for i in 10:
		fire.add_fuel("drevo")
	check(fire.fuel == 600.0 and not fire.add_fuel("klacek"), "full")
	check(fire.cook("maso") == "maso_pecene" and fire.cook("ryba") == "ryba_pecena" and fire.cook("kost") == "", "cook")
	fire.interact(player)
	check(hud.opened == 1, "opens hud")
	fire.fuel = 91.0
	for i in 95:
		fire._process(1.0)
	check(_said.size() == 3 and _outs == 1, "two warnings and out: %s" % [_said])
	check(not fire.is_lit() and fire.heat_at(Vector3.ZERO) == 0.0 and fire.cook("maso") == "", "out")
	Game.stash.load_data({"items": {}})
	check(fire.hold_time(player) == 0.0 and fire.get_prompt(player) != "", "no ingredients")
	fire.interact(player)
	check(not fire.is_lit(), "cannot light from nothing")
	player.inventory.add("vlakno", 1)
	Game.stash.add("vlakno", 5)
	Game.stash.add("klacek", 1)
	check(fire.hold_time(player) == 6.0, "hold")
	fire.interact(player)
	check(fire.is_lit() and fire.fuel >= 60.0, "relit")
	check(player.inventory.count("vlakno") == 0 and Game.stash.count("vlakno") == 4 and Game.stash.count("klacek") == 0, "bag first, then stash")
	fire.fuel = 123.0
	var saved: Dictionary = JSON.parse_string(JSON.stringify(fire.save_data()))
	fire.extinguish()
	fire.load_data(saved)
	check(fire.is_lit() and fire.fuel == 123.0, "save and load")
	await get_tree().process_frame
	print("RESULT ", "OK" if _failures == 0 else "%d failures" % _failures)
	get_tree().quit(_failures)
