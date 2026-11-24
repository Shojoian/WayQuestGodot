# Scripts/free_build/FreePcs.gd
# Free Build only: PC_Main, PC 1 (the server) and PC 2 work without a mission. Each PC has its own
# Start menu with the apps of COC 1 to 4. It uses the COC 3 job hooks through _coc3_stage, so the
# missions' own windows open here too. COC_BaseScript creates it in _create_free_build_pcs.
# The cleaning tools are held by the COC 4.4 code it inherits, so they are held the same way here.
extends "res://Scripts/coc4/Coc44Prep.gd"

const ADAPTER := "Ethernet"

const REPAIR := preload("res://Scripts/coc4/Coc48Repair.gd")
const PASTE_SIZE := 1.7       # as in COC 1.1
const CRIMPER_SIZE := 1.6     # as the cutter of COC 2.1
const HOLD_RAISE := Vector3(0.0, 0.12, 0.0)      # the fist lifts what it holds above the prompt box

const PORTS := ["LANCABLE_INSERT_TO_PC1", "LANCABLE_INSERT_TO_PC2", "PC1_LAN_CABLE_INSERT", "PC2_LAN_CABLE_INSERT"]
const ADDRESS := {1: "192.168.2.2", 2: "192.168.2.3"}
const MAIN_ADDRESS := "192.168.1.10"     # PC_Main on the router's network
const ROUTER_ADDRESS := "192.168.1.1"
const ROUTER := "AssemblyArea/Router/"
const PASTE_SECONDS := 1.0               # as long as in COC 1.1
const NO_CABLE := "\nEthernet adapter Ethernet:\n\n   Media State . . . . . . . . . . . : Media disconnected\n"
const NO_REPLY := "\nPinging host with 32 bytes of data:\nDestination host unreachable.\nDestination host unreachable.\nDestination host unreachable.\nDestination host unreachable.\n\nPing statistics: Sent = 4, Received = 0, Lost = 4 (100% loss)\n"

const TIMED_OUT := "
Pinging %s with 32 bytes of data:
Request timed out.
Request timed out.
Request timed out.
Request timed out.

Ping statistics: Sent = 4, Received = 0, Lost = 4 (100%% loss)
"

var _link := {}              # pc number: the type of the cable from it to the switch
var _direct := ""            # the type of a cable from PC 1 straight to PC 2
var _direct_tube: MeshInstance3D = null
var _main_open := false
var _in_fist: Node3D = null
var _in_fist_id := ""
var _grip := Vector3.ZERO
var _paste_base := Transform3D()
var _paste_axis := Vector3.ZERO
var _had_tool := false
var _main_ends := {"router": false, "pc": false}    # the cable from PC_Main to the router
var _main_type := ""         # its type, once both ends are in
var _printer_ends := {"switch": false, "printer": false}    # the cable from the switch to the network printer
var _printer_type := ""
var _aim_key := ""
var paste_on := false        # thermal paste on the CPU
var _paste_time := 0.0
var _paste_said := false
var _paste_blob: MeshInstance3D = null


## After the room's hover code, so this prompt is the one shown.
func _ready() -> void:
	process_priority = 200


func setup(h: Node) -> void:
	setup_stage(h, "Free Build", [])
	# No tasks in Free Build, so no Task Progress on the PCs either
	_tracker.queue_free()
	_tracker = null
	host._task_tracker_panel = null
	aim()
	jobs = preload("res://Scripts/free_build/FreeServerJobs.gd").new()
	jobs.name = "FreeServerJobs"
	add_child(jobs)
	jobs.setup(self)
	errors = preload("res://Scripts/free_build/FreeErrors.gd").new()
	errors.name = "FreeErrors"
	add_child(errors)
	errors.setup(self)
	if not Global.practice_returning:
		_no_cables.call_deferred()


## No network cable is plugged in at the start: the player brings them from the parts cabinet or crimps
## them. (The room's cable models stood there as if plugged, though no port was connected.)
func _no_cables() -> void:
	for pc in [1, 2]:
		host._set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC%d" % pc, false)
		host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [pc, pc], false)
		var wire := host.get_node_or_null("ServerCables/RJ45_TO_PC%d_Cable_Mesh" % pc) as Node3D
		if wire:
			wire.visible = false
	_show_printer()
	aim()


var errors: Node     # what PC 1 and PC 2 say when something is wrong (FreeErrors)
var shutting_down := 0      # the lab PC that is being shut down properly
var jobs: Node       # the COC 3.6 to 3.9 server jobs as a sandbox (FreeServerJobs)


## Add Roles wizard (COC_BaseScript calls it in Free Build): the server job roles.
func free_roles_page(page: int, container: VBoxContainer, state: Dictionary) -> void:
	jobs.roles_page(page, container, state)


## 0 PC_Main, 1 PC 1, 2 PC 2: the PC whose screen is open, or -1.
func current_pc() -> int:
	if pc_root(1):
		return 0 if _main_open else 1
	return 2 if pc_root(2) else -1


