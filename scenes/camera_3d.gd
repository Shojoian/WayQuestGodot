extends Camera3D

# Using a Scene Unique Node (%) is safer than a relative path
@onready var debug_label = $DebugAngle

func _process(_delta: float) -> void:
	# 1 & 2. Get Y rotation and convert to degrees
	var degrees: float = rad_to_deg(rotation.y)
	
	# 3. Normalize to 0-360 range (Godot's Y increases counter-clockwise)
	var normal_angle: float = wrapf(-degrees, 0.0, 360.0)
	
	# 4. Determine Cardinal Direction
	var direction: String = "North"
	if normal_angle > 45.0 and normal_angle <= 135.0: 
		direction = "East"
	elif normal_angle > 135.0 and normal_angle <= 225.0: 
		direction = "South"
	elif normal_angle > 225.0 and normal_angle <= 315.0: 
		direction = "West"
		
	# 5. Update Label text using a format string (%.1f formats to 1 decimal place)
	debug_label.text = "Current Angle: %.1f°\nFacing: %s" % [normal_angle, direction]
