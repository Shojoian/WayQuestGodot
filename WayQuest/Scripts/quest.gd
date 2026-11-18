# Scripts/quest.gd (Refined & Reloaded)
extends "res://Scripts/pc_assembly.gd"

enum Quest1State {
	INTRO_FAULTY_RAM,       # John explains the faulty RAM
	INTRO_TRY_POWER,        # John says "Try powering on the PC."
	WAIT_POWER_ON_1,        # Player must power on the PC
	SIMULATING_FAULT,       # Power button turns green, 5s delay, shuts down, button turns red
	ASK_REPLACE_RAM,        # John says "Can you replace the RAM? It appears to be faulty."
	WAIT_RAM_REPLACEMENT,   # Player removes faulty RAM and installs working RAM
	ASK_TRY_POWER_AGAIN,    # John says "Can you try turning it on again?"
	WAIT_POWER_ON_2,        # Player powers on the PC again
	SUCCESS_WHITE_SCREEN,   # PC successfully turns on, monitor displays white screen
	SAY_THANK_YOU,          # John says "Thank you."
	COMPLETED               # Show "Good Job" popup
}

var q1_state: Quest1State = Quest1State.INTRO_FAULTY_RAM

var exchanged_ram_0: bool = false
var exchanged_ram_1: bool = false
var replaced_ram_0: bool = false
var replaced_ram_1: bool = false

# --- EXP & Quiz Integration ---
var quest_start_time: float = 0.0
var _completed_quest_id: int = 0
var _exp_http: HTTPRequest = null
var success_exp_label: Label = null
var success_time_label: Label = null

func _get_slot_node(slot_name: String) -> Node3D:
	var node = get_node_or_null(slot_name)
	if not node:
		if slot_name == "DEFECTIVE PARTS SLOT 2":
			node = get_node_or_null("DEFECTIVE PARTS SLOT2")
		elif slot_name == "DEFECTIVE PARTS SLOT2":
			node = get_node_or_null("DEFECTIVE PARTS SLOT 2")
	return node

func _friendly_part_name(pname: String) -> String:
	if pname.to_lower() == "ram_000":
		return "Ram 1"
	elif pname.to_lower() == "ram_001":
		return "Ram 2"
	return pname

var board_instance: Node3D = null
var inventory_instance: Node3D = null

var is_near_board: bool = false
var is_near_inventory_board: bool = false

var board_area: Area3D = null
var inventory_area: Area3D = null

# Quest Model Stand and proximity interaction variables
var quest_model_stand: Node3D = null
var quest_model_instance: Node3D = null
var waiting_to_approach_model: bool = false
var is_near_quest_model: bool = false

var is_near_slot_0: bool = false
var is_near_slot_1: bool = false
var slot_0_area: Area3D = null
var slot_1_area: Area3D = null

var _teacher_ui: CanvasLayer = null
var is_dialogue_active: bool = false:
	set(v):
		is_dialogue_active = v
		_trigger_dialogue_cooldown()

var dialogue_cooldown_active: bool = false

func _trigger_dialogue_cooldown() -> void:
	dialogue_cooldown_active = true
	get_tree().create_timer(1.0).timeout.connect(func():
		dialogue_cooldown_active = false
	)

var can_remove_ram: bool = false
var pointed_ram_name: String = ""

var quest_board_ui: CanvasLayer = null
var inventory_ui: CanvasLayer = null

var has_replaced_ram: bool = false
var has_exchanged_ram: bool = false
var ram_being_replaced: String = ""

var _quest_initial_player_transform: Transform3D
var _quest_initial_camera_transform: Transform3D

# Current speaker name shown in dialogue
var _speaker_name: String = "John"

# Helper: show teacher dialogue with a speaker name
func _show_dialogue(text: String, pose_path: String, speaker: String = "John") -> void:
	is_dialogue_active = true
	_speaker_name = speaker
	if _teacher_ui:
		if _teacher_ui.has_node("Control/DialogueBox/Margin/VBox/NameLabel"):
			_teacher_ui.get_node("Control/DialogueBox/Margin/VBox/NameLabel").text = speaker
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_teacher_ui.display_message(text, pose_path)

var ITEM_DETAILS = {
	"USB Bootable Drive": {
		"name": "USB Bootable Drive",
		"image": "res://assets/IMAGE IN INVENTORY/USB.png",
		"description": "A USB flash drive loaded with a bootable installation image of WayOS 1.0. Used for operating system recovery and fresh installations.",
		"causes": [
			"Operating System file corruption due to improper shutdown.",
			"Storage drive (SSD/HDD) sector failure affecting system files.",
			"Malware or virus infection compromising boot loader files.",
			"Interrupted system update leading to incomplete system binaries."
		]
	},
	"RAM_000": {
		"name": "Ram 1 - Faulty",
		"image": "res://assets/IMAGE IN INVENTORY/RAM.png",
		"description": "An 8GB DDR4 RAM stick removed from the motherboard's first slot (Slot 0). Diagnosed as faulty, preventing POST boot and system power-on sequence.",
		"causes": [
			"Electrostatic discharge (ESD) damage during handling.",
			"Overheating due to poor chassis airflow.",
			"Manufacturing defect or component degradation over time.",
			"Incorrect voltage configuration in BIOS."
		]
	},
	"RAM_001": {
		"name": "Ram 2 - Faulty",
		"image": "res://assets/IMAGE IN INVENTORY/RAM.png",
		"description": "An 8GB DDR4 RAM stick removed from the motherboard's second slot (Slot 1). Diagnosed as faulty, preventing POST boot and system power-on sequence.",
		"causes": [
			"Electrostatic discharge (ESD) damage during handling.",
			"Overheating due to poor chassis airflow.",
			"Manufacturing defect or component degradation over time.",
			"Incorrect voltage configuration in BIOS."
		]
	},
	"Motherboard": {
		"name": "Premium ATX Motherboard",
		"image": "res://assets/IMAGE IN INVENTORY/MOTHERBOARD.png",
		"description": "High-performance ATX motherboard providing critical interconnectivity between the CPU, RAM modules, graphics card, power supply, and storage drives.",
		"causes": [
			"Blown capacitors or electrostatic discharge (ESD) damage.",
			"Bent pins inside the CPU LGA socket.",
			"Corrupted UEFI/BIOS firmware.",
			"Damaged copper traces or chipset overheating."
		]
	},
	"PSU": {
		"name": "750W Modular Power Supply (PSU)",
		"image": "res://assets/IMAGE IN INVENTORY/PSU.png",
		"description": "High-efficiency modular power supply unit delivering clean, regulated DC voltage to the motherboard, processor, and peripheral components.",
		"causes": [
			"Degraded internal capacitors or fuse blown by a power surge.",
			"Cooling fan bearing seizure causing thermal overload.",
			"Internal short-circuit or loose modular cables.",
			"Overloaded rails beyond the maximum rated wattage."
		]
	},
	"SSD": {
		"name": "High-Speed 512GB M.2 NVMe SSD",
		"image": "res://assets/IMAGE IN INVENTORY/SSD.png",
		"description": "Ultra-fast solid-state drive utilized for high-speed boot times, operating system files, and daily software application loading.",
		"causes": [
			"NAND flash wear-out from exceeding write endurance limits.",
			"Controller chip failure due to extreme heat.",
			"Sudden power interruption leading to file system corruption.",
			"Outdated or corrupted storage controller firmware."
		]
	},
	"HDD": {
		"name": "1TB SATA III Mechanical Hard Drive (HDD)",
		"image": "res://assets/IMAGE IN INVENTORY/HDD.png",
		"description": "High-capacity mechanical hard drive with spinning platters. Used for large volume media files and data backups.",
		"causes": [
			"Mechanical head crash causing physical platter scratches.",
			"Spindle motor failure or internal platter seizure.",
			"Bad sectors resulting from physical shock, bumps, or vibration.",
			"SATA data or power cable connection failure."
		]
	},
	"CPU": {
		"name": "Intel Core i7 Processor (CPU)",
		"image": "res://assets/IMAGE IN INVENTORY/CPU.png",
		"description": "High-speed multi-core central processing unit. The computational brain of the entire computer workstation.",
		"causes": [
			"Overheating due to dried thermal paste or cooler failure.",
			"Bent pins or bad contact in the motherboard socket.",
			"Unstable overclocking settings or voltage spikes.",
			"Silicon degradation over years of heavy computing."
		]
	},
	"CPUCooler": {
		"name": "High-Performance Air CPU Cooler",
		"image": "res://assets/IMAGE IN INVENTORY/CPU COOLER.png",
		"description": "A heavy duty heat sink and fan assembly designed to rapidly conduct and dissipate heat away from the processor.",
		"causes": [
			"Cooling fan bearing wear or complete motor failure.",
			"Incorrect mounting bracket pressure or loose screws.",
			"Dried out or insufficient thermal paste interface.",
			"Excessive dust buildup blocking critical heatsink fin airflow."
		]
	}
}

func _ready() -> void:
	# 1. Clear any active states for a fresh simulation run on load
	Global.is_simulator_mode = true
	Global.is_tutorial_mode = false
	
	if Global.active_simulator_quest > 0:
		# Don't reset states when returning from the monitor for an active quest
		pass
	else:
		Global.is_pc_power_on = false
		Global.usb_quest_state = 0
		Global.is_os_installed = false
		Global.bios_boot_device = "SSD 128GB"
		Global.active_simulator_quest = 0
		var sm = get_state_manager()
		if sm:
			sm.installed_parts.clear()
			sm.inventory.clear()
			
	# 2. Call parent _ready to build collisions, room, etc.
	super()
	var hud_ui = get_node_or_null("UI") as CanvasLayer
	if hud_ui:
		hud_ui.layer = 110
		print("[Quest] Set HUD UI CanvasLayer layer to 110")
	_quest_initial_player_transform = player_body.global_transform
	_quest_initial_camera_transform = player_camera.transform
	_clear_defective_ram_slot()
	_setup_slot_detection_areas()
	
	# 3. Instantiate the Teacher UI overlay
	var ui_scene = load("res://scenes/tutorial_teacher_ui.tscn")
	if ui_scene:
		_teacher_ui = ui_scene.instantiate()
		add_child(_teacher_ui)
		_teacher_ui.dialogue_advanced.connect(_on_dialogue_advanced)
		print("[Quest] Teacher UI overlay initialized.")
	else:
		printerr("[Quest] Failed to load teacher UI scene!")
		
	# Setup EXP HTTP Request Node
	_exp_http = HTTPRequest.new()
	add_child(_exp_http)
	_exp_http.request_completed.connect(_on_exp_logged)
		
	# 4. Hide default simulator components initially
	hide_quest_elements()
	
	# 5. Spawn 3D Board, 3D Inventory, and Quest Model Stand
	_spawn_3d_boards()
	_setup_quest_model_stand()
	
	# 5b. Setup design-only static PCs (PC_1 to PC_4)
	_setup_design_pcs()
	
	# 6. Check scene return states for Quest 2
	if Global.active_simulator_quest == 2:
		if Global.quest2_completed:
			get_tree().create_timer(1.0).timeout.connect(func():
				show_quest_elements()
				_show_dialogue(
					"Thank you so much! The PC is booting perfectly now! Installing the operating system on the SSD was a great choice—it boots up in no time!",
					"res://assets/QUEST 2/HAPPY.png", "Marie"
				)
			)
		elif Global.seen_blue_screen_loop and not Global.shown_sophie_usb_dialog:
			Global.shown_sophie_usb_dialog = true
			get_tree().create_timer(1.0).timeout.connect(func():
				show_quest_elements()
				_show_dialogue(
					"That looks like a corrupted operating system or boot manager. Open the System Inventory by pressing [I] and click 'Use Component' on the bootable USB drive, then insert it into the workstation's front USB port.",
					"res://assets/TutorialPoses/hmm-pose.png", "Ms. Sophie"
				)
			)

	# 6b. Show Ms. Sophie's Quest Welcome message if they just entered
	if Global.active_simulator_quest == 0 and not Global.shown_sophie_quest_welcome:
		Global.shown_sophie_quest_welcome = true
		get_tree().create_timer(1.0).timeout.connect(func():
			_show_dialogue(
				"Welcome to the PC Quest. This is the part where you will solve PC problems of students or teachers.",
				"res://assets/TutorialPoses/hmm-pose.png", "Ms. Sophie"
			)
		)

	# 7. Add persistent Inventory button to HUD
	call_deferred("_add_inventory_hud_button")
	
	# Quest 1 and 2 open with their briefing (only when picked from the list, not when coming back from the monitor)
	if Global.show_quest_intro and Global.active_simulator_quest in [1, 2]:
		Global.show_quest_intro = false
		MissionIntro.show_for(self, Global.active_simulator_quest)

	# If we entered with a pre-selected quest (e.g., from the PC Wayfinder map)
	if Global.active_simulator_quest > 0:
		var q_id = Global.active_simulator_quest
		get_tree().create_timer(0.5).timeout.connect(func():
			_start_quest(q_id)
		)

