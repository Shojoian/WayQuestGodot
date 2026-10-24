class_name CampusMapView
extends Control
## The interactive campus map: draws the campus, buildings, walkways, POIs and
## the active route, and handles pan / zoom / tap.

signal poi_tapped(office: Dictionary)
signal building_tapped(building: Dictionary)
signal map_tapped(map_pos: Vector2)
signal view_changed(zoom: float)

const MIN_ZOOM := 0.45
const MAX_ZOOM := 7.0

const C_BG := Color("e4eae4")
const C_CAMPUS := Color("f7f6f0")
const C_CAMPUS_EDGE := Color("d5dccb")
const C_BLD := Color("dde3ec")
const C_BLD_EDGE := Color("c3cdda")
const C_BLD_NEW := Color("e8dfef")
const C_BLD_NEW_EDGE := Color("cfc2dc")
const C_PATH_CASE := Color("ddd5c4")
const C_PATH := Color("fffdf7")
const C_ROUTE_CASE := Color("ffffff")
const C_ROUTE := Color("2f6df6")
const C_ROUTE_DASH := Color("a9bce0")
const C_TEXT := Color("1d2530")
const C_POI := Color("5b6b7f")
const C_ACCENT := Color("f0a02a")

var data: CampusData

var zoom := 1.0
var center := Vector2(400, 560)
var route_ids: Array = []
var route_pts := PackedVector2Array()
var route_progress := 0.0
var route_unmapped_leg := false

var start_node := ""
var dest_node := ""
var highlight_node := ""
## Live position from the GPS service, in map pixels. While it is valid the
## blue "you are here" dot replaces the start-of-route marker.
var gps_valid := false
var gps_px := Vector2.ZERO
var gps_accuracy_m := 0.0
## Draw every footprint's short id instead of names (used by --ids).
var show_ids := false
## Text for the highlighted destination; empty falls back to the node's own name.
var dest_text := ""

var _target_zoom := 1.0
var _target_center := Vector2(400, 560)
var _smoothing := false
## When false the camera may sit past the mapped area, which is what centring on
## a fix near the campus edge needs; the next user pan or framing turns it back on.
var _bounded_camera := true
var _dragging := false
var _press_pos := Vector2.ZERO
var _dragged := false
var _last_mouse := Vector2.ZERO
var _touches := {}
var _pinch_dist := -1.0
var _tri_cache := {}
var _campus_tris := PackedInt32Array()
var _label_font: Font
var _ready_done := false


func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_label_font = get_theme_default_font()
	set_process(true)


func setup(campus: CampusData) -> void:
	data = campus
	fit_campus(false)
	queue_redraw()


# ---------------------------------------------------------------- camera ----

func map_to_screen(p: Vector2) -> Vector2:
	return (p - center) * zoom + size * 0.5


func screen_to_map(p: Vector2) -> Vector2:
	return (p - size * 0.5) / zoom + center


func set_view(new_center: Vector2, new_zoom: float, animate: bool = true) -> void:
	_target_center = new_center
	_target_zoom = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	if animate:
		_smoothing = true
	else:
		center = _target_center
		zoom = _target_zoom
		_smoothing = false
	queue_redraw()


func zoom_by(factor: float, anchor_screen: Vector2) -> void:
	var before := screen_to_map(anchor_screen)
	var new_zoom := clampf(zoom * factor, MIN_ZOOM, MAX_ZOOM)
	zoom = new_zoom
	_target_zoom = new_zoom
	var after := screen_to_map(anchor_screen)
	center += before - after
	_target_center = center
	_smoothing = false
	view_changed.emit(zoom)
	queue_redraw()


func fit_campus(animate: bool = true) -> void:
	if data == null:
		return
	_bounded_camera = true
	var pad := 40.0
	var b: Rect2 = data.bounds
	var zx := (size.x - pad * 2.0) / maxf(b.size.x, 1.0)
	var zy := (size.y - pad * 2.0) / maxf(b.size.y, 1.0)
	var z := clampf(minf(zx, zy), MIN_ZOOM, MAX_ZOOM)
	set_view(b.get_center(), z, animate)


