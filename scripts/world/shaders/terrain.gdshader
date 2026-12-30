shader_type spatial;
render_mode diffuse_burley;

uniform sampler2D t_fbm : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_fine : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_rock : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D n_rock : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D n_fine : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D mask_tex : repeat_disable, filter_linear;
uniform float far_mode = 0.0;
global uniform float w_snow;
global uniform float w_autumn;

varying vec3 wpos;
varying vec3 wnrm;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = NORMAL;
}

vec3 tri_weights(vec3 n) {
	vec3 w = pow(abs(n), vec3(5.0));
	return w / (w.x + w.y + w.z);
}

float tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy).r * w.x + texture(t, p.xz).r * w.y + texture(t, p.xy).r * w.z;
}

vec3 tri_normal(sampler2D t, vec3 p, vec3 w, vec3 n, float strength) {
	vec2 a = (texture(t, p.zy).xy * 2.0 - 1.0) * strength;
	vec2 b = (texture(t, p.xz).xy * 2.0 - 1.0) * strength;
	vec2 c = (texture(t, p.xy).xy * 2.0 - 1.0) * strength;
	return normalize(n + vec3(0.0, a.y, a.x) * w.x + vec3(b.x, 0.0, b.y) * w.y + vec3(c.x, c.y, 0.0) * w.z);
}

