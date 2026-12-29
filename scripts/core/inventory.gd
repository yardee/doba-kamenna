extends RefCounted
## Weight-limited item container. capacity <= 0 means unlimited.
const Items = preload("res://scripts/core/items.gd")

signal changed

var capacity := 30.0
var items := {}
## Remaining uses (burning seconds of a torch) of the tool currently on top of each tool stack.
var wear := {}
## The same for further worn pieces below it: id -> Array. Whatever is in neither is whole.
var spare := {}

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
	_settle(id)
	changed.emit()
	return true

## Uses of a whole piece, 0 for things that do not wear out.
static func full_uses(id: String) -> float:
	return float(Items.prop(id, "durability", Items.prop(id, "burn_seconds", 0.0)))

## Removes up to n pieces from the top and returns the remaining uses of each, [] for things that do not wear out.
func take(id: String, n := 1) -> Array:
	n = mini(n, count(id))
	if n <= 0:
		return []
	var uses := []
	if full_uses(id) > 0.0:
		for i in n:
			uses.append(wear.get(id, full_uses(id)))
			wear.erase(id)
			_settle(id)
	items[id] -= n
	_settle(id)
	changed.emit()
	return uses

## Says how worn the pieces just added are.
func mark(id: String, uses: Array) -> void:
	for u in uses:
		if u > 0 and u < full_uses(id):
			var list: Array = spare.get_or_add(id, [])
			list.append(u)
	_settle(id)
	changed.emit()

## Worn pieces come to the top first; when pieces disappear, the whole ones go first.
func _settle(id: String) -> void:
	var n := count(id)
	if n <= 0:
		items.erase(id)
		wear.erase(id)
		spare.erase(id)
		return
	if not spare.has(id):
		return
	if not wear.has(id):
		wear[id] = spare[id].pop_front()
	while spare[id].size() >= n:
		spare[id].pop_back()
	if spare[id].is_empty():
		spare.erase(id)

## Moves up to n items and returns how many were moved.
func transfer(id: String, n: int, target) -> int:
	var moved: int = target.add(id, mini(n, count(id)))
	if moved > 0:
		target.mark(id, take(id, moved))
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
	var full := full_uses(id)
	return 1.0 if full <= 0.0 else float(wear.get(id, full)) / full

func save_data() -> Dictionary:
	return {"items": items.duplicate(), "wear": wear.duplicate(), "spare": spare.duplicate(true)}

func load_data(d: Dictionary) -> void:
	items.clear()
	wear.clear()
	spare.clear()
	for id in d.get("items", {}):
		if Items.DATA.has(id) and int(d["items"][id]) > 0:
			items[id] = int(d["items"][id])
	for id in d.get("wear", {}):
		if items.has(id):
			wear[id] = _uses(id, d["wear"][id])
	for id in d.get("spare", {}):
		if items.has(id):
			spare[id] = d["spare"][id].map(func(u) -> Variant: return _uses(id, u))
			_settle(id)
	changed.emit()

static func _uses(id: String, value: Variant) -> Variant:
	return int(value) if Items.prop(id, "durability", 0) > 0 else float(value)
