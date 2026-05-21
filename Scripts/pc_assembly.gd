# Scripts/pc_assembly.gd
extends Node3D

const DraggableComponent = preload("res://Scripts/DraggableComponent.gd")

@export var debug_mode: bool = false

var parts_map: Dictionary = {}
var is_assembly_mode: bool = false
var original_camera_transform: Transform3D
var original_player_transform: Transform3D

# Movement settings
@export var speed: float = 4.0
@export var sensitivity: float = 0.003

@onready var player_body: CharacterBody3D = $PlayerBody
@onready var player_camera: Camera3D = $PlayerBody/Camera3D

var _state_manager = null
func get_state_manager():
	if not _state_manager:
		var main_loop = Engine.get_main_loop()
		if main_loop and main_loop.root:
			_state_manager = main_loop.root.get_node_or_null("AssemblyStateManager")
	return _state_manager

var is_near_chair: bool = false
@onready var chair_area: Area3D = $"hay cher"

var is_near_rj45: bool = false
var is_crimping_mode: bool = false
var active_crimping_game: Node = null
@onready var rj45_area: Area3D = $rj45

var spawn_positions: Array[Vector3] = [
	Vector3(-8.5, 4.4, -11.5),
	Vector3(-8.0, 4.4, -11.5),
	Vector3(-7.5, 4.4, -11.5),
	Vector3(-7.0, 4.4, -11.5),
	Vector3(-6.5, 4.4, -11.5),
	Vector3(-6.0, 4.4, -11.5),
	Vector3(-5.5, 4.4, -11.5),
	Vector3(-5.0, 4.4, -11.5)
]

func _ready() -> void:
	# Enable mouse capture for room exploration
	if DisplayServer.get_name() != "headless":
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		
	# Set up ReturnButton
	var return_btn = get_node_or_null("UI/ReturnButton")
	if return_btn and return_btn is Button:
		return_btn.pressed.connect(_on_return_button_pressed)
		
	_initialize_pc_case()
	
	# Explicitly call clear_all_holograms to disable all collision shapes initially
	clear_all_holograms()
	
	if chair_area:
		# Add a collision shape programmatically so it can detect the player
		var col_shape = CollisionShape3D.new()
		var box = BoxShape3D.new()
		box.size = Vector3(2.0, 2.0, 2.0) # A 2x2x2 meter trigger area around the chair
		col_shape.shape = box
		chair_area.add_child(col_shape)
		
		# Connect signals
		chair_area.body_entered.connect(_on_chair_body_entered)
		chair_area.body_exited.connect(_on_chair_body_exited)

	if rj45_area:
		rj45_area.body_entered.connect(_on_rj45_body_entered)
		rj45_area.body_exited.connect(_on_rj45_body_exited)
	
	# Automatically generate solid collisions for the room's walls and floor
	var room_node = get_node_or_null("schoolroom1")
	if room_node:
		_generate_collisions_recursive(room_node)
	
	# Auto-populate the inventory with all parts if it is empty so the player already has them
	var sm = get_state_manager()
	if sm and sm.inventory.is_empty():
		_prepopulate_inventory_for_testing()
			
	# In headless mode (testing), spawn all draggables right away
	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	update_hud()

func _on_chair_body_entered(body: Node3D) -> void:
	if body == player_body:
		is_near_chair = true

func _on_chair_body_exited(body: Node3D) -> void:
	if body == player_body:
		is_near_chair = false

func _generate_collisions_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		# Automatically generate static collision for the environment mesh
		node.create_trimesh_collision()
	for child in node.get_children():
		_generate_collisions_recursive(child)

func _get_global_scale_recursive(node: Node3D) -> Vector3:
	var s = node.scale
	var p = node.get_parent()
	while p and p is Node3D:
		s *= p.scale
		p = p.get_parent()
	return s

