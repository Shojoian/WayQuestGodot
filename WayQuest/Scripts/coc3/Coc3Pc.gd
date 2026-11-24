# Scripts/coc3/Coc3Pc.gd
# COC 3 only: PC 1 (the server) and PC 2 look like the WaysOS of COC 1 and 2. No desktop shortcuts:
# Start (the logo on the wallpaper's bar) and File Explorer on the taskbar. Server Manager stays the
# main tool. COC_BaseScript creates this node in _apply_coc3_props and calls server_desktop.
extends "res://Scripts/coc2/Coc2Pc.gd"

const WINDOW_GREY := Color(0.9, 0.9, 0.92)
const OLD_DESKTOP := ["COC3_1_DesktopIcons", "COC3_2_DesktopIcons", "COC3_3_DesktopIcons", "COC3_4_DesktopIcons",
	"COC3_5_DesktopIcons", "StartLogoBtn", "PC2StartBtn"]


func _ready() -> void:
	menu_user = "Administrator"


## Called at the end of each COC 3 desktop setup, which can run more than once.
func server_desktop(root: Control) -> void:
	var old: Array = []
	for n in OLD_DESKTOP:
		var node := root.get_node_or_null(n) as Control
		if node:
			old.append(node)
	# A desktop rebuilt after a restart gets its icons while the old ones are still being freed,
	# so Godot gives them another name
	for c in root.get_children():
		if c is VBoxContainer and not "Welcome" in String(c.name) and not c in old:
			old.append(c)
	var start := root.get_node_or_null("WallpaperStartButton")
	if start and not start.is_queued_for_deletion():
		for node in old:
			node.visible = false
		return
	use_clean_desktop(root, old, _entries(root))


func _entries(root: Control) -> Array:
	var h = _host
	if h._coc3_stage:
		var own: Array = h._coc3_stage.desktop_entries(root)
		if not own.is_empty():
			return own
	if h.is_coc3_5:
		return [
			["⬛", "Command Prompt", func(): h._open_pc2_cmd_window()],
			["🖥", "System Properties", func(): h._open_pc2_sysdm_window()],
			["🌐", "Network Connections", func(): h._open_pc2_ncpa_window()],
		]
	if h.is_coc3_1:
		return [
			["🖳", "Server Manager", func(): h._open_pc1_server_manager_window()],
			["🌐", "Network Connections", func(): h._open_coc3_1_ncpa(root)],
			["⬛", "Command Prompt", func(): h._open_coc3_1_cmd(root)],
			["▶", "Run", func(): h._open_pc1_run_dialog()],
		]
	return [
		["🖳", "Server Manager", func(): h._open_pc1_server_manager_window()],
		["🌐", "Network Connections", func(): h._open_pc1_ncpa_window()],
		["⬛", "Command Prompt", func(): h._open_pc1_cmd_window()],
		["▶", "Run", func(): h._open_pc1_run_dialog()],
	]


# ------------------------------------------------------------------------------
# Windows
# ------------------------------------------------------------------------------

## Runs on every UI pass: new forms in front, the Task Progress on the desktop behind them, and the
## old windows brought to the same look as the white ones.
func tidy(overlay: Node) -> void:
	var root: Control = null
	for c in overlay.get_children():
		if c is Control and String(c.name).ends_with("MonitorRoot"):
			root = c
	if root == null:
		return
	_tracker_behind(root)
	for c in root.get_children():
		if not (c is Control) or c == _host._task_tracker_panel:
			continue
		var ctl := c as Control
		if ctl.z_index > 0 and ctl.z_index <= 10:
			ctl.z_index = 0      # an old window with a raised order would cover every newer one
		if ctl.name == &"ToolsMenuPopup":
			_tools_of_installed_roles(ctl)
		if ctl is PanelContainer:
			_front_when_shown(ctl as PanelContainer)
			_tidy_window(ctl as PanelContainer)
	_server_labels(root)


func _tracker_behind(root: Control) -> void:
	var tracker = _host._task_tracker_panel
	if tracker == null or not is_instance_valid(tracker) or _host._coc3_done():
		return
	if tracker.get_parent() != root:
		_host._place_task_tracker_behind_windows(root)
	tracker.z_index = 0
	var screen := root.get_node_or_null("ScreenTexture")
	var at: int = screen.get_index() + 1 if screen else 0
	if tracker.get_index() != at:
		root.move_child(tracker, at)


func _front_when_shown(win: PanelContainer) -> void:
	if not win.is_visible_in_tree():
		win.remove_meta("coc3_shown")
	elif not win.has_meta("coc3_shown"):
		win.set_meta("coc3_shown", true)
		win.move_to_front()


## Every tool stays listed; the ones whose role is not installed yet are greyed out.
func _tools_of_installed_roles(menu: Control) -> void:
	for b in menu.find_children("*", "Button", true, false):
		(b as Button).add_theme_color_override("font_color", UI.TEXT)
		(b as Button).add_theme_color_override("font_disabled_color", UI.DIM)
		if (b as Button).icon == null:
			PC_ICONS.apply(b, (b as Button).text, 18)
		if "Active Directory" in (b as Button).text:
			(b as Button).disabled = not Global.pc1_ad_ds_installed
		elif "DHCP" in (b as Button).text:
			(b as Button).disabled = not Global.pc1_dhcp_installed
	if _host._coc3_stage:
		_job_tools(menu)


