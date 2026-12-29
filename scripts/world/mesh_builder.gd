extends RefCounted
## Small helper collecting triangles for ArrayMesh surfaces.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var uvs := PackedVector2Array()
var colors := PackedColorArray()
var idx := PackedInt32Array()

func vert(p: Vector3, n: Vector3, uv := Vector2.ZERO, c := Color.WHITE) -> int:
	verts.append(p)
	normals.append(n)
	uvs.append(uv)
	colors.append(c)
	return verts.size() - 1

func tri(a: int, b: int, c: int) -> void:
	idx.append(a)
	idx.append(b)
	idx.append(c)

func quad(a: int, b: int, c: int, d: int) -> void:
	idx.append_array([a, b, c, a, c, d])

func tube(path: PackedVector3Array, radii: PackedFloat32Array, sides := 7, color := Color.WHITE, cap := true) -> void:
	var length := 0.0
	var prev := -1
	for i in path.size():
		var dir := (path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]).normalized()
		var side := dir.cross(Vector3.FORWARD if absf(dir.z) < 0.8 else Vector3.UP).normalized()
		var up := side.cross(dir)
		if i > 0:
			length += path[i].distance_to(path[i - 1])
		var start := verts.size()
		for s in sides + 1:
			var a := TAU * s / sides
			var n := side * cos(a) + up * sin(a)
			vert(path[i] + n * radii[i], n, Vector2(float(s) / sides, length), color)
		if prev >= 0:
			for s in sides:
				quad(prev + s, prev + s + 1, start + s + 1, start + s)
		prev = start
	if cap:
		for e: int in [0, path.size() - 1]:
			var dir := (path[1] - path[0]).normalized() * (-1.0 if e == 0 else 1.0)
			var c := vert(path[e], dir, Vector2(0.5, 0.0), color)
			var ring := e * (sides + 1)
			var base := c - path.size() * (sides + 1) + ring if e == 0 else c - (sides + 1) - 1
			for s in sides:
				if e == 0:
					tri(c, base + s + 1, base + s)
				else:
					tri(c, base + s, base + s + 1)

func card(center: Vector3, right: Vector3, up: Vector3, n: Vector3, c: Color) -> void:
	var a := vert(center - right - up, n, Vector2(0, 1), c)
	var b := vert(center + right - up, n, Vector2(1, 1), c)
	var d := vert(center + right + up, n, Vector2(1, 0), c)
	var e := vert(center - right + up, n, Vector2(0, 0), c)
	quad(a, e, d, b)

func ball(center: Vector3, radius: Vector3, c := Color.WHITE, rings := 5, sides := 7) -> void:
	var start := verts.size()
	for j in rings + 1:
		var v := PI * j / rings
		for s in sides + 1:
			var a := TAU * s / sides
			var n := Vector3(sin(v) * cos(a), cos(v), sin(v) * sin(a))
			vert(center + n * radius, n, Vector2(float(s) / sides, float(j) / rings), c)
	for j in rings:
		for s in sides:
			var o := start + j * (sides + 1) + s
			quad(o, o + 1, o + sides + 2, o + sides + 1)

func commit(mesh: ArrayMesh, material: Material) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = colors
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
