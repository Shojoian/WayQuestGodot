extends Control
signal view_360_requested(dest: Dictionary)
signal back_requested
signal find_me_pressed
signal route_cleared
signal data_reloaded
## WayNavi - campus map navigation (ported from the standalone WayFinder app,
## restyled with WayQuest's dark glass look).
##
## Builds the whole UI in code: a floating search card, an interactive map and a
## bottom sheet that shows where you are and the steps to a building. The
## position comes from GpsService (device fix, IP lookup or a demo spot).

const PANEL_RADIUS := 26
const SHEET_RADIUS := 34
const MARGIN := 18

## A fix this close to the campus outline still counts as "on campus".
const GPS_ON_CAMPUS_M := 250.0
## Farthest walkway node accepted as the walking origin, in metres.
const GPS_SNAP_REACH_M := 90.0

## WayQuest slate + green palette (matches ui/wayquest_theme.tres).
const C_SHEET := Color(0.09, 0.125, 0.2, 0.97)
const C_BG := Color(0.059, 0.09, 0.165, 0.94)
const C_TEXT := Color("f1f5f9")
const C_MUTED := Color("94a3b8")
const C_LINE := Color(0.2, 0.255, 0.333, 0.85)
## Filled badges with white text; green-700 keeps that text readable.
const C_PRIMARY := Color("15803d")
## Green for text, dots and outlines on the dark panels.
const C_ACCENT := Color("4ade80")
const C_ACCENT_FILL := Color("22c55e")
const C_AMBER := Color("f0a02a")
const C_CHIP := Color("1e293b")
const C_BTN_BORDER := Color("334155")
const C_BTN_HOVER := Color("334155")
const C_BTN_HOVER_BORDER := Color("64748b")
const C_BTN_PRESSED := Color("0f172a")
const JAKARTA := preload("res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf")
const ICON_BACK := preload("res://assets/icons/arrow_back.svg")
const ICON_SEARCH := preload("res://assets/icons/search.svg")
const ICON_SAFETY := preload("res://assets/icons/shield.svg")
const ICON_PIN := preload("res://assets/icons/map_pin.svg")
const ICON_PLUS := preload("res://assets/icons/plus.svg")
const ICON_MINUS := preload("res://assets/icons/minus.svg")
const ICON_EXPAND := preload("res://assets/icons/expand.svg")
const ICON_FOLLOW := preload("res://assets/icons/follow.svg")
const ICON_MENU := preload("res://assets/icons/menu.svg")
const ICON_SEND := preload("res://assets/icons/send.svg")
## Panels hug the left edge at this width when the screen is landscape.
const LANDSCAPE_COL_W := 420.0

const SELECT_MODES := "res://scenes/mainmenu.tscn"
const C_GOOD := Color("4ade80")
const C_EVAC_ON := Color("7cf0a6")
const C_BAD := Color("c0392b")

const GpsScript := preload("res://waynavi/scripts/gps_service.gd")
const CompassScript := preload("res://waynavi/scripts/compass_badge.gd")
## Pure walking rules (arrival, reroute, step progress, line cleanup).
const Guide := preload("res://waynavi/scripts/route_guidance.gd")
## Heading low-pass used for the compass dial (see motion_filters.gd).
const Filters := preload("res://waynavi/scripts/motion_filters.gd")
## The maximized directions panel covers at most half the screen; beyond it the
## sheet's middle (steps, building details) scrolls instead of growing.
const SHEET_MAX_FRAC := 0.5
## The minimized panel lists only this many steps (the current one first).
const SHEET_MIN_STEPS := 3
## After this long walking a route the panel minimizes itself...
const AUTO_MIN_MS := 5000
## ...and opens again when the next turn is this close.
const TURN_NEAR_M := 15.0
## A manual minimize / maximize wins over the automatic one for this long.
const SHEET_USER_HOLD_MS := 15000
## The voice warns of a turn this far ahead of it.
const VOICE_PREWARN_M := 10.0
const VoiceScript := preload("res://waynavi/scripts/voice_guide.gd")
## Never squeeze the scrolling part below this, even on a short screen.
const SHEET_MIN_BODY_PX := 96.0
## Without a phone compass the dial shows the walking direction: the route a
## few metres ahead of the walker, which is steady, unlike the straight bearing
## to a door that swings wildly when you are a few metres from it.
const AHEAD_M := 8.0

var data: CampusData
var map: CampusMapView
var gps: Node

var _top_stack: VBoxContainer
var _search: LineEdit
var _results: PanelContainer
var _results_box: VBoxContainer
var _sheet_wrap: VBoxContainer
var _sheet: PanelContainer
var _sheet_box: VBoxContainer
var _zoom_col: VBoxContainer
var _toast: Label
var _gps_pill: PanelContainer
var _gps_text: Label
var _gps_dot: Panel
## Imagery source line ("Imagery (c) Google"), drawn above the bottom sheet.
var _credit: Label

var _bold: Font
var _regular: Font
var _start_node := ""
var _dest: Dictionary = {}
var _target_room := ""
var _route_ids: Array = []
var _route_total := 0.0
var _unmapped_leg := 0.0
var _steps: Array = []

var _gps_fix: Dictionary = {}
var _gps_px := Vector2.ZERO
var _gps_ok := false
var _on_campus := false
## Straight stretch from the fix to the nearest walkway: walked, but not mapped.
var _start_offset := 0.0
## Where the fix projects onto the walkway: the route line starts there.
var _route_start := Vector2.ZERO
## Walk along the walkway from that projection to the first graph vertex; it
## belongs to the first leg, not to the "reach the walkway" step.
var _walkway_tail_m := 0.0
## Drawn route and its goal vertex, kept here so progress can be measured
## without reaching into the map view.
var _route_pts := PackedVector2Array()
var _goal_node := ""
## Metres walked along the route and the step that is current now.
var _route_arc_m := 0.0
var _step_index := 0
## Arrival and reroute counters: one noisy fix must not fire either.
var _arrive_streak := 0
var _arrived := false
var _off_m := 0.0
var _off_streak := 0
var _reveal_tween: Tween
## What the card currently says, so an uneventful fix does not rebuild it.
var _sheet_sig := ""
## One door per destination: re-picking the nearest door on every fix made the
## route flip between the four entrances of Values Education.
var _door_pick = Guide.DoorPick.new()
var _gps_hint_shown := false
## Route stability: prevent thrashing between similar routes
var _current_route_edge_ids := {}
var _last_reroute_ms := 0
var _reroute_cooldown_ms := 8000
## Seconds between registry checks while the map is open.
const NAMES_POLL_S := 60.0
## The cached registry changed while a route was open; reload when it closes.
var _names_stale := false
var _compass_wrap: PanelContainer
var _compass_dial: Control
var _compass_head: Label
var _compass_cap: Label
## Compass smoothing: the dial and needle ease toward their targets each frame.
var _dial_filter = Filters.HeadingFilter.new()
var _needle_filter = Filters.HeadingFilter.new()
var _dial_target := 0.0
var _needle_target := NAN
## True when the target is the phone's heading (already smoothed by GpsService).
var _dial_live := false
var _dial_mode := ""
var _dial_drawn := -999.0
var _needle_drawn := NAN
## Marker snapping: the fix projected onto the route line while it is within
## the GPS error of it. Progress, arrival and the drawn dot use this point;
## rerouting still uses the raw fix so walking away is noticed.
var _snap_px := Vector2.ZERO
var _snapped := false
## Walkway magnet: which walkway the walker is on (Guide.PathMagnet). It holds
## the dot to that walkway, starts reroutes on it and tells a parallel walkway
## from the route. `_magnet_fix` is the lat/lng it last saw, so a fix replayed
## by the arrival timer is not counted twice.
var _magnet = Guide.PathMagnet.new()
var _magnet_fix := Vector2.INF
var _arrival_popup: Control
## Evacuation areas from the admin (map space), whether they are drawn, the
## button, and the request in flight.
var _evac_areas: Array = []
var _evac_on := false
var _evac_btn: Button
var _evac_http: HTTPRequest
var _evac_flash_tween: Tween = null
## Key of the walkway the route's first (partial) leg runs along.
var _route_start_edge := ""
## The magnet's walkway counts as the route within this of the drawn line
## (covers the short vertex links, which are not walkways of their own).
const MAGNET_ON_ROUTE_M := 1.5
## Footprint of the destination building (empty when it has none).
var _dest_poly := PackedVector2Array()
## The scrolling middle of the bottom sheet and the row of the current step.
var _sheet_scroll: ScrollContainer
var _sheet_body: VBoxContainer
var _current_step_row: Control
var _sheet_fit_queued := false
## Directions panel minimized to SHEET_MIN_STEPS lines (else up to half screen).
var _sheet_min := false
var _sheet_user_until_ms := 0
var _nav_since_ms := -1
var _near_turn_ms := 0
## The fix moved out of any solid building onto the nearest walkway (open
## ground such as the field or the social hall keeps the raw fix).
var _gps_free_px := Vector2.ZERO
var _in_building := false
## Distance from the fix to the nearest walkway, and the debounced "on a
## walkway" state that picks arrow or dot.
var _path_dist_m := INF
var _arrow_hold = Filters.Debounce.new()
var _recenter_btn: Button
var _calib_banner: PanelContainer
var _voice: Node
var _voice_btn: Button
## Steps already announced (at the corner, and VOICE_PREWARN_M before it).
var _spoken_step := -1
var _warned_step := -1
var _was_dr := false
var follow_360 := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bold = _jakarta(700)
	_regular = _jakarta(500)
	data = CampusData.new()
	if not data.load_all():
		_build_placeholder()
		return
	_start_node = data.default_start_node()
	_build_ui()
	Global.register_buttons(self)
	# WayNavi is a portrait screen: the baked picture is portrait-shaped and the
	# cards are laid out full width, so follow the device everywhere else but
	# pin this scene upright. On desktop the window shape decides instead.
	if Global.is_mobile:
		Global.set_portrait()
	else:
		Global.check_orientation.call_deferred()
	Global.orientation_changed.connect(_apply_layout)
	_apply_layout.call_deferred(Global.is_portrait)
	_boot()
	_sync_names()
	# The GPS service only forwards a fix once the walker has moved 2 m, so a
	# person standing at the door would never collect the three fixes arrival
	# needs. Re-check on a timer while a route is open.
	var arrival_tick := Timer.new()
	arrival_tick.wait_time = 1.0
	arrival_tick.autostart = true
	arrival_tick.timeout.connect(_on_arrival_tick)
	add_child(arrival_tick)
	var poll := Timer.new()
	poll.process_mode = Node.PROCESS_MODE_ALWAYS
	poll.wait_time = NAMES_POLL_S
	poll.autostart = true
	poll.timeout.connect(_sync_names)
	add_child(poll)


func _process(delta: float) -> void:
	_tick_compass(delta)
	_tick_sheet_auto()


## Pulls the building registry from the web admin on start and every
## NAMES_POLL_S seconds. When it differs from the cached copy, the cache is
## rewritten and the scene reloads to redraw the map - right away when no route
## is open, otherwise once the route is cleared.
func _sync_names() -> void:
	var http := HTTPRequest.new()
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_names_done.bind(http))
	if http.request(CampusData.NAMES_URL + "&cb=" + str(int(Time.get_unix_time_from_system()))) != OK:
		http.queue_free()


