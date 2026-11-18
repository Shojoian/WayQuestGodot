extends Camera3D

# Adjust this to change how fast the background spins
@export var speed: float = 0.05 

var sphere: MeshInstance3D = null

func _ready() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	sphere = Global.setup_mobile_panorama(self, "res://assets/panorama_bg.jpg", 100.0, Vector3(0.34906584, 4.1887903, 0))

func _process(delta: float) -> void:
	# Rotate the camera on the Y axis (left to right)
	rotate_y(speed * delta)
	if is_instance_valid(sphere) and sphere.is_inside_tree():
		sphere.global_position = global_position
