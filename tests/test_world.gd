extends Node3D
## Headless checks: godot --headless --path . tests/test_world.tscn

var fails := 0
var w: Node3D

func check(ok: bool, text: String) -> void:
	if not ok:
		fails += 1
	print(("ok   " if ok else "FAIL ") + text)

func path_len(p: PackedVector3Array) -> float:
	var l: float = w.PLAYER_SPAWN.distance_to(p[0]) if p.size() else 0.0
	for i in range(1, p.size()):
		l += p[i].distance_to(p[i - 1])
	return l

## Longest climb and closest wall along a path, sampled finely.
func path_sound(from: Vector3, p: PackedVector3Array) -> bool:
	var space := get_world_3d().direct_space_state
	var ball := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.3
	ball.shape = cap
	ball.collision_mask = 1
	var last := from
	for q in p:
		var n := int(last.distance_to(q) / 0.4) + 1
		for i in n:
			var s := last.lerp(q, float(i) / n)
			s.y = w.height_at(s.x, s.z)
			ball.transform = Transform3D(Basis.IDENTITY, s + Vector3(0, 1.15, 0))
			var hit := space.intersect_shape(ball, 1)
			if not hit.is_empty():
				print("     blocked at ", s, " by ", hit[0].collider.name, " kind ", hit[0].collider.get("kind"))
				return false
		last = q
	return true

