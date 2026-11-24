# Scripts/coc2/Coc25Finish.gd
# COC 2.5 only (quest 25): finish the network job. Survey the weak Wi-Fi at the far end of the room, set
# up the repeater, survey again, inspect the installation against the manufacturer's instructions (one
# fault to fix) and hand over a signed network installation report.
# Uses the WifiRepeater and Repeater_Check spots, with places near PC_1 and PC_2 until they are in the
# scene. COC_BaseScript creates this node in _apply_coc2_props; no other mission loads it.
extends "res://Scripts/coc2/Coc2Kit.gd"

const SSID := "Ways_Assessment_AP"
const WIFI_KEY := "Admin@12345"
const ROWS := ["Far End of the Room > Check the Wi-Fi Signal", "Repeater Marker > Set Up the Repeater", "Far End of the Room > Check the Wi-Fi Signal Again", "Router (Main Table) > Inspect with the Manufacturer's Instructions", "Router (Main Table) > Submit the Installation Report"]
const INSPECT := [
	["Router placed high and in the open, away from metal", true],
	["Cable run away from walkways and power cables", true],
	["Cable secured along the route, no sharp bends", true],
	["Cable labelled at both ends", false],
	["Repeater halfway between the router and the weak area", true],
	["Default router password changed", true],
]
const REPORT := [
	["ssid", "Wireless network (SSID)", [SSID, "WaysLink_Default_AP"], SSID],
	["security", "Wireless security", ["WPA2-PSK (AES)", "Open / None"], "WPA2-PSK (AES)"],
	["router", "Router IP address", ["192.168.0.1", "192.168.1.1"], "192.168.0.1"],
	["dhcp", "DHCP range", ["192.168.0.100 to 192.168.0.150", "192.168.1.2 to 192.168.1.254"], "192.168.0.100 to 192.168.0.150"],
	["wan", "WAN connection", ["Static IP", "Dynamic IP", "PPPoE"], "Static IP"],
	["client", "PC_2 addressing", ["DHCP (automatic)", "Static"], "DHCP (automatic)"],
	["signal", "Wi-Fi at the far end after the repeater", ["Strong (-52 dBm)", "Weak (-78 dBm)"], "Strong (-52 dBm)"],
	["result", "Connectivity test (ping)", ["All replies, 0% loss", "Request timed out"], "All replies, 0% loss"],
]

var surveyed := false
var repeater_on := false
var resurveyed := false
var inspected := false
var report_done := false

var _tracker_rows: Array[Label] = []
var _spot := Vector3.ZERO
var _repeater := Vector3.ZERO
var _checked := {}
var _label_fixed := false


func setup(h: Node) -> void:
	setup_kit(h)
	var pc2 := node_pos("pc_2", Vector3(3.0, 6.4, 11.0))
	var pc1 := node_pos("pc_1", Vector3(2.9, 6.4, 4.3))
	_spot = marker("Repeater_Check", pc2 + Vector3(0, 0, 3.5))
	_repeater = marker("WifiRepeater", pc1 + Vector3(0, 0.6, 0))
	_build_tracker()
	flash(host.find_child("WifiRepeater", true, false) as Node3D)
	_next_target()


func idle_text() -> String:
	if not surveyed:
		return "Next: go to the marker at the far end and check the Wi-Fi signal."
	if not repeater_on:
		return "Next: go to the marker and set up the repeater."
	if not resurveyed:
		return "Next: go back to the far end and check the signal again."
	if not inspected:
		return "Next: go to the router on the main table and inspect the installation."
	if not report_done:
		return "Next: fill in the installation report at the router on the main table."
	return "Network job complete."


func row_done(i: int) -> bool:
	return [surveyed, repeater_on, resurveyed, inspected, report_done][i]


func try_interact() -> bool:
	match looked:
		"spot":
			_open_survey()
			return true
		"repeater":
			_open_repeater()
			return true
		"inspect":
			_open_inspection()
			return true
		"report":
			_open_report()
			return true
	return false


## The next thing to walk to; the last two are on the main table.
func _next_target() -> void:
	var desk := node_pos("AssemblyArea/Router", Vector3(-0.1, 6.1, -6.1))
	if not surveyed or (repeater_on and not resurveyed):
		targets = [["spot", _spot, 1.2, "Check the Wi-Fi signal here"]]
	elif not repeater_on:
		targets = [["repeater", _repeater, 1.0, "Set up the Repeater"]]
	elif not inspected:
		targets = [["inspect", desk, 1.2, "Inspect the Installation"]]
	elif not report_done:
		targets = [["report", desk, 1.2, "Fill in the Installation Report"]]
	else:
		targets = []
	if targets.is_empty():
		hide_beacon()
	else:
		show_beacon(targets[0][1])
	_refresh_tracker()


