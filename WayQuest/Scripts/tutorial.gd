# Scripts/tutorial.gd
extends "res://Scripts/pc_assembly.gd"

const InputPrompts := preload("res://Scripts/ui/InputPrompts.gd")

# Backup data dictionaries
var backup_global: Dictionary = {}
var backup_asm_mgr: Dictionary = {}

# Teacher UI Reference
var _teacher_ui: CanvasLayer = null
var is_dialogue_active: bool = false
var _skip_assembly_btn: Button = null
var is_sitting_animation_completed: bool = false

## The whole parts lecture at Chair 3, from the intro to the outro.
const LECTURE_STEPS := [
	Step.EXPLAIN_INTRO,
	Step.EXPLAIN_MOTHERBOARD,
	Step.EXPLAIN_MOTHERBOARD_CPU,
	Step.EXPLAIN_MOTHERBOARD_RAM,
	Step.EXPLAIN_MOTHERBOARD_VGA,
	Step.EXPLAIN_MOTHERBOARD_USB,
	Step.EXPLAIN_MOTHERBOARD_LAN,
	Step.EXPLAIN_MOTHERBOARD_SATA,
	Step.EXPLAIN_MOTHERBOARD_24PIN,
	Step.EXPLAIN_CPU,
	Step.EXPLAIN_COOLER,
	Step.EXPLAIN_RAM,
	Step.EXPLAIN_PSU,
	Step.EXPLAIN_SSD,
	Step.EXPLAIN_HDD,
	Step.EXPLAIN_PANEL,
	Step.EXPLAIN_UPS,
	Step.EXPLAIN_OUTRO,
]
## Lecture steps that show a part the player can drag to rotate: a click only advances the dialogue
## when it lands on the dialogue box, and the camera keeps the part in view. (The motherboard
## close-ups frame themselves and do not allow dragging, so they are not in this list.)
const SHOWCASE_STEPS := [
	Step.EXPLAIN_MOTHERBOARD, Step.EXPLAIN_CPU, Step.EXPLAIN_COOLER,
	Step.EXPLAIN_RAM, Step.EXPLAIN_PSU, Step.EXPLAIN_SSD,
	Step.EXPLAIN_HDD, Step.EXPLAIN_PANEL,
]
var is_animating_transition: bool = false

enum Step {
	INTRO_APPROACH_TEACHER,
	INTRO_WELCOME,
	INTRO_GOALS,
	WALK_TO_CHAIR3,
	EXPLAIN_INTRO,
	EXPLAIN_MOTHERBOARD,
	EXPLAIN_MOTHERBOARD_CPU,
	EXPLAIN_MOTHERBOARD_RAM,
	EXPLAIN_MOTHERBOARD_VGA,
	EXPLAIN_MOTHERBOARD_USB,
	EXPLAIN_MOTHERBOARD_LAN,
	EXPLAIN_MOTHERBOARD_SATA,
	EXPLAIN_MOTHERBOARD_24PIN,
	EXPLAIN_CPU,
	EXPLAIN_COOLER,
	EXPLAIN_RAM,
	EXPLAIN_PSU,
	EXPLAIN_SSD,
	EXPLAIN_HDD,
	EXPLAIN_PANEL,
	EXPLAIN_UPS,
	EXPLAIN_OUTRO,
	WALK_TO_ASSEMBLY,
	ASSEMBLY_WELCOME,
	ASSEMBLY_MOTHERBOARD,
	ASSEMBLY_CPU,
	ASSEMBLY_COOLER,
	ASSEMBLY_RAM,
	ASSEMBLY_PSU,
	ASSEMBLY_STORAGE,
	ASSEMBLY_PANEL,
	ASSEMBLY_COMPLETE,
	ASSEMBLY_STANDUP,
	INTRO_WALK_CRIMP,
	CRIMPING_CHOOSE_TYPE,
	CRIMPING_EXPLAIN_TYPE,
	CRIMPING_T568A_ORDER,
	CRIMPING_T568B_ORDER,
	CRIMPING_FAIL,
	CRIMPING_USE_TESTER,
	CRIMPING_PLUG_TESTER,
	CRIMPING_TESTER_TURN_ON,
	CRIMPING_SUCCESS,
	CRIMPING_PICKUP_CABLE,
	CONNECT_ETHERNET_ROUTER,
	CONNECT_ETHERNET_PC,
	PICKUP_USB,
	INSERT_USB,
	TURN_ON_UPS,
	PRESS_POWER,
	GO_TO_MONITOR,
	OS_INSTALLING, # Handled when they go to monitor
	OS_COMPLETED,  # Returning from monitor
	OUTRO_CONGRATS
}

# Component presentation variables
var floating_part: Node3D = null
var floating_time: float = 0.0
var base_floating_pos: Vector3 = Vector3.ZERO
var is_dragging_part: bool = false
var saved_explain_step: Step = Step.EXPLAIN_INTRO
var rotation_blend_progress: float = 1.0
var spawn_start_quat: Quaternion = Quaternion.IDENTITY
var spawn_target_quat: Quaternion = Quaternion.IDENTITY
var is_blending_rotation: bool = false

# Interactive motherboard presentation variables
var is_motherboard_detail_active: bool = false
var target_detail_rotation: Quaternion = Quaternion.IDENTITY
var is_rotating_to_detail: bool = false
var detail_rotation_progress: float = 0.0
var active_highlight_nodes: Array[Node3D] = []
var active_highlight_color: Color = Color.WHITE

# 3D Teacher & Path Guide variables
## Use the animated low-poly Sophie instead of the static teacher model.
@export var use_animated_teacher: bool = true
var teacher_3d: Node3D = null
var is_near_teacher: bool = false
var teacher_area: Area3D = null
var was_crimping_failed: bool = false

var path_dots: Array[MeshInstance3D] = []
var path_target: Vector3 = Vector3.ZERO
var path_active: bool = false
var path_flow_offset: float = 0.0

var current_step: Step = Step.INTRO_APPROACH_TEACHER
var saved_crimping_step: Step = Step.INTRO_WALK_CRIMP
var saved_assembly_step: Step = Step.WALK_TO_ASSEMBLY

func _ready() -> void:
	if not Global.is_tutorial_mode:
		# 1. Back up Global and AssemblyStateManager data to protect player's main game progress
		_backup_player_state()
		
		# 2. Reset states for a fresh tutorial run
		_reset_tutorial_state()
		
		# Set tutorial flag
		Global.is_tutorial_mode = true
		Global.tutorial_step = Step.INTRO_APPROACH_TEACHER
	
	current_step = Global.tutorial_step as Step
	
	# 3. Call base class initialization to build the room, case, collisions, inventory, etc.
	super()
	
	var chairs3 = find_child("CHAIRS_3", true, false)
	if chairs3:
		_adjust_chair_collisions(chairs3)
	

	
	# Connect tutorial selection menu choice signal
	cable_type_chosen_in_tutorial.connect(_on_cable_type_chosen_in_tutorial)
	
	# Hide default StatusPanel and inventory UI buttons to keep tutorial HUD clean
	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.visible = false
		
	var inv_btn = get_node_or_null("UI/InventoryButton")
	if not inv_btn: inv_btn = get_node_or_null("UI/InventoryBtn")
	if inv_btn:
		inv_btn.visible = false
	
	# Skip to Assembly button for component lectures
	var ui_root = get_node_or_null("UI")
	if ui_root:
		_skip_assembly_btn = Button.new()
		_skip_assembly_btn.name = "SkipToAssemblyBtn"
		_skip_assembly_btn.text = "Skip to Assembly ⏭"
		_skip_assembly_btn.anchor_left = 1.0
		_skip_assembly_btn.anchor_right = 1.0
		# Left of the Pause button (65 px wide, 24 px from the right edge): it sat on top of it.
		_skip_assembly_btn.offset_left = -296
		_skip_assembly_btn.offset_right = -104
		_skip_assembly_btn.offset_top = 30
		_skip_assembly_btn.offset_bottom = 74
		_skip_assembly_btn.focus_mode = Control.FOCUS_NONE
		UITheme.button(_skip_assembly_btn, &"secondary", 14)
		_skip_assembly_btn.visible = false
		_skip_assembly_btn.pressed.connect(func():
			Global.play_click()
			_skip_to_assembly()
		)
		ui_root.add_child(_skip_assembly_btn)

	# 4. Instantiate the Teacher UI overlay
	var ui_scene = load("res://scenes/tutorial_teacher_ui.tscn")
	if ui_scene:
		_teacher_ui = ui_scene.instantiate()
		add_child(_teacher_ui)
		_teacher_ui.dialogue_advanced.connect(_on_dialogue_advanced)
		print("[Tutorial] Teacher UI overlay initialized.")
	else:
		printerr("[Tutorial] Failed to load teacher UI scene!")
		
	# 5. Start the tutorial intro sequence after a short delay
	get_tree().create_timer(0.5).timeout.connect(func():
		if is_inside_tree():
			_spawn_3d_teacher()
			if Global.is_os_installed:
				_start_step(Step.OS_COMPLETED)
			else:
				_start_step(current_step)
	)

func _on_cable_type_chosen_in_tutorial() -> void:
	_start_step(Step.CRIMPING_EXPLAIN_TYPE)

func _backup_player_state() -> void:
	# Global variables
	Global.tutorial_backup_global = {
		"is_rj45_crimped": Global.is_rj45_crimped,
		"rj45_cable_built": Global.rj45_cable_built,
		"rj45_cable_sequence": Global.rj45_cable_sequence.duplicate(),
		"rj45_cable_correct": Global.rj45_cable_correct,
		"rj45_cable_tested": Global.rj45_cable_tested,
		"pc_ethernet_connected": Global.pc_ethernet_connected,
		"is_network_wired": Global.is_network_wired,
		"is_pc_power_on": Global.is_pc_power_on,
		"usb_quest_state": Global.usb_quest_state,
		"is_os_installed": Global.is_os_installed,
		"os_installed_disk": Global.os_installed_disk,
		"player_name": Global.player_name,
		"bios_boot_device": Global.bios_boot_device
	}
	
	# AssemblyStateManager autoload state
	var asm_mgr = get_state_manager()
	if asm_mgr:
		Global.tutorial_backup_asm_mgr = {
			"inventory": asm_mgr.inventory.duplicate(),
			"installed_parts": asm_mgr.installed_parts.duplicate()
		}
	print("[Tutorial] Backup of player state complete.")

func _restore_player_state() -> void:
	# Restore Global variables
	for key in Global.tutorial_backup_global:
		Global.set(key, Global.tutorial_backup_global[key])
		
	# Restore AssemblyStateManager variables
	var asm_mgr = get_state_manager()
	if asm_mgr:
		asm_mgr.inventory = Global.tutorial_backup_asm_mgr.get("inventory", [])
		asm_mgr.installed_parts = Global.tutorial_backup_asm_mgr.get("installed_parts", [] as Array[String])
	
	Global.is_tutorial_mode = false
	print("[Tutorial] Player state successfully restored.")

func _reset_tutorial_state() -> void:
	# Reset Global states
	Global.is_rj45_crimped = false
	Global.rj45_cable_built = false
	Global.rj45_cable_sequence = [-1, -1, -1, -1, -1, -1, -1, -1]
	Global.rj45_cable_correct = false
	Global.rj45_cable_tested = false
	Global.pc_ethernet_connected = false
	Global.is_network_wired = false
	Global.is_pc_power_on = false
	ups_main_power_on = false
	Global.usb_quest_state = 0
	Global.is_os_installed = false
	Global.os_installed_disk = ""
	Global.player_name = ""
	Global.bios_boot_device = "SSD 128GB"
	saved_crimping_step = Step.INTRO_WALK_CRIMP
	saved_assembly_step = Step.WALK_TO_ASSEMBLY
	
	# Reset AssemblyStateManager
	var asm_mgr = get_state_manager()
	if asm_mgr:
		asm_mgr.installed_parts.clear()
		asm_mgr.inventory.clear()
	
	# If OS was completed, reset the signal connection
	if Global.is_connected("os_installed_completed", _on_os_installed_completed):
		Global.os_installed_completed.disconnect(_on_os_installed_completed)

# --- OVERRIDES FOR PLAYER BLOCKING & DIALOG ADVANCEMENT ---