func _on_names_done(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray, http: HTTPRequest) -> void:
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		return
	var text := CampusData.names_overlay_from_registry(body.get_string_from_utf8())
	if text == "":
		return
	if FileAccess.file_exists(CampusData.NAMES_CACHE) \
			and FileAccess.get_file_as_string(CampusData.NAMES_CACHE) == text:
		return
	var f := FileAccess.open(CampusData.NAMES_CACHE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(text)
	f.close()
	if _dest.is_empty():
		_reload_campus_data()
	else:
		_names_stale = true


func _reload_campus_data() -> void:
	_names_stale = false
	var fresh := CampusData.new()
	if not fresh.load_all():
		return
	data = fresh
	_resolve_start()
	if is_instance_valid(map):
		map.refresh_data(data)
		map.start_node = _start_node
		map.queue_redraw()
	if _search != null and _results != null and _results.visible:
		_on_search_changed(_search.text)
	_refresh_sheet()
	data_reloaded.emit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


## Android's hardware/gesture Back arrives as a window notification rather than
## an input action (the project sets `quit_on_go_back = false`), so without this
## the button did nothing on the map screen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and get_tree().current_scene == self:
		_go_back()


func _go_back() -> void:
	if get_tree().current_scene != self:
		back_requested.emit()
		return
	# The menus are landscape; hand the screen back to them.
	if Global.is_mobile:
		Global.set_portrait()
	get_tree().change_scene_to_file(SELECT_MODES)


## Portrait keeps the original full-width phone layout; landscape (WayQuest's
## default) pins the cards into a left column so the map stays visible.
func _apply_layout(is_portrait: bool) -> void:
	if _top_stack == null:
		return
	for c: Control in [_top_stack, _sheet_wrap]:
		c.anchor_right = 1.0 if is_portrait else 0.0
		c.offset_right = -MARGIN if is_portrait else MARGIN + LANDSCAPE_COL_W
	# keep the sheet's buttons clear of the Android gesture / navigation bar
	_sheet_wrap.offset_bottom = -MARGIN - _bottom_inset()
	var toast_wrap := _toast.get_parent() as Control
	toast_wrap.offset_left = 40 if is_portrait else MARGIN * 2 + LANDSCAPE_COL_W
	toast_wrap.offset_bottom = -150 if is_portrait else -MARGIN
	_queue_sheet_fit()
	if is_portrait:
		_compass_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_place_compass()
	else:
		# top right, above the zoom column (which goes back to the middle)
		_zoom_col.anchor_top = 0.5
		_zoom_col.anchor_bottom = 0.5
		_zoom_col.grow_vertical = Control.GROW_DIRECTION_BOTH
		_zoom_col.offset_top = 0
		_zoom_col.offset_bottom = 0
		_compass_wrap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_compass_wrap.position = Vector2(size.x - _compass_wrap.size.x - MARGIN, MARGIN)


## Portrait: the dial sits just under the top card, so the calibration banner
## (which grows the card's stack) pushes it down instead of being covered.
func _place_compass() -> void:
	if not Global.is_portrait or _compass_wrap == null or _zoom_col == null:
		return
	var below := _top_stack.position.y + _top_stack.size.y + 12.0
	_compass_wrap.position = Vector2(MARGIN, below)
	# map tools hang from the top card on the right, level with the compass
	_zoom_col.anchor_top = 0.0
	_zoom_col.anchor_bottom = 0.0
	_zoom_col.grow_vertical = Control.GROW_DIRECTION_END
	_zoom_col.offset_top = below
	_zoom_col.offset_bottom = below


## Height of the system bar at the bottom of a phone screen, in this
## control's units; 0 on desktop.
func _bottom_inset() -> float:
	if not Global.is_mobile:
		return 0.0
	var safe := DisplayServer.get_display_safe_area()
	var win := DisplayServer.window_get_size()
	if win.y <= 0 or safe.size.y <= 0:
		return 0.0
	var px := float(win.y - safe.end.y)
	if px <= 0.0 or px > win.y * 0.15:
		return 0.0
	return px * (size.y / float(win.y))


## Shown until a map dataset exists in res://waynavi/data/, so an empty project explains
## itself instead of failing with runtime errors.
func _build_placeholder() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(C_SHEET, 20, true))
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.grow_vertical = Control.GROW_DIRECTION_BOTH
	card.custom_minimum_size = Vector2(360, 0)
	add_child(card)

	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 20)
	pad.add_theme_constant_override("margin_right", 20)
	pad.add_theme_constant_override("margin_top", 18)
	pad.add_theme_constant_override("margin_bottom", 18)
	card.add_child(pad)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	pad.add_child(box)

	box.add_child(_label("WayFinder", 24, C_TEXT, true))
	box.add_child(_label("No map loaded yet", 16, C_PRIMARY, true))
	var reason := _label(data.error, 12, C_AMBER)
	reason.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reason.custom_minimum_size = Vector2(320, 0)
	box.add_child(reason)
	box.add_child(_label("Drop the campus map into res://waynavi/data/:", 12, C_TEXT))
	for line in [
		"latestmap.json - campus border + building footprints",
		"pathway_latest.json - walkway network (edges with distance_m)",
		"map.png - optional background picture",
		"map_config.json - optional projection override",
		"office_mapping.json - optional names for the pins",
		"gps_config.json - optional position source (lat/lng, IP API or feed)",
	]:
		var row := _label("- " + line, 11, C_MUTED)
		row.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.custom_minimum_size = Vector2(320, 0)
		box.add_child(row)
	if OS.get_cmdline_user_args().has("--shot"):
		_take_shot.call_deferred()


func _take_shot() -> void:
	await get_tree().create_timer(0.6).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("user://shot.png")
	print("SHOT: ", ProjectSettings.globalize_path("user://shot.png"))
	get_tree().quit()


## Plus Jakarta Sans at one weight. Set per label, never as the scene theme: the
## map draws its building names with the default font and must not change.
func _jakarta(weight: int) -> Font:
	var f := FontVariation.new()
	f.base_font = JAKARTA
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	return f


# ------------------------------------------------------------------- boot ---

func _boot() -> void:
	map.setup(data)
	map.poi_tapped.connect(_on_poi_tapped)
	map.building_tapped.connect(_on_building_tapped)
	map.map_tapped.connect(_on_map_tapped)
	map.auto_rotate_paused_changed.connect(func(_p: bool) -> void: _sync_recenter())
	_voice = VoiceScript.new()
	_voice.name = "Voice"
	add_child(_voice)
	_refresh_sheet()

	# Position first: it decides the walking origin every route starts from.
	gps = GpsScript.new()
	gps.name = "Gps"
	add_child(gps)
	gps.fix_changed.connect(_on_gps_fix)
	gps.status_changed.connect(_on_gps_status)
	# the phone turning moves the compass only, so it is not routed through the
	# fix (which would re-plan the route 10 times a second)
	gps.heading_changed.connect(_on_heading_changed)
	gps.compass_unreliable.connect(func(bad: bool) -> void:
		if _calib_banner != null:
			_calib_banner.visible = bad)
	gps.start(data, OS.get_cmdline_user_args())

	var args := OS.get_cmdline_user_args()
	var want_dest := ""
	var want_search := ""
	var want_zoom := -1.0
	var want_tap := Vector2(-1, -1)
	var want_tapmap := Vector2(-1, -1)
	for a in args:
		if a.begins_with("--dest="):
			want_dest = a.substr(7)
		elif a.begins_with("--search="):
			want_search = a.substr(9)
		elif a.begins_with("--zoom="):
			want_zoom = a.substr(7).to_float()
		elif a.begins_with("--tap="):
			var parts := a.substr(6).split(",")
			if parts.size() == 2:
				want_tap = Vector2(parts[0].to_float(), parts[1].to_float())
		elif a.begins_with("--tapmap="):
			var mparts := a.substr(9).split(",")
			if mparts.size() == 2:
				want_tapmap = Vector2(mparts[0].to_float(), mparts[1].to_float())
	if args.has("--ids"):
		map.show_ids = true
		map.queue_redraw()
	map.start_node = _start_node
	if want_search != "":
		_search.text = want_search
		_on_search_changed(want_search)
	if want_dest != "":
		var found := data.search(want_dest, 1)
		if found.size() > 0:
			_select_office(found[0], false)
			await get_tree().create_timer(0.35).timeout
			map.focus_points(map.route_pts, false)
			map.route_progress = 1.0
			map.queue_redraw()
	if want_zoom > 0.0:
		await get_tree().create_timer(0.3).timeout
		map.set_view(map.center, want_zoom)
		map.queue_redraw()
	if want_tap.x >= 0.0:
		await get_tree().create_timer(0.5).timeout
		map._emit_tap(want_tap)
		await get_tree().create_timer(0.5).timeout
	if want_tapmap.x >= 0.0:
		await get_tree().create_timer(0.5).timeout
		map._emit_tap(map.map_to_screen(want_tapmap))
		await get_tree().create_timer(0.6).timeout
	if args.has("--shot"):
		await get_tree().create_timer(1.2).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var path := "user://shot.png"
		img.save_png(path)
		print("SHOT: ", ProjectSettings.globalize_path(path))
		get_tree().quit()


# --------------------------------------------------------------------- ui ---

func _panel_style(bg: Color, radius: int, shadow: bool) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	s.set_border_width_all(2)
	s.border_color = C_LINE
	s.corner_detail = 12
	if shadow:
		s.shadow_color = Color(0, 0, 0, 0.35)
		s.shadow_size = 16
		s.shadow_offset = Vector2(0, 4)
	return s


func _build_ui() -> void:
	# map first so it sits at the bottom of the stack
	map = CampusMapView.new()
	map.name = "Map"
	map.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(map)

	# --- top card: title + search
	_top_stack = VBoxContainer.new()
	_top_stack.name = "TopStack"
	_top_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_stack.add_theme_constant_override("separation", 8)
	_top_stack.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_top_stack.offset_left = MARGIN
	_top_stack.offset_right = -MARGIN
	_top_stack.offset_top = MARGIN
	add_child(_top_stack)

	var card := PanelContainer.new()
	var card_style := _panel_style(C_BG, PANEL_RADIUS + 4, true)
	card_style.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", card_style)
	_top_stack.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	card.add_child(box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 10)
	box.add_child(title_row)

	var back := _map_tool(ICON_BACK, "", "Go back", _go_back)
	back.custom_minimum_size = Vector2(68, 68)
	title_row.add_child(back)

	# title + live dot, centred between the back button and the GPS pill
	var lead := Control.new()
	lead.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(lead)
	var title := _label("WAYNAVI", 30, Color.WHITE)
	title.add_theme_font_override("font", _jakarta(800))
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(title)
	title_row.add_child(_dot(C_ACCENT, 14))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_child(spacer)

	# --- GPS status pill (tap it to centre the map on the fix)
	_gps_pill = PanelContainer.new()
	_gps_pill.mouse_filter = Control.MOUSE_FILTER_PASS
	_gps_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gps_pill.tooltip_text = "Finding you..."
	_gps_pill.gui_input.connect(_on_gps_pill_input)
	var pill_style := _panel_style(C_CHIP, 99, false)
	pill_style.content_margin_left = 18
	pill_style.content_margin_right = 20
	pill_style.content_margin_top = 12
	pill_style.content_margin_bottom = 12
	_gps_pill.add_theme_stylebox_override("panel", pill_style)
	title_row.add_child(_gps_pill)
	var pill_row := HBoxContainer.new()
	pill_row.add_theme_constant_override("separation", 10)
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gps_pill.add_child(pill_row)
	_gps_dot = Panel.new()
	_gps_dot.custom_minimum_size = Vector2(12, 12)
	_gps_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gps_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_gps_dot)
	_gps_text = _label("Finding you...", 18, C_MUTED, true)
	pill_row.add_child(_gps_text)
	_update_gps_pill()

	_search = LineEdit.new()
	_search.placeholder_text = "Search building, room, or facility..."
	_search.clear_button_enabled = true
	_search.custom_minimum_size = Vector2(0, 72)
	_search.add_theme_font_override("font", _regular)
	_search.add_theme_font_size_override("font_size", 21)
	_search.add_theme_color_override("font_color", C_TEXT)
	_search.add_theme_color_override("font_placeholder_color", C_MUTED)
	_search.add_theme_color_override("caret_color", C_ACCENT)
	_search.add_theme_color_override("clear_button_color", C_MUTED)
	_search.add_theme_color_override("clear_button_color_pressed", C_ACCENT)
	var le_style := _panel_style(C_CHIP, 22, false)
	le_style.content_margin_left = 62  # room for the magnifier
	le_style.content_margin_right = 18
	le_style.content_margin_top = 12
	le_style.content_margin_bottom = 12
	_search.add_theme_stylebox_override("normal", le_style)
	var le_focus := le_style.duplicate() as StyleBoxFlat
	le_focus.border_color = C_ACCENT
	_search.add_theme_stylebox_override("focus", le_focus)
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(_on_search_submitted)
	box.add_child(_search)
	var glass := TextureRect.new()
	glass.texture = ICON_SEARCH
	glass.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glass.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glass.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
	glass.offset_left = 22
	glass.offset_right = 48
	glass.offset_top = -13
	glass.offset_bottom = 13
	_search.add_child(glass)

	# --- search results
	_results = PanelContainer.new()
	var res_style := _panel_style(C_SHEET, 16, true)
	res_style.content_margin_left = 6
	res_style.content_margin_right = 6
	res_style.content_margin_top = 6
	res_style.content_margin_bottom = 6
	_results.add_theme_stylebox_override("panel", res_style)
	_results.visible = false
	_top_stack.add_child(_results)
	_results_box = VBoxContainer.new()
	_results_box.add_theme_constant_override("separation", 2)
	_results.add_child(_results_box)

	# --- compass calibration prompt (dead reckoning steers by the compass)
	_calib_banner = PanelContainer.new()
	var cb_style := _panel_style(Color(0.35, 0.22, 0.02, 0.92), 14, true)
	cb_style.border_color = C_AMBER
	cb_style.content_margin_top = 8
	cb_style.content_margin_bottom = 8
	_calib_banner.add_theme_stylebox_override("panel", cb_style)
	_calib_banner.visible = false
	_top_stack.add_child(_calib_banner)
	_top_stack.resized.connect(_place_compass)
	var cb_row := HBoxContainer.new()
	cb_row.add_theme_constant_override("separation", 8)
	_calib_banner.add_child(cb_row)
	cb_row.add_child(_wrap_label(
		"Compass is not accurate. Move your phone in a figure-8 shape to fix it.", 12, C_TEXT))
	var cb_ok := _button("OK", false, func() -> void: _calib_banner.visible = false)
	cb_ok.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cb_row.add_child(cb_ok)

	# --- zoom controls, vertically centered on the right edge
	_zoom_col = VBoxContainer.new()
	_zoom_col.add_theme_constant_override("separation", 8)
	_zoom_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_col.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_zoom_col.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_zoom_col.grow_vertical = Control.GROW_DIRECTION_BOTH
	_zoom_col.offset_left = -MARGIN - 86
	_zoom_col.offset_right = -MARGIN
	_zoom_col.offset_top = 0
	_zoom_col.offset_bottom = 0
	add_child(_zoom_col)

	# Shown only while a hand pan / zoom has paused the heading-up view; tapping
	# it turns the map back to the walking direction and follows again.
	_recenter_btn = _map_tool(ICON_FOLLOW, "Follow", "Turn the map to face where you are going", func() -> void:
		map.start_follow()
		_sync_recenter())
	_recenter_btn.visible = false
	_zoom_col.add_child(_recenter_btn)
	# evacuation areas stay hidden until this is pressed
	_evac_btn = _map_tool(ICON_SAFETY, "Evacuation area", "Evacuation areas", _toggle_evac)
	_evac_btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_evac_btn.add_theme_font_size_override("font_size", 13)
	_zoom_col.add_child(_evac_btn)
	_zoom_col.add_child(_map_tool(ICON_PIN, "Find Me", "Show where I am", _locate))
	# zoom in / out share one tile, split by a thin gap
	var zoom_pair := VBoxContainer.new()
	zoom_pair.add_theme_constant_override("separation", 2)
	zoom_pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_col.add_child(zoom_pair)
	var zin := _map_tool(ICON_PLUS, "", "Zoom in", func(): map.zoom_by(1.35, map.size * 0.5))
	var zout := _map_tool(ICON_MINUS, "", "Zoom out", func(): map.zoom_by(1.0 / 1.35, map.size * 0.5))
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var top := zin.get_theme_stylebox(state) as StyleBoxFlat
		top.corner_radius_bottom_left = 0
		top.corner_radius_bottom_right = 0
		var bottom := zout.get_theme_stylebox(state) as StyleBoxFlat
		bottom.corner_radius_top_left = 0
		bottom.corner_radius_top_right = 0
	zoom_pair.add_child(zin)
	zoom_pair.add_child(zout)
	# an overview: stop following (the "Follow" button resumes it), or the follow
	# camera would drag the view straight back to the walker
	_zoom_col.add_child(_map_tool(ICON_EXPAND, "Overview", "Show the whole campus", func():
		map.follow = false
		map.pause_auto_rotate()
		map.fit_campus(true)))

	# --- compass, top left under the search card
	_compass_wrap = PanelContainer.new()
	_compass_wrap.name = "Compass"
	var compass_style := _panel_style(C_BG, PANEL_RADIUS, true)
	compass_style.set_content_margin_all(12)
	_compass_wrap.add_theme_stylebox_override("panel", compass_style)
	_compass_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	_compass_wrap.tooltip_text = "Compass - tap to show where you are"
	_compass_wrap.gui_input.connect(_on_compass_input)
	_compass_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_child(_compass_wrap)

	var compass_box := VBoxContainer.new()
	compass_box.add_theme_constant_override("separation", 1)
	compass_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_wrap.add_child(compass_box)

	_compass_dial = CompassScript.new()
	_compass_dial.custom_minimum_size = Vector2(116, 116)
	_compass_dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_compass_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_dial.font = _bold
	_compass_dial.pressed.connect(_locate)  # the dial swallows clicks, so wire it
	compass_box.add_child(_compass_dial)

	_compass_head = _label("--", 22, Color.WHITE, true)
	_compass_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_head.custom_minimum_size = Vector2(120, 0)
	_compass_head.clip_text = true
	compass_box.add_child(_compass_head)

	_compass_cap = _label(" ", 16, C_MUTED)
	_compass_cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_cap.custom_minimum_size = Vector2(120, 0)
	_compass_cap.clip_text = true
	compass_box.add_child(_compass_cap)

	# --- bottom sheet
	_sheet_wrap = VBoxContainer.new()
	_sheet_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_sheet_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_sheet_wrap.offset_left = MARGIN
	_sheet_wrap.offset_right = -MARGIN
	_sheet_wrap.offset_bottom = -MARGIN
	add_child(_sheet_wrap)

	# Imagery credit: the first row of the sheet, so it sits in the bottom-right
	# corner just under the map edge and neither the sheet's own growth nor the
	# floating toast can cover it.
	_credit = _label(str(data.attribution), 11, Color(1, 1, 1, 0.62))
	_credit.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_credit.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# The credit names the source of the *picture*; the plain vector diagram
	# owes nobody anything.
	_credit.visible = _credit.text != "" \
		and map != null and map.base_mode == CampusMapView.BaseMode.HYBRID

	_sheet = PanelContainer.new()
	var sheet_style := _panel_style(C_SHEET, SHEET_RADIUS, true)
	sheet_style.content_margin_left = 26
	sheet_style.content_margin_right = 26
	sheet_style.content_margin_top = 10
	sheet_style.content_margin_bottom = 20
	_sheet.add_theme_stylebox_override("panel", sheet_style)
	_sheet_wrap.add_child(_sheet)
	# The sheet rebuilds `_sheet_box` on every state change, so the credit lives
	# in a header row beside it rather than inside it.
	var sheet_root := VBoxContainer.new()
	sheet_root.add_theme_constant_override("separation", 6)
	_sheet.add_child(sheet_root)
	# grab handle: tap to minimize / maximize the directions
	var handle := Button.new()
	handle.flat = true
	handle.focus_mode = Control.FOCUS_NONE
	handle.custom_minimum_size = Vector2(0, 28)
	handle.tooltip_text = "Show more or less of the directions"
	handle.pressed.connect(_toggle_sheet_min)
	sheet_root.add_child(handle)
	var bar := Panel.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_style := StyleBoxFlat.new()
	bar_style.bg_color = Color("475569")
	bar_style.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("panel", bar_style)
	bar.set_anchors_preset(Control.PRESET_CENTER)
	bar.offset_left = -34
	bar.offset_right = 34
	bar.offset_top = -3.5
	bar.offset_bottom = 3.5
	handle.add_child(bar)
	sheet_root.add_child(_credit)
	_sheet_box = VBoxContainer.new()
	_sheet_box.add_theme_constant_override("separation", 16)
	sheet_root.add_child(_sheet_box)

	# --- toast (floating pill above the sheet)
	var toast_wrap := PanelContainer.new()
	var ts := StyleBoxFlat.new()
	ts.bg_color = Color(0.11, 0.14, 0.19, 0.94)
	ts.set_corner_radius_all(14)
	ts.content_margin_left = 16
	ts.content_margin_right = 16
	ts.content_margin_top = 9
	ts.content_margin_bottom = 9
	toast_wrap.add_theme_stylebox_override("panel", ts)
	toast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_wrap.grow_horizontal = Control.GROW_DIRECTION_BOTH
	toast_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	toast_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	toast_wrap.offset_left = 40
	toast_wrap.offset_right = -40
	toast_wrap.offset_bottom = -150
	toast_wrap.modulate.a = 0.0
	add_child(toast_wrap)

	_toast = _label("", 18, Color.WHITE)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_wrap.add_child(_toast)


