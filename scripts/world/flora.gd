extends RefCounted
## Meshes and materials of plants and stones. Everything is shared and cached.
const MB = preload("res://scripts/world/mesh_builder.gd")
const Tex = preload("res://scripts/world/tex.gd")
const G = preload("res://scripts/world/wglobals.gd")

static var cache := {}

static func mat(kind: String) -> ShaderMaterial:
	var key := "mat_" + kind
	if cache.has(key):
		return cache[key]
	var m: ShaderMaterial
	var bark := {"t_rock": Tex.noise("rock"), "t_fine": Tex.noise("fine")}
	var rock := {"t_rock": Tex.noise("rock"), "t_fine": Tex.noise("fine"), "n_rock": Tex.normal("rock")}
	match kind:
		"bark":
			m = G.material("bark", bark)
		"bark_pine":
			bark.merge({"dark": Color(0.17, 0.12, 0.09), "light": Color(0.42, 0.31, 0.22), "upper": Color(0.72, 0.42, 0.22), "upper_from": 4.0})
			m = G.material("bark", bark)
		"bark_birch":
			bark["birch"] = 1.0
			m = G.material("bark", bark)
		"wood_dry":
			bark.merge({"dark": Color(0.29, 0.22, 0.16), "light": Color(0.58, 0.49, 0.38)})
			m = G.material("bark", bark)
		"cut":
			bark.merge({"dark": Color(0.58, 0.40, 0.22), "light": Color(0.83, 0.66, 0.42)})
			m = G.material("bark", bark)
		"spruce":
			m = G.material("foliage", {"card": Tex.card("spruce"), "color_a": Color(0.15, 0.25, 0.15), "color_b": Color(0.35, 0.46, 0.24), "sway": 0.10, "glow": 0.2})
		"pine":
			m = G.material("foliage", {"card": Tex.card("needles"), "color_a": Color(0.20, 0.30, 0.17), "color_b": Color(0.43, 0.52, 0.28), "sway": 0.10, "glow": 0.25})
		"birch":
			m = G.material("foliage", {"card": Tex.card("birch"), "color_a": Color(0.25, 0.36, 0.12), "color_b": Color(0.48, 0.56, 0.21), "deciduous": 1.0, "sway": 0.16, "glow": 0.5,
				"autumn_a": Color(0.80, 0.60, 0.13), "autumn_b": Color(0.78, 0.42, 0.10)})
		"bush":
			m = G.material("foliage", {"card": Tex.card("bush"), "color_a": Color(0.15, 0.25, 0.09), "color_b": Color(0.33, 0.43, 0.17), "deciduous": 0.8, "sway": 0.06, "glow": 0.35,
				"autumn_a": Color(0.66, 0.30, 0.12), "autumn_b": Color(0.60, 0.13, 0.09)})
		"rock":
			m = G.material("rock", rock)
		"pebble":
			rock.merge({"crust_amount": 0.15, "scale": 1.6})
			m = G.material("rock", rock)
		"flint":
			rock.merge({"dark": Color(0.09, 0.10, 0.12), "light": Color(0.33, 0.35, 0.38), "crust": Color(0.80, 0.76, 0.66), "crust_amount": 0.75, "gloss": 0.9, "scale": 1.7})
			m = G.material("rock", rock)
	cache[key] = m
	return m

static func plain(name: String, color: Color, rough := 0.9) -> StandardMaterial3D:
	var key := "plain_" + name
	if not cache.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = color
		m.roughness = rough
		m.vertex_color_use_as_albedo = true
		cache[key] = m
	return cache[key]

static func mesh(kind: String, variant := 0) -> ArrayMesh:
	var key := "%s_%d" % [kind, variant]
	if cache.has(key):
		return cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = key.hash()
	var m := ArrayMesh.new()
	match kind:
		"spruce": _spruce(m, rng, false)
		"spruce_far": _spruce(m, rng, true)
		"pine": _pine(m, rng)
		"birch": _birch(m, rng, 78)
		"birch_far": _birch(m, rng, 22)
		"stump": _stump(m, rng)
		"bush": _bush(m, rng)
		"berries": _berries(m, rng)
		"reed": _reed(m, rng)
		"stubble": _stubble(m, rng)
		"deadwood": _deadwood(m, rng)
		"boulder": _stone(m, rng, 4, mat("rock"), Vector3(1.0, 0.78, 0.9))
		"cobbles": _cobbles(m, rng)
		"flint": _flint(m, rng)
		"grass": _grass(m, rng, 10, 1.0)
		"grass_far": _grass(m, rng, 7, 1.7)
		"fern": _fern(m, rng)
		"flower": _flower(m, rng)
	cache[key] = m
	return m

