# Scripts/ui/UITheme.gd
# Shared look for code-built UI: one palette, big touch-friendly buttons, visible focus.
# Everything is static, so use it anywhere: UITheme.button(btn, &"primary"), UITheme.panel(), ...
class_name UITheme

const BG := Color(0.04, 0.08, 0.18, 0.94)
const BG_RAISED := Color(0.08, 0.14, 0.28, 0.9)
const ACCENT := Color(0.0, 0.85, 1.0)
const TEXT := Color(0.93, 0.97, 1.0)
const MUTED := Color(0.7, 0.8, 0.9, 0.8)
const GOOD := Color(0.3, 1.0, 0.6)
const WARN := Color(1.0, 0.8, 0.35)
const BAD := Color(1.0, 0.45, 0.45)

const MIN_TOUCH := 44.0     # smallest comfortable tap target (px)
const KIT := preload("res://Scripts/ui/UiKit.gd")


static func panel(radius: int = 16, bg: Color = BG, border: Color = Color(0.0, 0.85, 1.0, 0.5), margin: int = 16) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_border_width_all(1)
	s.border_color = border
	s.set_corner_radius_all(radius)
	s.shadow_color = Color(0.0, 0.0, 0.05, 0.5)
	s.shadow_size = 14
	s.set_content_margin_all(margin)
	return s


## kind: &"primary" (main action), &"secondary", &"danger", &"ghost" (text-only), &"tab", &"tab_active"
static func button(btn: Button, kind: StringName = &"primary", font_size: int = 15) -> void:
	var bg := Color(0.1, 0.18, 0.35, 0.9)
	var hover := Color(0.18, 0.38, 0.9, 0.95)
	var border := Color(0.35, 0.6, 1.0, 0.6)
	var text := TEXT
	match kind:
		&"secondary":
			bg = Color(0.08, 0.12, 0.22, 0.9)
			hover = Color(0.14, 0.22, 0.4, 0.95)
			border = Color(0.3, 0.45, 0.7, 0.5)
		&"danger":
			bg = Color(0.3, 0.08, 0.1, 0.9)
			hover = Color(0.55, 0.12, 0.15, 0.95)
			border = Color(1.0, 0.4, 0.4, 0.6)
		&"ghost":
			bg = Color(0, 0, 0, 0)
			hover = Color(1, 1, 1, 0.08)
			border = Color(0, 0, 0, 0)
			text = MUTED
		&"tab":
			bg = Color(0.06, 0.1, 0.2, 0.7)
			hover = Color(0.12, 0.2, 0.38, 0.9)
			border = Color(0.25, 0.4, 0.65, 0.35)
			text = MUTED
		&"tab_active":
			bg = Color(0.0, 0.45, 0.62, 0.9)
			hover = Color(0.0, 0.55, 0.75, 0.95)
			border = Color(0.0, 0.9, 1.0, 0.9)
	var normal := _flat(bg, border)
	var hov := _flat(hover, border.lightened(0.2))
	var pressed := _flat(bg.darkened(0.2), border)
	var disabled := _flat(bg.darkened(0.4), Color(border, 0.2))
	var focus := _flat(Color(0, 0, 0, 0), ACCENT, 2)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hov)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("disabled", disabled)
	btn.add_theme_stylebox_override("focus", focus)
	if kind in [&"primary", &"secondary"]:
		KIT.button(btn, kind, 16, 10)      # the drawn WayQuest UI button (blue / navy)
	btn.add_theme_color_override("font_color", text)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(text, 0.4))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, MIN_TOUCH)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func label(text: String, size: int = 14, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small rounded tag, e.g. UITheme.chip("COC 4.4", UITheme.ACCENT).
static func chip(text: String, color: Color = ACCENT, size: int = 12) -> PanelContainer:
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(color, 0.16)
	s.set_border_width_all(1)
	s.border_color = Color(color, 0.6)
	s.set_corner_radius_all(10)
	s.content_margin_left = 9
	s.content_margin_right = 9
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label(text, size, color))
	return p


## Big number + caption tile (used for stats rows).
static func stat_tile(value: String, caption: String, color: Color = ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", panel(12, BG_RAISED, Color(color, 0.35), 12))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var num := label(value, 24, color)
	num.name = "Value"
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(num)
	var cap := label(caption, 12, MUTED)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	return p


static func progress_bar(value: float, max_value: float, color: Color = ACCENT) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 14)
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.02, 0.04, 0.1, 0.9)
	bg.set_corner_radius_all(7)
	var fill := StyleBoxFlat.new()
	fill.bg_color = color
	fill.set_corner_radius_all(7)
	b.add_theme_stylebox_override("background", bg)
	b.add_theme_stylebox_override("fill", fill)
	return b


static func _flat(bg: Color, border: Color, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_border_width_all(border_w)
	s.border_color = border
	s.set_corner_radius_all(10)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s
