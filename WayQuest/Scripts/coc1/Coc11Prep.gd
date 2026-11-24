# Scripts/coc1/Coc11Prep.gd
# COC 1.1 only: the workstation prep and the tools a technician uses on a desktop PC.
#   - Spec card on the desk: system requirements and the OHS safety rules (read it first).
#   - Toolbox: take the thermal paste (ThermalPaste.glb, held in the hand when selected).
#   - Thermal paste: hold Interact on the installed CPU before fitting the cooler. The cooler cannot
#     go on without it; the white paste shows at AssemblyArea/Thermal_Paste.
#   - 5S / 3Rs cleanup once the cables are back in: return the tools to the toolbox and sort the
#     leftovers on TABLE_2 into the Recyclable, E-waste and General bins (the anti-static bag is
#     reused: it goes back in the toolbox). Picked-up leftovers are held in the hand.
#     The mission completes after that.
# The toolbox and the three bins are the ToolBox.glb / 3_recycling_bins.glb models placed in the scene
# (COC_BaseScript.coc1_only_models); without them, empty anchor nodes mark the spots instead. The spec
# card sits on the scene's Specs_card node.
# COC_BaseScript creates this node in _setup_coc1_1_environment and calls the hooks below. No other
# mission or mode loads it.
extends Node3D

const HOLD_SECONDS := 1.0
## Parts in the hand keep their real proportions: every part is scaled by the same factor, set so the
## motherboard is this long (metres, hand space) next to the hand. Big parts are carried in both hands.
const MOTHERBOARD_IN_HANDS := 0.30
const TWO_HANDS := ["Motherboard", "PSU", "CasePanel"]
const SHOW_BACK := ["Motherboard"]   # turned round so the side with the components faces the player
const PASTE_MODEL := "res://assets/TOOLS/ThermalPaste.glb"
const REACH := 7.0               # how far away the spec card, toolbox and bins can be used from (about 2 m)
const TOOLBOX_HEIGHT := 1.0      # aim / drop height above the toolbox anchor
const BIN_HEIGHT := 2.0          # aim / drop height above a bin anchor
const BIN_SPACING := 1.06        # distance between the centres of neighbouring bins

## Where each leftover belongs, and why (shown when it goes in the wrong place).
const LEFTOVERS := [
	{"id": "box", "name": "Cardboard parts box", "goes": "recycle",
		"why": "Clean cardboard is recyclable: it goes in the RECYCLABLE bin."},
	{"id": "bag", "name": "Anti-static bag", "goes": "toolbox",
		"why": "Reuse it! Anti-static bags protect parts again next time: put it back in the toolbox."},
	{"id": "cable", "name": "Damaged SATA cable", "goes": "ewaste",
		"why": "Cables and other electronics are e-waste (WEEE): they go in the E-WASTE bin."},
	{"id": "battery", "name": "Old CMOS battery", "goes": "ewaste",
		"why": "Batteries hold chemicals and metals: they go in the E-WASTE bin, never general waste."},
	{"id": "tissue", "name": "Tissue with old thermal paste", "goes": "general",
		"why": "A dirty tissue cannot be recycled: it goes in the GENERAL waste bin."},
]
const TRASH_MODELS := {
	"box": ["Trash_Cardboard_Box.glb", 0.7], "bag": ["Trash_AntiStatic_Bag.glb", 0.7],
	"cable": ["Trash_SATA_Cable.glb", 1.0], "battery": ["Trash_CMOS_Battery.glb", 0.28],
	"tissue": ["Trash_Tissue.glb", 0.34],
}
const BIN_NAMES := {"recycle": "RECYCLABLE", "ewaste": "E-WASTE", "general": "GENERAL", "toolbox": "toolbox"}
const BIN_ORDER := ["recycle", "ewaste", "general"]   # left to right
const BIN_NODES := {"recycle": "Office_Bin_1_Recycle", "ewaste": "Office_Bin_2_EWaste", "general": "Office_Bin_3_General"}

const TOOLS := {
	"paste": {"key": KEY_C, "name": "Thermal Paste", "icon": ""},
}

const SPEC_TEXT := "[b]UNIT PC-01: SYSTEM REQUIREMENTS[/b]\n" \
	+ "• Motherboard: ATX board with LGA1700 socket\n" \
	+ "• CPU: Intel Core i7-12700K with stock cooler\n" \
	+ "• Memory: 2 × 8 GB DDR4 (16 GB)\n" \
	+ "• Storage: 120 GB SSD (system) + 1 TB HDD (data)\n" \
	+ "• Power supply: 500 W ATX\n\n" \
	+ "[b]OHS SAFETY RULES[/b]\n" \
	+ "1. Unplug the power cable before you open the case.\n" \
	+ "2. Touch bare metal on the case to discharge static before handling parts.\n" \
	+ "3. Use the right tool for each job and never force a part into its slot.\n" \
	+ "4. Hold parts by their edges. Never touch gold contacts or CPU pins.\n" \
	+ "5. Put a thin layer of thermal paste on the CPU before fitting the cooler.\n" \
	+ "6. Keep screws and parts organised, and return every tool when you finish."

var spec_read := false
var tools_gathered := false
var paste_applied := false
var held_tool := ""
var cleanup_active := false
var cleanup_done := false
var tools_returned := false
var sort_mistakes := 0

var _leftovers := {}             # id -> Node3D still on the desk or in hand
var _held_item := ""             # id of the leftover in hand
var _bins := {}                  # "recycle" / "ewaste" / "general" -> bin anchor Node3D
var _desk_y := 0.0
var _area_pos := Vector3.ZERO

