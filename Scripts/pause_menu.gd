extends CanvasLayer

var previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

var pause_panel: PanelContainer
var settings_panel: PanelContainer
var profile_panel: PanelContainer
var profile_details_lbl: Label
var leaderboard_status_lbl: Label
var leaderboard_list: VBoxContainer
var leaderboard_http: HTTPRequest
var _profile_xp_bar: ProgressBar = null
var _profile_xp_label: Label = null
var _profile_name_label: Label = null

var fullscreen_btn: CheckBox = null
var borderless_btn: CheckBox = null

# Title labels at the top
var pause_title: Label
var settings_title: Label
var profile_title: Label  # kept for compat but hidden via panel header now

# Volume sliders and percentage labels
var music_slider: HSlider
var music_pct: Label
var sfx_slider: HSlider
var sfx_pct: Label
var graphics_slider: HSlider
var graphics_pct: Label

var speech_slider: HSlider
var speech_pct: Label
var sens_slider: HSlider
var sens_pct: Label

func _ready() -> void:
	# Allow processing while paused
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	
	# Store mouse mode and pause tree
	previous_mouse_mode = Input.get_mouse_mode()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	DisplayServer.tts_pause()
	Global.xp_updated.connect(_on_xp_updated)

	
	# Dim overlay background
	var backdrop = ColorRect.new()
	backdrop.color = Color(0, 0, 0, 0.6)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	
	# Load title font and setup LabelSettings
	var title_font = load("res://assets/ui/font_bold.tres")
	var label_settings_title = LabelSettings.new()
	label_settings_title.font = title_font
	label_settings_title.font_size = 56
	label_settings_title.outline_size = 2
	label_settings_title.outline_color = Color(0.1, 0.4, 0.8, 0.5)
	label_settings_title.shadow_size = 8
	label_settings_title.shadow_color = Color(0, 0, 0, 0.4)
	
	# Setup normal label settings
	var label_settings_normal = LabelSettings.new()
	label_settings_normal.font_color = Color(0.8, 0.9, 1, 0.9)
	
	# StyleBox for the glass panel container
	var glass_style = StyleBoxFlat.new()
	glass_style.bg_color = Color(0.05, 0.1, 0.2, 0.6)
	glass_style.border_width_left = 1
	glass_style.border_width_top = 1
	glass_style.border_width_right = 1
	glass_style.border_width_bottom = 1
	glass_style.border_color = Color(0.3, 0.5, 0.8, 0.3)
	glass_style.corner_radius_top_left = 12
	glass_style.corner_radius_top_right = 12
	glass_style.corner_radius_bottom_right = 12
	glass_style.corner_radius_bottom_left = 12
	glass_style.shadow_color = Color(0, 0, 0, 0.3)
	glass_style.shadow_size = 10
	
	# StyleBox for the slider grabber
	var slider_grabber = StyleBoxFlat.new()
	slider_grabber.bg_color = Color(0.3, 0.6, 1, 1)
	slider_grabber.corner_radius_top_left = 6
	slider_grabber.corner_radius_top_right = 6
	slider_grabber.corner_radius_bottom_right = 6
	slider_grabber.corner_radius_bottom_left = 6
	
	# StyleBox for buttons
	var btn_normal = StyleBoxFlat.new()
	btn_normal.content_margin_left = 20.0
	btn_normal.content_margin_top = 10.0
	btn_normal.content_margin_right = 20.0
	btn_normal.content_margin_bottom = 10.0
	btn_normal.bg_color = Color(0.15, 0.25, 0.4, 0.7)
	btn_normal.border_width_left = 1
	btn_normal.border_width_top = 1
	btn_normal.border_width_right = 1
	btn_normal.border_width_bottom = 1
	btn_normal.border_color = Color(0.4, 0.7, 1, 0.4)
	btn_normal.corner_radius_top_left = 8
	btn_normal.corner_radius_top_right = 8
	btn_normal.corner_radius_bottom_right = 8
	btn_normal.corner_radius_bottom_left = 8
	
	var btn_hover = btn_normal.duplicate()
	btn_hover.bg_color = Color(0.2, 0.4, 0.8, 0.85)
	btn_hover.border_width_left = 2
	btn_hover.border_width_top = 2
	btn_hover.border_width_right = 2
	btn_hover.border_width_bottom = 2
	btn_hover.border_color = Color(0.6, 0.8, 1, 0.8)
	btn_hover.shadow_color = Color(0.2, 0.5, 1, 0.2)
	btn_hover.shadow_size = 5
	
	var btn_pressed = btn_normal.duplicate()
	btn_pressed.bg_color = Color(0.1, 0.2, 0.5, 0.9)
	
	# --------------------
	# TITLES AT TOP CENTER
	# --------------------
	pause_title = Label.new()
	pause_title.text = "PAUSE"
	pause_title.label_settings = label_settings_title
	pause_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pause_title.anchor_left = 0.5
	pause_title.anchor_right = 0.5
	pause_title.offset_left = -180
	pause_title.offset_top = 60
	pause_title.offset_right = 180
	pause_title.offset_bottom = 137
	add_child(pause_title)
	
	settings_title = Label.new()
	settings_title.text = "SETTINGS"
	settings_title.label_settings = label_settings_title
	settings_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	settings_title.anchor_left = 0.5
	settings_title.anchor_right = 0.5
	settings_title.offset_left = -180
	settings_title.offset_top = 60
	settings_title.offset_right = 180
	settings_title.offset_bottom = 137
	settings_title.visible = false
	add_child(settings_title)
	
	# profile_title is now embedded inside the profile_panel header
	profile_title = Label.new()  # placeholder — not displayed as floating label
	
	# --------------------
	# 1. MAIN PAUSE PANEL
	# --------------------
	pause_panel = PanelContainer.new()
	pause_panel.anchor_left = 0.5
	pause_panel.anchor_right = 0.5
	pause_panel.anchor_top = 0.5
	pause_panel.anchor_bottom = 0.5
	pause_panel.offset_left = -200
	pause_panel.offset_right = 200
	pause_panel.offset_top = -140
	pause_panel.offset_bottom = 140
	pause_panel.add_theme_stylebox_override("panel", glass_style)
	add_child(pause_panel)
	
	var pause_margin = MarginContainer.new()
	pause_margin.add_theme_constant_override("margin_left", 30)
	pause_margin.add_theme_constant_override("margin_right", 30)
	pause_margin.add_theme_constant_override("margin_top", 30)
	pause_margin.add_theme_constant_override("margin_bottom", 30)
	pause_panel.add_child(pause_margin)
	
	var pause_vbox = VBoxContainer.new()
	pause_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	pause_vbox.add_theme_constant_override("separation", 20)
	pause_margin.add_child(pause_vbox)
	
	# Buttons
	var btn_resume = Button.new()
	btn_resume.text = "RESUME"
	btn_resume.custom_minimum_size = Vector2(0, 45)
	_style_button(btn_resume, btn_normal, btn_hover, btn_pressed)
	btn_resume.pressed.connect(resume_game)
	pause_vbox.add_child(btn_resume)
	
	var btn_settings = Button.new()
	btn_settings.text = "SETTINGS"
	btn_settings.custom_minimum_size = Vector2(0, 45)
	_style_button(btn_settings, btn_normal, btn_hover, btn_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	pause_vbox.add_child(btn_settings)
	
	if Global.is_logged_in():
		var btn_profile = Button.new()
		btn_profile.text = "PROFILE"
		btn_profile.custom_minimum_size = Vector2(0, 45)
		_style_button(btn_profile, btn_normal, btn_hover, btn_pressed)
		btn_profile.pressed.connect(_on_profile_pressed)
		pause_vbox.add_child(btn_profile)
	
	var btn_menu = Button.new()
	btn_menu.text = "BACK TO MENU"
	btn_menu.custom_minimum_size = Vector2(0, 45)
	_style_button(btn_menu, btn_normal, btn_hover, btn_pressed)
	btn_menu.pressed.connect(_on_back_to_menu_pressed)
	pause_vbox.add_child(btn_menu)

	var resume_hint = Label.new()
	resume_hint.text = "Press Esc to resume"
	resume_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	resume_hint.add_theme_font_size_override("font_size", 12)
	resume_hint.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.7))
	pause_vbox.add_child(resume_hint)
	
	# --------------------
	# 2. SETTINGS PANEL
	# --------------------
	settings_panel = PanelContainer.new()
	settings_panel.anchor_left = 0.5
	settings_panel.anchor_right = 0.5
	settings_panel.anchor_top = 0.5
	settings_panel.anchor_bottom = 0.5
	settings_panel.offset_left = -180
	settings_panel.offset_right = 180
	settings_panel.offset_top = -150
	settings_panel.offset_bottom = 240
	settings_panel.add_theme_stylebox_override("panel", glass_style)
	settings_panel.visible = false
	add_child(settings_panel)
	
	var scroll_container = ScrollContainer.new()
	scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_panel.add_child(scroll_container)
	
	var settings_margin = MarginContainer.new()
	settings_margin.add_theme_constant_override("margin_left", 30)
	settings_margin.add_theme_constant_override("margin_right", 30)
	settings_margin.add_theme_constant_override("margin_top", 30)
	settings_margin.add_theme_constant_override("margin_bottom", 30)
	settings_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll_container.add_child(settings_margin)
	
	var settings_vbox = VBoxContainer.new()
	settings_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	settings_vbox.add_theme_constant_override("separation", 20)
	settings_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	settings_margin.add_child(settings_vbox)
	
	# Music Volume Row
	var music_label = Label.new()
	music_label.text = "🎵  MUSIC VOLUME"
	music_label.label_settings = label_settings_normal
	settings_vbox.add_child(music_label)
	
	var music_row = HBoxContainer.new()
	music_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(music_row)
	
	music_slider = HSlider.new()
	music_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	music_slider.add_theme_stylebox_override("grabber_area", slider_grabber)
	music_slider.min_value = 0.0
	music_slider.max_value = 1.0
	music_slider.step = 0.01
	music_slider.value = Global.music_volume
	music_slider.value_changed.connect(_on_music_volume_changed)
	music_row.add_child(music_slider)
	
	music_pct = Label.new()
	music_pct.custom_minimum_size = Vector2(55, 0)
	music_pct.text = "%d%%" % int(Global.music_volume * 100)
	music_pct.label_settings = label_settings_normal
	music_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	music_row.add_child(music_pct)
	
	# Separator 1
	var separator1 = HSeparator.new()
	separator1.modulate = Color(0.3, 0.5, 0.8, 0.4)
	settings_vbox.add_child(separator1)
	
	# SFX Volume Row
	var sfx_label = Label.new()
	sfx_label.text = "🔊  SFX VOLUME"
	sfx_label.label_settings = label_settings_normal
	settings_vbox.add_child(sfx_label)
	
	var sfx_row = HBoxContainer.new()
	sfx_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(sfx_row)
	
	sfx_slider = HSlider.new()
	sfx_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sfx_slider.add_theme_stylebox_override("grabber_area", slider_grabber)
	sfx_slider.min_value = 0.0
	sfx_slider.max_value = 1.0
	sfx_slider.step = 0.01
	sfx_slider.value = Global.sfx_volume
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	sfx_row.add_child(sfx_slider)
	
	sfx_pct = Label.new()
	sfx_pct.custom_minimum_size = Vector2(55, 0)
	sfx_pct.text = "%d%%" % int(Global.sfx_volume * 100)
	sfx_pct.label_settings = label_settings_normal
	sfx_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sfx_row.add_child(sfx_pct)
	
	# Separator 2
	var separator2 = HSeparator.new()
	separator2.modulate = Color(0.3, 0.5, 0.8, 0.4)
	settings_vbox.add_child(separator2)
	
	# Graphics Row
	var graphics_label = Label.new()
	graphics_label.text = "🖥️  GRAPHICS QUALITY"
	graphics_label.label_settings = label_settings_normal
	settings_vbox.add_child(graphics_label)
	
	var graphics_row = HBoxContainer.new()
	graphics_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(graphics_row)
	
	graphics_slider = HSlider.new()
	graphics_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	graphics_slider.add_theme_stylebox_override("grabber_area", slider_grabber)
	graphics_slider.min_value = 0.0
	graphics_slider.max_value = 3.0
	graphics_slider.step = 1.0
	graphics_slider.tick_count = 4
	graphics_slider.ticks_on_borders = true
	graphics_slider.value = float(Global.graphics_quality)
	graphics_slider.value_changed.connect(_on_graphics_quality_changed)
	graphics_row.add_child(graphics_slider)
	
	graphics_pct = Label.new()
	graphics_pct.custom_minimum_size = Vector2(65, 0)
	_update_graphics_label(Global.graphics_quality)
	graphics_pct.label_settings = label_settings_normal
	graphics_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	graphics_row.add_child(graphics_pct)
	
	# Separator 3
	var separator3 = HSeparator.new()
	separator3.modulate = Color(0.3, 0.5, 0.8, 0.4)
	settings_vbox.add_child(separator3)
	
	# Speech Volume Row
	var speech_label = Label.new()
	speech_label.text = "🗣️  SPEECH VOLUME"
	speech_label.label_settings = label_settings_normal
	settings_vbox.add_child(speech_label)
	
	var speech_row = HBoxContainer.new()
	speech_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(speech_row)
	
	speech_slider = HSlider.new()
	speech_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	speech_slider.add_theme_stylebox_override("grabber_area", slider_grabber)
	speech_slider.min_value = 0.0
	speech_slider.max_value = 1.0
	speech_slider.step = 0.01
	speech_slider.value = Global.speech_volume
	speech_slider.value_changed.connect(_on_speech_volume_changed)
	speech_row.add_child(speech_slider)
	
	speech_pct = Label.new()
	speech_pct.custom_minimum_size = Vector2(55, 0)
	speech_pct.text = "%d%%" % int(speech_slider.value * 100)
	speech_pct.label_settings = label_settings_normal
	speech_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	speech_row.add_child(speech_pct)
	
	# Separator 4
	var separator4 = HSeparator.new()
	separator4.modulate = Color(0.3, 0.5, 0.8, 0.4)
	settings_vbox.add_child(separator4)
	
	# Camera Sensitivity Row
	var sens_label = Label.new()
	sens_label.text = "🖱️  CAMERA SENSITIVITY"
	sens_label.label_settings = label_settings_normal
	settings_vbox.add_child(sens_label)
	
	var sens_row = HBoxContainer.new()
	sens_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(sens_row)
	
	sens_slider = HSlider.new()
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_slider.add_theme_stylebox_override("grabber_area", slider_grabber)
	sens_slider.min_value = 0.001
	sens_slider.max_value = 0.010
	sens_slider.step = 0.0005
	sens_slider.value = Global.mouse_sensitivity
	sens_slider.value_changed.connect(_on_sensitivity_changed)
	sens_row.add_child(sens_slider)
	
	sens_pct = Label.new()
	sens_pct.custom_minimum_size = Vector2(55, 0)
	_update_sens_label(Global.mouse_sensitivity)
	sens_pct.label_settings = label_settings_normal
	sens_pct.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	sens_row.add_child(sens_pct)
	
	# Dominant hand row: which hand the first-person view shows
	var hand_label = Label.new()
	hand_label.text = "✋  DOMINANT HAND"
	hand_label.label_settings = label_settings_normal
	settings_vbox.add_child(hand_label)
	var hand_row = HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 12)
	settings_vbox.add_child(hand_row)
	var hand_group := ButtonGroup.new()
	for h in ["right", "left"]:
		var hb := Button.new()
		hb.text = "Right hand" if h == "right" else "Left hand"
		hb.toggle_mode = true
		hb.button_group = hand_group
		hb.button_pressed = Global.dominant_hand == h
		hb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		hb.custom_minimum_size.y = 44
		hb.focus_mode = Control.FOCUS_NONE
		hb.pressed.connect(_on_dominant_hand_chosen.bind(h))
		hand_row.add_child(hb)

	# Separator 5
	var separator5 = HSeparator.new()
	separator5.modulate = Color(0.3, 0.5, 0.8, 0.4)
	settings_vbox.add_child(separator5)
	
	if not Global.is_mobile:
		# Add Screen Settings
		var screen_label = Label.new()
		screen_label.text = "🖥️  SCREEN SETTINGS"
		screen_label.label_settings = label_settings_normal
		settings_vbox.add_child(screen_label)
		
		var screen_row = HBoxContainer.new()
		screen_row.add_theme_constant_override("separation", 20)
		settings_vbox.add_child(screen_row)
		
		fullscreen_btn = CheckBox.new()
		fullscreen_btn.text = "Fullscreen"
		fullscreen_btn.focus_mode = Control.FOCUS_NONE
		fullscreen_btn.add_theme_color_override("font_color", Color(0.8, 0.9, 1, 0.9))
		fullscreen_btn.add_theme_color_override("font_hover_color", Color(0.6, 0.8, 1, 1))
		fullscreen_btn.add_theme_color_override("font_pressed_color", Color(0.4, 0.7, 1, 1))
		fullscreen_btn.add_theme_font_size_override("font_size", 14)
		screen_row.add_child(fullscreen_btn)
		
		borderless_btn = CheckBox.new()
		borderless_btn.text = "Borderless Window"
		borderless_btn.focus_mode = Control.FOCUS_NONE
		borderless_btn.add_theme_color_override("font_color", Color(0.8, 0.9, 1, 0.9))
		borderless_btn.add_theme_color_override("font_hover_color", Color(0.6, 0.8, 1, 1))
		borderless_btn.add_theme_color_override("font_pressed_color", Color(0.4, 0.7, 1, 1))
		borderless_btn.add_theme_font_size_override("font_size", 14)
		screen_row.add_child(borderless_btn)
		
		# Set initial state
		var current_mode = DisplayServer.WINDOW_MODE_WINDOWED
		var is_borderless = false
		if DisplayServer.get_name() != "headless":
			current_mode = DisplayServer.window_get_mode()
			is_borderless = DisplayServer.window_get_flag(DisplayServer.WINDOW_FLAG_BORDERLESS)
		
		fullscreen_btn.button_pressed = (current_mode == DisplayServer.WINDOW_MODE_FULLSCREEN or current_mode == DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN)
		borderless_btn.button_pressed = is_borderless
		
		# Connections
		fullscreen_btn.toggled.connect(_on_fullscreen_toggled)
		borderless_btn.toggled.connect(_on_borderless_toggled)
		
		# Separator after Screen Settings before back button
		var separator_back = HSeparator.new()
		separator_back.modulate = Color(0.3, 0.5, 0.8, 0.4)
		settings_vbox.add_child(separator_back)
	
	# Settings Back Button (Identical to "RETURN TO MENU" in styling, but returns to Pause panel)
	var btn_settings_back = Button.new()
	btn_settings_back.text = "BACK"
	btn_settings_back.custom_minimum_size = Vector2(0, 45)
	_style_button(btn_settings_back, btn_normal, btn_hover, btn_pressed)
	btn_settings_back.pressed.connect(_on_settings_back_pressed)
	settings_vbox.add_child(btn_settings_back)
	
	# -----------------------------------
	# 3. PROFILE PANEL  (premium redesign)
	# -----------------------------------
	var profile_panel_style = StyleBoxFlat.new()
	profile_panel_style.bg_color = Color(0.04, 0.07, 0.14, 0.97)
	profile_panel_style.border_width_left = 2
	profile_panel_style.border_width_top = 2
	profile_panel_style.border_width_right = 2
	profile_panel_style.border_width_bottom = 2
	profile_panel_style.border_color = Color(0.0, 0.7, 1.0, 0.6)
	profile_panel_style.corner_radius_top_left = 16
	profile_panel_style.corner_radius_top_right = 16
	profile_panel_style.corner_radius_bottom_right = 16
	profile_panel_style.corner_radius_bottom_left = 16
	profile_panel_style.shadow_color = Color(0.0, 0.5, 1.0, 0.25)
	profile_panel_style.shadow_size = 18

	profile_panel = PanelContainer.new()
	profile_panel.anchor_left = 0.5
	profile_panel.anchor_right = 0.5
	profile_panel.anchor_top = 0.5
	profile_panel.anchor_bottom = 0.5
	profile_panel.offset_left = -260
	profile_panel.offset_right = 260
	profile_panel.offset_top = -260
	profile_panel.offset_bottom = 260
	profile_panel.add_theme_stylebox_override("panel", profile_panel_style)
	profile_panel.visible = false
	add_child(profile_panel)

	# Root VBox (no margin — header is flush)
	var profile_root_vbox = VBoxContainer.new()
	profile_root_vbox.add_theme_constant_override("separation", 0)
	profile_root_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_root_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile_panel.add_child(profile_root_vbox)

	# ── Header bar (title inside panel) ──
	var header_rect = PanelContainer.new()
	var header_style = StyleBoxFlat.new()
	header_style.bg_color = Color(0.0, 0.35, 0.7, 0.9)
	header_style.corner_radius_top_left = 14
	header_style.corner_radius_top_right = 14
	header_style.corner_radius_bottom_left = 0
	header_style.corner_radius_bottom_right = 0
	header_rect.add_theme_stylebox_override("panel", header_style)
	header_rect.custom_minimum_size = Vector2(0, 54)
	profile_root_vbox.add_child(header_rect)

	var header_hbox = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 10)
	header_rect.add_child(header_hbox)

	var header_margin = MarginContainer.new()
	header_margin.add_theme_constant_override("margin_left", 20)
	header_margin.add_theme_constant_override("margin_right", 20)
	header_margin.add_theme_constant_override("margin_top", 10)
	header_margin.add_theme_constant_override("margin_bottom", 10)
	header_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_rect.add_child(header_margin)

	var header_inner_hbox = HBoxContainer.new()
	header_inner_hbox.add_theme_constant_override("separation", 10)
	header_margin.add_child(header_inner_hbox)

	var header_icon = Label.new()
	header_icon.text = "🧑‍💻"
	header_icon.add_theme_font_size_override("font_size", 22)
	header_icon.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_inner_hbox.add_child(header_icon)

	var header_title = Label.new()
	header_title.text = "PLAYER PROFILE"
	header_title.add_theme_font_size_override("font_size", 20)
	header_title.add_theme_color_override("font_color", Color.WHITE)
	header_title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_inner_hbox.add_child(header_title)

	# ── Scrollable body ──
	var profile_scroll = ScrollContainer.new()
	profile_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	profile_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	profile_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_root_vbox.add_child(profile_scroll)

	var profile_margin = MarginContainer.new()
	profile_margin.add_theme_constant_override("margin_left", 20)
	profile_margin.add_theme_constant_override("margin_right", 20)
	profile_margin.add_theme_constant_override("margin_top", 16)
	profile_margin.add_theme_constant_override("margin_bottom", 16)
	profile_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	profile_scroll.add_child(profile_margin)

	var profile_vbox = VBoxContainer.new()
	profile_vbox.add_theme_constant_override("separation", 14)
	profile_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_margin.add_child(profile_vbox)

	# ── Avatar Card ──
	var avatar_card_style = StyleBoxFlat.new()
	avatar_card_style.bg_color = Color(0.08, 0.14, 0.26, 0.85)
	avatar_card_style.border_width_left = 1
	avatar_card_style.border_width_top = 1
	avatar_card_style.border_width_right = 1
	avatar_card_style.border_width_bottom = 1
	avatar_card_style.border_color = Color(0.0, 0.7, 1.0, 0.4)
	avatar_card_style.corner_radius_top_left = 12
	avatar_card_style.corner_radius_top_right = 12
	avatar_card_style.corner_radius_bottom_right = 12
	avatar_card_style.corner_radius_bottom_left = 12

	var avatar_card = PanelContainer.new()
	avatar_card.add_theme_stylebox_override("panel", avatar_card_style)
	profile_vbox.add_child(avatar_card)

	var avatar_card_margin = MarginContainer.new()
	avatar_card_margin.add_theme_constant_override("margin_left", 16)
	avatar_card_margin.add_theme_constant_override("margin_right", 16)
	avatar_card_margin.add_theme_constant_override("margin_top", 14)
	avatar_card_margin.add_theme_constant_override("margin_bottom", 14)
	avatar_card.add_child(avatar_card_margin)

	var avatar_hbox = HBoxContainer.new()
	avatar_hbox.add_theme_constant_override("separation", 16)
	avatar_card_margin.add_child(avatar_hbox)

	var avatar_icon_lbl = Label.new()
	avatar_icon_lbl.text = "👤"
	avatar_icon_lbl.add_theme_font_size_override("font_size", 40)
	avatar_icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	avatar_hbox.add_child(avatar_icon_lbl)

	var avatar_info_vbox = VBoxContainer.new()
	avatar_info_vbox.add_theme_constant_override("separation", 3)
	avatar_info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	avatar_hbox.add_child(avatar_info_vbox)

	_profile_name_label = Label.new()
	_profile_name_label.text = ""
	_profile_name_label.add_theme_font_size_override("font_size", 18)
	_profile_name_label.add_theme_color_override("font_color", Color.WHITE)
	_profile_name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	avatar_info_vbox.add_child(_profile_name_label)

	profile_details_lbl = Label.new()
	profile_details_lbl.text = ""
	profile_details_lbl.add_theme_font_size_override("font_size", 12)
	profile_details_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0, 0.85))
	profile_details_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	avatar_info_vbox.add_child(profile_details_lbl)

	# ── XP Bar ──
	var xp_bar_card_style = StyleBoxFlat.new()
	xp_bar_card_style.bg_color = Color(0.06, 0.12, 0.22, 0.85)
	xp_bar_card_style.border_width_left = 1
	xp_bar_card_style.border_width_top = 1
	xp_bar_card_style.border_width_right = 1
	xp_bar_card_style.border_width_bottom = 1
	xp_bar_card_style.border_color = Color(0.0, 1.0, 0.5, 0.4)
	xp_bar_card_style.corner_radius_top_left = 10
	xp_bar_card_style.corner_radius_top_right = 10
	xp_bar_card_style.corner_radius_bottom_right = 10
	xp_bar_card_style.corner_radius_bottom_left = 10

	var xp_card = PanelContainer.new()
	xp_card.add_theme_stylebox_override("panel", xp_bar_card_style)
	profile_vbox.add_child(xp_card)

	var xp_card_margin = MarginContainer.new()
	xp_card_margin.add_theme_constant_override("margin_left", 14)
	xp_card_margin.add_theme_constant_override("margin_right", 14)
	xp_card_margin.add_theme_constant_override("margin_top", 12)
	xp_card_margin.add_theme_constant_override("margin_bottom", 12)
	xp_card.add_child(xp_card_margin)

	var xp_vbox = VBoxContainer.new()
	xp_vbox.add_theme_constant_override("separation", 8)
	xp_card_margin.add_child(xp_vbox)

	var xp_header_hbox = HBoxContainer.new()
	xp_vbox.add_child(xp_header_hbox)

	var xp_icon = Label.new()
	xp_icon.text = "⭐  EXPERIENCE"
	xp_icon.add_theme_font_size_override("font_size", 13)
	xp_icon.add_theme_color_override("font_color", Color(0.0, 1.0, 0.5))
	xp_icon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	xp_header_hbox.add_child(xp_icon)

	_profile_xp_label = Label.new()
	_profile_xp_label.text = "0 XP"
	_profile_xp_label.add_theme_font_size_override("font_size", 13)
	_profile_xp_label.add_theme_color_override("font_color", Color(0.8, 1.0, 0.9))
	_profile_xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	xp_header_hbox.add_child(_profile_xp_label)

	var xp_bar_bg = StyleBoxFlat.new()
	xp_bar_bg.bg_color = Color(0.1, 0.15, 0.25, 0.8)
	xp_bar_bg.corner_radius_top_left = 6
	xp_bar_bg.corner_radius_top_right = 6
	xp_bar_bg.corner_radius_bottom_right = 6
	xp_bar_bg.corner_radius_bottom_left = 6

	var xp_bar_fill = StyleBoxFlat.new()
	xp_bar_fill.bg_color = Color(0.0, 0.9, 0.5, 0.9)
	xp_bar_fill.corner_radius_top_left = 6
	xp_bar_fill.corner_radius_top_right = 6
	xp_bar_fill.corner_radius_bottom_right = 6
	xp_bar_fill.corner_radius_bottom_left = 6

	_profile_xp_bar = ProgressBar.new()
	_profile_xp_bar.custom_minimum_size = Vector2(0, 14)
	_profile_xp_bar.show_percentage = false
	_profile_xp_bar.min_value = 0.0
	_profile_xp_bar.max_value = 1000.0  # filled every 1000 XP
	_profile_xp_bar.value = 0.0
	_profile_xp_bar.add_theme_stylebox_override("background", xp_bar_bg)
	_profile_xp_bar.add_theme_stylebox_override("fill", xp_bar_fill)
	xp_vbox.add_child(_profile_xp_bar)

	# ── Take Quiz Button ──
	var quiz_btn_style = StyleBoxFlat.new()
	quiz_btn_style.bg_color = Color(0.05, 0.3, 0.18, 0.95)
	quiz_btn_style.border_width_left = 2
	quiz_btn_style.border_width_top = 2
	quiz_btn_style.border_width_right = 2
	quiz_btn_style.border_width_bottom = 2
	quiz_btn_style.border_color = Color(0.0, 1.0, 0.5, 0.8)
	quiz_btn_style.corner_radius_top_left = 10
	quiz_btn_style.corner_radius_top_right = 10
	quiz_btn_style.corner_radius_bottom_right = 10
	quiz_btn_style.corner_radius_bottom_left = 10

	var quiz_btn_hover = quiz_btn_style.duplicate() as StyleBoxFlat
	quiz_btn_hover.bg_color = Color(0.08, 0.45, 0.26, 0.95)
	quiz_btn_hover.border_color = Color(0.0, 1.0, 0.5, 1.0)

	var btn_take_quizzes = Button.new()
	btn_take_quizzes.text = "📝  Take Quizzes"
	btn_take_quizzes.custom_minimum_size = Vector2(0, 44)
	btn_take_quizzes.add_theme_stylebox_override("normal", quiz_btn_style)
	btn_take_quizzes.add_theme_stylebox_override("hover", quiz_btn_hover)
	btn_take_quizzes.add_theme_stylebox_override("pressed", quiz_btn_style)
	btn_take_quizzes.add_theme_color_override("font_color", Color(0.8, 1.0, 0.9))
	btn_take_quizzes.add_theme_color_override("font_hover_color", Color.WHITE)
	btn_take_quizzes.add_theme_font_size_override("font_size", 15)
	btn_take_quizzes.pressed.connect(_on_take_quizzes_pressed)
	profile_vbox.add_child(btn_take_quizzes)

	var btn_bank := Button.new()
	btn_bank.text = "🗂  Quiz Bank  (%d waiting)" % QuizInbox.count()
	btn_bank.custom_minimum_size = Vector2(0, 44)
	btn_bank.focus_mode = Control.FOCUS_NONE
	UITheme.button(btn_bank, &"secondary", 15)
	btn_bank.pressed.connect(func():
		Global.play_click()
		QuizInbox.open_bank())
	var refresh_bank := func():
		if is_instance_valid(btn_bank):
			btn_bank.text = "🗂  Quiz Bank  (%d waiting)" % QuizInbox.count()
	QuizInbox.changed.connect(refresh_bank)
	btn_bank.tree_exiting.connect(func(): QuizInbox.changed.disconnect(refresh_bank))
	profile_vbox.add_child(btn_bank)

	# ── Leaderboard Section ──
	var divider_rect = ColorRect.new()
	divider_rect.custom_minimum_size = Vector2(0, 1)
	divider_rect.color = Color(0.0, 0.7, 1.0, 0.25)
	profile_vbox.add_child(divider_rect)

	var lb_header_hbox = HBoxContainer.new()
	profile_vbox.add_child(lb_header_hbox)

	var lb_title_lbl = Label.new()
	lb_title_lbl.text = "🏆  TOP PLAYERS"
	lb_title_lbl.add_theme_font_size_override("font_size", 14)
	lb_title_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	lb_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lb_header_hbox.add_child(lb_title_lbl)

	leaderboard_status_lbl = Label.new()
	leaderboard_status_lbl.text = ""
	leaderboard_status_lbl.add_theme_font_size_override("font_size", 12)
	leaderboard_status_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.7))
	leaderboard_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	profile_vbox.add_child(leaderboard_status_lbl)

	leaderboard_list = VBoxContainer.new()
	leaderboard_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	leaderboard_list.add_theme_constant_override("separation", 6)
	profile_vbox.add_child(leaderboard_list)

	# ── Divider + Back Button ──
	var divider_rect2 = ColorRect.new()
	divider_rect2.custom_minimum_size = Vector2(0, 1)
	divider_rect2.color = Color(0.0, 0.7, 1.0, 0.2)
	profile_vbox.add_child(divider_rect2)

	var btn_profile_back = Button.new()
	btn_profile_back.text = "← BACK"
	btn_profile_back.custom_minimum_size = Vector2(0, 42)
	_style_button(btn_profile_back, btn_normal, btn_hover, btn_pressed)
	btn_profile_back.pressed.connect(_on_profile_back_pressed)
	profile_vbox.add_child(btn_profile_back)

	# Setup Leaderboard HTTP node
	leaderboard_http = HTTPRequest.new()
	add_child(leaderboard_http)
	leaderboard_http.request_completed.connect(_on_leaderboard_loaded)

