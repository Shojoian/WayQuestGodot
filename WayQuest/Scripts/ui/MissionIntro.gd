# Scripts/ui/MissionIntro.gd
# The briefing every COC mission opens with: what the mission is about, what you will do and one tip.
# The game is paused behind it. Start with the button, Enter, Space or E.
#   MissionIntro.show_for(host, 24)       (called by the COC scene when a mission starts)
extends CanvasLayer
class_name MissionIntro

signal closed

const INTROS := {
	1: {
		"title": "Faulty RAM",
		"about": "A PC will not start. Find out why, swap the broken memory stick for a working one and bring the machine back to life.",
		"steps": ["Talk to John at the model stand", "Power on the PC and see the fault", "Exchange the faulty RAM at the inventory board", "Install both working RAM sticks", "Power on the PC again"],
		"tip": "Use the inventory board to swap the part, then install it in the right slot.",
	},
	2: {
		"title": "Reinstall the Operating System",
		"about": "Windows will not boot. Prepare a bootable USB drive, plug it into the PC and reinstall the operating system.",
		"steps": ["Talk to Marie at the model stand", "Take the bootable USB from the inventory board", "Insert the USB into the PC", "Power on the PC", "Open the monitor and reinstall Windows"],
		"tip": "Aim at the USB port on the PC and press E to plug the drive in.",
	},
	11: {
		"title": "Disassemble & Assemble Desktop Hardware",
		"about": "Take a desktop PC apart and put it back together the way a technician does, respecting which parts depend on each other.",
		"steps": ["Read the spec card and safety rules, then take your tools from the toolbox", "Unplug the power and VGA cables", "Take out the 9 PC components and put each one on Table 2", "Reassemble 7 components, apply thermal paste, fit the CPU cooler and the side panel, then reconnect the cables", "5S & 3Rs: return the tools and sort the waste into the right bins"],
		"tip": "A part can only come out when no other part depends on it. The parts list shows what is locked.",
	},
	12: {
		"title": "Operating System Setup",
		"about": "Prepare a bootable USB drive from a WaysOS ISO image, so a PC can install an operating system from it.",
		"steps": ["Insert the USB drive into the PC", "Turn on UPS_Main, then the main PC", "Open This PC and verify the USB drive (E:)", "Make the USB bootable with Rufus", "Copy the Drivers_Apps installer pack to the USB, then verify it"],
		"tip": "Check the device in Rufus: the 14 GB USB (E:) is the one to format, never the PC's own drive. Use NTFS: install.wim is larger than 4 GB.",
	},
	13: {
		"title": "Configure BIOS Settings",
		"about": "Enter the BIOS setup while the PC starts and change the boot settings so it can start from the USB drive.",
		"steps": ["Insert the USB drive into the PC tower", "Turn on UPS_Main and the main PC", "Press DEL or F2 during POST to enter the BIOS", "Main and Advanced tabs: set the clock, check the hardware vs the spec sheet, SATA to AHCI", "Boot tab: Legacy boot mode and USB as the first boot device", "Security tab: disable Secure Boot", "Press F10 to save the changes and reset"],
		"tip": "Changes only count after you press F10 to save and reset.",
	},
	14: {
		"title": "Install Operating System",
		"about": "Install WaysOS 10 Pro from the bootable USB drive: partition the disk, copy the files and finish the first-time account setup.",
		"steps": ["Boot the PC from the USB drive", "Create and choose the install partition", "Wait while the files install", "Finish the account setup (OOBE)"],
		"tip": "Do not remove the USB drive while the installer is working.",
	},
	15: {
		"title": "Install Utility Software & Drivers",
		"about": "Make the new system usable: install the graphics and network drivers, the office suite and the archive utility, then check the hardware.",
		"steps": ["Open the drivers folder on the storage media", "Install the display and the network driver", "Install the office suite and the archive utility (accept their licenses)", "Update the audio driver in Device Manager from E:\\Drivers_Apps", "Open Device Manager and verify driver health", "Start > Settings > Update & Security: install the updates and restart"],
		"tip": "A missing or outdated driver shows up as a warning sign in Device Manager.",
	},
	16: {
		"title": "System Testing & Turnover",
		"about": "Prove the PC you built is ready for its owner: stress-test it, test every device, then hand it over with a signed job report.",
		"steps": ["Run the CPU, memory, disk and GPU stress tests in WaysStress", "Test the USB ports, speakers, monitor, keyboard and mouse, and network", "Fill in the job completion report from the work you did", "Sign and submit the report to hand over the PC"],
		"tip": "This PC has no graphics card: its GPU is the integrated one in the CPU.",
	},
	21: {
		"title": "Network Cable Assembly & Testing",
		"about": "Do a full cable job: read the ticket, plan the route, make the cable it asks for, test it and run it to the outlet.",
		"steps": ["Read the job ticket and plan the cable route", "Go to the crimping chair and select the ticket's cable type", "Cut and strip the cable", "Align the colour code on end A (pins 1 to 8)", "Align the colour code on end B (pins 1 to 8)", "Insert both ends into the LAN tester", "Power on the tester and verify the LED continuity"],
		"tip": "T568B: orange-white, orange, green-white, blue, blue-white, green, brown-white, brown.",
	},
	22: {
		"title": "Configure Router / Wireless Access Point",
		"about": "Connect a PC to the router and set up the wireless network from the router's web page.",
		"steps": ["Plug the RJ45 cable into the router (Point A), then into the PC socket (Point B)", "Turn on the UPS and the PC", "Open the browser and go to 192.168.0.1", "Log in as admin", "Set the wireless name and security key", "Set up the WAN and Security pages", "Check the IP settings in CMD"],
		"tip": "Use WPA2-PSK for the wireless security.",
	},
	23: {
		"title": "Set Up Wireless Security",
		"about": "Connect a second PC to the secured Wi-Fi network and prove that the link works.",
		"steps": ["Turn on UPS 2", "Turn on PC 2 and open its screen", "Set the Wi-Fi adapter to obtain its IP automatically", "Connect to the Wi-Fi network Ways_Assessment_AP", "Verify the connection in CMD with ipconfig and ping"],
		"tip": "ipconfig shows the address the PC received. ping tells you whether the other side answers.",
	},
	24: {
		"title": "Test Network Connectivity",
		"about": "Check the network from both a wired PC and a wireless PC with the same two commands, ipconfig and ping.",
		"steps": ["Turn on the main PC and set its static IP", "Check ipconfig on the main PC", "Ping the gateway and PC 2", "Turn on PC 2 and check its ipconfig", "Ping the gateway and the main PC"],
		"tip": "If the gateway does not answer, check the cable and the router before anything else.",
	},
	25: {
		"title": "Repeater, Final Inspection & Report",
		"about": "Finish the job: fix the weak Wi-Fi area, inspect your work and hand it over.",
		"steps": ["Check the Wi-Fi signal at the far end of the room", "Set up the repeater", "Check the signal again", "Go to the router and inspect the installation against the manufacturer's instructions", "Fill in and sign the network installation report"],
		"tip": "A repeater works best halfway between the router and the weak area, where it still has a good signal.",
	},
	31: {
		"title": "Set a Static IP Address on PC 1",
		"about": "Give the server PC a fixed address, so every other machine can always find it.",
		"steps": ["Connect the LAN cable to PC 1 and to the server switch", "Turn on the server switch, UPS 1 and PC 1", "Open Network Connections (ncpa.cpl)", "Assign the static IP 192.168.2.2", "Verify in CMD with ipconfig and ping"],
		"tip": "A static address must be unique in the network. Two devices with the same address clash.",
	},
	32: {
		"title": "Promote Domain Controller",
		"about": "Turn the server into a domain controller by installing Active Directory Domain Services and DNS Server, then creating a new domain.",
		"steps": ["Install the Active Directory Domain Services and DNS Server roles", "Create a new forest with the root domain circuit.local", "Set the DSRM password", "Complete the promotion and restart", "Log in as the domain administrator"],
		"tip": "Read each wizard page. The promotion only works if the root domain name is typed correctly.",
	},
	33: {
		"title": "Create a Domain User Account",
		"about": "Create the user student1 in Active Directory Users and Computers, then put it in the Students group.",
		"steps": ["Open Active Directory Users and Computers", "Go to the Users container of circuit.local", "Create the new user student1", "Set the password Password123 and never expire", "Complete the account and verify it in ADUC", "Create the group Students and add student1 to it"],
		"tip": "Passwords on school machines usually expire. Tick the option that stops that for this account.",
	},
	34: {
		"title": "Configure and Activate a DHCP Scope",
		"about": "Set up DHCP so computers get their addresses automatically.",
		"steps": ["Install the DHCP Server role, then open DHCP Manager from the Server Manager tools", "Start the New Scope Wizard under IPv4 (Scope1)", "Define the IP pool 192.168.2.10 to 192.168.2.50", "Configure the gateway 192.168.2.1 and the DNS server 192.168.2.2", "Activate the scope and verify its status"],
		"tip": "A scope hands out addresses only after it is activated.",
	},
	35: {
		"title": "Join PC 2 to the Domain",
		"about": "Connect a client PC to the network, let it get an address from DHCP and join it to the domain.",
		"steps": ["Connect PC 2 and turn on the client hardware", "Verify the DHCP lease with ipconfig /all", "Open System Properties and join the domain circuit.local", "Authorize with the domain administrator credentials", "Restart PC 2 and log in as the domain user circuit\\student1"],
		"tip": "If PC 2 has no address, the DHCP scope is not active yet.",
	},
	36: {
		"title": "DNS & Web Server",
		"about": "Put a website on the server and give it a name, so client PCs can open it by typing an address.",
		"steps": ["PC 1: install the Web Server (IIS) role in Server Manager", "PC 1: add the website CircuitSite in IIS Manager", "PC 1: add the DNS record www to 192.168.2.2 in DNS Manager", "PC 2: run nslookup www.circuit.local", "PC 2: open http://www.circuit.local in the browser"],
		"tip": "DNS turns a name into an address. If the browser cannot find the site, check the record first.",
	},
	37: {
		"title": "File Server & Permissions",
		"about": "Give each group the folders it needs and keep everyone else out, then prove it as a student.",
		"steps": ["PC 1: install the File Server role", "PC 1: create the folders Students and Faculty in C:\\Shares", "PC 1: Students folder: Change on the share, Modify on NTFS", "PC 1: Faculty folder: No Access for the Students group", "PC 2: save a file in \\\\PC_1\\Students from File Explorer", "PC 2: try \\\\PC_1\\Faculty and get Access Denied"],
		"tip": "Give only the access a group needs. Full Control would let students change the permissions too.",
	},
	38: {
		"title": "Printer Server",
		"about": "Share one network printer so every PC in the lab can print through the server.",
		"steps": ["Plug the LAN cable into the switch and the printer", "Turn on the printer", "PC 1: install Print and Document Services", "PC 1: add the printer at 192.168.2.20 and share it as CircuitPrinter", "PC 2: connect to \\\\PC_1\\CircuitPrinter and print a test page", "Collect the page at the printer"],
		"tip": "If the server cannot find the printer, check its cable and power first.",
	},
	39: {
		"title": "Policies, Checks & Report",
		"about": "Lock the network down, check everything works, and hand the server over with a signed report.",
		"steps": ["PC 1: set the password policy in Group Policy Management", "PC 1: create StudentsPolicy to block USB storage and link it", "PC 2: run gpupdate /force", "PC 1: open Server Health and start the stopped service", "Go through the pre-deployment checklist at the clipboard", "Fill in and sign the enterprise report"],
		"tip": "A GPO does nothing until it is linked, and clients only get it after an update.",
	},
	41: {
		"title": "Create a Restore Point and Registry Backup",
		"about": "Protect the system before maintenance with a restore point and a copy of the registry.",
		"steps": ["Turn on UPS 2, then PC 2, and enter the desktop", "Open System Protection from Start", "Turn on protection for drive C:", "Create the restore point Before_Maintenance_RP", "Open the Registry Editor and export Registry_Backup"],
		"tip": "Make the restore point before you change anything, not after.",
	},
	42: {
		"title": "Create a System Image Backup",
		"about": "Save a full copy of the system so it can be restored after a disaster.",
		"steps": ["Turn on UPS 2, then PC 2, and enter the desktop", "Start > Control Panel > Backup and Restore (Windows 7)", "Click Create a system image", "Choose On a hard disk: Backup Drive (D:)", "Check the drives listed and click Start backup", "Wait for it to finish, choose No, then click Close"],
		"tip": "A system image backs up the whole system. A file backup only saves the files you choose.",
	},
	43: {
		"title": "Software Maintenance & Threat Remediation",
		"about": "Keep the PC healthy: clean the disk, optimise the drive and remove a threat found by a scan.",
		"steps": ["Turn on UPS 2, then PC 2, and enter the desktop", "Start > Windows Administrative Tools > Disk Cleanup on C:", "Windows Administrative Tools > Optimize drive C:", "Start > Settings > Update & Security > Windows Security: Quick scan", "Choose Quarantine, then click Start actions"],
		"tip": "Scan first, then remove. Do not delete files you have not checked.",
	},
	44: {
		"title": "Hardware Preventive Inspection & Cleaning",
		"about": "Inspect the hardware safely and clean it with the right tools.",
		"steps": ["Toolbox: gloves and mask. Table 2: ESD strap", "Unplug the power cable at the back of the Main PC", "Remove the side panel", "Pick up the 4 cleaning tools from Table 2", "Clip the ESD strap to the case", "Clean to 100%: each dust needs its own tool", "Unclip the strap and put the side panel back", "Plug in the power, turn on UPS_Main, then the Main PC"],
		"tip": "Keys 1-4 or the mouse wheel choose a tool. The blue dot shows the dust that tool cleans. Walk too far and the clip comes off.",
	},
	45: {
		"title": "Network & Connection Troubleshooting",
		"about": "Find and fix a network problem step by step, from the cable to the browser.",
		"steps": ["Plug the RJ45 cable into the router, then the Main PC", "Press the router's power button and wait 5 seconds", "Turn on UPS_Main and the Main PC, then run ipconfig /renew", "Ping the gateway and the DNS server", "Open the browser and check internet access"],
		"tip": "Work from the bottom up: cable, router, address, then the internet.",
	},
	46: {
		"title": "System Recovery & Disaster Restore",
		"about": "Bring a broken system back to a working state using the recovery USB drive and System Restore.",
		"steps": ["Read the Contingency Plan on the clipboard", "Pick up the Recovery USB and insert it in the Main PC", "Turn on UPS_Main, then the Main PC, and enter the desktop", "Start > Control Panel > System and Security > System protection", "System Restore: choose the baseline point, Finish, then Yes", "After the restart, enter the desktop and click Close"],
		"tip": "Choose the baseline restore point, the one made before the problem started.",
	},
	47: {
		"title": "Maintenance Plan & Updates",
		"about": "Plan the upkeep of a PC: when each job runs, the latest updates, and a backup that runs by itself.",
		"steps": ["Start > Maintenance Schedule: set how often each job runs", "Start > Settings > Update & Security: install the updates and restart", "Start > Control Panel: schedule a weekly backup to Backup Drive (D:)"],
		"tip": "A plan only helps if it runs on its own. Pick a time when nobody is working.",
	},
	48: {
		"title": "Fault Diagnosis & Part Replacement",
		"about": "Find out which part failed, prove it with the right test, and replace it safely.",
		"steps": ["Read the job ticket and wear your PPE", "Turn on UPS_Main, then the Main PC, and read Event Viewer", "Test the part it points to and write it on the clipboard", "Shut down, UPS_Main off, unplug, open the PC, clip the strap", "Swap the part: the old one goes in the E-WASTE bin", "Unclip, close the PC, plug in, UPS_Main on, PC on", "Final test: multimeter for a new PSU, WaysStress for new RAM or HDD"],
		"tip": "The fault changes each time. Read the symptoms before you choose a test.",
	},
	49: {
		"title": "Final Inspection, 5S & Report",
		"about": "Finish the job the right way: check the PC, clean up the bench and write it down.",
		"steps": ["Pass the final inspection at the clipboard", "5S Sort: each leftover goes in the right bin or the toolbox", "5S Set in Order: put the tools back", "5S Shine: wipe the dust with the cloth", "5S Standardize and Sustain at the clipboard", "Fill in and sign the repair report"],
		"tip": "Old electronics and batteries are e-waste. They never go in general waste.",
	},
}