## The room has no task to show: only the two lab PCs are targets. PC_Main keeps its own monitor hover.
func aim() -> void:
	targets = []
	if host.is_holding_lan_cable:
		_aim_cable()           # with a cable in the hand only its sockets are targets
		return
	for pc in [1, 2]:
		var spot := host.find_child("PC_%d_SCREEN" % pc, true, false) as Node3D
		if spot == null:
			continue
		var on: bool = host._get_pc_power(pc)
		var text := "Access the PC %d screen" % pc if on else "Power ON PC %d" % pc
		targets.append(["pc%d" % pc if on else "power%d" % pc, spot.global_position, 1.1, text])
	var shelf: Node3D = host._free_inventory.cabinet if host._free_inventory else null
	if shelf:
		targets.append(["cabinet", _middle_of(shelf), 1.6, "Open the parts cabinet"])
	for end in ["router", "pc"]:
		var socket := _main_socket(end)
		if socket and _main_ends[end]:
			targets.append(["main_" + end, socket.global_position, 0.45, "Take the PC_Main cable out"])
	for end in ["switch", "printer"]:
		var socket := _printer_socket(end)
		if socket and _printer_ends[end]:
			targets.append(["prn_" + end, socket.global_position, PRINTER_REACH[end], "Take the printer cable out"])
	if jobs:
		targets.append_array(jobs.room_targets())      # the printer's power button and its page


const PRINTER_REACH := {"switch": 0.3, "printer": 0.9}


## The sockets the cable in the hand fits now: one end in, only that cable's other end is left.
func _aim_cable() -> void:
	if host.active_cable_pair_index != 0:
		return                 # its other end is in a switch or lab PC port: those are base targets
	if not printer_half():
		for end in ["router", "pc"]:
			var socket := _main_socket(end)
			if socket and not _main_ends[end]:
				targets.append(["main_" + end, socket.global_position, 0.6, "Plug the cable into the router" if end == "router" else "Plug the cable into PC_Main"])
	if not main_half():
		for end in ["switch", "printer"]:
			var socket := _printer_socket(end)
			if socket and not _printer_ends[end]:
				targets.append(["prn_" + end, socket.global_position, PRINTER_REACH[end], "Plug the cable into the switch (printer port)" if end == "switch" else "Plug the cable into the printer"])


func _middle_of(node: Node3D) -> Vector3:
	var mesh := node.find_children("*", "MeshInstance3D", true, false)
	if mesh.is_empty():
		return node.global_position
	return (mesh[0] as MeshInstance3D).global_transform * (mesh[0] as MeshInstance3D).get_aabb().get_center()


## The hand reaches out, then the cabinet's window pops up.
func _reach_for_cabinet() -> void:
	_hand_time = 0.8
	host._arm_action(&"Open")
	await get_tree().create_timer(0.35).timeout
	host._free_inventory.open_cabinet()


func holding() -> bool:
	return _in_fist != null or _hand_time > 0.0 or host.is_holding_lan_cable or (jobs != null and jobs.holding())


## Puts a tool in the fist the way its COC holds it; "" empties the fist.
func hold(id: String, path: String = "") -> void:
	if _in_fist:
		_in_fist.queue_free()
	_in_fist = null
	_in_fist_id = id
	var arms = host.get("_arms_node")
	if arms:
		arms.hold_raise = Vector3.ZERO
	if id == "" or arms == null:
		return
	if id == "Multimeter":
		_in_fist = part_model(path, "COC48_HeldMeter")     # COC 4.8
		hold_in_hand(_in_fist, REPAIR.METER_SIZE)
		_grip = _in_fist.transform * REPAIR.METER_MIDDLE
		arms.hold_raise = REPAIR.METER_RAISE
		return
	_in_fist = Node3D.new()
	_in_fist.name = "FreeHeld_" + id
	_in_fist.add_child((load(path) as PackedScene).instantiate())
	add_child(_in_fist)
	arms.hold_raise = HOLD_RAISE
	if id == "Thermal_Paste":
		var info := hold_in_hand(_in_fist, PASTE_SIZE)      # COC 1.1
		_paste_base = _in_fist.transform
		_paste_axis = info.get("axis", Vector3.ZERO)
	else:
		hold_in_hand(_in_fist, CRIMPER_SIZE)                # COC 2.1
		_in_fist.transform = Transform3D(Basis(Vector3.BACK, PI)) * _in_fist.transform   # blades up, grip in the fist


## The syringe's nozzle points at the crosshair, as in COC 1.1.
func _aim_paste() -> void:
	var socket := _in_fist.get_parent() as Node3D
	var cam := host.player_camera as Camera3D
	var axis := (_paste_base.basis * _paste_axis).normalized()
	var target := socket.global_transform.affine_inverse() * (cam.global_position - cam.global_transform.basis.z * 3.0)
	if target.length() > 0.001 and axis.length() > 0.001:
		var turn := Basis(Quaternion(axis, target.normalized()))
		_in_fist.transform = Transform3D(turn * _paste_base.basis, turn * _paste_base.origin)


func _hold_each_frame() -> void:
	var has_tool: bool = host._active_cleaning_tool != ""
	if has_tool:
		_rub_44()
		_raise_hand()
		_solid_tool()
		_hold_cans()
	elif _had_tool:
		var arms = host.get("_arms_node")
		if _in_fist == null:
			arms.hold_raise = Vector3.ZERO
		arms.work_reach = Vector3.ZERO
		_solid_for = ""
	_had_tool = has_tool
	if _in_fist_id == "Multimeter":
		stand_in_hand(_in_fist, _grip, REPAIR.METER_MIDDLE, REPAIR.METER_IN_HAND)
	elif _in_fist_id == "Thermal_Paste":
		_aim_paste()
	HandHolds.place(host, host._free_inventory.equipped)     # saved with scenes/tools/HandPlacement.tscn