func _input(event: InputEvent) -> void:
	if is_animating_transition:
		var vp = get_viewport()
		if vp: vp.set_input_as_handled()
		return

	# If the exit popup is shown, ensure the mouse is visible and do not capture it or propagate inputs
	if has_node("TutorialExitPopupLayer"):
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		return

	# Part rotation logic in presentation mode
	if floating_part and is_instance_valid(floating_part) and not is_animating_transition:
		if is_motherboard_detail_active:
			is_dragging_part = false
		else:
			if event is InputEventMouseButton:
				if event.button_index == MOUSE_BUTTON_LEFT:
					is_dragging_part = event.pressed
			elif event is InputEventScreenTouch:
				is_dragging_part = event.pressed
			elif event is InputEventMouseMotion and is_dragging_part:
				var rot_speed = 0.007
				var camera = player_camera
				if camera:
					var cam_up = camera.global_transform.basis.y.normalized()
					var cam_right = camera.global_transform.basis.x.normalized()
					floating_part.rotate(cam_up, event.relative.x * rot_speed)
					floating_part.rotate(cam_right, event.relative.y * rot_speed)
			elif event is InputEventScreenDrag:
				var rot_speed = 0.007
				var camera = player_camera
				if camera:
					var cam_up = camera.global_transform.basis.y.normalized()
					var cam_right = camera.global_transform.basis.x.normalized()
					floating_part.rotate(cam_up, event.relative.x * rot_speed)
					floating_part.rotate(cam_right, event.relative.y * rot_speed)

	# If player is in assembly or crimping mode, pressing E stands up immediately, no questions asked
	if _is_interact_press(event):
		if is_assembly_mode:
			exit_assembly_mode()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return
		elif is_crimping_mode:
			exit_crimping_mode()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return
		elif is_chairs3_mode:
			exit_chairs3_mode()
			_cleanup_floating_part() # Clean up floating part on standup
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return

	# If we are in the color-coding steps and dialogue is dismissed (is_dialogue_active is false),
	# allow manual advance via Enter/Space (ui_accept)
	if not is_dialogue_active and (current_step == Step.CRIMPING_T568A_ORDER or current_step == Step.CRIMPING_T568B_ORDER):
		if event.is_action_pressed("ui_accept"):
			if current_step == Step.CRIMPING_T568A_ORDER:
				_start_step(Step.CRIMPING_T568B_ORDER)
			else:
				_start_step(Step.CRIMPING_USE_TESTER)
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return

	if is_dialogue_active:
		if event.is_action_pressed("ui_cancel"):
			open_pause_menu()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return
		# When the cable selection menu is showing, let mouse/touch events pass through
		# to the cable selection card UI instead of consuming them for dialogue advancement
		if current_step == Step.CRIMPING_CHOOSE_TYPE:
			if event is InputEventMouseButton or event is InputEventScreenTouch:
				super(event)
				return
				
		# Tab skips the rest of the lecture on any lecture step, not only the ones showing a part
		if _can_skip_lecture() and event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
			_skip_to_assembly()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return

		var is_explain_step = current_step in SHOWCASE_STEPS

		if is_explain_step:
			if is_animating_transition:
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return
				
			var should_advance = false
			if event.is_action_pressed("ui_accept") or _is_interact_press(event):
				should_advance = true
			elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				if _teacher_ui and _teacher_ui.has_node("Control/DialogueBox"):
					var db = _teacher_ui.get_node("Control/DialogueBox") as Control
					if db and db.get_global_rect().has_point(event.position):
						should_advance = true
						
			if should_advance:
				if _teacher_ui:
					var vp = get_viewport()
					if vp: vp.set_input_as_handled()
					_teacher_ui.advance()
			return
		
		# Accept input to advance dialogue (Space, Enter, Left Click, Screen Touch, or E key)
		if event.is_action_pressed("ui_accept") or \
		   (event is InputEventScreenTouch and event.pressed) or \
		   (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or \
		   _is_interact_press(event):
			
			# If they press E near Chair 3, Assembly Chair, RJ45 desk, or looking at interactive server room target:
			if _is_interact_press(event):
				if hovered_server_button != "":
					if _handle_server_room_click():
						var vp = get_viewport()
						if vp: vp.set_input_as_handled()
						return
				if is_near_chairs3:
					if current_step == Step.INTRO_WELCOME or current_step == Step.INTRO_GOALS:
						_start_step(Step.WALK_TO_CHAIR3)
					enter_chairs3_mode()
					var vp = get_viewport()
					if vp: vp.set_input_as_handled()
					return
				elif is_near_chair:
					enter_assembly_mode()
					var vp = get_viewport()
					if vp: vp.set_input_as_handled()
					return
				elif is_near_rj45 and is_looking_at_rj45 and not Global.is_rj45_crimped:
					enter_crimping_mode()
					var vp = get_viewport()
					if vp: vp.set_input_as_handled()
					return
			
			if _teacher_ui:
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				_teacher_ui.advance()
		# Block other interactive inputs
		return
		
	if is_chairs3_mode:
		if event is InputEventMouseMotion or event is InputEventScreenDrag:
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return

	# Handle standard input
	super(event)

func _physics_process(delta: float) -> void:
	if has_node("TutorialExitPopupLayer"):
		return
		
	if is_dialogue_active:
		if is_chairs3_mode or is_assembly_mode or is_crimping_mode:
			return
		# Block player movement, but still apply gravity if falling
		if not player_body.is_on_floor():
			player_body.velocity.y -= 9.8 * delta
			player_body.move_and_slide()
		return
		
	# Handle standard physics movement
	super(delta)
	
	# Override status label for teacher interaction or current step objective
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		if is_near_chairs3 and current_step == Step.WALK_TO_CHAIR3:
			status_label.text = InputPrompts.adapt("Press [E] to Sit Down and view PC Parts Info")
			status_label.modulate = Color(0.0, 0.9, 1.0)
		elif is_near_teacher and current_step == Step.INTRO_APPROACH_TEACHER:
			status_label.text = InputPrompts.adapt("Press E to Talk to Ms. Sophie")
			status_label.modulate = Color(1.0, 0.8, 0.2)
		elif current_step == Step.INTRO_APPROACH_TEACHER:
			status_label.text = InputPrompts.adapt("Walk to Ms. Sophie and press E to talk.")
			status_label.modulate = Color.WHITE

func _process(delta: float) -> void:
	super(delta)
	
	if has_node("TutorialExitPopupLayer"):
		return
	
	# Automatic camera focus during explanation steps
	var is_explain_step = current_step in SHOWCASE_STEPS
	if is_chairs3_mode and is_explain_step:
		_look_at_active_component(delta)
		
	# Check for passive state changes in tutorial steps
	_check_passive_step_triggers()
	
	# Control status panel visibility dynamically to prevent dialogue overlap
	var status_panel = get_node_or_null("UI/StatusPanel")
	if status_panel:
		status_panel.visible = not is_dialogue_active or is_explain_step
		if is_explain_step:
			# At the bottom, or just above Ms. Sophie's dialogue box while she talks (it hid the hint)
			var db: Control = _teacher_ui.get_node_or_null("Control/DialogueBox") if is_instance_valid(_teacher_ui) else null
			if is_dialogue_active and db and db.is_visible_in_tree():
				var above: float = db.get_global_rect().position.y - status_panel.get_parent_area_size().y - 8.0
				status_panel.offset_bottom = above
				status_panel.offset_top = above - 60.0
			else:
				status_panel.offset_top = -110
				status_panel.offset_bottom = -50
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = InputPrompts.adapt("Drag to rotate, press Space to proceed, or click Skip to Assembly.")
				status_label.modulate = Color(0.0, 0.9, 1.0)
		else:
			# Reset status panel position
			status_panel.offset_top = -110
			status_panel.offset_bottom = -50
	if _skip_assembly_btn:
		_skip_assembly_btn.visible = _can_skip_lecture()

	# Animate the guide path dots
	_animate_path(delta)
	
	_update_tutorial_blinking_highlights()

	# Animate the floating part in presentation mode
	if floating_part and is_instance_valid(floating_part):
		if is_blending_rotation:
			# Spherical linear interpolation (slerp) for rotation data to gracefully blend orientation
			var current_quat = spawn_start_quat.slerp(spawn_target_quat, rotation_blend_progress).normalized()
			floating_part.global_transform.basis = Basis(current_quat)
		elif is_rotating_to_detail:
			var current_quat = floating_part.global_transform.basis.get_rotation_quaternion().slerp(target_detail_rotation, detail_rotation_progress).normalized()
			floating_part.global_transform.basis = Basis(current_quat)
		elif is_motherboard_detail_active:
			# Keep the target rotation, but allow dragging/rotating
			if not is_animating_transition and not is_dragging_part:
				# Just stay at the target rotation, no auto-spin!
				var current_quat = floating_part.global_transform.basis.get_rotation_quaternion().slerp(target_detail_rotation, delta * 3.0).normalized()
				floating_part.global_transform.basis = Basis(current_quat)
		elif not is_animating_transition:
			floating_time += delta
			var camera = player_camera
			if camera:
				var cam_up = camera.global_transform.basis.y.normalized()
				var offset_y = sin(floating_time * 2.0) * 0.02
				floating_part.global_position = base_floating_pos + cam_up * offset_y
				
				if not is_dragging_part:
					floating_part.rotate(cam_up, delta * 0.15)

	# Pulse the active motherboard mesh highlight indicators if active
	for node in active_highlight_nodes:
		if is_instance_valid(node):
			var pulse = (sin(Time.get_ticks_msec() * 0.008) + 1.0) / 2.0
			_update_active_glow_pulse(node, active_highlight_color, pulse)

# --- TUTORIAL STATE MACHINE ---

func _start_step(step: Step) -> void:
	current_step = step
	Global.tutorial_step = step
	
	_update_table_nodes_visibility_and_glow(step)
	
	if teacher_3d and is_instance_valid(teacher_3d):
		_apply_teacher_seat(step >= Step.EXPLAIN_INTRO and step <= Step.EXPLAIN_OUTRO)
	
	if step == Step.INTRO_APPROACH_TEACHER or step == Step.OS_INSTALLING:
		is_dialogue_active = false
	else:
		is_dialogue_active = true
	
	# Release mouse captures for dialog menus if needed
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	# Clear path guides
	_clear_path()
	
	# Configure dialogue skip capabilities based on whether it is dialogue-only
	var can_adv = (step != Step.CRIMPING_CHOOSE_TYPE and step != Step.INTRO_APPROACH_TEACHER and step != Step.OS_INSTALLING)
	if _teacher_ui:
		_teacher_ui.set_can_advance(can_adv)
	
	match current_step:
		Step.INTRO_APPROACH_TEACHER:
			is_dialogue_active = false
			Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			_set_status_label("Objective: Walk to Ms. Sophie and press E to talk.")
			if teacher_3d:
				_draw_path_to(teacher_3d.global_position)
				
		Step.INTRO_WELCOME:
			_teacher_ui.display_message(
				"Hello there, trainee! Welcome to the IT Hardware Lab. I am [color=cyan]Ms. Sophie[/color], your guide and technical instructor today!",
				"hello"
			)
		Step.INTRO_GOALS:
			_teacher_ui.display_message(
				"We are going to learn three essential IT skills: [color=cyan]RJ45 ethernet cabling[/color], assembling hardware components ([color=cyan]PC building[/color]), and installing an operating system ([color=cyan]OS installation[/color])!",
				"default"
			)
		Step.WALK_TO_CHAIR3:
			is_dialogue_active = true
			if _teacher_ui:
				_teacher_ui.display_message(
					"Before we begin building, let's learn about each PC component. Walk over to the presentation chair (Chair 3) in front of the parts shelves, and press [color=yellow][E][/color] to sit down.",
					"thats_it"
				)
			_set_status_label("Objective: Go to Chair 3 at the component shelves and press E to sit down.")
			if chairs3_global_pos != Vector3.ZERO:
				_draw_path_to(chairs3_global_pos)
				
		Step.EXPLAIN_INTRO:
			_teacher_ui.display_message(
				"I will explain each computer component and its function before we start building the computer.",
				"default"
			)
		Step.EXPLAIN_MOTHERBOARD, Step.EXPLAIN_MOTHERBOARD_CPU, Step.EXPLAIN_MOTHERBOARD_RAM, Step.EXPLAIN_MOTHERBOARD_VGA, Step.EXPLAIN_MOTHERBOARD_USB, Step.EXPLAIN_MOTHERBOARD_LAN, Step.EXPLAIN_MOTHERBOARD_SATA, Step.EXPLAIN_MOTHERBOARD_24PIN:
			if not floating_part or not is_instance_valid(floating_part):
				_spawn_floating_part("Motherboard")
				
			var camera = player_camera
			var cam_forward = -camera.global_transform.basis.z.normalized() if camera else Vector3.FORWARD
			var cam_up = camera.global_transform.basis.y.normalized() if camera else Vector3.UP
			var cam_right = camera.global_transform.basis.x.normalized() if camera else Vector3.RIGHT
			
			if current_step == Step.EXPLAIN_MOTHERBOARD:
				is_motherboard_detail_active = false
				_update_motherboard_mesh_highlight("", Color.BLACK, false)
				var target_pos = camera.global_position + (cam_forward * 0.75) + (cam_up * -0.02)
				_tween_motherboard_transform(target_pos, spawn_target_quat)
				_teacher_ui.display_message(
					"Let's start with the [color=cyan]Motherboard[/color]. It is the main circuit board of the computer, acting as the nervous system that connects and allows all other hardware components to communicate with each other.",
					"hello"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_CPU:
				is_motherboard_detail_active = true
				# Position the camera closer and center the CPU socket vertically (moved motherboard slightly down)
				var target_pos = camera.global_position + (cam_forward * 0.42) + (cam_right * 0.08) + (cam_up * -0.04)
				# Rotate motherboard to face the camera (upright portrait orientation)
				var target_rot = spawn_target_quat * Quaternion(Vector3.RIGHT, deg_to_rad(65))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_5", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"Here is the [color=cyan]CPU Socket[/color], the home of the processor. It has hundreds of tiny pins that match the CPU. When installing, align the triangle indicator on the CPU corner with the socket.",
					"thats_it"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_RAM:
				is_motherboard_detail_active = true
				# Position the camera closer and center the RAM slots vertically (moved motherboard slightly down)
				var target_pos = camera.global_position + (cam_forward * 0.42) + (cam_right * -0.08) + (cam_up * -0.04)
				# Rotate motherboard to face the camera straight (upright portrait orientation)
				var target_rot = spawn_target_quat * Quaternion(Vector3.RIGHT, deg_to_rad(65))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_13_RAM", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"These are the [color=cyan]DDR4 RAM slots[/color]. They hold the Random Access Memory sticks. In a dual-channel configuration, slots are color-coded so you know where to place them for maximum performance.",
					"default_body"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_VGA:
				is_motherboard_detail_active = true
				var target_pos = camera.global_position + (cam_forward * 0.50) + (cam_right * 0.06) + (cam_up * 0.04)
				var target_rot = spawn_target_quat * Quaternion(Vector3.UP, deg_to_rad(80))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_8_VGA", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"On the rear edge is the [color=cyan]VGA Female Port[/color]. It's an analog video output port used to connect older CRT or LCD monitors. It has 15 pins in three rows.",
					"hmm"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_USB:
				is_motherboard_detail_active = true
				var target_pos = camera.global_position + (cam_forward * 0.50) + (cam_right * 0.03) + (cam_up * 0.03)
				var target_rot = spawn_target_quat * Quaternion(Vector3.UP, deg_to_rad(80))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_8_USB", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"These are the [color=cyan]USB Ports[/color] on the back panel. They are used to connect external peripherals such as the mouse, keyboard, printer, and USB flash drives.",
					"default_body"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_LAN:
				is_motherboard_detail_active = true
				var target_pos = camera.global_position + (cam_forward * 0.50) + (cam_right * 0.0) + (cam_up * 0.02)
				var target_rot = spawn_target_quat * Quaternion(Vector3.UP, deg_to_rad(80))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_8_LAN", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"This is the [color=cyan]LAN Port[/color] (RJ45 Ethernet socket). It connects the computer to a local network or the internet using a network cable, allowing wired high-speed data transmission.",
					"thats_it"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_SATA:
				is_motherboard_detail_active = true
				var target_pos = camera.global_position + (cam_forward * 0.48) + (cam_right * -0.05) + (cam_up * 0.14)
				var target_rot = spawn_target_quat * Quaternion(Vector3.UP, deg_to_rad(-20)) * Quaternion(Vector3.RIGHT, deg_to_rad(20))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_13_SATA", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"These are the [color=cyan]SATA Connectors[/color] at the bottom of the motherboard. They connect storage drives like SSDs and HDDs to transmit data to the system.",
					"happy"
				)
			elif current_step == Step.EXPLAIN_MOTHERBOARD_24PIN:
				is_motherboard_detail_active = true
				# Position the camera closer and center the 24-Pin connector (moved motherboard slightly down)
				var target_pos = camera.global_position + (cam_forward * 0.42) + (cam_right * -0.08) + (cam_up * -0.01)
				# Rotate motherboard to face camera (portrait orientation) but with a slight side tilt to see the connector edge
				var target_rot = spawn_target_quat * Quaternion(Vector3.RIGHT, deg_to_rad(65)) * Quaternion(Vector3.UP, deg_to_rad(-30))
				_tween_motherboard_transform(target_pos, target_rot)
				_update_motherboard_mesh_highlight("Componentes_13_24Pin", Color(0.0, 0.85, 1.0), true)
				_teacher_ui.display_message(
					"Lastly, this is the [color=cyan]24-Pin ATX Power Connector[/color]. It connects the power supply unit to deliver electricity to the motherboard and all its sub-components.",
					"happy"
				)
		Step.EXPLAIN_CPU:
			_spawn_floating_part("CPU")
			_teacher_ui.display_message(
				"This is the [color=cyan]CPU[/color] (Central Processing Unit), the brain of the computer. It executes instructions, runs calculations, and processes data at billions of operations per second.",
				"thats_it"
			)
		Step.EXPLAIN_COOLER:
			_spawn_floating_part("CPUCooler")
			_teacher_ui.display_message(
				"This is the [color=cyan]CPU Cooler[/color]. The CPU gets extremely hot during operation, so this heatsink and fan drawing heat away is critical to prevent thermal throttling and hardware damage.",
				"default"
			)
		Step.EXPLAIN_RAM:
			_spawn_floating_part("RAM_000")
			_teacher_ui.display_message(
				"These are the [color=cyan]RAM[/color] (Random Access Memory) sticks. RAM is high-speed temporary memory that stores active data for running applications and games, enabling fast multitasking.",
				"happy"
			)
		Step.EXPLAIN_PSU:
			_spawn_floating_part("PSU")
			_teacher_ui.display_message(
				"This is the [color=cyan]PSU[/color] (Power Supply Unit). It converts high-voltage alternating current (AC) from the wall outlet into low-voltage direct current (DC) power required by all internal PC components.",
				"default"
			)
		Step.EXPLAIN_SSD:
			_spawn_floating_part("SSD")
			_teacher_ui.display_message(
				"This is the [color=cyan]SSD[/color] (Solid State Drive). It uses flash memory with no moving parts to store data persistently, offering extremely fast boot times and loading speeds.",
				"happy"
			)
		Step.EXPLAIN_HDD:
			_spawn_floating_part("HDD")
			_teacher_ui.display_message(
				"This is the [color=cyan]HDD[/color] (Hard Disk Drive). Unlike the SSD, it uses rotating magnetic platters and read/write heads. It's slower, but provides massive, cost-effective storage for archives.",
				"hmm"
			)
		Step.EXPLAIN_PANEL:
			_cleanup_floating_part()
			_teacher_ui.display_message(
				"This is the [color=cyan]Case Panel[/color]. It seals the computer chassis, protecting the internal components from dust and damage while ensuring the cooling fans direct airflow efficiently.",
				"good_job"
			)
		Step.EXPLAIN_UPS:
			_teacher_ui.display_message(
				"Also, here is the [color=cyan]UPS[/color] (Uninterruptible Power Supply). It provides battery backup power to the computer during blackouts and protects components from electrical surges.",
				"thats_it"
			)
		Step.EXPLAIN_OUTRO:
			_teacher_ui.display_message(
				"Now that I have explained all the computer components, let's head over to the PC assembly chair ([color=cyan]Assembly Chair[/color]) and assemble our PC!",
				"happy"
			)
		Step.INTRO_WALK_CRIMP:
			if saved_crimping_step != Step.INTRO_WALK_CRIMP:
				_teacher_ui.display_message(
					"Please return to the RJ45 cabling table, sit down, and complete the crimping process!",
					"hmm"
				)
			else:
				_teacher_ui.display_message(
					"Next, let's prepare our network connection. Walk over to the table and press [color=yellow][E][/color] at the RJ45 area to sit down and begin crimping.",
					"thats_it"
				)
			_set_status_label("Objective: Approach the crimping chair and press E to sit down.")
			var rj45_node = get_node_or_null("rj45")
			if rj45_node:
				_draw_path_to(rj45_node.global_position)
			
		Step.CRIMPING_CHOOSE_TYPE:
			_teacher_ui.display_message(
				"Welcome to the Cable Crimping desk! Before we begin the cabling tutorial, which cable type would you like to build today? Choose [color=cyan]Straight-Through[/color] or [color=cyan]Crossover[/color]!",
				"hello"
			)
			_teacher_ui.set_can_advance(false)
			show_cable_selection_menu()
			
		Step.CRIMPING_EXPLAIN_TYPE:
			if Global.selected_cable_type == "crossover":
				_teacher_ui.display_message(
					"Excellent choice! A [color=cyan]Crossover[/color] cable is used to connect similar devices directly, like two PCs. We will use the [color=cyan]T568A[/color] standard on End A, and [color=cyan]T568B[/color] on End B. Let's start with End A!",
					"happy"
				)
			else:
				_teacher_ui.display_message(
					"Excellent choice! A [color=cyan]Straight-Through[/color] cable is used to connect different devices, like a PC to a Router. We will use the [color=cyan]T568B[/color] standard on both End A and End B. Let's start with End A!",
					"happy"
				)
			_teacher_ui.set_can_advance(true)
			
		Step.CRIMPING_T568A_ORDER:
			var prefix = "Let's try again. For End A of a Crossover cable, arrange" if was_crimping_failed else "For End A of a Crossover cable, arrange"
			_teacher_ui.display_message(
				prefix + " wires from left to right: [color=green]White-Green, Green[/color], [color=orange]White-Orange[/color], [color=blue]Blue, White-Blue[/color], [color=orange]Orange[/color], [color=brown]White-Brown, Brown[/color]. Click [color=cyan]Crimp[/color]!",
				"hmm" if was_crimping_failed else "thats_it"
			)
			_set_status_label("Objective: Drag wires into T-568A order and click Crimp.")
			_ensure_crimping_game_instantiated()
			was_crimping_failed = false
			
		Step.CRIMPING_T568B_ORDER:
			var suffix = " of a Crossover cable" if Global.selected_cable_type == "crossover" else ""
			var is_phase_b = (active_crimping_game != null and active_crimping_game.current_end_phase == "B")
			var prefix = ""
			if was_crimping_failed:
				prefix = "Let's try again. Arrange"
			elif is_phase_b:
				prefix = "Awesome! End A is successfully crimped. Now for End B, arrange"
			else:
				prefix = "Arrange"
				
			_teacher_ui.display_message(
				prefix + " the wires" + suffix + " from left to right: [color=orange]White-Orange, Orange[/color], [color=green]White-Green[/color], [color=blue]Blue, White-Blue[/color], [color=green]Green[/color], [color=brown]White-Brown, Brown[/color]. Drag them into slot, then click [color=cyan]Crimp[/color]!",
				"hmm" if was_crimping_failed else ("happy" if is_phase_b else "thats_it")
			)
			_set_status_label("Objective: Drag wires into T-568B order and click Crimp.")
			_ensure_crimping_game_instantiated()
			was_crimping_failed = false
			
		Step.CRIMPING_FAIL:
			_teacher_ui.display_message(
				"Oops! Let's try again.",
				"hmm"
			)
			
		Step.CRIMPING_USE_TESTER:
			_teacher_ui.display_message(
				"Both ends are now crimped! Let's verify our work. Click the [color=cyan]Cable Test[/color] button to see if the signals pass correctly from pins 1 to 8.",
				"happy"
			)
			_set_status_label("Objective: Click the Cable Test button to test your cable.")
			
		Step.CRIMPING_PLUG_TESTER:
			_teacher_ui.display_message(
				"Click on the cable to plug it on the tester and test it.",
				"default"
			)
			_set_status_label("Objective: Click on the cable to plug it on the tester.")
 
		Step.CRIMPING_TESTER_TURN_ON:
			_teacher_ui.display_message(
				"Now, click the [color=cyan]ON[/color] button on the Master tester to run the diagnostics test!",
				"happy"
			)
			_set_status_label("Objective: Click on the ON button on the tester.")
			
		Step.CRIMPING_SUCCESS:
			_teacher_ui.display_message(
				"Fantastic! You arranged the wires perfectly and crimped the RJ45 plug connector. Now, press [color=yellow][E][/color] or click the [color=cyan]Stand Up[/color] button to stand up.",
				"good_job"
			)
			_set_status_label("Objective: Press E or click Stand Up to stand up.")
			
		Step.CRIMPING_PICKUP_CABLE:
			_teacher_ui.display_message(
				"Look at the newly crimped RJ45 cable lying on the table and press [color=yellow][E][/color] (or click it) to pick it up and place it in your inventory.",
				"default_body"
			)
			_set_status_label("Objective: Press E to pick up the RJ45 cable.")
			# Blinking highlight is managed dynamically inside _update_tutorial_blinking_highlights()
			var cables_node = get_node_or_null("cables")
			if cables_node:
				_draw_path_to(cables_node.global_position)
			
		Step.WALK_TO_ASSEMBLY:
			if saved_assembly_step != Step.WALK_TO_ASSEMBLY:
				_teacher_ui.display_message(
					"Please return to the PC building chair, sit down, and complete the assembly!",
					"hmm"
				)
			else:
				_teacher_ui.display_message(
					"Approach the PC assembly area.",
					"thats_it"
				)
			_set_status_label("Objective: Approach the PC assembly area.")
			var chair = get_node_or_null("hay cher")
			if chair:
				_draw_path_to(chair.global_position)
			
		Step.ASSEMBLY_WELCOME:
			_teacher_ui.display_message(
				"Welcome to the PC assembly workbench! Here, you'll install all the necessary hardware components into the chassis. Select a part from the left menu panel, then click its hologram slot in the case to install it.",
				"default"
			)
		Step.ASSEMBLY_MOTHERBOARD:
			_teacher_ui.display_message(
				"Select the [color=cyan]Motherboard[/color] from the left panel (or press [color=yellow][1][/color]), then left-click its glowing blue hologram in the case. The motherboard links all hardware together!",
				"default_body"
			)
			_set_status_label("Objective: Select Motherboard (1) and snap it into the chassis.")
			
		Step.ASSEMBLY_CPU:
			_teacher_ui.display_message(
				"Next, let's install the [color=cyan]CPU[/color] (Central Processing Unit) in the center socket. Select it (or press [color=yellow][2][/color]). It serves as the brain of our system!",
				"hmm"
			)
			_set_status_label("Objective: Select CPU (2) and snap it into the socket.")
			
		Step.ASSEMBLY_COOLER:
			_teacher_ui.display_message(
				"Now install the [color=cyan]CPU Cooler[/color] over the CPU by selecting it (or pressing [color=yellow][3][/color]). This fan disperses heat. (In real life, never forget thermal paste!)",
				"default"
			)
			_set_status_label("Objective: Select CPU Cooler (3) and snap it over the CPU.")
			
		Step.ASSEMBLY_RAM:
			_teacher_ui.display_message(
				"Install both [color=cyan]RAM sticks[/color] into their slots by selecting them (or pressing [color=yellow][4][/color] and [color=yellow][5][/color]). RAM provides high-speed temporary memory for running applications.",
				"default_body"
			)
			_set_status_label("Objective: Select and snap RAM stick 1 (4) and RAM stick 2 (5).")
			
		Step.ASSEMBLY_PSU:
			_teacher_ui.display_message(
				"Select the [color=cyan]PSU[/color] (Power Supply Unit) (or press [color=yellow][6][/color]) and snap it in. It converts outlet electricity into safe power for our computer.",
				"default"
			)
			_set_status_label("Objective: Select PSU (6) and snap it into the bottom of the case.")
			
		Step.ASSEMBLY_STORAGE:
			_teacher_ui.display_message(
				"Install the storage drives by selecting the [color=cyan]SSD[/color] (or press [color=yellow][7][/color]) and [color=cyan]HDD[/color] (or press [color=yellow][8][/color]). The SSD stores the OS, while the HDD holds files.",
				"hmm"
			)
			_set_status_label("Objective: Select and snap SSD (7) and HDD (8).")
			
		Step.ASSEMBLY_PANEL:
			_teacher_ui.display_message(
				"Finally, seal the computer by selecting the [color=cyan]Case Panel[/color] (or pressing [color=yellow][9][/color]) to attach the outer panel. This keeps out dust and maintains airflow.",
				"default_body"
			)
			_set_status_label("Objective: Select Case Panel (9) and snap it onto the side.")
			
		Step.ASSEMBLY_COMPLETE:
			_teacher_ui.display_message(
				"Wonderful job! The hardware assembly is fully complete. Every component is securely placed inside the tower cabinet.",
				"happy"
			)
		Step.ASSEMBLY_STANDUP:
			_teacher_ui.display_message(
				"Now, let's stand up. Press [color=yellow][E][/color] or click the [color=cyan]Stand Up[/color] button to return to room exploration mode.",
				"default"
			)
			_set_status_label("Objective: Press E or click Stand Up to exit assembly view.")
			
		Step.CONNECT_ETHERNET_ROUTER:
			_teacher_ui.display_message(
				"Now let's wire our network! We are holding our crimped RJ45 cable. Walk to the [color=cyan]Router[/color] or [color=cyan]PC Ethernet Socket[/color] and press [color=yellow][E][/color] to plug in either side first.",
				"thats_it"
			)
			_set_status_label("Objective: Point crosshair at the Router or PC socket and press E.")
			var router_node = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
			if not router_node: router_node = get_node_or_null("Router")
			if router_node:
				_draw_path_to(router_node.global_position)
			
		Step.CONNECT_ETHERNET_PC:
			_teacher_ui.display_message(
				"Great job! The Ethernet cable connection between PC and Router is complete. Next, let's pick up the bootable [color=cyan]USB Drive[/color] from the desk to prepare for operating system installation.",
				"happy"
			)
			_set_status_label("Objective: Press Space or click to continue.")
			
		Step.PICKUP_USB:
			_teacher_ui.display_message(
				"Before we can boot, we need operating system installer files. Find the [color=cyan]USB Flash Drive[/color] on the desk and press [color=yellow][E][/color] to pick it up.",
				"thats_it"
			)
			_set_status_label("Objective: Walk to the USB drive and press E to pick it up.")
			var usb = get_node_or_null("AssemblyArea/USB_Desk")
			if not usb: usb = get_node_or_null("AssemblyArea/USB")
			if usb:
				_draw_path_to(usb.global_position)
			
		Step.INSERT_USB:
			_teacher_ui.display_message(
				"Now plug the USB installer into the PC. Approach the front/top of the PC case and press [color=yellow][E][/color] at the USB slot.",
				"default"
			)
			_set_status_label("Objective: Walk to the PC USB slot and press E to plug in the USB drive.")
			var usb_insert = get_node_or_null("AssemblyArea/USB_PC")
			if not usb_insert: usb_insert = get_node_or_null("AssemblyArea/USB/USB INSERT")
			if usb_insert:
				_draw_path_to(usb_insert.global_position)

		Step.TURN_ON_UPS:
			_teacher_ui.display_message(
				"Before turning on the computer, turn on the [color=cyan]UPS_Main[/color]. Walk to the UPS unit on the shelf and press [color=yellow][E][/color] to turn it on.",
				"thats_it"
			)
			_set_status_label("Objective: Walk to UPS_Main and press E to turn it on.")
			var ups_node = get_node_or_null("UPS_Main")
			if ups_node:
				_draw_path_to(ups_node.global_position)

		Step.PRESS_POWER:
			_teacher_ui.display_message(
				"All set! Let's power it up. Approach the glowing red [color=cyan]Power Button[/color] on the PC case and press [color=yellow][E][/color] to turn the computer on.",
				"thats_it"
			)
			_set_status_label("Objective: Press E on the PC Power Button.")
			var power_btn = get_node_or_null("AssemblyArea/Power_Button_Main_PC")
			if not power_btn: power_btn = get_node_or_null("AssemblyArea/POWER BUTTON")
			if power_btn:
				_draw_path_to(power_btn.global_position)
			
		Step.GO_TO_MONITOR:
			_teacher_ui.display_message(
				"The system is powered! Look at the [color=cyan]Monitor screen[/color] and press [color=yellow][E][/color] to enter the OS simulation interface.",
				"happy"
			)
			_set_status_label("Objective: Walk to the Monitor and press E to interact.")
			if monitor_area:
				_draw_path_to(monitor_area.global_position)
			
		Step.OS_INSTALLING:
			# Dialogue hidden while player interacts with the monitor UI
			_teacher_ui.show_ui(false)
			is_dialogue_active = false
			
		Step.OS_COMPLETED:
			_teacher_ui.display_message(
				"Outstanding work, trainee! You have successfully installed and booted into WayOS! You have mastered all core fundamentals of PC hardware, cabling, and operating system setup.",
				"good_job"
			)
		Step.OUTRO_CONGRATS:
			_teacher_ui.display_message(
				"You are now ready to tackle real-world IT challenges! Feel free to practice in Free Build mode or test your technical skills in the WayQuest simulator quests. Best of luck!",
				"happy"
			)

func _on_dialogue_advanced() -> void:
	var is_explain_step = current_step in [
		Step.EXPLAIN_MOTHERBOARD_24PIN, Step.EXPLAIN_CPU, Step.EXPLAIN_COOLER,
		Step.EXPLAIN_RAM, Step.EXPLAIN_PSU, Step.EXPLAIN_SSD,
		Step.EXPLAIN_HDD
	]
	if is_explain_step:
		var return_step = current_step
		if current_step == Step.EXPLAIN_MOTHERBOARD_24PIN:
			return_step = Step.EXPLAIN_MOTHERBOARD
		await _animate_return(return_step)

	var dialogue_only = [
		Step.INTRO_WELCOME,
		Step.INTRO_GOALS,
		Step.EXPLAIN_INTRO,
		Step.EXPLAIN_MOTHERBOARD,
		Step.EXPLAIN_MOTHERBOARD_CPU,
		Step.EXPLAIN_MOTHERBOARD_RAM,
		Step.EXPLAIN_MOTHERBOARD_VGA,
		Step.EXPLAIN_MOTHERBOARD_USB,
		Step.EXPLAIN_MOTHERBOARD_LAN,
		Step.EXPLAIN_MOTHERBOARD_SATA,
		Step.EXPLAIN_MOTHERBOARD_24PIN,
		Step.EXPLAIN_CPU,
		Step.EXPLAIN_COOLER,
		Step.EXPLAIN_RAM,
		Step.EXPLAIN_PSU,
		Step.EXPLAIN_SSD,
		Step.EXPLAIN_HDD,
		Step.EXPLAIN_PANEL,
		Step.EXPLAIN_UPS,
		Step.EXPLAIN_OUTRO,
		Step.CRIMPING_EXPLAIN_TYPE,
		Step.CRIMPING_FAIL,
		Step.CRIMPING_SUCCESS,
		Step.CONNECT_ETHERNET_PC,
		Step.ASSEMBLY_WELCOME,
		Step.ASSEMBLY_COMPLETE,
		Step.OS_COMPLETED,
		Step.OUTRO_CONGRATS
	]
	
	if not current_step in dialogue_only:
		# Objective step! Hide dialogue and allow action.
		is_dialogue_active = false
		
		# Keep dialogue visible for T568A and T568B color coding instructions!
		var is_color_coding = (current_step == Step.CRIMPING_T568A_ORDER or current_step == Step.CRIMPING_T568B_ORDER)
		if _teacher_ui and not is_color_coding:
			_teacher_ui.show_ui(false)
			
		if is_assembly_mode and not Global.is_mobile:
			Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		elif is_assembly_mode or is_crimping_mode or Global.is_mobile:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		return
		
	match current_step:
		Step.INTRO_APPROACH_TEACHER:
			_start_step(Step.INTRO_WELCOME)
		Step.INTRO_WELCOME:
			_start_step(Step.INTRO_GOALS)
		Step.INTRO_GOALS:
			_start_step(Step.WALK_TO_CHAIR3)
		Step.WALK_TO_CHAIR3:
			pass
		Step.EXPLAIN_INTRO:
			_start_step(Step.EXPLAIN_MOTHERBOARD)
		Step.EXPLAIN_MOTHERBOARD:
			_start_step(Step.EXPLAIN_MOTHERBOARD_CPU)
		Step.EXPLAIN_MOTHERBOARD_CPU:
			_start_step(Step.EXPLAIN_MOTHERBOARD_RAM)
		Step.EXPLAIN_MOTHERBOARD_RAM:
			_start_step(Step.EXPLAIN_MOTHERBOARD_VGA)
		Step.EXPLAIN_MOTHERBOARD_VGA:
			_start_step(Step.EXPLAIN_MOTHERBOARD_USB)
		Step.EXPLAIN_MOTHERBOARD_USB:
			_start_step(Step.EXPLAIN_MOTHERBOARD_LAN)
		Step.EXPLAIN_MOTHERBOARD_LAN:
			_start_step(Step.EXPLAIN_MOTHERBOARD_SATA)
		Step.EXPLAIN_MOTHERBOARD_SATA:
			_start_step(Step.EXPLAIN_MOTHERBOARD_24PIN)
		Step.EXPLAIN_MOTHERBOARD_24PIN:
			_start_step(Step.EXPLAIN_CPU)
		Step.EXPLAIN_CPU:
			_start_step(Step.EXPLAIN_COOLER)
		Step.EXPLAIN_COOLER:
			_start_step(Step.EXPLAIN_RAM)
		Step.EXPLAIN_RAM:
			_start_step(Step.EXPLAIN_PSU)
		Step.EXPLAIN_PSU:
			_start_step(Step.EXPLAIN_SSD)
		Step.EXPLAIN_SSD:
			_start_step(Step.EXPLAIN_HDD)
		Step.EXPLAIN_HDD:
			_start_step(Step.EXPLAIN_PANEL)
		Step.EXPLAIN_PANEL:
			_start_step(Step.EXPLAIN_UPS)
		Step.EXPLAIN_UPS:
			_cleanup_floating_part()
			_start_step(Step.EXPLAIN_OUTRO)
		Step.EXPLAIN_OUTRO:
			await _play_sophie_stand_up()
			exit_chairs3_mode()
			_start_step(Step.WALK_TO_ASSEMBLY)
		Step.CRIMPING_CHOOSE_TYPE:
			pass
		Step.CRIMPING_EXPLAIN_TYPE:
			if Global.selected_cable_type == "crossover":
				_start_step(Step.CRIMPING_T568A_ORDER)
			else:
				_start_step(Step.CRIMPING_T568B_ORDER)
		Step.CRIMPING_FAIL:
			if Global.selected_cable_type == "crossover" and active_crimping_game and active_crimping_game.current_end_phase == "A":
				_start_step(Step.CRIMPING_T568A_ORDER)
			else:
				_start_step(Step.CRIMPING_T568B_ORDER)
		Step.CRIMPING_SUCCESS:
			is_dialogue_active = false
			if _teacher_ui:
				_teacher_ui.show_ui(false)
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		Step.CONNECT_ETHERNET_PC:
			_start_step(Step.PICKUP_USB)
		Step.ASSEMBLY_WELCOME:
			_start_step(Step.ASSEMBLY_MOTHERBOARD)
		Step.ASSEMBLY_COMPLETE:
			_start_step(Step.ASSEMBLY_STANDUP)
		Step.OS_COMPLETED:
			_start_step(Step.OUTRO_CONGRATS)
		Step.OUTRO_CONGRATS:
			exit_tutorial()

func _check_passive_step_triggers() -> void:
	if is_animating_transition:
		return

	# Handle accidental standup during PC component explanation
	if current_step in LECTURE_STEPS and not is_chairs3_mode:
		saved_explain_step = current_step
		_cleanup_floating_part()
		_start_step(Step.WALK_TO_CHAIR3)
		return

	# Handle accidental standup during crimping
	var active_crimping_steps = [
		Step.CRIMPING_CHOOSE_TYPE,
		Step.CRIMPING_EXPLAIN_TYPE,
		Step.CRIMPING_T568A_ORDER,
		Step.CRIMPING_T568B_ORDER,
		Step.CRIMPING_FAIL,
		Step.CRIMPING_USE_TESTER,
		Step.CRIMPING_PLUG_TESTER,
		Step.CRIMPING_TESTER_TURN_ON
	]
	if current_step in active_crimping_steps and not is_crimping_mode and not Global.is_rj45_crimped:
		saved_crimping_step = current_step
		_start_step(Step.INTRO_WALK_CRIMP)
		return

	# Handle accidental standup during PC assembly
	var active_assembly_steps = [
		Step.ASSEMBLY_WELCOME,
		Step.ASSEMBLY_MOTHERBOARD,
		Step.ASSEMBLY_CPU,
		Step.ASSEMBLY_COOLER,
		Step.ASSEMBLY_RAM,
		Step.ASSEMBLY_PSU,
		Step.ASSEMBLY_STORAGE,
		Step.ASSEMBLY_PANEL,
		Step.ASSEMBLY_COMPLETE
	]
	if current_step in active_assembly_steps and not is_assembly_mode:
		saved_assembly_step = current_step
		_start_step(Step.WALK_TO_ASSEMBLY)
		return

	# Check progress states to advance the guide dialogues
	match current_step:
		Step.WALK_TO_CHAIR3:
			if is_chairs3_mode and is_sitting_animation_completed:
				if saved_explain_step != Step.EXPLAIN_INTRO:
					var next_step = saved_explain_step
					saved_explain_step = Step.EXPLAIN_INTRO
					_start_step(next_step)
				else:
					_start_step(Step.EXPLAIN_INTRO)

		Step.INTRO_WALK_CRIMP:
			if is_crimping_mode:
				if saved_crimping_step != Step.INTRO_WALK_CRIMP:
					var next_step = saved_crimping_step
					if next_step == Step.CRIMPING_FAIL:
						next_step = Step.CRIMPING_T568A_ORDER if Global.selected_cable_type == "crossover" else Step.CRIMPING_T568B_ORDER
					saved_crimping_step = Step.INTRO_WALK_CRIMP
					_start_step(next_step)
				else:
					_start_step(Step.CRIMPING_CHOOSE_TYPE)
				
		Step.CRIMPING_T568B_ORDER:
			# Skip CRIMPING_SUCCESS trigger here, it's handled automatically by crimping_completed
			pass
				
		Step.CRIMPING_TESTER_TURN_ON:
			if Global.is_rj45_crimped:
				_start_step(Step.CRIMPING_SUCCESS)
				
		Step.CRIMPING_SUCCESS:
			if not is_crimping_mode:
				_start_step(Step.CRIMPING_PICKUP_CABLE)
				
		Step.CRIMPING_PICKUP_CABLE:
			if Global.rj45_cable_built:
				_start_step(Step.CONNECT_ETHERNET_ROUTER)
				
		Step.WALK_TO_ASSEMBLY:
			if is_assembly_mode:
				if saved_assembly_step != Step.WALK_TO_ASSEMBLY:
					var next_step = saved_assembly_step
					saved_assembly_step = Step.WALK_TO_ASSEMBLY
					_start_step(next_step)
				else:
					_start_step(Step.ASSEMBLY_WELCOME)
				
		Step.ASSEMBLY_STANDUP:
			if not is_assembly_mode:
				_start_step(Step.INTRO_WALK_CRIMP)
				
		Step.CONNECT_ETHERNET_ROUTER:
			var cm = get_node_or_null("CableManager")
			if cm and cm.get("current_state") >= 2:
				_set_status_label("Objective: Plug the other end of the RJ45 cable into the remaining socket.")
			if Global.pc_ethernet_connected:
				_start_step(Step.CONNECT_ETHERNET_PC)
				
		Step.CONNECT_ETHERNET_PC:
			pass
				
		Step.PICKUP_USB:
			if Global.usb_quest_state >= 1: # HAS_USB
				_start_step(Step.INSERT_USB)
				
		Step.INSERT_USB:
			if Global.usb_quest_state >= 3: # INSERTED
				_start_step(Step.TURN_ON_UPS)

		Step.TURN_ON_UPS:
			if ups_main_power_on:
				_start_step(Step.PRESS_POWER)
				
		Step.PRESS_POWER:
			if Global.is_pc_power_on:
				_start_step(Step.GO_TO_MONITOR)

func _on_part_snapped(part_name: String) -> void:
	# Call standard behaviour
	super(part_name)
	
	# Hook to progress dialogue steps based on parts snapped
	match part_name:
		"Motherboard":
			if current_step == Step.ASSEMBLY_MOTHERBOARD or current_step == Step.ASSEMBLY_WELCOME:
				_start_step(Step.ASSEMBLY_CPU)
		"CPU":
			if current_step == Step.ASSEMBLY_CPU:
				_start_step(Step.ASSEMBLY_COOLER)
		"CPUCooler":
			if current_step == Step.ASSEMBLY_COOLER:
				_start_step(Step.ASSEMBLY_RAM)
		"RAM_000":
			var sm = get_state_manager()
			if sm and current_step == Step.ASSEMBLY_RAM:
				if sm.is_part_installed("RAM_001"):
					_start_step(Step.ASSEMBLY_PSU)
		"RAM_001":
			var sm = get_state_manager()
			if sm and current_step == Step.ASSEMBLY_RAM:
				if sm.is_part_installed("RAM_000"):
					_start_step(Step.ASSEMBLY_PSU)
		"PSU":
			if current_step == Step.ASSEMBLY_PSU:
				_start_step(Step.ASSEMBLY_STORAGE)
		"SSD":
			var sm = get_state_manager()
			if sm and current_step == Step.ASSEMBLY_STORAGE:
				if sm.is_part_installed("HDD"):
					_start_step(Step.ASSEMBLY_PANEL)
		"HDD":
			var sm = get_state_manager()
			if sm and current_step == Step.ASSEMBLY_STORAGE:
				if sm.is_part_installed("SSD"):
					_start_step(Step.ASSEMBLY_PANEL)
		"CasePanel":
			if current_step == Step.ASSEMBLY_PANEL:
				_start_step(Step.ASSEMBLY_COMPLETE)

func _on_crimping_completed(success: bool) -> void:
	if not success:
		was_crimping_failed = true
		_start_step(Step.CRIMPING_FAIL)
	else:
		_start_step(Step.CRIMPING_SUCCESS)
	super(success)

func _on_cable_ready_for_test() -> void:
	_start_step(Step.CRIMPING_USE_TESTER)
	if active_crimping_game:
		if active_crimping_game.has_signal("cable_test_started"):
			active_crimping_game.cable_test_started.connect(_on_cable_test_started)
		if active_crimping_game.has_signal("tester_plugs_inserted"):
			active_crimping_game.tester_plugs_inserted.connect(_on_tester_plugs_inserted)

func _on_cable_test_started() -> void:
	_start_step(Step.CRIMPING_PLUG_TESTER)

func _on_tester_plugs_inserted() -> void:
	_start_step(Step.CRIMPING_TESTER_TURN_ON)

# --- SCENE TRANSITION AND CLEANUP ---

func _on_return_button_pressed() -> void:
	if is_assembly_mode:
		exit_assembly_mode()
	else:
		exit_tutorial()



## "Skip to Assembly" is offered while seated at Chair 3 on every lecture step except the outro,
## which already leads to the assembly chair (and plays Sophie's stand-up on the way).
func _can_skip_lecture() -> bool:
	return is_chairs3_mode and current_step in LECTURE_STEPS and current_step != Step.EXPLAIN_OUTRO


func _skip_to_assembly() -> void:
	if not is_chairs3_mode or is_animating_transition:
		return
	_cleanup_floating_part()
	_update_table_nodes_visibility_and_glow(Step.INTRO_APPROACH_TEACHER)
	if _skip_assembly_btn:
		_skip_assembly_btn.visible = false
	exit_chairs3_mode()
	_start_step(Step.WALK_TO_ASSEMBLY)


func exit_tutorial() -> void:
	if active_crimping_game and active_crimping_game.has_signal("phase_changed") and active_crimping_game.phase_changed.is_connected(_on_crimping_phase_changed):
		active_crimping_game.phase_changed.disconnect(_on_crimping_phase_changed)
	if has_node("TutorialExitPopupLayer"):
		return
		
	if _teacher_ui:
		_teacher_ui.show_ui(false)
	if _skip_assembly_btn:
		_skip_assembly_btn.visible = false
		
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	GameAudio.play("success", -3.0)
	GameAudio.vibrate(100)
	
	if Global.is_logged_in():
		Global.logged_in_xp += 50
		# exp_log.php only accepts its own list of activity names ("PC Assembly Tutorial" was rejected
		# with "Invalid quest type"), so the tutorial is logged as PC Assembly.
		_log_activity_to_server("PC Assembly", 300.0)
	
	var canvas = CanvasLayer.new()
	canvas.name = "TutorialExitPopupLayer"
	canvas.layer = 100
	add_child(canvas)
	
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.75)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	canvas.add_child(overlay)
	
	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -260
	panel.offset_right = 260
	panel.offset_top = -210
	panel.offset_bottom = 210
	panel.add_theme_stylebox_override("panel", UITheme.panel(16, Color(0.05, 0.08, 0.18, 0.96), Color(0.0, 0.85, 1.0, 0.8), 16))
	canvas.add_child(panel)
	
	var vbox = VBoxContainer.new()
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	
	var icon = Label.new()
	icon.text = "🎓"
	icon.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	icon.add_theme_font_size_override("font_size", 38)
	vbox.add_child(icon)
	
	var label = Label.new()
	label.text = "Tutorial Completed!"
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	vbox.add_child(label)
	
	var sub = Label.new()
	sub.text = "Certified in IT Hardware, Cabling & System Setup"
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.7, 0.85, 0.95))
	vbox.add_child(sub)
	
	var summary_box = VBoxContainer.new()
	summary_box.add_theme_constant_override("separation", 5)
	vbox.add_child(summary_box)
	
	var items = [
		"✔  RJ45 Ethernet Cabling (T-568A / T-568B)",
		"✔  PC Hardware Assembly (9 Core Components)",
		"✔  UPS Power, Network Wiring & Boot Device",
		"✔  BIOS Configuration & WayOS 1.0 Installation"
	]
	for item_text in items:
		var item_lbl = Label.new()
		item_lbl.text = item_text
		item_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		item_lbl.add_theme_font_size_override("font_size", 12)
		item_lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6))
		summary_box.add_child(item_lbl)
		
	var xp_label = Label.new()
	xp_label.text = "⭐ +50 EXP EARNED ⭐"
	xp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	xp_label.add_theme_font_size_override("font_size", 14)
	xp_label.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	vbox.add_child(xp_label)
	
	var btn_row = HBoxContainer.new()
	btn_row.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_row.add_theme_constant_override("separation", 10)
	vbox.add_child(btn_row)
	
	var btn_menu = Button.new()
	btn_menu.text = "Back to Menu"
	btn_menu.custom_minimum_size = Vector2(150, 42)
	UITheme.button(btn_menu, &"primary", 13)
	btn_menu.pressed.connect(func():
		Global.play_click()
		_restore_player_state()
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		LoadingScreen.go("res://scenes/panoselectmodes.tscn")
	)
	btn_row.add_child(btn_menu)
	
	var btn_free = Button.new()
	btn_free.text = "Free Build"
	btn_free.custom_minimum_size = Vector2(150, 42)
	UITheme.button(btn_free, &"secondary", 13)
	btn_free.pressed.connect(func():
		Global.play_click()
		_restore_player_state()
		Global.reset_mode_states()
		Global.is_free_build = true
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		LoadingScreen.go(Global.FREE_BUILD_SCENE)
	)
	btn_row.add_child(btn_free)
	
	panel.scale = Vector2(0.8, 0.8)
	panel.pivot_offset = Vector2(260, 210)
	var tween = create_tween()
	tween.tween_property(panel, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

# Helper to override base HUD text labels
func _set_status_label(text: String) -> void:
	var label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if label:
		label.text = InputPrompts.adapt(text)
		label.modulate = Color.WHITE

## The Interact input from any device: the E key, or the "interact" action (on phones that is the
## on-screen Interact button, which sends the action, not a key press).
func _is_interact_press(event: InputEvent) -> bool:
	if event.is_echo():
		return false
	if InputMap.has_action("interact") and event.is_action_pressed("interact"):
		return true
	return event is InputEventKey and event.pressed and event.keycode == KEY_E

func _handle_interact() -> void:
	if is_near_chairs3:
		if current_step == Step.WALK_TO_CHAIR3:
			super()
		return

	if is_near_teacher:
		if current_step == Step.INTRO_APPROACH_TEACHER:
			_clear_path()
			_start_step(Step.INTRO_WELCOME)
			return
		elif is_dialogue_active:
			if _teacher_ui:
				_teacher_ui.advance()
			return
		else:
			is_dialogue_active = true
			if _teacher_ui:
				_teacher_ui.set_can_advance(false)
				_start_step(current_step)
			return
			
	if current_step == Step.INTRO_APPROACH_TEACHER or is_dialogue_active:
		# Block all interactions during intro walk or active dialogue
		return

	# Only allow interaction matching Ms. Sophie's current instructed step
	match current_step:
		Step.WALK_TO_CHAIR3:
			if is_near_chairs3:
				enter_chairs3_mode()
		Step.INTRO_WALK_CRIMP:
			if is_near_rj45 and is_looking_at_rj45:
				enter_crimping_mode()
		Step.CRIMPING_PICKUP_CABLE:
			if is_near_rj45 and is_looking_at_rj45 and not Global.rj45_cable_built:
				pick_up_rj45_cable()
				var cm = get_node_or_null("CableManager")
				if cm:
					cm.transition_to_state(1) # CableState.CABLE_HELD
		Step.CONNECT_ETHERNET_ROUTER:
			if is_near_router or is_looking_at_router or is_near_pc_port or is_looking_at_pc_port:
				if _handle_server_room_click():
					return
				var cm = get_node_or_null("CableManager")
				if cm and cm.has_method("interact_cable"):
					cm.call("interact_cable")
		Step.CONNECT_ETHERNET_PC:
			pass
		Step.WALK_TO_ASSEMBLY:
			if is_near_chair:
				enter_assembly_mode()
		Step.PICKUP_USB:
			if _handle_server_room_click():
				return
			if is_near_usb and Global.usb_quest_state == 0:
				_pickup_usb_desk()
		Step.INSERT_USB:
			if _handle_server_room_click():
				return
			if is_near_usb_insert and Global.usb_quest_state == 1:
				_insert_usb()
		Step.TURN_ON_UPS:
			if _handle_server_room_click():
				return
		Step.PRESS_POWER:
			if _handle_server_room_click():
				return
			if (is_near_power_button or _power_button_is_hovered):
				_press_power_button()
		Step.GO_TO_MONITOR:
			if is_near_monitor and Global.is_pc_power_on:
				Global.tutorial_step = Step.OS_INSTALLING
				TTSManager.stop()
				super()
		_:
			pass

func enter_assembly_mode() -> void:
	if is_assembly_mode:
		return
	var allowed_steps = [
		Step.WALK_TO_ASSEMBLY,
		Step.ASSEMBLY_WELCOME,
		Step.ASSEMBLY_MOTHERBOARD,
		Step.ASSEMBLY_CPU,
		Step.ASSEMBLY_COOLER,
		Step.ASSEMBLY_RAM,
		Step.ASSEMBLY_PSU,
		Step.ASSEMBLY_STORAGE,
		Step.ASSEMBLY_PANEL,
		Step.ASSEMBLY_COMPLETE
	]
	if current_step in allowed_steps:
		await super()
		if current_step == Step.WALK_TO_ASSEMBLY:
			if saved_assembly_step != Step.WALK_TO_ASSEMBLY:
				var next_step = saved_assembly_step
				saved_assembly_step = Step.WALK_TO_ASSEMBLY
				_start_step(next_step)
			else:
				_start_step(Step.ASSEMBLY_WELCOME)
	else:
		print("[Tutorial] Blocked entering assembly mode: current step is ", current_step)

func enter_crimping_mode() -> void:
	var allowed_steps = [
		Step.INTRO_WALK_CRIMP,
		Step.CRIMPING_CHOOSE_TYPE,
		Step.CRIMPING_EXPLAIN_TYPE,
		Step.CRIMPING_T568A_ORDER,
		Step.CRIMPING_T568B_ORDER,
		Step.CRIMPING_FAIL,
		Step.CRIMPING_USE_TESTER,
		Step.CRIMPING_PLUG_TESTER,
		Step.CRIMPING_TESTER_TURN_ON
	]
	if current_step in allowed_steps:
		await super()
		if current_step == Step.INTRO_WALK_CRIMP:
			if saved_crimping_step != Step.INTRO_WALK_CRIMP:
				var next_step = saved_crimping_step
				if next_step == Step.CRIMPING_FAIL:
					next_step = Step.CRIMPING_T568A_ORDER if Global.selected_cable_type == "crossover" else Step.CRIMPING_T568B_ORDER
				saved_crimping_step = Step.INTRO_WALK_CRIMP
				_start_step(next_step)
			else:
				_start_step(Step.CRIMPING_CHOOSE_TYPE)
	else:
		print("[Tutorial] Blocked entering crimping mode: current step is ", current_step)

func exit_assembly_mode() -> void:
	super()
	if current_step == Step.ASSEMBLY_STANDUP:
		_start_step(Step.INTRO_WALK_CRIMP)

func exit_crimping_mode() -> void:
	if active_crimping_game and active_crimping_game.has_signal("phase_changed") and active_crimping_game.phase_changed.is_connected(_on_crimping_phase_changed):
		active_crimping_game.phase_changed.disconnect(_on_crimping_phase_changed)
	await super()
	if current_step == Step.CRIMPING_SUCCESS:
		_start_step(Step.CRIMPING_PICKUP_CABLE)

func _find_node_by_name_recursive(parent: Node, target_name: String) -> Node3D:
	if parent.name.to_lower() == target_name.to_lower():
		return parent as Node3D
	for child in parent.get_children():
		var found = _find_node_by_name_recursive(child, target_name)
		if found:
			return found
	return null

func _find_node_containing_recursive(parent: Node, substring: String) -> Node3D:
	if substring.to_upper() in parent.name.to_upper():
		return parent as Node3D
	for child in parent.get_children():
		var found = _find_node_containing_recursive(child, substring)
		if found:
			return found
	return null

func _setup_chairs3_interaction(chairs3_node: Node3D) -> void:
	var chair3_node = _find_node_by_name_recursive(chairs3_node, "CHAIR 3")
	if not chair3_node:
		chair3_node = _find_node_by_name_recursive(chairs3_node, "CHAIR_3")
		
	if chair3_node:
		chairs3_global_pos = chair3_node.global_position
		print("[Tutorial] Using custom CHAIR 3 node position: ", chairs3_global_pos)
		_disable_collisions_recursive(chairs3_node)
	else:
		super(chairs3_node)

func _adjust_chair_collisions(node: Node) -> void:
	if node is CollisionShape3D:
		var box_shape = BoxShape3D.new()
		# Stool is approx 0.4m x 0.65m x 0.4m in global space
		# Since CHAIRS_3 scale is 3.095, local size should be approx 0.13m x 0.21m x 0.13m
		box_shape.size = Vector3(0.13, 0.21, 0.13)
		node.shape = box_shape
		node.position = Vector3(0, 0.105, 0)
		print("[Tutorial] Swapped and adjusted chair collision shape size to: ", box_shape.size)
	for child in node.get_children():
		_adjust_chair_collisions(child)

func enter_chairs3_mode() -> void:
	if Global.is_tutorial_mode:
		if current_step != Step.WALK_TO_CHAIR3:
			print("[Tutorial] Blocked entering chairs3 mode: current step is ", current_step)
			return
			
		is_chairs3_mode = true
		is_sitting_animation_completed = false
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		
		original_camera_transform = player_camera.transform
		original_player_transform = player_body.global_transform
		
		player_body.velocity = Vector3.ZERO
		
		var col = player_body.get_node_or_null("CollisionShape3D")
		if col:
			col.disabled = true
			
		var sit_pos = chairs3_global_pos + Vector3(0, 0.3, 0)
		var chairs3_node = find_child("CHAIRS_3", true, false)
		
		var sit_node: Node3D = null
		if chairs3_node:
			sit_node = _find_node_by_name_recursive(chairs3_node, "SIT CHAIR3")
			if not sit_node:
				sit_node = _find_node_by_name_recursive(chairs3_node, "SIT_CHAIR3")
			if not sit_node:
				sit_node = _find_node_by_name_recursive(chairs3_node, "SIT")
			if not sit_node:
				sit_node = _find_node_containing_recursive(chairs3_node, "SIT")
		
		if sit_node:
			# Offset vertically by 0.3 meters so player sits on the stool properly
			sit_pos = sit_node.global_position + Vector3(0, 0.3, 0)
			
			# Snap rotation instantly at the start of the sitting animation to avoid visual spinning
			player_body.global_rotation.y = sit_node.global_rotation.y + (PI / 2.0)
			
			var tween = create_tween().set_parallel(true)
			tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			var target_camera_x = sit_node.rotation.x if sit_node.rotation.x != 0.0 else -0.2
			tween.tween_property(player_camera, "rotation:x", target_camera_x, 0.5)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await tween.finished
		else:
			sit_pos = chairs3_global_pos + Vector3(0, 0.3, 0)
			var tween = create_tween().set_parallel(true)
			tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			tween.tween_property(player_camera, "rotation:x", -0.2, 0.5)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			await tween.finished
			
		is_sitting_animation_completed = true
		# In tutorial mode, we do NOT show the pc_parts_popup.
		# The step transition is handled passively by _check_passive_step_triggers.
	else:
		await super()

func exit_chairs3_mode() -> void:
	super()
	is_sitting_animation_completed = false
	if _skip_assembly_btn:
		_skip_assembly_btn.visible = false
	_update_table_nodes_visibility_and_glow(Step.INTRO_APPROACH_TEACHER)

func _ensure_crimping_game_instantiated() -> void:
	var newly_created = (active_crimping_game == null)
	super()
	if newly_created and active_crimping_game:
		if active_crimping_game.has_signal("phase_changed"):
			if not active_crimping_game.phase_changed.is_connected(_on_crimping_phase_changed):
				active_crimping_game.phase_changed.connect(_on_crimping_phase_changed)

func _on_crimping_phase_changed(new_phase: String) -> void:
	if new_phase == "B":
		_start_step(Step.CRIMPING_T568B_ORDER)

func _spawn_single_draggable(data: PCComponentData) -> void:
	if is_part_allowed_in_tutorial(data.part_name):
		super(data)
	else:
		print("[Tutorial] Blocked spawning single draggable: ", data.part_name)

func _equip_part_by_index(index: int) -> void:
	var sm = get_state_manager()
	if sm and index >= 0 and index < sm.inventory.size():
		var data = sm.inventory[index]
		if not is_part_allowed_in_tutorial(data.part_name):
			print("[Tutorial] Blocked equipping part: ", data.part_name)
			return
	super(index)

func is_part_allowed_in_tutorial(part_name: String) -> bool:
	match current_step:
		Step.ASSEMBLY_MOTHERBOARD:
			return part_name == "Motherboard"
		Step.ASSEMBLY_CPU:
			return part_name == "CPU"
		Step.ASSEMBLY_COOLER:
			return part_name == "CPUCooler"
		Step.ASSEMBLY_RAM:
			return part_name == "RAM_000" or part_name == "RAM_001"
		Step.ASSEMBLY_PSU:
			return part_name == "PSU"
		Step.ASSEMBLY_STORAGE:
			return part_name == "SSD" or part_name == "HDD"
		Step.ASSEMBLY_PANEL:
			return part_name == "CasePanel"
	return false

func _spawn_3d_teacher() -> void:
	if not is_inside_tree():
		return
	teacher_3d = get_node_or_null("teacher tutorial")
	if teacher_3d and teacher_3d.is_inside_tree():
		print("[Tutorial] Found teacher model in scene!")
		
		# Set Y position based on current step (sit if explaining components)
		var standing_y = 2.486
		var sit_y = standing_y - 0.6
		
		var is_sitting_step = current_step >= Step.EXPLAIN_INTRO and current_step <= Step.EXPLAIN_OUTRO
		if is_sitting_step:
			teacher_3d.global_position.y = sit_y
		else:
			teacher_3d.global_position.y = standing_y
			

		
		# Optimise the CSGBox3D collision which causes massive physics lag when scaling
		var csg = teacher_3d.get_node_or_null("CSGBox3D") as CSGBox3D
		if csg:
			csg.use_collision = false # disable laggy CSG collision
			
			# Replace with a high-performance standard static body collider
			var static_body = StaticBody3D.new()
			var col_shape = CollisionShape3D.new()
			var box_shape = BoxShape3D.new()
			box_shape.size = csg.size
			col_shape.shape = box_shape
			col_shape.transform = csg.transform
			static_body.add_child(col_shape)
			teacher_3d.add_child(static_body)
			print("[Tutorial] Swapped CSGBox3D collision with dynamic standard StaticBody3D to prevent lag.")
		else:
			# Create a collider based on the bounding box of the teacher model mesh to prevent clipping
			var aabb = _get_aabb_recursive(teacher_3d)
			if aabb.size.length() > 0.1:
				var static_body = StaticBody3D.new()
				var col_shape = CollisionShape3D.new()
				var box_shape = BoxShape3D.new()
				
				var t_scale = teacher_3d.global_transform.basis.get_scale()
				var local_size = aabb.size
				local_size.x = max(local_size.x, 0.8 / t_scale.x)
				local_size.z = max(local_size.z, 0.8 / t_scale.z)
				box_shape.size = local_size
				
				col_shape.shape = box_shape
				col_shape.position = aabb.get_center()
				
				static_body.add_child(col_shape)
				teacher_3d.add_child(static_body)
				print("[Tutorial] Generated local StaticBody3D collider for teacher model based on AABB: ", local_size * t_scale)
		
		# Setup detection Area3D
		teacher_area = Area3D.new()
		var col = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 4.5
		col.shape = sphere
		teacher_area.add_child(col)
		add_child(teacher_area)
		teacher_area.global_position = teacher_3d.global_position
		
		teacher_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_teacher = true
				print("[Tutorial] Player is near teacher")
		)
		teacher_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_teacher = false
				print("[Tutorial] Player left teacher")
		)

		if use_animated_teacher:
			_install_animated_teacher()

