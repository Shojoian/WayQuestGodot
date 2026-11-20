extends Node
## NavHost
## Unified navigation host that keeps both WayFinder (360° panorama tour) and
## WayNavi (GPS campus map) alive in the same scene for instant switching.

const WAYFINDER_SCENE := preload("res://scenes/wayfinder.tscn")
const WAYNAVI_SCENE := preload("res://waynavi/scenes/waynavi.tscn")
const MAIN_MENU_PATH := "res://scenes/mainmenu.tscn"
const JAKARTA := preload("res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf")
const Guide := preload("res://waynavi/scripts/route_guidance.gd")

const C_PILL_BG := Color(0.059, 0.09, 0.165, 0.94)
const C_PILL_BORDER := Color(0.2, 0.255, 0.333, 0.85)
const C_ACTIVE_BG := Color("15803d")
const C_ACTIVE_BORDER := Color("4ade80")
const C_IDLE_TEXT := Color("94a3b8")
const C_TEXT := Color("f1f5f9")

var wayfinder: WayFinder = null
var waynavi_layer: CanvasLayer = null
var waynavi: Control = null
var popup_gps_map: CampusMapView = null
var mini_gps_map: CampusMapView = null

var _switcher_layer: CanvasLayer = null
var _pill: PanelContainer = null
var _gps_banner: Button = null
var _btn_360: Button = null
var _btn_gps: Button = null
var _btn_schedule: Button = null
var _schedule_layer: CanvasLayer = null
var _schedule_view: ScheduleView = null
var _active_mode: String = "wayfinder"
var _pill_tween: Tween = null
var _last_popup_sig: Array = []
var _last_mini_sig: Array = []
var _initial_gps_snapped: bool = false
var _cached_route_key: Array = []
var _cached_route_pts := PackedVector2Array()


func _ready() -> void:
	wayfinder = WAYFINDER_SCENE.instantiate() as WayFinder
	wayfinder.name = "Wayfinder"
	wayfinder.external_nav_next_angle_fn = _wayfinder_nav_next_angle
	add_child(wayfinder)
	_wire_wayfinder_map_button()

	waynavi_layer = CanvasLayer.new()
	waynavi_layer.name = "WayNaviLayer"
	waynavi_layer.layer = 1
	add_child(waynavi_layer)

	waynavi = WAYNAVI_SCENE.instantiate() as Control
	waynavi.name = "WayNavi"
	waynavi_layer.add_child(waynavi)
	if waynavi.has_signal("view_360_requested"):
		waynavi.view_360_requested.connect(_on_waynavi_view_360_requested)
	if waynavi.has_signal("back_requested"):
		waynavi.back_requested.connect(_on_waynavi_back_requested)
	if waynavi.has_signal("find_me_pressed"):
		waynavi.find_me_pressed.connect(_sync_360_to_gps_location)

	_setup_popup_gps_map()
	_setup_mini_gps_map()
	_setup_wayfinder_gps_button()
	_setup_startup_gps_listener()
	_build_switcher_ui()
	Global.orientation_changed.connect(_on_orientation_changed)

	var start_mode := Global.initial_nav_mode if Global.initial_nav_mode in ["wayfinder", "waynavi"] else "wayfinder"
	set_mode(start_mode, false)
	if not Global.pending_nav_destination.is_empty():
		call_deferred("_apply_pending_nav_destination")


func _wire_wayfinder_map_button() -> void:
	if not is_instance_valid(wayfinder):
		return
	var map_btn := wayfinder.get_node_or_null("UI/HUD/TopBar/HBoxContainer/MapButton") as Button
	if map_btn:
		if map_btn.pressed.is_connected(wayfinder.toggle_map):
			map_btn.pressed.disconnect(wayfinder.toggle_map)
		if not map_btn.pressed.is_connected(_on_wayfinder_map_pressed):
			map_btn.pressed.connect(_on_wayfinder_map_pressed)


func _setup_popup_gps_map() -> void:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	var map_inset := wayfinder.get_node_or_null("UI/MapPanel/VBoxContainer/MapInset") as Control
	if map_inset == null or waynavi.get("data") == null:
		return

	# Hide the old static CampusMap and replace it with WayNavi's CampusMapView.
	var old_campus_map := map_inset.get_node_or_null("CampusMap") as Control
	if old_campus_map:
		old_campus_map.visible = false

	map_inset.clip_contents = true
	popup_gps_map = CampusMapView.new()
	popup_gps_map.name = "PopupGpsMap"
	popup_gps_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	popup_gps_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_inset.add_child(popup_gps_map)
	popup_gps_map.setup(waynavi.data)

	popup_gps_map.poi_tapped.connect(_on_popup_poi_tapped)
	popup_gps_map.building_tapped.connect(_on_popup_building_tapped)

	var hint := wayfinder.get_node_or_null("UI/MapPanel/VBoxContainer/MapHint") as Label
	if hint:
		hint.text = "Tap any building or place to navigate with GPS"

	if wayfinder.map_panel:
		wayfinder.map_panel.visibility_changed.connect(_on_popup_map_visibility_changed)


