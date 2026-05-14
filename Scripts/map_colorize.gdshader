shader_type canvas_item;

uniform vec4 color : source_color = vec4(0.4, 0.8, 1.0, 1.0);

void fragment() {
    vec4 tex = texture(TEXTURE, UV);
    // If the pixel is not transparent, replace its color with the uniform color
    // This turns the black SVG lines into the specified color
    COLOR = vec4(color.rgb, tex.a);
}
