extends Control

@onready var btn_start: Button = $MarginContainer/VBoxContainer/MenuPanelCard/MarginContainer/MenuButtons/BtnStart
@onready var btn_modes: Button = $MarginContainer/VBoxContainer/MenuPanelCard/MarginContainer/MenuButtons/BtnModes
@onready var btn_settings: Button = $MarginContainer/VBoxContainer/MenuPanelCard/MarginContainer/MenuButtons/BtnSettings
@onready var btn_exit: Button = $MarginContainer/VBoxContainer/MenuPanelCard/MarginContainer/MenuButtons/BtnExit
@onready var btn_sfx: Button = $MarginContainer/VBoxContainer/Footer/SFXToggleBtn

@onready var hero_box: VBoxContainer = $MarginContainer/VBoxContainer/Hero
@onready var menu_card: PanelContainer = $MarginContainer/VBoxContainer/MenuPanelCard
@onready var title_logo: TextureRect = $MarginContainer/VBoxContainer/Hero/LogoWrap/TitleLogo

var sfx_enabled: bool = true
var _pulse_tween: Tween

func _ready() -> void:
	btn_start.pressed.connect(_on_start_pressed)
	btn_modes.pressed.connect(_on_modes_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)
	btn_sfx.pressed.connect(_on_sfx_toggled)

	if has_node("RadarRings") and is_instance_valid(title_logo):
		$RadarRings.target_node_path = title_logo.get_path()

	# --- 1. Top Bar & Footer Badges ---
	var pill_sb = StyleBoxFlat.new()
	pill_sb.bg_color = Color(0.12, 0.16, 0.23, 0.85)
	pill_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	pill_sb.set_border_width_all(1)
	pill_sb.set_corner_radius_all(16)
	pill_sb.content_margin_left = 14
	pill_sb.content_margin_right = 14
	pill_sb.content_margin_top = 6
	pill_sb.content_margin_bottom = 6

	var online_badge = $MarginContainer/VBoxContainer/TopBar/OnlineBadge
	var map_badge = $MarginContainer/VBoxContainer/TopBar/MapBadge
	var ver_badge = $MarginContainer/VBoxContainer/Footer/VersionPill
	var sub_pill = $MarginContainer/VBoxContainer/Hero/SubtitleWrap/SubtitlePill

	online_badge.add_theme_stylebox_override("panel", pill_sb)
	map_badge.add_theme_stylebox_override("panel", pill_sb)
	ver_badge.add_theme_stylebox_override("panel", pill_sb)
	sub_pill.add_theme_stylebox_override("panel", pill_sb)

	btn_sfx.add_theme_stylebox_override("normal", pill_sb)
	btn_sfx.add_theme_stylebox_override("hover", pill_sb)
	btn_sfx.custom_minimum_size = Vector2(0, 36)
	FinalTouchStyler.set_button_text_color(btn_sfx, Color("#cbd5e1"))

	# --- 2. Main Menu Card (Forest-Slate with Emerald Glow) ---
	var card_sb = StyleBoxFlat.new()
	card_sb.bg_color = Color(0.06, 0.11, 0.16, 0.88)
	card_sb.border_color = Color(0.16, 0.24, 0.32, 0.8)
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(28)
	card_sb.content_margin_left = 20
	card_sb.content_margin_right = 20
	card_sb.content_margin_top = 22
	card_sb.content_margin_bottom = 22
	card_sb.shadow_color = Color(0.063, 0.725, 0.506, 0.18)
	card_sb.shadow_size = 28
	menu_card.add_theme_stylebox_override("panel", card_sb)

	# --- 4. Primary Start Journey Button (Large, Chunky Emerald Glow) ---
	var start_normal = StyleBoxFlat.new()
	start_normal.bg_color = Color("#34d399") # Emerald-400
	start_normal.set_corner_radius_all(22)
	start_normal.content_margin_left = 22
	start_normal.content_margin_right = 22
	start_normal.content_margin_top = 18
	start_normal.content_margin_bottom = 18
	start_normal.shadow_color = Color(0.063, 0.725, 0.506, 0.5)
	start_normal.shadow_size = 16

	var start_hover = StyleBoxFlat.new()
	start_hover.bg_color = Color("#6ee7b7") # Emerald-300
	start_hover.set_corner_radius_all(22)
	start_hover.content_margin_left = 22
	start_hover.content_margin_right = 22
	start_hover.content_margin_top = 18
	start_hover.content_margin_bottom = 18
	start_hover.shadow_color = Color(0.063, 0.725, 0.506, 0.65)
	start_hover.shadow_size = 20

	btn_start.add_theme_stylebox_override("normal", start_normal)
	btn_start.add_theme_stylebox_override("hover", start_hover)
	btn_start.custom_minimum_size = Vector2(0, 68)
	FinalTouchStyler.set_button_text_color(btn_start, Color("#022c1e"))
	btn_start.add_theme_font_size_override("font_size", 18)

	# --- 5. Secondary Glass Slate Buttons (Tall & Chunky) ---
	var glass_normal = StyleBoxFlat.new()
	glass_normal.bg_color = Color(0.12, 0.16, 0.23, 0.65)
	glass_normal.border_color = Color(0.2, 0.28, 0.38, 0.6)
	glass_normal.set_border_width_all(1)
	glass_normal.set_corner_radius_all(22)
	glass_normal.content_margin_left = 22
	glass_normal.content_margin_right = 22
	glass_normal.content_margin_top = 16
	glass_normal.content_margin_bottom = 16

	var glass_hover = StyleBoxFlat.new()
	glass_hover.bg_color = Color(0.15, 0.21, 0.3, 0.85)
	glass_hover.border_color = Color(0.204, 0.827, 0.6, 0.6)
	glass_hover.set_border_width_all(1)
	glass_hover.set_corner_radius_all(22)
	glass_hover.content_margin_left = 22
	glass_hover.content_margin_right = 22
	glass_hover.content_margin_top = 16
	glass_hover.content_margin_bottom = 16

	for btn in [btn_modes, btn_settings]:
		btn.add_theme_stylebox_override("normal", glass_normal)
		btn.add_theme_stylebox_override("hover", glass_hover)
		btn.custom_minimum_size = Vector2(0, 60)
		FinalTouchStyler.set_button_text_color(btn, Color("#f1f5f9"))
		btn.add_theme_font_size_override("font_size", 16)

	# --- 6. Exit Button ---
	var exit_sb = StyleBoxFlat.new()
	exit_sb.bg_color = Color.TRANSPARENT
	exit_sb.border_color = Color(0.2, 0.26, 0.36, 0.5)
	exit_sb.set_border_width_all(1)
	exit_sb.set_corner_radius_all(20)
	btn_exit.add_theme_stylebox_override("normal", exit_sb)
	btn_exit.add_theme_stylebox_override("hover", glass_hover)
	btn_exit.add_theme_stylebox_override("pressed", glass_hover)
	btn_exit.custom_minimum_size = Vector2(0, 52)
	btn_exit.text = ""

	btn_sfx.text = "🔈 SFX: On" if sfx_enabled else "🔈 SFX: Off"

	# --- 7. Button Press Interactions & Entrance ---
	_setup_tactile_feedback([btn_start, btn_modes, btn_settings, btn_exit, btn_sfx])
	_play_entrance_animation()
	_start_breathing_glow()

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