func _style_button(btn: Button, normal: StyleBox, hover: StyleBox, pressed: StyleBox) -> void:
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.mouse_entered.connect(func():
		var tween = create_tween()
		tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1)
		btn.pivot_offset = btn.size / 2
	)
	btn.mouse_exited.connect(func():
		var tween = create_tween()
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1)
		btn.pivot_offset = btn.size / 2
	)

func resume_game() -> void:
	Global.play_click()
	get_tree().paused = false
	Global.set_mouse_mode(previous_mouse_mode)
	DisplayServer.tts_resume()
	queue_free()

func _on_settings_pressed() -> void:
	Global.play_click()
	pause_title.visible = false
	pause_panel.visible = false
	settings_title.visible = true
	settings_panel.visible = true

func _on_settings_back_pressed() -> void:
	Global.play_click()
	settings_title.visible = false
	settings_panel.visible = false
	pause_title.visible = true
	pause_panel.visible = true

func _on_back_to_menu_pressed() -> void:
	Global.play_click()
	get_tree().paused = false
	if Global.is_tutorial_mode:
		var current_scene = get_tree().current_scene
		if current_scene and current_scene.has_method("_restore_player_state"):
			current_scene.call("_restore_player_state")
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Global.reset_mode_states()
	TTSManager.stop()
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")