func focus_points(pts: PackedVector2Array, animate: bool = true, pad: float = 96.0,
		bias_y: float = 0.0, pad_y: float = -1.0) -> void:
	if pts.is_empty():
		return
	_bounded_camera = true
	var py := pad if pad_y < 0.0 else pad_y
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	var zx := (size.x - pad * 2.0) / maxf(r.size.x, 1.0)
	var zy := (size.y - py * 2.0) / maxf(r.size.y, 1.0)
	var z := clampf(minf(zx, zy), MIN_ZOOM, 3.4)
	set_view(r.get_center() + Vector2(0, bias_y / z), z, animate)


## Centre on one point even when it lies against the edge of the mapped area
## (the camera bounds would otherwise stop short of it). Passing over the
## bottom sheet is the caller's business through the zoom it asks for.
func center_on(p: Vector2, z: float, animate: bool = true) -> void:
	_bounded_camera = false
	set_view(p, z, animate)


func _process(delta: float) -> void:
	if data == null:
		return
	if not _ready_done:
		_ready_done = true
		fit_campus(false)
	if _smoothing:
		var k := 1.0 - exp(-delta * 9.0)
		center = center.lerp(_target_center, k)
		zoom = lerpf(zoom, _target_zoom, k)
		if center.distance_to(_target_center) < 0.05 and absf(zoom - _target_zoom) < 0.001:
			center = _target_center
			zoom = _target_zoom
			_smoothing = false
		view_changed.emit(zoom)
		queue_redraw()
	elif route_progress < 1.0 and route_pts.size() > 1:
		pass
	# keep the campus in frame: no empty expanse beyond the mapped area
	if _bounded_camera:
		var clamped := _clamp_center(center)
		if clamped != center:
			center = clamped
			queue_redraw()
		# Clamp the target against the target zoom, not the zoom of the moment: a
		# target clamped while zooming in stays stuck short of where it belongs.
		_target_center = _clamp_center_for(_target_center, _target_zoom)


## Stops the camera drifting past the mapped area, which would otherwise show
## a large empty field next to the campus (the campus is a diagonal strip).
func _clamp_center(c: Vector2) -> Vector2:
	return _clamp_center_for(c, zoom)


func _clamp_center_for(c: Vector2, z: float) -> Vector2:
	if data == null:
		return c
	var b: Rect2 = data.bounds.grow(70.0)
	var half := size * 0.5 / maxf(z, 0.0001)
	if b.size.x > half.x * 2.0:
		c.x = clampf(c.x, b.position.x + half.x, b.end.x - half.x)
	if b.size.y > half.y * 2.0:
		c.y = clampf(c.y, b.position.y + half.y, b.end.y - half.y)
	return c


# ----------------------------------------------------------------- input ----

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.18, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.0 / 1.18, mb.position)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_dragged = false
				_press_pos = mb.position
				_last_mouse = mb.position
			else:
				if _dragging and not _dragged:
					_emit_tap(mb.position)
				_dragging = false
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			zoom_by(1.0 / 1.4, mb.position)
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			var d := mm.position - _last_mouse
			if mm.position.distance_to(_press_pos) > 5.0:
				_dragged = true
			# a drag hands the camera back to the bounded framing
			_bounded_camera = true
			center -= d / zoom
			_target_center = center
			_smoothing = false
			_last_mouse = mm.position
			queue_redraw()
			accept_event()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_by(mg.factor, mg.position)
		accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touches[st.index] = st.position
			_press_pos = st.position
			_dragged = false
			_last_mouse = st.position
			_dragging = true
		else:
			if _touches.has(st.index):
				_touches.erase(st.index)
			if _touches.is_empty():
				if not _dragged:
					_emit_tap(st.position)
				_dragging = false
			_pinch_dist = -1.0
		accept_event()
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touches[sd.index] = sd.position
		if _touches.size() >= 2:
			var pts: Array = _touches.values()
			var d := (pts[0] as Vector2).distance_to(pts[1])
			if _pinch_dist > 0.0 and d > 0.0:
				zoom_by(d / _pinch_dist, (pts[0] + pts[1]) * 0.5)
			_pinch_dist = d
			_dragged = true
		elif _touches.size() == 1:
			var delta := sd.relative
			if sd.position.distance_to(_press_pos) > 6.0:
				_dragged = true
			_bounded_camera = true
			center -= delta / zoom
			_target_center = center
			_smoothing = false
			queue_redraw()
		accept_event()


