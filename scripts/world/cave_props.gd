extends Node3D
## Furnishing of the cave: beds, drying rack, seats, wall stones, paintings and the light that seeps in.
const MB = preload("res://scripts/world/mesh_builder.gd")
const Flora = preload("res://scripts/world/flora.gd")
const G = preload("res://scripts/world/wglobals.gd")
const Tex = preload("res://scripts/world/tex.gd")
const Painting = preload("res://scripts/world/painting.gd")

const BEDS := [[-5.3, -56.2, 0.5], [-6.0, -53.4, 1.35], [-3.2, -58.0, 0.1], [0.4, -58.3, -0.2], [-5.0, -50.6, 1.7]]

var gen: RefCounted
## Points other systems should not walk through: Vector3(x, z, radius).
var obstacles: Array[Vector3] = []
var probe: ReflectionProbe
var skylight: SpotLight3D
var rng := RandomNumberGenerator.new()

func _ready() -> void:
	rng.seed = 404
	for i in BEDS.size():
		_bed(Vector2(BEDS[i][0], BEDS[i][1]), BEDS[i][2], i)
	_rack(Vector2(4.9, -48.2), 0.35)
	_seat_log(Vector2(-2.7, -50.4), 1.45)
	_seat_log(Vector2(1.9, -53.3), -0.65)
	_wall_stones()
	_antlers(Vector2(2.2, -58.2))
	probe = ReflectionProbe.new()
	probe.position = Vector3(0, 3.75, -52.5)
	probe.size = Vector3(26, 15.5, 27.0)
	probe.interior = true
	probe.ambient_mode = ReflectionProbe.AMBIENT_COLOR
	probe.ambient_color = Color(0.5, 0.6, 0.75)
	probe.ambient_color_energy = 0.1
	probe.intensity = 0.15
	probe.blend_distance = 3.0
	probe.max_distance = 40.0
	add_child(probe)
	skylight = SpotLight3D.new()
	skylight.position = Vector3(0, 6.2, -36.8)
	skylight.rotation = Vector3(-0.28, 0, 0)
	skylight.spot_range = 20.0
	skylight.spot_angle = 58.0
	skylight.spot_attenuation = 1.1
	skylight.light_specular = 0.15
	skylight.shadow_enabled = false
	add_child(skylight)
	if DisplayServer.get_name() != "headless":
		_paint("herd", Vector2i(1024, 460), Vector3(0.3, 5.7, -53.0), Vector3(0.0, 0.02, -1.0), 6.4)
		_paint("hands", Vector2i(800, 460), Vector3(0.0, 5.0, -51.6), Vector3(1.0, 0.0, -0.12), 3.7)

func set_light(color: Color, energy: float, daylight: float) -> void:
	probe.ambient_color = color
	probe.ambient_color_energy = energy
	skylight.light_color = color.lerp(Color(1.0, 0.95, 0.86), 0.5)
	skylight.light_energy = daylight * 1.5
	skylight.visible = daylight > 0.02

func _ground(p: Vector2) -> Vector3:
	return Vector3(p.x, gen.height_at(p.x, p.y), p.y)

func _add(b: MB, m: Material, at := Vector3.ZERO, yaw := 0.0) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	b.commit(mesh, m)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.rotation.y = yaw
	add_child(mi)
	return mi

func _fur_material(i: int) -> ShaderMaterial:
	var pairs := [[Color(0.24, 0.14, 0.085), Color(0.52, 0.36, 0.22)], [Color(0.26, 0.20, 0.15), Color(0.50, 0.42, 0.32)], [Color(0.13, 0.09, 0.065), Color(0.34, 0.24, 0.16)]]
	var p: Array = pairs[i % 3]
	return G.material("fur", {"t_fine": Tex.noise("fine"), "t_fbm": Tex.noise("fbm"), "color_a": p[0], "color_b": p[1]})

