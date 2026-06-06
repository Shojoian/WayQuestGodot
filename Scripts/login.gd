# login.gd
# Handles the WayQuest login screen — login, registration, and token persistence.
extends Control

# ── Scene Paths ───────────────────────────────────────────────────────────────
const SPLASH_SCENE := "res://scenes/splash_screen.tscn"

# ── UI Node Refs ──────────────────────────────────────────────────────────────
@onready var login_panel      : Control     = $LoginPanel
@onready var register_panel   : Control     = $RegisterPanel
@onready var login_field      : LineEdit    = $LoginPanel/PanelCard/VBox/LoginField
@onready var password_field   : LineEdit    = $LoginPanel/PanelCard/VBox/PasswordField
@onready var login_btn        : Button      = $LoginPanel/PanelCard/VBox/LoginBtn
@onready var register_link    : Button      = $LoginPanel/PanelCard/VBox/RegisterLink
@onready var login_status     : Label       = $LoginPanel/PanelCard/VBox/StatusLabel

@onready var reg_fullname     : LineEdit    = $RegisterPanel/PanelCard/VBox/FullNameField
@onready var reg_student_no   : LineEdit    = $RegisterPanel/PanelCard/VBox/StudentNoField
@onready var reg_username     : LineEdit    = $RegisterPanel/PanelCard/VBox/UsernameField
@onready var reg_role_select  : OptionButton= $RegisterPanel/PanelCard/VBox/RoleSelect
@onready var reg_grade        : LineEdit    = $RegisterPanel/PanelCard/VBox/GradeField
@onready var reg_section      : LineEdit    = $RegisterPanel/PanelCard/VBox/SectionField
@onready var reg_password     : LineEdit    = $RegisterPanel/PanelCard/VBox/PasswordField
@onready var reg_confirm_pw   : LineEdit    = $RegisterPanel/PanelCard/VBox/ConfirmPwField
@onready var reg_submit_btn   : Button      = $RegisterPanel/PanelCard/VBox/SubmitBtn
@onready var reg_back_btn     : Button      = $RegisterPanel/PanelCard/VBox/BackBtn
@onready var reg_status       : Label       = $RegisterPanel/PanelCard/VBox/StatusLabel

# HTTPRequest nodes (added in _ready)
var _login_http   : HTTPRequest
var _reg_http     : HTTPRequest

# ── State ─────────────────────────────────────────────────────────────────────
var _is_requesting := false

# ── Role options for register ─────────────────────────────────────────────────
const ROLES := [
	{"label": "Grade 7 Student",    "value": "grade7_student"},
	{"label": "Senior High Student","value": "seniorhigh_student"},
	{"label": "Teacher",            "value": "teacher"},
]

func _ready() -> void:
	Global.register_buttons(self)
	Global.start_music()
	
	# Fade in
	modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(self, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)
	
	# Setup HTTP nodes
	_login_http = HTTPRequest.new()
	add_child(_login_http)
	_login_http.request_completed.connect(_on_login_response)
	
	_reg_http = HTTPRequest.new()
	add_child(_reg_http)
	_reg_http.request_completed.connect(_on_register_response)
	
	# Populate role dropdown
	reg_role_select.clear()
	for r in ROLES:
		reg_role_select.add_item(r["label"])
	
	# Show login panel by default
	login_panel.visible   = true
	register_panel.visible = false
	
	# Check if already logged in (persistent session)
	if Global.is_logged_in():
		_go_to_game()
		return
	
	# Wire up layout for current orientation
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	# Panels resize for portrait/landscape automatically via anchors in the scene
	pass

# ── LOGIN ─────────────────────────────────────────────────────────────────────

func _on_login_btn_pressed() -> void:
	if _is_requesting: return
	var login_str := login_field.text.strip_edges()
	var pw_str    := password_field.text
	
	if login_str.is_empty() or pw_str.is_empty():
		_set_login_status("Please enter your username/student number and password.", true)
		return
	
	_set_login_status("Signing in…", false)
	_is_requesting = true
	login_btn.disabled = true
	
	var body: String = JSON.stringify({"login": login_str, "password": pw_str})
	var headers: PackedStringArray = ["Content-Type: application/json"]
	var err = _login_http.request(
		Global.api_base + "/login.php",
		headers,
		HTTPClient.METHOD_POST,
		body
	)
	if err != OK:
		_set_login_status("Network error. Check your connection.", true)
		_is_requesting = false
		login_btn.disabled = false

