# Scripts/coc1/Coc15Setup.gd
# COC 1.5 only: the rest of making the new system ready, on a PC that looks and works like WaysOS.
#   - No desktop shortcuts: File Explorer (taskbar button or Start) > This PC > WaysOS_BOOT (E:) >
#     Drivers_Apps (the installer pack made in COC 1.2); double-click an installer to run it.
#   - License agreements: the WaysOffice and WinArchiver installers only install after the license
#     terms are accepted.
#   - Device Manager like the real one: device tree, problem devices marked, Update driver. The sound
#     device has an outdated driver: Update driver > Browse my computer > E:\Drivers_Apps.
#   - WaysUpdate, reached like on a real PC: Start (the logo on the wallpaper's bar) > Settings >
#     Update & Security. Check, download and install, then restart: spinner, black screen, boot screen,
#     loading screen, welcome screen (Enter), desktop. Needs the network driver first.
#   - Every window has the same light WaysOS look (skin_windows) and moves by its title bar.
#   - Three seconds after the last task the mission completes (no Complete Assessment shortcut).
# COC_BaseScript creates this node in _setup_coc1_5_environment and calls the hooks below; no other
# mission or mode loads it.
extends Node

const LICENSES := {
	"office": ["WaysOffice Suite", "WAYSOFFICE SUITE LICENSE TERMS\n\n1. This copy is licensed for one workstation of the school laboratory.\n2. You may not copy, rent or redistribute the software.\n3. The product key must be activated within 30 days.\n4. Updates may be installed automatically."],
	"archive": ["WinArchiver", "WINARCHIVER END USER LICENSE AGREEMENT\n\n1. WinArchiver is free for personal and educational use.\n2. Commercial use requires a paid licence.\n3. The software is provided \"as is\", without warranty."],
}
const UPDATES := [
	"2026-11 Cumulative Update for WaysOS 10 (KB5031356)",
	"Security Intelligence Update for Ways Defender (KB2267602)",
	"WaysOS Malicious Software Removal Tool (KB890830)",
]
const AUDIO_OLD := "High Definition Audio Device (driver 6.0.1.2016, outdated)"
const AUDIO_NEW := "Realtek High Definition Audio (driver 6.0.9549.1)"

var accepted := {"office": false, "archive": false}
var audio_updated := false
var updates_installed := false

var _host: Node = null


func setup(host: Node) -> void:
	_host = host


func extras_done() -> bool:
	return audio_updated and updates_installed


# ------------------------------------------------------------------------------
# License agreements
# ------------------------------------------------------------------------------

## The license terms and the "I accept" box, added to an installer window.
func license_box(product: String) -> VBoxContainer:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var hdr := Label.new()
	hdr.text = "📜 License Agreement: " + LICENSES[product][0]
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	box.add_child(hdr)
	var terms := TextEdit.new()
	terms.editable = false
	terms.text = LICENSES[product][1]
	terms.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	terms.custom_minimum_size = Vector2(0, 74)
	terms.add_theme_font_size_override("font_size", 11)
	box.add_child(terms)
	var chk := CheckBox.new()
	chk.name = "AcceptLicense"
	chk.text = " I accept the terms in the License Agreement"
	chk.button_pressed = accepted[product]
	chk.toggled.connect(func(on: bool): accepted[product] = on)
	box.add_child(chk)
	return box


## Installer gate: false (with a message) until the license is accepted.
func license_ok(product: String) -> bool:
	if accepted[product]:
		return true
	_host._show_coc1_5_alert("📜 LICENSE AGREEMENT", "Setup cannot continue. Read the %s license terms and tick 'I accept' to install." % LICENSES[product][0], true)
	return false


# ------------------------------------------------------------------------------
# Desktop without shortcuts, File Explorer
# ------------------------------------------------------------------------------

const EXPLORER_PLACES := {
	"pc": {"path": ["This PC"], "up": ""},
	"c": {"path": ["This PC", "Local Disk (C:)"], "up": "pc"},
	"usb": {"path": ["This PC", "WaysOS_BOOT (E:)"], "up": "pc"},
	"pack": {"path": ["This PC", "WaysOS_BOOT (E:)", "Drivers_Apps"], "up": "usb"},
}
## The installer pack made in COC 1.2: file, type, size, what double-clicking it does.
const PACK := [
	["Display_Driver_GPU.exe", "Application", "412 MB", "gpu"],
	["Network_Driver_LAN.exe", "Application", "38 MB", "lan"],
	["Audio_Driver_HD.exe", "Application", "96 MB", "audio"],
	["WaysOffice_Setup.exe", "Application", "1.9 GB", "office"],
	["WinArchiver_Setup.exe", "Application", "4 MB", "archive"],
]
const WIN_SELECT := Color(0.8, 0.9, 1.0)
const UI := preload("res://Scripts/coc1/Coc1Ui.gd")
const EXPLORER := preload("res://Scripts/coc1/Coc1Explorer.gd")

var _launchers := {}             # "gpu" / "lan" / "office" / "archive" -> Callable from COC_BaseScript
var _completing := false
var _restarting := false


