# Scripts/quiz/quiz_sync_manager.gd
# Autoload "QuizSyncManager": sends finished quizzes and random-quest jobs to the website backend
# through its existing grading endpoint, the same one the class quizzes use:
#
#   POST {Global.api_base}/quiz_submit.php   (application/x-www-form-urlencoded)
#     token         the session token from login
#     quiz_id       the bank quiz (see docs/backend/seed_quiz_bank.sql: 900100.. bank, 900300.. jobs)
#     answers       JSON {"<question_id>": "A".."D", ...}: the letter the player picked
#     time_seconds  how long it took
#   Reply: {"success": true, "score": 3, "total": 3, "exp_earned": 30, "new_total_xp": 1234}
#
# The server grades the answers and adds the XP itself; the game only shows what it answers.
# Offline / failure behaviour: a result is saved to user://quiz_pending.json before it is sent,
# retried a couple of times, and if the server still cannot be reached it stays queued and is
# re-sent on the next quiz, after the next login, or when flush_pending() is called. The game is
# never blocked on the network: the overlay resumes the game on success *or* failure.
extends Node

signal sync_started(result: Dictionary)
signal sync_retrying(result: Dictionary, attempt: int)
signal sync_succeeded(result: Dictionary, response: Dictionary)
## `queued` is true when the result was saved and will be retried later.
signal sync_failed(result: Dictionary, message: String, queued: bool)
## An activity (PC Assembly, RJ45 Crimping, OS Installation, quests) was logged by exp_log.php.
signal activity_synced(quest_type: String, response: Dictionary)

const ACTIVITY_PATH := "/exp_log.php"

const ENDPOINT_PATH := "/quiz_submit.php"
const PENDING_FILE := "user://quiz_pending.json"
const REQUEST_TIMEOUT_SECONDS := 12.0
const MAX_ATTEMPTS_PER_SEND := 3
const RETRY_DELAYS := [2.0, 5.0]
## A result the server keeps rejecting is dropped after this many separate send rounds.
const MAX_STORED_ROUNDS := 5
## A job with a "target" (see _top_up) is never sent more often than this.
const MAX_TOP_UP_SENDS := 5

var _pending: Array = []
var _in_flight: bool = false
## Results that already failed during the current flush. They are skipped until the next flush so
## one result the server rejects can never block the ones queued behind it.
var _tried_this_round: Array = []
## A quiz sent as several results (one per bank quiz): its parts' scores add up here until all are in.
var _parents: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # keeps working while the quiz pauses the game
	_load_pending()
	AuthManager.login_succeeded.connect(func(_u): flush_pending())
	Global.mission_completed.connect(_on_coc_mission_completed)
	# Re-send anything left over from an earlier session once the game is up.
	get_tree().create_timer(3.0).timeout.connect(flush_pending)
	# Keep trying in the background while anything is waiting (a lost connection comes back).
	var t := Timer.new()
	t.wait_time = 90.0
	t.autostart = true
	t.process_mode = Node.PROCESS_MODE_ALWAYS
	t.timeout.connect(func():
		if not _pending.is_empty() and not _in_flight:
			flush_pending())
	add_child(t)


## Queue `result` (see quiz_overlay.gd for its fields) and try to send it now.
## The server grades one quiz per request. A post-mission quiz mixes questions of several bank
## quizzes (each bank question is its own quiz), so each quiz's answers are sent as their own result;
## the overlay is told once, with the summed score, when all of them are in.
func submit(result: Dictionary) -> void:
	if String(result.get("session_id", "")) == "":
		result["session_id"] = _new_session_id()
	result["rounds"] = int(result.get("rounds", 0))
	var groups := {}
	for a in result.get("answers", []):
		var gid := int(a.get("quiz_id", result.get("quiz_id", 0)))
		if not groups.has(gid):
			groups[gid] = []
		groups[gid].append(a)
	if groups.size() <= 1:
		_pending.append(result)
	else:
		var parent := String(result["session_id"])
		_parents[parent] = {"left": groups.size(), "score": 0, "total": 0, "exp": 0}
		var i := 0
		for gid in groups:
			var part := result.duplicate(true)
			part["session_id"] = "%s-%d" % [parent, i]
			part["parent"] = parent
			part["quiz_id"] = gid
			part["answers"] = groups[gid]
			part["total"] = (groups[gid] as Array).size()
			part["correct"] = (groups[gid] as Array).filter(func(x): return x.get("correct", false)).size()
			part["time_seconds"] = float(result.get("time_seconds", 0.0)) / groups.size()
			_pending.append(part)
			i += 1
	_save_pending()
	_pump()


