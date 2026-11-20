class_name ScheduleView
extends Control
## Reusable student schedule UI: lists saved classes, highlights the next class,
## lets students add/edit/delete room + time entries with CampusData autocomplete,
## and emits `navigate_requested(entry, mode)` so the app can show them the way.

signal navigate_requested(entry: Dictionary, nav_mode: String)
signal back_requested

const THEME_RES := preload("res://ui/wayquest_theme.tres")
const JAKARTA := preload("res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf")
const ICON_BACK := preload("res://assets/icons/arrow_back.svg")
const ICON_PLUS := preload("res://assets/icons/plus.svg")
const ICON_CLOSE := preload("res://assets/icons/close.svg")
const ICON_CALENDAR := preload("res://assets/icons/calendar.svg")
const ICON_SEND := preload("res://assets/icons/send.svg")
const ICON_COMPASS := preload("res://assets/icons/compass_small.svg")
const ICON_SEARCH := preload("res://assets/icons/search.svg")

const C_CARD := Color(0.09, 0.125, 0.2, 0.96)
const C_CARD_ALT := Color(0.118, 0.161, 0.231, 0.92)
const C_CHIP := Color("1e293b")
const C_BORDER := Color(0.2, 0.255, 0.333, 0.85)
const C_PRIMARY := Color("15803d")
const C_ACCENT := Color("4ade80")
const C_AMBER := Color("f0a02a")
const C_TEXT := Color("f1f5f9")
const C_MUTED := Color("94a3b8")
const C_DANGER := Color(0.75, 0.22, 0.22, 0.9)

var campus_data: CampusData = null

var _list_box: VBoxContainer
var _next_wrap: VBoxContainer
var _modal_overlay: ColorRect
var _confirm_overlay: ColorRect = null
var _code_overlay: ColorRect = null
var _code_http: HTTPRequest = null
var _editing_id: String = ""

# Modal form state
var _building_input: LineEdit
var _subject_input: LineEdit
var _suggestions_panel: PanelContainer
var _suggestions_box: VBoxContainer
var _floor_grid_wrap: VBoxContainer
var _floor_grid: BuildingFloorGrid
var _selected_room: String = ""
var _selected_office_id: String = ""
var _selected_office_node: String = ""
var _selected_office_info: Dictionary = {}
var _selected_section_offices: Array[Dictionary] = []
var _selected_building_name: String = ""
var _detected_floor: int = 0
var _hour_12: int = 8
var _minute: int = 0
var _is_pm: bool = false
var _hour_lbl: Label
var _min_lbl: Label
var _ampm_btn: Button
var _day_buttons: Dictionary = {}
var _form_error: Label


func setup(shared_campus_data: CampusData = null) -> void:
	campus_data = shared_campus_data


func _ready() -> void:
	theme = THEME_RES
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if campus_data == null:
		campus_data = CampusData.new()
		campus_data.load_all()
	_build_ui()
	refresh()


func refresh() -> void:
	if not is_instance_valid(_list_box):
		return
	for c in _next_wrap.get_children():
		c.queue_free()
	for c in _list_box.get_children():
		c.queue_free()

	var entries := StudentSchedule.load_entries()
	if entries.is_empty():
		_next_wrap.visible = false
		_list_box.add_child(_build_empty_state())
		return

	var next_info := StudentSchedule.get_next_class()
	if not next_info.is_empty():
		_next_wrap.visible = true
		_next_wrap.add_child(_build_next_card(next_info))
	else:
		_next_wrap.visible = false

	var hdr := _make_label("ALL CLASSES (%d)" % entries.size(), 15, C_MUTED, true)
	_list_box.add_child(hdr)

	for e in entries:
		_list_box.add_child(_build_entry_card(e))


func _build_ui() -> void:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 24)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_vbox.add_theme_constant_override("separation", 18)
	margin.add_child(root_vbox)

	# Top bar
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 12)
	root_vbox.add_child(top)

	var btn_back := Button.new()
	btn_back.custom_minimum_size = Vector2(64, 64)
	btn_back.theme_type_variation = &"IconButton"
	btn_back.icon = ICON_BACK
	btn_back.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	btn_back.tooltip_text = "Back"
	btn_back.pressed.connect(func():
		Global.play_click()
		back_requested.emit())
	top.add_child(btn_back)

	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_box.alignment = BoxContainer.ALIGNMENT_CENTER
	title_box.add_theme_constant_override("separation", 2)
	top.add_child(title_box)

	var title := _make_label("MY SCHEDULE", 24, C_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.clip_text = true
	title_box.add_child(title)

	var sub := _make_label("Add rooms & times to show the way", 15, C_MUTED)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.clip_text = true
	title_box.add_child(sub)

	var btn_code := Button.new()
	btn_code.text = "Code"
	btn_code.custom_minimum_size = Vector2(76, 60)
	btn_code.add_theme_font_size_override("font_size", 16)
	_apply_compact_padding(btn_code, &"Button", 12, 10)
	btn_code.pressed.connect(func():
		Global.play_click()
		_open_code_modal())
	top.add_child(btn_code)

	var btn_add := Button.new()
	btn_add.text = "Add"
	btn_add.icon = ICON_PLUS
	btn_add.custom_minimum_size = Vector2(90, 60)
	btn_add.theme_type_variation = &"PrimaryButton"
	btn_add.add_theme_font_size_override("font_size", 17)
	btn_add.add_theme_constant_override("icon_max_width", 20)
	_apply_compact_padding(btn_add, &"PrimaryButton", 14, 10)
	btn_add.pressed.connect(func():
		Global.play_click()
		_open_editor({}))
	top.add_child(btn_add)

	UIMotion.add_press_feedback([btn_back, btn_code, btn_add])

	# Scrollable content
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root_vbox.add_child(scroll)

	var scroll_vbox := VBoxContainer.new()
	scroll_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_vbox.add_theme_constant_override("separation", 18)
	scroll.add_child(scroll_vbox)

	_next_wrap = VBoxContainer.new()
	_next_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_wrap.add_theme_constant_override("separation", 8)
	scroll_vbox.add_child(_next_wrap)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 14)
	scroll_vbox.add_child(_list_box)


