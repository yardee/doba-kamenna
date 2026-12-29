shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx, depth_draw_always;

uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D n_fine : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_fine : repeat_enable, filter_linear_mipmap_anisotropic;
uniform sampler2D t_fbm : repeat_enable, filter_linear_mipmap;
uniform sampler2D height_tex : repeat_disable, filter_linear;
global uniform float w_snow;
global uniform float w_night;

varying vec3 wpos;

float bed(vec2 p) {
	return textureLod(height_tex, (p + 150.5) / 301.0, 0.0).r;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 ripple(vec2 uv, float speed) {
	float a = fract(TIME * 0.22);
	float b = fract(TIME * 0.22 + 0.5);
	vec2 flow = vec2(-speed, 0.0);
	vec2 na = texture(n_fine, uv + flow * a).xy * 2.0 - 1.0;
	vec2 nb = texture(n_fine, uv + flow * b + 0.37).xy * 2.0 - 1.0;
	return mix(na, nb, abs(a * 2.0 - 1.0));
}

void fragment() {
	float depth_here = max(0.0, -bed(wpos.xz));
	depth_here = mix(depth_here, 2.0, smoothstep(138.0, 149.0, abs(wpos.x)));
	float shallow = 1.0 - smoothstep(0.15, 0.75, depth_here);
	float speed = mix(0.35, 0.7, shallow);
	vec2 r = ripple(UV * vec2(0.10, 0.16), speed) * 0.55 + ripple(UV * vec2(0.27, 0.42), speed * 1.5) * 0.5;
	float choppy = mix(0.16, 0.42, shallow);
	vec3 wn = normalize(vec3(r.x * choppy, 1.0, r.y * choppy));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float raw = texture(depth_tex, SCREEN_UV).r;
	vec4 up = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, raw, 1.0);
	float thick = max(0.0, VERTEX.z - up.z / up.w);
	vec2 suv = SCREEN_UV + wn.xz * 0.05 * clamp(thick, 0.0, 1.0);
	float raw2 = texture(depth_tex, suv).r;
	vec4 up2 = INV_PROJECTION_MATRIX * vec4(suv * 2.0 - 1.0, raw2, 1.0);
	float thick2 = VERTEX.z - up2.z / up2.w;
	if (thick2 < 0.0) { suv = SCREEN_UV; thick2 = thick; }
	vec3 under = textureLod(screen_tex, suv, 0.0).rgb;

	vec3 absorb = exp(-thick2 * vec3(1.35, 0.62, 0.72));
	vec3 body = mix(vec3(0.022, 0.048, 0.034), vec3(0.008, 0.023, 0.022), smoothstep(0.4, 2.0, depth_here));
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 5.0);

	float n1 = texture(t_fine, UV * vec2(0.16, 0.3) - vec2(TIME * 0.16, 0.0)).r;
	float n2 = texture(t_fbm, UV * vec2(0.05, 0.22) - vec2(TIME * 0.055, 0.02)).r;
	float edge = 1.0 - smoothstep(0.02, 0.32, depth_here + (n1 - 0.5) * 0.16);
	float rapids = shallow * smoothstep(0.52, 0.72, n1 * 0.6 + n2 * 0.5);
	float streak = smoothstep(0.66, 0.78, n2 * 0.75 + n1 * 0.3) * 0.35;
	float foam = clamp(edge * (0.25 + 0.75 * smoothstep(0.42, 0.62, n1)) * 0.75 + rapids * 0.7 + streak * 0.5, 0.0, 0.8);

	float ice = smoothstep(0.55, 0.9, w_snow) * (1.0 - smoothstep(0.25, 1.15, depth_here + (n2 - 0.5) * 0.9));
	foam *= 1.0 - ice;

	ALBEDO = mix(mix(body, vec3(0.50, 0.54, 0.52), foam), vec3(0.62, 0.72, 0.78), ice * 0.9);
	EMISSION = under * absorb * (1.0 - foam) * (1.0 - fres * 0.85) * (1.0 - ice * 0.85);
	ROUGHNESS = mix(mix(0.07, 0.75, foam), 0.35, ice);
	METALLIC = 0.0;
	SPECULAR = 0.6;
	ALPHA = clamp(smoothstep(0.0, 0.10, thick + 0.02), 0.0, 1.0);
}
