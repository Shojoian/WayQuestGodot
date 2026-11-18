extends Control
## Draws the WayQuest campus map from wayquest_map_data.json.
## Attach to a Control node inside your Location Map panel.
## Buildings highlight on hover and emit building_clicked(id) on click.

signal building_clicked(id: int)

@export_file("*.json") var data_path: String = "res://wayquest_map_data.json"
@export var player_icon_texture: Texture2D = preload("res://assets/minimapiconv2.png")
@export var building_names: Dictionary = {
	3: "Canteen",
	"Area 4": "Canteen",
}

const CAMPUS_FILL := Color(0.84, 0.92, 1.0, 0.47)
const CAMPUS_LINE := Color(0.31, 0.55, 1.0, 1.0)
const BLDG_FILL := Color(0.925, 0.953, 1.0, 1.0)
const BLDG_HOVER := Color(1.0, 0.85, 0.35, 1.0)
const BLDG_LINE := Color(0.12, 0.25, 0.55, 1.0)
const SHADOW := Color(0.04, 0.1, 0.24, 0.35)
const DOT := Color(0.15, 0.45, 1.0, 1.0)

var _img_size := Vector2(1024, 1024)
var _campus := PackedVector2Array()   # normalized 0..1
var _buildings: Array = []            # {id, source_name, name, poly, center}
var _hovered := -1
var _hover_mouse_pos := Vector2.ZERO
var _markers: Array = []              # building ids that get a dot
var _player_pos := Vector2.ZERO       # in SVG/DB coordinates (0..2000) or normalized
var _player_rot: float = 0.0          # in degrees
var _player_visible: bool = false


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_data()
	resized.connect(queue_redraw)


func _load_data() -> void:
	var f := FileAccess.open(data_path, FileAccess.READ)
	if f == null:
		push_error("Map data not found: " + data_path)
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	_img_size = Vector2(d["image_size"][0], d["image_size"][1])
	_campus = _to_poly(d["campus"])
	_buildings.clear()
	for b in d["buildings"]:
		var orig_center := Vector2(b["center"][0], b["center"][1])
		_buildings.append({
			"id": int(b["id"]),
			"source_name": str(b.get("source_name", "")),
			"name": str(b.get("name", "")),
			"poly": _to_poly(b["points"]),
			"center": orig_center,
		})
	queue_redraw()


func _get_building_name(b: Dictionary) -> String:
	if not b.get("name", "").is_empty():
		return b["name"]
	if building_names.has(b.get("id")):
		return str(building_names[b.get("id")])
	if building_names.has(b.get("source_name")):
		return str(building_names[b.get("source_name")])
	return ""


