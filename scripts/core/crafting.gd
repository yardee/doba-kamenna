extends RefCounted
## Crafting out of one or more inventories (own bag first, then the tribe stash).
const Items = preload("res://scripts/core/items.gd")

static func available(id: String, sources: Array) -> int:
	var n := 0
	for s in sources:
		n += s.count(id)
	return n

static func can_craft(recipe_id: String, sources: Array) -> bool:
	var r := Items.recipe(recipe_id)
	if r.is_empty():
		return false
	for id in r["in"]:
		if available(id, sources) < r["in"][id]:
			return false
	return true

## Consumes the ingredients and puts the result into the first source with room for it.
static func craft(recipe_id: String, sources: Array) -> bool:
	if not can_craft(recipe_id, sources):
		return false
	var before := []
	for s in sources:
		before.append(s.save_data())
	for id in Items.recipe(recipe_id)["in"]:
		var need: int = Items.recipe(recipe_id)["in"][id]
		for s in sources:
			var take := mini(need, s.count(id))
			if take > 0:
				s.remove(id, take)
				need -= take
	for s in sources:
		if s.add(recipe_id, 1) == 1:
			return true
	for i in sources.size():
		sources[i].load_data(before[i])
	return false