func _on_popup_map_visibility_changed() -> void:
	if wayfinder and wayfinder.map_panel and wayfinder.map_panel.visible:
		_sync_popup_gps_map(true)


func _sync_popup_gps_map(recenter: bool = false) -> void:
	if not is_instance_valid(popup_gps_map) or not is_instance_valid(waynavi):
		return
	var src := waynavi.get("map") as CampusMapView
	if src == null:
		return

	var look_deg := _wayfinder_look_bearing_deg()

	var nav_active := not src.route_pts.is_empty()
	var node_px := _wayfinder_current_node_campus_px()
	var use_node := node_px != Vector2.INF
	var pos_px := node_px if use_node else src.gps_px
	var pos_valid := use_node or src.gps_valid
	var active_pts := _get_360_route_pts(node_px, src) if (nav_active and use_node) else src.route_pts

	var sig := [
		pos_valid,
		pos_px,
		snappedf(look_deg, 1.0),
		active_pts.size(),
		src.dest_node,
		src.route_progress,
		src.route_passed,
		src.route_color,
	]
	if not recenter and sig == _last_popup_sig:
		return
	_last_popup_sig = sig

	popup_gps_map.gps_valid = pos_valid
	popup_gps_map.gps_px = pos_px
	popup_gps_map.gps_accuracy_m = 4.0 if use_node else src.gps_accuracy_m
	popup_gps_map.gps_heading_deg = look_deg if look_deg >= 0.0 else src.gps_heading_deg
	popup_gps_map.heading_up = (look_deg >= 0.0)
	popup_gps_map.nav_bearing_deg = look_deg
	popup_gps_map.gps_arrow = false
	popup_gps_map.marker_bearing_deg = src.marker_bearing_deg
	popup_gps_map.route_ids = src.route_ids
	popup_gps_map.route_pts = active_pts
	popup_gps_map.route_progress = 1.0 if (nav_active and use_node) else src.route_progress
	popup_gps_map.route_passed = 0.0 if (nav_active and use_node) else src.route_passed
	popup_gps_map.route_color = src.route_color
	popup_gps_map.route_connector = false if (nav_active and use_node) else src.route_connector
	popup_gps_map.route_unmapped_leg = src.route_unmapped_leg
	popup_gps_map.start_node = src.start_node
	popup_gps_map.dest_node = src.dest_node
	popup_gps_map.dest_text = src.dest_text
	popup_gps_map.evac_areas = src.evac_areas
	if recenter:
		if nav_active and not active_pts.is_empty():
			popup_gps_map.focus_points(active_pts, false, 64.0)
		else:
			var target_center := pos_px if pos_valid else src.center
			popup_gps_map.set_view(target_center, maxf(src.zoom, 1.0), false)
	popup_gps_map.queue_redraw()


func _on_popup_poi_tapped(office: Dictionary) -> void:
	if is_instance_valid(wayfinder):
		wayfinder.close_map()
	set_mode("waynavi")
	if is_instance_valid(waynavi) and waynavi.has_method("_on_poi_tapped"):
		waynavi._on_poi_tapped(office)


func _on_popup_building_tapped(b: Dictionary) -> void:
	if is_instance_valid(wayfinder):
		wayfinder.close_map()
	set_mode("waynavi")
	if is_instance_valid(waynavi) and waynavi.has_method("_on_building_tapped"):
		waynavi._on_building_tapped(b)


func _setup_wayfinder_gps_button() -> void:
	if not is_instance_valid(wayfinder):
		return
	var details := wayfinder.get_node_or_null("UI/SearchPanel/VBox/DetailsPanel") as VBoxContainer
	if details == null:
		return
	var btn := Button.new()
	btn.name = "NavigateGpsButton"
	btn.text = "Navigate with GPS"
	btn.icon = preload("res://assets/icons/send.svg")
	btn.custom_minimum_size.y = 56
	btn.add_theme_font_size_override("font_size", 18)
	btn.add_theme_constant_override("icon_max_width", 24)
	btn.add_theme_constant_override("h_separation", 10)
	btn.pressed.connect(_on_wayfinder_nav_gps_pressed)
	btn.pressed.connect(Global.play_click)
	details.add_child(btn)
	UIMotion.add_press_feedback([btn])


