extends RefCounted
## Body parts of Palaeolithic people for a 1.75 m tall adult. Vertex colours are shades around SHADE;
## the shader multiplies them by the person's skin, hair and fur tint, so meshes are shared by everybody.

const MB = preload("res://scripts/models/mesh_builder.gd")
const S := 0.667

const HIP := Vector3(0.09, 0.93, 0)
const THIGH := 0.435
const SHIN := 0.42
const ANKLE_H := 0.085
const SPINE_P := Vector3(0, 1.0, 0)
const SHOULDER := Vector3(0.185, 1.4, 0.005)
const UPPER_ARM := 0.285
const FOREARM := 0.25
const NECK_P := Vector3(0, 1.45, 0.005)
const HEAD_P := Vector3(0, 1.525, -0.005)

static var _cache := {}

static func get_parts(female: bool, beard: bool) -> Dictionary:
	var key := ("f" if female else "m") + ("b" if beard else "")
	if not _cache.has(key):
		var shared := get_shared()
		var d := shared.duplicate()
		d["torso"] = _torso(female)
		d["pelvis"] = _pelvis(female)
		d["head"] = _head(female, beard)
		_cache[key] = d
	return _cache[key]

static func get_shared() -> Dictionary:
	if not _cache.has("shared"):
		_cache["shared"] = {
			"upper": _upper_arm(), "fore": _forearm(), "hand_r": _hand(1.0), "hand_l": _hand(-1.0),
			"thigh": _thigh(), "shin": _shin(), "foot": _foot(), "flap": _flap(), "cloak": _cloak()}
	return _cache["shared"]

static func _g(v: float) -> Callable:
	return MB.flat(Color(v, v, v))

static func _mottle(b: MB, base: float) -> Callable:
	return func(p: Vector3, _n: Vector3) -> Color:
		var k := base * (1.0 + b.noise.get_noise_3dv(p * 7.0) * 0.45)
		return Color(k, k, k)

static func _torso(female: bool) -> ArrayMesh:
	var b := MB.new(5, SPINE_P)
	var skin := _g(S)
	b.tube([
		[Vector3(0, 0.92, 0), 0.145, 0.1, 0.115], [Vector3(0, 1.05, -0.005), 0.135, 0.1, 0.1], [Vector3(0, 1.2, 0), 0.16, 0.115, 0.115],
		[Vector3(0, 1.32, 0.005), 0.178, 0.115, 0.12], [Vector3(0, 1.4, 0.008), 0.165, 0.09, 0.105], [Vector3(0, 1.455, 0.008), 0.085, 0.06, 0.075]], 20, skin, MB.SKIN, 3, 0.3)
	b.tube([[Vector3(0, 1.41, 0.01), 0.07, 0.058, 0.066], [Vector3(0, 1.47, 0.005), 0.056, 0.052, 0.058], [Vector3(0, 1.55, -0.005), 0.054, 0.052, 0.058]], 14, skin, MB.SKIN, 3, 0.2)
	var fur := _mottle(b, S)
	var w := 0.94 if female else 1.0
	b.tube([
		[Vector3(0, 0.91, 0), 0.168, 0.128, 0.138], [Vector3(0, 1.04, -0.004), 0.155 * w, 0.12, 0.118], [Vector3(0, 1.18, 0), 0.176 * w, 0.138, 0.13],
		[Vector3(0, 1.3, 0.004), 0.192 * w, 0.14, 0.136], [Vector3(0, 1.385, 0.01), 0.178 * w, 0.11, 0.118], [Vector3(0, 1.43, 0.012), 0.125, 0.082, 0.095]], 24, fur, MB.FUR, 4, 0.0, 0.012, 9.0)
	if female:
		b.warp(func(p: Vector3, _n: Vector3) -> Vector3:
			var k := exp(-pow((absf(p.x) - 0.07) / 0.05, 2.0) - pow((p.y - 1.27) / 0.06, 2.0))
			return p + (Vector3(0, 0, -0.035) * k if p.z < 0.0 else Vector3.ZERO), fur)
	b.fur(900, 0.045, 0.0085, Vector3(0, -1, 0), 0.14, fur, MB.FUR)
	for k in 46:
		var a := TAU * k / 46.0
		var p := Vector3(cos(a) * 0.135, 1.42 - 0.012 * absf(sin(a)) + (0.0 if sin(a) > 0.0 else -0.025), 0.01 + sin(a) * 0.092)
		b.lock(p, Vector3(cos(a), 0.5, sin(a)), Vector3(cos(a), -1.2, sin(a)), 0.085, 0.013, Color(0.8, 0.77, 0.72), MB.FUR, 3)
	var belt := []
	for i in 21:
		var a := TAU * i / 20.0
		belt.append([Vector3(cos(a) * 0.163 * w, 1.015 + sin(a * 2.0) * 0.004, sin(a) * 0.128 - 0.003), 0.007, 0.018])
	b.tube(belt, 6, MB.flat(Color("5a3a22")), MB.RAW, 1, 0.0)
	b.tube([[Vector3(0.05, 1.01, -0.13), 0.009, 0.005], [Vector3(0.06, 0.93, -0.15), 0.007, 0.004], [Vector3(0.055, 0.86, -0.155), 0.003, 0.002]], 6, MB.flat(Color("6b4528")), MB.RAW, 2)
	b.ball(Vector3(-0.125, 0.965, -0.095), Vector3(0.045, 0.055, 0.03), MB.flat(Color("7a5030")), MB.RAW, 12, 8)
	for k in 9:
		var a := lerpf(-1.0, 1.0, k / 8.0)
		var p := Vector3(sin(a) * 0.11, 1.415 - cos(a) * 0.062, -0.055 - cos(a) * 0.082)
		b.tube([[p, 0.006, 0.006], [p + Vector3(0, -0.016, -0.005), 0.0055, 0.0055], [p + Vector3(0, -0.034, -0.002), 0.001, 0.001]], 6, MB.flat(Color("e6dbbd")), MB.SMOOTH, 1, 0.4)
	return b.build()

