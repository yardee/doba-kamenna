extends RefCounted
## Rest pose geometry, joint layout and gait numbers for every species. Built once per species and shared.
## All coordinates are model space: feet on y = 0, facing -Z. Leg meshes hang along -Y from their joint.

const MB = preload("res://scripts/models/mesh_builder.gd")

static var _cache := {}

static func get_spec(species: String) -> Dictionary:
	if not _cache.has(species):
		var spec: Dictionary
		match species:
			"zajic": spec = _hare()
			"jelen": spec = _deer()
			"divocak": spec = _boar()
			"medved": spec = _bear()
			"lev": spec = _lion()
			"mamut": spec = _mammoth()
			_: spec = _wolf()
		_cache[species] = spec
	return _cache[species]

static func _shade(back: Color, flank: Color, belly: Color) -> Callable:
	return func(_p: Vector3, nn: Vector3) -> Color:
		return flank.lerp(back, smoothstep(0.1, 0.75, nn.y)).lerp(belly, smoothstep(0.35, 0.85, -nn.y))

static func _v(x: float, y: float, z: float) -> Vector3:
	return Vector3(x, y, z)

## z, y, side, top, bottom
static func _spine(rows: Array) -> Array:
	var out := []
	for r: Array in rows:
		out.append([Vector3(0, r[1], r[0]), r[2], r[3], r[4]])
	return out

## r: [hip, thigh, knee, shank, ankle, cannon, foot]; cols: [hip, knee, ankle, toe]
static func _leg(seed_value: int, lens: Array, r: Array, deep: float, cols: Array, foot: String, size: float, fur_len: float, fur_n: int, back_bias := 1.0) -> Array:
	var l1: float = lens[0]
	var l2: float = lens[1]
	var l3: float = lens[2]
	var grad := func(a: Color, b: Color, length: float) -> Callable:
		return func(p: Vector3, _n: Vector3) -> Color: return a.lerp(b, clampf(-p.y / length, 0.0, 1.0))
	var out := []
	var u := MB.new(seed_value)
	var cu: Callable = grad.call(cols[0], cols[1], l1)
	u.tube([
		[_v(0, r[0] * 0.75, 0), r[0] * 0.5, r[0] * deep * 0.7, r[0] * deep * 0.7],
		[_v(0, 0, 0), r[0], r[0] * deep, r[0] * deep * back_bias],
		[_v(0, -l1 * 0.5, 0), r[1], r[1] * deep, r[1] * deep * back_bias],
		[_v(0, -l1, 0), r[2], r[2] * 1.15, r[2] * 1.15]], 14, cu, MB.RAW, 4)
	if fur_n > 0:
		u.fur(fur_n, fur_len, fur_len * 0.16, Vector3(0, -1, 0.35), 0.1, cu)
	out.append(u.build())
	var l := MB.new(seed_value + 1)
	var cl: Callable = grad.call(cols[1], cols[2], l2)
	l.tube([
		[_v(0, 0, 0), r[2] * 0.98, r[2] * 1.12, r[2] * 1.12],
		[_v(0, -l2 * 0.35, 0), r[3], r[3] * 1.05, r[3] * 1.35],
		[_v(0, -l2, 0), r[4], r[4] * 1.1, r[4] * 1.2]], 12, cl, MB.RAW, 4)
	if fur_n > 0:
		l.fur(int(fur_n * 0.5), fur_len * 0.7, fur_len * 0.12, Vector3(0, -1, 0.3), 0.08, cl, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.y > -l2 + fur_len * 0.75)
	out.append(l.build())
	var m := MB.new(seed_value + 2)
	var cm: Callable = grad.call(cols[2], cols[3], l3)
	m.tube([
		[_v(0, 0, 0), r[4], r[4] * 1.05, r[4] * 1.2],
		[_v(0, -l3 * 0.5, 0), r[5], r[5] * 1.1, r[5] * 1.1],
		[_v(0, -l3, 0), r[6], r[6] * 1.1, r[6] * 1.1]], 12, cm, MB.RAW, 3, 0.25)
	out.append(m.build())
	var t := MB.new(seed_value + 3)
	var toe_h: float = lens[3]
	var tc: Color = cols[3]
	if foot == "hoof":
		for sx: float in [-1.0, 1.0]:
			t.tube([
				[_v(sx * size * 0.32, toe_h * 0.3, 0), size * 0.42, size * 0.5, size * 0.5],
				[_v(sx * size * 0.4, -toe_h * 0.45, -size * 0.2), size * 0.44, size * 0.75, size * 0.55],
				[_v(sx * size * 0.42, -toe_h * 0.96, -size * 0.3), size * 0.46, size * 0.95, size * 0.6]],
				10, MB.flat(Color("1f1a17")), MB.SMOOTH, 2, 0.05)
			t.ball(_v(sx * size * 0.35, toe_h * 0.4, size * 0.75), Vector3.ONE * size * 0.22, MB.flat(Color("1f1a17")), MB.SMOOTH, 6, 4)
	elif foot == "pad":
		t.tube([
			[_v(0, toe_h * 0.8, 0), size * 0.9, size * 0.9, size * 0.9],
			[_v(0, -toe_h * 0.5, -size * 0.06), size * 1.02, size * 1.08, size],
			[_v(0, -toe_h * 0.97, -size * 0.08), size * 1.08, size * 1.16, size * 1.02]], 16, MB.flat(tc), MB.RAW, 3, 0.03)
		for k in 4:
			var a := (k - 1.5) * 0.55
			t.ball(_v(sin(a) * size * 1.05, -toe_h * 0.6, -cos(a) * size * 1.12 - size * 0.06), Vector3(0.21, 0.2, 0.05) * size, MB.flat(Color("6f6250")), MB.SMOOTH, 8, 6, Basis(Vector3.UP, -a))
	else:
		var long := 1.5 if foot == "bear" else 1.0
		t.ball(_v(0, -toe_h * 0.25, -size * 0.25 * long), Vector3(size * 0.95, toe_h * 0.75, size * 1.15 * long), MB.flat(tc), MB.RAW, 12, 8)
		for k in 4:
			var x := (k - 1.5) * size * 0.46
			var z := -size * (1.05 * long + 0.22 - 0.16 * absf(k - 1.5))
			t.ball(_v(x, -toe_h * 0.52, z), Vector3(size * 0.27, toe_h * 0.47, size * 0.42), MB.flat(tc.lightened(0.05)), MB.RAW, 8, 6)
			var claw := size * (0.55 if foot == "bear" else 0.26)
			t.tube([[_v(x, -toe_h * 0.5, z - size * 0.3), size * 0.09, size * 0.09], [_v(x, -toe_h * 0.62, z - size * 0.32 - claw * 0.6), size * 0.07, size * 0.07], [_v(x, -toe_h * 0.92, z - size * 0.3 - claw), size * 0.015, size * 0.015]], 5, MB.flat(Color("2c2620")), MB.SMOOTH, 2, 0.3)
	out.append(t.build())
	return out

