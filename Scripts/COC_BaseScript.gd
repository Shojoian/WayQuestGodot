# Scripts/COC_BaseScript.gd
# Dedicated script file for scenes/COC_1/COC_Base.tscn
extends "res://Scripts/pcAssemblyScript.gd"

# Quest Active Mode
var is_coc1_1: bool = false
var is_coc1_2: bool = false

# --- Task Tracker UI References ---
var _task_tracker_panel: PanelContainer = null
var _task_tracker_vbox: VBoxContainer = null
var _task_step_labels: Array[Label] = []

# --- COC 1.1 State Variables ---
# 0: Sit on Hay Chair
# 1: Disassemble PC Components (remove all 9 parts)
# 2: Reassemble PC Components (install all 9 parts)
# 3: Completed
var _coc1_1_phase: int = 0
var _coc1_1_total_parts: int = 9
var _disassembled_count: int = 0

# Component removal dependency map:
# Key: Part to remove -> Value: List of preceding parts that MUST be removed FIRST
var _removal_dependencies: Dictionary = {
	"CasePanel": [],
	"CPUCooler": ["CasePanel"],
	"RAM_000": ["CasePanel"],
	"RAM_001": ["CasePanel"],
	"SSD": ["CasePanel"],
	"HDD": ["CasePanel"],
	"PSU": ["CasePanel"],
	"CPU": ["CasePanel", "CPUCooler"],
	"Motherboard": ["CasePanel", "CPUCooler", "CPU"]
}

# Component assembly dependency map:
# Key: Part to install -> Value: List of required parts that MUST be installed FIRST
var _assembly_dependencies: Dictionary = {
	"Motherboard": [],
	"CPU": ["Motherboard"],
	"CPUCooler": ["Motherboard", "CPU"],
	"RAM_000": ["Motherboard"],
	"RAM_001": ["Motherboard"],
	"PSU": ["Motherboard"],
	"SSD": ["Motherboard"],
	"HDD": ["Motherboard"],
	"CasePanel": ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]
}

# User-friendly part names
var _part_friendly_names: Dictionary = {
	"CasePanel": "Side Panel",
	"CPUCooler": "CPU Fan/Cooler",
	"RAM_000": "RAM Stick 1",
	"RAM_001": "RAM Stick 2",
	"CPU": "CPU Processor",
	"Motherboard": "Motherboard",
	"PSU": "Power Supply (PSU)",
	"SSD": "SSD Drive",
	"HDD": "HDD Drive"
}

# Targeted part raycast candidate in disassembly mode
var _targeted_disassembly_part: String = ""

# --- COC 1.2 State Variables ---
var _coc1_2_step: int = 0 # 0: Insert USB, 1: Turn ON UPS_Main, 2: Turn ON Power_Button, 3: PC Powered On (Interact Monitor)

# Monitor Phase 2 UI elements
var _monitor_overlay: CanvasLayer = null
var _bootable_maker_window: PanelContainer = null
var _iso_browser_window: PanelContainer = null
var _warning_dialog_window: PanelContainer = null
var _flashing_window: PanelContainer = null
var _quest_completed_window: PanelContainer = null
var _iso_selected_name: String = ""

func _ready() -> void:
	# Determine active quest
	if Global.active_simulator_quest == 11:
		is_coc1_1 = true
	elif Global.active_simulator_quest == 12:
		is_coc1_2 = true

	# Always pre-register all 9 parts as installed for COC_Base.tscn by default!
	# This guarantees COC_Base.tscn starts fully assembled regardless of where or how it is opened.
	_pre_register_all_parts()

	super._ready()

	if is_coc1_1:
		_setup_coc1_1_environment()
		_create_task_tracker_ui_coc1_1()
		_update_task_tracker_coc1_1()
	else:
		_setup_coc1_2_environment()
		_create_task_tracker_ui_coc1_2()
		_update_task_tracker_coc1_2()

func _pre_register_all_parts() -> void:
	var sm = get_state_manager()
	if sm:
		sm.installed_parts.clear()
		sm.inventory.clear()
		var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
		for p in core_parts:
			sm.register_installed_part(p)

func _prepopulate_inventory_for_testing() -> void:
	print("[COC DIAGNOSTIC] _prepopulate_inventory_for_testing overridden call (preventing part removal)")
	var sm = get_state_manager()
	if sm: sm.inventory.clear()

# ------------------------------------------------------------------------------
# SETUP FUNCTIONS
# ------------------------------------------------------------------------------
func _setup_coc1_1_environment() -> void:
	print("[COC DIAGNOSTIC] _setup_coc1_1_environment executed")
	var sm = get_state_manager()
	if sm:
		sm.installed_parts.clear()
		sm.inventory.clear()

	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	for p in core_parts:
		if sm: sm.register_installed_part(p)

	# Force every single child mesh inside AssemblyArea to be visible
	var asm_area = get_node_or_null("AssemblyArea")
	if asm_area:
		_set_node_tree_visible_recursive(asm_area, true)

	for pname in parts_map:
		if is_instance_valid(parts_map[pname]):
			parts_map[pname].visible = true
		var sz = get_node_or_null("SnapZone_" + pname)
		if sz and sz.get("target_node"):
			sz.get("target_node").visible = true

	# Remove Inventory icon button from UI if present
	var inv_btn = get_node_or_null("UI/InventoryButton")
	if inv_btn: inv_btn.visible = false

	# Hide Parts List & Scroll Container during Disassembly Phase
	var parts_panel = get_node_or_null("UI/Panel")
	if parts_panel: parts_panel.visible = false
	var parts_scroll = get_node_or_null("UI/ScrollContainer")
	if parts_scroll: parts_scroll.visible = false
	var toggle_btn = get_node_or_null("UI/TogglePartsListBtn")
	if toggle_btn: toggle_btn.visible = false

	# Refresh HUD
	update_hud()

	# Ethernet visuals present but inactive
	_set_ethernet_visuals_visible()

	# Set status prompt to sit on chair first
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "Please sit on the [Hay Chair] to begin disassembling the PC."
		status_label.modulate = Color(1.0, 0.85, 0.2)

