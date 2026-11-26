# Scripts/coc4/Coc49Finish.gd
# COC 4.9 only (quest 49): the last maintenance job. Final inspection at the clipboard, all five 5S
# steps with WEEE and 3Rs disposal, and the signed repair report.
extends "res://Scripts/coc4/Coc4Job.gd"

const ROWS := [
	"Clipboard: inspect every line and fix what fails",
	"5S Sort: put each leftover in the right bin or toolbox",
	"5S Set in Order: put the tools back in the toolbox",
	"5S Shine: take the cloth from the toolbox, hold the left mouse on the dust until it is gone",
	"5S Standardize: label the storage at the clipboard",
	"5S Sustain: set the 5S audit at the clipboard",
	"Clipboard: fill in and sign the repair report",
]
const CHECKS := [
	["PC boots to the desktop", true],
	["Fans spin and the case is closed", true],
	["Monitor and keyboard work", true],
	["Network connected", true],
	["Cables tied and tidy", false, " Tidy Up "],
	["Case screws tight", false, " Tighten "],
]
const LEFTOVERS := [
	{"id": "ram", "name": "Old RAM stick", "goes": "ewaste", "why": "Old electronics are e-waste (WEEE)."},
	{"id": "battery", "name": "Dead CMOS battery", "goes": "ewaste", "why": "Batteries hold chemicals and metals: E-WASTE."},
	{"id": "box", "name": "Cardboard box", "goes": "recycle", "why": "Clean cardboard is recyclable."},
	{"id": "tissue", "name": "Dirty tissue", "goes": "general", "why": "A dirty tissue cannot be recycled."},
	{"id": "cable", "name": "Good SATA cable", "goes": "toolbox", "why": "It still works: Reuse it, keep it in the toolbox."},
]
const DUST_SPOTS := [["Top_Right_Dust", 0.7, 1.3], ["Top_Left_Dust", -0.7, 1.3], ["Bottom_Right_Dust3", 0.7, 0.2], ["Bottom_Left_Dust4", -0.7, 0.2]]
const FLECKS := 40
const WIPE_REACH := 0.32
const WIPE_HAND := Vector3(-0.06, 0.0, -0.15)    # the arm reaches down to the table, palm over the crosshair
const HELD_LOOK := 0.5        # the hand is close to the eye: at this size it looks as big as it did on the table
const CLOTH_DROP := 0.25     # how high the cloth comes down from when the wiping starts
const WIPE_CLOTH := 0.55      # smaller, the hand would hide all of it from where the player stands
const WHERE := {"ewaste": "E-WASTE", "recycle": "RECYCLABLE", "general": "GENERAL", "toolbox": "toolbox"}
const TRASH_FILES := {"ram": ["Trash_Old_RAM.glb", 0.42], "battery": ["Trash_CMOS_Battery.glb", 0.2], "box": ["Trash_Cardboard_Box.glb", 0.55], "tissue": ["Trash_Tissue.glb", 0.24], "cable": ["Trash_Good_Cable.glb", 0.55]}
const TOOLS := [["Air_Duster.glb", "air duster"], ["ESD_Brush.glb", "brush"], ["Multimeter.glb", "multimeter"], ["Microfiber_Cloth.glb", "cloth"]]
const LABELS := [
	["Top drawer", ["Screws and cable ties", "Cleaning tools"], "Screws and cable ties"],
	["Middle drawer", ["Cleaning tools", "Spare RAM and drives"], "Cleaning tools"],
	["Bottom drawer", ["Screws and cable ties", "Spare RAM and drives"], "Spare RAM and drives"],
]
const REPORT := [
	["Work done", ["Replaced a faulty part", "New PC setup"], "Replaced a faulty part"],
	["After the repair", ["Not tested", "Stress test passed"], "Stress test passed"],
	["Old parts", ["General waste", "E-waste, WEEE"], "E-waste, WEEE"],
	["Bench", ["Left as it was", "5S done"], "5S done"],
	["Next maintenance", ["Next year", "Next quarter"], "Next quarter"],
]

var inspected := false
var labelled := false
var audit_set := false
var report_done := false
var left := {}                   # id: Node3D still on the table
var tools := {}                  # file: Node3D still on the table
var dust := {}                   # index: its mesh
var has_cloth := false
var _dust_centres := {}
var _cloth_scale := 1.0
var _cloth_length := 0.5
var _cloth_up := 1.0          # 0 lying on the table, 1 lifted

