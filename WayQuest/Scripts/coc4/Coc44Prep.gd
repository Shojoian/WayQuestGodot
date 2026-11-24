# Scripts/coc4/Coc44Prep.gd
# COC 4.4, 4.5 and 4.6 only. 4.4: PPE first, the ESD strap clipped to the case before cleaning, and the
# new cleaning tool models. 4.5: the RJ45 in the hand and the router message in the dialog box. 4.6: the
# contingency plan first. COC_BaseScript creates this node and asks it first on every Interact.
extends "res://Scripts/coc4/Coc4Job.gd"

const TOOLS := [
	["Air_Sprayer", "Air_Duster.glb"],
	["Brush", "ESD_Brush.glb"],
	["Microfiber_Cloth", "Microfiber_Cloth.glb"],
]
const TOOL_FILES := {"Air Sprayer": "Air_Duster.glb", "Brush": "ESD_Brush.glb", "Microfiber Cloth": "Microfiber_Cloth.glb"}
const PLAN := [
	"1. Stay calm and stop using the PC.",
	"2. Check the last good restore point: System_Restore_Point_Baseline.",
	"3. Get the Recovery USB from the desk and insert it.",
	"4. Power on, then run System Restore from System Protection.",
	"5. Restart and confirm that the system works.",
]

var ready_to_work := false
var _strap: Node3D = null


func setup(h: Node) -> void:
	setup_kit(h)
	if h.is_coc4_4:
		_setup_44.call_deferred()
	elif h.is_coc4_5:
		ready_to_work = true
	else:
		build_clipboard("CONTINGENCY\nPLAN", "Read before\nyou start")
		targets = [["plan", clip.global_position + Vector3(0, 0.2, 0), 1.2, "Read the Contingency Plan"]]
		flash(clip)
		show_beacon(clip.global_position)
		h._update_coc4_6_blinking_guides()
		h._update_task_tracker_coc4_6()


func _setup_44() -> void:
	ppe = PPE.new()
	ppe.name = "Coc4Ppe"
	add_child(ppe)
	ppe.setup(host)
	ppe.on_clip_off = func():
		say("You walked too far and the clip came off. Clip it back on the PC case.", true)
		_aim_prep()
	for box in host.coc1_only_models("ToolBox.glb"):
		(box as Node3D).visible = true
	_strap = table_strap(table_spot(0.8, -0.2))
	item("Antistatic_Mat.glb", table_spot(0.0, 0.1), 1.3)
	item("Multimeter.glb", table_spot(1.1, 0.5), 0.55)
	for pair in TOOLS:
		_swap_tool(pair[0], pair[1])
	var spray := host.get_node_or_null("Cleaning_Spray") as Node3D
	if spray:
		var box := _world_box(spray)
		_tool_spots["Cleaning_Spray"] = box.get_center() if box.size != Vector3.ZERO else spray.global_position
	_aim_prep()


## The new model on the table. The mission still finds each tool by its old name, so a pick-up area
## with that name sits on the new model (the old model is gone from the scene or only loses its look).
func _swap_tool(old_name: String, file: String) -> void:
	var new_tool := item(file, table_spot(-0.4, -0.6), 0.55)
	new_tool.set_meta("coc4_old_tool", old_name)
	var old := host.get_node_or_null(NodePath(old_name)) as Node3D
	if old:
		for c in old.get_children():
			if c is MeshInstance3D or (c is Node3D and not c is Area3D):
				(c as Node3D).visible = false
	else:
		old = Node3D.new()
		old.name = old_name
		host.add_child(old)
	var model_box := _world_box(new_tool)
	old.global_position = model_box.get_center() if model_box.size != Vector3.ZERO else new_tool.global_position
	_tool_spots["Brush2" if old_name == "Brush" else old_name] = old.global_position


## The new model leaves the desk with its tool (the base only hides the old node).
func tool_taken(tool_name: String) -> void:
	for pair in TOOLS:
		if tool_name.begins_with(pair[0]):
			for m in host._coc4_models() + get_children():
				if m is Node3D and (m as Node3D).get_meta("coc4_old_tool", "") == pair[0]:
					(m as Node3D).visible = false


func held_tool_path(friendly_name: String) -> String:
	return MODELS + TOOL_FILES[friendly_name] if TOOL_FILES.has(friendly_name) else ""


