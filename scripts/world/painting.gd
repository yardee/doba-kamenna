extends Control
## Draws a cave painting once into a SubViewport; used as decal texture.

var kind := "herd"

const OCHRE := Color(0.46, 0.16, 0.08, 0.9)
const YELLOW := Color(0.66, 0.40, 0.14, 0.85)
const COAL := Color(0.07, 0.05, 0.045, 0.95)
const SHADER := "shader_type canvas_item;
uniform sampler2D n : repeat_enable, filter_linear;
varying vec2 p;
void vertex() { p = VERTEX; }
void fragment() {
	float a = texture(n, p * 0.0045).r * 0.65 + texture(n, p * 0.021).r * 0.5;
	COLOR.a *= smoothstep(0.30, 0.62, a);
	COLOR.rgb *= 0.8 + 0.4 * a;
}"

const BISON := [[-60, -8], [-62, -28], [-48, -44], [-22, -58], [2, -50], [30, -36], [58, -34], [70, -20], [70, 2], [66, 12], [68, 46], [60, 46], [54, 16], [44, 12], [42, 44], [34, 44], [30, 10], [-6, 14], [-14, 46], [-22, 46], [-24, 16], [-34, 14], [-38, 42], [-46, 42], [-46, 10], [-62, 8], [-76, 14], [-82, 2], [-76, -14]]
const HORSE := [[-56, -34], [-44, -48], [-34, -52], [-22, -30], [6, -24], [36, -28], [54, -20], [66, 4], [60, 6], [54, -6], [52, 8], [58, 42], [51, 42], [42, 12], [34, 8], [30, 42], [23, 42], [22, 8], [-6, 10], [-14, 42], [-21, 42], [-20, 8], [-28, 4], [-36, 38], [-43, 37], [-36, -4], [-38, -22], [-52, -20], [-64, -20]]
const DEER := [[-50, -30], [-38, -38], [-28, -34], [-20, -18], [6, -18], [32, -20], [42, -10], [44, -2], [44, 44], [39, 44], [34, 8], [28, 8], [26, 42], [21, 42], [20, 6], [-6, 6], [-10, 44], [-15, 44], [-16, 4], [-22, 2], [-26, 42], [-31, 42], [-28, -8], [-36, -22], [-52, -22]]
const MAMMOTH := [[-46, -48], [-34, -66], [-18, -58], [-4, -54], [26, -46], [50, -28], [58, 0], [56, 46], [40, 46], [38, 16], [22, 20], [20, 46], [4, 46], [2, 20], [-10, 20], [-12, 46], [-28, 46], [-30, 8], [-44, 4], [-50, 34], [-60, 44], [-66, 38], [-58, 24], [-58, -10], [-56, -34]]

func _ready() -> void:
	var m := ShaderMaterial.new()
	var s := Shader.new()
	s.code = SHADER
	m.shader = s
	m.set_shader_parameter("n", preload("res://scripts/world/tex.gd").noise("fine"))
	material = m

func _draw() -> void:
	if kind == "hands":
		_hands()
	else:
		_herd()

func _poly(data: Array, at: Vector2, s: float, flip := false, rot := 0.0) -> PackedVector2Array:
	var out := PackedVector2Array()
	for q: Array in data:
		out.append(at + Vector2(q[0] * (-1.0 if flip else 1.0), q[1]).rotated(rot) * s)
	return out

func _animal(data: Array, at: Vector2, s: float, fill: Color, flip := false, rot := 0.0) -> void:
	var p := _poly(data, at, s, flip, rot)
	draw_colored_polygon(p, fill)
	p.append(p[0])
	draw_polyline(p, COAL, 5.0 * s, true)

func _stroke(points: Array, at: Vector2, s: float, width: float, c := COAL, flip := false) -> void:
	draw_polyline(_poly(points, at, s, flip), c, width, true)

