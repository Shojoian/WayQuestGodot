# Scripts/ui/MobileUI.gd
# Phones only (Global adds it, like TouchTextRewriter): makes every screen bigger and easier to use
# with fingers, without changing each screen's script. It:
#   1. sizes the whole 2D UI to the phone's physical screen (content_scale_factor), so a button is
#      about the same size on every phone, then multiplies it by Settings > UI Size,
#   2. gives the shared theme touch-sized parts: thick slider handles, wide scroll bars, roomy
#      drop-down lists and text fields,
#   3. watches controls as they appear: buttons and text fields get a finger-sized minimum height,
#      tiny text gets a readable minimum size, scroll lists ignore small finger wobbles,
#   4. keeps floating panels on the screen (shrinks one that no longer fits) and moves corner HUD
#      buttons clear of a notch or rounded corners,
#   5. draws the PC screens at one fixed size, and shows what is being typed above the keyboard.
# Desktop test: set WAYQUEST_MOBILE_UI=1 (and optionally WAYQUEST_MOBILE_UI_MM=68, the short side of
# the phone screen to pretend, in millimetres).
extends Node

signal scale_changed(factor: float)

## The project's 2D base height (Godot's default 1152 x 648, stretched with "expand").
const BASE_HEIGHT := 648.0
## Size of one UI pixel on the phone, in millimetres. On a typical 6.5" phone (short side ~68 mm)
## this gives a factor of about 1.3, so a 52 px button is ~7 mm tall: an easy thumb target.
const TARGET_MM_PER_PX := 0.136
const MIN_FACTOR := 0.9
const MAX_FACTOR := 1.7
## Settings > UI Size: Small, Normal, Large, Extra large.
const SIZE_STEPS := [0.88, 1.0, 1.14, 1.28]
const SIZE_NAMES := ["Small", "Normal", "Large", "Largest"]

## Smallest tap target (UI pixels, before the factor).
const MIN_TOUCH := 52.0
const MIN_FIELD := 52.0
const MIN_SLIDER := 40.0
## Smallest readable text (UI pixels, before the factor).
const MIN_FONT := 13
const MIN_RICH_FONT := 14
## On-screen game controls (joystick, buttons) keep about this size; they are already thumb-sized.
const TOUCH_CONTROLS_SIZE := 1.12

## A PC screen (WaysOS) is drawn at this size whatever the phone or Settings > UI Size says: its windows,
## icons and taskbar are laid out for a PC, and grew over each other when they followed the UI size.
const PC_SCREEN_FACTOR := 1.1
## The cable crimping table (and its LAN tester) is laid out for a PC's height too.
const CRIMP_FACTOR := 1.0
## Space kept between Exit Monitor and the Task Progress on a PC screen.
const EXIT_GAP := 10.0
const TYPING_FONT := 20
const CRIMP_TRACKER_W := 300.0
## Half the width of the dialog box at the bottom: between the joystick and the right-hand buttons.
const STATUS_HALF := 262.0
const STATUS_LOWER := 22.0

const FIT_EVERY := 0.3
const META_DONE := &"mobile_ui_done"
const META_FIT := &"mobile_ui_fit"
const META_SKIP := &"mobile_ui_skip"     # set on a control to leave it exactly as built
const META_FOLDED := &"mobile_ui_folded"
const META_FOLD_HID := &"mobile_ui_fold_hid"
const META_LIST_FONT := &"mobile_ui_list_font"
## How far the right-hand touch buttons move up (UI pixels).
const CLUSTER_LIFT := 20.0
## Mission trackers on phones: width and text sizes (UI pixels).
const TRACKER_W := 440.0
const TRACKER_HEAD_FONT := 17
const TRACKER_FONT := 16
const LIST_FONT_MIN := 11      # an open list of many steps is written no smaller than this
const TASKBAR_TOP := 0.925     # the WaysOS taskbar is the bottom 7.5 % of a PC screen (WallpaperStartButton)
const META_NO_TASKBAR := &"mobile_ui_no_taskbar"     # a window on a screen with no taskbar (setup screens)
const META_TOP_FRAC := &"mobile_ui_top_frac"         # the window starts this far down the screen (0..1)

var factor: float = 1.0
var auto_factor: float = 1.0
var _panels: Array = []      # WeakRefs to Panel / PanelContainer that might not fit
var _trackers: Array = []    # WeakRefs to mission tracker panels (folded to the current step)
var _t := 0.0
var _safe := {"left": 0.0, "top": 0.0, "right": 0.0, "bottom": 0.0}
var _pc_screens: Array = []  # WeakRefs to the PC screens ("...MonitorRoot") made so far
var _crimping: WeakRef = weakref(null)      # the crimping game on screen
var _typing: PanelContainer = null
var _typing_text: Label = null
## Height of a pretend on-screen keyboard in UI pixels (PC tests only).
var test_keyboard := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000      # after the game scripts, so tracker placement wins each frame
	auto_factor = _auto_factor()
	_tune_theme()
	apply_size()
	get_tree().node_added.connect(_on_node_added)
	get_viewport().size_changed.connect(_on_viewport_resized)
	for n in get_tree().root.find_children("*", "", true, false):
		_on_node_added(n)
	# Desktop test: WAYQUEST_MOBILE_UI_SHOT=C:/path/shot.png saves the screen after 3 s (or
	# WAYQUEST_MOBILE_UI_SHOT_DELAY seconds) and quits.
	var shot := OS.get_environment("WAYQUEST_MOBILE_UI_SHOT")
	if shot != "":
		var delay := maxf(float(OS.get_environment("WAYQUEST_MOBILE_UI_SHOT_DELAY")), 3.0)
		get_tree().create_timer(delay, true, false, true).timeout.connect(func():
			get_viewport().get_texture().get_image().save_png(shot)
			get_tree().quit())


