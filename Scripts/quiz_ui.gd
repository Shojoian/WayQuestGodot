# quiz_ui.gd
# In-game quiz UI: fetches quizzes, presents questions, submits answers.
extends Control

signal quiz_closed(exp_earned: int)

# ── Internal State ─────────────────────────────────────────────────────────────
var _quizzes     : Array      = []
var _questions   : Array      = []
var _answers     : Dictionary = {}
var _current_q   : int        = 0
var _quiz_id     : int        = -1
var _quiz_title  : String     = ""
var _http        : HTTPRequest
var _pending_action := ""

enum QuizState { IDLE, LOADING, LIST, QUESTION, RESULT }
var _state : QuizState = QuizState.IDLE

# ── UI References ──────────────────────────────────────────────────────────────
@onready var container     : Control        = $Container
@onready var root_vbox     : VBoxContainer  = $Container/RootVBox
@onready var title_lbl     : Label          = $Container/RootVBox/TitleLabel
@onready var status_lbl    : Label          = $Container/RootVBox/StatusLabel
@onready var quiz_list_box : VBoxContainer  = $Container/RootVBox/QuizListBox
@onready var question_box  : VBoxContainer  = $Container/RootVBox/QuestionBox
@onready var q_text_lbl    : Label          = $Container/RootVBox/QuestionBox/QuestionText
@onready var btn_a         : Button         = $Container/RootVBox/QuestionBox/BtnA
@onready var btn_b         : Button         = $Container/RootVBox/QuestionBox/BtnB
@onready var btn_c         : Button         = $Container/RootVBox/QuestionBox/BtnC
@onready var btn_d         : Button         = $Container/RootVBox/QuestionBox/BtnD
@onready var progress_lbl  : Label          = $Container/RootVBox/QuestionBox/ProgressLabel
@onready var submit_btn    : Button         = $Container/RootVBox/QuestionBox/SubmitBtn
@onready var result_box    : VBoxContainer  = $Container/RootVBox/ResultBox
@onready var result_lbl    : Label          = $Container/RootVBox/ResultBox/ResultLabel
@onready var exp_lbl       : Label          = $Container/RootVBox/ResultBox/ExpLabel
@onready var close_btn     : Button         = $Container/RootVBox/CloseBtn

