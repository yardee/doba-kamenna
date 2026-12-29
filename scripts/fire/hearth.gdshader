shader_type spatial;
render_mode cull_back, diffuse_burley;

// One material family for stones, logs, coals and ash. COLOR.rgb is the base tint, COLOR.a the exposure to heat.
uniform sampler3D noise_tex : repeat_enable, filter_linear;
uniform vec3 hearth = vec3(0.0);
uniform float ember = 1.0;
uniform float clock = 0.0;
uniform float grain_stretch = 1.0;
uniform float detail = 1.5;
uniform float glow_gain = 1.0;
instance uniform float charring = 0.0;

varying vec3 obj;
varying vec3 world;

void vertex() {
	obj = VERTEX;
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec3 q = (obj + vec3(world.x, 0.0, world.z) * 0.13) * detail * vec3(1.0, grain_stretch, 1.0);
	float n = texture(noise_tex, q).r;
	float fine = texture(noise_tex, q * 3.7 + 0.21).r;
	vec3 from_hearth = world - hearth;
	float dist = length(from_hearth.xz);
	vec3 base = pow(COLOR.rgb, vec3(2.2)) * mix(0.62, 1.32, n) * mix(0.82, 1.16, fine);

	float burnt = clamp(charring * smoothstep(0.62, 0.2, dist + (n - 0.5) * 0.35) + charring * charring * 0.4, 0.0, 1.0);
	vec3 coal = vec3(0.022, 0.019, 0.018) * mix(0.6, 2.4, fine);
	base = mix(base, coal, burnt);
	base = mix(base, vec3(0.34, 0.32, 0.3), burnt * smoothstep(0.6, 0.78, n) * 0.55);

	float breathe = texture(noise_tex, world * 0.9 + vec3(0.0, clock * 0.09, clock * 0.05)).r;
	float crack = smoothstep(0.56, 0.38, fine * 0.6 + n * 0.4);
	float heat = COLOR.a * ember * mix(0.25, 1.5, smoothstep(0.32, 0.68, breathe)) * mix(crack, 1.0, 0.14);
	heat *= smoothstep(0.62, 0.12, dist);
	vec3 hot = mix(vec3(0.75, 0.05, 0.004), vec3(1.0, 0.42, 0.07), smoothstep(0.25, 1.1, heat));

	ALBEDO = base;
	ROUGHNESS = mix(0.93, 0.75, burnt);
	SPECULAR = 0.25;
	EMISSION = hot * heat * 3.4 * glow_gain;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4((vec3(fine, n, texture(noise_tex, q * 3.7 + 0.55).r) - 0.5) * 0.38, 0.0)).xyz);
}