func place_tracker() -> void:
	pass


func refresh_tracker() -> void:
	pass


func try_interact() -> bool:
	if monitor_open():
		return true
	if looked == "prn_switch" and _nearer_than_port():
		_printer_press("switch")
		return true       # the printer's port is next to the PC ports on the switch
	if host.hovered_server_button in PORTS or host.is_assembly_mode:
		return false      # the LAN ports sit next to the PC targets; seated, E is for the parts
	if looked != "" and jobs.room_action(looked):
		return true       # the printer
	if looked == "cabinet":
		_reach_for_cabinet()
		return true
	if looked.begins_with("main_"):
		_main_press(looked.substr(5))
		return true
	if looked.begins_with("prn_"):
		_printer_press(looked.substr(4))
		return true
	if looked == "" or host._free_blocked("monitor"):
		return false
	if looked == "pc1":
		_main_open = false
		open_pc(1)
	elif looked == "pc2":
		_main_open = false
		open_pc(2)
	else:
		var pc := int(looked.right(1))
		var why: String = errors.power_problem(pc)
		if why == "":
			_set_lab_pc(pc, true)
		else:
			GameAudio.play("error", -10.0)
			host._show_free_toast(why, 3.0)
	return true


func open_main() -> void:
	_main_open = true
	open_pc(1)


var _booted := {0: false, 1: false, 2: false}    # PC_Main, PC 1, PC 2: booted since last power on


## Each PC boots the first time its screen opens after it was turned on, as in the COCs.
func open_pc(pc: int) -> void:
	var which := 0 if pc == 1 and _main_open else pc
	var first: bool = not _booted[which] and not monitor_open()
	booted = true      # the COC 4 job boot (PC_Main only, once) is replaced by this one
	super.open_pc(pc)
	if first and pc_root(pc):
		_booted[which] = true
		_boot_screens(pc_root(pc), errors.boot_pages(which), func(): pass)


## A PC that is off boots again next time.
func _forget_boots() -> void:
	if not Global.is_pc_power_on:
		_booted[0] = false
	for pc in [1, 2]:
		if not host._get_pc_power(pc):
			_booted[pc] = false


func _set_lab_pc(pc: int, on: bool) -> void:
	host._set_pc_power(pc, on)
	var body := host.find_child("pc_%d" % pc, true, false) as Node
	var light: Node = host._find_node_recursive(body, "PC_%d_LIGHT_INDECATOR" % pc) if body else null
	if light:
		host._set_pc_indicator_color(light, Color(0.0, 1.0, 0.0))
		light.visible = on
	aim()


func _shut_down(pc: int) -> void:
	close_pc()
	if pc == 0:
		Global.is_pc_power_on = false
		host._set_pc_power_visuals(false)
	else:
		shutting_down = pc
		_set_lab_pc(pc, false)


func desktop_entries(screen: Control) -> Array:
	var pc = host._coc3_pc
	if screen.name == &"PC2MonitorRoot":
		pc.menu_user = "student1"
		return _in_folders(_pc2_apps(screen) + jobs.pc_entries(2), 2)
	if _main_open:
		pc.menu_user = "User"
		return _in_folders(_main_apps(screen), 0)
	pc.menu_user = "Administrator"
	return _in_folders(_pc1_apps(screen) + jobs.pc_entries(1), 1)


## Start menu folders per PC, [folder, apps inside]. Each PC lists only what runs on it: PC_Main is the
## workstation (COC 1, 2 and 4 tools), PC 1 the server (COC 3), PC 2 the domain client.
const FOLDERS := {
	0: [["System", ["Settings", "Control Panel", "System Protection", "Registry Editor", "Windows Administrative Tools",
				"Device Manager", "Windows Update", "Windows Security", "Backup and Restore"]],
		["Network", ["Network Connections", "Wi-Fi Settings", "WaysBrowser", "Router Admin (192.168.1.1)"]],
		["Files", ["This PC", "Downloads"]]],
	1: [["Server Tools", ["Server Manager", "Add Roles and Features", "Active Directory Users and Computers", "DHCP",
				"IIS Manager", "DNS Manager", "File and Storage Services", "Print Management", "Group Policy Management", "Server Health"]],
		["Network", ["Network Connections", "WaysBrowser"]]],
	2: [["System", ["Settings", "System Properties", "Control Panel"]],
		["Network", ["Network Connections", "WaysBrowser", "Printers"]]],
}


## The apps sorted into the PC's folders (a folder entry carries its apps as a 4th item); the rest stay
## at the top level, and Shut Down last. The first app with a name wins (PC_Main keeps its own browser).
func _in_folders(apps: Array, pc: int) -> Array:
	var by_name := {}
	for e in apps:
		if not by_name.has(e[1]):
			by_name[e[1]] = e
	var out := []
	var used := {}
	for f in FOLDERS[pc]:
		var inside := []
		for app in f[1]:
			if by_name.has(app):
				inside.append(by_name[app])
				used[app] = true
		if not inside.is_empty():
			out.append(["🗂", f[0], jobs.open_folder.bind(f[0], inside), inside])
	for app in by_name:
		if not used.has(app) and app != "Shut Down":
			out.append(by_name[app])
	if by_name.has("Shut Down"):
		out.append(by_name["Shut Down"])
	return out


