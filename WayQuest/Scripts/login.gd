# login.gd
# Handles the WayQuest login screen — login, registration, and token persistence.
extends Control

# ── Scene Paths ───────────────────────────────────────────────────────────────
const SPLASH_SCENE := "res://scenes/splash_screen.tscn"
const BOLD_FONT := preload("res://assets/ui/font_bold.tres")

# ── UI Node Refs ──────────────────────────────────────────────────────────────
@onready var login_panel      : Control     = $LoginPanel
@onready var register_panel   : Control     = $RegisterPanel
@onready var login_field      : LineEdit    = $LoginPanel/PanelCard/VBox/LoginField
@onready var password_field   : LineEdit    = $LoginPanel/PanelCard/VBox/PasswordField
@onready var login_btn        : Button      = $LoginPanel/PanelCard/VBox/LoginBtn
@onready var register_link    : Button      = $LoginPanel/PanelCard/VBox/RegisterLink
@onready var login_status     : Label       = $LoginPanel/PanelCard/VBox/StatusLabel
@onready var title_logo       : TextureRect = $TitleLogo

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

# ── State ─────────────────────────────────────────────────────────────────────
var _is_requesting := false
## Phones and tablets: bigger text and tap targets, the keyboard pushes the form up.
var _touch := false
var _net_label: Label
var _kb_px := 0.0

# ── Role options for register ─────────────────────────────────────────────────
const ROLES := [
	{"label": "Grade 7 Student",    "value": "grade7_student"},
	{"label": "Senior High Student","value": "seniorhigh_student"},
]

func _ready() -> void:
	# Hide BG ColorRect so the 3D panorama environment is visible
	var bg = get_node_or_null("BG")
	if bg:
		bg.visible = false



	_touch = Global.is_mobile or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	# Apply premium visual design and responsive scroll wrappers
	_enhance_ui_styling()
	_add_show_password(password_field)
	_add_show_password(reg_password, reg_confirm_pw)
	_add_net_status()
	if Global.mobile_ui:
		_phone_style()

	Global.register_buttons(self)
	Global.start_music()

	# Setup hover micro-animations
	_setup_micro_animations()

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

	# Network requests live in the AuthManager autoload; this screen only reacts to its signals.
	AuthManager.login_succeeded.connect(_on_login_succeeded)
	AuthManager.login_failed.connect(_on_login_failed)
	AuthManager.register_succeeded.connect(_on_register_succeeded)
	AuthManager.register_failed.connect(_on_register_failed)
	AuthManager.request_slow.connect(_on_request_slow)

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
	# Phones: ask once for internet / storage before the first sign-in, then check the connection.
	if _touch and not NetPermission.consented():
		NetPermission.ask(self, func(_ok: bool): _refresh_net())
	else:
		_refresh_net()


## The on-screen keyboard covers the bottom of the screen: the form moves up above it and the
## focused field scrolls into view.
func _process(_delta: float) -> void:
	if not _touch:
		return
	var kb := float(DisplayServer.virtual_keyboard_get_height())
	if absf(kb - _kb_px) < 1.0:
		return
	_kb_px = kb
	var win_h := float(DisplayServer.window_get_size().y)
	var kb_vp := kb * get_viewport_rect().size.y / maxf(win_h, 1.0)
	for panel in [login_panel, register_panel]:
		panel.offset_bottom = -kb_vp
	_update_layout(Global.is_portrait)
	var f := get_viewport().gui_get_focus_owner()
	if f:
		var sc := _scroll_of(f)
		if sc:
			sc.call_deferred("ensure_control_visible", f)


func _scroll_of(n: Node) -> ScrollContainer:
	while n:
		if n is ScrollContainer:
			return n
		n = n.get_parent()
	return null


## "Show password" under a password field (easier than typing blind on a phone keyboard).
func _add_show_password(field: LineEdit, also: LineEdit = null) -> void:
	if field == null:
		return
	var cb := CheckBox.new()
	cb.text = "Show password"
	cb.focus_mode = Control.FOCUS_NONE
	cb.add_theme_font_size_override("font_size", 16 if _touch else 13)
	cb.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9, 0.9))
	cb.custom_minimum_size = Vector2(0, 44 if _touch else 28)
	cb.toggled.connect(func(on: bool):
		field.secret = not on
		if also:
			also.secret = not on)
	var target := also if also else field
	target.get_parent().add_child(cb)
	target.get_parent().move_child(cb, target.get_index() + 1)
	field.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD
	if also:
		also.virtual_keyboard_type = LineEdit.KEYBOARD_TYPE_PASSWORD