## No desktop shortcuts: the installers are reached through File Explorer (taskbar or Start), the
## Device Manager and Settings through Start. `launchers` opens the installers the host builds.
func use_clean_desktop(root: Control, icons: Control, launchers: Dictionary) -> void:
	icons.visible = false
	_launchers = launchers
	var explorer := _flat_button("📁", WIN_TEXT, Color(0, 0, 0, 0), 20)
	explorer.name = "TaskbarExplorer"
	explorer.tooltip_text = "File Explorer"
	explorer.alignment = HORIZONTAL_ALIGNMENT_CENTER
	explorer.anchor_left = 0.05
	explorer.anchor_right = 0.095
	explorer.anchor_top = 0.925
	explorer.anchor_bottom = 1.0
	root.add_child(explorer)
	explorer.pressed.connect(func(): open_explorer(root))


func open_explorer(root: Control, place: String = "pc") -> Node:
	return EXPLORER.open(root, "COC15_Explorer", "File Explorer", {
		"places": EXPLORER_PLACES,
		"items": _explorer_items,
		"on_open": func(action: String, item_name: String): _explorer_run(root, action, item_name),
		"on_enter": _explorer_entered,
		"nav": [["NavPC", "  🖥 This PC", "pc"], ["NavC", "      💽 Local Disk (C:)", "c"], ["NavUSB", "      🔌 WaysOS_BOOT (E:)", "usb"]],
		"start": place,
	})


## Opening Drivers_Apps on the USB is the first task.
func _explorer_entered(to: String) -> void:
	if to == "pack" and not _host._coc1_5_task1_drivers_opened:
		_host._coc1_5_task1_drivers_opened = true
		_refresh_host()


## [name, type, size, action]: a place name to open, or a launcher key for the installers.
func _explorer_items(place: String) -> Array:
	match place:
		"pc":
			return [["Local Disk (C:)", "Local Disk", "95 GB free of 119 GB", "c"], ["WaysOS_BOOT (E:)", "USB Drive", "9.6 GB free of 14 GB", "usb"]]
		"c":
			return [["Program Files", "File folder", "", ""], ["Users", "File folder", "", ""], ["Windows", "File folder", "", ""]]
		"usb":
			return [["boot", "File folder", "", ""], ["efi", "File folder", "", ""], ["sources", "File folder", "", ""], ["Drivers_Apps", "File folder", "", "pack"], ["autorun.inf", "Setup Information", "1 KB", ""], ["bootmgr", "System file", "405 KB", ""], ["setup.exe", "Application", "92 KB", ""]]
		"pack":
			return PACK
	return []


## Runs an installer from the pack.
func _explorer_run(root: Control, action: String, item_name: String) -> void:
	if action == "audio":
		_host._show_coc1_5_alert("🔊 AUDIO DRIVER", "This package updates the sound device's driver. Use Device Manager: select the sound device > Update driver > Browse my computer > E:\\Drivers_Apps.")
	elif _launchers.has(action):
		(_launchers[action] as Callable).call()
	else:
		_host._show_free_toast("%s is not needed for this job." % item_name, 2.5, root)


# ------------------------------------------------------------------------------
# Device Manager
# ------------------------------------------------------------------------------

var _dm_expanded := {}           # category -> open
var _dm_selected := ""           # device id


## The devices by category: [category, icon, [[id, name, state]]]; state "ok", "missing" or "outdated".
## Categories with a problem open by themselves, like on a real PC.
func _dm_categories() -> Array:
	var gpu: bool = _host._coc1_5_task2_gpu_installed
	var lan: bool = _host._coc1_5_task3_lan_installed
	var cats := [
		["Audio inputs and outputs", "🔈", [["spk", "Speakers (High Definition Audio Device)", "ok"]]],
		["Computer", "🖥", [["acpi", "ACPI x64-based PC", "ok"]]],
		["Disk drives", "💽", [["ssd", "WAYS SSD 120GB", "ok"], ["usbdisk", "WaysOS_BOOT USB Device", "ok"]]],
		["Display adapters", "🖵", [["gpu", "WaysOS Virtual HD Graphics" if gpu else "WaysOS Basic Display Adapter", "ok" if gpu else "missing"]]],
		["Keyboards", "⌨", [["kb", "HID Keyboard Device", "ok"]]],
		["Mice and other pointing devices", "🖱", [["mouse", "HID-compliant mouse", "ok"]]],
		["Monitors", "🖵", [["mon", "Generic PnP Monitor", "ok"]]],
	]
	if lan:
		cats.append(["Network adapters", "🌐", [["lan", "Realtek Gigabit Network Controller", "ok"]]])
	else:
		cats.append(["Other devices", "❓", [["eth", "Ethernet Controller", "missing"]]])
	cats.append(["Processors", "▣", [["cpu", "12th Gen Intel(R) Core(TM) i7-12700K", "ok"]]])
	cats.append(["Sound, video and game controllers", "🔊", [["audio", AUDIO_NEW if audio_updated else AUDIO_OLD, "ok" if audio_updated else "outdated"]]])
	cats.append(["System devices", "⚙", [["pci", "PCI Express Root Complex", "ok"]]])
	cats.append(["Universal Serial Bus controllers", "🔌", [["usb", "USB Root Hub (USB 3.0)", "ok"]]])
	return cats


