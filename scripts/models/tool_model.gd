extends RefCounted
## Models of all items. The shaft runs along +Y with the tip up and the grip in the origin.

const MB = preload("res://scripts/models/mesh_builder.gd")
const BODY_SHADER = preload("res://scripts/models/body.gdshader")
const Flame = preload("res://scripts/models/flame.gd")
const TORCH_TOP := 0.56

static var _meshes := {}
static var _mat: ShaderMaterial

static func build(item_id: String) -> Node3D:
	var root := Node3D.new()
	root.name = "Item_" + item_id
	var m := MeshInstance3D.new()
	m.mesh = mesh_for(item_id)
	m.material_override = material()
	root.add_child(m)
	return root

static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = BODY_SHADER
		_mat.set_shader_parameter("detail", 70.0)
	return _mat

## Flame to put on a torch: add it to the node returned by build("pochoden").
static func make_flame() -> Node3D:
	var f := Flame.new()
	f.name = "Flame"
	f.position = Vector3(0, TORCH_TOP, 0)
	return f

static func mesh_for(id: String) -> ArrayMesh:
	if _meshes.has(id):
		return _meshes[id]
	var b := MB.new(hash(id) & 0xffff)
	match id:
		"klin": _handaxe(b)
		"sekera": _axe(b)
		"ostep": _spear(b)
		"harpuna": _harpoon(b)
		"pochoden": _torch(b)
		"hul": _digger(b)
		"klacek": _stick(b)
		"drevo": _log(b)
		"kamen": _rock(b)
		"pazourek": _flint(b)
		"vlakno": _bast(b)
		"kuze": _hide(b)
		"plast": _hide(b, Color("5d4028"), 260)
		"vak": _bag(b)
		"kost": _bone(b)
		"bobule": _berries(b)
		"maso": _meat(b, Color("a8322c"), Color("e8c9ad"))
		"maso_pecene": _meat(b, Color("5f3019"), Color("a06a38"))
		"ryba": _fish(b, Color("55707c"), Color("c9d4d3"))
		"ryba_pecena": _fish(b, Color("6b4322"), Color("bd8a4c"))
		_: _rock(b)
	_meshes[id] = b.build()
	return _meshes[id]

static func _wood(base: Color) -> Callable:
	return func(p: Vector3, _n: Vector3) -> Color:
		return base.lerp(base.darkened(0.35), 0.5 + 0.5 * sin(p.y * 37.0 + sin(p.x * 160.0) * 2.0 + p.z * 90.0))

static func _shaft(b: MB, y0: float, y1: float, r: float, base := Color("80603c"), bow := 0.012) -> void:
	var rings := []
	for i in 7:
		var t := i / 6.0
		var y := lerpf(y0, y1, t)
		rings.append([Vector3(sin(t * 7.0) * bow, y, cos(t * 5.0) * bow - bow), r * (1.06 - 0.15 * t), r * (1.06 - 0.15 * t)])
	b.tube(rings, 8, _wood(base), MB.RAW, 2, 0.5, r * 0.18, 30.0)

static func _binding(b: MB, y0: float, y1: float, r: float, turns: int, col := Color("b09a5c")) -> void:
	for k in turns:
		var y := lerpf(y0, y1, float(k) / maxi(turns - 1, 1))
		var rings := []
		for i in 9:
			var a := TAU * i / 8.0
			rings.append([Vector3(cos(a) * r, y + (i / 8.0 - 0.5) * (y1 - y0) / turns, sin(a) * r), 0.0042, 0.0042])
		b.tube(rings, 5, MB.flat(col.darkened(b.rng.randf() * 0.25)), MB.RAW, 1, 0.0)

