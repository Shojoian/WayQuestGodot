extends Control

# Using string paths resolved at runtime avoids compile-time circular dependency loops
const WAYFINDER_SCENE_PATH = "res://scenes/wayfinder.tscn"
const MAIN_MENU_PATH = "res://scenes/panomenu.tscn"

@export_file("*.tscn") var simulation_scene_path: String

func _ready() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	Global.register_buttons(self)
	
	var bg = get_node_or_null("Background")
	if bg:
		bg.visible = false
	
	_polish_mode_cards()
	if Global.mobile_ui and not Global.is_portrait:
		_phone_layout()

	# Connect hover animations ONCE here — _update_layout is called repeatedly
	call_deferred("_connect_button_hovers")
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

## Turns the four plain buttons into cards that say what each mode is, so players can choose
## without guessing. Text is built into the button's children; the button keeps its signals.
func _polish_mode_cards() -> void:
	var containers = find_child("ButtonContainers")
	if not containers:
		return
	# The Random Quests card is added in code, right after Free Build.
	if not containers.has_node("RandomQuest"):
		var free_btn := containers.get_node_or_null("FreeBuild") as Button
		if free_btn:
			var rq_btn := Button.new()
			rq_btn.name = "RandomQuest"
			rq_btn.pressed.connect(_on_random_quest_pressed)
			containers.add_child(rq_btn)
			containers.move_child(rq_btn, free_btn.get_index() + 1)
	var cards := {
		"Tutorial": ["🎓", "PC Assembly Tutorial", "New here? Learn the parts and build a PC with Ms. Sophie guiding you.", &"primary"],
		"FreeBuild": ["🛠", "Free Build", "Sandbox. Assemble, cable, clean, boot and run the server room, your way.", &"secondary"],
		"RandomQuest": ["🎲", "Random Quests", "Sophie, John or Marie bring you surprise problems from the COCs. Diagnose, fix and earn points.", &"secondary"],
		"QuestList": ["🎯", "Quests", "COC 1 to 4 missions with checklists. Finish them to earn XP.", &"secondary"],
		"Back": ["←", "Back", "", &"ghost"],
	}
	containers.add_theme_constant_override("separation", 10)
	for btn in containers.get_children():
		if not (btn is Button) or not cards.has(btn.name):
			continue
		var c: Array = cards[btn.name]
		btn.text = ""
		btn.focus_mode = Control.FOCUS_ALL
		UITheme.button(btn, c[3], 16)
		btn.custom_minimum_size.y = 84 if c[2] != "" else 48
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 16
		row.offset_right = -16
		row.add_theme_constant_override("separation", 14)
		btn.add_child(row)
		var icon := UITheme.label(c[0], 30, UITheme.TEXT)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		icon.custom_minimum_size.x = 44
		icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(icon)
		var col := VBoxContainer.new()
		col.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		row.add_child(col)
		var title := UITheme.label(c[1], 18, UITheme.TEXT)
		title.mouse_filter = Control.MOUSE_FILTER_IGNORE
		col.add_child(title)
		if c[2] != "":
			var desc := UITheme.label(c[2], 12, UITheme.MUTED)
			desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			col.add_child(desc)

## Phones held sideways (MobileUI): the four modes become a 2 x 2 grid of big cards that fills the
## wide screen, the tutorial card first; Back moves to the top-left corner next to the title.
var _phone := false
## How see-through the phone mode-select frame is (0 = clear, 1 = solid).
const MODE_PANEL_ALPHA := 0.62


## Lets the menu's panorama show through a card: only the fill fades, border and text stay solid.
func _see_through(b: Button, alpha: float) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed"]:
		var sb := b.get_theme_stylebox(st)
		if sb is StyleBoxFlat:
			var s := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			s.bg_color.a = minf(s.bg_color.a, alpha + (0.15 if st != "normal" else 0.0))
			b.add_theme_stylebox_override(st, s)


func _phone_layout() -> void:
	var panel := get_node_or_null("MenuPanel") as Control
	var containers := find_child("ButtonContainers") as VBoxContainer
	var label := get_node_or_null("Label") as Label
	if panel == null or containers == null:
		return
	_phone = true
	var grid := GridContainer.new()
	grid.name = "ModeGrid"
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	containers.get_parent().add_child(grid)
	for mode in ["Tutorial", "QuestList", "FreeBuild", "RandomQuest"]:
		var b := containers.get_node_or_null(mode) as Button
		if b == null:
			continue
		b.reparent(grid, false)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_vertical = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 120
		PhoneStyle.button(b, &"primary" if mode == "Tutorial" else &"default", 18)
		_see_through(b, 0.85 if mode == "Tutorial" else 0.75)
		for l in b.find_children("*", "Label", true, false):
			var ls := l as Label
			if ls.get_theme_font_size(&"font_size") == 18:
				ls.add_theme_font_size_override(&"font_size", 21)     # card titles
			elif ls.get_theme_font_size(&"font_size") <= 13:
				ls.add_theme_font_size_override(&"font_size", 14)     # descriptions
	var back := containers.get_node_or_null("Back") as Button
	if back:
		back.reparent(self, false)
		back.set_anchors_preset(Control.PRESET_TOP_LEFT)
		back.position = Vector2(24, 16)
		back.size = Vector2(150, 56)
		back.custom_minimum_size = Vector2(150, 56)
		PhoneStyle.button(back, &"ghost", 17)
	containers.visible = false
	var glass := PhoneStyle.card(0)
	glass.bg_color.a = MODE_PANEL_ALPHA         # the panorama shows through the frame
	glass.shadow_size = 0
	panel.add_theme_stylebox_override("panel", glass)
	var margin := panel.get_node_or_null("MarginContainer") as MarginContainer
	if margin:
		for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
			margin.add_theme_constant_override(side, 18)
	panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = 24
	panel.offset_right = -24
	panel.offset_top = 88
	panel.offset_bottom = -20
	if label:
		label.set_anchors_preset(Control.PRESET_TOP_WIDE)
		label.offset_left = 190
		label.offset_right = -24
		label.offset_top = 16
		label.offset_bottom = 72
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.label_settings = null
		label.add_theme_font_override("font", PhoneStyle.font(800))
		label.add_theme_font_size_override("font_size", 28)
		label.add_theme_color_override("font_color", PhoneStyle.TEXT)


