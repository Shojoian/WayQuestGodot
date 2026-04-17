extends Control

# Preloading these into constants makes the transition instant
const SELECT_MODES = preload("res://scenes/selectmodes.tscn")
const SETTINGS_MENU = preload("res://scenes/settings.tscn")

func _on_start_pressed() -> void:
	# Use change_scene_to_packed for preloaded scenes
	get_tree().change_scene_to_packed(SELECT_MODES)

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_packed(SETTINGS_MENU)

func _on_exit_pressed() -> void:
	get_tree().quit()