## Bifacial knapped blade: shallow irregular flake scars between a jagged edge and an off-centre ridge.
static func _blade(b: MB, base: Vector3, axis: Vector3, side: Vector3, length: float, profile: Array, thick: float, dark: Color, light: Color, rows := 9) -> void:
	var nrm := axis.cross(side).normalized()
	var grid := []
	for f in 2:
		var face := []
		for i in rows + 1:
			var t := float(i) / rows
			var q := t * (profile.size() - 1)
			var k := mini(int(q), profile.size() - 2)
			var w := lerpf(profile[k], profile[k + 1], q - k)
			var row := []
			for j in 5:
				var u := j / 4.0 * 2.0 - 1.0
				var edge := absf(u) > 0.99
				var h := 0.0 if edge else thick * (1.0 - u * u * 0.8) * minf(1.0, w / float(profile.max()) + 0.25) * b.rng.randf_range(0.7, 1.15)
				if i == rows:
					h *= 0.2
				var jig := 0.0 if edge else b.rng.randf_range(-0.16, 0.16)
				row.append(base + axis * (t * length + (0.0 if i == 0 or i == rows else b.rng.randf_range(-0.3, 0.3) * length / rows * (0.0 if edge else 1.0))) + side * (u + jig) * w + nrm * h * (1.0 if f == 0 else -1.0))
			face.append(row)
		grid.append(face)
	for i in range(1, rows):
		for e: int in [0, 4]:
			var nick: Vector3 = side * (1.0 if e == 0 else -1.0) * b.rng.randf_range(0.0, 0.14) * float(profile.max())
			for f in 2:
				grid[f][i][e] = grid[0][i][e] if f == 1 else grid[0][i][e] + nick
	var tris := PackedVector3Array()
	for f in 2:
		for i in rows:
			for j in 4:
				var p: Vector3 = grid[f][i][j]
				var q: Vector3 = grid[f][i][j + 1]
				var r: Vector3 = grid[f][i + 1][j]
				var s: Vector3 = grid[f][i + 1][j + 1]
				if (i + j) % 2 == 0:
					tris.append_array(PackedVector3Array([p, q, r, q, s, r]))
				else:
					tris.append_array(PackedVector3Array([p, q, s, p, s, r]))
	var col := func(_p: Vector3, _n: Vector3) -> Color: return dark.lerp(light, pow(b.rng.randf(), 1.6))
	b.facets(tris, base + axis * length * 0.5, col)

static func _handaxe(b: MB) -> void:
	_blade(b, Vector3(0, -0.07, 0), Vector3.UP, Vector3.BACK, 0.2, [0.03, 0.05, 0.056, 0.052, 0.042, 0.028, 0.004], 0.021, Color("3a4149"), Color("7f8a91"), 9)

static func _axe(b: MB) -> void:
	_shaft(b, -0.17, 0.47, 0.0175, Color("7a5836"))
	b.ball(Vector3(0, 0.43, 0), Vector3(0.027, 0.06, 0.03), _wood(Color("6d4d2f")), MB.RAW, 10, 8)
	_blade(b, Vector3(0, 0.43, 0.075), Vector3(0, -0.06, -1).normalized(), Vector3.UP, 0.25, [0.016, 0.026, 0.032, 0.04, 0.05, 0.056, 0.044], 0.02, Color("4b5358"), Color("9aa3a3"), 8)
	for s: float in [-1.0, 1.0]:
		var rings := []
		for i in 13:
			var a := TAU * i / 12.0
			rings.append([Vector3(cos(a) * 0.031, 0.43 + sin(a) * 0.058 , sin(a) * 0.036 * s), 0.0045, 0.0045])
		b.tube(rings, 5, MB.flat(Color("b09a5c")), MB.RAW, 1, 0.0)
	_binding(b, 0.36, 0.395, 0.0225, 5)
	_binding(b, 0.465, 0.485, 0.022, 3)
	_binding(b, -0.06, 0.05, 0.0195, 9, Color("6e4a2c"))