func _initialize_pc_case() -> void:
	var glb_path := "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
	var pc_scene = load(glb_path)
	if not pc_scene:
		print("ERROR: Failed to load PC GLB model at: ", glb_path)
		return
		
	var pc_model = pc_scene.instantiate()
	
	# Apply scale to make it fit realistically on the table
	pc_model.scale = Vector3(0.5, 0.5, 0.5)
	
	# Apply missing textures programmatically
	_apply_textures(pc_model)
	
	$AssemblyArea.add_child(pc_model)
	
	# Map English part names to Spanish GLB node names
	var part_glb_mappings: Dictionary = {
		"Motherboard": "Placa",
		"CPU": "Microprocesador",
		"CPUCooler": "DisipadorConVentilador",
		"RAM_000": "RAM_000",
		"RAM_001": "RAM_001",
		"PSU": "FuenteDePoderATX",
		"SSD": "SSD",
		"HDD": "HDD",
		"CasePanel": "TapaCase"
	}
	for english_name in part_glb_mappings:
		var glb_node_name = part_glb_mappings[english_name]
		var found = _find_node_recursive(pc_model, glb_node_name)
		if found:
			found.name = english_name
			parts_map[english_name] = found
			
	# Programmatically create SnapZones for each part
	var sm = get_state_manager()
	for pname in parts_map:
		var part_node: Node3D = parts_map[pname]
		var parent = part_node.get_parent()
		if not parent:
			continue
			
		# Check if snap zone already exists
		var snap_zone_name: String = "SnapZone_" + pname
		if parent.has_node(snap_zone_name):
			continue
			
		var snap_zone := Area3D.new()
		snap_zone.name = snap_zone_name
		snap_zone.set_script(load("res://Scripts/SnapZone.gd"))
		snap_zone.set("part_name", pname)
		
		# Set specific collision settings for direct raycast targeting
		snap_zone.collision_layer = 16 # Layer 5 (for crosshair raycasts)
		snap_zone.collision_mask = 0
		
		# Align SnapZone transform with the target node's transform
		snap_zone.transform = part_node.transform
		
		# Add to tree
		parent.add_child(snap_zone)
		
		# Calculate exact scale recursively to get accurate size in meters
		var g_scale = _get_global_scale_recursive(part_node)
		
		# Calculate the AABB of the target part mesh in local space
		var aabb = _get_aabb_recursive(part_node)
		var center = aabb.get_center()
		
		# Create a BoxShape3D
		var col_shape := CollisionShape3D.new()
		col_shape.name = "CollisionShape3D" # Explicitly name the shape node so SnapZone can fetch it
		var box := BoxShape3D.new()
		col_shape.shape = box
		
		# Position the box collider at the local center of the mesh AABB
		col_shape.position = center
		
		# Ensure box collider has a minimum thickness of 0.1m (10cm) in all axes globally
		var min_local_size = Vector3(
			0.1 / max(g_scale.x, 0.001),
			0.1 / max(g_scale.y, 0.001),
			0.1 / max(g_scale.z, 0.001)
		)
		
		var box_size = aabb.size
		box_size.x = max(box_size.x, min_local_size.x)
		box_size.y = max(box_size.y, min_local_size.y)
		box_size.z = max(box_size.z, min_local_size.z)
		box.size = box_size
		
		snap_zone.add_child(col_shape)
		
		# Set initial visibility of target mesh
		if sm:
			part_node.visible = sm.is_part_installed(pname)

func _apply_textures(node: Node) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_active_material(i)
			if mat and mat is BaseMaterial3D:
				var dup_mat = mat.duplicate() as BaseMaterial3D
				var mat_name = mat.resource_name
				var tex_path := ""
				var normal_path := ""
				
				if "Pantalla" in mat_name:
					tex_path = "res://assets/computer-parts/textures/PantallaTexture.png"
				elif "ElementosEstaticos" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeElementosEstaticos.png"
				elif "TapaCase" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeTapaCase.png"
				elif "HDDSSD" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeHDDySSD.png"
				elif "GT_MemoriaRAM" in mat_name or "RAM" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeRam.png"
					normal_path = "res://assets/computer-parts/textures/RAM_NM.png"
				elif "MOBO" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeMOBO.png"
					normal_path = "res://assets/computer-parts/textures/MOBO_NM.png"
				elif "Pines" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakePines.png"
				elif "SlotsConPines" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsConPines.png"
				elif "SlotCPU" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotCPU.png"
				elif "SlotBateria" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeBateria.png"
				elif "PuertosTraseros" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakePuertosTraseros.png"
				elif "Toroides" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeToroides.png"
				elif "SlotsRAM_SATA_Poder" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsRAM_SATA_Poder.png"
				elif "SlotsConRanuras" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsConRanuras.png"
				elif "Disipadores" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeDisipadores.png"
				elif "Condensadores" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeCondensadores.png"
				elif "ElementosCircuiteria" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeElementosCircuiteria.png"
				elif "FuenteDePoderATX" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeFuenteDePoder.png"
				elif "DisipadorConVentilador" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeDisipadorConVentilador.png"
				elif "Micro" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeMicro.png"
					normal_path = "res://assets/computer-parts/textures/Micro_NM.png"
				
				if tex_path != "":
					var tex = load(tex_path)
					if tex:
						dup_mat.albedo_texture = tex
				if normal_path != "":
					var nrm = load(normal_path)
					if nrm:
						dup_mat.normal_enabled = true
						dup_mat.normal_texture = nrm
						
				node.set_surface_override_material(i, dup_mat)
				
	for child in node.get_children():
		_apply_textures(child)

