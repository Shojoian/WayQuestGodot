# Scripts/quiz/quiz_overlay.gd
# Pop-quiz overlay. Created in code by QuizScheduler (no .tscn needed). It:
#   1. takes the whole question pool, shuffles it and picks a few questions (also shuffling the
#      answer order of each question),
#   2. lets the player answer them (mouse/touch, or keys 1-4, then Confirm), showing right/wrong,
#   3. calculates the score and points,
#   4. hands the result to QuizSyncManager and waits for it to be saved (or queued offline),
#   5. emits `finished(result)`; the scheduler then resumes the game.
# The player cannot close it early: Esc is swallowed and there is no close button.
extends CanvasLayer
class_name QuizOverlay

signal finished(result: Dictionary)
## (unused) the player chose "Save for later".
signal postponed

## Set by the scheduler when this quiz came from the Quiz Bank.
var quiz_id: String = ""
var allow_later: bool = false
## Set by the scheduler for the quiz right after a mission: it opens with 3 s of "Mission Complete!".
var after_mission: bool = false
const COMPLETE_SPLASH_S := 3.0
var _later_btn: Button

const BONUS_FOR_PERFECT := 0      # the server pays each question's XP and nothing extra

var _questions: Array = []          # prepared questions (choices already shuffled)
var _index: int = 0
var _answers: Array = []
var _points_per_correct: float = 10.0
var _started_ms: int = 0
var _answered: bool = false
var _result: Dictionary = {}
var _synced: bool = false
var _finished_questions: bool = false

# UI
var _panel: PanelContainer
var _title: Label
var _progress: Label
var _question_label: Label
var _choice_buttons: Array[Button] = []
var _feedback: Label
var _next_btn: Button
var _result_box: VBoxContainer
var _quiz_box: VBoxContainer
var _result_title: Label
var _result_points: Label
var _sync_label: Label
var _retry_btn: Button
var _continue_btn: Button
## Phones held sideways (MobileUI): drawn like the mobile UI concept.
var _phone := false
var _choice_chips: Array[PanelContainer] = []
## The answer tapped but not confirmed yet (-1: none).
var _picked: int = -1
var _splash: Control


## pool: array of {id, question, choices[], answer(index), category?, points?}
func setup(pool: Array, count: int, points_per_correct: float = 10.0) -> void:
	_points_per_correct = points_per_correct
	var shuffled := pool.duplicate()
	shuffled.shuffle()
	for entry in shuffled.slice(0, clampi(count, 1, shuffled.size())):
		_questions.append(_prepare(entry))


func _ready() -> void:
	layer = 250          # above the Completed banners (200) and PC screens (100), which wait behind it
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_ui()
	_started_ms = Time.get_ticks_msec()
	_show_question()
	if after_mission:
		_show_complete_splash()


## The mission is done first ("Mission Complete!"), the questions come 3 s later.
func _show_complete_splash() -> void:
	_panel.visible = false
	var box := VBoxContainer.new()
	box.name = "CompleteSplash"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BOTH
	box.add_theme_constant_override("separation", 14)
	var big := Label.new()
	big.text = "✓  MISSION COMPLETE!"
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_theme_font_override("font", PhoneStyle.font(800))
	big.add_theme_font_size_override("font_size", 40)
	big.add_theme_color_override("font_color", PhoneStyle.GOOD)
	box.add_child(big)
	var small := Label.new()
	small.text = "Get ready for the mission quiz…"
	small.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	small.add_theme_font_override("font", PhoneStyle.font(600))
	small.add_theme_font_size_override("font_size", 20)
	small.add_theme_color_override("font_color", PhoneStyle.MUTED)
	box.add_child(small)
	_splash = box
	(_panel.get_parent().get_parent() as Control).add_child(box)
	GameAudio.play("toggle_on", -6.0)      # the buzz comes from QuizScheduler, also when there is no quiz
	await get_tree().create_timer(COMPLETE_SPLASH_S, true).timeout
	if is_instance_valid(_splash):
		_splash.queue_free()
	_splash = null
	_panel.visible = true
	_started_ms = Time.get_ticks_msec()


