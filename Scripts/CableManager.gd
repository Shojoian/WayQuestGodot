# Scripts/CableManager.gd
class_name CableManager
extends Node3D

enum CableState {
	WAITING_CRIMP,    # Cable not crimped yet
	CABLE_HELD,       # Crimp successful, first end is held by the player (model attached to camera)
	CONNECTED_ROUTER, # First end is plugged into the Router. Cable stretches from Router to player's hand.
	CONNECTED_BOTH    # Both ends plugged in. Cable hangs naturally between Router and PC.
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
		router_node = parent_scene.get_node_or_null("Router")
		pc_port_node = parent_scene.get_node_or_null("SnapZone_EthernetPort")
		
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
	elif Global.is_rj45_crimped:
		transition_to_state(CableState.CABLE_HELD)
	else:
		transition_to_state(CableState.WAITING_CRIMP)

func _process(_delta: float) -> void:
	# 1. State-specific logic and trigger checks
	match current_state:
		CableState.WAITING_CRIMP:
			# Check if tester passed
			if Global.is_rj45_crimped:
				if not Global.is_tutorial_mode:
					transition_to_state(CableState.CABLE_HELD)
				
		CableState.CABLE_HELD:
			# Check distance to Router
			if player_body and router_node:
				var dist = player_body.global_position.distance_to(router_node.global_position)
				if dist < 5.0:
					var can_interact = true
					if Global.is_tutorial_mode:
						var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
						can_interact = (parent_scene.get("current_step") == step_router)
					if can_interact:
						_set_prompt("Press [E] to plug cable into Router")
						if (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E):
							interact_cable()
					else:
						_set_prompt("Wait for Ms. Sophie's instruction to wire the router.")
				else:
					var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
					if Global.is_tutorial_mode and parent_scene.get("current_step") != step_router:
						_set_prompt("Follow Ms. Sophie's instructions")
					else:
						_set_prompt("Walk to the Router with the RJ45 Cable")
					
		CableState.CONNECTED_ROUTER:
			# Draw the dynamic stretching cable from Router to player's hand
			_draw_stretching_cable()
			
			# Check distance to PC Casing ethernet port
			if player_body and pc_port_node:
				var dist = player_body.global_position.distance_to(pc_port_node.global_position)
				if dist < 5.0:
					var can_interact = true
					if Global.is_tutorial_mode:
						var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
						can_interact = (parent_scene.get("current_step") == step_pc)
					if can_interact:
						_set_prompt("Press [E] to plug cable into Motherboard")
						if (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E):
							interact_cable()
					else:
						_set_prompt("Wait for Ms. Sophie's instruction to wire the PC.")
				else:
					var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
					if Global.is_tutorial_mode and parent_scene.get("current_step") != step_pc:
						_set_prompt("Follow Ms. Sophie's instructions")
					else:
						_set_prompt("Walk to the Motherboard to plug in the other end")
					
		CableState.CONNECTED_BOTH:
			# Clear prompts once successfully wired
			pass

func interact_cable() -> bool:
	if current_state == CableState.CABLE_HELD:
		if player_body and router_node:
			var dist = player_body.global_position.distance_to(router_node.global_position)
			if dist < 5.0:
				var can_interact = true
				if Global.is_tutorial_mode:
					var step_router = _get_tutorial_step("CONNECT_ETHERNET_ROUTER")
					can_interact = (parent_scene.get("current_step") == step_router)
				if can_interact:
					_play_placing_sound()
					transition_to_state(CableState.CONNECTED_ROUTER)
					return true
	elif current_state == CableState.CONNECTED_ROUTER:
		if player_body and pc_port_node:
			var dist = player_body.global_position.distance_to(pc_port_node.global_position)
			if dist < 5.0:
				var can_interact = true
				if Global.is_tutorial_mode:
					var step_pc = _get_tutorial_step("CONNECT_ETHERNET_PC")
					can_interact = (parent_scene.get("current_step") == step_pc)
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
			_set_prompt("Walk to the back of the PC Casing")
			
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
			
			# Render beautiful static sagging curve between them
			_draw_static_sag_cable()
			
			_set_prompt("Internet Connected! Link speed: 1 Gbps.", Color.GREEN)
			
			# Trigger parent scene HUD/state updates
			if parent_scene and parent_scene.has_method("update_hud"):
				parent_scene.call("update_hud")

func _spawn_held_connector() -> void:
	_clear_held_connector()
	
	var rj45_scene = load("res://assets/TOOLS/RJ45_HAND.glb")
	if rj45_scene and player_camera:
		held_connector = rj45_scene.instantiate()
		player_camera.add_child(held_connector)
		_make_single_plug(held_connector)
		
		# Position to look like a first-person held item
		# Bottom right of view, pointing slightly forward, scaled to look natural
		held_connector.position = Vector3(0.2, -0.2, -0.4)
		held_connector.rotation_degrees = Vector3(15.0, -135.0, 10.0)
		held_connector.scale = Vector3(0.025, 0.025, 0.025)

func _clear_held_connector() -> void:
	if is_instance_valid(held_connector):
		held_connector.queue_free()
	held_connector = null

func _spawn_anchored_connector_router() -> void:
	if is_instance_valid(anchored_connector_router):
		return
		
