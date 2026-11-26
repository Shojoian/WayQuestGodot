# Scripts/coc1/Coc16Testing.gd
# COC 1.6 (System Testing & Turnover), played on the finished PC's desktop:
#   - WaysStress: CPU, memory, disk and integrated GPU stress tests with live readings (the thermal
#     paste is required in COC 1.1, so a correctly built PC passes them all).
#   - Device Test, done the way a technician checks a new PC: a test drive in every USB port, the left
#     and right speaker, a full-screen colour test, typing and clicking, and a ping typed in a prompt.
#   - Job Report: the completion report, filled in from the work that was done; wrong entries turn red.
#     Signing and submitting it completes the mission.
# Task Progress and the completion window use the COC 1.5 look. COC_BaseScript creates this node for
# quest 16 and calls setup(); no other mission or mode loads it.
extends Node

const STRESS := [
	["cpu", "CPU", "Intel Core i7-12700K: full load on all 20 threads"],
	["ram", "Memory", "Checking the memory modules for errors, instability, or hardware failure"],
	["disk", "Disk", "120 GB SSD: sequential read and write, drive temperature"],
	["gpu", "GPU", "Integrated GPU (Intel UHD Graphics 770): 3D render load"],
]
const DEVICES := [
	["usb", "USB ports", "Plug the test flash drive into every port"],
	["audio", "Speakers", "Play the left and right test tone"],
	["monitor", "Monitor", "Full-screen colour test for dead pixels"],
	["input", "Keyboard & mouse", "Type the test word and click the targets"],
	["network", "Network", "Ping the gateway in a command prompt"],
]
const USB_PORTS := ["Front USB 1", "Front USB 2", "Rear USB 1", "Rear USB 2"]
const TYPE_WORD := "WAYSTEST"
const GATEWAY := "192.168.0.1"
## Report sections: [title, [key, label, options...]...]; the first option is the empty choice.
const REPORT_SECTIONS := [
	["Unit details", [
		["cpu", "Processor", "- select -", "Intel Core i3-10100", "Intel Core i7-12700K", "WaysCore i5"],
		["ram", "Memory", "- select -", "8 GB", "16 GB (2 × 8 GB DDR4)", "32 GB"],
		["storage", "Storage", "- select -", "500 GB HDD", "256 GB SSD", "120 GB SSD + 1 TB HDD"],
		["gpu", "Graphics", "- select -", "NVIDIA GeForce RTX 3060", "Integrated (Intel UHD Graphics 770)", "AMD Radeon RX 6600"],
		["os", "Operating system", "- select -", "WaysOS 10 Home (32-bit)", "WaysOS 10 Pro (64-bit)", "Linux"],
	]],
	["Test results", [
		["stress", "Stress tests", "- select -", "PASS: all 4 tests", "FAIL: some tests"],
		["devices", "Device tests", "- select -", "All devices passed", "Some devices failed"],
		["problem", "Problems found", "- select -", "None", "CPU overheated", "RAM errors"],
	]],
]
const SOFTWARE := ["GPU driver", "LAN driver", "Audio driver update", "WaysOffice", "WinArchiver", "System updates"]
const EXPECTED := {
	"cpu": "Intel Core i7-12700K",
	"ram": "16 GB (2 × 8 GB DDR4)",
	"storage": "120 GB SSD + 1 TB HDD",
	"gpu": "Integrated (Intel UHD Graphics 770)",
	"os": "WaysOS 10 Pro (64-bit)",
	"stress": "PASS: all 4 tests",
	"devices": "All devices passed",
	"problem": "None",
}

var stress_pass := {"cpu": false, "ram": false, "disk": false, "gpu": false}
var device_pass := {"usb": false, "audio": false, "monitor": false, "input": false, "network": false}
var report_done := false

var _host: Node = null
var _layer: CanvasLayer = null
var _root: Control = null
var _tracker_rows: Array[Label] = []
var _running := false


func setup(host: Node) -> void:
	_host = host
	_build_desktop.call_deferred()


func stress_done() -> bool:
	return stress_pass.values().all(func(v): return v)


func devices_done() -> bool:
	return device_pass.values().all(func(v): return v)


func expected_report() -> Dictionary:
	return EXPECTED


# ------------------------------------------------------------------------------
# Desktop (MAIN SCREEN.png already has the taskbar)
# ------------------------------------------------------------------------------

