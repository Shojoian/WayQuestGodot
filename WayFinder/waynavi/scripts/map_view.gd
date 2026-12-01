class_name CampusMapView
extends Control
## The interactive campus map: draws the campus, buildings, walkways, POIs and
## the active route, and handles pan / zoom / tap.

signal poi_tapped(office: Dictionary)
signal building_tapped(building: Dictionary)
signal map_tapped(map_pos: Vector2)
signal view_changed(zoom: float)
## The user panned or zoomed by hand during heading-up navigation: auto
## rotation is paused until AUTO_RESUME_S of no touching (or the compass button).
signal auto_rotate_paused_changed(paused: bool)

const MIN_ZOOM := 0.45
const MAX_ZOOM := 7.0

## Pure line cleanup shared with the guidance code.
const Guide := preload("res://waynavi/scripts/route_guidance.gd")

const C_BG := Color("e4eae4")
const C_CAMPUS := Color("f7f6f0")
const C_CAMPUS_EDGE := Color("d5dccb")
const C_BLD := Color("dde3ec")
const C_BLD_EDGE := Color("c3cdda")
const C_PATH_CASE := Color("ddd5c4")
const C_PATH := Color("fffdf7")
const C_ROUTE_CASE := Color("ffffff")
const C_ROUTE := Color("2f6df6")
const C_EVAC := Color("1e9e4a")
## A route rebuilt after a wrong turn, so the new line is unmistakable.
const C_REROUTE := Color("8e44ef")
const Filters := preload("res://waynavi/scripts/motion_filters.gd")
const C_ROUTE_DASH := Color("a9bce0")
## The stretch of the route already walked.
const C_ROUTE_PASSED := Color("8fa3c4")
const C_TEXT := Color("1d2530")
const C_POI := Color("5b6b7f")
const C_ACCENT := Color("f0a02a")

## Palette used when the map is painted over the satellite picture. The imagery
## supplies the ground, so the vector furniture switches to translucent washes
## with bright edges: the roofs stay visible and the walkways still read.
const C_SAT_BLD := Color(0.55, 0.72, 1.0, 0.22)
const C_SAT_BLD_EDGE := Color(1, 1, 1, 0.92)
## Dark rim under that outline, so a footprint still reads on a bright metal roof.
const C_SAT_EDGE_CASE := Color(0.03, 0.06, 0.10, 0.42)
const C_SAT_PATH_CASE := Color(0.05, 0.09, 0.14, 0.55)
const C_SAT_PATH := Color(1, 1, 1, 0.90)
## Out-of-image ground. The picture normally fills the control, but a deliberate
## pinch-out can still reach past its edge, so this stays a quiet dark slate
## rather than a colour that pretends to be terrain.
const C_SAT_BG := Color(0.07, 0.10, 0.11)
## A covered court or waiting shed is a roof on posts: people walk through it, so
## it is tinted ground with a broken outline rather than a solid block.
const C_COVERED := Color("e7e0c4")
const C_COVERED_EDGE := Color("b9a878")
const C_OPEN_GROUND := Color("dfe8d4")
const C_OPEN_GROUND_EDGE := Color("b9c9ac")
const C_SAT_COVERED := Color(0.95, 0.80, 0.42, 0.10)
const C_SAT_COVERED_EDGE := Color(1.0, 0.88, 0.55, 0.95)

## How the map is painted. HYBRID puts the picture on the ground and draws the
## footprints, walkways and route over it; VECTOR is the plain diagram, which is
## what a dataset without a picture always uses.
enum BaseMode { VECTOR, HYBRID }
## The diagram is what the app ships with; the baked picture stays available and
## is switched on deliberately.
var base_mode := BaseMode.VECTOR

var data: CampusData

var zoom := 1.0
var center := Vector2(400, 560)
var route_ids: Array = []
var route_pts := PackedVector2Array()
var route_progress := 0.0
## Share of the route already walked (0..1). That part is drawn muted so the
## bright line always starts at the walker instead of where the route began.
var route_passed := 0.0
var route_unmapped_leg := false
## True while the first leg is the walk from the fix to the nearest walkway,
## which is drawn dotted because it is not a mapped footpath.
var route_connector := false