func _input(event: InputEvent) -> void:
	# The quiz is mandatory: never let Esc / the pause menu reach the game underneath.
	if event.is_action_pressed("ui_cancel"):
		get_viewport().set_input_as_handled()
		if allow_later and not _finished_questions and not _result_box.visible:
			_on_later()
		return
	if _result_box.visible or _answered:
		return
	if _splash != null:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and _picked >= 0:
			_check(_picked)
			get_viewport().set_input_as_handled()
			return
		var idx := int(event.keycode) - int(KEY_1)
		if idx >= 0 and idx < _choice_buttons.size() and _choice_buttons[idx].visible:
			_on_choice(idx)
			get_viewport().set_input_as_handled()


# ── Question preparation / scoring ──────────────────────────────────────────

func _prepare(entry: Dictionary) -> Dictionary:
	# Shuffle the answer order but remember each choice's original letter (A-D): the server grades
	# by letter, so the letter of what the player picked is what gets sent.
	var raw: Array = entry.get("choices", [])
	var order: Array = range(raw.size())
	order.shuffle()
	var choices: Array = []
	var letters: Array = []
	# A question graded through a stand-in the server already has (QuizScheduler, "grade_as"):
	# the right choice sends the stand-in's right letter, every other choice a wrong one.
	var srv_answer := int(entry.get("srv_answer", -1))
	for oi in order:
		choices.append(raw[oi])
		if srv_answer < 0:
			letters.append("ABCD"[int(oi)])
		else:
			letters.append("ABCD"[srv_answer if int(oi) == int(entry.get("answer", 0)) else (srv_answer + 1) % 4])
	return {
		"db_id": int(entry.get("srv_db_id", entry.get("db_id", 0))),
		"quiz_id": int(entry.get("srv_quiz_id", entry.get("quiz_id", 0))),
		"letters": letters,
		"id": String(entry.get("id", "")),
		"category": String(entry.get("category", "")),
		"coc": String(entry.get("coc", "")),
		"question": String(entry.get("question", "")),
		"choices": choices,
		"correct_index": order.find(int(entry.get("answer", 0))),
		"points": float(entry.get("points", _points_per_correct)),
	}


func _calculate_result() -> Dictionary:
	var correct := 0
	var points := 0.0
	for i in _answers.size():
		if _answers[i]["correct"]:
			correct += 1
			points += float(_questions[i]["points"])
	var total := _questions.size()
	var bonus := BONUS_FOR_PERFECT if (correct == total and total > 0) else 0
	return {
		"session_id": Crypto.new().generate_random_bytes(12).hex_encode(),
		"points": int(round(points)) + bonus,
		"bonus": bonus,
		"correct": correct,
		"total": total,
		"time_seconds": (Time.get_ticks_msec() - _started_ms) / 1000.0,
		"answers": _answers,
		"finished_at": int(Time.get_unix_time_from_system()),
		"inbox_id": quiz_id,
		"quiz_id": int(_questions[0]["quiz_id"]) if not _questions.is_empty() else 0,
		"user_id": Global.logged_in_user_id,
	}


# ── Flow ────────────────────────────────────────────────────────────────────

func _show_question() -> void:
	var q: Dictionary = _questions[_index]
	_answered = false
	_progress.text = "Question %d of %d" % [_index + 1, _questions.size()]
	var tag: String = q["coc"] if q["coc"] != "" and q["coc"] != "General" else q["category"]
	_title.text = "⚡  Mission Quiz" + ("   ·   " + tag if tag != "" else "")
	if _phone:
		_title.text = ("Mission quiz" + ("  ·  " + tag if tag != "" else "")).to_upper()
		var dots := ""
		for d in _questions.size():
			dots += ("●" if d <= _index else "○") + " "
		_progress.text = "Question %d of %d  ·  %s" % [_index + 1, _questions.size(), dots.strip_edges()]
	_question_label.text = q["question"]
	_picked = -1
	for i in _choice_buttons.size():
		var btn := _choice_buttons[i]
		btn.visible = i < q["choices"].size()
		btn.disabled = false
		btn.text = "%d.   %s" % [i + 1, q["choices"][i]] if btn.visible else ""
		if _phone and btn.visible:
			btn.text = String(q["choices"][i])          # the number is in the chip
		_style_plain(i)
	_feedback.text = ""
	_next_btn.visible = false