var _host: Node = null
var _clipboard: Node3D = null
var _glow: StandardMaterial3D = null
var _light: OmniLight3D = null
var _toolbox: Node3D = null
var _paste_blob: MeshInstance3D = null
var _hand_slot: Node3D = null    # camera fallback when the first-person hand is missing
var _paste_in_hand: Node3D = null
var _paste_info := {}            # from ViewmodelArms.hold_item: the syringe axis, in its own space
var _paste_base := Transform3D() # the syringe in the fist before it is turned to the crosshair
var _hand_part: Node3D = null    # copy of the part being placed, in the fist
var _hand_part_name := ""
var _hand_scale := 0.0           # hand-space metres per world unit (from the motherboard)
var _two_hand := {}              # while a big part is carried: {"half": half width, "centre": Vector3}
var _left_arm: Node3D = null     # mirrored copy of the arm for the second hand
var _table_top := Vector3.ZERO   # centre of TABLE_2's top, where the leftovers lie
var _looked_prop := ""

var _hold_kind := ""             # "paste" while thermal paste is being applied
var _hold_time := 0.0

var _ui: CanvasLayer = null
var _toolbar: HBoxContainer = null
var _tool_buttons := {}
var _toolbar_look := ""
var _toast: Label = null
var _toast_timer := 0.0
var _ring: HoldRing = null
var _spec_panel: Control = null
var _sfx: AudioStreamPlayer = null


## Circular progress shown at the crosshair while a hold action runs.
class HoldRing extends Control:
	var value := 0.0
	var caption := ""

	func _draw() -> void:
		var c := size * 0.5
		draw_arc(c, 26.0, 0.0, TAU, 48, Color(0, 0, 0, 0.55), 9.0, true)
		draw_arc(c, 26.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(value, 0.0, 1.0), 48, UITheme.ACCENT, 7.0, true)


func setup(host: Node) -> void:
	_host = host
	var area := host.get_node_or_null("AssemblyArea") as Node3D
	var a := area.global_position if area else Vector3(-3.06, 5.96, -5.34)
	var desk_y := a.y - 0.03
	_desk_y = desk_y
	_area_pos = a
	var spec_node := host.get_node_or_null("Specs_card") as Node3D
	if spec_node:
		var p := spec_node.global_position
		_build_clipboard(Vector3(p.x, maxf(p.y, desk_y), p.z), spec_node.global_rotation.y)
	else:
		_build_clipboard(Vector3(a.x - 1.8, desk_y, a.z + 1.72), deg_to_rad(-8.0))
	var table := host.get_node_or_null("TABLE_2") as Node3D
	var table_box := _global_aabb(table) if table else AABB()
	_table_top = Vector3(table_box.get_center().x, table_box.end.y, table_box.get_center().z) if table_box.size != Vector3.ZERO else Vector3(a.x, desk_y, a.z + 1.62)
	var placed_toolbox: Array = host.coc1_only_models("ToolBox.glb")
	if placed_toolbox.is_empty():
		_build_toolbox(Vector3(a.x + 4.3, _floor_y(a.x + 4.3, a.z + 1.2, a.y), a.z + 1.2))
	else:
		_toolbox = placed_toolbox[0]
	var placed_bins: Array = host.coc1_only_models("3_recycling_bins.glb")
	if placed_bins.is_empty() or not _use_placed_bins(placed_bins[0]):
		_build_bins(Vector3(a.x + 6.0, _floor_y(a.x + 6.0, a.z - 0.4, a.y), a.z - 0.4))
	_build_hand_slot()
	_build_paste_in_hand()
	_build_ui()
	_sfx = AudioStreamPlayer.new()
	add_child(_sfx)


# ------------------------------------------------------------------------------
# Hooks called by COC_BaseScript (COC 1.1 only)
# ------------------------------------------------------------------------------

## Interact while standing: spec card, toolbox, and during the cleanup the leftovers and bins.
## True when it was used here.
func try_interact() -> bool:
	if _host.is_assembly_mode or _spec_panel.visible:
		return false
	if _looked_prop.begins_with("item:"):
		_pick_up(_looked_prop.substr(5))
		return true
	if _looked_prop.begins_with("bin:"):
		if _held_item == "":
			_say("Pick up a leftover from Table 2 first, then bring it to the right bin.")
		else:
			_place(_looked_prop.substr(4))
		return true
	match _looked_prop:
		"clipboard":
			_open_spec_card()
			return true
		"toolbox":
			if cleanup_active:
				_use_toolbox_in_cleanup()
			else:
				_gather_tools()
			return true
	return false


## Both cables are back in: the 5S / 3Rs cleanup starts (leftovers appear on the desk).
func start_cleanup() -> void:
	if cleanup_active or cleanup_done:
		return
	cleanup_active = true
	_spawn_leftovers()
	_say("Cables are in. Now the 5S cleanup: return your tools to the toolbox and sort the leftovers on Table 2 into the right bins.")
	_refresh_host()


## Status line for the host while the cleanup runs.
func cleanup_status() -> String:
	var parts := []
	if _leftovers.size() > 0:
		parts.append("sort the leftovers on Table 2 (%d left)" % _leftovers.size())
	if not tools_returned:
		parts.append("return your tools to the toolbox")
	if parts.is_empty():
		return "Workspace clean!"
	return "5S & 3Rs: " + " and ".join(parts) + "."


## Sitting down at the workstation needs the spec card read and the tools in hand.
func can_sit() -> bool:
	if not spec_read:
		_say("Plan first: read the Spec Card on the desk (OHS rules) before you start.", true)
		return false
	if not tools_gathered:
		_say("Get your tools from the toolbox on Table 2 first.", true)
		return false
	return true


## Reassembly with Interact: thermal paste in hand goes on the CPU. True when handled here.
func intercept_reassemble() -> bool:
	if held_tool != "paste" or _hold_kind != "":
		return false
	var sm = _host.get_state_manager()
	if paste_applied:
		_say("Thermal paste is already on the CPU. Put the paste away (Q) and fit the cooler.")
		return true
	if sm and sm.is_part_installed("CPUCooler"):
		_say("The cooler is already fitted.")
		return true
	var missing: String = _host._coc1_1_missing_dep("CPUCooler")
	if missing != "":
		_say("Install the %s first. The thermal paste goes on after the other parts, just before the CPU cooler." % String(_host._part_friendly_names.get(missing, missing)), true)
		return true
	_start_hold()
	return true


