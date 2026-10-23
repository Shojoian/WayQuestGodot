# Scripts/quiz/quiz_scheduler.gd
# Autoload "QuizScheduler": starts a random pop quiz while the player is in a gameplay scene.
# The player cannot choose when it happens. It only counts down during gameplay (not in menus,
# not while the game is already paused, not during the tutorial), waits for a calm moment
# (no dialogue/popup/crimping in progress), pauses the game, shows the overlay and resumes
# the game when the quiz result has been synced (or queued if the server is unreachable).
extends Node

signal quiz_requested                          # the countdown reached zero
signal quiz_started
signal quiz_finished(result: Dictionary)       # after the overlay closed and the game resumed

const OverlayScript := preload("res://Scripts/quiz/quiz_overlay.gd")

@export var enabled: bool = true
## Random quizzes on a timer during play. Off: a quiz is given only when a mission is finished.
@export var random_during_play: bool = false
@export var min_interval_seconds: float = 300.0     # 5 minutes
@export var max_interval_seconds: float = 600.0     # 10 minutes
## Questions per pop quiz.
@export var questions_per_quiz: int = 3
@export var question_file: String = "res://data/quiz_questions.json"
## Pop quizzes need a signed-in player so the points can be saved to their account.
@export var require_login: bool = true
@export var skip_during_tutorial: bool = true
## If the moment is not safe, look again after this many seconds.
@export var retry_seconds: float = 5.0

var _countdown: float = 0.0
var _retry_in: float = 0.0
var _armed: bool = false
var _active: bool = false
var _overlay: CanvasLayer
var _prev_paused: bool = false
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE

# Actions held by the on-screen / keyboard controls that must not stay "pressed" while paused.
const _GAME_ACTIONS := [
	&"move_forward", &"move_back", &"move_left", &"move_right",
	&"look_up", &"look_down", &"look_left", &"look_right",
	&"jump", &"sprint", &"interact", &"use_tool",
]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_schedule_next()
	Global.mission_completed.connect(_on_mission_completed)


func _process(delta: float) -> void:
	if not enabled or not random_during_play or _active:
		return
	# Count only real gameplay time.
	if get_tree().paused or not _in_gameplay_scene():
		return
	if _retry_in > 0.0:
		_retry_in -= delta
		if _retry_in > 0.0:
			return
	elif not _armed:
		_countdown -= delta
		if _countdown > 0.0:
			return
		_armed = true
		quiz_requested.emit()
	# Random quizzes go to the Quiz Bank (with a notification) instead of interrupting play.
	_deliver_to_bank()


var _last_mission_quiz: Dictionary = {}     # quest_id -> ticks, so one finish gives one quiz


## A mission was finished: put a quiz about it in the Quiz Bank (with a notification).
func _on_mission_completed(quest_id: int) -> void:
	if not enabled or not AuthManager.is_logged_in() or Global.is_tutorial_mode:
		return
	var now := Time.get_ticks_msec()
	if now - int(_last_mission_quiz.get(quest_id, -100000)) < 20000:
		return
	_last_mission_quiz[quest_id] = now
	var coc := ""
	if quest_id >= 11 and quest_id <= 46 and quest_id % 10 != 0:
		coc = "COC %d.%d" % [quest_id / 10, quest_id % 10]
	var pool := _load_questions()
	var picked := _select_questions(pool, coc)
	if not picked.is_empty():
		QuizInbox.add(picked, coc)


## Puts a fresh random quiz in the player's Quiz Bank and notifies them.
func _deliver_to_bank() -> void:
	var pool := _load_questions()
	if pool.is_empty():
		push_warning("QuizScheduler: no questions in %s; quiz skipped." % question_file)
		_schedule_next()
		return
	var picked := _select_questions(pool)
	if not picked.is_empty():
		QuizInbox.add(picked, _current_coc_label())
	_schedule_next()


## Opens a quiz from the Quiz Bank. It leaves the bank when finished; "Save for later" keeps it.
func start_from_inbox(id: String) -> void:
	if _active:
		return
	var quiz := QuizInbox.get_quiz(id)
	if quiz.is_empty():
		return
	_begin_overlay(quiz["questions"], int((quiz["questions"] as Array).size()), id)


## Starts a quiz right now (also handy for testing). Does nothing if one is already open.
func start_quiz() -> void:
	if _active:
		return
	var pool := _load_questions()
	if pool.is_empty():
		push_warning("QuizScheduler: no questions in %s; quiz skipped." % question_file)
		_schedule_next()
		return
	_begin_overlay(_select_questions(pool), questions_per_quiz, "")


