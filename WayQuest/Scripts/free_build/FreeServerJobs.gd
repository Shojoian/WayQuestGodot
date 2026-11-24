# Scripts/free_build/FreeServerJobs.gd
# Free Build only: the server jobs of COC 3.6 to 3.9 as a sandbox. Their own mission windows (IIS, DNS,
# file shares, print server, Group Policy, server health) run here without the mission: no Task Progress,
# no saved progress, no completion and nothing blinking in the room. Any job, in any order, from any PC;
# what is not ready answers with an error. FreePcs creates this node and passes the PC hooks to it.
# Design: docs/superpowers/specs/2026-11-22-free-build-sandbox-design.md
extends Node

const UI := preload("res://Scripts/coc1/Coc1Ui.gd")

const ROLES := {"iis": "Web Server (IIS)", "files": "File Server", "print": "Print and Document Services"}
const JOB_SHEET := [
	["Domain", "circuit.local"],
	["Server (PC 1)", "192.168.2.2"],
	["Website", "CircuitSite, port 80, host www.circuit.local"],
	["DNS record", "www  ->  192.168.2.2"],
	["Shared folders", "Students: Change / Modify.  Faculty: No Access / No Access"],
	["Printer", "192.168.2.20, shared as CircuitPrinter"],
	["Connect to printer", "\\\\PC_1\\CircuitPrinter"],
	["Password policy", "8 characters, complex, 42 days"],
	["New GPO", "StudentsPolicy: block USB, link to the domain"],
]

## [Tools menu id, icon, name, what it needs: a ROLES key, "adds" (AD DS) or "" (nothing)]
const TOOLS := [
	["ToolsIIS", "🌐", "IIS Manager", "iis"],
	["ToolsDNS", "🧭", "DNS Manager", "adds"],
	["ToolsFiles", "🗂", "File and Storage Services", "files"],
	["ToolsPrint", "🖨", "Print Management", "print"],
	["ToolsGPO", "📜", "Group Policy Management", "adds"],
	["ToolsHealth", "🩺", "Server Health", ""],
]
const AD_DS := "Active Directory Domain Services"
const NOT_INSTALLED := "%s is not installed on PC_1. Add the %s role in Server Manager first."
const NO_LINK := "Cannot connect to PC_1. Check this PC's network cable."
const DOMAIN := "This computer is not in the circuit.local domain."
const SITE_NAMES := ["www.circuit.local", "192.168.2.2"]
const PING_NO_LINK := "\nPinging www.circuit.local with 32 bytes of data:\nDestination host unreachable.\nDestination host unreachable.\nDestination host unreachable.\nDestination host unreachable.\n"

var stage: Node          # FreePcs
var host: Node
var web
var files
var printer
var report


func setup(s: Node) -> void:
	stage = s
	host = s.host
	web = _helper(Web.new(), "FreeWeb")
	files = _helper(Files.new(), "FreeFiles")
	printer = _helper(Printer.new(), "FreePrinter")
	report = _helper(Report.new(), "FreeReport")


func _helper(h: Node, node_name: String) -> Node:
	h.name = node_name
	add_child(h)
	h.setup(host)
	return h


# ------------------------------------------------------------------------------
# Roles
# ------------------------------------------------------------------------------

func is_installed(key: String) -> bool:
	match key:
		"iis":
			return web.iis_installed
		"files":
			return files.role_done
		"print":
			return printer.role_done
	return false


func install(key: String) -> void:
	if is_installed(key):
		return
	match key:
		"iis":
			web.on_role_installed()
		"files":
			files.on_role_installed()
		"print":
			printer.on_role_installed()


## The Add Roles wizard's pages (pc_assembly draws them; this adds the job roles, in any order).
func roles_page(page: int, container: VBoxContainer, state: Dictionary) -> void:
	var picked: Array = ROLES.keys().filter(func(k): return state.get("free_" + k, false) and not is_installed(k))
	match page:
		3:
			for key in ROLES:
				var chk := CheckBox.new()
				var done := is_installed(key)
				chk.text = ROLES[key] + (" (Installed)" if done else "")
				chk.button_pressed = done or state.get("free_" + key, false)
				chk.disabled = done
				chk.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
				chk.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
				chk.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
				chk.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
				chk.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.48))
				chk.toggled.connect(func(on: bool): state["free_" + key] = on)
				_add_before_spacer(container, chk)
		6:
			if not picked.is_empty():
				var lbl := UI.label("  • " + "\n  • ".join(picked.map(func(k): return ROLES[k])), 12, Color(0.2, 0.2, 0.2))
				_add_before_spacer(container, lbl)
		7:
			var done_lbl := UI.label("", 12, Color(0.1, 0.6, 0.2))
			_add_before_spacer(container, done_lbl)
			get_tree().create_timer(2.1).timeout.connect(func():
				for key in picked:
					install(key)
				if not picked.is_empty() and is_instance_valid(done_lbl):
					done_lbl.text = "Installed on PC_1: %s." % ", ".join(picked.map(func(k): return ROLES[k]))
			)
			# The base wizard reopens on its last page; a fresh one lets the next role go in
			for b in container.find_children("*", "Button", true, false):
				if (b as Button).text == "Close" and not b.is_queued_for_deletion():
					var wizard: Node = host.pc1_add_roles_wizard
					(b as Button).pressed.connect(func():
						if is_instance_valid(wizard):
							wizard.queue_free()
						host.pc1_add_roles_wizard = null
					)


