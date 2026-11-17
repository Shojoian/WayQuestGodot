# Scripts/coc1/Coc11Bench.gd
# COC 1.1 only: taking the PC apart and building it again standing up, with TABLE_2 as the bench.
# There is no chair and no parts list. A part taken out of the PC goes into the hand; the player
# carries it to TABLE_2 and sets it down there (its model on the table appears). One part at a time:
# while the hands are full nothing else comes out. To build the PC again the player picks a part up
# from TABLE_2 and fits it in the PC, in the right order (the motherboard before the RAM...).
# The two RAM sticks share the one RAM model on the table: it shows while either stick is there.
#   var bench := preload("res://Scripts/coc1/Coc11Bench.gd").new(); host.add_child(bench); bench.setup(host)
#   bench.try_interact()      # from the host's Interact while standing; true when used here
#   <script>.hide_table_parts(host)      # every other mission: the table models stay hidden
extends Node


## Table model (a child of the scene root) : the parts it stands for.
const TABLE_PARTS := {
	"SidePanel": ["CasePanel"],
	"CPU FAN": ["CPUCooler"],
	"RAM": ["RAM_000", "RAM_001"],
	"SSD2": ["SSD"],
	"HDD2": ["HDD"],
	"PSU": ["PSU"],
	"PROCESSOR": ["CPU"],
	"MOTHERBOARD": ["Motherboard"],
}
const REACH_TABLE := 7.0        # camera to a table model, in world units (3.5 a metre): about 2 m
const REACH_PC := 7.0           # camera to a PC part (about 2 m)
const SMALL_PARTS := ["RAM_000", "RAM_001", "CPU", "SSD"]

var host: Node3D = null
var _held := ""                 # part in the hands ("" = empty)
var _held_to_table := false     # true: taken out of the PC, on its way to TABLE_2
var _on_table := {}             # part name: true while it lies on TABLE_2
var _placed := {}               # parts set down on TABLE_2 after coming out of the PC (Task Progress)
var _looked := ""               # "table", "table:<model>", "pc:<part>" or ""
var _say_text := ""
var _say_time := 0.0
var _say_error := false


## The table models as named in the running game: "PSU" and "RAM" would share their names with the
## parts in the PC (code that looks a part up by name from the scene root would find the table one).
static func table_name(model: String) -> String:
	return "Table2_" + model.replace(" ", "_")


## Called first thing in the scene: gives the table models their running names.
static func rename_table_parts(scene: Node) -> void:
	for model in TABLE_PARTS:
		var n := scene.get_node_or_null(NodePath(model))
		if n:
			n.name = table_name(model)


static func hide_table_parts(scene: Node) -> void:
	for model in TABLE_PARTS:
		var n := scene.get_node_or_null(NodePath(table_name(model))) as Node3D
		if n:
			n.visible = false


func setup(host_node: Node3D) -> void:
	host = host_node
	hide_table_parts(host)


func held_part() -> String:
	return _held


## The node the part in the hand is copied from: the part in the PC (its real look, textures on).
func held_source() -> Node3D:
	if _held == "":
		return null
	var n = host.parts_map.get(_held)
	if n == null:
		n = host.find_child(_held, true, false)
	return n as Node3D


func holding() -> bool:
	return _held != ""


## The crosshair is on a PC part or on TABLE_2 now (it then wins over the spec card and toolbox).
func has_target() -> bool:
	if not (int(host._coc1_1_phase) in [2, 3]) or host.is_assembly_mode:
		return false
	return _aim() != ""


func on_table(part: String) -> bool:
	return _on_table.has(part)


## Every removed part has been set down on TABLE_2 (the disassembly step is finished).
func all_on_table() -> bool:
	return _held == "" and int(host._coc1_1_phase) >= 3


# ------------------------------------------------------------------------------
# Every frame: what the crosshair is on, the status line
# ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if host == null:
		return
	var phase := int(host._coc1_1_phase)
	# Both cables are out: straight on to taking the PC apart (there is no chair to sit on).
	# (Unplugging with Interact leaves the phase at 0, the aim-and-press path sets 1: either way.)
	if phase < 2 and host._coc1_1_power_unplugged and host._coc1_1_vga_disconnected:
		host._coc1_1_phase = 2
		phase = 2
		host._update_task_tracker_coc1_1()
		host._refresh_checklist_items_unified_active()
	if phase == 3:
		_hide_parts_list()
	_say_time = maxf(0.0, _say_time - delta)
	if not (phase in [2, 3]) or host.is_assembly_mode:
		_looked = ""
		return
	_looked = _aim()
	_status(phase)