static func _ear(b: MB, base: Vector3, tip: Vector3, width: float, outer: Color, inner: Color, thick := 0.3, round_tip := 0.12) -> void:
	var col := func(_p: Vector3, nn: Vector3) -> Color: return inner if nn.z < -0.55 else outer
	b.tube([
		[base, width * 0.75, width * thick, width * thick],
		[base.lerp(tip, 0.35), width, width * thick * 0.4, width * thick],
		[base.lerp(tip, 0.75), width * lerpf(0.55, 0.9, round_tip), width * thick * 0.3, width * thick * 0.6],
		[tip, width * round_tip, width * 0.06, width * 0.06]], 10, col, MB.RAW, 3, 0.4)

static func _eyes(b: MB, p: Vector3, r: float, iris: Color, rim: Color) -> void:
	for sx: float in [-1.0, 1.0]:
		var e := Vector3(p.x * sx, p.y, p.z)
		var out := Vector3(sx * 0.75, 0.12, -0.65).normalized()
		b.ball(e - out * r * 0.62, Vector3.ONE * r * 1.34, MB.flat(rim), MB.RAW, 10, 6)
		b.ball(e, Vector3.ONE * r, MB.flat(iris), MB.EYE, 10, 8)
		b.ball(e + out * r * 0.66, Vector3.ONE * r * 0.42, MB.flat(Color("0a0807")), MB.EYE, 8, 6)

static func _teeth(b: MB, z0: float, z1: float, half0: float, half1: float, y: float, dir: float, size: float, fang: float) -> void:
	var ivory := MB.flat(Color("e4d9bb"))
	for sx: float in [-1.0, 1.0]:
		for k in 5:
			var t := k / 4.0
			var long := fang if k == 4 else size
			var p := Vector3(sx * lerpf(half0, half1, t), y, lerpf(z0, z1, t))
			b.tube([[p, long * 0.24, long * 0.24], [p + Vector3(0, dir * long, 0), long * 0.03, long * 0.03]], 5, ivory, MB.SMOOTH, 1, 0.2)

static func _tail(b: MB, pts: Array, radii: Array, col: Callable, tufts: int, length: float) -> void:
	var rings := []
	for i in pts.size():
		rings.append([pts[i], radii[i], radii[i]])
	b.tube(rings, 9, col, MB.RAW, 3)
	if tufts > 0:
		b.fur(tufts, length, length * 0.14, Vector3(0, -0.75, 0.65), 0.12, col)

static func _wolf() -> Dictionary:
	var back := Color("3f3b38")
	var flank := Color("857a6c")
	var belly := Color("cdc0a8")
	var leg := Color("a8977d")
	var body := _shade(back, flank, belly)
	var pv := _v(0, 0.64, 0)
	var t := MB.new(11, pv)
	t.tube(_spine([
		[-0.44, 0.665, 0.07, 0.09, 0.1], [-0.35, 0.65, 0.135, 0.145, 0.18], [-0.18, 0.64, 0.155, 0.155, 0.21],
		[0.02, 0.65, 0.145, 0.14, 0.175], [0.22, 0.665, 0.12, 0.125, 0.125], [0.37, 0.665, 0.115, 0.125, 0.115], [0.48, 0.65, 0.075, 0.09, 0.09]]),
		20, body, MB.RAW, 4, 0.8, 0.012, 7.0)
	t.fur(1500, 0.075, 0.011, Vector3(0, -0.35, 1), 0.14, body)
	t.fur(260, 0.11, 0.014, Vector3(0, 0.1, 1), 0.34, MB.flat(back), MB.RAW, func(_p: Vector3, nn: Vector3) -> bool: return nn.y > 0.75)
	var np := _v(0, 0.71, -0.36)
	var hp := _v(0, 0.895, -0.6)
	var nk := MB.new(12, np)
	nk.tube([[_v(0, 0.69, -0.33), 0.12, 0.12, 0.14], [_v(0, 0.76, -0.42), 0.105, 0.11, 0.13], [_v(0, 0.85, -0.54), 0.085, 0.085, 0.1], [_v(0, 0.9, -0.61), 0.07, 0.07, 0.07]], 16, body)
	nk.fur(900, 0.1, 0.013, Vector3(0, -0.6, 0.8), 0.24, body)
	var h := MB.new(13, hp)
	var face := func(p: Vector3, nn: Vector3) -> Color:
		var m := back.lerp(flank, 0.35).lerp(Color("d6cab4"), smoothstep(0.0, 0.5, -nn.y + absf(p.x) * 5.0 - 0.12))
		return m.lerp(Color("4a423b"), smoothstep(-0.8, -0.9, p.z) * smoothstep(0.2, 0.8, nn.y))
	h.tube([[_v(0, 0.9, -0.55), 0.065, 0.06, 0.06], [_v(0, 0.92, -0.63), 0.088, 0.072, 0.075], [_v(0, 0.918, -0.7), 0.08, 0.066, 0.06], [_v(0, 0.9, -0.76), 0.05, 0.046, 0.036], [_v(0, 0.888, -0.84), 0.036, 0.034, 0.018], [_v(0, 0.884, -0.915), 0.027, 0.028, 0.014]], 18, face)
	h.fur(500, 0.05, 0.009, Vector3(0, -0.3, 1), 0.18, face, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.z > -0.74)
	h.ball(_v(0, 0.9, -0.937), _v(0.02, 0.016, 0.015), MB.flat(Color("14110f")), MB.SMOOTH)
	_teeth(h, -0.79, -0.9, 0.034, 0.019, 0.877, -1.0, 0.01, 0.026)
	_eyes(h, _v(0.05, 0.93, -0.745), 0.0125, Color("d99a2b"), Color("1b1613"))
	for sx: float in [-1.0, 1.0]:
		_ear(h, _v(sx * 0.052, 0.965, -0.64), _v(sx * 0.07, 1.068, -0.63), 0.036, back, Color("b59d86"))
		for k in 16:
			h.lock(_v(sx * 0.075, 0.93 - k * 0.006, -0.655 + 0.004 * (k % 4)), _v(sx * 0.8, -0.3, 0.5), _v(sx * 0.3, -0.7, 0.7), 0.075, 0.012, Color("b8aa92"))
	var j := MB.new(14, _v(0, 0.872, -0.7))
	j.tube([[_v(0, 0.868, -0.68), 0.05, 0.02, 0.026], [_v(0, 0.868, -0.77), 0.036, 0.012, 0.02], [_v(0, 0.866, -0.89), 0.02, 0.01, 0.014]], 12, MB.flat(Color("cfc3ad")))
	j.ball(_v(0, 0.876, -0.8), _v(0.02, 0.006, 0.07), MB.flat(Color("a5494a")), MB.SKIN)
	_teeth(j, -0.78, -0.885, 0.027, 0.016, 0.876, 1.0, 0.009, 0.021)
	var tl := MB.new(15, _v(0, 0.7, 0.5))
	var tail_col := func(p: Vector3, nn: Vector3) -> Color: return Color(body.call(p, nn)).lerp(Color("231f1d"), smoothstep(0.42, 0.32, p.y))
	_tail(tl, [_v(0, 0.7, 0.48), _v(0, 0.64, 0.6), _v(0, 0.5, 0.68), _v(0, 0.36, 0.71)], [0.035, 0.055, 0.06, 0.02], tail_col, 380, 0.09)
	var hl := [0.227, 0.227, 0.21, 0.035]
	var fl := [0.211, 0.229, 0.12, 0.035]
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": _v(0, 0.872, -0.7), "tail_p": _v(0, 0.7, 0.5),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.075, 0.64, 0.36), "sho": _v(0.085, 0.58, -0.27), "hl": hl, "fl": fl, "ha": 0.42, "fa": 0.2, "hz": 0.36, "fz": -0.3,
		"hind": _leg(21, hl, [0.085, 0.07, 0.042, 0.03, 0.022, 0.021, 0.025], 1.45, [flank, leg, leg, belly], "paw", 0.036, 0.055, 160),
		"fore": _leg(31, fl, [0.07, 0.056, 0.036, 0.03, 0.024, 0.023, 0.026], 1.35, [flank, leg, leg, belly], "paw", 0.038, 0.05, 130),
		"walk": 1.5, "trot": 3.2, "run": 8.0, "sweep": 0.36, "sweep_run": 0.75, "lift": 0.09, "graze": -1.3, "lie": 0.13, "attack": "bite", "attack_time": 0.6, "hit": 0.45, "eyes": true, "size": 0.8}

