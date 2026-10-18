# Scripts/quiz/quiz_bank_screen.gd
# The Quiz Bank window: every random quiz that is waiting for the player, newest first, each with
# an Answer button. Open it with QuizInbox.open_bank().
extends CanvasLayer
class_name QuizBankScreen

var _list: VBoxContainer
var _empty: Label
var _count: Label


func _ready() -> void:
	layer = 80
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	QuizInbox.changed.connect(_refresh)
	_refresh()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	Global.play_click()
	queue_free()


func _build() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.02, 0.06, 0.7)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	var vp := get_viewport().get_visible_rect().size
	panel.custom_minimum_size = Vector2(minf(620.0, vp.x - 32.0), minf(520.0, vp.y - 48.0))
	panel.add_theme_stylebox_override("panel", UITheme.panel(18, UITheme.BG, Color(0.0, 0.85, 1.0, 0.55), 18))
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)

	var head := HBoxContainer.new()
	v.add_child(head)
	var title := UITheme.label("📝  Quiz Bank", 22, UITheme.ACCENT)
	title.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	_count = UITheme.label("", 13, UITheme.MUTED)
	head.add_child(_count)
	var hint := UITheme.label("Quizzes show up here at random while you play. Answer them whenever you like to earn points.", 12, UITheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 8)
	scroll.add_child(_list)

	_empty = UITheme.label("Nothing waiting right now.\nKeep playing: a new quiz will appear here.", 14, UITheme.MUTED)
	_empty.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_empty.visible = false
	v.add_child(_empty)

	var close := Button.new()
	close.text = "Close"
	close.focus_mode = Control.FOCUS_NONE
	UITheme.button(close, &"secondary", 14)
	close.pressed.connect(_close)
	v.add_child(close)


func _refresh() -> void:
	for c in _list.get_children():
		c.queue_free()
	var items := QuizInbox.pending()
	items.reverse()                                  # newest first
	_empty.visible = items.is_empty()
	_count.text = "%d waiting" % items.size() if not items.is_empty() else ""
	for q in items:
		_list.add_child(_card(q))


func _card(q: Dictionary) -> Control:
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(12, Color(1, 1, 1, 0.05), Color(0.3, 0.45, 0.7, 0.4), 10))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	card.add_child(row)
	row.add_child(UITheme.label("📋", 26, UITheme.TEXT))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 1)
	row.add_child(col)
	var n := (q["questions"] as Array).size()
	var coc := String(q.get("coc", ""))
	var t := UITheme.label("Quiz" + (" · " + coc if coc != "" else ""), 15, Color.WHITE)
	t.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	col.add_child(t)
	var pts := 0
	for e in q["questions"]:
		pts += int(e.get("points", 10))
	col.add_child(UITheme.label("%d question%s  ·  up to %d points  ·  %s" % [n, "" if n == 1 else "s", pts, _ago(int(q["created"]))], 12, UITheme.MUTED))
	var go := Button.new()
	go.text = "Answer"
	go.focus_mode = Control.FOCUS_NONE
	UITheme.button(go, &"primary", 14)
	go.custom_minimum_size.x = 96
	go.pressed.connect(func():
		Global.play_click()
		var id := String(q["id"])
		queue_free()
		QuizScheduler.start_from_inbox(id))
	row.add_child(go)
	return card


func _ago(unix: int) -> String:
	var s := int(Time.get_unix_time_from_system()) - unix
	if s < 90:
		return "just now"
	if s < 3600:
		return "%d min ago" % (s / 60)
	if s < 86400:
		return "%d h ago" % (s / 3600)
	return "%d d ago" % (s / 86400)