## The wizard page ends in an expanding spacer and the buttons: new lines go above them.
func _add_before_spacer(container: VBoxContainer, node: Control) -> void:
	var spacer: Node = null
	for c in container.get_children():
		if not c.is_queued_for_deletion() and c.get_class() == "Control":
			spacer = c
	container.add_child(node)
	if spacer:
		container.move_child(node, spacer.get_index())


# ------------------------------------------------------------------------------
# Server tools on every PC
# ------------------------------------------------------------------------------

## Server Manager's Tools menu lines (Coc3Pc lists them through FreePcs.tool_entries).
func tool_entries() -> Array:
	return TOOLS.map(func(t): return [t[0], "%s %s" % [t[1], t[2]], run_tool.bind(t[0])])


## Every PC manages PC_1: from PC 1 itself, or remotely over this PC's own network link.
func _reaches_server(pc: int) -> bool:
	return pc == 1 or (pc >= 0 and stage.link_ok(pc) and (pc != 2 or stage.errors.name_problem() == ""))


## Why the server cannot be reached, as that PC would say it.
func _why_not(pc: int) -> String:
	if pc == 2 and stage.link_ok(2) and stage.errors.name_problem() != "":
		return stage.errors.name_problem()
	return NO_LINK


func run_tool(id: String) -> void:
	var spec: Array = TOOLS.filter(func(t): return t[0] == id)[0]
	if not _reaches_server(stage.current_pc()):
		show_error(spec[2], _why_not(stage.current_pc()))
		return
	var need: String = spec[3]
	if (need == "adds" and not Global.pc1_ad_ds_installed) or (ROLES.has(need) and not is_installed(need)):
		show_error(spec[2], NOT_INSTALLED % [spec[2], AD_DS if need == "adds" else ROLES[need]])
		return
	match id:
		"ToolsIIS":
			web.open_iis()
		"ToolsDNS":
			web.open_dns()
		"ToolsFiles":
			files.open_manager()
		"ToolsPrint":
			printer.open_print()
		"ToolsGPO":
			report.open_gpo()
		"ToolsHealth":
			report.open_health()


## Start menu lines added on every PC, kept short: the ten server windows sit in one Server Tools window.
## File Explorer is the desktop's own (FreePcs.open_files shows PC_1's shares on PC 2).
## The job apps each PC can run: the server windows on PC 1 (the server), the client apps on PC 2 (the
## domain PC). PC_Main is a workgroup workstation, outside the server jobs.
func pc_entries(pc: int) -> Array:
	var list := []
	if pc == 1:
		list.append_array(server_entries(1))
	if pc != 0:
		list.append(["🌐", "WaysBrowser", func(): host._open_waysbrowser_gui(screen())])
		list.append(["📄", "Job Sheet", open_job_sheet])
	if pc == 2:
		list.append(["🖨", "Printers", func(): _as_client(pc, "Printers", printer.open_printers)])
	return list


## A Start menu folder opened: its apps as buttons, two columns.
func open_folder(title: String, entries: Array) -> void:
	var root := screen()
	if root == null:
		return
	var rows := int(ceil(entries.size() / 2.0))
	var win := UI.light_window(root, "FreeFolder", title, Vector2(560, 74 + rows * 44))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 6)
	(win.get_meta("body") as VBoxContainer).add_child(grid)
	for e in entries:
		var run: Callable = e[2]
		var b := UI.flat_button("  %s  %s" % [e[0], e[1]], UI.TEXT, Color(0.88, 0.89, 0.92), 13)
		b.name = "Tool_" + String(e[1]).replace(" ", "")
		b.custom_minimum_size = Vector2(260, 38)
		preload("res://Scripts/ui/PcIcons.gd").apply(b, e[1])
		b.pressed.connect(func():
			win.queue_free()
			run.call()
		)
		grid.add_child(b)