## The factor for this phone's screen at UI Size "Normal".
func _auto_factor() -> float:
	var short_mm := float(OS.get_environment("WAYQUEST_MOBILE_UI_MM"))
	if short_mm <= 0.0:
		var screen := DisplayServer.screen_get_size()
		var dpi := float(DisplayServer.screen_get_dpi())
		if dpi <= 0.0 or screen == Vector2i.ZERO:
			return 1.3                     # unknown screen: the typical phone value
		short_mm = float(mini(screen.x, screen.y)) / dpi * 25.4
	var mm_per_px := short_mm / BASE_HEIGHT
	return clampf(TARGET_MM_PER_PX / mm_per_px, 1.0, MAX_FACTOR)


## Applies Global.ui_size (Settings > UI Size). Call again after changing it.
func apply_size() -> void:
	var step: float = SIZE_STEPS[clampi(int(Global.ui_size), 0, SIZE_STEPS.size() - 1)]
	factor = clampf(auto_factor * step, MIN_FACTOR, MAX_FACTOR)
	_apply_factor()
	scale_changed.emit(factor)


## The UI size on screen now: the player's, or the fixed one while a PC screen is open.
func _apply_factor() -> void:
	var want := factor
	if pc_screen_open():
		want = PC_SCREEN_FACTOR
	elif _crimping.get_ref() != null and (_crimping.get_ref() as Control).is_visible_in_tree():
		want = CRIMP_FACTOR
	if is_equal_approx(get_tree().root.content_scale_factor, want):
		return
	get_tree().root.content_scale_factor = want
	_update_safe_area()
	_t = FIT_EVERY        # re-check panels on the next frame


func pc_screen_open() -> bool:
	for w in _pc_screens:
		var s = (w as WeakRef).get_ref()
		if s != null and not (s as Node).is_queued_for_deletion() and (s as Control).is_visible_in_tree():
			return true
	return false


func _on_viewport_resized() -> void:
	_update_safe_area()
	_t = FIT_EVERY


# ── Theme ────────────────────────────────────────────────────────────────────

## Touch-sized parts on the shared theme (the project theme everything inherits from).
func _tune_theme() -> void:
	var th := ThemeDB.get_project_theme()
	if th == null:
		return
	# The concept's typeface (Plus Jakarta Sans) everywhere on phones.
	th.default_font = PhoneStyle.font(500)
	th.set_font("bold_font", "RichTextLabel", PhoneStyle.font(700))
	th.set_font("normal_font", "RichTextLabel", PhoneStyle.font(500))
	# Slider: a thicker track and a big round handle.
	# The knob and track pictures of the WayQuest UI set (assets/ui), finger-sized.
	var kit := preload("res://Scripts/ui/UiKit.gd")
	var grab: Texture2D = kit.small("slider_knob", 30)
	var grab_hi: Texture2D = kit.small("slider_knob", 34)
	if grab == null:
		grab = _disc_texture(30, UITheme.ACCENT, Color(1, 1, 1, 0.95))
		grab_hi = _disc_texture(34, UITheme.ACCENT.lightened(0.25), Color.WHITE)
	for slider in ["HSlider", "VSlider"]:
		th.set_icon("grabber", slider, grab)
		th.set_icon("grabber_highlight", slider, grab_hi)
		th.set_icon("grabber_disabled", slider, _disc_texture(30, Color(0.4, 0.5, 0.6), Color(1, 1, 1, 0.4)))
		var track: StyleBox = kit.box(&"track")
		if track is StyleBoxEmpty:
			track = _box(Color(0.02, 0.05, 0.12, 0.95), Color(0.3, 0.5, 0.8, 0.5), 6)
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		th.set_stylebox("slider", slider, track)
		var fill := _box(Color(0.0, 0.7, 0.9, 0.85), Color(0, 0, 0, 0), 6)
		fill.content_margin_top = 4
		fill.content_margin_bottom = 4
		th.set_stylebox("grabber_area", slider, fill)
		th.set_stylebox("grabber_area_highlight", slider, fill)
	# Scroll bars wide enough to grab with a thumb.
	for bar in ["VScrollBar", "HScrollBar"]:
		var scroll := _box(Color(0.02, 0.05, 0.12, 0.6), Color(0, 0, 0, 0), 6)
		scroll.set_content_margin_all(5)
		th.set_stylebox("scroll", bar, scroll)
		th.set_stylebox("scroll_focus", bar, scroll)
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var a := 0.55 if state == "grabber" else 0.9
			var g := _box(Color(0.0, 0.75, 0.95, a), Color(0, 0, 0, 0), 6)
			g.set_content_margin_all(5)
			th.set_stylebox(state, bar, g)
	# Drop-down lists (OptionButton, menus): taller rows and bigger text.
	th.set_constant("v_separation", "PopupMenu", 18)
	th.set_constant("item_start_padding", "PopupMenu", 16)
	th.set_constant("item_end_padding", "PopupMenu", 16)
	th.set_font_size("font_size", "PopupMenu", 18)
	# Text fields: room above and below the text.
	for state in ["normal", "focus", "read_only"]:
		var sb := th.get_stylebox(state, "LineEdit")
		if sb:
			sb = sb.duplicate()
			sb.content_margin_top = maxf(sb.content_margin_top, 12)
			sb.content_margin_bottom = maxf(sb.content_margin_bottom, 12)
			sb.content_margin_left = maxf(sb.content_margin_left, 14)
			th.set_stylebox(state, "LineEdit", sb)
	# Tabs: wider hit areas.
	for state in ["tab_selected", "tab_unselected", "tab_hovered"]:
		for type in ["TabContainer", "TabBar"]:
			var tsb := th.get_stylebox(state, type)
			if tsb:
				tsb = tsb.duplicate()
				tsb.content_margin_left = maxf(tsb.content_margin_left, 18)
				tsb.content_margin_right = maxf(tsb.content_margin_right, 18)
				tsb.content_margin_top = maxf(tsb.content_margin_top, 12)
				tsb.content_margin_bottom = maxf(tsb.content_margin_bottom, 12)
				th.set_stylebox(state, type, tsb)


