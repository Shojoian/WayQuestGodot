# Scripts/coc3/Coc39Report.gd
# COC 3.9 only (quest 39): the last server job. Group Policy on PC 1, gpupdate on PC 2, a server health
# check, the pre-deployment checklist at the clipboard and the signed enterprise report.
# COC_BaseScript creates this node in _apply_coc3_props; no other mission loads it.
extends "res://Scripts/coc3/Coc3Stage.gd"

const ROWS := [
	"PC 1: Tools > Group Policy Management > Default Domain Policy: length 8 characters, complexity on, max age 42 days",
	"PC 1: Group Policy Management > New GPO: StudentsPolicy, block USB storage, link to circuit.local",
	"Exit the screen and go to PC 2. Start > Command Prompt: gpupdate /force",
	"PC 1: Tools > Server Health: start the Print Spooler service",
	"Room: Inspect every line of the clipboard checklist",
	"Room: Fill in and sign the report at the clipboard",
]
const CHECKS := [
	["Static IP on the server", true],
	["Password policy applied", true],
	["USB storage blocked for students", true],
	["All roles and services running", true],
	["Firewall on", false, " Turn On "],
	["Backup of the server taken", false, " Run Backup "],
]
const ROLES := ["Active Directory Domain Services", "DNS Server", "DHCP Server", "Web Server (IIS)", "File Server"]
const REPORT := [
	["Domain", ["ways.local", "circuit.local"], "circuit.local"],
	["Server IP", ["192.168.0.1", "192.168.2.2"], "192.168.2.2"],
	["DHCP scope", ["192.168.0.2 to 192.168.0.50", "192.168.2.10 to 192.168.2.50"], "192.168.2.10 to 192.168.2.50"],
	["Website", ["pc1.circuit.local", "www.circuit.local"], "www.circuit.local"],
	["File share for students", ["\\\\PC_1\\Faculty", "\\\\PC_1\\Students"], "\\\\PC_1\\Students"],
	["Shared printer", ["\\\\PC_2\\Printer", "\\\\PC_1\\CircuitPrinter"], "\\\\PC_1\\CircuitPrinter"],
	["Password policy", ["No rules", "8 characters, complex, 42 days"], "8 characters, complex, 42 days"],
	["Result of the checks", ["Not tested", "All checks passed"], "All checks passed"],
]

var password_done := false
var gpo_done := false
var update_done := false
var spooler_on := false
var firewall_on := false
var backup_done := false
var checklist_done := false
var report_done := false

var _clip: Node3D = null


func setup(h: Node) -> void:
	setup_stage(h, "COC 3.9", ROWS)
	h.coc3_show_printer_lan(true)
	h.coc3_printer_light()
	_build_clipboard()
	refresh_tracker()
	aim()
	open_pc.call_deferred(1)


func _build_clipboard() -> void:
	var spot := host.find_child("ClipBoard", true, false) as Node3D
	_clip = Node3D.new()
	_clip.name = "COC39_Clipboard"
	add_child(_clip)
	_clip.global_position = spot.global_position if spot else Vector3(1.8, 6.46, 7.7)
	_clip.rotate_y(-PI * 0.5)     # reads the right way up from the aisle
	for words in [["PRE-DEPLOYMENT\nCHECKLIST", 48, Color(0.1, 0.15, 0.3), Vector3(0, 0.034, -0.08)], ["Checks\nReport", 40, Color(0.3, 0.32, 0.38), Vector3(0, 0.034, 0.14)]]:
		var l := Label3D.new()
		l.text = words[0]
		l.font_size = words[1]
		l.pixel_size = 0.0016
		l.modulate = words[2]
		l.outline_size = 0
		l.rotation.x = -PI * 0.5
		l.position = words[3]
		_clip.add_child(l)
	for part in [[Vector3(0.52, 0.025, 0.72), Vector3(0, 0.0125, 0), Color(0.55, 0.38, 0.22)], [Vector3(0.44, 0.006, 0.6), Vector3(0, 0.028, 0.03), Color(0.96, 0.96, 0.93)], [Vector3(0.2, 0.03, 0.07), Vector3(0, 0.035, -0.31), Color(0.75, 0.76, 0.8)]]:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		m.mesh = box
		m.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		m.material_override = mat
		_clip.add_child(m)


func row_done(i: int) -> bool:
	return [password_done, gpo_done, update_done, spooler_on, checklist_done, report_done][i]


func next_pc() -> int:
	return 2 if password_done and gpo_done and not update_done else 1


func at_clipboard() -> bool:
	return password_done and gpo_done and update_done and spooler_on