func _build_desktop() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_layer = CanvasLayer.new()
	_layer.name = "Coc16Desktop"
	_layer.layer = 100
	_host.add_child(_layer)
	# The host treats this like the other mission monitors (no mouse capture on clicks).
	_host._monitor_overlay = _layer
	_host.pc2_monitor_overlay = _layer
	_root = Control.new()
	_root.name = "PC2MonitorRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_root)
	var wall := TextureRect.new()
	wall.texture = load("res://assets/Screens/MAIN SCREEN.png")
	wall.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wall.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wall.stretch_mode = TextureRect.STRETCH_SCALE
	_root.add_child(wall)
	if wall.texture:
		_host._apply_screen_texture_to_main_pc_3d(wall.texture)

	var icons := VBoxContainer.new()
	icons.offset_left = 30
	icons.offset_top = 60
	icons.add_theme_constant_override("separation", 24)
	_root.add_child(icons)
	for entry in [["WaysStress", "res://assets/installer_icon.png", _open_stress],
			["Device Test", "res://assets/network_icon.png", _open_devices],
			["Job Report", "res://assets/TOOLS/JobReportIcon.png", _open_report]]:
		var icon: Button = _host._create_pc2_desktop_icon(entry[0], entry[1])
		icons.add_child(icon)
		icon.pressed.connect(entry[2])
	_build_tracker()


## Task Progress in the COC 1.5 style: icon boxes that turn green with a tick.
func _build_tracker() -> void:
	var panel := PanelContainer.new()
	panel.name = "TaskProgressTracker"
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -370
	panel.offset_right = -15
	panel.offset_top = 55
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.07, 0.16, 0.96)
	style.border_color = Color(0.3, 0.45, 0.7, 0.5)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", style)
	_root.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	var header := Label.new()
	header.text = "🎯 Task Progress — COC 1.6"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	v.add_child(header)
	for i in 4:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var box := PanelContainer.new()
		box.custom_minimum_size = Vector2(30, 30)
		row.add_child(box)
		var tick := Label.new()
		tick.name = "IconLabel"
		tick.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tick.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tick.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		tick.add_theme_font_size_override("font_size", 14)
		box.add_child(tick)
		var lbl := Label.new()
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		row.add_child(lbl)
		v.add_child(row)
		_tracker_rows.append(lbl)
	_refresh_tracker()


func row_states() -> Array:
	return [stress_done(), devices_done(), report_done, report_done]


func _refresh_tracker() -> void:
	var texts := [
		"Run the CPU, Memory, Disk & GPU Stress Tests (%d/4)" % stress_pass.values().count(true),
		"Test the USB, Speakers, Monitor, Input & Network (%d/5)" % device_pass.values().count(true),
		"Fill In the Job Completion Report",
		"Sign & Submit the Report (Turnover)",
	]
	var states := row_states()
	for i in _tracker_rows.size():
		var lbl := _tracker_rows[i]
		var done: bool = states[i]
		lbl.text = texts[i]
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if done else Color(0.85, 0.88, 0.92))
		var box := lbl.get_parent().get_child(0) as PanelContainer
		(box.get_node("IconLabel") as Label).text = "✓" if done else ""
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.18, 0.25, 0.22, 0.9) if done else Color(0.2, 0.22, 0.26, 0.9)
		sb.border_color = Color(0.3, 0.9, 0.4) if done else Color(0.4, 0.45, 0.5)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(4)
		box.add_theme_stylebox_override("panel", sb)


# ------------------------------------------------------------------------------
# WaysStress
# ------------------------------------------------------------------------------

func _open_stress() -> void:
	var win := _window("COC16_WaysStress", "🔥 WaysStress — System Stability Test", Vector2(660, 400))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("Run each test. A part passes when it stays stable and within its safe temperature."))
	for t in STRESS:
		var row := HBoxContainer.new()
		row.name = "Row_" + t[0]
		row.add_theme_constant_override("separation", 10)
		body.add_child(row)
		var info := VBoxContainer.new()
		info.custom_minimum_size.x = 250
		info.add_child(_text(t[1], 13, Color.WHITE))
		var sub := _text(t[2], 11, Color(0.7, 0.8, 0.9))
		sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		sub.custom_minimum_size.x = 250
		info.add_child(sub)
		row.add_child(info)
		var bar := ProgressBar.new()
		bar.name = "Bar"
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.custom_minimum_size.y = 18
		row.add_child(bar)
		var result := _text("PASS" if stress_pass[t[0]] else "not run", 12, UITheme.GOOD if stress_pass[t[0]] else UITheme.MUTED)
		result.name = "Result"
		result.custom_minimum_size.x = 170
		result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(result)
		var run := _button(" Run ")
		run.name = "Run"
		row.add_child(run)
		run.pressed.connect(_run_stress.bind(t[0], row))


