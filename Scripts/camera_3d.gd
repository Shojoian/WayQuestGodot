extends Camera3D

@onready var debug_label = $DebugAngle

func _ready() -> void:
	# Check if we have a saved orientation from the previous scene
	if not Global.first_load:
		self.global_transform.basis = Global.saved_camera_basis
	else:
		Global.first_load = false

func _process(_delta: float) -> void:
	# --- Your existing debug logic ---
	var degrees: float = rad_to_deg(rotation.y)
	var normal_angle: float = wrapf(-degrees, 0.0, 360.0)
	
	var direction: String = "North"
	if normal_angle > 45.0 and normal_angle <= 135.0: 
		direction = "East"
	elif normal_angle > 135.0 and normal_angle <= 225.0: 
		direction = "South"
	elif normal_angle > 225.0 and normal_angle <= 315.0: 
		direction = "West"
		
	debug_label.text = "Current Angle: %.1f°\nFacing: %s" % [normal_angle, direction]
	
	# --- SAVE CONTINUOUSLY ---
	# This ensures that whenever you teleport, the last known angle is ready
	Global.saved_camera_basis = self.global_transform.basis