func _hide_parts_list() -> void:
	for p in ["UI/Panel", "UI/ScrollContainer", "UI/TogglePartsListBtn"]:
		var n := host.get_node_or_null(p) as CanvasItem
		if n and n.visible:
			n.visible = false


## What the crosshair is on: a model on TABLE_2 (or the table near them), or a part / slot of the PC.
func _aim() -> String:
	var cam: Camera3D = host.player_camera
	if cam == null:
		return ""
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z.normalized()
	# TABLE_2: the nearest table model along the crosshair
	var best := ""
	var best_d := 999.0
	var near_table := false
	for model in TABLE_PARTS:
		var n := host.get_node_or_null(NodePath(table_name(model))) as Node3D
		if n == null:
			continue
		var c := _centre(n)
		var to := c - origin
		var dist := to.length()
		if dist > REACH_TABLE or fwd.dot(to.normalized()) < 0.5:
			continue
		near_table = true
		if _held == "" and not n.visible:
			continue                        # empty hands: only what lies on the table can be picked up
		var off := (to - fwd * to.dot(fwd)).length()      # how far the crosshair ray passes from it
		if off < 0.45 and off < best_d:
			best_d = off
			best = model
	if best != "":
		return "table:" + best
	if near_table and _ray_hits_table(origin, fwd):
		return "table"
	# The PC: the part (or empty slot) under the crosshair
	var part := _aim_pc(origin, fwd)
	return "pc:" + part if part != "" else ""


func _ray_hits_table(origin: Vector3, fwd: Vector3) -> bool:
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * REACH_TABLE)
	if host.player_body is CollisionObject3D:
		q.exclude = [(host.player_body as CollisionObject3D).get_rid()]
	var hit := host.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return false
	var table := host.get_node_or_null("TABLE_2")
	var n := hit["collider"] as Node
	return table != null and n != null and (n == table or table.is_ancestor_of(n))


## Phase 2: an installed part. Phase 3: the slot of the part in the hands. The part whose middle the
## crosshair passes closest to (measured against the part's size), so a RAM stick on the motherboard
## is picked when the crosshair is on it. Disassembly prefers a part that can come out now.
func _aim_pc(origin: Vector3, fwd: Vector3) -> String:
	var sm = host.get_state_manager()
	if sm == null:
		return ""
	var wanted: Array = _wanted_parts()
	if wanted.is_empty():
		return ""
	var snap := ""
	var q := PhysicsRayQueryParameters3D.create(origin, origin + fwd * REACH_PC)
	q.collision_mask = 16                   # SnapZones
	q.collide_with_areas = true
	q.collide_with_bodies = true
	var hit := host.get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty() and hit["collider"] and String(hit["collider"].name).begins_with("SnapZone_"):
		snap = String(hit["collider"].name).replace("SnapZone_", "")
	var best := ""
	var best_score := 999.0
	for p in wanted:
		var n = host.parts_map.get(p)
		if n == null or not (n is Node3D):
			continue
		var box := _box(n)
		var radius := maxf(box.size.length() * 0.5, 0.05)
		var to := box.get_center() - origin
		var along := to.dot(fwd)
		if along <= 0.0 or to.length() > REACH_PC:
			continue
		var off := (to - fwd * along).length()
		if off > radius * 1.2 + 0.1:
			continue                        # the crosshair is not on it (or on its place)
		var score := off                    # metres between the crosshair ray and the middle of the part
		if String(p) == snap:
			score -= 0.05
		if _removing() and not _removable(String(p)):
			score += 0.5                    # something still sits on it
		if score < best_score:
			best_score = score
			best = String(p)
	return best


## The parts the crosshair can pick in the PC now: the installed ones while taking it apart, the slot
## of the part in the hands while building it, the CPU while the thermal paste is out.
func _wanted_parts() -> Array:
	var sm = host.get_state_manager()
	var phase := int(host._coc1_1_phase)
	if phase == 2:
		return sm.installed_parts.duplicate()
	if _held != "" and not _held_to_table:
		return [_held]
	if host._coc1_1_prep and String(host._coc1_1_prep.held_tool) == "paste":
		return ["CPU", "CPUCooler"]       # the paste goes on the CPU
	return []