func _build_next_card(info: Dictionary) -> PanelContainer:
	var e: Dictionary = info["entry"]
	var is_now := str(info.get("status", "")) == "now"
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := _card_style(Color(0.075, 0.21, 0.145, 0.96), 24, C_ACCENT if is_now else C_PRIMARY)
	st.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var badge_row := HBoxContainer.new()
	badge_row.add_theme_constant_override("separation", 10)
	vb.add_child(badge_row)

	var status_txt := "HAPPENING NOW" if is_now else ("UP NEXT • %s" % str(info.get("day_label", "")).to_upper())
	var badge := _make_label(status_txt, 14, C_ACCENT, true)
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	badge_row.add_child(badge)

	var countdown := _make_label(StudentSchedule.format_countdown(int(info.get("minutes_until", 0))), 14, C_AMBER if is_now else C_TEXT, true)
	badge_row.add_child(countdown)

	var bld_name := str(e.get("building", ""))
	if bld_name == "":
		bld_name = str(e.get("room", ""))
	var room_lbl := _make_label(bld_name, 24, Color.WHITE, true)
	room_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(room_lbl)

	var loc_line := _format_room_floor_line(bld_name, str(e.get("room", "")), int(e.get("floor", 0)))
	if loc_line != "":
		vb.add_child(_make_label(loc_line, 17, C_ACCENT, true))

	var time_str := StudentSchedule.format_time_12h(int(e.get("hour", 8)), int(e.get("minute", 0)))
	var subj := str(e.get("subject", ""))
	var meta := time_str if subj == "" else "%s  •  %s" % [time_str, subj]
	vb.add_child(_make_label(meta, 17, C_TEXT))

	var office := _resolve_office_for_entry(e)
	var o_info: Dictionary = office.get("info", {}) if office.get("info") is Dictionary else {}
	var next_grid := _build_card_floor_grid(office, o_info, str(e.get("room", "")))
	if next_grid != null:
		vb.add_child(next_grid)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	vb.add_child(actions)

	var go_gps := _action_button("Show the Way", ICON_SEND, true, func():
		navigate_requested.emit(e, "waynavi"))
	go_gps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	actions.add_child(go_gps)

	var go_360 := _action_button("360°", ICON_COMPASS, false, func():
		navigate_requested.emit(e, "wayfinder"))
	go_360.custom_minimum_size = Vector2(116, 56)
	actions.add_child(go_360)

	return card


func _build_entry_card(e: Dictionary) -> PanelContainer:
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := _card_style(C_CARD, 22, C_BORDER)
	st.set_content_margin_all(18)
	card.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 10)
	card.add_child(vb)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 12)
	vb.add_child(top_row)

	var time_pill := PanelContainer.new()
	var tp_st := _card_style(C_CHIP, 14, C_BORDER)
	tp_st.content_margin_left = 14
	tp_st.content_margin_right = 14
	tp_st.content_margin_top = 8
	tp_st.content_margin_bottom = 8
	time_pill.add_theme_stylebox_override("panel", tp_st)
	time_pill.add_child(_make_label(
		StudentSchedule.format_time_12h(int(e.get("hour", 8)), int(e.get("minute", 0))),
		17, C_ACCENT, true))
	top_row.add_child(time_pill)

	var days_lbl := _make_label(StudentSchedule.format_days(e.get("days", [])), 15, C_MUTED)
	days_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	days_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(days_lbl)

	var del_btn := Button.new()
	del_btn.custom_minimum_size = Vector2(46, 46)
	del_btn.theme_type_variation = &"IconButton"
	del_btn.icon = ICON_CLOSE
	del_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	del_btn.tooltip_text = "Remove class"
	del_btn.pressed.connect(func():
		Global.play_click()
		_confirm_delete_entry(e))
	top_row.add_child(del_btn)

	var bld_name := str(e.get("building", ""))
	if bld_name == "":
		bld_name = str(e.get("room", ""))
	var room_lbl := _make_label(bld_name, 21, C_TEXT, true)
	room_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(room_lbl)

	var floor_no := int(e.get("floor", 0))
	var loc_line := _format_room_floor_line(bld_name, str(e.get("room", "")), floor_no)
	if loc_line != "":
		vb.add_child(_make_label(loc_line, 16, C_AMBER if floor_no > 0 else C_TEXT, true))

	var subj := str(e.get("subject", ""))
	if subj != "":
		vb.add_child(_make_label(subj, 16, C_MUTED))

	var grid_wrap: VBoxContainer = null
	var office := _resolve_office_for_entry(e)
	var o_info: Dictionary = office.get("info", {}) if office.get("info") is Dictionary else {}
	var card_grid := _build_card_floor_grid(office, o_info, str(e.get("room", "")))
	if card_grid != null:
		grid_wrap = VBoxContainer.new()
		grid_wrap.visible = false
		grid_wrap.add_child(card_grid)
		vb.add_child(grid_wrap)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 8)
	vb.add_child(btn_row)

	var btn_gps := _action_button("Show the Way", ICON_SEND, true, func():
		navigate_requested.emit(e, "waynavi"))
	btn_gps.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_gps.custom_minimum_size.y = 50
	btn_row.add_child(btn_gps)

	var btn_360 := _action_button("360°", ICON_COMPASS, false, func():
		navigate_requested.emit(e, "wayfinder"))
	btn_360.custom_minimum_size = Vector2(82, 50)
	btn_row.add_child(btn_360)

	if grid_wrap != null:
		var btn_grid: Button = null
		btn_grid = _action_button("Floors", null, false, func():
			grid_wrap.visible = not grid_wrap.visible
			btn_grid.text = "Hide" if grid_wrap.visible else "Floors")
		btn_grid.custom_minimum_size = Vector2(74, 50)
		btn_row.add_child(btn_grid)

	var btn_edit := _action_button("Edit", null, false, func():
		_open_editor(e))
	btn_edit.custom_minimum_size = Vector2(64, 50)
	btn_row.add_child(btn_edit)

	return card


