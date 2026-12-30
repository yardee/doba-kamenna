extends Node3D
## One pit: a round hole dug layer by layer, sharpened stakes at the bottom and a cover of branches.
const MB = preload("res://scripts/world/mesh_builder.gd")
const Flora = preload("res://scripts/world/flora.gd")
const Items = preload("res://scripts/core/items.gd")

const RADIUS := 2.3
## Radius of the flat bottom; the wall between is too steep to climb.
const FLOOR := 1.9
const DEPTH := 2.2
const MOUND := 0.16
const MOUND_END := 3.5
const LAYERS := 8
const LAYER_SECONDS := 5.0
const STAKES := 6
const BRANCHES := 8
const BUILD_SECONDS := 4.0
const STAKE_DAMAGE := 350.0
const PLAYER_DAMAGE := 40.0
## Rings of the mesh inside the square of 8 x 8 m that the land leaves open.
const RINGS: Array[float] = [0.9, FLOOR, 2.0, 2.12, 2.24, RADIUS, 2.6, 2.9, 3.2, MOUND_END]
const HALF := 4
const SIDES := HALF * 8

var pits: Node3D
## Seconds of digging put in so far.
var labour := 0.0
var stakes := false
var covered := false
## The animal at the bottom, alive or dead.
var occupant: Node3D:
	get:
		return occupant if is_instance_valid(occupant) and not occupant.is_queued_for_deletion() else null

var _shown := -1
var _ground := MeshInstance3D.new()
var _shape := CollisionShape3D.new()
var _stake_mesh: MeshInstance3D
var _cover_mesh: Node3D

func _ready() -> void:
	add_to_group("interactable")
	_ground.material_override = pits.world.ground_material
	add_child(_ground)
	var body := StaticBody3D.new()
	body.name = "Ground"
	body.collision_layer = 1
	body.collision_mask = 0
	body.add_child(_shape)
	add_child(body)
	# Only the tribe collides with this layer, so that nobody of them ever steps on the trap.
	var fence := StaticBody3D.new()
	fence.collision_layer = 4
	fence.collision_mask = 0
	var ring := CollisionShape3D.new()
	var cylinder := CylinderShape3D.new()
	cylinder.radius = RADIUS + 0.15
	cylinder.height = 6.0
	ring.shape = cylinder
	fence.add_child(ring)
	add_child(fence)
	_reshape()

func flat_distance(p: Vector3) -> float:
	return Vector2(p.x - position.x, p.z - position.z).length()

# --- shape ---

func layer() -> int:
	return mini(int(labour / LAYER_SECONDS + 0.001), LAYERS)

func is_dug() -> bool:
	return layer() == LAYERS

func depth() -> float:
	return DEPTH * layer() / LAYERS

func floor_height() -> float:
	return position.y - depth()

func _profile(r: float) -> float:
	var done := float(layer()) / LAYERS
	if r < RADIUS:
		return -DEPTH * done * (1.0 - clampf((r - FLOOR) / (RADIUS - FLOOR), 0.0, 1.0))
	var k := clampf((r - RADIUS) / (MOUND_END - RADIUS), 0.0, 1.0)
	return MOUND * done * smoothstep(0.0, 0.25, k) * (1.0 - smoothstep(0.35, 1.0, k))

## How the pit changes the height of the land at distance r. The cover counts as ground.
func offset_at(r: float) -> float:
	return 0.04 if covered and r < RADIUS else _profile(r)

func rim_point(towards: Vector3, r := RADIUS + 0.75) -> Vector3:
	var d := Vector3(towards.x - position.x, 0, towards.z - position.z)
	d = d.normalized() if d.length() > 0.05 else Vector3.RIGHT
	return pits.world.ground_point(position.x + d.x * r, position.z + d.z * r)