func _on_wayfinder_nav_gps_pressed() -> void:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	var nid: int = wayfinder.selected_search_id
	if nid == -1 or not wayfinder.nodes_data.has(nid):
		return
	var node_data: Dictionary = wayfinder.nodes_data[nid]
	var office := _find_waynavi_office_for_node(node_data)
	wayfinder.close_search()
	set_mode("waynavi")
	if not office.is_empty() and waynavi.has_method("_select_office"):
		waynavi._select_office(office, true)
	elif waynavi.has_method("_toast_msg"):
		waynavi._toast_msg("No GPS building match for " + str(node_data.get("display_name", "location")))


func _setup_startup_gps_listener() -> void:
	if not is_instance_valid(waynavi):
		return
	var gps_node := waynavi.get("gps") as Node
	if gps_node == null:
		return
	# Keep GpsService alive even while WayNavi UI is paused in 360° mode.
	gps_node.process_mode = Node.PROCESS_MODE_ALWAYS


func _on_startup_gps_fix(_fix: Dictionary) -> void:
	_try_initial_gps_snap()


func _try_initial_gps_snap() -> void:
	if _initial_gps_snapped:
		return
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	if wayfinder.nodes_data.is_empty():
		return
	var src := waynavi.get("map") as CampusMapView
	if src == null or not src.gps_valid or not bool(waynavi.get("_on_campus")):
		return
	var nid := _find_nearest_wayfinder_node_to_px(src.gps_px)
	if nid == -1:
		return
	_initial_gps_snapped = true
	if nid != wayfinder.current_node_id:
		wayfinder.load_location(nid)


func _on_waynavi_view_360_requested(dest: Dictionary) -> void:
	if not is_instance_valid(wayfinder):
		return
	var start_nid := -1
	var src := waynavi.get("map") as CampusMapView if is_instance_valid(waynavi) else null
	if src != null and src.gps_valid and bool(waynavi.get("_on_campus")):
		start_nid = _find_nearest_wayfinder_node_to_px(src.gps_px)
	var dest_nid := _find_wayfinder_node_for_dest(dest)
	if start_nid == -1:
		start_nid = dest_nid
	set_mode("wayfinder")
	if start_nid != -1 and start_nid != wayfinder.current_node_id:
		wayfinder.load_location(start_nid)
	if dest_nid != -1 and start_nid != -1 and dest_nid != start_nid and wayfinder.route_navigator:
		wayfinder.route_navigator.start_route(dest_nid, start_nid)


func _sync_360_to_gps_location() -> void:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	if wayfinder.nodes_data.is_empty():
		return
	var src := waynavi.get("map") as CampusMapView
	if src == null or not src.gps_valid or not bool(waynavi.get("_on_campus")):
		return
	var nid := _find_nearest_wayfinder_node_to_px(src.gps_px)
	if nid != -1 and nid != wayfinder.current_node_id:
		wayfinder.load_location(nid)


func _find_nearest_wayfinder_node_to_px(campus_px: Vector2) -> int:
	if not is_instance_valid(wayfinder) or wayfinder.nodes_data.is_empty():
		return -1
	var best_id := -1
	var best_d2 := INF
	for nid in wayfinder.nodes_data:
		var np := _wayfinder_node_campus_px(int(nid))
		if np == Vector2.INF:
			continue
		var d2 := np.distance_squared_to(campus_px)
		if d2 < best_d2:
			best_d2 = d2
			best_id = int(nid)
	return best_id


func _find_wayfinder_node_for_dest(dest: Dictionary) -> int:
	var queries: Array[String] = []
	var main_name := str(dest.get("name", "")).strip_edges()
	if main_name != "":
		queries.append(main_name)
	for alt in dest.get("alt", []):
		var s := str(alt).strip_edges()
		if s != "":
			queries.append(s)
	return _find_wayfinder_node_by_name(queries)


func _find_wayfinder_node_by_name(queries: Array[String]) -> int:
	if not is_instance_valid(wayfinder) or wayfinder.nodes_data.is_empty() or queries.is_empty():
		return -1
	var best_id := -1
	var best_score := 0.0
	for nid in wayfinder.nodes_data:
		var disp := str(wayfinder.nodes_data[nid].get("display_name", "")).strip_edges()
		if disp == "":
			continue
		for q in queries:
			var sc := _name_match_score(q, disp)
			if sc > best_score:
				best_score = sc
				best_id = int(nid)
	return best_id if best_score >= 0.5 else -1


