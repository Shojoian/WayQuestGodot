@tool
class_name ServerCables
extends Node3D

@export var rebuild_cables: bool = false:
	set(_val):
		_force_rebuild = true
		_cable_hashes.clear()
		_init_shared_material()
		generate_cables()
		_force_rebuild = false

@export var enable_in_editor: bool = false
@export_range(0.05, 1.0, 0.05) var editor_update_interval: float = 0.1

@export_group("Cable Thicknesses")
@export var cable_radius: float = 0.008:
	set(val):
		cable_radius = val
		_init_shared_material()
		generate_cables()
@export var plug1_2_ups_main_radius: float = 0.008:
	set(val):
		plug1_2_ups_main_radius = val
		generate_cables()
@export var router_cable_radius: float = 0.004:
	set(val):
		router_cable_radius = val
		generate_cables()
@export var cable_color: Color = Color(0.05, 0.05, 0.05, 1.0)
@export var radial_segments: int = 12
@export var points_per_segment: int = 20

var mesh_set_cable1: MeshInstance3D = null
var mesh_set_cable2: MeshInstance3D = null
var mesh_maleplug_cable: MeshInstance3D = null
var mesh_maleplug2_cable: MeshInstance3D = null
var mesh_plug_cable: MeshInstance3D = null
var mesh_maleplug3_cable: MeshInstance3D = null
var mesh_maleplug4_cable: MeshInstance3D = null
var mesh_ups2_cable: MeshInstance3D = null
var mesh_ups1_cable: MeshInstance3D = null
var mesh_server_cable: MeshInstance3D = null
var mesh_serverswitch_cable: MeshInstance3D = null
var mesh_plug1_ups1_cable: MeshInstance3D = null
var mesh_plug2_ups1_cable: MeshInstance3D = null
var mesh_plug1_ups2_cable: MeshInstance3D = null
var mesh_plug2_ups2_cable: MeshInstance3D = null
var mesh_plug1_ups3_cable: MeshInstance3D = null
var mesh_plug2_ups3_cable: MeshInstance3D = null
var mesh_plug1_ups4_cable: MeshInstance3D = null
var mesh_plug2_ups4_cable: MeshInstance3D = null
var mesh_ups3_cable: MeshInstance3D = null
var mesh_ups4_cable: MeshInstance3D = null
var mesh_plug1_ups5_cable: MeshInstance3D = null
var mesh_plug2_ups5_cable: MeshInstance3D = null
var mesh_plug1_ups6_cable: MeshInstance3D = null
var mesh_plug2_ups6_cable: MeshInstance3D = null
var mesh_ups5_cable: MeshInstance3D = null
var mesh_ups6_cable: MeshInstance3D = null
var mesh_plug1_ups7_cable: MeshInstance3D = null
var mesh_plug2_ups7_cable: MeshInstance3D = null
var mesh_plug1_ups8_cable: MeshInstance3D = null
var mesh_plug2_ups8_cable: MeshInstance3D = null
var mesh_ups7_cable: MeshInstance3D = null
var mesh_ups8_cable: MeshInstance3D = null
var mesh_rj45_pc1_cable: MeshInstance3D = null
var mesh_rj45_pc2_cable: MeshInstance3D = null
var mesh_cable_start_to_router: MeshInstance3D = null
var mesh_cable_start_to_ups_main: MeshInstance3D = null
var mesh_plug1_ups_main_cable: MeshInstance3D = null
var mesh_plug2_ups_main_cable: MeshInstance3D = null
var mesh_rj45_to_pc_main_cable: MeshInstance3D = null

var _cached_nodes: Dictionary = {}
var _cable_hashes: Dictionary = {}
var _shared_material: StandardMaterial3D = null
var _blue_material: StandardMaterial3D = null
var _last_points_hash: int = 0
var _tracked_control_points: Array[Node3D] = []
var _update_timer: float = 0.0
var _force_rebuild: bool = false

func _ready() -> void:
	_init_shared_material()
	generate_cables()

func _init_shared_material() -> void:
	if not _shared_material:
		_shared_material = StandardMaterial3D.new()
		_shared_material.albedo_color = cable_color
		_shared_material.roughness = 0.35
		_shared_material.metallic = 0.10
		_shared_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	if not _blue_material:
		_blue_material = StandardMaterial3D.new()
		_blue_material.albedo_color = Color(0.0, 0.4, 0.95, 1.0) # Bright Blue for Network RJ45 Cables
		_blue_material.roughness = 0.30
		_blue_material.metallic = 0.10
		_blue_material.cull_mode = BaseMaterial3D.CULL_DISABLED

func _process(_delta: float) -> void:
	# Disabled in editor mode to eliminate real-time mesh recalculation lag when moving nodes.
	# Cables regenerate when scene runs or when 'rebuild_cables' is clicked in the Inspector.
	pass

func _fast_hash() -> int:
	var h: int = 0
	for n in _tracked_control_points:
		if not is_instance_valid(n):
			# A tracked node was deleted/moved in tree — force full rebuild
			_tracked_control_points.clear()
			return _last_points_hash + 1
		var p = n.global_position
		h = h ^ (int(p.x * 1000) * 73856093) ^ (int(p.y * 1000) * 19349663) ^ (int(p.z * 1000) * 83492791)
	return h

func _collect_control_node3ds(start: Node, out_list: Array[Node3D]) -> void:
	if not start:
		return
	if start is Node3D and not start is MeshInstance3D:
		out_list.append(start)
	for c in start.get_children():
		_collect_control_node3ds(c, out_list)