func _begin_overlay(questions: Array, count: int, inbox_id: String) -> void:
	_active = true
	_prev_paused = get_tree().paused
	_prev_mouse_mode = Input.mouse_mode
	_release_game_inputs()
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_overlay = OverlayScript.new()
	_overlay.name = "RandomQuizOverlay"
	_overlay.quiz_id = inbox_id
	_overlay.allow_later = inbox_id != ""
	_overlay.setup(questions, count, float(pool_meta.get("points_per_correct", 10)))
	_overlay.finished.connect(_on_overlay_finished)
	_overlay.postponed.connect(_on_overlay_postponed)
	get_tree().root.add_child(_overlay)
	quiz_started.emit()


## Restarts the countdown (e.g. call after loading a new level to give the player a breather).
func reset_countdown() -> void:
	_schedule_next()


# ── Internals ───────────────────────────────────────────────────────────────

var pool_meta: Dictionary = {}


func _on_overlay_postponed() -> void:
	_overlay = null
	get_tree().paused = _prev_paused
	Global.set_mouse_mode(_prev_mouse_mode)
	_active = false


func _on_overlay_finished(result: Dictionary) -> void:
	QuizInbox.remove(String(result.get("inbox_id", "")))
	_overlay = null
	get_tree().paused = _prev_paused                 # resume the game loop
	Global.set_mouse_mode(_prev_mouse_mode)
	_active = false
	_schedule_next()
	quiz_finished.emit(result)


func _schedule_next() -> void:
	_countdown = randf_range(min_interval_seconds, maxf(min_interval_seconds, max_interval_seconds))
	_armed = false
	_retry_in = 0.0


func _in_gameplay_scene() -> bool:
	if require_login and not AuthManager.is_logged_in():
		return false
	if skip_during_tutorial and Global.is_tutorial_mode:
		return false
	var scene := get_tree().current_scene
	# Every 3D gameplay scene (quest, simulator, COC, server room...) extends pc_assembly.gd,
	# which owns a `player_body`. Menus and the login screen do not have one.
	return scene != null and scene.get("player_body") != null


## Avoids interrupting a dialogue, a popup or a delicate interaction.
func _is_safe_moment() -> bool:
	var scene := get_tree().current_scene
	if scene == null:
		return false
	for popup_name in ["GoodJobPopup", "TutorialExitPopupLayer", "PauseMenuCanvas", "Quiz", "ResultsOverlay", "RandomQuestDialog"]:
		if scene.has_node(popup_name):
			return false
	for flag in ["is_crimping_mode", "is_chairs3_mode", "is_dialogue_active", "dialogue_cooldown_active"]:
		if scene.get(flag) == true:
			return false
	for ui_prop in ["quest_board_ui", "inventory_ui"]:
		var ui = scene.get(ui_prop)
		if ui != null and is_instance_valid(ui):
			return false
	return true


## One whole bank quiz (the questions that share a quiz_id, 4 to 5 of them). The server grades a
## quiz by all of its questions, so a delivered quiz is never a mix. Prefers the quiz of the COC the
## player is working on, and avoids quizzes they answered recently.
func _select_questions(pool: Array, coc_override: String = "") -> Array:
	var groups := {}
	for q in pool:
		var gid := int(q.get("quiz_id", 0))
		if gid > 0:
			if not groups.has(gid):
				groups[gid] = []
			groups[gid].append(q)
	if groups.is_empty():
		return []
	var recent := QuizHistory.recent_question_ids()
	var fresh: Array = []
	for gid in groups:
		var seen := false
		for q in groups[gid]:
			if recent.has(String(q.get("id", ""))):
				seen = true
				break
		if not seen:
			fresh.append(gid)
	var coc := coc_override if coc_override != "" else _current_coc_label()
	if coc != "":
		# The quiz of the mission just finished, even if it was answered before.
		for gid in groups:
			if coc_override != "" and String((groups[gid][0] as Dictionary).get("coc", "")) == coc:
				return groups[gid]
		for gid in fresh:
			if String((groups[gid][0] as Dictionary).get("coc", "")) == coc:
				return groups[gid]
	var ids: Array = fresh if not fresh.is_empty() else groups.keys()
	return groups[ids[randi() % ids.size()]]


## "COC 4.4" when the player is in simulator quest 44, "" otherwise (free build, old quests).
func _current_coc_label() -> String:
	var id: int = Global.active_simulator_quest
	if id >= 11 and id <= 46 and id % 10 != 0:
		return "COC %d.%d" % [id / 10, id % 10]
	return ""


func _release_game_inputs() -> void:
	for action in _GAME_ACTIONS:
		if InputMap.has_action(action):
			Input.action_release(action)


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