func _label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_override("font", _bold if bold else _regular)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Small round status dot.
func _dot(color: Color, diameter: int) -> Panel:
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(diameter, diameter)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(diameter)
	dot.add_theme_stylebox_override("panel", s)
	return dot


## Square map control: an icon with an optional caption under it.
func _map_tool(icon: Texture2D, caption: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.icon = icon
	b.text = caption
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(86, 80 if caption != "" else 66)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if caption != "" else VERTICAL_ALIGNMENT_CENTER
	b.add_theme_constant_override("icon_max_width", 30)
	b.add_theme_constant_override("h_separation", 4)
	b.add_theme_font_size_override("font_size", 16)
	_apply_glass_button(b, 22, 0, false)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var s := b.get_theme_stylebox(state) as StyleBoxFlat
		s.bg_color = Color(C_BG, 0.92) if state == "normal" else s.bg_color
		s.set_content_margin_all(8)
	b.pressed.connect(cb)
	return b


## A label that wraps onto more lines instead of widening its container. In the
## bottom sheet every free-text line uses this: a long building name or step
## used to push the card wider than the screen, so rows ran into each other.
func _wrap_label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var l := _label(text, font_size, color, bold)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.custom_minimum_size = Vector2(1, 0)
	return l


func _round_button(glyph: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = glyph
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(60, 60)
	b.add_theme_font_size_override("font_size", 20)
	_apply_glass_button(b, 18, 0, false)
	b.pressed.connect(cb)
	return b


func _button(text: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 56)
	b.add_theme_font_size_override("font_size", 18)
	_apply_glass_button(b, 18, 22, primary)
	b.pressed.connect(cb)
	return b


## WayQuest button look: slate tile, or solid green with dark text for the
## primary action. Every state gets its own box so callers can tweak one.
func _apply_glass_button(b: Button, radius: int, pad_x: int, primary: bool) -> void:
	var ink := Color("052e16") if primary else C_TEXT
	for state in ["font_color", "font_hover_color", "font_pressed_color",
			"font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(state, ink)
	b.add_theme_color_override("font_disabled_color", Color(ink, 0.5))
	b.add_theme_font_override("font", _bold)
	var s := StyleBoxFlat.new()
	s.bg_color = C_ACCENT_FILL if primary else C_CHIP
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.set_border_width_all(2)
	s.border_color = C_ACCENT_FILL if primary else C_BTN_BORDER
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = 10 if pad_x > 0 else -1
	s.content_margin_bottom = 10 if pad_x > 0 else -1
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = C_ACCENT if primary else C_BTN_HOVER
	hover.border_color = C_ACCENT if primary else C_BTN_HOVER_BORDER
	var press := s.duplicate() as StyleBoxFlat
	press.bg_color = Color("16a34a") if primary else C_BTN_PRESSED
	press.border_color = C_ACCENT
	var disabled := s.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(s.bg_color, 0.45)
	disabled.border_color = Color(s.border_color, 0.45)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", press)
	b.add_theme_stylebox_override("hover_pressed", press.duplicate())
	b.add_theme_stylebox_override("disabled", disabled)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# --------------------------------------------------------------- searching --

func _on_search_changed(text: String) -> void:
	_clear(_results_box)
	var matches := data.search(text, 7)
	if matches.is_empty():
		_results.visible = false
		_sync_compass_visibility()
		return
	for o in matches:
		_results_box.add_child(_result_row(o))
	_results.visible = true
	_sync_compass_visibility()

func _on_search_submitted(text: String) -> void:
	var matches := data.search(text, 1)
	if matches.size() > 0:
		_on_result_pressed(matches[0])


func _result_row(office: Dictionary) -> Button:
	var row := Button.new()
	row.focus_mode = Control.FOCUS_NONE
	row.custom_minimum_size = Vector2(0, 72)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.set_corner_radius_all(16)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	row.add_theme_stylebox_override("normal", s)
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = Color(C_ACCENT, 0.12)
	row.add_theme_stylebox_override("hover", hover)
	row.add_theme_stylebox_override("pressed", hover)
	row.pressed.connect(_on_result_pressed.bind(office))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 14)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hb.offset_left = 14
	hb.offset_right = -14
	row.add_child(hb)

	hb.add_child(_dot(C_AMBER if str(office["node"]) == _dest.get("node", "") else Color("64748b"), 10))

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(info)
	info.add_child(_label(str(office["name"]), 20, C_TEXT, true))
	var d := _distance_from_start(str(office["node"]))
	info.add_child(_label(d, 16, C_MUTED))

	var arrow := _label("›", 28, C_MUTED)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(arrow)
	return row


func _distance_from_start(node_id: String) -> String:
	if _gps_ok and not _on_campus:
		return "you are not on campus"
	if not data.can_walk_between(_start_node, node_id):
		return "no walking path from where you are"
	var ids := data.shortest_path(_start_node, node_id)
	if ids.is_empty():
		return "no walking path"
	var length := data.path_length(ids) + _start_offset
	return "%s walk | %s" % [
		CampusData.format_distance(length), CampusData.format_time(length)]


func _on_result_pressed(office: Dictionary) -> void:
	var q := _search.text.strip_edges()
	_select_office(office, true)
	if q != "" and office.get("info") is Dictionary:
		var hit := CampusData.find_room_floor(office["info"], q)
		if not hit.is_empty():
			set_target_room(str(hit["room"]))
	_search.text = ""
	_results.visible = false
	_sync_compass_visibility()
	_search.release_focus()


func set_target_room(room_name: String) -> void:
	_target_room = room_name.strip_edges()
	_refresh_sheet()


# --------------------------------------------------------------- selection --

func _select_office(office: Dictionary, animate: bool = true) -> void:
	_dest = office
	_target_room = ""
	# a new destination starts the walk over: no door, arrival or step carried on
	_door_pick.reset()
	_arrived = false
	_arrive_streak = 0
	_route_arc_m = 0.0
	_step_index = 0
	_off_m = 0.0
	_off_streak = 0
	_snapped = false
	_dest_poly = PackedVector2Array()
	if office.has("poly") and (office["poly"] as PackedVector2Array).size() >= 3:
		_dest_poly = office["poly"]  # an evacuation area: walking into it is arriving
	elif office.has("pos"):
		_dest_poly = data.footprint_at(office["pos"] as Vector2)
	_compute_route(office, animate)
	_update_snap()
	_refresh_sheet()


func _on_poi_tapped(office: Dictionary) -> void:
	_select_office(office, true)


## Tapping a footprint walks to it when the database lists it.
func _on_building_tapped(b: Dictionary) -> void:
	if str(b.get("label", "")) == "":
		_toast_msg("This building is not in WayFinder yet")
		return
	for o in data.offices:
		if o["pos"] == b["center"]:
			_select_office(o, true)
			return
	var node := data.nearest_node(b["center"], 60.0)
	if node == "":
		_toast_msg("There is no path to " + str(b.get("label", "that building")))
		return
	var dest := {
		"id": str(b.get("sid", "")),
		"name": str(b.get("label", "")),
		"node": node,
		"pos": b["center"],
		"type": "building",
		"alt": [],
	}
	_select_office(dest, true)


## A tap on empty map just closes the search dropdown: your position comes from
## the GPS service, not from tapping the map.
func _on_map_tapped(_map_pos: Vector2) -> void:
	if _results.visible:
		_results.visible = false
		_sync_compass_visibility()
		_search.release_focus()


func _compute_route(office: Dictionary, animate: bool) -> void:
	_route_ids = []
	_route_total = 0.0
	_unmapped_leg = 0.0
	_steps = []
	_start_offset = 0.0
	_walkway_tail_m = 0.0
	_route_start = Vector2.ZERO
	_goal_node = _resolve_door(office)

	# Off campus (or still waiting for a fix) the destination is marked but no
	# walkway route can start, so say that instead of inventing one.
	if not _gps_ok or not _on_campus:
		_show_destination_only(_goal_node)
		return

	# Start where the walker actually stands, projected onto the nearest walkway,
	# instead of at a vertex up to 90 m away: the first instruction then
	# describes the first real step. On the walkway the magnet holds, so a
	# shorter start on the parallel walkway cannot send the walker across.
	var route := data.route_from(_gps_free_px, _goal_node, _magnet.key)
	if _route_missing(route):
		# The door itself may be off the network: walk as far as the graph goes
		# and mark the rest as an unmapped stretch.
		var alt := data.nearest_reachable(_goal_node, _start_node)
		if alt != "" and alt != _goal_node:
			var alt_route := data.route_from(_gps_free_px, alt, _magnet.key)
			if not _route_missing(alt_route):
				route = alt_route
				_unmapped_leg = (data.nodes[alt]["pos"] as Vector2).distance_to(
					data.nodes[_goal_node]["pos"]) * data.metres_per_pixel()
	if _route_missing(route):
		_show_destination_only(_goal_node)
		return

	_route_ids = route["ids"]
	_route_start_edge = str(route.get("edge", ""))
	_start_node = str(route["start_node"])
	_route_start = route["start"]
	_start_offset = float(route["connector_m"])
	_walkway_tail_m = _route_start.distance_to(
		data.nodes[_start_node]["pos"] as Vector2) * data.metres_per_pixel()
	_route_total = float(route["total_m"]) + _unmapped_leg

	# Track edge IDs for route inertia
	_current_route_edge_ids.clear()
	for i in range(_route_ids.size() - 1):
		var a := str(_route_ids[i])
		var b := str(_route_ids[i + 1])
		var key := a + "->" + b if a < b else b + "->" + a
		_current_route_edge_ids[key] = true
	_last_reroute_ms = Time.get_ticks_msec()

	var pts := PackedVector2Array([_gps_free_px, _route_start])
	pts.append_array(data.path_points(_route_ids))
	# coincident points draw as a cap or a doubled line, so drop them first
	pts = Guide.dedupe(pts, 0.6)
	# Walkways digitised against a wall would draw the route along (or over)
	# the building edge: centre the line in the walkway, clear of the walls.
	# The destination's own footprint is exempt - the door stub must reach it.
	var door_poly := _dest_poly
	if door_poly.is_empty() and data.nodes.has(_goal_node):
		door_poly = data.footprint_at(data.nodes[_goal_node]["pos"] as Vector2)
	_route_pts = Guide.dedupe(data.centre_route(pts, door_poly), 0.6)
	_steps = _build_steps(_route_ids, _goal_node)
	# The line starts where the walker stands, so a fresh route starts at its
	# first step: keeping the old arc/index would pick a later step of a list
	# that was just rebuilt for a shorter walk.
	_route_arc_m = 0.0
	_spoken_step = -1
	_warned_step = -1
	_step_index = Guide.step_index(_steps, 0.0, 0)
	# debug builds: logcat carries the route so a walk can be checked by eye and log
	if OS.is_debug_build():
		print("[route] %s -> %s: %d nodes, %.0f m (connector %.1f m), %d steps" % [
			_start_node, _goal_node, _route_ids.size(), _route_total,
			_start_offset, _steps.size()])
		for i in _steps.size():
			print("   step %d @%.0f m: %s" % [i + 1, float(_steps[i]["at_m"]),
				str(_steps[i]["text"])])

	if map == null:
		return
	map.route_ids = _route_ids
	map.route_color = CampusMapView.C_ROUTE
	map.route_pts = _route_pts
	map.route_passed = 0.0
	map.route_connector = _start_offset > 0.5
	map.route_unmapped_leg = _unmapped_leg > 0.01
	map.start_node = _start_node
	map.dest_node = _goal_node
	map.highlight_node = _goal_node
	map.dest_text = str(_dest.get("name", ""))
	map.queue_redraw()

	_announce()
	if animate:
		# a new destination opens with the full directions panel
		_sheet_min = false
		_sheet_user_until_ms = 0
		_nav_since_ms = -1
		map.route_progress = 0.0
		if _reveal_tween != null and _reveal_tween.is_valid():
			_reveal_tween.kill()
		_reveal_tween = create_tween()
		_reveal_tween.tween_method(_set_route_progress, 0.0, 1.0, 0.65)
		# a short look at the whole route, then the heading-up walking view
		_reveal_tween.tween_interval(1.6)
		_reveal_tween.tween_callback(func() -> void:
			if _navigating():
				map.start_follow())
		map.follow = false
		# pad_y keeps the route between the search card and the bottom sheet
		map.focus_points(_route_pts, true, 90.0, 110.0, 240.0)
	else:
		map.route_progress = 1.0
		map.queue_redraw()


static func _route_missing(route: Dictionary) -> bool:
	return route.is_empty() or (route.get("ids", []) as Array).is_empty()


## Shows the pin without a line: no fix yet, off campus, or nothing mapped to
## the destination.
func _show_destination_only(target: String) -> void:
	_route_ids = []
	_route_pts = PackedVector2Array()
	_steps = []
	_route_total = 0.0
	if map == null:
		return
	map.route_ids = []
	map.route_pts = PackedVector2Array()
	map.route_connector = false
	map.route_unmapped_leg = false
	map.route_progress = 1.0
	map.route_passed = 0.0
	map.dest_node = target
	map.highlight_node = target
	map.dest_text = str(_dest.get("name", ""))
	map.queue_redraw()


## The door a building is walked to. The choice is sticky (DoorPick) so passing
## a four-door building does not make the route jump entrance three times.
func _open_building_interior_node(office: Dictionary) -> String:
	if data == null or not office.has("pos"):
		return ""
	var pos: Vector2 = office["pos"]
	var open_b: Dictionary = {}
	for b in data.buildings:
		var pts: PackedVector2Array = b["pts"]
		if pts.size() >= 3 and (b["center"] == pos or Geometry2D.is_point_in_polygon(pos, pts)):
			var surface := str(b.get("surface", "solid"))
			if surface == "open" or surface == "covered_open":
				open_b = b
			break
	if open_b.is_empty():
		return ""
	var bpts: PackedVector2Array = open_b["pts"]
	var center: Vector2 = open_b["center"]
	var best := ""
	var best_d2 := INF
	for nid in data.nodes:
		var np: Vector2 = data.nodes[nid]["pos"]
		if not Geometry2D.is_point_in_polygon(np, bpts):
			continue
		var d2 := np.distance_squared_to(center)
		if d2 < best_d2:
			best_d2 = d2
			best = str(nid)
	return best


func _resolve_door(office: Dictionary) -> String:
	var interior := _open_building_interior_node(office)
	if interior != "":
		return interior
	var ents: Array = office.get("entrances", [])
	if ents.is_empty():
		return str(office["node"])
	var from := _gps_px
	if not _gps_ok or not _on_campus:
		var anchor := _start_node if _start_node != "" else data.default_start_node()
		if anchor != "" and data.nodes.has(anchor):
			from = data.nodes[anchor]["pos"] as Vector2
	var best := ""
	var best_len := INF
	var lens := {}
	for d in ents:
		var door := str(d)
		var r := data.route_from(from, door)
		var length := float(r.get("total_m", INF))
		lens[door] = length
		if length < best_len:
			best_len = length
			best = door
	if best == "":
		return data.nearest_entrance(_start_node, ents)
	var current := str(_door_pick.door)
	if current != "" and not lens.has(current):
		_door_pick.reset()  # the registry changed under us
		current = ""
	var cur_len := float(lens.get(current, best_len))
	return _door_pick.update(best, best_len, cur_len)


func _set_route_progress(v: float) -> void:
	if map != null:
		map.route_progress = v
		map.queue_redraw()


func _build_steps(ids: Array, target: String) -> Array:
	var steps: Array = []
	if ids.size() < 2:
		return steps
	steps.append({"kind": "start", "text": "Start from your location", "dist": 0.0, "idx": 0})
	if _start_offset > 4.0:
		steps.append({
			"kind": "walk", "text": "Walk to the nearest path",
			"dist": _start_offset, "idx": 0,
		})

	# Group segments into legs: while the next segment's bearing stays within 40
	# degrees of the running (length weighted) heading of the current leg, keep
	# extending it. Short wiggles barely move the average, real corners split.
	var pos: Array[Vector2] = []
	for id in ids:
		pos.append(data.nodes[str(id)]["pos"] as Vector2)
	var seg: Array[float] = []
	for i in range(1, ids.size()):
		seg.append(data.segment_length(str(ids[i - 1]), str(ids[i])))

	var legs: Array = []
	var acc := Vector2.ZERO
	var leg_len := 0.0
	var leg_heading := 0.0
	for i in seg.size():
		var dir := (pos[i + 1] - pos[i]).normalized()
		var b := _bearing(pos[i], pos[i + 1])
		if leg_len <= 0.0:
			acc = dir * seg[i]
			leg_len = seg[i]
			leg_heading = b
		elif absf(wrapf(b - leg_heading, -180.0, 180.0)) > 40.0:
			legs.append({"heading": leg_heading, "dist": leg_len, "idx": i})
			acc = dir * seg[i]
			leg_len = seg[i]
			leg_heading = b
		else:
			acc += dir * seg[i]
			leg_len += seg[i]
			leg_heading = rad_to_deg(atan2(acc.x, -acc.y))
	legs.append({"heading": leg_heading, "dist": leg_len, "idx": seg.size()})
	# the walk from the projection to the first vertex is part of the first leg
	if not legs.is_empty():
		legs[0]["dist"] = float(legs[0]["dist"]) + _walkway_tail_m
	legs = Guide.simplify_legs(legs)

	var prev_heading := NAN
	for gi in legs.size():
		var g: Dictionary = legs[gi]
		var heading := float(g["heading"])
		var text := ""
		if gi == 0:
			text = "Walk along the path"
		else:
			var turn := wrapf(heading - prev_heading, -180.0, 180.0)
			if absf(turn) >= 40.0:
				text = "Turn right" if turn > 0.0 else "Turn left"
			else:
				text = "Keep going"
		prev_heading = heading
		steps.append({
			"kind": "walk", "text": text,
			"dist": float(g["dist"]), "idx": int(g["idx"]),
		})

	if _unmapped_leg > 0.01:
		steps.append({
			"kind": "walk", "text": "Walk to the entrance",
			"dist": _unmapped_leg, "idx": ids.size() - 1,
		})
	steps.append({
		"kind": "arrive", "text": "Arrive at " + _dest_label(target),
		"dist": 0.0, "idx": ids.size() - 1,
	})
	# Distance along the route at which each step begins, so the current step can
	# follow the walker instead of the card listing the whole plan forever.
	var arc := 0.0
	for st in steps:
		st["at_m"] = arc
		arc += float(st["dist"])
	return steps


## Destination name: the chosen office when there is one, else the node's name.
func _dest_label(node_id: String) -> String:
	var nm := str(_dest.get("name", ""))
	if nm != "":
		return nm
	return _node_name(node_id)


## Human name for a node; bare waypoints fall back to "your location".
func _node_name(node_id: String) -> String:
	var nm := data.label_for_node(node_id)
	if nm != "":
		return nm
	return "your location"


func _bearing(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(atan2(b.x - a.x, -(b.y - a.y)))

# ------------------------------------------------------------------- sheet --

func _refresh_sheet() -> void:
	if _sheet_box == null:
		return
	_clear(_sheet_box)
	_sheet_scroll = null
	_sheet_body = null
	_current_step_row = null
	_update_compass()
	_sheet_sig = _sheet_signature()
	if not _dest.is_empty():
		_build_route_sheet()
	else:
		_build_idle_sheet()
	_queue_sheet_fit()


func _queue_sheet_fit() -> void:
	if _sheet_fit_queued or _sheet_wrap == null:
		return
	_sheet_fit_queued = true
	_fit_sheet.call_deferred()


## Caps the bottom sheet at SHEET_MAX_FRAC of the screen. The header (name,
## distance) and the buttons stay put; only the middle - the route steps and
## building details - scrolls, so nothing is pushed off screen or drawn on top
## of something else however long the instructions get. Also keeps the toast
## floating just above the sheet instead of over its text.
func _fit_sheet() -> void:
	_sheet_fit_queued = false
	# This runs deferred; the player may have left the screen before it fired, in
	# which case the tree (and the sheet) are already gone.
	if not is_inside_tree():
		return
	var sc := _sheet_scroll
	var body := _sheet_body
	if sc != null and body != null:
		# wrapped labels only know their height once they have a width
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(sc) or not is_instance_valid(body) \
				or sc != _sheet_scroll:
			return
		var content_h := body.get_combined_minimum_size().y
		var rest_h := _sheet_wrap.get_combined_minimum_size().y - sc.get_combined_minimum_size().y
		var max_h := size.y * SHEET_MAX_FRAC - rest_h
		var h := minf(content_h, maxf(max_h, SHEET_MIN_BODY_PX))
		sc.custom_minimum_size = Vector2(0.0, h)
		sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO if content_h > h + 0.5 \
			else ScrollContainer.SCROLL_MODE_DISABLED
		_place_toast(rest_h + h)
		var row := _current_step_row
		if row != null and content_h > h + 0.5:
			await get_tree().process_frame
			if is_inside_tree() and is_instance_valid(sc) and is_instance_valid(row) \
					and sc == _sheet_scroll:
				sc.ensure_control_visible(row)
		return
	await get_tree().process_frame
	if not is_inside_tree() or _sheet_wrap == null:
		return
	_place_toast(_sheet_wrap.get_combined_minimum_size().y)


## Floats the toast a little above the sheet in portrait (it used to sit at a
## fixed height, on top of the sheet's text once the sheet grew).
func _place_toast(sheet_h: float) -> void:
	if map != null:
		map.follow_inset_bottom = sheet_h + MARGIN + _bottom_inset() if Global.is_portrait else 0.0
	if _toast == null or _sheet_wrap == null:
		return
	var toast_wrap := _toast.get_parent() as Control
	if toast_wrap == null or not Global.is_portrait:
		return
	var th := maxf(toast_wrap.get_combined_minimum_size().y, 44.0)
	var bottom := -(sheet_h + MARGIN + _bottom_inset() + 12.0)
	toast_wrap.anchor_top = 1.0
	toast_wrap.anchor_bottom = 1.0
	toast_wrap.offset_bottom = bottom
	toast_wrap.offset_top = bottom - th


## Rebuilds the card only when the text it shows has actually changed: the GPS
## service delivers a fix every second and the old code rebuilt (and scrolled
## back to the top) on every one of them.
func _refresh_sheet_if_changed() -> void:
	if _sheet_signature() == _sheet_sig:
		return
	_refresh_sheet()


func _toggle_sheet_min() -> void:
	_sheet_min = not _sheet_min
	_sheet_user_until_ms = Time.get_ticks_msec() + SHEET_USER_HOLD_MS
	_refresh_sheet()


## While walking a route the panel shrinks to the next few steps after
## AUTO_MIN_MS, and opens again as the next turn comes within TURN_NEAR_M.
func _tick_sheet_auto() -> void:
	if not _navigating():
		_nav_since_ms = -1
		return
	var now := Time.get_ticks_msec()
	if _nav_since_ms < 0:
		_nav_since_ms = now
	var near := _to_next_step_m() <= TURN_NEAR_M
	if near:
		_near_turn_ms = now
	if now < _sheet_user_until_ms:
		return
	var want_min := not near and now - maxi(_nav_since_ms, _near_turn_ms) > AUTO_MIN_MS
	if want_min != _sheet_min:
		_sheet_min = want_min
		_refresh_sheet()


## Metres from the walker to where the next step begins (INF on the last one).
## Steps at or behind the walker (the zero-length "start") do not count.
func _to_next_step_m() -> float:
	for i in range(_step_index + 1, _steps.size()):
		var d := float(_steps[i]["at_m"]) - _route_arc_m
		if d > 0.5:
			return d
	return INF


func _toggle_voice() -> void:
	_voice.set_enabled(not _voice.enabled)
	_toast_msg("Voice directions on" if _voice.enabled else "Voice directions off")
	_refresh_sheet()


## Speaker glyph for the mute button: sound waves when on, a red cross when muted.
func _draw_speaker(c: Control) -> void:
	var m := c.size * 0.5 + Vector2(-2, 0)
	c.draw_colored_polygon(PackedVector2Array([
		m + Vector2(-8, -3), m + Vector2(-4, -3), m + Vector2(1, -8),
		m + Vector2(1, 8), m + Vector2(-4, 3), m + Vector2(-8, 3)]), C_TEXT)
	if _voice.enabled:
		c.draw_arc(m + Vector2(2, 0), 5.0, -0.9, 0.9, 8, C_TEXT, 1.6, true)
		c.draw_arc(m + Vector2(2, 0), 9.0, -0.9, 0.9, 10, C_TEXT, 1.6, true)
	else:
		c.draw_line(m + Vector2(4, -4), m + Vector2(11, 4), C_BAD, 2.0, true)
		c.draw_line(m + Vector2(4, 4), m + Vector2(11, -4), C_BAD, 2.0, true)


## Announces the upcoming turn/step ahead ("After 25 meters, turn right")
## and gives a close-range reminder within VOICE_PREWARN_M ("After 7 meters, turn right"),
## so the walker is always warned before a turn rather than after reaching it.
func _announce() -> void:
	if _voice == null or not _navigating() or _steps.is_empty():
		return
	if _off_m > Guide.REROUTE_OFF_M:
		return  # off the line the steps are wrong; the reroute speaks next
	if _step_index > _spoken_step:
		var i := _step_index
		# the start marker has nothing to say: advance to the first real step
		if str(_steps[i]["kind"]) == "start" and i + 1 < _steps.size():
			i += 1
		_spoken_step = i
		var nxt := i + 1
		if nxt < _steps.size():
			var leg := float(_steps[nxt]["at_m"]) - _route_arc_m
			if leg >= 3.0:
				var next_text := str(_steps[nxt]["text"])
				_voice.say("After %s, %s" % [_spoken_distance(leg), next_text.left(1).to_lower() + next_text.substr(1)])
				_warned_step = nxt if leg <= VOICE_PREWARN_M else maxi(_warned_step, i)
			else:
				_warned_step = maxi(_warned_step, i)
		else:
			_warned_step = maxi(_warned_step, i)
	var to_next := _to_next_step_m()
	var nxt := _step_index + 1
	if nxt < _steps.size() and _warned_step < nxt and to_next <= VOICE_PREWARN_M \
			and to_next >= 3.0:
		_warned_step = nxt
		var t := str(_steps[nxt]["text"])
		_voice.say("After %s, %s" % [_spoken_distance(to_next), t.left(1).to_lower() + t.substr(1)])


static func _spoken_distance(m: float) -> String:
	var r := maxi(int(round(m)), 1)
	return "%d meter%s" % [r, "" if r == 1 else "s"]


func _sync_recenter() -> void:
	if _recenter_btn != null and map != null:
		_recenter_btn.visible = map.auto_rotate_paused and map.heading_up


## Everything the card's wording depends on.
func _sheet_signature() -> String:
	if _dest.is_empty():
		return "idle|%s|%d|%s|%s" % [str(_gps_ok), int(_start_offset / 10.0),
			str(_gps_fix.get("source", "")), _location_name()]
	return "route|%s|%s|%d|%s|%s|%d|%d|%s|%s" % [
		str(_dest.get("name", "")), _target_room, _step_index, str(_arrived), str(_gps_ok),
		int(_remaining_m() / 10.0), int(_route_total / 10.0), str(_sheet_min),
		str(_voice != null and _voice.enabled)]


## Distance still to walk, from the route length and the metres covered.
func _remaining_m() -> float:
	return maxf(_route_total - _route_arc_m, 0.0)


func _build_idle_sheet() -> void:
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 14)
	_sheet_box.add_child(head)
	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 8)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 12)
	titles.add_child(title_row)
	var title := _label("Where to?", 30, Color.WHITE)
	title.add_theme_font_override("font", _jakarta(800))
	title_row.add_child(title)
	# only a real position is "live"; the demo spot is not
	if _gps_ok and str(_gps_fix.get("source", "")) != GpsScript.SOURCE_DEMO:
		var badge := PanelContainer.new()
		badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var bs := StyleBoxFlat.new()
		bs.bg_color = Color("14532d", 0.4)
		bs.border_color = Color(C_ACCENT, 0.4)
		bs.set_border_width_all(2)
		bs.set_corner_radius_all(6)
		bs.content_margin_left = 10
		bs.content_margin_right = 10
		bs.content_margin_top = 4
		bs.content_margin_bottom = 4
		badge.add_theme_stylebox_override("panel", bs)
		badge.add_child(_label("LIVE MAP", 16, C_ACCENT, true))
		title_row.add_child(badge)

	# where the app currently thinks you are
	var loc := HBoxContainer.new()
	loc.add_theme_constant_override("separation", 10)
	titles.add_child(loc)
	loc.add_child(_dot(C_ACCENT if _gps_ok else C_MUTED, 12))
	var place := _location_name() if _gps_ok else "Finding your location..."
	var place_label := _label(place, 19, C_TEXT, true)
	place_label.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	loc.add_child(place_label)
	if _gps_ok:
		var rest := _gps_detail().trim_prefix(place).trim_prefix(" | ").replace(" | ", "  •  ")
		loc.add_child(_wrap_label(rest, 17, C_MUTED))

	# with nothing picked yet, the route starts from the search box
	var find := _button("Find Route", false, func() -> void:
		_search.grab_focus()
		_toast_msg("Search or tap a building to get a route"))
	find.icon = ICON_SEND
	find.add_theme_constant_override("icon_max_width", 26)
	find.add_theme_constant_override("h_separation", 10)
	find.custom_minimum_size = Vector2(0, 68)
	find.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		find.add_theme_color_override(state, C_ACCENT)
	(find.get_theme_stylebox("normal") as StyleBoxFlat).border_color = Color(C_ACCENT, 0.45)
	head.add_child(find)

	# quick destinations, one swipeable row
	var chip_scroll := ScrollContainer.new()
	chip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	chip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_sheet_box.add_child(chip_scroll)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	chip_scroll.add_child(chips)
	var wanted := ["Main Entrance", "Canteen", "Science Building", "Social Hall", "Field", "Administration Office"]
	var picked: Array = []
	var seen := {}
	for q in wanted:
		if picked.size() >= 6:
			break
		for o in data.search(q, 3):
			var id := str(o["id"])
			if seen.has(id):
				continue
			if not str(o["name"]).to_lower().contains(q.to_lower()):
				continue
			seen[id] = true
			picked.append(o)
			break
	if picked.size() < 6:
		for o in data.offices:
			if picked.size() >= 6:
				break
			if seen.has(str(o["id"])):
				continue
			seen[str(o["id"])] = true
			picked.append(o)
	for o in picked:
		var b := _button(str(o["name"]), false, _select_office.bind(o, true))
		b.name = "chip"
		b.custom_minimum_size.y = 64
		b.add_theme_font_override("font", _jakarta(600))
		b.add_theme_font_size_override("font_size", 19)
		# a very long name is shortened instead of making one huge chip (the text
		# width is unknown until the chip is in the tree, so go by length)
		if str(o["name"]).length() > 22:
			b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			b.clip_text = true
			b.custom_minimum_size.x = 300.0
		b.tooltip_text = str(o["name"])
		chips.add_child(b)

	# footer: build version
	var rule := ColorRect.new()
	rule.color = C_CHIP
	rule.custom_minimum_size = Vector2(0, 2)
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sheet_box.add_child(rule)
	var foot := HBoxContainer.new()
	_sheet_box.add_child(foot)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foot.add_child(gap)
	var ver := _label("v0.5  •  Campus Beta", 16, Color("64748b"))
	ver.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	foot.add_child(ver)


