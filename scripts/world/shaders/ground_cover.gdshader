shader_type spatial;
render_mode cull_disabled, world_vertex_coords, diffuse_burley, shadows_disabled;
// Instances live in one tile of size `tile` that wraps around the camera, so the cover is endless and static on the CPU.

uniform sampler2D height_tex : repeat_disable, filter_linear;
uniform sampler2D mask_tex : repeat_disable, filter_linear;
uniform sampler2D card : source_color, repeat_disable, filter_linear_mipmap;
uniform bool use_card = false;
uniform float tile = 80.0;
uniform float inner = 0.0;
uniform vec4 channel = vec4(1.0, 0.0, 0.0, 0.0);
uniform vec3 base_color : source_color = vec3(0.17, 0.215, 0.085);
uniform vec3 tip_color : source_color = vec3(0.42, 0.455, 0.20);
uniform vec3 autumn_color : source_color = vec3(0.60, 0.46, 0.22);
uniform float petals = 0.0;
uniform float hardy = 1.0;
global uniform float w_snow;
global uniform float w_autumn;
global uniform float w_wind;
global uniform vec3 w_player;

varying float tip;
varying float vary;
varying float hue;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

void vertex() {
	vec2 p0 = MODEL_MATRIX[3].xz;
	vec2 cam = CAMERA_POSITION_WORLD.xz;
	vec2 d = mod(p0 - cam + tile * 0.5, tile) - tile * 0.5;
	vec2 p = cam + d;
	float dist = length(d);
	vec2 cell = floor(p * 4.0 + 0.5);
	vary = hash(p0);
	hue = hash(p0 + 7.7);
	vec2 uv = (p + 150.5) / 301.0;
	float density = dot(textureLod(mask_tex, uv, 0.0), channel);
	float size = smoothstep(vary - 0.02, vary + 0.35, density);
	size *= 1.0 - smoothstep(tile * 0.36, tile * 0.495, dist);
	size *= smoothstep(inner * 0.8, inner * 1.1 + 0.001, dist);
	size *= mix(1.0, hardy * 0.8 * step(hue, 0.55), w_snow);
	if (abs(p.x) > 149.0 || abs(p.y) > 149.0) { size = 0.0; }
	float h = textureLod(height_tex, uv, 0.0).r;
	tip = COLOR.r;
	vec3 local = VERTEX - MODEL_MATRIX[3].xyz;
	local *= size;
	float bend = COLOR.a * local.y;
	float gust = sin(TIME * 1.5 + p.x * 0.18 + p.y * 0.11) * 0.5 + sin(TIME * 2.7 + p.x * 0.6 + vary * 6.0) * 0.22;
	local.xz += vec2(0.8, 0.45) * (gust * 0.35 + 0.12) * bend * (0.3 + w_wind) * 1.6;
	vec2 away = p - w_player.xz;
	float push = (1.0 - smoothstep(0.25, 0.95, length(away))) * step(abs(h - w_player.y), 1.5);
	local.xz += normalize(away + 0.001) * push * local.y * 0.9;
	local.y *= 1.0 - push * 0.55;
	VERTEX = vec3(p.x, h - 0.03, p.y) + local;
	if (size < 0.03) { VERTEX = vec3(p.x, -50.0, p.y); }
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.72));
}

void fragment() {
	vec3 tint = mix(base_color, tip_color, tip * 0.85 + (vary - 0.5) * 0.25);
	tint = mix(tint, autumn_color * (0.45 + 0.65 * tip), clamp(w_autumn * 0.9 + step(0.86, hue) * 0.35, 0.0, 1.0));
	if (petals > 0.5 && COLOR.g > 0.5) {
		tint = hue < 0.34 ? vec3(0.78, 0.74, 0.62) : (hue < 0.62 ? vec3(0.72, 0.50, 0.09) : (hue < 0.85 ? vec3(0.36, 0.22, 0.52) : vec3(0.62, 0.16, 0.14)));
		tint = mix(tint * (0.7 + 0.4 * tip), vec3(0.62, 0.38, 0.04), step(0.5, COLOR.b));
	}
	if (use_card) {
		vec4 c = texture(card, UV);
		tint *= c.rgb;
		ALPHA = c.a * 1.2;
		ALPHA_SCISSOR_THRESHOLD = 0.4;
	}
	tint = mix(tint, vec3(0.60, 0.66, 0.75), smoothstep(0.25, 1.0, tip) * w_snow * 0.8);
	ALBEDO = tint;
	ROUGHNESS = 0.9;
	SPECULAR = 0.12;
	BACKLIGHT = tint * 0.45;
	AO = 0.45 + 0.55 * tip;
	if (!FRONT_FACING) { NORMAL = -NORMAL; }
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.6));
}