func _set_node_tree_visible_recursive(node: Node, vis: bool) -> void:
	if node is Node3D:
		node.visible = vis
	for child in node.get_children():
		_set_node_tree_visible_recursive(child, vis)

func _setup_coc1_2_environment() -> void:
	# Fully assembled PC
	var sm = get_state_manager()
	if sm:
		var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
		for p in core_parts:
			sm.register_installed_part(p)
			var node = find_child(p, true, false)
			if node: node.visible = true

	# Hide parts list panel
	var parts_panel = get_node_or_null("UI/Panel")
	if parts_panel: parts_panel.visible = false
	var parts_scroll = get_node_or_null("UI/ScrollContainer")
	if parts_scroll: parts_scroll.visible = false
	var toggle_btn = get_node_or_null("UI/TogglePartsListBtn")
	if toggle_btn: toggle_btn.visible = false

	# Ethernet visuals
	_set_ethernet_visuals_visible()

func _set_ethernet_visuals_visible() -> void:
	var router_socket = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
	if not router_socket: router_socket = get_node_or_null("Router/RJ45 SOCKET ROUTER")
	if router_socket:
		router_socket.visible = true
		for child in router_socket.get_children(): child.visible = true

	var rj45_cable = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not rj45_cable: rj45_cable = get_node_or_null("Router/RJ45_TO_PC_Main")
	if rj45_cable:
		rj45_cable.visible = true
		for child in rj45_cable.get_children(): child.visible = true

	var rj45_socket = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not rj45_socket: rj45_socket = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
	if rj45_socket:
		rj45_socket.visible = true
		for child in rj45_socket.get_children(): child.visible = true

	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var mesh_node = server_cables.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
		if mesh_node: mesh_node.visible = true

	Global.pc_ethernet_connected = true
	Global.is_network_wired = true
	Global.is_rj45_crimped = true

# ------------------------------------------------------------------------------
# TASK TRACKER UI (COC 1.1 & COC 1.2)
# ------------------------------------------------------------------------------
func _create_task_tracker_ui_coc1_1() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	if ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.16, 0.88)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.5, 0.85, 0.8)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	_task_tracker_panel.add_theme_stylebox_override("panel", style)
	ui_node.add_child(_task_tracker_panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_task_tracker_panel.add_child(margin)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "TASK PROGRESS — COC 1.1"
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_task_tracker_vbox.add_child(header)

	_task_tracker_vbox.add_child(HSeparator.new())

	var steps_text = [
		"1. Sit on [Hay Chair] at workstation",
		"2. Disassemble PC components (0/9)",
		"3. Reassemble PC components (0/9)"
	]

	_task_step_labels.clear()
	for t in steps_text:
		var lbl = Label.new()
		lbl.text = "[ ] " + t
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_task_tracker_vbox.add_child(lbl)
		_task_step_labels.append(lbl)

func _update_task_tracker_position() -> void:
	if not _task_tracker_panel: return
	if _coc1_1_phase == 1:
		# Disassembly Phase (Seated on Hay Chair): Position at Bottom-Left
		_task_tracker_panel.anchor_left = 0.0
		_task_tracker_panel.anchor_right = 0.0
		_task_tracker_panel.anchor_top = 1.0
		_task_tracker_panel.anchor_bottom = 1.0
		_task_tracker_panel.offset_left = 15.0
		_task_tracker_panel.offset_right = 350.0
		_task_tracker_panel.offset_top = -210.0
		_task_tracker_panel.offset_bottom = -15.0
	else:
		# Not seated (Phase 0) OR Assembly Phase (Phase 2): Position at Top-Right
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 15.0
		_task_tracker_panel.offset_bottom = 210.0

func _update_task_tracker_coc1_1() -> void:
	_update_task_tracker_position()
	if _task_step_labels.size() < 3: return

	# Update disassembling count string based on actual removed parts
	var sm = get_state_manager()
	var total_core = 9
	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	
	var installed_count = 0
	if sm:
		for p in core_parts:
			if sm.is_part_installed(p):
				installed_count += 1
	else:
		installed_count = 0

	# Disassembly progress string
	var dis_count = 9 if _coc1_1_phase >= 2 else (total_core - installed_count)
	_task_step_labels[1].text = "[ ] 2. Disassemble PC components (%d/9)" % dis_count

	# Reassemble progress string
	var actual_reassembled = installed_count if _coc1_1_phase >= 2 else 0
	_task_step_labels[2].text = "[ ] 3. Reassemble PC components (%d/9)" % actual_reassembled

	for i in range(_task_step_labels.size()):
		var lbl = _task_step_labels[i]
		if i < _coc1_1_phase:
			lbl.text = lbl.text.replace("[ ] ", "[✓] ").replace("[►] ", "[✓] ")
			lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
		elif i == _coc1_1_phase:
			lbl.text = lbl.text.replace("[ ] ", "[►] ")
			lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
		else:
			lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))