static func _trunk(b: MB, rng: RandomNumberGenerator, height: float, radius: float, bend: float, sides := 9) -> PackedVector3Array:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	var lean := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * bend
	for i in 9:
		var t := i / 8.0
		path.append(Vector3(0, -0.4 + t * (height + 0.4), 0) + lean * sin(t * PI) * height * 0.06)
		var flare := 0.65 * exp(-t * height * 1.4)
		radii.append(radius * (pow(1.0 - t, 0.8) * 0.94 + 0.06 + flare))
	b.tube(path, radii, sides, Color.WHITE, false)
	return path

static func _along(path: PackedVector3Array, t: float) -> Vector3:
	var f := clampf(t, 0.0, 0.9999) * (path.size() - 1)
	return path[int(f)].lerp(path[int(f) + 1], f - int(f))

static func _spruce(m: ArrayMesh, rng: RandomNumberGenerator, far: bool) -> void:
	var h := rng.randf_range(10.5, 14.0)
	var trunk := MB.new()
	var path := _trunk(trunk, rng, h, 0.23, 0.15, 5 if far else 9)
	trunk.commit(m, mat("bark"))
	var b := MB.new()
	var count := 46 if far else 215
	var segs := 1 if far else 2
	var spread := rng.randf_range(0.24, 0.31)
	var gap := rng.randf() * TAU
	for k in count:
		var t := clampf((k + rng.randf()) / count, 0.0, 1.0)
		t = 1.0 - pow(1.0 - t, 1.25)
		var y := lerpf(0.9 if far else 2.0, h * 0.985, t)
		var a := k * 2.39996 + rng.randf_range(-0.35, 0.35)
		var length := lerpf(h * spread, 0.4, pow(t, 0.9)) * rng.randf_range(0.7, 1.15) * (1.0 + 0.12 * sin(a + gap))
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var width := length * (0.6 if far else 0.33) + 0.13
		var base := _along(path, y / h)
		var rise := lerpf(-0.12, 0.7, t * t) + rng.randf_range(-0.12, 0.1)
		var tone := rng.randf_range(-0.12, 0.12)
		var roll := rng.randf_range(-0.35, 0.35)
		var prev := -1
		for s in segs + 1:
			var q := float(s) / segs
			var p := base + dir * length * q + Vector3.UP * length * (rise * q - 0.50 * q * q + 0.24 * q * q * q)
			var n := (dir * (0.45 + 0.5 * q) + Vector3.UP * 0.65).normalized()
			var shade := clampf(0.26 + 0.62 * q + 0.18 * t + tone, 0.0, 1.0)
			var c := Color(shade, 0.0, 0.0, q * (0.4 + 0.6 * t))
			var fold := Vector3.DOWN * width * 0.45
			var tilt := Vector3.UP * roll * width
			var row := b.vert(p - side * width + fold - tilt, (n - side * 0.6).normalized(), Vector2(0, 1.0 - q), c)
			b.vert(p, n, Vector2(0.5, 1.0 - q), c)
			b.vert(p + side * width + fold + tilt, (n + side * 0.6).normalized(), Vector2(1, 1.0 - q), c)
			if prev >= 0:
				b.quad(prev, row, row + 1, prev + 1)
				b.quad(prev + 1, row + 1, row + 2, prev + 2)
			prev = row
	b.commit(m, mat("spruce"))