static func _lion() -> Dictionary:
	var back := Color("96703f")
	var flank := Color("b98d54")
	var belly := Color("e0cba0")
	var body := _shade(back, flank, belly)
	var pv := _v(0, 0.88, 0)
	var t := MB.new(41, pv)
	t.tube(_spine([
		[-0.62, 0.93, 0.1, 0.12, 0.15], [-0.5, 0.92, 0.19, 0.2, 0.24], [-0.28, 0.9, 0.215, 0.235, 0.27], [0.02, 0.9, 0.2, 0.185, 0.225],
		[0.32, 0.92, 0.175, 0.17, 0.17], [0.56, 0.92, 0.18, 0.175, 0.17], [0.74, 0.9, 0.115, 0.13, 0.13]]), 24, body, MB.RAW, 4, 0.8, 0.012, 5.0)
	t.fur(1700, 0.05, 0.012, Vector3(0, -0.3, 1), 0.06, body)
	var np := _v(0, 0.98, -0.5)
	var hp := _v(0, 1.13, -0.82)
	var nk := MB.new(42, np)
	nk.tube([[_v(0, 0.95, -0.46), 0.165, 0.16, 0.19], [_v(0, 1.02, -0.6), 0.145, 0.15, 0.18], [_v(0, 1.1, -0.76), 0.125, 0.125, 0.14], [_v(0, 1.13, -0.84), 0.1, 0.1, 0.1]], 18, body)
	nk.fur(500, 0.05, 0.012, Vector3(0, -0.4, 1), 0.08, body)
	var ruff := func(p: Vector3, nn: Vector3) -> Color: return Color(body.call(p, nn)).lerp(Color("6b4a2a"), 0.65)
	nk.fur(520, 0.15, 0.02, Vector3(0, -0.8, 0.6), 0.3, ruff, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.z < -0.52)
	var h := MB.new(43, hp)
	var pale := Color("d3bd93")
	var face := func(p: Vector3, nn: Vector3) -> Color:
		var m := flank.lerp(back, smoothstep(0.3, 0.9, nn.y) * 0.5)
		m = m.lerp(pale, smoothstep(1.135, 1.085, p.y) * smoothstep(-0.93, -1.0, p.z))
		m = m.lerp(pale, 0.7 * exp(-pow((absf(p.x) - 0.045) / 0.022, 2.0)) * exp(-pow((p.y - 1.228) / 0.016, 2.0)) * smoothstep(-0.92, -0.95, p.z))
		return m.lerp(Color("3b281a"), 0.75 * exp(-pow((absf(p.x) - 0.052) / 0.008, 2.0)) * smoothstep(1.19, 1.17, p.y) * smoothstep(1.11, 1.13, p.y) * smoothstep(-1.0, -1.02, p.z))
	h.tube([[_v(0, 1.14, -0.76), 0.12, 0.11, 0.12], [_v(0, 1.165, -0.86), 0.16, 0.13, 0.14], [_v(0, 1.165, -0.95), 0.148, 0.118, 0.105], [_v(0, 1.155, -1.02), 0.105, 0.09, 0.06], [_v(0, 1.135, -1.09), 0.078, 0.076, 0.04], [_v(0, 1.128, -1.14), 0.066, 0.062, 0.034]], 24, face)
	h.fur(420, 0.035, 0.009, Vector3(0, 0.1, 1), 0.1, face, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.z > -0.97)
	for sx: float in [-1.0, 1.0]:
		h.ball(_v(sx * 0.038, 1.103, -1.14), _v(0.043, 0.037, 0.04), MB.flat(Color("c9ab7c")), MB.RAW, 14, 10)
		for k in 4:
			h.ball(_v(sx * (0.045 + 0.01 * k), 1.108 - 0.01 * (k % 2), -1.183 + 0.006 * k), Vector3.ONE * 0.0035, MB.flat(Color("4a3423")), MB.RAW, 5, 4)
		h.ball(_v(sx * 0.125, 1.275, -0.87), _v(0.055, 0.058, 0.02), MB.flat(Color("4d3823")), MB.RAW, 12, 8, Basis(Vector3.BACK, -sx * 0.45))
		h.ball(_v(sx * 0.122, 1.27, -0.883), _v(0.04, 0.042, 0.014), MB.flat(Color("d6bd92")), MB.RAW, 10, 8, Basis(Vector3.BACK, -sx * 0.45))
		for k in 22:
			h.lock(_v(sx * (0.15 - 0.003 * k), 1.2 - k * 0.009, -0.84 + 0.008 * (k % 4)), _v(sx * 0.8, -0.4, 0.5), _v(sx * 0.15, -1, 0.5), 0.13, 0.017, flank.lerp(Color("6b4a2a"), 0.55))
	h.ball(_v(0, 1.143, -1.178), _v(0.036, 0.022, 0.018), MB.flat(Color("6b3a34")), MB.SMOOTH)
	h.ball(_v(0, 1.118, -1.184), _v(0.004, 0.02, 0.008), MB.flat(Color("2a1814")), MB.SMOOTH, 6, 6)
	_teeth(h, -1.06, -1.15, 0.052, 0.034, 1.09, -1.0, 0.014, 0.05)
	_eyes(h, _v(0.077, 1.197, -1.028), 0.0205, Color("e3a02c"), Color("22160e"))
	var jp := _v(0, 1.095, -0.93)
	var j := MB.new(44, jp)
	j.tube([[_v(0, 1.075, -0.9), 0.1, 0.03, 0.055], [_v(0, 1.07, -1.03), 0.075, 0.018, 0.042], [_v(0, 1.07, -1.13), 0.05, 0.016, 0.035]], 14, MB.flat(pale))
	j.ball(_v(0, 1.085, -1.05), _v(0.035, 0.009, 0.08), MB.flat(Color("a5494a")), MB.SKIN)
	_teeth(j, -1.05, -1.14, 0.045, 0.03, 1.083, 1.0, 0.012, 0.03)
	var tl := MB.new(45, _v(0, 0.97, 0.78))
	_tail(tl, [_v(0, 0.97, 0.74), _v(0, 0.88, 0.95), _v(0, 0.62, 1.08), _v(0, 0.42, 1.2), _v(0, 0.4, 1.34)], [0.038, 0.028, 0.021, 0.018, 0.012], body, 0, 0.0)
	for k in 34:
		tl.lock(_v(0, 0.41, 1.28) + tl._jit(0.015), Vector3(0, 0, 1) + tl._jit(0.5), Vector3(0, -0.2, 1) + tl._jit(0.2), 0.14, 0.016, Color("38271a"))
	var hl := [0.319, 0.31, 0.27, 0.055]
	var fl := [0.312, 0.312, 0.14, 0.055]
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 0.97, 0.78),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.105, 0.87, 0.56), "sho": _v(0.125, 0.8, -0.4), "hl": hl, "fl": fl, "ha": 0.5, "fa": 0.15, "hz": 0.52, "fz": -0.42,
		"hind": _leg(51, hl, [0.125, 0.105, 0.064, 0.048, 0.036, 0.036, 0.043], 1.5, [flank, flank, flank, belly], "paw", 0.068, 0.04, 90),
		"fore": _leg(61, fl, [0.11, 0.092, 0.064, 0.056, 0.045, 0.043, 0.047], 1.4, [flank, flank, flank, belly], "paw", 0.074, 0.04, 80),
		"walk": 1.6, "trot": 3.8, "run": 10.0, "sweep": 0.5, "sweep_run": 1.05, "lift": 0.11, "graze": -1.2, "lie": 0.2, "attack": "pounce", "attack_time": 0.8, "hit": 0.5, "eyes": true, "size": 1.2}

