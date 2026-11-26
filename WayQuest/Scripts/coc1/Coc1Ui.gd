# Scripts/coc1/Coc1Ui.gd
# COC 1 only: the light WaysOS window style (white page, grey title bar with ✕, flat buttons, dark text)
# shared by the COC 1 PC apps: Settings, Device Manager and File Explorer. Static helpers, no state.
extends RefCounted

const TEXT := Color(0.1, 0.1, 0.12)
const DIM := Color(0.38, 0.38, 0.42)
const ACCENT := Color(0.28, 0.28, 0.31)
const SELECT := Color(0.85, 0.85, 0.87)
const BUTTON_BG := Color(0.92, 0.92, 0.94)
const CMD_SIZE := Vector2(620, 380)
const CMD_HIDDEN := ["−", "—", "_", "□", "▢", "☐"]    # minimize and maximize buttons
const SKIN_SKIP := ["Tracker", "StartMenu", "Completed", "Completion", "Restart", "Taskbar"]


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


## A check box or radio button without the game's dark pill behind it.
static func plain_check(b: BaseButton) -> void:
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())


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


## Gives the windows a mission builds in code (installers, alerts, browsers) the same light look. Runs
## again and again from COC_BaseScript, so colours a window sets later are fixed too. `skip` is left alone.
static func skin_windows(overlay: Node, skip: Node = null, force: Array = []) -> void:
	for w in _windows(overlay):
		if w == skip or w.has_meta("coc_cmd"):
			continue
		var skipped := false
		for word in SKIN_SKIP:
			if word in String(w.name):
				skipped = true
		if skipped and not String(w.name) in force:
			continue
		var light: bool = w.has_meta("coc15_light")
		if not light and not w.has_meta("coc15_skinned"):
			w.set_meta("coc15_skinned", true)
			var sb := flat(Color(0.97, 0.97, 0.98))
			sb.set_border_width_all(1)
			sb.border_color = ACCENT
			sb.shadow_color = Color(0, 0, 0, 0.35)
			sb.shadow_size = 10
			w.add_theme_stylebox_override("panel", sb)
		for n in w.find_children("*", "", true, false):
			if n is Label:
				_dark_text(n as Label)
			elif light:
				continue
			elif n is PanelContainer and not n.has_meta("coc15_btn"):
				n.set_meta("coc15_btn", true)
				(n as Control).add_theme_stylebox_override("panel", flat(Color(0.97, 0.97, 0.98)))
			elif n is CheckBox:
				for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
					(n as Control).add_theme_color_override(c, TEXT)
			elif n is OptionButton and not n.has_meta("coc15_btn"):
				_skin_button(n as Button)
				_skin_popup((n as OptionButton).get_popup())
			elif n is Button and not n.has_meta("coc15_btn"):
				_skin_button(n as Button)
			elif n is Button:
				_grey_if_blue(n as Button)       # a picked tab the mission restyled after the skin
			elif (n is TextEdit or n is LineEdit) and not n.has_meta("coc15_btn"):
				n.set_meta("coc15_btn", true)
				var tb := flat(Color.WHITE)
				tb.set_border_width_all(1)
				tb.border_color = Color(0.75, 0.78, 0.82)
				for state in ["normal", "read_only", "focus"]:
					(n as Control).add_theme_stylebox_override(state, tb)
				(n as Control).add_theme_color_override("font_color", TEXT)
				(n as Control).add_theme_color_override("font_readonly_color", TEXT)
				(n as Control).add_theme_color_override("font_uneditable_color", TEXT)
				(n as Control).add_theme_color_override("font_placeholder_color", DIM)
				(n as Control).add_theme_color_override("caret_color", TEXT)


