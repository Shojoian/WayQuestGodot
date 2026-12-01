class_name OnboardingTutorial
extends CanvasLayer

## Interactive spotlight coach-mark tutorial for NavHost.
## Highlights real UI controls in 360° (WayFinder) and GPS Map (WayNavi) modes,
## lets users interact with the highlighted features, and guides them step by step.

signal finished

const JAKARTA := preload("res://FONTS/plus_jakarta_sans/PlusJakartaSans-Variable.ttf")

const C_DIM := Color(0.02, 0.035, 0.07, 0.72)
const C_CARD_BG := Color(0.059, 0.09, 0.165, 0.97)
const C_CARD_BORDER := Color(0.2, 0.255, 0.333, 0.92)
const C_RING := Color("38bdf8")
const C_ACCENT := Color("22c55e")
const C_ACCENT_DARK := Color("15803d")
const C_TEXT := Color("f8fafc")
const C_MUTED := Color("94a3b8")

var _host: Node = null
var _steps: Array[Dictionary] = []
var _index: int = 0
var _pulse_t: float = 0.0
var _bound_btn: BaseButton = null
var _bound_callable: Callable

var _dim_top: ColorRect
var _dim_bottom: ColorRect
var _dim_left: ColorRect
var _dim_right: ColorRect
var _ring: Panel
var _card: PanelContainer
var _step_label: Label
var _skip_btn: Button
var _title_label: Label
var _body_label: Label
var _hint_label: Label
var _back_btn: Button
var _next_btn: Button


func setup(nav_host: Node) -> void:
	_host = nav_host


func _ready() -> void:
	layer = 60
	_build_steps()
	_build_ui()
	_apply_step()


func _build_steps() -> void:
	_steps = [
		{
			"mode": "wayfinder",
			"title": "360° Campus View",
			"body": "Drag or swipe anywhere to look around 360°, pinch or scroll to zoom, and tap glowing ground arrows to walk between campus spots.\n\nNote: Campus nodes are still downloading in the background, so loading the 360° node images may take a while.",
			"hint": "Try dragging to look around, then tap Next.",
			"target": Callable(self, "_target_none"),
			"advance_on_press": false,
		},
		{
			"mode": "wayfinder",
			"title": "Live Rotating Mini-Map",
			"body": "Shows your current spot on campus and rotates with your camera so you always know which direction you're facing.",
			"hint": "",
			"target": Callable(self, "_target_mini_map"),
			"advance_on_press": false,
		},
		{
			"mode": "wayfinder",
			"title": "Find Me (GPS Snap)",
			"body": "Tap Find me anytime to snap your 360° view to the nearest campus spot using your real GPS location.",
			"hint": "Tap the highlighted Find me button (or Next) to try it.",
			"target": Callable(self, "_target_wf_find_me"),
			"advance_on_press": true,
		},
		{
			"mode": "wayfinder",
			"title": "Search & Floor Directories",
			"body": "Tap Search to find buildings, offices, and rooms, inspect floor plans, or jump straight to GPS navigation.",
			"hint": "",
			"target": Callable(self, "_target_wf_search"),
			"advance_on_press": false,
		},
		{
			"mode": "wayfinder",
			"title": "Send Feedback",
			"body": "Spotted a wrong route or missing location? Tap Feedback anytime to send a quick report.",
			"hint": "",
			"target": Callable(self, "_target_wf_feedback"),
			"advance_on_press": false,
		},
		{
			"mode": "wayfinder",
			"title": "Switch to GPS Campus Map",
			"body": "Tap Map to open the 2D GPS map for turn-by-turn walking routes and spoken voice directions.",
			"hint": "Tap the highlighted Map button to continue!",
			"target": Callable(self, "_target_wf_map"),
			"advance_on_press": true,
		},
		{
			"mode": "waynavi",
			"title": "Search & Voice Navigation",
			"body": "Search any building or room here to start a walking route with spoken directions. Voice guidance stays active even when you switch back to 360° View!",
			"hint": "",
			"target": Callable(self, "_target_wn_search"),
			"advance_on_press": false,
		},
		{
			"mode": "waynavi",
			"title": "GPS Re-Center",
			"body": "Tap Find Me on the map anytime to re-center on your real GPS location and sync 360° to the nearest spot. You're ready to explore!",
			"hint": "",
			"target": Callable(self, "_target_wn_locate"),
			"advance_on_press": false,
		},
	]


