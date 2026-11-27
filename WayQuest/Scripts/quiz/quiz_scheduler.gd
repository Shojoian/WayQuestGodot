# Scripts/quiz/quiz_scheduler.gd
# Autoload "QuizScheduler": the quiz after every finished COC mission.
# The questions come from the bank the ICT Faculty teachers keep on the website (admin-approved),
# downloaded while signed in and saved on the device; before the first download, the copy shipped with
# the game (data/quiz_questions.json). 5 of the finished mission's own, shuffled, or 10 mixed ones of the
# whole COC after its last mission.
# The quiz opens as soon as the mission is finished, in front of the Completed banner, pauses the
# game and resumes it once the result is saved (it is sent to the server in the background). One left
# over when the game was closed opens at the first calm moment (no popup or dialogue on screen).
extends Node

signal quiz_started
signal quiz_finished(result: Dictionary)       # after the overlay closed and the game resumed

const OverlayScript := preload("res://Scripts/quiz/quiz_overlay.gd")

@export var enabled: bool = true
## Questions per post-mission quiz.
@export var questions_per_quiz: int = 5
## The last mission of each COC asks this many, mixed from all of that COC.
@export var questions_last_mission: int = 10
const LAST_OF_COC := [16, 25, 39, 49]
@export var question_file: String = "res://data/quiz_questions.json"
## A quiz needs a signed-in player so the points can be saved to their account.
@export var require_login: bool = true
## Questions from the end of the previous round of the deck that may not open the next round.
const NO_REPEAT_ACROSS_SHUFFLES := 10
## The approved bank on the website, and where the last download is kept (shared by every player on the device).
const BANK_PATH := "/coc_quiz_bank.php"
const BANK_CACHE := "user://quiz_bank_cache.json"
var _bank_http: HTTPRequest = null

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
	AuthManager.login_succeeded.connect(func(_user): refresh_bank())
	refresh_bank.call_deferred()


# ── The bank from the website ───────────────────────────────────────────────

## Downloads the approved bank (needs a sign-in). On any failure the saved or shipped questions stay.
func refresh_bank() -> void:
	if _bank_http != null or not AuthManager.is_logged_in():
		return
	_bank_http = HTTPRequest.new()
	_bank_http.timeout = 15.0
	_bank_http.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_bank_http)
	_bank_http.request_completed.connect(_on_bank_reply)
	var url := Global.api_base + BANK_PATH + "?token=" + AuthManager.get_token().uri_encode()
	if _bank_http.request(url, AuthManager.auth_headers()) != OK:
		_bank_http.queue_free()
		_bank_http = null


func _on_bank_reply(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_bank_http.queue_free()
	_bank_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("[QuizBank] not updated (result %d, HTTP %d): keeping the saved questions" % [result, code])
		return
	var reply: Variant = JSON.parse_string(body.get_string_from_utf8())
	var questions := bank_from_reply(reply)
	if questions.is_empty():
		print("[QuizBank] the reply had no usable questions: keeping the saved ones")
		return
	var f := FileAccess.open(BANK_CACHE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"version": int((reply as Dictionary).get("version", 0)), "questions": questions}))
	print("[QuizBank] version %d, %d questions saved" % [int((reply as Dictionary).get("version", 0)), questions.size()])


## The server's questions in the game's own format. A question that came with the game keeps its id
## ("c11-01"), so the players' decks stay valid; one a teacher added is "srv-<question_id>". A question
## without exactly four answers and a right one A-D is left out (the quiz always shows four).
func bank_from_reply(reply: Variant) -> Array:
	if not (reply is Dictionary) or not bool(reply.get("success", false)) or not (reply.get("questions") is Array):
		return []
	var shipped := {}
	for q in _shipped_questions():
		if q is Dictionary and int(q.get("db_id", 0)) > 0:
			shipped[int(q["db_id"])] = q
	var out: Array = []
	for s in reply["questions"]:
		if not (s is Dictionary):
			continue
		var choices: Array = s.get("choices", []) if s.get("choices") is Array else []
		var answer := "ABCD".find(String(s.get("answer", "")).strip_edges().to_upper())
		var db_id := int(s.get("question_id", 0))
		if db_id <= 0 or choices.size() != 4 or answer < 0 or String(s.get("question", "")).strip_edges() == "" \
				or String(s.get("coc", "")).strip_edges() == "" or choices.any(func(c): return String(c).strip_edges() == ""):
			continue
		var came_with: Dictionary = shipped.get(db_id, {})
		out.append({
			"id": String(came_with.get("id", "srv-%d" % db_id)),
			"coc": String(s["coc"]).strip_edges(),
			"category": String(came_with.get("category", "")),
			"question": String(s["question"]),
			"choices": choices.map(func(c): return String(c)),
			"answer": answer,
			"points": int(s.get("points", 10)),
			"quiz_id": int(s.get("quiz_id", 0)),
			"db_id": db_id,
			"active": bool(s.get("active", true)),
		})
	return out


