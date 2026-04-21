extends Camera3D

# Adjust this to change how fast the background spins
@export var speed: float = 0.05 

func _process(delta):
	# Rotate the camera on the Y axis (left to right)
	rotate_y(speed * delta)