static func _bear() -> Dictionary:
	var back := Color("35251a")
	var flank := Color("493322")
	var belly := Color("2c1f16")
	var body := _shade(Color("5f4730"), flank, belly)
	var pv := _v(0, 0.95, 0)
	var t := MB.new(71, pv)
	t.tube(_spine([
		[-0.78, 1.0, 0.17, 0.2, 0.22], [-0.62, 1.0, 0.29, 0.32, 0.32], [-0.38, 1.02, 0.35, 0.42, 0.4], [-0.05, 0.98, 0.37, 0.35, 0.42],
		[0.3, 0.97, 0.37, 0.33, 0.4], [0.62, 0.95, 0.33, 0.31, 0.32], [0.86, 0.9, 0.19, 0.2, 0.2]]), 26, body, MB.RAW, 4, 0.8, 0.03, 3.5)
	t.fur(3200, 0.15, 0.022, Vector3(0, -0.6, 0.8), 0.2, body)
	var np := _v(0, 1.05, -0.66)
	var hp := _v(0, 1.07, -1.05)
	var nk := MB.new(72, np)
	nk.tube([[_v(0, 1.04, -0.55), 0.27, 0.3, 0.29], [_v(0, 1.06, -0.78), 0.225, 0.24, 0.25], [_v(0, 1.07, -0.98), 0.18, 0.18, 0.19], [_v(0, 1.07, -1.1), 0.14, 0.14, 0.14]], 20, body)
	nk.fur(1100, 0.15, 0.022, Vector3(0, -0.7, 0.7), 0.22, body)
	var h := MB.new(73, hp)
	var face := func(p: Vector3, nn: Vector3) -> Color: return flank.lerp(back, smoothstep(0.3, -0.5, nn.y) * 0.5).lerp(Color("9a7650"), smoothstep(-1.29, -1.37, p.z) * 0.8)
	h.tube([[_v(0, 1.07, -1.0), 0.14, 0.14, 0.14], [_v(0, 1.11, -1.13), 0.185, 0.165, 0.16], [_v(0, 1.105, -1.23), 0.16, 0.14, 0.11], [_v(0, 1.045, -1.32), 0.09, 0.075, 0.05], [_v(0, 1.03, -1.42), 0.07, 0.06, 0.035], [_v(0, 1.03, -1.5), 0.052, 0.046, 0.03]], 20, face)
	h.fur(900, 0.085, 0.015, Vector3(0, -0.2, 1), 0.22, face, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.z > -1.28)
	h.ball(_v(0, 1.05, -1.53), _v(0.042, 0.03, 0.026), MB.flat(Color("15100d")), MB.SMOOTH)
	_teeth(h, -1.36, -1.48, 0.055, 0.036, 1.002, -1.0, 0.018, 0.05)
	_eyes(h, _v(0.096, 1.12, -1.302), 0.0215, Color("7a4a1e"), Color("150e0a"))
	for sx: float in [-1.0, 1.0]:
		h.ball(_v(sx * 0.145, 1.255, -1.1), _v(0.06, 0.068, 0.026), MB.flat(back), MB.RAW, 12, 8, Basis(Vector3.BACK, -sx * 0.4))
		h.fur(40, 0.05, 0.01, Vector3(sx * 0.4, 1, 0), 0.3, MB.flat(back))
		h.ball(_v(sx * 0.143, 1.25, -1.115), _v(0.036, 0.042, 0.018), MB.flat(Color("6b4d36")), MB.RAW, 10, 6)
	var jp := _v(0, 1.0, -1.22)
	var j := MB.new(74, jp)
	j.tube([[_v(0, 0.99, -1.18), 0.1, 0.03, 0.06], [_v(0, 0.98, -1.33), 0.066, 0.018, 0.035], [_v(0, 0.983, -1.47), 0.042, 0.014, 0.026]], 14, MB.flat(Color("6b4c31")))
	j.ball(_v(0, 0.996, -1.36), _v(0.038, 0.01, 0.1), MB.flat(Color("9c4546")), MB.SKIN)
	_teeth(j, -1.36, -1.46, 0.05, 0.03, 0.995, 1.0, 0.016, 0.04)
	var tl := MB.new(75, _v(0, 1.0, 0.92))
	_tail(tl, [_v(0, 1.0, 0.88), _v(0, 0.94, 0.99), _v(0, 0.88, 1.02)], [0.07, 0.065, 0.03], body, 90, 0.1)
	var hl := [0.413, 0.354, 0.13, 0.07]
	var fl := [0.379, 0.343, 0.13, 0.07]
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 1.0, 0.92),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.2, 0.9, 0.56), "sho": _v(0.22, 0.9, -0.45), "hl": hl, "fl": fl, "ha": 0.35, "fa": 0.12, "hz": 0.6, "fz": -0.5,
		"hind": _leg(81, hl, [0.2, 0.175, 0.125, 0.105, 0.09, 0.088, 0.085], 1.25, [flank, back, back, Color("2c1d13")], "bear", 0.105, 0.12, 420),
		"fore": _leg(91, fl, [0.19, 0.16, 0.125, 0.115, 0.1, 0.095, 0.092], 1.25, [flank, back, back, Color("2c1d13")], "bear", 0.112, 0.12, 420),
		"walk": 1.4, "trot": 3.6, "run": 8.5, "sweep": 0.5, "sweep_run": 0.8, "lift": 0.12, "graze": -0.85, "lie": 0.34, "attack": "rear", "attack_time": 1.0, "hit": 0.55, "eyes": true, "size": 1.35}