func _setup_quest_model_stand() -> void:
	var existing = get_node_or_null("MODELS STAND")
	if not existing:
		for child in get_children():
			if child.name == "MODELS STAND":
				existing = child
				break
				
	if existing:
		quest_model_stand = existing
		print("[Quest] Found pre-existing MODELS STAND in scene tree.")
	else:
		quest_model_stand = Node3D.new()
		quest_model_stand.name = "MODELS STAND"
		quest_model_stand.position = Vector3(-2.32, 5.85, -2.5)
		add_child(quest_model_stand)
		print("[Quest] Created MODELS STAND programmatically at: ", quest_model_stand.position)
		
	if quest_model_stand:
		var area = quest_model_stand.get_node_or_null("ProximityArea") as Area3D
		if not area:
			area = Area3D.new()
			area.name = "ProximityArea"
			var col_shape = CollisionShape3D.new()
			var sphere = SphereShape3D.new()
			sphere.radius = 3.0
			col_shape.shape = sphere
			col_shape.position = Vector3(0, 0.4, 0)
			area.add_child(col_shape)
			quest_model_stand.add_child(area)
			
			area.body_entered.connect(func(body):
				if body == player_body:
					is_near_quest_model = true
			)
			area.body_exited.connect(func(body):
				if body == player_body:
					is_near_quest_model = false
			)
			
		quest_model_stand.visible = (Global.active_simulator_quest > 0)

func _get_local_aabb_for_node(node: Node3D) -> AABB:
	var total_aabb = AABB()
	var first = true
	var stack = [[node, Transform3D.IDENTITY]]
	while stack.size() > 0:
		var item = stack.pop_back()
		var curr = item[0] as Node3D
		var parent_t = item[1] as Transform3D
		var curr_t = parent_t * curr.transform
		if curr is MeshInstance3D and curr.mesh:
			var local_mesh_aabb = curr.mesh.get_aabb()
			var rel_aabb = curr_t * local_mesh_aabb
			if first:
				total_aabb = rel_aabb
				first = false
			else:
				total_aabb = total_aabb.merge(rel_aabb)
		for child in curr.get_children():
			if child is Node3D:
				stack.append([child, curr_t])
	return total_aabb

func _spawn_quest_model(quest_id: int) -> void:
	if quest_model_instance:
		quest_model_instance.queue_free()
		quest_model_instance = null
		
	var path := ""
	if quest_id == 1:
		path = "res://assets/QUEST 1/QUEST_1MODELS.glb"
	elif quest_id == 2:
		path = "res://assets/QUEST 2/QUEST_2 MODELS.glb"
		
	if path == "":
		return
		
	var model_scene = load(path)
	if model_scene:
		quest_model_instance = model_scene.instantiate()
		quest_model_instance.name = "QuestModel"
		quest_model_stand.add_child(quest_model_instance)
		
		# Set scale larger (6x larger)
		var scale_val = 6.0
		quest_model_instance.scale = Vector3(scale_val, scale_val, scale_val)
		
		# Calculate total AABB locally and center
		var aabb = _get_local_aabb_for_node(quest_model_instance)
		var center = aabb.position + aabb.size / 2.0
		
		# Place base of AABB at Y = 0 (directly on the floor)
		quest_model_instance.position = Vector3(
			-center.x * scale_val,
			-aabb.position.y * scale_val,
			-center.z * scale_val
		)
		_create_static_collision(quest_model_instance)
		_install_animated_instructor(quest_id, 6.2)    # same world scale as the other characters
		print("[Quest] Spawned quest model: ", path, " scale: ", scale_val, " position: ", quest_model_instance.position)
	else:
		printerr("[Quest] Failed to load quest model at: ", path)

## Shows the instructor as the same animated low-poly character used everywhere else (John for
## Quest 1, Marie for Quest 2). The old static model stays only for its collision and size.
func _install_animated_instructor(quest_id: int, height: float) -> void:
	if quest_model_instance == null or height < 0.1:
		return
	for mesh in quest_model_instance.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visible = false
	var npc := LowPolyHumanoid.new()
	npc.name = "AnimatedInstructor"
	npc.apply_preset(&"john" if quest_id == 1 else &"marie")
	npc.body_height = height * (npc.body_height / 1.75)     # keeps each preset's own height
	npc.look_target = player_body
	npc.talk_source = _teacher_ui
	quest_model_stand.add_child(npc)


func _create_static_collision(node: Node) -> void:
	if node is MeshInstance3D:
		if node.mesh:
			var has_body = false
			for c in node.get_children():
				if c is StaticBody3D:
					has_body = true
					break
			if not has_body:
				var static_body = StaticBody3D.new()
				node.add_child(static_body)
				var col_shape = CollisionShape3D.new()
				var shape = node.mesh.create_convex_shape()
				col_shape.shape = shape
				static_body.add_child(col_shape)
				print("[Quest] Created programmatic collider for MeshInstance3D: ", node.name)
	for child in node.get_children():
		_create_static_collision(child)

func _process_quest_model_visuals(_delta: float) -> void:
	# Visual updates for model (keep static on stand, glow ring removed)
	pass

func _on_player_approached_model() -> void:
	if waiting_to_approach_model:
		waiting_to_approach_model = false
		Global.approached_quest_model = true
		_play_chime()
		if Global.active_simulator_quest == 1:
			q1_state = Quest1State.INTRO_FAULTY_RAM
			_show_dialogue(
				"This workstation has a faulty RAM.",
				"res://assets/QUEST 1/THINKING.png", "John"
			)
			print("[Quest] Player approached model stand. Triggered Quest 1 dialogue.")
		elif Global.active_simulator_quest == 2:
			_show_dialogue(
				"My PC keeps getting a blue screen.",
				"res://assets/QUEST 2/PROBLEM.png", "Marie"
			)
			print("[Quest] Player approached model stand. Triggered Quest 2 dialogue.")

func _spawn_3d_boards() -> void:
	# 1. Search for pre-existing BOARD node in the scene tree
	var existing_board = get_node_or_null("BOARD")
	if not existing_board:
		for child in get_children():
			if child.name.to_upper() == "BOARD":
				existing_board = child
				break
				
	if existing_board:
		board_instance = existing_board
		board_instance.visible = true
		print("[Quest] Found pre-existing BOARD node in scene tree: ", board_instance.name)
	else:
		# Fallback: Spawn BOARD.glb dynamically
		var board_scene = load("res://assets/BOARD.glb")
		if board_scene:
			board_instance = board_scene.instantiate()
			board_instance.position = Vector3(-2.15, 5.6, 15.0)
			board_instance.rotation_degrees = Vector3(0, 180, 0)
			add_child(board_instance)
			print("[Quest] Spawned BOARD.glb fallback at ", board_instance.position)
		else:
			printerr("[Quest] Failed to load BOARD.glb")
			
	if board_instance:
		# Create detection Area3D for Board interaction
		board_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.0
		col.shape = sphere
		board_area.add_child(col)
		add_child(board_area)
		board_area.global_position = board_instance.global_position
		
		board_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_board = true
		)
		board_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_board = false
		)

	# 2. Search for pre-existing Inventory node in the scene tree
	var existing_inventory = get_node_or_null("Inventory")
	if not existing_inventory:
		for child in get_children():
			if child.name.to_upper() == "INVENTORY":
				existing_inventory = child
				break
				
	if existing_inventory:
		inventory_instance = existing_inventory
		inventory_instance.visible = true
		print("[Quest] Found pre-existing Inventory node in scene tree: ", inventory_instance.name)
	else:
		# Fallback: Spawn Inventory.glb dynamically
		var inv_scene = load("res://assets/Inventory.glb")
		if inv_scene:
			inventory_instance = inv_scene.instantiate()
			inventory_instance.position = Vector3(-5.0, 5.6, 15.0)
			inventory_instance.rotation_degrees = Vector3(0, 180, 0)
			add_child(inventory_instance)
			print("[Quest] Spawned Inventory.glb fallback at ", inventory_instance.position)
		else:
			printerr("[Quest] Failed to load Inventory.glb")
			
	if inventory_instance:
		# Create detection Area3D for Inventory interaction
		inventory_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.0
		col.shape = sphere
		inventory_area.add_child(col)
		add_child(inventory_area)
		inventory_area.global_position = inventory_instance.global_position
		
		inventory_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_inventory_board = true
		)
		inventory_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_inventory_board = false
		)

func hide_quest_elements() -> void:
	if has_node("AssemblyArea"): $AssemblyArea.visible = false
	if has_node("hay cher"): $"hay cher".visible = false
	if has_node("rj45"): $rj45.visible = false
	if has_node("cables"): $cables.visible = false
	if has_node("rj46"): $rj46.visible = false
	if has_node("Router"): $Router.visible = false
	if has_node("CRIMPING_TOOL"): get_node("CRIMPING_TOOL").visible = false
	if has_node("rj45 socket"): get_node("rj45 socket").visible = false
	if has_node("WIRES"): get_node("WIRES").visible = false

func _add_inventory_hud_button() -> void:
	var ui = get_node_or_null("UI")
	if not ui:
		return
	if ui.has_node("InventoryBtn"):
		return
	var btn = Button.new()
	btn.name = "InventoryBtn"
	btn.focus_mode = Control.FOCUS_NONE
	
	var icon_tex = load("res://assets/UI ICONS/Inventory_Icon.png")
	if icon_tex:
		btn.icon = icon_tex
		btn.expand_icon = true
		btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn.text = ""
	else:
		btn.text = "Inventory"
	
	# Solid white stylebox with high contrast blue border
	var style = StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.6, 1.0, 1.0)
	style.corner_radius_top_left = 40
	style.corner_radius_top_right = 40
	style.corner_radius_bottom_left = 40
	style.corner_radius_bottom_right = 40
	style.anti_aliasing = true
	
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	var pressed_style = style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color(0.9, 0.9, 0.9)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	
	btn.add_theme_color_override("icon_normal_color", Color.BLACK)
	btn.add_theme_color_override("icon_hover_color", Color(0.2, 0.2, 0.2))
	btn.add_theme_color_override("icon_pressed_color", Color(0.3, 0.3, 0.3))
	btn.add_theme_color_override("font_color", Color.BLACK)
	btn.add_theme_color_override("font_hover_color", Color(0.2, 0.2, 0.2))
	btn.add_theme_color_override("font_pressed_color", Color(0.3, 0.3, 0.3))
	btn.add_theme_font_size_override("font_size", 11)
	
	# Position center-right as a circular button
	btn.custom_minimum_size = Vector2(80, 80)
	btn.pivot_offset = Vector2(80, 80) / 2.0
	btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	btn.offset_left = -100
	btn.offset_right = -20
	btn.offset_top = -40
	btn.offset_bottom = 40
	
	ui.add_child(btn)
	btn.pressed.connect(func():
		if inventory_ui:
			_close_inventory()
		else:
			if quest_board_ui:
				_close_quest_board()
			_open_inventory()
	)

func show_quest_elements() -> void:
	$AssemblyArea.visible = true
	$"hay cher".visible = true
	$rj45.visible = false
	$cables.visible = false
	$rj46.visible = false
	if has_node("Router"): $Router.visible = false
	if has_node("CRIMPING_TOOL"):
		get_node("CRIMPING_TOOL").visible = false
	if has_node("rj45 socket"):
		get_node("rj45 socket").visible = false
	if has_node("WIRES"):
		get_node("WIRES").visible = false

