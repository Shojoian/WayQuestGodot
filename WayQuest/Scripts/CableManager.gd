# Scripts/CableManager.gd
class_name CableManager
extends Node3D

enum CableState {
	WAITING_CRIMP,    # Cable not crimped yet
	CABLE_HELD,       # Crimp successful, first end is held by the player
	CONNECTED_ROUTER, # First end is plugged into the Router.
	CONNECTED_PC,     # First end is plugged into the PC.
	CONNECTED_BOTH    # Both ends plugged in.
}

var current_state: CableState = CableState.WAITING_CRIMP

# References
var parent_scene: Node3D = null
var player_body: CharacterBody3D = null
var player_camera: Camera3D = null
var router_node: Node3D = null
var pc_port_node: Node3D = null

# Visual elements
var held_connector: Node3D = null
var anchored_connector_router: Node3D = null
var anchored_connector_pc: Node3D = null
var cable_segments: Array[MeshInstance3D] = []

# Cable settings
const CABLE_COLOR = Color(0.12, 0.18, 0.36) # Premium deep-blue rubber
const CABLE_RADIUS = 0.008 # Realistic LAN cable radius (8mm/16mm diameter)
const SEGMENT_COUNT = 12

# Verlet Physics Variables
var node_positions: Array[Vector3] = []
var node_prev_positions: Array[Vector3] = []
const SLACK_FACTOR = 1.50 # 20% increase from a base of 1.25 for a realistic 'loop' effect
const DAMPING = 0.95      # Damping force to prevent jittering and ensure it settles
const GRAVITY = 0.0

func _ready() -> void:
	parent_scene = get_parent()
	if parent_scene:
		player_body = parent_scene.get_node_or_null("PlayerBody")
		if player_body:
			player_camera = player_body.get_node_or_null("Camera3D")
		router_node = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
		if not router_node: router_node = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main")
		if not router_node: router_node = parent_scene.get_node_or_null("Router/RJ45 SOCKET ROUTER")
		
		pc_port_node = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
		if not pc_port_node: pc_port_node = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if not pc_port_node: pc_port_node = parent_scene.get_node_or_null("SnapZone_EthernetPort")
		
	# Ensure the old snap zones are disabled for regular mouse drags (as we now use E key proximity interaction)
	if parent_scene:
		var old_pc_snap = parent_scene.get("snap_zone_pc") as Area3D
		if old_pc_snap:
			var shape = old_pc_snap.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if shape:
				shape.disabled = true
		var old_router_snap = parent_scene.get("snap_zone_router") as Area3D
		if old_router_snap:
			var shape = old_router_snap.get_node_or_null("CollisionShape3D") as CollisionShape3D
			if shape:
				shape.disabled = true
				
	# Initialize state from persistence
	if Global.pc_ethernet_connected:
		transition_to_state(CableState.CONNECTED_BOTH)
	elif Global.rj45_cable_built:
		transition_to_state(CableState.CABLE_HELD)
	else:
		transition_to_state(CableState.WAITING_CRIMP)

func _process(_delta: float) -> void:
	# 1. State-specific logic and trigger checks
	match current_state:
		CableState.WAITING_CRIMP:
			# Check if cable was picked up from table
			if Global.rj45_cable_built:
				transition_to_state(CableState.CABLE_HELD)
				
		CableState.CABLE_HELD:
			# Proximity and interaction are now centralized in pc_assembly.gd's _physics_process
			pass
					
		CableState.CONNECTED_ROUTER, CableState.CONNECTED_PC:
			# Draw the dynamic stretching cable from socket to player's hand
			_draw_stretching_cable()
					
		CableState.CONNECTED_BOTH:
			# Clear prompts once successfully wired
			pass

func interact_cable() -> bool:
	if current_state == CableState.CABLE_HELD:
		if parent_scene and (parent_scene.get("is_near_router") or parent_scene.get("is_near_pc_port")):
			var can_interact = true
			if Global.is_tutorial_mode:
				var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
				var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
				var cur_s = parent_scene.get("current_step")
				can_interact = (cur_s == step_router or cur_s == step_pc)
			if can_interact:
				_play_placing_sound()
				if parent_scene.get("is_near_router"):
					transition_to_state(CableState.CONNECTED_ROUTER)
				else:
					transition_to_state(CableState.CONNECTED_PC)
				return true
	elif current_state == CableState.CONNECTED_ROUTER:
		if parent_scene and parent_scene.get("is_near_pc_port"):
			var can_interact = true
			if Global.is_tutorial_mode:
				var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
				var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
				var cur_s = parent_scene.get("current_step")
				can_interact = (cur_s == step_router or cur_s == step_pc)
			if can_interact:
				_play_placing_sound()
				transition_to_state(CableState.CONNECTED_BOTH)
				return true
	elif current_state == CableState.CONNECTED_PC:
		if parent_scene and parent_scene.get("is_near_router"):
			var can_interact = true
			if Global.is_tutorial_mode:
				var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
				var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
				var cur_s = parent_scene.get("current_step")
				can_interact = (cur_s == step_router or cur_s == step_pc)
			if can_interact:
				_play_placing_sound()
				transition_to_state(CableState.CONNECTED_BOTH)
				return true
	return false

