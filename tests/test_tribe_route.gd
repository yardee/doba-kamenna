extends Node
## Prints routes through the cave mouth that pass close to the rock corner.

func _ready() -> void:
	Game.reset()
	Game.pending = "new"
	add_child(load("res://scenes/main.tscn").instantiate())
	var m: Node3D = Game.tribe.members[0]
	var corner := Vector2(6.93, -36.93)
	var bad := 0
	for x in range(-40, 42, 3):
		for z in range(-46, -4, 3):
			if not Game.world.is_walkable(x, z) or Game.world.gen.in_patch(x, z) and z < -38:
				continue
			for home in [true, false]:
				var a: Vector3 = Game.world.ground_point(x, z)
				var b: Vector3 = Game.world.STASH_POS
				m.global_position = a if home else b
				var path: PackedVector3Array = m._route(b if home else a)
				var last := m.global_position
				for p in path:
					var q := Geometry2D.get_closest_point_to_segment(corner, Vector2(last.x, last.z), Vector2(p.x, p.z))
					if q.distance_to(corner) < 0.7:
						bad += 1
						print("home " if home else "out ", a, " via ", path)
						break
					last = p
	print("routes near the corner: ", bad)
	get_tree().quit()
