# Scripts/ui/QuestTracker.gd
# "Task Progress" checklist for the story quests (Quest 1 and 2), styled like the COC trackers.
#   var t := QuestTracker.new(); add_child(t); t.setup("Task Progress — Quest 1", ["step", ...])
#   t.set_done([true, false, ...])
extends CanvasLayer
class_name QuestTracker

var _rows: Array = []        # [{box: Label, text: Label}]
var _panel: PanelContainer


func setup(title: String, steps: Array) -> void:
	layer = 95
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.offset_left = -330.0
	_panel.offset_right = -14.0
	_panel.offset_top = 84.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_theme_stylebox_override("panel", UITheme.panel(12, Color(0.04, 0.07, 0.16, 0.94), Color(0.0, 0.85, 1.0, 0.45), 12))
	add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 7)
	_panel.add_child(v)
	v.add_child(UITheme.label("🎯  " + title, 13, UITheme.TEXT))
	for s in steps:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
		var box := UITheme.label("", 13, UITheme.GOOD)
		box.custom_minimum_size = Vector2(22, 22)
		box.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_theme_stylebox_override("normal", UITheme.panel(5, Color(0.2, 0.22, 0.26, 0.9), Color(0.4, 0.45, 0.5), 0))
		row.add_child(box)
		var txt := UITheme.label(String(s), 12, Color(0.85, 0.88, 0.92))
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(txt)
		_rows.append({"box": box, "text": txt})


func set_done(done: Array) -> void:
	for i in _rows.size():
		var on: bool = i < done.size() and bool(done[i])
		var box: Label = _rows[i]["box"]
		var txt: Label = _rows[i]["text"]
		box.text = "✓" if on else ""
		box.add_theme_stylebox_override("normal", UITheme.panel(5, Color(0.18, 0.25, 0.22, 0.9) if on else Color(0.2, 0.22, 0.26, 0.9), Color(0.3, 0.9, 0.4) if on else Color(0.4, 0.45, 0.5), 0))
		txt.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if on else Color(0.85, 0.88, 0.92))
