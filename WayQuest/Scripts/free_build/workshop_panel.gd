# Scripts/free_build/workshop_panel.gd
# Free Build "Workshop": a small always-available HUD button that opens a panel with
#   - how to play (controls for keyboard or touch),
#   - one-tap travel to each station (workstation, tool desk, router/UPS, server switch),
#   - quick actions (make the PC dusty again, restart Free Build).
# It only talks to its host through a few methods, so it works in any Free Build scene.
extends Control
class_name FreeBuildWorkshop

var host: Node3D
var _panel: PanelContainer
var _open_btn: Button
var _controls_label: RichTextLabel
var _spawn_xform: Transform3D = Transform3D.IDENTITY
var _confirm_restart: bool = false

# name -> [icon, label, node to look at, offset from that node to stand at (x, z)]
const STATIONS := [
	["🖥", "Workstation", "AssemblyArea", Vector2(3.8, 3.2)],
	["🧹", "Cleaning tools", "Cleaning_Spray", Vector2(2.4, 1.8)],
	["🗄", "Parts cabinet", "PartsCabinet", Vector2(-6.5, 0.0)],
	["🌐", "Router & UPS", "UPS_Main", Vector2(0.0, 3.4)],
	["🗄", "Server switch", "SERVER_SWITCH", Vector2(-3.2, -3.0)],
]


## Key bindings of the Free Build extras (added to the InputMap the first time they are needed).
const KEYS := {
	&"toggle_workshop": KEY_T,
	&"toggle_cursor": KEY_TAB,
	&"toggle_parts": KEY_P,
	&"skip_job": KEY_X,
}


## Gamepad buttons for the same actions (and the tool pair, which also takes the mouse wheel).
const PADS := {
	&"toggle_workshop": JOY_BUTTON_BACK,
	&"toggle_parts": JOY_BUTTON_DPAD_UP,
	&"tool_prev": JOY_BUTTON_DPAD_LEFT,
	&"tool_next": JOY_BUTTON_DPAD_RIGHT,
}