# ── Lifecycle ──────────────────────────────────────────────────────────────────

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_http_response)

	# ── Style the panel (glassmorphic dark navy matching main game style) ──
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color                 = Color(0.08, 0.1, 0.15, 0.95)
	panel_style.border_width_left        = 3
	panel_style.border_width_top         = 3
	panel_style.border_width_right       = 3
	panel_style.border_width_bottom      = 3
	panel_style.border_color             = Color(0.0, 0.85, 1.0, 0.8) # Tech cyan glow
	panel_style.corner_radius_top_left   = 16
	panel_style.corner_radius_top_right  = 16
	panel_style.corner_radius_bottom_right = 16
	panel_style.corner_radius_bottom_left  = 16
	panel_style.shadow_color             = Color(0.0, 0.4, 0.8, 0.25)
	panel_style.shadow_size              = 16
	panel_style.content_margin_left      = 0
	panel_style.content_margin_top       = 0
	panel_style.content_margin_right     = 0
	panel_style.content_margin_bottom    = 0
	container.add_theme_stylebox_override("panel", panel_style)

	# ── Header bar flush to top of panel ──
	var header_style = StyleBoxFlat.new()
	header_style.bg_color                = Color(0.12, 0.16, 0.24, 0.95)
	header_style.corner_radius_top_left  = 14
	header_style.corner_radius_top_right = 14
	header_style.border_width_bottom     = 2
	header_style.border_color            = Color(0.0, 0.85, 1.0, 0.5) # Cyan divider
	title_lbl.add_theme_stylebox_override("normal", header_style)
	title_lbl.add_theme_constant_override("line_spacing", 0)

	# Vertical padding for root VBox
	root_vbox.add_theme_constant_override("separation", 0) # Separation is handled inside the margin box

	# ── Add Margin Padding to Content Programmatically ──
	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 24)
	content_margin.add_theme_constant_override("margin_right", 24)
	content_margin.add_theme_constant_override("margin_top", 16)
	content_margin.add_theme_constant_override("margin_bottom", 24)
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(content_margin)
	
	var content_vbox = VBoxContainer.new()
	content_vbox.add_theme_constant_override("separation", 16)
	content_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_child(content_vbox)
	
	# Reparent content nodes safely to respect padding
	status_lbl.reparent(content_vbox)
	quiz_list_box.reparent(content_vbox)
	question_box.reparent(content_vbox)
	result_box.reparent(content_vbox)
	close_btn.reparent(content_vbox)

	# Title styling
	title_lbl.add_theme_font_size_override("font_size", 19)
	title_lbl.add_theme_color_override("font_color", Color.WHITE)
	# Add padding inside title
	var title_inner = StyleBoxFlat.new()
	title_inner.bg_color                 = Color(0.12, 0.16, 0.24, 0.95)
	title_inner.corner_radius_top_left   = 14
	title_inner.corner_radius_top_right  = 14
	title_inner.border_width_bottom      = 2
	title_inner.border_color             = Color(0.0, 0.85, 1.0, 0.5)
	title_inner.content_margin_top       = 14.0
	title_inner.content_margin_bottom    = 14.0
	title_lbl.add_theme_stylebox_override("normal", title_inner)

	# Status label
	status_lbl.add_theme_font_size_override("font_size", 14)
	status_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.9))

	# ── Answer button shared styles ──
	_apply_answer_btn_style(btn_a)
	_apply_answer_btn_style(btn_b)
	_apply_answer_btn_style(btn_c)
	_apply_answer_btn_style(btn_d)

	# ── Submit / Next button ──
	var submit_style = StyleBoxFlat.new()
	submit_style.bg_color                = Color(0.08, 0.35, 0.2, 0.95) # Cyber green
	submit_style.border_width_left       = 2
	submit_style.border_width_top        = 2
	submit_style.border_width_right      = 2
	submit_style.border_width_bottom     = 2
	submit_style.border_color            = Color(0.0, 1.0, 0.5, 0.9)
	submit_style.corner_radius_top_left  = 10
	submit_style.corner_radius_top_right = 10
	submit_style.corner_radius_bottom_right = 10
	submit_style.corner_radius_bottom_left  = 10
	var submit_hover = submit_style.duplicate() as StyleBoxFlat
	submit_hover.bg_color   = Color(0.1, 0.45, 0.25, 0.95)
	submit_hover.border_color = Color(0.0, 1.0, 0.5, 1.0)
	submit_btn.add_theme_stylebox_override("normal", submit_style)
	submit_btn.add_theme_stylebox_override("hover",  submit_hover)
	submit_btn.add_theme_stylebox_override("pressed", submit_style)
	submit_btn.add_theme_color_override("font_color", Color.WHITE)
	submit_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	submit_btn.add_theme_font_size_override("font_size", 15)

	# ── Close button ──
	var close_style = StyleBoxFlat.new()
	close_style.bg_color                = Color(0.16, 0.12, 0.12, 0.9) # Premium red-tint
	close_style.border_width_left       = 2
	close_style.border_width_top        = 2
	close_style.border_width_right      = 2
	close_style.border_width_bottom     = 2
	close_style.border_color            = Color(1.0, 0.4, 0.4, 0.7)
	close_style.corner_radius_top_left  = 10
	close_style.corner_radius_top_right = 10
	close_style.corner_radius_bottom_right = 10
	close_style.corner_radius_bottom_left  = 10
	var close_hover = close_style.duplicate() as StyleBoxFlat
	close_hover.bg_color    = Color(0.25, 0.15, 0.15, 0.95)
	close_hover.border_color = Color(1.0, 0.4, 0.4, 1.0)
	close_btn.add_theme_stylebox_override("normal",  close_style)
	close_btn.add_theme_stylebox_override("hover",   close_hover)
	close_btn.add_theme_stylebox_override("pressed", close_style)
	close_btn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.8))
	close_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	close_btn.add_theme_font_size_override("font_size", 15)

	# ── Result labels ──
	result_lbl.add_theme_font_size_override("font_size", 26)
	result_lbl.add_theme_color_override("font_color", Color.WHITE)
	exp_lbl.add_theme_font_size_override("font_size", 18)
	exp_lbl.add_theme_color_override("font_color", Color(0.0, 1.0, 0.5))

	# ── Connections ──
	btn_a.pressed.connect(func(): _select_answer("A"))
	btn_b.pressed.connect(func(): _select_answer("B"))
	btn_c.pressed.connect(func(): _select_answer("C"))
	btn_d.pressed.connect(func(): _select_answer("D"))
	submit_btn.pressed.connect(_submit_answers)
	close_btn.pressed.connect(_close)

	_set_state(QuizState.IDLE)