## COC 3.6 to 3.9: each job's own Tools lines, shown as its role goes in.
func _job_tools(menu: Control) -> void:
	var list: VBoxContainer = menu.find_children("*", "VBoxContainer", true, false)[0]
	var stage = _host._coc3_stage
	for spec in stage.tool_entries():
		if not list.has_node(String(spec[0])):
			var b := Button.new()
			b.name = spec[0]
			b.text = spec[1]
			PC_ICONS.apply(b, spec[1], 18)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.flat = true
			b.add_theme_color_override("font_color", UI.TEXT)
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var run: Callable = spec[2]
			b.pressed.connect(func():
				Global.play_click()
				menu.visible = false
				run.call()
			)
			list.add_child(b)
		var line := list.get_node(String(spec[0])) as Button
		line.disabled = not stage.tool_visible(spec[0])
		line.add_theme_color_override("font_disabled_color", UI.DIM)


## The title row sits on the grey window; only the parts below it are white cards.
func _has_close(panel: Node) -> bool:
	for b in panel.find_children("*", "Button", true, false):
		if (b as Button).text.strip_edges() in ["✕", "X", "×"]:
			return true
	return false


func _tidy_window(win: PanelContainer) -> void:
	if not win.has_meta("coc15_skinned"):
		return
	var sb := win.get_theme_stylebox("panel") as StyleBoxFlat
	if sb and not win.has_meta("coc3_tidy"):
		win.set_meta("coc3_tidy", true)
		if win.anchor_right - win.anchor_left >= 0.99 and win.anchor_bottom - win.anchor_top >= 0.99:
			sb.bg_color = Color(0, 0, 0, 0.35)     # a dialog's backdrop, not a window
			sb.set_border_width_all(0)
			sb.shadow_size = 0
		else:
			sb.bg_color = WINDOW_GREY
			sb.content_margin_left = 12
			sb.content_margin_right = 12
			sb.content_margin_top = 8
			sb.content_margin_bottom = 10
	for n in win.find_children("*", "", true, false):
		if n is Button:
			_tidy_button(n as Button)
		elif n is ProgressBar and not n.has_meta("coc3_tidy"):
			n.set_meta("coc3_tidy", true)
			(n as Control).add_theme_stylebox_override("fill", UI.flat(UI.ACCENT))
			(n as Control).add_theme_stylebox_override("background", UI.flat(Color(0.88, 0.88, 0.9)))
		elif n is PanelContainer and not n.has_meta("coc3_tidy"):
			n.set_meta("coc3_tidy", true)
			var inner := (n as Control).get_theme_stylebox("panel") as StyleBoxFlat
			if inner:
				inner.content_margin_top = 3
				inner.content_margin_bottom = 3
				inner.bg_color = Color(0, 0, 0, 0) if _has_close(n) else Color.WHITE


## The password eye is a drawn icon, not an emoji; the same goes for the plus of New User.
func _tidy_button(b: Button) -> void:
	if b is CheckBox or b is CheckButton:
		_tidy_choice(b)
		return
	if "👁" in b.text:
		b.text = ""
		b.icon = UI.eye_icon()
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.custom_minimum_size = Vector2(32, 32)
	elif "➕" in b.text:
		b.text = b.text.replace("➕", "+")
	elif (_host.is_coc3_1 or _host.is_coc3_3 or (_host._coc3_stage and _host._coc3_stage.new_role().is_empty())) and "Add roles" in b.text and not b.disabled:
		b.disabled = true     # no role to install in these two jobs


