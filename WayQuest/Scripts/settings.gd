extends Control

const MAIN_MENU = "res://scenes/panomenu.tscn"

## Set to true before adding the scene when it is opened from the pause menu: no background, and
## "Back" closes the screen instead of leaving for the main menu.
var embedded: bool = false
signal closed

var fullscreen_btn: CheckBox = null
var borderless_btn: CheckBox = null
var _grid: GridContainer
var _left: VBoxContainer       # audio and display
var _right: VBoxContainer      # controls and comfort

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)

	Global.register_buttons(self)
	if embedded:
		var bg := get_node_or_null("Background")
		if bg:
			bg.color.a = 0.93        # a solid backdrop, so the game's HUD does not show through the text
		var back := get_node_or_null("%BackButton") as Button
		if back:
			back.text = "BACK"

	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

	# Initialize slider values from current bus volumes
	var music_slider = %MusicSlider
	var sfx_slider = %SFXSlider

	music_slider.value = db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")))
	sfx_slider.value = db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")))

	music_slider.value_changed.connect(_on_music_volume_changed)
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	%MusicPercent.text = "%d%%" % int(music_slider.value * 100)
	%SFXPercent.text = "%d%%" % int(sfx_slider.value * 100)

	# Initialize graphics quality slider
	var graphics_slider = %GraphicsSlider
	if graphics_slider:
		graphics_slider.value = Global.graphics_quality
		_update_graphics_label(Global.graphics_quality)
		graphics_slider.value_changed.connect(_on_graphics_quality_changed)

	# Initialize sensitivity slider
	var sens_slider = %SensSlider
	if sens_slider:
		if Global.is_mobile:
			sens_slider.max_value = 0.02      # phones: more room at the fast end for the touch look
		sens_slider.value = Global.mouse_sensitivity
		_update_sens_label(Global.mouse_sensitivity)
		sens_slider.value_changed.connect(_on_sensitivity_changed)

	# Initialize speech volume slider
	var speech_slider = %SpeechSlider
	if speech_slider:
		speech_slider.value = Global.speech_volume
		var pct = %SpeechPercent
		if pct: pct.text = "%d%%" % int(Global.speech_volume * 100)
		speech_slider.value_changed.connect(_on_speech_volume_changed)

	_build_columns()
	_build_controls_section()
	_build_audio_toggles()
	if not Global.is_mobile:
		_initialize_screen_settings()

	if Global.mobile_ui and not Global.is_portrait:
		_phone_header()

	# Add micro-animations to buttons
	var back_btn = %BackButton
	if back_btn:
		back_btn.mouse_entered.connect(_on_button_hover.bind(back_btn))
		back_btn.mouse_exited.connect(_on_button_unhover.bind(back_btn))
		back_btn.pivot_offset = back_btn.size / 2

## Two columns on wide screens (one column in portrait): the existing sliders go left/right, the new
## sections are added below them. Moving the nodes keeps their %unique names working.
func _build_columns() -> void:
	var scroll_vbox := _scroll_vbox()
	if scroll_vbox == null:
		return
	_grid = GridContainer.new()
	_grid.columns = 1 if Global.is_portrait else 2
	_grid.add_theme_constant_override("h_separation", 48)
	_grid.add_theme_constant_override("v_separation", 16)
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var room := MarginContainer.new()          # keeps the right column's values clear of the scroll bar
	room.add_theme_constant_override("margin_right", 18)
	room.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll_vbox.add_child(room)
	room.add_child(_grid)
	_left = _column()
	_right = _column()
	_grid.add_child(_left)
	_grid.add_child(_right)
	_left.add_child(_heading("🔊  AUDIO"))
	for n in ["MusicLabel", "MusicRow", "HSeparator", "SFXLabel", "SFXRow", "HSeparator2", "SpeechLabel", "SpeechRow", "HSeparatorSpeech", "GraphicsLabel", "GraphicsRow", "HSeparator4"]:
		var node := scroll_vbox.get_node_or_null(n)
		if node:
			node.reparent(_left, false)
	_right.add_child(_heading("🎮  CONTROLS & COMFORT"))
	for n in ["SensLabel", "SensRow", "HSeparator5"]:
		var node := scroll_vbox.get_node_or_null(n)
		if node:
			node.reparent(_right, false)


func _scroll_vbox() -> VBoxContainer:
	return get_node_or_null("MenuPanel/MarginContainer/VBoxContainer/ScrollContainer/ScrollVBox") as VBoxContainer


func _column() -> VBoxContainer:
	var c := VBoxContainer.new()
	c.add_theme_constant_override("separation", 12)
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	return c


func _heading(text: String) -> Label:
	var ls := LabelSettings.new()
	ls.font_color = Color(0.0, 0.85, 1.0, 0.95)
	ls.font_size = 15
	var l := Label.new()
	l.text = text
	l.label_settings = ls
	return l