var start_node := ""
var dest_node := ""
var highlight_node := ""
## Live position from the GPS service, in map pixels. While it is valid the
## blue "you are here" dot replaces the start-of-route marker.
var gps_valid := false
var gps_px := Vector2.ZERO
var gps_accuracy_m := 0.0
## Smoothed compass heading of the phone (deg clockwise from north) for the
## direction cone, or -1 when the device has no compass reading.
var gps_heading_deg := -1.0
## Where the dot and halo are drawn: eases toward gps_px / gps_accuracy_m so a
## new fix glides there instead of the dot and circle jumping.
var _gps_draw_px := Vector2.ZERO
var _gps_draw_acc := 0.0
var _gps_draw_init := false
## Maximum jump in metres that still glides instead of snapping (<= 0 always glides).
var gps_snap_distance_m := 60.0
## Navigation view: while heading_up is on, the map turns so nav_bearing_deg
## (the smoothed heading or walking direction) points to the top of the screen.
var heading_up := false
var nav_bearing_deg := -1.0
## While true the camera keeps the walker low in the frame (a drag turns it off).
var follow := false
## Screen height covered by the bottom sheet; the followed walker stays above it.
var follow_inset_bottom := 0.0
## Draw the walker as a direction arrow (on the route) instead of a dot.
var gps_arrow := false
## Which way the arrow points (deg from north, -1 unknown); eased in _process
## through a heading filter so GPS heading noise cannot spin it.
var marker_bearing_deg := -1.0
var _arrow_filter = Filters.HeadingFilter.new()
## Colour of the bright route line (C_REROUTE after a reroute).
var route_color := C_ROUTE
## True after a hand pan / zoom in heading-up mode: the map holds its turn.
var auto_rotate_paused := false
## Hands-off time after which a pan / zoom gives the camera back to the walker.
const AUTO_RESUME_S := 2.0
var _idle_s := 0.0
var _auto_resume := false
## Current map rotation in radians (screen = rotated map); eased toward its target.
var _rot := 0.0
var _rotating := false
## Draw every footprint's short id instead of names (used by --ids).
var show_ids := false
## Evacuation areas drawn in green ({name, center, poly}); empty hides them.
var evac_areas: Array = []
var evac_alpha: float = 1.0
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
	resized.connect(_on_resized)
	set_process(true)


func setup(campus: CampusData) -> void:
	data = campus
	fit_campus(false)
	queue_redraw()


func refresh_data(campus: CampusData) -> void:
	data = campus
	_tri_cache.clear()
	_campus_tris = PackedInt32Array()
	queue_redraw()


# ---------------------------------------------------------------- camera ----

func map_to_screen(p: Vector2) -> Vector2:
	return (p - center).rotated(_rot) * zoom + size * 0.5


func screen_to_map(p: Vector2) -> Vector2:
	return ((p - size * 0.5) / zoom).rotated(-_rot) + center


## Starts the navigation camera: walker low in the frame at walking zoom.
func start_follow(z: float = 3.0) -> void:
	follow = true
	_set_rotate_paused(false)
	_bounded_camera = false
	_target_zoom = clampf(z, MIN_ZOOM, MAX_ZOOM)
	_smoothing = true


## A finger moved the camera: in heading-up mode that pauses the turning and
## the following. They come back on their own AUTO_RESUME_S after the last
## touch (or at once from the compass button).
func _user_camera() -> void:
	if heading_up:
		follow = false
		_set_rotate_paused(true)
		_idle_s = 0.0
		_auto_resume = true


## The Fit overview is a deliberate look at the whole campus: it holds until
## the compass button, instead of snapping back after AUTO_RESUME_S.
func pause_auto_rotate() -> void:
	_user_camera()
	_auto_resume = false