func _physics_process(delta: float) -> void:
	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		var hide_status = is_dialogue_active or quest_board_ui or inventory_ui or has_node("GoodJobPopup") or has_node("Quiz") or get_node_or_null("PauseMenuCanvas") != null
		if Global.active_simulator_quest == 0 and not is_near_board and not is_near_inventory_board:
			hide_status = true
		status_panel.visible = not hide_status

	# Update Pause and Inventory button states
	var inv_btn = get_node_or_null("UI/InventoryBtn") as Button
	var pause_btn = get_node_or_null("UI/PauseButton") as Button
	if has_node("Quiz") or has_node("GoodJobPopup") or is_dialogue_active or quest_board_ui or inventory_ui:
		if inv_btn:
			inv_btn.disabled = true
			inv_btn.visible = false
		if pause_btn:
			pause_btn.disabled = true
			pause_btn.visible = false
	else:
		if inv_btn:
			inv_btn.disabled = false
			inv_btn.visible = true
		if pause_btn:
			pause_btn.disabled = false
			pause_btn.visible = true

	if is_dialogue_active or quest_board_ui or inventory_ui or is_chairs3_mode or dialogue_cooldown_active:
		# Block player movement completely while UI/Dialog/Sit mode/cooldown is active
		return
	
	super(delta)
	
	# Process visuals if stand is visible
	if quest_model_stand and quest_model_stand.visible:
		_process_quest_model_visuals(delta)
		
	if waiting_to_approach_model:
		var status_lbl = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_lbl:
			var target_name = "John" if Global.active_simulator_quest == 1 else "Marie"
			if is_near_quest_model:
				status_lbl.text = "Press [E] to interact with " + target_name
				status_lbl.modulate = Color(0.0, 1.0, 0.5) # Neon green
			else:
				status_lbl.text = "Objective: Approach to " + target_name
				status_lbl.modulate = Color(0.0, 0.85, 1.0) # Neon cyan
		return
	
	# Overwrite status label text depending on our active state
	var status_lbl = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_lbl:
		if is_near_slot_0 and _is_ram_in_slot("DEFECTIVE PARTS SLOT") and Global.active_simulator_quest != 1:
			status_lbl.text = "Press [E] to return RAM_000 to the PC"
			status_lbl.modulate = Color(0.0, 1.0, 0.5) # Bright green
		elif is_near_slot_1 and _is_ram_in_slot("DEFECTIVE PARTS SLOT 2") and Global.active_simulator_quest != 1:
			status_lbl.text = "Press [E] to return RAM_001 to the PC"
			status_lbl.modulate = Color(0.0, 1.0, 0.5) # Bright green
		elif is_near_board and Global.active_simulator_quest == 0:
			status_lbl.text = "Press [E] to open the Quest Board"
			status_lbl.modulate = Color(1.0, 0.8, 0.2)
		elif is_near_inventory_board:
			var has_faulty_ram_in_inv = false
			var sm = get_state_manager()
			if sm and Global.active_simulator_quest == 1:
				var ram0_in_inv = false
				var ram1_in_inv = false
				for item in sm.inventory:
					if item.part_name == "RAM_000" and not exchanged_ram_0:
						ram0_in_inv = true
					elif item.part_name == "RAM_001" and not exchanged_ram_1:
						ram1_in_inv = true
				if (not sm.is_part_installed("RAM_000") and ram0_in_inv) or (not sm.is_part_installed("RAM_001") and ram1_in_inv):
					has_faulty_ram_in_inv = true
					
			if has_faulty_ram_in_inv:
				status_lbl.text = "Press [E] to place Faulty RAM in the Defective Parts Slot"
				status_lbl.modulate = Color(0.0, 1.0, 0.5) # Bright green
			else:
				status_lbl.text = "Press [E] to open Inventory"
				status_lbl.modulate = Color(0.3, 0.8, 1.0)
		elif Global.active_simulator_quest == 0:
			status_lbl.text = "Approach the Quest Board and press [E] to select a Quest"
			status_lbl.modulate = Color.WHITE
		elif Global.active_simulator_quest == 1:
			if is_assembly_mode:
				# Handled in raycast check
				pass
			elif is_near_chair:
				status_lbl.text = "Press [E] to Sit Down and Diagnose PC"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif is_near_power_button:
				if _power_button_is_hovered:
					var pc_on_text = "Press [E] to turn Off PC" if Global.is_pc_power_on else "Press [E] to Press Power Button"
					status_lbl.text = pc_on_text
					status_lbl.modulate = Color(1.0, 0.9, 0.2)
				else:
					var btn_dir_text = "Power Button" if not Global.is_pc_power_on else "Power Button (PC On)"
					status_lbl.text = "Look at the %s to interact" % btn_dir_text
					status_lbl.modulate = Color(0.8, 0.8, 0.8)
			else:
				status_lbl.text = "Approach the chair to diagnose the PC"
				status_lbl.modulate = Color.WHITE
		elif Global.active_simulator_quest == 2:
			if is_near_monitor and Global.is_pc_power_on:
				status_lbl.text = "Press E to sit down and use monitor"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif is_near_power_button:
				if _power_button_is_hovered:
					var pc_on_text = "Press [E] to turn Off PC" if Global.is_pc_power_on else "Press [E] to Press Power Button"
					status_lbl.text = pc_on_text
					status_lbl.modulate = Color(1.0, 0.9, 0.2)
				else:
					var btn_dir_text = "Power Button" if not Global.is_pc_power_on else "Power Button (PC On)"
					status_lbl.text = "Look at the %s to interact" % btn_dir_text
					status_lbl.modulate = Color(0.8, 0.8, 0.8)
			elif usb_quest_state == USBQuestState.NOT_STARTED and is_near_usb:
				status_lbl.text = "Press E to pick up recovery USB"
				status_lbl.modulate = Color(0.3, 0.8, 1.0)
			elif usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
				status_lbl.text = "Press E to insert recovery USB"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif is_near_chair and Global.active_simulator_quest != 2:
				status_lbl.text = "Press [E] to Sit Down and Assemble PC"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			else:
				status_lbl.text = "Approach the workstation"
				status_lbl.modulate = Color.WHITE

const QUEST_STEPS := {
	1: ["Talk to John at the model stand", "Power on the PC and see the fault", "Exchange the faulty RAM at the inventory board", "Install both working RAM sticks", "Power on the PC again"],
	2: ["Talk to Marie at the model stand", "Take the bootable USB from the inventory board", "Insert the USB into the PC", "Power on the PC", "Open the monitor and reinstall Windows"],
}
var _quest_tracker: QuestTracker = null
var _tracker_t: float = 0.0


## The "Task Progress" checklist for Quest 1 and 2 (polled a few times a second from the quest state).
func _update_quest_tracker(delta: float) -> void:
	var qid: int = Global.active_simulator_quest
	if not QUEST_STEPS.has(qid):
		if _quest_tracker:
			_quest_tracker.queue_free()
			_quest_tracker = null
		return
	if _quest_tracker == null:
		_quest_tracker = QuestTracker.new()
		add_child(_quest_tracker)
		_quest_tracker.setup("Task Progress — Quest %d" % qid, QUEST_STEPS[qid])
	_tracker_t -= delta
	if _tracker_t > 0.0:
		return
	_tracker_t = 0.25
	var done: Array = []
	if qid == 1:
		done = [Global.approached_quest_model, q1_state >= Quest1State.SIMULATING_FAULT, exchanged_ram_0 and exchanged_ram_1,
			replaced_ram_0 and replaced_ram_1, q1_state >= Quest1State.SUCCESS_WHITE_SCREEN]
	else:
		done = [Global.approached_quest_model, int(usb_quest_state) >= int(USBQuestState.HAS_USB), usb_quest_state == USBQuestState.INSERTED,
			Global.is_pc_power_on, Global.is_os_installed]
	_quest_tracker.set_done(done)


func _process(delta: float) -> void:
	super(delta)
	_update_quest_tracker(delta)

	var crosshair = get_node_or_null("UI/Crosshair")
	if crosshair:
		crosshair.visible = not (has_node("GoodJobPopup") or has_node("Quiz") or get_node_or_null("PauseMenuCanvas") != null or is_dialogue_active)

	if is_dialogue_active or quest_board_ui or inventory_ui or has_node("GoodJobPopup") or has_node("Quiz") or get_node_or_null("PauseMenuCanvas") != null:
		return
	
	_update_quest_blinking_highlights()
	
	# In Quest 1 assembly mode: raycast detects installed parts (any part, not just RAM)
	if is_assembly_mode and Global.active_simulator_quest == 1:
		var camera = player_camera
		var status_lbl = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if camera and status_lbl:
			var center_pos = get_viewport().size / 2.0
			var ray_origin = camera.project_ray_origin(center_pos)
			var ray_dir = camera.project_ray_normal(center_pos)
			var space_state = camera.get_world_3d().direct_space_state
			var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + (ray_dir * 25.0))
			query.collide_with_areas = true
			query.collide_with_bodies = false
			query.collision_mask = 16 # Target ONLY SnapZones
			
			var result = space_state.intersect_ray(query)
			if result and result.collider and result.collider.has_method("get") and result.collider.get("part_name") != null:
				var zone = result.collider
				var pname: String = zone.part_name
				var sm = get_state_manager()
				if sm and sm.is_part_installed(pname):
					can_remove_ram = true
					pointed_ram_name = pname
					status_lbl.text = "Press [E] to REMOVE %s" % pname
					status_lbl.modulate = Color(1.0, 0.4, 0.4)
				else:
					can_remove_ram = false
					pointed_ram_name = ""
					if sm and not sm.is_part_installed(pname):
						status_lbl.text = "[Empty slot — use Parts List to reinstall]"
						status_lbl.modulate = Color(0.6, 0.6, 0.6)
					else:
						status_lbl.text = "Diagnose PC — remove or reinstall parts"
						status_lbl.modulate = Color.WHITE
			else:
				can_remove_ram = false
				pointed_ram_name = ""

