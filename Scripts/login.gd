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
	# Apply premium visual design and responsive scroll wrappers
	_enhance_ui_styling()
	
	Global.register_buttons(self)
	Global.start_music()
	
	# Connect button pressed signals programmatically
	if login_btn and not login_btn.pressed.is_connected(_on_login_btn_pressed):
		login_btn.pressed.connect(_on_login_btn_pressed)
	if register_link and not register_link.pressed.is_connected(_on_register_link_pressed):
		register_link.pressed.connect(_on_register_link_pressed)
	if reg_submit_btn and not reg_submit_btn.pressed.is_connected(_on_reg_submit_btn_pressed):
		reg_submit_btn.pressed.connect(_on_reg_submit_btn_pressed)
	if reg_back_btn and not reg_back_btn.pressed.is_connected(_on_reg_back_btn_pressed):
		reg_back_btn.pressed.connect(_on_reg_back_btn_pressed)
		
	# Focus chaining and submission for login text fields
	if login_field and password_field:
		login_field.text_submitted.connect(func(_text): password_field.grab_focus())
		password_field.text_submitted.connect(func(_text): _on_login_btn_pressed())
		
	# Focus chaining and submission for registration text fields
	if reg_fullname and reg_student_no and reg_username and reg_grade and reg_section and reg_password and reg_confirm_pw:
		reg_fullname.text_submitted.connect(func(_text): reg_student_no.grab_focus())
		reg_student_no.text_submitted.connect(func(_text): reg_username.grab_focus())
		reg_username.text_submitted.connect(func(_text): reg_grade.grab_focus())
		reg_grade.text_submitted.connect(func(_text): reg_section.grab_focus())
		reg_section.text_submitted.connect(func(_text): reg_password.grab_focus())
		reg_password.text_submitted.connect(func(_text): reg_confirm_pw.grab_focus())
		reg_confirm_pw.text_submitted.connect(func(_text): _on_reg_submit_btn_pressed())
	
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
	
	# Wire up layout for current orientation and PC window size changes
	Global.orientation_changed.connect(_update_layout)
	get_viewport().size_changed.connect(func(): _update_layout(Global.is_portrait))
	_update_layout(Global.is_portrait)

func _update_layout(is_portrait: bool) -> void:
	var size = get_viewport_rect().size
	var login_card = $LoginPanel/PanelCard
	var reg_card = $RegisterPanel/PanelCard
	
	if not login_card or not reg_card: return
	
	# For login card:
	if size.y < 560:
		login_card.custom_minimum_size.y = size.y - 40
	else:
		login_card.custom_minimum_size.y = 520
	
	if size.x < 460:
		login_card.custom_minimum_size.x = size.x - 40
	else:
		login_card.custom_minimum_size.x = 420
		
	# For register card:
	if size.y < 680:
		reg_card.custom_minimum_size.y = size.y - 40
	else:
		reg_card.custom_minimum_size.y = 640
		
	if size.x < 500:
		reg_card.custom_minimum_size.x = size.x - 40
	else:
		reg_card.custom_minimum_size.x = 460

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
	
	# Render free instances go to sleep after 15m; add wake notice after 4s
	var wake_timer = get_tree().create_timer(4.0)
	wake_timer.timeout.connect(func():
		if _is_requesting:
			_set_login_status("Signing in… (Waking up server, please wait…)", false)
	)
	
	var body: String = "login=" + login_str.uri_encode() + "&password=" + pw_str.uri_encode()
	var headers: PackedStringArray = ["Content-Type: application/x-www-form-urlencoded"]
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
	
	# Render free instances go to sleep after 15m; add wake notice after 4s
	var wake_timer = get_tree().create_timer(4.0)
	wake_timer.timeout.connect(func():
		if _is_requesting:
			_set_reg_status("Creating account… (Waking up server, please wait…)", false)
	)
	
	var body: String = (
		"full_name=" + full_name.uri_encode() +
		"&student_number=" + student_no.uri_encode() +
		"&username=" + username.uri_encode() +
		"&password=" + password.uri_encode() +
		"&role=" + role_value.uri_encode() +
		"&grade_level=" + grade.uri_encode() +
		"&section=" + section.uri_encode()
	)
	var headers: PackedStringArray = ["Content-Type: application/x-www-form-urlencoded"]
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

