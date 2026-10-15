# Scripts/quiz/quiz_sync_manager.gd
# Autoload "QuizSyncManager": sends earned quiz points to the website backend.
#
# Request (POST, application/x-www-form-urlencoded) to {Global.api_base}{ENDPOINT_PATH}:
#   token        session token (same one the other endpoints use) -- also sent as a Bearer header
#   session_id   unique id of this quiz attempt; the server should ignore repeats (idempotent)
#   points       points earned by this attempt
#   correct      number of correct answers
#   total        number of questions
#   time_seconds how long the attempt took
#   answers      JSON array: [{"id": "hw-001", "chosen": "CPU", "correct": true}, ...]
#                so the server can re-check the score itself instead of trusting `points`
# Expected JSON reply:  {"success": true, "new_total_xp": 1234}      (new_total_xp optional)
#                       {"success": false, "message": "..."}
#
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

const ENDPOINT_PATH := "/quiz_points.php"
const PENDING_FILE := "user://quiz_pending.json"
const REQUEST_TIMEOUT_SECONDS := 20.0
const MAX_ATTEMPTS_PER_SEND := 3
const RETRY_DELAYS := [2.0, 5.0]
## A result the server keeps rejecting is dropped after this many separate send rounds.
const MAX_STORED_ROUNDS := 5

var _pending: Array = []
var _in_flight: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS     # keeps working while the quiz pauses the game
	_load_pending()
	AuthManager.login_succeeded.connect(func(_u): flush_pending())
	# Re-send anything left over from an earlier session once the game is up.
	get_tree().create_timer(3.0).timeout.connect(flush_pending)


## Queue `result` (see quiz_overlay.gd for its fields) and try to send it now.
func submit(result: Dictionary) -> void:
	if String(result.get("session_id", "")) == "":
		result["session_id"] = _new_session_id()
	result["rounds"] = int(result.get("rounds", 0))
	_pending.append(result)
	_save_pending()
	_pump()


## Tries to send everything that is still queued.
func flush_pending() -> void:
	_pump()


func pending_count() -> int:
	return _pending.size()


# ── Sending ─────────────────────────────────────────────────────────────────

func _pump() -> void:
	if _in_flight or _pending.is_empty():
		return
	var result: Dictionary = _pending[0]
	if not AuthManager.is_logged_in():
		sync_failed.emit(result, "You are not signed in. Your points are saved and will sync after you log in.", true)
		return
	_in_flight = true
	result["rounds"] = int(result["rounds"]) + 1
	sync_started.emit(result)
	_send(result, 1)


func _send(result: Dictionary, attempt: int) -> void:
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SECONDS
	http.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(http)
	http.request_completed.connect(_on_completed.bind(result, attempt, http))
	var form := {
		"token": AuthManager.get_token(),
		"session_id": String(result["session_id"]),
		"points": str(int(result.get("points", 0))),
		"correct": str(int(result.get("correct", 0))),
		"total": str(int(result.get("total", 0))),
		"time_seconds": str(snappedf(float(result.get("time_seconds", 0.0)), 0.01)),
		"answers": JSON.stringify(result.get("answers", [])),
	}
	var parts := PackedStringArray()
	for key in form:
		parts.append("%s=%s" % [String(key).uri_encode(), String(form[key]).uri_encode()])
	var err := http.request(
		Global.api_base + ENDPOINT_PATH,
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
		_handle_failure(result, attempt, "Your session has expired. Please log in again.", false)
		return
	if code >= 500:
		_handle_failure(result, attempt, "The server had a problem (%d)." % code, true)
		return
	var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
	if code != 200 or not parsed is Dictionary:
		_handle_failure(result, attempt, "Unexpected server response (%d)." % code, false)
		return
	var data: Dictionary = parsed
	if data.get("success", false) or data.get("duplicate", false):
		_finish_success(result, data)
	else:
		_handle_failure(result, attempt, String(data.get("message", "The server rejected the quiz result.")), false)


func _handle_failure(result: Dictionary, attempt: int, message: String, retryable: bool) -> void:
	if retryable and attempt < MAX_ATTEMPTS_PER_SEND:
		sync_retrying.emit(result, attempt)
		var delay: float = RETRY_DELAYS[mini(attempt - 1, RETRY_DELAYS.size() - 1)]
		get_tree().create_timer(delay).timeout.connect(func(): _send(result, attempt + 1))
		return
	_in_flight = false
	if int(result.get("rounds", 0)) >= MAX_STORED_ROUNDS:
		_pending.erase(result)           # give up on a result the server never accepts
		_save_pending()
		sync_failed.emit(result, message + " This result could not be synced and was discarded.", false)
	else:
		_save_pending()
		sync_failed.emit(result, message + " Your points are saved and will sync later.", true)


func _finish_success(result: Dictionary, response: Dictionary) -> void:
	_in_flight = false
	_pending.erase(result)
	_save_pending()
	QuizHistory.mark_synced(String(result.get("session_id", "")))
	# Keep the in-game XP in step with the server.
	if response.has("new_total_xp"):
		Global.logged_in_xp = int(response["new_total_xp"])
	else:
		Global.logged_in_xp += int(result.get("points", 0))
	sync_succeeded.emit(result, response)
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
		_pending = parsed


func _new_session_id() -> String:
	var bytes := Crypto.new().generate_random_bytes(12)
	return bytes.hex_encode()
