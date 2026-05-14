shader_type canvas_item;

void fragment() {
    float d = distance(UV, vec2(0.5));
    // smoothstep creates a clean anti-aliased edge
    COLOR.a *= smoothstep(0.5, 0.49, d);
}
