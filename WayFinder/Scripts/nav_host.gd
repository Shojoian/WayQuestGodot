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
var _active_mode: String = "wayfinder"
var _pill_tween: Tween = null
var _last_popup_sig: Array = []
var _last_mini_sig: Array = []
var _initial_gps_snapped: bool = false
var _cached_route_key: Array = []
var _cached_route_pts := PackedVector2Array()
var _last_synced_360_nid: int = -1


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
	if is_instance_valid(wayfinder) and waynavi.get("data") != null:
		wayfinder.campus_data = waynavi.data
	if waynavi.has_signal("view_360_requested"):
		waynavi.view_360_requested.connect(_on_waynavi_view_360_requested)
	if waynavi.has_signal("back_requested"):
		waynavi.back_requested.connect(_on_waynavi_back_requested)
	if waynavi.has_signal("find_me_pressed"):
		waynavi.find_me_pressed.connect(_sync_360_to_gps_location)
	if waynavi.has_signal("route_cleared"):
		waynavi.route_cleared.connect(_on_waynavi_route_cleared)
	if waynavi.has_signal("data_reloaded"):
		waynavi.data_reloaded.connect(_on_waynavi_data_reloaded)

	_setup_popup_gps_map()
	_setup_mini_gps_map()
	_setup_wayfinder_gps_button()
	_setup_wayfinder_find_me_button()
	_setup_wayfinder_help_button()
	_setup_route_sync()
	_setup_startup_gps_listener()
	_build_switcher_ui()
	Global.orientation_changed.connect(_on_orientation_changed)

	var session := Global.load_nav_session()
	var start_mode := Global.initial_nav_mode if Global.initial_nav_mode in ["wayfinder", "waynavi"] else "wayfinder"
	if Global.resume_cached_mode and session.get("mode", "") in ["wayfinder", "waynavi"]:
		start_mode = str(session["mode"])
	Global.resume_cached_mode = false
	set_mode(start_mode, false)
	if not session.is_empty():
		call_deferred("_restore_nav_session", session)
	if not Global.has_seen_intro or Global.replay_intro:
		Global.replay_intro = false
		call_deferred("_start_onboarding_tutorial")


func _start_onboarding_tutorial() -> void:
	for c in get_children():
		if c is OnboardingTutorial:
			return
	var tut := OnboardingTutorial.new()
	tut.setup(self)
	add_child(tut)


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


func _setup_wayfinder_find_me_button() -> void:
	if not is_instance_valid(wayfinder):
		return
	var hud := wayfinder.get_node_or_null("UI/HUD") as Control
	if hud == null:
		return
	var btn := Button.new()
	btn.name = "FindMeButton"
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -156
	btn.offset_top = 152
	btn.offset_right = -24
	btn.offset_bottom = 204
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "Snap 360° view to your GPS location"
	btn.add_theme_font_override("font", JAKARTA)
	btn.add_theme_font_size_override("font_size", 15)
	btn.add_theme_color_override("font_color", Color("f1f5f9"))
	btn.add_theme_constant_override("h_separation", 8)
	btn.add_theme_constant_override("icon_max_width", 20)
	btn.text = "Find me"
	btn.icon = preload("res://assets/icons/follow.svg")
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.075, 0.114, 0.18, 0.90)
	st.border_color = Color(0.145, 0.388, 0.922, 0.55)
	st.set_border_width_all(1)
	st.set_corner_radius_all(999)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 8
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	btn.add_theme_stylebox_override("pressed", st)
	btn.pressed.connect(_on_wayfinder_find_me_pressed)
	btn.pressed.connect(Global.play_click)
	hud.add_child(btn)
	UIMotion.add_press_feedback([btn])


