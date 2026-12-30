extends Node3D
## The landscape: terrain, cave, river, vegetation, resources and path finding.
const Gen = preload("res://scripts/world/terrain_gen.gd")
const Flora = preload("res://scripts/world/flora.gd")
const Tex = preload("res://scripts/world/tex.gd")
const G = preload("res://scripts/world/wglobals.gd")
const MB = preload("res://scripts/world/mesh_builder.gd")
const ResourceNode = preload("res://scripts/world/resource_node.gd")
const CaveProps = preload("res://scripts/world/cave_props.gd")
const Stash = preload("res://scripts/world/stash.gd")
const Pits = preload("res://scripts/world/pits.gd")

const FIRE_POS := Vector3(0, 3, -51)
const STASH_POS := Vector3(4.3, 3, -55.2)
const PLAYER_SPAWN := Vector3(0.6, 3.1, -46.0)
const CAVE_ENTRANCE := Vector3(0, 3, -37)
const HALF_SIZE := 150.0
const WATER_Y := 0.0

const CHUNK := 50
const CELLS := 150
const CELL := 2.0
const WALK_LIMIT := 132.0
const MAX_WADE := 0.62
const COVER_CELLS := 4
const OUTCROPS := [[33.0, -24.0, 5], [-64.0, 52.0, 9], [72.0, 44.0, 8], [-92.0, -38.0, 7], [96.0, -52.0, 7], [8.0, 84.0, 6], [-30.0, -26.0, 3]]

var gen := Gen.new()
var astar := AStarGrid2D.new()
## Per cell: 0 open, bit 1 terrain, bit 2 obstacle, bit 4 fire, bit 8 covered pit.
var cells := PackedByteArray()
var reachable := PackedByteArray()
var resources: Array[Node3D] = []
var by_kind := {}
var shore_points: Array[Vector3] = []
var river_points: Array[Vector3] = []
var snow := 0.0
var autumn := 0.0
var props: Node3D
var pits := Pits.new()
var ground_material: Material
var build_ms := {}

var _rng := RandomNumberGenerator.new()
var _depleted: Array[Node3D] = []
var _tick := 0.0
var _taken := {}
var _height_tex: ImageTexture
var _mask_tex: ImageTexture
var _mask: Image
var _plain_mask: Image
## Chunk -> [MeshInstance3D, CollisionShape3D].
var _chunks := {}
var _boulders := {}
var _boulder_body := StaticBody3D.new()
## Ground cover layers: {root, tile, slots}, see _cover().
var _covers: Array[Dictionary] = []

func _ready() -> void:
	G.ensure()
	_rng.seed = 20261
	_step("terrain", _build_terrain)
	_step("water", _build_water)
	_step("props", _build_props)
	_step("grid", _build_grid)
	_step("resources", _build_resources)
	_step("decor", _build_decor)
	_step("cover", _build_ground_cover)
	pits.name = "Pits"
	pits.world = self
	add_child(pits)
	_update_season()

func _step(label: String, f: Callable) -> void:
	var t := Time.get_ticks_msec()
	f.call()
	build_ms[label] = Time.get_ticks_msec() - t

func _process(delta: float) -> void:
	if Game.player:
		G.put("w_player", Game.player.global_position)
	_follow_camera()
	_tick -= delta
	if _tick > 0.0:
		return
	_tick = 1.0
	_update_season()
	_regrow()

# --- queries ---

func height_at(x: float, z: float) -> float:
	return gen.height_at(x, z) + pits.offset_at(x, z)

func ground_point(x: float, z: float) -> Vector3:
	return Vector3(x, height_at(x, z), z)

func water_depth(x: float, z: float) -> float:
	if Gen.river_dist(x, z) > Gen.river_half(x) + 3.0:
		return 0.0
	return maxf(0.0, WATER_Y - gen.height_at(x, z))

func is_water(x: float, z: float) -> bool:
	return water_depth(x, z) > 0.0

func is_in_cave(pos: Vector3) -> bool:
	if pos.z > -38.5 or not gen.in_patch(pos.x, pos.z) or pos.y < Gen.FLOOR_Y - 1.0 or pos.y > Gen.FLOOR_Y + 7.0:
		return false
	return gen.has_roof(pos.x, pos.z)

func _cell(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x + HALF_SIZE) / CELL), 0, CELLS - 1), clampi(int((z + HALF_SIZE) / CELL), 0, CELLS - 1))

func _center(c: Vector2i) -> Vector2:
	return Vector2(c.x * CELL - HALF_SIZE + 1.0, c.y * CELL - HALF_SIZE + 1.0)

