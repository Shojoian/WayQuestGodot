extends Control

# Preloading these into constants makes the transition instant
const SELECT_MODES = preload("res://scenes/panoselectmodes.tscn")
const SETTINGS_MENU = preload("res://scenes/settings.tscn")

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	Global.register_buttons(self)
	
	# Start BG music (loops through menus until a mode is chosen)
	Global.start_music()
	
	var bg = get_node_or_null("BG")
	if bg:
		bg.visible = Global.is_mobile
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("MenuPanel")
	var title = get_node_or_null("TitleLogo")
	var buttons = find_child("ButtonContainers")
	
	if is_portrait:
		# Portrait: full-width panel near center, logo above it
		if panel:
			panel.offset_left   = -210
			panel.offset_right  =  210
			panel.offset_top    = -90
			panel.offset_bottom =  175
		if title:
			title.offset_left   = -180
			title.offset_top    = -300
			title.offset_right  =  180
			title.offset_bottom = -140
		# Bigger touch targets on buttons
		if buttons:
			for btn in buttons.get_children():
				if btn is Button:
					btn.custom_minimum_size.y = 68
					btn.add_theme_font_size_override("font_size", 20)
	else:
		# Landscape: compact panel, logo above
		if panel:
			panel.offset_left   = -170
			panel.offset_right  =  170
			panel.offset_top    = -75
			panel.offset_bottom =  160
		if title:
			title.offset_left   = -220
			title.offset_top    =   55
			title.offset_right  =  220
			title.offset_bottom =  210
		if buttons:
			for btn in buttons.get_children():
				if btn is Button:
					btn.custom_minimum_size.y = 0
					btn.add_theme_font_size_override("font_size", 17)
	
	# Add micro-animations to all buttons
	if buttons:
		for btn in buttons.get_children():
			if btn is Button:
				if not btn.mouse_entered.is_connected(_on_button_hover):
					btn.mouse_entered.connect(_on_button_hover.bind(btn))
				if not btn.mouse_exited.is_connected(_on_button_unhover):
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

func _on_pc_assembly_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")

func _on_exit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_exit_pressed()