func _setup_wayfinder_help_button() -> void:
	if not is_instance_valid(wayfinder):
		return
	var hud := wayfinder.get_node_or_null("UI/HUD") as Control
	if hud == null:
		return
	var btn := Button.new()
	btn.name = "HelpTutorialButton"
	btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -216
	btn.offset_top = 152
	btn.offset_right = -164
	btn.offset_bottom = 204
	btn.focus_mode = Control.FOCUS_NONE
	btn.tooltip_text = "Show app tutorial"
	btn.icon = preload("res://assets/icons/info.svg")
	btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn.add_theme_constant_override("icon_max_width", 22)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.075, 0.114, 0.18, 0.90)
	st.border_color = Color(0.2, 0.255, 0.333, 0.85)
	st.set_border_width_all(1)
	st.set_corner_radius_all(999)
	st.shadow_color = Color(0, 0, 0, 0.35)
	st.shadow_size = 8
	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", st)
	btn.add_theme_stylebox_override("pressed", st)
	btn.pressed.connect(func() -> void:
		Global.play_click()
		_start_onboarding_tutorial())
	hud.add_child(btn)
	UIMotion.add_press_feedback([btn])


func _on_wayfinder_find_me_pressed() -> void:
	if not is_instance_valid(waynavi) or not is_instance_valid(wayfinder):
		return
	if waynavi.has_method("_locate"):
		waynavi._locate()
		# Restore follow_360 after snapping to the real GPS node so 360° movement stays tracked.
		if "follow_360" in waynavi:
			waynavi.follow_360 = true
		_last_synced_360_nid = -1
	else:
		_sync_360_to_gps_location()


func _setup_route_sync() -> void:
	if not is_instance_valid(wayfinder) or not wayfinder.route_navigator:
		return
	var rn := wayfinder.route_navigator
	if is_instance_valid(waynavi):
		var voice_node := waynavi.get("_voice") as Node
		if voice_node != null and "enabled" in voice_node and rn.has_method("set_voice_enabled"):
			rn.set_voice_enabled(bool(voice_node.enabled))
	if rn.has_signal("voice_toggled"):
		rn.voice_toggled.connect(func(on: bool) -> void:
			if is_instance_valid(waynavi):
				var voice_node := waynavi.get("_voice") as Node
				if voice_node != null and voice_node.has_method("set_enabled"):
					voice_node.set_enabled(on)
				if waynavi.has_method("_refresh_sheet"):
					waynavi._refresh_sheet())
	if rn.has_signal("stop_requested"):
		rn.stop_requested.connect(func() -> void:
			if is_instance_valid(waynavi) and waynavi.has_method("_navigating") and waynavi._navigating():
				if waynavi.has_method("_clear_route"):
					waynavi._clear_route())
	if rn.has_signal("arrived"):
		rn.arrived.connect(func(_node_id: int) -> void:
			if is_instance_valid(waynavi) and not (waynavi.get("_dest") as Dictionary).is_empty():
				if waynavi.has_method("_clear_route"):
					waynavi._clear_route(false))


func _on_waynavi_route_cleared() -> void:
	if is_instance_valid(wayfinder) and wayfinder.route_navigator and wayfinder.route_navigator.is_active():
		wayfinder.route_navigator.stop()


func _on_waynavi_data_reloaded() -> void:
	if not is_instance_valid(waynavi) or waynavi.get("data") == null:
		return
	if is_instance_valid(wayfinder):
		wayfinder.campus_data = waynavi.data
	_cached_route_key.clear()
	if is_instance_valid(popup_gps_map):
		popup_gps_map.refresh_data(waynavi.data)
		_sync_popup_gps_map(false)
	if is_instance_valid(mini_gps_map):
		mini_gps_map.refresh_data(waynavi.data)
		_sync_mini_gps_map(true)


func _on_wayfinder_nav_gps_pressed() -> void:
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	var selected_office: Dictionary = wayfinder.selected_search_office if "selected_search_office" in wayfinder else {}
	var selected_room: String = str(wayfinder.selected_search_room) if "selected_search_room" in wayfinder else ""
	if not selected_office.is_empty():
		wayfinder.close_search()
		set_mode("waynavi")
		if waynavi.has_method("_select_office"):
			waynavi._select_office(selected_office, true)
			if selected_room != "" and waynavi.has_method("set_target_room"):
				waynavi.set_target_room(selected_room)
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
	if gps_node != null:
		# Keep GpsService alive even while WayNavi UI is paused in 360° mode.
		gps_node.process_mode = Node.PROCESS_MODE_ALWAYS
		if gps_node.has_signal("fix_changed") and not gps_node.fix_changed.is_connected(_on_startup_gps_fix):
			gps_node.fix_changed.connect(_on_startup_gps_fix)
	var voice_node := waynavi.get("_voice") as Node
	if voice_node != null:
		# Keep VoiceGuide and its AudioStreamPlayers alive while WayNavi UI is paused in 360° mode.
		voice_node.process_mode = Node.PROCESS_MODE_ALWAYS


