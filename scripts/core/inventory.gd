extends RefCounted
## Weight-limited item container. capacity <= 0 means unlimited.
const Items = preload("res://scripts/core/items.gd")

signal changed

var capacity := 30.0
var items := {}
## Remaining uses of the tool currently on top of each tool stack.
var wear := {}

func _init(max_weight := 30.0) -> void:
	capacity = max_weight

func count(id: String) -> int:
	return items.get(id, 0)

func has(id: String, n := 1) -> bool:
	return count(id) >= n

func weight() -> float:
	var w := 0.0
	for id in items:
		w += Items.prop(id, "weight", 0.0) * items[id]
	return w

func max_weight() -> float:
	if capacity <= 0.0:
		return INF
	return capacity + (Items.prop("vak", "capacity_bonus", 0.0) if has("vak") else 0.0)

## Adds as many as fit and returns how many were added.
func add(id: String, n := 1) -> int:
	if n <= 0 or not Items.DATA.has(id):
		return 0
	var unit: float = Items.prop(id, "weight", 0.0)
	var fit := n
	if capacity > 0.0 and unit > 0.0:
		var limit := max_weight()
		if id == "vak" and not has("vak"):
			limit += Items.prop("vak", "capacity_bonus", 0.0)
		fit = clampi(int(floor((limit - weight()) / unit + 0.001)), 0, n)
	if fit > 0:
		items[id] = count(id) + fit
		changed.emit()
	return fit

## All or nothing.
func remove(id: String, n := 1) -> bool:
	if n <= 0 or count(id) < n:
		return false
	items[id] -= n
	if items[id] <= 0:
		items.erase(id)
		wear.erase(id)
	changed.emit()
	return true

## Moves up to n items and returns how many were moved.
func transfer(id: String, n: int, target) -> int:
	var moved: int = target.add(id, mini(n, count(id)))
	if moved > 0:
		if not target.wear.has(id) and wear.has(id):
			target.wear[id] = wear[id]
			wear.erase(id)
		remove(id, moved)
	return moved

## Returns true when the tool broke.
func use_tool(id: String) -> bool:
	var durability: int = Items.prop(id, "durability", 0)
	if durability <= 0 or not has(id):
		return false
	wear[id] = int(wear.get(id, durability)) - 1
	if wear[id] <= 0:
		wear.erase(id)
		remove(id, 1)
		return true
	changed.emit()
	return false

func durability_ratio(id: String) -> float:
	var durability: int = Items.prop(id, "durability", 0)
	return 1.0 if durability <= 0 else float(wear.get(id, durability)) / durability

func save_data() -> Dictionary:
	return {"items": items.duplicate(), "wear": wear.duplicate()}

func load_data(d: Dictionary) -> void:
	items.clear()
	wear.clear()
	for id in d.get("items", {}):
		if Items.DATA.has(id) and int(d["items"][id]) > 0:
			items[id] = int(d["items"][id])
	for id in d.get("wear", {}):
		if items.has(id):
			wear[id] = int(d["wear"][id])
	changed.emit()