func _on_music_volume_changed(value: float) -> void:
	Global.music_volume = value
	var bus_idx = AudioServer.get_bus_index("Music")
	if value <= 0.01:
		AudioServer.set_bus_mute(bus_idx, true)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	music_pct.text = "%d%%" % int(value * 100)
	Global.save_settings()

func _on_sfx_volume_changed(value: float) -> void:
	Global.sfx_volume = value
	var bus_idx = AudioServer.get_bus_index("SFX")
	if value <= 0.01:
		AudioServer.set_bus_mute(bus_idx, true)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	Global.play_click()
	sfx_pct.text = "%d%%" % int(value * 100)
	Global.save_settings()

func _on_graphics_quality_changed(value: float) -> void:
	var level = int(value)
	Global.apply_graphics_settings(level)
	_update_graphics_label(level)
	Global.play_click()
	Global.save_settings()

func _update_graphics_label(level: int) -> void:
	match level:
		0: graphics_pct.text = "LOW"
		1: graphics_pct.text = "MEDIUM"
		2: graphics_pct.text = "HIGH"
		3: graphics_pct.text = "ULTRA"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if settings_panel and settings_panel.visible:
			_on_settings_back_pressed()
		elif profile_panel != null and profile_panel.visible:
			_on_profile_back_pressed()
		else:
			resume_game()

