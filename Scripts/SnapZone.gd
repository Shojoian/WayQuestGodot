# Scripts/SnapZone.gd
extends Area3D

@export var part_name: String = ""
var target_node: Node3D = null

var cached_position: Vector3
var cached_rotation: Vector3

var _state_manager = null
func get_state_manager():
	if not _state_manager:
		var main_loop = Engine.get_main_loop()
		if main_loop and main_loop.root:
			_state_manager = main_loop.root.get_node_or_null("AssemblyStateManager")
	return _state_manager

var hologram_material: StandardMaterial3D = null

func get_hologram_material() -> StandardMaterial3D:
	if not hologram_material:
		hologram_material = StandardMaterial3D.new()
		hologram_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hologram_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hologram_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		hologram_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		hologram_material.albedo_color = Color(0.0, 0.5, 1.0, 0.4)
		hologram_material.emission_enabled = true
		hologram_material.emission = Color(0.0, 0.6, 1.0)
		hologram_material.emission_energy_multiplier = 2.0
		hologram_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return hologram_material

func _ready() -> void:
	add_to_group("snap_zones")
	
	if part_name == "":
		part_name = name.replace("SnapZone_", "")
		
	cached_position = global_position
	cached_rotation = global_rotation
	
	# Connect signals using strictly typed syntax
	area_entered.connect(_on_area_entered)
	
	# Initially hide the target visual mesh in the case if it's not installed yet
	if not target_node:
		target_node = get_parent().get_node_or_null(part_name)
	if target_node:
		var sm = get_state_manager()
		if sm:
			target_node.visible = sm.is_part_installed(part_name)
			
	# Initially disable collision shapes until the part is held
	var col_shape = get_node_or_null("CollisionShape3D")
	if col_shape:
		col_shape.disabled = true

func _on_area_entered(_area: Area3D) -> void:
	# If a draggable component enters, we can highlight or play a visual cue
	pass

func set_hologram_visible(p_visible: bool) -> void:
	if not target_node:
		target_node = get_parent().get_node_or_null(part_name)
	if not target_node:
		return
		
	var sm = get_state_manager()
	var is_installed = sm.is_part_installed(part_name) if sm else false
	
	# Enable the collider only if the part is held (p_visible) and not yet installed
	var col_shape = get_node_or_null("CollisionShape3D")
	if col_shape:
		col_shape.disabled = is_installed or not p_visible
	
	if is_installed:
		_apply_material_override_recursive(target_node, null)
		target_node.visible = true
	else:
		if p_visible:
			_apply_material_override_recursive(target_node, get_hologram_material())
			target_node.visible = true
		else:
			_apply_material_override_recursive(target_node, null)
			target_node.visible = false

func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.material_override = mat
	for child in node.get_children():
		_apply_material_override_recursive(child, mat)

func try_snap_component(body: Node3D) -> bool:
	if not body:
		return false
		
	var data = null
	if body.has_method("get_component_data"):
		data = body.call("get_component_data")
		
	if not data or data.part_name != part_name:
		return false
		
	var sm = get_state_manager()
	if not sm or not sm.are_dependencies_met(data.required_dependencies):
		return false
		
	# Synchronously register the installed part!
	sm.register_installed_part(part_name)
	
	# Clear hologram override before tween starts
	set_hologram_visible(false)
	
	# Lock the component so it cannot be dragged during snapping/tweening
	if body.has_method("set_drag_locked"):
		body.call("set_drag_locked", true)
		
	var offset := Vector3.ZERO
	if "visual_offset" in body:
		offset = body.visual_offset
		
	# Shift the target position by the visual offset in global transform space
	var target_pos = global_transform * offset
	
	var tween: Tween = create_tween().set_parallel(true)
	tween.tween_property(body, "global_position", target_pos, 0.2)
	tween.tween_property(body, "global_transform:basis", global_transform.basis, 0.2)
	
	# Tween Lifecycle Safety: wait until the 0.2-second snapping Tween has fully finished
	# before freeing the node.
	_handle_snapped_completion(tween, body)
	
	return true

func _handle_snapped_completion(tween: Tween, body: Node3D) -> void:
	await tween.finished
	if is_instance_valid(body):
		if not target_node:
			target_node = get_parent().get_node_or_null(part_name)
		if target_node:
			# Ensure we clear the hologram material override on snap completion
			_apply_material_override_recursive(target_node, null)
			target_node.visible = true
		body.queue_free()
		
	# Trigger PCAssemblyScene callbacks if existing
	var main_scene = get_tree().current_scene
	if main_scene and main_scene.has_method("_on_part_snapped"):
		main_scene.call("_on_part_snapped", part_name)
