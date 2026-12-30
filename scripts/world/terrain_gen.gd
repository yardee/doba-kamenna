extends RefCounted
## Analytic shape of the land: river, hills, border mountains and the cave cavity, plus the baked height grids.

const HALF := 150
const N := 301
const FLOOR_Y := 3.0
const CAVE_C := Vector2(0, -52)
const FORD_X := 20.0
const FORD2_X := -78.0

## Voxel patch holding the cave; the regular terrain leaves this rectangle (shrunk by one metre) open.
const PX0 := -17
const PX1 := 17
const PZ0 := -67
const PZ1 := -31
const PY0 := 0.0
const CELL := 0.5
const PNX := (PX1 - PX0) * 2 + 1
const PNZ := (PZ1 - PZ0) * 2 + 1
const PNY := 43

var n_low := FastNoiseLite.new()
var n_mid := FastNoiseLite.new()
var n_ridge := FastNoiseLite.new()
var n_forest := FastNoiseLite.new()
var n_rock := FastNoiseLite.new()

var grid := PackedFloat32Array()
var patch_floor := PackedFloat32Array()
var patch_roof := PackedByteArray()
var density := PackedFloat32Array()
## Squares of the land replaced by the ground of a pit, by their corner in metres.
var holes := {}

func _init() -> void:
	_noise(n_low, 11, 0.011, 3)
	_noise(n_mid, 23, 0.06, 2)
	_noise(n_ridge, 37, 0.005, 3)
	n_ridge.fractal_gain = 0.42
	n_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_noise(n_forest, 51, 0.02, 2)
	_noise(n_rock, 71, 0.24, 3)

func _noise(n: FastNoiseLite, s: int, f: float, oct: int) -> void:
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.seed = s
	n.frequency = f
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oct

static func river_z(x: float) -> float:
	return -4.0 + 9.0 * sin(x * 0.028 + 0.6) + 4.0 * sin(x * 0.061 + 2.0)

static func river_slope(x: float) -> float:
	return 0.252 * cos(x * 0.028 + 0.6) + 0.244 * cos(x * 0.061 + 2.0)

static func river_half(x: float) -> float:
	return 7.0 + 1.3 * sin(x * 0.047) + 1.6 * ford(x)

static func ford(x: float) -> float:
	var a := (x - FORD_X) / 7.0
	var b := (x - FORD2_X) / 7.0
	return exp(-a * a) + exp(-b * b)

static func river_dist(x: float, z: float) -> float:
	var s := river_slope(x)
	return absf(z - river_z(x)) / sqrt(1.0 + s * s)

func raw_height(x: float, z: float) -> float:
	var rd := river_dist(x, z)
	var w := river_half(x)
	var h: float
	if rd < w:
		var q := rd / w
		h = -lerpf(2.1, 0.38, minf(1.0, ford(x))) * (1.0 - q * q * q)
	else:
		var out := rd - w
		h = 0.9 * (1.0 - exp(-out * 0.35))
		var away := smoothstep(1.0, 26.0, out)
		h += away * (2.0 + n_low.get_noise_2d(x, z) * 2.4 + n_mid.get_noise_2d(x, z) * 0.55)
		if z > 25.0:
			h += smoothstep(25.0, 75.0, z) * (1.5 + 3.5 * n_low.get_noise_2d(x + 300.0, z))
	var yard := 1.0 - smoothstep(9.0, 21.0, Vector2(x * 0.8, (z + 40.0) * 0.95).length())
	h = lerpf(h, FLOOR_Y - 0.05, yard)

	var ax := absf(x)
	if z < -28.0 and ax < 62.0:
		var front := -37.6 - 0.011 * x * x + n_mid.get_noise_2d(x * 1.6, 5.0) * 2.4
		var d := front - z
		if d > 0.0:
			var side := 1.0 - smoothstep(24.0, 60.0, ax)
			var hill := smoothstep(0.0, 4.6, d) * 8.8 + smoothstep(3.0, 26.0, d) * 5.6
			h += hill * side * (1.0 + 0.12 * n_mid.get_noise_2d(x, z) * smoothstep(2.0, 8.0, d))
	var r := pow(pow(x * 0.01, 4.0) + pow(z * 0.01, 4.0), 0.25) * 100.0
	if r > 112.0:
		var valley := smoothstep(w + 3.0, w + 34.0 + maxf(0.0, r - 150.0) * 0.12, rd)
		var ridge := 0.5 + 0.5 * n_ridge.get_noise_2d(x, z)
		var m := smoothstep(114.0, 152.0, r) * (24.0 + 12.0 * ridge)
		m += smoothstep(140.0, 460.0, r) * (45.0 + 150.0 * ridge * ridge)
		h += m * valley
	return h