func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("MenuPanel")
	var label = get_node_or_null("Label")

	if _phone:
		pass
	elif is_portrait:
		# Portrait: wider panel, label sits just above the panel
		if panel:
			panel.offset_left = -230
			panel.offset_right = 230
			panel.offset_top = -270
			panel.offset_bottom = 270
		if label:
			label.offset_top = -345
			label.offset_bottom = -268
	else:
		# Landscape: standard panel, label floats just above it
		if panel:
			panel.offset_left = -270
			panel.offset_right = 270
			panel.offset_top = -235
			panel.offset_bottom = 255
		if label:
			label.offset_top = -315
			label.offset_bottom = -238

	# Update layout-dependent properties only (not signal connections)
	var containers = find_child("ButtonContainers")
	if containers:
		for btn in containers.get_children():
			if btn is Button:
				btn.pivot_offset = btn.size / 2
	else:
		print("Select Modes: ButtonContainers not found!")

func _connect_button_hovers() -> void:
	var containers = find_child("ButtonContainers")
	if not containers: return
	for btn in containers.get_children():
		if btn is Button:
			if not btn.mouse_entered.is_connected(_on_button_hover):
				btn.mouse_entered.connect(_on_button_hover.bind(btn))
			if not btn.mouse_exited.is_connected(_on_button_unhover):
				btn.mouse_exited.connect(_on_button_unhover.bind(btn))

func _on_button_hover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

# --- WAYFINDER BUTTON ---
func _on_wayfinder_pressed() -> void:
	# wayfinder.tscn was removed from the project; don't switch to a scene that can't load.
	if not ResourceLoader.exists(WAYFINDER_SCENE_PATH):
		push_warning("[SelectModes] Wayfinder scene is missing: " + WAYFINDER_SCENE_PATH)
		return
	print("Transitioning to Wayfinder...")
	Global.stop_music()
	LoadingScreen.go(WAYFINDER_SCENE_PATH)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- QUEST LIST BUTTON & SCREEN ---
var _quest_list_overlay: Control = null
var _selected_filter: String = "All Quests"

