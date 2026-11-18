# Scripts/quiz/quiz_scheduler.gd
# Autoload "QuizScheduler": the quiz after every finished COC mission.
# The questions come from a hidden bank of 100 (data/quiz_questions.json). Each player has their own
# shuffled deck of it: every finished mission takes the next few cards, so the quizzes are random
# but no question comes back until all 100 have been asked; then the deck is shuffled again.
# The quiz opens by itself at the first calm moment (no popup or dialogue on screen), pauses the
# game and resumes it once the result is saved (it is sent to the server in the background).
extends Node

signal quiz_started
signal quiz_finished(result: Dictionary)       # after the overlay closed and the game resumed

const OverlayScript := preload("res://Scripts/quiz/quiz_overlay.gd")

@export var enabled: bool = true
## Questions per post-mission quiz.
@export var questions_per_quiz: int = 5
@export var question_file: String = "res://data/quiz_questions.json"
## A quiz needs a signed-in player so the points can be saved to their account.
@export var require_login: bool = true
## Questions from the end of the previous round of the deck that may not open the next round.
const NO_REPEAT_ACROSS_SHUFFLES := 10

var pool_meta: Dictionary = {}
var _active: bool = false
var _overlay: CanvasLayer
var _prev_paused: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _poll: float = 0.0

# Actions held by the on-screen / keyboard controls that must not stay "pressed" while paused.
const _GAME_ACTIONS := [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"look_up", &"look_down", &"look_left", &"look_right",
	&"jump", &"sprint", &"interact", &"use_tool",
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Global.mission_completed.connect(_on_mission_completed)


## A quiz waiting to be shown (also one left over when the game was closed) opens at a calm moment.
func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	if not enabled or _active or not AuthManager.is_logged_in() or Global.is_tutorial_mode:
		return
	var deck := _load_deck()
	var waiting: Array = deck.get("pending", [])
	if waiting.is_empty() or not _is_safe_moment():
		return
	var by_id := _questions_by_id()
	var questions: Array = []
	for id in waiting:
		if by_id.has(String(id)):
			questions.append(by_id[String(id)])
	deck["pending"] = []
	_save_deck(deck)
	if not questions.is_empty():
		_begin_overlay(questions)


## A mission was finished for the first time: the next cards of the player's deck become their quiz.
## Retrying a mission the player already got a quiz for gives no new quiz.
func _on_mission_completed(quest_id: int) -> void:
	if not enabled or Global.is_tutorial_mode:
		return
	if require_login and not AuthManager.is_logged_in():
		return
	if quest_id < 11 or quest_id > 49 or quest_id % 10 == 0:
		return                              # COC missions only
	var deck := _load_deck()
	var quizzed := _quizzed_missions(deck, quest_id)
	if Global.is_test_account():
		quizzed.erase(str(quest_id))        # test accounts get the quiz every time, like a new account
	if quizzed.has(str(quest_id)):
		_save_deck(deck)                    # keeps a list seeded just now
		return                              # a retry: this mission already gave its quiz
	if not (deck.get("pending", []) as Array).is_empty():
		_save_deck(deck)
		return                              # one quiz at a time: the waiting one is shown first
	quizzed.append(str(quest_id))
	deck["pending"] = _draw_for_mission(quest_id, questions_per_quiz)
	_save_deck(deck)


## The quiz after a mission asks about that mission: its own questions first (tagged "COC 1.1" in
## the bank), then others of the same COC (1.x), then general ones, until there are `n`. Missions
## without their own questions (1.6, 2.5, 3.6 to 3.9, 4.7 to 4.9) take their COC's and general ones.
func _draw_for_mission(quest_id: int, n: int) -> Array:
	var tag := "COC %d.%d" % [quest_id / 10, quest_id % 10]
	var family := "COC %d." % (quest_id / 10)
	var own: Array = []
	var same_coc: Array = []
	var general: Array = []
	for q in _load_questions():
		if not (q is Dictionary) or String(q.get("id", "")) == "":
			continue
		var coc := String(q.get("coc", ""))
		if coc == tag:
			own.append(String(q["id"]))
		elif coc.begins_with(family):
			same_coc.append(String(q["id"]))
		elif coc == "General":
			general.append(String(q["id"]))
	own.shuffle()
	same_coc.shuffle()
	general.shuffle()
	var out: Array = []
	for group in [own, same_coc, general]:
		for id in group:
			if out.size() >= n:
				return out
			out.append(id)
	return out


## The missions (as strings) that already gave this player their quiz, stored in the player's deck.
## A deck from before this list existed starts with the missions this device had already finished
## before now, so a retry right after the update does not bring one more quiz.
func _quizzed_missions(deck: Dictionary, quest_id: int) -> Array:
	if not deck.has("quizzed_missions"):
		var seeded: Array = []
		for k in Global.quest_progress:
			var id := int(k)
			if id == quest_id and not Global.mission_finished_before:
				continue                        # finished for the first time just now
			if float(Global.quest_progress[k]) >= 100.0 and not seeded.has(str(id)):
				seeded.append(str(id))
		deck["quizzed_missions"] = seeded
	return deck["quizzed_missions"]


## Starts a quiz of fresh deck cards right now (handy for testing). Does nothing if one is open.
func start_quiz() -> void:
	if _active:
		return
	var deck := _load_deck()
	var by_id := _questions_by_id()
	var questions: Array = []
	for id in _draw(deck, questions_per_quiz):
		questions.append(by_id[id])
	_save_deck(deck)
	if not questions.is_empty():
		_begin_overlay(questions)


# ── The deck ────────────────────────────────────────────────────────────────

## Takes the next `n` question ids from the deck, shuffling a new round when it runs out. A new
## round never starts with the questions that ended the previous one.
func _draw(deck: Dictionary, n: int) -> Array:
	var ids: Array = _questions_by_id().keys()
	if ids.is_empty():
		push_warning("QuizScheduler: no questions in %s" % question_file)
		return []
	var order: Array = deck.get("order", [])
	var pos: int = int(deck.get("pos", 0))
	# A changed question file (questions added or removed) starts a fresh deck.
	var same := order.size() == ids.size()
	if same:
		for id in order:
			if not ids.has(id):
				same = false
				break
	if not same:
		order = []
		pos = 0
	var out: Array = []
	while out.size() < mini(n, ids.size()):
		if pos >= order.size():
			var recent: Array = order.slice(maxi(0, order.size() - NO_REPEAT_ACROSS_SHUFFLES)) + out
			order = _shuffled_round(ids, recent)
			pos = 0
		var id: String = String(order[pos])
		pos += 1
		if not out.has(id):
			out.append(id)
	deck["order"] = order
	deck["pos"] = pos
	return out


func _shuffled_round(ids: Array, avoid_first: Array) -> Array:
	var order := ids.duplicate()
	order.shuffle()
	# Move recently asked questions out of the first places of the new round.
	var head := mini(NO_REPEAT_ACROSS_SHUFFLES + questions_per_quiz, order.size() / 2)
	var moved: Array = []
	for i in range(head - 1, -1, -1):
		if avoid_first.has(order[i]):
			moved.append(order[i])
			order.remove_at(i)
	order.append_array(moved)
	return order


func _deck_path() -> String:
	return "user://quiz_deck_%d.json" % Global.logged_in_user_id


func _load_deck() -> Dictionary:
	if Global.logged_in_user_id <= 0 or not FileAccess.file_exists(_deck_path()):
		return {"order": [], "pos": 0, "pending": []}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_deck_path()))
	return parsed if parsed is Dictionary else {"order": [], "pos": 0, "pending": []}


