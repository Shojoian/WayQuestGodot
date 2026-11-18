extends Node2D

const ARROW_PTS := [
	Vector2(0, -16),
	Vector2(11, 13),
	Vector2(0, 7),
	Vector2(-11, 13)
]
const SHADOW_OFFSET := Vector2(2, 2.5)
const SHADOW_COLOR := Color(0.0, 0.0, 0.0, 0.45)
const BODY_COLOR := Color.WHITE
const BORDER_COLOR := Color(0.04, 0.07, 0.14, 1.0)
const BORDER_WIDTH := 2.0

func _draw() -> void:
	var shadow_pts := PackedVector2Array()
	var body_pts := PackedVector2Array()
	for p in ARROW_PTS:
		shadow_pts.append(p + SHADOW_OFFSET)
		body_pts.append(p)
	draw_colored_polygon(shadow_pts, SHADOW_COLOR)
	draw_colored_polygon(body_pts, BODY_COLOR)
	var closed_pts := body_pts.duplicate()
	closed_pts.append(body_pts[0])
	draw_polyline(closed_pts, BORDER_COLOR, BORDER_WIDTH, true)
