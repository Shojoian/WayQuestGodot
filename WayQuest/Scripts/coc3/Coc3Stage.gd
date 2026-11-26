# Scripts/coc3/Coc3Stage.gd
# COC 3.6 to 3.9 only: what the new server jobs share. The job moves between PC 1 (the server) and PC 2
# (the client), so each PC screen opens from the room, with the Task Progress on the desktop behind the
# windows and back in the room when the screen closes. The end of a job matches COC 3.1 to 3.5.
extends "res://Scripts/coc2/Coc2Kit.gd"

const SITE_MAIN_SCREEN := "res://assets/Screens/MAIN SCREEN.png"

var done := false                # the job is over: Coc_BaseScript's _coc3_done() locks the game

var _rows: Array = []
var _tracker: PanelContainer = null
var _tracker_rows: Array[Label] = []
var _mission := ""


func setup_stage(h: Node, mission: String, rows: Array) -> void:
	setup_kit(h)
	_mission = mission
	_rows = rows
	_build_tracker()


## The steps go in the order of the Task Progress. True, with a message, when a step before step `i` is
## not done yet. Never in Free Build.
func too_early(i: int) -> bool:
	if host.is_free_build:
		return false
	for k in mini(i, _rows.size()):
		if not row_done(k):
			host._say_finish_first(_tracker_rows[k].text if is_instance_valid(_tracker_rows[k]) else String(_rows[k]))
			return true
	return false


## The step that installs the server role (Add roles and features).
func role_row() -> int:
	return 0


## Marks which rows are done. The mission overrides this.
func row_done(_i: int) -> bool:
	return false


# ------------------------------------------------------------------------------
# PC screens
# ------------------------------------------------------------------------------

func monitor_open() -> bool:
	return _overlay(1) != null or _overlay(2) != null


func pc_root(pc: int) -> Control:
	var ov := _overlay(pc)
	return ov.get_node_or_null("PC%dMonitorRoot" % pc) as Control if ov else null


func _overlay(pc: int) -> CanvasLayer:
	var ov: CanvasLayer = host.pc1_monitor_overlay if pc == 1 else host.pc2_monitor_overlay
	return ov if ov and is_instance_valid(ov) and not ov.is_queued_for_deletion() else null


func open_pc(pc: int) -> void:
	if monitor_open():
		return
	if host._resume_kept_screen("PC%dMonitorRoot" % pc):
		place_tracker()          # the screen left with Exit Monitor comes back as it was (Debug 2)
		return
	var ov := CanvasLayer.new()
	ov.layer = 90
	host.add_child(ov)
	if pc == 1:
		host.pc1_monitor_overlay = ov
	else:
		host.pc2_monitor_overlay = ov
	var screen_root := Control.new()
	screen_root.name = "PC%dMonitorRoot" % pc
	screen_root.anchor_right = 1.0
	screen_root.anchor_bottom = 1.0
	ov.add_child(screen_root)
	var picture := TextureRect.new()
	picture.name = "ScreenTexture"
	picture.anchor_right = 1.0
	picture.anchor_bottom = 1.0
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	picture.texture = load(SITE_MAIN_SCREEN) as Texture2D
	screen_root.add_child(picture)
	var leave := UI.flat_button(" Exit Monitor [ESC] ", Color.WHITE, Color(0.1, 0.13, 0.2, 0.9), 15)
	leave.name = "ExitMonitorButton"
	leave.alignment = HORIZONTAL_ALIGNMENT_CENTER
	leave.anchor_left = 1.0
	leave.anchor_right = 1.0
	leave.offset_left = -176
	leave.offset_right = -12
	leave.offset_top = 12
	leave.offset_bottom = 48
	leave.pressed.connect(close_pc)
	screen_root.add_child(leave)
	var aim := host.find_child("Crosshair", true, false) as Control
	if aim:
		aim.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	host._coc3_desktop(screen_root)


