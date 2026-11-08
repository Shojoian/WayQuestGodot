extends Control

@onready var btn_back: Button = $MarginContainer/VBoxContainer/TopBar/BtnBack
@onready var btn_back_bottom: Button = $MarginContainer/VBoxContainer/BtnBackBottom
@onready var btn_volume: Button = $MarginContainer/VBoxContainer/TopBar/BtnVolume

@onready var music_slider: HSlider = %MusicSlider
@onready var music_label: Label = %MusicVal
@onready var sfx_slider: HSlider = %SfxSlider
@onready var sfx_label: Label = %SfxVal

@onready var btn_download: Button = %BtnDownloadAll
@onready var cache_progress: ProgressBar = %CacheProgress
@onready var percent_label: Label = %PercentLabel
@onready var check_haptics: CheckButton = %CheckHaptics
@onready var check_high_contrast: CheckButton = %CheckHighContrast

@onready var audio_card: PanelContainer = $MarginContainer/VBoxContainer/ScrollContainer/VBoxContainer/AudioSection
@onready var cache_card: PanelContainer = $MarginContainer/VBoxContainer/ScrollContainer/VBoxContainer/OfflineSection
@onready var prefs_card: PanelContainer = $MarginContainer/VBoxContainer/ScrollContainer/VBoxContainer/PreferencesSection

var is_downloading: bool = false

func _ready() -> void:
	btn_back.pressed.connect(_on_back_pressed)
	btn_back_bottom.pressed.connect(_on_back_pressed)
	
	music_slider.value_changed.connect(_on_music_volume_changed)
	sfx_slider.value_changed.connect(_on_sfx_volume_changed)
	btn_download.pressed.connect(_on_download_photos)

	# --- 1. Top Bar Navigation ---
	var circular_btn_sb = StyleBoxFlat.new()
	circular_btn_sb.bg_color = Color(0.12, 0.16, 0.23, 0.85)
	circular_btn_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	circular_btn_sb.set_border_width_all(1)
	circular_btn_sb.set_corner_radius_all(20)
	
	btn_back.text = ""
	btn_back.add_theme_stylebox_override("normal", circular_btn_sb)
	btn_back.add_theme_stylebox_override("hover", circular_btn_sb)
	btn_back.custom_minimum_size = Vector2(46, 46)
	FinalTouchStyler.set_button_text_color(btn_back, Color.WHITE)

	btn_volume.text = ""
	btn_volume.add_theme_stylebox_override("normal", circular_btn_sb)
	btn_volume.add_theme_stylebox_override("hover", circular_btn_sb)
	btn_volume.custom_minimum_size = Vector2(46, 46)
	FinalTouchStyler.set_button_text_color(btn_volume, Color.WHITE)

	var title = $MarginContainer/VBoxContainer/TopBar/TitleBox/Title
	title.text = "SETTINGS"
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color.WHITE)

	var sub = $MarginContainer/VBoxContainer/TopBar/TitleBox/Subtitle
	sub.text = "WayQuest Explorer"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color("#94a3b8"))

	# --- 2. Friendly Green Card Style (Generous Padding) ---
	var card_sb = StyleBoxFlat.new()
	card_sb.bg_color = Color(0.12, 0.16, 0.23, 0.92)
	card_sb.border_color = Color(0.2, 0.28, 0.38, 0.75)
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(24)
	card_sb.content_margin_left = 22
	card_sb.content_margin_right = 22
	card_sb.content_margin_top = 22
	card_sb.content_margin_bottom = 22
	card_sb.shadow_color = Color(0, 0, 0, 0.35)
	card_sb.shadow_size = 14

	audio_card.add_theme_stylebox_override("panel", card_sb)
	cache_card.add_theme_stylebox_override("panel", card_sb)
	prefs_card.add_theme_stylebox_override("panel", card_sb)

	# Badges / Pills
	var badge_sb = StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.063, 0.725, 0.506, 0.15)
	badge_sb.border_color = Color(0.063, 0.725, 0.506, 0.35)
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(12)
	badge_sb.content_margin_left = 12
	badge_sb.content_margin_right = 12
	badge_sb.content_margin_top = 4
	badge_sb.content_margin_bottom = 4

	var audio_badge = audio_card.get_node("MarginContainer/VBoxContainer/HeaderRow/AudioBadge")
	audio_badge.add_theme_stylebox_override("panel", badge_sb)
	audio_badge.get_node("Label").text = "Mute All"
	audio_badge.get_node("Label").add_theme_font_size_override("font_size", 12)
	audio_badge.get_node("Label").add_theme_color_override("font_color", Color("#34d399"))

	var cache_badge = cache_card.get_node("MarginContainer/VBoxContainer/HeaderRow/CacheBadge")
	cache_badge.add_theme_stylebox_override("panel", badge_sb)
	cache_badge.get_node("Label").text = "Offline Ready"
	cache_badge.get_node("Label").add_theme_font_size_override("font_size", 12)
	cache_badge.get_node("Label").add_theme_color_override("font_color", Color("#34d399"))

	# Sliders
	_style_emerald_slider(music_slider)
	_style_emerald_slider(sfx_slider)

	music_label.add_theme_font_size_override("font_size", 14)
	music_label.add_theme_color_override("font_color", Color("#34d399"))
	sfx_label.add_theme_font_size_override("font_size", 14)
	sfx_label.add_theme_color_override("font_color", Color("#34d399"))

	# Inner Cache Box
	var prog_box: PanelContainer = cache_card.get_node("MarginContainer/VBoxContainer/ProgressBox")
	var prog_box_sb = StyleBoxFlat.new()
	prog_box_sb.bg_color = Color(0.06, 0.09, 0.14, 0.85)
	prog_box_sb.border_color = Color(0.18, 0.24, 0.32, 0.7)
	prog_box_sb.set_border_width_all(1)
	prog_box_sb.set_corner_radius_all(16)
	prog_box_sb.content_margin_left = 16
	prog_box_sb.content_margin_right = 16
	prog_box_sb.content_margin_top = 14
	prog_box_sb.content_margin_bottom = 14
	prog_box.add_theme_stylebox_override("panel", prog_box_sb)

	var prog_bg = StyleBoxFlat.new()
	prog_bg.bg_color = Color("#1e293b")
	prog_bg.set_corner_radius_all(5)
	var prog_fill = StyleBoxFlat.new()
	prog_fill.bg_color = Color("#10b981")
	prog_fill.set_corner_radius_all(5)
	cache_progress.add_theme_stylebox_override("background", prog_bg)
	cache_progress.add_theme_stylebox_override("fill", prog_fill)
	cache_progress.custom_minimum_size = Vector2(0, 10)
	cache_progress.show_percentage = false

	# Download Button (Large, Chunky & Prominent)
	var dl_sb = StyleBoxFlat.new()
	dl_sb.bg_color = Color("#10b981") # Emerald
	dl_sb.set_corner_radius_all(20)
	dl_sb.content_margin_left = 22
	dl_sb.content_margin_right = 22
	dl_sb.content_margin_top = 16
	dl_sb.content_margin_bottom = 16
	dl_sb.shadow_color = Color(0.063, 0.725, 0.506, 0.4)
	dl_sb.shadow_size = 14

	btn_download.add_theme_stylebox_override("normal", dl_sb)
	btn_download.add_theme_stylebox_override("hover", dl_sb)
	btn_download.custom_minimum_size = Vector2(0, 58)
	FinalTouchStyler.set_button_text_color(btn_download, Color("#062419"))
	btn_download.add_theme_font_size_override("font_size", 16)
	btn_download.text = "Download Campus Photos"

	# Bottom Back Button (Large, Chunky)
	var bottom_sb = StyleBoxFlat.new()
	bottom_sb.bg_color = Color(0.12, 0.16, 0.23, 0.9)
	bottom_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	bottom_sb.set_border_width_all(1)
	bottom_sb.set_corner_radius_all(20)
	bottom_sb.content_margin_left = 20
	bottom_sb.content_margin_right = 20
	bottom_sb.content_margin_top = 16
	bottom_sb.content_margin_bottom = 16

	btn_back_bottom.add_theme_stylebox_override("normal", bottom_sb)
	btn_back_bottom.add_theme_stylebox_override("hover", bottom_sb)
	btn_back_bottom.custom_minimum_size = Vector2(0, 58)
	btn_back_bottom.text = "BACK TO MENU"
	btn_back_bottom.add_theme_font_size_override("font_size", 16)
	FinalTouchStyler.set_button_text_color(btn_back_bottom, Color("#cbd5e1"))

	_setup_tactile_feedback([btn_back, btn_volume, btn_download, btn_back_bottom])
	_play_card_entrance()