func _find_node_recursive(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for child in node.get_children():
		var res = _find_node_recursive(child, target_name)
		if res:
			return res
	return null

func _prepopulate_inventory_for_testing() -> void:
	var parts := [
		{"name": "Motherboard", "type": "Motherboard", "deps": []},
		{"name": "CPU", "type": "CPU", "deps": ["Motherboard"]},
		{"name": "CPUCooler", "type": "Cooler", "deps": ["CPU"]},
		{"name": "RAM_000", "type": "RAM", "deps": ["Motherboard"]},
		{"name": "RAM_001", "type": "RAM", "deps": ["Motherboard"]},
		{"name": "PSU", "type": "PSU", "deps": ["Motherboard"]},
		{"name": "SSD", "type": "Storage", "deps": ["Motherboard"]},
		{"name": "HDD", "type": "Storage", "deps": ["Motherboard"]},
		{"name": "CasePanel", "type": "CasePanel", "deps": ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]}
	]
	
	var sm = get_state_manager()
	if sm:
		for p in parts:
			var data = PCComponentData.new()
			data.part_name = p["name"]
			data.part_type = p["type"]
			var deps: Array[String] = []
			for d in p["deps"]:
				deps.append(d)
			data.required_dependencies = deps
			sm.add_to_inventory(data)

func _get_aabb_recursive(node: Node) -> AABB:
	var aabb := AABB()
	var first := true
	
	if node is MeshInstance3D and node.mesh:
		aabb = node.get_aabb()
		first = false
		
	for child in node.get_children():
		if child is Node3D:
			var child_aabb = _get_aabb_recursive(child)
			child_aabb = child.transform * child_aabb
			if first:
				aabb = child_aabb
				first = false
			else:
				aabb = aabb.merge(child_aabb)
				
	return aabb

func _set_visible_recursive(node: Node, is_visible: bool) -> void:
	if node is CanvasItem or node is Node3D:
		node.visible = is_visible
	for child in node.get_children():
		_set_visible_recursive(child, is_visible)

func _spawn_all_draggables_for_headless() -> void:
	# Clear old draggables first
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	var sm = get_state_manager()
	if not sm:
		return
		
	var index := 0
	for data in sm.inventory:
		var part_name = data.part_name
		if sm.is_part_installed(part_name):
			continue
			
		var drag_comp: Area3D = DraggableComponent.new()
		drag_comp.name = "Draggable_" + part_name
		drag_comp.component_data = data
		
		# Duplicate visual mesh
		var target_node = parts_map.get(part_name)
		if target_node:
			var mesh_dup = target_node.duplicate()
			_set_visible_recursive(mesh_dup, true)
			mesh_dup.transform = Transform3D.IDENTITY
			mesh_dup.scale = target_node.global_transform.basis.get_scale()
			
			# Center visual mesh around draggable origin, factoring in local scaling
			var aabb = _get_aabb_recursive(mesh_dup)
			var center = aabb.get_center()
			drag_comp.visual_offset = center
			mesh_dup.position = -center * mesh_dup.scale
			
			drag_comp.add_child(mesh_dup)
			
			var col_shape := CollisionShape3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = 0.5
			col_shape.shape = sphere
			drag_comp.add_child(col_shape)
			
		# Position on table
		if index < spawn_positions.size():
			drag_comp.position = spawn_positions[index]
		else:
			drag_comp.position = Vector3(-7.0 + (index * 0.5), 4.4, -11.5)
			
		add_child(drag_comp)
		index += 1