func _reshape() -> void:
	if _shown == layer():
		return
	_shown = layer()
	var gen: RefCounted = pits.world.gen
	var square: Array[Vector2] = []
	for i in SIDES:
		var k := i % (HALF * 2)
		square.append(Vector2(HALF, k - HALF).rotated(i / (HALF * 2) * PI * 0.5).round())
	var verts := PackedVector3Array([Vector3(0, -depth(), 0)])
	var colors := PackedColorArray([_tone(0.0)])
	for r in RINGS:
		for s in square:
			var d := s.normalized() * r
			verts.append(Vector3(d.x, _land(gen, d) + _profile(r), d.y))
			colors.append(_tone(r))
	for t: float in [0.5, 1.0]:
		for s in square:
			var d := (s.normalized() * MOUND_END).lerp(s, t)
			verts.append(Vector3(d.x, _land(gen, d), d.y))
			colors.append(Color(1, 0, 0))
	var idx := PackedInt32Array()
	for k in SIDES:
		idx.append_array([0, 1 + k, 1 + (k + 1) % SIDES])
	for ring in RINGS.size() + 1:
		var a := 1 + ring * SIDES
		var b := a + SIDES
		for k in SIDES:
			var n := (k + 1) % SIDES
			idx.append_array([a + k, b + k, b + n, a + k, b + n, a + n])
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var o := verts[idx[t]]
		var nrm := (verts[idx[t + 2]] - o).cross(verts[idx[t + 1]] - o)
		for c in 3:
			normals[idx[t + c]] += nrm
	for i in normals.size():
		normals[i] = normals[i].normalized()
	for k in SIDES:
		normals[normals.size() - SIDES + k] = gen.normal_at(roundi(position.x + square[k].x), roundi(position.z + square[k].y))
	var mesh: ArrayMesh = gen._mesh(verts, normals, colors, idx)
	_ground.mesh = mesh
	var tri := ConcavePolygonShape3D.new()
	tri.backface_collision = true
	tri.set_faces(mesh.get_faces())
	_shape.shape = tri

func _land(gen: RefCounted, d: Vector2) -> float:
	return gen.surface_at(position.x + d.x, position.z + d.y) - position.y

## R light from the sky, B bare soil; see terrain.gdshader.
func _tone(r: float) -> Color:
	var deep := (1.0 - smoothstep(FLOOR, RADIUS, r)) * depth() / DEPTH
	return Color(1.0 - 0.45 * deep, 0.0, 1.0 - smoothstep(2.7, MOUND_END, r))

# --- work ---

## Adds seconds of digging; the ground sinks with every finished layer.
func work(seconds: float) -> void:
	if is_dug():
		return
	labour = minf(labour + seconds, LAYERS * LAYER_SECONDS)
	if layer() == _shown:
		return
	_reshape()
	pits.refresh(self)
	_dust(24)
	_sound("stone", -8.0)
	if is_dug():
		Game.say("Jáma je dost hluboká. Na dno patří naostřené kůly: %d klacků." % STAKES, "good")

func dig(player: Node3D) -> void:
	work(LAYER_SECONDS)
	player.vitals.stamina = maxf(0.0, player.vitals.stamina - 18.0)
	player._wear_tool("hul")

func set_stakes(on: bool) -> void:
	stakes = on
	if _stake_mesh:
		_stake_mesh.queue_free()
		_stake_mesh = null
	if on:
		_stake_mesh = _build_stakes()
		add_child(_stake_mesh)

func set_cover(on: bool) -> void:
	covered = on
	if _cover_mesh:
		_cover_mesh.queue_free()
		_cover_mesh = null
	if on:
		_cover_mesh = _build_cover()
		add_child(_cover_mesh)
	pits.refresh(self)

## The branches give way.
func collapse() -> void:
	var fallen := _cover_mesh
	_cover_mesh = null
	set_cover(false)
	_sound("chop", 4.0)
	_dust(40)
	if fallen:
		var t := create_tween().set_parallel()
		t.tween_property(fallen, "position:y", -DEPTH, 0.4).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
		t.tween_property(fallen, "scale", Vector3(0.7, 1.0, 0.7), 0.4)
		t.chain().tween_callback(fallen.queue_free)

# --- interactable ---

func _free() -> bool:
	return occupant == null

func _sticks(player: Node3D) -> int:
	return player.inventory.count("klacek")

func _needed() -> int:
	return BRANCHES if stakes else STAKES

func _works(player: Node3D) -> bool:
	if not is_dug():
		return player.equipped == "hul"
	return not covered and _sticks(player) >= _needed()

func get_prompt(player: Node3D) -> String:
	if pits.holding(player.global_position) == self:
		return "Vylézt z jámy"
	if covered:
		return "Zakrytá jáma. Nevstupuj na ni."
	if not _free():
		return ""
	if not is_dug():
		if player.equipped == "hul":
			return "Kopat hlouběji (%d/%d)" % [layer(), LAYERS]
		return "Jáma – vezmi do ruky kopací hůl" if player.inventory.has("hul") else "Jáma – potřebuješ kopací hůl"
	var what := "Zakrýt jámu větvemi" if stakes else "Zarazit na dno kůly"
	if _works(player):
		return "%s (%d klacků)" % [what, _needed()]
	return "%s – chce to %d klacků, máš %d" % [what, _needed(), _sticks(player)]

