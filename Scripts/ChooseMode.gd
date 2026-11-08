extends Control

@onready var btn_back: Button = $MarginContainer/VBoxContainer/HeaderBar/BtnBack
@onready var btn_back_bottom: Button = $MarginContainer/VBoxContainer/BtnBackToMenu
@onready var btn_wayfinder: Button = $MarginContainer/VBoxContainer/CardWayfinder/MarginContainer/VBoxContainer/TopRow/ContentCol/BadgeRow/BtnWayfinder
@onready var btn_waynavi: Button = $MarginContainer/VBoxContainer/CardWayNavi/MarginContainer/VBoxContainer/TopRow/ContentCol/BadgeRow/BtnWayNavi

@onready var card_wayfinder: PanelContainer = $MarginContainer/VBoxContainer/CardWayfinder
@onready var card_waynavi: PanelContainer = $MarginContainer/VBoxContainer/CardWayNavi

func _ready() -> void:
	btn_back.pressed.connect(_go_back)
	btn_back_bottom.pressed.connect(_go_back)
	btn_wayfinder.pressed.connect(func(): _start_quest("wayfinder"))
	btn_waynavi.pressed.connect(func(): _start_quest("waynavi"))

	# --- 1. Top Bar Navigation ---
	var back_sb = StyleBoxFlat.new()
	back_sb.bg_color = Color(0.12, 0.16, 0.23, 0.85)
	back_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	back_sb.set_border_width_all(1)
	back_sb.set_corner_radius_all(16)
	btn_back.text = ""
	btn_back.add_theme_stylebox_override("normal", back_sb)
	btn_back.add_theme_stylebox_override("hover", back_sb)
	btn_back.custom_minimum_size = Vector2(44, 44)
	FinalTouchStyler.set_button_text_color(btn_back, Color.WHITE)

	var gps_pill: PanelContainer = $MarginContainer/VBoxContainer/HeaderBar/StatusPill
	var gps_sb = StyleBoxFlat.new()
	gps_sb.bg_color = Color(0.12, 0.16, 0.23, 0.85)
	gps_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	gps_sb.set_border_width_all(1)
	gps_sb.set_corner_radius_all(14)
	gps_sb.content_margin_left = 12
	gps_sb.content_margin_right = 12
	gps_sb.content_margin_top = 5
	gps_sb.content_margin_bottom = 5
	gps_pill.add_theme_stylebox_override("panel", gps_sb)

	# --- 2. Card Styling (Forest-Slate with High-End Elevation) ---
	var card_sb = StyleBoxFlat.new()
	card_sb.bg_color = Color(0.11, 0.16, 0.24, 0.95)
	card_sb.border_color = Color(0.2, 0.28, 0.38, 0.8)
	card_sb.set_border_width_all(1)
	card_sb.set_corner_radius_all(22)
	card_sb.content_margin_left = 18
	card_sb.content_margin_right = 18
	card_sb.content_margin_top = 18
	card_sb.content_margin_bottom = 16
	card_sb.shadow_color = Color(0, 0, 0, 0.4)
	card_sb.shadow_size = 18

	card_wayfinder.add_theme_stylebox_override("panel", card_sb)
	card_waynavi.add_theme_stylebox_override("panel", card_sb)

	# Left Icon Boxes inside Cards
	var icon_box_sb = StyleBoxFlat.new()
	icon_box_sb.bg_color = Color(0.16, 0.22, 0.31, 0.7)
	icon_box_sb.border_color = Color(0.26, 0.34, 0.46, 0.6)
	icon_box_sb.set_border_width_all(1)
	icon_box_sb.set_corner_radius_all(16)

	var wf_icon_box = card_wayfinder.get_node("MarginContainer/VBoxContainer/TopRow/IconBox")
	var wn_icon_box = card_waynavi.get_node("MarginContainer/VBoxContainer/TopRow/IconBox")
	wf_icon_box.add_theme_stylebox_override("panel", icon_box_sb)
	wn_icon_box.add_theme_stylebox_override("panel", icon_box_sb)

	# Badges
	var badge_sb = StyleBoxFlat.new()
	badge_sb.bg_color = Color(0.18, 0.24, 0.32, 0.75)
	badge_sb.border_color = Color(0.28, 0.36, 0.46, 0.6)
	badge_sb.set_border_width_all(1)
	badge_sb.set_corner_radius_all(10)
	badge_sb.content_margin_left = 10
	badge_sb.content_margin_right = 10
	badge_sb.content_margin_top = 3
	badge_sb.content_margin_bottom = 3

	var wf_badge = card_wayfinder.get_node("MarginContainer/VBoxContainer/TopRow/ContentCol/BadgeRow/Badge")
	var wn_badge = card_waynavi.get_node("MarginContainer/VBoxContainer/TopRow/ContentCol/BadgeRow/Badge")
	wf_badge.add_theme_stylebox_override("panel", badge_sb)
	wn_badge.add_theme_stylebox_override("panel", badge_sb)

	# Action Buttons
	var tour_btn_sb = StyleBoxFlat.new()
	tour_btn_sb.bg_color = Color("#4ade80")
	tour_btn_sb.set_corner_radius_all(14)
	tour_btn_sb.content_margin_left = 14
	tour_btn_sb.content_margin_right = 14
	tour_btn_sb.content_margin_top = 6
	tour_btn_sb.content_margin_bottom = 6
	tour_btn_sb.shadow_color = Color(0.063, 0.725, 0.506, 0.35)
	tour_btn_sb.shadow_size = 8

	btn_wayfinder.text = "Start Tour ›"
	btn_wayfinder.add_theme_stylebox_override("normal", tour_btn_sb)
	btn_wayfinder.add_theme_stylebox_override("hover", tour_btn_sb)
	btn_wayfinder.custom_minimum_size = Vector2(0, 34)
	btn_wayfinder.add_theme_font_size_override("font_size", 12)
	FinalTouchStyler.set_button_text_color(btn_wayfinder, Color("#052e16"))

	var map_btn_sb = StyleBoxFlat.new()
	map_btn_sb.bg_color = Color(0.2, 0.26, 0.35, 0.9)
	map_btn_sb.border_color = Color(0.28, 0.36, 0.48, 0.8)
	map_btn_sb.set_border_width_all(1)
	map_btn_sb.set_corner_radius_all(14)
	map_btn_sb.content_margin_left = 14
	map_btn_sb.content_margin_right = 14
	map_btn_sb.content_margin_top = 6
	map_btn_sb.content_margin_bottom = 6

	btn_waynavi.text = "Start Map ›"
	btn_waynavi.add_theme_stylebox_override("normal", map_btn_sb)
	btn_waynavi.add_theme_stylebox_override("hover", map_btn_sb)
	btn_waynavi.custom_minimum_size = Vector2(0, 34)
	btn_waynavi.add_theme_font_size_override("font_size", 12)
	FinalTouchStyler.set_button_text_color(btn_waynavi, Color("#f1f5f9"))

	# --- 3. Bottom Back Button (Forest Slate with Return Arrow) ---
	var bottom_sb = StyleBoxFlat.new()
	bottom_sb.bg_color = Color(0.12, 0.16, 0.23, 0.85)
	bottom_sb.border_color = Color(0.2, 0.28, 0.38, 0.7)
	bottom_sb.set_border_width_all(1)
	bottom_sb.set_corner_radius_all(20)

	btn_back_bottom.text = ""
	btn_back_bottom.add_theme_stylebox_override("normal", bottom_sb)
	btn_back_bottom.add_theme_stylebox_override("hover", bottom_sb)
	btn_back_bottom.custom_minimum_size = Vector2(0, 56)

	_setup_tactile_feedback([btn_back, btn_wayfinder, btn_waynavi, btn_back_bottom])
	_play_card_entrance()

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
	var cards = [card_wayfinder, card_waynavi]
	for i in range(cards.size()):
		var card = cards[i]
		if is_instance_valid(card):
			card.modulate.a = 0.0
			card.scale = Vector2(0.95, 0.95)
			var delay = 0.08 + (i * 0.1)
			var tw = create_tween()
			tw.tween_interval(delay)
			tw.set_parallel(true)
			tw.tween_property(card, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			tw.tween_property(card, "scale", Vector2.ONE, 0.4).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")

func _start_quest(mode_type: String) -> void:
	Global.stop_music()
	if mode_type == "wayfinder":
		get_tree().change_scene_to_file("res://scenes/wayfinder.tscn")
	else:
		Global.clear_pano_spheres()
		get_tree().change_scene_to_file("res://waynavi/scenes/waynavi.tscn")
