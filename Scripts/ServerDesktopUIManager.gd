# Scripts/ServerDesktopUIManager.gd
# Helper manager for Windows 10 & Server UI Desktop simulation windows, dialogs, and CMD terminal overlays
class_name ServerDesktopUIManager
extends Node

static func style_action_button(btn: Button, bg_col: Color, text_col: Color) -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = bg_col
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_color_override("font_color", text_col)

static func style_input_field(line_edit: LineEdit) -> void:
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(0.25, 0.35, 0.5, 0.8)
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	line_edit.add_theme_stylebox_override("normal", style)