static func _spear(b: MB) -> void:
	_shaft(b, -0.95, 1.05, 0.0155, Color("8d6b43"), 0.008)
	_blade(b, Vector3(0, 1.0, -0.004), Vector3.UP, Vector3.BACK, 0.235, [0.014, 0.026, 0.034, 0.033, 0.026, 0.015, 0.002], 0.011, Color("353b43"), Color("7b868e"), 10)
	_binding(b, 0.975, 1.055, 0.018, 11)
	_binding(b, -0.06, 0.08, 0.0175, 12, Color("6e4a2c"))
	for k in 9:
		b.lock(Vector3(0, 0.96, 0) + b._jit(0.008), Vector3(b.rng.randf_range(-1, 1), 0.1, b.rng.randf_range(-1, 1)), Vector3(b.rng.randf_range(-0.3, 0.3), -1, b.rng.randf_range(-0.3, 0.3)), 0.1, 0.007, Color("8a2f22") if k % 3 == 0 else Color("5a4632"), MB.RAW, 3)

static func _harpoon(b: MB) -> void:
	_shaft(b, -0.85, 0.92, 0.0145, Color("8d6b43"), 0.008)
	var ivory := func(p: Vector3, _n: Vector3) -> Color: return Color("cdbb92").lerp(Color("efe6cc"), 0.5 + 0.5 * sin(p.y * 60.0))
	b.tube([[Vector3(0, 0.88, 0), 0.013, 0.013], [Vector3(0, 1.0, 0), 0.0125, 0.014], [Vector3(0, 1.12, 0), 0.009, 0.011], [Vector3(0, 1.22, 0), 0.0015, 0.0015]], 8, ivory, MB.SMOOTH, 3)
	for k in 6:
		var y := 0.98 + k * 0.032
		var s := -1.0 if k % 2 == 0 else 1.0
		b.tube([[Vector3(0, y + 0.02, s * 0.006), 0.006, 0.007], [Vector3(0, y + 0.004, s * 0.022), 0.0045, 0.0055], [Vector3(0, y - 0.018, s * 0.034), 0.0008, 0.0008]], 6, ivory, MB.SMOOTH, 2, 0.3)
	_binding(b, 0.86, 0.94, 0.0165, 11)
	_binding(b, -0.05, 0.06, 0.0165, 9, Color("6e4a2c"))
	for k in 5:
		b.lock(Vector3(0, 0.85, 0.012), Vector3(0.2, -0.4, 1) + b._jit(0.3), Vector3(0, -1, 0) + b._jit(0.15), 0.16, 0.0035, Color("b09a5c"))

static func _torch(b: MB) -> void:
	_shaft(b, -0.2, 0.42, 0.017, Color("6d4e30"))
	b.tube([[Vector3(0, 0.36, 0), 0.022, 0.022], [Vector3(0, 0.42, 0), 0.043, 0.043], [Vector3(0, 0.5, 0), 0.046, 0.046], [Vector3(0, 0.555, 0), 0.03, 0.03]], 10,
		func(p: Vector3, _n: Vector3) -> Color: return Color("8d7a45").lerp(Color("1b1512"), smoothstep(0.4, 0.5, p.y)), MB.RAW, 3, 0.7, 0.008, 40.0)
	b.fur(90, 0.045, 0.004, Vector3.UP, 0.25, func(p: Vector3, _n: Vector3) -> Color: return Color("a08c52").lerp(Color("241a14"), smoothstep(0.4, 0.49, p.y)))
	_binding(b, 0.37, 0.43, 0.036, 5)

static func _digger(b: MB) -> void:
	_shaft(b, -0.55, 0.62, 0.021, Color("7a5836"), 0.014)
	b.tube([[Vector3(0, 0.56, 0), 0.022, 0.022], [Vector3(0, 0.68, 0), 0.034, 0.016], [Vector3(0, 0.8, 0), 0.028, 0.011], [Vector3(0, 0.9, 0), 0.006, 0.004]], 8, _wood(Color("b08a58")), MB.RAW, 3, 0.4)
	_binding(b, 0.52, 0.6, 0.024, 7)
	_binding(b, -0.06, 0.06, 0.023, 9, Color("6e4a2c"))