func _find_waynavi_office_for_node(node_data: Dictionary) -> Dictionary:
	if not is_instance_valid(waynavi) or waynavi.get("data") == null:
		return {}
	var d: CampusData = waynavi.data
	var query := str(node_data.get("display_name", "")).strip_edges()
	if query == "":
		return {}

	var best_office: Dictionary = {}
	var best_score := 0.0
	for o in d.offices:
		var candidates: Array[String] = [str(o.get("name", ""))]
		for alt in o.get("alt", []):
			candidates.append(str(alt))
		for c in candidates:
			var sc := _name_match_score(query, c)
			if sc > best_score:
				best_score = sc
				best_office = o
	if best_score >= 0.5:
		return best_office

	# Fallback to building footprints if no office matched.
	var best_bld: Dictionary = {}
	var best_bld_score := 0.0
	for b in d.buildings:
		var lbl := str(b.get("label", "")).strip_edges()
		if lbl == "":
			continue
		var sc := _name_match_score(query, lbl)
		if sc > best_bld_score:
			best_bld_score = sc
			best_bld = b
	if best_bld_score >= 0.5:
		var node := d.nearest_node(best_bld["center"], 60.0)
		if node != "":
			return {
				"id": str(best_bld.get("sid", "")),
				"name": str(best_bld.get("label", "")),
				"node": node,
				"pos": best_bld["center"],
				"type": "building",
				"alt": [],
			}
	return {}


static func _name_match_score(a: String, b: String) -> float:
	var na := a.to_lower().strip_edges()
	var nb := b.to_lower().strip_edges()
	if na == "" or nb == "":
		return 0.0
	if na == nb:
		return 1.0
	if na.contains(nb) or nb.contains(na):
		return 0.85
	var ta := na.split(" ", false)
	var tb := nb.split(" ", false)
	if ta.is_empty() or tb.is_empty():
		return 0.0
	var hits := 0
	for w in ta:
		if w.length() <= 1:
			continue
		if tb.has(w):
			hits += 1
	if hits == 0:
		return 0.0
	return float(hits) / float(maxi(ta.size(), tb.size()))


func _process(_delta: float) -> void:
	if _active_mode == "wayfinder" and is_instance_valid(wayfinder):
		_sync_mini_gps_map()
		_update_gps_banner()
		if wayfinder.map_open:
			_sync_popup_gps_map(false)


func _setup_mini_gps_map() -> void:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	if wayfinder.mini_map == null or waynavi.get("data") == null:
		return
	var sv := wayfinder.mini_map.get_node_or_null("SubViewportContainer/SubViewport") as SubViewport
	if sv == null:
		return

	for legacy_name in ["Background", "RotationPivot", "PlayerArrow"]:
		var legacy := sv.get_node_or_null(legacy_name)
		if legacy and "visible" in legacy:
			legacy.visible = false

	mini_gps_map = CampusMapView.new()
	mini_gps_map.name = "MiniGpsMap"
	mini_gps_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_gps_map.gps_snap_distance_m = 0.0
	mini_gps_map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sv.add_child(mini_gps_map)
	mini_gps_map.setup(waynavi.data)
	_sync_mini_gps_map(true)
	mini_gps_map._ready_done = true


func _sync_mini_gps_map(force: bool = false) -> void:
	if not is_instance_valid(mini_gps_map) or not is_instance_valid(waynavi):
		return
	var src := waynavi.get("map") as CampusMapView
	if src == null:
		return

	var look_deg := _wayfinder_look_bearing_deg()

	var nav_active := not src.route_pts.is_empty()
	var node_px := _wayfinder_current_node_campus_px()
	var use_node := node_px != Vector2.INF
	var pos_px := node_px if use_node else src.gps_px
	var pos_valid := use_node or src.gps_valid
	var active_pts := _get_360_route_pts(node_px, src) if (nav_active and use_node) else src.route_pts

	var sig := [
		pos_valid,
		pos_px,
		snappedf(look_deg, 1.0),
		active_pts.size(),
		src.dest_node,
		src.route_progress,
		src.route_passed,
		src.route_color,
		src.center,
	]
	if not force and sig == _last_mini_sig:
		return
	_last_mini_sig = sig

	mini_gps_map.gps_valid = pos_valid
	mini_gps_map.gps_px = pos_px
	mini_gps_map.gps_accuracy_m = 4.0 if use_node else src.gps_accuracy_m
	mini_gps_map.gps_heading_deg = look_deg if look_deg >= 0.0 else src.gps_heading_deg
	mini_gps_map.heading_up = (look_deg >= 0.0)
	mini_gps_map.nav_bearing_deg = look_deg
	mini_gps_map.gps_arrow = false
	mini_gps_map.marker_bearing_deg = src.marker_bearing_deg
	mini_gps_map.route_ids = src.route_ids
	mini_gps_map.route_pts = active_pts
	mini_gps_map.route_progress = 1.0 if (nav_active and use_node) else src.route_progress
	mini_gps_map.route_passed = 0.0 if (nav_active and use_node) else src.route_passed
	mini_gps_map.route_color = src.route_color
	mini_gps_map.route_connector = false if (nav_active and use_node) else src.route_connector
	mini_gps_map.route_unmapped_leg = src.route_unmapped_leg
	mini_gps_map.start_node = src.start_node
	mini_gps_map.dest_node = src.dest_node
	mini_gps_map.dest_text = src.dest_text
	mini_gps_map.evac_areas = src.evac_areas

	var focus_pt := pos_px if pos_valid else src.center
	mini_gps_map.set_view(focus_pt, 1.8, not force)
	mini_gps_map.queue_redraw()