func _label(text: String) -> Label:
	var ls := LabelSettings.new()
	ls.font_color = Color(0.8, 0.9, 1, 0.9)
	var l := Label.new()
	l.text = text
	l.label_settings = ls
	return l


## An on/off check box (a tick when on) that saves the setting and plays a tiny on/off click.
func _check(text: String, value: bool, on_toggled: Callable) -> CheckBox:
	var cb := CheckBox.new()
	cb.text = "  " + text
	cb.button_pressed = value
	cb.focus_mode = Control.FOCUS_NONE
	cb.custom_minimum_size.y = 40
	cb.add_theme_color_override("font_color", Color(0.8, 0.9, 1, 0.95))
	cb.add_theme_color_override("font_hover_color", Color(0.6, 0.85, 1, 1))
	cb.add_theme_color_override("font_pressed_color", Color(0.4, 0.9, 1, 1))
	cb.add_theme_font_size_override("font_size", 15)
	cb.toggled.connect(func(on: bool):
		GameAudio.play("toggle_on" if on else "toggle_off", -8.0)
		on_toggled.call(on)
		Global.save_settings()
	)
	return cb


## Dominant hand (a pair of radio buttons) and the comfort switches.
func _build_controls_section() -> void:
	if _right == null:
		return
	if Global.mobile_ui:
		_build_ui_size()
	_right.add_child(_label("✋  DOMINANT HAND"))
	var hand_row := HBoxContainer.new()
	hand_row.add_theme_constant_override("separation", 24)
	_right.add_child(hand_row)
	var hand_group := ButtonGroup.new()
	for h in ["right", "left"]:
		var rb := CheckBox.new()       # a CheckBox inside a ButtonGroup is drawn as a radio button
		rb.name = "RightHandButton" if h == "right" else "LeftHandButton"
		rb.text = "  Right hand" if h == "right" else "  Left hand"
		rb.button_group = hand_group
		rb.button_pressed = Global.dominant_hand == h
		rb.focus_mode = Control.FOCUS_NONE
		rb.custom_minimum_size.y = 40
		rb.add_theme_font_size_override("font_size", 15)
		rb.add_theme_color_override("font_color", Color(0.8, 0.9, 1, 0.95))
		# The same box as the checks below (Godot's own radio dot was tiny and sat at the top)
		rb.add_theme_icon_override("radio_checked", preload("res://Scripts/ui/UiKit.gd").texture("check_on"))
		rb.add_theme_icon_override("radio_unchecked", preload("res://Scripts/ui/UiKit.gd").texture("check_off"))
		rb.pressed.connect(_on_dominant_hand_chosen.bind(h))
		hand_row.add_child(rb)
	_right.add_child(HSeparator.new())
	if Global.mobile_ui:
		_right.add_child(_check("Joystick lock (it stays in one place)", Global.joystick_lock, func(on): Global.joystick_lock = on))
	_right.add_child(_check("View bobbing (head sway when walking)", Global.view_bobbing, func(on): Global.view_bobbing = on))
	_right.add_child(_check("Camera shake (placing parts, finishing a mission)", Global.camera_shake, func(on): Global.camera_shake = on))
	_right.add_child(_check("Vibration (notifications, phone and gamepad)", Global.vibration_enabled, func(on):
		Global.vibration_enabled = on
		if on:
			GameAudio.vibrate(80)))
	_right.add_child(_check("Loading screen tips", Global.show_loading_tips, func(on): Global.show_loading_tips = on))
	if Global.is_mobile:
		_add_benchmark_button()


## Phones: drawn like the mobile UI concept: "Settings" at the top-left with BACK at the top-right
## (instead of a full-width button at the bottom), so the lists get the room.
func _phone_header() -> void:
	var panel := get_node_or_null("MenuPanel") as PanelContainer
	var vb := get_node_or_null("MenuPanel/MarginContainer/VBoxContainer") as VBoxContainer
	var title := vb.get_node_or_null("Label") as Label if vb else null
	var back := get_node_or_null("%BackButton") as Button
	if panel == null or vb == null or title == null or back == null:
		return
	panel.add_theme_stylebox_override("panel", PhoneStyle.card(20))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	vb.add_child(head)
	vb.move_child(head, 0)
	title.reparent(head, false)
	title.label_settings = null
	title.text = "Settings"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", PhoneStyle.font(800))
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", PhoneStyle.TEXT)
	back.reparent(head, false)
	back.text = "BACK"
	PhoneStyle.button(back, &"default", 16)
	back.custom_minimum_size = Vector2(130, 52)
	back.size_flags_horizontal = Control.SIZE_SHRINK_END


