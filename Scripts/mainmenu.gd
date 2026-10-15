extends Control

# Using paths to load at runtime prevents compile-time dependency loops
const SELECT_MODES_PATH = "res://scenes/panoselectmodes.tscn"
const SETTINGS_MENU_PATH = "res://scenes/settings.tscn"

var profile_card: PanelContainer = null
var is_profile_collapsed: bool = false
var exp_lbl: Label = null


func _ready() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	# Dynamically set up profile card if logged in
	_setup_profile_card()
	Global.xp_updated.connect(_on_xp_updated)
	if profile_card:
		profile_card.modulate.a = 0
		var p_tween = create_tween()
		p_tween.tween_property(profile_card, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
		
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
		# Position profile card top-center
		if profile_card:
			profile_card.anchor_left = 0.5
			profile_card.anchor_right = 0.5
			profile_card.anchor_top = 0.0
			profile_card.anchor_bottom = 0.0
			if is_profile_collapsed:
				profile_card.offset_left = -25
				profile_card.offset_right = 25
			else:
				profile_card.offset_left = -160
				profile_card.offset_right = 160
			profile_card.offset_top = 20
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
		# Position profile card top-right
		if profile_card:
			profile_card.anchor_left = 1.0
			profile_card.anchor_right = 1.0
			profile_card.anchor_top = 0.0
			profile_card.anchor_bottom = 0.0
			if is_profile_collapsed:
				profile_card.offset_left = -70
				profile_card.offset_right = -20
			else:
				profile_card.offset_left = -280
				profile_card.offset_right = -20
			profile_card.offset_top = 20
	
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
	Global.reset_mode_states()
	Global.is_free_build = true
	Global.change_scene_smooth(Global.main_pc_scene_path(), 0.4, 0.4)

func _on_exit_pressed() -> void:
	get_tree().quit()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_exit_pressed()

func _setup_profile_card() -> void:
	if not Global.is_logged_in(): return
	
	profile_card = PanelContainer.new()
	profile_card.name = "UserProfileCard"
	add_child(profile_card)
	
	# Glassmorphic Style Box matching premium cyber look
	var glass_style = StyleBoxFlat.new()
	glass_style.bg_color = Color(0.04, 0.08, 0.18, 0.85) # Semi-translucent dark blue
	glass_style.border_width_left = 1
	glass_style.border_width_top = 1
	glass_style.border_width_right = 1
	glass_style.border_width_bottom = 1
	glass_style.border_color = Color(0.0, 0.85, 1.0, 0.45) # Cyan glow border
	glass_style.corner_radius_top_left = 14
	glass_style.corner_radius_top_right = 14
	glass_style.corner_radius_bottom_right = 14
	glass_style.corner_radius_bottom_left = 14
	glass_style.shadow_color = Color(0.0, 0.85, 1.0, 0.08)
	glass_style.shadow_size = 12
	glass_style.content_margin_left = 16
	glass_style.content_margin_top = 12
	glass_style.content_margin_right = 16
	glass_style.content_margin_bottom = 12
	profile_card.add_theme_stylebox_override("panel", glass_style)
	
	# Root Layout Container (Horizontal)
	var root_hbox = HBoxContainer.new()
	root_hbox.add_theme_constant_override("separation", 8)
	root_hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_card.add_child(root_hbox)
	
	# Collapse Button (Arrow)
	var collapse_btn = Button.new()
	collapse_btn.name = "CollapseBtn"
	collapse_btn.text = "◀" if is_profile_collapsed else "▶"
	collapse_btn.flat = true
	collapse_btn.focus_mode = Control.FOCUS_NONE
	collapse_btn.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	collapse_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	collapse_btn.add_theme_font_size_override("font_size", 14)
	root_hbox.add_child(collapse_btn)
	
	# Content Container
	var hbox = HBoxContainer.new()
	hbox.add_theme_constant_override("separation", 12)
	hbox.visible = not is_profile_collapsed
	hbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	root_hbox.add_child(hbox)
	
	collapse_btn.pressed.connect(func():
		Global.play_click()
		is_profile_collapsed = not is_profile_collapsed
		hbox.visible = not is_profile_collapsed
		collapse_btn.text = "◀" if is_profile_collapsed else "▶"
		_update_layout(Global.is_portrait)
	)
	
	# Avatar Icon / Label
	var avatar = Label.new()
	avatar.text = "👤"
	avatar.add_theme_font_size_override("font_size", 28)
	avatar.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hbox.add_child(avatar)
	
	# Text Info Container
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 2)
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hbox.add_child(vbox)
	
	# Name Label
	var name_lbl = Label.new()
	name_lbl.text = Global.logged_in_full_name
	name_lbl.add_theme_color_override("font_color", Color.WHITE)
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(name_lbl)
	
	# Class / Role Label
	var class_lbl = Label.new()
	var class_text = ""
	if Global.logged_in_grade_level != "" and Global.logged_in_section != "":
		class_text = "%s  ·  %s" % [Global.logged_in_grade_level, Global.logged_in_section]
	elif Global.logged_in_grade_level != "":
		class_text = Global.logged_in_grade_level
	elif Global.logged_in_section != "":
		class_text = Global.logged_in_section
	else:
		class_text = _get_friendly_role(Global.logged_in_role)
	class_lbl.text = class_text
	class_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
	class_lbl.add_theme_font_size_override("font_size", 11)
	class_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	class_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.add_child(class_lbl)
	
	# EXP Label
	exp_lbl = Label.new()
	exp_lbl.text = "⭐ %d XP" % Global.logged_in_xp
	exp_lbl.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0)) # Glowing cyan text
	exp_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(exp_lbl)
	
	# Profile Button (overview, quiz history, COC progress, leaderboard)
	var profile_btn = Button.new()
	profile_btn.text = "👤 Profile"
	profile_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(profile_btn, &"primary", 12)
	profile_btn.custom_minimum_size.y = 32
	profile_btn.pressed.connect(func():
		Global.play_click()
		ProfileScreen.open(self))
	vbox.add_child(profile_btn)

	# Quiz Button
	var quiz_btn_style = StyleBoxFlat.new()
	quiz_btn_style.bg_color = Color(0.04, 0.22, 0.14, 0.9)
	quiz_btn_style.border_width_left = 1
	quiz_btn_style.border_width_top = 1
	quiz_btn_style.border_width_right = 1
	quiz_btn_style.border_width_bottom = 1
	quiz_btn_style.border_color = Color(0.0, 0.9, 0.5, 0.7)
	quiz_btn_style.corner_radius_top_left = 6
	quiz_btn_style.corner_radius_top_right = 6
	quiz_btn_style.corner_radius_bottom_right = 6
	quiz_btn_style.corner_radius_bottom_left = 6
	quiz_btn_style.content_margin_left = 8.0
	quiz_btn_style.content_margin_right = 8.0
	quiz_btn_style.content_margin_top = 4.0
	quiz_btn_style.content_margin_bottom = 4.0

	var quiz_btn_hover = quiz_btn_style.duplicate() as StyleBoxFlat
	quiz_btn_hover.bg_color = Color(0.06, 0.35, 0.22, 0.95)
	quiz_btn_hover.border_color = Color(0.0, 1.0, 0.5, 1.0)

	var quiz_btn = Button.new()
	quiz_btn.text = "📝 Quizzes"
	quiz_btn.focus_mode = Control.FOCUS_NONE
	quiz_btn.add_theme_stylebox_override("normal", quiz_btn_style)
	quiz_btn.add_theme_stylebox_override("hover", quiz_btn_hover)
	quiz_btn.add_theme_stylebox_override("pressed", quiz_btn_style)
	quiz_btn.add_theme_color_override("font_color", Color(0.7, 1.0, 0.85))
	quiz_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	quiz_btn.add_theme_font_size_override("font_size", 11)
	quiz_btn.pressed.connect(_on_quiz_btn_pressed)
	vbox.add_child(quiz_btn)

	# Sign Out Button
	var logout_btn = Button.new()
	logout_btn.text = "Sign Out"
	logout_btn.flat = true
	logout_btn.focus_mode = Control.FOCUS_NONE
	logout_btn.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4, 0.8))
	logout_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.2, 0.2, 1.0))
	logout_btn.add_theme_font_size_override("font_size", 10)
	logout_btn.pressed.connect(func():
		Global.play_click()
		Global.clear_auth()
		Global.change_scene_smooth("res://scenes/panologin.tscn", 0.4, 0.4)
	)
	vbox.add_child(logout_btn)

func _on_quiz_btn_pressed() -> void:
	Global.play_click()
	var quiz_scene = load("res://scenes/quiz.tscn")
	if not quiz_scene:
		printerr("[MainMenu] Failed to load quiz.tscn")
		return
	# Wrap in a CanvasLayer so it renders above the menu
	var cl = CanvasLayer.new()
	cl.layer = 10
	add_child(cl)
	var quiz_instance = quiz_scene.instantiate()
	cl.add_child(quiz_instance)
	quiz_instance.show_quiz_list()
	quiz_instance.quiz_closed.connect(func(_exp: int):
		cl.queue_free()
	)

func _get_friendly_role(role: String) -> String:
	match role:
		"grade7_student": return "Grade 7 Student"
		"seniorhigh_student": return "Senior High Student"
		"teacher": return "Teacher"
		"admin": return "Administrator"
		_: return "Guest"

func _on_xp_updated(new_xp: int) -> void:
	if exp_lbl and is_instance_valid(exp_lbl):
		exp_lbl.text = "⭐ %d XP" % new_xp