## Counts the hands-off time after a pan / zoom and resumes the walking view.
func _tick_auto_resume(delta: float) -> void:
	if not (auto_rotate_paused and heading_up and _auto_resume):
		return
	if _dragging or not _touches.is_empty():
		_idle_s = 0.0
		return
	_idle_s += delta
	if _idle_s >= AUTO_RESUME_S:
		start_follow(zoom)  # keep the zoom the user picked


func _set_rotate_paused(on: bool) -> void:
	if auto_rotate_paused != on:
		auto_rotate_paused = on
		auto_rotate_paused_changed.emit(on)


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
	# A baked picture has hard edges. Framing the campus on a wide (landscape)
	# control would pull those edges into view, so never start wider than the
	# zoom at which the picture still covers the control. The plain diagram has
	# no such edges and keeps the honest fit.
	if base_mode == BaseMode.HYBRID:
		z = minf(maxf(z, _cover_zoom()), MAX_ZOOM)
	set_view(b.get_center(), z, animate)


## Smallest zoom at which the dataset's picture still fills the control; 0 when
## there is no picture to cover it with.
func _cover_zoom() -> float:
	if data == null or data.map_texture == null or data.map_w <= 0.0 or data.map_h <= 0.0:
		return 0.0
	if size.x <= 0.0 or size.y <= 0.0:
		return 0.0
	# a hair past the exact fit, so a sub-pixel gap never opens at the edge
	return maxf(size.x / data.map_w, size.y / data.map_h) * 1.002


## A rotation swaps the control's aspect. The picture was framed for the old
## one, so at the same zoom it may no longer span the control and the slate
## backdrop shows through. Raise the camera to the zoom that covers again (never
## lower it, so a view the user pinched into survives) and pull the centre back
## inside the picture.
func _on_resized() -> void:
	if data == null or data.map_texture == null or base_mode != BaseMode.HYBRID:
		return
	if size.x <= 0.0 or size.y <= 0.0:
		return
	var z := _cover_zoom()
	if z <= zoom:
		return
	zoom = z
	_target_zoom = z
	center = _clamp_center(center)
	_target_center = center
	_smoothing = false
	queue_redraw()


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
	# a route framed on a wide control must not expose the picture's edge either
	if base_mode == BaseMode.HYBRID:
		z = maxf(z, minf(_cover_zoom(), 3.4))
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
	_tick_auto_resume(delta)
	_ease_gps_marker(delta)
	_ease_rotation(delta)
	_ease_arrow(delta)
	if follow and gps_valid:
		var gp := _gps_draw_px if _gps_draw_init else gps_px
		# walker sits 3/4 down the uncovered map, so more of the way ahead shows
		var drop := (size.y - follow_inset_bottom) * 0.75 - size.y * 0.5
		_target_center = gp - (Vector2(0.0, drop) / maxf(_target_zoom, 0.0001)).rotated(-_rot)
		_smoothing = true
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


## Glides the drawn dot and accuracy circle toward the latest fix (about a
## third of a second to settle). A jump of more than 60 m is taken at once: that
## is a new fix source, not walking.
func _ease_gps_marker(delta: float) -> void:
	if not gps_valid:
		_gps_draw_init = false
		return
	var snap_jump := gps_snap_distance_m > 0.0 \
			and _gps_draw_px.distance_to(gps_px) * data.metres_per_pixel() > gps_snap_distance_m
	if not _gps_draw_init or snap_jump:
		_gps_draw_px = gps_px
		_gps_draw_acc = gps_accuracy_m
		_gps_draw_init = true
		queue_redraw()
		return
	if _gps_draw_px.distance_squared_to(gps_px) < 0.0004 \
			and absf(_gps_draw_acc - gps_accuracy_m) < 0.01:
		return
	var k := 1.0 - exp(-delta * 9.0)
	_gps_draw_px = _gps_draw_px.lerp(gps_px, k)
	_gps_draw_acc = lerpf(_gps_draw_acc, gps_accuracy_m, k)
	queue_redraw()