func _to_poly(arr: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in arr:
		# 180 degree rotation: x -> 1.0 - x, y -> 1.0 - y
		out.append(Vector2(float(p[0]), float(p[1])))
	return out


## Show a blue dot on the given building ids (e.g. your 25 locations).
func set_markers(building_ids: Array) -> void:
	_markers = building_ids
	queue_redraw()


var _route_points: Array[Vector2] = []
var _route_color: Color = Color(0.15, 0.45, 1.0, 1.0)


func draw_path(db_points: Array, color: Color = Color(0.15, 0.45, 1.0, 1.0)) -> void:
	_route_points.clear()
	_route_color = color
	for p in db_points:
		var np: Vector2 = _db_to_norm(Vector2(p.x, p.y))
		_route_points.append(np)
	queue_redraw()


func update_player_position(map_x: float, map_y: float) -> void:
	if map_x == 0 and map_y == 0:
		_player_visible = false
	else:
		_player_visible = true
		_player_pos = Vector2(map_x, map_y)
	queue_redraw()


func update_player_rotation(angle_degrees: float) -> void:
	# called every frame by the 360 view: only redraw when the heading moved
	if is_equal_approx(angle_degrees, _player_rot):
		return
	_player_rot = angle_degrees
	if _player_visible:
		queue_redraw()


# --- coordinate helpers: keep aspect ratio, centered in the control ---
func _scale() -> float:
	return minf(size.x / _img_size.x, size.y / _img_size.y)

func _db_to_norm(p: Vector2) -> Vector2:
	if p.x <= 1.0 and p.y <= 1.0:
		return p
	var mx := (p.x / 2171.0) * 1024.0 - 983.6544
	var my := (p.y / 1679.0) * 799.0 - 39.6304
	var px := 713.0 + (mx * 0.802252 - my * -0.454656)
	var py := 42.0 + (mx * -0.454656 + my * 0.802252)
	return Vector2(px / 1024.0, py / 1024.0)

## Where a node's map_x / map_y (DB coordinates) lands inside this control.
func db_to_local(map_x: float, map_y: float) -> Vector2:
	return _px(_db_to_norm(Vector2(map_x, map_y)))

func _offset() -> Vector2:
	return (size - _img_size * _scale()) * 0.5

func _px(p: Vector2) -> Vector2:
	return _offset() + p * _img_size * _scale()

func _px_poly(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in poly:
		out.append(_px(p))
	return out

func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	out.append(poly[0])
	return out


func _draw() -> void:
	if _campus.is_empty():
		return
	var s := _scale()

	var campus_px := _px_poly(_campus)
	draw_colored_polygon(campus_px, CAMPUS_FILL)
	draw_polyline(_closed(campus_px), CAMPUS_LINE, 3.0 * s, true)

	for b in _buildings:
		var poly := _px_poly(b["poly"])
		# shadow
		var sh := PackedVector2Array()
		for p in poly:
			sh.append(p + Vector2(3, 5) * s)
		draw_colored_polygon(sh, SHADOW)
		# body
		var fill := BLDG_HOVER if b["id"] == _hovered else BLDG_FILL
		draw_colored_polygon(poly, fill)
		draw_polyline(_closed(poly), BLDG_LINE, 2.5 * s, true)

	if not _route_points.is_empty():
		var px_pts := PackedVector2Array()
		for p in _route_points:
			px_pts.append(_px(p))
		if px_pts.size() >= 2:
			draw_polyline(px_pts, _route_color, 4.0 * s, true)

	for id in _markers:
		var b = _get_building(id)
		if b != null:
			var c := _px(b["center"])
			draw_circle(c, 9.0 * s, Color.WHITE)
			draw_circle(c, 6.5 * s, DOT)

	if _player_visible:
		var norm_pos := Vector2.ZERO
		# Handle both normalized (0..1) and raw DB coordinates (0..2000)
		if _player_pos.x > 1.0 or _player_pos.y > 1.0:
			norm_pos = _db_to_norm(_player_pos)
		else:
			norm_pos = _player_pos
		norm_pos.x = clampf(norm_pos.x, 0.0, 1.0)
		norm_pos.y = clampf(norm_pos.y, 0.0, 1.0)
		var center_pt := _px(norm_pos)

		# Rotation matching camera heading
		var rot_deg := _player_rot

		# Fallback/Primary crisp arrow drawing for visibility
		var arrow_scale := 1.2
		var arrow_pts := PackedVector2Array([
			Vector2(0, -16 * s * arrow_scale),
			Vector2(11 * s * arrow_scale, 13 * s * arrow_scale),
			Vector2(0, 7 * s * arrow_scale),
			Vector2(-11 * s * arrow_scale, 13 * s * arrow_scale)
		])
		var xform := Transform2D(deg_to_rad(rot_deg), center_pt)
		var tf_pts := PackedVector2Array()
		for pt in arrow_pts:
			tf_pts.append(xform * pt)
		
		# Shadow
		var shadow_pts := PackedVector2Array()
		for pt in tf_pts:
			shadow_pts.append(pt + Vector2(2, 3) * s)
		draw_colored_polygon(shadow_pts, Color(0, 0, 0, 0.5))
		
		# White arrow body and dark border matching minimap icon
		draw_colored_polygon(tf_pts, Color.WHITE)
		draw_polyline(_closed(tf_pts), Color(0.04, 0.07, 0.14, 1.0), 2.0 * s, true)

	# Hover tooltip badge
	if _hovered != -1:
		var b = _get_building(_hovered)
		if b != null:
			var b_name := _get_building_name(b)
			if not b_name.is_empty():
				var font := get_theme_default_font()
				var font_size := int(13 * clampf(s * 1.5, 0.9, 1.4))
				var text_sz := font.get_string_size(b_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
				var pad := Vector2(10, 5)
				var box_sz := text_sz + pad * 2.0
				
				# Position near mouse cursor, clamped inside control
				var tip_pos := _hover_mouse_pos + Vector2(14, -box_sz.y - 8)
				tip_pos.x = clampf(tip_pos.x, 8.0, size.x - box_sz.x - 8.0)
				tip_pos.y = clampf(tip_pos.y, 8.0, size.y - box_sz.y - 8.0)
				
				# Shadow
				draw_rect(Rect2(tip_pos + Vector2(2, 2.5), box_sz), Color(0.0, 0.0, 0.0, 0.35), true, -1.0, true)
				# Body
				draw_rect(Rect2(tip_pos, box_sz), Color(0.05, 0.09, 0.18, 0.94), true, -1.0, true)
				# Border
				draw_rect(Rect2(tip_pos, box_sz), Color(0.35, 0.65, 1.0, 0.85), false, 1.5, true)
				# Text
				var text_pos := tip_pos + pad + Vector2(0, font.get_ascent(font_size))
				draw_string(font, text_pos, b_name, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.95, 0.97, 1.0, 1.0))


func _get_building(id: int):
	for b in _buildings:
		if b["id"] == id:
			return b
	return null


func _building_at(pos: Vector2) -> int:
	for b in _buildings:
		if Geometry2D.is_point_in_polygon(pos, _px_poly(b["poly"])):
			return b["id"]
	return -1


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover_mouse_pos = event.position
		var h := _building_at(event.position)
		if h != _hovered:
			_hovered = h
			queue_redraw()
		elif _hovered != -1:
			queue_redraw()
	elif event is InputEventMouseButton and event.pressed \
			and event.button_index == MOUSE_BUTTON_LEFT:
		var id := _building_at(event.position)
		if id != -1:
			building_clicked.emit(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _hovered != -1:
		_hovered = -1
		queue_redraw()