func open_device_manager(root: Control) -> void:
	var old := root.get_node_or_null("DeviceManagerWindow") as Control
	var at := old.position if old else Vector2(-1, -1)
	var win := _light_window(root, "DeviceManagerWindow", "Device Manager", Vector2(600, 440), at)
	var body := win.get_meta("body") as VBoxContainer
	body.add_theme_constant_override("separation", 6)
	var menu := _wlabel("File      Action      View      Help", 12, WIN_DIM)
	body.add_child(menu)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	body.add_child(bar)
	var update := _flat_button(" ⬆ Update driver ", WIN_TEXT, Color(0.92, 0.92, 0.94), 12)
	update.name = "UpdateDriverButton"
	bar.add_child(update)
	var scan := _flat_button(" 🔍 Scan for hardware changes ", WIN_TEXT, Color(0.92, 0.92, 0.94), 12)
	scan.name = "ScanButton"
	bar.add_child(scan)
	var tree_page := PanelContainer.new()
	tree_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var tree_sb := _flat(Color.WHITE)
	tree_sb.set_border_width_all(1)
	tree_sb.border_color = Color(0.8, 0.82, 0.86)
	tree_page.add_theme_stylebox_override("panel", tree_sb)
	body.add_child(tree_page)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	tree_page.add_child(scroll)
	var tree := VBoxContainer.new()
	tree.name = "Tree"
	tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree.add_theme_constant_override("separation", 0)
	scroll.add_child(tree)
	var status := _wlabel("", 11, WIN_DIM)
	status.name = "Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)
	update.pressed.connect(func(): _dm_update_driver(win, root))
	scan.pressed.connect(func():
		status.text = "Scanning for hardware changes..."
		_dm_refresh(win, root)
	)
	_dm_selected = ""
	_dm_refresh(win, root)


func _dm_refresh(win: Control, root: Control) -> void:
	if not is_instance_valid(win):
		return
	var tree := win.find_child("Tree", true, false) as VBoxContainer
	for c in tree.get_children():
		c.queue_free()
	tree.add_child(_wlabel("  ▾ 🖥 PC-01", 12))
	var selected_state := ""
	var selected_name := ""
	for cat in _dm_categories():
		var cat_name: String = cat[0]
		var problem := false
		for d in cat[2]:
			if d[2] != "ok":
				problem = true
		var open: bool = _dm_expanded.get(cat_name, problem)
		var cb := _flat_button("      %s %s %s" % ["▾" if open else "▸", cat[1], cat_name], WIN_TEXT, Color.WHITE, 12)
		cb.name = "Cat_" + cat_name.replace(" ", "").replace(",", "")
		cb.custom_minimum_size.y = 24
		cb.pressed.connect(func():
			_dm_expanded[cat_name] = not open
			_dm_refresh.call_deferred(win, root)
		)
		tree.add_child(cb)
		if not open:
			continue
		for d in cat[2]:
			var mark := "⚠ " if d[2] != "ok" else ""
			var db := _flat_button("              %s%s" % [mark, d[1]], Color(0.65, 0.4, 0.0) if d[2] != "ok" else WIN_TEXT, WIN_SELECT if d[0] == _dm_selected else Color.WHITE, 12)
			db.name = "Dev_" + d[0]
			db.custom_minimum_size.y = 24
			var dev_id: String = d[0]
			db.pressed.connect(func():
				_dm_selected = dev_id
				_dm_refresh.call_deferred(win, root)
			)
			tree.add_child(db)
			if d[0] == _dm_selected:
				selected_state = d[2]
				selected_name = d[1]
	var status := win.find_child("Status", true, false) as Label
	match selected_state:
		"":
			status.text = "Select a device to see its status. A ⚠ mark means the device needs a driver."
		"ok":
			status.text = "%s: This device is working properly." % selected_name
		"missing":
			var setup := "Display_Driver_GPU.exe" if _dm_selected == "gpu" else "Network_Driver_LAN.exe"
			status.text = "%s: The drivers for this device are not installed. (Code 28)  Run %s from E:\\Drivers_Apps." % [selected_name, setup]
		"outdated":
			status.text = "%s: An updated driver is in E:\\Drivers_Apps. Use Update driver > Browse my computer." % selected_name
	(win.find_child("UpdateDriverButton", true, false) as Button).disabled = _dm_selected == ""
	# Driver health verified: every device works and Device Manager shows it
	if _host._coc1_5_task2_gpu_installed and _host._coc1_5_task3_lan_installed and audio_updated and not _host._coc1_5_task6_device_manager_verified:
		_host._coc1_5_task6_device_manager_verified = true
		_refresh_host()