static func _stick(b: MB) -> void:
	b.tube([[Vector3(0, -0.38, 0), 0.016, 0.016], [Vector3(0.012, -0.15, 0.01), 0.0155, 0.0155], [Vector3(-0.006, 0.1, -0.012), 0.013, 0.013], [Vector3(0.022, 0.4, 0), 0.008, 0.008]], 8, _wood(Color("77573a")), MB.RAW, 4, 0.4, 0.003, 25.0)
	b.tube([[Vector3(0, 0.05, 0), 0.008, 0.008], [Vector3(-0.05, 0.13, 0.03), 0.007, 0.007], [Vector3(-0.07, 0.22, 0.05), 0.003, 0.003]], 6, _wood(Color("77573a")), MB.RAW, 2)
	b.tube([[Vector3(0, -0.12, 0), 0.008, 0.008], [Vector3(0.04, -0.07, -0.02), 0.005, 0.005]], 6, _wood(Color("77573a")), MB.RAW, 2)

static func _log(b: MB) -> void:
	b.tube([[Vector3(0, -0.4, 0), 0.085, 0.08], [Vector3(0.008, -0.1, 0), 0.08, 0.084], [Vector3(-0.004, 0.15, 0), 0.082, 0.078], [Vector3(0, 0.4, 0), 0.078, 0.08]], 14, _wood(Color("5a402a")), MB.RAW, 5, 0.0, 0.012, 22.0)
	for s: float in [-1.0, 1.0]:
		var rings := func(p: Vector3, _n: Vector3) -> Color: return Color("c79b63").lerp(Color("91683c"), 0.5 + 0.5 * sin(Vector2(p.x, p.z).length() * 420.0))
		b.tube([[Vector3(0, s * 0.402, 0), 0.077, 0.077], [Vector3(0, s * 0.407, 0), 0.055, 0.055], [Vector3(0, s * 0.409, 0), 0.03, 0.03], [Vector3(0, s * 0.41, 0), 0.001, 0.001]], 14, rings, MB.RAW, 3, 0.0)
	b.tube([[Vector3(0.06, 0.12, 0), 0.024, 0.024], [Vector3(0.12, 0.17, 0.01), 0.02, 0.02]], 8, _wood(Color("5a402a")), MB.RAW, 2, 0.1)

static func _rock(b: MB) -> void:
	var tris := _boulder(b, Vector3(0.1, 0.075, 0.085), 0.3)
	b.facets(tris, Vector3.ZERO, func(p: Vector3, _n: Vector3) -> Color: return Color("77746c").lerp(Color("a3a095"), clampf(0.5 + p.y * 5.0 + b.rng.randf_range(-0.2, 0.2), 0, 1)), MB.RAW)

static func _boulder(b: MB, r: Vector3, rough: float) -> PackedVector3Array:
	var pts := []
	for i in 7:
		var row := []
		for j in 9:
			var th := PI * i / 6.0
			var ph := TAU * (j + 0.5 * (i % 2)) / 9.0
			var d := Vector3(cos(ph) * sin(th), cos(th), sin(ph) * sin(th))
			row.append(d * r * (1.0 + b.noise.get_noise_3dv(d * 2.3) * rough * 2.2))
		pts.append(row)
	var tris := PackedVector3Array()
	for i in 6:
		for j in 9:
			var k := (j + 1) % 9
			tris.append_array(PackedVector3Array([pts[i][j], pts[i][k], pts[i + 1][j], pts[i][k], pts[i + 1][k], pts[i + 1][j]]))
	return tris

static func _flint(b: MB) -> void:
	var tris := _boulder(b, Vector3(0.06, 0.05, 0.075), 0.35)
	b.facets(tris, Vector3.ZERO, func(p: Vector3, _n: Vector3) -> Color:
		return Color("d4cbb4").darkened(b.rng.randf() * 0.15) if p.z + p.y * 0.6 < -0.012 else Color("2f353d").lerp(Color("6a747c"), b.rng.randf()))

