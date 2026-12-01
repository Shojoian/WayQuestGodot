class_name BuildingFloorGrid
extends VBoxContainer
## Cross-section building diagram showing floors stacked bottom-to-top (1F at
## the bottom, top floor at the top) with boxed rooms per floor and merged spans
## for wide spaces. Supports both single-building layouts and multi-building
## sections (e.g., MAPEH, English, Science).

signal room_selected(room_name: String, floor_no: int)
signal office_room_selected(office: Dictionary, room_name: String, floor_no: int)

const JAKARTA := preload("res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf")

const C_FRAME_BG := Color(0.055, 0.082, 0.14, 0.98)
const C_FRAME_BORDER := Color(0.28, 0.35, 0.45, 0.95)
const C_SLAB := Color(0.32, 0.4, 0.52, 0.9)
const C_WALL := Color(0.22, 0.28, 0.38, 0.9)
const C_CELL_BG := Color(0.118, 0.161, 0.231, 0.96)
const C_CELL_BORDER := Color(0.24, 0.31, 0.42, 0.9)
const C_CELL_HOVER := Color(0.165, 0.224, 0.318, 0.98)
const C_CELL_EMPTY := Color(0.075, 0.106, 0.173, 0.65)
const C_ACTIVE_BG := Color("15803d")
const C_ACTIVE_BORDER := Color("4ade80")
const C_TEXT := Color("e2e8f0")
const C_MUTED := Color("94a3b8")
const C_AMBER := Color("f0a02a")

var _info: Dictionary = {}
var _section_offices: Array[Dictionary] = []
var _office_map: Dictionary = {}
var _office_order: Array[String] = []
var _active_office_id: String = ""
var _selectable: bool = true
var _compact: bool = false
var _cell_entries: Array[Dictionary] = []
var _floor_labels: Dictionary = {}
var _building_headers: Dictionary = {}
var _status_label: Label = null
var _bold_font: FontVariation = null
var _reg_font: FontVariation = null


static func can_visualize(info: Dictionary) -> bool:
	return not CampusData.build_floor_rows(info).is_empty()


func configure(info: Dictionary, highlight_room: String = "", selectable: bool = true, compact: bool = false) -> void:
	_reset_state(selectable, compact)
	_info = info.duplicate(true)
	if CampusData.build_floor_rows(_info).is_empty():
		return

	add_theme_constant_override("separation", 6)
	_office_map["__single__"] = {"office": {}, "info": _info}
	_office_order.append("__single__")

	var frame := _build_building_frame(_info, {}, "__single__")
	if frame != null:
		add_child(frame)

	_add_status_label()
	set_highlighted_office_room("", highlight_room)


func configure_section(offices: Array[Dictionary], active_office_id: String = "", highlight_room: String = "", selectable: bool = true, compact: bool = false) -> void:
	_reset_state(selectable, compact)
	_active_office_id = active_office_id.strip_edges()

	var valid: Array[Dictionary] = []
	for o in offices:
		var o_info: Dictionary = o.get("info", {}) if o.get("info") is Dictionary else {}
		if can_visualize(o_info):
			valid.append(o)

	if valid.is_empty():
		return

	_section_offices = valid.duplicate(true)
	if valid.size() == 1:
		var single := valid[0]
		var s_info: Dictionary = single.get("info", {}) if single.get("info") is Dictionary else {}
		_info = s_info.duplicate(true)
		var skey := _office_key(single, 0)
		_office_map[skey] = {"office": single, "info": s_info}
		_office_order.append(skey)
		add_theme_constant_override("separation", 6)
		var frame := _build_building_frame(s_info, single, skey)
		if frame != null:
			add_child(frame)
		_add_status_label()
		set_highlighted_office_room(active_office_id, highlight_room)
		return

	add_theme_constant_override("separation", 8 if _compact else 10)
	for i in valid.size():
		var o := valid[i]
		var o_info: Dictionary = o.get("info", {}) if o.get("info") is Dictionary else {}
		var o_key := _office_key(o, i)
		_office_map[o_key] = {"office": o, "info": o_info}
		_office_order.append(o_key)

		var grid_wrap := VBoxContainer.new()
		grid_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid_wrap.add_theme_constant_override("separation", 4)
		add_child(grid_wrap)

		var hdr := HBoxContainer.new()
		hdr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hdr.add_theme_constant_override("separation", 8)
		grid_wrap.add_child(hdr)

		var bld_lbl := Label.new()
		bld_lbl.text = str(o.get("name", ""))
		bld_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bld_lbl.clip_text = true
		bld_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		bld_lbl.add_theme_font_override("font", _get_font(true))
		bld_lbl.add_theme_font_size_override("font_size", 13 if _compact else 14)
		bld_lbl.add_theme_color_override("font_color", C_TEXT)
		hdr.add_child(bld_lbl)
		_building_headers[o_key] = bld_lbl

		var rng := CampusData.room_range_subtitle(o_info)
		if rng != "":
			var rng_lbl := Label.new()
			rng_lbl.text = rng
			rng_lbl.add_theme_font_override("font", _get_font(false))
			rng_lbl.add_theme_font_size_override("font_size", 12)
			rng_lbl.add_theme_color_override("font_color", C_MUTED)
			hdr.add_child(rng_lbl)

		var frame := _build_building_frame(o_info, o, o_key)
		if frame != null:
			grid_wrap.add_child(frame)

	_add_status_label()
	set_highlighted_office_room(active_office_id, highlight_room)


