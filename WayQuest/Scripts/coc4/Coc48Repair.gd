# Scripts/coc4/Coc48Repair.gd
# COC 4.8 only (quest 48): a customer's PC with one bad part, picked at random each run: RAM, HDD or PSU.
# It works like a real repair: the PC starts off, software tests run with it on, the multimeter test
# runs with it off and open, aimed at the PSU, and big parts take two hands.
extends "res://Scripts/coc4/Coc4Job.gd"

const ROWS := [
	"Table 2 > Clipboard > Read the job ticket",
	"Toolbox > Gloves and mask, then Table 2 > ESD strap",
	"UPS_Main > On, then Main PC > On",
	"Main PC > Start > Windows Administrative Tools > Event Viewer",
	"Test the part that Event Viewer points to",
	"Table 2 > Clipboard > Write down the faulty part",
	"Start > Shut down, UPS_Main > Off, unplug the Main PC, remove the side panel, clip the strap to the case",
	"Take out the faulty part > E-WASTE bin, then Table 2 > new part > Main PC",
	"Unclip the strap, put the side panel back, plug in, UPS_Main > On, then Main PC > On",
	"Final test of the new part",
]
## What rows 5 and 10 say once Event Viewer has been read.
const TEST_ROW := {
	"ram": "Memory error: Start > Windows Administrative Tools > Windows Memory Diagnostic",
	"hdd": "Disk error: Start > Command Prompt > chkdsk c:",
	"psu": "Power error: Start > Shut down, UPS_Main > Off, unplug, open the case, then Table 2 > Multimeter > PSU",
}
const FINAL_ROW := {
	"ram": "Main PC > WaysStress > Pass the test",
	"hdd": "Main PC > WaysStress > Pass the test",
	"psu": "Table 2 > Multimeter > test the new PSU (the case stays open)",
}
const FAULTS := {
	"ram": {
		"name": "RAM", "node": "RAM_000", "file": "RAM.glb", "big": false, "spot": "",
		"ticket": "The PC shows blue screens at random and programs crash.",
		"log": [["Critical", "BugCheck", "1001", "The computer rebooted from a bugcheck: MEMORY_MANAGEMENT."], ["Error", "WHEA-Logger", "47", "A corrected hardware error occurred in memory."]],
	},
	"hdd": {
		"name": "HDD", "node": "HDD", "file": "HDD.glb", "big": true, "spot": "Dirt_PC_Case/HHD_Dirt",
		"ticket": "The PC is very slow, files will not open, and it makes clicking sounds.",
		"log": [["Error", "Disk", "7", "The device \\Device\\Harddisk0 has a bad block."], ["Warning", "Ntfs", "140", "The system failed to flush data to the transaction log."]],
	},
	"psu": {
		"name": "PSU", "node": "PSU", "file": "PSU.glb", "big": true, "spot": "Dirt_PC_Case/PSU_Side1_Dirt",
		"ticket": "The PC turns off by itself when it gets busy.",
		"log": [["Critical", "Kernel-Power", "41", "The system rebooted without cleanly shutting down first."], ["Warning", "Power-Troubleshooter", "1", "The system has resumed from a power loss."]],
	},
}
const STRESS_SECONDS := 3.5
const RAM_TOTAL_GB := 16.0

var fault := ""
var ticket_read := false
var ups_on := false
var psu_ok := false              # the multimeter showed a good PSU
var psu_retested := false        # the multimeter showed the new PSU is good
var pc_on := false
var log_read := false
var tested := false              # the test that shows the bad part has been run
var diagnosed := false
var unplugged := false
var panel_off := false
var old_out := false
var old_binned := false
var spare_taken := false
var spare_in := false
var stress_passed := false

var _strap: Node3D = null
var _meter: Node3D = null
var _spot := Vector3.ZERO
var _held: Node3D = null
var _meter_held: Node3D = null
var _meter_grip := Vector3.ZERO
const METER_SIZE := 1.4
const METER_IN_HAND := Vector3(0.0, 0.04, 0.0)       # gripped low, so the fingers leave the screen clear
const METER_MIDDLE := Vector3(0.0, 0.026, -0.008)    # the body's middle, model space
const PSU_SPOT := Vector3(0.0, -0.21, -0.47)         # between the wrists and the fingers
const METER_RAISE := Vector3(0.0, 0.11, 0.0)         # the fist lifts the meter's screen above the prompt