func _spawn_single_draggable(data: PCComponentData) -> void:
	# Clear any existing draggable on the table
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	var drag_comp: Area3D = DraggableComponent.new()
	drag_comp.name = "Draggable_" + data.part_name
	drag_comp.component_data = data
	
	# Duplicate visual mesh
	var target_node = parts_map.get(data.part_name)
	if target_node:
		var mesh_dup = target_node.duplicate()
		_set_visible_recursive(mesh_dup, true)
		mesh_dup.transform = Transform3D.IDENTITY
		mesh_dup.scale = target_node.global_transform.basis.get_scale()
		
		# Center visual mesh around draggable origin, factoring in local scaling
		var aabb = _get_aabb_recursive(mesh_dup)
		var center = aabb.get_center()
		drag_comp.visual_offset = center
		
		# Offset the visual representation to the bottom-center of the viewport (held-item view)
		# While keeping the draggable physics collider centered on the crosshair.
		# Apply a strong forward tilt (looking down at the part in hands) with standard left/right rotation
		# to align perfectly with the player's chest/view height.
		var held_offset = Vector3(0.0, -0.36, -0.15)
		mesh_dup.position = -center * mesh_dup.scale + held_offset
		mesh_dup.rotation_degrees = Vector3(25.0, -15.0, 5.0)
		
		drag_comp.add_child(mesh_dup)
		
		var col_shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.5
		col_shape.shape = sphere
		drag_comp.add_child(col_shape)
		
	# Spawn dynamically directly in front of the player's active viewport/camera
	var camera = player_camera
	if camera:
		var cam_forward = -camera.global_transform.basis.z.normalized()
		var spawn_pos = camera.global_position + (cam_forward * 1.2)
		drag_comp.position = spawn_pos
	else:
		# Fallback if no camera
		var area_transform = $AssemblyArea.global_transform.orthonormalized()
		var spawn_pos = area_transform * Vector3(0.8, -0.4, -0.9)
		drag_comp.position = spawn_pos
	
	add_child(drag_comp)
	
	# Enable glowing hologram for the corresponding snap zone in the case
	var snap_zones = get_tree().get_nodes_in_group("snap_zones")
	for zone in snap_zones:
		if zone.has_method("set_hologram_visible"):
			zone.call("set_hologram_visible", zone.part_name == data.part_name)
			
	# Automatically trigger dragging mode upon spawn so player is instantly "holding" it
	drag_comp.start_drag()

func clear_all_holograms() -> void:
	var snap_zones = get_tree().get_nodes_in_group("snap_zones")
	for zone in snap_zones:
		if zone.has_method("set_hologram_visible"):
			zone.call("set_hologram_visible", false)

func _on_view_cpu_pressed() -> void:
	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	
	if DisplayServer.get_name() != "headless":
		is_assembly_mode = true
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		original_camera_transform = player_camera.transform
		
		# Position camera closer to CPU socket on the motherboard
		var cpu_node = parts_map.get("CPU")
		if cpu_node:
			var tween = create_tween().set_parallel(true)
			
			var area_transform = $AssemblyArea.global_transform.orthonormalized()
			var local_x = area_transform.basis.x.normalized()
			var local_y = area_transform.basis.y.normalized()
			# Move 0.6 units in front of the CPU (out of the open side) and 0.2 units up
			var target_pos = cpu_node.global_position + (local_x * 0.6) + (local_y * 0.2)
			
			tween.tween_property(player_camera, "global_position", target_pos, 0.6).set_trans(Tween.TRANS_SINE)
			
			var temp_transform := Transform3D.IDENTITY
			temp_transform.origin = target_pos
			var target_transform = temp_transform.looking_at(cpu_node.global_position, Vector3.UP)
			tween.tween_property(player_camera, "global_transform:basis", target_transform.basis, 0.6).set_trans(Tween.TRANS_SINE)
			
	update_hud()

func _on_part_snapped(part_name: String) -> void:
	print("Part successfully snapped: ", part_name)
	clear_all_holograms()
	update_hud()