## A test runs about 2.4 seconds with live readings, then passes.
func _run_stress(kind: String, row: HBoxContainer) -> void:
	if _running:
		return
	_running = true
	var bar := row.get_node("Bar") as ProgressBar
	var result := row.get_node("Result") as Label
	bar.value = 0.0
	var steps := 20
	for i in steps:
		await get_tree().create_timer(0.12).timeout
		if not is_instance_valid(bar):
			_running = false
			return
		var f := float(i + 1) / steps
		bar.value = f * 100.0
		result.add_theme_color_override("font_color", UITheme.WARN)
		match kind:
			"cpu": result.text = "%d °C · 100%% load · 4.7 GHz" % int(lerpf(38.0, 71.0, f))
			"ram": result.text = "Pass %d/4 · %d MB checked · 0 errors" % [mini(4, int(f * 4.0) + 1), int(f * 16384.0)]
			"disk": result.text = "Read %d MB/s · Write %d MB/s · %d °C" % [int(lerpf(380.0, 520.0, f)), int(lerpf(300.0, 480.0, f)), int(lerpf(33.0, 41.0, f))]
			"gpu": result.text = "%d °C · 100%% load · 60 fps" % int(lerpf(40.0, 64.0, f))
	stress_pass[kind] = true
	var final: String = {
		"cpu": "PASS: peak 71 °C, stable",
		"ram": "PASS: 16384 MB, 0 errors",
		"disk": "PASS: read 520 MB/s, write 480 MB/s, 41 °C",
		"gpu": "PASS: peak 64 °C, no artefacts",
	}[kind]
	result.text = final
	result.add_theme_color_override("font_color", UITheme.GOOD)
	GameAudio.play("tick", -8.0)
	_running = false
	_refresh_tracker()


# ------------------------------------------------------------------------------
# Device Test
# ------------------------------------------------------------------------------

func _open_devices() -> void:
	if not stress_done():
		_host._say_finish_first(_tracker_rows[0].text)
		return
	var win := _window("COC16_DeviceTest", "🧪 Device Test", Vector2(600, 420))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("Test each device the way you would on a customer's PC. Open a test, follow the steps."))
	for d in DEVICES:
		var row := HBoxContainer.new()
		row.name = "Dev_" + d[0]
		row.add_theme_constant_override("separation", 10)
		body.add_child(row)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(_text(d[1], 13, Color.WHITE))
		info.add_child(_text(d[2], 11, Color(0.7, 0.8, 0.9)))
		row.add_child(info)
		var res := _text("✓ PASS" if device_pass[d[0]] else "", 12, UITheme.GOOD)
		res.name = "Result"
		res.custom_minimum_size.x = 80
		row.add_child(res)
		var open := _button(" Open test ")
		open.name = "Test"
		row.add_child(open)
		open.pressed.connect(_open_device_test.bind(d[0]))


func _open_device_test(kind: String) -> void:
	match kind:
		"usb": _test_usb()
		"audio": _test_audio()
		"monitor": _test_monitor()
		"input": _test_input()
		"network": _test_network()


func _pass_device(kind: String) -> void:
	device_pass[kind] = true
	GameAudio.play("success", -10.0)
	var list := _root.get_node_or_null("COC16_DeviceTest")
	if list:
		var res := list.find_child("Dev_" + kind, true, false).get_node("Result") as Label
		res.text = "✓ PASS"
	_refresh_tracker()