func _open(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < CELLS and c.y < CELLS and (cells[c.y * CELLS + c.x] & 3) == 0 and reachable[c.y * CELLS + c.x] == 1

func is_walkable(x: float, z: float) -> bool:
	return absf(x) < HALF_SIZE and absf(z) < HALF_SIZE and _open(_cell(x, z))

## Rock around the cave that is too steep or too close for a body, finer than the walking grid.
func scrapes_rock(x: float, z: float) -> bool:
	if z > -33.0 or not gen.in_patch(x, z):
		return false
	return absf(gen.height_at(x, z) - Gen.FLOOR_Y) > 0.9 or z < -38.0 and gen.cave_clear(x, z, Gen.FLOOR_Y + 0.7) < 0.35

func _nearest_open(p: Vector2) -> Vector2i:
	var c := _cell(p.x, p.y)
	if _open(c):
		return c
	for r in range(1, CELLS):
		var best := Vector2i(-1, -1)
		var best_d := INF
		for dy in range(-r, r + 1):
			var edge := absi(dy) == r
			for dx in range(-r, r + 1, 1 if edge else 2 * r):
				var q := c + Vector2i(dx, dy)
				if _open(q):
					var d := _center(q).distance_squared_to(p)
					if d < best_d:
						best_d = d
						best = q
		if best.x >= 0:
			return best
	return Vector2i(-1, -1)

func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var out := PackedVector3Array()
	var goal := Vector2(clampf(to.x, -149.0, 149.0), clampf(to.z, -149.0, 149.0))
	var a := _nearest_open(Vector2(from.x, from.z))
	var b := _nearest_open(goal)
	if a.x < 0 or b.x < 0:
		return out
	var ids := astar.get_id_path(a, b)
	if ids.is_empty():
		return out
	var pts := PackedVector2Array()
	for id in ids:
		pts.append(_center(id))
	if _cell(goal.x, goal.y) == b:
		if pts.size() > 1:
			pts[pts.size() - 1] = goal
		else:
			pts.append(goal)
	else:
		var last := pts[pts.size() - 1]
		var close := goal + (last - goal).limit_length(1.15)
		if goal.distance_to(last) < 3.2 and _approachable(last, close):
			pts.append(close)
	var i := 0
	while i < pts.size() - 1:
		var j := mini(i + 14, pts.size() - 1)
		while j > i + 1 and not _line_open(pts[i], pts[j]):
			j -= 1
		if i > 0 or pts.size() == 2 or pts[0].distance_to(Vector2(from.x, from.z)) > 1.5 and not _line_open(Vector2(from.x, from.z), pts[j]):
			out.append(ground_point(pts[i].x, pts[i].y))
		i = j
	out.append(ground_point(pts[i].x, pts[i].y))
	return out

## Steps next to a trunk or a stone, but never into deep water or up a wall.
func _approachable(from: Vector2, to: Vector2) -> bool:
	var h0 := height_at(from.x, from.y)
	var h1 := height_at(to.x, to.y)
	return absf(h1 - h0) < from.distance_to(to) * 0.8 + 0.1 and h1 > -MAX_WADE and not gen.in_patch(to.x, to.y)

func _line_open(a: Vector2, b: Vector2) -> bool:
	var d := b - a
	var n := int(d.length() / 0.5) + 1
	var side := d.normalized().orthogonal() * 0.38
	for i in n + 1:
		var p := a + d * (float(i) / n)
		for s: Vector2 in [p - side, p + side]:
			if cells[int((s.y + HALF_SIZE) * 0.5) * CELLS + int((s.x + HALF_SIZE) * 0.5)] != 0:
				return false
	return true

func nearest_resource(kind: String, pos: Vector3, max_dist: float, who: Node = null) -> Node3D:
	var best: Node3D = null
	var best_d := max_dist * max_dist
	for r: Node3D in by_kind.get(kind, []):
		var d := r.position.distance_squared_to(pos)
		if d < best_d and r.reachable and not r.is_depleted():
			if is_instance_valid(r.claimed_by) and r.claimed_by != who:
				continue
			best = r
			best_d = d
	return best

func nearest_shore(pos: Vector3) -> Vector3:
	var best := pos
	var best_d := INF
	for p in shore_points:
		var d := p.distance_squared_to(pos)
		if d < best_d:
			best_d = d
			best = p
	return best

func random_river_point() -> Vector3:
	return river_points[randi() % river_points.size()]

func random_land_point(center: Vector3, rmin: float, rmax: float) -> Vector3:
	for i in 60:
		var a := randf() * TAU
		var r := sqrt(randf_range(rmin * rmin, rmax * rmax))
		var x := center.x + cos(a) * r
		var z := center.z + sin(a) * r
		if is_walkable(x, z) and not is_water(x, z):
			var p := ground_point(x, z)
			if not (gen.in_patch(x, z) and z < -36.0):
				return p
	var c := _nearest_open(Vector2(center.x, center.z) + Vector2.from_angle(randf() * TAU) * rmin)
	var q := _center(c)
	return ground_point(q.x, q.y)

func set_snow(amount: float) -> void:
	snow = clampf(amount, 0.0, 1.0)
	G.put("w_snow", snow)

func set_cave_light(color: Color, energy: float, daylight: float) -> void:
	if props:
		props.set_light(color, energy, daylight)

func _update_season() -> void:
	var d: float = Game.day + Game.hour / 24.0
	autumn = smoothstep(2.6, 6.3, d) * (1.0 - smoothstep(14.5, 15.5, d))
	G.put("w_autumn", autumn)
	G.put("w_leaf_drop", smoothstep(6.0, 8.0, d) * (1.0 - smoothstep(15.0, 17.0, d)))
	if Game.sky == null:
		set_snow(Game.winter())
	for b: Node3D in by_kind.get("bush", []):
		b._refresh_berries()

func _regrow() -> void:
	var now: float = Game.day + Game.hour / 24.0
	for i in range(_depleted.size() - 1, -1, -1):
		var r := _depleted[i]
		if r.regrow_at <= 0.0:
			_depleted.remove_at(i)
		elif now >= r.regrow_at and not (r.kind == "tree" and _someone_near(r.position)):
			r.regrow()

func _someone_near(p: Vector3) -> bool:
	for g: String in ["player", "tribe", "animals"]:
		for n: Node3D in get_tree().get_nodes_in_group(g):
			if n.global_position.distance_squared_to(p) < 9.0:
				return true
	return false

func _on_resource_changed(r: Node3D) -> void:
	if r.regrow_at > 0.0 and not _depleted.has(r):
		_depleted.append(r)
	if r.kind == "tree":
		_set_obstacle(_cell(r.position.x, r.position.z), r.regrow_at <= 0.0)

func save_data() -> Dictionary:
	var d := {}
	for r in resources:
		if r.is_dirty():
			d[str(r.index)] = r.save_state()
	return {"res": d, "pits": pits.save_data()}

func load_data(d: Dictionary) -> void:
	var states: Dictionary = d.get("res", {})
	for r in resources:
		var key := str(r.index)
		if states.has(key):
			r.load_state(states[key])
		elif r.is_dirty():
			r.load_state([0.0, 0, 0])
	pits.load_data(d.get("pits", []))
	_update_season()

# --- terrain ---

func _build_terrain() -> void:
	gen.bake()
	var mask := gen.build_mask()
	_mask = mask
	_plain_mask = mask.duplicate()
	_mask_tex = ImageTexture.create_from_image(mask)
	_height_tex = ImageTexture.create_from_image(gen.build_height_image())
	var params := {"t_fbm": Tex.noise("fbm"), "t_fine": Tex.noise("fine"), "t_rock": Tex.noise("rock"),
		"n_rock": Tex.normal("rock"), "n_fine": Tex.normal("fine"), "mask_tex": _mask_tex}
	var mat := G.material("terrain", params)
	ground_material = mat
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	add_child(body)
	for cz in 300 / CHUNK:
		for cx in 300 / CHUNK:
			_chunks[Vector2i(cx, cz)] = _add_ground(body, gen.build_chunk(cx, cz, CHUNK), mat)
	_add_ground(body, gen.build_cave(), mat)
	var far := MeshInstance3D.new()
	far.mesh = gen.build_far()
	params["far_mode"] = 1.0
	far.material_override = G.material("terrain", params)
	far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(far)
	for i in 4:
		var s := CollisionShape3D.new()
		var box := BoxShape3D.new()
		box.size = Vector3(300, 160, 4) if i < 2 else Vector3(4, 160, 300)
		s.shape = box
		s.position = [Vector3(0, 40, -138), Vector3(0, 40, 138), Vector3(-138, 40, 0), Vector3(138, 40, 0)][i]
		body.add_child(s)

func _add_ground(body: StaticBody3D, mesh: ArrayMesh, mat: Material) -> Array:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)
	var shape := CollisionShape3D.new()
	shape.shape = _ground_shape(mesh)
	body.add_child(shape)
	return [mi, shape]

