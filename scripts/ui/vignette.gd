extends ColorRect
## Full-screen feedback on the body: blood on a hit, frost when freezing, darkness when dying.
const CODE := "
shader_type canvas_item;
uniform float hurt = 0.0;
uniform float cold = 0.0;
uniform float weak = 0.0;
uniform float aspect = 1.78;
float hash(vec2 p) { p = fract(p * vec2(123.34, 456.21)); p += dot(p, p + 45.32); return fract(p.x * p.y); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * noise(p); p = p * 2.1 + 9.7; a *= 0.5; } return v; }
float ridge(vec2 p) { float v = 0.0; float a = 0.5; for (int i = 0; i < 4; i++) { v += a * (1.0 - abs(noise(p) * 2.0 - 1.0)); p = mat2(vec2(1.4, 1.5), vec2(-1.5, 1.4)) * p; a *= 0.5; } return v; }
void fragment() {
	vec2 c = UV * 2.0 - 1.0;
	float border = max(abs(c.x), abs(c.y));
	float r = mix(length(c) * 0.75, border, 0.45);
	vec2 p = vec2(UV.x * aspect, UV.y);
	float blood = smoothstep(0.55, 1.05, r + (fbm(p * 5.0) - 0.5) * 0.5) * hurt;
	float edge = 1.12 - cold * 0.42;
	float crystal = ridge(p * 6.0);
	float frost = smoothstep(edge - 0.02, edge + 0.42, border + (crystal - 0.55) * 0.55) * smoothstep(0.0, 0.15, cold);
	float dark = smoothstep(0.45, 1.25, r) * weak * (0.8 + 0.2 * sin(TIME * 4.5));
	vec3 col = mix(vec3(0.10, 0.015, 0.01), vec3(0.42, 0.03, 0.02), blood);
	float a = max(blood * 0.85, dark * 0.75);
	vec3 ice = mix(vec3(0.62, 0.78, 0.86), vec3(0.96, 0.99, 1.0), smoothstep(0.55, 0.85, crystal));
	float fa = frost * (0.45 + 0.5 * smoothstep(0.4, 0.8, crystal));
	COLOR = vec4(mix(col, ice, fa / max(fa + a, 0.001)), max(a, fa));
}
"

var hurt := 0.0
var cold := 0.0
var weak := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var s := Shader.new()
	s.code = CODE
	material = ShaderMaterial.new()
	material.shader = s
	visible = false

func hit(amount: float) -> void:
	hurt = clampf(maxf(hurt, 0.35) + amount / 45.0, 0.0, 1.0)

func update(delta: float, vitals) -> void:
	hurt = move_toward(hurt, 0.0, delta * 0.9)
	var warmth: float = vitals.warmth if vitals else 100.0
	var health: float = vitals.health if vitals else 100.0
	cold = move_toward(cold, clampf((45.0 - warmth) / 45.0, 0.0, 1.0), delta * 0.5)
	weak = move_toward(weak, clampf((32.0 - health) / 32.0, 0.0, 1.0), delta * 0.8)
	visible = hurt > 0.01 or cold > 0.01 or weak > 0.01
	if visible:
		material.set_shader_parameter("hurt", hurt)
		material.set_shader_parameter("cold", cold)
		material.set_shader_parameter("weak", weak)
		material.set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))

func reset() -> void:
	hurt = 0.0
	cold = 0.0
	weak = 0.0
	visible = false