## Turns the map toward its target. A dead band keeps it still through small
## compass wobble (the heading is already low-passed); once moving it settles
## fully, and a slow time constant keeps the whole map from swinging.
func _ease_rotation(delta: float) -> void:
	if auto_rotate_paused and heading_up:
		return  # the user turned the camera loose; hold the current turn
	var target := 0.0
	if heading_up and nav_bearing_deg >= 0.0:
		target = -deg_to_rad(nav_bearing_deg)
	var err := wrapf(target - _rot, -PI, PI)
	if not _rotating and absf(err) < deg_to_rad(4.0):
		return
	_rotating = absf(err) > deg_to_rad(0.3)
	_rot = wrapf(_rot + err * (1.0 - exp(-delta * 4.0)) if _rotating else target, -PI, PI)
	queue_redraw()


## Turns the drawn arrow toward marker_bearing_deg along the shortest arc,
## following a real turn quickly but ignoring small heading wobble.
func _ease_arrow(delta: float) -> void:
	if not gps_arrow or marker_bearing_deg < 0.0:
		_arrow_filter.reset()
		return
	var before: float = _arrow_filter.value
	var now: float = _arrow_filter.update(marker_bearing_deg, delta)
	if absf(wrapf(now - before, -180.0, 180.0)) > 0.05 or before < 0.0:
		queue_redraw()


## Splits `pts` at `len_px` along it: [walked part, part still ahead].
func _cut_polyline(pts: PackedVector2Array, len_px: float) -> Array:
	if pts.size() < 2 or len_px <= 0.0:
		return [PackedVector2Array(), pts]
	var head := PackedVector2Array([pts[0]])
	var acc := 0.0
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		if acc + seg >= len_px:
			var cut := pts[i - 1].lerp(pts[i], (len_px - acc) / maxf(seg, 0.0001))
			head.append(cut)
			var tail := PackedVector2Array([cut])
			for j in range(i, pts.size()):
				if j == i and pts[j].is_equal_approx(cut):
					continue  # cut landed on the vertex: no zero-length stub
				tail.append(pts[j])
			return [head, tail]
		head.append(pts[i])
		acc += seg
	return [head, PackedVector2Array()]


## Stops the camera drifting past the mapped area, which would otherwise show
## a large empty field next to the campus (the campus is a diagonal strip).
## In HYBRID the confine is the picture itself: the campus sits inside it with
## only a thin margin, so clamping to the campus bounds would drag the edge of
## the imagery into view.
func _clamp_center(c: Vector2) -> Vector2:
	return _clamp_center_for(c, zoom)


## The rectangle the camera may wander inside.
func _bounds_for_panning() -> Rect2:
	if base_mode == BaseMode.HYBRID and data.map_texture != null:
		return Rect2(Vector2.ZERO, Vector2(data.map_w, data.map_h))
	return data.bounds.grow(70.0)


func _clamp_center_for(c: Vector2, z: float) -> Vector2:
	if data == null:
		return c
	# HYBRID pans within the picture, whose hard edge must never enter the view.
	# The diagram has no edge to protect, so it pans within the campus instead.
	var b: Rect2 = _bounds_for_panning()
	# a turned view covers its rotated bounding box
	var cs := absf(cos(_rot))
	var sn := absf(sin(_rot))
	var half := Vector2(cs * size.x + sn * size.y, sn * size.x + cs * size.y) \
		* 0.5 / maxf(z, 0.0001)
	# `>=`: when the picture exactly fills the view there is exactly one legal
	# centre, and skipping the clamp would leave the edge showing.
	if b.size.x + 0.001 >= half.x * 2.0:
		c.x = clampf(c.x, b.position.x + half.x, b.end.x - half.x)
	if b.size.y + 0.001 >= half.y * 2.0:
		c.y = clampf(c.y, b.position.y + half.y, b.end.y - half.y)
	return c