func update_hud() -> void:
	var sm = get_state_manager()
	if not sm:
		return
		
	# Toggle left panel visibility based on whether we are in assembly mode (sitting down)
	var panel = get_node_or_null("UI/Panel")
	if panel:
		panel.visible = is_assembly_mode
		
	var scroll_container = get_node_or_null("UI/ScrollContainer")
	if scroll_container:
		scroll_container.visible = is_assembly_mode

	var parts_list = get_node_or_null("UI/Crosshair/PartsList")
	if parts_list:
		parts_list.visible = is_assembly_mode
		for child in parts_list.get_children():
			child.queue_free()
			
		if is_assembly_mode:
			var key_num := 1
			for data in sm.inventory:
				var is_installed = sm.is_part_installed(data.part_name)
				var deps_met = sm.are_dependencies_met(data.required_dependencies)
				
				var btn := Button.new()
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				
				var prefix := "[%d] " % key_num
				key_num += 1
				
				if is_installed:
					btn.text = prefix + "✓ %s" % data.part_name
					btn.disabled = true
					btn.modulate = Color(0.4, 1.0, 0.5) # Light Green
				elif not deps_met:
					btn.text = prefix + "🔒 %s" % data.part_name
					btn.disabled = true
					btn.modulate = Color(0.5, 0.5, 0.5) # Grayed out
				else:
					btn.text = prefix + "📦 %s" % data.part_name
					btn.disabled = false
					btn.modulate = Color(1.0, 0.9, 0.6) # Highlighted yellow-ish
					
					# Connect button click to spawn the draggable component
					btn.pressed.connect(func():
						_spawn_single_draggable(data)
					)
					
				parts_list.add_child(btn)
			
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		var next_part := ""
		for data in sm.inventory:
			if not sm.is_part_installed(data.part_name):
				if sm.are_dependencies_met(data.required_dependencies):
					next_part = data.part_name
					break
		if next_part != "":
			status_label.text = "Install the %s next." % next_part
		else:
			status_label.text = "All parts installed successfully!"

func _on_rj45_body_entered(body: Node3D) -> void:
	if body == player_body:
		is_near_rj45 = true

func _on_rj45_body_exited(body: Node3D) -> void:
	if body == player_body:
		is_near_rj45 = false