func _open_survey() -> void:
	var win := open_window("COC25_Survey", "Wi-Fi Analyzer", Vector2(460, 240))
	var body := body_of(win)
	var strong := repeater_on
	body.add_child(UI.label(SSID, 16))
	body.add_child(UI.label(("▂▄▆█  Strong: -52 dBm" if strong else "▂___  Weak: -78 dBm"), 18, Color(0.05, 0.5, 0.2) if strong else Color(0.75, 0.1, 0.1)))
	body.add_child(text_block("The repeater fixed the weak area." if strong else "Too weak for reliable use. The router is too far away: add a repeater halfway.", 12, UI.DIM))
	var ok := action_button("OK")
	ok.pressed.connect(func():
		win.queue_free()
		if strong:
			resurveyed = true
		else:
			surveyed = true
		_next_target()
	)
	body.add_child(ok)


func _open_repeater() -> void:
	var win := open_window("COC25_Repeater", "Repeater Setup (192.168.0.254)", Vector2(500, 330))
	var body := body_of(win)
	body.add_child(text_block("Join the router's Wi-Fi, then extend it with the same name.", 13))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	grid.add_child(UI.label("Network to extend:", 12))
	var net := OptionButton.new()
	net.name = "Network"
	for n in ["Campus_Guest", SSID, "HP-Print-3F"]:
		net.add_item(n)
	grid.add_child(net)
	grid.add_child(UI.label("Wi-Fi password:", 12))
	var key := LineEdit.new()
	key.name = "Key"
	key.custom_minimum_size.x = 240
	key.secret = true
	grid.add_child(key)
	grid.add_child(UI.label("Mode:", 12))
	var mode := OptionButton.new()
	mode.name = "Mode"
	mode.add_item("Access Point")
	mode.add_item("Repeater / Range Extender")
	grid.add_child(mode)
	var msg := UI.label("", 12, Color(0.75, 0.1, 0.1))
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(msg)
	var apply := action_button("Apply")
	apply.name = "Apply"
	apply.pressed.connect(func():
		if net.get_item_text(net.selected) != SSID:
			msg.text = "That is not the lab's network. Pick %s." % SSID
		elif key.text.strip_edges() != WIFI_KEY:
			msg.text = "Wrong password: use the Wi-Fi key from COC 2.2."
		elif mode.selected != 1:
			msg.text = "Set the mode to Repeater: Access Point needs a cable."
		else:
			repeater_on = true
			stop_flash()
			GameAudio.play("success", -8.0)
			win.queue_free()
			_next_target()
			return
		GameAudio.play("error", -8.0)
	)
	body.add_child(apply)


func _open_inspection() -> void:
	var win := open_window("COC25_Inspection", "Final Inspection: WaysLink Installation Guide", Vector2(620, 460))
	var body := body_of(win)
	body.add_child(text_block("Check each point against the manufacturer's instructions.", 13))
	for i in INSPECT.size():
		var row := HBoxContainer.new()
		row.name = "Check%d" % i
		var text := text_block(INSPECT[i][0], 12)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var state := UI.label("", 12, UI.DIM)
		state.name = "State"
		state.custom_minimum_size.x = 70
		row.add_child(state)
		var b := UI.flat_button(" Inspect ", UI.TEXT, UI.BUTTON_BG, 12)
		b.name = "Inspect"
		row.add_child(b)
		body.add_child(row)
		var idx := i
		b.pressed.connect(func():
			_checked[idx] = true
			if INSPECT[idx][1] or _label_fixed:
				state.text = "✓ OK"
				state.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
				b.disabled = true
			else:
				state.text = "✗ Fault"
				state.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
				b.text = " Label it "
				if _checked.get("fault_seen", false):
					_label_fixed = true
					state.text = "✓ Fixed"
					state.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
					b.disabled = true
				_checked["fault_seen"] = true
		)
	var msg := UI.label("", 12, Color(0.75, 0.1, 0.1))
	body.add_child(msg)
	var done := action_button("Inspection Complete")
	done.name = "Done"
	done.pressed.connect(func():
		for i in INSPECT.size():
			if not _checked.has(i):
				msg.text = "Inspect every point first."
				return
		if not _label_fixed:
			msg.text = "One fault is still open: fix it before you sign off."
			return
		inspected = true
		win.queue_free()
		_next_target()
	)
	body.add_child(done)


func _open_report() -> void:
	var win := open_window("COC25_Report", "📝 Network Installation Report", Vector2(640, 520))
	var body := body_of(win)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Form"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	grid.add_child(UI.label("Technician", 12))
	var tech := LineEdit.new()
	tech.name = "Field_tech"
	tech.text = Global.player_name
	tech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(tech)
	grid.add_child(UI.label("Date", 12))
	grid.add_child(UI.label(Time.get_date_string_from_system(), 12, UI.DIM))
	for f in REPORT:
		var lbl := UI.label(f[1], 12)
		grid.add_child(lbl)
		var opt := OptionButton.new()
		opt.name = "Field_" + f[0]
		opt.add_item("Select...")
		for choice in f[2]:
			opt.add_item(choice)
		opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(opt)
	var sign := CheckBox.new()
	sign.name = "Sign"
	sign.text = " I certify that this report is complete and correct (signature)"
	sign.add_theme_color_override("font_color", UI.TEXT)
	sign.add_theme_color_override("font_hover_color", UI.TEXT)
	sign.add_theme_color_override("font_pressed_color", UI.TEXT)
	sign.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
	UI.plain_check(sign)
	body.add_child(sign)
	var msg := text_block("", 12, Color(0.75, 0.1, 0.1))
	msg.name = "Message"
	body.add_child(msg)
	var submit := action_button("Submit Report")
	submit.name = "Submit"
	submit.pressed.connect(func():
		var wrong := check_report(grid, tech)
		if not wrong.is_empty():
			msg.text = "Check these against the job you did: " + ", ".join(wrong) + "."
			GameAudio.play("error", -8.0)
		elif not sign.button_pressed:
			msg.text = "Sign the report before you hand it over."
			GameAudio.play("error", -8.0)
		else:
			report_done = true
			win.queue_free()
			_next_target()
			_complete()
	)
	body.add_child(submit)