func setup(h: Node) -> void:
	setup_job(h, "COC 4.8", ROWS, 1)
	fault = FAULTS.keys()[randi() % FAULTS.size()]
	_build.call_deferred()


func _build() -> void:
	ppe.on_clip_off = func():
		say("You walked too far and the clip came off. Clip it back on the PC case.", true)
		_job_progress()
	show_lab_models()
	build_clipboard("JOB TICKET", "Faulty PC")
	_strap = table_strap(table_spot(0.8, -0.2))
	_meter = item("Multimeter.glb", table_spot(1.1, 0.5), 0.55)
	item("Antistatic_Mat.glb", table_spot(0.0, 0.1), 1.3)
	var spot := _parts_node()
	_spot = spot.global_position if spot else table_spot(-1.3, 0.7)
	_show_spares()
	refresh_tracker()
	aim()


func _parts_node() -> Node3D:
	var spot := host.find_child("PARTS_FOR_4_8", true, false) as Node3D
	return spot if spot else host.find_child("PC_Parts", true, false) as Node3D


## On the PARTS_FOR_4_8 node: side by side, or on its RAM, HDD and PSU child nodes when it has them.
func _show_spares() -> void:
	var holder := _parts_node()
	var i := 0
	for key in FAULTS:
		var part := part_model(PARTS + FAULTS[key]["file"], "COC48_Spare_" + key)
		add_child(part)
		fit(part, 0.4)
		var own := holder.find_child(FAULTS[key]["name"], false, false) as Node3D if holder else null
		set_on(part, own.global_position if own else _spot + Vector3(i * 0.5, 0.0, 0))
		i += 1


func refresh_tracker() -> void:
	super.refresh_tracker()
	if log_read and _tracker_rows.size() == ROWS.size() and is_instance_valid(_tracker_rows[4]):
		_tracker_rows[4].text = TEST_ROW[fault]
		# A new PSU is tested with the multimeter while the case is still open, then the PC is closed (Debug 2)
		_tracker_rows[8].text = FINAL_ROW[fault] if fault == "psu" else ROWS[8]
		_tracker_rows[9].text = ROWS[8] if fault == "psu" else FINAL_ROW[fault]


## Rows stay ticked once done: unclipping the strap or turning the PC off later unticked rows the player had
## finished, and the folded tracker went back to them (Debug 2).
var _done_rows := {}

func row_done(i: int) -> bool:
	if _done_rows.has(i):
		return true
	var closed: bool = spare_in and not panel_off and pc_on
	var rows := [ticket_read, ppe.all_on(), pc_on or log_read, log_read, tested, diagnosed, (panel_off and ppe.clipped) or old_out, old_binned and spare_in, closed, _final_test_done()]
	if fault == "psu":
		rows[8] = psu_retested
		rows[9] = closed and psu_retested
	var done: bool = rows[i]
	if done and fault != "":
		_done_rows[i] = true
	return done


## The model to pick up next blinks blue (Debug 2).
func flash_target() -> Node3D:
	if targets.is_empty():
		return null
	match String(targets[0][0]):
		"ticket": return clip
		"ppe":
			var boxes: Array = host.coc1_only_models("ToolBox.glb")
			return boxes[0] as Node3D if not boxes.is_empty() else null
		"strap": return _strap
		"meter": return _meter
		"spares": return get_node_or_null("COC48_Spare_" + fault) as Node3D
		"old": return host.parts_map.get(FAULTS[fault]["node"]) as Node3D if fault != "" else null
	return null


## A new PSU is proved with the multimeter; RAM and HDD jobs end in WaysStress.
func _final_test_done() -> bool:
	return psu_retested if fault == "psu" else stress_passed


func pc_available() -> bool:
	return pc_on


