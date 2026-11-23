# Scripts/ui/UiSkin.gd
# PC and phone (Global adds it): puts the drawn WayQuest UI set (UiKit) on screens as they are
# built, without changing each screen's script:
#   - the dialog box at the bottom (UI/StatusPanel), every Task Progress panel and the Free Build
#     inventory window get the drawn panels,
#   - an emoji at the start of a button becomes the matching line icon; other pictograph emoji at the
#     start of a button or label go (they looked different on every phone).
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
	get_tree().node_added.connect(_on_node_added)


func _process(delta: float) -> void:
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
	if node is Control and (PANELS.has(String(node.name)) or String(node.name).contains("TaskTracker")):
		_panel.call_deferred(node)
	elif node is PanelContainer and node.get_parent() is CanvasLayer and String(node.get_parent().name).contains("TaskTracker"):
		_panel.call_deferred(node)              # a mission's own Task Progress layer
	elif node is PanelContainer and node.get_parent() is QuestTracker:
		_panel.call_deferred(node)              # the story quests' tracker (it stayed see-through on phones)


func _panel(c) -> void:            # untyped: a freed node must reach the validity check
	if not is_instance_valid(c) or not (c is Panel or c is PanelContainer) or _on_pc_screen(c):
		return
	var kind: StringName = PANELS.get(String(c.name), &"tracker")
	var old: StyleBox = c.get_theme_stylebox("panel")
	var s := KIT.box(kind)
	if old:
		for side in [SIDE_LEFT, SIDE_TOP, SIDE_RIGHT, SIDE_BOTTOM]:
			s.set_content_margin(side, maxf(old.get_content_margin(side), 0.0))
	c.add_theme_stylebox_override("panel", s)


func _emoji(c) -> void:
	if not is_instance_valid(c) or _on_pc_screen(c):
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
