# Scripts/quest.gd
extends "res://Scripts/pc_assembly.gd"

var board_instance: Node3D = null
var inventory_instance: Node3D = null

var is_near_board: bool = false
var is_near_inventory_board: bool = false

var board_area: Area3D = null
var inventory_area: Area3D = null

var _teacher_ui: CanvasLayer = null
var is_dialogue_active: bool = false

var can_remove_ram: bool = false
var pointed_ram_name: String = ""

var quest_board_ui: CanvasLayer = null
var inventory_ui: CanvasLayer = null

# Current speaker name shown in dialogue
var _speaker_name: String = "John"

# Helper: show teacher dialogue with a speaker name
func _show_dialogue(text: String, pose_path: String, speaker: String = "John") -> void:
	is_dialogue_active = true
	_speaker_name = speaker
	if _teacher_ui:
		if _teacher_ui.has_node("Control/DialogueBox/Margin/VBox/NameLabel"):
			_teacher_ui.get_node("Control/DialogueBox/Margin/VBox/NameLabel").text = speaker
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		_teacher_ui.display_message(text, pose_path)

const ITEM_DETAILS = {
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
		"name": "DDR4 RAM Stick (Slot 0) - Faulty",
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
		"name": "DDR4 RAM Stick (Slot 1) - Faulty",
		"image": "res://assets/IMAGE IN INVENTORY/RAM.png",
		"description": "An 8GB DDR4 RAM stick removed from the motherboard's second slot (Slot 1). Diagnosed as faulty, preventing POST boot and system power-on sequence.",
		"causes": [
			"Electrostatic discharge (ESD) damage during handling.",
			"Overheating due to poor chassis airflow.",
			"Manufacturing defect or component degradation over time.",
			"Incorrect voltage configuration in BIOS."
		]
	}
}

func _ready() -> void:
	# 1. Clear any active states for a fresh simulation run on load
	Global.is_simulator_mode = true
	Global.is_tutorial_mode = false
	
	if Global.active_simulator_quest == 2 and Global.is_os_installed:
		# Don't reset states on returning from monitor for Quest 2 completion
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
	
	# 3. Instantiate the Teacher UI overlay
	var ui_scene = load("res://scenes/tutorial_teacher_ui.tscn")
	if ui_scene:
		_teacher_ui = ui_scene.instantiate()
		add_child(_teacher_ui)
		_teacher_ui.dialogue_advanced.connect(_on_dialogue_advanced)
		print("[Quest] Teacher UI overlay initialized.")
	else:
		printerr("[Quest] Failed to load teacher UI scene!")
		
	# 4. Hide default simulator components initially
	hide_quest_elements()
	
	# 5. Spawn 3D Board and 3D Inventory
	_spawn_3d_boards()
	
	# 6. Check if we are returning from a completed Quest 2
	if Global.active_simulator_quest == 2 and Global.is_os_installed:
		get_tree().create_timer(1.0).timeout.connect(func():
			show_quest_elements()
			_show_dialogue(
				"Incredible work! You successfully recovered the workstation from the Blue Screen. The OS has been reinstalled from the USB drive and the system is fully operational again. Quest 2 complete!",
				"res://assets/QUEST 2/HAPPY.png", "Marie"
			)
			_complete_active_quest()
		)

	# 7. Add persistent Inventory button to HUD
	call_deferred("_add_inventory_hud_button")

func _spawn_3d_boards() -> void:
	# Board.glb spawn
	var board_scene = load("res://assets/BOARD.glb")
	if board_scene:
		board_instance = board_scene.instantiate()
		board_instance.position = Vector3(-2.15, 5.6, 15.0)
		board_instance.rotation_degrees = Vector3(0, 180, 0)
		add_child(board_instance)
		print("[Quest] Spawned BOARD.glb at ", board_instance.position)
		
		# Create detection Area3D
		board_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.0
		col.shape = sphere
		board_area.add_child(col)
		add_child(board_area)
		board_area.position = board_instance.position
		
		board_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_board = true
		)
		board_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_board = false
		)
	else:
		printerr("[Quest] Failed to load BOARD.glb")
		
	# Inventory.glb spawn
	var inv_scene = load("res://assets/Inventory.glb")
	if inv_scene:
		inventory_instance = inv_scene.instantiate()
		inventory_instance.position = Vector3(-5.0, 5.6, 15.0)
		inventory_instance.rotation_degrees = Vector3(0, 180, 0)
		add_child(inventory_instance)
		print("[Quest] Spawned Inventory.glb at ", inventory_instance.position)
		
		# Create detection Area3D
		inventory_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.0
		col.shape = sphere
		inventory_area.add_child(col)
		add_child(inventory_area)
		inventory_area.position = inventory_instance.position
		
		inventory_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_inventory_board = true
		)
		inventory_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_inventory_board = false
		)
	else:
		printerr("[Quest] Failed to load Inventory.glb")

