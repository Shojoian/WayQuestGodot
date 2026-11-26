# Scripts/coc2/Coc2Pc.gd
# COC 2.2 to 2.4 only: the lab PCs look and work like the COC 1 WaysOS. No desktop shortcuts: Start
# (the logo on the wallpaper's bar) and File Explorer on the taskbar. COC 2.3 sets PC_2's Wi-Fi to get
# its address automatically, COC 2.4 gives PC_Main its static address in the adapter's IPv4 Properties.
# COC_BaseScript creates this node in _apply_coc2_props and calls the hooks below.
extends Node

const UI := preload("res://Scripts/coc1/Coc1Ui.gd")
const EXPLORER := preload("res://Scripts/coc1/Coc1Explorer.gd")
const PC_ICONS := preload("res://Scripts/ui/PcIcons.gd")
const STATIC_IP := {"ip": "192.168.0.100", "mask": "255.255.255.0", "gateway": "192.168.0.1", "dns": "8.8.8.8"}
const PROMPT := "C:\\Users\\User>"

var ipv4_done := false
var menu_user := "User"      # the account shown at the top of the Start menu
var _host: Node = null


func setup(host: Node) -> void:
	_host = host


# ------------------------------------------------------------------------------
# Desktop
# ------------------------------------------------------------------------------

## `hide` are the host's shortcuts and old Start hotspot; `entries` are [icon, name, Callable] for Start.
func use_clean_desktop(root: Control, hide: Array, entries: Array) -> void:
	for n in hide:
		(n as Control).visible = false
	var start := Button.new()
	start.name = "WallpaperStartButton"
	start.flat = true
	start.anchor_right = 0.045
	start.anchor_top = 0.925
	start.anchor_bottom = 1.0
	start.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		start.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	root.add_child(start)
	var all := entries.duplicate()
	all.append(["📁", "File Explorer", func(): open_explorer(root)])
	start.pressed.connect(_toggle_start_menu.bind(root, all))
	var explorer := UI.flat_button("📁", UI.TEXT, Color(0, 0, 0, 0), 20)
	explorer.name = "TaskbarExplorer"
	explorer.alignment = HORIZONTAL_ALIGNMENT_CENTER
	PC_ICONS.apply_tile(explorer, "File Explorer", 26, false)
	explorer.anchor_left = 0.05
	explorer.anchor_right = 0.095
	explorer.anchor_top = 0.925
	explorer.anchor_bottom = 1.0
	root.add_child(explorer)
	explorer.pressed.connect(func(): open_explorer(root))


func _toggle_start_menu(root: Control, entries: Array) -> void:
	var old := root.get_node_or_null("COC2_StartMenu")
	if old:
		old.queue_free()
		return
	var menu := PanelContainer.new()
	menu.name = "COC2_StartMenu"
	menu.anchor_top = 0.925
	menu.anchor_bottom = 0.925
	menu.offset_right = 300
	menu.offset_top = -340
	menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	menu.add_theme_stylebox_override("panel", UI.flat(Color(0.13, 0.13, 0.15)))
	root.add_child(menu)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	menu.add_child(v)
	var who := UI.label("  👤 " + menu_user, 13, Color.WHITE)
	who.custom_minimum_size.y = 40
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	v.add_child(who)
	for e in entries:
		var b := UI.flat_button("  %s  %s" % [e[0], e[1]], Color.WHITE, Color(0, 0, 0, 0), 13)
		b.name = "App_" + String(e[1]).replace(" ", "")
		PC_ICONS.apply(b, e[1])          # the app's picture in place of its emoji, when it has one
		b.custom_minimum_size.y = 38
		var run: Callable = e[2]
		b.pressed.connect(func():
			menu.queue_free()
			run.call()
		)
		v.add_child(b)


func open_explorer(root: Control) -> void:
	var items := func(place: String) -> Array:
		if place == "pc":
			return [["Local Disk (C:)", "Local Disk", "102 GB free of 120 GB", "c"]]
		return [["Program Files", "File folder", "", ""], ["Users", "File folder", "", ""], ["Windows", "File folder", "", ""]]
	EXPLORER.open(root, "COC2_Explorer", "File Explorer", {
		"places": {"pc": {"path": ["This PC"], "up": ""}, "c": {"path": ["This PC", "Local Disk (C:)"], "up": "pc"}},
		"items": items,
		"on_open": func(_action: String, item_name: String): _host._show_free_toast("%s is not needed for this job." % item_name, 2.5, root),
		"nav": [["NavPC", "  🖥 This PC", "pc"], ["NavC", "      💽 Local Disk (C:)", "c"]],
		"start": "pc",
	})


# ------------------------------------------------------------------------------
# Adapter IPv4 settings
# ------------------------------------------------------------------------------

## Network Connections for PC_Main in COC 2.4: its Ethernet adapter and Properties.
func open_adapter_window(root: Control, adapter: String) -> void:
	var win := UI.light_window(root, "COC2_NetworkConnections", "Network Connections", Vector2(460, 240))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(UI.label("🔌 " + adapter, 15))
	var state := UI.label("", 12, UI.DIM)
	state.name = "AdapterState"
	state.text = "Connected, IPv4 " + STATIC_IP["ip"] if ipv4_done else "Connected, no valid IP address"
	body.add_child(state)
	add_properties_button(body, root, adapter, true)