func _build_empty_state() -> PanelContainer:
	var card := PanelContainer.new()
	var st := _card_style(C_CARD_ALT, 24, C_BORDER)
	st.set_content_margin_all(28)
	card.add_theme_stylebox_override("panel", st)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(vb)

	var icon := TextureRect.new()
	icon.texture = ICON_CALENDAR
	icon.custom_minimum_size = Vector2(48, 48)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	icon.modulate = C_ACCENT
	vb.add_child(icon)

	var title := _make_label("No Classes Scheduled Yet", 21, C_TEXT, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(title)

	var desc := _make_label("Add the rooms and times you use so WayQuest can guide you straight to your next class.", 16, C_MUTED)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(desc)

	var add_btn := _action_button("Add Your First Class", ICON_PLUS, true, func():
		_open_editor({}))
	add_btn.custom_minimum_size = Vector2(0, 58)
	vb.add_child(add_btn)

	var code_btn := _action_button("Have a Class Code? Enter Code", ICON_CALENDAR, false, func():
		_open_code_modal())
	code_btn.custom_minimum_size = Vector2(0, 56)
	vb.add_child(code_btn)

	return card


func _confirm_delete_entry(e: Dictionary) -> void:
	_close_confirm()

	_confirm_overlay = ColorRect.new()
	_confirm_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
	_confirm_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_confirm_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_confirm_overlay.add_child(center)

	var w := minf(size.x - 48.0, 480.0) if size.x > 48.0 else 480.0
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(w, 0.0)
	var st := _card_style(Color(0.075, 0.11, 0.18, 0.99), 24, C_BORDER)
	st.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", st)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	panel.add_child(vb)

	vb.add_child(_make_label("Remove Class?", 20, C_TEXT, true))

	var bld := str(e.get("building", "")).strip_edges()
	var rm := str(e.get("room", "")).strip_edges()
	var loc := bld if bld != "" else rm
	if bld != "" and rm != "" and rm.to_lower() != bld.to_lower():
		var disp_rm := ("Room " + rm) if rm.is_valid_int() else rm
		loc = "%s (%s)" % [bld, disp_rm]
	var time_str := StudentSchedule.format_time_12h(int(e.get("hour", 8)), int(e.get("minute", 0)))
	var msg := _make_label("Are you sure you want to remove %s at %s from your schedule?" % [loc, time_str], 16, C_MUTED)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(msg)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	vb.add_child(row)

	var btn_cancel := _action_button("Cancel", null, false, _close_confirm)
	btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(btn_cancel)

	var btn_remove := _action_button("Remove", null, false, func():
		StudentSchedule.delete_entry(str(e.get("id", "")))
		_close_confirm()
		refresh())
	btn_remove.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var danger_st := _card_style(C_DANGER, 18, Color("f87171"))
	danger_st.content_margin_left = 12
	danger_st.content_margin_right = 12
	danger_st.content_margin_top = 10
	danger_st.content_margin_bottom = 10
	btn_remove.add_theme_stylebox_override("normal", danger_st)
	btn_remove.add_theme_stylebox_override("hover", danger_st)
	btn_remove.add_theme_stylebox_override("pressed", danger_st)
	btn_remove.add_theme_color_override("font_color", Color.WHITE)
	btn_remove.add_theme_color_override("font_hover_color", Color.WHITE)
	btn_remove.add_theme_color_override("font_pressed_color", Color.WHITE)
	row.add_child(btn_remove)


func _close_confirm() -> void:
	if is_instance_valid(_confirm_overlay):
		_confirm_overlay.queue_free()
		_confirm_overlay = null


func _open_code_modal() -> void:
	_close_code_modal()

	_code_overlay = ColorRect.new()
	_code_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
	_code_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_code_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_code_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_code_overlay.add_child(center)

	var w := minf(size.x - 36.0, 540.0) if size.x > 36.0 else 540.0
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(w, 0.0)
	var st := _card_style(Color(0.075, 0.11, 0.18, 0.99), 26, C_BORDER)
	st.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", st)
	center.add_child(panel)

	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 12)
	panel.add_child(vb)

	var hdr := HBoxContainer.new()
	vb.add_child(hdr)
	var hdr_lbl := _make_label("ENTER CLASS CODE", 20, C_TEXT, true)
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hdr_lbl)
	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.theme_type_variation = &"IconButton"
	close_btn.icon = ICON_CLOSE
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func():
		Global.play_click()
		_close_code_modal())
	hdr.add_child(close_btn)

	vb.add_child(_make_label("Ask your teacher for the 6-character class code from wayquest.site/teacher", 14, C_MUTED))

	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 10)
	vb.add_child(input_row)

	var code_input := LineEdit.new()
	code_input.placeholder_text = "e.g. 7K4M9P"
	code_input.max_length = 12
	code_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_input.custom_minimum_size = Vector2(0, 54)
	_style_line_edit(code_input)
	input_row.add_child(code_input)

	var status_lbl := _make_label("", 14, C_MUTED)
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.visible = false
	vb.add_child(status_lbl)

	var preview_scroll := ScrollContainer.new()
	preview_scroll.custom_minimum_size = Vector2(0, 220)
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview_scroll.visible = false
	vb.add_child(preview_scroll)

	var preview_box := VBoxContainer.new()
	preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_box.add_theme_constant_override("separation", 8)
	preview_scroll.add_child(preview_box)

	var import_row := HBoxContainer.new()
	import_row.add_theme_constant_override("separation", 10)
	import_row.visible = false
	vb.add_child(import_row)

	var fetched_items: Array = []

	var btn_replace := _action_button("Replace Schedule", null, true, func():
		StudentSchedule.import_pack(fetched_items, true)
		_close_code_modal()
		refresh())
	btn_replace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_row.add_child(btn_replace)

	var btn_merge := _action_button("Add to Mine", null, false, func():
		StudentSchedule.import_pack(fetched_items, false)
		_close_code_modal()
		refresh())
	btn_merge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	import_row.add_child(btn_merge)

	var do_lookup := func() -> void:
		var code := code_input.text.strip_edges().to_upper()
		code_input.text = code
		if code == "":
			status_lbl.text = "Please enter a class code."
			status_lbl.add_theme_color_override("font_color", Color("f87171"))
			status_lbl.visible = true
			return
		status_lbl.text = "Looking up %s..." % code
		status_lbl.add_theme_color_override("font_color", C_MUTED)
		status_lbl.visible = true
		preview_scroll.visible = false
		import_row.visible = false
		fetched_items.clear()

		if is_instance_valid(_code_http):
			_code_http.queue_free()
		_code_http = HTTPRequest.new()
		_code_http.timeout = 10.0
		_code_overlay.add_child(_code_http)
		_code_http.request_completed.connect(func(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray):
			if not is_instance_valid(_code_overlay):
				return
			if result != HTTPRequest.RESULT_SUCCESS:
				status_lbl.text = "Could not reach server. Check your internet connection."
				status_lbl.add_theme_color_override("font_color", Color("f87171"))
				return
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if not (parsed is Dictionary) or not bool(parsed.get("ok", false)) or response_code >= 400:
				var err_msg := str(parsed.get("error", "Class code not found.")) if parsed is Dictionary else "Class code not found."
				status_lbl.text = err_msg
				status_lbl.add_theme_color_override("font_color", Color("f87171"))
				return

			var pack: Dictionary = parsed.get("pack", {})
			var raw_items: Array = parsed.get("items", [])
			for c in preview_box.get_children():
				c.queue_free()

			var resolved := _resolve_imported_items(raw_items)
			fetched_items.assign(resolved)
			var cls_name := str(pack.get("class_name", code))
			var adv := str(pack.get("adviser_name", ""))
			status_lbl.text = "%s%s — %d classes" % [cls_name, (" (" + adv + ")") if adv != "" else "", fetched_items.size()]
			status_lbl.add_theme_color_override("font_color", C_ACCENT)

			for it in fetched_items:
				var row_lbl := _make_label(
					"%s  •  %s" % [StudentSchedule.format_time_12h(int(it["hour"]), int(it["minute"])), StudentSchedule.format_location(it)],
					15, C_TEXT, true)
				row_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				preview_box.add_child(row_lbl)
				var sub_txt := StudentSchedule.format_days(it.get("days", []))
				if str(it.get("subject", "")) != "":
					sub_txt += "  •  " + str(it["subject"])
				preview_box.add_child(_make_label(sub_txt, 13, C_MUTED))

			preview_scroll.visible = not fetched_items.is_empty()
			import_row.visible = not fetched_items.is_empty())
		var url := Global.api_base_url + "backend/api_class_schedule.php?action=fetch&code=" + code.uri_encode()
		if _code_http.request(url) != OK:
			status_lbl.text = "Failed to start request."
			status_lbl.add_theme_color_override("font_color", Color("f87171"))

	var btn_lookup := _action_button("Look Up", null, true, do_lookup)
	btn_lookup.custom_minimum_size = Vector2(110, 54)
	input_row.add_child(btn_lookup)
	code_input.text_submitted.connect(func(_t: String): do_lookup.call())