## The next step in the dialog box, from the same list as the room targets.
func idle_text() -> String:
	for t in targets:
		if not String(t[0]).begins_with("pc") and t[0] != "wrongbin":
			return "Next: " + String(t[3]).to_lower().replace("main pc", "Main PC").replace("ups_main", "UPS_Main").replace("psu", "PSU").replace("esd", "ESD").replace("ram", "RAM").replace("hdd", "HDD").replace("e-waste", "E-WASTE")
	if pc_on and not booted:
		return "Next: go to the Main PC monitor."
	if pc_on and not log_read:
		return "Next: read Event Viewer: Start > Windows Administrative Tools."
	if pc_on and spare_in:
		return "" if fault == "psu" else "Next: run WaysStress on the Main PC."
	if pc_on and diagnosed:
		return "Next: shut down the Main PC from Start."
	if pc_on:
		return "Next: " + TEST_ROW[fault]
	return ""


func holding() -> bool:
	return _held != null or _meter_held != null or super.holding()


func _case_pos() -> Vector3:
	var area := host.find_child("Side_Panel", true, false) as Node3D
	return area.global_position if area else table_spot(0, 0)


func _plug_pos() -> Vector3:
	var area := host.find_child("Remove_Plug_Cable", true, false) as Node3D
	return area.global_position if area else _case_pos()


## Where a part really is in the PC: its dust node, or the part itself.
func _part_pos(key: String) -> Vector3:
	var spot: String = FAULTS[key]["spot"]
	if spot != "":
		return node_pos(spot, _case_pos())
	var part = host.parts_map.get(FAULTS[key]["node"])
	return (part as Node3D).global_position if part else _case_pos()


func _power_pos() -> Vector3:
	return node_pos("AssemblyArea/Power_Button_Main_PC", _case_pos())


func _ups_pos() -> Vector3:
	var button := host.get_node_or_null("UPS_Main/POWER_BUTTON_UPS2") as Node3D
	if button == null:
		button = host.find_child("POWER_BUTTON_UPS_Main", true, false) as Node3D
	return button.global_position if button else _case_pos()


## One step at a time: nothing is offered out of order, and an open PC cannot be closed mid-repair.
func extra_targets() -> Array:
	var out: Array = []
	if clip == null:
		return out      # the room is still being set up (_build runs a moment after the scene opens)
	if not ticket_read:
		return [["ticket", clip.global_position + Vector3(0, 0.2, 0), 1.2, "Read the job ticket"]]
	if not (ppe.gloves and ppe.mask):
		return [["ppe", toolbox_pos(), 1.0, "Open the toolbox: PPE"]]
	if not ppe.strap:
		return [["strap", _strap.global_position + Vector3(0, 0.1, 0), 0.6, "Wear the ESD wrist strap"]]
	if tested and not diagnosed:
		return [["diagnose", clip.global_position + Vector3(0, 0.2, 0), 1.2, "Write down the faulty part"]]
	if pc_on:
		return out
	if fault == "psu" and spare_in and not psu_retested:
		if _meter_held == null:
			return [["meter", _meter.global_position + Vector3(0, 0.1, 0), 0.6, "Take the multimeter"]]
		return [["psu_test", _part_pos("psu"), 0.9, "Test the new PSU with the multimeter"]]
	var want_open: bool = (diagnosed and not spare_in) or (log_read and not tested and not psu_ok)
	if want_open:
		return _opening_step()
	# Closing up, in reverse order
	if panel_off:
		if ppe.clipped:
			return [["unclip", clip_pos(), 1.0, "Unclip the ESD strap"]]
		return [["panel_back", _case_pos(), 1.2, "Put the side panel back"]]
	if unplugged:
		return [["plug", _plug_pos(), 1.0, "Plug in the power cable"]]
	if not ups_on:
		return [["ups", _ups_pos(), 0.8, "Turn on UPS_Main"]]
	return [["power", _power_pos(), 0.6, "Press the Main PC power button"]]


