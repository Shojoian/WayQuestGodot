extends Control
## WayNavi - campus map navigation (ported from the standalone WayFinder app,
## restyled with WayQuest's dark glass look).
##
## Builds the whole UI in code: a floating search card, an interactive map and a
## bottom sheet that shows where you are and the steps to a building. The
## position comes from GpsService (device fix, IP lookup or a demo spot).

const PANEL_RADIUS := 20
const SHEET_RADIUS := 22
const MARGIN := 14

## A fix this close to the campus outline still counts as "on campus".
const GPS_ON_CAMPUS_M := 250.0
## Farthest walkway node accepted as the walking origin, in metres.
const GPS_SNAP_REACH_M := 90.0

## WayQuest glass palette (matches selectmodes.tscn / pause_menu.gd).
const C_SHEET := Color(0.05, 0.1, 0.2, 0.88)
const C_BG := Color(0.02, 0.05, 0.1, 1)
const C_TEXT := Color(0.92, 0.95, 1.0)
const C_MUTED := Color(0.6, 0.72, 0.88)
const C_LINE := Color(0.3, 0.5, 0.8, 0.3)
const C_PRIMARY := Color(0.2, 0.4, 0.8)
const C_AMBER := Color("f0a02a")
const C_CHIP := Color(0.15, 0.25, 0.4, 0.7)
const C_BTN_BORDER := Color(0.4, 0.7, 1, 0.4)
const C_BTN_HOVER := Color(0.2, 0.4, 0.8, 0.85)
const C_BTN_HOVER_BORDER := Color(0.6, 0.8, 1, 0.8)
const C_BTN_PRESSED := Color(0.1, 0.2, 0.5, 0.9)
## Panels hug the left edge at this width when the screen is landscape.
const LANDSCAPE_COL_W := 420.0

const SELECT_MODES := "res://scenes/panoselectmodes.tscn"
const TITLE_FONT := preload("res://FONTS/tt_bells_2/TT Bells Trial Black.otf")
const C_GOOD := Color("2f8f5b")
const C_BAD := Color("c0392b")

const GpsScript := preload("res://waynavi/scripts/gps_service.gd")
const CompassScript := preload("res://waynavi/scripts/compass_badge.gd")
## Pure walking rules (arrival, reroute, step progress, line cleanup).
const Guide := preload("res://waynavi/scripts/route_guidance.gd")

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
var _start_node := ""
var _dest: Dictionary = {}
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


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bold = _make_bold_font()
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
	poll.wait_time = NAMES_POLL_S
	poll.autostart = true
	poll.timeout.connect(_sync_names)
	add_child(poll)


## Pulls the building registry from the web admin on start and every
## NAMES_POLL_S seconds. When it differs from the cached copy, the cache is
## rewritten and the scene reloads to redraw the map - right away when no route
## is open, otherwise once the route is cleared.
func _sync_names() -> void:
	var http := HTTPRequest.new()
	http.timeout = 8.0
	add_child(http)
	http.request_completed.connect(_on_names_done.bind(http))
	if http.request(CampusData.NAMES_URL) != OK:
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
		get_tree().reload_current_scene()
	else:
		_names_stale = true


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_go_back()


## Android's hardware/gesture Back arrives as a window notification rather than
## an input action (the project sets `quit_on_go_back = false`), so without this
## the button did nothing on the map screen.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _go_back() -> void:
	# The menus are landscape; hand the screen back to them.
	if Global.is_mobile:
		Global.set_landscape()
	get_tree().change_scene_to_file(SELECT_MODES)


## Portrait keeps the original full-width phone layout; landscape (WayQuest's
## default) pins the cards into a left column so the map stays visible.
func _apply_layout(is_portrait: bool) -> void:
	if _top_stack == null:
		return
	for c: Control in [_top_stack, _sheet_wrap]:
		c.anchor_right = 1.0 if is_portrait else 0.0
		c.offset_right = -MARGIN if is_portrait else MARGIN + LANDSCAPE_COL_W
	var toast_wrap := _toast.get_parent() as Control
	toast_wrap.offset_left = 40 if is_portrait else MARGIN * 2 + LANDSCAPE_COL_W
	toast_wrap.offset_bottom = -150 if is_portrait else -MARGIN
	if is_portrait:
		_compass_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
		_compass_wrap.position = Vector2(MARGIN, 131)
	else:
		# top right, above the zoom column
		_compass_wrap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		_compass_wrap.position = Vector2(size.x - _compass_wrap.size.x - MARGIN, MARGIN)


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