static func ensure_actions() -> void:
	for action in KEYS:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		var ev := InputEventKey.new()
		ev.physical_keycode = KEYS[action]
		InputMap.action_add_event(action, ev)
	for action in [&"tool_prev", &"tool_next"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			var wheel := InputEventMouseButton.new()
			wheel.button_index = MOUSE_BUTTON_WHEEL_UP if action == &"tool_prev" else MOUSE_BUTTON_WHEEL_DOWN
			InputMap.action_add_event(action, wheel)
	for action in PADS:
		var has_pad := false
		for e in InputMap.action_get_events(action):
			if e is InputEventJoypadButton:
				has_pad = true
		if not has_pad:
			var pad := InputEventJoypadButton.new()
			pad.button_index = PADS[action]
			InputMap.action_add_event(action, pad)


## "[Tab]" style hint for the first key of an action, or "" on touch devices.
static func key_hint(action: StringName) -> String:
	if Global.is_mobile or not InputMap.has_action(action):
		return ""
	for ev in InputMap.action_get_events(action):
		if ev is InputEventKey:
			return "[%s]" % OS.get_keycode_string((ev as InputEventKey).get_physical_keycode_with_modifiers())
	return ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_workshop") and not event.is_echo():
		toggle()
		get_viewport().set_input_as_handled()


func setup(host_node: Node3D) -> void:
	ensure_actions()
	host = host_node
	var body: Node3D = host.get("player_body")
	if body:
		_spawn_xform = body.global_transform
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_to_group(&"free_build_sheet")
	_build()


func _build() -> void:
	_open_btn = Button.new()
	_open_btn.text = _open_label()
	_open_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(_open_btn, &"secondary", 14)
	_open_btn.anchor_left = 0.0
	_open_btn.anchor_top = 0.0
	_open_btn.offset_left = 14
	_open_btn.offset_top = 14
	_open_btn.offset_right = 190
	_open_btn.offset_bottom = 14 + UITheme.MIN_TOUCH
	_open_btn.pressed.connect(toggle)
	add_child(_open_btn)

	_panel = PanelContainer.new()
	_panel.visible = false
	_panel.add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG, Color(0.0, 0.85, 1.0, 0.5), 14))
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.offset_left = 14
	_panel.offset_top = 14 + UITheme.MIN_TOUCH + 8
	_panel.custom_minimum_size = Vector2(330, 0)
	add_child(_panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)

	v.add_child(UITheme.label("Free Build Workshop", 17, UITheme.ACCENT))
	v.add_child(UITheme.label("Everything in this room is yours to use.", 12, UITheme.MUTED))

	v.add_child(UITheme.label("Go to", 13, UITheme.TEXT))
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	v.add_child(grid)
	for st in STATIONS:
		if st[2] == "Cleaning_Spray" and not Global.is_random_quest:
			continue      # the tools are in the parts cabinet here
		var b := Button.new()
		b.text = "%s  %s" % [st[0], st[1]]
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.focus_mode = Control.FOCUS_NONE
		UITheme.button(b, &"secondary", 13)
		b.pressed.connect(_travel.bind(st))
		grid.add_child(b)

	v.add_child(UITheme.label("Actions", 13, UITheme.TEXT))
	var dust := Button.new()
	dust.text = "🧽  Make the PC dusty again"
	dust.focus_mode = Control.FOCUS_NONE
	UITheme.button(dust, &"secondary", 13)
	dust.pressed.connect(func():
		Global.play_click()
		if host.has_method("_free_redust"):
			host.call("_free_redust"))
	v.add_child(dust)
	if not Global.is_random_quest:
		var reset := Button.new()
		reset.name = "ResetPcs"
		reset.text = "🔧  Reset PCs (parts back in, cables out, power off)"
		reset.focus_mode = Control.FOCUS_NONE
		UITheme.button(reset, &"secondary", 13)
		reset.pressed.connect(func():
			if host.get("_free_inventory"):
				host._free_inventory.reset_pcs())
		v.add_child(reset)
	var restart := Button.new()
	restart.text = "↺  Restart Free Build"
	restart.focus_mode = Control.FOCUS_NONE
	UITheme.button(restart, &"danger", 13)
	restart.pressed.connect(_on_restart.bind(restart))
	v.add_child(restart)

	v.add_child(UITheme.label("How to play", 13, UITheme.TEXT))
	_controls_label = RichTextLabel.new()
	_controls_label.bbcode_enabled = true
	_controls_label.fit_content = true
	_controls_label.scroll_active = false
	_controls_label.custom_minimum_size.x = 300
	_controls_label.add_theme_font_size_override("normal_font_size", 12)
	_controls_label.add_theme_font_size_override("bold_font_size", 12)
	_controls_label.add_theme_color_override("default_color", UITheme.MUTED)
	_controls_label.text = _controls_text()
	v.add_child(_controls_label)
	if Global.mobile_ui:
		_phone_sheet(v)


var _sheet: CanvasLayer = null
var _dim: ColorRect = null