func _build_ui() -> void:
	_dim_top = _make_dimmer()
	_dim_bottom = _make_dimmer()
	_dim_left = _make_dimmer()
	_dim_right = _make_dimmer()

	_ring = Panel.new()
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_st := StyleBoxFlat.new()
	ring_st.bg_color = Color(0, 0, 0, 0)
	ring_st.border_color = C_RING
	ring_st.set_border_width_all(3)
	ring_st.set_corner_radius_all(18)
	ring_st.shadow_color = Color(C_RING.r, C_RING.g, C_RING.b, 0.45)
	ring_st.shadow_size = 10
	_ring.add_theme_stylebox_override("panel", ring_st)
	add_child(_ring)

	_card = PanelContainer.new()
	var card_st := StyleBoxFlat.new()
	card_st.bg_color = C_CARD_BG
	card_st.border_color = C_CARD_BORDER
	card_st.set_border_width_all(2)
	card_st.set_corner_radius_all(22)
	card_st.content_margin_left = 20
	card_st.content_margin_right = 20
	card_st.content_margin_top = 16
	card_st.content_margin_bottom = 18
	card_st.shadow_color = Color(0, 0, 0, 0.55)
	card_st.shadow_size = 22
	card_st.shadow_offset = Vector2(0, 8)
	_card.add_theme_stylebox_override("panel", card_st)
	add_child(_card)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	_card.add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)

	_step_label = Label.new()
	_step_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_step_label.add_theme_font_override("font", JAKARTA)
	_step_label.add_theme_font_size_override("font_size", 13)
	_step_label.add_theme_color_override("font_color", C_RING)
	header.add_child(_step_label)

	_skip_btn = Button.new()
	_skip_btn.text = "Skip"
	_skip_btn.focus_mode = Control.FOCUS_NONE
	_skip_btn.add_theme_font_override("font", JAKARTA)
	_skip_btn.add_theme_font_size_override("font_size", 14)
	_skip_btn.add_theme_color_override("font_color", C_MUTED)
	var skip_st := StyleBoxFlat.new()
	skip_st.bg_color = Color(1, 1, 1, 0.06)
	skip_st.set_corner_radius_all(999)
	skip_st.content_margin_left = 12
	skip_st.content_margin_right = 12
	skip_st.content_margin_top = 4
	skip_st.content_margin_bottom = 4
	_skip_btn.add_theme_stylebox_override("normal", skip_st)
	_skip_btn.add_theme_stylebox_override("hover", skip_st)
	_skip_btn.add_theme_stylebox_override("pressed", skip_st)
	_skip_btn.pressed.connect(_close_tutorial)
	header.add_child(_skip_btn)

	_title_label = Label.new()
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_font_override("font", JAKARTA)
	_title_label.add_theme_font_size_override("font_size", 21)
	_title_label.add_theme_color_override("font_color", C_TEXT)
	vbox.add_child(_title_label)

	_body_label = Label.new()
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.add_theme_font_override("font", JAKARTA)
	_body_label.add_theme_font_size_override("font_size", 15)
	_body_label.add_theme_color_override("font_color", Color("cbd5e1"))
	vbox.add_child(_body_label)

	_hint_label = Label.new()
	_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint_label.add_theme_font_override("font", JAKARTA)
	_hint_label.add_theme_font_size_override("font_size", 13)
	_hint_label.add_theme_color_override("font_color", Color("86efac"))
	vbox.add_child(_hint_label)

	var nav_row := HBoxContainer.new()
	nav_row.add_theme_constant_override("separation", 10)
	vbox.add_child(nav_row)

	_back_btn = Button.new()
	_back_btn.text = "Back"
	_back_btn.focus_mode = Control.FOCUS_NONE
	_back_btn.custom_minimum_size = Vector2(96, 46)
	_back_btn.add_theme_font_override("font", JAKARTA)
	_back_btn.add_theme_font_size_override("font_size", 15)
	_back_btn.add_theme_color_override("font_color", C_TEXT)
	var back_st := StyleBoxFlat.new()
	back_st.bg_color = Color(0.118, 0.161, 0.231, 1.0)
	back_st.border_color = C_CARD_BORDER
	back_st.set_border_width_all(1)
	back_st.set_corner_radius_all(14)
	_back_btn.add_theme_stylebox_override("normal", back_st)
	_back_btn.add_theme_stylebox_override("hover", back_st)
	_back_btn.add_theme_stylebox_override("pressed", back_st)
	_back_btn.pressed.connect(_on_back)
	nav_row.add_child(_back_btn)

	_next_btn = Button.new()
	_next_btn.focus_mode = Control.FOCUS_NONE
	_next_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_next_btn.custom_minimum_size = Vector2(0, 46)
	_next_btn.add_theme_font_override("font", JAKARTA)
	_next_btn.add_theme_font_size_override("font_size", 15)
	_next_btn.add_theme_color_override("font_color", C_TEXT)
	var next_st := StyleBoxFlat.new()
	next_st.bg_color = C_ACCENT_DARK
	next_st.border_color = C_ACCENT
	next_st.set_border_width_all(1)
	next_st.set_corner_radius_all(14)
	_next_btn.add_theme_stylebox_override("normal", next_st)
	_next_btn.add_theme_stylebox_override("hover", next_st)
	_next_btn.add_theme_stylebox_override("pressed", next_st)
	_next_btn.pressed.connect(_on_next)
	nav_row.add_child(_next_btn)

	UIMotion.add_press_feedback([_skip_btn, _back_btn, _next_btn])