func _make_bold_font() -> Font:
	var f := SystemFont.new()
	f.font_names = PackedStringArray(["Segoe UI", "Inter", "Roboto", "Arial", "Noto Sans"])
	f.font_weight = 700
	return f


# ------------------------------------------------------------------- boot ---

func _boot() -> void:
	map.setup(data)
	map.poi_tapped.connect(_on_poi_tapped)
	map.building_tapped.connect(_on_building_tapped)
	map.map_tapped.connect(_on_map_tapped)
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
	s.set_border_width_all(1)
	s.border_color = C_LINE
	if shadow:
		s.shadow_color = Color(0, 0, 0, 0.3)
		s.shadow_size = 10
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
	card.add_theme_stylebox_override("panel", _panel_style(C_SHEET, PANEL_RADIUS, true))
	_top_stack.add_child(card)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	box.add_child(title_row)

	var back := _round_button("<", "Back to Select Mode", _go_back)
	back.custom_minimum_size = Vector2(36, 36)
	back.add_theme_font_size_override("font_size", 16)
	title_row.add_child(back)

	var title := _label("WAYNAVI", 24, C_TEXT)
	title.add_theme_font_override("font", TITLE_FONT)
	title.add_theme_color_override("font_outline_color", Color(0.1, 0.4, 0.8, 0.5))
	title.add_theme_constant_override("outline_size", 2)
	title.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	title_row.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(spacer)

	# --- GPS status pill (tap it to centre the map on the fix)
	_gps_pill = PanelContainer.new()
	_gps_pill.mouse_filter = Control.MOUSE_FILTER_PASS
	_gps_pill.tooltip_text = "Locating..."
	_gps_pill.gui_input.connect(_on_gps_pill_input)
	var pill_style := StyleBoxFlat.new()
	pill_style.bg_color = C_CHIP
	pill_style.set_corner_radius_all(10)
	pill_style.content_margin_left = 8
	pill_style.content_margin_right = 10
	pill_style.content_margin_top = 4
	pill_style.content_margin_bottom = 4
	_gps_pill.add_theme_stylebox_override("panel", pill_style)
	title_row.add_child(_gps_pill)
	var pill_row := HBoxContainer.new()
	pill_row.add_theme_constant_override("separation", 5)
	pill_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_gps_pill.add_child(pill_row)
	_gps_dot = Panel.new()
	_gps_dot.custom_minimum_size = Vector2(7, 7)
	_gps_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_gps_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill_row.add_child(_gps_dot)
	_gps_text = _label("Locating...", 11, C_MUTED)
	pill_row.add_child(_gps_text)
	_update_gps_pill()

	_search = LineEdit.new()
	_search.placeholder_text = "Search a building, office or facility"
	_search.clear_button_enabled = true
	_search.add_theme_font_size_override("font_size", 15)
	_search.add_theme_color_override("font_color", C_TEXT)
	_search.add_theme_color_override("font_placeholder_color", Color(0.6, 0.7, 0.85, 0.6))
	var le_style := StyleBoxFlat.new()
	le_style.bg_color = C_CHIP
	le_style.set_border_width_all(1)
	le_style.border_color = C_BTN_BORDER
	le_style.set_corner_radius_all(12)
	le_style.content_margin_left = 14
	le_style.content_margin_right = 12
	le_style.content_margin_top = 10
	le_style.content_margin_bottom = 10
	_search.add_theme_stylebox_override("normal", le_style)
	var le_focus := le_style.duplicate() as StyleBoxFlat
	le_focus.bg_color = Color(0.1, 0.2, 0.4, 0.9)
	le_focus.set_border_width_all(2)
	le_focus.border_color = C_BTN_HOVER_BORDER
	_search.add_theme_stylebox_override("focus", le_focus)
	_search.text_changed.connect(_on_search_changed)
	_search.text_submitted.connect(_on_search_submitted)
	box.add_child(_search)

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

	# --- zoom controls, vertically centered on the right edge
	_zoom_col = VBoxContainer.new()
	_zoom_col.add_theme_constant_override("separation", 8)
	_zoom_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_zoom_col.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
	_zoom_col.offset_left = -62
	_zoom_col.offset_right = -MARGIN
	_zoom_col.offset_top = -110
	_zoom_col.offset_bottom = 110
	add_child(_zoom_col)

	var zme := _round_button("Me", "Centre on my location", _locate)
	zme.add_theme_font_size_override("font_size", 13)
	_zoom_col.add_child(zme)
	_zoom_col.add_child(_round_button("+", "Zoom in", func(): map.zoom_by(1.35, map.size * 0.5)))
	_zoom_col.add_child(_round_button("-", "Zoom out", func(): map.zoom_by(1.0 / 1.35, map.size * 0.5)))
	var zfit := _round_button("Fit", "Fit campus", func(): map.fit_campus(true))
	zfit.add_theme_font_size_override("font_size", 13)
	_zoom_col.add_child(zfit)

	# --- compass, top left under the search card
	_compass_wrap = PanelContainer.new()
	_compass_wrap.name = "Compass"
	var compass_style := _panel_style(C_SHEET, 18, true)
	compass_style.content_margin_left = 9
	compass_style.content_margin_right = 9
	compass_style.content_margin_top = 9
	compass_style.content_margin_bottom = 9
	_compass_wrap.add_theme_stylebox_override("panel", compass_style)
	_compass_wrap.mouse_filter = Control.MOUSE_FILTER_STOP
	_compass_wrap.tooltip_text = "Compass - tap to centre on your location"
	_compass_wrap.gui_input.connect(_on_compass_input)
	_compass_wrap.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_compass_wrap.position = Vector2(MARGIN, 131)
	add_child(_compass_wrap)

	var compass_box := VBoxContainer.new()
	compass_box.add_theme_constant_override("separation", 1)
	compass_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_wrap.add_child(compass_box)

	_compass_dial = CompassScript.new()
	_compass_dial.custom_minimum_size = Vector2(132, 132)
	_compass_dial.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_compass_dial.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass_dial.font = _bold
	_compass_dial.pressed.connect(_locate)  # the dial swallows clicks, so wire it
	compass_box.add_child(_compass_dial)

	_compass_head = _label("--", 17, C_TEXT, true)
	_compass_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_compass_head.custom_minimum_size = Vector2(120, 0)
	_compass_head.clip_text = true
	compass_box.add_child(_compass_head)

	_compass_cap = _label(" ", 11, C_MUTED)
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
	_sheet.add_theme_stylebox_override("panel", _panel_style(C_SHEET, SHEET_RADIUS, true))
	_sheet_wrap.add_child(_sheet)
	# The sheet rebuilds `_sheet_box` on every state change, so the credit lives
	# in a header row beside it rather than inside it.
	var sheet_root := VBoxContainer.new()
	sheet_root.add_theme_constant_override("separation", 6)
	_sheet.add_child(sheet_root)
	sheet_root.add_child(_credit)
	_sheet_box = VBoxContainer.new()
	_sheet_box.add_theme_constant_override("separation", 10)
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

	_toast = _label("", 13, Color.WHITE)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_wrap.add_child(_toast)