var _available_quests: Array = [
	{
		"id": 11,
		"name": "COC 1.1 — Disassemble & Assemble Desktop Hardware",
		"desc": "Read the spec card, take your tools, unplug the cables, take the PC apart and rebuild it in order with new thermal paste, then return the tools and sort the waste (5S & 3Rs).",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 12,
		"name": "COC 1.2 — Operating System Setup",
		"desc": "Prepare a portable bootable USB drive from the WaysOS ISO image using Rufus, then add the Drivers_Apps installer pack.",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 13,
		"name": "COC 1.3 — Configure BIOS Settings",
		"desc": "Insert the USB drive, power on the PC, press DEL or F2 during POST to enter the BIOS, set the clock, check the hardware against the spec sheet, set SATA to AHCI, set Legacy boot and USB first, disable Secure Boot, and save.",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 14,
		"name": "COC 1.4 — Install Operating System",
		"desc": "Deploy WaysOS 10 Pro (64-bit) using a bootable USB drive, configure custom partitioning, complete file installation, and perform initial OOBE account setup.",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 15,
		"name": "COC 1.5 — Install Utility Software & Drivers",
		"desc": "Install GPU and LAN drivers, deploy WaysOffice suite and WinArchiver utility (accepting their licenses), update the audio driver, install system updates with WaysUpdate, and verify hardware health in Device Manager.",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 16,
		"name": "COC 1.6 — System Testing & Turnover",
		"desc": "Stress-test the CPU, memory, disk and GPU in WaysStress, test every device (USB, audio, monitor, keyboard and mouse, network), then fill in, sign and submit the job completion report.",
		"categories": ["All Quests", "COC 1", "Mission"]
	},
	{
		"id": 21,
		"name": "COC 2.1 — Network Cable Assembly & Testing",
		"desc": "Read the job ticket, plan the cable route, cut and strip the cable, make the cable type it asks for, test it and run it to the outlet.",
		"categories": ["All Quests", "COC 2", "Mission"]
	},
	{
		"id": 22,
		"name": "COC 2.2 — Configure Router / Wireless Access Point GUI",
		"desc": "Configure the router IP, WAN connection, WPA2-PSK wireless security, LAN DHCP pool, firewall and admin password via WaysBrowser.",
		"categories": ["All Quests", "COC 2", "Mission"]
	},
	{
		"id": 23,
		"name": "COC 2.3 — Set Up Wireless Security",
		"desc": "Turn on UPS 2 and PC 2, set the Wi-Fi adapter to get its IP automatically, connect to Ways_Assessment_AP with WPA2 security, and verify the IP and connection in CMD.",
		"categories": ["All Quests", "COC 2", "Mission"]
	},
	{
		"id": 24,
		"name": "COC 2.4 — Test Network Connectivity",
		"desc": "Set PC_Main's static IP, then test the network from the wired PC_Main and the wireless PC 2 with ipconfig and ping.",
		"categories": ["All Quests", "COC 2", "Mission"]
	},
	{
		"id": 25,
		"name": "COC 2.5 — Repeater, Final Inspection & Report",
		"desc": "Survey the weak Wi-Fi area, set up a repeater, inspect the installation against the manufacturer's instructions and hand over a signed network installation report.",
		"categories": ["All Quests", "COC 2", "Mission"]
	},
	{
		"id": 31,
		"name": "COC 3.1 — Set Static IP Address on PC 1",
		"desc": "Connect PC 1 LAN cable, power on server hardware, open Network Connections (ncpa.cpl) to set static IP 192.168.2.2, and verify with CMD ipconfig and ping.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 32,
		"name": "COC 3.2 — Promote Domain Controller",
		"desc": "Install the AD DS and DNS Server roles, create the new forest circuit.local, set the DSRM password, finish the promotion, restart the server, and log in as the domain administrator.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 33,
		"name": "COC 3.3 — Create Domain User Account (student1) in ADUC",
		"desc": "Open Active Directory Users and Computers, create the domain user student1 with the password Password123 set to never expire, then create the Students group and add student1 to it.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 34,
		"name": "COC 3.4 — Configure & Activate DHCP Scope (192.168.2.10 - .50) (ACTIVE)",
		"desc": "Install the DHCP Server role, run the New Scope Wizard for 192.168.2.10 to 192.168.2.50 with gateway 192.168.2.1 and DNS 192.168.2.2, then activate the scope and check its status.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 35,
		"name": "COC 3.5 — Join PC 2 Client to Domain & Perform Login Verification",
		"desc": "Connect PC 2 LAN cable, power ON UPS 2 & PC 2, verify DHCP lease (192.168.2.10), join domain (circuit.local) with Admin credentials, and log in as student1.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 36,
		"name": "COC 3.6 — DNS & Web Server",
		"desc": "Install the Web Server (IIS) role, add the website and its DNS record on PC 1, then prove it from PC 2 with nslookup and the browser.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 37,
		"name": "COC 3.7 — File Server & Permissions",
		"desc": "Install the file server, create the user folders, set share and NTFS permissions by group, then test them from PC 2 as student1.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 38,
		"name": "COC 3.8 — Printer Server",
		"desc": "Connect and turn on the network printer, install the print server role, share the printer, then print a test page from PC 2.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 39,
		"name": "COC 3.9 — Policies, Checks & Report",
		"desc": "Set the Group Policy, check every server function, pass the pre-deployment checklist and sign the enterprise report.",
		"categories": ["All Quests", "COC 3", "Mission"]
	},
	{
		"id": 41,
		"name": "COC 4.1 — Create System Restore Point & Registry Backup",
		"desc": "Turn on UPS 2 and PC 2, turn on System Protection for drive C:, create the restore point Before_Maintenance_RP, then export the full registry as Registry_Backup.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 42,
		"name": "COC 4.2 — Create System Image Backup",
		"desc": "Turn on UPS 2 and PC 2, open Backup and Restore from Control Panel, create a system image on Backup Drive (D:), and check that the backup finished.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 43,
		"name": "COC 4.3 — Software Maintenance & Threat Remediation",
		"desc": "Turn on UPS 2 and PC 2, run Disk Cleanup and Optimize Drives from Windows Administrative Tools, then run a Quick Scan in Windows Security and quarantine the threat.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 44,
		"name": "COC 4.4 — Hardware Preventive Inspection & Cleaning",
		"desc": "Wear PPE and the ESD strap, isolate the power, open the PC, clip the strap to the case, clean each part with the right tool to 100%, then close the PC and power it back on.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 45,
		"name": "COC 4.5 — Network & Connection Troubleshooting",
		"desc": "Plug the RJ45 cable into the router and the Main PC, power cycle the router, turn on the PC, run ipconfig /renew, ping the gateway and DNS, and check the browser.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 46,
		"name": "COC 4.6 — System Recovery & Disaster Restore",
		"desc": "Read the contingency plan, insert the Recovery USB, turn on UPS_Main and the Main PC, open System Protection from Control Panel, restore to the baseline point, and confirm the recovery after the restart.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 47,
		"name": "COC 4.7 — Maintenance Plan & Updates",
		"desc": "Set a routine maintenance schedule, install the updates and restart, and schedule a weekly backup to Backup Drive (D:).",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 48,
		"name": "COC 4.8 — Fault Diagnosis & Part Replacement",
		"desc": "Read the job ticket, wear PPE, find the bad part with Event Viewer and the right test, shut down and open the PC safely, swap the part, send the old one to e-waste, and pass the final test.",
		"categories": ["All Quests", "COC 4", "Mission"]
	},
	{
		"id": 49,
		"name": "COC 4.9 — Final Inspection, 5S & Report",
		"desc": "Inspect the finished PC, complete all five 5S steps, sort the waste under WEEE and the 3Rs, and sign the repair report.",
		"categories": ["All Quests", "COC 4", "Mission"]
	}
]

func _on_quest_list_pressed() -> void:
	Global.play_click()
	_open_quest_list_screen()

