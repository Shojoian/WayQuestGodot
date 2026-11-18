class_name FeedbackPanel
extends PanelContainer

## FeedbackPanel
## Modal form that POSTs user feedback/suggestions to submit_feedback.php.

const CATEGORIES := ["Suggestion", "Wrong map / route info", "Bug / problem", "Other"]
const MAX_LEN := 1000

var wayfinder: Node   # Optional: supplies current_node_id / nodes_data for context

var _category: OptionButton
var _rating := 0
var _star_btns: Array[Button] = []
var _message: TextEdit
var _status: Label
var _submit: Button
var _http: HTTPRequest

func open() -> void:
	_message.text = ""
	_set_rating(0)
	_category.select(0)
	_status.text = ""
	_submit.disabled = false
	visible = true
	_message.grab_focus()

func close() -> void:
	visible = false

func _submit_pressed() -> void:
	var msg := _message.text.strip_edges()
	if msg == "":
		_status.text = "⚠ Please write your feedback first."
		return
	if msg.length() > MAX_LEN:
		_status.text = "⚠ Too long (%d letters at most)." % MAX_LEN
		return
	var node_id := -1
	var location := ""
	if wayfinder:
		node_id = wayfinder.current_node_id
		location = str(wayfinder.nodes_data.get(node_id, {}).get("display_name", ""))
	var body := JSON.stringify({
		"category": CATEGORIES[_category.selected],
		"rating": _rating,
		"message": msg,
		"node_id": node_id,
		"location": location,
		"player_name": Global.player_name,
		"platform": OS.get_name(),
	})
	_submit.disabled = true
	_status.text = "Sending..."
	var err := _http.request(Global.api_base_url + "submit_feedback.php",
		["Content-Type: application/json"], HTTPClient.METHOD_POST, body)
	if err != OK:
		_on_done(0, 0, [], PackedByteArray())

func _on_done(_result: int, code: int, _h: PackedStringArray, _body: PackedByteArray) -> void:
	if code == 200:
		_status.text = "✅ Thank you! Your feedback was sent."
		get_tree().create_timer(1.5).timeout.connect(close)
	else:
		_status.text = "⚠ Could not send (%d). Check your connection and try again." % code
		_submit.disabled = false

func _set_rating(r: int) -> void:
	_rating = r
	for i in _star_btns.size():
		_star_btns[i].text = "★" if i < r else "☆"


# --- UI ---

func _ready() -> void:
	visible = false
	set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	custom_minimum_size = Vector2(540, 0)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	grow_vertical = Control.GROW_DIRECTION_BOTH

	# added straight under a CanvasLayer, so the theme must be set here
	theme = preload("res://ui/wayquest_theme.tres")
	theme_type_variation = &"Card"

	_http = HTTPRequest.new()
	add_child(_http)
	_http.request_completed.connect(_on_done)

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	add_child(v)

	var title := Label.new()
	title.text = "Feedback & Suggestions"
	title.theme_type_variation = &"HeadingSM"
	v.add_child(title)

	_category = OptionButton.new()
	_category.custom_minimum_size.y = 64
	for c in CATEGORIES:
		_category.add_item(c)
	v.add_child(_category)

	var stars := HBoxContainer.new()
	var rate_lbl := Label.new()
	rate_lbl.text = "Rating"
	rate_lbl.theme_type_variation = &"BodyMuted"
	stars.add_child(rate_lbl)
	for i in 5:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(56, 56)
		b.add_theme_font_size_override("font_size", 32)
		for state in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, Color("fbbf24"))
		b.pressed.connect(_set_rating.bind(i + 1))
		stars.add_child(b)
		_star_btns.append(b)
	v.add_child(stars)

	_message = TextEdit.new()
	_message.placeholder_text = "Tell us what to improve, or report a wrong route/location..."
	_message.custom_minimum_size = Vector2(0, 180)
	_message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	var field := StyleBoxFlat.new()
	field.bg_color = Color("1e293b")
	field.border_color = Color("334155")
	field.set_border_width_all(2)
	field.set_corner_radius_all(22)
	field.set_content_margin_all(16)
	_message.add_theme_stylebox_override("normal", field)
	var field_focus := field.duplicate() as StyleBoxFlat
	field_focus.border_color = Color("4ade80")
	_message.add_theme_stylebox_override("focus", field_focus)
	_message.add_theme_color_override("caret_color", Color("4ade80"))
	_message.add_theme_color_override("font_placeholder_color", Color("94a3b8"))
	v.add_child(_message)

	_status = Label.new()
	_status.theme_type_variation = &"Caption"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(_status)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var cancel := Button.new()
	cancel.text = "Cancel"
	cancel.theme_type_variation = &"GhostButton"
	cancel.custom_minimum_size = Vector2(0, 68)
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(close)
	row.add_child(cancel)
	_submit = Button.new()
	_submit.theme_type_variation = &"PrimaryButton"
	_submit.custom_minimum_size = Vector2(0, 68)
	_submit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_submit.text = "Send"
	_submit.pressed.connect(_submit_pressed)
	row.add_child(_submit)
	v.add_child(row)

	Global.register_buttons(self)
	_set_rating(0)
