# Scripts/coc3/Coc38Printer.gd
# COC 3.8 only (quest 38): printer server. In the room connect the printer to the switch and turn it on;
# on PC 1 install Print and Document Services, add the printer and share it; on PC 2 connect to the share
# and print; collect the page at the printer. COC_BaseScript creates this node in _apply_coc3_props.
extends "res://Scripts/coc3/Coc3Stage.gd"

const LAN_MODEL := "res://assets/RJ45 Assets/RJ45-Crimpt.glb"
const PRINTER_IP := "192.168.2.20"
const SHARE := "CircuitPrinter"
const PATH := "\\\\PC_1\\CircuitPrinter"
const ROWS := [
	"Room: plug the LAN cable into the server switch, then into the printer",
	"Room: Press the printer's power button",
	"PC 1: Server Manager > Add roles: Print and Document Services",
	"PC 1: Tools > Print Management > Add Printer: IP 192.168.2.20, share name CircuitPrinter",
	"PC 2: Start > Printers > Connect: \\\\PC_1\\CircuitPrinter",
	"PC 2: Printers > CircuitPrinter > Print Test Page",
	"Room: Collect the page at the printer",
]

var switch_plugged := false
var printer_plugged := false
var printer_on := false
var role_done := false
var added := false
var connected := false
var printed := false
var collected := false

var _lan: Node3D = null
var _page: Node3D = null
var _tether: MeshInstance3D = null     # the blue cable from the switch to the hand


func setup(h: Node) -> void:
	setup_stage(h, "COC 3.8", ROWS)
	refresh_tracker()
	_hold_cable.call_deferred()
	aim()


func _hold_cable() -> void:
	_lan = Node3D.new()
	_lan.name = "lan_cable"
	var scene := load(LAN_MODEL) as PackedScene
	if scene:
		_lan.add_child(scene.instantiate())
	add_child(_lan)
	hold_in_hand(_lan)


func step(_delta: float) -> void:
	if _tether == null:
		return
	_tether.visible = not monitor_open()
	if not _tether.visible or _lan == null or not is_instance_valid(_lan):
		return
	var from := _node("RJ45_TO_Printer").global_position
	var to := _lan.global_position
	var points: Array[Vector3] = []
	for i in 13:
		var t := i / 12.0
		points.append(from.lerp(to, t) + Vector3(0, -0.5 * sin(t * PI), 0))
	host._build_dynamic_intermediate_cable_mesh(_tether, points)


func _start_tether() -> void:
	_tether = MeshInstance3D.new()
	_tether.name = "COC38_CableToHand"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.4, 0.95)
	mat.roughness = 0.3
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_tether.material_override = mat
	_tether.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_tether)


func holding() -> bool:
	var carrying := (_lan != null and is_instance_valid(_lan)) or collected
	return carrying and not monitor_open()


func row_done(i: int) -> bool:
	return [switch_plugged and printer_plugged, printer_on, role_done, added, connected, printed, collected][i]


func next_pc() -> int:
	return 2 if added else 1


func idle_text() -> String:
	if not switch_plugged:
		return "Next: plug the LAN cable into the server switch."
	if not printer_plugged:
		return "Next: plug the other end into the printer."
	if not printer_on:
		return "Next: turn on the printer."
	if not added:
		return "Next: go to PC 1 and set up the printer."
	if not printed:
		return "Next: go to PC 2, connect to the printer and print a test page."
	return "Test page collected." if collected else "Next: collect the test page at the printer."


func _node(node_name: String) -> Node3D:
	return host.find_child(node_name, true, false) as Node3D


func extra_targets() -> Array:
	if not switch_plugged:
		return [["switch", _node("RJ45_TO_Printer").global_position, 1.2, "Plug the cable into the switch"]]
	if not printer_plugged:
		return [["printer_lan", _node("RJ45_TO_Printer2").global_position, 1.2, "Plug the cable into the printer"]]
	if not printer_on:
		return [["printer_power", _node("Printer_Power_Button").global_position, 1.1, "Turn on the printer"]]
	if printed and not collected:
		return [["page", _node("Printer_Paper_Out").global_position, 1.2, "Collect the test page"]]
	return []


func flash_target() -> Node3D:
	if not switch_plugged:
		return _node("SERVER_SWITCH")
	if not printer_on or (printed and not collected):
		return _node("NetworkPrinter")
	return null if collected else super.flash_target()


func room_action(id: String) -> void:
	match id:
		"switch":
			switch_plugged = true
			host._arm_action(&"Insert")
			GameAudio.play("place", -8.0)
			host.coc3_show_printer_lan(false)
			_start_tether()
		"printer_lan":
			printer_plugged = true
			host._arm_action(&"Insert")
			GameAudio.play("place", -8.0)
			host.coc3_show_printer_lan(true)
			if _lan:
				_lan.queue_free()
				_lan = null
			if _tether:
				_tether.queue_free()
				_tether = null
		"printer_power":
			printer_on = true
			GameAudio.play("place", -8.0)
			host.coc3_printer_light()
		"page":
			collected = true
			host._arm_action(&"Pickup")
			GameAudio.play("place", -8.0)
			_page.name = "test_page"
			_read_page()
	_job_progress()


func role_row() -> int:
	return 2


func new_role() -> Array:
	return ["Print and Document Services", "A print server lets every computer share one printer and keeps its queue in one place."]


func installed_roles() -> Array:
	return ["Web Server (IIS)", "File Server"]