## USB: plug the test drive into each port in turn; the PC reports it as E:.
func _test_usb() -> void:
	var win := _window("COC16_TestUSB", "USB ports — test flash drive", Vector2(460, 300))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("Plug the test drive into each port. Every port must detect it."))
	var found := {}
	for port in USB_PORTS:
		var row := HBoxContainer.new()
		body.add_child(row)
		var lbl := _text(port, 13)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var state := _text("empty", 12, UITheme.MUTED)
		state.custom_minimum_size.x = 170
		row.add_child(state)
		var plug := _button(" Plug in ")
		plug.name = "Plug_" + port.replace(" ", "")
		row.add_child(plug)
		plug.pressed.connect(func():
			plug.disabled = true
			state.text = "detecting..."
			await get_tree().create_timer(0.5).timeout
			if not is_instance_valid(state):
				return      # the window was closed meanwhile
			state.text = "✓ USB drive (E:) found"
			state.add_theme_color_override("font_color", UITheme.GOOD)
			GameAudio.play("tick", -8.0)
			GameAudio.vibrate(120)      # phones: a buzz for each port that finds the drive (Debug 2)
			found[port] = true
			if found.size() == USB_PORTS.size():
				_pass_device("usb")
		)


## Speakers: play each channel, then confirm both were heard.
func _test_audio() -> void:
	var win := _window("COC16_TestAudio", "Sound — speaker test", Vector2(460, 250))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("Play each channel and listen to the matching speaker."))
	var played := {}
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var ask := HBoxContainer.new()
	ask.visible = false
	body.add_child(ask)
	for side in ["Left", "Right"]:
		var b := _button(" ▶ %s speaker " % side)
		b.name = "Play" + side
		row.add_child(b)
		b.pressed.connect(func():
			GameAudio.play("notify", -4.0, 0.9 if side == "Left" else 1.1)
			played[side] = true
			if played.size() == 2:
				ask.visible = true
		)
	var q := _text("Did you hear the tone from both speakers?", 12, UITheme.WARN)
	q.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ask.add_child(q)
	var yes := _button(" Yes ")
	yes.name = "Yes"
	ask.add_child(yes)
	var no := _button(" No ")
	no.name = "No"
	ask.add_child(no)
	var hint := _note("")
	body.add_child(hint)
	yes.pressed.connect(func():
		win.queue_free()
		_pass_device("audio")
	)
	no.pressed.connect(func(): hint.text = "Check the speaker cable and the volume, then play both channels again.")


## Monitor: red, green, blue, white and black fill the screen; then the player reports what they saw.
func _test_monitor() -> void:
	var screen := ColorRect.new()
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.add_child(screen)
	for c in [Color.RED, Color.GREEN, Color.BLUE, Color.WHITE, Color.BLACK]:
		screen.color = c
		await get_tree().create_timer(0.6).timeout
	screen.queue_free()
	var win := _window("COC16_TestMonitor", "Monitor — dead pixel test", Vector2(460, 210))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("Did every colour fill the whole screen evenly, with no dead or stuck pixels?"))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	body.add_child(row)
	var yes := _button(" Yes, no dead pixels ")
	yes.name = "Yes"
	row.add_child(yes)
	var again := _button(" Show the colours again ")
	row.add_child(again)
	yes.pressed.connect(func():
		win.queue_free()
		_pass_device("monitor")
	)
	again.pressed.connect(func():
		win.queue_free()
		_test_monitor()
	)


## Keyboard & mouse: type the word, then click the three targets.
func _test_input() -> void:
	var win := _window("COC16_TestInput", "Keyboard & mouse test", Vector2(500, 330))
	var body := win.get_meta("body") as VBoxContainer
	body.add_child(_note("1. Type %s with the keyboard.   2. Click each target with the mouse." % TYPE_WORD))
	var field := LineEdit.new()
	field.name = "TypeField"
	field.placeholder_text = "Type " + TYPE_WORD
	body.add_child(field)
	var key_ok := _text("", 12, UITheme.GOOD)
	body.add_child(key_ok)
	var targets := HBoxContainer.new()
	targets.add_theme_constant_override("separation", 30)
	targets.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(targets)
	var clicked := {}
	var done := [false, false]
	var check := func():
		if done[0] and done[1]:
			win.queue_free()
			_pass_device("input")
	field.text_changed.connect(func(t: String):
		if t.strip_edges().to_upper() == TYPE_WORD:
			key_ok.text = "✓ Keyboard OK"
			done[0] = true
			check.call()
	)
	for i in 3:
		var t := _button("  ◎  ")
		t.name = "Target%d" % i
		t.custom_minimum_size = Vector2(70, 50)
		targets.add_child(t)
		t.pressed.connect(func():
			t.text = "  ✓  "
			t.disabled = true
			clicked[i] = true
			if clicked.size() == 3:
				done[1] = true
				check.call()
		)