func _input(event: InputEvent) -> void:
	if has_node("GoodJobPopup") or has_node("Quiz") or has_node("TutorialExitPopupLayer") or get_node_or_null("PauseMenuCanvas") != null:
		return

	if is_chairs3_mode:
		super(event)
		return

	if waiting_to_approach_model:
		if _mobile_interact(event) and is_near_quest_model:
			get_viewport().set_input_as_handled()
			_on_player_approached_model()
			return
		if event is InputEventKey and event.pressed:
			if event.keycode == KEY_E and is_near_quest_model:
				get_viewport().set_input_as_handled()
				_on_player_approached_model()
				return
			elif event.keycode == KEY_I or event.keycode == KEY_E:
				get_viewport().set_input_as_handled()
				return


	# Advance dialogue
	if is_dialogue_active:
		if event.is_action_pressed("ui_accept") or \
		   (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or \
		   (event is InputEventKey and event.pressed and event.keycode == KEY_E):
			if _teacher_ui:
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				_teacher_ui.advance()
		return
		
	# Toggle inventory UI via the I key (Tab shows or hides the cursor)
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_I:
			get_viewport().set_input_as_handled()
			if inventory_ui:
				_close_inventory()
			else:
				if quest_board_ui:
					_close_quest_board()
				_open_inventory()
			return

	# Handle UI-open inputs
	if quest_board_ui or inventory_ui:
		if event.is_action_pressed("ui_cancel"):
			get_viewport().set_input_as_handled()
			if quest_board_ui:
				_close_quest_board()
			if inventory_ui:
				_close_inventory()
		return
		
	# Numbered parts selection and interaction handler in Quest 1 diagnosis mode
	if is_assembly_mode and Global.active_simulator_quest == 1:
		if event is InputEventKey and event.pressed:
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				var index = event.keycode - KEY_1
				var sm = get_state_manager()
				if sm and index >= 0 and index < sm.inventory.size():
					get_viewport().set_input_as_handled()
					_select_part_for_diagnosis(sm.inventory[index].part_name)
					return
					
			if event.keycode == KEY_E and selected_part_name != "":
				get_viewport().set_input_as_handled()
				_trigger_interact_selected_part()
				return
		if _mobile_interact(event) and selected_part_name != "":
			get_viewport().set_input_as_handled()
			_trigger_interact_selected_part()
			return
			
	# Interact key (E) handler for physical boards
	if (event is InputEventKey and event.pressed and event.keycode == KEY_E) or _mobile_interact(event):
		if is_near_slot_0 and _is_ram_in_slot("DEFECTIVE PARTS SLOT") and Global.active_simulator_quest != 1:
			get_viewport().set_input_as_handled()
			_return_ram_to_motherboard("RAM_000")
			return
		elif is_near_slot_1 and _is_ram_in_slot("DEFECTIVE PARTS SLOT 2") and Global.active_simulator_quest != 1:
			get_viewport().set_input_as_handled()
			_return_ram_to_motherboard("RAM_001")
			return
		if is_near_board and Global.active_simulator_quest == 0:
			get_viewport().set_input_as_handled()
			_open_quest_board()
			return
		elif is_near_inventory_board:
			get_viewport().set_input_as_handled()
			var has_faulty_ram_in_inv = false
			var sm = get_state_manager()
			var ram_to_exchange = ""
			if sm and Global.active_simulator_quest == 1:
				var ram0_in_inv = false
				var ram1_in_inv = false
				for item in sm.inventory:
					if item.part_name == "RAM_000" and not exchanged_ram_0:
						ram0_in_inv = true
					elif item.part_name == "RAM_001" and not exchanged_ram_1:
						ram1_in_inv = true
				if not sm.is_part_installed("RAM_000") and ram0_in_inv:
					has_faulty_ram_in_inv = true
					ram_to_exchange = "RAM_000"
				elif not sm.is_part_installed("RAM_001") and ram1_in_inv:
					has_faulty_ram_in_inv = true
					ram_to_exchange = "RAM_001"
					
			if has_faulty_ram_in_inv:
				_exchange_faulty_ram(ram_to_exchange)
			else:
				_open_inventory()
			return
			
	super(event)

func _unhandled_input(event: InputEvent) -> void:
	if is_assembly_mode and Global.active_simulator_quest == 1:
		# A tap also arrives as a left click (emulate_mouse_from_touch): the click alone covers both.
		var is_click = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
		if is_click:
			if pointed_ram_name != "":
				get_viewport().set_input_as_handled()
				_select_part_for_diagnosis(pointed_ram_name)
				if not Global.is_mobile:
					_trigger_interact_selected_part()
				return
	super(event)

func _handle_interact() -> void:
	if Global.active_simulator_quest == 1 and is_near_monitor:
		return
	if Global.active_simulator_quest == 2 and is_near_chair:
		return

	if waiting_to_approach_model:
		if is_near_quest_model:
			_on_player_approached_model()
		return

	if is_assembly_mode:
		if selected_part_name != "":
			_trigger_interact_selected_part()
			return
		elif pointed_ram_name != "":
			_select_part_for_diagnosis(pointed_ram_name)
			_trigger_interact_selected_part()
			return

	if is_near_slot_0 and _is_ram_in_slot("DEFECTIVE PARTS SLOT") and Global.active_simulator_quest != 1:
		_return_ram_to_motherboard("RAM_000")
		return
	elif is_near_slot_1 and _is_ram_in_slot("DEFECTIVE PARTS SLOT 2") and Global.active_simulator_quest != 1:
		_return_ram_to_motherboard("RAM_001")
		return
	elif is_near_board and Global.active_simulator_quest == 0:
		_open_quest_board()
		return
	elif is_near_inventory_board:
		var has_faulty_ram_in_inv = false
		var sm = get_state_manager()
		var ram_to_exchange = ""
		if sm and Global.active_simulator_quest == 1:
			var ram0_in_inv = false
			var ram1_in_inv = false
			for item in sm.inventory:
				if item.part_name == "RAM_000" and not exchanged_ram_0:
					ram0_in_inv = true
				elif item.part_name == "RAM_001" and not exchanged_ram_1:
					ram1_in_inv = true
			if not sm.is_part_installed("RAM_000") and ram0_in_inv:
				has_faulty_ram_in_inv = true
				ram_to_exchange = "RAM_000"
			elif not sm.is_part_installed("RAM_001") and ram1_in_inv:
				has_faulty_ram_in_inv = true
				ram_to_exchange = "RAM_001"

		if has_faulty_ram_in_inv:
			_exchange_faulty_ram(ram_to_exchange)
		else:
			_open_inventory()
		return
		
	# Handle USB insertion in Quest 2 specifically to remove it from inventory
	if Global.active_simulator_quest == 2 and usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
		# The base class inserts the drive only when it is aimed at the port. Before, the drive was taken
		# out of the inventory and the hand even when it was not, so it was lost with the port still empty.
		if not _aiming_at_usb_port():
			var hint := get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if hint:
				hint.text = "Aim at the USB port on the PC and press [E] to insert the drive"
				hint.modulate = Color(1.0, 0.75, 0.3)
			return
		await _insert_usb()
		if usb_quest_state != USBQuestState.INSERTED:
			return
		_clear_held_draggable()
		if selected_part_name == "USB Bootable Drive":
			selected_part_name = ""
		var sm = get_state_manager()
		if sm:
			for item in sm.inventory:
				if item.part_name == "USB Bootable Drive":
					sm.remove_from_inventory(item)
					break
		update_hud()
		return
		
	super()

func enter_assembly_mode() -> void:
	if Global.active_simulator_quest == 2:
		print("[Quest] Blocked entering assembly mode in Quest 2")
		return
	super()

func exit_assembly_mode() -> void:
	super()
	if Global.active_simulator_quest == 1 and q1_state == Quest1State.WAIT_RAM_REPLACEMENT:
		if has_replaced_ram and get_state_manager() and get_state_manager().is_part_installed("RAM_000") and get_state_manager().is_part_installed("RAM_001"):
			q1_state = Quest1State.ASK_TRY_POWER_AGAIN
			get_tree().create_timer(0.5).timeout.connect(func():
				_show_dialogue("Can you try turning it on again?", "res://assets/QUEST 1/THINKING.png", "John")
			)

func _press_power_button() -> void:
	if Global.active_simulator_quest == 1:
		if q1_state == Quest1State.WAIT_POWER_ON_1:
			q1_state = Quest1State.SIMULATING_FAULT
			
			var click_sfx = load("res://Sounds/placing.mp3")
			if click_sfx:
				var ap = AudioStreamPlayer.new()
				ap.stream = click_sfx
				add_child(ap)
				ap.play()
				ap.finished.connect(ap.queue_free)
				
			Global.is_pc_power_on = true
			_set_pc_power_visuals(true)
			
			_show_dialogue(
				"It's not showing any display, but the CPU is turning on.",
				"res://assets/QUEST 1/THINKING.png", "John"
			)
			
			get_tree().create_timer(5.0).timeout.connect(func():
				if Global.active_simulator_quest == 1 and q1_state == Quest1State.SIMULATING_FAULT:
					Global.is_pc_power_on = false
					_set_pc_power_visuals(false)
					
					q1_state = Quest1State.ASK_REPLACE_RAM
					_show_dialogue(
						"Can you replace the RAM? It appears to be faulty.",
						"res://assets/QUEST 1/THINKING.png", "John"
					)
			)
			return
			
		elif q1_state == Quest1State.WAIT_POWER_ON_2:
			var sm = get_state_manager()
			if sm:
				if not (sm.is_part_installed("RAM_000") and sm.is_part_installed("RAM_001") and sm.is_part_installed("CasePanel")):
					var click_sfx = load("res://Sounds/placing.mp3")
					if click_sfx:
						var ap = AudioStreamPlayer.new()
						ap.stream = click_sfx
						add_child(ap)
						ap.play()
						ap.finished.connect(ap.queue_free)
					
					var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
					if status_label:
						status_label.text = "You need to put all the components."
						status_label.modulate = Color.RED
						get_tree().create_timer(2.5).timeout.connect(func():
							status_label.modulate = Color.WHITE
						)
					return
				
				if has_replaced_ram:
					q1_state = Quest1State.SUCCESS_WHITE_SCREEN
					
					var click_sfx = load("res://Sounds/placing.mp3")
					if click_sfx:
						var ap = AudioStreamPlayer.new()
						ap.stream = click_sfx
						add_child(ap)
						ap.play()
						ap.finished.connect(ap.queue_free)
						
					Global.is_pc_power_on = true
					_set_pc_power_visuals(true)
					
					q1_state = Quest1State.SAY_THANK_YOU
					get_tree().create_timer(0.5).timeout.connect(func():
						_show_dialogue("Thank you.", "res://assets/QUEST 1/HAPPY.png", "John")
					)
					return
				else:
					# One or both RAMs are still faulty! Simulate the fault again!
					q1_state = Quest1State.SIMULATING_FAULT
					
					var click_sfx = load("res://Sounds/placing.mp3")
					if click_sfx:
						var ap = AudioStreamPlayer.new()
						ap.stream = click_sfx
						add_child(ap)
						ap.play()
						ap.finished.connect(ap.queue_free)
						
					Global.is_pc_power_on = true
					_set_pc_power_visuals(true)
					
					_show_dialogue(
						"It's not showing any display, but the CPU is turning on.",
						"res://assets/QUEST 1/THINKING.png", "John"
					)
					
					get_tree().create_timer(5.0).timeout.connect(func():
						if Global.active_simulator_quest == 1 and q1_state == Quest1State.SIMULATING_FAULT:
							Global.is_pc_power_on = false
							_set_pc_power_visuals(false)
							
							q1_state = Quest1State.ASK_REPLACE_RAM
							_show_dialogue(
								"Can you replace the RAM? It appears to be faulty.",
								"res://assets/QUEST 1/THINKING.png", "John"
							)
					)
					return
				return
		else:
			var click_sfx = load("res://Sounds/placing.mp3")
			if click_sfx:
				var ap = AudioStreamPlayer.new()
				ap.stream = click_sfx
				add_child(ap)
				ap.play()
				ap.finished.connect(ap.queue_free)
			return
	super()

func _set_pc_power_visuals(on: bool) -> void:
	super(on)
	if on:
		if Global.active_simulator_quest == 1 and has_replaced_ram:
			if screen_material:
				screen_material.albedo_color = Color(1, 1, 1, 1)
				screen_material.albedo_texture = null
				screen_material.emission_enabled = true
				screen_material.emission = Color(1, 1, 1, 1)
				screen_material.emission_texture = null
		elif Global.active_simulator_quest == 2:
			if screen_material:
				if Global.is_os_installed:
					# Handled by super (shows MAIN SCREEN)
					pass
				elif Global.usb_quest_state == 3:
					# Handled by super (shows BOOT SCREEN)
					pass
				else:
					# Stuck in BSOD: Show Blue Screen of Death in 3D!
					screen_material.albedo_color = Color(1, 1, 1, 1)
					var tex = _load_rotated_texture("res://assets/Screens/BLUE SCREEN.png")
					screen_material.albedo_texture = tex
					screen_material.emission_enabled = true
					screen_material.emission = Color(1, 1, 1, 1)
					screen_material.emission_texture = tex

func _on_dialogue_advanced() -> void:
	if Global.active_simulator_quest == 1:
		if q1_state == Quest1State.INTRO_FAULTY_RAM:
			q1_state = Quest1State.INTRO_TRY_POWER
			_show_dialogue("Try powering on the PC.", "res://assets/QUEST 1/THINKING.png", "John")
			return
		elif q1_state == Quest1State.INTRO_TRY_POWER:
			q1_state = Quest1State.WAIT_POWER_ON_1
			is_dialogue_active = false
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			if not quest_board_ui and not inventory_ui:
				Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return
		elif q1_state == Quest1State.ASK_REPLACE_RAM:
			q1_state = Quest1State.WAIT_RAM_REPLACEMENT
			is_dialogue_active = false
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			if not quest_board_ui and not inventory_ui:
				Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return
		elif q1_state == Quest1State.ASK_TRY_POWER_AGAIN:
			q1_state = Quest1State.WAIT_POWER_ON_2
			is_dialogue_active = false
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			if not quest_board_ui and not inventory_ui:
				Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			return
		elif q1_state == Quest1State.SAY_THANK_YOU:
			q1_state = Quest1State.COMPLETED
			Global.update_quest_progress(1, 100.0)
			is_dialogue_active = false
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			_show_good_job_popup(false)
			return

	is_dialogue_active = false
	if _teacher_ui:
		_teacher_ui.show_ui(false)
		
	# If Quest 2 is successfully completed and Marie's dialogue finished, trigger the success popup!
	if Global.active_simulator_quest == 2 and Global.quest2_completed:
		_show_good_job_popup(false)
		return
		
	if not quest_board_ui and not inventory_ui:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _open_quest_board() -> void:
	if quest_board_ui:
		return
		
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	quest_board_ui = CanvasLayer.new()
	quest_board_ui.layer = 120
	add_child(quest_board_ui)
	
	# Full-rect backdrop so CenterContainer fills the whole viewport
	var root_ctrl = Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	quest_board_ui.add_child(root_ctrl)

	var center_container = CenterContainer.new()
	center_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.add_child(center_container)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(800, 500)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.15, 0.95)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.0, 0.8, 1.0, 0.8) # Glowing cyan
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	panel.add_theme_stylebox_override("panel", style)
	center_container.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 20)
	margin.add_child(vbox)
	
	var title = Label.new()
	title.text = "QUEST COMMAND CENTER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(0.0, 0.8, 1.0))
	vbox.add_child(title)
	
	var list_box = HBoxContainer.new()
	list_box.add_theme_constant_override("separation", 30)
	list_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(list_box)
	
	# Quest 1 Card
	var q1_card = PanelContainer.new()
	q1_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var card_style = StyleBoxFlat.new()
	card_style.bg_color = Color(0.12, 0.15, 0.22, 0.9)
	card_style.corner_radius_top_left = 12
	card_style.corner_radius_top_right = 12
	card_style.corner_radius_bottom_left = 12
	card_style.corner_radius_bottom_right = 12
	q1_card.add_theme_stylebox_override("panel", card_style)
	list_box.add_child(q1_card)
	
	var q1_vbox = VBoxContainer.new()
	q1_vbox.add_theme_constant_override("separation", 15)
	q1_card.add_child(q1_vbox)
	
	var q1_title = Label.new()
	q1_title.text = "Quest 1: Power Diagnostics"
	q1_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q1_title.add_theme_font_size_override("font_size", 18)
	q1_title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2)) # Amber
	q1_vbox.add_child(q1_title)

	var q1_tutor = Label.new()
	q1_tutor.text = "Instructor: John"
	q1_tutor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q1_tutor.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	q1_vbox.add_child(q1_tutor)
	
	var q1_desc = RichTextLabel.new()
	q1_desc.bbcode_enabled = true
	q1_desc.text = "A classroom workstation refuses to power on. Sit at the desk, open the PC case, diagnose and remove components to find the faulty part. You can remove AND reinstall parts freely."
	q1_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q1_vbox.add_child(q1_desc)
	
	var q1_btn = Button.new()
	q1_btn.text = "Start Quest 1"
	q1_btn.custom_minimum_size = Vector2(0, 45)
	q1_vbox.add_child(q1_btn)
	q1_btn.pressed.connect(func():
		Global.approached_quest_model = false
		_start_quest(1)
	)
	
	# Quest 2 Card
	var q2_card = PanelContainer.new()
	q2_card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	q2_card.add_theme_stylebox_override("panel", card_style)
	list_box.add_child(q2_card)
	
	var q2_vbox = VBoxContainer.new()
	q2_vbox.add_theme_constant_override("separation", 15)
	q2_card.add_child(q2_vbox)
	
	var q2_title = Label.new()
	q2_title.text = "Quest 2: BSOD Recovery"
	q2_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q2_title.add_theme_font_size_override("font_size", 18)
	q2_title.add_theme_color_override("font_color", Color(0.4, 0.8, 1.0))
	q2_vbox.add_child(q2_title)

	var q2_tutor = Label.new()
	q2_tutor.text = "Instructor: Marie"
	q2_tutor.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	q2_tutor.add_theme_color_override("font_color", Color(0.6, 0.9, 1.0))
	q2_vbox.add_child(q2_tutor)
	
	var q2_desc = RichTextLabel.new()
	q2_desc.bbcode_enabled = true
	q2_desc.text = "The workstation is stuck on a Blue Screen of Death (BSOD). Use the recovery USB drive to boot into the OS installer, reinstall the system, and restore the machine to working order."
	q2_desc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	q2_vbox.add_child(q2_desc)
	
	var q2_btn = Button.new()
	q2_btn.text = "Start Quest 2"
	q2_btn.custom_minimum_size = Vector2(0, 45)
	q2_vbox.add_child(q2_btn)
	q2_btn.pressed.connect(func():
		Global.approached_quest_model = false
		_start_quest(2)
	)
	
	var close_btn = Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(120, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(close_btn)
	close_btn.pressed.connect(_close_quest_board)

func _close_quest_board() -> void:
	if quest_board_ui:
		quest_board_ui.queue_free()
		quest_board_ui = null
	if not is_dialogue_active and not inventory_ui:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _open_inventory() -> void:
	if inventory_ui:
		return
		
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	inventory_ui = CanvasLayer.new()
	inventory_ui.layer = 120
	add_child(inventory_ui)
	
	# Full-rect backdrop so CenterContainer fills the whole viewport
	var root_ctrl = Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inventory_ui.add_child(root_ctrl)

	var center_container = CenterContainer.new()
	center_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.add_child(center_container)

	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(900, 550)

	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.06, 0.1, 0.96)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.2, 0.6, 1.0, 0.8) # Deep blue/cyan glow
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	panel.add_theme_stylebox_override("panel", style)
	center_container.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 20)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_right", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	margin.add_child(vbox)
	
	var title = Label.new()
	title.text = "SYSTEM INVENTORY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.2, 0.6, 1.0))
	vbox.add_child(title)
	
	var split_box = HBoxContainer.new()
	split_box.add_theme_constant_override("separation", 25)
	split_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(split_box)
	
	# Left Side: Item List
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(250, 0)
	var left_style = StyleBoxFlat.new()
	left_style.bg_color = Color(0.1, 0.12, 0.18, 0.8)
	left_style.corner_radius_top_left = 10
	left_style.corner_radius_top_right = 10
	left_style.corner_radius_bottom_left = 10
	left_style.corner_radius_bottom_right = 10
	left_panel.add_theme_stylebox_override("panel", left_style)
	split_box.add_child(left_panel)
	
	var left_margin = MarginContainer.new()
	left_margin.add_theme_constant_override("margin_left", 10)
	left_margin.add_theme_constant_override("margin_top", 10)
	left_margin.add_theme_constant_override("margin_right", 10)
	left_margin.add_theme_constant_override("margin_bottom", 10)
	left_panel.add_child(left_margin)
	
	var item_list_vbox = VBoxContainer.new()
	item_list_vbox.add_theme_constant_override("separation", 10)
	left_margin.add_child(item_list_vbox)
	
	# Right Side: Detail Panel
	var right_panel = PanelContainer.new()
	right_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var right_style = StyleBoxFlat.new()
	right_style.bg_color = Color(0.08, 0.09, 0.14, 0.8)
	right_style.corner_radius_top_left = 10
	right_style.corner_radius_top_right = 10
	right_style.corner_radius_bottom_left = 10
	right_style.corner_radius_bottom_right = 10
	right_panel.add_theme_stylebox_override("panel", right_style)
	split_box.add_child(right_panel)
	
	var right_margin = MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 20)
	right_margin.add_theme_constant_override("margin_top", 20)
	right_margin.add_theme_constant_override("margin_right", 20)
	right_margin.add_theme_constant_override("margin_bottom", 20)
	right_panel.add_child(right_margin)
	
	var detail_vbox = VBoxContainer.new()
	detail_vbox.add_theme_constant_override("separation", 15)
	right_margin.add_child(detail_vbox)
	
	# Populate items from StateManager inventory (excluding side panel/CasePanel)
	var sm = get_state_manager()
	var inventory_items = []
	if sm:
		for item in sm.inventory:
			if item.part_name != "CasePanel":
				inventory_items.append(item)
	
	if inventory_items.is_empty():
		var empty_label = Label.new()
		empty_label.text = "Inventory is empty."
		empty_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		item_list_vbox.add_child(empty_label)
		
		var no_selection = Label.new()
		no_selection.text = "No item selected."
		no_selection.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		no_selection.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		no_selection.size_flags_vertical = Control.SIZE_EXPAND_FILL
		detail_vbox.add_child(no_selection)
	else:
		# Add buttons for each item
		for item in inventory_items:
			var btn = Button.new()
			btn.text = _friendly_part_name(item.part_name)
			btn.custom_minimum_size = Vector2(0, 45)
			btn.pressed.connect(func():
				_show_item_details(item.part_name, detail_vbox)
			)
			item_list_vbox.add_child(btn)
			
		# Show the first item details by default
		_show_item_details(inventory_items[0].part_name, detail_vbox)
		
	var close_btn = Button.new()
	close_btn.text = "Close (I)"
	close_btn.custom_minimum_size = Vector2(120, 40)
	close_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(close_btn)
	close_btn.pressed.connect(_close_inventory)