func _style_plain(i: int) -> void:
	if _phone:
		_set_chip(i, PhoneStyle.ACCENT)
		_style_choice(_choice_buttons[i], Color(0.102, 0.18, 0.353, 0.92), Color(0.353, 0.6, 1.0, 0.6))
	else:
		_style_choice(_choice_buttons[i], Color(0.08, 0.14, 0.28, 0.9), Color(0.0, 0.7, 1.0, 0.45))


## A tap only picks the answer (it can still change); Confirm checks it, so a stray tap never answers.
func _on_choice(i: int) -> void:
	if _answered:
		return
	if _picked >= 0:
		_style_plain(_picked)
	_picked = i
	if _phone:
		_set_chip(i, Color(1.0, 0.82, 0.3))
	_style_choice(_choice_buttons[i], Color(0.16, 0.3, 0.6, 0.97), Color(1.0, 0.82, 0.3, 1.0))
	_feedback.text = "Tap Confirm to lock in your answer" if _phone else "Click Confirm (or press Enter) to lock in your answer"
	_feedback.add_theme_color_override("font_color", Color(0.75, 0.82, 0.92))
	_next_btn.text = "CONFIRM  ✓" if _phone else "Confirm  ✓"
	_next_btn.visible = true
	Global.play_click()


func _check(i: int) -> void:
	if _answered:
		return
	_answered = true
	var q: Dictionary = _questions[_index]
	var is_right: bool = i == int(q["correct_index"])
	_answers.append({"id": q["id"], "db_id": q["db_id"], "quiz_id": q["quiz_id"], "letter": q["letters"][i], "coc": q["coc"], "category": q["category"], "chosen": q["choices"][i], "correct": is_right})
	for b in _choice_buttons:
		b.disabled = true
	_style_choice(_choice_buttons[int(q["correct_index"])], Color(0.05, 0.3, 0.17, 0.95), Color(0.0, 1.0, 0.5, 1.0))
	if not is_right:
		_style_choice(_choice_buttons[i], Color(0.35, 0.08, 0.1, 0.95), Color(1.0, 0.35, 0.35, 1.0))
	_feedback.text = "✔  Correct!" if is_right else "✘  Not quite. The right answer is highlighted."
	_feedback.add_theme_color_override("font_color", Color(0.3, 1.0, 0.6) if is_right else Color(1.0, 0.5, 0.5))
	_next_btn.text = "Next  ▶" if _index < _questions.size() - 1 else "See my score  ✔"
	if _phone:
		var right_i := int(q["correct_index"])
		_set_chip(right_i, PhoneStyle.GOOD)
		_choice_buttons[right_i].text += "   ✓"
		if not is_right:
			_set_chip(i, PhoneStyle.BAD)
		_feedback.text = ("Correct  ·  +%d points" % int(q["points"])) if is_right else "Not quite  ·  the right answer is in green"
		_next_btn.text = "NEXT  ›" if _index < _questions.size() - 1 else "SEE MY SCORE  ›"
	_next_btn.visible = true
	GameAudio.play("toggle_on" if is_right else "error", -8.0)


func _on_next() -> void:
	if _finished_questions:
		return                       # a fast double-click must not submit the result twice
	if not _answered:
		if _picked >= 0:
			_check(_picked)          # the Confirm button
		return
	Global.play_click()
	if _index < _questions.size() - 1:
		_index += 1
		_show_question()
	else:
		_finish_questions()