func _on_profile_pressed() -> void:
	# The profile (overview, quiz history, COC progress, leaderboard) lives in ProfileScreen now.
	Global.play_click()
	ProfileScreen.open(self)

func _on_leaderboard_loaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		leaderboard_status_lbl.text = "Failed to load leaderboard."
		return
	
	var json = JSON.parse_string(body.get_string_from_utf8())
	if not json is Dictionary or not json.get("success", false):
		leaderboard_status_lbl.text = "Failed to load leaderboard."
		return
		
	leaderboard_status_lbl.text = ""
	var list = json.get("leaderboard", [])
	if list.size() == 0:
		leaderboard_status_lbl.text = "No players found."
		return
		
	# Medal colours for top 3
	var medal_icons = ["🥇", "🥈", "🥉"]
	var rank_colors = [
		Color(1.0, 0.85, 0.2),   # gold
		Color(0.75, 0.75, 0.8),  # silver
		Color(0.85, 0.5, 0.3),   # bronze
	]

	var rank = 1
	for entry in list:
		# Row card
		var row_card_style = StyleBoxFlat.new()
		var is_me = (entry.get("full_name", "") == Global.logged_in_full_name)
		if is_me:
			row_card_style.bg_color = Color(0.0, 0.35, 0.55, 0.45)
			row_card_style.border_color = Color(0.0, 0.8, 1.0, 0.5)
		else:
			row_card_style.bg_color = Color(0.08, 0.12, 0.22, 0.55)
			row_card_style.border_color = Color(0.2, 0.3, 0.5, 0.3)
		row_card_style.border_width_left = 1
		row_card_style.border_width_top = 1
		row_card_style.border_width_right = 1
		row_card_style.border_width_bottom = 1
		row_card_style.corner_radius_top_left = 8
		row_card_style.corner_radius_top_right = 8
		row_card_style.corner_radius_bottom_right = 8
		row_card_style.corner_radius_bottom_left = 8

		var row_card = PanelContainer.new()
		row_card.add_theme_stylebox_override("panel", row_card_style)
		leaderboard_list.add_child(row_card)

		var row_margin = MarginContainer.new()
		row_margin.add_theme_constant_override("margin_left", 10)
		row_margin.add_theme_constant_override("margin_right", 10)
		row_margin.add_theme_constant_override("margin_top", 8)
		row_margin.add_theme_constant_override("margin_bottom", 8)
		row_card.add_child(row_margin)

		var row = HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		row_margin.add_child(row)

		# Rank / Medal
		var rank_lbl = Label.new()
		if rank <= 3:
			rank_lbl.text = medal_icons[rank - 1]
		else:
			rank_lbl.text = "%d." % rank
		rank_lbl.custom_minimum_size = Vector2(28, 0)
		rank_lbl.add_theme_font_size_override("font_size", 14)
		rank_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		row.add_child(rank_lbl)

		# Name
		var name_lbl = Label.new()
		name_lbl.text = entry.get("full_name", "")
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		if is_me:
			name_lbl.add_theme_color_override("font_color", Color(0.4, 0.9, 1.0))
		elif rank <= 3:
			name_lbl.add_theme_color_override("font_color", rank_colors[rank - 1])
		else:
			name_lbl.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0, 0.85))
		row.add_child(name_lbl)

		# XP
		var xp_lbl = Label.new()
		xp_lbl.text = "%d XP" % int(entry.get("xp_points", 0))
		xp_lbl.add_theme_font_size_override("font_size", 12)
		xp_lbl.add_theme_color_override("font_color", Color(0.0, 1.0, 0.5, 0.9))
		xp_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(xp_lbl)

		rank += 1