func _bed(at: Vector2, yaw: float, i: int) -> void:
	var b := MB.new()
	var origin := _ground(at)
	var rings := 9
	var sides := 34
	var phase := rng.randf() * 9.0
	var height := func(x: float, z: float) -> float:
		var w := Vector2(x, z).rotated(-yaw) + at
		return gen.height_at(w.x, w.y) - origin.y
	var center := b.vert(Vector3(0, 0.13 + float(height.call(0.0, 0.0)), 0), Vector3.UP, Vector2(0.5, 0.5), Color(0.75, 0, 0))
	for r in range(1, rings + 1):
		var q := float(r) / rings
		for s in sides:
			var a := TAU * s / sides
			var legs := 0.30 * pow(maxf(0.0, cos(2.0 * a - 1.35)), 3.0) + 0.30 * pow(maxf(0.0, cos(2.0 * a + 1.35)), 3.0)
			var rad := (0.62 + 0.34 * absf(sin(a)) + legs * 0.8 + 0.04 * sin(a * 9.0 + phase)) * q
			var p := Vector3(cos(a) * rad * 0.85, 0, sin(a) * rad * 1.05)
			p.y = float(height.call(p.x, p.z)) + 0.02 + 0.115 * (1.0 - pow(q, 5.0)) + 0.018 * sin(p.x * 9.0 + phase) * cos(p.z * 7.0) * (1.0 - q)
			b.vert(p, (Vector3.UP + Vector3(cos(a), 0, sin(a)) * pow(q, 6.0) * 1.6).normalized(), Vector2(p.x, p.z) * 0.9, Color(0.75 - 0.5 * pow(q, 8.0), 0, 0))
	for s in sides:
		b.tri(center, 1 + s, 1 + (s + 1) % sides)
	for r in range(0, rings - 1):
		for s in sides:
			var o := 1 + r * sides
			b.quad(o + s, o + sides + s, o + sides + (s + 1) % sides, o + (s + 1) % sides)
	for k in 2600:
		var v := rng.randi_range(0, rings * sides) if k % 3 else rng.randi_range((rings - 2) * sides, rings * sides)
		var base := b.verts[v] + Vector3(rng.randf_range(-0.06, 0.06), -0.004, rng.randf_range(-0.06, 0.06))
		var lean := Vector3(rng.randf_range(-0.03, 0.03), 0.028, 0.05) + b.normals[v] * Vector3(1, 0.2, 1) * rng.randf_range(0.05, 0.1)
		var side := Vector3(0.009, 0, rng.randf_range(-0.009, 0.009))
		var uv := Vector2(base.x, base.z) * 0.9
		var x := b.vert(base - side, Vector3.UP, uv, Color(0.45, 0, 0))
		b.vert(base + side, Vector3.UP, uv, Color(0.45, 0, 0))
		b.vert(base + lean, Vector3.UP, uv, Color(1.0, 0, 0))
		b.tri(x, x + 2, x + 1)
	_add(b, _fur_material(i), origin, yaw)
	var roll := MB.new()
	roll.ball(Vector3(0, 0.17 + float(height.call(0.0, -0.75)), -0.75), Vector3(0.36, 0.105, 0.14), Color(0.8, 0, 0), 7, 12)
	_add(roll, _fur_material(i + 1), origin, yaw)

func _rack(at: Vector2, yaw: float) -> void:
	var o := _ground(at)
	var b := MB.new()
	for x: float in [-0.95, 0.95]:
		for z: float in [-0.42, 0.42]:
			Flora.crooked(b, rng, Vector3(x * 1.08, -0.08, z), Vector3(x, 1.72, -z * 0.22), 0.036, 0.022, 0.02)
	Flora.crooked(b, rng, Vector3(-1.25, 1.55, 0), Vector3(1.25, 1.57, 0), 0.032, 0.024, 0.015)
	Flora.crooked(b, rng, Vector3(-1.15, 0.92, 0.2), Vector3(1.15, 0.95, 0.2), 0.026, 0.02, 0.015)
	_add(b, Flora.mat("wood_dry"), o, yaw)
	var ties := MB.new()
	for x: float in [-0.95, 0.95]:
		ties.ball(Vector3(x, 1.555, 0), Vector3(0.055, 0.06, 0.06), Color.WHITE, 5, 8)
	_add(ties, Flora.plain("cord", Color(0.52, 0.45, 0.26)), o, yaw)
	var meat := MB.new()
	for i in 8:
		var x := -0.75 + i * 0.13
		var l := rng.randf_range(0.28, 0.5)
		meat.ball(Vector3(x, 1.54 - l * 0.5, 0.0), Vector3(0.035, l * 0.5, 0.016), Color.WHITE * rng.randf_range(0.8, 1.2), 7, 6)
	_add(meat, Flora.plain("jerky", Color(0.30, 0.085, 0.055), 0.65), o, yaw)
	var hide := MB.new()
	var cols := 8
	var rows := 8
	for j in rows + 1:
		for i in cols + 1:
			var u := float(i) / cols
			var v := float(j) / rows
			var w := 0.27 + 0.05 * sin(v * 8.0) + 0.05 * absf(v - 0.5)
			hide.vert(Vector3(0.62 + (u - 0.5) * 2.0 * w, 1.56 - v * 0.85, 0.05 + 0.03 * sin(u * 5.0 + v * 4.0)), Vector3(0, 0.1, 1), Vector2(u, v), Color(0.8, 0, 0))
	for j in rows:
		for i in cols:
			var k := j * (cols + 1) + i
			hide.quad(k, k + 1, k + cols + 2, k + cols + 1)
	_add(hide, _fur_material(1), o, yaw)
	_solid(at, Vector3(2.2, 1.6, 0.5), yaw, 0.8)