## The ten server windows (PC 1's Server Tools folder).
func server_entries(_pc: int = 1) -> Array:
	var list := []
	for spec in [["🖳", "Server Manager", "_open_pc1_server_manager_window"], ["➕", "Add Roles and Features", "_open_pc1_add_roles_wizard"],
			["👥", "Active Directory Users and Computers", "_open_pc1_aduc_window"], ["🧾", "DHCP", "_open_pc1_dhcp_window"]]:
		list.append([spec[0], spec[1], Callable(host, spec[2])])
	for t in TOOLS:
		list.append([t[1], t[2], run_tool.bind(t[0])])
	return list


## File Explorer on PC 2 (Coc3Pc asks the stage first): PC_1's shares once PC 2 is in the domain and
## cabled; otherwise the plain local explorer, with the reason the shares are missing.
func open_files(root: Control) -> bool:
	if root.name != &"PC2MonitorRoot":
		return false
	if not domain_member(2) or not _reaches_server(2):
		host._show_free_toast(DOMAIN if not domain_member(2) else _why_not(2), 3.5, root)
		return false
	return files.open_files(root)


# ------------------------------------------------------------------------------
# The client side: website, name lookup, shares, policy, printer
# ------------------------------------------------------------------------------

## The server itself, or PC 2 once it has joined circuit.local. PC_Main stays a workgroup PC.
func domain_member(pc: int) -> bool:
	return pc == 1 or (pc == 2 and Global.pc2_domain_joined)


func _as_client(pc: int, title: String, open: Callable) -> void:
	if not domain_member(pc):
		show_error(title, DOMAIN)
	elif not _reaches_server(pc):
		show_error(title, _why_not(pc))
	else:
		open.call()


## The job commands on any PC's Command Prompt; "" leaves the line to Free Build's own answers.
func run_cmd(pc: int, line: String) -> String:
	if line == "nslookup " + web.WEB_NAME:
		return web.run_cmd(line) if _reaches_server(pc) else "*** Can't find server: network cable unplugged\n"
	if line == "ping " + web.WEB_NAME:
		return web.run_cmd(line) if _reaches_server(pc) else PING_NO_LINK
	if line == "gpupdate /force":
		if not domain_member(pc):
			return DOMAIN + "\n"
		if not _reaches_server(pc):
			return "Updating policy...\nThe processing of Group Policy failed because of lack of network connectivity to a domain controller.\n"
		return report.run_cmd(line)
	return ""


## The browser: only the job's website is answered here; Router Admin and every other page are left alone.
func render_page(url: String, panel: PanelContainer) -> bool:
	var clean := url.strip_edges().to_lower().trim_prefix("http://").trim_prefix("https://").trim_suffix("/")
	if not clean in SITE_NAMES:
		return false
	if not _reaches_server(stage.current_pc()):
		var page := VBoxContainer.new()
		page.name = "BrowserPage"
		page.add_theme_constant_override("separation", 10)
		panel.add_child(page)
		page.add_child(UI.label("This site can't be reached", 18))
		page.add_child(UI.label(_why_not(stage.current_pc()) if stage.current_pc() == 2 and stage.link_ok(2) else "Network cable unplugged. Check this PC's network cable.", 12, UI.DIM))
		return true
	return web.render_page(url, panel)


# ------------------------------------------------------------------------------
# The printer in the room: power button, the printed page
# ------------------------------------------------------------------------------

## [id, position, radius, prompt] for FreePcs.aim.
func room_targets() -> Array:
	var out := []
	var button := host.find_child("Printer_Power_Button", true, false) as Node3D
	if button and button.is_visible_in_tree():
		out.append(["printer_power", button.global_position, 1.1, "Turn off the printer" if printer.printer_on else "Turn on the printer"])
	var tray := host.find_child("Printer_Paper_Out", true, false) as Node3D
	if tray and printer.printed and not printer.collected:
		out.append(["page", tray.global_position, 1.2, "Collect the printed page"])
	return out


## True when the id is the printer's.
func room_action(id: String) -> bool:
	match id:
		"printer_power":
			printer.printer_on = not printer.printer_on
			GameAudio.play("place", -8.0)
			if printer.printer_on:
				host.coc3_printer_light()
			var light := host.find_child("Printer_Light", true, false)
			var glow := light.get_node_or_null("Glow") as Node3D if light else null
			if glow:
				glow.visible = printer.printer_on
		"page":
			if printer.printed and not printer.collected:
				printer.room_action("page")       # into the hand, read
				get_tree().create_timer(2.5).timeout.connect(_put_page_away)
		_:
			return false
	stage.aim()
	return true