## True while parts are being taken out (the aim then prefers one that can come out now).
func _removing() -> bool:
	return int(host._coc1_1_phase) == 2


## Nothing that has to come out first is still in the PC.
func _removable(part: String) -> bool:
	var sm = host.get_state_manager()
	for dep in host._removal_dependencies.get(part, []) + _extra_removal_deps(part):
		if sm.is_part_installed(dep):
			return false
	return true


func _box(n: Node3D) -> AABB:
	if n is VisualInstance3D:
		return n.global_transform * (n as VisualInstance3D).get_aabb()
	var box := AABB(n.global_position, Vector3.ZERO)
	var first := true
	for v in n.find_children("*", "VisualInstance3D", true, false):
		var b: AABB = (v as VisualInstance3D).global_transform * (v as VisualInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return box


func _centre(n: Node3D) -> Vector3:
	return _box(n).get_center()


func _name(part: String) -> String:
	return String(host._part_friendly_names.get(part, part))


func _status(phase: int) -> void:
	var label := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if label == null:
		return
	var text := ""
	var colour := Color(0.3, 0.9, 1.0)
	if _say_time > 0.0:
		text = _say_text
		colour = Color(1.0, 0.4, 0.4) if _say_error else Color(0.3, 0.95, 0.4)
	elif _held != "" and _held_to_table:
		if _looked.begins_with("table"):
			text = "Press [E] to put the %s on TABLE_2" % _name(_held)
			colour = Color(0.3, 0.95, 0.4)
		else:
			text = "Carry the %s to TABLE_2 and put it on the table." % _name(_held)
	elif _held != "":
		var missing: String = host._coc1_1_missing_dep(_held)
		if _looked.begins_with("table"):
			text = "Press [E] to put the %s back on TABLE_2" % _name(_held)
		elif missing != "":
			text = "The %s goes in after the %s: put it back on TABLE_2." % [_name(_held), _name(missing)]
			colour = Color(1.0, 0.75, 0.3)
		elif _looked == "pc:" + _held:
			text = "Press [E] to install the %s" % _name(_held)
			colour = Color(0.3, 0.95, 0.4)
		else:
			text = "Install the %s: aim at its place in the PC and press [E]." % _name(_held)
	elif phase == 2:
		if _looked.begins_with("pc:"):
			text = "Press [E] to remove the %s" % _name(_looked.substr(3))
			colour = Color(1.0, 0.9, 0.3)
		else:
			text = "Aim at a part of the PC and press [E] to take it out."
	else:
		if host._coc1_1_prep and String(host._coc1_1_prep.held_tool) == "paste":
			text = "Aim at the CPU and hold [E] to apply the thermal paste."
		elif _looked.begins_with("table:"):
			var p := _table_part_to_take(_looked.substr(6))
			if p != "":
				text = "Press [E] to pick up the %s" % _name(p)
				colour = Color(1.0, 0.9, 0.3)
		if text == "":
			var next: String = host._coc1_1_next_reassembly_part()
			text = "Pick up the %s from TABLE_2 and install it." % _name(next) if next != "" else "Pick up a part from TABLE_2 and install it."
	if label.text != text:
		label.text = text
	label.modulate = colour
	# The HUD would put its own guess ("[E] Pick up") over the status line when the mission has no
	# prompt; the spec card / toolbox prompts of Coc11Prep (set just before, this frame) keep theirs.
	if String(host.coc_prompt_text) == "":
		host.coc_prompt_text = text


func _say(text: String, is_error: bool = false) -> void:
	_say_text = text
	_say_error = is_error
	_say_time = 3.0
	if is_error:
		GameAudio.play("error", -10.0)


# ------------------------------------------------------------------------------
# Interact
# ------------------------------------------------------------------------------

## Interact while standing in the disassembly / reassembly. True when it was used here.
func try_interact() -> bool:
	var phase := int(host._coc1_1_phase)
	if not (phase in [2, 3]) or host.is_assembly_mode:
		return false
	_looked = _aim()
	if _held != "":
		if _looked.begins_with("table"):
			_put_on_table()
		elif _held_to_table:
			_say("Your hands are full: put the %s on TABLE_2 first." % _name(_held), true)
		elif _looked == "pc:" + _held:
			_install()
		else:
			_say("Your hands are full: install the %s or put it back on TABLE_2." % _name(_held), true)
		return true
	if phase == 2:
		if _looked.begins_with("pc:"):
			_take_out(_looked.substr(3))
		else:
			_say("Aim at a part of the PC to take it out.")
		return true
	# Phase 3, empty hands
	var prep = host._coc1_1_prep
	if prep and String(prep.held_tool) == "paste":
		if _looked.begins_with("pc:"):
			host._try_reassemble_coc1_1()       # Coc11Prep: hold Interact to put the paste on
		else:
			_say("Aim at the CPU in the PC to apply the thermal paste.", true)
		return true
	if _looked.begins_with("table:"):
		_pick_up(_looked.substr(6))
		return true
	if _looked.begins_with("pc:") or _looked == "":
		_say("Pick up a part from TABLE_2 first.")
		return true
	return false


func _take_out(part: String) -> void:
	var prep = host._coc1_1_prep
	if prep and not prep.can_sit():          # spec card read and tools taken first
		return
	# A part that sits on another one comes out after it (the RAM before the motherboard)
	var sm = host.get_state_manager()
	for dep in _extra_removal_deps(part):
		if sm.is_part_installed(dep):
			_say("Take out the %s first: it sits on the %s." % [_name(dep), _name(part)], true)
			return
	host._try_remove_component(part)
	if sm.is_part_installed(part):
		_say_refusal()
		return                                # refused (another part comes out first): host says why
	if prep:
		prep._set_held_tool("")
	_held = part
	_held_to_table = true
	host._arm_action(&"Pull")
	_say("Took out the %s. Put it on TABLE_2." % _name(part))


## The RAM sticks sit on the motherboard, so they come out before it.
func _extra_removal_deps(part: String) -> Array:
	if part == "Motherboard":
		return ["RAM_000", "RAM_001"]
	return []


## How many parts have been set down on TABLE_2 while taking the PC apart (Task Progress).
func placed_count() -> int:
	return _placed.size()


func _put_on_table() -> void:
	_on_table[_held] = true
	if int(host._coc1_1_phase) <= 3 and _held_to_table:
		_placed[_held] = true
	host._arm_action(&"Place")
	GameAudio.play("place", -8.0)
	_say("%s is on TABLE_2." % _name(_held))
	_held = ""
	_held_to_table = false
	_refresh_table()
	host._update_task_tracker_coc1_1()
	host._refresh_checklist_items_unified_active()


func _table_part_to_take(model: String) -> String:
	for p in TABLE_PARTS.get(model, []):
		if _on_table.has(p):
			return String(p)
	return ""


func _pick_up(model: String) -> void:
	var part := _table_part_to_take(model)
	if part == "":
		return
	var prep = host._coc1_1_prep
	if prep:
		prep._set_held_tool("")
	_on_table.erase(part)
	_held = part
	_held_to_table = false
	_refresh_table()
	host._arm_action(&"Pickup")
	GameAudio.play("tick", -8.0)
	var missing: String = host._coc1_1_missing_dep(part)
	if missing != "":
		_say("Holding the %s. It goes in after the %s." % [_name(part), _name(missing)])
	else:
		_say("Holding the %s. Aim at its place in the PC and press [E]." % _name(part))


func _install() -> void:
	var part := _held
	var missing: String = host._coc1_1_missing_dep(part)
	if missing != "":
		_say("The %s goes in after the %s. Put the %s back on TABLE_2." % [_name(part), _name(missing), _name(part)], true)
		return
	var prep = host._coc1_1_prep
	if prep and prep.has_method("can_pick_part") and not prep.can_pick_part(part):
		return                                # the cooler wants thermal paste on the CPU first
	host.selected_part_name = part
	host.install_selected_part()
	var sm = host.get_state_manager()
	if not sm.is_part_installed(part):
		_say_refusal()
		return
	_held = ""
	host._arm_action(&"Insert" if part in SMALL_PARTS else &"Place")
	_say("%s installed." % _name(part))


func _refresh_table() -> void:
	for model in TABLE_PARTS:
		var n := host.get_node_or_null(NodePath(table_name(model))) as Node3D
		if n == null:
			continue
		var show := false
		for p in TABLE_PARTS[model]:
			if _on_table.has(p):
				show = true
		n.visible = show


## The host refused (it wrote why on the status line): keep that message up for a moment.
func _say_refusal() -> void:
	var label := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if label and label.text != "":
		_say(label.text.replace("\n", " "), true)