var _held_id := ""
var _held: Node3D = null


func setup(h: Node) -> void:
	setup_job(h, "COC 4.9", ROWS, 1)
	_build.call_deferred()


func _build() -> void:
	show_lab_models()
	build_clipboard("FINAL\nINSPECTION", "Checks\n5S\nReport")
	item("Antistatic_Mat.glb", table_spot(0.0, 0.1), 1.3)
	var i := 0
	for t in TOOLS:
		tools[t[0]] = item(t[0], table_spot(-0.9 + i * 0.4, -0.3), 0.5)
		i += 1
	for n in LEFTOVERS.size():
		left[LEFTOVERS[n]["id"]] = _leftover(LEFTOVERS[n], table_spot(-1.3 + n * 0.6, 0.35))
	for n in DUST_SPOTS.size():
		var mark := host.find_child(DUST_SPOTS[n][0], true, false) as Node3D
		var centre: Vector3 = mark.global_position if mark else table_spot(DUST_SPOTS[n][1], DUST_SPOTS[n][2])
		_dust_centres[n] = centre + Vector3(0, 0.012, 0)
		dust[n] = _scatter_dust(n, _dust_centres[n])
	refresh_tracker()
	aim()


func _leftover(spec: Dictionary, pos: Vector3) -> Node3D:
	var node: Node3D
	var trash_file: String = "res://assets/Trash/" + String(TRASH_FILES[spec["id"]][0])
	if ResourceLoader.exists(trash_file):
		node = part_model(trash_file, "COC49_" + spec["id"])
		preload("res://Scripts/coc1/TrashLook.gd").apply(node)
		add_child(node)
		fit(node, float(TRASH_FILES[spec["id"]][1]))
	elif spec["id"] == "ram":
		node = part_model(PARTS + "RAM.glb", "COC49_ram")
		add_child(node)
		fit(node, 0.35)
	else:
		node = Node3D.new()
		node.name = "COC49_" + spec["id"]
		add_child(node)
		var m := MeshInstance3D.new()
		var mat := StandardMaterial3D.new()
		match spec["id"]:
			"battery":
				var c := CylinderMesh.new()
				c.top_radius = 0.06
				c.bottom_radius = 0.06
				c.height = 0.02
				m.mesh = c
				mat.albedo_color = Color(0.75, 0.75, 0.78)
				mat.metallic = 0.8
			"box":
				var b := BoxMesh.new()
				b.size = Vector3(0.34, 0.2, 0.26)
				m.mesh = b
				mat.albedo_color = Color(0.72, 0.56, 0.36)
			"tissue":
				var s := SphereMesh.new()
				s.radius = 0.07
				s.height = 0.1
				m.mesh = s
				mat.albedo_color = Color(0.82, 0.8, 0.74)
			_:
				var b := BoxMesh.new()
				b.size = Vector3(0.36, 0.015, 0.05)
				m.mesh = b
				mat.albedo_color = Color(0.85, 0.2, 0.15)
		m.material_override = mat
		node.add_child(m)
	node.global_position = pos + Vector3(0, 0.06, 0)
	return node


func row_done(i: int) -> bool:
	return [inspected, left.is_empty() and _held_id == "", tools.is_empty(), dust.is_empty(), labelled, audit_set, report_done][i]


func pc_available() -> bool:
	return false


func holding() -> bool:
	return _held != null or has_cloth


func idle_text() -> String:
	if not inspected:
		return "Next: go through the final inspection at the clipboard."
	if _held_id != "":
		return "Next: put the %s in the right place." % _spec(_held_id)["name"]
	if not left.is_empty():
		return "Next: 5S Sort: pick up a leftover from the table."
	if not tools.is_empty():
		return "Next: 5S Set in Order: put the tools back in the toolbox."
	if not dust.is_empty():
		return "Next: 5S Shine: wipe the dusty spots." if has_cloth else "Next: 5S Shine: take the cloth from the toolbox."
	if not labelled:
		return "Next: 5S Standardize: label the storage at the clipboard."
	if not audit_set:
		return "Next: 5S Sustain: set the audit at the clipboard."
	return "Next: fill in and sign the repair report at the clipboard."


