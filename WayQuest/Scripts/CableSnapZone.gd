# Scripts/CableSnapZone.gd
class_name CableSnapZone
extends Area3D

@export var port_type: String = "PC" # "PC" or "Router"
var port_connected: bool = false
var connector_instance: Node3D = null

func _ready() -> void:
	add_to_group("snap_zones")
	
	# Configure collision settings for direct raycast targeting
	# Layer 5 (collision layer mask 16) is used for crosshair raycasts
	collision_layer = 16
	collision_mask = 0
	
	# Enable raycast picking
	input_ray_pickable = true
	
	# Connect signals using strictly typed syntax
	area_entered.connect(_on_area_entered)
	
	# Ensure the collision shape is enabled
	var col_shape = get_node_or_null("CollisionShape3D")
	if col_shape:
		col_shape.disabled = false
	else:
		printerr("[CableSnapZone] Warning: CollisionShape3D node not found on ready!")

func _on_area_entered(_area: Area3D) -> void:
	# If a draggable component enters, we could play a subtle visual cue or hover effect
	pass

func try_snap_component(body: Node3D) -> bool:
	if port_connected:
		print("[CableSnapZone] Port already connected.")
		return false
		
	if not body or not body.has_method("get_component_data"):
		print("[CableSnapZone] Invalid body or missing component data method.")
		return false
		
	var data = body.call("get_component_data")
	if not data:
		print("[CableSnapZone] No component data found on body.")
		return false
		
	# Accept both the first end and second end of the RJ45 Cable
	if data.part_name != "RJ45 Cable" and data.part_name != "RJ45 Cable (Second End)":
		print("[CableSnapZone] Part name mismatch: expected RJ45 Cable, got: ", data.part_name)
		return false
		
	print("[CableSnapZone] Connecting RJ45 Cable end to ", port_type, " port...")
	
	# Lock the component so it cannot be dragged during snapping/tweening
	if body.has_method("set_drag_locked"):
		body.call("set_drag_locked", true)
		
	# Disable this snap zone so it doesn't accept further snaps
	var col_shape = get_node_or_null("CollisionShape3D")
	if col_shape:
		col_shape.disabled = true
		
	port_connected = true
	
	# Instantiate a 3D RJ45 connector at this port
	var rj45_scene = load("res://assets/RJ45 Assets/rj45.glb")
	if rj45_scene:
		connector_instance = rj45_scene.instantiate()
		add_child(connector_instance)
		
		# Hide the extra cable meshes and second plug of the rj45.glb instance
		var cable_mesh = connector_instance.get_node_or_null("Node_0/Assembly-41/Geom3D_006")
		if cable_mesh:
			cable_mesh.visible = false
		var plug2 = connector_instance.get_node_or_null("Node_0/Assembly-41/Network-cable-plug_1")
		if plug2:
			plug2.visible = false
			
		var out_dir = global_transform.basis.z.normalized()
		connector_instance.global_position = global_position - out_dir * 0.08
		# Align horizontally by rotating 90 degrees around Z axis
		connector_instance.global_transform.basis = global_transform.basis.rotated(out_dir, deg_to_rad(90))
		connector_instance.scale = Vector3(4.5, 4.5, 4.5)
	else:
		printerr("[CableSnapZone] Failed to load RJ45 GLB model!")
		
	# Tween the held body to the snap position and then free it
	var out_dir_snap = global_transform.basis.z.normalized()
	var snap_target_pos = global_position - out_dir_snap * 0.08
	var tween = create_tween().set_parallel(true)
	tween.tween_property(body, "global_position", snap_target_pos, 0.25)
	tween.tween_property(body, "global_transform:basis", global_transform.basis, 0.25)
	
	_handle_snapped_completion(tween, body)
	return true

func _handle_snapped_completion(tween: Tween, body: Node3D) -> void:
	await tween.finished
	if not is_inside_tree() or not get_tree():
		return
	if is_instance_valid(body):
		body.queue_free()
		
	# Trigger PCAssemblyScene callbacks
	var main_scene = get_tree().current_scene
	if not main_scene or not main_scene.has_method("_on_cable_port_snapped"):
		var parent_node = get_parent()
		while parent_node:
			if parent_node.has_method("_on_cable_port_snapped"):
				main_scene = parent_node
				break
			parent_node = parent_node.get_parent()
			
	if main_scene and main_scene.has_method("_on_cable_port_snapped"):
		main_scene.call("_on_cable_port_snapped", port_type)
