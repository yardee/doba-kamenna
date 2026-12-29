extends RefCounted
## Cave-painting figures and the carved game logo.
const Icons = preload("res://scripts/ui/icons.gd")
const Kit = preload("res://scripts/ui/kit.gd")

const MAMMOTH := [18, 62, 26, 34, 42, 16, 62, 22, 80, 14, 108, 24, 138, 38, 160, 52, 172, 74, 176, 98, 170, 100, 166, 84, 166, 134, 148, 136, 144, 106, 124, 104, 104, 108, 100, 136, 82, 138, 78, 108, 62, 102, 60, 136, 44, 138, 40, 92, 32, 88, 26, 108, 14, 118, 4, 108, 10, 102, 16, 100]
const DEER := [22, 44, 34, 34, 46, 36, 54, 48, 60, 62, 84, 62, 112, 58, 134, 66, 140, 78, 134, 82, 136, 104, 130, 140, 124, 140, 122, 106, 114, 92, 84, 96, 72, 94, 70, 140, 64, 140, 60, 98, 46, 78, 40, 56, 26, 54]
const BISON := [10, 84, 14, 60, 30, 46, 48, 40, 66, 18, 92, 20, 118, 40, 150, 44, 170, 58, 176, 90, 170, 92, 166, 70, 160, 92, 164, 132, 154, 132, 146, 98, 118, 96, 88, 102, 80, 134, 70, 134, 66, 104, 50, 98, 48, 132, 40, 132, 36, 100, 22, 98]

const GLYPHS := {
	"D": [56, [[8, 0, 9, 100], [4, 3, 36, 14, 52, 48, 38, 84, 4, 98]]],
	"O": [60, [[32, -1, 57, 28, 55, 72, 30, 101, 5, 70, 4, 30, 34, 0]]],
	"B": [54, [[8, 0, 9, 100], [4, 3, 42, 16, 38, 38, 8, 47], [8, 47, 50, 62, 46, 86, 4, 98]]],
	"A": [60, [[2, 101, 31, -2], [29, -2, 58, 101], [13, 66, 48, 61]]],
	"K": [54, [[8, -1, 9, 101], [52, 1, 11, 53], [11, 48, 55, 100]]],
	"M": [70, [[4, 101, 12, -2], [10, 0, 36, 60], [36, 60, 60, -1], [58, 0, 67, 101]]],
	"E": [50, [[8, -1, 9, 101], [5, 3, 48, 1], [8, 50, 40, 47], [5, 98, 50, 95]]],
	"N": [58, [[7, 101, 8, -1], [6, 0, 52, 100], [51, 101, 53, -2]]],
	"Á": [60, [[2, 101, 31, -2], [29, -2, 58, 101], [13, 66, 48, 61], [30, -12, 50, -30]]],
	" ": [34, []],
}