## Phones (MobileUI): the Workshop opens as a centred two-column sheet above the touch controls (the
## small panel at the top-left ran down over the joystick), with a dimmed background that closes it.
func _phone_sheet(v: VBoxContainer) -> void:
	_sheet = CanvasLayer.new()
	_sheet.layer = 97
	add_child(_sheet)
	_dim = ColorRect.new()
	_dim.color = PhoneStyle.DIM
	_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dim.visible = false
	_dim.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed and _panel.visible:
			toggle())
	_sheet.add_child(_dim)
	_panel.reparent(_sheet, false)
	_panel.add_theme_stylebox_override("panel", PhoneStyle.card(20))
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.offset_left = 0
	_panel.offset_top = 0
	_panel.offset_right = 0
	_panel.offset_bottom = 0
	_panel.custom_minimum_size = Vector2(860, 0)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	v.add_theme_constant_override("separation", 12)
	var kids := v.get_children()
	# [title, subtitle, "Go to", grid, "Actions", buttons..., "How to play", controls]
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	v.move_child(head, 0)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(titles)
	kids[0].reparent(titles, false)
	kids[1].reparent(titles, false)
	(kids[0] as Label).add_theme_font_override("font", PhoneStyle.font(800))
	(kids[0] as Label).add_theme_font_size_override("font_size", 24)
	(kids[0] as Label).add_theme_color_override("font_color", PhoneStyle.TEXT)
	(kids[1] as Label).add_theme_font_size_override("font_size", 14)
	var shut := Button.new()
	shut.text = "✕"
	shut.focus_mode = Control.FOCUS_NONE
	PhoneStyle.button(shut, &"default", 20)
	shut.custom_minimum_size = Vector2(52, 52)
	shut.pressed.connect(toggle)
	head.add_child(shut)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	v.add_child(cols)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	for i in range(2, kids.size()):
		var k: Node = kids[i]
		k.reparent(left if i <= 3 else right, false)
		if k is Label:
			(k as Label).add_theme_font_override("font", PhoneStyle.font(700))
			(k as Label).add_theme_font_size_override("font_size", 14)
			(k as Label).add_theme_color_override("font_color", PhoneStyle.ACCENT)
			(k as Label).text = String((k as Label).text).to_upper()
		elif k is Button:
			PhoneStyle.button(k, &"danger" if "Restart" in (k as Button).text else &"default", 16)
			(k as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT
	for b in left.find_children("*", "Button", true, false):
		PhoneStyle.button(b, &"default", 16)
		(b as Button).custom_minimum_size.y = 56
	_controls_label.custom_minimum_size.x = 0
	_controls_label.add_theme_font_size_override("normal_font_size", 15)
	_controls_label.add_theme_font_size_override("bold_font_size", 15)


## Only one Free Build panel at a time (see FreeActivities.close_sheet).
func close_sheet(except: Node = null) -> void:
	if except != self and _panel and _panel.visible:
		_panel.visible = false
		_open_btn.text = _open_label()


func _process(_delta: float) -> void:
	if host == null or _open_btn == null:
		return
	var seated: bool = host.get("is_assembly_mode") == true
	_open_btn.visible = not seated
	if seated and _panel.visible:
		_panel.visible = false
	if _dim:
		_dim.visible = _panel.visible
		_sheet.visible = is_visible_in_tree()


## The other Free Build HUD buttons hide while this panel is open (they sat over its title on PC).
func is_open() -> bool:
	return _panel != null and _panel.visible


func toggle() -> void:
	Global.play_click()
	if not _panel.visible:
		get_tree().call_group(&"free_build_sheet", &"close_sheet", self)
	_panel.visible = not _panel.visible
	_open_btn.text = "✕  Close" if _panel.visible else _open_label()
	if _panel.visible:
		_controls_label.text = _controls_text()


func _open_label() -> String:
	var hint := key_hint(&"toggle_workshop")
	return "🛠  Workshop  %s" % hint if hint != "" else "🛠  Workshop"


func _controls_text() -> String:
	var touch: bool = Global.is_mobile or bool(host.get("force_touch_controls"))
	if touch and not Global.is_random_quest:
		return "[b]Left stick[/b] move   [b]Drag right side[/b] look\n[b]Interact[/b] button: open the cabinet, take out or fit a part, press\n[b]Use[/b] button: clean with the tool in your hand\nTake a part from the parts cabinet, aim at its place in the PC and press Interact."
	if touch:
		return "[b]Left stick[/b] move   [b]Drag right side[/b] look\n[b]Interact[/b] button: sit, pick up, press\n[b]Use[/b] button: clean with the tool in your hand\nSit at the chair to build the PC; drag parts from the list."
	if not Global.is_random_quest:
		return "[b]WASD[/b] move  [b]Mouse[/b] look  [b]Space[/b] jump  [b]Shift[/b] sprint\n[b]E[/b] interact (open the cabinet, take out or fit a part, press buttons)\n[b]I[/b] inventory   [b]Q[/b] put the item away\n[b]F[/b] or [b]left click[/b] use the tool\n[b]T[/b] this Workshop   [b]Tab[/b] show / hide the cursor\nTake a part from the parts cabinet, aim at its place in the PC and press E."
	return "[b]WASD[/b] move  [b]Mouse[/b] look  [b]Space[/b] jump  [b]Shift[/b] sprint\n[b]E[/b] interact (sit, pick up, press buttons)\n[b]1-4[/b] choose a cleaning tool, [b]Q[/b] put it away\n[b]F[/b] or [b]left click[/b] use the tool\n[b]T[/b] this Workshop   [b]P[/b] parts drawer   [b]Tab[/b] show / hide the cursor\nSit at the chair to build the PC; pick parts from the list."


func _on_restart(btn: Button) -> void:
	Global.play_click()
	if not _confirm_restart:
		_confirm_restart = true
		btn.text = "Tap again to restart"
		get_tree().create_timer(3.0).timeout.connect(func():
			_confirm_restart = false
			if is_instance_valid(btn):
				btn.text = "↺  Restart Free Build")
		return
	Global.is_free_build = true
	get_tree().reload_current_scene()


## Moves the player in front of a station, looking at it, on a spot that is not inside geometry.
func _travel(st: Array) -> void:
	Global.play_click()
	var body: CharacterBody3D = host.get("player_body")
	var cam: Camera3D = host.get("player_camera")
	if body == null:
		return
	var target: Node3D = host.find_child(st[2], true, false) as Node3D
	var stand: Vector3
	var look_at_point: Vector3
	if st[2] == "AssemblyArea" and stand_at_chair(host):
		_panel.visible = false               # next to the chair, so Interact sits down right away
		_open_btn.text = _open_label()
		return
	if st[2] == "AssemblyArea" and _spawn_xform != Transform3D.IDENTITY:
		stand = _spawn_xform.origin          # the spawn point already faces the workstation
		look_at_point = target.global_position if target else stand + Vector3.FORWARD
	elif target:
		look_at_point = target.global_position
		stand = look_at_point + Vector3((st[3] as Vector2).x, 0.0, (st[3] as Vector2).y)
	else:
		return
	stand.y = body.global_position.y      # same floor height the player is standing on now
	stand = _free_spot_near(body, stand)
	body.global_position = stand
	body.velocity = Vector3.ZERO
	var d := look_at_point - stand
	body.rotation.y = atan2(-d.x, -d.z)
	if cam:
		cam.rotation.x = clampf(atan2(look_at_point.y - (stand.y + cam.position.y), Vector2(d.x, d.z).length()), -0.6, 0.4)
	_panel.visible = false
	_open_btn.text = _open_label()


## Puts the player next to the workstation chair (in reach to sit), facing the workstation.
## Returns false when the scene has no chair.
static func stand_at_chair(host_node: Node) -> bool:
	var chair: Node3D = host_node.get("chair_area") as Node3D
	var body: CharacterBody3D = host_node.get("player_body") as CharacterBody3D
	if chair == null or body == null:
		return false
	var wanted := Vector3(chair.global_position.x, body.global_position.y, chair.global_position.z)
	var stand := free_spot_near(body, wanted)
	body.global_position = stand
	body.velocity = Vector3.ZERO
	var area: Node3D = host_node.get_node_or_null("AssemblyArea") as Node3D
	if area:
		var d := area.global_position - stand
		body.rotation.y = atan2(-d.x, -d.z)
	return true


func _free_spot_near(body: CharacterBody3D, wanted: Vector3) -> Vector3:
	return free_spot_near(body, wanted)


## Spiral outwards from `wanted` until the player's collision shape fits there.
static func free_spot_near(body: CharacterBody3D, wanted: Vector3) -> Vector3:
	var xf := body.global_transform
	for ring in 8:
		var steps := 1 if ring == 0 else 8
		for i in steps:
			var ang := TAU * float(i) / float(steps)
			var p := wanted + Vector3(cos(ang), 0.0, sin(ang)) * (0.5 * ring)
			xf.origin = p
			if not body.test_move(xf, Vector3.ZERO):
				return p
	return wanted