## Reassembly gate for taking a part from the parts list. False keeps it in the list.
func can_pick_part(part: String) -> bool:
	if _host._coc1_1_phase != 3:
		return true
	if part == "CPUCooler" and not paste_applied:
		_say("Apply thermal paste on the CPU first (%s, then hold Interact). The cooler cannot go on without it." % _tool_hint("paste"), true)
		return false
	return true


# ------------------------------------------------------------------------------
# Frame update
# ------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if _host == null:
		return
	if _host._coc1_1_phase >= 5:
		_host.coc_prompt_text = ""
		if _ui.visible:
			_ui.visible = false
			_set_held_tool("")
		return

	_glow_spec_card()
	_looked_prop = "" if (_host.is_assembly_mode or _spec_panel.visible) else _find_looked_prop()
	if _toast_timer > 0.0:
		_toast_timer -= delta
	_update_prompt()

	_update_hold(delta)
	_aim_paste()

	var look := held_tool
	if look != _toolbar_look:
		_toolbar_look = look
		for t in _tool_buttons:
			var b := _tool_buttons[t] as Button
			UITheme.button(b, &"tab_active" if held_tool == t else &"tab", 16 if _host._is_mobile() else 13)


## The spec card is the first task: it glows until it has been read.
func _glow_spec_card() -> void:
	if _clipboard == null or (spec_read and _glow == null):
		return
	if spec_read:
		_glow = null
		_light.queue_free()
		for m in _clipboard.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_overlay = null
		return
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_glow.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
		for m in _clipboard.find_children("*", "MeshInstance3D", true, false):
			(m as MeshInstance3D).material_overlay = _glow
		_light = OmniLight3D.new()
		_light.light_color = Color(0.15, 0.55, 1.0)
		_light.omni_range = 1.6
		_light.position = Vector3(0, 0.3, 0)
		_clipboard.add_child(_light)
	var pulse := 0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.0045)
	_glow.albedo_color = Color(0.2, 0.65, 1.0, 0.08 + 0.6 * pulse)
	_light.light_energy = 0.1 + 0.6 * pulse


func _update_hold(delta: float) -> void:
	if _hold_kind == "":
		return
	if not _hold_input_down():
		_cancel_hold("Keep holding Interact to finish the paste.")
		return
	_hold_time += delta
	_ring.value = _hold_time / HOLD_SECONDS
	_ring.queue_redraw()
	if _hold_time >= HOLD_SECONDS:
		_finish_hold()


func _start_hold() -> void:
	_hold_kind = "paste"
	_hold_time = 0.0
	_ring.value = 0.0
	_ring.caption = "Applying thermal paste…"
	(_ring.get_node("Caption") as Label).text = _ring.caption
	_ring.visible = true
	_toast_timer = 0.0
	_host._arm_action(&"Use")


func _cancel_hold(message: String) -> void:
	_hold_kind = ""
	_ring.visible = false
	_say(message)


func _finish_hold() -> void:
	_hold_kind = ""
	_ring.visible = false
	paste_applied = true
	_show_paste_blob()
	GameAudio.play("place", -8.0)
	_set_held_tool("")       # the paste goes back down once it is on the CPU
	_say("Thermal paste applied. Now fit the CPU cooler.")
	_refresh_host()


func _hold_input_down() -> bool:
	return Input.is_action_pressed(&"interact") or Input.is_action_pressed(&"use_tool") \
		or Input.is_key_pressed(KEY_E) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)


# ------------------------------------------------------------------------------
# Input: tool key (C, Q to put away) and closing the spec card
# ------------------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if _host == null or _host._coc1_1_phase >= 5:
		return
	if _spec_panel.visible:
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit:
		return
	var key := (event as InputEventKey).keycode
	for t in TOOLS:
		if key == TOOLS[t]["key"]:
			_on_tool_pressed(t)
			get_viewport().set_input_as_handled()
			return
	if key == KEY_Q and held_tool != "":
		_set_held_tool("")
		get_viewport().set_input_as_handled()


func _on_tool_pressed(tool: String) -> void:
	if not tools_gathered:
		return
	var bench = _host.get("_coc1_1_bench")
	if bench and bench.holding():
		_say("Your hands are full: put the part down on Table 2 or install it first.", true)
		return
	_set_held_tool("" if held_tool == tool else tool)


func _set_held_tool(tool: String) -> void:
	if _hold_kind != "":
		_cancel_hold("")
		_toast_timer = 0.0
	held_tool = tool
	if _paste_in_hand:
		_paste_in_hand.visible = tool == "paste"
	if tool != "":
		GameAudio.play("tick", -10.0)


# ------------------------------------------------------------------------------
# Spec card and toolbox
# ------------------------------------------------------------------------------

## The spec card pauses the game: only "I have read the spec card" continues.
func _open_spec_card() -> void:
	# Sized now, from the real window: at mission start the viewport can still be tiny (editor game view).
	var view := get_viewport().get_visible_rect().size
	var card_size := Vector2(clampf(view.x - 32.0, 280.0, 620.0), clampf(view.y - 32.0, 240.0, 480.0))
	var card := _spec_panel.get_node("Card") as Control
	card.offset_left = -card_size.x * 0.5
	card.offset_right = card_size.x * 0.5
	card.offset_top = -card_size.y * 0.5
	card.offset_bottom = card_size.y * 0.5
	(card.find_child("Body", true, false) as Control).custom_minimum_size = Vector2(card_size.x - 44.0, 0)
	_spec_panel.visible = true
	_toast_timer = 0.0
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameAudio.play("whoosh", -10.0)


func _close_spec_card() -> void:
	_spec_panel.visible = false
	get_tree().paused = false
	if not spec_read:
		spec_read = true
		_say("Spec card read. Next: take your tools from the toolbox on Table 2.")
		_refresh_host()
	if not _host._is_mobile():
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _gather_tools() -> void:
	if tools_gathered:
		_say("You already have your tools.")
		return
	if not spec_read:
		_say("Read the Spec Card first, so you know what the job needs.", true)
		return
	tools_gathered = true
	_toolbar.visible = true
	_host._arm_action(&"Pickup")
	var pickup := load("res://Sounds/pickupitem.mp3") as AudioStream
	if pickup:
		_sfx.stream = pickup
		_sfx.play()
	_say("Tools ready: thermal paste (%s)." % _tool_hint("paste"))
	_refresh_host()


