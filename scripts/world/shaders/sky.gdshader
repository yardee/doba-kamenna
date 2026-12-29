shader_type sky;

uniform vec3 sun_dir = vec3(0.0, 1.0, 0.0);
uniform vec3 moon_dir = vec3(0.0, -1.0, 0.0);
uniform vec3 top_color = vec3(0.1, 0.25, 0.55);
uniform vec3 horizon_color = vec3(0.6, 0.7, 0.8);
uniform vec3 glow_color = vec3(1.0, 0.5, 0.2);
uniform vec3 cloud_light = vec3(1.0);
uniform vec3 cloud_dark = vec3(0.5);
uniform float glow = 0.0;
uniform float stars = 0.0;
uniform float cover = 0.45;
uniform float drift = 0.0;
uniform float sky_angle = 0.0;
uniform sampler2D t_fbm : repeat_enable, filter_linear_mipmap;

float hash3(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

void sky() {
	vec3 d = EYEDIR;
	float up = max(d.y, 0.0);
	vec3 col = mix(horizon_color, top_color, 1.0 - exp(-up * 4.2));
	float s = max(dot(d, sun_dir), 0.0);
	float band = exp(-abs(d.y) * 7.0);
	col += glow_color * glow * (pow(s, 5.0) * 0.75 * exp(-abs(d.y) * 3.5) + band * 0.28 * (0.35 + 0.65 * (0.5 + 0.5 * dot(normalize(d.xz + 0.0001), normalize(sun_dir.xz + 0.0001)))));

	if (!AT_CUBEMAP_PASS) {
		float disk = smoothstep(0.99955, 0.99975, dot(d, sun_dir));
		col += mix(glow_color, vec3(1.0, 0.95, 0.85), smoothstep(0.0, 0.3, sun_dir.y)) * (disk * 14.0 + pow(s, 900.0) * 1.3) * smoothstep(-0.05, 0.02, sun_dir.y);
		float m = dot(d, moon_dir);
		float md = smoothstep(0.99930, 0.99945, m);
		vec3 mt = normalize(cross(moon_dir, vec3(0.0, 1.0, 0.01)));
		vec3 mb = cross(mt, moon_dir);
		vec2 muv = vec2(dot(d, mt), dot(d, mb)) * 9.0;
		float crater = textureLod(t_fbm, muv + 0.2, 0.0).r;
		col = mix(col, vec3(0.85, 0.88, 0.92) * (0.6 + 0.7 * crater), md * step(0.0, moon_dir.y) * (0.25 + 0.75 * stars));
		col += vec3(0.35, 0.45, 0.65) * (pow(max(m, 0.0), 180.0) * 0.22 + pow(max(m, 0.0), 12.0) * 0.03) * stars;
		if (stars > 0.01 && d.y > -0.02) {
			float ca = cos(sky_angle);
			float sa = sin(sky_angle);
			vec3 q = vec3(d.x, ca * d.y - sa * d.z, sa * d.y + ca * d.z);
			for (int k = 0; k < 2; k++) {
				float sc = k == 0 ? 210.0 : 330.0;
				vec3 cell = floor(q * sc);
				float h = hash3(cell + float(k) * 31.0);
				if (h > (k == 0 ? 0.9955 : 0.993)) {
					vec3 c = (cell + 0.5) / sc;
					float dist = length(q - normalize(c) * length(q)) * sc;
					float b = fract(h * 517.0);
					col += mix(vec3(0.75, 0.83, 1.0), vec3(1.0, 0.88, 0.72), fract(h * 91.0)) * smoothstep(0.42, 0.1, dist) * (0.25 + b * b * 1.5) * stars * smoothstep(0.0, 0.16, d.y) * (1.0 - md);
				}
			}
			float milky = exp(-pow(dot(q, normalize(vec3(0.5, 0.35, 0.75))) * 4.5, 2.0));
			float dust = textureLod(t_fbm, vec2(atan(q.z, q.x) * 0.35, q.y * 0.6), 0.0).r;
			col += vec3(0.10, 0.115, 0.16) * milky * smoothstep(0.3, 0.8, dust) * stars * smoothstep(0.0, 0.25, d.y) * 0.75;
		}
	}

	if (d.y > 0.015) {
		vec2 p = d.xz / (d.y + 0.12);
		float c1 = textureLod(t_fbm, p * 0.085 + vec2(drift, drift * 0.4), 0.0).r;
		float c2 = textureLod(t_fbm, p * 0.27 + vec2(drift * 1.9, -drift * 0.3), 0.0).r;
		float n = c1 * 0.72 + c2 * 0.34;
		float dens = smoothstep(1.0 - cover, 1.24 - cover, n + 0.06);
		float lit = clamp(1.25 - dens * 0.75 + (c2 - 0.5) * 0.7, 0.0, 1.0);
		vec3 cc = mix(cloud_dark, cloud_light, lit) + glow_color * glow * pow(s, 4.0) * 0.6 * (1.0 - dens * 0.6);
		col = mix(col, cc, dens * 0.9 * smoothstep(0.015, 0.22, d.y));
	}
	if (d.y < 0.0) {
		col = mix(horizon_color, horizon_color * vec3(0.34, 0.32, 0.25), smoothstep(0.0, -0.25, d.y));
	}
	COLOR = col;
}