func close_pc() -> void:
	# The Task Progress goes back to the room before its screen is freed
	if _tracker and is_instance_valid(_tracker) and _tracker.get_parent() != _root:
		_tracker.get_parent().remove_child(_tracker)
		_root.add_child(_tracker)
	if _overlay(1):
		host._close_pc1_monitor_overlay()
	if _overlay(2):
		host._close_pc2_monitor_overlay()
	var aim := host.find_child("Crosshair", true, false) as Control
	if aim:
		aim.visible = true
	place_tracker()
	if not host._is_mobile():
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and monitor_open() and not done:
		host._keep_screen_before_exit()      # Esc leaves like Exit Monitor: the open apps stay
		close_pc()
		get_viewport().set_input_as_handled()


## A small form on the open screen: label over a white field, a red note and one button.
func form(screen: Control, node_name: String, title: String, size: Vector2) -> VBoxContainer:
	var old := screen.get_node_or_null(node_name)
	if old:
		old.free()
	var win := UI.light_window(screen, node_name, title, size)
	return win.get_meta("body") as VBoxContainer


func form_field(body: VBoxContainer, caption: String, field_name: String, value: String = "") -> LineEdit:
	body.add_child(UI.label(caption, 12))
	var field: LineEdit = host._coc3_pc._white_field(field_name)
	field.text = value
	body.add_child(field)
	return field


func form_note(body: VBoxContainer) -> Label:
	var note := UI.label("", 12, Color(0.75, 0.1, 0.1))
	note.name = "FormNote"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)
	return note


func form_button(body: VBoxContainer, text: String, button_name: String) -> Button:
	var b := UI.flat_button(" %s " % text, Color.WHITE, UI.ACCENT, 13)
	b.name = button_name
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size.y = 34
	body.add_child(b)
	return b


# ------------------------------------------------------------------------------
# Task Progress
# ------------------------------------------------------------------------------

func _build_tracker() -> void:
	_tracker = PanelContainer.new()
	_tracker.name = "TaskProgressTracker"
	_tracker.anchor_left = 1.0
	_tracker.anchor_right = 1.0
	_tracker.offset_left = -350
	_tracker.offset_right = -15
	_tracker.offset_top = 100
	_tracker.offset_bottom = 100
	_tracker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.035, 0.07, 0.16, 0.96)
	sb.border_color = Color(0.3, 0.45, 0.7, 0.5)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.set_content_margin_all(8)
	_tracker.add_theme_stylebox_override("panel", sb)
	_root.add_child(_tracker)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	_tracker.add_child(v)
	var header := Label.new()
	header.text = "🎯 Task Progress — " + _mission
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color.WHITE)
	v.add_child(header)
	for t in _rows:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(20, 20)
		box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN      # a two-line row keeps the same box
		var ib := StyleBoxFlat.new()
		ib.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib.border_color = Color(0.4, 0.45, 0.5)
		ib.set_border_width_all(1)
		ib.set_corner_radius_all(3)
		box.add_theme_stylebox_override("panel", ib)
		row.add_child(box)
		var tick := Label.new()
		tick.name = "IconLabel"
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tick.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		tick.add_theme_font_size_override("font_size", 12)
		box.add_child(tick)
		var text := Label.new()
		text.text = t
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.custom_minimum_size.x = 285
		text.add_theme_font_size_override("font_size", 11)
		text.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		row.add_child(text)
		_tracker_rows.append(text)
	host._task_tracker_panel = _tracker


## Under the Pause button in the room, under Exit Monitor on a screen; it grows to its rows only.
func place_tracker() -> void:
	if _tracker == null or not is_instance_valid(_tracker):
		return
	var top := 55.0 if monitor_open() else 100.0
	_tracker.anchor_left = 1.0
	_tracker.anchor_right = 1.0
	_tracker.anchor_top = 0.0
	_tracker.anchor_bottom = 0.0
	_tracker.offset_left = -350.0
	_tracker.offset_right = -15.0
	_tracker.offset_top = top
	_tracker.offset_bottom = top