func _ready() -> void:
	w = load("res://scripts/world/world.gd").new()
	Game.world = w
	add_child(w)
	print("build ", w.build_ms)
	var sky: Node3D = load("res://scripts/world/sky.gd").new()
	Game.sky = sky
	add_child(sky)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var space := get_world_3d().direct_space_state

	var worst := 0.0
	var where := Vector3.ZERO
	var bad := 0
	for i in 6000:
		var x := randf_range(-134, 134)
		var z := randf_range(-134, 134)
		if w.gen.in_patch(x, z) and w.gen.surface_at(x, z) > 3.8:
			continue
		var h: float = w.height_at(x, z)
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, h + 1.2, z), Vector3(x, h - 3.0, z), 1)
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			bad += 1
			continue
		if hit.collider.name != "Ground" or hit.normal.y < 0.2:
			continue
		var e := absf(hit.position.y - h)
		if e > 0.08 and hit.position.y > h + 0.3:
			continue
		if e > worst:
			worst = e
			where = hit.position
	check(bad == 0 and worst < 0.15, "terrain height matches collision (worst %.3f at %s, holes %d)" % [worst, where, bad])

	worst = 0.0
	var inside := 0
	var low := INF
	for i in 3000:
		var x := randf_range(-9, 9)
		var z := randf_range(-62, -37)
		if w.gen.cave_clear(x, z) < 0.5:
			continue
		var h: float = w.height_at(x, z)
		var down := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, h + 1.2, z), Vector3(x, h - 2.0, z), 1))
		var up := space.intersect_ray(PhysicsRayQueryParameters3D.create(Vector3(x, h + 1.0, z), Vector3(x, h + 25.0, z), 1))
		if down.is_empty():
			bad += 1
			print("     no floor ", x, " ", z, " h ", h)
		elif down.collider.name == "Ground" and w.gen.cave_clear(x, z) > 1.1:
			if absf(down.position.y - h) > 0.15:
				print("     floor ", x, " ", z, " h ", h, " hit ", down.position.y)
			worst = maxf(worst, absf(down.position.y - h))
		if w.is_in_cave(Vector3(x, h, z)):
			inside += 1
			if up.is_empty() and z < -42.0:
				bad += 1
				print("     no ceiling ", x, " ", z, " surf ", w.gen.surface_at(x, z))
			elif not up.is_empty() and Vector2(x, z + 51.0).length() < 4.5:
				low = minf(low, up.position.y - h)
	check(bad == 0 and worst < 0.15, "cave floor and ceiling closed (floor error %.3f, holes %d, %d samples inside)" % [worst, bad, inside])
	check(low > 3.5, "ceiling height near the fire %.2f m" % low)

	var leaks := 0
	for i in 4000:
		var d := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		var from := Vector3(randf_range(-3, 3), 4.5, randf_range(-56, -48))
		var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + d * 60.0, 1))
		if hit.is_empty() or hit.position.z > -36.0:
			var t := (-38.0 - from.z) / d.z if d.z > 0.001 else 1e9
			var at := from + d * t
			if absf(at.x) > 6.0 or at.y > 10.5 or at.y < 2.0:
				leaks += 1
				print("     leak ", from, d, at)
	check(leaks == 0, "rays from inside leave only through the mouth (leaks %d)" % leaks)
	var gap := 0.0
	var x := 0.0
	while w.gen.cave_clear(x, -40.0, 4.6) > 0.0 and x < 12.0:
		x += 0.1
	gap = x
	x = 0.0
	while w.gen.cave_clear(x, -40.0, 4.6) > 0.0 and x > -12.0:
		x -= 0.1
	check(gap - x > 4.0, "mouth is %.1f m wide" % (gap - x))
	var wx := 0
	for i in range(-90, 91):
		wx += 1 if w.gen.cave_clear(i * 0.1, -52.0) > 0.0 else 0
	check(wx * 0.1 > 9.0, "cave width %.1f m" % (wx * 0.1))

	check(w.is_in_cave(w.FIRE_POS) and w.is_in_cave(w.PLAYER_SPAWN) and w.is_in_cave(w.STASH_POS), "fire, spawn and stash are in the cave")
	check(not w.is_in_cave(Vector3(0, 3, -30)) and not w.is_in_cave(Vector3(0, 18, -52)), "yard and hilltop are not")
	check(absf(w.height_at(0, -51) - 3.0) < 0.05, "fire stands on the floor (%.3f)" % w.height_at(0, -51))

	var home: Vector3 = w.PLAYER_SPAWN
	var shore: Vector3 = w.nearest_shore(home)
	var p: PackedVector3Array = w.find_path(home, shore)
	check(p.size() > 0 and p[p.size() - 1].distance_to(shore) < 1.5, "path to the river, %.0f m, %d points" % [path_len(p), p.size()])
	check(path_sound(home, p), "path to the river is free of collision")
	var back: PackedVector3Array = w.find_path(shore, w.FIRE_POS)
	check(back.size() > 0 and back[back.size() - 1].distance_to(w.FIRE_POS) < 1.5 and path_sound(shore, back), "path back to the fire")
	var far: PackedVector3Array = w.find_path(home, Vector3(40, 3, 70))
	check(far.size() > 0 and far[far.size() - 1].distance_to(w.ground_point(40, 70)) < 4.0, "path across the ford, %.0f m" % path_len(far))
	var deep: PackedVector3Array = w.find_path(home, w.random_river_point())
	check(deep.size() > 0, "path towards deep water ends on dry land")

	var counts := {}
	var near := {}
	var lost := 0
	var hill := 0
	var blocked := 0
	for r: Node3D in w.resources:
		counts[r.kind] = counts.get(r.kind, 0) + 1
		var close: bool = r.position.distance_to(w.CAVE_ENTRANCE) < 42.0
		if not r.reachable:
			lost += 1 if r.kind != "tree" else 0
			hill += 1
			continue
		if close:
			near[r.kind] = near.get(r.kind, 0) + 1
			var q: PackedVector3Array = w.find_path(home, r.position)
			if q.is_empty() or Vector2(q[q.size() - 1].x - r.position.x, q[q.size() - 1].z - r.position.z).length() > 2.3:
				lost += 1
				print("     lost ", r.kind, r.position, q)
			elif not path_sound(home, q):
				blocked += 1
	print("     all ", counts)
	print("     near ", near, " unreachable incl. trees ", hill)
	check(lost < 8, "resources out of reach: %d" % lost)
	check(blocked == 0, "paths to near resources blocked: %d" % blocked)
	for k: String in ["tree", "deadwood", "rock", "flint", "bush", "reed"]:
		check(near.get(k, 0) >= 3, "%s near the cave: %d" % [k, near.get(k, 0)])

	var t := Time.get_ticks_usec()
	for i in 100:
		var a: Vector3 = w.random_land_point(Vector3.ZERO, 5, 110)
		w.find_path(home, a)
	print("     find_path avg %.0f us" % ((Time.get_ticks_usec() - t) / 100.0))
	t = Time.get_ticks_usec()
	for i in 100:
		w.nearest_resource("tree", home, 100.0)
	print("     nearest_resource avg %.0f us" % ((Time.get_ticks_usec() - t) / 100.0))
	var good := true
	for i in 200:
		var a: Vector3 = w.random_land_point(home, 10, 60)
		good = good and not w.is_water(a.x, a.z) and not w.is_in_cave(a)
		good = good and w.water_depth(w.random_river_point().x, 0) >= 0.0
		var rp: Vector3 = w.random_river_point()
		good = good and w.water_depth(rp.x, rp.z) >= 0.8
	check(good, "random land and river points are valid")

	var tree: Node3D = w.nearest_resource("tree", home, 100.0)
	check(tree.harvest("").is_empty() and tree.needs_tool() == "sekera", "tree needs an axe")
	var got := {}
	var blows := 0
	while got.is_empty() and blows < 10:
		got = tree.harvest("sekera")
		blows += 1
	check(got == {"drevo": 3, "klacek": 2, "vlakno": 1} and blows == 5 and tree.is_depleted(), "tree falls after %d blows: %s" % [blows, got])
	check(w.is_walkable(tree.position.x, tree.position.z), "stump no longer blocks the way")
	var bush: Node3D = w.nearest_resource("bush", home, 100.0)
	var other := Node.new()
	bush.claimed_by = other
	check(w.nearest_resource("bush", home, 100.0) != bush and w.nearest_resource("bush", home, 100.0, other) == bush, "claims are respected")
	other.free()
	check(w.nearest_resource("bush", home, 100.0) == bush, "a freed claimant releases the claim")
	var b: Dictionary = bush.harvest("")
	check(b.get("bobule", 0) >= 4 and bush.is_depleted(), "berries %s" % b)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(w.save_data()))
	tree.regrow()
	bush.regrow()
	w.load_data(saved)
	check(tree.is_depleted() and bush.is_depleted(), "state survives saving")
	Game.day += 3
	w._regrow()
	check(not tree.is_depleted() and not bush.is_depleted() and not w.is_walkable(tree.position.x, tree.position.z), "everything grows back")
	Game.day = 10
	check(bush.is_depleted(), "no berries in winter")
	w._update_season()
	sky._update(true)
	check(w.snow > 0.9, "snow in winter")
	Game.day = 1

	var bag := {"inv": load("res://scripts/core/inventory.gd").new(1.0)}
	var stub := Node.new()
	var src := GDScript.new()
	src.source_code = "extends Node\nvar inventory\nvar equipped := \"\"\n"
	src.reload()
	stub.set_script(src)
	stub.inventory = bag["inv"]
	var wood: Node3D = w.nearest_resource("deadwood", home, 100.0)
	wood.interact(stub)
	check(stub.inventory.count("klacek") >= 1 and wood.is_depleted(), "picking sticks by hand")
	var stone: Node3D = w.nearest_resource("rock", home, 100.0)
	stone.interact(stub)
	check(not stone.is_depleted(), "full bag leaves the stone where it is")
	stub.free()
	print("RESULT ", "PASS" if fails == 0 else "%d FAILED" % fails)
	get_tree().quit(1 if fails else 0)