func _build_route_sheet() -> void:
	var name := str(_dest["name"])
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	_sheet_box.add_child(head)

	var pin := Panel.new()
	pin.custom_minimum_size = Vector2(10, 10)
	pin.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var ps := StyleBoxFlat.new()
	ps.bg_color = C_AMBER
	ps.set_corner_radius_all(5)
	pin.add_theme_stylebox_override("panel", ps)
	head.add_child(pin)

	var titles := VBoxContainer.new()
	titles.add_theme_constant_override("separation", 1)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	titles.add_child(_wrap_label(name, 24, C_TEXT, true))
	var summary := CampusData.building_summary(_dest.get("info", {}))
	if summary != "":
		titles.add_child(_wrap_label(summary, 16, C_MUTED))
	if _target_room != "":
		var info_dict: Dictionary = _dest.get("info", {}) if _dest.get("info") is Dictionary else {}
		var hit := CampusData.find_room_floor(info_dict, _target_room)
		var display_rm := ("Room " + _target_room) if _target_room.is_valid_int() else _target_room
		if not hit.is_empty():
			var h_rm := str(hit["room"])
			display_rm = ("Room " + h_rm) if h_rm.is_valid_int() else h_rm
			titles.add_child(_wrap_label("%s  •  %s" % [display_rm, CampusData.format_floor_ordinal(int(hit["floor"]))], 17, C_ACCENT, true))
		else:
			titles.add_child(_wrap_label(display_rm, 17, C_ACCENT, true))
	if not _gps_ok:
		titles.add_child(_wrap_label("Finding your location...", 17, C_MUTED))
	elif not _on_campus:
		titles.add_child(_wrap_label("%s from campus - no walking route" %
			CampusData.format_distance(data.distance_to_campus_m(_gps_px)), 17, C_MUTED))
	elif _arrived:
		titles.add_child(_wrap_label("You have arrived", 17, C_GOOD))
	elif _route_total > 0.0:
		var left := _remaining_m()
		var summary_text := "%s walk | %s" % [
			CampusData.format_distance(_route_total),
			CampusData.format_time(_route_total)]
		if left < _route_total - 2.0:
			summary_text = "%s left | %s" % [
				CampusData.format_distance(left), CampusData.format_time(left)]
		titles.add_child(_wrap_label(summary_text, 17, C_MUTED))
	else:
		titles.add_child(_wrap_label("No walking path from here", 17, C_MUTED))

	# speaker (mute / unmute the voice) and minimize / maximize, beside the title
	_voice_btn = _round_button("", "Turn off voice directions" if _voice.enabled
		else "Turn on voice directions", _toggle_voice)
	_voice_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var spk := Control.new()
	spk.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spk.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	spk.draw.connect(_draw_speaker.bind(spk))
	_voice_btn.add_child(spk)
	head.add_child(_voice_btn)
	var size_btn := _button("Show steps" if _sheet_min else "Hide steps", false, _toggle_sheet_min)
	size_btn.add_theme_font_size_override("font_size", 16)
	size_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	head.add_child(size_btn)
	# minimized hides the Clear row, so navigation must still be endable here
	if _sheet_min:
		var end := _button("Stop", false, _clear_route)
		end.add_theme_font_size_override("font_size", 16)
		end.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		head.add_child(end)

	# Everything between the header and the buttons scrolls as one block once
	# it would make the sheet taller than SHEET_MAX_FRAC (see _fit_sheet), so a
	# long step list can no longer squeeze or cover the building details.
	_sheet_scroll = ScrollContainer.new()
	_sheet_scroll.name = "SheetBody"
	_sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_box.add_child(_sheet_scroll)
	_sheet_body = VBoxContainer.new()
	_sheet_body.add_theme_constant_override("separation", 10)
	_sheet_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	# room for the scrollbar so it never sits on top of the text
	var body_pad := MarginContainer.new()
	body_pad.add_theme_constant_override("margin_right", 6)
	body_pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body_pad.mouse_filter = Control.MOUSE_FILTER_PASS
	_sheet_scroll.add_child(body_pad)
	body_pad.add_child(_sheet_body)

	# minimized: just the next few directions, so the map stays visible
	if _sheet_min:
		if _arrived:
			_sheet_body.add_child(_arrival_card())
			var arrived_floors := _floors_block(_dest.get("info", {}))
			if arrived_floors != null:
				_sheet_body.add_child(arrived_floors)
			return
		var few := VBoxContainer.new()
		few.add_theme_constant_override("separation", 4)
		few.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sheet_body.add_child(few)
		for i in range(_step_index, mini(_step_index + SHEET_MIN_STEPS, _steps.size())):
			var r := _step_row(_steps[i], i)
			if i == _step_index:
				_current_step_row = r
			few.add_child(r)
		return

	var from_row := HBoxContainer.new()
	from_row.add_theme_constant_override("separation", 6)
	_sheet_body.add_child(from_row)
	var from_text := "From your location" if _gps_ok else "From " + _node_name(_start_node)
	var from_label := _wrap_label(from_text, 16, C_MUTED)
	from_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	from_row.add_child(from_label)
	var here := _button("Find me", false, _locate)
	here.add_theme_font_size_override("font_size", 16)
	here.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	from_row.add_child(here)

	if _unmapped_leg > 0.01:
		_sheet_body.add_child(_wrap_label(
			"* The last %s to this entrance are not mapped as walkways." %
			CampusData.format_distance(_unmapped_leg), 15, C_AMBER))

	if _arrived:
		_sheet_body.add_child(_arrival_card())
	elif not _steps.is_empty():
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 8)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_sheet_body.add_child(list)
		for i in _steps.size():
			var row := _step_row(_steps[i], i)
			if i == _step_index and not _arrived:
				_current_step_row = row
			list.add_child(row)

	var floors := _floors_block(_dest.get("info", {}))
	if floors != null:
		_sheet_body.add_child(floors)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_sheet_box.add_child(actions)
	if _arrived:
		var done := _button("Done", true, _clear_route)
		done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(done)
	else:
		var go := _button("Find me", true, _locate)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.disabled = not _gps_ok
		actions.add_child(go)
		actions.add_child(_button("Stop", false, _clear_route))
	if get_tree().current_scene != self:
		actions.add_child(_button("360° View", false, func() -> void:
			view_360_requested.emit(_dest)))