# ------------------------------------------------------------------------------
# 5S / 3Rs cleanup
# ------------------------------------------------------------------------------

func _pick_up(id: String) -> void:
	if _held_item != "":
		_say("You are holding the %s. Put it where it belongs first." % _leftover(_held_item)["name"], true)
		return
	var node := _leftovers.get(id) as Node3D
	if node == null:
		return
	if held_tool != "":
		_set_held_tool("")
	_hold_in_hand(node, 0.6)
	_held_item = id
	_host._arm_action(&"Pickup")
	GameAudio.play("tick", -8.0)
	_say("Holding: %s. Where does it belong?" % _leftover(id)["name"])


func _use_toolbox_in_cleanup() -> void:
	if _held_item != "":
		_place("toolbox")
	elif not tools_returned:
		_return_tools()
	else:
		_say("Your tools are already back in the toolbox.")


func _place(target: String) -> void:
	var info := _leftover(_held_item)
	if info["goes"] != target:
		sort_mistakes += 1
		var where := "toolbox" if target == "toolbox" else "%s bin" % BIN_NAMES[target]
		_say("✗ Not the %s. %s" % [where, info["why"]], true)
		return
	var node := _leftovers[_held_item] as Node3D
	_leftovers.erase(_held_item)
	_held_item = ""
	var drop := _target_top(target)
	node.reparent(self, true)
	var tw := create_tween()
	tw.tween_property(node, "global_position", drop + Vector3(0, 0.4, 0), 0.25).set_trans(Tween.TRANS_SINE)
	tw.tween_property(node, "global_position", drop - Vector3(0, 0.3, 0), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(node.queue_free)
	_host._arm_action(&"Place" if target == "toolbox" else &"Throw")
	GameAudio.play("place", -6.0)
	var where := "toolbox (Reuse)" if target == "toolbox" else "%s bin" % BIN_NAMES[target]
	_say("✓ %s → %s" % [info["name"], where])
	_refresh_host()
	_check_cleanup_done()


func _return_tools() -> void:
	_set_held_tool("")
	tools_returned = true
	_toolbar.visible = false
	_host._arm_action(&"Place")
	var drop := load("res://Sounds/dropping_item.mp3") as AudioStream
	if drop:
		_sfx.stream = drop
		_sfx.volume_db = -4.0
		_sfx.play()
	_say("Tools back in the toolbox (Set in order).")
	_refresh_host()
	_check_cleanup_done()


func _check_cleanup_done() -> void:
	if not tools_returned or not _leftovers.is_empty() or _held_item != "":
		return
	cleanup_active = false
	cleanup_done = true
	GameAudio.play("success", -6.0)
	_say("Workspace clean: tools returned and waste sorted (5S & 3Rs)!")
	_refresh_host()
	get_tree().create_timer(1.6).timeout.connect(func():
		if is_instance_valid(_host):
			_host._coc1_1_cleanup_finished()
	)


func _leftover(id: String) -> Dictionary:
	for info in LEFTOVERS:
		if info["id"] == id:
			return info
	return {}


## Top centre of a bin or of the toolbox, where a placed leftover drops in.
func _target_top(target: String) -> Vector3:
	var node := _toolbox if target == "toolbox" else _bins[target] as Node3D
	var box := _global_aabb(node)
	if box.size == Vector3.ZERO:
		return node.global_position + Vector3(0, TOOLBOX_HEIGHT if target == "toolbox" else BIN_HEIGHT, 0)
	return Vector3(box.get_center().x, box.end.y, box.get_center().z)


## Where to aim at a toolbox or bin, and how close to that point the crosshair has to be.
func _aim_target(node: Node3D, height: float, radius: float) -> Array:
	var box := _global_aabb(node)
	if box.size == Vector3.ZERO:
		return [node.global_position + Vector3(0, height * 0.5, 0), radius]
	return [box.get_center(), maxf(radius * 0.6, maxf(box.size.x, box.size.z) * 0.55)]


func _refresh_host() -> void:
	_host._update_task_tracker_coc1_1()
	_host._refresh_checklist_items_unified_active()


# ------------------------------------------------------------------------------
# Looking at the props
# ------------------------------------------------------------------------------

func _find_looked_prop() -> String:
	var cam := _host.player_camera as Camera3D
	if cam == null:
		return ""
	var origin := cam.global_position
	var forward := -cam.global_transform.basis.z
	var best := ""
	var best_t := REACH
	var targets := [
		["clipboard", _clipboard.global_position + Vector3(0, 0.25, 0), 0.6],
		["toolbox"] + _aim_target(_toolbox, TOOLBOX_HEIGHT, 1.1),
	]
	if cleanup_active:
		for id in _leftovers:
			var node := _leftovers[id] as Node3D
			if id != _held_item:
				targets.append(["item:" + id, node.global_position + Vector3(0, 0.12, 0), 0.4])
		for kind in _bins:
			targets.append(["bin:" + kind] + _aim_target(_bins[kind], BIN_HEIGHT, 0.75))
	for entry in targets:
		var centre: Vector3 = entry[1]
		var to := centre - origin
		var t := to.dot(forward)
		if t <= 0.0 or t >= best_t:
			continue
		if (to - forward * t).length() < float(entry[2]):
			best = entry[0]
			best_t = t
	return best


## What Interact does right now; shown in the status box at the bottom (COC_BaseScript.coc_prompt_text).
func _update_prompt() -> void:
	if _toast_timer > 0.0:
		_host.coc_prompt_text = _toast.text     # the latest message has the box for a moment
		return
	var text := ""
	if _looked_prop == "clipboard":
		text = "Read the Spec Card"
	elif _looked_prop == "toolbox" and not tools_gathered:
		text = "Take tools from the Toolbox"
	elif _looked_prop == "toolbox" and cleanup_active:
		if _held_item != "":
			text = "Put the %s in the Toolbox" % _leftover(_held_item)["name"]
		elif not tools_returned:
			text = "Return your tools to the Toolbox"
	elif _looked_prop.begins_with("item:") and _held_item != "":
		_host.coc_prompt_text = "Hands full: put the %s away first" % _leftover(_held_item)["name"]
		return
	elif _looked_prop.begins_with("item:"):
		text = "Pick up: " + _leftover(_looked_prop.substr(5))["name"]
	elif _looked_prop.begins_with("bin:"):
		var bin_name: String = BIN_NAMES[_looked_prop.substr(4)]
		text = ("Put in the %s bin" if _held_item != "" else "%s bin") % bin_name
	_host.coc_prompt_text = (("Tap Interact: " if _host._is_mobile() else "[E] ") + text) if text != "" else ""


# ------------------------------------------------------------------------------
# Building the props
# ------------------------------------------------------------------------------

func _build_clipboard(pos: Vector3, rot_y: float) -> void:
	_clipboard = Node3D.new()
	_clipboard.name = "COC11_SpecCard"
	add_child(_clipboard)
	_clipboard.global_position = pos
	_clipboard.rotation.y = rot_y
	_clipboard.add_child(_box(Vector3(0.52, 0.025, 0.72), Vector3(0, 0.0125, 0), Color(0.55, 0.38, 0.22)))
	_clipboard.add_child(_box(Vector3(0.44, 0.006, 0.6), Vector3(0, 0.028, 0.03), Color(0.96, 0.96, 0.93)))
	_clipboard.add_child(_box(Vector3(0.2, 0.03, 0.07), Vector3(0, 0.035, -0.31), Color(0.75, 0.76, 0.8)))
	var title := Label3D.new()
	title.text = "SPEC CARD\nPC-01"
	title.font_size = 64
	title.pixel_size = 0.0016
	title.modulate = Color(0.1, 0.15, 0.3)
	title.outline_size = 0
	title.rotation.x = -PI * 0.5
	title.position = Vector3(0, 0.034, -0.08)
	_clipboard.add_child(title)
	var lines := Label3D.new()
	lines.text = "Requirements\nOHS Rules"
	lines.font_size = 40
	lines.pixel_size = 0.0016
	lines.modulate = Color(0.3, 0.32, 0.38)
	lines.outline_size = 0
	lines.rotation.x = -PI * 0.5
	lines.position = Vector3(0, 0.034, 0.14)
	_clipboard.add_child(lines)


## Empty anchor where the toolbox model goes (on the floor beside the desk).
func _build_toolbox(pos: Vector3) -> void:
	_toolbox = Node3D.new()
	_toolbox.name = "COC11_Toolbox"
	add_child(_toolbox)
	_toolbox.global_position = pos
	_toolbox.rotation.y = deg_to_rad(-20.0)


## Uses the three bins of a placed 3_recycling_bins.glb model. False if one of them is missing.
func _use_placed_bins(root: Node3D) -> bool:
	var found := {}
	for kind in BIN_NODES:
		var bin := root.find_child(BIN_NODES[kind], true, false) as Node3D
		if bin == null:
			return false
		found[kind] = bin
	_bins = found
	return true


## Three empty bin anchors in a row on the floor (Recyclable, E-waste, General), each with a label.
func _build_bins(pos: Vector3) -> void:
	for i in BIN_ORDER.size():
		var kind: String = BIN_ORDER[i]
		var bin := Node3D.new()
		bin.name = "COC11_Bin_" + BIN_NAMES[kind].replace("-", "")
		add_child(bin)
		bin.global_position = pos + Vector3((i - 1) * BIN_SPACING, 0, 0)
		_bins[kind] = bin
		var tag := Label3D.new()
		tag.text = BIN_NAMES[kind]
		tag.font_size = 44
		tag.pixel_size = 0.0035
		tag.outline_size = 10
		tag.modulate = Color.WHITE
		tag.billboard = BaseMaterial3D.BILLBOARD_FIXED_Y
		bin.add_child(tag)
		tag.position = Vector3(0, BIN_HEIGHT + 0.22, 0)


## The job's leftovers in a row along the middle of TABLE_2, slightly enlarged so they stand out.
func _spawn_leftovers() -> void:
	var spots := {"box": -1.4, "bag": -0.6, "cable": 0.2, "battery": 1.0, "tissue": 1.8}
	for info in LEFTOVERS:
		var item := Node3D.new()
		item.name = "COC11_Leftover_" + info["id"]
		add_child(item)
		item.global_position = _table_top + Vector3(0, 0, spots[info["id"]])
		var model := _trash_model(info["id"])
		if model:
			item.add_child(model)
			_leftovers[info["id"]] = item
			continue
		item.scale = Vector3.ONE * 1.4
		match info["id"]:
			"box":
				item.add_child(_box(Vector3(0.5, 0.32, 0.42), Vector3(0, 0.16, 0), Color(0.66, 0.5, 0.32)))
				item.add_child(_box(Vector3(0.5, 0.005, 0.08), Vector3(0, 0.322, 0), Color(0.82, 0.74, 0.55)))
			"bag":
				var bag := _box(Vector3(0.36, 0.015, 0.5), Vector3(0, 0.008, 0), Color(0.62, 0.64, 0.68))
				((bag.mesh as BoxMesh).material as StandardMaterial3D).metallic = 0.6
				((bag.mesh as BoxMesh).material as StandardMaterial3D).roughness = 0.3
				item.add_child(bag)
				item.rotation.y = deg_to_rad(15.0)
			"cable":
				item.add_child(_box(Vector3(0.7, 0.012, 0.045), Vector3(0, 0.006, 0), Color(0.75, 0.1, 0.1)))
				item.add_child(_box(Vector3(0.07, 0.04, 0.06), Vector3(-0.38, 0.02, 0), Color(0.08, 0.08, 0.08)))
				item.add_child(_box(Vector3(0.07, 0.04, 0.06), Vector3(0.38, 0.02, 0), Color(0.08, 0.08, 0.08)))
				item.rotation.y = deg_to_rad(-25.0)
			"battery":
				var cell := MeshInstance3D.new()
				var disc := CylinderMesh.new()
				disc.top_radius = 0.09
				disc.bottom_radius = 0.09
				disc.height = 0.016
				cell.mesh = disc
				var metal := StandardMaterial3D.new()
				metal.albedo_color = Color(0.78, 0.79, 0.82)
				metal.metallic = 0.8
				metal.roughness = 0.25
				disc.material = metal
				cell.position = Vector3(0, 0.008, 0)
				item.add_child(cell)
			"tissue":
				var wad := MeshInstance3D.new()
				var ball := SphereMesh.new()
				ball.radius = 0.12
				ball.height = 0.15
				wad.mesh = ball
				var cloth := StandardMaterial3D.new()
				cloth.albedo_color = Color(0.95, 0.95, 0.93)
				ball.material = cloth
				wad.position = Vector3(0, 0.07, 0)
				item.add_child(wad)
				item.add_child(_box(Vector3(0.07, 0.01, 0.06), Vector3(0.03, 0.14, 0.02), Color(0.55, 0.56, 0.6)))
		_leftovers[info["id"]] = item


## The user's trash model, resting on the table, or null when its file is missing. [file, longest side]
func _trash_model(id: String) -> Node3D:
	var spec: Array = TRASH_MODELS[id]
	var path := "res://assets/Trash/" + String(spec[0])
	if not ResourceLoader.exists(path):
		return null
	var model := (load(path) as PackedScene).instantiate() as Node3D
	preload("res://Scripts/coc1/TrashLook.gd").apply(model)
	var box := AABB()
	var first := true
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (m as MeshInstance3D).transform * (m as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.get_longest_axis_size() <= 0.0:
		return model
	var size: float = float(spec[1]) / box.get_longest_axis_size()
	model.scale = Vector3.ONE * size
	model.position = Vector3(-box.get_center().x, -box.position.y, -box.get_center().z) * size
	return model


## The white thermal paste on the CPU, at the scene's AssemblyArea/Thermal_Paste node (on the CPU
## face when that node is missing).
func _show_paste_blob() -> void:
	if _paste_blob == null:
		_paste_blob = MeshInstance3D.new()
		_paste_blob.name = "COC11_PasteBlob"
		var mesh := CylinderMesh.new()
		mesh.top_radius = 0.05
		mesh.bottom_radius = 0.058
		mesh.height = 0.014
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.93, 0.93, 0.91)
		mat.roughness = 0.4
		mesh.material = mat
		_paste_blob.mesh = mesh
		add_child(_paste_blob)
	var spot := _host.get_node_or_null("AssemblyArea/Thermal_Paste") as Node3D
	if spot:
		_paste_blob.global_position = spot.global_position
	else:
		var cpu := _host.parts_map.get("CPU") as Node3D
		var box := _global_aabb(cpu) if cpu else AABB()
		if box.size == Vector3.ZERO:
			return
		_paste_blob.global_position = Vector3(box.position.x - 0.006, box.get_center().y, box.get_center().z)
	# The CPU faces the open side of the case (towards -x), so the paste lies flat on that face.
	_paste_blob.rotation = Vector3(0, 0, PI * 0.5)
	_paste_blob.visible = true


func _build_hand_slot() -> void:
	var cam := _host.player_camera as Camera3D
	if cam == null:
		return
	_hand_slot = Node3D.new()
	_hand_slot.name = "COC11_HandTool"
	cam.add_child(_hand_slot)
	_hand_slot.position = Vector3(0.42, -0.38, -1.05)
	_hand_slot.rotation = Vector3(deg_to_rad(8.0), deg_to_rad(12.0), 0)


## The thermal paste syringe, held in the hand while the paste tool is selected.
func _build_paste_in_hand() -> void:
	_paste_in_hand = Node3D.new()
	_paste_in_hand.name = "COC11_PasteInHand"
	var scene := load(PASTE_MODEL) as PackedScene
	if scene:
		_paste_in_hand.add_child(scene.instantiate())
	add_child(_paste_in_hand)
	_paste_info = _hold_in_hand(_paste_in_hand, 1.7)
	_paste_base = _paste_in_hand.transform
	_paste_in_hand.visible = false


## Turns the syringe in the fist so its nozzle points at the crosshair (the grip stays in the fist).
func _aim_paste() -> void:
	if _paste_info.is_empty() or not _paste_in_hand.visible:
		return
	var socket := _paste_in_hand.get_parent() as Node3D
	var cam := _host.player_camera as Camera3D
	if socket == null or cam == null:
		return
	var axis := (_paste_base.basis * (_paste_info["axis"] as Vector3)).normalized()
	# The grip sits at the socket origin, so the aim direction is the crosshair point in socket space
	var target := socket.global_transform.affine_inverse() * (cam.global_position - cam.global_transform.basis.z * 3.0)
	if target.length() < 0.001:
		return
	var turn := Basis(Quaternion(axis, target.normalized()))
	_paste_in_hand.transform = Transform3D(turn * _paste_base.basis, turn * _paste_base.origin)


## Shows a copy of `source`'s meshes in the fist while the player places `part` ("" empties the hand).
func show_part_in_hand(part: String, source: Node3D) -> void:
	if part == _hand_part_name:
		return
	if _hand_part and is_instance_valid(_hand_part):
		_hand_part.queue_free()
	_hand_part = null
	_hand_part_name = part
	_end_two_hands()
	if part == "" or source == null:
		return
	_hand_part = Node3D.new()
	_hand_part.name = "COC11_PartInHand"
	var inv := source.global_transform.affine_inverse()
	var meshes: Array = source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		meshes.append(source)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		for i in mi.mesh.get_surface_count():
			copy.set_surface_override_material(i, PartInHand.own_material(mi, i))   # not the blue placing glow
		copy.transform = inv * mi.global_transform
		_hand_part.add_child(copy)
	add_child(_hand_part)
	var arms = _host.get("_arms_node")
	var vs: float = arms.view_scale if arms else 1.0
	var length := _real_length(part, source) * vs
	if part in TWO_HANDS and arms:
		_hold_two_hands(_hand_part, length, arms)
	else:
		var info := _hold_in_hand(_hand_part, length / (0.15 * vs))   # hold_item makes the longest side 15 cm
		if not info.is_empty():
			# Gripped near its lower end, so the fingers do not cover most of the part
			var box: AABB = arms._items_aabb(_hand_part)
			var axis: Vector3 = info["axis"]
			var along := absf(box.size.dot(axis.abs()))
			_hand_part.transform.origin += _hand_part.transform.basis * (axis * along * 0.3)


## The part's longest side in hand space, from its size in the world (same factor for every part).
func _real_length(part: String, source: Node3D) -> float:
	if _hand_scale <= 0.0:
		var board = _host.parts_map.get("Motherboard")
		var board_len: float = _longest(_global_aabb(board)) if board else 0.0
		_hand_scale = MOTHERBOARD_IN_HANDS / board_len if board_len > 0.0001 else 0.1
	var node = _host.parts_map.get(part)
	var world_len := _longest(_global_aabb(node if node else source))
	return maxf(world_len * _hand_scale, 0.035)


func _longest(box: AABB) -> float:
	return maxf(box.size.x, maxf(box.size.y, box.size.z))


## Big parts: held flat in front of the camera, a hand on each side edge. The right arm is moved to the
## right edge every frame (update_two_hands) and a mirrored copy of it takes the left edge.
func _hold_two_hands(item: Node3D, length: float, arms: Node) -> void:
	var sway := arms.get_node("Sway") as Node3D
	item.get_parent().remove_child(item)
	sway.add_child(item)
	item.transform = Transform3D.IDENTITY
	var box: AABB = arms._items_aabb(item)
	if box.size.length() < 0.00001:
		return
	# Widest side across the screen, the next one up, the thinnest one facing the camera
	var order := [0, 1, 2]
	order.sort_custom(func(a, b): return box.size[a] > box.size[b])
	var cols := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	cols[order[0]] = Vector3.RIGHT
	cols[order[1]] = Vector3.UP
	cols[order[2]] = Vector3.BACK
	var b := Basis(cols[0], cols[1], cols[2])
	if b.determinant() < 0.0:
		cols[order[2]] = Vector3.FORWARD
		b = Basis(cols[0], cols[1], cols[2])
	if _hand_part_name in SHOW_BACK:
		b = Basis(Vector3.UP, PI) * b
	b = Basis(Vector3.RIGHT, deg_to_rad(-25.0)) * b.scaled(Vector3.ONE * (length / box.size[order[0]]))
	var vs: float = arms.view_scale
	var centre := Vector3(0.0, -0.15, -0.5) * vs - Vector3(0, 0, length * 0.25)
	item.transform = Transform3D(b, centre - b * box.get_center())
	arms._overlay_item(item)
	_solid(item)
	_two_hand = {"half": length * 0.5, "centre": centre}
	var arm := arms.get("_arm") as Node3D
	if arm:
		_left_arm = Node3D.new()
		_left_arm.name = "COC11_LeftHand"
		_left_arm.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)
		sway.add_child(_left_arm)
		_left_arm.add_child(arm.duplicate())
	update_two_hands()