func _finish_questions() -> void:
	_finished_questions = true
	_next_btn.visible = false
	_result = _calculate_result()
	QuizHistory.record(_result)            # shows up in the profile
	_quiz_box.visible = false
	_result_box.visible = true
	var correct: int = _result["correct"]
	var total: int = _result["total"]
	_title.text = "📋  Quiz Result"
	_progress.text = ""
	_result_title.text = ("🎉  Perfect!  %d / %d" if correct == total else "Score:  %d / %d") % [correct, total]
	_result_points.text = "+%d points%s" % [_result["points"], "  (includes +%d perfect bonus)" % _result["bonus"] if _result["bonus"] > 0 else ""]
	_send_result()


func _send_result() -> void:
	_set_sync("Saving your points…", Color(0.7, 0.85, 1.0))
	_retry_btn.visible = false
	_continue_btn.disabled = true
	if not QuizSyncManager.sync_succeeded.is_connected(_on_sync_succeeded):
		QuizSyncManager.sync_succeeded.connect(_on_sync_succeeded)
		QuizSyncManager.sync_failed.connect(_on_sync_failed)
		QuizSyncManager.sync_retrying.connect(_on_sync_retrying)
	if _result.get("queued_once", false):
		QuizSyncManager.flush_pending()          # retry button: just resend what is queued
	else:
		_result["queued_once"] = true
		QuizSyncManager.submit(_result)
	# The result is already saved on disk by submit(), so a slow or missing connection must not
	# keep the player here: they can continue while it is sent in the background.
	_continue_btn.disabled = false
	_continue_btn.text = "Continue playing  ▶"


func _is_mine(res: Dictionary) -> bool:
	var mine: String = String(_result.get("session_id", "-"))
	return res.get("session_id", "") == mine or res.get("parent", "") == mine     # (parts of a mixed quiz too)


func _on_sync_succeeded(res: Dictionary, response: Dictionary) -> void:
	if not _is_mine(res):
		return
	_synced = true
	var total_xp := int(response.get("new_total_xp", Global.logged_in_xp))
	_result_points.text = "+%d XP  (%d / %d correct)" % [int(response.get("exp_earned", _result["points"])), int(response.get("score", _result["correct"])), int(response.get("total", _result["total"]))]
	_set_sync("✔  Saved!  Total XP: %d" % total_xp, Color(0.3, 1.0, 0.6))
	_retry_btn.visible = false
	_continue_btn.disabled = false
	_continue_btn.text = "Continue playing  ▶"


func _on_sync_retrying(res: Dictionary, attempt: int) -> void:
	if _is_mine(res):
		_set_sync("Connection problem, retrying… (%d)" % attempt, Color(1.0, 0.85, 0.4))


func _on_sync_failed(res: Dictionary, message: String, queued: bool) -> void:
	if not _is_mine(res):
		return
	_set_sync(message, Color(1.0, 0.6, 0.4))
	# Never trap the player: the points are queued on disk, so the game can resume now.
	_retry_btn.visible = queued
	_continue_btn.disabled = false
	_continue_btn.text = "Continue playing  ▶"


func _on_later() -> void:
	Global.play_click()
	postponed.emit()
	queue_free()


func _on_continue() -> void:
	Global.play_click()
	finished.emit(_result)
	queue_free()