## A form whose answers were right says so, and closes only on that OK: it used to vanish at once and
## the player could not tell it had worked (Debug 2, COC 2.4 and 3.1). The step is already ticked.
static func success(win: Control, text: String = "Your settings were saved.") -> void:
	if not is_instance_valid(win) or win.has_meta("success_shown"):
		return
	win.set_meta("success_shown", true)
	var root := win.get_parent() as Control
	if root == null:
		win.queue_free()
		return
	var shade := Control.new()
	shade.name = "SuccessShade"
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP      # the form behind waits for the OK
	shade.process_mode = Node.PROCESS_MODE_ALWAYS       # room forms pause the game (Coc2Kit.open_window)
	root.add_child(shade)
	var box := PanelContainer.new()
	box.name = "SuccessDialog"
	var sb := flat(Color(0.97, 0.97, 0.98))
	sb.set_border_width_all(2)
	sb.border_color = Color(0.13, 0.55, 0.28)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 12
	sb.set_content_margin_all(18)
	box.add_theme_stylebox_override("panel", sb)
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	box.add_child(v)
	var title := label("✓  Successful", 17, Color(0.1, 0.5, 0.25))
	v.add_child(title)
	var msg := label(text, 13)
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.custom_minimum_size.x = 300
	v.add_child(msg)
	var ok := flat_button(" OK ", Color.WHITE, ACCENT, 14)
	ok.name = "SuccessOK"
	ok.alignment = HORIZONTAL_ALIGNMENT_CENTER
	ok.custom_minimum_size = Vector2(120, 34)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_END
	v.add_child(ok)
	shade.add_child(box)
	ok.pressed.connect(func():
		Global.play_click()
		shade.queue_free()
		if is_instance_valid(win):
			win.queue_free())
	win.tree_exiting.connect(func():
		if is_instance_valid(shade):
			shade.queue_free())
	GameAudio.play("toggle_on", -8.0)


## Forms show the picked tab or option in grey, not dark blue (Debug 2, COC 4.1 System Protection).
static func _grey_if_blue(b: Button) -> void:
	var sb := b.get_theme_stylebox("normal") as StyleBoxFlat
	if sb == null:
		return
	var c := sb.bg_color
	if c.a < 0.5 or c.get_luminance() > 0.4 or c.b < c.r + 0.06:
		return
	var g := flat(Color(0.72, 0.74, 0.78))      # still reads as the picked one next to the light tabs
	g.set_border_width_all(1)
	g.border_color = Color(0.55, 0.58, 0.63)
	g.corner_radius_top_left = sb.corner_radius_top_left
	g.corner_radius_top_right = sb.corner_radius_top_right
	g.corner_radius_bottom_left = sb.corner_radius_bottom_left
	g.corner_radius_bottom_right = sb.corner_radius_bottom_right
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, g)
	for col in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(col, TEXT)


## The console scrolls down by itself when a command prints, so the player never scrolls after Enter (Debug 2).
static func _follow_output(win: Control) -> void:
	for n in win.find_children("*", "", true, false):
		if n is RichTextLabel:
			(n as RichTextLabel).scroll_following = true
		elif n is TextEdit:
			var te := n as TextEdit
			te.get_v_scroll_bar().changed.connect(func(): te.scroll_vertical = te.get_v_scroll_bar().max_value)
		elif n is ScrollContainer:
			var sc := n as ScrollContainer
			sc.get_v_scroll_bar().changed.connect(func(): sc.scroll_vertical = int(sc.get_v_scroll_bar().max_value))


static func _skin_button(b: Button) -> void:
	b.set_meta("coc15_btn", true)
	var close: bool = b.text.strip_edges() in ["✕", "X", "×"]
	var sb := flat(Color(0, 0, 0, 0) if close else Color(0.9, 0.9, 0.92))
	if not close:
		sb.set_border_width_all(1)
		sb.border_color = Color(0.68, 0.7, 0.74)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("disabled", flat(Color(0.95, 0.95, 0.96)))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, TEXT)
	b.add_theme_color_override("font_disabled_color", DIM)


static var _eye: ImageTexture = null

## A drawn eye for the show-password buttons.
static func eye_icon() -> ImageTexture:
	if _eye:
		return _eye
	var img := Image.create(40, 40, false, Image.FORMAT_RGBA8)
	for y in 40:
		for x in 40:
			var hits := 0
			for sx in 3:
				for sy in 3:
					var px := (x + (sx + 0.5) / 3.0 - 20.0) / 17.0
					var py := (y + (sy + 0.5) / 3.0 - 20.0) / 17.0
					var lid := 0.62 * (1.0 - px * px)
					var edge := absf(absf(py) - lid)
					var pupil := Vector2(px, py).length()
					if (absf(px) <= 1.0 and edge < 0.09) or pupil < 0.3:
						hits += 1
			if hits > 0:
				img.set_pixel(x, y, Color(TEXT.r, TEXT.g, TEXT.b, hits / 9.0))
	_eye = ImageTexture.create_from_image(img)
	return _eye


## A dropdown's list in the window's light look, with black text.
static func _skin_popup(p: PopupMenu) -> void:
	var sb := flat(Color.WHITE)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.68, 0.7, 0.74)
	p.add_theme_stylebox_override("panel", sb)
	p.add_theme_stylebox_override("hover", flat(SELECT))
	for c in ["font_color", "font_hover_color", "font_accelerator_color", "font_separator_color"]:
		p.add_theme_color_override(c, TEXT)