func on_role_installed() -> void:
	role_done = true
	_job_progress()


func tool_entries() -> Array:
	return [["ToolsPrint", "🖨 Print Management", open_print]]


func tool_visible(_id: String) -> bool:
	return role_done


func _job_progress() -> void:
	progress()
	finish_when_done(38, "COC 3.8 COMPLETED!", "Task: Printer Server\nStatus: SUCCESS!\n\nConnected the network printer, installed the print server role, shared the printer, and printed a test page from PC 2.")


# ------------------------------------------------------------------------------
# PC 1
# ------------------------------------------------------------------------------

func open_print() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC38_Print", "Print Management", Vector2(620, 380))
	body.add_child(UI.label("Print Servers  >  PC_1  >  Printers", 13))
	_fill_printers(form_list(body, "PrinterList"))
	form_button(body, "Add Printer", "AddPrinter").pressed.connect(_open_add_printer)


func _fill_printers(list: VBoxContainer) -> void:
	clear(list)
	if added:
		list.add_child(UI.label("🖨 %s     %s     Ready, Shared" % [SHARE, PRINTER_IP], 13))
	else:
		list.add_child(UI.label("No printers on this server yet.", 12, UI.DIM))


func _open_add_printer() -> void:
	if too_early(3):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC38_AddPrinter", "Add Printer", Vector2(440, 300))
	var ip := form_field(body, "Printer IP address:", "PrinterIP")
	var share := form_field(body, "Share name:", "PrinterShare")
	var note := form_note(body)
	form_button(body, "Finish", "PrinterOK").pressed.connect(func():
		if ip.text.strip_edges() != PRINTER_IP:
			note.text = "The label on the printer says 192.168.2.20."
		elif not (switch_plugged and printer_plugged and printer_on):
			note.text = "No printer answers at that address. Check its cable and power in the room."
		elif share.text.strip_edges().to_lower() != SHARE.to_lower():
			note.text = "The job shares it as CircuitPrinter."
		else:
			added = true
			UI.success(screen.get_node("COC38_AddPrinter"), "The printer was added and shared as CircuitPrinter.")
			var list := screen.find_child("PrinterList", true, false) as VBoxContainer
			if list:
				_fill_printers(list)
			_job_progress()
	)


# ------------------------------------------------------------------------------
# PC 2
# ------------------------------------------------------------------------------

func pc2_entries() -> Array:
	return [["🖨", "Printers", func(): open_printers()], ["⬛", "Command Prompt", func(): open_cmd()]]


func open_printers() -> void:
	if too_early(4):
		return
	var screen := pc_root(2)
	var body := form(screen, "COC38_Printers", "Printers", Vector2(520, 340))
	var field := form_field(body, "Connect to a shared printer:", "SharePath")
	var note := form_note(body)
	var list := form_list(body, "ClientPrinters")
	form_button(body, "Connect", "ShareConnect").pressed.connect(func():
		var path := field.text.strip_edges().to_lower().replace("/", "\\")
		if path != PATH.to_lower():
			note.text = "Type the share like this: \\\\PC_1\\CircuitPrinter"
		elif not added:
			note.text = "Windows cannot connect to the printer. Check the share on the server."
		else:
			note.text = ""
			connected = true
			_fill_client(list)
			_job_progress()
	)
	if connected:
		_fill_client(list)


func _fill_client(list: VBoxContainer) -> void:
	clear(list)
	list.add_child(UI.label("🖨 %s on PC_1" % SHARE, 13))
	var test := UI.flat_button(" Print Test Page ", Color.WHITE, UI.ACCENT, 13)
	test.name = "PrintTest"
	test.pressed.connect(func():
		if printed:
			return
		printed = true
		_spawn_page()
		host._show_free_toast("Test page sent. Collect it at the printer.", 3.5, pc_root(2))
		_job_progress()
	)
	list.add_child(test)


## The page lies face up in the fist, tilted toward the player, the way a sheet is really held.
func _read_page() -> void:
	var arms = host.get("_arms_node")
	if arms == null or arms.right_socket == null:
		return
	hold_in_hand(_page)
	var sway := arms.get_node("Sway") as Node3D
	var fist: Vector3 = sway.global_transform.affine_inverse() * (arms.right_socket as Node3D).global_position
	_page.reparent(sway, false)
	var size: float = 0.32 * float(arms.get("view_scale"))
	_page.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(62.0)).scaled(Vector3.ONE * size), fist + Vector3(-0.03, 0.07, -0.08))


func _spawn_page() -> void:
	var spot := _node("Printer_Paper_Out")
	_page = Node3D.new()
	var paper := MeshInstance3D.new()
	var sheet := BoxMesh.new()
	sheet.size = Vector3(0.42, 0.01, 0.6)
	paper.mesh = sheet
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	paper.material_override = mat
	_page.add_child(paper)
	var line := Label3D.new()
	line.text = "TEST PAGE"
	line.font_size = 40
	line.pixel_size = 0.0016
	line.modulate = Color(0.1, 0.1, 0.12)
	line.outline_size = 0
	line.rotation.x = -PI * 0.5
	line.position = Vector3(0, 0.008, 0)
	line.no_depth_test = true
	line.render_priority = 100
	_page.add_child(line)
	add_child(_page)
	_page.global_position = spot.global_position
	_page.global_rotation = spot.global_rotation
	_page.scale = Vector3(0.2, 1, 0.2)
	create_tween().tween_property(_page, "scale", Vector3.ONE, 1.6)