## Replaces the static teacher mesh with the animated low-poly Sophie (idle, turns to face the
## player, gestures while the dialogue text types). The "teacher tutorial" node stays as the
## anchor, so positioning, the sit/stand tween, the collider and the proximity area still work.
func _install_animated_teacher() -> void:
	if not teacher_3d or teacher_3d.has_node("AnimatedSophie"):
		return
	var aabb := _get_aabb_recursive(teacher_3d)
	if aabb.size.y < 0.1:
		return
	var sophie := LowPolyHumanoid.new()
	sophie.name = "AnimatedSophie"
	sophie.apply_preset(&"sophie")
	sophie.body_height = aabb.size.y            # local units; the parent's scale makes it world-sized
	sophie.position = Vector3(aabb.get_center().x, aabb.position.y, aabb.get_center().z)
	sophie.look_target = player_body
	sophie.talk_source = _teacher_ui
	# Hide the original static meshes (kept in the scene so this can be switched off).
	for mesh in teacher_3d.find_children("*", "MeshInstance3D", true, false):
		(mesh as MeshInstance3D).visible = false
	teacher_3d.add_child(sophie)
	_add_teacher_chair(sophie)
	_apply_teacher_seat(current_step >= Step.EXPLAIN_INTRO and current_step <= Step.EXPLAIN_OUTRO)


