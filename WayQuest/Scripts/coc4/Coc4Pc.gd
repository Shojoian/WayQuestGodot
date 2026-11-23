# Scripts/coc4/Coc4Pc.gd
# COC 4 only: the PCs look like the WaysOS of COC 1 to 3. No desktop shortcuts: Start (the logo on the
# wallpaper's bar) and File Explorer on the taskbar. Forms are grey, new ones open in front, the Task
# Progress stays behind them. COC_BaseScript creates this node in _apply_coc4_props.
extends "res://Scripts/coc3/Coc3Pc.gd"

const OLD_DESKTOP_COC4 := ["DesktopIconsContainer", "StartLogoBtn", "TaskbarSearch", "PC2StartMenu", "TraySecurityBtn"]
const SETTINGS := preload("res://Scripts/coc4/Coc4Settings.gd")

var ended := false


func _ready() -> void:
	menu_user = "circuit\\student1"
	set_process(false)       # the plug motion of COC 3 does not apply here


## Called at the end of each COC 4 desktop setup, which can run more than once.
func desktop(root: Control) -> void:
	var old: Array = []
	for n in OLD_DESKTOP_COC4:
		var node := root.get_node_or_null(n) as Control
		if node and not node.is_queued_for_deletion():
			old.append(node)
	var start := root.get_node_or_null("WallpaperStartButton")
	if start and not start.is_queued_for_deletion():
		for node in old:
			node.visible = false
		return
	use_clean_desktop(root, old, _entries(root))


## Shut Down is not an application: it sits on its own at the bottom of Start.
func _toggle_start_menu(root: Control, entries: Array) -> void:
	super._toggle_start_menu(root, entries)
	var menu := root.get_node_or_null("COC2_StartMenu")
	if menu == null or menu.is_queued_for_deletion():
		return
	var shut := menu.find_child("App_ShutDown", true, false) as Control
	if shut == null:
		return
	var list := shut.get_parent()
	var gap := Control.new()
	gap.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list.add_child(gap)
	list.add_child(HSeparator.new())
	list.move_child(shut, -1)


## COC 4.6: the restart brings the old desktop back and hides the taskbar.
func after_restart(root: Control) -> void:
	desktop(root)
	for n in ["WallpaperStartButton", "TaskbarExplorer"]:
		var node := root.get_node_or_null(n) as Control
		if node:
			node.visible = true


## The new jobs open their screens through the COC 3 job base.
func server_desktop(root: Control) -> void:
	desktop(root)


func _entries(root: Control) -> Array:
	var h = _host
	if h._coc3_stage:
		return h._coc3_stage.desktop_entries(root)
	if h.is_coc4_1:
		return [
			["🛡", "System Protection", func(): h._open_coc4_1_sysdm_window(root)],
			["📝", "Registry Editor", func(): h._open_coc4_1_regedit_uac(root)],
			["▶", "Run", func(): h._open_coc4_1_run_dialog(root)],
		]
	if h.is_coc4_2:
		return [["⚙", "Control Panel", func(): h._open_coc4_2_control_panel_window(root)]]
	if h.is_coc4_3:
		return [
			["🗂", "Windows Administrative Tools", func(): _open_admin_tools(root)],
			["⚙", "Settings", func(): settings()._open_settings(root)],
			["▶", "Run", func(): h._open_coc4_3_run_dialog(root)],
		]
	if h.is_coc4_5:
		return [
			["⬛", "Command Prompt", func(): h._show_coc4_5_terminal_window(root)],
			["🌐", "WaysBrowser", func(): h._show_coc4_5_browser_window(root)],
		]
	return [
		["⚙", "Control Panel", func(): control_panel(root, "System", "System protection", "OpenSystem", func(): h._show_sysdm_cpl_window(root))],
		["▶", "Run", func(): h._open_coc4_6_run_dialog(root)],
	]


var _settings: Node = null


## The COC 1.5 Settings windows, for COC 4.3 and 4.7.
func settings() -> Node:
	if _settings == null:
		_settings = SETTINGS.new()
		_settings.name = "Coc4Settings"
		add_child(_settings)
		_settings.setup(_host)
	return _settings