## A small connection line under the sign-in button: online, or what to do when offline.
func _add_net_status() -> void:
	var vbox := login_status.get_parent()
	_net_label = Label.new()
	_net_label.name = "NetLabel"
	_net_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_net_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_net_label.add_theme_font_size_override("font_size", 15 if _touch else 12)
	vbox.add_child(_net_label)


func _refresh_net() -> void:
	if _net_label == null:
		return
	_net_label.text = "●  Checking connection…"
	_net_label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
	NetPermission.check(self, func(ok: bool, message: String):
		if not is_instance_valid(_net_label):
			return
		_net_label.text = "●  Online" if ok else "●  " + message
		_net_label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if ok else Color(1.0, 0.55, 0.45)))

func _update_layout(is_portrait: bool) -> void:
	var size = get_viewport_rect().size
	# Since PanelCard may be wrapped in outer VBoxContainer for registration, find dynamically
	var login_card = $LoginPanel.find_child("PanelCard", true, false)
	var reg_card = $RegisterPanel.find_child("PanelCard", true, false)

	if not login_card or not reg_card: return

	var kb_vp: float = _kb_px * size.y / maxf(float(DisplayServer.window_get_size().y), 1.0)
	# Touch screens in landscape are short: a small logo at the very top, the form right under it.
	var logo_h: float = (64.0 if _touch else 90.0) if not is_portrait else 140.0
	var logo_top: float = (6.0 if _touch else 95.0) if not is_portrait else 130.0
	var top: float = logo_top + logo_h + 6.0
	if _touch and kb_vp > 1.0:
		top = 8.0                                         # keyboard up: all the room goes to the form
	# Phones with the bigger UI (MobileUI), sideways and no keyboard: logo on the left, the form on
	# the right with the whole height, so Sign In is on screen without scrolling.
	var side: bool = Global.mobile_ui != null and not is_portrait and kb_vp <= 1.0
	if side:
		top = 8.0
		logo_h = 130.0
	var avail: float = size.y - top - 12.0 - kb_vp
	# Each card is as tall as its content, but never taller than the room left (then it scrolls).
	for card in [login_card, reg_card]:
		var inner := (card as Control).find_child("VBox", true, false) as Control
		var content: float = (inner.get_combined_minimum_size().y if inner else 300.0) + 52.0
		card.custom_minimum_size.y = clampf(minf(content, avail), 160.0, 900.0)
	var card_w: float = 520.0 if _touch else 420.0
	login_card.custom_minimum_size.x = minf(card_w, size.x - 32)
	var reg_w: float = 560.0 if _touch else 460.0
	reg_card.custom_minimum_size.x = minf(reg_w, size.x - 32)
	if side:
		var room: float = size.x * 0.58 - 32.0          # the right-hand part of the screen
		login_card.custom_minimum_size.x = minf(card_w, room)
		reg_card.custom_minimum_size.x = minf(reg_w, room)
	for panel in [login_panel, register_panel]:
		panel.offset_top = top
		panel.anchor_left = 0.42 if side else 0.0
	if title_logo:
		var logo_w: float = logo_h * 2.4
		title_logo.anchor_left = 0.21 if side else 0.5
		title_logo.anchor_right = title_logo.anchor_left
		title_logo.offset_left = -logo_w / 2
		title_logo.offset_right = logo_w / 2
		title_logo.offset_top = (size.y - logo_h) * 0.5 if side else logo_top
		title_logo.offset_bottom = title_logo.offset_top + logo_h
		title_logo.visible = not (_touch and kb_vp > 1.0)




# ── LOGIN ─────────────────────────────────────────────────────────────────────

func _on_login_btn_pressed() -> void:
	if _is_requesting: return
	var login_str := login_field.text.strip_edges()
	var pw_str    := password_field.text

	if login_str.is_empty() or pw_str.is_empty():
		_set_login_status("Please enter your username/student number and password.", true)
		return
	if _touch and not NetPermission.consented():
		NetPermission.ask(self, func(ok: bool):
			_refresh_net()
			if ok:
				_on_login_btn_pressed())
		return
	DisplayServer.virtual_keyboard_hide()

	_set_login_status("Signing in…", false)
	_start_status_pulse(login_status)
	_is_requesting = true
	login_btn.disabled = true
	AuthManager.login(login_str, pw_str)

