extends Control

@onready var music_slider: HSlider = %MusicSlider
@onready var sfx_slider: HSlider = %SfxSlider
@onready var music_val: Label = %MusicVal
@onready var sfx_val: Label = %SfxVal
@onready var btn_mute: Button = %BtnMute
@onready var btn_download: Button = %BtnDownloadAll
@onready var cache_progress: ProgressBar = %CacheProgress
@onready var cache_info: Label = %CacheInfo
@onready var offline_badge: Label = %OfflineBadgeText
@onready var check_haptics: CheckButton = %CheckHaptics
@onready var check_contrast: CheckButton = %CheckHighContrast

var _unmuted := Vector2(100, 100) # music, sfx levels to restore after Mute All
var _about: Control

# offline photos: what is on disk and total known places (synced via Global)
var _saved := 0
var _total := 0

func _ready() -> void:
	%BtnBack.pressed.connect(_go_back)
	%BtnBackBottom.pressed.connect(_go_back)
	%BtnInfo.pressed.connect(_show_about)
	music_slider.value_changed.connect(_on_volume_changed)
	sfx_slider.value_changed.connect(_on_volume_changed)
	btn_mute.pressed.connect(_on_mute_pressed)
	btn_download.pressed.connect(_on_download_photos)

	music_slider.set_value_no_signal(Global.music_volume * 100.0)
	sfx_slider.set_value_no_signal(Global.sfx_volume * 100.0)
	_refresh_audio_labels()

	check_haptics.set_pressed_no_signal(Global.haptics_enabled)
	check_contrast.set_pressed_no_signal(Global.high_contrast)
	check_haptics.toggled.connect(func(on: bool): Global.haptics_enabled = on)
	check_contrast.toggled.connect(func(on: bool): Global.high_contrast = on)

	Global.photo_preload_progress.connect(_on_preload_progress)
	_count_saved()
	_show_offline()

	UIMotion.add_press_feedback([%BtnBack, %BtnInfo, btn_mute, btn_download, %BtnBackBottom])
	UIMotion.fade_in([%AudioSection, %OfflineSection, %PreferencesSection])

## Android Back arrives as a notification (quit_on_go_back is off), not as a button.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if is_instance_valid(_about):
			_about.queue_free()
		else:
			_go_back()

func _is_muted() -> bool:
	return music_slider.value == 0 and sfx_slider.value == 0

func _on_volume_changed(_value: float) -> void:
	Global.music_volume = music_slider.value / 100.0
	Global.sfx_volume = sfx_slider.value / 100.0
	Global._apply_saved_audio()
	_refresh_audio_labels()

func _refresh_audio_labels() -> void:
	music_val.text = "%d%%" % int(music_slider.value)
	sfx_val.text = "%d%%" % int(sfx_slider.value)
	btn_mute.text = "Unmute" if _is_muted() else "Mute All"

func _on_mute_pressed() -> void:
	if _is_muted():
		if _unmuted == Vector2.ZERO:
			_unmuted = Vector2(100, 100)
		music_slider.value = _unmuted.x
		sfx_slider.value = _unmuted.y
	else:
		_unmuted = Vector2(music_slider.value, sfx_slider.value)
		music_slider.value = 0
		sfx_slider.value = 0

## About card in the app's own Card style; OK, a tap outside or Back closes it.
func _show_about() -> void:
	if is_instance_valid(_about):
		return
	_about = ColorRect.new()
	_about.color = Color(0, 0, 0, 0.55)
	_about.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_about.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_about.queue_free())
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_about.add_child(center)
	var card := PanelContainer.new()
	card.theme_type_variation = &"Card"
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	card.custom_minimum_size.x = 440
	center.add_child(card)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	var title := Label.new()
	title.theme_type_variation = &"HeadingMD"
	title.text = "About WayFinder"
	var body := Label.new()
	body.theme_type_variation = &"BodyMuted"
	body.text = "WayFinder v1.0.0\nCampus Navigation & Quest"
	var ok := Button.new()
	ok.theme_type_variation = &"PrimaryButton"
	ok.text = "OK"
	ok.pressed.connect(_about.queue_free)
	box.add_child(title)
	box.add_child(body)
	box.add_child(ok)
	add_child(_about)
	ok.grab_focus()

# --- offline photos -----------------------------------------------------------

## Every place photo the app knows about (the splash screen loads the places).
func _count_saved() -> void:
	var counts := Global.get_photo_cache_counts()
	_saved = counts.x
	_total = counts.y

func _on_preload_progress(cached_count: int, total_count: int) -> void:
	_saved = cached_count
	_total = total_count
	_show_offline()

func _show_offline() -> void:
	var busy := Global.is_photo_preload_busy()
	var failed := Global.bg_photo_failed_count
	var done := _total > 0 and _saved == _total
	cache_progress.value = 100.0 * _saved / _total if _total > 0 else 0.0
	cache_info.text = "Saved: %d / %d photos" % [_saved, _total] if _total > 0 else "Places not loaded"
	offline_badge.text = "Offline Ready" if done else "Not saved"
	btn_download.disabled = busy or done or _total == 0
	if busy:
		btn_download.text = "Downloading…"
	elif _total == 0:
		btn_download.text = "Connect to the internet first"
	elif done:
		btn_download.text = "Campus Photos Downloaded"
	elif failed > 0:
		btn_download.text = "%d failed, tap to retry" % failed
	else:
		btn_download.text = "Download Campus Photos"

func _on_download_photos() -> void:
	if Global.is_photo_preload_busy():
		return
	Global.preload_all_photos_in_background()
	_show_offline()

func _go_back() -> void:
	Global.save_settings()
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")