func _apply_answer_btn_style(btn: Button) -> void:
	var normal = StyleBoxFlat.new()
	normal.bg_color               = Color(0.1, 0.14, 0.22, 0.9)
	normal.border_width_left      = 2
	normal.border_width_top       = 2
	normal.border_width_right     = 2
	normal.border_width_bottom    = 2
	normal.border_color           = Color(0.0, 0.85, 1.0, 0.3)
	normal.corner_radius_top_left = 10
	normal.corner_radius_top_right = 10
	normal.corner_radius_bottom_right = 10
	normal.corner_radius_bottom_left  = 10
	normal.content_margin_left = 14.0
	normal.content_margin_right = 14.0

	var hover = normal.duplicate() as StyleBoxFlat
	hover.bg_color    = Color(0.15, 0.2, 0.3, 0.95)
	hover.border_color = Color(0.0, 0.85, 1.0, 0.9)

	var selected = normal.duplicate() as StyleBoxFlat
	selected.bg_color    = Color(0.05, 0.25, 0.15, 0.95)
	selected.border_color = Color(0.0, 1.0, 0.5, 0.9)
	selected.border_width_left   = 2
	selected.border_width_top    = 2
	selected.border_width_right  = 2
	selected.border_width_bottom = 2

	btn.add_theme_stylebox_override("normal",  normal)
	btn.add_theme_stylebox_override("hover",   hover)
	btn.add_theme_stylebox_override("pressed", selected)
	btn.add_theme_color_override("font_color",        Color(0.85, 0.92, 1.0))
	btn.add_theme_color_override("font_hover_color",  Color.WHITE)
	btn.add_theme_font_size_override("font_size", 14)
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT

# ── Public API ─────────────────────────────────────────────────────────────────

func show_quiz_list() -> void:
	if not Global.is_logged_in():
		status_lbl.text = "You must be logged in to take quizzes."
		return
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	visible = true
	_load_quiz_list()

func start_quiz(quiz_id: int) -> void:
	if not Global.is_logged_in():
		status_lbl.text = "You must be logged in to take quizzes."
		return
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	visible = true
	set_meta("quiz_start_time", Time.get_ticks_msec() / 1000.0)
	_load_quiz(quiz_id)

# ── State Machine ──────────────────────────────────────────────────────────────

func _set_state(s: QuizState) -> void:
	_state = s
	quiz_list_box.visible = (s == QuizState.LIST)
	question_box.visible  = (s == QuizState.QUESTION)
	result_box.visible    = (s == QuizState.RESULT)
	status_lbl.visible    = (s == QuizState.LOADING or s == QuizState.IDLE)

# ── Network ────────────────────────────────────────────────────────────────────

func _load_quiz_list() -> void:
	_set_state(QuizState.LOADING)
	status_lbl.text = "Loading quizzes…"
	title_lbl.text  = "📋  Available Quizzes"
	_pending_action = "list"
	var url = Global.api_base + "/quizzes.php?token=" + Global.auth_token.uri_encode()
	_http.request(url)

func _load_quiz(quiz_id: int) -> void:
	_set_state(QuizState.LOADING)
	status_lbl.text = "Loading quiz…"
	_pending_action = "quiz"
	var url = Global.api_base + "/quizzes.php?token=" + Global.auth_token.uri_encode() + "&quiz_id=" + str(quiz_id)
	_http.request(url)

