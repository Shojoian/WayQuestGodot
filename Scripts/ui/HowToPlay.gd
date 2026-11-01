# Scripts/ui/HowToPlay.gd
# "How to Play": every control for the computer (keyboard and mouse), phones and tablets (touch) and
# the gamepad, plus a few tips. Opened from the main menu button.
#   HowToPlay.open(self)
extends CanvasLayer
class_name HowToPlay

const PAGES := {
	"computer": {
		"tab": "💻  Computer",
		"sections": [
			["MOVING", [
				["W A S D  /  Arrows", "Walk"],
				["Mouse", "Look around"],
				["Space", "Jump"],
				["Shift (hold)", "Sprint"],
			]],
			["DOING THINGS", [
				["E", "Interact: sit down, pick up, press buttons, plug cables, talk to people, stand up"],
				["F  /  Left click", "Use the tool in your hand (cleaning, 5S)"],
				["1 2 3 4  /  Mouse wheel", "Choose a cleaning tool (the wheel only visits tools you have picked up)"],
				["Q", "Put the tool away"],
				["I", "Open the inventory (quests and server rooms)"],
				["Mouse (seated)", "Drag a part to its place. E installs it or stands you up"],
			]],
			["SCREEN", [
				["Tab", "Show or hide the mouse cursor, so you can click the on-screen buttons"],
				["Esc", "Pause menu: settings, profile, back to the main menu"],
				["Enter / Space / E", "Start a mission after reading its briefing"],
			]],
			["FREE BUILD", [
				["T", "Workshop: travel to a station or restart"],
				["P", "Parts drawer. Take one part at a time"],
				["X", "Skip the current Random Quest job"],
			]],
		],
	},
	"touch": {
		"tab": "📱  Phone / Tablet",
		"sections": [
			["MOVING", [
				["Left stick", "Walk. Push further to go faster"],
				["Drag on the right side", "Look around"],
				["JUMP button", "Jump"],
				["SPRINT button", "Tap to start or stop sprinting"],
			]],
			["DOING THINGS", [
				["INTERACT button", "Sit down, pick up, press buttons, plug cables, talk to people. The icon changes with what you are looking at"],
				["USE button", "Use the tool in your hand"],
				["Tool slots", "Tap a slot to hold that tool. Tap it again to put it away"],
				["STAND UP / PLACE", "Appear while you are seated at the PC: stand up, or place the part in your hand"],
				["Backpack button", "Open the inventory"],
			]],
			["SCREEN", [
				["Pause button (top right)", "Pause menu: settings, profile, back to the main menu"],
				["START MISSION", "Tap it to begin after reading the briefing"],
				["Quiz Bank badge", "Tap it when a quiz is waiting"],
			]],
			["FREE BUILD", [
				["Workshop button (top left)", "Travel to a station or restart"],
				["Parts tab (left edge)", "Open the parts drawer. Take one part at a time"],
				["Skip job", "Skip the current Random Quest job"],
			]],
		],
	},
	"gamepad": {
		"tab": "🎮  Gamepad",
		"sections": [
			["MOVING", [
				["Left stick", "Walk"],
				["Right stick", "Look around"],
				["A", "Jump"],
				["Left stick click", "Sprint"],
			]],
			["DOING THINGS", [
				["X", "Interact"],
				["Right shoulder (RB)", "Use the tool in your hand"],
				["D-pad left / right", "Previous / next cleaning tool"],
				["B", "Back, close a menu"],
			]],
			["FREE BUILD", [
				["Back / Select", "Workshop"],
				["D-pad up", "Parts drawer"],
			]],
		],
	},
}

var _root: Control
var _list: VBoxContainer
var _tab_buttons: Dictionary = {}
var _current: String = ""
var _prev_paused: bool = false


## Opens the screen over `parent` (the main menu).
static func open(parent: Node) -> HowToPlay:
	var h := HowToPlay.new()
	parent.add_child(h)
	return h


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_show_page("touch" if Global.is_mobile else "computer")


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.08, 0.9)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(dim)

	var view := get_viewport().get_visible_rect().size
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel(18, Color(0.05, 0.09, 0.19, 0.98), Color(0.0, 0.85, 1.0, 0.6), 20))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	var w := minf(780.0, view.x - 24.0)
	var h := minf(600.0, view.y - 24.0)
	panel.custom_minimum_size = Vector2(w, h)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(panel)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := UITheme.label("HOW TO PLAY", 26, UITheme.TEXT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	tabs.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(tabs)
	for key in PAGES:
		var b := Button.new()
		b.text = PAGES[key]["tab"]
		b.toggle_mode = true
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, UITheme.MIN_TOUCH)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UITheme.button(b, &"secondary", 14)
		b.pressed.connect(_show_page.bind(key))
		tabs.add_child(b)
		_tab_buttons[key] = b

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	var close := Button.new()
	close.text = "CLOSE"
	close.focus_mode = Control.FOCUS_NONE
	close.custom_minimum_size = Vector2(0, 46)
	UITheme.button(close, &"primary", 15)
	close.pressed.connect(_close)
	v.add_child(close)


func _show_page(key: String) -> void:
	_current = key
	for k in _tab_buttons:
		(_tab_buttons[k] as Button).set_pressed_no_signal(k == key)
	for c in _list.get_children():
		c.queue_free()
	for section in PAGES[key]["sections"]:
		_list.add_child(UITheme.label(String(section[0]), 12, UITheme.ACCENT))
		for row in section[1]:
			_list.add_child(_row(String(row[0]), String(row[1])))
	var tip := UITheme.label("Tip: look at the thing you want to use. The prompt under the crosshair says what the Interact control will do. In a mission, look at your instructor and use Interact for a hint.", 12, UITheme.WARN)
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_list.add_child(tip)


func _row(keys: String, what: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var chip := PanelContainer.new()
	chip.add_theme_stylebox_override("panel", UITheme.panel(8, Color(0.1, 0.18, 0.34, 0.95), Color(0.0, 0.85, 1.0, 0.4), 8))
	chip.custom_minimum_size = Vector2(190, 0)
	var k := UITheme.label(keys, 13, UITheme.TEXT)
	k.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	k.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.add_child(k)
	row.add_child(chip)
	var d := UITheme.label(what, 13, Color(0.85, 0.9, 0.95))
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(d)
	return row


func _input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Global.play_click()
	queue_free()
