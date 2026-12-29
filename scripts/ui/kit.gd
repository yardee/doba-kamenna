extends RefCounted
## Palette, theme and widget factory shared by every screen.
const Items = preload("res://scripts/core/items.gd")

const BONE := Color("efe3c8")
const BONE_DIM := Color("b9aa8a")
const OCHRE := Color("d9953a")
const RUST := Color("b4502a")
const BLOOD := Color("c23a26")
const CHARCOAL := Color("1d1713")
const MOSS := Color("9db35c")
const ICE := Color("a9cfdd")

const STONE_SHADER := "
shader_type canvas_item;
uniform vec2 size = vec2(400.0, 300.0);
uniform float seed = 0.0;
uniform float strength = 1.0;
uniform vec4 tone : source_color = vec4(0.235, 0.205, 0.178, 1.0);
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.03 + 17.1; a *= 0.5; } return v; }
float shape(vec2 px) {
	vec2 q = abs(px - size * 0.5) - size * 0.5 + 24.0;
	float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 20.0;
	return d + (fbm(px * 0.022 + seed) - 0.5) * 13.0 + (noise(px * 0.16 + seed) - 0.5) * 2.6;
}
void fragment() {
	vec2 px = UV * size;
	float d = shape(px);
	float alpha = smoothstep(0.8, -0.8, d);
	float h = fbm(px * 0.012 + seed);
	float grain = fbm(px * 0.09 + seed * 3.0);
	float relief = fbm(px * 0.05 + seed) - fbm((px + vec2(3.0, 4.0)) * 0.05 + seed);
	vec3 c = tone.rgb * (0.72 + h * 0.62) * (0.86 + grain * 0.28);
	c = mix(c, c * vec3(1.22, 1.0, 0.74), smoothstep(0.48, 0.75, fbm(px * 0.007 - seed)) * 0.7);
	c += relief * 0.16;
	float crack = abs(fbm(px * vec2(0.0065, 0.009) + seed * 1.7) - 0.5);
	c *= mix(0.62, 1.0, smoothstep(0.0, 0.0065, crack));
	c *= 0.9 + 0.18 * hash(floor(px * 0.8));
	float light = shape(px + vec2(2.5, 3.5)) - shape(px - vec2(2.5, 3.5));
	float rim = smoothstep(-11.0, -1.0, d);
	c *= 1.0 + rim * clamp(light * 0.12, -0.6, 0.75);
	c *= mix(1.0, 0.55, smoothstep(-2.6, 0.0, d));
	COLOR = vec4(c, alpha * tone.a * strength);
}
"

static var _cache := {}

static func body_font() -> Font:
	return _font("body", ["Skia", "Candara", "Trebuchet MS", "DejaVu Sans"], 400, 1.35)

## Outlined text over the live world needs heavier strokes than text on a slab.
static func hud_font() -> Font:
	return _font("hud", ["Skia", "Candara", "Trebuchet MS", "DejaVu Sans"], 600, 1.75)

static func bold_font() -> Font:
	return _font("bold", ["Skia", "Candara", "Trebuchet MS", "DejaVu Sans"], 700, 2.1)

static func head_font() -> Font:
	return _font("head", ["Herculanum", "Skia", "Papyrus", "Trebuchet MS", "DejaVu Sans"], 700, 0.0)

## Skia keeps its weights on a variable axis (0.5 to 3.2) that ordinary font matching cannot reach.
static func _font(key: String, names: Array, weight: int, skia_weight: float) -> Font:
	if not _cache.has(key):
		var skia := skia_weight > 0.0 and OS.get_system_font_path("Skia") != ""
		var f := SystemFont.new()
		f.font_names = PackedStringArray(names)
		f.font_weight = 400 if skia else weight
		f.antialiasing = TextServer.FONT_ANTIALIASING_GRAY
		if skia:
			var v := FontVariation.new()
			v.base_font = f
			v.opentype_features = {"lnum": 1}
			v.variation_opentype = {"weight": skia_weight, "width": 0.98}
			_cache[key] = v
		else:
			_cache[key] = f
	return _cache[key]

static func stone_material(tone := Color(0.235, 0.205, 0.178, 1.0)) -> ShaderMaterial:
	if not _cache.has("stone"):
		var s := Shader.new()
		s.code = STONE_SHADER
		_cache["stone"] = s
	var m := ShaderMaterial.new()
	m.shader = _cache["stone"]
	m.set_shader_parameter("tone", tone)
	m.set_shader_parameter("seed", randf() * 40.0)
	return m

static func white() -> Texture2D:
	if not _cache.has("white"):
		var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
		img.fill(Color.WHITE)
		_cache["white"] = ImageTexture.create_from_image(img)
	return _cache["white"]

## White smear of paint with ragged ends; tint it through modulate.
static func brush() -> Texture2D:
	if not _cache.has("brush"):
		var n := FastNoiseLite.new()
		n.seed = 7
		n.frequency = 0.05
		var img := Image.create(256, 64, true, Image.FORMAT_RGBA8)
		for y in 64:
			for x in 256:
				var streak := n.get_noise_2d(x * 0.12, y * 5.0)
				var edge := minf(y, 63 - y) - 4.0 - n.get_noise_2d(x * 1.3, 40.0 if y < 32 else 90.0) * 7.0
				var side := minf(x, 255 - x) - 9.0 - streak * 26.0
				var a := clampf(minf(edge, side) * 0.5, 0.0, 1.0)
				a *= 0.86 + 0.14 * clampf(streak * 3.0 + 0.5, 0.0, 1.0)
				img.set_pixel(x, y, Color(1, 1, 1, a))
		img.generate_mipmaps()
		_cache["brush"] = ImageTexture.create_from_image(img)
	return _cache["brush"]