static func _boar() -> Dictionary:
	var back := Color("2c231d")
	var flank := Color("53422f")
	var belly := Color("3d3026")
	var body := _shade(back, flank, belly)
	var pv := _v(0, 0.62, 0)
	var t := MB.new(101, pv)
	t.tube(_spine([
		[-0.5, 0.66, 0.13, 0.17, 0.16], [-0.36, 0.66, 0.2, 0.26, 0.24], [-0.14, 0.64, 0.215, 0.27, 0.26], [0.12, 0.62, 0.21, 0.225, 0.24],
		[0.34, 0.61, 0.19, 0.2, 0.2], [0.52, 0.59, 0.12, 0.15, 0.15]]), 22, body, MB.RAW, 4, 0.8, 0.015, 5.0)
	t.fur(1900, 0.085, 0.009, Vector3(0, -0.45, 1), 0.17, body)
	for k in 90:
		var z := lerpf(-0.5, 0.3, k / 89.0)
		var y := 0.62 + 0.27 * (1.0 - pow((z + 0.2) * 1.15, 2.0))
		t.lock(_v(t.rng.randf_range(-0.025, 0.025), y - 0.02, z), _v(0, 1, 0.5) + t._jit(0.2), _v(0, 0.5, 1), t.rng.randf_range(0.1, 0.17), 0.009, Color("231a15"), MB.RAW, 3)
	var np := _v(0, 0.68, -0.4)
	var hp := _v(0, 0.66, -0.62)
	var nk := MB.new(102, np)
	nk.tube([[_v(0, 0.67, -0.3), 0.18, 0.24, 0.21], [_v(0, 0.67, -0.48), 0.16, 0.2, 0.18], [_v(0, 0.655, -0.66), 0.13, 0.15, 0.13]], 18, body)
	nk.fur(700, 0.09, 0.009, Vector3(0, -0.4, 1), 0.22, body)
	for k in 34:
		nk.lock(_v(nk.rng.randf_range(-0.025, 0.025), 0.86 - 0.065 * k / 33.0, lerpf(-0.42, -0.66, k / 33.0)), _v(0, 1, 0.4) + nk._jit(0.2), _v(0, 0.5, 1), 0.13, 0.009, Color("231a15"), MB.RAW, 3)
	var h := MB.new(103, hp)
	var face := func(p: Vector3, _n: Vector3) -> Color: return flank.lerp(Color("2d2420"), smoothstep(-0.78, -0.98, p.z))
	h.tube([[_v(0, 0.66, -0.58), 0.125, 0.14, 0.12], [_v(0, 0.65, -0.7), 0.12, 0.125, 0.11], [_v(0, 0.61, -0.82), 0.088, 0.09, 0.07], [_v(0, 0.565, -0.94), 0.062, 0.062, 0.04], [_v(0, 0.53, -1.05), 0.05, 0.048, 0.032], [_v(0, 0.52, -1.09), 0.054, 0.052, 0.04]], 18, face, MB.RAW, 3, 0.4)
	h.fur(620, 0.055, 0.007, Vector3(0, 0.0, 1), 0.2, face, MB.RAW, func(p: Vector3, _n: Vector3) -> bool: return p.z > -0.92)
	h.ball(_v(0, 0.518, -1.122), _v(0.056, 0.05, 0.02), MB.flat(Color("7d564c")), MB.SMOOTH, 14, 8, Basis(Vector3.RIGHT, 0.2))
	for sx: float in [-1.0, 1.0]:
		h.ball(_v(sx * 0.02, 0.523, -1.142), _v(0.011, 0.014, 0.005), MB.flat(Color("1c100e")), MB.SMOOTH, 8, 6)
		_ear(h, _v(sx * 0.085, 0.75, -0.66), _v(sx * 0.145, 0.88, -0.66), 0.05, back, Color("6d5143"), 0.3, 0.15)
		for k in 7:
			h.lock(_v(sx * (0.09 + 0.008 * k), 0.78 + 0.013 * k, -0.655), _v(sx * 0.6, 1, 0.3), _v(sx * 0.4, 0.6, 0.6), 0.07, 0.007, back, MB.RAW, 3)
		h.tube([[_v(sx * 0.045, 0.505, -0.98), 0.015, 0.015], [_v(sx * 0.088, 0.515, -1.005), 0.0145, 0.0145], [_v(sx * 0.105, 0.57, -1.01), 0.011, 0.011], [_v(sx * 0.096, 0.63, -0.98), 0.003, 0.003]], 8, MB.flat(Color("e8dcbc")), MB.SMOOTH, 3)
	_eyes(h, _v(0.079, 0.67, -0.795), 0.0125, Color("331d10"), Color("120c0a"))
	var jp := _v(0, 0.545, -0.76)
	var j := MB.new(104, jp)
	j.tube([[_v(0, 0.53, -0.72), 0.075, 0.03, 0.06], [_v(0, 0.51, -0.88), 0.052, 0.014, 0.034], [_v(0, 0.488, -1.04), 0.034, 0.01, 0.022]], 12, MB.flat(Color("352a23")))
	j.fur(120, 0.06, 0.007, Vector3(0, -0.8, 0.5), 0.3, MB.flat(belly), MB.RAW, func(_p: Vector3, nn: Vector3) -> bool: return nn.y < 0.0)
	var tl := MB.new(105, _v(0, 0.66, 0.58))
	_tail(tl, [_v(0, 0.67, 0.56), _v(0, 0.6, 0.65), _v(0, 0.46, 0.68), _v(0, 0.38, 0.67)], [0.018, 0.014, 0.01, 0.007], MB.flat(flank), 0, 0.0)
	for k in 14:
		tl.lock(_v(0, 0.41, 0.675), _v(0, -1, 0) + tl._jit(0.3), _v(0, -1, 0.1) + tl._jit(0.1), 0.1, 0.007, back)
	var hl := [0.195, 0.187, 0.17, 0.045]
	var fl := [0.186, 0.169, 0.12, 0.045]
	var lc := Color("2a211c")
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 0.66, 0.58),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.105, 0.55, 0.35), "sho": _v(0.11, 0.51, -0.27), "hl": hl, "fl": fl, "ha": 0.34, "fa": 0.05, "hz": 0.38, "fz": -0.28,
		"hind": _leg(111, hl, [0.12, 0.095, 0.052, 0.036, 0.026, 0.024, 0.028], 1.4, [flank, lc, lc, lc], "hoof", 0.036, 0.06, 170),
		"fore": _leg(121, fl, [0.105, 0.085, 0.05, 0.036, 0.027, 0.025, 0.028], 1.4, [flank, lc, lc, lc], "hoof", 0.036, 0.06, 150),
		"walk": 1.3, "trot": 3.0, "run": 7.5, "sweep": 0.3, "sweep_run": 0.5, "lift": 0.07, "graze": -0.55, "lie": 0.2, "attack": "toss", "attack_time": 0.65, "hit": 0.42, "eyes": false, "size": 0.95}