func _ground_shape(mesh: ArrayMesh) -> ConcavePolygonShape3D:
	var tri := ConcavePolygonShape3D.new()
	tri.backface_collision = true
	tri.set_faces(mesh.get_faces())
	return tri

## Leaves the square of a pit around c out of the land, or puts it back; the pit brings its own ground.
func cut_hole(c: Vector2i, on: bool) -> void:
	var touched := {}
	for j in range(c.y - 4, c.y + 4):
		for i in range(c.x - 4, c.x + 4):
			var q := Vector2i(i, j)
			if on:
				gen.holes[q] = true
			else:
				gen.holes.erase(q)
			touched[(q + Vector2i(Gen.HALF, Gen.HALF)) / CHUNK] = true
	for k: Vector2i in touched:
		var mesh := gen.build_chunk(k.x, k.y, CHUNK)
		_chunks[k][0].mesh = mesh
		_chunks[k][1].shape = _ground_shape(mesh)
	for j in range(-4, 5):
		for i in range(-4, 5):
			var at := Vector2i(c.x + i + Gen.HALF, c.y + j + Gen.HALF)
			var was := _plain_mask.get_pixelv(at)
			var bare := 1.0 - smoothstep(3.0, 4.0, Vector2(i, j).length()) if on else 0.0
			_mask.set_pixelv(at, Color(was.r * (1.0 - bare), was.g * (1.0 - bare), lerpf(was.b, 1.0, bare), was.a * (1.0 - bare)))
	_mask_tex.update(_mask)