func cave_floor(x: float, z: float) -> float:
	var away := smoothstep(2.4, 5.0, Vector2(x, z + 51.0).length())
	return FLOOR_Y + n_mid.get_noise_2d(x * 4.0, z * 4.0) * 0.16 * away

## Approximate signed distance to the empty space of the cave (negative inside), before the floor cuts it.
func cavity(x: float, y: float, z: float) -> float:
	var ly := y - FLOOR_Y - 0.6
	var main := (Vector3(x / 7.4, ly / 5.2, (z + 52.0) / 8.8).length() - 1.0) * 6.4
	var alcove := (Vector3((x + 6.4) / 3.6, ly / 3.0, (z + 55.0) / 3.8).length() - 1.0) * 3.2
	var tz := maxf(0.0, maxf(z + 30.0, -48.0 - z))
	var flare := smoothstep(-42.0, -35.0, z) * 0.9
	var bend := 0.7 * sin(z * 0.25)
	var tun := Vector2((x - bend) / (3.5 + flare), ly / (3.7 + flare * 0.5)).length()
	var mouth := (tun - 1.0) * 3.4 + tz
	return _smin(_smin(main, alcove, 1.2), mouth, 1.6)

static func _smin(a: float, b: float, k: float) -> float:
	var h := maxf(k - absf(a - b), 0.0) / k
	return minf(a, b) - h * h * k * 0.25

func bake() -> void:
	grid.resize(N * N)
	var task := WorkerThreadPool.add_group_task(_bake_row, N, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)

	density.resize(PNX * PNY * PNZ)
	patch_floor.resize(PNX * PNZ)
	patch_roof.resize(PNX * PNZ)
	task = WorkerThreadPool.add_group_task(_bake_slice, PNZ, -1, true)
	WorkerThreadPool.wait_for_group_task_completion(task)

func _bake_row(j: int) -> void:
	for i in N:
		grid[j * N + i] = raw_height(i - HALF, j - HALF)

func _bake_slice(k: int) -> void:
	var z := PZ0 + k * CELL
	for i in PNX:
		var x := PX0 + i * CELL
		var h := surface_at(x, z)
		var gx := surface_at(x + 0.5, z) - surface_at(x - 0.5, z)
		var gz := surface_at(x, z + 0.5) - surface_at(x, z - 0.5)
		var g2 := gx * gx + gz * gz
		var inv := 1.0 / sqrt(1.0 + g2)
		var edge := minf(minf(x - PX0, PX1 - x), minf(z - PZ0, PZ1 - z))
		var rough := smoothstep(0.35, 1.2, g2) * smoothstep(2.0, 5.0, edge)
		var fl := cave_floor(x, z)
		var hidden := z > -36.5
		for j in PNY:
			var y := PY0 + j * CELL
			var solid := (y - h) * inv
			if rough > 0.0 and absf(solid) < 2.5:
				solid += rough * (n_rock.get_noise_3d(x, y * 1.7, z) * 1.3 + 0.35 * sin(y * 2.6 + x * 0.3))
			var cav := 100.0
			if not hidden or h > fl + 0.4:
				cav = cavity(x, y, z)
				if cav < 2.5:
					cav += n_rock.get_noise_3d(x * 0.8, y * 0.9, z * 0.8) * 1.15 * smoothstep(0.2, 2.2, y - fl + 0.4)
				cav = maxf(cav, fl - y)
			density[(k * PNY + j) * PNX + i] = maxf(solid, -cav)
		patch_floor[k * PNX + i] = _floor_of(i, k, fl, h)
		patch_roof[k * PNX + i] = 1 if _covered(i, k, fl) else 0

