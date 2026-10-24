extends Control
## A compact compass card for the map corner.
##
## The dial turns with `heading_deg`, so the direction being shown sits under the
## fixed white bar at the top; the red wedge marks north, and an optional amber
## needle points at `bearing_deg` (the destination). The letters stay upright
## while they travel around the ring, the way a phone compass draws them - see the
## iPhone compass screenshots this was modelled on.

signal pressed

## Direction the top bar currently shows, degrees clockwise from north.
var heading_deg := 0.0
## Optional absolute bearing for the amber needle (NAN hides it).
var bearing_deg := NAN
## Bold face for the cardinal letters; falls back to the theme font.
var font: Font

const LETTERS := ["N", "E", "S", "W"]
const C_INK := Color("17202b")
const C_NORTH := Color("c0392b")
const C_NEEDLE := Color("f0a02a")
## Ticks every 10 degrees: denser than that turns to mush at 110 px.
const TICK_STEP := 10.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	resized.connect(queue_redraw)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			accept_event()
			pressed.emit()


## Sets both needles at once and repaints.
func set_directions(shown_deg: float, needle_deg: float = NAN) -> void:
	heading_deg = shown_deg
	bearing_deg = needle_deg
	queue_redraw()


func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.5 - 13.0
	if r < 20.0:
		return
	var face := font if font != null else get_theme_default_font()

	# face and rim
	draw_circle(c, r, Color(0.949, 0.957, 0.973, 0.85))
	draw_arc(c, r, 0.0, TAU, 96, Color(C_INK, 0.14), 1.2, true)

	# ticks: long on the cardinals, medium every 45 degrees, short elsewhere
	var count := int(360.0 / TICK_STEP)
	for i in count:
		var tick_deg := i * TICK_STEP
		var a := deg_to_rad(tick_deg - heading_deg)
		var dir := Vector2(sin(a), -cos(a))
		var cardinal := fposmod(tick_deg, 90.0) < 0.01
		var medium := fposmod(tick_deg, 45.0) < 0.01
		var inner := r - (10.0 if cardinal else (7.0 if medium else 4.5))
		var col: Color = Color(C_INK, 0.58 if cardinal else (0.34 if medium else 0.20))
		draw_line(c + dir * inner, c + dir * (r - 2.0), col,
			1.9 if cardinal else (1.5 if medium else 1.0), true)

	# cardinal letters, upright, between the ticks and the cross
	for i in 4:
		var a := deg_to_rad(i * 90.0 - heading_deg)
		var dir := Vector2(sin(a), -cos(a))
		var p := c + dir * (r - 19.0)
		var north := i == 0
		_draw_text_centered(face, LETTERS[i], p, 12 if north else 10,
			Color(C_INK, 0.92) if north else Color(C_INK, 0.52))

	# centre cross
	draw_line(c - Vector2(r * 0.30, 0.0), c + Vector2(r * 0.30, 0.0),
		Color(C_INK, 0.20), 1.1, true)
	draw_line(c - Vector2(0.0, r * 0.30), c + Vector2(0.0, r * 0.30),
		Color(C_INK, 0.20), 1.1, true)

	# red wedge marking north on the dial
	_draw_wedge(c, -heading_deg, r + 1.5, r + 6.5, 18.0, C_NORTH)

	# fixed indicator: the heading the card is showing
	draw_line(c + Vector2(0.0, -r - 9.0), c + Vector2(0.0, -r + 7.0),
		Color(C_INK, 0.88), 2.4, true)

	# amber needle toward the destination
	if not is_nan(bearing_deg):
		var na := deg_to_rad(bearing_deg - heading_deg)
		var dir := Vector2(sin(na), -cos(na))
		var tip := c + dir * (r - 12.0)
		var base_c := c + dir * 6.0
		var side := Vector2(-dir.y, dir.x) * 4.2
		draw_colored_polygon(PackedVector2Array([tip, base_c + side, base_c - side]),
			C_NEEDLE)


## Filled wedge whose apex sits `outer` px from the centre at `angle_deg`, with a
## `half_width_deg` half-angle - the small triangles on the rim.
func _draw_wedge(c: Vector2, angle_deg: float, inner: float, outer: float,
		half_width_deg: float, col: Color) -> void:
	var a := deg_to_rad(angle_deg)
	var dir := Vector2(sin(a), -cos(a))
	var side := Vector2(-dir.y, dir.x)
	var half := tan(deg_to_rad(half_width_deg)) * inner
	draw_colored_polygon(PackedVector2Array([
		c + dir * outer,
		c + dir * inner + side * half,
		c + dir * inner - side * half,
	]), col)


func _draw_text_centered(face: Font, txt: String, p: Vector2, font_size: int,
		col: Color) -> void:
	var extent := face.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size)
	draw_string(face, p + Vector2(-extent.x * 0.5, extent.y * 0.5 - 2.0), txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, col)