func row44(i: int) -> bool:
	if ppe == null:
		return false
	var s: Array = host._coc4_4_tasks_status
	return [ppe.gloves and ppe.mask, ppe.strap, s[0], s[1], s[2] or has_tool(), s[2] or ppe.clipped, s[2], s[3], s[4]][i]


const TOOL_NAMES := {"Air_Sprayer": "Air Sprayer", "Brush2": "Brush", "Cleaning_Spray": "Cleaning Spray", "Microfiber_Cloth": "Microfiber Cloth"}
const TOOL_LABELS := {"Air_Sprayer": "air duster", "Brush2": "ESD brush", "Cleaning_Spray": "cleaning spray", "Microfiber_Cloth": "microfiber cloth"}
var _tool_spots := {}


## All four are needed: each one cleans different dust.
## Which tool cleans which dust.
func tool_for(area: String) -> String:
	if area in ["CPU_Dirt", "MOTHERBOARD_Dirt"]:
		return "Brush"
	if area in ["PSU_Side1_Dirt", "PSU_Side2_Dirt", "HHD_Dirt"]:
		return "Air Sprayer"
	if area == "Side_Case_Dirt":
		return "Cleaning Spray"
	return "Microfiber Cloth"


func tool_label(tool_name: String) -> String:
	return {"Brush": "ESD brush", "Air Sprayer": "air duster", "Cleaning Spray": "cleaning spray", "Microfiber Cloth": "microfiber cloth"}.get(tool_name, tool_name)


func has_tool() -> bool:
	for id in TOOL_NAMES:
		if not host._collected_tools.has(TOOL_NAMES[id]):
			return false
	return true


func can_clean() -> bool:
	if host._coc4_4_tasks_status[2] or (ppe != null and ppe.clipped):
		return true
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		say("Clip the ESD strap to the PC case before you clean.", true)
	return false


func _aim_prep() -> void:
	targets = []
	stop_flash()
	hide_beacon()
	var s: Array = host._coc4_4_tasks_status
	if not (ppe.gloves and ppe.mask):
		targets.append(["ppe", toolbox_pos(), 1.0, "Open the toolbox: PPE"])
	elif not ppe.strap and _strap:
		targets.append(["strap", _strap.global_position + Vector3(0, 0.1, 0), 0.6, "Wear the ESD wrist strap"])
	elif s[1] and not s[2] and not has_tool():
		for id in _tool_spots:
			if not host._collected_tools.has(TOOL_NAMES[id]):
				targets.append(["tool:" + id, _tool_spots[id], 0.28, "Pick up the " + TOOL_LABELS[id]])
	elif s[1] and not s[2] and not ppe.clipped:
		targets.append(["ground", clip_pos(), 1.1, "Clip the ESD strap to the PC case (ground)"])
	elif s[2] and ppe.clipped:
		targets.append(["unclip", clip_pos(), 1.1, "Unclip the ESD strap"])
	ready_to_work = ppe.all_on()
	if not targets.is_empty():
		show_beacon(targets[0][1])
	host._update_task_tracker_coc4_4()


var _state_key := ""
var _panel_was_off := false
var _panel_was_on := false


## Cleaning done and the strap unclipped: the side panel is in both hands until it goes back on.
func _carry_side_panel() -> void:
	if host._active_cleaning_tool != "Side Panel":
		return
	if _panel_done.is_valid():
		return
	var vm = host.get("_viewmodel_node")
	if vm:
		vm.visible = false
	if not ppe.clipped:
		carry_panel(1000.0)


## The cloth: the open hand on the dust, with the cloth flat under it.
func _rub_44() -> void:
	var arms = host.get("_arms_node")
	var on: bool = arms != null and arms.work_kind == &"wipe_flat" and host._dirt_raycast_hit_pos != Vector3.ZERO
	# Only the model hides: the hand counts as holding the cloth, so it stays in view while it wipes
	var cloth_model = host.get("_viewmodel_active_model")
	if "Cloth" in String(host._active_cleaning_tool) and cloth_model:
		(cloth_model as Node3D).visible = not on
	if arms:
		var cam: Transform3D = (host.player_camera as Camera3D).global_transform
		var depth: float = maxf(0.8, (host._dirt_raycast_hit_pos - cam.origin).dot(-cam.basis.z))
		rub_cloth(host._dirt_raycast_hit_pos, cam.basis.z, on, arms, 1.0 - maxf(0.72, depth * 0.5) / depth)    # stands off the slanted case