static func _bast(b: MB) -> void:
	for k in 9:
		var rings := []
		var r := 0.055 + b.rng.randf_range(-0.012, 0.012)
		var tilt := b.rng.randf_range(-0.25, 0.25)
		for i in 17:
			var a := TAU * i / 16.0
			rings.append([Vector3(cos(a) * r, sin(a) * r * 1.5, sin(a + k) * 0.012 + tilt * cos(a) * 0.05 + (k - 4) * 0.004), 0.005, 0.0035])
		b.tube(rings, 5, MB.flat(Color("a59a58").lerp(Color("7f6f3c"), b.rng.randf())), MB.RAW, 1, 0.0)
	_binding(b, -0.02, 0.02, 0.03, 5, Color("7f6f3c"))
	for k in 10:
		b.lock(Vector3(0, -0.08, 0) + b._jit(0.015), Vector3(0, -1, 0) + b._jit(0.5), Vector3(0, -1, 0) + b._jit(0.2), 0.1, 0.004, Color("a59a58"))

static func _hide(b: MB, col := Color("7d5535"), tufts := 180) -> void:
	for k in 3:
		var z := (k - 1) * 0.055
		b.tube([[Vector3(-0.17, 0, z), 0.034, 0.03], [Vector3(0, 0.004, z), 0.037, 0.033], [Vector3(0.17, 0, z), 0.034, 0.03]], 12, MB.flat(col), MB.RAW, 4, 0.3, 0.012, 14.0)
		b.fur(tufts, 0.035, 0.006, Vector3(0.3, -0.6, 0.5), 0.25, MB.flat(col))
	for x: float in [-0.09, 0.09]:
		var rings := []
		for i in 13:
			var a := TAU * i / 12.0
			rings.append([Vector3(x, sin(a) * 0.044, cos(a) * 0.1), 0.006, 0.006])
		b.tube(rings, 5, MB.flat(Color("b09a5c")), MB.RAW, 1, 0.0)

static func _bag(b: MB) -> void:
	b.tube([[Vector3(0, -0.16, 0), 0.09, 0.06], [Vector3(0, -0.08, 0), 0.13, 0.085], [Vector3(0, 0.03, 0), 0.105, 0.07], [Vector3(0, 0.09, 0), 0.05, 0.04], [Vector3(0, 0.13, 0), 0.075, 0.055]], 16, MB.flat(Color("86582f")), MB.RAW, 4, 0.5, 0.015, 12.0)
	_binding(b, 0.085, 0.1, 0.05, 3)
	b.tube([[Vector3(-0.09, 0.03, 0), 0.009, 0.004], [Vector3(-0.1, 0.25, 0.02), 0.01, 0.004], [Vector3(0, 0.38, 0.03), 0.01, 0.004], [Vector3(0.1, 0.25, 0.02), 0.01, 0.004], [Vector3(0.09, 0.03, 0), 0.009, 0.004]], 6, MB.flat(Color("6d4526")), MB.RAW, 4)

static func _bone(b: MB) -> void:
	var col := MB.flat(Color("dfd3b4"))
	b.tube([[Vector3(0, -0.12, 0), 0.017, 0.015], [Vector3(0, 0, 0.004), 0.011, 0.011], [Vector3(0, 0.12, 0), 0.017, 0.015]], 10, col, MB.SMOOTH, 4)
	for y: float in [-0.13, 0.13]:
		for x: float in [-0.014, 0.014]:
			b.ball(Vector3(x, y, 0), Vector3(0.018, 0.017, 0.017), col, MB.SMOOTH, 10, 7)

