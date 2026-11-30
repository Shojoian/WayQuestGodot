# Scripts/random_quest/random_quest_repairs.gd
# Random Quests: the repairs the player does for real, with the room's own systems, instead of holding
# a button. A job asks for one with "repair" in data/random_quests.json:
#   "parts"        take the parts in "repair_parts" out of the PC and put them back (seated workstation)
#   "dust"         clean every dust zone of the PC with the tools from the tool desk
#   "crimp"        make a straight-through cable at the crimping table
#   "power_cycle"  UPS_Main off, wait, on again
# make() gives null when the room cannot do it; RandomQuestManager then uses its hold button.
# RandomQuestManager calls start() once, step() every frame (true = repaired) and stop() at the end.
extends RefCounted

var host: Node3D
var problem: Dictionary
var touch := false
## What to tell the player once (RandomQuestManager shows and clears it).
var message := ""


static func make(host_node: Node3D, job: Dictionary, is_touch: bool) -> RefCounted:
	var work: RefCounted = null
	match String(job.get("repair", "")):
		"parts":
			work = Parts.new()
		"dust":
			work = Dust.new()
		"crimp":
			work = Crimp.new()
		"power_cycle":
			work = PowerCycle.new()
	if work == null:
		return null
	work.host = host_node
	work.problem = job
	work.touch = is_touch
	return work if work.possible() else null


## True when the room has what this repair needs.
func possible() -> bool:
	return false


func start() -> void:
	pass


func step(_delta: float) -> bool:
	return false


## Also after Skip job: leaves the room usable.
func stop() -> void:
	pass


## The line on the job card.
func text() -> String:
	return ""


## Where the path leads (Vector3.INF = nowhere).
func spot() -> Vector3:
	return Vector3.INF


## The fault marker steps aside while the player works right in front of it.
func hides_marker() -> bool:
	return false


func _press(what: String) -> String:
	return ("tap Interact to %s" if touch else "press E to %s") % what


func _place(node: Node) -> Vector3:
	return (node as Node3D).global_position if node is Node3D and is_instance_valid(node) else Vector3.INF


# --------------------------------------------------------------------------------------------------
class Parts extends "res://Scripts/random_quest/random_quest_repairs.gd":
	var _out := {}                 # the job's parts that have been taken out
	var _was_logged: Variant = null

	func _sm() -> Node:
		return host.call("get_state_manager") if host.has_method("get_state_manager") else null

	func _parts() -> Array:
		return problem.get("repair_parts", [])

	func possible() -> bool:
		var sm := _sm()
		if sm == null or host.get("chair_area") == null or _parts().is_empty() or host.get("_free_bench") != null:
			return false
		var names: Array = sm.inventory.map(func(d): return d.part_name)
		return _parts().all(func(p): return names.has(p))

	func start() -> void:
		# Putting one part back must not count as a whole "PC Assembly" on the account.
		_was_logged = host.get("assembly_logged")
		host.set("assembly_logged", true)

	func stop() -> void:
		if _was_logged != null and is_instance_valid(host):
			host.set("assembly_logged", _was_logged)
		_was_logged = null

	func step(_delta: float) -> bool:
		var sm := _sm()
		for p in _parts():
			if not sm.is_part_installed(p):
				_out[p] = true
		return _out.size() == _parts().size() and _missing() == "" and str(host.call("held_part_name")) == ""

	## The first part that is out of the PC, "" when it is complete.
	func _missing() -> String:
		var sm := _sm()
		for d in sm.inventory:
			if not sm.is_part_installed(d.part_name) and d.part_type != "Cable":
				return d.part_name
		return ""

	func _next_out() -> String:
		for p in _parts():
			if not _out.has(p):
				return p
		return ""

	## The part that covers `part` and has to come off first ("" = none).
	func _in_the_way(part: String) -> String:
		var sm := _sm()
		for d in sm.inventory:
			if sm.is_part_installed(d.part_name) and part in d.required_dependencies:
				return d.part_name
		return ""

	func _name(part: String) -> String:
		return "the side panel" if part == "CasePanel" else str(host.call("_get_display_name", part))

	## "key 4" on a keyboard: the parts list is numbered.
	func _choose(part: String) -> String:
		var list: Array = _sm().inventory
		for i in list.size():
			if list[i].part_name == part:
				return "tap it in the list" if touch else "key %d" % (i + 1)
		return "in the list"

	func text() -> String:
		if host.get("is_assembly_mode") != true:
			return "Sit at the workstation chair: %s." % _press("sit down")
		var held := str(host.call("held_part_name"))
		if held != "":
			return "Aim at the blue outline of %s and %s." % [_name(held), _press("put it in")]
		var part := _next_out()
		if part != "":
			var cover := _in_the_way(part)
			var what := cover if cover != "" else part
			if str(host.get("selected_part_name")) == what:
				return "Now %s." % _press("take %s out" % _name(what))
			return "Choose %s (%s) to take it out." % [_name(what), _choose(what)]
		var back := _missing()
		return "Choose %s (%s) to put it back." % [_name(back), _choose(back)] if back != "" else "Done!"

	func spot() -> Vector3:
		return Vector3.INF if host.get("is_assembly_mode") == true else _place(host.get("chair_area"))

	func hides_marker() -> bool:
		return host.get("is_assembly_mode") == true


