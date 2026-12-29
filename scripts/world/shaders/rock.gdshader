shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap;
uniform sampler2D t_fine : repeat_enable, filter_linear_mipmap;
uniform sampler2D n_rock : repeat_enable, filter_linear_mipmap;
uniform vec3 dark : source_color = vec3(0.30, 0.28, 0.26);
uniform vec3 light : source_color = vec3(0.62, 0.59, 0.53);
uniform vec3 crust : source_color = vec3(0.42, 0.45, 0.24);
uniform float crust_amount = 0.6;
uniform float gloss = 0.0;
uniform float scale = 0.45;
global uniform float w_snow;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = pow(abs(n), vec3(4.0));
	w /= w.x + w.y + w.z;
	vec3 p = wpos * scale;
	float a = texture(t_rock, p.zy).r * w.x + texture(t_rock, p.xz).r * w.y + texture(t_rock, p.xy).r * w.z;
	float f = texture(t_fine, p.zy * 2.3).r * w.x + texture(t_fine, p.xz * 2.3).r * w.y + texture(t_fine, p.xy * 2.3).r * w.z;
	vec2 bx = texture(n_rock, p.zy).xy * 2.0 - 1.0;
	vec2 by = texture(n_rock, p.xz).xy * 2.0 - 1.0;
	vec2 bz = texture(n_rock, p.xy).xy * 2.0 - 1.0;
	vec3 nn = normalize(n + (vec3(0.0, bx.y, bx.x) * w.x + vec3(by.x, 0.0, by.y) * w.y + vec3(bz.x, bz.y, 0.0) * w.z) * 0.6);
	vec3 col = mix(dark, light, smoothstep(0.2, 0.85, a * 0.28 + f * 0.75)) * (0.8 + 0.35 * f);
	float moss = smoothstep(0.55, 0.85, nn.y * 0.55 + f * 0.55) * crust_amount;
	col = mix(col, crust * (0.65 + 0.6 * f), moss);
	float snow = smoothstep(0.15, 0.4, w_snow * 1.3 - (1.0 - smoothstep(0.3, 0.8, nn.y)) * 1.1 - (1.0 - f) * 0.3) * step(gloss, 0.3);
	if (wpos.z < -39.0 && wpos.y < 9.0 && abs(wpos.x) < 11.0 && wpos.z > -63.0) { snow = 0.0; }
	col = mix(col, vec3(0.60, 0.66, 0.75), snow);
	ALBEDO = col;
	ROUGHNESS = mix(mix(0.92, 0.28, gloss * (1.0 - moss)), 0.8, snow);
	SPECULAR = 0.4;
	AO = 0.75 + 0.3 * a;
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
