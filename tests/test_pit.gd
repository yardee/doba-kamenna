extends SceneTree
## The mammoth pit in the real main scene: digging, stakes, cover, falls, escape, help of the tribe, saving.
## HOME=/tmp/pit godot --headless --fixed-fps 60 --path . -s tests/test_pit.gd [-- _step ...]
const STEPS := ["_stick", "_sites", "_dig", "_ground", "_arm", "_paths", "_mammoth", "_pair", "_escape", "_small_game", "_player_falls", "_fatal_fall", "_hiding",
	"_spears", "_helpers", "_siege", "_no_siege", "_tribe_walks_round", "_save", "_save_trapped"]
const S := "user://save.json"

var game: Node
var p: Node3D
var w: Node3D
var fails := 0
var said := PackedStringArray()

func _initialize() -> void:
	await process_frame
	game = root.get_node("Game")
	var saved := FileAccess.get_file_as_string(S) if game.has_save() else ""
	game.message.connect(func(t: String, _k: String) -> void: said.append(t))
	var only := OS.get_cmdline_user_args()
	for step in STEPS if only.is_empty() else Array(only):
		print("== ", step)
		seed(7)
		game.new_game()
		await settle()
		await call(step)
		key(KEY_E, false)
		key(KEY_W, false)
	if saved != "":
		FileAccess.open(S, FileAccess.WRITE).store_string(saved)
	else:
		game.delete_save()
	print("PIT: %d failed" % fails)
	quit(1 if fails > 0 else 0)

func check(ok: bool, what: String) -> void:
	print("ok   " if ok else "FAIL ", what)
	fails += 0 if ok else 1

func settle() -> void:
	await ticks(30)
	p = game.player
	w = game.world
	game.animals.auto_spawn = false
	for a: Node3D in game.animals.living.duplicate():
		game.animals.living.erase(a)
		a.queue_free()
	game.animals.groups.clear()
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

func look(at: Vector3) -> void:
	var c: Vector3 = at - p.view.camera.global_position
	p.view.yaw = atan2(-c.x, -c.z)
	p.view.pitch = clampf(atan2(c.y, Vector2(c.x, c.z).length()), -1.1, 0.9)

func put(at: Vector3) -> void:
	p.global_position = w.ground_point(at.x, at.z) + Vector3.UP * 0.1
	p.velocity = Vector3.ZERO

func quiet_tribe() -> void:
	for m in game.tribe.members:
		m.set_physics_process(false)

## A place for a pit with free ground 26 m to both sides along x or z: [centre, direction].
func lane() -> Array:
	for r in range(0, 60):
		for k in 16:
			var at := Vector2(-52, 44) + Vector2.from_angle(k * TAU / 16.0) * r * 1.5
			var c := Vector2i(roundi(at.x), roundi(at.y))
			if w.pits.refusal(c) != "":
				continue
			for dir: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
				var free := true
				for s in range(-26, 27):
					for side: float in [-2.0, 0.0, 2.0]:
						var q := Vector3(c.x, 0, c.y) + dir * s + dir.cross(Vector3.UP) * side
						free = free and w.is_walkable(q.x, q.z)
				if free:
					return [Vector3(c.x, 0, c.y), dir]
	return []

func ready_pit(at: Vector3) -> Node3D:
	var pit: Node3D = w.pits.start(Vector2i(roundi(at.x), roundi(at.z)))
	pit.work(1000.0)
	pit.set_stakes(true)
	pit.set_cover(true)
	return pit

func hold_e(seconds: float) -> void:
	key(KEY_E, true)
	await ticks(int(seconds * 60.0))
	key(KEY_E, false)
	await ticks(10)

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

# --- making it ---

func _stick() -> void:
	p.inventory.add("klacek", 2)
	p.inventory.add("vlakno", 1)
	check(load("res://scripts/core/crafting.gd").craft("hul", [p.inventory]), "two sticks and bast make a digging stick")
	await tap(KEY_6)
	check(p.equipped == "hul", "key 6 takes it: '%s'" % p.equipped)
	check(p.hotbar == ["", "", "", "", "", "hul"], "hotbar %s" % [p.hotbar])

