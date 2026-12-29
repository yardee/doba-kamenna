extends RefCounted
## Builds organic meshes from lofted tubes, balls, fur tufts and hair locks into one ArrayMesh.
## UV.x carries the surface region read by body.gdshader.

const RAW := 0
const SKIN := 1
const HAIR := 2
const FUR := 3
const EYE := 4
const SMOOTH := 5

var v := PackedVector3Array()
var n := PackedVector3Array()
var c := PackedColorArray()
var uv := PackedVector2Array()
var idx := PackedInt32Array()
var rng := RandomNumberGenerator.new()
var noise := FastNoiseLite.new()
var origin := Vector3.ZERO
var _v0 := 0
var _i0 := 0

func _init(seed_value := 1, pivot := Vector3.ZERO) -> void:
	rng.seed = seed_value
	noise.seed = seed_value
	noise.frequency = 1.0
	origin = pivot

static func flat(color: Color) -> Callable:
	return func(_p: Vector3, _n: Vector3) -> Color: return color

static func _cr(a: float, b: float, d: float, e: float, t: float) -> float:
	return 0.5 * (2.0 * b + (d - a) * t + (2.0 * a - 5.0 * b + 4.0 * d - e) * t * t + (3.0 * b - a - 3.0 * d + e) * t * t * t)

## rings: [center: Vector3, side radius, top radius, bottom radius (optional)]; "top" is up, or -Z on vertical tubes.
func tube(rings: Array, segs: int, col: Callable, region := RAW, sub := 3, cap := 0.8, lump := 0.0, lump_freq := 8.0) -> void:
	_v0 = v.size()
	_i0 = idx.size()
	var pts: Array[Vector3] = []
	var rad: Array[Vector3] = []
	var last := rings.size() - 1
	for i in last + 1:
		var steps := sub if i < last else 1
		for s in steps:
			var t := float(s) / sub
			var r0: Array = rings[maxi(i - 1, 0)]
			var r1: Array = rings[i]
			var r2: Array = rings[mini(i + 1, last)]
			var r3: Array = rings[mini(i + 2, last)]
			var p0: Vector3 = r0[0]
			var p1: Vector3 = r1[0]
			var p2: Vector3 = r2[0]
			var p3: Vector3 = r3[0]
			pts.append(p1.cubic_interpolate(p2, p0, p3, t))
			var q := Vector3.ZERO
			for k in 3:
				q[k] = maxf(0.0005, _cr(_rr(r0, k), _rr(r1, k), _rr(r2, k), _rr(r3, k), t))
			rad.append(q)
	var m := pts.size()
	var full_p: Array[Vector3] = []
	var full_r: Array[Vector3] = []
	var full_t: Array[Vector3] = []
	var caps := 4 if cap > 0.0 else 0
	var t0 := (pts[1] - pts[0]).normalized()
	var t1 := (pts[m - 1] - pts[m - 2]).normalized()
	for k in caps:
		var a := (1.0 - float(k) / caps) * PI * 0.5
		full_p.append(pts[0] - t0 * sin(a) * minf(rad[0].x, rad[0].y) * cap)
		full_r.append(rad[0] * maxf(cos(a), 0.002))
		full_t.append(t0)
	for i in m:
		full_p.append(pts[i])
		full_r.append(rad[i])
		full_t.append((pts[mini(i + 1, m - 1)] - pts[maxi(i - 1, 0)]).normalized())
	for k in caps:
		var a := float(k + 1) / caps * PI * 0.5
		full_p.append(pts[m - 1] + t1 * sin(a) * minf(rad[m - 1].x, rad[m - 1].y) * cap)
		full_r.append(rad[m - 1] * maxf(cos(a), 0.002))
		full_t.append(t1)
	var up := Vector3.ZERO
	var hand := 1.0
	for i in full_p.size():
		var t := full_t[i]
		var side: Vector3
		if up == Vector3.ZERO:
			var ref := Vector3.RIGHT if absf(t.x) < 0.9 else Vector3.BACK
			side = (ref - t * ref.dot(t)).normalized()
			up = side.cross(t)
			if up.dot(Vector3(0, 1, -0.3)) < 0.0:
				up = -up
			hand = signf(side.cross(up).dot(t))
		else:
			up = (up - t * up.dot(t)).normalized()
			side = up.cross(t) * hand
		for j in segs:
			var a := TAU * j / segs
			var sa := sin(a)
			var r := full_r[i]
			var p := full_p[i] + side * cos(a) * r.x + up * sa * (r.y if sa > 0.0 else r.z)
			if lump > 0.0:
				p += (p - full_p[i]).normalized() * noise.get_noise_3dv(p * lump_freq) * lump
			_vert(p, region)
	var count := full_p.size()
	for i in count - 1:
		for j in segs:
			var a := _v0 + i * segs + j
			var b := _v0 + i * segs + (j + 1) % segs
			_quad(a, b, a + segs, b + segs, hand > 0.0)
	_finish(col)