func _build_water() -> void:
	var b := MB.new()
	var x := -420.0
	var length := 0.0
	var prev := -1
	var last := Vector2(x, Gen.river_z(x))
	while x <= 420.0:
		var c := Vector2(x, Gen.river_z(x))
		length += c.distance_to(last)
		last = c
		var s := Gen.river_slope(x)
		var side := Vector2(-s, 1.0).normalized()
		var half := Gen.river_half(x) + (5.0 if absf(x) < 150.0 else 9.0)
		var row := b.verts.size()
		for i in 9:
			var q := (i / 8.0 - 0.5) * 2.0
			var p := c + side * half * q
			b.vert(Vector3(p.x, WATER_Y, p.y), Vector3.UP, Vector2(length, q * half))
		if prev >= 0:
			for i in 8:
				b.quad(prev + i, row + i, row + i + 1, prev + i + 1)
		prev = row
		x += 2.0 if absf(x) < 150.0 else 6.0
	var mesh := ArrayMesh.new()
	b.commit(mesh, G.material("water", {"n_fine": Tex.normal("fine"), "t_fine": Tex.noise("fine"), "t_fbm": Tex.noise("fbm"), "height_tex": _height_tex}))
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_props() -> void:
	props = CaveProps.new()
	props.name = "CaveProps"
	props.gen = gen
	add_child(props)
	var stash := Stash.new()
	stash.name = "Stash"
	stash.position = ground_point(STASH_POS.x, STASH_POS.z)
	stash.rotation.y = -0.6
	add_child(stash)

# --- grid ---

func _build_grid() -> void:
	cells.resize(CELLS * CELLS)
	reachable.resize(CELLS * CELLS)
	astar.region = Rect2i(0, 0, CELLS, CELLS)
	astar.cell_size = Vector2(CELL, CELL)
	astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	astar.update()
	for j in CELLS:
		for i in CELLS:
			var c := Vector2i(i, j)
			var p := _center(c)
			if not _terrain_ok(p):
				cells[j * CELLS + i] = 1
				astar.set_point_solid(c, true)
			else:
				var depth := water_depth(p.x, p.y)
				if depth > 0.05:
					astar.set_point_weight_scale(c, 2.5 + depth * 2.0)
	for i: int in [-1, 1]:
		var c := _cell(FIRE_POS.x + i * 0.5, FIRE_POS.z)
		cells[c.y * CELLS + c.x] |= 4
		astar.set_point_weight_scale(c, 8.0)
	_set_obstacle(_cell(STASH_POS.x, STASH_POS.z), true)
	for o: Vector3 in props.obstacles:
		if o.z > 0.0:
			_block_circle(o.x, o.y, o.z)

func _terrain_ok(p: Vector2) -> bool:
	if absf(p.x) > WALK_LIMIT or absf(p.y) > WALK_LIMIT:
		return false
	if gen.in_patch(p.x, p.y) and p.y < -33.0:
		if gen.cave_clear(p.x, p.y) < 0.55 or gen.cave_clear(p.x, p.y, Gen.FLOOR_Y + 0.6) < 0.3:
			return false
		var bad := 0
		for i in 25:
			bad += int(scrapes_rock(p.x + (i % 5 - 2) * 0.45, p.y + (i / 5 - 2) * 0.45))
		return bad < 7 and absf(gen.height_at(p.x, p.y) - Gen.FLOOR_Y) < 1.0
	var h := gen.surface_at(p.x, p.y)
	if h < -MAX_WADE:
		return false
	for o: Vector2 in [Vector2(0.9, 0), Vector2(-0.9, 0), Vector2(0, 0.9), Vector2(0, -0.9)]:
		if absf(gen.surface_at(p.x + o.x, p.y + o.y) - h) > 0.72:
			return false
	return true

func _set_obstacle(c: Vector2i, on: bool) -> void:
	var o := c.y * CELLS + c.x
	if on:
		cells[o] |= 2
	else:
		cells[o] &= ~2
		if cells[o] & 1 == 0:
			reachable[o] = 1
	astar.set_point_solid(c, (cells[o] & 3) != 0)

func _block_circle(x: float, z: float, r: float) -> void:
	var a := _cell(x - r - 0.3, z - r - 0.3)
	var b := _cell(x + r + 0.3, z + r + 0.3)
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			var p := _center(Vector2i(i, j))
			var dx := maxf(absf(p.x - x) - 1.0, 0.0)
			var dz := maxf(absf(p.y - z) - 1.0, 0.0)
			if dx * dx + dz * dz < (r + 0.15) * (r + 0.15):
				_set_obstacle(Vector2i(i, j), true)