func hide_quest_elements() -> void:
	$AssemblyArea.visible = false
	$"hay cher".visible = false
	$rj45.visible = false
	$cables.visible = false
	$rj46.visible = false
	$Router.visible = false
	if has_node("CRIMPING_TOOL"):
		get_node("CRIMPING_TOOL").visible = false
	if has_node("rj45 socket"):
		get_node("rj45 socket").visible = false
	if has_node("WIRES"):
		get_node("WIRES").visible = false

func _add_inventory_hud_button() -> void:
	var ui = get_node_or_null("UI")
	if not ui:
		return
	if ui.has_node("InventoryBtn"):
		return
	var btn = Button.new()
	btn.name = "InventoryBtn"
	btn.text = "[I] Inventory"
	btn.focus_mode = Control.FOCUS_NONE
	# Style: translucent dark pill button
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.1, 0.18, 0.85)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.6, 1.0, 0.8)
	style.corner_radius_top_left = 10
	style.corner_radius_top_right = 10
	style.corner_radius_bottom_left = 10
	style.corner_radius_bottom_right = 10
	btn.add_theme_stylebox_override("normal", style)
	btn.add_theme_stylebox_override("hover", style)
	var pressed_style = style.duplicate() as StyleBoxFlat
	pressed_style.bg_color = Color(0.1, 0.3, 0.7, 0.95)
	btn.add_theme_stylebox_override("pressed", pressed_style)
	btn.add_theme_color_override("font_color", Color(0.7, 0.9, 1.0))
	btn.add_theme_font_size_override("font_size", 15)
	# Position top-right
	btn.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	btn.offset_left = -130
	btn.offset_right = -10
	btn.offset_top = 10
	btn.offset_bottom = 42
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
	$Router.visible = false
	if has_node("CRIMPING_TOOL"):
		get_node("CRIMPING_TOOL").visible = false
	if has_node("rj45 socket"):
		get_node("rj45 socket").visible = false
	if has_node("WIRES"):
		get_node("WIRES").visible = false

func _physics_process(delta: float) -> void:
	if is_dialogue_active or quest_board_ui or inventory_ui:
		# Block player movement completely while UI/Dialog is open
		return
	
	super(delta)
	
	# Overwrite status label text depending on our active state
	var status_lbl = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_lbl:
		if is_near_board and Global.active_simulator_quest == 0:
			status_lbl.text = "Press [E] to open the Quest Board"
			status_lbl.modulate = Color(1.0, 0.8, 0.2)
		elif is_near_inventory_board:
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
			else:
				status_lbl.text = "Approach the chair to diagnose the PC"
				status_lbl.modulate = Color.WHITE
		elif Global.active_simulator_quest == 2:
			if is_near_monitor and Global.is_pc_power_on:
				status_lbl.text = "Press E to sit down and use monitor"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif is_near_power_button:
				status_lbl.text = "Press E to turn on PC"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif usb_quest_state == USBQuestState.NOT_STARTED and is_near_usb:
				status_lbl.text = "Press E to pick up recovery USB"
				status_lbl.modulate = Color(0.3, 0.8, 1.0)
			elif usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
				status_lbl.text = "Press E to insert recovery USB"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			elif is_near_chair:
				status_lbl.text = "Press [E] to Sit Down and Assemble PC"
				status_lbl.modulate = Color(1.0, 0.8, 0.2)
			else:
				status_lbl.text = "Approach the workstation"
				status_lbl.modulate = Color.WHITE

