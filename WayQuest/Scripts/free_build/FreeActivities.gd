# Scripts/free_build/FreeActivities.gd
# Free Build only: the Activity List. It calls out any COC mission as practice: the real mission runs,
# with no progress saved. The Exit Activity button lives on the tree root, so it stays through the
# mission's scene changes, and every way out of the mission comes back to Free Build (LoadingScreen).
class_name FreeActivities
extends CanvasLayer

const GROUPS := [
	["COC 1  Computer Hardware", [[11, "1.1 Disassemble & Assemble"], [12, "1.2 OS Setup"], [13, "1.3 BIOS Settings"], [14, "1.4 Install OS"], [15, "1.5 Utilities & Drivers"], [16, "1.6 Testing & Turnover"]]],
	["COC 2  Networks", [[21, "2.1 Network Cable"], [22, "2.2 Router GUI"], [23, "2.3 Wireless Security"], [24, "2.4 Connectivity Test"], [25, "2.5 Repeater & Report"]]],
	["COC 3  Servers", [[31, "3.1 Static IP"], [32, "3.2 Domain Controller"], [33, "3.3 Domain User"], [34, "3.4 DHCP Scope"], [35, "3.5 Join the Domain"], [36, "3.6 DNS & Web Server"], [37, "3.7 File Server"], [38, "3.8 Printer Server"], [39, "3.9 Policies & Report"]]],
	["COC 4  Maintenance", [[41, "4.1 Restore Point"], [42, "4.2 System Image"], [43, "4.3 Software Upkeep"], [44, "4.4 Hardware Cleaning"], [45, "4.5 Network Troubleshooting"], [46, "4.6 System Recovery"], [47, "4.7 Maintenance Plan"], [48, "4.8 Fault Diagnosis"], [49, "4.9 Final Inspection & 5S"]]],
]
const SERVER_ROOM := [31, 32, 33, 34, 35, 36, 37, 38, 39, 41, 42, 43, 47]
const MISSION_SCENE := "res://scenes/COC_1/COC_Base.tscn"     # COC 1, 2 and 4 run here; Free Build has its own room

var _root: Control = null
var _window: PanelContainer = null
var _mouse_before := Input.MOUSE_MODE_CAPTURED
var _host: Node = null


func setup(h: Node) -> void:
	_host = h
	name = "FreeActivities"
	add_to_group(&"free_build_sheet")
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var b := Button.new()
	b.name = "ActivitiesButton"
	b.text = "📋"
	b.tooltip_text = "Activity List [L]"
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(15, 142)
	b.custom_minimum_size = Vector2(56, 56)
	UITheme.button(b, &"secondary", 20)
	b.pressed.connect(toggle)
	_root.add_child(b)


func _process(_delta: float) -> void:
	var ws := _host.get_node_or_null("UI/FreeBuildWorkshop")
	(_root.get_node("ActivitiesButton") as Control).visible = _window == null and not _host._any_monitor_open() and not (ws and ws.is_open()) and not _host.is_crimping_mode
	_process_layer()


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_L and not _host._any_monitor_open() and (_window or not get_tree().paused):
		toggle()      # not over the pause menu or the inventory
		get_viewport().set_input_as_handled()
	elif event.keycode == KEY_ESCAPE and _window:
		toggle()
		get_viewport().set_input_as_handled()


## The Free Build panels (Workshop, Activity List, Inventory / Parts Cabinet, Parts drawer) open one
## at a time: opening one closes the others (group "free_build_sheet").
func close_sheet(except: Node = null) -> void:
	if except != self and _window:
		_window.queue_free()
		_window = null
		get_tree().paused = false
		Global.set_mouse_mode(_mouse_before)


func toggle() -> void:
	Global.play_click()
	if _window:
		_window.queue_free()
		_window = null
		get_tree().paused = false
		Global.set_mouse_mode(_mouse_before)
		return
	get_tree().call_group(&"free_build_sheet", &"close_sheet", self)
	_mouse_before = Input.get_mouse_mode()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	_build_window()


var _group_tab := 0