func _dm_update_driver(win: Control, root: Control) -> void:
	match _dm_selected:
		"audio":
			if audio_updated:
				_host._show_coc1_5_alert("ℹ️ DRIVER UP TO DATE", "The best driver for this device is already installed.")
			else:
				_open_update_driver(root, func(): _dm_refresh(win, root))
		"gpu", "eth":
			var gpu := _dm_selected == "gpu"
			_host._show_coc1_5_alert("⚠️ DRIVER NOT FOUND", "WaysOS could not find a driver for this device. Run %s from E:\\Drivers_Apps (File Explorer) to install it." % ("Display_Driver_GPU.exe" if gpu else "Network_Driver_LAN.exe"), true)
		_:
			_host._show_coc1_5_alert("ℹ️ DRIVER UP TO DATE", "The best drivers for this device are already installed.")


# ------------------------------------------------------------------------------
# One look for every window (installers, alerts): the light WaysOS style
# ------------------------------------------------------------------------------

const SKIN_SKIP := ["Tracker", "StartMenu", "Completed", "Completion", "Restart", "Taskbar"]


## Gives the host's COC 1.5 windows (installers, alerts) the same light look as Settings and Device
## Manager. Runs every quarter second from COC_BaseScript (colours set later by a window are fixed too).
func skin_windows(overlay: Node) -> void:
	var wins: Array = []
	for top in overlay.get_children():
		if top is PanelContainer:
			wins.append(top)
		elif top is Control:
			for c in top.get_children():
				if c is PanelContainer:
					wins.append(c)
	for w in wins:
		if w == _host._quest_completed_window:
			continue
		var skip := false
		for word in SKIN_SKIP:
			if word in String(w.name):
				skip = true
		if skip:
			continue
		var light: bool = w.has_meta("coc15_light")
		if not light and not w.has_meta("coc15_skinned"):
			w.set_meta("coc15_skinned", true)
			var sb := _flat(Color(0.97, 0.97, 0.98))
			sb.set_border_width_all(1)
			sb.border_color = WIN_ACCENT
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 10
			w.add_theme_stylebox_override("panel", sb)
		for n in w.find_children("*", "", true, false):
			if n is Label:
				_dark_text(n as Label, "font_color")
			elif light:
				continue
			elif n is CheckBox:
				for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
					(n as Control).add_theme_color_override(c, WIN_TEXT)
			elif n is Button and not n.has_meta("coc15_btn"):
				n.set_meta("coc15_btn", true)
				var b := n as Button
				var close: bool = b.text.strip_edges() in ["✕", "X", "×"]
				var sb := _flat(Color(0, 0, 0, 0) if close else Color(0.9, 0.9, 0.92))
				if not close:
					sb.set_border_width_all(1)
					sb.border_color = Color(0.68, 0.7, 0.74)
				for state in ["normal", "hover", "pressed", "hover_pressed"]:
					b.add_theme_stylebox_override(state, sb)
				var dis := _flat(Color(0.95, 0.95, 0.96))
				b.add_theme_stylebox_override("disabled", dis)
				for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
					b.add_theme_color_override(c, WIN_TEXT)
				b.add_theme_color_override("font_disabled_color", WIN_DIM)
			elif (n is TextEdit or n is LineEdit) and not n.has_meta("coc15_btn"):
				n.set_meta("coc15_btn", true)
				var tb := _flat(Color.WHITE)
				tb.set_border_width_all(1)
				tb.border_color = Color(0.75, 0.78, 0.82)
				for state in ["normal", "read_only", "focus"]:
					(n as Control).add_theme_stylebox_override(state, tb)
				(n as Control).add_theme_color_override("font_color", WIN_TEXT)
				(n as Control).add_theme_color_override("font_readonly_color", WIN_TEXT)


## Light text (made for the dark windows) turned dark enough to read on white: greys become the text
## colour, colours keep their hue.
func _dark_text(l: Label, key: String) -> void:
	var c := l.get_theme_color(key)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	if c.v <= 0.6:
		return
	l.add_theme_color_override(key, WIN_TEXT if c.s < 0.3 else Color.from_hsv(c.h, maxf(c.s, 0.7), 0.5))


func _wlabel(text: String, size: int = 12, color: Color = WIN_TEXT) -> Label:
	return UI.label(text, size, color)


## Called whenever COC 1.5 progress changes: three seconds after the last task the mission completes
## (there is no Complete Assessment shortcut any more).
func on_progress() -> void:
	if _completing or not _host._coc1_5_all_done():
		return
	if _restarting:
		return      # the restart finishes first; _finish_after_restart calls this again
	_completing = true
	await get_tree().create_timer(3.0).timeout
	if is_instance_valid(_host):
		_host._show_coc1_5_quest_completed_window()