func refresh_tracker() -> void:
	for i in _tracker_rows.size():
		if not is_instance_valid(_tracker_rows[i]):
			continue
		var is_done := row_done(i)
		var row := _tracker_rows[i].get_parent()
		var box := row.get_child(0) as PanelContainer
		(box.get_node("IconLabel") as Label).text = "✓" if is_done else ""
		var ib := box.get_theme_stylebox("panel") as StyleBoxFlat
		ib.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
		ib.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		_tracker_rows[i].add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))


# ------------------------------------------------------------------------------
# End of the job
# ------------------------------------------------------------------------------

## The same end as COC 3.1 to 3.5: only Return to Main Menu answers.
func complete(quest: int, title: String, summary: String) -> void:
	if done:
		return
	done = true
	Global.update_quest_progress(quest, 100.0)
	stop_flash()
	hide_beacon()
	targets = []
	if _overlay(1):
		host._close_pc1_monitor_overlay()
	if _overlay(2):
		host._close_pc2_monitor_overlay()
	if _tracker and is_instance_valid(_tracker):
		_tracker.queue_free()
	_tracker = null
	host._task_tracker_panel = null
	host.coc_prompt_text = ""
	var ui_node := host.get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false
	var pause_btn := host.find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
	var pause_menu := host.get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var layer := CanvasLayer.new()
	layer.name = "COC3_StageCompletionLayer"
	layer.layer = 200
	host.add_child(layer)
	var dim := ColorRect.new()
	dim.name = "DimBackground"
	dim.color = Color(0, 0, 0, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var card := PanelContainer.new()
	card.name = "QuestCompletedWindow"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -240
	card.offset_right = 240
	card.offset_top = -150
	card.offset_bottom = 150
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var ws := StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
	ws.set_border_width_all(2)
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.set_corner_radius_all(12)
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	ws.set_content_margin_all(16)
	card.add_theme_stylebox_override("panel", ws)
	layer.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(v)
	var head := UI.label(title, 20, Color(0.3, 0.95, 0.4))
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(head)
	var text := UI.label(summary, 12, Color(0.85, 0.88, 0.94))
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(text)
	var back := Button.new()
	back.name = "ReturnToMenu"
	back.text = " Return to Main Menu "
	back.custom_minimum_size = Vector2(260, 42)
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	back.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var eb := StyleBoxFlat.new()
	eb.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb.set_corner_radius_all(6)
	back.add_theme_stylebox_override("normal", eb)
	back.add_theme_stylebox_override("hover", eb)
	back.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		LoadingScreen.go("res://scenes/panoselectmodes.tscn")
	)
	v.add_child(back)


# ------------------------------------------------------------------------------
# What each job fills in
# ------------------------------------------------------------------------------

## The PC the job needs next: that one blinks.
func next_pc() -> int:
	return 1


## Room targets besides the two PC screens, [id, position, radius, prompt].
func extra_targets() -> Array:
	return []


func room_action(_id: String) -> void:
	pass


## What blinks in the room. The PC by default.
func flash_target() -> Node3D:
	return host.find_child("pc_%d" % next_pc(), true, false) as Node3D


## The role this job installs, [name, one line on what it does]; empty when it installs none.
func new_role() -> Array:
	return []


## Roles the wizard shows as already installed, besides AD DS, DHCP and DNS.
func installed_roles() -> Array:
	return []


func on_role_installed() -> void:
	pass


## Extra Tools menu lines, [id, text, Callable].
func tool_entries() -> Array:
	return []


func tool_visible(_id: String) -> bool:
	return true


## True when the job opened its own file window on this screen.
func open_files(_screen: Control) -> bool:
	return false


## True while the fist holds something for this job.
func holding() -> bool:
	return false


## Start menu of PC 2.
func pc2_entries() -> Array:
	return [["⬛", "Command Prompt", func(): open_cmd()]]