## Text on the white windows is black. Only red (errors) and green (done) keep their colour, darkened.
## Runs often, so it only touches a label that still needs it.
static func _dark_text(l: Label) -> void:
	if not l.has_theme_constant_override("outline_size") or l.get_theme_constant("outline_size") != 0:
		l.add_theme_constant_override("outline_size", 0)
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	var c := l.get_theme_color("font_color")
	if c.v <= 0.6:
		return
	var red: bool = c.s >= 0.3 and (c.h < 0.06 or c.h > 0.94)
	var green: bool = c.s >= 0.3 and c.h > 0.25 and c.h < 0.45
	l.add_theme_color_override("font_color", Color.from_hsv(c.h, maxf(c.s, 0.7), 0.5) if red or green else TEXT)


## The panels on the screen: alerts on the overlay itself, windows on its root.
static func _windows(overlay: Node) -> Array:
	var wins: Array = []
	for top in overlay.get_children():
		if top is PanelContainer:
			wins.append(top)
		elif top is Control:
			for c in top.get_children():
				if c is PanelContainer:
					wins.append(c)
	return wins


## Every Command Prompt in the COC missions looks and works the same: black console and an Enter
## button beside the input for the mobile app.
static func style_cmd_windows(overlay: Node) -> void:
	for w in _windows(overlay):
		if w.has_meta("coc_cmd"):
			continue
		var inputs: Array = w.find_children("*", "LineEdit", true, false)
		if inputs.is_empty():
			continue
		var is_cmd := "cmd" in String(w.name).to_lower()
		for l in w.find_children("*", "Label", true, false):
			if "Command Prompt" in (l as Label).text:
				is_cmd = true
		if is_cmd:
			_style_cmd(w, inputs[inputs.size() - 1])


static func _style_cmd(win: Control, input: LineEdit) -> void:
	win.set_meta("coc_cmd", true)
	var back := Color(0.05, 0.05, 0.06)
	var text := Color(0.86, 0.87, 0.88)
	var sb := flat(back)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.45, 0.47, 0.5)
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 10
	var has_margin := not win.find_children("*", "MarginContainer", true, false).is_empty()
	if not has_margin:
		sb.set_content_margin_all(12)
	win.add_theme_stylebox_override("panel", sb)
	# The same size as the COC 2.4 console, only a close button in the title bar
	win.custom_minimum_size = CMD_SIZE
	if is_equal_approx(win.anchor_left, 0.5) and is_equal_approx(win.anchor_right, 0.5):
		var shift := _beside_tracker(win, CMD_SIZE.x)
		win.offset_left = -CMD_SIZE.x * 0.5 + shift
		win.offset_right = CMD_SIZE.x * 0.5 + shift
		win.offset_top = -CMD_SIZE.y * 0.5
		win.offset_bottom = CMD_SIZE.y * 0.5
	for n in win.find_children("*", "", true, false):
		if n is Label:
			(n as Label).add_theme_color_override("font_color", text)
			(n as Label).add_theme_constant_override("outline_size", 0)
			(n as Label).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
		elif n is RichTextLabel:
			(n as Control).add_theme_stylebox_override("normal", flat(back))
			(n as Control).add_theme_color_override("default_color", text)
		elif n is PanelContainer or n is ScrollContainer:
			(n as Control).add_theme_stylebox_override("panel", flat(back))
		elif n is HSeparator:
			(n as Control).visible = false
		elif n is TextEdit or n is LineEdit:
			for state in ["normal", "read_only", "focus"]:
				(n as Control).add_theme_stylebox_override(state, flat(back))
			(n as Control).add_theme_color_override("font_color", text)
			(n as Control).add_theme_color_override("font_readonly_color", text)
			(n as Control).add_theme_color_override("caret_color", text)
			(n as Control).add_theme_constant_override("outline_size", 0)
	input.placeholder_text = ""
	_follow_output(win)
	for b in win.find_children("*", "Button", true, false):
		if (b as Button).text.strip_edges() in CMD_HIDDEN and not b.has_meta("window_control"):
			(b as Button).visible = false
		else:
			_cmd_button(b as Button, text)
	var enter := flat_button(" Enter ", Color.BLACK, Color.WHITE, 13)
	enter.name = "CmdEnter"
	enter.alignment = HORIZONTAL_ALIGNMENT_CENTER
	enter.custom_minimum_size = Vector2(76, 0)
	enter.pressed.connect(func(): input.text_submitted.emit(input.text))
	input.get_parent().add_child(enter)
	if not (input.get_parent() is HBoxContainer):
		# The input sits alone in the column: put it and the button on one row
		var column := input.get_parent()
		var row := HBoxContainer.new()
		var at := input.get_index()
		column.remove_child(enter)
		column.add_child(row)
		column.move_child(row, at)
		input.reparent(row)
		input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(enter)