## The page is read and put away, so another can be printed.
func _put_page_away() -> void:
	if printer._page and is_instance_valid(printer._page):
		printer._page.queue_free()
	printer._page = null
	printer.printed = false
	printer.collected = false
	stage.aim()


func holding() -> bool:
	return printer.holding()


# ------------------------------------------------------------------------------
# Windows on the open PC screen
# ------------------------------------------------------------------------------

## The PC screen that is open (PC_Main and PC 1 share PC1MonitorRoot), or null.
func screen() -> Control:
	var one: Control = stage.pc_root(1)
	return one if one else stage.pc_root(2)


func show_error(title: String, text: String) -> void:
	var root := screen()
	if root == null:
		return
	var win := UI.light_window(root, "FreeServerError", title, Vector2(440, 170))
	var body := win.get_meta("body") as VBoxContainer
	var msg := UI.label(text, 13)
	msg.name = "ErrorText"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size.x = 400
	body.add_child(msg)
	var ok := UI.flat_button(" OK ", Color.WHITE, UI.ACCENT, 13)
	ok.name = "ErrorOK"
	ok.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.custom_minimum_size.y = 34
	ok.pressed.connect(win.queue_free)
	body.add_child(ok)


## The values of the COC 3 job sheet: Free Build has no checklist, so this is what to aim for.
func open_job_sheet() -> void:
	var root := screen()
	if root == null:
		return
	var win := UI.light_window(root, "FreeJobSheet", "Job Sheet - circuit.local server", Vector2(560, 360))
	var body := win.get_meta("body") as VBoxContainer
	for row in JOB_SHEET:
		var line := HBoxContainer.new()
		var key := UI.label(row[0], 12, UI.DIM)
		key.custom_minimum_size.x = 150
		line.add_child(key)
		var value := UI.label(row[1], 12)
		value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(value)
		body.add_child(line)


# ------------------------------------------------------------------------------
# The mission jobs, without the mission
# ------------------------------------------------------------------------------

class Web extends "res://Scripts/coc3/Coc36Web.gd":
	func setup(h: Node) -> void:
		setup_kit(h)
		set_process_input(false)
		set_process(false)      # the kit's per-frame prompt and hints: FreePcs owns the room here
	func aim() -> void:
		targets = []
	func _job_progress() -> void:
		pass
	func refresh_tracker() -> void:
		pass
	func place_tracker() -> void:
		pass
	func pc_root(_pc: int) -> Control:
		return super.pc_root(1) if super.pc_root(1) else super.pc_root(2)


class Files extends "res://Scripts/coc3/Coc37Files.gd":
	func setup(h: Node) -> void:
		setup_kit(h)
		set_process_input(false)
		set_process(false)      # the kit's per-frame prompt and hints: FreePcs owns the room here
	func aim() -> void:
		targets = []
	func _job_progress() -> void:
		pass
	func refresh_tracker() -> void:
		pass
	func place_tracker() -> void:
		pass
	func pc_root(_pc: int) -> Control:
		return super.pc_root(1) if super.pc_root(1) else super.pc_root(2)


class Printer extends "res://Scripts/coc3/Coc38Printer.gd":
	func setup(h: Node) -> void:
		setup_kit(h)
		set_process_input(false)
		set_process(false)      # the kit's per-frame prompt and hints: FreePcs owns the room here
	func aim() -> void:
		targets = []
	func _job_progress() -> void:
		pass
	func refresh_tracker() -> void:
		pass
	func place_tracker() -> void:
		pass
	func pc_root(_pc: int) -> Control:
		return super.pc_root(1) if super.pc_root(1) else super.pc_root(2)
	## Free Build's printer can be turned off or unplugged after it was added: Print Test Page then fails.
	func _fill_client(list: VBoxContainer) -> void:
		super._fill_client(list)
		var test := list.get_node_or_null("PrintTest") as Button
		if test == null:
			return
		for c in test.pressed.get_connections():
			var original: Callable = c["callable"]
			test.pressed.disconnect(original)
			test.pressed.connect(func():
				if printer_on and printer_plugged:
					original.call()
				else:
					get_parent().show_error("Printers", "The printer is offline. Check its power and its network cable.")
			)


class Report extends "res://Scripts/coc3/Coc39Report.gd":
	func setup(h: Node) -> void:
		setup_kit(h)
		set_process_input(false)
		set_process(false)      # the kit's per-frame prompt and hints: FreePcs owns the room here
	func aim() -> void:
		targets = []
	func _job_progress() -> void:
		pass
	func refresh_tracker() -> void:
		pass
	func place_tracker() -> void:
		pass
	func pc_root(_pc: int) -> Control:
		return super.pc_root(1) if super.pc_root(1) else super.pc_root(2)