# --------------------------------------------------------------------------------------------------
class Dust extends "res://Scripts/random_quest/random_quest_repairs.gd":
	var _ready := false            # the dust of this job is there (not the rest of the last cleaning)
	var _panel: Node3D = null      # the side panel, put aside for this job so the dust can be seen

	func _zones() -> Dictionary:
		var z: Variant = host.get("_dirt_node_progress")
		return z if z is Dictionary else {}

	func _percent() -> float:
		var sum := 0.0
		for k in _zones():
			sum += float(_zones()[k])
		return sum / maxf(1.0, _zones().size())

	func possible() -> bool:
		if not host.has_method("_free_redust") or not host.has_method("_dirt_root") or _zones().is_empty():
			return false
		var root: Variant = host.call("_dirt_root")
		return root is Node3D and (root as Node3D).is_visible_in_tree() and (_desk_tool() != null or _has_tool())

	func start() -> void:
		# Just cleaned: the room puts the dust back by itself in a few seconds.
		if host.get("_free_cleaning_celebrating") != true and _percent() > 0.0:
			host.call("_free_redust")
		var parts: Variant = host.get("parts_map")
		var panel: Variant = (parts as Dictionary).get("CasePanel") if parts is Dictionary else null
		if panel is Node3D and (panel as Node3D).visible:
			_panel = panel
			_panel.visible = false

	func stop() -> void:
		if _panel and is_instance_valid(_panel) and is_instance_valid(host):
			var sm: Node = host.call("get_state_manager")
			_panel.visible = sm == null or sm.is_part_installed("CasePanel")
		_panel = null
		# The room's "Clean Progress" line stayed on the screen; it comes back with the next cleaning.
		var label := host.get_node_or_null("UI/CleaningProgressHUD") if is_instance_valid(host) else null
		if label:
			label.queue_free()

	func step(_delta: float) -> bool:
		if not _ready:
			_ready = host.get("_free_cleaning_celebrating") != true and _percent() < 1.0
			return false
		return _zones().values().all(func(v): return float(v) >= 100.0)

	func _tool() -> String:
		return str(host.get("_active_cleaning_tool"))

	## The brush or the air sprayer was picked up before: only these two clean every part.
	func _has_tool() -> bool:
		var got: Variant = host.get("_collected_tools")
		return got is Array and ((got as Array).has("Brush") or (got as Array).has("Air Sprayer"))

	func text() -> String:
		if not _ready:
			return "The dust is settling…"
		if _tool() == "":
			if _has_tool():
				return "Take out the brush or the air sprayer%s.  %d%% clean" % ["" if touch else " (keys 1 to 4)", int(_percent())]
			return "Take the brush or the air sprayer from the tool desk: %s." % _press("pick it up")
		return "%s on the dust of the PC.  %d%% clean" % ["Hold Use" if touch else "Hold the left mouse button", int(_percent())]

	func _desk_tool() -> Node3D:
		for n in ["Brush2", "Brush", "Air_Sprayer"]:
			var t := host.find_child(n, true, false) as Node3D
			if t and t.is_visible_in_tree():
				return t
		return null

	func spot() -> Vector3:
		if _tool() == "" and not _has_tool():
			var t := _desk_tool()
			if t:
				return t.global_position
		return _place(host.find_child("AssemblyArea", true, false))

	func hides_marker() -> bool:
		return _tool() != ""


