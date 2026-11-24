# Scripts/coc2/Coc21Job.gd
# COC 2.1 only: the cable job around the crimping game.
#   - Job ticket: says which cable this job needs, picked at random. A wrong choice in the cable menu is
#     refused, and a cable wired for the other type fails even though the tester accepts both.
#   - Route board: choose the route (away from walkways and power cables) and the length to cut.
#   - Cut and strip: hold with the cutter in the hand, before the wires fan out.
#   - Cable run: after the test the LAN cable is in the hand: plug it into the router, then into the
#     outlet by table 2. The RJ45_TO_Table2 node (socket and wire) shows once both ends are in.
# The ticket is a clipboard like the COC 1.1 spec card, on the scene's Clipboard_for_COC2 node, blinking
# blue until the ticket and the route are done (first Interact reads it, the second plans the route).
# The crimping chair starts blinking after that.
# COC_BaseScript creates this node in _apply_coc2_props and calls the hooks below.
extends "res://Scripts/coc2/Coc2Kit.gd"

## The fist hid the whole cutter: it is larger, in front of the thumb (socket space), and both hands are lifted.
const CUTTER_IN_FRONT := Vector3(-0.096, 0.03, 0.02)
const CUTTER_ENLARGE := 1.5
const CUT_RAISE := Vector3(0, 0.07, 0)
const CUTTER_MODEL := "res://assets/TOOLS/Models_2/CableCutterStripper.glb"
const LAN_MODEL := "res://assets/RJ45 Assets/RJ45-Crimpt.glb"
const HOLD_SECONDS := 1.2
const JOBS := [
	{"type": "straight", "name": "Straight-Through (T568B on both ends)",
		"text": "Run a new network drop from the router on the main table to the outlet by PC_1. A router connects to a PC with a straight-through cable."},
	{"type": "crossover", "name": "Crossover (T568A on one end, T568B on the other)",
		"text": "Link the old hub on the main table to the old hub by PC_1. Those hubs have no Auto-MDI and are the same kind of device, so they need a crossover cable."},
]
const ROUTES := [
	{"id": "aisle", "name": "Straight across the middle aisle", "ok": false, "why": "People walk there. A cable on the floor is a trip hazard and gets damaged."},
	{"id": "power", "name": "Along the extension cords, taped to the power cables", "ok": false, "why": "Network cable next to power cables picks up interference. Keep them apart."},
	{"id": "tables", "name": "Along the back edges of the tables, by the table legs between them", "ok": true, "why": ""},
]
const LENGTHS := ["8 m", "13 m", "30 m"]
const RIGHT_LENGTH := "13 m"

var job: Dictionary = {}
var ticket_read := false
var route_done := false
var cut_done := false
var run_started := false
var run_done := false

var _lan_in_hand: Node3D = null  # the finished cable, carried to the router and the outlet
var _router_plugged := false
const LEFT_SETTLE := 0.6        # seconds the left hand takes to close on the cable
var _left_settle := 0.0
var _left_grip := Vector3.ZERO
var _cutter_tip := Vector3.ZERO  # the cutter's jaws, in its own space
var _cut_panel: Control = null
var _cut_stage := 0              # 0 cut, 1 strip
var _cut_progress := 0.0
var _cut_held := false
var _cut_done_cb := Callable()
var _cutter: Node3D = null
var _wrong_open := false
var _clip: Node3D = null
var _wire: Node3D = null         # the 3D blue cable held across both hands
var _wire_main: MeshInstance3D = null
var _wire_tail: MeshInstance3D = null
var _wire_pairs: Array[MeshInstance3D] = []


func setup(h: Node, job_index: int = -1) -> void:
	setup_kit(h)
	job = JOBS[job_index if job_index >= 0 else randi() % JOBS.size()]
	var tool_pos := node_pos("CRIMPING_TOOL", Vector3(-13.9, 6.7, -2.0))
	var clip_pos := _build_clipboard(tool_pos + Vector3(0, 0, -1.6))
	targets = [["clipboard", clip_pos + Vector3(0, 0.25, 0), 1.3, "Read the Job Ticket"]]
	flash(_clip)


func idle_text() -> String:
	if not ticket_read:
		return "Next: read the Job Ticket on the blinking clipboard."
	if not route_done:
		return "Next: use the clipboard again to plan the cable route."
	if run_started and not run_done:
		return "Next: plug the cable into the outlet by table 2." if _router_plugged else "Next: plug the cable into the router on the main table."
	if not cut_done:
		return "Next: go to the crimping chair."
	return ""


