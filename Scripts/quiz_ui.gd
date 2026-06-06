# quiz_ui.gd
# In-game quiz UI: fetches quizzes, presents questions, submits answers.
# Attach this script to a CanvasLayer or Control node that overlays the game.
# Connect signals from the scene or call show_quiz_list() to start.
extends Control

signal quiz_closed(exp_earned: int)

# ── Internal State ────────────────────────────────────────────────────────────
var _quizzes      : Array = []
var _questions    : Array = []
var _answers      : Dictionary = {}
var _current_q    : int   = 0
var _quiz_id      : int   = -1
var _quiz_title   : String = ""
var _http         : HTTPRequest

enum QuizState { IDLE, LOADING, LIST, QUESTION, RESULT }
var _state : QuizState = QuizState.IDLE

# ── UI References ─────────────────────────────────────────────────────────────
@onready var container       : Control   = $Container
@onready var title_lbl       : Label     = $Container/TitleLabel
@onready var status_lbl      : Label     = $Container/StatusLabel
@onready var quiz_list_box   : VBoxContainer = $Container/QuizListBox
@onready var question_box    : VBoxContainer = $Container/QuestionBox
@onready var q_text_lbl      : Label     = $Container/QuestionBox/QuestionText
@onready var btn_a           : Button    = $Container/QuestionBox/BtnA
@onready var btn_b           : Button    = $Container/QuestionBox/BtnB
@onready var btn_c           : Button    = $Container/QuestionBox/BtnC
@onready var btn_d           : Button    = $Container/QuestionBox/BtnD
@onready var progress_lbl    : Label     = $Container/QuestionBox/ProgressLabel
@onready var submit_btn      : Button    = $Container/QuestionBox/SubmitBtn
@onready var result_box      : VBoxContainer = $Container/ResultBox
@onready var result_lbl      : Label     = $Container/ResultBox/ResultLabel
@onready var exp_lbl         : Label     = $Container/ResultBox/ExpLabel
@onready var close_btn       : Button    = $Container/CloseBtn

# ── Lifecycle ─────────────────────────────────────────────────────────────────

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_http_response)
	
	# Connect answer buttons
	btn_a.pressed.connect(func(): _select_answer("A"))
	btn_b.pressed.connect(func(): _select_answer("B"))
	btn_c.pressed.connect(func(): _select_answer("C"))
	btn_d.pressed.connect(func(): _select_answer("D"))
	submit_btn.pressed.connect(_submit_answers)
	close_btn.pressed.connect(_close)
	
	_set_state(QuizState.IDLE)

# ── Public API ────────────────────────────────────────────────────────────────

func show_quiz_list() -> void:
	if not Global.is_logged_in():
		status_lbl.text = "You must be logged in to take quizzes."
		return
	visible = true
	_load_quiz_list()

# ── State Machine ─────────────────────────────────────────────────────────────

func _set_state(s: QuizState) -> void:
	_state = s
	quiz_list_box.visible  = (s == QuizState.LIST)
	question_box.visible   = (s == QuizState.QUESTION)
	result_box.visible     = (s == QuizState.RESULT)
	status_lbl.visible     = (s == QuizState.LOADING or s == QuizState.IDLE)

# ── Network ───────────────────────────────────────────────────────────────────

var _pending_action := ""

func _load_quiz_list() -> void:
	_set_state(QuizState.LOADING)
	status_lbl.text = "Loading quizzes…"
	title_lbl.text  = "📋 Available Quizzes"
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
		status_lbl.text = "Network error. Please try again."
		_set_state(QuizState.IDLE)
		return
	
	var json = JSON.parse_string(body.get_string_from_utf8())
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
			_quiz_id    = json.get("quiz_id", -1)
			_quiz_title = json.get("title", "Quiz")
			_answers    = {}
			_current_q  = 0
			_show_question(0)
		"submit":
			_show_result(json)