## Phones: how far a centred window of this width moves left so it does not cover the Task Progress.
static func _beside_tracker(win: Control, width: float) -> float:
	var screen := win.get_parent() as Control
	if Global.mobile_ui == null or screen == null:
		return 0.0
	for p in screen.find_children("*Tracker*", "PanelContainer", true, false):
		var left: float = (p as Control).get_global_rect().position.x - screen.global_position.x
		if (p as Control).is_visible_in_tree() and left > screen.size.x * 0.5:
			left = minf(left, screen.size.x - Global.mobile_ui.TRACKER_W - 8.0)      # its full width, once it is laid out
			return clampf(left - 8.0 - (screen.size.x + width) * 0.5, 8.0 - (screen.size.x - width) * 0.5, 0.0)
	return 0.0


## Minimize leaves only the title bar `bar`, at the bottom left above the taskbar. Maximize fills the screen
## between Exit Monitor and the taskbar. Pressing the same button again puts the window back.
static func window_controls(win: Control, bar: Control, min_btn: Button, max_btn: Button) -> void:
	win.set_meta("window_mode", "")
	min_btn.set_meta("window_control", true)
	max_btn.set_meta("window_control", true)
	min_btn.pressed.connect(_window_mode.bind(win, bar, "min"))
	max_btn.pressed.connect(_window_mode.bind(win, bar, "max"))


## Opening a minimized window again brings it back as it was. False when it was not minimized.
static func bring_back(win: Control) -> bool:
	if win.is_queued_for_deletion() or win.get_meta("window_mode", "") != "min":
		return false
	_window_mode(win, win.get_meta("window_bar"), "min")
	win.move_to_front()
	return true


static func _window_mode(win: Control, bar: Control, mode: String) -> void:
	var was: String = win.get_meta("window_mode")
	if was == "":
		win.set_meta("window_back", [win.anchor_left, win.anchor_top, win.anchor_right, win.anchor_bottom,
			win.offset_left, win.offset_top, win.offset_right, win.offset_bottom, win.custom_minimum_size])
	elif was == "min":
		for c in win.get_meta("window_hidden"):
			if is_instance_valid(c):
				c.visible = true
	var back: Array = win.get_meta("window_back")
	win.custom_minimum_size = back[8]
	for side in 4:
		win.set_anchor_and_offset(side, back[side], back[4 + side], true)
	mode = "" if mode == was else mode
	win.set_meta("window_mode", mode)
	win.set_meta("window_bar", bar)
	if mode == "":
		return
	win.custom_minimum_size = Vector2.ZERO
	var screen := win.get_parent() as Control
	if mode == "min":
		var hidden: Array = bar.get_parent().get_children().filter(func(c): return c is Control and c != bar and c.visible)
		for c in hidden:
			c.visible = false
		win.set_meta("window_hidden", hidden)
		var h := win.get_combined_minimum_size().y
		win.set_anchors_preset(Control.PRESET_TOP_LEFT)
		win.position = Vector2(10, screen.size.y * 0.925 - h - 6)
		win.size = Vector2(320, h)
		return
	var top := 0.0
	for b in screen.get_parent().find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and (b as Button).text.contains("Exit Monitor"):
			top = (b as Button).get_global_rect().end.y - screen.global_position.y + 6.0
	for side in 4:
		win.set_anchor_and_offset(side, [0.0, 0.0, 1.0, 0.925][side], top if side == SIDE_TOP else 0.0, true)


## Buttons inside the console: flat dark grey.
static func _cmd_button(b: Button, text: Color) -> void:
	var sb := flat(Color(0.16, 0.16, 0.18))
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(c, text)
	b.add_theme_constant_override("outline_size", 0)


## The Enter button of a welcome screen: white in every COC.
static func white_button(b: Button) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.WHITE
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	for state in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(state, sb)
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(c, Color.BLACK)
	b.add_theme_constant_override("outline_size", 0)
