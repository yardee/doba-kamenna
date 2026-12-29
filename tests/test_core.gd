extends SceneTree
## Run: godot --headless --path . -s tests/test_core.gd
const Items = preload("res://scripts/core/items.gd")
const Inventory = preload("res://scripts/core/inventory.gd")
const Crafting = preload("res://scripts/core/crafting.gd")
const Vitals = preload("res://scripts/core/vitals.gd")

var failed := 0
var passed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", what)

func _initialize() -> void:
	var inv = Inventory.new(5.0)
	check(inv.add("drevo", 5) == 2, "capacity limits wood to 2")
	check(not inv.remove("drevo", 3), "remove is all or nothing")
	check(inv.count("drevo") == 2, "failed remove keeps items")
	check(inv.add("nesmysl") == 0, "unknown item rejected")

	var bag = Inventory.new(30.0)
	var stash = Inventory.new(0.0)
	bag.add("klacek", 1)
	stash.add("pazourek", 1)
	check(not Crafting.craft("sekera", [bag, stash]), "axe needs fibre")
	stash.add("vlakno", 2)
	check(Crafting.craft("sekera", [bag, stash]), "axe crafted from bag and stash")
	check(bag.count("sekera") == 1 and bag.count("klacek") == 0 and stash.count("vlakno") == 0, "ingredients consumed")

	var broke := false
	for i in Items.prop("sekera", "durability"):
		broke = bag.use_tool("sekera")
	check(broke and bag.count("sekera") == 0, "axe breaks after its durability")

	var full = Inventory.new(1.0)
	full.add("kuze", 1)
	var skins = Inventory.new(0.0)
	skins.add("kuze", 2)
	skins.add("vlakno", 3)
	check(Crafting.craft("plast", [full, skins]) and skins.count("plast") == 1, "result falls through to stash")

	for r in Items.RECIPES:
		check(Items.DATA.has(r["id"]), "recipe result exists " + r["id"])
		for id in r["in"]:
			check(Items.DATA.has(id), "ingredient exists " + id)

	var warm = Vitals.new()
	warm.tick(60.0, 19.0)
	check(warm.warmth == 100.0 and warm.health == 100.0, "summer day is harmless")
	var cold = Vitals.new()
	var causes := []
	cold.died.connect(func(c): causes.append(c))
	for i in 400:
		cold.tick(1.0, -14.0)
	check(cold.dead and causes == ["zima"], "winter night without fire kills once")
	var coat = Vitals.new()
	coat.insulation = Items.prop("plast", "insulation")
	for i in 60:
		coat.tick(1.0, -1.0)
	check(coat.warmth > 90.0, "cloak makes a winter day bearable")
	var raw = Vitals.new()
	raw.food = 10.0
	raw.eat("maso")
	check(raw.food == 20.0 and raw.health == 92.0, "raw meat feeds and harms")

	print("passed %d, failed %d" % [passed, failed])
	quit(1 if failed else 0)