func _create_task_tracker_ui_coc1_2() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	if ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.anchor_left = 1.0
	_task_tracker_panel.anchor_right = 1.0
	_task_tracker_panel.anchor_top = 0.0
	_task_tracker_panel.anchor_bottom = 0.0
	_task_tracker_panel.offset_left = -340.0
	_task_tracker_panel.offset_right = -15.0
	_task_tracker_panel.offset_top = 15.0
	_task_tracker_panel.offset_bottom = 220.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.08, 0.16, 0.88)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.5, 0.85, 0.8)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 8
	_task_tracker_panel.add_theme_stylebox_override("panel", style)
	ui_node.add_child(_task_tracker_panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_task_tracker_panel.add_child(margin)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.add_theme_constant_override("separation", 6)
	margin.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "TASK PROGRESS — COC 1.2"
	header.add_theme_font_size_override("font_size", 14)
	header.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_task_tracker_vbox.add_child(header)

	_task_tracker_vbox.add_child(HSeparator.new())

	var steps_text = [
		"1. Insert usb_desk into usb_pc",
		"2. Open/turn on UPS_Main",
		"3. Turn on AssemblyArea/Power_Button_Main_PC",
		"4. Interact with Monitor Screen"
	]

	_task_step_labels.clear()
	for t in steps_text:
		var lbl = Label.new()
		lbl.text = "[ ] " + t
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_task_tracker_vbox.add_child(lbl)
		_task_step_labels.append(lbl)

func _update_task_tracker_coc1_2() -> void:
	for i in range(_task_step_labels.size()):
		var lbl = _task_step_labels[i]
		if i < _coc1_2_step:
			lbl.text = lbl.text.replace("[ ] ", "[✓] ").replace("[►] ", "[✓] ")
			lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
		elif i == _coc1_2_step:
			lbl.text = lbl.text.replace("[ ] ", "[►] ")
			lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
		else:
			lbl.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))

# ------------------------------------------------------------------------------
# INTERACTION & RAYCAST OVERRIDES
# ------------------------------------------------------------------------------
func enter_assembly_mode() -> void:
	super.enter_assembly_mode()
	if is_coc1_1 and _coc1_1_phase == 0:
		_coc1_1_phase = 1 # Advance to Disassembly phase once seated
		_update_task_tracker_coc1_1()
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Aim at a component with crosshair and press [E] to remove it."
			status_label.modulate = Color(0.3, 0.9, 1.0)

func _process(delta: float) -> void:
	super._process(delta)

	# Block RJ45 interaction in both quests
	if hovered_server_button in ["ROUTER_RJ45_SOCKET", "PC_MAIN_RJ45_SOCKET"]:
		hovered_server_button = ""

	if is_coc1_1:
		_process_coc1_1_disassembly_raycast()

func _process_coc1_1_disassembly_raycast() -> void:
	if _coc1_1_phase != 1 or not is_assembly_mode or not player_camera:
		_targeted_disassembly_part = ""
		return

	var sm = get_state_manager()
	if not sm: return

	var cam_pos = player_camera.global_position
	var cam_forward = -player_camera.global_transform.basis.z.normalized()
	var detected_part = ""

	# Always target CasePanel first while installed
	if sm.is_part_installed("CasePanel"):
		detected_part = "CasePanel"
	else:
		var vp = get_viewport()
		if vp:
			var center_pos = vp.get_visible_rect().size * 0.5
			var from = player_camera.project_ray_origin(center_pos)
			var to = from + player_camera.project_ray_normal(center_pos) * 10.0

			var query = PhysicsRayQueryParameters3D.create(from, to)
			query.collision_mask = 16 # SnapZone collision layer
			query.collide_with_areas = true
			query.collide_with_bodies = true

			var space_state = get_world_3d().direct_space_state
			var result = space_state.intersect_ray(query)

			if result and result.has("collider"):
				var col = result["collider"]
				if col and col.name.begins_with("SnapZone_"):
					var candidate = col.name.replace("SnapZone_", "")
					if sm.is_part_installed(candidate):
						detected_part = candidate

		# Fallback angle targeting if direct physics raycast did not hit a SnapZone
		if detected_part == "":
			var best_score = -999.0
			for pname in sm.installed_parts:
				var node = parts_map.get(pname)
				if not node: node = find_child(pname, true, false)
				if node and node.visible:
					# Use global position or visual center of the node
					var target_pos = node.global_position
					if node is VisualInstance3D:
						var aabb = node.get_aabb()
						target_pos = node.global_transform * aabb.get_center()

					var dist = cam_pos.distance_to(target_pos)
					if dist < 6.0:
						var to_target = (target_pos - cam_pos).normalized()
						var dot = cam_forward.dot(to_target)
						# Score formula penalizes distance and prioritizes center of crosshair
						var score = dot * 100.0 - dist * 5.0
						if dot > 0.40 and score > best_score:
							best_score = score
							detected_part = pname

	_targeted_disassembly_part = detected_part
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		if _targeted_disassembly_part != "":
			var fname = _part_friendly_names.get(_targeted_disassembly_part, _targeted_disassembly_part)
			status_label.text = "Press [E] to remove " + fname
			status_label.modulate = Color(1.0, 0.9, 0.3)
		elif is_assembly_mode:
			status_label.text = "Aim at a component with crosshair and press [E] to remove it."
			status_label.modulate = Color(0.3, 0.9, 1.0)

func _handle_interact() -> void:
	if is_coc1_1 and is_assembly_mode:
		if _coc1_1_phase == 1 and _targeted_disassembly_part != "":
			_try_remove_component(_targeted_disassembly_part)
			return
		elif _coc1_1_phase == 2:
			# If crosshair is pointing at CasePanel or CasePanel is selected, trigger install validation
			if selected_part_name == "" and _targeted_disassembly_part == "CasePanel":
				selected_part_name = "CasePanel"
			if selected_part_name != "":
				install_selected_part()
				return
	super._handle_interact()