## Height of the walkable surface in a patch column, or -1000 when the column is solid hill at head height.
func _floor_of(i: int, k: int, fl: float, h: float) -> float:
	var start := int((fl + 1.5 - PY0) / CELL)
	var base := k * PNY * PNX + i
	if density[base + start * PNX] <= 0.0:
		return -1000.0
	for j in range(start, 0, -1):
		var a := density[base + (j - 1) * PNX]
		if a <= 0.0:
			var b := density[base + j * PNX]
			return PY0 + (j - 1 + a / (a - b)) * CELL
	return h

func _covered(i: int, k: int, fl: float) -> bool:
	var start := int((fl + 1.5 - PY0) / CELL)
	if density[(k * PNY + start) * PNX + i] <= 0.0:
		return false
	for j in range(start + 1, PNY):
		if density[(k * PNY + j) * PNX + i] <= 0.0:
			return true
	return false

func has_roof(x: float, z: float) -> bool:
	return in_patch(x, z) and patch_roof[roundi((z - PZ0) / CELL) * PNX + roundi((x - PX0) / CELL)] == 1

## Outer surface interpolated on the same triangles the mesh uses.
func surface_at(x: float, z: float) -> float:
	var fx := clampf(x + HALF, 0.0, N - 1.001)
	var fz := clampf(z + HALF, 0.0, N - 1.001)
	var i := int(fx)
	var j := int(fz)
	fx -= i
	fz -= j
	var o := j * N + i
	if fx + fz <= 1.0:
		return grid[o] + (grid[o + 1] - grid[o]) * fx + (grid[o + N] - grid[o]) * fz
	return grid[o + N + 1] + (grid[o + N] - grid[o + N + 1]) * (1.0 - fx) + (grid[o + 1] - grid[o + N + 1]) * (1.0 - fz)

func height_at(x: float, z: float) -> float:
	if x > PX0 + 1 and x < PX1 - 1 and z > PZ0 + 1 and z < PZ1 - 1:
		var fx := (x - PX0) / CELL
		var fz := (z - PZ0) / CELL
		var i := int(fx)
		var j := int(fz)
		fx -= i
		fz -= j
		var sum := 0.0
		var weight := 0.0
		for c in 4:
			var v := patch_floor[(j + (c >> 1)) * PNX + i + (c & 1)]
			if v > -999.0:
				var w := (fx if c & 1 else 1.0 - fx) * (fz if c >> 1 else 1.0 - fz)
				sum += v * w
				weight += w
		if weight > 0.35:
			return sum / weight
	return surface_at(x, z)

## Clear radius around a point at chest height, used to keep paths and props away from the cave walls.
func cave_clear(x: float, z: float, y := FLOOR_Y + 1.2) -> float:
	var i := clampi(roundi((x - PX0) / CELL), 0, PNX - 1)
	var k := clampi(roundi((z - PZ0) / CELL), 0, PNZ - 1)
	var j := clampi(roundi((y - PY0) / CELL), 0, PNY - 1)
	return density[(k * PNY + j) * PNX + i]

func in_patch(x: float, z: float) -> bool:
	return x > PX0 + 1 and x < PX1 - 1 and z > PZ0 + 1 and z < PZ1 - 1