func _close_code_modal() -> void:
	if is_instance_valid(_code_overlay):
		_code_overlay.queue_free()
		_code_overlay = null


func _resolve_imported_items(raw_items: Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for raw in raw_items:
		if not (raw is Dictionary):
			continue
		var app_id := str(raw.get("building_app_id", "")).strip_edges()
		var bld_name := str(raw.get("building_name", "")).strip_edges()
		var rm := str(raw.get("room", "")).strip_edges()
		var fl := int(raw.get("floor", 0))
		var office := _find_office_by_id_or_name(app_id, "", bld_name)
		var oid := app_id
		var onode := ""
		if not office.is_empty():
			oid = str(office.get("id", app_id))
			onode = str(office.get("node", ""))
			if bld_name == "":
				bld_name = str(office.get("name", ""))
			if fl <= 0 and rm != "" and office.get("info") is Dictionary:
				var hit := CampusData.find_room_floor(office["info"], rm)
				if not hit.is_empty():
					fl = int(hit["floor"])
		out.append({
			"building": bld_name,
			"room": rm,
			"floor": fl,
			"subject": str(raw.get("subject", "")).strip_edges(),
			"days": raw.get("days", ["Mon", "Tue", "Wed", "Thu", "Fri"]),
			"hour": int(raw.get("hour", 8)),
			"minute": int(raw.get("minute", 0)),
			"office_id": oid,
			"office_node": onode,
		})
	return out


# ----------------------------------------------------------------- editor --

func _open_editor(entry: Dictionary) -> void:
	if is_instance_valid(_modal_overlay):
		_modal_overlay.queue_free()

	_editing_id = str(entry.get("id", ""))
	_selected_office_id = str(entry.get("office_id", ""))
	_selected_office_node = str(entry.get("office_node", ""))
	_selected_office_info = {}
	_selected_section_offices.clear()
	_selected_building_name = ""
	_detected_floor = int(entry.get("floor", 0))

	var initial_building := str(entry.get("building", ""))
	var initial_room := str(entry.get("room", ""))
	if initial_building == "" and initial_room != "":
		initial_building = initial_room
		initial_room = ""
	_selected_room = initial_room
	_selected_building_name = initial_building
	var input_building_text := initial_building
	if initial_building != "":
		var matched := _find_office_by_id_or_name(_selected_office_id, _selected_office_node, initial_building)
		if not matched.is_empty():
			_selected_office_id = str(matched.get("id", ""))
			_selected_office_node = str(matched.get("node", ""))
			_selected_office_info = matched.get("info", {}) if matched.get("info") is Dictionary else {}
			_selected_building_name = str(matched.get("name", ""))
			if campus_data != null:
				_selected_section_offices = campus_data.section_offices_for(matched)
				if _selected_section_offices.size() > 1:
					input_building_text = CampusData.section_key_for_name(_selected_building_name)

	var h24 := int(entry.get("hour", 8))
	_is_pm = h24 >= 12
	_hour_12 = h24 % 12
	if _hour_12 == 0:
		_hour_12 = 12
	_minute = int(entry.get("minute", 0))

	_modal_overlay = ColorRect.new()
	_modal_overlay.color = Color(0.02, 0.04, 0.08, 0.78)
	_modal_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_overlay)

	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_overlay.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(minf(size.x - 36.0, 580.0), 0.0)
	var st := _card_style(Color(0.075, 0.11, 0.18, 0.99), 26, C_BORDER)
	st.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel", st)
	center.add_child(panel)

	var outer_vb := VBoxContainer.new()
	outer_vb.add_theme_constant_override("separation", 12)
	panel.add_child(outer_vb)

	# Modal header
	var hdr := HBoxContainer.new()
	outer_vb.add_child(hdr)
	var hdr_lbl := _make_label("EDIT CLASS" if _editing_id != "" else "ADD CLASS", 20, C_TEXT, true)
	hdr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(hdr_lbl)
	var close_btn := Button.new()
	close_btn.custom_minimum_size = Vector2(44, 44)
	close_btn.theme_type_variation = &"IconButton"
	close_btn.icon = ICON_CLOSE
	close_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	close_btn.pressed.connect(func():
		Global.play_click()
		_close_editor())
	hdr.add_child(close_btn)

	var form_scroll := ScrollContainer.new()
	form_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	form_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var vp_h := get_viewport_rect().size.y if get_viewport_rect().size.y > 0.0 else 1152.0
	form_scroll.custom_minimum_size = Vector2(0, minf(vp_h * 0.62, 620.0))
	outer_vb.add_child(form_scroll)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 12)
	form_scroll.add_child(vb)

	# Building input + autocomplete
	vb.add_child(_make_label("Building", 15, C_MUTED, true))
	_building_input = LineEdit.new()
	_building_input.placeholder_text = "Search building..."
	_building_input.text = input_building_text
	_building_input.clear_button_enabled = true
	_building_input.custom_minimum_size = Vector2(0, 56)
	_style_line_edit(_building_input)
	_building_input.text_changed.connect(_on_building_query_changed)
	vb.add_child(_building_input)

	_suggestions_panel = PanelContainer.new()
	var sug_st := _card_style(C_CHIP, 16, C_BORDER)
	sug_st.set_content_margin_all(6)
	_suggestions_panel.add_theme_stylebox_override("panel", sug_st)
	_suggestions_panel.visible = false
	vb.add_child(_suggestions_panel)

	var sug_scroll := ScrollContainer.new()
	sug_scroll.custom_minimum_size = Vector2(0, 140)
	sug_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_suggestions_panel.add_child(sug_scroll)

	_suggestions_box = VBoxContainer.new()
	_suggestions_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_suggestions_box.add_theme_constant_override("separation", 4)
	sug_scroll.add_child(_suggestions_box)

	_floor_grid_wrap = VBoxContainer.new()
	_floor_grid_wrap.add_theme_constant_override("separation", 6)
	_floor_grid_wrap.visible = false
	vb.add_child(_floor_grid_wrap)
	_floor_grid_wrap.add_child(_make_label("Building Floor Layout", 14, C_MUTED, true))
	_floor_grid = BuildingFloorGrid.new()
	_floor_grid.office_room_selected.connect(func(office: Dictionary, room_name: String, floor_no: int):
		_selected_office_id = str(office.get("id", ""))
		_selected_office_node = str(office.get("node", ""))
		_selected_office_info = office.get("info", {}) if office.get("info") is Dictionary else {}
		_selected_building_name = str(office.get("name", ""))
		_selected_room = room_name
		_detected_floor = floor_no)
	_floor_grid.room_selected.connect(func(room_name: String, floor_no: int):
		_selected_room = room_name
		_detected_floor = floor_no)
	_floor_grid_wrap.add_child(_floor_grid)

	_update_floor_lookup()
	_refresh_editor_floor_grid()

	# Subject input (optional)
	vb.add_child(_make_label("Subject / Class Name (optional)", 15, C_MUTED, true))
	_subject_input = LineEdit.new()
	_subject_input.placeholder_text = "e.g. Math 101, Computer Lab"
	_subject_input.text = str(entry.get("subject", ""))
	_subject_input.clear_button_enabled = true
	_subject_input.custom_minimum_size = Vector2(0, 54)
	_style_line_edit(_subject_input)
	vb.add_child(_subject_input)

	# Time picker
	vb.add_child(_make_label("Time", 15, C_MUTED, true))
	var time_row := HBoxContainer.new()
	time_row.add_theme_constant_override("separation", 10)
	time_row.alignment = BoxContainer.ALIGNMENT_CENTER
	vb.add_child(time_row)

	var h_minus := _stepper_btn("-", func(): _step_hour(-1))
	_hour_lbl = _make_label("08", 24, C_TEXT, true)
	_hour_lbl.custom_minimum_size = Vector2(46, 0)
	_hour_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var h_plus := _stepper_btn("+", func(): _step_hour(1))

	var colon := _make_label(":", 24, C_MUTED, true)

	var m_minus := _stepper_btn("-", func(): _step_minute(-5))
	_min_lbl = _make_label("00", 24, C_TEXT, true)
	_min_lbl.custom_minimum_size = Vector2(46, 0)
	_min_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var m_plus := _stepper_btn("+", func(): _step_minute(5))

	_ampm_btn = Button.new()
	_ampm_btn.custom_minimum_size = Vector2(76, 52)
	_ampm_btn.add_theme_font_size_override("font_size", 18)
	_ampm_btn.pressed.connect(func():
		Global.play_click()
		_is_pm = not _is_pm
		_refresh_time_labels())

	for w in [h_minus, _hour_lbl, h_plus, colon, m_minus, _min_lbl, m_plus, _ampm_btn]:
		time_row.add_child(w)
	_refresh_time_labels()

	# Days of week
	var days_hdr := HBoxContainer.new()
	days_hdr.add_theme_constant_override("separation", 8)
	vb.add_child(days_hdr)
	var d_lbl := _make_label("Days", 15, C_MUTED, true)
	d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	days_hdr.add_child(d_lbl)

	var btn_wkdays := _chip_button("Weekdays", func():
		_set_days(["Mon", "Tue", "Wed", "Thu", "Fri"]))
	var btn_daily := _chip_button("Daily", func():
		_set_days(StudentSchedule.DAY_ORDER.duplicate()))
	days_hdr.add_child(btn_wkdays)
	days_hdr.add_child(btn_daily)

	var days_row := HBoxContainer.new()
	days_row.add_theme_constant_override("separation", 6)
	vb.add_child(days_row)

	var initial_days: Array = entry.get("days", ["Mon", "Tue", "Wed", "Thu", "Fri"]) if entry.has("days") else ["Mon", "Tue", "Wed", "Thu", "Fri"]
	_day_buttons.clear()
	for d_name in StudentSchedule.DAY_ORDER:
		var db := Button.new()
		db.text = d_name.substr(0, 2)
		db.toggle_mode = true
		db.button_pressed = initial_days.has(d_name)
		db.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		db.custom_minimum_size = Vector2(0, 48)
		db.add_theme_font_size_override("font_size", 15)
		db.toggled.connect(func(_on: bool): _style_day_button(db))
		_style_day_button(db)
		days_row.add_child(db)
		_day_buttons[d_name] = db

	_form_error = _make_label("", 15, Color("f87171"))
	_form_error.visible = false
	outer_vb.add_child(_form_error)

	# Save / Cancel
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	outer_vb.add_child(footer)

	var btn_cancel := _action_button("Cancel", null, false, func():
		_close_editor())
	btn_cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(btn_cancel)

	var btn_save := _action_button("Save Class", null, true, _on_save_pressed)
	btn_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(btn_save)