var _prev_paused: bool = false
var _prev_mouse: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _quest_id: int = 0
var _done: bool = false


## Opens the briefing for `quest_id` over `host`. Does nothing for a mission without one, in headless
## runs, or when Global.skip_mission_intro is set (used by the automated tests).
static func show_for(host: Node, quest_id: int) -> MissionIntro:
	if not INTROS.has(quest_id) or DisplayServer.get_name() == "headless" or Global.skip_mission_intro:
		return null
	var intro := MissionIntro.new()
	intro._quest_id = quest_id
	host.add_child(intro)
	return intro


func _ready() -> void:
	layer = 300
	process_mode = Node.PROCESS_MODE_ALWAYS
	_prev_paused = get_tree().paused
	_prev_mouse = Input.mouse_mode
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	for a in [&"move_forward", &"move_back", &"move_left", &"move_right", &"sprint", &"jump", &"interact", &"use_tool"]:
		Input.action_release(a)
	_build()


func _build() -> void:
	var data: Dictionary = INTROS[_quest_id]
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.08, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)

	var view := get_viewport().get_visible_rect().size
	# Phones held sideways: a wide card with the steps and the tip side by side, so it fits the short
	# screen without scrolling, and START under the right thumb.
	var phone: bool = Global.mobile_ui != null and not Global.is_portrait
	var width := minf(900.0 if phone else 640.0, view.x - 32.0)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel(18, Color(0.05, 0.09, 0.19, 0.98), Color(0.0, 0.85, 1.0, 0.6), 22))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(width, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var coc := "COC %d.%d" % [_quest_id / 10, _quest_id % 10] if _quest_id >= 10 else "QUEST %d" % _quest_id
	v.add_child(UITheme.label(coc.to_upper() + "  ·  MISSION BRIEFING", 12, UITheme.ACCENT))
	var title := UITheme.label(String(data["title"]), 24, UITheme.TEXT)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(title)

	var about := UITheme.label(String(data["about"]), 15, UITheme.TEXT)
	about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(about)
	if phone:
		# Concept: accent caps line, extra-bold title, muted summary.
		(v.get_child(0) as Label).add_theme_font_override("font", PhoneStyle.font(700))
		(v.get_child(0) as Label).add_theme_font_size_override("font_size", 14)
		title.add_theme_font_override("font", PhoneStyle.font(800))
		title.add_theme_font_size_override("font_size", 26)
		about.add_theme_color_override("font_color", PhoneStyle.MUTED)
		about.add_theme_font_size_override("font_size", 16)

	var steps_box := v
	var tip_box := v
	if phone:
		var cols := HBoxContainer.new()
		cols.add_theme_constant_override("separation", 20)
		v.add_child(cols)
		steps_box = VBoxContainer.new()
		steps_box.add_theme_constant_override("separation", 8)
		steps_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		steps_box.size_flags_stretch_ratio = 1.5
		cols.add_child(steps_box)
		var tip_card := PanelContainer.new()
		tip_card.add_theme_stylebox_override("panel", PhoneStyle.glass(14))
		panel.add_theme_stylebox_override("panel", PhoneStyle.card(22))
		tip_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tip_card.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		cols.add_child(tip_card)
		tip_box = VBoxContainer.new()
		tip_card.add_child(tip_box)

	steps_box.add_child(UITheme.label("IN THIS MISSION YOU WILL", 12, UITheme.ACCENT))
	var n := 1
	for s in data["steps"]:
		var line := UITheme.label("%d.  %s" % [n, String(s)], 15 if phone else 14, Color(0.85, 0.9, 0.95))
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		steps_box.add_child(line)
		n += 1

	var tip := UITheme.label("💡  " + String(data["tip"]), 14 if phone else 13, UITheme.WARN)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip_box.add_child(tip)

	var btn := Button.new()
	btn.text = "START MISSION"
	btn.custom_minimum_size = Vector2(0, 50)
	btn.focus_mode = Control.FOCUS_ALL
	UITheme.button(btn, &"primary", 16)
	btn.pressed.connect(_close)
	v.add_child(btn)
	btn.grab_focus.call_deferred()
	if phone:
		PhoneStyle.button(btn, &"primary", 19)
		btn.custom_minimum_size = Vector2(280, 60)
		btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	else:
		v.add_child(UITheme.label("Enter, Space or E also starts. Tap the button on a touch screen.", 11, UITheme.MUTED))

	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.25)


func _input(event: InputEvent) -> void:
	if _done:
		return
	if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_close()
	elif event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_SPACE or event.keycode == KEY_ENTER):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	if _done:
		return
	_done = true
	Global.play_click()
	get_tree().paused = _prev_paused
	if _prev_mouse == Input.MOUSE_MODE_CAPTURED and not Global.is_mobile:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	closed.emit()
	queue_free()