## Network: the WaysOS Command Prompt, the same console as the other missions' PCs. ipconfig shows the
## gateway; a ping to it with four replies passes the test. Other addresses time out like on a real LAN.
func _test_network() -> void:
	var prompt := "C:\\Users\\%s>" % _host._coc1_user_name()
	var win := _window("COC16_TestNetwork", " Command Prompt ", Vector2(620, 380))
	var body := win.get_meta("body") as VBoxContainer
	var out := TextEdit.new()
	out.name = "Output"
	out.editable = false
	out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	out.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	out.add_theme_color_override("font_readonly_color", Color(0.85, 0.9, 0.95))
	out.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	out.text = "WaysOS Command Processor [Version 10.0.19045.3803]\n(c) Ways Corporation. All rights reserved.\n\n" + prompt
	body.add_child(out)
	var row := HBoxContainer.new()
	var prompt_lbl := Label.new()
	prompt_lbl.text = prompt + " "
	row.add_child(prompt_lbl)
	var input := LineEdit.new()
	input.name = "Input"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(input)
	body.add_child(row)
	_host._show_free_toast("Test the network: check the connection to the gateway (%s) with ping." % GATEWAY, 3.5, _root)
	input.text_submitted.connect(func(t: String):
		input.clear()
		var cmd := " ".join(t.strip_edges().to_lower().split(" ", false))
		out.text += t.strip_edges() + "\n"
		if cmd == "":
			out.text += prompt
		elif cmd == "cls":
			out.text = prompt
		elif cmd == "exit":
			win.queue_free()
			return
		elif cmd == "ipconfig" or cmd == "ipconfig /all":
			out.text += "\nWaysOS IP Configuration\n\nEthernet adapter Ethernet:\n\n   Connection-specific DNS Suffix  . :\n   IPv4 Address. . . . . . . . . . . : 192.168.0.100\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : %s\n\n%s" % [GATEWAY, prompt]
		elif cmd == "ping":
			out.text += "\nUsage: ping target_name\n\n" + prompt
		elif cmd.begins_with("ping "):
			var target := cmd.trim_prefix("ping ").split(" ")[0]
			if target == GATEWAY or target == "127.0.0.1" or target == "localhost":
				var host := "127.0.0.1" if target == "localhost" else target
				out.text += "\nPinging %s with 32 bytes of data:\n" % host
				for n in 4:
					out.text += "Reply from %s: bytes=32 time<1ms TTL=%d\n" % [host, 128 if host == "127.0.0.1" else 64]
				out.text += "\nPing statistics for %s:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0%% loss),\nApproximate round trip times in milli-seconds:\n    Minimum = 0ms, Maximum = 1ms, Average = 0ms\n\n%s" % [host, prompt]
				if target == GATEWAY:
					_pass_device("network")
			else:
				out.text += "\nPinging %s with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100%% loss),\n\n%s" % [target, target, prompt]
		else:
			out.text += "'%s' is not recognized as an internal or external command,\noperable program or batch file.\n\n%s" % [t.strip_edges(), prompt]
		out.scroll_vertical = out.get_line_count()
	)
	input.grab_focus.call_deferred()


# ------------------------------------------------------------------------------
# Job Report
# ------------------------------------------------------------------------------