func _opening_step() -> Array:
	if ups_on:
		return [["ups_off", _ups_pos(), 0.8, "Turn off UPS_Main"]]
	if not unplugged:
		return [["unplug", _plug_pos(), 1.0, "Unplug the power cable"]]
	if not panel_off:
		return [["panel", _case_pos(), 1.2, "Remove the side panel"]]
	if not diagnosed and _meter_held == null:
		return [["meter", _meter.global_position + Vector3(0, 0.1, 0), 0.6, "Take the multimeter"]]
	if old_out and not old_binned:
		return [
			["bin", bin_pos("ewaste"), 0.9, "Put it in the E-WASTE bin"],
			["wrongbin", bin_pos("recycle"), 0.9, "Put it in the RECYCLABLE bin"],
			["wrongbin", bin_pos("general"), 0.9, "Put it in the GENERAL bin"],
		]
	if old_binned and not spare_taken:
		return [["spares", _spot + Vector3(0.45, 0.1, 0), 0.9, "Take a spare part"]]
	if not ppe.clipped:
		return [["clip_ground", clip_pos(), 1.0, "Clip the ESD strap to the PC case (ground)"]]
	if spare_taken:
		return [["install", _part_pos(fault), 1.0, "Install the spare %s" % FAULTS[fault]["name"]]]
	if diagnosed:
		return [["old", _part_pos(fault), 1.0, "Take out the faulty %s" % FAULTS[fault]["name"]]]
	return [["psu_test", _part_pos("psu"), 0.9, "Test the PSU with the multimeter"]]


func _job_progress() -> void:
	progress()
	finish_when_done(48, "COC 4.8 COMPLETED!", "Task: Fault Diagnosis & Part Replacement\nStatus: SUCCESS!\n\nDiagnosed the faulty %s, replaced it with a spare, sent the old part to e-waste, and %s." % [FAULTS[fault]["name"], "passed the multimeter test" if fault == "psu" else "passed the stress test"])


func room_action(id: String) -> void:
	Global.play_click()
	match id:
		"ticket":
			_open_ticket()
		"ppe":
			ppe.open_form(self, _job_progress)
		"strap":
			hand(&"Pickup")
			ppe.wear_strap()
			_strap.visible = false
			_job_progress()
		"diagnose":
			_open_diagnosis()
		"meter":
			hand(&"Pickup")
			_meter.visible = false
			_meter_held = part_model(MODELS + "Multimeter.glb", "COC48_HeldMeter")
			hold_in_hand(_meter_held, METER_SIZE)
			_meter_grip = _meter_held.transform * METER_MIDDLE
			host._arms_node.hold_raise = METER_RAISE
			_job_progress()
		"psu_test":
			_open_meter()
		"ups":
			hand(&"Push")
			ups_on = true
			main_ups(true)
			_job_progress()
		"ups_off":
			hand(&"Push")
			ups_on = false
			main_ups(false)
			_job_progress()
		"unplug":
			hand(&"Pull")
			unplugged = true
			power_cable(false)
			_job_progress()
		"plug":
			hand(&"Plug")
			unplugged = false
			power_cable(true)
			_empty_hands()
			_job_progress()
		"power":
			hand(&"Push")
			pc_on = true
			pc_power(true)
			_job_progress()
		"panel":
			panel_off = true
			side_panel(false)
			take_panel(1.0)
			_job_progress()
		"clip_ground":
			ppe.clip_to(clip_pos())
			hand(&"Plug")
			_job_progress()
		"unclip":
			hand(&"Plug")
			ppe.unclip()
			_put_meter_back()
			_job_progress()
		"panel_back":
			panel_off = false
			_put_meter_back()
			place_panel(func():
				side_panel(true)
				_empty_hands())
			_job_progress()
		"old":
			old_out = true
			_put_meter_back()
			(host.parts_map[FAULTS[fault]["node"]] as Node3D).visible = false
			_lift_part(_part_pos(fault), "COC48_OldPart")
			_job_progress()
		"bin":
			old_binned = true
			_throw_part()
			_job_progress()
		"wrongbin":
			say("A computer part is e-waste (WEEE). It goes in the E-WASTE bin.", true)
		"spares":
			_open_spares()
		"install":
			spare_in = true
			_fit_part()
			_job_progress()


## Nothing stays in the hands once the side panel or the power cable is in (Debug 2).
func _empty_hands() -> void:
	_put_meter_back()
	if _held == null and _follow == null:
		remove_left_hand()
	var arms = host.get("_arms_node")
	if arms:
		arms.hold_raise = Vector3.ZERO


func _leave_hands(part: Node3D) -> void:
	_follow_through = false
	if fault == "psu":
		draw_with_hands(part, false)
	to_room(part)


