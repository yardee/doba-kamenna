shader_type spatial;
render_mode unshaded, world_vertex_coords, cull_disabled, shadows_disabled, depth_draw_never;

uniform float amount = 0.0;
uniform vec3 tint = vec3(0.9);
uniform vec3 box = vec3(26.0, 16.0, 26.0);
varying float fade;

void vertex() {
	vec3 p0 = MODEL_MATRIX[3].xyz;
	float r = fract(p0.x * 7.31 + p0.z * 3.17);
	vec3 q = p0;
	q.y -= TIME * (1.1 + r * 0.9);
	q.x += sin(TIME * 0.6 + r * 20.0) * 0.6 + TIME * 0.5;
	q.z += cos(TIME * 0.5 + r * 31.0) * 0.6;
	vec3 c = CAMERA_POSITION_WORLD;
	vec3 d = mod(q - c + box * 0.5, box) - box * 0.5;
	vec3 p = c + d;
	fade = (1.0 - smoothstep(9.0, 12.8, length(d.xz))) * smoothstep(0.5, 1.6, length(d));
	bool cave = p.z < -38.0 && p.z > -63.0 && abs(p.x) < 11.5 && p.y < 11.0;
	float size = (r < amount && !cave) ? 0.018 + 0.022 * fract(r * 13.0) : 0.0;
	VERTEX = p + (INV_VIEW_MATRIX * vec4((UV - 0.5) * size * 2.0, 0.0, 0.0)).xyz;
}

void fragment() {
	ALBEDO = tint;
	ALPHA = smoothstep(0.5, 0.15, length(UV - 0.5)) * fade * 0.85;
}
