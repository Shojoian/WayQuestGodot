// Cel shading for the characters: flat colour areas with a soft two-step light ramp and a little
// rim light, in the cartoon style of the character art.
shader_type spatial;
render_mode cull_back, depth_draw_opaque;

uniform vec4 albedo_color : source_color = vec4(1.0);
uniform float shade_floor = 0.6;        // the sun's shadow side, relative to its lit side
uniform float rim_strength = 0.2;
uniform float gloss = 0.0;              // a small toon highlight (hair, shoes, glasses)
uniform bool two_sided = false;         // thin shells (hair): light the inside too

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
	if (two_sided && !FRONT_FACING) {
		NORMAL = -NORMAL;
	}
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	float band = smoothstep(-0.02, 0.10, ndl);
	float lit;
	if (LIGHT_IS_DIRECTIONAL) {
		lit = mix(shade_floor, 1.0, band * ATTENUATION);      // shadow sides stay a flat shade, not black
	} else {
		lit = mix(shade_floor, 1.0, band) * ATTENUATION;      // lamps fade with distance as usual
	}
	lit *= 1.0 + 0.06 * smoothstep(0.55, 0.65, ndl);
	DIFFUSE_LIGHT += LIGHT_COLOR * lit / PI;
	float rim = pow(clamp(1.0 - dot(NORMAL, VIEW), 0.0, 1.0), 3.0) * smoothstep(-0.2, 0.3, ndl);
	DIFFUSE_LIGHT += LIGHT_COLOR * rim * rim_strength * (LIGHT_IS_DIRECTIONAL ? 1.0 : ATTENUATION) / PI;
	if (gloss > 0.0) {
		float h = dot(NORMAL, normalize(LIGHT + VIEW));
		SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * smoothstep(0.975, 0.99, h) * gloss / PI;
	}
}