## The part comes up from where it is into the hands; a big one between both hands.
func _lift_part(from: Vector3, node_name: String) -> void:
	hand(&"Pull")       # out of the PC
	var part := centred_part(PARTS + FAULTS[fault]["file"], node_name, 0.4)
	part.global_position = from
	_held = part
	if fault == "psu":
		carry_two_hands(part, 0.8, PSU_SPOT, true)
		return
	if FAULTS[fault]["big"]:
		carry_two_hands(part, 0.8)
		return
	var lift := create_tween()
	lift.tween_property(part, "global_position", near_hands(), 0.5).set_trans(Tween.TRANS_SINE)
	lift.parallel().tween_property(part, "scale", part.scale * 0.3, 0.5)
	await lift.finished
	if is_instance_valid(part) and part == _held:
		_take(part)


## Into the bin: an arc from the hands, then it drops in.
func _throw_part() -> void:
	hand(&"Throw")
	var part := _held
	_held = null
	_follow = null
	_leave_hands(part)
	var top := bin_pos("ewaste")
	var arc := create_tween()
	arc.tween_property(part, "global_position", top + Vector3(0, 0.7, 0), 0.45).set_trans(Tween.TRANS_SINE)
	arc.tween_property(part, "global_position", top - Vector3(0, 0.5, 0), 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await arc.finished
	if is_instance_valid(part):
		part.queue_free()
	remove_left_hand()


## Both hands (one for RAM) set the part into the PC, then the real one shows.
func _fit_part() -> void:
	hand(&"Insert" if fault == "ram" else &"Place")
	var part := _held
	_held = null
	_follow = null
	_leave_hands(part)
	var seat := create_tween()
	seat.tween_property(part, "global_position", _part_pos(fault), 0.7).set_trans(Tween.TRANS_SINE)
	await seat.finished
	if is_instance_valid(part):
		part.queue_free()
	remove_left_hand()
	(host.parts_map[FAULTS[fault]["node"]] as Node3D).visible = true


func step(delta: float) -> void:
	super.step(delta)
	_stand_meter()


func _stand_meter() -> void:
	if _meter_held:
		stand_in_hand(_meter_held, _meter_grip, METER_MIDDLE, METER_IN_HAND)


func _put_meter_back() -> void:
	if _meter_held:
		_meter_held.queue_free()
		_meter_held = null
		_meter.visible = true
		host._arms_node.hold_raise = Vector3.ZERO


## RAM fits in one hand; the HDD and the PSU take both.
func _take(part: Node3D) -> void:
	_held = part
	hold_in_hand(part, 0.7)


func _drop() -> void:
	_held.queue_free()
	_held = null
	remove_left_hand()


## A filled-in paper form: label on the left, value on the right, with lines between the rows.
func _paper_rows(body: VBoxContainer, rows: Array) -> void:
	for r in rows:
		var row := HBoxContainer.new()
		var key := UI.label(r[0], 12, UI.DIM)
		key.custom_minimum_size.x = 120
		row.add_child(key)
		var value := text_block(r[1], 13)
		value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(value)
		body.add_child(row)
		body.add_child(HSeparator.new())


func _open_ticket() -> void:
	var win := open_window("COC48_Ticket", "Job Order No. 0482", Vector2(520, 300))
	var body := body_of(win)
	body.add_child(UI.label("REPAIR JOB ORDER", 16))
	_paper_rows(body, [
		["Date", Time.get_date_string_from_system()],
		["Department", "Faculty Office"],
		["Asset", "Main PC (PC_Main)"],
		["Reported by", "Office Staff"],
		["Priority", "High"],
		["Complaint", FAULTS[fault]["ticket"]],
	])
	var ok := action_button("Accept the Job")
	ok.name = "TicketOK"
	ok.pressed.connect(func():
		ticket_read = true
		win.queue_free()
		_job_progress()
	)
	body.add_child(ok)


func _open_diagnosis() -> void:
	var win := open_window("COC48_Diagnosis", "Job Order No. 0482: Findings", Vector2(520, 260))
	var body := body_of(win)
	_paper_rows(body, [["Asset", "Main PC (PC_Main)"], ["Complaint", FAULTS[fault]["ticket"]]])
	var part := form_choice(body, "Faulty part found:", "FaultPart", ["Select...", "RAM", "HDD", "PSU"])
	var note := form_note(body)
	var ok := action_button("Save Findings")
	ok.name = "FaultOK"
	ok.pressed.connect(func():
		if part.get_item_text(part.selected) != FAULTS[fault]["name"]:
			note.text = "Your test does not point to that part. Check the result again."
			return
		diagnosed = true
		_put_meter_back()
		UI.success(win, "Your findings were saved.")
		_job_progress()
	)
	body.add_child(ok)


## The meter's own face: yellow body, grey LCD, one probe button per rail.
func _open_meter() -> void:
	var retest := fault == "psu" and spare_in
	var bad := fault == "psu" and not spare_in
	var rails := {"+12V": "10.61" if bad else "12.02", "+5V": "4.52" if bad else "5.01", "+3.3V": "3.05" if bad else "3.31"}
	var limits := {"+12V": "11.40 to 12.60 V", "+5V": "4.75 to 5.25 V", "+3.3V": "3.14 to 3.47 V"}
	var win := open_window("COC48_Meter", "Multimeter", Vector2(400, 320))
	var body := body_of(win)
	var face := PanelContainer.new()
	var yellow := UI.flat(Color(0.93, 0.76, 0.12))
	yellow.set_content_margin_all(14)
	face.add_theme_stylebox_override("panel", yellow)
	body.add_child(face)
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 8)
	face.add_child(inner)
	var lcd := PanelContainer.new()
	var glass := UI.flat(Color(0.72, 0.77, 0.68))
	glass.set_content_margin_all(10)
	lcd.add_theme_stylebox_override("panel", glass)
	inner.add_child(lcd)
	var digits := UI.label("---- V", 34, Color(0.08, 0.1, 0.08))
	digits.name = "MeterDigits"
	digits.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lcd.add_child(digits)
	var range_label := UI.label("V DC   Touch the probes to a rail", 12, Color(0.1, 0.1, 0.1))
	inner.add_child(range_label)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	inner.add_child(row)
	var seen := {}
	var note := form_note(body)
	var ok := action_button("Done")
	ok.name = "MeterOK"
	ok.disabled = true
	for rail in rails:
		var b := UI.flat_button(" %s " % rail, Color.WHITE, Color(0.12, 0.12, 0.14), 13)
		b.name = "Rail" + rail.replace("+", "").replace(".", "")
		b.alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size.y = 34
		b.pressed.connect(func():
			digits.text = "%s V" % rails[rail]
			range_label.text = "%s   Normal: %s" % [rail, limits[rail]]
			seen[rail] = true
			if seen.size() == rails.size():
				ok.disabled = false
				note.text = "Below the limits: this PSU has failed." if bad else ("All rails are normal. The new PSU is good." if retest else "All rails are normal. The PSU is good.")
				note.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1) if bad else Color(0.05, 0.5, 0.2))
		)
		row.add_child(b)
	ok.pressed.connect(func():
		if bad:
			tested = true
		elif retest:
			psu_retested = true
		else:
			psu_ok = true
		win.queue_free()
		_job_progress()
	)
	body.add_child(ok)