	var rj45_scene = load("res://assets/RJ45 Assets/rj45.glb")
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	if rj45_scene and router_snap:
		anchored_connector_router = rj45_scene.instantiate()
		router_snap.add_child(anchored_connector_router)
		_make_single_plug(anchored_connector_router)
		
		# Shift the plug connector back (deeper into the socket) by 0.08m to look fully plugged in
		var router_out_dir = router_snap.global_transform.basis.z.normalized()
		anchored_connector_router.global_position = router_snap.global_position - router_out_dir * 0.08
		# Align horizontally by rotating 90 degrees around Z axis
		anchored_connector_router.global_transform.basis = router_snap.global_transform.basis.rotated(router_out_dir, deg_to_rad(90))
		anchored_connector_router.scale = Vector3(4.5, 4.5, 4.5)

func _spawn_anchored_connector_pc() -> void:
	if is_instance_valid(anchored_connector_pc):
		return
		
	var rj45_scene = load("res://assets/RJ45 Assets/rj45.glb")
	if rj45_scene and pc_port_node:
		anchored_connector_pc = rj45_scene.instantiate()
		pc_port_node.add_child(anchored_connector_pc)
		_make_single_plug(anchored_connector_pc)
		
		# Shift the plug connector back (deeper into the socket) by 0.08m to look fully plugged in
		var pc_out_dir = pc_port_node.global_transform.basis.z.normalized()
		anchored_connector_pc.global_position = pc_port_node.global_position - pc_out_dir * 0.08
		# Align horizontally by rotating 90 degrees around Z axis
		anchored_connector_pc.global_transform.basis = pc_port_node.global_transform.basis.rotated(pc_out_dir, deg_to_rad(90))
		anchored_connector_pc.scale = Vector3(4.5, 4.5, 4.5)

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
	
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	var router_out_dir = router_snap.global_transform.basis.z.normalized() if router_snap else Vector3.FORWARD
	var pc_out_dir = pc_port_node.global_transform.basis.z.normalized() if pc_port_node else Vector3.FORWARD
	
	if current_state == CableState.CONNECTED_ROUTER:
		p1 = p0 + router_out_dir * 0.4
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
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	if not router_snap or not is_instance_valid(held_connector):
		return
	var router_out_dir = router_snap.global_transform.basis.z.normalized()
	var default_router_pos = router_snap.global_position - router_out_dir * 0.02
	var start_pos = _get_cable_anchor_pos(anchored_connector_router, router_node, default_router_pos)
	var end_pos = _get_cable_anchor_pos(held_connector, player_camera, held_connector.global_position)
	var dist = start_pos.distance_to(end_pos)
	var target_length = dist * SLACK_FACTOR
	
	_initialize_catenary_nodes(start_pos, end_pos, target_length)
	_render_cable_from_nodes()

func _draw_static_sag_cable() -> void:
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	if not router_snap or not pc_port_node:
		return
	var router_out_dir = router_snap.global_transform.basis.z.normalized()
	var pc_out_dir = pc_port_node.global_transform.basis.z.normalized()
	var default_router_pos = router_snap.global_position - router_out_dir * 0.02
	var default_pc_pos = pc_port_node.global_position - pc_out_dir * 0.02
	var start_pos = _get_cable_anchor_pos(anchored_connector_router, router_node, default_router_pos)
	var end_pos = _get_cable_anchor_pos(anchored_connector_pc, pc_port_node, default_pc_pos)
	var dist = start_pos.distance_to(end_pos)
	var target_length = dist * SLACK_FACTOR
	
	_initialize_catenary_nodes(start_pos, end_pos, target_length)
	_render_cable_from_nodes()

func _physics_process(_delta: float) -> void:
	if current_state != CableState.CONNECTED_ROUTER and current_state != CableState.CONNECTED_BOTH:
		_clear_cable()
		return
		
	var start_pos = Vector3.ZERO
	var end_pos = Vector3.ZERO
	
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	var router_out_dir = router_snap.global_transform.basis.z.normalized() if router_snap else Vector3.FORWARD
	var default_router_pos = router_snap.global_position - router_out_dir * 0.02 if router_snap else Vector3.ZERO
	
	if current_state == CableState.CONNECTED_ROUTER:
		if not router_snap or not is_instance_valid(held_connector):
			return
		start_pos = _get_cable_anchor_pos(anchored_connector_router, router_node, default_router_pos)
		end_pos = _get_cable_anchor_pos(held_connector, player_camera, held_connector.global_position)
	elif current_state == CableState.CONNECTED_BOTH:
		if not router_snap or not pc_port_node:
			return
		var pc_out_dir = pc_port_node.global_transform.basis.z.normalized()
		var default_pc_pos = pc_port_node.global_position - pc_out_dir * 0.02
		start_pos = _get_cable_anchor_pos(anchored_connector_router, router_node, default_router_pos)
		end_pos = _get_cable_anchor_pos(anchored_connector_pc, pc_port_node, default_pc_pos)
		
	var dist = start_pos.distance_to(end_pos)
	var target_length = dist * SLACK_FACTOR
	
	node_positions = _calculate_catenary_points(start_pos, end_pos, target_length, SEGMENT_COUNT)
	
	# Render the cable mesh based on node positions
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
	node = _find_cable_start_node(fallback_node)
	if node:
		return node.global_position
	if fallback_node:
		node = _find_cable_start_node(fallback_node.get_parent())
		if node:
			return node.global_position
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