static func _pelvis(female: bool) -> ArrayMesh:
	var b := MB.new(6, HIP * Vector3(0, 1, 1))
	var fur := _mottle(b, S * 0.94)
	var w := 1.07 if female else 1.0
	b.tube([[Vector3(0, 1.0, 0), 0.15, 0.118, 0.12], [Vector3(0, 0.9, 0.004), 0.178 * w, 0.13, 0.145], [Vector3(0, 0.8, 0.004), 0.172 * w, 0.122, 0.138], [Vector3(0, 0.74, 0.0), 0.11, 0.09, 0.095]], 22, fur, MB.FUR, 4, 0.5, 0.01, 9.0)
	b.fur(420, 0.05, 0.009, Vector3(0, -1, 0), 0.14, fur, MB.FUR)
	return b.build()

static func _flap() -> ArrayMesh:
	var b := MB.new(7)
	var fur := _mottle(b, S * 0.88)
	b.tube([[Vector3(0, 0, 0), 0.115, 0.016, 0.016], [Vector3(0, -0.14, 0), 0.125, 0.015, 0.015], [Vector3(0, -0.27, 0), 0.11, 0.012, 0.012]], 14, fur, MB.FUR, 3, 0.3, 0.006, 12.0)
	b.fur(200, 0.05, 0.0085, Vector3(0, -1, 0), 0.1, fur, MB.FUR)
	for k in 16:
		b.lock(Vector3(lerpf(-0.105, 0.105, k / 15.0), -0.255, 0), Vector3(0, -1, 0) + b._jit(0.15), Vector3(0, -1, 0) + b._jit(0.15), 0.07, 0.012, Color(0.62, 0.6, 0.57), MB.FUR, 3)
	return b.build()

static func _limb_col(y0: float, y1: float) -> Callable:
	return func(p: Vector3, _n: Vector3) -> Color:
		var k := S * (0.96 + 0.04 * sin(PI * clampf((p.y - y0) / (y1 - y0), 0.0, 1.0)))
		return Color(k, k * 0.985, k * 0.97)