func _show_item_details(item_name: String, container: VBoxContainer) -> void:
	for child in container.get_children():
		child.queue_free()
	
	# Wait a frame so queue_free clears before we add new children
	await get_tree().process_frame
	
	var details = ITEM_DETAILS.get(item_name, {
		"name": item_name,
		"image": "res://assets/LOGO.png",
		"description": "PC Component: %s. Installed or held in inventory." % item_name,
		"causes": ["Component hardware malfunction.", "Incorrect installation in motherboard slot."]
	})
	
	# Guard: container may have been freed while awaiting
	if not is_instance_valid(container):
		return
	
	var main_hbox = HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 20)
	main_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(main_hbox)
	
	# --- Image (left column) ---
	var img_panel = PanelContainer.new()
	img_panel.custom_minimum_size = Vector2(200, 200)
	img_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	
	var img_style = StyleBoxFlat.new()
	img_style.bg_color = Color(0.1, 0.12, 0.18, 0.5) # Translucent dark background
	img_style.corner_radius_top_left = 12
	img_style.corner_radius_top_right = 12
	img_style.corner_radius_bottom_left = 12
	img_style.corner_radius_bottom_right = 12
	img_style.border_width_left = 1
	img_style.border_width_top = 1
	img_style.border_width_right = 1
	img_style.border_width_bottom = 1
	img_style.border_color = Color(0.2, 0.3, 0.4, 0.3)
	img_panel.add_theme_stylebox_override("panel", img_style)
	main_hbox.add_child(img_panel)
	
	var img_margin = MarginContainer.new()
	img_margin.add_theme_constant_override("margin_left", 10)
	img_margin.add_theme_constant_override("margin_top", 10)
	img_margin.add_theme_constant_override("margin_right", 10)
	img_margin.add_theme_constant_override("margin_bottom", 10)
	img_panel.add_child(img_margin)
	
	var texture_rect = TextureRect.new()
	texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	texture_rect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var img_path: String = details["image"]
	if ResourceLoader.exists(img_path):
		var tex = load(img_path)
		if tex:
			texture_rect.texture = tex
	img_margin.add_child(texture_rect)
	
	# --- Text column (right) ---
	var desc_vbox = VBoxContainer.new()
	desc_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_vbox.add_theme_constant_override("separation", 10)
	main_hbox.add_child(desc_vbox)
	
	var name_lbl = Label.new()
	name_lbl.text = details["name"]
	name_lbl.add_theme_font_size_override("font_size", 20)
	name_lbl.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	name_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_vbox.add_child(name_lbl)
	
	# Description — fit_content lets RichTextLabel auto-size to its text
	var desc_lbl = RichTextLabel.new()
	desc_lbl.bbcode_enabled = true
	desc_lbl.fit_content = true          # KEY: auto-size to content height
	desc_lbl.scroll_active = false
	desc_lbl.custom_minimum_size = Vector2(0, 60)
	desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	desc_lbl.text = details["description"]
	desc_vbox.add_child(desc_lbl)
	
	var divider = ColorRect.new()
	divider.custom_minimum_size = Vector2(0, 2)
	divider.color = Color(0.2, 0.3, 0.4, 0.5)
	desc_vbox.add_child(divider)
	
	var causes_title = Label.new()
	causes_title.text = "POSSIBLE FAILURE CAUSES:"
	causes_title.add_theme_font_size_override("font_size", 13)
	causes_title.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
	desc_vbox.add_child(causes_title)
	
	var causes_lbl = RichTextLabel.new()
	causes_lbl.bbcode_enabled = true
	causes_lbl.fit_content = true        # KEY: auto-size to content height
	causes_lbl.scroll_active = false
	causes_lbl.custom_minimum_size = Vector2(0, 80)
	causes_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var causes_text = ""
	for cause in details["causes"]:
		causes_text += "• " + cause + "\n"
	causes_lbl.text = causes_text
	desc_vbox.add_child(causes_lbl)
	
	# Add Use Button if part is NOT currently installed (so player can use/equip it) and player is currently in an active quest!
	var sm = get_state_manager()
	var is_installed = sm.is_part_installed(item_name) if sm else false
	var is_in_quest = Global.active_simulator_quest > 0
	var can_use_item = false
	if is_in_quest and not is_installed:
		if Global.active_simulator_quest == 1 and (item_name == "RAM_000" or item_name == "RAM_001"):
			can_use_item = true
		elif Global.active_simulator_quest == 2 and item_name == "USB Bootable Drive":
			can_use_item = true
			
	if can_use_item:
		var use_btn = Button.new()
		use_btn.text = "Use Component"
		use_btn.custom_minimum_size = Vector2(180, 42)
		use_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		
		# Premium glowing green style for Use button
		var use_style = StyleBoxFlat.new()
		use_style.bg_color = Color(0.08, 0.35, 0.2, 0.95)
		use_style.border_width_left = 2
		use_style.border_width_top = 2
		use_style.border_width_right = 2
		use_style.border_width_bottom = 2
		use_style.border_color = Color(0.0, 1.0, 0.5, 0.9) # Neon green border
		use_style.corner_radius_top_left = 10
		use_style.corner_radius_top_right = 10
		use_style.corner_radius_bottom_left = 10
		use_style.corner_radius_bottom_right = 10
		use_btn.add_theme_stylebox_override("normal", use_style)
		use_btn.add_theme_stylebox_override("hover", use_style)
		
		var pressed_style = use_style.duplicate() as StyleBoxFlat
		pressed_style.bg_color = Color(0.12, 0.5, 0.28, 0.95)
		use_btn.add_theme_stylebox_override("pressed", pressed_style)
		use_btn.add_theme_color_override("font_color", Color(0.8, 1.0, 0.9))
		use_btn.add_theme_font_size_override("font_size", 15)
		
		desc_vbox.add_child(use_btn)
		use_btn.pressed.connect(func():
			_use_part_from_inventory(item_name)
		)