static func _box(bg: Color, border: Color, radius: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1 if border.a > 0.0 else 0)
	s.set_corner_radius_all(radius)
	return s


## A filled circle with a ring, drawn once (slider handles).
static func _disc_texture(size: int, fill: Color, ring: Color) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := (size - 1) * 0.5
	var r := size * 0.5 - 1.0
	for y in size:
		for x in size:
			var d := Vector2(x - c, y - c).length()
			var a := clampf(r - d + 0.5, 0.0, 1.0)
			var col := ring if d > r - 3.0 else fill
			img.set_pixel(x, y, Color(col, col.a * a))
	return ImageTexture.create_from_image(img)


# ── Controls as they appear ──────────────────────────────────────────────────

func _on_node_added(n: Node) -> void:
	if n.name == &"CrimpingGame":
		_crimping = weakref(n)
		_apply_factor()                # at once: it measures the screen in its _ready
	if n is Control and String(n.name).ends_with("MonitorRoot"):
		_pc_screens = _pc_screens.filter(func(w): return (w as WeakRef).get_ref() != null)
		_pc_screens.append(weakref(n))
		_apply_factor()
	if n is Control or (n is CanvasLayer and n.name == &"TouchControls"):
		# Deferred: the script that made it usually sets its size and text right after add_child.
		_adapt.call_deferred(n)


func _adapt(n) -> void:            # untyped: a freed node must reach the validity check
	if not is_instance_valid(n) or not n.is_inside_tree() or n.has_meta(META_DONE):
		return
	n.set_meta(META_DONE, true)
	if n is CanvasLayer:
		_adapt_touch_controls(n)
		return
	var c := n as Control
	if c.has_meta(META_SKIP) or _in_touch_controls(c):
		return
	if c is Button:
		_adapt_button(c)
	elif c is LineEdit:
		c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, MIN_FIELD)
	elif c is Slider:
		if c is HSlider:
			c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, MIN_SLIDER)
		else:
			c.custom_minimum_size.x = maxf(c.custom_minimum_size.x, MIN_SLIDER)
	elif c is ScrollContainer:
		var sc := c as ScrollContainer
		if sc.scroll_deadzone < 24:
			sc.scroll_deadzone = 24          # a tap on a button in a list is not read as a scroll (Debug 2: 12 was too touchy)
	elif c is SpinBox:
		c.custom_minimum_size.y = maxf(c.custom_minimum_size.y, MIN_FIELD)
	_swap_font(c)
	if c is Label or c is Button:
		_floor_font(c)
	elif c is RichTextLabel:
		var rs := c.get_theme_font_size(&"normal_font_size")
		if rs > 0 and rs < MIN_RICH_FONT:
			c.add_theme_font_size_override(&"normal_font_size", MIN_RICH_FONT)
	if c.name == &"StatusPanel" and c.anchor_left == 0.5 and c.anchor_right == 0.5:
		c.offset_left = maxf(c.offset_left, -STATUS_HALF)      # its ends ran under the joystick and Jump
		c.offset_right = minf(c.offset_right, STATUS_HALF)
		if is_equal_approx(c.anchor_top, 1.0) and c.offset_bottom <= -40.0:
			c.offset_top += STATUS_LOWER        # a little lower: it sat too high (Debug 2)
			c.offset_bottom += STATUS_LOWER
	if c is Panel or c is PanelContainer:
		_panels.append(weakref(c))
	if c is PanelContainer and (c.name == &"TaskProgressTracker" or c.get_parent() is QuestTracker):
		_make_foldable(c)
	_nudge_from_edges(c)


func _adapt_button(b: Button) -> void:
	if b.name == &"WallpaperStartButton" or String(b.name).begins_with("Taskbar"):
		return                        # WaysOS taskbar: as tall as the bar in the wallpaper
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, MIN_TOUCH)
	# Icon-only and one-letter buttons ("X", "?", "<") stay square instead of becoming thin slivers.
	if b.text.strip_edges().length() <= 2:
		b.custom_minimum_size.x = maxf(b.custom_minimum_size.x, MIN_TOUCH)


## Screens that set the system font themselves (bold titles, LabelSettings) get Plus Jakarta Sans at
## the same weight, so every text on a phone uses the concept's typeface.
func _swap_font(c: Control) -> void:
	if c.has_theme_font_override(&"font"):
		var f := c.get_theme_font(&"font")
		if f is SystemFont:
			c.add_theme_font_override(&"font", PhoneStyle.font(clampi((f as SystemFont).font_weight, 400, 800)))
	if c is Label and (c as Label).label_settings != null:
		var ls := (c as Label).label_settings
		if ls.font == null or ls.font is SystemFont:
			ls.font = PhoneStyle.font(clampi((ls.font as SystemFont).font_weight, 400, 800) if ls.font else 500)