func transition_to_state(new_state: CableState) -> void:
	current_state = new_state
	print("[CableManager] Transitioned to state: ", new_state)
	
	# Clean up any temporary UI or held items first
	_clear_held_connector()
	
	match current_state:
		CableState.WAITING_CRIMP:
			# Prompt approach to crimping table
			pass
			
		CableState.CABLE_HELD:
			Global.rj45_cable_built = true
			if parent_scene and parent_scene.has_node("rj46"):
				parent_scene.get_node("rj46").visible = false
			_spawn_held_connector()
			_set_prompt("Walk to the Router with the RJ45 Cable")
			
		CableState.CONNECTED_ROUTER:
			_spawn_anchored_connector_router()
			_spawn_held_connector() # Holds second end
			_set_prompt("Plug the other end into the PC Ethernet Socket")
			if parent_scene:
				var rj45_cable = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
				if not rj45_cable: rj45_cable = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main")
				if rj45_cable: rj45_cable.visible = true
			
		CableState.CONNECTED_PC:
			_spawn_anchored_connector_pc()
			_spawn_held_connector() # Holds second end
			_set_prompt("Plug the other end into the Router Socket")
			if parent_scene:
				var rj45_pc_socket = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
				if not rj45_pc_socket: rj45_pc_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
				if rj45_pc_socket: rj45_pc_socket.visible = true
			
		CableState.CONNECTED_BOTH:
			Global.pc_ethernet_connected = true
			Global.is_network_wired = true
			
			# Clean up held item
			_clear_held_connector()
			
			# Ensure both ports are marked connected in parent snap zone scripts if they exist
			if pc_port_node:
				pc_port_node.set("port_connected", true)
			if parent_scene and parent_scene.get("snap_zone_router"):
				parent_scene.get("snap_zone_router").set("port_connected", true)
				
			# Spawn both anchored connectors
			_spawn_anchored_connector_router()
			_spawn_anchored_connector_pc()
			
			# Unhide dedicated RJ45 cable model if present in parent scene
			if parent_scene:
				var rj45_cable = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
				if not rj45_cable: rj45_cable = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main")
				if rj45_cable:
					rj45_cable.visible = true
				var rj45_pc_socket = parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
				if not rj45_pc_socket: rj45_pc_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
				if rj45_pc_socket:
					rj45_pc_socket.visible = true
			
			# Render static sagging curve between them
			_draw_static_sag_cable()
			
			_set_prompt("Internet Connected! Link speed: 1 Gbps.", Color.GREEN)
			
			# Trigger parent scene HUD/state updates
			if parent_scene and parent_scene.has_method("update_hud"):
				parent_scene.call("update_hud")

func _spawn_held_connector() -> void:
	_clear_held_connector()
	
	var rj45_scene = load("res://assets/RJ45 Assets/RJ45-Crimpt.glb")
	if rj45_scene and player_camera:
		held_connector = rj45_scene.instantiate()
		player_camera.add_child(held_connector)
		_make_single_plug(held_connector)
		
		# Position anchor for held RJ45-Crimpt model in bottom right/hand area
		held_connector.transform = Transform3D(
			Basis(Vector3.UP, deg_to_rad(180)) * Basis(Vector3.RIGHT, deg_to_rad(-15)),
			Vector3(0.35, -0.28, -0.45)
		)
		held_connector.scale = Vector3(0.25, 0.25, 0.25)
		held_connector.visible = true

func _clear_held_connector() -> void:
	if is_instance_valid(held_connector):
		held_connector.queue_free()
	held_connector = null

func _spawn_anchored_connector_router() -> void:
	# Disabled to use exact 3D editor socket and plug models placed in scene
	pass

func _spawn_anchored_connector_pc() -> void:
	# Disabled to use exact 3D editor socket and plug models placed in scene
	pass

