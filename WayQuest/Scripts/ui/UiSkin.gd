# Scripts/ui/UiSkin.gd
# PC and phone (Global adds it): puts the drawn WayQuest UI set (UiKit) on screens as they are
# built, without changing each screen's script:
#   - the dialog box at the bottom (UI/StatusPanel), every Task Progress panel and the Free Build
#     inventory window get the drawn panels,
#   - an emoji at the start of a button becomes the matching line icon; other pictograph emoji at the
#     start of a button or label go (they looked different on every phone).
#   - check boxes of the missions' windows and forms are grey rows with black text (the drawn blue
#     button behind them hid the dark text).
# The simulated PC screens (WaysOS) keep their own look and desktop icons.
extends Node

const KIT := preload("res://Scripts/ui/UiKit.gd")

## Emoji at the start of a button : the line icon that replaces it.
const EMOJI_ICON := {
	"⏸": "pause", "⚙": "settings", "🔊": "volume", "🔉": "volume", "🔈": "volume", "🎵": "music", "🎶": "music",
	"🎮": "gamepad", "✋": "hand", "🖐": "hand", "🔧": "wrench", "🛠": "workshop", "🧽": "clean", "🧹": "clean",
	"⚡": "bolt", "✅": "check", "❌": "close", "📋": "clipboard", "🖥": "monitor", "💻": "monitor", "🚪": "exit",
}
## Symbols below the pictograph range that still draw as colour emoji on phones.
const EXTRA_EMOJI := ["⚡", "⚙", "⏸", "✋", "✅", "❌", "⭐", "✨", "❓", "☀", "⏱", "⏳", "⌛"]

const PANELS := {"StatusPanel": &"dialog", "TaskProgressTracker": &"tracker", "FreeInventoryWindow": &"window"}

## Buttons / labels seen (outside PC screens): scripts change their text later (Workshop ⇄ Close,
## the Random Quest job card), so they are looked at again when their text is not the one left here.
var _seen: Array = []
var _clock := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS       # the pause menu too
	process_priority = 1000                       # after the mission scripts, which move their trackers
	get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
	_keep_trackers()
	_clock -= delta
	if _clock > 0.0:
		return
	_clock = 0.5
	var live := []
	for w in _seen:
		var c = (w as WeakRef).get_ref()
		if c == null:
			continue
		live.append(w)
		# shortcut: a text its script sets every frame would flicker against this, so after 20 rewrites
		# it is left alone; a per-node "set by script" signal would be the upgrade if that ever shows.
		if c.is_visible_in_tree() and int(c.get_meta(&"uiskin_n", 0)) < 20 \
				and String(c.get("text")) != String(c.get_meta(&"uiskin_text", "")):
			c.set_meta(&"uiskin_n", int(c.get_meta(&"uiskin_n", 0)) + 1)
			_emoji(c)
	_seen = live


func _on_node_added(node: Node) -> void:
	if node is Button or node is Label:
		_emoji.call_deferred(node)               # after its script set the text
	if node is CheckBox:
		_grey_check.call_deferred(node)
	if node is Control and (PANELS.has(String(node.name)) or String(node.name).contains("TaskTracker")):
		_panel.call_deferred(node)
	elif node is PanelContainer and node.get_parent() is CanvasLayer and String(node.get_parent().name).contains("TaskTracker"):
		_panel.call_deferred(node)              # a mission's own Task Progress layer
	elif node is PanelContainer and node.get_parent() is QuestTracker:
		_panel.call_deferred(node)              # the story quests' tracker (it stayed see-through on phones)


## A check box looks the same ticked, pointed at or not: only its tick changes.
func _grey_check(c) -> void:       # untyped: a freed node must reach the validity check
	if not is_instance_valid(c) or not c.is_inside_tree() or _own_screen(c):
		return
	var row := StyleBoxFlat.new()
	row.bg_color = Color(0.86, 0.87, 0.89)
	row.border_color = Color(0.6, 0.63, 0.68)
	row.set_border_width_all(1)
	row.set_corner_radius_all(6)
	row.content_margin_left = 8
	row.content_margin_right = 8
	row.content_margin_top = 4
	row.content_margin_bottom = 4
	for st in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
		c.add_theme_stylebox_override(st, row)
	for col in [&"font_color", &"font_hover_color", &"font_pressed_color", &"font_hover_pressed_color", &"font_focus_color"]:
		c.add_theme_color_override(col, Color.BLACK)
	c.add_theme_color_override(&"font_disabled_color", Color(0.35, 0.37, 0.4))


