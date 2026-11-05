// Ink outline (inverted hull): the back faces, pushed out along the normals, in a dark colour.
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_opaque;

uniform float thickness = 0.004;        // model units (before the character's scale)
uniform vec4 line_color : source_color = vec4(0.08, 0.06, 0.06, 1.0);

void vertex() {
	VERTEX += normalize(NORMAL) * thickness;
}

void fragment() {
	ALBEDO = line_color.rgb;
}