## Chipped square used for item slots: dark bed with a lit lower edge.
static func slot() -> Texture2D:
	if not _cache.has("slot"):
		var n := FastNoiseLite.new()
		n.seed = 21
		n.frequency = 0.045
		var img := Image.create(96, 96, true, Image.FORMAT_RGBA8)
		for y in 96:
			for x in 96:
				var q := Vector2(absf(x - 47.5), absf(y - 47.5)) - Vector2(31, 31)
				var d := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0.0) - 13.0
				d += n.get_noise_2d(x, y) * 5.0
				var a := clampf(0.5 - d, 0.0, 1.0)
				var rim := smoothstep(-6.0, 0.0, d)
				var lit := (float(x) + float(y) - 95.0) / 95.0
				var v := 0.42 + n.get_noise_2d(x * 4.0, y * 4.0) * 0.12 + rim * (0.12 + lit * 0.55)
				img.set_pixel(x, y, Color(v, v, v, a))
		img.generate_mipmaps()
		_cache["slot"] = ImageTexture.create_from_image(img)
	return _cache["slot"]

static func brush_box(color: Color, pad := 18.0) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = brush()
	b.modulate_color = color
	b.set_texture_margin_all(20)
	b.texture_margin_left = 44
	b.texture_margin_right = 44
	b.content_margin_left = pad
	b.content_margin_right = pad
	b.content_margin_top = 7
	b.content_margin_bottom = 7
	return b

static func slot_box(color: Color) -> StyleBoxTexture:
	var b := StyleBoxTexture.new()
	b.texture = slot()
	b.modulate_color = color
	b.set_texture_margin_all(20)
	b.set_content_margin_all(6)
	return b

static func theme() -> Theme:
	if _cache.has("theme"):
		return _cache["theme"]
	var t := Theme.new()
	t.default_font = body_font()
	t.default_font_size = 19
	t.set_color("font_color", "Label", BONE)
	for type in ["Button"]:
		t.set_stylebox("normal", type, brush_box(Color(0.33, 0.20, 0.115, 0.95)))
		t.set_stylebox("hover", type, brush_box(Color(0.66, 0.37, 0.14, 1.0)))
		t.set_stylebox("pressed", type, brush_box(Color(0.80, 0.50, 0.17, 1.0)))
		t.set_stylebox("disabled", type, brush_box(Color(0.10, 0.08, 0.07, 0.45)))
		t.set_stylebox("focus", type, StyleBoxEmpty.new())
		t.set_font("font", type, bold_font())
		t.set_font_size("font_size", type, 19)
		t.set_color("font_color", type, BONE)
		t.set_color("font_hover_color", type, Color("fff6df"))
		t.set_color("font_pressed_color", type, CHARCOAL)
		t.set_color("font_disabled_color", type, Color(BONE_DIM, 0.55))
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0, 0, 0, 0.3)
	track.set_corner_radius_all(4)
	track.content_margin_left = 5
	track.content_margin_right = 5
	t.set_stylebox("scroll", "VScrollBar", track)
	for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
		var g := StyleBoxFlat.new()
		g.bg_color = Color(OCHRE, 0.65 if state == "grabber" else 0.95)
		g.set_corner_radius_all(4)
		t.set_stylebox(state, "VScrollBar", g)
	var tip := StyleBoxFlat.new()
	tip.bg_color = Color(CHARCOAL, 0.94)
	tip.set_corner_radius_all(5)
	tip.set_content_margin_all(9)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", BONE)
	t.set_font_size("font_size", "TooltipLabel", 17)
	_cache["theme"] = t
	return t

static func label(text: String, size := 19, color := BONE, font: Font = null) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if font:
		l.add_theme_font_override("font", font)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

static func heading(text: String, size := 34, color := OCHRE) -> Label:
	var l := label(text, size, color, head_font())
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 1)
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l

static func wrapped(text: String, size := 18, color := BONE_DIM) -> Label:
	var l := label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l

static func button(text: String, action: Callable, size := 19, min_size := Vector2(0, 42)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.add_theme_font_size_override("font_size", size)
	b.pressed.connect(func() -> void:
		sound("ui")
		action.call())
	return b

static func sound(id: String) -> void:
	if Game.audio and Game.audio.has_method("play"):
		Game.audio.play(id)

static func vbox(gap := 10) -> VBoxContainer:
	var b := VBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	return b

static func hbox(gap := 10) -> HBoxContainer:
	var b := HBoxContainer.new()
	b.add_theme_constant_override("separation", gap)
	return b

static func spacer(expand := true, height := 0.0) -> Control:
	var c := Control.new()
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.custom_minimum_size.y = height
	if expand:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c

static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()

## "1 klacek / 2 klacky / 5 klacků" style plural choice.
static func plural(n: int, one: String, few: String, many: String) -> String:
	return "%d %s" % [n, form(n, one, few, many)]

static func form(n: int, one: String, few: String, many: String) -> String:
	return one if n == 1 else (few if n >= 2 and n <= 4 else many)

static func text(ci: CanvasItem, pos: Vector2, s: String, size := 18, color := BONE, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0, font: Font = null) -> void:
	var f := font if font else hud_font()
	ci.draw_string_outline(f, pos, s, align, width, size, 5, Color(CHARCOAL, 0.85 * color.a))
	ci.draw_string(f, pos, s, align, width, size, color)

static func text_width(s: String, size := 18, font: Font = null) -> float:
	var f := font if font else body_font()
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