func _close_editor() -> void:
	if is_instance_valid(_modal_overlay):
		_modal_overlay.queue_free()
		_modal_overlay = null


func _find_time_conflict(hour24: int, minute: int, days: Array[String], ignore_id: String = "") -> Dictionary:
	for ex in StudentSchedule.load_entries():
		if ignore_id != "" and str(ex.get("id", "")) == ignore_id:
			continue
		if int(ex.get("hour", -1)) != hour24 or int(ex.get("minute", -1)) != minute:
			continue
		var ex_days: Array = ex.get("days", [])
		for d in days:
			if ex_days.has(d):
				return ex
	return {}


func _on_building_query_changed(query: String) -> void:
	_selected_office_id = ""
	_selected_office_node = ""
	_selected_office_info = {}
	_selected_section_offices.clear()
	_selected_building_name = ""
	_selected_room = ""
	_detected_floor = 0
	for c in _suggestions_box.get_children():
		c.queue_free()

	var q := query.strip_edges()
	if q == "" or campus_data == null:
		_suggestions_panel.visible = false
		_update_floor_lookup()
		_refresh_editor_floor_grid()
		return

	var matches := campus_data.search(q, 12)
	if matches.is_empty():
		_suggestions_panel.visible = false
		_update_floor_lookup()
		_refresh_editor_floor_grid()
		return

	var seen_sections: Dictionary = {}
	for o in matches:
		var o_name := str(o.get("name", ""))
		var sec_offices: Array[Dictionary] = campus_data.section_offices_for(o)
		var is_multi := sec_offices.size() > 1
		var sec_label := CampusData.section_key_for_name(o_name) if is_multi else o_name
		var dedup_key := ("sec:" + sec_label.to_lower()) if is_multi else ("id:" + str(o.get("id", "")) + "|" + o_name.to_lower())
		if seen_sections.has(dedup_key):
			continue
		seen_sections[dedup_key] = true

		var btn := Button.new()
		btn.text = sec_label
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 48)
		btn.add_theme_font_size_override("font_size", 16)
		btn.pressed.connect(func():
			Global.play_click()
			_building_input.text = sec_label
			_selected_section_offices = sec_offices
			_selected_room = ""
			_detected_floor = 0
			_suggestions_panel.visible = false

			var matched_sub: Dictionary = {}
			var direct_hit: Dictionary = {}
			for sub in sec_offices:
				var sub_info: Dictionary = sub.get("info", {}) if sub.get("info") is Dictionary else {}
				var hit := CampusData.find_room_floor(sub_info, q)
				if not hit.is_empty():
					matched_sub = sub
					direct_hit = hit
					break

			var chosen: Dictionary = matched_sub if not matched_sub.is_empty() else (sec_offices[0] if not sec_offices.is_empty() else o)
			_selected_office_id = str(chosen.get("id", ""))
			_selected_office_node = str(chosen.get("node", ""))
			_selected_office_info = chosen.get("info", {}) if chosen.get("info") is Dictionary else {}
			_selected_building_name = str(chosen.get("name", ""))
			if not direct_hit.is_empty():
				_selected_room = str(direct_hit["room"])
				_detected_floor = int(direct_hit["floor"])
			_refresh_editor_floor_grid())
		_suggestions_box.add_child(btn)

	_suggestions_panel.visible = true
	_update_floor_lookup()
	_refresh_editor_floor_grid()