func _open_quest_list_screen() -> void:
	if _quest_list_overlay and is_instance_valid(_quest_list_overlay):
		_quest_list_overlay.visible = true
		_rebuild_quest_list_items()
		var menu_p = get_node_or_null("MenuPanel")
		if menu_p: menu_p.visible = false
		return

	var is_portrait = Global.is_portrait

	_quest_list_overlay = Control.new()
	_quest_list_overlay.name = "QuestListOverlay"
	_quest_list_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_quest_list_overlay)

	var panel = PanelContainer.new()
	panel.name = "MainPanel"
	panel.anchor_left   = 0.5
	panel.anchor_right  = 0.5
	panel.anchor_top    = 0.5
	panel.anchor_bottom = 0.5
	var width = 740 if not is_portrait else 660
	var height = 520 if not is_portrait else 620
	panel.offset_left   = -width / 2.0
	panel.offset_right  =  width / 2.0
	panel.offset_top    = -height / 2.0
	panel.offset_bottom =  height / 2.0
	if _phone:
		# Phones: the list uses the whole screen, so more quests show at once.
		panel.set_anchors_preset(Control.PRESET_FULL_RECT)
		panel.offset_left = 16
		panel.offset_right = -16
		panel.offset_top = 12
		panel.offset_bottom = -12

	var ps = StyleBoxFlat.new()
	ps.bg_color              = Color(0.04, 0.07, 0.16, 0.95)
	ps.border_width_left     = 2
	ps.border_width_right    = 2
	ps.border_width_top      = 2
	ps.border_width_bottom   = 2
	ps.border_color          = Color(0.3, 0.55, 0.9, 0.6)
	ps.corner_radius_top_left     = 16
	ps.corner_radius_top_right    = 16
	ps.corner_radius_bottom_left  = 16
	ps.corner_radius_bottom_right = 16
	ps.shadow_color = Color(0, 0, 0, 0.6)
	ps.shadow_size  = 16
	panel.add_theme_stylebox_override("panel", ps)
	_quest_list_overlay.add_child(panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   20)
	margin.add_theme_constant_override("margin_right",  20)
	margin.add_theme_constant_override("margin_top",    18)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Top Header Bar
	var top_header = HBoxContainer.new()
	vbox.add_child(top_header)

	var title_lbl = Label.new()
	title_lbl.text = "QUEST LIST"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_lbl.add_theme_font_size_override("font_size", 26 if not is_portrait else 30)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	top_header.add_child(title_lbl)

	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 36)
	var sb_close = StyleBoxFlat.new()
	sb_close.bg_color = Color(0.2, 0.1, 0.1, 0.8)
	sb_close.corner_radius_top_left = 6
	sb_close.corner_radius_top_right = 6
	sb_close.corner_radius_bottom_left = 6
	sb_close.corner_radius_bottom_right = 6
	close_btn.add_theme_stylebox_override("normal", sb_close)
	close_btn.pressed.connect(func():
		Global.play_click()
		_quest_list_overlay.visible = false
		var m_panel = get_node_or_null("MenuPanel")
		if m_panel: m_panel.visible = true
	)
	top_header.add_child(close_btn)
	if _phone:
		# Mobile UI concept: no frame, the screen's own dark background, "‹  Quests" at the top-left.
		var screen_bg := ColorRect.new()
		screen_bg.color = Color(0.027, 0.063, 0.149)
		screen_bg.set_anchors_preset(Control.PRESET_FULL_RECT)
		_quest_list_overlay.add_child(screen_bg)
		_quest_list_overlay.move_child(screen_bg, 0)
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		top_header.add_theme_constant_override("separation", 14)
		top_header.move_child(close_btn, 0)
		close_btn.text = "‹"
		PhoneStyle.button(close_btn, &"default", 24)
		close_btn.custom_minimum_size = Vector2(52, 52)
		title_lbl.text = "Quests"
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		title_lbl.add_theme_font_override("font", PhoneStyle.font(800))
		title_lbl.add_theme_font_size_override("font_size", 28)

	# Filter Bar: [ All Quests ] | [ COC 1 ] | [ COC 2 ] | [ COC 3 ] | [ COC 4 ] | [ Mission ]
	var filter_scroll = ScrollContainer.new()
	filter_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	filter_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	vbox.add_child(filter_scroll)

	var filter_hbox = HBoxContainer.new()
	filter_hbox.name = "FilterHBox"
	filter_hbox.add_theme_constant_override("separation", 8)
	filter_scroll.add_child(filter_hbox)

	var filters = ["All Quests", "COC 1", "COC 2", "COC 3", "COC 4", "Mission"]
	for f_name in filters:
		var f_btn = Button.new()
		f_btn.text = f_name
		f_btn.custom_minimum_size = Vector2(100, 36)
		f_btn.name = "Filter_" + f_name.replace(" ", "_")
		f_btn.pressed.connect(func():
			Global.play_click()
			_selected_filter = f_name
			_update_filter_button_styles()
			_rebuild_quest_list_items()
		)
		filter_hbox.add_child(f_btn)

	_update_filter_button_styles()

	if not _phone:
		vbox.add_child(HSeparator.new())

	# Scrollable Quest List
	var scroll_container = ScrollContainer.new()
	scroll_container.name = "QuestScrollContainer"
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll_container)

	var cards_vbox = VBoxContainer.new()
	cards_vbox.name = "CardsVBox"
	cards_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_vbox.add_theme_constant_override("separation", 12)
	scroll_container.add_child(cards_vbox)

	_rebuild_quest_list_items()

	var main_menu = get_node_or_null("MenuPanel")
	if main_menu: main_menu.visible = false