func _sites() -> void:
	var pits: Node3D = w.pits
	check(pits.refusal(Vector2i(0, -51)) != "", "not in the cave: " + pits.refusal(Vector2i(0, -51)))
	check(pits.refusal(Vector2i(0, -30)) != "", "not in front of the cave")
	var shore: Vector3 = w.nearest_shore(Vector3(-40, 0, 0))
	check(pits.refusal(Vector2i(roundi(shore.x), roundi(shore.z))) != "", "not at the river")
	var tree: Vector3 = w.nearest_resource("tree", Vector3(-52, 0, 44), 90.0).global_position
	check(pits.refusal(Vector2i(roundi(tree.x), roundi(tree.z))) != "", "not under a tree")
	for m: Vector2 in game.animals.MEADOWS:
		var n := 0
		for i in range(-14, 15, 2):
			for j in range(-14, 15, 2):
				n += int(pits.refusal(Vector2i(roundi(m.x) + i, roundi(m.y) + j)) == "")
		check(n > 10, "the mammoth meadow %s has room: %d places" % [m, n])
	var c: Vector3 = lane()[0]
	pits.start(Vector2i(roundi(c.x), roundi(c.z)))
	check(pits.refusal(Vector2i(roundi(c.x) + 5, roundi(c.z))) != "", "not into another pit")

func _dig() -> void:
	quiet_tribe()
	var l := lane()
	put(l[0] + l[1] * 3.4)
	await ticks(20)
	look(l[0])
	await ticks(20)
	check(not p.current_prompt.contains("jámu"), "no digging with bare hands: " + p.current_prompt)
	p.inventory.add("hul", 1)
	p.equip("hul")
	await ticks(20)
	check(p.current_prompt.begins_with("Kopat jámu"), "prompt: " + p.current_prompt)
	await hold_e(2.0)
	check(w.pits.list.is_empty(), "two seconds are not enough")
	await hold_e(5.3)
	check(w.pits.list.size() == 1, "the first layer makes a pit")
	if w.pits.list.is_empty():
		return
	var pit: Node3D = w.pits.list[0]
	check(not pit.is_dug() and pit.depth() > 0.1 and pit.depth() < 0.6, "shallow so far: %.2f m" % pit.depth())
	for i in 7:
		look(pit.global_position)
		await ticks(6)
		await hold_e(5.3)
	check(pit.is_dug() and is_equal_approx(pit.depth(), pit.DEPTH), "eight layers: %.2f m" % pit.depth())
	check(int(p.inventory.wear.get("hul", 0)) == 32, "the stick wears off: %s" % [p.inventory.wear])
	check(p.global_position.y > w.height_at(p.global_position.x, p.global_position.z) - 0.1, "the digger stands on the ground")

func ray(x: float, z: float) -> float:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 30, z), Vector3(x, -10, z), 1)
	var hit := root.world_3d.direct_space_state.intersect_ray(q)
	return hit["position"].y if hit else -INF

func _ground() -> void:
	var c: Vector3 = lane()[0]
	var before: float = w.height_at(c.x, c.z)
	var pit: Node3D = w.pits.start(Vector2i(roundi(c.x), roundi(c.z)))
	pit.work(1000.0)
	await ticks(3)
	check(absf(before - w.height_at(c.x, c.z) - pit.DEPTH) < 0.05, "height_at knows the hole: %.2f" % (before - w.height_at(c.x, c.z)))
	var worst := 0.0
	for i in range(-22, 23):
		for j in range(-22, 23):
			var x := c.x + i * 0.25 + 0.03
			var z := c.z + j * 0.25 + 0.04
			var r := Vector2(x - c.x, z - c.z).length()
			if r < pit.FLOOR - 0.1 or r > pit.RADIUS + 0.1:
				worst = maxf(worst, absf(ray(x, z) - w.height_at(x, z)))
	check(worst < 0.12, "no gaps between the pit and the land: %.3f" % worst)
	var px: Color = w._mask.get_pixel(roundi(c.x) + 150, roundi(c.z) + 150)
	check(px.r == 0.0 and px.a == 0.0, "no grass over the hole: %s" % px)
	check(not w.is_walkable(c.x, c.z), "nobody walks through an open pit")

func _arm() -> void:
	quiet_tribe()
	var l := lane()
	var pit: Node3D = w.pits.start(Vector2i(roundi(l[0].x), roundi(l[0].z)))
	pit.work(1000.0)
	put(l[0] + l[1] * 3.2)
	await ticks(20)
	look(pit.global_position)
	await ticks(20)
	check(p.current_prompt.contains("6 klacků") and p.prompt_key == "", "stakes need sticks: '%s' [%s]" % [p.current_prompt, p.prompt_key])
	p.inventory.add("klacek", 15)
	await ticks(20)
	check(p.prompt_key == "E", "stakes: '%s'" % p.current_prompt)
	await hold_e(4.3)
	check(pit.stakes and p.inventory.count("klacek") == 9, "six sticks for the stakes, %d left" % p.inventory.count("klacek"))
	await hold_e(4.3)
	check(pit.covered and p.inventory.count("klacek") == 1, "eight for the cover, %d left" % p.inventory.count("klacek"))
	check(w.is_walkable(l[0].x, l[0].z), "the cover looks like ground")
	check(absf(w.height_at(l[0].x, l[0].z) - w.gen.height_at(l[0].x, l[0].z)) < 0.2, "and lies level")

