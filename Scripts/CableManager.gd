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
const CABLE_RADIUS = 0.008 # Realistic LAN cable radius (8mm)
const SEGMENT_COUNT = 24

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
				transition_to_state(CableState.CABLE_HELD)
				
		CableState.CABLE_HELD:
			# Check distance to Router
			if player_body and router_node:
				var dist = player_body.global_position.distance_to(router_node.global_position)
				if dist < 5.0:
					_set_prompt("Press [E] to plug cable into Router")
					if (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E):
						_play_placing_sound()
						transition_to_state(CableState.CONNECTED_ROUTER)
				else:
					_set_prompt("Walk to the Router with the RJ45 Cable")
					
		CableState.CONNECTED_ROUTER:
			# Draw the dynamic stretching cable from Router to player's hand
			_draw_stretching_cable()
			
			# Check distance to PC Casing ethernet port
			if player_body and pc_port_node:
				var dist = player_body.global_position.distance_to(pc_port_node.global_position)
				if dist < 5.0:
					_set_prompt("Press [E] to plug cable into Motherboard")
					if (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E):
						_play_placing_sound()
						transition_to_state(CableState.CONNECTED_BOTH)
				else:
					_set_prompt("Walk to the Motherboard to plug in the other end")
					
		CableState.CONNECTED_BOTH:
			# Clear prompts once successfully wired
			pass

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
	
	var rj45_scene = load("res://assets/RJ45 Assets/rj45.glb")
	if rj45_scene and player_camera:
		held_connector = rj45_scene.instantiate()
		player_camera.add_child(held_connector)
		_make_single_plug(held_connector)
		
		# Position to look like a first-person held item
		# Bottom right of view, pointing slightly forward
		held_connector.position = Vector3(0.18, -0.22, -0.45)
		held_connector.rotation_degrees = Vector3(10.0, -160.0, 15.0)
		held_connector.scale = Vector3(1.2, 1.2, 1.2)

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
		anchored_connector_router.global_transform.basis = router_snap.global_transform.basis
		anchored_connector_router.scale = Vector3(1.5, 1.5, 1.5)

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
		anchored_connector_pc.global_transform.basis = pc_port_node.global_transform.basis
		anchored_connector_pc.scale = Vector3(1.5, 1.5, 1.5)

func _make_single_plug(connector: Node3D) -> void:
	if not is_instance_valid(connector):
		return
	var cable_mesh = connector.get_node_or_null("Node_0/Assembly-41/Geom3D_006")
	if cable_mesh:
		cable_mesh.visible = false
	var plug2 = connector.get_node_or_null("Node_0/Assembly-41/Network-cable-plug_1")
	if plug2:
		plug2.visible = false

func _draw_stretching_cable() -> void:
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	if not router_snap or not is_instance_valid(held_connector):
		return
		
	# Router out direction (points straight out from router socket)
	var router_out_dir = router_snap.global_transform.basis.z.normalized()
	
	# Start wire at the back of the plugged-in RJ45 connector
	# (Since the plug is pushed back by 0.08m, its back aligns exactly with the socket mouth/origin)
	var start_pos = router_snap.global_position
	# Find global position of held connector in hand
	var end_pos = held_connector.global_position
	
	# Cable comes straight out of the router by 0.4 meters, then dips naturally to player's hand
	var p0 = start_pos
	var p3 = end_pos
	var p1 = p0 + router_out_dir * 0.4
	var p2 = p3 + Vector3(0, -0.6, 0)
	
	_render_cable_bezier(p0, p1, p2, p3)

func _draw_static_sag_cable() -> void:
	var router_snap = parent_scene.get("snap_zone_router") if parent_scene else null
	if not router_snap or not pc_port_node:
		return
		
	var router_out_dir = router_snap.global_transform.basis.z.normalized()
	var pc_out_dir = pc_port_node.global_transform.basis.z.normalized()
	
	# Start and end wire at the back of both plugged-in RJ45 connectors
	# (Since both plugs are pushed back by 0.08m, their backs align exactly with the socket mouths/origins)
	var start_pos = router_snap.global_position
	var end_pos = pc_port_node.global_position
	
	var p0 = start_pos
	var p3 = end_pos
	
	# Push control points straight out from the sockets to prevent clipping and add a beautiful natural sag dip
	var p1 = p0 + router_out_dir * 0.5 + Vector3(0, -0.3, 0)
	var p2 = p3 + pc_out_dir * 0.5 + Vector3(0, -0.3, 0)
	
	_render_cable_bezier(p0, p1, p2, p3)

func _render_cable_bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3) -> void:
	# Clear old segment meshes
	for segment in cable_segments:
		if is_instance_valid(segment):
			segment.queue_free()
	cable_segments.clear()
	
	var points = []
	for i in range(SEGMENT_COUNT + 1):
		var t = float(i) / SEGMENT_COUNT
		var pt = _evaluate_bezier(p0, p1, p2, p3, t)
		points.append(pt)
		
	# Draw segments
	for i in range(SEGMENT_COUNT):
		var seg_start = points[i]
		var seg_end = points[i+1]
		
		var mesh_instance = MeshInstance3D.new()
		var cyl_mesh = CylinderMesh.new()
		cyl_mesh.radial_segments = 8
		cyl_mesh.rings = 1
		mesh_instance.mesh = cyl_mesh
		
		# Vibrant solid blue rubber material override
		var mat = StandardMaterial3D.new()
		mat.albedo_color = CABLE_COLOR
		mat.roughness = 0.3
		mat.metallic = 0.1
		mesh_instance.set_material_override(mat)
		
		add_child(mesh_instance)
		cable_segments.append(mesh_instance)
		
		_align_cylinder(mesh_instance, seg_start, seg_end, CABLE_RADIUS)

func _evaluate_bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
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