## Server Manager > Tools (Coc3Pc lists these): the COC 3.6 to 3.9 tools.
func tool_entries() -> Array:
	return jobs.tool_entries()


## File Explorer (Coc3Pc asks first): PC 2 browses PC_1's shares.
func open_files(screen: Control) -> bool:
	return jobs.open_files(screen)


## WaysBrowser pages (COC_BaseScript asks first): only the job's website is answered here.
func render_page(url: String, panel: PanelContainer) -> bool:
	return jobs.render_page(url, panel)


func _main_apps(root: Control) -> Array:
	var h = host
	var pc = host._coc3_pc
	return [
		["⚙", "Settings", func(): pc.settings()._open_settings(root)],
		["🖥", "Control Panel", func(): _control_panel(root)],
		["🛡", "System Protection", func(): h._open_coc4_1_sysdm_window(root)],
		["📝", "Registry Editor", func(): h._open_coc4_1_regedit_uac(root)],
		["🗂", "Windows Administrative Tools", func(): pc._open_admin_tools(root)],
		["🧰", "Device Manager", func(): pc.settings().open_device_manager(root)],
		["🔄", "Windows Update", func(): pc.settings()._open_waysupdate(root)],
		["🛡", "Windows Security", func(): h._open_coc4_3_windows_security_window(root)],
		["💾", "Backup and Restore", func(): h._open_coc4_2_sdclt_window(root)],
		["💻", "This PC", func(): h._open_this_pc_window(root)],
		["⬇", "Downloads", func(): h._open_downloads_browser_window(root)],
		["🌐", "Network Connections", func(): pc.open_adapter_window(root, ADAPTER)],
		["📶", "Wi-Fi Settings", func(): h._open_coc2_3_network_connections_window(root)],
		["⬛", "Command Prompt", func(): _open_cmd(0, root)],
		["🌐", "WaysBrowser", func(): h._show_coc4_5_browser_window(root)],
		["📡", "Router Admin (192.168.1.1)", func(): h._open_waysbrowser_gui(root)],
		["▶", "Run", func(): h._open_coc4_1_run_dialog(root)],
		["⏻", "Shut Down", func(): _shut_down(0)],
	]


## The mission's window also writes its own account on the desktop.
func _control_panel(root: Control) -> void:
	host._open_coc4_2_control_panel_window(root)
	for c in root.get_children():
		if c is Label and (c as Label).text.begins_with("Logged in:"):
			(c as Label).text = "Logged in: User"


func _pc1_apps(root: Control) -> Array:
	var h = host
	return [
		["🖳", "Server Manager", func(): h._open_pc1_server_manager_window()],
		["➕", "Add Roles and Features", func(): h._open_pc1_add_roles_wizard()],
		["👥", "Active Directory Users and Computers", func(): h._open_pc1_aduc_window()],
		["🧾", "DHCP", func(): h._open_pc1_dhcp_window()],
		["🌐", "Network Connections", func(): h._open_pc1_ncpa_window()],
		["⬛", "Command Prompt", func(): _open_cmd(1, root)],
		["▶", "Run", func(): h._open_coc4_1_run_dialog(root)],
		["⏻", "Shut Down", func(): _shut_down(1)],
	]


func _pc2_apps(root: Control) -> Array:
	var h = host
	var pc = host._coc3_pc
	return [
		["⚙", "Settings", func(): pc.settings()._open_settings(root)],
		["🖥", "System Properties", func(): h._open_pc2_sysdm_window()],
		["🖥", "Control Panel", func(): h._open_coc4_2_control_panel_window(root)],
		["🌐", "Network Connections", func(): h._open_pc2_ncpa_window()],
		["⬛", "Command Prompt", func(): _open_cmd(2, root)],
		["⏻", "Shut Down", func(): _shut_down(2)],
	]


## The room's own hover text says a lab PC must be on first: here E is what turns it on.
# ------------------------------------------------------------------------------
# LAN cables: straight-through goes PC to switch, crossover goes PC to PC
# ------------------------------------------------------------------------------

## Does this PC have a working link? The wrong cable plugs in, but nothing passes through it.
func link_ok(pc: int) -> bool:
	if pc == 0:
		return main_ok()
	if _direct != "":
		return _direct == "crossover" and host._get_pc_power(1) and host._get_pc_power(2)
	return bool(host.get("connected_cable_pc%d" % pc)) and _link.get(pc, "") == "straight" and host.server_switch_power_on


func _open_cmd(pc: int, root: Control) -> void:
	host._open_cmd_terminal_overlay(root, "Command Prompt - PC_Main" if pc == 0 else "Command Prompt - PC_%d" % pc, "C:\\Windows\\system32>", func(line, output):
		_run_cmd(pc, line, output)
	)


func _run_cmd(pc: int, line: String, output: RichTextLabel) -> void:
	var text := String(line).strip_edges().to_lower()
	var own: String = errors.cmd_refusal(pc, text)
	if own == "":
		own = jobs.run_cmd(pc, text)      # nslookup, ping www.circuit.local, gpupdate
	if own != "":
		output.append_text("\n" + own)
	elif text.begins_with("ping"):
		output.append_text(_ping_reply(pc, text) if link_ok(pc) else NO_REPLY)
	elif text.begins_with("ipconfig"):
		var gateway := "\n   Default Gateway . . . . . . . . . : %s" % ROUTER_ADDRESS if pc == 0 else ""
		output.append_text("\nEthernet adapter Ethernet:\n\n   IPv4 Address. . . . . . . . . . . : %s\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0%s\n" % [MAIN_ADDRESS if pc == 0 else errors.address(pc), gateway] if link_ok(pc) else NO_CABLE)
	else:
		output.append_text("'%s' is not recognized as an internal or external command, operable program or batch file.\n" % line)


