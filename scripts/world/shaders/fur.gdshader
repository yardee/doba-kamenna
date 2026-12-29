shader_type spatial;
render_mode cull_disabled;

uniform sampler2D t_fine : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_fbm : repeat_enable, filter_linear_mipmap;
uniform vec3 color_a : source_color = vec3(0.36, 0.23, 0.14);
uniform vec3 color_b : source_color = vec3(0.66, 0.50, 0.33);

void fragment() {
	float strand = texture(t_fine, UV * vec2(3.4, 0.7)).r;
	float tone = texture(t_fbm, UV * 0.5).r;
	float mixv = clamp(tone * 0.8 + strand * 0.55 - 0.2 + COLOR.r * 0.35, 0.0, 1.0);
	ALBEDO = mix(color_a, color_b, mixv) * (0.6 + 0.5 * COLOR.r);
	ROUGHNESS = 0.95;
	SPECULAR = 0.1;
	RIM = 0.35;
	RIM_TINT = 0.6;
}