## Keeps both hands on the edges of the big part being carried (COC_BaseScript calls it every frame).
func update_two_hands() -> void:
	if _two_hand.is_empty():
		return
	var arms = _host.get("_arms_node")
	if arms == null or arms.right_socket == null:
		return
	var sway := arms.get_node("Sway") as Node3D
	var model := arms.get_node("Sway/Model") as Node3D
	var arm := arms.get("_arm") as Node3D
	var target: Vector3 = _two_hand["centre"] + Vector3(float(_two_hand["half"]) * 0.92, 0.0, 0.0)
	var socket: Vector3 = sway.global_transform.affine_inverse() * (arms.right_socket as Node3D).global_position
	model.position += target - socket
	if _left_arm and is_instance_valid(_left_arm) and arm and _left_arm.get_child_count() > 0:
		(_left_arm.get_child(0) as Node3D).transform = model.transform * arm.transform


func _end_two_hands() -> void:
	if _two_hand.is_empty():
		return
	_two_hand = {}
	var arms = _host.get("_arms_node")
	if arms and is_instance_valid(arms):
		(arms.get_node("Sway/Model") as Node3D).position = Vector3.ZERO
	if _left_arm and is_instance_valid(_left_arm):
		_left_arm.queue_free()
	_left_arm = null


## The hand draws items over the world with no depth test, which suits flat tools but shows the inside
## of a solid part (PSU fan, syringe) through its front. Held items here keep depth testing.
func _solid(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i) as BaseMaterial3D
			if mat:
				mat.no_depth_test = false
	for c in node.get_children():
		_solid(c)