static func figure(ci: CanvasItem, kind: String, pos: Vector2, s: float, color: Color, flip := false) -> void:
	ci.draw_set_transform(pos, 0.0, Vector2(-s if flip else s, s))
	match kind:
		"mammoth":
			_shape(ci, MAMMOTH, color)
			ci.draw_polyline(Icons.smooth([22, 78, 8, 92, 0, 84, 0, 84, 8, 94, 24, 82]).slice(0, 14), color, 4.0, true)
			_scratch(ci, [[60, 34, 66, 62], [78, 28, 84, 70], [100, 36, 104, 78], [122, 46, 126, 82], [142, 56, 146, 86]])
			ci.draw_circle(Vector2(36, 50), 2.6, Color(Kit.CHARCOAL, color.a))
		"deer":
			_shape(ci, DEER, color)
			for l in [[38, 36, 34, 20, 20, 8], [34, 22, 44, 8], [28, 14, 30, 0], [44, 38, 52, 22, 68, 12], [52, 24, 48, 6], [60, 17, 64, 2]]:
				ci.draw_polyline(Icons._pts(l), color, 3.4, true)
			_scratch(ci, [[74, 66, 78, 88], [92, 64, 94, 86], [110, 64, 112, 84]])
		"bison":
			_shape(ci, BISON, color)
			ci.draw_polyline(Icons._pts([24, 48, 14, 38, 16, 26]), color, 4.0, true)
			ci.draw_polyline(Icons._pts([34, 44, 30, 32, 36, 22]), color, 4.0, true)
			_scratch(ci, [[60, 34, 58, 70], [76, 30, 76, 74], [96, 34, 98, 78], [120, 50, 122, 84]])
		"hunter":
			ci.draw_circle(Vector2(20, 12), 7.0, color, true, -1.0, true)
			for l in [[20, 18, 24, 48], [24, 48, 8, 66, 4, 88], [24, 48, 38, 64, 36, 88], [21, 26, 40, 22, 52, 14], [21, 26, 6, 34, -6, 26]]:
				ci.draw_polyline(Icons._pts(l), color, 5.0, true)
			ci.draw_line(Vector2(-10, 32), Vector2(92, 4), color, 2.8, true)
		"hand":
			ci.draw_colored_polygon(Icons.smooth([34, 96, 28, 70, 10, 52, 16, 46, 30, 56, 30, 40, 38, 36, 50, 34, 62, 38, 68, 46, 66, 70, 60, 96]), color)
			for l in [[34, 46, 28, 14], [45, 42, 43, 4], [56, 42, 58, 8], [64, 48, 74, 20]]:
				ci.draw_polyline(Icons._pts(l), color, 9.5, true)
				ci.draw_circle(Vector2(l[2], l[3]), 4.7, color, true, -1.0, true)
	ci.draw_set_transform(Vector2.ZERO)

static func _shape(ci: CanvasItem, flat: Array, color: Color) -> void:
	var p := Icons.smooth(flat, 4)
	ci.draw_colored_polygon(p, color)
	var line := p.duplicate()
	line.append(p[0])
	ci.draw_polyline(line, Color(color.darkened(0.35), color.a), 2.4, true)

static func _scratch(ci: CanvasItem, lines: Array) -> void:
	for l in lines:
		ci.draw_line(Vector2(l[0], l[1]), Vector2(l[2], l[3]), Color(Kit.CHARCOAL, 0.4), 2.2, true)

static func logo_width(word: String, height: float) -> float:
	var w := 0.0
	for ch in word:
		w += float(GLYPHS[ch][0]) + 18.0
	return (w - 18.0) * height / 100.0

## Letters cut with a flint: every stroke is a tapering groove filled with ochre.
static func logo(ci: CanvasItem, word: String, center: Vector2, height: float) -> void:
	var k := height / 100.0
	for layer in 3:
		var x := center.x - logo_width(word, height) * 0.5
		for ch in word:
			for stroke in GLYPHS[ch][1]:
				for i in range(0, stroke.size() - 2, 2):
					var a := Vector2(x + stroke[i] * k, center.y + (stroke[i + 1] - 50.0) * k)
					var b := Vector2(x + stroke[i + 2] * k, center.y + (stroke[i + 3] - 50.0) * k)
					if layer == 0:
						_groove(ci, a + Vector2(3, 5) * k * 1.4, b + Vector2(3, 5) * k * 1.4, 21.0 * k, Color(0, 0, 0, 0.5))
					elif layer == 1:
						_groove(ci, a, b, 19.0 * k, Kit.CHARCOAL)
					else:
						_groove(ci, a, b, 12.5 * k, Color("e3a044").lerp(Color("c4642c"), clampf((a.y - center.y) / height + 0.5, 0.0, 1.0)))
			x += (float(GLYPHS[ch][0]) + 18.0) * k

static func _groove(ci: CanvasItem, a: Vector2, b: Vector2, w: float, c: Color) -> void:
	var d := (b - a).normalized()
	var o := d.orthogonal() * w * 0.5
	var e := d * w * 0.45
	ci.draw_colored_polygon(PackedVector2Array([a - e, a + o * 0.75, a.lerp(b, 0.4) + o, b + o * 0.7, b + e, b - o * 0.62, a.lerp(b, 0.6) - o * 0.92, a - o * 0.85]), c)
