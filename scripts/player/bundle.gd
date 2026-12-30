extends Node3D
## Things lying on the ground until somebody picks them up.
const Items = preload("res://scripts/core/items.gd")
const Inventory = preload("res://scripts/core/inventory.gd")
const Tool = preload("res://scripts/models/tool_model.gd")
const LONG := ["ostep", "harpuna", "sekera", "pochoden", "klacek", "drevo", "klin", "kost", "hul"]

var bag := Inventory.new(0.0)
var items: Dictionary:
	get:
		return bag.items
var _pile: Node3D

func _ready() -> void:
	add_to_group("interactable")
	add_to_group("loose")
	_rebuild()

## uses: remaining uses of worn pieces, id -> Array.
func put(more: Dictionary, uses := {}) -> void:
	for id: String in more:
		bag.add(id, int(more[id]))
		bag.mark(id, uses.get(id, []))
	if is_inside_tree():
		_rebuild()

func _rebuild() -> void:
	if _pile:
		_pile.queue_free()
	_pile = Node3D.new()
	add_child(_pile)
	var k := 0
	for id: String in items:
		for i in mini(int(items[id]), 3 if items.size() < 4 else 1):
			if k >= 9:
				return
			var m := Tool.build(id)
			var a := k * 2.4
			var r := 0.0 if k == 0 else 0.13 + 0.035 * k
			m.position = Vector3(cos(a) * r, 0.05 + 0.012 * k, sin(a) * r)
			if id in LONG:
				m.rotation = Vector3(PI * 0.5, a * 0.35 + k * 0.3, 0)
				m.position.y = 0.1 + 0.05 * k if id == "drevo" else m.position.y
			else:
				m.rotation.y = a
			_pile.add_child(m)
			k += 1

func get_prompt(_player: Node) -> String:
	var parts := PackedStringArray()
	for id: String in items:
		if parts.size() == 3:
			parts.append("…")
			break
		parts.append(Items.item_name(id) + (" %d×" % items[id] if items[id] > 1 else ""))
	return "Zvednout: " + ", ".join(parts)

func hold_time(_player: Node) -> float:
	return 0.0

func interact_radius() -> float:
	return 4.4 if Game.world and Game.world.pits.holding(global_position) else 2.2

func interact(player: Node) -> void:
	for id: String in items.keys():
		player.take_from(bag, id)
	if items.is_empty():
		remove_from_group("interactable")
		remove_from_group("loose")
		queue_free()
	else:
		Game.say("Víc už neuneseš.", "warn")
		_rebuild()

func save_state() -> Dictionary:
	var d := bag.save_data()
	d["type"] = "bundle"
	d["pos"] = [global_position.x, global_position.y, global_position.z]
	return d