func _make_dimmer() -> ColorRect:
	var r := ColorRect.new()
	r.color = C_DIM
	r.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(r)
	return r


func _process(delta: float) -> void:
	_pulse_t += delta * 4.0
	var s: Dictionary = _steps[_index]
	var target := _resolve_target(s)
	_layout_spotlight(target)
	if _ring.visible:
		var a := 0.65 + 0.35 * sin(_pulse_t)
		_ring.modulate.a = a


func _apply_step() -> void:
	_unbind_target_button()
	var s: Dictionary = _steps[_index]
	var want_mode := str(s.get("mode", "wayfinder"))
	if is_instance_valid(_host) and _host.has_method("set_mode"):
		if str(_host.get("_active_mode")) != want_mode:
			_host.set_mode(want_mode, false)

	_step_label.text = "GUIDE %d OF %d" % [_index + 1, _steps.size()]
	_title_label.text = str(s["title"])
	_body_label.text = str(s["body"])
	var hint := str(s.get("hint", ""))
	_hint_label.text = hint
	_hint_label.visible = hint != ""
	_back_btn.visible = (_index > 0)
	_next_btn.text = "Finish" if _index == _steps.size() - 1 else "Next"

	var target := _resolve_target(s)
	if bool(s.get("advance_on_press", false)) and target is BaseButton:
		_bound_btn = target as BaseButton
		_bound_callable = func() -> void:
			call_deferred("_on_target_interacted", _index)
		if not _bound_btn.pressed.is_connected(_bound_callable):
			_bound_btn.pressed.connect(_bound_callable)

	_layout_spotlight(target)


func _on_target_interacted(step_idx: int) -> void:
	if step_idx != _index:
		return
	if _index < _steps.size() - 1:
		_index += 1
		_apply_step()
	else:
		_close_tutorial()


func _unbind_target_button() -> void:
	if is_instance_valid(_bound_btn) and _bound_callable.is_valid():
		if _bound_btn.pressed.is_connected(_bound_callable):
			_bound_btn.pressed.disconnect(_bound_callable)
	_bound_btn = null


func _resolve_target(s: Dictionary) -> Control:
	var fn: Callable = s.get("target", Callable())
	if fn.is_valid():
		var res = fn.call()
		if res is Control and is_instance_valid(res) and res.is_visible_in_tree():
			return res
	return null