func _unhandled_input(event: InputEvent) -> void:
	if is_coc1_1 and is_assembly_mode:
		if (event is InputEventKey and event.pressed and event.keycode == KEY_E) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
			if _coc1_1_phase == 1 and _targeted_disassembly_part != "":
				_try_remove_component(_targeted_disassembly_part)
				get_viewport().set_input_as_handled()
				return
			elif _coc1_1_phase == 2:
				if selected_part_name == "" and _targeted_disassembly_part == "CasePanel":
					selected_part_name = "CasePanel"
				if selected_part_name != "":
					install_selected_part()
					get_viewport().set_input_as_handled()
					return
	super._unhandled_input(event)

# ------------------------------------------------------------------------------
# DISASSEMBLY & REASSEMBLY DEPENDENCY LOGIC (COC 1.1)
# ------------------------------------------------------------------------------
func _try_remove_component(part_name: String) -> void:
	var sm = get_state_manager()
	if not sm: return

	var fname = _part_friendly_names.get(part_name, part_name)
	var required_removals: Array = _removal_dependencies.get(part_name, [])
	
	# Check if any required preceding part is STILL installed
	for preceding_part in required_removals:
		if sm.is_part_installed(preceding_part):
			var prec_fname = _part_friendly_names.get(preceding_part, preceding_part)
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "Cannot remove %s yet.\nPlease remove the %s first." % [fname, prec_fname]
				status_label.modulate = Color(1.0, 0.35, 0.35)
				get_tree().create_timer(3.0).timeout.connect(func():
					if status_label: status_label.modulate = Color.WHITE
				)
			return

	# Removal allowed!
	sm.installed_parts.erase(part_name)
	
	# Hide component 3D mesh
	var node = parts_map.get(part_name)
	if node and is_instance_valid(node):
		node.visible = false
	var fc_node = find_child(part_name, true, false)
	if fc_node and is_instance_valid(fc_node):
		fc_node.visible = false

	# Add to inventory / parts list
	var data = PCComponentData.new()
	data.part_name = part_name
	data.part_type = "Component"
	var deps: Array = _assembly_dependencies.get(part_name, [])
	var deps_typed: Array[String] = []
	for d in deps: deps_typed.append(str(d))
	data.required_dependencies = deps_typed
	sm.add_to_inventory(data)

	_disassembled_count += 1
	_update_task_tracker_coc1_1()
	update_hud()

	var remove_sfx = load("res://Sounds/pickupitem.mp3")
	if remove_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = remove_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "%s removed and added to Parts List!" % fname
		status_label.modulate = Color(0.3, 0.95, 0.4)

	# Check if all 9 components disassembled
	if _disassembled_count >= _coc1_1_total_parts:
		_coc1_1_phase = 2 # Transition to Reassembly phase
		selected_part_name = "" # Reset selected part name so no part is selected by default
		
		# CRITICAL: Clear sm.installed_parts so installed count starts at exactly 0/9 for assembly!
		if sm:
			sm.installed_parts.clear()
			
		_update_task_tracker_coc1_1()

		# Make PC Parts List UI visible for Assembly Phase!
		var parts_panel = get_node_or_null("UI/Panel")
		if parts_panel: parts_panel.visible = true
		var parts_scroll = get_node_or_null("UI/ScrollContainer")
		if parts_scroll: parts_scroll.visible = true
		var toggle_btn = get_node_or_null("UI/TogglePartsListBtn")
		if toggle_btn: toggle_btn.visible = true

		if status_label:
			status_label.text = "Disassembly Complete! You can now assemble the PC."
			status_label.modulate = Color(1.0, 0.85, 0.2)

# Helper method to install selected part
func _do_install_selected_part() -> void:
	if selected_part_name == "": return
	var sm = get_state_manager()
	if not sm: return
	
	var pname = selected_part_name
	sm.register_installed_part(pname)
	var target_node = parts_map.get(pname)
	if target_node:
		target_node.visible = true
	selected_part_name = ""
	update_hud()
	_on_part_snapped(pname)

func _on_part_snapped(pname: String) -> void:
	if not is_coc1_1: return
	update_hud()
	_update_task_tracker_coc1_1()
	var sm = get_state_manager()
	if not sm: return
	
	var all_installed = true
	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	for p in core_parts:
		if not sm.is_part_installed(p):
			all_installed = false
			break

	if all_installed and _coc1_1_phase == 2:
		_coc1_1_phase = 3
		_update_task_tracker_coc1_1()
		_show_coc1_1_completion_popup()

# Override installation attempt to enforce assembly dependencies
func install_selected_part() -> void:
	# Block re-installation during initial or disassembly phase (must be in phase 2: Assembly Phase)
	if is_coc1_1 and _coc1_1_phase != 2:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Cannot re-install parts during the Disassembly Phase!"
			status_label.modulate = Color(1.0, 0.35, 0.35)
		return

	if not is_coc1_1:
		_do_install_selected_part()
		return

	if selected_part_name == "": return
	var sm = get_state_manager()
	if not sm: return

	var fname = _part_friendly_names.get(selected_part_name, selected_part_name)

	# --- HARD LOCK: Side Panel validation ---
	if selected_part_name == "CasePanel":
		var required_internals = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]
		for internal_part in required_internals:
			if not sm.is_part_installed(internal_part):
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "You need to install the required PC components first."
					status_label.modulate = Color(1.0, 0.35, 0.35)
					get_tree().create_timer(3.0).timeout.connect(func():
						if status_label: status_label.modulate = Color.WHITE
					)
				return

	var required_installs: Array = _assembly_dependencies.get(selected_part_name, [])

	for req_part in required_installs:
		if not sm.is_part_installed(req_part):
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				if req_part == "Motherboard":
					status_label.text = "You need to install the Motherboard first."
				else:
					var req_fname = _part_friendly_names.get(req_part, req_part)
					status_label.text = "Cannot install %s yet.\nPlease install the %s first." % [fname, req_fname]
				status_label.modulate = Color(1.0, 0.35, 0.35)
				get_tree().create_timer(3.0).timeout.connect(func():
					if status_label: status_label.modulate = Color.WHITE
				)
			return

	# Installation allowed!
	_do_install_selected_part()
	_update_task_tracker_coc1_1()

	# Check completion across all 9 core parts
	var all_installed = true
	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	for p in core_parts:
		if not sm.is_part_installed(p):
			all_installed = false
			break

	if all_installed:
		_coc1_1_phase = 3
		_update_task_tracker_coc1_1()
		_show_coc1_1_completion_popup()