func set_highlighted_room(room_name: String) -> void:
	set_highlighted_office_room(_active_office_id, room_name)


func set_highlighted_office_room(office_id: String, room_name: String) -> void:
	_active_office_id = office_id.strip_edges()
	var target_office_key := ""
	var target_room := ""
	var target_floor := 0
	var q := room_name.strip_edges()

	if q != "":
		# 1. Prefer the specified office when disambiguating identical room numbers (e.g. TLE 1 vs TLE 2 Room 101)
		var preferred_key := _find_key_for_office_id(_active_office_id)
		if preferred_key != "" and _office_map.has(preferred_key):
			var p_info: Dictionary = _office_map[preferred_key]["info"]
			var hit := CampusData.find_room_floor(p_info, q)
			if not hit.is_empty():
				target_office_key = preferred_key
				target_room = str(hit["room"])
				target_floor = int(hit["floor"])

		# 2. Scan all offices in section order
		if target_room == "":
			for o_key in _office_order:
				var o_info: Dictionary = _office_map[o_key]["info"]
				var hit := CampusData.find_room_floor(o_info, q)
				if not hit.is_empty():
					target_office_key = o_key
					target_room = str(hit["room"])
					target_floor = int(hit["floor"])
					break

		# 3. Direct cell text fallback
		if target_room == "":
			var q_low := q.to_lower()
			for entry in _cell_entries:
				if str(entry["room"]).to_lower() == q_low:
					target_office_key = str(entry["office_key"])
					target_room = str(entry["room"])
					target_floor = int(entry["floor"])
					break

	var target_low := target_room.to_lower()
	for entry in _cell_entries:
		var btn: Button = entry["button"]
		var lbl: Label = entry["label"]
		var matched := (
			target_low != ""
			and str(entry["office_key"]) == target_office_key
			and str(entry["room"]).to_lower() == target_low
			and int(entry["floor"]) == target_floor
		)
		_apply_cell_style(btn, lbl, matched)

	for fl_key in _floor_labels:
		var fl_meta: Dictionary = _floor_labels[fl_key]
		var fl_lbl: Label = fl_meta["label"]
		var active_fl := (
			target_floor > 0
			and str(fl_meta["office_key"]) == target_office_key
			and int(fl_meta["floor"]) == target_floor
		)
		fl_lbl.add_theme_color_override("font_color", C_ACTIVE_BORDER if active_fl else C_AMBER)

	for o_key in _building_headers:
		var hdr_lbl: Label = _building_headers[o_key]
		var active_hdr := target_office_key != "" and str(o_key) == target_office_key
		hdr_lbl.add_theme_color_override("font_color", C_ACTIVE_BORDER if active_hdr else C_TEXT)

	if not is_instance_valid(_status_label):
		return
	if target_room != "" and target_floor > 0:
		var display_room := ("Room " + target_room) if target_room.is_valid_int() else target_room
		if _section_offices.size() > 1 and _office_map.has(target_office_key):
			var bld_name := str((_office_map[target_office_key]["office"] as Dictionary).get("name", ""))
			_status_label.text = "● %s  •  %s  •  %s" % [display_room, bld_name, CampusData.format_floor_ordinal(target_floor)]
		else:
			_status_label.text = "● %s  •  %s" % [display_room, CampusData.format_floor_ordinal(target_floor)]
		_status_label.add_theme_color_override("font_color", C_ACTIVE_BORDER)
		_status_label.visible = true
	elif _selectable:
		_status_label.text = "Tap a room in the layout to select it"
		_status_label.add_theme_color_override("font_color", C_MUTED)
		_status_label.visible = true
	else:
		_status_label.visible = false