## Phones only: how big menus, buttons and text are (MobileUI). Applies at once so the player sees it.
func _build_ui_size() -> void:
	_right.add_child(_label("🔍  UI SIZE"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_right.add_child(row)
	var names: Array = preload("res://Scripts/ui/MobileUI.gd").SIZE_NAMES
	var buttons: Array[Button] = []
	for i in names.size():
		var b := Button.new()
		b.text = names[i]
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		row.add_child(b)
		buttons.append(b)
	var restyle := func():
		for j in buttons.size():
			UITheme.button(buttons[j], &"tab_active" if j == Global.ui_size else &"tab", 14)
	restyle.call()
	for i in buttons.size():
		buttons[i].pressed.connect(func():
			if Global.ui_size == i:
				return
			GameAudio.play("toggle_on", -8.0)
			Global.ui_size = i
			Global.mobile_ui.call("apply_size")
			Global.save_settings()
			restyle.call())
	var note := _label("Makes menus, buttons and text bigger or smaller on this phone.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.label_settings.font_size = 13
	_right.add_child(note)
	_right.add_child(HSeparator.new())


## Phones only: Settings > Benchmark plays the scenes by itself and measures them (MobileBenchmark).
func _add_benchmark_button() -> void:
	_right.add_child(HSeparator.new())
	_right.add_child(_label("⚡  AUTO OPTIMIZE"))
	var opt_note := _label("Tests this phone once (about 1 minute) and sets Graphics to the highest level it runs smoothly. Nothing is saved to your progress.")
	opt_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	opt_note.add_theme_font_size_override("font_size", 12)
	_right.add_child(opt_note)
	var opt := Button.new()
	opt.name = "AutoOptimizeButton"
	opt.text = "Auto Optimize"
	opt.custom_minimum_size.y = 44
	UITheme.button(opt, &"primary", 14)
	opt.pressed.connect(func():
		Global.play_click()
		Global.save_settings()
		Global._start_benchmark("optimize"))
	_right.add_child(opt)
	_right.add_child(HSeparator.new())
	_right.add_child(_label("📊  BENCHMARK"))
	var note := _label("Plays the game scenes by itself for about 2 minutes and measures how smooth they run on this device. Nothing is saved to your progress.")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	_right.add_child(note)
	var bench := Button.new()
	bench.name = "BenchmarkButton"
	bench.text = "Run Benchmark"
	bench.custom_minimum_size.y = 44
	UITheme.button(bench, &"secondary", 14)
	bench.pressed.connect(_ask_benchmark)
	_right.add_child(bench)


func _build_audio_toggles() -> void:
	if _left == null:
		return
	_left.add_child(_check("Ambient room sound and music", Global.ambience_enabled, func(on): Global.ambience_enabled = on))


func _on_dominant_hand_chosen(hand: String) -> void:
	Global.play_click()
	Global.dominant_hand = hand
	Global.save_settings()


func _initialize_screen_settings() -> void:
	var scroll_vbox: Control = _left if _left else _scroll_vbox()
	if not scroll_vbox:
		return

	var label_settings_normal = LabelSettings.new()
	label_settings_normal.font_color = Color(0.8, 0.9, 1, 0.9)

	var screen_label = Label.new()
	screen_label.text = "🖥️  DISPLAY"
	screen_label.label_settings = label_settings_normal
	scroll_vbox.add_child(screen_label)

	var screen_row = VBoxContainer.new()
	screen_row.add_theme_constant_override("separation", 4)
	scroll_vbox.add_child(screen_row)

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

func _on_fullscreen_toggled(toggled_on: bool) -> void:
	Global.play_click()
	if DisplayServer.get_name() != "headless":
		if toggled_on:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)
			if borderless_btn:
				borderless_btn.set_pressed_no_signal(false)
		else:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)

func _on_borderless_toggled(toggled_on: bool) -> void:
	Global.play_click()
	if DisplayServer.get_name() != "headless":
		if toggled_on:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
			if fullscreen_btn:
				fullscreen_btn.set_pressed_no_signal(false)
		else:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, false)

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("%MenuPanel")
	var back_btn = get_node_or_null("%BackButton")
	var sliders = [
		get_node_or_null("%MusicSlider"),
		get_node_or_null("%SFXSlider"),
		get_node_or_null("%GraphicsSlider"),
		get_node_or_null("%SpeechSlider"),
		get_node_or_null("%SensSlider"),
	]
	var view := get_viewport_rect().size
	if _grid:
		_grid.columns = 1 if is_portrait else 2
	if panel:
		# Wide in landscape (two columns), narrow in portrait; always inside the window.
		var half_w := minf(220.0 if is_portrait else 480.0, view.x * 0.5 - 12.0)
		var half_h := minf(370.0 if is_portrait else 330.0, view.y * 0.5 - 10.0)
		panel.offset_left = -half_w
		panel.offset_right = half_w
		panel.offset_top = -half_h
		panel.offset_bottom = half_h
	if is_portrait:
		if back_btn:
			back_btn.custom_minimum_size.y = 64
			back_btn.add_theme_font_size_override("font_size", 18)
		for sl in sliders:
			if sl: sl.custom_minimum_size.y = 48
	else:
		if back_btn:
			back_btn.custom_minimum_size.y = 45
			back_btn.add_theme_font_size_override("font_size", 14)
		for sl in sliders:
			if sl: sl.custom_minimum_size.y = 0