func _get_360_route_pts(node_px: Vector2, src: CampusMapView) -> PackedVector2Array:
	if node_px == Vector2.INF or src == null or src.dest_node == "" or not is_instance_valid(waynavi) or not is_instance_valid(wayfinder):
		return src.route_pts if src else PackedVector2Array()
	var nid: int = wayfinder.loading_node_id if wayfinder.loading_node_id != -1 else wayfinder.current_node_id
	var key := [nid, src.dest_node]
	if key == _cached_route_key and not _cached_route_pts.is_empty():
		return _cached_route_pts

	var campus_data: CampusData = waynavi.get("data") as CampusData
	if campus_data == null:
		return src.route_pts

	var goal := src.dest_node
	var route := campus_data.route_from(node_px, goal)
	if route.is_empty() or (route.get("ids", []) as Array).is_empty():
		var nearest_start := campus_data.nearest_node(node_px, 120.0)
		var alt := campus_data.nearest_reachable(goal, nearest_start) if nearest_start != "" else ""
		if alt != "" and alt != goal:
			route = campus_data.route_from(node_px, alt)
			goal = alt
	if route.is_empty() or (route.get("ids", []) as Array).is_empty():
		return src.route_pts

	var pts := PackedVector2Array([route["start"]])
	pts.append_array(campus_data.path_points(route["ids"]))
	pts = Guide.dedupe(pts, 0.6)

	var door_poly := PackedVector2Array()
	if campus_data.nodes.has(goal):
		door_poly = campus_data.footprint_at(campus_data.nodes[goal]["pos"] as Vector2)
	_cached_route_key = key
	_cached_route_pts = Guide.dedupe(campus_data.centre_route(pts, door_poly), 0.6)
	return _cached_route_pts


func _wayfinder_look_bearing_deg() -> float:
	if not is_instance_valid(wayfinder) or wayfinder.camera == null:
		return -1.0
	var rot_offset: float = wayfinder.mini_map.rotation_offset if wayfinder.mini_map else 178.0
	return wrapf(-rad_to_deg(wayfinder.camera.rotation.y) + rot_offset, 0.0, 360.0)


func _wayfinder_nav_next_angle(node_id: int, conns: Array) -> float:
	if not is_instance_valid(waynavi) or conns.is_empty():
		return -999.0
	var src := waynavi.get("map") as CampusMapView
	if src == null or src.route_pts.is_empty():
		return -999.0
	var node_px := _wayfinder_node_campus_px(node_id)
	if node_px == Vector2.INF:
		return -999.0
	var active_pts := _get_360_route_pts(node_px, src)
	if active_pts.size() < 2:
		return -999.0

	var route_dir := Vector2.ZERO
	for i in range(1, active_pts.size()):
		var d := active_pts[i] - node_px
		if d.length() >= 4.0:
			route_dir = d.normalized()
			break
	if route_dir == Vector2.ZERO:
		var d := active_pts[active_pts.size() - 1] - node_px
		if d.length_squared() > 0.0001:
			route_dir = d.normalized()
	if route_dir == Vector2.ZERO:
		return -999.0

	var best_dot := 0.25
	var best_angle := -999.0
	for c in conns:
		var to_id := int(c.get("to_node_id", -1))
		var conn_px := _wayfinder_node_campus_px(to_id)
		if conn_px == Vector2.INF:
			continue
		var conn_vec := conn_px - node_px
		if conn_vec.length_squared() < 0.0001:
			continue
		var dot := route_dir.dot(conn_vec.normalized())
		if dot > best_dot:
			best_dot = dot
			best_angle = float(c.get("direction_angle", 0.0))
	return best_angle


func _wayfinder_current_node_campus_px() -> Vector2:
	if not is_instance_valid(wayfinder):
		return Vector2.INF
	var nid: int = wayfinder.loading_node_id if wayfinder.loading_node_id != -1 else wayfinder.current_node_id
	return _wayfinder_node_campus_px(nid)


