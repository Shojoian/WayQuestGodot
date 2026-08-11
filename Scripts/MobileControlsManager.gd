# Scripts/MobileControlsManager.gd
# Helper manager for building and handling mobile touch controls & joysticks
class_name MobileControlsManager
extends Node

static func build_action_button(
	btn_name: String,
	label_text: String,
	normal_style: StyleBoxFlat,
	pressed_style: StyleBoxFlat,
	text_color_normal: Color,
	parent: Node
) -> Button:
	var btn = Button.new()
	btn.name = btn_name
	btn.text = label_text
	btn.custom_minimum_size = Vector2(80, 80)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.add_theme_stylebox_override("normal", normal_style)
	btn.add_theme_stylebox_override("hover", normal_style)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_color_normal)
	btn.add_theme_color_override("font_hover_color", text_color_normal)
	btn.add_theme_color_override("font_pressed_color", text_color_normal)
	btn.add_theme_font_size_override("font_size", 18)
	btn.pivot_offset = Vector2(80, 80) / 2.0
	btn.button_down.connect(func():
		var tween = btn.create_tween().set_parallel(true)
		tween.tween_property(btn, "scale", Vector2(0.90, 0.90), 0.08).set_trans(Tween.TRANS_SINE)
	)
	btn.button_up.connect(func():
		var tween = btn.create_tween().set_parallel(true)
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	)
	parent.add_child(btn)
	return btn
