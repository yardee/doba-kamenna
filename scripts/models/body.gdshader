shader_type spatial;

uniform vec3 skin_tint : source_color = vec3(0.7, 0.5, 0.37);
uniform vec3 hair_tint : source_color = vec3(0.2, 0.13, 0.08);
uniform vec3 fur_tint : source_color = vec3(0.5, 0.36, 0.24);
uniform float eye_glow = 0.0;
uniform float detail = 26.0;
global uniform float w_night;

varying vec3 local_pos;
varying flat int region;
varying flat float moonlit;

float hash(vec3 p) {
	p = fract(p * vec3(0.1031, 0.1030, 0.0973));
	p += dot(p, p.yxz + 33.33);
	return fract((p.x + p.y) * p.z);
}

float vnoise(vec3 p) {
	vec3 i = floor(p);
	vec3 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(
		mix(mix(hash(i), hash(i + vec3(1, 0, 0)), f.x), mix(hash(i + vec3(0, 1, 0)), hash(i + vec3(1, 1, 0)), f.x), f.y),
		mix(mix(hash(i + vec3(0, 0, 1)), hash(i + vec3(1, 0, 1)), f.x), mix(hash(i + vec3(0, 1, 1)), hash(i + vec3(1, 1, 1)), f.x), f.y), f.z);
}

void vertex() {
	local_pos = VERTEX;
	// Not under the cave roof, where the fire is the only light.
	vec3 at = MODEL_MATRIX[3].xyz;
	moonlit = at.z < -38.0 && at.z > -70.0 && abs(at.x) < 18.0 && at.y < 9.0 ? 0.0 : w_night;
	region = int(UV.x + 0.5);
}

void fragment() {
	vec3 col = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	float fade = clamp(1.4 - length(VERTEX) * 0.045, 0.0, 1.0);
	float fine = vnoise(local_pos * detail * vec3(3.0, 1.2, 1.6));
	float broad = vnoise(local_pos * detail * 0.22 + 7.0);
	float furry = 1.0 + ((fine - 0.5) * 0.55 * fade + (broad - 0.5) * 0.3);
	ROUGHNESS = 0.92;
	SPECULAR = 0.25;
	if (region == 1) {
		col *= skin_tint * 1.5 * (1.0 + (broad - 0.5) * 0.16 + (fine - 0.5) * 0.05);
		ROUGHNESS = 0.66;
		SPECULAR = 0.35;
	} else if (region == 2) {
		col *= hair_tint * 1.5 * furry;
		ROUGHNESS = 0.72;
		SPECULAR = 0.4;
	} else if (region == 3) {
		col *= fur_tint * 1.5 * furry;
	} else if (region == 4) {
		ROUGHNESS = 0.22;
		SPECULAR = 0.4;
		EMISSION = col * eye_glow;
	} else if (region == 5) {
		col *= 1.0 + (broad - 0.5) * 0.35;
		ROUGHNESS = 0.45;
		SPECULAR = 0.45;
	} else {
		col *= furry;
	}
	ALBEDO = col;
	if (region != 4 && region != 5) {
		RIM = 0.25;
		RIM_TINT = 0.8;
		// Moonlight on the outline, so that bodies stay readable against dark ground.
		float edge = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 2.5);
		EMISSION = vec3(0.10, 0.14, 0.22) * (0.08 + edge) * moonlit * 0.28;
	}
}