func _open_update_driver(root: Control, on_done: Callable) -> void:
	var win := _light_window(root, "COC15_UpdateDriver", "Update Drivers - High Definition Audio Device", Vector2(480, 300))
	var body := win.get_meta("body") as VBoxContainer
	var q := _wlabel("How do you want to search for drivers?", 15)
	body.add_child(q)
	var result := _wlabel("", 12)
	result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var auto_btn := _flat_button("  🔎 Search automatically for drivers  ", WIN_TEXT, Color(0.92, 0.92, 0.94), 13)
	auto_btn.custom_minimum_size.y = 40
	body.add_child(auto_btn)
	var browse_btn := _flat_button("  📁 Browse my computer for drivers  ", WIN_TEXT, Color(0.92, 0.92, 0.94), 13)
	browse_btn.custom_minimum_size.y = 40
	body.add_child(browse_btn)
	body.add_child(result)
	auto_btn.pressed.connect(func():
		result.text = "WaysOS could not find a newer driver online. Use the driver from your installer pack: Browse my computer."
		result.add_theme_color_override("font_color", Color(0.65, 0.4, 0.0))
	)
	browse_btn.pressed.connect(func():
		auto_btn.visible = false
		browse_btn.visible = false
		q.text = "Search for drivers in this location:"
		result.text = ""
		for path in ["C:\\Windows\\Temp", "E:\\Drivers_Apps", "D:\\"]:
			var b := _flat_button("  📁 " + path + "  ", WIN_TEXT, Color(0.92, 0.92, 0.94), 13)
			b.custom_minimum_size.y = 34
			body.add_child(b)
			b.pressed.connect(func():
				if path != "E:\\Drivers_Apps":
					result.text = "No driver for this device was found in %s. The installer pack is on the USB (E:)." % path
					result.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
					return
				for c in body.get_children():
					if c is Button: c.disabled = true
				result.text = "Installing driver from E:\\Drivers_Apps\\Audio_Driver_HD.exe ..."
				result.add_theme_color_override("font_color", WIN_TEXT)
				await get_tree().create_timer(1.2).timeout
				audio_updated = true
				_refresh_host()
				on_done.call()
				result.text = "✅ WaysOS has successfully updated your driver:\n" + AUDIO_NEW
				result.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
			)
		body.move_child(result, body.get_child_count() - 1)
	)


# ------------------------------------------------------------------------------
# WaysUpdate
# ------------------------------------------------------------------------------

## The wallpaper (MAIN SCREEN.png) has its own white taskbar: the drawn one is hidden, the logo at its
## left end becomes the Start button and the network status sits on the bar's right end.
func use_wallpaper_taskbar(root: Control, taskbar: Control, net_label: Label) -> void:
	taskbar.visible = false
	if net_label:
		net_label.reparent(root)
		net_label.anchor_left = 1.0
		net_label.anchor_right = 1.0
		net_label.anchor_top = 0.925
		net_label.anchor_bottom = 1.0
		net_label.offset_left = -260
		net_label.offset_right = -16
		net_label.offset_top = 0
		net_label.offset_bottom = 0
		net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		net_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		net_label.add_theme_color_override("font_color", Color(0.15, 0.17, 0.22))
	var start := Button.new()
	start.name = "WallpaperStartButton"
	start.flat = true
	start.tooltip_text = "Start"
	start.anchor_left = 0.0
	start.anchor_right = 0.045
	start.anchor_top = 0.925
	start.anchor_bottom = 1.0
	start.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		start.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	root.add_child(start)
	start.pressed.connect(_toggle_start_menu.bind(root))


## COC 1.5 Start menu, laid out like the WaysOS (Windows 10 style) one: a strip of icons on the left
## (account, documents, pictures, Settings, power), the app list, and tiles. Only Settings and
## Device Manager open anything; this job needs nothing else.
func _toggle_start_menu(root: Control) -> void:
	var old := root.get_node_or_null("COC15_StartMenu")
	if old:
		old.queue_free()
		return
	var menu := PanelContainer.new()
	menu.name = "COC15_StartMenu"
	menu.anchor_top = 0.925
	menu.anchor_bottom = 0.925
	menu.offset_left = 0
	menu.offset_right = 470
	menu.offset_top = -400
	menu.grow_vertical = Control.GROW_DIRECTION_BEGIN
	menu.add_theme_stylebox_override("panel", _flat(Color(0.13, 0.13, 0.15)))
	root.add_child(menu)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 0)
	menu.add_child(row)

	# Left strip: account at the top; documents, pictures, Settings and power at the bottom
	var strip := VBoxContainer.new()
	strip.custom_minimum_size.x = 48
	row.add_child(strip)
	strip.add_child(_start_icon("☰", "Start"))
	var grow := Control.new()
	grow.size_flags_vertical = Control.SIZE_EXPAND_FILL
	strip.add_child(grow)
	var account := _start_icon("👤", _host._coc1_user_name())
	strip.add_child(account)
	var docs := _start_icon("📄", "File Explorer")
	strip.add_child(docs)
	docs.pressed.connect(func():
		menu.queue_free()
		open_explorer(root)
	)
	strip.add_child(_start_icon("🖼", "Pictures"))
	var gear := _start_icon("⚙", "Settings")
	gear.name = "StripSettings"
	strip.add_child(gear)
	var power := _start_icon("⏻", "Power")
	strip.add_child(power)
	power.pressed.connect(func(): _host._show_free_toast("Restart from WaysUpdate when the updates ask for it.", 3.0, root))

	# App list
	var apps := VBoxContainer.new()
	apps.custom_minimum_size.x = 200
	apps.add_theme_constant_override("separation", 2)
	row.add_child(apps)
	var who := Label.new()
	who.text = "  👤 " + _host._coc1_user_name()
	who.add_theme_font_size_override("font_size", 13)
	who.add_theme_color_override("font_color", Color.WHITE)
	who.custom_minimum_size.y = 34
	who.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	apps.add_child(who)
	var open_settings := func():
		menu.queue_free()
		_open_settings(root)
	var open_devmgr := func():
		menu.queue_free()
		_host._open_coc1_5_device_manager(root)
	gear.pressed.connect(open_settings)
	var open_explorer_menu := func():
		menu.queue_free()
		open_explorer(root)
	for entry in [["D", "🛠  Device Manager", open_devmgr], ["F", "📁  File Explorer", open_explorer_menu], ["S", "⚙  Settings", open_settings]]:
		var letter := Label.new()
		letter.text = "  " + entry[0]
		letter.add_theme_font_size_override("font_size", 12)
		letter.add_theme_color_override("font_color", Color(0.75, 0.75, 0.8))
		apps.add_child(letter)
		var b := _flat_button(entry[1], Color.WHITE, Color(0, 0, 0, 0), 13)
		b.name = "App_" + entry[0]
		b.custom_minimum_size.y = 34
		b.pressed.connect(entry[2])
		apps.add_child(b)

	# Tiles
	var tiles_box := VBoxContainer.new()
	tiles_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(tiles_box)
	var tiles_title := Label.new()
	tiles_title.text = "  Productivity"
	tiles_title.add_theme_font_size_override("font_size", 12)
	tiles_title.add_theme_color_override("font_color", Color(0.85, 0.85, 0.9))
	tiles_title.custom_minimum_size.y = 34
	tiles_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	tiles_box.add_child(tiles_title)
	var tiles := GridContainer.new()
	tiles.columns = 2
	tiles.add_theme_constant_override("h_separation", 4)
	tiles.add_theme_constant_override("v_separation", 4)
	tiles_box.add_child(tiles)
	for spec in [["⚙\nSettings", open_settings], ["🛠\nDevice Manager", open_devmgr], ["📁\nFile Explorer", open_explorer_menu]]:
		var t := _flat_button(spec[0], Color.WHITE, Color(0.0, 0.47, 0.84), 12)
		t.alignment = HORIZONTAL_ALIGNMENT_CENTER
		t.custom_minimum_size = Vector2(96, 96)
		t.pressed.connect(spec[1])
		tiles.add_child(t)


