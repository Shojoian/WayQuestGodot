extends RefCounted
class_name QuickStyler

static func apply_main_menu_style(root: Control) -> void:
	var title_lbl = root.find_child("TitleLabel", true, false)
	if title_lbl is Label:
		title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title_lbl.add_theme_font_size_override("font_size", 42)
		title_lbl.add_theme_color_override("font_color", Color("#ffffff"))
		title_lbl.add_theme_color_override("font_outline_color", Color("#00b4d8"))
		title_lbl.add_theme_constant_override("outline_size", 2)

	var sub_lbl = root.find_child("SubtitleLabel", true, false)
	if sub_lbl is Label:
		sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sub_lbl.add_theme_font_size_override("font_size", 14)
		sub_lbl.add_theme_color_override("font_color", Color("#38bdf8"))

	var buttons = [
		root.find_child("BtnStart", true, false),
		root.find_child("BtnModes", true, false),
		root.find_child("BtnSettings", true, false),
		root.find_child("BtnExit", true, false)
	]

	for btn in buttons:
		if btn is Button:
			btn.custom_minimum_size = Vector2(0, 52)
			btn.add_theme_font_size_override("font_size", 15)

static func create_card_style(border_color: Color = Color("#1e385c")) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color("#0c192c")
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	return sb

static func create_cyan_button_style() -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color("#00b4d8")
	sb.border_color = Color("#38bdf8")
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(12)
	sb.shadow_color = Color("#00b4d855")
	sb.shadow_size = 8
	return sb