func _close_inventory() -> void:
	if inventory_ui:
		inventory_ui.queue_free()
		inventory_ui = null
	if not is_dialogue_active and not quest_board_ui:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _start_quest(quest_id: int) -> void:
	_close_quest_board()
	var sm = get_state_manager()
	has_exchanged_ram = false
	exchanged_ram_0 = false
	exchanged_ram_1 = false
	replaced_ram_0 = false
	replaced_ram_1 = false
	# Reset RAM item details back to faulty
	if ITEM_DETAILS.has("RAM_000"):
		ITEM_DETAILS["RAM_000"]["name"] = "Ram 1 - Faulty"
		ITEM_DETAILS["RAM_000"]["description"] = "An 8GB DDR4 RAM stick removed from the motherboard's first slot (Slot 0). Diagnosed as faulty, preventing POST boot and system power-on sequence."
		ITEM_DETAILS["RAM_000"]["causes"] = ["Electrostatic discharge (ESD) damage during handling.", "Overheating due to poor chassis airflow.", "Manufacturing defect or component degradation over time.", "Incorrect voltage configuration in BIOS."]
	if ITEM_DETAILS.has("RAM_001"):
		ITEM_DETAILS["RAM_001"]["name"] = "Ram 2 - Faulty"
		ITEM_DETAILS["RAM_001"]["description"] = "An 8GB DDR4 RAM stick removed from the motherboard's second slot (Slot 1). Diagnosed as faulty, preventing POST boot and system power-on sequence."
		ITEM_DETAILS["RAM_001"]["causes"] = ["Electrostatic discharge (ESD) damage during handling.", "Overheating due to poor chassis airflow.", "Manufacturing defect or component degradation over time.", "Incorrect voltage configuration in BIOS."]
	
	Global.active_simulator_quest = quest_id
	if quest_id > 0:
		Global.update_quest_progress(quest_id, 25.0)
	
	if not Global.is_os_installed:
		Global.is_pc_power_on = false
		if player_body:
			player_body.global_transform = _quest_initial_player_transform
			player_body.velocity = Vector3.ZERO
		if player_camera:
			player_camera.transform = _quest_initial_camera_transform
		
		if sm:
			sm.installed_parts.clear()
			sm.inventory.clear()
	
	_clear_defective_ram_slot()
		
	# Clean up any remaining second cable end from prior simulator runs
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	if quest_id == 1:
		if sm:
			sm.installed_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"] as Array[String]
			# Also pre-populate the player inventory so parts show in the parts list for reinstalling
			_prepopulate_inventory_for_testing()
		
		show_quest_elements()
		
		for pname in parts_map:
			parts_map[pname].visible = true
			# Enable all snap zone colliders so raycasts can hit any installed part
			var parent = parts_map[pname].get_parent()
			var snap_zone = parent.get_node_or_null("SnapZone_" + pname)
			if snap_zone:
				var col = snap_zone.get_node_or_null("CollisionShape3D")
				if col:
					col.disabled = false
					
		_set_pc_power_visuals(false)
		
		q1_state = Quest1State.INTRO_FAULTY_RAM
		
	elif quest_id == 2:
		Global.bios_boot_device = "SSD 128GB"
		if sm:
			sm.installed_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"] as Array[String]
			# Pre-populate the player inventory with the USB drive
			var data = PCComponentData.new()
			data.part_name = "USB Bootable Drive"
			data.part_type = "USB"
			sm.add_to_inventory(data)
			
		Global.is_pc_power_on = false
		
		show_quest_elements()
		
		for pname in parts_map:
			parts_map[pname].visible = true
			
		_set_pc_power_visuals(false)
		
		if usb_node:
			usb_node.visible = false
			usb_quest_state = USBQuestState.NOT_STARTED
			Global.usb_quest_state = 0
			_setup_usb_detection_area()
			
	# Spawn and setup the model stand for this quest
	if quest_model_stand:
		quest_model_stand.visible = true
		_spawn_quest_model(quest_id)
		
	if not Global.approached_quest_model:
		waiting_to_approach_model = true
		print("[Quest] Dialogue postponed. Waiting for player to approach the model stand.")
	else:
		waiting_to_approach_model = false
		
	# Record quest starting time for metric evaluation (persists across monitor transitions)
	if Global.quest_start_time_global == 0.0:
		Global.quest_start_time_global = Time.get_ticks_msec() / 1000.0
	quest_start_time = Global.quest_start_time_global

func _setup_usb_detection_area() -> void:
	if usb_detection_area:
		usb_detection_area.queue_free()
		usb_detection_area = null
		
	if usb_node:
		usb_detection_area = Area3D.new()
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 1.2
		col_shape.shape = sphere
		usb_detection_area.add_child(col_shape)
		add_child(usb_detection_area)
		usb_detection_area.global_position = usb_node.global_position
		
		usb_detection_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_usb = true
		)
		usb_detection_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_usb = false
		)

func _remove_part_for_diagnosis(pname: String) -> void:
	var sm = get_state_manager()
	if sm:
		sm.installed_parts.erase(pname)
		# Make sure data already exists in inventory (from pre-populate), if not add it
		var already_in_inv = false
		for item in sm.inventory:
			if item.part_name == pname:
				already_in_inv = true
				break
		if not already_in_inv:
			var data = PCComponentData.new()
			data.part_name = pname
			data.part_type = "RAM" if (pname == "RAM_000" or pname == "RAM_001") else "Part"
			sm.add_to_inventory(data)

	if pname == "RAM_000":
		replaced_ram_0 = false
		has_replaced_ram = replaced_ram_0 and replaced_ram_1
	elif pname == "RAM_001":
		replaced_ram_1 = false
		has_replaced_ram = replaced_ram_0 and replaced_ram_1

	if parts_map.has(pname):
		parts_map[pname].visible = false
		var parent = parts_map[pname].get_parent()
		var snap_zone = parent.get_node_or_null("SnapZone_" + pname)
		if snap_zone:
			var col = snap_zone.get_node_or_null("CollisionShape3D")
			if col:
				col.disabled = true
				
	var click_sfx = load("res://Sounds/pickupitem.mp3")
	if click_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = click_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	can_remove_ram = false
	pointed_ram_name = ""
	if pname == "RAM_000" or pname == "RAM_001":
		_show_defective_ram_in_slot(pname)
	update_hud()

func _reinstall_part_in_diagnosis(pname: String) -> void:
	var sm = get_state_manager()
	if sm:
		if not sm.is_part_installed(pname):
			sm.register_installed_part(pname)
		# Note: keep in inventory so player can remove again

	if parts_map.has(pname):
		parts_map[pname].visible = true
		var parent = parts_map[pname].get_parent()
		var snap_zone = parent.get_node_or_null("SnapZone_" + pname)
		if snap_zone:
			var col = snap_zone.get_node_or_null("CollisionShape3D")
			if col:
				col.disabled = false
				
	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	# Clear the held draggable component from hand
	_clear_held_draggable()
	
	# Clear selection if we just installed it
	if selected_part_name == pname:
		selected_part_name = ""
		
	update_hud()

func update_hud() -> void:
	if Global.active_simulator_quest == 1 and is_assembly_mode:
		_update_hud_diagnosis_mode()
		return
	super()

func _update_hud_diagnosis_mode() -> void:
	var sm = get_state_manager()
	if not sm:
		return

	var panel = get_node_or_null("UI/Panel")
	if panel:
		panel.visible = true
		if Global.is_mobile:
			panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			panel.offset_right = 260
			
	var scroll_container = get_node_or_null("UI/ScrollContainer")
	if scroll_container:
		scroll_container.visible = true
		if Global.is_mobile:
			scroll_container.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			scroll_container.offset_top = 60
			scroll_container.offset_right = 250
			scroll_container.offset_bottom = -20

	var parts_list = get_node_or_null("UI/ScrollContainer/PartsList")
	if parts_list:
		parts_list.visible = true
		for child in parts_list.get_children():
			child.queue_free()

		var index := 1
		for data in sm.inventory:
			var pname = data.part_name
			var is_installed = sm.is_part_installed(pname)

			var btn = Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			
			var prefix = ""
			if selected_part_name == pname:
				prefix = "> "
				
			var is_green = false
			if pname == "RAM_000":
				is_green = is_installed and replaced_ram_0
			elif pname == "RAM_001":
				is_green = is_installed and replaced_ram_1
			else:
				is_green = is_installed
				
			if is_installed:
				btn.text = "%s✓ %d. %s" % [prefix, index, _friendly_part_name(pname)]
			else:
				btn.text = "%s↑ %d. %s (Install)" % [prefix, index, _friendly_part_name(pname)]
				
			if selected_part_name == pname:
				btn.modulate = Color(1.0, 0.8, 0.2) # Glowing gold for selection
			elif is_green:
				btn.modulate = Color(0.4, 1.0, 0.6) # Green = successfully installed
			else:
				btn.modulate = Color(1.0, 0.4, 0.4) # Red = faulty/uninstalled
					
			btn.disabled = false
			btn.pressed.connect(func():
				if selected_part_name == pname:
					if not Global.is_mobile:
						_trigger_interact_selected_part()
				else:
					_select_part_for_diagnosis(pname)
			)
			parts_list.add_child(btn)
			index += 1

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		if selected_part_name == "":
			status_label.text = "Press [1-9] or click a component to select"
			status_label.modulate = Color.WHITE
		else:
			var is_installed = sm.is_part_installed(selected_part_name)
			if is_installed:
				var check = can_remove_part(selected_part_name)
				if check["allowed"]:
					status_label.text = "Press [E] to REMOVE %s" % _friendly_part_name(selected_part_name)
					status_label.modulate = Color(1.0, 0.4, 0.4) # Warning red
				else:
					status_label.text = "Cannot remove: %s" % check["reason"]
					status_label.modulate = Color(0.6, 0.6, 0.6) # Grayed out
			else:
				# Check install dependencies
				if selected_part_name == "CasePanel" and not has_replaced_ram:
					status_label.text = "Cannot install: Replace faulty RAM first"
					status_label.modulate = Color(0.6, 0.6, 0.6)
				else:
					var deps = []
					for data in sm.inventory:
						if data.part_name == selected_part_name:
							deps = data.required_dependencies
							break
					if sm.are_dependencies_met(deps):
						status_label.text = "Press [E] to INSTALL %s" % _friendly_part_name(selected_part_name)
						status_label.modulate = Color(0.4, 1.0, 0.6) # Positive green
					else:
						status_label.text = "Cannot install: Missing dependencies"
						status_label.modulate = Color(0.6, 0.6, 0.6)
	_adjust_list_height()

func _remove_ram_stick(ram_name: String) -> void:
	_remove_part_for_diagnosis(ram_name)

func _complete_active_quest() -> void:
	Global.active_simulator_quest = 0
	get_tree().create_timer(3.0).timeout.connect(func():
		if Global.active_simulator_quest == 0:
			hide_quest_elements()
	)

