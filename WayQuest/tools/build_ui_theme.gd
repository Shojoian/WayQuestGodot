# tools/build_ui_theme.gd
# Regenerates the game-wide UI theme (assets/ui/*.tres). Run it after changing the palette:
#   godot --headless --path . -s tools/build_ui_theme.gd
# The project setting gui/theme/custom points at the result, so every default-styled control
# (Button, Panel, LineEdit, sliders, tabs, popups...) gets the same modern look.
extends SceneTree

const OUT_DIR := "res://assets/ui/"

const BG := Color(0.035, 0.07, 0.16, 0.96)
const BG_RAISED := Color(0.075, 0.13, 0.26, 0.95)
const BG_FIELD := Color(0.02, 0.04, 0.1, 0.9)
const ACCENT := Color(0.0, 0.85, 1.0)
const ACCENT_DIM := Color(0.0, 0.85, 1.0, 0.45)
const TEXT := Color(0.93, 0.97, 1.0)
const MUTED := Color(0.68, 0.78, 0.9, 0.85)
const BORDER := Color(0.3, 0.45, 0.7, 0.45)


func _flat(bg: Color, border: Color = Color(0, 0, 0, 0), bw: int = 1, radius: int = 10, mx: int = 14, my: int = 9) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_border_width_all(bw if border.a > 0.0 else 0)
	s.border_color = border
	s.set_corner_radius_all(radius)
	s.content_margin_left = mx
	s.content_margin_right = mx
	s.content_margin_top = my
	s.content_margin_bottom = my
	s.anti_aliasing = true
	return s


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT_DIR))
	var regular := SystemFont.new()
	regular.font_names = PackedStringArray(["Segoe UI", "SF Pro Text", "Inter", "Roboto", "Noto Sans", "Helvetica Neue", "Arial"])
	regular.antialiasing = TextServer.FONT_ANTIALIASING_LCD if false else TextServer.FONT_ANTIALIASING_GRAY
	regular.generate_mipmaps = true
	var bold := SystemFont.new()
	bold.font_names = regular.font_names
	bold.font_weight = 700
	bold.generate_mipmaps = true
	ResourceSaver.save(regular, OUT_DIR + "font_regular.tres")
	ResourceSaver.save(bold, OUT_DIR + "font_bold.tres")

	var t := Theme.new()
	t.default_font = regular
	t.default_font_size = 16

	# Label / RichTextLabel
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.35))
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("bold_font", "RichTextLabel", bold)

	# Buttons (Button, OptionButton, MenuButton, CheckBox, CheckButton share these)
	for cls in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", cls, _flat(BG_RAISED, BORDER))
		t.set_stylebox("hover", cls, _flat(Color(0.12, 0.22, 0.42, 0.97), ACCENT_DIM))
		t.set_stylebox("pressed", cls, _flat(Color(0.0, 0.42, 0.58, 0.97), ACCENT))
		t.set_stylebox("disabled", cls, _flat(Color(0.06, 0.09, 0.16, 0.7), Color(BORDER, 0.2)))
		t.set_stylebox("focus", cls, _flat(Color(0, 0, 0, 0), ACCENT, 2))
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_color("font_focus_color", cls, Color.WHITE)
		t.set_color("font_disabled_color", cls, Color(TEXT, 0.4))
		t.set_constant("h_separation", cls, 8)
	t.set_stylebox("normal_mirrored", "OptionButton", _flat(BG_RAISED, BORDER))
	# The drawn WayQuest UI button (assets/ui/btn_secondary.png) for every plain button
	var kit := preload("res://Scripts/ui/UiKit.gd")
	for cls in ["Button", "MenuButton"]:
		for st in [["normal", Color.WHITE], ["hover", Color(1.15, 1.15, 1.2)], ["pressed", Color(0.8, 0.8, 0.85)], ["disabled", Color(0.7, 0.7, 0.75, 0.5)]]:
			var tb: StyleBox = kit.box(&"secondary", -1, st[1])
			tb.content_margin_left = 14
			tb.content_margin_right = 14
			tb.content_margin_top = 9
			tb.content_margin_bottom = 9
			t.set_stylebox(st[0], cls, tb)
	# Check boxes: the drawn boxes (assets/ui/check_on.png / check_off.png)
	t.set_icon("checked", "CheckBox", kit.texture("check_on"))
	t.set_icon("unchecked", "CheckBox", kit.texture("check_off"))

	for cls in ["CheckBox", "CheckButton"]:
		t.set_color("font_color", cls, TEXT)
		t.set_color("font_hover_color", cls, Color.WHITE)
		t.set_color("font_pressed_color", cls, Color.WHITE)
		t.set_stylebox("focus", cls, _flat(Color(0, 0, 0, 0), ACCENT_DIM, 1, 8))

	# Panels
	var panel := _flat(BG, BORDER, 1, 14, 14, 12)
	panel.shadow_color = Color(0, 0, 0.04, 0.45)
	panel.shadow_size = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PopupPanel", _flat(BG, ACCENT_DIM, 1, 12, 8, 8))
	t.set_stylebox("panel", "PopupMenu", _flat(BG, ACCENT_DIM, 1, 10, 6, 6))
	t.set_stylebox("hover", "PopupMenu", _flat(Color(0.12, 0.22, 0.42, 0.97), Color(0, 0, 0, 0), 0, 6, 8, 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_stylebox("panel", "TooltipPanel", _flat(Color(0.02, 0.05, 0.12, 0.97), ACCENT_DIM, 1, 8, 10, 6))
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_stylebox("panel", "AcceptDialog", _flat(BG, ACCENT_DIM, 1, 14, 14, 12))
	t.set_stylebox("embedded_border", "Window", _flat(BG, ACCENT_DIM, 1, 14, 14, 12))

	# Text fields
	t.set_stylebox("normal", "LineEdit", _flat(BG_FIELD, BORDER, 1, 10, 12, 10))
	t.set_stylebox("focus", "LineEdit", _flat(BG_FIELD, ACCENT, 2, 10, 12, 10))
	t.set_stylebox("read_only", "LineEdit", _flat(Color(BG_FIELD, 0.5), Color(BORDER, 0.2), 1, 10, 12, 10))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.6))
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(0.0, 0.5, 0.7, 0.5))
	t.set_stylebox("normal", "TextEdit", _flat(BG_FIELD, BORDER, 1, 10, 12, 10))
	t.set_stylebox("focus", "TextEdit", _flat(BG_FIELD, ACCENT, 2, 10, 12, 10))
	t.set_color("font_color", "TextEdit", TEXT)
	t.set_color("caret_color", "TextEdit", ACCENT)

	# Sliders / progress
	for cls in ["HSlider", "VSlider"]:
		t.set_stylebox("slider", cls, _flat(Color(0.12, 0.18, 0.3, 0.9), Color(0, 0, 0, 0), 0, 4, 0, 3))
		if cls == "HSlider":
			var track: StyleBox = kit.box(&"track")
			track.content_margin_top = 3
			track.content_margin_bottom = 3
			t.set_stylebox("slider", cls, track)              # the drawn track and knob (assets/ui)
			t.set_icon("grabber", cls, kit.texture("slider_knob"))
			t.set_icon("grabber_highlight", cls, kit.texture("slider_knob"))
		t.set_stylebox("grabber_area", cls, _flat(ACCENT, Color(0, 0, 0, 0), 0, 4, 0, 3))
		t.set_stylebox("grabber_area_highlight", cls, _flat(ACCENT.lightened(0.2), Color(0, 0, 0, 0), 0, 4, 0, 3))
	t.set_stylebox("background", "ProgressBar", _flat(Color(0.1, 0.15, 0.26, 0.9), Color(0, 0, 0, 0), 0, 8, 0, 0))
	t.set_stylebox("fill", "ProgressBar", _flat(ACCENT, Color(0, 0, 0, 0), 0, 8, 0, 0))
	t.set_color("font_color", "ProgressBar", TEXT)

	# Scrollbars: thin and rounded
	for cls in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", cls, _flat(Color(1, 1, 1, 0.04), Color(0, 0, 0, 0), 0, 6, 2, 2))
		t.set_stylebox("grabber", cls, _flat(Color(0.45, 0.6, 0.85, 0.5), Color(0, 0, 0, 0), 0, 6, 2, 2))
		t.set_stylebox("grabber_highlight", cls, _flat(Color(0.5, 0.7, 1.0, 0.8), Color(0, 0, 0, 0), 0, 6, 2, 2))
		t.set_stylebox("grabber_pressed", cls, _flat(ACCENT, Color(0, 0, 0, 0), 0, 6, 2, 2))

	# Tabs
	t.set_stylebox("panel", "TabContainer", _flat(BG, BORDER, 1, 12, 12, 10))
	t.set_stylebox("tab_selected", "TabContainer", _flat(Color(0.0, 0.42, 0.58, 0.95), ACCENT, 1, 8, 14, 8))
	t.set_stylebox("tab_unselected", "TabContainer", _flat(Color(0.06, 0.1, 0.2, 0.8), BORDER, 1, 8, 14, 8))
	t.set_stylebox("tab_hovered", "TabContainer", _flat(Color(0.12, 0.2, 0.38, 0.9), ACCENT_DIM, 1, 8, 14, 8))
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", MUTED)

	# Separators
	t.set_stylebox("separator", "HSeparator", _flat(Color(0.3, 0.45, 0.7, 0.3), Color(0, 0, 0, 0), 0, 1, 0, 0))
	t.set_constant("separation", "HSeparator", 10)
	t.set_stylebox("separator", "VSeparator", _flat(Color(0.3, 0.45, 0.7, 0.3), Color(0, 0, 0, 0), 0, 1, 0, 0))

	var err := ResourceSaver.save(t, OUT_DIR + "wayquest_theme.tres")
	print("THEME saved: ", err)
	quit()