func _solid(at: Vector2, size: Vector3, yaw: float, radius: float) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	body.add_child(shape)
	body.position = _ground(at) + Vector3(0, size.y * 0.5, 0)
	body.rotation.y = yaw
	add_child(body)
	obstacles.append(Vector3(at.x, at.y, radius))

func _seat_log(at: Vector2, yaw: float) -> void:
	var b := MB.new()
	Flora.crooked(b, rng, Vector3(-0.85, 0.17, 0), Vector3(0.85, 0.19, 0), 0.21, 0.18, 0.02, 11)
	_add(b, Flora.mat("bark"), _ground(at), yaw)
	_solid(at, Vector3(1.7, 0.36, 0.38), yaw, 0.0)

func _wall_stones() -> void:
	var b := MB.new()
	for i in 46:
		var a := TAU * i / 46.0 + rng.randf_range(-0.05, 0.05)
		var dir := Vector2(cos(a), sin(a))
		var p := Vector2(0, -51.5)
		while gen.cave_clear(p.x, p.y, 3.6) > 0.25 and p.distance_to(Vector2(0, -51.5)) < 14.0:
			p += dir * 0.25
		if p.y > -39.0 or rng.randf() < 0.25:
			continue
		var s := rng.randf_range(0.14, 0.5)
		p -= dir * s * 0.35
		var basis := Basis.from_euler(Vector3(rng.randf() * 0.5, rng.randf() * TAU, rng.randf() * 0.5)).scaled(Vector3(s, s * 0.8, s * 0.95))
		Flora.add_stone(b, rng, 2, Transform3D(basis, Vector3(p.x, gen.height_at(p.x, p.y) + s * 0.25, p.y)), 8)
	_add(b, Flora.mat("pebble"))

func _antlers(at: Vector2) -> void:
	var b := MB.new()
	for side: float in [-1.0, 1.0]:
		var o := Vector3(side * 0.08, 0.08, 0)
		var tip := Vector3(side * 0.62, 0.75, 0.2)
		Flora.crooked(b, rng, o, tip, 0.028, 0.01, 0.05)
		for t: float in [0.35, 0.55, 0.75]:
			var p := o.lerp(tip, t)
			Flora.crooked(b, rng, p, p + Vector3(side * 0.05, 0.22, -0.2 + t * 0.2), 0.016, 0.005, 0.01, 5)
	for i in 7:
		var c := Vector3(rng.randf_range(-0.6, 0.6), 0.04, rng.randf_range(-0.1, 0.5))
		var d := Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)).normalized() * 0.17
		Flora.crooked(b, rng, c - d, c + d, 0.02, 0.018, 0.004, 5)
		b.ball(c + d, Vector3.ONE * 0.034, Color.WHITE, 4, 6)
		b.ball(c - d, Vector3.ONE * 0.034, Color.WHITE, 4, 6)
	_add(b, Flora.plain("bone", Color(0.72, 0.65, 0.50), 0.7), _ground(at), 0.4)

func _paint(kind: String, size: Vector2i, from: Vector3, dir: Vector3, width: float) -> void:
	dir = dir.normalized()
	var hit := from
	while gen.cave_clear(hit.x, hit.z, hit.y) > 0.0 and hit.distance_to(from) < 14.0:
		hit += dir * 0.1
	var vp := SubViewport.new()
	vp.size = size
	vp.transparent_bg = true
	vp.disable_3d = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	var art := Painting.new()
	art.kind = kind
	art.size = size
	vp.add_child(art)
	add_child(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_inside_tree():
		return
	var img := vp.get_texture().get_image()
	vp.queue_free()
	img.generate_mipmaps()
	var decal := Decal.new()
	decal.texture_albedo = ImageTexture.create_from_image(img)
	decal.size = Vector3(width, 3.4, width * size.y / size.x)
	decal.albedo_mix = 0.95
	decal.normal_fade = 0.1
	decal.upper_fade = 0.05
	decal.lower_fade = 0.05
	var right := Vector3.UP.cross(-dir).normalized()
	decal.basis = Basis(right, -dir, right.cross(-dir)).orthonormalized()
	decal.position = hit
	add_child(decal)
