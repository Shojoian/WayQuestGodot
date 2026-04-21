extends Camera3D

func _ready() -> void:
	# Restore camera orientation if returning from another scene
	if not Global.first_load:
		global_transform.basis = Global.saved_camera_basis
	else:
		Global.first_load = false

func _process(_delta: float) -> void:
	# Save orientation continuously so it persists across scene changes
	Global.saved_camera_basis = global_transform.basis