func _update_floor_lookup() -> void:
	_detected_floor = 0

	# Try matching building or section by name if user typed it manually without tapping a suggestion
	var auto_matched_building := false
	if _selected_office_info.is_empty() and _selected_section_offices.is_empty() and is_instance_valid(_building_input) and campus_data != null:
		var b_txt := _building_input.text.strip_edges()
		if b_txt != "":
			var sec_match := campus_data.section_offices_by_key(b_txt)
			if sec_match.size() > 1 and b_txt.to_lower() == CampusData.section_key_for_name(b_txt).to_lower():
				_selected_section_offices = sec_match
				var first_sub := sec_match[0]
				_selected_office_id = str(first_sub.get("id", ""))
				_selected_office_node = str(first_sub.get("node", ""))
				_selected_office_info = first_sub.get("info", {}) if first_sub.get("info") is Dictionary else {}
				_selected_building_name = str(first_sub.get("name", ""))
				auto_matched_building = true
			else:
				var m := _find_office_by_id_or_name("", "", b_txt)
				if not m.is_empty() and str(m.get("name", "")).to_lower() == b_txt.to_lower():
					_selected_office_id = str(m.get("id", ""))
					_selected_office_node = str(m.get("node", ""))
					_selected_office_info = m.get("info", {}) if m.get("info") is Dictionary else {}
					_selected_building_name = str(m.get("name", ""))
					_selected_section_offices = campus_data.section_offices_for(m)
					auto_matched_building = true

	if _selected_room != "":
		if not _selected_office_info.is_empty():
			var hit := CampusData.find_room_floor(_selected_office_info, _selected_room)
			if not hit.is_empty():
				_detected_floor = int(hit["floor"])
		if _detected_floor == 0:
			for sub in _selected_section_offices:
				var sub_info: Dictionary = sub.get("info", {}) if sub.get("info") is Dictionary else {}
				var hit := CampusData.find_room_floor(sub_info, _selected_room)
				if not hit.is_empty():
					_selected_office_id = str(sub.get("id", ""))
					_selected_office_node = str(sub.get("node", ""))
					_selected_office_info = sub_info
					_selected_building_name = str(sub.get("name", ""))
					_detected_floor = int(hit["floor"])
					break

	if auto_matched_building:
		_refresh_editor_floor_grid()
	elif is_instance_valid(_floor_grid) and is_instance_valid(_floor_grid_wrap) and _floor_grid_wrap.visible:
		_floor_grid.set_highlighted_office_room(_selected_office_id, _selected_room)