func _reset_state(selectable: bool, compact: bool) -> void:
	_selectable = selectable
	_compact = compact
	_info = {}
	_section_offices.clear()
	_office_map.clear()
	_office_order.clear()
	_cell_entries.clear()
	_floor_labels.clear()
	_building_headers.clear()
	_status_label = null
	for c in get_children():
		c.queue_free()
	size_flags_horizontal = Control.SIZE_EXPAND_FILL


func _add_status_label() -> void:
	_status_label = Label.new()
	_status_label.add_theme_font_override("font", _get_font(true))
	_status_label.add_theme_font_size_override("font_size", 14)
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status_label)


func _office_key(o: Dictionary, idx: int) -> String:
	var oid := str(o.get("id", "")).strip_edges()
	if oid != "":
		return oid
	var onode := str(o.get("node", "")).strip_edges()
	if onode != "":
		return "%s_%d" % [onode, idx]
	return "idx_%d" % idx


func _find_key_for_office_id(office_id: String) -> String:
	if office_id == "":
		return ""
	if _office_map.has(office_id):
		return office_id
	for o_key in _office_order:
		var o: Dictionary = _office_map[o_key]["office"]
		if str(o.get("id", "")) == office_id or str(o.get("node", "")) == office_id:
			return o_key
	return ""