func _label(text: String, font_size: int, color: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	if bold:
		l.add_theme_font_override("font", _bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _round_button(glyph: String, tip: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = glyph
	b.tooltip_text = tip
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(48, 48)
	b.add_theme_font_size_override("font_size", 20)
	_apply_glass_button(b, 12, 0, false)
	b.pressed.connect(cb)
	return b


func _button(text: String, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 15)
	_apply_glass_button(b, 8, 16, primary)
	b.pressed.connect(cb)
	return b


## WayQuest button look (selectmodes.tscn Theme_modern). A primary button
## starts in the brighter hover colours.
func _apply_glass_button(b: Button, radius: int, pad_x: int, primary: bool) -> void:
	b.add_theme_color_override("font_color", C_TEXT)
	b.add_theme_color_override("font_hover_color", Color.WHITE)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)
	var s := StyleBoxFlat.new()
	s.bg_color = C_BTN_HOVER if primary else C_CHIP
	s.set_corner_radius_all(radius)
	s.set_border_width_all(1)
	s.border_color = C_BTN_HOVER_BORDER if primary else C_BTN_BORDER
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = 8 if pad_x > 0 else -1
	s.content_margin_bottom = 8 if pad_x > 0 else -1
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = C_BTN_HOVER
	hover.set_border_width_all(2)
	hover.border_color = C_BTN_HOVER_BORDER
	hover.shadow_color = Color(0.2, 0.5, 1, 0.2)
	hover.shadow_size = 5
	var press := s.duplicate() as StyleBoxFlat
	press.bg_color = C_BTN_PRESSED
	press.set_border_width_all(0)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", press)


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
	row.custom_minimum_size = Vector2(0, 52)
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0, 0, 0, 0)
	s.set_corner_radius_all(10)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	row.add_theme_stylebox_override("normal", s)
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.2, 0.4, 0.8, 0.35)
	row.add_theme_stylebox_override("hover", hover)
	row.pressed.connect(_on_result_pressed.bind(office))

	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_child(hb)

	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(8, 8)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ds := StyleBoxFlat.new()
	ds.bg_color = C_AMBER if str(office["node"]) == _dest.get("node", "") else Color("8f9bab")
	ds.set_corner_radius_all(4)
	dot.add_theme_stylebox_override("panel", ds)
	hb.add_child(dot)

	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(info)
	info.add_child(_label(str(office["name"]), 15, C_TEXT))
	var d := _distance_from_start(str(office["node"]))
	info.add_child(_label(d, 12, C_MUTED))

	var arrow := _label(">", 18, C_MUTED)
	arrow.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(arrow)
	return row