## The stock sheet of the spare shelf.
func _open_spares() -> void:
	var win := open_window("COC48_Spares", "Spare Parts Stock", Vector2(520, 240))
	var body := body_of(win)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 8)
	body.add_child(grid)
	for head in ["Part", "Model", "In stock", ""]:
		grid.add_child(UI.label(head, 12, UI.DIM))
	var models := {"ram": "DDR4 8 GB 3200", "hdd": "SATA HDD 1 TB", "psu": "ATX 550 W"}
	for key in FAULTS:
		grid.add_child(UI.label(FAULTS[key]["name"], 13))
		grid.add_child(UI.label(models[key], 13))
		grid.add_child(UI.label("1", 13))
		var b := action_button("Take", false)
		b.name = "Spare_" + key
		var choice: String = key
		b.pressed.connect(func():
			if choice != fault:
				say("That is not the part you diagnosed.", true)
				return
			spare_taken = true
			var shelf := get_node_or_null("COC48_Spare_" + choice)
			if shelf:
				shelf.queue_free()
			_lift_part(_spot, "COC48_Spare")
			win.queue_free()
			_job_progress()
		)
		grid.add_child(b)


# ------------------------------------------------------------------------------
# PC
# ------------------------------------------------------------------------------

func pc_entries() -> Array:
	return [
		["🗂", "Windows Administrative Tools", open_admin_tools],
		["⬛", "Command Prompt", open_cmd],
		["🔥", "WaysStress", open_stress],
		["⏻", "Shut Down", shut_pc_down],
	]