func _process(delta: float) -> void:
	if is_dialogue_active or quest_board_ui or inventory_ui:
		return
		
	super(delta)
	
	# In Quest 1 assembly mode: raycast detects installed parts (any part, not just RAM)
	if is_assembly_mode and Global.active_simulator_quest == 1:
		var camera = player_camera
		var status_lbl = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if camera and status_lbl:
			var center_pos = get_viewport().size / 2.0
			var ray_origin = camera.project_ray_origin(center_pos)
			var ray_dir = camera.project_ray_normal(center_pos)
			var space_state = camera.get_world_3d().direct_space_state
			var query = PhysicsRayQueryParameters3D.create(ray_origin, ray_origin + (ray_dir * 5.0))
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
		
	# Toggle inventory UI via I or Tab key
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_I or event.keycode == KEY_TAB:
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
		
	# Any installed part removal key handler in Quest 1 diagnosis mode
	if is_assembly_mode and Global.active_simulator_quest == 1 and can_remove_ram and pointed_ram_name != "":
		if event.is_action_pressed("interact") or (event is InputEventKey and event.pressed and event.keycode == KEY_E):
			get_viewport().set_input_as_handled()
			_remove_part_for_diagnosis(pointed_ram_name)
			return
			
	# Interact key (E) handler for physical boards
	if event is InputEventKey and event.pressed and event.keycode == KEY_E:
		if is_near_board and Global.active_simulator_quest == 0:
			get_viewport().set_input_as_handled()
			_open_quest_board()
			return
		elif is_near_inventory_board:
			get_viewport().set_input_as_handled()
			_open_inventory()
			return
			
	super(event)

func _handle_interact() -> void:
	if is_near_board and Global.active_simulator_quest == 0:
		_open_quest_board()
		return
	elif is_near_inventory_board:
		_open_inventory()
		return
		
	# Handle USB pickup in Quest 2 specifically to add it to inventory
	if Global.active_simulator_quest == 2 and usb_quest_state == USBQuestState.NOT_STARTED and is_near_usb:
		super()
		var sm = get_state_manager()
		if sm:
			var data = PCComponentData.new()
			data.part_name = "USB Bootable Drive"
			data.part_type = "USB"
			sm.add_to_inventory(data)
		return
		
	# Handle USB insertion in Quest 2 specifically to remove it from inventory
	if Global.active_simulator_quest == 2 and usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
		super()
		var sm = get_state_manager()
		if sm:
			for item in sm.inventory:
				if item.part_name == "USB Bootable Drive":
					sm.remove_from_inventory(item)
					break
		return
		
	super()

func _press_power_button() -> void:
	if Global.active_simulator_quest == 1:
		var sm = get_state_manager()
		# PC refuses to turn on if CasePanel is installed (sealed PC, need to open/diagnose first)
		# OR if both RAM sticks are still installed (hardware fault)
		if sm and sm.is_part_installed("RAM_000") and sm.is_part_installed("RAM_001"):
			var click_sfx = load("res://Sounds/placing.mp3")
			if click_sfx:
				var ap = AudioStreamPlayer.new()
				ap.stream = click_sfx
				add_child(ap)
				ap.play()
				ap.finished.connect(ap.queue_free)
			
			_show_dialogue(
				"The power button clicks, but nothing starts. No fan spin, no LED, no POST beep. This hardware malfunction is stopping the PC from booting. Sit down at the desk and use the Parts List to remove components and find the faulty part.",
				"res://assets/QUEST 1/PROBLEM.png", "John"
			)
			return
		elif sm and not sm.is_part_installed("RAM_000") or (sm and not sm.is_part_installed("RAM_001")):
			# One RAM removed — power on works! Quest complete
			super()
			get_tree().create_timer(0.6).timeout.connect(func():
				_show_dialogue(
					"It works! Removing that RAM stick fixed the POST failure. The system is now booting normally. Excellent diagnosis work!",
					"res://assets/QUEST 1/HAPPY.png", "John"
				)
				_complete_active_quest()
			)
			return
	super()