func _on_login_succeeded(_user: Dictionary) -> void:
	_stop_status_pulse()
	_is_requesting = false
	login_btn.disabled = false
	_set_login_status("Welcome, " + Global.logged_in_full_name + "!", false)
	# Only now does the game continue; the session is already stored by AuthManager.
	if is_inside_tree() and get_tree():
		await get_tree().create_timer(0.5).timeout
	if is_inside_tree():
		_go_to_game()

func _on_login_failed(message: String) -> void:
	_stop_status_pulse()
	_is_requesting = false
	login_btn.disabled = false
	_set_login_status(message, true)
	_refresh_net()

# Free Render instances sleep after 15 minutes; tell the user why it is slow.
func _on_request_slow(kind: StringName) -> void:
	if kind == &"login" and _is_requesting:
		_set_login_status("Signing in… (Waking up server, please wait…)", false)
	elif kind == &"register" and _is_requesting:
		_set_reg_status("Creating account… (Waking up server, please wait…)", false)

# ── REGISTER ──────────────────────────────────────────────────────────────────

func _on_register_link_pressed() -> void:
	login_panel.visible    = false
	register_panel.visible = true

func _on_reg_back_btn_pressed() -> void:
	register_panel.visible = false
	login_panel.visible    = true

func _on_reg_submit_btn_pressed() -> void:
	if _is_requesting: return

	var role_idx    := reg_role_select.selected
	var role_value: String = ROLES[role_idx]["value"] if role_idx >= 0 else "grade7_student"

	if _touch and not NetPermission.consented():
		NetPermission.ask(self, func(ok: bool):
			_refresh_net()
			if ok:
				_on_reg_submit_btn_pressed())
		return
	DisplayServer.virtual_keyboard_hide()
	_set_reg_status("Creating account…", false)
	_start_status_pulse(reg_status)
	_is_requesting = true
	reg_submit_btn.disabled = true
	# AuthManager validates the fields (name, id/username, password length and match).
	AuthManager.register({
		"full_name": reg_fullname.text,
		"student_number": reg_student_no.text,
		"username": reg_username.text,
		"password": reg_password.text,
		"confirm_password": reg_confirm_pw.text,
		"role": role_value,
		"grade_level": reg_grade.text,
		"section": reg_section.text,
	})

func _on_register_succeeded(message: String) -> void:
	_stop_status_pulse()
	_is_requesting = false
	reg_submit_btn.disabled = false
	_set_reg_status(message, false)
	if is_inside_tree():
		await get_tree().create_timer(2.0).timeout
	if is_inside_tree():
		register_panel.visible = false
		login_panel.visible    = true

func _on_register_failed(message: String) -> void:
	_stop_status_pulse()
	_is_requesting = false
	reg_submit_btn.disabled = false
	_set_reg_status(message, true)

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
	Global.change_scene_smooth(SPLASH_SCENE, 0.4, 0.4)

## Phones: the sign-in and register cards drawn like the mobile UI concept: cyan-edged card, white
## heading, blue Sign In, plain-text link to the other form.
func _phone_style() -> void:
	for card in [$LoginPanel.find_child("PanelCard", true, false), $RegisterPanel.find_child("PanelCard", true, false)]:
		if card:
			(card as Control).add_theme_stylebox_override("panel", PhoneStyle.card(22))
	for lbl_name in ["SubtitleLabel", "TitleLabel"]:
		for panel in [$LoginPanel, $RegisterPanel]:
			var l := panel.find_child(lbl_name, true, false) as Label
			if l:
				l.add_theme_font_override("font", PhoneStyle.font(800))
				l.add_theme_font_size_override("font_size", 22)
				l.add_theme_color_override("font_color", PhoneStyle.TEXT)
				l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var sub := $LoginPanel.find_child("SubtitleLabel", true, false) as Label
	if sub:
		sub.text = "Sign in"
	for b in [login_btn, reg_submit_btn]:
		if b:
			PhoneStyle.button(b, &"primary", 18)
			b.custom_minimum_size.y = 56
	for b in [register_link, reg_back_btn]:
		if b:
			PhoneStyle.button(b, &"ghost", 16)
	if register_link:
		register_link.text = "Create an account"


