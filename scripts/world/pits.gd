extends Node3D
## All pits dug into the land: where one may be, how they change the ground, who breaks through, saving.
const Pit = preload("res://scripts/world/pit.gd")
const DigSpot = preload("res://scripts/world/dig_spot.gd")
const Gen = preload("res://scripts/world/terrain_gen.gd")

const LIMIT := 118
const APART := 11.0
const FLATNESS := 1.3

var list: Array[Node3D] = []
var world: Node3D
var spot: DigSpot

var _tick := 0.0

func _ready() -> void:
	spot = DigSpot.new()
	spot.pits = self
	add_child(spot)

## Why nobody can dig around this point, "" when it is a good place.
func refusal(c: Vector2i) -> String:
	if absi(c.x) > LIMIT or absi(c.y) > LIMIT:
		return "Tady kopat nejde."
	if absi(c.x) < 22 and c.y < -20:
		return "U jeskyně kopat nejde."
	var gen: Gen = world.gen
	var low := INF
	var high := -INF
	for j in range(-4, 5):
		for i in range(-4, 5):
			var h := gen.surface_at(c.x + i, c.y + j)
			low = minf(low, h)
			high = maxf(high, h)
	if low < 1.0:
		return "Tady by jámu zalila voda."
	if high - low > FLATNESS:
		return "Na jámu je tu moc velký svah."
	if gen.forest(c.x, c.y) > 0.35:
		return "Mezi kořeny stromů se kopat nedá."
	for p in list:
		if Vector2(p.position.x - c.x, p.position.z - c.y).length() < APART:
			return "Vedle jiné jámy by se stěny sesuly."
	for r: Node3D in world.resources:
		if Vector2(r.position.x - c.x, r.position.z - c.y).length() < 3.8:
			return "Něco tu překáží."
	if not world.ring_is_open(c):
		return "Tady překážejí stromy nebo kameny."
	if world.is_inside_tree():
		for a: Node3D in get_tree().get_nodes_in_group("animals"):
			if Vector2(a.global_position.x - c.x, a.global_position.z - c.y).length() < 4.0:
				return "Překáží tu zvíře."
	return ""

func start(c: Vector2i) -> Node3D:
	var pit := Pit.new()
	pit.pits = self
	pit.position = Vector3(c.x, world.gen.surface_at(c.x, c.y), c.y)
	list.append(pit)
	world.cut_hole(c, true)
	add_child(pit)
	refresh(pit)
	return pit

## Call after a pit changes shape or gets its cover: the walking grid and everything standing or lying around follow.
func refresh(pit: Node3D) -> void:
	world.mark_pit(Vector2i(roundi(pit.position.x), roundi(pit.position.z)), 8 if pit.covered else 2)
	for g: String in ["player", "tribe"]:
		for n: Node3D in get_tree().get_nodes_in_group(g):
			var ground: float = world.height_at(n.global_position.x, n.global_position.z)
			if pit.flat_distance(n.global_position) < 4.5 and n.global_position.y < ground:
				n.global_position.y = ground + 0.02
	for n: Node3D in get_tree().get_nodes_in_group("loose"):
		if pit.flat_distance(n.global_position) < pit.RADIUS + 0.3:
			n.global_position.y = world.height_at(n.global_position.x, n.global_position.z) + 0.06

func clear() -> void:
	for p in list:
		var c := Vector2i(roundi(p.position.x), roundi(p.position.z))
		world.cut_hole(c, false)
		world.mark_pit(c, 0)
		p.queue_free()
	list.clear()

func offset_at(x: float, z: float) -> float:
	for p in list:
		var dx := x - p.position.x
		var dz := z - p.position.z
		if absf(dx) < 4.0 and absf(dz) < 4.0:
			return p.offset_at(sqrt(dx * dx + dz * dz))
	return 0.0

func at(pos: Vector3, reach: float) -> Node3D:
	for p in list:
		if p.flat_distance(pos) < reach:
			return p
	return null

## The pit in which a body at pos stands below the level of the land.
func holding(pos: Vector3) -> Node3D:
	var p := at(pos, Pit.RADIUS + 0.1)
	return p if p and pos.y < p.position.y - 0.9 else null

## The covered pit that gives way under a heavy body at pos.
func breaking(pos: Vector3) -> Node3D:
	var p := at(pos, Pit.RADIUS - 0.5)
	return p if p and p.covered and absf(pos.y - p.position.y) < 1.0 else null

func _physics_process(delta: float) -> void:
	if list.is_empty():
		return
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 0.2
	for m: Node3D in get_tree().get_nodes_in_group("tribe"):
		var p := at(m.global_position, Pit.RADIUS + 0.1)
		if p and not m.is_dead():
			m.global_position = p.rim_point(m.global_position)

func save_data() -> Array:
	return list.map(func(p: Node3D) -> Dictionary: return p.save_state())

func load_data(saved: Array) -> void:
	clear()
	for d: Dictionary in saved:
		start(Vector2i(int(d["x"]), int(d["z"]))).load_state(d)