## The missions' own command handlers run their tasks, so Free Build answers for itself.
func _ping_reply(pc: int, text: String) -> String:
	var target := text.replace("ping", "").strip_edges()
	if target == "":
		target = ROUTER_ADDRESS if pc == 0 else errors.address(3 - pc)
	if pc == 0:
		if target != ROUTER_ADDRESS and target != MAIN_ADDRESS:
			return NO_REPLY      # the lab PCs are on the switch, not on the router
	elif target != errors.address(pc):
		if target != errors.address(3 - pc) or not errors.same_network():
			return NO_REPLY
		if not link_ok(3 - pc) or not host._get_pc_power(3 - pc):
			return TIMED_OUT % target
	return "\nPinging %s with 32 bytes of data:\n%sPing statistics: Sent = 4, Received = 4, Lost = 0 (0%% loss)\n" % [target, ("Reply from %s: bytes=32 time<1ms TTL=128\n" % target).repeat(4)]


## True when this press is dealt with here: taking a cable out, or joining the two PCs.
func lan_before(pc: int, side: String) -> bool:
	if not host.is_holding_lan_cable:
		return _unplug(pc)
	if main_half():
		host._show_free_toast("This cable's other end is in the %s: plug it into the %s first." % ["router" if _main_ends["router"] else "PC_Main", "PC_Main" if _main_ends["router"] else "router"], 3.5)
		return true
	if printer_half():
		host._show_free_toast("This cable's other end is in the %s: plug it into the %s first." % ["switch" if _printer_ends["switch"] else "printer", "printer" if _printer_ends["switch"] else "switch (printer port)"], 3.5)
		return true
	var first: int = host.active_cable_pair_index
	if side != "pc" or first == 0 or first == pc or not host.get("connected_pc%d_side" % first):
		return false
	host.set("connected_pc%d_side" % pc, true)
	host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [pc, pc], true)
	_direct = host.selected_lan_cable_type
	_draw_direct_cable()
	_cable_in_place(pc)
	return true


## Called after the base code plugged an end in.
func lan_after(pc: int) -> void:
	if bool(host.get("connected_cable_pc%d" % pc)) and not _link.has(pc):
		_link[pc] = host.selected_lan_cable_type
		_cable_in_place(pc)


func _cable_in_place(_pc: int) -> void:
	host.is_holding_lan_cable = false
	host.active_cable_pair_index = 0
	if host._held_lan_cable_mesh:
		host._held_lan_cable_mesh.visible = false
	var kind: String = host.selected_lan_cable_type
	host._free_inventory.cable_used()
	var right: bool = kind == "crossover" if _direct != "" else kind == "straight"
	if right:
		host._show_free_toast("Cable connected.", 2.5)
	elif _direct != "":
		host._show_free_toast("No link: PC to PC needs a crossover cable.", 4.0)
	else:
		host._show_free_toast("No link: PC to switch needs a straight-through cable.", 4.0)


func _unplug(pc: int) -> bool:
	var was: String = _link.get(pc, _direct)
	var plugged: bool = host.get("inserted_switch_pc%d" % pc) or host.get("connected_pc%d_side" % pc)
	if not plugged:
		return false
	var pcs := [1, 2] if _direct != "" else [pc]
	for n in pcs:
		host.set("inserted_switch_pc%d" % n, false)
		host.set("connected_pc%d_side" % n, false)
		host.set("connected_cable_pc%d" % n, false)
		host._set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC%d" % n, false)
		host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [n, n], false)
		var wire: Node = host.find_child("RJ45_TO_PC%d_Cable_Mesh" % n, true, false)
		if wire:
			wire.visible = false
		_link.erase(n)
	_direct = ""
	if _direct_tube:
		_direct_tube.queue_free()
		_direct_tube = null
	host.active_cable_pair_index = 0
	host._arm_action(&"Plug")
	if was != "":
		host._free_inventory.cable_back(was)
	host._show_free_toast("Cable taken out.", 2.5)
	return true


## Back from an activity: the cables in again as they were (lan_before / lan_after without the hand).
func restore_cables(link: Dictionary, direct: String) -> void:
	for pc in link:
		host.set("inserted_switch_pc%d" % pc, true)
		host.set("connected_pc%d_side" % pc, true)
		host.set("connected_cable_pc%d" % pc, true)
		host._set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC%d" % pc, true)
		host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [pc, pc], true)
		host._show_full_blue_cable("RJ45_TO_PC%d_Cable_Mesh" % pc)
		_link[pc] = link[pc]
	if direct != "":
		for pc in [1, 2]:
			host.set("connected_pc%d_side" % pc, true)
			host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [pc, pc], true)
		_direct = direct
		_draw_direct_cable()


## Reset PCs: every cable out, back to the bag when there is room.
func unplug_all() -> void:
	for pc in [1, 2]:
		_unplug(pc)
	if _main_ends["router"] or _main_ends["pc"]:
		_unplug_main()
	if _printer_ends["switch"] or _printer_ends["printer"]:
		_unplug_printer()


