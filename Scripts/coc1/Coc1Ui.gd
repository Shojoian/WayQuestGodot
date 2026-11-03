# Scripts/coc1/Coc1Ui.gd
# COC 1 only: the light WaysOS window style (white page, grey title bar with ✕, flat buttons, dark text)
# shared by the COC 1 PC apps: Settings, Device Manager and File Explorer. Static helpers, no state.
extends RefCounted

const TEXT := Color(0.1, 0.1, 0.12)
const DIM := Color(0.38, 0.38, 0.42)
const ACCENT := Color(0.0, 0.47, 0.84)
const SELECT := Color(0.8, 0.9, 1.0)
const BUTTON_BG := Color(0.92, 0.92, 0.94)


static func flat(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	return sb


## A button drawn flat in one colour in every state (no hover effect on the PC screen).
static func flat_button(text: String, font: Color, bg: Color, font_size: int) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.set_meta("coc_no_hover", true)
	var sb := flat(bg)
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, font)
	b.add_theme_color_override("font_disabled_color", Color(font, 0.4))
	b.add_theme_constant_override("outline_size", 0)
	b.add_theme_font_size_override("font_size", font_size)
	return b


static func label(text: String, size: int = 12, color: Color = TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	return l


## A light WaysOS app window: grey title bar with the app name and ✕, white page. `at` keeps the place
## of the window it replaces; long-press the title bar to move it (Coc1WindowDrag). The page's
## VBoxContainer is in the "body" meta.
static func light_window(root: Control, node_name: String, title: String, size: Vector2, at: Vector2 = Vector2(-1, -1)) -> PanelContainer:
	var old := root.get_node_or_null(node_name)
	if old:
		old.name = node_name + "_old"
		old.queue_free()
	var win := PanelContainer.new()
	win.name = node_name
	win.set_meta("coc15_light", true)
	win.custom_minimum_size = size
	win.size = size
	var sb := flat(Color(0.95, 0.95, 0.96))
	sb.set_border_width_all(1)
	sb.border_color = ACCENT
	sb.content_margin_left = 0
	sb.content_margin_right = 0
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)
	win.position = at if at.x >= 0.0 else ((root.size - size) * 0.5).max(Vector2.ZERO)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)
	var title_bar := HBoxContainer.new()
	title_bar.name = "TitleBar"
	title_bar.custom_minimum_size.y = 32
	vbox.add_child(title_bar)
	var t := label("   " + title, 12)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title_bar.add_child(t)
	for deco in ["—", "☐"]:
		var d := label(deco, 14, DIM)
		d.custom_minimum_size.x = 40
		d.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		d.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		title_bar.add_child(d)
	var close := flat_button("✕", TEXT, Color(0, 0, 0, 0), 14)
	close.name = "Close"
	close.alignment = HORIZONTAL_ALIGNMENT_CENTER
	close.custom_minimum_size.x = 44
	close.pressed.connect(win.queue_free)
	title_bar.add_child(close)
	var page := PanelContainer.new()
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var page_sb := flat(Color.WHITE)
	page_sb.set_content_margin_all(14)
	page.add_theme_stylebox_override("panel", page_sb)
	vbox.add_child(page)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	page.add_child(body)
	win.set_meta("body", body)
	return win
