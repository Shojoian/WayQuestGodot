# Scripts/ui/PhoneStyle.gd
# The look of the phone UI concept ("WayQuest Mobile UI"): its colours, cards, buttons, tabs, tiles
# and font, so phone screens are drawn exactly like the concept. Only used when Global.mobile_ui is
# set (phones); PC screens keep UITheme.
#   PhoneStyle.button(btn, &"primary")   PhoneStyle.card()   PhoneStyle.tile("LV 7", "Level")
class_name PhoneStyle

# Concept colour tokens
const PANEL := Color(0.039, 0.078, 0.188, 0.92)       # card: rgba(10,20,48,.92)
const CARD_BORDER := Color(0.0, 0.85, 1.0, 0.45)
const GLASS := Color(0.031, 0.063, 0.157, 0.62)       # rgba(8,16,40,.62)
const GLASS_BORDER := Color(0.47, 0.71, 1.0, 0.25)
const RAISED := Color(0.078, 0.141, 0.278, 1.0)       # #142447
const ACCENT := Color(0.0, 0.85, 1.0)                 # #00d9ff
const TEXT := Color(0.93, 0.97, 1.0)                  # #edf7ff
const MUTED := Color(0.62, 0.71, 0.81)                # #9fb6cf
const GOOD := Color(0.3, 1.0, 0.6)
const WARN := Color(1.0, 0.8, 0.35)
const BAD := Color(1.0, 0.45, 0.45)
const DIM := Color(0.012, 0.027, 0.07, 0.72)

const FONT_PATH := "res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf"
static var _fonts := {}


## Plus Jakarta Sans at a weight (400 regular, 600 semibold, 700 bold, 800 extra bold for headings).
static func font(weight: int = 500) -> Font:
	if _fonts.has(weight):
		return _fonts[weight]
	var base := load(FONT_PATH) as FontFile
	if base == null:
		return ThemeDB.fallback_font
	var f := FontVariation.new()
	f.base_font = base
	f.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	_fonts[weight] = f
	return f


static func _box(bg: Color, border: Color, radius: int, border_w: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_w if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	s.anti_aliasing = true
	return s


## The concept's cyan-edged card (menus, briefing, pause).
static func card(margin: int = 20) -> StyleBoxFlat:
	var s := _box(PANEL, CARD_BORDER, 16)
	s.shadow_color = Color(0.0, 0.0, 0.02, 0.5)
	s.shadow_size = 12
	s.shadow_offset = Vector2(0, 6)
	s.set_content_margin_all(margin)
	return s


## See-through panel for things that sit over the 3D view (trackers, list rows, tips).
static func glass(margin: int = 12) -> StyleBoxFlat:
	var s := _box(GLASS, GLASS_BORDER, 14)
	s.set_content_margin_all(margin)
	return s


## kind: &"default", &"primary" (blue), &"cyan", &"ghost", &"danger"
static func button(btn: Button, kind: StringName = &"default", font_size: int = 16) -> void:
	var bg := Color(0.102, 0.18, 0.353, 0.92)        # rgba(26,46,90,.92)
	var border := Color(0.353, 0.6, 1.0, 0.6)
	var text := TEXT
	match kind:
		&"primary":
			bg = Color(0.1, 0.33, 0.77)                   # between #1d5fe0 and #1440a8
			border = Color(0.416, 0.651, 1.0)
		&"cyan":
			bg = Color(0.0, 0.45, 0.62, 0.92)
			border = ACCENT
		&"ghost":
			bg = Color(0, 0, 0, 0)
			border = Color(0, 0, 0, 0)
			text = MUTED
		&"danger":
			bg = Color(0.3, 0.078, 0.102, 0.92)
			border = Color(1.0, 0.4, 0.4, 0.6)
	var normal := _box(bg, border, 10)
	normal.content_margin_left = 18
	normal.content_margin_right = 18
	normal.content_margin_top = 8
	normal.content_margin_bottom = 8
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.1) if bg.a > 0.0 else Color(1, 1, 1, 0.06)
	var pressed := normal.duplicate() as StyleBoxFlat
	pressed.bg_color = bg.darkened(0.2) if bg.a > 0.0 else Color(1, 1, 1, 0.1)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(bg, bg.a * 0.5)
	disabled.border_color = Color(border, border.a * 0.4)
	var focus := _box(Color(0, 0, 0, 0), ACCENT, 10, 2)
	for st in [["normal", normal], ["hover", hover], ["pressed", pressed], ["disabled", disabled], ["focus", focus], ["hover_pressed", pressed]]:
		btn.add_theme_stylebox_override(st[0], st[1])
	if kind in [&"default", &"primary"]:
		# the drawn WayQuest UI button: blue for the main action, navy for the rest
		preload("res://Scripts/ui/UiKit.gd").button(btn, &"primary" if kind == &"primary" else &"secondary", 18, 8)
	btn.add_theme_color_override("font_color", text)
	btn.add_theme_color_override("font_hover_color", Color.WHITE if kind != &"ghost" else TEXT)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", text)
	btn.add_theme_color_override("font_disabled_color", Color(text, 0.45))
	btn.add_theme_font_override("font", font(600))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, 52)