## Queues a finished activity for exp_log.php (the server works out the XP from the time) and
## sends it now. Like quizzes, it survives being offline and is re-sent later.
func submit_activity(quest_type: String, time_seconds: float) -> void:
	if not AuthManager.is_logged_in():
		return
	_pending.append({
		"kind": "activity",
		"quest_type": quest_type,
		"time_seconds": time_seconds,
		"user_id": Global.logged_in_user_id,
		"session_id": _new_session_id(),
		"rounds": 0,
	})
	_save_pending()
	_pump()


func _on_coc_mission_completed(quest_id: int) -> void:
	if not AuthManager.is_logged_in() or Global.is_free_build or Global.practice_mode:
		return
	var is_coc := (quest_id >= 11 and quest_id <= 16) or (quest_id >= 21 and quest_id <= 25) or (quest_id >= 31 and quest_id <= 39) or (quest_id >= 41 and quest_id <= 49)
	if not is_coc:
		return
	var elapsed_s := 0.0
	if Global.coc_mission_started_ms > 0:
		elapsed_s = maxf(1.0, (Time.get_ticks_msec() - Global.coc_mission_started_ms) / 1000.0)
	var coc_label := "COC %d.%d" % [int(quest_id / 10), quest_id % 10]
	submit_activity(coc_label, elapsed_s)


## Tries to send everything that is still queued.
func flush_pending() -> void:
	_tried_this_round.clear()
	_pump()


## Results waiting for the signed-in player (other accounts' results on this device are not counted).
func pending_count() -> int:
	return pending_for_current_user().size()


func pending_for_current_user() -> Array:
	return _pending.filter(func(r): return _belongs_to_current(r))


## Why a queued result has not been sent yet ("" when it simply has not been tried).
func last_error(result: Dictionary) -> String:
	return String(result.get("last_error", ""))


## Removes a queued result for good (the player chose to discard it).
func discard(session_id: String) -> void:
	for r in _pending:
		if String(r.get("session_id", "")) == session_id:
			_pending.erase(r)
			_save_pending()
			return


func _belongs_to_current(r: Dictionary) -> bool:
	var owner := int(r.get("user_id", 0))
	return owner == 0 or owner == Global.logged_in_user_id


# ── Sending ─────────────────────────────────────────────────────────────────

func _pump() -> void:
	if _in_flight or _pending.is_empty():
		return
	# A queue can hold results of another account that used this device: only send the current
	# player's, keep the others for when they sign in.
	var result: Dictionary = {}
	for r in _pending:
		if _tried_this_round.has(String(r.get("session_id", ""))):
			continue
		if _belongs_to_current(r) or not AuthManager.is_logged_in():
			result = r
			break
	if result.is_empty():
		return
	if not AuthManager.is_logged_in():
		sync_failed.emit(result, "You are not signed in. Your points are saved and will sync after you log in.", true)
		return
	_in_flight = true
	sync_started.emit(result)
	_send(result, 1)


func _send(result: Dictionary, attempt: int) -> void:
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SECONDS
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(http)
	http.request_completed.connect(_on_completed.bind(result, attempt, http))
	if String(result.get("kind", "")) == "activity":
		_post(http, ACTIVITY_PATH, {
			"token": AuthManager.get_token(),
			"quest_type": String(result.get("quest_type", "")),
			"time_seconds": str(snappedf(float(result.get("time_seconds", 0.0)), 0.001)),
		}, result, attempt)
		return
	var quiz_id := int(result.get("quiz_id", 0))
	var picked := {}
	for a in result.get("answers", []):
		if int(a.get("db_id", 0)) > 0 and String(a.get("letter", "")) != "":
			picked[str(int(a["db_id"]))] = String(a["letter"])
	if quiz_id <= 0 or picked.is_empty():
		http.queue_free()
		_discard(result, "This quiz has no online copy, so its points could not be sent.")
		return
	_post(http, ENDPOINT_PATH, {
		"token": AuthManager.get_token(),
		"quiz_id": str(quiz_id),
		"answers": JSON.stringify(picked),
		"time_seconds": str(snappedf(float(result.get("time_seconds", 0.0)), 0.01)),
	}, result, attempt)


