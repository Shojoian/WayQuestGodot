extends Control

const MAIN_MENU = "res://scenes/mainmenu.tscn"

var fullscreen_btn: CheckBox = null
var borderless_btn: CheckBox = null

var download_offline_btn: Button = null
var offline_status_label: Label = null
var _offline_download_http: HTTPRequest = null
var _offline_download_queue: Array = []
var _offline_download_total: int = 0
var _offline_download_done: int = 0
var _offline_current_path: String = ""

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
	
	_initialize_screen_settings()
	_initialize_offline_cache_settings()
	
	# Add micro-animations to buttons
	var back_btn = %BackButton
	if back_btn:
		back_btn.mouse_entered.connect(_on_button_hover.bind(back_btn))
		back_btn.mouse_exited.connect(_on_button_unhover.bind(back_btn))
		back_btn.pivot_offset = back_btn.size / 2

func _initialize_screen_settings() -> void:
	var scroll_vbox = get_node_or_null("MenuPanel/MarginContainer/VBoxContainer/ScrollContainer/ScrollVBox")
	if not scroll_vbox:
		return
		
	var label_settings_normal = LabelSettings.new()
	label_settings_normal.font_color = Color(0.8, 0.9, 1, 0.9)
	
	var screen_label = Label.new()
	screen_label.text = "🖥️  SCREEN SETTINGS"
	screen_label.label_settings = label_settings_normal
	scroll_vbox.add_child(screen_label)
	
	var screen_row = HBoxContainer.new()
	screen_row.add_theme_constant_override("separation", 20)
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

func _initialize_offline_cache_settings() -> void:
	var scroll_vbox = get_node_or_null("MenuPanel/MarginContainer/VBoxContainer/ScrollContainer/ScrollVBox")
	if not scroll_vbox:
		return
		
	var sep = HSeparator.new()
	sep.modulate = Color(0.3, 0.5, 0.8, 0.4)
	scroll_vbox.add_child(sep)
	
	var label_settings_normal = LabelSettings.new()
	label_settings_normal.font_color = Color(0.8, 0.9, 1, 0.9)
	
	var offline_label = Label.new()
	offline_label.text = "📦  OFFLINE CAMPUS DATA"
	offline_label.label_settings = label_settings_normal
	scroll_vbox.add_child(offline_label)
	
	offline_status_label = Label.new()
	offline_status_label.text = _get_cache_status_text()
	offline_status_label.add_theme_font_size_override("font_size", 12)
	offline_status_label.add_theme_color_override("font_color", Color(0.6, 0.8, 1, 0.8))
	scroll_vbox.add_child(offline_status_label)
	
	download_offline_btn = Button.new()
	download_offline_btn.text = "📥 Download All For Offline Use"
	download_offline_btn.focus_mode = Control.FOCUS_NONE
	download_offline_btn.custom_minimum_size = Vector2(0, 36)
	download_offline_btn.pressed.connect(_start_offline_download)
	scroll_vbox.add_child(download_offline_btn)

func _get_cache_status_text() -> String:
	var total = Global.nodes_data.size()
	if total == 0:
		return "Cached campus data ready."
	var cached_count = 0
	for nid in Global.nodes_data:
		var path = Global.nodes_data[nid].get("photo_path", "")
		if path != "" and Global.has_image_in_disk_cache(path):
			cached_count += 1
	return "Saved offline: %d / %d Panospheres" % [cached_count, total]

func _start_offline_download() -> void:
	Global.play_click()
	if _offline_download_http and _offline_download_queue.size() > 0:
		return
		
	_offline_download_queue.clear()
	for nid in Global.nodes_data:
		var path = Global.nodes_data[nid].get("photo_path", "")
		if path != "" and not Global.has_image_in_disk_cache(path):
			if not _offline_download_queue.has(path):
				_offline_download_queue.append(path)
				
	if _offline_download_queue.is_empty():
		if offline_status_label:
			offline_status_label.text = "✔ All %d Panospheres already saved for offline use!" % Global.nodes_data.size()
		return
		
	_offline_download_total = _offline_download_queue.size()
	_offline_download_done = 0
	if download_offline_btn:
		download_offline_btn.disabled = true
		download_offline_btn.text = "Downloading..."
		
	if not _offline_download_http:
		_offline_download_http = HTTPRequest.new()
		_offline_download_http.name = "OfflineDownloadHttp"
		_offline_download_http.timeout = 30.0
		add_child(_offline_download_http)
		_offline_download_http.request_completed.connect(_on_offline_file_downloaded)
		
	_pump_offline_download()

func _pump_offline_download() -> void:
	if _offline_download_queue.is_empty():
		if download_offline_btn:
			download_offline_btn.disabled = false
			download_offline_btn.text = "✔ Download Complete"
		if offline_status_label:
			offline_status_label.text = "✔ All %d Panospheres saved! Ready for offline use." % Global.nodes_data.size()
		return
		
	var next_path = _offline_download_queue.pop_front()
	if Global.has_image_in_disk_cache(next_path):
		_offline_download_done += 1
		_pump_offline_download()
		return
		
	_offline_current_path = next_path
	if offline_status_label:
		offline_status_label.text = "Downloading (%d / %d): %s" % [_offline_download_done + 1, _offline_download_total, next_path]
	var url = Global.pano_base_url + next_path
	_offline_download_http.request(url)

func _on_offline_file_downloaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200 and body.size() > 4096:
		Global.save_image_to_disk_cache(_offline_current_path, body)
	_offline_download_done += 1
	_offline_current_path = ""
	_pump_offline_download()

func _update_layout(is_portrait: bool) -> void:
	var panel = get_node_or_null("%MenuPanel")
	var back_btn = get_node_or_null("%BackButton")
	var sliders = [
		get_node_or_null("%MusicSlider"),
		get_node_or_null("%SFXSlider"),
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