func _play_chime() -> void:
	var chime_sfx = load("res://Sounds/pickupitem.mp3")
	if chime_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = chime_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _setup_design_pcs() -> void:
		
	var pc_scene_path := "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
	var pc_scene = load(pc_scene_path)
	if not pc_scene:
		printerr("[Quest] Failed to load design PC model at: ", pc_scene_path)
		return
		
	# Store the original screen_material of the main workstation monitor
	var original_screen_mat = screen_material
		
	var pc_node_names = ["PC_1", "PC_2", "PC_3", "PC_4", "pc_5", "pc_6", "pc_7", "pc_8", "pc_1", "pc_2", "pc_3", "pc_4"]
	for node_name in pc_node_names:
		var parent_node = get_node_or_null(node_name)
		if parent_node:
			# Replace the untextured placeholder model (same as the other scenes); a PC that already
			# has its design model is left alone.
			if parent_node.get_node_or_null("DesignPCModel") != null:
				continue
			for old in parent_node.get_children():
				if old.name.begins_with("Sketchfab"):
					old.queue_free()
			var pc_instance = pc_scene.instantiate()
			pc_instance.name = "DesignPCModel"
			pc_instance.scale = Vector3(0.12, 0.12, 0.12)
			
			if node_name in ["pc_5", "pc_6", "pc_7", "pc_8"]:
				if parent_node.transform.basis.z.z < 0:
					pc_instance.rotation_degrees.y += 180.0
				
			# Apply textures programmatically to all submeshes
			_apply_textures(pc_instance)
			parent_node.add_child(pc_instance)
			print("[Quest] Instantiated design PC model in ", node_name)
			
	# Restore the main workstation monitor's screen_material reference
	screen_material = original_screen_mat

func _select_part_for_diagnosis(pname: String) -> void:
	selected_part_name = pname
	print("[Quest] Selected part for diagnosis: ", pname)
	update_hud()

func _trigger_interact_selected_part() -> void:
	if selected_part_name == "":
		return
		
	var sm = get_state_manager()
	if not sm:
		return
		
	var is_installed = sm.is_part_installed(selected_part_name)
	if is_installed:
		var check = can_remove_part(selected_part_name)
		if check["allowed"]:
			_remove_part_for_diagnosis(selected_part_name)
			
			update_hud()
	else:
		if Global.active_simulator_quest == 1:
			if (selected_part_name == "RAM_000" and not exchanged_ram_0) or (selected_part_name == "RAM_001" and not exchanged_ram_1):
				_show_dialogue("You cannot reinstall the faulty RAM module. You must exchange it at the model stand first.", "res://assets/QUEST 1/THINKING.png", "John")
				return
				
		# If they want to install CasePanel, we must verify that the RAM has been replaced first!
		if selected_part_name == "CasePanel" and not has_replaced_ram:
			_show_dialogue(
				"You cannot reinstall the side panel yet. You must first replace the faulty RAM stick and install the working one.",
				"res://assets/QUEST 1/THINKING.png", "John"
			)
			return
			
		var deps = []
		for data in sm.inventory:
			if data.part_name == selected_part_name:
				deps = data.required_dependencies
				break
		if sm.are_dependencies_met(deps):
			_reinstall_part_in_diagnosis(selected_part_name)
			
			# Reinstall of a RAM stick only counts as a successful replacement if it has been exchanged!
			if selected_part_name == "RAM_000" or selected_part_name == "RAM_001":
				if selected_part_name == "RAM_000":
					replaced_ram_0 = exchanged_ram_0
				elif selected_part_name == "RAM_001":
					replaced_ram_1 = exchanged_ram_1
				
				has_replaced_ram = replaced_ram_0 and replaced_ram_1
				ram_being_replaced = ""
				# NOTE: Do NOT clear the defective slot — the faulty RAM model should remain
				# visible there to show the player it has been removed and set aside.
				if replaced_ram_0 and replaced_ram_1:
					print("[Quest] Both RAM sticks have been successfully replaced with working ones!")
					_show_dialogue(
						"Great job! You've installed the working RAM stick. Now reinstall the side panel and press the power button to turn on the PC!",
						"res://assets/QUEST 1/HAPPY.png", "John"
					)
				elif replaced_ram_0 and not replaced_ram_1:
					_show_dialogue(
						"Now put the RAM 2 in the second slot.",
						"res://assets/QUEST 1/THINKING.png", "John"
					)
				elif replaced_ram_1 and not replaced_ram_0:
					_show_dialogue(
						"Now put the RAM 1 in the first slot.",
						"res://assets/QUEST 1/THINKING.png", "John"
					)
				else:
					print("[Quest] Faulty RAM un-exchanged stick was reinstalled.")
				
			update_hud()

func can_remove_part(pname: String) -> Dictionary:
	var sm = get_state_manager()
	if not sm:
		return {"allowed": false, "reason": "No State Manager"}
		
	# In Quest 1 specifically, only CasePanel, RAM_000, and RAM_001 can be removed!
	if pname != "CasePanel" and pname != "RAM_000" and pname != "RAM_001":
		return {"allowed": false, "reason": "This component is not faulty"}
		
	# 1. Before removing anything else, the CasePanel must be removed first!
	if pname != "CasePanel" and sm.is_part_installed("CasePanel"):
		return {"allowed": false, "reason": "Must remove CasePanel first"}
		
	return {"allowed": true, "reason": ""}

func _use_part_from_inventory(item_name: String) -> void:
	if Global.active_simulator_quest == 1:
		# If selecting RAM from inventory and using it, recognize it as a working replacement
		if item_name == "RAM_000":
			exchanged_ram_0 = true
			has_exchanged_ram = true
			if ITEM_DETAILS.has("RAM_000"):
				ITEM_DETAILS["RAM_000"]["name"] = "Ram 1 - Working Replacement"
				ITEM_DETAILS["RAM_000"]["description"] = "A brand new 8GB DDR4 RAM stick ready to be installed as a replacement for the faulty module."
				ITEM_DETAILS["RAM_000"]["causes"] = ["None. This component is brand new and fully functional."]
		elif item_name == "RAM_001":
			exchanged_ram_1 = true
			has_exchanged_ram = true
			if ITEM_DETAILS.has("RAM_001"):
				ITEM_DETAILS["RAM_001"]["name"] = "Ram 2 - Working Replacement"
				ITEM_DETAILS["RAM_001"]["description"] = "A brand new 8GB DDR4 RAM stick ready to be installed as a replacement for the faulty module."
				ITEM_DETAILS["RAM_001"]["causes"] = ["None. This component is brand new and fully functional."]
			
	print("[Quest] Using part from inventory: ", item_name)
	
	# 1. Close inventory
	_close_inventory()
	
	# 2. Make sure player is seated in assembly mode (only for non-USB parts!)
	if item_name != "USB Bootable Drive":
		if not is_assembly_mode:
			enter_assembly_mode()
		
	# 3. Auto-select the part slot in the HUD menu
	selected_part_name = item_name
	
	if item_name == "USB Bootable Drive":
		usb_quest_state = USBQuestState.HAS_USB
		Global.usb_quest_state = 1
		if usb_node:
			usb_node.visible = false
	
	# 4. Spawn the 3D draggable held component
	var sm = get_state_manager()
	if sm:
		var target_data = null
		for item in sm.inventory:
			if item.part_name == item_name:
				target_data = item
				break
		if target_data:
			_spawn_single_draggable(target_data)
			if item_name != "USB Bootable Drive":
				ram_being_replaced = item_name
				# Mark as exchanged just in case (redundant but safe)
				if Global.active_simulator_quest == 1 and (item_name == "RAM_000" or item_name == "RAM_001"):
					has_exchanged_ram = true
					if item_name == "RAM_000":
						exchanged_ram_0 = true
					elif item_name == "RAM_001":
						exchanged_ram_1 = true
			else:
				ram_being_replaced = ""
			print("[Quest] Spawning draggable for holding: ", item_name)
			
	update_hud()

func _on_part_snapped(part_name: String) -> void:
	super(part_name)
	if part_name == "RAM_000" or part_name == "RAM_001":
		if part_name == "RAM_000":
			replaced_ram_0 = exchanged_ram_0
		elif part_name == "RAM_001":
			replaced_ram_1 = exchanged_ram_1
			
		has_replaced_ram = replaced_ram_0 and replaced_ram_1
		ram_being_replaced = ""
		# NOTE: Do NOT clear the defective slot — the faulty RAM model should remain
		# visible there to show the player it has been removed and set aside.
		if replaced_ram_0 and replaced_ram_1:
			print("[Quest] Both RAM sticks snapped and successfully replaced with working ones!")
			_show_dialogue(
				"Great job! You've installed the working RAM stick. Now reinstall the side panel and press the power button to turn on the PC!",
				"res://assets/QUEST 1/HAPPY.png", "John"
			)
		elif replaced_ram_0 and not replaced_ram_1:
			_show_dialogue(
				"Now put the RAM 2 in the second slot.",
				"res://assets/QUEST 1/THINKING.png", "John"
			)
		elif replaced_ram_1 and not replaced_ram_0:
			_show_dialogue(
				"Now put the RAM 1 in the first slot.",
				"res://assets/QUEST 1/THINKING.png", "John"
			)
		else:
			print("[Quest] Faulty RAM un-exchanged stick was reinstalled via snap.")
	if selected_part_name == part_name:
		selected_part_name = ""
	_clear_held_draggable()
	update_hud()

func _clear_held_draggable() -> void:
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()

func _show_good_job_popup(is_post_quiz: bool = false) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if is_post_quiz:
		var status_panel = get_node_or_null("UI/StatusPanel")
		if status_panel:
			status_panel.hide()
	var popup_layer = CanvasLayer.new()
	popup_layer.name = "GoodJobPopup"
	popup_layer.layer = 100 # Draw on top of everything
	add_child(popup_layer)
	
	var root_ctrl = Control.new()
	root_ctrl.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ctrl.mouse_filter = Control.MOUSE_FILTER_STOP
	popup_layer.add_child(root_ctrl)
	
	# Translucent dark backdrop
	var bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.02, 0.03, 0.06, 0.85)
	bg.mouse_filter = Control.MOUSE_FILTER_STOP
	root_ctrl.add_child(bg)
	
	var center = CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_PASS
	root_ctrl.add_child(center)
	
	var panel = PanelContainer.new()
	panel.custom_minimum_size = Vector2(480, 320)
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.15, 0.95)
	style.border_width_left = 3
	style.border_width_top = 3
	style.border_width_right = 3
	style.border_width_bottom = 3
	style.border_color = Color(0.0, 1.0, 0.5, 0.9) # Glowing neon green
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	margin.add_child(vbox)
	
	if not is_post_quiz:
		_completed_quest_id = Global.active_simulator_quest
		
	var active_q = _completed_quest_id

	var title = Label.new()
	title.text = "Good Job"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.0, 1.0, 0.5))
	vbox.add_child(title)
	
	var subtitle = Label.new()
	if active_q == 2:
		subtitle.text = "You successfully reformatted and restored the PC!"
	else:
		subtitle.text = "You successfully diagnosed and repaired the PC!"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	vbox.add_child(subtitle)

	# Timer Evaluation Metric
	var elapsed_time = (Time.get_ticks_msec() / 1000.0) - Global.quest_start_time_global
	var minutes = int(elapsed_time) / 60
	var seconds = int(elapsed_time) % 60
	var time_str = "%02d:%02d" % [minutes, seconds]

	success_time_label = Label.new()
	success_time_label.text = "⏱️ Completion Time: " + time_str
	success_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	success_time_label.add_theme_font_size_override("font_size", 14)
	success_time_label.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	vbox.add_child(success_time_label)
	
	if not is_post_quiz:
		# EXP Status Label — shows sync status only (XP is earned via quiz)
		success_exp_label = Label.new()
		success_exp_label.text = "Syncing your progress..."
		success_exp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		success_exp_label.add_theme_font_size_override("font_size", 13)
		success_exp_label.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))
		vbox.add_child(success_exp_label)

		# Log quest completion timing to server (analytics only — XP comes from quiz)
		var quest_type_str = "quest 1" if (active_q == 1) else "quest 2"
		_log_exp_to_server(quest_type_str, elapsed_time)

	# Button Layout HBox
	var button_hbox = HBoxContainer.new()
	button_hbox.add_theme_constant_override("separation", 16)
	button_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(button_hbox)
	
	var btn_style = StyleBoxFlat.new()
	btn_style.bg_color = Color(0.12, 0.16, 0.24, 0.9)
	btn_style.border_width_left = 2
	btn_style.border_width_top = 2
	btn_style.border_width_right = 2
	btn_style.border_width_bottom = 2
	btn_style.border_color = Color(0.0, 0.85, 1.0, 0.6) # Tech cyan
	btn_style.corner_radius_top_left = 8
	btn_style.corner_radius_top_right = 8
	btn_style.corner_radius_bottom_left = 8
	btn_style.corner_radius_bottom_right = 8
	
	if not is_post_quiz:
		# Take Quiz Button
		var take_quiz_btn = Button.new()
		take_quiz_btn.text = "📝 Take Quiz"
		take_quiz_btn.custom_minimum_size = Vector2(140, 45)
		
		var quiz_btn_style = StyleBoxFlat.new()
		quiz_btn_style.bg_color = Color(0.08, 0.35, 0.2, 0.95) # Cyber green
		quiz_btn_style.border_width_left = 2
		quiz_btn_style.border_width_top = 2
		quiz_btn_style.border_width_right = 2
		quiz_btn_style.border_width_bottom = 2
		quiz_btn_style.border_color = Color(0.0, 1.0, 0.5, 0.9)
		quiz_btn_style.corner_radius_top_left = 8
		quiz_btn_style.corner_radius_top_right = 8
		quiz_btn_style.corner_radius_bottom_left = 8
		quiz_btn_style.corner_radius_bottom_right = 8
		
		take_quiz_btn.add_theme_stylebox_override("normal", quiz_btn_style)
		take_quiz_btn.add_theme_stylebox_override("hover", quiz_btn_style)
		take_quiz_btn.add_theme_font_size_override("font_size", 14)
		take_quiz_btn.add_theme_color_override("font_color", Color.WHITE)
		button_hbox.add_child(take_quiz_btn)
		take_quiz_btn.pressed.connect(func():
			Global.play_click()
			popup_layer.queue_free()
			
			var q_id = _completed_quest_id
			_cleanup_quest_state()
			
			var q_scene = load("res://scenes/quiz.tscn")
			if q_scene:
				var quiz_instance = q_scene.instantiate()
				add_child(quiz_instance)
				var mapped_quiz_id = 4 if q_id == 1 else (5 if q_id == 2 else q_id)
				quiz_instance.start_quiz(mapped_quiz_id)
				quiz_instance.quiz_closed.connect(func(_exp):
					quiz_instance.queue_free()
					_show_good_job_popup(true) # Show the post-quiz Good Job screen!
				)
		)
	else:
		# Return to Board Button
		var return_board_btn = Button.new()
		return_board_btn.text = "Quest Board"
		return_board_btn.custom_minimum_size = Vector2(130, 45)
		return_board_btn.add_theme_stylebox_override("normal", btn_style)
		return_board_btn.add_theme_stylebox_override("hover", btn_style)
		return_board_btn.add_theme_font_size_override("font_size", 14)
		return_board_btn.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
		button_hbox.add_child(return_board_btn)
		return_board_btn.pressed.connect(func():
			popup_layer.queue_free()
			_cleanup_quest_state()
			_return_player_to_quest_board()
		)
		
		# Return to Menu Button
		var return_menu_btn = Button.new()
		return_menu_btn.text = "Main Menu"
		return_menu_btn.custom_minimum_size = Vector2(130, 45)
		var exit_style = btn_style.duplicate() as StyleBoxFlat
		exit_style.border_color = Color(1.0, 0.4, 0.4, 0.8)
		return_menu_btn.add_theme_stylebox_override("normal", exit_style)
		return_menu_btn.add_theme_stylebox_override("hover", exit_style)
		return_menu_btn.add_theme_font_size_override("font_size", 14)
		return_menu_btn.add_theme_color_override("font_color", Color(1.0, 0.8, 0.8))
		button_hbox.add_child(return_menu_btn)
		return_menu_btn.pressed.connect(func():
			popup_layer.queue_free()
			_cleanup_quest_state()
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
			LoadingScreen.go(_menu_scene_path())
		)