func _show_coc1_1_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window): return

	# Hide Parts List & Toggle Button on quest completion modal
	var parts_panel = get_node_or_null("UI/Panel")
	if parts_panel: parts_panel.visible = false
	var parts_scroll = get_node_or_null("UI/ScrollContainer")
	if parts_scroll: parts_scroll.visible = false
	var toggle_btn = get_node_or_null("UI/TogglePartsListBtn")
	if toggle_btn: toggle_btn.visible = false

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "COC1_1CompletionWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -230
	_quest_completed_window.offset_right = 230
	_quest_completed_window.offset_top = -100
	_quest_completed_window.offset_bottom = 100

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.06, 0.16, 0.1, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.corner_radius_top_left = 12
	ws.corner_radius_top_right = 12
	ws.corner_radius_bottom_left = 12
	ws.corner_radius_bottom_right = 12
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	_quest_completed_window.add_theme_stylebox_override("panel", ws)
	add_child(_quest_completed_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_quest_completed_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "🎉 QUEST 1.1 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(title)

	var desc = Label.new()
	desc.text = "Desktop Hardware Disassembled & Reassembled Successfully!"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = "Finish & Return"
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(finish_btn)

	Global.update_quest_progress(11, 100.0)

	finish_btn.pressed.connect(func():
		_quest_completed_window.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ------------------------------------------------------------------------------
# COC 1.2 FLOW OVERRIDES
# ------------------------------------------------------------------------------
func _pickup_usb_desk() -> void:
	super._pickup_usb_desk()

func _insert_usb() -> void:
	super._insert_usb()
	if is_coc1_2 and usb_quest_state == USBQuestState.INSERTED and _coc1_2_step == 0:
		_coc1_2_step = 1
		_update_task_tracker_coc1_2()

func _toggle_ups_main() -> void:
	super._toggle_ups_main()
	if is_coc1_2 and ups_main_power_on and _coc1_2_step == 1:
		_coc1_2_step = 2
		_update_task_tracker_coc1_2()

func _press_power_button() -> void:
	if not ups_main_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Turn on the UPS_Main first!"
			status_label.modulate = Color.RED
		return

	Global.is_pc_power_on = not Global.is_pc_power_on
	_set_pc_power_visuals(Global.is_pc_power_on)
	_set_light_indicator_color(Color.GREEN if Global.is_pc_power_on else Color.RED)

	if is_coc1_2 and Global.is_pc_power_on and _coc1_2_step == 2:
		_coc1_2_step = 3
		_update_task_tracker_coc1_2()

func _interact_main_pc_monitor() -> void:
	if not Global.is_pc_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Turn on the PC power button first!"
			status_label.modulate = Color.RED
		return

	if is_coc1_2:
		if usb_quest_state != USBQuestState.INSERTED:
			_show_no_bootable_device_overlay()
		else:
			_launch_phase2_monitor_ui()

# --- PHASE 2 — Monitor UI Flow: Creating the Bootable USB ---
func _launch_phase2_monitor_ui() -> void:
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	add_child(_monitor_overlay)

	var bg = TextureRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	var wp_tex = load("res://assets/monitor_bg.jpg") as Texture2D
	if wp_tex:
		bg.texture = wp_tex
	else:
		var color_bg = ColorRect.new()
		color_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		color_bg.color = Color(0.08, 0.15, 0.25)
		_monitor_overlay.add_child(color_bg)
	_monitor_overlay.add_child(bg)

	_show_desktop_phase_1()

# Step 1: File Explorer — Checking USB Health
func _show_desktop_phase_1() -> void:
	var desktop_panel = Control.new()
	desktop_panel.name = "DesktopPanel"
	desktop_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(desktop_panel)

	# Taskbar
	var taskbar = Panel.new()
	taskbar.anchor_top = 1.0
	taskbar.anchor_bottom = 1.0
	taskbar.anchor_right = 1.0
	taskbar.offset_top = -40
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.05, 0.07, 0.12, 0.95)
	taskbar.add_theme_stylebox_override("panel", tb_style)
	desktop_panel.add_child(taskbar)

	# This PC Desktop Icon
	var this_pc_btn = Button.new()
	this_pc_btn.name = "ThisPCIcon"
	this_pc_btn.offset_left = 30
	this_pc_btn.offset_top = 30
	this_pc_btn.custom_minimum_size = Vector2(90, 95)
	
	var icon_vbox = VBoxContainer.new()
	icon_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	var icon_tex = TextureRect.new()
	icon_tex.custom_minimum_size = Vector2(48, 48)
	icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var pc_img = load("res://assets/server_icon.png") as Texture2D
	if pc_img: icon_tex.texture = pc_img
	icon_vbox.add_child(icon_tex)

	var icon_lbl = Label.new()
	icon_lbl.text = "This PC"
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", 12)
	icon_vbox.add_child(icon_lbl)
	this_pc_btn.add_child(icon_vbox)

	var transparent_sb = StyleBoxEmpty.new()
	this_pc_btn.add_theme_stylebox_override("normal", transparent_sb)
	desktop_panel.add_child(this_pc_btn)

	var double_click_timer: float = 0.0
	this_pc_btn.pressed.connect(func():
		var now = Time.get_ticks_msec() / 1000.0
		if now - double_click_timer < 0.4:
			_open_this_pc_window(desktop_panel)
		double_click_timer = now
	)

func _open_this_pc_window(parent: Control) -> void:
	if parent.has_node("ThisPCWindow"): return

	var win = PanelContainer.new()
	win.name = "ThisPCWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -300
	win.offset_right = 300
	win.offset_top = -200
	win.offset_bottom = 180

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.12, 0.15, 0.22, 0.98)
	ws.border_width_left = 1
	ws.border_width_right = 1
	ws.border_width_top = 1
	ws.border_width_bottom = 1
	ws.border_color = Color(0.3, 0.5, 0.8, 0.8)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", ws)
	parent.add_child(win)

	var vbox = VBoxContainer.new()
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var t_sb = StyleBoxFlat.new()
	t_sb.bg_color = Color(0.08, 0.1, 0.16)
	title_bar.add_theme_stylebox_override("panel", t_sb)
	vbox.add_child(title_bar)

	var t_hbox = HBoxContainer.new()
	title_bar.add_child(t_hbox)
	var t_lbl = Label.new()
	t_lbl.text = "  This PC — Devices and drives"
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_hbox.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.pressed.connect(func(): win.queue_free())
	t_hbox.add_child(close_btn)

	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 20)
	content_margin.add_theme_constant_override("margin_right", 20)
	content_margin.add_theme_constant_override("margin_top", 20)
	content_margin.add_theme_constant_override("margin_bottom", 20)
	vbox.add_child(content_margin)

	var drive_vbox = VBoxContainer.new()
	drive_vbox.add_theme_constant_override("separation", 14)
	content_margin.add_child(drive_vbox)

	var drive_card = PanelContainer.new()
	var dc_sb = StyleBoxFlat.new()
	dc_sb.bg_color = Color(0.18, 0.22, 0.32, 0.9)
	dc_sb.border_width_left = 1
	dc_sb.border_width_right = 1
	dc_sb.border_width_top = 1
	dc_sb.border_width_bottom = 1
	dc_sb.border_color = Color(0.4, 0.6, 0.9, 0.6)
	dc_sb.corner_radius_top_left = 6
	dc_sb.corner_radius_top_right = 6
	dc_sb.corner_radius_bottom_left = 6
	dc_sb.corner_radius_bottom_right = 6
	drive_card.add_theme_stylebox_override("panel", dc_sb)
	drive_vbox.add_child(drive_card)

	var dc_margin = MarginContainer.new()
	dc_margin.add_theme_constant_override("margin_left", 14)
	dc_margin.add_theme_constant_override("margin_right", 14)
	dc_margin.add_theme_constant_override("margin_top", 12)
	dc_margin.add_theme_constant_override("margin_bottom", 12)
	drive_card.add_child(dc_margin)

	var dc_hbox = HBoxContainer.new()
	dc_hbox.add_theme_constant_override("separation", 14)
	dc_margin.add_child(dc_hbox)

	var usb_icon = TextureRect.new()
	usb_icon.custom_minimum_size = Vector2(40, 40)
	usb_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var icon_res = load("res://assets/IMAGE IN INVENTORY/USB.png") as Texture2D
	if icon_res: usb_icon.texture = icon_res
	dc_hbox.add_child(usb_icon)

	var info_vbox = VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dc_hbox.add_child(info_vbox)

	var drive_name = Label.new()
	drive_name.text = "USB Drive (E:)"
	drive_name.add_theme_font_size_override("font_size", 14)
	drive_name.add_theme_color_override("font_color", Color(1, 1, 1))
	info_vbox.add_child(drive_name)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size.y = 12
	pbar.max_value = 15.0
	pbar.value = 0.1
	pbar.show_percentage = false
	info_vbox.add_child(pbar)

	var cap_lbl = Label.new()
	cap_lbl.text = "USB Drive (E:) - 14.9 GB free of 15.0 GB"
	cap_lbl.add_theme_font_size_override("font_size", 12)
	cap_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	info_vbox.add_child(cap_lbl)

	# Verify button
	var check_btn = Button.new()
	check_btn.text = "Verify Capacity & Continue"
	check_btn.custom_minimum_size = Vector2(180, 36)
	check_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	drive_vbox.add_child(check_btn)

	check_btn.pressed.connect(func():
		win.queue_free()
		parent.queue_free()
		_show_desktop_phase_2()
	)

