shader_type canvas_item;

uniform vec4 bg_color : source_color = vec4(0.043, 0.078, 0.067, 1.0); // #0b1411
uniform vec4 glow_color : source_color = vec4(0.063, 0.725, 0.506, 0.08); // Emerald #10b981
uniform vec4 slate_glow : source_color = vec4(0.12, 0.18, 0.28, 0.25);

void fragment() {
	vec2 uv = UV;
	
	// Soft ambient glow centered behind the logo
	float top_dist = distance(uv, vec2(0.5, 0.35));
	float top_glow = clamp(1.0 - top_dist / 0.55, 0.0, 1.0);
	top_glow = top_glow * top_glow;
	
	// Soft bottom-mid emerald glow
	float bot_dist = distance(uv, vec2(0.5, 0.75));
	float bot_glow = clamp(1.0 - bot_dist / 0.5, 0.0, 1.0);
	bot_glow = bot_glow * bot_glow;
	
	// Glow uniforms are additive tints; their alpha sets strength.
	vec3 col = bg_color.rgb + slate_glow.rgb * slate_glow.a * top_glow;
	col += glow_color.rgb * glow_color.a * bot_glow;
	
	COLOR = vec4(col, 1.0);
}