func _on_startup_gps_fix(_fix: Dictionary) -> void:
	_try_initial_gps_snap()


func _try_initial_gps_snap() -> void:
	if _initial_gps_snapped:
		return
	if not is_instance_valid(wayfinder) or not is_instance_valid(waynavi):
		return
	if wayfinder.nodes_data.is_empty() or waynavi.get("data") == null:
		return
	var gps_node := waynavi.get("gps") as Node
	if gps_node == null or not gps_node.has_method("current"):
		return
	var fix: Dictionary = gps_node.current()
	if not bool(fix.get("valid", false)) or str(fix.get("source", "")) == "demo":
		return
	var px: Vector2 = waynavi.data.geo_to_px(float(fix.get("lat", 0.0)), float(fix.get("lng", 0.0)))
	if waynavi.data.distance_to_campus_m(px) > 250.0:
		return
	var nid := _find_nearest_wayfinder_node_to_px(px)
	if nid == -1:
		return
	_initial_gps_snapped = true
	if nid != wayfinder.current_node_id:
		wayfinder.load_location(nid)


func _on_waynavi_view_360_requested(dest: Dictionary) -> void:
	if not is_instance_valid(wayfinder):
		return
	var start_nid: int = wayfinder.loading_node_id if wayfinder.loading_node_id != -1 else wayfinder.current_node_id
	var dest_nid := _find_wayfinder_node_for_dest(dest)
	if start_nid == -1:
		start_nid = dest_nid
	set_mode("wayfinder")
	if start_nid != -1 and start_nid != wayfinder.current_node_id:
		wayfinder.load_location(start_nid)
	if dest_nid != -1 and start_nid != -1 and dest_nid != start_nid and wayfinder.route_navigator:
		var waynavi_navigating := is_instance_valid(waynavi) and waynavi.has_method("_navigating") and bool(waynavi._navigating())
		wayfinder.route_navigator.start_route(dest_nid, start_nid, not waynavi_navigating)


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
		var cur_nid: int = wayfinder.loading_node_id if wayfinder.loading_node_id != -1 else wayfinder.current_node_id
		if cur_nid != -1 and cur_nid != _last_synced_360_nid:
			_last_synced_360_nid = cur_nid
			var node_px := _wayfinder_node_campus_px(cur_nid)
			if node_px != Vector2.INF and is_instance_valid(waynavi) and waynavi.has_method("sync_360_position"):
				waynavi.sync_360_position(node_px)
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

	# Keep 360° nodes inside walkable open areas (e.g. Field, covered courts) at
	# their exact admin-dashboard position rather than pulling them to a side path.
	var fp := campus_data.smallest_footprint_at(raw_px)
	if not fp.is_empty() and campus_data.is_walkable(fp):
		return raw_px

	# Snap 360° nodes onto the closest pathway so hand-placed nodes align with walkways.
	var near := campus_data.walkways_near(raw_px, Guide.SNAP_MAX_M)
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
	_save_nav_session()
	var vp := get_viewport()
	if vp:
		vp.disable_3d = false
	if Global.orientation_changed.is_connected(_on_orientation_changed):
		Global.orientation_changed.disconnect(_on_orientation_changed)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		_save_nav_session()


func _save_nav_session() -> void:
	var session := {
		"mode": _active_mode,
		"node_id": -1,
		"yaw": 0.0,
		"pitch": 0.0,
		"wf_dest_id": -1,
		"wn_dest_id": "",
		"wn_dest_name": "",
		"wn_dest_node": "",
		"wn_target_room": "",
	}
	if is_instance_valid(wayfinder):
		var nid: int = wayfinder.loading_node_id if wayfinder.loading_node_id != -1 else wayfinder.current_node_id
		session["node_id"] = nid
		session["yaw"] = wayfinder.target_yaw
		session["pitch"] = wayfinder.target_pitch
		if wayfinder.route_navigator and not wayfinder.route_navigator.route.is_empty():
			session["wf_dest_id"] = wayfinder.route_navigator.destination_id
	if is_instance_valid(waynavi):
		var dest_val = waynavi.get("_dest")
		if dest_val is Dictionary and not dest_val.is_empty() and not bool(waynavi.get("_arrived")):
			session["wn_dest_id"] = str(dest_val.get("id", ""))
			session["wn_dest_name"] = str(dest_val.get("name", ""))
			session["wn_dest_node"] = str(dest_val.get("node", ""))
			session["wn_target_room"] = str(waynavi.get("_target_room"))
	Global.save_nav_session(session)