func _update_filter_button_styles() -> void:
	if not _quest_list_overlay or not is_instance_valid(_quest_list_overlay): return
	var filter_hbox = _quest_list_overlay.find_child("FilterHBox", true, false)
	if not filter_hbox: return

	for child in filter_hbox.get_children():
		if child is Button and _phone:
			PhoneStyle.tab(child, child.text == _selected_filter)
			continue
		if child is Button:
			var btn_text = child.text
			var is_active = (btn_text == _selected_filter)

			var sb = StyleBoxFlat.new()
			sb.corner_radius_top_left     = 8
			sb.corner_radius_top_right    = 8
			sb.corner_radius_bottom_left  = 8
			sb.corner_radius_bottom_right = 8
			sb.set_content_margin_all(8)

			if is_active:
				sb.bg_color = Color(0.18, 0.45, 0.85, 0.95)
				sb.border_width_left   = 2
				sb.border_width_right  = 2
				sb.border_width_top    = 2
				sb.border_width_bottom = 2
				sb.border_color = Color(0.6, 0.85, 1.0, 1.0)
				child.add_theme_color_override("font_color", Color(1, 1, 1, 1))
			else:
				sb.bg_color = Color(0.1, 0.14, 0.24, 0.6)
				sb.border_width_left   = 1
				sb.border_width_right  = 1
				sb.border_width_top    = 1
				sb.border_width_bottom = 1
				sb.border_color = Color(0.3, 0.4, 0.6, 0.3)
				child.add_theme_color_override("font_color", Color(0.75, 0.8, 0.9, 0.8))

			child.add_theme_stylebox_override("normal",  sb)
			child.add_theme_stylebox_override("hover",   sb)
			child.add_theme_stylebox_override("pressed", sb)

func _quest_done(q_id: int) -> bool:
	if q_id == 2 and Global.quest2_completed:
		return true
	return Global.get_quest_progress(q_id) >= 100.0


## Accounts (server user ids) that see every mission unlocked, for pilot testing. Only the mission
## locks change for them; progress, quizzes and points work as for any student.
const ALL_MISSIONS_UNLOCKED_FOR := [27]     # 27 = "test" (Grade 11 ICT)


## Missions unlock in order: each one needs the one before it in the list. Teachers and admins
## can open any mission, and so can the test accounts above and anyone testing from the Godot
## editor (never an exported game).
func _locked_by(index: int) -> String:
	if Global.is_teacher() or Global.is_admin() or OS.has_feature("editor") \
			or Global.logged_in_user_id in ALL_MISSIONS_UNLOCKED_FOR or Global.is_test_account():
		return ""
	if index <= 0:
		return ""
	var prev: Dictionary = _available_quests[index - 1]
	if _quest_done(int(prev["id"])) or Global.get_quest_progress(int(_available_quests[index]["id"])) > 0.0:
		return ""
	return String(prev["name"])


func _enter_quest(q_id: int) -> void:
	Global.play_click()
	if _quest_list_overlay: _quest_list_overlay.queue_free()
	Global.reset_mode_states()
	Global.approached_quest_model = false
	Global.active_simulator_quest = q_id
	Global.show_quest_intro = true
	Global.is_pc_quest_mode = true
	Global.stop_music()
	if q_id in [31, 32, 33, 34, 35, 36, 37, 38, 39, 41, 42, 43, 47]:
		LoadingScreen.go("res://scenes/ServerScene.tscn")
	elif q_id in [11, 12, 13, 14, 15, 16, 21, 22, 23, 24, 25, 44, 45, 46, 48, 49]:
		LoadingScreen.go("res://scenes/COC_1/COC_Base.tscn")
	else:
		LoadingScreen.go("res://scenes/quest.tscn")


## Phones: one quest as a row of the mobile UI concept: COC chip, name over a progress bar, status,
## and the action button at the right end (Play when done, Continue, Start, or Locked).
func _phone_quest_row(q: Dictionary, progress_val: float, locked_by: String) -> Control:
	var q_id: int = q["id"]
	var full := String(q["name"])
	var parts := full.split(" — ", false, 1)
	var tag := parts[0] if parts.size() > 1 else ""
	var title_text := parts[1] if parts.size() > 1 else full
	var row_panel := PanelContainer.new()
	row_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var st := PhoneStyle.glass(0)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	row_panel.add_theme_stylebox_override("panel", st)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	row_panel.add_child(row)
	var done := progress_val >= 100.0
	var tag_chip := PhoneStyle.chip(tag if tag != "" else "Story", PhoneStyle.MUTED if locked_by != "" else PhoneStyle.ACCENT)
	tag_chip.custom_minimum_size.x = 86
	row.add_child(tag_chip)
	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.add_theme_constant_override("separation", 6)
	row.add_child(mid)
	var name_lbl := PhoneStyle.label(title_text, 17, PhoneStyle.TEXT, 700)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	mid.add_child(name_lbl)
	if locked_by != "":
		mid.add_child(PhoneStyle.label("🔒  Finish %s first" % locked_by.split(" — ")[0], 14, PhoneStyle.MUTED))
	else:
		mid.add_child(PhoneStyle.bar(progress_val, 100.0, PhoneStyle.GOOD if done else PhoneStyle.ACCENT))
	var meta := "Done" if done else ("%d%%" % int(progress_val) if progress_val > 0.0 else "New")
	var meta_lbl := PhoneStyle.label(meta, 14, PhoneStyle.GOOD if done else PhoneStyle.MUTED)
	meta_lbl.custom_minimum_size.x = 52
	meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(meta_lbl)
	var btn := Button.new()
	btn.focus_mode = Control.FOCUS_NONE
	btn.custom_minimum_size = Vector2(140, 56)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	if locked_by != "":
		btn.text = "Locked"
		PhoneStyle.button(btn, &"default", 16)
		btn.disabled = true
		row_panel.modulate = Color(1, 1, 1, 0.6)
	elif done:
		btn.text = "Play"
		PhoneStyle.button(btn, &"cyan", 17)
	else:
		btn.text = "Continue" if progress_val > 0.0 else "Start"
		PhoneStyle.button(btn, &"primary", 17)
	btn.pressed.connect(_enter_quest.bind(q_id))
	row.add_child(btn)
	return row_panel


