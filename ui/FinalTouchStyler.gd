extends RefCounted
class_name FinalTouchStyler

const TEXT_BRIGHT := Color("#f8fafc")
const CYAN := Color("#00b4d8")
const EMERALD := Color("#10b981")
const GLASS_BG := Color("#0c1829")
const GLASS_BORDER := Color("#1e385c")

static func apply_card_polish(card: PanelContainer, accent: Color) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color("#0c1829")
	sb.border_color = accent
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(16)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 4)
	card.add_theme_stylebox_override("panel", sb)

## Soft translucent pill behind a badge label, tinted with the card's accent.
static func apply_badge_pill(badge: PanelContainer, accent: Color) -> void:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.15)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.35)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	badge.add_theme_stylebox_override("panel", sb)
	var lbl = badge.get_child(0)
	if lbl is Label:
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", accent.lightened(0.25))

static func apply_heading(label: Label, size: int = 22) -> void:
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", Color.WHITE)
	label.add_theme_color_override("font_outline_color", Color.WHITE)
	label.add_theme_constant_override("outline_size", 1)

## Glass-slate secondary button: dark fill with a 1px slate border.
static func apply_glass_button(btn: Button, min_height: float = 48.0) -> void:
	var normal = _box(GLASS_BG, GLASS_BORDER, 24)
	var hover = _box(Color("#0f2138"), Color("#38bdf8"), 24)
	var pressed = _box(Color("#0a1424"), Color("#38bdf8"), 24)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.custom_minimum_size.y = min_height
	set_button_text_color(btn, TEXT_BRIGHT)

static func apply_progress_bar(bar: ProgressBar) -> void:
	var bg = StyleBoxFlat.new()
	bg.bg_color = Color("#111d30")
	bg.border_color = Color("#1e385c")
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(4)
	var fill = StyleBoxFlat.new()
	fill.bg_color = CYAN
	fill.set_corner_radius_all(4)
	bar.add_theme_stylebox_override("background", bg)
	bar.add_theme_stylebox_override("fill", fill)
	bar.custom_minimum_size = Vector2(0, 8)
	bar.show_percentage = false

static func style_slider(slider: HSlider) -> void:
	var track = StyleBoxFlat.new()
	track.bg_color = Color("#152033")
	track.set_corner_radius_all(3)
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	
	var grabber_sb = StyleBoxFlat.new()
	grabber_sb.bg_color = CYAN
	grabber_sb.set_corner_radius_all(8)
	grabber_sb.shadow_color = Color(0.0, 0.706, 0.847, 0.6)
	grabber_sb.shadow_size = 6
	grabber_sb.custom_step = 16
	
	slider.add_theme_stylebox_override("slider", track)
	slider.custom_minimum_size = Vector2(0, 24)

static func set_button_text_color(btn: Button, color: Color) -> void:
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		btn.add_theme_color_override(state, color)

static func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	return sb