func _distance_from_start(node_id: String) -> String:
	if _gps_ok and not _on_campus:
		return "you are not on campus"
	if not data.can_walk_between(_start_node, node_id):
		return "no mapped path from your location"
	var ids := data.shortest_path(_start_node, node_id)
	if ids.is_empty():
		return "no mapped path"
	var length := data.path_length(ids) + _start_offset
	return "%s walk | %s" % [
		CampusData.format_distance(length), CampusData.format_time(length)]


func _on_result_pressed(office: Dictionary) -> void:
	_select_office(office, true)
	_search.text = ""
	_results.visible = false
	_sync_compass_visibility()
	_search.release_focus()


# --------------------------------------------------------------- selection --

func _select_office(office: Dictionary, animate: bool = true) -> void:
	_dest = office
	# a new destination starts the walk over: no door, arrival or step carried on
	_door_pick.reset()
	_arrived = false
	_arrive_streak = 0
	_route_arc_m = 0.0
	_step_index = 0
	_off_m = 0.0
	_off_streak = 0
	_compute_route(office, animate)
	_refresh_sheet()


func _on_poi_tapped(office: Dictionary) -> void:
	_select_office(office, true)


## Tapping a footprint walks to it when the database lists it.
func _on_building_tapped(b: Dictionary) -> void:
	if str(b.get("label", "")) == "":
		_toast_msg("This building is not in the WayQuest directory yet")
		return
	for o in data.offices:
		if o["pos"] == b["center"]:
			_select_office(o, true)
			return
	var node := data.nearest_node(b["center"], 60.0)
	if node == "":
		_toast_msg("No walkway reaches " + str(b.get("label", "that building")))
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
	# describes the first real step.
	var route := data.route_from(_gps_px, _goal_node)
	if _route_missing(route):
		# The door itself may be off the network: walk as far as the graph goes
		# and mark the rest as an unmapped stretch.
		var alt := data.nearest_reachable(_goal_node, _start_node)
		if alt != "" and alt != _goal_node:
			var alt_route := data.route_from(_gps_px, alt)
			if not _route_missing(alt_route):
				route = alt_route
				_unmapped_leg = (data.nodes[alt]["pos"] as Vector2).distance_to(
					data.nodes[_goal_node]["pos"]) * data.metres_per_pixel()
	if _route_missing(route):
		_show_destination_only(_goal_node)
		return

	_route_ids = route["ids"]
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

	var pts := PackedVector2Array([_gps_px, _route_start])
	pts.append_array(data.path_points(_route_ids))
	# coincident points draw as a cap or a doubled line, so drop them first
	_route_pts = Guide.dedupe(pts, 0.6)
	_steps = _build_steps(_route_ids, _goal_node)
	# The line starts where the walker stands, so a fresh route starts at its
	# first step: keeping the old arc/index would pick a later step of a list
	# that was just rebuilt for a shorter walk.
	_route_arc_m = 0.0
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
	map.route_pts = _route_pts
	map.route_connector = _start_offset > 0.5
	map.route_unmapped_leg = _unmapped_leg > 0.01
	map.start_node = _start_node
	map.dest_node = _goal_node
	map.highlight_node = _goal_node
	map.dest_text = str(_dest.get("name", ""))
	map.queue_redraw()

	if animate:
		map.route_progress = 0.0
		if _reveal_tween != null and _reveal_tween.is_valid():
			_reveal_tween.kill()
		_reveal_tween = create_tween()
		_reveal_tween.tween_method(_set_route_progress, 0.0, 1.0, 0.65)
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
	map.dest_node = target
	map.highlight_node = target
	map.dest_text = str(_dest.get("name", ""))
	map.queue_redraw()