func _rebuild_quest_list_items() -> void:
	if not _quest_list_overlay or not is_instance_valid(_quest_list_overlay): return
	var cards_vbox = _quest_list_overlay.find_child("CardsVBox", true, false)
	if not cards_vbox: return

	for c in cards_vbox.get_children():
		c.queue_free()

	var is_portrait = Global.is_portrait
	var count = 0

	for qi in _available_quests.size():
		var q: Dictionary = _available_quests[qi]
		var locked_by := _locked_by(qi)
		var categories: Array = q["categories"]
		if _selected_filter != "All Quests" and not categories.has(_selected_filter):
			continue

		count += 1
		var q_id = q["id"]
		var progress_val = Global.get_quest_progress(q_id)
		if q_id == 2 and Global.quest2_completed:
			progress_val = maxf(progress_val, 100.0)

		if _phone:
			cards_vbox.add_child(_phone_quest_row(q, progress_val, locked_by))
			continue

		# Card Container
		var card = PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL

		var cs = StyleBoxFlat.new()
		cs.bg_color = Color(0.08, 0.12, 0.22, 0.9)
		cs.corner_radius_top_left     = 10
		cs.corner_radius_top_right    = 10
		cs.corner_radius_bottom_left  = 10
		cs.corner_radius_bottom_right = 10
		cs.border_width_left   = 1
		cs.border_width_right  = 1
		cs.border_width_top    = 1
		cs.border_width_bottom = 1
		cs.border_color = Color(0.3, 0.5, 0.8, 0.4)
		cs.set_content_margin_all(12)
		card.add_theme_stylebox_override("panel", cs)
		cards_vbox.add_child(card)

		# HBox per wireframe: [ Quest Image Area (Black) ] [ Info & Progress ] [ Enter/Continue Button ]
		var hbox = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 14)
		card.add_child(hbox)

		# 3. Badge tile showing which COC / quest this is (replaces the empty black picture)
		hbox.add_child(_quest_badge(q["name"], is_portrait))

		# Center: Mission Name, Mission Description, Progress Bar
		var center_vbox = VBoxContainer.new()
		center_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center_vbox.add_theme_constant_override("separation", 6)
		hbox.add_child(center_vbox)

		# 4. Mission Name
		var title = Label.new()
		title.text = q["name"]
		title.add_theme_font_size_override("font_size", 16 if not is_portrait else 18)
		title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		center_vbox.add_child(title)

		# Status chip: players see at a glance what is done
		var status_text := "Not started"
		var status_color: Color = UITheme.MUTED
		if progress_val >= 100.0:
			status_text = "✔ Completed"
			status_color = UITheme.GOOD
		elif progress_val > 0.0:
			status_text = "In progress"
			status_color = UITheme.ACCENT
		if locked_by != "":
			status_text = "🔒 Locked: finish \"%s\" first" % locked_by.split(" — ")[0]
			status_color = UITheme.MUTED
		var status_chip := UITheme.chip(status_text, status_color, 11)
		status_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		center_vbox.add_child(status_chip)

		# 5. Mission Description
		var desc = Label.new()
		desc.text = q["desc"]
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc.add_theme_font_size_override("font_size", 12 if not is_portrait else 13)
		desc.add_theme_color_override("font_color", Color(0.8, 0.84, 0.92))
		center_vbox.add_child(desc)

		# 6. Progress Bar
		var pbar_container = HBoxContainer.new()
		pbar_container.add_theme_constant_override("separation", 8)
		center_vbox.add_child(pbar_container)

		var pbar = ProgressBar.new()
		pbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbar.custom_minimum_size.y = 16
		pbar.max_value = 100.0
		pbar.value = progress_val
		pbar.show_percentage = false

		var pbar_bg = StyleBoxFlat.new()
		pbar_bg.bg_color = Color(0.05, 0.08, 0.14, 0.9)
		pbar_bg.corner_radius_top_left = 4
		pbar_bg.corner_radius_top_right = 4
		pbar_bg.corner_radius_bottom_left = 4
		pbar_bg.corner_radius_bottom_right = 4
		pbar.add_theme_stylebox_override("background", pbar_bg)

		var pbar_fill = StyleBoxFlat.new()
		pbar_fill.bg_color = Color(0.2, 0.75, 1.0, 0.9) if progress_val < 100.0 else Color(0.2, 0.9, 0.4, 0.95)
		pbar_fill.corner_radius_top_left = 4
		pbar_fill.corner_radius_top_right = 4
		pbar_fill.corner_radius_bottom_left = 4
		pbar_fill.corner_radius_bottom_right = 4
		pbar.add_theme_stylebox_override("fill", pbar_fill)
		pbar_container.add_child(pbar)

		var p_label = Label.new()
		p_label.text = "%d%%" % int(progress_val)
		p_label.add_theme_font_size_override("font_size", 11)
		p_label.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
		pbar_container.add_child(p_label)

		# 2. Enter / Continue Button
		var enter_btn = Button.new()
		var btn_text = "Continue" if progress_val > 0.0 else "Enter"
		enter_btn.text = btn_text
		enter_btn.custom_minimum_size = Vector2(95, 42) if not is_portrait else Vector2(85, 38)
		enter_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var eb_norm = StyleBoxFlat.new()
		eb_norm.bg_color = Color(0.12, 0.42, 0.25, 0.95) if btn_text == "Continue" else Color(0.15, 0.35, 0.7, 0.95)
		eb_norm.corner_radius_top_left     = 8
		eb_norm.corner_radius_top_right    = 8
		eb_norm.corner_radius_bottom_left  = 8
		eb_norm.corner_radius_bottom_right = 8
		eb_norm.set_content_margin_all(8)
		var eb_hov = eb_norm.duplicate()
		eb_hov.bg_color = Color(0.18, 0.60, 0.35, 1.0) if btn_text == "Continue" else Color(0.22, 0.50, 0.9, 1.0)

		enter_btn.add_theme_stylebox_override("normal",  eb_norm)
		enter_btn.add_theme_stylebox_override("hover",   eb_hov)
		enter_btn.add_theme_stylebox_override("pressed", eb_norm)
		hbox.add_child(enter_btn)
		if locked_by != "":
			enter_btn.text = "🔒"
			enter_btn.disabled = true
			enter_btn.tooltip_text = "Finish \"%s\" first" % locked_by
			card.modulate = Color(1, 1, 1, 0.55)

		enter_btn.pressed.connect(_enter_quest.bind(q_id))

	if count == 0:
		var empty_lbl = Label.new()
		empty_lbl.text = "No quests available in '%s'." % _selected_filter
		empty_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		empty_lbl.add_theme_font_size_override("font_size", 14)
		empty_lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
		cards_vbox.add_child(empty_lbl)