## Bit 2 for an open pit, 8 for a covered one, 0 for none. A covered pit is walked over by whoever goes straight, only
## paths avoid it. refusal() in pits.gd keeps these cells free of everything else.
func mark_pit(c: Vector2i, bit: int) -> void:
	for q in _cells_near(Vector2(c), 2.6):
		var o := q.y * CELLS + q.x
		cells[o] = bit
		astar.set_point_solid(q, bit == 2)
		astar.set_point_weight_scale(q, 40.0 if bit == 8 else 1.0)

## Whether everything around a future pit at c can be walked on, so that it blocks no passage.
func ring_is_open(c: Vector2i) -> bool:
	return _cells_near(Vector2(c), 4.6).all(func(q: Vector2i) -> bool: return _open(q) and cells[q.y * CELLS + q.x] == 0)

func _cells_near(p: Vector2, r: float) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a := _cell(p.x - r, p.y - r)
	var b := _cell(p.x + r, p.y + r)
	for j in range(a.y, b.y + 1):
		for i in range(a.x, b.x + 1):
			var off := (_center(Vector2i(i, j)) - p).abs() - Vector2.ONE
			if off.max(Vector2.ZERO).length() < r:
				out.append(Vector2i(i, j))
	return out

func _flood() -> void:
	reachable.fill(0)
	var start := _cell(PLAYER_SPAWN.x, PLAYER_SPAWN.z)
	var stack: Array[Vector2i] = [start]
	reachable[start.y * CELLS + start.x] = 1
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
			var q := c + d
			if q.x < 0 or q.y < 0 or q.x >= CELLS or q.y >= CELLS:
				continue
			var o := q.y * CELLS + q.x
			if reachable[o] == 0 and cells[o] & 3 == 0:
				reachable[o] = 1
				stack.append(q)

# --- resources ---

func _build_resources() -> void:
	_boulder_body.name = "Boulders"
	_boulder_body.collision_layer = 1
	_boulder_body.collision_mask = 0
	add_child(_boulder_body)
	_flood()
	for o: Array in OUTCROPS:
		_outcrop(Vector2(o[0], o[1]), o[2])
	_place_trees()
	_flood()
	_build_shore()
	var home := Vector2(CAVE_ENTRANCE.x, CAVE_ENTRANCE.z + 3.0)
	# Nothing on the hill behind the cave: it looks close, but the way up is long.
	_scatter("deadwood", home, 5.0, 32.0, 16, -5.0, -37.0)
	_scatter("flint", home, 9.0, 34.0, 6, -5.0, -37.0)
	_scatter("rock", home, 6.0, 34.0, 6, -5.0, -37.0)
	_scatter("bush", home, 9.0, 34.0, 8, -5.0, -37.0)
	for o: Array in OUTCROPS:
		_scatter("flint", Vector2(o[0], o[1]), 1.0, 9.0, 4)
		_scatter("rock", Vector2(o[0], o[1]), 1.0, 10.0, 3)
	_scatter("deadwood", Vector2.ZERO, 30.0, 125.0, 48)
	_scatter("rock", Vector2.ZERO, 30.0, 125.0, 18)
	_scatter("flint", Vector2.ZERO, 35.0, 125.0, 8)
	_scatter("bush", Vector2.ZERO, 30.0, 122.0, 46)
	_place_reeds()
	for r in resources:
		r.reachable = _is_reachable(r.position)