## A chair under the animated Sophie (child of her, so it turns with her), shown while she sits.
func _add_teacher_chair(sophie: LowPolyHumanoid) -> void:
	var scene := load("res://assets/chair.glb") as PackedScene
	if scene == null:
		return
	var chair := scene.instantiate() as Node3D
	chair.name = "TeacherChair"
	sophie.add_child(chair)
	var inv := sophie.global_transform.affine_inverse()
	var box := AABB()
	var first := true
	for m in chair.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = inv * (m as MeshInstance3D).global_transform * (m as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first or box.size.y < 0.0001:
		chair.queue_free()
		return
	# Sophie's own units (she is built 1.86 tall): the seat just under her seated hips (0.53).
	var k := 0.49 / box.size.y
	chair.scale = Vector3.ONE * k
	var c := box.get_center()
	chair.position = Vector3(-c.x * k, -box.position.y * k, -c.z * k + 0.06)   # a little behind the hips
	chair.visible = false


## Explain steps: the animated Sophie sits on her chair; the old static model was just lowered instead.
func _apply_teacher_seat(sitting: bool) -> void:
	var sophie := teacher_3d.get_node_or_null("AnimatedSophie") as LowPolyHumanoid
	if sophie == null:
		teacher_3d.global_position.y = (2.486 - 0.6) if sitting else 2.486
		return
	teacher_3d.global_position.y = 2.486
	if sophie.seated != sitting:
		sophie.set_seated(sitting)
	var chair := sophie.get_node_or_null("TeacherChair") as Node3D
	if chair:
		chair.visible = sitting

func _draw_path_to(target: Vector3) -> void:
	_clear_path()
	path_target = target
	path_active = true
	path_flow_offset = 0.0
	
	var start = player_body.global_position
	start.y = player_body.global_position.y - 0.85 # slightly above floor
	
	var end = target
	end.y = start.y # keep flat on floor
	
	var dir = end - start
	var dist = dir.length()
	if dist < 1.0:
		return
		
	var dir_norm = dir.normalized()
	var step_dist = 0.8 # spacing between dots
	var num_dots = int(dist / step_dist)
	
	var mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.0, 0.75, 1.0, 0.8) # Premium Cyan glow
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	
	var sphere = SphereMesh.new()
	sphere.radius = 0.05
	sphere.height = 0.1
	sphere.material = mat
	
	for i in range(num_dots):
		var mesh_inst = MeshInstance3D.new()
		mesh_inst.mesh = sphere
		add_child(mesh_inst)
		var pos = start + dir_norm * (i * step_dist)
		mesh_inst.global_position = pos
		path_dots.append(mesh_inst)

