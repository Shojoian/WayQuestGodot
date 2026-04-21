extends Control

# Preloading the heavy 3D Wayfinder scene prevents the "freeze" when clicking
const WAYFINDER_SCENE = preload("res://scenes/wayfinder.tscn")
const MAIN_MENU = preload("res://scenes/mainmenu.tscn")

# Using a variable for simulation since you might change it in the inspector
@export_file("*.tscn") var simulation_scene_path: String

# --- WAYFINDER BUTTON ---
func _on_wayfinder_pressed() -> void:
	print("Switching to Wayfinder...")
	get_tree().change_scene_to_packed(WAYFINDER_SCENE)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- SIMULATION BUTTON ---
func _on_simulation_pressed() -> void:
	if simulation_scene_path != "":
		get_tree().change_scene_to_file(simulation_scene_path)
	else:
		# Fallback to Wayfinder if no simulation scene is specified
		get_tree().change_scene_to_packed(WAYFINDER_SCENE)

# --- BACK NAVIGATION ---
func _on_back_pressed() -> void:
	get_tree().change_scene_to_packed(MAIN_MENU)

func _on_exit_pressed() -> void:
	_on_back_pressed()

func _on_settings_pressed() -> void:
	_on_simulation_pressed()