## The job ticket on a clipboard, like the COC 1.1 spec card. Returns where it lies.
func _build_clipboard(fallback: Vector3) -> Vector3:
	var clip := Node3D.new()
	clip.name = "COC21_JobTicket"
	add_child(clip)
	_clip = clip
	var spot := host.find_child("Clipboard_for_COC2", true, false) as Node3D
	clip.global_position = spot.global_position if spot else fallback
	if spot:
		clip.global_rotation = spot.global_rotation
	clip.rotate_y(PI)      # the text reads the right way up from where the player stands
	clip.add_child(_clip_box(Vector3(0.52, 0.025, 0.72), Vector3(0, 0.0125, 0), Color(0.55, 0.38, 0.22)))
	clip.add_child(_clip_box(Vector3(0.44, 0.006, 0.6), Vector3(0, 0.028, 0.03), Color(0.96, 0.96, 0.93)))
	clip.add_child(_clip_box(Vector3(0.2, 0.03, 0.07), Vector3(0, 0.035, -0.31), Color(0.75, 0.76, 0.8)))
	clip.add_child(_clip_text("JOB TICKET
CABLE JOB", 64, Color(0.1, 0.15, 0.3), Vector3(0, 0.034, -0.08)))
	clip.add_child(_clip_text("Cable type
Route", 40, Color(0.3, 0.32, 0.38), Vector3(0, 0.034, 0.14)))
	return clip.global_position


func _clip_box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	return m


func _clip_text(text: String, font_size: int, color: Color, pos: Vector3) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = font_size
	l.pixel_size = 0.0016
	l.modulate = color
	l.outline_size = 0
	l.rotation.x = -PI * 0.5
	l.position = pos
	return l


# ------------------------------------------------------------------------------
# Hooks called by COC_BaseScript
# ------------------------------------------------------------------------------

func try_interact() -> bool:
	if looked == "clipboard":
		if ticket_read:
			_open_route_board()
		else:
			_open_ticket()
		return true
	if looked == "router" or looked == "outlet":
		_plug_cable()
		return true
	return false


## The crimping chair waits for the plan, and is done with once the cable is being run.
func can_crimp() -> bool:
	if run_started:
		return false
	if not ticket_read:
		say("Read the Job Ticket first: it says which cable to make.", true)
		return false
	if not route_done:
		say("Plan the cable route first: it tells you how much cable to cut.", true)
		return false
	return true


## Crimp End A sits on the left: the Task Progress is on the right now.
func on_game_ready() -> void:
	var btn = host.active_crimping_game.crimp_button as Control
	btn.anchor_left = 0.0
	btn.anchor_right = 0.0
	btn.anchor_top = 0.5
	btn.anchor_bottom = 0.5
	btn.offset_left = 40
	btn.offset_right = 300
	btn.offset_top = -34
	btn.offset_bottom = 34


## The cable menu. False refuses the choice; the menu stays open.
func check_type(is_straight: bool) -> bool:
	if is_straight == (job["type"] == "straight"):
		return true
	_alert("Wrong cable", "The Job Ticket asks for: %s." % job["name"])
	return false


## True while the cutter is in the hand.
func tool_out() -> bool:
	return _cut_panel != null


## True while the finished LAN cable is in the hand.
func holding_lan() -> bool:
	return _lan_in_hand != null


## The tester failed: back to laying the wires from end A.
func restart_wiring() -> void:
	for i in range(2, 6):
		host._coc2_1_tasks_status[i] = false
		host._coc2_1_task_errors[i] = false
	host._update_task_tracker_coc2_1()
	var cg = host.active_crimping_game
	if cg and is_instance_valid(cg):
		cg.queue_free()
	host.active_crimping_game = null
	host._ensure_crimping_game_instantiated()


## The crimping game starts after the cable has been cut and stripped.
func start_cut(done: Callable) -> void:
	if _cut_panel:
		return     # the menu can report the choice twice; one panel only
	_cut_done_cb = done
	_cut_stage = 0
	_cut_progress = 0.0
	_build_cut_panel()
	_cutter = Node3D.new()
	_cutter.name = "COC21_Cutter"
	var scene := load(CUTTER_MODEL) as PackedScene
	if scene:
		_cutter.add_child(scene.instantiate())
	add_child(_cutter)
	var info := hold_in_hand(_cutter, 1.6)
	_cutter.transform = Transform3D(Basis(Vector3.BACK, PI)) * _cutter.transform   # blades up, grip in the fist
	_cutter.transform = Transform3D(_cutter.transform.basis * CUTTER_ENLARGE, _cutter.position + CUTTER_IN_FRONT)
	if not info.is_empty():
		var box: AABB = host.get("_arms_node")._items_aabb(_cutter)
		var axis: Vector3 = info["axis"]
		_cutter_tip = (info["top"] as Vector3) - axis * absf(box.size.dot(axis.abs())) * 0.9
	add_left_hand()
	var arms = host.get("_arms_node")
	if arms:
		arms.hold_raise = CUT_RAISE
		if _left_arm:
			_left_arm.position = CUT_RAISE * float(arms.view_scale)      # the left hand does not follow the raise
	_left_settle = LEFT_SETTLE
	_build_wire()


## The tester passed. False while the job is not over: wrong wiring for the ticket, or the cable run.
func ready_to_complete() -> bool:
	if run_done:
		return true
	if run_started or _wrong_open:
		return false
	if not _wiring_matches():
		_wrong_wiring()
		return false
	_start_run()
	return false


func _wiring_matches() -> bool:
	var cg = host.active_crimping_game
	if cg == null or not is_instance_valid(cg):
		return true
	var same_ends: bool = cg.slots_data_a == cg.slots_data_b
	return same_ends == (job["type"] == "straight")


func _wrong_wiring() -> void:
	_wrong_open = true
	var win := _alert("Tester passed, but this is not the job", "The cable works, yet you wired the wrong type. The Job Ticket asks for: %s. Terminate the cable again." % job["name"])
	win.tree_exiting.connect(func():
		_wrong_open = false
		restart_wiring()
	)


# ------------------------------------------------------------------------------
# Job ticket and route board
# ------------------------------------------------------------------------------

func _alert(title: String, text: String) -> PanelContainer:
	var win := open_window("COC21_Alert", title, Vector2(460, 210))
	var body := body_of(win)
	body.add_child(text_block(text))
	var ok := action_button("OK")
	ok.pressed.connect(win.queue_free)
	body.add_child(ok)
	GameAudio.play("error", -10.0)
	return win


func _open_ticket() -> void:
	var win := open_window("COC21_Ticket", "Job Ticket", Vector2(560, 320))
	var body := body_of(win)
	body.add_child(UI.label("JOB TICKET: Network cable installation", 17))
	body.add_child(text_block(job["text"]))
	body.add_child(UI.label("Cable to make: " + job["name"], 14, UI.ACCENT))
	body.add_child(text_block("Follow the route on the board. Keep network cable away from walkways and power cables.", 12, UI.DIM))
	var ok := action_button("I have read the job ticket")
	ok.pressed.connect(func():
		win.queue_free()
		if not ticket_read:
			ticket_read = true
			host._update_task_tracker_coc2_1()
			targets[0][3] = "Plan the Cable Route"
			say("Next: use the clipboard again to plan the cable route.")
	)
	body.add_child(ok)


func _open_route_board() -> void:
	var win := open_window("COC21_Board", "Cable Route Plan", Vector2(620, 420))
	var body := body_of(win)
	body.add_child(UI.label("From the Main PC on the main table to PC_1's table: which route?", 15))
	var note := text_block("", 12, UI.DIM)
	note.name = "Note"
	var lengths := HBoxContainer.new()
	lengths.name = "Lengths"
	lengths.add_theme_constant_override("separation", 8)
	lengths.visible = false
	for r in ROUTES:
		var b := action_button(r["name"], false)
		b.name = "Route_" + r["id"]
		b.pressed.connect(func():
			if r["ok"]:
				note.add_theme_color_override("font_color", UI.TEXT)
				note.text = "Good route. It measures 12 m. How much cable do you cut? Leave a little slack for the ends."
				lengths.visible = true
			else:
				note.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
				note.text = r["why"]
				lengths.visible = false
				GameAudio.play("error", -10.0)
		)
		body.add_child(b)
	body.add_child(note)
	for l in LENGTHS:
		var b := action_button(l, false)
		b.name = "Length_" + l.replace(" ", "")
		b.pressed.connect(func():
			if l == RIGHT_LENGTH:
				win.queue_free()
				route_done = true
				targets = []
				stop_flash()
				host._start_coc2_1_chair_flashing()
				host._update_task_tracker_coc2_1()
				say("Route planned. Go to the blinking crimping chair.")
			elif l == "8 m":
				note.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
				note.text = "Too short: the route is 12 m."
				GameAudio.play("error", -10.0)
			else:
				note.add_theme_color_override("font_color", Color(0.75, 0.1, 0.1))
				note.text = "Too long: a lot of waste, and spare loops get in the way. Leave about 1 m of slack."
				GameAudio.play("error", -10.0)
		)
		lengths.add_child(b)
	body.add_child(lengths)


# ------------------------------------------------------------------------------
# Cut and strip
# ------------------------------------------------------------------------------

func _build_cut_panel() -> void:
	_cut_panel = PanelContainer.new()
	_cut_panel.name = "COC21_Cut"
	_cut_panel.offset_left = 24       # top left, clear of both hands
	_cut_panel.offset_right = 464
	_cut_panel.offset_top = 40
	_cut_panel.offset_bottom = 174
	if Global.mobile_ui != null:
		_cut_panel.offset_right = 300         # phones: below the Task Progress, at the left edge
		_cut_panel.offset_top = 170
		_cut_panel.offset_bottom = 304
	var sb := UI.flat(Color.WHITE)
	sb.set_content_margin_all(14)
	sb.set_border_width_all(1)
	sb.border_color = UI.ACCENT
	_cut_panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(_cut_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_cut_panel.add_child(v)
	var title := UI.label("", 15)
	title.name = "Title"
	v.add_child(title)
	var bar := ProgressBar.new()
	bar.name = "Bar"
	bar.max_value = 1.0
	bar.show_percentage = false
	bar.custom_minimum_size.y = 12
	v.add_child(bar)
	var hold := action_button("")
	hold.name = "Hold"
	hold.custom_minimum_size.y = 44
	hold.button_down.connect(func(): _cut_held = true)
	hold.button_up.connect(func(): _cut_held = false)
	v.add_child(hold)
	_refresh_cut_panel()


func _refresh_cut_panel() -> void:
	var key := "" if host._is_mobile() else "  [E]"
	(_cut_panel.find_child("Title", true, false) as Label).text = "Cut 13 m of UTP cable" if _cut_stage == 0 else "Strip about 2.5 cm of the jacket"
	(_cut_panel.find_child("Hold", true, false) as Button).text = ("Hold to Cut" if _cut_stage == 0 else "Hold to Strip") + key
	(_cut_panel.find_child("Bar", true, false) as ProgressBar).value = _cut_progress


## The blue cable: held in the left hand, running through the cutter in the right.
func _build_wire() -> void:
	var arms = host.get("_arms_node")
	if arms == null:
		return
	_wire = Node3D.new()
	_wire.name = "COC21_Wire"
	arms.add_child(_wire)
	_wire_main = _tube(Color(0.15, 0.4, 0.9), 0.007)
	_wire_tail = _tube(Color(0.15, 0.4, 0.9), 0.007)
	_wire_pairs.clear()
	for col in [Color(0.9, 0.45, 0.0), Color(0.0, 0.6, 0.2), Color(0.1, 0.35, 0.9), Color(0.45, 0.25, 0.1)]:
		var pair := _tube(col, 0.002)
		pair.visible = false
		_wire_pairs.append(pair)


func _tube(color: Color, radius: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = 1.0
	mesh.radial_segments = 10
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.no_depth_test = true
	mat.render_priority = 99
	m.material_override = mat
	_wire.add_child(m)
	return m


## Stretches `tube` (a 1 m cylinder along Y) from `a` to `b`.
func _span(tube: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	var y := b - a
	var length := maxf(y.length(), 0.001)
	y /= length
	var x := y.cross(Vector3.BACK)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	tube.transform = Transform3D(Basis(x, y * length, x.cross(y)), (a + b) * 0.5)


## The cable runs from the left fist to the cutter's jaws; the stages only change where it ends.
func _update_wire() -> void:
	var arms = host.get("_arms_node")
	if _wire == null or arms == null or arms.right_socket == null or _cutter == null:
		return
	var back: Transform3D = (arms as Node3D).global_transform.affine_inverse()
	var left := _left_grip
	var jaw: Vector3 = back * _cutter.to_global(_cutter_tip)
	var dir := (jaw - left).normalized()
	if _cut_stage == 0:
		_span(_wire_main, left, jaw)
		if _wire_tail:
			_span(_wire_tail, jaw, jaw + dir * 0.13)
		return
	var jacket_end := jaw - dir * _cut_progress * 0.05
	_span(_wire_main, left, jacket_end)
	for i in _wire_pairs.size():
		_wire_pairs[i].visible = _cut_progress > 0.02
		var off := Vector3(0, (float(i) - 1.5) * 0.003, 0)
		_span(_wire_pairs[i], jacket_end + off, jaw + off)


func step(delta: float) -> void:
	if _cut_panel:
		if _left_settle > 0.0:     # the left hand takes its grip, then stays still: only the right one works
			_left_settle -= delta
			sync_left_hand()
			_left_grip = _grip_point()
		_step_cut(delta)
		_update_wire()


## Where the left fist holds the cable: the right socket, mirrored.
func _grip_point() -> Vector3:
	var arms = host.get("_arms_node")
	if arms == null or arms.right_socket == null:
		return Vector3.ZERO
	var right: Vector3 = (arms as Node3D).global_transform.affine_inverse() * (arms.right_socket as Node3D).global_position
	return Vector3(-right.x, right.y, right.z)


func _step_cut(delta: float) -> void:
	var holding := _left_settle <= 0.0 and (_cut_held or Input.is_action_pressed(&"interact"))
	var arms = host.get("_arms_node")
	if arms:
		arms.set_work(&"spray" if holding else &"")
	if holding:
		_cut_progress += delta / HOLD_SECONDS
	if _cut_progress >= 1.0:
		_cut_progress = 0.0
		_cut_stage += 1
		GameAudio.play("place", -8.0)
		if _cut_stage == 1:
			_drop_tail()
		if _cut_stage > 1:
			_finish_cut()
			return
	_refresh_cut_panel()


## The cut-off end falls away.
func _drop_tail() -> void:
	var tail := _wire_tail
	_wire_tail = null
	if tail == null:
		return
	var tw := create_tween()
	tw.tween_property(tail, "position", tail.position + Vector3(0.04, -0.3, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(tail.hide)


func _finish_cut() -> void:
	remove_left_hand()
	if _wire:
		_wire.queue_free()
		_wire = null
	_cut_panel.queue_free()
	_cut_panel = null
	_cut_held = false
	cut_done = true
	var arms = host.get("_arms_node")
	if arms:
		arms.set_work(&"")
		arms.hold_raise = Vector3.ZERO
	if _cutter:
		_cutter.queue_free()
		_cutter = null
	host._update_task_tracker_coc2_1()
	if _cut_done_cb.is_valid():
		_cut_done_cb.call()


# ------------------------------------------------------------------------------
# Cable run
# ------------------------------------------------------------------------------

func _start_run() -> void:
	run_started = true
	var cg = host.active_crimping_game
	if cg and is_instance_valid(cg):
		cg.queue_free()
	host.active_crimping_game = null
	host.exit_crimping_mode()
	_lan_in_hand = Node3D.new()
	_lan_in_hand.name = "lan_cable"
	var scene := load(LAN_MODEL) as PackedScene
	if scene:
		_lan_in_hand.add_child(scene.instantiate())
	add_child(_lan_in_hand)
	hold_in_hand(_lan_in_hand)
	_aim_plug()
	say("Cable tested. Plug it into the router on the main table.")


func _aim_plug() -> void:
	if _router_plugged:
		var outlet := host.find_child("RJ45WallOutlet", true, false) as Node3D
		var pos := outlet.global_position if outlet else node_pos("pc_1", Vector3(2.9, 6.4, 4.3))
		targets = [["outlet", pos, 1.2, "Plug the cable into the outlet"]]
		flash(outlet)
	else:
		var router := host.get_node_or_null("AssemblyArea/Router") as Node3D
		targets = [["router", node_pos("AssemblyArea/Router", Vector3(-0.1, 6.1, -6.1)), 1.2, "Plug the cable into the router"]]
		flash(router)


## Plugs the carried cable in: the router first, then the outlet, like the cable in COC 2.2.
func _plug_cable() -> void:
	host._arm_action(&"Insert")
	GameAudio.play("place", -8.0)
	stop_flash()
	if not _router_plugged:
		_router_plugged = true
		var socket: Node3D = host.coc2_table2_cable()
		if socket:
			host.show_coc2_table2_cable(socket)
		_aim_plug()
		host._update_task_tracker_coc2_1()
		return
	targets = []
	if _lan_in_hand:
		_lan_in_hand.queue_free()
		_lan_in_hand = null
	run_done = true
	host._update_task_tracker_coc2_1()
	say("Cable connected from the router to table 2.")
	await get_tree().create_timer(1.5).timeout
	host._show_coc2_1_quest_completed_modal()
