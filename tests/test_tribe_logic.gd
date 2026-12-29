extends Node
## Contract and edge cases: godot --headless --fixed-fps 60 --path . tests/test_tribe_logic.tscn

const JOB_IDS := ["drevo", "kamen", "sber", "lov", "ryby", "ohen", "nasleduj", "odpocinek"]
var failed := 0
var main: Node3D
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

func claims_of(m: Node) -> int:
	var n := 0
	for r in Game.world.resources:
		if is_instance_valid(r.claimed_by) and r.claimed_by == m:
			n += 1
	return n

func _ready() -> void:
	seed(3)
	Game.reset()
	Game.pending = "new"
	main = load("res://scenes/main.tscn").instantiate()
	add_child(main)
	var spawner := Game.animals
	if spawner:
		Game.animals = null
		spawner.process_mode = Node.PROCESS_MODE_DISABLED
	var tribe := Game.tribe
	var bor: Node3D = tribe.members[0]
	var ura: Node3D = tribe.members[1]
	var tama: Node3D = tribe.members[2]
	var kel: Node3D = tribe.members[3]
	hold_player = Vector3(6.5, 3.2, -44.0)
	check(tribe.members.size() == 4 and tribe.alive_count() == 4, "four people")
	check(tribe.members.map(func(m) -> String: return m.display_name) == ["Bor", "Ura", "Tama", "Kel"], "names")
	check(bor.JOBS.keys().size() == 8 and JOB_IDS.all(func(j) -> bool: return bor.JOBS.has(j)), "all jobs")
	check(bor.is_in_group("tribe") and bor.is_in_group("interactable"), "groups")

	check(await until(func() -> bool: return bor.task == "gather" and bor._target != null, 20.0), "Bor goes for wood by himself")
	check(claims_of(bor) == 1, "claims exactly one resource")
	bor.set_job("odpocinek")
	check(claims_of(bor) == 0, "job change releases the claim")
	bor.set_job("drevo")
	await until(func() -> bool: return bor.task == "gather" and bor._target != null, 20.0)
	bor._start("flee")
	check(claims_of(bor) == 0, "flight releases the claim")
	bor._end_task()

	for m in tribe.members:
		m.set_job("odpocinek")
	Game.stash.load_data({"items": {"klacek": 10, "vlakno": 6, "maso": 2, "ostep": 1}})
	Game.fire.fuel = 40.0
	check(await until(func() -> bool: return Game.fire.fuel > 120.0, 40.0), "idle people save a dying fire (%.0f)" % Game.fire.fuel)
	Game.fire.extinguish()
	check(await until(func() -> bool: return Game.fire.is_lit(), 60.0), "and light a dead one")
	check(await until(func() -> bool: return Game.stash.count("maso_pecene") > 0, 90.0), "somebody cooks the raw meat")

	kel.set_job("nasleduj")
	hold_player = Game.world.ground_point(10.0, -18.0)
	check(await until(func() -> bool: return kel._flat_distance(hold_player) < 5.0, 40.0), "Kel follows")
	check(kel.bag.has("ostep") and not Game.stash.has("ostep"), "with the spear from the stash")
	hold_player = Vector3(0.0, 3.1, -36.0)
	await until(func() -> bool: return false, 0.5)
	var stood: Vector3 = Game.player.global_position
	hold_player = Vector3.INF
	var pushed := 0.0
	for i in 1800:
		if i % 300 == 0:
			for m in [ura, tama, bor]:
				m._start("drink" if i % 600 == 0 else "eat")
		await get_tree().physics_frame
		pushed = maxf(pushed, Vector2(Game.player.global_position.x - stood.x, Game.player.global_position.z - stood.z).length())
	hold_player = Game.player.global_position
	check(pushed < 0.3, "player in the cave mouth is not pushed (%.2f m)" % pushed)
	tama.set_job("kamen")
	Game.stash.load_data({"items": {"bobule": 40}})
	check(await until(func() -> bool: return Game.stash.count("kamen") + Game.stash.count("pazourek") > 0, 120.0), "stone comes home past the player in the mouth")

	Game.time_scale = 20.0
	tama.set_job("sber")
	check(await until(func() -> bool: return Game.stash.count("vlakno") > 0, 20.0), "work goes on in fast forward")
	Game.time_scale = 1.0
	await until(func() -> bool: return false, 0.3)
	for m in tribe.members:
		var ground: float = Game.world.height_at(m.global_position.x, m.global_position.z)
		check(absf(m.global_position.y - ground) < 0.6 and Game.world.is_walkable(m.global_position.x, m.global_position.z), "%s stands on the ground after fast forward" % m.display_name)

	var before: Dictionary = JSON.parse_string(JSON.stringify(tribe.save_data()))
	var kept := [ura.job, ura.vitals.food, ura.global_position]
	ura.vitals.food = 3.0
	ura.set_job("lov")
	ura.global_position = Vector3(20, 3, -20)
	tribe.load_data(before)
	check(ura.job == kept[0] and is_equal_approx(ura.vitals.food, kept[1]) and ura.global_position.distance_to(kept[2]) < 0.1, "save and load")
	check(tribe.members.all(func(m) -> bool: return claims_of(m) == 0), "load releases claims")

	bor.set_job("drevo")
	await until(func() -> bool: return bor.task == "gather" and bor._target != null, 30.0)
	bor.bag.add("klacek", 2)
	bor.take_damage(500.0, null)
	check(bor.is_dead() and tribe.alive_count() == 3 and claims_of(bor) == 0, "death releases the claim")
	check(bor.collision_layer == 0 and bor.get_prompt(Game.player) != "", "the body can be searched")
	bor.interact(Game.player)
	check(bor.bag.items.is_empty(), "and gives back what he carried")
	tribe.load_data(JSON.parse_string(JSON.stringify(tribe.save_data())))
	check(bor.is_dead() and tribe.alive_count() == 3, "death survives a save")
	Game.advance(500.0)
	await until(func() -> bool: return false, 0.2)
	check(not bor.model.visible and not bor.is_in_group("interactable"), "the body is gone later")

	print("FAILED %d" % failed if failed else "ALL OK")
	get_tree().quit(failed)