func _wayfinder_node_campus_px(nid: int) -> Vector2:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return Vector2.INF
	if nid == -1 or not wayfinder.nodes_data.has(nid):
		return Vector2.INF
	var d: Dictionary = wayfinder.nodes_data[nid]
	var db_pos := Vector2(float(d.get("map_x", 0.0)), float(d.get("map_y", 0.0)))
	if db_pos == Vector2.ZERO:
		return Vector2.INF

	# Match mini_map.gd's _db_to_map_pixels() normalization into [0..1]x[0..1].
	var norm := db_pos
	if db_pos.x > 1.0 or db_pos.y > 1.0:
		var mx := (db_pos.x / 2171.0) * 1024.0 - 983.6544
		var my := (db_pos.y / 1679.0) * 799.0 - 39.6304
		var px := 713.0 + (mx * 0.802252 - my * -0.454656)
		var py := 42.0 + (mx * -0.454656 + my * 0.802252)
		norm = Vector2(px / 1024.0, py / 1024.0)

	var campus_data: CampusData = waynavi.get("data") as CampusData
	if campus_data == null or campus_data.bounds.size == Vector2.ZERO:
		return Vector2.INF
	var b: Rect2 = campus_data.bounds
	var u := (norm.x - 0.1826) / (0.8115 - 0.1826)
	var v := (norm.y - 0.041) / (0.958 - 0.041)
	var raw_px := Vector2(b.position.x + u * b.size.x, b.position.y + v * b.size.y)

	# Snap the 360° node dot onto the nearest walkway just like WayNavi's GPS dot.
	var near := campus_data.walkways_near(raw_px, 25.0)
	if not near.is_empty():
		var best_w: Dictionary = near[0]
		for w in near:
			if float(w["d_m"]) < float(best_w["d_m"]):
				best_w = w
		return best_w["q"] as Vector2
	return raw_px


func _on_wayfinder_map_pressed() -> void:
	set_mode("waynavi")