## Puts `node` (a node whose children are the item's meshes) in the first-person fist, sized from
## its bounds (ViewmodelArms.hold_item) and then scaled by `size` around the grip; in front of the
## camera when there is no hand. Returns hold_item's info ({} without a hand).
func _hold_in_hand(node: Node3D, size: float = 1.0) -> Dictionary:
	node.scale = Vector3.ONE
	var arms = _host.get("_arms_node")
	if arms and is_instance_valid(arms) and arms.has_method("hold_item"):
		var info: Dictionary = arms.hold_item(node, node.name)
		if not info.is_empty():
			node.transform = Transform3D(node.transform.basis.scaled(Vector3.ONE * size), node.transform.origin * size)
			_solid(node)
			return info
	if _hand_slot:
		node.reparent(_hand_slot, false)
		node.transform = Transform3D(Basis.from_scale(Vector3.ONE * 0.6), Vector3(0.0, 0.02, -0.35))
	return {}


func _exit_tree() -> void:
	_end_two_hands()
	if _hand_part and is_instance_valid(_hand_part):
		_hand_part.queue_free()
	if _paste_in_hand and is_instance_valid(_paste_in_hand):
		_paste_in_hand.queue_free()
	if _hand_slot and is_instance_valid(_hand_slot):
		_hand_slot.queue_free()