## The "you are here" confirmation that replaces the step list on arrival.
func _arrival_card() -> Control:
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(C_GOOD.r, C_GOOD.g, C_GOOD.b, 0.22)
	st.border_color = C_GOOD
	st.set_border_width_all(1)
	st.set_corner_radius_all(SHEET_RADIUS - 8)
	st.set_content_margin_all(12)
	box.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	box.add_child(v)
	v.add_child(_label("You have arrived", 22, C_TEXT, true))
	v.add_child(_wrap_label("%s is right here." % str(_dest.get("name", "Your destination")),
		16, C_MUTED))
	return box


## Visual building cross-section grid from the registry's floor layout (or
## floors x rooms dimensions). Null when the building has neither.
func _floors_block(info: Dictionary) -> Control:
	var sec_offices: Array[Dictionary] = data.section_offices_for(_dest) if (data != null and not _dest.is_empty()) else []
	if sec_offices.size() > 1:
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var sec_title := CampusData.section_key_for_name(str(_dest.get("name", "")))
		box.add_child(_label("%s floor layout" % sec_title, 18, C_TEXT, true))

		var grid := BuildingFloorGrid.new()
		grid.configure_section(sec_offices, str(_dest.get("id", "")), _target_room, true, false)
		grid.office_room_selected.connect(func(picked_office: Dictionary, room_name: String, _floor_no: int) -> void:
			if str(picked_office.get("id", "")) != str(_dest.get("id", "")):
				_select_office(picked_office, true)
				set_target_room(room_name)
			else:
				_target_room = room_name
				_sheet_sig = _sheet_signature())
		box.add_child(grid)
		return box

	if not BuildingFloorGrid.can_visualize(info):
		return null
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(_label("Building floor layout", 18, C_TEXT, true))

	var grid := BuildingFloorGrid.new()
	grid.configure(info, _target_room, true, false)
	grid.room_selected.connect(func(room_name: String, _floor_no: int) -> void:
		_target_room = room_name
		_sheet_sig = _sheet_signature())
	box.add_child(grid)
	return box