# ----------------------------------------------------------------- input ----

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_by(1.18, mb.position)
			_user_camera()
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_by(1.0 / 1.18, mb.position)
			_user_camera()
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
			_user_camera()
			accept_event()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _dragging:
			var d := mm.position - _last_mouse
			if mm.position.distance_to(_press_pos) > 5.0:
				_dragged = true
			# a drag hands the camera back to the bounded framing
			_bounded_camera = true
			follow = follow and not _dragged  # a tap with finger jitter keeps following
			if _dragged:
				_user_camera()
			center -= (d / zoom).rotated(-_rot)
			_target_center = center
			_smoothing = false
			_last_mouse = mm.position
			queue_redraw()
			accept_event()
	elif event is InputEventMagnifyGesture:
		var mg := event as InputEventMagnifyGesture
		zoom_by(mg.factor, mg.position)
		_user_camera()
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
				_user_camera()
			_pinch_dist = d
			_dragged = true
		elif _touches.size() == 1:
			var delta := sd.relative
			if sd.position.distance_to(_press_pos) > 6.0:
				_dragged = true
			_bounded_camera = true
			follow = follow and not _dragged  # a tap with finger jitter keeps following
			if _dragged:
				_user_camera()
			center -= (delta / zoom).rotated(-_rot)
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


## Broken outline around a footprint, used for roofs you can walk under: the
## gaps say "not a wall" even where the tint is subtle.
func _closed_dashed(pts: PackedVector2Array, color: Color, width: float,
		dash: float) -> void:
	for i in pts.size():
		draw_dashed_line(pts[i], pts[(i + 1) % pts.size()], color, width, dash)


func _tris_for(key: Variant, pts: PackedVector2Array) -> PackedInt32Array:
	if _tri_cache.has(key):
		return _tri_cache[key]
	var idx := Geometry2D.triangulate_polygon(pts)
	_tri_cache[key] = idx
	return idx