func _floor_font(c: Control) -> void:
	if c is Label and (c as Label).label_settings != null:
		var ls := (c as Label).label_settings
		if ls.font_size < MIN_FONT:
			ls.font_size = MIN_FONT
		return
	var fs := c.get_theme_font_size(&"font_size")
	if fs > 0 and fs < MIN_FONT:
		c.add_theme_font_size_override(&"font_size", MIN_FONT)


func _in_touch_controls(c: Node) -> bool:
	var p := c.get_parent()
	while p != null:
		if p is CanvasLayer:
			return p.name == &"TouchControls"
		p = p.get_parent()
	return false


## The joystick grows with the factor (bigger is easier to steer), the right-hand button cluster
## stays at about its designed size so it does not cover the view.
func _adapt_touch_controls(layer: CanvasLayer) -> void:
	var cluster := layer.get_node_or_null("ButtonCluster") as Control
	if cluster == null:
		return
	# The big Interact button sits low in the cluster and ran off the bottom edge of 20:9 phones.
	cluster.offset_top -= CLUSTER_LIFT
	cluster.offset_bottom -= CLUSTER_LIFT
	var s := TOUCH_CONTROLS_SIZE / maxf(factor, 0.01)
	if s >= 1.0:
		return
	cluster.pivot_offset = cluster.size       # anchored bottom-right: shrink toward that corner
	cluster.scale = Vector2(s, s)


# ── Mission trackers: folded to the current step ─────────────────────────────

## The COC "Task Progress" panels and the story-quest QuestTracker start folded on phones: the
## title and the step to do now. A tap shows every step; another tap folds it again.
func _make_foldable(p: PanelContainer) -> void:
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.set_meta(META_FOLDED, true)
	p.add_theme_stylebox_override("panel", PhoneStyle.glass(12))       # mobile UI concept: glass panel
	# Touch arrives as an emulated mouse click, so one handler covers both.
	p.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			p.set_meta(META_FOLDED, not bool(p.get_meta(META_FOLDED, true)))
			_fold(p)
			_fit_list(p)
			p.accept_event())
	_trackers.append(weakref(p))
	_fold.call_deferred(p)


func _fold(p: PanelContainer) -> void:
	if not is_instance_valid(p):
		return
	var info := _tracker_info(p)
	var v: VBoxContainer = info.get("vbox")
	if v == null:
		return
	var folded := bool(p.get_meta(META_FOLDED, true))
	var current: Node = info.get("current")
	for child in v.get_children():
		if child == info.get("header") or child.name == &"MobileFoldHint":
			continue
		var should_hide: bool = folded and child != current
		if should_hide and (child as CanvasItem).visible:
			(child as CanvasItem).visible = false
			child.set_meta(META_FOLD_HID, true)
		elif not should_hide and child.has_meta(META_FOLD_HID):
			(child as CanvasItem).visible = true
			child.remove_meta(META_FOLD_HID)
	var hint := v.get_node_or_null("MobileFoldHint") as Label
	if hint == null:
		hint = UITheme.label("", MIN_FONT, UITheme.MUTED)
		hint.name = "MobileFoldHint"
		hint.set_meta(META_DONE, true)
		v.add_child(hint)
	var total: int = info.get("total", 0)
	hint.visible = total > 1
	hint.text = ("▾  Tap to see all %d steps (%d done)" % [total, info.get("done", 0)]) if folded else "▴  Tap to show only the next step"
	_enlarge_tracker(v, info.get("header"))
	# A panel with its own size (one in a PC screen) kept the unfolded height: an empty box under the step.
	if p.size.y > p.get_combined_minimum_size().y + 4.0:
		p.set_deferred(&"size", Vector2(p.size.x, 0.0))


## Open, the list ends above the dialog box or the taskbar: one of many steps is written smaller (scaled down,
## its text was tiny and it landed on the buttons). Folded, it goes back to the normal size.
func _fit_list(p: PanelContainer) -> void:
	_list_font(p, TRACKER_FONT)
	for i in 6:
		await get_tree().process_frame
		await get_tree().process_frame      # the rows just shown get their width, then their height
		if not is_instance_valid(p) or bool(p.get_meta(META_FOLDED, true)):
			return
		var now := int(p.get_meta(META_LIST_FONT, TRACKER_FONT))
		var tall := p.get_combined_minimum_size().y
		if tall <= _list_room(p) or now <= LIST_FONT_MIN:
			return
		_list_font(p, clampi(int(now * _list_room(p) / tall), LIST_FONT_MIN, now - 1))


func _list_font(p: Control, size: int) -> void:
	var info := _tracker_info(p)
	if info.is_empty() or int(p.get_meta(META_LIST_FONT, TRACKER_FONT)) == size:
		return
	p.set_meta(META_LIST_FONT, size)
	for l in (info["vbox"] as Node).find_children("*", "Label", true, false):
		if l == info["header"]:
			continue
		(l as Label).add_theme_font_size_override(&"font_size", size - 2 if l.name == &"MobileFoldHint" else size)
		if l.get_parent() is PanelContainer:
			(l.get_parent() as Control).custom_minimum_size = Vector2(size + 10, size + 10)


