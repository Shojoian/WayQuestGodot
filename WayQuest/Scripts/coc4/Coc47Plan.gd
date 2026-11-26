# Scripts/coc4/Coc47Plan.gd
# COC 4.7 only (quest 47): plan the upkeep of PC 2. A routine maintenance schedule, system updates through
# Start > Settings > WaysUpdate, and a weekly backup schedule. Wrong answers warn and can be fixed.
extends "res://Scripts/coc4/Coc4Job.gd"

const ROWS := [
	"Start > Maintenance Schedule: set how often each job runs",
	"Start > Settings > Update & Security: check for updates, install them, then Restart now",
	"Start > Control Panel > Backup and Restore: schedule a weekly backup to Backup Drive (D:)",
]
const SCHEDULE := [
	["Disk Cleanup", "Weekly"],
	["Virus scan", "Weekly"],
	["System updates", "Monthly"],
	["Full system image", "Monthly"],
	["Clean inside the PC", "Quarterly"],
	["Hardware inspection", "Quarterly"],
]
const OFTEN := ["Weekly", "Monthly", "Quarterly"]

var schedule_done := false
var restarted := false
var backup_done := false


func setup(h: Node) -> void:
	setup_job(h, "COC 4.7", ROWS, 2)
	refresh_tracker()
	aim()
	h._coc4_pc.settings().on_restarted = func():
		restarted = true
		_job_progress()
	open_pc.call_deferred(2)


## Phones: no Exit Monitor here (the whole job is on this screen). Pause takes its place, so the player can
## still leave the mission.
func open_pc(pc: int) -> void:
	super.open_pc(pc)
	var leave := pc_root(pc).get_node_or_null("ExitMonitorButton") as Button
	if Global.mobile_ui == null or leave == null or leave.has_meta(&"screen_pause"):
		return
	leave.set_meta(&"screen_pause", true)
	Global.mobile_ui.pause_icon(leave)      # the round pause icon, as in the room (Debug 2)
	leave.offset_left = -89
	leave.offset_right = -24
	leave.offset_top = 24
	leave.offset_bottom = 89
	leave.pressed.disconnect(close_pc)
	leave.pressed.connect(func(): host.open_pause_menu())


func row_done(i: int) -> bool:
	return [schedule_done, restarted, backup_done][i]


func idle_text() -> String:
	return "Next: go to PC 2 and finish the maintenance plan."


func pc_entries() -> Array:
	return [
		["📅", "Maintenance Schedule", open_schedule],
		["⚙", "Settings", func(): if not too_early(1): host._coc4_pc.settings()._open_settings(pc_root(2))],
		["🖥", "Control Panel", func(): if not too_early(2): host._coc4_pc.control_panel(pc_root(2), "Backup and Restore (Windows 7)", "Back up your computer", "OpenBackup", open_backup)],
	]


func _job_progress() -> void:
	progress()
	finish_when_done(47, "COC 4.7 COMPLETED!", "Task: Maintenance Plan & Updates\nStatus: SUCCESS!\n\nSet the routine maintenance schedule, installed the system updates and scheduled a weekly backup to Backup Drive (D:).")


func open_schedule() -> void:
	var screen := pc_root(2)
	var body := form(screen, "COC47_Schedule", "Maintenance Schedule", Vector2(560, 440))
	body.add_child(UI.label("PC_2: routine maintenance", 13))
	var items: Array = []
	for s in SCHEDULE:
		items.append([s[0], OFTEN])
	var picks := form_grid(body, items)
	var sheet := UI.label("Lab rule: quick software jobs weekly, updates and images monthly, opening the PC quarterly.", 11, UI.DIM)
	sheet.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(sheet)
	var note := form_note(body)
	form_button(body, "Save Schedule", "ScheduleSave").pressed.connect(func():
		for i in SCHEDULE.size():
			if picks[i].get_item_text(picks[i].selected) != SCHEDULE[i][1]:
				note.text = "Check this line against the lab rule: " + String(SCHEDULE[i][0])
				return
		schedule_done = true
		UI.success(screen.get_node("COC47_Schedule"), "The maintenance schedule was saved.")
		_job_progress()
	)


func open_backup() -> void:
	var screen := pc_root(2)
	var body := form(screen, "COC47_Backup", "Set up backup", Vector2(480, 420))
	var drive := form_choice(body, "Save the backup on:", "BackupDrive", ["Local Disk (C:)", "Backup Drive (D:)"])
	var how := form_choice(body, "How often:", "BackupOften", ["Once", "Daily", "Weekly", "Monthly"])
	var day := form_choice(body, "Which day:", "BackupDay", ["Monday", "Friday", "Sunday"])
	var time := form_choice(body, "What time:", "BackupTime", ["10:00 AM", "1:00 PM", "7:00 PM"])
	var on := form_check(body, "Run backup on a schedule", "BackupOn")
	var note := form_note(body)
	form_button(body, "Save settings", "BackupSave").pressed.connect(func():
		if drive.selected != 1:
			note.text = "A backup on the same disk is lost with that disk. Use Backup Drive (D:)."
		elif how.selected != 2:
			note.text = "The job asks for a weekly backup."
		elif day.selected != 2 or time.selected != 2:
			note.text = "Back up when nobody is working: Sunday at 7:00 PM."
		elif not on.button_pressed:
			note.text = "Turn on the schedule, or the backup never runs."
		else:
			backup_done = true
			UI.success(screen.get_node("COC47_Backup"), "The backup will run every Sunday at 7:00 PM.")
			_job_progress()
	)
