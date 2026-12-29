// Plants next to the lens and between the lens and the player dissolve in a dither pattern. Shadows stay whole.
global uniform vec3 w_player;

float plant_cover(vec3 world_pos, vec3 lens, vec2 pixel) {
	vec3 to = world_pos - lens;
	float cover = smoothstep(0.45, 1.3, length(to));
	vec3 body = w_player + vec3(0.0, 1.0, 0.0) - lens;
	float reach = length(body);
	if (reach < 6.0) {
		float along = dot(to, body) / max(reach * reach, 0.01);
		vec3 off = to - body * along;
		off.y *= 0.55;
		float gap = length(off) / mix(0.35, 0.62, clamp(along, 0.0, 1.0));
		float before = 1.0 - smoothstep(0.86, 1.0, along);
		cover = min(cover, 1.0 - (1.0 - smoothstep(0.75, 1.35, gap)) * before * 0.9);
	}
	float dither = fract(52.9829189 * fract(dot(floor(pixel), vec2(0.06711056, 0.00583715))));
	return step(dither, cover - 0.001);
}