func _spec(id: String) -> Dictionary:
	for s in LEFTOVERS:
		if s["id"] == id:
			return s
	return {}


func extra_targets() -> Array:
	var out: Array = []
	var clip_label := ""
	if not inspected:
		clip_label = "Open the final inspection"
	elif left.is_empty() and tools.is_empty() and dust.is_empty() and _held_id == "" and not report_done:
		clip_label = "Open the clipboard"
	if clip_label != "":
		out.append(["clip", clip.global_position + Vector3(0, 0.2, 0), 1.2, clip_label])
	if not inspected:
		return out
	if _held_id != "":
		for kind in ["recycle", "ewaste", "general"]:
			out.append(["bin:" + kind, bin_pos(kind), 0.9, "Put the %s in the %s bin" % [_spec(_held_id)["name"], WHERE[kind]]])
		out.append(["bin:toolbox", toolbox_pos(), 0.9, "Put the %s in the toolbox" % _spec(_held_id)["name"]])
		return out
	for id in left:
		out.append(["item:" + id, (left[id] as Node3D).global_position + Vector3(0, 0.08, 0), 0.32, "Pick up the " + String(_spec(id)["name"])])
	if left.is_empty():
		for t in TOOLS:
			if tools.has(t[0]):
				out.append(["tool:" + t[0], (tools[t[0]] as Node3D).global_position + Vector3(0, 0.08, 0), 0.3, "Pick up the " + String(t[1])])
		if tools.is_empty() and not dust.is_empty():
			if has_cloth:
				for n in dust:
					out.append(["dust:%d" % n, _dust_centres[n], 0.6, "Hold to wipe the dust (or hold the left mouse)"])
			else:
				out.append(["cloth", toolbox_pos(), 0.9, "Take the cloth"])
	return out


func _job_progress() -> void:
	progress()
	finish_when_done(49, "COC 4.9 COMPLETED!", "Task: Final Inspection, 5S & Report\nStatus: SUCCESS!\n\nPassed the final inspection, finished all five 5S steps, disposed of waste under WEEE and the 3Rs, and signed the repair report.")


func room_action(id: String) -> void:
	Global.play_click()
	if id == "clip":
		_open_clip()
	elif id == "cloth":
		if has_cloth:
			return
		hand(&"Pickup")
		has_cloth = true
		_held = part_model(MODELS + "Microfiber_Cloth.glb", "COC49_Cloth")
		add_child(_held)
		_held.scale = Vector3.ONE * _cloth_scale
		_cloth_length = _world_box(_held).get_longest_axis_size()
		_hold_same_size(_held)
		_job_progress()
	elif id.begins_with("item:"):
		_pick_up(id.substr(5))
	elif id.begins_with("bin:"):
		_put(id.substr(4))
	elif id.begins_with("tool:"):
		_tool(id.substr(5))
	elif id.begins_with("dust:"):
		pass      # wiping is held, see step()


## Loose dust: many small flecks of the dust picture thrown around the spot, thicker in the middle.
func _scatter_dust(n: int, centre: Vector3) -> Array:
	var flecks: Array = []
	var picture := load("res://assets/Dust/Dust_Texture.png") as Texture2D
	var size := picture.get_size()
	for i in FLECKS:
		var f := Sprite3D.new()
		f.name = "COC49_Dust%d_%d" % [n, i]
		f.texture = picture
		f.axis = Vector3.AXIS_Y
		f.region_enabled = true
		var patch_size := randf_range(0.12, 0.3) * minf(size.x, size.y)
		f.region_rect = Rect2(randf() * (size.x - patch_size), randf() * (size.y - patch_size), patch_size, patch_size)
		f.pixel_size = randf_range(0.1, 0.26) / patch_size
		var shade := randf_range(0.28, 0.5)
		f.modulate = Color(shade, shade * 0.92, shade * 0.8, randf_range(0.65, 1.0))
		add_child(f)
		var angle := randf() * TAU
		var reach := pow(randf(), 0.7) * 0.5
		f.global_position = centre + Vector3(cos(angle) * reach, randf() * 0.004, sin(angle) * reach)
		f.rotate_y(randf() * TAU)
		flecks.append(f)
	return flecks


