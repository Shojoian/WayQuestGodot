# Scripts/WorldItemPickup.gd
class_name WorldItemPickup
extends Area3D

@export var component_data: PCComponentData

func _ready() -> void:
	# Enable raycast picking
	input_ray_pickable = true
	# Strictly typed connection
	input_event.connect(_on_input_event)

func _on_input_event(_camera: Node, event: InputEvent, _event_position: Vector3, _normal: Vector3, _shape_idx: int) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		if component_data:
			var main_loop = Engine.get_main_loop()
			if main_loop and main_loop.root:
				var state_manager = main_loop.root.get_node_or_null("AssemblyStateManager")
				if state_manager:
					state_manager.add_to_inventory(component_data)
					print("Picked up: ", component_data.part_name)
		queue_free()
