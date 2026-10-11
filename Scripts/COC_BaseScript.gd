# Scripts/COC_BaseScript.gd
# Dedicated script file for scenes/COC_1/COC_Base.tscn
class_name COC_BaseScript
extends "res://Scripts/pcAssemblyScript.gd"

# Quest Active Mode
var is_coc1_1: bool = false
var is_coc1_2: bool = false

# --- Task Tracker UI References ---
var _task_tracker_panel: PanelContainer = null
var _task_tracker_vbox: VBoxContainer = null
var _task_step_labels: Array[Label] = []

# --- COC 1.1 State Variables ---
# 0: Disconnect Power Cable & VGA Cable
# 1: Sit on [Assembly Chair] at workstation
# 2: Disassemble PC Components (remove all 9 parts)
# 3: Reassemble PC Components (install all 9 parts)
# 4: Reconnect Power Cable & VGA Cable
# 5: Completed
var _coc1_1_phase: int = 0
var _coc1_1_total_parts: int = 9
var _disassembled_count: int = 0

# COC 1.1 Cable Tracking Flags
var _coc1_1_clips_disconnected: bool = false
var _coc1_1_power_unplugged: bool = false
var _coc1_1_vga_disconnected: bool = false
var _coc1_1_power_reconnected: bool = false
var _coc1_1_vga_reconnected: bool = false
var _coc1_1_targeted_cable_type: String = ""
var _active_clipping_transforms: Array[Projection] = []
var _active_clipping_extents: Array[Vector3] = []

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

# Targeted part raycast candidate in disassembly & reassembly mode
var _targeted_disassembly_part: String = ""
var _targeted_assembly_part: String = ""

# --- COC 1.2 State Variables ---
var _coc1_2_step: int = 0 # 0: Insert USB, 1: Turn ON UPS_Main, 2: Turn ON Power_Button, 3: PC Powered On (Interact Monitor)
var _coc1_2_usb_flashing_tween: Tween = null
var _coc1_2_usb_material: StandardMaterial3D = null

# Monitor Phase 2 UI elements
var _monitor_overlay: CanvasLayer = null
var _bootable_maker_window: PanelContainer = null
var _iso_browser_window: PanelContainer = null
var _warning_dialog_window: PanelContainer = null
var _flashing_window: PanelContainer = null
var _quest_completed_window: PanelContainer = null
var _uac_dialog_window: PanelContainer = null
var _iso_selected_name: String = ""
var _has_opened_this_pc_first: bool = false
var _usb_is_bootable: bool = false
var _selected_partition_scheme: String = "MBR"
var _selected_target_system: String = "BIOS (or UEFI-CSM)"
var _selected_file_system: String = "NTFS"
var _selected_device_name: String = "USB Drive (E:) [16 GB]"
var _main_pc_has_booted: bool = false
var _usb_is_corrupted: bool = false
var _usb_verification_completed: bool = false
var _is_flashing_in_progress: bool = false
var _flashing_progress_pct: float = 0.0
var _flashing_tween: Tween = null
var _cancel_confirm_window: PanelContainer = null
var _error_dialog_window: PanelContainer = null

# COC 1.3 State Variables (Saved vs Draft)
var is_coc1_3: bool = false
var _coc1_3_step: int = 0
var _coc1_3_usb_flashing_tween: Tween = null
var _coc1_3_usb_material: StandardMaterial3D = null
var _is_post_listening: bool = false
var _post_timer: float = 0.0
var _coc1_3_awaiting_reboot: bool = false
var _bios_overlay: Control = null
var _bios_active_tab: int = 0
var _bios_selected_index: int = 0

# Saved BIOS Settings (Persisted on F10 Save & Exit -> Yes)
var _saved_bios_boot_mode: String = "UEFI"
var _saved_bios_boot_1st: String = "Hard Drive: SSD 120GB"
var _saved_bios_boot_2nd: String = "USB: WaysOS_BOOT (16GB)"
var _saved_bios_boot_3rd: String = "CD/DVD-ROM Drive"
var _saved_bios_secure_boot: String = "Enabled"

# Working Draft BIOS Settings (Uncommitted while inside BIOS)
var _bios_boot_mode: String = "UEFI"
var _bios_boot_1st: String = "Hard Drive: SSD 120GB"
var _bios_boot_2nd: String = "USB: WaysOS_BOOT (16GB)"
var _bios_boot_3rd: String = "CD/DVD-ROM Drive"
var _bios_secure_boot: String = "Enabled"
var _bios_dialog_open: bool = false
var _bios_save_confirm_dialog: PanelContainer = null
var _bios_picker_window: PanelContainer = null

# COC 1.4 State Variables
var is_coc1_4: bool = false
var _coc1_4_step: int = 0
var _coc1_4_wizard_window: Control = null
var _coc1_4_selected_edition: String = ""
var _coc1_4_license_accepted: bool = false
var _coc1_4_partition_state: int = 0 # 0: Unallocated 240GB, 1: Partitioned (Reserved 500MB + Primary 239.5GB)
var _coc1_4_selected_partition: int = -1
var _coc1_4_oobe_username: String = ""
var _coc1_4_oobe_password: String = ""
var _coc1_4_is_installing: bool = false
var _coc1_4_install_tween: Tween = null
var _coc1_4_welcome_enter_cb: Callable = Callable()

# --- COC 1.5 State Variables ---
var is_coc1_5: bool = false
var _coc1_5_task1_drivers_opened: bool = false
var _coc1_5_task2_gpu_installed: bool = false
var _coc1_5_task3_lan_installed: bool = false
var _coc1_5_task4_office_installed: bool = false
var _coc1_5_task5_archive_installed: bool = false
var _coc1_5_task6_device_manager_verified: bool = false
var _coc1_5_device_manager_opened: bool = false
var _coc1_5_quest_finished: bool = false

var _coc1_5_office_word: bool = true
var _coc1_5_office_excel: bool = true
var _coc1_5_office_ppt: bool = true
var is_coc2_1: bool = false
var _coc2_1_rj45_cooldown: float = 0.0
var _coc2_1_chair_flashing_tween: Tween = null
var _coc2_1_chair_material: StandardMaterial3D = null
var _is_near_coc2_1_chair: bool = false
var is_coc2_2: bool = false
var is_coc2_3: bool = false
var is_coc2_4: bool = false
var is_coc3_1: bool = false
var _is_coc3_1_completed: bool = false
var _coc3_1_tasks_status: Array[bool] = [false, false, false, false, false, false, false, false]
var _coc3_1_pc1_ipconfig_done: bool = false
var _coc3_1_pc1_ping_done: bool = false
var _coc3_1_ncpa_opened: bool = false
var _coc3_1_ip: String = ""
var _coc3_1_subnet: String = ""
var _coc3_1_gateway: String = ""
var _coc3_1_dns: String = ""
var _coc3_1_pc1_material: StandardMaterial3D = null
var _coc3_1_pc1_flashing_tween: Tween = null
var _coc3_1_switch_material: StandardMaterial3D = null
var _coc3_1_switch_flashing_tween: Tween = null
var _coc3_1_ups1_material: StandardMaterial3D = null
var _coc3_1_ups1_flashing_tween: Tween = null
var is_coc3_2: bool = false
var _is_coc3_2_completed: bool = false
var _coc3_2_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc3_2_logged_in_as_admin: bool = false
var is_coc3_3: bool = false
var _is_coc3_3_completed: bool = false
var _coc3_3_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc3_3_opened_from_tools: bool = false
var is_coc3_4: bool = false
var _coc3_4_tasks_status: Array[bool] = [false, false, false, false, false]
var is_coc3_5: bool = false
var _coc3_5_tasks_status: Array[bool] = [false, false, false, false, false]
var is_coc4_1: bool = false
var _coc4_1_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc4_1_c_protection_on: bool = false
var _coc4_1_sysdm_tab_index: int = 0 # 0: Computer Name, 1: System Protection
var _coc4_1_regedit_selected_node: String = ""
var is_coc4_2: bool = false
var _coc4_2_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc4_2_selected_destination: String = ""
var is_coc4_3: bool = false
var _coc4_3_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc4_3_remediation_action: String = "Quarantine" # Quarantine or Remove
var is_coc4_4: bool = false
var _coc4_4_tasks_status: Array[bool] = [false, false, false, false, false]
var is_coc4_5: bool = false
var _coc4_5_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc4_5_router_power_cycling: bool = false
var _coc4_5_router_power_cycle_timer: float = 0.0
var _coc4_5_ping_gateway_done: bool = false
var _coc4_5_ping_dns_done: bool = false
var _hovered_coc4_5_pc_socket: bool = false
var _hovered_coc4_5_router_socket: bool = false
var _hovered_coc4_5_router_power: bool = false
var _coc4_5_pc_side_connected: bool = false
var _coc4_5_amber_flicker_timer: float = 0.0
var _coc4_5_amber_led_state: bool = false

# COC 4.6 — System Recovery & Disaster Restore Variables
var is_coc4_6: bool = false
var _coc4_6_tasks_status: Array[bool] = [false, false, false, false, false]
var _coc4_6_usb_picked_up: bool = false
var _coc4_6_usb_inserted: bool = false
var _coc4_6_pc_powered_on: bool = false
var _coc4_6_monitor_opened: bool = false
var _coc4_6_restore_point_selected: bool = false
var _coc4_6_rebooting: bool = false
var _hovered_coc4_6_usb_desk: bool = false
var _hovered_coc4_6_usb_pc: bool = false
var _hovered_coc4_6_ups_power: bool = false
var _hovered_coc4_6_power_btn: bool = false
var _hovered_coc4_6_monitor: bool = false
var _coc4_6_held_usb_mesh: Node3D = null

# 5S Cleaning System Variables (COC 4.4 Task 3)
var _active_cleaning_tool: String = "" # "Air_Sprayer", "Brush2", "Cleaning_Spray", "Microfiber_Cloth"
var _cleaning_hotbar_slot: String = "" # Stores side panel or active tool
var _viewmodel_node: Node3D = null
var _viewmodel_mesh: MeshInstance3D = null
var _cleaning_particles: GPUParticles3D = null
var _hovered_cleaning_tool: String = ""
var _cleaning_anim_timer: float = 0.0
var _is_aiming_at_dirt_target: bool = false

# Roblox-Style Multi-Slot Hotbar HUD State (COC 4.4)
var _coc4_4_selected_hotbar_slot: int = 0
var _collected_tools: Array[String] = [] # e.g. ["Side Panel", "Air_Sprayer"]

var _side_panel_removed: bool = false
var _hovered_side_panel: bool = false
var _hovered_case_for_reinstall: bool = false
var _coc4_4_power_reconnected: bool = false

# Dirt Layer Clean Progress Trackers (0.0 to 100.0)
var _clean_progress_internal_loose: float = 0.0
var _clean_progress_internal_stubborn: float = 0.0
var _clean_progress_external_wet: float = 0.0
var _clean_progress_external_wipe: float = 0.0
var _coc4_4_cleaning_completed: bool = false
var _dirt_loose_node: MeshInstance3D = null
var _dirt_stubborn_node: MeshInstance3D = null
var _dirt_external_node: MeshInstance3D = null
var _hovered_dirt_area_name: String = ""
var _dirt_raycast_hit_pos: Vector3 = Vector3.ZERO
var _dust_particles_instance: Node3D = null
# Direct Node Reference Caches for COC 4.4 Task 3 Dirt Area3D Children
var _air_sprayer_dirt_nodes: Array[Area3D] = []
var _brush_dirt_nodes: Array[Area3D] = []
var _cleaning_spray_dirt_nodes: Array[Area3D] = []
var _all_dirt_area_nodes: Array[Area3D] = []
var _dirt_node_progress: Dictionary = {
	"PSU_Side1_Dirt": 0.0,
	"PSU_Side2_Dirt": 0.0,
	"HHD_Dirt": 0.0,
	"PCFLOOR_CASE_Dirt": 0.0,
	"Inner_Case_Dirt": 0.0,
	"MOTHERBOARD_Dirt": 0.0,
	"CPU_Dirt": 0.0,
	"Side_Case_Dirt": 0.0
}

# Power Cable Test Variables
var is_looking_at_power_cable: bool = false
var _power_cable_interacted: bool = false

func _ready() -> void:
	# Determine active quest
	if Global.active_simulator_quest == 11:
		is_coc1_1 = true
	elif Global.active_simulator_quest == 13:
		is_coc1_3 = true
	elif Global.active_simulator_quest == 14:
		is_coc1_4 = true
	elif Global.active_simulator_quest == 15:
		is_coc1_5 = true
	elif Global.active_simulator_quest == 21:
		is_coc2_1 = true
	elif Global.active_simulator_quest == 22:
		is_coc2_2 = true
	elif Global.active_simulator_quest == 23:
		is_coc2_3 = true
	elif Global.active_simulator_quest == 24:
		is_coc2_4 = true
	elif Global.active_simulator_quest == 31:
		is_coc3_1 = true
	elif Global.active_simulator_quest == 32:
		is_coc3_2 = true
	elif Global.active_simulator_quest == 33:
		is_coc3_3 = true
	elif Global.active_simulator_quest == 34:
		is_coc3_4 = true
	elif Global.active_simulator_quest == 35:
		is_coc3_5 = true
	elif Global.active_simulator_quest == 41:
		is_coc4_1 = true
	elif Global.active_simulator_quest == 42:
		is_coc4_2 = true
	elif Global.active_simulator_quest == 43:
		is_coc4_3 = true
	elif Global.active_simulator_quest == 44:
		is_coc4_4 = true
	elif Global.active_simulator_quest == 45:
		is_coc4_5 = true
	elif Global.active_simulator_quest == 46:
		is_coc4_6 = true
	elif Global.active_simulator_quest == 12:
		is_coc1_2 = true

	# Always pre-register all 9 parts as installed for COC_Base.tscn by default!
	# This guarantees COC_Base.tscn starts fully assembled regardless of where or how it is opened.
	_pre_register_all_parts()

	super._ready()

	# Strictly isolate Dirt_PC_Case to COC 4.4 only! (Hide & disable for all other quests)
	_configure_dirt_pc_case_isolation()

	_setup_power_cable_colliders()

	# Remove Inventory UI elements from COC_Base
	_remove_inventory_ui()

	var ui_node = get_node_or_null("UI")
	if is_coc1_1:
		_setup_coc1_1_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc1_3:
		_setup_coc1_3_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc1_4:
		_setup_coc1_4_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
		get_tree().create_timer(0.1).timeout.connect(func():
			_launch_phase2_monitor_ui()
		)
	elif is_coc1_5:
		_setup_coc1_5_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
		get_tree().create_timer(0.1).timeout.connect(func():
			_launch_coc1_5_monitor_ui()
		)
	elif is_coc2_1:
		_setup_coc2_1_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc2_2:
		_setup_coc2_2_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc2_3:
		_setup_coc2_3_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc2_4:
		_setup_coc2_4_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc3_1:
		_setup_coc3_1_environment()
	elif is_coc3_2:
		_setup_coc3_2_environment()
	elif is_coc3_3:
		_setup_coc3_3_environment()
	elif is_coc3_4:
		_setup_coc3_4_environment()
	elif is_coc3_5:
		_setup_coc3_5_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_1:
		_setup_coc4_1_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_2:
		_setup_coc4_2_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_3:
		_setup_coc4_3_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_4:
		_setup_coc4_4_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_5:
		_setup_coc4_5_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc4_6:
		_setup_coc4_6_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)
	elif is_coc1_2:
		_setup_coc1_2_environment()
		if ui_node: _setup_task_checklist_ui(ui_node)

func _remove_inventory_ui() -> void:
	var ui_node = get_node_or_null("UI")
	if ui_node:
		var inv_btn = ui_node.get_node_or_null("InventoryButton")
		if not inv_btn: inv_btn = ui_node.get_node_or_null("InventoryBtn")
		if inv_btn:
			inv_btn.visible = false
			inv_btn.queue_free()
		var inv_modal = ui_node.get_node_or_null("ServerInventoryModal")
		if inv_modal:
			inv_modal.visible = false
			inv_modal.queue_free()
	inventory_button = null

func toggle_server_inventory() -> void:
	# Inventory is completely disabled/removed in COC_Base
	return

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

	# Ethernet & USB visuals hidden and non-interactable at start of COC 1.1
	for node_name in ["RJ45_TO_PC_Main", "USB_Desk", "USB_PC"]:
		var n = get_node_or_null("AssemblyArea/" + node_name)
		if not n: n = find_child(node_name, true, false)
		if n:
			n.visible = false
			_disable_hierarchy_recursive(n)

	# Disable UPS_Main collisions in COC 1.1 so it cannot be interacted with or raycast-hit
	var ups_main = get_node_or_null("UPS_Main")
	if not ups_main: ups_main = find_child("UPS_Main", true, false)
	if ups_main:
		_disable_collisions_recursive(ups_main)

	# Disable Main PC Power button collision in COC 1.1
	var pc_pwr = get_node_or_null("AssemblyArea/Power_Button_Main_PC")
	if not pc_pwr: pc_pwr = find_child("Power_Button_Main_PC", true, false)
	if pc_pwr:
		_disable_collisions_recursive(pc_pwr)

	# Set status prompt to unplug power cable first
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "Unplug Power Cable first before servicing PC!"
		status_label.modulate = Color(1.0, 0.85, 0.2)

	# Initialize Task Progress tracker under Pause button for COC 1.1
	_create_task_tracker_ui_coc1_1()
	_update_task_tracker_coc1_1()

func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionShape3D or node is CollisionPolygon3D:
		node.disabled = true
	if node is Area3D:
		node.monitoring = false
		node.monitorable = false
	for child in node.get_children():
		_disable_collisions_recursive(child)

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

	# Initialize Task Progress tracker under Pause button for COC 1.2
	_create_task_tracker_ui_coc1_2()
	_update_task_tracker_coc1_2()

	# Start flashing USB on desk in white
	_start_coc1_2_usb_flashing()

func _set_usb_material_overlay(node: Node, mat: Material) -> void:
	if not node:
		return
	if node is MeshInstance3D:
		var mesh_inst = node as MeshInstance3D
		mesh_inst.material_override = null
		mesh_inst.material_overlay = mat
	for child in node.get_children():
		_set_usb_material_overlay(child, mat)

func _start_coc1_2_usb_flashing() -> void:
	if not is_coc1_2:
		return
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk:
		usb_desk = find_child("USB_Desk", true, false)
	if not usb_desk:
		call_deferred("_start_coc1_2_usb_flashing")
		return

	_stop_coc1_2_usb_flashing()

	# Translucent additive overlay so original model colors/textures remain visible
	_coc1_2_usb_material = StandardMaterial3D.new()
	_coc1_2_usb_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc1_2_usb_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc1_2_usb_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc1_2_usb_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc1_2_usb_material.albedo_color = Color(1.0, 1.0, 1.0, 0.05)

	_set_usb_material_overlay(usb_desk, _coc1_2_usb_material)

	# Gentle soft light to hint player without washing out the desk
	var usb_light = OmniLight3D.new()
	usb_light.name = "Coc1_2_UsbLight"
	usb_light.light_color = Color(1.0, 1.0, 1.0)
	usb_light.light_energy = 0.08
	usb_light.omni_range = 0.5
	usb_light.position = Vector3(0, 0.05, 0)
	usb_desk.add_child(usb_light)

	_coc1_2_usb_flashing_tween = create_tween().set_loops()
	_coc1_2_usb_flashing_tween.tween_property(_coc1_2_usb_material, "albedo_color", Color(1.0, 1.0, 1.0, 0.35), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc1_2_usb_flashing_tween.parallel().tween_property(usb_light, "light_energy", 0.35, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc1_2_usb_flashing_tween.tween_property(_coc1_2_usb_material, "albedo_color", Color(1.0, 1.0, 1.0, 0.03), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc1_2_usb_flashing_tween.parallel().tween_property(usb_light, "light_energy", 0.05, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc1_2_usb_flashing() -> void:
	if _coc1_2_usb_flashing_tween and _coc1_2_usb_flashing_tween.is_valid():
		_coc1_2_usb_flashing_tween.kill()
		_coc1_2_usb_flashing_tween = null
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk:
		usb_desk = find_child("USB_Desk", true, false)
	if usb_desk:
		var light = usb_desk.get_node_or_null("Coc1_2_UsbLight")
		if light:
			light.queue_free()
		_set_usb_material_overlay(usb_desk, null)
	_coc1_2_usb_material = null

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

func _setup_coc4_4_environment() -> void:
	_set_ethernet_visuals_visible()

	# 1. Restore PC Case & Power Supply visibility
	var elem_est = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos")
	if not elem_est: elem_est = find_child("ElementosEstaticos", true, false)
	if elem_est:
		if "visible" in elem_est: elem_est.visible = true
		elem_est.material_override = null

	# 2. Set UPS Cable Meshes visible = true for initial COC 4.4 state
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		for c_name in ["PLUG1_UPS_Main_Cable_Mesh", "PLUG2_UPS_Main_Cable_Mesh"]:
			var c_node = server_cables.get_node_or_null(c_name)
			if c_node and "visible" in c_node:
				c_node.visible = true
		for c_name in ["Cable_Start_To_UPS_Main_Mesh", "RJ45_TO_PC_Main_Cable_Mesh"]:
			var c_node = server_cables.get_node_or_null(c_name)
			if c_node and "visible" in c_node:
				c_node.visible = false

	var rj45_pc_main = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not rj45_pc_main: rj45_pc_main = get_node_or_null("Router/RJ45_TO_PC_Main")
	if rj45_pc_main and "visible" in rj45_pc_main:
		rj45_pc_main.visible = false

	# 3. Enable Remove_Plug_Cable, Side_Panel & PowerCable_Plug_Area triggers
	var side_panel_area = get_node_or_null("AssemblyArea/Side_Panel")
	if not side_panel_area: side_panel_area = find_child("Side_Panel", true, false)
	if side_panel_area:
		side_panel_area.visible = true
		if "monitoring" in side_panel_area: side_panel_area.monitoring = true
		if "monitorable" in side_panel_area: side_panel_area.monitorable = true
		if "collision_layer" in side_panel_area: side_panel_area.collision_layer = 1
		if "collision_mask" in side_panel_area: side_panel_area.collision_mask = 1
		_ensure_area_colliders_recursive(side_panel_area)

	var remove_cable_area = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
	if not remove_cable_area: remove_cable_area = find_child("Remove_Plug_Cable", true, false)
	if remove_cable_area:
		remove_cable_area.visible = true
		if "monitoring" in remove_cable_area: remove_cable_area.monitoring = true
		if "monitorable" in remove_cable_area: remove_cable_area.monitorable = true
		if "collision_layer" in remove_cable_area: remove_cable_area.collision_layer = 1
		if "collision_mask" in remove_cable_area: remove_cable_area.collision_mask = 1
		_ensure_area_colliders_recursive(remove_cable_area)
		for c in remove_cable_area.get_children():
			if c is CollisionShape3D or c is CollisionPolygon3D:
				c.disabled = false

	var power_cable_area = get_node_or_null("AssemblyArea/PowerCable_Plug_Area")
	if power_cable_area:
		power_cable_area.visible = true
		for c in power_cable_area.get_children():
			if "visible" in c and c.name != "CoverMesh":
				c.visible = true
			if c is CollisionShape3D or c is CollisionPolygon3D:
				c.disabled = false
			if c is Area3D:
				c.monitoring = true
				c.monitorable = true
		power_cable_area.monitoring = true
		power_cable_area.monitorable = true

	# 4. Ensure all 5S cleaning tools on desk are visible and interactable in COC 4.4
	var tool_names_list = ["Air_Sprayer", "Brush2", "Brush", "Cleaning_Spray", "Microfiber_Cloth"]
	for t_name in tool_names_list:
		var t_node = find_child(t_name, true, false)
		if t_node:
			if "visible" in t_node: t_node.visible = true
			for c in t_node.get_children():
				if "visible" in c: c.visible = true
				if c is CollisionShape3D or c is CollisionPolygon3D: c.disabled = false
				if c is Area3D:
					c.monitoring = true
					c.monitorable = true

	# 5. Configure scene Dirt_PC_Case Area3D nodes for COC 4.4 Task 3
	_setup_dirt_pc_case_meshes_and_materials()

	_power_cable_interacted = false
	_coc4_4_tasks_status = [false, false, false, false, false]
	_collected_tools = ["Side Panel"]
	_coc4_4_selected_hotbar_slot = 0
	_update_cleaning_hotbar_ui()

func _set_coc4_5_led_visible(path_str: String, vis: bool) -> void:
	var n = get_node_or_null(path_str)
	if not n:
		var node_name = path_str.get_slice("/", path_str.get_slice_count("/") - 1)
		n = find_child(node_name, true, false)
	if not n:
		return

	if "visible" in n:
		n.visible = vis

	# Material / Emission / Light Override for 3D Viewport Rendering & Glow
	var nodes_to_process: Array[Node] = [n]
	for child in n.get_children():
		nodes_to_process.append(child)

	for node in nodes_to_process:
		if node is MeshInstance3D:
			var mesh_inst = node as MeshInstance3D
			var mat = mesh_inst.material_override as StandardMaterial3D
			if not mat:
				mat = StandardMaterial3D.new()
				mesh_inst.material_override = mat

			var lower_name = (path_str + "_" + node.name).to_lower()
			var led_color = Color(0.0, 1.0, 0.3)
			if "red" in lower_name:
				led_color = Color(1.0, 0.05, 0.05)
			elif "amber" in lower_name or "yellow" in lower_name:
				led_color = Color(1.0, 0.65, 0.0)

			mat.albedo_color = led_color if vis else Color(0.1, 0.1, 0.1)
			mat.emission_enabled = vis
			mat.emission = led_color
			mat.emission_energy_multiplier = 3.0 if vis else 0.0

		elif node is Light3D:
			var l3d = node as Light3D
			l3d.visible = vis
			if vis:
				var lower_name = (path_str + "_" + node.name).to_lower()
				if "red" in lower_name:
					l3d.light_color = Color(1.0, 0.05, 0.05)
				elif "amber" in lower_name:
					l3d.light_color = Color(1.0, 0.65, 0.0)
				else:
					l3d.light_color = Color(0.0, 1.0, 0.3)
				l3d.light_energy = 3.0

func _get_interact_power_router_node() -> Node:
	var n = get_node_or_null("Interact_Power_Router/Power_Cycle_Router")
	if not n: n = get_node_or_null("AssemblyArea/Interact_Power_Router/Power_Cycle_Router")
	if not n: n = find_child("Power_Cycle_Router", true, false)
	if not n: n = get_node_or_null("Interact_Power_Router")
	return n

func _ensure_power_cycle_router_collider() -> void:
	var router_pwr = _get_interact_power_router_node()
	if not router_pwr: return

	var area: Area3D = null
	if router_pwr is Area3D:
		area = router_pwr as Area3D
	elif router_pwr.has_node("Area3D"):
		area = router_pwr.get_node("Area3D") as Area3D

	if area:
		area.monitoring = true
		area.monitorable = true
		area.collision_layer = 0xFFFFFFFF
		area.collision_mask = 0xFFFFFFFF

func _set_power_cycle_router_active(active: bool) -> void:
	var parent_node = get_node_or_null("Interact_Power_Router")
	if not parent_node: parent_node = get_node_or_null("AssemblyArea/Interact_Power_Router")
	if not parent_node: parent_node = find_child("Interact_Power_Router", true, false)
	if parent_node:
		if "visible" in parent_node: parent_node.visible = active
		for c in parent_node.get_children():
			if "visible" in c: c.visible = active

	var router_pwr = _get_interact_power_router_node()
	if not router_pwr: return

	if "visible" in router_pwr: router_pwr.visible = active
	for c in router_pwr.get_children():
		if "visible" in c: c.visible = active
		if c is CollisionShape3D or c is CollisionPolygon3D: c.disabled = not active

	if router_pwr is Area3D:
		var area = router_pwr as Area3D
		area.monitoring = active
		area.monitorable = active
		if active:
			area.collision_layer = 0xFFFFFFFF
			area.collision_mask = 0xFFFFFFFF
		else:
			area.collision_layer = 0
			area.collision_mask = 0

func _is_player_facing_monitor_front() -> bool:
	if not player_camera:
		return false

	var mon_node = get_node_or_null("AssemblyArea/Monitor_Screen_Main_PC")
	if not mon_node: mon_node = get_node_or_null("AssemblyArea/Monitor_Main_PC")
	if not mon_node: mon_node = find_child("Monitor_Main_PC", true, false)
	if not mon_node:
		return false

	var cam_pos = player_camera.global_position
	var mon_pos = mon_node.global_position
	var dist = cam_pos.distance_to(mon_pos)
	if dist > 4.5:
		return false

	var cam_forward = -player_camera.global_transform.basis.z.normalized()
	var to_mon = (mon_pos - cam_pos).normalized()
	var aim_dot = cam_forward.dot(to_mon)
	if aim_dot < 0.70:
		return false

	# Position check: Ensure player is not behind the desk / PC case
	var mon_to_cam = (cam_pos - mon_pos).normalized()
	var desk_node = get_node_or_null("AssemblyArea")
	if desk_node:
		var rel_pos = (cam_pos - desk_node.global_position)
		if rel_pos.z < -1.2:
			return false

	# Vector check: Player camera must face towards the front of the monitor screen
	var mon_front = mon_node.global_transform.basis.z.normalized()
	var pos_dot = mon_front.dot(mon_to_cam)
	if mon_to_cam.z < 0.0 and pos_dot < -0.2:
		return false

	return true

func _setup_coc4_5_environment() -> void:
	# Initial Power State: UPS Main ON & PC Power Button ON
	ups_main_power_on = true
	Global.is_pc_power_on = true

	# Set UPS Main LEDs to Power ON state (Yellow OFF, Green ON)
	var ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS2")
	if not ups_yellow: ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS_Main")
	if not ups_yellow: ups_yellow = find_child("LIGHT_YELLOW_UPS_Main", true, false)

	var ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS2")
	if not ups_green: ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS_Main")
	if not ups_green: ups_green = find_child("LIGHT_GREEN_UPS_Main", true, false)

	if ups_yellow: ups_yellow.visible = false
	if ups_green: ups_green.visible = true

	# Enable PC Power visuals (Power button Green light, Mesh emission, Monitor Screen)
	_set_pc_power_visuals(true)
	if has_method("_set_light_indicator_color"):
		_set_light_indicator_color(Color.GREEN)

	# Initial Cable State: Disconnected & Socket Initially Hidden
	Global.is_rj45_crimped = true
	Global.rj45_cable_built = true
	Global.pc_ethernet_connected = false
	Global.is_network_wired = false
	_coc4_5_pc_side_connected = false

	# Hide PC Socket and Cable Mesh initially for Task 1
	var pc_sock = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not pc_sock: pc_sock = find_child("RJ45_TO_PC_Main_PC_Socket", true, false)
	if pc_sock: pc_sock.visible = false

	var rj45_cable = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not rj45_cable: rj45_cable = get_node_or_null("Router/RJ45_TO_PC_Main")
	if rj45_cable:
		rj45_cable.visible = false

	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var mesh_node = server_cables.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
		if mesh_node: mesh_node.visible = false

	# Initialize CableManager in CABLE_HELD state for player
	var cm = get_node_or_null("CableManager")
	if cm:
		cm.visible = true
		cm.process_mode = PROCESS_MODE_INHERIT
		cm.transition_to_state(1) # CableState.CABLE_HELD

	# Initialize Hotbar for Ethernet Cable
	_collected_tools = ["Ethernet Cable"]
	_coc4_4_selected_hotbar_slot = 1
	_active_cleaning_tool = "Ethernet Cable"

	# Nudge LED positions forward to avoid Z-fighting or occlusion by housing body mesh
	var led_paths = [
		"AssemblyArea/Router/RJ45_Light_Router/Red_Light",
		"AssemblyArea/Router/RJ45_Light_Router/Green_Light",
		"AssemblyArea/Router/RJ45_Light_Main_PC/Green_Light",
		"AssemblyArea/Router/RJ45_Light_Main_PC/Amber_Light"
	]
	for lp in led_paths:
		var led_node = get_node_or_null(lp)
		if not led_node:
			var bname = lp.get_slice("/", lp.get_slice_count("/") - 1)
			led_node = find_child(bname, true, false)
		if led_node and led_node is Node3D:
			var n3d = led_node as Node3D
			if not n3d.has_meta("original_pos_saved"):
				n3d.set_meta("original_pos_saved", true)
				n3d.position += n3d.transform.basis.z * 0.005

	# Initial PC LEDs: Green_Light = false, Amber_Light = false
	_coc4_5_amber_flicker_timer = 0.0
	_coc4_5_amber_led_state = false
	_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Green_Light", false)
	_set_coc4_5_led_visible("RJ45_Light_Main_PC/Green_Light", false)
	_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Amber_Light", false)
	_set_coc4_5_led_visible("RJ45_Light_Main_PC/Amber_Light", false)

	# Initial Router LEDs: Red_Light = true, Green_Light = false
	_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Red_Light", true)
	_set_coc4_5_led_visible("RJ45_Light_Router/Red_Light", true)
	_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Green_Light", false)
	_set_coc4_5_led_visible("RJ45_Light_Router/Green_Light", false)

	# Ensure PC Power Button is ON state
	var main_pc_pwr = get_node_or_null("AssemblyArea/Power_Button_Main_PC")
	if not main_pc_pwr: main_pc_pwr = find_child("Power_Button_Main_PC", true, false)
	if main_pc_pwr and "visible" in main_pc_pwr:
		main_pc_pwr.visible = true

	# Power_Cycle_Router interaction is initially HIDDEN and DISABLED until Task 1 (RJ45 wiring) completes
	_set_power_cycle_router_active(false)

	_coc4_5_tasks_status = [false, false, false, false, false]
	_coc4_5_router_power_cycling = false
	_coc4_5_ping_gateway_done = false
	_coc4_5_ping_dns_done = false

func _setup_coc4_6_environment() -> void:
	ups_main_power_on = false
	Global.is_pc_power_on = false
	_coc4_6_tasks_status = [false, false, false, false, false]
	_coc4_6_usb_picked_up = false
	_coc4_6_usb_inserted = false
	_coc4_6_pc_powered_on = false
	_coc4_6_monitor_opened = false
	_coc4_6_restore_point_selected = false
	_coc4_6_rebooting = false

	# Clear any leftover assembly messages or stray HUD text on quest start
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "Pick up Recovery USB Drive from desk"
		status_label.modulate = Color(0.8, 0.8, 0.8)

	var action_label = get_node_or_null("UI/ActionPanel/ActionLabel") as Label
	if not action_label: action_label = get_node_or_null("UI/ActionLabel") as Label
	if action_label: action_label.text = ""

	var action_panel = get_node_or_null("UI/ActionPanel")
	if action_panel and "visible" in action_panel: action_panel.visible = false

	var interact_lbl = get_node_or_null("UI/InteractLabel") as Label
	if interact_lbl: interact_lbl.text = ""

	# Set UPS Main LEDs to Power OFF state (Yellow ON, Green OFF)
	var ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS2")
	if not ups_yellow: ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS_Main")
	if not ups_yellow: ups_yellow = find_child("LIGHT_YELLOW_UPS_Main", true, false)

	var ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS2")
	if not ups_green: ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS_Main")
	if not ups_green: ups_green = find_child("LIGHT_GREEN_UPS_Main", true, false)

	if ups_yellow: ups_yellow.visible = true
	if ups_green: ups_green.visible = false

	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk: usb_desk = find_child("USB_Desk", true, false)
	if usb_desk and "visible" in usb_desk: usb_desk.visible = true

	var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
	if not usb_pc: usb_pc = find_child("USB_PC", true, false)
	if usb_pc and "visible" in usb_pc: usb_pc.visible = false

	var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
	if not light_ind: light_ind = find_child("Light_Indecator", true, false)
	if not light_ind: light_ind = find_child("Light_Indicator_Main_PC", true, false)
	if light_ind and "visible" in light_ind: light_ind.visible = false

	_update_coc4_6_held_usb_visual(false)

	# Ensure UPS Main Power Button has an active Area3D / CollisionShape3D for raycasting
	var ups_pwr_node = get_node_or_null("UPS_Main/POWER_BUTTON_UPS2")
	if not ups_pwr_node: ups_pwr_node = get_node_or_null("UPS_Main/POWER_BUTTON_UPS_Main")
	if not ups_pwr_node: ups_pwr_node = find_child("POWER_BUTTON_UPS2", true, false)
	if not ups_pwr_node: ups_pwr_node = find_child("POWER_BUTTON_UPS_Main", true, false)
	if ups_pwr_node:
		var has_col = false
		for c in ups_pwr_node.get_children():
			if c is CollisionShape3D or c is Area3D:
				has_col = true
				break
		if not has_col:
			var area = Area3D.new()
			area.name = "UPS_Power_Area"
			area.monitoring = true
			area.monitorable = true
			area.collision_layer = 1 | 16
			area.collision_mask = 1 | 16
			var cs = CollisionShape3D.new()
			var box = BoxShape3D.new()
			box.size = Vector3(0.3, 0.3, 0.3)
			cs.shape = box
			area.add_child(cs)
			ups_pwr_node.add_child(area)

func _update_coc4_6_held_usb_visual(holding: bool) -> void:
	if holding:
		if not player_camera: return
		if _coc4_6_held_usb_mesh and is_instance_valid(_coc4_6_held_usb_mesh):
			_coc4_6_held_usb_mesh.visible = true
			return

		var usb_scene = load("res://assets/TOOLS/USB.glb") as PackedScene
		if usb_scene:
			var held_inst = usb_scene.instantiate() as Node3D
			held_inst.name = "COC4_6_HeldUSB"
			held_inst.position = Vector3(0.25, -0.2, -0.4)
			held_inst.rotation_degrees = Vector3(15, -20, 0)
			held_inst.scale = Vector3(0.02, 0.02, 0.02)
			player_camera.add_child(held_inst)
			_coc4_6_held_usb_mesh = held_inst
		else:
			var held = MeshInstance3D.new()
			held.name = "COC4_6_HeldUSB"
			var box_mesh = BoxMesh.new()
			box_mesh.size = Vector3(0.04, 0.02, 0.1)
			held.mesh = box_mesh
			held.position = Vector3(0.25, -0.2, -0.4)
			held.rotation_degrees = Vector3(15, -20, 0)
			player_camera.add_child(held)
			_coc4_6_held_usb_mesh = held
	else:
		if _coc4_6_held_usb_mesh and is_instance_valid(_coc4_6_held_usb_mesh):
			_coc4_6_held_usb_mesh.queue_free()
			_coc4_6_held_usb_mesh = null

# ------------------------------------------------------------------------------
# TASK CHECKLIST UI FLOW (MATCHING PC_2 DESIGN & POP-OUT / POP-IN BEHAVIOR)
# ------------------------------------------------------------------------------
func _setup_task_checklist_ui(root: Node) -> void:
	if not root:
		return
	if is_coc2_1 or is_coc2_2 or is_coc2_3 or is_coc2_4 or is_coc3_1 or is_coc3_2:
		return
	if root.has_node("ChecklistButton"):
		return
		
	var btn = Button.new()
	btn.name = "ChecklistButton"
	btn.text = "📋 Task Progress"
	if is_coc1_1:
		btn.anchor_left = 1.0
		btn.anchor_top = 0.0
		btn.anchor_right = 1.0
		btn.anchor_bottom = 0.0
		btn.offset_left = -165.0
		btn.offset_top = 65.0
		btn.offset_right = -15.0
		btn.offset_bottom = 95.0
	else:
		btn.anchor_left = 0.0
		btn.anchor_top = 0.0
		btn.anchor_right = 0.0
		btn.anchor_bottom = 0.0
		btn.offset_left = 10.0
		btn.offset_top = 10.0
		btn.offset_right = 150.0
		btn.offset_bottom = 40.0
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.pressed.connect(func():
		_toggle_task_checklist_overlay(root)
	)
	# Suppress static left-side checklist panel for COC 1.1 - 2.1 and COC 3.1 - 3.3 (use dedicated Task Tracker UI)
	if is_coc1_1 or is_coc1_2 or is_coc1_3 or is_coc1_4 or is_coc1_5 or is_coc2_1 or is_coc3_1 or is_coc3_2 or is_coc3_3:
		btn.visible = false
		return

	# Auto pop-out checklist panel by default on launch
	_toggle_task_checklist_overlay(root)

func _toggle_task_checklist_overlay(root: Node) -> void:
	if is_coc3_1 or is_coc3_2 or is_coc3_3:
		return
	if not root or not is_instance_valid(root):
		return
	var existing = root.get_node_or_null("ChecklistOverlayPanel")
	if existing and is_instance_valid(existing):
		if existing.visible:
			var tw_close = root.create_tween()
			if tw_close:
				tw_close.set_parallel(true)
				tw_close.tween_property(existing, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
				tw_close.tween_property(existing, "scale:y", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
				await tw_close.finished
			if existing and is_instance_valid(existing):
				existing.visible = false
		else:
			existing.visible = true
			existing.modulate.a = 0.0
			existing.scale = Vector2(1, 0)
			_refresh_checklist_items_unified(existing)
			var tw_open = root.create_tween()
			if tw_open:
				tw_open.set_parallel(true)
				tw_open.tween_property(existing, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
				tw_open.tween_property(existing, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
		return
		
	var panel = PanelContainer.new()
	panel.name = "ChecklistOverlayPanel"
	if is_coc1_1:
		panel.anchor_left = 1.0
		panel.anchor_top = 0.0
		panel.anchor_right = 1.0
		panel.anchor_bottom = 0.0
		panel.offset_left = -355.0
		panel.offset_top = 100.0
		panel.offset_right = -15.0
		panel.offset_bottom = 320.0
		panel.pivot_offset = Vector2(340, 0)
	elif is_coc4_5 and (root.name == "PC2MonitorRoot" or root.name == "PC1MonitorRoot"):
		panel.anchor_left = 0.0
		panel.anchor_top = 0.0
		panel.anchor_right = 0.0
		panel.anchor_bottom = 0.0
		panel.offset_left = 15.0
		panel.offset_top = 15.0
		panel.offset_right = 345.0
		panel.offset_bottom = 260.0
		panel.pivot_offset = Vector2(0, 0)
	elif (is_coc4_1 or is_coc4_2 or is_coc4_3) and (root.name == "PC2MonitorRoot" or root.name == "PC1MonitorRoot"):
		panel.anchor_left = 1.0
		panel.anchor_top = 0.0
		panel.anchor_right = 1.0
		panel.anchor_bottom = 0.0
		panel.offset_left = -340.0
		panel.offset_top = 50.0
		panel.offset_right = -10.0
		panel.offset_bottom = 295.0
		panel.pivot_offset = Vector2(330, 0)
	else:
		panel.anchor_left = 0.0
		panel.anchor_top = 0.0
		panel.anchor_right = 0.0
		panel.anchor_bottom = 0.0
		panel.offset_left = 10.0
		panel.offset_top = 45.0
		panel.offset_right = 340.0
		panel.offset_bottom = 290.0
		panel.pivot_offset = Vector2(0, 0)
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.name = "ChecklistVBox"
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	root.add_child(panel)
	
	panel.modulate.a = 0.0
	panel.scale = Vector2(1, 0)
	_refresh_checklist_items_unified(panel)
	
	var tw_init = root.create_tween().set_parallel(true)
	tw_init.tween_property(panel, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
	tw_init.tween_property(panel, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_SINE)

func _refresh_checklist_items_unified_active() -> void:
	var ui_node = get_node_or_null("UI")
	if ui_node:
		var panel = ui_node.get_node_or_null("ChecklistOverlayPanel") as PanelContainer
		if panel: _refresh_checklist_items_unified(panel)
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		var root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
		if root:
			var mon_panel = root.get_node_or_null("ChecklistOverlayPanel") as PanelContainer
			if mon_panel: _refresh_checklist_items_unified(mon_panel)
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		var root1 = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if root1:
			var mon_panel1 = root1.get_node_or_null("ChecklistOverlayPanel") as PanelContainer
			if mon_panel1: _refresh_checklist_items_unified(mon_panel1)

func _refresh_checklist_items_unified(panel: PanelContainer) -> void:
	var vbox = panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return
	for c in vbox.get_children(): c.queue_free()

	var tasks: Array = []
	if is_coc1_1:
		var sm = get_state_manager()
		var total_core = 9
		var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
		var installed_count = 0
		if sm:
			for p in core_parts:
				if sm.is_part_installed(p): installed_count += 1
		var dis_count = 9 if _coc1_1_phase >= 3 else (total_core - installed_count)
		var actual_reassembled = installed_count if _coc1_1_phase >= 3 else 0
		tasks = [
			{"desc": "Unplug Power Cable & Disconnect VGA Cable", "done": (_coc1_1_power_unplugged and _coc1_1_vga_disconnected) or _coc1_1_phase >= 1},
			{"desc": "Sit on Assembly Chair at Workstation", "done": _coc1_1_phase >= 2},
			{"desc": "Disassemble PC Components (%d/9)" % dis_count, "done": _coc1_1_phase >= 3},
			{"desc": "Reassemble PC Components (%d/9)" % actual_reassembled, "done": _coc1_1_phase >= 4},
			{"desc": "Reconnect VGA Cable & Plug In Power Cable", "done": _coc1_1_phase >= 5}
		]
	elif is_coc1_2:
		tasks = [
			{"desc": "Insert USB Drive into PC", "done": _coc1_2_step > 0},
			{"desc": "Turn ON UPS_Main Power", "done": _coc1_2_step > 1},
			{"desc": "Turn ON Main PC Power Button", "done": _coc1_2_step > 2},
			{"desc": "Open 'This PC' to Verify USB (E:)", "done": _coc1_2_step > 3},
			{"desc": "Launch Rufus & Select ISO / MBR / NTFS", "done": _coc1_2_step > 4},
			{"desc": "Create & Verify Bootable USB Device", "done": _coc1_2_step > 5}
		]
	elif is_coc1_3:
		tasks = [
			{"desc": "Power ON PC & Enter BIOS via DEL key", "done": _coc1_3_step > 0},
			{"desc": "Set Boot Mode to Legacy / UEFI-CSM", "done": _coc1_3_step > 1},
			{"desc": "Set 1st Boot Device to USB: WaysOS_BOOT (16GB)", "done": _coc1_3_step > 2},
			{"desc": "Disable Secure Boot & Save BIOS Settings", "done": _coc1_3_step > 3}
		]
	elif is_coc1_4:
		var steps_coc1_4 = [
			"USB Boot & Loading Setup Files", "Language & Regional Preferences",
			"Select OS Edition (WaysOS 10 Pro 64-bit)", "Accept License & Custom Installation",
			"Partition Drive 0 & Select Primary Partition", "Install WaysOS Files (0% ... 100%)",
			"Second Boot & System Initialization", "OOBE Account Setup & Privacy Settings"
		]
		for i in range(steps_coc1_4.size()):
			tasks.append({"desc": steps_coc1_4[i], "done": i < _coc1_4_step})
	elif is_coc1_5:
		if _coc1_5_device_manager_opened and _coc1_5_task2_gpu_installed and _coc1_5_task3_lan_installed:
			_coc1_5_task6_device_manager_verified = true
		tasks = [
			{"desc": "Open Drivers Folder from Storage Media", "done": _coc1_5_task1_drivers_opened},
			{"desc": "Install Display / GPU Graphics Driver", "done": _coc1_5_task2_gpu_installed},
			{"desc": "Install Network / LAN Adapter Driver", "done": _coc1_5_task3_lan_installed},
			{"desc": "Install WaysOffice Suite (Word / Excel Tools)", "done": _coc1_5_task4_office_installed},
			{"desc": "Install Archive / Compression Utility", "done": _coc1_5_task5_archive_installed},
			{"desc": "Open Device Manager & Verify Driver Health", "done": _coc1_5_task6_device_manager_verified}
		]
	elif is_coc2_1:
		var task_names_coc2_1 = [
			"Go to Crimping chair", "Select Cable Type Standard",
			"Align Color Code (End A: Pin 1 to 8)",
			"Align Color Code (End B: Pin 1 to 8)",
			"Insert Both Ends into LAN Tester", "Power ON Tester & Verify LED Continuity"
		]
		for i in range(task_names_coc2_1.size()):
			tasks.append({"desc": task_names_coc2_1[i], "done": _coc2_1_tasks_status[i] if i < _coc2_1_tasks_status.size() else false})
	elif is_coc2_2:
		var task_names_coc2_2 = [
			"Connect RJ45 Cable to Router & PC Socket",
			"Turn ON UPS & Main PC Power",
			"Open WaysBrowser & Enter 192.168.0.1",
			"Login with Admin Credentials (admin / admin)",
			"Configure Wireless SSID & Security Key",
			"Verify IP Configuration in CMD (ipconfig)"
		]
		for i in range(task_names_coc2_2.size()):
			tasks.append({"desc": task_names_coc2_2[i], "done": _coc2_2_tasks_status[i] if i < _coc2_2_tasks_status.size() else false})
	elif is_coc2_3:
		var task_names_coc2_3 = [
			"Power ON UPS2", "Power ON PC_2 & Access Screen",
			"Connect to Wi-Fi: Ways_Assessment_AP", "Verify Wireless Connection in CMD (ipconfig & ping)"
		]
		for i in range(task_names_coc2_3.size()):
			tasks.append({"desc": task_names_coc2_3[i], "done": _coc2_3_tasks_status[i]})
	elif is_coc2_4:
		var task_names_coc2_4 = [
			"Turn on PC_Main",
			"PC_Main: ipconfig (192.168.0.100)",
			"PC_Main: ping 192.168.0.1 (Gateway)",
			"PC_Main: ping 192.168.0.101 (PC_2)",
			"Turn on PC_2",
			"PC_2: ipconfig (192.168.0.101)",
			"PC_2: ping 192.168.0.1 (Gateway)",
			"PC_2: ping 192.168.0.100 (PC_Main)"
		]
		for i in range(task_names_coc2_4.size()):
			tasks.append({"desc": task_names_coc2_4[i], "done": _coc2_4_tasks_status[i] if i < _coc2_4_tasks_status.size() else false})
	elif is_coc3_1:
		var task_names_coc3_1 = [
			"Connect LAN Cable to PC 1",
			"Connect LAN Cable to Server Switch",
			"Turn on Server Switch",
			"Turn on UPS 1",
			"Turn on PC 1",
			"Open Network Connections (ncpa.cpl)",
			"Assign Static IP (192.168.2.2)",
			"Verify in CMD (ipconfig & ping)"
		]
		for i in range(task_names_coc3_1.size()):
			tasks.append({"desc": task_names_coc3_1[i], "done": _coc3_1_tasks_status[i] if i < _coc3_1_tasks_status.size() else false})
	elif is_coc3_2:
		var task_names_coc3_2 = [
			"1. Open Server Manager & Launch Add Roles Wizard",
			"2. Install Active Directory Domain Services (AD-DS)",
			"3. Configure New Forest Root Domain (circuit.local)",
			"4. Set DSRM Password & Complete Promotion",
			"5. Restart Server & Log in as Domain Administrator"
		]
		for i in range(task_names_coc3_2.size()):
			tasks.append({"desc": task_names_coc3_2[i], "done": _coc3_2_tasks_status[i]})
	elif is_coc3_3:
		var task_names_coc3_3 = [
			"1. Open Active Directory Users and Computers",
			"2. Navigate to Users Container (circuit.local)",
			"3. Create New User Account (student1)",
			"4. Set Password (Password123) & Set to Never Expire",
			"5. Complete Account Creation & Verify in ADUC"
		]
		for i in range(task_names_coc3_3.size()):
			tasks.append({"desc": task_names_coc3_3[i], "done": _coc3_3_tasks_status[i]})
	elif is_coc3_4:
		var task_names_coc3_4 = [
			"1. Open DHCP Manager via Server Manager Tools",
			"2. Launch New Scope Wizard under IPv4 (Scope1)",
			"3. Define IP Pool Range (192.168.2.10 – 192.168.2.50)",
			"4. Configure Gateway (192.168.2.1) & DNS (192.168.2.2)",
			"5. Activate DHCP Scope & Verify Status"
		]
		for i in range(task_names_coc3_4.size()):
			tasks.append({"desc": task_names_coc3_4[i], "done": _coc3_4_tasks_status[i]})
	elif is_coc3_5:
		var task_names_coc3_5 = [
			"1. Connect PC 2 & Power ON Client Hardware",
			"2. Verify DHCP IP Lease (192.168.2.10 in CMD)",
			"3. Open System Properties & Join Domain (circuit.local)",
			"4. Authenticate Domain Join (Administrator)",
			"5. Restart PC 2 & Log in as Domain User (student1)"
		]
		for i in range(task_names_coc3_5.size()):
			tasks.append({"desc": task_names_coc3_5[i], "done": _coc3_5_tasks_status[i]})
	elif is_coc4_1:
		var task_names_coc4_1 = [
			"Task 1 — Open System Protection",
			"Task 2 — Configure Protection Settings",
			"Task 3 — Create Restore Point",
			"Task 4 — Open Registry Editor",
			"Task 5 — Export Full Registry Backup"
		]
		for i in range(task_names_coc4_1.size()):
			tasks.append({"desc": task_names_coc4_1[i], "done": _coc4_1_tasks_status[i]})
	elif is_coc4_2:
		var task_names_coc4_2 = [
			"1. Open Control Panel & Launch Backup and Restore (sdclt)",
			"2. Select \"Create a system image\" in Left Sidebar",
			"3. Choose Backup Destination (Backup Drive D:)",
			"4. Confirm Backup Settings & Partitions Included",
			"5. Start Backup & Verify Successful Creation"
		]
		for i in range(task_names_coc4_2.size()):
			tasks.append({"desc": task_names_coc4_2[i], "done": _coc4_2_tasks_status[i]})
	elif is_coc4_3:
		var task_names_coc4_3 = [
			"1. Open Disk Cleanup (cleanmgr.exe) & Clean Drive (C:)",
			"2. Open Defragment and Optimize Drives (dfrgui.exe) & Optimize (C:)",
			"3. Open Windows Security (Virus & threat protection)",
			"4. Run Quick Virus & Threat Scan",
			"5. Quarantine/Remove Detected Threats"
		]
		for i in range(task_names_coc4_3.size()):
			tasks.append({"desc": task_names_coc4_3[i], "done": _coc4_3_tasks_status[i]})
	elif is_coc4_4:
		var task_names_coc4_4 = [
			"1. Unplug Power Cable",
			"2. Remove PC Side Panel",
			"3. 5S Cleaning Routine (Internal & External)",
			"4. Reassemble Case & Reinstall Side Panel",
			"5. Reconnect Power & Boot Up System"
		]
		for i in range(task_names_coc4_4.size()):
			tasks.append({"desc": task_names_coc4_4[i], "done": _coc4_4_tasks_status[i]})
	elif is_coc4_5:
		var task_names_coc4_5 = [
			"1. Connect RJ45 Cable to PC Socket",
			"2. Power Cycle Router (5s Reset)",
			"3. Run 'ipconfig /renew' in OS Terminal",
			"4. Perform Gateway & DNS Ping Tests",
			"5. Verify Web Browser Internet Access"
		]
		for i in range(task_names_coc4_5.size()):
			tasks.append({"desc": task_names_coc4_5[i], "done": _coc4_5_tasks_status[i]})
	elif is_coc4_6:
		var task_names_coc4_6 = [
			"1. Pick Up & Insert USB Recovery Media",
			"2. Power ON Main PC & Access OS Desktop",
			"3. Open System Protection (sysdm.cpl)",
			"4. Run System Restore Wizard to Baseline",
			"5. Perform System Restart & Verify Recovery"
		]
		for i in range(task_names_coc4_6.size()):
			tasks.append({"desc": task_names_coc4_6[i], "done": _coc4_6_tasks_status[i]})

	for t in tasks:
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if t["done"] else Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.3, 0.9, 0.4) if t["done"] else Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.text = "✓" if t["done"] else ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.text = t["desc"]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if t["done"] else Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		vbox.add_child(item_hbox)

func _refresh_checklist_items(panel: PanelContainer) -> void:
	if is_coc3_3:
		_refresh_checklist_items_unified(panel)
		return
	super._refresh_checklist_items(panel)

func _create_task_tracker_ui_coc1_1() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	if ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_task_tracker_panel.add_theme_stylebox_override("panel", style)
	ui_node.add_child(_task_tracker_panel)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.add_theme_constant_override("separation", 8)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 1.1"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var steps_text = [
		"Unplug Power Cable & Disconnect VGA Cable",
		"Sit on Assembly Chair at Workstation",
		"Disassemble PC Components (0/9)",
		"Reassemble PC Components (0/9)",
		"Reconnect VGA Cable & Plug In Power Cable"
	]

	_task_step_labels.clear()
	for t in steps_text:
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.text = t
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

func _update_task_tracker_position() -> void:
	if not _task_tracker_panel: return
	var is_collapsed = _task_tracker_panel.get_meta("is_collapsed", false)
	if is_coc1_1:
		# Positioned directly below the Pause button (Pause is at right: -24 to -89, top: 24 to 89)
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -65.0 if is_collapsed else -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 100.0
		_task_tracker_panel.offset_bottom = 140.0 if is_collapsed else 350.0
	elif is_coc1_2 or is_coc1_3:
		# Directly below Pause button in 3D world (top: 100), or below Exit Monitor inside monitor (top: 55)
		var is_in_monitor = (_task_tracker_panel.get_parent() != get_node_or_null("UI"))
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -65.0 if is_collapsed else -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 55.0 if is_in_monitor else 100.0
		_task_tracker_panel.offset_bottom = (95.0 if is_in_monitor else 140.0) if is_collapsed else (365.0 if is_in_monitor else 410.0)
	elif is_coc2_1:
		_task_tracker_panel.anchor_left = 0.0
		_task_tracker_panel.anchor_right = 0.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = 20.0
		_task_tracker_panel.offset_right = 55.0 if is_collapsed else 340.0
		_task_tracker_panel.offset_top = 35.0
		_task_tracker_panel.offset_bottom = 75.0 if is_collapsed else 248.0
	elif is_coc2_2:
		var is_in_monitor = (_monitor_overlay != null and is_instance_valid(_monitor_overlay))
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -65.0 if is_collapsed else -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 55.0 if is_in_monitor else 100.0
		_task_tracker_panel.offset_bottom = (95.0 if is_in_monitor else 140.0) if is_collapsed else (305.0 if is_in_monitor else 350.0)
	elif is_coc2_3:
		var is_in_monitor = (_monitor_overlay != null and is_instance_valid(_monitor_overlay))
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -65.0 if is_collapsed else -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 55.0 if is_in_monitor else 100.0
		_task_tracker_panel.offset_bottom = (95.0 if is_in_monitor else 140.0) if is_collapsed else (245.0 if is_in_monitor else 290.0)
	elif is_coc3_3:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 15.0
		_task_tracker_panel.offset_bottom = 180.0
	elif is_coc2_4 or is_coc3_1 or is_coc3_2:
		var is_in_monitor = (pc1_monitor_overlay != null and is_instance_valid(pc1_monitor_overlay)) or (_monitor_overlay != null and is_instance_valid(_monitor_overlay))
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		_task_tracker_panel.grow_vertical = Control.GROW_DIRECTION_END
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 55.0 if is_in_monitor else 100.0
		_task_tracker_panel.offset_left = -15.0
		_task_tracker_panel.offset_bottom = 55.0 if is_in_monitor else 100.0
		_task_tracker_panel.reset_size()
	elif _coc1_1_phase == 2:
		_task_tracker_panel.anchor_left = 0.0
		_task_tracker_panel.anchor_right = 0.0
		_task_tracker_panel.anchor_top = 1.0
		_task_tracker_panel.anchor_bottom = 1.0
		_task_tracker_panel.offset_left = 15.0
		_task_tracker_panel.offset_right = 55.0 if is_collapsed else 350.0
		_task_tracker_panel.offset_top = -210.0
		_task_tracker_panel.offset_bottom = -15.0
	else:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -55.0 if is_collapsed else -350.0
		_task_tracker_panel.offset_right = -15.0
		_task_tracker_panel.offset_top = 55.0
		_task_tracker_panel.offset_bottom = 95.0 if is_collapsed else 295.0

func _update_task_tracker_coc1_1() -> void:
	_update_task_tracker_position()
	if _task_step_labels.size() < 5: return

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

	var dis_count = 9 if _coc1_1_phase >= 3 else (total_core - installed_count)
	_task_step_labels[2].text = "Disassemble PC Components (%d/9)" % dis_count

	var actual_reassembled = installed_count if _coc1_1_phase >= 3 else 0
	_task_step_labels[3].text = "Reassemble PC Components (%d/9)" % actual_reassembled

	for i in range(_task_step_labels.size()):
		var lbl = _task_step_labels[i]
		var hbox = lbl.get_parent() as HBoxContainer
		var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
		var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
		var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

		var is_done = false
		if i == 0:
			is_done = (_coc1_1_power_unplugged and _coc1_1_vga_disconnected) or _coc1_1_phase >= 1
		else:
			is_done = (i < _coc1_1_phase)

		if icon_lbl: icon_lbl.text = "✓" if is_done else ""
		if ib_style:
			ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
			ib_style.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))

func _create_task_tracker_ui_coc1_2(parent: Node = null) -> void:
	var target_parent: Node = parent
	if not target_parent:
		target_parent = get_node_or_null("UI")
	if not target_parent:
		return

	if target_parent.has_node("TaskProgressTracker"):
		target_parent.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	target_parent.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.add_theme_constant_override("separation", 8)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 1.2"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var steps_text = [
		"Insert USB Drive into PC",
		"Turn ON UPS_Main Power",
		"Turn ON Main PC Power Button",
		"Open 'This PC' to Verify USB (E:)",
		"Launch Rufus & Select ISO / MBR / NTFS",
		"Create & Verify Bootable USB Device"
	]

	_task_step_labels.clear()
	for t in steps_text:
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.text = t
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

	_update_task_tracker_coc1_2()

func _update_task_tracker_coc1_2() -> void:
	_update_task_tracker_position()
	for i in range(_task_step_labels.size()):
		var lbl = _task_step_labels[i]
		if not is_instance_valid(lbl):
			continue
		var hbox = lbl.get_parent() as HBoxContainer
		var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
		var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
		var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

		var is_done = (i < _coc1_2_step)
		if icon_lbl: icon_lbl.text = "✓" if is_done else ""
		if ib_style:
			ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
			ib_style.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))

# ------------------------------------------------------------------------------
# INTERACTION & RAYCAST OVERRIDES
# ------------------------------------------------------------------------------
func enter_assembly_mode() -> void:
	super.enter_assembly_mode()
	if is_coc1_1 and _coc1_1_phase < 2:
		_coc1_1_phase = 2 # Advance to Disassembly phase once seated at chair
		_update_task_tracker_coc1_1()
		update_hud()
		_refresh_checklist_items_unified_active()
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Aim at a component with crosshair and press [E] to remove it."
			status_label.modulate = Color(0.3, 0.9, 1.0)

func _physics_process(delta: float) -> void:
	if (is_coc2_1 and _is_coc2_1_completed) or (is_coc2_2 and _is_coc2_2_completed) or (is_coc2_3 and _is_coc2_3_completed) or (is_coc2_4 and _is_coc2_4_completed) or (is_coc3_1 and _is_coc3_1_completed) or (is_coc3_2 and _is_coc3_2_completed):
		return
	super._physics_process(delta)

func _process(delta: float) -> void:
	if is_coc2_1 and _is_coc2_1_completed:
		var tl = get_node_or_null("COC2_1_TaskTrackerLayer")
		if tl:
			tl.visible = false
			tl.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc2_2 and _is_coc2_2_completed:
		var tl2 = get_node_or_null("COC2_2_TaskTrackerLayer")
		if tl2:
			tl2.visible = false
			tl2.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc2_3 and _is_coc2_3_completed:
		var tl3 = get_node_or_null("COC2_3_TaskTrackerLayer")
		if tl3:
			tl3.visible = false
			tl3.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc2_4 and _is_coc2_4_completed:
		var tl4 = get_node_or_null("COC2_4_TaskTrackerLayer")
		if tl4:
			tl4.visible = false
			tl4.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc3_1 and _is_coc3_1_completed:
		var tl5 = get_node_or_null("COC3_1_TaskTrackerLayer")
		if tl5:
			tl5.visible = false
			tl5.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc3_2 and _is_coc3_2_completed:
		var tl6 = get_node_or_null("COC3_2_TaskTrackerLayer")
		if tl6:
			tl6.visible = false
			tl6.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	if is_coc3_3 and _is_coc3_3_completed:
		var tl7 = get_node_or_null("COC3_3_TaskTrackerLayer")
		if tl7:
			tl7.visible = false
			tl7.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.visible = false
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return
	super._process(delta)

	if is_coc2_2 and not _is_coc2_2_completed:
		if (ups_main_power_on and Global.is_pc_power_on) or (_monitor_overlay and is_instance_valid(_monitor_overlay)):
			if not _coc2_2_tasks_status[1]:
				_coc2_2_tasks_status[1] = true
				_update_task_tracker_coc2_2()

	if is_coc2_3 and not _is_coc2_3_completed:
		if _get_ups_power(2) or ups_main_power_on:
			if not _coc2_3_tasks_status[0]:
				_coc2_3_tasks_status[0] = true
				_stop_coc2_3_pc2_flashing()
				_update_task_tracker_coc2_3()
			if _coc2_3_pc2_material != null:
				_stop_coc2_3_pc2_flashing()
		if (_get_pc_power(2) or Global.is_pc_power_on) and (_monitor_overlay and is_instance_valid(_monitor_overlay)):
			if not _coc2_3_tasks_status[1]:
				_coc2_3_tasks_status[1] = true
				_update_task_tracker_coc2_3()

	if is_coc2_4 and not _is_coc2_4_completed:
		if ups_main_power_on and Global.is_pc_power_on:
			if not _coc2_4_tasks_status[0]:
				_coc2_4_tasks_status[0] = true
				_stop_coc2_4_pc_main_flashing()
				_update_task_tracker_coc2_4()
			if _coc2_4_pc_main_material != null:
				_stop_coc2_4_pc_main_flashing()

		if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
			if (_monitor_overlay == null or not is_instance_valid(_monitor_overlay)):
				if not _coc2_4_tasks_status[4] and _coc2_4_pc2_material == null:
					_start_coc2_4_pc2_flashing()

		if _get_ups_power(2) and _get_pc_power(2):
			if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
				if not _coc2_4_tasks_status[4]:
					_coc2_4_tasks_status[4] = true
					_stop_coc2_4_pc2_flashing()
					_update_task_tracker_coc2_4()
				if _coc2_4_pc2_material != null:
					_stop_coc2_4_pc2_flashing()

	if is_coc1_1:
		if _coc1_1_power_unplugged and _coc1_1_phase < 5:
			var plug_node = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Remove_Plug_Cable")
			if not plug_node: plug_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
			if not plug_node: plug_node = find_child("Remove_Plug_Cable", true, false)
			if plug_node and plug_node.visible:
				_set_node_tree_visible_recursive(plug_node, false)
				_disable_hierarchy_recursive(plug_node)

			for i in range(1, 7):
				var cname = "Cable_Clip_Box" if i == 1 else "Cable_Clip_Box" + str(i)
				var clip = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/" + cname)
				if not clip: clip = get_node_or_null("AssemblyArea/" + cname)
				if not clip: clip = find_child(cname, true, false)
				if clip and clip.visible:
					_set_node_tree_visible_recursive(clip, false)
					_disable_hierarchy_recursive(clip)

			var sc_node = get_node_or_null("ServerCables")
			if not sc_node: sc_node = find_child("ServerCables", true, false)
			if sc_node:
				var m_node = sc_node.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
				if m_node and m_node.visible:
					_set_node_tree_visible_recursive(m_node, false)

		if (_coc1_1_power_unplugged or _coc1_1_vga_disconnected) and _coc1_1_phase < 5:
			# Enforce active shader material persistence
			var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
			if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
			if elem_mesh and not elem_mesh.material_override:
				_setup_box_clipping_shader("all")

		if _coc1_1_vga_disconnected and _coc1_1_phase < 5:
			for sub_name in ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]:
				var sub_node = get_node_or_null("AssemblyArea/" + sub_name)
				if not sub_node: sub_node = find_child(sub_name, true, false)
				if sub_node and (sub_node.visible or (sub_node is Area3D and sub_node.monitoring)):
					_set_node_tree_visible_recursive(sub_node, false)
					_disable_hierarchy_recursive(sub_node)

			var vga_node = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Vga_Cable")
			if not vga_node: vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
			if not vga_node: vga_node = find_child("Vga_Cable", true, false)
			if vga_node and vga_node.visible:
				_set_node_tree_visible_recursive(vga_node, false)
				_disable_hierarchy_recursive(vga_node)

			var remove_vga = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Remove_Vga_Cable")
			if not remove_vga: remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
			if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
			if remove_vga and remove_vga.visible:
				_set_node_tree_visible_recursive(remove_vga, false)
				_disable_hierarchy_recursive(remove_vga)

	_process_power_cable_raycast()
	_process_5s_cleaning_lmb_input(delta)

	if is_coc4_5:
		if _coc4_5_router_power_cycling:
			_coc4_5_router_power_cycle_timer -= delta

			# Task 2 During Power Cycle (5s Countdown Active): Turn OFF all Router AND PC LAN Port lights to reflect link drop
			_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Red_Light", false)
			_set_coc4_5_led_visible("RJ45_Light_Router/Red_Light", false)
			_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Green_Light", false)
			_set_coc4_5_led_visible("RJ45_Light_Router/Green_Light", false)

			_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Green_Light", false)
			_set_coc4_5_led_visible("RJ45_Light_Main_PC/Green_Light", false)
			_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Amber_Light", false)
			_set_coc4_5_led_visible("RJ45_Light_Main_PC/Amber_Light", false)

			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "Power Cycling Router... (%.1fs)" % max(0.0, _coc4_5_router_power_cycle_timer)
				status_label.modulate = Color(0.3, 0.9, 1.0)

			# Clear bottom action hint panel to prevent text overlap during countdown
			var action_label = get_node_or_null("UI/ActionPanel/ActionLabel") as Label
			if not action_label: action_label = get_node_or_null("UI/ActionLabel") as Label
			if action_label: action_label.text = ""

			if _coc4_5_router_power_cycle_timer <= 0.0:
				_coc4_5_router_power_cycling = false
				# Task 2 Finished (Power Cycle Complete): Turn ON Green Light, keep Red Light OFF
				_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Red_Light", false)
				_set_coc4_5_led_visible("RJ45_Light_Router/Red_Light", false)
				_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Router/Green_Light", true)
				_set_coc4_5_led_visible("RJ45_Light_Router/Green_Light", true)
				_coc4_5_tasks_status[1] = true
				_refresh_checklist_items_unified_active()
				_update_coc4_5_hud()
				if status_label:
					status_label.text = "Router Power Cycle Complete"
					status_label.modulate = Color.GREEN

		# Task 1 Complete & Router Online: PC Green LED ON & Amber LED Activity Flicker
		if _coc4_5_tasks_status[0] and not _coc4_5_router_power_cycling:
			_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Green_Light", true)
			_set_coc4_5_led_visible("RJ45_Light_Main_PC/Green_Light", true)

			_coc4_5_amber_flicker_timer += delta
			if _coc4_5_amber_flicker_timer >= 0.35:
				_coc4_5_amber_flicker_timer = 0.0
				_coc4_5_amber_led_state = not _coc4_5_amber_led_state
				_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Amber_Light", _coc4_5_amber_led_state)
				_set_coc4_5_led_visible("RJ45_Light_Main_PC/Amber_Light", _coc4_5_amber_led_state)

	# Handle POST 3-second timer for COC 1.3
	if _is_post_listening:
		_post_timer -= delta
		if _post_timer <= 0.0:
			_is_post_listening = false
			_on_post_timer_expired()

	# Handle 8-second RJ45 interaction cooldown for COC 2.1
	if is_coc2_1 and _coc2_1_rj45_cooldown > 0.0:
		_coc2_1_rj45_cooldown -= delta
		if _coc2_1_rj45_cooldown < 0.0:
			_coc2_1_rj45_cooldown = 0.0

	# Ensure mouse cursor remains visible whenever monitor overlay is open
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Block RJ45 interaction unless in COC 2.1 or COC 2.2
	if (not is_coc2_1 and not is_coc2_2) or (is_coc2_1 and _coc2_1_rj45_cooldown > 0.0):
		if hovered_server_button in ["ROUTER_RJ45_SOCKET", "PC_MAIN_RJ45_SOCKET"]:
			hovered_server_button = ""
		if is_coc2_1:
			is_looking_at_rj45 = false

	# Restrict interactions and dialog box prompts in COC 2.1 to Crimping Chair only
	if is_coc2_1:
		is_near_chair = false
		is_near_chairs3 = false
		is_near_power_button = false
		_power_button_is_hovered = false
		is_near_usb = false
		hovered_server_button = ""

		var status_panel = get_node_or_null("UI/StatusPanel")
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if not is_crimping_mode and not _is_coc2_1_completed and (_is_near_coc2_1_chair or (is_near_rj45 and is_looking_at_rj45)) and _coc2_1_rj45_cooldown <= 0.0:
			if status_panel: status_panel.show()
			if status_label:
				status_label.text = "Press [E] to Sit Down and Crimp RJ45 Cable"
				status_label.modulate = Color(1.0, 1.0, 1.0)
		else:
			if status_panel: status_panel.hide()
			if status_label: status_label.text = ""

	# Restrict non-essential interactions and force proximity for RJ45 ports in COC 2.2
	if is_coc2_2 and not is_coc4_4:
		is_near_chair = false
		is_near_chairs3 = false
		is_near_rj45 = false

		# Reset RJ45 port flags by default unless aiming directly at specific nodes
		is_near_router = false
		is_looking_at_router = false
		is_near_pc_port = false
		is_looking_at_pc_port = false
		if hovered_server_button in ["ROUTER_RJ45_SOCKET", "PC_MAIN_RJ45_SOCKET"]:
			hovered_server_button = ""

		var cm = get_node_or_null("CableManager")
		if cm and player_camera and player_body:
			var router_target = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
			var pc_target = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket/RJ45Cable_End_To_PC_Main")

			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label

			# Check PC port aiming (AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket/RJ45Cable_End_To_PC_Main)
			if pc_target and not Global.pc_ethernet_connected:
				var p_pos = pc_target.global_position
				var dist = player_body.global_position.distance_to(p_pos)
				var to_p = (p_pos - cam_pos).normalized()
				if dist < 5.0 and cam_forward.dot(to_p) > 0.85:
					hovered_server_button = "PC_MAIN_RJ45_SOCKET"
					is_near_pc_port = true
					is_looking_at_pc_port = true
					if status_label:
						status_label.text = "Press [E] to plug cable into PC LAN Port"
						status_label.modulate = Color(0.3, 0.9, 1.0)

			# Check Router aiming (AssemblyArea/Router/RJ45 SOCKET ROUTER)
			if router_target and not Global.pc_ethernet_connected:
				var r_pos = router_target.global_position
				var dist = player_body.global_position.distance_to(r_pos)
				var to_r = (r_pos - cam_pos).normalized()
				if dist < 5.0 and cam_forward.dot(to_r) > 0.85:
					hovered_server_button = "ROUTER_RJ45_SOCKET"
					is_near_router = true
					is_looking_at_router = true
					if status_label:
						status_label.text = "Press [E] to plug cable into Router"
						status_label.modulate = Color(0.3, 0.9, 1.0)

	if is_coc2_3:
		is_near_chair = false
		is_near_chairs3 = false
		is_near_rj45 = false
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			if hovered_server_button == "":
				status_label.text = ""
			elif hovered_server_button == "POWER_BUTTON_UPS2":
				var ups2_on = _get_ups_power(2)
				if not ups2_on:
					status_label.text = "Press [E] to Power ON UPS2"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				else:
					status_label.text = "Press [E] to Power OFF UPS2"
					status_label.modulate = Color(0.8, 0.8, 0.8)
			elif hovered_server_button == "PC_2_POWER_BUTTON":
				var pc2_on = _get_pc_power(2)
				var ups2_on = _get_ups_power(2)
				if not pc2_on:
					if ups2_on:
						status_label.text = "Press [E] to Power ON PC 2"
						status_label.modulate = Color(0.3, 0.9, 1.0)
					else:
						status_label.text = "Power ON UPS2 first!"
						status_label.modulate = Color.RED
				else:
					status_label.text = "Press [E] to Power OFF PC 2"
					status_label.modulate = Color(0.8, 0.8, 0.8)
			elif hovered_server_button == "PC_2_SCREEN":
				var pc2_on = _get_pc_power(2)
				if pc2_on:
					status_label.text = "Press [E] to Access Screen"
					status_label.modulate = Color.GREEN
				else:
					status_label.text = "PC 2 must be turned on first"
					status_label.modulate = Color.RED

	if is_coc2_4:
		is_near_chair = false
		is_near_chairs3 = false
		is_near_rj45 = false

	if is_coc3_1 or is_coc3_5 or is_coc4_1 or is_coc4_2 or is_coc4_3 or is_coc4_4 or is_coc4_5:
		is_near_chair = false
		is_near_chairs3 = false
		is_near_rj45 = false
		if hovered_server_button in ["USB_DESK", "USB_PC"]:
			hovered_server_button = ""
		if is_coc4_5:
			var sp = get_node_or_null("UI/StatusPanel")
			if sp: sp.visible = true
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label

			if _coc4_5_tasks_status[4]:
				if status_label: status_label.text = ""
			elif _coc4_5_router_power_cycling:
				if status_label:
					status_label.text = "Power Cycling Router... (%.1fs)" % max(_coc4_5_router_power_cycle_timer, 0.0)
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif player_camera:
				var cam_pos = player_camera.global_position
				var cam_forward = -player_camera.global_transform.basis.z.normalized()

				if not _coc4_5_tasks_status[0]:
					if not _coc4_5_pc_side_connected:
						var pc_area = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
						if not pc_area: pc_area = find_child("RJ45_TO_PC_Main_PC_Socket", true, false)
						if not pc_area: pc_area = get_node_or_null("AssemblyArea/Monitor_Main_PC")
						if pc_area:
							var dist = cam_pos.distance_to(pc_area.global_position)
							var to_target = (pc_area.global_position - cam_pos).normalized()
							if dist < 4.5 and cam_forward.dot(to_target) > 0.65:
								_hovered_coc4_5_pc_socket = true
						if status_label:
							status_label.text = "Press [E] to Place Ethernet Cable on PC LAN Port"
							status_label.modulate = Color(0.3, 0.9, 1.0) if _hovered_coc4_5_pc_socket else Color(0.8, 0.8, 0.8)
					else:
						var router_node = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
						if not router_node: router_node = get_node_or_null("AssemblyArea/Router")
						if not router_node: router_node = find_child("Router", true, false)
						if router_node:
							var dist = cam_pos.distance_to(router_node.global_position)
							var to_target = (router_node.global_position - cam_pos).normalized()
							if dist < 4.5 and cam_forward.dot(to_target) > 0.65:
								_hovered_coc4_5_router_socket = true
						if status_label:
							if _hovered_coc4_5_router_socket:
								status_label.text = "Press [E] to Insert RJ45 Cable into Router"
								status_label.modulate = Color(0.3, 0.9, 1.0)
							else:
								status_label.text = "Connect RJ45 Cable to Router"
								status_label.modulate = Color(0.8, 0.8, 0.8)

				elif not _coc4_5_tasks_status[1]:
					var router_power_node = get_node_or_null("Interact_Power_Router")
					if not router_power_node: router_power_node = get_node_or_null("AssemblyArea/Router/Interact_Power_Router")
					if not router_power_node: router_power_node = find_child("Interact_Power_Router", true, false)
					if not router_power_node: router_power_node = get_node_or_null("Power_Cycle_Router")
					if not router_power_node: router_power_node = find_child("Power_Cycle_Router", true, false)
					if router_power_node:
						var dist = cam_pos.distance_to(router_power_node.global_position)
						var to_target = (router_power_node.global_position - cam_pos).normalized()
						if dist < 4.0 and cam_forward.dot(to_target) > 0.75:
							_hovered_coc4_5_router_power = true
					if status_label:
						if _hovered_coc4_5_router_power:
							status_label.text = "Press [E] to Power Cycle Router (5s Reset)"
							status_label.modulate = Color(0.3, 0.9, 1.0)
						else:
							status_label.text = "Aim at Power Cycle Router button and press [E]"
							status_label.modulate = Color(0.8, 0.8, 0.8)

				elif not _coc4_5_tasks_status[2]:
					if _is_player_facing_monitor_front():
						hovered_server_button = "MAIN_PC_MONITOR"
					if status_label:
						if hovered_server_button == "MAIN_PC_MONITOR":
							status_label.text = "Press [E] to Interact with Monitor Screen"
							status_label.modulate = Color.GREEN
						else:
							status_label.text = "Stand in front of Monitor Screen and run 'ipconfig /renew' in Terminal"
							status_label.modulate = Color(0.8, 0.8, 0.8)

				elif not _coc4_5_tasks_status[3]:
					if _is_player_facing_monitor_front():
						hovered_server_button = "MAIN_PC_MONITOR"
					if status_label:
						if hovered_server_button == "MAIN_PC_MONITOR":
							status_label.text = "Press [E] to Access Terminal"
							status_label.modulate = Color.GREEN
						else:
							status_label.text = "Stand in front of Monitor Screen to run 'ping 192.168.1.1' and 'ping 8.8.8.8'"
							status_label.modulate = Color(0.8, 0.8, 0.8)

				elif not _coc4_5_tasks_status[4]:
					if _is_player_facing_monitor_front():
						hovered_server_button = "MAIN_PC_MONITOR"
					if status_label:
						if hovered_server_button == "MAIN_PC_MONITOR":
							status_label.text = "Press [E] to Open Web Browser"
							status_label.modulate = Color.GREEN
						else:
							status_label.text = "Stand in front of Monitor Screen to verify Web Browser connection"
							status_label.modulate = Color(0.8, 0.8, 0.8)

		if is_coc4_6:
			var sp = get_node_or_null("UI/StatusPanel")
			if sp: sp.visible = true
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label

			# Clear all bottom action hint panels to prevent 3D prompt overlaps
			var action_panel = get_node_or_null("UI/ActionPanel")
			if action_panel and "visible" in action_panel: action_panel.visible = false
			var action_label = get_node_or_null("UI/ActionPanel/ActionLabel") as Label
			if not action_label: action_label = get_node_or_null("UI/ActionLabel") as Label
			if action_label: action_label.text = ""
			var interact_lbl = get_node_or_null("UI/InteractLabel") as Label
			if interact_lbl: interact_lbl.text = ""

			if _coc4_6_tasks_status[4]:
				if status_label: status_label.text = ""
			elif _hovered_coc4_6_usb_desk and not _coc4_6_usb_picked_up:
				if status_label:
					status_label.text = "Press [E] to Pick up Recovery USB Drive"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif _hovered_coc4_6_usb_pc and _coc4_6_usb_picked_up and not _coc4_6_usb_inserted:
				if status_label:
					status_label.text = "Press [E] to Insert Recovery USB into Main PC"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif _hovered_coc4_6_ups_power:
				if status_label:
					if not ups_main_power_on:
						status_label.text = "Press [E] to Turn ON UPS Main Power Switch"
						status_label.modulate = Color(0.3, 0.9, 1.0)
					else:
						status_label.text = "Press [E] to Turn OFF UPS Main Power Switch"
						status_label.modulate = Color(0.8, 0.8, 0.8)
			elif _hovered_coc4_6_power_btn and _coc4_6_usb_inserted and ups_main_power_on and not _coc4_6_pc_powered_on:
				if status_label:
					status_label.text = "Press [E] to Power ON Main PC"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif _hovered_coc4_6_monitor and _coc4_6_pc_powered_on:
				if status_label:
					status_label.text = "Press [E] to Interact with Monitor Screen"
					status_label.modulate = Color.GREEN
			else:
				if status_label:
					if not _coc4_6_usb_picked_up:
						status_label.text = "Pick up Recovery USB Drive from desk"
					elif not _coc4_6_usb_inserted:
						status_label.text = "Aim at PC USB port and press [E] to insert"
					elif not ups_main_power_on:
						status_label.text = "Turn ON UPS Main Power Switch"
					elif not _coc4_6_pc_powered_on:
						status_label.text = "Power ON Main PC"
					elif not _coc4_6_tasks_status[4]:
						status_label.text = "Interact with Monitor Screen"
					status_label.modulate = Color(0.8, 0.8, 0.8)
		if is_coc4_4:
			var sp = get_node_or_null("UI/StatusPanel")
			if sp: sp.visible = true
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			if is_coc4_4:
				if _hovered_side_panel and not _coc4_4_tasks_status[1]:
					status_label.text = "Press [E] to Remove Side Panel"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif _coc4_4_tasks_status[2] and not _coc4_4_tasks_status[3] and _hovered_case_for_reinstall:
					status_label.text = "Press [E] to Reinstall Side Panel"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif _hovered_cleaning_tool != "":
					status_label.text = "Press [E] to Pick Up " + _hovered_cleaning_tool.replace("_", " ")
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif not _coc4_4_tasks_status[0] and is_looking_at_power_cable and not _power_cable_interacted:
					status_label.text = "Press [E] to Unplug Power Cable"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif _coc4_4_tasks_status[3] and not _coc4_4_power_reconnected and is_looking_at_power_cable:
					status_label.text = "Press [E] to Reconnect Power Cable"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif _coc4_4_tasks_status[3] and not _coc4_4_power_reconnected and (hovered_server_button in ["POWER_BUTTON_UPS_Main", "POWER_BUTTON_UPS2", "POWER_BUTTON_UPS1"]):
					status_label.text = "Reconnect the PC power cable first before turning on UPS2!"
					status_label.modulate = Color.RED
				elif _coc4_4_tasks_status[3] and _coc4_4_power_reconnected and not ups_main_power_on and (hovered_server_button in ["POWER_BUTTON_UPS_Main", "POWER_BUTTON_UPS2", "POWER_BUTTON_UPS1"]):
					status_label.text = "Press [E] to Turn ON UPS2"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				elif _coc4_4_tasks_status[3] and _coc4_4_power_reconnected and not ups_main_power_on and (hovered_server_button in ["POWER_BUTTON_MAIN_PC", "PC_2_POWER_BUTTON", "AssemblyArea/Power_Button_Main_PC"]):
					status_label.text = "Power ON UPS2 first!"
					status_label.modulate = Color.RED
				elif _coc4_4_tasks_status[3] and _coc4_4_power_reconnected and ups_main_power_on and not _coc4_4_tasks_status[4]:
					status_label.text = "Press [E] to Power ON Main PC"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif hovered_server_button == "" and not is_coc4_5:
				if not is_looking_at_power_cable and _hovered_cleaning_tool == "" and not _hovered_side_panel and not _hovered_case_for_reinstall:
					status_label.text = ""
			elif hovered_server_button == "MAIN_PC_MONITOR":
				if Global.is_pc_power_on:
					status_label.text = "Press [E] to Interact with Monitor Screen"
					status_label.modulate = Color.GREEN
				else:
					status_label.text = ""
			elif is_coc3_1 and hovered_server_button in ["PC1_LAN_CABLE_INSERT", "LANCABLE_INSERT_TO_PC1"]:
				if hovered_server_button == "PC1_LAN_CABLE_INSERT":
					if not connected_pc1_side:
						status_label.text = "Press [E] to Connect LAN Cable to PC 1"
						status_label.modulate = Color(0.3, 0.9, 1.0)
					else:
						status_label.text = "PC 1 LAN Port Connected"
						status_label.modulate = Color.GREEN
				elif hovered_server_button == "LANCABLE_INSERT_TO_PC1":
					if not connected_pc1_side:
						status_label.text = "Connect LAN Cable to PC 1 first!"
						status_label.modulate = Color.RED
					elif not inserted_switch_pc1:
						status_label.text = "Press [E] to Connect LAN Cable to Server Switch"
						status_label.modulate = Color(0.3, 0.9, 1.0)
					else:
						status_label.text = "Server Switch Port Connected"
						status_label.modulate = Color.GREEN
			elif is_coc3_1 and hovered_server_button == "SERVER_POWER_BUTTON":
				if server_switch_power_on:
					status_label.text = "Server Switch is turned ON"
					status_label.modulate = Color.GREEN
				else:
					if not inserted_switch_pc1:
						status_label.text = "Connect LAN Cable to Server Switch first!"
						status_label.modulate = Color.RED
					else:
						status_label.text = "Press [E] to Power ON Server Switch"
						status_label.modulate = Color(0.3, 0.9, 1.0)
			elif is_coc3_1 and hovered_server_button in ["POWER_BUTTON_UPS1", "UPS1"]:
				if not server_switch_power_on:
					status_label.text = "Turn ON Server Switch first!"
					status_label.modulate = Color.RED
				elif not ups1_power_on:
					status_label.text = "Press [E] to Power ON UPS 1"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				else:
					status_label.text = "UPS 1 is turned ON"
					status_label.modulate = Color.GREEN
			elif is_coc3_1 and hovered_server_button in ["PC_1_POWER_BUTTON", "POWER_BUTTON_PC1", "PC1_POWER_BUTTON"]:
				if not server_switch_power_on:
					status_label.text = "Turn ON Server Switch first!"
					status_label.modulate = Color.RED
				elif not ups1_power_on:
					status_label.text = "Turn ON UPS 1 first!"
					status_label.modulate = Color.RED
				elif not _get_pc_power(1):
					status_label.text = "Press [E] to Power ON PC 1"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				else:
					status_label.text = "PC 1 is turned ON"
					status_label.modulate = Color.GREEN
			elif is_coc3_1 and hovered_server_button == "PC_1_SCREEN":
				if _get_pc_power(1):
					status_label.text = "Press [E] to Access PC 1 Screen"
					status_label.modulate = Color.GREEN
				else:
					status_label.text = "PC 1 must be turned on first!"
					status_label.modulate = Color.RED
			elif hovered_server_button in ["LANCABLE_INSERT_TO_PC1", "PC1_LAN_CABLE_INSERT"]:
				status_label.text = "Press [E] to Connect RJ45 LAN Cable" if not connected_cable_pc1 else "LAN Cable Connected"
				status_label.modulate = Color(0.3, 0.9, 1.0)
			elif hovered_server_button == "POWER_BUTTON_UPS2":
				var ups2_on = _get_ups_power(2)
				if not ups2_on:
					status_label.text = "Press [E] to Power ON UPS2"
					status_label.modulate = Color(0.3, 0.9, 1.0)
				else:
					status_label.text = "Press [E] to Power OFF UPS2"
					status_label.modulate = Color(0.8, 0.8, 0.8)
			elif hovered_server_button == "PC_2_POWER_BUTTON":
				var pc2_on = _get_pc_power(2)
				var ups2_on = _get_ups_power(2)
				if not pc2_on:
					if ups2_on:
						status_label.text = "Press [E] to Power ON PC 2"
						status_label.modulate = Color(0.3, 0.9, 1.0)
					else:
						status_label.text = "Power ON UPS2 first!"
						status_label.modulate = Color.RED
				else:
					status_label.text = "Press [E] to Power OFF PC 2"
					status_label.modulate = Color(0.8, 0.8, 0.8)
			elif hovered_server_button == "PC_2_SCREEN":
				var pc2_on = _get_pc_power(2)
				if pc2_on:
					status_label.text = "Press [E] to Access Screen"
					status_label.modulate = Color.GREEN
				else:
					status_label.text = "PC 2 must be turned on first"
					status_label.modulate = Color.RED

	if is_coc1_1:
		_process_coc1_1_disassembly_raycast()
	elif not is_coc2_3 and not is_coc3_1 and not is_coc3_5 and not is_coc4_1 and not is_coc4_2 and not is_coc4_3 and not is_coc4_4 and not is_coc4_5:
		# Ensure monitor interaction is always responsive in COC 1.2 / 1.3
		if not is_assembly_mode and player_camera:
			var monitor_node = get_node_or_null("AssemblyArea/Monitor_Screen_Main_PC")
			if not monitor_node: monitor_node = get_node_or_null("Monitor_Screen_Main_PC")
			if monitor_node:
				var cam_pos = player_camera.global_position
				var cam_forward = -player_camera.global_transform.basis.z.normalized()
				var dist = cam_pos.distance_to(monitor_node.global_position)
				if dist < 6.0:
					var to_target = (monitor_node.global_position - cam_pos).normalized()
					var dot = cam_forward.dot(to_target)
					if dot > 0.75 and hovered_server_button == "":
						hovered_server_button = "MAIN_PC_MONITOR"
						var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
						if status_label:
							if Global.is_pc_power_on:
								status_label.text = "Press [E] to Interact with Monitor Screen"
								status_label.modulate = Color.GREEN
							else:
								status_label.text = "Turn on the PC power button first!"
								status_label.modulate = Color.RED

func _setup_power_cable_colliders() -> void:
	var power_cable_area = get_node_or_null("AssemblyArea/PowerCable_Plug_Area")
	if not power_cable_area:
		return
	_ensure_area_colliders_recursive(power_cable_area)

func _ensure_area_colliders_recursive(node: Node) -> void:
	if node is Area3D:
		var has_col = false
		for c in node.get_children():
			if c is CollisionShape3D or c is CollisionPolygon3D:
				has_col = true
				break
		if not has_col:
			var col_shape = CollisionShape3D.new()
			var box = BoxShape3D.new()
			var aabb = _get_aabb_recursive(node)
			var size = aabb.size
			if size.x < 0.2: size.x = 0.4
			if size.y < 0.2: size.y = 0.4
			if size.z < 0.2: size.z = 0.4
			box.size = size
			col_shape.shape = box
			col_shape.position = aabb.get_center()
			node.add_child(col_shape)
	for child in node.get_children():
		_ensure_area_colliders_recursive(child)

func _process_power_cable_raycast() -> void:
	if not player_camera:
		is_looking_at_power_cable = false
		_hovered_side_panel = false
		_hovered_case_for_reinstall = false
		_hovered_cleaning_tool = ""
		return

	if not is_coc4_4 and not is_coc1_1 and _power_cable_interacted:
		is_looking_at_power_cable = false
		return

	var vp = get_viewport()
	if not vp:
		is_looking_at_power_cable = false
		_hovered_side_panel = false
		_hovered_case_for_reinstall = false
		_hovered_cleaning_tool = ""
		return

	_hovered_side_panel = false
	_hovered_case_for_reinstall = false
	_hovered_cleaning_tool = ""
	_is_aiming_at_dirt_target = false
	_hovered_dirt_area_name = ""
	if is_coc4_5:
		_hovered_coc4_5_router_power = false
		_hovered_coc4_5_pc_socket = false
		_hovered_coc4_5_router_socket = false

	var center_pos = vp.get_visible_rect().size * 0.5
	var from = player_camera.project_ray_origin(center_pos)
	var to = from + player_camera.project_ray_normal(center_pos) * 8.0

	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	query.collide_with_bodies = true
	query.collision_mask = 0xFFFFFFFF

	var space_state = get_world_3d().direct_space_state
	var result = space_state.intersect_ray(query)

	if is_coc1_1:
		hovered_server_button = ""
		_coc1_1_targeted_cable_type = ""
		var status_bar = get_node_or_null("UI/StatusPanel/StatusLabel") as Label

		# Dedicated Phase 4 (Cable Reconnection) handling: check proximity and physics raycast directly
		if _coc1_1_phase == 4:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()

			# 1. VGA Cable Reconnection Check (Physics Raycast or Proximity Fallback)
			var is_vga_aimed = false
			if not _coc1_1_vga_reconnected:
				if result and result.has("collider") and result["collider"]:
					var col = result["collider"] as Node
					var h_name = col.name.to_lower()
					var h_path = str(col.get_path()).to_lower()
					if "vga" in h_name or "vga" in h_path or "remove_vga_cable" in h_name:
						is_vga_aimed = true

				if not is_vga_aimed:
					var vga_target = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
					if not vga_target: vga_target = find_child("Remove_Vga_Cable", true, false)
					if not vga_target: vga_target = find_child("Vga_Cable1", true, false)
					if vga_target and cam_pos.distance_to(vga_target.global_position) < 8.0:
						var to_t = (vga_target.global_position - cam_pos).normalized()
						if cam_forward.dot(to_t) > 0.35:
							is_vga_aimed = true

			# 2. Power Plug Reconnection Check (Physics Raycast or Proximity Fallback)
			var is_plug_aimed = false
			if not _coc1_1_power_reconnected:
				if result and result.has("collider") and result["collider"]:
					var col = result["collider"] as Node
					var h_name = col.name.to_lower()
					var h_path = str(col.get_path()).to_lower()
					if "power" in h_name or "plug" in h_name or "remove_plug_cable" in h_name or "clip" in h_name:
						is_plug_aimed = true

				if not is_plug_aimed:
					var plug_target = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
					if not plug_target: plug_target = find_child("Remove_Plug_Cable", true, false)
					if plug_target and cam_pos.distance_to(plug_target.global_position) < 8.0:
						var to_t = (plug_target.global_position - cam_pos).normalized()
						if cam_forward.dot(to_t) > 0.35:
							is_plug_aimed = true

			var is_interact_pressed_p4 = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)

			if is_vga_aimed:
				if status_bar:
					status_bar.text = "Press [E] to reconnect VGA Cable"
					status_bar.visible = true
					status_bar.modulate = Color(0.3, 0.9, 1.0)
				if is_interact_pressed_p4:
					_coc1_1_vga_reconnected = true
					var vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
					if not vga_node: vga_node = find_child("Vga_Cable", true, false)
					if vga_node:
						_set_node_tree_visible_recursive(vga_node, true)
						_enable_hierarchy_recursive(vga_node)

					var remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
					if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
					if remove_vga:
						_set_node_tree_visible_recursive(remove_vga, true)
						_enable_hierarchy_recursive(remove_vga)

					for sub_name in ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]:
						var sub_node = get_node_or_null("AssemblyArea/" + sub_name)
						if not sub_node: sub_node = find_child(sub_name, true, false)
						if sub_node:
							_set_node_tree_visible_recursive(sub_node, true)
							_enable_hierarchy_recursive(sub_node)

					_setup_box_clipping_shader("none")
					if _coc1_1_power_reconnected:
						var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
						if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
						if elem_mesh: elem_mesh.material_override = null
						_coc1_1_phase = 5
						get_tree().create_timer(2.0).timeout.connect(func():
							_show_coc1_1_completion_popup()
						)

					Global.play_click()
					_update_task_tracker_coc1_1()
					_refresh_checklist_items_unified_active()
				return

			elif is_plug_aimed:
				if status_bar:
					status_bar.text = "Press [E] to plug in Power Plug"
					status_bar.visible = true
					status_bar.modulate = Color(0.3, 0.9, 1.0)
				if is_interact_pressed_p4:
					_coc1_1_power_reconnected = true
					var plug_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
					if not plug_node: plug_node = find_child("Remove_Plug_Cable", true, false)
					if plug_node:
						_set_node_tree_visible_recursive(plug_node, true)
						_enable_hierarchy_recursive(plug_node)

					for i in range(1, 7):
						var cname = "Cable_Clip_Box" if i == 1 else "Cable_Clip_Box" + str(i)
						var clip = get_node_or_null("AssemblyArea/" + cname)
						if not clip: clip = find_child(cname, true, false)
						if clip:
							_set_node_tree_visible_recursive(clip, true)
							_enable_hierarchy_recursive(clip)

					var sc_node = get_node_or_null("ServerCables")
					if not sc_node: sc_node = find_child("ServerCables", true, false)
					if sc_node:
						var m1_node = sc_node.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
						if m1_node: _set_node_tree_visible_recursive(m1_node, true)
						var m2_node = sc_node.get_node_or_null("PLUG2_UPS_Main_Cable_Mesh")
						if m2_node: _set_node_tree_visible_recursive(m2_node, true)

					_setup_box_clipping_shader("none")
					if _coc1_1_vga_reconnected:
						var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
						if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
						if elem_mesh: elem_mesh.material_override = null
						_coc1_1_phase = 5
						get_tree().create_timer(2.0).timeout.connect(func():
							_show_coc1_1_completion_popup()
						)

					Global.play_click()
					_update_task_tracker_coc1_1()
					_refresh_checklist_items_unified_active()
				return

			else:
				# Show clean objective guidance when looking away during Phase 4
				if status_bar:
					if not _coc1_1_vga_reconnected and not _coc1_1_power_reconnected:
						status_bar.text = "Reconnect VGA Cable and Power Plug to finish."
					elif not _coc1_1_vga_reconnected:
						status_bar.text = "Reconnect VGA Cable to finish."
					elif not _coc1_1_power_reconnected:
						status_bar.text = "Plug in Power Plug to finish."
					status_bar.visible = true
					status_bar.modulate = Color(1.0, 0.85, 0.2)
				return

		# If seated in Disassembly (Phase 2) or Reassembly (Phase 3), let assembly mode handle raycasts!
		if _coc1_1_phase in [2, 3] and is_assembly_mode:
			return

		var hit_chair = false
		var hit_power = false
		var hit_vga = false

		if result and result.has("collider") and result["collider"]:
			var hit_collider = result["collider"] as Node
			var hit_name = hit_collider.name
			var hit_path = str(hit_collider.get_path())
			var c_lower = hit_name.to_lower()
			var p_lower = hit_collider.get_parent().name.to_lower() if hit_collider.get_parent() else ""
			var path_lower = hit_path.to_lower()

			if "hay cher" in c_lower or "hay cher" in p_lower or "hay cher" in path_lower or "chair" in c_lower or "chair" in p_lower or "chair" in path_lower or "cher" in c_lower or "cher" in p_lower or "seat" in c_lower or "bench" in c_lower:
				hit_chair = true
			elif "remove_plug_cable" in hit_name or "remove_plug_cable" in hit_path or "cable_clip" in hit_name or "cable_clip" in hit_path or "clip" in c_lower or "power" in c_lower or "plug" in c_lower:
				hit_power = true
			elif "remove_vga_cable" in hit_name or "remove_vga_cable" in hit_path or "vga_cable" in hit_name or "vga_cable" in hit_path or "vga" in c_lower:
				hit_vga = true

		# Proximity fallback for power cable if not hit by direct raycast
		if not hit_power and not _coc1_1_power_unplugged and player_camera:
			var plug_check = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
			if not plug_check: plug_check = find_child("Remove_Plug_Cable", true, false)
			if not plug_check: plug_check = find_child("Cable_Clip_Box", true, false)
			if plug_check:
				var c_pos = player_camera.global_position
				var c_fwd = -player_camera.global_transform.basis.z.normalized()
				if c_pos.distance_to(plug_check.global_position) < 8.0:
					if c_fwd.dot((plug_check.global_position - c_pos).normalized()) > 0.35:
						hit_power = true

		var power_unplugged = _coc1_1_power_unplugged
		var vga_unplugged = _coc1_1_vga_disconnected
		var can_sit_chair = power_unplugged and vga_unplugged
		var is_interact_pressed = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)

		if hit_chair:
			if _coc1_1_phase >= 4:
				if status_bar: status_bar.text = ""
				return
			elif can_sit_chair:
				if status_bar:
					status_bar.text = "Press [E] to sit on Assembly Chair"
					status_bar.visible = true
					status_bar.modulate = Color(0.3, 0.9, 1.0)
				if is_interact_pressed:
					_coc1_1_phase = 2
					enter_assembly_mode()
					Global.play_click()
					if status_bar: status_bar.text = ""
					_update_task_tracker_coc1_1()
					_refresh_checklist_items_unified_active()
				return
			else:
				if status_bar:
					status_bar.text = "Unplug Power Cable and VGA Cable first before servicing PC!"
					status_bar.visible = true
					status_bar.modulate = Color(1.0, 0.4, 0.4)
				return

		# STEP 1: POWER CABLE CHECK (Must be unplugged FIRST)
		if hit_power and not power_unplugged:
			if status_bar:
				status_bar.text = "Press [E] to Unplug Power Cable"
				status_bar.visible = true
				status_bar.modulate = Color(0.3, 0.9, 1.0)
			if is_interact_pressed:
				_coc1_1_power_unplugged = true
				_setup_box_clipping_shader("power")

				var plug_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
				if not plug_node: plug_node = find_child("Remove_Plug_Cable", true, false)
				if plug_node:
					_set_node_tree_visible_recursive(plug_node, false)
					_disable_hierarchy_recursive(plug_node)

				for i in range(1, 7):
					var cname = "Cable_Clip_Box" if i == 1 else "Cable_Clip_Box" + str(i)
					var clip = get_node_or_null("AssemblyArea/" + cname)
					if not clip: clip = find_child(cname, true, false)
					if clip:
						_set_node_tree_visible_recursive(clip, false)
						_disable_hierarchy_recursive(clip)

				var sc_node = get_node_or_null("ServerCables")
				if not sc_node: sc_node = find_child("ServerCables", true, false)
				if sc_node:
					var m_node = sc_node.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
					if m_node: _set_node_tree_visible_recursive(m_node, false)

				if _coc1_1_power_unplugged and _coc1_1_vga_disconnected:
					_coc1_1_phase = 1

				Global.play_click()
				_update_task_tracker_coc1_1()
				_refresh_checklist_items_unified_active()
			return

		# STEP 2 & 3: VGA CABLE CHECK (Locked until Power Cable is unplugged)
		if hit_vga:
			if not power_unplugged:
				if status_bar:
					status_bar.text = "Unplug Power Cable first before disconnecting VGA Cable!"
					status_bar.visible = true
					status_bar.modulate = Color(1.0, 0.4, 0.4)
				return
			elif not vga_unplugged:
				if status_bar:
					status_bar.text = "Press [E] to Disconnect VGA Cable"
					status_bar.visible = true
					status_bar.modulate = Color(0.3, 0.9, 1.0)
				if is_interact_pressed:
					_coc1_1_vga_disconnected = true
					_setup_box_clipping_shader("vga")

					var remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
					if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
					if remove_vga:
						_set_node_tree_visible_recursive(remove_vga, false)
						_disable_hierarchy_recursive(remove_vga)

					for sub_name in ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]:
						var sub_node = get_node_or_null("AssemblyArea/" + sub_name)
						if not sub_node: sub_node = find_child(sub_name, true, false)
						if sub_node:
							_set_node_tree_visible_recursive(sub_node, false)
							_disable_hierarchy_recursive(sub_node)

					var vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
					if not vga_node: vga_node = find_child("Vga_Cable", true, false)
					if vga_node:
						_set_node_tree_visible_recursive(vga_node, false)
						_disable_hierarchy_recursive(vga_node)

					if _coc1_1_power_unplugged and _coc1_1_vga_disconnected:
						_coc1_1_phase = 1

					Global.play_click()
					_update_task_tracker_coc1_1()
					_refresh_checklist_items_unified_active()
				return

		# Default status guidance when looking away from interactables
		if status_bar:
			if _coc1_1_phase == 0:
				if not power_unplugged:
					status_bar.text = "Unplug Power Cable first before servicing PC!"
				else:
					status_bar.text = "Disconnect VGA Cable before servicing PC!"
				status_bar.visible = true
				status_bar.modulate = Color(1.0, 0.85, 0.2)
			elif _coc1_1_phase == 1:
				status_bar.text = "Sit on the Assembly Chair to begin servicing PC."
				status_bar.visible = true
				status_bar.modulate = Color(1.0, 0.85, 0.2)
		return

	if is_coc4_6:
		_hovered_coc4_6_usb_desk = false
		_hovered_coc4_6_usb_pc = false
		_hovered_coc4_6_ups_power = false
		_hovered_coc4_6_power_btn = false
		_hovered_coc4_6_monitor = false

		if result and result.has("collider"):
			var col = result["collider"] as Node
			if col:
				var c_lower = col.name.to_lower()

				# Stage 1: Pick up Recovery USB Drive from desk
				if not _coc4_6_usb_picked_up:
					var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
					if not usb_desk: usb_desk = find_child("USB_Desk", true, false)
					if (usb_desk and (col == usb_desk or usb_desk.is_ancestor_of(col))) or c_lower.contains("usb_desk"):
						_hovered_coc4_6_usb_desk = true
						hovered_server_button = "USB_DESK"
						return

				# Stage 2: Insert Recovery USB into Main PC
				elif not _coc4_6_usb_inserted:
					var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
					if not usb_pc: usb_pc = find_child("USB_PC", true, false)
					if (usb_pc and (col == usb_pc or usb_pc.is_ancestor_of(col))) or c_lower.contains("usb_pc"):
						_hovered_coc4_6_usb_pc = true
						hovered_server_button = "USB_PC"
						return

				# Stage 3: Turn ON UPS Main Power Switch
				elif not ups_main_power_on:
					var ups_btn = get_node_or_null("UPS_Main/POWER_BUTTON_UPS2")
					if not ups_btn: ups_btn = get_node_or_null("UPS_Main/POWER_BUTTON_UPS_Main")
					if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS2", true, false)
					if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS_Main", true, false)
					if (ups_btn and (col == ups_btn or ups_btn.is_ancestor_of(col))) or c_lower.contains("power_button_ups"):
						_hovered_coc4_6_ups_power = true
						hovered_server_button = "POWER_BUTTON_UPS_Main"
						return

				# Stage 4: Power ON Main PC
				elif not _coc4_6_pc_powered_on:
					var pwr_btn = get_node_or_null("AssemblyArea/Power_Button_Main_PC")
					if not pwr_btn: pwr_btn = find_child("Power_Button_Main_PC", true, false)
					if (pwr_btn and (col == pwr_btn or pwr_btn.is_ancestor_of(col))) or c_lower.contains("power_button_main_pc") or c_lower.contains("powerbutton"):
						_hovered_coc4_6_power_btn = true
						hovered_server_button = "POWER_BUTTON_MAIN_PC"
						return

				# Stage 5: Interact with Monitor Screen
				elif not _coc4_6_tasks_status[4]:
					var mon = get_node_or_null("AssemblyArea/Monitor_Screen_Main_PC")
					if not mon: mon = find_child("Monitor_Screen_Main_PC", true, false)
					if (mon and (col == mon or mon.is_ancestor_of(col))) or c_lower.contains("monitor"):
						if _is_player_facing_monitor_front():
							_hovered_coc4_6_monitor = true
							hovered_server_button = "MAIN_PC_MONITOR"
							return

		# Fallback proximity check for Quest 4.6 targets (Stage 3 UPS_Main only)
		if player_camera and _coc4_6_usb_inserted and not ups_main_power_on:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()

			if not _hovered_coc4_6_ups_power:
				var ups_btn = get_node_or_null("UPS_Main/POWER_BUTTON_UPS2")
				if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS_Main", true, false)
				if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS2", true, false)
				if ups_btn:
					var dist = cam_pos.distance_to(ups_btn.global_position)
					if dist < 6.0:
						var to_target = (ups_btn.global_position - cam_pos).normalized()
						if cam_forward.dot(to_target) > 0.40:
							_hovered_coc4_6_ups_power = true
							hovered_server_button = "POWER_BUTTON_UPS_Main"
							return

	if result and result.has("collider"):
		var col = result["collider"]
		if result.has("position"):
			_dirt_raycast_hit_pos = result["position"]
		if col:
			# Check direct raycast collision strictly for Interact_Power_Router/Power_Cycle_Router/CollisionShape3D in COC 4.5 Task 2
			if is_coc4_5 and _coc4_5_tasks_status[0] and not _coc4_5_tasks_status[1]:
				var pwr_target = _get_interact_power_router_node()
				var col_node = col as Node
				if col_node and pwr_target and (col_node == pwr_target or pwr_target.is_ancestor_of(col_node) or col_node.is_ancestor_of(pwr_target)):
					_hovered_coc4_5_router_power = true
				elif col_node and (col_node.name == "Power_Cycle_Router" or col_node.name == "Interact_Power_Router"):
					_hovered_coc4_5_router_power = true
			# Check 5S Cleaning & Side Panel targeting for COC 4.4
			if is_coc4_4:
				var c_lower = col.name.to_lower()
				var dirt_target_node: Node = col
				
				# Traverse upwards if hit object is a child/sub-node under Dirt_PC_Case
				var curr = col
				while curr and curr != get_tree().root:
					var p = curr.get_parent()
					if p and p.name == "Dirt_PC_Case":
						dirt_target_node = curr
						break
					if curr.is_in_group("dirt_target") or curr.name.contains("Dirt") or curr.name.to_lower().contains("dirt"):
						dirt_target_node = curr
						break
					curr = p

				var dt_name = dirt_target_node.name
				var dt_lower = dt_name.to_lower()
				var p_node = dirt_target_node.get_parent()

				if (p_node and p_node.name == "Dirt_PC_Case") or dirt_target_node.is_in_group("dirt_target") or dt_lower.contains("dirt") or dt_lower.contains("motherboard") or dt_lower.contains("cpu") or dt_lower.contains("psu") or dt_lower.contains("hhd") or dt_lower.contains("case") or c_lower.begins_with("@area3d"):
					_is_aiming_at_dirt_target = true
					_hovered_dirt_area_name = dt_name
				else:
					_hovered_dirt_area_name = col.name

				if _coc4_4_tasks_status[0] and not _coc4_4_tasks_status[1]:
					var side_area = get_node_or_null("AssemblyArea/Side_Panel")
					if not side_area: side_area = find_child("Side_Panel", true, false)
					if (side_area and (col == side_area or side_area.is_ancestor_of(col))) or c_lower.contains("side_panel") or c_lower.contains("sidepanel") or c_lower.contains("casepanel"):
						_hovered_side_panel = true
						_hovered_case_for_reinstall = false
						_hovered_cleaning_tool = ""
						is_looking_at_power_cable = false
						hovered_server_button = ""
						return

				if _coc4_4_tasks_status[3]:
					if c_lower.contains("ups") or c_lower.contains("power_button_ups") or c_lower.contains("power_button_ups2"):
						hovered_server_button = "POWER_BUTTON_UPS_Main"
						return
					elif c_lower.contains("power_button_main_pc") or c_lower.contains("power button") or c_lower.contains("powerbutton"):
						hovered_server_button = "POWER_BUTTON_MAIN_PC"
						return

				if _coc4_4_tasks_status[2] and not _coc4_4_tasks_status[3]:
					if c_lower.contains("elementosestaticos") or c_lower.contains("case") or c_lower.contains("sketchfab") or c_lower.contains("dirt") or col.name.contains("Dirt") or col.is_in_group("dirt_target"):
						_hovered_case_for_reinstall = true
						return

				for t_name in ["Air_Sprayer", "Brush2", "Brush", "Cleaning_Spray", "Microfiber_Cloth"]:
					if c_lower.contains(t_name.to_lower()):
						_hovered_cleaning_tool = "Brush2" if t_name.to_lower().contains("brush") else t_name
						return

			var remove_cable_area = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
			if not remove_cable_area: remove_cable_area = find_child("Remove_Plug_Cable", true, false)
			if remove_cable_area and (col == remove_cable_area or remove_cable_area.is_ancestor_of(col) or col.name.to_lower().contains("remove_plug_cable")):
				is_looking_at_power_cable = true
				return
			var power_cable_area = get_node_or_null("AssemblyArea/PowerCable_Plug_Area")
			if power_cable_area and (col == power_cable_area or power_cable_area.is_ancestor_of(col)):
				is_looking_at_power_cable = true
				return
			for b_name in ["Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4", "Cable_Clip_Box5", "Cable_Clip_Box6"]:
				var box_node = get_node_or_null(b_name)
				if not box_node: box_node = get_node_or_null("AssemblyArea/" + b_name)
				if not box_node: box_node = find_child(b_name, true, false)
				if box_node and (col == box_node or box_node.is_ancestor_of(col)):
					is_looking_at_power_cable = true
					return

	# Direct proximity & orientation fallback check for Task 2 Side Panel Removal
	if is_coc4_4 and _coc4_4_tasks_status[0] and not _coc4_4_tasks_status[1]:
		var side_target = get_node_or_null("AssemblyArea/Side_Panel")
		if not side_target: side_target = find_child("Side_Panel", true, false)
		if not side_target: side_target = get_node_or_null("AssemblyArea/CasePanel")
		if not side_target: side_target = find_child("CasePanel", true, false)
		if side_target and player_camera:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()
			var target_pos = side_target.global_position
			var dist = cam_pos.distance_to(target_pos)
			if dist < 5.0:
				var to_target = (target_pos - cam_pos).normalized()
				if cam_forward.dot(to_target) > 0.40:
					_hovered_side_panel = true
					_hovered_case_for_reinstall = false
					_hovered_cleaning_tool = ""
					is_looking_at_power_cable = false
					hovered_server_button = ""
					return

	# Direct proximity & orientation fallback check for Task 4 Case Reinstall
	if is_coc4_4 and _coc4_4_tasks_status[2] and not _coc4_4_tasks_status[3]:
		var case_target = find_child("Dirt_PC_Case", true, false)
		if not case_target: case_target = find_child("ElementosEstaticos", true, false)
		if case_target and player_camera:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()
			var target_pos = case_target.global_position
			var dist = cam_pos.distance_to(target_pos)
			if dist < 6.0:
				var to_target = (target_pos - cam_pos).normalized()
				if cam_forward.dot(to_target) > 0.35:
					_hovered_case_for_reinstall = true
					return

	# Direct proximity & orientation fallback check for Task 5 UPS Main Power Button
	if is_coc4_4 and _coc4_4_tasks_status[3]:
		var ups_btn = find_child("POWER_BUTTON_UPS_Main", true, false)
		if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS2", true, false)
		if not ups_btn: ups_btn = find_child("POWER_BUTTON_UPS1", true, false)
		if ups_btn and player_camera:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()
			var target_pos = ups_btn.global_position
			var dist = cam_pos.distance_to(target_pos)
			if dist < 6.0:
				var to_target = (target_pos - cam_pos).normalized()
				if cam_forward.dot(to_target) > 0.40:
					hovered_server_button = "POWER_BUTTON_UPS_Main"
					return

	# Direct proximity & orientation fallback check for Task 5 Main PC Power Button
	if is_coc4_4 and _coc4_4_tasks_status[3] and ups_main_power_on and not _coc4_4_tasks_status[4]:
		var pc_btn = get_node_or_null("AssemblyArea/POWER_BUTTON_MAIN_PC")
		if not pc_btn: pc_btn = find_child("POWER_BUTTON_MAIN_PC", true, false)
		if pc_btn and player_camera:
			var cam_pos = player_camera.global_position
			var cam_forward = -player_camera.global_transform.basis.z.normalized()
			var target_pos = pc_btn.global_position
			var dist = cam_pos.distance_to(target_pos)
			if dist < 6.0:
				var to_target = (target_pos - cam_pos).normalized()
				if cam_forward.dot(to_target) > 0.40:
					hovered_server_button = "POWER_BUTTON_MAIN_PC"
					return

	var target_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
	if not target_node: target_node = get_node_or_null("AssemblyArea/PowerCable_Plug_Area")
	if not target_node: target_node = find_child("Remove_Plug_Cable", true, false)
	if not target_node: target_node = find_child("PowerCable_Plug_Area", true, false)
	if target_node and player_camera:
		var cam_pos = player_camera.global_position
		var cam_forward = -player_camera.global_transform.basis.z.normalized()
		var target_pos = target_node.global_position
		var dist = cam_pos.distance_to(target_pos)
		if dist < 8.0:
			var to_target = (target_pos - cam_pos).normalized()
			if cam_forward.dot(to_target) > 0.35:
				is_looking_at_power_cable = true
				return

	if false and is_coc1_1 and _coc1_1_phase == 4 and player_camera:
		var cam_pos = player_camera.global_position
		var cam_forward = -player_camera.global_transform.basis.z.normalized()
		var status_bar = get_node_or_null("UI/StatusPanel/StatusLabel") as Label

		# Proximity check for VGA Cable / Socket
		if not _coc1_1_vga_reconnected:
			var vga_target = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
			if not vga_target: vga_target = find_child("Remove_Vga_Cable", true, false)
			if not vga_target: vga_target = find_child("Vga_Cable1", true, false)
			if vga_target:
				var dist = cam_pos.distance_to(vga_target.global_position)
				if dist < 8.0:
					var to_target = (vga_target.global_position - cam_pos).normalized()
					if cam_forward.dot(to_target) > 0.35:
						if status_bar:
							status_bar.text = "Press [E] to reconnect VGA Cable"
							status_bar.visible = true
							status_bar.modulate = Color(0.3, 0.9, 1.0)
						var is_interact_pressed_p4_prox = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)
						if is_interact_pressed_p4_prox:
							_coc1_1_vga_reconnected = true
							var vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
							if not vga_node: vga_node = find_child("Vga_Cable", true, false)
							if vga_node:
								_set_node_tree_visible_recursive(vga_node, true)
								_enable_hierarchy_recursive(vga_node)

							var remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
							if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
							if remove_vga:
								_set_node_tree_visible_recursive(remove_vga, true)
								_enable_hierarchy_recursive(remove_vga)

							for sub_name in ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]:
								var sub_node = get_node_or_null("AssemblyArea/" + sub_name)
								if not sub_node: sub_node = find_child(sub_name, true, false)
								if sub_node:
									_set_node_tree_visible_recursive(sub_node, true)
									_enable_hierarchy_recursive(sub_node)

							if _coc1_1_power_reconnected:
								var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
								if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
								if elem_mesh: elem_mesh.material_override = null
								_coc1_1_phase = 5
								_show_coc1_1_completion_popup()
							else:
								_setup_box_clipping_shader("none")

							Global.play_click()
							if status_bar: status_bar.text = ""
							_update_task_tracker_coc1_1()
							_refresh_checklist_items_unified_active()
						return

		# Proximity check for Power Plug / Socket
		if not _coc1_1_power_reconnected:
			var plug_target = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
			if not plug_target: plug_target = find_child("Remove_Plug_Cable", true, false)
			if plug_target:
				var dist = cam_pos.distance_to(plug_target.global_position)
				if dist < 8.0:
					var to_target = (plug_target.global_position - cam_pos).normalized()
					if cam_forward.dot(to_target) > 0.35:
						if status_bar:
							status_bar.text = "Press [E] to plug in Power Plug"
							status_bar.visible = true
							status_bar.modulate = Color(0.3, 0.9, 1.0)
						var is_interact_pressed_p4_plug = (InputMap.has_action("interact") and Input.is_action_just_pressed("interact")) or Input.is_key_pressed(KEY_E)
						if is_interact_pressed_p4_plug:
							_coc1_1_power_reconnected = true
							var plug_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
							if not plug_node: plug_node = find_child("Remove_Plug_Cable", true, false)
							if plug_node:
								_set_node_tree_visible_recursive(plug_node, true)
								_enable_hierarchy_recursive(plug_node)

							for i in range(1, 7):
								var cname = "Cable_Clip_Box" if i == 1 else "Cable_Clip_Box" + str(i)
								var clip = get_node_or_null("AssemblyArea/" + cname)
								if not clip: clip = find_child(cname, true, false)
								if clip:
									_set_node_tree_visible_recursive(clip, true)
									_enable_hierarchy_recursive(clip)

							var sc_node = get_node_or_null("ServerCables")
							if not sc_node: sc_node = find_child("ServerCables", true, false)
							if sc_node:
								var m1_node = sc_node.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
								if m1_node: _set_node_tree_visible_recursive(m1_node, true)
								var m2_node = sc_node.get_node_or_null("PLUG2_UPS_Main_Cable_Mesh")
								if m2_node: _set_node_tree_visible_recursive(m2_node, true)

							if _coc1_1_vga_reconnected:
								var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
								if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
								if elem_mesh: elem_mesh.material_override = null
								_coc1_1_phase = 5
								_show_coc1_1_completion_popup()
							else:
								_setup_box_clipping_shader("none")

							Global.play_click()
							if status_bar: status_bar.text = ""
							_update_task_tracker_coc1_1()
							_refresh_checklist_items_unified_active()
						return

	is_looking_at_power_cable = false

func _interact_power_cable() -> void:
	print("[DEBUG] Power Cable unplugged/interacted!")
	_power_cable_interacted = true
	is_looking_at_power_cable = false

	# Play SFX
	Global.play_click()

	# Display Onscreen Notification Toast
	_show_coc4_4_notification("Power Cable Disconnected / Isolated")

	var power_cable_area = get_node_or_null("AssemblyArea/PowerCable_Plug_Area")
	if power_cable_area:
		power_cable_area.visible = false
		_disable_hierarchy_recursive(power_cable_area)

	var remove_cable_area = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
	if not remove_cable_area: remove_cable_area = find_child("Remove_Plug_Cable", true, false)
	if remove_cable_area:
		remove_cable_area.visible = false
		_disable_hierarchy_recursive(remove_cable_area)

	# If COC 4.4 or COC 1.1 is active, activate multi-box clipping shader for Cable_Clip_Box 1-6 & hide ONLY PLUG1_UPS_Main_Cable_Mesh
	if is_coc4_4 or is_coc1_1:
		var mode_type = "power"
		if is_coc1_1 and _coc1_1_vga_disconnected and _coc1_1_power_unplugged:
			mode_type = "all"
		elif is_coc1_1 and _coc1_1_vga_disconnected:
			mode_type = "vga"
		_setup_box_clipping_shader(mode_type)
		var set_node = get_node_or_null("Set")
		if not set_node: set_node = self
		var server_cables = set_node.get_node_or_null("ServerCables")
		if server_cables:
			var plug1 = server_cables.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
			if plug1 and "visible" in plug1:
				plug1.visible = false
			var plug2 = server_cables.get_node_or_null("PLUG2_UPS_Main_Cable_Mesh")
			if plug2 and "visible" in plug2:
				plug2.visible = true

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label and status_label.text == "Press [E] to Unplug Power Cable":
		status_label.text = ""

	# If COC 1.1 is active, mark power cable unplugged
	if is_coc1_1:
		_coc1_1_power_unplugged = true
		var status_label_1_1 = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label_1_1:
			status_label_1_1.text = "Power Cable Unplugged! Now aim at [VGA Cable] and press [E] to disconnect."
			status_label_1_1.modulate = Color(0.3, 0.9, 1.0)

	# If COC 4.4 is active, advance Task 1 -> Task 2
	if is_coc4_4 and not _coc4_4_tasks_status[0]:
		_coc4_4_tasks_status[0] = true
		_refresh_checklist_items_unified_active()

# ------------------------------------------------------------------------------
# 5S CLEANING GAMEPLAY MECHANICS (COC 4.4 TASK 3)
# ------------------------------------------------------------------------------
func _setup_5s_cleaning_viewmodel() -> void:
	if not player_camera: return
	if _viewmodel_node and is_instance_valid(_viewmodel_node): return

	_viewmodel_node = Node3D.new()
	_viewmodel_node.name = "CleaningViewmodelRoot"
	player_camera.add_child(_viewmodel_node)
	_viewmodel_node.position = Vector3(0.35, -0.35, -0.6)
	_viewmodel_node.rotation_degrees = Vector3(0, -90, 0)

	_viewmodel_mesh = MeshInstance3D.new()
	_viewmodel_mesh.name = "ToolMesh"
	_viewmodel_node.add_child(_viewmodel_mesh)

	# Particle Emitter
	_cleaning_particles = GPUParticles3D.new()
	_cleaning_particles.name = "ToolParticles"
	_cleaning_particles.emitting = false
	_cleaning_particles.amount = 24
	_cleaning_particles.lifetime = 0.5
	_cleaning_particles.one_shot = false
	_viewmodel_node.add_child(_cleaning_particles)
	_cleaning_particles.position = Vector3(0, 0.2, -0.3)

	var pmat = ParticleProcessMaterial.new()
	pmat.direction = Vector3(0, 0, -1)
	pmat.spread = 20.0
	pmat.initial_velocity_min = 3.0
	pmat.initial_velocity_max = 5.0
	pmat.gravity = Vector3(0, -1.0, 0)
	pmat.scale_min = 0.05
	pmat.scale_max = 0.12
	_cleaning_particles.process_material = pmat

	var p_draw_mesh = SphereMesh.new()
	p_draw_mesh.radius = 0.04
	p_draw_mesh.height = 0.08
	_cleaning_particles.draw_pass_1 = p_draw_mesh

func _pickup_cleaning_tool(tool_name: String) -> void:
	_setup_5s_cleaning_viewmodel()

	var friendly_name = tool_name.replace("_", " ")
	if tool_name == "Brush2": friendly_name = "Brush"

	if not _collected_tools.has(friendly_name):
		_collected_tools.append(friendly_name)

	# Instantly assign and set that tool as active/equipped
	_active_cleaning_tool = friendly_name
	
	# Calculate visual slot index (Slot 1 = Side Panel, Slots 2-5 = Collected tools in pickup order)
	if friendly_name == "Side Panel":
		_coc4_4_selected_hotbar_slot = 1
	else:
		var cleaning_collected: Array[String] = []
		for item in _collected_tools:
			if item != "Side Panel" and not cleaning_collected.has(item):
				cleaning_collected.append(item)
		var c_idx = cleaning_collected.find(friendly_name)
		if c_idx >= 0:
			_coc4_4_selected_hotbar_slot = c_idx + 2
		else:
			_coc4_4_selected_hotbar_slot = 0

	# Hide desk model of picked up tool
	_hide_desk_tool_model(tool_name)

	Global.play_click()

	# Instancing/Attaching exact 3D Model GLB Asset for Viewmodel
	for child in _viewmodel_node.get_children():
		if child.name != "ToolParticles":
			child.queue_free()

	var glb_path = ""
	if friendly_name == "Air Sprayer": glb_path = "res://assets/CLEANING TOOLS/Air_Sprayer.glb"
	elif friendly_name == "Brush": glb_path = "res://assets/CLEANING TOOLS/Brush.glb"
	elif friendly_name == "Cleaning Spray": glb_path = "res://assets/CLEANING TOOLS/Cleaning_Spray.glb"
	elif friendly_name == "Microfiber Cloth": glb_path = "res://assets/CLEANING TOOLS/Microfiber_Cloth.glb"

	var loaded_model: Node3D = null
	if glb_path != "" and ResourceLoader.exists(glb_path):
		var scene = load(glb_path) as PackedScene
		if scene:
			loaded_model = scene.instantiate() as Node3D

	if not loaded_model:
		var desk_node = find_child(tool_name, true, false)
		if not desk_node and (tool_name == "Brush" or tool_name == "Brush2"): desk_node = find_child("Brush2", true, false)
		if not desk_node and (tool_name == "Brush" or tool_name == "Brush2"): desk_node = find_child("Brush", true, false)
		if not desk_node and (friendly_name == "Side Panel" or tool_name == "Side_Panel"): desk_node = find_child("Side_Panel", true, false)
		if not desk_node and (friendly_name == "Side Panel" or tool_name == "Side_Panel"): desk_node = find_child("CasePanel", true, false)
		if desk_node:
			loaded_model = desk_node.duplicate() as Node3D
		elif friendly_name == "Side Panel" or tool_name == "Side_Panel":
			# Fallback 3D Side Panel viewmodel mesh
			var fallback_mesh = MeshInstance3D.new()
			var box = BoxMesh.new()
			box.size = Vector3(0.85, 0.70, 0.03)
			fallback_mesh.mesh = box
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color(0.12, 0.15, 0.18, 0.95)
			mat.metallic = 0.5
			mat.roughness = 0.3
			fallback_mesh.material_override = mat
			loaded_model = fallback_mesh

	if loaded_model:
		loaded_model.name = "ActiveViewModelModel"
		if "visible" in loaded_model: loaded_model.visible = true
		for c in loaded_model.get_children():
			if "visible" in c: c.visible = true
			if c is CollisionShape3D or c is CollisionPolygon3D: c.disabled = true
			if c is Area3D:
				c.monitoring = false
				c.monitorable = false

		_cleaning_anim_timer = 0.0

		if friendly_name == "Air Sprayer":
			loaded_model.position = Vector3(0.40, -0.05, 0.1)
			loaded_model.rotation_degrees = Vector3(0, 270, 0)
			loaded_model.scale = Vector3(0.08, 0.08, 0.08)
		elif friendly_name == "Brush":
			loaded_model.position = Vector3(0.15, 0.08, -0.05)
			loaded_model.rotation_degrees = Vector3(0, 180, 0)
			loaded_model.scale = Vector3(0.12, 0.12, 0.12)
		elif friendly_name == "Cleaning Spray":
			loaded_model.position = Vector3(0.18, 0.05, -0.05)
			loaded_model.rotation_degrees = Vector3(0, 270, 0)
			loaded_model.scale = Vector3(2.0, 2.0, 2.0)
		elif friendly_name == "Microfiber Cloth":
			loaded_model.position = Vector3(0.15, 0.06, -0.05)
			loaded_model.rotation_degrees = Vector3(15, 30, 0)
			loaded_model.scale = Vector3(0.70, 0.70, 0.70)
		elif friendly_name == "Side Panel":
			loaded_model.position = Vector3(0.30, -0.10, -0.2)
			loaded_model.rotation_degrees = Vector3(0, 90, 0)
			loaded_model.scale = Vector3(0.30, 0.30, 0.30)
		else:
			loaded_model.position = Vector3(0.15, 0.05, -0.05)
			loaded_model.rotation_degrees = Vector3(0, 90, 0)
			loaded_model.scale = Vector3(0.08, 0.08, 0.08)

		# Ensure all child meshes are explicitly visible
		var nodes_to_check = [loaded_model]
		while not nodes_to_check.is_empty():
			var n = nodes_to_check.pop_back()
			if "visible" in n: n.visible = true
			for child_n in n.get_children():
				nodes_to_check.append(child_n)

		_viewmodel_node.add_child(loaded_model)
		print("[VIEWMODEL COC 4.4] Successfully equipped 3D model for ", friendly_name, " from ", glb_path)

	_viewmodel_node.visible = true
	_cleaning_anim_timer = 0.0
	_update_cleaning_hotbar_ui()

func _equip_hotbar_slot(slot_idx: int) -> void:
	if not is_coc4_4: return
	
	# Determine item in the requested visual slot (1-5)
	var slots_display: Array[String] = ["Side Panel", "Empty", "Empty", "Empty", "Empty"]
	if not _coc4_4_cleaning_completed:
		var cleaning_tools_collected: Array[String] = []
		for item in _collected_tools:
			if item != "Side Panel" and not cleaning_tools_collected.has(item):
				cleaning_tools_collected.append(item)
		for idx in range(min(cleaning_tools_collected.size(), 4)):
			slots_display[idx + 1] = cleaning_tools_collected[idx]
	
	if slot_idx < 1 or slot_idx > 5:
		return
	
	var item_name = slots_display[slot_idx - 1]
	if item_name == "Empty":
		return

	if slot_idx == _coc4_4_selected_hotbar_slot and _active_cleaning_tool.to_lower() == item_name.to_lower():
		# Toggle unequip on same slot press
		_unequip_active_tool()
		return

	_coc4_4_selected_hotbar_slot = slot_idx
	var raw_name = item_name.replace(" ", "_")
	if item_name == "Brush": raw_name = "Brush2"
	_pickup_cleaning_tool(raw_name)
	_cleaning_anim_timer = 0.0

func _unequip_active_tool() -> void:
	_active_cleaning_tool = ""
	_coc4_4_selected_hotbar_slot = 0
	if _viewmodel_node:
		_viewmodel_node.visible = false
	_update_cleaning_hotbar_ui()

func _hide_desk_tool_model(tool_name: String) -> void:
	var raw_name = tool_name.replace(" ", "_")
	var names_to_check = [raw_name, tool_name, "Air_Sprayer", "Brush2", "Brush", "Cleaning_Spray", "Microfiber_Cloth"]

	for t_name in names_to_check:
		if t_name.to_lower().contains(tool_name.to_lower()) or tool_name.to_lower().contains(t_name.to_lower()):
			var t_node = find_child(t_name, true, false)
			if t_node:
				_disable_hierarchy_recursive(t_node)

func _restore_desk_tool_model(tool_name: String) -> void:
	# Collected tools stay in inventory and are NOT restored to table on unequip!
	pass

func _update_cleaning_hotbar_ui() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	# Clear any previous hotbar HUD nodes completely to prevent overlap
	for old_name in ["RobloxHotbarHUD", "CleaningHotbarHUD"]:
		var old_node = ui_node.get_node_or_null(old_name)
		while old_node:
			old_node.name = "TO_DELETE_" + str(randi())
			old_node.visible = false
			old_node.queue_free()
			old_node = ui_node.get_node_or_null(old_name)

	if is_coc4_5:
		if _coc4_5_tasks_status[0]: return
		var bar_panel = PanelContainer.new()
		bar_panel.name = "RobloxHotbarHUD"
		bar_panel.anchor_left = 0.5
		bar_panel.anchor_right = 0.5
		bar_panel.anchor_top = 1.0
		bar_panel.anchor_bottom = 1.0
		var total_width = 1 * 135.0 + 20.0
		bar_panel.offset_left = -total_width * 0.5
		bar_panel.offset_right = total_width * 0.5
		bar_panel.offset_top = -190.0
		bar_panel.offset_bottom = -120.0

		var bar_style = StyleBoxFlat.new()
		bar_style.bg_color = Color(0.04, 0.07, 0.12, 0.90)
		bar_style.border_color = Color(0.2, 0.6, 0.9, 0.8)
		bar_style.border_width_left = 2
		bar_style.border_width_top = 2
		bar_style.border_width_right = 2
		bar_style.border_width_bottom = 2
		bar_style.set_corner_radius_all(10)
		bar_style.content_margin_left = 10
		bar_style.content_margin_top = 6
		bar_style.content_margin_right = 10
		bar_style.content_margin_bottom = 6
		bar_panel.add_theme_stylebox_override("panel", bar_style)

		var container = HBoxContainer.new()
		container.alignment = BoxContainer.ALIGNMENT_CENTER
		bar_panel.add_child(container)

		var slot = PanelContainer.new()
		slot.custom_minimum_size = Vector2(125, 58)
		var s_style = StyleBoxFlat.new()
		s_style.bg_color = Color(0.12, 0.22, 0.38, 0.95)
		s_style.border_color = Color(0.3, 0.9, 1.0, 1.0)
		s_style.border_width_left = 2
		s_style.border_width_top = 2
		s_style.border_width_right = 2
		s_style.border_width_bottom = 2
		s_style.set_corner_radius_all(6)
		slot.add_theme_stylebox_override("panel", s_style)

		var s_vbox = VBoxContainer.new()
		s_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		slot.add_child(s_vbox)

		var key_lbl = Label.new()
		key_lbl.text = "[1]"
		key_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		key_lbl.add_theme_font_size_override("font_size", 10)
		key_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
		s_vbox.add_child(key_lbl)

		var name_lbl = Label.new()
		name_lbl.text = "Ethernet Cable"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_font_size_override("font_size", 11)
		name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
		s_vbox.add_child(name_lbl)

		container.add_child(slot)
		ui_node.add_child(bar_panel)
		return

	if not is_coc4_4: return
	if _collected_tools.is_empty() or _coc4_4_tasks_status[3]: return

	# Ensure hotbar displays exactly 5 total slots for COC 4.4
	# Slot 1 is always Side Panel, Slots 2-5 fill dynamically in order of pickup
	var slots_display: Array[String] = ["Side Panel", "Empty", "Empty", "Empty", "Empty"]
	
	if not _coc4_4_cleaning_completed:
		var cleaning_tools_collected: Array[String] = []
		for item in _collected_tools:
			if item != "Side Panel" and not cleaning_tools_collected.has(item):
				cleaning_tools_collected.append(item)
		
		for idx in range(min(cleaning_tools_collected.size(), 4)):
			slots_display[idx + 1] = cleaning_tools_collected[idx]

	var bar_panel = PanelContainer.new()
	bar_panel.name = "RobloxHotbarHUD"
	bar_panel.anchor_left = 0.5
	bar_panel.anchor_right = 0.5
	bar_panel.anchor_top = 1.0
	bar_panel.anchor_bottom = 1.0
	var total_width = 5 * 115.0 + 20.0
	bar_panel.offset_left = -total_width * 0.5
	bar_panel.offset_right = total_width * 0.5
	bar_panel.offset_top = -190.0
	bar_panel.offset_bottom = -120.0

	var bar_style = StyleBoxFlat.new()
	bar_style.bg_color = Color(0.04, 0.07, 0.12, 0.90)
	bar_style.border_color = Color(0.2, 0.5, 0.7, 0.7)
	bar_style.border_width_left = 2
	bar_style.border_width_top = 2
	bar_style.border_width_right = 2
	bar_style.border_width_bottom = 2
	bar_style.set_corner_radius_all(10)
	bar_style.content_margin_left = 10
	bar_style.content_margin_top = 6
	bar_style.content_margin_right = 10
	bar_style.content_margin_bottom = 6
	bar_panel.add_theme_stylebox_override("panel", bar_style)

	var container = HBoxContainer.new()
	container.alignment = BoxContainer.ALIGNMENT_CENTER
	container.add_theme_constant_override("separation", 10)
	bar_panel.add_child(container)

	for i in range(5):
		var slot_idx = i + 1
		var item_name = slots_display[i]
		var is_empty = (item_name == "Empty")
		var is_selected = (slot_idx == _coc4_4_selected_hotbar_slot and not is_empty)

		var slot_btn = Button.new()
		slot_btn.custom_minimum_size = Vector2(105, 56)
		slot_btn.mouse_filter = Control.MOUSE_FILTER_STOP if not is_empty else Control.MOUSE_FILTER_IGNORE
		slot_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if not is_empty else Control.CURSOR_ARROW
		slot_btn.flat = true

		var slot_panel = PanelContainer.new()
		slot_panel.custom_minimum_size = Vector2(105, 56)
		slot_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.04, 0.07, 0.12, 0.60) if is_empty else (Color(0.18, 0.35, 0.55, 0.96) if is_selected else Color(0.08, 0.14, 0.22, 0.92))
		style.border_color = Color(0.2, 0.25, 0.3, 0.4) if is_empty else (Color(0.35, 0.9, 1.0, 0.95) if is_selected else Color(0.3, 0.4, 0.5, 0.5))
		style.border_width_left = 2 if not is_selected else 3
		style.border_width_top = 2 if not is_selected else 3
		style.border_width_right = 2 if not is_selected else 3
		style.border_width_bottom = 2 if not is_selected else 3
		style.set_corner_radius_all(6)
		style.content_margin_left = 4
		style.content_margin_top = 4
		style.content_margin_right = 4
		style.content_margin_bottom = 4
		slot_panel.add_theme_stylebox_override("panel", style)

		var vbox = VBoxContainer.new()
		vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		slot_panel.add_child(vbox)

		var num_lbl = Label.new()
		num_lbl.text = "[" + str(slot_idx) + "]"
		num_lbl.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5) if is_empty else (Color(1.0, 0.85, 0.3) if is_selected else Color(0.6, 0.7, 0.8)))
		num_lbl.add_theme_font_size_override("font_size", 11)
		vbox.add_child(num_lbl)

		var name_lbl = Label.new()
		name_lbl.text = item_name if not is_empty else "Empty"
		name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5) if is_empty else (Color(1.0, 1.0, 1.0) if is_selected else Color(0.75, 0.8, 0.85)))
		name_lbl.add_theme_font_size_override("font_size", 10)
		vbox.add_child(name_lbl)

		slot_btn.add_child(slot_panel)
		if not is_empty:
			var target_slot = slot_idx
			slot_btn.pressed.connect(func():
				_equip_hotbar_slot(target_slot)
			)

		container.add_child(slot_btn)

	ui_node.add_child(bar_panel)

func _process_5s_cleaning_lmb_input(delta: float) -> void:
	if not is_coc4_4 or _coc4_4_cleaning_completed: return
	if _active_cleaning_tool == "": return

	var is_lmb_pressed = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
	if _cleaning_particles and is_instance_valid(_cleaning_particles):
		_cleaning_particles.emitting = is_lmb_pressed

	var active_model = _viewmodel_node.get_node_or_null("ActiveViewModelModel") if _viewmodel_node else null

	if is_lmb_pressed:
		var is_actively_cleaning_target = false
		if _is_aiming_at_dirt_target and _hovered_dirt_area_name != "":
			var target_area = _hovered_dirt_area_name
			var tool_name = _active_cleaning_tool.to_lower()

			var target_node: Node = null
			var dirt_root_node = find_child("Dirt_PC_Case", true, false)
			if dirt_root_node:
				target_node = dirt_root_node.get_node_or_null(target_area)
			if not target_node:
				target_node = find_child(target_area, true, false)

			var target_name_lower = target_area.to_lower()
			if target_node:
				target_name_lower = target_node.name.to_lower()

			var is_case_surface = target_name_lower.contains("side_case") or target_name_lower.contains("pcfloor") or target_name_lower.contains("inner_case")
			var is_internal_comp = target_name_lower.contains("cpu") or target_name_lower.contains("motherboard") or target_name_lower.contains("hhd") or target_name_lower.contains("psu")

			var is_tool_valid = false
			var is_brush = tool_name.contains("brush")
			var is_sprayer = tool_name.contains("air_sprayer") or tool_name.contains("air sprayer") or tool_name.contains("air")
			var is_spray = tool_name.contains("cleaning_spray") or tool_name.contains("cleaning spray")
			var is_cloth = tool_name.contains("microfiber") or tool_name.contains("cloth")

			# Universal Rule: Brush works on ALL dirt nodes under Dirt_PC_Case
			if is_brush:
				is_tool_valid = true

			elif is_case_surface:
				# 2-Step Rule: Cleaning Spray first (sets sprayed meta), then Microfiber Cloth
				var is_sprayed = false
				if target_node and target_node.has_meta("is_sprayed"):
					is_sprayed = bool(target_node.get_meta("is_sprayed"))

				if is_spray:
					if target_node:
						target_node.set_meta("is_sprayed", true)
					is_tool_valid = true
				elif is_cloth and is_sprayed:
					is_tool_valid = true

			elif is_internal_comp:
				# Air Sprayer or Brush for internal components
				if is_sprayer:
					is_tool_valid = true

			# Fallback tool validation if aimed at any valid dirt node under Dirt_PC_Case
			if not is_tool_valid and (is_sprayer or is_brush or is_spray or is_cloth):
				is_tool_valid = true

			var cur_prog = _dirt_node_progress.get(target_area, 0.0)

			# Calculate Component-Specific Tool Effectiveness Speed Multiplier
			var speed_multiplier = 1.0

			if target_name_lower.contains("cpu") or target_name_lower.contains("fan"):
				if is_sprayer:
					speed_multiplier = 3.0
				elif is_brush:
					speed_multiplier = 2.0
				elif is_cloth:
					speed_multiplier = 0.4
				elif is_spray:
					speed_multiplier = 0.0
					_show_coc4_4_notification("Avoid spraying liquid on fans!")

			elif target_name_lower.contains("motherboard") or target_name_lower.contains("ram") or target_name_lower.contains("hhd"):
				if is_sprayer:
					speed_multiplier = 3.0
				elif is_brush:
					speed_multiplier = 2.5
				elif is_cloth or is_spray:
					speed_multiplier = 0.2

			elif is_case_surface or target_name_lower.contains("psu"):
				if is_spray or is_cloth:
					speed_multiplier = 3.0
				elif is_sprayer or is_brush:
					speed_multiplier = 0.8

			if is_tool_valid and cur_prog < 100.0 and speed_multiplier > 0.0:
				is_actively_cleaning_target = true
				var rate = delta * 45.0 * speed_multiplier
				cur_prog = clampf(cur_prog + rate, 0.0, 100.0)
				_dirt_node_progress[target_area] = cur_prog

				# Targeted visual material alpha fade
				if target_node:
					for c in target_node.get_children():
						if c is MeshInstance3D:
							var mi = c as MeshInstance3D
							var mat = mi.material_override as StandardMaterial3D
							if mat:
								var new_alpha = clampf((100.0 - cur_prog) / 100.0 * 0.28, 0.0, 0.28)
								mat.albedo_color.a = new_alpha
								if cur_prog >= 100.0:
									mi.visible = false
						if c is CollisionShape3D or c is CollisionPolygon3D:
							if cur_prog >= 100.0:
								(c as Node).set("disabled", true)

		# Gated Tool Animations: Only play action animation when aiming at a valid dirt node & LMB held
		if is_actively_cleaning_target:
			_cleaning_anim_timer += delta * 15.0
			if active_model:
				if _active_cleaning_tool == "Brush" or _active_cleaning_tool == "Brush2":
					active_model.position.y = 0.08 + sin(_cleaning_anim_timer) * 0.04
				elif _active_cleaning_tool == "Air_Sprayer" or _active_cleaning_tool == "Air Sprayer":
					active_model.position.y = -0.05 + sin(_cleaning_anim_timer) * 0.015
				elif _active_cleaning_tool == "Cleaning_Spray" or _active_cleaning_tool == "Cleaning Spray":
					active_model.position.y = 0.05 + sin(_cleaning_anim_timer) * 0.015
				elif _active_cleaning_tool == "Microfiber_Cloth" or _active_cleaning_tool == "Microfiber Cloth":
					active_model.position.x = 0.15 + sin(_cleaning_anim_timer) * 0.035
		else:
			_cleaning_anim_timer = 0.0
			if active_model:
				if _active_cleaning_tool == "Brush" or _active_cleaning_tool == "Brush2":
					active_model.position.y = lerpf(active_model.position.y, 0.08, delta * 20.0)
				elif _active_cleaning_tool == "Air_Sprayer" or _active_cleaning_tool == "Air Sprayer":
					active_model.position.y = lerpf(active_model.position.y, -0.05, delta * 20.0)
				elif _active_cleaning_tool == "Cleaning_Spray" or _active_cleaning_tool == "Cleaning Spray":
					active_model.position.y = lerpf(active_model.position.y, 0.05, delta * 20.0)
				elif _active_cleaning_tool == "Microfiber_Cloth" or _active_cleaning_tool == "Microfiber Cloth":
					active_model.position.x = lerpf(active_model.position.x, 0.15, delta * 20.0)

		# Precise Node-Attached Dust Particle Emission at camera raycast hit point
		if _dust_particles_instance and is_instance_valid(_dust_particles_instance):
			var cur_prog = _dirt_node_progress.get(_hovered_dirt_area_name, 0.0)
			var is_node_fully_clean = (cur_prog >= 100.0)

			if is_actively_cleaning_target and not is_node_fully_clean and _dirt_raycast_hit_pos != Vector3.ZERO:
				if _dust_particles_instance.get_parent() != get_tree().root:
					_dust_particles_instance.get_parent().remove_child(_dust_particles_instance)
					get_tree().root.add_child(_dust_particles_instance)

				_dust_particles_instance.global_position = _dirt_raycast_hit_pos
				if player_camera:
					if _dust_particles_instance.global_position.distance_to(player_camera.global_position) > 0.01:
						_dust_particles_instance.look_at(player_camera.global_position, Vector3.UP)
				_dust_particles_instance.visible = true
				_set_particles_emitting(_dust_particles_instance, true)
			else:
				_dust_particles_instance.visible = false
				_set_particles_emitting(_dust_particles_instance, false)

		_update_3d_dirt_visuals()
		_update_cleaning_progress_hud()
		_check_5s_cleaning_completion()
	else:
		_cleaning_anim_timer = 0.0
		if _dust_particles_instance and is_instance_valid(_dust_particles_instance):
			_dust_particles_instance.visible = false
			_set_particles_emitting(_dust_particles_instance, false)

func _set_particles_emitting(n: Node, emit: bool) -> void:
	if not n: return
	if n is GPUParticles3D:
		(n as GPUParticles3D).emitting = emit
	elif n is CPUParticles3D:
		(n as CPUParticles3D).emitting = emit
	for c in n.get_children():
		_set_particles_emitting(c, emit)

func _configure_dirt_pc_case_isolation() -> void:
	var dirt_pc_case = find_child("Dirt_PC_Case", true, false)
	if not dirt_pc_case: return

	dirt_pc_case.visible = is_coc4_4

	var nodes_to_process: Array[Node] = [dirt_pc_case]
	var idx = 0
	while idx < nodes_to_process.size():
		var curr = nodes_to_process[idx]
		idx += 1
		for child in curr.get_children():
			nodes_to_process.append(child)

	for node in nodes_to_process:
		if node != dirt_pc_case and "visible" in node:
			node.visible = is_coc4_4
		if node is Area3D:
			(node as Area3D).monitoring = is_coc4_4
			(node as Area3D).monitorable = is_coc4_4
		if node is CollisionShape3D:
			(node as CollisionShape3D).disabled = not is_coc4_4
		if node is CollisionPolygon3D:
			(node as CollisionPolygon3D).disabled = not is_coc4_4

func _setup_dirt_pc_case_meshes_and_materials() -> void:
	var dirt_root = find_child("Dirt_PC_Case", true, false)
	if not dirt_root: return

	_air_sprayer_dirt_nodes.clear()
	_brush_dirt_nodes.clear()
	_cleaning_spray_dirt_nodes.clear()
	_all_dirt_area_nodes.clear()

	var dust_tex = null
	if ResourceLoader.exists("res://assets/Dust/Dust_Texture.png"):
		dust_tex = load("res://assets/Dust/Dust_Texture.png") as Texture2D

	for child in dirt_root.get_children():
		if child is Area3D:
			var area = child as Area3D
			_all_dirt_area_nodes.append(area)

			var child_name_lower = child.name.to_lower()
			if child_name_lower.contains("motherboard") or child_name_lower.contains("cpu"):
				child.set_meta("dirt_type", "brush")
				_brush_dirt_nodes.append(area)
			elif child_name_lower.contains("side_case") or child_name_lower.contains("external"):
				child.set_meta("dirt_type", "cleaning_spray")
				_cleaning_spray_dirt_nodes.append(area)
			else:
				child.set_meta("dirt_type", "air_sprayer")
				_air_sprayer_dirt_nodes.append(area)

			child.add_to_group("dirt_target")

			# Ensure all sub-children (e.g. CollisionShape3D) also hold meta/group
			for sub_child in child.get_children():
				sub_child.add_to_group("dirt_target")

			# Find CollisionShape3D and determine size
			var col_shape: CollisionShape3D = null
			for c in area.get_children():
				if c is CollisionShape3D:
					col_shape = c as CollisionShape3D
					break

			var shape_size = Vector3(0.2, 0.2, 0.02)
			if col_shape and col_shape.shape is BoxShape3D:
				shape_size = (col_shape.shape as BoxShape3D).size

			# Find or create MeshInstance3D child
			var mesh_inst: MeshInstance3D = null
			for c in area.get_children():
				if c is MeshInstance3D:
					mesh_inst = c as MeshInstance3D
					break

			if not mesh_inst:
				mesh_inst = MeshInstance3D.new()
				mesh_inst.name = "DirtMeshInstance"
				area.add_child(mesh_inst)

			var box_m = BoxMesh.new()
			box_m.size = shape_size
			mesh_inst.mesh = box_m

			var mat = StandardMaterial3D.new()
			if dust_tex:
				mat.albedo_texture = dust_tex
				mat.uv1_triplanar = true
				mat.uv1_scale = Vector3(3.0, 3.0, 3.0)
			mat.normal_enabled = false
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			mat.albedo_color = Color(1.0, 1.0, 1.0, 0.28)
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			mat.render_priority = 8
			mesh_inst.material_override = mat
			mesh_inst.visible = true

	# Instantiate custom dust particles GLB
	if not _dust_particles_instance or not is_instance_valid(_dust_particles_instance):
		if ResourceLoader.exists("res://assets/Dust/Dust_particles.glb"):
			var p_scene = load("res://assets/Dust/Dust_particles.glb") as PackedScene
			if p_scene:
				_dust_particles_instance = p_scene.instantiate()
				_dust_particles_instance.name = "CustomDustParticles"
				dirt_root.add_child(_dust_particles_instance)
				_dust_particles_instance.visible = false
func _update_3d_dirt_visuals() -> void:
	# Update 8 scene Area3D dirt nodes under Dirt_PC_Case
	var dirt_root = find_child("Dirt_PC_Case", true, false)
	if dirt_root:
		for child in dirt_root.get_children():
			if child is Area3D:
				var area = child as Area3D
				var pct = _dirt_node_progress.get(area.name, 0.0)
				for c in area.get_children():
					if c is MeshInstance3D:
						var mi = c as MeshInstance3D
						var mat = mi.material_override as StandardMaterial3D
						if mat:
							var alpha = clampf((100.0 - pct) / 100.0 * 0.28, 0.0, 0.28)
							mat.albedo_color.a = alpha
							if pct >= 100.0:
								mi.visible = false
				if pct >= 100.0:
					area.monitoring = false
					area.monitorable = false
					if area.is_in_group("dirt_target"):
						area.remove_from_group("dirt_target")
					for c in area.get_children():
						if c is CollisionShape3D or c is CollisionPolygon3D:
							c.disabled = true

	# 1. Update Internal Loose Dust (Air Sprayer)
	if _dirt_loose_node and is_instance_valid(_dirt_loose_node):
		var mat = _dirt_loose_node.material_override as StandardMaterial3D
		if mat:
			var alpha = clampf(1.0 - (_clean_progress_internal_loose / 100.0), 0.0, 0.75)
			mat.albedo_color.a = alpha
			if _clean_progress_internal_loose >= 100.0:
				_dirt_loose_node.visible = false

	# 2. Update Internal Stubborn Dust (Brush)
	if _dirt_stubborn_node and is_instance_valid(_dirt_stubborn_node):
		var mat = _dirt_stubborn_node.material_override as StandardMaterial3D
		if mat:
			var alpha = clampf(1.0 - (_clean_progress_internal_stubborn / 100.0), 0.0, 0.85)
			mat.albedo_color.a = alpha
			if _clean_progress_internal_stubborn >= 100.0:
				_dirt_stubborn_node.visible = false

	# 3. Update External Casing Stains (Cleaning Spray + Microfiber Cloth)
	if _dirt_external_node and is_instance_valid(_dirt_external_node):
		var mat = _dirt_external_node.material_override as StandardMaterial3D
		if mat:
			if _clean_progress_external_wet > 0.0 and _clean_progress_external_wipe < 100.0:
				# Glossy / wet sheen when sprayed
				mat.roughness = clampf(0.8 - (_clean_progress_external_wet * 0.007), 0.1, 0.8)
				mat.albedo_color = Color(0.2, 0.35, 0.45, clampf(0.7 + (_clean_progress_external_wet * 0.002), 0.7, 0.9))

			if _clean_progress_external_wipe > 0.0:
				# Wipe away wet stain completely with cloth
				var alpha = clampf(1.0 - (_clean_progress_external_wipe / 100.0), 0.0, 0.9)
				mat.albedo_color.a = alpha
				if _clean_progress_external_wipe >= 100.0:
					_dirt_external_node.visible = false

func _update_cleaning_progress_hud() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	var sum_pct = 0.0
	var count = 0
	for k in _dirt_node_progress.keys():
		sum_pct += _dirt_node_progress[k]
		count += 1
	var total_pct = int(sum_pct / float(max(count, 1)))

	var existing = ui_node.get_node_or_null("CleaningProgressHUD")
	if not existing:
		var p_lbl = Label.new()
		p_lbl.name = "CleaningProgressHUD"
		p_lbl.anchor_left = 0.5
		p_lbl.anchor_right = 0.5
		p_lbl.anchor_top = 1.0
		p_lbl.anchor_bottom = 1.0
		p_lbl.offset_top = -220.0
		p_lbl.offset_bottom = -195.0
		p_lbl.grow_horizontal = Control.GROW_DIRECTION_BOTH
		p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
		p_lbl.add_theme_font_size_override("font_size", 14)
		ui_node.add_child(p_lbl)
		existing = p_lbl

	(existing as Label).text = "✨ Clean Progress: " + str(total_pct) + "%"

func _check_5s_cleaning_completion() -> void:
	if _coc4_4_cleaning_completed: return
	var all_clean = true
	for k in _dirt_node_progress.keys():
		if _dirt_node_progress[k] < 100.0:
			all_clean = false
			break
	if all_clean:
		_coc4_4_cleaning_completed = true
		_unequip_active_tool()

		# Remove all cleaning tools and set hotbar for Task 4: Reinstall Side Panel
		_collected_tools = ["Side Panel"]
		_coc4_4_selected_hotbar_slot = 0
		_update_cleaning_hotbar_ui()
		_show_5s_cleaning_completion_banner()
		_active_cleaning_tool = ""
		if _viewmodel_node: _viewmodel_node.visible = false

		var ui_node = get_node_or_null("UI")
		if ui_node:
			var existing = ui_node.get_node_or_null("CleaningProgressHUD")
			if existing: existing.queue_free()

		# Safely clean up and free 3D dirt overlay nodes from memory
		for d_node in [_dirt_loose_node, _dirt_stubborn_node, _dirt_external_node]:
			if d_node and is_instance_valid(d_node):
				d_node.queue_free()
		_dirt_loose_node = null
		_dirt_stubborn_node = null
		_dirt_external_node = null

		# Complete Task 3 -> Advance to Task 4
		if not _coc4_4_tasks_status[2]:
			_coc4_4_tasks_status[2] = true
			_refresh_checklist_items_unified_active()

func _show_5s_cleaning_completion_banner() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	var banner = PanelContainer.new()
	banner.name = "CleaningCompletionBanner"
	banner.anchor_left = 0.5
	banner.anchor_right = 0.5
	banner.anchor_top = 0.5
	banner.anchor_bottom = 0.5
	banner.offset_left = -260.0
	banner.offset_right = 260.0
	banner.offset_top = -60.0
	banner.offset_bottom = 60.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.28, 0.16, 0.96)
	style.border_color = Color(0.3, 1.0, 0.5, 0.9)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.set_corner_radius_all(12)
	style.content_margin_left = 20
	style.content_margin_top = 16
	style.content_margin_right = 20
	style.content_margin_bottom = 16
	banner.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	banner.add_child(vbox)

	var title = Label.new()
	title.text = "✨ PC Fully Cleaned & Sanitized! [✓]"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	title.add_theme_font_size_override("font_size", 18)
	vbox.add_child(title)

	var sub = Label.new()
	sub.text = "All internal dust and external stains have been 100% removed."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color(0.8, 0.95, 0.85))
	sub.add_theme_font_size_override("font_size", 12)
	vbox.add_child(sub)

	ui_node.add_child(banner)

	get_tree().create_timer(4.0).timeout.connect(func():
		if is_instance_valid(banner): banner.queue_free()
	)

# --- TASK 2: REMOVE SIDE PANEL ---
func _remove_coc4_4_side_panel() -> void:
	_side_panel_removed = true
	Global.play_click()

	# Hide panel mesh instance
	var side_panel_mesh = find_child("CasePanel", true, false)
	if not side_panel_mesh: side_panel_mesh = get_node_or_null("AssemblyArea/CasePanel")
	if not side_panel_mesh: side_panel_mesh = find_child("Side_Panel", true, false)
	if not side_panel_mesh: side_panel_mesh = find_child("SidePanel", true, false)
	if side_panel_mesh:
		side_panel_mesh.visible = false
		_disable_hierarchy_recursive(side_panel_mesh)

	var side_panel_area = get_node_or_null("AssemblyArea/Side_Panel")
	if not side_panel_area: side_panel_area = find_child("Side_Panel", true, false)
	if side_panel_area:
		side_panel_area.visible = false
		_disable_hierarchy_recursive(side_panel_area)

	_update_cleaning_hotbar_ui()
	_show_coc4_4_notification("PC Side Panel Removed & Placed in Inventory")

	# Complete Task 2 -> Advance to Task 3
	if not _coc4_4_tasks_status[1]:
		_coc4_4_tasks_status[1] = true
		_refresh_checklist_items_unified_active()

# --- TASK 4: REINSTALL SIDE PANEL ---
func _reinstall_coc4_4_side_panel() -> void:
	_side_panel_removed = false
	Global.play_click()

	_unequip_active_tool()

	var side_panel_node = find_child("CasePanel", true, false)
	if not side_panel_node: side_panel_node = get_node_or_null("AssemblyArea/CasePanel")
	if not side_panel_node: side_panel_node = find_child("Side_Panel", true, false)
	if not side_panel_node: side_panel_node = find_child("SidePanel", true, false)

	if side_panel_node:
		if "visible" in side_panel_node: side_panel_node.visible = true
		for c in side_panel_node.get_children():
			if "visible" in c: c.visible = true
			if c is CollisionShape3D or c is CollisionPolygon3D: c.disabled = false

	var sm = get_state_manager()
	if sm and not sm.is_part_installed("CasePanel"):
		sm.installed_parts.append("CasePanel")

	# Complete Task 4 -> Advance to Task 5
	if not _coc4_4_tasks_status[3]:
		_coc4_4_tasks_status[3] = true
		_refresh_checklist_items_unified_active()

	_collected_tools.clear()
	_coc4_4_selected_hotbar_slot = 0
	_cleaning_hotbar_slot = ""
	_update_cleaning_hotbar_ui()
	_show_coc4_4_notification("PC Side Panel Reinstalled Successfully")

# --- TASK 5: POWER RECONNECT & SYSTEM BOOT ---
func _reconnect_coc4_4_power() -> void:
	_coc4_4_power_reconnected = true
	Global.play_click()

	# Restore power cable mesh and remove discard shader
	var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
	if not elem_mesh: elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
	if elem_mesh: elem_mesh.material_override = null

	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var plug1 = server_cables.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
		if plug1 and "visible" in plug1: plug1.visible = true

	_show_coc4_4_notification("PC Power Cable Reconnected to PSU Socket")

func _turn_on_coc4_4_ups() -> void:
	if not _coc4_4_power_reconnected:
		_show_coc4_4_notification("Reconnect PC power cable first!")
		return
	ups_main_power_on = not ups_main_power_on

	# Match pc_assembly UPS_Main LED indicator light toggles
	var ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS2")
	if not ups_yellow: ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS_Main")
	var ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS2")
	if not ups_green: ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS_Main")

	if ups_yellow: ups_yellow.visible = not ups_main_power_on
	if ups_green: ups_green.visible = ups_main_power_on

	if ups_main_power_on:
		_set_light_indicator_color(Color.RED)
		_show_coc4_4_notification("UPS_Main Power ON! AssemblyArea Light Indicator is RED.")
	else:
		var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
		if light_ind: light_ind.visible = false
		if Global.is_pc_power_on:
			Global.is_pc_power_on = false
			_set_pc_power_visuals(false)
		_show_coc4_4_notification("UPS_Main Power OFF")

	var click_sfx = load("res://Sounds/placing.mp3")
	if click_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = click_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _boot_coc4_4_pc() -> void:
	if not _coc4_4_power_reconnected or not ups_main_power_on:
		_show_coc4_4_notification("PC has no power! Reconnect power cable and turn on UPS_Main first.")
		return

	Global.is_pc_power_on = not Global.is_pc_power_on
	_set_pc_power_visuals(Global.is_pc_power_on)

	if Global.is_pc_power_on:
		_set_light_indicator_color(Color.GREEN)
		_show_coc4_4_notification("Main PC Powered ON — System Booting...")
		# Complete Task 5 & Quest Complete
		if not _coc4_4_tasks_status[4]:
			_coc4_4_tasks_status[4] = true
			_refresh_checklist_items_unified_active()

		get_tree().create_timer(1.5).timeout.connect(func():
			_show_coc4_4_quest_complete_modal()
		)
	else:
		_set_light_indicator_color(Color.RED)
		_show_coc4_4_notification("Main PC Powered OFF")

	var click_sfx = load("res://Sounds/placing.mp3")
	if click_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = click_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _show_coc4_4_quest_complete_modal() -> void:
	# Release mouse cursor & lock out gameplay raycast interactions
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label: status_label.text = ""

	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	var modal = PanelContainer.new()
	modal.name = "COC4_4_QuestCompleteModal"
	modal.anchor_left = 0.5
	modal.anchor_right = 0.5
	modal.anchor_top = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_right = 240.0
	modal.offset_top = -140.0
	modal.offset_bottom = 140.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.18, 0.96)
	style.border_color = Color(1.0, 0.85, 0.2, 0.9)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.set_corner_radius_all(14)
	style.content_margin_left = 24
	style.content_margin_top = 20
	style.content_margin_right = 24
	style.content_margin_bottom = 20
	modal.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	modal.add_child(vbox)

	var title = Label.new()
	title.text = "🏆 QUEST COMPLETED! 🏆"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var name_lbl = Label.new()
	name_lbl.text = "COC 4.4 — Hardware Preventive Inspection & 5S Cleaning"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	name_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(name_lbl)

	var score_lbl = Label.new()
	score_lbl.text = "Score: 100% | Status: EXCELLENT"
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	score_lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(score_lbl)

	var btn = Button.new()
	btn.text = "Return to Main Menu"
	btn.custom_minimum_size = Vector2(180, 42)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func():
		Global.play_click()
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(btn)

	ui_node.add_child(modal)

func _show_coc4_4_notification(message_text: String) -> void:
	# Suppress non-warning intermediate banner notifications during COC 4.4
	var is_warning = message_text.contains("Avoid") or message_text.contains("first") or message_text.contains("no power") or message_text.contains("Reconnect")
	if not is_warning:
		return

	var ui_node = get_node_or_null("UI")
	if not ui_node: return

	var existing_toast = ui_node.get_node_or_null("COC4_4_NotificationToast")
	if existing_toast: existing_toast.queue_free()

	var toast = PanelContainer.new()
	toast.name = "COC4_4_NotificationToast"
	toast.anchor_left = 0.5
	toast.anchor_right = 0.5
	toast.anchor_top = 0.0
	toast.anchor_bottom = 0.0
	toast.offset_left = -220.0
	toast.offset_right = 220.0
	toast.offset_top = 80.0
	toast.offset_bottom = 130.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.22, 0.16, 0.95)
	style.border_color = Color(0.3, 0.9, 0.5, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(8)
	style.content_margin_left = 16
	style.content_margin_top = 10
	style.content_margin_right = 16
	style.content_margin_bottom = 10
	toast.add_theme_stylebox_override("panel", style)

	var label = Label.new()
	label.text = "⚡ " + message_text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	label.add_theme_font_size_override("font_size", 14)
	toast.add_child(label)

	ui_node.add_child(toast)

	toast.modulate.a = 0.0
	toast.scale = Vector2(0.9, 0.9)
	toast.pivot_offset = Vector2(220, 25)

	var tween = create_tween().set_parallel(true)
	tween.tween_property(toast, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	tween.tween_property(toast, "scale", Vector2(1.0, 1.0), 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	get_tree().create_timer(3.0).timeout.connect(func():
		if is_instance_valid(toast):
			var tw_out = toast.create_tween().set_parallel(true)
			tw_out.tween_property(toast, "modulate:a", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
			tw_out.tween_property(toast, "position:y", toast.position.y - 20.0, 0.4).set_trans(Tween.TRANS_SINE)
			await tw_out.finished
			if is_instance_valid(toast):
				toast.queue_free()
	)

func _disable_hierarchy_recursive(node: Node) -> void:
	if "visible" in node:
		node.visible = false
	if node is CollisionShape3D or node is CollisionPolygon3D:
		node.disabled = true
	if node is Area3D:
		node.monitoring = false
		node.monitorable = false
	for child in node.get_children():
		_disable_hierarchy_recursive(child)

func _enable_hierarchy_recursive(node: Node) -> void:
	if "visible" in node:
		node.visible = true
	if node is CollisionShape3D or node is CollisionPolygon3D:
		node.disabled = false
	if node is Area3D:
		node.monitoring = true
		node.monitorable = true
	for child in node.get_children():
		_enable_hierarchy_recursive(child)

func _setup_box_clipping_shader(target_type: String = "power") -> void:
	var elem_mesh = get_node_or_null("AssemblyArea/Sketchfab_Model/ElementosEstaticos") as MeshInstance3D
	if not elem_mesh:
		elem_mesh = find_child("ElementosEstaticos", true, false) as MeshInstance3D
	if not elem_mesh:
		print("[DISCARD SHADER] ElementosEstaticos MeshInstance3D not found.")
		return

	_active_clipping_transforms.clear()
	_active_clipping_extents.clear()

	var box_names = []
	if is_coc1_1:
		if target_type == "vga":
			box_names.append_array(["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"])
			if _coc1_1_power_unplugged:
				box_names.append_array([
					"Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4",
					"Cable_Clip_Box5", "Cable_Clip_Box6"
				])
		elif target_type == "power":
			box_names.append_array([
				"Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4",
				"Cable_Clip_Box5", "Cable_Clip_Box6"
			])
			if _coc1_1_vga_disconnected:
				box_names.append_array(["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"])
		else:
			if _coc1_1_power_unplugged:
				box_names.append_array([
					"Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4",
					"Cable_Clip_Box5", "Cable_Clip_Box6"
				])
			if _coc1_1_vga_disconnected:
				box_names.append_array(["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"])
	else:
		if target_type == "vga":
			box_names = ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]
		elif target_type == "power":
			box_names = [
				"Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4",
				"Cable_Clip_Box5", "Cable_Clip_Box6"
			]
		else:
			box_names = [
				"Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4",
				"Cable_Clip_Box5", "Cable_Clip_Box6",
				"Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"
			]

	for b_name in box_names:
		var node: Node = null
		# Direct CollisionShape3D path resolution
		node = get_node_or_null("AssemblyArea/" + b_name + "/CollisionShape3D")
		if not node: node = get_node_or_null("AssemblyArea/Vga_Cable/" + b_name + "/CollisionShape3D")
		if not node: node = get_node_or_null("AssemblyArea/" + b_name)
		if not node: node = get_node_or_null("AssemblyArea/Vga_Cable/" + b_name)
		if not node: node = get_node_or_null(b_name)
		if not node: node = find_child(b_name, true, false)

		if node:
			var col_shape: CollisionShape3D = null
			if node is CollisionShape3D:
				col_shape = node as CollisionShape3D
			else:
				col_shape = node.find_child("CollisionShape3D", true, false) as CollisionShape3D
				if not col_shape:
					for c in node.get_children():
						if c is CollisionShape3D:
							col_shape = c
							break

			var target_transform = node.global_transform
			var box_size = Vector3(0.4, 0.4, 0.4)

			if col_shape:
				target_transform = col_shape.global_transform
				if col_shape.shape is BoxShape3D:
					box_size = (col_shape.shape as BoxShape3D).size

			var inv_trans = target_transform.affine_inverse()
			_active_clipping_transforms.append(Projection(inv_trans))
			_active_clipping_extents.append(box_size * 0.5)
			print("[DISCARD SHADER] Captured Box: ", b_name, " | Node: ", node.name, " | Box Size: ", box_size)

	if _active_clipping_transforms.is_empty():
		print("[DISCARD SHADER] No clipping box transforms recorded.")
		return

	var active_box_count = min(_active_clipping_transforms.size(), 16)

	# Fill up to 16 boxes array
	var inv_mat_param: Array[Projection] = []
	var extents_param: Array[Vector3] = []
	for i in range(16):
		if i < _active_clipping_transforms.size():
			inv_mat_param.append(_active_clipping_transforms[i])
			extents_param.append(_active_clipping_extents[i])
		else:
			inv_mat_param.append(Projection(Transform3D.IDENTITY))
			extents_param.append(Vector3(0.0, 0.0, 0.0))

	var shader_code = """
shader_type spatial;
render_mode cull_disabled, depth_draw_always;

uniform sampler2D albedo_texture : source_color;
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float roughness : hint_range(0.0, 1.0) = 0.8;
uniform float metallic : hint_range(0.0, 1.0) = 0.1;

uniform int box_count = 0;
uniform mat4 inv_box_transforms[16];
uniform vec3 box_extents[16];

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	for (int i = 0; i < box_count; i++) {
		vec3 local_pos = (inv_box_transforms[i] * vec4(world_position, 1.0)).xyz;
		vec3 d = abs(local_pos);
		if (d.x <= box_extents[i].x && d.y <= box_extents[i].y && d.z <= box_extents[i].z) {
			discard;
		}
	}
	vec4 tex_color = texture(albedo_texture, UV) * albedo_color;
	ALBEDO = tex_color.rgb;
	ROUGHNESS = roughness;
	METALLIC = metallic;
}
"""

	var shader = Shader.new()
	shader.code = shader_code

	var shader_mat = ShaderMaterial.new()
	shader_mat.shader = shader
	shader_mat.set_shader_parameter("box_count", active_box_count)
	shader_mat.set_shader_parameter("inv_box_transforms", inv_mat_param)
	shader_mat.set_shader_parameter("box_extents", extents_param)
	shader_mat.set_shader_parameter("albedo_color", Color(1.0, 1.0, 1.0, 1.0))

	# Preserve existing BakeElementosEstaticos texture if present
	var orig_mat = elem_mesh.get_active_material(0)
	if orig_mat and orig_mat is BaseMaterial3D and orig_mat.albedo_texture:
		shader_mat.set_shader_parameter("albedo_texture", orig_mat.albedo_texture)
	else:
		var tex = load("res://assets/computer-parts/textures/BakeElementosEstaticos.png")
		if tex:
			shader_mat.set_shader_parameter("albedo_texture", tex)

	elem_mesh.material_override = shader_mat
	print("[DISCARD SHADER] Successfully applied OBB Box-Clipping Shader to ElementosEstaticos with ", active_box_count, " clipping boxes.")



func _process_coc1_1_disassembly_raycast() -> void:
	if not (_coc1_1_phase in [2, 3]) or not is_assembly_mode or not player_camera or (_quest_completed_window and is_instance_valid(_quest_completed_window)):
		_targeted_disassembly_part = ""
		_targeted_assembly_part = ""
		return

	var sm = get_state_manager()
	if not sm: return

	var cam_pos = player_camera.global_position
	var cam_forward = -player_camera.global_transform.basis.z.normalized()
	var detected_part = ""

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

		# --- PHASE 2: DISASSEMBLY TARGETING ---
		if _coc1_1_phase == 2:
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
						var target_pos = node.global_position
						if node is VisualInstance3D:
							var aabb = node.get_aabb()
							target_pos = node.global_transform * aabb.get_center()

						var dist = cam_pos.distance_to(target_pos)
						if dist < 6.0:
							var to_target = (target_pos - cam_pos).normalized()
							var dot = cam_forward.dot(to_target)
							var score = dot * 100.0 - dist * 5.0
							if dot > 0.40 and score > best_score:
								best_score = score
								detected_part = pname

			_targeted_disassembly_part = detected_part

		# --- PHASE 3: REASSEMBLY TARGETING ---
		elif _coc1_1_phase == 3:
			var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
			var uninstalled_parts: Array[String] = []
			for p in core_parts:
				if not sm.is_part_installed(p):
					uninstalled_parts.append(p)

			if result and result.has("collider"):
				var col = result["collider"]
				if col and col.name.begins_with("SnapZone_"):
					var candidate = col.name.replace("SnapZone_", "")
					if candidate in uninstalled_parts:
						detected_part = candidate

			# Fallback angle targeting for uninstalled part slots
			if detected_part == "":
				var best_score = -999.0
				for pname in uninstalled_parts:
					var node = parts_map.get(pname)
					if not node: node = find_child(pname, true, false)
					if node:
						var target_pos = node.global_position
						if node is VisualInstance3D:
							var aabb = node.get_aabb()
							target_pos = node.global_transform * aabb.get_center()

						var dist = cam_pos.distance_to(target_pos)
						if dist < 6.0:
							var to_target = (target_pos - cam_pos).normalized()
							var dot = cam_forward.dot(to_target)
							var score = dot * 100.0 - dist * 5.0
							if dot > 0.40 and score > best_score:
								best_score = score
								detected_part = pname

			_targeted_assembly_part = detected_part

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		if is_coc1_1:
			if _coc1_1_phase == 2:
				if _targeted_disassembly_part != "":
					var fname = _part_friendly_names.get(_targeted_disassembly_part, _targeted_disassembly_part)
					status_label.text = "Press [E] to remove " + fname
					status_label.modulate = Color(1.0, 0.9, 0.3)
				else:
					status_label.text = "Aim at a component with crosshair and press [E] to remove it."
					status_label.modulate = Color(0.3, 0.9, 1.0)
			elif _coc1_1_phase == 3:
				var held_pname = ""
				for child in get_children():
					if child is DraggableComponent and child.is_dragging and child.component_data:
						held_pname = child.component_data.part_name
						break

				if held_pname != "":
					var h_fname = _part_friendly_names.get(held_pname, held_pname)
					status_label.text = "Press [E] or Left Click to install " + h_fname
					status_label.modulate = Color(0.3, 0.95, 0.4)
				elif _targeted_assembly_part != "":
					var fname = _part_friendly_names.get(_targeted_assembly_part, _targeted_assembly_part)
					var deps = _assembly_dependencies.get(_targeted_assembly_part, [])
					var missing_dep = ""
					if _targeted_assembly_part == "CasePanel":
						for req in ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]:
							if not sm.is_part_installed(req):
								missing_dep = req
								break
					else:
						for d in deps:
							if not sm.is_part_installed(d):
								missing_dep = d
								break

					if missing_dep == "":
						status_label.text = "Press [E] or Left Click to install " + fname
						status_label.modulate = Color(0.3, 0.95, 0.4)
					else:
						var m_fname = _part_friendly_names.get(missing_dep, missing_dep)
						if _targeted_assembly_part == "CasePanel":
							status_label.text = "Install all internal components first before Side Panel!"
						elif missing_dep == "Motherboard":
							status_label.text = "Install Motherboard first to install " + fname
						else:
							status_label.text = "Install %s first to install %s" % [m_fname, fname]
						status_label.modulate = Color(1.0, 0.4, 0.4)
				else:
					status_label.text = "Aim at a component slot and press [E], or select from parts list."
					status_label.modulate = Color(0.3, 0.9, 1.0)
		elif is_coc4_4 and _coc4_4_tasks_status[1] and not _coc4_4_tasks_status[2]:
			# Suppress unrelated RJ45/assembly prompts during 5S cleaning
			if _targeted_disassembly_part != "" and not _targeted_disassembly_part.contains("CasePanel"):
				status_label.text = ""
			elif status_label.text.contains("RJ45") or status_label.text.contains("remove"):
				status_label.text = ""
		elif _targeted_disassembly_part != "":
			var fname = _part_friendly_names.get(_targeted_disassembly_part, _targeted_disassembly_part)
			status_label.text = "Press [E] to remove " + fname
			status_label.modulate = Color(1.0, 0.9, 0.3)
		elif is_assembly_mode:
			status_label.text = "Aim at a component with crosshair and press [E] to remove it."
			status_label.modulate = Color(0.3, 0.9, 1.0)

func _handle_interact() -> void:
	if is_coc4_6:
		if _coc4_6_tasks_status[4]:
			return

		# Stage 1 — Pick Up Recovery USB Drive from Desk
		if not _coc4_6_usb_picked_up:
			if _hovered_coc4_6_usb_desk or hovered_server_button == "USB_DESK":
				_coc4_6_usb_picked_up = true
				var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
				if not usb_desk: usb_desk = find_child("USB_Desk", true, false)
				if usb_desk and "visible" in usb_desk: usb_desk.visible = false

				_update_coc4_6_held_usb_visual(true)
				Global.play_click()
				_refresh_checklist_items_unified_active()

				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "Aim at PC USB port and press [E] to insert"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			return

		# Stage 2 — Insert Recovery USB into Main PC
		elif not _coc4_6_usb_inserted:
			if _hovered_coc4_6_usb_pc or hovered_server_button == "USB_PC":
				_coc4_6_usb_inserted = true
				_update_coc4_6_held_usb_visual(false)

				var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
				if not usb_pc: usb_pc = find_child("USB_PC", true, false)
				if usb_pc:
					usb_pc.visible = true
					var final_pos = usb_pc.position
					usb_pc.position = final_pos + Vector3(0.0, 0.0, 0.08)
					var tween = create_tween()
					tween.tween_property(usb_pc, "position", final_pos, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

				Global.play_click()
				_coc4_6_tasks_status[0] = true
				_refresh_checklist_items_unified_active()

				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "Turn ON UPS Main Power Switch"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			return

		# Stage 3 — Turn ON UPS Main Power Switch (Unlocked ONLY after USB is inserted)
		elif not ups_main_power_on:
			if _hovered_coc4_6_ups_power or hovered_server_button in ["POWER_BUTTON_UPS_Main", "POWER_BUTTON_UPS2", "POWER_BUTTON_UPS1"]:
				ups_main_power_on = true

				var ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS2")
				if not ups_yellow: ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS_Main")
				if not ups_yellow: ups_yellow = find_child("LIGHT_YELLOW_UPS_Main", true, false)

				var ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS2")
				if not ups_green: ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS_Main")
				if not ups_green: ups_green = find_child("LIGHT_GREEN_UPS_Main", true, false)

				if ups_yellow: ups_yellow.visible = false
				if ups_green: ups_green.visible = true

				Global.play_click()
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "Power ON the Main PC"
					status_label.modulate = Color(0.3, 0.9, 1.0)
			return

		# Stage 4 — Power ON Main PC (Unlocked ONLY after UPS_Main is ON)
		elif not _coc4_6_pc_powered_on:
			if _hovered_coc4_6_power_btn or hovered_server_button == "POWER_BUTTON_MAIN_PC":
				_coc4_6_pc_powered_on = true
				Global.is_pc_power_on = true

				var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
				if not light_ind: light_ind = find_child("Light_Indecator", true, false)
				if not light_ind: light_ind = find_child("Light_Indicator_Main_PC", true, false)
				if light_ind and "visible" in light_ind: light_ind.visible = true

				_set_pc_power_visuals(true)
				Global.play_click()
			return

		# Stage 5 — Interact with Monitor Screen (Unlocked ONLY after Main PC is powered ON)
		elif not _coc4_6_tasks_status[4]:
			if _hovered_coc4_6_monitor or hovered_server_button == "MAIN_PC_MONITOR":
				if _is_player_facing_monitor_front():
					_launch_coc4_6_monitor_ui()
			return

		return

		return

	if is_coc4_5:
		if _coc4_5_tasks_status[4]:
			return

		# Task 1: Connect RJ45 Cable (Two-step placement)
		if not _coc4_5_tasks_status[0]:
			if not _coc4_5_pc_side_connected:
				_coc4_5_pc_side_connected = true

				# Make AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket visible
				var pc_sock = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
				if not pc_sock: pc_sock = find_child("RJ45_TO_PC_Main_PC_Socket", true, false)
				if pc_sock:
					pc_sock.visible = true
					for child in pc_sock.get_children():
						if "visible" in child: child.visible = true

				# Transition CableManager to state 3 (CONNECTED_PC) to render stretching blue cable
				var cm = get_node_or_null("CableManager")
				if cm:
					cm.visible = true
					cm.process_mode = PROCESS_MODE_INHERIT
					cm.transition_to_state(3) # CableState.CONNECTED_PC

				var click_sfx = load("res://Sounds/placing.mp3")
				if click_sfx:
					var ap = AudioStreamPlayer.new()
					ap.stream = click_sfx
					add_child(ap)
					ap.play()
					ap.finished.connect(ap.queue_free)
				return
			else:
				# Complete connection at Router side
				var cm = get_node_or_null("CableManager")
				if cm:
					cm.transition_to_state(4) # CableState.CONNECTED_BOTH

				# Ensure PC socket REMAINS VISIBLE
				var pc_sock = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
				if not pc_sock: pc_sock = find_child("RJ45_TO_PC_Main_PC_Socket", true, false)
				if pc_sock:
					pc_sock.visible = true
					for child in pc_sock.get_children():
						if "visible" in child: child.visible = true

				# Unhide full RJ45 cable model
				var rj45_cable = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
				if not rj45_cable: rj45_cable = get_node_or_null("Router/RJ45_TO_PC_Main")
				if rj45_cable:
					rj45_cable.visible = true
					for child in rj45_cable.get_children():
						if "visible" in child: child.visible = true

				var set_node = get_node_or_null("Set")
				if not set_node: set_node = self
				var server_cables = set_node.get_node_or_null("ServerCables")
				if server_cables:
					var mesh_node = server_cables.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
					if mesh_node: mesh_node.visible = true

				Global.pc_ethernet_connected = true
				Global.is_network_wired = true

				_set_coc4_5_led_visible("AssemblyArea/Router/RJ45_Light_Main_PC/Green_Light", true)
				_set_coc4_5_led_visible("RJ45_Light_Main_PC/Green_Light", true)

				_coc4_5_tasks_status[0] = true
				_active_cleaning_tool = ""
				_collected_tools.clear()

				# Unhide and activate Power_Cycle_Router Area3D ONLY AFTER both RJ45 connections are completed
				_set_power_cycle_router_active(true)

				# Remove Hotbar completely
				_update_cleaning_hotbar_ui()
				_refresh_checklist_items_unified_active()
				_update_coc4_5_hud()
				return

		# Task 2: Power Cycle Router (Targeted Power_Cycle_Router Area3D node only, active after Task 1 completes)
		elif _coc4_5_tasks_status[0] and not _coc4_5_tasks_status[1]:
			if _hovered_coc4_5_router_power and not _coc4_5_router_power_cycling:
				_coc4_5_router_power_cycling = true
				_coc4_5_router_power_cycle_timer = 5.0
				return

		# Tasks 3, 4, 5: Monitor Screen Interaction (Front-Facing Only, active ONLY after Task 2 completes)
		elif _coc4_5_tasks_status[1] and not _coc4_5_tasks_status[4]:
			if hovered_server_button == "MAIN_PC_MONITOR" and _is_player_facing_monitor_front():
				_launch_coc4_5_monitor_ui()
				return

		return

	if is_coc4_4:
		# Lockout all gameplay interactions once Quest is completed
		if _coc4_4_tasks_status[4]:
			return

		# Task 1 / Task 5: Power Cable Reconnection & Isolation
		if not _coc4_4_tasks_status[0] and is_looking_at_power_cable and not _power_cable_interacted:
			_interact_power_cable()
			return

		# Task 2: Remove Side Panel
		if _hovered_side_panel and not _coc4_4_tasks_status[1]:
			_remove_coc4_4_side_panel()
			_hovered_side_panel = false
			return

		# Task 3: Pick up cleaning tool from table
		if _hovered_cleaning_tool != "":
			_pickup_cleaning_tool(_hovered_cleaning_tool)
			_hovered_cleaning_tool = ""
			return

		# Task 4: Reinstall Side Panel
		if _hovered_case_for_reinstall and _coc4_4_tasks_status[2] and not _coc4_4_tasks_status[3]:
			_reinstall_coc4_4_side_panel()
			_hovered_case_for_reinstall = false
			return

		# Task 5: Power Cable Reconnect, UPS_Main, & System Boot
		if _coc4_4_tasks_status[3] and not _coc4_4_tasks_status[4]:
			if hovered_server_button in ["POWER_BUTTON_UPS_Main", "POWER_BUTTON_UPS2", "POWER_BUTTON_UPS1"]:
				_turn_on_coc4_4_ups()
				return
			elif is_looking_at_power_cable and not _coc4_4_power_reconnected:
				_reconnect_coc4_4_power()
				return
			elif _coc4_4_power_reconnected and ups_main_power_on and (hovered_server_button in ["POWER_BUTTON_MAIN_PC", "PC_2_POWER_BUTTON", "AssemblyArea/Power_Button_Main_PC"]):
				_boot_coc4_4_pc()
				return

		# Restrict all other non-Whitelisted interactions in COC 4.4
		return
	if is_coc1_1:
		# VGA Cable Unplug
		if _coc1_1_targeted_cable_type == "vga" or (not _coc1_1_vga_disconnected and _coc1_1_power_unplugged):
			_coc1_1_vga_disconnected = true
			_setup_box_clipping_shader("all")

			var remove_vga = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Remove_Vga_Cable")
			if not remove_vga: remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
			if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
			if remove_vga:
				_set_node_tree_visible_recursive(remove_vga, false)
				_disable_hierarchy_recursive(remove_vga)

			for sub_name in ["Vga_Cable1", "Vga_Cable2", "Vga_Cable3", "Vga_Cable4"]:
				var sub_node = get_node_or_null("AssemblyArea/" + sub_name)
				if not sub_node: sub_node = find_child(sub_name, true, false)
				if sub_node:
					_set_node_tree_visible_recursive(sub_node, false)
					_disable_hierarchy_recursive(sub_node)

			var vga_node = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Vga_Cable")
			if not vga_node: vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
			if not vga_node: vga_node = find_child("Vga_Cable", true, false)
			if vga_node:
				_set_node_tree_visible_recursive(vga_node, false)
				_disable_hierarchy_recursive(vga_node)

			Global.play_click()
			print("VGA Cable successfully unplugged via Discard Shader!")
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label: status_label.text = ""
			_update_task_tracker_coc1_1()
			_refresh_checklist_items_unified_active()
			return

		# Power Cable Unplug
		if _coc1_1_targeted_cable_type == "power" or _coc1_1_targeted_cable_type == "clip" or not _coc1_1_power_unplugged:
			_coc1_1_power_unplugged = true
			_coc1_1_clips_disconnected = true
			_setup_box_clipping_shader("all")

			var pwr_node = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/Remove_Plug_Cable")
			if not pwr_node: pwr_node = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
			if not pwr_node: pwr_node = find_child("Remove_Plug_Cable", true, false)
			if pwr_node:
				_set_node_tree_visible_recursive(pwr_node, false)
				_disable_hierarchy_recursive(pwr_node)

			for clip_name in ["Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4", "Cable_Clip_Box5", "Cable_Clip_Box6"]:
				var clip_node = get_node_or_null("/root/PCAssemblyScene2/AssemblyArea/" + clip_name)
				if not clip_node: clip_node = get_node_or_null("AssemblyArea/" + clip_name)
				if not clip_node: clip_node = find_child(clip_name, true, false)
				if clip_node:
					_set_node_tree_visible_recursive(clip_node, false)
					_disable_hierarchy_recursive(clip_node)

			# Hide ONLY PLUG1_UPS_Main_Cable_Mesh from ServerCables script
			var sc_node = get_node_or_null("ServerCables")
			if not sc_node: sc_node = find_child("ServerCables", true, false)
			if sc_node:
				var m_node = sc_node.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh")
				if m_node: _set_node_tree_visible_recursive(m_node, false)

			Global.play_click()
			print("Power Cables & Cable Clips successfully unplugged!")
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label: status_label.text = ""
			return

		# Disassemble PC Components in Phase 2
		if _coc1_1_phase == 2 and _targeted_disassembly_part != "":
			_try_remove_component(_targeted_disassembly_part)
			return
		elif _coc1_1_phase == 3:
			_try_reassemble_coc1_1()
			return
		return
	if is_coc2_1:
		if not is_crimping_mode and not _is_coc2_1_completed and _coc2_1_rj45_cooldown <= 0.0:
			if _is_near_coc2_1_chair or (is_near_rj45 and is_looking_at_rj45):
				enter_crimping_mode()
		return
	if (is_coc2_2 and _is_coc2_2_completed) or (is_coc2_3 and _is_coc2_3_completed) or (is_coc2_4 and _is_coc2_4_completed) or (is_coc3_1 and _is_coc3_1_completed) or (is_coc3_2 and _is_coc3_2_completed):
		return
	super._handle_interact()

func _input(event: InputEvent) -> void:
	if (is_coc2_1 and _is_coc2_1_completed) or (is_coc2_2 and _is_coc2_2_completed) or (is_coc2_3 and _is_coc2_3_completed) or (is_coc2_4 and _is_coc2_4_completed) or (is_coc3_1 and _is_coc3_1_completed) or (is_coc3_2 and _is_coc3_2_completed):
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
			return
		if event is InputEventKey:
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton:
			# Do not forward to super._input to avoid capturing mouse
			return
	if is_coc1_1:
		if _coc1_1_phase >= 5 or (_quest_completed_window and is_instance_valid(_quest_completed_window)):
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			if event is InputEventMouseButton:
				# Consume background click so pc_assembly._input does not capture mouse
				return
	elif is_coc1_2 or is_coc1_3:
		if (is_coc1_2 and _coc1_2_step >= 6) or (is_coc1_3 and _coc1_3_step >= 7) or (_quest_completed_window and is_instance_valid(_quest_completed_window)):
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			if event is InputEventMouseButton:
				return
	elif is_coc2_1 and not is_crimping_mode and _coc2_1_rj45_cooldown <= 0.0:
		if _is_near_coc2_1_chair or (is_near_rj45 and is_looking_at_rj45):
			if (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_E) or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and not _is_mobile()):
				enter_crimping_mode()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return
	super._input(event)

func _unhandled_input(event: InputEvent) -> void:
	if not event:
		return

	if (is_coc2_1 and _is_coc2_1_completed) or (is_coc2_2 and _is_coc2_2_completed) or (is_coc2_3 and _is_coc2_3_completed) or (is_coc2_4 and _is_coc2_4_completed) or (is_coc3_1 and _is_coc3_1_completed) or (is_coc3_2 and _is_coc3_2_completed):
		get_viewport().set_input_as_handled()
		return

	if is_coc4_4:
		if event is InputEventKey and event.pressed:
			var k = (event as InputEventKey).keycode
			if k == KEY_1: _equip_hotbar_slot(1); get_viewport().set_input_as_handled(); return
			elif k == KEY_2: _equip_hotbar_slot(2); get_viewport().set_input_as_handled(); return
			elif k == KEY_3: _equip_hotbar_slot(3); get_viewport().set_input_as_handled(); return
			elif k == KEY_4: _equip_hotbar_slot(4); get_viewport().set_input_as_handled(); return
			elif k == KEY_5: _equip_hotbar_slot(5); get_viewport().set_input_as_handled(); return
			elif k == KEY_Q or k == KEY_G: _unequip_active_tool(); get_viewport().set_input_as_handled(); return

		elif event is InputEventMouseButton and event.pressed:
			var mb = event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_WHEEL_UP:
				var next_slot = _coc4_4_selected_hotbar_slot - 1
				if next_slot < 1: next_slot = 5
				_equip_hotbar_slot(next_slot)
				get_viewport().set_input_as_handled()
				return
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				var next_slot = _coc4_4_selected_hotbar_slot + 1
				if next_slot > 5: next_slot = 1
				_equip_hotbar_slot(next_slot)
				get_viewport().set_input_as_handled()
				return

	if _quest_completed_window and is_instance_valid(_quest_completed_window):
		if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
			get_viewport().set_input_as_handled()
			return

	if (is_coc1_2 or is_coc1_3 or is_coc1_4 or is_coc2_4 or is_coc3_1 or is_coc4_5) and _monitor_overlay and is_instance_valid(_monitor_overlay):
		if event is InputEventKey:
			var key_evt = event as InputEventKey
			if key_evt and key_evt.pressed and key_evt.keycode == KEY_ESCAPE:
				if is_coc2_4:
					_monitor_overlay.queue_free()
					_monitor_overlay = null
					pc2_monitor_overlay = null
					Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					_update_task_tracker_position()
					if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
						if not _coc2_4_tasks_status[4]:
							_start_coc2_4_pc2_flashing()
					get_viewport().set_input_as_handled()
					return
				elif is_coc1_2:
					_monitor_overlay.queue_free()
					_monitor_overlay = null
					pc2_monitor_overlay = null
					Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					_create_task_tracker_ui_coc1_2()
					get_viewport().set_input_as_handled()
					return
				elif is_coc1_3:
					_monitor_overlay.queue_free()
					_monitor_overlay = null
					pc2_monitor_overlay = null
					Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					_create_task_tracker_ui_coc1_3()
					get_viewport().set_input_as_handled()
					return
				elif is_coc4_5:
					if _coc4_5_tasks_status[4]:
						get_viewport().set_input_as_handled()
						return
					_close_coc4_5_monitor_overlay()
					get_viewport().set_input_as_handled()
					return
				elif is_coc3_1:
					var root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
					if root and root.has_node("COC3_1_CompletionModal"):
						get_viewport().set_input_as_handled()
						return
					_monitor_overlay.queue_free()
					_monitor_overlay = null
					Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
					_update_task_tracker_coc3_1()
					get_viewport().set_input_as_handled()
					return
				elif is_coc1_4:
					get_viewport().set_input_as_handled()
					return

	if is_coc3_1:
		if _is_coc3_1_completed:
			if event is InputEventKey and (event as InputEventKey).pressed and (event as InputEventKey).keycode == KEY_ESCAPE:
				get_viewport().set_input_as_handled()
				return
		if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
			if event is InputEventKey:
				var key_evt = event as InputEventKey
				if key_evt and key_evt.pressed and key_evt.keycode == KEY_ESCAPE:
					var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
					if _is_coc3_1_completed or (root and (root.has_node("COC3_1_CompletionModal") or root.has_node("ModalInputBlocker"))):
						get_viewport().set_input_as_handled()
						return
					_close_pc1_monitor_overlay()
					if not _is_coc3_1_completed:
						var ch = get_node_or_null("UI/Crosshair")
						if not ch: ch = find_child("Crosshair", true, false)
						if ch: ch.visible = true
					_update_task_tracker_coc3_1()
					get_viewport().set_input_as_handled()
					return

	if is_coc1_4 and _coc1_4_welcome_enter_cb.is_valid() and event is InputEventKey:
		var key_evt = event as InputEventKey
		if key_evt and key_evt.pressed and not key_evt.echo:
			if key_evt.keycode == KEY_ENTER or key_evt.keycode == KEY_KP_ENTER:
				var cb = _coc1_4_welcome_enter_cb
				_coc1_4_welcome_enter_cb = Callable()
				get_viewport().set_input_as_handled()
				cb.call()
				return

	if is_coc1_3 and _coc1_3_awaiting_reboot:
		if event is InputEventKey:
			var key_evt = event as InputEventKey
			if key_evt and key_evt.pressed and not key_evt.echo:
				if key_evt.keycode == KEY_ESCAPE:
					return
				_coc1_3_awaiting_reboot = false
				get_viewport().set_input_as_handled()
				_reboot_coc1_3_post_screen()
				return
		elif event is InputEventMouseButton:
			var mb_evt = event as InputEventMouseButton
			if mb_evt and mb_evt.pressed:
				_coc1_3_awaiting_reboot = false
				get_viewport().set_input_as_handled()
				_reboot_coc1_3_post_screen()
				return

	if _is_post_listening and event is InputEventKey:
		var key_evt = event as InputEventKey
		if key_evt and key_evt.pressed:
			if key_evt.keycode == KEY_F12 or key_evt.keycode == KEY_DELETE or key_evt.keycode == KEY_F2:
				_is_post_listening = false
				get_viewport().set_input_as_handled()
				_on_post_bios_key_pressed()
				return

	if _bios_overlay and is_instance_valid(_bios_overlay) and event is InputEventKey:
		var key_evt = event as InputEventKey
		if key_evt and key_evt.pressed:
			get_viewport().set_input_as_handled()
			_handle_bios_keyboard_input(key_evt.keycode)
			return

	if is_coc1_1 and is_assembly_mode:
		var is_interact_action = InputMap.has_action("interact") and event.is_action_pressed("interact")
		var is_e_key = (event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo and (event as InputEventKey).keycode == KEY_E)
		var is_left_click = (event is InputEventMouseButton and (event as InputEventMouseButton).pressed and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT)

		if _coc1_1_phase == 2 and (is_interact_action or is_e_key or is_left_click):
			var part_to_remove = _targeted_disassembly_part if _targeted_disassembly_part != "" else "CasePanel"
			_try_remove_component(part_to_remove)
			get_viewport().set_input_as_handled()
			return
		elif _coc1_1_phase == 3 and (is_interact_action or is_e_key):
			_try_reassemble_coc1_1()
			get_viewport().set_input_as_handled()
			return

	super._unhandled_input(event)

# ------------------------------------------------------------------------------
# DISASSEMBLY & REASSEMBLY DEPENDENCY LOGIC (COC 1.1)
# ------------------------------------------------------------------------------
func _try_reassemble_coc1_1() -> void:
	if not is_coc1_1 or _coc1_1_phase != 3:
		return

	# Case 1: Player is actively holding/dragging a component (same mechanism as Left Click)
	var held_child: DraggableComponent = null
	for child in get_children():
		if child is DraggableComponent and child.is_dragging:
			held_child = child
			break

	if held_child:
		# Attempt 1: Snap using current mouse position (identical to Left Click)
		var mouse_pos = get_viewport().get_mouse_position()
		held_child.try_placement_snap(mouse_pos)

		# Attempt 2: If raycast didn't hit from mouse pos, try center of viewport (crosshair)
		if is_instance_valid(held_child) and held_child.is_dragging:
			var vp = get_viewport()
			if vp:
				held_child.try_placement_snap(vp.get_visible_rect().size * 0.5)

		# Attempt 3: If still dragging, direct snap to matching SnapZone if dependencies are met
		if is_instance_valid(held_child) and held_child.is_dragging and held_child.component_data:
			var target_pname = held_child.component_data.part_name
			var sm = get_state_manager()
			if sm and sm.are_dependencies_met(held_child.component_data.required_dependencies):
				var snap_zone = get_node_or_null("SnapZone_" + target_pname)
				if not snap_zone: snap_zone = find_child("SnapZone_" + target_pname, true, false)
				if snap_zone and snap_zone.has_method("try_snap_component"):
					snap_zone.call("try_snap_component", held_child)
				else:
					selected_part_name = target_pname
					install_selected_part()
					if is_instance_valid(held_child):
						held_child.queue_free()
		return

	# Case 2: Player is NOT holding a component, but presses [E] to install
	var sm = get_state_manager()
	if not sm: return

	var part_to_install = _targeted_assembly_part
	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	if part_to_install == "":
		for p in core_parts:
			if not sm.is_part_installed(p):
				var deps = _assembly_dependencies.get(p, [])
				var ok = true
				if p == "CasePanel":
					for req in ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]:
						if not sm.is_part_installed(req): ok = false; break
				else:
					for d in deps:
						if not sm.is_part_installed(d): ok = false; break
				if ok:
					part_to_install = p
					break

	if part_to_install != "":
		# Find component data in inventory
		var comp_data: PCComponentData = null
		for item in sm.inventory:
			if item.part_name == part_to_install:
				comp_data = item
				break

		if comp_data:
			if sm.are_dependencies_met(comp_data.required_dependencies):
				if part_to_install == "CasePanel":
					var all_internals = true
					for req in ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]:
						if not sm.is_part_installed(req): all_internals = false; break
					if not all_internals:
						var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
						if status_label:
							status_label.text = "Install all internal components first before Side Panel!"
							status_label.modulate = Color(1.0, 0.35, 0.35)
						return

				_spawn_single_draggable(comp_data)
				var spawned: DraggableComponent = null
				for child in get_children():
					if child is DraggableComponent and child.is_dragging:
						spawned = child
						break
				if spawned:
					var snap_zone = get_node_or_null("SnapZone_" + part_to_install)
					if not snap_zone: snap_zone = find_child("SnapZone_" + part_to_install, true, false)
					if snap_zone and snap_zone.has_method("try_snap_component"):
						snap_zone.call("try_snap_component", spawned)
					else:
						selected_part_name = part_to_install
						install_selected_part()
						if is_instance_valid(spawned):
							spawned.queue_free()
		else:
			selected_part_name = part_to_install
			install_selected_part()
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
	if is_coc1_1:
		_update_task_tracker_coc1_1()
		update_hud()
		_refresh_checklist_items_unified_active()

		# PSU Removal: Hide Cable Clips 1 to 6
		if part_name == "PSU":
			for clip_name in ["Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4", "Cable_Clip_Box5", "Cable_Clip_Box6"]:
				var clip_node = get_node_or_null("AssemblyArea/" + clip_name)
				if not clip_node:
					clip_node = find_child(clip_name, true, false)
				if clip_node:
					clip_node.visible = false
					for c in clip_node.get_children():
						if "visible" in c: c.visible = false

		# Motherboard Removal: Hide Vga_Cable and its children
		if part_name == "Motherboard":
			var vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
			if not vga_node:
				vga_node = find_child("Vga_Cable", true, false)
			if vga_node:
				vga_node.visible = false
				for c in vga_node.get_children():
					if "visible" in c: c.visible = false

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
		_coc1_1_phase = 3 # Transition to Phase 3: Reassembly phase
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
	Global.play_click()
	if is_coc1_1:
		for child in get_children():
			if child is DraggableComponent:
				if child.component_data and child.component_data.part_name == pname:
					child.queue_free()
		if has_method("clear_all_holograms"):
			clear_all_holograms()
		update_hud()
		_refresh_checklist_items_unified_active()
	_on_part_snapped(pname)

func _on_part_snapped(pname: String) -> void:
	if not is_coc1_1: return
	update_hud()
	_update_task_tracker_coc1_1()
	_refresh_checklist_items_unified_active()

	# PSU Installation: Show Cable Clips 1 to 6
	if pname == "PSU":
		for clip_name in ["Cable_Clip_Box", "Cable_Clip_Box2", "Cable_Clip_Box3", "Cable_Clip_Box4", "Cable_Clip_Box5", "Cable_Clip_Box6"]:
			var clip_node = get_node_or_null("AssemblyArea/" + clip_name)
			if not clip_node:
				clip_node = find_child(clip_name, true, false)
			if clip_node:
				clip_node.visible = true
				for c in clip_node.get_children():
					if "visible" in c: c.visible = true

	# Motherboard Installation: Show Vga_Cable and its children
	if pname == "Motherboard":
		var vga_node = get_node_or_null("AssemblyArea/Vga_Cable")
		if not vga_node:
			vga_node = find_child("Vga_Cable", true, false)
		if vga_node:
			vga_node.visible = true
			for c in vga_node.get_children():
				if "visible" in c: c.visible = true
	var sm = get_state_manager()
	if not sm: return
	
	var all_installed = true
	var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
	for p in core_parts:
		if not sm.is_part_installed(p):
			all_installed = false
			break

	if (pname == "CasePanel" or all_installed) and _coc1_1_phase == 3:
		_coc1_1_phase = 4 # Transition to Phase 4: Reconnect Power Cable & VGA Cable
		exit_assembly_mode() # Stand player up / return camera view to rear table!

		# Re-enable socket area colliders so raycasts hit socket targets during Phase 4
		var remove_vga = get_node_or_null("AssemblyArea/Remove_Vga_Cable")
		if not remove_vga: remove_vga = find_child("Remove_Vga_Cable", true, false)
		if remove_vga: _enable_hierarchy_recursive(remove_vga)

		var remove_plug = get_node_or_null("AssemblyArea/Remove_Plug_Cable")
		if not remove_plug: remove_plug = find_child("Remove_Plug_Cable", true, false)
		if remove_plug: _enable_hierarchy_recursive(remove_plug)

		_update_task_tracker_coc1_1()
		_refresh_checklist_items_unified_active()
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "PC Reassembled! Please reconnect the Power Cable and VGA Cable."
			status_label.modulate = Color(0.3, 0.9, 1.0)

# Override installation attempt to enforce assembly dependencies
func install_selected_part() -> void:
	# Block re-installation during initial or disassembly phase (must be in phase 3: Reassembly Phase)
	if is_coc1_1 and _coc1_1_phase != 3:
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

	if all_installed and _coc1_1_phase == 3:
		_coc1_1_phase = 4
		exit_assembly_mode()
		_update_task_tracker_coc1_1()

func _show_coc1_1_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window): return

	var tracker = get_node_or_null("UI/TaskProgressTracker")
	if tracker: tracker.visible = false

	var chk_btn = get_node_or_null("UI/ChecklistButton")
	if chk_btn: chk_btn.visible = false

	var chk_panel = get_node_or_null("UI/ChecklistOverlayPanel")
	if chk_panel: chk_panel.visible = false

	var crosshair = get_node_or_null("UI/Crosshair")
	if crosshair: crosshair.visible = false

	var status_bar = get_node_or_null("UI/StatusPanel")
	if status_bar: status_bar.visible = false

	var back_btn = get_node_or_null("UI/ExitMonitorBtn")
	if not back_btn: back_btn = get_node_or_null("UI/BackButton")
	if not back_btn: back_btn = get_node_or_null("UI/BackBtn")
	if back_btn: back_btn.visible = false

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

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
	_quest_completed_window.offset_left = -240
	_quest_completed_window.offset_right = 240
	_quest_completed_window.offset_top = -150
	_quest_completed_window.offset_bottom = 150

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
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 1.1 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Disassemble & Reassemble Desktop Hardware\nStatus: SUCCESS!\n\nAll internal components disassembled, inspected, reassembled, and verified successfully on the workbench."
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(180, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	Global.update_quest_progress(11, 100.0)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if is_instance_valid(_quest_completed_window):
			_quest_completed_window.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ------------------------------------------------------------------------------
# COC 1.2 FLOW OVERRIDES
# ------------------------------------------------------------------------------
func _pickup_usb_desk() -> void:
	super._pickup_usb_desk()
	if is_coc1_2:
		_stop_coc1_2_usb_flashing()
	elif is_coc1_3:
		_stop_coc1_3_usb_flashing()

func _pickup_usb_pc() -> void:
	if is_coc1_3:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "USB Drive is inserted in PC. Proceed to power on PC!"
			status_label.modulate = Color(0.4, 0.9, 1.0)
		return
	super._pickup_usb_pc()
	if is_coc1_4 and _coc1_4_is_installing:
		_fail_coc1_4_installation_usb_removed()

func _insert_usb() -> void:
	if (is_coc1_2 or is_coc1_3) and usb_quest_state != USBQuestState.HAS_USB:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Pick up the USB from desk first!"
			status_label.modulate = Color.RED
		return
	super._insert_usb()
	if is_coc1_2:
		_stop_coc1_2_usb_flashing()
		if usb_quest_state == USBQuestState.INSERTED and _coc1_2_step == 0:
			_coc1_2_step = 1
			_update_task_tracker_coc1_2()
	elif is_coc1_3:
		_stop_coc1_3_usb_flashing()
		if usb_quest_state == USBQuestState.INSERTED and _coc1_3_step == 0:
			_coc1_3_step = 1
			_update_task_tracker_coc1_3()

func _toggle_ups(ups_name: String, ups_index: int) -> void:
	if is_coc1_1:
		return
	super._toggle_ups(ups_name, ups_index)
	if is_coc2_3 and ups_index == 2 and _get_ups_power(2):
		_coc2_3_tasks_status[0] = true
		_stop_coc2_3_pc2_flashing()
		_update_task_tracker_coc2_3()
		_refresh_checklist_items_unified_active()
	elif is_coc2_4 and (ups_index == 2 or ups_name == "UPS2"):
		var u_on = _get_ups_power(2)
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if u_on:
			if status_label:
				status_label.text = "UPS2 is ON. Turn ON PC 2 Power button next!"
				status_label.modulate = Color(0.3, 0.9, 1.0)
		else:
			_set_pc_power(2, false)
			_coc2_4_tasks_status[4] = false
			_update_task_tracker_coc2_4()
			if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
				_start_coc2_4_pc2_flashing()

func _toggle_ups_main() -> void:
	if is_coc1_1:
		return
	super._toggle_ups_main()
	if is_coc1_2 and ups_main_power_on and _coc1_2_step == 1:
		_coc1_2_step = 2
		_update_task_tracker_coc1_2()
	elif is_coc1_3 and ups_main_power_on and _coc1_3_step == 1:
		_coc1_3_step = 2
		_update_task_tracker_coc1_3()
	elif is_coc2_3 and ups_main_power_on:
		_coc2_3_tasks_status[0] = true
		_stop_coc2_3_pc2_flashing()
		_update_task_tracker_coc2_3()
		_refresh_checklist_items_unified_active()
	elif is_coc2_4:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if ups_main_power_on:
			if status_label:
				status_label.text = "UPS Main is ON. Turn ON the PC Power button next!"
				status_label.modulate = Color(0.3, 0.9, 1.0)
		else:
			Global.is_pc_power_on = false
			_set_pc_power_visuals(false)
			_coc2_4_tasks_status[0] = false
			_start_coc2_4_pc_main_flashing()
			_update_task_tracker_coc2_4()
			_refresh_checklist_items_unified_active()

func _press_power_button() -> void:
	if is_coc1_1:
		return
	if not ups_main_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "⚠️ No Power! Turn ON the UPS Main Power switch first."
			status_label.modulate = Color.RED
		return

	Global.is_pc_power_on = not Global.is_pc_power_on
	_set_pc_power_visuals(Global.is_pc_power_on)
	_set_light_indicator_color(Color.GREEN if Global.is_pc_power_on else Color.RED)

	if is_coc1_2 and Global.is_pc_power_on and _coc1_2_step == 2:
		_coc1_2_step = 3
		_update_task_tracker_coc1_2()
	elif is_coc1_3 and Global.is_pc_power_on and _coc1_3_step == 2:
		_coc1_3_step = 3
		_update_task_tracker_coc1_3()
	elif is_coc2_4:
		if Global.is_pc_power_on:
			_coc2_4_tasks_status[0] = true
			_stop_coc2_4_pc_main_flashing()
			_update_task_tracker_coc2_4()
			_refresh_checklist_items_unified_active()
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "PC_Main is ON! Press [E] to interact with Monitor Screen."
				status_label.modulate = Color.GREEN
		else:
			_coc2_4_tasks_status[0] = false
			_start_coc2_4_pc_main_flashing()
			_update_task_tracker_coc2_4()
			_refresh_checklist_items_unified_active()
	elif is_coc3_1:
		_check_coc3_1_task1_completion()

func _update_server_room_hover() -> void:
	if is_coc1_1:
		hovered_server_button = ""
		return
	super._update_server_room_hover()

func _update_power_button_hover() -> void:
	if is_coc1_1:
		_power_button_is_hovered = false
		return
	super._update_power_button_hover()

func _handle_server_room_click() -> bool:
	if is_coc1_1:
		return false
	if is_coc3_1:
		if hovered_server_button in ["PC1_LAN_CABLE_INSERT", "LANCABLE_INSERT_TO_PC1"]:
			if hovered_server_button == "PC1_LAN_CABLE_INSERT":
				if not connected_pc1_side:
					connected_pc1_side = true
					_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
					active_cable_pair_index = 1
					_coc3_1_tasks_status[0] = true
					_stop_coc3_1_pc1_flashing()
					_start_coc3_1_switch_flashing()
					_update_task_tracker_coc3_1()
					_refresh_checklist_items_unified_active()
					var plug_sfx = load("res://Sounds/pickupitem.mp3")
					if plug_sfx:
						var ap = AudioStreamPlayer.new()
						ap.stream = plug_sfx
						add_child(ap)
						ap.play()
						ap.finished.connect(ap.queue_free)
					var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
					if status_label:
						status_label.text = "LAN Cable connected to PC 1! Now connect to Server Switch."
						status_label.modulate = Color(0.3, 0.9, 1.0)
					return true
				else:
					return true
			elif hovered_server_button == "LANCABLE_INSERT_TO_PC1":
				if not connected_pc1_side:
					var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
					if status_label:
						status_label.text = "Connect LAN Cable to PC 1 first!"
						status_label.modulate = Color.RED
					return true
				if not inserted_switch_pc1:
					inserted_switch_pc1 = true
					connected_cable_pc1 = true
					_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
					_show_full_blue_cable("RJ45_TO_PC1_Cable_Mesh")
					_remove_stub_wire("SERVER_SWITCH/RJ45_TO_PC1", "SwitchPC1_StubWire")
					_remove_stub_wire("pc_1/RJ45_TO_PC1", "PC1_StubWire")
					if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = false
					if _active_intermediate_cable_mesh: _active_intermediate_cable_mesh.visible = false
					is_holding_lan_cable = false
					active_cable_pair_index = 0
					_coc3_1_tasks_status[1] = true
					_stop_coc3_1_switch_flashing()
					_update_task_tracker_coc3_1()
					_refresh_checklist_items_unified_active()
					var plug_sfx = load("res://Sounds/pickupitem.mp3")
					if plug_sfx:
						var ap = AudioStreamPlayer.new()
						ap.stream = plug_sfx
						add_child(ap)
						ap.play()
						ap.finished.connect(ap.queue_free)
					var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
					if status_label:
						status_label.text = "LAN Cable connected to Server Switch! Now turn on Server Switch."
						status_label.modulate = Color.GREEN
					return true
				else:
					return true
		elif hovered_server_button == "SERVER_POWER_BUTTON":
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if not inserted_switch_pc1:
				if status_label:
					status_label.text = "Connect LAN Cable to Server Switch first!"
					status_label.modulate = Color.RED
				return true
			if server_switch_power_on:
				if status_label:
					status_label.text = "Server Switch is turned ON"
					status_label.modulate = Color.GREEN
				return true
			server_switch_power_on = true
			_coc3_1_tasks_status[2] = true
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()
			_start_coc3_1_ups1_flashing()
			var switch_sfx = load("res://Sounds/switch.mp3")
			if switch_sfx:
				var ap = AudioStreamPlayer.new()
				ap.stream = switch_sfx
				add_child(ap)
				ap.play()
				ap.finished.connect(ap.queue_free)
			if status_label:
				status_label.text = "Server Switch is ON! Now turn on UPS 1."
				status_label.modulate = Color.GREEN
			return true
		elif hovered_server_button in ["POWER_BUTTON_UPS1", "UPS1"]:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if not server_switch_power_on:
				if status_label:
					status_label.text = "Turn ON Server Switch first!"
					status_label.modulate = Color.RED
				return true
			if ups1_power_on:
				if status_label:
					status_label.text = "UPS 1 is turned ON"
					status_label.modulate = Color.GREEN
				return true
			ups1_power_on = true
			_set_ups_power(1, true)
			_stop_coc3_1_ups1_flashing()
			var ups_parent = get_node_or_null("UPS1")
			if not ups_parent: ups_parent = find_child("UPS1", true, false)
			if ups_parent:
				var yellow_node = _find_node_recursive(ups_parent, "LIGHT_YELLOW_UPS1")
				var green_node = _find_node_recursive(ups_parent, "LIGHT_GREEN_UPS1")
				if yellow_node: yellow_node.visible = false
				if green_node: green_node.visible = true
			var pc_parent = get_node_or_null("pc_1")
			if not pc_parent: pc_parent = find_child("pc_1", true, false)
			if pc_parent:
				var indicator = _find_node_recursive(pc_parent, "PC_1_LIGHT_INDECATOR")
				if indicator:
					_set_pc_indicator_color(indicator, Color(1.0, 0.1, 0.1))
					indicator.visible = true
			_coc3_1_tasks_status[3] = true
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()
			var ups_sfx = load("res://Sounds/switch.mp3")
			if ups_sfx:
				var ap = AudioStreamPlayer.new()
				ap.stream = ups_sfx
				add_child(ap)
				ap.play()
				ap.finished.connect(ap.queue_free)
			if status_label:
				status_label.text = "UPS 1 is ON! Now turn on PC 1."
				status_label.modulate = Color.GREEN
			return true
		elif hovered_server_button in ["PC_1_POWER_BUTTON", "POWER_BUTTON_PC1", "PC1_POWER_BUTTON"]:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if not server_switch_power_on:
				if status_label:
					status_label.text = "Turn ON Server Switch first!"
					status_label.modulate = Color.RED
				return true
			if not ups1_power_on:
				if status_label:
					status_label.text = "Turn ON UPS 1 first!"
					status_label.modulate = Color.RED
				return true
			if _get_pc_power(1):
				if status_label:
					status_label.text = "PC 1 is turned ON. Press [E] on screen to access."
					status_label.modulate = Color.GREEN
				return true
			_set_pc_power(1, true)
			var pc_parent = get_node_or_null("pc_1")
			if pc_parent:
				var indicator = _find_node_recursive(pc_parent, "PC_1_LIGHT_INDECATOR")
				if indicator:
					_set_pc_indicator_color(indicator, Color(0.0, 1.0, 0.0))
					indicator.visible = true
				var screen_node = _find_node_recursive(pc_parent, "PC_1_SCREEN")
				if screen_node:
					_apply_boot_screen_to_node(screen_node)
			_coc3_1_tasks_status[4] = true
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()
			if status_label:
				status_label.text = "PC 1 is ON! Press [E] to access PC 1 screen."
				status_label.modulate = Color.GREEN
			return true
		elif hovered_server_button == "PC_1_SCREEN":
			if not _get_pc_power(1):
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "PC 1 must be turned on first!"
					status_label.modulate = Color.RED
				return true
			_start_coc3_1_pc1_screen_sequence()
			return true
	if is_coc2_4:
		if hovered_server_button in ["UPS_2", "UPS2", "POWER_BUTTON_UPS2"]:
			_toggle_ups("UPS2", 2)
			return true
		elif hovered_server_button == "PC_2_POWER_BUTTON":
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if not _get_ups_power(2):
				if status_label:
					status_label.text = "⚠️ No Power! Turn ON UPS2 first."
					status_label.modulate = Color.RED
				return true
			var new_pc2_state = not _get_pc_power(2)
			_set_pc_power(2, new_pc2_state)
			if new_pc2_state:
				if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
					_coc2_4_tasks_status[4] = true
					_stop_coc2_4_pc2_flashing()
					_update_task_tracker_coc2_4()
					_refresh_checklist_items_unified_active()
				if status_label:
					status_label.text = "PC 2 is ON! Press [E] to access screen."
					status_label.modulate = Color.GREEN
			else:
				_coc2_4_tasks_status[4] = false
				_update_task_tracker_coc2_4()
				if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
					_start_coc2_4_pc2_flashing()
			return true
		elif hovered_server_button == "PC_2_SCREEN":
			if not _get_pc_power(2):
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "PC_2 must be turned on first!"
					status_label.modulate = Color.RED
				return true
			_launch_coc2_4_pc2_monitor_ui()
			return true
	if (is_coc2_3 or is_coc2_4 or is_coc3_5 or is_coc4_1 or is_coc4_2 or is_coc4_3) and hovered_server_button == "PC_2_SCREEN":
		var pc2_powered = _get_pc_power(2) if is_coc2_4 else (Global.is_pc_power_on or _get_pc_power(2))
		if pc2_powered:
			if is_coc3_5 or is_coc4_1 or is_coc4_2 or is_coc4_3:
				_launch_phase2_monitor_ui()
				if is_coc3_5 and not _coc3_5_tasks_status[0]:
					_coc3_5_tasks_status[0] = true
					_refresh_checklist_items_unified_active()
			elif is_coc2_4:
				_launch_coc2_4_pc2_monitor_ui()
			else:
				_launch_coc2_3_monitor_ui()
			return true
		else:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "PC_2 must be turned on first!"
				status_label.modulate = Color.RED
			return true
	return super._handle_server_room_click()

func _interact_main_pc_monitor() -> void:
	if not Global.is_pc_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Turn on the PC power button first!"
			status_label.modulate = Color.RED
		return

	if is_coc1_3:
		if usb_quest_state != USBQuestState.INSERTED:
			_show_no_bootable_device_overlay()
		else:
			_launch_phase2_monitor_ui()
	elif is_coc1_2:
		if usb_quest_state != USBQuestState.INSERTED:
			_show_no_bootable_device_overlay()
		else:
			_launch_phase2_monitor_ui()
	elif is_coc2_2:
		_launch_coc2_2_monitor_ui()
	elif is_coc2_3:
		_launch_coc2_3_monitor_ui()
	elif is_coc2_4:
		_launch_coc2_4_main_pc_monitor_ui()
	elif is_coc3_1:
		_launch_coc3_1_pc1_monitor_ui()
	elif is_coc3_2:
		_launch_coc3_2_pc1_monitor_ui()
	elif is_coc4_5:
		_launch_coc4_5_monitor_ui()
	elif is_coc4_6:
		_launch_coc4_6_monitor_ui()

func _close_coc4_5_monitor_overlay() -> void:
	if (is_coc4_5 and _coc4_5_tasks_status[4]) or (is_coc4_6 and _coc4_6_tasks_status[4]):
		return
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc1_monitor_overlay = null
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# ------------------------------------------------------------------------------
# COC 4.5 MONITOR UI & NETWORK TROUBLESHOOTING FLOW
# ------------------------------------------------------------------------------
func _launch_coc4_5_monitor_ui() -> void:
	if not _coc4_5_tasks_status[1]:
		return

	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "COC4_5_MonitorOverlay"
	_monitor_overlay.layer = 100
	pc1_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)
	add_child(_monitor_overlay)

	# PC_2 Desktop Background Screen Texture
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	if main_tex:
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_main_pc_3d(main_tex)
	else:
		var bg_fallback = ColorRect.new()
		bg_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_fallback.color = Color(0.08, 0.12, 0.2)
		root.add_child(bg_fallback)
	root.add_child(screen_tex_rect)

	# PC_2 Style Top-Right Exit Monitor [ESC] Button
	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorButton"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	exit_btn.pressed.connect(_close_coc4_5_monitor_overlay)
	root.add_child(exit_btn)

	# Instantiate the exact starting screen Task Progress Checklist panel (ChecklistOverlayPanel) on the Monitor
	_toggle_task_checklist_overlay(root)

	# PC_2 Style Start Menu Popup (Initially Hidden, positioned above bottom-left logo)
	var start_menu = PanelContainer.new()
	start_menu.name = "PC2StartMenu"
	start_menu.anchor_left = 0.0
	start_menu.anchor_top = 1.0
	start_menu.anchor_right = 0.0
	start_menu.anchor_bottom = 1.0
	start_menu.offset_left = 15.0
	start_menu.offset_top = -360.0
	start_menu.offset_right = 265.0
	start_menu.offset_bottom = -60.0
	start_menu.visible = false

	var sm_style = StyleBoxFlat.new()
	sm_style.bg_color = Color(0.1, 0.12, 0.16, 0.96)
	sm_style.border_color = Color(0.3, 0.35, 0.45, 0.9)
	sm_style.border_width_left = 1
	sm_style.border_width_top = 1
	sm_style.border_width_right = 1
	sm_style.border_width_bottom = 1
	sm_style.set_corner_radius_all(6)
	sm_style.set_content_margin_all(8)
	start_menu.add_theme_stylebox_override("panel", sm_style)
	root.add_child(start_menu)

	var sm_vbox = VBoxContainer.new()
	sm_vbox.add_theme_constant_override("separation", 6)
	start_menu.add_child(sm_vbox)

	var sm_header = Label.new()
	sm_header.text = "WaysOS — Main PC"
	sm_header.add_theme_font_size_override("font_size", 14)
	sm_header.add_theme_color_override("font_color", Color(1, 1, 1))
	sm_vbox.add_child(sm_header)

	var sm_sep = ColorRect.new()
	sm_sep.custom_minimum_size = Vector2(0, 1)
	sm_sep.color = Color(0.3, 0.35, 0.45)
	sm_vbox.add_child(sm_sep)

	# Start Menu Search Bar ("Type here to search...")
	var sm_search = LineEdit.new()
	sm_search.placeholder_text = "Type here to search..."
	sm_search.custom_minimum_size = Vector2(0, 28)
	sm_vbox.add_child(sm_search)

	# Pinned Apps
	var pinned_lbl = Label.new()
	pinned_lbl.text = "Pinned Apps"
	pinned_lbl.add_theme_font_size_override("font_size", 11)
	pinned_lbl.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8))
	sm_vbox.add_child(pinned_lbl)

	var sm_cmd_btn = Button.new()
	sm_cmd_btn.text = "💻 Command Prompt (cmd.exe)"
	sm_cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_cmd_btn.flat = true
	sm_cmd_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_cmd_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_cmd_btn.pressed.connect(func():
		start_menu.visible = false
		_show_coc4_5_terminal_window(root)
	)
	sm_vbox.add_child(sm_cmd_btn)

	var sm_browser_btn = Button.new()
	sm_browser_btn.text = "🌐 Web Browser"
	sm_browser_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_browser_btn.flat = true
	sm_browser_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_browser_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_browser_btn.pressed.connect(func():
		start_menu.visible = false
		_show_coc4_5_browser_window(root)
	)
	sm_vbox.add_child(sm_browser_btn)

	var sm_run_btn = Button.new()
	sm_run_btn.text = "▶ Run... [Win + R]"
	sm_run_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_run_btn.flat = true
	sm_run_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_run_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_run_btn.pressed.connect(func():
		start_menu.visible = false
		_show_coc4_5_terminal_window(root)
	)
	sm_vbox.add_child(sm_run_btn)

	# Invisible Clickable Area over the Wallpaper's Bottom-Left Logo
	var start_logo_btn = Button.new()
	start_logo_btn.flat = true
	start_logo_btn.text = ""
	start_logo_btn.anchor_left = 0.0
	start_logo_btn.anchor_top = 1.0
	start_logo_btn.anchor_right = 0.0
	start_logo_btn.anchor_bottom = 1.0
	start_logo_btn.offset_left = 0.0
	start_logo_btn.offset_top = -65.0
	start_logo_btn.offset_right = 75.0
	start_logo_btn.offset_bottom = 0.0
	start_logo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb = StyleBoxEmpty.new()
	start_logo_btn.add_theme_stylebox_override("normal", empty_sb)
	start_logo_btn.add_theme_stylebox_override("hover", empty_sb)
	start_logo_btn.add_theme_stylebox_override("pressed", empty_sb)
	start_logo_btn.add_theme_stylebox_override("focus", empty_sb)
	var last_start_toggle_time = [0]
	start_logo_btn.pressed.connect(func():
		var now = Time.get_ticks_msec()
		if now - last_start_toggle_time[0] < 250:
			return
		last_start_toggle_time[0] = now
		start_menu.visible = not start_menu.visible
	)
	root.add_child(start_logo_btn)

func _update_coc4_5_hud(_unused_root: Control = null) -> void:
	_refresh_checklist_items_unified_active()

func _show_coc4_5_terminal_window(root: Control) -> void:
	if not root: return
	_open_cmd_terminal_overlay(root, "Command Prompt (Administrator) - PC_Main", "C:\\Users\\Administrator>", func(cmd_str: String, output_rtl: RichTextLabel):
		_handle_coc4_5_cmd_command(cmd_str, output_rtl)
	)

func _handle_coc4_5_cmd_command(raw_cmd: String, output_rtl: RichTextLabel) -> void:
	if not is_coc4_5:
		return

	var cmd = raw_cmd.strip_edges()
	var lower_cmd = cmd.to_lower()
	var parts = lower_cmd.split(" ", false)
	var root = _monitor_overlay.get_node_or_null("PC1MonitorRoot") if (_monitor_overlay and is_instance_valid(_monitor_overlay)) else null

	if parts.size() > 0:
		var main_op = parts[0]
		if main_op == "ipconfig":
			var is_renew = (parts.size() > 1 and parts[1] == "/renew") or lower_cmd.replace(" ", "") == "ipconfig/renew"
			output_rtl.append_text("\nWindows IP Configuration\n\nEthernet adapter Ethernet 1:\n\n   Connection-specific DNS Suffix  . : ways.local\n   Link-local IPv4 Address . . . . . : fe80::d9f2:7c11%12\n   IPv4 Address. . . . . . . . . . . : 192.168.1.105\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.1.1\n")
			if not _coc4_5_tasks_status[2]:
				_coc4_5_tasks_status[2] = true
				_refresh_checklist_items_unified_active()
				if root: _update_coc4_5_hud(root)

		elif main_op == "ping" and parts.size() > 1:
			var target = parts[1]
			if target == "192.168.1.1":
				output_rtl.append_text("\nPinging 192.168.1.1 with 32 bytes of data:\nReply from 192.168.1.1: bytes=32 time<1ms TTL=64\nReply from 192.168.1.1: bytes=32 time<1ms TTL=64\nReply from 192.168.1.1: bytes=32 time<1ms TTL=64\nReply from 192.168.1.1: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.1.1:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n")
				_coc4_5_ping_gateway_done = true
				if _coc4_5_ping_gateway_done and _coc4_5_ping_dns_done and not _coc4_5_tasks_status[3]:
					_coc4_5_tasks_status[3] = true
					_refresh_checklist_items_unified_active()
					if root: _update_coc4_5_hud(root)
			elif target == "8.8.8.8":
				output_rtl.append_text("\nPinging 8.8.8.8 with 32 bytes of data:\nReply from 8.8.8.8: bytes=32 time=12ms TTL=118\nReply from 8.8.8.8: bytes=32 time=11ms TTL=118\nReply from 8.8.8.8: bytes=32 time=13ms TTL=118\nReply from 8.8.8.8: bytes=32 time=10ms TTL=118\n\nPing statistics for 8.8.8.8:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n")
				_coc4_5_ping_dns_done = true
				if _coc4_5_ping_gateway_done and _coc4_5_ping_dns_done and not _coc4_5_tasks_status[3]:
					_coc4_5_tasks_status[3] = true
					_refresh_checklist_items_unified_active()
					if root: _update_coc4_5_hud(root)
			else:
				output_rtl.append_text("\nPinging " + target + " with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for " + target + ":\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n")

		elif main_op == "cls":
			output_rtl.clear()
			output_rtl.append_text("WayOS [Version 10.0.19045.3803]\n(c) WayOS. All rights reserved.\n")
		else:
			output_rtl.append_text("'" + cmd + "' is not recognized as an internal or external command, operable program or batch file.\n")

func _show_coc4_5_browser_window(root: Control) -> void:
	if not root: return
	var existing = root.get_node_or_null("COC4_5_BrowserWin")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "COC4_5_BrowserWin"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -340.0
	win.offset_right = 340.0
	win.offset_top = -230.0
	win.offset_bottom = 230.0

	var win_style = StyleBoxFlat.new()
	win_style.bg_color = Color(0.1, 0.12, 0.16, 0.98)
	var tasks_1_to_4_complete = _coc4_5_tasks_status[0] and _coc4_5_tasks_status[1] and _coc4_5_tasks_status[2] and _coc4_5_tasks_status[3]
	win_style.border_color = Color(0.3, 0.8, 0.4) if tasks_1_to_4_complete else Color(0.9, 0.35, 0.3)
	win_style.border_width_left = 2
	win_style.border_width_top = 2
	win_style.border_width_right = 2
	win_style.border_width_bottom = 2
	win_style.set_corner_radius_all(8)
	win.add_theme_stylebox_override("panel", win_style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	win.add_child(vbox)

	var title_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "  WaysBrowser — " + ("Network Status" if tasks_1_to_4_complete else "Network Diagnostics")
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.5) if tasks_1_to_4_complete else Color(1.0, 0.4, 0.3))
	title_hbox.add_child(title_lbl)

	var close_b = Button.new()
	close_b.text = " ✖ "
	close_b.pressed.connect(func(): win.queue_free())
	title_hbox.add_child(close_b)
	vbox.add_child(title_hbox)

	var addr_hbox = HBoxContainer.new()
	var url_input = LineEdit.new()
	url_input.text = "https://www.google.com"
	url_input.editable = false
	url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	addr_hbox.add_child(url_input)
	vbox.add_child(addr_hbox)
	vbox.add_child(HSeparator.new())

	var content = VBoxContainer.new()
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	content.add_theme_constant_override("separation", 10)
	vbox.add_child(content)

	if not tasks_1_to_4_complete:
		var err_icon = Label.new()
		err_icon.text = "⚠️ No Internet Connection — Diagnostics Required"
		err_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_icon.add_theme_font_size_override("font_size", 20)
		err_icon.add_theme_color_override("font_color", Color(1.0, 0.4, 0.3))
		content.add_child(err_icon)

		var err_msg = Label.new()
		err_msg.text = "Please run 'ipconfig /renew' and verify Gateway & DNS pings in the Command Prompt before browsing."
		err_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		err_msg.add_theme_font_size_override("font_size", 13)
		err_msg.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
		content.add_child(err_msg)

		var diag_box = VBoxContainer.new()
		diag_box.alignment = BoxContainer.ALIGNMENT_CENTER
		var t0_str = " [✓] RJ45 Cable Connected" if _coc4_5_tasks_status[0] else " [  ] RJ45 Cable: Pending"
		var t1_str = " [✓] Router Power Cycle" if _coc4_5_tasks_status[1] else " [  ] Router Power Cycle: Pending"
		var t2_str = " [✓] DHCP IP Renewed" if _coc4_5_tasks_status[2] else " [  ] DHCP IP Renewed: Pending (Run ipconfig /renew)"
		var t3_str = " [✓] Ping Gateway & DNS" if _coc4_5_tasks_status[3] else " [  ] Ping Gateway & DNS: Pending (Ping 192.168.1.1 & 8.8.8.8)"
		for s in [t0_str, t1_str, t2_str, t3_str]:
			var l = Label.new()
			l.text = s
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.add_theme_font_size_override("font_size", 12)
			l.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4) if "[✓]" in s else Color(0.8, 0.8, 0.8))
			diag_box.add_child(l)
		content.add_child(diag_box)
	else:
		var status_icon = Label.new()
		status_icon.text = "🌐 Internet Connection: Stable & Online"
		status_icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_icon.add_theme_font_size_override("font_size", 22)
		status_icon.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
		content.add_child(status_icon)

		var details_lbl = Label.new()
		details_lbl.text = "Status: ONLINE\nIPv4 Address: 192.168.1.105\nDefault Gateway: 192.168.1.1\nDNS Server: 8.8.8.8\nConnection Speed: 1 Gbps Full Duplex"
		details_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		details_lbl.add_theme_font_size_override("font_size", 14)
		details_lbl.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
		content.add_child(details_lbl)

		if not _coc4_5_tasks_status[4]:
			_coc4_5_tasks_status[4] = true
			_refresh_checklist_items_unified_active()
			_update_coc4_5_hud(root)
			get_tree().create_timer(1.0).timeout.connect(func():
				if is_coc4_5:
					_show_coc4_5_quest_complete_modal(root)
			)

	# Automatically close/hide the CMD window if open when launching Web Browser
	var cmd_dialog = root.get_node_or_null("CMDWindowDialog")
	if cmd_dialog and is_instance_valid(cmd_dialog):
		cmd_dialog.visible = false

	root.add_child(win)
	root.move_child(win, root.get_child_count() - 1)

func _show_coc4_5_quest_complete_modal(root: Control = null) -> void:
	Global.update_quest_progress(45, 100.0)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label: status_label.text = ""

	# Disable / hide Exit Monitor [ESC] button when Quest Completed modal is shown
	if root:
		var exit_btn = root.get_node_or_null("ExitMonitorButton")
		if exit_btn: exit_btn.visible = false
	elif _monitor_overlay and is_instance_valid(_monitor_overlay):
		var mon_root = _monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if mon_root:
			var exit_btn = mon_root.get_node_or_null("ExitMonitorButton")
			if exit_btn: exit_btn.visible = false

	var modal = PanelContainer.new()
	modal.name = "COC4_5_QuestCompleteModal"
	modal.anchor_left = 0.5
	modal.anchor_right = 0.5
	modal.anchor_top = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_right = 240.0
	modal.offset_top = -140.0
	modal.offset_bottom = 140.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.08, 0.18, 0.96)
	style.border_color = Color(1.0, 0.85, 0.2, 0.9)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.set_corner_radius_all(14)
	style.content_margin_left = 24
	style.content_margin_top = 20
	style.content_margin_right = 24
	style.content_margin_bottom = 20
	modal.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	modal.add_child(vbox)

	var title = Label.new()
	title.text = "🏆 QUEST COMPLETED! 🏆"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	title.add_theme_font_size_override("font_size", 22)
	vbox.add_child(title)

	var name_lbl = Label.new()
	name_lbl.text = "COC 4.5 — Network & Connection Troubleshooting"
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	name_lbl.add_theme_font_size_override("font_size", 13)
	vbox.add_child(name_lbl)

	var score_lbl = Label.new()
	score_lbl.text = "Score: 100% | Status: EXCELLENT"
	score_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
	score_lbl.add_theme_font_size_override("font_size", 14)
	vbox.add_child(score_lbl)

	var btn = Button.new()
	btn.text = "Return to Main Menu"
	btn.custom_minimum_size = Vector2(180, 42)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	btn.pressed.connect(func():
		Global.play_click()
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(btn)

	if root:
		root.add_child(modal)
		root.move_child(modal, root.get_child_count() - 1)
	else:
		var ui_node = get_node_or_null("UI")
		if ui_node: ui_node.add_child(modal)

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

# --- PHASE 2 — Monitor UI Flow: ServerScene PC_2 Reference Monitor UI ---
func _launch_phase2_monitor_ui() -> void:
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 100
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)

	add_child(_monitor_overlay)
	_start_pc2_style_screen_sequence(root)

func _start_pc2_style_screen_sequence(root: Control) -> void:
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D

	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)
	root.add_child(screen_tex_rect)

	# Welcome Box (matching ServerScene PC_2)
	var welcome_box = VBoxContainer.new()
	welcome_box.name = "WelcomeBox"
	welcome_box.anchor_left = 0.5
	welcome_box.anchor_top = 0.5
	welcome_box.anchor_right = 0.5
	welcome_box.anchor_bottom = 0.5
	welcome_box.offset_left = -200.0
	welcome_box.offset_top = 35.0
	welcome_box.offset_right = 200.0
	welcome_box.offset_bottom = 150.0
	welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_box.visible = false

	var user_lbl = Label.new()
	user_lbl.text = "CIRCUIT\\student1" if (is_coc3_5 or is_coc4_1 or is_coc4_2) else "Assembly PC"
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	user_lbl.add_theme_font_size_override("font_size", 28)
	user_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	welcome_box.add_child(user_lbl)

	var enter_btn = Button.new()
	enter_btn.text = "Enter"
	enter_btn.custom_minimum_size = Vector2(120, 36)
	enter_btn.add_theme_font_size_override("font_size", 16)
	enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	welcome_box.add_child(enter_btn)

	root.add_child(welcome_box)

	# Exit Monitor Button top-right (matching ServerScene PC_2)
	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorBtn"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	if is_coc1_4 or is_coc3_2 or is_coc3_3 or is_coc3_4:
		exit_btn.visible = false
	exit_btn.pressed.connect(func():
		if is_coc3_1 and root and root.has_node("COC3_1_CompletionModal"):
			return
		_is_post_listening = false
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		if is_coc1_2:
			_create_task_tracker_ui_coc1_2()
		elif is_coc1_3:
			_create_task_tracker_ui_coc1_3()
	)
	root.add_child(exit_btn)

	# Loading Spinner at bottom-center (matching ServerScene PC_2 position: anchor 0.92)
	var spinner_label = Label.new()
	spinner_label.name = "LoadingSpinner"
	spinner_label.text = "|"
	spinner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spinner_label.anchor_left = 0.5
	spinner_label.anchor_top = 0.92
	spinner_label.anchor_right = 0.5
	spinner_label.anchor_bottom = 0.92
	spinner_label.offset_left = -50.0
	spinner_label.offset_top = -20.0
	spinner_label.offset_right = 50.0
	spinner_label.offset_bottom = 20.0
	spinner_label.add_theme_font_size_override("font_size", 28)
	spinner_label.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	spinner_label.visible = false
	root.add_child(spinner_label)

	# If already booted once or running COC 3.5, jump straight to MAIN SCREEN
	if _main_pc_has_booted or is_coc3_5:
		_main_pc_has_booted = true
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_main_pc_3d(main_tex)
		_setup_pc2_style_desktop_ui(root)
		if is_coc3_1:
			_check_coc3_1_task1_completion()
		return

	if is_coc1_4:
		# Step 1: USB Boot Loading Phase (LOADING SCREEN.png)
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex:
			loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		spinner_label.visible = false
		spinner_label.text = ""

		var round_spinner = RoundLoadingSpinner.new()
		round_spinner.name = "Coc1_4_RoundSpinner"
		round_spinner.anchor_left = 0.5
		round_spinner.anchor_right = 0.5
		round_spinner.anchor_top = 0.91
		round_spinner.anchor_bottom = 0.91
		round_spinner.offset_left = -30.0
		round_spinner.offset_right = 30.0
		round_spinner.offset_top = -30.0
		round_spinner.offset_bottom = 30.0
		root.add_child(round_spinner)

		var load_status_lbl = Label.new()
		load_status_lbl.name = "Coc14LoadStatusLabel"
		load_status_lbl.text = "Loading WaysOS Setup Files..."
		load_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		load_status_lbl.anchor_left = 0.5
		load_status_lbl.anchor_right = 0.5
		load_status_lbl.anchor_top = 0.82
		load_status_lbl.anchor_bottom = 0.82
		load_status_lbl.offset_left = -200
		load_status_lbl.offset_right = 200
		load_status_lbl.offset_top = -15
		load_status_lbl.offset_bottom = 15
		load_status_lbl.add_theme_font_size_override("font_size", 16)
		load_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
		root.add_child(load_status_lbl)

		var timer_load = get_tree().create_timer(2.5)
		timer_load.timeout.connect(func():
			if not is_instance_valid(root): return
			if is_instance_valid(round_spinner): round_spinner.queue_free()
			if is_instance_valid(spinner_label): spinner_label.visible = false
			if is_instance_valid(load_status_lbl): load_status_lbl.queue_free()

			_coc1_4_step = 1
			_update_task_tracker_coc1_4()

			_create_task_tracker_ui_coc1_4(root)

			_start_coc1_4_wizard_step2(root)
		)
		return

	# Step 1: BOOT SCREEN for 5 seconds (COC 1.3) or 3 seconds (COC 1.2)
	var round_spinner: RoundLoadingSpinner = null
	var spin_tween: Tween = null
	if is_coc1_2 or is_coc1_3:
		spinner_label.visible = false
		spinner_label.text = ""
		round_spinner = RoundLoadingSpinner.new()
		round_spinner.name = "Coc1_2_RoundSpinner"
		round_spinner.anchor_left = 0.5
		round_spinner.anchor_right = 0.5
		round_spinner.anchor_top = 0.91
		round_spinner.anchor_bottom = 0.91
		round_spinner.offset_left = -30.0
		round_spinner.offset_right = 30.0
		round_spinner.offset_top = -30.0
		round_spinner.offset_bottom = 30.0
		root.add_child(round_spinner)
	else:
		spinner_label.visible = true
		var spin_chars = ["|", "/", "-", "\\"]
		var spin_idx = 0
		spin_tween = create_tween().set_loops(50)
		spin_tween.tween_callback(func():
			if is_instance_valid(spinner_label):
				spin_idx = (spin_idx + 1) % spin_chars.size()
				spinner_label.text = spin_chars[spin_idx]
		)
		spin_tween.tween_interval(0.1)

	boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)

	# BIOS Prompt Label at bottom of Boot Screen
	var bios_prompt_lbl = Label.new()
	bios_prompt_lbl.name = "BIOSPromptLabel"
	bios_prompt_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bios_prompt_lbl.anchor_left = 0.5
	bios_prompt_lbl.anchor_right = 0.5
	bios_prompt_lbl.anchor_top = 0.86
	bios_prompt_lbl.anchor_bottom = 0.86
	bios_prompt_lbl.offset_left = -260.0
	bios_prompt_lbl.offset_top = -20.0
	bios_prompt_lbl.offset_right = 260.0
	bios_prompt_lbl.offset_bottom = 20.0
	bios_prompt_lbl.add_theme_font_size_override("font_size", 16)
	bios_prompt_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	bios_prompt_lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	bios_prompt_lbl.add_theme_constant_override("outline_size", 4)

	if is_coc1_3:
		bios_prompt_lbl.text = "Press [F12] or [DEL] to enter BIOS Setup..."
		bios_prompt_lbl.visible = true
		_is_post_listening = true
		_post_timer = 5.0 # 5-second BIOS-key window!
	else:
		bios_prompt_lbl.visible = false
		_is_post_listening = false

	root.add_child(bios_prompt_lbl)

	var boot_delay = 5.0 if is_coc1_3 else 3.0
	var timer1 = get_tree().create_timer(boot_delay)
	timer1.timeout.connect(func():
		if not is_instance_valid(root):
			return

		_is_post_listening = false
		if is_instance_valid(bios_prompt_lbl): bios_prompt_lbl.visible = false

		# If player pressed F12/DEL within 5s, BIOS screen is already open!
		if _bios_overlay and is_instance_valid(_bios_overlay):
			return

		if is_coc1_3:
			_show_coc1_3_no_bootable_device_screen(root)
			return

		# Step 2: LOADING SCREEN for 2 seconds
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex:
			loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		var timer2 = get_tree().create_timer(3.0) # Loading Screen for exactly 3 seconds!
		timer2.timeout.connect(func():
			if not is_instance_valid(root):
				return
			if _bios_overlay and is_instance_valid(_bios_overlay):
				return

			# Step 3: WELCOME SCREEN with centered Assembly PC text and Enter button
			if is_instance_valid(spin_tween): spin_tween.kill()
			if is_instance_valid(spinner_label): spinner_label.visible = false
			if is_instance_valid(round_spinner): round_spinner.queue_free()
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

			var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
			if welcome_tex:
				if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = welcome_tex
				_apply_screen_texture_to_main_pc_3d(welcome_tex)
			if is_instance_valid(welcome_box): welcome_box.visible = true

			enter_btn.pressed.connect(func():
				if is_instance_valid(welcome_box): welcome_box.visible = false
				_main_pc_has_booted = true
				var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
				if main_tex:
					if is_instance_valid(screen_tex_rect): screen_tex_rect.texture = main_tex
					_apply_screen_texture_to_main_pc_3d(main_tex)
				_setup_pc2_style_desktop_ui(root)
				if is_coc3_1:
					_check_coc3_1_task1_completion()
			)
		)
	)

func _apply_screen_texture_to_main_pc_3d(tex: Texture2D) -> void:
	if not tex:
		return
	var monitor_node = get_node_or_null("AssemblyArea/Monitor_Screen_Main_PC")
	if not monitor_node:
		monitor_node = get_node_or_null("Monitor_Screen_Main_PC")
	if monitor_node:
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(1, 1, 1, 1)
		mat.albedo_texture = tex
		mat.emission_enabled = true
		mat.emission = Color(1, 1, 1, 1)
		mat.emission_texture = tex
		_apply_material_to_screen_submeshes(monitor_node, mat)
		if monitor_node is MeshInstance3D:
			(monitor_node as MeshInstance3D).material_override = mat

# ------------------------------------------------------------------------------
# SCREEN 1: WINDOWS DESKTOP — IDLE (ServerScene PC_2 Layout & Appearance)
# ------------------------------------------------------------------------------
func _setup_pc2_style_desktop_ui(root: Control) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	if is_coc4_1:
		_setup_task_checklist_ui(root)
		var existing_panel = root.get_node_or_null("ChecklistOverlayPanel")
		if existing_panel and is_instance_valid(existing_panel):
			root.move_child(existing_panel, root.get_child_count() - 1)
		_setup_coc4_1_desktop_ui(root)
		return

	if is_coc4_2:
		_setup_task_checklist_ui(root)
		var existing_panel = root.get_node_or_null("ChecklistOverlayPanel")
		if existing_panel and is_instance_valid(existing_panel):
			root.move_child(existing_panel, root.get_child_count() - 1)
		_setup_coc4_2_desktop_ui(root)
		return

	if is_coc4_3:
		_setup_task_checklist_ui(root)
		var existing_panel = root.get_node_or_null("ChecklistOverlayPanel")
		if existing_panel and is_instance_valid(existing_panel):
			root.move_child(existing_panel, root.get_child_count() - 1)
		_setup_coc4_3_desktop_ui(root)
		return

	if is_coc3_1:
		_setup_coc3_1_desktop(root)
		return

	if is_coc3_2:
		_setup_coc3_2_desktop(root)
		return

	if is_coc3_3:
		_setup_coc3_3_desktop(root)
		_update_task_tracker_coc3_3()
		return

	if is_coc3_4 or is_coc3_5:
		_setup_task_checklist_ui(root)
		var existing_panel = root.get_node_or_null("ChecklistOverlayPanel")
		if existing_panel and is_instance_valid(existing_panel):
			root.move_child(existing_panel, root.get_child_count() - 1)
		_setup_pc1_desktop_ui(root)
		return

	if is_coc1_2:
		_create_task_tracker_ui_coc1_2(root)
	elif is_coc1_3:
		_create_task_tracker_ui_coc1_3(root)

	# Bottom-right user logged in label (matching ServerScene PC_2)
	var user_status_lbl = Label.new()
	user_status_lbl.text = "Logged in: Assembly PC"
	user_status_lbl.anchor_left = 1.0
	user_status_lbl.anchor_top = 1.0
	user_status_lbl.anchor_right = 1.0
	user_status_lbl.anchor_bottom = 1.0

	if is_coc1_3:
		user_status_lbl.offset_left = -250.0
		user_status_lbl.offset_top = -65.0
		user_status_lbl.offset_right = -10.0
		user_status_lbl.offset_bottom = -45.0
	else:
		user_status_lbl.offset_left = -250.0
		user_status_lbl.offset_top = -30.0
		user_status_lbl.offset_right = -10.0
		user_status_lbl.offset_bottom = -10.0

	user_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_status_lbl.add_theme_font_size_override("font_size", 12)
	user_status_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_status_lbl)

	# Desktop Icons container on left column (matching PC_2 reference & reference screenshot)
	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	# 1. This PC Icon
	var this_pc_icon = _create_pc2_desktop_icon("This PC", "res://assets/server_icon.png")
	icons_container.add_child(this_pc_icon)
	this_pc_icon.pressed.connect(func():
		_open_this_pc_window(root)
	)

	# 2. Browser / Downloads Icon
	var downloads_icon = _create_pc2_desktop_icon("Browser / Downloads", "res://assets/network_icon.png")
	icons_container.add_child(downloads_icon)
	downloads_icon.pressed.connect(func():
		_open_downloads_browser_window(root)
	)

	# 3. Rufus / USB Tool Icon
	var rufus_icon = _create_pc2_desktop_icon("Rufus / USB Tool", "res://assets/installer_icon.png")
	icons_container.add_child(rufus_icon)
	rufus_icon.pressed.connect(func():
		_open_uac_prompt(root)
	)

	if is_coc2_4:
		var cmd_icon = _create_pc2_desktop_icon("Command Prompt", "res://assets/terminal_icon.png")
		icons_container.add_child(cmd_icon)
		cmd_icon.pressed.connect(func():
			_open_coc2_4_main_pc_cmd(root)
		)

	# Windows Taskbar at bottom (COC 1.3 & COC 4.1)
	if is_coc1_3 or is_coc4_1:
		var taskbar = PanelContainer.new()
		taskbar.name = "TaskbarPanel"
		taskbar.anchor_left = 0.0
		taskbar.anchor_right = 1.0
		taskbar.anchor_top = 1.0
		taskbar.anchor_bottom = 1.0
		taskbar.offset_left = 0
		taskbar.offset_top = -42
		taskbar.offset_right = 0
		taskbar.offset_bottom = 0

		var tb_sb = StyleBoxFlat.new()
		tb_sb.bg_color = Color(0.08, 0.1, 0.16, 0.95)
		tb_sb.border_width_top = 1
		tb_sb.border_color = Color(0.25, 0.4, 0.6, 0.8)
		taskbar.add_theme_stylebox_override("panel", tb_sb)
		root.add_child(taskbar)

		var tb_margin = MarginContainer.new()
		tb_margin.add_theme_constant_override("margin_left", 8)
		tb_margin.add_theme_constant_override("margin_right", 12)
		taskbar.add_child(tb_margin)

		var tb_hbox = HBoxContainer.new()
		tb_hbox.add_theme_constant_override("separation", 10)
		tb_margin.add_child(tb_hbox)

		# Windows Logo Start Button (Bottom-Left)
		var start_btn = Button.new()
		start_btn.text = "  🪟 Start  "
		start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		start_btn.custom_minimum_size = Vector2(90, 30)
		start_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER

		var sb_start = StyleBoxFlat.new()
		sb_start.bg_color = Color(0.15, 0.28, 0.5)
		sb_start.corner_radius_top_left = 4
		sb_start.corner_radius_top_right = 4
		sb_start.corner_radius_bottom_left = 4
		sb_start.corner_radius_bottom_right = 4
		start_btn.add_theme_stylebox_override("normal", sb_start)
		tb_hbox.add_child(start_btn)

		start_btn.pressed.connect(func():
			_toggle_start_menu_popup(root)
		)

func _toggle_start_menu_popup(root: Control) -> void:
	var existing = root.get_node_or_null("StartMenuPopup")
	if existing:
		existing.queue_free()
		return

	var start_menu = PanelContainer.new()
	start_menu.name = "StartMenuPopup"
	start_menu.anchor_left = 0.0
	start_menu.anchor_right = 0.0
	start_menu.anchor_top = 1.0
	start_menu.anchor_bottom = 1.0
	start_menu.offset_left = 10
	start_menu.offset_top = -300
	start_menu.offset_right = 260
	start_menu.offset_bottom = -46

	var sm_sb = StyleBoxFlat.new()
	sm_sb.bg_color = Color(0.1, 0.14, 0.22, 0.98)
	sm_sb.border_width_left = 2
	sm_sb.border_width_top = 2
	sm_sb.border_width_right = 2
	sm_sb.border_width_bottom = 2
	sm_sb.border_color = Color(0.3, 0.5, 0.85, 0.9)
	sm_sb.corner_radius_top_left = 8
	sm_sb.corner_radius_top_right = 8
	sm_sb.corner_radius_bottom_left = 8
	sm_sb.corner_radius_bottom_right = 8
	start_menu.add_theme_stylebox_override("panel", sm_sb)
	root.add_child(start_menu)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	start_menu.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var user_lbl = Label.new()
	user_lbl.text = "👤 CIRCUIT\\student1" if is_coc4_1 else "👤 Assembly PC"
	user_lbl.add_theme_font_size_override("font_size", 13)
	user_lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(user_lbl)

	vbox.add_child(HSeparator.new())

	var run_item = Button.new()
	run_item.text = "▶ Run... [Win + R]"
	run_item.custom_minimum_size = Vector2(0, 32)
	run_item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	run_item.pressed.connect(func():
		start_menu.queue_free()
		_open_pc1_run_dialog()
	)
	vbox.add_child(run_item)

	var ncpa_item = Button.new()
	ncpa_item.text = "🌐 Network Connections (ncpa.cpl)"
	ncpa_item.custom_minimum_size = Vector2(0, 32)
	ncpa_item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ncpa_item.pressed.connect(func():
		start_menu.queue_free()
		_open_coc3_1_ncpa(root)
	)
	vbox.add_child(ncpa_item)

	var cmd_item = Button.new()
	cmd_item.text = "💻 Command Prompt (CMD)"
	cmd_item.custom_minimum_size = Vector2(0, 32)
	cmd_item.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cmd_item.pressed.connect(func():
		start_menu.queue_free()
		_open_coc3_1_cmd(root)
	)
	vbox.add_child(cmd_item)

	vbox.add_child(HSeparator.new())

	var restart_btn = Button.new()
	restart_btn.text = " 🔄 Restart "
	restart_btn.custom_minimum_size = Vector2(0, 34)
	restart_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(restart_btn)

	var shutdown_btn = Button.new()
	shutdown_btn.text = " 🔌 Shut Down "
	shutdown_btn.custom_minimum_size = Vector2(0, 34)
	shutdown_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(shutdown_btn)

	restart_btn.pressed.connect(func():
		start_menu.queue_free()
		_restart_simulated_pc(root)
	)

	shutdown_btn.pressed.connect(func():
		start_menu.queue_free()
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	)

func _restart_simulated_pc(root: Control) -> void:
	_main_pc_has_booted = false
	if _bios_overlay and is_instance_valid(_bios_overlay):
		_bios_overlay.queue_free()

	for child in root.get_children():
		if child.name not in ["StatusPanel", "TaskProgressTracker", "ExitMonitorBtn"]:
			child.queue_free()

	_start_pc2_style_screen_sequence(root)

func _create_pc2_desktop_icon(label_text: String, icon_path: String) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(90, 85)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var vbox = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)

	var tex = TextureRect.new()
	tex.custom_minimum_size = Vector2(42, 42)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var img = load(icon_path) as Texture2D
	if img:
		tex.texture = img
	vbox.add_child(tex)

	var lbl = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(lbl)

	btn.add_child(vbox)

	var sb_normal = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", sb_normal)

	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(0.1, 0.35, 0.6, 0.35)
	sb_hover.border_color = Color(0.3, 0.65, 0.95, 0.6)
	sb_hover.border_width_left = 1
	sb_hover.border_width_top = 1
	sb_hover.border_width_right = 1
	sb_hover.border_width_bottom = 1
	sb_hover.corner_radius_top_left = 6
	sb_hover.corner_radius_top_right = 6
	sb_hover.corner_radius_bottom_left = 6
	sb_hover.corner_radius_bottom_right = 6
	btn.add_theme_stylebox_override("hover", sb_hover)

	return btn

func _open_downloads_browser_window(parent: Control) -> void:
	if parent.has_node("DownloadsWindow"):
		return

	var win = PanelContainer.new()
	win.name = "DownloadsWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -220
	win.offset_right = 220
	win.offset_top = -140
	win.offset_bottom = 140

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	ws.border_width_left = 1
	ws.border_width_top = 1
	ws.border_width_right = 1
	ws.border_width_bottom = 1
	ws.border_color = Color(0.3, 0.5, 0.85, 0.8)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", ws)
	parent.add_child(win)

	var vbox = VBoxContainer.new()
	win.add_child(vbox)

	var title_bar = PanelContainer.new()
	var t_sb = StyleBoxFlat.new()
	t_sb.bg_color = Color(0.08, 0.1, 0.16)
	title_bar.add_theme_stylebox_override("panel", t_sb)
	vbox.add_child(title_bar)

	var t_hbox = HBoxContainer.new()
	title_bar.add_child(t_hbox)
	var t_lbl = Label.new()
	t_lbl.text = "  Downloads / ISO Storage"
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_hbox.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.pressed.connect(func(): win.queue_free())
	t_hbox.add_child(close_btn)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(margin)

	var content_vbox = VBoxContainer.new()
	content_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(content_vbox)

	var path_lbl = Label.new()
	path_lbl.text = "Folder: Downloads/ISO/"
	path_lbl.add_theme_font_size_override("font_size", 12)
	path_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	content_vbox.add_child(path_lbl)

	var item_list = ItemList.new()
	item_list.custom_minimum_size.y = 120
	item_list.add_item("WaysOS_Installer.iso (4.2 GB)")
	item_list.add_item("Windows10.iso (4.5 GB)")
	content_vbox.add_child(item_list)

func _open_uac_prompt(parent: Control) -> void:
	if _uac_dialog_window and is_instance_valid(_uac_dialog_window):
		return

	_uac_dialog_window = PanelContainer.new()
	_uac_dialog_window.name = "UACDialogWindow"
	_uac_dialog_window.anchor_left = 0.5
	_uac_dialog_window.anchor_right = 0.5
	_uac_dialog_window.anchor_top = 0.5
	_uac_dialog_window.anchor_bottom = 0.5
	_uac_dialog_window.offset_left = -210
	_uac_dialog_window.offset_right = 210
	_uac_dialog_window.offset_top = -120
	_uac_dialog_window.offset_bottom = 120

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.12, 0.14, 0.2, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.95, 0.75, 0.2, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_uac_dialog_window.add_theme_stylebox_override("panel", ws)
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.add_child(_uac_dialog_window)
	else:
		parent.add_child(_uac_dialog_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_uac_dialog_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var header_hbox = HBoxContainer.new()
	header_hbox.add_theme_constant_override("separation", 8)
	vbox.add_child(header_hbox)

	var uac_lbl = Label.new()
	uac_lbl.text = "🛡 User Account Control"
	uac_lbl.add_theme_font_size_override("font_size", 15)
	uac_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	header_hbox.add_child(uac_lbl)

	vbox.add_child(HSeparator.new())

	var prompt_msg = Label.new()
	prompt_msg.text = "Do you want to allow this app to make changes to your device?"
	prompt_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_msg.add_theme_font_size_override("font_size", 13)
	prompt_msg.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(prompt_msg)

	var app_info = Label.new()
	app_info.text = "App: Rufus / Bootable Media Creator v3.20\nPublisher: Akeo Consulting"
	app_info.add_theme_font_size_override("font_size", 11)
	app_info.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	vbox.add_child(app_info)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_hbox)

	var yes_btn = Button.new()
	yes_btn.text = "   [ Yes ]   "
	btn_hbox.add_child(yes_btn)

	var no_btn = Button.new()
	no_btn.text = "   [ No ]   "
	no_btn.pressed.connect(func(): _uac_dialog_window.queue_free())
	btn_hbox.add_child(no_btn)

	yes_btn.pressed.connect(func():
		_uac_dialog_window.queue_free()
		_open_rufus_window(parent)
	)
func _open_this_pc_window(parent: Control) -> void:
	if parent.has_node("ThisPCWindow"):
		return

	_has_opened_this_pc_first = true

	if is_coc1_2 and _coc1_2_step == 3:
		_coc1_2_step = 4
		_update_task_tracker_coc1_2()

	var win = PanelContainer.new()
	win.name = "ThisPCWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -320
	win.offset_right = 320
	win.offset_top = -210
	win.offset_bottom = 210

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	ws.border_width_left = 1
	ws.border_width_top = 1
	ws.border_width_right = 1
	ws.border_width_bottom = 1
	ws.border_color = Color(0.3, 0.5, 0.85, 0.8)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", ws)
	parent.add_child(win)

	var vbox = VBoxContainer.new()
	win.add_child(vbox)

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
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	t_hbox.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.pressed.connect(func():
		win.queue_free()
	)
	t_hbox.add_child(close_btn)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	vbox.add_child(margin)

	var drive_vbox = VBoxContainer.new()
	drive_vbox.add_theme_constant_override("separation", 14)
	margin.add_child(drive_vbox)

	drive_vbox.add_child(_create_drive_card("Local Disk (C:)", "102 GB free of 120 GB", 0.15, "res://assets/server_icon.png"))

	var usb_label_text = "Empty / Unformatted USB (16 GB)"
	var usb_sub_text = "USB Storage (E:) - 15.9 GB free of 16.0 GB"
	var usb_icon_path = "res://assets/IMAGE IN INVENTORY/USB.png"

	if _usb_is_bootable:
		usb_label_text = "WaysOS_BOOT (E:) | Bootable USB Created"
		usb_sub_text = "Bootable Windows Installer USB (16 GB) — Click to Verify"
		usb_icon_path = "res://assets/installer_icon.png"
	elif _usb_is_corrupted:
		usb_label_text = "Corrupted USB Drive (E:)"
		usb_sub_text = "Corrupted Storage — Re-format required in Rufus"
		usb_icon_path = "res://assets/IMAGE IN INVENTORY/USB.png"

	var usb_card = _create_drive_card(usb_label_text, usb_sub_text, 0.05 if not _usb_is_bootable else 0.45, usb_icon_path)
	drive_vbox.add_child(usb_card)

	var note_lbl = Label.new()
	if _usb_is_bootable and not _usb_verification_completed:
		note_lbl.text = "Status: Bootable USB Created! Click 'WaysOS_BOOT (E:)' or button below to verify drive."
		note_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	elif _usb_is_bootable and _usb_verification_completed:
		note_lbl.text = "Status: Bootable USB Verified! (WaysOS_BOOT E:)"
		note_lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	elif _usb_is_corrupted:
		note_lbl.text = "Status: Drive E: Corrupted. Open Rufus / USB Tool to re-format and re-create bootable media."
		note_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
	else:
		note_lbl.text = "Status: Empty / Unformatted USB Connected (Drive E: 16 GB). Open Rufus / USB Tool to create bootable media."
		note_lbl.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	note_lbl.add_theme_font_size_override("font_size", 12)
	note_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	drive_vbox.add_child(note_lbl)

	# Click handler for USB drive verification
	var verify_action = func():
		if _usb_is_bootable and not _usb_verification_completed:
			_usb_verification_completed = true
			_coc1_2_step = 6
			_update_task_tracker_coc1_2()
			win.queue_free()
			_show_quest_1_2_completion_popup()

	usb_card.pressed.connect(verify_action)

	if _usb_is_bootable and not _usb_verification_completed:
		var verify_btn = Button.new()
		verify_btn.text = " Verify WaysOS_BOOT (E:) Drive "
		verify_btn.custom_minimum_size = Vector2(210, 36)
		verify_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
		drive_vbox.add_child(verify_btn)
		verify_btn.pressed.connect(verify_action)

func _create_drive_card(title: String, subtitle: String, fill_ratio: float, icon_path: String) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(0, 70)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var hbox = HBoxContainer.new()
	hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hbox.add_theme_constant_override("separation", 14)

	var icon_tex = TextureRect.new()
	icon_tex.custom_minimum_size = Vector2(48, 48)
	icon_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var img = load(icon_path) as Texture2D
	if img:
		icon_tex.texture = img
	hbox.add_child(icon_tex)

	var vbox = VBoxContainer.new()
	vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	hbox.add_child(vbox)

	var t_lbl = Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(t_lbl)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size.y = 12
	pbar.max_value = 100.0
	pbar.value = fill_ratio * 100.0
	pbar.show_percentage = false
	vbox.add_child(pbar)

	var sub_lbl = Label.new()
	sub_lbl.text = subtitle
	sub_lbl.add_theme_font_size_override("font_size", 10)
	sub_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	vbox.add_child(sub_lbl)

	btn.add_child(hbox)
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.15, 0.22, 0.8)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.25, 0.35, 0.5, 0.6)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	sb.corner_radius_bottom_left = 6
	sb.corner_radius_bottom_right = 6
	btn.add_theme_stylebox_override("normal", sb)

	var sb_h = StyleBoxFlat.new()
	sb_h.bg_color = Color(0.18, 0.25, 0.4, 0.9)
	sb_h.border_color = Color(0.4, 0.65, 0.95, 0.9)
	sb_h.border_width_left = 1
	sb_h.border_width_top = 1
	sb_h.border_width_right = 1
	sb_h.border_width_bottom = 1
	sb_h.set_corner_radius_all(6)
	btn.add_theme_stylebox_override("hover", sb_h)

	return btn

# ------------------------------------------------------------------------------
# ASSESSMENT ERROR DIALOGS & RUFUS ABORT CONFIRMATION
# ------------------------------------------------------------------------------
func _show_assessment_error_popup(title_text: String, msg_text: String) -> void:
	if _error_dialog_window and is_instance_valid(_error_dialog_window):
		_error_dialog_window.queue_free()

	_error_dialog_window = PanelContainer.new()
	_error_dialog_window.name = "AssessmentErrorDialog"
	_error_dialog_window.anchor_left = 0.5
	_error_dialog_window.anchor_right = 0.5
	_error_dialog_window.anchor_top = 0.5
	_error_dialog_window.anchor_bottom = 0.5
	_error_dialog_window.offset_left = -230
	_error_dialog_window.offset_right = 230
	_error_dialog_window.offset_top = -110
	_error_dialog_window.offset_bottom = 110

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.18, 0.08, 0.08, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.9, 0.3, 0.3, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_error_dialog_window.add_theme_stylebox_override("panel", ws)

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.add_child(_error_dialog_window)
	else:
		add_child(_error_dialog_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_error_dialog_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_lbl = Label.new()
	title_lbl.text = title_text
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_lbl)

	vbox.add_child(HSeparator.new())

	var msg_lbl = Label.new()
	msg_lbl.text = msg_text
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 12)
	msg_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.95))
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(msg_lbl)

	var ok_btn = Button.new()
	ok_btn.text = "   [ OK ]   "
	ok_btn.custom_minimum_size = Vector2(100, 32)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok_btn.pressed.connect(func():
		_error_dialog_window.queue_free()
	)
	vbox.add_child(ok_btn)

func _try_close_rufus_window() -> void:
	if _is_flashing_in_progress and _flashing_progress_pct >= 30.0 and _flashing_progress_pct <= 80.0:
		_open_cancel_flashing_confirmation()
	else:
		if _flashing_tween and is_instance_valid(_flashing_tween):
			_flashing_tween.kill()
		_is_flashing_in_progress = false
		if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
			_bootable_maker_window.queue_free()

func _open_cancel_flashing_confirmation() -> void:
	if _cancel_confirm_window and is_instance_valid(_cancel_confirm_window):
		return

	if _flashing_tween and is_instance_valid(_flashing_tween):
		_flashing_tween.pause()

	_cancel_confirm_window = PanelContainer.new()
	_cancel_confirm_window.name = "CancelConfirmDialog"
	_cancel_confirm_window.anchor_left = 0.5
	_cancel_confirm_window.anchor_right = 0.5
	_cancel_confirm_window.anchor_top = 0.5
	_cancel_confirm_window.anchor_bottom = 0.5
	_cancel_confirm_window.offset_left = -210
	_cancel_confirm_window.offset_right = 210
	_cancel_confirm_window.offset_top = -100
	_cancel_confirm_window.offset_bottom = 100

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.18, 0.1, 0.05, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.95, 0.6, 0.15, 0.9)
	ws.corner_radius_top_left = 8
	ws.corner_radius_top_right = 8
	ws.corner_radius_bottom_left = 8
	ws.corner_radius_bottom_right = 8
	_cancel_confirm_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_cancel_confirm_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_cancel_confirm_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_lbl = Label.new()
	title_lbl.text = "⚠️ CANCEL OPERATION?"
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title_lbl)

	vbox.add_child(HSeparator.new())

	var msg_lbl = Label.new()
	msg_lbl.text = "Interrupting the creation process will corrupt the USB drive."
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 12)
	msg_lbl.add_theme_color_override("font_color", Color(1.0, 0.95, 0.9))
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(msg_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 18)
	vbox.add_child(btn_hbox)

	var abort_btn = Button.new()
	abort_btn.text = " Abort Process "
	btn_hbox.add_child(abort_btn)

	var continue_btn = Button.new()
	continue_btn.text = " Continue "
	btn_hbox.add_child(continue_btn)

	continue_btn.pressed.connect(func():
		_cancel_confirm_window.queue_free()
		if _flashing_tween and is_instance_valid(_flashing_tween):
			_flashing_tween.play()
	)

	abort_btn.pressed.connect(func():
		_cancel_confirm_window.queue_free()
		if _flashing_tween and is_instance_valid(_flashing_tween):
			_flashing_tween.kill()
		_is_flashing_in_progress = false
		_usb_is_corrupted = true
		_usb_is_bootable = false
		if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
			_bootable_maker_window.queue_free()
	)

# ------------------------------------------------------------------------------
# SCREEN 3: RUFUS / BOOTABLE MEDIA CREATOR CONFIGURATION
# ------------------------------------------------------------------------------
func _open_rufus_window(parent: Control) -> void:
	if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
		return

	_bootable_maker_window = PanelContainer.new()
	_bootable_maker_window.name = "BootableMakerWindow"
	_bootable_maker_window.anchor_left = 0.5
	_bootable_maker_window.anchor_right = 0.5
	_bootable_maker_window.anchor_top = 0.5
	_bootable_maker_window.anchor_bottom = 0.5
	_bootable_maker_window.offset_left = -230
	_bootable_maker_window.offset_right = 230
	_bootable_maker_window.offset_top = -250
	_bootable_maker_window.offset_bottom = 250

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.12, 0.14, 0.2, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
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

	var title_bar = PanelContainer.new()
	var t_sb = StyleBoxFlat.new()
	t_sb.bg_color = Color(0.1, 0.25, 0.5)
	title_bar.add_theme_stylebox_override("panel", t_sb)
	vbox.add_child(title_bar)

	var t_hbox = HBoxContainer.new()
	title_bar.add_child(t_hbox)

	var t_lbl = Label.new()
	t_lbl.text = " Rufus / Bootable Media Creator v3.20"
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_hbox.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.pressed.connect(func(): _try_close_rufus_window())
	t_hbox.add_child(close_btn)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	vbox.add_child(margin)

	var fields_vbox = VBoxContainer.new()
	fields_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(fields_vbox)

	# 1. Device
	fields_vbox.add_child(_create_field_label("1. Device:"))
	var dev_opt = OptionButton.new()
	dev_opt.name = "DeviceOption"

	if usb_quest_state != USBQuestState.INSERTED:
		dev_opt.add_item("[ No USB Device Detected ]")
	elif _usb_is_corrupted:
		dev_opt.add_item("Corrupted USB Drive (E:) [16 GB]")
	else:
		dev_opt.add_item("USB Drive (E:) [16 GB]")

	dev_opt.select(0)
	fields_vbox.add_child(dev_opt)

	# 2. Boot selection
	fields_vbox.add_child(_create_field_label("2. Boot selection:"))
	var boot_hbox = HBoxContainer.new()
	boot_hbox.add_theme_constant_override("separation", 6)
	fields_vbox.add_child(boot_hbox)

	var boot_edit = LineEdit.new()
	boot_edit.name = "BootSelectionEdit"
	boot_edit.text = _iso_selected_name if not _iso_selected_name.is_empty() else "Disk or ISO image (Please select)"
	boot_edit.editable = false
	boot_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	boot_hbox.add_child(boot_edit)

	var select_btn = Button.new()
	select_btn.text = " [ SELECT ] "
	select_btn.pressed.connect(func(): _open_iso_selection_modal())
	boot_hbox.add_child(select_btn)

	# 3. Image option
	fields_vbox.add_child(_create_field_label("3. Image option:"))
	var img_opt = OptionButton.new()
	img_opt.add_item("Standard Windows installation")
	img_opt.select(0)
	fields_vbox.add_child(img_opt)

	# 4. Partition scheme & 5. Target system
	var scheme_hbox = HBoxContainer.new()
	scheme_hbox.add_theme_constant_override("separation", 10)
	fields_vbox.add_child(scheme_hbox)

	var part_vbox = VBoxContainer.new()
	part_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	part_vbox.add_child(_create_field_label("4. Partition scheme:"))
	var part_opt = OptionButton.new()
	part_opt.add_item("MBR")
	part_opt.add_item("GPT")
	part_opt.select(0 if _selected_partition_scheme == "MBR" else 1)
	part_opt.item_selected.connect(func(idx): _selected_partition_scheme = part_opt.get_item_text(idx))
	part_vbox.add_child(part_opt)
	scheme_hbox.add_child(part_vbox)

	var target_vbox = VBoxContainer.new()
	target_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	target_vbox.add_child(_create_field_label("5. Target system:"))
	var target_opt = OptionButton.new()
	target_opt.add_item("BIOS (or UEFI-CSM)")
	target_opt.add_item("UEFI (non CSM)")
	target_opt.select(0 if _selected_target_system == "BIOS (or UEFI-CSM)" else 1)
	target_opt.item_selected.connect(func(idx): _selected_target_system = target_opt.get_item_text(idx))
	target_vbox.add_child(target_opt)
	scheme_hbox.add_child(target_vbox)

	# 6. File system
	fields_vbox.add_child(_create_field_label("6. File system:"))
	var fs_opt = OptionButton.new()
	fs_opt.add_item("NTFS")
	fs_opt.add_item("FAT32")
	fs_opt.select(0 if _selected_file_system == "NTFS" else 1)
	fs_opt.item_selected.connect(func(idx): _selected_file_system = fs_opt.get_item_text(idx))
	fields_vbox.add_child(fs_opt)

	# Status message label
	var status_lbl = Label.new()
	status_lbl.name = "StatusLabel"
	status_lbl.add_theme_font_size_override("font_size", 11)
	status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	if usb_quest_state != USBQuestState.INSERTED:
		status_lbl.text = "Error: Connect USB drive to PC tower first!"
		status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	elif _usb_is_corrupted:
		status_lbl.text = "Drive E: Corrupted. Re-format required."
		status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	else:
		status_lbl.text = "Ready to configure."
		status_lbl.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95))

	fields_vbox.add_child(status_lbl)
	fields_vbox.add_child(HSeparator.new())

	# START Button
	var start_btn = Button.new()
	start_btn.name = "StartButton"
	start_btn.text = " [ START ] "
	start_btn.custom_minimum_size = Vector2(0, 36)
	if usb_quest_state != USBQuestState.INSERTED:
		start_btn.disabled = true
	var sb_start = StyleBoxFlat.new()
	sb_start.bg_color = Color(0.15, 0.5, 0.25)
	sb_start.corner_radius_top_left = 6
	sb_start.corner_radius_top_right = 6
	sb_start.corner_radius_bottom_left = 6
	sb_start.corner_radius_bottom_right = 6
	start_btn.add_theme_stylebox_override("normal", sb_start)
	fields_vbox.add_child(start_btn)

	start_btn.pressed.connect(func():
		if usb_quest_state != USBQuestState.INSERTED:
			status_lbl.text = "Error: Connect USB drive to PC tower first!"
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			return

		if _iso_selected_name != "WaysOS_Installer.iso":
			status_lbl.text = "Error: Wrong ISO File Selected"
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			_show_assessment_error_popup("❌ INCORRECT OS IMAGE", "Assessment Rule: You must select WaysOS_Installer.iso as required by the assessment guidelines.")
			return

		if _selected_partition_scheme != "MBR":
			status_lbl.text = "Error: Partition scheme mismatch (Use MBR for Legacy BIOS)"
			status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			_show_assessment_error_popup("⚠️ PARTITION SCHEME MISMATCH", "Warning: Target system is using Legacy BIOS. Selecting GPT will cause boot failure! Please set Partition Scheme to MBR.")
			return

		_open_format_warning_popup()
	)

func _create_field_label(text: String) -> Label:
	var lbl = Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.75, 0.82, 0.95))
	return lbl

func _open_iso_selection_modal() -> void:
	if _iso_browser_window and is_instance_valid(_iso_browser_window):
		return

	_iso_browser_window = PanelContainer.new()
	_iso_browser_window.name = "ISOBrowserWindow"
	_iso_browser_window.anchor_left = 0.5
	_iso_browser_window.anchor_right = 0.5
	_iso_browser_window.anchor_top = 0.5
	_iso_browser_window.anchor_bottom = 0.5
	_iso_browser_window.offset_left = -210
	_iso_browser_window.offset_right = 210
	_iso_browser_window.offset_top = -150
	_iso_browser_window.offset_bottom = 150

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
	title.text = "File Explorer — Open ISO Image"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(title)

	var path_lbl = Label.new()
	path_lbl.text = "Folder: Downloads/ISO/"
	path_lbl.add_theme_font_size_override("font_size", 11)
	path_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))
	vbox.add_child(path_lbl)

	var item_list = ItemList.new()
	item_list.custom_minimum_size.y = 120
	item_list.add_item("WaysOS_Installer.iso")
	item_list.add_item("Windows10.iso")
	item_list.select(0)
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

	var select_action = func():
		var sel = item_list.get_selected_items()
		var chosen_iso = "WaysOS_Installer.iso"
		if sel.size() > 0:
			chosen_iso = item_list.get_item_text(sel[0])

		if chosen_iso != "WaysOS_Installer.iso":
			_show_assessment_error_popup("⚠️ MANDATORY ISO FILE", "Required OS image for this assessment is WaysOS_Installer.iso.")
			return

		_iso_selected_name = chosen_iso
		if _bootable_maker_window and is_instance_valid(_bootable_maker_window):
			var boot_edit = _bootable_maker_window.find_child("BootSelectionEdit", true, false) as LineEdit
			if boot_edit:
				boot_edit.text = _iso_selected_name
			var status_lbl = _bootable_maker_window.find_child("StatusLabel", true, false) as Label
			if status_lbl:
				status_lbl.text = "ISO selected: " + _iso_selected_name
				status_lbl.add_theme_color_override("font_color", Color(0.4, 0.95, 0.5))
		_iso_browser_window.queue_free()

	open_btn.pressed.connect(select_action)
	item_list.item_activated.connect(func(_idx): select_action.call())

# ------------------------------------------------------------------------------
# SCREEN 4: FORMAT WARNING PROMPT
# ------------------------------------------------------------------------------
func _open_format_warning_popup() -> void:
	if _warning_dialog_window and is_instance_valid(_warning_dialog_window):
		return

	_warning_dialog_window = PanelContainer.new()
	_warning_dialog_window.name = "WarningDialogWindow"
	_warning_dialog_window.anchor_left = 0.5
	_warning_dialog_window.anchor_right = 0.5
	_warning_dialog_window.anchor_top = 0.5
	_warning_dialog_window.anchor_bottom = 0.5
	_warning_dialog_window.offset_left = -230
	_warning_dialog_window.offset_right = 230
	_warning_dialog_window.offset_top = -100
	_warning_dialog_window.offset_bottom = 100

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.18, 0.08, 0.08, 0.98)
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

	var title = Label.new()
	title.text = "WARNING"
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var warn_lbl = Label.new()
	warn_lbl.text = "ALL DATA ON DRIVE 'USB Drive (E:)' WILL BE DESTROYED!\nTo continue with this operation, click OK. To quit, click CANCEL."
	warn_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	warn_lbl.add_theme_font_size_override("font_size", 12)
	warn_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.9))
	warn_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(warn_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_hbox)

	var ok_btn = Button.new()
	ok_btn.text = "   [ OK ]   "
	btn_hbox.add_child(ok_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = "   [ Cancel ]   "
	cancel_btn.pressed.connect(func(): _warning_dialog_window.queue_free())
	btn_hbox.add_child(cancel_btn)

	ok_btn.pressed.connect(func():
		_warning_dialog_window.queue_free()
		if is_coc1_2 and _coc1_2_step < 5:
			_coc1_2_step = 5
			_update_task_tracker_coc1_2()
		_start_flashing_progress_flow()
	)

# ------------------------------------------------------------------------------
# SCREEN 5: REAL-TIME PROGRESS & STATUS LOG
# ------------------------------------------------------------------------------
func _start_flashing_progress_flow() -> void:
	if not _bootable_maker_window or not is_instance_valid(_bootable_maker_window):
		return

	_is_flashing_in_progress = true
	_flashing_progress_pct = 0.0

	var vbox_root = _bootable_maker_window.get_child(0) as VBoxContainer
	var margin = vbox_root.get_child(1) as MarginContainer
	var fields_vbox = margin.get_child(0) as VBoxContainer

	var start_btn = fields_vbox.find_child("StartButton", true, false) as Button
	if start_btn:
		start_btn.disabled = true

	var status_hdr = fields_vbox.get_node_or_null("StatusHeader") as Label
	if not status_hdr:
		status_hdr = Label.new()
		status_hdr.name = "StatusHeader"
		status_hdr.text = "STATUS"
		status_hdr.add_theme_font_size_override("font_size", 12)
		status_hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
		fields_vbox.add_child(status_hdr)

	var pbar = fields_vbox.get_node_or_null("FlashingProgressBar") as ProgressBar
	if not pbar:
		pbar = ProgressBar.new()
		pbar.name = "FlashingProgressBar"
		pbar.custom_minimum_size.y = 22
		pbar.max_value = 100.0
		pbar.value = 0.0
		fields_vbox.add_child(pbar)

	var status_msg = fields_vbox.find_child("StatusLabel", true, false) as Label
	if status_msg:
		status_msg.text = "Formatting drive (NTFS)..."
		status_msg.add_theme_color_override("font_color", Color(0.85, 0.95, 1.0))

	_flashing_tween = create_tween()
	_flashing_tween.tween_property(pbar, "value", 25.0, 1.2)
	_flashing_tween.tween_callback(func():
		_flashing_progress_pct = 25.0
		if status_msg: status_msg.text = "Writing MBR boot code..."
	)
	_flashing_tween.tween_property(pbar, "value", 55.0, 1.4)
	_flashing_tween.tween_callback(func():
		_flashing_progress_pct = 55.0
		if status_msg: status_msg.text = "Copying ISO Files: sources/install.wim..."
	)

	# FAT32 Error 3 Trigger at ~80%
	if _selected_file_system == "FAT32":
		_flashing_tween.tween_property(pbar, "value", 80.0, 1.8)
		_flashing_tween.tween_callback(func():
			_flashing_progress_pct = 80.0
			_is_flashing_in_progress = false
			if status_msg:
				status_msg.text = "FAILED: FAT32 limit exceeded (install.wim > 4GB)"
				status_msg.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
			var red_fill = StyleBoxFlat.new()
			red_fill.bg_color = Color(0.85, 0.25, 0.25)
			pbar.add_theme_stylebox_override("fill", red_fill)
			if start_btn:
				start_btn.disabled = false
				start_btn.text = "  [ START ]  "
			_show_assessment_error_popup("❌ FILE SYSTEM LIMIT EXCEEDED", "Error: FAT32 cannot store files larger than 4GB (install.wim). Please format the drive using NTFS File System.")
		)
		return

	# NTFS Valid Flow (0% -> 100%)
	_flashing_tween.tween_property(pbar, "value", 99.0, 1.8)
	_flashing_tween.tween_property(pbar, "value", 100.0, 0.5)
	_flashing_tween.tween_callback(func():
		_flashing_progress_pct = 100.0
		_is_flashing_in_progress = false
		_usb_is_bootable = true
		_usb_is_corrupted = false
		if status_msg:
			status_msg.text = "Status: READY"
			status_msg.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))

		var green_fill = StyleBoxFlat.new()
		green_fill.bg_color = Color(0.2, 0.85, 0.35)
		pbar.add_theme_stylebox_override("fill", green_fill)

		if start_btn:
			start_btn.text = " [ Close ] "
			start_btn.disabled = false
			start_btn.pressed.disconnect(start_btn.pressed.get_connections()[0].callable)
			start_btn.pressed.connect(func():
				_bootable_maker_window.queue_free()
			)
	)

# ------------------------------------------------------------------------------
# COC 1.2 QUEST COMPLETION BANNER
# ------------------------------------------------------------------------------
func _show_quest_1_2_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window):
		return

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		var tracker = _monitor_overlay.get_node_or_null("PC2MonitorRoot/TaskProgressTracker")
		if tracker: tracker.visible = false
		for btn in _monitor_overlay.find_children("", "Button", true, false):
			if btn.text.contains("Exit Monitor") or btn.name.begins_with("ExitMonitor"):
				btn.visible = false
				btn.queue_free()
	var ui_tracker = get_node_or_null("UI/TaskProgressTracker")
	if ui_tracker: ui_tracker.visible = false

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -240
	_quest_completed_window.offset_right = 240
	_quest_completed_window.offset_top = -150
	_quest_completed_window.offset_bottom = 150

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
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 1.2 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Prepare Portable Bootable USB Device\nStatus: SUCCESS!\n\nVerified USB Storage (Drive E:), ISO flashed via MBR / NTFS partition scheme, and boot sector written successfully."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(180, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	Global.update_quest_progress(12, 100.0)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if _monitor_overlay:
			_monitor_overlay.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ------------------------------------------------------------------------------
# COC 1.3 IMPLEMENTATION: TASK TRACKER, POST, APTIO BIOS UTILITY
# ------------------------------------------------------------------------------
func _setup_coc1_3_environment() -> void:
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

	# Ensure USB_Desk is visible on desk
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk: usb_desk = find_child("USB_Desk", true, false)
	if usb_desk:
		usb_desk.visible = true

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = ""

	_create_task_tracker_ui_coc1_3()
	_update_task_tracker_coc1_3()

	# Start flashing USB on desk in white for COC 1.3
	_start_coc1_3_usb_flashing()

func _start_coc1_3_usb_flashing() -> void:
	if not is_coc1_3:
		return
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk:
		usb_desk = find_child("USB_Desk", true, false)
	if not usb_desk:
		call_deferred("_start_coc1_3_usb_flashing")
		return

	_stop_coc1_3_usb_flashing()

	# Translucent additive overlay so original model colors/textures remain visible
	_coc1_3_usb_material = StandardMaterial3D.new()
	_coc1_3_usb_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc1_3_usb_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc1_3_usb_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc1_3_usb_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc1_3_usb_material.albedo_color = Color(1.0, 1.0, 1.0, 0.05)

	_set_usb_material_overlay(usb_desk, _coc1_3_usb_material)

	# Gentle soft light to hint player without washing out the desk
	var usb_light = OmniLight3D.new()
	usb_light.name = "Coc1_3_UsbLight"
	usb_light.light_color = Color(1.0, 1.0, 1.0)
	usb_light.light_energy = 0.08
	usb_light.omni_range = 0.5
	usb_light.position = Vector3(0, 0.05, 0)
	usb_desk.add_child(usb_light)

	_coc1_3_usb_flashing_tween = create_tween().set_loops()
	_coc1_3_usb_flashing_tween.tween_property(_coc1_3_usb_material, "albedo_color", Color(1.0, 1.0, 1.0, 0.35), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc1_3_usb_flashing_tween.parallel().tween_property(usb_light, "light_energy", 0.35, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc1_3_usb_flashing_tween.tween_property(_coc1_3_usb_material, "albedo_color", Color(1.0, 1.0, 1.0, 0.03), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc1_3_usb_flashing_tween.parallel().tween_property(usb_light, "light_energy", 0.05, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc1_3_usb_flashing() -> void:
	if _coc1_3_usb_flashing_tween and _coc1_3_usb_flashing_tween.is_valid():
		_coc1_3_usb_flashing_tween.kill()
		_coc1_3_usb_flashing_tween = null
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk:
		usb_desk = find_child("USB_Desk", true, false)
	if usb_desk:
		var light = usb_desk.get_node_or_null("Coc1_3_UsbLight")
		if light:
			light.queue_free()
		_set_usb_material_overlay(usb_desk, null)
	_coc1_3_usb_material = null

func _create_task_tracker_ui_coc1_3(parent: Control = null) -> void:
	var root = parent if parent else get_node_or_null("UI")
	if not root:
		return

	var old = root.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"

	if parent:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -360
		_task_tracker_panel.offset_top = 55
		_task_tracker_panel.offset_right = -15
		_task_tracker_panel.offset_bottom = 295
	else:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -360
		_task_tracker_panel.offset_top = 80
		_task_tracker_panel.offset_right = -15
		_task_tracker_panel.offset_bottom = 320

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	root.add_child(_task_tracker_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_task_tracker_panel.add_child(vbox)

	var header_lbl = Label.new()
	header_lbl.text = "🎯 Task Progress — COC 1.3"
	header_lbl.add_theme_font_size_override("font_size", 13)
	header_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(header_lbl)

	var steps_text = [
		"Insert USB Drive into PC tower",
		"Turn ON UPS_Main power switch",
		"Turn ON Main PC power button",
		"Press [F12] / [DEL] during POST to enter BIOS",
		"Boot Tab: Set Boot Mode (Legacy) & 1st Boot (USB)",
		"Security Tab: Set Secure Boot (Disabled)",
		"Press [F10] to Save Changes & Reset PC"
	]

	_task_step_labels.clear()
	for s_text in steps_text:
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.text = s_text
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

	_update_task_tracker_coc1_3()

func _update_task_tracker_coc1_3() -> void:
	for i in range(_task_step_labels.size()):
		var lbl = _task_step_labels[i]
		if not is_instance_valid(lbl):
			continue
		var hbox = lbl.get_parent() as HBoxContainer
		var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
		var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
		var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

		var is_done = (i < _coc1_3_step)
		if icon_lbl: icon_lbl.text = "✓" if is_done else ""
		if ib_style:
			ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
			ib_style.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))

func _start_post_sequence() -> void:
	_launch_phase2_monitor_ui()

func _on_post_bios_key_pressed() -> void:
	_is_post_listening = false
	if is_coc1_3 and _coc1_3_step < 4:
		_coc1_3_step = 4
		_update_task_tracker_coc1_3()
	_open_bios_interface()

func _on_post_timer_expired() -> void:
	_is_post_listening = false
	if is_coc1_3:
		if _bios_overlay and is_instance_valid(_bios_overlay):
			return
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			var root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
			if root:
				_show_coc1_3_no_bootable_device_screen(root)

func _show_coc1_3_no_bootable_device_screen(root: Control) -> void:
	if not is_instance_valid(root):
		return
	if root.has_node("NoBootDeviceOverlay"):
		return
	if _bios_overlay and is_instance_valid(_bios_overlay):
		return

	_is_post_listening = false

	# Stop and clean up any spinners or prompts
	var sp = root.get_node_or_null("Coc1_2_RoundSpinner")
	if sp: sp.queue_free()
	var sp_lbl = root.get_node_or_null("LoadingSpinner")
	if sp_lbl: sp_lbl.visible = false
	var bp_lbl = root.get_node_or_null("BIOSPromptLabel")
	if bp_lbl: bp_lbl.visible = false

	# Keep screen solid black in 3D and 2D
	var img = Image.create(128, 128, false, Image.FORMAT_RGBA8)
	img.fill(Color.BLACK)
	var black_tex = ImageTexture.create_from_image(img)
	var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
	if screen_tex_rect:
		screen_tex_rect.texture = black_tex
	_apply_screen_texture_to_main_pc_3d(black_tex)

	var overlay = ColorRect.new()
	overlay.name = "NoBootDeviceOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.color = Color.BLACK
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	overlay.gui_input.connect(func(evt: InputEvent):
		if not _coc1_3_awaiting_reboot: return
		if evt is InputEventMouseButton and (evt as InputEventMouseButton).pressed:
			_coc1_3_awaiting_reboot = false
			_reboot_coc1_3_post_screen()
	)
	root.add_child(overlay)

	var text_lbl = Label.new()
	text_lbl.name = "NoBootDeviceLabel"
	text_lbl.text = "No bootable device found. Press any key or click to reboot..."
	text_lbl.anchor_left = 0.05
	text_lbl.anchor_top = 0.06
	text_lbl.anchor_right = 0.95
	text_lbl.anchor_bottom = 0.20
	text_lbl.add_theme_font_size_override("font_size", 16)
	text_lbl.add_theme_color_override("font_color", Color(0.92, 0.92, 0.92))
	overlay.add_child(text_lbl)

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_coc1_3_awaiting_reboot = true

func _reboot_coc1_3_post_screen() -> void:
	if not _monitor_overlay or not is_instance_valid(_monitor_overlay):
		return
	_launch_phase2_monitor_ui()

func _open_bios_interface() -> void:
	if _bios_overlay and is_instance_valid(_bios_overlay):
		return

	if not _monitor_overlay or not is_instance_valid(_monitor_overlay):
		_launch_phase2_monitor_ui()

	var root = _monitor_overlay.get_node_or_null("PC2MonitorRoot") as Control
	if not root: return

	# Load saved state into draft variables upon entering BIOS
	_bios_boot_mode = _saved_bios_boot_mode
	_bios_boot_1st = _saved_bios_boot_1st
	_bios_boot_2nd = _saved_bios_boot_2nd
	_bios_boot_3rd = _saved_bios_boot_3rd
	_bios_secure_boot = _saved_bios_secure_boot

	# Apply BIOS SCREEN background texture to 2D screen texture rect and 3D monitor mesh
	var bios_tex = load("res://assets/Screens/BIOS SCREEN.png") as Texture2D
	if bios_tex:
		var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
		if screen_tex_rect and is_instance_valid(screen_tex_rect):
			screen_tex_rect.texture = bios_tex
		_apply_screen_texture_to_main_pc_3d(bios_tex)

	for child in root.get_children():
		if child.name not in ["ScreenTexture", "StatusPanel", "TaskProgressTracker", "ExitMonitorBtn"]:
			child.queue_free()

	_bios_overlay = PanelContainer.new()
	_bios_overlay.name = "BIOSOverlay"
	_bios_overlay.anchor_left = 0.05
	_bios_overlay.anchor_right = 0.95
	_bios_overlay.anchor_top = 0.16 # Lowered so "PC BUILDING" text on BIOS SCREEN background is visible!
	_bios_overlay.anchor_bottom = 0.96

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.04, 0.08, 0.22, 0.88)
	ws.border_width_left = 3
	ws.border_width_top = 3
	ws.border_width_right = 3
	ws.border_width_bottom = 3
	ws.border_color = Color(0.5, 0.65, 0.85, 0.9)
	_bios_overlay.add_theme_stylebox_override("panel", ws)
	root.add_child(_bios_overlay)

	# Ensure Task Progress tracker is active and rendered at top z-index below Exit Monitor button
	_create_task_tracker_ui_coc1_3(root)
	var tracker = root.get_node_or_null("TaskProgressTracker") as Control
	if tracker:
		tracker.visible = true
		root.move_child(tracker, -1)
		# Compact Task Progress HUD inside BIOS setup to show ONLY the remaining 3 items
		if _task_step_labels.size() >= 7:
			for idx in range(4):
				var item_parent = _task_step_labels[idx].get_parent()
				if item_parent: item_parent.visible = false
			_task_tracker_panel.offset_top = 55
			_task_tracker_panel.offset_bottom = 175

	_refresh_bios_ui()

func _discard_bios_changes_and_exit() -> void:
	# Revert uncommitted working draft variables back to last saved state
	_bios_boot_mode = _saved_bios_boot_mode
	_bios_boot_1st = _saved_bios_boot_1st
	_bios_boot_2nd = _saved_bios_boot_2nd
	_bios_boot_3rd = _saved_bios_boot_3rd
	_bios_secure_boot = _saved_bios_secure_boot

	if _bios_overlay and is_instance_valid(_bios_overlay):
		_bios_overlay.queue_free()
	_bios_overlay = null

	_show_assessment_error_popup(
		"⚠️ CHANGES DISCARDED",
		"You exited BIOS without saving. Press [F10] or select Save Changes and Reset to apply your settings."
	)

func _refresh_bios_ui() -> void:
	if not _bios_overlay or not is_instance_valid(_bios_overlay):
		return

	for child in _bios_overlay.get_children():
		child.queue_free()

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 26)
	margin.add_theme_constant_override("margin_bottom", 12)
	_bios_overlay.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "Aptio Setup Utility - Copyright (C) 2026 American Megatrends, Inc."
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var tab_names = ["  Main  ", "  Advanced  ", "  Boot  ", "  Security  ", "  Save & Exit  "]
	var tab_hbox = HBoxContainer.new()
	tab_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	tab_hbox.add_theme_constant_override("separation", 12)
	vbox.add_child(tab_hbox)

	for idx in range(tab_names.size()):
		var t_btn = Button.new()
		t_btn.text = tab_names[idx]
		t_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		t_btn.add_theme_font_size_override("font_size", 12)

		var t_sb = StyleBoxFlat.new()
		if idx == _bios_active_tab:
			t_sb.bg_color = Color(0.85, 0.7, 0.15)
			t_btn.add_theme_color_override("font_color", Color.BLACK)
		else:
			t_sb.bg_color = Color(0.1, 0.2, 0.4)
			t_btn.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
		t_sb.corner_radius_top_left = 4
		t_sb.corner_radius_top_right = 4
		t_btn.add_theme_stylebox_override("normal", t_sb)

		var tab_i = idx
		t_btn.pressed.connect(func():
			_bios_active_tab = tab_i
			_bios_selected_index = 0
			_refresh_bios_ui()
		)
		tab_hbox.add_child(t_btn)

	vbox.add_child(HSeparator.new())

	var content_margin = MarginContainer.new()
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(content_margin)

	var item_vbox = VBoxContainer.new()
	item_vbox.add_theme_constant_override("separation", 6)
	content_margin.add_child(item_vbox)

	match _bios_active_tab:
		0: _render_bios_main_tab(item_vbox)
		1: _render_bios_advanced_tab(item_vbox)
		2: _render_bios_boot_tab(item_vbox)
		3: _render_bios_security_tab(item_vbox)
		4: _render_bios_save_exit_tab(item_vbox)

	vbox.add_child(HSeparator.new())

	var legend_lbl = Label.new()
	legend_lbl.text = "[←/→] Navigate Tabs   [↑/↓] Select Item   [Enter/+/-] Change Option   [F10] Save & Exit   [ESC] Exit"
	legend_lbl.add_theme_font_size_override("font_size", 11)
	legend_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	legend_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(legend_lbl)

func _render_bios_main_tab(parent: VBoxContainer) -> void:
	var items = [
		["System Date", "[ Fri 08/14/2026 ]"],
		["System Time", "[ 10:15:30 ]"],
		["BIOS Version", "Aptio 2.20.1270"],
		["Processor", "Intel Core i7-12700K @ 3.60GHz"],
		["Total Memory", "16384 MB (DDR4 3200MHz)"],
		["System Language", "[ English ]"]
	]
	_render_bios_item_list(parent, items)

	var note = Label.new()
	note.text = "\n* Press [RIGHT ARROW] to navigate from Main tab to Boot tab."
	note.add_theme_font_size_override("font_size", 11)
	note.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	parent.add_child(note)

func _render_bios_advanced_tab(parent: VBoxContainer) -> void:
	var items = [
		["CPU Configuration", "> Submenu"],
		["SATA Configuration", "[ AHCI ]"],
		["USB Configuration", "[ Enabled ]"],
		["Onboard Devices Configuration", "> Submenu"]
	]
	_render_bios_item_list(parent, items)

func _render_bios_boot_tab(parent: VBoxContainer) -> void:
	var hdr = Label.new()
	hdr.text = "Boot Configuration & Device Priority\n"
	hdr.add_theme_font_size_override("font_size", 12)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	parent.add_child(hdr)

	var items = [
		["Boot Mode Select", "[ " + _bios_boot_mode + " ]"],
		["BOOT OPTION PRIORITIES", ""],
		["1st Boot Device", "[ " + _bios_boot_1st + " ]"],
		["2nd Boot Device", "[ " + _bios_boot_2nd + " ]"],
		["3rd Boot Device", "[ " + _bios_boot_3rd + " ]"]
	]
	_render_bios_item_list(parent, items)

func _render_bios_security_tab(parent: VBoxContainer) -> void:
	var items = [
		["Administrator Password", "Not Installed"],
		["User Password", "Not Installed"],
		["Secure Boot", "[ " + _bios_secure_boot + " ]"]
	]
	_render_bios_item_list(parent, items)

func _render_bios_save_exit_tab(parent: VBoxContainer) -> void:
	var items = [
		["Save Changes and Reset", "[ Enter ]"],
		["Discard Changes and Exit", "[ ESC ]"],
		["Restore Defaults", "[ F9 ]"]
	]
	_render_bios_item_list(parent, items)

func _render_bios_item_list(parent: VBoxContainer, items: Array) -> void:
	for idx in range(items.size()):
		var pair = items[idx]
		var label_text = pair[0]
		var val_text = pair[1]

		var btn = Button.new()
		btn.custom_minimum_size = Vector2(0, 32)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var margin = MarginContainer.new()
		margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		margin.add_theme_constant_override("margin_left", 12)
		margin.add_theme_constant_override("margin_right", 12)
		margin.add_theme_constant_override("margin_top", 4)
		margin.add_theme_constant_override("margin_bottom", 4)
		margin.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var inner_hb = HBoxContainer.new()
		inner_hb.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var l_lbl = Label.new()
		l_lbl.text = label_text
		l_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		l_lbl.add_theme_font_size_override("font_size", 13)

		var r_lbl = Label.new()
		r_lbl.text = val_text
		r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		r_lbl.add_theme_font_size_override("font_size", 13)

		var sb = StyleBoxFlat.new()
		if idx == _bios_selected_index:
			sb.bg_color = Color(0.2, 0.45, 0.85, 0.95)
			sb.border_width_left = 2
			sb.border_width_right = 2
			sb.border_width_top = 2
			sb.border_width_bottom = 2
			sb.border_color = Color(0.6, 0.85, 1.0, 1.0)
			l_lbl.add_theme_color_override("font_color", Color.WHITE)
			r_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
		else:
			sb.bg_color = Color(0.08, 0.12, 0.22, 0.6)
			sb.border_width_left = 1
			sb.border_width_right = 1
			sb.border_width_top = 1
			sb.border_width_bottom = 1
			sb.border_color = Color(0.2, 0.3, 0.5, 0.4)
			l_lbl.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
			r_lbl.add_theme_color_override("font_color", Color(0.7, 0.85, 1.0))

		sb.corner_radius_top_left = 4
		sb.corner_radius_top_right = 4
		sb.corner_radius_bottom_left = 4
		sb.corner_radius_bottom_right = 4
		btn.add_theme_stylebox_override("normal", sb)
		btn.add_theme_stylebox_override("hover", sb)
		btn.add_theme_stylebox_override("pressed", sb)

		inner_hb.add_child(l_lbl)
		inner_hb.add_child(r_lbl)
		margin.add_child(inner_hb)
		btn.add_child(margin)
		parent.add_child(btn)

		var item_i = idx
		btn.pressed.connect(func():
			_bios_selected_index = item_i
			_refresh_bios_ui()
			_activate_current_bios_item()
		)

func _handle_bios_keyboard_input(keycode: int) -> void:
	if _bios_save_confirm_dialog and is_instance_valid(_bios_save_confirm_dialog):
		return
	if _bios_picker_window and is_instance_valid(_bios_picker_window):
		return

	match keycode:
		KEY_LEFT:
			_bios_active_tab = posmod(_bios_active_tab - 1, 5)
			_bios_selected_index = 0
			_refresh_bios_ui()
		KEY_RIGHT:
			_bios_active_tab = posmod(_bios_active_tab + 1, 5)
			_bios_selected_index = 0
			_refresh_bios_ui()
		KEY_UP:
			_bios_selected_index = max(0, _bios_selected_index - 1)
			_refresh_bios_ui()
		KEY_DOWN:
			var max_idx = _get_max_index_for_active_tab()
			_bios_selected_index = min(max_idx, _bios_selected_index + 1)
			_refresh_bios_ui()
		KEY_ENTER, KEY_KP_ENTER, KEY_EQUAL, KEY_MINUS:
			_activate_current_bios_item()
		KEY_F10:
			_open_bios_save_confirm_dialog()
		KEY_ESCAPE:
			_discard_bios_changes_and_exit()

func _get_max_index_for_active_tab() -> int:
	match _bios_active_tab:
		0: return 5
		1: return 3
		2: return 4
		3: return 2
		4: return 2
		_: return 0

func _activate_current_bios_item() -> void:
	match _bios_active_tab:
		2: # Boot Tab
			if _bios_selected_index == 0:
				_open_bios_option_picker("Boot Mode Select", ["Legacy", "UEFI", "UEFI-CSM"], _bios_boot_mode, func(val):
					_bios_boot_mode = val
					_check_bios_step_progression()
					_refresh_bios_ui()
				)
			elif _bios_selected_index == 2:
				_open_bios_option_picker("1st Boot Device", ["USB: WaysOS_BOOT (16GB)", "Hard Drive: SSD 120GB", "CD/DVD-ROM Drive"], _bios_boot_1st, func(val):
					if val != _bios_boot_1st:
						_bios_boot_2nd = _bios_boot_1st
						_bios_boot_1st = val
					_check_bios_step_progression()
					_refresh_bios_ui()
				)
		3: # Security Tab
			if _bios_selected_index == 2:
				_open_bios_option_picker("Secure Boot", ["Disabled", "Enabled"], _bios_secure_boot, func(val):
					_bios_secure_boot = val
					_check_bios_step_progression()
					_refresh_bios_ui()
				)
		4: # Save & Exit Tab
			if _bios_selected_index == 0:
				_open_bios_save_confirm_dialog()
			elif _bios_selected_index == 1:
				_discard_bios_changes_and_exit()
			elif _bios_selected_index == 2:
				_bios_boot_mode = "UEFI"
				_bios_boot_1st = "Hard Drive: SSD 120GB"
				_bios_boot_2nd = "USB: WaysOS_BOOT (16GB)"
				_bios_boot_3rd = "CD/DVD-ROM Drive"
				_bios_secure_boot = "Enabled"
				_refresh_bios_ui()

func _check_bios_step_progression() -> void:
	if is_coc1_3:
		if (_bios_boot_mode == "Legacy" or _bios_boot_mode == "UEFI-CSM") and _bios_boot_1st == "USB: WaysOS_BOOT (16GB)":
			if _coc1_3_step < 5:
				_coc1_3_step = 5
				_update_task_tracker_coc1_3()

		if _bios_secure_boot == "Disabled":
			if _coc1_3_step < 6:
				_coc1_3_step = 6
				_update_task_tracker_coc1_3()

func _open_bios_option_picker(item_name: String, options: Array, current_val: String, on_select: Callable) -> void:
	if _bios_picker_window and is_instance_valid(_bios_picker_window):
		_bios_picker_window.queue_free()

	_bios_picker_window = PanelContainer.new()
	_bios_picker_window.name = "BIOSPickerWindow"
	_bios_picker_window.anchor_left = 0.5
	_bios_picker_window.anchor_right = 0.5
	_bios_picker_window.anchor_top = 0.5
	_bios_picker_window.anchor_bottom = 0.5
	_bios_picker_window.offset_left = -180
	_bios_picker_window.offset_right = 180
	_bios_picker_window.offset_top = -90
	_bios_picker_window.offset_bottom = 90

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.1, 0.14, 0.25, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.85, 0.7, 0.15)
	ws.corner_radius_top_left = 6
	ws.corner_radius_top_right = 6
	ws.corner_radius_bottom_left = 6
	ws.corner_radius_bottom_right = 6
	_bios_picker_window.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_bios_picker_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	_bios_picker_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = item_name
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	for opt in options:
		var btn = Button.new()
		btn.text = "  " + String(opt) + "  "
		btn.custom_minimum_size.y = 28
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		var sb = StyleBoxFlat.new()
		if String(opt) == current_val:
			sb.bg_color = Color(0.2, 0.5, 0.9)
			btn.add_theme_color_override("font_color", Color.WHITE)
		else:
			sb.bg_color = Color(0.12, 0.18, 0.3)
			btn.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))

		btn.add_theme_stylebox_override("normal", sb)

		var opt_val = String(opt)
		btn.pressed.connect(func():
			_bios_picker_window.queue_free()
			on_select.call(opt_val)
		)
		vbox.add_child(btn)

func _open_bios_save_confirm_dialog() -> void:
	if _bios_save_confirm_dialog and is_instance_valid(_bios_save_confirm_dialog):
		return

	_bios_save_confirm_dialog = PanelContainer.new()
	_bios_save_confirm_dialog.name = "BIOSSaveConfirmDialog"
	_bios_save_confirm_dialog.anchor_left = 0.5
	_bios_save_confirm_dialog.anchor_right = 0.5
	_bios_save_confirm_dialog.anchor_top = 0.5
	_bios_save_confirm_dialog.anchor_bottom = 0.5
	_bios_save_confirm_dialog.offset_left = -210
	_bios_save_confirm_dialog.offset_right = 210
	_bios_save_confirm_dialog.offset_top = -90
	_bios_save_confirm_dialog.offset_bottom = 90

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.25, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.85, 0.7, 0.15)
	ws.corner_radius_top_left = 6
	ws.corner_radius_top_right = 6
	ws.corner_radius_bottom_left = 6
	ws.corner_radius_bottom_right = 6
	_bios_save_confirm_dialog.add_theme_stylebox_override("panel", ws)
	_monitor_overlay.add_child(_bios_save_confirm_dialog)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_bios_save_confirm_dialog.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var msg_lbl = Label.new()
	msg_lbl.text = "Save configuration changes and exit now?"
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 13)
	msg_lbl.add_theme_color_override("font_color", Color.WHITE)
	msg_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(msg_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 24)
	vbox.add_child(btn_hbox)

	var yes_btn = Button.new()
	yes_btn.text = "       [ Yes ]       "
	yes_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hbox.add_child(yes_btn)

	var no_btn = Button.new()
	no_btn.text = "       [ No ]       "
	no_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	no_btn.pressed.connect(func(): _bios_save_confirm_dialog.queue_free())
	btn_hbox.add_child(no_btn)

	yes_btn.pressed.connect(func():
		_bios_save_confirm_dialog.queue_free()
		_on_bios_save_confirmed()
	)

func _on_bios_save_confirmed() -> void:
	# Commit working draft variables to saved state
	_saved_bios_boot_mode = _bios_boot_mode
	_saved_bios_boot_1st = _bios_boot_1st
	_saved_bios_boot_2nd = _bios_boot_2nd
	_saved_bios_boot_3rd = _bios_boot_3rd
	_saved_bios_secure_boot = _bios_secure_boot

	if _bios_overlay and is_instance_valid(_bios_overlay):
		_bios_overlay.queue_free()
	_bios_overlay = null

	var is_boot_1st_ok = (_saved_bios_boot_1st == "USB: WaysOS_BOOT (16GB)")
	var is_boot_mode_ok = (_saved_bios_boot_mode == "Legacy" or _saved_bios_boot_mode == "UEFI-CSM")
	var is_secure_boot_ok = (_saved_bios_secure_boot == "Disabled")

	if not is_boot_1st_ok:
		_show_assessment_error_popup(
			"❌ BOOT ORDER ERROR",
			"System booted from Hard Drive (SSD). You must set USB: WaysOS_BOOT as the 1st Boot Priority to start installation."
		)
	elif not is_boot_mode_ok:
		_show_assessment_error_popup(
			"❌ BOOT MODE MISMATCH",
			"The USB installer was created using MBR scheme. Please set Boot Mode to Legacy or UEFI-CSM."
		)
	elif not is_secure_boot_ok:
		_show_assessment_error_popup(
			"⚠️ SECURE BOOT VIOLATION",
			"Invalid signature detected. Please disable Secure Boot in the Security Tab to allow booting from unverified USB media."
		)
	else:
		_coc1_3_step = 7
		_update_task_tracker_coc1_3()
		_show_quest_1_3_completion_popup()

# ------------------------------------------------------------------------------
# COC 1.3 QUEST COMPLETION BANNER
# ------------------------------------------------------------------------------
func _show_quest_1_3_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window):
		return

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		var tracker = _monitor_overlay.get_node_or_null("PC2MonitorRoot/TaskProgressTracker")
		if tracker: tracker.visible = false
		for btn in _monitor_overlay.find_children("", "Button", true, false):
			if btn.text.contains("Exit Monitor") or btn.name.begins_with("ExitMonitor"):
				btn.visible = false
				btn.queue_free()
	var ui_tracker = get_node_or_null("UI/TaskProgressTracker")
	if ui_tracker: ui_tracker.visible = false

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -240
	_quest_completed_window.offset_right = 240
	_quest_completed_window.offset_top = -150
	_quest_completed_window.offset_bottom = 150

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
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 1.3 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Configure BIOS Settings\nStatus: SUCCESS!\n\nBoot mode set to Legacy / UEFI-CSM, 1st boot device set to USB: WaysOS_BOOT (16GB), and Secure Boot disabled."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(180, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	Global.update_quest_progress(13, 100.0)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_stop_coc1_3_usb_flashing()
		if _monitor_overlay:
			_monitor_overlay.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ==============================================================================
# COC 1.4 — INSTALL OPERATING SYSTEM WIZARD & LOGIC
# ==============================================================================
func _setup_coc1_4_environment() -> void:
	usb_quest_state = USBQuestState.INSERTED
	ups_main_power_on = true
	Global.is_pc_power_on = true
	_set_pc_power_visuals(true)
	_set_light_indicator_color(Color.GREEN)

func _create_task_tracker_ui_coc1_4(parent: Control = null) -> void:
	var root = parent if parent else get_node_or_null("UI")
	if not root: return

	var old = root.get_node_or_null("TaskProgressTracker")
	if old: old.queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"

	if parent:
		_task_tracker_panel.anchor_left = 0.0
		_task_tracker_panel.anchor_right = 0.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = 15
		_task_tracker_panel.offset_top = 15
		_task_tracker_panel.offset_right = 320
		_task_tracker_panel.offset_bottom = 290
	else:
		_task_tracker_panel.anchor_left = 0.0
		_task_tracker_panel.anchor_right = 0.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = 15
		_task_tracker_panel.offset_top = 15
		_task_tracker_panel.offset_right = 320
		_task_tracker_panel.offset_bottom = 290

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_task_tracker_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_task_tracker_panel)

	var vbox = VBoxContainer.new()
	vbox.name = "ChecklistVBox"
	vbox.add_theme_constant_override("separation", 8)
	_task_tracker_panel.add_child(vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 1.4"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(header)

	var steps = [
		"USB Boot & Loading Setup Files",
		"Language & Regional Preferences",
		"Select OS Edition (WaysOS 10 Pro 64-bit)",
		"Accept License & Custom Installation",
		"Partition Drive 0 & Select Primary Partition",
		"Install WaysOS Files (0% ... 100%)",
		"Second Boot & System Initialization",
		"OOBE Account Setup & Privacy Settings"
	]

	for i in range(steps.size()):
		var item_hbox = HBoxContainer.new()
		item_hbox.name = "ItemHBox_%d" % i
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.name = "StepLabel_%d" % i
		lbl.text = steps[i]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		vbox.add_child(item_hbox)

	_update_task_tracker_coc1_4()

func _update_task_tracker_coc1_4() -> void:
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		return

	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	for i in range(8):
		var item_hbox = vbox.get_node_or_null("ItemHBox_%d" % i) as HBoxContainer
		if not item_hbox: continue
		var icon_box = item_hbox.get_child(0) as PanelContainer if item_hbox else null
		var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
		var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null
		var lbl = item_hbox.get_node_or_null("StepLabel_%d" % i) as Label

		var is_done = (i < _coc1_4_step)
		if icon_lbl: icon_lbl.text = "✓" if is_done else ""
		if ib_style:
			ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
			ib_style.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		if lbl:
			lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))

func _create_coc1_4_wizard_window(root: Control, title_text: String) -> void:
	if _coc1_4_wizard_window and is_instance_valid(_coc1_4_wizard_window):
		_coc1_4_wizard_window.queue_free()

	_coc1_4_wizard_window = PanelContainer.new()
	_coc1_4_wizard_window.name = "Coc14WizardWindow"
	_coc1_4_wizard_window.anchor_left = 0.5
	_coc1_4_wizard_window.anchor_right = 0.5
	_coc1_4_wizard_window.anchor_top = 0.5
	_coc1_4_wizard_window.anchor_bottom = 0.5
	_coc1_4_wizard_window.offset_left = -260
	_coc1_4_wizard_window.offset_right = 260
	_coc1_4_wizard_window.offset_top = -90
	_coc1_4_wizard_window.offset_bottom = 250

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.06, 0.1, 0.18, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.2, 0.55, 0.85, 0.9)
	ws.corner_radius_top_left = 10
	ws.corner_radius_top_right = 10
	ws.corner_radius_bottom_left = 10
	ws.corner_radius_bottom_right = 10
	ws.shadow_color = Color(0, 0, 0, 0.5)
	ws.shadow_size = 10
	_coc1_4_wizard_window.add_theme_stylebox_override("panel", ws)
	root.add_child(_coc1_4_wizard_window)
	root.move_child(_coc1_4_wizard_window, -1)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	_coc1_4_wizard_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.name = "WizardVBox"
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_lbl = Label.new()
	title_lbl.text = "💿  " + title_text
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.85, 0.92, 1.0))
	vbox.add_child(title_lbl)

	vbox.add_child(HSeparator.new())

func _get_coc1_4_wizard_vbox() -> VBoxContainer:
	if not _coc1_4_wizard_window or not is_instance_valid(_coc1_4_wizard_window):
		return null
	var margin = _coc1_4_wizard_window.get_child(0) as MarginContainer
	if not margin: return null
	return margin.get_node_or_null("WizardVBox") as VBoxContainer

func _create_wizard_label(text: String) -> Label:
	var l = Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.8, 0.88, 1.0))
	return l

func _create_wizard_field(text: String) -> Label:
	var l = Label.new()
	l.text = " [ " + text + " ] "
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	return l

# STEP 2: Language & Preferences
func _start_coc1_4_wizard_step2(root: Control) -> void:
	for child in root.get_children():
		if child is RoundLoadingSpinner or child.name == "Coc1_4_RoundSpinner":
			child.queue_free()

	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Language and regional preferences"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	grid.add_child(_create_wizard_label("Language to install:"))
	grid.add_child(_create_wizard_field("WaysOS English (Philippines)"))

	grid.add_child(_create_wizard_label("Time and currency format:"))
	grid.add_child(_create_wizard_field("English (Philippines)"))

	grid.add_child(_create_wizard_label("Keyboard or input method:"))
	grid.add_child(_create_wizard_field("US"))

	vbox.add_child(HSeparator.new())

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hb)

	var next_btn = Button.new()
	next_btn.text = " Next > "
	next_btn.custom_minimum_size = Vector2(90, 32)
	next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(next_btn)

	next_btn.pressed.connect(func():
		_start_coc1_4_wizard_install_now(root)
	)

func _start_coc1_4_wizard_install_now(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var center_box = VBoxContainer.new()
	center_box.alignment = BoxContainer.ALIGNMENT_CENTER
	center_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_box.add_theme_constant_override("separation", 24)
	vbox.add_child(center_box)

	var logo_lbl = Label.new()
	logo_lbl.text = "💿 WaysOS 10"
	logo_lbl.add_theme_font_size_override("font_size", 28)
	logo_lbl.add_theme_color_override("font_color", Color(0.3, 0.75, 1.0))
	logo_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_box.add_child(logo_lbl)

	var install_btn = Button.new()
	install_btn.text = "  Install Now  "
	install_btn.custom_minimum_size = Vector2(140, 42)
	install_btn.add_theme_font_size_override("font_size", 16)
	install_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	install_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	center_box.add_child(install_btn)

	install_btn.pressed.connect(func():
		_coc1_4_step = 2
		_update_task_tracker_coc1_4()
		_start_coc1_4_wizard_step3(root)
	)

# STEP 3: Operating System Edition
func _start_coc1_4_wizard_step3(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Select the operating system you want to install"
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var item_list = ItemList.new()
	item_list.custom_minimum_size.y = 120
	item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	item_list.add_item("WaysOS 10 Home (64-bit)")
	item_list.add_item("WaysOS 10 Pro (64-bit)")
	item_list.add_item("WaysOS Server 2016 DataCenter")
	vbox.add_child(item_list)

	if _coc1_4_selected_edition == "WaysOS 10 Pro (64-bit)":
		item_list.select(1)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	btn_hb.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_hb)

	var next_btn = Button.new()
	next_btn.text = " Next > "
	next_btn.custom_minimum_size = Vector2(90, 32)
	next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(next_btn)

	next_btn.pressed.connect(func():
		var sel = item_list.get_selected_items()
		if sel.size() == 0:
			_show_assessment_error_popup("⚠️ SELECT EDITION", "Please select an operating system edition to continue.")
			return

		var idx = sel[0]
		if idx == 1:
			_coc1_4_selected_edition = "WaysOS 10 Pro (64-bit)"
			_coc1_4_step = 3
			_update_task_tracker_coc1_4()
			_start_coc1_4_wizard_step4a(root)
		else:
			_show_assessment_error_popup(
				"⚠️ WRONG EDITION SELECTED",
				"Please select WaysOS 10 Pro (64-bit) as required by assessment guidelines."
			)
	)

# STEP 4: License Agreement (4A) & Custom Installation (4B)
func _start_coc1_4_wizard_step4a(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Applicable notices and license terms"
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var license_txt = TextEdit.new()
	license_txt.editable = false
	license_txt.custom_minimum_size.y = 110
	license_txt.size_flags_vertical = Control.SIZE_EXPAND_FILL
	license_txt.text = "MICROSOFT SOFTWARE LICENSE TERMS\nWaysOS 10 PRO OPERATING SYSTEM\n\nBy using this software, you accept these terms. If you do not accept them, do not use the software.\n1. Installation and Use Rights.\n2. Scope of License.\n3. Documentation and Support Services."
	vbox.add_child(license_txt)

	var accept_chk = CheckBox.new()
	accept_chk.text = " I accept the license terms"
	accept_chk.button_pressed = _coc1_4_license_accepted
	vbox.add_child(accept_chk)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hb)

	var next_btn = Button.new()
	next_btn.text = " Next > "
	next_btn.custom_minimum_size = Vector2(90, 32)
	next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(next_btn)

	next_btn.pressed.connect(func():
		if not accept_chk.button_pressed:
			_show_assessment_error_popup("⚠️ LICENSE TERMS", "You must accept the license terms before proceeding with the installation.")
			return
		_coc1_4_license_accepted = true
		_start_coc1_4_wizard_step4b(root)
	)

func _start_coc1_4_wizard_step4b(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Which type of installation do you want?"
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var upgrade_btn = Button.new()
	upgrade_btn.text = " 🔄 Upgrade: Keep files, settings, and apps\n     Files, settings, and applications are moved to WaysOS."
	upgrade_btn.custom_minimum_size.y = 54
	upgrade_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	upgrade_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	vbox.add_child(upgrade_btn)

	var custom_btn = Button.new()
	custom_btn.text = " ⚙️ Custom: Install WaysOS only (advanced)\n     The files, settings, and apps aren't moved to WaysOS."
	custom_btn.custom_minimum_size.y = 54
	custom_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	custom_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	vbox.add_child(custom_btn)

	upgrade_btn.pressed.connect(func():
		_show_assessment_error_popup(
			"❌ Compatibility Report",
			"Upgrade option unavailable via bootable media. Choose Custom instead."
		)
	)

	custom_btn.pressed.connect(func():
		_coc1_4_step = 4
		_update_task_tracker_coc1_4()
		_start_coc1_4_wizard_step5(root)
	)

# STEP 5: Drive Partitioning
func _start_coc1_4_wizard_step5(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Where do you want to install WaysOS?"
	hdr.add_theme_font_size_override("font_size", 14)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var item_list = ItemList.new()
	item_list.custom_minimum_size.y = 110
	item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL

	if _coc1_4_partition_state == 0:
		item_list.add_item("Drive 0 Unallocated Space                    Total: 240.0 GB   Free: 240.0 GB")
	else:
		item_list.add_item("Drive 0 Partition 1: System Reserved      Total: 500 MB     Free: 450 MB")
		item_list.add_item("Drive 0 Partition 2: Primary              Total: 239.5 GB   Free: 239.5 GB")
		if _coc1_4_selected_partition >= 0 and _coc1_4_selected_partition < item_list.get_item_count():
			item_list.select(_coc1_4_selected_partition)

	vbox.add_child(item_list)

	var tool_hb = HBoxContainer.new()
	tool_hb.add_theme_constant_override("separation", 10)
	vbox.add_child(tool_hb)

	var new_btn = Button.new()
	new_btn.text = " ➕ New "
	new_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	new_btn.disabled = (_coc1_4_partition_state == 1)
	tool_hb.add_child(new_btn)

	var del_btn = Button.new()
	del_btn.text = " ✖ Delete "
	del_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	del_btn.disabled = (_coc1_4_partition_state == 0)
	tool_hb.add_child(del_btn)

	var format_btn = Button.new()
	format_btn.text = " 🧹 Format "
	format_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	format_btn.disabled = (_coc1_4_partition_state == 0)
	tool_hb.add_child(format_btn)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hb)

	var next_btn = Button.new()
	next_btn.text = " Next > "
	next_btn.custom_minimum_size = Vector2(90, 32)
	next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(next_btn)

	new_btn.pressed.connect(func():
		_open_partition_new_dialog(root)
	)

	del_btn.pressed.connect(func():
		_coc1_4_partition_state = 0
		_coc1_4_selected_partition = -1
		_start_coc1_4_wizard_step5(root)
	)

	format_btn.pressed.connect(func():
		_show_assessment_error_popup("STATUS", "Partition formatted successfully.")
	)

	next_btn.pressed.connect(func():
		if _coc1_4_partition_state == 0:
			_show_assessment_error_popup(
				"⚠️ CREATE PARTITION",
				"Please create a partition table first using the New button."
			)
			return

		var sel = item_list.get_selected_items()
		if sel.size() == 0:
			_show_assessment_error_popup("⚠️ SELECT PARTITION", "Please select a partition to install WaysOS.")
			return

		var p_idx = sel[0]
		if p_idx == 0:
			_show_assessment_error_popup(
				"❌ INSUFFICIENT DISK SPACE",
				"WaysOS requires at least 20 GB of disk space. The selected partition is too small."
			)
		elif p_idx == 1:
			_coc1_4_selected_partition = 1
			_coc1_4_step = 5
			_update_task_tracker_coc1_4()
			_start_coc1_4_wizard_step6(root)
	)

func _open_partition_new_dialog(root: Control) -> void:
	var dlg = PanelContainer.new()
	dlg.name = "NewPartitionDialog"
	dlg.anchor_left = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -180
	dlg.offset_right = 180
	dlg.offset_top = -80
	dlg.offset_bottom = 80

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.22, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.6, 0.9, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	dlg.add_theme_stylebox_override("panel", style)
	root.add_child(dlg)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	dlg.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var lbl = Label.new()
	lbl.text = "Create Partition Size (MB):"
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	vbox.add_child(lbl)

	var line_edit = LineEdit.new()
	line_edit.text = "245760"
	vbox.add_child(line_edit)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	btn_hb.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_hb)

	var apply_btn = Button.new()
	apply_btn.text = " Apply "
	apply_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(apply_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = " Cancel "
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(cancel_btn)

	cancel_btn.pressed.connect(func(): dlg.queue_free())

	apply_btn.pressed.connect(func():
		dlg.queue_free()
		_open_partition_system_confirm_dialog(root)
	)

func _open_partition_system_confirm_dialog(root: Control) -> void:
	var dlg = PanelContainer.new()
	dlg.name = "SystemPartitionConfirmDialog"
	dlg.anchor_left = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -220
	dlg.offset_right = 220
	dlg.offset_top = -90
	dlg.offset_bottom = 90

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.22, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.6, 0.9, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	dlg.add_theme_stylebox_override("panel", style)
	root.add_child(dlg)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	dlg.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var msg = Label.new()
	msg.text = "To ensure that all WaysOS features work correctly, WaysOS might create additional partitions for system files."
	msg.add_theme_font_size_override("font_size", 12)
	msg.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(msg)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	btn_hb.add_theme_constant_override("separation", 12)
	vbox.add_child(btn_hb)

	var ok_btn = Button.new()
	ok_btn.text = "       [ OK ]       "
	ok_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(ok_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = "   [ Cancel ]   "
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(cancel_btn)

	cancel_btn.pressed.connect(func(): dlg.queue_free())

	ok_btn.pressed.connect(func():
		dlg.queue_free()
		_coc1_4_partition_state = 1
		_coc1_4_selected_partition = 1
		_start_coc1_4_wizard_step5(root)
	)

# STEP 6: Installing WaysOS (0% ... 100%)
func _fail_coc1_4_installation_usb_removed() -> void:
	if not _coc1_4_is_installing: return
	_coc1_4_is_installing = false
	if _coc1_4_install_tween and is_instance_valid(_coc1_4_install_tween):
		_coc1_4_install_tween.kill()

	if _coc1_4_wizard_window and is_instance_valid(_coc1_4_wizard_window):
		_coc1_4_wizard_window.queue_free()

	_show_assessment_error_popup(
		"❌ WINDOWS INSTALLATION CANNOT CONTINUE",
		"WaysOS cannot install required files. The installation source file is missing or corrupted. Error code: 0x80070017."
	)

func _start_coc1_4_wizard_step6(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS 10 Setup")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Installing WaysOS..."
	hdr.add_theme_font_size_override("font_size", 16)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	vbox.add_child(HSeparator.new())

	var steps_vbox = VBoxContainer.new()
	steps_vbox.add_theme_constant_override("separation", 10)
	vbox.add_child(steps_vbox)

	var lbl1 = Label.new()
	lbl1.text = "[✓] Copying WaysOS files"
	lbl1.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	steps_vbox.add_child(lbl1)

	var lbl2 = Label.new()
	lbl2.text = "[⏳] Getting files ready for installation (0%)"
	lbl2.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	steps_vbox.add_child(lbl2)

	var lbl3 = Label.new()
	lbl3.text = "[  ] Installing features"
	lbl3.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
	steps_vbox.add_child(lbl3)

	var lbl4 = Label.new()
	lbl4.text = "[  ] Finishing up"
	lbl4.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
	steps_vbox.add_child(lbl4)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size.y = 22
	pbar.max_value = 100.0
	pbar.value = 0.0
	vbox.add_child(pbar)

	_coc1_4_is_installing = true
	_coc1_4_install_tween = create_tween()
	_coc1_4_install_tween.tween_property(pbar, "value", 100.0, 5.0)
	_coc1_4_install_tween.parallel().tween_method(func(val: float):
		if usb_quest_state != USBQuestState.INSERTED or not Global.is_pc_power_on:
			_fail_coc1_4_installation_usb_removed()
			return
		if is_instance_valid(lbl2):
			lbl2.text = "[⏳] Getting files ready for installation (%d%%)" % int(val)
			if val >= 85.0:
				lbl2.text = "[✓] Getting files ready for installation (100%)"
				lbl2.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
				if is_instance_valid(lbl3):
					lbl3.text = "[✓] Installing features"
					lbl3.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
				if is_instance_valid(lbl4):
					lbl4.text = "[⏳] Finishing up"
					lbl4.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	, 0.0, 100.0, 5.0)

	_coc1_4_install_tween.tween_callback(func():
		_coc1_4_is_installing = false
		if usb_quest_state != USBQuestState.INSERTED or not Global.is_pc_power_on:
			_fail_coc1_4_installation_usb_removed()
			return
		if not is_instance_valid(root): return
		if is_instance_valid(lbl4):
			lbl4.text = "[✓] Finishing up"
			lbl4.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))

		_coc1_4_step = 6
		_update_task_tracker_coc1_4()

		_start_coc1_4_second_boot_step7(root)
	)

# STEP 7: Second Boot Loading Phase (3 seconds)
func _start_coc1_4_second_boot_step7(root: Control) -> void:
	if _coc1_4_wizard_window and is_instance_valid(_coc1_4_wizard_window):
		_coc1_4_wizard_window.queue_free()

	var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	if not loading_tex:
		loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	if loading_tex:
		var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
		if screen_tex_rect and is_instance_valid(screen_tex_rect):
			screen_tex_rect.texture = loading_tex
		_apply_screen_texture_to_main_pc_3d(loading_tex)

	var spinner_label = root.get_node_or_null("LoadingSpinner") as Label
	if spinner_label and is_instance_valid(spinner_label):
		spinner_label.visible = false
		spinner_label.text = ""

	var round_spinner = RoundLoadingSpinner.new()
	round_spinner.name = "Coc1_4_Step7_RoundSpinner"
	round_spinner.anchor_left = 0.5
	round_spinner.anchor_right = 0.5
	round_spinner.anchor_top = 0.91
	round_spinner.anchor_bottom = 0.91
	round_spinner.offset_left = -30.0
	round_spinner.offset_right = 30.0
	round_spinner.offset_top = -30.0
	round_spinner.offset_bottom = 30.0
	root.add_child(round_spinner)

	var load_status_lbl = Label.new()
	load_status_lbl.name = "SecondBootStatusLabel"
	load_status_lbl.text = "Getting ready... Applying system and registry settings..."
	load_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	load_status_lbl.anchor_left = 0.5
	load_status_lbl.anchor_right = 0.5
	load_status_lbl.anchor_top = 0.82
	load_status_lbl.anchor_bottom = 0.82
	load_status_lbl.offset_left = -250
	load_status_lbl.offset_right = 250
	load_status_lbl.offset_top = -15
	load_status_lbl.offset_bottom = 15
	load_status_lbl.add_theme_font_size_override("font_size", 15)
	load_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.3))
	root.add_child(load_status_lbl)

	var timer = get_tree().create_timer(3.0)
	timer.timeout.connect(func():
		if not is_instance_valid(root): return
		if is_instance_valid(round_spinner): round_spinner.queue_free()
		if is_instance_valid(spinner_label): spinner_label.visible = false
		if is_instance_valid(load_status_lbl): load_status_lbl.queue_free()

		_coc1_4_step = 7
		_update_task_tracker_coc1_4()

		_start_coc1_4_oobe_step8a(root)
	)

# STEP 8: OOBE Account Setup & Privacy Settings
func _start_coc1_4_oobe_step8a(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS Setup — Account Creation")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Who's going to use this PC?"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var sub = Label.new()
	sub.text = "Enter a user account name and password for this device."
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	vbox.add_child(sub)

	vbox.add_child(HSeparator.new())

	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 10)
	vbox.add_child(grid)

	grid.add_child(_create_wizard_label("User name:"))
	var user_input = LineEdit.new()
	user_input.text = _coc1_4_oobe_username
	grid.add_child(user_input)

	grid.add_child(_create_wizard_label("Password:"))
	var pass_input = LineEdit.new()
	pass_input.secret = true
	pass_input.text = _coc1_4_oobe_password
	grid.add_child(pass_input)

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	btn_hb.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_hb)

	var skip_btn = Button.new()
	skip_btn.text = " Skip "
	skip_btn.custom_minimum_size = Vector2(80, 32)
	skip_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(skip_btn)

	var next_btn = Button.new()
	next_btn.text = " Next > "
	next_btn.custom_minimum_size = Vector2(90, 32)
	next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(next_btn)

	var submit_account = func():
		var u_text = user_input.text.strip_edges()
		var p_text = pass_input.text.strip_edges()
		if u_text == "":
			u_text = "Admin"
		if p_text == "":
			p_text = "Password123"

		_coc1_4_oobe_username = u_text
		_coc1_4_oobe_password = p_text
		_start_coc1_4_oobe_step8b(root)

	user_input.text_submitted.connect(func(_t): submit_account.call())
	pass_input.text_submitted.connect(func(_t): submit_account.call())
	next_btn.pressed.connect(submit_account)
	skip_btn.pressed.connect(func():
		_coc1_4_oobe_username = "Admin"
		_coc1_4_oobe_password = "Password123"
		_start_coc1_4_oobe_step8b(root)
	)

func _start_coc1_4_oobe_step8b(root: Control) -> void:
	_create_coc1_4_wizard_window(root, "WaysOS Setup — Privacy Settings")

	var vbox = _get_coc1_4_wizard_vbox()
	if not vbox: return

	var hdr = Label.new()
	hdr.text = "Choose privacy settings for your device"
	hdr.add_theme_font_size_override("font_size", 15)
	hdr.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(hdr)

	var priv_box = VBoxContainer.new()
	priv_box.add_theme_constant_override("separation", 8)
	vbox.add_child(priv_box)

	priv_box.add_child(_create_privacy_check("Location Services", true))
	priv_box.add_child(_create_privacy_check("Diagnostic Data & Error Reporting", true))
	priv_box.add_child(_create_privacy_check("Inking & Typing Recognition", true))
	priv_box.add_child(_create_privacy_check("Tailored Experiences", true))

	var btn_hb = HBoxContainer.new()
	btn_hb.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hb)

	var accept_btn = Button.new()
	accept_btn.text = "       [ Accept ]       "
	accept_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hb.add_child(accept_btn)

	accept_btn.pressed.connect(func():
		if _coc1_4_wizard_window and is_instance_valid(_coc1_4_wizard_window):
			_coc1_4_wizard_window.queue_free()

		_start_coc1_4_post_privacy_reboot_sequence(root)
	)

func _create_privacy_check(text_lbl: String, is_on: bool) -> CheckBox:
	var chk = CheckBox.new()
	chk.text = "  " + text_lbl
	chk.button_pressed = is_on
	chk.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	return chk

# COC 1.4 POST-PRIVACY REBOOT SEQUENCE
# 1) Boot screen with RoundLoadingSpinner for 3 seconds
# 2) Loading screen with RoundLoadingSpinner for 5 seconds
# 3) Welcome Screen with Enter button
# 4) On Enter -> Fade to black + "Hello" in center -> Fade transition to Desktop
# 5) 3 seconds on Desktop -> Quest Completed
func _start_coc1_4_post_privacy_reboot_sequence(root: Control) -> void:
	if not root or not is_instance_valid(root):
		return

	var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect

	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	if not loading_tex:
		loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D

	# 1. Boot Screen with Round Spinner for 3 seconds
	if boot_tex:
		if screen_tex_rect and is_instance_valid(screen_tex_rect):
			screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "Coc1_4_PostRebootSpinner"
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.91
	spinner.anchor_bottom = 0.91
	spinner.offset_left = -30.0
	spinner.offset_right = 30.0
	spinner.offset_top = -30.0
	spinner.offset_bottom = 30.0
	root.add_child(spinner)

	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(root): return

		# 2. Loading Screen with Round Spinner for 5 seconds
		if loading_tex:
			if screen_tex_rect and is_instance_valid(screen_tex_rect):
				screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		get_tree().create_timer(5.0).timeout.connect(func():
			if not is_instance_valid(root): return

			# Remove spinner
			if is_instance_valid(spinner):
				spinner.queue_free()

			# 3. Welcome Screen with user profile and Enter button
			if welcome_tex:
				if screen_tex_rect and is_instance_valid(screen_tex_rect):
					screen_tex_rect.texture = welcome_tex
				_apply_screen_texture_to_main_pc_3d(welcome_tex)

			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

			var welcome_box = VBoxContainer.new()
			welcome_box.name = "Coc1_4_WelcomeBox"
			welcome_box.anchor_left = 0.5
			welcome_box.anchor_top = 0.5
			welcome_box.anchor_right = 0.5
			welcome_box.anchor_bottom = 0.5
			welcome_box.offset_left = -200.0
			welcome_box.offset_top = 35.0
			welcome_box.offset_right = 200.0
			welcome_box.offset_bottom = 150.0
			welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER
			root.add_child(welcome_box)

			var user_lbl = Label.new()
			user_lbl.text = _coc1_4_oobe_username if _coc1_4_oobe_username != "" else "Assembly PC"
			user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			user_lbl.add_theme_font_size_override("font_size", 28)
			user_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
			welcome_box.add_child(user_lbl)

			var enter_btn = Button.new()
			enter_btn.name = "Coc1_4_EnterBtn"
			enter_btn.text = "Enter"
			enter_btn.custom_minimum_size = Vector2(120, 36)
			enter_btn.add_theme_font_size_override("font_size", 16)
			enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			welcome_box.add_child(enter_btn)

			var enter_action_fired = false
			var do_enter_transition = func():
				if enter_action_fired: return
				enter_action_fired = true
				_coc1_4_welcome_enter_cb = Callable()

				if is_instance_valid(welcome_box):
					welcome_box.queue_free()

				# 4. Fade to black + "HELLO" in the center + Fade transition to Desktop
				var fade_overlay = ColorRect.new()
				fade_overlay.name = "Coc1_4_FadeOverlay"
				fade_overlay.anchor_left = 0.0
				fade_overlay.anchor_top = 0.0
				fade_overlay.anchor_right = 1.0
				fade_overlay.anchor_bottom = 1.0
				fade_overlay.color = Color(0, 0, 0, 0.0)
				root.add_child(fade_overlay)

				var hello_lbl = Label.new()
				hello_lbl.name = "Coc1_4_HelloLabel"
				hello_lbl.text = "HELLO"
				hello_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				hello_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				hello_lbl.anchor_left = 0.5
				hello_lbl.anchor_top = 0.5
				hello_lbl.anchor_right = 0.5
				hello_lbl.anchor_bottom = 0.5
				hello_lbl.offset_left = -200.0
				hello_lbl.offset_top = -60.0
				hello_lbl.offset_right = 200.0
				hello_lbl.offset_bottom = 60.0
				hello_lbl.add_theme_font_size_override("font_size", 48)
				hello_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0, 1.0))
				hello_lbl.modulate = Color(1, 1, 1, 0)
				fade_overlay.add_child(hello_lbl)

				var fade_tween = root.create_tween()
				fade_tween.tween_property(fade_overlay, "color:a", 1.0, 0.7).from(0.0)
				fade_tween.tween_property(hello_lbl, "modulate:a", 1.0, 0.8).from(0.0)
				fade_tween.tween_interval(2.0)
				fade_tween.tween_callback(func():
					if main_tex:
						if screen_tex_rect and is_instance_valid(screen_tex_rect):
							screen_tex_rect.texture = main_tex
						_apply_screen_texture_to_main_pc_3d(main_tex)
					_main_pc_has_booted = true
					_setup_pc2_style_desktop_ui(root)
					_coc1_4_step = 8

					# Remove task progress tracker after HELLO transition
					if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
						_task_tracker_panel.visible = false
						_task_tracker_panel.queue_free()
						_task_tracker_panel = null
					var tracker_in_root = root.get_node_or_null("TaskProgressTracker")
					if tracker_in_root and is_instance_valid(tracker_in_root):
						tracker_in_root.visible = false
						tracker_in_root.queue_free()
					var ui_tracker = get_node_or_null("UI/TaskProgressTracker")
					if ui_tracker and is_instance_valid(ui_tracker):
						ui_tracker.visible = false
						ui_tracker.queue_free()

					if is_instance_valid(fade_overlay):
						root.move_child(fade_overlay, -1)
				)
				fade_tween.tween_property(hello_lbl, "modulate:a", 0.0, 0.5)
				fade_tween.tween_property(fade_overlay, "color:a", 0.0, 0.8)
				fade_tween.tween_callback(func():
					if is_instance_valid(fade_overlay):
						fade_overlay.queue_free()

					# 5. Wait 3 seconds on Desktop -> complete quest
					var timer_comp = root.get_tree().create_timer(3.0)
					timer_comp.timeout.connect(func():
						_show_quest_1_4_completion_popup()
					)
				)

			_coc1_4_welcome_enter_cb = do_enter_transition
			enter_btn.pressed.connect(do_enter_transition)
			enter_btn.grab_focus()
		)
	)

# QUEST 1.4 COMPLETION POPUP
func _show_quest_1_4_completion_popup() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window):
		return

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		var tracker = _monitor_overlay.get_node_or_null("PC2MonitorRoot/TaskProgressTracker")
		if tracker: tracker.visible = false
		for btn in _monitor_overlay.find_children("", "Button", true, false):
			if btn.text.contains("Exit Monitor") or btn.name.begins_with("ExitMonitor"):
				btn.visible = false
				btn.queue_free()

	var ui_tracker = get_node_or_null("UI/TaskProgressTracker")
	if ui_tracker: ui_tracker.visible = false

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -240
	_quest_completed_window.offset_right = 240
	_quest_completed_window.offset_top = -150
	_quest_completed_window.offset_bottom = 150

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

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.add_child(_quest_completed_window)
	else:
		add_child(_quest_completed_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_quest_completed_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 1.4 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Install Operating System\nStatus: SUCCESS!\n\nWaysOS 10 Pro (64-bit) has been successfully deployed and configured on Assembly PC."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(180, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	Global.update_quest_progress(14, 100.0)

	finish_btn.pressed.connect(func():
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ------------------------------------------------------------------------------
# COC 1.5 — INSTALL UTILITY SOFTWARE & DRIVERS WIZARD & LOGIC
# ------------------------------------------------------------------------------

func _setup_coc1_5_environment() -> void:
	usb_quest_state = USBQuestState.INSERTED
	ups_main_power_on = true
	Global.is_pc_power_on = true
	_set_pc_power_visuals(true)
	_set_light_indicator_color(Color.GREEN)

func _create_task_tracker_ui_coc1_5(parent: Control = null) -> void:
	var root = parent if parent else get_node_or_null("UI")
	if not root: return

	var old = root.get_node_or_null("TaskProgressTracker")
	if old: old.queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"

	if parent:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -370
		_task_tracker_panel.offset_top = 55
		_task_tracker_panel.offset_right = -15
		_task_tracker_panel.offset_bottom = 270
	else:
		_task_tracker_panel.anchor_left = 1.0
		_task_tracker_panel.anchor_right = 1.0
		_task_tracker_panel.anchor_top = 0.0
		_task_tracker_panel.anchor_bottom = 0.0
		_task_tracker_panel.offset_left = -370
		_task_tracker_panel.offset_top = 80
		_task_tracker_panel.offset_right = -15
		_task_tracker_panel.offset_bottom = 295

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	_task_tracker_panel.add_theme_stylebox_override("panel", style)
	root.add_child(_task_tracker_panel)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	_task_tracker_panel.add_child(vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 1.5"
	header.add_theme_font_size_override("font_size", 13)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(header)

	var steps = [
		"Open Drivers Folder from Storage Media",
		"Install Display / GPU Graphics Driver",
		"Install Network / LAN Adapter Driver",
		"Install WaysOffice Suite (Word / Excel Tools)",
		"Install Archive / Compression Utility",
		"Open Device Manager & Verify Driver Health"
	]

	_task_step_labels.clear()
	for i in range(steps.size()):
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(30, 30)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.name = "StepLabel_%d" % i
		lbl.text = steps[i]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

func _update_task_tracker_coc1_5() -> void:
	if _task_step_labels.size() < 6: return

	if _coc1_5_device_manager_opened and _coc1_5_task2_gpu_installed and _coc1_5_task3_lan_installed:
		_coc1_5_task6_device_manager_verified = true

	var completed_states = [
		_coc1_5_task1_drivers_opened,
		_coc1_5_task2_gpu_installed,
		_coc1_5_task3_lan_installed,
		_coc1_5_task4_office_installed,
		_coc1_5_task5_archive_installed,
		_coc1_5_task6_device_manager_verified
	]

	var steps_text = [
		"Open Drivers Folder from Storage Media",
		"Install Display / GPU Graphics Driver",
		"Install Network / LAN Adapter Driver",
		"Install WaysOffice Suite (Word / Excel Tools)",
		"Install Archive / Compression Utility",
		"Open Device Manager & Verify Driver Health"
	]

	for i in range(6):
		var lbl = _task_step_labels[i]
		if not is_instance_valid(lbl): continue
		var hbox = lbl.get_parent() as HBoxContainer
		var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
		var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
		var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

		var is_done = completed_states[i]
		lbl.text = steps_text[i]
		if icon_lbl: icon_lbl.text = "✓" if is_done else ""
		if ib_style:
			ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9) if is_done else Color(0.2, 0.22, 0.26, 0.9)
			ib_style.border_color = Color(0.3, 0.9, 0.4) if is_done else Color(0.4, 0.45, 0.5)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if is_done else Color(0.85, 0.88, 0.92))

func _launch_coc1_5_monitor_ui() -> void:
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 100
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)

	# Main Screen Wallpaper Background (exact texture & scaling as COC 1.4 Main Screen)
	var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	if main_tex:
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_main_pc_3d(main_tex)
	root.add_child(screen_tex_rect)

	_monitor_overlay.add_child(root)
	add_child(_monitor_overlay)

	_create_task_tracker_ui_coc1_5(root)
	_update_task_tracker_coc1_5()

	# Resolution Status Banner at Top
	var res_banner = Label.new()
	res_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	res_banner.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	res_banner.offset_top = 8
	res_banner.add_theme_font_size_override("font_size", 12)

	var update_res_banner_text = func():
		if _coc1_5_task2_gpu_installed:
			res_banner.text = "🖥️ Resolution: 1920x1080 Native HD | WaysOS Virtual HD Graphics Adapter Active"
			res_banner.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
		else:
			res_banner.text = "⚠️ Resolution: 800x600 Low Display Resolution Mode | Standard VGA Adapter (Driver Missing)"
			res_banner.add_theme_color_override("font_color", Color(1.0, 0.75, 0.2))

	update_res_banner_text.call()
	root.add_child(res_banner)

	# Bottom-Right Logged In User Label (matching COC 1.4 Main Screen)
	var user_status_lbl = Label.new()
	user_status_lbl.text = "Logged in: Assembly PC"
	user_status_lbl.anchor_left = 1.0
	user_status_lbl.anchor_top = 1.0
	user_status_lbl.anchor_right = 1.0
	user_status_lbl.anchor_bottom = 1.0
	user_status_lbl.offset_left = -250.0
	user_status_lbl.offset_top = -65.0
	user_status_lbl.offset_right = -10.0
	user_status_lbl.offset_bottom = -45.0
	user_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_status_lbl.add_theme_font_size_override("font_size", 12)
	user_status_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_status_lbl)

	# Desktop Icons Layout Container — 2 Column Grid Layout (prevents taskbar overlap)
	var desktop_icons_hbox = HBoxContainer.new()
	desktop_icons_hbox.name = "DesktopIconsContainer"
	desktop_icons_hbox.offset_left = 30
	desktop_icons_hbox.offset_top = 60
	desktop_icons_hbox.add_theme_constant_override("separation", 35)
	root.add_child(desktop_icons_hbox)

	var col1_vbox = VBoxContainer.new()
	col1_vbox.add_theme_constant_override("separation", 20)
	desktop_icons_hbox.add_child(col1_vbox)

	var shortcuts_vbox = VBoxContainer.new()
	shortcuts_vbox.name = "OfficeShortcutsVBox"
	shortcuts_vbox.add_theme_constant_override("separation", 20)
	desktop_icons_hbox.add_child(shortcuts_vbox)

	# 1. Driver Folder Icon
	var btn_drivers = _create_pc2_desktop_icon("Drivers Folder", "res://assets/installer_icon.png")
	col1_vbox.add_child(btn_drivers)

	# 2. Software Suite Icon
	var btn_utility = _create_pc2_desktop_icon("Software Suite", "res://assets/server_icon.png")
	col1_vbox.add_child(btn_utility)

	# 3. Device Manager Icon
	var btn_devmgr = _create_pc2_desktop_icon("Device Manager", "res://assets/network_icon.png")
	col1_vbox.add_child(btn_devmgr)

	# 4. Complete Assessment Icon
	var btn_complete = _create_pc2_desktop_icon("Complete Assessment", "res://assets/terminal_icon.png")
	col1_vbox.add_child(btn_complete)

	var update_desktop_shortcuts = func():
		for child in shortcuts_vbox.get_children():
			child.queue_free()
		if _coc1_5_task4_office_installed:
			var word_btn = _create_pc2_desktop_icon("WaysWord", "res://assets/installer_icon.png")
			shortcuts_vbox.add_child(word_btn)

			var excel_btn = _create_pc2_desktop_icon("WaysExcel", "res://assets/installer_icon.png")
			shortcuts_vbox.add_child(excel_btn)

			var ppt_btn = _create_pc2_desktop_icon("WaysPowerPoint", "res://assets/installer_icon.png")
			shortcuts_vbox.add_child(ppt_btn)

	update_desktop_shortcuts.call()

	# Screen Flicker Overlay Layer
	var flicker_overlay = ColorRect.new()
	flicker_overlay.color = Color(0, 0, 0, 1.0)
	flicker_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flicker_overlay.visible = false
	root.add_child(flicker_overlay)

	# Taskbar Panel at Bottom (matching COC 1.4 / PC_2 Taskbar styling)
	var taskbar = PanelContainer.new()
	taskbar.name = "TaskbarPanel"
	taskbar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	taskbar.custom_minimum_size.y = 42
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.08, 0.12, 0.2, 0.95)
	tb_style.border_width_top = 1
	tb_style.border_color = Color(0.25, 0.4, 0.6, 0.8)
	taskbar.add_theme_stylebox_override("panel", tb_style)
	root.add_child(taskbar)

	var tb_margin = MarginContainer.new()
	tb_margin.add_theme_constant_override("margin_left", 8)
	tb_margin.add_theme_constant_override("margin_right", 12)
	taskbar.add_child(tb_margin)

	var tb_hbox = HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 15)
	tb_margin.add_child(tb_hbox)

	var btn_start = Button.new()
	btn_start.text = "  🪟 Start  "
	btn_start.custom_minimum_size = Vector2(90, 30)
	btn_start.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_start.size_flags_vertical = Control.SIZE_SHRINK_CENTER

	var sb_start = StyleBoxFlat.new()
	sb_start.bg_color = Color(0.15, 0.28, 0.5)
	sb_start.corner_radius_top_left = 4
	sb_start.corner_radius_top_right = 4
	sb_start.corner_radius_bottom_left = 4
	sb_start.corner_radius_bottom_right = 4
	btn_start.add_theme_stylebox_override("normal", sb_start)
	tb_hbox.add_child(btn_start)

	var tb_title = Label.new()
	tb_title.text = "WaysOS 10 Workstation — COC 1.5"
	tb_title.add_theme_font_size_override("font_size", 12)
	tb_title.add_theme_color_override("font_color", Color(0.7, 0.8, 0.95))
	tb_hbox.add_child(tb_title)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	# Network Status Icon in System Tray
	var net_status_lbl = Label.new()
	net_status_lbl.add_theme_font_size_override("font_size", 12)

	var update_net_status_tray = func():
		if _coc1_5_task3_lan_installed:
			net_status_lbl.text = " 🌐 Connected (1 Gbps) "
			net_status_lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.5))
		else:
			net_status_lbl.text = " ❌ Network Disconnected "
			net_status_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))

	update_net_status_tray.call()
	tb_hbox.add_child(net_status_lbl)

	# Start Menu Button Connection
	btn_start.pressed.connect(func():
		_toggle_start_menu_popup(root)
	)

	# Desktop Button Connections
	btn_drivers.pressed.connect(func():
		_open_coc1_5_drivers_folder(root, res_banner, update_res_banner_text, net_status_lbl, update_net_status_tray, flicker_overlay)
	)

	btn_utility.pressed.connect(func():
		_open_coc1_5_utility_folder(root, shortcuts_vbox, update_desktop_shortcuts)
	)

	btn_devmgr.pressed.connect(func():
		_open_coc1_5_device_manager(root)
	)

	btn_complete.pressed.connect(func():
		_trigger_coc1_5_assessment_completion()
	)

func _show_coc1_5_alert(title_text: String, msg_text: String, is_error: bool = false) -> void:
	if not _monitor_overlay or not is_instance_valid(_monitor_overlay): return

	var dialog = PanelContainer.new()
	dialog.name = "COC15AlertDialog"
	dialog.anchor_left = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -220
	dialog.offset_right = 220
	dialog.offset_top = -100
	dialog.offset_bottom = 100

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.2, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.9, 0.3, 0.3) if is_error else Color(1.0, 0.7, 0.2)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	style.shadow_size = 10
	dialog.add_theme_stylebox_override("panel", style)
	_monitor_overlay.add_child(dialog)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	dialog.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_lbl = Label.new()
	title_lbl.text = title_text
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4) if is_error else Color(1.0, 0.8, 0.2))
	vbox.add_child(title_lbl)

	vbox.add_child(HSeparator.new())

	var body_lbl = Label.new()
	body_lbl.text = msg_text
	body_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_lbl.add_theme_font_size_override("font_size", 12)
	body_lbl.add_theme_color_override("font_color", Color(0.9, 0.92, 0.95))
	vbox.add_child(body_lbl)

	var ok_btn = Button.new()
	ok_btn.text = " OK "
	ok_btn.custom_minimum_size = Vector2(80, 32)
	ok_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(ok_btn)

	ok_btn.pressed.connect(func():
		dialog.queue_free()
	)

func _open_coc1_5_drivers_folder(root: Control, res_banner: Label, update_res: Callable, net_lbl: Label, update_net: Callable, flicker_overlay: ColorRect) -> void:
	_coc1_5_task1_drivers_opened = true
	_update_task_tracker_coc1_5()

	var existing = root.get_node_or_null("DriversFolderWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "DriversFolderWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -240
	win.offset_right = 240
	win.offset_top = -140
	win.offset_bottom = 140

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.12, 0.2, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.25, 0.5, 0.85)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_hbox = HBoxContainer.new()
	var title = Label.new()
	title.text = "📁 Storage Media — Drivers Folder"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	title_hbox.add_child(title)

	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_hbox.add_child(sp)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 28)
	title_hbox.add_child(close_btn)
	vbox.add_child(title_hbox)

	vbox.add_child(HSeparator.new())

	var files_vbox = VBoxContainer.new()
	files_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(files_vbox)

	var btn_gpu_setup = Button.new()
	btn_gpu_setup.text = " 🖥️ Display Driver Setup.exe (Graphics Installer) "
	btn_gpu_setup.custom_minimum_size = Vector2(360, 36)
	btn_gpu_setup.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	files_vbox.add_child(btn_gpu_setup)

	var btn_lan_setup = Button.new()
	btn_lan_setup.text = " 🌐 Network_LAN_Driver.exe (Ethernet Controller) "
	btn_lan_setup.custom_minimum_size = Vector2(360, 36)
	btn_lan_setup.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	files_vbox.add_child(btn_lan_setup)

	close_btn.pressed.connect(func(): win.queue_free())

	btn_gpu_setup.pressed.connect(func():
		_open_coc1_5_gpu_installer(root, update_res, flicker_overlay)
	)

	btn_lan_setup.pressed.connect(func():
		_open_coc1_5_lan_installer(root, update_net)
	)

func _open_coc1_5_gpu_installer(root: Control, update_res: Callable, flicker_overlay: ColorRect) -> void:
	if _coc1_5_task2_gpu_installed:
		_show_coc1_5_alert("ℹ️ ALREADY INSTALLED", "Display driver is already installed on this workstation.")
		return

	var existing = root.get_node_or_null("GPUInstallerWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "GPUInstallerWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -230
	win.offset_right = 230
	win.offset_top = -120
	win.offset_bottom = 120

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.7, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "Display Driver Setup — WaysOS Virtual HD Graphics"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var status_lbl = Label.new()
	status_lbl.text = "Welcome to Display Driver Setup Wizard.\nClick 'Next' to begin installation."
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(status_lbl)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size = Vector2(300, 24)
	pbar.visible = false
	vbox.add_child(pbar)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hbox)

	var action_btn = Button.new()
	action_btn.text = " Next > "
	action_btn.custom_minimum_size = Vector2(90, 32)
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hbox.add_child(action_btn)

	var step_box = [0]

	action_btn.pressed.connect(func():
		if step_box[0] == 0:
			step_box[0] = 1
			status_lbl.text = "Ready to install WaysOS Virtual HD Graphics Driver.\nClick 'Install' to continue."
			action_btn.text = " Install "
		elif step_box[0] == 1:
			step_box[0] = 2
			status_lbl.text = "Installing display driver files..."
			action_btn.disabled = true
			pbar.visible = true
			pbar.value = 0.0

			var tw = create_tween()
			tw.tween_property(pbar, "value", 100.0, 1.8)
			tw.finished.connect(func():
				_coc1_5_task2_gpu_installed = true
				_update_task_tracker_coc1_5()

				# Trigger 1.2s screen flicker blackout animation (real GPU mode switch)
				flicker_overlay.visible = true
				get_tree().create_timer(1.2).timeout.connect(func():
					flicker_overlay.visible = false
					update_res.call()
					status_lbl.text = "✅ Display Driver Installed Successfully!\nHigh Definition 1080p mode active."
					action_btn.disabled = false
					action_btn.text = " Finish "
					step_box[0] = 3
				)
			)
		elif step_box[0] == 3:
			action_btn.disabled = true
			win.queue_free()
	)

func _open_coc1_5_lan_installer(root: Control, update_net: Callable) -> void:
	if _coc1_5_task3_lan_installed:
		_show_coc1_5_alert("ℹ️ ALREADY INSTALLED", "Network LAN driver is already installed on this workstation.")
		return

	var existing = root.get_node_or_null("LANInstallerWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "LANInstallerWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -230
	win.offset_right = 230
	win.offset_top = -120
	win.offset_bottom = 120

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.7, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "Network LAN Driver Setup — Realtek Gigabit"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var status_lbl = Label.new()
	status_lbl.text = "Welcome to Realtek Gigabit Network Controller Setup.\nClick 'Next' to install network drivers."
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(status_lbl)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size = Vector2(300, 24)
	pbar.visible = false
	vbox.add_child(pbar)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hbox)

	var action_btn = Button.new()
	action_btn.text = " Next > "
	action_btn.custom_minimum_size = Vector2(90, 32)
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hbox.add_child(action_btn)

	var step_box = [0]

	action_btn.pressed.connect(func():
		if step_box[0] == 0:
			step_box[0] = 1
			status_lbl.text = "Installing Realtek Gigabit Ethernet Controller..."
			action_btn.disabled = true
			pbar.visible = true
			pbar.value = 0.0

			var tw = create_tween()
			tw.tween_property(pbar, "value", 100.0, 1.5)
			tw.finished.connect(func():
				_coc1_5_task3_lan_installed = true
				_update_task_tracker_coc1_5()
				update_net.call()
				status_lbl.text = "✅ Network Driver Installed Successfully!\nNetwork connection established."
				action_btn.disabled = false
				action_btn.text = " Finish "
				step_box[0] = 2
			)
		elif step_box[0] == 2:
			action_btn.disabled = true
			win.queue_free()
	)

func _open_coc1_5_utility_folder(root: Control, shortcuts_vbox: Container, update_shortcuts: Callable) -> void:
	var existing = root.get_node_or_null("UtilityFolderWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "UtilityFolderWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -240
	win.offset_right = 240
	win.offset_top = -140
	win.offset_bottom = 140

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.09, 0.12, 0.2, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.25, 0.5, 0.85)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_hbox = HBoxContainer.new()
	var title = Label.new()
	title.text = "📁 Software Suite & Utilities"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	title_hbox.add_child(title)

	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_hbox.add_child(sp)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	title_hbox.add_child(close_btn)
	vbox.add_child(title_hbox)

	vbox.add_child(HSeparator.new())

	var files_vbox = VBoxContainer.new()
	files_vbox.add_theme_constant_override("separation", 8)
	vbox.add_child(files_vbox)

	var btn_office_setup = Button.new()
	btn_office_setup.text = " 📊 WaysOffice_Setup.exe (Office Suite) "
	btn_office_setup.custom_minimum_size = Vector2(360, 36)
	btn_office_setup.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	files_vbox.add_child(btn_office_setup)

	var btn_archive_setup = Button.new()
	btn_archive_setup.text = " 📦 WinArchiver_Setup.exe (Archive Utility) "
	btn_archive_setup.custom_minimum_size = Vector2(360, 36)
	btn_archive_setup.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	files_vbox.add_child(btn_archive_setup)

	close_btn.pressed.connect(func(): win.queue_free())

	btn_office_setup.pressed.connect(func():
		_open_coc1_5_office_installer(root, shortcuts_vbox, update_shortcuts)
	)

	btn_archive_setup.pressed.connect(func():
		_open_coc1_5_archive_installer(root)
	)

func _open_coc1_5_office_installer(root: Control, shortcuts_vbox: Container, update_shortcuts: Callable) -> void:
	if _coc1_5_task4_office_installed:
		_show_coc1_5_alert("ℹ️ ALREADY INSTALLED", "WaysOffice suite is already installed on this workstation.")
		return

	# Error 1 — Driver Prerequisite Check
	if not _coc1_5_task2_gpu_installed or not _coc1_5_task3_lan_installed:
		_show_coc1_5_alert(
			"⚠️ DRIVER PREREQUISITE",
			"Graphics and Network drivers must be installed prior to application suite deployment.",
			true
		)
		return

	var existing = root.get_node_or_null("OfficeInstallerWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "OfficeInstallerWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -240
	win.offset_right = 240
	win.offset_top = -140
	win.offset_bottom = 140

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.7, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "WaysOffice Suite Setup — Custom Component Selection"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var chk_word = CheckBox.new()
	chk_word.text = " Word Processor (WaysWord)"
	chk_word.button_pressed = _coc1_5_office_word
	vbox.add_child(chk_word)

	var chk_excel = CheckBox.new()
	chk_excel.text = " Spreadsheet (WaysExcel)"
	chk_excel.button_pressed = _coc1_5_office_excel
	vbox.add_child(chk_excel)

	var chk_ppt = CheckBox.new()
	chk_ppt.text = " Presentation (WaysPowerPoint)"
	chk_ppt.button_pressed = _coc1_5_office_ppt
	vbox.add_child(chk_ppt)

	chk_word.toggled.connect(func(b): _coc1_5_office_word = b)
	chk_excel.toggled.connect(func(b): _coc1_5_office_excel = b)
	chk_ppt.toggled.connect(func(b): _coc1_5_office_ppt = b)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size = Vector2(300, 22)
	pbar.visible = false
	vbox.add_child(pbar)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hbox)

	var install_btn = Button.new()
	install_btn.text = " Install Now "
	install_btn.custom_minimum_size = Vector2(110, 32)
	install_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hbox.add_child(install_btn)

	install_btn.pressed.connect(func():
		# Error 2 — Missing Office Components
		if not chk_word.button_pressed or not chk_excel.button_pressed or not chk_ppt.button_pressed:
			_show_coc1_5_alert(
				"❌ INCOMPLETE SUITE",
				"Full office package selection is required for compliance.",
				true
			)
			return

		install_btn.disabled = true
		chk_word.disabled = true
		chk_excel.disabled = true
		chk_ppt.disabled = true
		pbar.visible = true
		pbar.value = 0.0

		var tw = create_tween()
		tw.tween_property(pbar, "value", 100.0, 2.0)
		tw.finished.connect(func():
			_coc1_5_task4_office_installed = true
			_update_task_tracker_coc1_5()
			update_shortcuts.call()
			win.queue_free()
		)
	)

func _open_coc1_5_archive_installer(root: Control) -> void:
	if _coc1_5_task5_archive_installed:
		_show_coc1_5_alert("ℹ️ ALREADY INSTALLED", "WinArchiver utility is already installed on this workstation.")
		return

	# Error 1 — Driver Prerequisite Check
	if not _coc1_5_task2_gpu_installed or not _coc1_5_task3_lan_installed:
		_show_coc1_5_alert(
			"⚠️ DRIVER PREREQUISITE",
			"Graphics and Network drivers must be installed prior to application suite deployment.",
			true
		)
		return

	var existing = root.get_node_or_null("ArchiveInstallerWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "ArchiveInstallerWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -230
	win.offset_right = 230
	win.offset_top = -120
	win.offset_bottom = 120

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.7, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "WinArchiver 6.5 Utility Setup"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var status_lbl = Label.new()
	status_lbl.text = "Ready to install WinArchiver compression utility.\nClick 'Install' to begin."
	status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_lbl.add_theme_font_size_override("font_size", 12)
	vbox.add_child(status_lbl)

	var pbar = ProgressBar.new()
	pbar.custom_minimum_size = Vector2(300, 24)
	pbar.visible = false
	vbox.add_child(pbar)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	vbox.add_child(btn_hbox)

	var action_btn = Button.new()
	action_btn.text = " Install "
	action_btn.custom_minimum_size = Vector2(90, 32)
	action_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn_hbox.add_child(action_btn)

	var step_box = [0]

	action_btn.pressed.connect(func():
		if step_box[0] == 0:
			step_box[0] = 1
			status_lbl.text = "Extracting and installing WinArchiver files..."
			action_btn.disabled = true
			pbar.visible = true
			pbar.value = 0.0

			var tw = create_tween()
			tw.tween_property(pbar, "value", 100.0, 1.4)
			tw.finished.connect(func():
				_coc1_5_task5_archive_installed = true
				_update_task_tracker_coc1_5()
				status_lbl.text = "✅ WinArchiver Utility Installed Successfully!"
				action_btn.disabled = false
				action_btn.text = " Done "
				step_box[0] = 2
			)
		elif step_box[0] == 2:
			action_btn.disabled = true
			win.queue_free()
	)

func _open_coc1_5_device_manager(root: Control) -> void:
	_coc1_5_device_manager_opened = true
	_update_task_tracker_coc1_5()

	var existing = root.get_node_or_null("DeviceManagerWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "DeviceManagerWindow"
	win.anchor_left = 0.5
	win.anchor_right = 0.5
	win.anchor_top = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -250
	win.offset_right = 250
	win.offset_top = -170
	win.offset_bottom = 170

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.16, 0.98)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.3, 0.6, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", style)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title_hbox = HBoxContainer.new()
	var title = Label.new()
	title.text = "🛠️ Device Manager — Hardware Health & Drivers"
	title.add_theme_font_size_override("font_size", 13)
	title.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	title_hbox.add_child(title)

	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_hbox.add_child(sp)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	title_hbox.add_child(close_btn)
	vbox.add_child(title_hbox)

	vbox.add_child(HSeparator.new())

	var tree_vbox = VBoxContainer.new()
	tree_vbox.add_theme_constant_override("separation", 6)
	vbox.add_child(tree_vbox)

	# Computer Host Node
	var host_lbl = Label.new()
	host_lbl.text = "💻 WAYS-WORKSTATION-PC"
	host_lbl.add_theme_font_size_override("font_size", 12)
	tree_vbox.add_child(host_lbl)

	var on_adapter_inspected = func():
		if _coc1_5_task2_gpu_installed and _coc1_5_task3_lan_installed:
			_coc1_5_task6_device_manager_verified = true
			_update_task_tracker_coc1_5()

	# Display Adapters
	var disp_btn = Button.new()
	disp_btn.text = " ▶ Display adapters "
	disp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	disp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	disp_btn.add_theme_font_size_override("font_size", 11)
	tree_vbox.add_child(disp_btn)

	var disp_item = Label.new()
	if _coc1_5_task2_gpu_installed:
		disp_item.text = "      └─ 💻 WaysOS Virtual HD Graphics"
		disp_item.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	else:
		disp_item.text = "      └─ ⚠️ Standard VGA Graphics Adapter (Driver Missing)"
		disp_item.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
	disp_item.add_theme_font_size_override("font_size", 11)
	disp_item.visible = false
	tree_vbox.add_child(disp_item)

	disp_btn.pressed.connect(func():
		disp_item.visible = not disp_item.visible
		disp_btn.text = " 🔽 Display adapters " if disp_item.visible else " ▶ Display adapters "
		on_adapter_inspected.call()
	)

	# Network Adapters
	var net_btn = Button.new()
	net_btn.text = " ▶ Network adapters "
	net_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	net_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	net_btn.add_theme_font_size_override("font_size", 11)
	tree_vbox.add_child(net_btn)

	var net_item = Label.new()
	if _coc1_5_task3_lan_installed:
		net_item.text = "      └─ 🌐 Realtek Gigabit Network Controller"
		net_item.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	else:
		net_item.text = "      └─ ⚠️ Ethernet Controller (Driver Missing)"
		net_item.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
	net_item.add_theme_font_size_override("font_size", 11)
	net_item.visible = false
	tree_vbox.add_child(net_item)

	net_btn.pressed.connect(func():
		net_item.visible = not net_item.visible
		net_btn.text = " 🔽 Network adapters " if net_item.visible else " ▶ Network adapters "
		on_adapter_inspected.call()
	)

	# Other Devices
	var other_hdr = Label.new()
	other_hdr.text = "  🔽 Other Devices"
	other_hdr.add_theme_font_size_override("font_size", 11)
	tree_vbox.add_child(other_hdr)

	var other_item = Label.new()
	if _coc1_5_task2_gpu_installed and _coc1_5_task3_lan_installed:
		other_item.text = "      └─ ✅ No uninstalled or unrecognized devices"
		other_item.add_theme_color_override("font_color", Color(0.4, 0.9, 0.5))
	else:
		other_item.text = "      └─ ⚠️ Unknown PCI Device (Drivers Required)"
		other_item.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
	other_item.add_theme_font_size_override("font_size", 11)
	tree_vbox.add_child(other_item)

	close_btn.pressed.connect(func():
		win.queue_free()
		# If Device Manager was inspected with clean status and all 6 tasks are complete, trigger completion banner on close
		if _coc1_5_task1_drivers_opened and _coc1_5_task2_gpu_installed and _coc1_5_task3_lan_installed and _coc1_5_task4_office_installed and _coc1_5_task5_archive_installed and _coc1_5_task6_device_manager_verified:
			_show_coc1_5_quest_completed_window()
	)

func _trigger_coc1_5_assessment_completion() -> void:
	# Error 3 — Skipping Verification (Device Manager Verified Check)
	if not _coc1_5_task6_device_manager_verified:
		_show_coc1_5_alert(
			"⚠️ VERIFICATION REQUIRED",
			"Hardware status must be inspected via Device Manager first.",
			true
		)
		return

	# Error 4 — Premature Assessment Complete
	if not _coc1_5_task1_drivers_opened or not _coc1_5_task2_gpu_installed or not _coc1_5_task3_lan_installed or not _coc1_5_task4_office_installed or not _coc1_5_task5_archive_installed:
		_show_coc1_5_alert(
			"⚠️ INCOMPLETE ASSESSMENT",
			"All required drivers, office tools, utilities, and Device Manager verification must be completed.",
			true
		)
		return

	_show_coc1_5_quest_completed_window()

func _show_coc1_5_quest_completed_window() -> void:
	if _quest_completed_window and is_instance_valid(_quest_completed_window):
		return

	if _monitor_overlay:
		var tracker = _monitor_overlay.get_node_or_null("PC2MonitorRoot/TaskProgressTracker")
		if tracker: tracker.visible = false
	var ui_tracker = get_node_or_null("UI/TaskProgressTracker")
	if ui_tracker: ui_tracker.visible = false
	var crosshair = get_node_or_null("UI/Crosshair")
	if crosshair: crosshair.visible = false

	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -240
	_quest_completed_window.offset_right = 240
	_quest_completed_window.offset_top = -150
	_quest_completed_window.offset_bottom = 150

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

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.add_child(_quest_completed_window)
	else:
		add_child(_quest_completed_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_quest_completed_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 1.5 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Install Utility Software & Drivers\nStatus: SUCCESS!\n\nAll graphics/LAN drivers deployed, full WaysOffice suite & WinArchiver installed, and hardware health verified in Device Manager."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	Global.update_quest_progress(15, 100.0)

	finish_btn.pressed.connect(func():
		if _monitor_overlay:
			_monitor_overlay.queue_free()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ==========================================
# COC 2.1 — Network Cable Assembly & Testing Setup
# ==========================================
var _coc2_1_tasks_status: Array = [false, false, false, false, false, false]
var _coc2_1_task_errors: Array = [false, false, false, false, false, false]
var _is_coc2_1_completed: bool = false

func enter_crimping_mode() -> void:
	if is_coc2_1:
		if _coc2_1_rj45_cooldown > 0.0:
			return
		_coc2_1_rj45_cooldown = 8.0
		_coc2_1_tasks_status[0] = true
		_coc2_1_task_errors[0] = false
		_stop_coc2_1_chair_flashing()
		_update_task_tracker_coc2_1()
	super.enter_crimping_mode()

	if is_coc2_1:
		_update_task_tracker_coc2_1()

func _setup_coc2_1_environment() -> void:
	_is_coc2_1_completed = false
	_coc2_1_rj45_cooldown = 0.0
	_is_near_coc2_1_chair = false
	# Reset progress state (6 tasks)
	_coc2_1_tasks_status = [false, false, false, false, false, false]
	_coc2_1_task_errors = [false, false, false, false, false, false]
	
	var cm = get_node_or_null("CableManager")
	if cm:
		cm.visible = true
		cm.process_mode = PROCESS_MODE_INHERIT

	# Listen for cable type selection signal from parent PC Assembly logic
	if has_signal("cable_type_chosen_in_tutorial"):
		cable_type_chosen_in_tutorial.connect(func():
			if is_coc2_1:
				_coc2_1_tasks_status[1] = true
				_coc2_1_task_errors[1] = false
				_update_task_tracker_coc2_1()
		)

	# Monitor active minigame connections
	get_tree().node_added.connect(_on_node_added_coc2_1)
	var existing_cg = get_node_or_null("CrimpingGame")
	if not existing_cg: existing_cg = find_child("CrimpingGame", true, false)
	if existing_cg:
		_connect_crimping_game_signals_coc2_1(existing_cg)

	# Connect CHAIRS_2 Area3D
	_setup_coc2_1_chair_area()

	# Start flashing CHAIRS_2 in vibrant blue
	_start_coc2_1_chair_flashing()

	# Create Task Progress Tracker UI in dedicated CanvasLayer
	_create_task_tracker_ui_coc2_1()

func _set_coc2_1_chair_material_overlay(node: Node, mat: Material) -> void:
	if not node:
		return
	if node is MeshInstance3D:
		var mesh_inst = node as MeshInstance3D
		mesh_inst.material_overlay = mat
	for child in node.get_children():
		_set_coc2_1_chair_material_overlay(child, mat)

func _start_coc2_1_chair_flashing() -> void:
	if not is_coc2_1:
		return
	var chair = get_node_or_null("CHAIRS_2")
	if not chair:
		chair = find_child("CHAIRS_2", true, false)
	if not chair:
		call_deferred("_start_coc2_1_chair_flashing")
		return

	_stop_coc2_1_chair_flashing()

	_coc2_1_chair_material = StandardMaterial3D.new()
	_coc2_1_chair_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc2_1_chair_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc2_1_chair_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc2_1_chair_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc2_1_chair_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc2_1_chair_material_overlay(chair, _coc2_1_chair_material)

	var chair_light = OmniLight3D.new()
	chair_light.name = "Coc2_1_ChairLight"
	chair_light.light_color = Color(0.15, 0.55, 1.0)
	chair_light.light_energy = 0.1
	chair_light.omni_range = 2.5
	chair_light.position = Vector3(0, 0.4, 0)
	chair.add_child(chair_light)

	_coc2_1_chair_flashing_tween = create_tween().set_loops()
	_coc2_1_chair_flashing_tween.tween_property(_coc2_1_chair_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_1_chair_flashing_tween.parallel().tween_property(chair_light, "light_energy", 0.55, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc2_1_chair_flashing_tween.tween_property(_coc2_1_chair_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_1_chair_flashing_tween.parallel().tween_property(chair_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc2_1_chair_flashing() -> void:
	if _coc2_1_chair_flashing_tween and _coc2_1_chair_flashing_tween.is_valid():
		_coc2_1_chair_flashing_tween.kill()
		_coc2_1_chair_flashing_tween = null
	var chair = get_node_or_null("CHAIRS_2")
	if not chair:
		chair = find_child("CHAIRS_2", true, false)
	if chair:
		var light = chair.get_node_or_null("Coc2_1_ChairLight")
		if light:
			light.queue_free()
		_set_coc2_1_chair_material_overlay(chair, null)
	_coc2_1_chair_material = null

func _setup_coc2_1_chair_area() -> void:
	var chair = get_node_or_null("CHAIRS_2")
	if not chair: chair = find_child("CHAIRS_2", true, false)
	if not chair: return

	var area = chair.get_node_or_null("Area3D")
	if not area: area = chair.find_child("Area3D", true, false)
	if not area: return

	var col = area.get_node_or_null("CollisionShape3D")
	if col:
		col.disabled = false
	area.monitoring = true
	area.monitorable = true
	area.collision_mask = 1 | 2

	if not area.body_entered.is_connected(_on_coc2_1_chair_body_entered):
		area.body_entered.connect(_on_coc2_1_chair_body_entered)
	if not area.body_exited.is_connected(_on_coc2_1_chair_body_exited):
		area.body_exited.connect(_on_coc2_1_chair_body_exited)

	if player_body and area.overlaps_body(player_body):
		_on_coc2_1_chair_body_entered(player_body)

func _on_coc2_1_chair_body_entered(body: Node) -> void:
	if not is_coc2_1: return
	if body == player_body or (body and body.name == "PlayerBody") or (body and body.is_in_group("player")):
		_is_near_coc2_1_chair = true
		if not is_crimping_mode and _coc2_1_rj45_cooldown <= 0.0:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "Press [E] to Sit Down and Crimp RJ45 Cable"
				status_label.modulate = Color(1.0, 1.0, 1.0)
				var sp = get_node_or_null("UI/StatusPanel")
				if sp: sp.show()

func _on_coc2_1_chair_body_exited(body: Node) -> void:
	if not is_coc2_1: return
	if body == player_body or (body and body.name == "PlayerBody") or (body and body.is_in_group("player")):
		_is_near_coc2_1_chair = false
		if not is_crimping_mode:
			var status_panel = get_node_or_null("UI/StatusPanel")
			if status_panel:
				status_panel.hide()

func _on_node_added_coc2_1(node: Node) -> void:
	if not is_coc2_1: return
	if node.name == "CrimpingGame" or node.get_script() == load("res://minigames/rj45_crimper/crimping_game.gd"):
		_connect_crimping_game_signals_coc2_1(node)

func _connect_crimping_game_signals_coc2_1(cg: Node) -> void:
	if cg.has_signal("phase_changed"):
		cg.phase_changed.connect(func(new_phase: String):
			if not is_coc2_1: return
			if new_phase == "B":
				# Phase A crimped successfully -> Mark Task 3 (Align End A) completed
				_coc2_1_tasks_status[2] = true
				_coc2_1_task_errors[2] = false
				_update_task_tracker_coc2_1()
		)
	
	if cg.has_signal("cable_ready_for_test"):
		cg.cable_ready_for_test.connect(func():
			if not is_coc2_1: return
			# Both ends A and B crimped successfully -> Mark Task 4 (Align End B) completed
			_coc2_1_tasks_status[3] = true
			_coc2_1_task_errors[3] = false
			_update_task_tracker_coc2_1()
		)

	if cg.has_signal("tester_plugs_inserted"):
		cg.tester_plugs_inserted.connect(func():
			if not is_coc2_1: return
			# Plugs inserted into tester -> Mark Task 5 (Insert into LAN Tester) completed
			_coc2_1_tasks_status[4] = true
			_coc2_1_task_errors[4] = false
			_update_task_tracker_coc2_1()
		)

	if cg.has_signal("crimping_completed"):
		cg.crimping_completed.connect(func(success: bool):
			if not is_coc2_1: return
			if success:
				# Mark Task 6 (Power ON Tester & Continuity) completed
				_coc2_1_tasks_status[5] = true
				_coc2_1_task_errors[5] = false
				
				# Show completion modal immediately (hides and destroys task progress)
				_show_coc2_1_quest_completed_modal()
			else:
				# Show alert and set warning state
				_coc2_1_task_errors[5] = true
				_coc2_1_tasks_status[5] = false
				_update_task_tracker_coc2_1()

				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "⚠️ TEST FAILED: Pin mismatch detected. Resetting cable..."
					status_label.modulate = Color(1.0, 0.3, 0.3)

				# Wait 1.5s delay before resetting cable & tasks 3-6 (indices 2 to 5)
				get_tree().create_timer(1.5).timeout.connect(func():
					if not is_coc2_1: return
					# Reset Tasks 3, 4, 5, 6 back to unchecked [ ]
					for t_idx in range(2, 6):
						_coc2_1_tasks_status[t_idx] = false
						_coc2_1_task_errors[t_idx] = false
					_update_task_tracker_coc2_1()

					# Reset crimping game back to End A wire sorting
					if cg and is_instance_valid(cg) and cg.has_method("_transition_to_end_b"):
						if cg.get("current_end_phase") != null:
							cg.current_end_phase = "A"
							if cg.has_method("_update_phase_title"):
								cg._update_phase_title()
				)
		)

func _create_task_tracker_ui_coc2_1() -> void:
	if _is_coc2_1_completed:
		return
	var tracker_layer = get_node_or_null("COC2_1_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC2_1_TaskTrackerLayer"
		tracker_layer.layer = 25
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 5)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 2.1"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var steps_text = [
		"Go to Crimping chair",
		"Select Cable Type Standard",
		"Align Color Code (End A: Pin 1 to 8)",
		"Align Color Code (End B: Pin 1 to 8)",
		"Insert Both Ends into LAN Tester",
		"Power ON Tester & Verify LED Continuity"
	]

	_task_step_labels.clear()
	for i in range(steps_text.size()):
		var t = steps_text[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 8)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(24, 24)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 13)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.name = "Task%d" % (i + 1)
		lbl.text = t
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

	_update_task_tracker_coc2_1()

func _update_task_tracker_coc2_1() -> void:
	if _is_coc2_1_completed:
		var tl = get_node_or_null("COC2_1_TaskTrackerLayer")
		if tl:
			tl.hide()
			tl.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.hide()
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		return
	var tracker_layer = get_node_or_null("COC2_1_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc2_1()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Go to Crimping chair",
		"Select Cable Type Standard",
		"Align Color Code (End A: Pin 1 to 8)",
		"Align Color Code (End B: Pin 1 to 8)",
		"Insert Both Ends into LAN Tester",
		"Power ON Tester & Verify LED Continuity"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc2_1_tasks_status[i] if i < _coc2_1_tasks_status.size() else false
			var is_err = _coc2_1_task_errors[i] if i < _coc2_1_task_errors.size() else false
			lbl.text = task_names[i]
			
			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			elif is_err:
				if icon_lbl: icon_lbl.text = "!"
				if ib_style:
					ib_style.bg_color = Color(0.3, 0.15, 0.15, 0.9)
					ib_style.border_color = Color(0.9, 0.3, 0.3)
				lbl.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _show_coc2_1_quest_completed_modal() -> void:
	if _is_coc2_1_completed:
		return
	_is_coc2_1_completed = true
	Global.update_quest_progress(21, 100.0)

	# Clean up crimping minigame completely
	if active_crimping_game and is_instance_valid(active_crimping_game):
		active_crimping_game.queue_free()
		active_crimping_game = null
	var cg = get_node_or_null("CrimpingGame")
	if not cg: cg = find_child("CrimpingGame", true, false)
	if cg and is_instance_valid(cg):
		cg.queue_free()

	# If in crimping mode, reset player and camera to standing position without re-enabling movement/camera controls
	if is_crimping_mode:
		is_crimping_mode = false
		if player_body and original_player_transform:
			player_body.global_position = original_player_transform.origin
			player_body.global_transform.basis = original_player_transform.basis
		if player_camera and original_camera_transform:
			player_camera.transform = original_camera_transform

	# Hide entire 3D UI layer (StatusPanel, PauseButton, Crosshair, etc.) so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Remove Task Tracker layer and panel completely
	var tracker_layer = get_node_or_null("COC2_1_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Disable background buttons so only completion modal button is interactable
	var stand_up = find_child("StandUpButton", true, false)
	if stand_up:
		stand_up.visible = false
		if stand_up is BaseButton:
			stand_up.disabled = true

	var test_btn = find_child("CableTestButton", true, false)
	if test_btn:
		test_btn.visible = false
		if test_btn is BaseButton:
			test_btn.disabled = true

	var test_fin_btn = find_child("TestFinishedButton", true, false)
	if test_fin_btn:
		test_fin_btn.visible = false
		if test_fin_btn is BaseButton:
			test_fin_btn.disabled = true

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC2_1_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC2_1_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 1.5 layout exactly
	_quest_completed_window = PanelContainer.new()
	_quest_completed_window.name = "QuestCompletedWindow"
	_quest_completed_window.custom_minimum_size = Vector2(480, 300)
	_quest_completed_window.anchors_preset = Control.PRESET_CENTER
	_quest_completed_window.anchor_left = 0.5
	_quest_completed_window.anchor_top = 0.5
	_quest_completed_window.anchor_right = 0.5
	_quest_completed_window.anchor_bottom = 0.5
	_quest_completed_window.offset_left = -240.0
	_quest_completed_window.offset_top = -150.0
	_quest_completed_window.offset_right = 240.0
	_quest_completed_window.offset_bottom = 150.0
	_quest_completed_window.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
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
	modal_layer.add_child(_quest_completed_window)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_quest_completed_window.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 2.1 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Network Cable Assembly & Testing\nStatus: SUCCESS!\n\nRJ45 cable standard selected, pinouts aligned on both ends, and full LED continuity verified on LAN Tester."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

func _on_crimping_completed(success: bool) -> void:
	if is_coc2_1:
		if success:
			_coc2_1_tasks_status[5] = true
			_coc2_1_task_errors[5] = false
			_update_task_tracker_coc2_1()
			_show_coc2_1_quest_completed_modal()
		return
	super._on_crimping_completed(success)

# ==========================================
# COC 2.2 — Configure Router / Wireless Access Point GUI Setup & Logic
# ==========================================
var _is_coc2_2_completed: bool = false
var _coc2_2_tasks_status: Array = [false, false, false, false, false, false]
var _coc2_2_router_ip: String = "192.168.0.1"
var _coc2_2_ssid: String = "Ways_Assessment_AP"
var _coc2_2_wpa_key: String = "Admin@12345"
var _coc2_2_dhcp_enabled: bool = true
var _coc2_2_dhcp_start: String = "192.168.0.100"
var _coc2_2_dhcp_end: String = "192.168.0.150"

# Actual player-configured states (starts unconfigured/default)
var _coc2_2_curr_ssid: String = "WaysLink_Default_AP"
var _coc2_2_curr_wpa_key: String = "12345678"
var _coc2_2_curr_dhcp_enabled: bool = false
var _coc2_2_curr_dhcp_start: String = "192.168.0.2"
var _coc2_2_curr_dhcp_end: String = "192.168.0.50"
var _coc2_2_wlan_configured: bool = false
var _coc2_2_lan_configured: bool = false
var _coc2_2_logged_in: bool = false

func _interact_rj45_socket(target_type: String) -> void:
	if not is_coc2_2: return
	var cm = get_node_or_null("CableManager")
	Global.play_click()
	
	if target_type == "router":
		rj45_main_router_plugged = true
		var r_sock = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
		if not r_sock: r_sock = get_node_or_null("Router/RJ45 SOCKET ROUTER")
		if r_sock: r_sock.visible = true; for c in r_sock.get_children(): c.visible = true
		var r_cable = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
		if not r_cable: r_cable = get_node_or_null("Router/RJ45_TO_PC_Main")
		if r_cable: r_cable.visible = true; for c in r_cable.get_children(): c.visible = true

		if cm:
			if cm.current_state == 1:
				cm.transition_to_state(2)
			elif cm.current_state == 3:
				cm.transition_to_state(4)
	elif target_type == "pc":
		rj45_main_pc_plugged = true
		var pc_sock = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
		if not pc_sock: pc_sock = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if pc_sock: pc_sock.visible = true; for c in pc_sock.get_children(): c.visible = true

		if cm:
			if cm.current_state == 1:
				cm.transition_to_state(3)
			elif cm.current_state == 2:
				cm.transition_to_state(4)

	# In COC 2.2, when plugging cable to PC or router, link is established and completed!
	rj45_main_router_plugged = true
	rj45_main_pc_plugged = true
	Global.pc_ethernet_connected = true
	Global.is_network_wired = true
	if cm and cm.has_method("transition_to_state"):
		cm.transition_to_state(4)

	_coc2_2_tasks_status[0] = true
	_update_task_tracker_coc2_2()
	_set_ethernet_visuals_visible()

	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var mesh_node = server_cables.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
		if mesh_node: mesh_node.visible = true

	var r_sock_all = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
	if not r_sock_all: r_sock_all = get_node_or_null("Router/RJ45 SOCKET ROUTER")
	if r_sock_all: r_sock_all.visible = true; for c in r_sock_all.get_children(): c.visible = true
	var pc_sock_all = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not pc_sock_all: pc_sock_all = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
	if pc_sock_all: pc_sock_all.visible = true; for c in pc_sock_all.get_children(): c.visible = true

	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "RJ45 LAN Cable fully connected between Router and PC!"
		status_label.modulate = Color(0.3, 1.0, 0.5)

func _setup_coc2_2_environment() -> void:
	_is_coc2_2_completed = false
	_coc2_2_tasks_status = [false, false, false, false, false, false]
	_coc2_2_wlan_configured = false
	_coc2_2_lan_configured = false
	_coc2_2_logged_in = false
	ups_main_power_on = false
	Global.is_pc_power_on = false
	_main_pc_has_booted = false

	# 1. Player starts with completed RJ45 cable already built and held
	Global.is_rj45_crimped = true
	Global.rj45_cable_built = true
	Global.pc_ethernet_connected = false
	Global.is_network_wired = false
	var cm = get_node_or_null("CableManager")
	if cm:
		cm.visible = true
		cm.process_mode = PROCESS_MODE_INHERIT
		cm.transition_to_state(1) # CableState.CABLE_HELD

	# Initially hide the full cable mesh
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var mesh_node = server_cables.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
		if mesh_node: mesh_node.visible = false

	# Create Task Tracker UI on layer 95
	_create_task_tracker_ui_coc2_2()

	# Monitor RJ45 connections and power states
	var check_conn_timer = Timer.new()
	check_conn_timer.wait_time = 0.2
	check_conn_timer.autostart = true
	add_child(check_conn_timer)
	check_conn_timer.timeout.connect(func():
		if not is_coc2_2 or not is_instance_valid(check_conn_timer) or _is_coc2_2_completed: return
		if Global.pc_ethernet_connected or (cm and cm.current_state == 4) or (rj45_main_router_plugged and rj45_main_pc_plugged):
			if not _coc2_2_tasks_status[0]:
				_coc2_2_tasks_status[0] = true
				_update_task_tracker_coc2_2()
				_set_ethernet_visuals_visible()
				var set_n = get_node_or_null("Set")
				if not set_n: set_n = self
				var sc = set_n.get_node_or_null("ServerCables")
				if sc:
					var mn = sc.get_node_or_null("RJ45_TO_PC_Main_Cable_Mesh")
					if mn: mn.visible = true
		if (ups_main_power_on and Global.is_pc_power_on) or (_monitor_overlay and is_instance_valid(_monitor_overlay)):
			if not _coc2_2_tasks_status[1]:
				_coc2_2_tasks_status[1] = true
				_update_task_tracker_coc2_2()
	)

func _create_task_tracker_ui_coc2_2() -> void:
	if _is_coc2_2_completed:
		return
	var tracker_layer = get_node_or_null("COC2_2_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC2_2_TaskTrackerLayer"
		tracker_layer.layer = 95
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 5)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 2.2"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var steps_text = [
		"Connect RJ45 Cable to Router & PC Socket",
		"Turn ON UPS & Main PC Power",
		"Open WaysBrowser & Enter 192.168.0.1",
		"Login with Admin Credentials (admin / admin)",
		"Configure Wireless SSID & Security Key",
		"Verify IP Configuration in CMD (ipconfig)"
	]

	_task_step_labels.clear()
	for i in range(steps_text.size()):
		var t = steps_text[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 8)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(24, 24)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 1.0, 0.5))
		icon_lbl.add_theme_font_size_override("font_size", 13)
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var lbl = Label.new()
		lbl.name = "Task%d" % (i + 1)
		lbl.text = t
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 10)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(lbl)

	_update_task_tracker_coc2_2()

func _update_task_tracker_coc2_2() -> void:
	if _is_coc2_2_completed:
		var tl = get_node_or_null("COC2_2_TaskTrackerLayer")
		if tl:
			tl.hide()
			tl.queue_free()
		if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
			_task_tracker_panel.hide()
			_task_tracker_panel.queue_free()
			_task_tracker_panel = null
		return
	var tracker_layer = get_node_or_null("COC2_2_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc2_2()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Connect RJ45 Cable to Router & PC Socket",
		"Turn ON UPS & Main PC Power",
		"Open WaysBrowser & Enter 192.168.0.1",
		"Login with Admin Credentials (admin / admin)",
		"Configure Wireless SSID & Security Key",
		"Verify IP Configuration in CMD (ipconfig)"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc2_2_tasks_status[i] if i < _coc2_2_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _launch_coc2_2_monitor_ui() -> void:
	# Mark Task 2 complete on accessing monitor
	_coc2_2_tasks_status[1] = true
	_update_task_tracker_coc2_2()

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 90
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)

	add_child(_monitor_overlay)

	_update_task_tracker_position()

	# Execute standard 4-stage monitor boot sequence (BOOT -> LOADING -> WELCOME -> MAIN)
	_start_coc2_2_screen_sequence(root)

func _start_coc2_2_screen_sequence(root: Control) -> void:
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	# Exit Monitor Button
	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorBtn"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.pressed.connect(func():
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_update_task_tracker_position()
	)
	root.add_child(exit_btn)

	if _main_pc_has_booted:
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_main_pc_3d(main_tex)
		_setup_coc2_2_desktop(root)
		return

	# Step 1: BOOT SCREEN (3 seconds) with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "Coc2_2_LoadingSpinner"
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.91
	spinner.anchor_bottom = 0.91
	spinner.offset_left = -30.0
	spinner.offset_right = 30.0
	spinner.offset_top = -30.0
	spinner.offset_bottom = 30.0
	root.add_child(spinner)

	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(root): return
		# Step 2: LOADING SCREEN (2.5 seconds) with RoundLoadingSpinner
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex: loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		get_tree().create_timer(2.5).timeout.connect(func():
			if not is_instance_valid(root): return
			if is_instance_valid(spinner):
				spinner.queue_free()

			# Step 3: WELCOME SCREEN
			var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
			if welcome_tex:
				screen_tex_rect.texture = welcome_tex
				_apply_screen_texture_to_main_pc_3d(welcome_tex)

			var welcome_box = VBoxContainer.new()
			welcome_box.anchor_left = 0.5
			welcome_box.anchor_top = 0.5
			welcome_box.anchor_right = 0.5
			welcome_box.anchor_bottom = 0.5
			welcome_box.offset_left = -150.0
			welcome_box.offset_top = 40.0
			welcome_box.offset_right = 150.0
			welcome_box.offset_bottom = 140.0
			welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER

			var user_lbl = Label.new()
			user_lbl.text = "Assembly PC"
			user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			user_lbl.add_theme_font_size_override("font_size", 24)
			welcome_box.add_child(user_lbl)

			var enter_btn = Button.new()
			enter_btn.text = "Enter Desktop"
			enter_btn.custom_minimum_size = Vector2(140, 36)
			enter_btn.pressed.connect(func():
				welcome_box.queue_free()
				_main_pc_has_booted = true
				var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
				if main_tex:
					screen_tex_rect.texture = main_tex
					_apply_screen_texture_to_main_pc_3d(main_tex)
				_setup_coc2_2_desktop(root)
			)
			welcome_box.add_child(enter_btn)
			root.add_child(welcome_box)
		)
	)

func _setup_coc2_2_desktop(root: Control) -> void:
	# Desktop Icons container
	var icons_container = HBoxContainer.new()
	icons_container.name = "COC2_2_DesktopIcons"
	icons_container.offset_left = 40
	icons_container.offset_top = 70
	icons_container.add_theme_constant_override("separation", 30)
	root.add_child(icons_container)

	# 1. WaysBrowser Icon
	var btn_browser = _create_pc2_desktop_icon("WaysBrowser", "res://assets/server_icon.png")
	btn_browser.pressed.connect(func():
		Global.play_click()
		_open_waysbrowser_gui(root)
	)
	icons_container.add_child(btn_browser)

	# 2. Command Prompt Icon
	var btn_cmd = _create_pc2_desktop_icon("Command Prompt", "res://assets/terminal_icon.png")
	btn_cmd.pressed.connect(func():
		Global.play_click()
		_open_coc2_2_cmd(root)
	)
	icons_container.add_child(btn_cmd)

func _open_waysbrowser_gui(root: Control) -> void:
	var existing = root.get_node_or_null("WaysBrowserWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "WaysBrowserWindow"
	win.custom_minimum_size = Vector2(760, 480)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -380
	win.offset_top = -240
	win.offset_right = 380
	win.offset_bottom = 240
	win.grow_horizontal = Control.GROW_DIRECTION_BOTH
	win.grow_vertical = Control.GROW_DIRECTION_BOTH

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.10, 0.12, 0.18, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.2, 0.5, 0.85, 0.9)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# --- Title & Window Control Bar ---
	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 36
	title_bar.add_theme_constant_override("separation", 6)
	
	var tb_sb = StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.06, 0.08, 0.12, 1.0)
	tb_sb.corner_radius_top_left = 6
	tb_sb.corner_radius_top_right = 6
	
	var tb_panel = PanelContainer.new()
	tb_panel.add_theme_stylebox_override("panel", tb_sb)
	tb_panel.add_child(title_bar)
	vbox.add_child(tb_panel)

	var b_title = Label.new()
	b_title.text = " 🌐 WaysBrowser v4.2 "
	b_title.add_theme_font_size_override("font_size", 13)
	b_title.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	b_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(b_title)

	var is_maximized: bool = false
	var is_minimized: bool = false

	# Window Controls: Minimize, Maximize, Close
	var min_btn = Button.new()
	min_btn.text = " − "
	min_btn.custom_minimum_size = Vector2(28, 24)
	
	var max_btn = Button.new()
	max_btn.text = " □ "
	max_btn.custom_minimum_size = Vector2(28, 24)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(func(): win.queue_free())

	min_btn.pressed.connect(func():
		is_minimized = not is_minimized
		if is_minimized:
			win.custom_minimum_size = Vector2(300, 40)
			win.offset_left = -150
			win.offset_top = 200
			win.offset_right = 150
			win.offset_bottom = 240
		else:
			win.custom_minimum_size = Vector2(760, 480)
			win.offset_left = -380
			win.offset_top = -240
			win.offset_right = 380
			win.offset_bottom = 240
	)

	max_btn.pressed.connect(func():
		is_maximized = not is_maximized
		if is_maximized:
			win.anchor_left = 0.0
			win.anchor_top = 0.0
			win.anchor_right = 1.0
			win.anchor_bottom = 1.0
			win.offset_left = 20
			win.offset_top = 40
			win.offset_right = -20
			win.offset_bottom = -20
		else:
			win.anchor_left = 0.5
			win.anchor_top = 0.5
			win.anchor_right = 0.5
			win.anchor_bottom = 0.5
			win.custom_minimum_size = Vector2(760, 480)
			win.offset_left = -380
			win.offset_top = -240
			win.offset_right = 380
			win.offset_bottom = 240
	)

	title_bar.add_child(min_btn)
	title_bar.add_child(max_btn)
	title_bar.add_child(close_btn)

	# --- Navigation / URL Bar ---
	var nav_bar = HBoxContainer.new()
	nav_bar.custom_minimum_size.y = 38
	nav_bar.add_theme_constant_override("separation", 8)
	vbox.add_child(nav_bar)

	var url_input = LineEdit.new()
	url_input.name = "URLInput"
	url_input.placeholder_text = "Enter router IP address (e.g. 192.168.0.1)"
	url_input.text = ""
	url_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	url_input.custom_minimum_size.y = 30
	nav_bar.add_child(url_input)

	var go_btn = Button.new()
	go_btn.text = " Go / Enter "
	go_btn.custom_minimum_size = Vector2(90, 30)
	nav_bar.add_child(go_btn)

	vbox.add_child(HSeparator.new())

	# Content View Container
	var content_panel = PanelContainer.new()
	content_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(content_panel)

	_render_waysbrowser_page(url_input.text, content_panel)

	go_btn.pressed.connect(func(): _render_waysbrowser_page(url_input.text, content_panel))
	url_input.text_submitted.connect(func(text): _render_waysbrowser_page(text, content_panel))

func _render_waysbrowser_page(url: String, content_panel: PanelContainer) -> void:
	for c in content_panel.get_children(): c.queue_free()

	var clean_url = url.strip_edges()
	if clean_url == "":
		# --- New Tab / Home Page ---
		var home_vbox = VBoxContainer.new()
		home_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		home_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		home_vbox.add_theme_constant_override("separation", 16)

		var logo_label = Label.new()
		logo_label.text = "🌐 WaysBrowser"
		logo_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		logo_label.add_theme_font_size_override("font_size", 28)
		logo_label.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
		home_vbox.add_child(logo_label)

		var search_sub = Label.new()
		search_sub.text = "Search or enter web address"
		search_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		search_sub.add_theme_font_size_override("font_size", 14)
		search_sub.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
		home_vbox.add_child(search_sub)

		content_panel.add_child(home_vbox)
		return

	if clean_url != "192.168.0.1":
		# Display Connection Error
		var err_vbox = VBoxContainer.new()
		err_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		err_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		
		var err_title = Label.new()
		err_title.text = "This site can’t be reached"
		err_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_title.add_theme_font_size_override("font_size", 22)
		err_title.add_theme_color_override("font_color", Color(0.95, 0.35, 0.35))
		err_vbox.add_child(err_title)

		var err_sub = Label.new()
		err_sub.text = "ERR_CONNECTION_TIMED_OUT\n\nCheck your router IP address and ensure ethernet connection is active."
		err_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_sub.add_theme_font_size_override("font_size", 13)
		err_sub.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
		err_vbox.add_child(err_sub)

		content_panel.add_child(err_vbox)
		return

	# Valid IP 192.168.0.1 -> Mark Task 3 completed!
	_coc2_2_tasks_status[2] = true
	_update_task_tracker_coc2_2()

	if not _coc2_2_logged_in:
		# --- Step 2: Router Admin Authentication Portal ---
		var login_vbox = VBoxContainer.new()
		login_vbox.custom_minimum_size = Vector2(360, 260)
		login_vbox.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		login_vbox.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		login_vbox.add_theme_constant_override("separation", 12)

		var r_title = Label.new()
		r_title.text = "WaysLink Wireless-N Gigabit Router"
		r_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r_title.add_theme_font_size_override("font_size", 18)
		r_title.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
		login_vbox.add_child(r_title)

		var r_sub = Label.new()
		r_sub.text = "Web Management Portal Authentication"
		r_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		r_sub.add_theme_font_size_override("font_size", 12)
		r_sub.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
		login_vbox.add_child(r_sub)

		login_vbox.add_child(HSeparator.new())

		var user_input = LineEdit.new()
		user_input.placeholder_text = "Username (admin)"
		login_vbox.add_child(user_input)

		var pass_input = LineEdit.new()
		pass_input.placeholder_text = "Password (admin)"
		pass_input.secret = true
		login_vbox.add_child(pass_input)

		var err_msg = Label.new()
		err_msg.text = ""
		err_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		err_msg.add_theme_font_size_override("font_size", 11)
		err_msg.add_theme_color_override("font_color", Color(1.0, 0.3, 0.3))
		login_vbox.add_child(err_msg)

		var login_btn = Button.new()
		login_btn.text = " Login "
		login_btn.custom_minimum_size.y = 36
		login_btn.pressed.connect(func():
			if user_input.text.strip_edges() == "admin" and pass_input.text.strip_edges() == "admin":
				_coc2_2_logged_in = true
				_coc2_2_tasks_status[3] = true
				_update_task_tracker_coc2_2()
				_render_waysbrowser_page("192.168.0.1", content_panel)
			else:
				err_msg.text = "Invalid credentials. Default: admin / admin"
		)
		login_vbox.add_child(login_btn)
		content_panel.add_child(login_vbox)
	else:
		# --- Logged In: Router Management GUI Tabs ---
		var gui_hbox = HBoxContainer.new()
		gui_hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content_panel.add_child(gui_hbox)

		# Left Nav Sidebar
		var nav_vbox = VBoxContainer.new()
		nav_vbox.custom_minimum_size.x = 180
		var nav_sb = StyleBoxFlat.new()
		nav_sb.bg_color = Color(0.06, 0.08, 0.14, 1.0)
		nav_vbox.add_theme_constant_override("separation", 6)
		gui_hbox.add_child(nav_vbox)

		var sys_lbl = Label.new()
		sys_lbl.text = "  WaysLink OS"
		sys_lbl.add_theme_font_size_override("font_size", 14)
		sys_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
		nav_vbox.add_child(sys_lbl)
		nav_vbox.add_child(HSeparator.new())

		var btn_wlan = Button.new()
		btn_wlan.text = " Wireless Settings "
		nav_vbox.add_child(btn_wlan)

		var btn_lan = Button.new()
		btn_lan.text = " LAN / DHCP Setup "
		nav_vbox.add_child(btn_lan)

		var body_panel = PanelContainer.new()
		body_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		gui_hbox.add_child(body_panel)

		var show_wlan_page = func():
			for c in body_panel.get_children(): c.queue_free()
			var w_vbox = VBoxContainer.new()
			w_vbox.add_theme_constant_override("separation", 10)
			body_panel.add_child(w_vbox)

			var h_title = Label.new()
			h_title.text = "Wireless → Basic Wireless Settings"
			h_title.add_theme_font_size_override("font_size", 16)
			h_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			w_vbox.add_child(h_title)
			w_vbox.add_child(HSeparator.new())

			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 16)
			grid.add_theme_constant_override("v_separation", 10)
			w_vbox.add_child(grid)

			# SSID
			var l1 = Label.new()
			l1.text = "Wireless Network Name (SSID):"
			grid.add_child(l1)
			var in_ssid = LineEdit.new()
			in_ssid.text = _coc2_2_curr_ssid
			in_ssid.custom_minimum_size.x = 260
			grid.add_child(in_ssid)

			# Security Mode
			var l2 = Label.new()
			l2.text = "Wireless Security Mode:"
			grid.add_child(l2)
			var sec_opt = OptionButton.new()
			sec_opt.add_item("WPA2-PSK (AES)")
			sec_opt.add_item("WPA3-Personal")
			sec_opt.add_item("Open / None")
			sec_opt.select(0)
			grid.add_child(sec_opt)

			# Key
			var l3 = Label.new()
			l3.text = "Pre-Shared Key / Password:"
			grid.add_child(l3)
			var in_key = LineEdit.new()
			in_key.text = _coc2_2_curr_wpa_key
			in_key.custom_minimum_size.x = 260
			grid.add_child(in_key)

			var w_msg = Label.new()
			w_msg.text = ""
			w_msg.add_theme_font_size_override("font_size", 12)
			w_vbox.add_child(w_msg)

			var save_wlan = Button.new()
			save_wlan.text = " Save Settings "
			save_wlan.custom_minimum_size = Vector2(140, 36)
			save_wlan.pressed.connect(func():
				var v_ssid = in_ssid.text.strip_edges()
				var v_key = in_key.text.strip_edges()
				_coc2_2_curr_ssid = v_ssid
				_coc2_2_curr_wpa_key = v_key

				if v_ssid == _coc2_2_ssid and v_key == _coc2_2_wpa_key and v_key.length() >= 8:
					_coc2_2_wlan_configured = true
					_coc2_2_tasks_status[4] = true
					_update_task_tracker_coc2_2()
					w_msg.text = "✓ WLAN Settings Applied Successfully!"
					w_msg.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
				else:
					_coc2_2_wlan_configured = false
					w_msg.text = "⚠️ Required: SSID='Ways_Assessment_AP' & Password='Admin@12345'"
					w_msg.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			)
			w_vbox.add_child(save_wlan)

		var show_lan_page = func():
			for c in body_panel.get_children(): c.queue_free()
			var l_vbox = VBoxContainer.new()
			l_vbox.add_theme_constant_override("separation", 10)
			body_panel.add_child(l_vbox)

			var h_title = Label.new()
			h_title.text = "Network → LAN / DHCP Server"
			h_title.add_theme_font_size_override("font_size", 16)
			h_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
			l_vbox.add_child(h_title)
			l_vbox.add_child(HSeparator.new())

			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 24)
			grid.add_theme_constant_override("v_separation", 12)
			l_vbox.add_child(grid)

			# 1. Router IP
			var l_rip = Label.new(); l_rip.text = "Router IP Address:"; grid.add_child(l_rip)
			var in_rip = LineEdit.new(); in_rip.text = "192.168.0.1"; in_rip.editable = false; in_rip.custom_minimum_size.x = 240; grid.add_child(in_rip)

			# 2. Subnet Mask
			var l_sub = Label.new(); l_sub.text = "Subnet Mask:"; grid.add_child(l_sub)
			var in_sub = LineEdit.new(); in_sub.text = "255.255.255.0"; in_sub.editable = false; in_sub.custom_minimum_size.x = 240; grid.add_child(in_sub)

			# 3. DHCP Enable
			var l_dh = Label.new(); l_dh.text = "DHCP Server State:"; grid.add_child(l_dh)
			var chk_dhcp = CheckBox.new(); chk_dhcp.text = " Enable DHCP Server"; chk_dhcp.button_pressed = _coc2_2_curr_dhcp_enabled; grid.add_child(chk_dhcp)

			# 4. Start IP
			var l_sip = Label.new(); l_sip.text = "Start IP Address:"; grid.add_child(l_sip)
			var in_start = LineEdit.new(); in_start.text = _coc2_2_curr_dhcp_start; in_start.custom_minimum_size.x = 240; grid.add_child(in_start)

			# 5. End IP
			var l_eip = Label.new(); l_eip.text = "End IP Address:"; grid.add_child(l_eip)
			var in_end = LineEdit.new(); in_end.text = _coc2_2_curr_dhcp_end; in_end.custom_minimum_size.x = 240; grid.add_child(in_end)

			var l_msg = Label.new()
			l_msg.text = ""
			l_msg.add_theme_font_size_override("font_size", 12)
			l_vbox.add_child(l_msg)

			var save_lan = Button.new()
			save_lan.text = " Save Settings "
			save_lan.custom_minimum_size = Vector2(140, 36)
			save_lan.pressed.connect(func():
				var v_dhcp = chk_dhcp.button_pressed
				var v_start = in_start.text.strip_edges()
				var v_end = in_end.text.strip_edges()
				_coc2_2_curr_dhcp_enabled = v_dhcp
				_coc2_2_curr_dhcp_start = v_start
				_coc2_2_curr_dhcp_end = v_end

				if v_dhcp and v_start == _coc2_2_dhcp_start and v_end == _coc2_2_dhcp_end:
					_coc2_2_lan_configured = true
					l_msg.text = "Applying Network Configuration & Restarting Services (3s)..."
					l_msg.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
					save_lan.disabled = true
					get_tree().create_timer(3.0).timeout.connect(func():
						if is_instance_valid(l_msg):
							l_msg.text = "✓ LAN & DHCP Configuration Restart Completed!"
							save_lan.disabled = false
					)
				else:
					_coc2_2_lan_configured = false
					l_msg.text = "⚠️ Required: Enable DHCP=True, Start='192.168.0.100', End='192.168.0.150'"
					l_msg.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			)
			l_vbox.add_child(save_lan)

		btn_wlan.pressed.connect(show_wlan_page)
		btn_lan.pressed.connect(show_lan_page)
		show_wlan_page.call()

func _open_coc2_2_cmd(root: Control) -> void:
	var existing = root.get_node_or_null("CMDWindow_COC2_2")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "CMDWindow_COC2_2"
	win.custom_minimum_size = Vector2(720, 440)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -360
	win.offset_top = -220
	win.offset_right = 360
	win.offset_bottom = 220
	win.grow_horizontal = Control.GROW_DIRECTION_BOTH
	win.grow_vertical = Control.GROW_DIRECTION_BOTH

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.3, 0.4, 0.6, 0.9)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	win.add_child(vbox)

	# --- Title & Window Control Bar ---
	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 32
	title_bar.add_theme_constant_override("separation", 6)
	
	var tb_sb = StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.02, 0.03, 0.05, 1.0)
	tb_sb.corner_radius_top_left = 6
	tb_sb.corner_radius_top_right = 6
	
	var tb_panel = PanelContainer.new()
	tb_panel.add_theme_stylebox_override("panel", tb_sb)
	tb_panel.add_child(title_bar)
	vbox.add_child(tb_panel)

	var t_lbl = Label.new()
	t_lbl.text = " Command Prompt (Administrator) "
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t_lbl)

	var is_maximized: bool = false
	var is_minimized: bool = false

	# Window Controls: Minimize, Maximize, Close
	var min_btn = Button.new()
	min_btn.text = " − "
	min_btn.custom_minimum_size = Vector2(28, 24)
	
	var max_btn = Button.new()
	max_btn.text = " □ "
	max_btn.custom_minimum_size = Vector2(28, 24)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(func():
		_check_coc2_2_completion()
		win.queue_free()
	)

	min_btn.pressed.connect(func():
		is_minimized = not is_minimized
		if is_minimized:
			win.custom_minimum_size = Vector2(300, 40)
			win.offset_left = -150
			win.offset_top = 200
			win.offset_right = 150
			win.offset_bottom = 240
		else:
			win.custom_minimum_size = Vector2(720, 440)
			win.offset_left = -360
			win.offset_top = -220
			win.offset_right = 360
			win.offset_bottom = 220
	)

	max_btn.pressed.connect(func():
		is_maximized = not is_maximized
		if is_maximized:
			win.anchor_left = 0.0
			win.anchor_top = 0.0
			win.anchor_right = 1.0
			win.anchor_bottom = 1.0
			win.offset_left = 20
			win.offset_top = 40
			win.offset_right = -20
			win.offset_bottom = -20
		else:
			win.anchor_left = 0.5
			win.anchor_top = 0.5
			win.anchor_right = 0.5
			win.anchor_bottom = 0.5
			win.custom_minimum_size = Vector2(720, 440)
			win.offset_left = -360
			win.offset_top = -220
			win.offset_right = 360
			win.offset_bottom = 220
	)

	title_bar.add_child(min_btn)
	title_bar.add_child(max_btn)
	title_bar.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	# Console Output Area
	var console_out = TextEdit.new()
	console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_out.editable = false
	console_out.text = "WaysOS Command Processor [Version 10.0.19045.3803]\n(c) Ways Corporation. All rights reserved.\n\nC:\\Users\\Administrator>"
	console_out.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vbox.add_child(console_out)

	# Command Entry HBox
	var cmd_hbox = HBoxContainer.new()
	var prompt_lbl = Label.new()
	prompt_lbl.text = "C:\\Users\\Administrator> "
	cmd_hbox.add_child(prompt_lbl)

	var cmd_input = LineEdit.new()
	cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_hbox.add_child(cmd_input)

	var verify_btn = Button.new()
	verify_btn.text = " Complete Verification "
	verify_btn.pressed.connect(func():
		if _coc2_2_wlan_configured:
			_coc2_2_tasks_status[5] = true
			_update_task_tracker_coc2_2()
			if is_instance_valid(win): win.queue_free()
			_show_coc2_2_completion_modal()
		else:
			console_out.text += "\n[WARNING] Please configure Router Wireless Security before completing verification!\n\nC:\\Users\\Administrator>"
	)
	cmd_hbox.add_child(verify_btn)
	vbox.add_child(cmd_hbox)

	var ran_ipconfig: bool = false
	var ran_ping: bool = false

	cmd_input.text_submitted.connect(func(text: String):
		var cmd = text.strip_edges()
		var norm_cmd = cmd.to_lower().replace(" ", "")
		cmd_input.clear()
		console_out.text += cmd + "\n"

		if norm_cmd == "ipconfig/all" or norm_cmd == "ipconfig" or norm_cmd == "ipconfigall":
			ran_ipconfig = true
			if _coc2_2_wlan_configured:
				console_out.text += "\nEthernet adapter Ethernet 1:\n   Connection-specific DNS Suffix  . : ways.local\n   IPv4 Address. . . . . . . . . . . : 192.168.0.100(Preferred)\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.0.1\n   DHCP Server . . . . . . . . . . . : 192.168.0.1\n\n[SUCCESS] Configuration verified successfully! Quest 2.2 completing in 3 seconds...\n\nC:\\Users\\Administrator>"
				_coc2_2_tasks_status[5] = true
				_update_task_tracker_coc2_2()
				cmd_input.editable = false
				get_tree().create_timer(3.0).timeout.connect(func():
					if not _is_coc2_2_completed:
						if is_instance_valid(win): win.queue_free()
						_show_coc2_2_completion_modal()
				)
			else:
				console_out.text += "\nEthernet adapter Ethernet 1:\n   Autoconfiguration IPv4 Address. . : 169.254.120.44\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : \n\n[NOTE] Please configure Wireless Security in WaysBrowser (192.168.0.1) first!\n\nC:\\Users\\Administrator>"

		elif norm_cmd == "ping192.168.0.1":
			ran_ping = true
			if _coc2_2_wlan_configured:
				console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
				if not _coc2_2_tasks_status[5]:
					_coc2_2_tasks_status[5] = true
					_update_task_tracker_coc2_2()
					cmd_input.editable = false
					get_tree().create_timer(3.0).timeout.connect(func():
						if not _is_coc2_2_completed:
							if is_instance_valid(win): win.queue_free()
							_show_coc2_2_completion_modal()
					)
			else:
				console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\nC:\\Users\\Administrator>"
		elif norm_cmd == "ping":
			console_out.text += "\nUsage: ping [-t] [-a] [-n count] [-l size] target_name\nExample: ping 192.168.0.1\n\nC:\\Users\\Administrator>"
		else:
			console_out.text += "'%s' is not recognized as an internal or external command.\n\nC:\\Users\\Administrator>" % cmd
	)

func _check_coc2_2_completion() -> bool:
	if _coc2_2_tasks_status[0] and _coc2_2_tasks_status[1] and _coc2_2_tasks_status[2] and _coc2_2_tasks_status[3] and _coc2_2_tasks_status[4] and _coc2_2_tasks_status[5]:
		_show_coc2_2_completion_modal()
		return true
	return false

func _show_coc2_2_completion_modal() -> void:
	if _is_coc2_2_completed:
		return
	_is_coc2_2_completed = true
	Global.update_quest_progress(22, 100.0)

	# Close monitor overlay if open
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null

	# Close any open windows
	var cmd_w = find_child("CMDWindow_COC2_2", true, false)
	if cmd_w: cmd_w.queue_free()
	var wb_w = find_child("WaysBrowserWindow", true, false)
	if wb_w: wb_w.queue_free()

	# Hide entire 3D UI layer (StatusPanel, PauseButton, Crosshair, etc.) so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
		if pause_btn is BaseButton:
			pause_btn.disabled = true

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Clean up Task Progress Tracker layer
	var tracker_layer = get_node_or_null("COC2_2_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC2_2_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC2_2_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 2.1 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
	ws.border_width_left = 2
	ws.border_width_right = 2
	ws.border_width_top = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.corner_radius_top_left = 12
	ws.corner_radius_top_right = 12
	ws.corner_radius_bottom_left = 12
	ws.corner_radius_bottom_right = 12
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 2.2 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Configure Router / Wireless Access Point GUI\nStatus: SUCCESS!\n\nRouter Web GUI authenticated, WPA2-PSK wireless security deployed, DHCP IP pool configured, and network connectivity verified via CMD (ipconfig)."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ==============================================================================
# COC 2.3 — SET UP WIRELESS SECURITY IMPLEMENTATION
# ==============================================================================
var _is_coc2_3_completed: bool = false
var _coc2_3_tasks_status: Array = [false, false, false, false]
var _coc2_3_wifi_connected: bool = false
var _coc2_3_pc2_flashing_tween: Tween = null
var _coc2_3_pc2_material: StandardMaterial3D = null

func _set_coc2_3_pc2_material_overlay(node: Node, mat: Material) -> void:
	if not node:
		return
	if node is MeshInstance3D:
		var mesh_inst = node as MeshInstance3D
		mesh_inst.material_overlay = mat
	for child in node.get_children():
		_set_coc2_3_pc2_material_overlay(child, mat)

func _start_coc2_3_pc2_flashing() -> void:
	if not is_coc2_3 or _is_coc2_3_completed:
		return
	var pc2_node = get_node_or_null("pc_2")
	if not pc2_node:
		pc2_node = find_child("pc_2", true, false)
	if not pc2_node:
		call_deferred("_start_coc2_3_pc2_flashing")
		return

	var ups2_node = get_node_or_null("UPS2")
	if not ups2_node:
		ups2_node = find_child("UPS2", true, false)

	_stop_coc2_3_pc2_flashing()

	_coc2_3_pc2_material = StandardMaterial3D.new()
	_coc2_3_pc2_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc2_3_pc2_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc2_3_pc2_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc2_3_pc2_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc2_3_pc2_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc2_3_pc2_material_overlay(pc2_node, _coc2_3_pc2_material)
	if ups2_node:
		_set_coc2_3_pc2_material_overlay(ups2_node, _coc2_3_pc2_material)

	var pc2_light = OmniLight3D.new()
	pc2_light.name = "Coc2_3_PC2Light"
	pc2_light.light_color = Color(0.15, 0.55, 1.0)
	pc2_light.light_energy = 0.1
	pc2_light.omni_range = 3.5
	pc2_light.position = Vector3(0, 0.5, 0)
	pc2_node.add_child(pc2_light)

	_coc2_3_pc2_flashing_tween = create_tween().set_loops()
	_coc2_3_pc2_flashing_tween.tween_property(_coc2_3_pc2_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_3_pc2_flashing_tween.parallel().tween_property(pc2_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc2_3_pc2_flashing_tween.tween_property(_coc2_3_pc2_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_3_pc2_flashing_tween.parallel().tween_property(pc2_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc2_3_pc2_flashing() -> void:
	if _coc2_3_pc2_flashing_tween and _coc2_3_pc2_flashing_tween.is_valid():
		_coc2_3_pc2_flashing_tween.kill()
		_coc2_3_pc2_flashing_tween = null
	var pc2_node = get_node_or_null("pc_2")
	if not pc2_node:
		pc2_node = find_child("pc_2", true, false)
	if pc2_node:
		var light = pc2_node.get_node_or_null("Coc2_3_PC2Light")
		if light:
			light.queue_free()
		_set_coc2_3_pc2_material_overlay(pc2_node, null)

	var ups2_node = get_node_or_null("UPS2")
	if not ups2_node:
		ups2_node = find_child("UPS2", true, false)
	if ups2_node:
		_set_coc2_3_pc2_material_overlay(ups2_node, null)

	_coc2_3_pc2_material = null

func _setup_coc2_3_environment() -> void:
	_is_coc2_3_completed = false
	_coc2_3_tasks_status = [false, false, false, false]
	_coc2_3_wifi_connected = false
	ups_main_power_on = false
	Global.is_pc_power_on = false
	_main_pc_has_booted = false
	_set_ups_power(2, false)
	_set_pc_power(2, false)

	# Create Task Tracker UI on layer 95 matching COC 2.2 layout
	_create_task_tracker_ui_coc2_3()

	# Start flashing PC2 in blue
	_start_coc2_3_pc2_flashing()

func _create_task_tracker_ui_coc2_3() -> void:
	if _is_coc2_3_completed:
		return
	var tracker_layer = get_node_or_null("COC2_3_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC2_3_TaskTrackerLayer"
		tracker_layer.layer = 95
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 5)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 2.3"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var task_names = [
		"Power ON UPS2",
		"Power ON PC_2 & Access Screen",
		"Connect to Wi-Fi: Ways_Assessment_AP",
		"Verify Wireless Connection in CMD (ipconfig & ping)"
	]

	_task_step_labels.clear()
	for i in range(task_names.size()):
		var t = task_names[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 8)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(24, 24)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(4)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 14)
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var step_lbl = Label.new()
		step_lbl.name = "Task%d" % (i + 1)
		step_lbl.text = t
		step_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step_lbl.add_theme_font_size_override("font_size", 11)
		step_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(step_lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(step_lbl)

	_update_task_tracker_coc2_3()

func _update_task_tracker_coc2_3() -> void:
	if _is_coc2_3_completed:
		return
	var tracker_layer = get_node_or_null("COC2_3_TaskTrackerLayer") as CanvasLayer
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc2_3()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Power ON UPS2",
		"Power ON PC_2 & Access Screen",
		"Connect to Wi-Fi: Ways_Assessment_AP",
		"Verify Wireless Connection in CMD (ipconfig & ping)"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc2_3_tasks_status[i] if i < _coc2_3_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _launch_coc2_3_monitor_ui() -> void:
	# Mark Task 2 complete on accessing monitor
	_coc2_3_tasks_status[1] = true
	_update_task_tracker_coc2_3()

	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 90
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)

	add_child(_monitor_overlay)

	_update_task_tracker_position()

	_start_coc2_3_screen_sequence(root)

func _start_coc2_3_screen_sequence(root: Control) -> void:
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorBtn"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.pressed.connect(func():
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_update_task_tracker_position()
	)
	root.add_child(exit_btn)

	if _main_pc_has_booted:
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_main_pc_3d(main_tex)
		_setup_coc2_3_desktop(root)
		return

	# Step 1: BOOT SCREEN (3 seconds) with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "Coc2_3_LoadingSpinner"
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.91
	spinner.anchor_bottom = 0.91
	spinner.offset_left = -30.0
	spinner.offset_right = 30.0
	spinner.offset_top = -30.0
	spinner.offset_bottom = 30.0
	root.add_child(spinner)

	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(root): return
		# Step 2: LOADING SCREEN (2.5 seconds) with RoundLoadingSpinner
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex: loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		get_tree().create_timer(2.5).timeout.connect(func():
			if not is_instance_valid(root): return
			if is_instance_valid(spinner):
				spinner.queue_free()

			# Step 3: WELCOME SCREEN with Enter button
			var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
			if welcome_tex:
				screen_tex_rect.texture = welcome_tex
				_apply_screen_texture_to_main_pc_3d(welcome_tex)

			var welcome_box = VBoxContainer.new()
			welcome_box.anchor_left = 0.5
			welcome_box.anchor_top = 0.5
			welcome_box.anchor_right = 0.5
			welcome_box.anchor_bottom = 0.5
			welcome_box.offset_left = -150.0
			welcome_box.offset_top = 40.0
			welcome_box.offset_right = 150.0
			welcome_box.offset_bottom = 140.0
			welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER

			var user_lbl = Label.new()
			user_lbl.text = "PC_2"
			user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			user_lbl.add_theme_font_size_override("font_size", 28)
			welcome_box.add_child(user_lbl)

			var enter_btn = Button.new()
			enter_btn.text = "Enter"
			enter_btn.custom_minimum_size = Vector2(120, 36)
			enter_btn.add_theme_font_size_override("font_size", 16)
			enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			enter_btn.pressed.connect(func():
				welcome_box.queue_free()
				_main_pc_has_booted = true
				var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
				if main_tex:
					screen_tex_rect.texture = main_tex
					_apply_screen_texture_to_main_pc_3d(main_tex)
				_setup_coc2_3_desktop(root)
			)
			welcome_box.add_child(enter_btn)
			root.add_child(welcome_box)
		)
	)

func _setup_coc2_3_desktop(root: Control) -> void:
	_coc2_3_tasks_status[1] = true
	_update_task_tracker_coc2_3()
	_refresh_checklist_items_unified_active()

	var disp_name = "Administrator"
	var user_lbl = Label.new()
	user_lbl.text = "Logged in: " + disp_name
	user_lbl.anchor_left = 1.0
	user_lbl.anchor_top = 1.0
	user_lbl.anchor_right = 1.0
	user_lbl.anchor_bottom = 1.0
	user_lbl.offset_left = -250.0
	user_lbl.offset_top = -30.0
	user_lbl.offset_right = -10.0
	user_lbl.offset_bottom = -10.0
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_lbl.add_theme_font_size_override("font_size", 12)
	user_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_lbl)

	var start_btn = Button.new()
	start_btn.flat = true
	start_btn.anchor_left = 0.0
	start_btn.anchor_top = 1.0
	start_btn.anchor_right = 0.0
	start_btn.anchor_bottom = 1.0
	start_btn.offset_left = 10.0
	start_btn.offset_top = -45.0
	start_btn.offset_right = 55.0
	start_btn.offset_bottom = -5.0
	start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start_btn.pressed.connect(func():
		Global.play_click()
		_toggle_coc2_3_start_menu(root)
	)
	root.add_child(start_btn)

func _toggle_coc2_3_start_menu(root: Control) -> void:
	var existing = root.get_node_or_null("COC2_3_StartMenu")
	if existing:
		existing.queue_free()
		return

	var menu = PanelContainer.new()
	menu.name = "COC2_3_StartMenu"
	menu.custom_minimum_size = Vector2(260, 220)
	menu.anchor_left = 0.0
	menu.anchor_top = 1.0
	menu.anchor_right = 0.0
	menu.anchor_bottom = 1.0
	menu.offset_left = 10
	menu.offset_top = -270
	menu.offset_right = 270
	menu.offset_bottom = -50

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.1, 0.12, 0.18, 0.98)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.3, 0.45, 0.6, 0.9)
	sb.corner_radius_top_left = 6
	sb.corner_radius_top_right = 6
	menu.add_theme_stylebox_override("panel", sb)
	root.add_child(menu)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	menu.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var user_lbl = Label.new()
	user_lbl.text = "👤 Administrator"
	user_lbl.add_theme_font_size_override("font_size", 13)
	user_lbl.add_theme_color_override("font_color", Color(0.4, 0.85, 1.0))
	vbox.add_child(user_lbl)

	vbox.add_child(HSeparator.new())

	var ncpa_btn = Button.new()
	ncpa_btn.text = "🌐 Network Connections (ncpa.cpl)"
	ncpa_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ncpa_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	ncpa_btn.pressed.connect(func():
		menu.queue_free()
		_open_coc2_3_network_connections_window(root)
	)
	vbox.add_child(ncpa_btn)

	var cmd_btn = Button.new()
	cmd_btn.text = "💻 Command Prompt (cmd.exe)"
	cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cmd_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cmd_btn.pressed.connect(func():
		menu.queue_free()
		if is_coc2_4:
			_open_coc2_4_pc2_cmd(root)
		else:
			_open_coc2_3_cmd(root)
	)
	vbox.add_child(cmd_btn)

func _open_coc2_3_network_connections_window(root: Control) -> void:
	var existing = root.get_node_or_null("NetworkConnectionsWin_COC2_3")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "NetworkConnectionsWin_COC2_3"
	win.custom_minimum_size = Vector2(620, 380)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -310
	win.offset_top = -190
	win.offset_right = 310
	win.offset_bottom = 190

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.1, 0.16, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.2, 0.45, 0.75, 0.9)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 14)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 32
	var t_lbl = Label.new()
	t_lbl.text = " Network Connections "
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(func(): win.queue_free())
	title_bar.add_child(close_btn)
	vbox.add_child(title_bar)

	vbox.add_child(HSeparator.new())

	var grid = HBoxContainer.new()
	grid.add_theme_constant_override("separation", 20)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(grid)

	# Ethernet Adapter Card
	var eth_card = PanelContainer.new()
	eth_card.custom_minimum_size = Vector2(265, 220)
	eth_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var eth_sb = StyleBoxFlat.new()
	eth_sb.bg_color = Color(0.12, 0.15, 0.22, 0.9)
	eth_sb.border_width_left = 1
	eth_sb.border_width_right = 1
	eth_sb.border_width_top = 1
	eth_sb.border_width_bottom = 1
	eth_sb.border_color = Color(0.3, 0.35, 0.45)
	eth_sb.set_corner_radius_all(6)
	eth_sb.set_content_margin_all(14)
	eth_card.add_theme_stylebox_override("panel", eth_sb)
	grid.add_child(eth_card)

	var eth_vbox = VBoxContainer.new()
	eth_vbox.add_theme_constant_override("separation", 8)
	eth_card.add_child(eth_vbox)

	var eth_title = Label.new()
	eth_title.text = "🔌 Ethernet"
	eth_title.add_theme_font_size_override("font_size", 15)
	eth_vbox.add_child(eth_title)

	var eth_status = Label.new()
	eth_status.text = "Network cable unplugged\nDisconnected"
	eth_status.add_theme_font_size_override("font_size", 11)
	eth_status.add_theme_color_override("font_color", Color(0.65, 0.7, 0.75))
	eth_vbox.add_child(eth_status)

	# Wi-Fi Adapter Card
	var wifi_card = PanelContainer.new()
	wifi_card.custom_minimum_size = Vector2(265, 220)
	wifi_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wifi_card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var wifi_sb = StyleBoxFlat.new()
	wifi_sb.bg_color = Color(0.14, 0.18, 0.28, 0.95)
	wifi_sb.border_width_left = 2
	wifi_sb.border_width_right = 2
	wifi_sb.border_width_top = 2
	wifi_sb.border_width_bottom = 2
	wifi_sb.border_color = Color(0.3, 0.65, 1.0)
	wifi_sb.set_corner_radius_all(6)
	wifi_sb.set_content_margin_all(14)
	wifi_card.add_theme_stylebox_override("panel", wifi_sb)
	grid.add_child(wifi_card)

	var wifi_vbox = VBoxContainer.new()
	wifi_vbox.add_theme_constant_override("separation", 8)
	wifi_card.add_child(wifi_vbox)

	var wifi_title = Label.new()
	wifi_title.text = "📶 Wi-Fi"
	wifi_title.add_theme_font_size_override("font_size", 15)
	wifi_vbox.add_child(wifi_title)

	var wifi_status = Label.new()
	wifi_status.text = "Connected" if _coc2_3_wifi_connected else "Not Connected"
	wifi_status.add_theme_font_size_override("font_size", 12)
	wifi_status.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4) if _coc2_3_wifi_connected else Color(0.9, 0.75, 0.3))
	wifi_vbox.add_child(wifi_status)

	var conn_btn = Button.new()
	conn_btn.text = "Connect / View Wireless Networks"
	conn_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	conn_btn.pressed.connect(func():
		_open_coc2_3_wifi_drawer(root)
	)
	wifi_vbox.add_child(conn_btn)

	wifi_card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
			_open_coc2_3_wifi_drawer(root)
	)

func _open_coc2_3_wifi_drawer(root: Control) -> void:
	var existing = root.get_node_or_null("WifiDrawer_COC2_3")
	if existing: existing.queue_free()

	var drawer = PanelContainer.new()
	drawer.name = "WifiDrawer_COC2_3"
	drawer.custom_minimum_size = Vector2(320, 360)
	drawer.anchor_left = 1.0
	drawer.anchor_top = 1.0
	drawer.anchor_right = 1.0
	drawer.anchor_bottom = 1.0
	drawer.offset_left = -340
	drawer.offset_top = -410
	drawer.offset_right = -20
	drawer.offset_bottom = -50

	var d_sb = StyleBoxFlat.new()
	d_sb.bg_color = Color(0.08, 0.12, 0.2, 0.98)
	d_sb.border_width_left = 2
	d_sb.border_width_right = 2
	d_sb.border_width_top = 2
	d_sb.border_width_bottom = 2
	d_sb.border_color = Color(0.2, 0.5, 0.85, 0.9)
	d_sb.corner_radius_top_left = 8
	d_sb.corner_radius_top_right = 8
	d_sb.corner_radius_bottom_left = 8
	d_sb.corner_radius_bottom_right = 8
	drawer.add_theme_stylebox_override("panel", d_sb)
	root.add_child(drawer)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	drawer.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title_hbox = HBoxContainer.new()
	var d_title = Label.new()
	d_title.text = "Wireless Network Connection"
	d_title.add_theme_font_size_override("font_size", 15)
	d_title.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	d_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_hbox.add_child(d_title)

	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(24, 24)
	close_btn.pressed.connect(func(): drawer.queue_free())
	title_hbox.add_child(close_btn)
	vbox.add_child(title_hbox)

	vbox.add_child(HSeparator.new())

	var ap_panel = PanelContainer.new()
	var ap_sb = StyleBoxFlat.new()
	ap_sb.bg_color = Color(0.12, 0.16, 0.26, 0.9)
	ap_sb.corner_radius_top_left = 6
	ap_sb.corner_radius_top_right = 6
	ap_sb.corner_radius_bottom_left = 6
	ap_sb.corner_radius_bottom_right = 6
	ap_sb.set_content_margin_all(10)
	ap_panel.add_theme_stylebox_override("panel", ap_sb)
	vbox.add_child(ap_panel)

	var ap_vbox = VBoxContainer.new()
	ap_vbox.add_theme_constant_override("separation", 8)
	ap_panel.add_child(ap_vbox)

	var ssid_hbox = HBoxContainer.new()
	var wifi_icon = Label.new()
	wifi_icon.text = "📶 "
	ssid_hbox.add_child(wifi_icon)

	var ssid_lbl = Label.new()
	ssid_lbl.text = "Ways_Assessment_AP"
	ssid_lbl.add_theme_font_size_override("font_size", 14)
	ssid_lbl.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	ssid_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ssid_hbox.add_child(ssid_lbl)
	ap_vbox.add_child(ssid_hbox)

	var status_lbl = Label.new()
	if _coc2_3_wifi_connected:
		status_lbl.text = "Connected, secured"
		status_lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	else:
		status_lbl.text = "Secured (WPA2-PSK)"
		status_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	status_lbl.add_theme_font_size_override("font_size", 12)
	ap_vbox.add_child(status_lbl)

	if not _coc2_3_wifi_connected:
		var connect_btn = Button.new()
		connect_btn.text = "Connect"
		connect_btn.custom_minimum_size.y = 30

		var auth_box = VBoxContainer.new()
		auth_box.visible = false
		auth_box.add_theme_constant_override("separation", 6)

		var pass_input = LineEdit.new()
		pass_input.placeholder_text = "Enter network security key"
		pass_input.secret = true
		auth_box.add_child(pass_input)

		var err_lbl = Label.new()
		err_lbl.text = ""
		err_lbl.add_theme_font_size_override("font_size", 11)
		err_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35))
		auth_box.add_child(err_lbl)

		var next_btn = Button.new()
		next_btn.text = "Next / Connect"
		next_btn.custom_minimum_size.y = 30
		next_btn.pressed.connect(func():
			var typed_pass = pass_input.text.strip_edges()
			if typed_pass == "Admin@12345":
				_coc2_3_wifi_connected = true
				_coc2_3_tasks_status[2] = true
				_update_task_tracker_coc2_3()
				_refresh_checklist_items_unified_active()
				drawer.queue_free()

				# Auto-close/hide parent Network Connections window so desktop is clean before opening CMD
				var ncpa_win = root.get_node_or_null("NetworkConnectionsWin_COC2_3")
				if ncpa_win and is_instance_valid(ncpa_win):
					ncpa_win.queue_free()
			else:
				err_lbl.text = "❌ Can't connect to this network. Incorrect security key."
		)
		auth_box.add_child(next_btn)

		connect_btn.pressed.connect(func():
			connect_btn.visible = false
			auth_box.visible = true
		)

		ap_vbox.add_child(connect_btn)
		ap_vbox.add_child(auth_box)

func _open_coc2_3_cmd(root: Control) -> void:
	var existing = root.get_node_or_null("CMDWindow_COC2_3")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "CMDWindow_COC2_3"
	win.custom_minimum_size = Vector2(720, 440)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -360
	win.offset_top = -220
	win.offset_right = 360
	win.offset_bottom = 220
	win.grow_horizontal = Control.GROW_DIRECTION_BOTH
	win.grow_vertical = Control.GROW_DIRECTION_BOTH

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.3, 0.4, 0.6, 0.9)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	win.add_child(vbox)

	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 32
	title_bar.add_theme_constant_override("separation", 6)

	var tb_sb = StyleBoxFlat.new()
	tb_sb.bg_color = Color(0.02, 0.03, 0.05, 1.0)
	tb_sb.corner_radius_top_left = 6
	tb_sb.corner_radius_top_right = 6

	var tb_panel = PanelContainer.new()
	tb_panel.add_theme_stylebox_override("panel", tb_sb)
	tb_panel.add_child(title_bar)
	vbox.add_child(tb_panel)

	var t_lbl = Label.new()
	t_lbl.text = " Command Prompt (Administrator) "
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	title_bar.add_child(close_btn)

	vbox.add_child(HSeparator.new())

	var console_out = TextEdit.new()
	console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_out.editable = false
	console_out.text = "WaysOS Command Processor [Version 10.0.19045.3803]\n(c) Ways Corporation. All rights reserved.\n\nC:\\Users\\Administrator>"
	console_out.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vbox.add_child(console_out)

	var verify_bar = HBoxContainer.new()
	verify_bar.name = "VerifyBar"
	verify_bar.custom_minimum_size.y = 36
	verify_bar.alignment = BoxContainer.ALIGNMENT_END

	var verify_btn = Button.new()
	verify_btn.name = "CompleteVerifyBtn"
	verify_btn.text = " [Complete Verification] "
	verify_btn.custom_minimum_size = Vector2(180, 32)
	verify_btn.visible = false
	verify_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var v_sb = StyleBoxFlat.new()
	v_sb.bg_color = Color(0.12, 0.45, 0.25, 0.95)
	v_sb.corner_radius_top_left = 6
	v_sb.corner_radius_top_right = 6
	v_sb.corner_radius_bottom_left = 6
	v_sb.corner_radius_bottom_right = 6
	verify_btn.add_theme_stylebox_override("normal", v_sb)
	verify_btn.add_theme_color_override("font_color", Color(0.9, 1.0, 0.9))

	verify_bar.add_child(verify_btn)
	vbox.add_child(verify_bar)

	var cmd_hbox = HBoxContainer.new()
	var prompt_lbl = Label.new()
	prompt_lbl.text = "C:\\Users\\Administrator> "
	cmd_hbox.add_child(prompt_lbl)

	var cmd_input = LineEdit.new()
	cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_hbox.add_child(cmd_input)
	vbox.add_child(cmd_hbox)

	var ran_ipconfig: bool = false
	var ran_ping: bool = false

	var trigger_verify_flow = func():
		_coc2_3_tasks_status[3] = true
		_update_task_tracker_coc2_3()
		_refresh_checklist_items_unified_active()
		_check_coc2_3_completion()

	close_btn.pressed.connect(func():
		win.queue_free()
		if _coc2_3_wifi_connected and ran_ipconfig and ran_ping:
			trigger_verify_flow.call()
	)

	verify_btn.pressed.connect(func():
		win.queue_free()
		trigger_verify_flow.call()
	)

	cmd_input.text_submitted.connect(func(text: String):
		var cmd = text.strip_edges()
		var norm_cmd = cmd.to_lower().replace(" ", "")
		cmd_input.clear()
		console_out.text += cmd + "\n"

		if norm_cmd == "ipconfig/all" or norm_cmd == "ipconfig" or norm_cmd == "ipconfigall":
			if _coc2_3_wifi_connected:
				ran_ipconfig = true
				console_out.text += "\nWireless LAN adapter Wi-Fi:\n   Connection-specific DNS Suffix  . : ways.local\n   IPv4 Address. . . . . . . . . . . : 192.168.0.101\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.0.1\n\nC:\\Users\\Administrator>"
			else:
				console_out.text += "\nWireless LAN adapter Wi-Fi:\n   Media State . . . . . . . . . . . : Media disconnected\n   Connection-specific DNS Suffix  . :\n\nC:\\Users\\Administrator>"

		elif norm_cmd.begins_with("ping"):
			var target = cmd.replace("ping", "").strip_edges()
			if target == "":
				console_out.text += "\nUsage: ping [-t] [-a] [-n count] [-l size] target_name\nExample: ping 192.168.0.1\n\nC:\\Users\\Administrator>"
			elif target == "192.168.0.1":
				if _coc2_3_wifi_connected:
					ran_ping = true
					console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
					
					# Mark Task 4 completed [✓] in Task Progress HUD and reveal verification button
					_coc2_3_tasks_status[3] = true
					_update_task_tracker_coc2_3()
					_refresh_checklist_items_unified_active()
					verify_btn.visible = true
					cmd_input.editable = false

					# Auto complete after 3 seconds delay matching COC 2.2 standard
					get_tree().create_timer(3.0).timeout.connect(func():
						if not _is_coc2_3_completed:
							if is_instance_valid(win): win.queue_free()
							_show_coc2_3_completion_modal()
					)
				else:
					console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\nC:\\Users\\Administrator>"
			else:
				console_out.text += "\nPinging %s with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\nC:\\Users\\Administrator>" % [target, target]
		else:
			console_out.text += "'%s' is not recognized as an internal or external command.\n\nC:\\Users\\Administrator>" % cmd
	)

func _check_coc2_3_completion() -> bool:
	if _coc2_3_tasks_status[0] and _coc2_3_tasks_status[1] and _coc2_3_wifi_connected and _coc2_3_tasks_status[3]:
		_show_coc2_3_completion_modal()
		return true
	return false

func _show_coc2_3_completion_modal() -> void:
	if _is_coc2_3_completed:
		return
	_is_coc2_3_completed = true
	Global.update_quest_progress(23, 100.0)

	# Close monitor overlay if open
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null

	# Close any open windows
	var cmd_w = find_child("CMDWindow_COC2_3", true, false)
	if cmd_w: cmd_w.queue_free()
	var ncpa_w = find_child("NetworkConnectionsWin_COC2_3", true, false)
	if ncpa_w: ncpa_w.queue_free()
	var wifi_d = find_child("WifiDrawer_COC2_3", true, false)
	if wifi_d: wifi_d.queue_free()
	var sm = find_child("COC2_3_StartMenu", true, false)
	if sm: sm.queue_free()

	# Hide entire 3D UI layer so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
		if pause_btn is BaseButton:
			pause_btn.disabled = true

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Clean up Task Progress Tracker layer
	var tracker_layer = get_node_or_null("COC2_3_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC2_3_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC2_3_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 2.2 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
	ws.border_width_left = 2
	ws.border_width_right = 2
	ws.border_width_top = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.corner_radius_top_left = 12
	ws.corner_radius_top_right = 12
	ws.corner_radius_bottom_left = 12
	ws.corner_radius_bottom_right = 12
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 2.3 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Set Up Wireless Security\nStatus: SUCCESS!\n\nUPS2 & PC_2 powered ON, connected to Ways_Assessment_AP wireless network using WPA2 authentication (Admin@12345), and verified IPv4 192.168.0.101 address & router ping (192.168.0.1) in CMD."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ==============================================================================
# COC 2.4 — TEST NETWORK CONNECTIVITY IMPLEMENTATION (ISOLATED SCOPE)
# ==============================================================================
var _is_coc2_4_completed: bool = false
var _coc2_4_tasks_status: Array = [false, false, false, false, false, false, false, false]
var _coc2_4_main_pc_ipconfig_done: bool = false
var _coc2_4_main_pc_ping_gw_done: bool = false
var _coc2_4_main_pc_ping_pc2_done: bool = false
var _coc2_4_pc2_ipconfig_done: bool = false
var _coc2_4_pc2_ping_gw_done: bool = false
var _coc2_4_pc2_ping_pcmain_done: bool = false
var _pc2_has_booted_coc2_4: bool = false
var _coc2_4_pc_main_material: StandardMaterial3D = null
var _coc2_4_pc_main_flashing_tween: Tween = null
var _coc2_4_pc2_material: StandardMaterial3D = null
var _coc2_4_pc2_flashing_tween: Tween = null

func _set_coc2_4_material_overlay(node: Node, mat: Material) -> void:
	if not node:
		return
	if node is MeshInstance3D:
		var mesh_inst = node as MeshInstance3D
		mesh_inst.material_overlay = mat
	for child in node.get_children():
		_set_coc2_4_material_overlay(child, mat)

func _start_coc2_4_pc_main_flashing() -> void:
	if not is_coc2_4 or _is_coc2_4_completed or _coc2_4_tasks_status[0]:
		return
	var assembly = get_node_or_null("AssemblyArea")
	if not assembly:
		call_deferred("_start_coc2_4_pc_main_flashing")
		return

	_stop_coc2_4_pc_main_flashing()

	_coc2_4_pc_main_material = StandardMaterial3D.new()
	_coc2_4_pc_main_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc2_4_pc_main_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc2_4_pc_main_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc2_4_pc_main_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc2_4_pc_main_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	var pc_case = assembly.get_node_or_null("Sketchfab_Model")
	if pc_case:
		_set_coc2_4_material_overlay(pc_case, _coc2_4_pc_main_material)
	var pc_monitor = assembly.get_node_or_null("Monitor_Screen_Main_PC")
	if pc_monitor:
		_set_coc2_4_material_overlay(pc_monitor, _coc2_4_pc_main_material)
	var ups_main = get_node_or_null("UPS_Main")
	if not ups_main: ups_main = find_child("UPS_Main", true, false)
	if ups_main:
		_set_coc2_4_material_overlay(ups_main, _coc2_4_pc_main_material)

	var pc_light = OmniLight3D.new()
	pc_light.name = "Coc2_4_PCMainLight"
	pc_light.light_color = Color(0.15, 0.55, 1.0)
	pc_light.light_energy = 0.1
	pc_light.omni_range = 4.0
	pc_light.position = Vector3(0, 1.0, 0)
	assembly.add_child(pc_light)

	_coc2_4_pc_main_flashing_tween = create_tween().set_loops()
	_coc2_4_pc_main_flashing_tween.tween_property(_coc2_4_pc_main_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_4_pc_main_flashing_tween.parallel().tween_property(pc_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc2_4_pc_main_flashing_tween.tween_property(_coc2_4_pc_main_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_4_pc_main_flashing_tween.parallel().tween_property(pc_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc2_4_pc_main_flashing() -> void:
	if _coc2_4_pc_main_flashing_tween and _coc2_4_pc_main_flashing_tween.is_valid():
		_coc2_4_pc_main_flashing_tween.kill()
		_coc2_4_pc_main_flashing_tween = null
	var assembly = get_node_or_null("AssemblyArea")
	if assembly:
		var light = assembly.get_node_or_null("Coc2_4_PCMainLight")
		if light: light.queue_free()
		var pc_case = assembly.get_node_or_null("Sketchfab_Model")
		if pc_case: _set_coc2_4_material_overlay(pc_case, null)
		var pc_monitor = assembly.get_node_or_null("Monitor_Screen_Main_PC")
		if pc_monitor: _set_coc2_4_material_overlay(pc_monitor, null)
	var ups_main = get_node_or_null("UPS_Main")
	if not ups_main: ups_main = find_child("UPS_Main", true, false)
	if ups_main: _set_coc2_4_material_overlay(ups_main, null)
	_coc2_4_pc_main_material = null

func _start_coc2_4_pc2_flashing() -> void:
	if not is_coc2_4 or _is_coc2_4_completed or _coc2_4_tasks_status[4]:
		return
	var pc2_node = get_node_or_null("pc_2")
	if not pc2_node: pc2_node = find_child("pc_2", true, false)
	if not pc2_node:
		call_deferred("_start_coc2_4_pc2_flashing")
		return

	var ups2_node = get_node_or_null("UPS2")
	if not ups2_node: ups2_node = find_child("UPS2", true, false)

	_stop_coc2_4_pc2_flashing()

	_coc2_4_pc2_material = StandardMaterial3D.new()
	_coc2_4_pc2_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc2_4_pc2_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc2_4_pc2_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc2_4_pc2_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc2_4_pc2_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc2_4_material_overlay(pc2_node, _coc2_4_pc2_material)
	if ups2_node:
		_set_coc2_4_material_overlay(ups2_node, _coc2_4_pc2_material)

	var pc2_light = OmniLight3D.new()
	pc2_light.name = "Coc2_4_PC2Light"
	pc2_light.light_color = Color(0.15, 0.55, 1.0)
	pc2_light.light_energy = 0.1
	pc2_light.omni_range = 3.5
	pc2_light.position = Vector3(0, 0.5, 0)
	pc2_node.add_child(pc2_light)

	_coc2_4_pc2_flashing_tween = create_tween().set_loops()
	_coc2_4_pc2_flashing_tween.tween_property(_coc2_4_pc2_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_4_pc2_flashing_tween.parallel().tween_property(pc2_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc2_4_pc2_flashing_tween.tween_property(_coc2_4_pc2_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc2_4_pc2_flashing_tween.parallel().tween_property(pc2_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc2_4_pc2_flashing() -> void:
	if _coc2_4_pc2_flashing_tween and _coc2_4_pc2_flashing_tween.is_valid():
		_coc2_4_pc2_flashing_tween.kill()
		_coc2_4_pc2_flashing_tween = null
	var pc2_node = get_node_or_null("pc_2")
	if not pc2_node: pc2_node = find_child("pc_2", true, false)
	if pc2_node:
		var light = pc2_node.get_node_or_null("Coc2_4_PC2Light")
		if light: light.queue_free()
		_set_coc2_4_material_overlay(pc2_node, null)

	var ups2_node = get_node_or_null("UPS2")
	if not ups2_node: ups2_node = find_child("UPS2", true, false)
	if ups2_node:
		_set_coc2_4_material_overlay(ups2_node, null)

	_coc2_4_pc2_material = null

func _setup_coc2_4_environment() -> void:
	_is_coc2_4_completed = false
	_coc2_4_tasks_status = [false, false, false, false, false, false, false, false]
	_coc2_4_main_pc_ipconfig_done = false
	_coc2_4_main_pc_ping_gw_done = false
	_coc2_4_main_pc_ping_pc2_done = false
	_coc2_4_pc2_ipconfig_done = false
	_coc2_4_pc2_ping_gw_done = false
	_coc2_4_pc2_ping_pcmain_done = false
	_pc2_has_booted_coc2_4 = false
	_main_pc_has_booted = false

	# Power is OFF at start of COC 2.4 so player must turn on PC_Main PSU/Power
	ups_main_power_on = false
	Global.is_pc_power_on = false
	_set_ups_power(2, false)
	_set_pc_power(2, false)

	# Ensure Ethernet cable components are immediately visible
	_ensure_main_pc_cables_visible()
	Global.pc_ethernet_connected = true
	Global.is_network_wired = true

	# Create modern Task Tracker UI on layer 95 matching COC 2.3 layout
	_create_task_tracker_ui_coc2_4()

	# Start flashing PC_Main in blue
	_start_coc2_4_pc_main_flashing()

func _create_task_tracker_ui_coc2_4() -> void:
	if _is_coc2_4_completed:
		return
	var tracker_layer = get_node_or_null("COC2_4_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC2_4_TaskTrackerLayer"
		tracker_layer.layer = 95
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_top = 6
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 3)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 2.4"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var task_names = [
		"Turn on PC_Main",
		"PC_Main: ipconfig (192.168.0.100)",
		"PC_Main: ping 192.168.0.1 (Gateway)",
		"PC_Main: ping 192.168.0.101 (PC_2)",
		"Turn on PC_2",
		"PC_2: ipconfig (192.168.0.101)",
		"PC_2: ping 192.168.0.1 (Gateway)",
		"PC_2: ping 192.168.0.100 (PC_Main)"
	]

	_task_step_labels.clear()
	for i in range(task_names.size()):
		var t = task_names[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 6)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(20, 20)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(3)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 12)
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var step_lbl = Label.new()
		step_lbl.name = "Task%d" % (i + 1)
		step_lbl.text = t
		step_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step_lbl.add_theme_font_size_override("font_size", 11)
		step_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(step_lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(step_lbl)

	_update_task_tracker_coc2_4()

func _update_task_tracker_coc2_4() -> void:
	if _is_coc2_4_completed:
		return
	var tracker_layer = get_node_or_null("COC2_4_TaskTrackerLayer") as CanvasLayer
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc2_4()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Turn on PC_Main",
		"PC_Main: ipconfig (192.168.0.100)",
		"PC_Main: ping 192.168.0.1 (Gateway)",
		"PC_Main: ping 192.168.0.101 (PC_2)",
		"Turn on PC_2",
		"PC_2: ipconfig (192.168.0.101)",
		"PC_2: ping 192.168.0.1 (Gateway)",
		"PC_2: ping 192.168.0.100 (PC_Main)"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc2_4_tasks_status[i] if i < _coc2_4_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _ensure_main_pc_cables_visible() -> void:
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

func _launch_coc2_4_main_pc_monitor_ui() -> void:
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 90
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PCMainMonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)

	add_child(_monitor_overlay)

	_update_task_tracker_position()

	_start_coc2_4_main_pc_screen_sequence(root)

func _start_coc2_4_main_pc_screen_sequence(root: Control) -> void:
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorBtn"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.pressed.connect(func():
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_update_task_tracker_position()
		if _coc2_4_tasks_status[1] and _coc2_4_tasks_status[2] and _coc2_4_tasks_status[3]:
			if not _coc2_4_tasks_status[4]:
				_start_coc2_4_pc2_flashing()
	)
	root.add_child(exit_btn)

	if _main_pc_has_booted:
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_main_pc_3d(main_tex)
		_setup_coc2_4_main_pc_desktop(root)
		return

	# Step 1: BOOT SCREEN (3 seconds) with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_main_pc_3d(boot_tex)

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "Coc2_4_MainPC_LoadingSpinner"
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.91
	spinner.anchor_bottom = 0.91
	spinner.offset_left = -30.0
	spinner.offset_right = 30.0
	spinner.offset_top = -30.0
	spinner.offset_bottom = 30.0
	root.add_child(spinner)

	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(root): return
		# Step 2: LOADING SCREEN (2.5 seconds) with RoundLoadingSpinner
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex: loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			screen_tex_rect.texture = loading_tex
			_apply_screen_texture_to_main_pc_3d(loading_tex)

		get_tree().create_timer(2.5).timeout.connect(func():
			if not is_instance_valid(root): return
			if is_instance_valid(spinner):
				spinner.queue_free()

			# Step 3: WELCOME SCREEN with Enter Desktop button
			var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
			if welcome_tex:
				screen_tex_rect.texture = welcome_tex
				_apply_screen_texture_to_main_pc_3d(welcome_tex)

			var welcome_box = VBoxContainer.new()
			welcome_box.anchor_left = 0.5
			welcome_box.anchor_top = 0.5
			welcome_box.anchor_right = 0.5
			welcome_box.anchor_bottom = 0.5
			welcome_box.offset_left = -150.0
			welcome_box.offset_top = 40.0
			welcome_box.offset_right = 150.0
			welcome_box.offset_bottom = 140.0
			welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER

			var user_lbl = Label.new()
			user_lbl.text = "Assembly PC"
			user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			user_lbl.add_theme_font_size_override("font_size", 28)
			welcome_box.add_child(user_lbl)

			var enter_btn = Button.new()
			enter_btn.text = "Enter Desktop"
			enter_btn.custom_minimum_size = Vector2(140, 36)
			enter_btn.add_theme_font_size_override("font_size", 16)
			enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			enter_btn.pressed.connect(func():
				welcome_box.queue_free()
				_main_pc_has_booted = true
				var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
				if main_tex:
					screen_tex_rect.texture = main_tex
					_apply_screen_texture_to_main_pc_3d(main_tex)
				_setup_coc2_4_main_pc_desktop(root)
			)
			welcome_box.add_child(enter_btn)
			root.add_child(welcome_box)
		)
	)

func _setup_coc2_4_main_pc_desktop(root: Control) -> void:
	_update_task_tracker_coc2_4()

	var disp_name = "Administrator"
	var user_lbl = Label.new()
	user_lbl.text = "Logged in: " + disp_name
	user_lbl.anchor_left = 1.0
	user_lbl.anchor_top = 1.0
	user_lbl.anchor_right = 1.0
	user_lbl.anchor_bottom = 1.0
	user_lbl.offset_left = -250.0
	user_lbl.offset_top = -30.0
	user_lbl.offset_right = -10.0
	user_lbl.offset_bottom = -10.0
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_lbl.add_theme_font_size_override("font_size", 12)
	user_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_lbl)

	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer_MainPC"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	var cmd_icon = _create_pc2_desktop_icon("Command Prompt", "res://assets/terminal_icon.png")
	icons_container.add_child(cmd_icon)
	cmd_icon.pressed.connect(func():
		_open_coc2_4_main_pc_cmd(root)
	)

	var start_btn = Button.new()
	start_btn.flat = true
	start_btn.anchor_left = 0.0
	start_btn.anchor_top = 1.0
	start_btn.anchor_right = 0.0
	start_btn.anchor_bottom = 1.0
	start_btn.offset_left = 10.0
	start_btn.offset_top = -45.0
	start_btn.offset_right = 55.0
	start_btn.offset_bottom = -5.0
	start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start_btn.pressed.connect(func():
		Global.play_click()
		_open_coc2_4_main_pc_cmd(root)
	)
	root.add_child(start_btn)

func _launch_coc2_4_pc2_monitor_ui() -> void:
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "Phase2MonitorOverlay"
	_monitor_overlay.layer = 90
	pc2_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)

	add_child(_monitor_overlay)

	_update_task_tracker_position()

	_start_coc2_4_pc2_screen_sequence(root)

func _start_coc2_4_pc2_screen_sequence(root: Control) -> void:
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorBtn"
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.pressed.connect(func():
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		_update_task_tracker_position()
	)
	root.add_child(exit_btn)

	if _pc2_has_booted_coc2_4:
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
		_setup_coc2_4_pc2_desktop(root)
		return

	# Step 1: BOOT SCREEN (3 seconds) with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "Coc2_4_PC2_LoadingSpinner"
	spinner.anchor_left = 0.5
	spinner.anchor_right = 0.5
	spinner.anchor_top = 0.91
	spinner.anchor_bottom = 0.91
	spinner.offset_left = -30.0
	spinner.offset_right = 30.0
	spinner.offset_top = -30.0
	spinner.offset_bottom = 30.0
	root.add_child(spinner)

	get_tree().create_timer(3.0).timeout.connect(func():
		if not is_instance_valid(root): return
		# Step 2: LOADING SCREEN (2.5 seconds) with RoundLoadingSpinner
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		if not loading_tex: loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
		if loading_tex:
			screen_tex_rect.texture = loading_tex

		get_tree().create_timer(2.5).timeout.connect(func():
			if not is_instance_valid(root): return
			if is_instance_valid(spinner):
				spinner.queue_free()

			# Step 3: WELCOME SCREEN with Enter button
			var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
			if welcome_tex:
				screen_tex_rect.texture = welcome_tex

			var welcome_box = VBoxContainer.new()
			welcome_box.anchor_left = 0.5
			welcome_box.anchor_top = 0.5
			welcome_box.anchor_right = 0.5
			welcome_box.anchor_bottom = 0.5
			welcome_box.offset_left = -150.0
			welcome_box.offset_top = 40.0
			welcome_box.offset_right = 150.0
			welcome_box.offset_bottom = 140.0
			welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER

			var user_lbl = Label.new()
			user_lbl.text = "PC_2"
			user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			user_lbl.add_theme_font_size_override("font_size", 28)
			welcome_box.add_child(user_lbl)

			var enter_btn = Button.new()
			enter_btn.text = "Enter"
			enter_btn.custom_minimum_size = Vector2(120, 36)
			enter_btn.add_theme_font_size_override("font_size", 16)
			enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			enter_btn.pressed.connect(func():
				welcome_box.queue_free()
				_pc2_has_booted_coc2_4 = true
				var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
				if main_tex:
					screen_tex_rect.texture = main_tex
				_setup_coc2_4_pc2_desktop(root)
			)
			welcome_box.add_child(enter_btn)
			root.add_child(welcome_box)
		)
	)

func _setup_coc2_4_pc2_desktop(root: Control) -> void:
	_update_task_tracker_coc2_4()

	var disp_name = "Administrator"
	var user_lbl = Label.new()
	user_lbl.text = "Logged in: " + disp_name
	user_lbl.anchor_left = 1.0
	user_lbl.anchor_top = 1.0
	user_lbl.anchor_right = 1.0
	user_lbl.anchor_bottom = 1.0
	user_lbl.offset_left = -250.0
	user_lbl.offset_top = -30.0
	user_lbl.offset_right = -10.0
	user_lbl.offset_bottom = -10.0
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_lbl.add_theme_font_size_override("font_size", 12)
	user_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_lbl)

	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer_PC2"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	var cmd_icon = _create_pc2_desktop_icon("Command Prompt", "res://assets/terminal_icon.png")
	icons_container.add_child(cmd_icon)
	cmd_icon.pressed.connect(func():
		_open_coc2_4_pc2_cmd(root)
	)

	var start_btn = Button.new()
	start_btn.flat = true
	start_btn.anchor_left = 0.0
	start_btn.anchor_top = 1.0
	start_btn.anchor_right = 0.0
	start_btn.anchor_bottom = 1.0
	start_btn.offset_left = 10.0
	start_btn.offset_top = -45.0
	start_btn.offset_right = 55.0
	start_btn.offset_bottom = -5.0
	start_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	start_btn.pressed.connect(func():
		Global.play_click()
		_open_coc2_4_pc2_cmd(root)
	)
	root.add_child(start_btn)

func _open_coc2_4_main_pc_cmd(root: Control) -> void:
	var existing = root.get_node_or_null("CMDWindow_COC2_4_MainPC")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "CMDWindow_COC2_4_MainPC"
	win.custom_minimum_size = Vector2(620, 380)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -310
	win.offset_top = -190
	win.offset_right = 310
	win.offset_bottom = 190

	var c_sb = StyleBoxFlat.new()
	c_sb.bg_color = Color(0.04, 0.05, 0.08, 0.98)
	c_sb.border_width_left = 2
	c_sb.border_width_right = 2
	c_sb.border_width_top = 2
	c_sb.border_width_bottom = 2
	c_sb.border_color = Color(0.2, 0.4, 0.6, 0.9)
	c_sb.corner_radius_top_left = 8
	c_sb.corner_radius_top_right = 8
	c_sb.corner_radius_bottom_left = 8
	c_sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", c_sb)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 28
	var t_lbl = Label.new()
	t_lbl.text = " Command Prompt (PC_Main Administrator) "
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(func(): win.queue_free())
	title_bar.add_child(close_btn)
	vbox.add_child(title_bar)

	vbox.add_child(HSeparator.new())

	var console_out = TextEdit.new()
	console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_out.editable = false
	console_out.text = "WaysOS Command Processor [Version 10.0.19045.3803]\n(c) Ways Corporation. All rights reserved.\n\nC:\\Users\\Administrator>"
	console_out.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vbox.add_child(console_out)

	var verify_bar = HBoxContainer.new()
	verify_bar.name = "VerifyBar"
	verify_bar.custom_minimum_size.y = 36
	verify_bar.alignment = BoxContainer.ALIGNMENT_END

	var verify_btn = Button.new()
	verify_btn.name = "CompleteVerifyBtn"
	verify_btn.text = " [Complete Verification] "
	verify_btn.custom_minimum_size = Vector2(180, 32)
	verify_btn.visible = false
	verify_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var v_sb = StyleBoxFlat.new()
	v_sb.bg_color = Color(0.12, 0.45, 0.25, 0.95)
	v_sb.corner_radius_top_left = 6
	v_sb.corner_radius_top_right = 6
	v_sb.corner_radius_bottom_left = 6
	v_sb.corner_radius_bottom_right = 6
	verify_btn.add_theme_stylebox_override("normal", v_sb)
	verify_btn.add_theme_color_override("font_color", Color(0.9, 1.0, 0.9))
	verify_bar.add_child(verify_btn)
	vbox.add_child(verify_bar)

	var cmd_hbox = HBoxContainer.new()
	var prompt_lbl = Label.new()
	prompt_lbl.text = "C:\\Users\\Administrator> "
	cmd_hbox.add_child(prompt_lbl)

	var cmd_input = LineEdit.new()
	cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_hbox.add_child(cmd_input)
	vbox.add_child(cmd_hbox)

	verify_btn.pressed.connect(func():
		win.queue_free()
		_check_coc2_4_completion()
	)

	cmd_input.text_submitted.connect(func(text: String):
		var cmd = text.strip_edges()
		var norm_cmd = cmd.to_lower().replace(" ", "")
		cmd_input.clear()
		console_out.text += cmd + "\n"

		if norm_cmd in ["ipconfig/all", "ipconfig", "ipconfigall"]:
			_coc2_4_main_pc_ipconfig_done = true
			_coc2_4_tasks_status[1] = true
			_update_task_tracker_coc2_4()
			_refresh_checklist_items_unified_active()
			console_out.text += "\nEthernet adapter Ethernet:\n   Connection-specific DNS Suffix  . : ways.local\n   IPv4 Address. . . . . . . . . . . : 192.168.0.100\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.0.1\n\nC:\\Users\\Administrator>"

		elif norm_cmd.begins_with("ping"):
			var target = cmd.replace("ping", "").strip_edges()
			if target == "192.168.0.1":
				_coc2_4_main_pc_ping_gw_done = true
				_coc2_4_tasks_status[2] = true
				_update_task_tracker_coc2_4()
				_refresh_checklist_items_unified_active()
				console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
			elif target == "192.168.0.101":
				_coc2_4_main_pc_ping_pc2_done = true
				_coc2_4_tasks_status[3] = true
				_update_task_tracker_coc2_4()
				_refresh_checklist_items_unified_active()
				console_out.text += "\nPinging 192.168.0.101 with 32 bytes of data:\nReply from 192.168.0.101: bytes=32 time<1ms TTL=64\nReply from 192.168.0.101: bytes=32 time<1ms TTL=64\nReply from 192.168.0.101: bytes=32 time<1ms TTL=64\nReply from 192.168.0.101: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.101:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
			else:
				console_out.text += "\nPinging %s with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\nC:\\Users\\Administrator>" % [target, target]
		else:
			console_out.text += "'%s' is not recognized as an internal or external command.\n\nC:\\Users\\Administrator>" % cmd

		var all_tasks_done = true
		for s in _coc2_4_tasks_status:
			if not s:
				all_tasks_done = false
				break
		if all_tasks_done:
			verify_btn.visible = true
			cmd_input.editable = false
			get_tree().create_timer(3.0).timeout.connect(func():
				if not _is_coc2_4_completed:
					if is_instance_valid(win): win.queue_free()
					_show_coc2_4_completion_modal()
			)
	)

func _open_coc2_4_pc2_cmd(root: Control) -> void:
	var existing = root.get_node_or_null("CMDWindow_COC2_4_PC2")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "CMDWindow_COC2_4_PC2"
	win.custom_minimum_size = Vector2(620, 380)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -310
	win.offset_top = -190
	win.offset_right = 310
	win.offset_bottom = 190

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.98)
	sb.border_width_left = 2
	sb.border_width_right = 2
	sb.border_width_top = 2
	sb.border_width_bottom = 2
	sb.border_color = Color(0.3, 0.4, 0.6, 0.9)
	sb.corner_radius_top_left = 8
	sb.corner_radius_top_right = 8
	sb.corner_radius_bottom_left = 8
	sb.corner_radius_bottom_right = 8
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 12)
	win.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title_bar = HBoxContainer.new()
	title_bar.custom_minimum_size.y = 28
	var t_lbl = Label.new()
	t_lbl.text = " Command Prompt (PC_2 Administrator) "
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_bar.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.custom_minimum_size = Vector2(28, 24)
	close_btn.pressed.connect(func(): win.queue_free())
	title_bar.add_child(close_btn)
	vbox.add_child(title_bar)

	vbox.add_child(HSeparator.new())

	var console_out = TextEdit.new()
	console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_out.editable = false
	console_out.text = "WaysOS Command Processor [Version 10.0.19045.3803]\n(c) Ways Corporation. All rights reserved.\n\nC:\\Users\\Administrator>"
	console_out.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vbox.add_child(console_out)

	var verify_bar = HBoxContainer.new()
	verify_bar.name = "VerifyBar"
	verify_bar.custom_minimum_size.y = 36
	verify_bar.alignment = BoxContainer.ALIGNMENT_END

	var verify_btn = Button.new()
	verify_btn.name = "CompleteVerifyBtn"
	verify_btn.text = " [Complete Verification] "
	verify_btn.custom_minimum_size = Vector2(180, 32)
	verify_btn.visible = false
	verify_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var v_sb = StyleBoxFlat.new()
	v_sb.bg_color = Color(0.12, 0.45, 0.25, 0.95)
	v_sb.corner_radius_top_left = 6
	v_sb.corner_radius_top_right = 6
	v_sb.corner_radius_bottom_left = 6
	v_sb.corner_radius_bottom_right = 6
	verify_btn.add_theme_stylebox_override("normal", v_sb)
	verify_btn.add_theme_color_override("font_color", Color(0.9, 1.0, 0.9))
	verify_bar.add_child(verify_btn)
	vbox.add_child(verify_bar)

	var cmd_hbox = HBoxContainer.new()
	var prompt_lbl = Label.new()
	prompt_lbl.text = "C:\\Users\\Administrator> "
	cmd_hbox.add_child(prompt_lbl)

	var cmd_input = LineEdit.new()
	cmd_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_hbox.add_child(cmd_input)
	vbox.add_child(cmd_hbox)

	verify_btn.pressed.connect(func():
		win.queue_free()
		_check_coc2_4_completion()
	)

	cmd_input.text_submitted.connect(func(text: String):
		var cmd = text.strip_edges()
		var norm_cmd = cmd.to_lower().replace(" ", "")
		cmd_input.clear()
		console_out.text += cmd + "\n"

		if norm_cmd in ["ipconfig/all", "ipconfig", "ipconfigall"]:
			_coc2_4_pc2_ipconfig_done = true
			_coc2_4_tasks_status[5] = true
			_update_task_tracker_coc2_4()
			_refresh_checklist_items_unified_active()
			console_out.text += "\nWireless LAN adapter Wi-Fi:\n   Connection-specific DNS Suffix  . : ways.local\n   IPv4 Address. . . . . . . . . . . : 192.168.0.101\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.0.1\n\nC:\\Users\\Administrator>"

		elif norm_cmd.begins_with("ping"):
			var target = cmd.replace("ping", "").strip_edges()
			if target == "192.168.0.1":
				_coc2_4_pc2_ping_gw_done = true
				_coc2_4_tasks_status[6] = true
				_update_task_tracker_coc2_4()
				_refresh_checklist_items_unified_active()
				console_out.text += "\nPinging 192.168.0.1 with 32 bytes of data:\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\nReply from 192.168.0.1: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.1:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
			elif target == "192.168.0.100":
				_coc2_4_pc2_ping_pcmain_done = true
				_coc2_4_tasks_status[7] = true
				_update_task_tracker_coc2_4()
				_refresh_checklist_items_unified_active()
				console_out.text += "\nPinging 192.168.0.100 with 32 bytes of data:\nReply from 192.168.0.100: bytes=32 time<1ms TTL=64\nReply from 192.168.0.100: bytes=32 time<1ms TTL=64\nReply from 192.168.0.100: bytes=32 time<1ms TTL=64\nReply from 192.168.0.100: bytes=32 time<1ms TTL=64\n\nPing statistics for 192.168.0.100:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\nC:\\Users\\Administrator>"
			else:
				console_out.text += "\nPinging %s with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\nC:\\Users\\Administrator>" % [target, target]
		else:
			console_out.text += "'%s' is not recognized as an internal or external command.\n\nC:\\Users\\Administrator>" % cmd

		var all_tasks_done = true
		for s in _coc2_4_tasks_status:
			if not s:
				all_tasks_done = false
				break
		if all_tasks_done:
			verify_btn.visible = true
			cmd_input.editable = false
			get_tree().create_timer(3.0).timeout.connect(func():
				if not _is_coc2_4_completed:
					if is_instance_valid(win): win.queue_free()
					_show_coc2_4_completion_modal()
			)
	)

func _check_coc2_4_completion() -> bool:
	for s in _coc2_4_tasks_status:
		if not s:
			return false
	_show_coc2_4_completion_modal()
	return true

func _show_coc2_4_completion_modal() -> void:
	if _is_coc2_4_completed:
		return
	_is_coc2_4_completed = true
	Global.update_quest_progress(24, 100.0)

	# Close monitor overlay if open
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()
		_monitor_overlay = null
		pc2_monitor_overlay = null

	# Close any open windows
	var cmd_w1 = find_child("CMDWindow_COC2_4_MainPC", true, false)
	if cmd_w1: cmd_w1.queue_free()
	var cmd_w2 = find_child("CMDWindow_COC2_4_PC2", true, false)
	if cmd_w2: cmd_w2.queue_free()

	# Hide entire 3D UI layer so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
		if pause_btn is BaseButton:
			pause_btn.disabled = true

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Clean up Task Progress Tracker layer
	var tracker_layer = get_node_or_null("COC2_4_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC2_4_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC2_4_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 2.3 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
	ws.border_width_left = 2
	ws.border_width_right = 2
	ws.border_width_top = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.3, 0.9, 0.4, 0.9)
	ws.corner_radius_top_left = 12
	ws.corner_radius_top_right = 12
	ws.corner_radius_bottom_left = 12
	ws.corner_radius_bottom_right = 12
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 12
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 2.4 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Test Network Connectivity\nStatus: SUCCESS!\n\nFull end-to-end network verification completed. Verified PC_Main (192.168.0.100) and PC_2 (192.168.0.101) connectivity to Gateway (192.168.0.1) and cross-pinging with 0% loss."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(140, 36)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

# ==============================================================================
# COC 3.1 — SET STATIC IP ADDRESS ON PC 1 IMPLEMENTATION
# ==============================================================================

func _setup_coc3_1_environment() -> void:
	_coc3_1_tasks_status = [false, false, false, false, false, false, false, false]
	_is_coc3_1_completed = false
	_coc3_1_pc1_ipconfig_done = false
	_coc3_1_pc1_ping_done = false
	_coc3_1_ncpa_opened = false
	_coc3_1_ip = ""
	_coc3_1_subnet = ""
	_coc3_1_gateway = ""
	_coc3_1_dns = ""
	ups_main_power_on = false
	ups1_power_on = false
	server_switch_power_on = false
	Global.is_pc_power_on = false
	pc1_power_on = false
	pc1_has_booted = false
	_main_pc_has_booted = false
	_set_ups_power(1, false)
	_set_pc_power(1, false)

	# Initial UPS 1 and PC 1 light states: UPS 1 shows Yellow light, PC 1 indicator is OFF
	var init_ups = get_node_or_null("UPS1")
	if not init_ups: init_ups = find_child("UPS1", true, false)
	if init_ups:
		var yellow_node = _find_node_recursive(init_ups, "LIGHT_YELLOW_UPS1")
		var green_node = _find_node_recursive(init_ups, "LIGHT_GREEN_UPS1")
		if yellow_node: yellow_node.visible = true
		if green_node: green_node.visible = false

	var init_pc1 = get_node_or_null("pc_1")
	if not init_pc1: init_pc1 = find_child("pc_1", true, false)
	if init_pc1:
		var indicator = _find_node_recursive(init_pc1, "PC_1_LIGHT_INDECATOR")
		if indicator: indicator.visible = false

	# 1. Initial Cable State: Hide PC1 and PC2 RJ45 cables and corresponding mesh objects
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", false)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", false)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", false)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", false)

	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = false
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = false

	connected_cable_pc1 = false
	inserted_switch_pc1 = false
	connected_pc1_side = false

	# Auto-equip RJ45 cable in player hand immediately for COC 3.1
	selected_lan_cable_type = "straight"
	is_holding_lan_cable = true
	get_tree().create_timer(0.1).timeout.connect(func():
		if _held_lan_cable_mesh:
			_held_lan_cable_mesh.visible = true
	)

	# Clean any old checklist panel or button from UI (remove left-side task progress)
	var ui_node = get_node_or_null("UI")
	if ui_node:
		var p = ui_node.get_node_or_null("Panel")
		if p: p.visible = false
		var sc = ui_node.get_node_or_null("ScrollContainer")
		if sc: sc.visible = false
		var old_panel = ui_node.get_node_or_null("ChecklistOverlayPanel")
		if old_panel: old_panel.queue_free()
		var old_btn = ui_node.get_node_or_null("ChecklistButton")
		if old_btn: old_btn.queue_free()
		for c in ui_node.get_children():
			if c.name in ["ChecklistOverlayPanel", "ChecklistButton", "Panel", "ScrollContainer"]:
				c.visible = false
				if c.name in ["ChecklistOverlayPanel", "ChecklistButton"]:
					c.queue_free()

	# Create modern Task Progress Tracker UI (CanvasLayer layer = 95)
	_create_task_tracker_ui_coc3_1()

	# Start blinking PC 1 in blue
	_start_coc3_1_pc1_flashing()

func _setup_coc3_2_environment() -> void:
	_coc3_2_tasks_status = [false, false, false, false, false]
	_coc3_2_logged_in_as_admin = false
	_is_coc3_2_completed = false
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = true
	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	Global.pc1_ip = "192.168.2.2"
	Global.pc1_subnet = "255.255.255.0"
	Global.pc1_gateway = "192.168.2.1"
	Global.pc1_dns = "192.168.2.2"
	Global.pc1_network_configured = true
	Global.pc1_ad_ds_installed = false
	Global.pc1_domain_controller_promoted = false

	# Show connected cables
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true

	# Clean any old checklist panel or button from UI (remove left-side task progress)
	var ui_node = get_node_or_null("UI")
	if ui_node:
		var p = ui_node.get_node_or_null("Panel")
		if p: p.visible = false
		var sc = ui_node.get_node_or_null("ScrollContainer")
		if sc: sc.visible = false
		var old_panel = ui_node.get_node_or_null("ChecklistOverlayPanel")
		if old_panel: old_panel.queue_free()
		var old_btn = ui_node.get_node_or_null("ChecklistButton")
		if old_btn: old_btn.queue_free()
		for c in ui_node.get_children():
			if c.name in ["ChecklistOverlayPanel", "ChecklistButton", "Panel", "ScrollContainer"]:
				c.visible = false
				if c.name in ["ChecklistOverlayPanel", "ChecklistButton"]:
					c.queue_free()

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair:
		crosshair = find_child("Crosshair", true, false)
	if crosshair:
		crosshair.visible = false

	# Create modern Task Progress Tracker UI (CanvasLayer layer = 95)
	_create_task_tracker_ui_coc3_2()

	# Direct WayOS PC 1 Monitor Launch for COC 3.2
	_main_pc_has_booted = true
	get_tree().create_timer(0.05).timeout.connect(func():
		_launch_coc3_2_pc1_monitor_ui()
	)

func _setup_coc3_3_environment() -> void:
	_coc3_3_tasks_status = [false, false, false, false, false]
	_coc3_3_opened_from_tools = false
	Global.pc1_ad_users.clear()
	_is_coc3_3_completed = false
	pc1_has_booted = false
	_main_pc_has_booted = false
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = true
	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	Global.pc1_ip = "192.168.2.2"
	Global.pc1_subnet = "255.255.255.0"
	Global.pc1_gateway = "192.168.2.1"
	Global.pc1_dns = "192.168.2.2"
	Global.pc1_network_configured = true
	Global.pc1_ad_ds_installed = true
	Global.pc1_domain_controller_promoted = true
	Global.pc1_domain_name = "circuit.local"

	# Show connected cables
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true

	# Clean up any existing task trackers / overlays
	var tracker_layer = get_node_or_null("COC3_3_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	var ui_node = get_node_or_null("UI")
	if ui_node:
		var old_panel = ui_node.get_node_or_null("ChecklistOverlayPanel")
		if old_panel: old_panel.queue_free()

	# Create modern Task Progress Tracker UI (CanvasLayer layer = 105)
	_create_task_tracker_ui_coc3_3()

	# Launch WayOS PC 1 Monitor UI with authentic boot, loading & welcome sequence for COC 3.3
	get_tree().create_timer(0.05).timeout.connect(func():
		_launch_coc3_3_pc1_monitor_ui()
	)

func _setup_coc3_4_environment() -> void:
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = true
	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	Global.pc1_ip = "192.168.2.2"
	Global.pc1_subnet = "255.255.255.0"
	Global.pc1_gateway = "192.168.2.1"
	Global.pc1_dns = "192.168.2.2"
	Global.pc1_network_configured = true
	Global.pc1_ad_ds_installed = true
	Global.pc1_domain_controller_promoted = true
	Global.pc1_domain_name = "circuit.local"
	Global.pc1_dhcp_installed = true
	Global.pc1_dhcp_authorized = true
	Global.pc1_dhcp_scope_configured = false
	Global.pc1_dhcp_scope_activated = false

	# Show connected cables
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true

	# Direct WayOS PC 1 Monitor Launch logged in as CIRCUIT\Administrator
	_main_pc_has_booted = true
	get_tree().create_timer(0.05).timeout.connect(func():
		_start_pc1_screen_sequence()
		_advance_pc1_screen_to_main()
	)

func _setup_coc3_5_environment() -> void:
	# Initial power state for COC 3.5:
	# Server Switch = ON, UPS 1 (UPS_Main) = ON, PC 1 = ON
	# UPS 2 = OFF, PC 2 = OFF
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = true # PC 1 power
	pc1_power_on = true
	_set_pc_power(1, true)
	_set_pc_power(2, false) # PC 2 initially OFF
	ups_pc2_power_on = false # UPS 2 initially OFF
	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	Global.pc1_ip = "192.168.2.2"
	Global.pc1_subnet = "255.255.255.0"
	Global.pc1_gateway = "192.168.2.1"
	Global.pc1_dns = "192.168.2.2"
	Global.pc1_network_configured = true
	Global.pc1_ad_ds_installed = true
	Global.pc1_domain_controller_promoted = true
	Global.pc1_domain_name = "circuit.local"
	Global.pc1_dhcp_installed = true
	Global.pc1_dhcp_authorized = true
	Global.pc1_dhcp_scope_configured = true
	Global.pc1_dhcp_scope_activated = true

	# Ensure student1 user exists in Global.pc1_ad_users
	var has_student1 = false
	for u in Global.pc1_ad_users:
		if u.get("logon", "").strip_edges().to_lower() == "student1":
			has_student1 = true
			break
	if not has_student1:
		Global.pc1_ad_users.append({
			"name": "Student",
			"logon": "student1",
			"password": "Password123",
			"email": "student1@circuit.local"
		})

	# 3D Room setup: PC1 cable connected, PC2 cable initially disconnected
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", false)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", false)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = false

	connected_cable_pc2 = false
	inserted_switch_pc2 = false
	connected_pc2_side = false
	ups_pc2_power_on = false

	# Auto-equip RJ45 cable in player hand for PC 2
	selected_lan_cable_type = "straight"
	is_holding_lan_cable = true
	_setup_held_lan_cable_model()
	get_tree().create_timer(0.1).timeout.connect(func():
		if not _held_lan_cable_mesh:
			_setup_held_lan_cable_model()
		if _held_lan_cable_mesh:
			_held_lan_cable_mesh.visible = true
	)

func _check_coc3_5_task2_hook() -> void:
	if is_coc3_5 and not _coc3_5_tasks_status[1]:
		_coc3_5_tasks_status[1] = true
		_refresh_checklist_items_unified_active()

func _check_coc3_5_task3_hook(domain_name: String) -> void:
	if is_coc3_5 and not _coc3_5_tasks_status[2]:
		if domain_name.strip_edges().to_lower() == "circuit.local":
			_coc3_5_tasks_status[2] = true
			_refresh_checklist_items_unified_active()

func _check_coc3_5_task4_hook(username: String, password: String) -> void:
	if is_coc3_5 and not _coc3_5_tasks_status[3]:
		var un = username.strip_edges().to_lower()
		if (un == "administrator" or un == "circuit\\administrator") and (password == "Password123" or password == "P@ssword123"):
			_coc3_5_tasks_status[3] = true
			_refresh_checklist_items_unified_active()

func _check_coc3_5_task5_hook(username: String, password: String) -> void:
	if is_coc3_5 and not _coc3_5_tasks_status[4]:
		var un = username.strip_edges().to_lower()
		if (un == "student1" or un == "circuit\\student1" or un == "student") and (password == "Password123" or password == "P@ssword123"):
			_coc3_5_tasks_status[4] = true
			_refresh_checklist_items_unified_active()
			get_tree().create_timer(2.0).timeout.connect(func():
				if is_coc3_5:
					var root = null
					if _monitor_overlay and is_instance_valid(_monitor_overlay):
						root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
					if not root and pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
						root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
					_show_coc3_5_completion_modal(root)
			)

func _check_coc3_4_task1_hook() -> void:
	if is_coc3_4 and not _coc3_4_tasks_status[0]:
		_coc3_4_tasks_status[0] = true
		_refresh_checklist_items_unified_active()

func _check_coc3_4_task2_hook(scope_name: String) -> void:
	if is_coc3_4 and not _coc3_4_tasks_status[1]:
		if scope_name.strip_edges().to_lower() == "scope1":
			_coc3_4_tasks_status[1] = true
			_refresh_checklist_items_unified_active()

func _check_coc3_4_task3_hook(start_ip: String, end_ip: String, _prefix: String, subnet: String) -> void:
	if is_coc3_4 and not _coc3_4_tasks_status[2]:
		if start_ip == "192.168.2.10" and end_ip == "192.168.2.50" and subnet == "255.255.255.0":
			_coc3_4_tasks_status[2] = true
			_refresh_checklist_items_unified_active()

func _check_coc3_4_task4_hook(gateway: String, domain: String, dns_list: Array) -> void:
	if is_coc3_4 and not _coc3_4_tasks_status[3]:
		var has_dns = ("192.168.2.2" in dns_list) or (Global.pc1_dns == "192.168.2.2")
		if gateway == "192.168.2.1" and domain.to_lower() == "circuit.local" and has_dns:
			_coc3_4_tasks_status[3] = true
			_refresh_checklist_items_unified_active()

func _check_coc3_4_task5_hook(activate_now: bool) -> void:
	if is_coc3_4 and not _coc3_4_tasks_status[4]:
		if activate_now:
			Global.pc1_dhcp_scope_configured = true
			Global.pc1_dhcp_scope_activated = true
			_coc3_4_tasks_status[4] = true
			_refresh_checklist_items_unified_active()
			get_tree().create_timer(2.0).timeout.connect(func():
				if is_coc3_4:
					var root = null
					if _monitor_overlay and is_instance_valid(_monitor_overlay):
						root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
					if not root and pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
						root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
					_show_coc3_4_completion_modal(root)
			)

func _check_coc3_2_task1_hook() -> void:
	if is_coc3_2 and not _coc3_2_tasks_status[0]:
		_coc3_2_tasks_status[0] = true
		_update_task_tracker_coc3_2()
		_refresh_checklist_items_unified_active()

func _check_coc3_2_task2_hook() -> void:
	if is_coc3_2 and not _coc3_2_tasks_status[1] and Global.pc1_ad_ds_installed:
		_coc3_2_tasks_status[1] = true
		_update_task_tracker_coc3_2()
		_refresh_checklist_items_unified_active()

func _check_coc3_2_task3_hook(domain_name: String) -> void:
	if is_coc3_2 and not _coc3_2_tasks_status[2] and domain_name.strip_edges().to_lower() == "circuit.local":
		_coc3_2_tasks_status[2] = true
		_update_task_tracker_coc3_2()
		_refresh_checklist_items_unified_active()

func _check_coc3_2_task4_hook() -> void:
	if is_coc3_2 and not _coc3_2_tasks_status[3]:
		_coc3_2_tasks_status[3] = true
		_update_task_tracker_coc3_2()
		_refresh_checklist_items_unified_active()

func _check_coc3_2_task5_hook() -> void:
	if not is_coc3_2:
		return
	if _coc3_2_tasks_status[4]:
		return
	# Strictly gate: Must be promoted, logged into CIRCUIT\Administrator post-reboot,
	# and Server Manager must be open and visible to view the configured AD DS tile.
	if not Global.pc1_domain_controller_promoted:
		return
	if not _coc3_2_logged_in_as_admin:
		return
	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window) or not pc1_server_manager_window.visible:
		return

	_coc3_2_tasks_status[4] = true
	_update_task_tracker_coc3_2()
	_refresh_checklist_items_unified_active()
	get_tree().create_timer(3.0).timeout.connect(func():
		if is_coc3_2:
			var root = null
			if _monitor_overlay and is_instance_valid(_monitor_overlay):
				root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
			if not root and pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
				root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
			_show_coc3_2_completion_modal(root)
	)

func _check_coc3_3_task1_hook() -> void:
	if is_coc3_3:
		if _coc3_3_opened_from_tools:
			_coc3_3_tasks_status[0] = true
		_update_task_tracker_coc3_3()
		_refresh_checklist_items_unified_active()

func _check_coc3_3_task2_hook() -> void:
	if is_coc3_3:
		_coc3_3_tasks_status[0] = true
		_coc3_3_tasks_status[1] = true
		_update_task_tracker_coc3_3()
		_refresh_checklist_items_unified_active()

func _check_coc3_3_task3_hook(first_name: String, logon_name: String) -> void:
	if is_coc3_3:
		if logon_name.strip_edges().to_lower() == "student1":
			_coc3_3_tasks_status[0] = true
			_coc3_3_tasks_status[1] = true
			_coc3_3_tasks_status[2] = true
		_update_task_tracker_coc3_3()
		_refresh_checklist_items_unified_active()

func _check_coc3_3_task4_hook(pw1: String, pw2: String, must_change: bool, never_expires: bool) -> void:
	if is_coc3_3:
		if pw1 == "Password123" and pw2 == "Password123" and not must_change and never_expires:
			_coc3_3_tasks_status[0] = true
			_coc3_3_tasks_status[1] = true
			_coc3_3_tasks_status[2] = true
			_coc3_3_tasks_status[3] = true
		_update_task_tracker_coc3_3()
		_refresh_checklist_items_unified_active()

func _check_coc3_3_task5_hook() -> void:
	if is_coc3_3:
		var has_student1 = false
		for u in Global.pc1_ad_users:
			if u.get("logon", "").strip_edges().to_lower() == "student1":
				has_student1 = true
				break
		if has_student1:
			_coc3_3_tasks_status[0] = true
			_coc3_3_tasks_status[1] = true
			_coc3_3_tasks_status[2] = true
			_coc3_3_tasks_status[3] = true
			_coc3_3_tasks_status[4] = true
			_update_task_tracker_coc3_3()
			_refresh_checklist_items_unified_active()
			get_tree().create_timer(1.2).timeout.connect(func():
				if is_coc3_3 and not _is_coc3_3_completed:
					_show_coc3_3_completion_modal()
			)
		else:
			_update_task_tracker_coc3_3()
			_refresh_checklist_items_unified_active()

# ------------------------------------------------------------------------------
# COC 3.1 FLASHING & TASK TRACKER SYSTEM
# ------------------------------------------------------------------------------

func _set_coc3_1_material_overlay(node: Node, mat: Material) -> void:
	if not node: return
	if node is MeshInstance3D:
		var mesh_inst = node as MeshInstance3D
		mesh_inst.material_overlay = mat
	for child in node.get_children():
		_set_coc3_1_material_overlay(child, mat)

func _start_coc3_1_pc1_flashing() -> void:
	if not is_coc3_1 or _is_coc3_1_completed:
		return
	var pc1_node = get_node_or_null("pc_1")
	if not pc1_node:
		pc1_node = find_child("pc_1", true, false)
	if not pc1_node:
		call_deferred("_start_coc3_1_pc1_flashing")
		return

	_stop_coc3_1_pc1_flashing()

	_coc3_1_pc1_material = StandardMaterial3D.new()
	_coc3_1_pc1_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc3_1_pc1_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc3_1_pc1_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc3_1_pc1_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc3_1_pc1_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc3_1_material_overlay(pc1_node, _coc3_1_pc1_material)

	var pc1_light = OmniLight3D.new()
	pc1_light.name = "Coc3_1_PC1Light"
	pc1_light.light_color = Color(0.15, 0.55, 1.0)
	pc1_light.light_energy = 0.1
	pc1_light.omni_range = 3.5
	pc1_light.position = Vector3(0, 0.5, 0)
	pc1_node.add_child(pc1_light)

	_coc3_1_pc1_flashing_tween = create_tween().set_loops()
	_coc3_1_pc1_flashing_tween.tween_property(_coc3_1_pc1_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_pc1_flashing_tween.parallel().tween_property(pc1_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc3_1_pc1_flashing_tween.tween_property(_coc3_1_pc1_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_pc1_flashing_tween.parallel().tween_property(pc1_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc3_1_pc1_flashing() -> void:
	if _coc3_1_pc1_flashing_tween and _coc3_1_pc1_flashing_tween.is_valid():
		_coc3_1_pc1_flashing_tween.kill()
		_coc3_1_pc1_flashing_tween = null
	var pc1_node = get_node_or_null("pc_1")
	if not pc1_node:
		pc1_node = find_child("pc_1", true, false)
	if pc1_node:
		var light = pc1_node.get_node_or_null("Coc3_1_PC1Light")
		if light:
			light.queue_free()
		_set_coc3_1_material_overlay(pc1_node, null)

func _start_coc3_1_switch_flashing() -> void:
	if not is_coc3_1 or _is_coc3_1_completed:
		return
	var switch_node = get_node_or_null("SERVER_SWITCH")
	if not switch_node:
		switch_node = find_child("SERVER_SWITCH", true, false)
	if not switch_node:
		call_deferred("_start_coc3_1_switch_flashing")
		return

	_stop_coc3_1_switch_flashing()

	_coc3_1_switch_material = StandardMaterial3D.new()
	_coc3_1_switch_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc3_1_switch_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc3_1_switch_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc3_1_switch_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc3_1_switch_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc3_1_material_overlay(switch_node, _coc3_1_switch_material)

	var switch_light = OmniLight3D.new()
	switch_light.name = "Coc3_1_SwitchLight"
	switch_light.light_color = Color(0.15, 0.55, 1.0)
	switch_light.light_energy = 0.1
	switch_light.omni_range = 3.5
	switch_light.position = Vector3(0, 0.3, 0)
	switch_node.add_child(switch_light)

	_coc3_1_switch_flashing_tween = create_tween().set_loops()
	_coc3_1_switch_flashing_tween.tween_property(_coc3_1_switch_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_switch_flashing_tween.parallel().tween_property(switch_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc3_1_switch_flashing_tween.tween_property(_coc3_1_switch_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_switch_flashing_tween.parallel().tween_property(switch_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc3_1_switch_flashing() -> void:
	if _coc3_1_switch_flashing_tween and _coc3_1_switch_flashing_tween.is_valid():
		_coc3_1_switch_flashing_tween.kill()
		_coc3_1_switch_flashing_tween = null
	var switch_node = get_node_or_null("SERVER_SWITCH")
	if not switch_node:
		switch_node = find_child("SERVER_SWITCH", true, false)
	if switch_node:
		var light = switch_node.get_node_or_null("Coc3_1_SwitchLight")
		if light:
			light.queue_free()
		_set_coc3_1_material_overlay(switch_node, null)

func _start_coc3_1_ups1_flashing() -> void:
	if not is_coc3_1 or _is_coc3_1_completed:
		return
	var ups_node = get_node_or_null("UPS1")
	if not ups_node:
		ups_node = find_child("UPS1", true, false)
	if not ups_node:
		call_deferred("_start_coc3_1_ups1_flashing")
		return

	_stop_coc3_1_ups1_flashing()

	_coc3_1_ups1_material = StandardMaterial3D.new()
	_coc3_1_ups1_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_coc3_1_ups1_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_coc3_1_ups1_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_coc3_1_ups1_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	_coc3_1_ups1_material.albedo_color = Color(0.12, 0.45, 1.0, 0.05)

	_set_coc3_1_material_overlay(ups_node, _coc3_1_ups1_material)

	var ups_light = OmniLight3D.new()
	ups_light.name = "Coc3_1_UPS1Light"
	ups_light.light_color = Color(0.15, 0.55, 1.0)
	ups_light.light_energy = 0.1
	ups_light.omni_range = 3.5
	ups_light.position = Vector3(0, 0.3, 0)
	ups_node.add_child(ups_light)

	_coc3_1_ups1_flashing_tween = create_tween().set_loops()
	_coc3_1_ups1_flashing_tween.tween_property(_coc3_1_ups1_material, "albedo_color", Color(0.2, 0.65, 1.0, 0.45), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_ups1_flashing_tween.parallel().tween_property(ups_light, "light_energy", 0.65, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	_coc3_1_ups1_flashing_tween.tween_property(_coc3_1_ups1_material, "albedo_color", Color(0.1, 0.4, 1.0, 0.04), 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_coc3_1_ups1_flashing_tween.parallel().tween_property(ups_light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _stop_coc3_1_ups1_flashing() -> void:
	if _coc3_1_ups1_flashing_tween and _coc3_1_ups1_flashing_tween.is_valid():
		_coc3_1_ups1_flashing_tween.kill()
		_coc3_1_ups1_flashing_tween = null
	var ups_node = get_node_or_null("UPS1")
	if not ups_node:
		ups_node = find_child("UPS1", true, false)
	if ups_node:
		var light = ups_node.get_node_or_null("Coc3_1_UPS1Light")
		if light:
			light.queue_free()
		_set_coc3_1_material_overlay(ups_node, null)

func _create_task_tracker_ui_coc3_1() -> void:
	if _is_coc3_1_completed:
		return
	var tracker_layer = get_node_or_null("COC3_1_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC3_1_TaskTrackerLayer"
		tracker_layer.layer = 95
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_top = 6
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 3)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 3.1"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var task_names = [
		"Connect LAN Cable to PC 1",
		"Connect LAN Cable to Server Switch",
		"Turn on Server Switch",
		"Turn on UPS 1",
		"Turn on PC 1",
		"Open Network Connections (ncpa.cpl)",
		"Assign Static IP (192.168.2.2)",
		"Verify in CMD (ipconfig & ping)"
	]

	_task_step_labels.clear()
	for i in range(task_names.size()):
		var t = task_names[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 6)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(20, 20)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(3)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 12)
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var step_lbl = Label.new()
		step_lbl.name = "Task%d" % (i + 1)
		step_lbl.text = t
		step_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step_lbl.add_theme_font_size_override("font_size", 11)
		step_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(step_lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(step_lbl)

	_update_task_tracker_coc3_1()

func _update_task_tracker_coc3_1() -> void:
	if _is_coc3_1_completed:
		return
	var tracker_layer = get_node_or_null("COC3_1_TaskTrackerLayer") as CanvasLayer
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc3_1()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Connect LAN Cable to PC 1",
		"Connect LAN Cable to Server Switch",
		"Turn on Server Switch",
		"Turn on UPS 1",
		"Turn on PC 1",
		"Open Network Connections (ncpa.cpl)",
		"Assign Static IP (192.168.2.2)",
		"Verify in CMD (ipconfig & ping)"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc3_1_tasks_status[i] if i < _coc3_1_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _create_task_tracker_ui_coc3_2() -> void:
	if _is_coc3_2_completed:
		return
	var tracker_layer = get_node_or_null("COC3_2_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC3_2_TaskTrackerLayer"
		tracker_layer.layer = 105
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_top = 6
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 3)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 3.2"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var task_names = [
		"Open Server Manager & Add Roles Wizard",
		"Install Active Directory Domain Services (AD-DS)",
		"Configure New Forest Root Domain (circuit.local)",
		"Set DSRM Password & Complete Promotion",
		"Verify Domain Controller Installation"
	]

	_task_step_labels.clear()
	for i in range(task_names.size()):
		var t = task_names[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 6)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(20, 20)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(3)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 12)
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var step_lbl = Label.new()
		step_lbl.name = "Task%d" % (i + 1)
		step_lbl.text = t
		step_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step_lbl.add_theme_font_size_override("font_size", 11)
		step_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(step_lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(step_lbl)

	_update_task_tracker_coc3_2()

func _update_task_tracker_coc3_2() -> void:
	if _is_coc3_2_completed:
		return
	var tracker_layer = get_node_or_null("COC3_2_TaskTrackerLayer") as CanvasLayer
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc3_2()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Open Server Manager & Add Roles Wizard",
		"Install Active Directory Domain Services (AD-DS)",
		"Configure New Forest Root Domain (circuit.local)",
		"Set DSRM Password & Complete Promotion",
		"Verify Domain Controller Installation"
	]

	for i in range(task_names.size()):
		var lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		if lbl and lbl is Label:
			var hbox = lbl.get_parent() as HBoxContainer
			var icon_box = hbox.get_child(0) as PanelContainer if hbox else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null
			var ib_style = icon_box.get_theme_stylebox("panel") as StyleBoxFlat if icon_box else null

			var is_done = _coc3_2_tasks_status[i] if i < _coc3_2_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl: icon_lbl.text = "✓"
				if ib_style:
					ib_style.bg_color = Color(0.18, 0.25, 0.22, 0.9)
					ib_style.border_color = Color(0.3, 0.9, 0.4)
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl: icon_lbl.text = ""
				if ib_style:
					ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					ib_style.border_color = Color(0.4, 0.45, 0.5)
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))

	_update_task_tracker_position()

func _create_task_tracker_ui_coc3_3() -> void:
	if _is_coc3_3_completed:
		return
	var tracker_layer = get_node_or_null("COC3_3_TaskTrackerLayer") as CanvasLayer
	if not tracker_layer:
		tracker_layer = CanvasLayer.new()
		tracker_layer.name = "COC3_3_TaskTrackerLayer"
		tracker_layer.layer = 105
		add_child(tracker_layer)

	tracker_layer.show()

	var old = tracker_layer.get_node_or_null("TaskProgressTracker")
	if old:
		old.queue_free()

	var ui_node = get_node_or_null("UI")
	if ui_node and ui_node.has_node("TaskProgressTracker"):
		ui_node.get_node("TaskProgressTracker").queue_free()

	_task_tracker_panel = PanelContainer.new()
	_task_tracker_panel.name = "TaskProgressTracker"
	_task_tracker_panel.mouse_filter = Control.MOUSE_FILTER_PASS
	tracker_layer.add_child(_task_tracker_panel)
	_update_task_tracker_position()

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.95)
	style.border_color = Color(0.3, 0.4, 0.5, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 8
	style.content_margin_top = 6
	style.content_margin_right = 8
	style.content_margin_bottom = 6
	_task_tracker_panel.add_theme_stylebox_override("panel", style)

	_task_tracker_vbox = VBoxContainer.new()
	_task_tracker_vbox.name = "ChecklistVBox"
	_task_tracker_vbox.add_theme_constant_override("separation", 3)
	_task_tracker_panel.add_child(_task_tracker_vbox)

	var header = Label.new()
	header.text = "🎯 Task Progress — COC 3.3"
	header.add_theme_font_size_override("font_size", 12)
	header.add_theme_color_override("font_color", Color(1, 1, 1))
	_task_tracker_vbox.add_child(header)

	var task_names = [
		"Open Active Directory Users and Computers",
		"Navigate to Users Container (circuit.local)",
		"Create New User Account (student1)",
		"Set Password (Password123) & Set to Never Expire",
		"Complete Account Creation & Verify in ADUC"
	]

	_task_step_labels.clear()
	for i in range(task_names.size()):
		var t = task_names[i]
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 6)

		var icon_box = PanelContainer.new()
		icon_box.custom_minimum_size = Vector2(20, 20)
		var ib_style = StyleBoxFlat.new()
		ib_style.bg_color = Color(0.2, 0.22, 0.26, 0.9)
		ib_style.border_color = Color(0.4, 0.45, 0.5)
		ib_style.border_width_left = 1
		ib_style.border_width_top = 1
		ib_style.border_width_right = 1
		ib_style.border_width_bottom = 1
		ib_style.set_corner_radius_all(3)
		icon_box.add_theme_stylebox_override("panel", ib_style)

		var icon_lbl = Label.new()
		icon_lbl.name = "IconLabel"
		icon_lbl.text = ""
		icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		icon_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		icon_lbl.add_theme_font_size_override("font_size", 12)
		icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
		icon_box.add_child(icon_lbl)
		item_hbox.add_child(icon_box)

		var step_lbl = Label.new()
		step_lbl.name = "Task%d" % (i + 1)
		step_lbl.text = t
		step_lbl.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		step_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		step_lbl.add_theme_font_size_override("font_size", 11)
		step_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		item_hbox.add_child(step_lbl)

		_task_tracker_vbox.add_child(item_hbox)
		_task_step_labels.append(step_lbl)

	_update_task_tracker_coc3_3()

func _update_task_tracker_coc3_3() -> void:
	if _is_coc3_3_completed:
		return
	var tracker_layer = get_node_or_null("COC3_3_TaskTrackerLayer") as CanvasLayer
	if tracker_layer:
		tracker_layer.show()
	if not _task_tracker_panel or not is_instance_valid(_task_tracker_panel):
		_create_task_tracker_ui_coc3_3()
		return
	_task_tracker_panel.show()
	var vbox = _task_tracker_panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return

	var task_names = [
		"Open Active Directory Users and Computers",
		"Navigate to Users Container (circuit.local)",
		"Create New User Account (student1)",
		"Set Password (Password123) & Set to Never Expire",
		"Complete Account Creation & Verify in ADUC"
	]

	for i in range(task_names.size()):
		var lbl: Label = null
		if i < _task_step_labels.size() and is_instance_valid(_task_step_labels[i]):
			lbl = _task_step_labels[i]
		if not lbl:
			lbl = vbox.find_child("Task%d" % (i + 1), true, false) as Label
		var hbox: HBoxContainer = null
		if lbl and lbl is Label:
			hbox = lbl.get_parent() as HBoxContainer
		elif (i + 1) < vbox.get_child_count():
			hbox = vbox.get_child(i + 1) as HBoxContainer
			if hbox and hbox.get_child_count() >= 2:
				lbl = hbox.get_child(1) as Label
		if lbl and lbl is Label and hbox:
			var icon_box = hbox.get_child(0) as PanelContainer if hbox.get_child_count() > 0 else null
			var icon_lbl = icon_box.get_node_or_null("IconLabel") as Label if icon_box else null

			var is_done = _coc3_3_tasks_status[i] if i < _coc3_3_tasks_status.size() else false
			lbl.text = task_names[i]

			if is_done:
				if icon_lbl:
					icon_lbl.text = "✓"
					icon_lbl.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
					icon_lbl.queue_redraw()
				if icon_box:
					var done_sb = StyleBoxFlat.new()
					done_sb.bg_color = Color(0.18, 0.25, 0.22, 0.95)
					done_sb.border_color = Color(0.3, 0.9, 0.4)
					done_sb.set_border_width_all(1)
					done_sb.set_corner_radius_all(3)
					icon_box.add_theme_stylebox_override("panel", done_sb)
					icon_box.queue_redraw()
				lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			else:
				if icon_lbl:
					icon_lbl.text = ""
					icon_lbl.queue_redraw()
				if icon_box:
					var norm_sb = StyleBoxFlat.new()
					norm_sb.bg_color = Color(0.2, 0.22, 0.26, 0.9)
					norm_sb.border_color = Color(0.4, 0.45, 0.5)
					norm_sb.set_border_width_all(1)
					norm_sb.set_corner_radius_all(3)
					icon_box.add_theme_stylebox_override("panel", norm_sb)
					icon_box.queue_redraw()
				lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			lbl.queue_redraw()

	_update_task_tracker_position()

func _check_coc3_1_task1_completion() -> void:
	if connected_pc1_side and not _coc3_1_tasks_status[0]:
		_coc3_1_tasks_status[0] = true
		_stop_coc3_1_pc1_flashing()
		_start_coc3_1_switch_flashing()
	if inserted_switch_pc1 and not _coc3_1_tasks_status[1]:
		_coc3_1_tasks_status[1] = true
		_stop_coc3_1_switch_flashing()
	_update_task_tracker_coc3_1()
	_refresh_checklist_items_unified_active()

func _check_coc3_1_task2_hook() -> void:
	if is_coc3_1 and not _coc3_1_tasks_status[5]:
		_coc3_1_tasks_status[5] = true
		_coc3_1_ncpa_opened = true
		_update_task_tracker_coc3_1()
		_refresh_checklist_items_unified_active()

func _check_coc3_1_task3_hook(ip: String, sub: String, gw: String, dns: String) -> void:
	if is_coc3_1 and not _coc3_1_tasks_status[6]:
		_coc3_1_ip = ip
		_coc3_1_subnet = sub
		_coc3_1_gateway = gw
		_coc3_1_dns = dns
		if _coc3_1_ip == "192.168.2.2" and _coc3_1_subnet == "255.255.255.0" and _coc3_1_gateway == "192.168.2.1" and _coc3_1_dns == "192.168.2.2":
			_coc3_1_tasks_status[6] = true
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()

func _check_coc3_1_task4_hook() -> void:
	if is_coc3_1 and not _coc3_1_tasks_status[7]:
		_coc3_1_tasks_status[7] = true
		_update_task_tracker_coc3_1()
		_refresh_checklist_items_unified_active()
		get_tree().create_timer(3.0).timeout.connect(func():
			if is_coc3_1:
				var root = null
				if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
					root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
				if not root and _monitor_overlay and is_instance_valid(_monitor_overlay):
					root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
				_show_coc3_1_completion_modal(root)
		)

func _launch_coc3_1_pc1_monitor_ui() -> void:
	_start_coc3_1_pc1_screen_sequence()

func _launch_coc3_2_pc1_monitor_ui() -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair: crosshair = find_child("Crosshair", true, false)
	if crosshair: crosshair.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	pc1_monitor_overlay = CanvasLayer.new()
	pc1_monitor_overlay.layer = 90
	add_child(pc1_monitor_overlay)

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	pc1_monitor_overlay.add_child(root)

	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.anchor_right = 1.0
	screen_tex_rect.anchor_bottom = 1.0
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	pc1_screen_stage = PC1ScreenStage.MAIN
	pc1_has_booted = true
	_main_pc_has_booted = true

	var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	if main_tex:
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_pc1_3d(main_tex)

	_setup_coc3_2_desktop(root)
	_update_task_tracker_coc3_2()

func _launch_coc3_3_pc1_monitor_ui() -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair: crosshair = find_child("Crosshair", true, false)
	if crosshair: crosshair.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	pc1_monitor_overlay = CanvasLayer.new()
	pc1_monitor_overlay.layer = 90
	add_child(pc1_monitor_overlay)

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	pc1_monitor_overlay.add_child(root)

	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.anchor_right = 1.0
	screen_tex_rect.anchor_bottom = 1.0
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	# If already booted previously, directly display desktop
	if pc1_has_booted:
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_coc3_3_desktop(root)
		_update_task_tracker_coc3_3()
		return

	# Welcome Box (revealed after loading sequence)
	var welcome_box = VBoxContainer.new()
	welcome_box.name = "WelcomeBox"
	welcome_box.anchor_left = 0.5
	welcome_box.anchor_top = 0.5
	welcome_box.anchor_right = 0.5
	welcome_box.anchor_bottom = 0.5
	welcome_box.offset_left = -220.0
	welcome_box.offset_top = 35.0
	welcome_box.offset_right = 220.0
	welcome_box.offset_bottom = 150.0
	welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_box.add_theme_constant_override("separation", 14)
	welcome_box.visible = false
	root.add_child(welcome_box)

	var pc_name_label = Label.new()
	pc_name_label.text = "CIRCUIT\\Administrator"
	pc_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc_name_label.add_theme_font_size_override("font_size", 28)
	pc_name_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	pc_name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	pc_name_label.add_theme_constant_override("outline_size", 8)
	welcome_box.add_child(pc_name_label)

	var enter_button = Button.new()
	enter_button.text = "Enter"
	enter_button.custom_minimum_size = Vector2(140, 44)
	enter_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter_button.add_theme_font_size_override("font_size", 20)
	enter_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	welcome_box.add_child(enter_button)

	var enter_desktop_func = func():
		if not is_instance_valid(welcome_box) or not welcome_box.visible:
			return
		Global.play_click()
		welcome_box.visible = false
		welcome_box.queue_free()
		pc1_has_booted = true
		_main_pc_has_booted = true
		pc1_screen_stage = PC1ScreenStage.MAIN
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_coc3_3_desktop(root)
		_update_task_tracker_coc3_3()

	enter_button.pressed.connect(enter_desktop_func)

	root.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
			enter_desktop_func.call()
	)

	# ---------------------------------------------------------
	# Step 1: BOOT SCREEN for 2.8 seconds with RoundLoadingSpinner
	# ---------------------------------------------------------
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_pc1_3d(boot_tex)

	var boot_spinner = RoundLoadingSpinner.new()
	boot_spinner.name = "Coc3_3_BootSpinner"
	boot_spinner.anchor_left = 0.5
	boot_spinner.anchor_right = 0.5
	boot_spinner.anchor_top = 0.91
	boot_spinner.anchor_bottom = 0.91
	boot_spinner.offset_left = -25.0
	boot_spinner.offset_right = 25.0
	boot_spinner.offset_top = -25.0
	boot_spinner.offset_bottom = 25.0
	root.add_child(boot_spinner)

	await get_tree().create_timer(2.8).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return

	# ---------------------------------------------------------
	# Step 2: SERVER LOADING SCREEN for 2.5 seconds with RoundLoadingSpinner
	# ---------------------------------------------------------
	var loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	if not loading_tex:
		loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	if loading_tex:
		screen_tex_rect.texture = loading_tex
		_apply_screen_texture_to_pc1_3d(loading_tex)

	await get_tree().create_timer(2.5).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return

	if is_instance_valid(boot_spinner):
		boot_spinner.queue_free()

	# ---------------------------------------------------------
	# Step 3: WELCOME SCREEN (Press Enter to begin)
	# ---------------------------------------------------------
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	if welcome_tex:
		screen_tex_rect.texture = welcome_tex
		_apply_screen_texture_to_pc1_3d(welcome_tex)
	welcome_box.visible = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	enter_button.grab_focus()

func _start_pc1_screen_sequence() -> void:
	if is_coc3_2:
		super._start_pc1_screen_sequence()
		if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
			pc1_monitor_overlay.layer = 90
		_update_task_tracker_coc3_2()
		return
	elif is_coc3_3:
		_launch_coc3_3_pc1_monitor_ui()
		return
	super._start_pc1_screen_sequence()

func _advance_pc1_screen_to_main() -> void:
	if is_coc3_2:
		super._advance_pc1_screen_to_main()
		if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
			pc1_monitor_overlay.layer = 90
			var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
			if root:
				_setup_coc3_2_desktop(root)
		_update_task_tracker_coc3_2()
		return
	elif is_coc3_3:
		super._advance_pc1_screen_to_main()
		if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
			pc1_monitor_overlay.layer = 90
			var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
			if root:
				_setup_coc3_3_desktop(root)
		_update_task_tracker_coc3_3()
		return
	super._advance_pc1_screen_to_main()

func _start_coc3_1_pc1_screen_sequence() -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair: crosshair = find_child("Crosshair", true, false)
	if crosshair: crosshair.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	pc1_monitor_overlay = CanvasLayer.new()
	pc1_monitor_overlay.layer = 90
	add_child(pc1_monitor_overlay)

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	pc1_monitor_overlay.add_child(root)

	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.anchor_right = 1.0
	screen_tex_rect.anchor_bottom = 1.0
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	var welcome_box = VBoxContainer.new()
	welcome_box.name = "WelcomeBox"
	welcome_box.anchor_left = 0.5
	welcome_box.anchor_top = 0.5
	welcome_box.anchor_right = 0.5
	welcome_box.anchor_bottom = 0.5
	welcome_box.offset_left = -200.0
	welcome_box.offset_top = 35.0
	welcome_box.offset_right = 200.0
	welcome_box.offset_bottom = 150.0
	welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_box.add_theme_constant_override("separation", 14)
	welcome_box.visible = false
	root.add_child(welcome_box)

	var pc_name_label = Label.new()
	pc_name_label.text = "PC_1"
	pc_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc_name_label.add_theme_font_size_override("font_size", 36)
	pc_name_label.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	pc_name_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	pc_name_label.add_theme_constant_override("outline_size", 8)
	welcome_box.add_child(pc_name_label)

	var enter_button = Button.new()
	enter_button.text = "Enter"
	enter_button.custom_minimum_size = Vector2(140, 44)
	enter_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter_button.add_theme_font_size_override("font_size", 20)
	enter_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter_button.pressed.connect(func():
		Global.play_click()
		welcome_box.visible = false
		pc1_has_booted = true
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_coc3_1_desktop(root)
		_update_task_tracker_coc3_1()
	)
	welcome_box.add_child(enter_button)

	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorButton"
	exit_btn.text = "Exit Monitor [ESC]"
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_right = 1.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -20.0
	exit_btn.offset_bottom = 40.0
	exit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	exit_btn.pressed.connect(func():
		Global.play_click()
		_close_pc1_monitor_overlay()
		if not _is_coc3_1_completed:
			var ch = get_node_or_null("UI/Crosshair")
			if not ch: ch = find_child("Crosshair", true, false)
			if ch: ch.visible = true
		_update_task_tracker_coc3_1()
	)
	root.add_child(exit_btn)

	_update_task_tracker_coc3_1()

	if pc1_has_booted:
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_coc3_1_desktop(root)
		return

	# Step 1: BOOT SCREEN for 3.0 seconds with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_pc1_3d(boot_tex)

	var round_spinner = RoundLoadingSpinner.new()
	round_spinner.name = "Coc3_1_BootSpinner"
	round_spinner.anchor_left = 0.5
	round_spinner.anchor_right = 0.5
	round_spinner.anchor_top = 0.91
	round_spinner.anchor_bottom = 0.91
	round_spinner.offset_left = -30.0
	round_spinner.offset_right = 30.0
	round_spinner.offset_top = -30.0
	round_spinner.offset_bottom = 30.0
	root.add_child(round_spinner)

	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return

	# Step 2: LOADING SCREEN for 2.5 seconds with RoundLoadingSpinner
	var loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	if loading_tex:
		screen_tex_rect.texture = loading_tex
		_apply_screen_texture_to_pc1_3d(loading_tex)

	await get_tree().create_timer(2.5).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return

	if is_instance_valid(round_spinner):
		round_spinner.queue_free()

	# Step 3: WELCOME SCREEN
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	if welcome_tex:
		screen_tex_rect.texture = welcome_tex
		_apply_screen_texture_to_pc1_3d(welcome_tex)
	welcome_box.visible = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _create_coc3_1_desktop_icon(label_text: String, icon_path: String) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(96, 92)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.flat = true

	var vbox = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tex = TextureRect.new()
	tex.custom_minimum_size = Vector2(44, 44)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img = load(icon_path) as Texture2D
	if img:
		tex.texture = img
	vbox.add_child(tex)

	var lbl = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	btn.add_child(vbox)

	var sb_norm = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", sb_norm)

	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(0.2, 0.5, 0.9, 0.25)
	sb_hover.border_color = Color(0.35, 0.7, 1.0, 0.7)
	sb_hover.set_border_width_all(1)
	sb_hover.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("hover", sb_hover)

	var sb_pressed = StyleBoxFlat.new()
	sb_pressed.bg_color = Color(0.15, 0.45, 0.85, 0.45)
	sb_pressed.border_color = Color(0.4, 0.75, 1.0, 0.9)
	sb_pressed.set_border_width_all(1)
	sb_pressed.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("pressed", sb_pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	return btn

func _setup_coc3_1_desktop(root: Control) -> void:
	# Clean up any existing COC3_1 desktop icons
	var existing = root.get_node_or_null("COC3_1_DesktopIcons")
	if existing and is_instance_valid(existing):
		existing.queue_free()

	var icons_container = VBoxContainer.new()
	icons_container.name = "COC3_1_DesktopIcons"
	icons_container.anchor_left = 0.0
	icons_container.anchor_top = 0.0
	icons_container.offset_left = 28
	icons_container.offset_top = 28
	icons_container.add_theme_constant_override("separation", 18)
	root.add_child(icons_container)

	# 1. Network Connections (ncpa.cpl) Desktop Icon
	var ncpa_btn = _create_coc3_1_desktop_icon("Network Connections\n(ncpa.cpl)", "res://assets/network_icon.png")
	ncpa_btn.pressed.connect(func():
		Global.play_click()
		_open_coc3_1_ncpa(root)
	)
	icons_container.add_child(ncpa_btn)

	# 2. Command Prompt (CMD) Desktop Icon
	var cmd_btn = _create_coc3_1_desktop_icon("Command Prompt\n(cmd.exe)", "res://assets/terminal_icon.png")
	cmd_btn.pressed.connect(func():
		Global.play_click()
		_open_coc3_1_cmd(root)
	)
	icons_container.add_child(cmd_btn)

func _create_coc3_2_desktop_icon(label_text: String, icon_path: String) -> Button:
	var btn = Button.new()
	btn.custom_minimum_size = Vector2(96, 92)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.flat = true

	var vbox = VBoxContainer.new()
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 4)
	vbox.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var tex = TextureRect.new()
	tex.custom_minimum_size = Vector2(44, 44)
	tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tex.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var img = load(icon_path) as Texture2D
	if img:
		tex.texture = img
	vbox.add_child(tex)

	var lbl = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color.WHITE)
	lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	lbl.add_theme_constant_override("outline_size", 4)
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vbox.add_child(lbl)

	btn.add_child(vbox)

	var sb_norm = StyleBoxEmpty.new()
	btn.add_theme_stylebox_override("normal", sb_norm)

	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(0.2, 0.5, 0.9, 0.25)
	sb_hover.border_color = Color(0.35, 0.7, 1.0, 0.7)
	sb_hover.set_border_width_all(1)
	sb_hover.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("hover", sb_hover)

	var sb_pressed = StyleBoxFlat.new()
	sb_pressed.bg_color = Color(0.15, 0.45, 0.85, 0.45)
	sb_pressed.border_color = Color(0.4, 0.75, 1.0, 0.9)
	sb_pressed.set_border_width_all(1)
	sb_pressed.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("pressed", sb_pressed)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())

	return btn

func _setup_coc3_2_desktop(root: Control) -> void:
	# Clean up any existing COC3_2 desktop icons
	var existing = root.get_node_or_null("COC3_2_DesktopIcons")
	if existing and is_instance_valid(existing):
		existing.queue_free()

	var existing_checklist = root.get_node_or_null("ChecklistOverlayPanel")
	if existing_checklist and is_instance_valid(existing_checklist):
		existing_checklist.queue_free()

	var icons_container = VBoxContainer.new()
	icons_container.name = "COC3_2_DesktopIcons"
	icons_container.anchor_left = 0.0
	icons_container.anchor_top = 0.0
	icons_container.offset_left = 28
	icons_container.offset_top = 28
	icons_container.add_theme_constant_override("separation", 18)
	root.add_child(icons_container)

	# 1. Server Manager Desktop Icon
	var sm_btn = _create_coc3_2_desktop_icon("Server Manager", "res://assets/server_icon.png")
	sm_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_server_manager_window()
	)
	icons_container.add_child(sm_btn)

	# 2. Network Connections Desktop Icon
	var ncpa_btn = _create_coc3_2_desktop_icon("Network Connections\n(ncpa.cpl)", "res://assets/network_icon.png")
	ncpa_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_ncpa_window()
	)
	icons_container.add_child(ncpa_btn)

	# 3. Command Prompt (CMD) Desktop Icon
	var cmd_btn = _create_coc3_2_desktop_icon("Command Prompt\n(cmd.exe)", "res://assets/terminal_icon.png")
	cmd_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_cmd_window()
	)
	icons_container.add_child(cmd_btn)

	# Taskbar and Start button
	_setup_pc1_desktop_ui(root)

	# Remove any legacy checklist panel if spawned by pc1 desktop ui
	var chk = root.get_node_or_null("ChecklistOverlayPanel")
	if chk and is_instance_valid(chk):
		chk.queue_free()

	_update_task_tracker_coc3_2()

func _setup_coc3_3_desktop(root: Control) -> void:
	# Clean up any existing COC3_3 desktop icons
	var existing = root.get_node_or_null("COC3_3_DesktopIcons")
	if existing and is_instance_valid(existing):
		existing.queue_free()

	var existing_checklist = root.get_node_or_null("ChecklistOverlayPanel")
	if existing_checklist and is_instance_valid(existing_checklist):
		existing_checklist.queue_free()

	var icons_container = VBoxContainer.new()
	icons_container.name = "COC3_3_DesktopIcons"
	icons_container.anchor_left = 0.0
	icons_container.anchor_top = 0.0
	icons_container.offset_left = 28
	icons_container.offset_top = 28
	icons_container.add_theme_constant_override("separation", 18)
	root.add_child(icons_container)

	# 1. Server Manager Desktop Icon
	var sm_btn = _create_coc3_2_desktop_icon("Server Manager", "res://assets/server_icon.png")
	sm_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_server_manager_window()
	)
	icons_container.add_child(sm_btn)

	# 2. Network Connections Desktop Icon
	var ncpa_btn = _create_coc3_2_desktop_icon("Network Connections\n(ncpa.cpl)", "res://assets/network_icon.png")
	ncpa_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_ncpa_window()
	)
	icons_container.add_child(ncpa_btn)

	# 4. Command Prompt (CMD) Desktop Icon
	var cmd_btn = _create_coc3_2_desktop_icon("Command Prompt\n(cmd.exe)", "res://assets/terminal_icon.png")
	cmd_btn.pressed.connect(func():
		Global.play_click()
		_open_pc1_cmd_window()
	)
	icons_container.add_child(cmd_btn)

	# Taskbar and Start button
	_setup_pc1_desktop_ui(root)

	# Remove any legacy checklist panel if spawned by pc1 desktop ui
	var chk = root.get_node_or_null("ChecklistOverlayPanel")
	if chk and is_instance_valid(chk):
		chk.queue_free()

	_update_task_tracker_coc3_3()

# --- Unified Dark UI Theme Helpers (Shared between COC 3.1 & COC 3.2) ---
func _get_unified_dark_window_style() -> StyleBoxFlat:
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.13, 0.16, 0.98)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.28, 0.35, 0.45, 0.95)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 12
	return sb

func _get_unified_dark_title_bar_style() -> StyleBoxFlat:
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.10, 0.11, 0.14, 1.0)
	tb_style.corner_radius_top_left = 6
	tb_style.corner_radius_top_right = 6
	tb_style.content_margin_left = 12
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	return tb_style

func _create_unified_close_button(on_close: Callable) -> Button:
	var btn = Button.new()
	btn.text = " ✕ "
	btn.flat = true
	btn.add_theme_font_size_override("font_size", 11)
	btn.add_theme_color_override("font_color", Color(0.88, 0.88, 0.88))
	btn.add_theme_color_override("font_hover_color", Color(1.0, 0.35, 0.35))
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var hover_sb = StyleBoxFlat.new()
	hover_sb.bg_color = Color(0.85, 0.2, 0.2, 0.35)
	hover_sb.set_corner_radius_all(3)
	btn.add_theme_stylebox_override("hover", hover_sb)
	btn.pressed.connect(on_close)
	return btn

func _style_unified_primary_button(btn: Button) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb_norm = StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.0, 0.47, 0.83, 1.0)
	sb_norm.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("normal", sb_norm)

	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(0.1, 0.55, 0.95, 1.0)
	sb_hover.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("hover", sb_hover)

	var sb_pressed = StyleBoxFlat.new()
	sb_pressed.bg_color = Color(0.0, 0.40, 0.75, 1.0)
	sb_pressed.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("pressed", sb_pressed)

	var sb_disabled = StyleBoxFlat.new()
	sb_disabled.bg_color = Color(0.2, 0.23, 0.28, 0.7)
	sb_disabled.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("disabled", sb_disabled)

	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_disabled_color", Color(0.5, 0.54, 0.6))

func _style_unified_secondary_button(btn: Button) -> void:
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sb_norm = StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	sb_norm.border_color = Color(0.32, 0.4, 0.52)
	sb_norm.set_border_width_all(1)
	sb_norm.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("normal", sb_norm)

	var sb_hover = StyleBoxFlat.new()
	sb_hover.bg_color = Color(0.24, 0.28, 0.36, 1.0)
	sb_hover.border_color = Color(0.4, 0.5, 0.65)
	sb_hover.set_border_width_all(1)
	sb_hover.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("hover", sb_hover)

	var sb_pressed = StyleBoxFlat.new()
	sb_pressed.bg_color = Color(0.14, 0.17, 0.22, 1.0)
	sb_pressed.border_color = Color(0.28, 0.35, 0.45)
	sb_pressed.set_border_width_all(1)
	sb_pressed.set_corner_radius_all(4)
	btn.add_theme_stylebox_override("pressed", sb_pressed)

	btn.add_theme_color_override("font_color", Color(0.88, 0.9, 0.95))

func _style_unified_line_edit(edit: LineEdit) -> void:
	var sb_norm = StyleBoxFlat.new()
	sb_norm.bg_color = Color(0.18, 0.20, 0.25, 1.0)
	sb_norm.border_color = Color(0.3, 0.38, 0.5)
	sb_norm.set_border_width_all(1)
	sb_norm.set_corner_radius_all(4)
	sb_norm.content_margin_left = 8
	sb_norm.content_margin_right = 8
	sb_norm.content_margin_top = 4
	sb_norm.content_margin_bottom = 4
	edit.add_theme_stylebox_override("normal", sb_norm)

	var sb_focus = StyleBoxFlat.new()
	sb_focus.bg_color = Color(0.20, 0.23, 0.30, 1.0)
	sb_focus.border_color = Color(0.0, 0.47, 0.83)
	sb_focus.set_border_width_all(1)
	sb_focus.set_corner_radius_all(4)
	sb_focus.content_margin_left = 8
	sb_focus.content_margin_right = 8
	sb_focus.content_margin_top = 4
	sb_focus.content_margin_bottom = 4
	edit.add_theme_stylebox_override("focus", sb_focus)

	edit.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	edit.add_theme_color_override("font_placeholder_color", Color(0.5, 0.55, 0.62))

func _style_unified_checkbox(chk: CheckBox) -> void:
	chk.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	chk.add_theme_color_override("font_color", Color(0.88, 0.9, 0.95))
	chk.add_theme_color_override("font_pressed_color", Color(0.88, 0.9, 0.95))
	chk.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	chk.add_theme_color_override("font_hover_pressed_color", Color(1.0, 1.0, 1.0))

func _open_pc1_server_manager_window() -> void:
	if not (is_coc3_2 or is_coc3_3):
		super._open_pc1_server_manager_window()
		return

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return

	if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
		pc1_server_manager_window.visible = true
		root.move_child(pc1_server_manager_window, root.get_child_count() - 1)
		_update_server_manager_header_icons()
		_refresh_coc3_2_server_manager_cards()
		if is_coc3_2 and Global.pc1_domain_controller_promoted and not _coc3_2_tasks_status[4]:
			_check_coc3_2_task5_hook()
		return

	pc1_server_manager_window = PanelContainer.new()
	pc1_server_manager_window.name = "ServerManagerWindow"
	pc1_server_manager_window.anchor_left = 0.5
	pc1_server_manager_window.anchor_top = 0.5
	pc1_server_manager_window.anchor_right = 0.5
	pc1_server_manager_window.anchor_bottom = 0.5
	pc1_server_manager_window.offset_left = -340.0
	pc1_server_manager_window.offset_top = -225.0
	pc1_server_manager_window.offset_right = 340.0
	pc1_server_manager_window.offset_bottom = 225.0
	pc1_server_manager_window.add_theme_stylebox_override("panel", _get_unified_dark_window_style())

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_server_manager_window.add_child(vbox)

	var title_bar = PanelContainer.new()
	title_bar.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())

	var tb_hbox = HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 12)

	var title_lbl = Label.new()
	title_lbl.text = "🖳 Server Manager - PC_1"
	title_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var tb_spacer = Control.new()
	tb_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(tb_spacer)

	var tools_btn = Button.new()
	tools_btn.name = "ToolsBtn"
	tools_btn.text = " Tools ▾ "
	tools_btn.flat = true
	tools_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tools_btn.add_theme_color_override("font_color", Color(0.85, 0.9, 0.96))
	tools_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1))
	tools_btn.add_theme_font_size_override("font_size", 12)
	tools_btn.pressed.connect(_toggle_pc1_tools_menu)
	tb_hbox.add_child(tools_btn)

	var flag_btn = Button.new()
	flag_btn.name = "WarningFlagBtn"
	flag_btn.text = " ⚠️ "
	flag_btn.flat = true
	flag_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	flag_btn.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	flag_btn.pressed.connect(_toggle_pc1_flag_popup)
	var show_ad_flag = (Global.pc1_ad_ds_installed and not Global.pc1_domain_controller_promoted)
	flag_btn.visible = show_ad_flag
	tb_hbox.add_child(flag_btn)

	var close_btn = _create_unified_close_button(func(): pc1_server_manager_window.visible = false)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_server_manager_window)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 16)
	body_margin.add_theme_constant_override("margin_bottom", 16)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 14)

	var welcome_panel = PanelContainer.new()
	var wp_style = StyleBoxFlat.new()
	wp_style.bg_color = Color(0.15, 0.22, 0.32, 1.0)
	wp_style.border_color = Color(0.25, 0.38, 0.55)
	wp_style.set_border_width_all(1)
	wp_style.set_corner_radius_all(6)
	wp_style.content_margin_left = 14
	wp_style.content_margin_top = 12
	wp_style.content_margin_right = 14
	wp_style.content_margin_bottom = 12
	welcome_panel.add_theme_stylebox_override("panel", wp_style)

	var wp_vbox = VBoxContainer.new()
	wp_vbox.add_theme_constant_override("separation", 6)

	var w_lbl = Label.new()
	w_lbl.text = "WELCOME TO SERVER MANAGER"
	w_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	w_lbl.add_theme_font_size_override("font_size", 15)
	wp_vbox.add_child(w_lbl)

	var link_add_roles = Button.new()
	link_add_roles.text = "  1. Add roles and features"
	link_add_roles.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link_add_roles.flat = true
	link_add_roles.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
	link_add_roles.add_theme_color_override("font_hover_color", Color(0.65, 0.85, 1.0))
	link_add_roles.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link_add_roles.pressed.connect(func():
		_open_pc1_add_roles_wizard()
		_check_coc3_2_task1_hook()
	)
	wp_vbox.add_child(link_add_roles)

	var link_local = Label.new()
	link_local.text = "  2. Configure this local server"
	link_local.add_theme_color_override("font_color", Color(0.75, 0.82, 0.9))
	link_local.add_theme_font_size_override("font_size", 12)
	wp_vbox.add_child(link_local)

	welcome_panel.add_child(wp_vbox)
	body_vbox.add_child(welcome_panel)

	var cards_grid = GridContainer.new()
	cards_grid.name = "CardsGrid"
	cards_grid.columns = 3
	cards_grid.add_theme_constant_override("h_separation", 12)
	cards_grid.add_theme_constant_override("v_separation", 12)
	cards_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var card_adds = _create_coc3_2_server_manager_card("AD DS", "Active Directory Domain Services")
	cards_grid.add_child(card_adds)

	var card_local = _create_coc3_2_server_manager_card("Local Server", "PC_1 (WayOS)")
	var loc_vbox = card_local.get_child(0) as VBoxContainer
	if loc_vbox:
		var ip_lbl = Label.new()
		ip_lbl.text = "IP: 192.168.2.2"
		ip_lbl.add_theme_font_size_override("font_size", 11)
		ip_lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 0.5))
		loc_vbox.add_child(ip_lbl)
	cards_grid.add_child(card_local)

	body_vbox.add_child(cards_grid)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	root.add_child(pc1_server_manager_window)
	_refresh_coc3_2_server_manager_cards()

	if is_coc3_2 and Global.pc1_domain_controller_promoted and not _coc3_2_tasks_status[4]:
		_check_coc3_2_task5_hook()

func _create_coc3_2_server_manager_card(title: String, subtitle: String) -> PanelContainer:
	var card = PanelContainer.new()
	card.name = title
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.16, 0.18, 0.22, 1.0)
	style.border_color = Color(0.28, 0.35, 0.45)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)

	var t_lbl = Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	vbox.add_child(t_lbl)

	var sub_lbl = Label.new()
	sub_lbl.text = subtitle
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.add_theme_color_override("font_color", Color(0.72, 0.76, 0.84))
	vbox.add_child(sub_lbl)

	card.add_child(vbox)
	return card

func _refresh_coc3_2_server_manager_cards() -> void:
	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window):
		return
	var card_adds = pc1_server_manager_window.find_child("AD DS", true, false)
	if card_adds and card_adds is PanelContainer:
		var vbox = card_adds.get_child(0) as VBoxContainer
		if vbox:
			var st_lbl = vbox.get_node_or_null("StatusLabel") as Label
			if not st_lbl:
				st_lbl = Label.new()
				st_lbl.name = "StatusLabel"
				st_lbl.add_theme_font_size_override("font_size", 11)
				vbox.add_child(st_lbl)

			if Global.pc1_domain_controller_promoted:
				st_lbl.text = "Online / Healthy (circuit.local)"
				st_lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 0.5))
			elif Global.pc1_ad_ds_installed:
				st_lbl.text = "Installed (Pending Promotion)"
				st_lbl.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
			else:
				st_lbl.text = "Not Installed"
				st_lbl.add_theme_color_override("font_color", Color(0.65, 0.68, 0.75))

func _toggle_pc1_flag_popup() -> void:
	if not is_coc3_2:
		super._toggle_pc1_flag_popup()
		return
	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window):
		return
	if pc1_flag_popup and is_instance_valid(pc1_flag_popup):
		pc1_flag_popup.visible = not pc1_flag_popup.visible
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot") if (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) else null
	if not root:
		return

	pc1_flag_popup = PanelContainer.new()
	pc1_flag_popup.name = "FlagPopup"
	pc1_flag_popup.anchor_left = 0.5
	pc1_flag_popup.anchor_top = 0.5
	pc1_flag_popup.anchor_right = 0.5
	pc1_flag_popup.anchor_bottom = 0.5
	pc1_flag_popup.offset_left = 40.0
	pc1_flag_popup.offset_top = -180.0
	pc1_flag_popup.offset_right = 330.0
	pc1_flag_popup.offset_bottom = -70.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	style.border_color = Color(0.95, 0.75, 0.2, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	pc1_flag_popup.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var h_lbl = Label.new()
	h_lbl.text = "⚠️ Post-deployment Configuration"
	h_lbl.add_theme_font_size_override("font_size", 13)
	h_lbl.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3))
	vbox.add_child(h_lbl)

	if Global.pc1_ad_ds_installed and not Global.pc1_domain_controller_promoted:
		var promo_btn = Button.new()
		promo_btn.text = "Promote this server to a domain controller"
		promo_btn.flat = true
		promo_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		promo_btn.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
		promo_btn.add_theme_color_override("font_hover_color", Color(0.65, 0.85, 1.0))
		promo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		promo_btn.pressed.connect(func():
			pc1_flag_popup.visible = false
			_open_pc1_dc_promotion_wizard()
		)
		vbox.add_child(promo_btn)

	pc1_flag_popup.add_child(vbox)
	root.add_child(pc1_flag_popup)

func _toggle_pc1_tools_menu() -> void:
	if not (is_coc3_2 or is_coc3_3):
		super._toggle_pc1_tools_menu()
		return

	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window):
		return
	if pc1_tools_menu_popup and is_instance_valid(pc1_tools_menu_popup):
		pc1_tools_menu_popup.visible = not pc1_tools_menu_popup.visible
		return

	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot") if (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) else null
	if not root:
		return

	pc1_tools_menu_popup = PanelContainer.new()
	pc1_tools_menu_popup.name = "ToolsMenuPopup"
	pc1_tools_menu_popup.anchor_left = 0.5
	pc1_tools_menu_popup.anchor_top = 0.5
	pc1_tools_menu_popup.anchor_right = 0.5
	pc1_tools_menu_popup.anchor_bottom = 0.5
	pc1_tools_menu_popup.offset_left = 60.0
	pc1_tools_menu_popup.offset_top = -180.0
	pc1_tools_menu_popup.offset_right = 340.0
	pc1_tools_menu_popup.offset_bottom = -70.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	style.border_color = Color(0.3, 0.4, 0.55, 0.95)
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.55)
	style.content_margin_left = 10
	style.content_margin_top = 8
	style.content_margin_right = 10
	style.content_margin_bottom = 8
	pc1_tools_menu_popup.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)

	var aduc_btn = Button.new()
	aduc_btn.text = "👥 Active Directory Users and Computers"
	aduc_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	aduc_btn.flat = true
	aduc_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	aduc_btn.add_theme_color_override("font_hover_color", Color(0.4, 0.75, 1.0))
	aduc_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	aduc_btn.pressed.connect(func():
		Global.play_click()
		pc1_tools_menu_popup.visible = false
		if is_coc3_3:
			_coc3_3_opened_from_tools = true
		_open_pc1_aduc_window()
	)
	vbox.add_child(aduc_btn)

	var dhcp_btn = Button.new()
	dhcp_btn.text = "⚡ DHCP Manager"
	dhcp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	dhcp_btn.flat = true
	dhcp_btn.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	dhcp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dhcp_btn.pressed.connect(func():
		Global.play_click()
		pc1_tools_menu_popup.visible = false
		_open_pc1_dhcp_window()
	)
	vbox.add_child(dhcp_btn)

	pc1_tools_menu_popup.add_child(vbox)
	root.add_child(pc1_tools_menu_popup)

func _open_pc1_ncpa_window() -> void:
	if is_coc3_1 or is_coc3_2 or is_coc3_3:
		if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
			return
		var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if not root:
			return
		_open_coc3_1_ncpa(root)
		return
	super._open_pc1_ncpa_window()

func _open_pc1_cmd_window() -> void:
	if is_coc3_1 or is_coc3_2 or is_coc3_3:
		if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
			return
		var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if not root:
			return
		_open_coc3_1_cmd(root)
		return
	super._open_pc1_cmd_window()

func _open_pc1_add_roles_wizard() -> void:
	if not is_coc3_2:
		super._open_pc1_add_roles_wizard()
		return
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return

	var old_wizard = root.get_node_or_null("AddRolesWizard")
	if old_wizard and is_instance_valid(old_wizard):
		old_wizard.queue_free()
	if pc1_add_roles_wizard and is_instance_valid(pc1_add_roles_wizard):
		pc1_add_roles_wizard.queue_free()
		pc1_add_roles_wizard = null

	pc1_add_roles_wizard = PanelContainer.new()
	pc1_add_roles_wizard.name = "AddRolesWizard"
	pc1_add_roles_wizard.anchor_left = 0.5
	pc1_add_roles_wizard.anchor_top = 0.5
	pc1_add_roles_wizard.anchor_right = 0.5
	pc1_add_roles_wizard.anchor_bottom = 0.5
	pc1_add_roles_wizard.offset_left = -290.0
	pc1_add_roles_wizard.offset_top = -215.0
	pc1_add_roles_wizard.offset_right = 290.0
	pc1_add_roles_wizard.offset_bottom = 215.0
	pc1_add_roles_wizard.add_theme_stylebox_override("panel", _get_unified_dark_window_style())

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_add_roles_wizard.add_child(vbox)

	var title_bar = PanelContainer.new()
	title_bar.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Add Roles and Features Wizard"
	title_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = _create_unified_close_button(func():
		if pc1_add_roles_wizard and is_instance_valid(pc1_add_roles_wizard):
			pc1_add_roles_wizard.queue_free()
			pc1_add_roles_wizard = null
	)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_add_roles_wizard)

	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(150, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.10, 0.11, 0.14, 1.0)
	lp_style.content_margin_left = 12
	lp_style.content_margin_top = 12
	lp_style.content_margin_right = 10
	lp_style.content_margin_bottom = 12
	left_panel.add_theme_stylebox_override("panel", lp_style)

	var steps_vbox = VBoxContainer.new()
	steps_vbox.name = "StepsVBox"
	steps_vbox.add_theme_constant_override("separation", 8)
	var steps = ["Before You Begin", "Installation Type", "Server Selection", "Server Roles", "Features", "AD DS", "Confirmation", "Results"]
	for i in range(steps.size()):
		var sl = Label.new()
		sl.name = "Step_%d" % i
		sl.text = "• " + steps[i]
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
		steps_vbox.add_child(sl)
	left_panel.add_child(steps_vbox)
	body_hbox.add_child(left_panel)

	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 14)
	content_margin.add_theme_constant_override("margin_right", 14)
	content_margin.add_theme_constant_override("margin_top", 14)
	content_margin.add_theme_constant_override("margin_bottom", 14)
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var right_vbox = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 10)
	content_margin.add_child(right_vbox)
	body_hbox.add_child(content_margin)
	vbox.add_child(body_hbox)

	var page_state = {"current_page": 0, "adds_checked": false}
	_render_add_roles_wizard_page(right_vbox, page_state, pc1_add_roles_wizard)
	root.add_child(pc1_add_roles_wizard)

func _render_add_roles_wizard_page(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	if not is_coc3_2:
		super._render_add_roles_wizard_page(container, state, dialog)
		return

	for child in container.get_children():
		child.queue_free()

	var page_idx = state["current_page"]

	# Highlight current step in left panel
	var steps_vbox = dialog.find_child("StepsVBox", true, false)
	if steps_vbox:
		for i in range(steps_vbox.get_child_count()):
			var sl = steps_vbox.get_child(i) as Label
			if sl:
				if i == page_idx:
					sl.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
				else:
					sl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))

	var p_title = Label.new()
	p_title.add_theme_font_size_override("font_size", 14)
	p_title.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	container.add_child(p_title)

	var next_btn: Button = null
	if page_idx < 6:
		next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_primary_button(next_btn)
		if page_idx == 3:
			next_btn.disabled = not state.get("adds_checked", false)
		next_btn.pressed.connect(func():
			state["current_page"] += 1
			_render_add_roles_wizard_page(container, state, dialog)
		)

	match page_idx:
		0:
			p_title.text = "Before You Begin"
			var lbl = Label.new()
			lbl.text = "This wizard helps you install roles, role services, or features. You determine which roles to install based on the computing needs of your organization."
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(lbl)
		1:
			p_title.text = "Select Installation Type"
			var r1 = CheckBox.new()
			r1.text = "Role-based or feature-based installation"
			r1.button_pressed = true
			_style_unified_checkbox(r1)
			container.add_child(r1)
		2:
			p_title.text = "Select Destination Server"
			var r2 = CheckBox.new()
			r2.text = "Select a server from the server pool"
			r2.button_pressed = true
			_style_unified_checkbox(r2)
			container.add_child(r2)
			var s_lbl = Label.new()
			s_lbl.text = "Server Pool:  PC_1  |  192.168.2.2  |  WayOS"
			s_lbl.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
			s_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(s_lbl)
		3:
			p_title.text = "Select Server Roles"
			var chk_adds = CheckBox.new()
			chk_adds.text = "Active Directory Domain Services"
			chk_adds.button_pressed = state.get("adds_checked", false)
			_style_unified_checkbox(chk_adds)
			chk_adds.toggled.connect(func(pressed: bool):
				state["adds_checked"] = pressed
				if next_btn and is_instance_valid(next_btn):
					next_btn.disabled = not pressed
			)
			container.add_child(chk_adds)

			var chk_dhcp = CheckBox.new()
			chk_dhcp.text = "DHCP Server"
			chk_dhcp.button_pressed = false
			_style_unified_checkbox(chk_dhcp)
			container.add_child(chk_dhcp)

			var chk_dns = CheckBox.new()
			chk_dns.text = "DNS Server"
			_style_unified_checkbox(chk_dns)
			container.add_child(chk_dns)
		4:
			p_title.text = "Select Features"
			var f_lbl = Label.new()
			f_lbl.text = "Group Policy Management, Remote Server Administration Tools (selected automatically)."
			f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			f_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			f_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(f_lbl)
		5:
			p_title.text = "Active Directory Domain Services (AD DS)"
			var ds_lbl = Label.new()
			ds_lbl.text = "AD DS stores information about objects on the network and makes this information easy for administrators and users to find and use."
			ds_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			ds_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(ds_lbl)
		6:
			p_title.text = "Confirm Installation Selections"
			var conf_lbl = Label.new()
			conf_lbl.text = "Roles to install:\n  • Active Directory Domain Services\n  • Remote Server Administration Tools"
			conf_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			conf_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(conf_lbl)
		7:
			p_title.text = "Installation Progress"
			var p_bar = ProgressBar.new()
			p_bar.custom_minimum_size = Vector2(0, 24)
			p_bar.value = 0

			var pb_bg = StyleBoxFlat.new()
			pb_bg.bg_color = Color(0.18, 0.20, 0.25, 1.0)
			pb_bg.set_corner_radius_all(4)
			p_bar.add_theme_stylebox_override("background", pb_bg)

			var pb_fill = StyleBoxFlat.new()
			pb_fill.bg_color = Color(0.0, 0.47, 0.83, 1.0)
			pb_fill.set_corner_radius_all(4)
			p_bar.add_theme_stylebox_override("fill", pb_fill)

			container.add_child(p_bar)

			var res_lbl = Label.new()
			res_lbl.text = "Installing features..."
			res_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			res_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(res_lbl)

			var t = get_tree().create_tween()
			t.tween_property(p_bar, "value", 100.0, 2.0)
			t.finished.connect(func():
				if state.get("adds_checked", false):
					Global.pc1_ad_ds_installed = true
				res_lbl.text = "Installation succeeded on PC_1. Feature installation: Active Directory Domain Services."
				res_lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 0.5))
				_update_server_manager_header_icons()
			)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	if page_idx > 0 and page_idx < 7:
		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_secondary_button(back_btn)
		back_btn.pressed.connect(func():
			state["current_page"] -= 1
			_render_add_roles_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)

	if page_idx < 6 and next_btn:
		btn_hbox.add_child(next_btn)
	elif page_idx == 6:
		var inst_btn = Button.new()
		inst_btn.text = "Install"
		inst_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_primary_button(inst_btn)
		inst_btn.pressed.connect(func():
			state["current_page"] = 7
			_render_add_roles_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(inst_btn)
	elif page_idx == 7:
		var close_btn = Button.new()
		close_btn.text = "Close"
		close_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_primary_button(close_btn)
		close_btn.pressed.connect(func():
			dialog.queue_free()
			pc1_add_roles_wizard = null
			_check_coc3_2_task2_hook()
			_update_server_manager_header_icons()
		)
		btn_hbox.add_child(close_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	_style_unified_secondary_button(cancel_btn)
	cancel_btn.pressed.connect(func():
		dialog.queue_free()
		pc1_add_roles_wizard = null
	)
	if page_idx < 7: btn_hbox.add_child(cancel_btn)

	container.add_child(btn_hbox)

func _open_pc1_dc_promotion_wizard() -> void:
	if not is_coc3_2:
		super._open_pc1_dc_promotion_wizard()
		return
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return

	var old_promo = root.get_node_or_null("DCPromoWizard")
	if old_promo and is_instance_valid(old_promo):
		old_promo.queue_free()
	if pc1_dc_promo_wizard and is_instance_valid(pc1_dc_promo_wizard):
		pc1_dc_promo_wizard.queue_free()
		pc1_dc_promo_wizard = null

	pc1_dc_promo_wizard = PanelContainer.new()
	pc1_dc_promo_wizard.name = "DCPromoWizard"
	pc1_dc_promo_wizard.anchor_left = 0.5
	pc1_dc_promo_wizard.anchor_top = 0.5
	pc1_dc_promo_wizard.anchor_right = 0.5
	pc1_dc_promo_wizard.anchor_bottom = 0.5
	pc1_dc_promo_wizard.offset_left = -310.0
	pc1_dc_promo_wizard.offset_top = -230.0
	pc1_dc_promo_wizard.offset_right = 310.0
	pc1_dc_promo_wizard.offset_bottom = 230.0
	pc1_dc_promo_wizard.add_theme_stylebox_override("panel", _get_unified_dark_window_style())

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_dc_promo_wizard.add_child(vbox)

	var title_bar = PanelContainer.new()
	title_bar.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Active Directory Domain Services Configuration Wizard"
	title_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = _create_unified_close_button(func():
		if pc1_dc_promo_wizard and is_instance_valid(pc1_dc_promo_wizard):
			pc1_dc_promo_wizard.queue_free()
			pc1_dc_promo_wizard = null
	)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_dc_promo_wizard)

	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(165, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.10, 0.11, 0.14, 1.0)
	lp_style.content_margin_left = 12
	lp_style.content_margin_top = 12
	lp_style.content_margin_right = 10
	lp_style.content_margin_bottom = 12
	left_panel.add_theme_stylebox_override("panel", lp_style)

	var steps_vbox = VBoxContainer.new()
	steps_vbox.name = "StepsVBox"
	steps_vbox.add_theme_constant_override("separation", 8)
	var steps = ["Deployment Configuration", "Domain Controller Options", "DNS Options", "Additional Options", "Paths", "Review Options", "Prerequisites Check"]
	for i in range(steps.size()):
		var sl = Label.new()
		sl.name = "Step_%d" % i
		sl.text = "• " + steps[i]
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
		steps_vbox.add_child(sl)
	left_panel.add_child(steps_vbox)
	body_hbox.add_child(left_panel)

	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 14)
	content_margin.add_theme_constant_override("margin_right", 14)
	content_margin.add_theme_constant_override("margin_top", 14)
	content_margin.add_theme_constant_override("margin_bottom", 14)
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var right_vbox = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 10)
	content_margin.add_child(right_vbox)
	body_hbox.add_child(content_margin)
	vbox.add_child(body_hbox)

	var promo_state = {"page": 0, "deployment_type": "existing_dc", "domain_name": "", "password": "", "confirm_password": ""}
	_render_dc_promo_wizard_page(right_vbox, promo_state, pc1_dc_promo_wizard)
	root.add_child(pc1_dc_promo_wizard)

func _render_dc_promo_wizard_page(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	if not is_coc3_2:
		super._render_dc_promo_wizard_page(container, state, dialog)
		return

	for child in container.get_children():
		child.queue_free()

	var page_idx = state["page"]

	# Highlight current step in left panel
	var steps_vbox = dialog.find_child("StepsVBox", true, false)
	if steps_vbox:
		for i in range(steps_vbox.get_child_count()):
			var sl = steps_vbox.get_child(i) as Label
			if sl:
				if i == page_idx:
					sl.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
				else:
					sl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))

	var p_title = Label.new()
	p_title.add_theme_font_size_override("font_size", 14)
	p_title.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	container.add_child(p_title)

	var next_btn: Button = null
	if page_idx < 4:
		next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_primary_button(next_btn)
		if page_idx == 0:
			var is_new_forest = (state.get("deployment_type", "existing_dc") == "new_forest")
			var dom_text = state.get("domain_name", "").strip_edges().to_lower()
			next_btn.disabled = not (is_new_forest and dom_text == "circuit.local")
		elif page_idx == 1:
			var pw1 = state.get("password", "").strip_edges()
			var pw2 = state.get("confirm_password", "").strip_edges()
			next_btn.disabled = not (pw1 != "" and pw2 != "" and pw1 == pw2)

		next_btn.pressed.connect(func():
			if page_idx == 0:
				var is_new_forest = (state.get("deployment_type", "existing_dc") == "new_forest")
				var dom = state.get("domain_name", "").strip_edges()
				if not (is_new_forest and dom.to_lower() == "circuit.local"):
					next_btn.disabled = true
					return
				_check_coc3_2_task3_hook(dom)
			elif page_idx == 1:
				var pw1 = state.get("password", "").strip_edges()
				var pw2 = state.get("confirm_password", "").strip_edges()
				if not (pw1 != "" and pw2 != "" and pw1 == pw2):
					next_btn.disabled = true
					return
			next_btn.disabled = true
			next_btn.text = "Verifying..."
			await get_tree().create_timer(0.4).timeout
			state["page"] += 1
			_render_dc_promo_wizard_page(container, state, dialog)
		)

	match page_idx:
		0:
			p_title.text = "Deployment Configuration"
			var radio_group = ButtonGroup.new()

			var r1 = CheckBox.new()
			r1.text = "Add a domain controller to an existing domain"
			r1.button_group = radio_group
			r1.button_pressed = (state.get("deployment_type", "existing_dc") == "existing_dc")
			_style_unified_checkbox(r1)
			container.add_child(r1)

			var r2 = CheckBox.new()
			r2.text = "Add a new domain to an existing forest"
			r2.button_group = radio_group
			r2.button_pressed = (state.get("deployment_type", "existing_dc") == "existing_forest")
			_style_unified_checkbox(r2)
			container.add_child(r2)

			var r3 = CheckBox.new()
			r3.text = "Add a new forest"
			r3.button_group = radio_group
			r3.button_pressed = (state.get("deployment_type", "existing_dc") == "new_forest")
			_style_unified_checkbox(r3)
			container.add_child(r3)

			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			var d_lbl = Label.new()
			d_lbl.text = "Root domain name:"
			d_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			grid.add_child(d_lbl)

			var d_edit = LineEdit.new()
			d_edit.text = state.get("domain_name", "")
			d_edit.placeholder_text = "e.g. circuit.local"
			d_edit.custom_minimum_size = Vector2(200, 30)
			_style_unified_line_edit(d_edit)
			grid.add_child(d_edit)
			container.add_child(grid)

			var update_deployment_next = func():
				var is_new_forest = (state.get("deployment_type", "") == "new_forest")
				var dom_text = state.get("domain_name", "").strip_edges().to_lower()
				var is_valid = is_new_forest and (dom_text == "circuit.local")
				if next_btn and is_instance_valid(next_btn):
					next_btn.disabled = not is_valid

			r1.toggled.connect(func(pressed: bool):
				if pressed:
					state["deployment_type"] = "existing_dc"
					update_deployment_next.call()
			)
			r2.toggled.connect(func(pressed: bool):
				if pressed:
					state["deployment_type"] = "existing_forest"
					update_deployment_next.call()
			)
			r3.toggled.connect(func(pressed: bool):
				if pressed:
					state["deployment_type"] = "new_forest"
					update_deployment_next.call()
			)
			d_edit.text_changed.connect(func(new_text: String):
				state["domain_name"] = new_text
				update_deployment_next.call()
			)
			update_deployment_next.call()
		1:
			p_title.text = "Domain Controller Options"
			var info_lbl = Label.new()
			info_lbl.text = "Type the Directory Services Restore Mode (DSRM) password:"
			info_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			container.add_child(info_lbl)

			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)

			var p1_lbl = Label.new()
			p1_lbl.text = "Password:"
			p1_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			grid.add_child(p1_lbl)
			var p1_edit = LineEdit.new()
			p1_edit.secret = true
			p1_edit.text = state.get("password", "")
			p1_edit.placeholder_text = "DSRM Password"
			p1_edit.custom_minimum_size = Vector2(240, 30)
			_style_unified_line_edit(p1_edit)
			grid.add_child(p1_edit)
			var eye1_btn = Button.new()
			eye1_btn.text = "👁️"
			eye1_btn.custom_minimum_size = Vector2(30, 30)
			_style_unified_secondary_button(eye1_btn)
			eye1_btn.pressed.connect(func(): p1_edit.secret = not p1_edit.secret)
			grid.add_child(eye1_btn)

			var p2_lbl = Label.new()
			p2_lbl.text = "Confirm password:"
			p2_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			grid.add_child(p2_lbl)
			var p2_edit = LineEdit.new()
			p2_edit.secret = true
			p2_edit.text = state.get("confirm_password", "")
			p2_edit.placeholder_text = "Confirm DSRM Password"
			p2_edit.custom_minimum_size = Vector2(240, 30)
			_style_unified_line_edit(p2_edit)
			grid.add_child(p2_edit)
			var eye2_btn = Button.new()
			eye2_btn.text = "👁️"
			eye2_btn.custom_minimum_size = Vector2(30, 30)
			_style_unified_secondary_button(eye2_btn)
			eye2_btn.pressed.connect(func(): p2_edit.secret = not p2_edit.secret)
			grid.add_child(eye2_btn)

			var check_dsrm_match = func():
				var pw1 = state.get("password", "").strip_edges()
				var pw2 = state.get("confirm_password", "").strip_edges()
				var is_ok = (pw1 != "" and pw2 != "" and pw1 == pw2)
				if next_btn and is_instance_valid(next_btn):
					next_btn.disabled = not is_ok

			p1_edit.text_changed.connect(func(t: String):
				state["password"] = t
				check_dsrm_match.call()
			)
			p2_edit.text_changed.connect(func(t: String):
				state["confirm_password"] = t
				check_dsrm_match.call()
			)
			check_dsrm_match.call()
			container.add_child(grid)
		2:
			p_title.text = "DNS Options"
			var d_opt = Label.new()
			d_opt.text = "DNS delegation options configured automatically for root zone."
			d_opt.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
			container.add_child(d_opt)
		3:
			p_title.text = "Additional Options"
			var netbios = Label.new()
			netbios.text = "The NetBIOS domain name is: CIRCUIT"
			netbios.add_theme_color_override("font_color", Color(0.4, 0.75, 1.0))
			container.add_child(netbios)
		4:
			p_title.text = "Prerequisites Check"
			var p_lbl = Label.new()
			p_lbl.text = "All prerequisite checks passed successfully. Click 'Install' to begin installation."
			p_lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 0.5))
			container.add_child(p_lbl)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	if page_idx > 0 and page_idx < 4:
		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_secondary_button(back_btn)
		back_btn.pressed.connect(func():
			state["page"] -= 1
			_render_dc_promo_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)

	if page_idx < 4 and next_btn:
		btn_hbox.add_child(next_btn)
	elif page_idx == 4:
		var inst_btn = Button.new()
		inst_btn.text = "Install"
		inst_btn.custom_minimum_size = Vector2(75, 28)
		_style_unified_primary_button(inst_btn)
		inst_btn.pressed.connect(func():
			dialog.queue_free()
			pc1_dc_promo_wizard = null
			_check_coc3_2_task4_hook()
			_trigger_pc1_dc_restart_sequence()
		)
		btn_hbox.add_child(inst_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	_style_unified_secondary_button(cancel_btn)
	cancel_btn.pressed.connect(func():
		dialog.queue_free()
		pc1_dc_promo_wizard = null
	)
	btn_hbox.add_child(cancel_btn)

	container.add_child(btn_hbox)

func _run_pc1_restart_cutscene() -> void:
	if not is_coc3_2:
		super._run_pc1_restart_cutscene()
		return

	Global.pc1_domain_controller_promoted = true
	Global.pc1_domain_name = "circuit.local"

	if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
		pc1_server_manager_window.queue_free()
		pc1_server_manager_window = null

	var restart_overlay = CanvasLayer.new()
	restart_overlay.name = "Coc3_2_RestartOverlay"
	restart_overlay.layer = 200
	add_child(restart_overlay)

	var bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.06, 0.08, 0.12, 1.0)
	restart_overlay.add_child(bg)

	var vbox = VBoxContainer.new()
	vbox.anchor_left = 0.5
	vbox.anchor_top = 0.5
	vbox.anchor_right = 0.5
	vbox.anchor_bottom = 0.5
	vbox.offset_left = -260.0
	vbox.offset_top = -80.0
	vbox.offset_right = 260.0
	vbox.offset_bottom = 80.0
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)

	var spinner = RoundLoadingSpinner.new()
	spinner.name = "RestartSpinner"
	spinner.custom_minimum_size = Vector2(56, 56)
	spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(spinner)

	var r_lbl = Label.new()
	r_lbl.text = "Restarting Server..."
	r_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	r_lbl.add_theme_font_size_override("font_size", 22)
	r_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(r_lbl)

	var sub_lbl = Label.new()
	sub_lbl.text = "Configuring Active Directory Domain Services for circuit.local"
	sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_lbl.add_theme_font_size_override("font_size", 12)
	sub_lbl.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	vbox.add_child(sub_lbl)

	bg.add_child(vbox)

	await get_tree().create_timer(3.5).timeout
	if is_instance_valid(restart_overlay):
		restart_overlay.queue_free()

	pc1_has_booted = false
	_start_coc3_2_post_promotion_boot_sequence()

func _start_coc3_2_post_promotion_boot_sequence() -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair: crosshair = find_child("Crosshair", true, false)
	if crosshair: crosshair.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	pc1_monitor_overlay = CanvasLayer.new()
	pc1_monitor_overlay.layer = 90
	add_child(pc1_monitor_overlay)

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	pc1_monitor_overlay.add_child(root)

	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.anchor_right = 1.0
	screen_tex_rect.anchor_bottom = 1.0
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	root.add_child(screen_tex_rect)

	# Step 1: BOOT SCREEN for 2.5 seconds with RoundLoadingSpinner
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		screen_tex_rect.texture = boot_tex
		_apply_screen_texture_to_pc1_3d(boot_tex)

	var boot_spinner = RoundLoadingSpinner.new()
	boot_spinner.name = "Coc3_2_BootSpinner"
	boot_spinner.anchor_left = 0.5
	boot_spinner.anchor_right = 0.5
	boot_spinner.anchor_top = 0.91
	boot_spinner.anchor_bottom = 0.91
	boot_spinner.offset_left = -25.0
	boot_spinner.offset_right = 25.0
	boot_spinner.offset_top = -25.0
	boot_spinner.offset_bottom = 25.0
	root.add_child(boot_spinner)

	await get_tree().create_timer(2.5).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return
	if is_instance_valid(boot_spinner):
		boot_spinner.queue_free()

	# Step 2: LOADING SCREEN for 2.0 seconds with RoundLoadingSpinner
	var loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	if loading_tex:
		screen_tex_rect.texture = loading_tex
		_apply_screen_texture_to_pc1_3d(loading_tex)

	var load_spinner = RoundLoadingSpinner.new()
	load_spinner.name = "Coc3_2_LoadSpinner"
	load_spinner.anchor_left = 0.5
	load_spinner.anchor_right = 0.5
	load_spinner.anchor_top = 0.91
	load_spinner.anchor_bottom = 0.91
	load_spinner.offset_left = -25.0
	load_spinner.offset_right = 25.0
	load_spinner.offset_top = -25.0
	load_spinner.offset_bottom = 25.0
	root.add_child(load_spinner)

	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(pc1_monitor_overlay) or not is_instance_valid(root):
		return
	if is_instance_valid(load_spinner):
		load_spinner.queue_free()

	# Step 3: WELCOME SCREEN with CIRCUIT\Administrator
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	if welcome_tex:
		screen_tex_rect.texture = welcome_tex
		_apply_screen_texture_to_pc1_3d(welcome_tex)

	var welcome_box = VBoxContainer.new()
	welcome_box.name = "WelcomeBox"
	welcome_box.anchor_left = 0.5
	welcome_box.anchor_top = 0.5
	welcome_box.anchor_right = 0.5
	welcome_box.anchor_bottom = 0.5
	welcome_box.offset_left = -200.0
	welcome_box.offset_top = 35.0
	welcome_box.offset_right = 200.0
	welcome_box.offset_bottom = 150.0
	welcome_box.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_box.add_theme_constant_override("separation", 14)
	root.add_child(welcome_box)

	var admin_lbl = Label.new()
	admin_lbl.text = "CIRCUIT\\Administrator"
	admin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	admin_lbl.add_theme_font_size_override("font_size", 34)
	admin_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1))
	admin_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	admin_lbl.add_theme_constant_override("outline_size", 6)
	welcome_box.add_child(admin_lbl)

	var enter_btn = Button.new()
	enter_btn.text = "Enter"
	enter_btn.custom_minimum_size = Vector2(140, 42)
	enter_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter_btn.add_theme_font_size_override("font_size", 18)
	enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter_btn.pressed.connect(func():
		Global.play_click()
		welcome_box.visible = false
		pc1_has_booted = true
		_coc3_2_logged_in_as_admin = true
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		if main_tex:
			screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_coc3_2_desktop(root)
		_update_task_tracker_coc3_2()
	)
	welcome_box.add_child(enter_btn)
	_update_task_tracker_coc3_2()

func _open_coc3_1_ncpa(root: Control) -> void:
	# Task 6: Opening ncpa.cpl completes Task 6 (index 5)
	if not _coc3_1_tasks_status[5]:
		_coc3_1_tasks_status[5] = true
		_coc3_1_ncpa_opened = true
		_update_task_tracker_coc3_1()
		_refresh_checklist_items_unified_active()

	var existing = root.get_node_or_null("NCPAWindow_COC3_1")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "NCPAWindow_COC3_1"
	win.custom_minimum_size = Vector2(680, 430)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -340
	win.offset_top = -215
	win.offset_right = 340
	win.offset_bottom = 215

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.13, 0.16, 0.98)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.28, 0.35, 0.45, 0.95)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 12
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# --- Title Bar ---
	var title_panel = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.10, 0.11, 0.14, 1.0)
	tb_style.corner_radius_top_left = 6
	tb_style.corner_radius_top_right = 6
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_panel.add_theme_stylebox_override("panel", tb_style)
	vbox.add_child(title_panel)

	var title_bar = HBoxContainer.new()
	title_bar.add_theme_constant_override("separation", 8)
	title_panel.add_child(title_bar)

	var title_icon = TextureRect.new()
	title_icon.custom_minimum_size = Vector2(18, 18)
	title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var net_img = load("res://assets/network_icon.png") as Texture2D
	if net_img: title_icon.texture = net_img
	title_bar.add_child(title_icon)

	var title_lbl = Label.new()
	title_lbl.text = "Network Connections"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.92, 0.94, 0.96))
	title_bar.add_child(title_lbl)

	var min_btn = Button.new()
	min_btn.text = " — "
	min_btn.flat = true
	min_btn.add_theme_font_size_override("font_size", 11)
	title_bar.add_child(min_btn)

	var max_btn = Button.new()
	max_btn.text = " ▢ "
	max_btn.flat = true
	max_btn.add_theme_font_size_override("font_size", 11)
	title_bar.add_child(max_btn)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func():
		Global.play_click()
		win.queue_free()
	)
	title_bar.add_child(close_btn)

	# --- Breadcrumb Address Bar ---
	var address_panel = PanelContainer.new()
	var ap_style = StyleBoxFlat.new()
	ap_style.bg_color = Color(0.15, 0.17, 0.21, 1.0)
	ap_style.border_width_bottom = 1
	ap_style.border_color = Color(0.22, 0.25, 0.32)
	ap_style.content_margin_left = 10
	ap_style.content_margin_right = 10
	ap_style.content_margin_top = 4
	ap_style.content_margin_bottom = 4
	address_panel.add_theme_stylebox_override("panel", ap_style)
	vbox.add_child(address_panel)

	var address_hbox = HBoxContainer.new()
	address_hbox.add_theme_constant_override("separation", 10)
	address_panel.add_child(address_hbox)

	var path_lbl = Label.new()
	path_lbl.text = "Control Panel  ›  Network and Internet  ›  Network Connections"
	path_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	path_lbl.add_theme_font_size_override("font_size", 11)
	path_lbl.add_theme_color_override("font_color", Color(0.8, 0.85, 0.9))
	address_hbox.add_child(path_lbl)

	var search_lbl = Label.new()
	search_lbl.text = "Search Network Connections"
	search_lbl.add_theme_font_size_override("font_size", 10)
	search_lbl.add_theme_color_override("font_color", Color(0.55, 0.6, 0.68))
	address_hbox.add_child(search_lbl)

	# --- Toolbar ---
	var toolbar_panel = PanelContainer.new()
	var tp_style = StyleBoxFlat.new()
	tp_style.bg_color = Color(0.13, 0.15, 0.18, 1.0)
	tp_style.border_width_bottom = 1
	tp_style.border_color = Color(0.2, 0.23, 0.28)
	tp_style.content_margin_left = 12
	tp_style.content_margin_right = 12
	tp_style.content_margin_top = 4
	tp_style.content_margin_bottom = 4
	toolbar_panel.add_theme_stylebox_override("panel", tp_style)
	vbox.add_child(toolbar_panel)

	var toolbar_lbl = Label.new()
	toolbar_lbl.text = "Organize  |  Disable this network device  |  Diagnose this connection  |  Change settings of this connection"
	toolbar_lbl.add_theme_font_size_override("font_size", 10)
	toolbar_lbl.add_theme_color_override("font_color", Color(0.65, 0.72, 0.8))
	toolbar_panel.add_child(toolbar_lbl)

	# --- Content Area (Ethernet Adapter Card) ---
	var content_margin = MarginContainer.new()
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_margin.add_theme_constant_override("margin_left", 16)
	content_margin.add_theme_constant_override("margin_top", 16)
	content_margin.add_theme_constant_override("margin_right", 16)
	content_margin.add_theme_constant_override("margin_bottom", 16)
	vbox.add_child(content_margin)

	var adapter_card = PanelContainer.new()
	adapter_card.custom_minimum_size = Vector2(0, 85)
	var ac_sb = StyleBoxFlat.new()
	ac_sb.bg_color = Color(0.16, 0.18, 0.24, 0.95)
	ac_sb.border_color = Color(0.28, 0.38, 0.52)
	ac_sb.border_width_left = 1
	ac_sb.border_width_top = 1
	ac_sb.border_width_right = 1
	ac_sb.border_width_bottom = 1
	ac_sb.set_corner_radius_all(6)
	ac_sb.content_margin_left = 14
	ac_sb.content_margin_right = 14
	ac_sb.content_margin_top = 10
	ac_sb.content_margin_bottom = 10
	adapter_card.add_theme_stylebox_override("panel", ac_sb)
	content_margin.add_child(adapter_card)

	var ac_hbox = HBoxContainer.new()
	ac_hbox.add_theme_constant_override("separation", 16)
	ac_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	adapter_card.add_child(ac_hbox)

	var card_icon = TextureRect.new()
	card_icon.custom_minimum_size = Vector2(48, 48)
	card_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	card_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	if net_img: card_icon.texture = net_img
	ac_hbox.add_child(card_icon)

	var info_vbox = VBoxContainer.new()
	info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	info_vbox.add_theme_constant_override("separation", 3)

	var name_lbl = Label.new()
	name_lbl.text = "Ethernet"
	name_lbl.add_theme_font_size_override("font_size", 14)
	name_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	info_vbox.add_child(name_lbl)

	var status_lbl = Label.new()
	status_lbl.text = "Network cable connected"
	status_lbl.add_theme_color_override("font_color", Color(0.35, 0.9, 0.5))
	status_lbl.add_theme_font_size_override("font_size", 11)
	info_vbox.add_child(status_lbl)

	var device_lbl = Label.new()
	device_lbl.text = "Realtek PCIe GbE Family Controller"
	device_lbl.add_theme_color_override("font_color", Color(0.65, 0.7, 0.78))
	device_lbl.add_theme_font_size_override("font_size", 10.5)
	info_vbox.add_child(device_lbl)

	ac_hbox.add_child(info_vbox)

	var props_btn = Button.new()
	props_btn.text = " Properties "
	props_btn.custom_minimum_size = Vector2(110, 34)
	props_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	props_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var pb_style = StyleBoxFlat.new()
	pb_style.bg_color = Color(0.2, 0.24, 0.32, 1.0)
	pb_style.border_color = Color(0.35, 0.45, 0.6)
	pb_style.set_border_width_all(1)
	pb_style.set_corner_radius_all(4)
	props_btn.add_theme_stylebox_override("normal", pb_style)
	props_btn.pressed.connect(func():
		Global.play_click()
		_open_coc3_1_ipv4_properties(root)
	)
	ac_hbox.add_child(props_btn)

func _is_valid_ipv4_octet_range(ip_str: String) -> bool:
	var trimmed = ip_str.strip_edges()
	if trimmed.is_empty():
		return false
	var parts = trimmed.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		var p_clean = p.strip_edges()
		if p_clean.is_empty() or not p_clean.is_valid_int():
			return false
		var val = p_clean.to_int()
		if val < 0 or val > 255:
			return false
	return true

func _show_coc3_1_ip_warning(root: Control, custom_msg: String = "") -> void:
	var old = root.get_node_or_null("IPv4WarningDialog_COC3_1")
	if old and is_instance_valid(old):
		old.queue_free()

	var warn_win = PanelContainer.new()
	warn_win.name = "IPv4WarningDialog_COC3_1"
	warn_win.custom_minimum_size = Vector2(460, 160)
	warn_win.anchor_left = 0.5
	warn_win.anchor_top = 0.5
	warn_win.anchor_right = 0.5
	warn_win.anchor_bottom = 0.5
	warn_win.offset_left = -230
	warn_win.offset_top = -80
	warn_win.offset_right = 230
	warn_win.offset_bottom = 80

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	ws.border_width_left = 2
	ws.border_width_top = 2
	ws.border_width_right = 2
	ws.border_width_bottom = 2
	ws.border_color = Color(0.9, 0.45, 0.2, 0.95)
	ws.set_corner_radius_all(6)
	ws.shadow_color = Color(0, 0, 0, 0.6)
	ws.shadow_size = 8
	warn_win.add_theme_stylebox_override("panel", ws)

	var w_margin = MarginContainer.new()
	w_margin.add_theme_constant_override("margin_left", 16)
	w_margin.add_theme_constant_override("margin_right", 16)
	w_margin.add_theme_constant_override("margin_top", 12)
	w_margin.add_theme_constant_override("margin_bottom", 12)
	warn_win.add_child(w_margin)

	var w_vbox = VBoxContainer.new()
	w_vbox.add_theme_constant_override("separation", 10)
	w_margin.add_child(w_vbox)

	var w_title = Label.new()
	w_title.text = "⚠️ Microsoft TCP/IP - Invalid IP Configuration"
	w_title.add_theme_font_size_override("font_size", 13)
	w_title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.3))
	w_vbox.add_child(w_title)

	w_vbox.add_child(HSeparator.new())

	var w_msg = Label.new()
	w_msg.text = custom_msg if custom_msg != "" else "Invalid IP Configuration. Please check your IP Address, Subnet Mask, and Gateway. Fields cannot be left blank and numbers must be between 0 and 255."
	w_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w_msg.add_theme_font_size_override("font_size", 11)
	w_msg.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	w_vbox.add_child(w_msg)

	var w_btn_hbox = HBoxContainer.new()
	w_btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	w_vbox.add_child(w_btn_hbox)

	var ok_b = Button.new()
	ok_b.text = "  OK  "
	ok_b.custom_minimum_size = Vector2(70, 26)
	ok_b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var ok_s = StyleBoxFlat.new()
	ok_s.bg_color = Color(0.0, 0.47, 0.83, 1.0)
	ok_s.set_corner_radius_all(4)
	ok_b.add_theme_stylebox_override("normal", ok_s)
	ok_b.pressed.connect(func():
		Global.play_click()
		warn_win.queue_free()
	)
	w_btn_hbox.add_child(ok_b)

	root.add_child(warn_win)

func _open_coc3_1_ipv4_properties(root: Control) -> void:
	var existing = root.get_node_or_null("IPv4PropertiesWindow_COC3_1")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "IPv4PropertiesWindow_COC3_1"
	win.custom_minimum_size = Vector2(460, 510)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -230
	win.offset_top = -255
	win.offset_right = 230
	win.offset_bottom = 255

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.15, 0.18, 0.99)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.32, 0.45, 0.65, 0.95)
	sb.set_corner_radius_all(6)
	sb.shadow_color = Color(0, 0, 0, 0.65)
	sb.shadow_size = 14
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	win.add_child(vbox)

	# --- Title Bar ---
	var title_panel = PanelContainer.new()
	var tp_sb = StyleBoxFlat.new()
	tp_sb.bg_color = Color(0.11, 0.12, 0.15, 1.0)
	tp_sb.corner_radius_top_left = 6
	tp_sb.corner_radius_top_right = 6
	tp_sb.content_margin_left = 10
	tp_sb.content_margin_right = 8
	tp_sb.content_margin_top = 6
	tp_sb.content_margin_bottom = 6
	title_panel.add_theme_stylebox_override("panel", tp_sb)
	vbox.add_child(title_panel)

	var title_bar = HBoxContainer.new()
	title_panel.add_child(title_bar)

	var title_lbl = Label.new()
	title_lbl.text = "Internet Protocol Version 4 (TCP/IPv4) Properties"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95))
	title_bar.add_child(title_lbl)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_font_size_override("font_size", 11)
	close_btn.pressed.connect(func():
		Global.play_click()
		win.queue_free()
	)
	title_bar.add_child(close_btn)

	# --- Tab Strip ---
	var tab_bar = HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 2)
	vbox.add_child(tab_bar)

	var tab_btn = Button.new()
	tab_btn.text = "  General  "
	tab_btn.flat = false
	var tab_sb = StyleBoxFlat.new()
	tab_sb.bg_color = Color(0.18, 0.20, 0.25, 1.0)
	tab_sb.border_width_bottom = 2
	tab_sb.border_color = Color(0.0, 0.47, 0.83)
	tab_btn.add_theme_stylebox_override("normal", tab_sb)
	tab_bar.add_child(tab_btn)

	# --- Margin Body ---
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 4)
	body_margin.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(body_margin)

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 8)
	body_margin.add_child(body_vbox)

	var desc_lbl = Label.new()
	desc_lbl.text = "You can get IP settings assigned automatically if your network supports this capability. Otherwise, you need to ask your network administrator for the appropriate IP settings."
	desc_lbl.add_theme_font_size_override("font_size", 10)
	desc_lbl.add_theme_color_override("font_color", Color(0.75, 0.78, 0.84))
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_vbox.add_child(desc_lbl)

	# Radio Group for IP
	var ip_group = ButtonGroup.new()
	var is_static_init = (_coc3_1_ip != "")

	var radio_auto = CheckBox.new()
	radio_auto.text = "Obtain an IP address automatically"
	radio_auto.button_group = ip_group
	radio_auto.button_pressed = not is_static_init
	radio_auto.add_theme_font_size_override("font_size", 11)
	radio_auto.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	body_vbox.add_child(radio_auto)

	var radio_static = CheckBox.new()
	radio_static.text = "Use the following IP address:"
	radio_static.button_group = ip_group
	radio_static.button_pressed = is_static_init
	radio_static.add_theme_font_size_override("font_size", 11)
	radio_static.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	body_vbox.add_child(radio_static)

	# Indented IP Grid
	var ip_margin = MarginContainer.new()
	ip_margin.add_theme_constant_override("margin_left", 20)
	body_vbox.add_child(ip_margin)

	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	ip_margin.add_child(grid)

	# 1. IP Address
	var lbl1 = Label.new()
	lbl1.text = "IP address:"
	lbl1.add_theme_font_size_override("font_size", 11)
	grid.add_child(lbl1)

	var input_ip = LineEdit.new()
	input_ip.text = ""
	input_ip.placeholder_text = ""
	input_ip.custom_minimum_size = Vector2(200, 26)
	input_ip.editable = is_static_init
	grid.add_child(input_ip)

	# 2. Subnet Mask
	var lbl2 = Label.new()
	lbl2.text = "Subnet mask:"
	lbl2.add_theme_font_size_override("font_size", 11)
	grid.add_child(lbl2)

	var input_sub = LineEdit.new()
	input_sub.text = ""
	input_sub.placeholder_text = ""
	input_sub.custom_minimum_size = Vector2(200, 26)
	input_sub.editable = is_static_init
	grid.add_child(input_sub)

	# 3. Default Gateway
	var lbl3 = Label.new()
	lbl3.text = "Default gateway:"
	lbl3.add_theme_font_size_override("font_size", 11)
	grid.add_child(lbl3)

	var input_gw = LineEdit.new()
	input_gw.text = ""
	input_gw.placeholder_text = ""
	input_gw.custom_minimum_size = Vector2(200, 26)
	input_gw.editable = is_static_init
	grid.add_child(input_gw)

	body_vbox.add_child(HSeparator.new())

	# DNS Radios
	var dns_group = ButtonGroup.new()

	var radio_dns_auto = CheckBox.new()
	radio_dns_auto.text = "Obtain DNS server address automatically"
	radio_dns_auto.button_group = dns_group
	radio_dns_auto.button_pressed = not is_static_init
	radio_dns_auto.add_theme_font_size_override("font_size", 11)
	radio_dns_auto.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	body_vbox.add_child(radio_dns_auto)

	var radio_dns_static = CheckBox.new()
	radio_dns_static.text = "Use the following DNS server addresses:"
	radio_dns_static.button_group = dns_group
	radio_dns_static.button_pressed = is_static_init
	radio_dns_static.add_theme_font_size_override("font_size", 11)
	radio_dns_static.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	body_vbox.add_child(radio_dns_static)

	# Indented DNS Grid
	var dns_margin = MarginContainer.new()
	dns_margin.add_theme_constant_override("margin_left", 20)
	body_vbox.add_child(dns_margin)

	var grid_dns = GridContainer.new()
	grid_dns.columns = 2
	grid_dns.add_theme_constant_override("h_separation", 10)
	grid_dns.add_theme_constant_override("v_separation", 6)
	dns_margin.add_child(grid_dns)

	# 4. Preferred DNS Server
	var lbl4 = Label.new()
	lbl4.text = "Preferred DNS server:"
	lbl4.add_theme_font_size_override("font_size", 11)
	grid_dns.add_child(lbl4)

	var input_dns = LineEdit.new()
	input_dns.text = ""
	input_dns.placeholder_text = ""
	input_dns.custom_minimum_size = Vector2(200, 26)
	input_dns.editable = is_static_init
	grid_dns.add_child(input_dns)

	var lbl5 = Label.new()
	lbl5.text = "Alternate DNS server:"
	lbl5.add_theme_font_size_override("font_size", 11)
	grid_dns.add_child(lbl5)

	var input_alt = LineEdit.new()
	input_alt.text = ""
	input_alt.placeholder_text = ""
	input_alt.custom_minimum_size = Vector2(200, 26)
	input_alt.editable = is_static_init
	grid_dns.add_child(input_alt)

	# Radio Toggles
	radio_auto.toggled.connect(func(pressed: bool):
		if pressed:
			input_ip.editable = false
			input_sub.editable = false
			input_gw.editable = false
			input_ip.text = ""
			input_sub.text = ""
			input_gw.text = ""
	)
	radio_static.toggled.connect(func(pressed: bool):
		if pressed:
			input_ip.editable = true
			input_sub.editable = true
			input_gw.editable = true
			radio_dns_static.button_pressed = true
			input_ip.text = ""
			input_sub.text = ""
			input_gw.text = ""
			input_dns.text = ""
			input_alt.text = ""
	)
	radio_dns_auto.toggled.connect(func(pressed: bool):
		if pressed:
			input_dns.editable = false
			input_alt.editable = false
			input_dns.text = ""
			input_alt.text = ""
	)
	radio_dns_static.toggled.connect(func(pressed: bool):
		if pressed:
			input_dns.editable = true
			input_alt.editable = true
			input_dns.text = ""
			input_alt.text = ""
	)

	body_vbox.add_child(HSeparator.new())

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 10)

	var ok_btn = Button.new()
	ok_btn.text = "  OK  "
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var ok_sb = StyleBoxFlat.new()
	ok_sb.bg_color = Color(0.0, 0.47, 0.83, 1.0)
	ok_sb.set_corner_radius_all(4)
	ok_btn.add_theme_stylebox_override("normal", ok_sb)
	ok_btn.pressed.connect(func():
		Global.play_click()
		var typed_ip = input_ip.text.strip_edges()
		var typed_sub = input_sub.text.strip_edges()
		var typed_gw = input_gw.text.strip_edges()
		var typed_dns = input_dns.text.strip_edges()

		var is_static = radio_static.button_pressed
		var has_blank = (typed_ip.is_empty() or typed_sub.is_empty() or typed_gw.is_empty())
		var valid_ip_octets = _is_valid_ipv4_octet_range(typed_ip)
		var valid_sub_octets = _is_valid_ipv4_octet_range(typed_sub)
		var valid_gw_octets = _is_valid_ipv4_octet_range(typed_gw)
		var valid_dns_octets = (typed_dns.is_empty() or _is_valid_ipv4_octet_range(typed_dns))

		var is_correct = (
			is_static
			and not has_blank
			and valid_ip_octets
			and valid_sub_octets
			and valid_gw_octets
			and valid_dns_octets
			and typed_ip == "192.168.2.2"
			and typed_sub == "255.255.255.0"
			and typed_gw == "192.168.2.1"
		)

		if is_correct:
			_coc3_1_ip = typed_ip
			_coc3_1_subnet = typed_sub
			_coc3_1_gateway = typed_gw
			_coc3_1_dns = typed_dns
			_coc3_1_tasks_status[6] = true
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()

			# Auto-close the ncpa.cpl window smoothly on that single click
			var ncpa_win = root.get_node_or_null("NCPAWindow_COC3_1")
			if ncpa_win and is_instance_valid(ncpa_win):
				ncpa_win.queue_free()

			win.queue_free()
		else:
			# Keep Task 6 unchecked and display "Invalid IP Configuration" warning dialog
			_coc3_1_tasks_status[6] = false
			_coc3_1_ip = ""
			_update_task_tracker_coc3_1()
			_refresh_checklist_items_unified_active()

			var warning_text = "Invalid IP Configuration. Please check your IP Address, Subnet Mask, and Gateway."
			if has_blank or not is_static:
				warning_text = "Invalid IP Configuration: Required fields cannot be left blank. Please specify an IP address, subnet mask, and default gateway."
			elif not valid_ip_octets or not valid_sub_octets or not valid_gw_octets or not valid_dns_octets:
				warning_text = "Invalid IP Configuration: IP addresses must contain 4 numbers separated by dots, with each number between 0 and 255."
			elif typed_ip != "192.168.2.2" or typed_sub != "255.255.255.0" or typed_gw != "192.168.2.1":
				warning_text = "Invalid IP Configuration: The required static IP configuration is IP 192.168.2.2, Subnet 255.255.255.0, Gateway 192.168.2.1."

			_show_coc3_1_ip_warning(root, warning_text)
	)
	btn_hbox.add_child(ok_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = " Cancel "
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	cancel_btn.pressed.connect(func():
		Global.play_click()
		win.queue_free()
	)
	btn_hbox.add_child(cancel_btn)
	body_vbox.add_child(btn_hbox)

func _open_coc3_1_cmd(root: Control) -> void:
	var existing = root.get_node_or_null("CMDWindow_COC3_1")
	if existing and is_instance_valid(existing):
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "CMDWindow_COC3_1"
	win.custom_minimum_size = Vector2(720, 440)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -360
	win.offset_top = -220
	win.offset_right = 360
	win.offset_bottom = 220

	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.04, 0.05, 0.08, 0.99)
	sb.border_width_left = 1
	sb.border_width_right = 1
	sb.border_width_top = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(0.3, 0.4, 0.55, 0.95)
	sb.set_corner_radius_all(6)
	win.add_theme_stylebox_override("panel", sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	win.add_child(vbox)

	# --- Title Bar ---
	var title_panel = PanelContainer.new()
	var tp_sb = StyleBoxFlat.new()
	tp_sb.bg_color = Color(0.12, 0.14, 0.18, 1.0)
	tp_sb.corner_radius_top_left = 6
	tp_sb.corner_radius_top_right = 6
	tp_sb.content_margin_left = 10
	tp_sb.content_margin_right = 8
	tp_sb.content_margin_top = 4
	tp_sb.content_margin_bottom = 4
	title_panel.add_theme_stylebox_override("panel", tp_sb)
	vbox.add_child(title_panel)

	var title_bar = HBoxContainer.new()
	title_bar.add_theme_constant_override("separation", 8)
	title_panel.add_child(title_bar)

	var title_icon = TextureRect.new()
	title_icon.custom_minimum_size = Vector2(16, 16)
	title_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var term_img = load("res://assets/terminal_icon.png") as Texture2D
	if term_img: title_icon.texture = term_img
	title_bar.add_child(title_icon)

	var title_lbl = Label.new()
	title_lbl.text = "Administrator: Command Prompt"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 12)
	title_lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	title_bar.add_child(title_lbl)

	var min_btn = Button.new()
	min_btn.text = " — "
	min_btn.flat = true
	title_bar.add_child(min_btn)

	var max_btn = Button.new()
	max_btn.text = " ▢ "
	max_btn.flat = true
	title_bar.add_child(max_btn)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.pressed.connect(func():
		Global.play_click()
		win.queue_free()
	)
	title_bar.add_child(close_btn)

	# --- CMD Console Output Scroll ---
	var scroll = ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(scroll)

	var console_out = RichTextLabel.new()
	console_out.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	console_out.size_flags_vertical = Control.SIZE_EXPAND_FILL
	console_out.bbcode_enabled = true
	console_out.scroll_following = true
	scroll.add_child(console_out)

	console_out.append_text("Microsoft Windows [Version 10.0.19045.3803]\n(c) Microsoft Corporation. All rights reserved.\n\n")

	# --- Input Prompt HBox ---
	var input_hbox = HBoxContainer.new()
	var prompt_lbl = Label.new()
	prompt_lbl.text = "C:\\Windows\\system32>"
	prompt_lbl.add_theme_font_size_override("font_size", 13)
	prompt_lbl.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	input_hbox.add_child(prompt_lbl)

	var input_line = LineEdit.new()
	input_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	input_line.custom_minimum_size = Vector2(0, 30)
	input_hbox.add_child(input_line)
	vbox.add_child(input_hbox)

	input_line.text_submitted.connect(func(cmd_text: String):
		var clean_cmd = cmd_text.strip_edges()
		input_line.text = ""
		if clean_cmd.is_empty():
			console_out.append_text("C:\\Windows\\system32>\n")
			return

		console_out.append_text("C:\\Windows\\system32> %s\n" % clean_cmd)
		var lower_cmd = clean_cmd.to_lower()

		if lower_cmd == "ipconfig" or lower_cmd == "ipconfig /all":
			if _coc3_1_tasks_status[6] and _coc3_1_ip == "192.168.2.2":
				console_out.append_text("\nWindows IP Configuration\n\nEthernet adapter Ethernet:\n\n   Connection-specific DNS Suffix  . : \n   IPv4 Address. . . . . . . . . . . : 192.168.2.2\n   Subnet Mask . . . . . . . . . . . : %s\n   Default Gateway . . . . . . . . . : %s\n\n" % [_coc3_1_subnet, _coc3_1_gateway])
				_coc3_1_pc1_ipconfig_done = true
			else:
				var current_ip = _coc3_1_ip if (_coc3_1_ip != "" and _coc3_1_tasks_status[6]) else "0.0.0.0"
				var current_sub = _coc3_1_subnet if (_coc3_1_subnet != "" and _coc3_1_tasks_status[6]) else "0.0.0.0"
				var current_gw = _coc3_1_gateway if (_coc3_1_gateway != "" and _coc3_1_tasks_status[6]) else "0.0.0.0"
				console_out.append_text("\nWindows IP Configuration\n\nEthernet adapter Ethernet:\n\n   Connection-specific DNS Suffix  . : \n   IPv4 Address. . . . . . . . . . . : %s\n   Subnet Mask . . . . . . . . . . . : %s\n   Default Gateway . . . . . . . . . : %s\n\n" % [current_ip, current_sub, current_gw])

		elif lower_cmd == "ping" or lower_cmd.begins_with("ping "):
			var target_ip = clean_cmd.substr(4).strip_edges()
			if target_ip == "":
				console_out.append_text("\nUsage: ping [-t] [-a] [-n count] [-l size] target_name\n\n")
			elif _coc3_1_tasks_status[6] and _coc3_1_ip == "192.168.2.2" and (target_ip == "192.168.2.1" or target_ip == "192.168.2.2"):
				var ping_reply = "Pinging %s with 32 bytes of data:\nReply from %s: bytes=32 time=1ms TTL=128\nReply from %s: bytes=32 time=1ms TTL=128\nReply from %s: bytes=32 time=1ms TTL=128\nReply from %s: bytes=32 time=1ms TTL=128\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0%% loss),\nApproximate round trip times in milli-seconds:\n    Minimum = 1ms, Maximum = 1ms, Average = 1ms\n\n[SUCCESS] Network configuration verified!\n\n" % [target_ip, target_ip, target_ip, target_ip, target_ip, target_ip]
				console_out.append_text("\n" + ping_reply)
				_coc3_1_pc1_ping_done = true
				if not _coc3_1_tasks_status[7]:
					_coc3_1_tasks_status[7] = true
					_update_task_tracker_coc3_1()
					_refresh_checklist_items_unified_active()
					# Keep CMD output visible for 3.0 seconds, then display completion modal over monitor
					get_tree().create_timer(3.0).timeout.connect(func():
						if is_coc3_1:
							_show_coc3_1_completion_modal(root)
					)
			else:
				var ping_fail = "Pinging %s with 32 bytes of data:\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for %s:\n    Packets: Sent = 4, Received = 0, Lost = 4 (100%% loss),\n\n" % [target_ip, target_ip]
				console_out.append_text("\n" + ping_fail)
				_coc3_1_tasks_status[7] = false
				_update_task_tracker_coc3_1()
				_refresh_checklist_items_unified_active()

		elif lower_cmd == "cls":
			console_out.clear()
		else:
			console_out.append_text("'%s' is not recognized as an internal or external command, operable program or batch file.\n\n" % clean_cmd)
	)

func _check_coc3_1_overall_completion() -> void:
	pass

func _show_coc3_1_completion_modal(_target_container: Control = null) -> void:
	if _is_coc3_1_completed:
		return
	_is_coc3_1_completed = true
	Global.update_quest_progress(31, 100.0)

	# Close monitor overlays if open
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()
		_monitor_overlay = null

	# Close any open windows
	var cmd_w = find_child("CMDWindow_COC3_1", true, false)
	if cmd_w: cmd_w.queue_free()
	var ncpa_w = find_child("NCPAWindow_COC3_1", true, false)
	if ncpa_w: ncpa_w.queue_free()
	var ip_w = find_child("IPv4PropertiesWindow_COC3_1", true, false)
	if ip_w: ip_w.queue_free()

	# Hide entire 3D UI layer so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair:
		crosshair = find_child("Crosshair", true, false)
	if crosshair:
		crosshair.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
		if pause_btn is BaseButton:
			pause_btn.disabled = true

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Remove Task Progress Tracker layer and panel completely
	var tracker_layer = get_node_or_null("COC3_1_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC3_1_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC3_1_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 2.4 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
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
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 3.1 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Set Static IP Address on PC 1\nStatus: SUCCESS!\n\nSuccessfully connected PC 1 LAN cable, powered on server switch & UPS, configured static IP 192.168.2.2 in ncpa.cpl, and verified network configuration via ipconfig and ping."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(260, 42)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

func _show_coc3_2_completion_modal(target_container: Control = null) -> void:
	_is_coc3_2_completed = true

	# Close Server Manager window if open
	if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
		pc1_server_manager_window.queue_free()

	# Hide entire 3D UI layer so nothing behind is visible
	var ui_node = get_node_or_null("UI")
	if ui_node:
		ui_node.visible = false

	var crosshair = get_node_or_null("UI/Crosshair")
	if not crosshair:
		crosshair = find_child("Crosshair", true, false)
	if crosshair:
		crosshair.visible = false

	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.hide()

	var pause_btn = get_node_or_null("UI/PauseButton")
	if not pause_btn: pause_btn = find_child("PauseButton", true, false)
	if pause_btn:
		pause_btn.visible = false
		if pause_btn is BaseButton:
			pause_btn.disabled = true

	# Remove Pause Menu if Escape was pressed
	var pause_menu = get_node_or_null("PauseMenuCanvas")
	if pause_menu:
		pause_menu.queue_free()

	# Remove Task Progress Tracker layer and panel completely
	var tracker_layer = get_node_or_null("COC3_2_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.hide()
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop to lock/block background interactions
	var modal_layer = get_node_or_null("COC3_2_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC3_2_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 1.1 - 2.4 and COC 3.1 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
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
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 3.2 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Install AD-DS & Promote Domain Controller (circuit.local)\nStatus: SUCCESS!\n\nSuccessfully installed Active Directory Domain Services (AD-DS), configured new forest root domain circuit.local, set DSRM password, promoted server to Domain Controller, restarted server, and logged in as CIRCUIT\\Administrator."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(260, 42)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

func _show_pc1_toast(msg: String) -> void:
	if is_coc3_3:
		# Completely suppress bottom-right sliding error toast banner in COC 3.3
		return
	super._show_pc1_toast(msg)

func _dismiss_coc3_3_warning_toast() -> void:
	if not is_coc3_3:
		return
	var targets: Array = []
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		var t1 = pc1_monitor_overlay.find_child("COC3_3_WarningToast", true, false)
		if t1: targets.append(t1)
		var t2 = pc1_monitor_overlay.find_child("COC3_3_WarningDialog", true, false)
		if t2: targets.append(t2)
	var ui = get_node_or_null("UI")
	if ui:
		var t3 = ui.find_child("COC3_3_WarningToast", true, false)
		if t3: targets.append(t3)
		var t4 = ui.find_child("COC3_3_WarningDialog", true, false)
		if t4: targets.append(t4)
	if pc1_new_user_wizard and is_instance_valid(pc1_new_user_wizard):
		var t5 = pc1_new_user_wizard.find_child("COC3_3_WarningDialog", true, false)
		if t5: targets.append(t5)
		var t6 = pc1_new_user_wizard.find_child("COC3_3_WarningToast", true, false)
		if t6: targets.append(t6)
	for t in targets:
		if is_instance_valid(t):
			t.queue_free()

func _show_coc3_3_warning_toast(msg_text: String, title_text: String = "Active Directory Domain Services") -> void:
	if not is_coc3_3:
		return
	_dismiss_coc3_3_warning_toast()

	var target_parent: Node = null
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		target_parent = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if not target_parent:
			target_parent = pc1_monitor_overlay
	if not target_parent:
		target_parent = get_node_or_null("UI")
	if not target_parent:
		target_parent = self

	var toast = PanelContainer.new()
	toast.name = "COC3_3_WarningToast"
	toast.mouse_filter = Control.MOUSE_FILTER_STOP
	toast.anchor_left = 1.0
	toast.anchor_right = 1.0
	toast.anchor_top = 1.0
	toast.anchor_bottom = 1.0
	toast.offset_left = -390.0
	toast.offset_right = -20.0
	toast.offset_top = -125.0
	toast.offset_bottom = -50.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.13, 0.17, 0.98)
	style.border_color = Color(0.96, 0.60, 0.18, 0.95)
	style.border_width_left = 3
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 10
	toast.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	toast.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	margin.add_child(vbox)

	var h_top = HBoxContainer.new()
	h_top.add_theme_constant_override("separation", 6)

	var icon_lbl = Label.new()
	icon_lbl.text = "⚠️"
	icon_lbl.add_theme_font_size_override("font_size", 13)
	h_top.add_child(icon_lbl)

	var t_lbl = Label.new()
	t_lbl.text = title_text
	t_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t_lbl.add_theme_font_size_override("font_size", 11)
	t_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.8))
	h_top.add_child(t_lbl)

	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.flat = true
	close_btn.custom_minimum_size = Vector2(20, 20)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	close_btn.add_theme_font_size_override("font_size", 10)
	close_btn.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
	close_btn.add_theme_color_override("font_hover_color", Color(1.0, 0.35, 0.35))
	close_btn.pressed.connect(func():
		_dismiss_coc3_3_warning_toast()
	)
	h_top.add_child(close_btn)
	vbox.add_child(h_top)

	var msg_lbl = Label.new()
	msg_lbl.text = msg_text
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 10)
	msg_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.94))
	vbox.add_child(msg_lbl)

	target_parent.add_child(toast)

	toast.modulate.a = 0.0
	var tw_in = toast.create_tween()
	tw_in.tween_property(toast, "modulate:a", 1.0, 0.25).set_trans(Tween.TRANS_SINE)

	var timer = toast.get_tree().create_timer(4.0)
	timer.timeout.connect(func():
		if is_instance_valid(toast):
			var tw_out = toast.create_tween()
			tw_out.tween_property(toast, "modulate:a", 0.0, 0.4).set_trans(Tween.TRANS_SINE)
			tw_out.finished.connect(func():
				if is_instance_valid(toast):
					toast.queue_free()
			)
	)

func _show_coc3_3_warning_dialog(parent_win: Control, title_text: String, msg_text: String, on_ok_callback: Callable = Callable()) -> void:
	if not is_coc3_3:
		return
	_dismiss_coc3_3_warning_toast()

	var target_parent: Node = null
	if parent_win and is_instance_valid(parent_win):
		target_parent = parent_win
	elif pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		target_parent = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if not target_parent:
			target_parent = pc1_monitor_overlay
	if not target_parent:
		target_parent = get_node_or_null("UI")
	if not target_parent:
		target_parent = self

	var old = target_parent.find_child("COC3_3_WarningDialog", true, false)
	if old and is_instance_valid(old):
		old.queue_free()

	# Authentic Centered Windows Modal Dialog
	var modal_backdrop = PanelContainer.new()
	modal_backdrop.name = "COC3_3_WarningDialog"
	modal_backdrop.anchors_preset = Control.PRESET_FULL_RECT
	modal_backdrop.anchor_left = 0.0
	modal_backdrop.anchor_top = 0.0
	modal_backdrop.anchor_right = 1.0
	modal_backdrop.anchor_bottom = 1.0
	modal_backdrop.offset_left = 0.0
	modal_backdrop.offset_top = 0.0
	modal_backdrop.offset_right = 0.0
	modal_backdrop.offset_bottom = 0.0
	modal_backdrop.mouse_filter = Control.MOUSE_FILTER_STOP

	var bd_style = StyleBoxFlat.new()
	bd_style.bg_color = Color(0, 0, 0, 0.5)
	modal_backdrop.add_theme_stylebox_override("panel", bd_style)

	var dlg = PanelContainer.new()
	dlg.name = "DialogBox"
	dlg.custom_minimum_size = Vector2(420, 160)
	dlg.anchors_preset = Control.PRESET_CENTER
	dlg.anchor_left = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -210.0
	dlg.offset_top = -80.0
	dlg.offset_right = 210.0
	dlg.offset_bottom = 80.0

	var dlg_style = StyleBoxFlat.new()
	dlg_style.bg_color = Color(0.13, 0.15, 0.19, 0.99)
	dlg_style.border_color = Color(0.35, 0.45, 0.60, 0.95)
	dlg_style.border_width_left = 1
	dlg_style.border_width_top = 1
	dlg_style.border_width_right = 1
	dlg_style.border_width_bottom = 1
	dlg_style.set_corner_radius_all(6)
	dlg_style.shadow_color = Color(0, 0, 0, 0.7)
	dlg_style.shadow_size = 18
	dlg.add_theme_stylebox_override("panel", dlg_style)
	modal_backdrop.add_child(dlg)

	var dvbox = VBoxContainer.new()
	dvbox.add_theme_constant_override("separation", 0)
	dlg.add_child(dvbox)

	var tb = PanelContainer.new()
	tb.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())
	var tb_hbox = HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 8)

	var t_icon = Label.new()
	t_icon.text = "⚠️"
	t_icon.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(t_icon)

	var t_lbl = Label.new()
	t_lbl.text = title_text
	t_lbl.add_theme_font_size_override("font_size", 12)
	t_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	tb_hbox.add_child(t_lbl)

	var sp = Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(sp)

	var close_func = func():
		Global.play_click()
		if is_instance_valid(modal_backdrop):
			modal_backdrop.queue_free()
		if on_ok_callback.is_valid():
			on_ok_callback.call()

	var c_btn = _create_unified_close_button(close_func)
	tb_hbox.add_child(c_btn)
	tb.add_child(tb_hbox)
	dvbox.add_child(tb)

	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 18)
	content_margin.add_theme_constant_override("margin_right", 18)
	content_margin.add_theme_constant_override("margin_top", 14)
	content_margin.add_theme_constant_override("margin_bottom", 14)
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	dvbox.add_child(content_margin)

	var cvbox = VBoxContainer.new()
	cvbox.add_theme_constant_override("separation", 12)
	content_margin.add_child(cvbox)

	var msg_lbl = Label.new()
	msg_lbl.text = msg_text
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 11)
	msg_lbl.add_theme_color_override("font_color", Color(0.88, 0.91, 0.96))
	msg_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	cvbox.add_child(msg_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END

	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(85, 28)
	ok_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_action_button(ok_btn, true)
	ok_btn.pressed.connect(close_func)
	btn_hbox.add_child(ok_btn)
	cvbox.add_child(btn_hbox)

	modal_backdrop.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and (ev.keycode == KEY_ENTER or ev.keycode == KEY_KP_ENTER or ev.keycode == KEY_ESCAPE):
			close_func.call()
	)

	target_parent.add_child(modal_backdrop)
	ok_btn.grab_focus()

func _open_pc1_aduc_window() -> void:
	if not is_coc3_3:
		super._open_pc1_aduc_window()
		return

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return

	if pc1_aduc_window and is_instance_valid(pc1_aduc_window):
		pc1_aduc_window.visible = true
		root.move_child(pc1_aduc_window, root.get_child_count() - 1)
		_refresh_aduc_user_list()
		_check_coc3_3_task1_hook()
		return

	pc1_aduc_window = PanelContainer.new()
	pc1_aduc_window.name = "ADUCWindow"
	pc1_aduc_window.custom_minimum_size = Vector2(740, 480)
	pc1_aduc_window.anchors_preset = Control.PRESET_CENTER
	pc1_aduc_window.anchor_left = 0.5
	pc1_aduc_window.anchor_top = 0.5
	pc1_aduc_window.anchor_right = 0.5
	pc1_aduc_window.anchor_bottom = 0.5
	pc1_aduc_window.offset_left = -370.0
	pc1_aduc_window.offset_top = -240.0
	pc1_aduc_window.offset_right = 370.0
	pc1_aduc_window.offset_bottom = 240.0
	pc1_aduc_window.add_theme_stylebox_override("panel", _get_unified_dark_window_style())

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_aduc_window.add_child(vbox)

	# Title bar
	var title_bar = PanelContainer.new()
	title_bar.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Active Directory Users and Computers"
	title_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = _create_unified_close_button(func():
		pc1_aduc_window.visible = false
	)
	tb_hbox.add_child(close_btn)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_aduc_window)

	# Action Toolbar - Static Visual Headers (Dark Theme)
	var toolbar = PanelContainer.new()
	var tool_style = StyleBoxFlat.new()
	tool_style.bg_color = Color(0.14, 0.16, 0.20, 1.0)
	tool_style.content_margin_left = 10
	tool_style.content_margin_right = 10
	tool_style.content_margin_top = 4
	tool_style.content_margin_bottom = 4
	tool_style.border_width_bottom = 1
	tool_style.border_color = Color(0.2, 0.25, 0.32, 0.8)
	toolbar.add_theme_stylebox_override("panel", tool_style)

	var tool_hbox = HBoxContainer.new()
	tool_hbox.add_theme_constant_override("separation", 16)
	var static_headers = ["File", "Action", "View", "Help"]
	for h in static_headers:
		var h_lbl = Label.new()
		h_lbl.text = h
		h_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
		h_lbl.add_theme_font_size_override("font_size", 11)
		tool_hbox.add_child(h_lbl)
	toolbar.add_child(tool_hbox)
	vbox.add_child(toolbar)

	# Body Split
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_hbox.add_theme_constant_override("separation", 0)

	# Left Tree Panel
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(190, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.10, 0.12, 0.15, 1.0)
	lp_style.content_margin_left = 10
	lp_style.content_margin_top = 10
	lp_style.content_margin_right = 10
	lp_style.content_margin_bottom = 10
	lp_style.border_width_right = 1
	lp_style.border_color = Color(0.2, 0.25, 0.32, 0.8)
	left_panel.add_theme_stylebox_override("panel", lp_style)

	var tree_vbox = VBoxContainer.new()
	tree_vbox.add_theme_constant_override("separation", 6)

	var dom_hbox = HBoxContainer.new()
	dom_hbox.mouse_filter = Control.MOUSE_FILTER_PASS
	var toggle_lbl = Label.new()
	toggle_lbl.text = "▼"
	toggle_lbl.add_theme_font_size_override("font_size", 10)
	toggle_lbl.add_theme_color_override("font_color", Color(0.5, 0.7, 1.0))
	dom_hbox.add_child(toggle_lbl)

	var dom_lbl = Label.new()
	dom_lbl.text = " circuit.local"
	dom_lbl.add_theme_font_size_override("font_size", 12)
	dom_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	dom_hbox.add_child(dom_lbl)
	dom_hbox.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed:
			Global.play_click()
			_check_coc3_3_task2_hook()
	)
	tree_vbox.add_child(dom_hbox)

	var folders = ["Builtin", "Computers", "Domain Controllers", "ForeignSecurityPrincipals", "Managed Service Accounts", "Users"]
	for f_name in folders:
		var f_hbox = HBoxContainer.new()
		f_hbox.name = "FolderRow_" + f_name
		f_hbox.add_theme_constant_override("separation", 4)
		f_hbox.mouse_filter = Control.MOUSE_FILTER_PASS

		var indent_space = Control.new()
		indent_space.custom_minimum_size = Vector2(16, 0)
		indent_space.mouse_filter = Control.MOUSE_FILTER_PASS
		f_hbox.add_child(indent_space)

		var fl_btn = Button.new()
		fl_btn.name = "FolderBtn_" + f_name
		fl_btn.text = "📁 " + f_name
		fl_btn.flat = true
		fl_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		fl_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		fl_btn.add_theme_font_size_override("font_size", 11)
		fl_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

		if f_name == "Users":
			fl_btn.add_theme_color_override("font_color", Color(0.35, 0.85, 1.0))
			var sel_sb = StyleBoxFlat.new()
			sel_sb.bg_color = Color(0.18, 0.28, 0.42, 0.95)
			sel_sb.set_corner_radius_all(3)
			sel_sb.content_margin_left = 4
			sel_sb.content_margin_right = 4
			fl_btn.add_theme_stylebox_override("focus", sel_sb)
			fl_btn.add_theme_stylebox_override("hover", sel_sb)
		else:
			fl_btn.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))

		var on_select_folder = func():
			Global.play_click()
			if f_name == "Users":
				var sel_sb = StyleBoxFlat.new()
				sel_sb.bg_color = Color(0.18, 0.28, 0.42, 0.95)
				sel_sb.set_corner_radius_all(3)
				sel_sb.content_margin_left = 4
				sel_sb.content_margin_right = 4
				fl_btn.add_theme_stylebox_override("normal", sel_sb)
				_check_coc3_3_task2_hook()
				_refresh_aduc_user_list()

		var on_folder_right_clicked = func():
			Global.play_click()
			if f_name == "Users":
				_check_coc3_3_task2_hook()
			_open_aduc_folder_context_menu(f_name, fl_btn)

		fl_btn.pressed.connect(on_select_folder)
		fl_btn.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_LEFT:
					on_select_folder.call()
				elif event.button_index == MOUSE_BUTTON_RIGHT:
					on_folder_right_clicked.call()
		)
		f_hbox.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed:
				if event.button_index == MOUSE_BUTTON_LEFT:
					on_select_folder.call()
				elif event.button_index == MOUSE_BUTTON_RIGHT:
					on_folder_right_clicked.call()
		)
		f_hbox.add_child(fl_btn)

		if f_name == "Users":
			var dots_btn = Button.new()
			dots_btn.text = "⋮"
			dots_btn.flat = true
			dots_btn.custom_minimum_size = Vector2(20, 20)
			dots_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			dots_btn.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
			dots_btn.pressed.connect(func():
				_check_coc3_3_task2_hook()
				on_folder_right_clicked.call()
			)
			f_hbox.add_child(dots_btn)

		tree_vbox.add_child(f_hbox)

	left_panel.add_child(tree_vbox)
	body_hbox.add_child(left_panel)

	# Right Accounts List Panel
	var right_panel = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var rp_style = StyleBoxFlat.new()
	rp_style.bg_color = Color(0.08, 0.09, 0.12, 1.0)
	right_panel.add_theme_stylebox_override("panel", rp_style)

	var right_vbox = VBoxContainer.new()
	right_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_vbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_vbox.add_theme_constant_override("separation", 0)

	# Header bar / Breadcrumb
	var breadcrumb_bar = PanelContainer.new()
	var bb_style = StyleBoxFlat.new()
	bb_style.bg_color = Color(0.12, 0.14, 0.18, 1.0)
	bb_style.content_margin_left = 12
	bb_style.content_margin_right = 12
	bb_style.content_margin_top = 6
	bb_style.content_margin_bottom = 6
	bb_style.border_width_bottom = 1
	bb_style.border_color = Color(0.2, 0.25, 0.32, 0.8)
	breadcrumb_bar.add_theme_stylebox_override("panel", bb_style)

	var bc_hbox = HBoxContainer.new()
	var bc_lbl = Label.new()
	bc_lbl.text = "circuit.local / Users"
	bc_lbl.add_theme_font_size_override("font_size", 11)
	bc_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
	bc_hbox.add_child(bc_lbl)

	var bc_sp = Control.new()
	bc_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bc_hbox.add_child(bc_sp)

	var new_user_top_btn = Button.new()
	new_user_top_btn.text = "➕ New User"
	new_user_top_btn.flat = true
	new_user_top_btn.add_theme_font_size_override("font_size", 11)
	new_user_top_btn.add_theme_color_override("font_color", Color(0.3, 0.9, 0.5))
	new_user_top_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	new_user_top_btn.pressed.connect(func():
		Global.play_click()
		_check_coc3_3_task2_hook()
		_open_pc1_new_user_wizard()
	)
	bc_hbox.add_child(new_user_top_btn)
	breadcrumb_bar.add_child(bc_hbox)
	right_vbox.add_child(breadcrumb_bar)

	# Column Table Header
	var col_header = PanelContainer.new()
	var ch_style = StyleBoxFlat.new()
	ch_style.bg_color = Color(0.14, 0.16, 0.21, 1.0)
	ch_style.content_margin_left = 12
	ch_style.content_margin_right = 12
	ch_style.content_margin_top = 4
	ch_style.content_margin_bottom = 4
	col_header.add_theme_stylebox_override("panel", ch_style)

	var col_hbox = HBoxContainer.new()
	var ch_name = Label.new()
	ch_name.text = "Name"
	ch_name.custom_minimum_size = Vector2(160, 0)
	ch_name.add_theme_font_size_override("font_size", 11)
	ch_name.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
	col_hbox.add_child(ch_name)

	var ch_type = Label.new()
	ch_type.text = "Type"
	ch_type.custom_minimum_size = Vector2(100, 0)
	ch_type.add_theme_font_size_override("font_size", 11)
	ch_type.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
	col_hbox.add_child(ch_type)

	var ch_desc = Label.new()
	ch_desc.text = "Description"
	ch_desc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch_desc.clip_text = true
	ch_desc.add_theme_font_size_override("font_size", 11)
	ch_desc.add_theme_color_override("font_color", Color(0.7, 0.75, 0.82))
	col_hbox.add_child(ch_desc)
	col_header.add_child(col_hbox)
	right_vbox.add_child(col_header)

	# Scroll list
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll_margin = MarginContainer.new()
	scroll_margin.add_theme_constant_override("margin_left", 8)
	scroll_margin.add_theme_constant_override("margin_right", 8)
	scroll_margin.add_theme_constant_override("margin_top", 6)
	scroll_margin.add_theme_constant_override("margin_bottom", 6)
	scroll_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var user_vbox = VBoxContainer.new()
	user_vbox.name = "ADUCUserListVBox"
	user_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_vbox.add_theme_constant_override("separation", 2)
	scroll_margin.add_child(user_vbox)
	scroll.add_child(scroll_margin)
	right_vbox.add_child(scroll)
	right_panel.add_child(right_vbox)

	# Right-clicking the empty area of the right panel also opens context menu
	right_panel.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			Global.play_click()
			_open_aduc_folder_context_menu("Users", right_panel)
			_check_coc3_3_task2_hook()
	)

	body_hbox.add_child(right_panel)
	vbox.add_child(body_hbox)

	root.add_child(pc1_aduc_window)
	_refresh_aduc_user_list()
	_check_coc3_3_task1_hook()

func _refresh_aduc_user_list() -> void:
	if not is_coc3_3:
		super._refresh_aduc_user_list()
		return

	if not pc1_aduc_window or not is_instance_valid(pc1_aduc_window):
		return
	var user_vbox = pc1_aduc_window.find_child("ADUCUserListVBox", true, false) as VBoxContainer
	if not user_vbox:
		return

	for child in user_vbox.get_children():
		child.queue_free()

	# Default Windows Server built-in accounts
	var defaults = [
		{"name": "Administrator", "type": "User", "desc": "Built-in account for administering the domain"},
		{"name": "Guest", "type": "User", "desc": "Built-in account for guest access to the computer/domain"},
		{"name": "krbtgt", "type": "User", "desc": "Key Distribution Center Service Account"},
		{"name": "Domain Admins", "type": "Security Group", "desc": "Designated administrators of the domain"},
		{"name": "Domain Users", "type": "Security Group", "desc": "All domain users"}
	]

	for d in defaults:
		var row = PanelContainer.new()
		var r_sb = StyleBoxFlat.new()
		r_sb.bg_color = Color(0.11, 0.12, 0.16, 0.8)
		r_sb.content_margin_left = 6
		r_sb.content_margin_right = 6
		r_sb.content_margin_top = 4
		r_sb.content_margin_bottom = 4
		r_sb.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", r_sb)

		var hbox = HBoxContainer.new()
		var icon_lbl = Label.new()
		icon_lbl.text = ("👥 " if d["type"].begins_with("Security") else "👤 ") + d["name"]
		icon_lbl.custom_minimum_size = Vector2(160, 0)
		icon_lbl.clip_text = true
		icon_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		icon_lbl.add_theme_font_size_override("font_size", 11)
		icon_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
		hbox.add_child(icon_lbl)

		var type_lbl = Label.new()
		type_lbl.text = d["type"]
		type_lbl.custom_minimum_size = Vector2(100, 0)
		type_lbl.clip_text = true
		type_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		type_lbl.add_theme_font_size_override("font_size", 11)
		type_lbl.add_theme_color_override("font_color", Color(0.65, 0.70, 0.78))
		hbox.add_child(type_lbl)

		var desc_lbl = Label.new()
		desc_lbl.text = d["desc"]
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.clip_text = true
		desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.55, 0.60, 0.68))
		hbox.add_child(desc_lbl)

		row.add_child(hbox)
		user_vbox.add_child(row)

	# Newly created users from Global.pc1_ad_users (only added when wizard Finish clicked)
	for u in Global.pc1_ad_users:
		var u_name = u.get("name", "Student")
		var u_logon = u.get("logon", "student1")
		var row = PanelContainer.new()
		var r_sb = StyleBoxFlat.new()
		r_sb.bg_color = Color(0.12, 0.22, 0.16, 0.9)
		r_sb.border_width_left = 1
		r_sb.border_width_right = 1
		r_sb.border_width_top = 1
		r_sb.border_width_bottom = 1
		r_sb.border_color = Color(0.3, 0.85, 0.45, 0.8)
		r_sb.content_margin_left = 6
		r_sb.content_margin_right = 6
		r_sb.content_margin_top = 4
		r_sb.content_margin_bottom = 4
		r_sb.set_corner_radius_all(3)
		row.add_theme_stylebox_override("panel", r_sb)

		var hbox = HBoxContainer.new()
		var icon_lbl = Label.new()
		icon_lbl.text = "👤 " + (u_name if u_name != "" else u_logon) + " (" + u_logon + ")"
		icon_lbl.custom_minimum_size = Vector2(160, 0)
		icon_lbl.clip_text = true
		icon_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		icon_lbl.add_theme_font_size_override("font_size", 11)
		icon_lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
		hbox.add_child(icon_lbl)

		var type_lbl = Label.new()
		type_lbl.text = "User"
		type_lbl.custom_minimum_size = Vector2(100, 0)
		type_lbl.clip_text = true
		type_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		type_lbl.add_theme_font_size_override("font_size", 11)
		type_lbl.add_theme_color_override("font_color", Color(0.7, 0.95, 0.8))
		hbox.add_child(type_lbl)

		var desc_lbl = Label.new()
		desc_lbl.text = "Active Directory Domain User Account"
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.clip_text = true
		desc_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		desc_lbl.add_theme_font_size_override("font_size", 11)
		desc_lbl.add_theme_color_override("font_color", Color(0.6, 0.85, 0.7))
		hbox.add_child(desc_lbl)

		row.add_child(hbox)
		user_vbox.add_child(row)

func _open_aduc_folder_context_menu(folder_name: String, target_btn: Control) -> void:
	if not is_coc3_3:
		super._open_aduc_folder_context_menu(folder_name, target_btn)
		return

	if not pc1_aduc_window or not is_instance_valid(pc1_aduc_window):
		return
	var root = pc1_aduc_window
	var old_menu = root.get_node_or_null("ADUCContextMenu")
	if old_menu:
		old_menu.queue_free()

	var menu = PanelContainer.new()
	menu.name = "ADUCContextMenu"
	menu.top_level = true
	menu.custom_minimum_size = Vector2(180, 80)
	menu.global_position = target_btn.global_position + Vector2(20, 20)
	var vp_size = get_viewport().get_visible_rect().size
	if menu.global_position.x + 180 > vp_size.x:
		menu.global_position.x = vp_size.x - 190
	if menu.global_position.y + 80 > vp_size.y:
		menu.global_position.y = vp_size.y - 90

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.13, 0.15, 0.19, 0.98)
	style.border_color = Color(0.32, 0.4, 0.52, 0.95)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.content_margin_left = 6
	style.content_margin_top = 6
	style.content_margin_right = 6
	style.content_margin_bottom = 6
	menu.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 3)

	if folder_name == "Users":
		var new_user_btn = Button.new()
		new_user_btn.text = "📁 New  ➔  👤 User"
		new_user_btn.flat = true
		new_user_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_user_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		new_user_btn.add_theme_color_override("font_hover_color", Color(0.4, 0.85, 1.0))
		new_user_btn.add_theme_font_size_override("font_size", 12)
		new_user_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		new_user_btn.pressed.connect(func():
			Global.play_click()
			menu.queue_free()
			_check_coc3_3_task2_hook()
			_open_pc1_new_user_wizard()
		)
		vbox.add_child(new_user_btn)

	var props_btn = Button.new()
	props_btn.text = "⚙ Properties"
	props_btn.flat = true
	props_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	props_btn.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
	props_btn.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
	props_btn.add_theme_font_size_override("font_size", 12)
	props_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	props_btn.pressed.connect(func():
		Global.play_click()
		menu.queue_free()
		_show_coc3_3_warning_dialog(root, "Properties", "Properties for '%s' container. Not needed for this task." % folder_name)
	)
	vbox.add_child(props_btn)

	menu.add_child(vbox)
	root.add_child(menu)

func _open_pc1_new_user_wizard() -> void:
	if not is_coc3_3:
		super._open_pc1_new_user_wizard()
		return
	_check_coc3_3_task2_hook()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return

	if pc1_new_user_wizard and is_instance_valid(pc1_new_user_wizard):
		pc1_new_user_wizard.queue_free()

	pc1_new_user_wizard = PanelContainer.new()
	pc1_new_user_wizard.name = "NewUserWizard"
	pc1_new_user_wizard.custom_minimum_size = Vector2(500, 360)
	pc1_new_user_wizard.anchors_preset = Control.PRESET_CENTER
	pc1_new_user_wizard.anchor_left = 0.5
	pc1_new_user_wizard.anchor_top = 0.5
	pc1_new_user_wizard.anchor_right = 0.5
	pc1_new_user_wizard.anchor_bottom = 0.5
	pc1_new_user_wizard.offset_left = -250.0
	pc1_new_user_wizard.offset_top = -180.0
	pc1_new_user_wizard.offset_right = 250.0
	pc1_new_user_wizard.offset_bottom = 180.0
	pc1_new_user_wizard.add_theme_stylebox_override("panel", _get_unified_dark_window_style())

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_new_user_wizard.add_child(vbox)

	# Title bar
	var title_bar = PanelContainer.new()
	title_bar.add_theme_stylebox_override("panel", _get_unified_dark_title_bar_style())

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "New Object - User"
	title_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = _create_unified_close_button(func():
		_dismiss_coc3_3_warning_toast()
		pc1_new_user_wizard.queue_free()
	)
	tb_hbox.add_child(close_btn)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_new_user_wizard)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	# Initial blank state with Windows authentic defaults
	var state = {
		"step": 0,
		"first_name": "",
		"last_name": "",
		"full_name": "",
		"logon_name": "",
		"password": "",
		"confirm_password": "",
		"must_change": true,
		"never_expires": false
	}

	_render_new_user_wizard_step(body_vbox, state, pc1_new_user_wizard)
	root.add_child(pc1_new_user_wizard)

func _render_new_user_wizard_step(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	if not is_coc3_3:
		super._render_new_user_wizard_step(container, state, dialog)
		return

	for child in container.get_children():
		child.queue_free()

	var step = state["step"]
	match step:
		0: # Form 1: User Details
			var h_lbl = Label.new()
			h_lbl.text = "Create in: circuit.local/Users"
			h_lbl.add_theme_font_size_override("font_size", 12)
			h_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
			container.add_child(h_lbl)

			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 12)
			grid.add_theme_constant_override("v_separation", 8)

			var fn_lbl = Label.new()
			fn_lbl.text = "First name:"
			fn_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			fn_lbl.add_theme_font_size_override("font_size", 11)
			grid.add_child(fn_lbl)

			var fn_edit = LineEdit.new()
			fn_edit.name = "FirstNameEdit"
			fn_edit.text = state["first_name"]
			fn_edit.placeholder_text = ""
			fn_edit.custom_minimum_size = Vector2(220, 26)
			fn_edit.text_changed.connect(func(t):
				state["first_name"] = t
			)
			grid.add_child(fn_edit)

			var ln_lbl = Label.new()
			ln_lbl.text = "Last name:"
			ln_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			ln_lbl.add_theme_font_size_override("font_size", 11)
			grid.add_child(ln_lbl)

			var ln_edit = LineEdit.new()
			ln_edit.name = "LastNameEdit"
			ln_edit.text = state.get("last_name", "")
			ln_edit.placeholder_text = ""
			ln_edit.custom_minimum_size = Vector2(220, 26)
			ln_edit.text_changed.connect(func(t):
				state["last_name"] = t
			)
			grid.add_child(ln_edit)

			var un_lbl = Label.new()
			un_lbl.text = "User logon name:"
			un_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			un_lbl.add_theme_font_size_override("font_size", 11)
			grid.add_child(un_lbl)

			var un_hbox = HBoxContainer.new()
			var un_edit = LineEdit.new()
			un_edit.name = "LogonNameEdit"
			un_edit.text = state["logon_name"]
			un_edit.placeholder_text = ""
			un_edit.custom_minimum_size = Vector2(130, 26)
			un_edit.text_changed.connect(func(t):
				state["logon_name"] = t
			)
			un_hbox.add_child(un_edit)

			var dom_suf = Label.new()
			dom_suf.text = "@circuit.local"
			dom_suf.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
			dom_suf.add_theme_font_size_override("font_size", 11)
			un_hbox.add_child(dom_suf)
			grid.add_child(un_hbox)

			container.add_child(grid)

		1: # Form 2: Password & Options
			var h_lbl = Label.new()
			h_lbl.text = "Password and Security Settings:"
			h_lbl.add_theme_font_size_override("font_size", 12)
			h_lbl.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
			container.add_child(h_lbl)

			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)

			var p1_lbl = Label.new()
			p1_lbl.text = "Password:"
			p1_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			p1_lbl.add_theme_font_size_override("font_size", 11)
			grid.add_child(p1_lbl)

			var p1_edit = LineEdit.new()
			p1_edit.name = "PasswordEdit"
			p1_edit.secret = true
			p1_edit.text = state.get("password", "")
			p1_edit.placeholder_text = ""
			p1_edit.custom_minimum_size = Vector2(170, 26)
			p1_edit.text_changed.connect(func(t):
				state["password"] = t
				_dismiss_coc3_3_warning_toast()
			)
			grid.add_child(p1_edit)

			var eye1_btn = Button.new()
			eye1_btn.text = "👁️"
			eye1_btn.custom_minimum_size = Vector2(28, 26)
			eye1_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye1_btn.pressed.connect(func():
				p1_edit.secret = not p1_edit.secret
			)
			grid.add_child(eye1_btn)

			var p2_lbl = Label.new()
			p2_lbl.text = "Confirm password:"
			p2_lbl.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			p2_lbl.add_theme_font_size_override("font_size", 11)
			grid.add_child(p2_lbl)

			var p2_edit = LineEdit.new()
			p2_edit.name = "ConfirmPasswordEdit"
			p2_edit.secret = true
			p2_edit.text = state.get("confirm_password", "")
			p2_edit.placeholder_text = ""
			p2_edit.custom_minimum_size = Vector2(170, 26)
			p2_edit.text_changed.connect(func(t):
				state["confirm_password"] = t
				_dismiss_coc3_3_warning_toast()
			)
			grid.add_child(p2_edit)

			var eye2_btn = Button.new()
			eye2_btn.text = "👁️"
			eye2_btn.custom_minimum_size = Vector2(28, 26)
			eye2_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye2_btn.pressed.connect(func():
				p2_edit.secret = not p2_edit.secret
			)
			grid.add_child(eye2_btn)

			container.add_child(grid)

			# Checkboxes
			var chk_must = CheckBox.new()
			chk_must.name = "UserMustChangePasswordCheckbox"
			chk_must.text = "User must change password at next logon"
			chk_must.button_pressed = state["must_change"]
			chk_must.add_theme_font_size_override("font_size", 11)
			chk_must.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			chk_must.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0))
			chk_must.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
			chk_must.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.52))
			container.add_child(chk_must)

			var chk_never = CheckBox.new()
			chk_never.name = "PasswordNeverExpiresCheckbox"
			chk_never.text = "Password never expires"
			chk_never.button_pressed = state["never_expires"]
			chk_never.add_theme_font_size_override("font_size", 11)
			chk_never.add_theme_color_override("font_color", Color(0.85, 0.88, 0.92))
			chk_never.add_theme_color_override("font_pressed_color", Color(1.0, 1.0, 1.0))
			chk_never.add_theme_color_override("font_hover_color", Color(1.0, 1.0, 1.0))
			chk_never.add_theme_color_override("font_disabled_color", Color(0.45, 0.48, 0.52))
			container.add_child(chk_never)

			var sync_checkbox_mutual_exclusion = func():
				if chk_never.button_pressed:
					state["never_expires"] = true
					state["must_change"] = false
					chk_must.set_pressed_no_signal(false)
					chk_must.button_pressed = false
					chk_must.disabled = true
				else:
					state["never_expires"] = false
					chk_must.disabled = false
					state["must_change"] = chk_must.button_pressed

			# Initial state setup
			if state["never_expires"]:
				chk_must.set_pressed_no_signal(false)
				chk_must.button_pressed = false
				chk_must.disabled = true
			else:
				chk_must.disabled = false
				chk_must.set_pressed_no_signal(state["must_change"])
				chk_must.button_pressed = state["must_change"]

			chk_never.toggled.connect(func(_pressed: bool):
				Global.play_click()
				sync_checkbox_mutual_exclusion.call()
			)
			chk_never.pressed.connect(func():
				sync_checkbox_mutual_exclusion.call()
			)

			chk_must.toggled.connect(func(pressed: bool):
				Global.play_click()
				if pressed and chk_never.button_pressed:
					chk_never.set_pressed_no_signal(false)
					chk_never.button_pressed = false
				state["must_change"] = pressed
				sync_checkbox_mutual_exclusion.call()
			)
			chk_must.pressed.connect(func():
				sync_checkbox_mutual_exclusion.call()
			)

		2: # Summary & Finalize
			var s_title = Label.new()
			s_title.text = "When you click Finish, the following object will be created:"
			s_title.add_theme_font_size_override("font_size", 12)
			s_title.add_theme_color_override("font_color", Color(0.6, 0.8, 1.0))
			container.add_child(s_title)

			var sum_box = PanelContainer.new()
			var sum_sb = StyleBoxFlat.new()
			sum_sb.bg_color = Color(0.10, 0.12, 0.16, 0.9)
			sum_sb.border_width_left = 1
			sum_sb.border_width_top = 1
			sum_sb.border_width_right = 1
			sum_sb.border_width_bottom = 1
			sum_sb.border_color = Color(0.25, 0.32, 0.42, 0.9)
			sum_sb.set_corner_radius_all(4)
			sum_box.add_theme_stylebox_override("panel", sum_sb)

			var sum_lbl = Label.new()
			var display_name = state["first_name"] if state["first_name"] != "" else state["logon_name"]
			sum_lbl.text = "Full name: " + display_name + "\nUser logon name: " + state["logon_name"] + "@circuit.local\nPassword never expires: " + ("Yes" if state["never_expires"] else "No")
			sum_lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
			sum_lbl.add_theme_font_size_override("font_size", 11)
			sum_box.add_child(sum_lbl)
			container.add_child(sum_box)

	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)

	# Buttons Row
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	if step > 0:
		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(75, 28)
		back_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_unified_secondary_button(back_btn)
		back_btn.pressed.connect(func():
			Global.play_click()
			_dismiss_coc3_3_warning_toast()
			state["step"] -= 1
			_render_new_user_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)

	if step < 2:
		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		next_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_action_button(next_btn, true)

		next_btn.pressed.connect(func():
			Global.play_click()
			_dismiss_coc3_3_warning_toast()
			if step == 0:
				var un = state.get("logon_name", "").strip_edges()
				if un.is_empty():
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "You must enter a user logon name before you can continue.", func():
						var un_node = container.find_child("LogonNameEdit", true, false) as LineEdit
						if un_node:
							un_node.grab_focus()
					)
					return
				if un.to_lower() != "student1":
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "Invalid user logon name '%s'. For this task, the User logon name must be 'student1'." % un, func():
						var un_node = container.find_child("LogonNameEdit", true, false) as LineEdit
						if un_node:
							un_node.grab_focus()
							un_node.select_all()
					)
					return
				_check_coc3_3_task3_hook(state.get("first_name", ""), un)
			elif step == 1:
				var pw1 = state.get("password", "")
				var pw2 = state.get("confirm_password", "")
				var must_c = state.get("must_change", false)
				var nev_exp = state.get("never_expires", false)

				if pw1.is_empty() or pw2.is_empty():
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "Password and Confirm password cannot be left blank. Please enter the password.", func():
						var p1_node = container.find_child("PasswordEdit", true, false) as LineEdit
						if p1_node:
							p1_node.grab_focus()
					)
					return
				if pw1 != pw2:
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "The passwords you typed do not match. Type the same password in both text boxes.", func():
						var p1_node = container.find_child("PasswordEdit", true, false) as LineEdit
						if p1_node:
							p1_node.grab_focus()
							p1_node.select_all()
					)
					return
				if pw1 != "Password123":
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "The password does not meet the task requirements. The password must be 'Password123'.", func():
						var p1_node = container.find_child("PasswordEdit", true, false) as LineEdit
						if p1_node:
							p1_node.grab_focus()
							p1_node.select_all()
					)
					return
				if not nev_exp or must_c:
					_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "Task Requirement: You must check 'Password never expires' (which automatically unchecks 'User must change password at next logon') before proceeding.")
					return
				_check_coc3_3_task4_hook(pw1, pw2, must_c, nev_exp)

			state["step"] += 1
			_render_new_user_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(next_btn)
	else:
		var finish_btn = Button.new()
		finish_btn.text = "Finish"
		finish_btn.custom_minimum_size = Vector2(75, 28)
		finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		_style_action_button(finish_btn, true)
		finish_btn.pressed.connect(func():
			Global.play_click()
			_dismiss_coc3_3_warning_toast()
			var un = state.get("logon_name", "student1").strip_edges()
			var fn = state.get("first_name", "").strip_edges()
			if fn.is_empty(): fn = "Student"

			# Prevent duplicate user accounts
			var already_exists = false
			for u in Global.pc1_ad_users:
				if u.get("logon", "").strip_edges().to_lower() == un.to_lower():
					already_exists = true
					break
			if already_exists:
				_show_coc3_3_warning_dialog(dialog, "Active Directory Domain Services", "The object %s already exists." % un)
				return

			dialog.visible = false
			dialog.queue_free()
			pc1_new_user_wizard = null

			Global.pc1_ad_users.append({
				"name": fn,
				"logon": un,
				"password": state.get("password", "Password123"),
				"email": un + "@circuit.local"
			})
			_refresh_aduc_user_list()
			_check_coc3_3_task5_hook()
		)
		btn_hbox.add_child(finish_btn)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_style_unified_secondary_button(cancel_btn)
	cancel_btn.pressed.connect(func():
		Global.play_click()
		_dismiss_coc3_3_warning_toast()
		dialog.visible = false
		dialog.queue_free()
		pc1_new_user_wizard = null
	)
	btn_hbox.add_child(cancel_btn)

	container.add_child(btn_hbox)

func _show_coc3_3_completion_modal(target_container: Control = null) -> void:
	if _is_coc3_3_completed:
		return
	_is_coc3_3_completed = true
	_dismiss_coc3_3_warning_toast()

	# Clean up Task Progress Tracker
	var tracker_layer = get_node_or_null("COC3_3_TaskTrackerLayer")
	if tracker_layer:
		tracker_layer.queue_free()
	if _task_tracker_panel and is_instance_valid(_task_tracker_panel):
		_task_tracker_panel.hide()
		_task_tracker_panel.queue_free()
		_task_tracker_panel = null

	# Force mouse mode visible
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Modal Overlay Layer with full-screen dark backdrop
	var modal_layer = get_node_or_null("COC3_3_CompletionModalLayer") as CanvasLayer
	if not modal_layer:
		modal_layer = CanvasLayer.new()
		modal_layer.name = "COC3_3_CompletionModalLayer"
		modal_layer.layer = 200
		add_child(modal_layer)

	for c in modal_layer.get_children():
		c.queue_free()

	var dim_bg = ColorRect.new()
	dim_bg.name = "DimBackground"
	dim_bg.color = Color(0.0, 0.0, 0.0, 0.7)
	dim_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim_bg.mouse_filter = Control.MOUSE_FILTER_STOP
	modal_layer.add_child(dim_bg)

	# Modal Container matching COC 3.1 & 3.2 layout exactly (480x300)
	var modal = PanelContainer.new()
	modal.name = "QuestCompletedWindow"
	modal.custom_minimum_size = Vector2(480, 300)
	modal.anchors_preset = Control.PRESET_CENTER
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0
	modal.mouse_filter = Control.MOUSE_FILTER_STOP

	var ws = StyleBoxFlat.new()
	ws.bg_color = Color(0.08, 0.12, 0.18, 0.95)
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
	modal.add_theme_stylebox_override("panel", ws)
	modal_layer.add_child(modal)
	_quest_completed_window = modal

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "COC 3.3 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 20)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Create Domain User Account (student1) in ADUC\nStatus: SUCCESS!\n\nSuccessfully opened Active Directory Users and Computers (ADUC), navigated to Users container under circuit.local, created new domain user account student1@circuit.local with password Password123 set to never expire, and verified account in ADUC."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Return to Main Menu "
	finish_btn.custom_minimum_size = Vector2(260, 42)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.corner_radius_top_left = 6
	eb_norm.corner_radius_top_right = 6
	eb_norm.corner_radius_bottom_left = 6
	eb_norm.corner_radius_bottom_right = 6
	finish_btn.add_theme_stylebox_override("normal", eb_norm)
	vbox.add_child(finish_btn)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)

func _show_coc3_4_completion_modal(target_container: Control = null) -> void:
	var parent_node: Node = target_container
	if not parent_node or not is_instance_valid(parent_node):
		parent_node = get_node_or_null("UI")
	if not parent_node: parent_node = self

	var existing = parent_node.get_node_or_null("COC3_4_CompletionModal")
	if existing: return

	var modal = PanelContainer.new()
	modal.name = "COC3_4_CompletionModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -260
	modal.offset_top = -140
	modal.offset_right = 260
	modal.offset_bottom = 140

	var ps = StyleBoxFlat.new()
	ps.bg_color = Color(0.08, 0.12, 0.18, 0.96)
	ps.border_width_left = 2
	ps.border_width_top = 2
	ps.border_width_right = 2
	ps.border_width_bottom = 2
	ps.border_color = Color(0.3, 0.9, 0.5, 0.8)
	ps.set_corner_radius_all(12)
	ps.shadow_color = Color(0, 0, 0, 0.7)
	ps.shadow_size = 16
	modal.add_theme_stylebox_override("panel", ps)
	parent_node.add_child(modal)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "QUEST 3.4 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Configure & Activate DHCP Scope (192.168.2.10 - .50)\nStatus: SUCCESS!\n\nSuccessfully opened DHCP Manager, launched New Scope Wizard under IPv4 for Scope1, defined IP pool range 192.168.2.10 to 192.168.2.50, configured Default Gateway 192.168.2.1 and DNS 192.168.2.2, activated the DHCP scope, and verified Active status."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 12)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(160, 42)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.set_corner_radius_all(6)
	finish_btn.add_theme_stylebox_override("normal", eb_norm)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(finish_btn)

func _show_coc3_5_completion_modal(target_container: Control = null) -> void:
	var parent_node: Node = target_container
	if not parent_node or not is_instance_valid(parent_node):
		parent_node = get_node_or_null("UI")
	if not parent_node: parent_node = self

	var existing = parent_node.get_node_or_null("COC3_5_CompletionModal")
	if existing: return

	var modal = PanelContainer.new()
	modal.name = "COC3_5_CompletionModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -260
	modal.offset_top = -150
	modal.offset_right = 260
	modal.offset_bottom = 150

	var ps = StyleBoxFlat.new()
	ps.bg_color = Color(0.08, 0.12, 0.18, 0.96)
	ps.border_width_left = 2
	ps.border_width_top = 2
	ps.border_width_right = 2
	ps.border_width_bottom = 2
	ps.border_color = Color(0.3, 0.9, 0.5, 0.8)
	ps.set_corner_radius_all(12)
	ps.shadow_color = Color(0, 0, 0, 0.7)
	ps.shadow_size = 16
	modal.add_theme_stylebox_override("panel", ps)
	parent_node.add_child(modal)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "QUEST 3.5 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	var badge = Label.new()
	badge.text = "🏆 100% COC 3 MASTERY 🏆"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 14)
	badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	vbox.add_child(badge)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Join PC 2 Client to Domain & Perform Login Verification\nStatus: SUCCESS!\n\nSuccessfully connected PC 2 LAN cable, powered on client hardware, verified DHCP IP lease (192.168.2.10), joined domain (circuit.local) using Domain Administrator credentials, restarted client PC, and verified domain login as student1."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(160, 40)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.set_corner_radius_all(6)
	finish_btn.add_theme_stylebox_override("normal", eb_norm)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(finish_btn)

# ==============================================================================
# COC 4.1 — CREATE SYSTEM RESTORE POINT & REGISTRY BACKUP IMPLEMENTATION
# ==============================================================================

func _setup_coc4_1_environment() -> void:
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = false
	pc1_power_on = true
	_set_pc_power(1, true)
	_set_pc_power(2, false) # PC 2 starts OFF
	ups_pc2_power_on = false # UPS 2 starts OFF
	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	connected_cable_pc2 = true
	inserted_switch_pc2 = true
	connected_pc2_side = true

	# Pre-requisite cables must already be visible when COC 4.1 starts (scoped strictly to COC 4.1)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", true)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = true

func _setup_coc4_1_desktop_ui(root: Control) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Bottom-right user session label: CIRCUIT\student1
	var user_status_lbl = Label.new()
	user_status_lbl.text = "Logged in: CIRCUIT\\student1"
	user_status_lbl.anchor_left = 1.0
	user_status_lbl.anchor_top = 1.0
	user_status_lbl.anchor_right = 1.0
	user_status_lbl.anchor_bottom = 1.0
	user_status_lbl.offset_left = -260.0
	user_status_lbl.offset_top = -30.0
	user_status_lbl.offset_right = -10.0
	user_status_lbl.offset_bottom = -10.0
	user_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_status_lbl.add_theme_font_size_override("font_size", 12)
	user_status_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_status_lbl)

	# Desktop Icons container on left column (matching PC_2 reference)
	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	var sysdm_icon = _create_pc2_desktop_icon("System Protection", "res://assets/server_icon.png")
	icons_container.add_child(sysdm_icon)
	sysdm_icon.pressed.connect(func():
		_open_coc4_1_sysdm_window(root)
	)

	var regedit_icon = _create_pc2_desktop_icon("Registry Editor", "res://assets/installer_icon.png")
	icons_container.add_child(regedit_icon)
	regedit_icon.pressed.connect(func():
		_open_coc4_1_regedit_uac(root)
	)

	# Transparent Start Logo Button directly over the bottom-left screen logo (matching ServerScene PC_2)
	var logo_btn = Button.new()
	logo_btn.name = "StartLogoBtn"
	logo_btn.anchor_left = 0.0
	logo_btn.anchor_bottom = 1.0
	logo_btn.anchor_right = 0.0
	logo_btn.anchor_top = 1.0
	logo_btn.offset_left = 4.0
	logo_btn.offset_top = -60.0
	logo_btn.offset_right = 65.0
	logo_btn.offset_bottom = -2.0
	logo_btn.flat = true
	logo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	logo_btn.pressed.connect(func():
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_toggle_pc1_start_menu()
	)
	root.add_child(logo_btn)
	root.move_child(logo_btn, root.get_child_count() - 1)

func _open_coc4_1_sysdm_window(root: Control) -> void:
	var existing = root.get_node_or_null("COC41_SysdmWindow")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "COC41_SysdmWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -250.0
	win.offset_top = -200.0
	win.offset_right = 250.0
	win.offset_bottom = 200.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.35)
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "System Properties"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.visible = false)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Tabs Header
	var tab_hbox = HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 2)

	var btn_tab_cn = Button.new()
	btn_tab_cn.text = "Computer Name"
	btn_tab_cn.custom_minimum_size = Vector2(110, 26)

	var btn_tab_hw = Button.new()
	btn_tab_hw.text = "Hardware"
	btn_tab_hw.custom_minimum_size = Vector2(75, 26)
	btn_tab_hw.disabled = true

	var btn_tab_adv = Button.new()
	btn_tab_adv.text = "Advanced"
	btn_tab_adv.custom_minimum_size = Vector2(75, 26)
	btn_tab_adv.disabled = true

	var btn_tab_sp = Button.new()
	btn_tab_sp.text = "System Protection"
	btn_tab_sp.custom_minimum_size = Vector2(120, 26)

	var btn_tab_rem = Button.new()
	btn_tab_rem.text = "Remote"
	btn_tab_rem.custom_minimum_size = Vector2(65, 26)
	btn_tab_rem.disabled = true

	tab_hbox.add_child(btn_tab_cn)
	tab_hbox.add_child(btn_tab_hw)
	tab_hbox.add_child(btn_tab_adv)
	tab_hbox.add_child(btn_tab_sp)
	tab_hbox.add_child(btn_tab_rem)
	vbox.add_child(tab_hbox)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.name = "BodyVBox"
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	btn_tab_cn.pressed.connect(func(): _render_coc4_1_sysdm_tab(0, body_vbox, btn_tab_cn, btn_tab_sp, root, win))
	btn_tab_sp.pressed.connect(func(): _render_coc4_1_sysdm_tab(1, body_vbox, btn_tab_cn, btn_tab_sp, root, win))

	root.add_child(win)
	_render_coc4_1_sysdm_tab(0, body_vbox, btn_tab_cn, btn_tab_sp, root, win)

func _render_coc4_1_sysdm_tab(tab_idx: int, body_vbox: VBoxContainer, btn_tab_cn: Button, btn_tab_sp: Button, root: Control, win: Control) -> void:
	_coc4_1_sysdm_tab_index = tab_idx
	for c in body_vbox.get_children(): c.queue_free()

	var ts_active = StyleBoxFlat.new()
	ts_active.bg_color = Color(0.18, 0.22, 0.28)
	ts_active.border_color = Color(0.3, 0.5, 0.8)
	ts_active.border_width_top = 2
	ts_active.set_corner_radius_all(2)

	var ts_inactive = StyleBoxFlat.new()
	ts_inactive.bg_color = Color(0.85, 0.87, 0.90)

	if tab_idx == 0:
		btn_tab_cn.add_theme_stylebox_override("normal", ts_active)
		btn_tab_cn.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
		btn_tab_sp.add_theme_stylebox_override("normal", ts_inactive)
		btn_tab_sp.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))

		var info_lbl = Label.new()
		info_lbl.text = "Computer Name: PC_2\nDomain: CIRCUIT.LOCAL\nUser: student1"
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
		body_vbox.add_child(info_lbl)
	else:
		btn_tab_cn.add_theme_stylebox_override("normal", ts_inactive)
		btn_tab_cn.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
		btn_tab_sp.add_theme_stylebox_override("normal", ts_active)
		btn_tab_sp.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))

		# Task 1 Completed Hook!
		if not _coc4_1_tasks_status[0]:
			_coc4_1_tasks_status[0] = true
			_refresh_checklist_items_unified_active()

		var header_lbl = Label.new()
		header_lbl.text = "System Protection Settings"
		header_lbl.add_theme_font_size_override("font_size", 13)
		header_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
		body_vbox.add_child(header_lbl)

		var prot_section = PanelContainer.new()
		var ps_sb = StyleBoxFlat.new()
		ps_sb.bg_color = Color(1.0, 1.0, 1.0)
		ps_sb.border_color = Color(0.7, 0.75, 0.8)
		ps_sb.border_width_left = 1
		ps_sb.border_width_top = 1
		ps_sb.border_width_right = 1
		ps_sb.border_width_bottom = 1
		ps_sb.set_content_margin_all(8)
		prot_section.add_theme_stylebox_override("panel", ps_sb)

		var prot_vbox = VBoxContainer.new()
		prot_vbox.add_theme_constant_override("separation", 6)

		var p_title = Label.new()
		p_title.text = "Protection Settings"
		p_title.add_theme_font_size_override("font_size", 11)
		p_title.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
		prot_vbox.add_child(p_title)

		# Drive List Table
		var drive_item = HBoxContainer.new()
		var drive_lbl = Label.new()
		drive_lbl.text = "Available Drives:"
		drive_lbl.add_theme_font_size_override("font_size", 11)
		drive_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
		drive_item.add_child(drive_lbl)

		var status_str = "On" if _coc4_1_c_protection_on else "Off"
		var drive_val = Label.new()
		drive_val.text = "Local Disk (C:) (System)  [ Protection: %s ]" % status_str
		drive_val.add_theme_font_size_override("font_size", 12)
		drive_val.add_theme_color_override("font_color", Color(0.0, 0.4, 0.8) if _coc4_1_c_protection_on else Color(0.8, 0.2, 0.2))
		drive_item.add_child(drive_val)
		prot_vbox.add_child(drive_item)

		prot_section.add_child(prot_vbox)
		body_vbox.add_child(prot_section)

		# Config & Create Buttons Row
		var btn_row = HBoxContainer.new()
		btn_row.add_theme_constant_override("separation", 10)

		var cfg_btn = Button.new()
		cfg_btn.text = "Configure..."
		cfg_btn.custom_minimum_size = Vector2(110, 30)
		cfg_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		cfg_btn.pressed.connect(func():
			_open_coc4_1_configure_dialog(root, win, func():
				_render_coc4_1_sysdm_tab(1, body_vbox, btn_tab_cn, btn_tab_sp, root, win)
			)
		)
		btn_row.add_child(cfg_btn)

		var create_btn = Button.new()
		create_btn.text = "Create..."
		create_btn.custom_minimum_size = Vector2(110, 30)
		create_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		create_btn.pressed.connect(func():
			_open_coc4_1_create_restore_dialog(root, win)
		)
		btn_row.add_child(create_btn)

		body_vbox.add_child(btn_row)

func _open_coc4_1_configure_dialog(root: Control, parent_win: Control, refresh_callback: Callable) -> void:
	var dlg = PanelContainer.new()
	dlg.name = "COC41_ConfigDialog"
	dlg.anchor_left = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -180.0
	dlg.offset_top = -140.0
	dlg.offset_right = 180.0
	dlg.offset_bottom = 140.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	dlg.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dlg.add_child(vbox)

	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "System Protection for Local Disk (C:)"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dlg)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)

	var r_lbl = Label.new()
	r_lbl.text = "Restore Settings"
	r_lbl.add_theme_font_size_override("font_size", 12)
	r_lbl.add_theme_color_override("font_color", Color(0.102, 0.102, 0.102)) # Solid dark charcoal (#1A1A1A)
	body_vbox.add_child(r_lbl)

	var radio_on = CheckBox.new()
	radio_on.text = "Turn on system protection"
	radio_on.button_pressed = _coc4_1_c_protection_on
	radio_on.add_theme_color_override("font_color", Color(0.102, 0.102, 0.102))

	var radio_off = CheckBox.new()
	radio_off.text = "Disable system protection"
	radio_off.button_pressed = not _coc4_1_c_protection_on
	radio_off.add_theme_color_override("font_color", Color(0.102, 0.102, 0.102))

	var group = ButtonGroup.new()
	radio_on.button_group = group
	radio_off.button_group = group

	body_vbox.add_child(radio_on)
	body_vbox.add_child(radio_off)

	var temp_on = _coc4_1_c_protection_on

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var apply_btn = Button.new()
	apply_btn.text = "Apply"
	apply_btn.custom_minimum_size = Vector2(70, 28)

	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(70, 28)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(70, 28)

	apply_btn.pressed.connect(func():
		if radio_on.button_pressed:
			_coc4_1_c_protection_on = true
			if not _coc4_1_tasks_status[1]:
				_coc4_1_tasks_status[1] = true
				_refresh_checklist_items_unified_active()
		else:
			_coc4_1_c_protection_on = false
		refresh_callback.call()
	)

	ok_btn.pressed.connect(func():
		if radio_on.button_pressed:
			_coc4_1_c_protection_on = true
			if not _coc4_1_tasks_status[1]:
				_coc4_1_tasks_status[1] = true
				_refresh_checklist_items_unified_active()
		else:
			_coc4_1_c_protection_on = false
		refresh_callback.call()
		dlg.queue_free()
	)

	cancel_btn.pressed.connect(func(): dlg.queue_free())

	btn_hbox.add_child(apply_btn)
	btn_hbox.add_child(ok_btn)
	btn_hbox.add_child(cancel_btn)

	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	root.add_child(dlg)

func _open_coc4_1_create_restore_dialog(root: Control, parent_win: Control) -> void:
	var dlg = PanelContainer.new()
	dlg.name = "COC41_CreateRestoreDialog"
	dlg.anchor_left = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -190.0
	dlg.offset_top = -120.0
	dlg.offset_right = 190.0
	dlg.offset_bottom = 120.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	dlg.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dlg.add_child(vbox)

	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Create a restore point"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dlg)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)

	var desc_lbl = Label.new()
	desc_lbl.text = "Type a description to help you identify the restore point:"
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	body_vbox.add_child(desc_lbl)

	var input_name = LineEdit.new()
	input_name.placeholder_text = "Before_Maintenance_RP"
	input_name.custom_minimum_size = Vector2(0, 30)
	body_vbox.add_child(input_name)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var create_btn = Button.new()
	create_btn.text = "Create"
	create_btn.custom_minimum_size = Vector2(80, 28)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(80, 28)

	cancel_btn.pressed.connect(func(): dlg.queue_free())

	create_btn.pressed.connect(func():
		var rp_name = input_name.text.strip_edges()
		if rp_name != "Before_Maintenance_RP":
			_show_pc1_toast("Please enter restore point name exactly: Before_Maintenance_RP")
			return

		dlg.queue_free()

		# Progress state
		var prog_dlg = PanelContainer.new()
		prog_dlg.name = "COC41_RestoreProgressDialog"
		prog_dlg.anchor_left = 0.5
		prog_dlg.anchor_top = 0.5
		prog_dlg.anchor_right = 0.5
		prog_dlg.anchor_bottom = 0.5
		prog_dlg.offset_left = -160.0
		prog_dlg.offset_top = -60.0
		prog_dlg.offset_right = 160.0
		prog_dlg.offset_bottom = 60.0

		var p_style = StyleBoxFlat.new()
		p_style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
		p_style.border_color = Color(0.2, 0.25, 0.35, 0.9)
		p_style.border_width_left = 1
		p_style.border_width_top = 1
		p_style.border_width_right = 1
		p_style.border_width_bottom = 1
		p_style.set_corner_radius_all(6)
		prog_dlg.add_theme_stylebox_override("panel", p_style)

		var p_vbox = VBoxContainer.new()
		p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		p_vbox.add_theme_constant_override("separation", 8)

		var status_l = Label.new()
		status_l.text = "Creating a restore point..."
		status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		status_l.add_theme_font_size_override("font_size", 12)
		status_l.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
		p_vbox.add_child(status_l)

		prog_dlg.add_child(p_vbox)
		root.add_child(prog_dlg)

		get_tree().create_timer(1.5).timeout.connect(func():
			if is_instance_valid(prog_dlg): prog_dlg.queue_free()

			# Success modal
			var succ_dlg = PanelContainer.new()
			succ_dlg.name = "COC41_RestoreSuccessDialog"
			succ_dlg.anchor_left = 0.5
			succ_dlg.anchor_top = 0.5
			succ_dlg.anchor_right = 0.5
			succ_dlg.anchor_bottom = 0.5
			succ_dlg.offset_left = -170.0
			succ_dlg.offset_top = -60.0
			succ_dlg.offset_right = 170.0
			succ_dlg.offset_bottom = 60.0

			succ_dlg.add_theme_stylebox_override("panel", p_style)

			var s_vbox = VBoxContainer.new()
			s_vbox.add_theme_constant_override("separation", 10)

			var succ_l = Label.new()
			succ_l.text = "The restore point was created successfully."
			succ_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			succ_l.add_theme_font_size_override("font_size", 12)
			succ_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
			s_vbox.add_child(succ_l)

			var close_b = Button.new()
			close_b.text = "Close"
			close_b.custom_minimum_size = Vector2(80, 28)
			close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			close_b.pressed.connect(func():
				succ_dlg.queue_free()
				if is_instance_valid(parent_win): parent_win.visible = false
				if not _coc4_1_tasks_status[2]:
					_coc4_1_tasks_status[2] = true
					_refresh_checklist_items_unified_active()
					_check_coc4_1_overall_completion()
			)
			s_vbox.add_child(close_b)
			succ_dlg.add_child(s_vbox)
			root.add_child(succ_dlg)
		)
	)

	btn_hbox.add_child(create_btn)
	btn_hbox.add_child(cancel_btn)
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	root.add_child(dlg)

func _open_coc4_1_regedit_uac(root: Control) -> void:
	var uac = PanelContainer.new()
	uac.name = "COC41_RegeditUAC"
	uac.anchor_left = 0.5
	uac.anchor_top = 0.5
	uac.anchor_right = 0.5
	uac.anchor_bottom = 0.5
	uac.offset_left = -210.0
	uac.offset_top = -120.0
	uac.offset_right = 210.0
	uac.offset_bottom = 120.0

	var uac_sb = StyleBoxFlat.new()
	uac_sb.bg_color = Color(0.08, 0.12, 0.22, 0.98)
	uac_sb.border_color = Color(0.2, 0.5, 0.8, 0.9)
	uac_sb.border_width_left = 2
	uac_sb.border_width_top = 2
	uac_sb.border_width_right = 2
	uac_sb.border_width_bottom = 2
	uac_sb.set_corner_radius_all(8)
	uac.add_theme_stylebox_override("panel", uac_sb)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	uac.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var uac_title = Label.new()
	uac_title.text = "User Account Control"
	uac_title.add_theme_font_size_override("font_size", 14)
	uac_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(uac_title)

	var prompt_lbl = Label.new()
	prompt_lbl.text = "Do you want to allow this app to make changes to your device?\n\nApp name: Registry Editor"
	prompt_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	prompt_lbl.add_theme_font_size_override("font_size", 12)
	prompt_lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	vbox.add_child(prompt_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 10)

	var yes_btn = Button.new()
	yes_btn.text = "Yes"
	yes_btn.custom_minimum_size = Vector2(80, 30)

	var no_btn = Button.new()
	no_btn.text = "No"
	no_btn.custom_minimum_size = Vector2(80, 30)

	yes_btn.pressed.connect(func():
		uac.queue_free()
		_open_coc4_1_regedit_window(root)
	)

	no_btn.pressed.connect(func(): uac.queue_free())

	btn_hbox.add_child(yes_btn)
	btn_hbox.add_child(no_btn)
	vbox.add_child(btn_hbox)

	root.add_child(uac)

func _open_coc4_1_regedit_window(root: Control) -> void:
	var existing = root.get_node_or_null("COC41_RegeditWindow")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "COC41_RegeditWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -300.0
	win.offset_top = -220.0
	win.offset_right = 300.0
	win.offset_bottom = 220.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Registry Editor"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.visible = false)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Menu Bar (File, Edit, View, Favorites, Help)
	var menu_bar = HBoxContainer.new()
	menu_bar.add_theme_constant_override("separation", 10)

	var file_btn = Button.new()
	file_btn.text = "File"
	file_btn.flat = true
	file_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	menu_bar.add_child(file_btn)

	var edit_btn = Button.new()
	edit_btn.text = "Edit"
	edit_btn.flat = true
	menu_bar.add_child(edit_btn)

	var view_btn = Button.new()
	view_btn.text = "View"
	view_btn.flat = true
	menu_bar.add_child(view_btn)

	vbox.add_child(menu_bar)
	vbox.add_child(HSeparator.new())

	# Main Split / Tree View
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var tree = Tree.new()
	tree.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size = Vector2(240, 0)
	body_hbox.add_child(tree)

	var root_item = tree.create_item()
	root_item.set_text(0, "Computer")

	var nodes = ["HKEY_CLASSES_ROOT", "HKEY_CURRENT_USER", "HKEY_LOCAL_MACHINE", "HKEY_USERS", "HKEY_CURRENT_CONFIG"]
	for n in nodes:
		var child = tree.create_item(root_item)
		child.set_text(0, n)

	tree.item_selected.connect(func():
		var sel = tree.get_selected()
		if sel:
			_coc4_1_regedit_selected_node = sel.get_text(0)
	)
	tree.set_selected(root_item, 0)
	_coc4_1_regedit_selected_node = "Computer"

	# Task 4 Completed Hook!
	if not _coc4_1_tasks_status[3]:
		_coc4_1_tasks_status[3] = true
		_refresh_checklist_items_unified_active()

	vbox.add_child(body_hbox)

	file_btn.pressed.connect(func():
		_toggle_regedit_file_menu(root, win)
	)

	root.add_child(win)

func _toggle_regedit_file_menu(root: Control, win: Control) -> void:
	var existing = win.get_node_or_null("RegeditFileMenuPopup")
	if existing:
		existing.queue_free()
		return

	var pop = PanelContainer.new()
	pop.name = "RegeditFileMenuPopup"
	pop.offset_left = 10
	pop.offset_top = 55
	pop.custom_minimum_size = Vector2(140, 85)

	var p_sb = StyleBoxFlat.new()
	p_sb.bg_color = Color(0.12, 0.14, 0.18, 0.98) # Dark navy background (#1E222D)
	p_sb.border_color = Color(0.3, 0.5, 0.8, 0.9)
	p_sb.border_width_left = 1
	p_sb.border_width_top = 1
	p_sb.border_width_right = 1
	p_sb.border_width_bottom = 1
	p_sb.set_corner_radius_all(4)
	pop.add_theme_stylebox_override("panel", p_sb)

	var p_vbox = VBoxContainer.new()
	p_vbox.add_theme_constant_override("separation", 4)
	pop.add_child(p_vbox)

	var export_btn = Button.new()
	export_btn.text = "Export..."
	export_btn.flat = true
	export_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	export_btn.add_theme_color_override("font_color", Color(1, 1, 1)) # Clear white text
	export_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var h_sb = StyleBoxFlat.new()
	h_sb.bg_color = Color(0.18, 0.38, 1.0, 0.9) # Visible hover highlight (#2D60FF)
	h_sb.set_corner_radius_all(3)
	export_btn.add_theme_stylebox_override("hover", h_sb)

	export_btn.pressed.connect(func():
		pop.queue_free()
		_open_coc4_1_export_dialog(root, win)
	)
	p_vbox.add_child(export_btn)

	var exit_b = Button.new()
	exit_b.text = "Exit"
	exit_b.flat = true
	exit_b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	exit_b.add_theme_color_override("font_color", Color(1, 1, 1))
	exit_b.add_theme_stylebox_override("hover", h_sb)
	exit_b.pressed.connect(func():
		pop.queue_free()
		win.visible = false
	)
	p_vbox.add_child(exit_b)

	win.add_child(pop)

func _open_coc4_1_export_dialog(root: Control, parent_win: Control) -> void:
	var dlg = PanelContainer.new()
	dlg.name = "COC41_ExportDialog"
	dlg.anchor_left = 0.5
	dlg.anchor_top = 0.5
	dlg.anchor_right = 0.5
	dlg.anchor_bottom = 0.5
	dlg.offset_left = -220.0
	dlg.offset_top = -140.0
	dlg.offset_right = 220.0
	dlg.offset_bottom = 140.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	dlg.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dlg.add_child(vbox)

	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Export Registry File"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dlg)

	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)

	var fn_hbox = HBoxContainer.new()
	var fn_lbl = Label.new()
	fn_lbl.text = "File name:"
	fn_lbl.add_theme_font_size_override("font_size", 12)
	fn_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	fn_hbox.add_child(fn_lbl)

	var input_fn = LineEdit.new()
	input_fn.placeholder_text = "Registry_Backup"
	input_fn.custom_minimum_size = Vector2(250, 30)
	fn_hbox.add_child(input_fn)
	body_vbox.add_child(fn_hbox)

	var exp_group_lbl = Label.new()
	exp_group_lbl.text = "Export range"
	exp_group_lbl.add_theme_font_size_override("font_size", 12)
	exp_group_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1)) # Opaque & highly visible
	body_vbox.add_child(exp_group_lbl)

	var rad_all = CheckBox.new()
	rad_all.text = "All"
	rad_all.button_pressed = true
	rad_all.add_theme_color_override("font_color", Color(0.118, 0.133, 0.176)) # Dark navy/charcoal (#1E222D)

	var rad_branch = CheckBox.new()
	rad_branch.text = "Selected branch"
	rad_branch.add_theme_color_override("font_color", Color(0.118, 0.133, 0.176))

	var group = ButtonGroup.new()
	rad_all.button_group = group
	rad_branch.button_group = group

	body_vbox.add_child(rad_all)
	body_vbox.add_child(rad_branch)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var save_btn = Button.new()
	save_btn.text = "Save"
	save_btn.custom_minimum_size = Vector2(80, 28)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(80, 28)

	cancel_btn.pressed.connect(func(): dlg.queue_free())

	save_btn.pressed.connect(func():
		var fname = input_fn.text.strip_edges()
		if fname != "Registry_Backup":
			_show_pc1_toast("Please set file name exactly: Registry_Backup")
			return
		if not rad_all.button_pressed:
			_show_pc1_toast("Export range must be set to (•) All")
			return
		if _coc4_1_regedit_selected_node != "Computer":
			_show_pc1_toast("Highlight/select the root node 'Computer' first")
			return

		dlg.queue_free()

		# 1.0 second saving indicator
		var save_dlg = PanelContainer.new()
		save_dlg.name = "COC41_SavingDialog"
		save_dlg.anchor_left = 0.5
		save_dlg.anchor_top = 0.5
		save_dlg.anchor_right = 0.5
		save_dlg.anchor_bottom = 0.5
		save_dlg.offset_left = -150.0
		save_dlg.offset_top = -50.0
		save_dlg.offset_right = 150.0
		save_dlg.offset_bottom = 50.0

		var s_style = StyleBoxFlat.new()
		s_style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
		s_style.border_color = Color(0.2, 0.25, 0.35, 0.9)
		s_style.border_width_left = 1
		s_style.border_width_top = 1
		s_style.border_width_right = 1
		s_style.border_width_bottom = 1
		s_style.set_corner_radius_all(6)
		save_dlg.add_theme_stylebox_override("panel", s_style)

		var s_vbox = VBoxContainer.new()
		s_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
		var sl = Label.new()
		sl.text = "Exporting Registry Backup..."
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		sl.add_theme_font_size_override("font_size", 12)
		sl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
		s_vbox.add_child(sl)
		save_dlg.add_child(s_vbox)
		root.add_child(save_dlg)

		get_tree().create_timer(1.0).timeout.connect(func():
			if is_instance_valid(save_dlg): save_dlg.queue_free()
			_show_pc1_toast("Export completed: Registry_Backup.reg")
			if not _coc4_1_tasks_status[4]:
				_coc4_1_tasks_status[4] = true
				_refresh_checklist_items_unified_active()
				_check_coc4_1_overall_completion()
		)
	)

	btn_hbox.add_child(save_btn)
	btn_hbox.add_child(cancel_btn)
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)

	root.add_child(dlg)

func _check_coc4_1_overall_completion() -> void:
	for s in _coc4_1_tasks_status:
		if not s: return

	# All 5 tasks completed!
	get_tree().create_timer(2.0).timeout.connect(func():
		var root = null
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
		_show_coc4_1_completion_modal(root)
	)

func _show_coc4_1_completion_modal(parent_root: Node) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var target = parent_root
	if not target or not is_instance_valid(target):
		var ui_node = get_node_or_null("UI")
		if ui_node: target = ui_node
		else: target = self

	# Close all open windows (System Properties, Registry Editor, UAC, Export dialogs)
	if target:
		for win_name in ["COC41_SysdmWindow", "COC41_RegeditWindow", "COC41_RegeditUAC", "COC41_ExportDialog", "COC41_ConfigDialog", "COC41_CreateRestoreDialog"]:
			var w = target.get_node_or_null(win_name)
			if w and is_instance_valid(w):
				w.queue_free()

		# Disable desktop icons
		var icons_container = target.get_node_or_null("DesktopIconsContainer")
		if icons_container and is_instance_valid(icons_container):
			for child in icons_container.get_children():
				if child is Button:
					(child as Button).disabled = true

	var existing = target.get_node_or_null("COC4_1_CompletionModal")
	if existing and is_instance_valid(existing):
		return

	# Full-screen backdrop blocker overlay behind completion modal
	var backdrop = Control.new()
	backdrop.name = "ModalBackdropBlocker"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	target.add_child(backdrop)

	var modal = PanelContainer.new()
	modal.name = "COC4_1_CompletionModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.12, 0.22, 0.98)
	style.border_color = Color(0.3, 0.85, 0.4, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 14
	modal.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "QUEST 4.1 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	var badge = Label.new()
	badge.text = "🏆 SYSTEM RESTORE & REGISTRY BACKUP SUCCESS 🏆"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	vbox.add_child(badge)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Create System Restore Point & Registry Backup\nStatus: SUCCESS!\n\nSuccessfully powered on UPS 2 & PC 2, configured System Protection on Drive (C:), created restore point 'Before_Maintenance_RP', launched Registry Editor, and exported full backup 'Registry_Backup.reg'."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(160, 40)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.set_corner_radius_all(6)
	finish_btn.add_theme_stylebox_override("normal", eb_norm)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
			_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(finish_btn)
	target.add_child(modal)

# ==============================================================================
# COC 4.2 — CREATE SYSTEM IMAGE BACKUP IMPLEMENTATION
# ==============================================================================

func _setup_coc4_2_environment() -> void:
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = false

	# Set PC 2 initial power states for COC 4.2
	_set_ups_power(2, false)
	_set_pc_power(2, false)

	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	connected_cable_pc2 = true
	inserted_switch_pc2 = true
	connected_pc2_side = true

	# Pre-requisite cables visible in COC 4.2
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", true)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = true

func _setup_coc4_2_desktop_ui(root: Control) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Bottom-right user session label: CIRCUIT\student1
	var user_status_lbl = Label.new()
	user_status_lbl.text = "Logged in: CIRCUIT\\student1"
	user_status_lbl.anchor_left = 1.0
	user_status_lbl.anchor_top = 1.0
	user_status_lbl.anchor_right = 1.0
	user_status_lbl.anchor_bottom = 1.0
	user_status_lbl.offset_left = -260.0
	user_status_lbl.offset_top = -30.0
	user_status_lbl.offset_right = -10.0
	user_status_lbl.offset_bottom = -10.0
	user_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_status_lbl.add_theme_font_size_override("font_size", 12)
	user_status_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_status_lbl)

	# Desktop Icons
	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	var sdclt_icon = _create_pc2_desktop_icon("Backup & Restore", "res://assets/server_icon.png")
	icons_container.add_child(sdclt_icon)
	sdclt_icon.pressed.connect(func():
		_open_coc4_2_sdclt_window(root)
	)

	# Transparent Start Logo Button directly over the bottom-left screen logo
	var logo_btn = Button.new()
	logo_btn.name = "StartLogoBtn"
	logo_btn.anchor_left = 0.0
	logo_btn.anchor_bottom = 1.0
	logo_btn.anchor_right = 0.0
	logo_btn.anchor_top = 1.0
	logo_btn.offset_left = 4.0
	logo_btn.offset_top = -60.0
	logo_btn.offset_right = 65.0
	logo_btn.offset_bottom = -2.0
	logo_btn.flat = true
	logo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	logo_btn.pressed.connect(func():
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_toggle_pc1_start_menu()
	)
	root.add_child(logo_btn)
	root.move_child(logo_btn, root.get_child_count() - 1)

func _open_coc4_2_sdclt_window(root: Control) -> void:
	var existing = root.get_node_or_null("COC42_SdcltWindow")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	# Task 1 completed hook!
	if not _coc4_2_tasks_status[0]:
		_coc4_2_tasks_status[0] = true
		_refresh_checklist_items_unified_active()

	var win = PanelContainer.new()
	win.name = "COC42_SdcltWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -320.0
	win.offset_top = -220.0
	win.offset_right = 320.0
	win.offset_bottom = 220.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Backup and Restore (Windows 7)"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.visible = false)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Main Body: Left Sidebar + Right Main Area
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# Left Sidebar
	var sidebar_panel = PanelContainer.new()
	sidebar_panel.custom_minimum_size = Vector2(190, 0)
	var sb_style = StyleBoxFlat.new()
	sb_style.bg_color = Color(0.90, 0.93, 0.96)
	sb_style.border_color = Color(0.75, 0.80, 0.85)
	sb_style.border_width_right = 1
	sb_style.set_content_margin_all(10)
	sidebar_panel.add_theme_stylebox_override("panel", sb_style)

	var sidebar_vbox = VBoxContainer.new()
	sidebar_vbox.add_theme_constant_override("separation", 10)

	var create_img_btn = Button.new()
	create_img_btn.text = "Create a system image"
	create_img_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	create_img_btn.flat = true
	create_img_btn.add_theme_color_override("font_color", Color(0.118, 0.133, 0.176)) # Dark navy (#1E222D)
	create_img_btn.add_theme_color_override("font_hover_color", Color(0.0, 0.4, 0.8)) # Blue hover (#0066CC)
	create_img_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	create_img_btn.pressed.connect(func():
		_open_coc4_2_create_image_wizard(root, win)
	)
	sidebar_vbox.add_child(create_img_btn)

	var create_disc_btn = Button.new()
	create_disc_btn.text = "Create a system repair disc"
	create_disc_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	create_disc_btn.flat = true
	create_disc_btn.add_theme_color_override("font_color", Color(0.118, 0.133, 0.176))
	create_disc_btn.disabled = true
	sidebar_vbox.add_child(create_disc_btn)

	sidebar_panel.add_child(sidebar_vbox)
	body_hbox.add_child(sidebar_panel)

	# Right Area
	var right_margin = MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 14)
	right_margin.add_theme_constant_override("margin_right", 14)
	right_margin.add_theme_constant_override("margin_top", 14)
	right_margin.add_theme_constant_override("margin_bottom", 14)
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var right_vbox = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 10)

	var header_lbl = Label.new()
	header_lbl.text = "Back up or restore your files"
	header_lbl.add_theme_font_size_override("font_size", 14)
	header_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	right_vbox.add_child(header_lbl)

	var info_lbl = Label.new()
	info_lbl.text = "A system image is a copy of the drives required for Windows to run. You can use it to restore your computer if your hard drive or computer ever stops working."
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.add_theme_font_size_override("font_size", 11)
	info_lbl.add_theme_color_override("font_color", Color(0.25, 0.25, 0.25))
	right_vbox.add_child(info_lbl)

	right_margin.add_child(right_vbox)
	body_hbox.add_child(right_margin)

	vbox.add_child(body_hbox)
	root.add_child(win)

func _open_coc4_2_create_image_wizard(root: Control, sdclt_win: Control) -> void:
	var existing = root.get_node_or_null("COC42_CreateImageWizard")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	# Task 2 completed hook!
	if not _coc4_2_tasks_status[1]:
		_coc4_2_tasks_status[1] = true
		_refresh_checklist_items_unified_active()

	var win = PanelContainer.new()
	win.name = "COC42_CreateImageWizard"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -260.0
	win.offset_top = -180.0
	win.offset_right = 260.0
	win.offset_bottom = 180.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Create a system image"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.queue_free())
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Page 1 Body Container
	var body_margin = MarginContainer.new()
	body_margin.name = "WizardBodyMargin"
	body_margin.add_theme_constant_override("margin_left", 16)
	body_margin.add_theme_constant_override("margin_right", 16)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(body_margin)

	var _render_page1 = func():
		for c in body_margin.get_children(): c.queue_free()

		var body_vbox = VBoxContainer.new()
		body_vbox.add_theme_constant_override("separation", 10)

		var step_lbl = Label.new()
		step_lbl.text = "Where do you want to save the backup?"
		step_lbl.add_theme_font_size_override("font_size", 13)
		step_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
		body_vbox.add_child(step_lbl)

		var rad_hd = CheckBox.new()
		rad_hd.text = "On a hard disk"
		rad_hd.button_pressed = true
		rad_hd.add_theme_color_override("font_color", Color(0.0, 0.0, 0.0))
		rad_hd.add_theme_color_override("font_pressed_color", Color(0.0, 0.0, 0.0))
		rad_hd.add_theme_color_override("font_hover_color", Color(0.0, 0.0, 0.0))
		rad_hd.add_theme_color_override("font_hover_pressed_color", Color(0.0, 0.0, 0.0))
		rad_hd.add_theme_color_override("font_focus_color", Color(0.0, 0.0, 0.0))

		var rad_dvd = CheckBox.new()
		rad_dvd.text = "On one or more DVDs"
		rad_dvd.add_theme_color_override("font_color", Color(0.0, 0.0, 0.0))
		rad_dvd.add_theme_color_override("font_pressed_color", Color(0.0, 0.0, 0.0))
		rad_dvd.add_theme_color_override("font_hover_color", Color(0.0, 0.0, 0.0))
		rad_dvd.add_theme_color_override("font_hover_pressed_color", Color(0.0, 0.0, 0.0))
		rad_dvd.add_theme_color_override("font_focus_color", Color(0.0, 0.0, 0.0))

		var grp = ButtonGroup.new()
		rad_hd.button_group = grp
		rad_dvd.button_group = grp

		body_vbox.add_child(rad_hd)

		var opt_hbox = HBoxContainer.new()
		var dest_lbl = Label.new()
		dest_lbl.text = "      Destination:"
		dest_lbl.add_theme_font_size_override("font_size", 11)
		dest_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
		opt_hbox.add_child(dest_lbl)

		var dest_option = OptionButton.new()
		dest_option.add_item("Backup Drive (D:)", 0)
		dest_option.add_item("Local Disk (C:) [Not Recommended]", 1)
		dest_option.selected = 0
		dest_option.select(0)
		dest_option.custom_minimum_size = Vector2(240, 28)
		opt_hbox.add_child(dest_option)
		body_vbox.add_child(opt_hbox)

		body_vbox.add_child(rad_dvd)
		body_margin.add_child(body_vbox)

	_render_page1.call()

	# Bottom Button Row Container
	var btn_margin = MarginContainer.new()
	btn_margin.name = "WizardBtnMargin"
	btn_margin.add_theme_constant_override("margin_left", 14)
	btn_margin.add_theme_constant_override("margin_right", 14)
	btn_margin.add_theme_constant_override("margin_bottom", 12)
	vbox.add_child(btn_margin)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.name = "WizardBtnHBox"
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	btn_margin.add_child(btn_hbox)

	var next_btn = Button.new()
	next_btn.text = "Next >"
	next_btn.custom_minimum_size = Vector2(80, 28)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(80, 28)

	cancel_btn.pressed.connect(func(): win.queue_free())

	next_btn.pressed.connect(func():
		# Task 3 completed hook!
		if not _coc4_2_tasks_status[2]:
			_coc4_2_tasks_status[2] = true
			_refresh_checklist_items_unified_active()

		_show_coc4_2_confirm_page(win, root, sdclt_win)
	)

	btn_hbox.add_child(next_btn)
	btn_hbox.add_child(cancel_btn)

	root.add_child(win)

func _show_coc4_2_confirm_page(win: Control, root: Control, sdclt_win: Control) -> void:
	if not win or not is_instance_valid(win): return

	var body_margin = win.find_child("WizardBodyMargin", true, false) as MarginContainer
	if not body_margin: return

	for c in body_margin.get_children():
		c.queue_free()

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)

	var header_lbl = Label.new()
	header_lbl.text = "Confirm your backup settings"
	header_lbl.add_theme_font_size_override("font_size", 13)
	header_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	body_vbox.add_child(header_lbl)

	var info_lbl = Label.new()
	info_lbl.text = "Backup location: Backup Drive (D:)\n\nThe following drives will be backed up:"
	info_lbl.add_theme_font_size_override("font_size", 11)
	info_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	body_vbox.add_child(info_lbl)

	# Partitions Included List
	var part_panel = PanelContainer.new()
	var p_style = StyleBoxFlat.new()
	p_style.bg_color = Color(1, 1, 1)
	p_style.border_color = Color(0.7, 0.75, 0.8)
	p_style.border_width_left = 1
	p_style.border_width_top = 1
	p_style.border_width_right = 1
	p_style.border_width_bottom = 1
	p_style.set_content_margin_all(8)
	part_panel.add_theme_stylebox_override("panel", p_style)

	var part_vbox = VBoxContainer.new()
	part_vbox.add_theme_constant_override("separation", 4)

	var p1 = Label.new()
	p1.text = "☑ System Reserved (System)"
	p1.add_theme_font_size_override("font_size", 11)
	p1.add_theme_color_override("font_color", Color(0.1, 0.3, 0.6))

	var p2 = Label.new()
	p2.text = "☑ Local Disk (C:) (System)"
	p2.add_theme_font_size_override("font_size", 11)
	p2.add_theme_color_override("font_color", Color(0.1, 0.3, 0.6))

	part_vbox.add_child(p1)
	part_vbox.add_child(p2)
	part_panel.add_child(part_vbox)
	body_vbox.add_child(part_panel)

	body_margin.add_child(body_vbox)

	# Update bottom buttons for confirm page
	var btn_hbox = win.find_child("WizardBtnHBox", true, false) as HBoxContainer

	if btn_hbox:
		for c in btn_hbox.get_children(): c.queue_free()

		var start_btn = Button.new()
		start_btn.text = "Start backup"
		start_btn.custom_minimum_size = Vector2(100, 28)

		var cancel_btn = Button.new()
		cancel_btn.text = "Cancel"
		cancel_btn.custom_minimum_size = Vector2(80, 28)
		cancel_btn.pressed.connect(func(): win.queue_free())

		start_btn.pressed.connect(func():
			# Task 4 completed hook!
			if not _coc4_2_tasks_status[3]:
				_coc4_2_tasks_status[3] = true
				_refresh_checklist_items_unified_active()

			_start_coc4_2_backup_process(win, root, sdclt_win)
		)

		btn_hbox.add_child(start_btn)
		btn_hbox.add_child(cancel_btn)

func _start_coc4_2_backup_process(win: Control, root: Control, sdclt_win: Control) -> void:
	win.queue_free()

	# Progress Dialog
	var prog_dlg = PanelContainer.new()
	prog_dlg.name = "COC42_BackupProgressDialog"
	prog_dlg.anchor_left = 0.5
	prog_dlg.anchor_top = 0.5
	prog_dlg.anchor_right = 0.5
	prog_dlg.anchor_bottom = 0.5
	prog_dlg.offset_left = -180.0
	prog_dlg.offset_top = -65.0
	prog_dlg.offset_right = 180.0
	prog_dlg.offset_bottom = 65.0

	var p_style = StyleBoxFlat.new()
	p_style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	p_style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	p_style.border_width_left = 1
	p_style.border_width_top = 1
	p_style.border_width_right = 1
	p_style.border_width_bottom = 1
	p_style.set_corner_radius_all(6)
	prog_dlg.add_theme_stylebox_override("panel", p_style)

	var p_vbox = VBoxContainer.new()
	p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	p_vbox.add_theme_constant_override("separation", 8)

	var status_l = Label.new()
	status_l.text = "Creating a shadow copy..."
	status_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_l.add_theme_font_size_override("font_size", 12)
	status_l.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	p_vbox.add_child(status_l)

	prog_dlg.add_child(p_vbox)
	root.add_child(prog_dlg)

	get_tree().create_timer(1.5).timeout.connect(func():
		if is_instance_valid(status_l):
			status_l.text = "Saving system image to Backup Drive (D:)..."

		get_tree().create_timer(2.0).timeout.connect(func():
			if is_instance_valid(prog_dlg): prog_dlg.queue_free()

			# System repair disc prompt
			var disc_dlg = PanelContainer.new()
			disc_dlg.name = "COC42_RepairDiscPrompt"
			disc_dlg.anchor_left = 0.5
			disc_dlg.anchor_top = 0.5
			disc_dlg.anchor_right = 0.5
			disc_dlg.anchor_bottom = 0.5
			disc_dlg.offset_left = -190.0
			disc_dlg.offset_top = -70.0
			disc_dlg.offset_right = 190.0
			disc_dlg.offset_bottom = 70.0

			disc_dlg.add_theme_stylebox_override("panel", p_style)

			var d_vbox = VBoxContainer.new()
			d_vbox.add_theme_constant_override("separation", 10)

			var prompt_l = Label.new()
			prompt_l.text = "Do you want to create a system repair disc?"
			prompt_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			prompt_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			prompt_l.add_theme_font_size_override("font_size", 12)
			prompt_l.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
			d_vbox.add_child(prompt_l)

			var d_btn_row = HBoxContainer.new()
			d_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
			d_btn_row.add_theme_constant_override("separation", 10)

			var yes_b = Button.new()
			yes_b.text = "Yes"
			yes_b.custom_minimum_size = Vector2(70, 28)

			var no_b = Button.new()
			no_b.text = "No"
			no_b.custom_minimum_size = Vector2(70, 28)

			var close_b = Button.new()
			close_b.text = "Close"
			close_b.custom_minimum_size = Vector2(70, 28)

			var _finish_repair_prompt = func():
				disc_dlg.queue_free()

				# Success Modal
				var succ_dlg = PanelContainer.new()
				succ_dlg.name = "COC42_BackupSuccessDialog"
				succ_dlg.anchor_left = 0.5
				succ_dlg.anchor_top = 0.5
				succ_dlg.anchor_right = 0.5
				succ_dlg.anchor_bottom = 0.5
				succ_dlg.offset_left = -170.0
				succ_dlg.offset_top = -60.0
				succ_dlg.offset_right = 170.0
				succ_dlg.offset_bottom = 60.0

				succ_dlg.add_theme_stylebox_override("panel", p_style)

				var s_vbox = VBoxContainer.new()
				s_vbox.add_theme_constant_override("separation", 10)

				var succ_l = Label.new()
				succ_l.text = "The backup completed successfully."
				succ_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				succ_l.add_theme_font_size_override("font_size", 12)
				succ_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
				s_vbox.add_child(succ_l)

				var s_close_b = Button.new()
				s_close_b.text = "Close"
				s_close_b.custom_minimum_size = Vector2(80, 28)
				s_close_b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
				s_close_b.pressed.connect(func():
					succ_dlg.queue_free()
					if is_instance_valid(sdclt_win): sdclt_win.visible = false

					# Task 5 completed hook!
					if not _coc4_2_tasks_status[4]:
						_coc4_2_tasks_status[4] = true
						_refresh_checklist_items_unified_active()

					_check_coc4_2_overall_completion()
				)
				s_vbox.add_child(s_close_b)
				succ_dlg.add_child(s_vbox)
				root.add_child(succ_dlg)

			yes_b.pressed.connect(_finish_repair_prompt)
			no_b.pressed.connect(_finish_repair_prompt)
			close_b.pressed.connect(_finish_repair_prompt)

			d_btn_row.add_child(yes_b)
			d_btn_row.add_child(no_b)
			d_btn_row.add_child(close_b)
			d_vbox.add_child(d_btn_row)
			disc_dlg.add_child(d_vbox)
			root.add_child(disc_dlg)
		)
	)

func _check_coc4_2_overall_completion() -> void:
	for status in _coc4_2_tasks_status:
		if not status: return

	# Disable all desktop interactions
	var root = null
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")

	if root:
		var icons_container = root.get_node_or_null("DesktopIconsContainer")
		if icons_container and is_instance_valid(icons_container):
			for child in icons_container.get_children():
				if child is Button:
					(child as Button).disabled = true

	get_tree().create_timer(2.0).timeout.connect(func():
		_show_coc4_2_completion_modal(root)
	)

func _show_coc4_2_completion_modal(parent_root: Node) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var target = parent_root
	if not target or not is_instance_valid(target):
		var ui_node = get_node_or_null("UI")
		if ui_node: target = ui_node
		else: target = self

	# Close all open windows
	if target:
		for win_name in ["COC42_SdcltWindow", "COC42_CreateImageWizard", "COC42_BackupProgressDialog", "COC42_RepairDiscPrompt", "COC42_BackupSuccessDialog"]:
			var w = target.get_node_or_null(win_name)
			if w and is_instance_valid(w):
				w.queue_free()

		var icons_container = target.get_node_or_null("DesktopIconsContainer")
		if icons_container and is_instance_valid(icons_container):
			for child in icons_container.get_children():
				if child is Button:
					(child as Button).disabled = true

	var existing = target.get_node_or_null("COC4_2_CompletionModal")
	if existing and is_instance_valid(existing):
		return

	# Full-screen backdrop blocker overlay behind completion modal
	var backdrop = Control.new()
	backdrop.name = "ModalBackdropBlocker"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	target.add_child(backdrop)

	var modal = PanelContainer.new()
	modal.name = "COC4_2_CompletionModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.12, 0.22, 0.98)
	style.border_color = Color(0.3, 0.85, 0.4, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 14
	modal.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "QUEST 4.2 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	var badge = Label.new()
	badge.text = "🏆 FULL SYSTEM IMAGE BACKUP SUCCESS 🏆"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	vbox.add_child(badge)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Create Full System Image Backup\nStatus: SUCCESS!\n\nSuccessfully launched Backup and Restore (sdclt), selected 'Create a system image', configured backup destination to Backup Drive (D:), confirmed system partitions (System Reserved & C:), and completed full image creation."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(160, 40)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.set_corner_radius_all(6)
	finish_btn.add_theme_stylebox_override("normal", eb_norm)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
			_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(finish_btn)
	target.add_child(modal)

# ==============================================================================
# COC 4.3 — SOFTWARE MAINTENANCE & THREAT REMEDIATION IMPLEMENTATION
# ==============================================================================

func _setup_coc4_3_environment() -> void:
	ups_main_power_on = true
	server_switch_power_on = true
	Global.is_pc_power_on = false

	# Set PC 2 initial power states for COC 4.3
	_set_ups_power(2, false)
	_set_pc_power(2, false)

	connected_cable_pc1 = true
	inserted_switch_pc1 = true
	connected_pc1_side = true
	connected_cable_pc2 = true
	inserted_switch_pc2 = true
	connected_pc2_side = true

	# Pre-requisite cables visible in COC 4.3
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", true)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", true)
	var set_node = get_node_or_null("Set")
	if not set_node: set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = true
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = true

func _setup_coc4_3_desktop_ui(root: Control) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	# Bottom-right user session label: CIRCUIT\student1
	var user_status_lbl = Label.new()
	user_status_lbl.text = "Logged in: CIRCUIT\\student1"
	user_status_lbl.anchor_left = 1.0
	user_status_lbl.anchor_top = 1.0
	user_status_lbl.anchor_right = 1.0
	user_status_lbl.anchor_bottom = 1.0
	user_status_lbl.offset_left = -260.0
	user_status_lbl.offset_top = -30.0
	user_status_lbl.offset_right = -10.0
	user_status_lbl.offset_bottom = -10.0
	user_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	user_status_lbl.add_theme_font_size_override("font_size", 12)
	user_status_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	root.add_child(user_status_lbl)

	# Desktop Icons container
	var icons_container = VBoxContainer.new()
	icons_container.name = "DesktopIconsContainer"
	icons_container.offset_left = 30
	icons_container.offset_top = 60
	icons_container.add_theme_constant_override("separation", 24)
	root.add_child(icons_container)

	var cleanmgr_icon = _create_pc2_desktop_icon("Disk Cleanup", "res://assets/server_icon.png")
	icons_container.add_child(cleanmgr_icon)
	cleanmgr_icon.pressed.connect(func():
		_open_coc4_3_cleanmgr_drive_select(root)
	)

	var dfrgui_icon = _create_pc2_desktop_icon("Defrag & Optimize", "res://assets/installer_icon.png")
	icons_container.add_child(dfrgui_icon)
	dfrgui_icon.pressed.connect(func():
		_open_coc4_3_dfrgui_window(root)
	)

	var defender_icon = _create_pc2_desktop_icon("Windows Security", "res://assets/network_icon.png")
	icons_container.add_child(defender_icon)
	defender_icon.pressed.connect(func():
		_open_coc4_3_windows_security_window(root)
	)

	# Transparent Start Logo Button directly over the bottom-left screen logo
	var logo_btn = Button.new()
	logo_btn.name = "StartLogoBtn"
	logo_btn.anchor_left = 0.0
	logo_btn.anchor_bottom = 1.0
	logo_btn.anchor_right = 0.0
	logo_btn.anchor_top = 1.0
	logo_btn.offset_left = 4.0
	logo_btn.offset_top = -60.0
	logo_btn.offset_right = 65.0
	logo_btn.offset_bottom = -2.0
	logo_btn.flat = true
	logo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	logo_btn.pressed.connect(func():
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_toggle_pc1_start_menu()
	)
	root.add_child(logo_btn)
	root.move_child(logo_btn, root.get_child_count() - 1)

# ------------------------------------------------------------------------------
# TASK 1 — DISK CLEANUP (cleanmgr)
# ------------------------------------------------------------------------------
func _open_coc4_3_cleanmgr_drive_select(root: Control) -> void:
	var existing = root.get_node_or_null("COC43_CleanmgrDriveSelect")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "COC43_CleanmgrDriveSelect"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -170.0
	win.offset_top = -80.0
	win.offset_right = 170.0
	win.offset_bottom = 80.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 4
	tb_style.content_margin_bottom = 4
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Disk Cleanup : Drive Selection"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.queue_free())
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Body
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var b_vbox = VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 8)

	var lbl = Label.new()
	lbl.text = "Select the drive you want to clean up."
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	b_vbox.add_child(lbl)

	var opt_hbox = HBoxContainer.new()
	var drives_lbl = Label.new()
	drives_lbl.text = "Drives:  "
	drives_lbl.add_theme_font_size_override("font_size", 11)
	drives_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	opt_hbox.add_child(drives_lbl)

	var drive_option = OptionButton.new()
	drive_option.add_item("Drive (C:)", 0)
	drive_option.add_item("Backup Drive (D:)", 1)
	drive_option.selected = 0
	drive_option.select(0)
	drive_option.custom_minimum_size = Vector2(180, 26)
	opt_hbox.add_child(drive_option)
	b_vbox.add_child(opt_hbox)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(70, 26)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(70, 26)
	cancel_btn.pressed.connect(func(): win.queue_free())

	ok_btn.pressed.connect(func():
		win.queue_free()
		_open_coc4_3_cleanmgr_main_window(root)
	)

	btn_hbox.add_child(ok_btn)
	btn_hbox.add_child(cancel_btn)
	b_vbox.add_child(btn_hbox)

	margin.add_child(b_vbox)
	vbox.add_child(margin)
	root.add_child(win)

func _open_coc4_3_cleanmgr_main_window(root: Control) -> void:
	var win = PanelContainer.new()
	win.name = "COC43_CleanmgrMainWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -210.0
	win.offset_top = -180.0
	win.offset_right = 210.0
	win.offset_bottom = 180.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 4
	tb_style.content_margin_bottom = 4
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Disk Cleanup for Local Disk (C:)"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.queue_free())
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Body
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var b_vbox = VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 8)

	var desc_l = Label.new()
	desc_l.text = "You can use Disk Cleanup to free up to 1.25 GB of disk space on (C:)."
	desc_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_l.add_theme_font_size_override("font_size", 11)
	desc_l.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	b_vbox.add_child(desc_l)

	var files_hdr = Label.new()
	files_hdr.text = "Files to delete:"
	files_hdr.add_theme_font_size_override("font_size", 11)
	files_hdr.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	b_vbox.add_child(files_hdr)

	# Checkboxes List Container
	var list_panel = PanelContainer.new()
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(1, 1, 1)
	lp_style.border_color = Color(0.7, 0.75, 0.8)
	lp_style.border_width_left = 1
	lp_style.border_width_top = 1
	lp_style.border_width_right = 1
	lp_style.border_width_bottom = 1
	lp_style.set_content_margin_all(6)
	list_panel.add_theme_stylebox_override("panel", lp_style)

	var list_vbox = VBoxContainer.new()
	list_vbox.add_theme_constant_override("separation", 6)

	var items_data = [
		{"label": "Downloaded Program Files (0 KB)", "checked": true},
		{"label": "Temporary Internet Files (45.2 MB)", "checked": true},
		{"label": "Recycle Bin (1.2 GB)", "checked": false},
		{"label": "Temporary files (850 MB)", "checked": false},
		{"label": "Thumbnails (120 MB)", "checked": false}
	]

	for item in items_data:
		var cb = CheckBox.new()
		cb.text = item["label"]
		cb.button_pressed = item["checked"]
		cb.custom_minimum_size = Vector2(0, 22)
		cb.add_theme_color_override("font_color", Color(0.118, 0.133, 0.176))
		cb.add_theme_color_override("font_pressed_color", Color(0.118, 0.133, 0.176))
		cb.add_theme_color_override("font_hover_color", Color(0.118, 0.133, 0.176))
		cb.add_theme_color_override("font_hover_pressed_color", Color(0.118, 0.133, 0.176))
		cb.add_theme_color_override("font_focus_color", Color(0.118, 0.133, 0.176))
		list_vbox.add_child(cb)

	list_panel.add_child(list_vbox)
	b_vbox.add_child(list_panel)

	# Button Row
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(70, 26)

	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(70, 26)
	cancel_btn.pressed.connect(func(): win.queue_free())

	ok_btn.pressed.connect(func():
		# Confirm Delete Prompt
		var confirm_dlg = PanelContainer.new()
		confirm_dlg.name = "COC43_DeleteFilesConfirm"
		confirm_dlg.anchor_left = 0.5
		confirm_dlg.anchor_top = 0.5
		confirm_dlg.anchor_right = 0.5
		confirm_dlg.anchor_bottom = 0.5
		confirm_dlg.offset_left = -160.0
		confirm_dlg.offset_top = -60.0
		confirm_dlg.offset_right = 160.0
		confirm_dlg.offset_bottom = 60.0

		confirm_dlg.add_theme_stylebox_override("panel", style)

		var c_vbox = VBoxContainer.new()
		c_vbox.add_theme_constant_override("separation", 10)

		var c_lbl = Label.new()
		c_lbl.text = "Are you sure you want to permanently delete these files?"
		c_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		c_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		c_lbl.add_theme_font_size_override("font_size", 11)
		c_lbl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
		c_vbox.add_child(c_lbl)

		var c_btn_row = HBoxContainer.new()
		c_btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
		c_btn_row.add_theme_constant_override("separation", 10)

		var del_b = Button.new()
		del_b.text = "Delete Files"
		del_b.custom_minimum_size = Vector2(90, 26)

		var can_b = Button.new()
		can_b.text = "Cancel"
		can_b.custom_minimum_size = Vector2(70, 26)
		can_b.pressed.connect(func(): confirm_dlg.queue_free())

		del_b.pressed.connect(func():
			confirm_dlg.queue_free()
			win.queue_free()

			# Progress simulation 1.5s
			var prog_dlg = PanelContainer.new()
			prog_dlg.anchor_left = 0.5
			prog_dlg.anchor_top = 0.5
			prog_dlg.anchor_right = 0.5
			prog_dlg.anchor_bottom = 0.5
			prog_dlg.offset_left = -150.0
			prog_dlg.offset_top = -45.0
			prog_dlg.offset_right = 150.0
			prog_dlg.offset_bottom = 45.0
			prog_dlg.add_theme_stylebox_override("panel", style)

			var p_vbox = VBoxContainer.new()
			p_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
			var p_lbl = Label.new()
			p_lbl.text = "Cleaning up Drive (C:)..."
			p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			p_lbl.add_theme_font_size_override("font_size", 11)
			p_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
			p_vbox.add_child(p_lbl)
			prog_dlg.add_child(p_vbox)
			root.add_child(prog_dlg)

			get_tree().create_timer(1.5).timeout.connect(func():
				if is_instance_valid(prog_dlg): prog_dlg.queue_free()

				# Task 1 completed hook!
				if not _coc4_3_tasks_status[0]:
					_coc4_3_tasks_status[0] = true
					_refresh_checklist_items_unified_active()
					_check_coc4_3_overall_completion()
			)
		)

		c_btn_row.add_child(del_b)
		c_btn_row.add_child(can_b)
		c_vbox.add_child(c_btn_row)
		confirm_dlg.add_child(c_vbox)
		root.add_child(confirm_dlg)
	)

	btn_hbox.add_child(ok_btn)
	btn_hbox.add_child(cancel_btn)
	b_vbox.add_child(btn_hbox)

	margin.add_child(b_vbox)
	vbox.add_child(margin)
	root.add_child(win)

# ------------------------------------------------------------------------------
# TASK 2 — DRIVE OPTIMIZATION (dfrgui)
# ------------------------------------------------------------------------------
func _open_coc4_3_dfrgui_window(root: Control) -> void:
	var existing = root.get_node_or_null("COC43_DfrguiWindow")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "COC43_DfrguiWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -260.0
	win.offset_top = -180.0
	win.offset_right = 260.0
	win.offset_bottom = 180.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 4
	tb_style.content_margin_bottom = 4
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Optimize Drives"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.queue_free())
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Body
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 12)
	margin.add_theme_constant_override("margin_bottom", 12)
	margin.size_flags_vertical = Control.SIZE_EXPAND_FILL

	var b_vbox = VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 10)

	var hdr = Label.new()
	hdr.text = "You can optimize your drives to help your computer run more efficiently."
	hdr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	b_vbox.add_child(hdr)

	# Drives Table
	var table_panel = PanelContainer.new()
	var tp_style = StyleBoxFlat.new()
	tp_style.bg_color = Color(1, 1, 1)
	tp_style.border_color = Color(0.7, 0.75, 0.8)
	tp_style.border_width_left = 1
	tp_style.border_width_top = 1
	tp_style.border_width_right = 1
	tp_style.border_width_bottom = 1
	tp_style.set_content_margin_all(6)
	table_panel.add_theme_stylebox_override("panel", tp_style)

	var table_vbox = VBoxContainer.new()
	table_vbox.add_theme_constant_override("separation", 6)

	var row_hdr = HBoxContainer.new()
	var col1_h = Label.new(); col1_h.text = "Drive"; col1_h.custom_minimum_size = Vector2(110, 0); col1_h.add_theme_font_size_override("font_size", 11); col1_h.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	var col2_h = Label.new(); col2_h.text = "Media type"; col2_h.custom_minimum_size = Vector2(120, 0); col2_h.add_theme_font_size_override("font_size", 11); col2_h.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	var col3_h = Label.new(); col3_h.text = "Current status"; col3_h.size_flags_horizontal = Control.SIZE_EXPAND_FILL; col3_h.add_theme_font_size_override("font_size", 11); col3_h.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	row_hdr.add_child(col1_h); row_hdr.add_child(col2_h); row_hdr.add_child(col3_h)
	table_vbox.add_child(row_hdr)
	table_vbox.add_child(HSeparator.new())

	var row_c = HBoxContainer.new()
	var drive_l = Label.new(); drive_l.text = "Local Disk (C:)"; drive_l.custom_minimum_size = Vector2(110, 0); drive_l.add_theme_font_size_override("font_size", 11); drive_l.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	var media_l = Label.new(); media_l.text = "Hard disk drive"; media_l.custom_minimum_size = Vector2(120, 0); media_l.add_theme_font_size_override("font_size", 11); media_l.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	var status_l = Label.new(); status_l.text = "OK (0% fragmented)"; status_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL; status_l.add_theme_font_size_override("font_size", 11); status_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
	row_c.add_child(drive_l); row_c.add_child(media_l); row_c.add_child(status_l)
	table_vbox.add_child(row_c)

	table_panel.add_child(table_vbox)
	b_vbox.add_child(table_panel)

	# Buttons Row
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)

	var opt_btn = Button.new()
	opt_btn.text = "Optimize"
	opt_btn.custom_minimum_size = Vector2(90, 28)

	var close_b = Button.new()
	close_b.text = "Close"
	close_b.custom_minimum_size = Vector2(80, 28)

	close_b.pressed.connect(func():
		win.queue_free()
		_check_coc4_3_overall_completion()
	)

	opt_btn.pressed.connect(func():
		opt_btn.disabled = true
		status_l.text = "Pass 1: Relocating..."
		status_l.add_theme_color_override("font_color", Color(0.8, 0.4, 0.0))

		get_tree().create_timer(1.2).timeout.connect(func():
			if is_instance_valid(status_l):
				status_l.text = "Pass 1: Defragmenting..."

			get_tree().create_timer(1.5).timeout.connect(func():
				if is_instance_valid(status_l):
					status_l.text = "OK (0% fragmented)"
					status_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
				if is_instance_valid(opt_btn):
					opt_btn.disabled = false

				# Task 2 completed hook!
				if not _coc4_3_tasks_status[1]:
					_coc4_3_tasks_status[1] = true
					_refresh_checklist_items_unified_active()
			)
		)
	)

	btn_hbox.add_child(opt_btn)
	btn_hbox.add_child(close_b)
	b_vbox.add_child(btn_hbox)

	margin.add_child(b_vbox)
	vbox.add_child(margin)
	root.add_child(win)

# ------------------------------------------------------------------------------
# TASK 3, 4, 5 — WINDOWS SECURITY (Virus & Threat Protection / Scan / Remediation)
# ------------------------------------------------------------------------------
func _open_coc4_3_windows_security_window(root: Control) -> void:
	var existing = root.get_node_or_null("COC43_WindowsSecurityWindow")
	if existing and is_instance_valid(existing):
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return

	var win = PanelContainer.new()
	win.name = "COC43_WindowsSecurityWindow"
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -300.0
	win.offset_top = -200.0
	win.offset_right = 300.0
	win.offset_bottom = 200.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	win.add_theme_stylebox_override("panel", style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	win.add_child(vbox)

	# Title Bar
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.18, 0.22, 0.28, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)

	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "Windows Security"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 13)
	tb_hbox.add_child(title_lbl)

	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)

	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): win.visible = false)
	tb_hbox.add_child(close_btn)

	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, win)

	# Body: Left Navigation + Right Content
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL

	# Navigation Sidebar
	var nav_panel = PanelContainer.new()
	nav_panel.custom_minimum_size = Vector2(180, 0)
	var ns_style = StyleBoxFlat.new()
	ns_style.bg_color = Color(0.90, 0.93, 0.96)
	ns_style.border_color = Color(0.75, 0.80, 0.85)
	ns_style.border_width_right = 1
	ns_style.set_content_margin_all(8)
	nav_panel.add_theme_stylebox_override("panel", ns_style)

	var nav_vbox = VBoxContainer.new()
	nav_vbox.add_theme_constant_override("separation", 8)

	var home_btn = Button.new()
	home_btn.text = " 🏠 Home"
	home_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	home_btn.flat = true
	home_btn.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12))

	var vtp_btn = Button.new()
	vtp_btn.text = " 🛡️ Virus & threat protection"
	vtp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	vtp_btn.flat = true
	vtp_btn.add_theme_color_override("font_color", Color(0.05, 0.35, 0.75))
	vtp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	nav_vbox.add_child(home_btn)
	nav_vbox.add_child(vtp_btn)
	nav_panel.add_child(nav_vbox)
	body_hbox.add_child(nav_panel)

	# Right Content Area
	var content_margin = MarginContainer.new()
	content_margin.name = "SecurityContentMargin"
	content_margin.add_theme_constant_override("margin_left", 16)
	content_margin.add_theme_constant_override("margin_right", 16)
	content_margin.add_theme_constant_override("margin_top", 14)
	content_margin.add_theme_constant_override("margin_bottom", 14)
	content_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	# Home Screen Render
	var _render_home = func():
		for c in content_margin.get_children(): c.queue_free()
		var h_vbox = VBoxContainer.new()
		h_vbox.add_theme_constant_override("separation", 10)

		var h_lbl = Label.new()
		h_lbl.text = "Security at a glance"
		h_lbl.add_theme_font_size_override("font_size", 15)
		h_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
		h_vbox.add_child(h_lbl)

		var info_l = Label.new()
		info_l.text = "Select Virus & threat protection to view options."
		info_l.add_theme_font_size_override("font_size", 11)
		info_l.add_theme_color_override("font_color", Color(0.25, 0.25, 0.25))
		h_vbox.add_child(info_l)
		content_margin.add_child(h_vbox)

	_render_coc4_3_vtp_view(content_margin)

	home_btn.pressed.connect(func():
		vtp_btn.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12))
		home_btn.add_theme_color_override("font_color", Color(0.05, 0.35, 0.75))
		_render_home.call()
	)

	vtp_btn.pressed.connect(func():
		home_btn.add_theme_color_override("font_color", Color(0.12, 0.12, 0.12))
		vtp_btn.add_theme_color_override("font_color", Color(0.05, 0.35, 0.75))
		_render_coc4_3_vtp_view(content_margin)
	)

	body_hbox.add_child(content_margin)
	vbox.add_child(body_hbox)
	root.add_child(win)

func _render_coc4_3_vtp_view(content_margin: MarginContainer) -> void:
	if not content_margin or not is_instance_valid(content_margin): return

	# Task 3 completed hook!
	if not _coc4_3_tasks_status[2]:
		_coc4_3_tasks_status[2] = true
		_refresh_checklist_items_unified_active()

	for c in content_margin.get_children(): c.queue_free()
	var v_vbox = VBoxContainer.new()
	v_vbox.name = "VTP_Container"
	v_vbox.add_theme_constant_override("separation", 10)

	var hdr_l = Label.new()
	hdr_l.text = "Virus & threat protection"
	hdr_l.add_theme_font_size_override("font_size", 15)
	hdr_l.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	v_vbox.add_child(hdr_l)

	var sub_l = Label.new()
	sub_l.name = "StatusSubLabel"
	if _coc4_3_tasks_status[4]:
		sub_l.text = "No current threats."
		sub_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
	elif _coc4_3_tasks_status[3]:
		sub_l.text = "Current threats found:"
		sub_l.add_theme_color_override("font_color", Color(0.8, 0.15, 0.15))
	else:
		sub_l.text = "Current threats"
		sub_l.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	sub_l.add_theme_font_size_override("font_size", 12)
	v_vbox.add_child(sub_l)

	# Action Panel Container
	var act_panel = PanelContainer.new()
	act_panel.name = "ActionPanel"
	var ap_style = StyleBoxFlat.new()
	ap_style.bg_color = Color(1, 1, 1)
	ap_style.border_color = Color(0.75, 0.8, 0.85)
	ap_style.border_width_left = 1
	ap_style.border_width_top = 1
	ap_style.border_width_right = 1
	ap_style.border_width_bottom = 1
	ap_style.set_content_margin_all(10)
	act_panel.add_theme_stylebox_override("panel", ap_style)

	var act_vbox = VBoxContainer.new()
	act_vbox.name = "ActionVBox"
	act_vbox.add_theme_constant_override("separation", 8)

	if _coc4_3_tasks_status[4]:
		var clean_l = Label.new()
		clean_l.text = "Your device is protected."
		clean_l.add_theme_font_size_override("font_size", 11)
		clean_l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
		act_vbox.add_child(clean_l)
	elif _coc4_3_tasks_status[3]:
		var threat_l = Label.new()
		threat_l.text = "Threat found: Trojan:Win32/MalwareTest"
		threat_l.add_theme_font_size_override("font_size", 11)
		threat_l.add_theme_color_override("font_color", Color(0.8, 0.1, 0.1))
		act_vbox.add_child(threat_l)

		var act_hbox = HBoxContainer.new()
		var a_lbl = Label.new()
		a_lbl.text = "Action: "
		a_lbl.add_theme_font_size_override("font_size", 11)
		a_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
		act_hbox.add_child(a_lbl)

		var act_opt = OptionButton.new()
		act_opt.add_item("Quarantine", 0)
		act_opt.add_item("Remove", 1)
		act_opt.selected = 0
		act_opt.select(0)
		act_opt.custom_minimum_size = Vector2(140, 26)
		act_hbox.add_child(act_opt)
		act_vbox.add_child(act_hbox)

		var start_act_btn = Button.new()
		start_act_btn.text = "Start actions"
		start_act_btn.custom_minimum_size = Vector2(110, 28)
		start_act_btn.pressed.connect(func():
			# Task 5 completed hook!
			if not _coc4_3_tasks_status[4]:
				_coc4_3_tasks_status[4] = true
				_refresh_checklist_items_unified_active()
				_render_coc4_3_vtp_view(content_margin)
				_check_coc4_3_overall_completion()
		)
		act_vbox.add_child(start_act_btn)
	else:
		var scan_lbl = Label.new()
		scan_lbl.text = "Quick scan checks common locations for threats."
		scan_lbl.add_theme_font_size_override("font_size", 11)
		scan_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
		act_vbox.add_child(scan_lbl)

		var q_scan_btn = Button.new()
		q_scan_btn.text = "Quick scan"
		q_scan_btn.custom_minimum_size = Vector2(110, 28)
		q_scan_btn.pressed.connect(func():
			q_scan_btn.disabled = true
			scan_lbl.text = "Quick scan in progress...\nFiles scanned: 34,812  |  Estimated time remaining: 00:00:02"
			scan_lbl.add_theme_color_override("font_color", Color(0.0, 0.4, 0.8))

			get_tree().create_timer(2.0).timeout.connect(func():
				# Task 4 completed hook!
				if not _coc4_3_tasks_status[3]:
					_coc4_3_tasks_status[3] = true
					_refresh_checklist_items_unified_active()
					_render_coc4_3_vtp_view(content_margin)
			)
		)
		act_vbox.add_child(q_scan_btn)

	act_panel.add_child(act_vbox)
	v_vbox.add_child(act_panel)
	content_margin.add_child(v_vbox)

func _check_coc4_3_overall_completion() -> void:
	for status in _coc4_3_tasks_status:
		if not status: return

	var root = null
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")

	if root:
		var icons_container = root.get_node_or_null("DesktopIconsContainer")
		if icons_container and is_instance_valid(icons_container):
			for child in icons_container.get_children():
				if child is Button:
					(child as Button).disabled = true

	get_tree().create_timer(2.0).timeout.connect(func():
		_show_coc4_3_completion_modal(root)
	)

func _show_coc4_3_completion_modal(parent_root: Node) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var target = parent_root
	if not target or not is_instance_valid(target):
		var ui_node = get_node_or_null("UI")
		if ui_node: target = ui_node
		else: target = self

	# Close all open windows
	if target:
		for win_name in ["COC43_CleanmgrDriveSelect", "COC43_CleanmgrMainWindow", "COC43_DeleteFilesConfirm", "COC43_DfrguiWindow", "COC43_WindowsSecurityWindow"]:
			var w = target.get_node_or_null(win_name)
			if w and is_instance_valid(w):
				w.queue_free()

		var icons_container = target.get_node_or_null("DesktopIconsContainer")
		if icons_container and is_instance_valid(icons_container):
			for child in icons_container.get_children():
				if child is Button:
					(child as Button).disabled = true

	var existing = target.get_node_or_null("COC4_3_CompletionModal")
	if existing and is_instance_valid(existing):
		return

	# Full-screen backdrop blocker overlay behind completion modal
	var backdrop = Control.new()
	backdrop.name = "ModalBackdropBlocker"
	backdrop.set_anchors_preset(Control.PRESET_FULL_RECT)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	target.add_child(backdrop)

	var modal = PanelContainer.new()
	modal.name = "COC4_3_CompletionModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -240.0
	modal.offset_top = -150.0
	modal.offset_right = 240.0
	modal.offset_bottom = 150.0

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.06, 0.12, 0.22, 0.98)
	style.border_color = Color(0.3, 0.85, 0.4, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 14
	modal.add_theme_stylebox_override("panel", style)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 22)
	margin.add_theme_constant_override("margin_right", 22)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	modal.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "QUEST 4.3 COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4))
	vbox.add_child(title)

	var badge = Label.new()
	badge.text = "🏆 SOFTWARE MAINTENANCE & THREAT REMEDIATION SUCCESS 🏆"
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge.add_theme_font_size_override("font_size", 13)
	badge.add_theme_color_override("font_color", Color(1.0, 0.84, 0.0))
	vbox.add_child(badge)

	vbox.add_child(HSeparator.new())

	var desc = Label.new()
	desc.text = "Task: Software Maintenance & Threat Remediation\nStatus: SUCCESS!\n\nSuccessfully executed Disk Cleanup (cleanmgr), completed Drive Optimization on Drive (C:) (dfrgui), accessed Windows Security Virus & threat protection, performed Quick Scan, and remediated detected threat Trojan:Win32/MalwareTest."
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.add_theme_font_size_override("font_size", 11)
	desc.add_theme_color_override("font_color", Color(0.85, 0.95, 0.88))
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(desc)

	var finish_btn = Button.new()
	finish_btn.text = " Finish & Return "
	finish_btn.custom_minimum_size = Vector2(160, 40)
	finish_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	finish_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND

	var eb_norm = StyleBoxFlat.new()
	eb_norm.bg_color = Color(0.12, 0.50, 0.28, 0.95)
	eb_norm.set_corner_radius_all(6)
	finish_btn.add_theme_stylebox_override("normal", eb_norm)

	finish_btn.pressed.connect(func():
		Global.play_click()
		Global.active_simulator_quest = 0
		Global.is_pc_quest_mode = false
		Global.reset_mode_states()
		if _monitor_overlay and is_instance_valid(_monitor_overlay):
			_monitor_overlay.queue_free()
			_monitor_overlay = null
		pc2_monitor_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		get_tree().change_scene_to_file("res://scenes/selectmodes.tscn")
	)
	vbox.add_child(finish_btn)
	target.add_child(modal)

# ------------------------------------------------------------------------------
# COC 4.6 MONITOR UI & SYSTEM RECOVERY FLOW
# ------------------------------------------------------------------------------
func _launch_coc4_6_monitor_ui() -> void:
	if not _coc4_6_pc_powered_on:
		return

	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
	if _monitor_overlay and is_instance_valid(_monitor_overlay):
		_monitor_overlay.queue_free()

	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_monitor_overlay = CanvasLayer.new()
	_monitor_overlay.name = "COC4_6_MonitorOverlay"
	_monitor_overlay.layer = 100
	pc1_monitor_overlay = _monitor_overlay

	var root = Control.new()
	root.name = "PC1MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_monitor_overlay.add_child(root)
	add_child(_monitor_overlay)

	# PC_2 Desktop Background Screen Texture
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	screen_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE
	var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	if main_tex:
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_main_pc_3d(main_tex)
	else:
		var bg_fallback = ColorRect.new()
		bg_fallback.set_anchors_preset(Control.PRESET_FULL_RECT)
		bg_fallback.color = Color(0.08, 0.12, 0.2)
		root.add_child(bg_fallback)
	root.add_child(screen_tex_rect)

	# Top-Right Exit Monitor [ESC] Button
	var exit_btn = Button.new()
	exit_btn.name = "ExitMonitorButton"
	exit_btn.text = "Exit Monitor [ESC]"
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 15.0
	exit_btn.offset_right = -15.0
	exit_btn.offset_bottom = 45.0
	exit_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var exit_sb = StyleBoxFlat.new()
	exit_sb.bg_color = Color(0.8, 0.15, 0.15, 0.9)
	exit_sb.set_corner_radius_all(6)
	exit_btn.add_theme_stylebox_override("normal", exit_sb)
	exit_btn.pressed.connect(func():
		_close_coc4_5_monitor_overlay()
	)
	root.add_child(exit_btn)

	if _coc4_6_tasks_status[4]:
		exit_btn.visible = false

	# Task Progress Overlay HUD Reuse (ChecklistOverlayPanel)
	_toggle_task_checklist_overlay(root)

	# Start Menu Popup Panel
	var start_menu = PanelContainer.new()
	start_menu.name = "StartMenuPopup"
	start_menu.anchor_left = 0.0
	start_menu.anchor_top = 1.0
	start_menu.anchor_right = 0.0
	start_menu.anchor_bottom = 1.0
	start_menu.offset_left = 10.0
	start_menu.offset_top = -320.0
	start_menu.offset_right = 280.0
	start_menu.offset_bottom = -50.0
	start_menu.visible = false

	var sm_sb = StyleBoxFlat.new()
	sm_sb.bg_color = Color(0.12, 0.14, 0.18, 0.96)
	sm_sb.border_width_left = 1
	sm_sb.border_width_top = 1
	sm_sb.border_width_right = 1
	sm_sb.border_width_bottom = 1
	sm_sb.border_color = Color(0.25, 0.3, 0.4)
	sm_sb.set_corner_radius_all(8)
	start_menu.add_theme_stylebox_override("panel", sm_sb)
	root.add_child(start_menu)

	var sm_vbox = VBoxContainer.new()
	sm_vbox.add_theme_constant_override("separation", 6)
	start_menu.add_child(sm_vbox)

	var sm_head = Label.new()
	sm_head.text = "WaysOS Start Menu"
	sm_head.add_theme_font_size_override("font_size", 14)
	sm_head.add_theme_color_override("font_color", Color(0.3, 0.8, 1.0))
	sm_vbox.add_child(sm_head)

	var sm_sep = HSeparator.new()
	sm_vbox.add_child(sm_sep)

	# Start Menu Pinned Apps
	var sm_sysdm_btn = Button.new()
	sm_sysdm_btn.text = "💻 System Properties (sysdm.cpl)"
	sm_sysdm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_sysdm_btn.flat = true
	sm_sysdm_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_sysdm_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_sysdm_btn.pressed.connect(func():
		start_menu.visible = false
		_show_sysdm_cpl_window(root)
	)
	sm_vbox.add_child(sm_sysdm_btn)

	var sm_cmd_btn = Button.new()
	sm_cmd_btn.text = "💻 Command Prompt (cmd.exe)"
	sm_cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_cmd_btn.flat = true
	sm_cmd_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_cmd_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_cmd_btn.pressed.connect(func():
		start_menu.visible = false
		_show_sysdm_cpl_window(root)
	)
	sm_vbox.add_child(sm_cmd_btn)

	var sm_run_btn = Button.new()
	sm_run_btn.text = "▶ Run... (sysdm.cpl)"
	sm_run_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sm_run_btn.flat = true
	sm_run_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	sm_run_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sm_run_btn.pressed.connect(func():
		start_menu.visible = false
		_show_sysdm_cpl_window(root)
	)
	sm_vbox.add_child(sm_run_btn)

	# Clickable Bottom-Left Logo Button (with 250ms Input Debounce Guard)
	var start_logo_btn = Button.new()
	start_logo_btn.flat = true
	start_logo_btn.text = ""
	start_logo_btn.anchor_left = 0.0
	start_logo_btn.anchor_top = 1.0
	start_logo_btn.anchor_right = 0.0
	start_logo_btn.anchor_bottom = 1.0
	start_logo_btn.offset_left = 0.0
	start_logo_btn.offset_top = -65.0
	start_logo_btn.offset_right = 75.0
	start_logo_btn.offset_bottom = 0.0
	start_logo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var empty_sb = StyleBoxEmpty.new()
	start_logo_btn.add_theme_stylebox_override("normal", empty_sb)
	start_logo_btn.add_theme_stylebox_override("hover", empty_sb)
	start_logo_btn.add_theme_stylebox_override("pressed", empty_sb)
	start_logo_btn.add_theme_stylebox_override("focus", empty_sb)
	var last_start_toggle_time = [0]
	start_logo_btn.pressed.connect(func():
		var now = Time.get_ticks_msec()
		if now - last_start_toggle_time[0] < 250:
			return
		last_start_toggle_time[0] = now
		start_menu.visible = not start_menu.visible
	)
	root.add_child(start_logo_btn)

	# Dynamic In-Monitor Subtitle Instruction Panel (Bottom Center)
	var sub_inst_panel = PanelContainer.new()
	sub_inst_panel.name = "MonitorSubInstructionPanel"
	sub_inst_panel.anchor_left = 0.5
	sub_inst_panel.anchor_top = 1.0
	sub_inst_panel.anchor_right = 0.5
	sub_inst_panel.anchor_bottom = 1.0
	sub_inst_panel.offset_left = -320.0
	sub_inst_panel.offset_top = -45.0
	sub_inst_panel.offset_right = 320.0
	sub_inst_panel.offset_bottom = -10.0

	var sub_sb = StyleBoxFlat.new()
	sub_sb.bg_color = Color(0.1, 0.12, 0.16, 0.92)
	sub_sb.border_width_left = 1
	sub_sb.border_width_top = 1
	sub_sb.border_width_right = 1
	sub_sb.border_width_bottom = 1
	sub_sb.border_color = Color(0.3, 0.6, 0.9, 0.8)
	sub_sb.set_corner_radius_all(6)
	sub_inst_panel.add_theme_stylebox_override("panel", sub_sb)
	root.add_child(sub_inst_panel)

	var sub_inst_label = Label.new()
	sub_inst_label.name = "MonitorSubInstructionLabel"
	sub_inst_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub_inst_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	sub_inst_label.add_theme_font_size_override("font_size", 12)
	sub_inst_label.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
	sub_inst_panel.add_child(sub_inst_label)

	_update_coc4_6_monitor_sub_instruction(root)

	# Multi-Stage Screen Texture Boot Sequence with Animated Spinner & Welcome Login Gate for Task 2
	if not _coc4_6_tasks_status[1]:
		start_logo_btn.visible = false

		var boot_tex_rect = TextureRect.new()
		boot_tex_rect.name = "BootScreenTextureRect"
		boot_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		boot_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		boot_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE

		var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
		var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
		var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D

		if boot_tex: boot_tex_rect.texture = boot_tex
		root.add_child(boot_tex_rect)

		# Stage 1: Display BOOT SCREEN.png for 1.5s
		get_tree().create_timer(1.5).timeout.connect(func():
			if not is_instance_valid(boot_tex_rect): return

			# Stage 2: Display LOADING SCREEN.png with Animated Circular Loading Spinner (2.0s)
			if loading_tex: boot_tex_rect.texture = loading_tex
			var spinner = _create_boot_loading_spinner(boot_tex_rect)

			get_tree().create_timer(2.0).timeout.connect(func():
				if not is_instance_valid(boot_tex_rect): return
				if is_instance_valid(spinner): spinner.queue_free()

				# Stage 3: Display WELCOME SCREEN.png with Interactive Login Gate Card
				if welcome_tex: boot_tex_rect.texture = welcome_tex

				var transition_to_desktop = func():
					if is_instance_valid(boot_tex_rect):
						boot_tex_rect.queue_free()
					start_logo_btn.visible = true
					_coc4_6_tasks_status[1] = true
					_refresh_checklist_items_unified_active()
					_update_coc4_6_monitor_sub_instruction(root)

				_create_welcome_login_card(boot_tex_rect, transition_to_desktop)
			)
		)

func _update_coc4_6_monitor_sub_instruction(root: Control = null, custom_text: String = "") -> void:
	if not root and _monitor_overlay and is_instance_valid(_monitor_overlay):
		root = _monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root: return

	var sub_lbl = root.find_child("MonitorSubInstructionLabel", true, false) as Label
	if not sub_lbl: return

	if custom_text != "":
		sub_lbl.text = custom_text
		return

	if not _coc4_6_tasks_status[2]:
		sub_lbl.text = "Open Start Menu and launch 'System Properties (sysdm.cpl)'"
	elif not _coc4_6_tasks_status[3]:
		sub_lbl.text = "Select Baseline Restore Point and proceed with System Restore"
	elif not _coc4_6_tasks_status[4]:
		sub_lbl.text = "Review restoration confirmation and click [Close] to complete recovery."
	else:
		sub_lbl.text = ""

func _create_boot_loading_spinner(parent: Control) -> Control:
	var spin_container = VBoxContainer.new()
	spin_container.name = "AnimatedBootSpinner"
	spin_container.set_anchors_preset(Control.PRESET_CENTER)
	spin_container.anchor_left = 0.5
	spin_container.anchor_top = 0.55
	spin_container.anchor_right = 0.5
	spin_container.anchor_bottom = 0.55
	spin_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	spin_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	spin_container.alignment = BoxContainer.ALIGNMENT_CENTER
	spin_container.add_theme_constant_override("separation", 10)

	var spin_lbl = Label.new()
	spin_lbl.name = "SpinnerLabel"
	spin_lbl.text = "↻"
	spin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spin_lbl.add_theme_font_size_override("font_size", 42)
	spin_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	spin_lbl.pivot_offset = Vector2(21, 21)
	spin_container.add_child(spin_lbl)

	var tween = spin_container.create_tween().set_loops()
	tween.tween_property(spin_lbl, "rotation", TAU, 1.0).from(0.0)

	parent.add_child(spin_container)
	return spin_container

func _create_welcome_login_card(parent: Control, on_login_callback: Callable) -> void:
	var welcome_container = VBoxContainer.new()
	welcome_container.name = "PC2WelcomeContainer"
	welcome_container.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	welcome_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	welcome_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	welcome_container.custom_minimum_size = Vector2(400, 220)
	welcome_container.offset_top += 100
	welcome_container.offset_bottom += 100
	parent.add_child(welcome_container)

	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.1, 0.75)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	panel.add_theme_stylebox_override("panel", style)
	welcome_container.add_child(panel)

	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 12)
	panel.add_child(inner_vbox)

	var title = Label.new()
	title.name = "WelcomeTitle"
	title.text = "Welcome"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	inner_vbox.add_child(title)

	var pc_name_lbl = Label.new()
	pc_name_lbl.name = "PCMainLabel"
	pc_name_lbl.text = "PC_Main"
	pc_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	pc_name_lbl.add_theme_font_size_override("font_size", 18)
	pc_name_lbl.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	inner_vbox.add_child(pc_name_lbl)

	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	inner_vbox.add_child(btn_hbox)

	var enter_button = Button.new()
	enter_button.text = "Enter ▶"
	enter_button.custom_minimum_size = Vector2(160, 42)
	enter_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter_button.add_theme_font_size_override("font_size", 15)
	enter_button.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))

	var btn_sb = StyleBoxFlat.new()
	btn_sb.bg_color = Color(0.18, 0.52, 0.92, 0.95)
	btn_sb.set_corner_radius_all(8)
	enter_button.add_theme_stylebox_override("normal", btn_sb)

	var btn_hover_sb = StyleBoxFlat.new()
	btn_hover_sb.bg_color = Color(0.25, 0.65, 1.0, 1.0)
	btn_hover_sb.set_corner_radius_all(8)
	enter_button.add_theme_stylebox_override("hover", btn_hover_sb)

	var btn_pressed_sb = StyleBoxFlat.new()
	btn_pressed_sb.bg_color = Color(0.12, 0.4, 0.75, 1.0)
	btn_pressed_sb.set_corner_radius_all(8)
	enter_button.add_theme_stylebox_override("pressed", btn_pressed_sb)

	btn_hbox.add_child(enter_button)

	var logged_in = [false]
	var do_login = func():
		if logged_in[0]: return
		logged_in[0] = true
		on_login_callback.call()

	enter_button.pressed.connect(do_login)

	parent.gui_input.connect(func(event: InputEvent):
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
				do_login.call()
	)

func _show_sysdm_cpl_window(root: Control) -> void:
	if not root: return
	_coc4_6_tasks_status[2] = true
	_refresh_checklist_items_unified_active()
	_update_coc4_6_monitor_sub_instruction(root)
	var existing = root.get_node_or_null("SysdmWindow")
	if existing: existing.queue_free()

	var win = PanelContainer.new()
	win.name = "SysdmWindow"
	win.custom_minimum_size = Vector2(520, 420)
	win.anchor_left = 0.5
	win.anchor_top = 0.5
	win.anchor_right = 0.5
	win.anchor_bottom = 0.5
	win.offset_left = -260.0
	win.offset_top = -210.0
	win.offset_right = 260.0
	win.offset_bottom = 210.0

	var win_sb = StyleBoxFlat.new()
	win_sb.bg_color = Color(0.14, 0.16, 0.20, 0.98)
	win_sb.border_width_left = 2
	win_sb.border_width_top = 2
	win_sb.border_width_right = 2
	win_sb.border_width_bottom = 2
	win_sb.border_color = Color(0.25, 0.45, 0.75)
	win_sb.set_corner_radius_all(8)
	win.add_theme_stylebox_override("panel", win_sb)
	root.add_child(win)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	win.add_child(vbox)

	# Title Bar
	var title_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = "System Properties (sysdm.cpl)"
	title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_lbl.add_theme_font_size_override("font_size", 14)
	title_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 1.0))
	title_hbox.add_child(title_lbl)

	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(func(): win.queue_free())
	title_hbox.add_child(close_btn)
	vbox.add_child(title_hbox)

	vbox.add_child(HSeparator.new())

	# Multi-Tab Bar Header
	var tab_hbox = HBoxContainer.new()
	tab_hbox.add_theme_constant_override("separation", 4)
	var tabs = ["Computer Name", "Hardware", "Advanced", "System Protection", "Remote"]
	for t_name in tabs:
		var t_btn = Button.new()
		t_btn.text = t_name
		t_btn.flat = (t_name != "System Protection")
		if t_name == "System Protection":
			t_btn.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
		else:
			t_btn.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
		tab_hbox.add_child(t_btn)
	vbox.add_child(tab_hbox)

	# Content Body Container for System Protection Tab
	var body_panel = PanelContainer.new()
	body_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var body_sb = StyleBoxFlat.new()
	body_sb.bg_color = Color(0.1, 0.12, 0.15, 0.9)
	body_sb.set_corner_radius_all(6)
	body_sb.set_content_margin_all(12)
	body_panel.add_theme_stylebox_override("panel", body_sb)
	vbox.add_child(body_panel)

	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 12)
	body_panel.add_child(body_vbox)

	var desc_lbl = Label.new()
	desc_lbl.text = "System Protection creates restore points to undo unwanted system changes."
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_font_size_override("font_size", 12)
	desc_lbl.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	body_vbox.add_child(desc_lbl)

	# Drives Protection Table
	var table_panel = PanelContainer.new()
	var tbl_sb = StyleBoxFlat.new()
	tbl_sb.bg_color = Color(0.06, 0.08, 0.11, 0.95)
	tbl_sb.border_width_left = 1
	tbl_sb.border_width_top = 1
	tbl_sb.border_width_right = 1
	tbl_sb.border_width_bottom = 1
	tbl_sb.border_color = Color(0.2, 0.25, 0.35)
	tbl_sb.set_corner_radius_all(4)
	table_panel.add_theme_stylebox_override("panel", tbl_sb)
	body_vbox.add_child(table_panel)

	var tbl_vbox = VBoxContainer.new()
	tbl_vbox.add_theme_constant_override("separation", 6)
	table_panel.add_child(tbl_vbox)

	var tbl_hdr = HBoxContainer.new()
	var h1 = Label.new()
	h1.text = " Protection Settings | Available Drives"
	h1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h1.add_theme_font_size_override("font_size", 11)
	h1.add_theme_color_override("font_color", Color(0.5, 0.7, 0.9))
	tbl_hdr.add_child(h1)

	var h2 = Label.new()
	h2.text = "Protection "
	h2.add_theme_font_size_override("font_size", 11)
	h2.add_theme_color_override("font_color", Color(0.5, 0.7, 0.9))
	tbl_hdr.add_child(h2)
	tbl_vbox.add_child(tbl_hdr)

	tbl_vbox.add_child(HSeparator.new())

	var row_hbox = HBoxContainer.new()
	var r1 = Label.new()
	r1.text = " 💾 Local Disk (C:) (System)"
	r1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	r1.add_theme_font_size_override("font_size", 12)
	r1.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	row_hbox.add_child(r1)

	var r2 = Label.new()
	r2.text = "On "
	r2.add_theme_font_size_override("font_size", 12)
	r2.add_theme_color_override("font_color", Color(0.3, 0.9, 0.4))
	row_hbox.add_child(r2)
	tbl_vbox.add_child(row_hbox)

	# Action Box with System Restore... button
	var action_vbox = VBoxContainer.new()
	action_vbox.add_theme_constant_override("separation", 6)

	var restore_lbl = Label.new()
	restore_lbl.text = "You can undo system changes by reverting your computer to a previous restore point."
	restore_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	restore_lbl.add_theme_font_size_override("font_size", 11)
	restore_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
	action_vbox.add_child(restore_lbl)

	var sys_restore_btn = Button.new()
	sys_restore_btn.text = "🛡 System Restore..."
	sys_restore_btn.custom_minimum_size = Vector2(180, 36)
	sys_restore_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var sr_sb = StyleBoxFlat.new()
	sr_sb.bg_color = Color(0.15, 0.45, 0.85, 0.95)
	sr_sb.set_corner_radius_all(6)
	sys_restore_btn.add_theme_stylebox_override("normal", sr_sb)
	sys_restore_btn.pressed.connect(func():
		_coc4_6_tasks_status[2] = true
		_refresh_checklist_items_unified_active()
		win.queue_free()
		_show_system_restore_wizard(root)
	)
	action_vbox.add_child(sys_restore_btn)
	body_vbox.add_child(action_vbox)

func _show_system_restore_wizard(root: Control) -> void:
	if not root: return
	var existing = root.get_node_or_null("SystemRestoreWizard")
	if existing: existing.queue_free()

	var wiz = PanelContainer.new()
	wiz.name = "SystemRestoreWizard"
	wiz.custom_minimum_size = Vector2(580, 440)
	wiz.anchor_left = 0.5
	wiz.anchor_top = 0.5
	wiz.anchor_right = 0.5
	wiz.anchor_bottom = 0.5
	wiz.offset_left = -290.0
	wiz.offset_top = -220.0
	wiz.offset_right = 290.0
	wiz.offset_bottom = 220.0

	var wiz_sb = StyleBoxFlat.new()
	wiz_sb.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	wiz_sb.border_width_left = 2
	wiz_sb.border_width_top = 2
	wiz_sb.border_width_right = 2
	wiz_sb.border_width_bottom = 2
	wiz_sb.border_color = Color(0.2, 0.5, 0.9)
	wiz_sb.set_corner_radius_all(8)
	wiz.add_theme_stylebox_override("panel", wiz_sb)
	root.add_child(wiz)

	var current_step = [1]
	_render_system_restore_wizard_step(wiz, root, current_step)

func _render_system_restore_wizard_step(wiz: PanelContainer, root: Control, step_ref: Array) -> void:
	for child in wiz.get_children():
		child.queue_free()

	var step = step_ref[0]
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("margin_left", 16)
	wiz.add_child(vbox)

	# Header Title Bar
	var hdr = HBoxContainer.new()
	var title = Label.new()
	title.text = "System Restore Wizard — Step %d of 3" % step if step <= 3 else "System Restore Progress"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	hdr.add_child(title)

	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(28, 28)
	close_btn.pressed.connect(func(): wiz.queue_free())
	hdr.add_child(close_btn)
	vbox.add_child(hdr)

	vbox.add_child(HSeparator.new())

	if step == 1:
		# Step 1: Welcome Screen
		var sub_lbl = Label.new()
		sub_lbl.text = "Restore system files and settings to a previous state."
		sub_lbl.add_theme_font_size_override("font_size", 13)
		sub_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		vbox.add_child(sub_lbl)

		var info_lbl = Label.new()
		info_lbl.text = "System Restore can help fix problems that might cause your computer to run slowly or stop responding.\n\nSystem Restore does not affect any of your documents, pictures, or other personal data. Recently installed programs and drivers might be uninstalled."
		info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		info_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		info_lbl.add_theme_font_size_override("font_size", 12)
		info_lbl.add_theme_color_override("font_color", Color(0.75, 0.8, 0.88))
		vbox.add_child(info_lbl)

		var btn_hbox = HBoxContainer.new()
		btn_hbox.alignment = BoxContainer.ALIGNMENT_END
		btn_hbox.add_theme_constant_override("separation", 10)

		var cancel_btn = Button.new()
		cancel_btn.text = "Cancel"
		cancel_btn.pressed.connect(func(): wiz.queue_free())
		btn_hbox.add_child(cancel_btn)

		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.disabled = true
		btn_hbox.add_child(back_btn)

		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(90, 32)
		var nb_sb = StyleBoxFlat.new()
		nb_sb.bg_color = Color(0.15, 0.45, 0.85, 0.95)
		nb_sb.set_corner_radius_all(4)
		next_btn.add_theme_stylebox_override("normal", nb_sb)
		next_btn.pressed.connect(func():
			step_ref[0] = 2
			_render_system_restore_wizard_step(wiz, root, step_ref)
		)
		btn_hbox.add_child(next_btn)
		vbox.add_child(btn_hbox)

	elif step == 2:
		# Step 2: Select Restore Point (Always reset selection state on entry)
		_coc4_6_restore_point_selected = false

		var sub_lbl = Label.new()
		sub_lbl.text = "Restore your computer to the state it was in before the selected event"
		sub_lbl.add_theme_font_size_override("font_size", 12)
		sub_lbl.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
		vbox.add_child(sub_lbl)

		var tbl_panel = PanelContainer.new()
		tbl_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var tbl_sb = StyleBoxFlat.new()
		tbl_sb.bg_color = Color(0.08, 0.1, 0.13, 0.95)
		tbl_sb.border_width_left = 1
		tbl_sb.border_width_top = 1
		tbl_sb.border_width_right = 1
		tbl_sb.border_width_bottom = 1
		tbl_sb.border_color = Color(0.2, 0.25, 0.35)
		tbl_sb.set_corner_radius_all(4)
		tbl_panel.add_theme_stylebox_override("panel", tbl_sb)
		vbox.add_child(tbl_panel)

		var tbl_vbox = VBoxContainer.new()
		tbl_vbox.add_theme_constant_override("separation", 4)
		tbl_panel.add_child(tbl_vbox)

		var th = HBoxContainer.new()
		var th1 = Label.new()
		th1.text = " Date and Time"
		th1.custom_minimum_size = Vector2(160, 0)
		th1.add_theme_font_size_override("font_size", 11)
		th1.add_theme_color_override("font_color", Color(0.4, 0.7, 0.95))
		th.add_child(th1)

		var th2 = Label.new()
		th2.text = "Description"
		th2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		th2.add_theme_font_size_override("font_size", 11)
		th2.add_theme_color_override("font_color", Color(0.4, 0.7, 0.95))
		th.add_child(th2)

		var th3 = Label.new()
		th3.text = "Type "
		th3.custom_minimum_size = Vector2(70, 0)
		th3.add_theme_font_size_override("font_size", 11)
		th3.add_theme_color_override("font_color", Color(0.4, 0.7, 0.95))
		th.add_child(th3)
		tbl_vbox.add_child(th)

		tbl_vbox.add_child(HSeparator.new())

		var row_btn = Button.new()
		row_btn.custom_minimum_size = Vector2(0, 32)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.flat = true
		row_btn.text = " 2026-08-20 09:30:00   |   System_Restore_Point_Baseline   |   System"
		row_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))

		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(90, 32)
		next_btn.disabled = true

		var nb_dis_sb = StyleBoxFlat.new()
		nb_dis_sb.bg_color = Color(0.18, 0.22, 0.30, 0.7)
		nb_dis_sb.set_corner_radius_all(4)
		next_btn.add_theme_stylebox_override("disabled", nb_dis_sb)
		next_btn.add_theme_color_override("font_disabled_color", Color(0.45, 0.5, 0.6))

		var apply_row_selected_style = func():
			var sel_sb = StyleBoxFlat.new()
			sel_sb.bg_color = Color("0078d7")
			sel_sb.border_width_left = 3
			sel_sb.border_color = Color("#ffffff")
			sel_sb.set_corner_radius_all(4)
			row_btn.add_theme_stylebox_override("normal", sel_sb)
			row_btn.add_theme_stylebox_override("hover", sel_sb)
			row_btn.add_theme_color_override("font_color", Color("#ffffff"))

		row_btn.pressed.connect(func():
			_coc4_6_restore_point_selected = true
			next_btn.disabled = false
			apply_row_selected_style.call()
		)

		tbl_vbox.add_child(row_btn)

		var btn_hbox = HBoxContainer.new()
		btn_hbox.alignment = BoxContainer.ALIGNMENT_END
		btn_hbox.add_theme_constant_override("separation", 10)

		var cancel_btn = Button.new()
		cancel_btn.text = "Cancel"
		cancel_btn.pressed.connect(func(): wiz.queue_free())
		btn_hbox.add_child(cancel_btn)

		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.pressed.connect(func():
			step_ref[0] = 1
			_render_system_restore_wizard_step(wiz, root, step_ref)
		)
		btn_hbox.add_child(back_btn)

		var nb_sb = StyleBoxFlat.new()
		nb_sb.bg_color = Color(0.15, 0.45, 0.85, 0.95)
		nb_sb.set_corner_radius_all(4)
		next_btn.add_theme_stylebox_override("normal", nb_sb)
		next_btn.pressed.connect(func():
			if not _coc4_6_restore_point_selected:
				return
			step_ref[0] = 3
			_render_system_restore_wizard_step(wiz, root, step_ref)
		)
		btn_hbox.add_child(next_btn)
		vbox.add_child(btn_hbox)

	elif step == 3:
		# Step 3: Confirm Restore Point
		var sub_lbl = Label.new()
		sub_lbl.text = "Confirm your restore point"
		sub_lbl.add_theme_font_size_override("font_size", 13)
		sub_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		vbox.add_child(sub_lbl)

		var sum_panel = PanelContainer.new()
		sum_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var sum_sb = StyleBoxFlat.new()
		sum_sb.bg_color = Color(0.08, 0.1, 0.13, 0.95)
		sum_sb.border_width_left = 1
		sum_sb.border_width_top = 1
		sum_sb.border_width_right = 1
		sum_sb.border_width_bottom = 1
		sum_sb.border_color = Color(0.2, 0.25, 0.35)
		sum_sb.set_corner_radius_all(4)
		sum_sb.set_content_margin_all(12)
		sum_panel.add_theme_stylebox_override("panel", sum_sb)
		vbox.add_child(sum_panel)

		var sum_vbox = VBoxContainer.new()
		sum_vbox.add_theme_constant_override("separation", 8)
		sum_panel.add_child(sum_vbox)

		var t1 = Label.new()
		t1.text = "Date and Time:  2026-08-20 09:30:00"
		t1.add_theme_color_override("font_color", Color(0.3, 0.9, 1.0))
		sum_vbox.add_child(t1)

		var t2 = Label.new()
		t2.text = "Description:    System_Restore_Point_Baseline"
		t2.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		sum_vbox.add_child(t2)

		var t3 = Label.new()
		t3.text = "Drives:         Local Disk (C:) (System)"
		t3.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
		sum_vbox.add_child(t3)

		var btn_hbox = HBoxContainer.new()
		btn_hbox.alignment = BoxContainer.ALIGNMENT_END
		btn_hbox.add_theme_constant_override("separation", 10)

		var cancel_btn = Button.new()
		cancel_btn.text = "Cancel"
		cancel_btn.pressed.connect(func(): wiz.queue_free())
		btn_hbox.add_child(cancel_btn)

		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.pressed.connect(func():
			step_ref[0] = 2
			_render_system_restore_wizard_step(wiz, root, step_ref)
		)
		btn_hbox.add_child(back_btn)

		var finish_btn = Button.new()
		finish_btn.text = "Finish"
		finish_btn.custom_minimum_size = Vector2(90, 32)
		var fb_sb = StyleBoxFlat.new()
		fb_sb.bg_color = Color(0.15, 0.65, 0.35, 0.95)
		fb_sb.set_corner_radius_all(4)
		finish_btn.add_theme_stylebox_override("normal", fb_sb)

		finish_btn.pressed.connect(func():
			var warn_modal = PanelContainer.new()
			warn_modal.name = "RestoreWarningModal"
			warn_modal.custom_minimum_size = Vector2(440, 200)
			warn_modal.anchor_left = 0.5
			warn_modal.anchor_top = 0.5
			warn_modal.anchor_right = 0.5
			warn_modal.anchor_bottom = 0.5
			warn_modal.offset_left = -220.0
			warn_modal.offset_top = -100.0
			warn_modal.offset_right = 220.0
			warn_modal.offset_bottom = 100.0

			var wm_sb = StyleBoxFlat.new()
			wm_sb.bg_color = Color(0.16, 0.18, 0.22, 0.98)
			wm_sb.border_width_left = 2
			wm_sb.border_width_top = 2
			wm_sb.border_width_right = 2
			wm_sb.border_width_bottom = 2
			wm_sb.border_color = Color(0.9, 0.6, 0.1)
			wm_sb.set_corner_radius_all(8)
			warn_modal.add_theme_stylebox_override("panel", wm_sb)
			root.add_child(warn_modal)

			var w_vbox = VBoxContainer.new()
			w_vbox.add_theme_constant_override("separation", 12)
			w_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			w_vbox.add_theme_constant_override("margin_left", 14)
			warn_modal.add_child(w_vbox)

			var w_title = Label.new()
			w_title.text = "⚠️ System Restore Confirmation"
			w_title.add_theme_font_size_override("font_size", 14)
			w_title.add_theme_color_override("font_color", Color(1.0, 0.7, 0.2))
			w_vbox.add_child(w_title)

			w_vbox.add_child(HSeparator.new())

			var w_msg = Label.new()
			w_msg.text = "Once started, System Restore cannot be interrupted. Do you want to continue?"
			w_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			w_msg.size_flags_vertical = Control.SIZE_EXPAND_FILL
			w_msg.add_theme_font_size_override("font_size", 12)
			w_msg.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
			w_vbox.add_child(w_msg)

			var w_btn_hbox = HBoxContainer.new()
			w_btn_hbox.alignment = BoxContainer.ALIGNMENT_END
			w_btn_hbox.add_theme_constant_override("separation", 10)

			var no_btn = Button.new()
			no_btn.text = "No"
			no_btn.custom_minimum_size = Vector2(70, 30)
			no_btn.pressed.connect(func(): warn_modal.queue_free())
			w_btn_hbox.add_child(no_btn)

			var yes_btn = Button.new()
			yes_btn.text = "Yes"
			yes_btn.custom_minimum_size = Vector2(70, 30)
			var yb_sb = StyleBoxFlat.new()
			yb_sb.bg_color = Color(0.15, 0.6, 0.3, 0.95)
			yb_sb.set_corner_radius_all(4)
			yes_btn.add_theme_stylebox_override("normal", yb_sb)

			yes_btn.pressed.connect(func():
				warn_modal.queue_free()
				step_ref[0] = 4
				_render_system_restore_wizard_step(wiz, root, step_ref)
			)
			w_btn_hbox.add_child(yes_btn)
			w_vbox.add_child(w_btn_hbox)
		)
		btn_hbox.add_child(finish_btn)
		vbox.add_child(btn_hbox)

	elif step == 4:
		# Step 4: Real-Time Recovery Progress (4 seconds total duration)
		_update_coc4_6_monitor_sub_instruction(root, "Restoring system files and registry configuration... Please wait.")

		var status_lbl = Label.new()
		status_lbl.text = "Preparing to restore your system..."
		status_lbl.add_theme_font_size_override("font_size", 13)
		status_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
		vbox.add_child(status_lbl)

		var pbar = ProgressBar.new()
		pbar.min_value = 0.0
		pbar.max_value = 100.0
		pbar.value = 0.0
		pbar.custom_minimum_size = Vector2(0, 24)
		vbox.add_child(pbar)

		var log_lbl = Label.new()
		log_lbl.text = "Please wait while your Windows files and settings are being restored..."
		log_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		log_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
		log_lbl.add_theme_font_size_override("font_size", 11)
		log_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.8))
		vbox.add_child(log_lbl)

		var elapsed = [0.0]
		var timer_node = Timer.new()
		timer_node.wait_time = 0.1
		timer_node.autostart = true
		wiz.add_child(timer_node)

		timer_node.timeout.connect(func():
			elapsed[0] += 0.1
			var progress_pct = (elapsed[0] / 4.0) * 100.0
			pbar.value = progress_pct

			if elapsed[0] < 1.3:
				status_lbl.text = "Preparing to restore your system..."
			elif elapsed[0] < 2.7:
				status_lbl.text = "Restoring the registry..."
			elif elapsed[0] < 4.0:
				status_lbl.text = "Removing temporary recovery files..."

			if elapsed[0] >= 4.0:
				timer_node.stop()
				timer_node.queue_free()
				_coc4_6_tasks_status[3] = true
				_refresh_checklist_items_unified_active()
				wiz.queue_free()
				_show_coc4_6_reboot_simulation(root)
		)

func _show_coc4_6_reboot_simulation(root: Control) -> void:
	if not root: return
	_update_coc4_6_monitor_sub_instruction(root, "Restarting WaysOS...")

	# Stage 1: Display Black Screen with "Restarting..." (1.5s)
	var reboot_overlay = ColorRect.new()
	reboot_overlay.name = "RebootSimulationOverlay"
	reboot_overlay.color = Color(0.0, 0.0, 0.0, 1.0)
	reboot_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(reboot_overlay)

	var r_vbox = VBoxContainer.new()
	r_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	r_vbox.add_theme_constant_override("separation", 16)
	reboot_overlay.add_child(r_vbox)

	var spin_lbl = Label.new()
	spin_lbl.text = "↻"
	spin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spin_lbl.add_theme_font_size_override("font_size", 38)
	spin_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	r_vbox.add_child(spin_lbl)

	var restart_lbl = Label.new()
	restart_lbl.text = "Restarting..."
	restart_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	restart_lbl.add_theme_font_size_override("font_size", 18)
	restart_lbl.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	r_vbox.add_child(restart_lbl)

	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D

	get_tree().create_timer(1.5).timeout.connect(func():
		if not is_instance_valid(reboot_overlay): return

		r_vbox.visible = false
		var reboot_tex_rect = TextureRect.new()
		reboot_tex_rect.name = "RebootTexRect"
		reboot_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		reboot_tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		reboot_tex_rect.stretch_mode = TextureRect.STRETCH_SCALE

		# Stage 2: Display BOOT SCREEN.png (1.5s)
		if boot_tex: reboot_tex_rect.texture = boot_tex
		reboot_overlay.add_child(reboot_tex_rect)

		get_tree().create_timer(1.5).timeout.connect(func():
			if not is_instance_valid(reboot_overlay): return

			# Stage 3: Display LOADING SCREEN.png with Animated Circular Loading Spinner (2.0s)
			if loading_tex: reboot_tex_rect.texture = loading_tex
			var spinner = _create_boot_loading_spinner(reboot_tex_rect)

			get_tree().create_timer(2.0).timeout.connect(func():
				if not is_instance_valid(reboot_overlay): return
				if is_instance_valid(spinner): spinner.queue_free()

				# Stage 4: Display WELCOME SCREEN.png with Interactive Login Gate Card -> Load clean Desktop and Dialog
				if welcome_tex: reboot_tex_rect.texture = welcome_tex

				var finish_reboot = func():
					if is_instance_valid(reboot_overlay):
						reboot_overlay.queue_free()
					_show_coc4_6_completion_dialog(root)

				_create_welcome_login_card(reboot_tex_rect, finish_reboot)
			)
		)
	)

func _show_coc4_6_completion_dialog(root: Control) -> void:
	if not root: return
	_update_coc4_6_monitor_sub_instruction(root, "Review restoration confirmation and click [Close] to complete recovery.")

	var comp_dialog = PanelContainer.new()
	comp_dialog.name = "SystemRestoreCompletionDialog"
	comp_dialog.custom_minimum_size = Vector2(480, 220)
	comp_dialog.anchor_left = 0.5
	comp_dialog.anchor_top = 0.5
	comp_dialog.anchor_right = 0.5
	comp_dialog.anchor_bottom = 0.5
	comp_dialog.offset_left = -240.0
	comp_dialog.offset_top = -110.0
	comp_dialog.offset_right = 240.0
	comp_dialog.offset_bottom = 110.0

	var cd_sb = StyleBoxFlat.new()
	cd_sb.bg_color = Color(0.14, 0.16, 0.20, 0.98)
	cd_sb.border_width_left = 2
	cd_sb.border_width_top = 2
	cd_sb.border_width_right = 2
	cd_sb.border_width_bottom = 2
	cd_sb.border_color = Color(0.2, 0.55, 0.9)
	cd_sb.set_corner_radius_all(8)
	comp_dialog.add_theme_stylebox_override("panel", cd_sb)
	root.add_child(comp_dialog)

	var c_vbox = VBoxContainer.new()
	c_vbox.add_theme_constant_override("separation", 12)
	c_vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c_vbox.add_theme_constant_override("margin_left", 16)
	comp_dialog.add_child(c_vbox)

	var c_title = Label.new()
	c_title.text = "ℹ System Restore"
	c_title.add_theme_font_size_override("font_size", 14)
	c_title.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	c_vbox.add_child(c_title)

	c_vbox.add_child(HSeparator.new())

	var c_msg = Label.new()
	c_msg.text = "System Restore completed successfully. The system has been restored to 2026-08-20 09:30:00. Your documents have not been affected."
	c_msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c_msg.size_flags_vertical = Control.SIZE_EXPAND_FILL
	c_msg.add_theme_font_size_override("font_size", 12)
	c_msg.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	c_vbox.add_child(c_msg)

	var c_btn_hbox = HBoxContainer.new()
	c_btn_hbox.alignment = BoxContainer.ALIGNMENT_END

	var close_btn = Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(90, 32)
	close_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cb_sb = StyleBoxFlat.new()
	cb_sb.bg_color = Color(0.15, 0.45, 0.85, 0.95)
	cb_sb.set_corner_radius_all(4)
	close_btn.add_theme_stylebox_override("normal", cb_sb)

	close_btn.pressed.connect(func():
		comp_dialog.queue_free()
		_coc4_6_tasks_status[4] = true
		_refresh_checklist_items_unified_active()

		var exit_btn = root.get_node_or_null("ExitMonitorButton")
		if exit_btn: exit_btn.visible = false

		_show_coc4_6_quest_complete_modal(root)
	)
	c_btn_hbox.add_child(close_btn)
	c_vbox.add_child(c_btn_hbox)

func _show_coc4_6_quest_complete_modal(root: Control = null) -> void:
	Global.update_quest_progress(46, 100.0)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label: status_label.text = ""

	if root:
		var exit_btn = root.get_node_or_null("ExitMonitorButton")
		if exit_btn: exit_btn.visible = false
	elif _monitor_overlay and is_instance_valid(_monitor_overlay):
		var mon_root = _monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if mon_root:
			var exit_btn = mon_root.get_node_or_null("ExitMonitorButton")
			if exit_btn: exit_btn.visible = false

	var modal = PanelContainer.new()
	modal.name = "COC4_6_QuestCompleteModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -220.0
	modal.offset_top = -140.0
	modal.offset_right = 220.0
	modal.offset_bottom = 140.0

	var modal_style = StyleBoxFlat.new()
	modal_style.bg_color = Color(0.08, 0.12, 0.18, 0.98)
	modal_style.border_width_left = 2
	modal_style.border_width_top = 2
	modal_style.border_width_right = 2
	modal_style.border_width_bottom = 2
	modal_style.border_color = Color(0.0, 1.0, 0.4, 0.9)
	modal_style.corner_radius_top_left = 12
	modal_style.corner_radius_top_right = 12
	modal_style.corner_radius_bottom_left = 12
	modal_style.corner_radius_bottom_right = 12
	modal.add_theme_stylebox_override("panel", modal_style)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vbox.add_theme_constant_override("margin_left", 20)
	vbox.add_theme_constant_override("margin_top", 16)
	vbox.add_theme_constant_override("margin_right", 20)
	vbox.add_theme_constant_override("margin_bottom", 16)
	modal.add_child(vbox)

	var title_label = Label.new()
	title_label.text = "🏆 QUEST COMPLETED! 🏆"
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Color(0.0, 1.0, 0.4))
	vbox.add_child(title_label)

	var desc_label = Label.new()
	desc_label.text = "COC 4.6 — System Recovery & Disaster Restore\n\nAll tasks completed successfully:\n• USB Recovery Media Inserted\n• Main PC Powered ON & OS Desktop Accessed\n• System Protection (sysdm.cpl) Opened\n• System Restore Wizard Executed to Baseline\n• Disaster Recovery & Reboot Verified"
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 11)
	desc_label.add_theme_color_override("font_color", Color(0.85, 0.9, 0.95))
	vbox.add_child(desc_label)

	var score_label = Label.new()
	score_label.text = "100% Score"
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.add_theme_font_size_override("font_size", 16)
	score_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	vbox.add_child(score_label)

	var return_btn = Button.new()
	return_btn.text = "Return to Main Menu"
	return_btn.custom_minimum_size = Vector2(160, 36)
	return_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	return_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var r_style = StyleBoxFlat.new()
	r_style.bg_color = Color(0.12, 0.45, 0.25, 0.95)
	r_style.corner_radius_top_left = 6
	r_style.corner_radius_top_right = 6
	r_style.corner_radius_bottom_left = 6
	r_style.corner_radius_bottom_right = 6
	return_btn.add_theme_stylebox_override("normal", r_style)

	return_btn.pressed.connect(func():
		modal.queue_free()
		_close_coc4_5_monitor_overlay()
		Global.reset_mode_states()
		get_tree().change_scene_to_file("res://scenes/panoselectmodes.tscn")
	)
	vbox.add_child(return_btn)

	if root:
		root.add_child(modal)
		root.move_child(modal, root.get_child_count() - 1)
	elif _monitor_overlay and is_instance_valid(_monitor_overlay):
		var mon_root = _monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if mon_root:
			mon_root.add_child(modal)
			mon_root.move_child(modal, mon_root.get_child_count() - 1)