func _on_music_volume_changed(value: float) -> void:
	var bus_idx = AudioServer.get_bus_index("Music")
	if value <= 0.01:
		AudioServer.set_bus_mute(bus_idx, true)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	# Update percentage label
	var pct = %MusicPercent
	if pct: pct.text = "%d%%" % int(value * 100)

func _on_sfx_volume_changed(value: float) -> void:
	var bus_idx = AudioServer.get_bus_index("SFX")
	if value <= 0.01:
		AudioServer.set_bus_mute(bus_idx, true)
	else:
		AudioServer.set_bus_mute(bus_idx, false)
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(value))
	# Play a click so user can hear the volume change
	Global.play_click()
	# Update percentage label
	var pct = %SFXPercent
	if pct: pct.text = "%d%%" % int(value * 100)

func _on_button_hover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

func _on_back_pressed() -> void:
	if embedded:
		Global.play_click()
		closed.emit()
		queue_free()
		return
	LoadingScreen.go(MAIN_MENU)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_on_back_pressed()

func _on_graphics_quality_changed(value: float) -> void:
	var level = int(value)
	Global.apply_graphics_settings(level)
	_update_graphics_label(level)
	Global.play_click()

func _update_graphics_label(level: int) -> void:
	var pct = %GraphicsPercent
	if pct:
		match level:
			0: pct.text = "LOW"
			1: pct.text = "MEDIUM"
			2: pct.text = "HIGH"
			3: pct.text = "ULTRA"
		# Phones: the level is a phone profile (MobileTuner), shown with its 3D resolution
		var tuner = get_node_or_null("/root/LoadingScreen/MobileTuner")
		if tuner:
			pct.text += "  ·  3D %d%%" % int(float(tuner.LEVELS[clampi(level, 0, 3)]["scale"]) * 100.0)

func _on_sensitivity_changed(value: float) -> void:
	Global.mouse_sensitivity = value
	_update_sens_label(value)

func _update_sens_label(value: float) -> void:
	var lbl = %SensPercent
	if not lbl:
		return
	if value <= 0.002:
		lbl.text = "SLOW"
	elif value <= 0.004:
		lbl.text = "MED"
	elif value <= 0.007:
		lbl.text = "FAST"
	elif value <= 0.01 or not Global.is_mobile:
		lbl.text = "MAX" if not Global.is_mobile else "VERY FAST"
	else:
		lbl.text = "MAX" if value >= 0.019 else "ULTRA FAST"      # phones go up to 0.02

func _on_speech_volume_changed(value: float) -> void:
	Global.speech_volume = value
	var pct = %SpeechPercent
	if pct: pct.text = "%d%%" % int(value * 100)

	# Play TTS volume preview with the friendly, natural female teacher voice
	TTSManager.stop()
	TTSManager.speak("Voice volume " + str(int(value * 100)) + " percent.", "sophie")


## Which benchmark: the setting in use, or every graphics level from Low to Ultra.
func _ask_benchmark() -> void:
	Global.play_click()
	var layer := CanvasLayer.new()
	layer.name = "BenchmarkChoice"
	layer.layer = 1500
	add_child(layer)
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(shade)
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", UITheme.panel(14))
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	shade.add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 440
	box.add_child(v)
	v.add_child(UITheme.label("Run Benchmark", 18, UITheme.ACCENT))
	for spec in [["BenchCurrent", "Current setting, finds what slows it  (about 8 min)", "current", &"primary"], ["BenchAll", "All graphics, Low to Ultra  (about 7 min)", "all", &"secondary"]]:
		var b := Button.new()
		b.name = spec[0]
		b.text = spec[1]
		b.custom_minimum_size.y = 48
		UITheme.button(b, spec[3], 14)
		var m: String = spec[2]
		b.pressed.connect(func():
			Global.play_click()
			Global.save_settings()
			layer.queue_free()
			Global._start_benchmark(m))
		v.add_child(b)
	var cancel := Button.new()
	cancel.name = "BenchCancel"
	cancel.text = "Cancel"
	UITheme.button(cancel, &"ghost", 13)
	cancel.pressed.connect(func():
		Global.play_click()
		layer.queue_free())
	v.add_child(cancel)