static func _upper_arm() -> ArrayMesh:
	var b := MB.new(8)
	var col := _limb_col(-0.28, 0.0)
	b.tube([[Vector3(0, 0.02, 0), 0.05, 0.052, 0.052], [Vector3(0, -0.05, 0), 0.054, 0.058, 0.056], [Vector3(0, -0.14, 0), 0.044, 0.052, 0.046], [Vector3(0, -0.24, 0), 0.036, 0.038, 0.038], [Vector3(0, -UPPER_ARM, 0), 0.036, 0.036, 0.038]], 14, col, MB.SKIN, 3)
	var fur := _mottle(b, S)
	b.tube([[Vector3(0, 0.035, 0), 0.05, 0.056, 0.056], [Vector3(0, -0.02, 0), 0.066, 0.07, 0.068], [Vector3(0, -0.085, 0), 0.066, 0.07, 0.068]], 14, fur, MB.FUR, 3, 0.4, 0.008, 12.0)
	b.fur(190, 0.05, 0.0085, Vector3(0, -1, 0), 0.16, fur, MB.FUR)
	return b.build()

static func _forearm() -> ArrayMesh:
	var b := MB.new(9)
	b.tube([[Vector3(0, 0, 0), 0.036, 0.036, 0.037], [Vector3(0, -0.07, 0), 0.041, 0.04, 0.042], [Vector3(0, -0.17, 0), 0.03, 0.03, 0.031], [Vector3(0, -FOREARM, 0), 0.0235, 0.026, 0.026]], 12, _limb_col(-0.25, 0.0), MB.SKIN, 3)
	b.tube([[Vector3(0, -0.12, 0), 0.0385, 0.0395], [Vector3(0, -0.17, 0), 0.0345, 0.035], [Vector3(0, -0.225, 0), 0.03, 0.031]], 12, MB.flat(Color("6e4a2c")), MB.RAW, 2, 0.1, 0.004, 25.0)
	for k in 5:
		var rings := []
		for i in 11:
			var a := TAU * i / 10.0
			rings.append([Vector3(cos(a) * (0.0405 - k * 0.0018), -0.125 - k * 0.022 + sin(a) * 0.011, sin(a) * (0.0415 - k * 0.0018)), 0.0032, 0.0032])
		b.tube(rings, 5, MB.flat(Color("a08650")), MB.RAW, 1, 0.0)
	return b.build()

## Fist half closed around a shaft that lies along the hand's -Z axis, 0.075 below the wrist.
static func _hand(side: float) -> ArrayMesh:
	var b := MB.new(10)
	var col := _g(S * 0.97)
	b.tube([[Vector3(0, 0.012, 0), 0.0225, 0.026, 0.026], [Vector3(side * 0.008, -0.035, 0), 0.02, 0.038, 0.036], [Vector3(side * 0.014, -0.078, 0.002), 0.017, 0.043, 0.041]], 12, col, MB.SKIN, 3, 0.7)
	for k in 4:
		var z := -0.031 + k * 0.021
		var l: float = [0.92, 1.0, 0.96, 0.8][k]
		b.tube([
			[Vector3(side * 0.016, -0.078, z), 0.0105, 0.0105], [Vector3(side * 0.013, -0.106 * l, z), 0.01, 0.01],
			[Vector3(-side * 0.014, -0.115 * l, z), 0.0095, 0.0095], [Vector3(-side * 0.029, -0.095 * l, z), 0.008, 0.008]], 7, col, MB.SKIN, 2)
	b.tube([[Vector3(0, -0.025, -0.032), 0.013, 0.013], [Vector3(-side * 0.018, -0.052, -0.05), 0.0115, 0.0115], [Vector3(-side * 0.031, -0.078, -0.042), 0.0085, 0.0085]], 8, col, MB.SKIN, 2)
	return b.build()