func _open_report() -> void:
	if not (stress_done() and devices_done()):
		_host._show_free_toast("Finish the stress tests and the device tests first: the report records their results.", 3.5, _root)
		return
	var open := _root.get_node_or_null("COC16_JobReport") as Control
	if open:
		_restore(open)     # keep what was already filled in
		return
	var win := _window("COC16_JobReport", "📝 Job Completion Report — Unit PC-01", Vector2(680, 560))
	var body := win.get_meta("body") as VBoxContainer
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var form := VBoxContainer.new()
	form.name = "Form"
	form.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	form.add_theme_constant_override("separation", 6)
	scroll.add_child(form)

	var head := _grid(form, "Technician")
	head.add_child(_text("Name", 13))
	var tech := LineEdit.new()
	tech.name = "Field_tech"
	tech.text = Global.player_name
	tech.placeholder_text = "Your name"
	tech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tech)
	head.add_child(_text("Date", 13))
	head.add_child(_text(Time.get_date_string_from_system(), 13, UITheme.MUTED))

	for section in REPORT_SECTIONS:
		var grid := _grid(form, section[0])
		for f in section[1]:
			var lbl := _text(f[1], 13)
			lbl.name = "Label_" + f[0]
			grid.add_child(lbl)
			var opt := OptionButton.new()
			opt.name = "Field_" + f[0]
			opt.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			for i in range(2, f.size()):
				opt.add_item(f[i])
			grid.add_child(opt)

	var soft_grid := _grid(form, "Installed & updated")
	var soft := GridContainer.new()
	soft.name = "Field_software"
	soft.columns = 3
	for s in SOFTWARE:
		var c := CheckBox.new()
		c.text = s
		soft.add_child(c)
	soft_grid.add_child(_text("", 13))
	soft_grid.add_child(soft)

	var notes := _grid(form, "Remarks")
	notes.add_child(_text("Notes", 13))
	var remarks := LineEdit.new()
	remarks.placeholder_text = "Optional notes for the customer"
	remarks.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	notes.add_child(remarks)

	var sign := CheckBox.new()
	sign.name = "Sign"
	sign.text = " I certify that this report is complete and correct (signature)"
	body.add_child(sign)
	var msg := _text("", 12, UITheme.BAD)
	msg.name = "Message"
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(msg)
	var submit := _button(" Submit report & hand over the PC ")
	submit.name = "Submit"
	body.add_child(submit)
	submit.pressed.connect(_submit_report.bind(win))


## A titled two-column section of the report form; returns its grid.
func _grid(form: VBoxContainer, title: String) -> GridContainer:
	var hdr := _text(title.to_upper(), 12, UITheme.ACCENT)
	form.add_child(hdr)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 6)
	form.add_child(grid)
	form.add_child(HSeparator.new())
	return grid


## Checks the report form. Returns the labels of the wrong fields (empty when it is all correct).
func check_report(win: Control) -> Array:
	var form := win.find_child("Form", true, false)
	var wrong := []
	if (form.find_child("Field_tech", true, false) as LineEdit).text.strip_edges() == "":
		wrong.append("Technician")
	for section in REPORT_SECTIONS:
		for f in section[1]:
			var opt := form.find_child("Field_" + f[0], true, false) as OptionButton
			var ok: bool = opt.get_item_text(opt.selected) == EXPECTED[f[0]]
			(form.find_child("Label_" + f[0], true, false) as Label).add_theme_color_override("font_color", UITheme.TEXT if ok else UITheme.BAD)
			if not ok:
				wrong.append(f[1])
	for c in form.find_child("Field_software", true, false).get_children():
		if not (c as CheckBox).button_pressed:
			wrong.append("Installed: " + (c as CheckBox).text)
	return wrong


func _submit_report(win: Control) -> void:
	var msg := win.find_child("Message", true, false) as Label
	var wrong := check_report(win)
	if not wrong.is_empty():
		msg.text = "Check these entries against the work you did: " + ", ".join(wrong) + "."
		GameAudio.play("error", -8.0)
		return
	if not (win.find_child("Sign", true, false) as CheckBox).button_pressed:
		msg.text = "Sign the report (tick the certification box) before you hand over the PC."
		GameAudio.play("error", -8.0)
		return
	report_done = true
	_refresh_tracker()
	win.queue_free()
	_complete()