## From the top of the list down to the dialog box (room) or the taskbar (PC screen).
func _list_room(p: Control) -> float:
	var vis := p.get_viewport_rect().size
	var bottom := vis.y - float(_safe.bottom) - 8.0
	if pc_screen_open():
		bottom = vis.y * 0.925 - 6.0
	elif get_tree().current_scene:
		var box := get_tree().current_scene.get_node_or_null("UI/StatusPanel") as Control
		if box and box.is_visible_in_tree() and box.modulate.a > 0.0 and box.get_global_rect().position.y > vis.y * 0.5:
			bottom = box.get_global_rect().position.y - 6.0
	return bottom - p.get_global_rect().position.y


## Readable on a phone: the trackers are built with 12-13 px text for a PC screen.
func _enlarge_tracker(v: VBoxContainer, header: Node) -> void:
	var font := int(v.get_parent().get_meta(META_LIST_FONT, TRACKER_FONT))
	for l in v.find_children("*", "Label", true, false):
		var lbl := l as Label
		if lbl.has_meta(&"mobile_ui_big"):
			continue
		lbl.set_meta(&"mobile_ui_big", true)
		if lbl == header:
			lbl.add_theme_font_override(&"font", PhoneStyle.font(700))
			lbl.add_theme_font_size_override(&"font_size", TRACKER_HEAD_FONT)
		elif lbl.name == &"MobileFoldHint":
			lbl.add_theme_font_size_override(&"font_size", font - 2)
		elif String(lbl.text).length() <= 1 or lbl.name == &"IconLabel":
			lbl.add_theme_font_size_override(&"font_size", font)       # the ✓ in the box
			var box := lbl.get_parent() as Control
			if box is PanelContainer:
				box.custom_minimum_size = Vector2(26, 26)
				box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN     # stays square beside a two-line step
		else:
			lbl.add_theme_font_size_override(&"font_size", font)
			# Long steps wrap inside the fixed width instead of stretching the panel across the view.
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.clip_text = false             # a clipped / trimmed wrapping Label asks for 1 px of height: the step vanished
			lbl.text_overrun_behavior = TextServer.OVERRUN_NO_TRIMMING
			lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL


## Phones: trackers sit at the top centre, clear of the pause button and touch buttons on the right
## and the checklist / inventory buttons on the left. Mission code moves them back while it runs, so
## this is applied every frame (MobileUI processes after the game scripts). Trackers shown inside a
## monitor screen keep their place.
func _place_tracker(p: Control) -> void:
	var par := p.get_parent()
	if par == null or not (par is QuestTracker or par.name == &"UI" or String(par.name).contains("TaskTracker") or _in_room_kit(par)):
		return
	if _crimping.get_ref() != null and (_crimping.get_ref() as Control).is_visible_in_tree():
		# The wire slots are at the top middle: under the red Stand Up button until the cable is tested.
		var left := -(CRIMP_TRACKER_W + 20.0 + float(_safe.right))
		if p.anchor_left != 1.0 or p.offset_left != left:
			p.custom_minimum_size.x = CRIMP_TRACKER_W
			p.anchor_left = 1.0
			p.anchor_right = 1.0
			p.anchor_top = 0.0
			p.anchor_bottom = 0.0
			p.offset_left = left
			p.offset_right = -20.0 - float(_safe.right)
			p.offset_top = 112.0
			p.offset_bottom = 112.0
			p.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			p.size = Vector2(CRIMP_TRACKER_W, 0.0)
		return
	var half := TRACKER_W * 0.5
	var top: float = 12.0 + float(_safe.top)
	if p.anchor_left != 0.5 or p.anchor_right != 0.5 or p.anchor_top != 0.0 or p.offset_left != -half or p.offset_top != top:
		p.anchor_left = 0.5
		p.anchor_right = 0.5
		p.anchor_top = 0.0
		p.anchor_bottom = 0.0
		p.offset_left = -half
		p.offset_right = half
		p.offset_top = top
		p.offset_bottom = top
		p.grow_horizontal = Control.GROW_DIRECTION_BOTH
		p.grow_vertical = Control.GROW_DIRECTION_END
	if p.custom_minimum_size.x != TRACKER_W:
		p.custom_minimum_size.x = TRACKER_W


## COC 2.5, 3.6 to 3.9 and 4.7 to 4.9 put the Task Progress on their own layer: the same place as the others.
func _in_room_kit(par: Node) -> bool:
	var layer := par.get_parent()
	return layer is CanvasLayer and layer.get_parent() != null and layer.get_parent().has_method("setup_kit")


## Header, step rows, how many are ticked and the first one that is not, for a tracker panel.
func _tracker_info(p: Control) -> Dictionary:
	var v: VBoxContainer = null
	for child in p.get_children():
		if child is VBoxContainer:
			v = child
			break
	if v == null:
		return {}
	var header: Node = null
	var rows: Array = []
	for child in v.get_children():
		if child.name == &"MobileFoldHint":
			continue
		if header == null and child is Label:
			header = child
		elif child is HBoxContainer:
			rows.append(child)
	var done := 0
	var current: Node = null
	for r in rows:
		if _row_ticked(r):
			done += 1
		elif current == null:
			current = r
	var title := ""
	if header:
		title = String((header as Label).text).replace("🎯", "").replace("Task Progress", "").strip_edges()
		title = title.trim_prefix("—").trim_prefix("-").strip_edges()
	return {"vbox": v, "header": header, "rows": rows, "done": done, "total": rows.size(), "current": current, "title": title}


static func _row_ticked(row: Node) -> bool:
	if row.get_child_count() == 0:
		return false
	for l in [row.get_child(0)] + row.get_child(0).find_children("*", "Label", true, false):
		if l is Label:
			var t := String((l as Label).text)
			if "✓" in t or "✔" in t or "✅" in t:
				return true
	return false