## Filter / page tab, on (cyan) or off.
static func tab(btn: Button, on: bool, font_size: int = 16) -> void:
	var bg := Color(0.0, 0.45, 0.62, 0.92) if on else Color(0.059, 0.102, 0.2, 0.75)
	var border := ACCENT if on else Color(0.25, 0.4, 0.65, 0.4)
	var s := _box(bg, border, 10)
	s.content_margin_left = 20
	s.content_margin_right = 20
	for st in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		btn.add_theme_stylebox_override(st, s)
	btn.add_theme_color_override("font_color", Color.WHITE if on else MUTED)
	btn.add_theme_color_override("font_hover_color", Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", Color.WHITE)
	btn.add_theme_color_override("font_focus_color", Color.WHITE if on else MUTED)
	btn.add_theme_font_override("font", font(600))
	btn.add_theme_font_size_override("font_size", font_size)
	btn.custom_minimum_size.y = maxf(btn.custom_minimum_size.y, 52)


static func label(text: String, size: int = 16, color: Color = TEXT, weight: int = 500) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font(weight))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


## Small caps line in accent colour ("COC 4.4 · MISSION BRIEFING").
static func eyebrow(text: String, color: Color = ACCENT) -> Label:
	var l := label(text.to_upper(), 13, color, 700)
	return l


## Heading in the display weight.
static func heading(text: String, size: int = 26) -> Label:
	return label(text, size, TEXT, 800)


static func chip(text: String, color: Color = ACCENT, size: int = 13) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(Color(color, 0.14), Color(color, 0.6), 999)
	s.content_margin_left = 10
	s.content_margin_right = 10
	s.content_margin_top = 3
	s.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", s)
	p.add_child(label(text, size, color, 600))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p


## Big number over a caption, on the raised card (stats rows).
static func tile(value: String, caption: String, color: Color = ACCENT) -> PanelContainer:
	var p := PanelContainer.new()
	var s := _box(RAISED, Color(ACCENT, 0.35), 12)
	s.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", s)
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var num := label(value, 26, color, 700)
	num.name = "Value"
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(num)
	var cap := label(caption, 14, MUTED)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cap)
	return p


## 10 px rounded progress bar.
static func bar(value: float, max_value: float, color: Color = ACCENT) -> ProgressBar:
	var b := ProgressBar.new()
	b.max_value = max_value
	b.value = value
	b.show_percentage = false
	b.custom_minimum_size = Vector2(0, 10)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_stylebox_override("background", _box(Color(0.008, 0.031, 0.086, 0.95), Color(0, 0, 0, 0), 99))
	b.add_theme_stylebox_override("fill", _box(color, Color(0, 0, 0, 0), 99))
	return b