func _build_building_frame(info: Dictionary, office: Dictionary, office_key: String) -> Control:
	var rows := CampusData.build_floor_rows(info)
	if rows.is_empty():
		return null

	var frame := PanelContainer.new()
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var fst := StyleBoxFlat.new()
	fst.bg_color = C_FRAME_BG
	fst.border_color = C_FRAME_BORDER
	fst.border_width_left = 2
	fst.border_width_right = 2
	fst.border_width_bottom = 2
	fst.border_width_top = 4
	fst.corner_radius_top_left = 14
	fst.corner_radius_top_right = 14
	fst.corner_radius_bottom_left = 6
	fst.corner_radius_bottom_right = 6
	fst.set_content_margin_all(0)
	frame.add_theme_stylebox_override("panel", fst)

	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stack.add_theme_constant_override("separation", 0)
	frame.add_child(stack)

	var row_h := 42 if _compact else 48
	var pad_v := 6 if _compact else 8

	# Top floor at top, 1st floor at bottom.
	for idx in range(rows.size() - 1, -1, -1):
		var row: Dictionary = rows[idx]
		var floor_no := int(row["floor"])

		var margin := MarginContainer.new()
		margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 8)
		margin.add_theme_constant_override("margin_top", pad_v)
		margin.add_theme_constant_override("margin_bottom", pad_v)
		stack.add_child(margin)

		var hbox := HBoxContainer.new()
		hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hbox.add_theme_constant_override("separation", 8)
		margin.add_child(hbox)

		var fl_lbl := Label.new()
		fl_lbl.text = "%dF" % floor_no
		fl_lbl.custom_minimum_size = Vector2(36, 0)
		fl_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		fl_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		fl_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		fl_lbl.add_theme_font_override("font", _get_font(true))
		fl_lbl.add_theme_font_size_override("font_size", 14 if _compact else 15)
		fl_lbl.add_theme_color_override("font_color", C_AMBER)
		hbox.add_child(fl_lbl)
		_floor_labels["%s:%d" % [office_key, floor_no]] = {
			"label": fl_lbl,
			"office_key": office_key,
			"floor": floor_no,
		}

		var wall := ColorRect.new()
		wall.custom_minimum_size = Vector2(1, 0)
		wall.color = C_WALL
		wall.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hbox.add_child(wall)

		var rooms_row := HBoxContainer.new()
		rooms_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		rooms_row.add_theme_constant_override("separation", 6)
		hbox.add_child(rooms_row)

		for cell in row["cells"]:
			var span := maxi(1, int(cell.get("span", 1)))
			if bool(cell.get("empty", false)):
				var empty_box := Panel.new()
				empty_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				empty_box.size_flags_stretch_ratio = float(span)
				empty_box.custom_minimum_size = Vector2(0, row_h)
				empty_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
				var est := StyleBoxFlat.new()
				est.bg_color = C_CELL_EMPTY
				est.set_corner_radius_all(8)
				empty_box.add_theme_stylebox_override("panel", est)
				rooms_row.add_child(empty_box)
				continue

			var room_name := str(cell.get("room", ""))
			var btn := Button.new()
			btn.focus_mode = Control.FOCUS_NONE
			btn.clip_contents = true
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.size_flags_stretch_ratio = float(span)
			btn.custom_minimum_size = Vector2(0, row_h)
			btn.tooltip_text = "%s (%s)" % [room_name, CampusData.format_floor_ordinal(floor_no)]
			if not _selectable:
				btn.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var lbl := Label.new()
			lbl.text = room_name
			lbl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			lbl.offset_left = 4
			lbl.offset_right = -4
			lbl.offset_top = 4
			lbl.offset_bottom = -4
			lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			var nlen := room_name.length()
			if nlen <= 4:
				lbl.add_theme_font_override("font", _get_font(true))
				lbl.add_theme_font_size_override("font_size", 15 if _compact else 17)
			elif nlen <= 12:
				lbl.add_theme_font_override("font", _get_font(true))
				lbl.add_theme_font_size_override("font_size", 12 if _compact else 13)
			else:
				lbl.add_theme_font_override("font", _get_font(false))
				lbl.add_theme_font_size_override("font_size", 10 if _compact else 11)
				lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				lbl.max_lines_visible = 2
				lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
				lbl.clip_text = true
			btn.add_child(lbl)

			if _selectable:
				btn.pressed.connect(func():
					var g := get_node_or_null("/root/Global")
					if g and g.has_method("play_click"):
						g.play_click()
					set_highlighted_office_room(office_key, room_name)
					room_selected.emit(room_name, floor_no)
					if not office.is_empty():
						office_room_selected.emit(office, room_name, floor_no))

			rooms_row.add_child(btn)
			_cell_entries.append({
				"button": btn,
				"label": lbl,
				"room": room_name,
				"floor": floor_no,
				"office": office,
				"office_key": office_key,
			})

		if idx > 0:
			var slab := ColorRect.new()
			slab.custom_minimum_size = Vector2(0, 2)
			slab.color = C_SLAB
			slab.mouse_filter = Control.MOUSE_FILTER_IGNORE
			stack.add_child(slab)

	return frame


func _apply_cell_style(btn: Button, lbl: Label, active: bool) -> void:
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(8)
	st.set_border_width_all(2)
	if active:
		st.bg_color = C_ACTIVE_BG
		st.border_color = C_ACTIVE_BORDER
	else:
		st.bg_color = C_CELL_BG
		st.border_color = C_CELL_BORDER

	var hover := st.duplicate() as StyleBoxFlat
	if not active:
		hover.bg_color = C_CELL_HOVER
		hover.border_color = C_MUTED

	btn.add_theme_stylebox_override("normal", st)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", hover)
	lbl.add_theme_color_override("font_color", Color.WHITE if active else C_TEXT)


func _get_font(bold: bool) -> FontVariation:
	if bold:
		if _bold_font == null:
			_bold_font = FontVariation.new()
			_bold_font.base_font = JAKARTA
			_bold_font.variation_opentype = {2003265652: 700}
		return _bold_font
	if _reg_font == null:
		_reg_font = FontVariation.new()
		_reg_font.base_font = JAKARTA
		_reg_font.variation_opentype = {2003265652: 500}
	return _reg_font