func _show_quest_picker() -> void:
	var is_portrait = Global.is_portrait

	# Dim overlay — blocks clicks on menu behind
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.65)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	# Centered panel
	var panel = PanelContainer.new()
	panel.anchor_left   = 0.5
	panel.anchor_right  = 0.5
	panel.anchor_top    = 0.5
	panel.anchor_bottom = 0.5
	var dlg_w = 500 if not is_portrait else 600
	panel.offset_left   = -dlg_w / 2.0
	panel.offset_right  =  dlg_w / 2.0
	panel.offset_top    = -300
	panel.offset_bottom =  300
	var ps = StyleBoxFlat.new()
	ps.bg_color              = Color(0.04, 0.06, 0.16, 0.97)
	ps.border_width_left     = 2
	ps.border_width_right    = 2
	ps.border_width_top      = 2
	ps.border_width_bottom   = 2
	ps.border_color          = Color(1.0, 0.82, 0.0, 0.9)
	ps.corner_radius_top_left     = 18
	ps.corner_radius_top_right    = 18
	ps.corner_radius_bottom_left  = 18
	ps.corner_radius_bottom_right = 18
	ps.shadow_color = Color(0, 0, 0, 0.55)
	ps.shadow_size  = 14
	panel.add_theme_stylebox_override("panel", ps)
	overlay.add_child(panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   28)
	margin.add_theme_constant_override("margin_right",  28)
	margin.add_theme_constant_override("margin_top",    24)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Title
	var title = Label.new()
	title.text = "🎮  PC QUEST"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30 if not is_portrait else 36)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
	vbox.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "Choose a quest to practise. All quests are repeatable!"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13 if not is_portrait else 16)
	subtitle.add_theme_color_override("font_color", Color(0.65, 0.68, 0.78))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)

	vbox.add_child(HSeparator.new())

	# Quest cards
	var quests = [
		{"type": "rj45",     "icon": "🔌", "label": "Make RJ45 Cable",
		 "desc": "Crimp an Ethernet cable using the T568B standard.",
		 "color": Color(0.08, 0.20, 0.42, 0.92)},
		{"type": "assembly", "icon": "🖥️", "label": "Assemble a PC",
		 "desc": "Install all hardware components into the chassis.",
		 "color": Color(0.08, 0.22, 0.10, 0.92)},
		{"type": "os",       "icon": "💿", "label": "Install an OS",
		 "desc": "Boot from USB and complete the OS installation.",
		 "color": Color(0.20, 0.08, 0.28, 0.92)},
	]

	for q in quests:
		var card = PanelContainer.new()
		var cs = StyleBoxFlat.new()
		cs.bg_color              = q["color"]
		cs.corner_radius_top_left     = 12
		cs.corner_radius_top_right    = 12
		cs.corner_radius_bottom_left  = 12
		cs.corner_radius_bottom_right = 12
		cs.border_width_left   = 1
		cs.border_width_right  = 1
		cs.border_width_top    = 1
		cs.border_width_bottom = 1
		cs.border_color = Color(1, 1, 1, 0.12)
		cs.set_content_margin_all(12)
		card.add_theme_stylebox_override("panel", cs)
		vbox.add_child(card)

		var hbox = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 14)
		card.add_child(hbox)

		var left = VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", 3)
		hbox.add_child(left)

		var ql = Label.new()
		ql.text = q["icon"] + "  " + q["label"]
		ql.add_theme_font_size_override("font_size", 17 if not is_portrait else 21)
		ql.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		left.add_child(ql)

		var qd = Label.new()
		qd.text = q["desc"]
		qd.add_theme_font_size_override("font_size", 12 if not is_portrait else 14)
		qd.add_theme_color_override("font_color", Color(0.72, 0.75, 0.85))
		qd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(qd)

		var bt = Label.new()
		bt.text = "\u23F1 Best: " + Global.get_best_time_str(q["type"])
		bt.add_theme_font_size_override("font_size", 11 if not is_portrait else 13)
		bt.add_theme_color_override("font_color", Color(0.4, 0.9, 0.55))
		left.add_child(bt)

		# Play button
		var pbtn = Button.new()
		pbtn.text = "\u25B6  Play"
		pbtn.add_theme_font_size_override("font_size", 15 if not is_portrait else 18)
		pbtn.custom_minimum_size = Vector2(90, 54) if not is_portrait else Vector2(110, 68)
		pbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pn = StyleBoxFlat.new()
		pn.bg_color              = Color(0.12, 0.42, 0.20, 0.95)
		pn.corner_radius_top_left     = 10
		pn.corner_radius_top_right    = 10
		pn.corner_radius_bottom_left  = 10
		pn.corner_radius_bottom_right = 10
		pn.set_content_margin_all(10)
		var ph = pn.duplicate()
		ph.bg_color = Color(0.18, 0.62, 0.28, 1.0)
		pbtn.add_theme_stylebox_override("normal",  pn)
		pbtn.add_theme_stylebox_override("hover",   ph)
		pbtn.add_theme_stylebox_override("pressed", pn)
		hbox.add_child(pbtn)

		var qt = q["type"]
		pbtn.pressed.connect(func():
			Global.play_click()
			overlay.queue_free()
			_launch_simulator(qt)
		)

	vbox.add_child(HSeparator.new())

	# Cancel button
	var cancel = Button.new()
	cancel.text = "\u2715  Cancel"
	cancel.add_theme_font_size_override("font_size", 14 if not is_portrait else 17)
	cancel.custom_minimum_size.y = 44
	var cn = StyleBoxFlat.new()
	cn.bg_color              = Color(0.18, 0.08, 0.08, 0.85)
	cn.corner_radius_top_left     = 10
	cn.corner_radius_top_right    = 10
	cn.corner_radius_bottom_left  = 10
	cn.corner_radius_bottom_right = 10
	cn.set_content_margin_all(8)
	cancel.add_theme_stylebox_override("normal", cn)
	cancel.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	cancel.pressed.connect(func():
		Global.play_click()
		overlay.queue_free()
	)
	vbox.add_child(cancel)