func _open_admin_tools(root: Control) -> void:
	var win := UI.light_window(root, "COC43_AdminTools", "Windows Administrative Tools", Vector2(460, 220))
	var body := win.get_meta("body") as VBoxContainer
	for spec in [["OpenCleanup", "💽  Disk Cleanup", func(): _host._open_coc4_3_cleanmgr_drive_select(root)], ["OpenDefrag", "⚡  Defragment and Optimize Drives", func(): _host._open_coc4_3_dfrgui_window(root)]]:
		var b := UI.flat_button("  " + spec[1], UI.TEXT, UI.BUTTON_BG, 13)
		b.name = spec[0]
		b.custom_minimum_size.y = 36
		PC_ICONS.apply(b, spec[1])
		var run: Callable = spec[2]
		b.pressed.connect(func():
			win.queue_free()
			run.call()
		)
		body.add_child(b)


const CP_CATEGORIES := [
	["🛡", "System and Security", "Review your computer's status\nSave backup copies of your files"],
	["👤", "User Accounts", "Change account type"],
	["🌐", "Network and Internet", "View network status and tasks"],
	["🎨", "Appearance and Personalization", "Change desktop background"],
	["🖨", "Hardware and Sound", "View devices and printers"],
	["🕒", "Clock and Region", "Change date, time, or number formats"],
	["▦", "Programs", "Uninstall a program"],
	["♿", "Ease of Access", "Let Windows suggest settings"],
]
const CP_SECURITY := ["Security and Maintenance", "Windows Defender Firewall", "System", "Power Options", "Backup and Restore (Windows 7)", "Administrative Tools"]


## The real Control Panel: Category view, then System and Security with its groups. `group` is the
## group the job needs and `link` its working line.
func control_panel(root: Control, group: String, link: String, link_name: String, run: Callable) -> void:
	var win := UI.light_window(root, "COC4_ControlPanel", "Control Panel", Vector2(760, 470))
	var body := win.get_meta("body") as VBoxContainer
	var path := UI.label("←   →     Control Panel", 12, UI.DIM)
	path.name = "ControlPath"
	body.add_child(path)
	var page := VBoxContainer.new()
	page.name = "ControlPage"
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	body.add_child(page)
	page.add_child(UI.label("Adjust your computer's settings", 17))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 24)
	grid.add_theme_constant_override("v_separation", 8)
	page.add_child(grid)
	for c in CP_CATEGORIES:
		var box := VBoxContainer.new()
		box.custom_minimum_size.x = 340
		box.add_theme_constant_override("separation", 1)
		var b := UI.flat_button("%s  %s" % [c[0], c[1]], UI.TEXT, Color(0, 0, 0, 0), 14)
		b.name = "Cat" + String(c[1]).replace(" ", "")
		box.add_child(b)
		box.add_child(UI.label("      " + String(c[2]).replace("\n", "\n      "), 11, UI.DIM))
		grid.add_child(box)
		var title: String = c[1]
		b.pressed.connect(func():
			if title == "System and Security":
				_control_page(win, group, link, link_name, run)
			else:
				_host._show_free_toast("%s is not part of this job." % title, 2.5, root)
		)


func _control_page(win: Control, group: String, link: String, link_name: String, run: Callable) -> void:
	(win.find_child("ControlPath", true, false) as Label).text = "←   →     Control Panel  >  System and Security"
	var page := win.find_child("ControlPage", true, false) as VBoxContainer
	for c in page.get_children():
		page.remove_child(c)
		c.queue_free()
	for title in CP_SECURITY:
		var head := UI.flat_button(title, UI.TEXT, Color(0, 0, 0, 0), 14)
		head.name = "Group" + String(title).replace(" ", "")
		page.add_child(head)
		if title == group:
			var line := UI.flat_button("      " + link, UI.TEXT, UI.SELECT, 12)
			line.name = link_name
			line.custom_minimum_size.y = 28
			line.pressed.connect(func():
				win.queue_free()
				run.call()
			)
			page.add_child(line)
		else:
			head.pressed.connect(func(): _host._show_free_toast("%s is not part of this job." % title, 2.5, win.get_parent()))


