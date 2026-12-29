shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_schlick_ggx;

uniform sampler2D card : source_color, repeat_disable, filter_linear_mipmap;
uniform vec3 color_a : source_color = vec3(0.16, 0.25, 0.12);
uniform vec3 color_b : source_color = vec3(0.28, 0.37, 0.16);
uniform vec3 autumn_a : source_color = vec3(0.75, 0.50, 0.10);
uniform vec3 autumn_b : source_color = vec3(0.80, 0.30, 0.08);
uniform float deciduous = 0.0;
uniform float sway = 0.12;
uniform float glow = 0.35;
global uniform float w_snow;
global uniform float w_autumn;
global uniform float w_leaf_drop;
global uniform float w_wind;

#include "res://scripts/world/shaders/fade.gdshaderinc"

varying float shade;
varying float vary;
varying float leaf;
varying vec3 wnrm;
varying vec3 wpos;

void vertex() {
	vec3 o = MODEL_MATRIX[3].xyz;
	vary = fract(sin(dot(o.xz, vec2(12.9898, 78.233))) * 43758.5453);
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float t = TIME;
	float gust = 0.55 + 0.45 * sin(t * 0.35 + wp.x * 0.035 + wp.z * 0.02);
	vec3 off = vec3(sin(t * 1.3 + wp.x * 0.45 + wp.y * 0.3), sin(t * 1.9 + wp.x * 0.7 + wp.z * 0.9) * 0.45, cos(t * 1.1 + wp.z * 0.45));
	VERTEX += off * sway * COLOR.a * gust * (0.3 + w_wind);
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	shade = COLOR.r;
	leaf = COLOR.g;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	vec4 c = texture(card, UV);
	vec2 px = UV * 256.0;
	float mip = max(0.0, 0.5 * log2(max(dot(dFdx(px), dFdx(px)), dot(dFdy(px), dFdy(px)))));
	float a = c.a * (1.0 + mip * 0.32);
	if (!IN_SHADOW_PASS) {
		// A card seen from its edge is nothing but one smeared mip level.
		vec3 card_normal = cross(dFdx(VERTEX), dFdy(VERTEX));
		float facing = abs(dot(card_normal, normalize(VERTEX))) / max(length(card_normal), 1e-9);
		a *= smoothstep(0.06, 0.26, facing);
		a *= plant_cover(wpos, CAMERA_POSITION_WORLD, FRAGCOORD.xy);
	}
	if (leaf < w_leaf_drop * deciduous * 1.02) { a = 0.0; }
	vec3 col = mix(color_a, color_b, clamp(shade * 0.75 + vary * 0.4 - 0.05, 0.0, 1.0));
	float turn = smoothstep(0.0, 0.55, w_autumn * 1.5 - vary * 0.5 - leaf * 0.35) * deciduous;
	col = mix(col, mix(autumn_a, autumn_b, clamp(vary * 0.6 + leaf * 0.45, 0.0, 1.0)), turn);
	col *= c.rgb * (0.65 + 0.55 * shade);
	float snow = smoothstep(0.35, 0.75, wnrm.y * 0.7 + c.g * 0.45 + shade * 0.15 - 0.15) * smoothstep(0.15, 0.9, w_snow) * 0.92;
	col = mix(col, vec3(0.60, 0.66, 0.75), snow);
	ALBEDO = col;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = 0.42;
	ROUGHNESS = 0.85;
	SPECULAR = 0.18;
	NORMAL = normalize((VIEW_MATRIX * vec4(wnrm, 0.0)).xyz);
	BACKLIGHT = col * glow;
	AO = 0.5 + 0.5 * shade;
}
