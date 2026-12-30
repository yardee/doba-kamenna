extends RefCounted
## Hand-drawn pictograms in a 100x100 space.
const INK := Color("1f1813")

static var _smooth_cache := {}

static func draw(ci: CanvasItem, id: String, rect: Rect2, alpha := 1.0) -> void:
	ci.draw_set_transform(rect.position, 0.0, rect.size / 100.0)
	_paint(ci, id, alpha)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

static func _pts(flat: Array) -> PackedVector2Array:
	var p := PackedVector2Array()
	for i in range(0, flat.size(), 2):
		p.append(Vector2(flat[i], flat[i + 1]))
	return p

## Closed Catmull-Rom curve through the points.
static func smooth(flat: Array, steps := 6) -> PackedVector2Array:
	var key := hash(flat)
	if _smooth_cache.has(key):
		return _smooth_cache[key]
	var p := _pts(flat)
	var out := PackedVector2Array()
	var n := p.size()
	for i in n:
		for s in steps:
			out.append(p[i].cubic_interpolate(p[(i + 1) % n], p[(i - 1 + n) % n], p[(i + 2) % n], float(s) / steps))
	_smooth_cache[key] = out
	return out

static func _fill(ci: CanvasItem, p: PackedVector2Array, c: Color, w := 4.0) -> void:
	ci.draw_colored_polygon(p, c)
	if w > 0.0:
		var closed := p.duplicate()
		closed.append(p[0])
		closed.append(p[1])
		ci.draw_polyline(closed, Color(INK, c.a), w, true)

static func _blob(ci: CanvasItem, flat: Array, c: Color, w := 4.0) -> void:
	_fill(ci, smooth(flat), c, w)

static func _poly(ci: CanvasItem, flat: Array, c: Color, w := 4.0) -> void:
	_fill(ci, _pts(flat), c, w)

static func _stroke(ci: CanvasItem, flat: Array, c: Color, w: float, outline := 4.0) -> void:
	var p := _pts(flat)
	if outline > 0.0:
		ci.draw_polyline(p, Color(INK, c.a), w + outline * 2.0, true)
		ci.draw_circle(p[0], w * 0.5 + outline, Color(INK, c.a), true, -1.0, true)
		ci.draw_circle(p[p.size() - 1], w * 0.5 + outline, Color(INK, c.a), true, -1.0, true)
	ci.draw_polyline(p, c, w, true)
	for i in p.size():
		ci.draw_circle(p[i], w * 0.5, c, true, -1.0, true)

static func _dot(ci: CanvasItem, x: float, y: float, r: float, c: Color, outline := 4.0) -> void:
	if outline > 0.0:
		ci.draw_circle(Vector2(x, y), r + outline * 0.6, Color(INK, c.a), true, -1.0, true)
	ci.draw_circle(Vector2(x, y), r, c, true, -1.0, true)

static func _line(ci: CanvasItem, flat: Array, c: Color, w := 3.0) -> void:
	ci.draw_polyline(_pts(flat), c, w, true)

static func _flame(ci: CanvasItem, x: float, y: float, s: float, a: float) -> void:
	var shape := func(k: float) -> Array:
		var out := []
		for v in [[0, -46], [7, -28], [20, -14], [25, 8], [15, 27], [0, 32], [-15, 27], [-25, 9], [-19, -8], [-10, -13], [-7, -30]]:
			out.append(x + v[0] * s * k)
			out.append(y + 8.0 * s * (1.0 - k) * 2.0 + v[1] * s * k)
		return out
	_blob(ci, shape.call(1.0), Color("cf4f1e", a))
	_blob(ci, shape.call(0.68), Color("ee9130", a), 0.0)
	_blob(ci, shape.call(0.36), Color("ffdf87", a), 0.0)