func _hunter(at: Vector2, s: float) -> void:
	_stroke([[0, -30], [0, 4], [-10, 32]], at, s, 7 * s, OCHRE)
	_stroke([[0, 4], [13, 30]], at, s, 7 * s, OCHRE)
	_stroke([[-18, -12], [0, -22], [16, -34]], at, s, 5 * s, OCHRE)
	_stroke([[-30, -20], [44, -48]], at, s, 3 * s, COAL)
	draw_circle(at + Vector2(0, -38) * s, 8 * s, OCHRE)

func _herd() -> void:
	_animal(BISON, Vector2(250, 190), 1.75, OCHRE)
	_stroke([[-60, -30], [-74, -44], [-66, -58]], Vector2(250, 190), 1.75, 7)
	_stroke([[-50, -42], [-56, -58], [-46, -66]], Vector2(250, 190), 1.75, 7)
	_animal(HORSE, Vector2(520, 150), 1.45, YELLOW, false, -0.06)
	_stroke([[-34, -52], [-28, -40], [-20, -30], [-10, -26]], Vector2(520, 150), 1.45, 11)
	_animal(HORSE, Vector2(660, 235), 1.2, Color(0.35, 0.16, 0.09, 0.9), false, 0.05)
	_animal(MAMMOTH, Vector2(870, 180), 1.6, Color(0.42, 0.15, 0.08, 0.9))
	_stroke([[-52, -4], [-70, 12], [-84, 4], [-86, -12]], Vector2(870, 180), 1.6, 8)
	_animal(DEER, Vector2(430, 335), 1.15, OCHRE, true)
	for k in 3:
		_stroke([[-42 + k * 4, -38], [-50 + k * 9, -62], [-60 + k * 14, -74]], Vector2(430, 335), 1.15, 4, COAL, true)
	for i in 4:
		_hunter(Vector2(660 + i * 62, 385 + (i % 2) * 16), 0.95)
	for i in 9:
		draw_circle(Vector2(100 + i * 24, 370 + sin(i * 0.9) * 12), 7, OCHRE)
	_stroke([[0, 0], [22, -16], [44, 0], [66, -16], [88, 0], [110, -16]], Vector2(80, 70), 1.0, 6, OCHRE)

## Stencils: pigment blown around a hand leaves the bare rock in its shape.
func _hands() -> void:
	var spots := [[150, 170, -0.25, 1.0], [330, 130, 0.12, 0.9], [505, 190, 0.3, 1.05], [240, 340, 0.05, 0.85], [420, 360, -0.2, 0.95], [650, 320, 0.2, 0.8], [690, 130, -0.1, 0.9]]
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in spots.size():
		var s: Array = spots[i]
		_hand(Vector2(s[0], s[1]), s[2], s[3], [OCHRE, COAL, YELLOW][i % 3], rng, i % 2 == 0)

func _hand(at: Vector2, rot: float, s: float, c: Color, rng: RandomNumberGenerator, left: bool) -> void:
	var caps: Array = [[Vector2(-20, 8), Vector2(20, 8), 25.0], [Vector2(-18, 28), Vector2(16, 28), 24.0], [Vector2(0, 34), Vector2(0, 78), 19.0]]
	for f: Array in [[-29.0, -58.0, -0.20], [-10.0, -74.0, -0.05], [10.0, -70.0, 0.08], [29.0, -52.0, 0.24]]:
		caps.append([Vector2(f[0], 0), Vector2(f[0], 0) + Vector2(0, f[1]).rotated(f[2]), 8.5])
	caps.append([Vector2(-30, 22), Vector2(-66, -12), 9.5])
	for i in 2600:
		var r := 34.0 + absf(rng.randfn()) * 36.0
		var q := Vector2.from_angle(rng.randf() * TAU) * r * Vector2(1.0, 1.15)
		var free := true
		for cap: Array in caps:
			if Geometry2D.get_closest_point_to_segment(q, cap[0], cap[1]).distance_to(q) < float(cap[2]) + 2.0:
				free = false
				break
		if free:
			var p := q * Vector2(-1.0 if left else 1.0, 1.0)
			var cc := c
			cc.a = clampf(1.25 - r / 125.0, 0.15, 0.85)
			draw_circle(at + p.rotated(rot) * s, rng.randf_range(2.0, 5.5) * s, cc)