static func _thigh() -> ArrayMesh:
	var b := MB.new(11)
	b.tube([[Vector3(0, 0, 0), 0.085, 0.085, 0.09], [Vector3(0, -0.15, 0), 0.076, 0.082, 0.078], [Vector3(0, -0.32, 0), 0.055, 0.06, 0.056], [Vector3(0, -THIGH, 0), 0.05, 0.055, 0.05]], 14, _limb_col(-0.4, 0.0), MB.SKIN, 3)
	var fur := _mottle(b, S * 0.92)
	b.tube([[Vector3(0, 0.02, 0), 0.093, 0.1, 0.108], [Vector3(0.002, -0.11, 0), 0.098, 0.104, 0.104], [Vector3(0.004, -0.23, 0), 0.093, 0.1, 0.098]], 16, fur, MB.FUR, 3, 0.25, 0.01, 10.0)
	b.fur(330, 0.055, 0.009, Vector3(0, -1, 0), 0.13, fur, MB.FUR)
	for k in 20:
		var a := TAU * k / 20.0
		b.lock(Vector3(cos(a) * 0.09, -0.225, sin(a) * 0.095), Vector3(cos(a) * 0.3, -1, sin(a) * 0.3), Vector3(cos(a) * 0.1, -1, sin(a) * 0.1) + b._jit(0.15), 0.07, 0.013, Color(0.6, 0.58, 0.55), MB.FUR, 3)
	return b.build()

static func _shin() -> ArrayMesh:
	var b := MB.new(12)
	b.tube([[Vector3(0, 0, 0), 0.05, 0.055, 0.05], [Vector3(0, -0.1, 0.004), 0.051, 0.046, 0.062], [Vector3(0, -0.25, 0), 0.037, 0.037, 0.042], [Vector3(0, -SHIN, 0), 0.032, 0.034, 0.036]], 14, _limb_col(-0.4, 0.0), MB.SKIN, 3)
	var fur := _mottle(b, S * 0.8)
	b.tube([[Vector3(0, -0.13, 0.004), 0.06, 0.057, 0.066], [Vector3(0, -0.25, 0.002), 0.052, 0.052, 0.056], [Vector3(0, -SHIN - 0.01, 0), 0.047, 0.05, 0.05]], 14, fur, MB.FUR, 3, 0.15, 0.006, 14.0)
	b.fur(200, 0.045, 0.0085, Vector3(0, -1, 0), 0.14, fur, MB.FUR)
	for k in 7:
		var rings := []
		var y := -0.155 - k * 0.037
		for i in 13:
			var a := TAU * i / 12.0
			rings.append([Vector3(cos(a) * (0.0635 - k * 0.0016), y + sin(a * 1.0 + k * PI) * 0.016, sin(a) * (0.066 - k * 0.0016)), 0.0045, 0.0045])
		b.tube(rings, 5, MB.flat(Color("a08650")), MB.RAW, 1, 0.0)
	return b.build()

static func _foot() -> ArrayMesh:
	var b := MB.new(13)
	var fur := _mottle(b, S * 0.72)
	b.tube([[Vector3(0, -0.035, 0.058), 0.034, 0.042, 0.044], [Vector3(0, -0.032, 0.0), 0.043, 0.055, 0.05], [Vector3(0, -0.045, -0.075), 0.048, 0.04, 0.038], [Vector3(0, -0.056, -0.145), 0.043, 0.028, 0.028]], 14, fur, MB.FUR, 4, 0.8)
	b.warp(func(p: Vector3, _n: Vector3) -> Vector3: return Vector3(p.x, maxf(p.y, -ANKLE_H), p.z), fur)
	b.fur(120, 0.03, 0.007, Vector3(0, -0.4, 1), 0.12, fur, MB.FUR, func(p: Vector3, _n: Vector3) -> bool: return p.y > -0.06)
	return b.build()

