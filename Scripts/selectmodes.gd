extends Control

# Preloading the heavy 3D Wayfinder scene prevents the "freeze" when clicking
const WAYFINDER_SCENE = preload("res://scenes/wayfinder.tscn")
const MAIN_MENU = preload("res://scenes/panomenu.tscn")

# Using a variable for simulation since you might change it in the inspector
@export_file("*.tscn") var simulation_scene_path: String

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	Global.register_buttons(self)
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("MenuPanel")
	
	if is_portrait:
		if panel:
			# Make the panel wider in portrait
			panel.offset_left = -180
			panel.offset_right = 180
	else:
		if panel:
			panel.offset_left = -160
			panel.offset_right = 160

	# Add micro-animations to all buttons
	var containers = find_child("ButtonContainers")
	if containers:
		for btn in containers.get_children():
			if btn is Button:
				btn.mouse_entered.connect(_on_button_hover.bind(btn))
				btn.mouse_exited.connect(_on_button_unhover.bind(btn))
				btn.pivot_offset = btn.size / 2
	else:
		print("Select Modes: ButtonContainers not found!")

func _on_button_hover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

# --- WAYFINDER BUTTON ---
func _on_wayfinder_pressed() -> void:
	print("Transitioning to Wayfinder...")
	Global.stop_music()
	get_tree().change_scene_to_packed(WAYFINDER_SCENE)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- SIMULATION BUTTON ---
func _on_simulation_pressed() -> void:
	print("Simulation mode placeholder: Using Wayfinder...")
	Global.stop_music()
	get_tree().change_scene_to_packed(WAYFINDER_SCENE)

func _on_settings_pressed() -> void:
	_on_simulation_pressed()

# --- BACK NAVIGATION ---
func _on_back_pressed() -> void:
	print("Back to Main Menu...")
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")

func _on_exit_pressed() -> void:
	_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_back"):
		_on_back_pressed()