func enter_crimping_mode() -> void:
	is_crimping_mode = true
	player_body.velocity = Vector3.ZERO
	original_player_transform = player_body.global_transform
	original_camera_transform = player_camera.transform

	# Lower the player's Y by ~0.6 units from their current standing position
	var sit_pos = player_body.global_position + Vector3(0, -0.6, 0)

	# Target rotation around Y to face positive X axis (-PI / 2 radians)
	var target_y_rot = -PI / 2
	# Ensure the angle wraps to take the shortest path
	target_y_rot = player_body.rotation.y + wrapf(target_y_rot - player_body.rotation.y, -PI, PI)

	var tween = create_tween().set_parallel(true)
	
	# 1. Look towards positive X axis (starts immediately, duration 0.6s)
	tween.tween_property(player_body, "rotation:y", target_y_rot, 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	# 2. Lower height (sit down) (starts at 0.25s, duration 0.6s)
	tween.tween_property(player_body, "global_position", sit_pos, 0.6)\
		.set_delay(0.25)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	# 3. Look down more (starts at 0.5s, duration 0.5s)
	tween.tween_property(player_camera, "rotation:x", -1.15, 0.5)\
		.set_delay(0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	# Make mouse cursor visible so player can drag/crimp wires
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	$UI.hide()

	# Instantiate the crimping game scene and add it as an overlay
	active_crimping_game = load("res://minigames/rj45_crimper/crimping_game.tscn").instantiate()
	add_child(active_crimping_game)
	active_crimping_game.crimping_completed.connect(_on_crimping_completed)

func exit_crimping_mode() -> void:
	is_crimping_mode = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	# Stand up back to original standing height and rotation
	var tween = create_tween().set_parallel(true)
	tween.tween_property(player_body, "global_position", original_player_transform.origin, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_body, "global_transform:basis", original_player_transform.basis, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_camera, "transform", original_camera_transform, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	if active_crimping_game:
		active_crimping_game.queue_free()
		active_crimping_game = null

	$UI.show()
	update_hud()

func _on_crimping_completed(success: bool) -> void:
	if success:
		Global.is_rj45_crimped = true
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "RJ45 Cable Crimped Successfully!"
		exit_crimping_mode()
	else:
		# Fail: wait 2.5 seconds, then recreate overlay
		await get_tree().create_timer(2.5).timeout
		if is_crimping_mode:
			if active_crimping_game:
				active_crimping_game.queue_free()
				active_crimping_game = null
			
			active_crimping_game = load("res://minigames/rj45_crimper/crimping_game.tscn").instantiate()
			add_child(active_crimping_game)
			active_crimping_game.crimping_completed.connect(_on_crimping_completed)

func _physics_process(delta: float) -> void:
	if is_assembly_mode or is_crimping_mode or DisplayServer.get_name() == "headless":
		return
		
	# Keyboard movement controls (WASD/Arrows)
	var input_dir := Input.get_vector("ui_left", "ui_right", "ui_up", "ui_down")
	if input_dir == Vector2.ZERO:
		var x := 0.0
		var z := 0.0
		if Input.is_key_pressed(KEY_A): x -= 1.0
		if Input.is_key_pressed(KEY_D): x += 1.0
		if Input.is_key_pressed(KEY_W): z -= 1.0
		if Input.is_key_pressed(KEY_S): z += 1.0
		input_dir = Vector2(x, z).normalized()

	var direction := (player_body.transform.basis * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if direction != Vector3.ZERO:
		player_body.velocity.x = direction.x * speed
		player_body.velocity.z = direction.z * speed
	else:
		player_body.velocity.x = move_toward(player_body.velocity.x, 0, speed)
		player_body.velocity.z = move_toward(player_body.velocity.z, 0, speed)

	if not player_body.is_on_floor():
		player_body.velocity.y -= 9.8 * delta

	player_body.move_and_slide()
	
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		if is_near_chair:
			status_label.text = "Press [E] to Sit Down and Assemble PC"
		elif is_near_rj45 and not Global.is_rj45_crimped:
			status_label.text = "Press [E] to Sit Down and Crimp RJ45 Cable"
		else:
			status_label.text = "Approach the chair to assemble the PC"

func enter_assembly_mode() -> void:
	is_assembly_mode = true
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	original_camera_transform = player_camera.transform
	original_player_transform = player_body.global_transform

	if chair_area:
		# Lower the player's Y by ~0.6 units from their current standing position
		# to simulate a seated (shorter) height. Using the player's own position
		# ensures the camera always drops down, not toward the chair area's world origin.
		var sit_pos = player_body.global_position + Vector3(0, -0.6, 0)

		# Rotate body to face the assembly table
		var target_look = $AssemblyArea.global_position
		var look_dir = (target_look - sit_pos).normalized()
		var target_y_rot = atan2(-look_dir.x, -look_dir.z)

		var tween = create_tween().set_parallel(true)
		tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(player_body, "rotation:y", target_y_rot, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(player_camera, "rotation:x", -0.2, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

		await tween.finished

	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	update_hud()

func exit_assembly_mode() -> void:
	is_assembly_mode = false
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	# Restore player and camera transforms
	player_body.global_transform = original_player_transform
	player_camera.transform = original_camera_transform
	
	clear_all_holograms()
	
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	update_hud()

func _equip_part_by_index(index: int) -> void:
	var sm = get_state_manager()
	if not sm:
		return
		
	if index < 0 or index >= sm.inventory.size():
		return
		
	var data = sm.inventory[index]
	var is_installed = sm.is_part_installed(data.part_name)
	var deps_met = sm.are_dependencies_met(data.required_dependencies)
	
	if is_installed or not deps_met:
		return
		
	_spawn_single_draggable(data)

func _input(event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless" or is_crimping_mode:
		return
		
	# Mouse look: always enabled if captured, in both walking and assembly mode
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		player_body.rotate_y(-event.relative.x * sensitivity)
		player_camera.rotate_x(-event.relative.y * sensitivity)
		player_camera.rotation.x = clamp(player_camera.rotation.x, -deg_to_rad(90), deg_to_rad(90))
		
	if not is_assembly_mode:
		if event is InputEventMouseButton and event.pressed:
			if Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif is_near_chair:
				enter_assembly_mode()
			elif is_near_rj45 and not Global.is_rj45_crimped:
				enter_crimping_mode()
				
		if event is InputEventKey and event.pressed and event.keycode == KEY_E:
			if is_near_chair:
				enter_assembly_mode()
			elif is_near_rj45 and not Global.is_rj45_crimped:
				enter_crimping_mode()
	else:
		# Hotkeys for equipping parts in assembly mode
		if event is InputEventKey and event.pressed:
			var key_idx = -1
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				key_idx = event.keycode - KEY_1
				
			if key_idx >= 0:
				_equip_part_by_index(key_idx)

func _on_return_button_pressed() -> void:
	if is_assembly_mode:
		exit_assembly_mode()
	else:
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		if is_crimping_mode:
			exit_crimping_mode()
		else:
			_on_return_button_pressed()