func _on_login_response(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_is_requesting = false
	login_btn.disabled = false
	
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_set_login_status("Server unreachable. Check the server URL.", true)
		return
	
	var json = JSON.parse_string(body.get_string_from_utf8())
	if not json is Dictionary:
		_set_login_status("Invalid server response.", true)
		return
	
	if json.get("success", false):
		Global.set_auth_from_json(json)
		_set_login_status("Welcome, " + Global.logged_in_full_name + "!", false)
		await get_tree().create_timer(0.5).timeout
		_go_to_game()
	else:
		_set_login_status(json.get("message", "Login failed."), true)

# ── REGISTER ──────────────────────────────────────────────────────────────────

func _on_register_link_pressed() -> void:
	login_panel.visible    = false
	register_panel.visible = true

func _on_reg_back_btn_pressed() -> void:
	register_panel.visible = false
	login_panel.visible    = true

func _on_reg_submit_btn_pressed() -> void:
	if _is_requesting: return
	
	var full_name   := reg_fullname.text.strip_edges()
	var student_no  := reg_student_no.text.strip_edges()
	var username    := reg_username.text.strip_edges()
	var password    := reg_password.text
	var confirm_pw  := reg_confirm_pw.text
	var role_idx    := reg_role_select.selected
	var grade       := reg_grade.text.strip_edges()
	var section     := reg_section.text.strip_edges()
	
	if full_name.is_empty():
		_set_reg_status("Full name is required.", true); return
	if student_no.is_empty() and username.is_empty():
		_set_reg_status("Student number or username is required.", true); return
	if password.length() < 6:
		_set_reg_status("Password must be at least 6 characters.", true); return
	if password != confirm_pw:
		_set_reg_status("Passwords do not match.", true); return
	
	var role_value: String = ROLES[role_idx]["value"] if role_idx >= 0 else "grade7_student"
	
	_set_reg_status("Creating account…", false)
	_is_requesting = true
	reg_submit_btn.disabled = true
	
	var body: String = JSON.stringify({
		"full_name":      full_name,
		"student_number": student_no,
		"username":       username,
		"password":       password,
		"role":           role_value,
		"grade_level":    grade,
		"section":        section,
	})
	var headers: PackedStringArray = ["Content-Type: application/json"]
	var err = _reg_http.request(
		Global.api_base + "/register.php",
		headers,
		HTTPClient.METHOD_POST,
		body
	)
	if err != OK:
		_set_reg_status("Network error.", true)
		_is_requesting = false
		reg_submit_btn.disabled = false

func _on_register_response(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_is_requesting = false
	reg_submit_btn.disabled = false
	
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		_set_reg_status("Server unreachable.", true); return
	
	var json = JSON.parse_string(body.get_string_from_utf8())
	if not json is Dictionary:
		_set_reg_status("Invalid server response.", true); return
	
	if json.get("success", false):
		_set_reg_status(json.get("message", "Registration successful!"), false)
		await get_tree().create_timer(2.0).timeout
		register_panel.visible = false
		login_panel.visible    = true
	else:
		_set_reg_status(json.get("message", "Registration failed."), true)

# ── Helpers ───────────────────────────────────────────────────────────────────

func _set_login_status(msg: String, is_error: bool) -> void:
	login_status.text = msg
	login_status.add_theme_color_override("font_color",
		Color(1.0, 0.4, 0.4) if is_error else Color(0.5, 1.0, 0.6))

func _set_reg_status(msg: String, is_error: bool) -> void:
	reg_status.text = msg
	reg_status.add_theme_color_override("font_color",
		Color(1.0, 0.4, 0.4) if is_error else Color(0.5, 1.0, 0.6))

func _go_to_game() -> void:
	Global.stop_music()
	get_tree().change_scene_to_file(SPLASH_SCENE)