func _save_deck(deck: Dictionary) -> void:
	if Global.logged_in_user_id <= 0:
		return
	var f := FileAccess.open(_deck_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(deck))


# ── Overlay ─────────────────────────────────────────────────────────────────

func _begin_overlay(questions: Array) -> void:
	questions = _with_server_twins(questions)
	_active = true
	_prev_paused = get_tree().paused
	_prev_mouse_mode = Input.mouse_mode
	_release_game_inputs()
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_overlay = OverlayScript.new()
	_overlay.name = "RandomQuizOverlay"
	_overlay.setup(questions, questions.size(), float(pool_meta.get("points_per_correct", 10)))
	_overlay.finished.connect(_on_overlay_finished)
	get_tree().root.add_child(_overlay)
	quiz_started.emit()


func _on_overlay_finished(result: Dictionary) -> void:
	_overlay = null
	get_tree().paused = _prev_paused                 # resume the game loop
	Global.set_mouse_mode(_prev_mouse_mode)
	_active = false
	quiz_finished.emit(result)


## Avoids interrupting a dialogue, a popup, a scene change or a delicate interaction.
func _is_safe_moment() -> bool:
	var scene := get_tree().current_scene
	if scene == null or LoadingScreen.get("_loading") == true or LoadingScreen.get("_shown") == true:
		return false                        # mid scene change
	for popup_name in ["GoodJobPopup", "TutorialExitPopupLayer", "PauseMenuCanvas", "Quiz", "ResultsOverlay", "RandomQuestDialog"]:
		if scene.has_node(popup_name) or get_tree().root.has_node(popup_name):
			return false
	for flag in ["is_crimping_mode", "is_chairs3_mode", "is_dialogue_active", "dialogue_cooldown_active"]:
		if scene.get(flag) == true:
			return false
	for ui_prop in ["quest_board_ui", "inventory_ui"]:
		var ui = scene.get(ui_prop)
		if ui != null and is_instance_valid(ui):
			return false
	return true


func _release_game_inputs() -> void:
	for action in _GAME_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


## A question the server does not have yet can name one of the same COC that it does have
## ("grade_as" in quiz_questions.json). The quiz then sends that question's ids, with its right
## letter for a right answer and a wrong letter otherwise, so the new question counts on the
## account without changing the backend.
func _with_server_twins(questions: Array) -> Array:
	if not questions.any(func(q): return String((q as Dictionary).get("grade_as", "")) != ""):
		return questions
	var by_id := _questions_by_id()
	var out: Array = []
	for q in questions:
		var twin := String((q as Dictionary).get("grade_as", ""))
		if twin == "" or not by_id.has(twin):
			out.append(q)
			continue
		var t: Dictionary = by_id[twin]
		var c: Dictionary = (q as Dictionary).duplicate()
		c["srv_quiz_id"] = int(t.get("quiz_id", 0))
		c["srv_db_id"] = int(t.get("db_id", 0))
		c["srv_answer"] = int(t.get("answer", 0))
		out.append(c)
	return out


func _questions_by_id() -> Dictionary:
	var out := {}
	for q in _load_questions():
		if q is Dictionary and String(q.get("id", "")) != "":
			out[String(q["id"])] = q
	return out


func _load_questions() -> Array:
	if not FileAccess.file_exists(question_file):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(question_file))
	if parsed is Dictionary:
		pool_meta = parsed
		return parsed.get("questions", [])
	if parsed is Array:
		return parsed
	return []
