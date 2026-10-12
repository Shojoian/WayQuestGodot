extends Node2D

const CAMPUS_FILL := Color(0.84, 0.92, 1.0, 0.47)
const CAMPUS_LINE := Color(0.31, 0.55, 1.0, 1.0)
const BLDG_FILL := Color(0.925, 0.953, 1.0, 1.0)
const BLDG_LINE := Color(0.12, 0.25, 0.55, 1.0)
const SHADOW := Color(0.04, 0.1, 0.24, 0.35)
const DOT := Color(0.15, 0.45, 1.0, 1.0)

var map_size := Vector2(1024, 799)
var _campus := PackedVector2Array()
var _buildings: Array = []
var _markers: Array = []

func setup(p_map_size: Vector2, data_path: String = "res://wayquest_map_data.json") -> void:
	map_size = p_map_size
	var f := FileAccess.open(data_path, FileAccess.READ)
	if f == null:
		push_error("Map data not found: " + data_path)
		return
	var d: Dictionary = JSON.parse_string(f.get_as_text())
	_campus.clear()
	for p in d["campus"]:
		# 180 degree rotation matching campus_map.gd
		_campus.append(Vector2(1.0 - float(p[0]), 1.0 - float(p[1])) * map_size)
	
	_buildings.clear()
	for b in d["buildings"]:
		var orig_center := Vector2(b["center"][0], b["center"][1])
		var poly := PackedVector2Array()
		for pt in b["points"]:
			poly.append(Vector2(1.0 - float(pt[0]), 1.0 - float(pt[1])) * map_size)
		_buildings.append({
			"id": int(b["id"]),
			"source_name": str(b.get("source_name", "")),
			"name": str(b.get("name", "")),
			"poly": poly,
			"center": Vector2(1.0 - orig_center.x, 1.0 - orig_center.y) * map_size
		})
	queue_redraw()

func set_markers(building_ids: Array) -> void:
	_markers = building_ids
	queue_redraw()

func _closed(poly: PackedVector2Array) -> PackedVector2Array:
	var out := poly.duplicate()
	out.append(poly[0])
	return out

func _draw() -> void:
	if _campus.is_empty():
		return
	
	draw_colored_polygon(_campus, CAMPUS_FILL)
	draw_polyline(_closed(_campus), CAMPUS_LINE, 3.0, true)

	for b in _buildings:
		var poly: PackedVector2Array = b["poly"]
		var sh := PackedVector2Array()
		for p in poly:
			sh.append(p + Vector2(3, 5))
		draw_colored_polygon(sh, SHADOW)
		draw_colored_polygon(poly, BLDG_FILL)
		draw_polyline(_closed(poly), BLDG_LINE, 2.5, true)

	for id in _markers:
		for b in _buildings:
			if b["id"] == id:
				var c: Vector2 = b["center"]
				draw_circle(c, 8.0, Color.WHITE)
				draw_circle(c, 5.5, DOT)
				break