func _refresh_editor_floor_grid() -> void:
	if not is_instance_valid(_floor_grid_wrap) or not is_instance_valid(_floor_grid):
		return
	if _selected_section_offices.size() > 1:
		_floor_grid_wrap.visible = true
		_floor_grid.configure_section(_selected_section_offices, _selected_office_id, _selected_room, true, true)
	elif BuildingFloorGrid.can_visualize(_selected_office_info):
		_floor_grid_wrap.visible = true
		_floor_grid.configure(_selected_office_info, _selected_room, true, true)
	else:
		_floor_grid_wrap.visible = false


func _build_card_floor_grid(office: Dictionary, o_info: Dictionary, room_name: String) -> BuildingFloorGrid:
	var sec_offices: Array[Dictionary] = []
	if not office.is_empty() and campus_data != null:
		sec_offices = campus_data.section_offices_for(office)
	if sec_offices.size() > 1:
		var grid := BuildingFloorGrid.new()
		grid.configure_section(sec_offices, str(office.get("id", "")), room_name, false, true)
		return grid
	if BuildingFloorGrid.can_visualize(o_info):
		var grid := BuildingFloorGrid.new()
		grid.configure(o_info, room_name, false, true)
		return grid
	return null


func _resolve_office_for_entry(e: Dictionary) -> Dictionary:
	var bld_name := str(e.get("building", "")).strip_edges()
	if bld_name == "":
		bld_name = str(e.get("room", "")).strip_edges()
	return _find_office_by_id_or_name(str(e.get("office_id", "")), str(e.get("office_node", "")), bld_name)


func _format_room_floor_line(bld_name: String, room_part: String, floor_no: int) -> String:
	var rm := room_part.strip_edges()
	var loc_parts: PackedStringArray = []
	if rm != "" and rm.to_lower() != bld_name.to_lower():
		loc_parts.append(("Room " + rm) if rm.is_valid_int() else rm)
	if floor_no > 0:
		loc_parts.append(CampusData.format_floor_ordinal(floor_no))
	return "  •  ".join(loc_parts)