static func _paint(ci: CanvasItem, id: String, a: float) -> void:
	match id:
		"klacek":
			_stroke(ci, [52, 50, 76, 40], Color("8f673b", a), 6)
			_stroke(ci, [16, 84, 40, 60, 56, 46, 84, 14], Color("9b7040", a), 9)
			_line(ci, [22, 76, 42, 56, 58, 41, 78, 19], Color("c99b60", a), 2.5)
		"drevo":
			for l in [[8, 60], [22, 34]]:
				var x: float = l[0]
				var y: float = l[1]
				_poly(ci, [x + 10, y - 2, x + 62, y - 14, x + 68, y + 12, x + 13, y + 26], Color("6e4828", a))
				_line(ci, [x + 24, y + 3, x + 60, y - 6], Color("9a6c40", a), 3)
				_line(ci, [x + 26, y + 14, x + 62, y + 5], Color("4c301a", a), 3)
				_dot(ci, x + 11, y + 12, 14, Color("d3a566", a))
				ci.draw_arc(Vector2(x + 11, y + 12), 8.5, 0, TAU, 20, Color("93683a", a), 2.5, true)
				ci.draw_arc(Vector2(x + 11, y + 12), 3.5, 0, TAU, 14, Color("93683a", a), 2.5, true)
		"kamen":
			_poly(ci, [12, 66, 20, 38, 44, 20, 72, 26, 90, 52, 84, 76, 54, 86, 26, 82], Color("8d877b", a))
			_poly(ci, [20, 38, 44, 20, 72, 26, 56, 44], Color("b5ae9f", a), 0)
			_poly(ci, [56, 44, 90, 52, 84, 76, 54, 86], Color("6c675e", a), 0)
			_line(ci, [20, 38, 56, 44, 72, 26], Color(INK, 0.5 * a), 2.5)
			_line(ci, [56, 44, 54, 86], Color(INK, 0.5 * a), 2.5)
		"pazourek":
			_poly(ci, [22, 76, 30, 40, 56, 12, 78, 34, 82, 62, 56, 88], Color("474d57", a))
			_poly(ci, [30, 40, 56, 12, 54, 46, 40, 62], Color("7f8a97", a), 0)
			_poly(ci, [54, 46, 78, 34, 82, 62, 62, 66], Color("5e6773", a), 0)
			_line(ci, [56, 12, 54, 46, 62, 66, 56, 88], Color("b9c4cc", a), 2.5)
			_line(ci, [40, 62, 54, 46, 78, 34], Color("b9c4cc", 0.7 * a), 2)
		"vlakno":
			for i in 6:
				var x := 26.0 + i * 9.6
				_stroke(ci, [x - 4, 12, 40 + i * 4, 48, x - 6 + i * 2, 88], Color("a8a65a", a) if i % 2 == 0 else Color("c9c27a", a), 5, 2.5)
			_stroke(ci, [33, 46, 67, 46], Color("7d6a35", a), 6, 3)
			_stroke(ci, [33, 54, 67, 54], Color("7d6a35", a), 6, 3)
		"kuze":
			_blob(ci, [50, 12, 62, 20, 86, 12, 80, 34, 76, 52, 88, 80, 68, 76, 50, 88, 32, 76, 12, 80, 24, 52, 20, 34, 14, 12, 38, 20], Color("9c6b43", a))
			_blob(ci, [50, 26, 66, 32, 66, 54, 62, 68, 50, 74, 38, 68, 34, 54, 34, 32], Color("c39263", a), 0)
			for p in [[44, 40], [56, 46], [46, 54], [55, 60]]:
				_line(ci, [p[0], p[1], p[0] - 3, p[1] + 7], Color("8a5c37", a), 2.5)
		"kost":
			_stroke(ci, [30, 70, 70, 30], Color("e6dcc3", a), 14)
			for p in [[20, 68], [32, 80], [68, 20], [80, 32]]:
				_dot(ci, p[0], p[1], 10.5, Color("e6dcc3", a))
			_stroke(ci, [27, 73, 73, 27], Color("e6dcc3", a), 13, 0)
			_line(ci, [38, 58, 62, 34], Color("fff9ea", a), 3)
		"bobule":
			_stroke(ci, [50, 14, 46, 34, 32, 52], Color("6b7a35", a), 4, 2.5)
			_stroke(ci, [46, 34, 66, 48], Color("6b7a35", a), 4, 2.5)
			_blob(ci, [50, 20, 64, 8, 88, 10, 78, 28, 60, 30], Color("7c9440", a))
			for p in [[30, 56], [66, 52], [48, 76]]:
				_dot(ci, p[0], p[1], 16, Color("a8263d", a))
				_dot(ci, p[0] - 5, p[1] - 6, 4.5, Color("ec8f93", a), 0)
		"maso":
			_blob(ci, [14, 46, 28, 22, 56, 18, 82, 30, 88, 54, 70, 74, 48, 72, 34, 84, 18, 74], Color("e8c9ad", a))
			_blob(ci, [22, 48, 34, 30, 56, 26, 76, 36, 79, 53, 66, 65, 46, 63, 32, 74, 25, 66], Color("b8433a", a), 0)
			_dot(ci, 56, 44, 8, Color("f1e6cf", a), 2.5)
			_line(ci, [32, 52, 44, 52], Color("e08d80", a), 3)
			_line(ci, [58, 60, 70, 50], Color("e08d80", a), 3)
		"maso_pecene", "food":
			_stroke(ci, [66, 66, 84, 84], Color("e9dec4", a), 8)
			_dot(ci, 88, 80, 6, Color("e9dec4", a))
			_dot(ci, 80, 88, 6, Color("e9dec4", a))
			_stroke(ci, [66, 66, 83, 83], Color("e9dec4", a), 8, 0)
			_blob(ci, [18, 22, 40, 12, 62, 24, 74, 48, 72, 68, 54, 74, 32, 64, 16, 44], Color("8a4820", a))
			_blob(ci, [26, 26, 40, 20, 54, 28, 58, 40, 40, 38, 26, 42], Color("c97a38", a), 0)
			_line(ci, [40, 56, 56, 62], Color("4e2510", a), 4)
			_line(ci, [52, 50, 64, 56], Color("4e2510", a), 4)
		"ryba", "fish":
			_fish(ci, Color("8fa9b5", a), Color("cfdee2", a), Color("5b7480", a))
		"ryba_pecena":
			_stroke(ci, [10, 90, 90, 10], Color("8f673b", a), 5)
			_fish(ci, Color("b98042", a), Color("e0b374", a), Color("5f3713", a))
		"klin":
			_blob(ci, [50, 8, 66, 28, 76, 56, 68, 82, 50, 91, 32, 82, 24, 56, 34, 28], Color("5b616a", a))
			_poly(ci, [50, 12, 44, 40, 34, 32], Color("98a1ab", a), 0)
			_poly(ci, [50, 12, 64, 32, 44, 40], Color("7b848f", a), 0)
			_poly(ci, [44, 40, 28, 58, 34, 34], Color("828b96", a), 0)
			_poly(ci, [44, 40, 64, 32, 72, 58, 52, 66], Color("6b737d", a), 0)
			_poly(ci, [44, 40, 52, 66, 34, 78, 28, 58], Color("727a85", a), 0)
			_line(ci, [50, 12, 44, 40, 52, 66, 50, 88], Color("c3ccd3", a), 2.5)
			_line(ci, [28, 58, 44, 40, 64, 32], Color("c3ccd3", 0.7 * a), 2)
			_line(ci, [34, 78, 52, 66, 72, 58], Color("c3ccd3", 0.7 * a), 2)
		"sekera":
			_stroke(ci, [24, 90, 46, 52, 62, 16], Color("8f673b", a), 9)
			_poly(ci, [40, 24, 74, 18, 92, 26, 94, 48, 82, 56, 66, 46, 42, 42], Color("868b8d", a))
			_poly(ci, [74, 18, 92, 26, 94, 48, 82, 56, 80, 36], Color("b9bfc0", a), 0)
			_line(ci, [44, 32, 78, 34, 80, 54], Color(INK, 0.4 * a), 2.5)
			_stroke(ci, [44, 22, 64, 44], Color("c2b36f", a), 4.5, 2)
			_stroke(ci, [62, 22, 46, 44], Color("c2b36f", a), 4.5, 2)
		"ostep":
			_stroke(ci, [12, 90, 66, 34], Color("a57b4a", a), 7)
			_line(ci, [16, 84, 62, 37], Color("d3a871", a), 2)
			_poly(ci, [62, 28, 92, 8, 73, 38, 66, 42, 58, 35], Color("6d7681", a))
			_line(ci, [64, 36, 88, 12], Color("c3ccd3", a), 2.5)
			_stroke(ci, [52, 40, 61, 49], Color("c2b36f", a), 4, 2)
			_stroke(ci, [57, 35, 66, 44], Color("c2b36f", a), 4, 2)
		"harpuna":
			_stroke(ci, [12, 90, 54, 46], Color("96693d", a), 7)
			_poly(ci, [50, 42, 62, 32, 58, 24, 70, 24, 78, 18, 75, 10, 92, 8, 90, 25, 82, 22, 76, 30, 76, 42, 68, 38, 58, 50], Color("e4d9bd", a))
			_stroke(ci, [44, 46, 54, 56], Color("c2b36f", a), 4, 2)
			_stroke(ci, [50, 41, 59, 50], Color("c2b36f", a), 4, 2)
		"pochoden":
			_stroke(ci, [30, 92, 52, 50], Color("8f673b", a), 8)
			_stroke(ci, [44, 60, 56, 40], Color("b3a45c", a), 17)
			_line(ci, [40, 52, 60, 58], Color("6f6430", a), 3)
			_line(ci, [44, 42, 64, 48], Color("6f6430", a), 3)
			_flame(ci, 62, 32, 0.62, a)
		"hul":
			_stroke(ci, [80, 12, 62, 36, 40, 62, 26, 80], Color("9b7040", a), 9)
			_poly(ci, [34, 62, 44, 71, 26, 92, 12, 95, 16, 82], Color("d8b27a", a))
			_line(ci, [38, 68, 18, 91], Color("a57b4a", a), 2.5)
			_line(ci, [76, 18, 60, 39, 44, 58], Color("c99b60", a), 2.5)
			_stroke(ci, [64, 24, 74, 33], Color("c2b36f", a), 4, 2)
			_stroke(ci, [59, 30, 69, 39], Color("c2b36f", a), 4, 2)
		"plast":
			_blob(ci, [36, 16, 50, 24, 64, 16, 78, 34, 88, 78, 68, 90, 50, 82, 32, 90, 12, 78, 22, 34], Color("7d5a3a", a))
			_blob(ci, [34, 12, 50, 26, 66, 12, 74, 26, 62, 38, 50, 40, 38, 38, 26, 26], Color("c8a677", a))
			_line(ci, [50, 42, 50, 78], Color("4a3220", a), 3.5)
			for p in [[30, 52], [38, 66], [26, 70], [64, 54], [72, 68], [60, 72]]:
				_line(ci, [p[0], p[1], p[0] - 2, p[1] + 9], Color("a88257", a), 3)
		"vak":
			_blob(ci, [30, 34, 42, 28, 58, 28, 70, 34, 84, 62, 74, 86, 50, 90, 26, 86, 16, 62], Color("8a5a31", a))
			_blob(ci, [34, 14, 50, 20, 66, 14, 62, 30, 50, 32, 38, 30], Color("b07c49", a))
			_stroke(ci, [35, 33, 65, 33], Color("d5c07a", a), 5, 2.5)
			_line(ci, [32, 54, 28, 70], Color("c08d57", a), 4)
			for x in [44, 52, 60]:
				_line(ci, [x, 58, x + 4, 66], Color("d5c07a", a), 3)
		"health":
			_blob(ci, [50, 30, 60, 17, 76, 14, 89, 26, 87, 46, 70, 68, 50, 88, 30, 68, 13, 46, 11, 26, 24, 14, 40, 17], Color("bf3a28", a))
			_blob(ci, [22, 30, 28, 23, 36, 24, 30, 32, 24, 42], Color("ee9a80", a), 0)
		"water":
			_blob(ci, [50, 8, 62, 30, 76, 52, 74, 76, 50, 91, 26, 76, 24, 52, 38, 30], Color("4f93a8", a))
			_blob(ci, [36, 56, 42, 50, 41, 66, 48, 78, 37, 72], Color("c1e3ea", a), 0)
		"warmth", "ohen":
			_flame(ci, 50, 54, 1.05, a)
		"stamina":
			for l in [[22, 30, 62, 30, 72, 20, 62, 12, 53, 19], [12, 50, 76, 50, 88, 39, 78, 29, 68, 37], [26, 70, 58, 70, 68, 80, 58, 89, 49, 82]]:
				_stroke(ci, l, Color("d9d2b4", a), 7, 3.5)
		"sun":
			for i in 10:
				var d := Vector2.from_angle(i * TAU / 10.0)
				ci.draw_line(Vector2(50, 50) + d * 31, Vector2(50, 50) + d * 45, Color("e8a43c", a), 6, true)
			_dot(ci, 50, 50, 23, Color("f0b34a", a))
			ci.draw_arc(Vector2(50, 50), 12, 0, TAU, 24, Color("b4602a", a), 4, true)
			_dot(ci, 50, 50, 4, Color("b4602a", a), 0)
		"moon", "odpocinek":
			_blob(ci, [60, 10, 34, 20, 22, 48, 34, 78, 62, 90, 84, 78, 60, 70, 48, 48, 56, 24], Color("dfe3d6", a))
			_dot(ci, 34, 50, 4, Color("aeb5ab", a), 0)
			_dot(ci, 45, 74, 5, Color("aeb5ab", a), 0)
		"snow":
			for i in 6:
				var d := Vector2.from_angle(i * TAU / 6.0 + PI / 6.0)
				var o := d.orthogonal()
				var c := Vector2(50, 50)
				ci.draw_line(c, c + d * 42, Color("d6eaf0", a), 6, true)
				ci.draw_line(c + d * 24, c + d * 34 + o * 11, Color("d6eaf0", a), 5, true)
				ci.draw_line(c + d * 24, c + d * 34 - o * 11, Color("d6eaf0", a), 5, true)
		"nasleduj":
			_blob(ci, [44, 90, 32, 82, 34, 62, 28, 42, 40, 30, 58, 32, 66, 46, 58, 62, 58, 82], Color("d9953a", a))
			for p in [[32, 22, 7.5], [45, 15, 6.5], [56, 16, 5.5], [65, 21, 5], [72, 29, 4.5]]:
				_dot(ci, p[0], p[1], p[2], Color("d9953a", a))
		"sber":
			_paint(ci, "bobule", a)
		"lov":
			_paint(ci, "ostep", a)
		"ryby":
			_paint(ci, "ryba", a)
		"death":
			_blob(ci, [50, 10, 76, 18, 86, 42, 76, 62, 68, 68, 66, 86, 50, 89, 34, 86, 32, 68, 24, 62, 14, 42, 24, 18], Color("e0d5ba", a))
			_dot(ci, 35, 46, 10, Color(INK, a), 0)
			_dot(ci, 65, 46, 10, Color(INK, a), 0)
			_poly(ci, [50, 56, 56, 68, 44, 68], Color(INK, a), 0)
			for x in [42, 50, 58]:
				_line(ci, [x, 76, x, 87], Color(INK, a), 3)
		"check":
			_stroke(ci, [18, 54, 40, 78, 84, 20], Color("9db35c", a), 12, 4)
		_:
			_blob(ci, [20, 50, 34, 22, 66, 18, 84, 48, 68, 82, 32, 80], Color("8d877b", a))

static func _fish(ci: CanvasItem, body: Color, belly: Color, dark: Color) -> void:
	_blob(ci, [10, 56, 24, 38, 48, 32, 68, 42, 92, 24, 88, 50, 92, 74, 68, 60, 46, 72, 22, 68], body)
	_blob(ci, [16, 60, 40, 60, 60, 56, 46, 67, 26, 65], belly, 0)
	_line(ci, [34, 38, 38, 50, 34, 64], dark, 3)
	for p in [[48, 46], [58, 50], [50, 56]]:
		_line(ci, [p[0], p[1], p[0] + 5, p[1] + 3, p[0], p[1] + 6], dark, 2.5)
	_dot(ci, 22, 51, 3.6, INK if body.a == 1.0 else Color(INK, body.a), 0)