# --------------------------------------------------------------------------------------------------
class Crimp extends "res://Scripts/random_quest/random_quest_repairs.gd":
	func possible() -> bool:
		return host.get("rj45_area") is Node3D and host.has_method("enter_crimping_mode") and host.get("_free_inventory") == null

	## The table is made ready: a cable made or carried before is put away.
	func start() -> void:
		_clear_table()

	func stop() -> void:
		if is_instance_valid(host) and Global.is_rj45_crimped and host.get("is_crimping_mode") != true:
			_clear_table()         # the new cable goes to the job

	func _clear_table() -> void:
		Global.is_rj45_crimped = false
		Global.rj45_cable_built = false
		Global.selected_cable_type = ""
		var cm := host.get_node_or_null("CableManager")
		if cm and int(cm.get("current_state")) in [1, 2, 3]:      # carried, or one end in
			cm.call("transition_to_state", 0)
			cm.call("_clear_cable")
		var on_table := host.get_node_or_null("rj46") as Node3D
		if on_table:
			on_table.visible = false
		var in_hand: Variant = host.get("_held_lan_cable_mesh")
		if in_hand is Node3D and is_instance_valid(in_hand):
			(in_hand as Node3D).visible = false
		var sm: Node = host.call("get_state_manager") if host.has_method("get_state_manager") else null
		if sm:
			for d in sm.inventory.filter(func(x): return x.part_type == "Cable"):
				sm.remove_from_inventory(d)

	func step(_delta: float) -> bool:
		# Wait until the player has stood up: the table's own clean-up runs then.
		if not Global.is_rj45_crimped or host.get("is_crimping_mode") == true or host.get("active_crimping_game") != null:
			return false
		if Global.selected_cable_type == "crossover":
			message = "That is a crossover cable. This job needs a straight-through one (T568B on both ends): make it again."
			_clear_table()
			return false
		return true

	func text() -> String:
		return "Make a straight-through cable at the crimping table: %s." % _press("sit down")

	func spot() -> Vector3:
		return _place(host.get("rj45_area"))

	func hides_marker() -> bool:
		return host.get("is_crimping_mode") == true


# --------------------------------------------------------------------------------------------------
class PowerCycle extends "res://Scripts/random_quest/random_quest_repairs.gd":
	const WAIT_SECONDS := 8.0
	var _off_for := -1.0           # seconds the UPS has been off, -1 while it is on

	func possible() -> bool:
		return host.get("ups_main_power_on") != null and host.has_method("_toggle_ups_main") \
			and (host.get_node_or_null("UPS_Main/POWER_BUTTON_UPS2") != null or host.get_node_or_null("UPS_Main/POWER_BUTTON_UPS_Main") != null)

	func _button() -> Node:
		var b := host.get_node_or_null("UPS_Main/POWER_BUTTON_UPS2")
		return b if b else host.get_node_or_null("UPS_Main/POWER_BUTTON_UPS_Main")

	func _light(color: String) -> Node3D:
		var n := host.get_node_or_null("UPS_Main/LIGHT_%s_UPS2" % color)
		return (n if n else host.get_node_or_null("UPS_Main/LIGHT_%s_UPS_Main" % color)) as Node3D

	## A frozen router still has power: the UPS is on.
	func start() -> void:
		if host.get("ups_main_power_on") == true:
			return
		host.set("ups_main_power_on", true)
		if _light("YELLOW"):
			_light("YELLOW").visible = false
		if _light("GREEN"):
			_light("GREEN").visible = true
		if host.has_method("_set_light_indicator_color"):
			host.call("_set_light_indicator_color", Color.RED)

	func step(delta: float) -> bool:
		if host.get("ups_main_power_on") != true:
			_off_for = maxf(_off_for, 0.0) + delta
			return false
		if _off_for < 0.0:
			return false
		if _off_for >= WAIT_SECONDS:
			return true
		_off_for = -1.0
		message = "Too soon: the router still had power left. Turn it off again and wait %d seconds." % int(WAIT_SECONDS)
		return false

	func text() -> String:
		if _off_for < 0.0:
			return "Turn UPS_Main off: aim at its button, %s." % _press("switch it off")
		if _off_for < WAIT_SECONDS:
			return "Wait until the power has drained: %d s" % ceili(WAIT_SECONDS - _off_for)
		return "Now turn UPS_Main back on."

	func spot() -> Vector3:
		return _place(_button())