func _start_icon(icon: String, tip: String) -> Button:
	var b := _flat_button(icon, Color.WHITE, Color(0, 0, 0, 0), 16)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(48, 44)
	return b


const SETTINGS_PAGES := [
	["🖥", "System", "Display, sound, notifications, power"],
	["⌨", "Devices", "Bluetooth, printers, mouse"],
	["📱", "Phone", "Link your Android, iPhone"],
	["🌐", "Network & Internet", "Wi-Fi, airplane mode, VPN"],
	["🎨", "Personalization", "Background, lock screen, colors"],
	["▦", "Apps", "Uninstall, defaults, optional features"],
	["👤", "Accounts", "Your accounts, email, sync, work, family"],
	["🕒", "Time & Language", "Speech, region, date"],
	["🎮", "Gaming", "Xbox Bar, captures, Game Mode"],
	["♿", "Ease of Access", "Narrator, magnifier, high contrast"],
	["🔒", "Privacy", "Location, camera, microphone"],
	["🔄", "Update & Security", "WaysUpdate, recovery, backup"],
]
const WIN_TEXT := Color(0.1, 0.1, 0.12)
const WIN_DIM := Color(0.38, 0.38, 0.42)
const WIN_ACCENT := Color(0.0, 0.47, 0.84)


## Settings home like the real one: a light window, "Find a setting" search and the category tiles.
## Update & Security leads to WaysUpdate.
func _open_settings(root: Control, at: Vector2 = Vector2(-1, -1)) -> void:
	var win := _light_window(root, "COC15_Settings", "Settings", Vector2(660, 430), at)
	var body := win.get_meta("body") as VBoxContainer
	var heading := Label.new()
	heading.text = "WaysOS Settings"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", WIN_TEXT)
	body.add_child(heading)
	var search := LineEdit.new()
	search.name = "FindSetting"
	search.placeholder_text = "🔍  Find a setting"
	search.custom_minimum_size = Vector2(320, 30)
	search.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var search_sb := _flat(Color.WHITE)
	search_sb.set_border_width_all(1)
	search_sb.border_color = Color(0.6, 0.6, 0.65)
	search_sb.content_margin_left = 8
	search.add_theme_stylebox_override("normal", search_sb)
	search.add_theme_stylebox_override("focus", search_sb)
	search.add_theme_color_override("font_color", WIN_TEXT)
	search.add_theme_color_override("font_placeholder_color", WIN_DIM)
	body.add_child(search)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	var note := Label.new()
	note.name = "Note"
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", WIN_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(note)
	for pg in SETTINGS_PAGES:
		var tile := _flat_button("", WIN_TEXT, Color.WHITE, 12)
		tile.name = "Page_" + String(pg[1]).replace(" ", "").replace("&", "")
		tile.text = "%s Update & Security" % pg[0] if pg[1] == "Update & Security" else ""
		tile.custom_minimum_size = Vector2(200, 64)
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.add_theme_color_override("font_color", Color(0, 0, 0, 0))   # the drawn labels show the text
		var inner := HBoxContainer.new()
		inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		inner.offset_left = 8
		inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(inner)
		var ic := Label.new()
		ic.text = pg[0]
		ic.add_theme_font_size_override("font_size", 22)
		ic.add_theme_color_override("font_color", WIN_ACCENT)
		ic.custom_minimum_size.x = 34
		ic.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		inner.add_child(ic)
		var txt := VBoxContainer.new()
		txt.alignment = BoxContainer.ALIGNMENT_CENTER
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		txt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		inner.add_child(txt)
		var t1 := Label.new()
		t1.text = pg[1]
		t1.add_theme_font_size_override("font_size", 13)
		t1.add_theme_color_override("font_color", WIN_TEXT)
		txt.add_child(t1)
		var t2 := Label.new()
		t2.text = pg[2]
		t2.add_theme_font_size_override("font_size", 10)
		t2.add_theme_color_override("font_color", WIN_DIM)
		t2.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.add_child(t2)
		grid.add_child(tile)
		var title: String = pg[1]
		tile.pressed.connect(func():
			if title == "Update & Security":
				var pos := win.position
				win.queue_free()
				_open_waysupdate(root, pos)
			else:
				note.text = "%s is not part of this job. System updates are under Update & Security." % title
		)
	search.text_changed.connect(func(q: String):
		for tile in grid.get_children():
			var words := String(tile.name).to_lower()
			tile.visible = q.strip_edges() == "" or q.strip_edges().to_lower().replace(" ", "").replace("&", "") in words \
				or (q.to_lower().strip_edges() in "update windows waysupdate security" and "update" in words)
	)