func _enhance_ui_styling() -> void:
	# Wrap VBoxes in ScrollContainers for mobile responsiveness
	# (Only wrap RegisterPanel since LoginPanel fits easily and doesn't need to scroll)
	_wrap_in_scroll($RegisterPanel/PanelCard)
	_wrap_in_scroll($LoginPanel/PanelCard)          # (phones in landscape are short)
	var fs := 18 if _touch else 14                  # field text
	var tap := 56.0 if _touch else 42.0             # field / button height

	# 2. Card Styles (matching Main Menu StyleBoxFlat_glass)
	var card_style = StyleBoxFlat.new()
	card_style.bg_color = Color(0.04, 0.08, 0.18, 0.82)
	card_style.border_width_left = 1
	card_style.border_width_top = 1
	card_style.border_width_right = 1
	card_style.border_width_bottom = 1
	card_style.border_color = Color(0.25, 0.5, 1.0, 0.35)
	card_style.corner_radius_top_left = 18
	card_style.corner_radius_top_right = 18
	card_style.corner_radius_bottom_left = 18
	card_style.corner_radius_bottom_right = 18
	card_style.shadow_color = Color(0, 0, 0.05, 0.6)
	card_style.shadow_size = 24
	card_style.content_margin_left = 28
	card_style.content_margin_top = 24
	card_style.content_margin_right = 28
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
	le_style.content_margin_top = 12 # Increased padding
	le_style.content_margin_right = 12
	le_style.content_margin_bottom = 12 # Increased padding

	var le_focus = le_style.duplicate() as StyleBoxFlat
	le_focus.border_color = Color("64ffda") # Glowing teal focus border
	le_focus.shadow_color = Color("64ffda", 0.25)
	le_focus.shadow_size = 6

	var fields = [login_field, password_field, reg_fullname, reg_student_no, reg_username, reg_grade, reg_section, reg_password, reg_confirm_pw]
	for field in fields:
		if field:
			field.add_theme_stylebox_override("normal", le_style)
			field.add_theme_stylebox_override("focus", le_focus)
			field.add_theme_color_override("font_color", Color.WHITE)
			field.add_theme_color_override("placeholder_color", Color("64ffda", 0.50)) # Glowing teal contrast placeholder
			field.add_theme_font_size_override("font_size", fs)
			field.custom_minimum_size.y = tap
			field.caret_blink = true

	# 4. Button Styles (matching Main Menu button styleboxes)
	var make_btn_style = func(bg: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
		var s = StyleBoxFlat.new()
		s.bg_color = bg
		s.border_width_left = border_width
		s.border_width_top = border_width
		s.border_width_right = border_width
		s.border_width_bottom = border_width
		s.border_color = border
		s.corner_radius_top_left = 10
		s.corner_radius_top_right = 10
		s.corner_radius_bottom_left = 10
		s.corner_radius_bottom_right = 10
		s.content_margin_left = 24
		s.content_margin_top = 14
		s.content_margin_right = 24
		s.content_margin_bottom = 14
		return s

	var primary_normal = make_btn_style.call(Color(0.1, 0.18, 0.35, 0.78), Color(0.35, 0.6, 1.0, 0.45), 1)
	var primary_hover = make_btn_style.call(Color(0.18, 0.38, 0.9, 0.92), Color(0.55, 0.78, 1.0, 0.9), 2)
	primary_hover.shadow_color = Color(0.15, 0.45, 1.0, 0.35)
	primary_hover.shadow_size = 8
	var primary_pressed = make_btn_style.call(Color(0.08, 0.15, 0.45, 0.95), Color(0.25, 0.5, 1.0, 0.45), 1)

	login_btn.add_theme_stylebox_override("normal", primary_normal)
	login_btn.add_theme_stylebox_override("hover", primary_hover)
	login_btn.add_theme_stylebox_override("pressed", primary_pressed)
	login_btn.add_theme_color_override("font_color", Color.WHITE)
	login_btn.add_theme_font_override("font", BOLD_FONT) # Bold font
	login_btn.add_theme_font_size_override("font_size", 20 if _touch else 17) # Larger CTA size
	login_btn.custom_minimum_size.y = tap + 4

	reg_submit_btn.add_theme_stylebox_override("normal", primary_normal)
	reg_submit_btn.add_theme_stylebox_override("hover", primary_hover)
	reg_submit_btn.add_theme_stylebox_override("pressed", primary_pressed)
	reg_submit_btn.add_theme_color_override("font_color", Color.WHITE)
	reg_submit_btn.add_theme_font_override("font", BOLD_FONT) # Bold font
	reg_submit_btn.add_theme_font_size_override("font_size", 20 if _touch else 17) # Larger CTA size
	reg_submit_btn.custom_minimum_size.y = tap + 4

	# Flat Link buttons
	var link_normal = StyleBoxEmpty.new()
	register_link.add_theme_stylebox_override("normal", link_normal)
	register_link.add_theme_color_override("font_color", Color(0.35, 0.6, 1.0))
	register_link.add_theme_color_override("font_hover_color", Color.WHITE)
	register_link.add_theme_color_override("font_pressed_color", Color(0.18, 0.38, 0.9))
	register_link.add_theme_font_size_override("font_size", 17 if _touch else 13)
	register_link.custom_minimum_size.y = 48 if _touch else 30

	reg_back_btn.add_theme_stylebox_override("normal", link_normal)
	reg_back_btn.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	reg_back_btn.add_theme_color_override("font_hover_color", Color.WHITE)
	reg_back_btn.add_theme_color_override("font_pressed_color", Color(0.5, 0.6, 0.7))
	reg_back_btn.add_theme_font_size_override("font_size", 17 if _touch else 13)
	reg_back_btn.custom_minimum_size.y = 48 if _touch else 30

	# OptionButton
	var ob_style = make_btn_style.call(Color(0.02, 0.03, 0.05, 0.8), Color(0.2, 0.3, 0.4, 0.5), 1)
	reg_role_select.add_theme_stylebox_override("normal", ob_style)
	reg_role_select.add_theme_stylebox_override("hover", ob_style)
	reg_role_select.add_theme_stylebox_override("pressed", ob_style)
	reg_role_select.add_theme_color_override("font_color", Color.WHITE)
	reg_role_select.add_theme_font_size_override("font_size", fs)
	reg_role_select.custom_minimum_size.y = tap
	reg_role_select.get_popup().add_theme_font_size_override("font_size", fs)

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

	# Add a bottom spacer to prevent text/button clipping on rounded corners
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 16)
	vbox.add_child(spacer)