func _style_emerald_slider(slider: HSlider) -> void:
	var track = StyleBoxFlat.new()
	track.bg_color = Color("#182b23")
	track.set_corner_radius_all(4)
	track.content_margin_top = 4
	track.content_margin_bottom = 4
	slider.add_theme_stylebox_override("slider", track)
	slider.custom_minimum_size = Vector2(0, 28)

func _setup_tactile_feedback(buttons: Array) -> void:
	for btn in buttons:
		if btn is Control:
			btn.pivot_offset = btn.custom_minimum_size / 2.0
			btn.button_down.connect(func():
				var tw = create_tween()
				tw.tween_property(btn, "scale", Vector2(0.96, 0.96), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			)
			btn.button_up.connect(func():
				var tw = create_tween()
				tw.tween_property(btn, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			)

func _play_card_entrance() -> void:
	var cards = [audio_card, cache_card, prefs_card]
	for i in range(cards.size()):
		var card = cards[i]
		if is_instance_valid(card):
			card.modulate.a = 0.0
			card.scale = Vector2(0.96, 0.96)
			var delay = 0.06 + (i * 0.08)
			var tw = create_tween()
			tw.tween_interval(delay)
			tw.set_parallel(true)
			tw.tween_property(card, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_back_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")

func _on_music_volume_changed(val: float) -> void:
	music_label.text = str(int(val)) + "%"
	var bus_idx = AudioServer.get_bus_index("Music")
	if bus_idx != -1:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(val / 100.0))

func _on_sfx_volume_changed(val: float) -> void:
	sfx_label.text = str(int(val)) + "%"
	var bus_idx = AudioServer.get_bus_index("SFX")
	if bus_idx != -1:
		AudioServer.set_bus_volume_db(bus_idx, linear_to_db(val / 100.0))

func _on_download_photos() -> void:
	if is_downloading:
		return
	is_downloading = true
	btn_download.disabled = true
	btn_download.text = "Downloading Assets..."
	
	var tween = create_tween()
	tween.tween_method(func(v: float):
		cache_progress.value = v
		percent_label.text = str(int(v)) + "%"
	, 0.0, 100.0, 2.0)
	
	tween.finished.connect(func():
		btn_download.text = "✓  Campus Photos Downloaded"
		is_downloading = false
	)