func _play_entrance_animation() -> void:
	if hero_box:
		hero_box.modulate.a = 0.0
		hero_box.scale = Vector2(0.92, 0.92)
		hero_box.pivot_offset = hero_box.size / 2.0
		var h_tw = create_tween().set_parallel(true)
		h_tw.tween_property(hero_box, "modulate:a", 1.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		h_tw.tween_property(hero_box, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	if menu_card:
		menu_card.modulate.a = 0.0
		menu_card.scale = Vector2(0.95, 0.95)
		menu_card.pivot_offset = menu_card.size / 2.0
		var c_tw = create_tween()
		c_tw.tween_interval(0.12)
		c_tw.set_parallel(true)
		c_tw.tween_property(menu_card, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		c_tw.tween_property(menu_card, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _start_breathing_glow() -> void:
	if not is_instance_valid(btn_start):
		return
	_pulse_tween = create_tween().set_loops()
	_pulse_tween.tween_property(btn_start, "modulate", Color(1.0, 1.0, 1.0, 1.0), 1.4).set_trans(Tween.TRANS_SINE)
	_pulse_tween.tween_property(btn_start, "modulate", Color(0.88, 1.0, 0.94, 0.92), 1.4).set_trans(Tween.TRANS_SINE)

func _on_start_pressed() -> void:
	Global.stop_music()
	get_tree().change_scene_to_file("res://scenes/wayfinder.tscn")

func _on_modes_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/choosemode.tscn")

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/settings.tscn")

func _on_exit_pressed() -> void:
	get_tree().quit()

func _on_sfx_toggled() -> void:
	sfx_enabled = !sfx_enabled
	btn_sfx.text = "🔈 SFX: On" if sfx_enabled else "🔈 SFX: Off"