func idle_text() -> String:
	if not (password_done and gpo_done):
		return "Next: go to PC 1 and set the Group Policy."
	if not update_done:
		return "Next: go to PC 2 and apply the policy."
	if not spooler_on:
		return "Next: go to PC 1 and check the server health."
	if not checklist_done:
		return "Next: go through the pre-deployment checklist at the clipboard."
	return "Next: fill in and sign the enterprise report at the clipboard."


func extra_targets() -> Array:
	if report_done or not at_clipboard():
		return []
	return [["clip", _clip.global_position, 1.3, "Open the clipboard"]]


func flash_target() -> Node3D:
	if report_done:
		return null
	return _clip if at_clipboard() else super.flash_target()


func room_action(id: String) -> void:
	if id != "clip":
		return
	if checklist_done:
		_open_report()
	else:
		_open_checklist()


func tool_entries() -> Array:
	return [["ToolsGPO", "📜 Group Policy Management", open_gpo], ["ToolsHealth", "🩺 Server Health", open_health]]


func _job_progress() -> void:
	progress()
	finish_when_done(39, "COC 3.9 COMPLETED!", "Task: Policies, Checks & Report\nStatus: SUCCESS!\n\nApplied the Group Policy, checked every server function, passed the pre-deployment checks and signed the enterprise report. The server is ready.")


# ------------------------------------------------------------------------------
# PC 1
# ------------------------------------------------------------------------------

func open_gpo() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC39_GPO", "Group Policy Management", Vector2(620, 380))
	body.add_child(UI.label("Forest: circuit.local  >  Domains  >  circuit.local", 13))
	var list := form_list(body, "GpoList")
	_fill_gpos(list)
	form_button(body, "Edit Default Domain Policy", "EditDefault").pressed.connect(_open_password)
	form_button(body, "New GPO", "NewGpo").pressed.connect(_open_new_gpo)


func _fill_gpos(list: VBoxContainer) -> void:
	clear(list)
	list.add_child(UI.label("📜 Default Domain Policy     %s" % ("Password rules set" if password_done else "No password rules"), 13))
	if gpo_done:
		list.add_child(UI.label("📜 StudentsPolicy     Linked to circuit.local", 13))


func _refresh_gpos() -> void:
	var list := pc_root(1).find_child("GpoList", true, false) as VBoxContainer
	if list:
		_fill_gpos(list)


func _open_password() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC39_Password", "Password Policy", Vector2(460, 340))
	var length := form_choice(body, "Minimum password length:", "MinLength", ["0 characters", "6 characters", "8 characters"])
	var age := form_choice(body, "Maximum password age:", "MaxAge", ["Never expires", "42 days"])
	var complex := form_check(body, "Password must meet complexity requirements", "Complexity")
	var note := form_note(body)
	form_button(body, "OK", "PasswordOK").pressed.connect(func():
		if length.selected != 2 or age.selected != 1 or not complex.button_pressed:
			note.text = "The job asks for at least 8 characters, complexity on, and a 42 day age."
			return
		password_done = true
		screen.get_node("COC39_Password").queue_free()
		_refresh_gpos()
		_job_progress()
	)


func _open_new_gpo() -> void:
	if too_early(1):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC39_NewGpo", "New GPO", Vector2(460, 320))
	var field := form_field(body, "Name:", "GpoName")
	var usb := form_check(body, "Removable storage: deny all access", "GpoUsb")
	var link := form_check(body, "Link this GPO to circuit.local", "GpoLink")
	var note := form_note(body)
	form_button(body, "OK", "GpoOK").pressed.connect(func():
		if field.text.strip_edges().to_lower() != "studentspolicy":
			note.text = "The job calls this GPO StudentsPolicy."
		elif not usb.button_pressed:
			note.text = "This policy is here to block USB storage on student PCs."
		elif not link.button_pressed:
			note.text = "A GPO does nothing until it is linked to the domain."
		else:
			gpo_done = true
			screen.get_node("COC39_NewGpo").queue_free()
			_refresh_gpos()
			_job_progress()
			host._show_free_toast("Saved. Go to PC 2 and run gpupdate /force.", 3.5, screen)
	)


func open_health() -> void:
	if too_early(3):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC39_Health", "Server Health", Vector2(560, 400))
	body.add_child(UI.label("PC_1  >  Roles and Services", 13))
	var list := form_list(body, "HealthList")
	_fill_health(list)


func _fill_health(list: VBoxContainer) -> void:
	clear(list)
	for role in ROLES:
		list.add_child(UI.label("%s     Running" % role, 12))
	var row := HBoxContainer.new()
	var spooler := UI.label("Print Spooler     %s" % ("Running" if spooler_on else "Stopped"), 12, UI.TEXT if spooler_on else Color(0.75, 0.1, 0.1))
	spooler.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spooler)
	if not spooler_on:
		var start := UI.flat_button(" Start ", Color.WHITE, UI.ACCENT, 12)
		start.name = "StartSpooler"
		start.pressed.connect(func():
			spooler_on = true
			_fill_health(list)
			_job_progress()
		)
		row.add_child(start)
	list.add_child(row)


