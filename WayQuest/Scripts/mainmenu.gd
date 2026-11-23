extends Control

# Using paths to load at runtime prevents compile-time dependency loops
const SELECT_MODES_PATH = "res://scenes/panoselectmodes.tscn"
const SETTINGS_MENU_PATH = "res://scenes/settings.tscn"

var profile_card: PanelContainer = null
var feedback_btn: Button = null
var is_profile_collapsed: bool = false
var exp_lbl: Label = null


func _ready() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)

	_add_how_to_play_button()

	# Dynamically set up profile card if logged in
	_setup_profile_card()
	_setup_feedback_button()
	Global.xp_updated.connect(_on_xp_updated)
	if profile_card:
		profile_card.modulate.a = 0
		var p_tween = create_tween()
		p_tween.tween_property(profile_card, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)

	_polish()
	Global.register_buttons(self)

	# Start BG music (loops through menus until a mode is chosen)
	Global.start_music()

	var bg = get_node_or_null("BG")
	if bg:
		bg.visible = false

	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

## Phones: the menu drawn like the mobile UI concept: a cyan-edged card, a big blue START, plain
## How to Play and Settings, a red Exit, and the profile card in the same card style.
func _phone_style(panel: Control, buttons: Node) -> void:
	if panel:
		panel.add_theme_stylebox_override("panel", PhoneStyle.card(18))
		panel.custom_minimum_size.x = 360
		# The buttons grow after this (MobileUI applies its touch sizes a frame later); keep the card
		# wrapped around them instead of leaving Exit hanging below it.
		if not panel.minimum_size_changed.is_connected(panel.reset_size):
			panel.minimum_size_changed.connect(panel.reset_size)
		panel.reset_size.call_deferred()
		var margin := panel.get_node_or_null("MarginContainer") as MarginContainer
		if margin:
			for side in ["margin_left", "margin_right", "margin_top", "margin_bottom"]:
				margin.add_theme_constant_override(side, 0)
	if buttons:
		(buttons as BoxContainer).add_theme_constant_override("separation", 10)
		for b in buttons.get_children():
			if not (b is Button):
				continue
			var btn := b as Button
			if btn.name.begins_with("Start"):
				btn.text = "▶   START"
				PhoneStyle.button(btn, &"primary", 21)
				btn.custom_minimum_size.y = 62
			elif btn.name.begins_with("Exit") or btn.name.begins_with("Quit"):
				btn.text = "Exit"
				PhoneStyle.button(btn, &"danger", 17)
			elif btn.name.begins_with("Settings"):
				btn.text = "Settings"
				PhoneStyle.button(btn, &"default", 17)
			elif btn.name.begins_with("HowToPlay"):
				btn.text = "How to Play"
				PhoneStyle.button(btn, &"default", 17)
			else:
				PhoneStyle.button(btn, &"default", 17)
	if profile_card:
		profile_card.add_theme_stylebox_override("panel", PhoneStyle.card(16))
		for b in profile_card.find_children("*", "Button", true, false):
			var pb := b as Button
			if pb.flat:
				continue
			if "uiz" in pb.text:
				PhoneStyle.button(pb, &"cyan", 15)
			elif "ign out" in pb.text:
				PhoneStyle.button(pb, &"ghost", 15)
			else:
				PhoneStyle.button(pb, &"default", 15)


