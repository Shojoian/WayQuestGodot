# Scripts/AuthManager.gd
# Autoload singleton ("AuthManager") that talks to the WayQuest backend for login and
# registration and keeps the session token.
#
# Routes (unchanged from the original login screen):
#   POST {Global.api_base}/login.php     login, password
#   POST {Global.api_base}/register.php  full_name, student_number, username, password, role,
#                                        grade_level, section
# Both take application/x-www-form-urlencoded and answer JSON: {"success": bool, "message": str, ...}.
# A successful login also returns token, user_id, full_name, role, grade_level, section, xp_points.
#
# The session itself (token + user fields, persisted to user://auth.dat) stays in `Global`
# (Global.auth_token, Global.logged_in_*, Global.is_logged_in()), so the rest of the game
# keeps working exactly as before. AuthManager only performs the requests and reports results
# through signals, so any UI can use it.
extends Node

signal request_started(kind: StringName)                 # &"login" or &"register"
## The server has not answered for a few seconds (free hosting wakes up slowly).
signal request_slow(kind: StringName)
signal login_succeeded(user: Dictionary)
signal login_failed(message: String)
signal register_succeeded(message: String)
signal register_failed(message: String)
signal logged_out

## Seconds before `request_slow` fires.
const SLOW_NOTICE_SECONDS := 4.0
## Free Render instances can take about a minute to wake up.
const REQUEST_TIMEOUT_SECONDS := 60.0
const MIN_PASSWORD_LENGTH := 6

var is_busy: bool = false


# ── Session helpers ─────────────────────────────────────────────────────────

func is_logged_in() -> bool:
	return Global.is_logged_in()


func get_token() -> String:
	return Global.auth_token


## Headers for authenticated requests to other endpoints.
func auth_headers(extra: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	var headers := PackedStringArray()
	if Global.auth_token != "":
		headers.append("Authorization: Bearer " + Global.auth_token)
	headers.append_array(extra)
	return headers


func logout() -> void:
	Global.clear_auth()
	logged_out.emit()


# ── Login / register ────────────────────────────────────────────────────────

## `login` is the username or student number.
func login(login_name: String, password: String) -> void:
	var name_clean := login_name.strip_edges()
	if name_clean.is_empty() or password.is_empty():
		login_failed.emit("Please enter your username/student number and password.")
		return
	_post(&"login", "/login.php", {"login": name_clean, "password": password})


## fields: full_name, student_number, username, password, confirm_password (optional),
## role, grade_level, section. Validated here so every UI gets the same rules.
func register(fields: Dictionary) -> void:
	var full_name := String(fields.get("full_name", "")).strip_edges()
	var student_no := String(fields.get("student_number", "")).strip_edges()
	var username := String(fields.get("username", "")).strip_edges()
	var password := String(fields.get("password", ""))
	if full_name.is_empty():
		register_failed.emit("Full name is required.")
		return
	if student_no.is_empty() and username.is_empty():
		register_failed.emit("Student number or username is required.")
		return
	if password.length() < MIN_PASSWORD_LENGTH:
		register_failed.emit("Password must be at least %d characters." % MIN_PASSWORD_LENGTH)
		return
	if fields.has("confirm_password") and String(fields["confirm_password"]) != password:
		register_failed.emit("Passwords do not match.")
		return
	_post(&"register", "/register.php", {
		"full_name": full_name,
		"student_number": student_no,
		"username": username,
		"password": password,
		"role": String(fields.get("role", "grade7_student")),
		"grade_level": String(fields.get("grade_level", "")).strip_edges(),
		"section": String(fields.get("section", "")).strip_edges(),
	})


# ── Internals ───────────────────────────────────────────────────────────────

func _post(kind: StringName, route: String, form: Dictionary) -> void:
	if is_busy:
		return
	var http := HTTPRequest.new()
	http.timeout = REQUEST_TIMEOUT_SECONDS
	add_child(http)
	http.request_completed.connect(_on_request_completed.bind(kind, http))
	var parts := PackedStringArray()
	for key in form:
		parts.append("%s=%s" % [String(key).uri_encode(), String(form[key]).uri_encode()])
	var err := http.request(
		Global.api_base + route,
		PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]),
		HTTPClient.METHOD_POST,
		"&".join(parts))
	if err != OK:
		http.queue_free()
		_emit_failure(kind, "No internet connection. Turn on Wi-Fi or mobile data, then try again.")
		return
	is_busy = true
	request_started.emit(kind)
	get_tree().create_timer(SLOW_NOTICE_SECONDS).timeout.connect(func():
		if is_busy and is_instance_valid(http):
			request_slow.emit(kind))


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray, kind: StringName, http: HTTPRequest) -> void:
	is_busy = false
	http.queue_free()
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_emit_failure(kind, NetPermission.describe_failure(result, code))
		return
	var json: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not json is Dictionary:
		_emit_failure(kind, "Invalid server response.")
		return
	var data: Dictionary = json
	if not data.get("success", false):
		_emit_failure(kind, String(data.get("message", "Login failed." if kind == &"login" else "Registration failed.")))
		return
	if kind == &"login":
		if String(data.get("token", "")) == "":
			_emit_failure(kind, "Invalid server response (no session token).")
			return
		Global.set_auth_from_json(data)   # stores the token + user fields and persists them
		login_succeeded.emit(data)
	else:
		register_succeeded.emit(String(data.get("message", "Registration successful!")))


func _emit_failure(kind: StringName, message: String) -> void:
	if kind == &"login":
		login_failed.emit(message)
	else:
		register_failed.emit(message)