# ------------------------------------------------------------------------------
# PC 2
# ------------------------------------------------------------------------------

func run_cmd(line: String) -> String:
	if line != "gpupdate /force":
		return ""
	if not (password_done and gpo_done):
		return "Updating policy...\nNo new policy was found. Finish the policy on the server first.\n"
	if not update_done:
		update_done = true
		_job_progress()
	return "Updating policy...\nComputer Policy update has completed successfully.\nUser Policy update has completed successfully.\n"


# ------------------------------------------------------------------------------
# Room
# ------------------------------------------------------------------------------

func _open_checklist() -> void:
	var win := open_window("COC39_Checklist", "Pre-Deployment Checklist", Vector2(620, 420))
	var body := body_of(win)
	body.add_child(text_block("Inspect every line before the server goes live.", 13))
	var seen := {}
	for i in CHECKS.size():
		var row := HBoxContainer.new()
		row.name = "Check%d" % i
		var text := text_block(CHECKS[i][0], 12)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		var state := UI.label("", 12, UI.DIM)
		state.name = "State"
		state.custom_minimum_size.x = 70
		row.add_child(state)
		var b := UI.flat_button(" Inspect ", UI.TEXT, UI.BUTTON_BG, 12)
		b.name = "Inspect"
		row.add_child(b)
		body.add_child(row)
		var idx := i
		b.pressed.connect(func():
			if CHECKS[idx][1] or seen.get(idx, 0) == 2:
				return
			if seen.get(idx, 0) == 1:
				seen[idx] = 2
				if idx == 4:
					firewall_on = true
				else:
					backup_done = true
				state.text = "✓ Fixed"
				state.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
				b.disabled = true
				return
			seen[idx] = 1
			state.text = "✗ Fault"
			state.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
			b.text = CHECKS[idx][2]
		)
		if CHECKS[i][1]:
			b.pressed.connect(func():
				seen[idx] = 2
				state.text = "✓ OK"
				state.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
				b.disabled = true
			)
	var msg := UI.label("", 12, Color(0.75, 0.1, 0.1))
	msg.name = "ChecklistNote"
	body.add_child(msg)
	var ok := action_button("Checklist Complete")
	ok.name = "ChecklistOK"
	ok.pressed.connect(func():
		for i in CHECKS.size():
			if not seen.has(i):
				msg.text = "Inspect every line first."
				return
		if not (firewall_on and backup_done):
			msg.text = "A fault is still open: fix it before the server goes live."
			return
		checklist_done = true
		UI.success(win, "Every line of the checklist passed.")
		_job_progress()
	)
	body.add_child(ok)


func _open_report() -> void:
	var win := open_window("COC39_Report", "📝 Enterprise Report", Vector2(640, 520))
	var body := body_of(win)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Form"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	grid.add_child(UI.label("Technician", 12))
	var tech: LineEdit = host._coc3_pc._white_field("Field_tech")
	tech.text = Global.player_name
	tech.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_child(tech)
	grid.add_child(UI.label("Date", 12))
	grid.add_child(UI.label(Time.get_date_string_from_system(), 12, UI.DIM))
	var picks: Array[OptionButton] = []
	for item in REPORT:
		grid.add_child(UI.label(item[0], 12))
		var o := OptionButton.new()
		o.name = "Field%d" % picks.size()
		o.add_item("Select...")
		for t in item[1]:
			o.add_item(t)
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI._skin_button(o)
		UI._skin_popup(o.get_popup())
		grid.add_child(o)
		picks.append(o)
	var sign := CheckBox.new()
	sign.name = "Sign"
	sign.text = " I certify that this report is complete and correct (signature)"
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		sign.add_theme_color_override(key, UI.TEXT)
	UI.plain_check(sign)
	body.add_child(sign)
	var note := form_note(body)
	var submit := action_button("Submit Report")
	submit.name = "ReportSubmit"
	submit.pressed.connect(func():
		for i in REPORT.size():
			if picks[i].get_item_text(picks[i].selected) != REPORT[i][2]:
				note.text = "Check this line against your work: " + String(REPORT[i][0])
				return
		if tech.text.strip_edges() == "":
			note.text = "The report needs the technician's name."
			return
		if not sign.button_pressed:
			note.text = "Sign the report before you submit it."
			return
		report_done = true
		win.queue_free()
		_job_progress()
	)
	body.add_child(submit)