# Step 2: Return to Desktop & Launch Bootable Maker
func _show_desktop_phase_2() -> void:
	var desktop_panel = Control.new()
	desktop_panel.name = "DesktopPanelPhase2"
	desktop_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(desktop_panel)

	# Bootable Maker Desktop Icon
	var bm_btn = Button.new()
	bm_btn.name = "BootableMakerIcon"
	bm_btn.offset_left = 30
	bm_btn.offset_top = 30
	bm_btn.custom_minimum_size = Vector2(95, 100)

	var icon_vbox = VBoxContainer.new()
	icon_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	icon_vbox.alignment = BoxContainer.ALIGNMENT_CENTER

	var icon_tex = TextureRect.new()
	icon_tex.custom_minimum_size = Vector2(48, 48)
	icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	var bm_img = load("res://assets/installer_icon.png") as Texture2D
	if bm_img: icon_tex.texture = bm_img
	icon_vbox.add_child(icon_tex)

	var icon_lbl = Label.new()
	icon_lbl.text = "Bootable Maker"
	icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon_lbl.add_theme_font_size_override("font_size", 12)
	icon_vbox.add_child(icon_lbl)
	bm_btn.add_child(icon_vbox)

	var transparent_sb = StyleBoxEmpty.new()
	bm_btn.add_theme_stylebox_override("normal", transparent_sb)
	desktop_panel.add_child(bm_btn)

	var double_click_timer: float = 0.0
	bm_btn.pressed.connect(func():
		var now = Time.get_ticks_msec() / 1000.0
		if now - double_click_timer < 0.4:
			_open_bootable_maker_window(desktop_panel)
		double_click_timer = now
	)