func _paths() -> void:
	var l := lane()
	var pit := ready_pit(l[0])
	for covered: bool in [true, false]:
		pit.set_cover(covered)
		var path: PackedVector3Array = w.find_path(w.ground_point(l[0].x, l[0].z) + l[1] * 14.0, w.ground_point(l[0].x, l[0].z) - l[1] * 14.0)
		var near := INF
		var from: Vector3 = l[0] + l[1] * 14.0
		for q in path:
			near = minf(near, Geometry3D.get_closest_point_to_segment(l[0], Vector3(from.x, 0, from.z), Vector3(q.x, 0, q.z)).distance_to(l[0]))
			from = q
		check(path.size() > 1 and near > pit.RADIUS, "paths go round a %s pit: %.1f m" % ["covered" if covered else "open", near])

# --- what falls in ---

func lure(l: Array) -> Node3D:
	put(l[0] - l[1] * 4.4)
	var m: Node3D = game.animals.spawn("mamut", l[0] + l[1] * 21.0)
	await ticks(20)
	m.take_damage(50.0, p)
	for i in 900:
		await physics_frame
		p.vitals.health = 100.0
		if m.state == "trapped" and m.hp < 500.0:
			break
	return m

func _mammoth() -> void:
	quiet_tribe()
	var l := lane()
	var pit := ready_pit(l[0])
	var m := await lure(l)
	check(m.state == "trapped", "the raging mammoth falls in: %s at %.1f m" % [m.state, flat(m.global_position, l[0])])
	check(absf(m.hp - 200.0) < 1.0, "badly hurt, %.0f left of 600" % m.hp)
	check(not pit.covered and not pit.stakes and pit.occupant == m, "the trap is used up")
	await ticks(60)
	check(m.global_position.y < w.gen.height_at(l[0].x, l[0].z) - 1.9 and flat(m.global_position, l[0]) < 0.6, "stands on the bottom")
	put(l[0] + m.forward() * 3.0)
	p.vitals.health = 100.0
	for i in 420:
		await physics_frame
		if p.vitals.health < 95.0:
			break
	check(p.vitals.health < 95.0, "lashes out at the edge: health %.0f" % p.vitals.health)
	check(not p.is_dead() and m.state == "trapped", "but stays in")
	m.take_damage(500.0, game.tribe.members[0])
	await ticks(150)
	check(m.is_carcass() and m.killed_by_player, "a kill in the pit belongs to the player")
	p.inventory.add("klin", 1)
	put(l[0] + l[1] * 3.0)
	await ticks(20)
	look(m.global_position + Vector3.UP * 1.5)
	await ticks(20)
	check(p.look_target() == m, "can be skinned from the edge: '%s'" % p.current_prompt)
	await hold_e(5.3)
	check(p.inventory.count("maso") > 10, "meat: %d" % p.inventory.count("maso"))

func _pair() -> void:
	quiet_tribe()
	var l := lane()
	ready_pit(l[0])
	var other: Node3D = game.animals.spawn("mamut", l[0] + l[1] * 24.0)
	var m := await lure(l)
	var both := [m, other]
	for i in 600:
		await physics_frame
		p.vitals.health = 100.0
	var trapped := both.filter(func(a: Node3D) -> bool: return a.state == "trapped")
	check(trapped.size() == 1, "one pit takes one mammoth: %s, %s" % [m.state, other.state])
	for a: Node3D in both:
		if not a in trapped:
			check(flat(a.global_position, l[0]) > 2.0 and a.brain._provoked > 0.0, "the other one rages around it: %.1f m" % flat(a.global_position, l[0]))

func _escape() -> void:
	quiet_tribe()
	var l := lane()
	var pit := ready_pit(l[0])
	var m := await lure(l)
	put(l[0] - l[1] * 24.0)
	m.pit_left = 3.0
	await ticks(120)
	check(m.state == "trapped", "still in")
	await ticks(240)
	check(m.state != "trapped" and flat(m.global_position, l[0]) > pit.RADIUS, "climbs out in the end: %s %.1f m" % [m.state, flat(m.global_position, l[0])])
	check(absf(m.global_position.y - w.height_at(m.global_position.x, m.global_position.z)) < 0.5, "back on the ground")
	check(pit.occupant == null, "and leaves the pit empty")