static func _head_shape(female: bool) -> Callable:
	return func(p: Vector3, _n: Vector3) -> Vector3:
		var q := p - Vector3(0, 1.625, -0.012)
		var ax := absf(q.x)
		if q.z < 0.0:
			var front := smoothstep(0.0, -0.06, q.z)
			var g := func(cx: float, cy: float, sx: float, sy: float) -> float:
				return exp(-pow((ax - cx) / sx, 2.0) - pow((q.y - cy) / sy, 2.0)) * front
			var dz := 0.0
			dz += 0.015 * float(g.call(0.034, -0.004, 0.015, 0.0125))
			dz -= (0.006 if female else 0.0125) * float(g.call(0.024, 0.02, 0.032, 0.0095))
			dz -= 0.026 * exp(-pow(ax / 0.0125, 2.0)) * smoothstep(0.02, -0.03, q.y) * smoothstep(-0.05, -0.036, q.y) * front
			dz -= 0.011 * float(g.call(0.013, -0.038, 0.0095, 0.009))
			dz -= 0.0075 * float(g.call(0.0, -0.064, 0.024, 0.0065))
			dz -= 0.0085 * float(g.call(0.0, -0.077, 0.02, 0.006))
			dz += 0.0045 * float(g.call(0.0, -0.0705, 0.024, 0.0028))
			dz += 0.004 * float(g.call(0.0, -0.088, 0.024, 0.006))
			dz -= (0.008 if female else 0.012) * float(g.call(0.0, -0.107, 0.023, 0.014))
			dz -= 0.006 * float(g.call(0.045, -0.03, 0.016, 0.014))
			p.z += dz
			p.x += signf(q.x) * 0.004 * float(g.call(0.055, -0.03, 0.02, 0.02))
		return p

static func _head(female: bool, beard: bool) -> ArrayMesh:
	var b := MB.new(14, HEAD_P)
	var jaw := 0.9 if female else 1.0
	var col := func(p: Vector3, _n: Vector3) -> Color:
		var q := p - Vector3(0, 1.625, -0.012)
		var ax := absf(q.x)
		var c := Color(S, S, S)
		if q.z < -0.03:
			var lip := exp(-pow(ax / 0.022, 4.0) - pow((q.y + 0.0705) / 0.0105, 2.0))
			c = c.lerp(Color(0.62, 0.42, 0.4), lip * 0.75)
			c = c.lerp(Color(0.2, 0.12, 0.11), exp(-pow(ax / 0.023, 4.0) - pow((q.y + 0.0705) / 0.0018, 2.0)) * 0.9)
			c = c.lerp(Color(0.46, 0.4, 0.4), exp(-pow((ax - 0.034) / 0.02, 2.0) - pow((q.y + 0.003) / 0.013, 2.0)) * 0.7)
			c = c.lerp(Color(0.72, 0.52, 0.48), exp(-pow((ax - 0.045) / 0.02, 2.0) - pow((q.y + 0.032) / 0.018, 2.0)) * 0.4)
			c = c.lerp(Color(0.7, 0.52, 0.48), exp(-pow(ax / 0.012, 2.0) - pow((q.y + 0.037) / 0.012, 2.0)) * 0.4)
			c = c.lerp(Color(0.25, 0.15, 0.13), exp(-pow((ax - 0.0085) / 0.0038, 2.0) - pow((q.y + 0.0475) / 0.0035, 2.0)) * 0.9)
		return c
	b.tube([
		[Vector3(0, 1.502, -0.052), 0.034 * jaw, 0.034, 0.05], [Vector3(0, 1.522, -0.036), 0.052 * jaw, 0.064, 0.056], [Vector3(0, 1.553, -0.022), 0.063 * jaw, 0.079, 0.072],
		[Vector3(0, 1.59, -0.014), 0.07, 0.085, 0.087], [Vector3(0, 1.63, -0.01), 0.0745, 0.088, 0.098], [Vector3(0, 1.67, -0.006), 0.075, 0.086, 0.1],
		[Vector3(0, 1.71, 0.0), 0.066, 0.073, 0.087], [Vector3(0, 1.738, 0.004), 0.042, 0.047, 0.055]], 56, col, MB.SKIN, 8, 0.45)
	b.warp(_head_shape(female), col)
	for sx: float in [-1.0, 1.0]:
		var e := Vector3(sx * 0.0335, 1.6215, -0.0755)
		b.ball(e, Vector3.ONE * 0.0135, MB.flat(Color("c4b9a6")), MB.EYE, 14, 10)
		b.ball(e + Vector3(0, -0.0008, -0.0086), Vector3(0.0074, 0.0074, 0.0063), MB.flat(Color("51361d")), MB.EYE, 12, 8)
		b.ball(e + Vector3(0, -0.0008, -0.0127), Vector3(0.0037, 0.0037, 0.003), MB.flat(Color("080606")), MB.EYE, 8, 6)
		b.ball(e + Vector3(0, 0.0078, 0.0004), Vector3(0.0158, 0.0112, 0.0146), _g(S * 0.86), MB.SKIN, 14, 10, Basis(Vector3.BACK, -sx * 0.08))
		b.ball(e + Vector3(0, -0.0105, 0.0012), Vector3(0.0155, 0.0072, 0.0138), _g(S * 0.84), MB.SKIN, 14, 8)
		var brow_w := 0.0042 if female else 0.0062
		b.tube([[Vector3(sx * 0.012, 1.639, -0.1035), 0.003, brow_w * 0.8], [Vector3(sx * 0.032, 1.6455, -0.0985), 0.004, brow_w], [Vector3(sx * 0.054, 1.641, -0.081), 0.002, brow_w * 0.5]], 7, _g(S * 0.8), MB.HAIR, 3)
		b.fur(26, 0.012, 0.002, Vector3(sx, 0.35, 0), 0.25, _g(S * 0.8), MB.HAIR)
		b.ball(Vector3(sx * 0.0755, 1.612, 0.008), Vector3(0.0085, 0.028, 0.017), _g(S * 0.95), MB.SKIN, 10, 8, Basis(Vector3.UP, sx * 0.35))
	_hair(b, female)
	if beard:
		_beard(b)
	return b.build()