# ------------------------------------------------------------------------------
# UI
# ------------------------------------------------------------------------------

func _build_ui() -> void:
	_ui = CanvasLayer.new()
	_ui.layer = 6
	add_child(_ui)

	_toolbar = HBoxContainer.new()
	_toolbar.add_theme_constant_override("separation", 8)
	_toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_toolbar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_toolbar.offset_top = 14
	if _host and _host._is_mobile():
		# Phones: the Task Progress sits at the top centre, so the tool goes on the left edge, above
		# the joystick: in reach of the left thumb and off the view.
		_toolbar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		_toolbar.grow_horizontal = Control.GROW_DIRECTION_END
		_toolbar.grow_vertical = Control.GROW_DIRECTION_BOTH
		_toolbar.offset_left = 24
		_toolbar.offset_top = -96
		_toolbar.offset_bottom = -96
	_toolbar.visible = false
	_ui.add_child(_toolbar)
	for t in TOOLS:
		var b := Button.new()
		b.text = ("%s %s%s" % [TOOLS[t]["icon"], TOOLS[t]["name"], _key_suffix(t)]).strip_edges()
		b.custom_minimum_size = Vector2(0, UITheme.MIN_TOUCH)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_tool_pressed.bind(t))
		UITheme.button(b, &"tab", 13)
		if _host and _host._is_mobile():
			b.add_theme_font_size_override("font_size", 16)      # read at a glance beside the thumb
			b.custom_minimum_size = Vector2(176, 64)
			b.icon = load("res://assets/Icons/Thermal_Paster_Icon.png")     # the Free Build inventory's picture
			b.expand_icon = true
			b.add_theme_constant_override("icon_max_width", 40)
		_toolbar.add_child(b)
		_tool_buttons[t] = b

	_toast = Label.new()     # holds the latest message; the dialog box at the bottom shows it
	_toast.name = "LastMessage"
	_toast.visible = false
	_ui.add_child(_toast)

	_ring = HoldRing.new()
	_ring.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_ring.custom_minimum_size = Vector2(72, 72)
	_ring.offset_left = -36
	_ring.offset_top = -36
	_ring.offset_right = 36
	_ring.offset_bottom = 36
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.visible = false
	_ui.add_child(_ring)
	var caption := UITheme.label("", 14, UITheme.TEXT)
	caption.name = "Caption"
	caption.position = Vector2(-90, 78)
	caption.size = Vector2(252, 24)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.add_theme_color_override("font_outline_color", Color.BLACK)
	caption.add_theme_constant_override("outline_size", 4)
	_ring.add_child(caption)

	# Fixed-size card in the middle; the game is paused while it is open, so it keeps working then.
	_spec_panel = Control.new()
	_spec_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spec_panel.process_mode = Node.PROCESS_MODE_ALWAYS
	_spec_panel.visible = false
	_ui.add_child(_spec_panel)
	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.03, 0.08, 0.7)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_spec_panel.add_child(dim)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.panel(16, Color(0.05, 0.09, 0.19, 0.98), Color(0.0, 0.85, 1.0, 0.6), 20))
	card.name = "Card"
	card.anchor_left = 0.5
	card.anchor_right = 0.5
	card.anchor_top = 0.5
	card.anchor_bottom = 0.5
	_spec_panel.add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	card.add_child(v)
	v.add_child(UITheme.label("📋 Spec Card & Safety Rules", 20, UITheme.ACCENT))
	var body := RichTextLabel.new()
	body.name = "Body"
	body.bbcode_enabled = true
	body.scroll_active = true
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.text = SPEC_TEXT
	body.add_theme_font_size_override("normal_font_size", 14)
	body.add_theme_font_size_override("bold_font_size", 15)
	body.add_theme_color_override("default_color", UITheme.TEXT)
	v.add_child(body)
	var ok := Button.new()
	ok.text = "I have read the spec card"
	ok.custom_minimum_size = Vector2(0, UITheme.MIN_TOUCH)
	UITheme.button(ok, &"primary", 15)
	ok.pressed.connect(_close_spec_card)
	v.add_child(ok)