func _tracker_behind(root: Control) -> void:
	if not ended:
		super._tracker_behind(root)


## On top of the COC 3 pass: no blue text on the forms, and the Registry Editor's tree is black on white.
func tidy(overlay: Node) -> void:
	for top in overlay.get_children():
		if top is Control and String(top.name).ends_with("MonitorRoot"):
			for w in top.get_children():
				if w is Control and w.z_index > 10:
					w.z_index = 0      # COC 4.5 raises the clicked window: same order, without covering new forms
					top.move_child(w, -1)
	super.tidy(overlay)
	for c in overlay.get_children():
		if c is Control and String(c.name).ends_with("MonitorRoot"):
			for win in c.get_children():
				if win is PanelContainer and win != _host._task_tracker_panel and win.has_meta("coc15_skinned"):
					_no_blue(win)


## The chosen row of a list: blue on the old forms.
func _blue_row(b: Button) -> bool:
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	return sb != null and sb.bg_color.s >= 0.4 and sb.bg_color.h > 0.5 and sb.bg_color.h < 0.75


func _no_blue(win: Node) -> void:
	for n in win.find_children("*", "", true, false):
		if n is Tree and not n.has_meta("coc4_tree"):
			n.set_meta("coc4_tree", true)
			var page := UI.flat(Color.WHITE)
			(n as Control).add_theme_stylebox_override("panel", page)
			(n as Control).add_theme_stylebox_override("focus", StyleBoxEmpty.new())
			(n as Control).add_theme_stylebox_override("selected", UI.flat(UI.SELECT))
			(n as Control).add_theme_stylebox_override("selected_focus", UI.flat(UI.SELECT))
			for k in ["font_color", "font_selected_color", "children_hl_line_color"]:
				(n as Control).add_theme_color_override(k, UI.TEXT)
		elif n is Button and n.name == &"RestorePointRow" and not n.has_meta("coc4_row"):
			n.set_meta("coc4_row", true)
			for c in n.find_children("*", "Control", true, false):
				(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
		elif n is Button and _blue_row(n as Button):
			for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				(n as Control).add_theme_stylebox_override(state, UI.flat(UI.SELECT))
		elif n is Label or n is Button:
			var c: Color = (n as Control).get_theme_color("font_color")
			if c.s >= 0.25 and c.h > 0.5 and c.h < 0.75:
				(n as Control).add_theme_color_override("font_color", UI.TEXT)


func _server_labels(_root: Control) -> void:
	pass


# ------------------------------------------------------------------------------
# Completion
# ------------------------------------------------------------------------------

## The same card as COC 3: only Return to Main Menu still answers.
func complete(quest: int, title: String, summary: String) -> void:
	if ended:
		return
	ended = true
	Global.update_quest_progress(quest, 100.0)
	var h = _host
	for overlay_name in ["_monitor_overlay", "pc1_monitor_overlay", "pc2_monitor_overlay"]:
		var overlay = h.get(overlay_name)
		if overlay and is_instance_valid(overlay):
			overlay.queue_free()
		h.set(overlay_name, null)
	if h._task_tracker_panel and is_instance_valid(h._task_tracker_panel):
		h._task_tracker_panel.queue_free()
	h._task_tracker_panel = null
	var tracker_layer: Node = h.get_node_or_null("COC4_%d_TaskTrackerLayer" % (quest - 40))
	if tracker_layer:
		tracker_layer.queue_free()
	h.coc_prompt_text = ""
	if h.player_body:
		h.player_body.velocity = Vector3.ZERO
	var ui_node: Node = h.get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false
	var pause_btn: Node = h.find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
	var pause_menu: Node = h.get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_show_card(title, summary)


func _show_card(title: String, summary: String) -> void:
	var layer := CanvasLayer.new()
	layer.name = "COC4_CompletionLayer"
	layer.layer = 200
	_host.add_child(layer)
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