func open_admin_tools() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC48_Admin", "Windows Administrative Tools", Vector2(440, 200))
	for spec in [["OpenEvents", "📋  Event Viewer", open_events], ["OpenMemory", "🧠  Windows Memory Diagnostic", open_memory]]:
		var b := UI.flat_button("  " + spec[1], UI.TEXT, UI.BUTTON_BG, 13)
		b.name = spec[0]
		b.custom_minimum_size.y = 36
		preload("res://Scripts/ui/PcIcons.gd").apply(b, spec[1])
		b.pressed.connect(spec[2])
		body.add_child(b)


## The real layout: the log tree on the left, the events on the right, the chosen event's text below.
func open_events() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC48_Events", "Event Viewer", Vector2(760, 400))
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 12)
	body.add_child(split)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 170
	split.add_child(side)
	for line in ["Event Viewer (Local)", "  Windows Logs", "      Application", "      Security", "      System"]:
		side.add_child(UI.label(line, 12, UI.TEXT if "System" in line else UI.DIM))
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 4)
	split.add_child(page)
	page.add_child(UI.label("System     Number of events: 3", 12, UI.DIM))
	var detail := UI.label("", 12)
	detail.name = "EventDetail"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var events: Array = (FAULTS[fault]["log"] as Array).duplicate()
	events.append(["Information", "Service Control Manager", "7036", "The Windows Update service entered the running state."])
	var i := 0
	for e in events:
		var row := UI.flat_button("  %-12s %s   Event %s" % [e[0], e[1], e[2]], UI.TEXT, UI.BUTTON_BG, 12)
		row.name = "Event%d" % i
		row.custom_minimum_size.y = 28
		var text: String = e[3]
		row.pressed.connect(func(): detail.text = text)
		page.add_child(row)
		i += 1
	detail.text = String(events[0][3])
	page.add_child(detail)
	log_read = true
	_job_progress()


func open_memory() -> void:
	if too_early(4):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC48_Memory", "Windows Memory Diagnostic", Vector2(500, 210))
	body.add_child(UI.label("Check your computer for memory problems", 14))
	var now := UI.flat_button("  Restart now and check for problems (recommended)", UI.TEXT, UI.BUTTON_BG, 13)
	now.name = "MemoryRestart"
	now.custom_minimum_size.y = 36
	now.pressed.connect(func():
		restart_pc([["blue", "Windows Memory Diagnostics Tool\n\nChecking for memory problems...\nDon't turn off your computer"]], _memory_result)
	)
	body.add_child(now)
	var later := UI.flat_button("  Check for problems the next time I start my computer", UI.TEXT, UI.BUTTON_BG, 13)
	later.custom_minimum_size.y = 36
	later.pressed.connect(func(): screen.get_node("COC48_Memory").queue_free())
	body.add_child(later)


func _memory_result() -> void:
	if fault == "ram":
		tested = true
		_job_progress()
	host._show_free_toast("Windows Memory Diagnostic: hardware problems were detected." if fault == "ram" else "Windows Memory Diagnostic: no memory errors were detected.", 5.0, pc_root(1))


func run_cmd(line: String) -> String:
	if line == "chkdsk" or line == "chkdsk c:":
		if too_early(4):
			return ""
		if fault != "hdd":
			return "The type of the file system is NTFS.\nWindows has scanned the file system and found no problems.\n         0 KB in bad sectors.\n"
		tested = true
		_job_progress()
		return "The type of the file system is NTFS.\nStage 1: Examining basic file system structure ...\nWARNING: bad sectors found.\n        48 KB in bad sectors.\nBack up your data and replace this disk.\n"
	return ""