func _style_child_labels(node: Node) -> void:
	if node is Label:
		var name = node.name.to_lower()
		if "title" in name:
			node.add_theme_font_size_override("font_size", 28 if _touch else 24)
			node.add_theme_color_override("font_color", Color(0.35, 0.6, 1.0))
		elif "subtitle" in name:
			node.add_theme_font_size_override("font_size", 17 if _touch else 13)
			node.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9, 0.8))
		elif "status" in name:
			node.add_theme_font_size_override("font_size", 16 if _touch else 13)
			node.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		else:
			# Normal field labels
			node.add_theme_font_size_override("font_size", 16 if _touch else 12)
			node.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9, 0.85))

	for child in node.get_children():
		_style_child_labels(child)

# ── Micro-interactions & Status Pulsing ────────────────────────────────────────

var _status_tween: Tween = null

func _setup_micro_animations() -> void:
	var buttons = [login_btn, register_link, reg_submit_btn, reg_back_btn]
	for btn in buttons:
		if btn:
			if not btn.mouse_entered.is_connected(_on_button_hover):
				btn.mouse_entered.connect(_on_button_hover.bind(btn))
			if not btn.mouse_exited.is_connected(_on_button_unhover):
				btn.mouse_exited.connect(_on_button_unhover.bind(btn))
			if not btn.button_down.is_connected(_on_button_down.bind(btn)):
				btn.button_down.connect(_on_button_down.bind(btn))
			if not btn.button_up.is_connected(_on_button_up.bind(btn)):
				btn.button_up.connect(_on_button_up.bind(btn))

func _on_button_hover(btn: Button) -> void:
	btn.pivot_offset = btn.size / 2
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_button_unhover(btn: Button) -> void:
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)

func _on_button_down(btn: Button) -> void:
	btn.pivot_offset = btn.size / 2
	var tween = create_tween()
	tween.tween_property(btn, "scale", Vector2(0.95, 0.95), 0.08).set_trans(Tween.TRANS_SINE)

func _on_button_up(btn: Button) -> void:
	var tween = create_tween()
	var target_scale = Vector2(1.05, 1.05) if btn.get_global_rect().has_point(btn.get_global_mouse_position()) else Vector2(1.0, 1.0)
	tween.tween_property(btn, "scale", target_scale, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _start_status_pulse(label: Label) -> void:
	_stop_status_pulse()
	if not label: return
	label.modulate.a = 1.0
	_status_tween = create_tween().set_loops()
	_status_tween.tween_property(label, "modulate:a", 0.4, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_status_tween.tween_property(label, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_status_pulse() -> void:
	if _status_tween and _status_tween.is_valid():
		_status_tween.kill()
	_status_tween = null
	if login_status:
		login_status.modulate.a = 1.0
	if reg_status:
		reg_status.modulate.a = 1.0