## Phones (MobileUI): the list as a full-screen sheet: one tab per COC and a 3-column grid of big
## buttons, instead of four tiny columns shrunk to fit the screen.
func _build_phone_window() -> void:
	_window = PanelContainer.new()
	_window.name = "ActivityList"
	_window.add_theme_stylebox_override("panel", PhoneStyle.card(18))
	_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_window.offset_left = 20
	_window.offset_right = -20
	_window.offset_top = 14
	_window.offset_bottom = -14
	_root.add_child(_window)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	_window.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	v.add_child(head)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title_box)
	title_box.add_child(PhoneStyle.heading("Activity List", 24))
	title_box.add_child(PhoneStyle.label("Practice any activity. Nothing here counts toward your progress.", 14, PhoneStyle.MUTED))
	var shut := Button.new()
	shut.name = "CloseActivities"
	shut.text = "✕"
	shut.focus_mode = Control.FOCUS_NONE
	PhoneStyle.button(shut, &"default", 20)
	shut.custom_minimum_size = Vector2(52, 52)
	shut.pressed.connect(toggle)
	head.add_child(shut)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	v.add_child(tabs)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(scroll)
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(grid)
	var tab_buttons: Array[Button] = []
	var fill := func(gi: int):
		_group_tab = gi
		for c in grid.get_children():
			c.queue_free()
		for entry in GROUPS[gi][1]:
			var b := Button.new()
			b.name = "Activity%d" % entry[0]
			b.text = entry[1]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.focus_mode = Control.FOCUS_NONE
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			PhoneStyle.button(b, &"default", 16)
			b.custom_minimum_size.y = 60
			b.pressed.connect(ask_guide.bind(entry[0], entry[1]))
			grid.add_child(b)
		for ti in tab_buttons.size():
			PhoneStyle.tab(tab_buttons[ti], ti == gi, 16)
	var short_names := ["COC 1 · Hardware", "COC 2 · Networks", "COC 3 · Servers", "COC 4 · Maintenance"]
	for gi in GROUPS.size():
		var t := Button.new()
		t.text = short_names[gi] if gi < short_names.size() else String(GROUPS[gi][0])
		t.focus_mode = Control.FOCUS_NONE
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.clip_text = true
		t.pressed.connect(func():
			Global.play_click()
			fill.call(gi))
		tabs.add_child(t)
		tab_buttons.append(t)
	fill.call(_group_tab)


func _process_layer() -> void:
	# Phones: an open sheet sits above the other Free Build buttons (they share layer 96).
	layer = 98 if (Global.mobile_ui and _window) else 96


func _build_window() -> void:
	if Global.mobile_ui:
		_build_phone_window()
		return
	_window = PanelContainer.new()
	_window.name = "ActivityList"
	_window.add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG, Color(0.0, 0.85, 1.0, 0.5), 14))
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_root.add_child(_window)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_window.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UITheme.label("Activity List", 18, UITheme.ACCENT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var shut := Button.new()
	shut.name = "CloseActivities"
	shut.text = " ✕ "
	shut.focus_mode = Control.FOCUS_NONE
	UITheme.button(shut, &"secondary", 13)
	shut.pressed.connect(toggle)
	head.add_child(shut)
	v.add_child(UITheme.label("Practice any activity. Nothing here counts toward your progress.", 12, UITheme.MUTED))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 10)
	v.add_child(columns)
	for group in GROUPS:
		var column := VBoxContainer.new()
		column.custom_minimum_size.x = 210
		column.add_theme_constant_override("separation", 4)
		columns.add_child(column)
		column.add_child(UITheme.label(group[0], 13))
		for entry in group[1]:
			var b := Button.new()
			b.name = "Activity%d" % entry[0]
			b.text = entry[1]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.clip_text = true
			b.focus_mode = Control.FOCUS_NONE
			UITheme.button(b, &"secondary", 12)
			b.pressed.connect(ask_guide.bind(entry[0], entry[1]))
			column.add_child(b)
	_fit_window()


func _fit_window() -> void:
	_window.reset_size()
	var fit := minf(1.0, minf(_root.size.x * 0.96 / _window.size.x, _root.size.y * 0.94 / _window.size.y))
	_window.scale = Vector2.ONE * fit
	_window.position = (_root.size - _window.size * fit) * 0.5