static func _hair(b: MB, female: bool) -> void:
	var c := Vector3(0, 1.648, 0.004)
	var hcol := _g(S * 0.72)
	b.ball(c, Vector3(0.0845, 0.119, 0.107), hcol, MB.HAIR, 26, 18)
	b.warp(func(p: Vector3, _n: Vector3) -> Vector3:
		var q := p - c
		var line := 0.058 - absf(q.x) * 0.3
		var into := smoothstep(line + 0.012, line - 0.018, q.y) * smoothstep(0.02, -0.02, q.z)
		into = maxf(into, smoothstep(-0.055, -0.09, q.y))
		return c + q * (1.0 - 0.3 * into), hcol)
	var count := 460 if female else 380
	for k in count:
		var t := (k + 0.5) / count
		var th := acos(1.0 - t * 1.15)
		var ph := k * 2.39996
		var d := Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph))
		if d.z < -0.25 and d.y < 0.52:
			continue
		var p := c + d * Vector3(0.081, 0.114, 0.103)
		var out := Vector3(d.x, 0.15, d.z)
		var back := maxf(0.0, d.z + 0.3)
		var length: float
		if female:
			length = 0.15 + 0.13 * back + b.rng.randf() * 0.06
		else:
			length = 0.075 + 0.085 * back + b.rng.randf() * 0.045
		if d.z < -0.25:
			length = 0.055
		var start := (Vector3(d.x * 0.75, 0.05 - 0.35 * (1.0 - d.y), d.z * 0.6 + 0.22) + b._jit(0.25)).normalized()
		var fall := (Vector3(d.x * -0.16, -1.0, d.z * -0.22) + b._jit(0.17)).normalized()
		if d.y > 0.8:
			start = (Vector3(d.x, 0.02, d.z + 0.5) + b._jit(0.15)).normalized()
			fall = (Vector3(d.x * 0.6, -0.75, d.z * 0.4 + 0.5) + b._jit(0.15)).normalized()
		if d.z < -0.25:
			start = (d + Vector3(signf(d.x) * 0.6, 0.3, 0.3)).normalized()
			fall = Vector3(signf(d.x) * 1.0, -0.1, 0.6)
		b.lock(p - out * 0.004, start, fall, length, 0.0105, Color(S, S * 0.98, S * 0.95), MB.HAIR, 4)
	if female:
		b.tube([[Vector3(0.095, 1.68, 0.02), 0.004, 0.004], [Vector3(0.11, 1.72, 0.045), 0.0035, 0.0035], [Vector3(0.12, 1.77, 0.08), 0.001, 0.001]], 6, MB.flat(Color("e6dbbd")), MB.SMOOTH, 2)