func _is_reachable(p: Vector3) -> bool:
	var c := _cell(p.x, p.z)
	for d: Vector2i in [Vector2i.ZERO, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		if _open(c + d):
			return true
	return false

func _add_resource(kind: String, species: String, variant: int, p: Vector3, scale_: float) -> Node3D:
	var r := ResourceNode.new()
	r.setup(kind, species, variant)
	r.index = resources.size()
	r.position = p
	r.rotation.y = _rng.randf() * TAU
	r.scale = Vector3.ONE * scale_
	r.state_changed.connect(_on_resource_changed)
	add_child(r)
	resources.append(r)
	if not by_kind.has(kind):
		by_kind[kind] = []
	by_kind[kind].append(r)
	_taken[_cell(p.x, p.z)] = true
	return r

func _scatter(kind: String, center: Vector2, rmin: float, rmax: float, count: int, max_z := INF, min_z := -INF) -> void:
	var tries := 0
	while count > 0 and tries < 4000:
		tries += 1
		var a := _rng.randf() * TAU
		var r := sqrt(_rng.randf_range(rmin * rmin, rmax * rmax))
		var p := center + Vector2(cos(a), sin(a)) * r
		if p.y > max_z or p.y < min_z or absf(p.x) > 124.0 or absf(p.y) > 124.0:
			continue
		var c := _cell(p.x, p.y)
		if not _open(c) or _near_taken(c, 1) or gen.path_mask(p.x, p.y) > 0.6 or (p.y < -35.0 and absf(p.x) < 9.0):
			continue
		if gen.surface_at(p.x, p.y) < 0.55:
			continue
		var fo := gen.forest(p.x, p.y)
		if kind == "deadwood" and fo < 0.3 and center == Vector2.ZERO:
			continue
		if kind == "bush" and fo > 0.75:
			continue
		_add_resource(kind, "", _rng.randi_range(0, 2), ground_point(p.x, p.y), _rng.randf_range(0.9, 1.25))
		count -= 1

func _near_taken(c: Vector2i, r: int) -> bool:
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if _taken.has(c + Vector2i(dx, dy)):
				return true
	return false

func _place_trees() -> void:
	for j in range(9, CELLS - 9):
		for i in range(9, CELLS - 9):
			var c := Vector2i(i, j)
			if cells[j * CELLS + i] != 0 or _near_taken(c, 1):
				continue
			var p := _center(c) + Vector2(_rng.randf_range(-0.45, 0.45), _rng.randf_range(-0.45, 0.45))
			var fo := gen.forest(p.x, p.y)
			var chance := fo * fo * 0.17
			if fo < 0.05 and Gen.river_dist(p.x, p.y) > Gen.river_half(p.x) + 4.0 and Vector2(p.x, p.y + 36.0).length() > 15.0:
				chance = 0.008
			if _rng.randf() > chance or gen.path_mask(p.x, p.y) > 0.15 or gen.surface_at(p.x, p.y) < 0.8:
				continue
			_add_resource("tree", _species(p), _rng.randi_range(0, 2), Vector3(p.x, gen.surface_at(p.x, p.y) - 0.08, p.y), _rng.randf_range(0.78, 1.18))
			_set_obstacle(c, true)

func _species(p: Vector2) -> String:
	var v := gen.n_low.get_noise_2d(p.x * 2.0 + 800.0, p.y * 2.0) + _rng.randf_range(-0.22, 0.22)
	v += 0.3 * (1.0 - smoothstep(12.0, 30.0, Gen.river_dist(p.x, p.y)))
	return "birch" if v > 0.17 else ("pine" if v < -0.16 else "spruce")

func _place_reeds() -> void:
	var near := 0
	for p in shore_points:
		var c := _cell(p.x, p.z)
		var close := p.distance_to(CAVE_ENTRANCE) < 41.0
		if Gen.ford(p.x) > 0.25 or _near_taken(c, 1 if close else 2):
			continue
		if _rng.randf() < (0.4 if close and near < 7 else 0.12):
			near += 1 if close else 0
			_add_resource("reed", "", _rng.randi_range(0, 2), p - Vector3(0, 0.05, 0), _rng.randf_range(0.8, 1.1))

func _build_shore() -> void:
	var x := -124.0
	while x <= 124.0:
		var s := Gen.river_slope(x)
		var side := Vector2(-s, 1.0).normalized()
		var c := Vector2(x, Gen.river_z(x))
		for q in range(-2, 3):
			var w := c + side * q * 1.1
			if absf(x) < 118.0 and gen.surface_at(w.x, w.y) < -0.85:
				river_points.append(Vector3(w.x, gen.surface_at(w.x, w.y), w.y))
		for sgn: float in [-1.0, 1.0]:
			var d := Gen.river_half(x) - 2.0
			while gen.surface_at(c.x + side.x * sgn * d, c.y + side.y * sgn * d) < 0.07 and d < 14.0:
				d += 0.15
			var p := c + side * sgn * d
			if _is_reachable(Vector3(p.x, 0, p.y)):
				shore_points.append(ground_point(p.x, p.y))
		x += 1.5

func _outcrop(center: Vector2, count: int) -> void:
	for i in count:
		var a := i * 2.4 + _rng.randf()
		var p := center + Vector2(cos(a), sin(a)) * (0.6 + 1.5 * sqrt(i) + _rng.randf()) * 1.25
		var s := _rng.randf_range(0.7, 1.4) * (1.9 if i < 2 else 1.0)
		if gen.surface_at(p.x, p.y) < 0.4:
			continue
		_boulder(p, s)

func _boulder(p: Vector2, s: float) -> void:
	var v := _rng.randi_range(0, 3)
	var basis := Basis.from_euler(Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf() * TAU, _rng.randf_range(-0.25, 0.25))).scaled(Vector3.ONE * s)
	var xf := Transform3D(basis, Vector3(p.x, gen.surface_at(p.x, p.y) + s * 0.22, p.y))
	if not _boulders.has(v):
		_boulders[v] = []
	_boulders[v].append(xf)
	var pts: PackedVector3Array = Flora.mesh("boulder", v).surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var hull := PackedVector3Array()
	for i in range(0, pts.size(), 14):
		hull.append(basis * pts[i])
	var shape := CollisionShape3D.new()
	var convex := ConvexPolygonShape3D.new()
	convex.points = hull
	shape.shape = convex
	shape.position = xf.origin
	_boulder_body.add_child(shape)
	_block_circle(p.x, p.y, s * 0.85)

# --- decoration ---