func _open_bootable_maker_window(parent: Control) -> void:
	if parent.has_node("BootableMakerWindow"): return

	_bootable_maker_window = PanelContainer.new()
	_bootable_maker_window.name = "BootableMakerWindow"
	_bootable_maker_window.anchor_left = 0.5
	_bootable_maker_window.anchor_right = 0.5
	_bootable_maker_window.anchor_top = 0.5
	_bootable_maker_window.anchor_bottom = 0.5
	_bootable_maker_window.offset_left = -220
	_bootable_maker_window.offset_right = 220
	_bootable_maker_window.offset_top = -240
	_bootable_maker_window.offset_bottom = 240

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.14, 0.16, 0.22, 0.98)
	ws.border_width_left = 2
	ws.border_width_right = 2
	ws.border_width_top = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.55, 0.9, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_bootable_maker_window.add_theme_stylebox_override("panel", ws)
	parent.add_child(_bootable_maker_window)

	var vbox = VBoxContainer.new()
	_bootable_maker_window.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var t_sb = StyleBoxFlat.new()
	t_sb.bg_color = Color(0.1, 0.25, 0.5)
	title_bar.add_theme_stylebox_override("panel", t_sb)
	vbox.add_child(title_bar)

	var t_hbox = HBoxContainer.new()
	title_bar.add_child(t_hbox)
	var t_lbl = Label.new()
	t_lbl.text = " Rufus-style Bootable Maker v3.20"
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_hbox.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.pressed.connect(func(): _bootable_maker_window.queue_free())
	t_hbox.add_child(close_btn)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	vbox.add_child(margin)

	var fields_vbox = VBoxContainer.new()
	fields_vbox.add_theme_constant_override("separation", 10)
	margin.add_child(fields_vbox)

	# Device
	fields_vbox.add_child(_create_field_label("Device"))
	var dev_edit = LineEdit.new()
	dev_edit.text = "USB Drive (E:) 16GB"
	dev_edit.editable = false
	fields_vbox.add_child(dev_edit)

	# Boot Selection & Select Button
	fields_vbox.add_child(_create_field_label("Boot Selection"))
	var boot_hbox = HBoxContainer.new()
	fields_vbox.add_child(boot_hbox)

	var boot_edit = LineEdit.new()
	boot_edit.name = "BootSelectionEdit"
	boot_edit.text = _iso_selected_name if not _iso_selected_name.is_empty() else "Select ISO Image"
	boot_edit.editable = false
	boot_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boot_hbox.add_child(boot_edit)

	var select_btn = Button.new()
	select_btn.text = " SELECT "
	select_btn.pressed.connect(func(): _open_iso_selection_modal())
	boot_hbox.add_child(select_btn)

	# Partition Scheme
	fields_vbox.add_child(_create_field_label("Partition Scheme"))
	var part_edit = LineEdit.new()
	part_edit.text = "MBR"
	part_edit.editable = false
	fields_vbox.add_child(part_edit)

	# Target System
	fields_vbox.add_child(_create_field_label("Target System"))
	var target_edit = LineEdit.new()
	target_edit.text = "BIOS or UEFI-CSM"
	target_edit.editable = false
	fields_vbox.add_child(target_edit)

	# File System
	fields_vbox.add_child(_create_field_label("File System"))
	var fs_edit = LineEdit.new()
	fs_edit.text = "NTFS"
	fs_edit.editable = false
	fields_vbox.add_child(fs_edit)

	fields_vbox.add_child(HSeparator.new())

	# START Button
	var start_btn = Button.new()
	start_btn.text = "START"
	start_btn.custom_minimum_size = Vector2(0, 36)
	var sb_start = StyleBoxFlat.new()
	sb_start.bg_color = Color(0.15, 0.5, 0.25)
	sb_start.corner_radius_top_left = 6
	sb_start.corner_radius_top_right = 6
	sb_start.corner_radius_bottom_left = 6
	sb_start.corner_radius_bottom_right = 6
	start_btn.add_theme_stylebox_override("normal", sb_start)
	fields_vbox.add_child(start_btn)

	start_btn.pressed.connect(func():
		if _iso_selected_name.is_empty():
			var status_lbl = _bootable_maker_window.find_child("StatusLabel", true, false) as Label
			if status_lbl: status_lbl.text = "Please select WaysOS_Installer.iso first!"
			return
		_open_warning_popup()
	)

func _create_field_label(text: String) -> Label:
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.95))
	return lbl