func _post(http: HTTPRequest, path: String, form: Dictionary, result: Dictionary, attempt: int) -> void:
	var parts := PackedStringArray()
	for key in form:
		parts.append("%s=%s" % [String(key).uri_encode(), String(form[key]).uri_encode()])
	var err := http.request(
		Global.api_base + path,
		PackedStringArray([
			"Content-Type: application/x-www-form-urlencoded",
			"Authorization: Bearer " + AuthManager.get_token(),
		]),
		HTTPClient.METHOD_POST,
		"&".join(parts))
	if err != OK:
		http.queue_free()
		_handle_failure(result, attempt, "Could not start the network request.", true)


func _on_completed(net_result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, result: Dictionary, attempt: int, http: HTTPRequest) -> void:
	http.queue_free()
	if net_result != HTTPRequest.RESULT_SUCCESS:
		_handle_failure(result, attempt, "Could not reach the server.", true)
		return
	if code == 401 or code == 403:
		_auth_failure(result)
		return
	if code >= 500:
		_handle_failure(result, attempt, "The server had a problem (%d)." % code, true)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if code != 200 or not parsed is Dictionary:
		_handle_failure(result, attempt, "Unexpected server response (%d)." % code, false)
		return
	var data: Dictionary = parsed
	print("[QuizSync] %s reply: %s" % [_describe(result), body.get_string_from_utf8().left(300)])
	if data.get("success", false) or data.get("duplicate", false):
		if String(result.get("kind", "")) == "activity":
			_finish_activity(result, data)
		else:
			_finish_success(result, data)
		return
	var msg := String(data.get("message", "The server rejected the result."))
	if msg.to_lower().contains("token"):
		_auth_failure(result)          # expired session: keep everything until the player signs in again
		return
	if int(result.get("paid", 0)) > 0:
		print("[QuizSync] %s: no more top-ups (%s)" % [_describe(result), msg])
		_close_top_up(result)          # the job was paid already: keep that, do not try again
		return
	if msg.to_lower().contains("not found"):
		msg += " (the online quiz bank is not set up yet: import docs/backend/seed_quiz_bank.sql)"
	print("[QuizSync] rejected: ", msg)
	# Only a real rejection counts towards dropping a result; being offline never does.
	result["rounds"] = int(result.get("rounds", 0)) + 1
	_handle_failure(result, attempt, msg, false)


func _describe(result: Dictionary) -> String:
	if String(result.get("kind", "")) == "activity":
		return "activity '%s'" % String(result.get("quest_type", ""))
	return "quiz_id=%s" % str(result.get("quiz_id", ""))


## The server no longer accepts the session token. Nothing is dropped: the queue waits for the
## next login (login_succeeded flushes it).
func _auth_failure(result: Dictionary) -> void:
	_in_flight = false
	result["last_error"] = "Session expired: sign in again."
	_save_pending()
	sync_failed.emit(result, "Your session has expired. Sign in again; your points are saved and will be sent then.", true)


func _finish_activity(result: Dictionary, response: Dictionary) -> void:
	_in_flight = false
	_pending.erase(result)
	_save_pending()
	if response.has("new_total_xp"):
		Global.logged_in_xp = int(response["new_total_xp"])
		Global._save_auth()
	activity_synced.emit(String(result.get("quest_type", "")), response)
	_pump()


## Drops a result that can never be sent (no online copy of its quiz) instead of retrying forever.
func _discard(result: Dictionary, message: String) -> void:
	_in_flight = false
	_pending.erase(result)
	_save_pending()
	sync_failed.emit(result, message, false)
	_pump()


func _handle_failure(result: Dictionary, attempt: int, message: String, retryable: bool) -> void:
	if retryable and attempt < MAX_ATTEMPTS_PER_SEND:
		sync_retrying.emit(result, attempt)
		var delay: float = RETRY_DELAYS[mini(attempt - 1, RETRY_DELAYS.size() - 1)]
		get_tree().create_timer(delay).timeout.connect(func(): _send(result, attempt + 1))
		return
	_in_flight = false
	result["last_error"] = message
	_tried_this_round.append(String(result.get("session_id", "")))
	if int(result.get("rounds", 0)) >= MAX_STORED_ROUNDS:
		_pending.erase(result)           # give up on a result the server never accepts
		_save_pending()
		sync_failed.emit(result, message + " This result could not be synced and was discarded.", false)
	else:
		_save_pending()
		sync_failed.emit(result, message + " Your points are saved and will sync later.", true)
	# A connection problem will hit every result the same way, so stop; a rejection of this one
	# result must not hold back the others.
	if not retryable:
		_pump()