# ── UI construction ─────────────────────────────────────────────────────────

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)

	var dim := ColorRect.new()
	dim.color = Color(0.012, 0.027, 0.07)       # opaque: a Completed banner may be waiting behind it
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(dim)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)

	_panel = PanelContainer.new()
	# Phones held sideways: wide panel, answers in a 2 x 2 grid of tall buttons, and the result line
	# beside the Next button, so a question fits without scrolling.
	var phone: bool = Global.mobile_ui != null and not Global.is_portrait
	_phone = phone
	_fit_width()
	get_viewport().size_changed.connect(_fit_width)      # the phone's scale changes when a PC screen closes behind the quiz
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.15, 0.97)
	style.set_border_width_all(3)
	style.border_color = Color(0.0, 0.85, 1.0, 0.8)
	style.set_corner_radius_all(16)
	style.shadow_color = Color(0.0, 0.4, 0.8, 0.3)
	style.shadow_size = 18
	style.content_margin_left = 24
	style.content_margin_right = 24
	style.content_margin_top = 20
	style.content_margin_bottom = 22
	_panel.add_theme_stylebox_override("panel", style)
	center.add_child(_panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 20)
	_title.add_theme_color_override("font_color", Color(0.35, 0.8, 1.0))
	_progress = Label.new()
	_progress.add_theme_font_size_override("font_size", 13)
	_progress.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.85))
	if phone:
		# Concept: no frame; "MISSION QUIZ · COC 2" on the left, "Question 3 of 5 · ● ● ○" on the right.
		_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var head := HBoxContainer.new()
		vbox.add_child(head)
		_title.add_theme_font_override("font", PhoneStyle.font(700))
		_title.add_theme_font_size_override("font_size", 14)
		_title.add_theme_color_override("font_color", PhoneStyle.ACCENT)
		_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(_title)
		_progress.add_theme_font_size_override("font_size", 14)
		_progress.add_theme_color_override("font_color", PhoneStyle.MUTED)
		head.add_child(_progress)
	else:
		vbox.add_child(_title)
		vbox.add_child(_progress)

	_quiz_box = VBoxContainer.new()
	_quiz_box.add_theme_constant_override("separation", 10)
	vbox.add_child(_quiz_box)

	_question_label = Label.new()
	_question_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_question_label.custom_minimum_size = Vector2(0, 56)
	_question_label.add_theme_font_size_override("font_size", 19)
	_question_label.add_theme_color_override("font_color", Color.WHITE)
	_quiz_box.add_child(_question_label)

	var choices_box: Container = _quiz_box
	if phone:
		var grid := GridContainer.new()
		grid.columns = 2
		grid.add_theme_constant_override("h_separation", 12)
		grid.add_theme_constant_override("v_separation", 12)
		_quiz_box.add_child(grid)
		choices_box = grid
	for i in 4:
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 78 if phone else 50)
		btn.focus_mode = Control.FOCUS_NONE
		btn.add_theme_font_size_override("font_size", 17 if phone else 15)
		btn.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))
		btn.add_theme_color_override("font_disabled_color", Color(0.9, 0.95, 1.0))
		if phone:
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART     # long answers wrap inside the tile
			btn.add_theme_font_override("font", PhoneStyle.font(600))
			# The answer's number in a chip at the left, as in the concept.
			var chip := PhoneStyle.chip(str(i + 1), PhoneStyle.ACCENT, 14)
			chip.set_anchors_preset(Control.PRESET_CENTER_LEFT)
			chip.position = Vector2(16, -14)
			chip.custom_minimum_size = Vector2(34, 28)
			(chip.get_child(0) as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			btn.add_child(chip)
			_choice_chips.append(chip)
		btn.pressed.connect(_on_choice.bind(i))
		choices_box.add_child(btn)
		_choice_buttons.append(btn)

	var action_row: Container = _quiz_box
	if phone:
		action_row = HBoxContainer.new()
		action_row.add_theme_constant_override("separation", 16)
		_quiz_box.add_child(action_row)

	_feedback = Label.new()
	_feedback.add_theme_font_size_override("font_size", 15)
	if phone:
		_feedback.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_feedback.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	action_row.add_child(_feedback)

	_next_btn = _make_action_button("Next  ▶")
	_next_btn.pressed.connect(_on_next)
	if phone:
		PhoneStyle.button(_next_btn, &"primary", 18)
		_next_btn.custom_minimum_size = Vector2(240, 60)
		_feedback.add_theme_font_override("font", PhoneStyle.font(600))
		_feedback.add_theme_font_size_override("font_size", 17)
		_question_label.add_theme_font_override("font", PhoneStyle.font(700))
		_question_label.add_theme_font_size_override("font_size", 22)
	action_row.add_child(_next_btn)

	_later_btn = Button.new()
	_later_btn.text = "Save for later"
	_later_btn.flat = true
	_later_btn.focus_mode = Control.FOCUS_NONE
	_later_btn.visible = allow_later
	_later_btn.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.85))
	_later_btn.pressed.connect(_on_later)
	_quiz_box.add_child(_later_btn)

	_result_box = VBoxContainer.new()
	_result_box.add_theme_constant_override("separation", 14)
	_result_box.visible = false
	vbox.add_child(_result_box)

	_result_title = Label.new()
	_result_title.add_theme_font_size_override("font_size", 26)
	_result_title.add_theme_color_override("font_color", Color(0.3, 1.0, 0.6))
	_result_box.add_child(_result_title)

	_result_points = Label.new()
	_result_points.add_theme_font_size_override("font_size", 18)
	_result_points.add_theme_color_override("font_color", Color.WHITE)
	_result_box.add_child(_result_points)

	_sync_label = Label.new()
	_sync_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_sync_label.add_theme_font_size_override("font_size", 14)
	_result_box.add_child(_sync_label)

	_retry_btn = _make_action_button("Retry now")
	_retry_btn.visible = false
	_retry_btn.pressed.connect(func():
		Global.play_click()
		_send_result())
	_result_box.add_child(_retry_btn)

	_continue_btn = _make_action_button("Continue playing  ▶")
	_continue_btn.disabled = true
	_continue_btn.pressed.connect(_on_continue)
	_result_box.add_child(_continue_btn)
	if phone:
		PhoneStyle.button(_continue_btn, &"primary", 18)
		PhoneStyle.button(_retry_btn, &"default", 17)
		_result_title.add_theme_font_override("font", PhoneStyle.font(800))


