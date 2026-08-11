# Scripts/DraggableComponent.gd
class_name DraggableComponent
extends Area3D

@export var component_data: PCComponentData

var is_dragging: bool = false
var is_returning: bool = false
var drag_distance: float = 1.2

var start_position: Vector3
var start_rotation: Vector3

var drag_locked: bool = false

# Touch tracking for mobile gestures
var touch_start_pos: Vector2 = Vector2.ZERO
var touch_started: bool = false

# The offset vector to center the visual mesh relative to the Area3D origin
var visual_offset: Vector3 = Vector3.ZERO

# Defer snap click checks to physics_process to avoid query blocks during input stage
var pending_snap_click: bool = false
var snap_click_pos = null

func _ready() -> void:
	input_ray_pickable = true
	input_event.connect(_on_input_event)
	
	# Disable physics interpolation to prevent a 1-frame latency/jitter during manual dragging
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF

func get_component_data() -> PCComponentData:
	return component_data

func set_drag_locked(locked: bool) -> void:
	drag_locked = locked
	if locked:
		is_dragging = false

func _on_input_event(_camera: Node, event: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if drag_locked or is_returning:
		return
		
	# Spawning and equipping is handled by number keys, keeping this click handler as fallback
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if not is_dragging:
			start_drag()

func start_drag() -> void:
	is_dragging = true
	start_position = global_position
	start_rotation = global_rotation
	pending_snap_click = false
	touch_started = false

func _unhandled_input(event: InputEvent) -> void:
	if not is_dragging:
		return
		
	if Global.is_mobile:
		if event is InputEventScreenTouch:
			if event.pressed:
				touch_start_pos = event.position
				touch_started = true
			else:
				if touch_started:
					var total_move = event.position.distance_to(touch_start_pos)
					touch_started = false
					if total_move < 15.0:
						pending_snap_click = true
						snap_click_pos = event.position
	else:
		# Left click schedules a snap placement check in the next physics frame
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			pending_snap_click = true
			snap_click_pos = event.position

func _physics_process(_delta: float) -> void:
	if pending_snap_click:
		pending_snap_click = false
		try_placement_snap(snap_click_pos)

func _process(_delta: float) -> void:
	# Keep the held component locked directly to the camera's center forward POV
	if is_dragging:
		var camera := get_viewport().get_camera_3d()
		if camera:
			var cam_forward = -camera.global_transform.basis.z.normalized()
			global_position = camera.global_position + (cam_forward * drag_distance)
			# Align the component's rotation to match the camera's orientation
			global_transform.basis = camera.global_transform.basis

func try_placement_snap(custom_screen_pos = null) -> void:
	var did_snap := false
	var camera := get_viewport().get_camera_3d()
	if camera:
		var target_pos: Vector2
		if custom_screen_pos != null:
			target_pos = custom_screen_pos
		elif Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED or Global.is_mobile:
			target_pos = get_viewport().size / 2.0
		else:
			target_pos = get_viewport().get_mouse_position()
			
		var ray_origin := camera.project_ray_origin(target_pos)
		var ray_dir := camera.project_ray_normal(target_pos)
		
		# Log active snap zones state
		if not is_inside_tree() or not get_tree():
			return
		var snap_zones = get_tree().get_nodes_in_group("snap_zones")
		print("[SNAP DEBUG] --- Click Snap Check ---")
		print("[SNAP DEBUG] Target Screen Pos: ", target_pos)
		print("[SNAP DEBUG] Ray Origin: ", ray_origin, " Ray Dir: ", ray_dir)
		for zone in snap_zones:
			var col_shape = zone.get_node_or_null("CollisionShape3D")
			var disabled = col_shape.disabled if col_shape else true
			var box_size = Vector3.ZERO
			if col_shape and col_shape.shape is BoxShape3D:
				box_size = col_shape.shape.size
			print("[SNAP DEBUG] Zone: ", zone.name, " Layer: ", zone.collision_layer, " Pos: ", zone.global_position, " Enabled: ", not disabled, " Size: ", box_size)
		
		# Perform a physics raycast query targeting layer 5 (collision mask 16) where SnapZones reside
		# Use 1000.0 meters raycast range to support snapping from any distance in the room
		var space_state = camera.get_world_3d().direct_space_state
		var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + (ray_dir * 1000.0))
		query.collide_with_areas = true
		query.collide_with_bodies = false
		query.collision_mask = 16 # Target ONLY the SnapZones
		query.exclude = [self] # Exclude the held part so it doesn't block the ray
		
		var result = space_state.intersect_ray(query)
		print("[SNAP DEBUG] Raycast Result: ", result)
		if result and result.collider:
			var zone = result.collider
			print("[SNAP DEBUG] Hit zone: ", zone.name)
			if zone.has_method("try_snap_component"):
				if zone.call("try_snap_component", self):
					did_snap = true
					print("[SNAP DEBUG] Snap Succeeded via Raycast!")
				else:
					print("[SNAP DEBUG] Snap Failed (method returned false).")
					
		# Fail-safe Fallback: Angle-based check to bypass stretched screen/raycast bugs
		if not did_snap and component_data:
			var cam_forward = -camera.global_transform.basis.z.normalized()
			for zone in snap_zones:
				var col_shape = zone.get_node_or_null("CollisionShape3D")
				var is_enabled = not col_shape.disabled if col_shape else false
				if is_enabled and zone.get("part_name") == component_data.part_name:
					var to_zone = (zone.global_position - camera.global_position).normalized()
					var dot_prod = cam_forward.dot(to_zone)
					print("[SNAP DEBUG] Fail-safe Check - Zone: ", zone.name, " Dot Product: ", dot_prod)
					# dot product of 0.82 corresponds to a ~35 degree cone
					if dot_prod > 0.82:
						print("[SNAP DEBUG] Fail-safe Triggered! Snapping component...")
						if zone.has_method("try_snap_component"):
							if zone.call("try_snap_component", self):
								did_snap = true
								print("[SNAP DEBUG] Snap Succeeded via Fail-safe!")
								break
					
	# Secondary Fallback: Use standard physics area overlaps (critical for headless tests)
	if not did_snap:
		var overlapping_areas := get_overlapping_areas()
		for area in overlapping_areas:
			if area.has_method("try_snap_component"):
				if area.call("try_snap_component", self):
					did_snap = true
					break
					
	if did_snap:
		is_dragging = false