func _multi(mesh: Mesh, xfs: Array, shadow := true, range_end := 0.0) -> void:
	if xfs.is_empty():
		return
	var center := Vector3.ZERO
	for x: Transform3D in xfs:
		center += x.origin / xfs.size()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, Transform3D(xfs[i].basis, xfs[i].origin - center))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.position = center
	mi.visibility_range_end = range_end
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _bucket(d: Dictionary, key: Variant, xf: Transform3D) -> void:
	if not d.has(key):
		d[key] = []
	d[key].append(xf)

func _xf(p: Vector2, h: float, s: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, _rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, h, p.y))

func _build_decor() -> void:
	for v: int in _boulders:
		_multi(Flora.mesh("boulder", v), _boulders[v])
	var belt := {}
	var step := 5.6
	var x := -285.0
	while x < 285.0:
		var z := -285.0
		while z < 285.0:
			var p := Vector2(x + _rng.randf_range(-2.4, 2.4), z + _rng.randf_range(-2.4, 2.4))
			z += step
			var r := maxf(absf(p.x), absf(p.y))
			if r < 118.0 or _rng.randf() < smoothstep(190.0, 290.0, r) * 0.8:
				continue
			if r < 133.0 and is_walkable(p.x, p.y):
				continue
			if Gen.river_dist(p.x, p.y) < Gen.river_half(p.x) + 3.0:
				continue
			var h := gen.surface_at(p.x, p.y) if r < 149.0 else gen.raw_height(p.x, p.y) - 0.4
			if h > 95.0 + _rng.randf_range(-20.0, 20.0):
				continue
			var kind := "birch_far" if gen.n_low.get_noise_2d(p.x * 2.0 + 800.0, p.y * 2.0) + _rng.randf_range(-0.2, 0.2) > 0.22 else "spruce_far"
			var key := [kind, _rng.randi_range(0, 2), int(floor(p.x / 95.0)), int(floor(p.y / 95.0))]
			_bucket(belt, key, _xf(p, h - 0.2, _rng.randf_range(0.85, 1.4)))
		x += step
	for key: Array in belt:
		_multi(Flora.mesh(key[0], key[1]), belt[key], maxi(absi(key[2] * 2 + 1), absi(key[3] * 2 + 1)) <= 3)
	var small := {}
	for i in 2600:
		var p := Vector2(_rng.randf_range(-128, 128), _rng.randf_range(-128, 128))
		var fo := gen.forest(p.x, p.y)
		if fo > 0.35 and _rng.randf() < 0.17 and gen.path_mask(p.x, p.y) < 0.1 and gen.slope_at(p.x, p.y) < 1.2 and not _taken.has(_cell(p.x, p.y)):
			_bucket(small, ["spruce_far", _rng.randi_range(0, 2), int(floor(p.x / 64.0)), int(floor(p.y / 64.0))], _xf(p, gen.surface_at(p.x, p.y) - 0.05, _rng.randf_range(0.09, 0.24)))
	for q in shore_points:
		if Gen.ford(q.x) > 0.3:
			continue
		for k in 3:
			if gen.n_mid.get_noise_2d(q.x * 1.4, q.z * 1.4) > 0.06:
				var p := Vector2(q.x + _rng.randf_range(-1.3, 1.3), q.z + _rng.randf_range(-1.3, 1.3))
				var h := gen.surface_at(p.x, p.y)
				if h > -0.45 and h < 0.4:
					_bucket(small, ["reed", _rng.randi_range(0, 2), int(floor(p.x / 64.0)), 99], _xf(p, h, _rng.randf_range(0.6, 1.0)))
	for i in 3600:
		var rx := _rng.randf_range(-128, 128)
		var off := (Gen.river_half(rx) + _rng.randfn(0.3, 1.1)) * (1.0 if _rng.randf() < 0.5 else -1.0)
		if Gen.ford(rx) > 0.4 and _rng.randf() < 0.6:
			off *= _rng.randf()
		var p := Vector2(rx, Gen.river_z(rx) + off * sqrt(1.0 + pow(Gen.river_slope(rx), 2.0)))
		if gen.n_mid.get_noise_2d(p.x, p.y) + _rng.randf() * 0.3 < 0.24 and Gen.ford(rx) < 0.3:
			continue
		var h := gen.surface_at(p.x, p.y)
		if h > -0.7 and h < 0.5:
			_bucket(small, ["cobbles", _rng.randi_range(0, 2), int(floor(p.x / 64.0)), 98], _xf(p, h - 0.06, _rng.randf_range(0.35, 1.25)))
	for i in 60:
		var a := _rng.randf() * TAU
		var p := Vector2(cos(a) * _rng.randf_range(4.6, 13.0), -33.0 + sin(a) * 5.0)
		if p.y > -38.0 or absf(p.x) > 6.5:
			_bucket(small, ["cobbles", _rng.randi_range(0, 2), 0, 97], _xf(p, gen.height_at(p.x, p.y) - 0.05, _rng.randf_range(0.5, 1.5)))
	for key: Array in small:
		var reach := {"cobbles": 60.0, "reed": 120.0}.get(key[0], 110.0) as float
		_multi(Flora.mesh(key[0], key[1]), small[key], key[0] != "cobbles", reach)