func _clear_path() -> void:
	path_active = false
	for dot in path_dots:
		if is_instance_valid(dot):
			dot.queue_free()
	path_dots.clear()

func _animate_path(delta: float) -> void:
	if not path_active or path_dots.is_empty():
		return
		
	path_flow_offset += delta * 1.5 # Flow speed
	if path_flow_offset >= 0.8:
		path_flow_offset = 0.0
		
	var start = player_body.global_position
	start.y = player_body.global_position.y - 0.85
	
	var end = path_target
	end.y = start.y
	
	var dir = end - start
	var dist = dir.length()
	
	if dist < 0.5:
		# Hide dots when close to target to prevent NaN positions and coordinate stacking
		for dot in path_dots:
			if is_instance_valid(dot):
				dot.visible = false
		return
	else:
		for dot in path_dots:
			if is_instance_valid(dot):
				dot.visible = true
				
	var dir_norm = dir.normalized()
	var step_dist = 0.8
	
	for i in range(path_dots.size()):
		var dot = path_dots[i]
		if is_instance_valid(dot):
			var current_dist = (i * step_dist) + path_flow_offset
			var fade = 1.0
			if current_dist < 1.0:
				fade = current_dist
			elif current_dist > dist - 1.0:
				fade = (dist - current_dist)
			fade = clamp(fade, 0.0, 1.0)
			
			dot.transparency = 1.0 - (0.85 * fade)
				
			dot.global_position = start + dir_norm * current_dist