## A quiz waiting to be shown (also one left over when the game was closed) opens at a calm moment.
func _process(delta: float) -> void:
	_poll += delta
	if _poll < 0.5:
		return
	_poll = 0.0
	if not enabled or _active or not AuthManager.is_logged_in() or Global.is_tutorial_mode:
		return
	if (_load_deck().get("pending", []) as Array).is_empty() or not _is_safe_moment():
		return
	var questions := _take_pending()
	if not questions.is_empty():
		_begin_overlay(questions)


## A mission was finished for the first time: the next cards of the player's deck become their quiz.
## Retrying a mission the player already got a quiz for gives no new quiz.
func _on_mission_completed(quest_id: int) -> void:
	if quest_id >= 11 and quest_id <= 49 and quest_id % 10 != 0:
		GameAudio.vibrate(400)              # phones buzz when a COC mission is done (Debug 2)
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
		_open_after_mission.call_deferred()
		return                              # one quiz at a time: the waiting one is shown first
	quizzed.append(str(quest_id))
	deck["pending"] = _draw_for_mission(quest_id)
	_save_deck(deck)
	_open_after_mission.call_deferred()


## Right after a mission, once the code that puts up its Completed banner is through: the quiz covers
## the banner, so the player answers first. The banner used to sit on top of the quiz, frozen by the
## quiz's pause, and the player was stuck.
func _open_after_mission() -> void:
	if not enabled or _active:
		return
	var questions := _take_pending()
	if not questions.is_empty():
		_begin_overlay(questions, true)


## The waiting questions, taken off the player's deck.
func _take_pending() -> Array:
	var deck := _load_deck()
	var by_id := _questions_by_id()
	var questions: Array = []
	for id in deck.get("pending", []):
		if by_id.has(String(id)):
			questions.append(by_id[String(id)])
	deck["pending"] = []
	_save_deck(deck)
	return questions


## The quiz after a mission asks about that mission only (tagged "COC 1.1" in the bank). The last
## mission of a COC has none of its own and mixes the questions of the whole COC.
func _draw_for_mission(quest_id: int) -> Array:
	var last: bool = quest_id in LAST_OF_COC
	var tag := ("COC %d." % (quest_id / 10)) if last else "COC %d.%d" % [quest_id / 10, quest_id % 10]
	var n := questions_last_mission if last else questions_per_quiz
	var pool := _load_questions().filter(func(q): return q is Dictionary and String(q.get("id", "")) != "" and String(q.get("coc", "")).begins_with(tag))
	pool.shuffle()
	var out: Array = []
	var graded := {}            # the server takes one answer per graded question
	for q in pool:
		var key := String(q.get("grade_as", q["id"]))
		if out.size() < n and not graded.has(key):
			graded[key] = true
			out.append(String(q["id"]))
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

func _begin_overlay(questions: Array, after_mission := false) -> void:
	questions = _with_server_twins(questions)
	_active = true
	_prev_paused = get_tree().paused
	# After a mission the Completed banner is next, and its button needs the mouse.
	_prev_mouse_mode = Input.MOUSE_MODE_VISIBLE if after_mission else Input.mouse_mode
	_release_game_inputs()
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_overlay = OverlayScript.new()
	_overlay.name = "RandomQuizOverlay"
	_overlay.setup(questions, questions.size(), float(pool_meta.get("points_per_correct", 10)))
	_overlay.after_mission = after_mission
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


## The questions a quiz can use: the last downloaded bank, else the shipped copy. Disabled ones are left out.
func _load_questions() -> Array:
	var shipped := _shipped_questions()      # also reads pool_meta
	var saved := _saved_bank()
	return (saved if not saved.is_empty() else shipped).filter(func(q): return q is Dictionary and bool(q.get("active", true)))


func _saved_bank() -> Array:
	if not FileAccess.file_exists(BANK_CACHE):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(BANK_CACHE))
	return parsed.get("questions", []) if parsed is Dictionary and parsed.get("questions") is Array else []


func _shipped_questions() -> Array:
	if not FileAccess.file_exists(question_file):
		return []
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(question_file))
	if parsed is Dictionary:
		pool_meta = parsed
		return parsed.get("questions", [])
	if parsed is Array:
		return parsed
	return []