func _step_row(step: Dictionary, index: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	# a minimum, not a fixed height: a step that wraps to two lines grows the
	# row instead of spilling into the next one
	row.custom_minimum_size = Vector2(0, 60)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var badge := Panel.new()
	badge.custom_minimum_size = Vector2(32, 32)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE  # let a drag scroll the list
	var bs := StyleBoxFlat.new()
	bs.set_corner_radius_all(16)
	var kind := str(step["kind"])
	var current := index == _step_index and not _arrived
	var done := index < _step_index
	if kind == "start":
		bs.bg_color = C_PRIMARY
	elif kind == "arrive":
		bs.bg_color = C_AMBER
	elif current:
		bs.bg_color = C_PRIMARY
	else:
		bs.bg_color = C_CHIP
	if done:
		bs.bg_color = Color(bs.bg_color.r, bs.bg_color.g, bs.bg_color.b, 0.45)
	badge.add_theme_stylebox_override("panel", bs)
	row.add_child(badge)

	var glyph := _label(str(index + 1), 15, Color.WHITE if kind != "walk" else C_MUTED)
	glyph.add_theme_font_override("font", _bold)
	glyph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge.add_child(glyph)

	var texts := VBoxContainer.new()
	texts.add_theme_constant_override("separation", 0)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texts.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(texts)
	var ink := C_TEXT if kind != "walk" else C_MUTED
	if done:
		ink = Color(C_MUTED.r, C_MUTED.g, C_MUTED.b, 0.6)
	elif current and kind == "walk":
		ink = C_TEXT
	texts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texts.add_child(_wrap_label(str(step["text"]), 21 if current else 19, ink, current))
	var d := float(step["dist"])
	# the step being walked counts down to its corner, so a long straight leg
	# does not look like a direction that never changes
	if current and index + 1 < _steps.size():
		d = maxf(float(_steps[index + 1]["at_m"]) - _route_arc_m, 0.0)
	if d > 0.0:
		texts.add_child(_label(CampusData.format_distance(d), 16, C_MUTED))
	return row


# -------------------------------------------------------------------- gps ---

func sync_360_position(pos_px: Vector2) -> void:
	if pos_px == Vector2.INF:
		return
	_gps_ok = true
	_on_campus = true
	_gps_px = pos_px
	_place_in_bounds()
	_magnet_fix = pos_px
	_magnet.update(data.walkways_near(_gps_free_px, Guide.SNAP_MAX_M), 4.0, -1.0, data.metres_per_pixel())
	_resolve_start()
	if map != null:
		map.gps_valid = true
		map.gps_px = _gps_px
		map.gps_accuracy_m = 4.0
		map.start_node = _start_node
		map.queue_redraw()
	_update_gps_pill()
	if not _dest.is_empty():
		_maybe_recompute()
		_update_snap()
		_update_progress()
		_announce()
		_check_arrival(true)
	else:
		_update_snap()
	_refresh_sheet_if_changed()


func _on_gps_fix(fix: Dictionary) -> void:
	_gps_fix = fix
	if follow_360:
		return
	_gps_ok = bool(fix.get("valid", false))
	if _gps_ok:
		_gps_px = data.geo_to_px(float(fix["lat"]), float(fix["lng"]))
		_place_in_bounds()
		_update_magnet()
	else:
		_magnet.reset()
	var dr: bool = str(fix.get("source", "")) == GpsScript.SOURCE_DR
	if dr and not _was_dr:
		_toast_msg("GPS signal lost - your location may not be exact")
	_was_dr = dr
	_resolve_start()
	if map != null:
		map.gps_valid = _gps_ok
		map.gps_px = _gps_px
		map.gps_accuracy_m = float(fix.get("accuracy_m", 0.0))
		map.start_node = _start_node
		map.queue_redraw()
	_update_gps_pill()
	if not _dest.is_empty():
		_maybe_recompute()
		_update_snap()
		_update_progress()
		_announce()
	else:
		_update_snap()
	_update_compass()
	if OS.is_debug_build():
		print("[gps] to goal %.0f m | off line %.0f m | left %.0f m | step %d/%d%s" % [
			_gps_px.distance_to(data.nodes[_goal_node]["pos"]) * data.metres_per_pixel()
				if _goal_node != "" and data.nodes.has(_goal_node) else -1.0,
			_off_m, _remaining_m(), _step_index + 1, maxi(_steps.size(), 1),
			" | ARRIVED" if _arrived else ""])
	_refresh_sheet_if_changed()
	if not _gps_hint_shown and str(fix.get("source", "")) == GpsScript.SOURCE_DEMO:
		_gps_hint_shown = true
		_toast_msg("No GPS on this phone - " + str(fix.get("place", "using a sample location")))


## Rebuilds the route only when that is worth doing. Recomputing on every fix
## made the line jump between parallel walkways and between a building's doors.
func _maybe_recompute() -> void:
	if _dest.is_empty() or _arrived or _goal_node == "":
		return
	if not _gps_ok or not _on_campus:
		return
	if _route_ids.is_empty():
		_compute_route(_dest, false)
		return
	var route := data.route_from(_gps_free_px, _goal_node, _magnet.key)
	if _route_missing(route):
		return
	# how far the walker has drifted off the line they were given (from the
	# building-corrected fix: a fix inside a wall beside the route is not a turn;
	# on a walkway, from the walkway the magnet holds)
	var here: Vector2 = _magnet.current["q"] if _magnet.engaged() else _gps_free_px
	if _route_pts.size() > 1:
		_off_m = Guide.distance_to_polyline(_route_pts, here) * data.metres_per_pixel()
	else:
		_off_m = 0.0
	# Off the line by more than the GPS error, kept within 6..10 m so drift
	# never reroutes and a wrong turn is noticed within a few steps. A magnet
	# held on a walkway that is not the route's is off route however close the
	# two run: the magnet has already waited out drift before switching.
	var off_limit := Guide.off_route_limit(float(_gps_fix.get("accuracy_m", 0.0)))
	var off := _off_m > off_limit or (_magnet.engaged() and not _magnet_on_route())
	_off_streak = (_off_streak + 1) if off else 0
	# A wrong turn reroutes from where the walker is now. Checked before the
	# similarity/cooldown inertia below, which kept the stale line otherwise.
	if _off_streak >= Guide.REROUTE_OFF_FIXES:
		if OS.is_debug_build():
			print("[route] off route %.0f m: rerouting" % _off_m)
		_off_streak = 0
		_voice.say("Finding a new way", true)
		_compute_route(_dest, false)
		# the new line gets its own colour; the old one is already gone
		map.route_color = CampusMapView.C_REROUTE
		map.queue_redraw()
		_toast_msg("Finding a new way...")
		return
	var new_m := float(route["total_m"]) + _unmapped_leg
	# current_m must be what is LEFT of the current route, not its original
	# length: route_from() re-anchors at the walker, so a plain length comparison
	# makes every few steps of progress look like a shortcut and rebuilds the
	# route (and the step list) over and over.
	var left := _remaining_m()
	
	# Route inertia: don't reroute if the new route is very similar to current one
	# and not significantly better, or if we just rerouted recently
	var now = Time.get_ticks_msec()
	var time_since_reroute = now - _last_reroute_ms
	var new_ids: Array = route.get("ids", [])
	var new_edge_count: int = maxi(new_ids.size() - 1, 0)
	var shared_edges := 0
	if new_edge_count > 0 and _current_route_edge_ids.size() > 0:
		for i in range(new_ids.size() - 1):
			var a := str(new_ids[i])
			var b := str(new_ids[i + 1])
			var key := a + "->" + b if a < b else b + "->" + a
			if _current_route_edge_ids.has(key):
				shared_edges += 1
		var similarity := float(shared_edges) / float(max(new_edge_count, _current_route_edge_ids.size()))
		# If routes are >70% similar and new route isn't much better, keep current
		if similarity > 0.7 and new_m >= left - 3.0:
			return
		# If just rerouted recently and not drastically off-route, be stubborn
		if time_since_reroute < _reroute_cooldown_ms and _off_m < Guide.OFF_PATH_M * 1.5:
			# Only reroute if it's significantly better (>15m or >30% better)
			if new_m >= left * 0.7 or left - new_m < 15.0:
				return
	
	if Guide.should_reroute(left, new_m, _off_m, _off_streak):
		if OS.is_debug_build():
			print("[route] reroute: %.0f m left, new %.0f m, off %.0f m" % [
				left, new_m, _off_m])
		_compute_route(_dest, false)


## Metres walked so far, from the walker's projection onto the route line, plus
## the current step and the drawn reveal.
func _update_progress() -> void:
	if _route_pts.size() < 2 or not _gps_ok or _route_total <= 0.0:
		return
	var here := _walker_px()
	var arc_px := Guide.arc_length_at(_route_pts, here)
	_route_arc_m = arc_px * data.metres_per_pixel()
	if _arrived:
		_route_arc_m = _route_total
	_step_index = Guide.step_index(_steps, _route_arc_m, _step_index)
	var line_px := 0.0
	for i in range(1, _route_pts.size()):
		line_px += _route_pts[i - 1].distance_to(_route_pts[i])
	var frac := 1.0
	if line_px > 0.0001:
		frac = clampf(arc_px / line_px, 0.0, 1.0)
	if _arrived:
		frac = 1.0
	if map != null:
		# route_progress is the draw-on reveal; how far the walker has come is
		# route_passed, drawn muted so the bright line starts at the dot
		map.route_passed = frac
		map.queue_redraw()


## The position guidance works from: the fix snapped onto the route line when
## it is within GPS error of it, otherwise the building-corrected fix.
func _walker_px() -> Vector2:
	return _snap_px


## Boundary and walkable zones. Nobody walks through a wall, so a fix inside a
## solid building is GPS error: it is moved to the nearest walkway. Open ground
## (the field) and walk-through roofs (the social hall) keep the raw fix, and so
## does the destination's own footprint, where walking in means arriving. The
## map eases the dot to its new spot, so the correction slides, never jumps.
func _place_in_bounds() -> void:
	_gps_free_px = _gps_px
	_in_building = false
	var hit := data.nearest_point_on_graph(_gps_px)
	_path_dist_m = float(hit.get("dist_m", INF))
	if hit.is_empty() or data.walkable_at(_gps_px):
		return
	if _dest_poly.size() >= 3 and Geometry2D.is_point_in_polygon(_gps_px, _dest_poly):
		return
	_gps_free_px = hit["q"]
	_in_building = true
	_path_dist_m = 0.0


## Marker snapping. GPS error is mostly sideways noise; while the fix is within
## that error of the route, the walker is taken to be on the route. Progress,
## the step list and arrival then advance smoothly, and the dot sits on the
## line instead of wandering beside it. Farther away the free fix is used, so
## leaving the route still shows (and _maybe_recompute still reroutes).
##
## The walkway magnet decides first: on a walkway the dot sits on THAT walkway,
## and only counts as on the route when that walkway is the route's. Without
## it the route line pulled in a walker on the parallel walkway next to it.
func _update_snap() -> void:
	_snapped = false
	_snap_px = _gps_free_px if _gps_ok else _gps_px
	var routing := _gps_ok and not _dest.is_empty() and not _arrived and _route_pts.size() > 1
	if _gps_ok and _magnet.engaged():
		_snap_px = _magnet.current["q"]
		if routing and _magnet_on_route():
			_snap_px = Guide.closest_point_on_polyline(_route_pts, _snap_px)
			_snapped = true
	elif routing:
		# off the walkways (the leg out to the first walkway): snap to the line
		var acc := 4.0 if follow_360 else float(_gps_fix.get("accuracy_m", 0.0))
		var off := Guide.distance_to_polyline(_route_pts, _gps_free_px) * data.metres_per_pixel()
		if Guide.should_snap(off, acc):
			_snap_px = Guide.closest_point_on_polyline(_route_pts, _gps_free_px)
			_snapped = true
	if map != null:
		map.gps_px = _snap_px
		map.queue_redraw()


## Feeds a new fix to the walkway magnet (a replayed one is skipped).
func _update_magnet() -> void:
	if not _gps_fix.has("lat") or not _gps_fix.has("lng"):
		return
	var ll := Vector2(float(_gps_fix["lat"]), float(_gps_fix["lng"]))
	if ll == _magnet_fix:
		return
	_magnet_fix = ll
	var course: float = gps.moving_course() if gps != null else -1.0
	_magnet.update(data.walkways_near(_gps_free_px, Guide.SNAP_MAX_M),
		float(_gps_fix.get("accuracy_m", 0.0)), course, data.metres_per_pixel())


## True when the walkway the magnet holds is part of the current route.
func _magnet_on_route() -> bool:
	if not _magnet.engaged() or _route_pts.size() < 2:
		return false
	var k: String = _magnet.key
	if _current_route_edge_ids.has(k) or k == _route_start_edge:
		return true
	return Guide.distance_to_polyline(_route_pts, _magnet.current["q"]) \
		* data.metres_per_pixel() <= MAGNET_ON_ROUTE_M


## Timer tick while a route is open. Arrival is checked here and only here,
## once a second, so ARRIVE_FIXES means seconds at the door: checking on every
## fix as well counted one fix twice and could fire after a single fix.
## Standing still stops the fix stream, so a stale fix is also replayed (a
## walker who stopped off the route still gets rerouted).
func _on_arrival_tick() -> void:
	if _dest.is_empty() or _arrived or not _gps_ok:
		return
	# While fixes stream in they do the routing work; re-running on the same
	# fix then would let one noisy fix trigger a reroute.
	if Time.get_ticks_msec() - int(_gps_fix.get("at_ms", 0)) >= 1500:
		_on_gps_fix(_gps_fix)
	_check_arrival()


## Arrival. Any of these, on ARRIVE_FIXES checks (a miss only steps back one):
##   - the walker is within the arrival radius of the door, i.e. the GPS
##     accuracy capped to 6..10 m (measured from the snapped position);
##   - the fix is snapped to the route and less than ARRIVE_ROUTE_LEFT_M of it
##     is left (the walker stopped just short of the door);
##   - the raw fix is inside the destination's footprint near the end of the
##     route (indoors, where GPS is coarse and lands inside the walls).
func _check_arrival(immediate: bool = false) -> void:
	if _dest.is_empty() or _arrived:
		return
	if _goal_node == "" or not data.nodes.has(_goal_node):
		return
	if not _gps_ok or not _on_campus:
		_arrive_streak = 0
		return
	var acc := 4.0 if follow_360 else float(_gps_fix.get("accuracy_m", 0.0))
	# on a walkway that only passes near the door, the GPS error does not widen
	# the circle: the walker has to be at the door itself
	if _magnet.engaged() and not _magnet_on_route():
		acc = 0.0
	var walker := _walker_px()
	var mpp := data.metres_per_pixel()
	var d: float = walker.distance_to(data.nodes[_goal_node]["pos"]) * mpp
	if _open_building_interior_node(_dest) == "":
		d = minf(d, _distance_to_entrance_paths_m(walker, mpp))
	var left := _remaining_m() if _route_total > 0.0 else INF
	var inside := Guide.arrival_hit(d, acc)
	if not inside and _snapped and left <= Guide.ARRIVE_ROUTE_LEFT_M:
		inside = true
	if not inside and _dest_poly.size() >= 3 \
			and Geometry2D.is_point_in_polygon(_gps_px, _dest_poly) \
			and (left <= Guide.ARRIVE_FOOTPRINT_LEFT_M or not _snapped):
		inside = true
	_arrive_streak = Guide.arrival_update(_arrive_streak, inside)
	if inside and (immediate or _arrive_streak >= Guide.ARRIVE_FIXES):
		_set_arrived()


func _distance_to_entrance_paths_m(walker: Vector2, mpp: float) -> float:
	var best_px := INF
	var doors: Array = []
	var ent_list: Variant = _dest.get("entrances", _dest.get("entrance_nodes", []))
	if ent_list is Array:
		for ent in ent_list:
			var eid := str(ent)
			doors.append(eid)
			if data.nodes.has(eid):
				best_px = minf(best_px, walker.distance_to(data.nodes[eid]["pos"]))
	if not doors.is_empty():
		for p in data.paths:
			if not bool(p.get("entrance", false)):
				continue
			if str(p.get("from", "")) in doors or str(p.get("to", "")) in doors:
				var pts: PackedVector2Array = p["pts"]
				for i in range(1, pts.size()):
					var closest := Geometry2D.get_closest_point_to_segment(walker, pts[i - 1], pts[i])
					best_px = minf(best_px, walker.distance_to(closest))
	return best_px * mpp


## Fires once: card, toast and a short buzz. The step list is retired because
## there is nothing left to walk.
func _set_arrived() -> void:
	_arrived = true
	_route_arc_m = _route_total
	_step_index = maxi(_steps.size() - 1, 0)
	_update_snap()  # arrived: the dot goes back to the plain fix
	if OS.is_debug_build():
		print("[route] arrived at %s after %.0f m" % [
			str(_dest.get("name", _goal_node)), _route_total])
	if map != null:
		if _reveal_tween != null and _reveal_tween.is_valid():
			_reveal_tween.kill()
		map.follow = false
		map.route_progress = 1.0
		map.route_passed = 1.0
		map.queue_redraw()
	_refresh_sheet()
	_voice.ring()
	_voice.say("You have arrived at " + str(_dest.get("name", "your destination")), true)
	Global.vibrate(180)
	if not visible:
		# Arrived while in 360° mode: end navigation immediately without hiding a popup or cutting off arrival audio.
		_clear_route(false)
		return
	if str(_dest.get("id", "")).begins_with("evac_"):
		_show_popup("You have successfully arrived at the evacuation area!",
			"Please stay safe and follow the instructions of the emergency staff.\n\nBe safe! Stay alert!",
			"ArrivalPopup", "", Callable(), _clear_route)
	else:
		_show_popup("You have arrived!", "You have successfully arrived at %s."
			% str(_dest.get("name", "your destination")), "ArrivalPopup",
			"", Callable(), _clear_route)


## A centred dialog over a dimmed map that stays until Close (arrival, the
## evacuation areas). `action_text` adds a primary button that runs `action`
## and closes the dialog.
func _show_popup(title_text: String, message: String, node_name: String = "Popup",
		action_text: String = "", action: Callable = Callable(),
		on_close: Callable = Callable()) -> void:
	if is_instance_valid(_arrival_popup):
		# may be the dialog whose button is calling us: queue it, and free its name
		_arrival_popup.name = "ClosingPopup"
		_arrival_popup.queue_free()
	var dim := ColorRect.new()
	dim.name = node_name
	dim.color = Color(0, 0, 0, 0.45)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	_arrival_popup = dim
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", _panel_style(C_SHEET, PANEL_RADIUS, true))
	card.custom_minimum_size.x = minf(340.0, size.x - MARGIN * 2.0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	var title := _wrap_label(title_text, 22, C_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	var msg := _wrap_label(message, 14, C_MUTED)
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(msg)
	if action_text != "":
		v.add_child(_button(action_text, true, func() -> void:
			dim.queue_free()
			action.call()))
	v.add_child(_button("Close", action_text == "", func() -> void:
		dim.queue_free()
		if on_close.is_valid():
			on_close.call()))


# ------------------------------------------------------------ evacuation ---

## The Evac button: shows the admin's evacuation areas (loaded fresh, so a new
## or moved area appears at once), or hides them again.
func _toggle_evac() -> void:
	if _evac_on:
		_set_evac_visible(false)
		return
	if _evac_http != null:
		return  # already loading
	_evac_http = HTTPRequest.new()
	_evac_http.timeout = 8.0
	add_child(_evac_http)
	_evac_http.request_completed.connect(_on_evac_done)
	_evac_btn.text = "..."
	if _evac_http.request(CampusData.EVAC_URL) != OK:
		_on_evac_done(HTTPRequest.RESULT_CANT_CONNECT, 0, PackedStringArray(), PackedByteArray())


func _on_evac_done(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if _evac_http != null:
		_evac_http.queue_free()
		_evac_http = null
	_evac_btn.text = "Evacuation area"
	var areas: Variant = null
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		areas = data.evac_areas_from_json(body.get_string_from_utf8())
	if areas == null:
		_show_popup("Evacuation areas",
			"Could not load the evacuation areas. Check your internet connection and try again.")
		return
	if (areas as Array).is_empty():
		_show_popup("Evacuation areas", "No evacuation areas have been added yet.", "EvacEmptyPopup")
		return
	_evac_areas = areas
	_set_evac_visible(true)
	var n := _evac_areas.size()
	_show_popup("Evacuation areas", "%d evacuation area%s shown in green." % [n, "" if n == 1 else "s"],
		"EvacPopup", "Find nearest", _find_nearest_evac)


func _set_evac_visible(on: bool) -> void:
	if _evac_flash_tween != null and _evac_flash_tween.is_valid():
		_evac_flash_tween.kill()
	_evac_on = on
	# a light green: C_GOOD was unreadable on the blue glass button
	for state in ["font_color", "font_hover_color", "font_pressed_color"]:
		_evac_btn.add_theme_color_override(state, C_EVAC_ON if on else C_TEXT)
	map.evac_alpha = 1.0
	map.evac_areas = _evac_areas if on else []
	map.queue_redraw()
	if on and not map.follow:
		# frame the areas (and the walker) unless the walking camera is running
		var pts := PackedVector2Array()
		for ev in _evac_areas:
			pts.append(ev["center"])
			pts.append_array(ev["poly"])
		if _gps_ok and _on_campus:
			pts.append(_gps_px)
		map.focus_points(pts, true, 90.0, 110.0, 240.0)


## Routes to the evacuation area with the shortest walk from here.
func _find_nearest_evac() -> void:
	if not _gps_ok or not _on_campus:
		_show_popup("Evacuation areas",
			"Finding where you are on campus. Please try again in a moment.")
		return
	var best := {}
	var best_node := ""
	var best_m := INF
	for ev in _evac_areas:
		var node := _evac_node(ev)
		if node == "":
			continue
		var m := float(data.route_from(_gps_free_px, node, _magnet.key).get("total_m", INF))
		if m < best_m:
			best_m = m
			best = ev
			best_node = node
	if best.is_empty():
		_show_popup("Evacuation areas", "No walking path to an evacuation area was found.")
		return
	_select_office({"id": "evac_%d" % int(best["id"]), "name": str(best["name"]),
		"node": best_node, "pos": best["center"], "poly": best["poly"]}, true)
	_voice.say("Going to " + str(best["name"]), true)
	_flash_and_hide_evac()


func _flash_and_hide_evac() -> void:
	if not _evac_on or map == null:
		return
	if _evac_flash_tween != null and _evac_flash_tween.is_valid():
		_evac_flash_tween.kill()
	map.evac_alpha = 1.0
	_evac_flash_tween = create_tween()
	for _i in 2:
		_evac_flash_tween.tween_method(func(a: float) -> void:
			map.evac_alpha = a
			map.queue_redraw(), 1.0, 0.15, 0.22)
		_evac_flash_tween.tween_method(func(a: float) -> void:
			map.evac_alpha = a
			map.queue_redraw(), 0.15, 1.0, 0.22)
	_evac_flash_tween.tween_method(func(a: float) -> void:
		map.evac_alpha = a
		map.queue_redraw(), 1.0, 0.0, 0.35)
	_evac_flash_tween.tween_callback(func() -> void:
		_set_evac_visible(false))


## The walkway vertex an area is walked to: for a drawn area, the vertex inside
## it closest to the walker (the edge you reach first); otherwise the one
## nearest its centre.
func _evac_node(ev: Dictionary) -> String:
	var poly: PackedVector2Array = ev["poly"]
	var best := ""
	var best_d := INF
	if poly.size() >= 3:
		for id in data.nodes:
			var p: Vector2 = data.nodes[id]["pos"]
			if Geometry2D.is_point_in_polygon(p, poly) and p.distance_to(_gps_free_px) < best_d:
				best_d = p.distance_to(_gps_free_px)
				best = str(id)
	if best == "":
		best = data.nearest_node(ev["center"])
	return best


func _on_gps_status(text: String) -> void:
	if _gps_pill != null:
		_gps_pill.tooltip_text = text
	_update_gps_pill()


## Paints the status chip: colour and word follow the fix source.
func _update_gps_pill() -> void:
	if _gps_text == null or _gps_dot == null:
		return
	var text := "Finding you..."
	var tint := C_MUTED
	if _gps_ok:
		match str(_gps_fix.get("source", "")):
			GpsScript.SOURCE_DEMO:
				text = "Test GPS"
				tint = C_AMBER
			GpsScript.SOURCE_API:
				text = "GPS rough"
				tint = C_GOOD
			GpsScript.SOURCE_MANUAL:
				text = "GPS set"
				tint = C_GOOD
			GpsScript.SOURCE_DR:
				text = "No GPS - guessing"
				tint = C_AMBER
			_:
				text = "GPS weak" if gps.signal_state() == "weak" else "GPS on"
				tint = C_AMBER if gps.signal_state() == "weak" else C_GOOD
	else:
		text = "No GPS"
		tint = C_BAD
	_gps_text.text = text
	_gps_text.add_theme_color_override("font_color", tint)
	var ds := StyleBoxFlat.new()
	ds.bg_color = tint
	ds.set_corner_radius_all(4)
	_gps_dot.add_theme_stylebox_override("panel", ds)


func _on_gps_pill_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			_locate()


## Snaps the fix onto the walkway network. The route itself starts at the
## projection (data.route_from), so this only provides the fallback node and the
## off-network gap used by the idle list.
func _resolve_start() -> void:
	_start_offset = 0.0
	_on_campus = false
	if not _gps_ok:
		_start_node = data.default_start_node()
		return
	_on_campus = data.distance_to_campus_m(_gps_px) <= GPS_ON_CAMPUS_M
	var hit := data.nearest_point_on_graph(_gps_px)
	if hit.is_empty():
		_start_node = data.default_start_node()
		return
	_route_start = hit["q"]
	_start_offset = float(hit["dist_m"])
	var a := str(hit["a"])
	var b := str(hit["b"])
	_start_node = a
	if data.nodes.has(a) and data.nodes.has(b):
		var pa: Vector2 = data.nodes[a]["pos"]
		var pb: Vector2 = data.nodes[b]["pos"]
		if _route_start.distance_to(pb) < _route_start.distance_to(pa):
			_start_node = b


func _locate() -> void:
	follow_360 = false
	if not _gps_fix.is_empty():
		_on_gps_fix(_gps_fix)
	if not _gps_ok:
		_toast_msg("Finding your location...")
		return
	if not _on_campus:
		# the dot is far outside the mapped area, so frame the whole campus instead
		map.fit_campus(true)
		_toast_msg("You are %s from campus" % CampusData.format_distance(
				data.distance_to_campus_m(_gps_px)))
		return
	find_me_pressed.emit()
	if _navigating():
		map.start_follow()
		return
	# center_on lets the camera pass the mapped area's edge, which a fix at the
	# campus gate needs. The dot sits low in the frame (68% down) so the empty
	# ground past the campus edge is hidden behind the bottom sheet instead.
	var z := 3.0
	var drop := (map.size.y * 0.68 - map.size.y * 0.5) / z
	map.center_on(_gps_px - Vector2(0.0, drop), z, true)
	_toast_msg("You are at " + _location_name())


## "B61" is the fallback label of an unnamed footprint, not a place name.
static func _is_bare_code(nm: String) -> bool:
	var s := nm.strip_edges()
	if s.length() < 2 or not s.begins_with("B"):
		return false
	for i in range(1, s.length()):
		if not s[i].is_valid_int():
			return false
	return true


## Name of the spot the fix landed on, for the sheet and the toast.
func _location_name() -> String:
	if not _gps_ok:
		return "unknown"
	if not _on_campus:
		var p := str(_gps_fix.get("place", "")).strip_edges()
		return p if p != "" else "off campus"
	var mpp := maxf(data.metres_per_pixel(), 0.0001)
	# Standing at a gate is more useful to report than a building 50 m away.
	for lm in data.landmarks:
		if _gps_px.distance_to(lm["pos"]) <= 35.0 / mpp:
			return str(lm.get("name", ""))
	var friendly := ""
	var friendly_d := 60.0 / mpp
	var coded := ""
	var coded_d := 60.0 / mpp
	for o in data.offices:
		var d: float = (o["pos"] as Vector2).distance_to(_gps_px)
		var nm := str(o.get("name", ""))
		if _is_bare_code(nm):
			if d < coded_d:
				coded_d = d
				coded = nm
			continue
		if d < friendly_d:
			friendly_d = d
			friendly = nm
	if friendly != "":
		return friendly
	for lm in data.landmarks:
		if _gps_px.distance_to(lm["pos"]) <= 80.0 / mpp:
			return str(lm.get("name", ""))
	if coded != "":
		return coded
	var label := data.label_for_node(data.nearest_node(_gps_px, INF))
	return label if label != "" else "your location"


## One line for the sheet: place, accuracy, and how trustworthy the fix is.
func _gps_detail() -> String:
	if not _gps_ok:
		return "finding your location..."
	var parts: Array[String] = [_location_name()]
	var acc := float(_gps_fix.get("accuracy_m", 0.0))
	if acc > 0.0:
		parts.append("within " + CampusData.format_distance(acc))
	match str(_gps_fix.get("source", "")):
		GpsScript.SOURCE_DEMO:
			parts.append("sample location")
		GpsScript.SOURCE_API:
			parts.append("rough location")
		GpsScript.SOURCE_MANUAL:
			parts.append("set location")
		_:
			parts.append("live")
	if not _on_campus:
		parts.append("%s away from campus" % CampusData.format_distance(
			data.distance_to_campus_m(_gps_px)))
	return " | ".join(PackedStringArray(parts))


func _clear_route(stop_voice: bool = true) -> void:
	var need_reload := _names_stale
	_names_stale = false
	var was_evac := str(_dest.get("id", "")).begins_with("evac_")
	_dest = {}
	_target_room = ""
	_route_ids = []
	_route_pts = PackedVector2Array()
	_steps = []
	_route_total = 0.0
	_unmapped_leg = 0.0
	_route_arc_m = 0.0
	_walkway_tail_m = 0.0
	_start_offset = 0.0
	_step_index = 0
	_arrive_streak = 0
	_arrived = false
	_off_m = 0.0
	_off_streak = 0
	_goal_node = ""
	_dest_poly = PackedVector2Array()
	_door_pick.reset()
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	_update_snap()
	if stop_voice:
		_voice.stop()
	_sheet_min = false
	if map != null:
		map.follow = false
		map.route_color = CampusMapView.C_ROUTE
		map.route_ids = []
		map.route_pts = PackedVector2Array()
		map.route_passed = 0.0
		map.route_connector = false
		map.route_unmapped_leg = false
		map.dest_node = ""
		map.highlight_node = ""
		map.dest_text = ""
		map.route_progress = 0.0
		map.queue_redraw()
	if was_evac and _evac_on:
		_set_evac_visible(false)
	if need_reload:
		_reload_campus_data()
	else:
		_refresh_sheet()
	map.fit_campus(true)
	route_cleared.emit()


# ---------------------------------------------------------------- compass ---

## Keeps the dial honest. A device heading wins when one exists (a phone bridge
## or the feed can supply `heading_deg`); otherwise the dial shows the walking
## direction to the destination, and with no destination it is simply north-up.
## The amber needle is only drawn for a real heading, where it adds information.
##
## This only sets the targets; _tick_compass eases the dial toward them every
## frame, so neither a jittery fix nor a noisy sensor can make it shake.
func _update_compass() -> void:
	if _compass_dial == null:
		return
	var fix_heading := float(_gps_fix.get("heading_deg", -1.0))
	var has_heading := _gps_ok and fix_heading >= 0.0
	var walk_bearing := _walk_bearing()

	var shown := 0.0
	var caption := "north is up"
	var needle := NAN
	var mode := "north"
	if has_heading:
		shown = fix_heading
		caption = "facing"
		mode = "facing"
		if not is_nan(walk_bearing):
			needle = walk_bearing
	elif not is_nan(walk_bearing):
		shown = walk_bearing
		caption = "to " + str(_dest.get("name", "destination"))
		mode = "to:" + str(_dest.get("name", ""))

	# the dial changed meaning (new destination, compass came on): jump, do
	# not sweep across the card
	if mode != _dial_mode:
		_dial_mode = mode
		_dial_filter.snap(shown)
		_needle_filter.snap(-1.0 if is_nan(needle) else needle)
	_dial_target = shown
	_dial_live = has_heading
	_needle_target = needle
	if _compass_cap != null:
		_compass_cap.text = caption if _gps_ok else "no location yet"
	_tick_compass(0.0)


## Eases the dial and needle toward their targets (called every frame). The
## phone heading arrives already low-passed from GpsService, so it is drawn as
## is; the GPS-derived walking direction is smoothed here.
func _tick_compass(delta: float) -> void:
	if _compass_dial == null:
		return
	var shown := _dial_target
	if _dial_live:
		_dial_filter.snap(_dial_target)
	else:
		shown = _dial_filter.update(_dial_target, delta)
	var needle := NAN
	if not is_nan(_needle_target):
		needle = _needle_filter.update(_needle_target, delta)
	if map != null:
		# the blue beam on the dot follows the same smoothed phone heading
		var cone := shown if _dial_live else -1.0
		if absf(cone - map.gps_heading_deg) > 0.05:
			map.gps_heading_deg = cone
			map.queue_redraw()
		# while navigating the map turns heading-up
		var nav := _navigating()
		var bearing := shown if nav else -1.0
		# The walker is an arrow while on a walkway (route or not) and a plain dot
		# off it. The switch waits out _arrow_hold so the edge of a walkway does
		# not flicker. The arrow follows the walking direction once moving, the
		# compass (or the route) while standing.
		var acc := float(_gps_fix.get("accuracy_m", 0.0))
		# measured to the walkway network, not the route: a fresh route starts
		# at the walker, so "on the route" is true even out on the grass
		var on_path := _gps_ok and _path_dist_m <= Guide.snap_reach(acc)
		var course: float = gps.moving_course() if gps != null else -1.0
		var last_course := float(_gps_fix.get("course_deg", -1.0))
		var marker := course if course >= 0.0 \
			else (shown if _dial_live or nav else last_course)
		var arrow: bool = _arrow_hold.update(on_path, delta) and marker >= 0.0
		if map.heading_up != nav or map.gps_arrow != arrow \
				or absf(bearing - map.nav_bearing_deg) > 0.05 \
				or absf(marker - map.marker_bearing_deg) > 0.05:
			if map.heading_up != nav:
				map.heading_up = nav
				_sync_recenter()
			map.gps_arrow = arrow
			map.nav_bearing_deg = bearing
			map.marker_bearing_deg = marker
			map.queue_redraw()
	var moved := absf(wrapf(shown - _dial_drawn, -180.0, 180.0)) > 0.05
	var needle_moved := is_nan(needle) != is_nan(_needle_drawn) \
		or (not is_nan(needle) and absf(wrapf(needle - _needle_drawn, -180.0, 180.0)) > 0.05)
	if not moved and not needle_moved:
		return
	_dial_drawn = shown
	_needle_drawn = needle
	_compass_dial.set_directions(shown, needle)
	if _compass_head != null:
		var deg := int(round(fposmod(shown, 360.0))) % 360
		_compass_head.text = "%d° %s" % [deg, _cardinal_short(shown)]


## A route is being walked: live fix, a drawn line, not there yet.
func _navigating() -> bool:
	return _gps_ok and not _dest.is_empty() and _route_pts.size() > 1 and not _arrived


## Which way to walk now, degrees from north (NAN when there is no route or
## fix). Taken from the route a few metres ahead of the walker: the straight
## bearing to the door swings through large angles with every small step once
## you are close, which is what made the dial spin near a destination.
func _walk_bearing() -> float:
	if not _gps_ok or _dest.is_empty() or _arrived:
		return NAN
	var mpp := data.metres_per_pixel()
	var here := _walker_px()
	if _route_pts.size() > 1:
		var arc_px := Guide.arc_length_at(_route_pts, here)
		var ahead := Guide.point_at_arc(_route_pts, arc_px + AHEAD_M / mpp)
		if ahead.distance_to(here) * mpp > 1.5:
			return _bearing(here, ahead)
	if _dest.has("pos"):
		var target := _dest["pos"] as Vector2
		# within a few metres the bearing is noise; hold the last one
		if target.distance_to(here) * mpp > 4.0:
			return _bearing(here, target)
		return _dial_target if _dial_mode.begins_with("to:") else NAN
	return NAN


static func _cardinal_short(bearing: float) -> String:
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	return names[int(round(fposmod(bearing, 360.0) / 45.0)) % 8]


func _on_compass_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_locate()


## The phone turned. Only the dial moves; the route is untouched.
func _on_heading_changed(deg: float) -> void:
	if _gps_fix.has("heading_deg"):
		_gps_fix["heading_deg"] = deg
	_update_compass()


## The dial sits where the search results open, so it steps aside for them.
func _sync_compass_visibility() -> void:
	if _compass_wrap == null:
		return
	_compass_wrap.visible = _results == null or not _results.visible
	# the tools would sit on top of the result list
	_zoom_col.visible = _compass_wrap.visible


func _toast_msg(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	var toast_wrap := _toast.get_parent() as Control
	if toast_wrap == null:
		return
	toast_wrap.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(toast_wrap, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.6)
	tw.tween_property(toast_wrap, "modulate:a", 0.0, 0.4)