static func _beard(b: MB) -> void:
	for k in 230:
		var a := b.rng.randf_range(-1.0, 1.0)
		var row := b.rng.randf()
		var ang := a * 1.62
		var y := lerpf(1.572, 1.508, row) + 0.052 * pow(absf(a), 1.7)
		var r := 0.066 + 0.006 * (1.0 - row)
		var p := Vector3(sin(ang) * r, y, -0.026 - cos(ang) * (0.079 - 0.016 * row))
		if absf(p.x) < 0.026 and y > 1.5385:
			continue
		var length := lerpf(0.035, 0.095, (1.0 - absf(a)) * row + 0.1) * b.rng.randf_range(0.8, 1.25)
		b.lock(p, Vector3(sin(ang) * 0.8, -0.6, -cos(ang) * 0.8) + b._jit(0.2), Vector3(sin(ang) * 0.15, -1, -0.25 * cos(ang)) + b._jit(0.15), length, 0.0085, Color(S * 0.97, S * 0.94, S * 0.9), MB.HAIR, 4)
	for sx: float in [-1.0, 1.0]:
		for k in 13:
			var t := k / 12.0
			b.lock(Vector3(sx * (0.004 + 0.024 * t), 1.5665 - 0.004 * t, -0.112 + 0.012 * t), Vector3(sx * 0.8, -0.5, -0.4) + b._jit(0.15), Vector3(sx * 0.4, -1, 0.1), 0.024 + 0.014 * t, 0.0048, Color(S, S * 0.96, S * 0.92), MB.HAIR, 3)

## Hangs from the shoulders; origin at the nape.
static func _cloak() -> ArrayMesh:
	var b := MB.new(15, Vector3(0, 1.42, 0.05))
	var outer := _mottle(b, S * 0.84)
	var seg_a := 26
	var seg_y := 14
	for layer in 2:
		b._v0 = b.v.size()
		b._i0 = b.idx.size()
		var inset := 0.012 * layer
		for i in seg_y + 1:
			var t := float(i) / seg_y
			var open := lerpf(0.35, 0.95, smoothstep(0.0, 0.55, t))
			for j in seg_a + 1:
				var a := lerpf(-PI * 0.5 + open, PI * 1.5 - open, float(j) / seg_a)
				var shoulder := sin(minf(t * 4.5, 1.0) * PI * 0.5)
				var fold := sin(a * 9.0) * 0.012 * smoothstep(0.15, 0.8, t)
				var rx := 0.105 + 0.172 * shoulder + 0.045 * t + fold - inset
				var rz := 0.09 + 0.065 * shoulder + 0.085 * t + fold - inset
				var y := 1.475 - 0.075 * pow(shoulder, 2.0) * smoothstep(0.0, 1.0, absf(cos(a))) - t * 0.86 + 0.02 * sin(a * 5.0) * t
				b._vert(Vector3(cos(a) * rx, y, 0.012 + sin(a) * rz), MB.FUR if layer == 0 else MB.RAW)
		for i in seg_y:
			for j in seg_a:
				var q := b._v0 + i * (seg_a + 1) + j
				b._quad(q, q + 1, q + seg_a + 1, q + seg_a + 2, layer == 0)
		if layer == 0:
			b._finish(outer)
			b.fur(1700, 0.075, 0.0115, Vector3(0, -1, 0), 0.16, outer, MB.FUR)
		else:
			b._finish(MB.flat(Color("8a6240")))
	for k in 60:
		var a := lerpf(-PI * 0.5 + 0.35, PI * 1.5 - 0.35, k / 59.0)
		b.lock(Vector3(cos(a) * 0.11, 1.47, 0.012 + sin(a) * 0.095), Vector3(cos(a), 0.6, sin(a)) + b._jit(0.2), Vector3(cos(a) * 0.8, -1, sin(a) * 0.8), 0.12, 0.018, Color(0.86, 0.82, 0.76), MB.FUR, 4)
	for k in 52:
		var a := lerpf(-PI * 0.5 + 0.95, PI * 1.5 - 0.95, k / 51.0)
		b.lock(Vector3(cos(a) * 0.312, 0.63, 0.012 + sin(a) * 0.234), Vector3(cos(a) * 0.1, -1, sin(a) * 0.1) + b._jit(0.15), Vector3(0, -1, 0) + b._jit(0.15), 0.11, 0.018, Color(0.58, 0.56, 0.52), MB.FUR, 3)
	return b.build()