func _on_cable_type_selected(is_straight: bool) -> void:
	super(is_straight)
	if current_step == Step.CRIMPING_CHOOSE_TYPE:
		_start_step(Step.CRIMPING_EXPLAIN_TYPE)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		_clear_path()

func set_node_glow(node: Node, glow: bool, color: Color = Color(0.0, 0.8, 1.0)) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			if not glow:
				if node.has_meta("original_material"):
					node.set_surface_override_material(i, node.get_meta("original_material"))
				else:
					node.set_surface_override_material(i, null)
			else:
				var mat = node.get_active_material(i)
				if not mat:
					mat = StandardMaterial3D.new()
				if mat and mat is BaseMaterial3D:
					var dup_mat = mat.duplicate() as BaseMaterial3D
					dup_mat.emission_enabled = true
					dup_mat.emission = color
					dup_mat.emission_energy_multiplier = 3.0  # high glowing intensity
					node.set_surface_override_material(i, dup_mat)
	for child in node.get_children():
		set_node_glow(child, glow, color)

func _update_tutorial_blinking_highlights() -> void:
	# USB Device: cyan glow when current_step == Step.PICKUP_USB and usb_quest_state == USBQuestState.NOT_STARTED
	var usb_pickup_active = (current_step == Step.PICKUP_USB and usb_quest_state == USBQuestState.NOT_STARTED)
	if usb_node:
		set_node_blink_glow(usb_node, usb_pickup_active, Color(0.0, 0.85, 1.0))

	# USB Port: amber glow when current_step == Step.INSERT_USB and usb_quest_state == USBQuestState.HAS_USB
	var usb_insert_active = (current_step == Step.INSERT_USB and usb_quest_state == USBQuestState.HAS_USB)
	if usb_insert_node:
		if usb_insert_active:
			if usb_insert_node.get_child_count() == 0:
				var indicator = MeshInstance3D.new()
				var sphere = SphereMesh.new()
				sphere.radius = 0.12
				sphere.height = 0.24
				
				var mat = StandardMaterial3D.new()
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				mat.albedo_color = Color(1.0, 0.8, 0.0, 0.5)
				mat.emission_enabled = true
				mat.emission = Color(1.0, 0.8, 0.0)
				mat.emission_energy_multiplier = 4.0
				sphere.material = mat
				
				indicator.mesh = sphere
				usb_insert_node.add_child(indicator)
				indicator.position = Vector3.ZERO
				print("[Tutorial] Spawned glowing USB insert indicator mesh.")
			set_node_blink_glow(usb_insert_node, true, Color(1.0, 0.8, 0.0))
		else:
			set_node_blink_glow(usb_insert_node, false)
			for child in usb_insert_node.get_children():
				child.queue_free()

	# Router & PC Port glow when current_step == Step.CONNECT_ETHERNET_ROUTER and respective end is not plugged
	var router_active = (current_step == Step.CONNECT_ETHERNET_ROUTER and not rj45_main_router_plugged)
	var router_node = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not router_node: router_node = get_node_or_null("Router")
	if router_node:
		set_node_blink_glow(router_node, router_active, Color(0.0, 0.85, 1.0))

	var pc_active = (current_step == Step.CONNECT_ETHERNET_ROUTER and not rj45_main_pc_plugged)
	var pc_port = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not pc_port: pc_port = get_node_or_null("SnapZone_EthernetPort")
	if pc_port:
		set_node_blink_glow(pc_port, pc_active, Color(0.0, 0.85, 1.0))

	# RJ45 Cable Model: cyan glow when current_step == Step.CRIMPING_PICKUP_CABLE and not yet picked up
	var rj45_pickup_active = (current_step == Step.CRIMPING_PICKUP_CABLE and not Global.rj45_cable_built)
	var rj46_node = get_node_or_null("rj46")
	if rj46_node:
		set_node_blink_glow(rj46_node, rj45_pickup_active, Color(0.0, 0.85, 1.0))

