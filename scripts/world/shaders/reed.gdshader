shader_type spatial;
render_mode cull_disabled, diffuse_burley;

#include "res://scripts/world/shaders/fade.gdshaderinc"

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	if (!IN_SHADOW_PASS && plant_cover(wpos, CAMERA_POSITION_WORLD, FRAGCOORD.xy) < 0.5) { discard; }
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.2;
}
