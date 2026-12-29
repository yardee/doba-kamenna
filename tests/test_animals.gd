extends Node3D
## Wildlife checks in the real game. A player death would delete user://save.json, so his health is kept up.
## godot --headless --fixed-fps 60 --path . tests/test_animals.tscn -- logic
## godot --headless --fixed-fps 60 --path . tests/test_animals.tscn -- soak <first day> <last day> [immortal]

const SYSTEMS := ["world/world", "world/sky", "fire/fire", "animals/animal_manager", "tribe/tribe", "player/player"]
const KEYS := ["world", "sky", "fire", "animals", "tribe", "player"]
const Species = preload("res://scripts/animals/species.gd")

var failed := 0
var checks := 0

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var mode := args[0] if args.size() > 0 else "logic"
	Game.reset()
	if mode == "soak":
		Game.day = int(args[1])
	for i in KEYS.size():
		var node: Node3D = load("res://scripts/%s.gd" % SYSTEMS[i]).new()
		Game.set(KEYS[i], node)
		if KEYS[i] == "fire":
			node.position = Game.world.FIRE_POS
		elif KEYS[i] == "player":
			node.position = Game.world.PLAYER_SPAWN
		add_child(node)
	Game.set_state("playing")
	await _frames(5)
	if mode == "soak":
		await _soak(int(args[2]), args.has("immortal"))
	else:
		await _logic()
	print("RESULT ", "OK" if failed == 0 else "FAILED %d" % failed, " checks ", checks)
	get_tree().quit(1 if failed else 0)

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failed += 1
	print("  ok   " if ok else "  FAIL ", what)

func _frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _seconds(s: float) -> void:
	await _frames(int(s * 60.0))

func _soak(last_day: int, immortal: bool) -> void:
	var m := Game.animals
	var seen := {}
	var spots := {}
	var max_living := 0
	var counts := {}
	var tick_us := 0
	var last_day_seen := 0
	var samples := 0
	var below := 0
	var illegal := 0
	var stuck := {}
	var off_grid := 0
	var in_lit_ring := 0
	var damage := {}
	var member_deaths := {}
	Game.message.connect(func(t: String, k: String) -> void: print("    [%d %.1f] %s: %s" % [Game.day, Game.hour, k, t]) if k in ["danger", "warn"] and not "Oheň" in t else null)
	var wall := Time.get_ticks_msec()
	while Game.day <= last_day and Game.state != "dead":
		await _frames(30)
		samples += 1
		if immortal:
			Game.player.vitals.health = 100.0
			for t: Node3D in Game.tribe.members:
				if is_instance_valid(t) and t.vitals:
					if t.vitals.health < 50.0:
						t.vitals.health = 100.0
		if immortal:
			for v: RefCounted in [Game.player.vitals]:
				v.food = 90.0; v.water = 90.0; v.warmth = 90.0
		if Game.day != last_day_seen:
			last_day_seen = Game.day
			print("  day %d winter %.2f living %d groups %d carcasses %d wall %.1fs fps-phys %.2f ms" % [Game.day, Game.winter(), m.living.size(), m.groups.size(), m.carcasses.size(),
				(Time.get_ticks_msec() - wall) / 1000.0, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0])
		max_living = maxi(max_living, m.living.size())
		for a: Node3D in m.living:
			var id := a.get_instance_id()
			var p := a.global_position
			if not seen.has(id):
				seen[id] = true
				counts[a.species] = int(counts.get(a.species, 0)) + 1
				if m._hostile(a.species) and a.state_time < 1.0 and (p.distance_to(Game.player.global_position) < 57.0 or p.distance_to(Game.world.CAVE_ENTRANCE) < 42.0):
					illegal += 1
					print("  ILLEGAL spawn ", a.species, p)
			if absf(p.y - Game.world.height_at(p.x, p.z)) > 0.9:
				below += 1
				print("  OFF GROUND ", a.species, " ", p, " ground ", Game.world.height_at(p.x, p.z), " lod ", a.lod)
			if not Game.world.is_walkable(p.x, p.z):
				off_grid += 1
			if a.is_predator() and Game.fire.is_lit() and p.distance_to(Game.world.FIRE_POS) < 10.5:
				in_lit_ring += 1
			var e: Array = spots.get(id, [p, 0.0])
			if a.moving and p.distance_to(e[0]) < 0.6:
				e[1] = float(e[1]) + 0.5
				if float(e[1]) > 8.0:
					stuck[a.species + "/" + a.state] = int(stuck.get(a.species + "/" + a.state, 0)) + 1
					if float(e[1]) < 8.6:
						print("  STUCK ", a.species, " ", a.state, " at ", p, " goal ", a.goal, " path ", a._path.size(), "/", a._path_i, " walk ", Game.world.is_walkable(p.x, p.z), " speed ", a.want_speed)
			else:
				e = [p, 0.0]
			spots[id] = e
	print("spawned ", counts, " max living ", max_living, " samples ", samples, " off grid ", off_grid, " in ring ", in_lit_ring)
	print("stuck ", stuck, " state ", Game.state, " day ", Game.day, " killed ", Game.stats, " tribe alive ", Game.tribe.alive_count(), " player hp ", Game.player.vitals.health)
	check(below == 0, "nobody leaves the ground")
	check(illegal == 0, "no hostile spawns near the player or the cave")
	check(stuck.is_empty(), "nobody is stuck for more than 8 s")
	check(max_living <= m.MAX_LAND, "population stays within the cap")
	check(in_lit_ring <= samples / 100, "predators stay out of the lit ring")
	for f: Node3D in m.fish:
		if f.visible and Game.world.water_depth(f.position.x, f.position.z) < 0.15:
			check(false, "fish on land")