func _draw() -> void:
	if data == null:
		draw_rect(Rect2(Vector2.ZERO, size), C_BG)
		return

	# A dataset that ships a picture (map.jpg + map_config.json) is painted Google
	# Maps style: the picture is the ground and the footprints, walkways and route
	# go over it. Without a picture, or in VECTOR mode, the diagram is drawn as
	# before - which keeps the vector map available as a style toggle later.
	var show_image := data.map_texture != null and base_mode == BaseMode.HYBRID
	draw_rect(Rect2(Vector2.ZERO, size), C_SAT_BG if show_image else C_BG)

	# map-space box around the (possibly turned) screen, for culling
	var view_rect := Rect2(screen_to_map(Vector2.ZERO), Vector2.ZERO)
	for corner in [Vector2(size.x, 0.0), size, Vector2(0.0, size.y)]:
		view_rect = view_rect.expand(screen_to_map(corner))
	var view_rect_padded := view_rect.grow(60.0 / zoom)

	draw_set_transform_matrix(Transform2D(_rot, Vector2(zoom, zoom), 0.0,
		size * 0.5 - (center * zoom).rotated(_rot)))

	# --- imagery base (the picture's own pixel space, georeferenced by map_config.json)
	if show_image:
		draw_texture_rect(data.map_texture,
			Rect2(Vector2.ZERO, Vector2(data.map_w, data.map_h)), false)

	# --- campus ground (only when no picture stands in for it)
	if not show_image and not data.campus_poly.is_empty() \
			and view_rect_padded.intersects(data.bounds):
		if _campus_tris.is_empty():
			_campus_tris = Geometry2D.triangulate_polygon(data.campus_poly)
		for i in range(0, _campus_tris.size(), 3):
			var a := data.campus_poly[_campus_tris[i]]
			var b := data.campus_poly[_campus_tris[i + 1]]
			var c := data.campus_poly[_campus_tris[i + 2]]
			draw_colored_polygon(PackedVector2Array([a, b, c]), C_CAMPUS)
		draw_polyline(_closed(data.campus_poly), C_CAMPUS_EDGE, 3.0 / zoom, true)

	# --- open / covered ground with the user inside: draw before walkways so interior paths show
	for b in data.buildings:
		if _is_open_with_user_inside(b):
			_draw_building(b, view_rect_padded, show_image)

	# --- walkways: casing then fill
	for p in data.paths:
		var pts: PackedVector2Array = p["pts"]
		var r := Rect2(pts[0], Vector2.ZERO)
		for q in pts:
			r = r.expand(q)
		if not view_rect_padded.intersects(r):
			continue
		if show_image:
			# a dark casing keeps a white walkway legible over dark vegetation
			draw_polyline(pts, C_SAT_PATH_CASE, 7.5 / zoom, true)
			draw_polyline(pts, C_SAT_PATH, 4.0 / zoom, true)
		else:
			draw_polyline(pts, C_PATH_CASE, 9.0 / zoom, true)
			draw_polyline(pts, C_PATH, 6.0 / zoom, true)

	# --- solid buildings (and open/covered areas when user is outside) hide walkways behind them
	for b in data.buildings:
		if not _is_open_with_user_inside(b):
			_draw_building(b, view_rect_padded, show_image)

	# --- evacuation areas (only while the user has them switched on)
	for ev in evac_areas:
		var epoly: PackedVector2Array = ev["poly"]
		if epoly.size() >= 3:
			draw_colored_polygon(epoly, Color(C_EVAC, 0.3 * evac_alpha))
			draw_polyline(_closed(epoly), Color(C_EVAC, evac_alpha), 3.0 / zoom, true)

	# --- route (revealed by route_progress, so a new route draws itself on)
	if route_pts.size() > 1:
		# two vertices can describe the same spot, which strokes as a cap or a
		# doubled line: drop those before anything is drawn
		var clean := Guide.dedupe(route_pts, 0.6)
		var full_len := 0.0
		for i in range(1, clean.size()):
			full_len += clean[i - 1].distance_to(clean[i])
		var revealed := _partial_polyline(clean, route_progress, route_unmapped_leg)
		# the part already walked is muted; the bright line starts at the walker
		var cut := _cut_polyline(revealed, full_len * clampf(route_passed, 0.0, 1.0))
		var walked: PackedVector2Array = cut[0]
		var shown: PackedVector2Array = cut[1]
		if walked.size() > 1:
			draw_polyline(walked, C_ROUTE_CASE, 9.0 / zoom, true)
			draw_polyline(walked, C_ROUTE_PASSED, 5.0 / zoom, true)
		if shown.size() > 1:
			var body := shown
			# the connector is clean[0] -> clean[1]; it is only still ahead
			# while the cut has not passed clean[1]
			var connector_len := clean[0].distance_to(clean[1]) if clean.size() > 1 else 0.0
			var dotted := route_connector and shown.size() > 2 \
				and full_len * route_passed < connector_len
			if dotted:
				body = shown.slice(1)  # the off-path gap is drawn separately
			if body.size() > 1:
				draw_polyline(body, C_ROUTE_CASE, 13.0 / zoom, true)
				draw_polyline(body, route_color, 8.0 / zoom, true)
			if dotted:
				# the walk from the fix to the walkway is not a mapped footpath
				draw_line(shown[0], shown[1], C_ROUTE_CASE, 9.0 / zoom, true)
				draw_dashed_line(shown[0], shown[1], route_color, 4.0 / zoom, 5.0 / zoom)

	# --- screen-space layer
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_markers(view_rect)
	_draw_evac_labels()


func _is_open_with_user_inside(b: Dictionary) -> bool:
	var surface := str(b.get("surface", "solid"))
	if surface != "open" and surface != "covered_open":
		return false
	if not gps_valid:
		return false
	var pts: PackedVector2Array = b["pts"]
	return pts.size() >= 3 and Geometry2D.is_point_in_polygon(gps_px, pts)