## Icons on the buttons, a slide-in for them one after another and a tagline under the panel.
func _polish() -> void:
	var icons := {"Start": "▶", "HowToPlay": "❓", "Settings": "⚙", "Exit": "✕", "Quit": "✕", "Profile": "👤"}
	var buttons := find_child("ButtonContainers")
	if buttons:
		var delay := 0.15
		for btn in buttons.get_children():
			if not (btn is Button):
				continue
			var b := btn as Button
			for key in icons:
				if b.name.begins_with(key) and not b.text.begins_with(icons[key]):
					b.text = "%s   %s" % [icons[key], b.text]
					break
			UITheme.button(b, &"primary" if b.name.begins_with("Start") else &"secondary", 18)
			b.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(delay)
			tw.tween_property(b, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
			delay += 0.09
	var tag := UITheme.label("Learn computer hardware and networking by doing", 14, Color(1, 1, 1, 0.9))
	tag.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
	tag.add_theme_constant_override("outline_size", 4)
	tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tag.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	tag.offset_left = -300
	tag.offset_right = 300
	tag.offset_top = -64
	tag.offset_bottom = -34
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(tag)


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
			profile_card.offset_left = -125 if is_profile_collapsed else -170
			profile_card.offset_right = 125 if is_profile_collapsed else 170
			profile_card.offset_top = 20
		if feedback_btn:
			feedback_btn.anchor_left = 0.5 if profile_card else 1.0
			feedback_btn.anchor_right = feedback_btn.anchor_left
			feedback_btn.anchor_top = 0.0
			feedback_btn.anchor_bottom = 0.0
			var x0: float = (profile_card.offset_right + 10.0) if profile_card else -76.0
			feedback_btn.offset_left = x0
			feedback_btn.offset_right = x0 + 56.0
			feedback_btn.offset_top = 20
			feedback_btn.offset_bottom = 76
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
			profile_card.offset_left = -270 if is_profile_collapsed else -350
			profile_card.offset_right = -20
			profile_card.offset_top = 20
		if feedback_btn:
			feedback_btn.anchor_left = 1.0
			feedback_btn.anchor_right = 1.0
			feedback_btn.anchor_top = 0.0
			feedback_btn.anchor_bottom = 0.0
			var x1: float = (profile_card.offset_left - 10.0) if profile_card else -20.0
			feedback_btn.offset_left = x1 - 56.0
			feedback_btn.offset_right = x1
			feedback_btn.offset_top = 20
			feedback_btn.offset_bottom = 76
		# Phones (MobileUI): the screen is short, so the bigger menu goes in a left column under a
		# smaller logo instead of growing up into it; the profile card keeps the top-right corner.
		if Global.mobile_ui:
			if title:
				title.anchor_left = 0.3
				title.anchor_right = 0.3
				title.offset_left = -190
				title.offset_right = 190
				title.offset_top = 22
				title.offset_bottom = 122
			if panel:
				panel.anchor_left = 0.3
				panel.anchor_right = 0.3
				panel.anchor_top = 0.0
				panel.anchor_bottom = 0.0
				panel.offset_left = -180
				panel.offset_right = 180
				panel.offset_top = 132
				panel.offset_bottom = 132
				panel.grow_vertical = Control.GROW_DIRECTION_END     # grows down to fit the buttons
			_phone_style(panel, buttons)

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

## "How to Play" sits right under Start: every control for computer, phone and gamepad.
func _add_how_to_play_button() -> void:
	var buttons := find_child("ButtonContainers")
	if buttons == null or buttons.has_node("HowToPlay"):
		return
	var ref := buttons.get_node_or_null("Settings") as Button
	var b := Button.new()
	b.name = "HowToPlay"
	b.text = "How to Play"
	if ref:
		b.custom_minimum_size = ref.custom_minimum_size
		b.size_flags_horizontal = ref.size_flags_horizontal
	buttons.add_child(b)
	buttons.move_child(b, 1)
	b.pressed.connect(_on_how_to_play_pressed)


func _on_how_to_play_pressed() -> void:
	Global.play_click()
	HowToPlay.open(self)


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
		# Esc closes an open window first (Class quizzes, feedback); only on the bare menu it quits
		for popup in ["QuizLayer", "FeedbackDialog"]:
			if has_node(popup):
				get_node(popup).queue_free()
				get_viewport().set_input_as_handled()
				return
		_on_exit_pressed()

## The "?" button beside the profile: feedback & suggestions (used to live in Settings).
func _setup_feedback_button() -> void:
	feedback_btn = Button.new()
	feedback_btn.name = "FeedbackButton"
	feedback_btn.text = "?"
	feedback_btn.tooltip_text = "Feedback & suggestions"
	feedback_btn.focus_mode = Control.FOCUS_NONE
	feedback_btn.custom_minimum_size = Vector2(56, 56)
	UITheme.button(feedback_btn, &"secondary", 28)
	for st in ["normal", "hover", "pressed"]:
		var sb := feedback_btn.get_theme_stylebox(st).duplicate() as StyleBoxFlat
		if sb:
			sb.set_corner_radius_all(28)
			sb.content_margin_left = 0
			sb.content_margin_right = 0
			feedback_btn.add_theme_stylebox_override(st, sb)
	feedback_btn.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	feedback_btn.pressed.connect(_open_feedback)
	add_child(feedback_btn)


func _open_feedback() -> void:
	Global.play_click()
	if has_node("FeedbackDialog"):
		return
	var layer := CanvasLayer.new()
	layer.name = "FeedbackDialog"
	layer.layer = 20
	add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(18, UITheme.BG, Color(0.0, 0.85, 1.0, 0.55), 22))
	card.custom_minimum_size = Vector2(minf(640.0, get_viewport_rect().size.x - 32.0), 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	card.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var t := UITheme.label("❓  Help us improve WayQuest", 20, UITheme.ACCENT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	var close := Button.new()
	close.text = "✕"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(48, 48)
	UITheme.button(close, &"secondary", 18)
	close.pressed.connect(func():
		Global.play_click()
		layer.queue_free())
	head.add_child(close)
	v.add_child(FeedbackPanel.new())
	dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			layer.queue_free())


func _setup_profile_card() -> void:
	if not Global.is_logged_in():
		return
	var card := ProfileCard.new()
	profile_card = card
	add_child(card)
	card.profile_pressed.connect(func():
		Global.play_click()
		ProfileScreen.open(self))
	card.quizzes_pressed.connect(_on_quiz_btn_pressed)
	card.sign_out_pressed.connect(func():
		Global.play_click()
		Global.clear_auth()
		Global.change_scene_smooth("res://scenes/panologin.tscn", 0.4, 0.4))
	card.toggled.connect(func(c: bool):
		is_profile_collapsed = c
		_update_layout(Global.is_portrait))
	if is_profile_collapsed:
		card.set_collapsed(true)

func _on_quiz_btn_pressed() -> void:
	Global.play_click()
	var quiz_scene = load("res://scenes/quiz.tscn")
	if not quiz_scene:
		printerr("[MainMenu] Failed to load quiz.tscn")
		return
	# Wrap in a CanvasLayer so it renders above the menu
	var cl = CanvasLayer.new()
	cl.name = "QuizLayer"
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

