shader_type spatial;

uniform float wag = 1.0;
uniform float phase = 0.0;

void vertex() {
	float t = clamp((0.15 - VERTEX.y) / 0.35, 0.0, 1.0);
	float swing = sin(phase - t * 3.4) * wag * (0.004 + 0.045 * t * t);
	VERTEX.x += swing;
}

void fragment() {
	vec3 col = mix(pow((COLOR.rgb + 0.055) / 1.055, vec3(2.4)), COLOR.rgb / 12.92, lessThan(COLOR.rgb, vec3(0.04045)));
	ALBEDO = col * vec3(0.9, 0.95, 0.85);
	ROUGHNESS = 0.32;
	SPECULAR = 0.6;
}