static func _deer() -> Dictionary:
	var back := Color("5d3a22")
	var flank := Color("80522f")
	var belly := Color("bfa07a")
	var rump := Color("dfc79d")
	var base := _shade(back, flank, belly)
	var body := func(p: Vector3, nn: Vector3) -> Color: return Color(base.call(p, nn)).lerp(rump, smoothstep(0.6, 0.72, p.z) * smoothstep(0.88, 0.96, p.y))
	var pv := _v(0, 1.0, 0)
	var t := MB.new(131, pv)
	t.tube(_spine([
		[-0.6, 1.06, 0.09, 0.12, 0.15], [-0.48, 1.03, 0.165, 0.19, 0.23], [-0.25, 1.02, 0.19, 0.2, 0.26], [0.05, 1.02, 0.19, 0.185, 0.23],
		[0.35, 1.04, 0.165, 0.175, 0.17], [0.58, 1.04, 0.165, 0.175, 0.165], [0.74, 1.02, 0.1, 0.12, 0.13]]), 22, body, MB.RAW, 4, 0.8, 0.01, 5.0)
	t.fur(1300, 0.045, 0.011, Vector3(0, -0.3, 1), 0.06, body)
	var np := _v(0, 1.08, -0.5)
	var hp := _v(0, 1.52, -0.84)
	var nk := MB.new(132, np)
	var neck_col := func(p: Vector3, nn: Vector3) -> Color: return flank.lerp(Color("4a2c1a"), 0.75 * smoothstep(1.0, 1.15, p.y) * smoothstep(0.4, -0.5, nn.y + nn.z * 0.3))
	nk.tube([[_v(0, 1.07, -0.47), 0.135, 0.13, 0.17], [_v(0, 1.2, -0.62), 0.105, 0.11, 0.16], [_v(0, 1.37, -0.74), 0.08, 0.085, 0.12], [_v(0, 1.53, -0.84), 0.065, 0.065, 0.075]], 16, neck_col)
	nk.fur(500, 0.05, 0.011, Vector3(0, -1, 0.5), 0.08, neck_col)
	nk.fur(620, 0.13, 0.013, Vector3(0, -1, 0.1), 0.22, neck_col, MB.RAW, func(p: Vector3, nn: Vector3) -> bool: return nn.z < 0.1 and p.y < 1.45)
	var h := MB.new(133, hp)
	var face := func(p: Vector3, nn: Vector3) -> Color: return flank.lerp(Color("56351f"), smoothstep(0.2, 0.9, nn.y)).lerp(Color("d1b58d"), smoothstep(-0.2, -0.8, nn.y)).lerp(Color("3a2a20"), smoothstep(-1.12, -1.2, p.z))
	h.tube([[_v(0, 1.53, -0.8), 0.06, 0.06, 0.065], [_v(0, 1.555, -0.88), 0.075, 0.072, 0.08], [_v(0, 1.54, -0.96), 0.067, 0.062, 0.065], [_v(0, 1.505, -1.06), 0.045, 0.045, 0.036], [_v(0, 1.475, -1.17), 0.036, 0.036, 0.026], [_v(0, 1.463, -1.23), 0.034, 0.032, 0.024]], 16, face)
	h.ball(_v(0, 1.475, -1.262), _v(0.03, 0.022, 0.014), MB.flat(Color("17110f")), MB.SMOOTH)
	_eyes(h, _v(0.063, 1.565, -0.965), 0.0185, Color("2a160c"), Color("3a2417"))
	var horn := func(p: Vector3, _n: Vector3) -> Color: return Color("5f4327").lerp(Color("d8c49c"), smoothstep(1.85, 2.35, p.y))
	for sx: float in [-1.0, 1.0]:
		_ear(h, _v(sx * 0.065, 1.6, -0.86), _v(sx * 0.21, 1.665, -0.83), 0.042, flank, Color("cdb693"), 0.3, 0.12)
		h.tube([[_v(sx * 0.035, 1.61, -0.885), 0.025, 0.025], [_v(sx * 0.12, 1.78, -0.82), 0.022, 0.022], [_v(sx * 0.27, 1.98, -0.68), 0.021, 0.021], [_v(sx * 0.35, 2.2, -0.6), 0.019, 0.019], [_v(sx * 0.31, 2.42, -0.64), 0.005, 0.005]], 8, horn, MB.SMOOTH, 5, 0.6, 0.004, 30.0)
		var tines := [
			[_v(sx * 0.05, 1.645, -0.87), _v(sx * 0.08, 1.67, -1.02), _v(sx * 0.1, 1.81, -1.11)],
			[_v(sx * 0.09, 1.72, -0.845), _v(sx * 0.16, 1.78, -0.98), _v(sx * 0.19, 1.92, -1.05)],
			[_v(sx * 0.23, 1.92, -0.72), _v(sx * 0.3, 2.0, -0.85), _v(sx * 0.32, 2.15, -0.92)],
			[_v(sx * 0.345, 2.17, -0.61), _v(sx * 0.42, 2.27, -0.68), _v(sx * 0.42, 2.38, -0.74)],
			[_v(sx * 0.345, 2.19, -0.6), _v(sx * 0.42, 2.3, -0.52), _v(sx * 0.44, 2.43, -0.5)]]
		for tine: Array in tines:
			h.tube([[tine[0], 0.018, 0.018], [tine[1], 0.0145, 0.0145], [tine[2], 0.003, 0.003]], 7, horn, MB.SMOOTH, 3, 0.4)
	var jp := _v(0, 1.5, -0.98)
	var j := MB.new(134, jp)
	j.tube([[_v(0, 1.495, -0.95), 0.05, 0.02, 0.04], [_v(0, 1.465, -1.08), 0.03, 0.012, 0.022], [_v(0, 1.443, -1.21), 0.024, 0.01, 0.017]], 10, MB.flat(Color("cbb08a")))
	var tl := MB.new(135, _v(0, 1.12, 0.78))
	_tail(tl, [_v(0, 1.13, 0.75), _v(0, 1.08, 0.83), _v(0, 0.99, 0.85)], [0.025, 0.032, 0.012], MB.flat(rump), 60, 0.06)
	var hl := [0.312, 0.328, 0.38, 0.06]
	var fl := [0.285, 0.302, 0.3, 0.06]
	var lc := Color("6e4227")
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 1.12, 0.78),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.095, 1.0, 0.54), "sho": _v(0.1, 0.93, -0.38), "hl": hl, "fl": fl, "ha": 0.24, "fa": 0.05, "hz": 0.62, "fz": -0.4,
		"hind": _leg(141, hl, [0.12, 0.09, 0.048, 0.032, 0.026, 0.02, 0.026], 1.6, [flank, lc, lc, Color("46291a")], "hoof", 0.036, 0.04, 90),
		"fore": _leg(151, fl, [0.095, 0.072, 0.042, 0.032, 0.025, 0.02, 0.025], 1.5, [flank, lc, lc, Color("46291a")], "hoof", 0.036, 0.04, 70),
		"walk": 1.4, "trot": 4.0, "run": 11.0, "sweep": 0.55, "sweep_run": 1.1, "lift": 0.16, "graze": -1.72, "lie": 0.18, "attack": "toss", "attack_time": 0.8, "hit": 0.5, "eyes": false, "size": 1.25}