func _on_dialogue_advanced() -> void:
	is_dialogue_active = false
	if _teacher_ui:
		_teacher_ui.show_ui(false)
	if not quest_board_ui and not inventory_ui:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _open_quest_board() -> void:
	if quest_board_ui:
		return
		
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	quest_board_ui = CanvasLayer.new()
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
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _open_inventory() -> void:
	if inventory_ui:
		return
		
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	inventory_ui = CanvasLayer.new()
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
	
	# Populate items from StateManager inventory
	var sm = get_state_manager()
	var inventory_items = sm.inventory if sm else []
	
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
			btn.text = item.part_name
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
	var texture_rect = TextureRect.new()
	texture_rect.custom_minimum_size = Vector2(180, 180)
	# FIT_WIDTH_PROPORTIONAL expands into available space without collapsing
	texture_rect.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
	texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var img_path: String = details["image"]
	if ResourceLoader.exists(img_path):
		var tex = load(img_path)
		if tex:
			texture_rect.texture = tex
	main_hbox.add_child(texture_rect)
	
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


func _close_inventory() -> void:
	if inventory_ui:
		inventory_ui.queue_free()
		inventory_ui = null
	if not is_dialogue_active and not quest_board_ui:
		Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _start_quest(quest_id: int) -> void:
	_close_quest_board()
	
	Global.active_simulator_quest = quest_id
	Global.is_os_installed = false
	Global.is_pc_power_on = false
	
	var sm = get_state_manager()
	if sm:
		sm.installed_parts.clear()
		sm.inventory.clear()
		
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
		_play_chime()
		
		_show_dialogue(
			"Hey! This workstation is fully assembled but won't power on at all. Sit down at the desk and try the power button. Then use the Parts List on the left to remove and test individual components.",
			"res://assets/QUEST 1/THINKING.png", "John"
		)
		
	elif quest_id == 2:
		if sm:
			sm.installed_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"] as Array[String]
			
		Global.is_pc_power_on = true
		
		show_quest_elements()
		
		for pname in parts_map:
			parts_map[pname].visible = true
			
		_set_pc_power_visuals(true)
		
		if usb_node:
			usb_node.visible = true
			usb_quest_state = USBQuestState.NOT_STARTED
			Global.usb_quest_state = 0
			_setup_usb_detection_area()
			
		_play_chime()
		
		_show_dialogue(
			"This workstation keeps crashing with a Blue Screen of Death! The OS is corrupted beyond repair. We need to do a clean reinstall. Look for the recovery USB drive on the desk and use it to boot and restore the system.",
			"res://assets/QUEST 2/PROBLEM.png", "Marie"
		)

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

	var parts_list = get_node_or_null("UI/Crosshair/PartsList")
	if parts_list:
		parts_list.visible = true
		for child in parts_list.get_children():
			child.queue_free()

		for data in sm.inventory:
			var pname = data.part_name
			var is_installed = sm.is_part_installed(pname)

			var btn = Button.new()
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			if is_installed:
				btn.text = "✓ %s" % pname
				btn.modulate = Color(1.0, 0.4, 0.4) # Red = removable
				btn.disabled = false
				btn.pressed.connect(func():
					_remove_part_for_diagnosis(pname)
				)
			else:
				btn.text = "↑ %s (Install)" % pname
				btn.modulate = Color(0.4, 1.0, 0.6) # Green = installable
				btn.disabled = false
				btn.pressed.connect(func():
					_reinstall_part_in_diagnosis(pname)
				)
			parts_list.add_child(btn)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		var removed = []
		for data in sm.inventory:
			if not sm.is_part_installed(data.part_name):
				removed.append(data.part_name)
		if removed.is_empty():
			status_label.text = "All parts installed — try powering on"
			status_label.modulate = Color(0.6, 0.8, 1.0)
		else:
			status_label.text = "Removed: %s — try power on or reinstall" % ", ".join(removed)
			status_label.modulate = Color(1.0, 0.7, 0.3)

func _remove_ram_stick(ram_name: String) -> void:
	_remove_part_for_diagnosis(ram_name)

	_show_dialogue(
		"You removed the %s. Try pressing the power button now to see if the system boots!" % ram_name,
		"res://assets/QUEST 1/THINKING.png", "John"
	)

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
