extends Control

# Preloading the heavy 3D Wayfinder scene prevents the "freeze" when clicking
const WAYFINDER_SCENE = preload("res://scenes/wayfinder.tscn")
const MAIN_MENU = preload("res://scenes/mainmenu.tscn")

# Using a variable for simulation since you might change it in the inspector
@export_file("*.tscn") var simulation_scene_path: String

# --- WAYFINDER BUTTON ---
func _on_wayfinder_pressed() -> void:
	print("Transitioning to Wayfinder...")
	get_tree().change_scene_to_packed(WAYFINDER_SCENE)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- SIMULATION BUTTON ---
func _on_simulation_pressed() -> void:
	print("Simulation mode placeholder: Using Wayfinder...")
	get_tree().change_scene_to_packed(WAYFINDER_SCENE)

func _on_settings_pressed() -> void:
	_on_simulation_pressed()

# --- BACK NAVIGATION ---
func _on_back_pressed() -> void:
	print("Back to Main Menu...")
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")

func _on_exit_pressed() -> void:
	_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_back"):
		_on_back_pressed()