func _on_http_response(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		status_lbl.text = "Network error (%d). Please try again." % code
		_set_state(QuizState.IDLE)
		return

	var raw = body.get_string_from_utf8()
	print("[Quiz] HTTP response: ", raw.left(300))

	var json = JSON.parse_string(raw)
	if not json is Dictionary or not json.get("success", false):
		status_lbl.text = json.get("message", "Failed to load.") if json is Dictionary else "Parse error."
		_set_state(QuizState.IDLE)
		return

	match _pending_action:
		"list":
			_quizzes = json.get("quizzes", [])
			_build_quiz_list()
		"quiz":
			_questions  = json.get("questions", [])
			# quiz_id may be at root OR inside a nested "quiz" object
			if json.has("quiz_id"):
				_quiz_id = int(json["quiz_id"])
			elif json.has("quiz") and json["quiz"] is Dictionary:
				_quiz_id = int(json["quiz"].get("quiz_id", -1))
			else:
				_quiz_id = -1
			_quiz_title = json.get("title", json.get("quiz_title", "Quiz"))
			if _quiz_title == "" and json.has("quiz"):
				_quiz_title = json["quiz"].get("title", "Quiz")
			_answers   = {}
			_current_q = 0
			print("[Quiz] Loaded quiz_id=%d title='%s' questions=%d" % [_quiz_id, _quiz_title, _questions.size()])
			_show_question(0)
		"submit":
			_show_result(json)

func _build_quiz_list() -> void:
	for child in quiz_list_box.get_children():
		child.queue_free()

	if _quizzes.is_empty():
		var lbl = Label.new()
		lbl.text = "No quizzes available right now."
		lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
		quiz_list_box.add_child(lbl)
	else:
		for qz in _quizzes:
			var card_style = StyleBoxFlat.new()
			card_style.bg_color               = Color(0.08, 0.14, 0.28, 0.85)
			card_style.border_width_left      = 1
			card_style.border_width_top       = 1
			card_style.border_width_right     = 1
			card_style.border_width_bottom    = 1
			card_style.border_color           = Color(0.0, 0.7, 1.0, 0.4)
			card_style.corner_radius_top_left = 10
			card_style.corner_radius_top_right = 10
			card_style.corner_radius_bottom_right = 10
			card_style.corner_radius_bottom_left  = 10
			var card_hover = card_style.duplicate() as StyleBoxFlat
			card_hover.bg_color    = Color(0.12, 0.22, 0.45, 0.95)
			card_hover.border_color = Color(0.0, 0.9, 1.0, 0.8)

			var btn = Button.new()
			var q_count = int(qz.get("question_count", 0))
			btn.text = "📝  %s   (%d question%s)" % [qz.get("title", ""), q_count, "s" if q_count != 1 else ""]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.custom_minimum_size = Vector2(0, 52)
			btn.add_theme_stylebox_override("normal", card_style)
			btn.add_theme_stylebox_override("hover",  card_hover)
			btn.add_theme_stylebox_override("pressed", card_style)
			btn.add_theme_color_override("font_color",       Color(0.85, 0.95, 1.0))
			btn.add_theme_color_override("font_hover_color", Color.WHITE)
			btn.add_theme_font_size_override("font_size", 14)
			var qid = int(qz.get("quiz_id", 0))
			btn.pressed.connect(func():
				set_meta("quiz_start_time", Time.get_ticks_msec() / 1000.0)
				_load_quiz(qid)
			)
			quiz_list_box.add_child(btn)

	_set_state(QuizState.LIST)

# ── Question UI ────────────────────────────────────────────────────────────────

func _show_question(idx: int) -> void:
	if idx >= _questions.size():
		_do_submit()
		return

	_current_q = idx
	var q = _questions[idx]
	title_lbl.text    = "📝  " + _quiz_title
	q_text_lbl.text   = "Q%d.  %s" % [idx + 1, q.get("question_text", "")]
	btn_a.text        = "A.   " + str(q.get("choice_a", ""))
	btn_b.text        = "B.   " + str(q.get("choice_b", ""))
	btn_c.text        = "C.   " + str(q.get("choice_c", ""))
	btn_d.text        = "D.   " + str(q.get("choice_d", ""))
	progress_lbl.text = "Question %d of %d" % [idx + 1, _questions.size()]
	submit_btn.text   = "Next  ▶" if idx < _questions.size() - 1 else "Submit Quiz  ✔"

	_update_answer_highlights()
	_set_state(QuizState.QUESTION)

func _select_answer(choice: String) -> void:
	Global.play_click()
	var qid = str(int(_questions[_current_q].get("question_id", _current_q)))
	_answers[qid] = choice
	_update_answer_highlights()

func _update_answer_highlights() -> void:
	var qid = str(int(_questions[_current_q].get("question_id", _current_q)))
	var sel = _answers.get(qid, "")

	# Reset all to default style
	_apply_answer_btn_style(btn_a)
	_apply_answer_btn_style(btn_b)
	_apply_answer_btn_style(btn_c)
	_apply_answer_btn_style(btn_d)

	# Highlight selected with neon green
	var sel_style = StyleBoxFlat.new()
	sel_style.bg_color                = Color(0.05, 0.25, 0.15, 0.95)
	sel_style.border_width_left       = 2
	sel_style.border_width_top        = 2
	sel_style.border_width_right      = 2
	sel_style.border_width_bottom     = 2
	sel_style.border_color            = Color(0.0, 1.0, 0.5, 1.0)
	sel_style.corner_radius_top_left  = 10
	sel_style.corner_radius_top_right = 10
	sel_style.corner_radius_bottom_right = 10
	sel_style.corner_radius_bottom_left  = 10
	sel_style.content_margin_left = 14.0
	sel_style.content_margin_right = 14.0

	var sel_btn: Button = null
	match sel:
		"A": sel_btn = btn_a
		"B": sel_btn = btn_b
		"C": sel_btn = btn_c
		"D": sel_btn = btn_d

	if sel_btn:
		sel_btn.add_theme_stylebox_override("normal",  sel_style)
		sel_btn.add_theme_stylebox_override("hover",   sel_style)
		sel_btn.add_theme_color_override("font_color", Color(0.2, 1.0, 0.5))

func _submit_answers() -> void:
	Global.play_click()
	if _current_q < _questions.size() - 1:
		_show_question(_current_q + 1)
	else:
		_do_submit()

func _do_submit() -> void:
	_set_state(QuizState.LOADING)
	status_lbl.text = "Submitting your answers…"
	_pending_action = "submit"

	# Build answers dict keyed by question_id (int) as required by server
	# Send as JSON-encoded string in the POST body
	var answers_json = JSON.stringify(_answers)
	print("[Quiz] Submitting quiz_id=%d answers=%s" % [_quiz_id, answers_json])

	var body_str = (
		"token="   + Global.auth_token.uri_encode() +
		"&quiz_id=" + str(_quiz_id) +
		"&answers=" + answers_json.uri_encode()
	)
	var headers = ["Content-Type: application/x-www-form-urlencoded"]
	_http.request(Global.api_base + "/quiz_submit.php", headers, HTTPClient.METHOD_POST, body_str)

func _show_result(data: Dictionary) -> void:
	print("[Quiz] Result data: ", data)
	var score  = int(data.get("score", 0))
	var total  = int(data.get("total", 0))
	var exp    = int(data.get("exp_earned", 0))
	var new_xp = int(data.get("new_total_xp", Global.logged_in_xp))

	# Style result box header
	if score == total and total > 0:
		result_lbl.text = "🎉  Perfect Score!  %d / %d" % [score, total]
		result_lbl.add_theme_color_override("font_color", Color(0.0, 1.0, 0.5))
	else:
		result_lbl.text = "Score:  %d / %d" % [score, total]
		result_lbl.add_theme_color_override("font_color", Color.WHITE)

	title_lbl.text = "📋  Quiz Result"

	if exp > 0:
		exp_lbl.text    = "+%d XP earned!   (Total: %d XP)" % [exp, new_xp]
		exp_lbl.visible = true
		Global.logged_in_xp = new_xp
		Global._save_auth()
	else:
		exp_lbl.text    = "No XP awarded this attempt."
		exp_lbl.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8, 0.8))
		exp_lbl.visible = true

	_set_state(QuizState.RESULT)
	_log_quiz_to_server()