func _fit_width() -> void:
	var across := get_viewport().get_visible_rect().size.x
	_panel.custom_minimum_size = Vector2(across - 80.0 if _phone else minf(680.0, across - 32.0), 0.0)


func _make_action_button(text: String) -> Button:
	var btn := Button.new()
	btn.text = text
	btn.custom_minimum_size = Vector2(0, 50)
	btn.focus_mode = Control.FOCUS_NONE
	btn.add_theme_font_size_override("font_size", 16)
	var normal := StyleBoxFlat.new()
	normal.bg_color = Color(0.1, 0.18, 0.35, 0.9)
	normal.set_border_width_all(1)
	normal.border_color = Color(0.35, 0.6, 1.0, 0.6)
	normal.set_corner_radius_all(10)
	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.18, 0.38, 0.9, 0.95)
	var disabled := normal.duplicate() as StyleBoxFlat
	disabled.bg_color = Color(0.1, 0.12, 0.18, 0.7)
	btn.add_theme_stylebox_override("normal", normal)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", normal)
	btn.add_theme_stylebox_override("disabled", disabled)
	return btn


func _set_chip(i: int, color: Color) -> void:
	if i < 0 or i >= _choice_chips.size():
		return
	var chip := _choice_chips[i]
	var s := chip.get_theme_stylebox("panel").duplicate() as StyleBoxFlat
	s.bg_color = Color(color, 0.16)
	s.border_color = Color(color, 0.7)
	chip.add_theme_stylebox_override("panel", s)
	(chip.get_child(0) as Label).add_theme_color_override("font_color", color)


func _style_choice(btn: Button, bg: Color, border: Color) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_border_width_all(2)
	s.border_color = border
	s.set_corner_radius_all(10)
	s.content_margin_left = 64 if _phone else 14       # phones: room for the number chip
	s.content_margin_right = 14
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = bg.lightened(0.12)
	btn.add_theme_stylebox_override("normal", s)
	btn.add_theme_stylebox_override("hover", hover)
	btn.add_theme_stylebox_override("pressed", s)
	btn.add_theme_stylebox_override("disabled", s)


func _set_sync(text: String, color: Color) -> void:
	_sync_label.text = text
	_sync_label.add_theme_color_override("font_color", color)