func _on_profile_back_pressed() -> void:
	Global.play_click()
	profile_panel.visible = false
	pause_title.visible = true
	pause_panel.visible = true

func _on_take_quizzes_pressed() -> void:
	Global.play_click()
	var quiz_scene = load("res://scenes/quiz.tscn")
	if not quiz_scene:
		printerr("[Pause Menu] Failed to load quiz.tscn")
		return
	# Hide all pause UI so quiz renders cleanly on top
	var panels_to_hide: Array[Node] = []
	for child in get_children():
		if child is Control or child is PanelContainer:
			if child.visible:
				panels_to_hide.append(child)
				child.visible = false
	var quiz_instance = quiz_scene.instantiate()
	quiz_instance.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(quiz_instance)
	quiz_instance.show_quiz_list()
	# Restore pause UI when quiz is closed
	quiz_instance.quiz_closed.connect(func(_exp: int):
		for p in panels_to_hide:
			if is_instance_valid(p):
				p.visible = true
		quiz_instance.queue_free()
	)

func _get_friendly_role(role: String) -> String:
	match role:
		"grade7_student": return "Grade 7 Student"
		"seniorhigh_student": return "Senior High Student"
		"teacher": return "Teacher"
		"admin": return "Administrator"
		_: return "Guest"

func _on_speech_volume_changed(value: float) -> void:
	Global.speech_volume = value
	speech_pct.text = "%d%%" % int(value * 100)
	Global.save_settings()
	# Play TTS volume preview with the friendly, natural female teacher voice
	TTSManager.stop()
	TTSManager.speak("Voice volume " + str(int(value * 100)) + " percent.", "sophie")