func prompt_key(player: Node3D) -> String:
	return "E" if pits.holding(player.global_position) == self or not covered and _works(player) else ""

func hold_time(player: Node3D) -> float:
	if pits.holding(player.global_position) == self or not _works(player):
		return 0.0
	return BUILD_SECONDS if is_dug() else LAYER_SECONDS

func interact_radius() -> float:
	return 4.4

func interact(player: Node3D) -> void:
	if pits.holding(player.global_position) == self:
		player.climb_out(self)
	elif covered or not _free() or not _works(player):
		return
	elif not is_dug():
		dig(player)
	else:
		player.inventory.remove("klacek", _needed())
		_sound("chop", -2.0)
		if stakes:
			set_cover(true)
			Game.say("Past je hotová. Teď zraň mamuta a stůj tak, aby jáma byla mezi vámi.", "good")
		else:
			set_stakes(true)
			Game.say("Kůly trčí ze dna. Zakryj jámu větvemi, ať ji není vidět.", "good")

# --- looks and sounds ---

func _build_stakes() -> MeshInstance3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position)
	var b := MB.new()
	for i in 11:
		var a := i * 2.4
		var r := 0.48 * sqrt(i)
		var foot := Vector3(cos(a) * r, -DEPTH - 0.1, sin(a) * r)
		var tip := foot + Vector3(cos(a) * 0.12 + rng.randf_range(-0.1, 0.1), rng.randf_range(0.95, 1.2), sin(a) * 0.12 + rng.randf_range(-0.1, 0.1))
		b.tube(PackedVector3Array([foot, foot.lerp(tip, 0.72), tip]), PackedFloat32Array([0.055, 0.045, 0.004]), 7)
	return _instance(b, Flora.mat("cut"))

func _build_cover() -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(position) + 1
	var root := Node3D.new()
	var b := MB.new()
	for way in 2:
		for i in 9:
			var off := (i - 4) * 0.52 + rng.randf_range(-0.1, 0.1)
			var half := sqrt(maxf(0.3, RADIUS * RADIUS - off * off)) + rng.randf_range(0.2, 0.55)
			var skew := rng.randf_range(-0.2, 0.2)
			var from := Vector3(off - skew, 0.0, -half)
			var to := Vector3(off + skew, 0.0, half)
			if way == 1:
				from = Vector3(from.z, 0, from.x)
				to = Vector3(to.z, 0, to.x)
			from.y = _land(pits.world.gen, Vector2(from.x, from.z)) + 0.1 + way * 0.05
			to.y = _land(pits.world.gen, Vector2(to.x, to.z)) + 0.1 + way * 0.05
			Flora.crooked(b, rng, from, to, 0.04, 0.018, 0.05, 6)
	root.add_child(_instance(b, Flora.mat("wood_dry")))
	# Green above 0.8 never drops in autumn, see foliage.gdshader.
	var leaves := MB.new()
	for i in 150:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * (RADIUS + 0.15)
		var c := Vector3(cos(a) * r, 0.13 + rng.randf() * 0.06, sin(a) * r)
		c.y += _land(pits.world.gen, Vector2(c.x, c.z))
		var tilt := Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3)))
		var size := rng.randf_range(0.3, 0.5)
		leaves.card(c, tilt.x * size, tilt.z * size, Vector3.UP, Color(rng.randf_range(0.4, 1.0), rng.randf_range(0.85, 1.0), 0.0, 0.0))
	root.add_child(_instance(leaves, Flora.mat("bush")))
	return root

func _instance(b: MB, m: Material) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	b.commit(mesh, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	return mi

func _dust(n: int) -> void:
	if Game.player and Game.player.is_inside_tree() and is_inside_tree():
		Game.player._puff(global_position + Vector3.UP * 0.2, Color("6b4c31"), n)

func _sound(sound: String, db := 0.0) -> void:
	if Game.audio and is_inside_tree():
		Game.audio.play(sound, global_position, db)

# --- saving ---

func save_state() -> Dictionary:
	return {"x": roundi(position.x), "z": roundi(position.z), "labour": labour, "stakes": stakes, "covered": covered}

func load_state(d: Dictionary) -> void:
	labour = float(d.get("labour", 0.0))
	_reshape()
	set_stakes(bool(d.get("stakes", false)))
	set_cover(bool(d.get("covered", false)))