# ── Close ──────────────────────────────────────────────────────────────────────

func _close() -> void:
	Global.play_click()
	visible = false
	_set_state(QuizState.IDLE)
	var final_exp = Global.logged_in_xp
	quiz_closed.emit(final_exp)

func _log_quiz_to_server() -> void:
	if not Global.is_logged_in():
		return
	var name_str = ""
	if _quiz_id == 4:
		name_str = "quiz 1"
	elif _quiz_id == 5:
		name_str = "quiz 2"
	else:
		name_str = "quiz " + str(_quiz_id)
		
	var elapsed = 0.0
	if has_meta("quiz_start_time"):
		elapsed = (Time.get_ticks_msec() / 1000.0) - get_meta("quiz_start_time")
		
	var http_log = HTTPRequest.new()
	add_child(http_log)
	var body = (
		"token=" + Global.auth_token.uri_encode() +
		"&quest_type=" + name_str.uri_encode() +
		"&time_seconds=" + str(elapsed).uri_encode()
	)
	var headers = ["Content-Type: application/x-www-form-urlencoded"]
	http_log.request_completed.connect(func(result, code, headers_resp, body_resp):
		http_log.queue_free()
	)
	http_log.request(Global.api_base + "/exp_log.php", headers, HTTPClient.METHOD_POST, body)