func _on_dominant_hand_chosen(hand: String) -> void:
	Global.dominant_hand = hand
	Global.save_settings()
	var scene := get_tree().current_scene
	var arms = scene.get("_arms_node") if scene else null
	if arms and arms.has_method("set_dominant"):
		arms.call("set_dominant", hand)

func _on_sensitivity_changed(value: float) -> void:
	Global.mouse_sensitivity = value
	_update_sens_label(value)
	Global.save_settings()

func _update_sens_label(value: float) -> void:
	if not sens_pct:
		return
	if value <= 0.002:
		sens_pct.text = "SLOW"
	elif value <= 0.004:
		sens_pct.text = "MED"
	elif value <= 0.007:
		sens_pct.text = "FAST"
	else:
		sens_pct.text = "MAX"

func _on_fullscreen_toggled(toggled_on: bool) -> void:
	Global.play_click()
	Global.is_fullscreen = toggled_on
	Global.is_borderless = false
	if DisplayServer.get_name() != "headless":
		if toggled_on:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			if borderless_btn:
				borderless_btn.set_pressed_no_signal(false)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	Global.save_settings()

func _on_borderless_toggled(toggled_on: bool) -> void:
	Global.play_click()
	Global.is_borderless = toggled_on
	if toggled_on:
		Global.is_fullscreen = false
	if DisplayServer.get_name() != "headless":
		if toggled_on:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			if fullscreen_btn:
				fullscreen_btn.set_pressed_no_signal(false)
		else:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
	Global.save_settings()

func _on_xp_updated(new_xp: int) -> void:
	if _profile_xp_label and is_instance_valid(_profile_xp_label):
		_profile_xp_label.text = "%d XP" % new_xp
	if _profile_xp_bar and is_instance_valid(_profile_xp_bar):
		var tier_size: float = 500.0
		_profile_xp_bar.max_value = tier_size
		_profile_xp_bar.value = float(new_xp % int(tier_size))