func _draw_building(b: Dictionary, view_rect_padded: Rect2, show_image: bool) -> void:
	var pts2: PackedVector2Array = b["pts"]
	if pts2.is_empty():
		return
	var r2 := Rect2(pts2[0], Vector2.ZERO)
	for q in pts2:
		r2 = r2.expand(q)
	if not view_rect_padded.intersects(r2):
		return
	var idx := _tris_for(b["id"], pts2)
	var surface := str(b.get("surface", "solid"))
	var covered := surface == "covered_open"
	var ground := surface == "open"
	var fill := C_BLD
	var edge := C_BLD_EDGE
	if covered:
		fill = C_COVERED
		edge = C_COVERED_EDGE
	elif ground:
		fill = C_OPEN_GROUND
		edge = C_OPEN_GROUND_EDGE
	if show_image:
		fill = C_SAT_BLD
		edge = C_SAT_BLD_EDGE
		if covered:
			fill = C_SAT_COVERED
			edge = C_SAT_COVERED_EDGE
	else:
		if not covered and not ground:
			var shadow := PackedVector2Array()
			for q in pts2:
				shadow.append(q + Vector2(1.5, 2.5))
			for i in range(0, idx.size(), 3):
				draw_colored_polygon(PackedVector2Array([
					shadow[idx[i]], shadow[idx[i + 1]], shadow[idx[i + 2]]]),
					Color(0.1, 0.13, 0.18, 0.10))
	for i in range(0, idx.size(), 3):
		draw_colored_polygon(PackedVector2Array([
			pts2[idx[i]], pts2[idx[i + 1]], pts2[idx[i + 2]]]), fill)
	if show_image:
		draw_polyline(_closed(pts2), C_SAT_EDGE_CASE, 4.2 / zoom, true)
	if covered:
		_closed_dashed(pts2, edge, 1.8 / zoom, 5.5 / zoom)
	else:
		draw_polyline(_closed(pts2), edge, (1.8 if show_image else 1.6) / zoom, true)


## Names (and the pin of a point area) on top of everything, in screen space.
func _draw_evac_labels() -> void:
	for ev in evac_areas:
		var sp := map_to_screen(ev["center"])
		if (ev["poly"] as PackedVector2Array).size() < 3:
			draw_circle(sp, 10.0, Color(Color.WHITE, evac_alpha))
			draw_circle(sp, 7.5, Color(C_EVAC, evac_alpha))
		var text := str(ev["name"])
		var w := _label_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		var at := sp + Vector2(-w * 0.5, -14.0)
		draw_string_outline(_label_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 5, Color(Color.WHITE, evac_alpha))
		draw_string(_label_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(C_EVAC.darkened(0.4), evac_alpha))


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
	# Over the satellite picture the lettering inverts: white ink on a dark halo,
	# the way a street map is letterboxed onto imagery.
	var over_image := data != null and data.map_texture != null and base_mode == BaseMode.HYBRID
	var lbl_halo := Color(0, 0, 0, 0.62) if over_image else Color(1, 1, 1, 0.92)
	var lbl_ink := Color(1, 1, 1) if over_image else C_TEXT
	var lbl_ink_soft := Color(0.91, 0.95, 1.0) if over_image else Color("3b4653")
	# Settings > High Contrast: solid halo, pure ink, thicker outline, bigger text and pins
	var g := get_node_or_null("/root/Global") # by path, so the headless tests (no autoloads) still compile this
	var hc: bool = g != null and bool(g.high_contrast)
	var halo_w := 5 if hc else 3
	var bump := 2 if hc else 0
	var pin_ink := C_POI
	if hc:
		lbl_halo = Color.BLACK if over_image else Color.WHITE
		lbl_ink = Color.WHITE if over_image else Color.BLACK
		lbl_ink_soft = lbl_ink
		pin_ink = C_TEXT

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
			var radius := (3.4 if zoom < 1.6 else 4.2) * (1.4 if hc else 1.0)
			if is_sel:
				continue
			draw_circle(sp, radius + 1.4, Color(1, 1, 1, 0.9))
			draw_circle(sp, radius, pin_ink)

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
			var lw := font.get_string_size(ltext, HORIZONTAL_ALIGNMENT_LEFT, -1, 10 + bump).x
			var lrect := Rect2(lsp + Vector2(7, -7 - bump), Vector2(lw + 4, 14 + bump))
			var lblocked := false
			for r in placed:
				if r.intersects(lrect):
					lblocked = true
					break
			draw_circle(lsp, 4.2 + bump, Color(1, 1, 1, 0.9))
			draw_circle(lsp, 2.6 + bump, pin_ink if hc else Color("6b7a86"))
			if lblocked:
				continue
			placed.append(lrect)
			draw_string_outline(font, lsp + Vector2(7, 4), ltext, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10 + bump, halo_w, lbl_halo)
			draw_string(font, lsp + Vector2(7, 4), ltext, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10 + bump, lbl_ink_soft)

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
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 10 + bump).x
			var trect := Rect2(sp2 + Vector2(6, -7 - bump), Vector2(tw + 4, 14 + bump))
			var tblocked := false
			for r in placed:
				if r.intersects(trect):
					tblocked = true
					break
			if tblocked:
				continue
			placed.append(trect)
			draw_string_outline(font, sp2 + Vector2(6, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10 + bump, halo_w, lbl_halo)
			draw_string(font, sp2 + Vector2(6, 4), label, HORIZONTAL_ALIGNMENT_LEFT, -1,
				10 + bump, lbl_ink_soft)
			continue
		var fs := int(clampf(minf(scr_w, scr_h) * 0.32, 9.0, 13.0)) + bump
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
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, halo_w, lbl_halo)
			draw_string(font, Vector2(sp2.x - w_max * 0.5, y), l,
				HORIZONTAL_ALIGNMENT_LEFT, -1, fs, lbl_ink if not is_id else Color("6b7783"))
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
		var gp := map_to_screen(_gps_draw_px if _gps_draw_init else gps_px)
		var acc := _gps_draw_acc if _gps_draw_init else gps_accuracy_m
		if acc > 0.0:
			var halo := clampf(acc / data.metres_per_pixel() * zoom, 12.0, 120.0)
			draw_circle(gp, halo, Color(0.18, 0.43, 0.96, 0.10))
			draw_arc(gp, halo, 0.0, TAU, 64, Color(0.18, 0.43, 0.96, 0.30), 1.5, true)
		var turn_deg := rad_to_deg(_rot)
		if gps_arrow and _arrow_filter.value >= 0.0:
			_draw_nav_arrow(gp, _arrow_filter.value + turn_deg)
			return
		if gps_heading_deg >= 0.0:
			_draw_heading_cone(gp, gps_heading_deg + turn_deg)
		draw_circle(gp, 13.0, Color(0.18, 0.43, 0.96, 0.16))
		draw_circle(gp, 8.0, Color(1, 1, 1, 0.96))
		draw_circle(gp, 5.8, C_ROUTE)