## The game's own menus (Settings, sign-in) keep their check boxes.
func _own_screen(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		var sc: Script = p.get_script()
		if sc and sc.resource_path.get_file() in ["settings.gd", "login.gd", "pause_menu.gd"]:
			return true
		p = p.get_parent()
	return false


func _panel(c) -> void:            # untyped: a freed node must reach the validity check
	if not is_instance_valid(c) or not (c is Panel or c is PanelContainer):
		return
	var kind: StringName = PANELS.get(String(c.name), &"tracker")
	# Task Progress gets the same look everywhere, on the PC screens too (it is the game's HUD, not a
	# WaysOS window); the other panels never sit on a PC screen.
	if kind != &"tracker" and _on_pc_screen(c):
		return
	var old: StyleBox = c.get_theme_stylebox("panel")
	var s := KIT.box(kind)
	if old:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			s.set_content_margin(side, maxf(old.get_content_margin(side), 0.0))
	c.add_theme_stylebox_override("panel", s)
	if kind == &"tracker":
		if Global.mobile_ui != null:
			# Phones: the same padding on every tracker, the title inside the drawn title band (32 px tall).
			for m in [[SIDE_LEFT, 12.0], [SIDE_TOP, 5.0], [SIDE_RIGHT, 12.0], [SIDE_BOTTOM, 10.0]]:
				s.set_content_margin(m[0], m[1])
		c.set_meta(&"uiskin_box", s)
		_trackers.append(weakref(c))


## Task Progress panels seen, kept in shape every frame (after the mission scripts move them).
var _trackers: Array = []

const PAUSE_CLEAR := 100.0      # the Pause button sits 24-89 px from the top right: room trackers start below it


func _keep_trackers() -> void:
	var live := []
	for w in _trackers:
		var t = (w as WeakRef).get_ref()
		if t == null:
			continue
		live.append(w)
		if not (t as CanvasItem).is_visible_in_tree():
			continue
		var s: StyleBox = t.get_meta(&"uiskin_box")
		if t.get_theme_stylebox("panel") != s:
			t.add_theme_stylebox_override("panel", s)      # a mission restyled it (some do on every update)
		if Global.mobile_ui != null or (t as Control).get_parent() is Container:
			continue                                       # phones: MobileUI folds and places it
		var c := t as Control
		_compact_rows(c)
		if c.anchor_top != c.anchor_bottom:
			continue
		# In the room, a top-right tracker starts under the Pause button
		if c.anchor_left >= 1.0 and c.anchor_top == 0.0 and c.offset_top < PAUSE_CLEAR and not _on_pc_screen(c):
			c.offset_top = PAUSE_CLEAR
		# As tall as its steps: several missions gave it a fixed height, leaving an empty box below
		var want := c.offset_top + c.get_combined_minimum_size().y
		if absf(c.offset_bottom - want) > 1.0:
			c.offset_bottom = want
	_trackers = live


## PC: every tracker's rows at the COC 3 size (20 px box, rows 3 px apart); some missions built
## theirs with 30 px boxes and wide gaps. Redone only when the number of rows changes.
func _compact_rows(c: Control) -> void:
	var v: VBoxContainer = null
	for ch in c.get_children():
		if ch is VBoxContainer:
			v = ch
			break
	if v == null or int(c.get_meta(&"uiskin_rows", -1)) == v.get_child_count():
		return
	c.set_meta(&"uiskin_rows", v.get_child_count())
	if v.get_theme_constant("separation") > 3:
		v.add_theme_constant_override("separation", 3)
	for row in v.get_children():
		if not row is HBoxContainer or row.get_child_count() == 0:
			continue
		if (row as HBoxContainer).get_theme_constant("separation") > 6:
			row.add_theme_constant_override("separation", 6)
		var box := row.get_child(0) as Control
		if box is PanelContainer and box.custom_minimum_size.x > 20:
			box.custom_minimum_size = Vector2(20, 20)


func _emoji(c) -> void:
	# PC screens keep their own icons, but a Task Progress header there looks like the room one
	if not is_instance_valid(c) or (_on_pc_screen(c) and not String(c.get("text")).contains("Task Progress")):
		return
	if not c.has_meta(&"uiskin_text"):
		_seen.append(weakref(c))
	var text: String = c.get("text")
	c.set_meta(&"uiskin_text", text)
	var lead := text.strip_edges(true, false)
	var first := lead.left(1)
	if lead.is_empty() or not _is_emoji(first):
		if c.has_meta(&"uiskin_icon"):        # its text moved on (Workshop -> Close): the icon goes with it
			(c as Button).icon = null
			c.remove_meta(&"uiskin_icon")
		return
	# The whole emoji: style selector, skin tone, and joined parts (🧑‍💻 is 🧑 + ZWJ + 💻)
	var i := 1
	while i < lead.length():
		var u := lead.unicode_at(i)
		if u == 0xFE0F or (u >= 0x1F3FB and u <= 0x1F3FF):
			i += 1
		elif u == 0x200D and i + 1 < lead.length():
			i += 2
		else:
			break
	var rest := lead.substr(i).strip_edges(true, false)
	var mapped: bool = c is Button and EMOJI_ICON.has(first)
	if rest.strip_edges() == "" and not mapped:
		return                                  # the emoji is the whole picture (a card's icon): keep it
	if mapped:
		var b := c as Button
		b.icon = KIT.icon(EMOJI_ICON[first])
		b.expand_icon = true
		var col := b.get_theme_color("font_color")
		for st in ["icon_normal_color", "icon_focus_color", "icon_hover_color", "icon_pressed_color", "icon_hover_pressed_color"]:
			b.add_theme_color_override(st, col)
		b.add_theme_constant_override("icon_max_width", int(b.get_theme_font_size("font_size") * 1.4))
		b.set_meta(&"uiskin_icon", true)
	c.set("text", rest)
	c.set_meta(&"uiskin_text", rest)


func _is_emoji(ch: String) -> bool:
	return ch.unicode_at(0) >= 0x1F300 or ch in EXTRA_EMOJI


## Inside a simulated PC screen (WaysOS): its emoji are the desktop's own icons.
func _on_pc_screen(n: Node) -> bool:
	var p := n.get_parent()
	while p:
		if String(p.name).contains("MonitorRoot") or String(p.name).contains("Monitor_Overlay") or String(p.name).contains("MonitorOverlay"):
			return true
		p = p.get_parent()
	return false