static func _cluster(b: MB, rng: RandomNumberGenerator, center: Vector3, size: float, count: int, crown: Vector3, crown_r: float, flat := 1.0) -> void:
	for i in count:
		var o := Vector3(rng.randfn(), rng.randfn() * flat * 0.6, rng.randfn()) * size * 0.34
		var axis := Vector3(rng.randfn(), rng.randfn() + 0.4, rng.randfn()).normalized()
		var right := axis.cross(Vector3(rng.randfn(), rng.randfn(), rng.randfn())).normalized()
		var up := axis.cross(right)
		var p := center + o
		var n := ((p - crown) / crown_r + Vector3.UP * 0.35).normalized()
		var shade := clampf(0.5 + 0.28 * n.y + 0.22 * (p - crown).length() / crown_r + rng.randf_range(-0.1, 0.1), 0.25, 1.0)
		var s := size * rng.randf_range(0.42, 0.62)
		b.card(p, right * s, up * s, n, Color(shade, rng.randf(), 0, clampf(p.y * 0.08, 0.1, 0.9)))

static func _pine(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var h := rng.randf_range(11.5, 15.0)
	var trunk := MB.new()
	var path := _trunk(trunk, rng, h, 0.25, 0.9)
	var b := MB.new()
	var crown := _along(path, 0.8)
	for i in 15:
		var t := lerpf(0.52, 0.99, (i + rng.randf() * 0.5) / 15.0)
		var base := _along(path, t)
		var a := i * 2.4 + rng.randf_range(-0.3, 0.3)
		var length := lerpf(3.3, 0.7, pow((t - 0.52) / 0.47, 1.3)) * rng.randf_range(0.7, 1.1)
		var tip := base + Vector3(cos(a), rng.randf_range(0.12, 0.42), sin(a)) * length
		var mid := base.lerp(tip, 0.5) - Vector3(0, 0.12 * length, 0)
		trunk.tube(PackedVector3Array([base, mid, tip]), PackedFloat32Array([0.075, 0.05, 0.02]), 4, Color.WHITE, false)
		_cluster(b, rng, tip, 1.5, 8, crown, 3.2, 0.6)
		_cluster(b, rng, base.lerp(tip, 0.6), 1.3, 5, crown, 3.2, 0.6)
	trunk.commit(m, mat("bark_pine"))
	b.commit(m, mat("pine"))

static func _birch(m: ArrayMesh, rng: RandomNumberGenerator, cards: int) -> void:
	var h := rng.randf_range(8.5, 11.5)
	var trunk := MB.new()
	var path := _trunk(trunk, rng, h, 0.145, 1.6, 8 if cards > 40 else 4)
	var b := MB.new()
	var crown := _along(path, 0.68)
	var arms := 13
	for i in arms:
		var t := lerpf(0.3, 0.97, float(i) / arms)
		var base := _along(path, t)
		var a := i * 2.4 + rng.randf_range(-0.4, 0.4)
		var length := lerpf(2.5, 0.8, t) * rng.randf_range(0.8, 1.15)
		var tip := base + Vector3(cos(a) * 0.8, rng.randf_range(0.45, 0.8), sin(a) * 0.8) * length
		if cards > 40:
			trunk.tube(PackedVector3Array([base, base.lerp(tip, 0.5) + Vector3(0, 0.1, 0), tip]), PackedFloat32Array([0.045, 0.03, 0.01]), 4, Color.WHITE, false)
		var n := maxi(1, cards / arms)
		var size := 1.45 if cards > 40 else 2.3
		_cluster(b, rng, tip - Vector3(0, 0.2, 0), size, n - n / 3, crown, 2.9, 1.5)
		_cluster(b, rng, base.lerp(tip, 0.55) - Vector3(0, 0.3, 0), size, n / 3, crown, 2.9, 1.5)
	trunk.commit(m, mat("bark_birch"))
	b.commit(m, mat("birch"))

static func _stump(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	b.tube(PackedVector3Array([Vector3(0, -0.3, 0), Vector3(0, 0.05, 0), Vector3(0, 0.42, 0)]), PackedFloat32Array([0.42, 0.33, 0.25]), 10, Color.WHITE, false)
	b.commit(m, mat("bark"))
	var c := MB.new()
	var center := c.vert(Vector3(0, 0.55, 0), Vector3.UP, Vector2(0.5, 0.5))
	for s in 11:
		var a := TAU * s / 10.0
		c.vert(Vector3(cos(a) * 0.25, 0.41 + rng.randf_range(-0.03, 0.05), sin(a) * 0.25), Vector3.UP, Vector2(s * 0.1, 1))
	for s in 10:
		c.tri(center, center + 1 + s, center + 2 + s)
	c.commit(m, mat("cut"))

static func _bush(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var stems := MB.new()
	var b := MB.new()
	var crown := Vector3(0, 0.45, 0)
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf_range(-0.3, 0.3)
		var tip := Vector3(cos(a) * rng.randf_range(0.35, 0.7), rng.randf_range(0.55, 1.05), sin(a) * rng.randf_range(0.35, 0.7))
		stems.tube(PackedVector3Array([Vector3(0, -0.1, 0), tip * 0.55 + Vector3(0, 0.05, 0), tip]), PackedFloat32Array([0.025, 0.017, 0.006]), 4, Color.WHITE, false)
		_cluster(b, rng, tip * 0.9, 0.85, 4, crown, 0.75)
		_cluster(b, rng, tip * 0.5, 0.7, 2, crown, 0.75)
	stems.commit(m, mat("bark"))
	b.commit(m, mat("bush"))

static func _berries(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 17:
		var d := Vector3(rng.randfn(), absf(rng.randfn()) * 0.7 + 0.15, rng.randfn()).normalized()
		var p := Vector3(0, 0.38, 0) + d * Vector3(0.74, 0.62, 0.74) * rng.randf_range(0.88, 1.08)
		for k in 3:
			var q := p + Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * 0.05
			b.ball(q, Vector3.ONE * rng.randf_range(0.024, 0.032), Color(1, rng.randf_range(0.7, 1.0), 1), 3, 5)
	b.commit(m, plain("berry", Color(0.62, 0.05, 0.08), 0.32))

static func _blade(b: MB, base: Vector3, dir: Vector3, height: float, width: float, lean: float, segs: int) -> void:
	var side := Vector3(-dir.z, 0, dir.x) * width
	var n := (dir + Vector3.UP * 0.6).normalized()
	var prev := -1
	for s in segs + 1:
		var q := float(s) / segs
		var p := base + Vector3.UP * height * (q - 0.18 * lean * q * q) + dir * lean * height * q * q
		var c := Color(q, 0.0, 0.0, q)
		if s == segs:
			var tip := b.vert(p, n, Vector2(0.5, 0), c)
			b.tri(prev, tip, prev + 1)
		else:
			var row := b.vert(p - side * (1.0 - q * 0.7), n, Vector2(0, 1.0 - q), c)
			b.vert(p + side * (1.0 - q * 0.7), n, Vector2(1, 1.0 - q), c)
			if prev >= 0:
				b.quad(prev, row, row + 1, prev + 1)
			prev = row

static func _grass(m: ArrayMesh, rng: RandomNumberGenerator, blades: int, scale: float) -> void:
	var b := MB.new()
	for i in blades:
		var a := rng.randf() * TAU
		var base := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * 0.2 * scale
		_blade(b, base, Vector3(cos(a), 0, sin(a)), rng.randf_range(0.18, 0.50) * lerpf(1.0, scale, 0.25), 0.0085 * scale, rng.randf_range(0.15, 0.7), 2 if scale > 1.2 else 3)
	b.commit(m, null)

static func _fern(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 8:
		var a := TAU * i / 8.0 + rng.randf_range(-0.2, 0.2)
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x)
		var length := rng.randf_range(0.55, 0.85)
		var prev := -1
		for s in 5:
			var q := s / 4.0
			var p := dir * length * q + Vector3.UP * length * (1.15 * q - 0.95 * q * q)
			var c := Color(0.25 + q * 0.75, 0, 0, q * 0.5)
			var row := b.vert(p - side * 0.17, Vector3.UP, Vector2(0, 1.0 - q), c)
			b.vert(p + side * 0.17, Vector3.UP, Vector2(1, 1.0 - q), c)
			if prev >= 0:
				b.quad(prev, row, row + 1, prev + 1)
			prev = row
	b.commit(m, null)

static func _flower(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 3:
		var a := rng.randf() * TAU
		var base := Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12))
		var h := rng.randf_range(0.3, 0.5)
		_blade(b, base, Vector3(cos(a), 0, sin(a)), h, 0.006, 0.05, 2)
		var top := base + Vector3(cos(a) * 0.05 * h, h * 0.98, sin(a) * 0.05 * h)
		for k in 6:
			var q := TAU * k / 6.0
			var o := Vector3(cos(q), 0, sin(q))
			var w := Vector3(-o.z, 0, o.x) * 0.013
			var v := b.vert(top, Vector3.UP, Vector2.ZERO, Color(0.3, 1, 0, 1))
			b.vert(top + o * 0.022 - w + Vector3(0, 0.012, 0), Vector3.UP, Vector2.ZERO, Color(0.8, 1, 0, 1))
			b.vert(top + o * 0.036 + Vector3(0, 0.022, 0), Vector3.UP, Vector2.ZERO, Color(1, 1, 0, 1))
			b.vert(top + o * 0.022 + w + Vector3(0, 0.012, 0), Vector3.UP, Vector2.ZERO, Color(0.8, 1, 0, 1))
			b.quad(v, v + 1, v + 2, v + 3)
		b.ball(top + Vector3(0, 0.008, 0), Vector3(0.011, 0.008, 0.011), Color(1, 1, 1, 1), 3, 5)
	b.commit(m, null)

static func reed_material() -> StandardMaterial3D:
	return plain("reed", Color(1, 1, 1))

static func _reed(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 24:
		var a := rng.randf() * TAU
		var base := Vector3(rng.randfn(), 0, rng.randfn()) * 0.25 + Vector3(0, -0.3, 0)
		var first := b.verts.size()
		_blade(b, base, Vector3(cos(a), 0, sin(a)), rng.randf_range(1.3, 2.2), 0.02, rng.randf_range(0.05, 0.35), 4)
		var tone := rng.randf_range(0.75, 1.1)
		for v in range(first, b.verts.size()):
			var q := b.colors[v].r
			b.colors[v] = Color(lerpf(0.10, 0.27, q) * tone, lerpf(0.12, 0.23, q) * tone, lerpf(0.04, 0.09, q) * tone)
	for i in 5:
		var base := Vector3(rng.randfn() * 0.22, -0.3, rng.randfn() * 0.22)
		var h := rng.randf_range(1.8, 2.4)
		var top := base + Vector3(rng.randf_range(-0.1, 0.1), h, rng.randf_range(-0.1, 0.1))
		b.tube(PackedVector3Array([base, top]), PackedFloat32Array([0.012, 0.007]), 4, Color(0.22, 0.19, 0.08), false)
		b.ball(top, Vector3(0.028, 0.13, 0.028), Color(0.13, 0.06, 0.025), 5, 6)
	b.commit(m, _double_sided(reed_material()))

static func _double_sided(m: StandardMaterial3D) -> StandardMaterial3D:
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m

static func _stubble(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 22:
		var base := Vector3(rng.randfn(), 0, rng.randfn()) * 0.25
		b.tube(PackedVector3Array([base - Vector3(0, 0.3, 0), base + Vector3(0, rng.randf_range(0.08, 0.2), 0)]), PackedFloat32Array([0.014, 0.012]), 4, Color(0.45, 0.42, 0.22), true)
	b.commit(m, reed_material())

static func crooked(b: MB, rng: RandomNumberGenerator, from: Vector3, to: Vector3, r0: float, r1: float, wobble := 0.05, sides := 6) -> void:
	var path := PackedVector3Array()
	var radii := PackedFloat32Array()
	for i in 6:
		var t := i / 5.0
		var j := Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()) * wobble * sin(t * PI)
		path.append(from.lerp(to, t) + j)
		radii.append(lerpf(r0, r1, t) * rng.randf_range(0.9, 1.1))
	b.tube(path, radii, sides)

static func _deadwood(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 6:
		var a := rng.randf_range(-0.7, 0.7) + (PI if i % 2 else 0.0)
		var length := rng.randf_range(0.5, 0.85)
		var c := Vector3(rng.randf_range(-0.2, 0.2), 0.04 + i * 0.035, rng.randf_range(-0.2, 0.2))
		var d := Vector3(cos(a), rng.randf_range(-0.03, 0.05), sin(a)) * length
		crooked(b, rng, c - d, c + d, 0.035, 0.016, 0.035)
		var fork := c + d * 0.3
		crooked(b, rng, fork, fork + d.rotated(Vector3.UP, 0.7) * 0.45 + Vector3(0, 0.08, 0), 0.018, 0.007, 0.015, 5)
	b.commit(m, mat("wood_dry"))

static func _ico(level: int) -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v := PackedVector3Array([Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0), Vector3(0, -1, t), Vector3(0, 1, t),
		Vector3(0, -1, -t), Vector3(0, 1, -t), Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)])
	for i in v.size():
		v[i] = v[i].normalized()
	var f := PackedInt32Array([0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1])
	for l in level:
		var mids := {}
		var nf := PackedInt32Array()
		for k in range(0, f.size(), 3):
			var m := PackedInt32Array()
			for e in 3:
				var a := f[k + e]
				var b := f[k + (e + 1) % 3]
				var key := mini(a, b) * 100000 + maxi(a, b)
				if not mids.has(key):
					mids[key] = v.size()
					v.append(((v[a] + v[b]) * 0.5).normalized())
				m.append(mids[key])
			nf.append_array([f[k], m[0], m[2], f[k + 1], m[1], m[0], f[k + 2], m[2], m[1], m[0], m[1], m[2]])
		f = nf
	return [v, f]

static func add_stone(b: MB, rng: RandomNumberGenerator, level: int, xf: Transform3D, cuts := 9) -> void:
	var ico := _ico(level)
	var v: PackedVector3Array = ico[0]
	var f: PackedInt32Array = ico[1]
	var n := FastNoiseLite.new()
	n.seed = rng.randi() & 0xffff
	n.frequency = 0.8
	n.fractal_octaves = 3
	var planes: Array[Plane] = []
	for i in cuts:
		planes.append(Plane(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized(), rng.randf_range(0.62, 0.9)))
	var pts := PackedVector3Array()
	for p in v:
		var q := p * (1.0 + n.get_noise_3dv(p * 1.3) * 0.38)
		for pl in planes:
			var over := pl.distance_to(q)
			if over > 0.0:
				q -= pl.normal * over * 0.9
		pts.append(xf * q)
	var nrm := PackedVector3Array()
	nrm.resize(pts.size())
	for k in range(0, f.size(), 3):
		var c := (pts[f[k + 1]] - pts[f[k]]).cross(pts[f[k + 2]] - pts[f[k]])
		for e in 3:
			nrm[f[k + e]] += c
	var start := b.verts.size()
	for i in pts.size():
		b.vert(pts[i], nrm[i].normalized(), Vector2.ZERO)
	for k in range(0, f.size(), 3):
		b.tri(start + f[k], start + f[k + 2], start + f[k + 1])

static func _stone(m: ArrayMesh, rng: RandomNumberGenerator, level: int, material: Material, squash: Vector3) -> void:
	var b := MB.new()
	add_stone(b, rng, level, Transform3D(Basis.from_scale(squash), Vector3.ZERO))
	b.commit(m, material)

static func _cobbles(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 6:
		var a := i * 2.4
		var r := 0.13 + 0.09 * i * 0.6
		var s := rng.randf_range(0.10, 0.2)
		var basis := Basis.from_euler(Vector3(rng.randf(), rng.randf() * TAU, rng.randf())).scaled(Vector3(s, s * 0.7, s * 0.9))
		add_stone(b, rng, 2, Transform3D(basis, Vector3(cos(a) * r, s * 0.4, sin(a) * r)), 5)
	b.commit(m, mat("pebble"))

static func _flint(m: ArrayMesh, rng: RandomNumberGenerator) -> void:
	var b := MB.new()
	for i in 6:
		var a := i * 2.4 + 0.5
		var r := 0.1 + 0.075 * i
		var s := rng.randf_range(0.11, 0.19)
		var basis := Basis.from_euler(Vector3(rng.randf() * 2.0, rng.randf() * TAU, rng.randf())).scaled(Vector3(s * 1.25, s * 0.75, s * 0.8))
		add_stone(b, rng, 1, Transform3D(basis, Vector3(cos(a) * r, s * 0.45, sin(a) * r)), 12)
	b.commit(m, mat("flint"))