func walk_over(species: String, l: Array) -> Node3D:
	var a: Node3D = game.animals.spawn(species, l[0] + l[1] * 7.0)
	await ticks(3)
	a.brain.think_off = true
	a.go_to(w.ground_point(l[0].x - l[1].x * 7.0, l[0].z - l[1].z * 7.0), 2.0)
	await ticks(480)
	return a

func _small_game() -> void:
	quiet_tribe()
	put(Vector3(0, 0, -30))
	var l := lane()
	var pit := ready_pit(l[0])
	var hare := await walk_over("zajic", l)
	check(not hare.is_dead() and pit.covered, "a hare runs over the branches")
	var deer := await walk_over("jelen", l)
	check(deer.is_dead() and pit.occupant == deer, "a deer falls on the stakes: %s" % deer.state)
	check(deer.global_position.y < w.gen.height_at(l[0].x, l[0].z) - 1.9, "and lies at the bottom")

func _player_falls() -> void:
	quiet_tribe()
	var l := lane()
	var pit := ready_pit(l[0])
	put(l[0] + l[1] * 3.4)
	await ticks(20)
	p.view.yaw = atan2(l[1].x, l[1].z)
	p.vitals.health = 100.0
	key(KEY_W, true)
	await ticks(90)
	key(KEY_W, false)
	await ticks(60)
	check(not pit.covered and w.pits.holding(p.global_position) == pit, "the player breaks through")
	check(absf(p.vitals.health - 60.0) < 3.0, "the stakes hurt once: health %.0f" % p.vitals.health)
	await tap(KEY_SPACE)
	await ticks(90)
	check(w.pits.holding(p.global_position) == null and flat(p.global_position, l[0]) > pit.RADIUS, "Space climbs out: %.1f m" % flat(p.global_position, l[0]))
	put(l[0])
	p.global_position.y = w.height_at(l[0].x, l[0].z) + 0.1
	await ticks(30)
	check(p.current_prompt == "Vylézt z jámy", "prompt at the bottom: " + p.current_prompt)
	await tap(KEY_E)
	await ticks(90)
	check(w.pits.holding(p.global_position) == null and p.is_on_floor(), "E climbs out too")

func _fatal_fall() -> void:
	var l := lane()
	ready_pit(l[0])
	p.vitals.health = 30.0
	put(l[0])
	p.global_position.y += 0.3
	await ticks(60)
	check(p.is_dead() and p.vitals.last_cause == "jáma", "own stakes can kill: " + p.vitals.last_cause)
	check(not game.hud.EndScreen.cause_text("jáma").begins_with("Příčina"), "with a sentence of its own")

func _hiding() -> void:
	quiet_tribe()
	var l := lane()
	var pit: Node3D = w.pits.start(Vector2i(roundi(l[0].x), roundi(l[0].z)))
	pit.work(1000.0)
	put(l[0])
	var wolf: Node3D = game.animals.spawn("vlk", l[0] + l[1] * 9.0)
	await ticks(5)
	check(wolf.brain._out_of_reach(p), "a wolf does not reach to the bottom")

func _spears() -> void:
	quiet_tribe()
	var l := lane()
	ready_pit(l[0])
	var m := await lure(l)
	put(l[0] - l[1] * 8.0)
	p.inventory.add("ostep", 1)
	p.equip("ostep")
	await ticks(20)
	var before: float = m.hp
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_RIGHT
	e.pressed = true
	Input.parse_input_event(e)
	for i in 40:
		look(m.global_position + Vector3.UP * 2.5)
		await physics_frame
	var f := InputEventMouseButton.new()
	f.button_index = MOUSE_BUTTON_LEFT
	f.pressed = true
	Input.parse_input_event(f)
	await ticks(60)
	e.pressed = false
	f.pressed = false
	Input.parse_input_event(e)
	Input.parse_input_event(f)
	await ticks(240)
	check(is_equal_approx(m.hp, before - 50.0), "a thrown spear hits: %.0f -> %.0f" % [before, m.hp])
	var spears := get_nodes_in_group("loose")
	check(spears.size() == 1 and w.pits.holding(spears[0].global_position) == null, "and falls out at the edge, not under the beast")

# --- the tribe ---

