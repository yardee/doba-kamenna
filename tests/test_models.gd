extends Node
## godot --headless --path . res://tests/test_models.tscn
const Animal = preload("res://scripts/models/animal_model.gd")
const AnimalMeshes = preload("res://scripts/models/animal_meshes.gd")
const Human = preload("res://scripts/models/humanoid.gd")
const HumanMeshes = preload("res://scripts/models/human_meshes.gd")
const Tool = preload("res://scripts/models/tool_model.gd")
const Items = preload("res://scripts/core/items.gd")

var failures := 0
var hits := 0
var steps := 0

func check(ok: bool, what: String) -> void:
	if not ok:
		failures += 1
		print("FAIL ", what)

func _tris(root: Node) -> int:
	var total := 0
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = (n as MeshInstance3D).mesh
		total += mesh.surface_get_array_index_len(0) / 3
	return total

func _bounds(root: Node3D) -> AABB:
	var box := AABB()
	var first := true
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if not mi.visible:
			continue
		var xf := root.global_transform.affine_inverse() * mi.global_transform
		for p: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
			var q := xf * p
			if first:
				box = AABB(q, Vector3.ZERO)
				first = false
			box = box.expand(q)
	return box

func _run(m: Node, seconds: float) -> void:
	for k in int(seconds * 60.0):
		m.call("_animate", 1.0 / 60.0)

func _ready() -> void:
	for species: String in ["zajic", "jelen", "divocak", "vlk", "medved", "lev", "mamut"]:
		var t0 := Time.get_ticks_msec()
		var m := Animal.new()
		m.setup(species)
		var ms := Time.get_ticks_msec() - t0
		add_child(m)
		m.set_process(false)
		_run(m, 0.5)
		var box := _bounds(m)
		print("%s build %d ms, %d tris, nodes %d, bottom %.3f, size %s" % [species, ms, _tris(m), m.find_children("*", "Node3D", true, false).size(), box.position.y, box.size])
		check(absf(box.position.y) < 0.012 * maxf(1.0, m.body_height()), species + " stands on the ground: %.3f" % box.position.y)
		check(m._head.global_position.z < -0.1, species + " faces -Z")
		for action: String in ["attack", "hurt", "eat", "alert"]:
			hits = 0
			m.action_hit.connect(func() -> void: hits += 1, CONNECT_ONE_SHOT)
			m.play(action)
			_run(m, 4.0)
			check(m.action == "", species + " ends " + action)
			check(hits == (1 if action == "attack" else 0), species + " hit count for " + action)
			for c in m.action_hit.get_connections():
				m.action_hit.disconnect(c["callable"])
		for speed: float in [m._s["walk"], m._s["trot"], m._s["run"]]:
			_check_slip(m, species, speed)
		m.play("die")
		_run(m, 3.0)
		box = _bounds(m)
		print("   carcass bottom %.3f top %.3f" % [box.position.y, box.end.y])
		check(box.position.y > (-0.17 if species != "jelen" else -0.24) * m.body_height() and box.position.y < 0.05 * m.body_height(), species + " carcass rests on the ground")
		var fresh := Animal.new()
		add_child(fresh)
		fresh.setup(species)
		fresh.set_dead_pose()
		check(fresh._pose[Animal.LIMP] > 0.99, species + " set_dead_pose")
		fresh.free()
		m.free()
	_humans()
	for id: String in Items.DATA:
		var t := Tool.build(id)
		check(_tris(t) > 20, "item " + id)
		t.free()
	print("RESULT ", "OK" if failures == 0 else "%d FAILURES" % failures)
	get_tree().quit(1 if failures else 0)

func _check_slip(m: Node3D, species: String, speed: float) -> void:
	m.set_motion(speed)
	_run(m, 2.0)
	var worst := 0.0
	var samples := 0
	var prev := []
	for k in 60:
		m._animate(1.0 / 60.0)
		var now := []
		for leg: Dictionary in m._legs:
			now.append([leg["stance"], (leg["toe"] as Node3D).global_position])
		if not prev.is_empty():
			for i in 4:
				if prev[i][0] and now[i][0]:
					var v: float = (now[i][1].z - prev[i][1].z) * 60.0
					worst = maxf(worst, absf(v - speed) / speed)
					samples += 1
		prev = now
	print("   %.1f m/s: stance slip up to %.0f %% (%d samples)" % [speed, worst * 100.0, samples])
	m.set_motion(0.0)
	_run(m, 1.0)

func _humans() -> void:
	for look: Dictionary in [{"beard": true, "height": 1.8}, {"female": true, "height": 1.62}, {}]:
		var t0 := Time.get_ticks_msec()
		var h := Human.new()
		add_child(h)
		h.setup(look)
		h.set_process(false)
		print("human build %d ms, %d tris" % [Time.get_ticks_msec() - t0, _tris(h)])
		_run(h, 0.5)
		var box := _bounds(h)
		print("   bottom %.3f height %.2f" % [box.position.y, box.size.y])
		check(absf(box.position.y) < 0.015, "human stands on the ground")
		for action: String in ["attack", "throw", "gather", "chop", "eat", "drink", "hurt"]:
			for item: String in ["", "sekera", "ostep", "pochoden"]:
				h.hold(item)
				hits = 0
				var cb := func() -> void: hits += 1
				h.action_hit.connect(cb)
				h.play(action)
				_run(h, 3.0)
				h.action_hit.disconnect(cb)
				check(h.action == "", "human ends " + action)
				check(hits == (0 if action == "hurt" else 1), "human hits " + action)
		for action: String in ["warm", "sleep"]:
			h.hold("")
			h.play(action)
			_run(h, 4.0)
			check(h.action == action, "human holds " + action)
			box = _bounds(h)
			print("   %s bottom %.3f top %.2f" % [action, box.position.y, box.end.y])
			check(absf(box.position.y) < 0.06, action + " touches the ground")
			h.stop_action()
			_run(h, 1.5)
		steps = 0
		h.footstep.connect(func() -> void: steps += 1)
		h.set_motion(1.6, true)
		_run(h, 3.0)
		check(steps > 4, "footsteps")
		h.set_swimming(true)
		h.set_motion(1.5, false)
		_run(h, 2.0)
		h.set_swimming(false)
		h.set_cloak(true)
		h.play("die")
		_run(h, 4.0)
		box = _bounds(h)
		print("   die bottom %.3f top %.2f" % [box.position.y, box.end.y])
		h.play("attack")
		check(h.action == "die", "dead stay dead")
		h.free()