func _find_office_by_id_or_name(oid: String, onode: String, bld_name: String) -> Dictionary:
	if campus_data == null:
		return {}
	if oid != "" or onode != "":
		for o in campus_data.offices:
			if (oid != "" and str(o.get("id", "")) == oid) or (onode != "" and str(o.get("node", "")) == onode):
				return o
	if bld_name != "":
		var matches := campus_data.search(bld_name, 1)
		if not matches.is_empty():
			return matches[0]
	return {}


func _step_hour(delta: int) -> void:
	Global.play_click()
	_hour_12 = ((_hour_12 - 1 + delta) % 12 + 12) % 12 + 1
	_refresh_time_labels()


func _step_minute(delta: int) -> void:
	Global.play_click()
	_minute = ((_minute + delta) % 60 + 60) % 60
	_refresh_time_labels()


func _refresh_time_labels() -> void:
	if is_instance_valid(_hour_lbl):
		_hour_lbl.text = "%02d" % _hour_12
	if is_instance_valid(_min_lbl):
		_min_lbl.text = "%02d" % _minute
	if is_instance_valid(_ampm_btn):
		_ampm_btn.text = "PM" if _is_pm else "AM"


func _set_days(days: Array) -> void:
	Global.play_click()
	for d_name in _day_buttons:
		var db: Button = _day_buttons[d_name]
		db.button_pressed = days.has(d_name)
		_style_day_button(db)


func _on_save_pressed() -> void:
	var typed_building := _building_input.text.strip_edges()
	var room := _selected_room.strip_edges()
	if typed_building == "":
		_form_error.text = "Please enter or pick a building."
		_form_error.visible = true
		return

	var chosen_days: Array[String] = []
	for d_name in StudentSchedule.DAY_ORDER:
		var db: Button = _day_buttons.get(d_name)
		if db and db.button_pressed:
			chosen_days.append(d_name)
	if chosen_days.is_empty():
		_form_error.text = "Pick at least one day."
		_form_error.visible = true
		return

	_update_floor_lookup()
	var building := _selected_building_name if _selected_building_name != "" else typed_building

	var h24 := _hour_12 % 12
	if _is_pm:
		h24 += 12

	var conflict := _find_time_conflict(h24, _minute, chosen_days, _editing_id)
	if not conflict.is_empty():
		var c_bld := str(conflict.get("building", ""))
		var c_rm := str(conflict.get("room", ""))
		var c_subj := str(conflict.get("subject", ""))
		var label := c_subj if c_subj != "" else (c_bld if c_bld != "" else c_rm)
		_form_error.text = "Time conflict with %s at %s." % [label, StudentSchedule.format_time_12h(h24, _minute)]
		_form_error.visible = true
		return

	var payload := {
		"building": building,
		"room": room,
		"floor": _detected_floor,
		"subject": _subject_input.text.strip_edges(),
		"days": chosen_days,
		"hour": h24,
		"minute": _minute,
		"office_id": _selected_office_id,
		"office_node": _selected_office_node,
	}
	if _editing_id != "":
		StudentSchedule.update_entry(_editing_id, payload)
	else:
		StudentSchedule.add_entry(payload)

	_close_editor()
	refresh()


# ----------------------------------------------------------------- helpers --

func _make_label(txt: String, sz: int, col: Color, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", sz)
	l.add_theme_color_override("font_color", col)
	if bold:
		var fv := FontVariation.new()
		fv.base_font = JAKARTA
		fv.variation_opentype = {2003265652: 700}
		l.add_theme_font_override("font", fv)
	return l


func _card_style(bg: Color, radius: int, border: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(radius)
	return st


func _action_button(txt: String, icon_tex: Texture2D, primary: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	if icon_tex != null:
		b.icon = icon_tex
		b.add_theme_constant_override("icon_max_width", 20)
	b.custom_minimum_size = Vector2(0, 52)
	b.add_theme_font_size_override("font_size", 16)
	var type_name := &"PrimaryButton" if primary else &"Button"
	if primary:
		b.theme_type_variation = &"PrimaryButton"
	_apply_compact_padding(b, type_name, 16 if primary else 12, 10)
	b.pressed.connect(func():
		Global.play_click()
		cb.call())
	return b


func _apply_compact_padding(b: Button, type_name: StringName, pad_h: int, pad_v: int) -> void:
	for state in ["normal", "hover", "pressed"]:
		var sb := THEME_RES.get_stylebox(state, type_name)
		if sb is StyleBoxFlat:
			var dup := sb.duplicate() as StyleBoxFlat
			dup.content_margin_left = pad_h
			dup.content_margin_right = pad_h
			dup.content_margin_top = pad_v
			dup.content_margin_bottom = pad_v
			b.add_theme_stylebox_override(state, dup)


func _stepper_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(52, 52)
	b.add_theme_font_size_override("font_size", 22)
	b.pressed.connect(cb)
	return b


func _chip_button(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = Vector2(0, 36)
	b.add_theme_font_size_override("font_size", 13)
	b.pressed.connect(cb)
	return b


func _style_day_button(b: Button) -> void:
	var on := b.button_pressed
	var st := _card_style(C_PRIMARY if on else C_CHIP, 12, C_ACCENT if on else C_BORDER)
	st.content_margin_left = 4
	st.content_margin_right = 4
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("pressed", st)
	b.add_theme_stylebox_override("hover", st)
	b.add_theme_color_override("font_color", Color.WHITE if on else C_MUTED)
	b.add_theme_color_override("font_pressed_color", Color.WHITE)


func _style_line_edit(le: LineEdit) -> void:
	le.add_theme_font_size_override("font_size", 18)
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("font_placeholder_color", C_MUTED)
	var st := _card_style(C_CHIP, 16, C_BORDER)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	le.add_theme_stylebox_override("normal", st)
	var focus := st.duplicate() as StyleBoxFlat
	focus.border_color = C_ACCENT
	le.add_theme_stylebox_override("focus", focus)