func shut_pc_down() -> void:
	if not log_read:
		host._show_free_toast("Read Event Viewer first.", 3.0, pc_root(1))
		return
	power_off_screen(func():
		booted = false
		pc_on = false
		close_pc()
		pc_power(false)
		_job_progress()
	)


## CPU & GPU and RAM run together. Bad RAM crashes the PC; a run before the repair does not count.
func open_stress() -> void:
	if too_early(9):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC48_Stress", "WaysStress", Vector2(560, 300))
	body.add_child(UI.label("CPU & GPU Performance", 14))
	var cpu := _stress_row(body, "CPU", "Cpu")
	var gpu := _stress_row(body, "GPU", "Gpu")
	body.add_child(UI.label("RAM (Memory)", 14))
	var ram := _stress_row(body, "Memory", "Ram")
	var status := UI.label("Ready", 12, UI.DIM)
	status.name = "StressStatus"
	body.add_child(status)
	var run := action_button("Start Test")
	run.name = "Run"
	body.add_child(run)
	run.pressed.connect(func():
		run.disabled = true
		status.text = "Running"
		var bad_ram := fault == "ram" and not spare_in
		var tween := create_tween()
		tween.tween_method(func(t: float):
			if not is_instance_valid(status):
				tween.kill()
				return
			if bad_ram and t >= 0.6:
				tween.kill()
				_memory_crash()
				return
			_stress_show(cpu, t, "%d%%   %d °C" % [int(t * 100.0), int(lerpf(38.0, 71.0, t))])
			_stress_show(gpu, t, "%d%%   %d °C" % [int(t * 100.0), int(lerpf(36.0, 64.0, t))])
			var used := lerpf(2.4, 14.6, t)
			_stress_show(ram, used / RAM_TOTAL_GB, "In Use: %.1f GB / %d GB" % [used, int(RAM_TOTAL_GB)])
		, 0.0, 1.0, STRESS_SECONDS)
		tween.finished.connect(func():
			if not is_instance_valid(status):
				return
			status.text = "PASS: temperatures stable, 0 memory errors"
			status.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
			if spare_in:
				stress_passed = true
				_job_progress()
		)
	)


func _stress_row(body: VBoxContainer, title_text: String, id: String) -> Array:
	var row := HBoxContainer.new()
	row.name = "Row" + id
	row.add_theme_constant_override("separation", 10)
	var title := UI.label(title_text, 13)
	title.custom_minimum_size.x = 70
	row.add_child(title)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bar.custom_minimum_size.y = 18
	row.add_child(grey_bar(bar))
	bar.show_percentage = false          # the reading beside the bar shows it
	var reading := UI.label("0%   -- °C" if id != "Ram" else "In Use: -- GB / %d GB" % int(RAM_TOTAL_GB), 13)
	reading.name = "Reading"
	reading.custom_minimum_size.x = 170
	row.add_child(reading)
	body.add_child(row)
	return [bar, reading]


func _stress_show(row: Array, fill: float, text: String) -> void:
	(row[0] as ProgressBar).value = fill * 100.0
	(row[1] as Label).text = text


## Bad RAM under load: blue screen with its stop code, then the PC restarts.
func _memory_crash() -> void:
	var screen := pc_root(1)
	var blue := ColorRect.new()
	blue.name = "COC48_BlueScreen"
	blue.color = Color(0.0, 0.2, 0.55)
	blue.set_anchors_preset(Control.PRESET_FULL_RECT)
	blue.z_index = 60
	screen.add_child(blue)
	var page := UI.label(":(\n\nYour PC ran into a problem and needs to restart.\n\nStop code: MEMORY_MANAGEMENT", 20, Color.WHITE)
	page.set_anchors_preset(Control.PRESET_CENTER)
	page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	page.offset_left = -300.0
	page.offset_right = 300.0
	page.offset_top = -90.0
	page.offset_bottom = 90.0
	blue.add_child(page)
	await get_tree().create_timer(4.0).timeout
	if not is_instance_valid(blue):
		return
	blue.queue_free()
	restart_pc([], func():
		host._show_free_toast("WaysStress stopped: MEMORY_MANAGEMENT. Check the memory.", 5.0, pc_root(1))
	)