## The pause menu hides the trackers while it is open (its mission card shows the same progress, and
## the COC trackers sit on a layer above it) and shows them again when it closes.
func set_trackers_hidden(on: bool) -> void:
	for w in _trackers:
		var p = (w as WeakRef).get_ref()
		if p == null:
			continue
		if on and (p as CanvasItem).visible:
			(p as CanvasItem).visible = false
			p.set_meta(&"mobile_ui_pause_hid", true)
		elif not on and p.has_meta(&"mobile_ui_pause_hid"):
			(p as CanvasItem).visible = true
			p.remove_meta(&"mobile_ui_pause_hid")


## The mission shown by the tracker on screen right now (for the pause menu): {title, done, total,
## current}. Empty when no tracker is showing.
func mission_summary() -> Dictionary:
	for w in _trackers:
		var p = (w as WeakRef).get_ref()
		if p == null or not (p as Control).is_inside_tree():
			continue
		var info := _tracker_info(p)
		if info.is_empty() or int(info["total"]) == 0:
			continue
		var cur := ""
		if info["current"] != null and (info["current"] as Node).get_child_count() > 1:
			for l in (info["current"] as Node).find_children("*", "Label", true, false):
				if String((l as Label).text).length() > 2:
					cur = (l as Label).text
					break
		return {"title": info["title"], "done": info["done"], "total": info["total"], "current": cur}
	return {}


# ── Notches and rounded corners ──────────────────────────────────────────────

func _update_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return          # a PC trying the phone UI: its "safe area" is the whole monitor, not this window
	var win := DisplayServer.window_get_size()
	var safe := DisplayServer.get_display_safe_area()
	if win.x <= 0 or win.y <= 0 or safe.size.x <= 0:
		return
	var vis := get_viewport().get_visible_rect().size
	var k := vis.x / float(win.x)            # window pixels -> UI pixels
	_safe = {
		"left": maxf(0.0, safe.position.x) * k,
		"top": maxf(0.0, safe.position.y) * k,
		"right": maxf(0.0, win.x - safe.end.x) * k,
		"bottom": maxf(0.0, win.y - safe.end.y) * k,
	}


## Corner and edge HUD pieces (pause button, tracker, back arrow...) move inside the safe area.
func _nudge_from_edges(c: Control) -> void:
	var p := c.get_parent()
	if p is Container or not (p is CanvasLayer or p == get_tree().current_scene or p is Window):
		return
	if c.anchor_left == 0.0 and c.anchor_right == 0.0 and c.offset_left < _safe.left:
		var dx: float = _safe.left - c.offset_left
		c.offset_left += dx
		c.offset_right += dx
	elif c.anchor_left == 1.0 and c.anchor_right == 1.0 and c.offset_right > -_safe.right:
		var dx2: float = c.offset_right + _safe.right
		c.offset_left -= dx2
		c.offset_right -= dx2
	if c.anchor_top == 0.0 and c.anchor_bottom == 0.0 and c.offset_top < _safe.top:
		var dy: float = _safe.top - c.offset_top
		c.offset_top += dy
		c.offset_bottom += dy


# ── Panels that no longer fit ────────────────────────────────────────────────

func _process(delta: float) -> void:
	_apply_factor()
	_show_typing()
	for w in _trackers:
		var tp = (w as WeakRef).get_ref()
		if tp != null and (tp as CanvasItem).is_visible_in_tree():
			_place_tracker(tp)
			# Every frame: the game puts a PC-screen tracker back at its PC spot when a window comes to the
			# front, and the 0.3 s fix showed as a jump on each tap (Debug 2, COC 4.5).
			_keep_inside(tp)
	_t += delta
	if _t < FIT_EVERY:
		return
	_t = 0.0
	_pause_on_screens()
	var keep: Array = []
	for w in _panels:
		var p = (w as WeakRef).get_ref()
		if p == null:
			continue
		keep.append(w)
		if (p as CanvasItem).is_visible_in_tree() and not (p as Node).has_meta(META_FOLDED):      # trackers: _fit_list
			_fit(p)
	_panels = keep
	# Steps get ticked (or rebuilt) as the player works: keep the folded tracker on the current one.
	var live: Array = []
	for w in _trackers:
		var t = (w as WeakRef).get_ref()
		if t == null:
			continue
		live.append(w)
		if (t as CanvasItem).is_visible_in_tree():
			_fold(t)
			var lf := int((t as Node).get_meta(META_LIST_FONT, TRACKER_FONT))
			if not bool((t as Node).get_meta(META_FOLDED, true)) and lf > LIST_FONT_MIN and (t as Control).get_combined_minimum_size().y > _list_room(t) + 1.0:
				_list_font(t, lf - 1)
	_trackers = live


