extends Control

# Preloading these into constants makes the transition instant
const SELECT_MODES = preload("res://scenes/selectmodes.tscn")
const SETTINGS_MENU = preload("res://scenes/settings.tscn")

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)

	# Add micro-animations to all buttons
	var containers = find_child("ButtonContainers")
	if containers:
		for btn in containers.get_children():
			if btn is Button:
				btn.mouse_entered.connect(_on_button_hover.bind(btn))
				btn.mouse_exited.connect(_on_button_unhover.bind(btn))
				btn.pivot_offset = btn.size / 2
	else:
		print("Main Menu: ButtonContainers not found!")

func _on_button_hover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

func _on_start_pressed() -> void:
	get_tree().change_scene_to_packed(SELECT_MODES)

func _on_settings_pressed() -> void:
	if ResourceLoader.exists("res://scenes/settings.tscn"):
		# Use change_scene_to_file for safety if the constant isn't preloaded
		get_tree().change_scene_to_file("res://scenes/settings.tscn")
	else:
		print("Settings scene not found!")

func _on_exit_pressed() -> void:
	get_tree().quit()