func check_report(form: Node, tech: LineEdit) -> Array:
	var wrong := []
	if tech.text.strip_edges() == "":
		wrong.append("Technician")
	for f in REPORT:
		var opt := form.find_child("Field_" + f[0], true, false) as OptionButton
		if opt.get_item_text(opt.selected) != f[3]:
			wrong.append(f[1])
	return wrong


## The completion window of COC 2.4: only Finish & Return can be used, the game behind it is locked.
func _complete() -> void:
	Global.update_quest_progress(25, 100.0)
	GameAudio.play("success", -4.0)
	stop_flash()
	var tracker := _root.get_node_or_null("TaskProgressTracker") as Control
	if tracker:
		tracker.visible = false
	var ui := host.get_node_or_null("UI")
	if ui:
		ui.visible = false
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.name = "DimBackground"
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(dim)
	var card := PanelContainer.new()
	card.name = "QuestCompletedWindow"
	card.custom_minimum_size = Vector2(480, 300)
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -240
	card.offset_right = 240
	card.offset_top = -150
	card.offset_bottom = 150
	var ws := StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
	ws.set_border_width_all(2)
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.set_corner_radius_all(12)
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	ws.content_margin_left = 16
	ws.content_margin_right = 16
	ws.content_margin_top = 14
	ws.content_margin_bottom = 14
	card.add_theme_stylebox_override("panel", ws)
	_root.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var title := UI.label("COC 2.5 COMPLETED!", 20, Color(0.3, 0.95, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(HSeparator.new())
	var desc := text_block("Task: Repeater, Final Inspection & Report\nStatus: SUCCESS!\n\nWi-Fi coverage extended with a repeater, the installation inspected against the manufacturer's instructions, and a signed report handed over.", 13, Color(0.85, 0.9, 0.95))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(desc)
	var finish := Button.new()
	finish.name = "FinishReturn"
	finish.text = " Finish & Return "
	finish.custom_minimum_size = Vector2(180, 40)
	finish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish.pressed.connect(func():
		get_tree().paused = false
		Global.reset_mode_states()
		LoadingScreen.go("res://scenes/panoselectmodes.tscn")
	)
	v.add_child(finish)
	host._quest_completed_window = card
	locked = true
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


## Task Progress like the other COC 2 missions: a box per row that turns green with a tick.
func _build_tracker() -> void:
	var panel := PanelContainer.new()
	panel.name = "TaskProgressTracker"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -350
	panel.offset_right = -15
	panel.offset_top = 100
	panel.offset_bottom = 100
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.07, 0.16, 0.96)
	sb.border_color = Color(0.3, 0.45, 0.7, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 5)
	panel.add_child(v)
	var header := Label.new()
	header.text = "🎯 Task Progress — COC 2.5"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(header)
	for t in ROWS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(24, 24)
		var ib := StyleBoxFlat.new()
		ib.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib.border_color = Color(0.4, 0.45, 0.5)
		ib.set_border_width_all(1)
		ib.set_corner_radius_all(4)
		box.add_theme_stylebox_override("panel", ib)
		row.add_child(box)
		var tick := Label.new()
		tick.name = "IconLabel"
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tick.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		tick.add_theme_font_size_override("font_size", 14)
		box.add_child(tick)
		var text := Label.new()
		text.text = t
		text.add_theme_font_size_override("font_size", 11)
		text.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		row.add_child(text)
		_tracker_rows.append(text)


func _refresh_tracker() -> void:
	for i in _tracker_rows.size():
		var done := row_done(i)
		var row := _tracker_rows[i].get_parent()
		var box := row.get_child(0) as PanelContainer
		(box.get_node("IconLabel") as Label).text = "✓" if done else ""
		var ib := box.get_theme_stylebox("panel") as StyleBoxFlat
		ib.bg_color = Color(0.18, 0.25, 0.22, 0.9) if done else Color(0.2, 0.22, 0.26, 0.9)
		ib.border_color = Color(0.3, 0.9, 0.4) if done else Color(0.4, 0.45, 0.5)
		_tracker_rows[i].add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if done else Color(0.85, 0.88, 0.92))