## Square badge with the quest code, coloured by COC group.
func _quest_badge(quest_name: String, is_portrait: bool) -> Control:
	var top := "QUEST"
	var bottom := ""
	var color := Color(0.3, 0.8, 0.5)
	var parts := quest_name.split(" ")
	if quest_name.begins_with("COC") and parts.size() >= 2:
		top = "COC"
		bottom = parts[1]
		match bottom.substr(0, 1):
			"1": color = Color(0.3, 0.6, 1.0)
			"2": color = Color(0.2, 0.85, 0.8)
			"3": color = Color(0.7, 0.5, 1.0)
			"4": color = Color(1.0, 0.65, 0.25)
	elif quest_name.begins_with("Quest") and parts.size() >= 2:
		bottom = parts[1].replace(":", "")
	var tile := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(color, 0.18)
	style.set_border_width_all(2)
	style.border_color = Color(color, 0.8)
	style.set_corner_radius_all(12)
	tile.add_theme_stylebox_override("panel", style)
	tile.custom_minimum_size = Vector2(86, 86) if not is_portrait else Vector2(74, 74)
	tile.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 0)
	tile.add_child(box)
	var t := UITheme.label(top, 12, Color(color, 0.9))
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(t)
	var b := UITheme.label(bottom, 26, color.lightened(0.3))
	b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(b)
	return tile

func _launch_simulator(quest_type: String = "") -> void:
	# pc_quest.tscn was removed from the project; bail out instead of failing the scene change.
	if not ResourceLoader.exists("res://scenes/pc_quest.tscn"):
		push_warning("[SelectModes] PC Quest scene is missing: res://scenes/pc_quest.tscn")
		return
	print("[SelectModes] Launching PC Quest Map Mode with quest type: ", quest_type)
	Global.reset_mode_states()
	Global.is_simulator_mode = true
	Global.is_tutorial_mode = false
	Global.is_pc_quest_mode = true
	if quest_type != "":
		Global.simulator_quest_type = quest_type
	Global.stop_music()
	LoadingScreen.go("res://scenes/pc_quest.tscn")

# --- TUTORIAL BUTTON ---
func _on_tutorial_pressed() -> void:
	print("Transitioning to PC Assembly Tutorial...")
	Global.stop_music()
	LoadingScreen.go("res://scenes/tutorial.tscn")

# --- FREE BUILD MODE BUTTON ---
func _on_free_build_pressed() -> void:
	print("Transitioning to Free Build Mode...")
	Global.reset_mode_states()
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.is_free_build = true      # sandbox with every module (assembly, cabling, cleaning, BIOS/OS, server room)
	Global.stop_music()
	LoadingScreen.go("res://scenes/COC_1/COC_Base.tscn")

# --- RANDOM QUESTS MODE BUTTON ---
func _on_random_quest_pressed() -> void:
	print("Transitioning to Random Quests Mode...")
	Global.reset_mode_states()
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.is_free_build = true      # same room and tools as Free Build
	Global.is_random_quest = true    # plus random jobs from Sophie, John and Marie
	Global.stop_music()
	LoadingScreen.go("res://scenes/COC_1/COC_Base.tscn")

# --- BACK NAVIGATION ---
func _on_back_pressed() -> void:
	print("Back to Main Menu...")
	Global.clear_pano_spheres()
	LoadingScreen.go("res://scenes/panomenu.tscn")

func _on_exit_pressed() -> void:
	_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
