extends Control

# Using string paths resolved at runtime avoids compile-time circular dependency loops
const WAYFINDER_SCENE_PATH = "res://scenes/wayfinder.tscn"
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
	print("Transitioning to Wayfinder...")
	Global.stop_music()
	get_tree().change_scene_to_file(WAYFINDER_SCENE_PATH)

func _on_start_pressed() -> void:
	_on_wayfinder_pressed()

# --- WAYSIMULATOR BUTTON — opens quest room directly ---
func _on_simulation_pressed() -> void:
	_launch_simulator()

func _on_settings_pressed() -> void:
	_launch_simulator()

func _on_waysimulator_pressed() -> void:
	_launch_simulator()

func _show_quest_picker() -> void:
	var is_portrait = Global.is_portrait

	# Dim overlay — blocks clicks on menu behind
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.65)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(overlay)

	# Centered panel
	var panel = PanelContainer.new()
	panel.anchor_left   = 0.5
	panel.anchor_right  = 0.5
	panel.anchor_top    = 0.5
	panel.anchor_bottom = 0.5
	var dlg_w = 500 if not is_portrait else 600
	panel.offset_left   = -dlg_w / 2.0
	panel.offset_right  =  dlg_w / 2.0
	panel.offset_top    = -300
	panel.offset_bottom =  300
	var ps = StyleBoxFlat.new()
	ps.bg_color              = Color(0.04, 0.06, 0.16, 0.97)
	ps.border_width_left     = 2
	ps.border_width_right    = 2
	ps.border_width_top      = 2
	ps.border_width_bottom   = 2
	ps.border_color          = Color(1.0, 0.82, 0.0, 0.9)
	ps.corner_radius_top_left     = 18
	ps.corner_radius_top_right    = 18
	ps.corner_radius_bottom_left  = 18
	ps.corner_radius_bottom_right = 18
	ps.shadow_color = Color(0, 0, 0, 0.55)
	ps.shadow_size  = 14
	panel.add_theme_stylebox_override("panel", ps)
	overlay.add_child(panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left",   28)
	margin.add_theme_constant_override("margin_right",  28)
	margin.add_theme_constant_override("margin_top",    24)
	margin.add_theme_constant_override("margin_bottom", 24)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)

	# Title
	var title = Label.new()
	title.text = "🎮  PC QUEST"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 30 if not is_portrait else 36)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
	vbox.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "Choose a quest to practise. All quests are repeatable!"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13 if not is_portrait else 16)
	subtitle.add_theme_color_override("font_color", Color(0.65, 0.68, 0.78))
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(subtitle)

	vbox.add_child(HSeparator.new())

	# Quest cards
	var quests = [
		{"type": "rj45",     "icon": "🔌", "label": "Make RJ45 Cable",
		 "desc": "Crimp an Ethernet cable using the T568B standard.",
		 "color": Color(0.08, 0.20, 0.42, 0.92)},
		{"type": "assembly", "icon": "🖥️", "label": "Assemble a PC",
		 "desc": "Install all hardware components into the chassis.",
		 "color": Color(0.08, 0.22, 0.10, 0.92)},
		{"type": "os",       "icon": "💿", "label": "Install an OS",
		 "desc": "Boot from USB and complete the OS installation.",
		 "color": Color(0.20, 0.08, 0.28, 0.92)},
	]

	for q in quests:
		var card = PanelContainer.new()
		var cs = StyleBoxFlat.new()
		cs.bg_color              = q["color"]
		cs.corner_radius_top_left     = 12
		cs.corner_radius_top_right    = 12
		cs.corner_radius_bottom_left  = 12
		cs.corner_radius_bottom_right = 12
		cs.border_width_left   = 1
		cs.border_width_right  = 1
		cs.border_width_top    = 1
		cs.border_width_bottom = 1
		cs.border_color = Color(1, 1, 1, 0.12)
		cs.set_content_margin_all(12)
		card.add_theme_stylebox_override("panel", cs)
		vbox.add_child(card)

		var hbox = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 14)
		card.add_child(hbox)

		var left = VBoxContainer.new()
		left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		left.add_theme_constant_override("separation", 3)
		hbox.add_child(left)

		var ql = Label.new()
		ql.text = q["icon"] + "  " + q["label"]
		ql.add_theme_font_size_override("font_size", 17 if not is_portrait else 21)
		ql.add_theme_color_override("font_color", Color(1, 1, 1, 0.95))
		left.add_child(ql)

		var qd = Label.new()
		qd.text = q["desc"]
		qd.add_theme_font_size_override("font_size", 12 if not is_portrait else 14)
		qd.add_theme_color_override("font_color", Color(0.72, 0.75, 0.85))
		qd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		left.add_child(qd)

		var bt = Label.new()
		bt.text = "\u23F1 Best: " + Global.get_best_time_str(q["type"])
		bt.add_theme_font_size_override("font_size", 11 if not is_portrait else 13)
		bt.add_theme_color_override("font_color", Color(0.4, 0.9, 0.55))
		left.add_child(bt)

		# Play button
		var pbtn = Button.new()
		pbtn.text = "\u25B6  Play"
		pbtn.add_theme_font_size_override("font_size", 15 if not is_portrait else 18)
		pbtn.custom_minimum_size = Vector2(90, 54) if not is_portrait else Vector2(110, 68)
		pbtn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var pn = StyleBoxFlat.new()
		pn.bg_color              = Color(0.12, 0.42, 0.20, 0.95)
		pn.corner_radius_top_left     = 10
		pn.corner_radius_top_right    = 10
		pn.corner_radius_bottom_left  = 10
		pn.corner_radius_bottom_right = 10
		pn.set_content_margin_all(10)
		var ph = pn.duplicate()
		ph.bg_color = Color(0.18, 0.62, 0.28, 1.0)
		pbtn.add_theme_stylebox_override("normal",  pn)
		pbtn.add_theme_stylebox_override("hover",   ph)
		pbtn.add_theme_stylebox_override("pressed", pn)
		hbox.add_child(pbtn)

		var qt = q["type"]
		pbtn.pressed.connect(func():
			Global.play_click()
			overlay.queue_free()
			_launch_simulator(qt)
		)

	vbox.add_child(HSeparator.new())

	# Cancel button
	var cancel = Button.new()
	cancel.text = "\u2715  Cancel"
	cancel.add_theme_font_size_override("font_size", 14 if not is_portrait else 17)
	cancel.custom_minimum_size.y = 44
	var cn = StyleBoxFlat.new()
	cn.bg_color              = Color(0.18, 0.08, 0.08, 0.85)
	cn.corner_radius_top_left     = 10
	cn.corner_radius_top_right    = 10
	cn.corner_radius_bottom_left  = 10
	cn.corner_radius_bottom_right = 10
	cn.set_content_margin_all(8)
	cancel.add_theme_stylebox_override("normal", cn)
	cancel.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	cancel.pressed.connect(func():
		Global.play_click()
		overlay.queue_free()
	)
	vbox.add_child(cancel)

func _launch_simulator(quest_type: String = "") -> void:
	print("[SelectModes] Launching PC Quest Map Mode with quest type: ", quest_type)
	Global.reset_mode_states()
	Global.is_simulator_mode = true
	Global.is_tutorial_mode = false
	Global.is_pc_quest_mode = true
	if quest_type != "":
		Global.simulator_quest_type = quest_type
	Global.stop_music()
	get_tree().change_scene_to_file("res://scenes/pc_quest.tscn")

# --- TUTORIAL BUTTON ---
func _on_tutorial_pressed() -> void:
	print("Transitioning to PC Assembly Tutorial...")
	Global.stop_music()
	get_tree().change_scene_to_file("res://scenes/tutorial.tscn")

# --- FREE BUILD MODE BUTTON ---
func _on_free_build_pressed() -> void:
	print("Transitioning to Free Build Mode...")
	Global.reset_mode_states()
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.stop_music()
	get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")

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
