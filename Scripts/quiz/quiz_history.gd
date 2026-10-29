# Scripts/quiz/quiz_history.gd
# Autoload "QuizHistory": remembers every pop quiz the signed-in player has taken (points,
# accuracy, which COC each question was about) so the profile can show it, and remembers the
# recently asked questions so the random quiz does not repeat itself.
#
# Stored per user in user://quiz_history_<user_id>.json. This is the local record; the points
# themselves are saved to the website by QuizSyncManager (the `synced` flag shows which attempts
# have reached the server).
extends Node

signal changed

const MAX_ENTRIES := 200
const MAX_RECENT_IDS := 60

var _entries: Array = []          # newest last
var _recent_ids: Array = []       # question ids, newest last
var _given_missions: Array = []   # quest ids whose mission quiz was already handed out (once per account)
var _loaded_user: int = -999


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	AuthManager.login_succeeded.connect(func(_u): _ensure_loaded())
	AuthManager.logged_out.connect(func(): _unload())
	_ensure_loaded()


# ── Recording ───────────────────────────────────────────────────────────────

## `result` is the dictionary produced by QuizOverlay. Safe to call for any signed-in user.
func record(result: Dictionary) -> void:
	_ensure_loaded()
	var entry := {
		"session_id": String(result.get("session_id", "")),
		"finished_at": int(result.get("finished_at", Time.get_unix_time_from_system())),
		"points": int(result.get("points", 0)),
		"bonus": int(result.get("bonus", 0)),
		"correct": int(result.get("correct", 0)),
		"total": int(result.get("total", 0)),
		"time_seconds": float(result.get("time_seconds", 0.0)),
		"synced": false,
		"answers": [],
	}
	for a in result.get("answers", []):
		entry["answers"].append({
			"id": String(a.get("id", "")),
			"coc": String(a.get("coc", "")),
			"category": String(a.get("category", "")),
			"correct": bool(a.get("correct", false)),
		})
		_recent_ids.append(String(a.get("id", "")))
	_entries.append(entry)
	while _entries.size() > MAX_ENTRIES:
		_entries.pop_front()
	while _recent_ids.size() > MAX_RECENT_IDS:
		_recent_ids.pop_front()
	_save()
	changed.emit()


## The server graded the attempt: store its XP (and score) instead of the provisional local one.
func apply_server_result(session_id: String, points: int, correct: int, total: int) -> void:
	for e in _entries:
		if e["session_id"] == session_id:
			e["points"] = points
			e["correct"] = correct
			e["total"] = total
			e["synced"] = true
			_save()
			changed.emit()
			return


func mark_synced(session_id: String) -> void:
	for e in _entries:
		if e["session_id"] == session_id and not e["synced"]:
			e["synced"] = true
			_save()
			changed.emit()
			return


# ── Queries ─────────────────────────────────────────────────────────────────

## Newest first.
func entries() -> Array:
	_ensure_loaded()
	var out := _entries.duplicate()
	out.reverse()
	return out


## A mission gives its quiz only the first time it is finished, so replays cannot farm points.
func mission_quiz_given(quest_id: int) -> bool:
	_ensure_loaded()
	return quest_id in _given_missions


func mark_mission_quiz_given(quest_id: int) -> void:
	_ensure_loaded()
	if quest_id not in _given_missions:
		_given_missions.append(quest_id)
		_save()


func recent_question_ids() -> Array:
	_ensure_loaded()
	return _recent_ids.duplicate()


## {quizzes, questions, correct, points, accuracy (0..1), by_coc: {label: {correct, total}}}
func stats() -> Dictionary:
	_ensure_loaded()
	var s := {"quizzes": _entries.size(), "questions": 0, "correct": 0, "points": 0, "accuracy": 0.0, "by_coc": {}}
	for e in _entries:
		s["points"] += int(e["points"])
		for a in e["answers"]:
			s["questions"] += 1
			var label: String = a["coc"] if a["coc"] != "" else "General"
			if not s["by_coc"].has(label):
				s["by_coc"][label] = {"correct": 0, "total": 0}
			s["by_coc"][label]["total"] += 1
			if a["correct"]:
				s["correct"] += 1
				s["by_coc"][label]["correct"] += 1
	if s["questions"] > 0:
		s["accuracy"] = float(s["correct"]) / float(s["questions"])
	return s


# ── Storage ─────────────────────────────────────────────────────────────────

func _path() -> String:
	return "user://quiz_history_%d.json" % Global.logged_in_user_id


func _ensure_loaded() -> void:
	if _loaded_user == Global.logged_in_user_id:
		return
	_loaded_user = Global.logged_in_user_id
	_entries = []
	_recent_ids = []
	_given_missions = []
	if Global.logged_in_user_id <= 0 or not FileAccess.file_exists(_path()):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path()))
	if parsed is Dictionary:
		_entries = parsed.get("entries", [])
		_recent_ids = parsed.get("recent_ids", [])
		_given_missions = parsed.get("given_missions", [])
	changed.emit()


func _unload() -> void:
	_loaded_user = -999
	_entries = []
	_recent_ids = []
	_given_missions = []
	changed.emit()


func _save() -> void:
	if Global.logged_in_user_id <= 0:
		return
	var f := FileAccess.open(_path(), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"entries": _entries, "recent_ids": _recent_ids, "given_missions": _given_missions}))
