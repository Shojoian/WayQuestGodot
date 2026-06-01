extends Control

const MAIN_MENU = "res://scenes/panomenu.tscn"

func _ready() -> void:
	# Fade in panel
	$MenuPanel.modulate.a = 0
	var f_tween = create_tween()
	f_tween.tween_property($MenuPanel, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_SINE)
	
	Global.register_buttons(self)
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)
	
	# Initialize slider values from current bus volumes
	var music_slider = %MusicSlider
	var sfx_slider = %SFXSlider
	
	music_slider.value = db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("Music")))
	sfx_slider.value = db_to_linear(AudioServer.get_bus_volume_db(AudioServer.get_bus_index("SFX")))
	
	music_slider.value_changed.connect(_on_music_volume_changed)
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	
	# Initialize graphics quality slider
	var graphics_slider = %GraphicsSlider
	if graphics_slider:
		graphics_slider.value = Global.graphics_quality
		_update_graphics_label(Global.graphics_quality)
		graphics_slider.value_changed.connect(_on_graphics_quality_changed)
	
	# Initialize sensitivity slider
	var sens_slider = %SensSlider
	if sens_slider:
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
	
	# Add micro-animations to buttons
	var back_btn = %BackButton
	if back_btn:
		back_btn.mouse_entered.connect(_on_button_hover.bind(back_btn))
		back_btn.mouse_exited.connect(_on_button_unhover.bind(back_btn))
		back_btn.pivot_offset = back_btn.size / 2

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
	if is_portrait:
		# Wider panel, label above
		if panel:
			panel.offset_left  = -220
			panel.offset_right = 220
			panel.offset_top   = -370
			panel.offset_bottom = 370
		# Bigger touch targets
		if back_btn:
			back_btn.custom_minimum_size.y = 64
			back_btn.add_theme_font_size_override("font_size", 18)
		for s in sliders:
			if s: s.custom_minimum_size.y = 48
	else:
		# Standard landscape layout
		if panel:
			panel.offset_left  = -200
			panel.offset_right = 200
			panel.offset_top   = -330
			panel.offset_bottom = 330
		if back_btn:
			back_btn.custom_minimum_size.y = 45
			back_btn.add_theme_font_size_override("font_size", 14)
		for s in sliders:
			if s: s.custom_minimum_size.y = 0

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
	get_tree().change_scene_to_file(MAIN_MENU)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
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
	else:
		lbl.text = "MAX"

func _on_speech_volume_changed(value: float) -> void:
	Global.speech_volume = value
	var pct = %SpeechPercent
	if pct: pct.text = "%d%%" % int(value * 100)
	
	# Play TTS volume preview with the friendly, natural female teacher voice
	var tts_vol = int(value * 100)
	DisplayServer.tts_stop()
	var voice_id = Global.get_female_voice()
	DisplayServer.tts_speak("Voice volume " + str(int(value * 100)) + " percent.", voice_id, tts_vol, 1.05, 0.95)