func add_properties_button(parent: Control, root: Control, adapter: String, static_ip: bool) -> void:
	var b := Button.new()
	b.name = "AdapterProperties"
	b.text = " Properties: Internet Protocol Version 4 (TCP/IPv4) "
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.pressed.connect(open_ipv4.bind(root, adapter, static_ip))
	parent.add_child(b)


## `static_ip` true: the job wants the address typed in. False: obtained automatically from DHCP.
func open_ipv4(root: Control, adapter: String, static_ip: bool) -> void:
	if (_host.is_coc2_3 and _host._too_early(2)) or (_host.is_coc2_4 and _host._too_early(1)):
		return
	var win := UI.light_window(root, "COC2_IPv4", "%s: IPv4 Properties" % adapter, Vector2(470, 400))
	var body := win.get_meta("body") as VBoxContainer
	var group := ButtonGroup.new()
	var auto := CheckBox.new()
	auto.name = "ObtainAuto"
	auto.text = " Obtain an IP address automatically"
	auto.button_group = group
	var manual := CheckBox.new()
	manual.name = "UseStatic"
	manual.text = " Use the following IP address:"
	manual.button_group = group
	manual.button_pressed = true     # what the PC came with
	for c in [auto, manual]:
		c.add_theme_color_override("font_color", UI.TEXT)
		c.add_theme_color_override("font_hover_color", UI.TEXT)
		c.add_theme_color_override("font_pressed_color", UI.TEXT)
		c.add_theme_color_override("font_hover_pressed_color", UI.TEXT)
		UI.plain_check(c)
		body.add_child(c)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	body.add_child(grid)
	var fields := {}
	var start_values := {"ip": "10.0.0.50", "mask": "255.0.0.0", "gateway": "", "dns": ""} if not static_ip else {"ip": "", "mask": "", "gateway": "", "dns": ""}
	for spec in [["ip", "IP address:"], ["mask", "Subnet mask:"], ["gateway", "Default gateway:"], ["dns", "DNS server:"]]:
		grid.add_child(UI.label(spec[1], 12))
		var e := LineEdit.new()
		e.name = "Field_" + spec[0]
		e.text = STATIC_IP[spec[0]] if static_ip and ipv4_done else start_values[spec[0]]
		e.custom_minimum_size.x = 220
		var sb := UI.flat(Color.WHITE)
		sb.set_border_width_all(1)
		sb.border_color = Color(0.75, 0.78, 0.82)
		e.add_theme_stylebox_override("normal", sb)
		e.add_theme_stylebox_override("focus", sb)
		e.add_theme_color_override("font_color", UI.TEXT)
		grid.add_child(e)
		fields[spec[0]] = e
	var hint := UI.label("Job sheet: PC_Main  IP %s, mask %s, gateway %s, DNS %s" % [STATIC_IP["ip"], STATIC_IP["mask"], STATIC_IP["gateway"], STATIC_IP["dns"]] if static_ip else "Job sheet: PC_2 gets its address from the router's DHCP server.", 11, UI.DIM)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(hint)
	var msg := UI.label("", 12, Color(0.75, 0.1, 0.1))
	msg.name = "Message"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(msg)
	var ok := UI.flat_button(" OK ", Color.WHITE, UI.ACCENT, 13)
	ok.name = "OK"
	ok.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.custom_minimum_size.y = 34
	body.add_child(ok)
	ok.pressed.connect(func():
		var right := false
		if static_ip:
			right = manual.button_pressed
			for k in STATIC_IP:
				right = right and (fields[k] as LineEdit).text.strip_edges() == STATIC_IP[k]
		else:
			right = auto.button_pressed
		if not right:
			msg.text = "These settings don't match the job sheet."
			GameAudio.play("error", -8.0)
			return
		ipv4_done = true
		_mark_task()
		UI.success(win, "The IPv4 settings match the job sheet.")
	)


func _mark_task() -> void:
	if _host.is_coc2_3:
		_host._coc2_3_tasks_status[4] = true
		_host._update_task_tracker_coc2_3()
		_host._refresh_checklist_items_unified_active()
	elif _host.is_coc2_4:
		_host._coc2_4_tasks_status[8] = true
		_host._update_task_tracker_coc2_4()
		_host._refresh_checklist_items_unified_active()


## CMD on the PC whose adapter is not set yet: what it really shows. True when handled here.
func intercept_cmd(norm_cmd: String, out: TextEdit, wrong_ip: String, mask: String) -> bool:
	if ipv4_done or not (norm_cmd.begins_with("ipconfig") or norm_cmd.begins_with("ping1") or norm_cmd.begins_with("ping2")):
		return false
	if norm_cmd.begins_with("ipconfig"):
		out.text += "\nEthernet adapter:\n   IPv4 Address. . . . . . . . . . . : %s\n   Subnet Mask . . . . . . . . . . . : %s\n   Default Gateway . . . . . . . . . :\n\nThis address is not on the lab network (192.168.0.x). Check the adapter's IPv4 Properties.\n\n%s" % [wrong_ip, mask, PROMPT]
	else:
		out.text += "\nPING: transmit failed. General failure.\n\nThe adapter has no valid address yet. Check its IPv4 Properties.\n\n" + PROMPT
	out.scroll_vertical = out.get_line_count()
	return true