func _say(text: String, is_error: bool = false) -> void:
	if text == "":
		return
	_toast.text = text
	_toast.text = ("⚠ " + text) if is_error else text
	# Shown in the dialog box at the bottom (no floating box), see _update_prompt
	_toast_timer = 3.6
	if is_error:
		GameAudio.play("error", -10.0)


func _key_suffix(tool: String) -> String:
	if _host and _host._is_mobile():
		return ""
	return "  [%s]" % OS.get_keycode_string(TOOLS[tool]["key"])


func _tool_hint(tool: String) -> String:
	if _host._is_mobile():
		return ("tap %s %s" % [TOOLS[tool]["icon"], TOOLS[tool]["name"]]).replace("  ", " ")
	return "key %s" % OS.get_keycode_string(TOOLS[tool]["key"])


# ------------------------------------------------------------------------------
# Helpers
# ------------------------------------------------------------------------------

func _global_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is VisualInstance3D:
			var b: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			out = b if first else out.merge(b)
			first = false
		stack.append_array(n.get_children())
	return out


func _box(size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	m.mesh = mesh
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mesh.material = mat
	m.position = pos
	return m


## Height of whatever is under (x, z), found with a ray from above the desk; the floor if nothing hits.
func _floor_y(x: float, z: float, desk_y: float) -> float:
	var world: World3D = _host.get_world_3d()
	if world:
		var query := PhysicsRayQueryParameters3D.create(Vector3(x, desk_y + 1.0, z), Vector3(x, desk_y - 8.0, z))
		var hit: Dictionary = world.direct_space_state.intersect_ray(query)
		if hit.has("position"):
			return (hit["position"] as Vector3).y
	return desk_y - 3.35
