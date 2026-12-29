extends Node
## People against winter, thirst and distance: godot --headless --fixed-fps 60 --path . tests/test_tribe_needs.tscn

var failed := 0
var hold_player := Vector3.INF

func check(ok: bool, what: String) -> void:
	print("  ok   " if ok else "  FAIL ", what)
	failed += 0 if ok else 1

func _physics_process(_d: float) -> void:
	if Game.player:
		Game.player.vitals.load_data({})
		if hold_player != Vector3.INF:
			Game.player.global_position = hold_player
			Game.player.velocity = Vector3.ZERO

func until(cond: Callable, seconds: float) -> bool:
	for i in int(seconds * 60.0):
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()

func at_home(jobs: Array) -> void:
	var tribe := Game.tribe
	for i in 4:
		var m: Node3D = tribe.members[i]
		m._end_task()
		m.job = jobs[i]
		m._idle_until = 0.0
		m.bag.load_data({})
		m.vitals.load_data({})
		m.global_position = tribe.seat_position(i)
		m.velocity = Vector3.ZERO

func clear_animals() -> void:
	var m := Game.animals
	m.auto_spawn = false
	for a: Node3D in m.living + m.carcasses:
		m.remove_child(a)
		a.queue_free()
	m.living.clear()
	m.carcasses.clear()
	m.groups.clear()

func beast(at: Vector3) -> Node3D:
	var a: Node3D = Game.animals.spawn("vlk", at)
	a.brain.think_off = true
	return a

func _ready() -> void:
	seed(7)
	Game.reset()
	Game.pending = "new"
	add_child(load("res://scenes/main.tscn").instantiate())
	clear_animals()
	var w := Game.world
	var tribe := Game.tribe
	hold_player = w.FIRE_POS + Vector3(3.5, 0.1, 2.0)

	print("a dead fire in winter")
	Game.day = 9
	Game.hour = 9.0
	Game.stash.load_data({"items": {"vlakno": 8, "bobule": 60}})
	at_home(["drevo", "ohen", "sber", "odpocinek"])
	Game.fire.fuel = 0.0
	Game.fire.extinguish()
	var out := func() -> int: return tribe.members.filter(func(m: Node3D) -> bool: return m.task == "gather" and m._kind in ["deadwood", "tree"]).size()
	check(await until(func() -> bool: return out.call() >= 3, 20.0), "they go for wood together (%d)" % out.call())
	check(await until(func() -> bool: return Game.fire.is_lit() and Game.fire.fuel > 60.0, 170.0), "and the fire burns again (%.0f)" % Game.fire.fuel)

	print("near piles used up")
	at_home(["drevo", "ohen", "sber", "odpocinek"])
	for r: Node3D in w.by_kind["deadwood"]:
		if r.position.distance_to(w.CAVE_ENTRANCE) < 52.0 and not r.is_depleted():
			r.harvest("")
	Game.hour = 9.0
	Game.stash.load_data({"items": {"vlakno": 8, "bobule": 60}})
	Game.fire.extinguish()
	check(await until(func() -> bool: return Game.stash.count("klacek") > 0 or Game.fire.is_lit(), 170.0), "somebody warm walks further")

	print("nothing to eat in winter")
	Game.hour = 9.0
	at_home(["drevo", "ohen", "odpocinek", "odpocinek"])
	Game.fire.ignite()
	Game.fire.fuel = 600.0
	Game.stash.load_data({"items": {"klacek": 40}})
	tribe.members[2].vitals.food = 25.0
	check(await until(func() -> bool: return tribe.members[2].task == "fish", 20.0), "the hungry one goes fishing (%s)" % tribe.members[2].task)

	print("thirst and a wolf")
	Game.day = 3
	for k in 2:
		clear_animals()
		at_home(["odpocinek", "odpocinek", "odpocinek", "odpocinek"])
		Game.hour = 10.0
		var tama: Node3D = tribe.members[2]
		var shore: Vector3 = w.nearest_shore(w.CAVE_ENTRANCE + Vector3(1.5, 0, 22.0))
		beast(w.ground_point(11, -27) if k == 0 else shore + Vector3(0, 0, -3))
		tama.vitals.water = 20.0
		check(await until(func() -> bool: return tama.vitals.water > 60.0, 100.0), "%s: she drinks (%.0f, %s)" % ["wolf in the yard" if k == 0 else "wolf at the shore", tama.vitals.water, tama.task])
	clear_animals()

	print("a follower far away")
	at_home(["odpocinek", "odpocinek", "odpocinek", "nasleduj"])
	Game.stash.load_data({"items": {"ostep": 1, "bobule": 40}})
	Game.hour = 10.0
	hold_player = w.ground_point(40, 60)
	var kel: Node3D = tribe.members[3]
	check(await until(func() -> bool: return kel._flat_distance(hold_player) < 60.0, 60.0) and kel.bag.has("ostep"), "takes the spear and comes (%.0f m, spear %s)" % [kel._flat_distance(hold_player), kel.bag.has("ostep")])

	print("FAILED %d" % failed if failed else "ALL OK")
	get_tree().quit(failed)