const AIR_LEAN := deg_to_rad(-25.0)  # the duster's top leans to the player's left


const SPRAY_TOP := Vector3(-0.57, 0.65, 0.48)   # the bottle's top as the hand takes it, camera space


const AIR_IN_HAND := Vector3(-0.02, 0.0, 0.0)   # the can sits in the fingers, camera space


## The tool stays in the fist and turns there, so the brush head or the nozzle faces the crosshair.
func aim_tool(arms: Node, kind: StringName) -> void:
	var vm := host.get("_viewmodel_node") as Node3D
	var tool_name := String(host._active_cleaning_tool)
	arms.work_reach = Vector3(-0.02, 0.03, -0.04) if kind != &"" and "Brush" in tool_name else Vector3.ZERO
	if vm == null or not ("Air" in tool_name or "Spray" in tool_name or "Brush" in tool_name):
		return
	var base: Transform3D = host._tool_grip_base
	var cam := host.player_camera as Camera3D
	var socket := (vm.get_parent() as Node3D).global_transform
	var target: Vector3 = cam.global_transform * Vector3(0, 0, -1.0)
	var want: Vector3 = (socket.basis.inverse() * (target - socket.origin)).normalized()
	# The brush head is its -Z end, the duster's straw points along +Z, the spray bottle sprays from its top
	var spin: Basis
	if "Brush" in tool_name:
		spin = Basis(Quaternion((base.basis * Vector3(0, 0, -1)).normalized(), want))
	else:
		# Upright like the player would hold it, with the nozzle (+Z of the model) on the crosshair
		var up_view: Vector3 = (socket.basis.inverse() * cam.global_transform.basis.y).normalized()
		var up: Vector3 = (up_view - want * up_view.dot(want)).normalized()
		if "Air" in tool_name:
			up = up.rotated(want, AIR_LEAN)
		spin = Basis(up.cross(want).normalized(), up, want) * base.basis.orthonormalized().inverse()
	vm.transform = Transform3D(spin * base.basis, spin * base.origin)
	if "Cleaning" in tool_name:
		vm.transform = _spray_hold(socket, cam.global_transform, target, base)
	elif "Air" in tool_name:
		vm.position += socket.basis.inverse() * (cam.global_transform.basis * AIR_IN_HAND)
	var particles := host.get("_cleaning_particles") as GPUParticles3D
	if particles and not "Brush" in tool_name:
		particles.position = Vector3(0, 0.207, 0.088) if "Air" in tool_name else Vector3(0, 0.087, 0.005)
		var from := vm.global_transform * particles.position
		(particles.process_material as ParticleProcessMaterial).direction = (vm.global_transform.basis.inverse() * (target - from)).normalized()


## The bottle keeps one pose from pick up to spraying: as the hand takes it, only turned on its own
## axis so the nozzle faces the crosshair. Set in camera space, so the pumping hand does not swing it.
func _spray_hold(socket: Transform3D, view: Transform3D, target: Vector3, base: Transform3D) -> Transform3D:
	var top := SPRAY_TOP.normalized()
	var aim: Vector3 = (view.basis.inverse() * (target - socket.origin)).normalized()
	var front := (aim - top * aim.dot(top)).normalized()
	var held := Basis(top.cross(front), top, front)
	var fit := (socket.basis.inverse() * view.basis * held).orthonormalized()
	return Transform3D(fit * Basis.from_scale(base.basis.get_scale()), base.origin)


## Held tools are drawn solid, so they do not show their inside.
var _solid_for := ""


func _solid_tool() -> void:
	var tool_name := String(host._active_cleaning_tool)
	var vm = host.get("_viewmodel_node")
	if tool_name != _solid_for and vm:
		_solid_for = tool_name
		_solid(vm)


## The cans are held the same way from pick up on, also before the strap is clipped.
func _hold_cans() -> void:
	var arms = host.get("_arms_node")
	var tool_name := String(host._active_cleaning_tool)
	if arms and host._tool_in_hand and ("Air" in tool_name or "Cleaning" in tool_name):
		(arms.get_node("Sway") as Node3D).rotation = Vector3.ZERO     # the fist does not dip while it sprays
		aim_tool(arms, arms.work_kind)