## Settings > Update & Security > WaysUpdate: the side menu of the real page and the update status.
func _open_waysupdate(root: Control, at: Vector2 = Vector2(-1, -1)) -> void:
	if root.get_node_or_null("COC15_WaysUpdate"):
		return
	var win := _light_window(root, "COC15_WaysUpdate", "Settings", Vector2(660, 430), at)
	var body := win.get_meta("body") as VBoxContainer
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	body.add_child(split)

	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 190
	side.add_theme_constant_override("separation", 2)
	split.add_child(side)
	var home := _flat_button("⌂  Home", WIN_TEXT, Color(0, 0, 0, 0), 13)
	home.name = "Home"
	home.pressed.connect(func():
		var pos := win.position
		win.queue_free()
		_open_settings(root, pos)
	)
	side.add_child(home)
	var section := Label.new()
	section.text = "  Update & Security"
	section.add_theme_font_size_override("font_size", 13)
	section.add_theme_color_override("font_color", WIN_TEXT)
	section.custom_minimum_size.y = 28
	side.add_child(section)
	for item in ["🔄  WaysUpdate", "⇅  Delivery Optimization", "🛡  Ways Security", "⬆  Backup", "🔧  Troubleshoot", "↺  Recovery", "✔  Activation"]:
		var selected: bool = "WaysUpdate" in item
		var b := _flat_button(item, WIN_ACCENT if selected else WIN_TEXT, Color(0.9, 0.93, 0.97) if selected else Color(0, 0, 0, 0), 12)
		b.custom_minimum_size.y = 30
		side.add_child(b)
		if not selected:
			b.pressed.connect(func(): _host._show_free_toast("Only WaysUpdate is part of this job.", 2.0, root))

	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	split.add_child(page)
	var heading := Label.new()
	heading.text = "WaysUpdate"
	heading.add_theme_font_size_override("font_size", 20)
	heading.add_theme_color_override("font_color", WIN_TEXT)
	page.add_child(heading)
	var status := Label.new()
	status.name = "Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_theme_font_size_override("font_size", 13)
	status.add_theme_color_override("font_color", WIN_TEXT)
	page.add_child(status)
	var list := VBoxContainer.new()
	page.add_child(list)
	var bar := ProgressBar.new()
	bar.visible = false
	bar.custom_minimum_size.y = 14
	page.add_child(bar)
	var action := _flat_button("", Color.WHITE, WIN_ACCENT, 13)
	action.name = "Action"
	action.alignment = HORIZONTAL_ALIGNMENT_CENTER
	action.custom_minimum_size = Vector2(170, 34)
	action.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	page.add_child(action)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	for extra in ["⏸  Pause updates for 7 days", "🕒  Change active hours", "↻  View update history", "⚙  Advanced options"]:
		var l := Label.new()
		l.text = extra
		l.add_theme_font_size_override("font_size", 12)
		l.add_theme_color_override("font_color", WIN_DIM)
		page.add_child(l)

	if updates_installed:
		status.text = "✅ You're up to date\nLast checked: today"
		action.text = "Check for updates"
		action.pressed.connect(func(): status.text = "✅ You're up to date\nLast checked: just now")
		return
	status.text = "Updates available?\nLast checked: never"
	action.text = "Check for updates"
	var stage := [0]
	action.pressed.connect(func():
		match stage[0]:
			0:
				if not _host._coc1_5_task3_lan_installed:
					status.text = "❌ We couldn't connect to the update service. Check your network connection (install the network driver first)."
					status.add_theme_color_override("font_color", Color(0.8, 0.1, 0.1))
					return
				action.disabled = true
				status.text = "Checking for updates..."
				status.add_theme_color_override("font_color", WIN_TEXT)
				await get_tree().create_timer(0.8).timeout
				status.text = "Updates available\nLast checked: just now"
				for u in UPDATES:
					var l := Label.new()
					l.text = "  •  " + u
					l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					l.add_theme_font_size_override("font_size", 11)
					l.add_theme_color_override("font_color", WIN_TEXT)
					list.add_child(l)
				action.text = "Download & install"
				action.disabled = false
				stage[0] = 1
			1:
				action.disabled = true
				status.text = "Downloading and installing updates..."
				bar.visible = true
				var tw := create_tween()
				tw.tween_property(bar, "value", 100.0, 1.6)
				await tw.finished
				status.text = "⚠ Restart required\nYour device will restart to finish installing the updates."
				status.add_theme_color_override("font_color", Color(0.65, 0.4, 0.0))
				action.text = "Restart now"
				action.disabled = false
				stage[0] = 2
			2:
				action.disabled = true
				win.queue_free()
				await _restart_after_updates(root)
				updates_installed = true
				_refresh_host()
				_finish_after_restart(root)
	)


