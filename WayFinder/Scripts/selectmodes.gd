extends Control

# Using string paths resolved at runtime avoids compile-time circular dependency loops
const WAYQUEST_NAV_SCENE_PATH = "res://scenes/wayquest_nav.tscn"
const WAYFINDER_SCENE_PATH = "res://scenes/wayfinder.tscn"
const WAYNAVI_SCENE_PATH = "res://waynavi/scenes/waynavi.tscn"
const MAIN_MENU_PATH = "res://scenes/panomenu.tscn"

@export_file("*.tscn") var simulation_scene_path: String

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	Global.register_buttons(self)
	
	var bg = get_node_or_null("Background")
	if bg:
		bg.visible = false
	
	# Connect hover animations ONCE here — _update_layout is called repeatedly
	call_deferred("_connect_button_hovers")
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("MenuPanel")
	var label = get_node_or_null("Label")
	
	if is_portrait:
		# Portrait: wider panel, label sits just above the panel
		if panel:
			panel.offset_left = -200
			panel.offset_right = 200
			panel.offset_top = -220
			panel.offset_bottom = 220
		if label:
			label.offset_top = -290
			label.offset_bottom = -213
	else:
		# Landscape: standard panel, label floats just above it
		if panel:
			panel.offset_left = -180
			panel.offset_right = 180
			panel.offset_top = -200
			panel.offset_bottom = 200
		if label:
			label.offset_top = -270
			label.offset_bottom = -193

	# Update layout-dependent properties only (not signal connections)
	var containers = find_child("ButtonContainers")
	if containers:
		for btn in containers.get_children():
			if btn is Button:
				btn.pivot_offset = btn.size / 2
	else:
		print("Select Modes: ButtonContainers not found!")

func _connect_button_hovers() -> void:
	var containers = find_child("ButtonContainers")
	if not containers: return
	for btn in containers.get_children():
		if btn is Button:
			if not btn.mouse_entered.is_connected(_on_button_hover):
				btn.mouse_entered.connect(_on_button_hover.bind(btn))
			if not btn.mouse_exited.is_connected(_on_button_unhover):
				btn.mouse_exited.connect(_on_button_unhover.bind(btn))

func _on_button_hover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

# --- WAYFINDER BUTTON ---
func _on_wayfinder_pressed() -> void:
	print("Transitioning to Wayfinder (Unified Nav)...")
	Global.stop_music()
	Global.initial_nav_mode = "wayfinder"
	get_tree().change_scene_to_file(WAYQUEST_NAV_SCENE_PATH)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- WAYNAVI BUTTON ---
func _on_waynavi_pressed() -> void:
	print("Transitioning to WayNavi (Unified Nav)...")
	Global.stop_music()
	Global.clear_pano_spheres()
	Global.initial_nav_mode = "waynavi"
	get_tree().change_scene_to_file(WAYQUEST_NAV_SCENE_PATH)



# --- BACK NAVIGATION ---
func _on_back_pressed() -> void:
	print("Back to Main Menu...")
	Global.clear_pano_spheres()
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")

func _on_exit_pressed() -> void:
	_on_back_pressed()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