func _build_ground_cover() -> void:
	var common := {"height_tex": _height_tex, "mask_tex": _mask_tex}
	_cover("grass", 52000, 50.0, common.merged({"channel": Vector4(1, 0, 0, 0)}), 0.75, 1.35)
	_cover("grass_far", 34000, 120.0, common.merged({"channel": Vector4(0.9, 0, 0, 0), "inner": 24.0}), 1.0, 1.7)
	_cover("fern", 2600, 90.0, common.merged({"channel": Vector4(0, 0.42, 0, 0), "use_card": true, "card": Tex.card("fern"), "hardy": 0.0,
		"base_color": Color(0.12, 0.20, 0.06), "tip_color": Color(0.30, 0.42, 0.13), "autumn_color": Color(0.55, 0.33, 0.12)}), 0.7, 1.4)
	_cover("flower", 5200, 80.0, common.merged({"channel": Vector4(0, 0, 0, 0.6), "petals": 1.0, "hardy": 0.0}), 0.8, 1.35)

## One tile of plants repeats over the whole land. It is cut into cells, and 5 x 5 nodes around the camera show whichever
## cells belong there, so that everything behind the camera is culled.
func _cover(kind: String, count: int, tile: float, params: Dictionary, smin: float, smax: float) -> void:
	params["tile"] = tile
	var step := tile / COVER_CELLS
	var each := count / (COVER_CELLS * COVER_CELLS)
	var meshes: Array[MultiMesh] = []
	for c in COVER_CELLS * COVER_CELLS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = Flora.mesh(kind)
		mm.instance_count = each
		var buf := PackedFloat32Array()
		buf.resize(each * 12)
		for i in each:
			var a := _rng.randf() * TAU
			var s := _rng.randf_range(smin, smax)
			var o := i * 12
			buf[o] = cos(a) * s
			buf[o + 2] = sin(a) * s
			buf[o + 3] = _rng.randf() * step
			buf[o + 5] = s * _rng.randf_range(0.8, 1.2)
			buf[o + 8] = -sin(a) * s
			buf[o + 10] = cos(a) * s
			buf[o + 11] = _rng.randf() * step
		mm.buffer = buf
		meshes.append(mm)
	var root := Node3D.new()
	root.name = "Cover_" + kind
	add_child(root)
	var material := G.material("ground_cover", params)
	var nodes: Array[MultiMeshInstance3D] = []
	for i in (COVER_CELLS + 1) * (COVER_CELLS + 1):
		var mi := MultiMeshInstance3D.new()
		mi.material_override = material
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		nodes.append(mi)
	_covers.append({"root": root, "step": step, "meshes": meshes, "nodes": nodes, "at": Vector2i(99999, 0)})

func _follow_camera() -> void:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := cam.global_position
	var hidden := _faces_cave_wall(cam)
	for c in _covers:
		c["root"].visible = not hidden
		if hidden:
			continue
		var step: float = c["step"]
		var cell := Vector2i(floori(at.x / step), floori(at.z / step))
		if c["at"] == cell:
			continue
		c["at"] = cell
		for i in c["nodes"].size():
			var q := cell + Vector2i(i % (COVER_CELLS + 1), i / (COVER_CELLS + 1)) - Vector2i.ONE * (COVER_CELLS / 2)
			var mi: MultiMeshInstance3D = c["nodes"][i]
			mi.multimesh = c["meshes"][posmod(q.y, COVER_CELLS) * COVER_CELLS + posmod(q.x, COVER_CELLS)]
			mi.position = Vector3(q.x * step, 0, q.y * step)
			mi.custom_aabb = _cover_box(mi.position, step)

func _cover_box(at: Vector3, size: float) -> AABB:
	var low := INF
	var high := -INF
	var n := maxi(4, int(size / 3.0))
	for j in n + 1:
		for i in n + 1:
			var h := gen.surface_at(at.x + size * i / n, at.z + size * j / n)
			low = minf(low, h)
			high = maxf(high, h)
	return AABB(Vector3(-0.8, low - 1.5, -0.8), Vector3(size + 1.6, high - low + 4.0, size + 1.6))

## Deep in the cave with the mouth out of the picture; nothing that grows outside can be seen.
func _faces_cave_wall(cam: Camera3D) -> bool:
	if cam.global_position.z > -42.0 or not is_in_cave(cam.global_position):
		return false
	var to := CAVE_ENTRANCE + Vector3(0, 2.0, 0) - cam.global_position
	var view := get_viewport().get_visible_rect().size
	var half := tan(deg_to_rad(cam.fov) * 0.5)
	var corner := atan(half * sqrt(1.0 + pow(view.x / maxf(view.y, 1.0), 2.0)))
	return (-cam.global_basis.z).angle_to(to) > corner + asin(clampf(7.0 / to.length(), 0.0, 1.0))