func _enhance_ui_styling() -> void:
	# 1. Background Gradient
	var bg_rect = get_node_or_null("BG") as ColorRect
	if bg_rect:
		var bg_texture = TextureRect.new()
		bg_texture.name = "BG_Gradient"
		bg_texture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		bg_texture.stretch_mode = TextureRect.STRETCH_SCALE
		
		var grad = Gradient.new()
		grad.colors = [
			Color(0.02, 0.03, 0.08, 1.0), # Deep black-blue
			Color(0.04, 0.08, 0.16, 1.0)  # Tech slate blue
		]
		grad.offsets = [0.0, 1.0]
		
		var grad_tex = GradientTexture2D.new()
		grad_tex.gradient = grad
		grad_tex.fill = GradientTexture2D.FILL_LINEAR
		grad_tex.fill_from = Vector2(0.0, 0.0)
		grad_tex.fill_to = Vector2(1.0, 1.0)
		
		bg_texture.texture = grad_tex
		bg_rect.add_child(bg_texture)
	
	# Wrap VBoxes in ScrollContainers for mobile responsiveness
	_wrap_in_scroll($LoginPanel/PanelCard)
	_wrap_in_scroll($RegisterPanel/PanelCard)
	
	# 2. Card Styles
	var card_style = StyleBoxFlat.new()
	card_style.bg_color = Color(0.04, 0.06, 0.1, 0.85) # Glassmorphic dark
	card_style.border_width_left = 2
	card_style.border_width_top = 2
	card_style.border_width_right = 2
	card_style.border_width_bottom = 2
	card_style.border_color = Color(0.0, 0.85, 1.0, 0.7) # Glowing tech cyan
	card_style.corner_radius_top_left = 16
	card_style.corner_radius_top_right = 16
	card_style.corner_radius_bottom_left = 16
	card_style.corner_radius_bottom_right = 16
	card_style.shadow_color = Color(0.0, 0.85, 1.0, 0.1)
	card_style.shadow_size = 25
	card_style.content_margin_left = 24
	card_style.content_margin_top = 24
	card_style.content_margin_right = 24
	card_style.content_margin_bottom = 24
	
	$LoginPanel/PanelCard.add_theme_stylebox_override("panel", card_style)
	$RegisterPanel/PanelCard.add_theme_stylebox_override("panel", card_style)
	
	# 3. LineEdit Styles
	var le_style = StyleBoxFlat.new()
	le_style.bg_color = Color(0.02, 0.03, 0.05, 0.8)
	le_style.border_width_bottom = 2
	le_style.border_color = Color(0.2, 0.3, 0.4, 0.5)
	le_style.corner_radius_top_left = 6
	le_style.corner_radius_top_right = 6
	le_style.content_margin_left = 12
	le_style.content_margin_top = 10
	le_style.content_margin_right = 12
	le_style.content_margin_bottom = 10
	
	var le_focus = le_style.duplicate() as StyleBoxFlat
	le_focus.border_color = Color(0.0, 0.85, 1.0, 0.9) # Glowing cyan focus border
	
	var fields = [login_field, password_field, reg_fullname, reg_student_no, reg_username, reg_grade, reg_section, reg_password, reg_confirm_pw]
	for field in fields:
		if field:
			field.add_theme_stylebox_override("normal", le_style)
			field.add_theme_stylebox_override("focus", le_focus)
			field.add_theme_color_override("font_color", Color.WHITE)
			field.add_theme_color_override("placeholder_color", Color(0.5, 0.6, 0.7, 0.5))
			field.add_theme_font_size_override("font_size", 13)
			
	# 4. Button Styles
	var make_btn_style = func(bg: Color, border: Color) -> StyleBoxFlat:
		var s = StyleBoxFlat.new()
		s.bg_color = bg
		s.border_width_left = 2
		s.border_width_top = 2
		s.border_width_right = 2
		s.border_width_bottom = 2
		s.border_color = border
		s.corner_radius_top_left = 8
		s.corner_radius_top_right = 8
		s.corner_radius_bottom_left = 8
		s.corner_radius_bottom_right = 8
		s.content_margin_left = 16
		s.content_margin_top = 10
		s.content_margin_right = 16
		s.content_margin_bottom = 10
		return s
		
	var primary_normal = make_btn_style.call(Color(0.08, 0.35, 0.2, 0.95), Color(0.0, 1.0, 0.5, 0.9)) # Neon green cyber
	var primary_hover = make_btn_style.call(Color(0.12, 0.5, 0.28, 0.95), Color(0.0, 1.0, 0.6, 0.95))
	
	login_btn.add_theme_stylebox_override("normal", primary_normal)
	login_btn.add_theme_stylebox_override("hover", primary_hover)
	login_btn.add_theme_stylebox_override("pressed", primary_hover)
	login_btn.add_theme_color_override("font_color", Color.WHITE)
	login_btn.add_theme_font_size_override("font_size", 14)
	
	reg_submit_btn.add_theme_stylebox_override("normal", primary_normal)
	reg_submit_btn.add_theme_stylebox_override("hover", primary_hover)
	reg_submit_btn.add_theme_stylebox_override("pressed", primary_hover)
	reg_submit_btn.add_theme_color_override("font_color", Color.WHITE)
	reg_submit_btn.add_theme_font_size_override("font_size", 14)
	
	# Flat Link buttons
	var link_normal = StyleBoxEmpty.new()
	register_link.add_theme_stylebox_override("normal", link_normal)
	register_link.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	register_link.add_theme_color_override("font_hover_color", Color.WHITE)
	register_link.add_theme_color_override("font_pressed_color", Color(0.0, 0.6, 0.8))
	register_link.add_theme_font_size_override("font_size", 13)
	
	reg_back_btn.add_theme_stylebox_override("normal", link_normal)
	reg_back_btn.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	reg_back_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	reg_back_btn.add_theme_color_override("font_pressed_color", Color(0.5, 0.6, 0.7))
	reg_back_btn.add_theme_font_size_override("font_size", 13)
	
	# OptionButton
	var ob_style = make_btn_style.call(Color(0.02, 0.03, 0.05, 0.8), Color(0.2, 0.3, 0.4, 0.5))
	reg_role_select.add_theme_stylebox_override("normal", ob_style)
	reg_role_select.add_theme_stylebox_override("hover", ob_style)
	reg_role_select.add_theme_stylebox_override("pressed", ob_style)
	reg_role_select.add_theme_color_override("font_color", Color.WHITE)
	reg_role_select.add_theme_font_size_override("font_size", 13)
	
	# 5. Label Typography & Aesthetics
	# Find and style all child labels inside PanelCards
	_style_child_labels(self)

func _wrap_in_scroll(panel_card: PanelContainer) -> void:
	if not panel_card: return
	var vbox = panel_card.get_node_or_null("VBox")
	if not vbox: return
	
	var scroll = ScrollContainer.new()
	scroll.name = "PanelScroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	panel_card.remove_child(vbox)
	panel_card.add_child(scroll)
	scroll.add_child(vbox)
	
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	# Add spacing to elements inside the vbox
	vbox.add_theme_constant_override("separation", 12)

func _style_child_labels(node: Node) -> void:
	if node is Label:
		var name = node.name.to_lower()
		if "title" in name:
			node.add_theme_font_size_override("font_size", 24)
			node.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
		elif "subtitle" in name:
			node.add_theme_font_size_override("font_size", 13)
			node.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
		elif "status" in name:
			node.add_theme_font_size_override("font_size", 13)
		else:
			# Normal field labels
			node.add_theme_font_size_override("font_size", 12)
			node.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9, 0.85))
			
	for child in node.get_children():
		_style_child_labels(child)