func _rr(r: Array, k: int) -> float:
	return r[mini(k + 1, r.size() - 1)]

func _vert(p: Vector3, region: int) -> void:
	v.append(p)
	n.append(Vector3.ZERO)
	c.append(Color.WHITE)
	uv.append(Vector2(region, 0))

func _quad(a: int, b: int, d: int, e: int, ccw: bool) -> void:
	idx.append_array(PackedInt32Array([a, d, b, b, d, e] if ccw else [a, b, d, b, e, d]))

func _finish(col: Callable) -> void:
	for i in range(_v0, v.size()):
		n[i] = Vector3.ZERO
	for i in range(_i0, idx.size(), 3):
		var a := idx[i]
		var b := idx[i + 1]
		var d := idx[i + 2]
		var f := (v[d] - v[a]).cross(v[b] - v[a])
		n[a] += f
		n[b] += f
		n[d] += f
	for i in range(_v0, v.size()):
		n[i] = n[i].normalized() if n[i].length_squared() > 1e-20 else Vector3.UP
		c[i] = col.call(v[i], n[i])

## Moves the vertices of the last shape: f(position, normal) -> position.
func warp(f: Callable, col: Callable) -> void:
	for i in range(_v0, v.size()):
		v[i] = f.call(v[i], n[i])
	_finish(col)

func ball(center: Vector3, r: Vector3, col: Callable, region := RAW, segs := 12, stacks := 8, basis := Basis.IDENTITY, lump := 0.0, lump_freq := 8.0) -> void:
	_v0 = v.size()
	_i0 = idx.size()
	for i in stacks + 1:
		var th := clampf(PI * i / stacks, 0.003, PI - 0.003)
		for j in segs:
			var a := TAU * j / segs
			var d := Vector3(cos(a) * sin(th), cos(th), sin(a) * sin(th))
			var p := d * r
			if lump > 0.0:
				p *= 1.0 + noise.get_noise_3dv(p * lump_freq + center) * lump
			_vert(center + basis * p, region)
	for i in stacks:
		for j in segs:
			var a := _v0 + i * segs + j
			var b := _v0 + i * segs + (j + 1) % segs
			_quad(a, b, a + segs, b + segs, true)
	_finish(col)

## Scatters tufts over the last tube or ball. flow is the lie of the fur, stand 0..1 how much it bristles.
func fur(count: int, length: float, width: float, flow: Vector3, stand: float, col: Callable, region := RAW, where := Callable()) -> void:
	var cum := PackedFloat32Array()
	var total := 0.0
	var i1 := idx.size()
	for i in range(_i0, i1, 3):
		total += (v[idx[i + 1]] - v[idx[i]]).cross(v[idx[i + 2]] - v[idx[i]]).length()
		cum.append(total)
	var keep_v := _v0
	var keep_i := _i0
	for k in count:
		var f := mini(cum.bsearch(rng.randf() * total), cum.size() - 1) * 3 + _i0
		var a := idx[f]
		var b := idx[f + 1]
		var d := idx[f + 2]
		var u := rng.randf()
		var w := rng.randf() * (1.0 - u)
		var p := v[a] * (1.0 - u - w) + v[b] * u + v[d] * w
		var nn := (n[a] * (1.0 - u - w) + n[b] * u + n[d] * w).normalized()
		if where.is_valid() and not where.call(p, nn):
			continue
		var dir := flow - nn * flow.dot(nn)
		dir = (dir.normalized() * (1.0 - stand) + nn * stand + _jit(0.22)).normalized()
		var tint: Color = col.call(p, nn)
		var shade := rng.randf_range(0.82, 1.16)
		tint = Color(tint.r * shade, tint.g * shade, tint.b * shade)
		spike(p - nn * width * 0.4, dir, nn, length * rng.randf_range(0.6, 1.3), width * rng.randf_range(0.7, 1.3), tint, region)
	_v0 = keep_v
	_i0 = keep_i