func _restore_nav_session(session: Dictionary) -> void:
	var restored_nid := -1
	var nid := int(session.get("node_id", -1))
	if is_instance_valid(wayfinder) and nid != -1 and wayfinder.nodes_data.has(nid):
		_initial_gps_snapped = true
		restored_nid = nid
		if nid != wayfinder.current_node_id:
			wayfinder.load_location(nid)
		wayfinder.target_yaw = float(session.get("yaw", wayfinder.target_yaw))
		wayfinder.target_pitch = float(session.get("pitch", wayfinder.target_pitch))
		var wf_dest := int(session.get("wf_dest_id", -1))
		if wf_dest != -1 and wf_dest != restored_nid and wayfinder.nodes_data.has(wf_dest) and wayfinder.route_navigator:
			wayfinder.route_navigator.start_route(wf_dest, restored_nid)
	var wn_dest_id := str(session.get("wn_dest_id", ""))
	var wn_dest_name := str(session.get("wn_dest_name", ""))
	var wn_dest_node := str(session.get("wn_dest_node", ""))
	var wn_target_room := str(session.get("wn_target_room", ""))
	if wn_dest_id != "" and is_instance_valid(waynavi) and waynavi.get("data") != null:
		var d: CampusData = waynavi.data
		var office: Dictionary = {}
		for o in d.offices:
			if str(o.get("id", "")) == wn_dest_id or (wn_dest_name != "" and str(o.get("name", "")) == wn_dest_name):
				office = o
				break
		if office.is_empty() and wn_dest_node != "" and d.nodes.has(wn_dest_node):
			office = {
				"id": wn_dest_id,
				"name": wn_dest_name if wn_dest_name != "" else "Destination",
				"node": wn_dest_node,
				"pos": d.nodes[wn_dest_node]["pos"],
			}
		if not office.is_empty() and waynavi.has_method("_select_office"):
			waynavi._select_office(office, true)
			if wn_target_room != "" and waynavi.has_method("set_target_room"):
				waynavi.set_target_room(wn_target_room)


func _handle_back() -> void:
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


func set_mode(mode: String, animate: bool = true) -> void:
	if mode != "wayfinder" and mode != "waynavi":
		mode = "wayfinder"
	_active_mode = mode
	Global.view_mode = mode

	var is_360 := (mode == "wayfinder")

	# Stop any in-flight TTS only when leaving 360° mode and GPS navigation isn't speaking.
	if not is_360:
		var waynavi_navigating := is_instance_valid(waynavi) and waynavi.has_method("_navigating") and bool(waynavi._navigating())
		if not waynavi_navigating:
			DisplayServer.tts_stop()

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
		if "follow_360" in waynavi:
			waynavi.follow_360 = is_360
		if not is_360:
			var gps_fix_dict = waynavi.get("_gps_fix")
			if gps_fix_dict is Dictionary and not gps_fix_dict.is_empty() and waynavi.has_method("_on_gps_fix"):
				waynavi._on_gps_fix(gps_fix_dict)
	if is_360:
		_last_synced_360_nid = -1
		if is_instance_valid(wayfinder) and wayfinder.route_navigator and wayfinder.route_navigator.has_method("set_voice_enabled"):
			var voice_node := waynavi.get("_voice") as Node if is_instance_valid(waynavi) else null
			if voice_node != null and "enabled" in voice_node:
				wayfinder.route_navigator.set_voice_enabled(bool(voice_node.enabled))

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
	row.add_child(_btn_360)
	row.add_child(_btn_gps)

	UIMotion.add_press_feedback([_btn_360, _btn_gps])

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
