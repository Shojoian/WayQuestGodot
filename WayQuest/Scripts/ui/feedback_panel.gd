# Scripts/ui/feedback_panel.gd
# "Feedback & suggestions" box (opened from the "?" button next to the profile on the main menu). The message is kept on the device in
# user://feedback_queue.json and sent to POST <api_base>/feedback.php (token, category, message,
# platform, app_version). If the server is unreachable, or does not have feedback.php yet, the message
# stays queued and is retried the next time the box is opened. See docs/backend/feedback.php.
class_name FeedbackPanel
extends VBoxContainer

const QUEUE_PATH := "user://feedback_queue.json"
const MAX_QUEUE := 20
const MAX_LENGTH := 600
const CATEGORIES := ["Suggestion", "Bug report", "Content / questions", "Praise", "Other"]

var _category: OptionButton
var _text: TextEdit
var _count: Label
var _send: Button
var _status: Label
var _http: HTTPRequest
var _queue: Array = []
var _sending := false


func _ready() -> void:
	add_theme_constant_override("separation", 8)
	var title := UITheme.label("💬  FEEDBACK & SUGGESTIONS", 14, Color(0.8, 0.9, 1, 0.9))
	add_child(title)
	var hint := UITheme.label("Tell us what to improve: a bug, a confusing step, a missing question or an idea.", 12, UITheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(hint)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	add_child(row)
	_category = OptionButton.new()
	for c in CATEGORIES:
		_category.add_item(c)
	_category.custom_minimum_size = Vector2(200, 40)
	_category.focus_mode = Control.FOCUS_NONE
	row.add_child(_category)
	_count = UITheme.label("0 / %d" % MAX_LENGTH, 12, UITheme.MUTED)
	_count.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(_count)

	_text = TextEdit.new()
	_text.placeholder_text = "Write your feedback here…"
	_text.custom_minimum_size = Vector2(0, 110)
	_text.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_text.text_changed.connect(_on_text_changed)
	add_child(_text)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 12)
	add_child(bottom)
	_send = Button.new()
	_send.text = "SEND FEEDBACK"
	_send.custom_minimum_size = Vector2(190, 42)
	_send.focus_mode = Control.FOCUS_NONE
	UITheme.button(_send, &"primary", 14)
	_send.pressed.connect(_on_send_pressed)
	bottom.add_child(_send)
	_status = UITheme.label("", 12, UITheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom.add_child(_status)

	_http = HTTPRequest.new()
	_http.timeout = 12.0
	_http.request_completed.connect(_on_request_completed)
	add_child(_http)

	_load_queue()
	if not _queue.is_empty():
		_status.text = "%d message%s waiting to be sent." % [_queue.size(), "" if _queue.size() == 1 else "s"]
		_flush()


func _on_text_changed() -> void:
	if _text.text.length() > MAX_LENGTH:
		var line := _text.get_caret_line()
		var col := _text.get_caret_column()
		_text.text = _text.text.left(MAX_LENGTH)
		_text.set_caret_line(line)
		_text.set_caret_column(col)
	_count.text = "%d / %d" % [_text.text.length(), MAX_LENGTH]


func _on_send_pressed() -> void:
	var msg := _text.text.strip_edges()
	if msg.length() < 5:
		_set_status("Please write a little more (at least 5 characters).", UITheme.WARN)
		GameAudio.play("error", -8.0)
		return
	if _queue.size() >= MAX_QUEUE:
		_set_status("Too many unsent messages. Connect to the internet to send them first.", UITheme.WARN)
		return
	_queue.append({
		"category": CATEGORIES[_category.selected],
		"message": msg,
		"platform": OS.get_name(),
		"app_version": str(ProjectSettings.get_setting("application/config/version", "1.0")),
		"user_id": Global.logged_in_user_id,
		"created": int(Time.get_unix_time_from_system()),
	})
	_save_queue()
	_text.text = ""
	_count.text = "0 / %d" % MAX_LENGTH
	GameAudio.play("send", -6.0)
	_set_status("Thank you! Sending…", UITheme.GOOD)
	_flush()


func _flush() -> void:
	if _sending or _queue.is_empty() or not is_inside_tree():
		return
	var item: Dictionary = _queue[0]
	var form := "token=%s&category=%s&message=%s&platform=%s&app_version=%s" % [
		Global.auth_token.uri_encode(), String(item["category"]).uri_encode(), String(item["message"]).uri_encode(),
		String(item["platform"]).uri_encode(), String(item["app_version"]).uri_encode()]
	_sending = true
	var err := _http.request(Global.api_base + "/feedback.php", PackedStringArray(["Content-Type: application/x-www-form-urlencoded"]), HTTPClient.METHOD_POST, form)
	if err != OK:
		_sending = false
		_set_status("Saved on this device. It will be sent when you are online.", UITheme.WARN)


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_sending = false
	if result != HTTPRequest.RESULT_SUCCESS:
		_set_status("Saved on this device. It will be sent when you are online.", UITheme.WARN)
		return
	# A missing endpoint answers with an HTML page: do not feed that to the JSON parser.
	var text := body.get_string_from_utf8().strip_edges()
	var parsed: Variant = JSON.parse_string(text) if text.begins_with("{") else null
	if code == 200 and parsed is Dictionary and parsed.get("success", false):
		if not _queue.is_empty():
			_queue.pop_front()
		_save_queue()
		if _queue.is_empty():
			_set_status("Sent. Thank you for helping us improve WayQuest!", UITheme.GOOD)
		else:
			_flush()
	else:
		# 404 = the server has no feedback.php yet; anything else = rejected. Keep it for later.
		_set_status("Saved on this device. The server could not take it yet (%d); we will try again later." % code, UITheme.WARN)


func _set_status(text: String, color: Color) -> void:
	_status.text = text
	_status.add_theme_color_override("font_color", color)


func _load_queue() -> void:
	_queue = []
	if not FileAccess.file_exists(QUEUE_PATH):
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(QUEUE_PATH))
	if parsed is Array:
		_queue = (parsed as Array).filter(func(x): return x is Dictionary and x.has("message"))


func _save_queue() -> void:
	var f := FileAccess.open(QUEUE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_queue))
