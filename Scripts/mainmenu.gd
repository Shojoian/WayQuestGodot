extends Control

# Using paths to load at runtime prevents compile-time dependency loops
const SELECT_MODES_PATH = "res://scenes/panoselectmodes.tscn"
const SETTINGS_MENU_PATH = "res://scenes/settings.tscn"

	pass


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
		bg.visible = false
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("MenuPanel")
	var title = get_node_or_null("TitleLogo")
	var buttons = find_child("ButtonContainers")
	
	if is_portrait:
		# Portrait: full-width panel near center, logo above it
		if panel:
			panel.anchor_left   = 0.5
			panel.anchor_right  = 0.5
			panel.anchor_top    = 0.5
			panel.anchor_bottom = 0.5
			panel.offset_left   = -210
			panel.offset_right  =  210
			panel.offset_top    = -80
			panel.offset_bottom =  170 # Compact height (250px)
		if title:
			title.anchor_left   = 0.5
			title.anchor_right  = 0.5
			title.anchor_top    = 0.5 # Portrait logo relative to vertical center
			title.anchor_bottom = 0.5
			title.offset_left   = -180
			title.offset_top    = -300
			title.offset_right  =  180
			title.offset_bottom = -140
		# Bigger touch targets on buttons
		if buttons:
			for btn in buttons.get_children():
				if btn is Button:
					btn.custom_minimum_size.y = 56 # Snug fit for 250px panel
					btn.add_theme_font_size_override("font_size", 18)
	else:
		# Landscape: compact panel, logo above
		if panel:
			panel.anchor_left   = 0.5
			panel.anchor_right  = 0.5
			panel.anchor_top    = 0.5
			panel.anchor_bottom = 0.5
			panel.offset_left   = -170
			panel.offset_right  =  170
			panel.offset_top    = -70
			panel.offset_bottom =  135 # Snug vertical wrapping (205px)
		if title:
			title.anchor_left   = 0.5
			title.anchor_right  = 0.5
			title.anchor_top    = 0.0 # Landscape logo relative to top
			title.anchor_bottom = 0.0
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
	Global.change_scene_smooth(SELECT_MODES_PATH, 0.4, 0.4)

func _on_settings_pressed() -> void:
	if ResourceLoader.exists(SETTINGS_MENU_PATH):
		Global.change_scene_smooth(SETTINGS_MENU_PATH, 0.4, 0.4)
	else:
		print("Settings scene not found!")

func _on_pc_assembly_pressed() -> void:
	Global.change_scene_smooth("res://scenes/pc_assembly.tscn", 0.4, 0.4)

func _on_exit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_exit_pressed()