static func _hare() -> Dictionary:
	var back := Color("6d5238")
	var flank := Color("987952")
	var belly := Color("e8dfcd")
	var body := _shade(back, flank, belly)
	var pv := _v(0, 0.2, 0)
	var t := MB.new(161, pv)
	t.tube(_spine([[-0.17, 0.215, 0.035, 0.045, 0.045], [-0.11, 0.21, 0.058, 0.062, 0.07], [0.0, 0.215, 0.07, 0.075, 0.08], [0.11, 0.215, 0.082, 0.095, 0.085], [0.2, 0.19, 0.055, 0.075, 0.07]]), 16, body, MB.RAW, 4)
	t.fur(800, 0.035, 0.0065, Vector3(0, -0.3, 1), 0.2, body)
	var np := _v(0, 0.23, -0.14)
	var hp := _v(0, 0.3, -0.2)
	var nk := MB.new(162, np)
	nk.tube([[_v(0, 0.215, -0.11), 0.05, 0.05, 0.055], [_v(0, 0.265, -0.17), 0.04, 0.04, 0.045], [_v(0, 0.3, -0.205), 0.035, 0.035, 0.035]], 12, body)
	nk.fur(220, 0.035, 0.0065, Vector3(0, -0.6, 0.8), 0.25, body)
	var h := MB.new(163, hp)
	h.tube([[_v(0, 0.305, -0.175), 0.032, 0.032, 0.034], [_v(0, 0.315, -0.22), 0.042, 0.04, 0.042], [_v(0, 0.305, -0.265), 0.034, 0.033, 0.035], [_v(0, 0.295, -0.3), 0.021, 0.02, 0.022]], 14, body)
	h.fur(220, 0.02, 0.005, Vector3(0, 0, 1), 0.15, body)
	h.ball(_v(0, 0.302, -0.318), _v(0.008, 0.006, 0.005), MB.flat(Color("4c302a")), MB.SMOOTH, 8, 6)
	_eyes(h, _v(0.036, 0.327, -0.245), 0.0105, Color("6b3d15"), Color("bfa77f"))
	var ear_col := func(p: Vector3, nn: Vector3) -> Color: return Color("1d1613") if p.y > 0.485 else (Color("c49c80") if nn.z < -0.5 else back)
	for sx: float in [-1.0, 1.0]:
		h.tube([[_v(sx * 0.018, 0.345, -0.2), 0.013, 0.008, 0.01], [_v(sx * 0.028, 0.42, -0.185), 0.023, 0.005, 0.009], [_v(sx * 0.037, 0.485, -0.165), 0.018, 0.004, 0.007], [_v(sx * 0.042, 0.525, -0.15), 0.006, 0.003, 0.004]], 10, ear_col, MB.RAW, 4)
	var jp := _v(0, 0.29, -0.25)
	var j := MB.new(164, jp)
	j.ball(_v(0, 0.28, -0.275), _v(0.018, 0.012, 0.024), MB.flat(belly), MB.RAW, 8, 6)
	var tl := MB.new(165, _v(0, 0.23, 0.235))
	tl.ball(_v(0, 0.24, 0.255), _v(0.026, 0.032, 0.026), MB.flat(Color("f1ebdf")), MB.RAW, 8, 6)
	tl.fur(120, 0.03, 0.007, Vector3(0, 0.4, 1), 0.5, MB.flat(Color("f1ebdf")))
	var hl := [0.13, 0.14, 0.13, 0.016]
	var fl := [0.064, 0.068, 0.045, 0.014]
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 0.23, 0.235),
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.05, 0.2, 0.13), "sho": _v(0.036, 0.185, -0.09), "hl": hl, "fl": fl, "ha": 1.35, "fa": 0.1, "hz": 0.03, "fz": -0.115,
		"hind": _leg(171, hl, [0.055, 0.045, 0.022, 0.014, 0.011, 0.011, 0.013], 1.5, [flank, flank, flank, belly], "paw", 0.016, 0.03, 60),
		"fore": _leg(181, fl, [0.028, 0.022, 0.013, 0.01, 0.009, 0.009, 0.01], 1.3, [flank, flank, flank, belly], "paw", 0.012, 0.022, 30),
		"walk": 0.9, "trot": 1.0, "run": 8.0, "sweep": 0.14, "sweep_run": 0.38, "lift": 0.07, "graze": -0.95, "lie": 0.075, "attack": "bite", "attack_time": 0.5, "hit": 0.4, "eyes": false, "size": 0.35}