## A plain blue line between the two PCs: the room's cable models only run to the switch.
func _draw_direct_cable() -> void:
	var one: Node3D = host._find_node_recursive(host, "PC1_LAN_CABLE_INSERT")
	var two: Node3D = host._find_node_recursive(host, "PC2_LAN_CABLE_INSERT")
	if one == null or two == null:
		return
	var from := one.global_position
	var to := two.global_position
	var tube := CylinderMesh.new()
	tube.top_radius = 0.02
	tube.bottom_radius = 0.02
	tube.height = from.distance_to(to)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.35, 0.9)
	tube.material = mat
	_direct_tube = MeshInstance3D.new()
	_direct_tube.name = "FreeDirectCable"
	_direct_tube.mesh = tube
	host.add_child(_direct_tube)
	var along := (to - from).normalized()
	var side := along.cross(Vector3.FORWARD if absf(along.z) < 0.9 else Vector3.RIGHT).normalized()
	_direct_tube.global_transform = Transform3D(Basis(side, along, side.cross(along)), (from + to) * 0.5)


func _room_prompt() -> void:
	if host.is_holding_lan_cable:
		_cable_prompt()
		return
	if host.hovered_server_button in PORTS:
		var port_text := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		var pc := 1 if "PC1" in String(host.hovered_server_button) else 2
		if port_text and (host.get("inserted_switch_pc%d" % pc) or host.get("connected_pc%d_side" % pc)):
			port_text.text = "Press [E] to take out the LAN cable"
			port_text.modulate = Color(0.3, 0.9, 1.0)
		return
	if looked.begins_with("main_") or looked.begins_with("prn_"):
		_say_status("Press [E] to take out the LAN cable")
		return
	if not looked.begins_with("power") and looked != "cabinet":
		return
	if looked.begins_with("power") and errors.power_problem(int(looked.right(1))) != "":
		_say_status(errors.power_problem(int(looked.right(1))))
		return
	_say_status("Press [E] to open the parts cabinet" if looked == "cabinet" else "Press [E] to Power ON PC " + looked.right(1))


func _say_status(text: String) -> void:
	var status := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status:
		status.text = text
		status.modulate = Color(0.3, 0.9, 1.0)


## A LAN cable in the hand: the dialog box only says what that cable can do now.
func _cable_prompt() -> void:
	var port: String = host.hovered_server_button
	var kind := "straight-through" if host.selected_lan_cable_type == "straight" else "crossover"
	var on_port: bool = port in PORTS and not main_half() and not printer_half() and not (looked == "prn_switch" and _nearer_than_port())
	if on_port:
		var pc := 1 if "PC1" in port else 2
		var at_switch: bool = port.begins_with("LANCABLE")
		var full: bool = host.get("inserted_switch_pc%d" % pc) if at_switch else host.get("connected_pc%d_side" % pc)
		if full:
			_say_status("That port already has a cable.")
		elif at_switch:
			_say_status("Press [E] to plug the cable into the switch (PC %d port)" % pc)
		else:
			_say_status("Press [E] to plug the cable into PC %d" % pc)
		return
	for t in targets:
		if t[0] == looked:
			_say_status("Press [E] to " + String(t[3]).left(1).to_lower() + String(t[3]).substr(1))
			return
	if main_half():
		_say_status("Plug the other end into %s." % ("PC_Main" if _main_ends["router"] else "the router"))
	elif printer_half():
		_say_status("Plug the other end into %s." % ("the printer" if _printer_ends["switch"] else "the switch (printer port)"))
	elif host.active_cable_pair_index != 0:
		_say_status("Plug the other end into the switch or PC %d." % host.active_cable_pair_index)
	else:
		_say_status("Holding a %s cable: aim at a socket to plug it in." % kind)


## The crosshair is nearer to the printer's port than to the PC port it would otherwise pick.
func _nearer_than_port() -> bool:
	var own := _printer_socket("switch")
	var cam := host.player_camera as Camera3D
	if own == null or cam == null:
		return false
	if not host.hovered_server_button in PORTS:
		return true
	var path: String = {"LANCABLE_INSERT_TO_PC1": "SERVER_SWITCH/LANCABLE_INSERT_TO_PC1", "LANCABLE_INSERT_TO_PC2": "SERVER_SWITCH/LANCABLE_INSERT_TO_PC2",
		"PC1_LAN_CABLE_INSERT": "pc_1/LAN_CABLE_INSERT", "PC2_LAN_CABLE_INSERT": "pc_2/LAN_CABLE_INSERT"}[host.hovered_server_button]
	var port := host.get_node_or_null(path) as Node3D
	if port == null:
		return true
	var fwd := -cam.global_transform.basis.z.normalized()
	return fwd.angle_to(own.global_position - cam.global_position) < fwd.angle_to(port.global_position - cam.global_position)


# ------------------------------------------------------------------------------
# The network printer and the switch: a straight-through cable puts the printer on the network
# ------------------------------------------------------------------------------

func _printer_socket(end: String) -> Node3D:
	return host.get_node_or_null("pc_2/RJ45_TO_Printer" + ("/RJ45_TO_Printer_End" if end == "switch" else "")) as Node3D


func printer_half() -> bool:
	return _printer_ends["switch"] != _printer_ends["printer"]


