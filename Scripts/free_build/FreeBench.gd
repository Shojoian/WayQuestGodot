# Scripts/free_build/FreeBench.gd
# Free Build only (not Random Quests): building the main PC standing up, the same way as COC 1.1,
# with the parts cabinet in place of TABLE_2. No chair and no parts list.
#  - A part taken from the cabinet goes straight into the hand(s) (not into the inventory).
#  - Aim at its place in the PC and press Interact: it goes in when everything under it is in
#    (the motherboard before the RAM, the CPU before the cooler, thermal paste before the cooler,
#    every inside part before the side panel). Otherwise it goes back to the cabinet.
#  - Aim at a part in the PC and press Interact: it comes out into the hand(s) when nothing that sits
#    on it is still in. Carry it back to the cabinet (Interact on the cabinet puts it away).
#  - One part at a time: with a part in the hands nothing else can be taken or used.
# COC_BaseScript creates it with the Free Build inventory (_create_free_build_pcs).
extends "res://Scripts/coc1/Coc11Bench.gd"

var _wrote_status := false


func setup(host_node: Node3D) -> void:
	host = host_node


## Not while seated, in a window or on a PC screen.
func _busy() -> bool:
	if host.is_assembly_mode or host.get_tree().paused or host._any_monitor_open():
		return true
	var inv = host.get("_free_inventory")
	return inv != null and inv.is_open()


func _process(delta: float) -> void:
	if host == null:
		return
	_say_time = maxf(0.0, _say_time - delta)
	if _busy():
		_looked = ""
		return
	_looked = _aim()
	_free_status()


## "cabinet" (the parts cabinet is under the crosshair), "pc:<part>" or "".
func _aim() -> String:
	var stage = host.get("_coc3_stage")
	if stage and String(stage.get("looked")) == "cabinet":
		return "cabinet"
	var cam: Camera3D = host.player_camera
	if cam == null:
		return ""
	var part := _aim_pc(cam.global_position, -cam.global_transform.basis.z.normalized())
	return "pc:" + part if part != "" else ""


func _wanted_parts() -> Array:
	var sm = host.get_state_manager()
	if sm == null:
		return []
	if _held != "":
		return [_held]
	var out: Array = []
	for p in host._assembly_dependencies:
		if sm.is_part_installed(p):
			out.append(p)
	return out


func _removing() -> bool:
	return _held == ""


func _removable(part: String) -> bool:
	return bool(host.can_remove_part_assembly(part)["allowed"])


## The crosshair is on a part of the main PC (the cabinet itself is FreePcs's, unless a part is held).
func has_target() -> bool:
	if _busy():
		return false
	_looked = _aim()
	return _looked.begins_with("pc:") or (_held != "" and _looked == "cabinet")


func _free_status() -> void:
	var text := ""
	var colour := Color(0.3, 0.9, 1.0)
	if _say_time > 0.0:
		text = _say_text
		colour = Color(1.0, 0.4, 0.4) if _say_error else Color(0.3, 0.95, 0.4)
	elif _held != "":
		var missing := _missing(_held)
		if _looked == "cabinet":
			text = "Press [E] to put the %s back in the parts cabinet" % _name(_held)
		elif missing != "":
			text = "%s Put it back in the parts cabinet." % missing
			colour = Color(1.0, 0.75, 0.3)
		elif _looked == "pc:" + _held:
			text = "Press [E] to install the %s" % _name(_held)
			colour = Color(0.3, 0.95, 0.4)
		else:
			text = "Install the %s: aim at its place in the PC and press [E]." % _name(_held)
	elif _looked.begins_with("pc:"):
		var p := _looked.substr(3)
		var check: Dictionary = host.can_remove_part_assembly(p)
		if bool(check["allowed"]):
			text = "Press [E] to take out the %s" % _name(p)
			colour = Color(1.0, 0.9, 0.3)
		else:
			text = "%s: %s first." % [_name(p), _block_reason(check)]
			colour = Color(1.0, 0.75, 0.3)
	var label := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if label == null:
		return
	if text == "":
		if _wrote_status:
			_wrote_status = false
			label.text = ""          # FreePcs writes its own lines (cabinet, power buttons) again
		return
	_wrote_status = true
	if label.text != text:
		label.text = text
	label.modulate = colour


## Why `part` cannot go in yet ("" when it can).
func _missing(part: String) -> String:
	var sm = host.get_state_manager()
	for dep in host._assembly_dependencies.get(part, []):
		if not sm.is_part_installed(dep):
			return "The %s goes in after the %s." % [_name(part), _name(dep)]
	if part == "CPUCooler":
		var stage = host.get("_coc3_stage")
		if stage and stage.get("paste_on") == false:
			return "Put thermal paste on the CPU before the CPU Fan (Thermal Paste is in the parts cabinet)."
	return ""


func try_interact() -> bool:
	if _busy():
		return false
	_looked = _aim()
	if _held != "":
		if _looked == "cabinet":
			_back_to_cabinet()
		elif _looked == "pc:" + _held:
			_install_free()
		else:
			_say("Your hands are full: install the %s or put it back in the parts cabinet." % _name(_held), true)
		return true
	if _looked.begins_with("pc:"):
		_take_out_free(_looked.substr(3))
		return true
	return false


## The cabinet window: a part goes straight into the hand(s). False (with the reason) when it cannot.
func take_from_cabinet(part: String) -> String:
	if _held != "":
		return "Your hands are full: put the %s back first." % _name(_held)
	var why: String = host._free_busy_reason("part")
	if why != "":
		return "One thing at a time: you are %s." % why
	var inv = host.get("_free_inventory")
	if inv and String(inv.equipped) != "":
		inv._unequip()               # the tool goes back in the inventory to free the hand
	_held = part
	host._arm_action(&"Pickup")
	GameAudio.play("tick", -8.0)
	var missing := _missing(part)
	_say(missing if missing != "" else "Holding the %s. Aim at its place in the PC and press [E]." % _name(part), missing != "")
	return ""


func _take_out_free(part: String) -> void:
	var why: String = host._free_busy_reason("part")
	if why != "":
		_say("One thing at a time: you are %s." % why, true)
		return
	var check: Dictionary = host.can_remove_part_assembly(part)
	if not bool(check["allowed"]):
		_say("%s: %s first." % [_name(part), _block_reason(check)], true)
		return
	host._remove_part_in_assembly(part)
	if host.get_state_manager().is_part_installed(part):
		_say_refusal()
		return
	_held = part
	host._arm_action(&"Pull")
	_say("Took out the %s. Put it back in the parts cabinet, or install it again." % _name(part))


func _back_to_cabinet() -> void:
	host._arm_action(&"Place")
	GameAudio.play("place", -8.0)
	_say("The %s is back in the parts cabinet." % _name(_held))
	_held = ""


func _install_free() -> void:
	var part := _held
	var missing := _missing(part)
	if missing != "":
		_say(missing + " Put it back in the parts cabinet.", true)
		return
	host.selected_part_name = part
	host.install_selected_part()
	if not host.get_state_manager().is_part_installed(part):
		_say_refusal()
		return
	_held = ""
	host._arm_action(&"Insert" if part in SMALL_PARTS else &"Place")
	_say("%s installed." % _name(part))


## "Must remove RAM_000 first" -> "take out the RAM Stick 1".
func _block_reason(check: Dictionary) -> String:
	var raw := String(check["reason"]).replace("Must remove ", "").replace(" first", "")
	return "take out the " + _name(raw)
