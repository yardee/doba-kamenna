shader_type spatial;

uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_fine : repeat_enable, filter_linear_mipmap;
uniform vec3 dark : source_color = vec3(0.20, 0.14, 0.10);
uniform vec3 light : source_color = vec3(0.45, 0.35, 0.26);
uniform vec3 upper : source_color = vec3(0.45, 0.35, 0.26);
uniform float upper_from = 100.0;
uniform float birch = 0.0;
global uniform float w_snow;

varying vec3 lpos;
varying vec3 wnrm;

void vertex() {
	lpos = VERTEX;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	float ridge = texture(t_rock, vec2(UV.x * 2.0, UV.y * 0.16)).r;
	float f = texture(t_fine, vec2(UV.x, UV.y * 0.35)).r;
	vec3 col = mix(dark, light, smoothstep(0.25, 0.8, ridge * 0.7 + f * 0.4));
	col = mix(col, upper * (0.7 + 0.5 * f), smoothstep(upper_from, upper_from + 2.5, lpos.y));
	float dash = smoothstep(0.60, 0.66, texture(t_fine, vec2(UV.x * 0.35, UV.y * 1.3)).r);
	float base = 1.0 - smoothstep(0.2, 1.2, lpos.y + f * 0.8);
	vec3 white = mix(vec3(0.62, 0.58, 0.51), vec3(0.84, 0.82, 0.76), f);
	white = mix(white, vec3(0.09, 0.08, 0.07), clamp(dash * 0.9 + base * 0.75, 0.0, 1.0));
	col = mix(col, white, birch);
	float snow = smoothstep(0.35, 0.7, wnrm.y + f * 0.4 - 0.3) * w_snow;
	ALBEDO = mix(col, vec3(0.60, 0.66, 0.75), snow);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	AO = 0.55 + 0.55 * ridge;
}