func helper(at: Vector3) -> Node3D:
	quiet_tribe()
	var t: Node3D = game.tribe.members[0]
	t.set_physics_process(true)
	t.global_position = w.ground_point(at.x, at.z)
	t.vitals.food = 90.0
	t.vitals.water = 95.0
	t.set_job("nasleduj")
	return t

func _helpers() -> void:
	var l := lane()
	put(l[0] + l[1] * 5.0)
	var t := helper(l[0] + l[1] * 7.0)
	var pit: Node3D = w.pits.start(Vector2i(roundi(l[0].x), roundi(l[0].z)))
	var was: float = pit.labour
	await ticks(900)
	check(t.task == "dig" and pit.labour > was + 4.0, "whoever follows helps: %s %.1f -> %.1f" % [t.status_text(), was, pit.labour])
	pit.work(1000.0)
	await ticks(60)
	check(t.task == "follow", "then follows again: " + t.task)

func _siege() -> void:
	var l := lane()
	ready_pit(l[0])
	quiet_tribe()
	var m := await lure(l)
	put(l[0] - l[1] * 9.0)
	var t := helper(l[0] - l[1] * 11.0)
	t.bag.add("ostep", 1)
	var low := INF
	for i in 2400:
		await physics_frame
		low = minf(low, flat(t.global_position, l[0]) if m.state == "trapped" else INF)
		if m.is_dead():
			break
	check(m.is_dead(), "the helper finishes it off with a spear: %.0f left" % m.hp)
	check(low > 4.3 and not t.is_dead(), "from out of reach: %.1f m" % low)

func _no_siege() -> void:
	var l := lane()
	ready_pit(l[0])
	quiet_tribe()
	var m := await lure(l)
	put(l[0] - l[1] * 9.0)
	var other: Node3D = game.animals.spawn("mamut", l[0] + l[1] * 9.0)
	await ticks(5)
	other.brain.think_off = true
	other.state = "charge"
	other.target = p
	var t := helper(l[0] - l[1] * 11.0)
	t.bag.add("ostep", 1)
	var hp: float = m.hp
	await ticks(480)
	check(t.task != "siege" and m.hp == hp, "nobody throws while the other one rages: " + t.task)

func _tribe_walks_round() -> void:
	var l := lane()
	var pit := ready_pit(l[0])
	put(l[0] - l[1] * 9.0)
	var t := helper(l[0] + l[1] * 9.0)
	var low := INF
	for i in 900:
		await physics_frame
		low = minf(low, flat(t.global_position, l[0]))
	check(pit.covered and low > pit.RADIUS, "a follower goes round the trap: %.1f m" % low)
	check(flat(t.global_position, p.global_position) < 6.0, "and catches up")

# --- saving ---

func reload() -> void:
	check(game.save_game(), "saves")
	game.continue_game()
	await settle()

func _save() -> void:
	quiet_tribe()
	var l := lane()
	put(l[0] + l[1] * 6.0)
	ready_pit(l[0])
	var half: Node3D = w.pits.start(Vector2i(roundi(l[0].x + l[1].x * 14.0), roundi(l[0].z + l[1].z * 14.0)))
	half.work(12.0)
	var labour: float = half.labour
	await reload()
	check(w.pits.list.size() == 2, "both pits are back: %d" % w.pits.list.size())
	if w.pits.list.size() == 2:
		check(w.pits.list[0].covered and w.pits.list[0].stakes, "the first one armed")
		check(is_equal_approx(w.pits.list[1].labour, labour) and not w.is_walkable(l[0].x + l[1].x * 14.0, l[0].z + l[1].z * 14.0), "the other half dug")

func _save_trapped() -> void:
	quiet_tribe()
	var l := lane()
	ready_pit(l[0])
	var m := await lure(l)
	var hp: float = m.hp
	m.pit_left = -0.5
	check(game.save_game(), "saves")
	check(m.save_data()["pit_left"] > 0.0, "a climbing one starts its climb again")
	m.pit_left = 60.0
	check(game.save_game(), "saves in the pit")
	game.continue_game()
	await ticks(60)
	w = game.world
	var found: Array = game.animals.living.filter(func(a: Node3D) -> bool: return a.state == "trapped")
	check(found.size() == 1 and is_equal_approx(found[0].hp, hp), "the mammoth is still in the pit")
	if found.size() == 1:
		check(w.pits.list[0].occupant == found[0] and found[0].global_position.y < w.gen.height_at(l[0].x, l[0].z) - 1.9, "at the bottom")