## The completion window in the COC 1.5 style.
func _complete() -> void:
	Global.update_quest_progress(16, 100.0)
	GameAudio.play("success", -4.0)
	var tracker := _root.get_node_or_null("TaskProgressTracker")
	if tracker:
		tracker.visible = false
	for child in _root.get_children():
		if String(child.name).begins_with("COC16_"):
			child.queue_free()   # close any test windows still open behind the result
	var card := PanelContainer.new()
	card.name = "COC16CompletionWindow"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	card.offset_left = -240
	card.offset_right = 240
	card.offset_top = -150
	card.offset_bottom = 150
	var ws := StyleBoxFlat.new()
	ws.bg_color = Color(0.06, 0.16, 0.1, 0.98)
	ws.set_border_width_all(2)
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.set_corner_radius_all(12)
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	card.add_theme_stylebox_override("panel", ws)
	_layer.add_child(card)
	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	card.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	margin.add_child(v)
	var title := _text("COC 1.6 COMPLETED!", 20, Color(0.3, 0.95, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	v.add_child(HSeparator.new())
	var desc := _text("Task: System Testing & Turnover\nStatus: SUCCESS!\n\nCPU, memory, disk and GPU stress-tested, USB ports, speakers, monitor, keyboard, mouse and network tested, and the PC handed over with a signed job completion report.", 12, Color(0.85, 0.95, 0.88))
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(desc)
	var finish := Button.new()
	finish.text = " Finish & Return "
	finish.custom_minimum_size = Vector2(140, 36)
	finish.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	v.add_child(finish)
	finish.pressed.connect(func():
		if is_instance_valid(_layer):
			_layer.queue_free()
		Global.reset_mode_states()
		LoadingScreen.go("res://scenes/panoselectmodes.tscn")
	)
	_host._quest_completed_window = card


# ------------------------------------------------------------------------------
# Small helpers: window frame, labels, buttons
# ------------------------------------------------------------------------------

func _window(node_name: String, title: String, size: Vector2) -> PanelContainer:
	var old := _root.get_node_or_null(node_name)
	if old:
		old.queue_free()
	var win := PanelContainer.new()
	win.name = node_name
	win.custom_minimum_size = size
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -size.x * 0.5
	win.offset_top = -size.y * 0.5
	win.offset_right = size.x * 0.5
	win.offset_bottom = size.y * 0.5
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	sb.set_border_width_all(1)
	sb.border_color = Color(0.3, 0.5, 0.8, 0.8)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(12)
	win.add_theme_stylebox_override("panel", sb)
	_root.add_child(win)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	win.add_child(vbox)
	var title_bar := HBoxContainer.new()
	var t := _text(title, 14, Color.WHITE)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t)
	win.set_meta("title", title.strip_edges())
	var minimize := _button(" — ")
	minimize.name = "Minimize"
	minimize.pressed.connect(_minimize.bind(win))
	title_bar.add_child(minimize)
	var close := _button(" ✕ ")
	close.pressed.connect(win.queue_free)
	title_bar.add_child(close)
	win.tree_exiting.connect(func():
		var entry := _taskbar_entry(win, false)
		if entry:
			entry.queue_free()
	)
	vbox.add_child(title_bar)
	vbox.add_child(HSeparator.new())
	win.set_meta("body", vbox)
	return win


## Minimised windows sit on the wallpaper's white taskbar, to the right of the Start logo.
func _minimize(win: Control) -> void:
	win.visible = false
	_taskbar_entry(win, true)


func _restore(win: Control) -> void:
	win.visible = true
	win.move_to_front()
	var entry := _taskbar_entry(win, false)
	if entry:
		entry.queue_free()


## The taskbar button of `win` (made when `create`), or null.
func _taskbar_entry(win: Control, create: bool) -> Button:
	var bar := _root.get_node_or_null("COC16_Taskbar") as HBoxContainer
	if bar == null:
		if not create:
			return null
		bar = HBoxContainer.new()
		bar.name = "COC16_Taskbar"
		bar.anchor_left = 0.05
		bar.anchor_right = 0.75
		bar.anchor_top = 0.925
		bar.anchor_bottom = 1.0
		bar.add_theme_constant_override("separation", 4)
		_root.add_child(bar)
	var entry_name := "Task_" + String(win.name)
	var entry := bar.get_node_or_null(entry_name) as Button
	if entry or not create:
		return entry
	entry = Button.new()
	entry.name = entry_name
	entry.text = " %s " % String(win.get_meta("title", win.name))
	entry.clip_text = true
	entry.custom_minimum_size = Vector2(300, 0)
	entry.focus_mode = Control.FOCUS_NONE
	entry.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.86, 0.9, 0.96)
	sb.border_width_bottom = 3
	sb.border_color = Color(0.0, 0.47, 0.84)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		entry.add_theme_stylebox_override(state, sb)
	entry.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		entry.add_theme_color_override(c, Color(0.1, 0.1, 0.12))
	entry.add_theme_font_size_override("font_size", 12)
	entry.set_meta("coc_no_hover", true)
	entry.pressed.connect(_restore.bind(win))
	bar.add_child(entry)
	return entry


func _text(text: String, size: int = 13, color: Color = UITheme.TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _note(text: String) -> Label:
	var l := _text(text, 12, Color(0.7, 0.8, 0.9))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func _button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 36
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	return b