func _spawn_floating_part(part_name: String) -> void:
	_cleanup_floating_part()
	
	var target_node = parts_map.get(part_name)
	if not target_node:
		printerr("[Tutorial] Floating part target not found in parts_map: ", part_name)
		return
		
	floating_part = Node3D.new()
	floating_part.name = "FloatingPart_" + part_name
	add_child(floating_part)
	
	# Instantiate standalone MOTHERBOARD.glb for motherboard step, duplicate others
	var mesh_dup: Node3D = null
	if part_name == "Motherboard":
		var standalone_scene = load("res://assets/PC_COMPONENTS MODELS/MOTHERBOARD.glb")
		if standalone_scene:
			mesh_dup = standalone_scene.instantiate()
			print("[Tutorial] Spawned standalone MOTHERBOARD.glb for presentation.")
			is_motherboard_detail_active = false
			_split_motherboard_ram_and_connectors(mesh_dup)
	
	if not mesh_dup:
		mesh_dup = target_node.duplicate()
		
	_set_visible_recursive(mesh_dup, true)
	mesh_dup.transform = Transform3D.IDENTITY
	
	# Center visual mesh around floating_part origin
	var aabb = _get_aabb_recursive(mesh_dup)
	var center = aabb.get_center()
	
	var size = aabb.size.length()
	var scale_multiplier = 1.0
	if size > 0.01:
		var target_sizes = {
			"Motherboard": 0.85,
			"CPU": 0.35,
			"CPUCooler": 0.55,
			"RAM_000": 0.45,
			"PSU": 0.55,
			"SSD": 0.4,
			"HDD": 0.45
		}
		var target_visual_size = target_sizes.get(part_name, 0.5)
		scale_multiplier = target_visual_size / size
		
	mesh_dup.scale = Vector3.ONE * scale_multiplier
	mesh_dup.position = -center * mesh_dup.scale
	
	floating_part.add_child(mesh_dup)
	
	# Position in front of the camera
	var camera = player_camera
	if camera:
		var cam_forward = -camera.global_transform.basis.z.normalized()
		var cam_up = camera.global_transform.basis.y.normalized()
		
		# Position closer (0.75m instead of 1.1m) to avoid clipping with table/teacher
		base_floating_pos = camera.global_position + (cam_forward * 0.75) + (cam_up * -0.02)
		
		# Find the table node to animate from
		var table_map = {
			"Motherboard": "PartsArea/MOTHERBOARD",
			"CPU": "PartsArea/PROCESSOR",
			"CPUCooler": "PartsArea/CPU FAN",
			"RAM_000": "PartsArea/RAM",
			"PSU": "PartsArea/PSU",
			"SSD": "PartsArea/SSD2",
			"HDD": "PartsArea/HDD2"
		}
		var table_node: Node3D = null
		if table_map.has(part_name):
			table_node = get_node_or_null(table_map[part_name])
			
		if table_node:
			# Start at table node's global position and rotation, scale tiny
			floating_part.global_position = table_node.global_position
			floating_part.global_rotation = table_node.global_rotation
			floating_part.scale = Vector3(0.001, 0.001, 0.001)
			
			# Capture rotation blending states for Quaternion slerp in _process
			spawn_start_quat = table_node.global_transform.basis.get_rotation_quaternion()
			var target_rot = camera.global_rotation + Vector3(deg_to_rad(15), deg_to_rad(15), 0.0)
			spawn_target_quat = Quaternion.from_euler(target_rot)
			rotation_blend_progress = 0.0
			is_blending_rotation = true
			
			is_animating_transition = true
			var tween = create_tween().set_parallel(true)
			
			# Smoothly rise and position in front of camera
			tween.tween_property(floating_part, "global_position", base_floating_pos, 1.2)\
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				
			# Smoothly scale up to 1.0 (relative to already-scaled child mesh)
			tween.tween_property(floating_part, "scale", Vector3.ONE, 1.2)\
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				
			# Spherical linear interpolation progress tween
			tween.tween_property(self, "rotation_blend_progress", 1.0, 1.2)\
				.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
				
			# Unlock controls and disable blending after rise completes
			tween.chain().tween_callback(func():
				is_animating_transition = false
				is_blending_rotation = false
			)
		else:
			# Fallback if no table node exists (immediate positioning)
			floating_part.global_position = base_floating_pos
			floating_part.global_transform.basis = camera.global_transform.basis
			floating_part.scale = Vector3.ONE
			floating_part.rotate(cam_up, deg_to_rad(15))
			floating_part.rotate(camera.global_transform.basis.x.normalized(), deg_to_rad(15))
			
	floating_time = 0.0

func _cleanup_floating_part() -> void:
	for node in active_highlight_nodes:
		if is_instance_valid(node):
			set_node_glow(node, false)
	active_highlight_nodes.clear()
	if floating_part and is_instance_valid(floating_part):
		floating_part.queue_free()
	floating_part = null
	is_dragging_part = false
	floating_time = 0.0
	is_motherboard_detail_active = false
	is_rotating_to_detail = false

func _split_motherboard_ram_and_connectors(mobo: Node3D) -> void:
	# Split Componentes_13 (RAM, SATA, 24Pin)
	var comp_13 = mobo.find_child("Componentes_13", true, false) as MeshInstance3D
	if comp_13 and comp_13.mesh:
		var orig_mesh = comp_13.mesh as ArrayMesh
		var orig_mat = comp_13.get_active_material(0)
		
		var split_result = _split_mesh_by_y_and_x(orig_mesh)
		var parent = comp_13.get_parent()
		
		# Create RAM slots
		var ram_inst = MeshInstance3D.new()
		ram_inst.name = "Componentes_13_RAM"
		ram_inst.mesh = split_result["ram"]
		ram_inst.transform = comp_13.transform
		if orig_mat:
			ram_inst.set_meta("original_material", orig_mat)
			ram_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(ram_inst)
		
		# Create SATA
		var sata_inst = MeshInstance3D.new()
		sata_inst.name = "Componentes_13_SATA"
		sata_inst.mesh = split_result["sata"]
		sata_inst.transform = comp_13.transform
		if orig_mat:
			sata_inst.set_meta("original_material", orig_mat)
			sata_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(sata_inst)
		
		# Create 24Pin
		var pin24_inst = MeshInstance3D.new()
		pin24_inst.name = "Componentes_13_24Pin"
		pin24_inst.mesh = split_result["pin24"]
		pin24_inst.transform = comp_13.transform
		if orig_mat:
			pin24_inst.set_meta("original_material", orig_mat)
			pin24_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(pin24_inst)
		
		# Create Other (unclassified parts of Componentes_13)
		if split_result.has("other") and split_result["other"].get_surface_count() > 0:
			var other_inst = MeshInstance3D.new()
			other_inst.name = "Componentes_13_Other"
			other_inst.mesh = split_result["other"]
			other_inst.transform = comp_13.transform
			if orig_mat:
				other_inst.set_meta("original_material", orig_mat)
				other_inst.set_surface_override_material(0, orig_mat)
			parent.add_child(other_inst)
		
		comp_13.visible = false
		
	# Split Componentes_8 (VGA, USB, LAN)
	var comp_8 = mobo.find_child("Componentes_8", true, false) as MeshInstance3D
	if comp_8 and comp_8.mesh:
		var orig_mesh = comp_8.mesh as ArrayMesh
		var orig_mat = comp_8.get_active_material(0)
		
		var split_result = _split_mesh_8(orig_mesh)
		var parent = comp_8.get_parent()
		
		# Create VGA
		var vga_inst = MeshInstance3D.new()
		vga_inst.name = "Componentes_8_VGA"
		vga_inst.mesh = split_result["vga"]
		vga_inst.transform = comp_8.transform
		if orig_mat:
			vga_inst.set_meta("original_material", orig_mat)
			vga_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(vga_inst)
		
		# Create USB
		var usb_inst = MeshInstance3D.new()
		usb_inst.name = "Componentes_8_USB"
		usb_inst.mesh = split_result["usb"]
		usb_inst.transform = comp_8.transform
		if orig_mat:
			usb_inst.set_meta("original_material", orig_mat)
			usb_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(usb_inst)
		
		# Create LAN
		var lan_inst = MeshInstance3D.new()
		lan_inst.name = "Componentes_8_LAN"
		lan_inst.mesh = split_result["lan"]
		lan_inst.transform = comp_8.transform
		if orig_mat:
			lan_inst.set_meta("original_material", orig_mat)
			lan_inst.set_surface_override_material(0, orig_mat)
		parent.add_child(lan_inst)
		
		# Create Other (audio jacks / unclassified parts of Componentes_8)
		if split_result.has("other") and split_result["other"].get_surface_count() > 0:
			var other_inst = MeshInstance3D.new()
			other_inst.name = "Componentes_8_Other"
			other_inst.mesh = split_result["other"]
			other_inst.transform = comp_8.transform
			if orig_mat:
				other_inst.set_meta("original_material", orig_mat)
				other_inst.set_surface_override_material(0, orig_mat)
			parent.add_child(other_inst)
		
		comp_8.visible = false

func _split_mesh_by_y_and_x(original_mesh: ArrayMesh) -> Dictionary:
	var orig_arrays = original_mesh.surface_get_arrays(0)
	var orig_vertices = orig_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var orig_indices = orig_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	
	# Prepare structures
	var ram_vertices = PackedVector3Array()
	var ram_indices = PackedInt32Array()
	var sata_vertices = PackedVector3Array()
	var sata_indices = PackedInt32Array()
	var pin24_vertices = PackedVector3Array()
	var pin24_indices = PackedInt32Array()
	var other_vertices = PackedVector3Array()
	var other_indices = PackedInt32Array()
	
	var has_normals = orig_arrays[Mesh.ARRAY_NORMAL] != null
	var has_tangents = orig_arrays[Mesh.ARRAY_TANGENT] != null
	var has_colors = orig_arrays[Mesh.ARRAY_COLOR] != null
	var has_uv = orig_arrays[Mesh.ARRAY_TEX_UV] != null
	var has_uv2 = orig_arrays[Mesh.ARRAY_TEX_UV2] != null
	
	var ram_normals = PackedVector3Array() if has_normals else null
	var ram_tangents = PackedFloat32Array() if has_tangents else null
	var ram_colors = PackedColorArray() if has_colors else null
	var ram_uv = PackedVector2Array() if has_uv else null
	var ram_uv2 = PackedVector2Array() if has_uv2 else null
	
	var sata_normals = PackedVector3Array() if has_normals else null
	var sata_tangents = PackedFloat32Array() if has_tangents else null
	var sata_colors = PackedColorArray() if has_colors else null
	var sata_uv = PackedVector2Array() if has_uv else null
	var sata_uv2 = PackedVector2Array() if has_uv2 else null
	
	var pin24_normals = PackedVector3Array() if has_normals else null
	var pin24_tangents = PackedFloat32Array() if has_tangents else null
	var pin24_colors = PackedColorArray() if has_colors else null
	var pin24_uv = PackedVector2Array() if has_uv else null
	var pin24_uv2 = PackedVector2Array() if has_uv2 else null
	
	var other_normals = PackedVector3Array() if has_normals else null
	var other_tangents = PackedFloat32Array() if has_tangents else null
	var other_colors = PackedColorArray() if has_colors else null
	var other_uv = PackedVector2Array() if has_uv else null
	var other_uv2 = PackedVector2Array() if has_uv2 else null
	
	var ram_map = {}
	var sata_map = {}
	var pin24_map = {}
	var other_map = {}
	
	for i in range(0, orig_indices.size(), 3):
		var v0_idx = orig_indices[i]
		var v1_idx = orig_indices[i+1]
		var v2_idx = orig_indices[i+2]
		
		var v0 = orig_vertices[v0_idx]
		
		# Classification rules
		var is_ram = v0.y <= 20.0 and v0.x >= 50.0 and v0.x < 100.0
		var is_pin24 = v0.y <= 20.0 and v0.x >= 100.0
		var is_sata = v0.y >= 68.0 and v0.x >= 50.0
		
		if is_ram:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not ram_map.has(idx):
					ram_map[idx] = ram_vertices.size()
					ram_vertices.append(orig_vertices[idx])
					if has_normals: ram_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						ram_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						ram_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						ram_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						ram_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: ram_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: ram_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: ram_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			ram_indices.append(ram_map[v0_idx])
			ram_indices.append(ram_map[v1_idx])
			ram_indices.append(ram_map[v2_idx])
		elif is_sata:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not sata_map.has(idx):
					sata_map[idx] = sata_vertices.size()
					sata_vertices.append(orig_vertices[idx])
					if has_normals: sata_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						sata_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						sata_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						sata_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						sata_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: sata_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: sata_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: sata_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			sata_indices.append(sata_map[v0_idx])
			sata_indices.append(sata_map[v1_idx])
			sata_indices.append(sata_map[v2_idx])
		elif is_pin24:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not pin24_map.has(idx):
					pin24_map[idx] = pin24_vertices.size()
					pin24_vertices.append(orig_vertices[idx])
					if has_normals: pin24_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						pin24_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						pin24_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						pin24_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						pin24_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: pin24_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: pin24_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: pin24_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			pin24_indices.append(pin24_map[v0_idx])
			pin24_indices.append(pin24_map[v1_idx])
			pin24_indices.append(pin24_map[v2_idx])
		else:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not other_map.has(idx):
					other_map[idx] = other_vertices.size()
					other_vertices.append(orig_vertices[idx])
					if has_normals: other_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: other_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: other_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: other_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			other_indices.append(other_map[v0_idx])
			other_indices.append(other_map[v1_idx])
			other_indices.append(other_map[v2_idx])
			
	var make_array = func(vertices, indices, normals, tangents, colors, uv, uv2):
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vertices
		arr[Mesh.ARRAY_INDEX] = indices
		if has_normals: arr[Mesh.ARRAY_NORMAL] = normals
		if has_tangents: arr[Mesh.ARRAY_TANGENT] = tangents
		if has_colors: arr[Mesh.ARRAY_COLOR] = colors
		if has_uv: arr[Mesh.ARRAY_TEX_UV] = uv
		if has_uv2: arr[Mesh.ARRAY_TEX_UV2] = uv2
		var m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
		
	return {
		"ram": make_array.call(ram_vertices, ram_indices, ram_normals, ram_tangents, ram_colors, ram_uv, ram_uv2),
		"sata": make_array.call(sata_vertices, sata_indices, sata_normals, sata_tangents, sata_colors, sata_uv, sata_uv2),
		"pin24": make_array.call(pin24_vertices, pin24_indices, pin24_normals, pin24_tangents, pin24_colors, pin24_uv, pin24_uv2),
		"other": make_array.call(other_vertices, other_indices, other_normals, other_tangents, other_colors, other_uv, other_uv2)
	}