func _jit(k: float) -> Vector3:
	return Vector3(rng.randf_range(-k, k), rng.randf_range(-k, k), rng.randf_range(-k, k))

func spike(p: Vector3, dir: Vector3, nn: Vector3, length: float, width: float, tint: Color, region: int) -> void:
	var s := dir.cross(nn)
	if s.length_squared() < 0.001:
		s = dir.cross(Vector3.RIGHT if absf(dir.x) < 0.8 else Vector3.UP)
	s = s.normalized()
	var o := s.cross(dir).normalized()
	if o.dot(nn) < 0.0:
		o = -o
	var b := v.size()
	var base: Array[Vector3] = [p + s * width, p + o * width * 0.7, p - s * width]
	var nrm: Array[Vector3] = [(nn + s * 0.5).normalized(), nn, (nn - s * 0.5).normalized()]
	for k in 3:
		_vert(base[k], region)
		n[b + k] = nrm[k]
		c[b + k] = tint * 0.88
	_vert(p + dir * length - nn * length * 0.08, region)
	n[b + 3] = nn
	c[b + 3] = Color(minf(tint.r * 1.18, 1.0), minf(tint.g * 1.18, 1.0), minf(tint.b * 1.18, 1.0))
	var flip := (base[1] - base[0]).cross(dir).dot(o + s) < 0.0
	for k in 2:
		idx.append_array(PackedInt32Array([b + k, b + k + 1, b + 3] if flip else [b + k, b + 3, b + k + 1]))

## A curved tapering strand; starts along d0 and bends towards d1.
func lock(p: Vector3, d0: Vector3, d1: Vector3, length: float, width: float, tint: Color, region := RAW, levels := 4) -> void:
	_v0 = v.size()
	_i0 = idx.size()
	var pos := p
	var shade := rng.randf_range(0.8, 1.15)
	for i in levels + 1:
		var t := float(i) / levels
		var d := d0.lerp(d1, sqrt(t)).normalized()
		var s := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.BACK).normalized()
		var o := s.cross(d)
		var w := width * (1.0 - t * t * 0.96) * (0.75 + 0.5 * sin(t * PI))
		for k in 4:
			var a := TAU * k / 4.0
			_vert(pos + (s * cos(a) + o * sin(a) * 0.55) * w, region)
		pos += d * length / levels
	for i in levels:
		for k in 4:
			var a := _v0 + i * 4 + k
			var b := _v0 + i * 4 + (k + 1) % 4
			_quad(a, b, a + 4, b + 4, false)
	_finish(func(_q: Vector3, _m: Vector3) -> Color: return tint * shade)
	for i in range(_v0, v.size()):
		var t := float((i - _v0) / 4) / levels
		var k := 0.78 + 0.42 * t
		c[i] = Color(minf(c[i].r * k, 1.0), minf(c[i].g * k, 1.0), minf(c[i].b * k, 1.0))

## Flat shaded triangle soup, outward is judged from center.
func facets(tris: PackedVector3Array, center: Vector3, col: Callable, region := SMOOTH) -> void:
	for i in range(0, tris.size(), 3):
		var a := tris[i]
		var b := tris[i + 1]
		var d := tris[i + 2]
		var nn := (b - a).cross(d - a)
		if nn.length_squared() < 1e-16:
			continue
		nn = nn.normalized()
		if nn.dot((a + b + d) / 3.0 - center) > 0.0:
			var t := b
			b = d
			d = t
		else:
			nn = -nn
		var base := v.size()
		for p: Vector3 in [a, b, d]:
			_vert(p, region)
			n[v.size() - 1] = nn
			c[v.size() - 1] = col.call((a + b + d) / 3.0, nn)
		idx.append_array(PackedInt32Array([base, base + 1, base + 2]))

func build() -> ArrayMesh:
	if origin != Vector3.ZERO:
		for i in v.size():
			v[i] -= origin
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return mesh