func generate_cables() -> void:
	_cached_nodes.clear()
	_tracked_control_points.clear()
	var container = get_parent() if get_parent() else self
	
	# --- 1. Set Cable 1 ---
	var set1_names = ["Cable1_Start", "Cable1_Curve", "Cable1_End"]
	var points_set1 = _get_control_point_positions(container, set1_names)
	if points_set1.size() >= 2:
		mesh_set_cable1 = _update_or_create_mesh_instance(mesh_set_cable1, "Cable1_Mesh")
		_build_cable_mesh(mesh_set_cable1, points_set1)
	
	# --- 2. Set Cable 2 ---
	var set2_names = ["Cable2_Start", "Cable2_StartCurve", "Cable2_EndCurve", "Cable2_End"]
	var points_set2 = _get_control_point_positions(container, set2_names)
	if points_set2.size() >= 2:
		mesh_set_cable2 = _update_or_create_mesh_instance(mesh_set_cable2, "Cable2_Mesh")
		_build_cable_mesh(mesh_set_cable2, points_set2)
	
	# --- 3. MalePlug Cable ---
	var male_plug = _find_anywhere(container, "MALE_PLUG")
	if male_plug:
		var plug1_names = [
			"Cable_Start",
			"Cable_StartCurve",
			"Cable_StartCurve2",
			"Cable_StartCurve3",
			"Cable_StartCurve4",
			"Cable_End"
		]
		var points_plug1 = _get_control_point_positions(male_plug, plug1_names)
		if points_plug1.size() < 2:
			points_plug1 = _get_all_child_control_points(male_plug)
		if points_plug1.size() >= 2:
			mesh_maleplug_cable = _update_or_create_mesh_instance(mesh_maleplug_cable, "MalePlug_Cable_Mesh")
			_build_cable_mesh(mesh_maleplug_cable, points_plug1)
	
	# --- 4. MalePlug2 Cable ---
	var male_plug2 = _find_anywhere(container, "MALE_PLUG2")
	if male_plug2:
		var plug2_names = [
			"Cable_Start",
			"Cable_StartCurve",
			"Cable_StartCurve2",
			"Cable_StartCurve3",
			"Cable_StartCurve4",
			"Cable_StartCurve5",
			"Cable_End"
		]
		var points_plug2 = _get_control_point_positions(male_plug2, plug2_names)
		if points_plug2.size() < 2:
			points_plug2 = _get_all_child_control_points(male_plug2)
		if points_plug2.size() >= 2:
			mesh_maleplug2_cable = _update_or_create_mesh_instance(mesh_maleplug2_cable, "MalePlug2_Cable_Mesh")
			_build_cable_mesh(mesh_maleplug2_cable, points_plug2)

	# --- 5. PLUG Cable ---
	var plug_node = _find_anywhere(container, "PLUG")
	if plug_node:
		var plug_names = [
			"PLUG_CABLE_START",
			"PLUG_CABLE_STARTCURVE",
			"PLUG_CABLE_STARTCURVE2",
			"PLUG_CABLE_EndCurve",
			"PLUG_CABLE_End"
		]
		var points_plug = _get_control_point_positions(plug_node, plug_names)
		if points_plug.size() < 2:
			points_plug = _get_all_child_control_points(plug_node)
		if points_plug.size() >= 2:
			mesh_plug_cable = _update_or_create_mesh_instance(mesh_plug_cable, "Plug_Cable_Mesh")
			_build_cable_mesh(mesh_plug_cable, points_plug)

	# --- 6. MalePlug3 Cable ---
	var male_plug3 = _find_anywhere(container, "MALE_PLUG3")
	if male_plug3:
		var plug3_names = [
			"PLUG3_START",
			"PLUG3_START2",
			"PLUG3_START_CURVE",
			"PLUG3_START_CURVE2",
			"PLUG3_START_CURVE3",
			"PLUG3_START_CURVE4",
			"PLUG3_START_CURVE5",
			"PLUG3_END"
		]
		var points_plug3 = _get_control_point_positions(male_plug3, plug3_names)
		if points_plug3.size() < 2:
			points_plug3 = _get_all_child_control_points(male_plug3)
		if points_plug3.size() >= 2:
			mesh_maleplug3_cable = _update_or_create_mesh_instance(mesh_maleplug3_cable, "MalePlug3_Cable_Mesh")
			_build_cable_mesh(mesh_maleplug3_cable, points_plug3)

	# --- 7. MalePlug4 Cable ---
	var male_plug4 = _find_anywhere(container, "MALE_PLUG4")
	if male_plug4:
		var plug4_names = [
			"PLUG4_START",
			"PLUG4_START_CURVE",
			"PLUG4_START_CURVE2",
			"PLUG4_START_CURVE3",
			"PLUG4_START_CURVE4",
			"PLUG4_START_CURVE5",
			"PLUG4_START_CURVE6",
			"PLUG4_START_CURVE7",
			"PLUG4_START_CURVE8",
			"PLUG4_END"
		]
		var points_plug4 = _get_control_point_positions(male_plug4, plug4_names)
		if points_plug4.size() < 2:
			points_plug4 = _get_all_child_control_points(male_plug4)
		if points_plug4.size() >= 2:
			mesh_maleplug4_cable = _update_or_create_mesh_instance(mesh_maleplug4_cable, "MalePlug4_Cable_Mesh")
			_build_cable_mesh(mesh_maleplug4_cable, points_plug4)

	# --- 8. UPS2 Cable (Legacy Extension) ---
	var ups2_names = [
		"CABLE_START_UPS2",
		"CABLE_START_UPS2_CURVE",
		"CABLE_START_UPS2_CURVE2",
		"CABLE_START_UPS2_CURVE3",
		"CABLE_END_UPS2"
	]
	var points_ups2 = _get_control_point_positions(container, ups2_names)
	if points_ups2.size() < 2:
		var extension_node = _find_anywhere(container, "Extension")
		if extension_node:
			points_ups2 = _get_control_point_positions(extension_node, ups2_names)
	if points_ups2.size() >= 2:
		mesh_ups2_cable = _update_or_create_mesh_instance(mesh_ups2_cable, "UPS2_Cable_Mesh")
		_build_cable_mesh(mesh_ups2_cable, points_ups2)

	# --- 9. UPS1 Cable (Legacy Extension) ---
	var ups1_names = [
		"CABLE_START_UPS1",
		"CABLE_START_UPS1_CURVE",
		"CABLE_START_UPS1_CURVE2",
		"CABLE_START_UPS1_CURVE3",
		"CABLE_START_UPS1_CURVE4",
		"CABLE_END_UPS1"
	]
	var points_ups1 = _get_control_point_positions(container, ups1_names)
	if points_ups1.size() < 2:
		var extension_node = _find_anywhere(container, "Extension")
		if extension_node:
			points_ups1 = _get_control_point_positions(extension_node, ups1_names)
	if points_ups1.size() >= 2:
		mesh_ups1_cable = _update_or_create_mesh_instance(mesh_ups1_cable, "UPS1_Cable_Mesh")
		_build_cable_mesh(mesh_ups1_cable, points_ups1)

	# --- 10. Server Switch Cable ---
	var serverswitch_names = [
		"CABLE_START_SERVERSWITCH",
		"CABLE_START_SERVERSWITCH_CURVE",
		"CABLE_START_SERVERSWITCH_CURVE2",
		"CABLE_START_SERVERSWITCH_CURVE3",
		"CABLE_END_SERVERSWITCH"
	]
	var points_serverswitch = _get_control_point_positions(container, serverswitch_names)
	if points_serverswitch.size() < 2:
		var extension_node = _find_anywhere(container, "Extension")
		if extension_node:
			points_serverswitch = _get_control_point_positions(extension_node, serverswitch_names)
	if points_serverswitch.size() >= 2:
		mesh_serverswitch_cable = _update_or_create_mesh_instance(mesh_serverswitch_cable, "ServerSwitch_Cable_Mesh")
		_build_cable_mesh(mesh_serverswitch_cable, points_serverswitch)

	# --- 11. PLUG1_UPS1 Cable ---
	var plug1_ups1_node = _find_anywhere(container, "PLUG1_UPS1")
	if plug1_ups1_node:
		var plug1_ups1_names = [
			"CABLE_PLUG1_UPS1_START",
			"CABLE_PLUG1_UPS1_STARTCURVE",
			"CABLE_PLUG1_UPS1_STARTCURVE2",
			"CABLE_PLUG1_UPS1_STARTCURVE3",
			"CABLE_PLUG1_UPS1_STARTCURVE4",
			"CABLE_PLUG1_UPS1_STARTCURVE5",
			"CABLE_PLUG1_UPS1_STARTCURVE6",
			"CABLE_PLUG1_UPS1_STARTCURVE7",
			"CABLE_PLUG1_UPS1_END"
		]
		var points_p1_ups1 = _get_control_point_positions(plug1_ups1_node, plug1_ups1_names)
		if points_p1_ups1.size() < 2:
			points_p1_ups1 = _get_all_child_control_points(plug1_ups1_node)
		if points_p1_ups1.size() >= 2:
			mesh_plug1_ups1_cable = _update_or_create_mesh_instance(mesh_plug1_ups1_cable, "PLUG1_UPS1_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups1_cable, points_p1_ups1)

	# --- 12. PLUG2_UPS1 Cable ---
	var plug2_ups1_node = _find_anywhere(container, "PLUG2_UPS1")
	if plug2_ups1_node:
		var plug2_ups1_names = [
			"CABLE_PLUG2_UPS1_START",
			"CABLE_PLUG2_UPS1_STARTCURVE",
			"CABLE_PLUG2_UPS1_STARTCURVE2",
			"CABLE_PLUG2_UPS1_STARTCURVE3",
			"CABLE_PLUG2_UPS1_STARTCURVE4",
			"CABLE_PLUG2_UPS1_END"
		]
		var points_p2_ups1 = _get_control_point_positions(plug2_ups1_node, plug2_ups1_names)
		if points_p2_ups1.size() < 2:
			points_p2_ups1 = _get_all_child_control_points(plug2_ups1_node)
		if points_p2_ups1.size() >= 2:
			mesh_plug2_ups1_cable = _update_or_create_mesh_instance(mesh_plug2_ups1_cable, "PLUG2_UPS1_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups1_cable, points_p2_ups1)

	# --- 13. PLUG1_UPS2 Cable ---
	var plug1_ups2_node = _find_anywhere(container, "PLUG1_UPS2")
	if plug1_ups2_node:
		var plug1_ups2_names = [
			"CABLE_PLUG1_UPS2_START",
			"CABLE_PLUG1_UPS2_STARTCURVE",
			"CABLE_PLUG1_UPS2_STARTCURVE2",
			"CABLE_PLUG1_UPS2_STARTCURVE3",
			"CABLE_PLUG1_UPS2_STARTCURVE4",
			"CABLE_PLUG1_UPS2_STARTCURVE5",
			"CABLE_PLUG1_UPS2_END",
			"CABLE_PLUG_UPS2_END"
		]
		var points_p1_ups2 = _get_control_point_positions(plug1_ups2_node, plug1_ups2_names)
		if points_p1_ups2.size() < 2:
			points_p1_ups2 = _get_all_child_control_points(plug1_ups2_node)
		if points_p1_ups2.size() >= 2:
			mesh_plug1_ups2_cable = _update_or_create_mesh_instance(mesh_plug1_ups2_cable, "PLUG1_UPS2_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups2_cable, points_p1_ups2)

	# --- 14. PLUG2_UPS2 Cable ---
	var plug2_ups2_node = _find_anywhere(container, "PLUG2_UPS2")
	if plug2_ups2_node:
		var plug2_ups2_names = [
			"CABLE_PLUG2_UPS2_START",
			"CABLE_PLUG2_UPS2_STARTCURVE",
			"CABLE_PLUG2_UPS2_STARTCURVE2",
			"CABLE_PLUG2_UPS2_STARTCURVE3",
			"CABLE_PLUG2_UPS2_STARTCURVE4",
			"CABLE_PLUG2_UPS2_STARTCURVE5",
			"CABLE_PLUG2_UPS2_STARTCURVE6",
			"CABLE_PLUG2_UPS2_END"
		]
		var points_p2_ups2 = _get_control_point_positions(plug2_ups2_node, plug2_ups2_names)
		if points_p2_ups2.size() < 2:
			points_p2_ups2 = _get_all_child_control_points(plug2_ups2_node)
		if points_p2_ups2.size() >= 2:
			mesh_plug2_ups2_cable = _update_or_create_mesh_instance(mesh_plug2_ups2_cable, "PLUG2_UPS2_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups2_cable, points_p2_ups2)

	# --- 13. Server Cable (fallback if CABLE_START_SERVER exists) ---
	var server_names = [
		"CABLE_START_SERVER",
		"CABLE_START_SERVER_CURVE",
		"CABLE_START_SERVER_CURVE2",
		"CABLE_START_SERVER_CURVE3",
		"CABLE_END_SERVER"
	]
	var points_server = _get_control_point_positions(container, server_names)
	if points_server.size() < 2:
		var extension_node = _find_anywhere(container, "Extension")
		if extension_node:
			points_server = _get_control_point_positions(extension_node, server_names)
	if points_server.size() >= 2:
		mesh_server_cable = _update_or_create_mesh_instance(mesh_server_cable, "Server_Cable_Mesh")
		_build_cable_mesh(mesh_server_cable, points_server)

	# --- 14. RJ45_TO_PC1 (Blue Cable) ---
	var rj45_pc1_node = _find_node_with_children(container, "RJ45_TO_PC1", "CABLE_START_RJ45TOPC1")
	if rj45_pc1_node:
		var pc1_names = [
			"CABLE_START_RJ45TOPC1",
			"CABLE_START_RJ45TOPC1_CURVE",
			"CABLE_START_RJ45TOPC1_CURVE2",
			"CABLE_START_RJ45TOPC1_CURVE3",
			"CABLE_START_RJ45TOPC1_CURVE4",
			"CABLE_START_RJ45TOPC1_CURVE5",
			"CABLE_START_RJ45TOPC1_CURVE6"
		]
		var points_pc1 = _get_control_point_positions(rj45_pc1_node, pc1_names)
		if points_pc1.size() < 2:
			points_pc1 = _get_all_child_control_points(rj45_pc1_node)
		if points_pc1.size() >= 2:
			mesh_rj45_pc1_cable = _update_or_create_mesh_instance(mesh_rj45_pc1_cable, "RJ45_TO_PC1_Cable_Mesh")
			_build_cable_mesh(mesh_rj45_pc1_cable, points_pc1, _blue_material)

	# --- 15. RJ45_TO_PC2 (Blue Cable) ---
	var rj45_pc2_node = _find_node_with_children(container, "RJ45_TO_PC2", "CABLE_START_RJ45TOPC2")
	if rj45_pc2_node:
		var pc2_names = [
			"CABLE_START_RJ45TOPC2",
			"CABLE_START_RJ45TOPC2_CURVE",
			"CABLE_START_RJ45TOPC2_CURVE2",
			"CABLE_START_RJ45TOPC2_CURVE3",
			"CABLE_START_RJ45TOPC2_CURVE4",
			"CABLE_START_RJ45TOPC2_CURVE5",
			"CABLE_START_RJ45TOPC2_CURVE6"
		]
		var points_pc2 = _get_control_point_positions(rj45_pc2_node, pc2_names)
		if points_pc2.size() < 2:
			points_pc2 = _get_all_child_control_points(rj45_pc2_node)
		if points_pc2.size() >= 2:
			mesh_rj45_pc2_cable = _update_or_create_mesh_instance(mesh_rj45_pc2_cable, "RJ45_TO_PC2_Cable_Mesh")
			_build_cable_mesh(mesh_rj45_pc2_cable, points_pc2, _blue_material)

	# --- 16. PLUG1_UPS3 Cable (Black Cable for PC 3) ---
	var plug1_ups3_node = _find_anywhere(container, "PLUG1_UPS3")
	if plug1_ups3_node:
		var plug1_ups3_names = [
			"Cable_Start_To_PC_3",
			"Cable_Start_To_PC_3_Curve",
			"Cable_Start_To_PC_3_Curve2",
			"Cable_Start_To_PC_3_Curve3",
			"Cable_Start_To_PC_3_Curve4",
			"Cable_Start_To_PC_3_Curve5",
			"Cable_Start_To_PC_3_Curve6",
			"Cable_Start_To_PC_3_END"
		]
		var points_p1_ups3 = _get_control_point_positions(plug1_ups3_node, plug1_ups3_names)
		if points_p1_ups3.size() < 2:
			points_p1_ups3 = _get_all_child_control_points(plug1_ups3_node)
		if points_p1_ups3.size() >= 2:
			mesh_plug1_ups3_cable = _update_or_create_mesh_instance(mesh_plug1_ups3_cable, "PLUG1_UPS3_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups3_cable, points_p1_ups3)

	# --- 17. PLUG2_UPS3 Cable (Black Cable for PC 3) ---
	var plug2_ups3_node = _find_anywhere(container, "PLUG2_UPS3")
	if plug2_ups3_node:
		var plug2_ups3_names = [
			"Cable_Start_To_PC_3",
			"Cable_Start_To_PC_3_Curve",
			"Cable_Start_To_PC_3_Curve2",
			"Cable_Start_To_PC_3_Curve3",
			"Cable_Start_To_PC_3_Curve4",
			"Cable_Start_To_PC_3_Curve5",
			"Cable_Start_To_PC_3_END"
		]
		var points_p2_ups3 = _get_control_point_positions(plug2_ups3_node, plug2_ups3_names)
		if points_p2_ups3.size() < 2:
			points_p2_ups3 = _get_all_child_control_points(plug2_ups3_node)
		if points_p2_ups3.size() >= 2:
			mesh_plug2_ups3_cable = _update_or_create_mesh_instance(mesh_plug2_ups3_cable, "PLUG2_UPS3_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups3_cable, points_p2_ups3)

	# --- 18. PLUG1_UPS4 Cable (Black Cable for PC 4) ---
	var plug1_ups4_node = _find_anywhere(container, "PLUG1_UPS4")
	if plug1_ups4_node:
		var plug1_ups4_names = [
			"Cable_Start_To_PC_4",
			"Cable_Start_To_PC_4_Curve",
			"Cable_Start_To_PC_4_Curve2",
			"Cable_Start_To_PC_4_Curve3",
			"Cable_Start_To_PC_4_Curve4",
			"Cable_Start_To_PC_4_Curve5",
			"Cable_Start_To_PC_4_End"
		]
		var points_p1_ups4 = _get_control_point_positions(plug1_ups4_node, plug1_ups4_names)
		if points_p1_ups4.size() < 2:
			points_p1_ups4 = _get_all_child_control_points(plug1_ups4_node)
		if points_p1_ups4.size() >= 2:
			mesh_plug1_ups4_cable = _update_or_create_mesh_instance(mesh_plug1_ups4_cable, "PLUG1_UPS4_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups4_cable, points_p1_ups4)

	# --- 19. PLUG2_UPS4 Cable (Black Cable for PC 4) ---
	var plug2_ups4_node = _find_anywhere(container, "PLUG2_UPS4")
	if plug2_ups4_node:
		var plug2_ups4_names = [
			"Cable_Start_To_PC4",
			"Cable_Start_To_PC4_Curve",
			"Cable_Start_To_PC4_Curve2",
			"Cable_Start_To_PC4_Curve3",
			"Cable_Start_To_PC4_Curve4",
			"Cable_Start_To_PC4_Curve5",
			"Cable_Start_To_PC4_End"
		]
		var points_p2_ups4 = _get_control_point_positions(plug2_ups4_node, plug2_ups4_names)
		if points_p2_ups4.size() < 2:
			points_p2_ups4 = _get_all_child_control_points(plug2_ups4_node)
		if points_p2_ups4.size() >= 2:
			mesh_plug2_ups4_cable = _update_or_create_mesh_instance(mesh_plug2_ups4_cable, "PLUG2_UPS4_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups4_cable, points_p2_ups4)

	# --- 20. UPS3 Extension Cable (Extension_For_PC3_PC4 -> UPS3_Cable) ---
	var ups3_cable_node = _find_anywhere(container, "UPS3_Cable")
	if ups3_cable_node:
		var ups3_names = [
			"Cable_Start_To_UPS3",
			"Cable_Start_To_UPS3_Curve",
			"Cable_Start_To_UPS3_Curve2",
			"Cable_Start_To_UPS3_Curve3",
			"Cable_Start_To_UPS3_Curve4",
			"Cable_Start_To_UPS3_END"
		]
		var points_ups3 = _get_control_point_positions(ups3_cable_node, ups3_names)
		if points_ups3.size() < 2:
			points_ups3 = _get_all_child_control_points(ups3_cable_node)
		if points_ups3.size() >= 2:
			mesh_ups3_cable = _update_or_create_mesh_instance(mesh_ups3_cable, "UPS3_Cable_Mesh")
			_build_cable_mesh(mesh_ups3_cable, points_ups3)

	# --- 21. UPS4 Extension Cable (Extension_For_PC3_PC4 -> UPS4_Cable) ---
	var ups4_cable_node = _find_anywhere(container, "UPS4_Cable")
	if ups4_cable_node:
		var ups4_names = [
			"Cable_Start_To_UPS4",
			"Cable_Start_To_UPS4_Curve",
			"Cable_Start_To_UPS4_Curve2",
			"Cable_Start_To_UPS4_Curve3",
			"Cable_Start_To_UPS4_Curve4",
			"Cable_Start_To_UPS4_END"
		]
		var points_ups4 = _get_control_point_positions(ups4_cable_node, ups4_names)
		if points_ups4.size() < 2:
			points_ups4 = _get_all_child_control_points(ups4_cable_node)
		if points_ups4.size() >= 2:
			mesh_ups4_cable = _update_or_create_mesh_instance(mesh_ups4_cable, "UPS4_Cable_Mesh")
			_build_cable_mesh(mesh_ups4_cable, points_ups4)

	# --- 22. PLUG1_UPS5 Cable (Black Cable for PC 5) ---
	var plug1_ups5_node = _find_anywhere(container, "PLUG1_UPS5")
	if plug1_ups5_node:
		var plug1_ups5_names = [
			"Cable_Start_UPS5_To_PC5",
			"Cable_Start_UPS5_To_PC5_Curve",
			"Cable_Start_UPS5_To_PC5_Curve2",
			"Cable_Start_UPS5_To_PC5_Curve3",
			"Cable_Start_UPS5_To_PC5_Curve4",
			"Cable_Start_UPS5_To_PC5_Curve5",
			"Cable_Start_UPS5_To_PC5_Curve6",
			"Cable_Start_UPS5_To_PC5_End"
		]
		var points_p1_ups5 = _get_control_point_positions(plug1_ups5_node, plug1_ups5_names)
		if points_p1_ups5.size() < 2:
			points_p1_ups5 = _get_all_child_control_points(plug1_ups5_node)
		if points_p1_ups5.size() >= 2:
			mesh_plug1_ups5_cable = _update_or_create_mesh_instance(mesh_plug1_ups5_cable, "PLUG1_UPS5_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups5_cable, points_p1_ups5)

	# --- 23. PLUG2_UPS5 Cable (Black Cable for PC 5) ---
	var plug2_ups5_node = _find_anywhere(container, "PLUG2_UPS5")
	if plug2_ups5_node:
		var plug2_ups5_names = [
			"Cable_Start_UPS5_To_PC5",
			"Cable_Start_UPS5_To_PC5_Curve",
			"Cable_Start_UPS5_To_PC5_Curve2",
			"Cable_Start_UPS5_To_PC5_Curve3",
			"Cable_Start_UPS5_To_PC5_Curve4",
			"Cable_Start_UPS5_To_PC5_Curve5",
			"Cable_Start_UPS5_To_PC5_Curve6",
			"Cable_Start_UPS5_To_PC5_Curve7",
			"Cable_Start_UPS5_To_PC5_End"
		]
		var points_p2_ups5 = _get_control_point_positions(plug2_ups5_node, plug2_ups5_names)
		if points_p2_ups5.size() < 2:
			points_p2_ups5 = _get_all_child_control_points(plug2_ups5_node)
		if points_p2_ups5.size() >= 2:
			mesh_plug2_ups5_cable = _update_or_create_mesh_instance(mesh_plug2_ups5_cable, "PLUG2_UPS5_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups5_cable, points_p2_ups5)

	# --- 24. PLUG1_UPS6 Cable (Black Cable for PC 6) ---
	var plug1_ups6_node = _find_anywhere(container, "PLUG1_UPS6")
	if plug1_ups6_node:
		var plug1_ups6_names = [
			"Cable_Start_to_PC6",
			"Cable_Start_to_PC6_Curve",
			"Cable_Start_to_PC6_Curve2",
			"Cable_Start_to_PC6_Curve3",
			"Cable_Start_to_PC6_Curve4",
			"Cable_Start_to_PC6_Curve5",
			"Cable_Start_to_PC6_Curve6",
			"Cable_Start_to_PC6_Curve7",
			"Cable_Start_to_PC6_Curve8",
			"Cable_Start_to_PC6_End"
		]
		var points_p1_ups6 = _get_control_point_positions(plug1_ups6_node, plug1_ups6_names)
		if points_p1_ups6.size() < 2:
			points_p1_ups6 = _get_all_child_control_points(plug1_ups6_node)
		if points_p1_ups6.size() >= 2:
			mesh_plug1_ups6_cable = _update_or_create_mesh_instance(mesh_plug1_ups6_cable, "PLUG1_UPS6_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups6_cable, points_p1_ups6)

	# --- 25. PLUG2_UPS6 Cable (Black Cable for PC 6) ---
	var plug2_ups6_node = _find_anywhere(container, "PLUG2_UPS6")
	if plug2_ups6_node:
		var plug2_ups6_names = [
			"Cable_Start_to_PC6",
			"Cable_Start_to_PC6_Curve",
			"Cable_Start_to_PC6_Curve2",
			"Cable_Start_to_PC6_Curve3",
			"Cable_Start_to_PC6_Curve4",
			"Cable_Start_to_PC6_Curve5",
			"Cable_Start_to_PC6_End"
		]
		var points_p2_ups6 = _get_control_point_positions(plug2_ups6_node, plug2_ups6_names)
		if points_p2_ups6.size() < 2:
			points_p2_ups6 = _get_all_child_control_points(plug2_ups6_node)
		if points_p2_ups6.size() >= 2:
			mesh_plug2_ups6_cable = _update_or_create_mesh_instance(mesh_plug2_ups6_cable, "PLUG2_UPS6_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups6_cable, points_p2_ups6)

	# --- 26. UPS5 Extension Cable (Extension_For_PC5_PC6 -> Cable_To_UPS5) ---
	var ups5_cable_node = _find_anywhere(container, "Cable_To_UPS5")
	if ups5_cable_node:
		var ups5_names = [
			"Cable_Start_To_UPS5",
			"Cable_Start_To_UPS5_Curve",
			"Cable_Start_To_UPS5_Curve2",
			"Cable_Start_To_UPS5_Curve3",
			"Cable_Start_To_UPS5_Curve4",
			"Cable_Start_To_UPS5_End"
		]
		var points_ups5 = _get_control_point_positions(ups5_cable_node, ups5_names)
		if points_ups5.size() < 2:
			points_ups5 = _get_all_child_control_points(ups5_cable_node)
		if points_ups5.size() >= 2:
			mesh_ups5_cable = _update_or_create_mesh_instance(mesh_ups5_cable, "UPS5_Cable_Mesh")
			_build_cable_mesh(mesh_ups5_cable, points_ups5)

	# --- 27. UPS6 Extension Cable (Extension_For_PC5_PC6 -> Cable_To_UPS6) ---
	var ups6_cable_node = _find_anywhere(container, "Cable_To_UPS6")
	if ups6_cable_node:
		var ups6_names = [
			"Cable_Start_To_UPS6",
			"Cable_Start_To_UPS6_Curve",
			"Cable_Start_To_UPS6_Curve2",
			"Cable_Start_To_UPS6_Curve3",
			"Cable_Start_To_UPS6_Curve4",
			"Cable_Start_To_UPS6_End"
		]
		var points_ups6 = _get_control_point_positions(ups6_cable_node, ups6_names)
		if points_ups6.size() < 2:
			points_ups6 = _get_all_child_control_points(ups6_cable_node)
		if points_ups6.size() >= 2:
			mesh_ups6_cable = _update_or_create_mesh_instance(mesh_ups6_cable, "UPS6_Cable_Mesh")
			_build_cable_mesh(mesh_ups6_cable, points_ups6)

	# --- 28. PLUG1_UPS7 Cable (Black Cable for PC 7) ---
	var plug1_ups7_node = _find_anywhere(container, "PLUG1_UPS7")
	if plug1_ups7_node:
		var plug1_ups7_names = [
			"Cable_Start_To_PC7",
			"Cable_Start_To_PC7_Curve",
			"Cable_Start_To_PC7_Curve2",
			"Cable_Start_To_PC7_Curve3",
			"Cable_Start_To_PC7_Curve4",
			"Cable_Start_To_PC7_Curve5",
			"Cable_Start_To_PC7_Curve6",
			"Cable_Start_To_PC7_End"
		]
		var points_p1_ups7 = _get_control_point_positions(plug1_ups7_node, plug1_ups7_names)
		if points_p1_ups7.size() < 2:
			points_p1_ups7 = _get_all_child_control_points(plug1_ups7_node)
		if points_p1_ups7.size() >= 2:
			mesh_plug1_ups7_cable = _update_or_create_mesh_instance(mesh_plug1_ups7_cable, "PLUG1_UPS7_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups7_cable, points_p1_ups7)

	# --- 29. PLUG2_UPS7 Cable (Black Cable for PC 7) ---
	var plug2_ups7_node = _find_anywhere(container, "PLUG2_UPS7")
	if plug2_ups7_node:
		var plug2_ups7_names = [
			"Cable_Start_To_PC7",
			"Cable_Start_To_PC7_Curve",
			"Cable_Start_To_PC7_Curve2",
			"Cable_Start_To_PC7_Curve3",
			"Cable_Start_To_PC7_Curve4",
			"Cable_Start_To_PC7_Curve5",
			"Cable_Start_To_PC7_End"
		]
		var points_p2_ups7 = _get_control_point_positions(plug2_ups7_node, plug2_ups7_names)
		if points_p2_ups7.size() < 2:
			points_p2_ups7 = _get_all_child_control_points(plug2_ups7_node)
		if points_p2_ups7.size() >= 2:
			mesh_plug2_ups7_cable = _update_or_create_mesh_instance(mesh_plug2_ups7_cable, "PLUG2_UPS7_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups7_cable, points_p2_ups7)

	# --- 30. PLUG1_UPS8 Cable (Black Cable for PC 8) ---
	var plug1_ups8_node = _find_anywhere(container, "PLUG1_UPS8")
	if plug1_ups8_node:
		var plug1_ups8_names = [
			"Cable_Start_To_Start",
			"Cable_Start_To_Start_Curve",
			"Cable_Start_To_Start_Curve2",
			"Cable_Start_To_Start_Curve3",
			"Cable_Start_To_Start_Curve4",
			"Cable_Start_To_Start_Curve5",
			"Cable_Start_To_Start_Curve6",
			"Cable_Start_To_Start_Curve7",
			"Cable_Start_To_Start_End"
		]
		var points_p1_ups8 = _get_control_point_positions(plug1_ups8_node, plug1_ups8_names)
		if points_p1_ups8.size() < 2:
			points_p1_ups8 = _get_all_child_control_points(plug1_ups8_node)
		if points_p1_ups8.size() >= 2:
			mesh_plug1_ups8_cable = _update_or_create_mesh_instance(mesh_plug1_ups8_cable, "PLUG1_UPS8_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups8_cable, points_p1_ups8)

	# --- 31. PLUG2_UPS8 Cable (Black Cable for PC 8) ---
	var plug2_ups8_node = _find_anywhere(container, "PLUG2_UPS8")
	if plug2_ups8_node:
		var plug2_ups8_names = [
			"Cable_Start_To_Start",
			"Cable_Start_To_Start_Curve",
			"Cable_Start_To_Start_Curve2",
			"Cable_Start_To_Start_Curve3",
			"Cable_Start_To_Start_Curve4",
			"Cable_Start_To_Start_Curve5",
			"Cable_Start_To_Start_End"
		]
		var points_p2_ups8 = _get_control_point_positions(plug2_ups8_node, plug2_ups8_names)
		if points_p2_ups8.size() < 2:
			points_p2_ups8 = _get_all_child_control_points(plug2_ups8_node)
		if points_p2_ups8.size() >= 2:
			mesh_plug2_ups8_cable = _update_or_create_mesh_instance(mesh_plug2_ups8_cable, "PLUG2_UPS8_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups8_cable, points_p2_ups8)

	# --- 32. UPS7 Extension Cable (Extension_For_PC7_PC8 -> Cable_Start_To_UPS7_Plug1) ---
	var ups7_cable_node = _find_anywhere(container, "Cable_Start_To_UPS7_Plug1")
	if not ups7_cable_node:
		ups7_cable_node = _find_anywhere(container, "UPS7_Cable")
	if ups7_cable_node:
		var ups7_names = [
			"Cable_Start_To_UPS7",
			"Cable_Start_To_UPS7_Curve",
			"Cable_Start_To_UPS7_Curve2",
			"Cable_Start_To_UPS7_Curve3",
			"Cable_Start_To_UPS7_Curve4",
			"Cable_Start_To_UPS7_End"
		]
		var points_ups7 = _get_control_point_positions(ups7_cable_node, ups7_names)
		if points_ups7.size() < 2:
			points_ups7 = _get_all_child_control_points(ups7_cable_node)
		if points_ups7.size() >= 2:
			mesh_ups7_cable = _update_or_create_mesh_instance(mesh_ups7_cable, "UPS7_Cable_Mesh")
			_build_cable_mesh(mesh_ups7_cable, points_ups7)

	# --- 33. UPS8 Extension Cable (Extension_For_PC7_PC8 -> Cable_Start_To_UPS8_Plug2) ---
	var ups8_cable_node = _find_anywhere(container, "Cable_Start_To_UPS8_Plug2")
	if not ups8_cable_node:
		ups8_cable_node = _find_anywhere(container, "UPS8_Cable")
	if ups8_cable_node:
		var ups8_names = [
			"Cable_Start_To_UPS8",
			"Cable_Start_To_UPS8_Curve",
			"Cable_Start_To_UPS8_Curve2",
			"Cable_Start_To_UPS8_Curve3",
			"Cable_Start_To_UPS8_Curve4",
			"Cable_Start_To_UPS8_End"
		]
		var points_ups8 = _get_control_point_positions(ups8_cable_node, ups8_names)
		if points_ups8.size() < 2:
			points_ups8 = _get_all_child_control_points(ups8_cable_node)
		if points_ups8.size() >= 2:
			mesh_ups8_cable = _update_or_create_mesh_instance(mesh_ups8_cable, "UPS8_Cable_Mesh")
			_build_cable_mesh(mesh_ups8_cable, points_ups8)

	# --- 36. Cable_Start_To_Router Cable (Dedicated Thin Cable) ---
	var router_cable_node = _find_anywhere(container, "Cable_Start_To_Router")
	if router_cable_node:
		var router_names = [
			"Cable_Start_To_Router_Curve",
			"Cable_Start_To_Router_Curve2",
			"Cable_Start_To_Router_Curve3",
			"Cable_Start_To_Router_Curve4",
			"Cable_Start_To_Router_End"
		]
		var points_router: Array[Vector3] = [router_cable_node.global_position]
		points_router.append_array(_get_control_point_positions(router_cable_node, router_names))
		if points_router.size() < 2:
			points_router = [router_cable_node.global_position]
			points_router.append_array(_get_all_child_control_points(router_cable_node))
		if points_router.size() >= 2:
			mesh_cable_start_to_router = _update_or_create_mesh_instance(mesh_cable_start_to_router, "Cable_Start_To_Router_Mesh")
			_build_cable_mesh(mesh_cable_start_to_router, points_router, _shared_material, router_cable_radius)

	# --- 37. Cable_Start_To_UPS_Main Cable ---
	var ups_main_cable_node = _find_anywhere(container, "Cable_Start_To_UPS_Main")
	if ups_main_cable_node:
		var ups_main_names = [
			"Cable_Start_To_UPS_Main_Curve",
			"Cable_Start_To_UPS_Main_Curve2",
			"Cable_Start_To_UPS_Main_Curve3",
			"Cable_Start_To_UPS_Main_Curve4",
			"Cable_Start_To_UPS_Main_Curve5",
			"Cable_Start_To_UPS_Main_Curve6",
			"Cable_Start_To_UPS_Main_Curve7",
			"Cable_Start_To_UPS_Main_End"
		]
		var points_ups_main: Array[Vector3] = [ups_main_cable_node.global_position]
		points_ups_main.append_array(_get_control_point_positions(ups_main_cable_node, ups_main_names))
		if points_ups_main.size() < 2:
			points_ups_main = [ups_main_cable_node.global_position]
			points_ups_main.append_array(_get_all_child_control_points(ups_main_cable_node))
		if points_ups_main.size() >= 2:
			mesh_cable_start_to_ups_main = _update_or_create_mesh_instance(mesh_cable_start_to_ups_main, "Cable_Start_To_UPS_Main_Mesh")
			_build_cable_mesh(mesh_cable_start_to_ups_main, points_ups_main)

	# --- 38. PLUG1_UPS_Main Cable (Thicker Cable) ---
	var plug1_ups_main_node = _find_anywhere(container, "PLUG1_UPS_Main")
	if plug1_ups_main_node:
		var p1_names = [
			"Cable_Start_PC_MAIN",
			"Cable_Start_PC_MAIN_Curve",
			"Cable_Start_PC_MAIN_Curve2",
			"Cable_Start_PC_MAIN_Curve3",
			"Cable_Start_PC_MAIN_Curve4",
			"Cable_Start_PC_MAIN_Curve5",
			"Cable_Start_PC_MAIN_Curve6",
			"Cable_Start_PC_MAIN_Curve7",
			"Cable_Start_PC_MAIN_Curve8",
			"Cable_Start_PC_MAIN_Curve9",
			"Cable_Start_PC_MAIN_Curve10",
			"Cable_Start_PC_MAIN_End"
		]
		var points_p1 = _get_control_point_positions(plug1_ups_main_node, p1_names)
		if points_p1.size() < 2:
			points_p1 = _get_all_child_control_points(plug1_ups_main_node)
		if points_p1.size() >= 2:
			mesh_plug1_ups_main_cable = _update_or_create_mesh_instance(mesh_plug1_ups_main_cable, "PLUG1_UPS_Main_Cable_Mesh")
			_build_cable_mesh(mesh_plug1_ups_main_cable, points_p1, _shared_material, plug1_2_ups_main_radius)

	# --- 39. PLUG2_UPS_Main Cable (Thicker Cable) ---
	var plug2_ups_main_node = _find_anywhere(container, "PLUG2_UPS_Main")
	if plug2_ups_main_node:
		var p2_names = [
			"Cable_Start_PC_MAIN",
			"Cable_Start_PC_MAIN_Curve",
			"Cable_Start_PC_MAIN_Curve2",
			"Cable_Start_PC_MAIN_Curve3",
			"Cable_Start_PC_MAIN_Curve4",
			"Cable_Start_PC_MAIN_Curve5",
			"Cable_Start_PC_MAIN_Curve6",
			"Cable_Start_PC_MAIN_Curve7",
			"Cable_Start_PC_MAIN_Curve8",
			"Cable_Start_PC_MAIN_Curve9",
			"Cable_Start_PC_MAIN_Curve10",
			"Cable_Start_PC_MAIN_End"
		]
		var points_p2 = _get_control_point_positions(plug2_ups_main_node, p2_names)
		if points_p2.size() < 2:
			points_p2 = _get_all_child_control_points(plug2_ups_main_node)
		if points_p2.size() >= 2:
			mesh_plug2_ups_main_cable = _update_or_create_mesh_instance(mesh_plug2_ups_main_cable, "PLUG2_UPS_Main_Cable_Mesh")
			_build_cable_mesh(mesh_plug2_ups_main_cable, points_p2, _shared_material, plug1_2_ups_main_radius)

	# --- 40. RJ45_TO_PC_Main (Blue Cable) ---
	var rj45_pc_main_node = _find_node_with_children(container, "RJ45_TO_PC_Main", "RJ45Cable_Start_To_PC_Main")
	if not rj45_pc_main_node:
		rj45_pc_main_node = _find_anywhere(container, "RJ45_TO_PC_Main")
	if rj45_pc_main_node:
		var pc_main_names = [
			"RJ45Cable_Start_To_PC_Main",
			"RJ45Cable_Start_To_PC_Main_Curve",
			"RJ45Cable_Start_To_PC_Main_Curve2",
			"RJ45Cable_Start_To_PC_Main_Curve3",
			"RJ45Cable_Start_To_PC_Main_Curve4",
			"RJ45Cable_Start_To_PC_Main_Curve5",
			"RJ45Cable_Start_To_PC_Main_Curve6",
			"RJ45Cable_Start_To_PC_Main_Curve7",
			"RJ45Cable_Start_To_PC_Main_Curve8"
		]
		var points_pc_main = _get_control_point_positions(rj45_pc_main_node, pc_main_names)
		if points_pc_main.size() < 2:
			points_pc_main = _get_all_child_control_points(rj45_pc_main_node)
			
		var end_node = _find_anywhere(container, "RJ45Cable_End_To_PC_Main")
		if end_node and end_node is Node3D:
			points_pc_main.append(end_node.global_position)
			
		if points_pc_main.size() >= 2:
			mesh_rj45_to_pc_main_cable = _update_or_create_mesh_instance(mesh_rj45_to_pc_main_cable, "RJ45_TO_PC_Main_Cable_Mesh")
			_build_cable_mesh(mesh_rj45_to_pc_main_cable, points_pc_main, _blue_material)
			if mesh_rj45_to_pc_main_cable:
				var is_wired = ("is_network_wired" in Global) and Global.get("is_network_wired") == true
				var is_conn = ("pc_ethernet_connected" in Global) and Global.get("pc_ethernet_connected") == true
				mesh_rj45_to_pc_main_cable.visible = is_wired or is_conn

	# After rebuilding all cables, refresh the list of tracked control nodes
	# so _fast_hash() watches exactly these nodes every frame
	_collect_tracked_nodes()

func _collect_tracked_nodes() -> void:
	# Collect every non-mesh Node3D that is a child of a cable container,
	# so we only hash the actual cable path nodes — not the whole scene.
	_tracked_control_points.clear()
	var container = get_parent() if get_parent() else self
	_collect_control_node3ds(container, _tracked_control_points)

func _get_all_node3ds(start: Node) -> Array[Node3D]:
	var list: Array[Node3D] = []
	if not start:
		return list
	if start is Node3D and not start is MeshInstance3D:
		list.append(start)
	for c in start.get_children():
		list.append_array(_get_all_node3ds(c))
	return list

func _get_control_point_positions(parent_node: Node, node_names: Array) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if not parent_node:
		return positions
	for n_name in node_names:
		var node = _find_child_node_by_name(parent_node, str(n_name))
		if node:
			positions.append(node.global_position)
	return positions

func _get_all_child_control_points(parent_node: Node) -> Array[Vector3]:
	var positions: Array[Vector3] = []
	if not parent_node:
		return positions
	for child in parent_node.get_children():
		if child is Node3D and not child is MeshInstance3D:
			positions.append(child.global_position)
	return positions

func _find_node_with_children(container: Node, target_name: String, expected_child_name: String) -> Node3D:
	var nodes: Array[Node] = []
	_collect_all_matching_nodes(container if container else self, target_name, nodes)
	for n in nodes:
		if n is Node3D and n.has_node(expected_child_name):
			return n as Node3D
	if nodes.size() > 0 and nodes[0] is Node3D:
		return nodes[0] as Node3D
	return null

func _collect_all_matching_nodes(start_node: Node, target_name: String, out_list: Array[Node]) -> void:
	if not start_node:
		return
	if start_node.name.to_lower() == target_name.to_lower():
		out_list.append(start_node)
	for c in start_node.get_children():
		_collect_all_matching_nodes(c, target_name, out_list)

func _find_anywhere(container: Node, target_name: String) -> Node3D:
	var found = _find_node_recursive(container, target_name)
	if found:
		return found
	if container and container.get_parent():
		found = _find_node_recursive(container.get_parent(), target_name)
		if found:
			return found
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		found = _find_node_recursive(get_tree().current_scene, target_name)
		if found:
			return found
	return null

func _find_node_recursive(start_node: Node, target_name: String) -> Node3D:
	if not start_node:
		return null
	var key = str(start_node.get_instance_id()) + "_" + target_name.to_lower()
	if _cached_nodes.has(key):
		var cached_node = _cached_nodes[key]
		if is_instance_valid(cached_node):
			return cached_node
		else:
			_cached_nodes.erase(key)
			
	if start_node is Node3D and start_node.name.to_lower() == target_name.to_lower():
		_cached_nodes[key] = start_node
		return start_node
		
	for child in start_node.get_children():
		var found = _find_node_recursive(child, target_name)
		if found:
			_cached_nodes[key] = found
			return found
	_cached_nodes[key] = null
	return null

func _find_child_node_by_name(parent_node: Node, target_name: String) -> Node3D:
	if not parent_node:
		return null
	return _find_node_recursive(parent_node, target_name)

func _update_or_create_mesh_instance(existing: MeshInstance3D, node_name: String) -> MeshInstance3D:
	if is_instance_valid(existing) and existing.get_parent() == self:
		return existing
	var found = get_node_or_null(node_name) as MeshInstance3D
	if found:
		return found
	var new_mesh_inst = MeshInstance3D.new()
	new_mesh_inst.name = node_name
	add_child(new_mesh_inst)
	if Engine.is_editor_hint():
		new_mesh_inst.owner = get_tree().edited_scene_root
	return new_mesh_inst

func _hash_control_points(points: Array, custom_radius: float) -> int:
	var h: int = points.size() ^ int(custom_radius * 10000)
	for p in points:
		var v: Vector3 = p
		h = h ^ (int(v.x * 1000) * 73856093) ^ (int(v.y * 1000) * 19349663) ^ (int(v.z * 1000) * 83492791)
	return h

func _build_cable_mesh(mesh_inst: MeshInstance3D, control_points: Array, mat_override: Material = null, custom_radius: float = -1.0) -> void:
	if control_points.size() < 2:
		return

	var p_hash = _hash_control_points(control_points, custom_radius)
	if not _force_rebuild and mesh_inst.has_meta("cable_hash") and mesh_inst.get_meta("cable_hash") == p_hash and mesh_inst.mesh != null:
		return
	mesh_inst.set_meta("cable_hash", p_hash)
	
	var sampled_points: Array[Vector3] = _sample_catmull_rom(control_points, points_per_segment)
	if sampled_points.size() < 2:
		return
	
	# Convert sampled points into local space of mesh_inst
	var local_points: Array[Vector3] = []
	var inv_xform = mesh_inst.global_transform.affine_inverse()
	for pt in sampled_points:
		local_points.append(inv_xform * pt)
	
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	_init_shared_material()
	var mat_to_use = mat_override if mat_override else _shared_material
	st.set_material(mat_to_use)
	
	var num_pts = local_points.size()
	var sides = radial_segments
	
	# Calculate Frenet / parallel transport frames along points
	var normals: Array[Vector3] = []
	var binormals: Array[Vector3] = []
	
	var prev_tangent = Vector3.FORWARD
	var prev_normal = Vector3.UP
	
	for i in range(num_pts):
		var tangent: Vector3
		if i == 0:
			tangent = (local_points[1] - local_points[0]).normalized()
		elif i == num_pts - 1:
			tangent = (local_points[num_pts - 1] - local_points[num_pts - 2]).normalized()
		else:
			tangent = (local_points[i + 1] - local_points[i - 1]).normalized()
		
		if tangent.length_squared() < 0.0001:
			tangent = Vector3.FORWARD
		
		var normal: Vector3
		if i == 0:
			var arb = Vector3.UP if abs(tangent.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
			normal = arb.cross(tangent).normalized()
		else:
			var axis = prev_tangent.cross(tangent)
			if axis.length_squared() > 0.00001:
				var angle = prev_tangent.angle_to(tangent)
				normal = prev_normal.rotated(axis.normalized(), angle).normalized()
			else:
				normal = prev_normal
		
		var binormal = tangent.cross(normal).normalized()
		normals.append(normal)
		binormals.append(binormal)
		
		prev_tangent = tangent
		prev_normal = normal
	
	# Generate vertices and indices
	for i in range(num_pts):
		var center = local_points[i]
		var norm_i = normals[i]
		var binorm_i = binormals[i]
		var v_ratio = float(i) / float(num_pts - 1)
		
		for j in range(sides):
			var angle = (float(j) / float(sides)) * TAU
			var dir = norm_i * cos(angle) + binorm_i * sin(angle)
			var actual_radius = custom_radius if custom_radius > 0.0 else cable_radius
			var vert_pos = center + dir * actual_radius
			var uv = Vector2(float(j) / float(sides), v_ratio * 10.0)
			
			st.set_normal(dir.normalized())
			st.set_uv(uv)
			st.add_vertex(vert_pos)
	
	# Quads connecting rings
	for i in range(num_pts - 1):
		var r1 = i * sides
		var r2 = (i + 1) * sides
		for j in range(sides):
			var next_j = (j + 1) % sides
			
			var v0 = r1 + j
			var v1 = r1 + next_j
			var v2 = r2 + next_j
			var v3 = r2 + j
			
			st.add_index(v0)
			st.add_index(v1)
			st.add_index(v2)
			
			st.add_index(v0)
			st.add_index(v2)
			st.add_index(v3)
	
	# Start cap
	var start_tangent = (local_points[1] - local_points[0]).normalized()
	var start_center_idx = num_pts * sides
	st.set_normal(-start_tangent)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(local_points[0])
	for j in range(sides):
		var next_j = (j + 1) % sides
		st.add_index(start_center_idx)
		st.add_index(j)
		st.add_index(next_j)
	
	# End cap
	var end_tangent = (local_points[num_pts - 1] - local_points[num_pts - 2]).normalized()
	var end_center_idx = start_center_idx + 1
	st.set_normal(end_tangent)
	st.set_uv(Vector2(0.5, 0.5))
	st.add_vertex(local_points[num_pts - 1])
	var end_ring = (num_pts - 1) * sides
	for j in range(sides):
		var next_j = (j + 1) % sides
		st.add_index(end_center_idx)
		st.add_index(end_ring + next_j)
		st.add_index(end_ring + j)
	
	mesh_inst.mesh = st.commit()

func _sample_catmull_rom(pts: Array, sub_divs: int) -> Array[Vector3]:
	var result: Array[Vector3] = []
	var n = pts.size()
	if n < 2:
		return result
	
	# Pad control points for boundary conditions
	var padded: Array[Vector3] = []
	padded.append(pts[0] + (pts[0] - pts[1]))
	for p in pts:
		padded.append(p)
	padded.append(pts[n - 1] + (pts[n - 1] - pts[n - 2]))
	
	for i in range(n - 1):
		var p0 = padded[i]
		var p1 = padded[i + 1]
		var p2 = padded[i + 2]
		var p3 = padded[i + 3]
		
		var steps = sub_divs if i == n - 2 else sub_divs - 1
		for step in range(steps + 1):
			var t = float(step) / float(sub_divs)
			result.append(_catmull_rom_point(p0, p1, p2, p3, t))
	
	return result

func _catmull_rom_point(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2 = t * t
	var t3 = t2 * t
	return 0.5 * (
		(2.0 * p1) +
		(-p0 + p2) * t +
		(2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 +
		(-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
	)