func _build_quiz_list() -> void:
	# Clear old list
	for child in quiz_list_box.get_children():
		child.queue_free()
	
	if _quizzes.is_empty():
		var lbl = Label.new()
		lbl.text = "No quizzes available right now."
		quiz_list_box.add_child(lbl)
	else:
		for qz in _quizzes:
			var btn = Button.new()
			btn.text = "📝 %s  (%d questions)" % [qz["title"], int(qz.get("question_count", 0))]
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			var qid = int(qz["quiz_id"])
			btn.pressed.connect(func(): _load_quiz(qid))
			quiz_list_box.add_child(btn)
	
	_set_state(QuizState.LIST)

# ── Question UI ───────────────────────────────────────────────────────────────

func _show_question(idx: int) -> void:
	if idx >= _questions.size():
		# All answered — go to submit
		_do_submit()
		return
	
	_current_q = idx
	var q = _questions[idx]
	title_lbl.text    = _quiz_title
	q_text_lbl.text   = "Q%d. %s" % [idx + 1, q["question_text"]]
	btn_a.text        = "A.  " + str(q.get("choice_a", ""))
	btn_b.text        = "B.  " + str(q.get("choice_b", ""))
	btn_c.text        = "C.  " + str(q.get("choice_c", ""))
	btn_d.text        = "D.  " + str(q.get("choice_d", ""))
	progress_lbl.text = "Question %d of %d" % [idx + 1, _questions.size()]
	
	# Mark previously selected answer
	_update_answer_highlights()
	submit_btn.text = "Next ▶" if idx < _questions.size() - 1 else "Submit Quiz ✔"
	
	_set_state(QuizState.QUESTION)

func _select_answer(choice: String) -> void:
	Global.play_click()
	var qid = str(_questions[_current_q].get("question_id", _current_q))
	_answers[qid] = choice
	_update_answer_highlights()

func _update_answer_highlights() -> void:
	var qid = str(_questions[_current_q].get("question_id", _current_q))
	var sel = _answers.get(qid, "")
	
	var highlight = Color(0.18, 0.62, 0.28, 1.0)
	var normal    = Color(0.12, 0.18, 0.35, 0.9)
	
	btn_a.add_theme_color_override("font_color", Color.WHITE)
	btn_b.add_theme_color_override("font_color", Color.WHITE)
	btn_c.add_theme_color_override("font_color", Color.WHITE)
	btn_d.add_theme_color_override("font_color", Color.WHITE)
	
	if   sel == "A": btn_a.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	elif sel == "B": btn_b.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	elif sel == "C": btn_c.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))
	elif sel == "D": btn_d.add_theme_color_override("font_color", Color(0.2, 1.0, 0.4))

func _submit_answers() -> void:
	if _current_q < _questions.size() - 1:
		_show_question(_current_q + 1)
	else:
		_do_submit()

func _do_submit() -> void:
	_set_state(QuizState.LOADING)
	status_lbl.text = "Submitting…"
	_pending_action = "submit"
	
	var body = JSON.stringify({
		"token":   Global.auth_token,
		"quiz_id": _quiz_id,
		"answers": _answers,
	})
	var headers = ["Content-Type: application/json"]
	_http.request(Global.api_base + "/quiz_submit.php", headers, HTTPClient.METHOD_POST, body)

func _show_result(data: Dictionary) -> void:
	var score = int(data.get("score", 0))
	var total = int(data.get("total", 0))
	var exp   = int(data.get("exp_earned", 0))
	var new_xp = int(data.get("new_total_xp", Global.logged_in_xp))
	
	result_lbl.text = "Score: %d / %d" % [score, total]
	
	if Global.is_senior_high() and exp > 0:
		exp_lbl.text    = "+%d XP earned!  (Total: %d XP)" % [exp, new_xp]
		exp_lbl.visible = true
		Global.logged_in_xp = new_xp
		Global._save_auth()
	else:
		exp_lbl.visible = false
	
	_set_state(QuizState.RESULT)

# ── Close ─────────────────────────────────────────────────────────────────────

func _close() -> void:
	visible = false
	_set_state(QuizState.IDLE)
	quiz_closed.emit(0)