func _exit_tree() -> void:
	var vp := get_viewport()
	if vp:
		vp.disable_3d = false
	if Global.orientation_changed.is_connected(_on_orientation_changed):
		Global.orientation_changed.disconnect(_on_orientation_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()


func _handle_back() -> void:
	if is_instance_valid(_schedule_layer) and _schedule_layer.visible:
		_close_schedule_overlay()
		return
	if _active_mode == "waynavi":
		_on_waynavi_back_requested()
		return
	if _active_mode == "wayfinder" and is_instance_valid(wayfinder):
		if wayfinder.map_open:
			wayfinder.close_map()
			return
		if wayfinder.search_open:
			wayfinder.close_search()
			return
	if Global.is_mobile:
		Global.set_portrait()
	get_tree().change_scene_to_file(MAIN_MENU_PATH)


func _on_waynavi_back_requested() -> void:
	set_mode("wayfinder")
	_sync_360_to_gps_location()


func set_mode(mode: String, animate: bool = true) -> void:
	if mode != "wayfinder" and mode != "waynavi":
		mode = "wayfinder"
	_active_mode = mode
	Global.view_mode = mode

	# Stop any in-flight TTS from the mode we are leaving.
	DisplayServer.tts_stop()

	var is_360 := (mode == "wayfinder")

	if is_instance_valid(wayfinder):
		wayfinder.visible = is_360
		wayfinder.process_mode = Node.PROCESS_MODE_INHERIT if is_360 else Node.PROCESS_MODE_DISABLED
		if wayfinder.camera:
			wayfinder.camera.current = is_360
		var wf_ui := wayfinder.get_node_or_null("UI") as CanvasLayer
		if wf_ui:
			wf_ui.visible = is_360
		if is_360:
			wayfinder.align_to_active_navigation()

	var vp := get_viewport()
	if vp:
		vp.disable_3d = not is_360

	if is_instance_valid(waynavi_layer) and is_instance_valid(waynavi):
		waynavi_layer.visible = not is_360
		waynavi.visible = not is_360
		waynavi.process_mode = Node.PROCESS_MODE_DISABLED if is_360 else Node.PROCESS_MODE_INHERIT

	_update_switcher_visuals(animate)


func _build_switcher_ui() -> void:
	_switcher_layer = CanvasLayer.new()
	_switcher_layer.name = "ModeSwitcherLayer"
	_switcher_layer.layer = 10
	add_child(_switcher_layer)

	var anchor_wrap := Control.new()
	anchor_wrap.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	anchor_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_switcher_layer.add_child(anchor_wrap)

	_pill = PanelContainer.new()
	_pill.name = "ModeSwitcherPill"
	_pill.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_pill.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = C_PILL_BG
	pill_style.border_color = C_PILL_BORDER
	pill_style.set_border_width_all(2)
	pill_style.set_corner_radius_all(999)
	pill_style.content_margin_left = 6
	pill_style.content_margin_right = 6
	pill_style.content_margin_top = 6
	pill_style.content_margin_bottom = 6
	pill_style.shadow_color = Color(0, 0, 0, 0.38)
	pill_style.shadow_size = 14
	pill_style.shadow_offset = Vector2(0, 4)
	_pill.add_theme_stylebox_override("panel", pill_style)
	anchor_wrap.add_child(_pill)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_pill.add_child(row)

	_btn_360 = _make_tab_button("360° View", "wayfinder")
	_btn_gps = _make_tab_button("GPS Map", "waynavi")
	_btn_schedule = Button.new()
	_btn_schedule.text = "Schedule"
	_btn_schedule.icon = preload("res://assets/icons/calendar.svg")
	_btn_schedule.focus_mode = Control.FOCUS_NONE
	_btn_schedule.custom_minimum_size = Vector2(0, 42)
	_btn_schedule.add_theme_font_override("font", JAKARTA)
	_btn_schedule.add_theme_font_size_override("font_size", 15)
	_btn_schedule.add_theme_constant_override("icon_max_width", 18)
	_btn_schedule.add_theme_color_override("font_color", C_IDLE_TEXT)
	var sched_st := StyleBoxFlat.new()
	sched_st.bg_color = Color(0, 0, 0, 0)
	sched_st.set_corner_radius_all(999)
	sched_st.content_margin_left = 14
	sched_st.content_margin_right = 14
	sched_st.content_margin_top = 6
	sched_st.content_margin_bottom = 6
	_btn_schedule.add_theme_stylebox_override("normal", sched_st)
	_btn_schedule.add_theme_stylebox_override("hover", sched_st)
	_btn_schedule.add_theme_stylebox_override("pressed", sched_st)
	_btn_schedule.pressed.connect(func():
		Global.play_click()
		_toggle_schedule_overlay())
	row.add_child(_btn_360)
	row.add_child(_btn_gps)
	row.add_child(_btn_schedule)

	UIMotion.add_press_feedback([_btn_360, _btn_gps, _btn_schedule])

	_gps_banner = Button.new()
	_gps_banner.name = "ActiveGpsRouteBanner"
	_gps_banner.visible = false
	_gps_banner.focus_mode = Control.FOCUS_NONE
	_gps_banner.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_gps_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_gps_banner.offset_bottom = -96.0
	_gps_banner.offset_top = -140.0
	_gps_banner.add_theme_font_override("font", JAKARTA)
	_gps_banner.add_theme_font_size_override("font_size", 16)
	_gps_banner.add_theme_color_override("font_color", C_TEXT)
	var b_style := StyleBoxFlat.new()
	b_style.bg_color = C_PILL_BG
	b_style.border_color = C_ACTIVE_BORDER
	b_style.set_border_width_all(2)
	b_style.set_corner_radius_all(999)
	b_style.content_margin_left = 18
	b_style.content_margin_right = 18
	b_style.content_margin_top = 8
	b_style.content_margin_bottom = 8
	_gps_banner.add_theme_stylebox_override("normal", b_style)
	_gps_banner.add_theme_stylebox_override("hover", b_style)
	_gps_banner.add_theme_stylebox_override("pressed", b_style)
	_gps_banner.pressed.connect(func():
		Global.play_click()
		set_mode("waynavi")
	)
	_switcher_layer.add_child(_gps_banner)
	UIMotion.add_press_feedback([_gps_banner])


func _update_gps_banner() -> void:
	if _gps_banner == null or not is_instance_valid(waynavi) or not is_instance_valid(wayfinder):
		return
	var src := waynavi.get("map") as CampusMapView
	var dest: Dictionary = waynavi.get("_dest") if waynavi.get("_dest") is Dictionary else {}
	var active := (_active_mode == "wayfinder") and src != null and not src.route_pts.is_empty() and not wayfinder.map_open and not wayfinder.search_open
	_gps_banner.visible = active
	if active:
		var dest_name := str(dest.get("name", "Destination"))
		var rem_text := ""
		if waynavi.has_method("_remaining_m"):
			var rem: float = waynavi._remaining_m()
			if rem > 0.0:
				rem_text = "  •  " + CampusData.format_distance(rem)
		_gps_banner.text = "GPS → " + dest_name + rem_text


func _make_tab_button(label: String, mode: String) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(132, 44)
	btn.add_theme_font_override("font", JAKARTA)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pressed.connect(func():
		Global.play_click()
		set_mode(mode)
	)
	return btn


func _update_switcher_visuals(animate: bool) -> void:
	if _switcher_layer:
		_switcher_layer.visible = true
	if _pill:
		_pill.visible = false
	_update_gps_banner()


func _target_pill_y() -> float:
	if _active_mode == "wayfinder":
		return 108.0
	return 216.0 if Global.is_portrait else 18.0


func _on_orientation_changed(_is_portrait: bool) -> void:
	_update_switcher_visuals(false)


func _style_tab(btn: Button, active: bool) -> void:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(999)
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	if active:
		style.bg_color = C_ACTIVE_BG
		style.border_color = C_ACTIVE_BORDER
		style.set_border_width_all(1)
	else:
		style.bg_color = Color(0, 0, 0, 0)
		style.set_border_width_all(0)

	var hover := style.duplicate() as StyleBoxFlat
	if not active:
		hover.bg_color = Color(1, 1, 1, 0.08)

	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", style)
	btn.add_theme_color_override("font_color", C_TEXT if active else C_IDLE_TEXT)
	btn.add_theme_color_override("font_hover_color", C_TEXT)
	btn.add_theme_color_override("font_pressed_color", C_TEXT)


func _apply_pending_nav_destination() -> void:
	if Global.pending_nav_destination.is_empty():
		return
	var entry: Dictionary = Global.pending_nav_destination.duplicate(true)
	Global.pending_nav_destination = {}
	_navigate_to_schedule_entry(entry, _active_mode)


func _toggle_schedule_overlay() -> void:
	if is_instance_valid(_schedule_layer) and _schedule_layer.visible:
		_close_schedule_overlay()
		return
	if not is_instance_valid(_schedule_layer):
		_schedule_layer = CanvasLayer.new()
		_schedule_layer.name = "ScheduleOverlayLayer"
		_schedule_layer.layer = 20
		add_child(_schedule_layer)

		var bg := ColorRect.new()
		bg.color = Color(0.035, 0.055, 0.11, 0.98)
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_STOP
		_schedule_layer.add_child(bg)

		_schedule_view = ScheduleView.new()
		var shared_data: CampusData = waynavi.get("data") as CampusData if is_instance_valid(waynavi) else null
		_schedule_view.setup(shared_data)
		_schedule_view.back_requested.connect(_close_schedule_overlay)
		_schedule_view.navigate_requested.connect(func(entry: Dictionary, nav_mode: String):
			_close_schedule_overlay()
			_navigate_to_schedule_entry(entry, nav_mode))
		_schedule_layer.add_child(_schedule_view)
	else:
		_schedule_view.refresh()
	_schedule_layer.visible = true


func _close_schedule_overlay() -> void:
	if is_instance_valid(_schedule_layer):
		_schedule_layer.visible = false


func _navigate_to_schedule_entry(entry: Dictionary, nav_mode: String) -> void:
	var bld_name := str(entry.get("building", "")).strip_edges()
	var room_name := str(entry.get("room", "")).strip_edges()
	var query_name := bld_name if bld_name != "" else room_name
	var office: Dictionary = _resolve_office_for_schedule(entry)

	if nav_mode == "wayfinder":
		var dest_dict := office if not office.is_empty() else {"name": query_name, "alt": []}
		_on_waynavi_view_360_requested(dest_dict)
		if is_instance_valid(wayfinder) and _find_wayfinder_node_for_dest(dest_dict) == -1:
			if not office.is_empty() and is_instance_valid(waynavi) and waynavi.has_method("_select_office"):
				set_mode("waynavi")
				waynavi._select_office(office, true)
		return

	set_mode("waynavi")
	if not is_instance_valid(waynavi):
		return
	if not office.is_empty() and waynavi.has_method("_select_office"):
		waynavi._select_office(office, true)
		if room_name != "" and waynavi.has_method("set_target_room"):
			waynavi.set_target_room(room_name)
		var fl := int(entry.get("floor", 0))
		if fl <= 0 and room_name != "" and office.get("info") is Dictionary:
			var hit := CampusData.find_room_floor(office["info"], room_name)
			if not hit.is_empty():
				fl = int(hit["floor"])
		if room_name != "" and waynavi.has_method("_toast_msg"):
			var display_rm := ("Room " + room_name) if room_name.is_valid_int() else room_name
			var msg := "%s — %s" % [str(office.get("name", query_name)), display_rm]
			if fl > 0:
				msg += " (%s)" % CampusData.format_floor_ordinal(fl)
			waynavi._toast_msg(msg)
	else:
		var search_box := waynavi.get("_search") as LineEdit
		if search_box and query_name != "":
			search_box.text = query_name
			if waynavi.has_method("_on_search_changed"):
				waynavi._on_search_changed(query_name)
		if waynavi.has_method("_toast_msg"):
			waynavi._toast_msg("Pick the closest match for '%s'" % query_name)


func _resolve_office_for_schedule(entry: Dictionary) -> Dictionary:
	if not is_instance_valid(waynavi) or waynavi.get("data") == null:
		return {}
	var d: CampusData = waynavi.data
	var oid := str(entry.get("office_id", "")).strip_edges()
	var onode := str(entry.get("office_node", "")).strip_edges()
	if oid != "" or onode != "":
		for o in d.offices:
			if (oid != "" and str(o.get("id", "")) == oid) or (onode != "" and str(o.get("node", "")) == onode):
				return o
	var bld_name := str(entry.get("building", "")).strip_edges()
	var room_name := str(entry.get("room", "")).strip_edges()
	var query_name := bld_name if bld_name != "" else room_name
	if query_name != "":
		var matches := d.search(query_name, 1)
		if not matches.is_empty():
			return matches[0]
		return _find_waynavi_office_for_node({"display_name": query_name})
	return {}