## The restart after the updates, each screen about 2 seconds: "Working on updates" with a spinner,
## black screen, boot screen, loading screen with a spinner, welcome screen, then the desktop again.
func _restart_after_updates(root: Control) -> void:
	_restarting = true
	var cover := ColorRect.new()
	cover.name = "COC15_Restart"
	cover.color = Color.BLACK
	cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cover.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(cover)
	var picture := TextureRect.new()
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	cover.add_child(picture)
	var caption := Label.new()
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.anchor_right = 1.0
	caption.anchor_top = 0.62
	caption.anchor_bottom = 0.62
	caption.add_theme_font_size_override("font_size", 18)
	cover.add_child(caption)
	var spinner := RoundLoadingSpinner.new()
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.5
	spinner.anchor_bottom = 0.5
	spinner.offset_left = -24
	spinner.offset_right = 24
	spinner.offset_top = -24
	spinner.offset_bottom = 24
	cover.add_child(spinner)
	var black := ImageTexture.create_from_image(Image.create(4, 4, false, Image.FORMAT_RGB8))
	var steps := [
		["", "Working on updates  100% complete\nDon't turn off your computer", true],
		["", "", false],
		["res://assets/Screens/BOOT SCREEN.png", "", true],
		["res://assets/Screens/LOADING SCREEN.png", "", true],
	]
	for st in steps:
		var tex: Texture2D = load(st[0]) if st[0] != "" else null
		picture.texture = tex
		caption.text = st[1]
		spinner.visible = st[2]
		_host._apply_screen_texture_to_main_pc_3d(tex if tex else black)
		await get_tree().create_timer(2.0).timeout

	# Welcome screen: the account name and its sign-in button, like the first start-up
	var welcome := load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	picture.texture = welcome
	caption.text = ""
	spinner.visible = false
	if welcome:
		_host._apply_screen_texture_to_main_pc_3d(welcome)
	var box := VBoxContainer.new()
	box.name = "WelcomeBox"
	box.anchor_left = 0.5
	box.anchor_right = 0.5
	box.anchor_top = 0.5
	box.anchor_bottom = 0.5
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = 35.0
	box.offset_bottom = 150.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	cover.add_child(box)
	var user_lbl := Label.new()
	user_lbl.text = _host._coc1_user_name()
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	user_lbl.add_theme_font_size_override("font_size", 28)
	user_lbl.add_theme_color_override("font_color", Color.WHITE)
	box.add_child(user_lbl)
	var enter := Button.new()
	enter.name = "COC15_WelcomeEnter"
	enter.text = "Enter"
	enter.custom_minimum_size = Vector2(120, 36)
	enter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter.add_theme_font_size_override("font_size", 16)
	enter.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.add_child(enter)
	await enter.pressed
	var desktop := load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	if desktop:
		_host._apply_screen_texture_to_main_pc_3d(desktop)
	cover.queue_free()
	_restarting = false


## Back on the desktop: the mission completes 3 seconds later when every task is done (on_progress).
func _finish_after_restart(root: Control) -> void:
	if not _host._coc1_5_all_done():
		_host._show_free_toast("Updates installed. Finish the remaining tasks in Task Progress.", 4.0, root)
		return
	on_progress()


func _refresh_host() -> void:
	_host._update_task_tracker_coc1_5()
	_host._refresh_checklist_items_unified_active()


func _flat(color: Color) -> StyleBoxFlat:
	return UI.flat(color)


## A button drawn flat in one colour in every state (no hover effect on the PC screen).
func _flat_button(text: String, font: Color, bg: Color, font_size: int) -> Button:
	return UI.flat_button(text, font, bg, font_size)


## A light WaysOS app window (Coc1Ui).
func _light_window(root: Control, node_name: String, title: String, size: Vector2, at: Vector2 = Vector2(-1, -1)) -> PanelContainer:
	return UI.light_window(root, node_name, title, size, at)