func _emit_tap(local_pos: Vector2) -> void:
	var map_pos := screen_to_map(local_pos)
	if data != null:
		var b := _building_at(map_pos)
		if not b.is_empty():
			building_tapped.emit(b)
			return
		var office := data.nearest_office(map_pos, 22.0 / zoom)
		if not office.is_empty():
			poi_tapped.emit(office)
			return
	map_tapped.emit(map_pos)


## Smallest footprint containing the point, so a shed inside a field wins.
func _building_at(map_pos: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_area := INF
	for b in data.buildings:
		var pts: PackedVector2Array = b["pts"]
		if pts.size() < 3:
			continue
		if not Geometry2D.is_point_in_polygon(map_pos, pts):
			continue
		var a := _bbox_of(pts).get_area()
		if a < best_area:
			best_area = a
			best = b
	return best


func _bbox_of(pts: PackedVector2Array) -> Rect2:
	if pts.is_empty():
		return Rect2()
	var r := Rect2(pts[0], Vector2.ZERO)
	for p in pts:
		r = r.expand(p)
	return r


## Greedy word wrap, at most `max_lines` lines. Whatever does not fit on the last
## allowed line is appended to it, so a name never loses words (or its number).
func _wrap_text(text: String, font: Font, size: int, max_w: float, max_lines: int) -> PackedStringArray:
	var out := PackedStringArray()
	var words := text.split(" ", false)
	var cur := ""
	var i := 0
	while i < words.size():
		var w := words[i]
		var trial := w if cur == "" else cur + " " + w
		if cur == "" or font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
			cur = trial
			i += 1
		elif out.size() < max_lines - 1:
			out.append(cur)
			cur = ""
		else:
			cur += " " + w
			i += 1
			while i < words.size():
				cur += " " + words[i]
				i += 1
	if cur != "":
		out.append(cur)
	if out.is_empty():
		out.append(text)
	return out


# ---------------------------------------------------------------- drawing ---

func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	if out.size() > 1:
		out.append(out[0])
	return out


func _tris_for(key: Variant, pts: PackedVector2Array) -> PackedInt32Array:
	if _tri_cache.has(key):
		return _tri_cache[key]
	var idx := Geometry2D.triangulate_polygon(pts)
	_tri_cache[key] = idx
	return idx


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), C_BG)
	if data == null:
		return

	var view_rect := Rect2(center - size / (2.0 * zoom), size / zoom)
	var view_rect_padded := view_rect.grow(60.0 / zoom)

	draw_set_transform_matrix(Transform2D(0.0, Vector2(zoom, zoom), 0.0, size * 0.5 - center * zoom))

	var has_image := data.map_texture != null

	# --- map image (when the dataset ships a picture instead of polygons)
	if has_image:
		draw_texture_rect(data.map_texture,
			Rect2(Vector2.ZERO, Vector2(data.map_w, data.map_h)), false)

	# --- campus ground
	if not has_image and not data.campus_poly.is_empty() \
			and view_rect_padded.intersects(data.bounds):
		if _campus_tris.is_empty():
			_campus_tris = Geometry2D.triangulate_polygon(data.campus_poly)
		for i in range(0, _campus_tris.size(), 3):
			var a := data.campus_poly[_campus_tris[i]]
			var b := data.campus_poly[_campus_tris[i + 1]]
			var c := data.campus_poly[_campus_tris[i + 2]]
			draw_colored_polygon(PackedVector2Array([a, b, c]), C_CAMPUS)
		draw_polyline(_closed(data.campus_poly), C_CAMPUS_EDGE, 3.0 / zoom, true)

	# --- walkways: casing then fill (hidden under an image, which already has them)
	if not has_image:
		for p in data.paths:
			var pts: PackedVector2Array = p["pts"]
			var r := Rect2(pts[0], Vector2.ZERO)
			for q in pts:
				r = r.expand(q)
			if not view_rect_padded.intersects(r):
				continue
			draw_polyline(pts, C_PATH_CASE, 9.0 / zoom, true)
			draw_polyline(pts, C_PATH, 6.0 / zoom, true)

	# --- buildings
	if not has_image:
		for b in data.buildings:
			var pts2: PackedVector2Array = b["pts"]
			var r2 := Rect2(b["center"], Vector2.ZERO).grow(40.0)
			if not view_rect_padded.intersects(r2):
				continue
			var idx := _tris_for(b["id"], pts2)
			var shadow := PackedVector2Array()
			for q in pts2:
				shadow.append(q + Vector2(1.5, 2.5))
			for i in range(0, idx.size(), 3):
				draw_colored_polygon(PackedVector2Array([
					shadow[idx[i]], shadow[idx[i + 1]], shadow[idx[i + 2]]]),
					Color(0.1, 0.13, 0.18, 0.10))
			var fill := C_BLD_NEW if bool(b["is_new"]) else C_BLD
			var edge := C_BLD_NEW_EDGE if bool(b["is_new"]) else C_BLD_EDGE
			for i in range(0, idx.size(), 3):
				draw_colored_polygon(PackedVector2Array([
					pts2[idx[i]], pts2[idx[i + 1]], pts2[idx[i + 2]]]), fill)
			draw_polyline(_closed(pts2), edge, 1.6 / zoom, true)

	# --- route (revealed by route_progress, so a new route draws itself on)
	if route_pts.size() > 1:
		var shown := _partial_polyline(route_pts, route_progress, route_unmapped_leg)
		if shown.size() > 1:
			draw_polyline(shown, C_ROUTE_CASE, 13.0 / zoom, true)
			draw_polyline(shown, C_ROUTE, 8.0 / zoom, true)

	# --- screen-space layer
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_markers(view_rect)