func _make_single_plug(connector: Node3D) -> void:
	if not is_instance_valid(connector):
		return
	var cable_mesh = connector.get_node_or_null("Node_0/Assembly-41/Geom3D_006")
	if cable_mesh:
		cable_mesh.visible = false
	var plug2 = connector.get_node_or_null("Node_0/Assembly-41/Network-cable-plug_1")
	if plug2:
		plug2.visible = false

func _initialize_catenary_nodes(start_pos: Vector3, end_pos: Vector3, length: float) -> void:
	node_positions.clear()
	node_prev_positions.clear()
	var points = _calculate_catenary_points(start_pos, end_pos, length, SEGMENT_COUNT)
	for pt in points:
		node_positions.append(pt)
		node_prev_positions.append(pt)

func _calculate_catenary_points(pos_a: Vector3, pos_b: Vector3, _length: float, num_segments: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	points.resize(num_segments + 1)
	
	var p0 = pos_a
	var p3 = pos_b
	
	var p1 = p0
	var p2 = p3
	
	var router_snap = router_node if router_node else (parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main") if parent_scene else null)
	var router_out_dir = router_snap.global_transform.basis.z.normalized() if router_snap else Vector3.FORWARD
	var pc_snap = pc_port_node if pc_port_node else (parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket") if parent_scene else null)
	var pc_out_dir = pc_snap.global_transform.basis.z.normalized() if pc_snap else Vector3.FORWARD
	
	if current_state == CableState.CONNECTED_ROUTER:
		p1 = p0 + router_out_dir * 0.4
		p2 = p3 + Vector3(0, -0.6, 0)
	elif current_state == CableState.CONNECTED_PC:
		p1 = p0 + pc_out_dir * 0.4
		p2 = p3 + Vector3(0, -0.6, 0)
	elif current_state == CableState.CONNECTED_BOTH:
		# Anchor points set to the same height as the ports, creating a horizontal bridge
		p1 = p0 + router_out_dir * 0.5
		p2 = p3 + pc_out_dir * 0.5
	else:
		p1 = p0 + Vector3(0, -0.3, 0)
		p2 = p3 + Vector3(0, -0.3, 0)
		
	for i in range(num_segments + 1):
		var t = float(i) / num_segments
		points[i] = _evaluate_bezier_interpolate(p0, p1, p2, p3, t)
		
	return points

func _evaluate_bezier_interpolate(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u = 1.0 - t
	var tt = t * t
	var uu = u * u
	var uuu = uu * u
	var ttt = tt * t
	
	var p = uuu * p0
	p += 3.0 * uu * t * p1
	p += 3.0 * tt * u * p2
	p += ttt * p3
	return p

func _draw_stretching_cable() -> void:
	if not is_instance_valid(held_connector) or not parent_scene:
		return
		
	var start_pos = Vector3.ZERO
	if current_state == CableState.CONNECTED_PC:
		var p_socket = pc_port_node if pc_port_node else parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
		if not p_socket: p_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if p_socket: start_pos = p_socket.global_position
	else:
		var r_socket = router_node if router_node else parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
		if not r_socket: r_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main")
		if r_socket: start_pos = r_socket.global_position
		
	if start_pos == Vector3.ZERO:
		return
		
	var end_pos = held_connector.global_position
	var dist = start_pos.distance_to(end_pos)
	var target_length = max(dist * SLACK_FACTOR, 0.1)
	
	_initialize_catenary_nodes(start_pos, end_pos, target_length)
	_render_cable_from_nodes()

func _draw_static_sag_cable() -> void:
	if not parent_scene:
		return
	var r_socket = router_node if router_node else parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not r_socket: r_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main")
	var p_socket = pc_port_node if pc_port_node else parent_scene.get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not p_socket: p_socket = parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
	
	if not r_socket or not p_socket:
		return
		
	var start_pos = r_socket.global_position
	var end_pos = p_socket.global_position
	var dist = start_pos.distance_to(end_pos)
	var target_length = max(dist * SLACK_FACTOR, 0.1)
	
	_initialize_catenary_nodes(start_pos, end_pos, target_length)
	_render_cable_from_nodes()

func _physics_process(_delta: float) -> void:
	if current_state == CableState.CONNECTED_BOTH or current_state == CableState.WAITING_CRIMP or current_state == CableState.CABLE_HELD:
		_clear_cable()
		return
		
	var start_pos = Vector3.ZERO
	var end_pos = Vector3.ZERO
	
	var r_socket = router_node if router_node else (parent_scene.get_node_or_null("Router/RJ45 SOCKET ROUTER") if parent_scene else null)
	var default_router_pos = r_socket.global_position if r_socket else Vector3.ZERO
	
	var p_socket = pc_port_node if pc_port_node else (parent_scene.get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket") if parent_scene else null)
	var default_pc_pos = p_socket.global_position if p_socket else Vector3.ZERO
	
	if current_state == CableState.CONNECTED_ROUTER:
		if not is_instance_valid(held_connector):
			_clear_cable()
			return
		start_pos = _get_cable_anchor_pos(anchored_connector_router, r_socket, default_router_pos)
		end_pos = held_connector.global_position
	elif current_state == CableState.CONNECTED_PC:
		if not is_instance_valid(held_connector):
			_clear_cable()
			return
		start_pos = _get_cable_anchor_pos(anchored_connector_pc, p_socket, default_pc_pos)
		end_pos = held_connector.global_position
	else:
		_clear_cable()
		return
		
	var dist = start_pos.distance_to(end_pos)
	var target_length = dist * SLACK_FACTOR
	
	node_positions = _calculate_catenary_points(start_pos, end_pos, target_length, SEGMENT_COUNT)
	_render_cable_from_nodes()

func _render_cable_from_nodes() -> void:
	if cable_segments.size() != SEGMENT_COUNT:
		_clear_cable()
		for i in range(SEGMENT_COUNT):
			var mesh_instance = MeshInstance3D.new()
			var cyl_mesh = CylinderMesh.new()
			cyl_mesh.radial_segments = 8
			cyl_mesh.rings = 1
			mesh_instance.mesh = cyl_mesh
			
			var mat = StandardMaterial3D.new()
			mat.albedo_color = CABLE_COLOR
			mat.roughness = 0.3
			mat.metallic = 0.1
			mesh_instance.set_material_override(mat)
			
			add_child(mesh_instance)
			cable_segments.append(mesh_instance)
			
	for i in range(SEGMENT_COUNT):
		var seg_start = node_positions[i]
		var seg_end = node_positions[i+1]
		var segment = cable_segments[i]
		_align_cylinder(segment, seg_start, seg_end, CABLE_RADIUS)

func _align_cylinder(mesh_instance: MeshInstance3D, pos_a: Vector3, pos_b: Vector3, radius: float) -> void:
	var direction = pos_b - pos_a
	var length = direction.length()
	if length < 0.001:
		mesh_instance.visible = false
		return
	mesh_instance.visible = true
	
	mesh_instance.global_position = pos_a + direction * 0.5
	
	if mesh_instance.mesh is CylinderMesh:
		mesh_instance.mesh.height = length
		mesh_instance.mesh.top_radius = radius
		mesh_instance.mesh.bottom_radius = radius
		
	var y_axis = direction.normalized()
	var x_axis = Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.001:
		x_axis = Vector3.RIGHT.cross(y_axis)
	x_axis = x_axis.normalized()
	var z_axis = x_axis.cross(y_axis).normalized()
	
	var cylinder_basis = Basis(x_axis, y_axis, z_axis)
	mesh_instance.global_transform.basis = cylinder_basis

func _set_prompt(text: String, text_color: Color = Color.WHITE) -> void:
	if parent_scene:
		var label = parent_scene.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if label:
			label.text = text
			label.modulate = text_color

func _play_placing_sound() -> void:
	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _clear_cable() -> void:
	for segment in cable_segments:
		if is_instance_valid(segment):
			segment.queue_free()
	cable_segments.clear()

func _find_cable_start_node(root_node: Node) -> Node3D:
	if not root_node:
		return null
	if root_node is Node3D:
		var name_clean = root_node.name.to_upper().replace("_", " ").replace("-", " ").strip_edges()
		if name_clean == "CABLE START":
			return root_node
	for child in root_node.get_children():
		var found = _find_cable_start_node(child)
		if found:
			return found
	return null

func _get_cable_anchor_pos(primary_node: Node, fallback_node: Node, default_pos: Vector3) -> Vector3:
	var node = _find_cable_start_node(primary_node)
	if node:
		return node.global_position
	if primary_node and primary_node is Node3D and primary_node.is_inside_tree():
		return primary_node.global_position
		
	node = _find_cable_start_node(fallback_node)
	if node:
		return node.global_position
	if fallback_node and fallback_node is Node3D and fallback_node.is_inside_tree():
		return fallback_node.global_position
		
	return default_pos

func _get_tutorial_step(step_name: String) -> int:
	if not parent_scene:
		return -1
	if not "Step" in parent_scene:
		return -1
	var step_enum = parent_scene.get("Step")
	if step_enum and step_name in step_enum:
		return step_enum[step_name]
	return -1