## Hold the mouse (or Interact) with the cloth: the dust under the crosshair gets smaller and goes,
## and the hand reaches there and wipes round and round. No dust under it, no wiping.
func step(delta: float) -> void:
	super.step(delta)
	if not has_cloth:
		return
	var arms = host.get("_arms_node")
	var pressed: bool = not get_tree().paused and not locked and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_action_pressed("use_tool") or Input.is_action_pressed("interact"))
	var touched := false
	var point := Vector3.ZERO
	if pressed:
		var cam := host.player_camera as Camera3D
		var forward := -cam.global_transform.basis.z
		if forward.y < -0.05:
			var t: float = (table_spot(0, 0).y - cam.global_position.y) / forward.y
			point = cam.global_position + forward * t
			for n in dust.keys():
				var left_here: Array = []
				for f in dust[n]:
					var fleck := f as Sprite3D
					if Vector2(fleck.global_position.x - point.x, fleck.global_position.z - point.z).length() < WIPE_REACH:
						touched = true
						fleck.scale -= Vector3.ONE * delta * 1.4
						if fleck.scale.x < 0.15:
							fleck.queue_free()
							continue
					left_here.append(fleck)
				dust[n] = left_here
				if left_here.is_empty():
					dust.erase(n)
					_job_progress()
	if arms:
		arms.set_work(&"wipe_flat" if touched else &"")
	# The hand rests on the cloth, flat on the table
	if _held:
		_held.visible = not touched
	if arms:
		arms.work_reach = WIPE_HAND
		rub_cloth(point, Vector3.UP, touched, arms)
		_lay_cloth(point, touched, delta)
	if dust.is_empty():
		free_cloth()
		has_cloth = false
		if arms:
			arms.set_work(&"")
			arms.work_reach = Vector3.ZERO
		if _held:
			_held.queue_free()
		_held = null
		_job_progress()


## The cloth stays under the palm, where rub_cloth puts it, and comes down flat on Table 2. Looking far
## along the table the palm's line runs long, so it is kept within reach of the dust being wiped.
func _lay_cloth(point: Vector3, touched: bool, delta: float) -> void:
	_cloth_up = move_toward(_cloth_up, 0.0 if touched else 1.0, delta / 0.2)
	if _table_cloth == null or not touched:
		return
	var from_dust := _table_cloth.global_position - point
	from_dust.y = 0.0
	_table_cloth.scale = Vector3.ONE * maxf(_cloth_length, WIPE_CLOTH)
	_table_cloth.global_position = point + from_dust.limit_length(WIPE_REACH * 2.0)
	var bottom := _world_box(_table_cloth).position.y
	_table_cloth.global_position.y += table_spot(0, 0).y + 0.002 - bottom + CLOTH_DROP * _cloth_up


## In the hand it looks the size it had on the table, each model in its own proportion.
func _hold_same_size(node: Node3D) -> void:
	var size := node.global_transform.basis.get_scale().x
	hold_in_hand(node, 1.0)
	var grow := size * HELD_LOOK / node.global_transform.basis.get_scale().x
	node.transform = Transform3D(node.transform.basis.scaled(Vector3.ONE * grow), node.transform.origin * grow)


func _pick_up(id: String) -> void:
	if not left.has(id) or _held_id != "":
		return      # a second press before the targets changed
	hand(&"Pickup")
	_held_id = id
	_held = left[id]
	left.erase(id)
	_hold_same_size(_held)
	_job_progress()