## Random Quest's real repairs are worth more than the XP the website's database has for them until
## docs/backend/update_random_quests.sql is run there. Their result says what the job is worth ("target").
## The server pays every right answer, so the same result is sent again while that brings the total closer
## to the target. Once the database has the new XP the first reply pays it all and nothing is repeated.
## True when the result goes out once more. "paid" and "sends" are saved with it, so this goes on after a
## lost connection or a restart.
func _top_up(result: Dictionary, response: Dictionary) -> bool:
	var target := int(result.get("target", 0))
	if target <= 0 or not response.has("exp_earned"):
		return false
	var pay := int(response["exp_earned"])
	var paid := int(result.get("paid", 0)) + pay
	var sends := int(result.get("sends", 0)) + 1
	result["paid"] = paid
	result["sends"] = sends
	if pay <= 0 or sends >= MAX_TOP_UP_SENDS or (target - paid) * 2 < pay:
		response["exp_earned"] = paid      # done: the profile shows one job with all its XP
		return false
	if response.has("new_total_xp"):
		Global.logged_in_xp = int(response["new_total_xp"])
		Global._save_auth()
	_in_flight = false
	result["rounds"] = 0
	_save_pending()
	_pump()
	return true


## The server took the job but refuses to take it again: what it paid so far is the result.
func _close_top_up(result: Dictionary) -> void:
	result.erase("target")
	_finish_success(result, {"success": true, "exp_earned": int(result["paid"]), "score": int(result.get("correct", 0)),
			"total": int(result.get("total", 0)), "new_total_xp": Global.logged_in_xp})


func _finish_success(result: Dictionary, response: Dictionary) -> void:
	if _top_up(result, response):
		return
	_in_flight = false
	_tried_this_round.erase(String(result.get("session_id", "")))
	_pending.erase(result)
	_save_pending()
	# The server graded it: show its XP and score, and keep the in-game XP in step with it.
	var earned := int(response.get("exp_earned", result.get("points", 0)))
	var score := int(response.get("score", result.get("correct", 0)))
	var total := int(response.get("total", result.get("total", 0)))
	result["points"] = earned
	if response.has("new_total_xp"):
		Global.logged_in_xp = int(response["new_total_xp"])
	else:
		Global.logged_in_xp += earned
	Global._save_auth()
	var parent := String(result.get("parent", ""))
	if parent == "":
		QuizHistory.apply_server_result(String(result.get("session_id", "")), earned, score, total)
		sync_succeeded.emit(result, response)
	elif _parents.has(parent):              # one part of a mixed quiz: report the whole quiz when all are in
		var p: Dictionary = _parents[parent]
		p["left"] = int(p["left"]) - 1
		p["score"] = int(p["score"]) + score
		p["total"] = int(p["total"]) + total
		p["exp"] = int(p["exp"]) + earned
		if int(p["left"]) <= 0:
			_parents.erase(parent)
			QuizHistory.apply_server_result(parent, int(p["exp"]), int(p["score"]), int(p["total"]))
			sync_succeeded.emit({"session_id": parent}, {"success": true, "score": p["score"], "total": p["total"],
					"exp_earned": p["exp"], "new_total_xp": Global.logged_in_xp})
	_pump()                              # send the next queued result, if any


# ── Offline queue ───────────────────────────────────────────────────────────

func _save_pending() -> void:
	var f := FileAccess.open(PENDING_FILE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_pending))


func _load_pending() -> void:
	if not FileAccess.file_exists(PENDING_FILE):
		return
	var f := FileAccess.open(PENDING_FILE, FileAccess.READ)
	if f == null:
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Array:
		# Results saved by the old build (no quiz_id, sent to the removed quiz_points.php) can never
		# be graded by the server: drop them instead of showing them as "waiting" forever.
		_pending = (parsed as Array).filter(func(r): return r is Dictionary and (String(r.get("kind", "")) == "activity" or int(r.get("quiz_id", 0)) > 0))
		if _pending.size() != (parsed as Array).size():
			print("[QuizSync] dropped %d old-format results" % ((parsed as Array).size() - _pending.size()))
			_save_pending()


func _new_session_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(12)
	return bytes.hex_encode()