## On-route walker: a white-edged navigation arrow pointing `screen_deg`
## (0 = up the screen).
func _draw_nav_arrow(gp: Vector2, screen_deg: float) -> void:
	var r := deg_to_rad(screen_deg)
	var pts := PackedVector2Array([
		Vector2(0, -15), Vector2(11, 11), Vector2(0, 5), Vector2(-11, 11)])
	var rim := PackedVector2Array()
	var body := PackedVector2Array()
	for p in pts:
		rim.append(gp + (p * 1.28 + Vector2(0, 1)).rotated(r))
		body.append(gp + p.rotated(r))
	draw_circle(gp, 17.0, Color(0.18, 0.43, 0.96, 0.16))
	draw_colored_polygon(rim, Color(1, 1, 1, 0.96))
	draw_colored_polygon(body, C_ROUTE)


## The soft blue beam that shows which way the phone points (the map is north
## up, so heading 0 points straight up). Fed the smoothed heading, so it turns
## calmly instead of flickering with the magnetometer.
func _draw_heading_cone(gp: Vector2, heading_deg: float) -> void:
	const HALF_DEG := 28.0
	const LEN := 46.0
	const STEPS := 10
	var a0 := deg_to_rad(heading_deg - HALF_DEG)
	var a1 := deg_to_rad(heading_deg + HALF_DEG)
	var pts := PackedVector2Array([gp])
	var cols := PackedColorArray([Color(0.18, 0.43, 0.96, 0.42)])
	for i in STEPS + 1:
		var a := lerpf(a0, a1, float(i) / float(STEPS))
		pts.append(gp + Vector2(sin(a), -cos(a)) * LEN)
		cols.append(Color(0.18, 0.43, 0.96, 0.0))
	draw_polygon(pts, cols)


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
