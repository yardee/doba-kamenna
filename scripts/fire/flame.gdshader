shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_draw_never, depth_test_disabled, cull_front, shadows_disabled, fog_disabled;

// Ray-marched flame inside a box; object space is metres, the hearth is at the origin.
uniform sampler3D noise_tex : repeat_enable, filter_linear;
uniform sampler2D depth_tex : hint_depth_texture, filter_nearest;
uniform vec3 half_box = vec3(1.0, 1.35, 1.0);
uniform float strength : hint_range(0.0, 1.0) = 0.7;
uniform float flare = 0.0;
uniform float clock = 0.0;
const int STEPS = 40;

varying vec3 local_vertex;

void vertex() {
	local_vertex = VERTEX;
}

float density(vec3 p, float height, float radius, out float heat) {
	float h = p.y / height;
	heat = 0.0;
	if (h > 1.25 || p.y < 0.0) {
		return 0.0;
	}
	float t = clock;
	vec3 q = p * vec3(0.62, 0.4, 0.62) - vec3(0.0, t * 0.62, 0.0);
	float n1 = texture(noise_tex, q).r;
	float n2 = texture(noise_tex, q.zyx * 1.3 + vec3(0.37, 0.0, 0.71)).r;
	vec2 sway = (vec2(n1, n2) - 0.5) * 1.15 * smoothstep(0.05, 1.0, h) * radius * 2.0;
	p.xz += sway;
	float ang = atan(p.z, p.x);
	float r = length(p.xz);
	// Tongues reach different heights around the hearth and trade places over time.
	float tongue = 0.66 + 0.34 * sin(ang * 3.0 + t * 0.9 + n1 * 5.0) * smoothstep(0.02, 0.25, r) + 0.18 * sin(t * 2.7);
	float hh = h / mix(1.0, tongue, 0.62);
	float profile = radius * (0.72 + 0.55 * smoothstep(0.0, 0.16, hh)) * pow(max(0.0, 1.0 - hh), 0.72);
	float body = 1.0 - r / max(profile, 0.001);
	vec3 f = p * vec3(2.1, 1.15, 2.1) - vec3(0.0, t * 1.75, 0.0);
	float fine = texture(noise_tex, f).r * 0.65 + texture(noise_tex, f * 2.1 + 0.3).r * 0.35;
	float d = body - (1.0 - fine) * (0.55 + 1.5 * hh) + 0.42;
	heat = clamp(d * 1.5 * (1.0 - hh * 0.55), 0.0, 1.0);
	return smoothstep(0.0, 0.32, d) * smoothstep(0.0, 0.07, p.y);
}

vec3 ramp(float h) {
	vec3 c = mix(vec3(0.62, 0.045, 0.004), vec3(1.0, 0.24, 0.018), smoothstep(0.0, 0.35, h));
	c = mix(c, vec3(1.0, 0.56, 0.1), smoothstep(0.3, 0.65, h));
	return mix(c, vec3(1.0, 0.86, 0.46), smoothstep(0.62, 1.0, h));
}

void fragment() {
	vec3 eye = (inverse(MODEL_MATRIX) * vec4(CAMERA_POSITION_WORLD, 1.0)).xyz;
	vec3 dir = normalize(local_vertex - eye);
	float height = mix(0.35, 1.75, strength) * (1.0 + flare * 0.35);
	float radius = mix(0.13, 0.43, strength) * (1.0 + flare * 0.12);
	// March only the part of the box the current flame can reach, so small fires get finer steps.
	vec2 reach = min(vec2(radius * 2.0, height * 1.15), vec2(half_box.x, half_box.y * 2.0));
	vec3 lo = (vec3(-reach.x, 0.0, -reach.x) - eye) / dir;
	vec3 hi = (vec3(reach.x, reach.y, reach.x) - eye) / dir;
	vec3 tmin = min(lo, hi);
	vec3 tmax = max(lo, hi);
	float t0 = max(max(tmin.x, max(tmin.y, tmin.z)), 0.0);
	float t1 = min(tmax.x, min(tmax.y, tmax.z));

	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 view = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	vec3 hit = (inverse(MODEL_MATRIX) * INV_VIEW_MATRIX * vec4(view.xyz / view.w, 1.0)).xyz;
	t1 = min(t1, distance(eye, hit));
	if (t1 <= t0 || strength <= 0.001) {
		discard;
	}

	float stride = (t1 - t0) / float(STEPS);
	float jitter = fract(52.9829189 * fract(dot(FRAGCOORD.xy, vec2(0.06711056, 0.00583715))));
	vec3 glow = vec3(0.0);
	float through = 1.0;
	for (int i = 0; i < STEPS; i++) {
		vec3 p = eye + dir * (t0 + (float(i) + jitter) * stride);
		float heat;
		float d = density(p, height, radius, heat);
		if (d > 0.0) {
			float a = 1.0 - exp(-d * stride * 9.0);
			glow += ramp(heat) * (0.5 + 2.3 * heat) * a * through;
			through *= 1.0 - a * 0.85;
			if (through < 0.03) {
				break;
			}
		}
	}
	ALBEDO = glow;
	ALPHA = (1.0 - through) * 0.75;
	PREMUL_ALPHA_FACTOR = 1.0;
}