## A held tool is lifted so it shows above the tool bar.
func _raise_hand() -> void:
	var arms = host.get("_arms_node")
	if arms == null:
		return
	var tool_name := String(host._active_cleaning_tool)
	var holding_tool: bool = tool_name != "" and not "Panel" in tool_name
	var beside := 0.02
	if "Air" in tool_name:
		beside = -0.03
	elif "Cleaning" in tool_name:
		beside = 0.05
	arms.hold_raise = Vector3(beside, 0.1, -0.02) if holding_tool and arms.work_kind != &"wipe_flat" else Vector3.ZERO    # beside the tool bar, tool leaning in to the crosshair
	if not holding_tool:
		arms.work_reach = Vector3.ZERO


func step(delta: float) -> void:
	super.step(delta)
	if host.is_coc4_4 and ppe:
		var s: Array = host._coc4_4_tasks_status
		if s[1] and not _panel_was_off:
			take_panel(0.7)
		_panel_was_off = s[1]
		_carry_side_panel()
		if s[3] and not _panel_was_on:
			_panel_was_on = true
			side_panel(false)
			place_panel(func(): side_panel(true))
		_rub_44()
		_raise_hand()
		_solid_tool()
		_hold_cans()
		var key := str(s, ppe.clipped, host._collected_tools.size())
		if key != _state_key:
			_state_key = key
			_aim_prep()
		_guide_44()
		_phone_dialog()
	elif host.is_coc4_5:
		_cable_in_hand()
	elif host.is_coc4_6:
		_usb_in_hand()


## Phones: while the tool bar is at the bottom, the dialog box is a small one at the top left.
var _box_home: Array = []


func _phone_dialog() -> void:
	var box := host.get_node_or_null("UI/StatusPanel") as Control
	var away: bool = Global.mobile_ui != null and host.get_node_or_null("UI/RobloxHotbarHUD") != null
	if box == null or away == not _box_home.is_empty():
		return
	if not away:
		for side in 4:
			box.set_anchor_and_offset(side, _box_home[side], _box_home[4 + side], true)
		_box_home = []
		return
	_box_home = [box.anchor_left, box.anchor_top, box.anchor_right, box.anchor_bottom, box.offset_left, box.offset_top, box.offset_right, box.offset_bottom]
	box.set_anchors_preset(Control.PRESET_TOP_LEFT)
	box.offset_left = 10.0
	box.offset_top = 12.0
	box.offset_right = 290.0
	box.offset_bottom = 84.0


## The blue dot over the next thing to aim at, once PPE is on.
func _guide_44() -> void:
	if not ready_to_work or not targets.is_empty():
		return
	var s: Array = host._coc4_4_tasks_status
	if not s[0]:
		show_beacon(node_pos("AssemblyArea/Remove_Plug_Cable"))
	elif not s[1]:
		show_beacon(node_pos("AssemblyArea/Side_Panel"))
	elif not s[2] and ppe.clipped:
		var area := _dust_for_tool()
		var arms = host.get("_arms_node")
		if area and arms and arms.work_kind == &"":
			show_beacon(host._get_dirt_area_center(area) - Vector3(0, 0.7, 0))
		else:
			hide_beacon()
	else:
		hide_beacon()


## The next dust the tool in hand can clean: the blue dot shows where to take it.
func _dust_for_tool() -> Node3D:
	for key in host._dirt_node_progress:
		if host._dirt_node_progress[key] < 100.0 and tool_for(key) == String(host._active_cleaning_tool):
			return host.get_node_or_null("Dirt_PC_Case/" + String(key)) as Node3D
	return null


## COC 4.5: the end still to plug in sits in the fist, the same way as COC 2.2.
func _cable_in_hand() -> void:
	var cm := host.get_node_or_null("CableManager")
	var held = cm.get("held_connector") if cm else null
	_rj45 = held if held and is_instance_valid(held) else null
	var arms = host.get("_arms_node")
	if _rj45 and arms and not _rj45.has_meta("coc4_in_hand"):
		_rj45.set_meta("coc4_in_hand", true)
		arms.hold_item(_rj45, "lan_cable")


## COC 4.6: the USB drive on the thumb, its connector forward, with the hand lifted above the dialog box
## (inside the fist none of it showed).
const USB_ON_THUMB := Vector3(-0.05, 0.02, 0.02)      # socket space
const USB_ENLARGE := 1.3
const USB_RAISE := Vector3(-0.04, 0.12, -0.02)


