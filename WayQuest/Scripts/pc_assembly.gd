# Scripts/pc_assembly.gd
extends Node3D

signal cable_type_chosen_in_tutorial

const TOUCH_CONTROLS_SCENE := preload("res://scenes/player/touch_controls.tscn")
const VIEWMODEL_ARMS_SCENE := preload("res://scenes/player/viewmodel_arms.tscn")

@export var debug_mode: bool = false
## Show the on-screen touch controls (and mobile behaviour) on desktop for testing.
@export var force_touch_controls: bool = false
## Build the outdoor campus and walking people around the classroom.
@export var outdoor_scenery_enabled: bool = true
## Keep the first-person arms in view all the time. Off by default: the hands only appear while
## interacting or holding something, then slide away.
@export var arms_always_visible: bool = false

var parts_map: Dictionary = {}
var is_assembly_mode: bool = false
var screen_material: BaseMaterial3D = null
var original_camera_transform: Transform3D
var original_player_transform: Transform3D
var mobile_pano_sphere: MeshInstance3D = null
var selected_part_name: String = ""
var _parts_list_visible: bool = true
var _parts_list_toggle_btn: Button = null
var assembly_start_ticks: int = 0
var cabling_start_ticks: int = 0
var crimping_start_ticks: int = 0
var assembly_logged: bool = false
var cabling_logged: bool = false
var crimping_logged: bool = false
var tracking_http: HTTPRequest = null

# Movement settings
@export var speed: float = 4.0
var sensitivity: float:
	get:
		var g = get_node_or_null("/root/Global")
		if g:
			var val = g.get("mouse_sensitivity")
			if val != null:
				return float(val)
		return 0.003
	set(v):
		var g = get_node_or_null("/root/Global")
		if g and g.get("mouse_sensitivity") != null:
			g.mouse_sensitivity = v

func _is_mobile() -> bool:
	if force_touch_controls:
		return true
	var g = get_node_or_null("/root/Global")
	if g:
		var val = g.get("is_mobile")
		if val != null:
			return bool(val)
	return false

func _global_get(prop_name: String, default_val = false):
	var g = get_node_or_null("/root/Global")
	if g:
		var val = g.get(prop_name)
		if val != null:
			return val
	return default_val

@onready var player_body: CharacterBody3D = $PlayerBody
@onready var player_camera: Camera3D = $PlayerBody/Camera3D

# Camera Zooming Variables
var target_fov: float = 65.0
const MIN_FOV: float = 30.0
const MAX_FOV: float = 75.0
const ZOOM_SPEED: float = 5.0

var _state_manager = null
func get_state_manager():
	if not _state_manager:
		var main_loop = Engine.get_main_loop()
		if main_loop and main_loop.root:
			_state_manager = main_loop.root.get_node_or_null("AssemblyStateManager")
	return _state_manager

var is_near_chair: bool = false
@onready var chair_area: Area3D = $"hay cher"

var is_near_rj45: bool = false
var is_looking_at_rj45: bool = false
var is_near_router: bool = false
var is_looking_at_router: bool = false
var is_near_pc_port: bool = false
var is_looking_at_pc_port: bool = false
var is_crimping_mode: bool = false
var active_crimping_game: Node = null
@onready var rj45_area: Area3D = $rj45

var is_near_chairs3: bool = false
var is_chairs3_mode: bool = false
var chairs3_global_pos: Vector3 = Vector3.ZERO
var pc_parts_popup: CanvasLayer = null

# USB Quest variables
var usb_node: Node3D = null
var usb_insert_node: Node3D = null
var is_near_usb: bool = false
var is_near_usb_insert: bool = false
var original_usb_scale: Vector3 = Vector3.ONE

enum USBQuestState { NOT_STARTED, HAS_USB, INSERTING, INSERTED }
var usb_quest_state: USBQuestState = USBQuestState.NOT_STARTED

var usb_detection_area: Area3D = null
var usb_insert_detection_area: Area3D = null

# UPS_Main & AssemblyArea state
var ups_main_power_on: bool = false
var ups_pc2_power_on: bool = false
var rj45_main_router_plugged: bool = false
var rj45_main_pc_plugged: bool = false
var no_boot_overlay: CanvasLayer = null

# OS Simulation trigger variables
var is_near_power_button: bool = false
var is_near_monitor: bool = false
var power_button_area: Area3D = null
var monitor_area: Area3D = null
var _power_button_is_hovered: bool = false
var _power_hover_rect: MeshInstance3D = null

# First-person arms (scenes/player/viewmodel_arms.tscn)
var _arms_node: Node3D = null
var _arms_anim_player: AnimationPlayer = null

# First-person movement/look component (Scripts/player/FirstPersonController.gd)
var _fp: FirstPersonController = null

# On-screen touch controls (scenes/player/touch_controls.tscn). All touch input is
# routed through the InputMap, so no per-button state lives here any more.
var _touch: TouchControls = null
# Kept (always null) because COC_BaseScript guards on it; the pause button is the
# shared "UI/PauseButton" created by _setup_pause_button() on every platform.
var _mobile_pause_btn: Button = null


var spawn_positions: Array[Vector3] = [
	Vector3(-8.5, 4.4, -11.5),
	Vector3(-8.0, 4.4, -11.5),
	Vector3(-7.5, 4.4, -11.5),
	Vector3(-7.0, 4.4, -11.5),
	Vector3(-6.5, 4.4, -11.5),
	Vector3(-6.0, 4.4, -11.5),
	Vector3(-5.5, 4.4, -11.5),
	Vector3(-5.0, 4.4, -11.5)
]

## True while the player has shown the cursor with Tab (the camera stops turning, the mouse can click the HUD).
var cursor_free: bool = false


## Tab shows or hides the mouse cursor. Only from walking around: menus, monitors and the assembly mode
## already show it. Not on touch devices.
func _toggle_cursor() -> void:
	if DisplayServer.get_name() == "headless" or Global.is_mobile:
		return
	var capturing := Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED
	if not capturing and not cursor_free:
		return
	cursor_free = capturing
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE if cursor_free else Input.MOUSE_MODE_CAPTURED)
	var cross := get_node_or_null("UI/Crosshair") as CanvasItem
	if cross:
		cross.visible = not cursor_free
	GameAudio.play("toggle_on" if cursor_free else "toggle_off", -8.0)
	if has_method("_show_free_toast"):
		call("_show_free_toast", "Cursor shown. Press Tab to hide it." if cursor_free else "Cursor hidden.", 1.6)


func _ready() -> void:
	FreeBuildWorkshop.ensure_actions()
	# Enable mouse capture for room exploration
	if DisplayServer.get_name() != "headless":
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		
	# Set up ReturnButton
	var return_btn = get_node_or_null("UI/ReturnButton")
	if return_btn and return_btn is Button:
		return_btn.pressed.connect(_on_return_button_pressed)
		
	# Shared first-person movement/look component, then the arms that follow its camera
	_setup_first_person_controller()
	_apply_standard_spawn()
	_setup_player_arms()
	
	# Ensure ServerCables generator is attached to Set if present
	var set_node = get_node_or_null("Set")
	if set_node:
		var server_cables = set_node.get_node_or_null("ServerCables")
		if not server_cables:
			server_cables = ServerCables.new()
			server_cables.name = "ServerCables"
			set_node.add_child(server_cables)
	
	# The old 360 photo backdrop is gone: the world outside the windows is built by OutdoorScenery.
	
	# Dynamic environment overrides on mobile to prevent pitch black rooms
	if _is_mobile():
		var env_node = get_node_or_null("WorldEnvironment")
		if env_node and env_node.environment:
			env_node.environment = env_node.environment.duplicate()
			env_node.environment.background_mode = Environment.BG_COLOR
			env_node.environment.background_color = Color(0.04, 0.08, 0.18) # Dark blue backdrop
			env_node.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
			env_node.environment.ambient_light_color = Color(0.65, 0.70, 0.75) # Bright interior ambient fill
			env_node.environment.ambient_light_energy = 1.2
			print("[PC Assembly] Applied mobile environment fallback (solid clear/ambient light color)")
		
	# Mobile Touch Controls
	var is_mobile = _is_mobile()
	if is_mobile and DisplayServer.get_name() != "headless":
		_setup_mobile_controls()
		_reset_joystick_state()
		
	_initialize_pc_case()
	_setup_design_pcs()
	_setup_pause_button()
	if get_node_or_null("UI") and not get_node("UI").has_node("HudPolish"):
		var polish := HudPolish.new()
		polish.name = "HudPolish"
		get_node("UI").add_child(polish)
	_setup_outdoor_scenery()
	_setup_parts_list_toggle()
	_setup_server_room_components()
	_setup_ups_main_default_visuals()
	
	# Explicitly call clear_all_holograms to disable all collision shapes initially
	clear_all_holograms()
	
	if chair_area:
		# Add a collision shape programmatically so it can detect the player
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 4.0 # 4.0 * 0.6 = 2.4 meters radius in the world, making it very comfortable to trigger
		col_shape.shape = sphere
		chair_area.add_child(col_shape)
		
		# Connect signals
		chair_area.body_entered.connect(_on_chair_body_entered)
		chair_area.body_exited.connect(_on_chair_body_exited)

	if rj45_area:
		# Add a programmatically larger collision shape to make it easier to sit and pick up the crimped cable
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 3.0
		col_shape.shape = sphere
		rj45_area.add_child(col_shape)
		
		rj45_area.body_entered.connect(_on_rj45_body_entered)
		rj45_area.body_exited.connect(_on_rj45_body_exited)
	
	# Automatically generate solid collisions for the room's walls, floor, and furniture.
	# Supports both "schoolroom1_chartables" and "schoolroom1_nochairs" room model variations.
	var env_nodes_to_collide := ["schoolroom1_chartables", "schoolroom1_nochairs", "TABLE_2", "DOOR"]
	for env_node_name in env_nodes_to_collide:
		var env_node = get_node_or_null(env_node_name)
		if env_node:
			_generate_collisions_recursive(env_node)
			print("[PC Assembly] Generated collisions for: ", env_node_name)
		else:
			print("[PC Assembly] Environment node not found (skipped): ", env_node_name)
	
	# Explicitly disable any collisions on CHAIRS_2 to prevent the player from getting stuck
	var chairs2 = find_child("CHAIRS_2", true, false)
	if chairs2:
		_disable_collisions_recursive(chairs2)
		print("[PC Assembly] Disabled collisions for CHAIRS_2")
	
	# Dynamic setup for CHAIRS_3 node if present in the scene
	var chairs3 = find_child("CHAIRS_3", true, false)
	if chairs3:
		_setup_chairs3_interaction(chairs3)
	
	# Auto-populate the inventory with all parts if it is empty so the player already has them
	var sm = get_state_manager()
	if sm and sm.inventory.is_empty():
		if not scene_file_path.ends_with("COC_Base.tscn") or Global.is_free_build:
			_prepopulate_inventory_for_testing()
			
	# In headless mode (testing), spawn all draggables right away
	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	update_hud()
	
	# Initialize RJ45 port snap zones programmatically
	_setup_ethernet_cabling_zones()
	
	# Align the VGA-style connector horizontally
	var vga_node = get_node_or_null("schoolroom1_chartables/Node_0/Assembly-38/Node18")
	if not vga_node:
		vga_node = get_node_or_null("schoolroom1_nochairs/Node_0/Assembly-38/Node18")
	if vga_node:
		vga_node.rotate_object_local(Vector3.FORWARD, deg_to_rad(90))
	
	# Initialize rj46 visibility on table
	if Global.is_rj45_crimped and not Global.rj45_cable_built:
		if has_node("rj46"):
			$rj46.visible = true
	else:
		if has_node("rj46"):
			$rj46.visible = false
			
	# Hide the static decorator cables model so they don't appear incorrectly in the room
	if has_node("cables"):
		$cables.visible = false

	# Keep reference PC model in AssemblyArea visible during gameplay
	var editor_pc_model = get_node_or_null("AssemblyArea/Sketchfab_Model")
	if editor_pc_model:
		editor_pc_model.visible = true
			
	# Instantiate and attach our modular CableManager
	var cm_script = load("res://Scripts/CableManager.gd")
	if cm_script:
		var cm = Node3D.new()
		cm.name = "CableManager"
		cm.set_script(cm_script)
		add_child(cm)

	# Reparent USB INSERT so it doesn't get hidden/freed when USB is picked up
	usb_node = get_node_or_null("AssemblyArea/USB_PC")
	if not usb_node: usb_node = get_node_or_null("AssemblyArea/USB")
	if usb_node:
		original_usb_scale = usb_node.global_transform.basis.get_scale()
		usb_insert_node = usb_node.get_node_or_null("USB INSERT")
		if usb_insert_node:
			var insert_global_transform = usb_insert_node.global_transform
			usb_node.remove_child(usb_insert_node)
			$AssemblyArea.add_child(usb_insert_node)
			usb_insert_node.global_transform = insert_global_transform
			print("[USB] Reparented USB INSERT to AssemblyArea")

	# Create trigger Area3D for USB pickup
	if usb_node:
		usb_detection_area = Area3D.new()
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.0 # Adjusted to a balanced range of 2.0
		col_shape.shape = sphere
		usb_detection_area.add_child(col_shape)
		add_child(usb_detection_area)
		usb_detection_area.global_position = usb_node.global_position
		
		# Connect signals
		usb_detection_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_usb = true
		)
		usb_detection_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_usb = false
		)

	# Create trigger Area3D for USB INSERT
	if usb_insert_node:
		usb_insert_detection_area = Area3D.new()
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.5 # Adjusted to a balanced range of 2.5
		col_shape.shape = sphere
		usb_insert_detection_area.add_child(col_shape)
		add_child(usb_insert_detection_area)
		usb_insert_detection_area.global_position = usb_insert_node.global_position
		
		# Connect signals
		usb_insert_detection_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_usb_insert = true
		)
		usb_insert_detection_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_usb_insert = false
		)

	# Setup trigger area for POWER BUTTON
	var p_btn_node = get_node_or_null("AssemblyArea/POWER BUTTON")
	if p_btn_node:
		power_button_area = Area3D.new()
		var col_shape = CollisionShape3D.new()
		var sphere = SphereShape3D.new()
		sphere.radius = 2.5 # Adjusted to a balanced range of 2.5
		col_shape.shape = sphere
		power_button_area.add_child(col_shape)
		add_child(power_button_area)
		power_button_area.global_position = p_btn_node.global_position
		
		power_button_area.body_entered.connect(func(body):
			if body == player_body:
				is_near_power_button = true
		)
		power_button_area.body_exited.connect(func(body):
			if body == player_body:
				is_near_power_button = false
		)
		
		# Add a StaticBody3D + collision to the PowerButtonMesh so raycasts detect it
		var p_btn_mesh = p_btn_node.get_node_or_null("PowerButtonMesh") as MeshInstance3D
		if p_btn_mesh and not p_btn_mesh.has_node("StaticBody3D"):
			var static_body = StaticBody3D.new()
			static_body.name = "StaticBody3D"
			var btn_col = CollisionShape3D.new()
			var cyl = CylinderShape3D.new()
			cyl.radius = 0.08
			cyl.height = 0.06
			btn_col.shape = cyl
			static_body.add_child(btn_col)
			p_btn_mesh.add_child(static_body)
			
		# Create the hover highlight rectangle (BoxMesh surrounding the button)
		if p_btn_mesh:
			_power_hover_rect = MeshInstance3D.new()
			_power_hover_rect.name = "PowerHoverRect"
			var box_mesh = BoxMesh.new()
			box_mesh.size = Vector3(0.22, 0.08, 0.22)
			_power_hover_rect.mesh = box_mesh
			
			var hover_rect_mat = StandardMaterial3D.new()
			hover_rect_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			hover_rect_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			hover_rect_mat.albedo_color = Color(0.2, 0.8, 1.0, 0.0) # starts fully invisible
			_power_hover_rect.set_material_override(hover_rect_mat)
			
			p_btn_mesh.add_child(_power_hover_rect)
			_power_hover_rect.position = Vector3(0, 0.01, 0)
		
		# Apply idle red glow immediately at scene start
		call_deferred("_apply_power_button_idle_material")

	# Setup trigger area for Monitor (positioned near AssemblyArea where monitor physically is)
	monitor_area = Area3D.new()
	var monitor_col_shape = CollisionShape3D.new()
	var monitor_sphere = SphereShape3D.new()
	monitor_sphere.radius = 2.5 # Adjusted to a balanced range of 2.5
	monitor_col_shape.shape = monitor_sphere
	monitor_area.add_child(monitor_col_shape)
	add_child(monitor_area)
	monitor_area.global_position = $AssemblyArea.global_position
	
	# is_near_monitor is set every frame from is_aiming_at_main_monitor() (aim at the real screen).

	# Connect Global signal to trigger success audio chime on OS completion
	if not Global.os_installed_completed.is_connected(_on_os_installed_completed):
		Global.os_installed_completed.connect(_on_os_installed_completed)

	# Sync local usb quest state on load
	usb_quest_state = Global.usb_quest_state as USBQuestState

	# If PC is already powered on (e.g. returning from monitor), restore power state
	if Global.is_pc_power_on:
		call_deferred("_set_pc_power_visuals", true)
		
	# Restore player transform so they remain standing exactly in front of the monitor
	if Global.has_saved_player_transform and player_body:
		player_body.global_transform = Global.saved_player_transform
		Global.has_saved_player_transform = false
	elif player_body:
		var start_node = find_child("player_start", true, false)
		if not start_node:
			start_node = find_child("PlayerStart", true, false)
		if start_node:
			player_body.global_transform = start_node.global_transform
			print("[PC Assembly] Spawning player at player_start position: ", start_node.global_position)
			
	tracking_http = HTTPRequest.new()
	add_child(tracking_http)
	tracking_http.request_completed.connect(_on_tracking_request_completed)


func _on_chair_body_entered(body: Node3D) -> void:
	if body == player_body:
		is_near_chair = true

func _on_chair_body_exited(body: Node3D) -> void:
	if body == player_body:
		is_near_chair = false

# -------------------------------------------------------
# PSX First-Person Arms
# -------------------------------------------------------
## The scenes scale PlayerBody non-uniformly (e.g. 0.8, 4.63, 0.8) to make it tall. Godot physics
## does not support non-uniform scale on collision shapes: the capsule's rounded ends become
## stretched, and the player slid up wall baseboards / ledges (about 1 unit "climb" on the north
## wall of the classroom) and could clip into geometry. Bake the scale into the shape and the
## camera offset instead so the body has scale 1; world-space size and eye height stay the same.
func _normalize_player_body_scale() -> void:
	if not player_body:
		return
	var sc := player_body.scale
	if sc.is_equal_approx(Vector3.ONE):
		return
	var scale_basis := Basis.from_scale(sc)
	var radial := (sc.x + sc.z) * 0.5
	for child in player_body.get_children():
		if child is CollisionShape3D:
			var col := child as CollisionShape3D
			if col.shape is CapsuleShape3D:
				var cap := (col.shape as CapsuleShape3D).duplicate() as CapsuleShape3D
				cap.radius *= radial
				cap.height *= sc.y
				col.shape = cap
			elif col.shape is SphereShape3D:
				var sph := (col.shape as SphereShape3D).duplicate() as SphereShape3D
				sph.radius *= radial
				col.shape = sph
			col.position = scale_basis * col.position
		elif child is Camera3D:
			var cam := child as Camera3D
			cam.position = scale_basis * cam.position
			cam.scale = Vector3.ONE                  # a camera ignores scale anyway; keep it clean
		elif child is Node3D:
			var n := child as Node3D
			n.transform = Transform3D(scale_basis * n.basis, scale_basis * n.position)
	player_body.scale = Vector3.ONE


## Procedural campus (sky, lawn, trees, buildings, people walking around) seen through the windows.
func _setup_outdoor_scenery() -> void:
	if not outdoor_scenery_enabled or DisplayServer.get_name() == "headless" or has_node("OutdoorScenery"):
		return
	var scenery := OutdoorScenery.new()
	scenery.name = "OutdoorScenery"
	add_child(scenery)
	# The classroom itself: lighting, floor, decor (only where the classroom model is present).
	if get_node_or_null("schoolroom1_nochairs") and not has_node("RoomUpgrade"):
		var room := RoomUpgrade.new()
		room.name = "RoomUpgrade"
		add_child(room)

func _setup_first_person_controller() -> void:
	if not player_body or not player_camera:
		return
	_normalize_player_body_scale()
	_fp = player_body.get_node_or_null("FPController") as FirstPersonController
	if _fp == null:
		_fp = FirstPersonController.new()
		_fp.name = "FPController"
		player_body.add_child(_fp)
	_fp.body = player_body
	_fp.camera = player_camera
	_fp.walk_speed = speed
	player_body.add_to_group("player")

## Every mission and mode starts in the same place: the back of the room, in the aisle, facing the board.
const STANDARD_SPAWN := Vector3(-2.15, 5.7, 19.71)


func _apply_standard_spawn() -> void:
	if player_body == null or player_camera == null:
		return
	player_body.global_position = STANDARD_SPAWN
	player_body.rotation = Vector3.ZERO
	player_body.velocity = Vector3.ZERO
	player_camera.rotation = Vector3.ZERO


## True when all nine core parts are installed in the PC.
func _pc_fully_assembled() -> bool:
	var sm = get_state_manager()
	if sm == null:
		return false
	for part_name in ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]:
		if not sm.is_part_installed(part_name):
			return false
	return true


## True when the crosshair is on the PC's USB port (within reach).
func _aiming_at_usb_port() -> bool:
	if hovered_server_button == "USB_PC":
		return true
	var target: Node3D = usb_insert_node
	if target == null:
		target = get_node_or_null("AssemblyArea/USB_PC") as Node3D
	if target == null or player_camera == null:
		return false
	var to := target.global_position - player_camera.global_position
	return to.length() < 6.0 and (-player_camera.global_transform.basis.z).dot(to.normalized()) > 0.8


func _setup_player_arms() -> void:
	if not player_camera or DisplayServer.get_name() == "headless":
		return
	var arms := VIEWMODEL_ARMS_SCENE.instantiate() as ViewmodelArms
	arms.name = "ViewmodelArms"
	# PlayerBody is scaled (0.8, 4.63, 0.8); the camera chain ends up ~0.8 per axis in world units.
	arms.view_scale = 0.8
	arms.camera = player_camera
	arms.controller = _fp
	add_child(arms)
	_arms_node = arms
	_arms_anim_player = arms.anim_player

func _apply_arms_materials(node: Node, tex: Texture2D) -> void:
	if node is MeshInstance3D and node.mesh:
		for i in range(node.mesh.get_surface_count()):
			var mat = StandardMaterial3D.new()
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			if tex:
				mat.albedo_texture = tex
			mat.albedo_color = Color(1, 1, 1, 1)
			# Render on top of everything — critical for FPS view-model arms
			mat.render_priority = 100
			mat.no_depth_test = true
			mat.flags_transparent = false
			node.set_surface_override_material(i, mat)
	for child in node.get_children():
		_apply_arms_materials(child, tex)

func _set_arms_visible(visible_state: bool, anim_name: String = "") -> void:
	if not _arms_node:
		return
	var arms_vm := _arms_node as ViewmodelArms
	if arms_vm:
		if arms_vm.is_shown() != visible_state:
			arms_vm.set_shown(visible_state)
	elif _arms_node.visible != visible_state:
		_arms_node.visible = visible_state
	if not _arms_anim_player:
		return
	# Let a one-shot action (Use, Push, Insert, Plug, Pickup) finish before returning to rest/grab poses.
	if arms_vm and arms_vm.is_action_playing():
		return
	if _arms_anim_player.current_animation == "Use" and _arms_anim_player.is_playing():
		return
	if visible_state:
		# Pick the best available animation for the requested state
		var candidates: Array[String] = []
		if anim_name != "":
			candidates.append(anim_name)
		# Fallback chain for grabbing state
		if anim_name in ["grab", "Grab", "hold"]:
			candidates.append_array(["Grab.R", "Grab.L", "Rest", "Relax"])
		else:
			candidates.append_array(["Rest", "Relax", "finger_gun_idle"])
		for candidate in candidates:
			if _arms_anim_player.has_animation(candidate):
				# assigned_animation, not current_animation: a finished one-shot clip (Grab.R) holds
				# its last pose and must not be restarted every frame (the right arm kept twitching).
				if _arms_anim_player.assigned_animation != candidate:
					_arms_anim_player.play(candidate)
				break


func _generate_collisions_recursive(node: Node) -> void:
	if node is MeshInstance3D:
		# Automatically generate static collision for the environment mesh
		node.create_trimesh_collision()
	for child in node.get_children():
		_generate_collisions_recursive(child)

func _get_global_scale_recursive(node: Node3D) -> Vector3:
	var s = node.scale
	var p = node.get_parent()
	while p and p is Node3D:
		s *= p.scale
		p = p.get_parent()
	return s

func _setup_design_pcs() -> void:
	var pc_scene_path := "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
	var pc_scene = load(pc_scene_path)
	if not pc_scene:
		printerr("[PC Assembly] Failed to load design PC model at: ", pc_scene_path)
		return
		
	var original_screen_mat = screen_material
	var pc_node_names = ["pc_1", "pc_2", "pc_3", "pc_4", "pc_5", "pc_6", "pc_7", "pc_8", "pc_9", "pc_10", "pc_11", "pc_12"]
	for node_name in pc_node_names:
		var parent_node = get_node_or_null(node_name)
		if parent_node:
			# Remove any previously instantiated design model instance
			for child in parent_node.get_children():
				if child.name.begins_with("Sketchfab") or child.name.begins_with("DesignPCModel"):
					child.queue_free()
				
			var pc_instance = pc_scene.instantiate()
			pc_instance.name = "DesignPCModel"
			pc_instance.scale = Vector3(0.12, 0.12, 0.12)
			
			if node_name in ["pc_5", "pc_6", "pc_7", "pc_8"]:
				if parent_node.transform.basis.z.z < 0:
					pc_instance.rotation_degrees.y += 180.0
				
			# Apply textures programmatically to all submeshes
			_apply_textures(pc_instance)
			parent_node.add_child(pc_instance)
			print("[PC Assembly] Instantiated design PC model in ", node_name)
			
	# Restore the main workstation monitor's screen_material reference
	screen_material = original_screen_mat

func _setup_pause_button() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node:
		return
		
	if ui_node.has_node("PauseButton"):
		return
		
	var btn = TextureButton.new()
	btn.name = "PauseButton"
	btn.texture_normal = load("res://assets/Pause_Icon.png")
	
	# Sized 65x65 matching mobile pause circle
	btn.custom_minimum_size = Vector2(65, 65)
	btn.ignore_texture_size = true
	btn.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
	
	btn.anchor_left = 1.0
	btn.anchor_right = 1.0
	btn.anchor_top = 0.0
	btn.anchor_bottom = 0.0
	
	# Margin 24px from top and right, shifted slightly left
	btn.offset_left = -89
	btn.offset_top = 24
	btn.offset_right = -24
	btn.offset_bottom = 89
	
	btn.mouse_filter = Control.MOUSE_FILTER_STOP
	
	btn.mouse_entered.connect(func():
		var tween = create_tween()
		tween.tween_property(btn, "scale", Vector2(1.1, 1.1), 0.1)
		btn.pivot_offset = btn.size / 2
	)
	btn.mouse_exited.connect(func():
		var tween = create_tween()
		tween.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1)
		btn.pivot_offset = btn.size / 2
	)
	btn.pressed.connect(func():
		Global.play_click()
		open_pause_menu()
	)
	
	ui_node.add_child(btn)

func open_pause_menu() -> void:
	if get_node_or_null("PauseMenuCanvas") != null:
		return
		
	var PauseMenuClass = load("res://Scripts/pause_menu.gd")
	if not PauseMenuClass:
		printerr("[PC Assembly] Failed to load pause_menu.gd")
		return
		
	var menu = PauseMenuClass.new()
	menu.name = "PauseMenuCanvas"
	add_child(menu)

func _initialize_pc_case() -> void:
	var pc_model = $AssemblyArea.get_node_or_null("Sketchfab_Model")
	if not pc_model:
		var glb_path := "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
		var pc_scene = load(glb_path)
		if not pc_scene:
			print("ERROR: Failed to load PC GLB model at: ", glb_path)
			return
			
		pc_model = pc_scene.instantiate()
		pc_model.name = "Sketchfab_Model"
		pc_model.scale = Vector3(0.5, 0.5, 0.5)
		_apply_textures(pc_model)
		$AssemblyArea.add_child(pc_model)
	else:
		_apply_textures(pc_model)
	
	# Map English part names to Spanish GLB node names
	var part_glb_mappings: Dictionary = {
		"Motherboard": "Placa",
		"CPU": "Microprocesador",
		"CPUCooler": "DisipadorConVentilador",
		"RAM_000": "RAM_000",
		"RAM_001": "RAM_001",
		"PSU": "FuenteDePoderATX",
		"SSD": "SSD",
		"HDD": "HDD",
		"CasePanel": "TapaCase"
	}
	for english_name in part_glb_mappings:
		var glb_node_name = part_glb_mappings[english_name]
		var found = _find_node_recursive(pc_model, glb_node_name)
		if found:
			found.name = english_name
			parts_map[english_name] = found
			
	# Programmatically create SnapZones for each part
	var sm = get_state_manager()
	for pname in parts_map:
		var part_node: Node3D = parts_map[pname]
		var parent = part_node.get_parent()
		if not parent:
			continue
			
		# Check if snap zone already exists
		var snap_zone_name: String = "SnapZone_" + pname
		if has_node(snap_zone_name):
			continue
			
		var snap_zone := Area3D.new()
		snap_zone.name = snap_zone_name
		snap_zone.set_script(load("res://Scripts/SnapZone.gd"))
		snap_zone.set("part_name", pname)
		snap_zone.set("target_node", part_node)
		
		# Set specific collision settings for direct raycast targeting
		snap_zone.collision_layer = 16 # Layer 5 (for crosshair raycasts)
		snap_zone.collision_mask = 0
		
		# Add to the scene root (self) to keep global scale at (1, 1, 1)
		# This prevents Godot physics raycast scaling bugs.
		add_child(snap_zone)
		
		# Align SnapZone transform with the target node's global transform (scale 1)
		snap_zone.global_transform = Transform3D(part_node.global_transform.basis.orthonormalized(), part_node.global_position)
		
		# Calculate exact scale recursively to get accurate size in meters
		var g_scale = _get_global_scale_recursive(part_node)
		
		# Calculate the AABB of the target part mesh in local space
		var aabb = _get_aabb_recursive(part_node)
		var center = aabb.get_center()
		
		# Create a BoxShape3D
		var col_shape := CollisionShape3D.new()
		col_shape.name = "CollisionShape3D" # Explicitly name the shape node so SnapZone can fetch it
		var box := BoxShape3D.new()
		col_shape.shape = box
		
		# Set size directly in global meters (at least 0.6m in all directions)
		var global_size = Vector3(
			max(aabb.size.x * g_scale.x, 0.6),
			max(aabb.size.y * g_scale.y, 0.6),
			max(aabb.size.z * g_scale.z, 0.6)
		)
		box.size = global_size
		
		# Add collider shape as a child of snap_zone first
		snap_zone.add_child(col_shape)
		# Position the box collider at the global center of the mesh AABB
		# Since snap_zone scale is 1, we can set its global position directly
		col_shape.global_position = part_node.global_transform * center
		
		# Set initial visibility of target mesh
		if scene_file_path.ends_with("COC_Base.tscn"):
			part_node.visible = true
		elif sm:
			part_node.visible = sm.is_part_installed(pname)

func _apply_textures(node: Node) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_active_material(i)
			if mat and mat is BaseMaterial3D:
				var dup_mat = mat.duplicate() as BaseMaterial3D
				var mat_name = mat.resource_name
				var tex_path := ""
				var normal_path := ""
				
				if "Pantalla" in mat_name:
					screen_material = dup_mat
					# Monitor starts as a black screen (off) initially
					dup_mat.albedo_color = Color(0, 0, 0, 1)
					dup_mat.albedo_texture = null
				elif "ElementosEstaticos" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeElementosEstaticos.png"
				elif "TapaCase" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeTapaCase.png"
				elif "HDDSSD" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeHDDySSD.png"
				elif "GT_MemoriaRAM" in mat_name or "RAM" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeRam.png"
					normal_path = "res://assets/computer-parts/textures/RAM_NM.png"
				elif "MOBO" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeMOBO.png"
					normal_path = "res://assets/computer-parts/textures/MOBO_NM.png"
				elif "Pines" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakePines.png"
				elif "SlotsConPines" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsConPines.png"
				elif "SlotCPU" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotCPU.png"
				elif "SlotBateria" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeBateria.png"
				elif "PuertosTraseros" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakePuertosTraseros.png"
				elif "Toroides" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeToroides.png"
				elif "SlotsRAM_SATA_Poder" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsRAM_SATA_Poder.png"
				elif "SlotsConRanuras" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeSlotsConRanuras.png"
				elif "Disipadores" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeDisipadores.png"
				elif "Condensadores" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeCondensadores.png"
				elif "ElementosCircuiteria" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeElementosCircuiteria.png"
				elif "FuenteDePoderATX" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeFuenteDePoder.png"
				elif "DisipadorConVentilador" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeDisipadorConVentilador.png"
				elif "Micro" in mat_name:
					tex_path = "res://assets/computer-parts/textures/BakeMicro.png"
					normal_path = "res://assets/computer-parts/textures/Micro_NM.png"
				
				if tex_path != "":
					var tex = load(tex_path)
					if tex:
						dup_mat.albedo_texture = tex
				if normal_path != "":
					var nrm = load(normal_path)
					if nrm:
						dup_mat.normal_enabled = true
						dup_mat.normal_texture = nrm
						
				node.set_surface_override_material(i, dup_mat)
				
	for child in node.get_children():
		_apply_textures(child)

var _node_lookup_cache: Dictionary = {}

func _find_node_recursive(node: Node, target_name: String) -> Node:
	if not node:
		return null
	var key := str(node.get_instance_id()) + "_" + target_name
	if _node_lookup_cache.has(key):
		var cached = _node_lookup_cache[key]
		if cached == null or is_instance_valid(cached):
			return cached
		else:
			_node_lookup_cache.erase(key)

	var res := _uncached_find_node_recursive(node, target_name)
	_node_lookup_cache[key] = res
	return res

func _uncached_find_node_recursive(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for child in node.get_children():
		var res = _uncached_find_node_recursive(child, target_name)
		if res:
			return res
	return null

func _prepopulate_inventory_for_testing() -> void:
	var parts := [
		{"name": "Motherboard", "type": "Motherboard", "deps": []},
		{"name": "CPU", "type": "CPU", "deps": ["Motherboard"]},
		{"name": "CPUCooler", "type": "Cooler", "deps": ["CPU"]},
		{"name": "RAM_000", "type": "RAM", "deps": ["Motherboard"]},
		{"name": "RAM_001", "type": "RAM", "deps": ["Motherboard"]},
		{"name": "PSU", "type": "PSU", "deps": ["Motherboard"]},
		{"name": "SSD", "type": "Storage", "deps": ["Motherboard"]},
		{"name": "HDD", "type": "Storage", "deps": ["Motherboard"]},
		{"name": "CasePanel", "type": "CasePanel", "deps": ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD"]}
	]
	
	var sm = get_state_manager()
	if sm:
		for p in parts:
			var data = PCComponentData.new()
			data.part_name = p["name"]
			data.part_type = p["type"]
			var deps: Array[String] = []
			for d in p["deps"]:
				deps.append(d)
			data.required_dependencies = deps
			sm.add_to_inventory(data)

func _get_aabb_recursive(node: Node) -> AABB:
	var aabb := AABB()
	var first := true
	
	if node is MeshInstance3D and node.mesh:
		aabb = node.get_aabb()
		first = false
		
	for child in node.get_children():
		if child is Node3D:
			var child_aabb = _get_aabb_recursive(child)
			child_aabb = child.transform * child_aabb
			if first:
				aabb = child_aabb
				first = false
			else:
				aabb = aabb.merge(child_aabb)
				
	return aabb

func _set_visible_recursive(node: Node, p_visible: bool) -> void:
	if node is CanvasItem or node is Node3D:
		node.visible = p_visible
	for child in node.get_children():
		_set_visible_recursive(child, p_visible)

func _spawn_all_draggables_for_headless() -> void:
	# Clear old draggables first
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	var sm = get_state_manager()
	if not sm:
		return
		
	var index := 0
	for data in sm.inventory:
		var part_name = data.part_name
		if sm.is_part_installed(part_name):
			continue
			
		var drag_comp: Area3D = DraggableComponent.new()
		drag_comp.name = "Draggable_" + part_name
		drag_comp.component_data = data
		
		# Duplicate visual mesh
		var target_node = parts_map.get(part_name)
		if target_node:
			var mesh_dup = target_node.duplicate()
			_set_visible_recursive(mesh_dup, true)
			mesh_dup.transform = Transform3D.IDENTITY
			mesh_dup.scale = target_node.global_transform.basis.get_scale()
			
			# Center visual mesh around draggable origin, factoring in local scaling
			var aabb = _get_aabb_recursive(mesh_dup)
			var center = aabb.get_center()
			drag_comp.visual_offset = center
			mesh_dup.position = -center * mesh_dup.scale
			
			drag_comp.add_child(mesh_dup)
			
			var col_shape := CollisionShape3D.new()
			var sphere := SphereShape3D.new()
			sphere.radius = 0.5
			col_shape.shape = sphere
			drag_comp.add_child(col_shape)
			
		# Position on table
		if index < spawn_positions.size():
			drag_comp.position = spawn_positions[index]
		else:
			drag_comp.position = Vector3(-7.0 + (index * 0.5), 4.4, -11.5)
			
		add_child(drag_comp)
		index += 1

## The part currently in the player's hand or lying on the table ("" if none).
func held_part_name() -> String:
	for child in get_children():
		if child is DraggableComponent and not child.is_queued_for_deletion() and child.component_data:
			return child.component_data.part_name
	return ""


## Puts the part in hand back in the drawer.
func return_held_part() -> void:
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
	clear_all_holograms()
	selected_part_name = ""
	update_hud()


func _spawn_single_draggable(data: PCComponentData) -> void:
	# Clear any existing draggable on the table
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	var drag_comp: Area3D = DraggableComponent.new()
	drag_comp.name = "Draggable_" + data.part_name
	drag_comp.component_data = data
	
	# Duplicate visual mesh
	var target_node = parts_map.get(data.part_name)
	if not target_node and data.part_name == "USB Bootable Drive":
		target_node = usb_node
	if target_node:
		var mesh_dup = target_node.duplicate()
		_set_visible_recursive(mesh_dup, true)
		mesh_dup.transform = Transform3D.IDENTITY
		mesh_dup.scale = target_node.global_transform.basis.get_scale()
		
		# Center visual mesh around draggable origin, factoring in local scaling
		var aabb = _get_aabb_recursive(mesh_dup)
		var center = aabb.get_center()
		drag_comp.visual_offset = center
		
		# Offset the visual representation to the bottom-center of the viewport (held-item view)
		# While keeping the draggable physics collider centered on the crosshair.
		# Apply a strong forward tilt (looking down at the part in hands) with standard left/right rotation
		# to align perfectly with the player's chest/view height.
		var held_offset = Vector3(0.0, -0.36, -0.15)
		mesh_dup.position = -center * mesh_dup.scale + held_offset
		mesh_dup.rotation_degrees = Vector3(25.0, -15.0, 5.0)
		
		drag_comp.add_child(mesh_dup)
		
		var col_shape := CollisionShape3D.new()
		var sphere := SphereShape3D.new()
		sphere.radius = 0.5
		col_shape.shape = sphere
		drag_comp.add_child(col_shape)
		
	# Spawn dynamically directly in front of the player's active viewport/camera
	var camera = player_camera
	if camera:
		var cam_forward = -camera.global_transform.basis.z.normalized()
		var spawn_pos = camera.global_position + (cam_forward * 1.2)
		drag_comp.position = spawn_pos
	else:
		# Fallback if no camera
		var area_transform = $AssemblyArea.global_transform.orthonormalized()
		var spawn_pos = area_transform * Vector3(0.8, -0.4, -0.9)
		drag_comp.position = spawn_pos
	
	add_child(drag_comp)
	
	# Enable glowing hologram for the corresponding snap zone in the case
	var snap_zones = get_tree().get_nodes_in_group("snap_zones")
	for zone in snap_zones:
		if zone.has_method("set_hologram_visible"):
			zone.call("set_hologram_visible", zone.part_name == data.part_name)
			
	# Automatically trigger dragging mode upon spawn so player is instantly "holding" it
	drag_comp.start_drag()

func clear_all_holograms() -> void:
	var snap_zones = get_tree().get_nodes_in_group("snap_zones")
	for zone in snap_zones:
		if zone.has_method("set_hologram_visible"):
			zone.call("set_hologram_visible", false)

func _on_view_cpu_pressed() -> void:
	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	
	if DisplayServer.get_name() != "headless":
		is_assembly_mode = true
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
		original_camera_transform = player_camera.transform
		
		# Position camera closer to CPU socket on the motherboard
		var cpu_node = parts_map.get("CPU")
		if cpu_node:
			var tween = create_tween().set_parallel(true)
			
			var area_transform = $AssemblyArea.global_transform.orthonormalized()
			var local_x = area_transform.basis.x.normalized()
			var local_y = area_transform.basis.y.normalized()
			# Move 0.6 units in front of the CPU (out of the open side) and 0.2 units up
			var target_pos = cpu_node.global_position + (local_x * 0.6) + (local_y * 0.2)
			
			tween.tween_property(player_camera, "global_position", target_pos, 0.6).set_trans(Tween.TRANS_SINE)
			
			var temp_transform := Transform3D.IDENTITY
			temp_transform.origin = target_pos
			var target_transform = temp_transform.looking_at(cpu_node.global_position, Vector3.UP)
			tween.tween_property(player_camera, "global_transform:basis", target_transform.basis, 0.6).set_trans(Tween.TRANS_SINE)
			
	update_hud()

func _on_part_snapped(part_name: String) -> void:
	print("Part successfully snapped: ", part_name)
	clear_all_holograms()
	if Global.is_tutorial_mode:
		selected_part_name = ""
	update_hud()
	
	# Check if PC assembly is complete in Free Build
	if not Global.is_tutorial_mode and not Global.is_simulator_mode and not assembly_logged:
		var sm = get_state_manager()
		if sm:
			var all_installed = true
			for data in sm.inventory:
				if not sm.is_part_installed(data.part_name):
					all_installed = false
					break
			if all_installed:
				assembly_logged = true
				var elapsed = float(Time.get_ticks_msec() - assembly_start_ticks) / 1000.0
				_log_activity_to_server("PC Assembly", elapsed)

func _get_display_name(pname: String) -> String:
	if pname.to_lower() == "ram_000":
		return "Ram 1"
	elif pname.to_lower() == "ram_001":
		return "Ram 2"
	return pname

func update_hud() -> void:
	var sm = get_state_manager()
	if not sm:
		return
		
	# Toggle left panel visibility based on whether we are in assembly mode (sitting down)
	var panel = get_node_or_null("UI/Panel")
	if panel:
		if is_assembly_mode and _is_mobile():
			panel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			panel.offset_right = 260
		
	var scroll_container = get_node_or_null("UI/ScrollContainer")
	if scroll_container:
		if is_assembly_mode and _is_mobile():
			scroll_container.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
			scroll_container.offset_top = 60
			scroll_container.offset_right = 250
			scroll_container.offset_bottom = -20

	_update_parts_list_visibility()

	var parts_list = get_node_or_null("UI/ScrollContainer/PartsList")
	if parts_list:
		parts_list.visible = is_assembly_mode
		for child in parts_list.get_children():
			child.queue_free()
			
		if is_assembly_mode:
			var key_num := 1
			for data in sm.inventory:
				var is_installed = sm.is_part_installed(data.part_name)
				var deps_met = sm.are_dependencies_met(data.required_dependencies)
				
				var btn := Button.new()
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				var phone: bool = _is_mobile() or Global.mobile_ui != null
				if _compact_list():
					# Tutorial (and Random Quest on phones): compact rows, so the list stops covering half
					# of the PC being built
					btn.set_meta(&"mobile_ui_skip", true)      # MobileUI would grow each row to 52 px
					btn.custom_minimum_size.y = 32 if phone else 30
					btn.add_theme_font_size_override("font_size", 13)

				var prefix := ""
				if selected_part_name == data.part_name:
					prefix = "> "
				else:
					prefix = "[%d] " % key_num
				key_num += 1
				
				if is_installed:
					btn.text = prefix + "✓ %s" % _get_display_name(data.part_name)
					if Global.is_tutorial_mode:
						btn.disabled = true
						btn.modulate = Color(0.4, 1.0, 0.5, 0.6) # Slightly transparent green, disabled
					else:
						btn.disabled = false
						if selected_part_name == data.part_name:
							btn.modulate = Color(1.0, 0.8, 0.2) # Glowing gold for selection
						else:
							btn.modulate = Color(0.4, 1.0, 0.5) # Light Green
						btn.pressed.connect(func():
							if selected_part_name == data.part_name:
								selected_part_name = ""
							else:
								selected_part_name = data.part_name
							update_hud()
						)
				elif not deps_met:
					btn.text = prefix + "🔒 %s" % _get_display_name(data.part_name)
					btn.disabled = true
					btn.modulate = Color(0.5, 0.5, 0.5) # Grayed out
				else:
					btn.text = prefix + "📦 %s" % _get_display_name(data.part_name)
					btn.disabled = false
					if selected_part_name == data.part_name:
						btn.modulate = Color(1.0, 0.8, 0.2) # Glowing gold for selection
					else:
						btn.modulate = Color(1.0, 0.9, 0.6) # Highlighted yellow-ish
					
					# Connect button click to spawn the draggable component
					btn.pressed.connect(func():
						if selected_part_name == data.part_name:
							selected_part_name = ""
						else:
							selected_part_name = data.part_name
							_spawn_single_draggable(data)
						update_hud()
					)

				parts_list.add_child(btn)
				if _compact_list() and phone:
					_slim_row(btn)
			if _compact_list() and (_is_mobile() or Global.mobile_ui != null):
				parts_list.add_theme_constant_override("separation", 3)

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		var next_part := ""
		for data in sm.inventory:
			if not sm.is_part_installed(data.part_name):
				if sm.are_dependencies_met(data.required_dependencies):
					next_part = data.part_name
					break
		var is_pc_assembly_scene = not Global.is_tutorial_mode and Global.active_simulator_quest == 0
		if Global.is_free_build and not is_assembly_mode:
			# Standing: the parts drawer, the Workshop and the Random Quest card say what to do; a
			# leftover build hint here only covered the screen (and Random Quest's dialogs).
			status_label.text = ""
		elif is_pc_assembly_scene and selected_part_name != "" and sm.is_part_installed(selected_part_name):
			status_label.text = "Press E to Remove"
		elif next_part != "":
			status_label.text = "Install the %s next." % _get_display_name(next_part)
		elif Global.is_free_build:
			# Free Build starts with the PC built: say how to take it apart instead of "all installed".
			status_label.text = "Pick an installed part in the list, then press E to remove it."
		elif is_pc_assembly_scene:
			status_label.text = "All parts installed successfully!"
		# A COC mission whose PC is simply built (COC 1.2 onwards) keeps its own line in the dialog box.

	_update_part_highlights()
			
	# Toggle screen power and power button light dynamically based on PC power state
	_set_pc_power_visuals(Global.is_pc_power_on)
	_adjust_list_height()

func _adjust_list_height() -> void:
	# Wait for layout sorting to finish
	await get_tree().process_frame
	
	var panel = get_node_or_null("UI/Panel")
	var scroll_container = get_node_or_null("UI/ScrollContainer")
	var parts_list = get_node_or_null("UI/ScrollContainer/PartsList")
	
	if panel and scroll_container and parts_list:
		var list_height = parts_list.get_combined_minimum_size().y
		
		scroll_container.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		if _is_mobile():
			scroll_container.offset_top = 60
			scroll_container.offset_right = 250
		else:
			scroll_container.offset_top = 50
			scroll_container.offset_right = 300
		scroll_container.offset_bottom = scroll_container.offset_top + list_height
		
		panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		if _is_mobile():
			panel.offset_right = 260
		else:
			panel.offset_right = 300
		
		if _compact_list():
			# Tutorial / Random Quest on phones: a slimmer list beside its compact rows, and the ◀ button
			# kept beside it
			var narrow: bool = _is_mobile() or Global.mobile_ui != null
			scroll_container.offset_top = 46
			scroll_container.offset_right = 190 if narrow else 220
			scroll_container.offset_bottom = scroll_container.offset_top + list_height
			panel.offset_right = 200 if narrow else 230
			if _parts_list_toggle_btn and _parts_list_visible:
				_parts_list_toggle_btn.position = Vector2(panel.offset_right + 10, 10)

		# Add a small margin at the bottom (15px)
		panel.offset_bottom = scroll_container.offset_bottom + 15


## The parts list with compact rows: the tutorial, and Random Quest on phones (its 52 px rows covered
## most of a phone screen).
func _compact_list() -> bool:
	return Global.is_tutorial_mode or (Global.is_random_quest and (_is_mobile() or Global.mobile_ui != null))


var _slim_styles := {}

## Phone list rows: the theme's button padding (about 10 px above and below) kept each row 44 px tall.
func _slim_row(btn: Button) -> void:
	for st in [&"normal", &"hover", &"pressed", &"disabled", &"focus"]:
		if not _slim_styles.has(st):
			var sb := btn.get_theme_stylebox(st).duplicate() as StyleBox
			sb.content_margin_top = 3
			sb.content_margin_bottom = 3
			_slim_styles[st] = sb
		btn.add_theme_stylebox_override(st, _slim_styles[st])


func _setup_parts_list_toggle() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node:
		return
		
	if ui_node.has_node("PartsListToggleBtn"):
		return
		
	_parts_list_toggle_btn = Button.new()
	_parts_list_toggle_btn.name = "PartsListToggleBtn"
	_parts_list_toggle_btn.text = "◀"
	_parts_list_toggle_btn.focus_mode = Control.FOCUS_NONE
	_parts_list_toggle_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_parts_list_toggle_btn.visible = false
	
	# Solid premium dark stylebox with high contrast blue border
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.12, 0.22, 0.85)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.2, 0.6, 1.0, 0.9)
	style.corner_radius_top_left = 8
	style.corner_radius_top_right = 8
	style.corner_radius_bottom_left = 8
	style.corner_radius_bottom_right = 8
	
	_parts_list_toggle_btn.add_theme_stylebox_override("normal", style)
	_parts_list_toggle_btn.add_theme_stylebox_override("hover", style)
	_parts_list_toggle_btn.add_theme_color_override("font_color", Color.WHITE)
	_parts_list_toggle_btn.add_theme_font_size_override("font_size", 16)
	
	_parts_list_toggle_btn.custom_minimum_size = Vector2(40, 40)
	
	ui_node.add_child(_parts_list_toggle_btn)
	_parts_list_toggle_btn.pressed.connect(_on_parts_list_toggle_pressed)

func _on_parts_list_toggle_pressed() -> void:
	_parts_list_visible = not _parts_list_visible
	_update_parts_list_visibility()

func _update_parts_list_visibility() -> void:
	var panel = get_node_or_null("UI/Panel")
	var scroll = get_node_or_null("UI/ScrollContainer")
	
	if not is_assembly_mode:
		if _parts_list_toggle_btn:
			_parts_list_toggle_btn.visible = false
		if panel:
			panel.visible = false
		if scroll:
			scroll.visible = false
		return
		
	if _parts_list_toggle_btn:
		_parts_list_toggle_btn.visible = true
		_parts_list_toggle_btn.text = "◀" if _parts_list_visible else "▶"
		
		var panel_width = 300
		if panel:
			panel_width = panel.offset_right
		
		if _parts_list_visible:
			_parts_list_toggle_btn.position = Vector2(panel_width + 10, 10)
		else:
			_parts_list_toggle_btn.position = Vector2(10, 10)
			
	if panel:
		panel.visible = _parts_list_visible
	if scroll:
		scroll.visible = _parts_list_visible



func _on_rj45_body_entered(body: Node3D) -> void:
	if body == player_body:
		is_near_rj45 = true

func _on_rj45_body_exited(body: Node3D) -> void:
	if body == player_body:
		is_near_rj45 = false

func enter_crimping_mode() -> void:
	if Global.active_simulator_quest == 1 or Global.active_simulator_quest == 2:
		return
		
	is_crimping_mode = true
	player_body.velocity = Vector3.ZERO
	original_player_transform = player_body.global_transform
	original_camera_transform = player_camera.transform

	# Lower the player's Y by ~0.6 units from their current standing position
	# to simulate a seated (shorter) height. Keeping X and Z unchanged ensures
	# the player remains at the correct sitting distance on the West side of the desk
	# instead of teleporting inside the desk.
	var sit_pos = player_body.global_position + Vector3(0, -0.6, 0)

	# Target rotation around Y to face West (-X axis) — toward the cabling desk/tools
	var target_y_rot = PI / 2

	var tween = create_tween().set_parallel(true)
	
	# 1. Look towards the crimping table (starts immediately, duration 0.6s)
	tween.tween_property(player_body, "rotation:y", target_y_rot, 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	# 2. Lower height (sit down) (starts at 0.25s, duration 0.6s)
	tween.tween_property(player_body, "global_position", sit_pos, 0.6)\
		.set_delay(0.25)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	# 3. Look down more (starts at 0.5s, duration 0.5s)
	tween.tween_property(player_camera, "rotation:x", -1.15, 0.5)\
		.set_delay(0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	# Make mouse cursor visible so player can drag/crimp wires
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	$UI.hide()

	if not Global.is_tutorial_mode:
		show_cable_selection_menu()

func _ensure_crimping_game_instantiated() -> void:
	if not active_crimping_game:
		active_crimping_game = load("res://minigames/rj45_crimper/crimping_game.tscn").instantiate()
		add_child(active_crimping_game)
		active_crimping_game.crimping_completed.connect(_on_crimping_completed)
		if active_crimping_game.has_signal("cable_ready_for_test"):
			active_crimping_game.cable_ready_for_test.connect(_on_cable_ready_for_test)
	else:
		active_crimping_game.visible = true

func show_cable_selection_menu() -> void:
	var old_layer = get_node_or_null("CableSelectionLayer")
	if old_layer:
		old_layer.queue_free()

	var layer = CanvasLayer.new()
	layer.name = "CableSelectionLayer"
	add_child(layer)

	var control = Control.new()
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(control)

	var bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur_shader = Shader.new()
	blur_shader.code = """
shader_type canvas_item;
uniform float lod : hint_range(0.0, 5.0) = 3.0;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec4 color = textureLod(screen_texture, SCREEN_UV, lod);
	COLOR = mix(color, vec4(0.06, 0.08, 0.12, 0.6), 0.55);
}
"""
	var blur_mat = ShaderMaterial.new()
	blur_mat.shader = blur_shader
	bg.material = blur_mat
	control.add_child(bg)

	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -300
	panel.offset_right = 300
	panel.offset_top = -200
	panel.offset_bottom = 200
	panel.pivot_offset = Vector2(300, 200)
	
	var ps = StyleBoxFlat.new()
	ps.bg_color = Color(0.05, 0.07, 0.14, 0.96)
	ps.border_width_left = 2
	ps.border_width_right = 2
	ps.border_width_top = 2
	ps.border_width_bottom = 2
	ps.border_color = Color(0.0, 0.85, 1.0, 0.85)
	ps.corner_radius_top_left = 18
	ps.corner_radius_top_right = 18
	ps.corner_radius_bottom_left = 18
	ps.corner_radius_bottom_right = 18
	ps.shadow_color = Color(0, 0, 0, 0.65)
	ps.shadow_size = 14
	panel.add_theme_stylebox_override("panel", ps)
	control.add_child(panel)

	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	panel.add_child(margin)

	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 15)
	margin.add_child(vbox)

	var title = Label.new()
	title.text = "🔌  CABLE TYPE SELECTOR"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	title.add_theme_constant_override("shadow_outline_size", 5)
	vbox.add_child(title)

	var subtitle = Label.new()
	subtitle.text = "Select the wiring standard configuration to practice crimping"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.65, 0.68, 0.78))
	vbox.add_child(subtitle)

	vbox.add_child(HSeparator.new())

	var cards_hbox = HBoxContainer.new()
	cards_hbox.add_theme_constant_override("separation", 20)
	cards_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_child(cards_hbox)

	var make_card = func(name: String, desc: String, is_straight: bool) -> PanelContainer:
		var card = PanelContainer.new()
		card.custom_minimum_size = Vector2(250, 200)
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.pivot_offset = Vector2(125, 100)

		var cs = StyleBoxFlat.new()
		cs.bg_color = Color(0.08, 0.12, 0.22, 0.9)
		cs.corner_radius_top_left = 12
		cs.corner_radius_top_right = 12
		cs.corner_radius_bottom_left = 12
		cs.corner_radius_bottom_right = 12
		cs.border_width_left = 1
		cs.border_width_right = 1
		cs.border_width_top = 1
		cs.border_width_bottom = 1
		cs.border_color = Color(1.0, 1.0, 1.0, 0.12)
		card.add_theme_stylebox_override("panel", cs)

		var c_margin = MarginContainer.new()
		c_margin.add_theme_constant_override("margin_left", 14)
		c_margin.add_theme_constant_override("margin_right", 14)
		c_margin.add_theme_constant_override("margin_top", 14)
		c_margin.add_theme_constant_override("margin_bottom", 14)
		card.add_child(c_margin)

		var c_vbox = VBoxContainer.new()
		c_vbox.add_theme_constant_override("separation", 10)
		c_margin.add_child(c_vbox)

		var card_title = Label.new()
		card_title.text = "⚡  " + name
		card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card_title.add_theme_font_size_override("font_size", 16)
		card_title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1) if is_straight else Color(1.0, 0.45, 0.1))
		c_vbox.add_child(card_title)

		var card_desc = Label.new()
		card_desc.text = desc
		card_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		card_desc.add_theme_font_size_override("font_size", 11)
		card_desc.add_theme_color_override("font_color", Color(0.72, 0.75, 0.85))
		c_vbox.add_child(card_desc)

		var preview_lbl = Label.new()
		preview_lbl.text = "End A: T568B | End B: T568B" if is_straight else "End A: T568A | End B: T568B"
		preview_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview_lbl.add_theme_font_size_override("font_size", 9)
		preview_lbl.add_theme_color_override("font_color", Color(0.4, 0.9, 0.55))
		c_vbox.add_child(preview_lbl)

		card.gui_input.connect(func(event):
			# A tap also arrives as a left click (emulate_mouse_from_touch), so the click alone covers
			# both; reacting to the touch as well picked the cable type twice.
			var is_click = (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed)
			if is_click:
				Global.play_click()
				_on_cable_type_selected(is_straight)
		)

		card.mouse_entered.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(card, "scale", Vector2(1.04, 1.04), 0.15).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			cs.border_color = Color(0.0, 0.9, 1.0, 0.8)
			cs.shadow_color = Color(0.0, 0.9, 1.0, 0.25)
			cs.shadow_size = 8
		)

		card.mouse_exited.connect(func():
			var t = create_tween().set_parallel(true)
			t.tween_property(card, "scale", Vector2(1.0, 1.0), 0.15).set_trans(Tween.TRANS_SINE)
			cs.border_color = Color(1.0, 1.0, 1.0, 0.12)
			cs.shadow_size = 0
		)

		return card

	var straight_card = make_card.call(
		"Straight-Through",
		"For connecting different devices (PC to Router/Switch). Uses T568B standard on both ends.",
		true
	)
	var crossover_card = make_card.call(
		"Crossover Cable",
		"For connecting similar devices directly (PC to PC). Uses T568A on one end, T568B on the other.",
		false
	)

	cards_hbox.add_child(straight_card)
	cards_hbox.add_child(crossover_card)

	control.modulate.a = 0.0
	panel.scale = Vector2(0.85, 0.85)
	var f_tween = create_tween().set_parallel(true)
	f_tween.tween_property(control, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
	f_tween.tween_property(panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _on_cable_type_selected(is_straight: bool) -> void:
	Global.selected_cable_type = "straight_through" if is_straight else "crossover"
	print("[PCAssembly] Selected cable type: ", Global.selected_cable_type)
	crimping_start_ticks = Time.get_ticks_msec()

	var layer = get_node_or_null("CableSelectionLayer")
	if layer:
		var tween = create_tween()
		tween.tween_property(layer.get_child(0), "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_SINE)
		await tween.finished
		layer.queue_free()

	cable_type_chosen_in_tutorial.emit()
	if not Global.is_tutorial_mode:
		_ensure_crimping_game_instantiated()

func _crimping_stand_up_shown() -> bool:
	var game = active_crimping_game
	if game == null or not is_instance_valid(game) or not game.is_visible_in_tree():
		return false
	var btn := game.find_child("StandUpButton", true, false) as CanvasItem
	return btn != null and btn.is_visible_in_tree()


func exit_crimping_mode() -> void:
	is_crimping_mode = false
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

	# Clean up selection layer if open
	var layer = get_node_or_null("CableSelectionLayer")
	if layer:
		layer.queue_free()

	# Stand up back to original standing height and rotation
	var tween = create_tween().set_parallel(true)
	tween.tween_property(player_body, "global_position", original_player_transform.origin, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_body, "global_transform:basis", original_player_transform.basis, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_camera, "transform", original_camera_transform, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await tween.finished

	if active_crimping_game:
		if Global.is_rj45_crimped:
			active_crimping_game.queue_free()
			active_crimping_game = null
		else:
			active_crimping_game.visible = false

	$UI.show()
	
	if Global.is_rj45_crimped and not Global.rj45_cable_built:
		if has_node("rj46"):
			$rj46.visible = true
			
	update_hud()

func _on_crimping_completed(success: bool) -> void:
	if success:
		Global.is_rj45_crimped = true
		_setup_held_lan_cable_model()
		if _held_lan_cable_mesh:
			_held_lan_cable_mesh.visible = true
			
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "RJ45 Cable Crimped Successfully! Carry it to the Router or PC Socket."
			status_label.modulate = Color(0.3, 0.9, 1.0)
		
		# Log to server if in Free Build
		if not Global.is_tutorial_mode and not Global.is_simulator_mode and not crimping_logged:
			crimping_logged = true
			var elapsed = float(Time.get_ticks_msec() - crimping_start_ticks) / 1000.0
			_log_activity_to_server("RJ45 Crimping", elapsed)
			
		exit_crimping_mode()
	else:
		# Fail: wait 2.5 seconds, then recreate overlay
		await get_tree().create_timer(2.5).timeout
		if is_crimping_mode:
			if active_crimping_game:
				active_crimping_game.queue_free()
				active_crimping_game = null
			
			_ensure_crimping_game_instantiated()

func _on_cable_ready_for_test() -> void:
	pass # Overridden in tutorial.gd

func _physics_process(delta: float) -> void:
	if has_node("GoodJobPopup") or has_node("TutorialExitPopupLayer") or get_node_or_null("PauseMenuCanvas") != null:
		return
	if is_assembly_mode or is_crimping_mode or is_chairs3_mode or DisplayServer.get_name() == "headless":
		if _fp:
			_fp.discard_bob()
			# Camera look (stick / touch look-pad) still works while seated; crimping locks it.
			if not is_crimping_mode:
				_fp.look_step(delta)
		return
		
	# Movement, jump, sprint, head-bob: InputMap actions (keyboard, gamepad and touch alike).
	if _fp:
		_fp.walk_speed = speed
		_fp.physics_step(delta)

	if chairs3_global_pos != Vector3.ZERO:
		var diff = player_body.global_position - chairs3_global_pos
		var dist_xz = Vector2(diff.x, diff.z).length()
		is_near_chairs3 = (dist_xz < 4.0 and abs(diff.y) < 5.0)
		if Engine.get_physics_frames() % 60 == 0 and dist_xz < 15.0:
			print("[DEBUG CHAIR] dist_xz: ", dist_xz, " dist_y: ", abs(diff.y), " player_pos: ", player_body.global_position, " chair_pos: ", chairs3_global_pos, " is_near: ", is_near_chairs3)
	
	# Update near router and PC port states for CableManager
	var cm = get_node_or_null("CableManager")
	if cm and player_body:
		var cm_state = cm.get("current_state")
		var router = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
		if not router: router = get_node_or_null("Router/RJ45 SOCKET ROUTER")
		if not router: router = get_node_or_null("Router")
		
		var pc_port = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
		if not pc_port: pc_port = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if not pc_port: pc_port = get_node_or_null("SnapZone_EthernetPort")

		if cm_state == 1: # CableState.CABLE_HELD
			if router:
				var dist = player_body.global_position.distance_to(router.global_position)
				is_near_router = (dist < 3.0)
				if is_near_router and player_camera:
					var cam_forward = -player_camera.global_transform.basis.z.normalized()
					var to_target = (router.global_position - player_camera.global_position).normalized()
					is_looking_at_router = (cam_forward.dot(to_target) > 0.3)
				else:
					is_looking_at_router = false
			else:
				is_near_router = false
				is_looking_at_router = false

			if pc_port:
				var dist = player_body.global_position.distance_to(pc_port.global_position)
				is_near_pc_port = (dist < 3.0)
				if is_near_pc_port and player_camera:
					var cam_forward = -player_camera.global_transform.basis.z.normalized()
					var to_target = (pc_port.global_position - player_camera.global_position).normalized()
					is_looking_at_pc_port = (cam_forward.dot(to_target) > 0.3)
				else:
					is_looking_at_pc_port = false
			else:
				is_near_pc_port = false
				is_looking_at_pc_port = false

		elif cm_state == 2: # CableState.CONNECTED_ROUTER
			is_near_router = false
			is_looking_at_router = false
			if pc_port:
				var dist = player_body.global_position.distance_to(pc_port.global_position)
				is_near_pc_port = (dist < 3.0)
				if is_near_pc_port and player_camera:
					var cam_forward = -player_camera.global_transform.basis.z.normalized()
					var to_target = (pc_port.global_position - player_camera.global_position).normalized()
					is_looking_at_pc_port = (cam_forward.dot(to_target) > 0.3)
				else:
					is_looking_at_pc_port = false
			else:
				is_near_pc_port = false
				is_looking_at_pc_port = false

		elif cm_state == 3: # CableState.CONNECTED_PC
			is_near_pc_port = false
			is_looking_at_pc_port = false
			if router:
				var dist = player_body.global_position.distance_to(router.global_position)
				is_near_router = (dist < 3.0)
				if is_near_router and player_camera:
					var cam_forward = -player_camera.global_transform.basis.z.normalized()
					var to_target = (router.global_position - player_camera.global_position).normalized()
					is_looking_at_router = (cam_forward.dot(to_target) > 0.3)
				else:
					is_looking_at_router = false
			else:
				is_near_router = false
				is_looking_at_router = false
		else:
			is_near_router = false
			is_near_pc_port = false
			is_looking_at_router = false
			is_looking_at_pc_port = false
	else:
		is_near_router = false
		is_near_pc_port = false
		is_looking_at_router = false
		is_looking_at_pc_port = false

	# Update looking at RJ45 state
	if is_near_rj45 and rj45_area and player_camera:
		var cam_pos = player_camera.global_position
		var table_pos = rj45_area.global_position
		var cam_forward = -player_camera.global_transform.basis.z.normalized()
		var to_table = (table_pos - cam_pos).normalized()
		var dot = cam_forward.dot(to_table)
		is_looking_at_rj45 = dot > 0.6 and _rj45_distance() <= CRIMP_RANGE
	else:
		is_looking_at_rj45 = false
	is_near_monitor = is_aiming_at_main_monitor()

	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.modulate = Color.WHITE
		
		if usb_quest_state == USBQuestState.NOT_STARTED and is_near_usb:
			status_label.text = "Press E to pick up"
		elif usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
			status_label.text = "Press E to insert"
		elif usb_quest_state == USBQuestState.INSERTING:
			status_label.text = "Inserting USB..."
		elif is_near_monitor and Global.is_pc_power_on and Global.active_simulator_quest != 1:
			status_label.text = "Press E to go to monitor."
		elif is_near_power_button and not _power_button_is_hovered:
			# Near the button but not looking directly at it — show a soft hint
			var btn_dir_text = "Power Button" if not Global.is_pc_power_on else "Power Button (PC On)"
			status_label.modulate = Color.WHITE
			
			if usb_quest_state == USBQuestState.NOT_STARTED and is_near_usb:
				status_label.text = "Press E to pick up"
			elif usb_quest_state == USBQuestState.HAS_USB and is_near_usb_insert:
				status_label.text = "Press E to insert"
			elif usb_quest_state == USBQuestState.INSERTING:
				status_label.text = "Inserting USB..."
			elif is_near_monitor and Global.is_pc_power_on and Global.active_simulator_quest != 1:
				status_label.text = "Press E to go to monitor."
			elif is_near_power_button and not _power_button_is_hovered:
				# Near the button but not looking directly at it — show a soft hint
				status_label.text = "Look at the %s to interact" % btn_dir_text
				status_label.modulate = Color(0.8, 0.8, 0.8)
			elif is_near_power_button and _power_button_is_hovered:
				pass # Handled by _update_power_button_hover in _process
			elif usb_quest_state == USBQuestState.INSERTED and is_near_usb_insert:
				status_label.text = "USB inserted successfully"
			elif can_sit_at_chair() and Global.active_simulator_quest != 35:
				status_label.text = "Press [E] to Sit Down and Assemble PC"
			elif is_near_chairs3:
				status_label.text = "Press [E] to Sit Down and view PC Parts Info"
			elif is_near_rj45 and is_looking_at_rj45:
				if Global.active_simulator_quest == 1 or Global.active_simulator_quest == 2:
					status_label.text = "RJ45 crimping is disabled during this Quest"
					status_label.modulate = Color(1.0, 0.4, 0.4)
				elif not Global.is_rj45_crimped:
					status_label.text = "Press [E] to Sit Down and Crimp RJ45 Cable"
				elif not Global.rj45_cable_built:
					status_label.text = "Press E to pick up RJ45 cable"
			elif is_near_router and cm and cm.get("current_state") == 1: # CableState.CABLE_HELD
				var can_interact = true
				if Global.is_tutorial_mode:
					var step_router = cm.call("_get_tutorial_step", "CONNECT_ETHERNET_ROUTER")
					var curr_step = get("current_step")
					can_interact = (curr_step != null and curr_step == step_router)
				if can_interact:
					status_label.text = "Press [E] to plug cable into Router"
				else:
					status_label.text = "Wait for Ms. Sophie's instruction to wire the router."
			elif is_near_pc_port and cm and cm.get("current_state") == 2: # CableState.CONNECTED_ROUTER
				var can_interact = true
				if _global_get("is_tutorial_mode", false):
					var step_pc = cm.call("_get_tutorial_step", "CONNECT_ETHERNET_PC")
					var curr_step = get("current_step")
					can_interact = (curr_step != null and curr_step == step_pc)
				if can_interact:
					status_label.text = "Press [E] to plug cable into Motherboard"
				else:
					status_label.text = "Wait for Ms. Sophie's instruction to wire the PC."
			elif not _global_get("is_rj45_crimped", false) and Global.active_simulator_quest != 35:
				status_label.text = "Approach the chair to assemble the PC"
			else:
				status_label.text = ""


var _seat_transform_saved: bool = false
## How close (horizontally, world units; about 0.9 m) the player must be to the chair to sit.
const SIT_RANGE := 3.2


func _chair_distance() -> float:
	if chair_area == null or player_body == null:
		return INF
	var d := chair_area.global_position - player_body.global_position
	return Vector2(d.x, d.z).length()


## How far (world units, camera to screen) the main PC monitor can be used from.
const MONITOR_RANGE := 5.5
var _monitor_box_cache: AABB = AABB()
var _monitor_box_ready: bool = false


## The main PC screen as a world box: the "Pantalla" mesh, or a 2.9 x 1.7 panel at the marker.
func _main_monitor_box() -> AABB:
	if _monitor_box_ready:
		return _monitor_box_cache
	_monitor_box_ready = true
	var screen := get_node_or_null("AssemblyArea/Sketchfab_Model/Pantalla") as VisualInstance3D
	if screen:
		_monitor_box_cache = screen.global_transform * screen.get_aabb()
		return _monitor_box_cache
	var marker := get_node_or_null("AssemblyArea/Monitor_Screen_Main_PC") as Node3D
	if marker:
		_monitor_box_cache = AABB(marker.global_position - Vector3(1.45, 0.85, 0.05), Vector3(2.9, 1.7, 0.1))
	else:
		_monitor_box_cache = AABB(Vector3.INF, Vector3.ZERO)
	return _monitor_box_cache


## True when the crosshair is on the main PC screen, from its front side and within MONITOR_RANGE.
## The one hitbox every mode (tutorial, quests, COCs, Free Build, Random Quests) uses for the monitor.
func is_aiming_at_main_monitor() -> bool:
	if player_camera == null or is_assembly_mode:
		return false
	var box := _main_monitor_box()
	if box.size == Vector3.ZERO:
		return false
	var cam := player_camera.global_position
	var center := box.get_center()
	if cam.distance_to(center) > MONITOR_RANGE:
		return false
	# Front side: the thin axis of the screen, on the side away from the desk.
	var axis := box.get_shortest_axis_index()
	var desk := get_node_or_null("AssemblyArea") as Node3D
	if desk:
		var back := signf(desk.global_position[axis] - center[axis])
		if back != 0.0 and signf(cam[axis] - center[axis]) == back:
			return false
	var hit = box.grow(0.15).intersects_ray(cam, -player_camera.global_transform.basis.z)
	return hit != null


## How close (horizontally, world units) the player must be to the RJ45 crimping table.
const CRIMP_RANGE := 3.5


func _rj45_distance() -> float:
	if rj45_area == null or player_body == null:
		return INF
	var d := rj45_area.global_position - player_body.global_position
	return Vector2(d.x, d.z).length()


## True when the player is next to the chair (the big trigger area alone reached across the desk).
func can_sit_at_chair() -> bool:
	return is_near_chair and _chair_distance() <= SIT_RANGE


func enter_assembly_mode() -> void:
	# A second call (interact + click, double tap) must not lower the player again or overwrite the
	# stand-up transform with the already-seated one: that sank the player under the map.
	if is_assembly_mode:
		return
	if chair_area and _chair_distance() > SIT_RANGE:
		return          # too far from the chair (e.g. a stale proximity flag or a click across the room)
	if assembly_start_ticks == 0:
		assembly_start_ticks = Time.get_ticks_msec()
	is_assembly_mode = true
	if _is_mobile():
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	var return_btn = get_node_or_null("UI/ReturnButton")
	if return_btn and return_btn is Button:
		return_btn.text = "[E] Stand Up"

	original_camera_transform = player_camera.transform
	original_player_transform = player_body.global_transform
	_seat_transform_saved = true

	if chair_area:
		# Lower the player's Y by ~0.6 units from their current standing position
		# to simulate a seated (shorter) height. Using the player's own position
		# ensures the camera always drops down, not toward the chair area's world origin.
		var sit_pos = player_body.global_position + Vector3(0, -0.6, 0)

		# Rotate body to face the assembly table
		var target_look = $AssemblyArea.global_position
		var look_dir = (target_look - sit_pos).normalized()
		var target_y_rot = atan2(-look_dir.x, -look_dir.z)

		var tween = create_tween().set_parallel(true)
		tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(player_body, "rotation:y", target_y_rot, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(player_camera, "rotation:x", -0.2, 0.5)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

		await tween.finished

	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	update_hud()

func exit_assembly_mode() -> void:
	is_assembly_mode = false
	target_fov = 65.0
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	var return_btn = get_node_or_null("UI/ReturnButton")
	if return_btn and return_btn is Button:
		return_btn.text = "Back"
	
	# Restore player and camera transforms
	# Only put the player back if they really sat down first (the CPU close-up view also sets
	# is_assembly_mode but never saves a player transform; restoring the default one dropped
	# the player to the world origin, under the map).
	if _seat_transform_saved:
		player_body.global_transform = original_player_transform
		player_body.velocity = Vector3.ZERO
	player_camera.transform = original_camera_transform
	_seat_transform_saved = false
	
	clear_all_holograms()
	
	for child in get_children():
		if child is DraggableComponent:
			child.queue_free()
			
	update_hud()

func _equip_part_by_index(index: int) -> void:
	var sm = get_state_manager()
	if not sm:
		return
		
	if index < 0 or index >= sm.inventory.size():
		return
		
	var data = sm.inventory[index]
	var is_installed = sm.is_part_installed(data.part_name)
	var deps_met = sm.are_dependencies_met(data.required_dependencies)
	
	if is_installed:
		if not Global.is_tutorial_mode and Global.active_simulator_quest == 0:
			if selected_part_name == data.part_name:
				selected_part_name = ""
			else:
				selected_part_name = data.part_name
			update_hud()
		return
		
	if not deps_met:
		return
		
	_spawn_single_draggable(data)

func _input(event: InputEvent) -> void:
	if has_node("GoodJobPopup") or has_node("TutorialExitPopupLayer") or get_node_or_null("PauseMenuCanvas") != null:
		return
	if event.is_action_pressed("toggle_cursor") and not event.is_echo() and not is_assembly_mode and not is_crimping_mode and not is_chairs3_mode:
		_toggle_cursor()
		get_viewport().set_input_as_handled()
		return
	if DisplayServer.get_name() == "headless":
		return

	# Pinch to zoom on touch screens (same limits as the scroll wheel below)
	if is_assembly_mode and event is InputEventMagnifyGesture:
		target_fov = clamp(target_fov / maxf(event.factor, 0.01), MIN_FOV, MAX_FOV)
		var vp = get_viewport()
		if vp: vp.set_input_as_handled()
		return
	# Scroll wheel zoom (only allowed when seated and assembling the PC)
	if is_assembly_mode and event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_fov = clamp(target_fov - ZOOM_SPEED, MIN_FOV, MAX_FOV)
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_fov = clamp(target_fov + ZOOM_SPEED, MIN_FOV, MAX_FOV)
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			
	if is_crimping_mode:
		if event.is_action_pressed("interact"):
			exit_crimping_mode()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
		return

	if is_chairs3_mode:
		if event.is_action_pressed("interact"):
			exit_chairs3_mode()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
		return
		
	# Mouse look: always enabled if captured, in both walking and assembly mode
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED and _fp:
		_fp.apply_look(event.relative * sensitivity)

	if not is_assembly_mode:
		if event is InputEventMouseButton and event.pressed:
			# Only capture mouse when monitor overlay is NOT active and mobile controls are NOT present
			if not (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) and not (pc2_monitor_overlay and is_instance_valid(pc2_monitor_overlay)):
				if Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE and not _is_mobile() and not cursor_free:
					Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			# Sitting and crimping are only on Interact (E / touch button), never on a stray mouse click.
				
		var focus_owner = get_viewport().gui_get_focus_owner()
		var is_typing = focus_owner and (focus_owner is LineEdit or focus_owner is TextEdit)
		
		if event.is_action_pressed("interact"):
			if not is_typing:
				_handle_interact()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
		elif event is InputEventKey and event.pressed and event.keycode == KEY_I:
			if not is_typing:
				toggle_server_inventory()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
	else:
		# Interact (E key, gamepad or the touch Interact button) while assembling
		if event.is_action_pressed("interact"):
			var interact_focus = get_viewport().gui_get_focus_owner()
			if not (interact_focus and (interact_focus is LineEdit or interact_focus is TextEdit)):
				_handle_interact()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return
		# Hotkeys for equipping parts in assembly mode
		if event is InputEventKey and event.pressed:
			var focus_owner = get_viewport().gui_get_focus_owner()
			if focus_owner and (focus_owner is LineEdit or focus_owner is TextEdit):
				return
			
			var key_idx = -1
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				key_idx = event.keycode - KEY_1
				
			if key_idx >= 0:
				_equip_part_by_index(key_idx)

func _handle_interact() -> void:
	if is_assembly_mode:
		var is_holding = false
		for child in get_children():
			if child is DraggableComponent and child.is_dragging:
				is_holding = true
				child.try_placement_snap()
				break
		if not is_holding:
			var sm = get_state_manager()
			if sm and selected_part_name != "" and sm.is_part_installed(selected_part_name):
				if not Global.is_tutorial_mode:
					_remove_part_in_assembly(selected_part_name)
			else:
				exit_assembly_mode()
	elif is_crimping_mode:
		exit_crimping_mode()
	elif is_chairs3_mode:
		exit_chairs3_mode()
	else:
		if _handle_server_room_click():
			return
				
		var cm = get_node_or_null("CableManager")
		if cm and cm.has_method("interact_cable"):
			if cm.call("interact_cable"):
				return
				
		if is_near_power_button and _power_button_is_hovered:
			_press_power_button()
			return
			
		if can_sit_at_chair():
			enter_assembly_mode()
			return
		elif is_near_chairs3:
			enter_chairs3_mode()
			return
		elif is_near_rj45 and is_looking_at_rj45:
			if Global.active_simulator_quest == 1 or Global.active_simulator_quest == 2:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "RJ45 crimping is disabled during this Quest."
					status_label.modulate = Color(1.0, 0.4, 0.4)
			elif not Global.is_rj45_crimped:
				enter_crimping_mode()
			elif not Global.rj45_cable_built:
				pick_up_rj45_cable()
				cm = get_node_or_null("CableManager")
				if cm:
					cm.transition_to_state(1) # CableState.CABLE_HELD

func _remove_part_in_assembly(pname: String) -> void:
	var sm = get_state_manager()
	if not sm:
		return
		
	var check = can_remove_part_assembly(pname)
	if not check["allowed"]:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Cannot remove: %s" % check["reason"]
			status_label.modulate = Color(1.0, 0.4, 0.4)
		return
		
	sm.installed_parts.erase(pname)
	
	var target_node = parts_map.get(pname)
	if target_node:
		target_node.visible = false
		
	selected_part_name = ""
	update_hud()

func can_remove_part_assembly(pname: String) -> Dictionary:
	if Global.is_tutorial_mode:
		return {"allowed": false, "reason": "Cannot remove parts in tutorial"}
		
	var sm = get_state_manager()
	if not sm:
		return {"allowed": false, "reason": "No State Manager"}
		
	if Global.active_simulator_quest == 1:
		if has_method("can_remove_part"):
			return call("can_remove_part", pname)
			
	for data in sm.inventory:
		if sm.is_part_installed(data.part_name):
			if pname in data.required_dependencies:
				return {"allowed": false, "reason": "Must remove %s first" % data.part_name}
				
	return {"allowed": true, "reason": ""}

func _setup_mobile_controls() -> void:
	if is_instance_valid(_touch):
		return
	_touch = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
	add_child(_touch)
	# Joystick / look pad / Jump / Sprint-hold / Interact / Use feed the InputMap directly.
	# Only the context buttons and the sprint *toggle* need code hooks:
	_touch.sprint_toggled.connect(func(on: bool): if _fp: _fp.sprint_latched = on)
	_touch.stand_up_pressed.connect(_handle_stand_up)
	_touch.place_part_pressed.connect(_on_mobile_place_pressed)
	print("[Mobile] Touch controls loaded.")


func _handle_stand_up() -> void:
	if is_assembly_mode:
		exit_assembly_mode()
	elif is_crimping_mode:
		exit_crimping_mode()

func _on_mobile_place_pressed() -> void:
	for child in get_children():
		if child is DraggableComponent and child.is_dragging:
			child.try_placement_snap()
			break

func _insert_usb() -> void:
	if usb_quest_state != USBQuestState.HAS_USB:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "You must pick up the USB from the desk first!"
			status_label.modulate = Color(1.0, 0.4, 0.4)
		return
	if _usb_inserting:
		return
	_usb_inserting = true
	_arm_action(&"Insert")
	if _arms_node:
		await get_tree().create_timer(0.62).timeout      # the drive reaches the port at about 0.65 s
	_usb_inserting = false
	if usb_quest_state != USBQuestState.HAS_USB:
		return

	if _held_usb_mesh:
		_held_usb_mesh.visible = false

	var target_usb = usb_node
	if not target_usb:
		target_usb = get_node_or_null("AssemblyArea/USB_PC")
		if not target_usb: target_usb = get_node_or_null("AssemblyArea/USB")
		
	if target_usb:
		var target_pos = target_usb.global_position
		if usb_insert_node:
			target_pos = usb_insert_node.global_position
			var base_basis = usb_insert_node.global_transform.basis.orthonormalized()
			base_basis = base_basis.rotated(base_basis.y.normalized(), PI)
			target_usb.global_transform.basis = base_basis
			if original_usb_scale != Vector3.ZERO:
				target_usb.global_transform.basis = target_usb.global_transform.basis.scaled(original_usb_scale * 1.5)
				
		target_usb.global_position = target_pos
		target_usb.visible = true
		
		var insert_sfx = load("res://Sounds/placing.mp3")
		if insert_sfx:
			var ap = AudioStreamPlayer.new()
			ap.stream = insert_sfx
			add_child(ap)
			ap.play()
			ap.finished.connect(ap.queue_free)

		usb_quest_state = USBQuestState.INSERTED
		Global.usb_quest_state = 3
		
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "USB inserted successfully"
			status_label.modulate = Color.GREEN

func _press_power_button() -> void:
	_arm_action(&"Push")
	if not ups_main_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Turn on the UPS_Main first!"
			status_label.modulate = Color.RED
			get_tree().create_timer(2.5).timeout.connect(func():
				if status_label: status_label.modulate = Color.WHITE
			)
		return

	if not Global.is_tutorial_mode:
		var sm = get_state_manager()
		if sm:
			# Robust component check: verify all 9 core internal parts are fully snapped/installed
			var core_parts = ["Motherboard", "CPU", "CPUCooler", "RAM_000", "RAM_001", "PSU", "SSD", "HDD", "CasePanel"]
			var all_installed = true
			for part_name in core_parts:
				if not sm.is_part_installed(part_name):
					all_installed = false
					break
					
			if not all_installed:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "You need to put all the components."
					status_label.modulate = Color.RED
					
					# Reset status label color after 2.5 seconds
					get_tree().create_timer(2.5).timeout.connect(func():
						if status_label: status_label.modulate = Color.WHITE
					)
				return
		
	# If complete, toggle power!
	Global.is_pc_power_on = not Global.is_pc_power_on
	_set_pc_power_visuals(Global.is_pc_power_on)
	
	if Global.is_pc_power_on:
		_set_light_indicator_color(Color.GREEN)
	else:
		_set_light_indicator_color(Color.RED)
		
	# Play standard snap/placing sound as power switch click
	var click_sfx = load("res://Sounds/placing.mp3")
	if click_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = click_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _set_pc_power_visuals(on: bool) -> void:
	var p_btn_light = get_node_or_null("AssemblyArea/POWER BUTTON/PowerButtonLight") as OmniLight3D
	var p_btn_mesh = get_node_or_null("AssemblyArea/POWER BUTTON/PowerButtonMesh") as MeshInstance3D
	_power_button_is_hovered = false # Reset hover state on any power change
	
	if on:
		if p_btn_light:
			p_btn_light.visible = true
			p_btn_light.light_color = Color.GREEN
			p_btn_light.light_energy = 3.0
		if p_btn_mesh:
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color.GREEN
			mat.emission_enabled = true
			mat.emission = Color.GREEN
			mat.emission_energy_multiplier = 4.0
			p_btn_mesh.material_override = mat
			
		# Turn screen on and display BOOT SCREEN (or MAIN SCREEN if OS is installed)
		if screen_material:
			if Global.is_os_installed:
				screen_material.albedo_color = Color(1, 1, 1, 1)
				var tex = _load_rotated_texture("res://assets/Screens/MAIN SCREEN.png")
				screen_material.albedo_texture = tex
				screen_material.emission_enabled = true
				screen_material.emission = Color(1, 1, 1, 1)
				screen_material.emission_texture = tex
			elif Global.usb_quest_state == 3:
				screen_material.albedo_color = Color(1, 1, 1, 1)
				var tex = _load_rotated_texture("res://assets/Screens/BOOT SCREEN.png")
				screen_material.albedo_texture = tex
				screen_material.emission_enabled = true
				screen_material.emission = Color(1, 1, 1, 1)
				screen_material.emission_texture = tex
			else:
				# Show a dark/black screen when no bootable device is found in 3D
				screen_material.albedo_color = Color(0.1, 0.1, 0.1, 1) # Dark gray powered-on screen
				screen_material.albedo_texture = null
				screen_material.emission_enabled = false
				screen_material.emission_texture = null
	else:
		if p_btn_light:
			p_btn_light.visible = true  # Keep light on but dim red when off
			p_btn_light.light_color = Color(1.0, 0.1, 0.1)
			p_btn_light.light_energy = 0.8
		# Apply the idle dim-red glow so the button is always interactable-looking
		_apply_power_button_idle_material()
			
		# Turn screen off
		if screen_material:
			screen_material.albedo_color = Color(0, 0, 0, 1)
			screen_material.albedo_texture = null
			screen_material.emission_enabled = false
			screen_material.emission_texture = null

func _on_os_installed_completed() -> void:
	print("[PC Assembly] OS Installation completed signal received!")
	# Play a beautiful success/chime sound!
	var chime_sfx = load("res://Sounds/pickupitem.mp3") # Using an existing high-quality pickup sound
	if chime_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = chime_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
	
	# Update screen texture dynamically to MAIN SCREEN
	if Global.is_pc_power_on:
		_set_pc_power_visuals(true)

func _load_rotated_texture(path: String) -> Texture2D:
	var global_path = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(global_path):
		var img = Image.load_from_file(global_path)
		if img:
			# Rotate 90 degrees to align with the screen mesh's UV orientation
			img.rotate_90(0) # 0 is Image.CLOCKWISE in Godot 4
			return ImageTexture.create_from_image(img)
	return load(path) as Texture2D

func _on_return_button_pressed() -> void:
	if is_assembly_mode:
		exit_assembly_mode()
	else:
		Global.reset_mode_states()
		LoadingScreen.go("res://scenes/panoselectmodes.tscn")

func _unhandled_input(event: InputEvent) -> void:
	if no_boot_overlay and is_instance_valid(no_boot_overlay):
		if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
			_close_no_bootable_device_overlay()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return

	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		if event is InputEventKey and event.pressed and not event.echo:
			if event.keycode == KEY_ESCAPE:
				_close_pc1_monitor_overlay()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return
			elif pc1_screen_stage == PC1ScreenStage.WELCOME and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER):
				_advance_pc1_screen_to_main()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return
			elif pc1_screen_stage == PC1ScreenStage.MAIN and event.keycode == KEY_R and (event.meta_pressed or event.ctrl_pressed or event.alt_pressed):
				_open_pc1_run_dialog()
				var vp = get_viewport()
				if vp: vp.set_input_as_handled()
				return

	if has_node("GoodJobPopup") or has_node("TutorialExitPopupLayer") or get_node_or_null("PauseMenuCanvas") != null:
		return
	if event.is_action_pressed("ui_cancel"):
		if no_boot_overlay and is_instance_valid(no_boot_overlay):
			_close_no_bootable_device_overlay()
			var vp = get_viewport()
			if vp: vp.set_input_as_handled()
			return
		var vp = get_viewport()
		if vp: vp.set_input_as_handled()
		open_pause_menu()
		

func _process(delta: float) -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	var is_dialogue = (get("is_dialogue_active") != null and get("is_dialogue_active") == true) or (get("dialogue_cooldown_active") != null and get("dialogue_cooldown_active") == true)
	var is_quest_board = (get("quest_board_ui") != null and is_instance_valid(get("quest_board_ui")))
	var is_inventory_ui = (get("inventory_ui") != null and is_instance_valid(get("inventory_ui")))
	var has_popup = has_node("GoodJobPopup") or has_node("Quiz") or has_node("TutorialExitPopupLayer") or get_node_or_null("PauseMenuCanvas") != null or has_node("ResultsOverlay") or is_dialogue or is_quest_board or is_inventory_ui
	if has_popup:
		if _is_mobile():
			set_mobile_show_dpad(false)
			set_mobile_show_sprint(false)
			set_mobile_show_stand_up(false)
			set_mobile_show_place_part(false)
			set_mobile_show_interact(false, "")
			if is_instance_valid(_mobile_pause_btn):
				_mobile_pause_btn.visible = false
			var inv_btn = get_node_or_null("UI/InventoryBtn")
			if is_instance_valid(inv_btn):
				inv_btn.visible = false
		return
	else:
		if _is_mobile() and is_instance_valid(_mobile_pause_btn):
			_mobile_pause_btn.visible = true
	if is_instance_valid(mobile_pano_sphere) and player_camera:
		mobile_pano_sphere.global_position = player_camera.global_position

	if player_camera and DisplayServer.get_name() != "headless":
		player_camera.fov = lerp(player_camera.fov, target_fov, 10.0 * delta)
		
	# -----------------------------------------------------------------
	# Integrated Mobile Controls Layout & Visibility Update
	# -----------------------------------------------------------------
	if _is_mobile():
		var show_dpad = not is_assembly_mode and not is_crimping_mode
		if get("is_dialogue_active") != null and get("is_dialogue_active") == true:
			show_dpad = false
		
		# Check if a component is actively being held/dragged
		var is_holding_component = false
		if is_assembly_mode:
			for child in get_children():
				if child is DraggableComponent and child.is_dragging:
					is_holding_component = true
					break
		
		set_mobile_show_dpad(show_dpad)
		set_mobile_show_sprint(show_dpad)
		# The crimping game has its own big red Stand Up button: not a second one at the bottom
		set_mobile_show_stand_up(is_assembly_mode or (is_crimping_mode and not _crimping_stand_up_shown()))
		set_mobile_show_place_part(is_holding_component)
		
		var interact_visible := false
		var interact_label   := "⚡ Interact"
		if is_assembly_mode:
			if is_holding_component:
				interact_visible = false
				interact_label   = "✓ Place Part"
			else:
				if get("selected_part_name") != null and get("selected_part_name") != "":
					var sm = get_state_manager()
					if sm and sm.is_part_installed(get("selected_part_name")):
						if Global.is_tutorial_mode:
							interact_visible = false
						else:
							interact_visible = true
							interact_label   = "🔧 Remove Part"
					else:
						interact_visible = true
						interact_label   = "🔧 Install Part"
				elif get("pointed_ram_name") != null and get("pointed_ram_name") != "":
					if Global.is_tutorial_mode:
						interact_visible = false
					else:
						interact_visible = true
						interact_label   = "🔧 Remove " + get("pointed_ram_name")
				else:
					# A mission's own seated action that the PC does with E (thermal paste...)
					var extra := _mobile_seated_action()
					interact_visible = extra != ""
					if extra != "":
						interact_label = extra
		elif is_crimping_mode:
			interact_visible = false
		else:
			interact_visible = show_dpad
			interact_label   = "⚡ Interact"
		set_mobile_show_interact(interact_visible, interact_label)

	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if pc2_monitor_overlay and is_instance_valid(pc2_monitor_overlay):
		if Input.get_mouse_mode() != Input.MOUSE_MODE_VISIBLE:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

	_update_power_button_hover()
	_update_usb_crosshair_hover()
	# Phones: what the crosshair is on is checked every other frame (it walks every room target); PCs every frame
	if not Global.is_mobile or Engine.get_process_frames() % 2 == 0:
		_update_server_room_hover()
	else:
		# Re-show last frame's prompt, or _physics_process's text flashes through on skipped frames
		_show_server_room_hover_prompt()
	_update_server_light_blinking(delta)
	_update_active_intermediate_lan_cable()
	_update_arms_visibility()

## Override in scenes that put a tool in the player's hand; true switches the arms to the grab pose.
func _is_holding_tool_item() -> bool:
	return false

## The right-hand attachment point for held items, or null when there are no arms (headless).
func _get_right_hand_socket() -> Node3D:
	var arms := _arms_node as ViewmodelArms
	return arms.right_socket if arms else null

func _update_arms_visibility() -> void:
	## Show arms when the player is holding/dragging any DraggableComponent,
	## or is holding the USB cable / RJ45 cable.
	# A PC part being placed (also at the workstation): in the hand(s) instead of floating in view.
	var dragged := _dragged_component()
	if _arms_node and dragged and not is_crimping_mode and not is_chairs3_mode:
		_put_dragged_part_in_hand(dragged)
		_set_arms_visible(true, "grab")
		return
	_put_dragged_part_in_hand(null)
	if not _arms_node or is_assembly_mode or is_crimping_mode or is_chairs3_mode:
		_set_arms_visible(false)
		return

	# Pressing interact / use makes the hands reach out for a moment.
	if Input.is_action_just_pressed("interact") or Input.is_action_just_pressed("use_tool"):
		_arms_interact_timer = 1.6
		var arms_node := _arms_node as ViewmodelArms
		if arms_node:
			var kind := _arm_action_for_interact()
			# A mission that already chose the motion for this press (Pull, Throw...) keeps it.
			if arms_node.just_started_action():
				pass
			elif kind != &"Use" or not _is_holding_anything_for_arms():
				arms_node.play_action(kind)
				_arms_interact_timer = 2.2
	elif Input.is_action_pressed("use_tool"):
		_arms_interact_timer = maxf(_arms_interact_timer, 1.0)
	_arms_interact_timer = maxf(0.0, _arms_interact_timer - get_process_delta_time())

	var is_holding := _is_holding_anything_for_arms()
	var wanted := is_holding or _arms_interact_timer > 0.0 or arms_always_visible
	# Use "grab" anim when holding (resolves to Grab.R → Rest fallback chain)
	_set_arms_visible(wanted, "grab" if is_holding else "Rest")

var _arms_interact_timer: float = 0.0
var _held_part_view: PartInHand = null   # the dragged part, shown in the first-person hand(s)
var _last_dragged_part := ""


## Free Build: once a part is in, it is no longer "selected" (E would take it straight back out).
func _after_part_placed(part: String) -> void:
	var sm = get_state_manager()
	if Global.is_free_build and sm and selected_part_name == part and sm.is_part_installed(part):
		selected_part_name = ""
		update_hud()


## The DraggableComponent the player is placing right now (null if none).
func _dragged_component() -> DraggableComponent:
	for child in get_children():
		if child is DraggableComponent and child.is_dragging and child.component_data and not child.is_queued_for_deletion():
			return child
	return null


## Shows `dragged`'s part in the hand(s) (PartInHand) and hides its floating copy; null empties the hand.
func _put_dragged_part_in_hand(dragged: DraggableComponent) -> void:
	if dragged == null:
		if _held_part_view:
			_held_part_view.show_part_in_hand("", null)
		if _last_dragged_part != "":
			var sm_placed = get_state_manager()
			if sm_placed and sm_placed.is_part_installed(_last_dragged_part):
				# The part went into the PC: the hand pushes small ones in and sets big ones down.
				var small: bool = _last_dragged_part.begins_with("RAM") or _last_dragged_part in ["CPU", "SSD"]
				_arm_action(&"Insert" if small else &"Place")
			_after_part_placed(_last_dragged_part)
			_last_dragged_part = ""
		return
	_last_dragged_part = dragged.component_data.part_name
	if _held_part_view == null:
		_held_part_view = PartInHand.new()
		_held_part_view.name = "HeldPartView"
		add_child(_held_part_view)
		_held_part_view.setup(self)
	dragged.visible = false
	var part: String = dragged.component_data.part_name
	var source := parts_map.get(part) as Node3D
	_held_part_view.show_part_in_hand(part, source if source else dragged)
	_held_part_view.update_two_hands()

## Which interaction clip fits what the player is doing: insert the USB they hold, plug the cable
## they hold, press whatever button they look at, pick up a loose item, or the generic Use.
## Plays an arm action now (the event itself asked for it) and keeps the hand visible for it.
func _arm_action(kind: StringName) -> void:
	var arms := _arms_node as ViewmodelArms
	if arms == null:
		return
	arms.play_action(kind)
	_arms_interact_timer = 2.4


var _usb_inserting: bool = false

func _arm_action_for_interact() -> StringName:
	var near_pc := false
	var aa := get_node_or_null("AssemblyArea") as Node3D
	if aa and player_body:
		near_pc = player_body.global_position.distance_to(aa.global_position) < 9.0
	if usb_quest_state == USBQuestState.HAS_USB and near_pc:
		return &"Insert"
	if Global.is_rj45_crimped and not Global.pc_ethernet_connected and near_pc:
		return &"Plug"
	if _is_holding_tool_item():
		return &"Use"
	var target := _interact_target_name()
	for w in ["bin", "trash", "garbage", "waste", "basura"]:
		if target.contains(w):
			return &"Throw" if _is_holding_anything_for_arms() else &"Push"
	for w in ["door", "drawer", "cabinet", "locker", "cover", "lid"]:
		if target.contains(w):
			return &"Open"
	for w in ["screw", "knob"]:
		if target.contains(w):
			return &"Twist"
	for w in ["button", "switch", "ups", "power", "monitor", "keyboard", "mouse", "router", "socket", "port", "key"]:
		if target.contains(w):
			return &"Push"
	for w in ["usb", "cable", "brush", "spray", "cloth", "sprayer", "tool", "panel", "clipboard", "ticket", "paper", "page", "sheet", "card", "box"]:
		if target.contains(w):
			return &"Pickup"
	return &"Use"


## Lower-case name of the thing under the crosshair (its own name plus its parents'), or "".
func _interact_target_name() -> String:
	if player_camera == null:
		return ""
	var from := player_camera.global_position
	var to := from - player_camera.global_transform.basis.z.normalized() * 8.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.collide_with_areas = true
	if player_body is CollisionObject3D:
		q.exclude = [(player_body as CollisionObject3D).get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return ""
	var n := hit["collider"] as Node
	var s := ""
	for i in 3:
		if n == null:
			break
		s += String(n.name).to_lower() + " "
		n = n.get_parent()
	return s

## True while the player carries something in the hand (dragged part, USB, RJ45 cable, a tool).
func _is_holding_anything_for_arms() -> bool:
	for child in get_children():
		if child is DraggableComponent and child.get("is_dragging") == true:
			return true
	if usb_quest_state == USBQuestState.HAS_USB:
		return true
	if Global.is_rj45_crimped and not Global.pc_ethernet_connected:
		return true
	# The RJ45 cable in the hand (COC 3.1 starts with it): the arms hid it a second after the start (Debug 2)
	if is_holding_lan_cable and _held_lan_cable_mesh and is_instance_valid(_held_lan_cable_mesh) and _held_lan_cable_mesh.visible:
		return true
	return _is_holding_tool_item()

func _update_power_button_hover() -> void:
	# Only run hover logic when not in another mode
	if is_assembly_mode or is_crimping_mode or DisplayServer.get_name() == "headless":
		if _power_button_is_hovered:
			_power_button_is_hovered = false
			_apply_power_button_idle_material()
		return

	var p_btn_node = get_node_or_null("AssemblyArea/POWER BUTTON")
	var p_btn_mesh = get_node_or_null("AssemblyArea/POWER BUTTON/PowerButtonMesh") as MeshInstance3D
	if not p_btn_node or not p_btn_mesh or not player_camera:
		return

	var newly_hovered := false

	if is_near_power_button:
		# Use angle-based detection: check if camera is pointing at the button.
		# This avoids raycast being blocked by the PC case trimesh collider.
		var cam_pos = player_camera.global_position
		var btn_pos = p_btn_node.global_position
		var cam_forward = -player_camera.global_transform.basis.z.normalized()
		var to_btn = (btn_pos - cam_pos).normalized()
		var dot = cam_forward.dot(to_btn)
		# dot > 0.94 ≈ within ~20° of the button centre
		if dot > 0.94:
			newly_hovered = true

	if newly_hovered != _power_button_is_hovered:
		_power_button_is_hovered = newly_hovered
		if _power_button_is_hovered:
			if Global.is_pc_power_on:
				# Bright green hover glow
				var hover_mat = StandardMaterial3D.new()
				hover_mat.albedo_color = Color(0.2, 1.0, 0.2, 1)
				hover_mat.emission_enabled = true
				hover_mat.emission = Color(0.1, 1.0, 0.1)
				hover_mat.emission_energy_multiplier = 10.0
				p_btn_mesh.material_override = hover_mat
			else:
				# Bright red hover glow
				var hover_mat = StandardMaterial3D.new()
				hover_mat.albedo_color = Color(1.0, 0.2, 0.2, 1)
				hover_mat.emission_enabled = true
				hover_mat.emission = Color(1.0, 0.1, 0.1)
				hover_mat.emission_energy_multiplier = 8.0
				p_btn_mesh.material_override = hover_mat
		else:
			if Global.is_pc_power_on:
				# Normal green glow
				var mat = StandardMaterial3D.new()
				mat.albedo_color = Color.GREEN
				mat.emission_enabled = true
				mat.emission = Color.GREEN
				mat.emission_energy_multiplier = 4.0
				p_btn_mesh.material_override = mat
			else:
				_apply_power_button_idle_material()

	# Update status label for hover prompt
	if _power_button_is_hovered and is_near_power_button:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			var pc_on_text = "Press [E] to turn Off PC" if Global.is_pc_power_on else "Press [E] to Press Power Button"
			status_label.text = pc_on_text
			status_label.modulate = Color(1.0, 0.9, 0.2)
			
	# Update hover rectangle transparency dynamically
	if is_instance_valid(_power_hover_rect):
		var mat = _power_hover_rect.get_material_override() as StandardMaterial3D
		if mat:
			var target_alpha = 0.0
			var target_color = Color(0.2, 0.8, 1.0) # Cyan
			if _power_button_is_hovered and is_near_power_button:
				target_alpha = 0.35 # Semitransparent highlight when directly looking at it
				target_color = Color(1.0, 0.9, 0.2) # Yellow warning color when active
			elif is_near_power_button:
				target_alpha = 0.15 # Semitransparent outline/hint when hovering around it
				target_color = Color(0.2, 0.8, 1.0) # Cyan indicator when near
			
			mat.albedo_color = Color(target_color.r, target_color.g, target_color.b, target_alpha)

func _update_usb_crosshair_hover() -> void:
	if usb_quest_state == USBQuestState.NOT_STARTED:
		if usb_node and player_camera:
			var cam_pos = player_camera.global_position
			var usb_pos = usb_node.global_position
			var dist = cam_pos.distance_to(usb_pos)
			if dist < 7.0:
				var cam_forward = -player_camera.global_transform.basis.z.normalized()
				var to_usb = (usb_pos - cam_pos).normalized()
				var dot = cam_forward.dot(to_usb)
				if dot > 0.95:
					is_near_usb = true
				else:
					if usb_detection_area:
						is_near_usb = usb_detection_area.overlaps_body(player_body)
					else:
						is_near_usb = false

func _apply_power_button_idle_material() -> void:
	# Dim pulsing red idle glow when PC is off — always visible and interactable-looking
	var p_btn_mesh = get_node_or_null("AssemblyArea/POWER BUTTON/PowerButtonMesh") as MeshInstance3D
	if p_btn_mesh and not Global.is_pc_power_on:
		var idle_mat = StandardMaterial3D.new()
		idle_mat.albedo_color = Color(0.8, 0.05, 0.05, 1)
		idle_mat.emission_enabled = true
		idle_mat.emission = Color(1.0, 0.0, 0.0)
		idle_mat.emission_energy_multiplier = 2.5
		p_btn_mesh.material_override = idle_mat

# ==========================================
# SERVER ROOM UPS & PC INTERACTION SYSTEM
# ==========================================

var ups1_power_on: bool = false
var ups2_power_on: bool = false
var ups3_power_on: bool = false
var ups4_power_on: bool = false
var ups5_power_on: bool = false
var ups6_power_on: bool = false
var ups7_power_on: bool = false
var ups8_power_on: bool = false

var pc1_power_on: bool = false
var pc2_power_on: bool = false
var pc3_power_on: bool = false
var pc4_power_on: bool = false
var pc5_power_on: bool = false
var pc6_power_on: bool = false
var pc7_power_on: bool = false
var pc8_power_on: bool = false

func _get_ups_power(index: int) -> bool:
	match index:
		1: return ups1_power_on
		2: return ups2_power_on
		3: return ups3_power_on
		4: return ups4_power_on
		5: return ups5_power_on
		6: return ups6_power_on
		7: return ups7_power_on
		8: return ups8_power_on
	return false

func _set_ups_power(index: int, value: bool) -> void:
	match index:
		1: ups1_power_on = value
		2: ups2_power_on = value
		3: ups3_power_on = value
		4: ups4_power_on = value
		5: ups5_power_on = value
		6: ups6_power_on = value
		7: ups7_power_on = value
		8: ups8_power_on = value

func _get_pc_power(index: int) -> bool:
	match index:
		1: return pc1_power_on
		2: return pc2_power_on
		3: return pc3_power_on
		4: return pc4_power_on
		5: return pc5_power_on
		6: return pc6_power_on
		7: return pc7_power_on
		8: return pc8_power_on
	return false

func _set_pc_power(index: int, value: bool) -> void:
	match index:
		1: pc1_power_on = value
		2: pc2_power_on = value
		3: pc3_power_on = value
		4: pc4_power_on = value
		5: pc5_power_on = value
		6: pc6_power_on = value
		7: pc7_power_on = value
		8: pc8_power_on = value


var pc1_monitor_overlay: CanvasLayer = null
enum PC1ScreenStage { OFF, BOOT, LOADING, WELCOME, MAIN }
var pc1_screen_stage: PC1ScreenStage = PC1ScreenStage.OFF
var pc1_has_booted: bool = false

# PC1 Windows OS Simulation UI references
var pc1_start_menu: Control = null
var pc1_run_dialog: Control = null
var pc1_ncpa_window: Control = null
var pc1_cmd_window: Control = null
var pc1_server_manager_window: Control = null
var pc1_add_roles_wizard: Control = null
var pc1_dc_promo_wizard: Control = null
var pc1_flag_popup: Control = null
var pc1_tools_menu_popup: Control = null
var pc1_aduc_window: Control = null
var pc1_new_user_wizard: Control = null
var pc1_dhcp_window: Control = null
var pc1_new_scope_wizard: Control = null
var pc1_dhcp_auth_dialog: Control = null
var pc1_ethernet_props_dialog: Control = null
var pc1_ipv4_props_dialog: Control = null

var pc2_monitor_overlay: CanvasLayer = null
enum PC2ScreenStage { OFF, BOOT, LOADING, WELCOME, MAIN }
var pc2_screen_stage: PC2ScreenStage = PC2ScreenStage.OFF
var pc2_has_booted: bool = false
var pc2_start_menu: Control = null
var pc2_ncpa_window: Control = null
var pc2_sysdm_window: Control = null
var pc2_domain_change_dialog: Control = null
var pc2_sec_auth_dialog: Control = null
var pc2_run_dialog: Control = null

var pc1_draft_ip: String = ""
var pc1_draft_subnet: String = ""
var pc1_draft_dns: String = ""

var server_switch_power_on: bool = false
var _server_light_timer: float = 0.0
var _server_light_state: bool = false

var hovered_server_button: String = ""

# Inventory and LAN cabling state variables
var inventory_button: Button = null
var inventory_modal: CanvasLayer = null
var selected_lan_cable_type: String = "" # "straight" or "crossover"
var is_holding_lan_cable: bool = false
var _held_lan_cable_mesh: Node3D = null
var _held_usb_mesh: Node3D = null
var rj45_connected_step: int = 0

var inserted_switch_pc1: bool = false
var inserted_switch_pc2: bool = false
var connected_cable_pc1: bool = false
var connected_cable_pc2: bool = false

func _setup_server_room_components() -> void:
	# --- UPS 1 to 8 Lights, PC 1 to 8 Indicators & Interaction Areas ---
	for i in range(1, 9):
		_setup_ups_system("UPS" + str(i), "LIGHT_YELLOW_UPS" + str(i), "LIGHT_GREEN_UPS" + str(i), "POWER_BUTTON_UPS" + str(i))
		_setup_pc_system("pc_" + str(i), "PC_" + str(i) + "_LIGHT_INDECATOR", "PC_" + str(i) + "_POWER_BUTTON", "PC_" + str(i) + "_SCREEN")

	
	# --- Server Switch Light & Power Button ---
	_setup_server_switch_system()
	
	# --- Setup Inventory UI & Held LAN Cable / USB ---
	_setup_server_inventory_ui()
	_setup_held_lan_cable_model()
	_setup_held_usb_model()
	_setup_ups_main_default_visuals()

func _setup_held_usb_model() -> void:
	if not player_camera:
		return
	var existing := _find_held_item("HeldUSB")
	if existing:
		_held_usb_mesh = existing
		return

	var usb_scene = load("res://assets/TOOLS/USB.glb") as PackedScene
	if usb_scene:
		var instance = usb_scene.instantiate()
		instance.name = "HeldUSB"
		# Fallback (no arms): bottom-right of the camera view, rotated and scaled to match the reference screenshot
		var rot_basis = Basis(Vector3.UP, deg_to_rad(105)) * Basis(Vector3.RIGHT, deg_to_rad(-18)) * Basis(Vector3.FORWARD, deg_to_rad(8))
		instance.transform = Transform3D(rot_basis, Vector3(0.28, -0.18, -0.42))
		instance.scale = Vector3(0.045, 0.045, 0.045)
		_attach_held_item(instance, "usb")
		_held_usb_mesh = instance
		_held_usb_mesh.visible = false

## Finds a held-item node whether it lives on the camera (no arms) or in a hand socket.
func _find_held_item(item_name: String) -> Node3D:
	if player_camera and player_camera.has_node(item_name):
		return player_camera.get_node(item_name)
	if _arms_node:
		return _arms_node.find_child(item_name, true, false) as Node3D
	return null

## Puts an item in the player's hand (ViewmodelArms socket, using its grip preset so the
## item follows the hand's bob/sway). Falls back to the camera with the transform the caller set.
func _attach_held_item(item: Node3D, preset: String) -> void:
	var arms := _arms_node as ViewmodelArms
	if arms and arms.attach_item(item, preset):
		return
	player_camera.add_child(item)

func _init_server_cables_visibility() -> void:
	# Hide RJ45 connectors and blue cables by default
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", false)
	_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", false)
	_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", false)
	_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", false)
	
	var set_node = get_node_or_null("Set")
	if not set_node:
		set_node = self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable1 = server_cables.get_node_or_null("RJ45_TO_PC1_Cable_Mesh")
		if cable1: cable1.visible = false
		var cable2 = server_cables.get_node_or_null("RJ45_TO_PC2_Cable_Mesh")
		if cable2: cable2.visible = false

func _set_node_hierarchy_visible(path_str: String, vis: bool) -> void:
	var n = get_node_or_null(path_str)
	if not n:
		n = _find_node_recursive(self, path_str.get_file())
	if n:
		n.visible = vis

func _setup_server_inventory_ui() -> void:
	var ui_node = get_node_or_null("UI")
	if not ui_node:
		return
		
	# Create Inventory Button on Right-Middle of screen
	if not ui_node.has_node("InventoryButton"):
		var inv_btn = Button.new()
		inv_btn.name = "InventoryButton"
		inv_btn.text = ""
		inv_btn.custom_minimum_size = Vector2(64, 64)
		inv_btn.anchors_preset = Control.PRESET_CENTER_RIGHT
		inv_btn.anchor_left = 1.0
		inv_btn.anchor_top = 0.5
		inv_btn.anchor_right = 1.0
		inv_btn.anchor_bottom = 0.5
		inv_btn.offset_left = -80
		inv_btn.offset_top = -32
		inv_btn.offset_right = -16
		inv_btn.offset_bottom = 32
		
		var icon_tex = load("res://assets/UI ICONS/Inventory_Icon.png") as Texture2D
		if icon_tex:
			inv_btn.icon = icon_tex
			inv_btn.expand_icon = true
			
		inv_btn.visible = not Global.is_tutorial_mode
		inv_btn.pressed.connect(toggle_server_inventory)
		ui_node.add_child(inv_btn)
		inventory_button = inv_btn
		
	# Create Inventory Modal Popup
	if not ui_node.has_node("ServerInventoryModal"):
		var modal = CanvasLayer.new()
		modal.name = "ServerInventoryModal"
		modal.visible = false
		
		var backdrop = ColorRect.new()
		backdrop.color = Color(0, 0, 0, 0.65)
		backdrop.anchors_preset = Control.PRESET_FULL_RECT
		modal.add_child(backdrop)
		
		var panel = PanelContainer.new()
		panel.anchors_preset = Control.PRESET_CENTER
		panel.anchor_left = 0.5
		panel.anchor_top = 0.5
		panel.anchor_right = 0.5
		panel.anchor_bottom = 0.5
		panel.offset_left = -220
		panel.offset_top = -140
		panel.offset_right = 220
		panel.offset_bottom = 140
		modal.add_child(panel)
		
		var vbox = VBoxContainer.new()
		vbox.add_theme_constant_override("separation", 15)
		panel.add_child(vbox)
		
		var title = Label.new()
		title.text = "Select LAN Cable Type"
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		title.add_theme_font_size_override("font_size", 22)
		vbox.add_child(title)
		
		var hbox = HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 20)
		hbox.alignment = BoxContainer.ALIGNMENT_CENTER
		vbox.add_child(hbox)
		
		var rj45_icon = load("res://assets/UI ICONS/rj-45.png") as Texture2D
		
		# Option 1: Straight Through
		var btn_straight = Button.new()
		btn_straight.text = "Straight Through"
		btn_straight.custom_minimum_size = Vector2(170, 110)
		btn_straight.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_straight.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		if rj45_icon:
			btn_straight.icon = rj45_icon
			btn_straight.expand_icon = true
		btn_straight.pressed.connect(func(): _select_lan_cable("straight"))
		hbox.add_child(btn_straight)
		
		# Option 2: Crossover
		var btn_crossover = Button.new()
		btn_crossover.text = "Crossover"
		btn_crossover.custom_minimum_size = Vector2(170, 110)
		btn_crossover.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		btn_crossover.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		if rj45_icon:
			btn_crossover.icon = rj45_icon
			btn_crossover.expand_icon = true
		btn_crossover.pressed.connect(func(): _select_lan_cable("crossover"))
		hbox.add_child(btn_crossover)
		
		ui_node.add_child(modal)
		inventory_modal = modal

func toggle_server_inventory() -> void:
	if Global.is_tutorial_mode:
		if inventory_button: inventory_button.visible = false
		if inventory_modal: inventory_modal.visible = false
		return
	if inventory_modal:
		inventory_modal.visible = not inventory_modal.visible
		if inventory_modal.visible:
			Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _select_lan_cable(cable_type: String) -> void:
	selected_lan_cable_type = cable_type
	is_holding_lan_cable = true
	if inventory_modal:
		inventory_modal.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	if _held_lan_cable_mesh:
		_held_lan_cable_mesh.visible = true
		
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		var type_name = "Straight Through" if cable_type == "straight" else "Crossover"
		status_label.text = type_name + " Cable selected! Aim at Server Switch LAN port & press [E]."
		status_label.modulate = Color(0.3, 0.9, 1.0)

func _setup_held_lan_cable_model() -> void:
	if not player_camera:
		return
	var existing := _find_held_item("HeldLANCable")
	if existing:
		_held_lan_cable_mesh = existing
		return

	var cable_scene = load("res://assets/RJ45 Assets/RJ45-Crimpt.glb") as PackedScene
	if cable_scene:
		var instance = cable_scene.instantiate()
		instance.name = "HeldLANCable"
		instance.transform = Transform3D(
			Basis(Vector3.UP, deg_to_rad(180)) * Basis(Vector3.RIGHT, deg_to_rad(-15)),
			Vector3(0.35, -0.28, -0.45)
		)
		instance.scale = Vector3(0.25, 0.25, 0.25)
		_attach_held_item(instance, "lan_cable")
		_held_lan_cable_mesh = instance
		_held_lan_cable_mesh.visible = false

func _setup_server_switch_system() -> void:
	var switch_parent = get_node_or_null("SERVER_SWITCH")
	if not switch_parent:
		switch_parent = _find_node_recursive(self, "SERVER_SWITCH")
	if not switch_parent:
		return
		
	var light_node = _find_node_recursive(switch_parent, "SERVER_LIGHT")
	if light_node and not light_node.has_node("IndicatorMesh"):
		var mesh_inst = _create_glowing_sphere_mesh(Color(1.0, 0.8, 0.0), 0.015)
		light_node.add_child(mesh_inst)
		light_node.visible = true

func _setup_ups_system(ups_node_name: String, yellow_name: String, green_name: String, btn_name: String) -> void:
	var ups_parent = get_node_or_null(ups_node_name)
	if not ups_parent:
		return
		
	var yellow_node = _find_node_recursive(ups_parent, yellow_name)
	if yellow_node and not yellow_node.has_node("IndicatorMesh"):
		var mesh_inst = _create_glowing_sphere_mesh(Color(1.0, 0.8, 0.0), 0.025)
		yellow_node.add_child(mesh_inst)
		yellow_node.visible = true
		
	var green_node = _find_node_recursive(ups_parent, green_name)
	if green_node and not green_node.has_node("IndicatorMesh"):
		var mesh_inst = _create_glowing_sphere_mesh(Color(0.0, 1.0, 0.0), 0.025)
		green_node.add_child(mesh_inst)
		green_node.visible = false

func _create_glowing_sphere_mesh(color: Color, radius: float = 0.006) -> MeshInstance3D:
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "IndicatorMesh"
	var sphere = SphereMesh.new()
	sphere.radius = radius
	sphere.height = radius * 2.0
	mesh_inst.mesh = sphere
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	mesh_inst.material_override = mat
	return mesh_inst

func _setup_pc_system(pc_node_name: String, indicator_name: String, btn_name: String, screen_name: String) -> void:
	var pc_parent = get_node_or_null(pc_node_name)
	if not pc_parent:
		return
		
	var indicator_node = _find_node_recursive(pc_parent, indicator_name)
	if indicator_node and not indicator_node.has_node("IndicatorMesh"):
		var mesh_inst = _create_glowing_indicator_mesh(Color(1.0, 0.1, 0.1))
		indicator_node.add_child(mesh_inst)
		indicator_node.visible = false # Hidden until UPS powers the PC

func _create_glowing_indicator_mesh(color: Color) -> MeshInstance3D:
	var mesh_inst = MeshInstance3D.new()
	mesh_inst.name = "IndicatorMesh"
	
	# Reuse the cylinder mesh style from AssemblyArea/POWER BUTTON/PowerButtonMesh scaled down
	var ref_p_btn = get_node_or_null("AssemblyArea/POWER BUTTON/PowerButtonMesh") as MeshInstance3D
	if ref_p_btn and ref_p_btn.mesh:
		mesh_inst.mesh = ref_p_btn.mesh.duplicate()
		mesh_inst.transform = ref_p_btn.transform
	else:
		var cyl = CylinderMesh.new()
		cyl.top_radius = 0.05
		cyl.bottom_radius = 0.05
		cyl.height = 0.02
		mesh_inst.mesh = cyl
		mesh_inst.rotation_degrees = Vector3(90, 0, 0)
		
	# Scale down indicator light mesh to fit small indicator LED slots
	mesh_inst.scale *= 0.25
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.emission_enabled = true
	mat.emission = color
	mat.emission_energy_multiplier = 4.0
	mesh_inst.material_override = mat
	return mesh_inst

var _hover_found := {}          # id: node found by the scene-wide search (or null)
var _hover_found_time := 0


## Phones: the scene-wide search for a hover target, remembered for half a second: done for every target on
## every frame, it was most of this function's time (benchmark on a Snapdragon 695). A node that is
## added later is still found within half a second.
func _hover_search(id: String) -> Node:
	if not Global.is_mobile:
		return _find_node_recursive(self, id)      # PCs: as before
	var now := Time.get_ticks_msec()
	if now - _hover_found_time > 500:
		_hover_found.clear()
		_hover_found_time = now
	if _hover_found.has(id):
		var n = _hover_found[id]
		if n == null or is_instance_valid(n):
			return n
	var found := _find_node_recursive(self, id)
	_hover_found[id] = found
	return found


func _update_server_room_hover() -> void:
	if not player_camera:
		return
		
	var cam_pos = player_camera.global_position
	var cam_forward = -player_camera.global_transform.basis.z.normalized()
	
	var candidates = [
		{"id": "POWER_BUTTON_UPS_Main", "path": "UPS_Main/POWER_BUTTON_UPS2"},
		{"id": "POWER_BUTTON_MAIN_PC", "path": "AssemblyArea/Power_Button_Main_PC"},
		{"id": "USB_DESK", "path": "AssemblyArea/USB_Desk"},
		{"id": "USB_PC", "path": "AssemblyArea/USB_PC"},
		{"id": "ROUTER_RJ45_SOCKET", "path": "Router/RJ45 SOCKET ROUTER"},
		{"id": "PC_MAIN_RJ45_SOCKET", "path": "Router/RJ45_TO_PC_Main_PC_Socket"},
		{"id": "MAIN_PC_MONITOR", "path": "AssemblyArea/Monitor_Screen_Main_PC"},
		{"id": "POWER_BUTTON_UPS1", "path": "UPS1/POWER_BUTTON_UPS1"},
		{"id": "POWER_BUTTON_UPS2", "path": "UPS2/POWER_BUTTON_UPS2"},
		{"id": "POWER_BUTTON_UPS3", "path": "UPS3/POWER_BUTTON_UPS3"},
		{"id": "POWER_BUTTON_UPS4", "path": "UPS4/POWER_BUTTON_UPS4"},
		{"id": "POWER_BUTTON_UPS5", "path": "UPS5/POWER_BUTTON_UPS5"},
		{"id": "POWER_BUTTON_UPS6", "path": "UPS6/POWER_BUTTON_UPS6"},
		{"id": "POWER_BUTTON_UPS7", "path": "UPS7/POWER_BUTTON_UPS7"},
		{"id": "POWER_BUTTON_UPS8", "path": "UPS8/POWER_BUTTON_UPS8"},
		{"id": "PC_1_POWER_BUTTON", "path": "pc_1/PC_1_POWER_BUTTON"},
		{"id": "PC_2_POWER_BUTTON", "path": "pc_2/PC_2_POWER_BUTTON"},
		{"id": "PC_3_POWER_BUTTON", "path": "pc_3/PC_3_POWER_BUTTON"},
		{"id": "PC_4_POWER_BUTTON", "path": "pc_4/PC_4_POWER_BUTTON"},
		{"id": "PC_5_POWER_BUTTON", "path": "pc_5/PC_5_POWER_BUTTON"},
		{"id": "PC_6_POWER_BUTTON", "path": "pc_6/PC_6_POWER_BUTTON"},
		{"id": "PC_7_POWER_BUTTON", "path": "pc_7/PC_7_POWER_BUTTON"},
		{"id": "PC_8_POWER_BUTTON", "path": "pc_8/PC_8_POWER_BUTTON"},
		{"id": "PC_1_SCREEN", "path": "pc_1/PC_1_SCREEN"},
		{"id": "PC_2_SCREEN", "path": "pc_2/PC_2_SCREEN"},
		{"id": "PC_3_SCREEN", "path": "pc_3/PC_3_SCREEN"},
		{"id": "PC_4_SCREEN", "path": "pc_4/PC_4_SCREEN"},
		{"id": "PC_5_SCREEN", "path": "pc_5/PC_5_SCREEN"},
		{"id": "PC_6_SCREEN", "path": "pc_6/PC_6_SCREEN"},
		{"id": "PC_7_SCREEN", "path": "pc_7/PC_7_SCREEN"},
		{"id": "PC_8_SCREEN", "path": "pc_8/PC_8_SCREEN"},
		{"id": "SERVER_POWER_BUTTON", "path": "SERVER_SWITCH/SERVER_POWER_BUTTON"},
		{"id": "LANCABLE_INSERT_TO_PC1", "path": "SERVER_SWITCH/LANCABLE_INSERT_TO_PC1"},
		{"id": "LANCABLE_INSERT_TO_PC2", "path": "SERVER_SWITCH/LANCABLE_INSERT_TO_PC2"},
		{"id": "PC1_LAN_CABLE_INSERT", "path": "pc_1/LAN_CABLE_INSERT"},
		{"id": "PC2_LAN_CABLE_INSERT", "path": "pc_2/LAN_CABLE_INSERT"}
	]
	
	var best_btn: String = ""
	var best_dot: float = 0.85
	
	for c in candidates:
		var node = get_node_or_null(c["path"])
		if not node and c["id"] == "ROUTER_RJ45_SOCKET":
			node = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
			if not node: node = get_node_or_null("Router/RJ45_TO_PC_Main")
		if not node and c["id"] == "PC_MAIN_RJ45_SOCKET":
			node = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
			if not node: node = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if not node:
			node = _hover_search(c["id"])
		if c["id"] == "MAIN_PC_MONITOR":
			continue          # handled below with the screen hitbox
		if node and player_body:
			var dist = cam_pos.distance_to(node.global_position)
			if dist < 5.0:
				var to_target = (node.global_position - cam_pos).normalized()
				var dot = cam_forward.dot(to_target)
				if dot > best_dot:
					best_dot = dot
					best_btn = c["id"]
					
	if best_dot < 0.97 and is_aiming_at_main_monitor() and has_node("AssemblyArea/Monitor_Screen_Main_PC"):
		best_btn = "MAIN_PC_MONITOR"
	hovered_server_button = best_btn
	_show_server_room_hover_prompt()


func _show_server_room_hover_prompt() -> void:
	if hovered_server_button != "":
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			if hovered_server_button.begins_with("POWER_BUTTON_UPS") and hovered_server_button != "POWER_BUTTON_UPS_Main":
				var ups_num = int(hovered_server_button.replace("POWER_BUTTON_UPS", ""))
				status_label.text = ("Press [E] to Power OFF UPS" + str(ups_num)) if _get_ups_power(ups_num) else ("Press [E] to Power ON UPS" + str(ups_num))
			elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_POWER_BUTTON"):
				var pc_num = int(hovered_server_button.split("_")[1])
				if Global.active_simulator_quest == 35 and pc_num == 1:
					status_label.text = "PC 1 Server is ON (Domain Controller)"
				else:
					status_label.text = ("Press [E] to Power OFF PC " + str(pc_num)) if _get_pc_power(pc_num) else (("Press [E] to Power ON PC " + str(pc_num)) if _get_ups_power(pc_num) else ("PC " + str(pc_num) + " Needs Power from UPS" + str(pc_num)))
			elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_SCREEN"):
				var pc_num = int(hovered_server_button.split("_")[1])
				if Global.active_simulator_quest == 35 and pc_num == 1:
					status_label.text = "PC 1 Domain Controller Server"
				elif _get_pc_power(pc_num):
					status_label.text = "Press [E] to interact with PC " + str(pc_num) + " Monitor"
				else:
					status_label.text = "PC " + str(pc_num) + " must be turned on first"
			else:
				match hovered_server_button:
					"POWER_BUTTON_UPS_Main":
						if Global.active_simulator_quest == 35:
							status_label.text = "UPS 1 Power is ON"
						else:
							status_label.text = "Press [E] to Power OFF UPS_Main" if ups_main_power_on else "Press [E] to Power ON UPS_Main"
					"POWER_BUTTON_MAIN_PC":
						status_label.text = ("Press [E] to Power OFF Main PC" if Global.is_pc_power_on else "Press [E] to Power ON Main PC") if ups_main_power_on else "Turn on the UPS_Main first!"
					"USB_DESK":
						status_label.text = "Press [E] to Pick Up USB Drive" if usb_quest_state == USBQuestState.NOT_STARTED else ""
					"USB_PC":
						status_label.text = "Press [E] to Insert USB into PC Slot" if usb_quest_state == USBQuestState.HAS_USB else ("USB Inserted" if usb_quest_state == USBQuestState.INSERTED else "Pick up the USB from desk first!")
					"ROUTER_RJ45_SOCKET":
						status_label.text = "Press [E] to Plug RJ45 Cable into Router Socket" if (Global.is_rj45_crimped and not rj45_main_router_plugged) else ("Router Socket Plugged" if rj45_main_router_plugged else "")
					"PC_MAIN_RJ45_SOCKET":
						status_label.text = "Press [E] to Plug RJ45 Cable into PC Socket" if (Global.is_rj45_crimped and not rj45_main_pc_plugged) else ("PC Socket Plugged" if rj45_main_pc_plugged else "")
					"MAIN_PC_MONITOR":
						status_label.text = "Press [E] to Interact with Monitor Screen" if Global.is_pc_power_on else "PC must be powered on first"
					"SERVER_POWER_BUTTON":
						if Global.active_simulator_quest == 35:
							status_label.text = "Server Switch is ON"
						else:
							status_label.text = "Press [E] to Power OFF Server Switch" if server_switch_power_on else "Press [E] to Power ON Server Switch"
					"LANCABLE_INSERT_TO_PC1":
						status_label.text = "Press [E] to Connect LAN Cable to Server Switch (PC1 Port)" if is_holding_lan_cable and not inserted_switch_pc1 else ("Server Switch Port PC1 Plugged" if inserted_switch_pc1 else "Select LAN Cable from Inventory [I]")
					"LANCABLE_INSERT_TO_PC2":
						status_label.text = "Press [E] to Connect LAN Cable to Server Switch (PC2 Port)" if is_holding_lan_cable and not inserted_switch_pc2 else ("Server Switch Port PC2 Plugged" if inserted_switch_pc2 else "Select LAN Cable from Inventory [I]")
					"PC1_LAN_CABLE_INSERT":
						status_label.text = "Press [E] to Connect LAN Cable to PC 1" if is_holding_lan_cable and not connected_pc1_side else ("PC 1 Port Plugged" if connected_pc1_side else "Select LAN Cable from Inventory [I]")
					"PC2_LAN_CABLE_INSERT":
						status_label.text = "Press [E] to Connect LAN Cable to PC 2" if is_holding_lan_cable and not connected_pc2_side else ("PC 2 Port Plugged" if connected_pc2_side else "Select LAN Cable from Inventory [I]")
			status_label.modulate = Color(1.0, 0.9, 0.2)

func _handle_server_room_click() -> bool:
	if hovered_server_button == "":
		return false
		
	match hovered_server_button:
		"POWER_BUTTON_UPS_Main":
			if Global.active_simulator_quest == 35:
				return true
			_toggle_ups_main()
			return true
		"POWER_BUTTON_MAIN_PC":
			_press_power_button()
			return true
		"USB_DESK":
			_pickup_usb_desk()
			return true
		"USB_PC":
			if usb_quest_state == USBQuestState.HAS_USB:
				_insert_usb()
				return true
			elif usb_quest_state == USBQuestState.INSERTED:
				_pickup_usb_pc()
				return true
			else:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "You must pick up the USB from the desk first!"
					status_label.modulate = Color(1.0, 0.4, 0.4)
				return true
		"ROUTER_RJ45_SOCKET":
			_interact_rj45_socket("router")
			return true
		"PC_MAIN_RJ45_SOCKET":
			_interact_rj45_socket("pc")
			return true
		"MAIN_PC_MONITOR":
			_interact_main_pc_monitor()
			return true

	if hovered_server_button.begins_with("POWER_BUTTON_UPS") and hovered_server_button != "POWER_BUTTON_UPS_Main":
		var ups_num = int(hovered_server_button.replace("POWER_BUTTON_UPS", ""))
		_toggle_ups("UPS" + str(ups_num), ups_num)
		return true
	elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_POWER_BUTTON"):
		var pc_num = int(hovered_server_button.split("_")[1])
		if Global.active_simulator_quest == 35 and pc_num == 1:
			return true
		_toggle_pc("pc_" + str(pc_num), pc_num)
		return true
	elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_SCREEN"):
		var pc_num = int(hovered_server_button.split("_")[1])
		if Global.active_simulator_quest == 35 and pc_num == 1:
			return true
		if _get_pc_power(pc_num):
			if pc_num == 1:
				_start_pc1_screen_sequence()
			elif pc_num == 2:
				_start_pc2_screen_sequence()
			else:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "PC " + str(pc_num) + " is online."
					status_label.modulate = Color(0.4, 1.0, 0.4)
			return true
		else:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "PC " + str(pc_num) + " must be turned on first!"
				status_label.modulate = Color(1.0, 0.4, 0.4)
			return true
	else:
		match hovered_server_button:
			"SERVER_POWER_BUTTON":
				if Global.active_simulator_quest == 35:
					return true
				_toggle_server_switch()
				return true
			"LANCABLE_INSERT_TO_PC1":
				return _interact_lan_port(1, "switch")
			"LANCABLE_INSERT_TO_PC2":
				return _interact_lan_port(2, "switch")
			"PC1_LAN_CABLE_INSERT":
				return _interact_lan_port(1, "pc")
			"PC2_LAN_CABLE_INSERT":
				return _interact_lan_port(2, "pc")
	return false

func _setup_ups_main_default_visuals() -> void:
	var ups_main = get_node_or_null("UPS_Main")
	if ups_main:
		var ups_yellow = ups_main.get_node_or_null("LIGHT_YELLOW_UPS2")
		if not ups_yellow: ups_yellow = ups_main.get_node_or_null("LIGHT_YELLOW_UPS_Main")
		var ups_green = ups_main.get_node_or_null("LIGHT_GREEN_UPS2")
		if not ups_green: ups_green = ups_main.get_node_or_null("LIGHT_GREEN_UPS_Main")
		
		if ups_yellow:
			if not ups_yellow.has_node("IndicatorMesh"):
				ups_yellow.add_child(_create_glowing_sphere_mesh(Color(1.0, 0.8, 0.0), 0.025))
			ups_yellow.visible = true
			
		if ups_green:
			if not ups_green.has_node("IndicatorMesh"):
				ups_green.add_child(_create_glowing_sphere_mesh(Color(0.0, 1.0, 0.0), 0.025))
			ups_green.visible = false
			
	var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
	if light_ind:
		light_ind.visible = false
		if not light_ind.has_node("IndicatorMesh"):
			var mesh_inst = _create_glowing_indicator_mesh(Color(1.0, 0.1, 0.1))
			light_ind.add_child(mesh_inst)
	
	# Default hide USB_PC and RJ45 cable models in AssemblyArea/Router
	var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
	if usb_pc: usb_pc.visible = false
	if usb_node: usb_node.visible = false

	var rj45_socket_router = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
	if not rj45_socket_router: rj45_socket_router = get_node_or_null("Router/RJ45 SOCKET ROUTER")
	if rj45_socket_router: rj45_socket_router.visible = false
	
	var rj45_cable = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
	if not rj45_cable: rj45_cable = get_node_or_null("Router/RJ45_TO_PC_Main")
	if rj45_cable:
		rj45_cable.visible = false
		for child in rj45_cable.get_children():
			child.visible = false
			
	var rj45_pc_socket = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
	if not rj45_pc_socket: rj45_pc_socket = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
	if rj45_pc_socket:
		rj45_pc_socket.visible = false
		for child in rj45_pc_socket.get_children():
			child.visible = false
			
	var rj45_hand = get_node_or_null("RJ45_HAND")
	if rj45_hand:
		rj45_hand.visible = false

func _set_light_indicator_color(col: Color) -> void:
	var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
	if not light_ind:
		return
	light_ind.visible = true
	
	if not light_ind.has_node("IndicatorMesh"):
		var mesh_inst = _create_glowing_indicator_mesh(col)
		light_ind.add_child(mesh_inst)
		
	var mat = StandardMaterial3D.new()
	mat.albedo_color = col
	mat.emission_enabled = true
	mat.emission = col
	mat.emission_energy_multiplier = 5.0

	for child in light_ind.get_children():
		if child is MeshInstance3D:
			child.material_override = mat
		elif child is Light3D:
			child.light_color = col
			child.light_energy = 3.0
			child.visible = true
			
	var light_child = light_ind.get_node_or_null("IndicatorLight") as OmniLight3D
	if not light_child:
		light_child = OmniLight3D.new()
		light_child.name = "IndicatorLight"
		light_ind.add_child(light_child)
		
	light_child.visible = true
	light_child.light_color = col
	light_child.light_energy = 3.0
	light_child.omni_range = 1.0

func _toggle_ups_main() -> void:
	_arm_action(&"Push")
	ups_main_power_on = not ups_main_power_on
	var ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS2")
	if not ups_yellow: ups_yellow = get_node_or_null("UPS_Main/LIGHT_YELLOW_UPS_Main")
	var ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS2")
	if not ups_green: ups_green = get_node_or_null("UPS_Main/LIGHT_GREEN_UPS_Main")
	
	if ups_yellow: ups_yellow.visible = not ups_main_power_on
	if ups_green: ups_green.visible = ups_main_power_on
	
	if ups_main_power_on:
		_set_light_indicator_color(Color.RED)
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "UPS_Main Power ON! AssemblyArea Light Indicator is RED."
			status_label.modulate = Color(0.3, 0.9, 1.0)
	else:
		var light_ind = get_node_or_null("AssemblyArea/Light_Indecator")
		if light_ind: light_ind.visible = false
		if Global.is_pc_power_on:
			Global.is_pc_power_on = false
			_set_pc_power_visuals(false)
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "UPS_Main Power OFF."
			status_label.modulate = Color(1.0, 0.5, 0.5)
			
	var click_sfx = load("res://Sounds/placing.mp3")
	if click_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = click_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _interact_rj45_socket(side: String) -> void:
	_arm_action(&"Plug")
	if not Global.is_rj45_crimped:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "You need to crimp the RJ45 cable first."
			status_label.modulate = Color.RED
		return

	var cm = get_node_or_null("CableManager")
	
	if rj45_connected_step == 0:
		rj45_connected_step = 1
		if side == "router":
			rj45_main_router_plugged = true
			var rj45_socket_router = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
			if not rj45_socket_router: rj45_socket_router = get_node_or_null("Router/RJ45 SOCKET ROUTER")
			if rj45_socket_router: rj45_socket_router.visible = true
			
			var rj45_main = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
			if not rj45_main: rj45_main = get_node_or_null("Router/RJ45_TO_PC_Main")
			if rj45_main:
				rj45_main.visible = true
				for child in rj45_main.get_children():
					if child.name.begins_with("RJ45Cable_Start_To_PC_Main_Curve"):
						child.visible = false
					elif child.name == "RJ45Cable_Start_To_PC_Main":
						child.visible = true
						
			_setup_held_lan_cable_model()
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = true
			
			if cm and cm.has_method("transition_to_state"):
				cm.call("transition_to_state", 2) # CableState.CONNECTED_ROUTER
				
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "RJ45 Connector inserted into Router! Now insert the other end into PC Socket."
				status_label.modulate = Color(0.3, 0.9, 1.0)
				
		elif side == "pc":
			rj45_main_pc_plugged = true
			var rj45_pc_socket = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
			if not rj45_pc_socket: rj45_pc_socket = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
			if rj45_pc_socket:
				rj45_pc_socket.visible = true
				for child in rj45_pc_socket.get_children():
					child.visible = true
					
			_setup_held_lan_cable_model()
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = true
			
			if cm and cm.has_method("transition_to_state"):
				cm.call("transition_to_state", 3) # CableState.CONNECTED_PC
				
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "RJ45 Connector inserted into PC Socket! Now insert the other end into Router Socket."
				status_label.modulate = Color(0.3, 0.9, 1.0)
				
	elif rj45_connected_step == 1:
		if (side == "router" and rj45_main_router_plugged) or (side == "pc" and rj45_main_pc_plugged):
			return
			
		rj45_connected_step = 2
		rj45_main_router_plugged = true
		rj45_main_pc_plugged = true
		
		var rj45_socket_router = get_node_or_null("AssemblyArea/Router/RJ45 SOCKET ROUTER")
		if not rj45_socket_router: rj45_socket_router = get_node_or_null("Router/RJ45 SOCKET ROUTER")
		if rj45_socket_router: rj45_socket_router.visible = true
		
		var rj45_pc_socket = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main_PC_Socket")
		if not rj45_pc_socket: rj45_pc_socket = get_node_or_null("Router/RJ45_TO_PC_Main_PC_Socket")
		if rj45_pc_socket:
			rj45_pc_socket.visible = true
			for child in rj45_pc_socket.get_children():
				child.visible = true
				
		var rj45_main = get_node_or_null("AssemblyArea/Router/RJ45_TO_PC_Main")
		if not rj45_main: rj45_main = get_node_or_null("Router/RJ45_TO_PC_Main")
		if rj45_main:
			rj45_main.visible = true
			for child in rj45_main.get_children():
				child.visible = true
				
		if _held_lan_cable_mesh:
			_held_lan_cable_mesh.visible = false
			
		var server_cables = get_node_or_null("ServerCables")
		if server_cables and server_cables.has_method("_update_cables"):
			server_cables.call("_update_cables", true)
			
		var sc_rj45_mesh = get_node_or_null("ServerCables/RJ45_TO_PC_Main_Cable_Mesh")
		if sc_rj45_mesh:
			sc_rj45_mesh.visible = true
		
		Global.pc_ethernet_connected = true
		Global.is_network_wired = true
		
		if cm and cm.has_method("transition_to_state"):
			cm.call("transition_to_state", 4) # CableState.CONNECTED_BOTH
			
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "RJ45 LAN Cable fully connected between Router and Main PC!"
			status_label.modulate = Color.GREEN

	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)

func _interact_main_pc_monitor() -> void:
	if not Global.is_pc_power_on:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Turn on the PC power button first!"
			status_label.modulate = Color.RED
		return
		
	if usb_quest_state != USBQuestState.INSERTED:
		_show_no_bootable_device_overlay()
	else:
		LoadingScreen.go("res://scenes/monitor_interaction.tscn")

func _show_no_bootable_device_overlay() -> void:
	if no_boot_overlay and is_instance_valid(no_boot_overlay):
		return
		
	no_boot_overlay = CanvasLayer.new()
	no_boot_overlay.name = "NoBootOverlay"
	add_child(no_boot_overlay)
	
	var control = Control.new()
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	no_boot_overlay.add_child(control)
	
	# Background Texture: BOOT SCREEN.png
	var bg_rect = TextureRect.new()
	bg_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if boot_tex:
		bg_rect.texture = boot_tex
	else:
		var bg = ColorRect.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.color = Color(0.02, 0.02, 0.04, 0.95)
		control.add_child(bg)
	control.add_child(bg_rect)
	
	# Bottom Center prompt layout
	var bottom_box = VBoxContainer.new()
	bottom_box.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_box.offset_top = -140.0
	bottom_box.offset_bottom = -30.0
	bottom_box.alignment = BoxContainer.ALIGNMENT_CENTER
	bottom_box.add_theme_constant_override("separation", 8)
	control.add_child(bottom_box)
	
	var msg = Label.new()
	msg.text = "No bootable USB inserted"
	msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	msg.add_theme_font_size_override("font_size", 26)
	msg.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	bottom_box.add_child(msg)
	
	var esc_hint = Label.new()
	esc_hint.text = "Press [ESC] to exit"
	esc_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	esc_hint.add_theme_font_size_override("font_size", 16)
	esc_hint.add_theme_color_override("font_color", Color(0.75, 0.75, 0.75))
	bottom_box.add_child(esc_hint)
	
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)

func _close_no_bootable_device_overlay() -> void:
	if no_boot_overlay and is_instance_valid(no_boot_overlay):
		no_boot_overlay.queue_free()
		no_boot_overlay = null
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

# Track individual port insertion states independently of order
var connected_pc1_side: bool = false
var connected_pc2_side: bool = false

# Active session tracking for current held cable's pair (0 = unassigned, 1 = PC1 pair, 2 = PC2 pair)
var active_cable_pair_index: int = 0

func _interact_lan_port(pc_index: int, target_side: String) -> bool:
	_arm_action(&"Plug")
	if not is_holding_lan_cable:
		return false
		
	# If player already plugged Point A for a specific cable pair, enforce Point B must be the same pair
	if active_cable_pair_index != 0 and active_cable_pair_index != pc_index:
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "⚠️ Invalid Connection! Connect to PC " + str(active_cable_pair_index) + " pair."
			status_label.modulate = Color(1.0, 0.2, 0.2)
		print("[Server Room] Blocked invalid port cross-connection. Active pair is: PC", active_cable_pair_index)
		return false
		
	var play_sfx := false
	
	if pc_index == 1:
		if target_side == "switch" and not inserted_switch_pc1:
			inserted_switch_pc1 = true
			_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC1", true)
			active_cable_pair_index = 1
			play_sfx = true
		elif target_side == "pc" and not connected_pc1_side:
			connected_pc1_side = true
			_set_node_hierarchy_visible("pc_1/RJ45_TO_PC1", true)
			active_cable_pair_index = 1
			play_sfx = true
			
		# If both ends of PC1 cable are connected -> Complete connection & show full blue cable
		if inserted_switch_pc1 and connected_pc1_side:
			connected_cable_pc1 = true
			_show_full_blue_cable("RJ45_TO_PC1_Cable_Mesh")
			_remove_stub_wire("SERVER_SWITCH/RJ45_TO_PC1", "SwitchPC1_StubWire")
			_remove_stub_wire("pc_1/RJ45_TO_PC1", "PC1_StubWire")
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = false
			if _active_intermediate_cable_mesh: _active_intermediate_cable_mesh.visible = false
			is_holding_lan_cable = false
			active_cable_pair_index = 0
			print("[Server Room] Cable 1 fully connected between Server Switch and PC1!")
			if has_method("_check_coc3_1_task1_completion"):
				call("_check_coc3_1_task1_completion")
		else:
			# Point A plugged: Keep held RJ45 model visible in player hand for Point B
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = true
			
	elif pc_index == 2:
		if target_side == "switch" and not inserted_switch_pc2:
			inserted_switch_pc2 = true
			_set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC2", true)
			active_cable_pair_index = 2
			play_sfx = true
		elif target_side == "pc" and not connected_pc2_side:
			connected_pc2_side = true
			_set_node_hierarchy_visible("pc_2/RJ45_TO_PC2", true)
			active_cable_pair_index = 2
			play_sfx = true

		# If both ends of PC2 cable are connected -> Complete connection & show full blue cable
		if inserted_switch_pc2 and connected_pc2_side:
			connected_cable_pc2 = true
			_show_full_blue_cable("RJ45_TO_PC2_Cable_Mesh")
			_remove_stub_wire("SERVER_SWITCH/RJ45_TO_PC2", "SwitchPC2_StubWire")
			_remove_stub_wire("pc_2/RJ45_TO_PC2", "PC2_StubWire")
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = false
			if _active_intermediate_cable_mesh: _active_intermediate_cable_mesh.visible = false
			is_holding_lan_cable = false
			active_cable_pair_index = 0
			print("[Server Room] Cable 2 fully connected between Server Switch and PC2!")
		else:
			# Point A plugged: Keep held RJ45 model visible in player hand for Point B
			if _held_lan_cable_mesh: _held_lan_cable_mesh.visible = true
			
	if play_sfx:
		var plug_sfx = load("res://Sounds/pickupitem.mp3")
		if plug_sfx:
			var ap = AudioStreamPlayer.new()
			ap.stream = plug_sfx
			add_child(ap)
			ap.play()
			ap.finished.connect(ap.queue_free)
		return true
	return false

# Dynamic intermediate cable state variables
var _active_intermediate_cable_mesh: MeshInstance3D = null

func _update_active_intermediate_lan_cable() -> void:
	# Check if PC1 or PC2 has 1 port plugged and 1 port remaining while holding cable
	var active_plug_node: Node3D = null
	
	if (inserted_switch_pc1 != connected_pc1_side) and is_holding_lan_cable:
		if inserted_switch_pc1:
			active_plug_node = _find_node_recursive(self, "LANCABLE_INSERT_TO_PC1")
			if not active_plug_node:
				active_plug_node = get_node_or_null("SERVER_SWITCH/RJ45_TO_PC1")
		else:
			active_plug_node = _find_node_recursive(self, "PC1_LAN_CABLE_INSERT")
			if not active_plug_node:
				active_plug_node = get_node_or_null("pc_1/LAN_CABLE_INSERT")
	elif (inserted_switch_pc2 != connected_pc2_side) and is_holding_lan_cable:
		if inserted_switch_pc2:
			active_plug_node = _find_node_recursive(self, "LANCABLE_INSERT_TO_PC2")
			if not active_plug_node:
				active_plug_node = get_node_or_null("SERVER_SWITCH/RJ45_TO_PC2")
		else:
			active_plug_node = _find_node_recursive(self, "PC2_LAN_CABLE_INSERT")
			if not active_plug_node:
				active_plug_node = get_node_or_null("pc_2/LAN_CABLE_INSERT")
				
	if not active_plug_node or not _held_lan_cable_mesh or not _held_lan_cable_mesh.visible:
		if _active_intermediate_cable_mesh:
			_active_intermediate_cable_mesh.visible = false
		return
		
	var start_pos = active_plug_node.global_position
	var end_pos = _held_lan_cable_mesh.global_position
	
	# Build curve points from Point A (connected port) to Point B (player hand) with natural slack drop
	var mid_pos = (start_pos + end_pos) * 0.5 + Vector3(0, -0.3, 0)
	var points: Array[Vector3] = [start_pos, mid_pos, end_pos]
	
	if not _active_intermediate_cable_mesh:
		_active_intermediate_cable_mesh = MeshInstance3D.new()
		_active_intermediate_cable_mesh.name = "ActiveIntermediateLANCable"
		var blue_mat = StandardMaterial3D.new()
		blue_mat.albedo_color = Color(0.0, 0.4, 0.95, 1.0)
		blue_mat.roughness = 0.30
		blue_mat.metallic = 0.10
		blue_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		_active_intermediate_cable_mesh.material_override = blue_mat
		add_child(_active_intermediate_cable_mesh)
		
	_active_intermediate_cable_mesh.visible = true
	_build_dynamic_intermediate_cable_mesh(_active_intermediate_cable_mesh, points)

func _build_dynamic_intermediate_cable_mesh(mesh_inst: MeshInstance3D, pts: Array[Vector3]) -> void:
	if pts.size() < 2:
		return
	var inv_xform = mesh_inst.global_transform.affine_inverse()
	var local_pts: Array[Vector3] = []
	for p in pts:
		local_pts.append(inv_xform * p)
		
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	
	var mat = mesh_inst.material_override
	if mat: st.set_material(mat)
	
	var radius: float = 0.007
	var sides: int = 8
	var num_pts = local_pts.size()
	
	for i in range(num_pts):
		var center = local_pts[i]
		var tangent: Vector3
		if i == 0:
			tangent = (local_pts[1] - local_pts[0]).normalized()
		elif i == num_pts - 1:
			tangent = (local_pts[num_pts - 1] - local_pts[num_pts - 2]).normalized()
		else:
			tangent = (local_pts[i + 1] - local_pts[i - 1]).normalized()
			
		var arb = Vector3.UP if abs(tangent.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
		var norm = arb.cross(tangent).normalized()
		var binorm = tangent.cross(norm).normalized()
		
		for j in range(sides):
			var angle = (float(j) / float(sides)) * TAU
			var dir = norm * cos(angle) + binorm * sin(angle)
			st.set_normal(dir.normalized())
			st.add_vertex(center + dir * radius)
			
	for i in range(num_pts - 1):
		var r1 = i * sides
		var r2 = (i + 1) * sides
		for j in range(sides):
			var next_j = (j + 1) % sides
			st.add_index(r1 + j)
			st.add_index(r1 + next_j)
			st.add_index(r2 + next_j)
			st.add_index(r1 + j)
			st.add_index(r2 + next_j)
			st.add_index(r2 + j)
			
	mesh_inst.mesh = st.commit()

func _create_or_update_short_stub_wire(parent_path: String, stub_name: String, extends_forward: bool) -> void:
	var parent_node = get_node_or_null(parent_path)
	if not parent_node:
		parent_node = _find_node_recursive(self, parent_path.get_file())
	if not parent_node:
		return
		
	if parent_node.has_node(stub_name):
		var existing = parent_node.get_node(stub_name)
		existing.visible = true
		return
		
	var stub_mesh_inst = MeshInstance3D.new()
	stub_mesh_inst.name = stub_name
	
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.008
	cyl.bottom_radius = 0.008
	cyl.height = 0.15 # Short 15cm visible wire stub coming out of connector
	
	stub_mesh_inst.mesh = cyl
	if extends_forward:
		stub_mesh_inst.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90)), Vector3(0, 0, 0.075))
	else:
		stub_mesh_inst.transform = Transform3D(Basis(Vector3.RIGHT, deg_to_rad(90)), Vector3(0, 0, -0.075))
		
	var blue_mat = StandardMaterial3D.new()
	blue_mat.albedo_color = Color(0.0, 0.4, 0.95, 1.0)
	blue_mat.roughness = 0.30
	blue_mat.metallic = 0.10
	stub_mesh_inst.material_override = blue_mat
	
	parent_node.add_child(stub_mesh_inst)

func _remove_stub_wire(parent_path: String, stub_name: String) -> void:
	var parent_node = get_node_or_null(parent_path)
	if not parent_node:
		parent_node = _find_node_recursive(self, parent_path.get_file())
	if parent_node and parent_node.has_node(stub_name):
		parent_node.get_node(stub_name).visible = false

func _show_full_blue_cable(mesh_name: String) -> void:
	var set_node = get_node_or_null("Set") if get_node_or_null("Set") else self
	var server_cables = set_node.get_node_or_null("ServerCables")
	if server_cables:
		var cable = server_cables.get_node_or_null(mesh_name)
		if cable: cable.visible = true

func _toggle_server_switch() -> void:
	_arm_action(&"Push")
	server_switch_power_on = not server_switch_power_on
	var switch_parent = get_node_or_null("SERVER_SWITCH")
	if not switch_parent:
		switch_parent = _find_node_recursive(self, "SERVER_SWITCH")
	if not switch_parent:
		return
		
	var light_node = _find_node_recursive(switch_parent, "SERVER_LIGHT")
	if light_node:
		if not server_switch_power_on:
			# Powered OFF -> Solid Yellow light
			_set_pc_indicator_color(light_node, Color(1.0, 0.8, 0.0))
			light_node.visible = true
		else:
			# Powered ON -> Will blink green via _update_server_light_blinking
			_set_pc_indicator_color(light_node, Color(0.0, 1.0, 0.0))
			light_node.visible = true
	print("[Server Room] Server Switch power toggled: ", server_switch_power_on)
	if has_method("_check_coc3_1_task1_completion"):
		call("_check_coc3_1_task1_completion")

var _switch_light: Node = null
var _switch_light_time := 0
var _switch_light_color := Color(-1, -1, -1)


func _update_server_light_blinking(delta: float) -> void:
	# Phones: found once and kept while it exists, looked for again at most twice a second when missing,
	# and the light only gets a new material when its colour changes. PCs: as before, every frame.
	if not Global.is_mobile:
		_switch_light = null
		_switch_light_time = 0
		_switch_light_color = Color(-1, -1, -1)
	if _switch_light == null or not is_instance_valid(_switch_light):
		_switch_light = null
		var now := Time.get_ticks_msec()
		if Global.is_mobile and now - _switch_light_time < 500:
			return
		_switch_light_time = now
		var switch_parent = get_node_or_null("SERVER_SWITCH")
		if not switch_parent:
			switch_parent = _find_node_recursive(self, "SERVER_SWITCH")
		if not switch_parent:
			return
		_switch_light = _find_node_recursive(switch_parent, "SERVER_LIGHT")
	var light_node = _switch_light
	if not light_node:
		return
		
	if server_switch_power_on:
		_server_light_timer += delta
		if _server_light_timer >= 0.35: # Blink every 0.35s
			_server_light_timer = 0.0
			_server_light_state = not _server_light_state
			_set_pc_indicator_color(light_node, Color(0.0, 1.0, 0.0) if _server_light_state else Color(0.0, 0.2, 0.0))
			light_node.visible = true
			_switch_light_color = Color(-1, -1, -1)
	else:
		if not Global.is_mobile or _switch_light_color != Color(1.0, 0.8, 0.0):
			_set_pc_indicator_color(light_node, Color(1.0, 0.8, 0.0))
			_switch_light_color = Color(1.0, 0.8, 0.0)
		light_node.visible = true

func _toggle_ups(ups_name: String, ups_index: int) -> void:
	_arm_action(&"Push")
	var ups_parent = get_node_or_null(ups_name)
	if not ups_parent:
		return
		
	var is_on = _get_ups_power(ups_index)
	var yellow_node = _find_node_recursive(ups_parent, "LIGHT_YELLOW_UPS" + str(ups_index))
	var green_node = _find_node_recursive(ups_parent, "LIGHT_GREEN_UPS" + str(ups_index))
	var pc_name = "pc_" + str(ups_index)
	var pc_parent = get_node_or_null(pc_name)
	
	if not is_on:
		# Power ON UPS
		_set_ups_power(ups_index, true)
			
		if yellow_node:
			yellow_node.visible = false
		if green_node:
			green_node.visible = true
			
		# Enable indicator light for corresponding PC (red standby light)
		if pc_parent:
			var indicator = _find_node_recursive(pc_parent, "PC_" + str(ups_index) + "_LIGHT_INDECATOR")
			if indicator:
				_set_pc_indicator_color(indicator, Color(1.0, 0.1, 0.1))
				indicator.visible = true
				
		print("[Server Room] " + ups_name + " powered ON.")
	else:
		# Power OFF UPS (and shut down connected PC)
		_set_ups_power(ups_index, false)
		if _get_pc_power(ups_index):
			_shutdown_pc_visuals("pc_" + str(ups_index), ups_index)
				
		if green_node:
			green_node.visible = false
		if yellow_node:
			yellow_node.visible = true
			
		# Turn off PC indicator light completely when UPS is turned off
		if pc_parent:
			var indicator = _find_node_recursive(pc_parent, "PC_" + str(ups_index) + "_LIGHT_INDECATOR")
			if indicator:
				indicator.visible = false
				
		print("[Server Room] " + ups_name + " powered OFF.")

func _toggle_pc(pc_name: String, pc_index: int) -> void:
	_arm_action(&"Push")
	var is_ups_on = _get_ups_power(pc_index)
	if not is_ups_on:
		print("[Server Room] Cannot turn on " + pc_name + " — UPS" + str(pc_index) + " is OFF.")
		return
		
	var is_pc_on = _get_pc_power(pc_index)
	var pc_parent = get_node_or_null(pc_name)
	
	if not is_pc_on:
		# Power ON PC
		_set_pc_power(pc_index, true)
			
		if pc_parent:
			# Change indicator light from RED to GREEN
			var indicator = _find_node_recursive(pc_parent, "PC_" + str(pc_index) + "_LIGHT_INDECATOR")
			if indicator:
				_set_pc_indicator_color(indicator, Color(0.0, 1.0, 0.0))
				indicator.visible = true
				
			# Display BOOT SCREEN on PC_X_SCREEN
			var screen_node = _find_node_recursive(pc_parent, "PC_" + str(pc_index) + "_SCREEN")
			if screen_node:
				_apply_boot_screen_to_node(screen_node)
				
		print("[Server Room] " + pc_name + " powered ON. Boot screen displayed.")
	else:
		# Power OFF PC
		_shutdown_pc_visuals(pc_name, pc_index)
		print("[Server Room] " + pc_name + " powered OFF.")

func _shutdown_pc_visuals(pc_name: String, pc_index: int) -> void:
	_set_pc_power(pc_index, false)
	if pc_index == 1:
		pc1_has_booted = false
		_close_pc1_monitor_overlay()
	elif pc_index == 2:
		pc2_has_booted = false
		_close_pc2_monitor_overlay()
		
	var pc_parent = get_node_or_null(pc_name)
	if pc_parent:
		# Change indicator light back to RED (if UPS is still on)
		var is_ups_on = _get_ups_power(pc_index)
		var indicator = _find_node_recursive(pc_parent, "PC_" + str(pc_index) + "_LIGHT_INDECATOR")
		if indicator:
			if is_ups_on:
				_set_pc_indicator_color(indicator, Color(1.0, 0.1, 0.1))
				indicator.visible = true
			else:
				indicator.visible = false
				
		# Turn off PC_X_SCREEN display (black screen)
		var screen_node = _find_node_recursive(pc_parent, "PC_" + str(pc_index) + "_SCREEN")
		if screen_node:
			_turn_off_screen_display(screen_node)

func _start_pc1_screen_sequence() -> void:
	if pc1_monitor_overlay:
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null
		
	pc1_monitor_overlay = CanvasLayer.new()
	pc1_monitor_overlay.layer = 100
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
	pc_name_label.text = "CIRCUIT\\Administrator" if Global.pc1_domain_controller_promoted else "PC_1"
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
	enter_button.pressed.connect(_advance_pc1_screen_to_main)
	welcome_box.add_child(enter_button)
	
	var exit_btn = Button.new()
	exit_btn.text = "Exit Monitor [ESC]"
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_right = 1.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 20.0
	exit_btn.offset_right = -20.0
	exit_btn.offset_bottom = 50.0
	if Global.active_simulator_quest == 32 or Global.active_simulator_quest == 33 or Global.active_simulator_quest == 34:
		exit_btn.visible = false
	exit_btn.pressed.connect(_close_pc1_monitor_overlay)
	root.add_child(exit_btn)
	
	# Loading Spinner at bottom-center of BOOT SCREEN & Server_Loading_Screen
	var spinner_label = Label.new()
	spinner_label.name = "LoadingSpinner"
	spinner_label.anchor_left = 0.5
	spinner_label.anchor_top = 1.0
	spinner_label.anchor_right = 0.5
	spinner_label.anchor_bottom = 1.0
	spinner_label.offset_left = -100.0
	spinner_label.offset_top = -80.0
	spinner_label.offset_right = 100.0
	spinner_label.offset_bottom = -25.0
	spinner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spinner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	spinner_label.add_theme_font_size_override("font_size", 34)
	spinner_label.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	spinner_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	spinner_label.add_theme_constant_override("outline_size", 6)
	spinner_label.visible = false
	root.add_child(spinner_label)
	
	pc1_screen_stage = PC1ScreenStage.BOOT
	
	# If PC1 has already finished boot sequence once while powered on, return directly to MAIN SCREEN
	if pc1_has_booted:
		pc1_screen_stage = PC1ScreenStage.MAIN
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_pc1_3d(main_tex)
		_setup_pc1_desktop_ui(root)
		return
	
	# Step 1: Display BOOT SCREEN for 3 seconds with bottom-center loading spinner
	spinner_label.visible = true
	_animate_pc1_loading_spinner(spinner_label)
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	screen_tex_rect.texture = boot_tex
	_apply_screen_texture_to_pc1_3d(boot_tex)
	
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(pc1_monitor_overlay):
		return
		
	# Step 2: Display LOADING SCREEN (Server_Loading_Screen.png) for 2 seconds with bottom-center spinner
	pc1_screen_stage = PC1ScreenStage.LOADING
	var loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	screen_tex_rect.texture = loading_tex
	_apply_screen_texture_to_pc1_3d(loading_tex)
	
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(pc1_monitor_overlay):
		return
		
	# Step 3: Display WELCOME SCREEN with centered PC_1 text and clickable Enter button
	pc1_screen_stage = PC1ScreenStage.WELCOME
	spinner_label.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	screen_tex_rect.texture = welcome_tex
	_apply_screen_texture_to_pc1_3d(welcome_tex)
	welcome_box.visible = true

func _animate_pc1_loading_spinner(spinner_label: Label) -> void:
	var chars = ["|", "/", "-", "\\"]
	var idx = 0
	while is_instance_valid(spinner_label) and (pc1_screen_stage == PC1ScreenStage.BOOT or pc1_screen_stage == PC1ScreenStage.LOADING):
		spinner_label.text = chars[idx]
		idx = (idx + 1) % chars.size()
		await get_tree().create_timer(0.1).timeout
	if is_instance_valid(spinner_label):
		spinner_label.visible = false

func _advance_pc1_screen_to_main() -> void:
	if (pc1_screen_stage == PC1ScreenStage.WELCOME or Global.active_simulator_quest in [32, 33, 34]) and pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_screen_stage = PC1ScreenStage.MAIN
		pc1_has_booted = true
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
		if root:
			var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
			var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
			if screen_tex_rect:
				screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc1_3d(main_tex)
			var welcome_box = root.get_node_or_null("WelcomeBox")
			if welcome_box:
				welcome_box.visible = false
			_setup_pc1_desktop_ui(root)
			if has_method("_check_coc3_2_task5_hook"):
				call("_check_coc3_2_task5_hook")

func _apply_screen_texture_to_pc1_3d(tex: Texture2D) -> void:
	if not tex:
		return
	var pc_parent = get_node_or_null("pc_1")
	if pc_parent:
		var screen_node = _find_node_recursive(pc_parent, "PC_1_SCREEN")
		if screen_node:
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color(1, 1, 1, 1)
			mat.albedo_texture = tex
			mat.emission_enabled = true
			mat.emission = Color(1, 1, 1, 1)
			mat.emission_texture = tex
			_apply_material_to_screen_submeshes(pc_parent, mat)
			if screen_node is MeshInstance3D:
				screen_node.material_override = mat

func _close_pc1_monitor_overlay() -> void:
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		pc1_monitor_overlay.queue_free()
		pc1_monitor_overlay = null
		pc1_start_menu = null
		pc1_run_dialog = null
		pc1_ncpa_window = null
		pc1_cmd_window = null
		pc1_server_manager_window = null
		pc1_add_roles_wizard = null
		pc1_dc_promo_wizard = null
		pc1_flag_popup = null
		pc1_tools_menu_popup = null
		pc1_aduc_window = null
		pc1_new_user_wizard = null
		pc1_dhcp_window = null
		pc1_new_scope_wizard = null
		pc1_dhcp_auth_dialog = null
		pc1_ethernet_props_dialog = null
		pc1_ipv4_props_dialog = null
		pc1_screen_stage = PC1ScreenStage.OFF
		if not _is_mobile():
			Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)

func _setup_pc1_desktop_ui(root: Control) -> void:
	if has_method("_setup_task_checklist_ui"):
		call("_setup_task_checklist_ui", root)
		var existing_panel = root.get_node_or_null("ChecklistOverlayPanel")
		if existing_panel and is_instance_valid(existing_panel):
			root.move_child(existing_panel, root.get_child_count() - 1)

	# Clean Taskbar: Start Logo Button over bottom-left logo icon ONLY (no Network icon on white taskbar)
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

func _toggle_pc1_start_menu() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var active_overlay = pc1_monitor_overlay if (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) else pc2_monitor_overlay
	if not active_overlay or not is_instance_valid(active_overlay):
		return
	var root = active_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		root = active_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	if pc1_start_menu and is_instance_valid(pc1_start_menu):
		pc1_start_menu.visible = not pc1_start_menu.visible
		if pc1_start_menu.visible and root:
			root.move_child(pc1_start_menu, root.get_child_count() - 1)
		return

	pc1_start_menu = PanelContainer.new()
	pc1_start_menu.name = "StartMenu"
	pc1_start_menu.anchor_left = 0.0
	pc1_start_menu.anchor_bottom = 1.0
	pc1_start_menu.anchor_right = 0.0
	pc1_start_menu.anchor_top = 1.0
	pc1_start_menu.offset_left = 10.0
	pc1_start_menu.offset_top = -420.0
	pc1_start_menu.offset_right = 300.0
	pc1_start_menu.offset_bottom = -68.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.96)
	style.border_color = Color(0.25, 0.3, 0.4, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(8)
	style.content_margin_left = 12
	style.content_margin_top = 12
	style.content_margin_right = 12
	style.content_margin_bottom = 12
	pc1_start_menu.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	pc1_start_menu.add_child(vbox)
	
	var search_input = LineEdit.new()
	search_input.placeholder_text = "Type here to search..."
	search_input.custom_minimum_size = Vector2(0, 36)
	vbox.add_child(search_input)
	
	var header_lbl = Label.new()
	header_lbl.text = "Pinned Apps"
	header_lbl.add_theme_font_size_override("font_size", 12)
	header_lbl.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8))
	vbox.add_child(header_lbl)
	
	if Global.active_simulator_quest == 35 or Global.active_simulator_quest == 41:
		var cmd_btn = Button.new()
		cmd_btn.text = "💻 Command Prompt"
		cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cmd_btn.pressed.connect(func():
			pc1_start_menu.visible = false
			if has_method("_open_coc4_1_regedit_uac"):
				call("_open_coc4_1_regedit_uac", root)
			else:
				_open_pc1_cmd_window()
		)
		vbox.add_child(cmd_btn)

		var sysdm_btn = Button.new()
		sysdm_btn.text = "🖥 System Properties (sysdm.cpl)"
		sysdm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sysdm_btn.pressed.connect(func():
			pc1_start_menu.visible = false
			if has_method("_open_coc4_1_sysdm_window"):
				call("_open_coc4_1_sysdm_window", root)
			else:
				_open_pc2_sysdm_window()
		)
		vbox.add_child(sysdm_btn)
	else:
		var sm_btn = Button.new()
		sm_btn.text = "🖳 Server Manager"
		sm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		sm_btn.pressed.connect(func():
			pc1_start_menu.visible = false
			_open_pc1_server_manager_window()
		)
		vbox.add_child(sm_btn)
		
		var ncpa_btn = Button.new()
		ncpa_btn.text = "🌐 Network Connections (ncpa.cpl)"
		ncpa_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ncpa_btn.pressed.connect(func():
			pc1_start_menu.visible = false
			_open_pc1_ncpa_window()
		)
		vbox.add_child(ncpa_btn)
		
		var cmd_btn = Button.new()
		cmd_btn.text = "💻 Command Prompt"
		cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cmd_btn.pressed.connect(func():
			pc1_start_menu.visible = false
			_open_pc1_cmd_window()
		)
		vbox.add_child(cmd_btn)
	
	var sep = HSeparator.new()
	vbox.add_child(sep)
	
	var run_option_btn = Button.new()
	run_option_btn.text = "▶ Run...  [Win + R]"
	run_option_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	run_option_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	run_option_btn.pressed.connect(func():
		pc1_start_menu.visible = false
		_open_pc1_run_dialog()
	)
	vbox.add_child(run_option_btn)
	
	root.add_child(pc1_start_menu)
	root.move_child(pc1_start_menu, root.get_child_count() - 1)

func _open_pc1_run_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var active_overlay = pc1_monitor_overlay if (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) else pc2_monitor_overlay
	if not active_overlay or not is_instance_valid(active_overlay):
		return
	var root = active_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		root = active_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
		pc1_run_dialog.visible = true
		root.move_child(pc1_run_dialog, root.get_child_count() - 1)
		var run_input = pc1_run_dialog.find_child("RunInput", true, false) as LineEdit
		if run_input: run_input.grab_focus()
		return
		
	pc1_run_dialog = PanelContainer.new()
	pc1_run_dialog.name = "RunDialog"
	pc1_run_dialog.anchor_left = 0.0
	pc1_run_dialog.anchor_bottom = 1.0
	pc1_run_dialog.anchor_right = 0.0
	pc1_run_dialog.anchor_top = 1.0
	pc1_run_dialog.offset_left = 20.0
	pc1_run_dialog.offset_top = -250.0
	pc1_run_dialog.offset_right = 410.0
	pc1_run_dialog.offset_bottom = -75.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.94, 0.95, 0.97, 0.98)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 8
	style.shadow_color = Color(0, 0, 0, 0.3)
	pc1_run_dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	pc1_run_dialog.add_child(vbox)
	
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
	title_lbl.text = "Run"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_run_dialog.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_run_dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	
	var desc_lbl = Label.new()
	desc_lbl.text = "Type the name of a program, folder, document, or Internet resource, and Windows will open it for you."
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	desc_lbl.add_theme_font_size_override("font_size", 12)
	body_vbox.add_child(desc_lbl)
	
	var open_hbox = HBoxContainer.new()
	var open_lbl = Label.new()
	open_lbl.text = "Open:"
	open_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	open_hbox.add_child(open_lbl)
	
	var run_input = LineEdit.new()
	run_input.name = "RunInput"
	run_input.text = "ncpa.cpl"
	run_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	open_hbox.add_child(run_input)
	body_vbox.add_child(open_hbox)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func(): _handle_pc1_run_submit(run_input.text))
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): pc1_run_dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	run_input.text_submitted.connect(func(text): _handle_pc1_run_submit(text))
	root.add_child(pc1_run_dialog)
	run_input.grab_focus()

func _handle_pc1_run_submit(cmd: String) -> void:
	var clean_cmd = cmd.strip_edges().to_lower()
	if clean_cmd in ["ncpa.cpl", "ncpa", "network", "ncpa.cpl "]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		_open_pc1_ncpa_window()
	elif clean_cmd in ["cmd", "cmd.exe", "command", "prompt"]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		_open_pc1_cmd_window()
	elif clean_cmd in ["sysdm.cpl", "sysdm", "systempropertiescomputername", "sysdm.cpl "]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		if has_method("is_coc4_1") and get("is_coc4_1"):
			var overlay = get("_monitor_overlay")
			var root = overlay.get_node_or_null("PC2MonitorRoot") if (overlay and is_instance_valid(overlay)) else null
			if root: call("_open_coc4_1_sysdm_window", root)
			else: _open_pc2_sysdm_window()
		else:
			_open_pc2_sysdm_window()
	elif clean_cmd in ["regedit", "regedit.exe"]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		if has_method("is_coc4_1") and get("is_coc4_1"):
			var overlay = get("_monitor_overlay")
			var root = overlay.get_node_or_null("PC2MonitorRoot") if (overlay and is_instance_valid(overlay)) else null
			if root: call("_open_coc4_1_regedit_uac", root)
		else:
			_show_pc1_toast("Registry Editor (regedit) opened.")
	elif clean_cmd in ["sdclt", "sdclt.exe", "control", "control.exe", "control panel", "backup"]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		if has_method("is_coc4_2") and get("is_coc4_2"):
			var overlay = get("_monitor_overlay")
			var root = overlay.get_node_or_null("PC2MonitorRoot") if (overlay and is_instance_valid(overlay)) else null
			if root: call("_open_coc4_2_sdclt_window", root)
		else:
			_show_pc1_toast("Backup and Restore (sdclt) opened.")
	elif clean_cmd in ["cleanmgr", "cleanmgr.exe", "disk cleanup"]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		if has_method("is_coc4_3") and get("is_coc4_3"):
			var overlay = get("_monitor_overlay")
			var root = overlay.get_node_or_null("PC2MonitorRoot") if (overlay and is_instance_valid(overlay)) else null
			if root: call("_open_coc4_3_cleanmgr_drive_select", root)
		else:
			_show_pc1_toast("Disk Cleanup (cleanmgr) opened.")
	elif clean_cmd in ["dfrgui", "dfrgui.exe", "defrag", "optimize"]:
		if pc1_run_dialog and is_instance_valid(pc1_run_dialog):
			pc1_run_dialog.visible = false
		if has_method("is_coc4_3") and get("is_coc4_3"):
			var overlay = get("_monitor_overlay")
			var root = overlay.get_node_or_null("PC2MonitorRoot") if (overlay and is_instance_valid(overlay)) else null
			if root: call("_open_coc4_3_dfrgui_window", root)
		else:
			_show_pc1_toast("Defragment and Optimize Drives (dfrgui) opened.")
	else:
		_show_pc1_toast("Windows cannot find '" + cmd + "'. Make sure you typed the name correctly.")

func _is_pc1_network_connected() -> bool:
	var is_cable_plugged = (inserted_switch_pc1 and connected_pc1_side) or connected_cable_pc1
	return server_switch_power_on and is_cable_plugged

func _open_pc1_ncpa_window() -> void:
	if has_method("_check_coc3_1_task2_hook"):
		call("_check_coc3_1_task2_hook")
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_ncpa_window and is_instance_valid(pc1_ncpa_window):
		pc1_ncpa_window.visible = true
		root.move_child(pc1_ncpa_window, root.get_child_count() - 1)
		return
		
	pc1_ncpa_window = PanelContainer.new()
	pc1_ncpa_window.name = "NCPAWindow"
	pc1_ncpa_window.anchor_left = 0.5
	pc1_ncpa_window.anchor_top = 0.5
	pc1_ncpa_window.anchor_right = 0.5
	pc1_ncpa_window.anchor_bottom = 0.5
	pc1_ncpa_window.offset_left = -270.0
	pc1_ncpa_window.offset_top = -190.0
	pc1_ncpa_window.offset_right = 270.0
	pc1_ncpa_window.offset_bottom = 190.0
	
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
	pc1_ncpa_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	pc1_ncpa_window.add_child(vbox)
	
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
	title_lbl.text = "🌐 Network Connections (ncpa.cpl)"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_ncpa_window.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_ncpa_window)
	
	var addr_panel = PanelContainer.new()
	var addr_style = StyleBoxFlat.new()
	addr_style.bg_color = Color(0.9, 0.92, 0.95, 1.0)
	addr_style.content_margin_left = 8
	addr_style.content_margin_right = 8
	addr_style.content_margin_top = 4
	addr_style.content_margin_bottom = 4
	addr_panel.add_theme_stylebox_override("panel", addr_style)
	var addr_lbl = Label.new()
	addr_lbl.text = "Control Panel \\ Network Connections"
	addr_lbl.add_theme_color_override("font_color", Color(0.3, 0.35, 0.45))
	addr_lbl.add_theme_font_size_override("font_size", 12)
	addr_panel.add_child(addr_lbl)
	vbox.add_child(addr_panel)
	
	var content_margin = MarginContainer.new()
	content_margin.add_theme_constant_override("margin_left", 16)
	content_margin.add_theme_constant_override("margin_top", 16)
	content_margin.add_theme_constant_override("margin_right", 16)
	content_margin.add_theme_constant_override("margin_bottom", 16)
	content_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var adapter_card = PanelContainer.new()
	adapter_card.custom_minimum_size = Vector2(160, 120)
	adapter_card.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	
	var card_style = StyleBoxFlat.new()
	card_style.bg_color = Color(1.0, 1.0, 1.0, 0.95)
	card_style.border_color = Color(0.3, 0.6, 0.9, 0.8)
	card_style.border_width_left = 1
	card_style.border_width_top = 1
	card_style.border_width_right = 1
	card_style.border_width_bottom = 1
	card_style.set_corner_radius_all(6)
	card_style.content_margin_left = 10
	card_style.content_margin_right = 10
	card_style.content_margin_top = 10
	card_style.content_margin_bottom = 10
	adapter_card.add_theme_stylebox_override("panel", card_style)
	
	var card_vbox = VBoxContainer.new()
	card_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	
	var eth_icon_lbl = Label.new()
	eth_icon_lbl.text = "🖧"
	eth_icon_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eth_icon_lbl.add_theme_font_size_override("font_size", 32)
	card_vbox.add_child(eth_icon_lbl)
	
	var eth_name_lbl = Label.new()
	eth_name_lbl.text = "Ethernet"
	eth_name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eth_name_lbl.add_theme_font_size_override("font_size", 14)
	eth_name_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	card_vbox.add_child(eth_name_lbl)
	
	var is_net_ok = _is_pc1_network_connected()
	var eth_sub_lbl = Label.new()
	if is_net_ok:
		eth_sub_lbl.text = "Local Area Connection\n(Connected)"
		eth_sub_lbl.add_theme_color_override("font_color", Color(0.1, 0.65, 0.25))
	else:
		eth_sub_lbl.text = "Network cable unplugged"
		eth_sub_lbl.add_theme_color_override("font_color", Color(0.85, 0.2, 0.2))
	eth_sub_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	eth_sub_lbl.add_theme_font_size_override("font_size", 10)
	card_vbox.add_child(eth_sub_lbl)
	
	var prop_btn = Button.new()
	prop_btn.text = "Properties"
	prop_btn.custom_minimum_size = Vector2(100, 26)
	prop_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	prop_btn.pressed.connect(_open_pc1_ethernet_properties)
	card_vbox.add_child(prop_btn)
	
	adapter_card.add_child(card_vbox)
	
	adapter_card.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			if event.button_index == MOUSE_BUTTON_RIGHT:
				_show_pc1_ncpa_context_menu(root, adapter_card.global_position + event.position)
			elif event.button_index == MOUSE_BUTTON_LEFT and event.double_click:
				_open_pc1_ethernet_properties()
	)
	
	content_margin.add_child(adapter_card)
	vbox.add_child(content_margin)
	
	root.add_child(pc1_ncpa_window)

func _show_pc1_ncpa_context_menu(root: Control, pos: Vector2) -> void:
	var popup = PanelContainer.new()
	popup.name = "NCPAContextMenu"
	popup.global_position = pos
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.98, 0.98)
	style.border_color = Color(0.7, 0.7, 0.7)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(4)
	style.content_margin_left = 6
	style.content_margin_top = 6
	style.content_margin_right = 6
	style.content_margin_bottom = 6
	popup.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	var prop_btn = Button.new()
	prop_btn.text = "Properties"
	prop_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	prop_btn.pressed.connect(func():
		popup.queue_free()
		_open_pc1_ethernet_properties()
	)
	vbox.add_child(prop_btn)
	popup.add_child(vbox)
	root.add_child(popup)

func _open_pc1_ethernet_properties() -> void:
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_ethernet_props_dialog and is_instance_valid(pc1_ethernet_props_dialog):
		pc1_ethernet_props_dialog.visible = true
		root.move_child(pc1_ethernet_props_dialog, root.get_child_count() - 1)
		return
		
	pc1_ethernet_props_dialog = PanelContainer.new()
	pc1_ethernet_props_dialog.name = "EthernetPropsDialog"
	pc1_ethernet_props_dialog.anchor_left = 0.5
	pc1_ethernet_props_dialog.anchor_top = 0.5
	pc1_ethernet_props_dialog.anchor_right = 0.5
	pc1_ethernet_props_dialog.anchor_bottom = 0.5
	pc1_ethernet_props_dialog.offset_left = -210.0
	pc1_ethernet_props_dialog.offset_top = -230.0
	pc1_ethernet_props_dialog.offset_right = 210.0
	pc1_ethernet_props_dialog.offset_bottom = 230.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.96, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_ethernet_props_dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	pc1_ethernet_props_dialog.add_child(vbox)
	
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
	title_lbl.text = "Ethernet Properties"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_ethernet_props_dialog.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_ethernet_props_dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 8)
	
	var desc_lbl = Label.new()
	desc_lbl.text = "This connection uses the following items:"
	desc_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	desc_lbl.add_theme_font_size_override("font_size", 12)
	body_vbox.add_child(desc_lbl)
	
	var item_list = ItemList.new()
	item_list.custom_minimum_size = Vector2(0, 180)
	item_list.add_item("☑ Client for WayOS Networks")
	item_list.add_item("☑ File and Printer Sharing for WayOS Networks")
	item_list.add_item("☑ Internet Protocol Version 4 (TCP/IPv4)")
	item_list.add_item("☑ Link-Layer Topology Discovery Responder")
	item_list.add_item("☑ Internet Protocol Version 6 (TCP/IPv6)")
	item_list.select(2)
	body_vbox.add_child(item_list)
	
	var props_btn = Button.new()
	props_btn.text = "Properties"
	props_btn.custom_minimum_size = Vector2(100, 28)
	props_btn.size_flags_horizontal = Control.SIZE_SHRINK_END
	props_btn.pressed.connect(_open_pc1_ipv4_properties)
	body_vbox.add_child(props_btn)
	
	item_list.item_activated.connect(func(index: int):
		if index == 2:
			_open_pc1_ipv4_properties()
	)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		Global.pc1_ip = pc1_draft_ip
		Global.pc1_subnet = pc1_draft_subnet
		Global.pc1_dns = pc1_draft_dns
		Global.pc1_network_configured = true
		_show_pc1_toast("Settings Saved! Static IP: " + pc1_draft_ip + " | Subnet: " + pc1_draft_subnet)
		pc1_ethernet_props_dialog.visible = false
		if has_method("_check_coc3_1_task3_hook"):
			call("_check_coc3_1_task3_hook", Global.pc1_ip, Global.pc1_subnet, Global.pc1_gateway, Global.pc1_dns)
	)
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): pc1_ethernet_props_dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	root.add_child(pc1_ethernet_props_dialog)

func _open_pc1_ipv4_properties() -> void:
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_ipv4_props_dialog and is_instance_valid(pc1_ipv4_props_dialog):
		pc1_ipv4_props_dialog.visible = true
		root.move_child(pc1_ipv4_props_dialog, root.get_child_count() - 1)
		return
		
	pc1_ipv4_props_dialog = PanelContainer.new()
	pc1_ipv4_props_dialog.name = "IPv4PropsDialog"
	pc1_ipv4_props_dialog.anchor_left = 0.5
	pc1_ipv4_props_dialog.anchor_top = 0.5
	pc1_ipv4_props_dialog.anchor_right = 0.5
	pc1_ipv4_props_dialog.anchor_bottom = 0.5
	pc1_ipv4_props_dialog.offset_left = -225.0
	pc1_ipv4_props_dialog.offset_top = -250.0
	pc1_ipv4_props_dialog.offset_right = 225.0
	pc1_ipv4_props_dialog.offset_bottom = 250.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.96, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.4)
	pc1_ipv4_props_dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	pc1_ipv4_props_dialog.add_child(vbox)
	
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
	title_lbl.text = "Internet Protocol Version 4 (TCP/IPv4) Properties"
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
	close_btn.pressed.connect(func(): pc1_ipv4_props_dialog.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_ipv4_props_dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 8)
	
	var desc_lbl = Label.new()
	desc_lbl.text = "You can get IP settings assigned automatically. Otherwise, enter the appropriate IP settings."
	desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	desc_lbl.add_theme_font_size_override("font_size", 11)
	body_vbox.add_child(desc_lbl)
	
	var radio_manual_ip = CheckBox.new()
	radio_manual_ip.text = "Use the following IP address:"
	radio_manual_ip.button_pressed = true
	body_vbox.add_child(radio_manual_ip)
	
	var ip_grid = GridContainer.new()
	ip_grid.columns = 2
	ip_grid.add_theme_constant_override("h_separation", 10)
	ip_grid.add_theme_constant_override("v_separation", 6)
	
	var lbl_ip = Label.new()
	lbl_ip.text = "IP address:"
	lbl_ip.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	ip_grid.add_child(lbl_ip)
	var ip_edit = LineEdit.new()
	ip_edit.text = pc1_draft_ip
	ip_edit.placeholder_text = "192.168.2.2"
	ip_edit.custom_minimum_size = Vector2(220, 28)
	_style_input_field(ip_edit)
	ip_grid.add_child(ip_edit)
	
	var lbl_sub = Label.new()
	lbl_sub.text = "Subnet mask:"
	lbl_sub.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	ip_grid.add_child(lbl_sub)
	var subnet_edit = LineEdit.new()
	subnet_edit.text = pc1_draft_subnet
	subnet_edit.placeholder_text = "255.255.255.0"
	subnet_edit.custom_minimum_size = Vector2(220, 28)
	_style_input_field(subnet_edit)
	ip_grid.add_child(subnet_edit)
	
	# Automatically populate Subnet Mask (255.255.255.0) ONLY after player types 192.168.2.2 into IP Address field
	ip_edit.text_changed.connect(func(new_text: String):
		var clean_ip = new_text.strip_edges()
		if clean_ip == "192.168.2.2" and subnet_edit.text == "":
			subnet_edit.text = "255.255.255.0"
			pc1_draft_subnet = "255.255.255.0"
	)
	
	var lbl_gw = Label.new()
	lbl_gw.text = "Default gateway:"
	lbl_gw.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	ip_grid.add_child(lbl_gw)
	var gw_edit = LineEdit.new()
	gw_edit.text = Global.pc1_gateway
	gw_edit.placeholder_text = "192.168.2.1"
	gw_edit.custom_minimum_size = Vector2(220, 28)
	_style_input_field(gw_edit)
	ip_grid.add_child(gw_edit)
	
	var lbl_dns = Label.new()
	lbl_dns.text = "Preferred DNS server:"
	lbl_dns.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	ip_grid.add_child(lbl_dns)
	var dns_edit = LineEdit.new()
	dns_edit.text = pc1_draft_dns
	dns_edit.placeholder_text = "192.168.2.2"
	dns_edit.custom_minimum_size = Vector2(220, 28)
	_style_input_field(dns_edit)
	ip_grid.add_child(dns_edit)
	
	body_vbox.add_child(ip_grid)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		pc1_draft_ip = ip_edit.text.strip_edges()
		pc1_draft_subnet = subnet_edit.text.strip_edges()
		pc1_draft_dns = dns_edit.text.strip_edges()
		Global.pc1_gateway = gw_edit.text.strip_edges()
		pc1_ipv4_props_dialog.visible = false
		if has_method("_check_coc3_1_task3_hook"):
			call("_check_coc3_1_task3_hook", pc1_draft_ip, pc1_draft_subnet, Global.pc1_gateway, pc1_draft_dns)
	)
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): pc1_ipv4_props_dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	root.add_child(pc1_ipv4_props_dialog)

func _make_window_draggable(drag_handle: Control, target_window: Control) -> void:
	var drag_state = {"dragging": false, "offset": Vector2.ZERO}
	drag_handle.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			drag_state.dragging = event.pressed
			drag_state.offset = target_window.global_position - event.global_position
		elif event is InputEventMouseMotion and drag_state.dragging:
			target_window.global_position = event.global_position + drag_state.offset
	)

func _show_pc1_toast(msg: String) -> void:
	print("[WayOS Feedback] ", msg)
	if OS.has_feature("mobile") or Global.is_mobile:
		Input.vibrate_handheld(40)

# --- Server Manager & AD DS Domain Controller Workflows ---
func _open_pc1_server_manager_window() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	_setup_task_checklist_ui(root)
	if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
		pc1_server_manager_window.visible = true
		root.move_child(pc1_server_manager_window, root.get_child_count() - 1)
		_update_server_manager_header_icons()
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
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.95, 0.96, 0.98, 0.99)
	style.border_color = Color(0.15, 0.25, 0.4, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.4)
	pc1_server_manager_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_server_manager_window.add_child(vbox)
	
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.12, 0.16, 0.22, 1.0)
	tb_style.content_margin_left = 12
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)
	
	var tb_hbox = HBoxContainer.new()
	tb_hbox.add_theme_constant_override("separation", 12)
	
	var title_lbl = Label.new()
	title_lbl.text = "🖳 Server Manager - PC_1"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var tb_spacer = Control.new()
	tb_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(tb_spacer)
	
	var tools_btn = Button.new()
	tools_btn.name = "ToolsBtn"
	tools_btn.text = " Tools ▾ "
	tools_btn.flat = true
	tools_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	tools_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	tools_btn.add_theme_font_size_override("font_size", 13)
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
	var show_dhcp_flag = (Global.pc1_dhcp_installed and not Global.pc1_dhcp_authorized)
	flag_btn.visible = (show_ad_flag or show_dhcp_flag)
	tb_hbox.add_child(flag_btn)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_server_manager_window.visible = false)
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
	wp_style.bg_color = Color(0.2, 0.38, 0.65, 1.0)
	wp_style.content_margin_left = 14
	wp_style.content_margin_top = 12
	wp_style.content_margin_right = 14
	wp_style.content_margin_bottom = 12
	wp_style.set_corner_radius_all(4)
	welcome_panel.add_theme_stylebox_override("panel", wp_style)
	
	var wp_vbox = VBoxContainer.new()
	wp_vbox.add_theme_constant_override("separation", 6)
	
	var w_lbl = Label.new()
	w_lbl.text = "WELCOME TO SERVER MANAGER"
	w_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	w_lbl.add_theme_font_size_override("font_size", 16)
	wp_vbox.add_child(w_lbl)
	
	var link_add_roles = Button.new()
	link_add_roles.text = "  1. Add roles and features"
	link_add_roles.alignment = HORIZONTAL_ALIGNMENT_LEFT
	link_add_roles.flat = true
	link_add_roles.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	link_add_roles.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	link_add_roles.pressed.connect(func():
		_open_pc1_add_roles_wizard()
		if has_method("_check_coc3_2_task1_hook"):
			call("_check_coc3_2_task1_hook")
	)
	wp_vbox.add_child(link_add_roles)
	
	var link_local = Label.new()
	link_local.text = "  2. Configure this local server"
	link_local.add_theme_color_override("font_color", Color(0.8, 0.88, 0.95))
	link_local.add_theme_font_size_override("font_size", 12)
	wp_vbox.add_child(link_local)
	
	welcome_panel.add_child(wp_vbox)
	body_vbox.add_child(welcome_panel)
	
	var cards_grid = GridContainer.new()
	cards_grid.columns = 3
	cards_grid.add_theme_constant_override("h_separation", 12)
	cards_grid.add_theme_constant_override("v_separation", 12)
	cards_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var adds_status_str = "Configured (circuit.local)" if (Global.active_simulator_quest == 34 or Global.pc1_domain_controller_promoted) else ("Not Installed" if Global.active_simulator_quest == 32 and not Global.pc1_domain_controller_promoted else ("Installed (Pending Promotion)" if Global.pc1_ad_ds_installed else "Not Installed"))
	var card_adds = _create_server_manager_card("AD DS", "Active Directory Domain Services", adds_status_str)
	cards_grid.add_child(card_adds)
	
	if Global.active_simulator_quest == 34:
		var dhcp_status_str = "Active (Scope1: 192.168.2.0/24)" if Global.pc1_dhcp_scope_activated else "Installed (No Active Scopes)"
		var card_dhcp = _create_server_manager_card("DHCP", "DHCP Server", dhcp_status_str)
		cards_grid.add_child(card_dhcp)
	else:
		var card_local = _create_server_manager_card("Local Server", "PC_1 (WayOS)", "IP: 192.168.2.2")
		cards_grid.add_child(card_local)
		
	var card_all = _create_server_manager_card("All Servers", "Server Pool", "1 Server Online")
	cards_grid.add_child(card_all)
	
	body_vbox.add_child(cards_grid)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	root.add_child(pc1_server_manager_window)

func _update_server_manager_header_icons() -> void:
	if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
		var flag_btn = pc1_server_manager_window.find_child("WarningFlagBtn", true, false) as Button
		if flag_btn:
			var show_ad_flag = (Global.pc1_ad_ds_installed and not Global.pc1_domain_controller_promoted)
			var show_dhcp_flag = (Global.pc1_dhcp_installed and not Global.pc1_dhcp_authorized)
			flag_btn.visible = (show_ad_flag or show_dhcp_flag)

func _create_server_manager_card(title: String, subtitle: String, status: String) -> PanelContainer:
	var card = PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var style = StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.95)
	style.border_color = Color(0.75, 0.8, 0.88)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(4)
	style.content_margin_left = 10
	style.content_margin_top = 10
	style.content_margin_right = 10
	style.content_margin_bottom = 10
	card.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	var t_lbl = Label.new()
	t_lbl.text = title
	t_lbl.add_theme_font_size_override("font_size", 14)
	t_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(t_lbl)
	
	var sub_lbl = Label.new()
	sub_lbl.text = subtitle
	sub_lbl.add_theme_font_size_override("font_size", 11)
	sub_lbl.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5))
	vbox.add_child(sub_lbl)
	
	var st_lbl = Label.new()
	st_lbl.text = status
	st_lbl.add_theme_font_size_override("font_size", 11)
	st_lbl.add_theme_color_override("font_color", Color(0.15, 0.5, 0.25) if ("Configured" in status or "Online" in status or "Active (" in status) else (Color(0.85, 0.55, 0.1) if ("Pending" in status or "No Active" in status) else Color(0.5, 0.5, 0.5)))
	vbox.add_child(st_lbl)
	
	card.add_child(vbox)
	return card

func _toggle_pc1_flag_popup() -> void:
	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window):
		return
	if pc1_flag_popup and is_instance_valid(pc1_flag_popup):
		pc1_flag_popup.visible = not pc1_flag_popup.visible
		return
		
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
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
	pc1_flag_popup.offset_right = 320.0
	pc1_flag_popup.offset_bottom = -70.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	style.border_color = Color(0.85, 0.7, 0.2, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.3)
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
	h_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	vbox.add_child(h_lbl)
	
	if Global.pc1_ad_ds_installed and not Global.pc1_domain_controller_promoted:
		var promo_btn = Button.new()
		promo_btn.text = "Promote this server to a domain controller"
		promo_btn.flat = true
		promo_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		promo_btn.add_theme_color_override("font_color", Color(0.1, 0.4, 0.85))
		promo_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		promo_btn.pressed.connect(func():
			pc1_flag_popup.visible = false
			_open_pc1_dc_promotion_wizard()
		)
		vbox.add_child(promo_btn)
		
	if Global.pc1_dhcp_installed and not Global.pc1_dhcp_authorized:
		var dhcp_auth_btn = Button.new()
		dhcp_auth_btn.text = "Complete DHCP configuration"
		dhcp_auth_btn.flat = true
		dhcp_auth_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		dhcp_auth_btn.add_theme_color_override("font_color", Color(0.1, 0.4, 0.85))
		dhcp_auth_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		dhcp_auth_btn.pressed.connect(func():
			pc1_flag_popup.visible = false
			_open_pc1_dhcp_auth_dialog()
		)
		vbox.add_child(dhcp_auth_btn)
	
	pc1_flag_popup.add_child(vbox)
	root.add_child(pc1_flag_popup)

func _open_pc1_add_roles_wizard() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_add_roles_wizard and is_instance_valid(pc1_add_roles_wizard):
		pc1_add_roles_wizard.visible = true
		root.move_child(pc1_add_roles_wizard, root.get_child_count() - 1)
		return
		
	pc1_add_roles_wizard = PanelContainer.new()
	pc1_add_roles_wizard.name = "AddRolesWizard"
	pc1_add_roles_wizard.anchor_left = 0.5
	pc1_add_roles_wizard.anchor_top = 0.5
	pc1_add_roles_wizard.anchor_right = 0.5
	pc1_add_roles_wizard.anchor_bottom = 0.5
	pc1_add_roles_wizard.offset_left = -280.0
	pc1_add_roles_wizard.offset_top = -210.0
	pc1_add_roles_wizard.offset_right = 280.0
	pc1_add_roles_wizard.offset_bottom = 210.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_add_roles_wizard.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_add_roles_wizard.add_child(vbox)
	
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
	title_lbl.text = "Add Roles and Features Wizard"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_add_roles_wizard.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_add_roles_wizard)
	
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(150, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.9, 0.92, 0.95, 1.0)
	lp_style.content_margin_left = 10
	lp_style.content_margin_top = 12
	lp_style.content_margin_right = 10
	lp_style.content_margin_bottom = 12
	left_panel.add_theme_stylebox_override("panel", lp_style)
	
	var steps_vbox = VBoxContainer.new()
	steps_vbox.add_theme_constant_override("separation", 8)
	var steps = ["Before You Begin", "Installation Type", "Server Selection", "Server Roles", "Features", "AD DS", "Confirmation", "Results"]
	for s in steps:
		var sl = Label.new()
		sl.text = "• " + s
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.3, 0.35, 0.45))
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
	for child in container.get_children():
		child.queue_free()
		
	var page_idx = state["current_page"]
	var p_title = Label.new()
	p_title.add_theme_font_size_override("font_size", 14)
	p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	container.add_child(p_title)
	
	match page_idx:
		0:
			p_title.text = "Before You Begin"
			var lbl = Label.new()
			lbl.text = "This wizard helps you install roles, role services, or features. You determine which roles to install based on the computing needs of your organization."
			lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(lbl)
			
		1:
			p_title.text = "Select Installation Type"
			var r1 = CheckBox.new()
			r1.text = "Role-based or feature-based installation"
			r1.button_pressed = true
			r1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
			container.add_child(r1)
			
		2:
			p_title.text = "Select Destination Server"
			var r2 = CheckBox.new()
			r2.text = "Select a server from the server pool"
			r2.button_pressed = true
			r2.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r2.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r2.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			r2.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
			container.add_child(r2)
			var s_lbl = Label.new()
			s_lbl.text = "Server Pool:  PC_1  |  192.168.2.2  |  WayOS"
			s_lbl.add_theme_color_override("font_color", Color(0.2, 0.5, 0.8))
			s_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(s_lbl)
			
		3:
			p_title.text = "Select Server Roles"
			var chk_adds = CheckBox.new()
			chk_adds.text = "Active Directory Domain Services"
			chk_adds.button_pressed = state["adds_checked"]
			chk_adds.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			chk_adds.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			chk_adds.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			chk_adds.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
			chk_adds.toggled.connect(func(pressed: bool):
				if pressed and not state["adds_checked"]:
					_show_add_features_popup(func():
						state["adds_checked"] = true
						chk_adds.button_pressed = true
					)
				else:
					state["adds_checked"] = pressed
			)
			container.add_child(chk_adds)
			
			var chk_dhcp = CheckBox.new()
			chk_dhcp.text = "DHCP Server"
			chk_dhcp.button_pressed = state.get("dhcp_checked", false)
			chk_dhcp.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			chk_dhcp.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			chk_dhcp.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			chk_dhcp.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
			chk_dhcp.toggled.connect(func(pressed: bool):
				if pressed and not state.get("dhcp_checked", false):
					_show_add_features_popup(func():
						state["dhcp_checked"] = true
						chk_dhcp.button_pressed = true
					)
				else:
					state["dhcp_checked"] = pressed
			)
			container.add_child(chk_dhcp)
			var chk_dns = CheckBox.new()
			chk_dns.text = "DNS Server"
			chk_dns.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			chk_dns.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			chk_dns.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			chk_dns.add_theme_color_override("font_hover_pressed_color", Color(0.1, 0.1, 0.1))
			container.add_child(chk_dns)
			
		4:
			p_title.text = "Select Features"
			var f_lbl = Label.new()
			f_lbl.text = "Group Policy Management, Remote Server Administration Tools (selected automatically)."
			f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			f_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			f_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(f_lbl)
			
		5:
			p_title.text = "Active Directory Domain Services (AD DS)"
			var ds_lbl = Label.new()
			ds_lbl.text = "AD DS stores information about objects on the network and makes this information easy for administrators and users to find and use."
			ds_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			ds_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			ds_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(ds_lbl)
			
		6:
			p_title.text = "Confirm Installation Selections"
			var conf_lbl = Label.new()
			conf_lbl.text = "Roles to install:\n  • Active Directory Domain Services\n  • Remote Server Administration Tools"
			conf_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
			conf_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(conf_lbl)
			
		7:
			p_title.text = "Installation Progress"
			var p_bar = ProgressBar.new()
			p_bar.custom_minimum_size = Vector2(0, 24)
			p_bar.value = 0
			container.add_child(p_bar)
			
			var res_lbl = Label.new()
			res_lbl.text = "Installing features..."
			res_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			res_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(res_lbl)
			
			var t = get_tree().create_tween()
			t.tween_property(p_bar, "value", 100.0, 2.0)
			t.finished.connect(func():
				if state.get("adds_checked", false):
					Global.pc1_ad_ds_installed = true
				if state.get("dhcp_checked", false):
					Global.pc1_dhcp_installed = true
				var installed_roles = []
				if Global.pc1_ad_ds_installed: installed_roles.append("Active Directory Domain Services")
				if Global.pc1_dhcp_installed: installed_roles.append("DHCP Server")
				res_lbl.text = "Installation succeeded on PC_1. Feature installation: " + ", ".join(installed_roles) + "."
				res_lbl.add_theme_color_override("font_color", Color(0.1, 0.6, 0.2))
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
		back_btn.pressed.connect(func():
			state["current_page"] -= 1
			_render_add_roles_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)
		
	if page_idx < 6:
		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		next_btn.pressed.connect(func():
			state["current_page"] += 1
			_render_add_roles_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(next_btn)
	elif page_idx == 6:
		var inst_btn = Button.new()
		inst_btn.text = "Install"
		inst_btn.custom_minimum_size = Vector2(75, 28)
		inst_btn.pressed.connect(func():
			state["current_page"] = 7
			_render_add_roles_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(inst_btn)
	elif page_idx == 7:
		var close_btn = Button.new()
		close_btn.text = "Close"
		close_btn.custom_minimum_size = Vector2(75, 28)
		close_btn.pressed.connect(func():
			dialog.visible = false
			if has_method("_check_coc3_2_task2_hook"):
				call("_check_coc3_2_task2_hook")
		)
		btn_hbox.add_child(close_btn)
		
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.visible = false)
	if page_idx < 7: btn_hbox.add_child(cancel_btn)
	
	container.add_child(btn_hbox)

func _show_add_features_popup(on_confirm: Callable) -> void:
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	var popup = PanelContainer.new()
	popup.anchor_left = 0.5
	popup.anchor_top = 0.5
	popup.anchor_right = 0.5
	popup.anchor_bottom = 0.5
	popup.offset_left = -200.0
	popup.offset_top = -100.0
	popup.offset_right = 200.0
	popup.offset_bottom = 100.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.3, 0.5, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.content_margin_left = 12
	style.content_margin_top = 10
	style.content_margin_right = 12
	style.content_margin_bottom = 10
	popup.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	
	var t_lbl = Label.new()
	t_lbl.text = "Add features that are required for AD DS?"
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(t_lbl)
	
	var desc_lbl = Label.new()
	desc_lbl.text = "Features to add:\n  • Remote Server Administration Tools (RSAT)"
	desc_lbl.add_theme_font_size_override("font_size", 11)
	desc_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	vbox.add_child(desc_lbl)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	var add_btn = Button.new()
	add_btn.text = "Add Features"
	add_btn.custom_minimum_size = Vector2(100, 28)
	add_btn.pressed.connect(func():
		popup.queue_free()
		on_confirm.call()
	)
	btn_hbox.add_child(add_btn)
	vbox.add_child(btn_hbox)
	
	popup.add_child(vbox)
	root.add_child(popup)

func _open_pc1_dc_promotion_wizard() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_dc_promo_wizard and is_instance_valid(pc1_dc_promo_wizard):
		pc1_dc_promo_wizard.visible = true
		root.move_child(pc1_dc_promo_wizard, root.get_child_count() - 1)
		return
		
	pc1_dc_promo_wizard = PanelContainer.new()
	pc1_dc_promo_wizard.name = "DCPromoWizard"
	pc1_dc_promo_wizard.anchor_left = 0.5
	pc1_dc_promo_wizard.anchor_top = 0.5
	pc1_dc_promo_wizard.anchor_right = 0.5
	pc1_dc_promo_wizard.anchor_bottom = 0.5
	pc1_dc_promo_wizard.offset_left = -290.0
	pc1_dc_promo_wizard.offset_top = -220.0
	pc1_dc_promo_wizard.offset_right = 290.0
	pc1_dc_promo_wizard.offset_bottom = 220.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_dc_promo_wizard.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_dc_promo_wizard.add_child(vbox)
	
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
	title_lbl.text = "Active Directory Domain Services Configuration Wizard"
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
	close_btn.pressed.connect(func(): pc1_dc_promo_wizard.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_dc_promo_wizard)
	
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(160, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.9, 0.92, 0.95, 1.0)
	lp_style.content_margin_left = 10
	lp_style.content_margin_top = 12
	lp_style.content_margin_right = 10
	lp_style.content_margin_bottom = 12
	left_panel.add_theme_stylebox_override("panel", lp_style)
	
	var steps_vbox = VBoxContainer.new()
	steps_vbox.add_theme_constant_override("separation", 8)
	var steps = ["Deployment Configuration", "Domain Controller Options", "DNS Options", "Additional Options", "Paths", "Review Options", "Prerequisites Check"]
	for s in steps:
		var sl = Label.new()
		sl.text = "• " + s
		sl.add_theme_font_size_override("font_size", 11)
		sl.add_theme_color_override("font_color", Color(0.3, 0.35, 0.45))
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
	
	var promo_state = {"page": 0, "domain_name": "circuit.local", "password": "", "confirm_password": ""}
	_render_dc_promo_wizard_page(right_vbox, promo_state, pc1_dc_promo_wizard)
	root.add_child(pc1_dc_promo_wizard)

func _render_dc_promo_wizard_page(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	for child in container.get_children():
		child.queue_free()
		
	var page_idx = state["page"]
	var p_title = Label.new()
	p_title.add_theme_font_size_override("font_size", 14)
	p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	container.add_child(p_title)
	
	match page_idx:
		0:
			p_title.text = "Deployment Configuration"
			var r1 = CheckBox.new()
			r1.text = "Add a domain controller to an existing domain"
			r1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			container.add_child(r1)
			var r2 = CheckBox.new()
			r2.text = "Add a new domain to an existing forest"
			r2.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r2.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r2.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			container.add_child(r2)
			var r3 = CheckBox.new()
			r3.text = "Add a new forest"
			r3.button_pressed = true
			r3.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r3.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r3.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			container.add_child(r3)
			
			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 8)
			var d_lbl = Label.new()
			d_lbl.text = "Root domain name:"
			d_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(d_lbl)
			var d_edit = LineEdit.new()
			d_edit.text = state["domain_name"]
			d_edit.custom_minimum_size = Vector2(160, 28)
			d_edit.text_changed.connect(func(new_text): state["domain_name"] = new_text)
			grid.add_child(d_edit)
			container.add_child(grid)
			
		1:
			p_title.text = "Domain Controller Options"
			var info_lbl = Label.new()
			info_lbl.text = "Type the Directory Services Restore Mode (DSRM) password:"
			info_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
			container.add_child(info_lbl)
			
			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)
			
			var p1_lbl = Label.new()
			p1_lbl.text = "Password:"
			p1_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(p1_lbl)
			var p1_edit = LineEdit.new()
			p1_edit.secret = true
			p1_edit.text = state.get("password", "")
			p1_edit.placeholder_text = "DSRM Password"
			p1_edit.custom_minimum_size = Vector2(280, 32)
			p1_edit.text_changed.connect(func(t): state["password"] = t)
			grid.add_child(p1_edit)
			var eye1_btn = Button.new()
			eye1_btn.text = "👁️"
			eye1_btn.custom_minimum_size = Vector2(32, 32)
			eye1_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye1_btn.pressed.connect(func():
				p1_edit.secret = not p1_edit.secret
			)
			grid.add_child(eye1_btn)
			
			var p2_lbl = Label.new()
			p2_lbl.text = "Confirm password:"
			p2_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(p2_lbl)
			var p2_edit = LineEdit.new()
			p2_edit.secret = true
			p2_edit.text = state.get("confirm_password", "")
			p2_edit.placeholder_text = "Confirm DSRM Password"
			p2_edit.custom_minimum_size = Vector2(280, 32)
			p2_edit.text_changed.connect(func(t): state["confirm_password"] = t)
			grid.add_child(p2_edit)
			var eye2_btn = Button.new()
			eye2_btn.text = "👁️"
			eye2_btn.custom_minimum_size = Vector2(32, 32)
			eye2_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye2_btn.pressed.connect(func():
				p2_edit.secret = not p2_edit.secret
			)
			grid.add_child(eye2_btn)
			
			state["_p1_edit"] = p1_edit
			state["_p2_edit"] = p2_edit
			container.add_child(grid)
			
		2:
			p_title.text = "Additional Options & Paths"
			var info = Label.new()
			info.text = "Database location: C:\\Windows\\NTDS\nLog files location: C:\\Windows\\NTDS\nSYSVOL location: C:\\Windows\\SYSVOL"
			info.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			container.add_child(info)
			
		3:
			p_title.text = "Review Options"
			var rev = Label.new()
			rev.text = "Domain Name: " + state["domain_name"] + "\nForest Functional Level: Windows Server 2016\nGlobal Catalog: Yes\nDNS Server: Yes"
			rev.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
			container.add_child(rev)
			
		4:
			p_title.text = "Prerequisites Check"
			var chk_lbl = Label.new()
			chk_lbl.text = "✔ All prerequisite checks passed successfully. Click Install to begin installation."
			chk_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			chk_lbl.add_theme_color_override("font_color", Color(0.1, 0.65, 0.25))
			chk_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(chk_lbl)
			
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
		back_btn.pressed.connect(func():
			state["page"] -= 1
			_render_dc_promo_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)
		
	if page_idx < 4:
		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		_style_action_button(next_btn, true)
		
		# Validation for Page 1 (DSRM Password): Disable Next > until Password and Confirm Password are non-empty and match
		if page_idx == 1:
			var update_dsrm_next = func():
				var p1 = state.get("password", "").strip_edges()
				var p2 = state.get("confirm_password", "").strip_edges()
				var is_valid = (p1 != "" and p2 != "" and p1 == p2)
				next_btn.disabled = not is_valid
				_style_action_button(next_btn, is_valid)
				
			update_dsrm_next.call()
			
			var ed1 = state.get("_p1_edit") as LineEdit
			var ed2 = state.get("_p2_edit") as LineEdit
			if ed1 and is_instance_valid(ed1):
				ed1.text_changed.connect(func(t):
					state["password"] = t
					update_dsrm_next.call()
				)
			if ed2 and is_instance_valid(ed2):
				ed2.text_changed.connect(func(t):
					state["confirm_password"] = t
					update_dsrm_next.call()
				)
				
		next_btn.pressed.connect(func():
			if page_idx == 0:
				var dom = state.get("domain_name", "").strip_edges()
				if has_method("_check_coc3_2_task3_hook"):
					call("_check_coc3_2_task3_hook", dom)
			if page_idx == 1:
				var pw = state.get("password", "").strip_edges()
				var cpw = state.get("confirm_password", "").strip_edges()
				if pw == "" or pw != cpw:
					_show_pc1_toast("DSRM passwords must match and cannot be blank.")
					return
			next_btn.disabled = true
			next_btn.text = "Verifying..."
			await get_tree().create_timer(0.6).timeout
			state["page"] += 1
			_render_dc_promo_wizard_page(container, state, dialog)
		)
		btn_hbox.add_child(next_btn)
	elif page_idx == 4:
		var inst_btn = Button.new()
		inst_btn.text = "Install"
		inst_btn.custom_minimum_size = Vector2(75, 28)
		_style_action_button(inst_btn, true)
		inst_btn.pressed.connect(func():
			dialog.visible = false
			if has_method("_check_coc3_2_task4_hook"):
				call("_check_coc3_2_task4_hook")
			_trigger_pc1_dc_restart_sequence()
		)
		btn_hbox.add_child(inst_btn)
		
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	container.add_child(btn_hbox)

func _trigger_pc1_dc_restart_sequence() -> void:
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	var dialog = PanelContainer.new()
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -180.0
	dialog.offset_top = -80.0
	dialog.offset_right = 180.0
	dialog.offset_bottom = 80.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.3, 0.5, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.content_margin_left = 14
	style.content_margin_top = 12
	style.content_margin_right = 14
	style.content_margin_bottom = 12
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	
	var t_lbl = Label.new()
	t_lbl.text = "Windows Features / Domain Controller"
	t_lbl.add_theme_font_size_override("font_size", 13)
	t_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(t_lbl)
	
	var msg_lbl = Label.new()
	msg_lbl.text = "You are about to be signed out. The server was successfully promoted."
	msg_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg_lbl.add_theme_font_size_override("font_size", 11)
	msg_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	vbox.add_child(msg_lbl)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	var close_btn = Button.new()
	close_btn.text = "Close"
	close_btn.custom_minimum_size = Vector2(75, 28)
	close_btn.pressed.connect(func():
		dialog.queue_free()
		_show_pc1_restart_required_prompt()
	)
	btn_hbox.add_child(close_btn)
	vbox.add_child(btn_hbox)
	
	dialog.add_child(vbox)
	root.add_child(dialog)

func _show_pc1_restart_required_prompt() -> void:
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		_run_pc1_restart_cutscene()
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		_run_pc1_restart_cutscene()
		return
		
	var dialog = PanelContainer.new()
	dialog.name = "PC1RestartRequiredPrompt"
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -210.0
	dialog.offset_top = -80.0
	dialog.offset_right = 210.0
	dialog.offset_bottom = 80.0
	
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
	style.content_margin_left = 14
	style.content_margin_top = 14
	style.content_margin_right = 14
	style.content_margin_bottom = 14
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	
	var msg = Label.new()
	msg.text = "You must restart your computer to apply these changes."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 13)
	msg.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(msg)
	
	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var restart_btn = Button.new()
	restart_btn.text = "Restart Now"
	restart_btn.custom_minimum_size = Vector2(95, 28)
	restart_btn.pressed.connect(func():
		dialog.queue_free()
		if pc1_server_manager_window and is_instance_valid(pc1_server_manager_window):
			pc1_server_manager_window.queue_free()
			pc1_server_manager_window = null
		if pc1_dc_promo_wizard and is_instance_valid(pc1_dc_promo_wizard):
			pc1_dc_promo_wizard.queue_free()
			pc1_dc_promo_wizard = null
		if pc1_add_roles_wizard and is_instance_valid(pc1_add_roles_wizard):
			pc1_add_roles_wizard.queue_free()
			pc1_add_roles_wizard = null
		if pc1_aduc_window and is_instance_valid(pc1_aduc_window):
			pc1_aduc_window.queue_free()
			pc1_aduc_window = null
		if pc1_dhcp_window and is_instance_valid(pc1_dhcp_window):
			pc1_dhcp_window.queue_free()
			pc1_dhcp_window = null
		_run_pc1_restart_cutscene()
	)
	btn_hbox.add_child(restart_btn)
	
	var later_btn = Button.new()
	later_btn.text = "Restart Later"
	later_btn.custom_minimum_size = Vector2(95, 28)
	later_btn.pressed.connect(func(): dialog.queue_free())
	# COC 3.2: a real server restarts after the domain controller promotion; "Restart Later" left no way to
	# restart, and the player had to configure it again (Debug 2)
	later_btn.visible = Global.active_simulator_quest != 32
	btn_hbox.add_child(later_btn)
	
	vbox.add_child(btn_hbox)
	dialog.add_child(vbox)
	root.add_child(dialog)


func _run_pc1_restart_cutscene() -> void:
	Global.pc1_domain_controller_promoted = true
	Global.pc1_domain_name = "circuit.local"
	
	var restart_overlay = CanvasLayer.new()
	restart_overlay.layer = 200
	add_child(restart_overlay)
	
	var bg = ColorRect.new()
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.color = Color(0.05, 0.05, 0.08, 1.0)
	restart_overlay.add_child(bg)
	
	var vbox = VBoxContainer.new()
	vbox.anchor_left = 0.5
	vbox.anchor_top = 0.5
	vbox.anchor_right = 0.5
	vbox.anchor_bottom = 0.5
	vbox.offset_left = -220.0
	vbox.offset_top = -60.0
	vbox.offset_right = 220.0
	vbox.offset_bottom = 60.0
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	vbox.add_theme_constant_override("separation", 14)
	
	var spinner_lbl = Label.new()
	spinner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	spinner_lbl.add_theme_font_size_override("font_size", 38)
	spinner_lbl.add_theme_color_override("font_color", Color(0.3, 0.85, 1.0))
	vbox.add_child(spinner_lbl)
	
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
	sub_lbl.add_theme_color_override("font_color", Color(0.6, 0.75, 0.9))
	vbox.add_child(sub_lbl)
	
	bg.add_child(vbox)
	
	var chars = ["|", "/", "-", "\\"]
	var idx = 0
	var is_running = true
	
	var anim_task = func():
		while is_running and is_instance_valid(spinner_lbl):
			spinner_lbl.text = chars[idx]
			idx = (idx + 1) % chars.size()
			await get_tree().create_timer(0.1).timeout
			
	anim_task.call()
	
	await get_tree().create_timer(4.0).timeout
	is_running = false
	restart_overlay.queue_free()
	
	pc1_has_booted = false
	_start_pc1_screen_sequence()

func _toggle_pc1_tools_menu() -> void:
	if not pc1_server_manager_window or not is_instance_valid(pc1_server_manager_window):
		return
	if pc1_tools_menu_popup and is_instance_valid(pc1_tools_menu_popup):
		pc1_tools_menu_popup.visible = not pc1_tools_menu_popup.visible
		return
		
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	pc1_tools_menu_popup = PanelContainer.new()
	pc1_tools_menu_popup.name = "ToolsMenuPopup"
	pc1_tools_menu_popup.anchor_left = 0.5
	pc1_tools_menu_popup.anchor_top = 0.5
	pc1_tools_menu_popup.anchor_right = 0.5
	pc1_tools_menu_popup.anchor_bottom = 0.5
	pc1_tools_menu_popup.offset_left = 80.0
	pc1_tools_menu_popup.offset_top = -180.0
	pc1_tools_menu_popup.offset_right = 330.0
	pc1_tools_menu_popup.offset_bottom = -20.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.12, 0.14, 0.18, 0.98)
	style.border_color = Color(0.3, 0.45, 0.7, 0.5)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.content_margin_left = 8
	style.content_margin_top = 8
	style.content_margin_right = 8
	style.content_margin_bottom = 8
	pc1_tools_menu_popup.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	
	var aduc_btn = Button.new()
	aduc_btn.text = "👥 Active Directory Users and Computers"
	aduc_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	aduc_btn.flat = true
	aduc_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	aduc_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	aduc_btn.pressed.connect(func():
		pc1_tools_menu_popup.visible = false
		_open_pc1_aduc_window()
	)
	vbox.add_child(aduc_btn)
	
	var dhcp_btn = Button.new()
	dhcp_btn.text = "⚡ DHCP Manager"
	dhcp_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	dhcp_btn.flat = true
	dhcp_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	dhcp_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	dhcp_btn.pressed.connect(func():
		pc1_tools_menu_popup.visible = false
		_open_pc1_dhcp_window()
	)
	vbox.add_child(dhcp_btn)
	
	pc1_tools_menu_popup.add_child(vbox)
	root.add_child(pc1_tools_menu_popup)

# --- Active Directory Users and Computers (ADUC) ---
func _open_pc1_aduc_window() -> void:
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
		if has_method("_check_coc3_3_task1_hook"):
			call("_check_coc3_3_task1_hook")
		return
		
	pc1_aduc_window = PanelContainer.new()
	pc1_aduc_window.name = "ADUCWindow"
	pc1_aduc_window.anchor_left = 0.5
	pc1_aduc_window.anchor_top = 0.5
	pc1_aduc_window.anchor_right = 0.5
	pc1_aduc_window.anchor_bottom = 0.5
	pc1_aduc_window.offset_left = -330.0
	pc1_aduc_window.offset_top = -215.0
	pc1_aduc_window.offset_right = 330.0
	pc1_aduc_window.offset_bottom = 215.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_aduc_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_aduc_window.add_child(vbox)
	
	# Title bar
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
	title_lbl.text = "Active Directory Users and Computers"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_aduc_window.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_aduc_window)
	
	# Action Toolbar - Static Non-Clickable Visual Headers (Option B)
	var toolbar = PanelContainer.new()
	var tool_style = StyleBoxFlat.new()
	tool_style.bg_color = Color(0.9, 0.92, 0.95, 1.0)
	tool_style.content_margin_left = 8
	tool_style.content_margin_right = 8
	tool_style.content_margin_top = 4
	tool_style.content_margin_bottom = 4
	toolbar.add_theme_stylebox_override("panel", tool_style)
	
	var tool_hbox = HBoxContainer.new()
	tool_hbox.add_theme_constant_override("separation", 12)
	
	var static_headers = ["File", "Action", "View", "Help"]
	for h in static_headers:
		var h_lbl = Label.new()
		h_lbl.text = h
		h_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.35))
		h_lbl.add_theme_font_size_override("font_size", 12)
		tool_hbox.add_child(h_lbl)
		
	toolbar.add_child(tool_hbox)
	vbox.add_child(toolbar)
	
	# Body Split (Left Tree + Right Accounts List)
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	# Left Tree Panel
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(180, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.93, 0.94, 0.96, 1.0)
	lp_style.content_margin_left = 8
	lp_style.content_margin_top = 10
	lp_style.content_margin_right = 8
	lp_style.content_margin_bottom = 10
	left_panel.add_theme_stylebox_override("panel", lp_style)
	
	var tree_vbox = VBoxContainer.new()
	tree_vbox.add_theme_constant_override("separation", 6)
	
	var dom_hbox = HBoxContainer.new()
	var toggle_btn = Button.new()
	toggle_btn.text = "▼"
	toggle_btn.flat = true
	toggle_btn.custom_minimum_size = Vector2(20, 20)
	toggle_btn.add_theme_font_size_override("font_size", 10)
	dom_hbox.add_child(toggle_btn)
	
	var dom_lbl = Label.new()
	dom_lbl.text = "circuit.local"
	dom_lbl.add_theme_font_size_override("font_size", 12)
	dom_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	dom_hbox.add_child(dom_lbl)
	tree_vbox.add_child(dom_hbox)
	
	var folders = ["Builtin", "Computers", "Domain Controllers", "ForeignSecurityPrincipals", "Managed Service Accounts", "Users"]
	for f_name in folders:
		var f_hbox = HBoxContainer.new()
		f_hbox.add_theme_constant_override("separation", 4)
		
		# 18px Left Margin Indentation for Tree Subfolders
		var indent_space = Control.new()
		indent_space.custom_minimum_size = Vector2(18, 0)
		f_hbox.add_child(indent_space)
		
		var fl_btn = Button.new()
		fl_btn.text = "📁 " + f_name
		fl_btn.flat = true
		fl_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		fl_btn.add_theme_font_size_override("font_size", 11)
		fl_btn.add_theme_color_override("font_color", Color(0.1, 0.4, 0.8) if f_name == "Users" else Color(0.35, 0.4, 0.5))
		
		var open_context_menu = func():
			_open_aduc_folder_context_menu(f_name, fl_btn)
			if f_name == "Users" and has_method("_check_coc3_3_task2_hook"):
				call("_check_coc3_3_task2_hook")
			
		fl_btn.pressed.connect(open_context_menu)
		_setup_touch_long_press(fl_btn, open_context_menu)
		f_hbox.add_child(fl_btn)
		
		if f_name == "Users":
			var dots_btn = Button.new()
			dots_btn.text = "⋮"
			dots_btn.flat = true
			dots_btn.custom_minimum_size = Vector2(22, 22)
			dots_btn.pressed.connect(open_context_menu)
			f_hbox.add_child(dots_btn)
			
		tree_vbox.add_child(f_hbox)
		
	left_panel.add_child(tree_vbox)
	body_hbox.add_child(left_panel)
	
	# Right Accounts List Panel
	var right_margin = MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 8)
	right_margin.add_theme_constant_override("margin_right", 8)
	right_margin.add_theme_constant_override("margin_top", 8)
	right_margin.add_theme_constant_override("margin_bottom", 8)
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var user_vbox = VBoxContainer.new()
	user_vbox.name = "ADUCUserListVBox"
	user_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	user_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(user_vbox)
	right_margin.add_child(scroll)
	body_hbox.add_child(right_margin)
	vbox.add_child(body_hbox)
	
	root.add_child(pc1_aduc_window)
	_refresh_aduc_user_list()
	if has_method("_check_coc3_3_task1_hook"):
		call("_check_coc3_3_task1_hook")

func _refresh_aduc_user_list() -> void:
	if not pc1_aduc_window or not is_instance_valid(pc1_aduc_window):
		return
	var user_vbox = pc1_aduc_window.find_child("ADUCUserListVBox", true, false) as VBoxContainer
	if not user_vbox:
		return
		
	for child in user_vbox.get_children():
		child.queue_free()
		
	# Header
	var hdr = Label.new()
	hdr.text = "Name                                 Type                      Description"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5))
	user_vbox.add_child(hdr)
	
	# Default Accounts
	var defaults = [
		{"text": "👤 Administrator", "type": "User", "desc": "Built-in account for administering the domain"},
		{"text": "👤 Guest", "type": "User", "desc": "Built-in account for guest access"},
		{"text": "👤 krbtgt", "type": "User", "desc": "Key Distribution Center Service Account"},
		{"text": "👥 Domain Admins", "type": "Security Group", "desc": "Designated administrators of the domain"},
		{"text": "👥 Domain Users", "type": "Security Group", "desc": "All domain users"}
	]
	for d in defaults:
		var lbl = Label.new()
		lbl.text = d["text"] + "    |    " + d["type"] + "    |    " + d["desc"]
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
		user_vbox.add_child(lbl)
		
	# Newly Created Users from Global.pc1_ad_users
	for u in Global.pc1_ad_users:
		var u_name = u.get("name", "Student")
		var u_logon = u.get("logon", "student1")
		var lbl = Label.new()
		lbl.text = "👤 " + u_name + " (" + u_logon + ")    |    User    |    Active Directory User Account"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
		user_vbox.add_child(lbl)

# --- New User Creation Wizard (student1) ---
func _open_pc1_new_user_wizard() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_new_user_wizard and is_instance_valid(pc1_new_user_wizard):
		pc1_new_user_wizard.visible = true
		root.move_child(pc1_new_user_wizard, root.get_child_count() - 1)
		return
		
	pc1_new_user_wizard = PanelContainer.new()
	pc1_new_user_wizard.name = "NewUserWizard"
	pc1_new_user_wizard.anchor_left = 0.5
	pc1_new_user_wizard.anchor_top = 0.5
	pc1_new_user_wizard.anchor_right = 0.5
	pc1_new_user_wizard.anchor_bottom = 0.5
	pc1_new_user_wizard.offset_left = -230.0
	pc1_new_user_wizard.offset_top = -180.0
	pc1_new_user_wizard.offset_right = 230.0
	pc1_new_user_wizard.offset_bottom = 180.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_new_user_wizard.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_new_user_wizard.add_child(vbox)
	
	# Title bar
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
	title_lbl.text = "New Object - User"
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
	close_btn.pressed.connect(func(): pc1_new_user_wizard.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_new_user_wizard)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	var state = {
		"step": 0,
		"first_name": "Student",
		"logon_name": "student1",
		"password": "",
		"confirm_password": "",
		"must_change": false,
		"never_expires": true
	}
	_render_new_user_wizard_step(body_vbox, state, pc1_new_user_wizard)
	root.add_child(pc1_new_user_wizard)

func _render_new_user_wizard_step(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	for child in container.get_children():
		child.queue_free()
		
	var step = state["step"]
	match step:
		0: # Form 1: User Details
			var h_lbl = Label.new()
			h_lbl.text = "Create in: circuit.local/Users"
			h_lbl.add_theme_font_size_override("font_size", 12)
			h_lbl.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
			container.add_child(h_lbl)
			
			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 6)
			
			var fn_lbl = Label.new()
			fn_lbl.text = "First name:"
			fn_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(fn_lbl)
			var fn_edit = LineEdit.new()
			fn_edit.text = state["first_name"]
			fn_edit.custom_minimum_size = Vector2(160, 26)
			fn_edit.text_changed.connect(func(t): state["first_name"] = t)
			grid.add_child(fn_edit)
			
			var un_lbl = Label.new()
			un_lbl.text = "User logon name:"
			un_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(un_lbl)
			
			var un_hbox = HBoxContainer.new()
			var un_edit = LineEdit.new()
			un_edit.text = state["logon_name"]
			un_edit.custom_minimum_size = Vector2(120, 26)
			un_edit.text_changed.connect(func(t): state["logon_name"] = t)
			un_hbox.add_child(un_edit)
			var dom_suf = Label.new()
			dom_suf.text = "@circuit.local"
			dom_suf.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			un_hbox.add_child(dom_suf)
			grid.add_child(un_hbox)
			
			container.add_child(grid)
			
		1: # Form 2: Password & Options
			var h_lbl = Label.new()
			h_lbl.text = "Password and Security Settings:"
			h_lbl.add_theme_font_size_override("font_size", 12)
			h_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
			container.add_child(h_lbl)
			
			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)
			
			var p1_lbl = Label.new()
			p1_lbl.text = "Password:"
			p1_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(p1_lbl)
			var p1_edit = LineEdit.new()
			p1_edit.secret = true
			p1_edit.text = state.get("password", "")
			p1_edit.placeholder_text = "Password"
			p1_edit.custom_minimum_size = Vector2(160, 26)
			p1_edit.text_changed.connect(func(t): state["password"] = t)
			grid.add_child(p1_edit)
			var eye1_btn = Button.new()
			eye1_btn.text = "👁️"
			eye1_btn.custom_minimum_size = Vector2(28, 26)
			eye1_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye1_btn.pressed.connect(func(): p1_edit.secret = not p1_edit.secret)
			grid.add_child(eye1_btn)
			
			var p2_lbl = Label.new()
			p2_lbl.text = "Confirm password:"
			p2_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(p2_lbl)
			var p2_edit = LineEdit.new()
			p2_edit.secret = true
			p2_edit.text = state.get("confirm_password", "")
			p2_edit.placeholder_text = "Confirm password"
			p2_edit.custom_minimum_size = Vector2(160, 26)
			p2_edit.text_changed.connect(func(t): state["confirm_password"] = t)
			grid.add_child(p2_edit)
			var eye2_btn = Button.new()
			eye2_btn.text = "👁️"
			eye2_btn.custom_minimum_size = Vector2(28, 26)
			eye2_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			eye2_btn.pressed.connect(func(): p2_edit.secret = not p2_edit.secret)
			grid.add_child(eye2_btn)
			container.add_child(grid)
			
			state["_p1_edit"] = p1_edit
			state["_p2_edit"] = p2_edit
			
			var chk_must = CheckBox.new()
			chk_must.text = "User must change password at next logon"
			chk_must.button_pressed = state["must_change"]
			chk_must.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			chk_must.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			chk_must.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			chk_must.toggled.connect(func(p): state["must_change"] = p)
			container.add_child(chk_must)
			state["_chk_must"] = chk_must
			
			var chk_never = CheckBox.new()
			chk_never.text = "Password never expires"
			chk_never.button_pressed = state["never_expires"]
			chk_never.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			chk_never.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			chk_never.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			chk_never.toggled.connect(func(p): state["never_expires"] = p)
			container.add_child(chk_never)
			state["_chk_never"] = chk_never
			
		2: # Summary & Finalize
			var s_title = Label.new()
			s_title.text = "When you click Finish, the following object will be created:"
			s_title.add_theme_font_size_override("font_size", 12)
			s_title.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
			container.add_child(s_title)
			
			var sum_lbl = Label.new()
			sum_lbl.text = "Full name: " + state["first_name"] + "\nUser logon name: " + state["logon_name"] + "@circuit.local\nPassword never expires: " + ("Yes" if state["never_expires"] else "No")
			sum_lbl.add_theme_color_override("font_color", Color(0.1, 0.4, 0.2))
			sum_lbl.add_theme_font_size_override("font_size", 12)
			container.add_child(sum_lbl)
			
	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	if step > 0:
		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(75, 28)
		back_btn.pressed.connect(func():
			state["step"] -= 1
			_render_new_user_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)
		
	if step < 2:
		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		_style_action_button(next_btn, true)
		
		next_btn.pressed.connect(func():
			if step == 0:
				var fn = state.get("first_name", "").strip_edges()
				var un = state.get("logon_name", "").strip_edges()
				if has_method("_check_coc3_3_task3_hook"):
					call("_check_coc3_3_task3_hook", fn, un)
			elif step == 1:
				var pw1 = state.get("password", "")
				var pw2 = state.get("confirm_password", "")
				var must_c = state.get("must_change", false)
				var nev_exp = state.get("never_expires", false)
				if Global.active_simulator_quest == 33:
					if pw1 != "Password123" or pw2 != "Password123" or must_c or not nev_exp:
						_show_pc1_toast("Password must be 'Password123', both fields must match, and Password never expires must be checked.")
						return
				if has_method("_check_coc3_3_task4_hook"):
					call("_check_coc3_3_task4_hook", pw1, pw2, must_c, nev_exp)
			state["step"] += 1
			_render_new_user_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(next_btn)
	else:
		var finish_btn = Button.new()
		finish_btn.text = "Finish"
		finish_btn.custom_minimum_size = Vector2(75, 28)
		finish_btn.pressed.connect(func():
			dialog.visible = false
			Global.pc1_ad_users.append({
				"name": state["first_name"],
				"logon": state["logon_name"],
				"password": state.get("password", "Password123"),
				"email": state["logon_name"] + "@circuit.local"
			})
			_refresh_aduc_user_list()
			_show_pc1_toast("User " + state["logon_name"] + "@circuit.local created successfully.")
			if has_method("_check_coc3_3_task5_hook"):
				call("_check_coc3_3_task5_hook")
		)
		btn_hbox.add_child(finish_btn)
		
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	container.add_child(btn_hbox)

# --- DHCP Post-Install Authorization Dialog ---
func _open_pc1_dhcp_auth_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_dhcp_auth_dialog and is_instance_valid(pc1_dhcp_auth_dialog):
		pc1_dhcp_auth_dialog.visible = true
		root.move_child(pc1_dhcp_auth_dialog, root.get_child_count() - 1)
		return
		
	pc1_dhcp_auth_dialog = PanelContainer.new()
	pc1_dhcp_auth_dialog.name = "DHCPAuthDialog"
	pc1_dhcp_auth_dialog.anchor_left = 0.5
	pc1_dhcp_auth_dialog.anchor_top = 0.5
	pc1_dhcp_auth_dialog.anchor_right = 0.5
	pc1_dhcp_auth_dialog.anchor_bottom = 0.5
	pc1_dhcp_auth_dialog.offset_left = -220.0
	pc1_dhcp_auth_dialog.offset_top = -140.0
	pc1_dhcp_auth_dialog.offset_right = 220.0
	pc1_dhcp_auth_dialog.offset_bottom = 140.0
	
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
	pc1_dhcp_auth_dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_dhcp_auth_dialog.add_child(vbox)
	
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
	title_lbl.text = "DHCP Post-Install Configuration Wizard"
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
	close_btn.pressed.connect(func(): pc1_dhcp_auth_dialog.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_dhcp_auth_dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	
	var h_lbl = Label.new()
	h_lbl.text = "Authorization Summary"
	h_lbl.add_theme_font_size_override("font_size", 13)
	h_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(h_lbl)
	
	var info_lbl = Label.new()
	info_lbl.text = "• Commit DHCP Administrators security group\n• Authorize DHCP Server pc1.circuit.local [192.168.2.2] in Active Directory"
	info_lbl.add_theme_font_size_override("font_size", 11)
	info_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	body_vbox.add_child(info_lbl)
	
	var st_lbl = Label.new()
	st_lbl.name = "StatusLbl"
	st_lbl.text = "Click Commit to authorize the DHCP server."
	st_lbl.add_theme_font_size_override("font_size", 11)
	st_lbl.add_theme_color_override("font_color", Color(0.2, 0.5, 0.8))
	body_vbox.add_child(st_lbl)
	
	var b_spacer = Control.new()
	b_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(b_spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var commit_btn = Button.new()
	commit_btn.text = "Commit"
	commit_btn.custom_minimum_size = Vector2(75, 28)
	commit_btn.pressed.connect(func():
		Global.pc1_dhcp_authorized = true
		st_lbl.text = "Done. Authorization completed successfully."
		st_lbl.add_theme_color_override("font_color", Color(0.1, 0.65, 0.25))
		commit_btn.visible = false
		_update_server_manager_header_icons()
	)
	btn_hbox.add_child(commit_btn)
	
	var c_btn = Button.new()
	c_btn.text = "Close"
	c_btn.custom_minimum_size = Vector2(75, 28)
	c_btn.pressed.connect(func(): pc1_dhcp_auth_dialog.visible = false)
	btn_hbox.add_child(c_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	root.add_child(pc1_dhcp_auth_dialog)

# --- DHCP Manager Window ---
func _open_pc1_dhcp_window() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_dhcp_window and is_instance_valid(pc1_dhcp_window):
		pc1_dhcp_window.visible = true
		root.move_child(pc1_dhcp_window, root.get_child_count() - 1)
		_refresh_dhcp_scope_list()
		if has_method("_check_coc3_4_task1_hook"):
			call("_check_coc3_4_task1_hook")
		return
		
	pc1_dhcp_window = PanelContainer.new()
	pc1_dhcp_window.name = "DHCPWindow"
	pc1_dhcp_window.anchor_left = 0.5
	pc1_dhcp_window.anchor_top = 0.5
	pc1_dhcp_window.anchor_right = 0.5
	pc1_dhcp_window.anchor_bottom = 0.5
	pc1_dhcp_window.offset_left = -330.0
	pc1_dhcp_window.offset_top = -215.0
	pc1_dhcp_window.offset_right = 330.0
	pc1_dhcp_window.offset_bottom = 215.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_dhcp_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_dhcp_window.add_child(vbox)
	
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
	title_lbl.text = "DHCP Manager - PC_1"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 14)
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc1_dhcp_window.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_dhcp_window)
	
	var toolbar = PanelContainer.new()
	var tool_style = StyleBoxFlat.new()
	tool_style.bg_color = Color(0.9, 0.92, 0.95, 1.0)
	tool_style.content_margin_left = 8
	tool_style.content_margin_right = 8
	tool_style.content_margin_top = 4
	tool_style.content_margin_bottom = 4
	toolbar.add_theme_stylebox_override("panel", tool_style)
	
	var tool_hbox = HBoxContainer.new()
	tool_hbox.add_theme_constant_override("separation", 8)
	
	var new_scope_btn = Button.new()
	new_scope_btn.text = "⚡ New Scope..."
	new_scope_btn.custom_minimum_size = Vector2(100, 26)
	new_scope_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	new_scope_btn.pressed.connect(_open_pc1_new_scope_wizard)
	tool_hbox.add_child(new_scope_btn)
	
	toolbar.add_child(tool_hbox)
	vbox.add_child(toolbar)
	
	var body_hbox = HBoxContainer.new()
	body_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var left_panel = PanelContainer.new()
	left_panel.custom_minimum_size = Vector2(220, 0)
	var lp_style = StyleBoxFlat.new()
	lp_style.bg_color = Color(0.93, 0.94, 0.96, 1.0)
	lp_style.content_margin_left = 8
	lp_style.content_margin_top = 10
	lp_style.content_margin_right = 8
	lp_style.content_margin_bottom = 10
	left_panel.add_theme_stylebox_override("panel", lp_style)
	
	var tree_vbox = VBoxContainer.new()
	tree_vbox.name = "DHCPTreeVBox"
	tree_vbox.add_theme_constant_override("separation", 6)
	left_panel.add_child(tree_vbox)
	body_hbox.add_child(left_panel)
	
	var right_margin = MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 8)
	right_margin.add_theme_constant_override("margin_right", 8)
	right_margin.add_theme_constant_override("margin_top", 8)
	right_margin.add_theme_constant_override("margin_bottom", 8)
	right_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var scope_vbox = VBoxContainer.new()
	scope_vbox.name = "DHCPScopeViewVBox"
	scope_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scope_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(scope_vbox)
	right_margin.add_child(scroll)
	body_hbox.add_child(right_margin)
	vbox.add_child(body_hbox)
	
	root.add_child(pc1_dhcp_window)
	_refresh_dhcp_scope_list()
	if has_method("_check_coc3_4_task1_hook"):
		call("_check_coc3_4_task1_hook")

func _refresh_dhcp_scope_list() -> void:
	if not pc1_dhcp_window or not is_instance_valid(pc1_dhcp_window):
		return
	var tree_vbox = pc1_dhcp_window.find_child("DHCPTreeVBox", true, false) as VBoxContainer
	var scope_vbox = pc1_dhcp_window.find_child("DHCPScopeViewVBox", true, false) as VBoxContainer
	if not tree_vbox or not scope_vbox:
		return
		
	for child in tree_vbox.get_children(): child.queue_free()
	for child in scope_vbox.get_children(): child.queue_free()
	
	var s_lbl = Label.new()
	s_lbl.text = "▼ pc1.circuit.local [192.168.2.2]"
	s_lbl.add_theme_font_size_override("font_size", 12)
	s_lbl.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	tree_vbox.add_child(s_lbl)
	
	var v4_lbl = Label.new()
	v4_lbl.text = "  ▼ IPv4"
	v4_lbl.add_theme_font_size_override("font_size", 11)
	v4_lbl.add_theme_color_override("font_color", Color(0.1, 0.4, 0.8))
	tree_vbox.add_child(v4_lbl)
	
	for s in Global.pc1_dhcp_scopes:
		var sc_name = s.get("name", "Scope1")
		var sc_start = s.get("start_ip", "192.168.2.10")
		var sc_lbl = Label.new()
		sc_lbl.text = "    🟢 Scope [" + sc_start + "] " + sc_name
		sc_lbl.add_theme_font_size_override("font_size", 11)
		sc_lbl.add_theme_color_override("font_color", Color(0.1, 0.65, 0.25))
		tree_vbox.add_child(sc_lbl)
		
	var v6_lbl = Label.new()
	v6_lbl.text = "  ▶ IPv6"
	v6_lbl.add_theme_font_size_override("font_size", 11)
	v6_lbl.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5))
	tree_vbox.add_child(v6_lbl)
	
	var hdr = Label.new()
	hdr.text = "Scope Name                 Address Range                 Status"
	hdr.add_theme_font_size_override("font_size", 11)
	hdr.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5))
	scope_vbox.add_child(hdr)
	
	if Global.pc1_dhcp_scopes.is_empty():
		var empty_lbl = Label.new()
		empty_lbl.text = "No active DHCP scopes configured. Click 'New Scope...' to create one."
		empty_lbl.add_theme_font_size_override("font_size", 11)
		empty_lbl.add_theme_color_override("font_color", Color(0.5, 0.5, 0.5))
		scope_vbox.add_child(empty_lbl)
	else:
		for s in Global.pc1_dhcp_scopes:
			var sc_name = s.get("name", "Scope1")
			var sc_start = s.get("start_ip", "192.168.2.10")
			var sc_end = s.get("end_ip", "192.168.2.50")
			var item = Label.new()
			item.text = "🟢 " + sc_name + "      |    " + sc_start + " - " + sc_end + "    |    Active ✔"
			item.add_theme_font_size_override("font_size", 11)
			item.add_theme_color_override("font_color", Color(0.1, 0.6, 0.2))
			scope_vbox.add_child(item)

# --- New Scope Wizard (Scope1) ---
func _open_pc1_new_scope_wizard() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc1_monitor_overlay or not is_instance_valid(pc1_monitor_overlay):
		return
	var root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root:
		return
		
	if pc1_new_scope_wizard and is_instance_valid(pc1_new_scope_wizard):
		pc1_new_scope_wizard.visible = true
		root.move_child(pc1_new_scope_wizard, root.get_child_count() - 1)
		return
		
	pc1_new_scope_wizard = PanelContainer.new()
	pc1_new_scope_wizard.name = "NewScopeWizard"
	pc1_new_scope_wizard.anchor_left = 0.5
	pc1_new_scope_wizard.anchor_top = 0.5
	pc1_new_scope_wizard.anchor_right = 0.5
	pc1_new_scope_wizard.anchor_bottom = 0.5
	pc1_new_scope_wizard.offset_left = -240.0
	pc1_new_scope_wizard.offset_top = -185.0
	pc1_new_scope_wizard.offset_right = 240.0
	pc1_new_scope_wizard.offset_bottom = 185.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 12
	style.shadow_color = Color(0, 0, 0, 0.35)
	pc1_new_scope_wizard.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc1_new_scope_wizard.add_child(vbox)
	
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
	title_lbl.text = "New Scope Wizard"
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
	close_btn.pressed.connect(func(): pc1_new_scope_wizard.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc1_new_scope_wizard)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	var state = {
		"step": 0,
		"name": "Scope1",
		"start_ip": "192.168.2.10",
		"end_ip": "192.168.2.50",
		"subnet": "255.255.255.0",
		"prefix": "24",
		"gateway": "192.168.2.1",
		"dns": "192.168.2.2",
		"domain": "circuit.local",
		"activate_now": true
	}
	_render_new_scope_wizard_step(body_vbox, state, pc1_new_scope_wizard)
	root.add_child(pc1_new_scope_wizard)

func _render_new_scope_wizard_step(container: VBoxContainer, state: Dictionary, dialog: Control) -> void:
	for child in container.get_children():
		child.queue_free()
		
	var step = state["step"]
	match step:
		0:
			var w_title = Label.new()
			w_title.text = "Welcome to the New Scope Wizard"
			w_title.add_theme_font_size_override("font_size", 14)
			w_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(w_title)
			
			var desc = Label.new()
			desc.text = "This wizard helps you set up a scope to distribute IP addresses to computers on your network."
			desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			desc.add_theme_font_size_override("font_size", 12)
			desc.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			container.add_child(desc)
			
		1:
			var p_title = Label.new()
			p_title.text = "Scope Name"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var p_sub = Label.new()
			p_sub.text = "You have to supply a name for this scope."
			p_sub.add_theme_font_size_override("font_size", 11)
			p_sub.add_theme_color_override("font_color", Color(0.4, 0.45, 0.5))
			container.add_child(p_sub)
			
			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 8)
			
			var n_lbl = Label.new()
			n_lbl.text = "Name:"
			n_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(n_lbl)
			var n_edit = LineEdit.new()
			n_edit.text = state.get("name", "Scope1")
			n_edit.placeholder_text = "Scope1"
			n_edit.custom_minimum_size = Vector2(180, 26)
			n_edit.text_changed.connect(func(t): state["name"] = t if t.strip_edges() != "" else "Scope1")
			grid.add_child(n_edit)
			
			var d_lbl = Label.new()
			d_lbl.text = "Description:"
			d_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(d_lbl)
			var d_edit = LineEdit.new()
			d_edit.text = state.get("desc", "Client IP distribution scope")
			d_edit.placeholder_text = "Client IP distribution scope"
			d_edit.custom_minimum_size = Vector2(180, 26)
			d_edit.text_changed.connect(func(t): state["desc"] = t)
			grid.add_child(d_edit)
			
			container.add_child(grid)
			
		2:
			var p_title = Label.new()
			p_title.text = "IP Address Range"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var grid = GridContainer.new()
			grid.columns = 2
			grid.add_theme_constant_override("h_separation", 10)
			grid.add_theme_constant_override("v_separation", 6)
			
			var s_lbl = Label.new()
			s_lbl.text = "Start IP address:"
			s_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(s_lbl)
			var s_edit = LineEdit.new()
			s_edit.text = state["start_ip"]
			s_edit.custom_minimum_size = Vector2(160, 26)
			s_edit.text_changed.connect(func(t): state["start_ip"] = t)
			grid.add_child(s_edit)
			
			var e_lbl = Label.new()
			e_lbl.text = "End IP address:"
			e_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(e_lbl)
			var e_edit = LineEdit.new()
			e_edit.text = state["end_ip"]
			e_edit.custom_minimum_size = Vector2(160, 26)
			e_edit.text_changed.connect(func(t): state["end_ip"] = t)
			grid.add_child(e_edit)
			
			var l_lbl = Label.new()
			l_lbl.text = "Length:"
			l_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(l_lbl)
			var l_edit = LineEdit.new()
			l_edit.text = state["prefix"]
			l_edit.custom_minimum_size = Vector2(160, 26)
			grid.add_child(l_edit)
			
			var sub_lbl = Label.new()
			sub_lbl.text = "Subnet mask:"
			sub_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(sub_lbl)
			var sub_edit = LineEdit.new()
			sub_edit.text = state["subnet"]
			sub_edit.custom_minimum_size = Vector2(160, 26)
			sub_edit.text_changed.connect(func(t): state["subnet"] = t)
			grid.add_child(sub_edit)
			
			container.add_child(grid)
			
		3, 4:
			var p_title = Label.new()
			p_title.text = "Add Exclusions and Lease Duration"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			var info = Label.new()
			info.text = "Exclusions: None\nLease Duration: 8 days (default)"
			info.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
			container.add_child(info)
			
		5:
			var p_title = Label.new()
			p_title.text = "Configure DHCP Options"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var r1 = CheckBox.new()
			r1.text = "Yes, I want to configure these options now"
			r1.button_pressed = true
			r1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			container.add_child(r1)
			
		6:
			var p_title = Label.new()
			p_title.text = "Router (Default Gateway)"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			var r_lbl = Label.new()
			r_lbl.text = "IP address:"
			r_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(r_lbl)
			var r_edit = LineEdit.new()
			r_edit.text = state["gateway"]
			r_edit.custom_minimum_size = Vector2(130, 26)
			grid.add_child(r_edit)
			var add_btn = Button.new()
			add_btn.text = "Add"
			grid.add_child(add_btn)
			container.add_child(grid)
			
		7:
			var p_title = Label.new()
			p_title.text = "Domain Name and DNS Servers"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var grid = GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 8)
			grid.add_theme_constant_override("v_separation", 6)
			
			var d_lbl = Label.new()
			d_lbl.text = "Parent domain:"
			d_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(d_lbl)
			var d_edit = LineEdit.new()
			d_edit.text = state["domain"]
			d_edit.custom_minimum_size = Vector2(160, 26)
			grid.add_child(d_edit)
			grid.add_child(Control.new())
			
			var dns_lbl = Label.new()
			dns_lbl.text = "DNS server IP:"
			dns_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			grid.add_child(dns_lbl)
			
			var add_hbox = HBoxContainer.new()
			add_hbox.add_theme_constant_override("separation", 10)
			
			var dns_edit = LineEdit.new()
			dns_edit.text = "" # Blank by default - Force manual entry
			dns_edit.placeholder_text = "192.168.2.2"
			dns_edit.custom_minimum_size = Vector2(200, 32)
			_style_input_field(dns_edit)
			add_hbox.add_child(dns_edit)
			
			if not state.has("dns_list"):
				state["dns_list"] = []
				
			var list_box = VBoxContainer.new()
			var refresh_dns_list = func():
				for c in list_box.get_children(): c.queue_free()
				for ip_item in state["dns_list"]:
					var l = Label.new()
					l.text = "  • " + ip_item
					l.add_theme_color_override("font_color", Color(0.1, 0.5, 0.2))
					l.add_theme_font_size_override("font_size", 11)
					list_box.add_child(l)
					
			var add_dns_btn = Button.new()
			add_dns_btn.text = "Add"
			add_dns_btn.custom_minimum_size = Vector2(80, 32)
			_style_action_button(add_dns_btn, true)
			
			add_hbox.add_child(add_dns_btn)
			grid.add_child(add_hbox)
			grid.add_child(Control.new())
			container.add_child(grid)
			container.add_child(list_box)
			refresh_dns_list.call()
			
			# Store references in state dictionary for case 7 footer connection
			state["_dns_edit"] = dns_edit
			state["_add_dns_btn"] = add_dns_btn
			state["_refresh_dns_list"] = refresh_dns_list
			
		8:
			var p_title = Label.new()
			p_title.text = "Activate Scope"
			p_title.add_theme_font_size_override("font_size", 14)
			p_title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			container.add_child(p_title)
			
			var r1 = CheckBox.new()
			r1.text = "Yes, I want to activate this scope now"
			r1.button_pressed = true
			r1.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
			r1.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
			container.add_child(r1)
			
	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	container.add_child(spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	if step > 0:
		var back_btn = Button.new()
		back_btn.text = "< Back"
		back_btn.custom_minimum_size = Vector2(75, 28)
		back_btn.pressed.connect(func():
			state["step"] -= 1
			_render_new_scope_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(back_btn)
		
	if step < 8:
		var next_btn = Button.new()
		next_btn.text = "Next >"
		next_btn.custom_minimum_size = Vector2(75, 28)
		_style_action_button(next_btn, true)
		
		if step == 7:
			var d_edit = state.get("_dns_edit") as LineEdit
			var a_btn = state.get("_add_dns_btn") as Button
			var r_func = state.get("_refresh_dns_list") as Callable
			
			if state["dns_list"].size() == 0:
				next_btn.disabled = true
				_style_action_button(next_btn, false)
				
			if a_btn and is_instance_valid(a_btn):
				a_btn.pressed.connect(func():
					if d_edit and is_instance_valid(d_edit):
						var val = d_edit.text.strip_edges()
						if val != "" and not (val in state["dns_list"]):
							state["dns_list"].append(val)
							state["dns"] = val
							d_edit.text = ""
							if r_func: r_func.call()
							next_btn.disabled = false
							_style_action_button(next_btn, true)
				)
				
		next_btn.pressed.connect(func():
			if step == 1:
				var s_name = state.get("name", "").strip_edges()
				if has_method("_check_coc3_4_task2_hook"):
					call("_check_coc3_4_task2_hook", s_name)
			elif step == 2:
				var sip = state.get("start_ip", "").strip_edges()
				var eip = state.get("end_ip", "").strip_edges()
				var pref = state.get("prefix", "").strip_edges()
				var sub = state.get("subnet", "").strip_edges()
				if has_method("_check_coc3_4_task3_hook"):
					call("_check_coc3_4_task3_hook", sip, eip, pref, sub)
			elif step == 7:
				var gw = state.get("gateway", "").strip_edges()
				var dom = state.get("domain", "").strip_edges()
				var d_list = state.get("dns_list", [])
				if has_method("_check_coc3_4_task4_hook"):
					call("_check_coc3_4_task4_hook", gw, dom, d_list)
			state["step"] += 1
			_render_new_scope_wizard_step(container, state, dialog)
		)
		btn_hbox.add_child(next_btn)
	else:
		var finish_btn = Button.new()
		finish_btn.text = "Finish"
		finish_btn.custom_minimum_size = Vector2(75, 28)
		finish_btn.pressed.connect(func():
			dialog.visible = false
			Global.pc1_dhcp_scopes.append(state.duplicate())
			_refresh_dhcp_scope_list()
			_show_pc1_toast("DHCP Scope " + state["name"] + " [" + state["start_ip"] + "-" + state["end_ip"] + "] activated successfully.")
			if has_method("_check_coc3_4_task5_hook"):
				call("_check_coc3_4_task5_hook", state.get("activate_now", true))
		)
		btn_hbox.add_child(finish_btn)
		
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.visible = false)
	btn_hbox.add_child(cancel_btn)
	
	container.add_child(btn_hbox)

func _set_pc_indicator_color(indicator_node: Node, color: Color) -> void:
	var mesh_inst = indicator_node.get_node_or_null("IndicatorMesh") as MeshInstance3D
	if mesh_inst:
		# Phones: the same colour again keeps its material (callers set it every frame)
		var had = mesh_inst.material_override as StandardMaterial3D
		if Global.is_mobile and had and had.albedo_color == color and had.emission == color:
			return
		var mat = StandardMaterial3D.new()
		mat.albedo_color = color
		mat.emission_enabled = true
		mat.emission = color
		mat.emission_energy_multiplier = 4.0
		mesh_inst.material_override = mat

func _turn_off_screen_display(screen_node: Node3D) -> void:
	var black_mat = StandardMaterial3D.new()
	black_mat.albedo_color = Color(0, 0, 0, 1)
	black_mat.albedo_texture = null
	black_mat.emission_enabled = false
	black_mat.emission_texture = null
	black_mat.emission_energy_multiplier = 0.0
	
	var pc_parent = screen_node.get_parent()
	if pc_parent:
		_apply_material_to_screen_submeshes(pc_parent, black_mat)
		
	if screen_node is MeshInstance3D:
		screen_node.material_override = black_mat
		screen_node.mesh = null
	else:
		for child in screen_node.get_children():
			if child is MeshInstance3D:
				child.queue_free()

func _apply_boot_screen_to_node(screen_node: Node3D) -> void:
	var boot_tex = _load_rotated_texture("res://assets/Screens/BOOT SCREEN.png")
	if not boot_tex:
		boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
		
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(1, 1, 1, 1)
	mat.albedo_texture = boot_tex
	mat.emission_enabled = true
	mat.emission = Color(1, 1, 1, 1)
	mat.emission_texture = boot_tex
	
	# Apply material directly to Pantalla/screen submeshes inside the PC model hierarchy
	var pc_parent = screen_node.get_parent()
	if pc_parent:
		_apply_material_to_screen_submeshes(pc_parent, mat)
		
	if screen_node is MeshInstance3D:
		screen_node.material_override = mat
	else:
		for child in screen_node.get_children():
			if child is MeshInstance3D:
				child.material_override = mat

func _apply_material_to_screen_submeshes(start_node: Node, mat: Material) -> void:
	if start_node is MeshInstance3D:
		var mi = start_node as MeshInstance3D
		if mi.mesh:
			for i in range(mi.mesh.get_surface_count()):
				var active_mat = mi.get_active_material(i)
				var mat_name = active_mat.resource_name if active_mat else ""
				if "Pantalla" in mat_name or "screen" in mi.name.to_lower() or "pantalla" in mi.name.to_lower() or "monitor" in mi.name.to_lower():
					mi.set_surface_override_material(i, mat)
					mi.material_override = mat
	for child in start_node.get_children():
		_apply_material_to_screen_submeshes(child, mat)

# ==========================================
# PHYSICAL RJ45 CABLING & BEZIER 3D RENDERING
# ==========================================

var snap_zone_pc: Area3D = null
var snap_zone_router: Area3D = null
var connected_ports: Array = []
var cable_segments: Array = []

func _find_node_by_substring_exclude(root: Node, substring: String, exclude_substring: String) -> Node3D:
	if substring.to_lower() in root.name.to_lower() and root is Node3D and not root.name.begins_with("SnapZone") and not root.name.to_lower().contains("area"):
		if exclude_substring == "" or not exclude_substring.to_lower() in root.name.to_lower():
			return root as Node3D
	for child in root.get_children():
		var res = _find_node_by_substring_exclude(child, substring, exclude_substring)
		if res:
			return res
	return null

func _setup_ethernet_cabling_zones() -> void:
	# Find rear ports node on the motherboard to align PC snap zone
	var pc_model = get_node_or_null("AssemblyArea").get_child(0) if get_node_or_null("AssemblyArea") and get_node_or_null("AssemblyArea").get_child_count() > 0 else null
	var rear_ports_node: Node3D = null
	if pc_model:
		rear_ports_node = _find_rear_ports_node(pc_model)
		
	if not rear_ports_node:
		rear_ports_node = parts_map.get("Motherboard")
		if not rear_ports_node:
			rear_ports_node = $AssemblyArea
			
	var script = load("res://Scripts/CableSnapZone.gd")
	
	# Create PC snap zone
	snap_zone_pc = Area3D.new()
	snap_zone_pc.name = "SnapZone_EthernetPort"
	snap_zone_pc.set_script(script)
	snap_zone_pc.set("port_type", "PC")
	
	var col_shape_pc = CollisionShape3D.new()
	col_shape_pc.name = "CollisionShape3D"
	var box_pc = BoxShape3D.new()
	box_pc.size = Vector3(1.2, 1.2, 1.2)
	col_shape_pc.shape = box_pc
	snap_zone_pc.add_child(col_shape_pc)
	
	add_child(snap_zone_pc)
	
	# Position PC snap zone precisely at the Ethernet port slot at the back of the PC casing
	var pc_socket = _find_node_by_substring_exclude(self, "rj45 socket", "router")
	if not pc_socket:
		pc_socket = _find_node_by_substring_exclude(self, "socket", "router")
		
	if pc_socket:
		snap_zone_pc.global_position = pc_socket.global_position
		snap_zone_pc.global_transform.basis = pc_socket.global_transform.basis.orthonormalized()
		print("[Cabling] Positioned PC snap zone at physical socket: ", pc_socket.name)
	else:
		var out_dir = $AssemblyArea.global_transform.basis.z.normalized()
		snap_zone_pc.global_position = $AssemblyArea.global_position + out_dir * 0.38 + Vector3(0, -0.06, 0.03)
		snap_zone_pc.global_transform.basis = $AssemblyArea.global_transform.basis.orthonormalized()
		
	# Create Router snap zone
	snap_zone_router = Area3D.new()
	snap_zone_router.name = "SnapZone_RouterPort"
	snap_zone_router.set_script(script)
	snap_zone_router.set("port_type", "Router")
	
	var col_shape_router = CollisionShape3D.new()
	col_shape_router.name = "CollisionShape3D"
	var box_router = BoxShape3D.new()
	box_router.size = Vector3(1.2, 1.2, 1.2)
	col_shape_router.shape = box_router
	snap_zone_router.add_child(col_shape_router)
	
	add_child(snap_zone_router)
	
	var router_socket = _find_node_by_substring_exclude(self, "rj45 socket router", "")
	if not router_socket:
		router_socket = _find_node_by_substring_exclude(self, "socket router", "")
		if not router_socket and has_node("Router"):
			router_socket = _find_node_by_substring_exclude($Router, "socket", "")
			if not router_socket:
				router_socket = _find_node_by_substring_exclude($Router, "rj45", "")
			
	if router_socket:
		snap_zone_router.global_position = router_socket.global_position
		snap_zone_router.global_transform.basis = router_socket.global_transform.basis.orthonormalized()
		print("[Cabling] Positioned Router snap zone at physical socket: ", router_socket.name)
	elif has_node("Router"):
		var router_out = $Router.global_transform.basis.z.normalized()
		snap_zone_router.global_position = $Router.global_position + router_out * 0.14 + Vector3(0, -0.05, 0)
		snap_zone_router.global_transform.basis = $Router.global_transform.basis.orthonormalized()
	else:
		snap_zone_router.global_position = Vector3(0.2, 5.95, -6.2)
		
	# Register RJ45 Cable in parts map
	if has_node("rj46"):
		parts_map["RJ45 Cable"] = $rj46

func _find_rear_ports_node(node: Node) -> Node3D:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_active_material(i)
			if mat and "PuertosTraseros" in mat.resource_name:
				return node
	for child in node.get_children():
		var res = _find_rear_ports_node(child)
		if res:
			return res
	return null

func _spawn_second_end_draggable() -> void:
	var data = PCComponentData.new()
	data.part_name = "RJ45 Cable (Second End)"
	data.part_type = "Cable"
	var deps: Array[String] = []
	data.required_dependencies = deps
	
	# Register in parts map so duplication works
	parts_map["RJ45 Cable (Second End)"] = parts_map.get("RJ45 Cable")
	
	_spawn_single_draggable(data)

func _on_cable_port_snapped(port_type: String) -> void:
	print("[Cabling] Connected end to: ", port_type)
	connected_ports.append(port_type)
	
	# Play standard snap/placing sound
	var place_sfx = load("res://Sounds/placing.mp3")
	if place_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = place_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	if connected_ports.size() == 1:
		# Satisfying step completion feedback
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "RJ45 Cable connected to %s. Snap the other end!" % port_type
			status_label.modulate = Color(0.3, 0.8, 1.0) # Light blue
		
		# Equips the second end draggable instantly
		call_deferred("_spawn_second_end_draggable")
		
	elif connected_ports.size() == 2:
		# Full cabling connection completed!
		Global.pc_ethernet_connected = true
		Global.is_network_wired = true
		
		# Log to server if in Free Build (cabling log disabled, scored during crimping instead)
		if not Global.is_tutorial_mode and not Global.is_simulator_mode and not cabling_logged:
			cabling_logged = true
		
		draw_3d_cable()
		
		var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
		if status_label:
			status_label.text = "Internet Connected! Link speed: 1 Gbps."
			status_label.modulate = Color.GREEN
			
		# Broadcast standard HUD update
		update_hud()

func draw_3d_cable() -> void:
	# Clean up any existing cable segment meshes
	for segment in cable_segments:
		if is_instance_valid(segment):
			segment.queue_free()
	cable_segments.clear()
	
	if not snap_zone_pc or not snap_zone_router:
		return
		
	# Start and end wire at the back of both plugged-in RJ45 connectors
	var pc_out_dir = snap_zone_pc.global_transform.basis.z.normalized() if snap_zone_pc else Vector3.FORWARD
	var router_out_dir = snap_zone_router.global_transform.basis.z.normalized() if snap_zone_router else Vector3.FORWARD
	
	var default_pc_pos = snap_zone_pc.global_position - pc_out_dir * 0.02
	var default_router_pos = snap_zone_router.global_position - router_out_dir * 0.02
	
	var conn_pc = get_snap_zone_connector(snap_zone_pc)
	var conn_router = get_snap_zone_connector(snap_zone_router)
	
	var pos_a = get_cable_anchor_pos(conn_pc, snap_zone_pc, default_pc_pos)
	var pos_b = get_cable_anchor_pos(conn_router, snap_zone_router, default_router_pos)
	
	var num_segments = 12
	var slack_factor = 1.50
	var target_length = pos_a.distance_to(pos_b) * slack_factor
	
	var points = calculate_catenary_points(pos_a, pos_b, target_length, num_segments)
	
	# Draw segments between adjacent points
	for i in range(num_segments):
		var seg_start = points[i]
		var seg_end = points[i+1]
		
		var mesh_instance = MeshInstance3D.new()
		var cyl_mesh = CylinderMesh.new()
		cyl_mesh.radial_segments = 8
		cyl_mesh.rings = 1
		mesh_instance.mesh = cyl_mesh
		
		# Beautiful premium rubber texture using standard material shading
		var mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.12, 0.18, 0.36) # Gorgeous premium deep-blue rubber
		mat.roughness = 0.3
		mat.metallic = 0.1
		mesh_instance.set_material_override(mat)
		
		add_child(mesh_instance)
		cable_segments.append(mesh_instance)
		
		align_cylinder(mesh_instance, seg_start, seg_end, 0.008)

func get_snap_zone_connector(snap_zone: Area3D) -> Node3D:
	if not snap_zone:
		return null
	for child in snap_zone.get_children():
		if child is Node3D and not child is CollisionShape3D:
			return child
	return null

func find_cable_start_node(root_node: Node) -> Node3D:
	if not root_node:
		return null
	if root_node is Node3D:
		var name_clean = root_node.name.to_upper().replace("_", " ").replace("-", " ").strip_edges()
		if name_clean == "CABLE START":
			return root_node
	for child in root_node.get_children():
		var found = find_cable_start_node(child)
		if found:
			return found
	return null

func get_cable_anchor_pos(conn: Node, snap_zone: Node, default_pos: Vector3) -> Vector3:
	var node = find_cable_start_node(conn)
	if node:
		return node.global_position
	node = find_cable_start_node(snap_zone)
	if node:
		return node.global_position
	if snap_zone:
		node = find_cable_start_node(snap_zone.get_parent())
		if node:
			return node.global_position
	return default_pos

func calculate_catenary_points(pos_a: Vector3, pos_b: Vector3, _length: float, num_segments: int) -> Array[Vector3]:
	var points: Array[Vector3] = []
	points.resize(num_segments + 1)
	
	var p0 = pos_a
	var p3 = pos_b
	
	var pc_out_dir = snap_zone_pc.global_transform.basis.z.normalized() if snap_zone_pc else Vector3.FORWARD
	var router_out_dir = snap_zone_router.global_transform.basis.z.normalized() if snap_zone_router else Vector3.FORWARD
	
	# Intermediate anchor points set to the same height as the ports, creating a horizontal bridge
	var p1 = p0 + pc_out_dir * 0.5
	var p2 = p3 + router_out_dir * 0.5
	
	for i in range(num_segments + 1):
		var t = float(i) / num_segments
		points[i] = evaluate_bezier_interpolate(p0, p1, p2, p3, t)
		
	return points

func evaluate_bezier_interpolate(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var u = 1.0 - t
	var tt = t * t
	var uu = u * u
	var uuu = uu * u
	var ttt = tt * t
	
	var p = uuu * p0
	p += 3.0 * uu * t * p1
	p += 3.0 * tt * u * p2
	p += ttt * p3
	return p

func align_cylinder(mesh_instance: MeshInstance3D, pos_a: Vector3, pos_b: Vector3, radius: float) -> void:
	var direction = pos_b - pos_a
	var length = direction.length()
	if length < 0.001:
		mesh_instance.visible = false
		return
	mesh_instance.visible = true
	
	# Position at the midpoint
	mesh_instance.global_position = pos_a + direction * 0.5
	
	# Set cylinder height and radii
	if mesh_instance.mesh is CylinderMesh:
		mesh_instance.mesh.height = length
		mesh_instance.mesh.top_radius = radius
		mesh_instance.mesh.bottom_radius = radius
		
	# Align Y axis with the direction vector
	var y_axis = direction.normalized()
	var x_axis = Vector3.UP.cross(y_axis)
	if x_axis.length() < 0.001:
		x_axis = Vector3.RIGHT.cross(y_axis)
	x_axis = x_axis.normalized()
	var z_axis = x_axis.cross(y_axis).normalized()
	
	var cylinder_basis = Basis(x_axis, y_axis, z_axis)
	mesh_instance.global_transform.basis = cylinder_basis

func spawn_static_connectors() -> void:
	var rj45_scene = load("res://assets/RJ45 Assets/rj45.glb")
	if not rj45_scene:
		return
		
	# PC connector
	if snap_zone_pc:
		var conn_pc = rj45_scene.instantiate()
		snap_zone_pc.add_child(conn_pc)
		
		# Hide the extra cable meshes and second plug of the rj45.glb instance
		var cable_mesh = conn_pc.get_node_or_null("Node_0/Assembly-41/Geom3D_006")
		if cable_mesh:
			cable_mesh.visible = false
		var plug2 = conn_pc.get_node_or_null("Node_0/Assembly-41/Network-cable-plug_1")
		if plug2:
			plug2.visible = false
			
		var pc_out_dir = snap_zone_pc.global_transform.basis.z.normalized()
		conn_pc.global_position = snap_zone_pc.global_position - pc_out_dir * 0.08
		# Align horizontally by rotating 90 degrees around Z axis
		conn_pc.global_transform.basis = snap_zone_pc.global_transform.basis.rotated(pc_out_dir, deg_to_rad(90))
		conn_pc.scale = Vector3(4.5, 4.5, 4.5)
		snap_zone_pc.set("port_connected", true)
		
	# Router connector
	if snap_zone_router:
		var conn_router = rj45_scene.instantiate()
		snap_zone_router.add_child(conn_router)
		
		# Hide the extra cable meshes and second plug of the rj45.glb instance
		var cable_mesh = conn_router.get_node_or_null("Node_0/Assembly-41/Geom3D_006")
		if cable_mesh:
			cable_mesh.visible = false
		var plug2 = conn_router.get_node_or_null("Node_0/Assembly-41/Network-cable-plug_1")
		if plug2:
			plug2.visible = false
			
		var router_out_dir = snap_zone_router.global_transform.basis.z.normalized()
		conn_router.global_position = snap_zone_router.global_position - router_out_dir * 0.08
		conn_router.global_transform.basis = snap_zone_router.global_transform.basis.rotated(router_out_dir, deg_to_rad(90))
		conn_router.scale = Vector3(4.5, 4.5, 4.5)
		snap_zone_router.set("port_connected", true)

var blinking_tweens: Dictionary = {}

func set_node_blink_glow(node: Node, active: bool, color: Color = Color(0.0, 0.8, 1.0)) -> void:
	if not active:
		if blinking_tweens.has(node):
			var tween = blinking_tweens[node]
			if is_instance_valid(tween):
				tween.kill()
			blinking_tweens.erase(node)
			_set_node_glow_intensity(node, false, 0.0, color)
		return
		
	if blinking_tweens.has(node):
		return
		
	_set_node_glow_intensity(node, true, 1.0, color)
	
	var tween = create_tween().set_loops()
	tween.tween_method(
		func(val: float): _update_node_emission_multiplier(node, val),
		0.5,
		3.5,
		0.6
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_method(
		func(val: float): _update_node_emission_multiplier(node, val),
		3.5,
		0.5,
		0.6
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	blinking_tweens[node] = tween

func _set_node_glow_intensity(node: Node, glow: bool, intensity: float, color: Color) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_active_material(i)
			if not mat:
				mat = StandardMaterial3D.new()
			if mat and mat is BaseMaterial3D:
				var dup_mat = mat.duplicate() as BaseMaterial3D
				dup_mat.emission_enabled = glow
				if glow:
					dup_mat.emission = color
					dup_mat.emission_energy_multiplier = intensity
				node.set_surface_override_material(i, dup_mat)
	for child in node.get_children():
		_set_node_glow_intensity(child, glow, intensity, color)

func _update_node_emission_multiplier(node: Node, intensity: float) -> void:
	if node is MeshInstance3D:
		for i in range(node.mesh.get_surface_count() if node.mesh else 0):
			var mat = node.get_active_material(i)
			if mat and mat is BaseMaterial3D:
				mat.emission_energy_multiplier = intensity
	for child in node.get_children():
		_update_node_emission_multiplier(child, intensity)

# ===========================================================================
# MOBILE / TOUCH CONTROL VISIBILITY (controls live in scenes/player/touch_controls.tscn)
# ===========================================================================

func set_mobile_show_dpad(v: bool) -> void:
	if is_instance_valid(_touch):
		_touch.set_joystick_visible(v)
		_touch.show_button("jump", v)
		_touch.show_button("use_tool", v)

## Phones, seated at the workstation: a label for the Interact button when the mission has an action
## there that the PC does with E (overridden by missions); "" keeps the button hidden.
func _mobile_seated_action() -> String:
	return ""


func set_mobile_show_interact(v: bool, label: String = "") -> void:
	if is_instance_valid(_touch):
		_touch.show_button("interact", v)
		if label != "":
			_touch.set_interact_label(label)

func set_mobile_show_stand_up(v: bool) -> void:
	if is_instance_valid(_touch):
		_touch.show_button("stand_up", v)

func set_mobile_show_place_part(v: bool) -> void:
	if is_instance_valid(_touch):
		_touch.show_button("place_part", v)

func set_mobile_show_sprint(v: bool) -> void:
	if is_instance_valid(_touch):
		_touch.show_button("sprint", v)

func _reset_joystick_state() -> void:
	if is_instance_valid(_touch):
		_touch.joystick.release()
		_touch.look_pad.release()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_reset_joystick_state()

var red_highlight_material: StandardMaterial3D = null

func get_red_highlight_material() -> StandardMaterial3D:
	if not red_highlight_material:
		red_highlight_material = StandardMaterial3D.new()
		red_highlight_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		red_highlight_material.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		red_highlight_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		red_highlight_material.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		red_highlight_material.albedo_color = Color(1.0, 0.0, 0.0, 0.4) # Transparent red
		red_highlight_material.emission_enabled = true
		red_highlight_material.emission = Color(1.0, 0.0, 0.0) # Red emission glow
		red_highlight_material.emission_energy_multiplier = 2.0
		red_highlight_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return red_highlight_material

func _apply_material_override_recursive(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		node.set_material_override(mat)
	for child in node.get_children():
		_apply_material_override_recursive(child, mat)

func _update_part_highlights() -> void:
	var is_pc_assembly_scene = not Global.is_tutorial_mode and Global.active_simulator_quest == 0
	for pname in parts_map:
		var part_node = parts_map[pname]
		if not is_instance_valid(part_node):
			continue
		var should_highlight_red = false
		if is_pc_assembly_scene and selected_part_name == pname:
			var sm = get_state_manager()
			if sm and sm.is_part_installed(pname):
				should_highlight_red = true
		if should_highlight_red:
			_apply_material_override_recursive(part_node, get_red_highlight_material())
		else:
			var sm = get_state_manager()
			if sm and sm.is_part_installed(pname):
				_apply_material_override_recursive(part_node, null)


# --- Dynamic CHAIRS_3 sit interaction & PC Parts info popup ---

var pc_parts_info = {
	"Motherboard": {
		"title": "Motherboard (Mainboard)",
		"desc": "The main printed circuit board (PCB) of the computer. It holds and allows communication between many of the crucial electronic components of a system, such as the CPU and memory, and provides connectors for other peripherals.",
		"facts": [
			"Acts as the central nervous system of the PC.",
			"Determines the form factor (size) of your computer case.",
			"Hosts the BIOS/UEFI firmware which initializes hardware during boot."
		]
	},
	"CPU": {
		"title": "CPU (Central Processing Unit)",
		"desc": "The primary component of a computer that acts as its \"brain.\" It performs most of the processing inside the computer by executing instructions, running calculations, and managing the flow of data.",
		"facts": [
			"Performance is measured in clock speed (Gigahertz / GHz) and cores.",
			"Generates significant heat and requires a dedicated cooler.",
			"Executes billions of instructions per second."
		]
	},
	"CPUCooler": {
		"title": "CPU Cooler (Heatsink & Fan)",
		"desc": "A device designed to draw heat away from the system processor (CPU) and other components. It uses a metal heatsink combined with a fan or liquid cooling loops to dissipate thermal energy safely.",
		"facts": [
			"Critical for preventing thermal throttling and CPU damage.",
			"Requires thermal paste to fill micro-gaps between the CPU and cooler.",
			"Can be air-based (heatsink + fan) or liquid-based (All-in-One loops)."
		]
	},
	"RAM": {
		"title": "RAM (Random Access Memory)",
		"desc": "A type of high-speed temporary computer data storage. It holds data and program code currently being used by the CPU, allowing fast read and write access for active multitasking and gaming.",
		"facts": [
			"Volatile memory: loses all stored data when the PC is powered off.",
			"Running dual-channel (two sticks) significantly improves speed.",
			"Higher capacity allows you to open more applications simultaneously."
		]
	},
	"PSU": {
		"title": "PSU (Power Supply Unit)",
		"desc": "The component that converts alternating current (AC) power from your wall outlet into usable direct current (DC) power for the internal components of the computer.",
		"facts": [
			"Rated by wattage (e.g., 500W, 750W) and efficiency (80 Plus ratings).",
			"A failure can damage other sensitive components in the system.",
			"Modular PSUs allow you to detach unused cables to save case space."
		]
	},
	"SSD": {
		"title": "SSD (Solid State Drive)",
		"desc": "A high-performance storage device that uses flash memory to store persistent data. Because it has no moving parts, it offers extremely fast read/write speeds, silent operation, and quick boot times.",
		"facts": [
			"Much faster than traditional HDDs for loading games and booting the OS.",
			"Reads and writes data electronically rather than mechanically.",
			"Available in SATA (2.5\" drives) and NVMe (M.2 slots) form factors."
		]
	},
	"HDD": {
		"title": "HDD (Hard Disk Drive)",
		"desc": "A traditional magnetic storage device. It uses rapidly rotating platters and read/write heads to store and retrieve digital data, offering large storage capacities at a very cost-effective price point.",
		"facts": [
			"Non-volatile memory: retains data even when powered off.",
			"Features mechanical moving parts, making it slower and louder than SSDs.",
			"Excellent for storing large archives, backup files, and mass media."
		]
	},
	"CasePanel": {
		"title": "Case Panel (Chassis Cover)",
		"desc": "The external side panel of the computer case. It seals the chassis to protect internal components from dust, debris, and physical damage while directing internal fan airflow.",
		"facts": [
			"Helps direct airflow through intake and exhaust fans.",
			"Tempered glass panels allow viewing of custom RGB lighting.",
			"Shields internal hardware from electromagnetic interference (EMI)."
		]
	}
}

func _get_mesh_global_position(node: Node) -> Vector3:
	if node is MeshInstance3D:
		return node.global_position
	for child in node.get_children():
		var pos = _get_mesh_global_position(child)
		if pos != Vector3.ZERO:
			return pos
	return Vector3.ZERO

func _show_pc_parts_popup() -> void:
	if pc_parts_popup != null:
		return
		
	pc_parts_popup = CanvasLayer.new()
	pc_parts_popup.name = "PCPartsPopupLayer"
	pc_parts_popup.layer = 50
	add_child(pc_parts_popup)
	
	var control = Control.new()
	control.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pc_parts_popup.add_child(control)
	
	# Glassmorphism blurred background
	var bg = ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var blur_shader = Shader.new()
	blur_shader.code = """
shader_type canvas_item;
uniform float lod : hint_range(0.0, 5.0) = 2.5;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec4 color = textureLod(screen_texture, SCREEN_UV, lod);
	COLOR = mix(color, vec4(0.03, 0.04, 0.08, 0.65), 0.6);
}
"""
	var blur_mat = ShaderMaterial.new()
	blur_mat.shader = blur_shader
	bg.material = blur_mat
	control.add_child(bg)
	
	# Main Panel Container
	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -425
	panel.offset_right = 425
	panel.offset_top = -275
	panel.offset_bottom = 275
	panel.pivot_offset = Vector2(425, 275)
	
	var ps = StyleBoxFlat.new()
	ps.bg_color = Color(0.05, 0.07, 0.14, 0.96)
	ps.border_width_left = 2
	ps.border_width_right = 2
	ps.border_width_top = 2
	ps.border_width_bottom = 2
	ps.border_color = Color(0.0, 0.85, 1.0, 0.85)
	ps.corner_radius_top_left = 18
	ps.corner_radius_top_right = 18
	ps.corner_radius_bottom_left = 18
	ps.corner_radius_bottom_right = 18
	ps.shadow_color = Color(0, 0, 0, 0.7)
	ps.shadow_size = 18
	panel.add_theme_stylebox_override("panel", ps)
	control.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(margin)
	
	var main_vbox = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(main_vbox)
	
	# Header title
	var title = Label.new()
	title.text = "📘  PC PARTS DICTIONARY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	title.add_theme_color_override("font_shadow_color", Color.BLACK)
	title.add_theme_constant_override("shadow_outline_size", 4)
	main_vbox.add_child(title)
	
	var subtitle = Label.new()
	subtitle.text = "Select a component from the list to view its description and functions"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.65, 0.68, 0.78))
	main_vbox.add_child(subtitle)
	
	main_vbox.add_child(HSeparator.new())
	
	# HBox content
	var content_hbox = HBoxContainer.new()
	content_hbox.add_theme_constant_override("separation", 20)
	content_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(content_hbox)
	
	# Left list panel
	var scroll = ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(250, 0)
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content_hbox.add_child(scroll)
	
	var buttons_vbox = VBoxContainer.new()
	buttons_vbox.add_theme_constant_override("separation", 6)
	buttons_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(buttons_vbox)
	
	# Right details card
	var details_panel = PanelContainer.new()
	details_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ds = StyleBoxFlat.new()
	ds.bg_color = Color(0.08, 0.11, 0.2, 0.9)
	ds.corner_radius_top_left = 12
	ds.corner_radius_top_right = 12
	ds.corner_radius_bottom_left = 12
	ds.corner_radius_bottom_right = 12
	ds.border_width_left = 1
	ds.border_width_right = 1
	ds.border_width_top = 1
	ds.border_width_bottom = 1
	ds.border_color = Color(0.2, 0.3, 0.5, 0.4)
	details_panel.add_theme_stylebox_override("panel", ds)
	content_hbox.add_child(details_panel)
	
	var details_margin = MarginContainer.new()
	details_margin.add_theme_constant_override("margin_left", 20)
	details_margin.add_theme_constant_override("margin_right", 20)
	details_margin.add_theme_constant_override("margin_top", 18)
	details_margin.add_theme_constant_override("margin_bottom", 18)
	details_panel.add_child(details_margin)
	
	var details_vbox = VBoxContainer.new()
	details_vbox.add_theme_constant_override("separation", 10)
	details_margin.add_child(details_vbox)
	
	var part_title_label = Label.new()
	part_title_label.text = "Select a Part"
	part_title_label.add_theme_font_size_override("font_size", 20)
	part_title_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
	details_vbox.add_child(part_title_label)
	
	var sep_details = HSeparator.new()
	details_vbox.add_child(sep_details)
	
	var part_desc_label = Label.new()
	part_desc_label.text = "Click one of the components on the left to see its description and facts."
	part_desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	part_desc_label.add_theme_font_size_override("font_size", 14)
	part_desc_label.add_theme_color_override("font_color", Color(0.8, 0.85, 0.95))
	details_vbox.add_child(part_desc_label)
	
	# Facts VBox
	var facts_title = Label.new()
	facts_title.text = "Key Facts:"
	facts_title.add_theme_font_size_override("font_size", 13)
	facts_title.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	facts_title.visible = false
	details_vbox.add_child(facts_title)
	
	var facts_vbox = VBoxContainer.new()
	facts_vbox.add_theme_constant_override("separation", 4)
	details_vbox.add_child(facts_vbox)
	
	# Footer
	main_vbox.add_child(HSeparator.new())
	
	var footer_hbox = HBoxContainer.new()
	footer_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	main_vbox.add_child(footer_hbox)
	
	var close_btn = Button.new()
	close_btn.text = "✕  Stand Up (E)"
	close_btn.add_theme_font_size_override("font_size", 15)
	close_btn.custom_minimum_size = Vector2(160, 40)
	
	var cs_btn = StyleBoxFlat.new()
	cs_btn.bg_color = Color(0.2, 0.05, 0.05, 0.9)
	cs_btn.border_width_left = 1
	cs_btn.border_width_right = 1
	cs_btn.border_width_top = 1
	cs_btn.border_width_bottom = 1
	cs_btn.border_color = Color(1.0, 0.3, 0.3, 0.8)
	cs_btn.corner_radius_top_left = 8
	cs_btn.corner_radius_top_right = 8
	cs_btn.corner_radius_bottom_left = 8
	cs_btn.corner_radius_bottom_right = 8
	
	var cs_btn_hover = cs_btn.duplicate()
	cs_btn_hover.bg_color = Color(0.35, 0.08, 0.08, 0.95)
	cs_btn_hover.border_color = Color(1.0, 0.5, 0.5, 1.0)
	
	close_btn.add_theme_stylebox_override("normal", cs_btn)
	close_btn.add_theme_stylebox_override("hover", cs_btn_hover)
	close_btn.add_theme_stylebox_override("pressed", cs_btn)
	close_btn.pressed.connect(func():
		Global.play_click()
		exit_chairs3_mode()
	)
	footer_hbox.add_child(close_btn)
	
	# Populate part buttons
	var keys = ["Motherboard", "CPU", "CPUCooler", "RAM", "PSU", "SSD", "HDD", "CasePanel"]
	var buttons_map = {}
	
	var select_part = func(part_key: String):
		var info = pc_parts_info[part_key]
		part_title_label.text = info["title"]
		part_desc_label.text = info["desc"]
		
		# Show facts
		facts_title.visible = true
		for child in facts_vbox.get_children():
			child.queue_free()
		for fact in info["facts"]:
			var f_lbl = Label.new()
			f_lbl.text = "• " + fact
			f_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			f_lbl.add_theme_font_size_override("font_size", 12)
			f_lbl.add_theme_color_override("font_color", Color(0.72, 0.75, 0.85))
			facts_vbox.add_child(f_lbl)
			
		# Update active button styles
		for pk in buttons_map:
			var btn = buttons_map[pk]
			var bs = btn.get_theme_stylebox("normal") as StyleBoxFlat
			if pk == part_key:
				bs.bg_color = Color(0.12, 0.25, 0.45, 0.9)
				bs.border_color = Color(0.0, 0.85, 1.0, 0.85)
			else:
				bs.bg_color = Color(0.08, 0.12, 0.22, 0.85)
				bs.border_color = Color(1.0, 1.0, 1.0, 0.12)
	
	for pk in keys:
		var btn = Button.new()
		btn.text = pk
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size = Vector2(0, 42)
		btn.add_theme_font_size_override("font_size", 14)
		
		var bs_btn = StyleBoxFlat.new()
		bs_btn.bg_color = Color(0.08, 0.12, 0.22, 0.85)
		bs_btn.border_width_left = 1
		bs_btn.border_width_right = 1
		bs_btn.border_width_top = 1
		bs_btn.border_width_bottom = 1
		bs_btn.border_color = Color(1.0, 1.0, 1.0, 0.12)
		bs_btn.corner_radius_top_left = 6
		bs_btn.corner_radius_top_right = 6
		bs_btn.corner_radius_bottom_left = 6
		bs_btn.corner_radius_bottom_right = 6
		bs_btn.set_content_margin_all(8)
		
		var bs_btn_hover = bs_btn.duplicate()
		bs_btn_hover.border_color = Color(0.0, 0.85, 1.0, 0.85)
		
		btn.add_theme_stylebox_override("normal", bs_btn)
		btn.add_theme_stylebox_override("hover", bs_btn_hover)
		btn.add_theme_stylebox_override("pressed", bs_btn)
		
		btn.pressed.connect(func(key=pk):
			Global.play_click()
			select_part.call(key)
		)
		buttons_vbox.add_child(btn)
		buttons_map[pk] = btn
		
	# Select Motherboard by default
	select_part.call("Motherboard")
	
	# Open Animation
	control.modulate.a = 0.0
	panel.scale = Vector2(0.85, 0.85)
	var f_tween = create_tween().set_parallel(true)
	f_tween.tween_property(control, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	f_tween.tween_property(panel, "scale", Vector2.ONE, 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _close_pc_parts_popup() -> void:
	if pc_parts_popup == null:
		return
		
	var layer = pc_parts_popup
	pc_parts_popup = null
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(layer.get_child(0), "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_SINE)
	tween.tween_property(layer.get_child(0).get_child(1), "scale", Vector2(0.85, 0.85), 0.25).set_trans(Tween.TRANS_SINE)
	await tween.finished
	layer.queue_free()

func _start_pc2_screen_sequence() -> void:
	if pc2_monitor_overlay:
		pc2_monitor_overlay.queue_free()
		pc2_monitor_overlay = null
		
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	pc2_monitor_overlay = CanvasLayer.new()
	pc2_monitor_overlay.layer = 100
	
	var root = Control.new()
	root.name = "PC2MonitorRoot"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	
	var screen_tex_rect = TextureRect.new()
	screen_tex_rect.name = "ScreenTexture"
	screen_tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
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
	welcome_box.visible = false
	
	var user_lbl = Label.new()
	user_lbl.text = "PC_2"
	user_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	user_lbl.add_theme_font_size_override("font_size", 28)
	user_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	welcome_box.add_child(user_lbl)
	
	var enter_btn = Button.new()
	enter_btn.text = "Enter"
	enter_btn.custom_minimum_size = Vector2(120, 36)
	enter_btn.add_theme_font_size_override("font_size", 16)
	enter_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	enter_btn.pressed.connect(_advance_pc2_screen_to_main)
	welcome_box.add_child(enter_btn)
	
	root.add_child(welcome_box)
	
	var exit_btn = Button.new()
	exit_btn.text = " Exit Monitor [ESC] "
	exit_btn.anchor_left = 1.0
	exit_btn.anchor_top = 0.0
	exit_btn.anchor_right = 1.0
	exit_btn.anchor_bottom = 0.0
	exit_btn.offset_left = -160.0
	exit_btn.offset_top = 10.0
	exit_btn.offset_right = -10.0
	exit_btn.offset_bottom = 40.0
	exit_btn.pressed.connect(_close_pc2_monitor_overlay)
	root.add_child(exit_btn)
	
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
	
	pc2_monitor_overlay.add_child(root)
	add_child(pc2_monitor_overlay)
	
	if pc2_has_booted:
		pc2_screen_stage = PC2ScreenStage.MAIN
		var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
		screen_tex_rect.texture = main_tex
		_apply_screen_texture_to_pc2_3d(main_tex)
		_setup_pc2_desktop_ui(root)
		return
		
	# Step 1: Display BOOT SCREEN for 3 seconds with bottom-center spinner
	pc2_screen_stage = PC2ScreenStage.BOOT
	spinner_label.visible = true
	_animate_pc2_loading_spinner(spinner_label)
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	screen_tex_rect.texture = boot_tex
	_apply_screen_texture_to_pc2_3d(boot_tex)
	
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(pc2_monitor_overlay):
		return
		
	# Step 2: Display LOADING SCREEN for 2 seconds with bottom-center spinner
	pc2_screen_stage = PC2ScreenStage.LOADING
	var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	screen_tex_rect.texture = loading_tex
	_apply_screen_texture_to_pc2_3d(loading_tex)
	
	await get_tree().create_timer(2.0).timeout
	if not is_instance_valid(pc2_monitor_overlay):
		return
		
	# Step 3: Display WELCOME SCREEN with centered PC_2 text and clickable Enter button
	pc2_screen_stage = PC2ScreenStage.WELCOME
	spinner_label.visible = false
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	screen_tex_rect.texture = welcome_tex
	_apply_screen_texture_to_pc2_3d(welcome_tex)
	welcome_box.visible = true

func _animate_pc2_loading_spinner(spinner_label: Label) -> void:
	var chars = ["|", "/", "-", "\\"]
	var idx = 0
	while is_instance_valid(spinner_label) and spinner_label.visible and (pc2_screen_stage == PC2ScreenStage.BOOT or pc2_screen_stage == PC2ScreenStage.LOADING):
		spinner_label.text = chars[idx]
		idx = (idx + 1) % chars.size()
		await get_tree().create_timer(0.1).timeout
	if is_instance_valid(spinner_label):
		spinner_label.visible = false

func _get_ad_user_first_name(logon_name: String) -> String:
	for u in Global.pc1_ad_users:
		if u.get("logon", "").to_lower() == logon_name.to_lower():
			return u.get("name", logon_name)
	return logon_name.capitalize()

func _advance_pc2_screen_to_main() -> void:
	if pc2_monitor_overlay and is_instance_valid(pc2_monitor_overlay):
		pc2_screen_stage = PC2ScreenStage.MAIN
		pc2_has_booted = true
		Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
		if root:
			var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
			var main_tex = load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
			if screen_tex_rect:
				screen_tex_rect.texture = main_tex
			_apply_screen_texture_to_pc2_3d(main_tex)
			var welcome_box = root.get_node_or_null("WelcomeBox")
			if welcome_box:
				welcome_box.visible = false
			_setup_pc2_desktop_ui(root)
			var disp_name = _get_ad_user_first_name(Global.pc2_logged_in_user)
			_show_pc1_toast("Welcome, " + disp_name + "! Logged in as CIRCUIT\\" + disp_name)

func _apply_screen_texture_to_pc2_3d(tex: Texture2D) -> void:
	if not tex:
		return
	var pc_parent = get_node_or_null("pc_2")
	if pc_parent:
		var screen_node = _find_node_recursive(pc_parent, "PC_2_SCREEN")
		if screen_node:
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color(1, 1, 1, 1)
			mat.albedo_texture = tex
			mat.emission_enabled = true
			mat.emission = Color(1, 1, 1, 1)
			mat.emission_texture = tex
			_apply_material_to_screen_submeshes(pc_parent, mat)
			if screen_node is MeshInstance3D:
				screen_node.material_override = mat

func _close_pc2_monitor_overlay() -> void:
	if pc2_monitor_overlay and is_instance_valid(pc2_monitor_overlay):
		pc2_monitor_overlay.queue_free()
		pc2_monitor_overlay = null
		pc2_start_menu = null
		pc2_ncpa_window = null
		pc2_sysdm_window = null
		pc2_domain_change_dialog = null
		pc2_sec_auth_dialog = null
		pc2_run_dialog = null
		pc2_screen_stage = PC2ScreenStage.OFF

func _setup_pc2_desktop_ui(root: Control) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	_setup_task_checklist_ui(root)
	
	var disp_name = _get_ad_user_first_name(Global.pc2_logged_in_user)
	var user_lbl = Label.new()
	user_lbl.text = "Logged in: " + (("CIRCUIT\\" + disp_name) if Global.pc2_domain_joined else disp_name)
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
	start_btn.pressed.connect(_toggle_pc2_start_menu)
	root.add_child(start_btn)

func _toggle_pc2_start_menu() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	if pc2_start_menu and is_instance_valid(pc2_start_menu):
		pc2_start_menu.visible = not pc2_start_menu.visible
		return
		
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	pc2_start_menu = PanelContainer.new()
	pc2_start_menu.anchor_left = 0.0
	pc2_start_menu.anchor_top = 1.0
	pc2_start_menu.anchor_right = 0.0
	pc2_start_menu.anchor_bottom = 1.0
	pc2_start_menu.offset_left = 10.0
	pc2_start_menu.offset_top = -320.0
	pc2_start_menu.offset_right = 220.0
	pc2_start_menu.offset_bottom = -50.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.16, 0.96)
	style.border_color = Color(0.3, 0.35, 0.45, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	pc2_start_menu.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	
	var header_lbl = Label.new()
	header_lbl.text = "WayOS - PC_2"
	header_lbl.add_theme_font_size_override("font_size", 14)
	header_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(header_lbl)
	
	var separator = ColorRect.new()
	separator.custom_minimum_size = Vector2(0, 1)
	separator.color = Color(0.3, 0.35, 0.45)
	vbox.add_child(separator)
	
	var ncpa_btn = Button.new()
	ncpa_btn.text = "🖧 Network Connections (ncpa.cpl)"
	ncpa_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	ncpa_btn.flat = true
	ncpa_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	ncpa_btn.pressed.connect(func():
		pc2_start_menu.visible = false
		_open_pc2_ncpa_window()
	)
	vbox.add_child(ncpa_btn)
	
	var sysdm_btn = Button.new()
	sysdm_btn.text = "🖥 System Properties (sysdm.cpl)"
	sysdm_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	sysdm_btn.flat = true
	sysdm_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	sysdm_btn.pressed.connect(func():
		pc2_start_menu.visible = false
		_open_pc2_sysdm_window()
	)
	vbox.add_child(sysdm_btn)
	
	var cmd_btn = Button.new()
	cmd_btn.text = "⬛ Command Prompt (cmd.exe)"
	cmd_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	cmd_btn.flat = true
	cmd_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	cmd_btn.pressed.connect(func():
		pc2_start_menu.visible = false
		_open_pc2_cmd_window()
	)
	vbox.add_child(cmd_btn)
	
	var run_btn = Button.new()
	run_btn.text = "▶ Run..."
	run_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	run_btn.flat = true
	run_btn.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
	run_btn.pressed.connect(func():
		pc2_start_menu.visible = false
		_open_pc2_run_dialog()
	)
	vbox.add_child(run_btn)
	
	pc2_start_menu.add_child(vbox)
	root.add_child(pc2_start_menu)

func _is_pc2_network_connected() -> bool:
	return server_switch_power_on and (inserted_switch_pc2 and connected_pc2_side) and pc1_power_on

# --- PC_2 NCPA Window ---
func _open_pc2_ncpa_window() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	if pc2_ncpa_window and is_instance_valid(pc2_ncpa_window):
		pc2_ncpa_window.visible = true
		root.move_child(pc2_ncpa_window, root.get_child_count() - 1)
		_refresh_pc2_ncpa_status()
		return
		
	pc2_ncpa_window = PanelContainer.new()
	pc2_ncpa_window.name = "PC2NCPAWindow"
	pc2_ncpa_window.anchor_left = 0.5
	pc2_ncpa_window.anchor_top = 0.5
	pc2_ncpa_window.anchor_right = 0.5
	pc2_ncpa_window.anchor_bottom = 0.5
	pc2_ncpa_window.offset_left = -280.0
	pc2_ncpa_window.offset_top = -180.0
	pc2_ncpa_window.offset_right = 280.0
	pc2_ncpa_window.offset_bottom = 180.0
	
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
	pc2_ncpa_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc2_ncpa_window.add_child(vbox)
	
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
	title_lbl.text = "Network Connections - PC_2"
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
	close_btn.pressed.connect(func(): pc2_ncpa_window.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc2_ncpa_window)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var card = PanelContainer.new()
	var card_style = StyleBoxFlat.new()
	card_style.bg_color = Color(1, 1, 1, 0.95)
	card_style.border_color = Color(0.7, 0.75, 0.85)
	card_style.border_width_left = 1
	card_style.border_width_top = 1
	card_style.border_width_right = 1
	card_style.border_width_bottom = 1
	card_style.set_corner_radius_all(6)
	card_style.content_margin_left = 12
	card_style.content_margin_top = 12
	card_style.content_margin_right = 12
	card_style.content_margin_bottom = 12
	card.add_theme_stylebox_override("panel", card_style)
	
	var card_vbox = VBoxContainer.new()
	card_vbox.name = "PC2NCPACardVBox"
	card_vbox.add_theme_constant_override("separation", 6)
	card.add_child(card_vbox)
	body_margin.add_child(card)
	vbox.add_child(body_margin)
	
	root.add_child(pc2_ncpa_window)
	_refresh_pc2_ncpa_status()

func _refresh_pc2_ncpa_status() -> void:
	if not pc2_ncpa_window or not is_instance_valid(pc2_ncpa_window):
		return
	var card_vbox = pc2_ncpa_window.find_child("PC2NCPACardVBox", true, false) as VBoxContainer
	if not card_vbox:
		return
		
	for child in card_vbox.get_children(): child.queue_free()
	
	var is_conn = _is_pc2_network_connected()
	
	var eth_hdr = Label.new()
	eth_hdr.text = "🖧 Ethernet Adapter"
	eth_hdr.add_theme_font_size_override("font_size", 14)
	eth_hdr.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	card_vbox.add_child(eth_hdr)
	
	var st_lbl = Label.new()
	if is_conn:
		if Global.pc2_ip != "":
			st_lbl.text = "Status: Enabled | Connected\nIPv4: " + Global.pc2_ip + " (DHCP Granted)\nDNS: " + (Global.pc2_dns if Global.pc2_dns != "" else "192.168.2.2")
			st_lbl.add_theme_color_override("font_color", Color(0.1, 0.6, 0.2))
		else:
			st_lbl.text = "Status: Enabled | Unconfigured (Obtain IP automatically)"
			st_lbl.add_theme_color_override("font_color", Color(0.2, 0.4, 0.7))
	else:
		st_lbl.text = "Status: Network cable unplugged ❌\nPlease connect PC_2 to the Server Switch using an RJ45 cable."
		st_lbl.add_theme_color_override("font_color", Color(0.85, 0.2, 0.2))
	st_lbl.add_theme_font_size_override("font_size", 12)
	card_vbox.add_child(st_lbl)
	
	var props_btn = Button.new()
	props_btn.text = "Properties"
	props_btn.custom_minimum_size = Vector2(90, 28)
	props_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	props_btn.pressed.connect(_open_pc2_ipv4_props_dialog)
	card_vbox.add_child(props_btn)

# --- PC_2 IPv4 Properties Dialog ---
func _open_pc2_ipv4_props_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var dialog = PanelContainer.new()
	dialog.name = "PC2IPv4PropsDialog"
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -230.0
	dialog.offset_top = -160.0
	dialog.offset_right = 230.0
	dialog.offset_bottom = 160.0
	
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
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dialog.add_child(vbox)
	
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
	title_lbl.text = "Internet Protocol Version 4 (TCP/IPv4) Properties"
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
	close_btn.pressed.connect(func(): dialog.queue_free())
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	
	var r_ip = CheckBox.new()
	r_ip.text = "Obtain an IP address automatically"
	r_ip.button_pressed = true
	r_ip.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	r_ip.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
	r_ip.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(r_ip)
	
	var r_dns = CheckBox.new()
	r_dns.text = "Use the following DNS server addresses:"
	r_dns.button_pressed = true
	r_dns.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	r_dns.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
	r_dns.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(r_dns)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	
	var dns_lbl = Label.new()
	dns_lbl.text = "Preferred DNS server:"
	dns_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	grid.add_child(dns_lbl)
	
	var dns_edit = LineEdit.new()
	dns_edit.text = "" # Blank by default when 'Obtain an IP address automatically' is selected
	dns_edit.placeholder_text = "192.168.2.2"
	dns_edit.custom_minimum_size = Vector2(130, 26)
	_style_input_field(dns_edit)
	grid.add_child(dns_edit)
	body_vbox.add_child(grid)
	
	var b_spacer = Control.new()
	b_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(b_spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		if not _is_pc2_network_connected():
			_show_pc1_toast("Network cable is unplugged. Please connect PC_2 to the Server Switch.")
			dialog.queue_free()
			_refresh_pc2_ncpa_status()
			return
			
		Global.pc2_dns = dns_edit.text.strip_edges()
		Global.pc2_dhcp_enabled = true
		
		if Global.pc1_dhcp_scopes.size() > 0:
			Global.pc2_ip = "192.168.2.10"
			_show_pc1_toast("DHCP Verification Successful. Assigned IP: 192.168.2.10 from Server 192.168.2.2")
		else:
			_show_pc1_toast("DHCP server did not respond on 192.168.2.2. Verify DHCP server on PC_1.")
			
		dialog.queue_free()
		_refresh_pc2_ncpa_status()
	)
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.queue_free())
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	root.add_child(dialog)

# --- PC_2 System Properties (sysdm.cpl) & Domain Join ---
func _open_pc2_sysdm_window() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	if pc2_sysdm_window and is_instance_valid(pc2_sysdm_window):
		pc2_sysdm_window.visible = true
		root.move_child(pc2_sysdm_window, root.get_child_count() - 1)
		_refresh_pc2_sysdm_status()
		return
		
	pc2_sysdm_window = PanelContainer.new()
	pc2_sysdm_window.name = "PC2SysdmWindow"
	pc2_sysdm_window.anchor_left = 0.5
	pc2_sysdm_window.anchor_top = 0.5
	pc2_sysdm_window.anchor_right = 0.5
	pc2_sysdm_window.anchor_bottom = 0.5
	pc2_sysdm_window.offset_left = -220.0
	pc2_sysdm_window.offset_top = -160.0
	pc2_sysdm_window.offset_right = 220.0
	pc2_sysdm_window.offset_bottom = 160.0
	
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
	pc2_sysdm_window.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc2_sysdm_window.add_child(vbox)
	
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
	title_lbl.text = "System Properties - PC_2"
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
	close_btn.pressed.connect(func(): pc2_sysdm_window.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc2_sysdm_window)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.name = "SysdmBodyVBox"
	body_vbox.add_theme_constant_override("separation", 10)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	
	root.add_child(pc2_sysdm_window)
	_refresh_pc2_sysdm_status()

func _refresh_pc2_sysdm_status() -> void:
	if not pc2_sysdm_window or not is_instance_valid(pc2_sysdm_window):
		return
	var body_vbox = pc2_sysdm_window.find_child("SysdmBodyVBox", true, false) as VBoxContainer
	if not body_vbox:
		return
		
	for child in body_vbox.get_children(): child.queue_free()
	
	var info_lbl = Label.new()
	info_lbl.text = "Computer Name: PC_2\nFull computer name: " + ("PC_2.circuit.local" if Global.pc2_domain_joined else "PC_2") + "\n" + ("Domain: circuit.local" if Global.pc2_domain_joined else "Workgroup: WORKGROUP")
	info_lbl.add_theme_font_size_override("font_size", 12)
	info_lbl.add_theme_color_override("font_color", Color(0.15, 0.15, 0.15))
	body_vbox.add_child(info_lbl)
	
	var note_lbl = Label.new()
	note_lbl.text = "To rename this computer or change its domain or workgroup, click Change."
	note_lbl.add_theme_font_size_override("font_size", 11)
	note_lbl.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
	body_vbox.add_child(note_lbl)
	
	var b_spacer = Control.new()
	b_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(b_spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	
	var change_btn = Button.new()
	change_btn.text = "Change..."
	change_btn.custom_minimum_size = Vector2(90, 28)
	change_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	change_btn.pressed.connect(_open_pc2_domain_change_dialog)
	btn_hbox.add_child(change_btn)
	body_vbox.add_child(btn_hbox)

func _open_pc2_domain_change_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var dialog = PanelContainer.new()
	dialog.name = "PC2DomainChangeDialog"
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -220.0
	dialog.offset_top = -150.0
	dialog.offset_right = 220.0
	dialog.offset_bottom = 150.0
	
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
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dialog.add_child(vbox)
	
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
	title_lbl.text = "Computer Name / Domain Changes"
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
	close_btn.pressed.connect(func(): dialog.queue_free())
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 10)
	
	var cn_lbl = Label.new()
	cn_lbl.text = "Computer name: PC_2"
	cn_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(cn_lbl)
	
	var m_lbl = Label.new()
	m_lbl.text = "Member of:"
	m_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(m_lbl)
	
	var dom_chk = CheckBox.new()
	dom_chk.text = "Domain:"
	dom_chk.button_pressed = true
	dom_chk.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	dom_chk.add_theme_color_override("font_pressed_color", Color(0.1, 0.1, 0.1))
	dom_chk.add_theme_color_override("font_hover_color", Color(0.1, 0.1, 0.1))
	body_vbox.add_child(dom_chk)
	
	var dom_edit = LineEdit.new()
	if Global.active_simulator_quest == 35 or ("is_coc3_5" in self and self.get("is_coc3_5")):
		dom_edit.text = ""
		dom_edit.placeholder_text = "circuit.local"
	else:
		dom_edit.text = "circuit.local"
	dom_edit.custom_minimum_size = Vector2(180, 26)
	body_vbox.add_child(dom_edit)
	
	var b_spacer = Control.new()
	b_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(b_spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		if not _is_pc2_network_connected():
			_show_pc1_toast("An Active Directory Domain Controller for 'circuit.local' could not be contacted. Network cable is unplugged or Server Switch is turned off.")
			dialog.queue_free()
			return
			
		if not Global.pc1_domain_controller_promoted:
			_show_pc1_toast("Domain 'circuit.local' could not be found. Promote PC_1 to a Domain Controller first.")
			dialog.queue_free()
			return
			
		var target_domain = dom_edit.text.strip_edges()
		if target_domain.to_lower() == "circuit.local":
			dialog.queue_free()
			if has_method("_check_coc3_5_task3_hook"):
				call("_check_coc3_5_task3_hook", target_domain)
			_open_pc2_sec_auth_dialog()
		else:
			_show_pc1_toast("Domain '" + target_domain + "' could not be found.")
	)
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.queue_free())
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	root.add_child(dialog)

func _open_pc2_sec_auth_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var dialog = PanelContainer.new()
	dialog.name = "PC2SecAuthDialog"
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -210.0
	dialog.offset_top = -140.0
	dialog.offset_right = 210.0
	dialog.offset_bottom = 140.0
	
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
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dialog.add_child(vbox)
	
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
	title_lbl.text = "Windows Security - Enter Network Credentials"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	title_lbl.add_theme_font_size_override("font_size", 12)
	tb_hbox.add_child(title_lbl)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 14)
	body_margin.add_theme_constant_override("margin_right", 14)
	body_margin.add_theme_constant_override("margin_top", 14)
	body_margin.add_theme_constant_override("margin_bottom", 14)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var body_vbox = VBoxContainer.new()
	body_vbox.add_theme_constant_override("separation", 8)
	
	var info_lbl = Label.new()
	info_lbl.text = "Enter credentials to join domain circuit.local"
	info_lbl.add_theme_font_size_override("font_size", 11)
	info_lbl.add_theme_color_override("font_color", Color(0.3, 0.3, 0.3))
	body_vbox.add_child(info_lbl)
	
	var grid = GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 6)
	
	var u_lbl = Label.new()
	u_lbl.text = "User name:"
	u_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	grid.add_child(u_lbl)
	var u_edit = LineEdit.new()
	u_edit.text = "" # Blank by default - Force manual input
	u_edit.placeholder_text = "student1 or Administrator"
	u_edit.custom_minimum_size = Vector2(160, 26)
	_style_input_field(u_edit)
	grid.add_child(u_edit)
	
	var p_lbl = Label.new()
	p_lbl.text = "Password:"
	p_lbl.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	grid.add_child(p_lbl)
	var p_edit = LineEdit.new()
	p_edit.secret = true
	p_edit.text = "" # Blank by default - Force manual input
	p_edit.placeholder_text = "P@ssword123"
	p_edit.custom_minimum_size = Vector2(160, 26)
	_style_input_field(p_edit)
	grid.add_child(p_edit)
	body_vbox.add_child(grid)
	
	var b_spacer = Control.new()
	b_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_vbox.add_child(b_spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	btn_hbox.add_theme_constant_override("separation", 8)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		var username = u_edit.text.strip_edges()
		var password = p_edit.text
		var un = username.to_lower()
		var valid_user = false
		
		if (un == "administrator" or un == "circuit\\administrator" or un == "admin") and (password == "Password123" or password == "P@ssword123"):
			valid_user = true
		elif Global.active_simulator_quest != 35:
			for u in Global.pc1_ad_users:
				var u_logon = u.get("logon", "").to_lower()
				var u_name = u.get("name", "").to_lower()
				var u_pass = u.get("password", "")
				if (un == u_logon or un == u_name) and (u_pass == "" or password == u_pass):
					valid_user = true
					break
				
		if valid_user:
			dialog.queue_free()
			if has_method("_check_coc3_5_task4_hook"):
				call("_check_coc3_5_task4_hook", username, password)
			_show_pc2_welcome_and_restart_prompt()
		else:
			_show_pc1_toast("Access denied: Domain Administrator credentials required (Administrator / Password123).")
	)
	btn_hbox.add_child(ok_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	cancel_btn.custom_minimum_size = Vector2(75, 28)
	cancel_btn.pressed.connect(func(): dialog.queue_free())
	btn_hbox.add_child(cancel_btn)
	
	body_vbox.add_child(btn_hbox)
	body_margin.add_child(body_vbox)
	vbox.add_child(body_margin)
	root.add_child(dialog)

func _show_pc2_welcome_and_restart_prompt() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var alert = PanelContainer.new()
	alert.anchor_left = 0.5
	alert.anchor_top = 0.5
	alert.anchor_right = 0.5
	alert.anchor_bottom = 0.5
	alert.offset_left = -180.0
	alert.offset_top = -90.0
	alert.offset_right = 180.0
	alert.offset_bottom = 90.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.shadow_size = 10
	alert.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	
	var title = Label.new()
	title.text = "Computer Name / Domain Changes"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(title)
	
	var msg = Label.new()
	msg.text = "Welcome to the circuit.local domain."
	msg.add_theme_font_size_override("font_size", 13)
	msg.add_theme_color_override("font_color", Color(0.1, 0.6, 0.2))
	vbox.add_child(msg)
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(75, 28)
	ok_btn.pressed.connect(func():
		alert.queue_free()
		_show_pc2_restart_required_prompt()
	)
	vbox.add_child(ok_btn)
	alert.add_child(vbox)
	root.add_child(alert)

func _show_pc2_restart_required_prompt() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var dialog = PanelContainer.new()
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -210.0
	dialog.offset_top = -80.0
	dialog.offset_right = 210.0
	dialog.offset_bottom = 80.0
	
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
	style.content_margin_left = 14
	style.content_margin_top = 14
	style.content_margin_right = 14
	style.content_margin_bottom = 14
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	
	var msg = Label.new()
	msg.text = "You must restart your computer to apply these changes."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 13)
	msg.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	vbox.add_child(msg)
	
	var spacer = Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 15)
	
	var restart_btn = Button.new()
	restart_btn.text = "Restart Now"
	restart_btn.custom_minimum_size = Vector2(110, 32)
	restart_btn.pressed.connect(func():
		dialog.queue_free()
		if pc2_sysdm_window and is_instance_valid(pc2_sysdm_window):
			pc2_sysdm_window.queue_free()
			pc2_sysdm_window = null
		_trigger_pc2_domain_restart_sequence()
	)
	btn_hbox.add_child(restart_btn)
	
	var later_btn = Button.new()
	later_btn.text = "Restart Later"
	later_btn.custom_minimum_size = Vector2(110, 32)
	later_btn.pressed.connect(func(): dialog.queue_free())
	btn_hbox.add_child(later_btn)
	
	vbox.add_child(btn_hbox)
	dialog.add_child(vbox)
	root.add_child(dialog)

func _trigger_pc2_domain_restart_sequence() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	# Clean up any open windows on PC_2 automatically
	if pc2_sysdm_window and is_instance_valid(pc2_sysdm_window):
		pc2_sysdm_window.queue_free()
		pc2_sysdm_window = null
	if pc2_ncpa_window and is_instance_valid(pc2_ncpa_window):
		pc2_ncpa_window.queue_free()
		pc2_ncpa_window = null
	if pc2_run_dialog and is_instance_valid(pc2_run_dialog):
		pc2_run_dialog.queue_free()
		pc2_run_dialog = null
	if pc2_start_menu and is_instance_valid(pc2_start_menu):
		pc2_start_menu.queue_free()
		pc2_start_menu = null
		
	var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
	var spinner_label = root.get_node_or_null("LoadingSpinner") as Label
	var welcome_box = root.get_node_or_null("WelcomeBox")
	if welcome_box:
		welcome_box.visible = false
		
	# Step 1: Immediately show pure black screen
	var black_overlay = ColorRect.new()
	black_overlay.color = Color(0, 0, 0, 1)
	black_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(black_overlay)
	
	await get_tree().create_timer(1.0).timeout
	if not is_instance_valid(pc2_monitor_overlay):
		return
		
	# Step 2: BOOT SCREEN for 3 seconds with bottom-center spinner
	pc2_screen_stage = PC2ScreenStage.BOOT
	var boot_tex = load("res://assets/Screens/BOOT SCREEN.png") as Texture2D
	if screen_tex_rect:
		screen_tex_rect.texture = boot_tex
	_apply_screen_texture_to_pc2_3d(boot_tex)
	if is_instance_valid(black_overlay):
		black_overlay.queue_free()
		
	if spinner_label:
		spinner_label.visible = true
		_animate_pc2_loading_spinner(spinner_label)
		
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(pc2_monitor_overlay):
		return
		
	# Step 3: LOADING SCREEN for 3 seconds with bottom-center spinner
	pc2_screen_stage = PC2ScreenStage.LOADING
	var loading_tex = load("res://assets/Screens/LOADING SCREEN.png") as Texture2D
	if not loading_tex:
		loading_tex = load("res://assets/Screens/Server_Loading_Screen.png") as Texture2D
	if screen_tex_rect:
		screen_tex_rect.texture = loading_tex
	_apply_screen_texture_to_pc2_3d(loading_tex)
	
	await get_tree().create_timer(3.0).timeout
	if not is_instance_valid(pc2_monitor_overlay):
		return
		
	# Step 4: Open Domain User Login screen
	if spinner_label:
		spinner_label.visible = false
		
	Global.pc2_domain_joined = true
	_open_pc2_domain_login_screen()

func _open_pc2_domain_login_screen() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	var screen_tex_rect = root.get_node_or_null("ScreenTexture") as TextureRect
	var welcome_tex = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	if screen_tex_rect:
		screen_tex_rect.texture = welcome_tex
	_apply_screen_texture_to_pc2_3d(welcome_tex)
	
	var login_panel = PanelContainer.new()
	login_panel.name = "PC2DomainLoginPanel"
	login_panel.anchor_left = 0.5
	login_panel.anchor_top = 0.5
	login_panel.anchor_right = 0.5
	login_panel.anchor_bottom = 0.5
	login_panel.offset_left = -160.0
	login_panel.offset_top = 30.0
	login_panel.offset_right = 160.0
	login_panel.offset_bottom = 260.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.12, 0.16, 0.95)
	style.border_color = Color(0.3, 0.45, 0.7, 0.5)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	style.content_margin_left = 14
	style.content_margin_top = 14
	style.content_margin_right = 14
	style.content_margin_bottom = 14
	login_panel.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	
	var u_lbl = Label.new()
	u_lbl.text = "Other user"
	u_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	u_lbl.add_theme_font_size_override("font_size", 18)
	u_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(u_lbl)
	
	var un_edit = LineEdit.new()
	un_edit.text = "" # Blank by default - Force manual entry
	un_edit.placeholder_text = "User name (e.g. student1)"
	_style_input_field(un_edit)
	vbox.add_child(un_edit)
	
	var pw_edit = LineEdit.new()
	pw_edit.secret = true
	pw_edit.text = "" # Blank by default - Force manual entry
	pw_edit.placeholder_text = "Password"
	_style_input_field(pw_edit)
	vbox.add_child(pw_edit)
	
	var signin_lbl = Label.new()
	signin_lbl.text = "Sign in to: CIRCUIT"
	signin_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	signin_lbl.add_theme_font_size_override("font_size", 11)
	signin_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
	vbox.add_child(signin_lbl)
	
	var submit_login = func():
		var un = un_edit.text.strip_edges()
		var pw = pw_edit.text
		var clean_un = un.to_lower()

		if Global.active_simulator_quest == 35:
			if clean_un == "administrator" or clean_un == "circuit\\administrator" or clean_un == "admin":
				_show_pc1_toast("Please log in as domain user: student1")
				return
			if (clean_un == "student1" or clean_un == "circuit\\student1" or clean_un == "student") and (pw == "Password123" or pw == "P@ssword123"):
				Global.pc2_logged_in_user = un
				login_panel.queue_free()
				_advance_pc2_screen_to_main()
				if has_method("_check_coc3_5_task5_hook"):
					call("_check_coc3_5_task5_hook", un, pw)
			else:
				_show_pc1_toast("Access denied: Enter student1 and Password123.")
		else:
			var valid_user = false
			for u in Global.pc1_ad_users:
				var u_logon = u.get("logon", "").to_lower()
				var u_name = u.get("name", "").to_lower()
				var u_pass = u.get("password", "")
				if (clean_un == u_logon or clean_un == u_name):
					if u_pass == "" or pw == u_pass or pw == "P@ssword123":
						valid_user = true
						break
			if not valid_user and (clean_un == "student1" or clean_un == "administrator" or clean_un == "admin") and (pw == "P@ssword123" or pw != ""):
				valid_user = true

			if valid_user:
				Global.pc2_logged_in_user = un
				login_panel.queue_free()
				_advance_pc2_screen_to_main()
				if has_method("_check_coc3_5_task5_hook"):
					call("_check_coc3_5_task5_hook", un, pw)
			else:
				_show_pc1_toast("Invalid credentials.")
			
	un_edit.text_submitted.connect(func(_t): submit_login.call())
	pw_edit.text_submitted.connect(func(_t): submit_login.call())
	
	var login_btn = Button.new()
	login_btn.text = "Sign In"
	login_btn.custom_minimum_size = Vector2(0, 30)
	login_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	login_btn.pressed.connect(submit_login)
	vbox.add_child(login_btn)
	
	login_panel.add_child(vbox)
	root.add_child(login_panel)

# --- PC_2 Run Dialog ---
func _open_pc2_run_dialog() -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay):
		return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root:
		return
		
	if pc2_run_dialog and is_instance_valid(pc2_run_dialog):
		pc2_run_dialog.visible = true
		root.move_child(pc2_run_dialog, root.get_child_count() - 1)
		return
		
	pc2_run_dialog = PanelContainer.new()
	pc2_run_dialog.name = "PC2RunDialog"
	pc2_run_dialog.anchor_left = 0.0
	pc2_run_dialog.anchor_top = 1.0
	pc2_run_dialog.anchor_right = 0.0
	pc2_run_dialog.anchor_bottom = 1.0
	pc2_run_dialog.offset_left = 10.0
	pc2_run_dialog.offset_top = -210.0
	pc2_run_dialog.offset_right = 320.0
	pc2_run_dialog.offset_bottom = -50.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.98, 0.99)
	style.border_color = Color(0.2, 0.25, 0.35, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	pc2_run_dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	pc2_run_dialog.add_child(vbox)
	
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
	title_lbl.text = "Run"
	title_lbl.add_theme_color_override("font_color", Color(1, 1, 1))
	tb_hbox.add_child(title_lbl)
	
	var spacer = Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tb_hbox.add_child(spacer)
	
	var close_btn = Button.new()
	close_btn.text = " ✕ "
	close_btn.flat = true
	close_btn.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	close_btn.pressed.connect(func(): pc2_run_dialog.visible = false)
	tb_hbox.add_child(close_btn)
	
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, pc2_run_dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 12)
	body_margin.add_theme_constant_override("margin_right", 12)
	body_margin.add_theme_constant_override("margin_top", 10)
	body_margin.add_theme_constant_override("margin_bottom", 10)
	
	var b_vbox = VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 8)
	
	var prompt_lbl = Label.new()
	prompt_lbl.text = "Type the name of a program or document:"
	prompt_lbl.add_theme_font_size_override("font_size", 11)
	prompt_lbl.add_theme_color_override("font_color", Color(0.2, 0.2, 0.2))
	b_vbox.add_child(prompt_lbl)
	
	var line_edit = LineEdit.new()
	line_edit.placeholder_text = "ncpa.cpl or sysdm.cpl"
	b_vbox.add_child(line_edit)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_END
	
	var ok_btn = Button.new()
	ok_btn.text = "OK"
	ok_btn.custom_minimum_size = Vector2(65, 26)
	ok_btn.pressed.connect(func():
		pc2_run_dialog.visible = false
		var cmd = line_edit.text.strip_edges().to_lower()
		if cmd == "ncpa.cpl":
			_open_pc2_ncpa_window()
		elif cmd == "sysdm.cpl":
			_open_pc2_sysdm_window()
		elif cmd == "cmd" or cmd == "cmd.exe":
			_open_pc2_cmd_window()
		else:
			_show_pc1_toast("Command not recognized: " + cmd)
	)
	btn_hbox.add_child(ok_btn)
	b_vbox.add_child(btn_hbox)
	body_margin.add_child(b_vbox)
	vbox.add_child(body_margin)
	root.add_child(pc2_run_dialog)

# --- TOUCH LONG PRESS HELPER ---
func _setup_touch_long_press(target_node: Control, callback: Callable) -> void:
	target_node.set_meta("has_long_press", true)      # the phone-wide long press (MobileTuner) leaves it alone
	var press_state = {"active": false}
	target_node.gui_input.connect(func(event: InputEvent):
		if event is InputEventScreenTouch:
			if event.pressed:
				press_state["active"] = true
				var t = get_tree().create_timer(0.5)
				await t.timeout
				if press_state["active"]:
					press_state["active"] = false
					callback.call()
			else:
				press_state["active"] = false
		elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			callback.call()
	)

func _open_aduc_folder_context_menu(folder_name: String, target_btn: Control) -> void:
	if not pc1_aduc_window or not is_instance_valid(pc1_aduc_window):
		return
	var root = pc1_aduc_window
	var old_menu = root.get_node_or_null("ADUCContextMenu")
	if old_menu:
		old_menu.queue_free()
		
	var menu = PanelContainer.new()
	menu.name = "ADUCContextMenu"
	menu.top_level = true
	menu.custom_minimum_size = Vector2(160, 70)
	menu.global_position = target_btn.global_position + Vector2(25, 20)
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(1.0, 1.0, 1.0, 1.0)
	style.border_color = Color(0.4, 0.45, 0.55, 1.0)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(4)
	style.shadow_size = 10
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.content_margin_left = 6
	style.content_margin_top = 6
	style.content_margin_right = 6
	style.content_margin_bottom = 6
	menu.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 4)
	
	if folder_name == "Users":
		var new_user_btn = Button.new()
		new_user_btn.text = " 📁 New  ➔  👤 User "
		new_user_btn.flat = true
		new_user_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		new_user_btn.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
		new_user_btn.add_theme_font_size_override("font_size", 12)
		new_user_btn.pressed.connect(func():
			menu.queue_free()
			_open_pc1_new_user_wizard()
		)
		vbox.add_child(new_user_btn)
		
	var props_btn = Button.new()
	props_btn.text = " ⚙ Properties "
	props_btn.flat = true
	props_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	props_btn.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))
	props_btn.add_theme_font_size_override("font_size", 12)
	props_btn.pressed.connect(func():
		menu.queue_free()
		_show_pc1_toast("Properties for " + folder_name + " - Option not needed for assessment.")
	)
	vbox.add_child(props_btn)
	
	menu.add_child(vbox)
	root.add_child(menu)

# --- UI STYLING HELPERS (1px Border Outlines & Contrast) ---
func _style_action_button(btn: Button, active: bool = true) -> void:
	if not btn: return
	var sb = StyleBoxFlat.new()
	sb.set_corner_radius_all(4)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	
	if active and not btn.disabled:
		sb.bg_color = Color(0.0, 0.47, 0.83, 1.0) # Vibrant Windows Blue #0078D4
		sb.border_color = Color(0.0, 0.35, 0.62, 1.0) # #005A9E
		btn.add_theme_color_override("font_color", Color(1, 1, 1))
	else:
		sb.bg_color = Color(0.8, 0.8, 0.8, 1.0) # Muted Gray #CCCCCC
		sb.border_color = Color(0.66, 0.66, 0.66, 1.0) # #AAAAAA
		btn.add_theme_color_override("font_color", Color(0.4, 0.4, 0.4))
		
	btn.add_theme_stylebox_override("normal", sb)
	
	# Hover & Focus Style
	var sb_hover = sb.duplicate() as StyleBoxFlat
	if active and not btn.disabled:
		sb_hover.bg_color = Color(0.06, 0.43, 0.745, 1.0) # #106EBE
	btn.add_theme_stylebox_override("hover", sb_hover)
	btn.add_theme_stylebox_override("focus", sb_hover)

func _style_input_field(line_edit: LineEdit) -> void:
	if not line_edit: return
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(1.0, 1.0, 1.0, 0.98)
	sb.border_color = Color(0.54, 0.53, 0.52, 1.0) # #8A8886 1px solid border
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.set_corner_radius_all(3)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	line_edit.add_theme_stylebox_override("normal", sb)
	
	var sb_focus = sb.duplicate() as StyleBoxFlat
	sb_focus.border_color = Color(0.0, 0.47, 0.83, 1.0) # Vibrant Blue highlight on focus
	sb_focus.border_width_left = 2
	sb_focus.border_width_top = 2
	sb_focus.border_width_right = 2
	sb_focus.border_width_bottom = 2
	line_edit.add_theme_stylebox_override("focus", sb_focus)
	line_edit.add_theme_color_override("font_color", Color(0.1, 0.1, 0.1))

# --- TASK CHECKLIST TRACKER ---
func _setup_task_checklist_ui(root: Control) -> void:
	if not root:
		return
	if root.has_node("ChecklistButton"):
		return
		
	var btn = Button.new()
	btn.name = "ChecklistButton"
	btn.text = "📋 Task Checklist"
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
	root.add_child(btn)

func _toggle_task_checklist_overlay(root: Control) -> void:
	var existing = root.get_node_or_null("ChecklistOverlayPanel")
	if existing:
		if existing.visible:
			var tw_close = root.create_tween().set_parallel(true)
			tw_close.tween_property(existing, "modulate:a", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
			tw_close.tween_property(existing, "scale:y", 0.0, 0.2).set_trans(Tween.TRANS_SINE)
			await tw_close.finished
			existing.visible = false
		else:
			existing.visible = true
			existing.modulate.a = 0.0
			existing.scale = Vector2(1, 0)
			_refresh_checklist_items(existing)
			var tw_open = root.create_tween().set_parallel(true)
			tw_open.tween_property(existing, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
			tw_open.tween_property(existing, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
		return
		
	var panel = PanelContainer.new()
	panel.name = "ChecklistOverlayPanel"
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
	style.bg_color = Color(0.035, 0.07, 0.16, 0.96)
	style.border_color = Color(0.3, 0.45, 0.7, 0.5)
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
	_refresh_checklist_items(panel)
	
	var tw_init = root.create_tween().set_parallel(true)
	tw_init.tween_property(panel, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)
	tw_init.tween_property(panel, "scale:y", 1.0, 0.2).set_trans(Tween.TRANS_SINE)

func _refresh_checklist_items(panel: PanelContainer) -> void:
	var vbox = panel.get_node_or_null("ChecklistVBox") as VBoxContainer
	if not vbox: return
	for c in vbox.get_children(): c.queue_free()
	
	var hdr = Label.new()
	hdr.text = "🎯 Practical Assessment Tasks"
	hdr.add_theme_font_size_override("font_size", 13)
	hdr.add_theme_color_override("font_color", Color(1, 1, 1))
	vbox.add_child(hdr)
	
	var tasks = [
		{"desc": "Set PC_1 Static IP (192.168.2.2)", "done": Global.pc1_network_configured},
		{"desc": "Promote Domain Controller (circuit.local)", "done": Global.pc1_domain_controller_promoted},
		{"desc": "Create Domain User (student1)", "done": Global.pc1_ad_users.size() > 0},
		{"desc": "Configure & Activate DHCP Scope", "done": Global.pc1_dhcp_scopes.size() > 0},
		{"desc": "Join PC_2 to Domain & Test Login", "done": Global.pc2_domain_joined},
		{"desc": "PC_2 Network Verification (ipconfig & ping)", "done": Global.pc2_cmd_verified}
	]
	
	for t in tasks:
		var item_hbox = HBoxContainer.new()
		item_hbox.add_theme_constant_override("separation", 10)
		
		# Separate Checkbox Icon Box (30px x 30px)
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
		
		# Task Text Label with 40px Left Margin/Offset
		var lbl = Label.new()
		lbl.text = t["desc"]
		lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.add_theme_color_override("font_color", Color(0.4, 1.0, 0.6) if t["done"] else Color(0.85, 0.88, 0.92))
		item_hbox.add_child(lbl)
		
		vbox.add_child(item_hbox)

# --- COMMAND PROMPT (CMD) & VIRTUAL KEYBOARD ---
var pc2_ipconfig_done: bool = false
var pc2_ping_done: bool = false

func _open_pc1_cmd_window() -> void:
	var active_overlay = pc1_monitor_overlay if (pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay)) else pc2_monitor_overlay
	if not active_overlay or not is_instance_valid(active_overlay): return
	var root = active_overlay.get_node_or_null("PC1MonitorRoot")
	if not root: root = active_overlay.get_node_or_null("PC2MonitorRoot")
	if not root: return
	_open_cmd_terminal_overlay(root, "Command Prompt", "C:\\Windows\\system32>", func(cmd_str, output_rtl):
		_handle_pc1_cmd_command(cmd_str, output_rtl)
	)

func _open_pc2_cmd_window() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay): return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root: return
	_open_cmd_terminal_overlay(root, "Command Prompt - PC_2", "C:\\Users\\" + (Global.pc2_logged_in_user if Global.pc2_logged_in_user != "" else "Administrator") + ">", func(cmd_str, output_rtl):
		_handle_pc2_cmd_command(cmd_str, output_rtl)
	)

func _open_cmd_terminal_overlay(root: Control, title_text: String, prompt_str: String, command_handler: Callable) -> void:
	var existing = root.get_node_or_null("CMDWindowDialog")
	if existing:
		existing.visible = true
		root.move_child(existing, root.get_child_count() - 1)
		return
		
	var dialog = PanelContainer.new()
	dialog.name = "CMDWindowDialog"
	dialog.anchor_left = 0.5
	dialog.anchor_top = 0.5
	dialog.anchor_right = 0.5
	dialog.anchor_bottom = 0.5
	dialog.offset_left = -310.0
	dialog.offset_top = -260.0
	dialog.offset_right = 310.0
	dialog.offset_bottom = 260.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.05, 0.05, 0.05, 0.98)
	style.border_color = Color(0.2, 0.2, 0.2, 0.9)
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.set_corner_radius_all(6)
	dialog.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 0)
	dialog.add_child(vbox)
	
	var title_bar = PanelContainer.new()
	var tb_style = StyleBoxFlat.new()
	tb_style.bg_color = Color(0.15, 0.15, 0.18, 1.0)
	tb_style.content_margin_left = 10
	tb_style.content_margin_right = 8
	tb_style.content_margin_top = 6
	tb_style.content_margin_bottom = 6
	title_bar.add_theme_stylebox_override("panel", tb_style)
	
	var tb_hbox = HBoxContainer.new()
	var title_lbl = Label.new()
	title_lbl.text = title_text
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
	close_btn.pressed.connect(func(): dialog.visible = false)
	tb_hbox.add_child(close_btn)
	title_bar.add_child(tb_hbox)
	vbox.add_child(title_bar)
	_make_window_draggable(title_bar, dialog)
	
	var body_margin = MarginContainer.new()
	body_margin.add_theme_constant_override("margin_left", 8)
	body_margin.add_theme_constant_override("margin_right", 8)
	body_margin.add_theme_constant_override("margin_top", 8)
	body_margin.add_theme_constant_override("margin_bottom", 6)
	body_margin.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	var b_vbox = VBoxContainer.new()
	b_vbox.add_theme_constant_override("separation", 6)
	
	var rtl = RichTextLabel.new()
	rtl.scroll_following = true
	rtl.clip_contents = true
	rtl.fit_content = false
	rtl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rtl.add_theme_color_override("default_color", Color(0.9, 0.9, 0.9))
	rtl.add_theme_font_size_override("normal_font_size", 12)
	rtl.append_text("WayOS [Version 10.0.19045.3803]\n(c) WayOS. All rights reserved.\n\n")
	b_vbox.add_child(rtl)
	
	var input_hbox = HBoxContainer.new()
	var p_lbl = Label.new()
	p_lbl.text = prompt_str + " "
	p_lbl.add_theme_color_override("font_color", Color(0.9, 0.9, 0.9))
	p_lbl.add_theme_font_size_override("font_size", 12)
	input_hbox.add_child(p_lbl)
	
	var cmd_edit = LineEdit.new()
	cmd_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cmd_edit.custom_minimum_size = Vector2(0, 26)
	input_hbox.add_child(cmd_edit)
	b_vbox.add_child(input_hbox)
	
	# Mobile In-Game Virtual Keyboard (Compact at Bottom)
	var kbd_panel = PanelContainer.new()
	kbd_panel.name = "VirtualKeyboard"
	var kbd_style = StyleBoxFlat.new()
	kbd_style.bg_color = Color(0.1, 0.12, 0.15, 0.95)
	kbd_style.set_content_margin_all(4)
	kbd_panel.add_theme_stylebox_override("panel", kbd_style)
	
	var kbd_vbox = VBoxContainer.new()
	kbd_vbox.add_theme_constant_override("separation", 3)
	
	var is_c45 = get("is_coc4_5") if get("is_coc4_5") != null else false
	var row1_keys = ["ipconfig", "/renew", "/all", "ping", "192.168.1.1", "8.8.8.8"] if is_c45 else ["ipconfig", "/all", "ping", "circuit.local", "192.168.2.2", "192.168.2.1"]
	var r1_hbox = HBoxContainer.new()
	r1_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r1_hbox.add_theme_constant_override("separation", 4)
	for k in row1_keys:
		var kb = Button.new()
		kb.text = k
		kb.custom_minimum_size = Vector2(58, 28)
		kb.add_theme_font_size_override("font_size", 11)
		kb.add_theme_color_override("font_color", Color(1, 1, 1))
		kb.pressed.connect(func():
			cmd_edit.text += (" " if cmd_edit.text != "" and not cmd_edit.text.ends_with(" ") else "") + k
		)
		r1_hbox.add_child(kb)
	kbd_vbox.add_child(r1_hbox)
	
	var row2_keys = ["q","w","e","r","t","y","u","i","o","p","1","2","3","4","5"]
	var r2_hbox = HBoxContainer.new()
	r2_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r2_hbox.add_theme_constant_override("separation", 3)
	for k in row2_keys:
		var kb = Button.new()
		kb.text = k
		kb.custom_minimum_size = Vector2(24, 24)
		kb.add_theme_font_size_override("font_size", 11)
		kb.pressed.connect(func(): cmd_edit.text += k)
		r2_hbox.add_child(kb)
	kbd_vbox.add_child(r2_hbox)
	
	var row3_keys = ["a","s","d","f","g","h","j","k","l",".","/","-","6","7","8"]
	var r3_hbox = HBoxContainer.new()
	r3_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r3_hbox.add_theme_constant_override("separation", 3)
	for k in row3_keys:
		var kb = Button.new()
		kb.text = k
		kb.custom_minimum_size = Vector2(24, 24)
		kb.add_theme_font_size_override("font_size", 11)
		kb.pressed.connect(func(): cmd_edit.text += k)
		r3_hbox.add_child(kb)
	kbd_vbox.add_child(r3_hbox)
	
	var r4_hbox = HBoxContainer.new()
	r4_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	r4_hbox.add_theme_constant_override("separation", 4)
	
	var space_btn = Button.new()
	space_btn.text = "[ Space ]"
	space_btn.custom_minimum_size = Vector2(100, 24)
	space_btn.pressed.connect(func(): cmd_edit.text += " ")
	r4_hbox.add_child(space_btn)
	
	var back_btn = Button.new()
	back_btn.text = "⌫"
	back_btn.custom_minimum_size = Vector2(40, 24)
	back_btn.pressed.connect(func():
		if cmd_edit.text.length() > 0:
			cmd_edit.text = cmd_edit.text.left(cmd_edit.text.length() - 1)
	)
	r4_hbox.add_child(back_btn)
	
	var enter_btn = Button.new()
	enter_btn.text = "Enter ↵"
	enter_btn.custom_minimum_size = Vector2(60, 24)
	var submit_cmd = func():
		var input_text = cmd_edit.text.strip_edges()
		if input_text != "":
			rtl.append_text(prompt_str + " " + input_text + "\n")
			cmd_edit.text = ""
			command_handler.call(input_text, rtl)
	enter_btn.pressed.connect(submit_cmd)
	cmd_edit.text_submitted.connect(func(_t): submit_cmd.call())
	r4_hbox.add_child(enter_btn)
	
	kbd_vbox.add_child(r4_hbox)
	kbd_panel.add_child(kbd_vbox)
	b_vbox.add_child(kbd_panel)
	
	body_margin.add_child(b_vbox)
	vbox.add_child(body_margin)
	root.add_child(dialog)

func _handle_pc1_cmd_command(cmd_str: String, rtl: RichTextLabel) -> void:
	var c = cmd_str.to_lower()
	if c == "ipconfig" or c == "ipconfig /all" or c == "ipconfig/all":
		rtl.append_text("\nWindows IP Configuration\n\n   Host Name . . . . . . . . . . . . : PC_2\n   Primary Dns Suffix  . . . . . . . : circuit.local\n   Node Type . . . . . . . . . . . . : Hybrid\n   DHCP Enabled. . . . . . . . . . . : Yes\n   IPv4 Address. . . . . . . . . . . : 192.168.2.10(Preferred)\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.2.1\n   DHCP Server . . . . . . . . . . . : 192.168.2.2\n   DNS Servers . . . . . . . . . . . : 192.168.2.2\n\n")
		if has_method("_check_coc3_5_task2_hook"):
			call("_check_coc3_5_task2_hook")
	elif c.begins_with("ping"):
		rtl.append_text("\nPinging host...\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\n\nPing statistics for 192.168.2.2:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss)\n\n")
		if has_method("_check_coc3_1_task4_hook"):
			call("_check_coc3_1_task4_hook")
	else:
		rtl.append_text("'" + cmd_str + "' is not recognized as an internal or external command, operable program or batch file.\n\n")

func _handle_pc2_cmd_command(cmd_str: String, rtl: RichTextLabel) -> void:
	var c = cmd_str.to_lower()
	if c == "ipconfig" or c == "ipconfig /all" or c == "ipconfig/all":
		pc2_ipconfig_done = true
		if OS.has_feature("mobile") or Global.is_mobile:
			Input.vibrate_handheld(40)
		rtl.append_text("\nWindows IP Configuration\n\n   Host Name . . . . . . . . . . . . : PC_2\n   Primary Dns Suffix  . . . . . . . : circuit.local\n   Node Type . . . . . . . . . . . . : Hybrid\n   DHCP Enabled. . . . . . . . . . . : Yes\n   IPv4 Address. . . . . . . . . . . : 192.168.2.10(Preferred)\n   Subnet Mask . . . . . . . . . . . : 255.255.255.0\n   Default Gateway . . . . . . . . . : 192.168.2.1\n   DHCP Server . . . . . . . . . . . : 192.168.2.2\n   DNS Servers . . . . . . . . . . . : 192.168.2.2\n\n")
		if has_method("_check_coc3_5_task2_hook"):
			call("_check_coc3_5_task2_hook")
	elif c.begins_with("ping"):
		var target = c.replace("ping", "").strip_edges()
		if target == "": target = "circuit.local"
		if (target == "circuit.local" or target == "192.168.2.2") and _is_pc2_network_connected() and Global.pc1_domain_controller_promoted and Global.pc2_domain_joined:
			pc2_ping_done = true
			if OS.has_feature("mobile") or Global.is_mobile:
				Input.vibrate_handheld(40)
			rtl.append_text("\nPinging " + target + " [192.168.2.2] with 32 bytes of data:\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\nReply from 192.168.2.2: bytes=32 time<1ms TTL=128\n\nPing statistics for 192.168.2.2:\n    Packets: Sent = 4, Received = 4, Lost = 0 (0% loss),\nApproximate round trip times in milli-seconds:\n    Minimum = 0ms, Maximum = 0ms, Average = 0ms\n\n")
		else:
			rtl.append_text("\nPinging " + target + "...\nRequest timed out.\nRequest timed out.\nRequest timed out.\nRequest timed out.\n\nPing statistics for " + target + ":\n    Packets: Sent = 4, Received = 0, Lost = 4 (100% loss)\n\n")
	else:
		rtl.append_text("'" + cmd_str + "' is not recognized as an internal or external command, operable program or batch file.\n\n")
		
	if pc2_ipconfig_done and pc2_ping_done and not Global.pc2_cmd_verified:
		Global.pc2_cmd_verified = true
		_show_final_assessment_complete_dialog()

func _show_final_assessment_complete_dialog() -> void:
	if not pc2_monitor_overlay or not is_instance_valid(pc2_monitor_overlay): return
	var root = pc2_monitor_overlay.get_node_or_null("PC2MonitorRoot")
	if not root: return
	
	var modal = PanelContainer.new()
	modal.name = "FinalAssessmentCompleteModal"
	modal.anchor_left = 0.5
	modal.anchor_top = 0.5
	modal.anchor_right = 0.5
	modal.anchor_bottom = 0.5
	modal.offset_left = -220.0
	modal.offset_top = -120.0
	modal.offset_right = 220.0
	modal.offset_bottom = 120.0
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.18, 0.12, 0.98)
	style.border_color = Color(0.3, 0.9, 0.4, 0.9)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.set_corner_radius_all(8)
	style.shadow_size = 14
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.content_margin_left = 16
	style.content_margin_top = 16
	style.content_margin_right = 16
	style.content_margin_bottom = 16
	modal.add_theme_stylebox_override("panel", style)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	
	var title = Label.new()
	title.text = "🎉 PRACTICAL ASSESSMENT COMPLETED!"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.4, 1.0, 0.5))
	vbox.add_child(title)
	
	var msg = Label.new()
	msg.text = "Congratulations! Network configuration, Active Directory Controller promotion, Domain User creation, DHCP Scope activation, Domain Joining, and PC_2 Network Verification (ipconfig & ping) have all passed successfully."
	msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	msg.add_theme_font_size_override("font_size", 11)
	msg.add_theme_color_override("font_color", Color(0.9, 0.95, 0.9))
	vbox.add_child(msg)
	
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	var ok_btn = Button.new()
	ok_btn.text = "Finish Assessment"
	ok_btn.custom_minimum_size = Vector2(140, 30)
	ok_btn.pressed.connect(func(): modal.queue_free())
	btn_hbox.add_child(ok_btn)
	vbox.add_child(btn_hbox)
	
	modal.add_child(vbox)
	root.add_child(modal)

# --- Restored Base System Functions ---

func _pickup_usb_desk() -> void:
	_arm_action(&"Pickup")
	if usb_quest_state != USBQuestState.NOT_STARTED:
		return
	usb_quest_state = USBQuestState.HAS_USB
	Global.usb_quest_state = 1
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk: usb_desk = get_node_or_null("AssemblyArea/USB")
	if usb_desk:
		usb_desk.visible = false
	var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
	if usb_pc:
		usb_pc.visible = false
		
	_setup_held_usb_model()
	if _held_usb_mesh:
		_held_usb_mesh.visible = true
		
	var pickup_sfx = load("res://Sounds/pickupitem.mp3")
	if pickup_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = pickup_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "USB picked up! Go to the USB port on the PC to insert it."
		status_label.modulate = Color(0.3, 0.8, 1.0)

func _pickup_usb_pc() -> void:
	_arm_action(&"Pickup")
	if usb_quest_state != USBQuestState.INSERTED:
		return
	usb_quest_state = USBQuestState.HAS_USB
	Global.usb_quest_state = 1
	var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
	if not usb_pc: usb_pc = get_node_or_null("AssemblyArea/USB")
	if usb_pc:
		usb_pc.visible = false
		
	_setup_held_usb_model()
	if _held_usb_mesh:
		_held_usb_mesh.visible = true
		
	var pickup_sfx = load("res://Sounds/pickupitem.mp3")
	if pickup_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = pickup_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "USB picked up from PC."
		status_label.modulate = Color(0.3, 0.8, 1.0)

func pick_up_rj45_cable() -> void:
	Global.rj45_cable_built = true
	if has_node("rj46"):
		$rj46.visible = false
	
	var pickup_sfx = load("res://Sounds/pickupitem.mp3")
	if pickup_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = pickup_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	var sm = get_state_manager()
	if sm:
		var data = PCComponentData.new()
		data.part_name = "RJ45 Cable"
		data.part_type = "Cable"
		var deps: Array[String] = ["CasePanel"]
		data.required_dependencies = deps
		sm.add_to_inventory(data)
		print("[Cabling] RJ45 Cable added to player inventory.")
		
	update_hud()

func _setup_chairs3_interaction(chairs3_node: Node3D) -> void:
	var mesh_pos = _get_mesh_global_position(chairs3_node)
	if mesh_pos != Vector3.ZERO:
		chairs3_global_pos = mesh_pos
		print("[PC Assembly] Using MeshInstance3D visual center for CHAIRS_3 at: ", chairs3_global_pos)
	else:
		chairs3_global_pos = chairs3_node.global_position
		print("[PC Assembly] Setting up interaction for CHAIRS_3 at: ", chairs3_global_pos)
	_disable_collisions_recursive(chairs3_node)

func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionShape3D:
		if not (node.get_parent() is Area3D):
			node.disabled = true
	for child in node.get_children():
		_disable_collisions_recursive(child)

func enter_chairs3_mode() -> void:
	is_chairs3_mode = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	original_camera_transform = player_camera.transform
	original_player_transform = player_body.global_transform
	player_body.velocity = Vector3.ZERO
	
	var col = player_body.get_node_or_null("CollisionShape3D")
	if col:
		col.disabled = true
	
	var sit_pos = chairs3_global_pos + Vector3(0, 1.2, 0)
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_camera, "rotation:x", -0.2, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	await tween.finished
	_show_pc_parts_popup()

func exit_chairs3_mode() -> void:
	is_chairs3_mode = false
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	player_body.global_transform = original_player_transform
	player_camera.transform = original_camera_transform
	
	var col = player_body.get_node_or_null("CollisionShape3D")
	if col:
		col.disabled = false
	
	_close_pc_parts_popup()

func _log_activity_to_server(activity_type: String, elapsed_time: float) -> void:
	# Queued and retried by QuizSyncManager, so a dropped connection never loses the XP.
	if not Global.is_logged_in():
		return
	QuizSyncManager.submit_activity(activity_type, elapsed_time)
	print("[Tracking] Logging activity: ", activity_type, " duration: ", elapsed_time)

func _on_tracking_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	print("[Tracking] Server response code: ", response_code)
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json is Dictionary and json.get("success", false):
			var new_xp = int(json.get("new_total_xp", Global.logged_in_xp))
			Global.logged_in_xp = new_xp
			print("[Tracking] Activity logging succeeded. New XP: ", Global.logged_in_xp)