func slope_at(x: float, z: float) -> float:
	var gx := surface_at(x + 0.7, z) - surface_at(x - 0.7, z)
	var gz := surface_at(x, z + 0.7) - surface_at(x, z - 0.7)
	return sqrt(gx * gx + gz * gz) / 1.4

func forest(x: float, z: float) -> float:
	var f := smoothstep(-0.12, 0.3, n_forest.get_noise_2d(x, z) + 0.05)
	var r := maxf(absf(x), absf(z))
	f = maxf(f, smoothstep(88.0, 112.0, r) * 0.95)
	f *= smoothstep(3.0, 10.0, river_dist(x, z) - river_half(x))
	f *= smoothstep(12.0, 26.0, Vector2(x, z + 33.0).length())
	f *= smoothstep(14.0, 30.0, Vector2(x + 48.0, (z - 42.0) * 1.1).length())
	return f

func path_mask(x: float, z: float) -> float:
	var t := clampf((z + 38.0) / 34.0, 0.0, 1.0)
	var px := 2.5 * sin(t * 5.0) + t * t * 14.0
	var d := absf(x - px) + (0.0 if z > -39.0 and z < -3.0 else 50.0)
	var p := (1.0 - smoothstep(0.5, 1.9, d + n_mid.get_noise_2d(x * 5.0, z * 5.0))) * 0.9
	var yard := 1.0 - smoothstep(4.0, 10.0, Vector2(x, (z + 36.0) * 1.2).length() + n_mid.get_noise_2d(x * 3.0, z * 3.0) * 4.0)
	return clampf(maxf(p, yard), 0.0, 1.0)

func normal_at(x: int, z: int) -> Vector3:
	var i := x + HALF
	var j := z + HALF
	var o := j * N + i
	var l := grid[o - 1] if i > 0 else grid[o]
	var r := grid[o + 1] if i < N - 1 else grid[o]
	var u := grid[o - N] if j > 0 else grid[o]
	var d := grid[o + N] if j < N - 1 else grid[o]
	return Vector3(l - r, 2.0, u - d).normalized()

func build_chunk(cx: int, cz: int, size: int) -> ArrayMesh:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	var x0 := cx * size
	var z0 := cz * size
	for j in range(z0, z0 + size + 1):
		for i in range(x0, x0 + size + 1):
			var o := j * N + i
			verts.append(Vector3(i - HALF, grid[o], j - HALF))
			normals.append(normal_at(i - HALF, j - HALF))
			colors.append(Color(1, 0, 0))
	var row := size + 1
	for j in size:
		for i in size:
			var wx := x0 + i - HALF
			var wz := z0 + j - HALF
			if wx >= PX0 + 1 and wx < PX1 - 1 and wz >= PZ0 + 1 and wz < PZ1 - 1 or holes.has(Vector2i(wx, wz)):
				continue
			var a := j * row + i
			idx.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	return _mesh(verts, normals, colors, idx)