static func _mammoth() -> Dictionary:
	var back := Color("6b4326")
	var flank := Color("4f301c")
	var belly := Color("33200f")
	var body := _shade(back, flank, belly)
	var hair := func(p: Vector3) -> Color: return flank.lerp(back, smoothstep(1.4, 3.0, p.y)).lerp(belly, smoothstep(1.7, 1.0, p.y) * 0.6)
	var pv := _v(0, 2.2, 0)
	var t := MB.new(201, pv)
	t.tube(_spine([
		[-1.15, 2.3, 0.45, 0.6, 0.5], [-0.9, 2.3, 0.68, 0.88, 0.78], [-0.5, 2.25, 0.82, 1.0, 0.92], [0.0, 2.12, 0.86, 0.86, 0.88],
		[0.55, 2.0, 0.82, 0.74, 0.8], [1.0, 1.88, 0.68, 0.62, 0.66], [1.3, 1.75, 0.4, 0.46, 0.46]]), 30, body, MB.RAW, 4, 0.8, 0.05, 1.6)
	t.fur(3600, 0.34, 0.036, Vector3(0, -1, 0.25), 0.12, body)
	for row in 3:
		for k in 74:
			var a := float(k) / 74.0
			var sx := -1.0 if k % 2 == 0 else 1.0
			var z := lerpf(-1.05, 1.2, a) + t.rng.randf_range(-0.04, 0.04)
			var w := 0.84 * sqrt(maxf(0.0, 1.0 - pow(absf(z + 0.05) / 1.42, 3.0)))
			var p := _v(sx * w * [0.98, 0.86, 0.55][row], [1.85, 1.55, 1.38][row] + t.rng.randf_range(-0.08, 0.08), z)
			t.lock(p, _v(sx * 0.35, -1, 0.1) + t._jit(0.15), _v(0, -1, 0.1) + t._jit(0.1), t.rng.randf_range(0.5, 0.8), 0.055, hair.call(p))
	var np := _v(0, 2.45, -0.95)
	var hp := _v(0, 2.6, -1.4)
	var nk := MB.new(202, np)
	nk.tube([[_v(0, 2.42, -0.85), 0.6, 0.7, 0.6], [_v(0, 2.52, -1.15), 0.5, 0.5, 0.55], [_v(0, 2.6, -1.4), 0.42, 0.42, 0.45]], 20, body)
	nk.fur(700, 0.36, 0.036, Vector3(0, -1, 0.3), 0.14, body)
	for k in 40:
		var sx := -1.0 if k % 2 == 0 else 1.0
		var p := _v(sx * nk.rng.randf_range(0.1, 0.45), 2.05, nk.rng.randf_range(-1.35, -0.9))
		nk.lock(p, _v(sx * 0.2, -1, 0) + nk._jit(0.15), _v(0, -1, 0.05), 0.6, 0.055, hair.call(p))
	var h := MB.new(203, hp)
	h.tube([[_v(0, 3.38, -1.42), 0.2, 0.22, 0.2], [_v(0, 3.2, -1.45), 0.36, 0.33, 0.33], [_v(0, 2.88, -1.52), 0.43, 0.36, 0.42], [_v(0, 2.55, -1.62), 0.4, 0.34, 0.42], [_v(0, 2.25, -1.74), 0.3, 0.27, 0.32], [_v(0, 2.05, -1.8), 0.2, 0.2, 0.22]], 24, body, MB.RAW, 4, 0.8, 0.03, 2.5)
	h.fur(900, 0.22, 0.03, Vector3(0, -1, 0.15), 0.13, body)
	for k in 60:
		var a := k * 2.399
		var r := 0.2 * sqrt(k / 60.0)
		h.lock(_v(cos(a) * r, 3.42 - r * 0.6, -1.43 + sin(a) * r), _v(cos(a) * 0.7, 0.8, sin(a) * 0.7), _v(cos(a) * 0.45, -1.3, sin(a) * 0.45 - 0.15), 0.42, 0.04, Color("3d2516"))
	var tusk_col := func(p: Vector3, _n: Vector3) -> Color: return Color("a48b62").lerp(Color("efe4c6"), smoothstep(-1.9, -2.4, p.z))
	for sx: float in [-1.0, 1.0]:
		_ear(h, _v(sx * 0.4, 2.86, -1.38), _v(sx * 0.6, 2.48, -1.22), 0.15, flank, Color("5f4130"), 0.2, 0.4)
		h.tube([
			[_v(sx * 0.2, 2.2, -1.8), 0.105, 0.105], [_v(sx * 0.3, 1.85, -2.0), 0.105, 0.105], [_v(sx * 0.52, 1.4, -2.3), 0.098, 0.098], [_v(sx * 0.72, 1.12, -2.75), 0.088, 0.088],
			[_v(sx * 0.7, 1.2, -3.2), 0.072, 0.072], [_v(sx * 0.46, 1.52, -3.45), 0.052, 0.052], [_v(sx * 0.2, 1.88, -3.44), 0.016, 0.016]], 14, tusk_col, MB.SMOOTH, 6)
		for k in 16:
			h.lock(_v(sx * 0.34, 2.5 - k * 0.016, -1.62 + 0.03 * (k % 5)), _v(sx * 0.4, -1, 0), _v(0, -1, 0), 0.5, 0.04, belly)
	_eyes(h, _v(0.355, 2.68, -1.8), 0.032, Color("3a2110"), Color("1f130b"))
	var trunk_pts := [_v(0, 2.45, -1.86), _v(0, 1.95, -2.08), _v(0, 1.45, -2.14), _v(0, 0.98, -2.13), _v(0, 0.55, -2.2)]
	var trunk_r := [0.215, 0.18, 0.14, 0.11, 0.08]
	var trunk := []
	for k in 4:
		var tb := MB.new(210 + k, trunk_pts[k])
		var a: Vector3 = trunk_pts[k]
		var b: Vector3 = trunk_pts[k + 1]
		var ra: float = trunk_r[k]
		var rb: float = trunk_r[k + 1]
		var tc := func(p: Vector3, _n: Vector3) -> Color: return Color("5b3a25").lerp(Color("4a3428"), 0.5 + 0.5 * sin(p.y * 70.0))
		var rings := []
		for q in 9:
			var bulge := 1.0 + (0.035 if q % 2 == 0 else -0.02)
			rings.append([a.lerp(b, q / 8.0), lerpf(ra, rb, q / 8.0) * bulge, lerpf(ra, rb, q / 8.0) * bulge])
		tb.tube(rings, 14, tc, MB.RAW, 2)
		tb.fur([260, 160, 70, 20][k], 0.14, 0.018, Vector3(0, -1, 0.1), 0.1, body)
		if k == 3:
			tb.ball(b + _v(0, -0.02, -0.045), _v(0.03, 0.04, 0.03), MB.flat(Color("6d4a3c")), MB.RAW, 8, 6)
		trunk.append(tb.build())
	var jp := _v(0, 2.15, -1.62)
	var j := MB.new(204, jp)
	j.tube([[_v(0, 2.15, -1.5), 0.2, 0.12, 0.16], [_v(0, 2.02, -1.72), 0.13, 0.08, 0.12], [_v(0, 1.86, -1.86), 0.05, 0.05, 0.05]], 14, body)
	for k in 24:
		j.lock(_v(j.rng.randf_range(-0.12, 0.12), 1.98, j.rng.randf_range(-1.8, -1.5)), _v(0, -1, 0) + j._jit(0.2), _v(0, -1, 0), 0.42, 0.04, belly)
	var tl := MB.new(205, _v(0, 1.95, 1.5))
	_tail(tl, [_v(0, 2.0, 1.42), _v(0, 1.8, 1.62), _v(0, 1.45, 1.68), _v(0, 1.2, 1.67)], [0.08, 0.06, 0.045, 0.03], body, 80, 0.2)
	for k in 24:
		tl.lock(_v(0, 1.25, 1.67) + tl._jit(0.03), _v(0, -1, 0) + tl._jit(0.3), _v(0, -1, 0) + tl._jit(0.1), 0.45, 0.03, belly)
	var hl := [0.857, 0.726, 0.22, 0.13]
	var fl := [0.873, 0.776, 0.22, 0.13]
	var foot := Color("4a3626")
	return {
		"pivot": pv, "neck_p": np, "head_p": hp, "jaw_p": jp, "tail_p": _v(0, 1.95, 1.5), "trunk": trunk, "trunk_p": trunk_pts,
		"torso": t.build(), "neck": nk.build(), "head": h.build(), "jaw": j.build(), "tail": tl.build(),
		"hip": _v(0.44, 1.82, 0.92), "sho": _v(0.46, 1.95, -0.72), "hl": hl, "fl": fl, "ha": 0.08, "fa": 0.02, "hz": 0.98, "fz": -0.75,
		"hind": _leg(221, hl, [0.42, 0.33, 0.25, 0.23, 0.21, 0.21, 0.22], 1.2, [flank, belly, belly, foot], "pad", 0.23, 0.3, 420),
		"fore": _leg(231, fl, [0.4, 0.31, 0.25, 0.23, 0.215, 0.215, 0.23], 1.2, [flank, belly, belly, foot], "pad", 0.245, 0.3, 420),
		"walk": 1.6, "trot": 4.5, "run": 7.0, "sweep": 0.85, "sweep_run": 1.2, "lift": 0.2, "graze": -0.25, "lie": 0.8, "attack": "tusks", "attack_time": 1.2, "hit": 0.5, "eyes": false, "size": 3.3}