func printer_ok() -> bool:
	return _printer_ends["switch"] and _printer_ends["printer"] and _printer_type == "straight" and host.server_switch_power_on


func _printer_press(end: String) -> void:
	host._arm_action(&"Plug")
	if not host.is_holding_lan_cable:
		_unplug_printer()
		return
	_printer_ends[end] = true
	Global.play_click()
	if _printer_ends["switch"] and _printer_ends["printer"]:
		_printer_type = host.selected_lan_cable_type
		host.is_holding_lan_cable = false
		if host._held_lan_cable_mesh:
			host._held_lan_cable_mesh.visible = false
		host._free_inventory.cable_used()
		_show_printer()
		if _printer_type == "straight":
			host._show_free_toast("Cable connected: the printer is on the switch.", 3.0)
		else:
			host._show_free_toast("No link: the printer needs a straight-through cable.", 4.0)
	else:
		_show_printer()
		host._show_free_toast("Now plug the other end into the %s." % ("printer" if end == "switch" else "switch (printer port)"), 3.0)
	aim()


func _unplug_printer() -> void:
	var was := _printer_type
	_printer_ends = {"switch": false, "printer": false}
	_printer_type = ""
	_show_printer()
	if was != "":
		host._free_inventory.cable_back(was)
	host._show_free_toast("Cable taken out.", 2.5)
	aim()


## Each plug where it is in, and the cable between them once both are.
func _show_printer() -> void:
	var port := _printer_socket("printer")
	if port:
		port.visible = _printer_ends["printer"] or _printer_ends["switch"]
		for c in port.get_children():
			if c is Node3D and c.name != &"RJ45_TO_Printer_End":
				(c as Node3D).visible = _printer_ends["printer"]
	var end_node := _printer_socket("switch")
	if end_node:
		end_node.visible = _printer_ends["switch"]
	var wire := host.get_node_or_null("ServerCables/Printer_LAN_Cable_Mesh") as Node3D
	if wire:
		wire.visible = _printer_ends["switch"] and _printer_ends["printer"]


## Back from an activity.
func restore_printer(ends: Dictionary, kind: String) -> void:
	_printer_ends = ends.duplicate()
	_printer_type = kind
	_show_printer()
	aim()


## The server windows bring a mission checklist along: Free Build has no checklist.
func step(delta: float) -> void:
	_hand_time = maxf(0.0, _hand_time - delta)
	jobs.printer.switch_plugged = printer_ok()       # what the print server can reach (COC 3.8's own checks)
	jobs.printer.printer_plugged = printer_ok()
	var key := str(host.is_holding_lan_cable, host.active_cable_pair_index, _main_ends, _printer_ends, jobs.printer.printer_on, jobs.printer.printed, jobs.printer.collected)
	if key != _aim_key:
		_aim_key = key
		aim()
	_room_prompt()
	_hold_each_frame()
	_paste_step(delta)
	errors.step()
	_forget_boots()
	for pc in [1, 2]:
		var screen := pc_root(pc)
		if screen:
			_fit_start_menu(screen)
			_welcome_name(screen, pc)
	for pc in [1, 2]:
		var root := pc_root(pc)
		var checklist := root.get_node_or_null("ChecklistOverlayPanel") as Control if root else null
		if checklist:
			checklist.visible = false


# ------------------------------------------------------------------------------
# PC_Main and the router: a straight-through cable gives PC_Main its network
# ------------------------------------------------------------------------------

func _main_socket(end: String) -> Node3D:
	return host.get_node_or_null(ROUTER + ("RJ45 SOCKET ROUTER" if end == "router" else "RJ45_TO_PC_Main_PC_Socket")) as Node3D


func main_ok() -> bool:
	return _main_ends["router"] and _main_ends["pc"] and _main_type == "straight"


## One end in, the other still in the hand.
func main_half() -> bool:
	return _main_ends["router"] != _main_ends["pc"]


func _main_press(end: String) -> void:
	host._arm_action(&"Plug")
	if not host.is_holding_lan_cable:
		_unplug_main()
		return
	_main_ends[end] = true
	Global.play_click()
	if _main_ends["router"] and _main_ends["pc"]:
		_main_type = host.selected_lan_cable_type
		host.is_holding_lan_cable = false
		if host._held_lan_cable_mesh:
			host._held_lan_cable_mesh.visible = false
		host._free_inventory.cable_used()
		_show_main()
		if main_ok():
			host._show_free_toast("Cable connected: PC_Main is on the router's network.", 3.0)
		else:
			host._show_free_toast("No link: PC to router needs a straight-through cable.", 4.0)
	else:
		_show_main()
		host._show_free_toast("Now plug the other end into the %s." % ("PC_Main" if end == "router" else "router"), 3.0)
	aim()


func _unplug_main() -> void:
	var was := _main_type
	_main_ends = {"router": false, "pc": false}
	_main_type = ""
	_show_main()
	if was != "":
		host._free_inventory.cable_back(was)
	host._show_free_toast("Cable taken out.", 2.5)
	aim()


