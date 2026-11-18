// Scripts/ui/mobile_backdrop.gdshader
// Phones only (MobileBackdrop.gd): shows the pictures of the campus taken from the middle of the
// classroom on a box around it. Each point of the box looks up the picture that the camera saw in its
// direction, so from the middle it matches exactly; the box sides stand about where the trees are and
// its floor is the real ground, so from elsewhere in the room it stays close.
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D face0 : filter_linear_mipmap, repeat_disable;
uniform sampler2D face1 : filter_linear_mipmap, repeat_disable;
uniform sampler2D face2 : filter_linear_mipmap, repeat_disable;
uniform sampler2D face3 : filter_linear_mipmap, repeat_disable;
uniform sampler2D face4 : filter_linear_mipmap, repeat_disable;
// Where the pictures were taken, and each picture's camera: forward, right, up.
uniform vec3 center;
uniform vec3 fwd[5];
uniform vec3 right[5];
uniform vec3 up[5];

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

vec2 face_uv(vec3 d, int i) {
	float z = max(dot(d, fwd[i]), 0.0001);
	vec2 p = vec2(dot(d, right[i]), dot(d, up[i])) / z;      // the cameras had a 90 degree view
	return clamp(vec2(p.x * 0.5 + 0.5, 0.5 - p.y * 0.5), vec2(0.001), vec2(0.999));
}

void fragment() {
	vec3 d = normalize(wpos - center);
	int best = 0;
	float most = dot(d, fwd[0]);
	for (int i = 1; i < 5; i++) {
		float v = dot(d, fwd[i]);
		if (v > most) {
			most = v;
			best = i;
		}
	}
	vec2 uv = face_uv(d, best);
	vec3 c;
	if (best == 0) {
		c = texture(face0, uv).rgb;
	} else if (best == 1) {
		c = texture(face1, uv).rgb;
	} else if (best == 2) {
		c = texture(face2, uv).rgb;
	} else if (best == 3) {
		c = texture(face3, uv).rgb;
	} else {
		c = texture(face4, uv).rgb;
	}
	ALBEDO = c;
}