func _partial_polyline(pts: PackedVector2Array, t: float, dashed_tail: bool) -> PackedVector2Array:
	if t >= 0.999:
		return pts
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i].distance_to(pts[i - 1])
	if total <= 0.0:
		return pts
	var want := total * clampf(t, 0.0, 1.0)
	var out := PackedVector2Array([pts[0]])
	var acc := 0.0
	for i in range(1, pts.size()):
		var seg := pts[i].distance_to(pts[i - 1])
		if acc + seg <= want:
			out.append(pts[i])
			acc += seg
		else:
			var f := (want - acc) / maxf(seg, 0.0001)
			out.append(pts[i - 1].lerp(pts[i], f))
			break
	return out


func _draw_markers(view_rect: Rect2) -> void:
	var font := _label_font
	var placed: Array[Rect2] = []

	# POI pins - only for structures too small to hold a label of their own
	if data != null:
		for o in data.offices:
			if float(o.get("area", 0.0)) >= 1200.0:
				continue
			var mp: Vector2 = o["pos"]
			if not view_rect.grow(8.0).has_point(mp):
				continue
			var sp := map_to_screen(mp)
			var is_sel := str(o["node"]) == dest_node or str(o["node"]) == start_node
			var radius := 3.4 if zoom < 1.6 else 4.2
			if is_sel:
				continue
			draw_circle(sp, radius + 1.4, Color(1, 1, 1, 0.9))
			draw_circle(sp, radius, C_POI)

	# pathway node ids are debug-only, together with the footprint id overlay
	if show_ids and data != null and zoom >= 2.0:
		for id in data.nodes:
			var np: Vector2 = data.nodes[id]["pos"]
			if not view_rect.grow(16.0).has_point(np):
				continue
			var nsp := map_to_screen(np)
			draw_circle(nsp, 2.0, Color("7d8794"))
			draw_string_outline(font, nsp + Vector2(4, -3), str(id), HORIZONTAL_ALIGNMENT_LEFT,
				-1, 9, 2, Color(1, 1, 1, 0.85))
			draw_string(font, nsp + Vector2(4, -3), str(id), HORIZONTAL_ALIGNMENT_LEFT, -1, 9,
				Color("68727f"))

	# landmarks (gates and other named spots) claim their space first
	if data != null and zoom >= 0.8:
		for lm in data.landmarks:
			var lp: Vector2 = lm["pos"]
			if not view_rect.grow(24.0).has_point(lp):
				continue
			var lsp := map_to_screen(lp)
			var ltext := str(lm["name"])
			var lw := font.get_string_size(ltext, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var lrect := Rect2(lsp + Vector2(7, -7), Vector2(lw + 4, 14))
			var lblocked := false
			for r in placed:
				if r.intersects(lrect):
					lblocked = true
					break
			draw_circle(lsp, 4.2, Color(1, 1, 1, 0.9))
			draw_circle(lsp, 2.6, Color("6b7a86"))
			if lblocked:
				continue
			placed.append(lrect)
			draw_string_outline(font, lsp + Vector2(7, 4), ltext, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10, 3, Color(1, 1, 1, 0.9))
			draw_string(font, lsp + Vector2(7, 4), ltext, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10, Color("5a6672"))

	# labels: big footprints when zoomed out, every POI once zoomed in. Ties are
	# broken by footprint size so the landmarks survive the collision test first.
	var big := zoom >= 1.35
	var label_size := 13 if big else 11
	if show_ids and data != null:
		for b in data.buildings:
			var bp: Vector2 = b["center"]
			if not view_rect.grow(20.0).has_point(bp):
				continue
			var bsp := map_to_screen(bp)
			var bid := str(b.get("sid", ""))
			draw_circle(bsp, 8.0, Color(1, 0.95, 0.75, 0.95))
			draw_circle(bsp, 8.0, Color("b08b2a"), false, 1.0)
			draw_string(font, bsp + Vector2(-8, 4), bid, HORIZONTAL_ALIGNMENT_CENTER, 16, 9,
				Color("4a3610"))
		return
	var min_area := 0.0
	if not big:
		min_area = 1200.0 if zoom < 1.0 else 400.0

	# Names sit ON the buildings: centred in the footprint, wrapped to two lines,
	# scaled down for small footprints. Footprints too small to hold text fall
	# back to a dot + side label once the user zooms in.
	var order: Array = data.buildings.duplicate()
	order.sort_custom(func(a, b): return _bbox_of(a["pts"]).get_area() > _bbox_of(b["pts"]).get_area())
	for b in order:
		var bp: Vector2 = b["center"]
		if not view_rect.grow(60.0).has_point(bp):
			continue
		var label := str(b.get("label", ""))
		if label == "":
			continue
		var is_id := str(b.get("name", "")).strip_edges() == ""
		if is_id:
			# ids are debug-only (drawn by --ids); the map itself shows names
			continue
		var scr := _bbox_of(b["pts"])
		var scr_w := scr.size.x * zoom
		var scr_h := scr.size.y * zoom
		var sp2 := map_to_screen(bp)
		if scr_w < 30.0 or scr_h < 12.0:
			# tiny structure: the dot pass already marked it, add the name beside
			if zoom < 1.6:
				continue
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var trect := Rect2(sp2 + Vector2(6, -7), Vector2(tw + 4, 14))
			var tblocked := false
			for r in placed:
				if r.intersects(trect):
					tblocked = true
					break
			if tblocked:
				continue
			placed.append(trect)
			draw_string_outline(font, sp2 + Vector2(6, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10, 3, Color(1, 1, 1, 0.92))
			draw_string(font, sp2 + Vector2(6, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10, Color("3b4653"))
			continue
		var fs := int(clampf(minf(scr_w, scr_h) * 0.32, 9.0, 13.0))
		var lines := _wrap_text(label, font, fs, scr_w - 6.0, 2)
		var lh := float(fs) + 2.0
		var total_h := lh * float(lines.size())
		var w_max := 0.0
		for l in lines:
			w_max = maxf(w_max, font.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
		var rect := Rect2(Vector2(sp2.x - w_max * 0.5 - 2.0, sp2.y - total_h * 0.5),
			Vector2(w_max + 4.0, total_h))
		if zoom < 1.6:
			var blocked := false
			for r in placed:
				if r.intersects(rect):
					blocked = true
					break
			if blocked:
				continue
		placed.append(rect)
		var y := sp2.y - total_h * 0.5 + float(fs)
		for l in lines:
			draw_string_outline(font, Vector2(sp2.x - w_max * 0.5, y), l,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 3, Color(1, 1, 1, 0.92))
			draw_string(font, Vector2(sp2.x - w_max * 0.5, y), l,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, C_TEXT if not is_id else Color("6b7783"))
			y += lh

	# start marker (the GPS dot stands in for it whenever a fix is live)
	if not gps_valid and start_node != "" and data.nodes.has(start_node):
		var sp3 := map_to_screen(data.nodes[start_node]["pos"])
		draw_circle(sp3, 11, Color(1, 1, 1, 0.95))
		draw_circle(sp3, 8, Color("2f6df6"))
		draw_circle(sp3, 3.2, Color.WHITE)

	# destination pin
	if dest_node != "" and data.nodes.has(dest_node):
		var sp4 := map_to_screen(data.nodes[dest_node]["pos"])
		_draw_pin(sp4, C_ACCENT)

	# highlighted target label
	if highlight_node != "" and data.nodes.has(highlight_node):
		var sp6 := map_to_screen(data.nodes[highlight_node]["pos"])
		var label := dest_text
		if label == "":
			label = data.label_for_node(highlight_node)
		if label != "":
			var w2 := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var box := Rect2(sp6 + Vector2(-w2 * 0.5 - 10, 18), Vector2(w2 + 20, 26))
			draw_rect(box, Color(1, 1, 1, 0.96))
			draw_rect(box, Color(0.86, 0.88, 0.9, 1.0), false, 1.0)
			draw_string(font, box.position + Vector2(10, 18), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				14, C_TEXT)

	# live position: accuracy halo under a white-ringed blue dot, on top of all
	if gps_valid:
		var gp := map_to_screen(gps_px)
		if gps_accuracy_m > 0.0:
			var halo := clampf(gps_accuracy_m / data.metres_per_pixel() * zoom, 12.0, 120.0)
			draw_circle(gp, halo, Color(0.18, 0.43, 0.96, 0.10))
			draw_arc(gp, halo, 0.0, TAU, 64, Color(0.18, 0.43, 0.96, 0.30), 1.5, true)
		draw_circle(gp, 13.0, Color(0.18, 0.43, 0.96, 0.16))
		draw_circle(gp, 8.0, Color(1, 1, 1, 0.96))
		draw_circle(gp, 5.8, C_ROUTE)


func _draw_pin(pos: Vector2, color: Color) -> void:
	var r := 13.0
	var tip := pos + Vector2(0, r * 1.55)
	var pts := PackedVector2Array([
		pos + Vector2(-r * 0.78, r * 0.30),
		pos + Vector2(-r * 0.42, -r * 0.62),
		pos + Vector2(0, -r * 0.86),
		pos + Vector2(r * 0.42, -r * 0.62),
		pos + Vector2(r * 0.78, r * 0.30),
		tip,
	])
	draw_colored_polygon(pts, Color(0, 0, 0, 0.16))
	var shifted := PackedVector2Array()
	for p in pts:
		shifted.append(p + Vector2(0, 2))
	draw_colored_polygon(shifted, color)
	draw_circle(pos + Vector2(0, r * 0.12), r * 0.42, Color.WHITE)