func _usb_in_hand() -> void:
	var usb = host.get("_coc4_6_held_usb_mesh")
	_usb = usb if usb and is_instance_valid(usb) else null
	var arms = host.get("_arms_node")
	if arms == null:
		return
	if _usb and not _usb.has_meta("coc4_in_hand"):
		_usb.set_meta("coc4_in_hand", true)
		arms.hold_item(_usb, "usb")
		_usb.transform = Transform3D(_usb.transform.basis * USB_ENLARGE, _usb.position + USB_ON_THUMB)
	arms.hold_raise = USB_RAISE if _usb else Vector3.ZERO


var _rj45: Node3D = null
var _usb: Node3D = null


func holding() -> bool:
	return _rj45 != null or _usb != null or super.holding()


func idle_text() -> String:
	var base_prompt := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if host.is_coc4_4 and ppe and ppe.clipped and host._coc4_4_tasks_status[2]:
		return "Next: unclip the ESD strap."
	# (On phones the same prompt reads "Tap the Interact button ...", see InputPrompts.)
	if base_prompt and (base_prompt.text.begins_with("Press [E]") or base_prompt.text.begins_with("Tap the Interact button")):
		return base_prompt.text          # aiming at the next thing: the mission's own E prompt shows
	if host.is_coc4_6:
		return "" if ready_to_work else "Next: read the Contingency Plan on the blinking clipboard."
	if host.is_coc4_5:
		if host._coc4_5_router_power_cycling:
			return "Power Cycling Router... (%.1fs)" % maxf(host._coc4_5_router_power_cycle_timer, 0.0)
		if host._coc4_5_router_success_timer > 0.0:
			return "✓ Router Power Cycle Successful!"
		return ""
	if ppe == null:
		return ""
	var s: Array = host._coc4_4_tasks_status
	if not (ppe.gloves and ppe.mask):
		return "Next: open the toolbox and put on your gloves and mask."
	if not ppe.strap:
		return "Next: wear the ESD wrist strap from the table."
	if not s[0]:
		return "Next: aim at the blue dot at the back of the Main PC and press E to unplug."
	if not s[1]:
		return "Next: aim at the side of the Main PC and press E to remove the panel."
	if not s[2] and not has_tool():
		return "Next: pick up all 4 cleaning tools from Table 2."
	if not s[2] and not ppe.clipped:
		return "Next: clip the ESD strap to the Main PC case."
	if not s[2]:
		if Global.mobile_ui != null:
			return ""          # phones: no box once the tools are in the hand
		return "Next: keys 1-4 pick a tool, then hold the mouse on the dust at the blue dot."
	if ppe.clipped:
		return "Next: unclip the ESD strap."
	if not s[3]:
		return "Next: put the side panel back."
	return "Next: plug in the power, turn on the UPS, then the PC."


## True while this step takes the Interact key: nothing else in the mission opens before it.
func try_interact() -> bool:
	if get_tree().paused:
		return true
	if host.is_coc4_4 and ready_to_work:
		if looked.begins_with("tool:"):
			host._pickup_cleaning_tool(looked.substr(5))
			_aim_prep()
			return true
		if looked == "ground":
			ppe.clip_to(clip_pos())
			hand(&"Plug")
			_aim_prep()
			return true
		if looked == "unclip":
			ppe.unclip()
			hand(&"Plug")
			Global.play_click()
			_aim_prep()
			return true
		if host._coc4_4_tasks_status[2] and not host._coc4_4_tasks_status[3] and ppe.clipped:
			say("Unclip the ESD strap before you close the PC.", true)
			return true
		return false
	if ready_to_work:
		return false
	match looked:
		"ppe":
			ppe.open_form(self, _aim_prep)
		"strap":
			ppe.wear_strap()
			if _strap:
				_strap.visible = false
			Global.play_click()
			_aim_prep()
		"plan":
			_open_plan()
		_:
			say(idle_text(), true)
	return true


func _open_plan() -> void:
	var win := open_window("COC46_Plan", "Contingency Plan", Vector2(520, 280))
	var body := body_of(win)
	body.add_child(text_block("If the PC stops working after an update or a virus:", 13))
	for line in PLAN:
		body.add_child(text_block(line, 13))
	var ok := action_button("I Understand")
	ok.name = "PlanOK"
	ok.pressed.connect(func():
		ready_to_work = true
		targets = []
		stop_flash()
		hide_beacon()
		win.queue_free()
		host._update_coc4_6_blinking_guides()
		host._update_task_tracker_coc4_6()
	)
	body.add_child(ok)
