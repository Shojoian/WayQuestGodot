# Scripts/ui/net_permission.gd
# The "Before you sign in" prompt on the login screen: tells the player the game needs internet /
# mobile data (to sign in, register and save XP) and storage on the device (to stay signed in),
# asks Android for any runtime permissions the build declares, and checks that the server can be
# reached. Shown once on phones (and again whenever signing in finds no connection).
#   NetPermission.ask(host, func(ok: bool): ...)      # ok = the server answered
#   NetPermission.check(host, func(ok: bool, message: String): ...)
class_name NetPermission
extends CanvasLayer

signal closed(ok: bool)

const CONSENT_FILE := "user://permissions.cfg"
const CHECK_TIMEOUT := 12.0

var _status: Label
var _allow: Button
var _later: Button
var _busy := false


## True once the player allowed network use on this device.
static func consented() -> bool:
	var cf := ConfigFile.new()
	return cf.load(CONSENT_FILE) == OK and bool(cf.get_value("permissions", "network", false))


static func _save_consent() -> void:
	var cf := ConfigFile.new()
	cf.load(CONSENT_FILE)
	cf.set_value("permissions", "network", true)
	cf.set_value("permissions", "asked_at", int(Time.get_unix_time_from_system()))
	cf.save(CONSENT_FILE)


## Shows the prompt over `host`. `done(ok)` runs when it closes.
static func ask(host: Node, done: Callable = Callable()) -> void:
	if host.get_tree().root.has_node("NetPermission"):
		return
	var p := NetPermission.new()
	p.name = "NetPermission"
	if done.is_valid():
		p.closed.connect(done)
	host.get_tree().root.add_child(p)


## Tries the server once. `done(ok, message)`; message explains a failure in plain words.
static func check(host: Node, done: Callable) -> void:
	var http := HTTPRequest.new()
	http.timeout = CHECK_TIMEOUT
	host.add_child(http)
	http.request_completed.connect(func(result: int, code: int, _h: PackedStringArray, _b: PackedByteArray):
		http.queue_free()
		if result == HTTPRequest.RESULT_SUCCESS and code > 0:
			done.call(true, "Connected")
		else:
			done.call(false, describe_failure(result, code)))
	if http.request(Global.api_base + "/login.php", PackedStringArray(), HTTPClient.METHOD_GET) != OK:
		http.queue_free()
		done.call(false, "No internet connection. Turn on Wi-Fi or mobile data.")


## A network failure in words a player can act on.
static func describe_failure(result: int, code: int) -> String:
	match result:
		HTTPRequest.RESULT_CANT_RESOLVE, HTTPRequest.RESULT_CANT_CONNECT, HTTPRequest.RESULT_CONNECTION_ERROR, HTTPRequest.RESULT_NO_RESPONSE:
			return "No internet connection. Turn on Wi-Fi or mobile data, then try again."
		HTTPRequest.RESULT_TLS_HANDSHAKE_ERROR:
			return "Secure connection failed. Check that the phone's date and time are correct."
		HTTPRequest.RESULT_TIMEOUT:
			return "The server took too long to answer. Try again in a moment."
	if code >= 500:
		return "The server had a problem (%d). Try again later." % code
	if code > 0 and code != 200:
		return "Unexpected server answer (%d). Try again later." % code
	return "Server unreachable. Check your connection and try again."


func _ready() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(20, UITheme.BG, Color(0.0, 0.85, 1.0, 0.6), 24))
	var w := minf(560.0, get_viewport().get_visible_rect().size.x - 32.0)
	card.custom_minimum_size = Vector2(w, 0)
	center.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	card.add_child(v)
	var title := UITheme.label("Before you sign in", 24, UITheme.ACCENT)
	title.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	v.add_child(title)
	var intro := UITheme.label("WayQuest needs a few things to work on this device:", 16, UITheme.TEXT)
	intro.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(intro)
	for row in [["🌐", "Internet / mobile data", "To sign in, create your account and save your XP and quiz scores online."],
			["💾", "Storage on this device", "To keep you signed in and keep your progress if the connection drops."]]:
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 12)
		v.add_child(h)
		h.add_child(UITheme.label(row[0], 28, UITheme.TEXT))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(col)
		var t := UITheme.label(row[1], 17, UITheme.TEXT)
		t.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
		col.add_child(t)
		var d := UITheme.label(row[2], 14, UITheme.MUTED)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		col.add_child(d)
	_status = UITheme.label("", 15, UITheme.MUTED)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(_status)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	v.add_child(row)
	_later = Button.new()
	_later.text = "Not now"
	_later.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_later.custom_minimum_size = Vector2(0, 56)
	UITheme.button(_later, &"secondary", 17)
	_later.pressed.connect(func(): _close(false))
	row.add_child(_later)
	_allow = Button.new()
	_allow.text = "Allow"
	_allow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_allow.custom_minimum_size = Vector2(0, 56)
	UITheme.button(_allow, &"primary", 18)
	_allow.pressed.connect(_on_allow)
	row.add_child(_allow)


func _on_allow() -> void:
	if _busy:
		return
	_busy = true
	Global.play_click()
	_save_consent()
	if OS.get_name() == "Android":
		OS.request_permissions()            # asks for every runtime permission the build declares
	_allow.disabled = true
	_allow.text = "Checking…"
	_status.text = "Checking the connection…"
	_status.add_theme_color_override("font_color", UITheme.MUTED)
	NetPermission.check(self, func(ok: bool, message: String):
		_busy = false
		_allow.disabled = false
		if ok:
			_status.text = "✔  Connected. You can sign in now."
			_status.add_theme_color_override("font_color", UITheme.GOOD)
			await get_tree().create_timer(0.6).timeout
			_close(true)
		else:
			_status.text = message
			_status.add_theme_color_override("font_color", UITheme.BAD)
			_allow.text = "Try again")


func _close(ok: bool) -> void:
	closed.emit(ok)
	queue_free()