func _split_mesh_8(original_mesh: ArrayMesh) -> Dictionary:
	var orig_arrays = original_mesh.surface_get_arrays(0)
	var orig_vertices = orig_arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var orig_indices = orig_arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	
	# Submeshes to create
	var vga_vertices = PackedVector3Array()
	var vga_indices = PackedInt32Array()
	var usb_vertices = PackedVector3Array()
	var usb_indices = PackedInt32Array()
	var lan_vertices = PackedVector3Array()
	var lan_indices = PackedInt32Array()
	var other_vertices = PackedVector3Array()
	var other_indices = PackedInt32Array()
	
	var has_normals = orig_arrays[Mesh.ARRAY_NORMAL] != null
	var has_tangents = orig_arrays[Mesh.ARRAY_TANGENT] != null
	var has_colors = orig_arrays[Mesh.ARRAY_COLOR] != null
	var has_uv = orig_arrays[Mesh.ARRAY_TEX_UV] != null
	var has_uv2 = orig_arrays[Mesh.ARRAY_TEX_UV2] != null
	
	var vga_normals = PackedVector3Array() if has_normals else null
	var vga_tangents = PackedFloat32Array() if has_tangents else null
	var vga_colors = PackedColorArray() if has_colors else null
	var vga_uv = PackedVector2Array() if has_uv else null
	var vga_uv2 = PackedVector2Array() if has_uv2 else null
	
	var usb_normals = PackedVector3Array() if has_normals else null
	var usb_tangents = PackedFloat32Array() if has_tangents else null
	var usb_colors = PackedColorArray() if has_colors else null
	var usb_uv = PackedVector2Array() if has_uv else null
	var usb_uv2 = PackedVector2Array() if has_uv2 else null
	
	var lan_normals = PackedVector3Array() if has_normals else null
	var lan_tangents = PackedFloat32Array() if has_tangents else null
	var lan_colors = PackedColorArray() if has_colors else null
	var lan_uv = PackedVector2Array() if has_uv else null
	var lan_uv2 = PackedVector2Array() if has_uv2 else null
	
	var other_normals = PackedVector3Array() if has_normals else null
	var other_tangents = PackedFloat32Array() if has_tangents else null
	var other_colors = PackedColorArray() if has_colors else null
	var other_uv = PackedVector2Array() if has_uv else null
	var other_uv2 = PackedVector2Array() if has_uv2 else null
	
	var vga_map = {}
	var usb_map = {}
	var lan_map = {}
	var other_map = {}
	
	for i in range(0, orig_indices.size(), 3):
		var v0_idx = orig_indices[i]
		var v1_idx = orig_indices[i+1]
		var v2_idx = orig_indices[i+2]
		
		var v0 = orig_vertices[v0_idx]
		
		# Classify triangle
		var is_vga = v0.y <= -76.0
		var is_lan = v0.y > -55.0 and v0.y <= -32.0 and v0.z < -35.0
		var is_usb = (v0.y > -76.0 and v0.y <= -55.0) or (v0.y > -55.0 and v0.y <= -32.0 and v0.z >= -35.0)
		
		if is_vga:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not vga_map.has(idx):
					vga_map[idx] = vga_vertices.size()
					vga_vertices.append(orig_vertices[idx])
					if has_normals: vga_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						vga_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						vga_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						vga_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						vga_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: vga_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: vga_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: vga_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			vga_indices.append(vga_map[v0_idx])
			vga_indices.append(vga_map[v1_idx])
			vga_indices.append(vga_map[v2_idx])
		elif is_lan:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not lan_map.has(idx):
					lan_map[idx] = lan_vertices.size()
					lan_vertices.append(orig_vertices[idx])
					if has_normals: lan_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						lan_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						lan_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						lan_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						lan_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: lan_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: lan_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: lan_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			lan_indices.append(lan_map[v0_idx])
			lan_indices.append(lan_map[v1_idx])
			lan_indices.append(lan_map[v2_idx])
		elif is_usb:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not usb_map.has(idx):
					usb_map[idx] = usb_vertices.size()
					usb_vertices.append(orig_vertices[idx])
					if has_normals: usb_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						usb_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						usb_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						usb_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						usb_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: usb_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: usb_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: usb_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			usb_indices.append(usb_map[v0_idx])
			usb_indices.append(usb_map[v1_idx])
			usb_indices.append(usb_map[v2_idx])
		else:
			for idx in [v0_idx, v1_idx, v2_idx]:
				if not other_map.has(idx):
					other_map[idx] = other_vertices.size()
					other_vertices.append(orig_vertices[idx])
					if has_normals: other_normals.append(orig_arrays[Mesh.ARRAY_NORMAL][idx])
					if has_tangents:
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 1])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 2])
						other_tangents.append(orig_arrays[Mesh.ARRAY_TANGENT][idx * 4 + 3])
					if has_colors: other_colors.append(orig_arrays[Mesh.ARRAY_COLOR][idx])
					if has_uv: other_uv.append(orig_arrays[Mesh.ARRAY_TEX_UV][idx])
					if has_uv2: other_uv2.append(orig_arrays[Mesh.ARRAY_TEX_UV2][idx])
			other_indices.append(other_map[v0_idx])
			other_indices.append(other_map[v1_idx])
			other_indices.append(other_map[v2_idx])
			
	var make_array = func(vertices, indices, normals, tangents, colors, uv, uv2):
		var arr = []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = vertices
		arr[Mesh.ARRAY_INDEX] = indices
		if has_normals: arr[Mesh.ARRAY_NORMAL] = normals
		if has_tangents: arr[Mesh.ARRAY_TANGENT] = tangents
		if has_colors: arr[Mesh.ARRAY_COLOR] = colors
		if has_uv: arr[Mesh.ARRAY_TEX_UV] = uv
		if has_uv2: arr[Mesh.ARRAY_TEX_UV2] = uv2
		var m = ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m
		
	return {
		"vga": make_array.call(vga_vertices, vga_indices, vga_normals, vga_tangents, vga_colors, vga_uv, vga_uv2),
		"usb": make_array.call(usb_vertices, usb_indices, usb_normals, usb_tangents, usb_colors, usb_uv, usb_uv2),
		"lan": make_array.call(lan_vertices, lan_indices, lan_normals, lan_tangents, lan_colors, lan_uv, lan_uv2),
		"other": make_array.call(other_vertices, other_indices, other_normals, other_tangents, other_colors, other_uv, other_uv2)
	}

func _tween_motherboard_transform(target_pos: Vector3, target_quat: Quaternion) -> void:
	target_detail_rotation = target_quat
	is_rotating_to_detail = true
	detail_rotation_progress = 0.0
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(self, "detail_rotation_progress", 1.0, 0.85)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if floating_part and is_instance_valid(floating_part):
		tween.tween_property(floating_part, "global_position", target_pos, 0.85)\
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.finished.connect(func():
		is_rotating_to_detail = false
	)

func _update_motherboard_mesh_highlight(node_name: String, color: Color, show_highlight: bool) -> void:
	if not floating_part or not is_instance_valid(floating_part):
		return
		
	# Turn off the previous highlights if active
	for node in active_highlight_nodes:
		if is_instance_valid(node):
			set_node_glow(node, false)
	active_highlight_nodes.clear()
		
	if not show_highlight or node_name == "":
		return
		
	var target_names = []
	if node_name == "Componentes_5":
		# CPU Socket is split into Componentes_4 and Componentes_5 in the model
		target_names = ["Componentes_4", "Componentes_5"]
	else:
		target_names = [node_name]
		
	active_highlight_color = color
	for t_name in target_names:
		var found = floating_part.find_child(t_name, true, false)
		if found and found is Node3D:
			active_highlight_nodes.append(found)
			set_node_glow(found, true, color)
		else:
			printerr("[Tutorial] Highlight sub-mesh node not found: ", t_name)

func _update_active_glow_pulse(node: Node, color: Color, pulse: float) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_surface_override_material(i)
			if mat and mat is BaseMaterial3D:
				# Pulse from 0.0 (completely off) to 8.0 (bright glow)
				mat.emission_energy_multiplier = 8.0 * pulse
	for child in node.get_children():
		_update_active_glow_pulse(child, color, pulse)

func _update_table_nodes_visibility_and_glow(new_step: Step) -> void:
	var table_map = {
		Step.EXPLAIN_MOTHERBOARD: "PartsArea/MOTHERBOARD",
		Step.EXPLAIN_CPU: "PartsArea/PROCESSOR",
		Step.EXPLAIN_COOLER: "PartsArea/CPU FAN",
		Step.EXPLAIN_RAM: "PartsArea/RAM",
		Step.EXPLAIN_PSU: "PartsArea/PSU",
		Step.EXPLAIN_SSD: "PartsArea/SSD2",
		Step.EXPLAIN_HDD: "PartsArea/HDD2",
		Step.EXPLAIN_PANEL: "PartsArea/PC_CASE"
	}
	
	# Reset all table nodes to visible and turn off glow
	for s in table_map:
		var path = table_map[s]
		var node = get_node_or_null(path)
		if node:
			_set_visible_recursive(node, true)
			set_node_blink_glow(node, false)
			
	# Hide the active floating component's table node
	if new_step in table_map and new_step != Step.EXPLAIN_PANEL:
		var active_path = table_map[new_step]
		var active_node = get_node_or_null(active_path)
		if active_node:
			_set_visible_recursive(active_node, false)
			
	# Enable glow for the PC Case during its explanation step
	if new_step == Step.EXPLAIN_PANEL:
		var case_node = get_node_or_null("PartsArea/PC_CASE")
		if case_node:
			set_node_blink_glow(case_node, true, Color(0.0, 0.9, 1.0))

func _look_at_active_component(delta: float) -> void:
	var camera = player_camera
	if not camera or not player_body:
		return
		
	var target_pos = Vector3.ZERO
	
	if current_step == Step.EXPLAIN_PANEL:
		var case_node = get_node_or_null("PartsArea/PC_CASE")
		if case_node:
			# Look higher (+0.35m) to tilt camera up, pushing case higher on screen and clearing dialogue box
			target_pos = case_node.global_position + Vector3(0, 0.35, 0)
	else:
		if floating_part and is_instance_valid(floating_part):
			target_pos = floating_part.global_position
		else:
			# Fallback to the table node position if the floating part is not spawned yet
			var table_map = {
				Step.EXPLAIN_MOTHERBOARD: "PartsArea/MOTHERBOARD",
				Step.EXPLAIN_CPU: "PartsArea/PROCESSOR",
				Step.EXPLAIN_COOLER: "PartsArea/CPU FAN",
				Step.EXPLAIN_RAM: "PartsArea/RAM",
				Step.EXPLAIN_PSU: "PartsArea/PSU",
				Step.EXPLAIN_SSD: "PartsArea/SSD2",
				Step.EXPLAIN_HDD: "PartsArea/HDD2"
			}
			if table_map.has(current_step):
				var node = get_node_or_null(table_map[current_step])
				if node:
					target_pos = node.global_position
					
	if target_pos == Vector3.ZERO:
		return
		
	var cam_pos = camera.global_position
	var to_target = target_pos - cam_pos
	if to_target.length() < 0.01:
		return
		
	var dir = to_target.normalized()
	
	# Target Y rotation for player body
	var target_y = atan2(-dir.x, -dir.z)
	# Target X rotation for player camera
	var target_x = asin(dir.y)
	
	# Smoothly interpolate rotations (yaw and pitch) using lerp_angle to avoid spinning glitches
	player_body.global_rotation.y = lerp_angle(player_body.global_rotation.y, target_y, delta * 3.5)
	camera.rotation.x = lerp_angle(camera.rotation.x, target_x, delta * 3.5)

func _animate_return(step: Step) -> void:
	if is_animating_transition:
		return
	is_animating_transition = true
	
	# Determine part name based on step
	var part_name = ""
	match step:
		Step.EXPLAIN_MOTHERBOARD: part_name = "Motherboard"
		Step.EXPLAIN_CPU: part_name = "CPU"
		Step.EXPLAIN_COOLER: part_name = "CPUCooler"
		Step.EXPLAIN_RAM: part_name = "RAM_000"
		Step.EXPLAIN_PSU: part_name = "PSU"
		Step.EXPLAIN_SSD: part_name = "SSD"
		Step.EXPLAIN_HDD: part_name = "HDD"
		
	# Find the table node to animate back to
	var table_map = {
		"Motherboard": "PartsArea/MOTHERBOARD",
		"CPU": "PartsArea/PROCESSOR",
		"CPUCooler": "PartsArea/CPU FAN",
		"RAM_000": "PartsArea/RAM",
		"PSU": "PartsArea/PSU",
		"SSD": "PartsArea/SSD2",
		"HDD": "PartsArea/HDD2"
	}
	var table_node: Node3D = null
	if table_map.has(part_name):
		table_node = get_node_or_null(table_map[part_name])
		
	if floating_part and is_instance_valid(floating_part) and table_node:
		var tween = create_tween().set_parallel(true)
		
		# Animate back to table position
		tween.tween_property(floating_part, "global_position", table_node.global_position, 0.8)\
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			
		# Scale down to zero
		tween.tween_property(floating_part, "scale", Vector3.ZERO, 0.8)\
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			
		# Rotate back to table rotation
		tween.tween_property(floating_part, "global_rotation", table_node.global_rotation, 0.8)\
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
			
		await tween.finished
		
	# Clean up the floating part
	_cleanup_floating_part()
	
	# Make the table node visible again immediately
	if table_node:
		_set_visible_recursive(table_node, true)
		
	is_animating_transition = false

func _play_sophie_stand_up() -> void:
	if not teacher_3d:
		return
		
	var standing_y = 2.486
	
	is_animating_transition = true
	if _teacher_ui:
		_teacher_ui.show_ui(false)
		
	var tween = create_tween()
	tween.tween_property(teacher_3d, "global_position:y", standing_y, 1.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	is_animating_transition = false