## The cable models of COC 2: each end, then the whole run once both ends are in.
func _show_main() -> void:
	var router_end: bool = _main_ends["router"]
	var pc_end: bool = _main_ends["pc"]
	var both := router_end and pc_end
	var socket := host.get_node_or_null(ROUTER + "RJ45 SOCKET ROUTER") as Node3D
	if socket:
		socket.visible = router_end
	var start := host.get_node_or_null(ROUTER + "RJ45_TO_PC_Main") as Node3D
	if start:
		start.visible = router_end
		for c in start.get_children():
			if "visible" in c:
				c.visible = both or not String(c.name).begins_with("RJ45Cable_Start_To_PC_Main_Curve")
	var end_node := host.get_node_or_null(ROUTER + "RJ45_TO_PC_Main_PC_Socket") as Node3D
	if end_node:
		end_node.visible = pc_end
		for c in end_node.get_children():
			if "visible" in c:
				c.visible = pc_end
	var cables := host.get_node_or_null("ServerCables")
	if cables and both and cables.has_method("_update_cables"):
		cables.call("_update_cables", true)
	var wire := host.get_node_or_null("ServerCables/RJ45_TO_PC_Main_Cable_Mesh") as Node3D
	if wire:
		wire.visible = both
	Global.pc_ethernet_connected = main_ok()
	Global.is_network_wired = main_ok()


## Back from an activity.
func restore_main(ends: Dictionary, kind: String) -> void:
	_main_ends = ends.duplicate()
	_main_type = kind
	_show_main()
	aim()


# ------------------------------------------------------------------------------
# Thermal paste: hold Use with the syringe at the PC, as in COC 1.1
# ------------------------------------------------------------------------------

func _paste_step(delta: float) -> void:
	var sm = host.get_state_manager()
	if paste_on and sm and not sm.is_part_installed("CPU"):
		set_paste(false)      # the old paste comes off with the CPU
	if _in_fist_id != "Thermal_Paste" or host._free_inventory.is_open() or monitor_open():
		_paste_time = 0.0
		return
	var pressing := Input.is_action_pressed(&"use_tool") or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if not pressing:
		_paste_time = 0.0
		_paste_said = false
		return
	var spot := host.get_node_or_null("AssemblyArea/Thermal_Paste") as Node3D
	var why := ""
	if spot == null or (host.player_camera as Camera3D).global_position.distance_to(spot.global_position) > 4.0 and not host.is_assembly_mode:
		why = "Get close to the PC to put thermal paste on the CPU."
	elif sm and not sm.is_part_installed("CPU"):
		why = "Install the CPU first, then put thermal paste on it."
	elif sm and sm.is_part_installed("CPUCooler"):
		why = "Take the CPU cooler off first."
	elif paste_on:
		why = "There is thermal paste on the CPU already."
	if why != "":
		if not _paste_said:
			_paste_said = true
			host._show_free_toast(why, 3.0)
		return
	if _paste_time == 0.0:
		host._arm_action(&"Use")
	_paste_time += delta
	host._show_free_toast("Applying thermal paste… %d%%" % int(minf(_paste_time / PASTE_SECONDS, 1.0) * 100.0), 0.6)
	if _paste_time >= PASTE_SECONDS:
		_paste_time = 0.0
		_paste_said = true
		set_paste(true)
		GameAudio.play("place", -8.0)
		host._show_free_toast("Thermal paste applied. Now fit the CPU cooler.", 3.0)


## The white paste on the CPU, at AssemblyArea/Thermal_Paste like COC 1.1's.
func set_paste(on: bool) -> void:
	paste_on = on
	if _paste_blob == null and on:
		_paste_blob = MeshInstance3D.new()
		_paste_blob.name = "FreePasteBlob"
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.05
		mesh.bottom_radius = 0.058
		mesh.height = 0.014
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.93, 0.93, 0.91)
		mat.roughness = 0.4
		mesh.material = mat
		_paste_blob.mesh = mesh
		add_child(_paste_blob)
		var spot := host.get_node_or_null("AssemblyArea/Thermal_Paste") as Node3D
		if spot:
			_paste_blob.global_position = spot.global_position
		_paste_blob.rotation = Vector3(0, 0, PI * 0.5)
	if _paste_blob:
		_paste_blob.visible = on


# ------------------------------------------------------------------------------
# Free Build's long Start menus, and the account on each PC's welcome screen
# ------------------------------------------------------------------------------

## Free Build has every app, more than fit above the taskbar: the list scrolls.
func _fit_start_menu(screen: Control) -> void:
	var menu := screen.get_node_or_null("COC2_StartMenu") as PanelContainer
	if menu == null or menu.is_queued_for_deletion() or menu.has_meta("fitted"):
		return
	menu.set_meta("fitted", true)
	var list := menu.get_child(0) as VBoxContainer
	if list == null:
		return
	var room := screen.size.y * 0.925 - 8.0
	if list.get_combined_minimum_size().y <= room:
		return
	menu.remove_child(list)
	var scroll := ScrollContainer.new()
	scroll.name = "StartScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size = Vector2(300, room)
	menu.add_child(scroll)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	menu.offset_top = -room
	menu.reset_size()


## The boot screens of COC 4 greet circuit\student1: here each PC greets its own account.
func _welcome_name(screen: Control, pc: int) -> void:
	var boot := screen.get_node_or_null("BootScreen")
	var box := boot.get_node_or_null("WelcomeBox") if boot else null
	if box == null or box.has_meta("named"):
		return
	box.set_meta("named", true)
	var who := box.get_child(0) as Label
	if who:
		who.text = "student1" if pc == 2 else ("User" if _main_open else "Administrator")