## The door a building is walked to. The choice is sticky (DoorPick) so passing
## a four-door building does not make the route jump entrance three times.
func _resolve_door(office: Dictionary) -> String:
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
			"kind": "walk", "text": "Continue to the mapped walkway",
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

	var prev_heading := NAN
	for gi in legs.size():
		var g: Dictionary = legs[gi]
		var heading := float(g["heading"])
		var compass := _compass(heading)
		var text := ""
		if gi == 0:
			text = "Head %s along the walkway" % compass
		else:
			var turn := wrapf(heading - prev_heading, -180.0, 180.0)
			if absf(turn) >= 40.0:
				text = "Turn %s, then head %s" % ["right" if turn > 0.0 else "left", compass]
			else:
				text = "Continue %s" % compass
		prev_heading = heading
		steps.append({
			"kind": "walk", "text": text,
			"dist": float(g["dist"]), "idx": int(g["idx"]),
		})

	if _unmapped_leg > 0.01:
		steps.append({
			"kind": "walk", "text": "Continue to the entrance (unmapped stretch)",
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


func _compass(bearing: float) -> String:
	var names := ["north", "north-east", "east", "south-east", "south",
		"south-west", "west", "north-west"]
	var idx := int(round(fposmod(bearing, 360.0) / 45.0)) % 8
	return names[idx]


func _bearing(a: Vector2, b: Vector2) -> float:
	return rad_to_deg(atan2(b.x - a.x, -(b.y - a.y)))

# ------------------------------------------------------------------- sheet --

func _refresh_sheet() -> void:
	if _sheet_box == null:
		return
	_clear(_sheet_box)
	_update_compass()
	_sheet_sig = _sheet_signature()
	if not _dest.is_empty():
		_build_route_sheet()
		return
	_build_idle_sheet()


## Rebuilds the card only when the text it shows has actually changed: the GPS
## service delivers a fix every second and the old code rebuilt (and scrolled
## back to the top) on every one of them.
func _refresh_sheet_if_changed() -> void:
	if _sheet_signature() == _sheet_sig:
		return
	_refresh_sheet()


## Everything the card's wording depends on.
func _sheet_signature() -> String:
	if _dest.is_empty():
		return "idle|%s|%d" % [str(_gps_ok), int(_start_offset / 10.0)]
	return "route|%s|%d|%s|%s|%d|%d" % [
		str(_dest.get("name", "")), _step_index, str(_arrived), str(_gps_ok),
		int(_remaining_m() / 10.0), int(_route_total / 10.0)]


## Distance still to walk, from the route length and the metres covered.
func _remaining_m() -> float:
	return maxf(_route_total - _route_arc_m, 0.0)


func _build_idle_sheet() -> void:
	var h := HBoxContainer.new()
	_sheet_box.add_child(h)
	h.add_child(_label("Where to?", 19, C_TEXT, true))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sp)
	h.add_child(_label("tap a building or search", 12, C_MUTED))

	# where the app currently thinks you are
	var loc := HBoxContainer.new()
	loc.add_theme_constant_override("separation", 8)
	_sheet_box.add_child(loc)
	var dot := Panel.new()
	dot.custom_minimum_size = Vector2(9, 9)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var ds := StyleBoxFlat.new()
	ds.bg_color = C_PRIMARY if _gps_ok else Color("c0c8d2")
	ds.set_corner_radius_all(5)
	dot.add_theme_stylebox_override("panel", ds)
	loc.add_child(dot)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.mouse_filter = Control.MOUSE_FILTER_IGNORE
	loc.add_child(info)
	info.add_child(_label("Your location", 14, C_TEXT, true))
	info.add_child(_label(_gps_detail(), 11, C_MUTED))
	var find := _button("Locate", false, _locate)
	find.add_theme_font_size_override("font_size", 12)
	find.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	loc.add_child(find)

	var chips := HFlowContainer.new()
	chips.add_theme_constant_override("h_separation", 8)
	chips.add_theme_constant_override("v_separation", 8)
	_sheet_box.add_child(chips)
	var wanted := ["Main Entrance", "Canteen", "Science Building", "Social Hall", "Field", "Administration Office"]
	var picked: Array = []
	var seen := {}
	for q in wanted:
		if picked.size() >= 4:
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
	if picked.size() < 4:
		for o in data.offices:
			if picked.size() >= 4:
				break
			if seen.has(str(o["id"])):
				continue
			seen[str(o["id"])] = true
			picked.append(o)
	for o in picked:
		var b := _button(str(o["name"]), false, _select_office.bind(o, true))
		b.name = "chip"
		chips.add_child(b)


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
	titles.add_child(_label(name, 19, C_TEXT, true))
	var summary := CampusData.building_summary(_dest.get("info", {}))
	if summary != "":
		titles.add_child(_label(summary, 12, C_MUTED))
	if not _gps_ok:
		titles.add_child(_label("Waiting for a location fix", 13, C_MUTED))
	elif not _on_campus:
		titles.add_child(_label("%s from campus - no walking route" %
			CampusData.format_distance(data.distance_to_campus_m(_gps_px)), 13, C_MUTED))
	elif _arrived:
		titles.add_child(_label("You have arrived", 13, C_GOOD))
	elif _route_total > 0.0:
		var left := _remaining_m()
		var summary_text := "%s walk | %s" % [
			CampusData.format_distance(_route_total),
			CampusData.format_time(_route_total)]
		if left < _route_total - 2.0:
			summary_text = "%s left | %s" % [
				CampusData.format_distance(left), CampusData.format_time(left)]
		titles.add_child(_label(summary_text, 13, C_MUTED))
	else:
		titles.add_child(_label("No mapped walking path from here", 13, C_MUTED))

	var from_row := HBoxContainer.new()
	from_row.add_theme_constant_override("separation", 6)
	_sheet_box.add_child(from_row)
	var from_text := "From your location" if _gps_ok else "From " + _node_name(_start_node)
	var from_label := _label(from_text, 12, C_MUTED)
	from_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	from_row.add_child(from_label)
	var here := _button("Locate", false, _locate)
	here.add_theme_font_size_override("font_size", 12)
	from_row.add_child(here)

	if _unmapped_leg > 0.01:
		_sheet_box.add_child(_label(
			"* The last %s to this entrance are not mapped as walkways." %
			CampusData.format_distance(_unmapped_leg), 11, C_AMBER))

	if _arrived:
		_sheet_box.add_child(_arrival_card())
	elif not _steps.is_empty():
		var sc := ScrollContainer.new()
		# three whole rows: a half-clipped row reads as a rendering bug
		sc.custom_minimum_size = Vector2(0, minf(42.0 * _steps.size(), 126.0))
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_sheet_box.add_child(sc)
		var list := VBoxContainer.new()
		list.add_theme_constant_override("separation", 2)
		list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(list)
		for i in _steps.size():
			list.add_child(_step_row(_steps[i], i))

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_sheet_box.add_child(actions)
	if _arrived:
		var done := _button("Clear", true, _clear_route)
		done.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		actions.add_child(done)
	else:
		var go := _button("Locate me", true, _locate)
		go.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		go.disabled = not _gps_ok
		actions.add_child(go)
		actions.add_child(_button("Clear", false, _clear_route))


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
	v.add_child(_label("You have arrived", 17, C_TEXT, true))
	v.add_child(_label("%s is right here." % str(_dest.get("name", "Your destination")),
		12, C_MUTED))
	return box


func _step_row(step: Dictionary, index: int) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.custom_minimum_size = Vector2(0, 40)

	var badge := Panel.new()
	badge.custom_minimum_size = Vector2(22, 22)
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var bs := StyleBoxFlat.new()
	bs.set_corner_radius_all(11)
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

	var glyph := _label(str(index + 1), 11, Color.WHITE if kind != "walk" else C_MUTED)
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
	texts.add_child(_label(str(step["text"]), 14, ink, current))
	var d := float(step["dist"])
	# the step being walked counts down to its corner, so a long straight leg
	# does not look like a direction that never changes
	if current and index + 1 < _steps.size():
		d = maxf(float(_steps[index + 1]["at_m"]) - _route_arc_m, 0.0)
	if d > 0.0:
		texts.add_child(_label(CampusData.format_distance(d), 11, C_MUTED))
	return row


# -------------------------------------------------------------------- gps ---

func _on_gps_fix(fix: Dictionary) -> void:
	_gps_fix = fix
	_gps_ok = bool(fix.get("valid", false))
	if _gps_ok:
		_gps_px = data.geo_to_px(float(fix["lat"]), float(fix["lng"]))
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
		_update_progress()
		_check_arrival()
		if OS.is_debug_build():
			print("[gps] to goal %.0f m | off line %.0f m | left %.0f m | step %d/%d%s" % [
				_gps_px.distance_to(data.nodes[_goal_node]["pos"]) * data.metres_per_pixel()
					if _goal_node != "" and data.nodes.has(_goal_node) else -1.0,
				_off_m, _remaining_m(), _step_index + 1, maxi(_steps.size(), 1),
				" | ARRIVED" if _arrived else ""])
	_refresh_sheet_if_changed()
	if not _gps_hint_shown and str(fix.get("source", "")) == GpsScript.SOURCE_DEMO:
		_gps_hint_shown = true
		_toast_msg("No device GPS - " + str(fix.get("place", "using a demo spot")))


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
	var route := data.route_from(_gps_px, _goal_node)
	if _route_missing(route):
		return
	# how far the walker has drifted off the line they were given
	if _route_pts.size() > 1:
		_off_m = Guide.distance_to_polyline(_route_pts, _gps_px) * data.metres_per_pixel()
	else:
		_off_m = 0.0
	_off_streak = (_off_streak + 1) if _off_m > Guide.OFF_PATH_M else 0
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
	var new_edge_count := max(new_ids.size() - 1, 0)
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
	_route_arc_m = Guide.arc_length_at(_route_pts, _gps_px) * data.metres_per_pixel()
	if _arrived:
		_route_arc_m = _route_total
	_step_index = Guide.step_index(_steps, _route_arc_m, _step_index)
	var line_px := 0.0
	for i in range(1, _route_pts.size()):
		line_px += _route_pts[i - 1].distance_to(_route_pts[i])
	var frac := 1.0
	if line_px > 0.0001:
		frac = clampf(Guide.arc_length_at(_route_pts, _gps_px) / line_px, 0.0, 1.0)
	if map != null and not (_reveal_tween != null and _reveal_tween.is_running()):
		map.route_progress = frac
		map.queue_redraw()


## Timer tick while a route is open: standing still stops the fix stream, so
## without this the three arrival checks would never complete at the door.
func _on_arrival_tick() -> void:
	if _dest.is_empty() or _arrived or not _gps_ok:
		return
	_check_arrival()


## Arrival: three fixes in a row inside max(8 m, 1.5 x accuracy) of the goal.
func _check_arrival() -> void:
	if _dest.is_empty() or _arrived:
		return
	if _goal_node == "" or not data.nodes.has(_goal_node):
		return
	if not _gps_ok or not _on_campus:
		_arrive_streak = 0
		return
	var acc := float(_gps_fix.get("accuracy_m", 0.0))
	var d: float = _gps_px.distance_to(data.nodes[_goal_node]["pos"]) \
		* data.metres_per_pixel()
	_arrive_streak = Guide.arrival_update(_arrive_streak, Guide.arrival_hit(d, acc))
	if Guide.arrived(_arrive_streak, d, acc):
		_set_arrived()


## Fires once: card, toast and a short buzz. The step list is retired because
## there is nothing left to walk.
func _set_arrived() -> void:
	_arrived = true
	_route_arc_m = _route_total
	_step_index = maxi(_steps.size() - 1, 0)
	if OS.is_debug_build():
		print("[route] arrived at %s after %.0f m" % [
			str(_dest.get("name", _goal_node)), _route_total])
	if map != null:
		if _reveal_tween != null and _reveal_tween.is_valid():
			_reveal_tween.kill()
		map.route_progress = 1.0
		map.queue_redraw()
	_refresh_sheet()
	_toast_msg("You have arrived at " + str(_dest.get("name", "your destination")))
	if Global.is_mobile:
		Input.vibrate_handheld(180)


func _on_gps_status(text: String) -> void:
	if _gps_pill != null:
		_gps_pill.tooltip_text = text
	_update_gps_pill()


## Paints the status chip: colour and word follow the fix source.
func _update_gps_pill() -> void:
	if _gps_text == null or _gps_dot == null:
		return
	var text := "Locating..."
	var tint := C_MUTED
	if _gps_ok:
		match str(_gps_fix.get("source", "")):
			GpsScript.SOURCE_DEMO:
				text = "GPS demo"
				tint = C_AMBER
			GpsScript.SOURCE_API:
				text = "GPS approx"
				tint = C_GOOD
			GpsScript.SOURCE_MANUAL:
				text = "GPS fixed"
				tint = C_GOOD
			_:
				text = "GPS live"
				tint = C_GOOD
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
	if not _gps_ok:
		_toast_msg("Waiting for a location fix...")
		return
	if not _on_campus:
		# the dot is far outside the mapped area, so frame the whole campus instead
		map.fit_campus(true)
		_toast_msg("You are %s from campus" % CampusData.format_distance(
				data.distance_to_campus_m(_gps_px)))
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
		return "waiting for a fix..."
	var parts: Array[String] = [_location_name()]
	var acc := float(_gps_fix.get("accuracy_m", 0.0))
	if acc > 0.0:
		parts.append("+/- " + CampusData.format_distance(acc))
	match str(_gps_fix.get("source", "")):
		GpsScript.SOURCE_DEMO:
			parts.append("demo spot")
		GpsScript.SOURCE_API:
			parts.append("approximate")
		GpsScript.SOURCE_MANUAL:
			parts.append("fixed point")
		_:
			parts.append("live")
	if not _on_campus:
		parts.append("%s from campus" % CampusData.format_distance(
			data.distance_to_campus_m(_gps_px)))
	return " | ".join(PackedStringArray(parts))


func _clear_route() -> void:
	if _names_stale:
		get_tree().reload_current_scene()
		return
	_dest = {}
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
	_door_pick.reset()
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()
	if map != null:
		map.route_ids = []
		map.route_pts = PackedVector2Array()
		map.route_connector = false
		map.route_unmapped_leg = false
		map.dest_node = ""
		map.highlight_node = ""
		map.dest_text = ""
		map.route_progress = 0.0
		map.queue_redraw()
	_refresh_sheet()
	map.fit_campus(true)


# ---------------------------------------------------------------- compass ---

## Keeps the dial honest. A device heading wins when one exists (a phone bridge
## or the feed can supply `heading_deg`); otherwise the dial shows the bearing to
## the destination, and with no destination it is simply north-up. The amber
## needle is only drawn for a real heading, where it adds information.
func _update_compass() -> void:
	if _compass_dial == null:
		return
	var fix_heading := float(_gps_fix.get("heading_deg", -1.0))
	var has_heading := _gps_ok and fix_heading >= 0.0
	var dest_bearing := NAN
	if _gps_ok and not _dest.is_empty() and _dest.has("pos"):
		dest_bearing = _bearing(_gps_px, _dest["pos"] as Vector2)

	var shown := 0.0
	var caption := "north up"
	var needle := NAN
	if has_heading:
		shown = fix_heading
		caption = "facing"
		if not is_nan(dest_bearing):
			needle = dest_bearing
	elif not is_nan(dest_bearing):
		shown = dest_bearing
		caption = "to " + str(_dest.get("name", "destination"))
	elif _gps_ok:
		caption = "north up"

	_compass_dial.set_directions(shown, needle)
	if _compass_head != null:
		var deg := int(round(fposmod(shown, 360.0))) % 360
		_compass_head.text = "%d° %s" % [deg, _cardinal_short(shown)]
	if _compass_cap != null:
		_compass_cap.text = caption if _gps_ok else "no location yet"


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


func _toast_msg(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	var wrap := _toast.get_parent() as Control
	if wrap == null:
		return
	wrap.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(wrap, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.6)
	tw.tween_property(wrap, "modulate:a", 0.0, 0.4)