func _log_exp_to_server(qt: String, time_s: float) -> void:
	# Queued and retried by QuizSyncManager; the reply comes back through activity_synced.
	if not QuizSyncManager.activity_synced.is_connected(_on_activity_synced):
		QuizSyncManager.activity_synced.connect(_on_activity_synced)
	QuizSyncManager.submit_activity(qt, time_s)


func _on_activity_synced(_qt: String, data: Dictionary) -> void:
	_apply_exp_reply(data)


func _on_exp_logged(_result: int, _code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	_apply_exp_reply(JSON.parse_string(body.get_string_from_utf8()))


func _apply_exp_reply(json: Variant) -> void:
	if json is Dictionary and json.get("success", false):
		# Silently update XP from server (user sees XP only in quiz result)
		Global.logged_in_xp = int(json.get("new_total_xp", Global.logged_in_xp))
		Global._save_auth()
		if success_exp_label and is_instance_valid(success_exp_label):
			success_exp_label.text = "✓ Progress synced!"
			success_exp_label.add_theme_color_override("font_color", Color(0.4, 0.8, 0.5))
		print("[EXP] Quest timing logged. XP: ", Global.logged_in_xp)
	else:
		if success_exp_label and is_instance_valid(success_exp_label):
			success_exp_label.text = ""  # hide on failure
			success_exp_label.visible = false

func _cleanup_quest_state() -> void:
	has_replaced_ram = false
	has_exchanged_ram = false
	exchanged_ram_0 = false
	exchanged_ram_1 = false
	replaced_ram_0 = false
	replaced_ram_1 = false
	q1_state = Quest1State.INTRO_FAULTY_RAM
	_clear_defective_ram_slot()
	ram_being_replaced = ""
	selected_part_name = ""
	waiting_to_approach_model = false
	Global.approached_quest_model = false
	if quest_model_stand:
		quest_model_stand.visible = false
	if quest_model_instance:
		quest_model_instance.queue_free()
		quest_model_instance = null
	
	Global.is_os_installed = false
	Global.is_pc_power_on = false
	Global.usb_quest_state = 0
	Global.bios_boot_device = "SSD 128GB"
	Global.player_name = ""
	Global.seen_blue_screen_loop = false
	Global.shown_sophie_usb_dialog = false
	Global.active_simulator_quest = 0
	
	if is_assembly_mode:
		exit_assembly_mode()
		
	hide_quest_elements()

func _return_player_to_quest_board() -> void:
	if board_instance and player_body:
		var teleport_node = get_node_or_null("Start Quest")
		if not teleport_node:
			teleport_node = board_instance.get_node_or_null("Start Quest")
			
		if teleport_node:
			player_body.global_position = teleport_node.global_position
			player_body.global_position.y = 7.1399336
			player_body.global_transform.basis = teleport_node.global_transform.basis
		else:
			var board_forward = -board_instance.global_transform.basis.z.normalized()
			player_body.global_position = board_instance.global_position + (board_forward * 2.0)
			player_body.global_position.y = 7.1399336
			
			var look_dir = (board_instance.global_position - player_body.global_position).normalized()
			player_body.rotation.y = atan2(-look_dir.x, -look_dir.z)
		
	_open_quest_board()

func _on_return_button_pressed() -> void:
	if is_assembly_mode:
		exit_assembly_mode()
	else:
		var target := _menu_scene_path()
		Global.reset_mode_states()
		LoadingScreen.go(target)

## Scene to return to from the quest. pc_quest.tscn was removed from the project, so the
## PC-quest map is only used if it exists again; otherwise go back to the mode selection.
func _menu_scene_path() -> String:
	const PC_QUEST_SCENE := "res://scenes/pc_quest.tscn"
	if Global.is_pc_quest_mode and ResourceLoader.exists(PC_QUEST_SCENE):
		return PC_QUEST_SCENE
	return "res://scenes/panoselectmodes.tscn"

func _exchange_faulty_ram(ram_name: String) -> void:
	has_exchanged_ram = true
	if ram_name == "RAM_000":
		exchanged_ram_0 = true
	elif ram_name == "RAM_001":
		exchanged_ram_1 = true
	
	# Play placing sound effect
	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	# Dynamically update details of RAM in ITEM_DETAILS to reflect it's now a working replacement!
	if ITEM_DETAILS.has(ram_name):
		ITEM_DETAILS[ram_name]["name"] = ram_name + " - Working Replacement"
		ITEM_DETAILS[ram_name]["description"] = "A brand new 8GB DDR4 RAM stick. Received as a replacement for the faulty module. Ready to be installed."
		ITEM_DETAILS[ram_name]["causes"] = ["None. This component is brand new and fully functional."]
		
	_show_dialogue(
		"You placed the faulty %s in the Defective Parts Slot and received a brand new working RAM module! Go back to the workstation and install it." % _friendly_part_name(ram_name),
		"res://assets/QUEST 1/THINKING.png", "John"
	)
	
	update_hud()

func _show_defective_ram_in_slot(ram_name: String) -> void:
	var target_slot_name = "DEFECTIVE PARTS SLOT" if ram_name == "RAM_000" else "DEFECTIVE PARTS SLOT 2"
	var slot_node = _get_slot_node(target_slot_name)
	if slot_node:
		if slot_node.get_child_count() == 0:
			var ram_scene = load("res://assets/TOOLS/Ram_1.glb")
			if ram_scene:
				var ram_instance = ram_scene.instantiate()
				slot_node.add_child(ram_instance)
				ram_instance.position = Vector3.ZERO
				ram_instance.rotation = Vector3.ZERO
				ram_instance.scale = Vector3(0.08, 0.08, 0.08)

func _clear_defective_ram_slot() -> void:
	is_near_slot_0 = false
	is_near_slot_1 = false
	_clear_slot_by_name("DEFECTIVE PARTS SLOT")
	_clear_slot_by_name("DEFECTIVE PARTS SLOT 2")

func _clear_slot_by_name(slot_name: String) -> void:
	var slot_node = _get_slot_node(slot_name)
	if slot_node:
		for child in slot_node.get_children():
			child.queue_free()

func _is_ram_in_slot(slot_name: String) -> bool:
	var slot_node = _get_slot_node(slot_name)
	if slot_node:
		return slot_node.get_child_count() > 0
	return false

func _setup_slot_detection_areas() -> void:
	var slot_0 = _get_slot_node("DEFECTIVE PARTS SLOT")
	var slot_1 = _get_slot_node("DEFECTIVE PARTS SLOT 2")
	
	if slot_0:
		slot_0_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 1.2
		col.shape = sphere
		slot_0_area.add_child(col)
		add_child(slot_0_area)
		slot_0_area.global_position = slot_0.global_position
		
		slot_0_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_slot_0 = true
		)
		slot_0_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_slot_0 = false
		)
		
	if slot_1:
		slot_1_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 1.2
		col.shape = sphere
		slot_1_area.add_child(col)
		add_child(slot_1_area)
		slot_1_area.global_position = slot_1.global_position
		
		slot_1_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_slot_1 = true
		)
		slot_1_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_slot_1 = false
		)

func _return_ram_to_motherboard(ram_name: String) -> void:
	if Global.active_simulator_quest == 1:
		return
	var sm = get_state_manager()
	if sm:
		if not sm.is_part_installed(ram_name):
			sm.register_installed_part(ram_name)
		
		var found_item = null
		for item in sm.inventory:
			if item.part_name == ram_name:
				found_item = item
				break
		if found_item:
			sm.remove_from_inventory(found_item)

	if parts_map.has(ram_name):
		parts_map[ram_name].visible = true
		var parent = parts_map[ram_name].get_parent()
		var snap_zone = parent.get_node_or_null("SnapZone_" + ram_name)
		if snap_zone:
			var col = snap_zone.get_node_or_null("CollisionShape3D")
			if col:
				col.disabled = false

	if ram_name == "RAM_000":
		_clear_slot_by_name("DEFECTIVE PARTS SLOT")
		is_near_slot_0 = false
	elif ram_name == "RAM_001":
		_clear_slot_by_name("DEFECTIVE PARTS SLOT 2")
		is_near_slot_1 = false
		
	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	_show_dialogue(
		"You returned the faulty %s to its motherboard slot in the PC." % _friendly_part_name(ram_name),
		"res://assets/QUEST 1/THINKING.png", "John"
	)
	
	update_hud()

func _update_quest_blinking_highlights() -> void:
	if Global.active_simulator_quest == 2:
		# USB Device: cyan glow when usb_quest_state == USBQuestState.NOT_STARTED
		var usb_pickup_active = (usb_quest_state == USBQuestState.NOT_STARTED)
		if usb_node:
			set_node_blink_glow(usb_node, usb_pickup_active, Color(0.0, 0.85, 1.0))
			
		# USB Port: amber glow when usb_quest_state == USBQuestState.HAS_USB
		var usb_insert_active = (usb_quest_state == USBQuestState.HAS_USB)
		if usb_insert_node:
			set_node_blink_glow(usb_insert_node, usb_insert_active, Color(1.0, 0.8, 0.0))
	else:
		# Disable glowing if not active quest 2
		if usb_node:
			set_node_blink_glow(usb_node, false)
		if usb_insert_node:
			set_node_blink_glow(usb_insert_node, false)


## Phones: the on-screen Interact button sends the "interact" action, not the E key these handlers
## were written for.
func _mobile_interact(event: InputEvent) -> bool:
	return _is_mobile() and event.is_action_pressed("interact") and not event.is_echo()