static func _berries(b: MB) -> void:
	for k in 13:
		var a := k * 2.4
		var r := 0.032 * sqrt(k / 13.0)
		b.ball(Vector3(cos(a) * r, b.rng.randf_range(-0.012, 0.014) - k * 0.001, sin(a) * r), Vector3.ONE * b.rng.randf_range(0.0105, 0.0135), MB.flat(Color("9c1f35").lerp(Color("5d1230"), b.rng.randf())), MB.SMOOTH, 9, 6)
	for k in 3:
		var a := k * 2.1
		b.tube([[Vector3(cos(a) * 0.015, 0.012, sin(a) * 0.015), 0.006, 0.002], [Vector3(cos(a) * 0.045, 0.024, sin(a) * 0.045), 0.018, 0.002], [Vector3(cos(a) * 0.08, 0.016, sin(a) * 0.08), 0.002, 0.001]], 6, MB.flat(Color("5c7038")), MB.RAW, 3)

static func _meat(b: MB, flesh: Color, fat: Color) -> void:
	b.tube([[Vector3(0, 0.0, 0), 0.03, 0.028], [Vector3(0, 0.06, 0), 0.062, 0.05], [Vector3(0, 0.13, 0), 0.066, 0.054], [Vector3(0, 0.2, 0), 0.035, 0.03]], 14,
		func(p: Vector3, _n: Vector3) -> Color: return flesh.lerp(fat, smoothstep(0.25, 0.75, 0.5 + 0.5 * sin(p.y * 90.0 + p.x * 60.0)) * 0.45), MB.SMOOTH, 4, 0.8, 0.012, 16.0)
	b.tube([[Vector3(0, -0.09, 0), 0.011, 0.011], [Vector3(0, 0.02, 0), 0.0095, 0.0095]], 8, MB.flat(Color("dfd3b4")), MB.SMOOTH, 2)
	for x: float in [-0.01, 0.01]:
		b.ball(Vector3(x, -0.095, 0), Vector3.ONE * 0.014, MB.flat(Color("dfd3b4")), MB.SMOOTH, 8, 6)

static func _fish(b: MB, back: Color, belly: Color) -> void:
	var col := func(p: Vector3, _n: Vector3) -> Color:
		var m := belly.lerp(back, smoothstep(-0.012, 0.022, -p.z))
		return m.lerp(back.darkened(0.45), 0.5 * smoothstep(0.55, 0.95, sin(p.y * 120.0) * sin(p.z * 190.0 + 1.0)))
	b.tube([[Vector3(0, -0.13, 0), 0.008, 0.014], [Vector3(0, -0.06, 0), 0.02, 0.032], [Vector3(0, 0.03, 0), 0.026, 0.042], [Vector3(0, 0.1, 0), 0.02, 0.03], [Vector3(0, 0.15, 0), 0.007, 0.01]], 14, col, MB.SMOOTH, 4)
	for s: float in [-1.0, 1.0]:
		b.ball(Vector3(s * 0.0165, 0.115, -0.006), Vector3(0.004, 0.006, 0.006), MB.flat(Color("e5d9a0")), MB.EYE, 8, 6)
		b.ball(Vector3(s * 0.0195, 0.115, -0.006), Vector3(0.002, 0.0035, 0.0035), MB.flat(Color("0a0a0a")), MB.EYE, 6, 5)
		b.tube([[Vector3(0, -0.13, 0), 0.003, 0.01], [Vector3(0, -0.165, s * 0.025), 0.002, 0.014], [Vector3(0, -0.2, s * 0.045), 0.001, 0.004]], 6, MB.flat(back), MB.SMOOTH, 2, 0.2)
		b.tube([[Vector3(s * 0.022, 0.065, 0.008), 0.002, 0.008], [Vector3(s * 0.04, 0.03, 0.014), 0.001, 0.012]], 6, MB.flat(back), MB.SMOOTH, 2, 0.2)
	b.tube([[Vector3(0, 0.06, -0.03), 0.002, 0.012], [Vector3(0, 0.02, -0.048), 0.002, 0.014], [Vector3(0, -0.05, -0.035), 0.001, 0.008]], 6, MB.flat(back), MB.SMOOTH, 2, 0.2)