# Step 3: ISO Selection Modal
func _open_iso_selection_modal() -> void:
	if _iso_browser_window and is_instance_valid(_iso_browser_window): return

	_iso_browser_window = PanelContainer.new()
	_iso_browser_window.name = "ISOBrowserWindow"
	_iso_browser_window.anchor_left = 0.5
	_iso_browser_window.anchor_right = 0.5
	_iso_browser_window.anchor_top = 0.5
	_iso_browser_window.anchor_bottom = 0.5
	_iso_browser_window.offset_left = -200
	_iso_browser_window.offset_right = 200
	_iso_browser_window.offset_top = -140
	_iso_browser_window.offset_bottom = 140

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.4, 0.6, 0.9, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_iso_browser_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_iso_browser_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_iso_browser_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "File Browser — Open ISO Image"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(title)

	var item_list = ItemList.new()
	item_list.custom_minimum_size.y = 120
	item_list.add_item("WaysOS_Installer.iso")
	vbox.add_child(item_list)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_hbox)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.pressed.connect(func(): _iso_browser_window.queue_free())
	btn_hbox.add_child(cancel_btn)

	var open_btn = Button.new()
	open_btn.text = "Open"
	btn_hbox.add_child(open_btn)

	open_btn.pressed.connect(func():
		_iso_selected_name = "WaysOS_Installer.iso"
		if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
			var boot_edit = _bootable_maker_window.find_child("BootSelectionEdit", true, false) as LineEdit
			if boot_edit: boot_edit.text = _iso_selected_name
		_iso_browser_window.queue_free()
	)

# Step 4: Formatting Warning Pop-up
func _open_warning_popup() -> void:
	if _warning_dialog_window and is_instance_valid(_warning_dialog_window): return

	_warning_dialog_window = PanelContainer.new()
	_warning_dialog_window.name = "WarningDialogWindow"
	_warning_dialog_window.anchor_left = 0.5
	_warning_dialog_window.anchor_right = 0.5
	_warning_dialog_window.anchor_top = 0.5
	_warning_dialog_window.anchor_bottom = 0.5
	_warning_dialog_window.offset_left = -220
	_warning_dialog_window.offset_right = 220
	_warning_dialog_window.offset_top = -90
	_warning_dialog_window.offset_bottom = 90

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.2, 0.08, 0.08, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.9, 0.3, 0.3, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_warning_dialog_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_warning_dialog_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_warning_dialog_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var warn_lbl = Label.new()
	warn_lbl.text = "⚠️ WARNING: ALL DATA ON DRIVE (E:) WILL BE ERASED!\nDo you want to continue?"
	warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_lbl.add_theme_font_size_override("font_size", 13)
	warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.85))
	warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(warn_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 20)
	vbox.add_child(btn_hbox)

	var ok_btn = Button.new()
	ok_btn.text = "  OK  "
	btn_hbox.add_child(ok_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = " Cancel "
	cancel_btn.pressed.connect(func(): _warning_dialog_window.queue_free())
	btn_hbox.add_child(cancel_btn)

	ok_btn.pressed.connect(func():
		_warning_dialog_window.queue_free()
		_start_flashing_progress_flow()
	)

# Step 5: Flashing Progress & Completion
func _start_flashing_progress_flow() -> void:
	if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
		_bootable_maker_window.queue_free()

	_flashing_window = PanelContainer.new()
	_flashing_window.name = "FlashingWindow"
	_flashing_window.anchor_left = 0.5
	_flashing_window.anchor_right = 0.5
	_flashing_window.anchor_top = 0.5
	_flashing_window.anchor_bottom = 0.5
	_flashing_window.offset_left = -220
	_flashing_window.offset_right = 220
	_flashing_window.offset_top = -80
	_flashing_window.offset_bottom = 80

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.1, 0.14, 0.22, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.6, 0.9, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_flashing_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_flashing_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_flashing_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var status_msg = Label.new()
	status_msg.text = "Creating NTFS File System..."
	status_msg.add_theme_font_size_override("font_size", 12)
	status_msg.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	vbox.add_child(status_msg)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size.y = 20
	pbar.max_value = 100.0
	pbar.value = 0.0
	vbox.add_child(pbar)

	var pct_lbl = Label.new()
	pct_lbl.text = "0%"
	pct_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pct_lbl.add_theme_font_size_override("font_size", 11)
	vbox.add_child(pct_lbl)

	# Animate Progress 0% -> 100%
	var tween = create_tween()
	tween.tween_property(pbar, "value", 33.0, 1.2)
	tween.tween_callback(func():
		status_msg.text = "Copying WaysOS ISO Files..."
		pct_lbl.text = "33%"
	)
	tween.tween_property(pbar, "value", 75.0, 1.5)
	tween.tween_callback(func():
		status_msg.text = "Writing Boot Sector Code..."
		pct_lbl.text = "75%"
	)
	tween.tween_property(pbar, "value", 100.0, 1.2)
	tween.tween_callback(func():
		status_msg.text = "Status: READY!"
		pct_lbl.text = "100%"
		
		# Green completed bar style
		var green_fill = StyleBoxFlat.new()
		green_fill.bg_color = Color(0.2, 0.85, 0.35)
		pbar.add_theme_stylebox_override("fill", green_fill)
		
		get_tree().create_timer(1.0).timeout.connect(func():
			_show_quest_1_2_completion_popup()
		)
	)

func _show_quest_1_2_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window): return

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -220
	_quest_completed_window.offset_right = 220
	_quest_completed_window.offset_top = -100
	_quest_completed_window.offset_bottom = 100

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.06, 0.16, 0.1, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.corner_radius_top_left = 12
	ws.corner_radius_top_right = 12
	ws.corner_radius_bottom_left = 12
	ws.corner_radius_bottom_right = 12
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	_quest_completed_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_quest_completed_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_quest_completed_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "🎉 QUEST 1.2 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(title)

	var desc = Label.new()
	desc.text = "Portable Bootable USB Device Created Successfully!"
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 13)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = "Finish & Return"
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(finish_btn)

	Global.update_quest_progress(12, 100.0)

	finish_btn.pressed.connect(func():
		if _monitor_overlay: _monitor_overlay.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)