void fragment() {
	vec3 n = normalize(wnrm);
	vec3 w = tri_weights(n);
	float sky = COLOR.r;
	float inside = COLOR.g;
	float pit = COLOR.b;
	vec4 mask = texture(mask_tex, (wpos.xz + 150.5) / 301.0);
	mask = mix(mask, vec4(0.25, 0.75, 0.0, 0.0), far_mode);

	float macro = texture(t_fbm, wpos.xz * 0.011).r;
	float mid = texture(t_fbm, wpos.xz * 0.075).r;
	float fine = texture(t_fine, wpos.xz * 0.45).r;

	float scale = mix(0.14, 0.012, far_mode);
	float r1 = tri(t_rock, wpos * scale, w);
	float r2 = tri(t_fbm, wpos * scale * 0.31, w);
	float r3 = tri(t_fine, wpos * scale * 4.0, w);
	// A coarse mip: single texels stretched along the layers read as combed hair.
	vec2 layer = vec2(wpos.y * 0.11 + r2 * 0.22 + 0.13, 0.37 + (wpos.x + wpos.z) * 0.002);
	float strata = smoothstep(0.25, 0.75, textureLod(t_fine, layer, 4.0).r);
	float cracks = (1.0 - smoothstep(0.0, 0.035, abs(tri(t_fbm, wpos * scale * 1.3 + 3.7, w) - 0.5))) * smoothstep(0.45, 0.6, r2);
	vec3 rock = mix(vec3(0.20, 0.18, 0.155), vec3(0.46, 0.41, 0.34), smoothstep(0.15, 0.85, r1 * 0.36 + strata * 0.45 + r3 * 0.25));
	rock = mix(rock, vec3(0.44, 0.31, 0.18), smoothstep(0.52, 0.75, r2) * 0.5);
	rock *= (0.84 + 0.26 * r3) * (1.0 - 0.4 * cracks * (1.0 - far_mode)) * mix(0.62, 0.8, inside);
	rock = mix(rock, vec3(0.20, 0.23, 0.10), smoothstep(0.5, 0.72, r2 * 0.6 + n.y * 0.35) * 0.55 * (1.0 - inside) * (1.0 - far_mode * 0.5));

	vec3 green = mix(vec3(0.060, 0.085, 0.022), vec3(0.135, 0.150, 0.045), macro * 0.75 + mid * 0.4 - 0.1);
	vec3 dry = mix(vec3(0.17, 0.125, 0.048), vec3(0.27, 0.20, 0.08), mid);
	vec3 grass = mix(green, dry, clamp(w_autumn * 0.8 + smoothstep(0.55, 0.8, macro) * 0.35, 0.0, 1.0));
	grass *= 0.72 + fine * 0.55;
	vec3 litter = mix(vec3(0.075, 0.049, 0.027), vec3(0.165, 0.105, 0.052), fine * 0.7 + mid * 0.3);
	litter = mix(litter, vec3(0.070, 0.092, 0.026), smoothstep(0.52, 0.66, mid) * 0.7);
	vec3 dirt = mix(vec3(0.105, 0.073, 0.046), vec3(0.23, 0.165, 0.105), fine * 0.6 + mid * 0.4);
	vec3 sand = mix(vec3(0.21, 0.17, 0.115), vec3(0.37, 0.30, 0.21), fine * 0.6 + macro * 0.4);
	sand = mix(sand, vec3(0.17, 0.165, 0.155), smoothstep(0.55, 0.62, texture(t_fine, wpos.xz * 0.21).r) * 0.7);

	vec3 ground = mix(grass, litter, smoothstep(0.25, 0.7, mask.g + (mid - 0.5) * 0.5));
	ground = mix(ground, dirt, smoothstep(0.25, 0.75, mask.b + (fine - 0.5) * 0.5));
	float shore = (1.0 - smoothstep(0.35, 0.95, wpos.y + (mid - 0.5) * 0.8)) * (1.0 - far_mode);
	ground = mix(ground, sand, shore);
	ground = mix(ground, dirt * vec3(1.25, 1.15, 1.05), inside);
	ground = mix(ground, dirt * mix(0.6, 1.0, r3), pit);

	float rocky = 1.0 - smoothstep(0.66, 0.83, n.y + (r1 - 0.5) * 0.22 + (r2 - 0.5) * 0.1);
	rocky = mix(rocky, max(rocky, smoothstep(28.0, 90.0, wpos.y + (r1 - 0.5) * 60.0) * 0.85), far_mode);
	rocky *= 1.0 - pit;
	vec3 col = mix(ground, rock, rocky);

	float wet = 1.0 - smoothstep(0.02, 0.32, wpos.y + (mid - 0.5) * 0.2);
	wet *= (1.0 - far_mode) * (1.0 - pit);
	col *= mix(1.0, 0.5, wet);
	float rough = mix(0.95, 0.42, wet);

	vec3 nn = tri_normal(n_rock, wpos * scale, w, n, mix(0.12, 1.15, rocky));
	nn = tri_normal(n_rock, wpos * scale * 3.7, w, nn, 0.7 * rocky);
	nn = tri_normal(n_fine, wpos * 0.5, w, nn, mix((0.55 - 0.3 * inside) * (1.0 - 0.6 * rocky), 0.0, far_mode));

	float cover = w_snow * 1.35 - (1.0 - smoothstep(0.35, 0.85, nn.y)) * 1.1 - (1.0 - mid) * 0.35;
	cover = max(cover, (smoothstep(95.0, 170.0, wpos.y + (r1 - 0.5) * 70.0) * 1.3 - (1.0 - n.y) * 0.9) * far_mode);
	float snow = smoothstep(0.1, 0.42, cover) * smoothstep(0.55, 0.95, sky) * (1.0 - wet);
	snow *= 1.0 - smoothstep(0.35, 0.9, mask.b) * 0.45 * (1.0 - far_mode);
	col = mix(col, vec3(0.60, 0.66, 0.75) * (0.93 + fine * 0.1), snow);
	rough = mix(rough, 0.8, snow);
	nn = normalize(mix(nn, n, snow * 0.7));

	float cave_dark = mix(1.0, 0.75 + 0.25 * sky, max(inside, pit));
	ALBEDO = col * cave_dark;
	ROUGHNESS = rough;
	SPECULAR = mix(0.3, 0.5, wet);
	AO = mix(1.0, 0.6 + 0.4 * sky, max(inside, pit)) * mix(1.0, 0.7 + 0.4 * r1, rocky);
	NORMAL = normalize((VIEW_MATRIX * vec4(nn, 0.0)).xyz);
}
