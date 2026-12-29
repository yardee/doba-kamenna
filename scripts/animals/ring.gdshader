shader_type spatial;
render_mode blend_mix, unshaded, cull_disabled, depth_draw_never, shadows_disabled;

uniform float age = 0.0;
global uniform float w_night;

void fragment() {
	float d = length(UV * 2.0 - 1.0);
	float a = smoothstep(0.62, 0.86, d) * (1.0 - smoothstep(0.9, 1.0, d));
	a += 0.5 * smoothstep(0.3, 0.45, d) * (1.0 - smoothstep(0.48, 0.58, d));
	ALBEDO = mix(vec3(0.72, 0.80, 0.80), vec3(0.10, 0.13, 0.17), w_night);
	ALPHA = a * (1.0 - age) * 0.45;
}
