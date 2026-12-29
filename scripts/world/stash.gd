extends StaticBody3D
## The tribe's supplies: a pile whose size follows what is really stored.
const MB = preload("res://scripts/world/mesh_builder.gd")
const Flora = preload("res://scripts/world/flora.gd")
const G = preload("res://scripts/world/wglobals.gd")
const Tex = preload("res://scripts/world/tex.gd")

var _parts := {}

func _ready() -> void:
	add_to_group("interactable")
	collision_layer = 1
	collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.5, 0.8, 1.0)
	shape.shape = box
	shape.position = Vector3(0.1, 0.3, -0.1)
	add_child(shape)
	_build()
	Game.stash.changed.connect(refresh)
	refresh()

func _build() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91
	var logs: Array[Vector3] = []
	for row in 4:
		for i in 5 - row:
			logs.append(Vector3(0, 0.11 + row * 0.18, -0.45 + i * 0.22 + row * 0.11))
	_parts["drevo"] = []
	for p in logs:
		var b := MB.new()
		var l := rng.randf_range(0.55, 0.68)
		Flora.crooked(b, rng, p - Vector3(l, 0, 0), p + Vector3(l, 0, 0), 0.105, 0.09, 0.008, 8)
		_piece("drevo", b, Flora.mat("bark"))
	_parts["klacek"] = []
	for i in 14:
		var b := MB.new()
		var a := rng.randf_range(-0.25, 0.25)
		var c := Vector3(1.05, 0.05 + (i % 5) * 0.045, 0.1 + rng.randf_range(-0.2, 0.2))
		var d := Vector3(sin(a), 0, cos(a)) * 0.55
		Flora.crooked(b, rng, c - d, c + d, 0.026, 0.014, 0.02, 5)
		_piece("klacek", b, Flora.mat("wood_dry"))
	for entry: Array in [["kamen", "pebble", 9, 0.12], ["pazourek", "flint", 7, 0.075]]:
		_parts[entry[0]] = []
		for i: int in entry[2]:
			var b := MB.new()
			var s: float = entry[3] * rng.randf_range(0.8, 1.2)
			var o := Vector3(-0.95 if entry[0] == "kamen" else -0.75, s * 0.6 + (0.13 if i > 5 else 0.0), 0.35 if entry[0] == "kamen" else 0.75)
			var basis := Basis.from_euler(Vector3(rng.randf(), rng.randf() * 6.0, rng.randf())).scaled(Vector3(s, s * 0.7, s * 0.85))
			Flora.add_stone(b, rng, 1, Transform3D(basis, o + Vector3(cos(i * 2.4), 0, sin(i * 2.4)) * 0.05 * (i % 6)), 6)
			_piece(entry[0], b, Flora.mat(entry[1]))
	_parts["kuze"] = []
	for i in 6:
		var b := MB.new()
		b.ball(Vector3(0.55, 0.05 + i * 0.075, 0.82), Vector3(0.36 - i * 0.02, 0.055, 0.26), Color(0.8, 0.8, 0.8), 5, 10)
		_piece("kuze", b, G.material("fur", {"t_fine": Tex.noise("fine"), "t_fbm": Tex.noise("fbm")}))
	_parts["food"] = []
	for i in 6:
		var b := MB.new()
		var o := Vector3(-0.25 + (i % 3) * 0.2, 0.07 + (0.1 if i > 2 else 0.0), 0.85)
		b.ball(o, Vector3(0.11, 0.055, 0.085), Color.WHITE, 5, 8)
		_piece("food", b, Flora.plain("meat", Color(0.42, 0.13, 0.09), 0.6))
	var basket := MB.new()
	basket.tube(PackedVector3Array([Vector3(0.0, 0.0, 1.15), Vector3(0.0, 0.14, 1.15), Vector3(0.0, 0.24, 1.15)]), PackedFloat32Array([0.17, 0.235, 0.22]), 12, Color.WHITE, false)
	basket.ball(Vector3(0.0, 0.17, 1.15), Vector3(0.21, 0.04, 0.21), Color(0.4, 0.3, 0.2), 4, 12)
	_parts["basket"] = []
	_piece("basket", basket, Flora.mat("wood_dry"))
	_parts["bobule"] = []
	var heap := MB.new()
	for i in 60:
		var r := sqrt(rng.randf()) * 0.19
		var a := rng.randf() * TAU
		heap.ball(Vector3(cos(a) * r, 0.225 + (0.19 - r) * 0.25, 1.15 + sin(a) * r), Vector3.ONE * 0.024, Color.WHITE, 3, 5)
	_piece("bobule", heap, Flora.plain("berry", Color(0.62, 0.05, 0.08), 0.32))

func _piece(id: String, b: MB, m: Material) -> void:
	var mesh := ArrayMesh.new()
	b.commit(mesh, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	add_child(mi)
	_parts[id].append(mi)

func refresh() -> void:
	var s: RefCounted = Game.stash
	var amount := {
		"drevo": s.count("drevo"), "klacek": s.count("klacek"), "kamen": s.count("kamen"), "pazourek": s.count("pazourek"), "kuze": s.count("kuze"),
		"food": s.count("maso") + s.count("maso_pecene") + s.count("ryba") + s.count("ryba_pecena"), "basket": 1, "bobule": s.count("bobule")}
	for id: String in _parts:
		for i: int in _parts[id].size():
			_parts[id][i].visible = i < amount[id]

func get_prompt(_player: Node) -> String:
	return "Zásoby tlupy"

func hold_time(_player: Node) -> float:
	return 0.0

func interact_radius() -> float:
	return 2.6

func interact(_player: Node) -> void:
	if Game.hud:
		Game.hud.open_stash()
