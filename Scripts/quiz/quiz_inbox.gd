# Scripts/quiz/quiz_inbox.gd
# Autoload "QuizInbox": the Quiz Bank. Random pop quizzes no longer interrupt play: they are put
# here, saved per player, and the player answers them whenever they like. A toast announces a new
# one, and a small "Quiz Bank" badge stays on screen in gameplay while any are waiting.
extends Node

signal changed
signal arrived(quiz: Dictionary)

const MAX_PENDING := 12
const TOAST_SECONDS := 9.0

var _items: Array = []            # [{id, created, coc, questions: [...raw entries...]}]
var _loaded_user: int = -999
var _poll: float = 0.0

var _layer: CanvasLayer
var _toast: PanelContainer
var _toast_text: Label
var _toast_quiz_id: String = ""
var _toast_tween: Tween
var _badge: Button


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ensure_loaded()


func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	_ensure_loaded()
	_update_badge()


# ── Data ────────────────────────────────────────────────────────────────────

func count() -> int:
	_ensure_loaded()
	return _items.size()


func pending() -> Array:
	_ensure_loaded()
	return _items.duplicate()


func get_quiz(id: String) -> Dictionary:
	_ensure_loaded()
	for q in _items:
		if String(q["id"]) == id:
			return q
	return {}


## Adds a quiz made of `questions` (raw bank entries). Returns the stored quiz.
func add(questions: Array, coc: String = "") -> Dictionary:
	_ensure_loaded()
	var quiz := {
		"id": Crypto.new().generate_random_bytes(6).hex_encode(),
		"created": int(Time.get_unix_time_from_system()),
		"coc": coc,
		"questions": questions.duplicate(true),
	}
	_items.append(quiz)
	while _items.size() > MAX_PENDING:
		_items.pop_front()
	_save()
	changed.emit()
	arrived.emit(quiz)
	_notify(quiz)
	return quiz


func remove(id: String) -> void:
	if id == "":
		return
	_ensure_loaded()
	for i in _items.size():
		if String(_items[i]["id"]) == id:
			_items.remove_at(i)
			break
	_save()
	changed.emit()
	_update_badge()


func open_bank() -> void:
	if get_tree().root.has_node("QuizBankScreen"):
		return
	_hide_toast()
	var screen := QuizBankScreen.new()
	screen.name = "QuizBankScreen"
	get_tree().root.add_child(screen)


# ── Notification ────────────────────────────────────────────────────────────

func _build_layer() -> void:
	if _layer:
		return
	_layer = CanvasLayer.new()
	_layer.layer = 90
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)

	# Toast (top right, below the pause button)
	_toast = PanelContainer.new()
	_toast.add_theme_stylebox_override("panel", UITheme.panel(16, Color(0.035, 0.07, 0.16, 0.96), Color(0.0, 0.85, 1.0, 0.7), 12))
	_toast.anchor_left = 1.0
	_toast.anchor_right = 1.0
	_toast.offset_left = -380
	_toast.offset_right = -16
	_toast.offset_top = 104
	_toast.visible = false
	_layer.add_child(_toast)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_toast.add_child(v)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	v.add_child(head)
	var icon := UITheme.label("📝", 26, UITheme.TEXT)
	head.add_child(icon)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 0)
	head.add_child(col)
	var t := UITheme.label("New quiz in your Quiz Bank", 15, UITheme.ACCENT)
	t.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	col.add_child(t)
	_toast_text = UITheme.label("", 12, UITheme.MUTED)
	col.add_child(_toast_text)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	var now := Button.new()
	now.text = "Answer now"
	now.focus_mode = Control.FOCUS_NONE
	now.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(now, &"primary", 13)
	now.pressed.connect(_on_toast_answer)
	row.add_child(now)
	var later := Button.new()
	later.text = "Later"
	later.focus_mode = Control.FOCUS_NONE
	later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(later, &"secondary", 13)
	later.pressed.connect(_hide_toast)
	row.add_child(later)

	# Badge (stays while quizzes wait)
	_badge = Button.new()
	_badge.focus_mode = Control.FOCUS_NONE
	UITheme.button(_badge, &"secondary", 13)
	_badge.anchor_left = 1.0
	_badge.anchor_right = 1.0
	_badge.offset_left = -170
	_badge.offset_right = -16
	_badge.offset_top = 100
	_badge.offset_bottom = 100 + UITheme.MIN_TOUCH
	_badge.visible = false
	_badge.pressed.connect(open_bank)
	_layer.add_child(_badge)


func _notify(quiz: Dictionary) -> void:
	_build_layer()
	var n := (quiz["questions"] as Array).size()
	_toast_quiz_id = String(quiz["id"])
	_toast_text.text = "Mission complete! %d question%s%s. Answer now or any time later." % [n, "" if n == 1 else "s", (" about " + String(quiz["coc"])) if String(quiz["coc"]) != "" else ""]
	_toast.visible = true
	_toast.modulate.a = 0.0
	_toast.offset_left = -330
	_toast.offset_right = 40
	if _toast_tween and _toast_tween.is_running():
		_toast_tween.kill()
	_toast_tween = create_tween().set_parallel(true)
	_toast_tween.tween_property(_toast, "modulate:a", 1.0, 0.3)
	_toast_tween.tween_property(_toast, "offset_left", -380.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.tween_property(_toast, "offset_right", -16.0, 0.3).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_toast_tween.chain().tween_interval(TOAST_SECONDS)
	_toast_tween.chain().tween_callback(_hide_toast)
	Global.play_click()
	_update_badge()


func _hide_toast() -> void:
	if _toast == null or not _toast.visible:
		return
	if _toast_tween and _toast_tween.is_running():
		_toast_tween.kill()
	var tw := create_tween()
	tw.tween_property(_toast, "modulate:a", 0.0, 0.25)
	tw.tween_callback(func(): _toast.visible = false)


func _on_toast_answer() -> void:
	Global.play_click()
	var id := _toast_quiz_id
	_hide_toast()
	QuizScheduler.start_from_inbox(id)


func _update_badge() -> void:
	if _badge == null:
		return
	var in_game := false
	var scene := get_tree().current_scene
	if scene != null and scene.get("player_body") != null and not Global.is_tutorial_mode:
		in_game = true
	var overlay_open := get_tree().root.has_node("RandomQuizOverlay") or get_tree().root.has_node("QuizBankScreen")
	var toast_up := _toast != null and _toast.visible
	_badge.visible = in_game and not _items.is_empty() and not overlay_open and not toast_up
	if _badge.visible:
		_badge.text = "📝  Quiz Bank  (%d)" % _items.size()


# ── Storage ─────────────────────────────────────────────────────────────────

func _path() -> String:
	return "user://quiz_inbox_%d.json" % Global.logged_in_user_id


func _ensure_loaded() -> void:
	if _loaded_user == Global.logged_in_user_id:
		return
	_loaded_user = Global.logged_in_user_id
	_items = []
	if Global.logged_in_user_id > 0 and FileAccess.file_exists(_path()):
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path()))
		if parsed is Array:
			_items = parsed
	changed.emit()


func _save() -> void:
	if Global.logged_in_user_id <= 0:
		return
	var f := FileAccess.open(_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_items))
