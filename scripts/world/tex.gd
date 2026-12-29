extends RefCounted
## Procedural textures, generated once per run and cached.

static var cache := {}

static func noise(kind: String) -> Texture2D:
	return _pair(kind)[0]

static func normal(kind: String) -> Texture2D:
	return _pair(kind)[1]

static func _pair(kind: String) -> Array:
	if cache.has(kind):
		return cache[kind]
	var n := FastNoiseLite.new()
	n.seed = kind.hash() & 0xffff
	var bump := 6.0
	match kind:
		"fbm":
			n.frequency = 0.012
			n.fractal_octaves = 5
		"fine":
			n.frequency = 0.06
			n.fractal_octaves = 4
			bump = 5.0
		"rock":
			n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
			n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
			n.frequency = 0.011
			n.fractal_octaves = 6
			n.fractal_gain = 0.55
			n.domain_warp_enabled = true
			n.domain_warp_amplitude = 22.0
			n.domain_warp_frequency = 0.012
			bump = 9.0
	var img := n.get_seamless_image(512, 512, false, false, 0.15)
	var bumpy: Image = img.duplicate()
	bumpy.convert(Image.FORMAT_RGBA8)
	bumpy.bump_map_to_normal_map(bump)
	bumpy.generate_mipmaps()
	img.generate_mipmaps()
	cache[kind] = [ImageTexture.create_from_image(img), ImageTexture.create_from_image(bumpy)]
	return cache[kind]

static func card(kind: String) -> Texture2D:
	if cache.has("card_" + kind):
		return cache["card_" + kind]
	var c := Canvas.new(256, 256)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	match kind:
		"spruce": _spruce(c, rng)
		"needles": _needles(c, rng)
		"birch": _leaves(c, rng, 175, 7.6, 0.72)
		"bush": _leaves(c, rng, 95, 11.0, 0.55)
		"fern": _fern(c, rng)
	var img := c.image()
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	cache["card_" + kind] = t
	return t

static func _spruce(c: Canvas, rng: RandomNumberGenerator) -> void:
	c.fill(Color(0.5, 0.55, 0.45, 0.0))
	c.line(Vector2(128, 255), Vector2(128, 8), 4.0, 1.5, Color(0.6, 0.5, 0.4))
	for i in 14:
		var t := i / 14.0
		var y := lerpf(244.0, 14.0, t) + rng.randf_range(-6.0, 6.0)
		var reach := lerpf(112.0, 16.0, pow(t, 0.8)) * rng.randf_range(0.8, 1.05) * (0.55 + 0.45 * smoothstep(0.0, 0.18, t))
		for side: float in [-1.0, 1.0]:
			var from := Vector2(128, y)
			var to := from + Vector2(side * reach, -reach * rng.randf_range(0.45, 0.8))
			c.line(from, to, 2.0, 1.0, Color(0.6, 0.55, 0.42))
			var steps := int(reach / 3.0)
			for s in steps:
				var p := from.lerp(to, (s + 0.5) / steps)
				var dir := (to - from).normalized()
				var shade := rng.randf_range(0.62, 1.0)
				var col := Color(shade, shade, shade * 0.95)
				for q: float in [-1.0, 1.0]:
					var nd := dir.rotated(q * rng.randf_range(0.25, 1.15))
					c.line(p, p + nd * rng.randf_range(6.0, 12.0), 1.9, 1.0, col)

static func _needles(c: Canvas, rng: RandomNumberGenerator) -> void:
	c.fill(Color(0.6, 0.62, 0.5, 0.0))
	for k in 17:
		var center := Vector2(rng.randf_range(58, 198), rng.randf_range(58, 198))
		if center.distance_to(Vector2(128, 128)) > 84.0:
			center = Vector2(128, 128) + (center - Vector2(128, 128)).limit_length(80.0)
		for i in 34:
			var a := rng.randf() * TAU
			var shade := rng.randf_range(0.5, 1.0)
			c.line(center, center + Vector2.from_angle(a) * rng.randf_range(20.0, 36.0), 1.9, 1.0, Color(shade, shade, shade * 0.9))

static func _leaves(c: Canvas, rng: RandomNumberGenerator, count: int, size: float, aspect: float) -> void:
	c.fill(Color(0.72, 0.75, 0.6, 0.0))
	for i in count:
		var p := Vector2(128, 128) + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * 112.0
		var shade := rng.randf_range(0.58, 1.0)
		c.leaf(p, rng.randf() * TAU, size * rng.randf_range(0.8, 1.25), aspect, Color(shade, shade, shade * 0.88))

static func _fern(c: Canvas, rng: RandomNumberGenerator) -> void:
	c.fill(Color(0.6, 0.68, 0.45, 0.0))
	c.line(Vector2(128, 255), Vector2(128, 4), 4.0, 1.5, Color(0.6, 0.55, 0.35))
	for i in 30:
		var t := i / 30.0
		var reach := 104.0 * sin(PI * pow(t * 0.94 + 0.06, 0.65)) + 4.0
		var y := lerpf(246.0, 8.0, t)
		for side: float in [-1.0, 1.0]:
			var shade := rng.randf_range(0.68, 1.0)
			c.line(Vector2(128, y), Vector2(128 + side * reach, y - reach * 0.32), 7.5, 1.4, Color(shade, shade, shade * 0.8))

class Canvas:
	var w: int
	var h: int
	var data := PackedByteArray()

	func _init(width: int, height: int) -> void:
		w = width
		h = height
		data.resize(w * h * 4)

	func fill(c: Color) -> void:
		var row := PackedByteArray([c.r8, c.g8, c.b8, c.a8])
		var line_bytes := PackedByteArray()
		for i in w:
			line_bytes.append_array(row)
		data.clear()
		for j in h:
			data.append_array(line_bytes)

	func put(x: int, y: int, c: Color) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		var o := (y * w + x) * 4
		data[o] = c.r8
		data[o + 1] = c.g8
		data[o + 2] = c.b8
		data[o + 3] = 255

	func line(a: Vector2, b: Vector2, wa: float, wb: float, c: Color) -> void:
		var steps := int(a.distance_to(b)) + 1
		for s in steps + 1:
			var t := float(s) / steps
			var p := a.lerp(b, t)
			var r := lerpf(wa, wb, t) * 0.5
			for y in range(int(p.y - r), int(p.y + r) + 1):
				for x in range(int(p.x - r), int(p.x + r) + 1):
					put(x, y, c)

	func leaf(p: Vector2, angle: float, size: float, aspect: float, c: Color) -> void:
		var ca := cos(angle)
		var sa := sin(angle)
		for y in range(int(-size), int(size) + 1):
			for x in range(int(-size), int(size) + 1):
				var u := (x * ca + y * sa) / size
				var v := (-x * sa + y * ca) / size
				if absf(v) < aspect * (1.0 - u * u) * (0.85 - 0.25 * u):
					put(int(p.x) + x, int(p.y) + y, c.darkened(0.22) if absf(v) < 0.07 else c)

	func image() -> Image:
		return Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, data)