## A PC screen with no Exit Monitor button (the jobs done wholly on the screen: 1.4, 3.2 to 3.4, the end of 4.6)
## gets a Pause button in its place: a phone has no Esc key (Debug 2). The tracker moves below it (_clear_of_exit).
func _pause_on_screens() -> void:
	for w in _pc_screens:
		var sc = (w as WeakRef).get_ref()
		if sc == null or not (sc as Control).is_visible_in_tree():
			continue
		var mine := (sc as Node).get_node_or_null("MobilePauseButton") as Button
		var other := false
		for b in (sc as Node).find_children("*", "Button", true, false):
			if b != mine and (b as Button).is_visible_in_tree() and ((b as Button).text.contains("Exit Monitor") or b.has_meta(&"screen_pause")):
				other = true
				break
		if other:
			if mine:
				mine.visible = false
			continue
		if mine == null:
			mine = Button.new()
			mine.name = "MobilePauseButton"
			mine.set_meta(&"screen_pause", true)
			mine.anchor_left = 1.0
			mine.anchor_right = 1.0
			mine.offset_left = -89.0
			mine.offset_right = -24.0
			mine.offset_top = 24.0
			mine.offset_bottom = 89.0
			mine.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			pause_icon(mine)
			mine.pressed.connect(func():
				var scene := get_tree().current_scene
				if scene and scene.has_method("open_pause_menu"):
					scene.open_pause_menu())
			(sc as Node).add_child(mine)
		mine.visible = true
		if mine.get_index() != (sc as Node).get_child_count() - 1:
			(sc as Node).move_child(mine, -1)