## Before an activity starts: with the guide (its Task Progress panel) or without.
func ask_guide(quest: int, title: String) -> void:
	Global.play_click()
	for c in _window.get_children():
		_window.remove_child(c)      # out now, so the window shrinks to the question
		c.queue_free()
	_window.scale = Vector2.ONE
	if not Global.mobile_ui:
		_window.size = Vector2.ZERO     # (phones keep the full-screen sheet)
	var v := VBoxContainer.new()
	v.name = "GuideChoice"
	v.add_theme_constant_override("separation", 10)
	v.custom_minimum_size.x = 420
	_window.add_child(v)
	v.add_child(UITheme.label(title, 18, UITheme.ACCENT))
	var ask := UITheme.label("Do you still need the guide? With the guide, the Task Progress panel shows every step of this activity.", 13, UITheme.TEXT)
	ask.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ask.custom_minimum_size.x = 420
	v.add_child(ask)
	for spec in [["GuideOn", "✔  Yes, show the Task Progress", &"primary", true], ["GuideOff", "✕  No, I don't need the guide", &"secondary", false]]:
		var b := Button.new()
		b.name = spec[0]
		b.text = spec[1]
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size.y = 48
		UITheme.button(b, spec[2], 14)
		b.pressed.connect(start.bind(quest, spec[3]))
		v.add_child(b)
	var back := Button.new()
	back.name = "GuideBack"
	back.text = "←  Back to the list"
	back.focus_mode = Control.FOCUS_NONE
	UITheme.button(back, &"ghost", 13)
	back.pressed.connect(func():
		Global.play_click()
		_window.queue_free()
		_build_window())
	v.add_child(back)
	if Global.mobile_ui:
		# Phones: the question centred in the full-screen sheet, at phone sizes.
		v.custom_minimum_size.x = 560
		v.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		ask.custom_minimum_size.x = 560
		for c in v.get_children():
			if c is Label:
				c.add_theme_font_size_override("font_size", 22 if c.get_index() == 0 else 16)
			elif c is Button:
				var kind: StringName = &"primary" if c.name == "GuideOn" else (&"ghost" if c.name == "GuideBack" else &"default")
				PhoneStyle.button(c, kind, 17)
				c.custom_minimum_size.y = 58
		return
	_fit_window.call_deferred()


## The same start as the mission list in selectmodes, with practice on.
func start(quest: int, guide: bool = true) -> void:
	Global.play_click()
	if _host._free_inventory:
		_host._free_inventory.remember_pcs()      # before reset_mode_states turns the power off
	get_tree().paused = false
	Global.reset_mode_states()
	Global.approached_quest_model = false
	Global.active_simulator_quest = quest
	Global.show_quest_intro = true
	Global.is_pc_quest_mode = true
	Global.practice_mode = true
	Global.practice_guide = guide
	_add_exit_bar()
	LoadingScreen.go("res://scenes/ServerScene.tscn" if quest in SERVER_ROOM else MISSION_SCENE)


func _add_exit_bar() -> void:
	var layer_node := CanvasLayer.new()
	layer_node.name = "PracticeBar"
	layer_node.layer = 120
	layer_node.process_mode = Node.PROCESS_MODE_ALWAYS
	var b := Button.new()
	b.name = "ExitActivity"
	b.text = " ✕  Exit Activity "
	b.focus_mode = Control.FOCUS_NONE
	b.position = Vector2(15, 15)
	UITheme.button(b, &"secondary", 13)
	b.pressed.connect(back_to_free_build.bind(get_tree()))
	layer_node.add_child(b)
	layer_node.add_child(load("res://Scripts/free_build/PracticeGuide.gd").new())     # hides Task Progress when no guide
	get_tree().root.add_child(layer_node)


## Also what the mission's own way out does while practising (LoadingScreen.go).
static func back_to_free_build(tree: SceneTree) -> void:
	var bar := tree.root.get_node_or_null("PracticeBar")
	if bar:
		bar.queue_free()
	tree.paused = false
	Global.reset_mode_states()
	Global.practice_mode = false
	Global.practice_guide = true
	Global.practice_returning = true
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.is_free_build = true
	LoadingScreen.go(Global.FREE_BUILD_SCENE)
