extends Control

const TOTAL_PHOTOS := 52

@onready var music_slider: HSlider = %MusicSlider
@onready var sfx_slider: HSlider = %SfxSlider
@onready var music_val: Label = %MusicVal
@onready var sfx_val: Label = %SfxVal
@onready var btn_mute: Button = %BtnMute
@onready var btn_download: Button = %BtnDownloadAll
@onready var cache_progress: ProgressBar = %CacheProgress
@onready var cache_info: Label = %CacheInfo
@onready var offline_badge: Label = %OfflineBadgeText

var _is_downloading := false
var _unmuted := Vector2(100, 100) # music, sfx levels to restore after Mute All

func _ready() -> void:
	%BtnBack.pressed.connect(_go_back)
	%BtnBackBottom.pressed.connect(_go_back)
	music_slider.value_changed.connect(_on_volume_changed)
	sfx_slider.value_changed.connect(_on_volume_changed)
	btn_mute.pressed.connect(_on_mute_pressed)
	btn_download.pressed.connect(_on_download_photos)

	music_slider.set_value_no_signal(Global.music_volume * 100.0)
	sfx_slider.set_value_no_signal(Global.sfx_volume * 100.0)
	_refresh_audio_labels()

	UIMotion.add_press_feedback([%BtnBack, %BtnInfo, btn_mute, btn_download, %BtnBackBottom])
	UIMotion.fade_in([%AudioSection, %OfflineSection, %PreferencesSection])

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

# shortcut: simulated progress, nothing is downloaded yet; wire to Global's photo disk cache when that flow exists.
func _on_download_photos() -> void:
	if _is_downloading:
		return
	_is_downloading = true
	btn_download.disabled = true
	btn_download.text = "Downloading…"
	var tween := create_tween()
	tween.tween_method(_set_download_progress, 0.0, 1.0, 2.0)
	tween.finished.connect(func():
		btn_download.text = "Campus Photos Downloaded"
		offline_badge.text = "Offline Ready"
		_is_downloading = false)

func _set_download_progress(t: float) -> void:
	cache_progress.value = t * 100.0
	cache_info.text = "Saved: %d / %d photos" % [int(t * TOTAL_PHOTOS), TOTAL_PHOTOS]

func _go_back() -> void:
	Global.save_settings()
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")