func _mesh(verts: PackedVector3Array, normals: PackedVector3Array, colors: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	if not idx.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## Horizon ring: one non-uniform grid that gets coarser with distance.
func build_far() -> ArrayMesh:
	var axis: Array[float] = []
	var c := 143.0
	var step := 3.5
	var pos: Array[float] = []
	while c < 760.0:
		pos.append(c)
		c += step
		step = minf(step * 1.09, 17.0)
	for i in range(pos.size() - 1, -1, -1):
		axis.append(-pos[i])
	for i in range(1, 36):
		axis.append(-143.0 + i * 286.0 / 36.0)
	for v in pos:
		axis.append(v)
	var n := axis.size()
	var h := PackedFloat32Array()
	h.resize(n * n)
	for j in n:
		for i in n:
			if absf(axis[i]) >= 143.0 or absf(axis[j]) >= 143.0:
				var r := maxf(absf(axis[i]), absf(axis[j]))
				h[j * n + i] = raw_height(axis[i], axis[j]) - 1.2 * (1.0 - smoothstep(150.0, 158.0, r))
	for blur in 2:
		var src := h.duplicate()
		for j in range(1, n - 1):
			for i in range(1, n - 1):
				if maxf(absf(axis[i]), absf(axis[j])) > 165.0:
					var o := j * n + i
					h[o] = src[o] * 0.4 + (src[o - 1] + src[o + 1] + src[o - n] + src[o + n]) * 0.15
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			verts.append(Vector3(axis[i], h[j * n + i], axis[j]))
			var i0 := maxi(i - 1, 0)
			var i1 := mini(i + 1, n - 1)
			var j0 := maxi(j - 1, 0)
			var j1 := mini(j + 1, n - 1)
			var dx := (h[j * n + i1] - h[j * n + i0]) / (axis[i1] - axis[i0])
			var dz := (h[j1 * n + i] - h[j0 * n + i]) / (axis[j1] - axis[j0])
			normals.append(Vector3(-dx, 1.0, -dz).normalized())
			colors.append(Color(1, 0, 0))
	for j in n - 1:
		for i in n - 1:
			if absf(axis[i]) <= 143.0 and absf(axis[i + 1]) <= 143.0 and absf(axis[j]) <= 143.0 and absf(axis[j + 1]) <= 143.0:
				continue
			var a := j * n + i
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	return _mesh(verts, normals, colors, idx)

## Surface nets over the baked density: hill skin, mouth, walls, floor and ceiling as one closed surface.
func build_cave() -> ArrayMesh:
	var cx := PNX - 1
	var cy := PNY - 1
	var cz := PNZ - 1
	var ids := PackedInt32Array()
	ids.resize(cx * cy * cz)
	ids.fill(-1)
	var verts := PackedVector3Array()
	var colors := PackedColorArray()
	var sy := PNX
	var sz := PNX * PNY
	var corner := PackedInt32Array([0, 1, sy, sy + 1, sz, sz + 1, sz + sy, sz + sy + 1])
	var edges := PackedInt32Array([0, 1, 2, 3, 4, 5, 6, 7, 0, 2, 1, 3, 4, 6, 5, 7, 0, 4, 1, 5, 2, 6, 3, 7])
	for k in cz:
		for j in cy:
			var o := k * sz + j * sy
			for i in cx:
				var p := o + i
				var s := density[p] <= 0.0
				if s == (density[p + 1] <= 0.0) and s == (density[p + sy] <= 0.0) and s == (density[p + sy + 1] <= 0.0) \
						and s == (density[p + sz] <= 0.0) and s == (density[p + sz + 1] <= 0.0) \
						and s == (density[p + sz + sy] <= 0.0) and s == (density[p + sz + sy + 1] <= 0.0):
					continue
				var sum := Vector3.ZERO
				var cnt := 0
				for e in 12:
					var a := edges[e * 2]
					var b := edges[e * 2 + 1]
					var da := density[p + corner[a]]
					var db := density[p + corner[b]]
					if (da <= 0.0) != (db <= 0.0):
						var t := da / (da - db)
						sum += Vector3(a & 1, (a >> 1) & 1, a >> 2).lerp(Vector3(b & 1, (b >> 1) & 1, b >> 2), t)
						cnt += 1
				var v := sum / cnt
				var w := Vector3(PX0 + (i + v.x) * CELL, PY0 + (j + v.y) * CELL, PZ0 + (k + v.z) * CELL)
				var edge := minf(minf(w.x - PX0, PX1 - w.x), minf(w.z - PZ0, PZ1 - w.z))
				if edge < 1.6:
					w.y = surface_at(w.x, w.z) + 0.004
				ids[k * cx * cy + j * cx + i] = verts.size()
				verts.append(w)
				var inside := cavity(w.x, w.y, w.z) < 1.3 and w.z < -36.0 and surface_at(w.x, w.z) > w.y + 0.8
				var sky := smoothstep(-52.0, -38.5, w.z) if inside else 1.0
				colors.append(Color(sky, 1.0 if inside else 0.0, 0.0))
	var idx := PackedInt32Array()
	var ry := cx
	var rz := cx * cy
	for k in range(1, cz):
		for j in range(1, cy):
			for i in range(1, cx):
				var p := k * sz + j * sy + i
				var s := density[p] <= 0.0
				var c := k * rz + j * ry + i
				if s != (density[p + 1] <= 0.0):
					_quad(idx, ids[c], ids[c - ry], ids[c - ry - rz], ids[c - rz], s)
				if s != (density[p + sy] <= 0.0):
					_quad(idx, ids[c], ids[c - rz], ids[c - rz - 1], ids[c - 1], s)
				if s != (density[p + sz] <= 0.0):
					_quad(idx, ids[c], ids[c - 1], ids[c - 1 - ry], ids[c - ry], s)
	var normals := PackedVector3Array()
	normals.resize(verts.size())
	for t in range(0, idx.size(), 3):
		var a := verts[idx[t]]
		var nrm := (verts[idx[t + 2]] - a).cross(verts[idx[t + 1]] - a)
		normals[idx[t]] += nrm
		normals[idx[t + 1]] += nrm
		normals[idx[t + 2]] += nrm
	for i in normals.size():
		var v := verts[i]
		var edge := minf(minf(v.x - PX0, PX1 - v.x), minf(v.z - PZ0, PZ1 - v.z))
		if edge < 1.6:
			normals[i] = Vector3(surface_at(v.x - 1, v.z) - surface_at(v.x + 1, v.z), 2.0, surface_at(v.x, v.z - 1) - surface_at(v.x, v.z + 1))
		normals[i] = normals[i].normalized()
	return _mesh(verts, normals, colors, idx)

func _quad(idx: PackedInt32Array, a: int, b: int, c: int, d: int, flip: bool) -> void:
	if flip:
		idx.append_array([a, c, b, a, d, c])
	else:
		idx.append_array([a, b, c, a, c, d])

func build_mask() -> Image:
	var bytes := PackedByteArray()
	bytes.resize(N * N * 4)
	for j in N:
		for i in N:
			var x := float(i - HALF)
			var z := float(j - HALF)
			var h := grid[j * N + i]
			var o := (j * N + i) * 4
			var fo := forest(x, z)
			var path := path_mask(x, z)
			var inside := 1.0 if z < -36.0 and in_patch(x, z) and patch_floor[int((z - PZ0) / CELL) * PNX + int((x - PX0) / CELL)] > -999.0 else 0.0
			var slope := slope_at(x, z)
			var grass := smoothstep(0.3, 0.8, h) * (1.0 - smoothstep(0.55, 0.95, slope)) * (1.0 - path) * (1.0 - inside)
			var patchy := smoothstep(-0.55, 0.15, n_mid.get_noise_2d(x * 1.7 + 90.0, z * 1.7))
			bytes[o] = int(255.0 * clampf(grass * (1.0 - fo * 0.72) * lerpf(0.55, 1.0, patchy), 0.0, 1.0))
			bytes[o + 1] = int(255.0 * clampf(fo * grass, 0.0, 1.0))
			bytes[o + 2] = int(255.0 * path)
			var bloom := smoothstep(0.05, 0.45, n_forest.get_noise_2d(x * 2.0 + 500.0, z * 2.0))
			bytes[o + 3] = int(255.0 * clampf(grass * (1.0 - fo) * bloom, 0.0, 1.0))
	return Image.create_from_data(N, N, false, Image.FORMAT_RGBA8, bytes)

func build_height_image() -> Image:
	var img := Image.create_from_data(N, N, false, Image.FORMAT_RF, grid.to_byte_array())
	img.convert(Image.FORMAT_RH)
	return img