## The round pause icon of the room (HudPolish), on a Button (Debug 2: an icon, not a text button).
static func pause_icon(b: Button) -> void:
	b.text = ""
	b.custom_minimum_size = Vector2(65, 65)
	b.set_meta(META_SKIP, true)
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UITheme.panel(40, Color(0.035, 0.07, 0.16, 0.82), Color(0.0, 0.85, 1.0, 0.55), 0)
	sb.shadow_size = 8
	bg.add_theme_stylebox_override("panel", sb)
	b.add_child(bg)
	var bars := UITheme.label("❚❚", 20, UITheme.TEXT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	b.add_child(bars)
	b.tooltip_text = "Pause"


## A tracker drawn on a PC screen keeps its PC spot, but the phone's bigger text makes it wider, so
## it can stick out on the right (COC 3.3, 3.4): it is moved back inside. Room trackers are placed by
## _place_tracker and never get here sticking out.
func _keep_inside(p: Control) -> void:
	if p.get_parent() is Container:
		return
	_clear_of_exit(p)
	var right := p.get_viewport_rect().size.x - float(_safe.right) - 8.0
	var r := p.get_global_rect()
	if r.end.x > right and r.size.x < right:
		p.global_position.x -= r.end.x - right


## The finger-sized Exit Monitor button is taller and wider than on a PC: it ran off the right edge and
## under the Task Progress below it. The button moves inside, the tracker moves down below it.
func _clear_of_exit(p: Control) -> void:
	var exit: Button = null
	for b in p.get_parent().find_children("*", "Button", true, false):
		if (b as Button).is_visible_in_tree() and ((b as Button).text.contains("Exit Monitor") or b.has_meta(&"screen_pause")):
			exit = b
	if exit == null:
		return
	var e := exit.get_global_rect()
	var right := p.get_viewport_rect().size.x - float(_safe.right) - 8.0
	if not exit.get_parent() is Container and e.end.x > right:
		exit.global_position.x -= e.end.x - right
		e = exit.get_global_rect()
	var r := p.get_global_rect()
	if r.position.x < e.end.x and e.position.x < r.end.x and r.position.y < e.end.y + EXIT_GAP and r.end.y > e.position.y:
		var dy := e.end.y + EXIT_GAP - r.position.y
		p.offset_top += dy
		p.offset_bottom += dy


# ── Typing with the phone's keyboard ─────────────────────────────────────────

## The phone's keyboard covers more than half of the screen, so the player could not see the field
## they type in. While it hides the field, a bar right above the keyboard shows the field's text.
func _show_typing() -> void:
	var f := get_viewport().gui_get_focus_owner()
	var kb := _keyboard_height()
	var vis := get_viewport().get_visible_rect().size
	var editing: bool = (f is LineEdit and (f as LineEdit).editable) or (f is TextEdit and (f as TextEdit).editable)
	if kb < 1.0 or not editing or f.get_global_rect().end.y <= vis.y - kb:
		if _typing and _typing.visible:
			_typing.visible = false
		return
	if _typing == null:
		_make_typing_bar()
	var text := ""
	var caret := 0
	if f is LineEdit:
		text = (f as LineEdit).text
		caret = (f as LineEdit).caret_column
		if (f as LineEdit).secret:
			text = "•".repeat(maxi(text.length() - 1, 0)) + text.right(1)      # as on phones: the last letter shows
	else:
		var te := f as TextEdit
		text = te.get_line(te.get_caret_line())
		caret = te.get_caret_column()
	caret = clampi(caret, 0, text.length())
	_typing_text.text = text.left(caret) + "|" + text.substr(caret)
	# Long text: the end being typed stays in view.
	var wide := _typing_text.get_theme_font(&"font").get_string_size(_typing_text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, TYPING_FONT).x > vis.x - 120.0
	_typing_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if wide else HORIZONTAL_ALIGNMENT_LEFT
	_typing.visible = true
	_typing.size = Vector2(vis.x - 24.0 - float(_safe.left) - float(_safe.right), 0.0)
	_typing.position = Vector2(12.0 + float(_safe.left), vis.y - kb - _typing.size.y - 6.0)


func _make_typing_bar() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TypingBar"
	layer.layer = 260
	add_child(layer)
	_typing = PanelContainer.new()
	_typing.set_meta(META_SKIP, true)
	_typing.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := _box(Color.WHITE, UITheme.ACCENT, 10)
	box.set_border_width_all(2)
	box.content_margin_left = 14
	box.content_margin_right = 14
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	_typing.add_theme_stylebox_override(&"panel", box)
	_typing_text = Label.new()
	_typing_text.set_meta(META_SKIP, true)
	_typing_text.clip_text = true
	_typing_text.add_theme_font_override(&"font", PhoneStyle.font(600))
	_typing_text.add_theme_font_size_override(&"font_size", TYPING_FONT)
	_typing_text.add_theme_color_override(&"font_color", Color(0.06, 0.08, 0.14))
	_typing_text.add_theme_color_override(&"font_shadow_color", Color(0, 0, 0, 0))
	_typing.add_child(_typing_text)
	layer.add_child(_typing)


## Height of the phone's keyboard in UI pixels (0 when it is closed).
func _keyboard_height() -> float:
	if test_keyboard > 0.0:
		return test_keyboard
	var win_h := float(DisplayServer.window_get_size().y)
	if win_h <= 0.0 or not DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		return 0.0
	return float(DisplayServer.virtual_keyboard_get_height()) * get_viewport().get_visible_rect().size.y / win_h


# ── Panels that no longer fit ────────────────────────────────────────────────

## A floating panel bigger than the (safe) screen is shrunk around its centre until it fits, then
## moved back inside if it still sticks out. Panels inside lists and rows are left to their container.
func _fit(p: Control) -> void:
	var parent := p.get_parent()
	if parent is BoxContainer or parent is GridContainer or parent is ScrollContainer or parent is FlowContainer:
		return
	if p.size.x <= 1.0 or p.size.y <= 1.0:
		return
	var vis := p.get_viewport_rect().size
	var avail := Rect2(
		Vector2(_safe.left + 8.0, _safe.top + 8.0),
		vis - Vector2(_safe.left + _safe.right + 16.0, _safe.top + _safe.bottom + 16.0))
	# A window on a PC screen stays above the WaysOS taskbar (Debug 2): it moves up, or shrinks when taller.
	var screen := _pc_screen_of(p)
	if screen:
		var sr := screen.get_global_rect()
		var bar := sr.position.y + sr.size.y * (1.0 if p.has_meta(META_NO_TASKBAR) else TASKBAR_TOP) - 4.0
		if (p.size.x >= sr.size.x * 0.95 and p.size.y >= sr.size.y * 0.85) or p.get_global_rect().position.y >= bar - 1.0:
			screen = null          # the desktop, a full-screen app, or a part of the taskbar itself
		else:
			avail.size.y = minf(avail.size.y, bar - avail.position.y)
			if p.has_meta(META_TOP_FRAC):          # e.g. under the logo drawn in the setup screen (COC 1.4)
				var top := sr.position.y + sr.size.y * float(p.get_meta(META_TOP_FRAC))
				avail.size.y -= maxf(0.0, top - avail.position.y)
				avail.position.y = maxf(avail.position.y, top)
	# A form in the room starts below the folded Task Progress at the top middle (Debug 2, 2.5 Repeater Setup).
	var under := -1.0 if screen else _tracker_bottom_over(p)
	if under > avail.position.y:
		avail.size.y -= under - avail.position.y
		avail.position.y = under
	var fits := p.size.x <= avail.size.x and p.size.y <= avail.size.y
	if fits:
		if p.has_meta(META_FIT):
			p.remove_meta(META_FIT)
			p.scale = Vector2.ONE
		if screen or under > 0.0:
			_shift_into(p, avail)
		return
	# Full-screen panels (backdrops) are as big as the screen on purpose.
	if p.size.x >= vis.x - 1.0 and p.size.y >= vis.y - 1.0:
		return
	var s := minf(avail.size.x / p.size.x, avail.size.y / p.size.y)
	s = clampf(s, 0.5, 1.0)
	p.set_meta(META_FIT, true)
	p.pivot_offset = p.size * 0.5
	p.scale = Vector2(s, s)
	_shift_into(p, avail)


## The bottom (+ a gap) of a folded room Task Progress drawn above the form p and across it, or -1.
func _tracker_bottom_over(p: Control) -> float:
	if not p.has_meta(&"coc15_light") or p.get_parent() is Container:
		return -1.0      # only the mission forms (UI.light_window), never menus or the quest board
	var r := p.get_global_rect()
	for w in _trackers:
		var t = (w as WeakRef).get_ref()
		if t == null or not (t as CanvasItem).is_visible_in_tree() or not bool((t as Node).get_meta(META_FOLDED, true)):
			continue
		if _pc_screen_of(t as Node) != null or (t as Node).is_ancestor_of(p):
			continue
		var tr := (t as Control).get_global_rect()
		if tr.position.x < r.end.x and r.position.x < tr.end.x and tr.get_center().y < r.get_center().y:
			return tr.end.y + 8.0
	return -1.0


## The PC screen (a "...MonitorRoot") a control is drawn on, or null.
func _pc_screen_of(c: Node) -> Control:
	var n := c.get_parent()
	while n != null:
		if n is Control and String(n.name).ends_with("MonitorRoot"):
			return n as Control
		n = n.get_parent()
	return null


func _shift_into(p: Control, avail: Rect2) -> void:
	if p.get_parent() is Container:
		return                                # e.g. CenterContainer: it keeps the panel centred
	var r := p.get_global_rect()             # includes the scale
	var shift := Vector2.ZERO
	if r.position.x < avail.position.x:
		shift.x = avail.position.x - r.position.x
	elif r.end.x > avail.end.x:
		shift.x = avail.end.x - r.end.x
	if r.position.y < avail.position.y:
		shift.y = avail.position.y - r.position.y
	elif r.end.y > avail.end.y:
		shift.y = avail.end.y - r.end.y
	if shift != Vector2.ZERO:
		p.global_position += shift
