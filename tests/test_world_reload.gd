extends Node
## Builds the world twice in one process, the way "new game" does.

func _ready() -> void:
	for i in 2:
		var root := Node3D.new()
		add_child(root)
		for e: Array in [["world", "world"], ["sky", "sky"]]:
			var n: Node3D = load("res://scripts/world/%s.gd" % e[1]).new()
			Game.set(e[0], n)
			root.add_child(n)
		for f in 20:
			await get_tree().process_frame
		print("round ", i, " resources ", Game.world.resources.size(), " first ", Game.world.resources[5].position)
		root.queue_free()
		await get_tree().process_frame
		await get_tree().process_frame
	get_tree().quit()
