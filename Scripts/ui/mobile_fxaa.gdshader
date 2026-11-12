// Scripts/ui/mobile_fxaa.gdshader
// Phones only (MobileTuner): one full-screen pass over the 3D picture, under every interface layer so
// text and buttons are not touched.
//  - Edge smoothing (FXAA): the jagged edges of the 3D models, the job MSAA would do, which the
//    Compatibility renderer on a phone cannot afford (MSAA leaked memory on the Adreno 619).
//  - Sharpening: the phone draws the 3D smaller than the screen and stretches it, which blurs the
//    models; a contrast-adaptive sharpen (in the spirit of AMD CAS) brings the detail back. It is held
//    to the brightness range of the neighbours, so it adds no bright or dark halos.
// "step" is how many screen pixels one 3D pixel covers, so both work at the size the 3D was drawn.
shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform float step = 1.0;
uniform bool fxaa_on = true;
uniform float sharpen : hint_range(0.0, 1.0) = 0.0;

const float REDUCE_MIN = 1.0 / 128.0;
const float REDUCE_MUL = 1.0 / 8.0;
const float SPAN_MAX = 6.0;
const vec3 LUMA = vec3(0.299, 0.587, 0.114);

vec3 sharpened(vec2 uv, vec2 px, vec3 m) {
	vec3 n = texture(screen_tex, uv + vec2(0.0, -px.y)).rgb;
	vec3 s = texture(screen_tex, uv + vec2(0.0, px.y)).rgb;
	vec3 e = texture(screen_tex, uv + vec2(px.x, 0.0)).rgb;
	vec3 w = texture(screen_tex, uv + vec2(-px.x, 0.0)).rgb;
	vec3 lo = min(m, min(min(n, s), min(e, w)));
	vec3 hi = max(m, max(max(n, s), max(e, w)));
	// Less sharpening where the contrast is already high (edges), more on soft detail.
	vec3 amount = sqrt(clamp(min(lo, 1.0 - hi) / max(hi, vec3(0.0001)), 0.0, 1.0)) * sharpen;
	vec3 wgt = -amount * 0.2;
	vec3 c = (m + (n + s + e + w) * wgt) / (1.0 + 4.0 * wgt);
	return clamp(c, lo, hi);
}

// Low: the same job with 3 reads instead of 5. Two reads between pixels, each the average of four
// (the texture filter does the averaging for free), give the blur; the picture minus its blur is the
// detail, which is added back stronger. The change is capped so dark edges get no bright rim.
vec3 sharpened_light(vec2 uv, vec2 px, vec3 m) {
	vec2 o = px * 0.75;
	vec3 blur = 0.5 * (texture(screen_tex, uv + o).rgb + texture(screen_tex, uv - o).rgb);
	vec3 detail = m - blur;
	// big differences are edges that already look sharp: they get less, so no rim appears
	detail *= sharpen * 1.2 / (1.0 + 10.0 * abs(detail));
	return clamp(m + clamp(detail, vec3(-0.05), vec3(0.05)), 0.0, 1.0);
}

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE * step;
	vec2 uv = SCREEN_UV;
	vec3 m = texture(screen_tex, uv).rgb;
	if (!fxaa_on) {
		COLOR = vec4(sharpen > 0.0 ? sharpened_light(uv, px, m) : m, 1.0);
	} else {
	vec3 outc = m;
	bool edge = false;
	if (fxaa_on) {
		float lm = dot(m, LUMA);
		float nw = dot(texture(screen_tex, uv + vec2(-0.5, -0.5) * px).rgb, LUMA);
		float ne = dot(texture(screen_tex, uv + vec2(0.5, -0.5) * px).rgb, LUMA);
		float sw = dot(texture(screen_tex, uv + vec2(-0.5, 0.5) * px).rgb, LUMA);
		float se = dot(texture(screen_tex, uv + vec2(0.5, 0.5) * px).rgb, LUMA);
		float lo = min(lm, min(min(nw, ne), min(sw, se)));
		float hi = max(lm, max(max(nw, ne), max(sw, se)));
		if (hi - lo >= max(0.04, hi * 0.15)) {
			edge = true;
			vec2 dir = vec2(-((nw + ne) - (sw + se)), (nw + sw) - (ne + se));
			float reduce = max((nw + ne + sw + se) * 0.25 * REDUCE_MUL, REDUCE_MIN);
			float rcp_min = 1.0 / (min(abs(dir.x), abs(dir.y)) + reduce);
			dir = clamp(dir * rcp_min, vec2(-SPAN_MAX), vec2(SPAN_MAX)) * px;
			vec3 a = 0.5 * (texture(screen_tex, uv + dir * (1.0 / 3.0 - 0.5)).rgb + texture(screen_tex, uv + dir * (2.0 / 3.0 - 0.5)).rgb);
			vec3 b = a * 0.5 + 0.25 * (texture(screen_tex, uv - dir * 0.5).rgb + texture(screen_tex, uv + dir * 0.5).rgb);
			float lb = dot(b, LUMA);
			outc = (lb < lo || lb > hi) ? a : b;
		}
	}
	// Smoothed edges stay smooth; everything else gets its detail back.
	if (sharpen > 0.0 && !edge) {
		outc = sharpened(uv, px, m);
	}
	COLOR = vec4(outc, 1.0);
	}
}