func _layout_spotlight(target: Control) -> void:
	var vp_size := get_viewport().get_visible_rect().size
	var card_w := clampf(vp_size.x - 36.0, 290.0, 440.0)
	_card.custom_minimum_size.x = card_w
	_card.size.x = card_w
	var card_h := _card.get_combined_minimum_size().y
	_card.size.y = card_h

	if target == null:
		# Free 360° interaction step: no dimmer blocking drag/zoom, place card near bottom.
		for d in [_dim_top, _dim_bottom, _dim_left, _dim_right]:
			d.visible = false
		_ring.visible = false
		_card.position = Vector2((vp_size.x - card_w) * 0.5, vp_size.y - card_h - 110.0)
		return

	var pad := 8.0
	var rect := target.get_global_rect().grow(pad)
	rect.position.x = maxf(rect.position.x, 0.0)
	rect.position.y = maxf(rect.position.y, 0.0)
	rect.end.x = minf(rect.end.x, vp_size.x)
	rect.end.y = minf(rect.end.y, vp_size.y)

	for d in [_dim_top, _dim_bottom, _dim_left, _dim_right]:
		d.visible = true

	_dim_top.position = Vector2.ZERO
	_dim_top.size = Vector2(vp_size.x, rect.position.y)

	_dim_bottom.position = Vector2(0.0, rect.end.y)
	_dim_bottom.size = Vector2(vp_size.x, maxf(vp_size.y - rect.end.y, 0.0))

	_dim_left.position = Vector2(0.0, rect.position.y)
	_dim_left.size = Vector2(rect.position.x, rect.size.y)

	_dim_right.position = Vector2(rect.end.x, rect.position.y)
	_dim_right.size = Vector2(maxf(vp_size.x - rect.end.x, 0.0), rect.size.y)

	_ring.visible = true
	_ring.position = rect.position
	_ring.size = rect.size

	# Place card below spotlight if target is in top half, otherwise above it.
	var cx := clampf(rect.get_center().x - card_w * 0.5, 18.0, vp_size.x - card_w - 18.0)
	var cy := rect.end.y + 16.0
	if rect.get_center().y > vp_size.y * 0.5 or cy + card_h > vp_size.y - 20.0:
		cy = rect.position.y - card_h - 16.0
	cy = clampf(cy, 18.0, vp_size.y - card_h - 18.0)
	_card.position = Vector2(cx, cy)


func _on_back() -> void:
	Global.play_click()
	if _index > 0:
		_index -= 1
		_apply_step()


func _on_next() -> void:
	Global.play_click()
	if _index < _steps.size() - 1:
		_index += 1
		_apply_step()
	else:
		_close_tutorial()


func _close_tutorial() -> void:
	Global.play_click()
	_unbind_target_button()
	Global.has_seen_intro = true
	Global.save_settings()
	finished.emit()
	queue_free()


# --- TARGET RESOLVERS ---

func _target_none() -> Control:
	return null


func _target_mini_map() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("wayfinder")):
		return _host.wayfinder.get_node_or_null("UI/HUD/MiniMap") as Control
	return null


func _target_wf_find_me() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("wayfinder")):
		return _host.wayfinder.get_node_or_null("UI/HUD/FindMeButton") as Control
	return null


func _target_wf_search() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("wayfinder")):
		return _host.wayfinder.get_node_or_null("UI/HUD/TopBar/HBoxContainer/SearchButton") as Control
	return null


func _target_wf_feedback() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("wayfinder")):
		return _host.wayfinder.get_node_or_null("UI/HUD/TopBar/HBoxContainer/FeedbackButton") as Control
	return null


func _target_wf_map() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("wayfinder")):
		return _host.wayfinder.get_node_or_null("UI/HUD/TopBar/HBoxContainer/MapButton") as Control
	return null


func _target_wn_search() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("waynavi")):
		var s = _host.waynavi.get("_search")
		if s is Control and s.get_parent() is Control:
			return s.get_parent() as Control
	return null


func _target_wn_locate() -> Control:
	if is_instance_valid(_host) and is_instance_valid(_host.get("waynavi")):
		var wn: Control = _host.waynavi
		return _find_button_by_tooltip(wn, "Show where I am")
	return null


func _find_button_by_tooltip(root: Node, tip: String) -> Control:
	if root is Button and (root as Button).tooltip_text == tip:
		return root as Control
	for c in root.get_children():
		var hit := _find_button_by_tooltip(c, tip)
		if hit != null:
			return hit
	return null