## Draws a page of the browser in `panel`. False leaves the browser's own new-tab page.
func render_page(_url: String, _panel: PanelContainer) -> bool:
	return false


## Commands of this job on PC 2: the text to print, or "" when it does not know the line.
func run_cmd(_line: String) -> String:
	return ""


# ------------------------------------------------------------------------------
# Room
# ------------------------------------------------------------------------------

func try_interact() -> bool:
	if done or monitor_open():
		return true
	if looked == "pc1":
		open_pc(1)
	elif looked == "pc2":
		open_pc(2)
	elif looked != "":
		room_action(looked)
	return true


func aim() -> void:
	targets = extra_targets()
	var one := host.find_child("PC_1_SCREEN", true, false) as Node3D
	var two := host.find_child("PC_2_SCREEN", true, false) as Node3D
	if one:
		targets.append(["pc1", one.global_position, 1.1, "Access the PC 1 screen"])
	if two:
		targets.append(["pc2", two.global_position, 1.1, "Access the PC 2 screen"])
	flash(flash_target())


func progress() -> void:
	refresh_tracker()
	aim()


func all_rows_done() -> bool:
	for i in _rows.size():
		if not row_done(i):
			return false
	return true


## Ends the job a moment after the last row turns green.
func finish_when_done(quest: int, title: String, summary: String) -> void:
	if all_rows_done() and not _finishing:
		_finishing = true
		get_tree().create_timer(1.5).timeout.connect(func(): complete(quest, title, summary))


var _finishing := false


# ------------------------------------------------------------------------------
# PC 2 tools
# ------------------------------------------------------------------------------

const CMD_PROMPT := "C:\\Users\\student1>"


func desktop_entries(screen: Control) -> Array:
	if screen.name != &"PC2MonitorRoot":
		return []
	host._coc3_pc.menu_user = "student1"
	return pc2_entries()


## The same Command Prompt as COC 3.5.
func open_cmd() -> void:
	var screen := pc_root(2)
	host._open_cmd_terminal_overlay(screen, "Command Prompt", CMD_PROMPT, func(typed: String, output: RichTextLabel):
		output.append_text(_cmd_reply(typed) + "\n")
	)
	var dialog := screen.get_node_or_null("CMDWindowDialog")
	if dialog:
		var keyboard := dialog.find_child("VirtualKeyboard", true, false)
		if keyboard:
			keyboard.queue_free()


func _cmd_reply(typed: String) -> String:
	var line := typed.strip_edges().to_lower()
	var out := run_cmd(line)
	if out != "":
		return out
	if line == "ipconfig" or line == "ipconfig /all":
		return "Ethernet adapter Ethernet:\n   IPv4 Address. . . : 192.168.2.10\n   Subnet Mask . . . : 255.255.255.0\n   Default Gateway . : 192.168.2.1\n   DNS Server. . . . : 192.168.2.2\n"
	if line == "ping 192.168.2.2":
		return "Reply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\n"
	if line == "":
		return ""
	return "'%s' is not recognized as an internal or external command.\n" % typed.strip_edges().split(" ")[0]


# ------------------------------------------------------------------------------
# Form parts
# ------------------------------------------------------------------------------

func form_choice(body: VBoxContainer, caption: String, choice_name: String, options: Array) -> OptionButton:
	body.add_child(UI.label(caption, 12))
	var o := OptionButton.new()
	o.name = choice_name
	for t in options:
		o.add_item(t)
	UI._skin_button(o)
	UI._skin_popup(o.get_popup())
	body.add_child(o)
	return o


func form_check(body: VBoxContainer, caption: String, check_name: String) -> CheckBox:
	var c := CheckBox.new()
	c.name = check_name
	c.text = " " + caption
	host._coc3_pc._tidy_choice(c)
	body.add_child(c)
	return c


## A list that a job refills: one line per row.
func form_list(body: VBoxContainer, list_name: String) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = list_name
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	return list


func clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()