func _put(where: String) -> void:
	if _held_id == "":
		return
	var spec := _spec(_held_id)
	if spec["goes"] != where:
		say(String(spec["why"]), true)
		return
	say(String(spec["why"]))
	hand(&"Place" if where == "toolbox" else &"Throw")
	var thrown := _held
	var drop := bin_pos(where) if where != "toolbox" else toolbox_pos()
	_held = null
	_held_id = ""
	_job_progress()
	to_room(thrown)
	var arc := create_tween()
	arc.tween_property(thrown, "global_position", drop + Vector3(0, 0.6, 0), 0.4).set_trans(Tween.TRANS_SINE)
	arc.tween_property(thrown, "global_position", drop - Vector3(0, 0.4, 0), 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await arc.finished
	if is_instance_valid(thrown):
		thrown.queue_free()


func _tool(file: String) -> void:
	if not tools.has(file):
		return
	hand(&"Pickup")
	var node := tools[file] as Node3D
	if file == "Microfiber_Cloth.glb":
		_cloth_scale = node.global_transform.basis.get_scale().x
	node.visible = false
	tools.erase(file)
	_job_progress()


func _open_clip() -> void:
	if not inspected:
		_open_inspection()
	elif not labelled:
		_open_labels()
	elif not audit_set:
		_open_audit()
	else:
		_open_report()


func _open_inspection() -> void:
	var win := open_window("COC49_Inspection", "Final Inspection", Vector2(620, 340))
	var body := body_of(win)
	body.add_child(text_block("Inspect every line before you hand the PC back.", 13))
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
			if CHECKS[idx][1] or seen.get(idx, 0) == 1:
				seen[idx] = 2
				state.text = "✓ OK" if CHECKS[idx][1] else "✓ Fixed"
				state.add_theme_color_override("font_color", Color(0.05, 0.5, 0.2))
				b.disabled = true
			else:
				seen[idx] = 1
				state.text = "✗ Fault"
				state.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
				b.text = CHECKS[idx][2]
		)
	var note := UI.label("", 12, Color(0.75, 0.1, 0.1))
	note.name = "InspectNote"
	body.add_child(note)
	var ok := action_button("Inspection Complete")
	ok.name = "InspectOK"
	ok.pressed.connect(func():
		for i in CHECKS.size():
			if seen.get(i, 0) == 0:
				note.text = "Inspect every line first."
				return
			if seen.get(i, 0) == 1:
				note.text = "A fault is still open: fix it before you hand the PC back."
				return
		inspected = true
		UI.success(win, "Every line of the inspection passed.")
		_job_progress()
	)
	body.add_child(ok)


func _open_labels() -> void:
	var win := open_window("COC49_Labels", "5S Standardize: Storage Labels", Vector2(560, 250))
	var body := body_of(win)
	body.add_child(text_block("Give each drawer one label, so everyone keeps things in the same place.", 13))
	var items: Array = []
	for l in LABELS:
		items.append([l[0], l[1]])
	var picks := form_grid(body, items)
	var note := form_note(body)
	var ok := action_button("Save Labels")
	ok.name = "LabelsOK"
	ok.pressed.connect(func():
		var used := {}
		for i in LABELS.size():
			var picked := picks[i].get_item_text(picks[i].selected)
			if picked != LABELS[i][2] or used.has(picked):
				note.text = "Keep small items on top and the spares at the bottom. Check: " + String(LABELS[i][0])
				return
			used[picked] = true
		labelled = true
		UI.success(win, "The storage labels are right.")
		_job_progress()
	)
	body.add_child(ok)


func _open_audit() -> void:
	var win := open_window("COC49_Audit", "5S Sustain: Audit", Vector2(500, 280))
	var body := body_of(win)
	var picks := form_grid(body, [["5S audit", ["Once only", "Every week"]], ["Done by", ["Nobody", "The lab technician"]]])
	var note := form_note(body)
	var ok := action_button("Save Audit")
	ok.name = "AuditOK"
	ok.pressed.connect(func():
		if picks[0].selected != 2 or picks[1].selected != 2:
			note.text = "5S only lasts when someone checks it every week."
			return
		audit_set = true
		UI.success(win, "The weekly 5S audit was saved.")
		_job_progress()
	)
	body.add_child(ok)


func _open_report() -> void:
	var win := open_window("COC49_Report", "Repair Report", Vector2(620, 430))
	var body := body_of(win)
	body.add_child(UI.label("Date: " + Time.get_date_string_from_system(), 12, UI.DIM))
	var tech := LineEdit.new()
	tech.name = "Field_tech"
	tech.text = Global.player_name if Global.player_name != "" else "User"
	var box := UI.flat(Color.WHITE)
	box.set_border_width_all(1)
	box.border_color = Color(0.75, 0.78, 0.82)
	tech.add_theme_stylebox_override("normal", box)
	tech.add_theme_stylebox_override("focus", box)
	tech.add_theme_color_override("font_color", UI.TEXT)
	body.add_child(UI.label("Technician:", 12))
	body.add_child(tech)
	var items: Array = []
	for r in REPORT:
		items.append([r[0], r[1]])
	var picks := form_grid(body, items)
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
		locked = true
		win.queue_free()
		get_tree().paused = false
		_job_progress()
	)
	body.add_child(submit)