func _clear() -> void:
	var m := Game.animals
	m.auto_spawn = false
	for a: Node3D in m.living + m.carcasses:
		m.remove_child(a)
		a.queue_free()
	m.living.clear()
	m.carcasses.clear()
	m.groups.clear()

func _put_player(at: Vector3) -> void:
	Game.player.global_position = Game.world.ground_point(at.x, at.z) + Vector3.UP * 0.1
	Game.player.velocity = Vector3.ZERO
	Game.player.vitals.health = 100.0
	Game.player.vitals.dead = false

func _hide_tribe() -> void:
	for t: Node3D in Game.tribe.members:
		t.process_mode = Node.PROCESS_MODE_DISABLED
		t.global_position = Game.world.FIRE_POS + Vector3(2, 0.2, 2)
		t.vitals.health = 100.0

func _logic() -> void:
	var m := Game.animals
	var w := Game.world
	var p := Game.player
	print("initial: ", m.living.map(func(a: Node3D) -> String: return a.species), " fish ", m.fish.size())
	for a: Node3D in m.living:
		if a.species in ["vlk", "medved", "lev", "divocak"]:
			check(false, "day 1 has no " + a.species)
	check(m.nearest(p.global_position, 300.0, ["mamut"] as Array[String]) != null, "mammoths are there on day 1")
	_hide_tribe()
	_clear()
	var field: Vector3 = w.random_land_point(w.ground_point(-50, 44), 0.0, 4.0)

	print("hare")
	_put_player(field)
	var hare: Node3D = m.spawn("zajic", field + Vector3(4, 0, 0))
	await _seconds(4.0)
	check(hare.global_position.distance_to(p.global_position) > 14.0, "hare runs away (%.1f m, %s)" % [hare.global_position.distance_to(p.global_position), hare.state])

	print("deer herd")
	_clear()
	var herd: Array[Node3D] = []
	for i in 4:
		herd.append(m.spawn("jelen", w.random_land_point(field, 11.0, 15.0)))
	check(m.groups.size() == 1, "neighbours join one herd")
	await _seconds(1.0)
	herd[0].take_damage(20.0, p)
	await _seconds(0.4)
	var fleeing := herd.filter(func(a: Node3D) -> bool: return a.state == "flee").size()
	check(fleeing >= 3, "one wounded deer alarms the herd (%d of 4)" % fleeing)
	await _seconds(6.0)
	check(herd[1].global_position.distance_to(p.global_position) > 30.0, "deer got away (%.1f m)" % herd[1].global_position.distance_to(p.global_position))

	print("carcass")
	var before := int(Game.stats["killed"])
	var deer := herd[0]
	deer.take_damage(100.0, p)
	check(deer.is_dead() and deer.is_carcass() and deer.is_in_group("interactable"), "deer becomes a carcass")
	check(int(Game.stats["killed"]) == before + 1, "kill counted")
	check(m.nearest(deer.global_position, 1.0) != deer, "nearest() ignores carcasses")
	p.inventory.load_data({"items": {}})
	check(deer.hold_time(p) == 0.0 and "klín" in deer.get_prompt(p), "needs a hand axe: " + deer.get_prompt(p))
	deer.interact(p)
	check(p.inventory.count("maso") == 0, "nothing without a hand axe")
	p.inventory.load_data({"items": {"klin": 1, "kamen": 15}})
	check(deer.hold_time(p) == 2.5, "held for 2.5 s: " + deer.get_prompt(p))
	deer.interact(p)
	var took: int = p.inventory.count("maso")
	check(took > 0 and took + int(deer.loot.get("maso", 0)) == 8 and deer.is_carcass(), "the rest stays: took %d, left %s" % [took, deer.loot])
	p.inventory.load_data({"items": {"klin": 1}})
	deer.interact(p)
	check(not deer.is_carcass() and p.inventory.count("kost") > 0, "second visit empties it")
	var other := herd[1]
	other.take_damage(500.0, null)
	check(int(Game.stats["killed"]) == before + 1, "kills by others are not counted")
	var all: Dictionary = other.butcher()
	check(all.get("maso", 0) == 8 and other.butcher().is_empty(), "butcher() works once")
	herd[2].take_damage(500.0, null)
	Game.day += 1
	Game.hour += 1.0
	await _seconds(1.0)
	check(herd[2].spoiled and not herd[2].loot.has("maso"), "meat spoils after a day")
	Game.day -= 1
	Game.hour -= 1.0

	print("wolves")
	_clear()
	Game.day = 4
	Game.hour = 22.5
	_put_player(field)
	var wolves: Array[Node3D] = []
	var den: Vector3 = w.random_land_point(field, 15.0, 18.0)
	for i in 3:
		wolves.append(m.spawn("vlk", w.random_land_point(den, 0.0, 4.0)))
	var circled := 0
	var at_once := 0
	var most_at_once := 0
	var danger := 0.0
	var first_hit := -1.0
	for i in 60 * 40:
		await get_tree().physics_frame
		at_once = 0
		for a in wolves:
			circled += int(a.state == "circle")
			at_once += int(a.state in ["windup", "attack"])
		most_at_once = maxi(most_at_once, at_once)
		if i % 300 == 0 and OS.get_cmdline_user_args().has("trace"):
			print("    ", m.people.size(), m.wolf_boldness(), wolves[0].group["mode"], wolves[0].group["rest"], " lead ", wolves[0].brain._leads(), wolves.map(func(q: Node3D) -> String: return "%s d%.1f n%.2f " % [q.state, q.flat_distance(p.global_position), q.brain.notices(p)]), wolves[0].brain._out_of_reach(p))
		danger = maxf(danger, m.danger_level())
		if first_hit < 0.0 and p.vitals.health < 95.0:
			first_hit = i / 60.0
		if p.vitals.health < 40.0:
			p.vitals.health = 100.0
	check(circled > 300, "wolves circle (%d wolf ticks)" % circled)
	check(most_at_once == 1, "one wolf attacks at a time (max %d)" % most_at_once)
	check(first_hit > 2.5, "first bite only after a warning (%.1f s)" % first_hit)
	check(danger > 0.5, "danger_level rises (%.2f)" % danger)
	check(m.predator_near(p.global_position, 20.0), "predator_near")
	wolves[0].take_damage(100.0, p)
	wolves[1].take_damage(100.0, p)
	await _seconds(3.0)
	check(wolves[2].state == "flee", "the last wolf flees (%s)" % wolves[2].state)

	print("wolves and fire")
	_clear()
	_put_player(w.FIRE_POS + Vector3(-2.5, 0, 2.0))
	wolves.clear()
	for i in 3:
		wolves.append(m.spawn("vlk", w.random_land_point(w.CAVE_ENTRANCE + Vector3(0, 0, 18), 0.0, 5.0)))
	Game.fire.fuel = 600.0
	wolves[0].brain._start_hunt(p)
	var closest := INF
	for i in 60 * 18:
		await get_tree().physics_frame
		for a in wolves:
			closest = minf(closest, a.global_position.distance_to(w.FIRE_POS))
	check(closest > 11.0, "a burning fire keeps them out (closest %.1f m)" % closest)
	Game.fire.extinguish()
	Game.hour = 22.5
	wolves[0].brain._start_hunt(p)
	p.vitals.health = 100.0
	var hurt := false
	for i in 60 * 25:
		await get_tree().physics_frame
		hurt = hurt or p.vitals.health < 92.0
		p.vitals.health = maxf(p.vitals.health, 60.0)
		for a in wolves:
			closest = minf(closest, a.global_position.distance_to(w.FIRE_POS))
	check(closest < 6.0 and hurt, "without fire they come in (closest %.1f m, bitten %s)" % [closest, hurt])
	Game.fire.ignite()
	Game.fire.fuel = 600.0
	for i in 24:
		await _seconds(0.5)
		if OS.get_cmdline_user_args().has("trace"):
			print("    t ", i * 0.5, wolves.map(func(q: Node3D) -> String: return "%s %.1f,%.1f v%.1f y%.2f b%.2f " % [q.state, q.global_position.x, q.global_position.z, q.speed, q.yaw, q._blocked]))
	closest = INF
	for a in wolves:
		print("    ", a.state, " ", a.global_position, " goal ", a.goal, " mov ", a.moving, " path ", a._path, a._path_i, " v ", a.speed, " tgt ", a.group["mode"])
		closest = minf(closest, a.global_position.distance_to(w.FIRE_POS))
	check(closest > 11.0, "a new fire drives them out (closest %.1f m)" % closest)

	print("bear")
	Game.hour = 12.0
	_clear()
	_put_player(field)
	p.vitals.health = 100.0
	var bear: Node3D = m.spawn("medved", w.random_land_point(field, 8.0, 10.0))
	var to_player: Vector3 = p.global_position - bear.global_position
	bear.yaw = atan2(-to_player.x, -to_player.z)
	var states: Array[String] = []
	for i in 60 * 70:
		await get_tree().physics_frame
		if states.has("attack"):
			break
		if states.is_empty() or states[-1] != bear.state:
			states.append(bear.state)
		p.vitals.health = maxf(p.vitals.health, 50.0)
	check(states.find("warn") >= 0 and states.find("charge") > states.find("warn"), "bear warns before it charges: %s" % [states])

	print("side step")
	for species: String in ["divocak", "vlk", "lev", "mamut", "medved"]:
		var landed := {true: 0, false: 0}
		for dodge: bool in [false, true]:
			for i in 6:
				_clear()
				_put_player(field)
				var b: Node3D = m.spawn(species, field + Vector3(0, 0, 2.5 + (2.0 if species == "mamut" else 0.0)))
				b.yaw = 0.0
				b.begin_attack(p)
				p.vitals.health = 100.0
				p.set_physics_process(false)
				for k in 100:
					await get_tree().physics_frame
					if dodge and b.state == "attack":
						p.global_position.x += 4.2 / 60.0
				p.set_physics_process(true)
				landed[dodge] += int(p.vitals.health < 95.0)
		var strafed := 0
		for i in 6:
			_clear()
			_put_player(field)
			var b: Node3D = m.spawn(species, field + Vector3(0, 0, 2.5 + (2.0 if species == "mamut" else 0.0)))
			b.yaw = 0.0
			p.set_physics_process(false)
			for k in 100:
				if k == 20:
					b.begin_attack(p)
				await get_tree().physics_frame
				p.global_position.x += 3.4 / 60.0
			p.set_physics_process(true)
			strafed += int(p.vitals.health < 95.0)
		print("    %s constant strafe hit %d/6" % [species, strafed])
		print("    %s hits standing %d/6, side stepping %d/6" % [species, landed[false], landed[true]])
		check(landed[false] >= 5, species + " hits a standing player")

	print("mammoth")
	_clear()
	_put_player(field)
	var pair: Array[Node3D] = []
	for i in 2:
		pair.append(m.spawn("mamut", w.random_land_point(field, 11.0, 14.0)))
	await _seconds(5.0)
	check(pair[0].state != "charge" and p.vitals.health > 95.0, "mammoth is peaceful")
	pair[0].take_damage(34.0, p)
	check(pair[1].state == "charge", "both get angry")
	p.vitals.health = 400.0
	var worst := 100.0
	for i in 60 * 15:
		await get_tree().physics_frame
		worst = minf(worst, p.vitals.health - 300.0)
		p.vitals.health = 400.0
	check(worst <= 50.0 and not p.is_dead(), "and devastate (%.0f hp left)" % worst)

	print("lion")
	_clear()
	_put_player(field)
	p.vitals.health = 100.0
	var lion: Node3D = m.spawn("lev", w.random_land_point(field, 34.0, 40.0))
	lion.hunger = 1.0
	states.clear()
	for i in 60 * 150:
		await get_tree().physics_frame
		if states.is_empty() or states[-1] != lion.state:
			states.append(lion.state)
		if i % 300 == 0 and OS.get_cmdline_user_args().has("trace"):
			print("    ", lion.state, " d ", lion.global_position.distance_to(p.global_position), " mov ", lion.moving, " n ", lion.brain.notices(p), " out ", lion.brain._out_of_reach(p), " hunger ", lion.hunger, " lead ", lion.brain._leads(), " grp ", lion.group["move_in"], " home ", lion.group["home"], " calm ", lion.brain._calm_until - lion.brain._time, " people ", m.people.size(), " player ", p.global_position)
		if p.vitals.health < 95.0:
			break
	check(states.has("stalk") and states.has("charge") and p.vitals.health < 95.0, "lion stalks, charges and hits: %s" % [states])

	print("save")
	_clear()
	for s: String in ["jelen", "mamut", "zajic"]:
		m.spawn(s, w.random_land_point(field, 5.0, 25.0))
	m.living[0].take_damage(1000.0, p)
	m.living[0].take_damage(100.0, p)
	var text := JSON.stringify(m.save_data())
	m.load_data(JSON.parse_string(text))
	await _frames(3)
	check(m.living.size() == 2 and m.carcasses.size() == 1 and absf(m.living[0].hp - 500.0) < 1.0, "population survives saving (%d living, %d dead)" % [m.living.size(), m.carcasses.size()])
	check(int(m.carcasses[0].loot.get("maso", 0)) == 8, "carcass keeps its loot")

	print("cost")
	_clear()
	for s: String in ["jelen", "jelen", "jelen", "jelen", "divocak", "divocak", "vlk", "vlk", "vlk", "vlk", "medved", "lev", "mamut", "mamut", "zajic", "zajic", "zajic", "zajic"]:
		m.spawn(s, w.random_land_point(field, 12.0, 30.0))
	var spent := 0
	var peak := 0
	for i in 600:
		await get_tree().physics_frame
		p.vitals.health = 100.0
		var from := Time.get_ticks_usec()
		m._physics_process(1.0 / 60.0)
		var us := Time.get_ticks_usec() - from
		spent += us
		peak = maxi(peak, us)
	print("    18 animals next to the player: average %.2f ms, peak %.2f ms per tick" % [spent / 600000.0, peak / 1000.0])
	check(spent / 600 < 3000, "18 close animals stay cheap")
	_clear()

	print("fish")
	var f: Node3D = m.fish[0]
	var caught := 0
	for i in 40:
		if f.catch_fish():
			caught += 1
			break
	check(caught == 1 and not f.visible and not f.catch_fish(), "a fish can be caught once")
	f.gone_for = 0.01
	await _frames(3)
	check(f.visible, "and comes back")
	for q: Node3D in m.fish:
		if w.water_depth(q.position.x, q.position.z) < 0.2:
			check(false, "fish in too shallow water at %s" % q.position)
	_put_player(w.nearest_shore(f.position))
	var gap: float = f.position.distance_to(p.global_position)
	f.scare(p.global_position)
	await _seconds(1.5)
	check(f.position.distance_to(p.global_position) > gap + 1.0, "a startled fish darts away")