## The radio choices of the old wizards were dark blue bars; on white they are plain, the chosen one grey.
func _tidy_choice(b: Button) -> void:
	if b.has_meta("coc3_choice"):
		return
	b.set_meta("coc3_choice", true)
	var off := StyleBoxEmpty.new()
	var on := UI.flat(UI.SELECT)
	for state in ["normal", "hover", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, off)
	for state in ["pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, on)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, UI.TEXT)
	b.add_theme_color_override("font_disabled_color", UI.DIM)


## PC 1 is a server: it signs in as Administrator, not with the machine's name.
func _server_labels(root: Control) -> void:
	if _host.is_coc3_5:
		return
	var box := root.get_node_or_null("WelcomeBox")
	if box:
		for l in box.find_children("*", "Label", true, false):
			if (l as Label).text == "PC_1":
				(l as Label).text = "Administrator"


# ------------------------------------------------------------------------------
# Hand
# ------------------------------------------------------------------------------

const PLUG_SECONDS := 0.8
var _plug_state := []
var _plug_time := 0.0


## Each cable end going in plays the same hand motion as inserting the USB drive.
func _process(delta: float) -> void:
	_plug_time = maxf(0.0, _plug_time - delta)
	var state := [_host.connected_pc1_side, _host.inserted_switch_pc1, _host.connected_pc2_side, _host.inserted_switch_pc2]
	if not _plug_state.is_empty() and state != _plug_state:
		_plug_time = PLUG_SECONDS
		_host._arm_action(&"Insert")
	_plug_state = state


func plugging() -> bool:
	return _plug_time > 0.0


# ------------------------------------------------------------------------------
# Files
# ------------------------------------------------------------------------------

func open_explorer(root: Control) -> void:
	if _host._coc3_stage and _host._coc3_stage.open_files(root):
		return
	if _host.is_coc3_5:
		super.open_explorer(root)
		return
	var items := func(place: String) -> Array:
		if place == "pc":
			return [["Local Disk (C:)", "Local Disk", "86 GB free of 120 GB", "c"]]
		return [["PerfLogs", "File folder", "", ""], ["Program Files", "File folder", "", ""], ["Users", "File folder", "", ""], ["Windows", "File folder", "", ""]]
	EXPLORER.open(root, "COC3_Explorer", "File Explorer", {
		"places": {"pc": {"path": ["This PC"], "up": ""}, "c": {"path": ["This PC", "Local Disk (C:)"], "up": "pc"}},
		"items": items,
		"on_open": func(_action: String, item_name: String): _host._show_free_toast("%s is not needed for this job." % item_name, 2.5, root),
		"nav": [["NavPC", "  🖥 This PC", "pc"], ["NavC", "      💽 Local Disk (C:)", "c"]],
		"start": "pc",
	})


# ------------------------------------------------------------------------------
# COC 3.3: the Students group
# ------------------------------------------------------------------------------

var group_made := false
var _group_button: Button = null


func add_group_button(row: HBoxContainer) -> void:
	_group_button = Button.new()
	_group_button.name = "ADUCGroupButton"
	_group_button.flat = true
	_group_button.add_theme_font_size_override("font_size", 11)
	_group_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_group_button.text = "Students: Members" if group_made else "+ New Group"
	_group_button.pressed.connect(func():
		Global.play_click()
		if group_made:
			_open_members()
		else:
			_open_new_group()
	)
	row.add_child(_group_button)


func _white_field(field_name: String) -> LineEdit:
	var field := LineEdit.new()
	field.name = field_name
	var box := UI.flat(Color.WHITE)
	box.set_border_width_all(1)
	box.border_color = Color(0.75, 0.78, 0.82)
	for state in ["normal", "focus"]:
		field.add_theme_stylebox_override(state, box)
	field.add_theme_color_override("font_color", UI.TEXT)
	field.add_theme_color_override("caret_color", UI.TEXT)
	field.custom_minimum_size.y = 32
	return field


func _monitor_root() -> Control:
	return _host.pc1_monitor_overlay.get_node("PC1MonitorRoot")


func _open_new_group() -> void:
	if _host.is_coc3_3 and _host._too_early(5):
		return
	var win := UI.light_window(_monitor_root(), "COC33_NewGroup", "New Object - Group", Vector2(420, 250))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(UI.label("Create in: circuit.local/Users", 13))
	body.add_child(UI.label("Group name:", 13))
	var field := _white_field("GroupName")
	body.add_child(field)
	body.add_child(UI.label("Group scope: Global     Group type: Security", 12, UI.DIM))
	var note := UI.label("", 12, Color(0.75, 0.1, 0.1))
	note.name = "GroupNote"
	body.add_child(note)
	var ok := UI.flat_button(" OK ", Color.WHITE, UI.ACCENT, 13)
	ok.name = "GroupOK"
	ok.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.custom_minimum_size.y = 34
	body.add_child(ok)
	ok.pressed.connect(func():
		if field.text.strip_edges().to_lower() != "students":
			note.text = "The job calls this group Students."
			return
		group_made = true
		if _group_button:
			_group_button.text = "Students: Members"
		_host._refresh_aduc_user_list()
		win.queue_free()
		_open_members()
	)


func _open_members() -> void:
	var root := _monitor_root()
	var old := root.get_node_or_null("COC33_Members")
	if old:
		old.free()
	var win := UI.light_window(root, "COC33_Members", "Students Properties: Members", Vector2(420, 250))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(UI.label("Enter the object name to add:", 13))
	var field := _white_field("MemberName")
	body.add_child(field)
	var note := UI.label("", 12, Color(0.75, 0.1, 0.1))
	note.name = "MemberNote"
	body.add_child(note)
	var ok := UI.flat_button(" Add ", Color.WHITE, UI.ACCENT, 13)
	ok.name = "MemberAdd"
	ok.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.custom_minimum_size.y = 34
	body.add_child(ok)
	ok.pressed.connect(func():
		var who := field.text.strip_edges().to_lower()
		var exists := false
		for u in Global.pc1_ad_users:
			if String(u.get("logon", "")).strip_edges().to_lower() == who:
				exists = true
		if who != "student1" or not exists:
			note.text = "Create the user student1 first." if who == "student1" else "Add the user student1 to this group."
			return
		win.queue_free()
		_host._coc3_3_tasks_status[5] = true
		_host._check_coc3_3_task5_hook()
	)
