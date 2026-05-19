extends Node3D

@onready var assembly_area = $AssemblyArea
@onready var parts_list_container = get_node_or_null("UI/ScrollContainer/PartsList")
@onready var status_label = get_node_or_null("UI/StatusPanel/StatusLabel")
@onready var return_button = get_node_or_null("UI/ReturnButton")
@onready var player_body: CharacterBody3D = $PlayerBody
@onready var camera: Camera3D = $PlayerBody/Camera3D

# Player spawns near the front desks
const SPAWN_POSITION = Vector3(-7.0, 4.5, -7.0)

var pc_model_path = "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
var pc_instance: Node3D
var animation_player: AnimationPlayer
var parts_map = {}

const GRAVITY    = -9.8
const WALK_SPEED = 6.0
const RUN_SPEED  = 14.0
const CAM_ROT_SPEED = 0.003

var cam_rotation = Vector3(0, 0, 0)
var is_orbiting  = false
var pc_scale     = 0.4

# Audio
var walk_audio: AudioStreamPlayer3D

# Assembly state
var assembled_parts = []
var assembly_order = ["Placa", "Microprocesador", "RAM_000", "RAM_001", "DisipadorConVentilador", "FuenteDePoderATX", "SSD", "HDD", "TapaCase"]
var translations = {
	"Placa": "Motherboard", "Microprocesador": "CPU",
	"RAM_000": "RAM Stick 1", "RAM_001": "RAM Stick 2",
	"SSD": "SSD Drive", "HDD": "HDD Drive", "TapaCase": "Case Cover",
	"FuenteDePoderATX": "Power Supply (PSU)", "DisipadorConVentilador": "CPU Cooler"
}

# --- NEW STATE & PROCEDURAL VARIABLES ---
var current_interactable = null # "npc", "chair", "workbench", "avr"
var is_sitting = false
var selected_wire_idx = -1
var wire_slots = [-1, -1, -1, -1, -1, -1, -1, -1] # crimp slots

# Procedural UI nodes
var interact_prompt: Label
var dialogue_panel: Panel
var dialogue_text: Label
var dialogue_btn: Button
var sit_panel: Panel
var crimp_panel: Panel
var tester_panel: Panel

# Procedural 3D nodes
var npc_node: Node3D
var workbench_node: Node3D
var pc_desk_node: Node3D
var chair_node: Node3D
var router_node: Node3D
var avr_node: Node3D
var tester_node: Node3D
var cable_mesh_1: MeshInstance3D # PC to Router
var cable_mesh_2: MeshInstance3D # PC to AVR
var player_mesh: MeshInstance3D # Player 3rd person visual
var spring_arm: SpringArm3D

# Mobile controls
var is_mobile := false
var joystick_radius := 100.0
var joystick_center := Vector2.ZERO
var joystick_touch_idx := -1
var joystick_vector := Vector2.ZERO
var look_touch_idx  := -1
var look_last_pos   := Vector2.ZERO
var joy_knob_node: ColorRect
var assemble_btn: Button

# Tutorial stages text
var dialogue_stages = [
	"Welcome to the PC Lab! I am Instructor Aiven. I'll guide you through your PC and Network Assembly lesson.",
	"Step 1: Go to the PC desk and sit down. Select 'Assemble CPU' to install the internal PC components.",
	"Step 2: Great! Now walk to the Workbench on the right to crimp the RJ45 Ethernet Cable.",
	"Make sure the colors match the T568B sequence: White-Orange, Orange, White-Green, Blue, White-Blue, Green, White-Brown, Brown.",
	"Step 3: Plug your crimped cable into the Orange Cable Tester on the workbench to verify your wiring standard.",
	"Step 4: Now go to the PC Desk. Interact with the AVR to connect the Ethernet Cable to the Router and switch the AVR Power ON.",
	"Step 5: Perfect! Sit back in the chair, select 'View Monitor' to start the OS, and verify you are ONLINE!"
]

# ─────────────────────────────────────────────
func _ready():
	print("PCAssembly: 3rd Person Character, Tutorial NPC, RJ45 Tester & AVR System")
	is_mobile = OS.has_feature("android") or OS.has_feature("ios")

	Global.stop_music()
	_safe_setup_audio()

	# 3rd person camera setup
	_setup_third_person()

	# Create environment desks, chair, NPC, router, AVR
	_setup_environment_objects()

	# Create dialogue panels, crimp UI, sitting view UI
	_setup_procedural_ui()

	if return_button: return_button.pressed.connect(_on_back_pressed)
	if is_mobile: _setup_mobile_ui()

	# Safety floor centered on the room
	_add_safety_floor()

	# Generate room collision in script as a guaranteed fallback
	_generate_room_collision()

	_start_safe_load()

	# Capture mouse for 3rd person camera look
	if not is_mobile:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

	# Update initial states
	_update_leds()
	_update_3d_cables()
	_update_dialogue_stage()
	
	# Restore sitting state if returning from monitor
	if Global.view_mode == "sitting":
		call_deferred("_restore_sitting_state")


func _restore_sitting_state():
	is_sitting = true
	player_body.global_position = Vector3(-7.056, 3.6, -11.2)
	player_body.rotation = Vector3.ZERO
	spring_arm.position = Vector3(0.0, 1.8, -0.8)
	spring_arm.rotation = Vector3(-0.2, PI, 0.0)
	sit_panel.visible = true
	_set_parts_list_visible(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

# ─────────────────────────────────────────────
func _process(delta):

	# Respawn if fallen
	if player_body and player_body.global_position.y < -20:
		player_body.velocity = Vector3.ZERO
		player_body.global_position = SPAWN_POSITION
		return

	# Gravity
	if player_body and not player_body.is_on_floor():
		player_body.velocity.y += GRAVITY * delta

	# Movement & Interaction Proximity Check
	if not is_sitting:
		if is_mobile: _handle_mobile_movement(delta)
		else: _handle_desktop_movement(delta)
		
		# Proximity check for interactions (foolproof distance calculation)
		var closest_interactable = null
		var min_dist = 99999.0
		var p_pos = player_body.global_position
		var p_pos_2d = Vector2(p_pos.x, p_pos.z)
		
		if is_instance_valid(npc_node):
			var npc_pos = npc_node.global_position
			var dist = p_pos_2d.distance_to(Vector2(npc_pos.x, npc_pos.z))
			if dist < 3.0 and dist < min_dist:
				closest_interactable = "npc"
				min_dist = dist
				
		if is_instance_valid(chair_node):
			var chair_pos = chair_node.global_position
			var dist = p_pos_2d.distance_to(Vector2(chair_pos.x, chair_pos.z))
			if dist < 2.5 and dist < min_dist:
				closest_interactable = "chair"
				min_dist = dist
				
		if is_instance_valid(workbench_node):
			var work_pos = workbench_node.global_position
			var dist = p_pos_2d.distance_to(Vector2(work_pos.x, work_pos.z))
			if dist < 3.0 and dist < min_dist:
				closest_interactable = "workbench"
				min_dist = dist
				
		if is_instance_valid(avr_node):
			var avr_pos = avr_node.global_position
			var dist = p_pos_2d.distance_to(Vector2(avr_pos.x, avr_pos.z))
			if dist < 3.0 and dist < min_dist:
				closest_interactable = "avr"
				min_dist = dist
				
		current_interactable = closest_interactable
		
		# Dynamically update mobile action button text
		if is_mobile and is_instance_valid(assemble_btn):
			if current_interactable == "npc":
				assemble_btn.text = "💬 TALK"
			elif current_interactable == "chair":
				assemble_btn.text = "🪑 SIT"
			elif current_interactable == "workbench":
				if not Global.rj45_cable_built:
					assemble_btn.text = "🔧 CRIMP"
				else:
					assemble_btn.text = "📟 TESTER"
			elif current_interactable == "avr":
				assemble_btn.text = "⚡ AVR"
			else:
				assemble_btn.text = "⚙ ASSEMBLE"
	else:
		if player_body: player_body.velocity = Vector3.ZERO
		current_interactable = null

	# Proximity prompt update
	if current_interactable != null and not is_sitting and not dialogue_panel.visible and not crimp_panel.visible and not _has_panel_open():
		interact_prompt.visible = true
		match current_interactable:
			"npc": interact_prompt.text = "Press [E] to Talk to Instructor Aiven"
			"chair": interact_prompt.text = "Press [E] to Sit at PC Workstation"
			"workbench": 
				if not Global.rj45_cable_built:
					interact_prompt.text = "Press [E] to Crimp Ethernet Cable"
				else:
					interact_prompt.text = "Press [E] to Use Cable Tester"
			"avr": 
				var p_status = "ON" if Global.avr_power_on else "OFF"
				var c_status = "Connected" if Global.pc_ethernet_connected else "Disconnected"
				interact_prompt.text = "Press [E] to Configure Power/Network\nAVR Power: %s | Cable: %s" % [p_status, c_status]
	else:
		interact_prompt.visible = false

func _has_panel_open() -> bool:
	var container = $UI.get_node_or_null("UIContainer")
	return tester_panel.visible or (container and container.has_node("AVRPanel"))

func _is_any_ui_open() -> bool:
	var container = $UI.get_node_or_null("UIContainer")
	return dialogue_panel.visible or crimp_panel.visible or tester_panel.visible or (container and container.has_node("AVRPanel"))

func _close_all_panels():
	dialogue_panel.visible = false
	crimp_panel.visible = false
	tester_panel.visible = false
	var container = $UI.get_node_or_null("UIContainer")
	if container:
		var avr_pop = container.get_node_or_null("AVRPanel")
		if avr_pop:
			avr_pop.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE

func _handle_desktop_movement(_delta):
	if not player_body or not spring_arm: return

	# Running: hold Shift for 2x speed
	var speed = RUN_SPEED if Input.is_key_pressed(KEY_SHIFT) else WALK_SPEED

	var move_dir = Vector2.ZERO
	if Input.is_key_pressed(KEY_W): move_dir.y += 1
	if Input.is_key_pressed(KEY_S): move_dir.y -= 1
	if Input.is_key_pressed(KEY_A): move_dir.x -= 1
	if Input.is_key_pressed(KEY_D): move_dir.x += 1
	_apply_movement(move_dir, speed)


func _handle_mobile_movement(_delta):
	# Run automatically when joystick pushed past 80%
	var speed = RUN_SPEED if joystick_vector.length() > 0.8 else WALK_SPEED
	_apply_movement(joystick_vector, speed)

func _apply_movement(input: Vector2, speed: float):
	if not player_body or not spring_arm: return
	if is_sitting or _is_any_ui_open(): 
		player_body.velocity = Vector3(0, player_body.velocity.y, 0)
		return
	
	var v_y = player_body.velocity.y
	if input.length() > 0.05:
		var fwd = -spring_arm.global_transform.basis.z
		fwd.y = 0; fwd = fwd.normalized()
		var right = spring_arm.global_transform.basis.x
		right.y = 0; right = right.normalized()
		var horiz = (fwd * input.y + right * input.x).normalized() * speed
		player_body.velocity = Vector3(horiz.x, v_y, horiz.z)
		
		# Rotate player visual to face movement direction smoothly
		var target_angle = atan2(-horiz.x, -horiz.z)
		player_mesh.rotation.y = rotate_toward(player_mesh.rotation.y, target_angle, 0.15)
		
		if is_instance_valid(walk_audio) and not walk_audio.playing: walk_audio.play()
	else:
		player_body.velocity = Vector3(0, v_y, 0)
		if is_instance_valid(walk_audio) and walk_audio.playing: walk_audio.stop()
	player_body.move_and_slide()

# ─────────────────────────────────────────────
func _start_safe_load():
	if status_label:
		status_label.text = "LOADING PC MODEL..."
		status_label.modulate = Color.CYAN

	await get_tree().create_timer(1.0).timeout

	if not ResourceLoader.exists(pc_model_path):
		_setup_procedural_pc_placeholder()
		return

	var pc_scene = load(pc_model_path)
	await get_tree().process_frame

	if pc_scene: _finalize_pc_setup(pc_scene)
	else:
		_setup_procedural_pc_placeholder()

func _setup_procedural_pc_placeholder():
	if status_label:
		status_label.text = "GLB NOT FOUND - CREATING PROCEDURAL PC..."
		status_label.modulate = Color.YELLOW
	
	pc_instance = Node3D.new()
	pc_instance.name = "ProceduralPC"
	if assembly_area: assembly_area.add_child(pc_instance)
	
	# Create PC Case Frame
	var case_frame = CSGBox3D.new()
	case_frame.size = Vector3(1.2, 1.2, 0.5)
	case_frame.position = Vector3.ZERO
	case_frame.use_collision = true
	var case_mat = StandardMaterial3D.new()
	case_mat.albedo_color = Color(0.1, 0.1, 0.1, 0.3)
	case_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	case_frame.material = case_mat
	pc_instance.add_child(case_frame)
	
	# Placa (Motherboard)
	var placa = MeshInstance3D.new()
	placa.name = "Placa"
	var mobo_mesh = BoxMesh.new()
	mobo_mesh.size = Vector3(0.8, 0.8, 0.05)
	placa.mesh = mobo_mesh
	var mobo_mat = StandardMaterial3D.new()
	mobo_mat.albedo_color = Color(0.1, 0.4, 0.15)
	placa.set_surface_override_material(0, mobo_mat)
	placa.position = Vector3(0, 0, -0.15)
	pc_instance.add_child(placa)
	parts_map["Placa"] = placa
	
	# Microprocesador (CPU)
	var cpu = MeshInstance3D.new()
	cpu.name = "Microprocesador"
	var cpu_mesh = BoxMesh.new()
	cpu_mesh.size = Vector3(0.15, 0.15, 0.02)
	cpu.mesh = cpu_mesh
	var cpu_mat = StandardMaterial3D.new()
	cpu_mat.albedo_color = Color(0.6, 0.6, 0.6)
	cpu.set_surface_override_material(0, cpu_mat)
	cpu.position = Vector3(0, 0.1, -0.11)
	pc_instance.add_child(cpu)
	parts_map["Microprocesador"] = cpu
	
	# RAM_000
	var ram0 = MeshInstance3D.new()
	ram0.name = "RAM_000"
	var ram_mesh = BoxMesh.new()
	ram_mesh.size = Vector3(0.04, 0.3, 0.02)
	ram0.mesh = ram_mesh
	var ram_mat = StandardMaterial3D.new()
	ram_mat.albedo_color = Color(0.1, 0.1, 0.8)
	ram0.set_surface_override_material(0, ram_mat)
	ram0.position = Vector3(0.2, 0.1, -0.11)
	pc_instance.add_child(ram0)
	parts_map["RAM_000"] = ram0
	
	# RAM_001
	var ram1 = MeshInstance3D.new()
	ram1.name = "RAM_001"
	ram1.mesh = ram_mesh
	ram1.set_surface_override_material(0, ram_mat)
	ram1.position = Vector3(0.26, 0.1, -0.11)
	pc_instance.add_child(ram1)
	parts_map["RAM_001"] = ram1
	
	# DisipadorConVentilador (CPU Cooler)
	var cooler = MeshInstance3D.new()
	cooler.name = "DisipadorConVentilador"
	var cool_mesh = CylinderMesh.new()
	cool_mesh.top_radius = 0.12
	cool_mesh.bottom_radius = 0.12
	cool_mesh.height = 0.1
	cooler.mesh = cool_mesh
	var cool_mat = StandardMaterial3D.new()
	cool_mat.albedo_color = Color(0.2, 0.2, 0.2)
	cooler.set_surface_override_material(0, cool_mat)
	cooler.position = Vector3(0, 0.1, -0.05)
	cooler.rotation = Vector3(PI/2, 0, 0)
	pc_instance.add_child(cooler)
	parts_map["DisipadorConVentilador"] = cooler
	
	# FuenteDePoderATX (PSU)
	var psu = MeshInstance3D.new()
	psu.name = "FuenteDePoderATX"
	var psu_mesh = BoxMesh.new()
	psu_mesh.size = Vector3(0.35, 0.35, 0.35)
	psu.mesh = psu_mesh
	var psu_mat = StandardMaterial3D.new()
	psu_mat.albedo_color = Color(0.15, 0.15, 0.15)
	psu.set_surface_override_material(0, psu_mat)
	psu.position = Vector3(-0.35, -0.35, 0.0)
	pc_instance.add_child(psu)
	parts_map["FuenteDePoderATX"] = psu
	
	# SSD
	var ssd = MeshInstance3D.new()
	ssd.name = "SSD"
	var ssd_mesh = BoxMesh.new()
	ssd_mesh.size = Vector3(0.2, 0.15, 0.03)
	ssd.mesh = ssd_mesh
	var ssd_mat = StandardMaterial3D.new()
	ssd_mat.albedo_color = Color(0.7, 0.3, 0.1)
	ssd.set_surface_override_material(0, ssd_mat)
	ssd.position = Vector3(0.3, -0.2, -0.05)
	pc_instance.add_child(ssd)
	parts_map["SSD"] = ssd
	
	# HDD
	var hdd = MeshInstance3D.new()
	hdd.name = "HDD"
	var hdd_mesh = BoxMesh.new()
	hdd_mesh.size = Vector3(0.25, 0.2, 0.05)
	hdd.mesh = hdd_mesh
	var hdd_mat = StandardMaterial3D.new()
	hdd_mat.albedo_color = Color(0.4, 0.4, 0.4)
	hdd.set_surface_override_material(0, hdd_mat)
	hdd.position = Vector3(0.3, -0.35, -0.05)
	pc_instance.add_child(hdd)
	parts_map["HDD"] = hdd
	
	# TapaCase (Case Cover)
	var cover = MeshInstance3D.new()
	cover.name = "TapaCase"
	var cover_mesh = BoxMesh.new()
	cover_mesh.size = Vector3(1.2, 1.2, 0.02)
	cover.mesh = cover_mesh
	var cover_mat = StandardMaterial3D.new()
	cover_mat.albedo_color = Color(0.1, 0.1, 0.1, 0.7)
	cover_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cover.set_surface_override_material(0, cover_mat)
	cover.position = Vector3(0, 0, 0.24)
	pc_instance.add_child(cover)
	parts_map["TapaCase"] = cover

	# Restore assembly state from global
	assembled_parts = Global.pc_assembled_parts.duplicate()
	for p in assembly_order:
		if p in parts_map:
			parts_map[p].visible = (p in assembled_parts)

	_update_ui_list()
	if status_label:
		status_label.text = "READY - Procedural PC Loaded!"
		status_label.modulate = Color.GREEN

func _finalize_pc_setup(pc_scene):
	pc_instance = pc_scene.instantiate()
	pc_instance.scale = Vector3(pc_scale, pc_scale, pc_scale)
	if assembly_area: assembly_area.add_child(pc_instance)

	for child in pc_instance.get_children():
		if child is AnimationPlayer:
			animation_player = child
			break

	_recursive_map_parts(pc_instance)
	
	# Restore assembly state from global
	assembled_parts = Global.pc_assembled_parts.duplicate()
	for p in assembled_parts:
		if p in parts_map:
			parts_map[p].visible = true
			if is_instance_valid(animation_player) and animation_player.has_animation(p):
				animation_player.play(p)
				
	_update_ui_list()
	if status_label:
		status_label.text = "READY - Assemble Your PC!"
		status_label.modulate = Color.WHITE

func _recursive_map_parts(node):
	for child in node.get_children():
		if child is MeshInstance3D:
			parts_map[child.name] = child
			
			var is_part = false
			for p in assembly_order:
				if p in child.name:
					is_part = true
					parts_map[p] = child
					break
					
			child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			
			# --- TEXTURE RECOVERY LOGIC ---
			# The model often loses its baked texture links. We try to re-link them here.
			_apply_baked_texture(child)
			
			if ("Pantalla" in child.name or "Monitor" in child.name) and child.get_mesh():
				var aabb = child.get_mesh().get_aabb()
				var sb = StaticBody3D.new()
				var cs = CollisionShape3D.new()
				var box = BoxShape3D.new()
				box.size = aabb.size
				cs.shape = box; cs.position = aabb.get_center()
				sb.add_child(cs); child.add_child(sb)
			child.visible = not is_part
		_recursive_map_parts(child)

func _apply_baked_texture(mesh_node: MeshInstance3D):
	var n = mesh_node.name.to_lower()
	var tex_dir = "res://assets/computer-parts/source/textures/"
	var tex_file = ""
	
	# Mapping mesh names to their bake textures
	if "placa" in n or "mobo" in n: tex_file = "BakeMOBO.png"
	elif "ram" in n: tex_file = "BakeRam.png"
	elif "micro" in n: tex_file = "BakeMicro.png"
	elif "disipador" in n or "cooler" in n: tex_file = "BakeDisipadorConVentilador.png"
	elif "fuente" in n: tex_file = "BakeFuenteDePoder.png"
	elif "hdd" in n or "ssd" in n: tex_file = "BakeHDDySSD.png"
	elif "tapa" in n: tex_file = "BakeTapaCase.png"
	elif "pantalla" in n or "monitor" in n: tex_file = "PantallaTexture.png"
	elif "condensador" in n: tex_file = "BakeCondensadores.png"
	elif "slot" in n: tex_file = "BakeSlotsConRanuras.png"
	elif "bateria" in n: tex_file = "BakeBateria.png"
	elif "pines" in n or "pin" in n: tex_file = "BakePines.png"
	elif "circuiteria" in n: tex_file = "BakeElementosCircuiteria.png"
	elif "toroide" in n: tex_file = "BakeToroides.png"
	elif "puerto" in n: tex_file = "BakePuertosTraseros.png"
	elif "estatico" in n: tex_file = "BakeElementosEstaticos.png"
	
	# Fallback: check if Bake[Name].png exists directly
	if tex_file == "":
		var possible_name = "Bake" + mesh_node.name + ".png"
		if ResourceLoader.exists(tex_dir + possible_name):
			tex_file = possible_name
	
	if tex_file != "" and ResourceLoader.exists(tex_dir + tex_file):
		var tex = load(tex_dir + tex_file)
		var mat = StandardMaterial3D.new()
		mat.albedo_texture = tex
		mat.roughness = 0.7
		# Apply to all surfaces
		if mesh_node.get_mesh():
			for i in range(mesh_node.get_mesh().get_surface_count()):
				mesh_node.set_surface_override_material(i, mat)

func _add_safety_floor():
	var sb = StaticBody3D.new()
	var cs = CollisionShape3D.new()
	var box = BoxShape3D.new()
	box.size = Vector3(400, 2, 400)
	cs.shape = box
	sb.add_child(cs)
	sb.position = Vector3(-22, -2, 50)
	add_child(sb)

func _generate_room_collision():
	# Only generate for the small schoolroom GLB, NOT the 68MB PC model
	var room = get_node_or_null("schoolroom1")
	if not room:
		return
	print("PCAssembly: Generating room collision...")
	_build_trimesh(room)
	print("PCAssembly: Room collision done")

func _build_trimesh(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D and child.get_mesh():
			child.create_trimesh_collision()
		if child.get_child_count() > 0:
			_build_trimesh(child)

# ─────────────────────────────────────────────
func _safe_setup_audio():
	if ResourceLoader.exists("res://Sounds/classroombgm.mp3"):
		var bgm = AudioStreamPlayer.new()
		bgm.stream = load("res://Sounds/classroombgm.mp3")
		bgm.volume_db = -12; bgm.autoplay = true
		add_child(bgm)
	walk_audio = AudioStreamPlayer3D.new()
	if ResourceLoader.exists("res://Sounds/walking.mp3"):
		walk_audio.stream = load("res://Sounds/walking.mp3")
	if player_body: player_body.add_child(walk_audio)

# ─────────────────────────────────────────────
func _input(event):
	if is_mobile: _handle_mobile_input(event); return
	
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_rotate_camera(event.relative)
		
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			if is_sitting and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
				check_picking()
			elif Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _is_any_ui_open():
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			if _is_any_ui_open():
				_close_all_panels()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_E:
			print("PCAssembly: E key pressed. current_interactable =", current_interactable, "is_sitting =", is_sitting)
			if dialogue_panel.visible:
				_on_dialogue_continue()
			elif _is_any_ui_open():
				_close_all_panels()
			elif current_interactable != null and not is_sitting:
				print("PCAssembly: Triggering interaction for:", current_interactable)
				_handle_interaction()

func _rotate_camera(delta: Vector2):
	if not is_instance_valid(spring_arm): return
	spring_arm.rotation.y -= delta.x * CAM_ROT_SPEED
	spring_arm.rotation.x -= delta.y * CAM_ROT_SPEED
	spring_arm.rotation.x = clamp(spring_arm.rotation.x, -1.0, 0.5)

func _handle_mobile_input(event: InputEvent):
	var split_x = get_viewport().get_visible_rect().size.x * 0.45
	if event is InputEventScreenTouch:
		if event.pressed:
			if event.position.x < split_x:
				joystick_touch_idx = event.index
				_update_joystick(event.position)
			else:
				look_touch_idx = event.index
				look_last_pos = event.position
		else:
			if event.index == joystick_touch_idx:
				joystick_touch_idx = -1; joystick_vector = Vector2.ZERO
				if joy_knob_node: joy_knob_node.position = joystick_center - joy_knob_node.size * 0.5
			elif event.index == look_touch_idx:
				look_touch_idx = -1
	elif event is InputEventScreenDrag:
		if event.index == joystick_touch_idx: _update_joystick(event.position)
		elif event.index == look_touch_idx:
			_rotate_camera(event.position - look_last_pos)
			look_last_pos = event.position

func _update_joystick(pos: Vector2):
	var diff = pos - joystick_center
	if diff.length() > joystick_radius: diff = diff.normalized() * joystick_radius
	joystick_vector = Vector2(diff.x, -diff.y) / joystick_radius
	if joy_knob_node: joy_knob_node.position = joystick_center + diff - joy_knob_node.size * 0.5

func _setup_mobile_ui():
	var ui = get_node_or_null("UI")
	if not ui: return
	var vp = get_viewport().get_visible_rect().size
	joystick_center = Vector2(joystick_radius + 60, vp.y - joystick_radius - 70)

	var base = ColorRect.new()
	base.size = Vector2(joystick_radius * 2, joystick_radius * 2)
	base.position = joystick_center - base.size * 0.5
	base.color = Color(1, 1, 1, 0.12)
	ui.add_child(base)

	joy_knob_node = ColorRect.new()
	joy_knob_node.size = Vector2(joystick_radius * 0.8, joystick_radius * 0.8)
	joy_knob_node.position = joystick_center - joy_knob_node.size * 0.5
	joy_knob_node.color = Color(0.2, 0.6, 1.0, 0.7)
	ui.add_child(joy_knob_node)

	assemble_btn = Button.new()
	assemble_btn.text = "⚙ ASSEMBLE"
	assemble_btn.custom_minimum_size = Vector2(180, 80)
	assemble_btn.position = Vector2(vp.x - 210, vp.y - 110)
	assemble_btn.pressed.connect(_on_mobile_assemble_pressed)
	ui.add_child(assemble_btn)

func _on_mobile_assemble_pressed():
	if current_interactable != null:
		_handle_interaction()
	else:
		for p in assembly_order:
			if p not in assembled_parts:
				assemble_part(p); return
		check_picking()

# ─────────────────────────────────────────────
func check_picking():
	if not camera: return
	var vp_center = get_viewport().get_visible_rect().size / 2.0
	var from = camera.project_ray_origin(vp_center)
	var to = from + camera.project_ray_normal(vp_center) * 30.0
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = get_world_3d().direct_space_state.intersect_ray(query)
	if result:
		var node = result.collider.get_parent() if result.collider is StaticBody3D else result.collider
		if "Pantalla" in node.name or "Monitor" in node.name:
			if assembled_parts.size() >= assembly_order.size():
				get_tree().change_scene_to_file("res://scenes/monitor_interaction.tscn")
			elif status_label:
				status_label.text = "Finish building first!"

func _update_ui_list():
	if not parts_list_container: return
	for child in parts_list_container.get_children(): child.queue_free()
	var next_part = ""
	for p in assembly_order:
		if p not in assembled_parts: next_part = p; break
	for p_name in assembly_order:
		var btn = Button.new()
		btn.text = translations.get(p_name, p_name)
		btn.custom_minimum_size.y = 50 if is_mobile else 40
		if p_name in assembled_parts:
			btn.disabled = true; btn.modulate = Color.GREEN
		elif p_name == next_part and not is_mobile:
			btn.pressed.connect(assemble_part.bind(p_name))
		else:
			btn.disabled = true
		parts_list_container.add_child(btn)
	if status_label:
		if next_part == "": status_label.text = "PC DONE! Turn around and sit on the chair."
		else: status_label.text = "Next: " + translations.get(next_part, next_part)

func assemble_part(part_name):
	if part_name in parts_map:
		parts_map[part_name].visible = true
		if is_instance_valid(animation_player) and animation_player.has_animation(part_name):
			animation_player.play(part_name)
		assembled_parts.append(part_name)
		Global.pc_assembled_parts = assembled_parts.duplicate()
		_update_ui_list()
		_update_dialogue_stage()

func _on_back_pressed():
	Global.start_music()
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")

# ─────────────────────────────────────────────
# --- PROCEDURAL SETUP AND INTERACTIVE LOGIC ---
# ─────────────────────────────────────────────

func _setup_third_person():
	if not player_body or not camera: return
	
	# Create SpringArm3D
	spring_arm = SpringArm3D.new()
	spring_arm.name = "SpringArm"
	spring_arm.position = Vector3(0, 1.8, 0)
	spring_arm.spring_length = 4.0
	spring_arm.add_excluded_object(player_body.get_rid())
	player_body.add_child(spring_arm)
	
	# Reparent camera to SpringArm
	camera.reparent(spring_arm)
	camera.position = Vector3.ZERO
	camera.rotation = Vector3.ZERO
	
	# Create Player Visual
	player_mesh = MeshInstance3D.new()
	var body_mesh = CylinderMesh.new()
	body_mesh.top_radius = 0.5
	body_mesh.bottom_radius = 0.5
	body_mesh.height = 1.8
	player_mesh.mesh = body_mesh
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.15, 0.25, 0.45)
	mat.roughness = 0.5
	player_mesh.set_surface_override_material(0, mat)
	player_mesh.position = Vector3(0, 0.9, 0)
	player_body.add_child(player_mesh)
	
	# Head sphere
	var head_mesh = MeshInstance3D.new()
	var sphere = SphereMesh.new()
	sphere.radius = 0.4
	head_mesh.mesh = sphere
	var head_mat = StandardMaterial3D.new()
	head_mat.albedo_color = Color(0.8, 0.8, 0.9)
	head_mesh.set_surface_override_material(0, head_mat)
	head_mesh.position = Vector3(0, 1.8, 0)
	player_mesh.add_child(head_mesh)
	
	# Cyan Visor
	var visor_mesh = MeshInstance3D.new()
	var visor_box = BoxMesh.new()
	visor_box.size = Vector3(0.5, 0.15, 0.3)
	visor_mesh.mesh = visor_box
	var visor_mat = StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.0, 0.9, 0.9)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.0, 0.9, 0.9)
	visor_mesh.set_surface_override_material(0, visor_mat)
	visor_mesh.position = Vector3(0, 0.1, -0.35)
	head_mesh.add_child(visor_mesh)

func _setup_environment_objects():
	# 1. Main PC Table / Desk
	pc_desk_node = CSGBox3D.new()
	pc_desk_node.size = Vector3(6.0, 1.2, 3.0)
	pc_desk_node.position = Vector3(-7.056, 4.2, -13.22)
	pc_desk_node.use_collision = true
	var desk_mat = StandardMaterial3D.new()
	desk_mat.albedo_color = Color(0.2, 0.15, 0.1) # Dark wood
	pc_desk_node.material = desk_mat
	add_child(pc_desk_node)
	
	# 2. Chair in front of PC
	chair_node = Node3D.new()
	chair_node.position = Vector3(-7.056, 3.6, -11.2)
	add_child(chair_node)
	
	var chair_base = CSGBox3D.new()
	chair_base.size = Vector3(1.2, 0.8, 1.2)
	chair_base.position = Vector3(0, 0.4, 0)
	var chair_mat = StandardMaterial3D.new()
	chair_mat.albedo_color = Color(0.1, 0.1, 0.1) # Black leather
	chair_base.material = chair_mat
	chair_node.add_child(chair_base)
	
	var chair_back = CSGBox3D.new()
	chair_back.size = Vector3(1.2, 1.2, 0.2)
	chair_back.position = Vector3(0, 1.4, 0.5)
	chair_back.material = chair_mat
	chair_node.add_child(chair_back)
	
	# 3. Router on PC Table
	router_node = CSGBox3D.new()
	router_node.size = Vector3(0.6, 0.15, 0.5)
	router_node.position = Vector3(-9.2, 4.88, -13.22)
	var router_mat = StandardMaterial3D.new()
	router_mat.albedo_color = Color(0.15, 0.15, 0.15)
	router_node.material = router_mat
	add_child(router_node)
	
	for offset_x in [-0.2, 0.2]:
		var ant = CSGCylinder3D.new()
		ant.radius = 0.015
		ant.height = 0.4
		ant.position = Vector3(offset_x, 0.2, 0.2)
		router_node.add_child(ant)
		
	# 4. AVR / UPS on PC Table
	avr_node = CSGBox3D.new()
	avr_node.size = Vector3(0.5, 0.6, 0.8)
	avr_node.position = Vector3(-5.0, 5.1, -13.2)
	avr_node.use_collision = true
	var avr_mat = StandardMaterial3D.new()
	avr_mat.albedo_color = Color(0.08, 0.08, 0.08)
	avr_node.material = avr_mat
	add_child(avr_node)
	
	var avr_switch = CSGBox3D.new()
	avr_switch.size = Vector3(0.1, 0.1, 0.05)
	avr_switch.position = Vector3(0, 0, 0.41)
	var sw_mat = StandardMaterial3D.new()
	sw_mat.albedo_color = Color.RED
	avr_switch.material = sw_mat
	avr_node.add_child(avr_switch)
	
	# 5. RJ45 Workbench Table (Right wall)
	workbench_node = CSGBox3D.new()
	workbench_node.size = Vector3(4.0, 1.2, 2.0)
	workbench_node.position = Vector3(-12.0, 4.2, -5.0)
	workbench_node.use_collision = true
	var work_mat = StandardMaterial3D.new()
	work_mat.albedo_color = Color(0.3, 0.25, 0.2) # Gray wood
	workbench_node.material = work_mat
	add_child(workbench_node)
	
	# 6. Cable Tester Device on Workbench
	tester_node = CSGBox3D.new()
	tester_node.size = Vector3(0.4, 0.1, 0.6)
	tester_node.position = Vector3(-12.5, 4.85, -5.0)
	var tester_mat = StandardMaterial3D.new()
	tester_mat.albedo_color = Color(0.9, 0.45, 0.0) # Professional orange tester shell
	tester_node.material = tester_mat
	add_child(tester_node)
	
	var tester_scr = CSGBox3D.new()
	tester_scr.size = Vector3(0.3, 0.01, 0.2)
	tester_scr.position = Vector3(0, 0.055, 0.15)
	var scr_mat = StandardMaterial3D.new()
	scr_mat.albedo_color = Color.BLACK
	tester_scr.material = scr_mat
	tester_node.add_child(tester_scr)
	
	# 7. Instructor NPC Aiven
	npc_node = Node3D.new()
	npc_node.position = Vector3(-9.0, 3.6, -9.0)
	add_child(npc_node)
	
	var npc_body = CSGCylinder3D.new()
	npc_body.radius = 0.5
	npc_body.height = 1.8
	npc_body.position = Vector3(0, 0.9, 0)
	var npc_mat = StandardMaterial3D.new()
	npc_mat.albedo_color = Color(0.1, 0.5, 0.2) # Green jacket
	npc_body.material = npc_mat
	npc_node.add_child(npc_body)
	
	var npc_head = MeshInstance3D.new()
	npc_head.mesh = SphereMesh.new()
	npc_head.mesh.radius = 0.4
	var npc_head_mat = StandardMaterial3D.new()
	npc_head_mat.albedo_color = Color(0.9, 0.8, 0.7)
	npc_head.set_surface_override_material(0, npc_head_mat)
	npc_head.position = Vector3(0, 1.8, 0)
	npc_body.add_child(npc_head)
	
	var npc_visor = MeshInstance3D.new()
	npc_visor.mesh = BoxMesh.new()
	npc_visor.mesh.size = Vector3(0.5, 0.15, 0.3)
	var npc_visor_mat = StandardMaterial3D.new()
	npc_visor_mat.albedo_color = Color(0.9, 0.7, 0.0) # Gold visor
	npc_visor_mat.emission_enabled = true
	npc_visor_mat.emission = Color(0.9, 0.7, 0.0)
	npc_visor.set_surface_override_material(0, npc_visor_mat)
	npc_visor.position = Vector3(0, 0.1, -0.35)
	npc_head.add_child(npc_visor)
	
	var npc_tag = Label3D.new()
	npc_tag.text = "Aiven (IT Instructor)"
	npc_tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	npc_tag.position = Vector3(0, 2.3, 0)
	npc_tag.pixel_size = 0.008
	npc_tag.font_size = 32
	npc_node.add_child(npc_tag)

	# Extra tables for room aesthetics
	var extra_table_1 = CSGBox3D.new()
	extra_table_1.size = Vector3(3.0, 1.2, 1.5)
	extra_table_1.position = Vector3(-18.0, 4.2, -13.0)
	extra_table_1.use_collision = true
	extra_table_1.material = work_mat
	add_child(extra_table_1)
	
	var extra_table_2 = CSGBox3D.new()
	extra_table_2.size = Vector3(3.0, 1.2, 1.5)
	extra_table_2.position = Vector3(-18.0, 4.2, -5.0)
	extra_table_2.use_collision = true
	extra_table_2.material = work_mat
	add_child(extra_table_2)

func _setup_procedural_ui():
	var ui = $UI
	if not ui: return
	
	# Root UIContainer Control node
	var ui_container = Control.new()
	ui_container.name = "UIContainer"
	ui.add_child(ui_container)
	ui_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui_container.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	# Interaction Prompt
	interact_prompt = Label.new()
	interact_prompt.text = "Press [E] to Interact"
	interact_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	interact_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	interact_prompt.add_theme_font_size_override("font_size", 24)
	interact_prompt.modulate = Color.YELLOW
	interact_prompt.visible = false
	ui_container.add_child(interact_prompt)
	interact_prompt.anchor_left = 0.0
	interact_prompt.anchor_right = 1.0
	interact_prompt.anchor_top = 1.0
	interact_prompt.anchor_bottom = 1.0
	interact_prompt.offset_top = -180
	interact_prompt.offset_bottom = -140
	
	# Dialogue Panel
	dialogue_panel = Panel.new()
	dialogue_panel.visible = false
	ui_container.add_child(dialogue_panel)
	dialogue_panel.anchor_left = 0.0
	dialogue_panel.anchor_right = 1.0
	dialogue_panel.anchor_top = 1.0
	dialogue_panel.anchor_bottom = 1.0
	dialogue_panel.offset_top = -220
	dialogue_panel.offset_bottom = -10
	dialogue_panel.offset_left = 50
	dialogue_panel.offset_right = -50
	
	var d_style = StyleBoxFlat.new()
	d_style.bg_color = Color(0.1, 0.12, 0.15, 0.9)
	d_style.border_width_left = 5
	d_style.border_color = Color(0.2, 0.6, 1.0)
	dialogue_panel.add_theme_stylebox_override("panel", d_style)
	
	dialogue_text = Label.new()
	dialogue_text.text = "Welcome..."
	dialogue_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialogue_text.add_theme_font_size_override("font_size", 20)
	dialogue_panel.add_child(dialogue_text)
	dialogue_text.anchor_left = 0.0
	dialogue_text.anchor_right = 1.0
	dialogue_text.anchor_top = 0.0
	dialogue_text.anchor_bottom = 1.0
	dialogue_text.offset_left = 30
	dialogue_text.offset_top = 20
	dialogue_text.offset_right = -200
	dialogue_text.offset_bottom = -20
	
	dialogue_btn = Button.new()
	dialogue_btn.text = "CONTINUE"
	dialogue_btn.custom_minimum_size = Vector2(160, 50)
	dialogue_btn.pressed.connect(_on_dialogue_continue)
	dialogue_panel.add_child(dialogue_btn)
	dialogue_btn.anchor_left = 1.0
	dialogue_btn.anchor_right = 1.0
	dialogue_btn.anchor_top = 1.0
	dialogue_btn.anchor_bottom = 1.0
	dialogue_btn.offset_left = -180
	dialogue_btn.offset_top = -70
	dialogue_btn.offset_right = -20
	dialogue_btn.offset_bottom = -20

	# Seating View Selection Panel
	sit_panel = Panel.new()
	sit_panel.visible = false
	ui_container.add_child(sit_panel)
	sit_panel.size = Vector2(400, 300)
	sit_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	
	var s_style = StyleBoxFlat.new()
	s_style.bg_color = Color(0.08, 0.08, 0.1, 0.95)
	s_style.set_border_width_all(2)
	s_style.border_color = Color.WHITE
	sit_panel.add_theme_stylebox_override("panel", s_style)
	
	var s_title = Label.new()
	s_title.text = "PC WORKSTATION"
	s_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	s_title.position = Vector2(0, 20)
	s_title.size = Vector2(400, 30)
	s_title.add_theme_font_size_override("font_size", 22)
	sit_panel.add_child(s_title)
	
	var cpu_btn = Button.new()
	cpu_btn.text = "Assemble CPU (PC Parts)"
	cpu_btn.position = Vector2(50, 70)
	cpu_btn.size = Vector2(300, 50)
	cpu_btn.pressed.connect(_on_view_cpu_pressed)
	sit_panel.add_child(cpu_btn)
	
	var monitor_btn = Button.new()
	monitor_btn.text = "View Monitor (Use OS)"
	monitor_btn.position = Vector2(50, 140)
	monitor_btn.size = Vector2(300, 50)
	monitor_btn.pressed.connect(_on_view_monitor_pressed)
	sit_panel.add_child(monitor_btn)
	
	var stand_btn = Button.new()
	stand_btn.text = "Stand Up"
	stand_btn.position = Vector2(50, 210)
	stand_btn.size = Vector2(300, 50)
	stand_btn.pressed.connect(_on_stand_up_pressed)
	sit_panel.add_child(stand_btn)
	
	# Crimping Game Panel
	crimp_panel = Panel.new()
	crimp_panel.visible = false
	ui_container.add_child(crimp_panel)
	# True-center: anchors at 0.5, offsets = ±half size (700×480)
	crimp_panel.anchor_left   = 0.5
	crimp_panel.anchor_top    = 0.5
	crimp_panel.anchor_right  = 0.5
	crimp_panel.anchor_bottom = 0.5
	crimp_panel.offset_left   = -350.0
	crimp_panel.offset_top    = -240.0
	crimp_panel.offset_right  =  350.0
	crimp_panel.offset_bottom =  240.0
	
	var c_style = StyleBoxFlat.new()
	c_style.bg_color = Color(0.1, 0.1, 0.15, 0.95)
	c_style.set_border_width_all(3)
	c_style.border_color = Color.CYAN
	crimp_panel.add_theme_stylebox_override("panel", c_style)
	
	var c_title = Label.new()
	c_title.text = "RJ45 CABLE CRIMPING WORKBENCH"
	c_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_title.position = Vector2(0, 15)
	c_title.size = Vector2(700, 30)
	c_title.add_theme_font_size_override("font_size", 20)
	crimp_panel.add_child(c_title)
	
	var c_desc = Label.new()
	c_desc.text = "Set wires in correct T568B sequence from Pin 1 to Pin 8."
	c_desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	c_desc.position = Vector2(0, 50)
	c_desc.size = Vector2(700, 25)
	crimp_panel.add_child(c_desc)
	
	# Tester UI Panel
	tester_panel = Panel.new()
	tester_panel.visible = false
	ui_container.add_child(tester_panel)
	# True-center: anchors at 0.5, offsets = ±half size (500×380)
	tester_panel.anchor_left   = 0.5
	tester_panel.anchor_top    = 0.5
	tester_panel.anchor_right  = 0.5
	tester_panel.anchor_bottom = 0.5
	tester_panel.offset_left   = -250.0
	tester_panel.offset_top    = -190.0
	tester_panel.offset_right  =  250.0
	tester_panel.offset_bottom =  190.0
	
	var t_style = StyleBoxFlat.new()
	t_style.bg_color = Color(0.12, 0.12, 0.12, 0.95)
	t_style.set_border_width_all(3)
	t_style.border_color = Color.ORANGE
	tester_panel.add_theme_stylebox_override("panel", t_style)

	# Ensure parts list starts hidden by default
	_set_parts_list_visible(false)

func _update_3d_cables():
	if is_instance_valid(cable_mesh_1): cable_mesh_1.queue_free()
	if is_instance_valid(cable_mesh_2): cable_mesh_2.queue_free()
	
	# If ethernet connected, draw blue/red cable from PC to Router
	if Global.pc_ethernet_connected:
		var start = Vector3(-7.056, 4.88, -13.4)
		var end = Vector3(-9.2, 4.88, -13.22)
		cable_mesh_1 = _create_3d_line(start, end, Color.BLUE if Global.rj45_cable_correct else Color.RED)
		add_child(cable_mesh_1)
		
	# PC to AVR power cord
	var p_start = Vector3(-7.056, 4.5, -13.4)
	var p_end = Vector3(-5.0, 5.1, -13.2)
	cable_mesh_2 = _create_3d_line(p_start, p_end, Color.BLACK)
	add_child(cable_mesh_2)

func _create_3d_line(start: Vector3, end: Vector3, color: Color) -> MeshInstance3D:
	var mi = MeshInstance3D.new()
	var dist = start.distance_to(end)
	var cyl = CylinderMesh.new()
	cyl.top_radius = 0.02
	cyl.bottom_radius = 0.02
	cyl.height = dist
	cyl.radial_segments = 8
	mi.mesh = cyl
	
	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.6
	mi.set_surface_override_material(0, mat)
	
	mi.position = start.lerp(end, 0.5)
	
	var dir = (end - start).normalized()
	var up = Vector3.UP
	if abs(dir.dot(up)) > 0.99:
		up = Vector3.RIGHT
	mi.look_at_from_position(mi.position, mi.position + dir, up)
	mi.rotate_object_local(Vector3.RIGHT, PI / 2.0)
	
	return mi

func _update_leds():
	if is_instance_valid(avr_node):
		var sw = avr_node.get_child(0) as CSGBox3D
		if sw:
			var mat = StandardMaterial3D.new()
			mat.albedo_color = Color.GREEN if Global.avr_power_on else Color.RED
			mat.emission_enabled = true
			mat.emission = Color.GREEN if Global.avr_power_on else Color.RED
			sw.material = mat
			
	if is_instance_valid(router_node):
		var active = Global.avr_power_on and Global.pc_ethernet_connected and Global.rj45_cable_correct
		var led1 = router_node.get_node_or_null("Led1")
		if not led1:
			led1 = CSGSphere3D.new()
			led1.name = "Led1"
			led1.radius = 0.03
			led1.position = Vector3(-0.2, 0.08, -0.2)
			router_node.add_child(led1)
			
		var led2 = router_node.get_node_or_null("Led2")
		if not led2:
			led2 = CSGSphere3D.new()
			led2.name = "Led2"
			led2.radius = 0.03
			led2.position = Vector3(0.2, 0.08, -0.2)
			router_node.add_child(led2)
			
		var mat1 = StandardMaterial3D.new()
		mat1.albedo_color = Color.GREEN if active else Color.DARK_GRAY
		mat1.emission_enabled = active
		mat1.emission = Color.GREEN
		led1.material = mat1
		
		var mat2 = StandardMaterial3D.new()
		mat2.albedo_color = Color.GREEN if (Global.avr_power_on and Global.pc_ethernet_connected) else Color.DARK_GRAY
		mat2.emission_enabled = (Global.avr_power_on and Global.pc_ethernet_connected)
		mat2.emission = Color.ORANGE if not Global.rj45_cable_correct else Color.GREEN
		led2.material = mat2

func _handle_interaction():
	print("PCAssembly: Entering _handle_interaction()")
	Global.play_click()
	print("PCAssembly: Play click sound completed")
	match current_interactable:
		"npc":
			print("PCAssembly: NPC interaction matched")
			dialogue_panel.visible = true
			print("PCAssembly: Dialogue panel set visible")
			print("PCAssembly: Global.tutorial_step = ", Global.tutorial_step)
			print("PCAssembly: dialogue_stages size = ", dialogue_stages.size())
			var step = clamp(Global.tutorial_step, 0, dialogue_stages.size() - 1)
			dialogue_text.text = dialogue_stages[step]
			print("PCAssembly: Dialogue text set completed")
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			print("PCAssembly: Mouse mode set visible completed")
		"chair":
			is_sitting = true
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			
			player_body.velocity = Vector3.ZERO
			var tween = create_tween().set_parallel(true)
			tween.tween_property(player_body, "global_position", Vector3(-7.056, 3.6, -11.2), 0.5)
			tween.tween_property(player_body, "rotation", Vector3.ZERO, 0.5)
			tween.tween_property(spring_arm, "position", Vector3(0.0, 1.8, -0.8), 0.5)
			tween.tween_property(spring_arm, "rotation", Vector3(-0.2, PI, 0.0), 0.5)
			
			sit_panel.visible = true
			_set_parts_list_visible(false)
		"workbench":
			if not Global.rj45_cable_built:
				_open_crimp_game()
			else:
				_open_cable_tester()
		"avr":
			_open_avr_panel()

func _on_dialogue_continue():
	Global.play_click()
	if Global.tutorial_step == 0:
		Global.tutorial_step = 1
		var step = clamp(Global.tutorial_step, 0, dialogue_stages.size() - 1)
		dialogue_text.text = dialogue_stages[step]
	else:
		dialogue_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE

func _update_dialogue_stage():
	if Global.tutorial_step == 0:
		Global.tutorial_step = 1
	elif Global.tutorial_step == 1 and Global.pc_assembled_parts.size() >= assembly_order.size():
		Global.tutorial_step = 2
	elif Global.tutorial_step == 2 and Global.rj45_cable_built:
		Global.tutorial_step = 4 # jump straight to testing wire standard stage
	elif Global.tutorial_step == 4 and Global.rj45_cable_tested:
		if Global.rj45_cable_correct:
			Global.tutorial_step = 5
		else:
			# Loop back to crimping instruction
			Global.tutorial_step = 3
	elif Global.tutorial_step == 3 and Global.rj45_cable_built:
		Global.tutorial_step = 4
	elif Global.tutorial_step == 5 and Global.pc_ethernet_connected and Global.avr_power_on:
		Global.tutorial_step = 6

func _open_crimp_game():
	crimp_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	for child in crimp_panel.get_children():
		if child is Button or child is HBoxContainer:
			child.queue_free()
			
	selected_wire_idx = -1
	wire_slots = [-1, -1, -1, -1, -1, -1, -1, -1]
	
	var slot_container = HBoxContainer.new()
	# Pin slots row: fill full panel width, anchored left-right
	slot_container.anchor_left = 0.0
	slot_container.offset_left = 10.0
	slot_container.anchor_right = 1.0
	slot_container.offset_right = -10.0
	slot_container.anchor_top = 0.0
	slot_container.offset_top = 90.0
	slot_container.anchor_bottom = 0.0
	slot_container.offset_bottom = 210.0
	slot_container.alignment = BoxContainer.ALIGNMENT_CENTER
	crimp_panel.add_child(slot_container)
	
	var slot_buttons = []
	for i in range(8):
		var slot_btn = Button.new()
		slot_btn.custom_minimum_size = Vector2(75, 100)
		slot_btn.text = "Pin %d\nEmpty" % (i + 1)
		slot_btn.pressed.connect(func(): _on_slot_clicked(i, slot_btn))
		slot_container.add_child(slot_btn)
		slot_buttons.append(slot_btn)
		
	var wire_container = HBoxContainer.new()
	# Wire palette row: fill full panel width, below pin slots
	wire_container.anchor_left = 0.0
	wire_container.offset_left = 10.0
	wire_container.anchor_right = 1.0
	wire_container.offset_right = -10.0
	wire_container.anchor_top = 0.0
	wire_container.offset_top = 220.0
	wire_container.anchor_bottom = 0.0
	wire_container.offset_bottom = 330.0
	wire_container.alignment = BoxContainer.ALIGNMENT_CENTER
	crimp_panel.add_child(wire_container)
	
	var wire_data = [
		{"name": "White-Orange", "id": 0, "color": Color.ORANGE},
		{"name": "Orange",       "id": 1, "color": Color.ORANGE},
		{"name": "White-Green",  "id": 2, "color": Color.GREEN},
		{"name": "Green",       "id": 3, "color": Color.GREEN},
		{"name": "Blue",        "id": 4, "color": Color.BLUE},
		{"name": "White-Blue",   "id": 5, "color": Color.BLUE},
		{"name": "White-Brown",  "id": 6, "color": Color.SADDLE_BROWN},
		{"name": "Brown",       "id": 7, "color": Color.SADDLE_BROWN}
	]
	
	for w in wire_data:
		var w_btn = Button.new()
		w_btn.custom_minimum_size = Vector2(70, 80)
		w_btn.text = w.name
		w_btn.add_theme_font_size_override("font_size", 10)
		
		var style = StyleBoxFlat.new()
		style.bg_color = w.color
		style.set_border_width_all(2)
		style.border_color = Color.WHITE
		w_btn.add_theme_stylebox_override("normal", style)
		w_btn.add_theme_stylebox_override("hover", style)
		
		w_btn.pressed.connect(func(): 
			selected_wire_idx = w.id
			for btn in wire_container.get_children():
				btn.modulate = Color(0.7, 0.7, 0.7)
			w_btn.modulate = Color.WHITE
		)
		wire_container.add_child(w_btn)
		
	var crimp_btn = Button.new()
	crimp_btn.text = "Crimp Connector"
	# Center-left button
	crimp_btn.anchor_left = 0.5
	crimp_btn.offset_left = -185.0
	crimp_btn.anchor_right = 0.5
	crimp_btn.offset_right = -5.0
	crimp_btn.anchor_top = 0.0
	crimp_btn.offset_top = 340.0
	crimp_btn.anchor_bottom = 0.0
	crimp_btn.offset_bottom = 390.0
	crimp_btn.pressed.connect(func(): _on_crimp_completed(wire_data))
	crimp_panel.add_child(crimp_btn)
	
	var cancel_btn = Button.new()
	cancel_btn.text = "Cancel"
	# Center-right button
	cancel_btn.anchor_left = 0.5
	cancel_btn.offset_left = 5.0
	cancel_btn.anchor_right = 0.5
	cancel_btn.offset_right = 185.0
	cancel_btn.anchor_top = 0.0
	cancel_btn.offset_top = 340.0
	cancel_btn.anchor_bottom = 0.0
	cancel_btn.offset_bottom = 390.0
	cancel_btn.pressed.connect(func(): 
		crimp_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE
	)
	crimp_panel.add_child(cancel_btn)

func _on_slot_clicked(slot_idx: int, slot_btn: Button):
	if selected_wire_idx == -1: return
	
	for i in range(8):
		if wire_slots[i] == selected_wire_idx:
			wire_slots[i] = -1
			var parent = slot_btn.get_parent()
			var other_btn = parent.get_child(i) as Button
			other_btn.text = "Pin %d\nEmpty" % (i + 1)
			other_btn.remove_theme_stylebox_override("normal")
			
	wire_slots[slot_idx] = selected_wire_idx
	
	var wire_data = [
		{"name": "White-Orange", "id": 0, "color": Color.ORANGE},
		{"name": "Orange",       "id": 1, "color": Color.ORANGE},
		{"name": "White-Green",  "id": 2, "color": Color.GREEN},
		{"name": "Green",       "id": 3, "color": Color.GREEN},
		{"name": "Blue",        "id": 4, "color": Color.BLUE},
		{"name": "White-Blue",   "id": 5, "color": Color.BLUE},
		{"name": "White-Brown",  "id": 6, "color": Color.SADDLE_BROWN},
		{"name": "Brown",       "id": 7, "color": Color.SADDLE_BROWN}
	]
	
	var selected_name = ""
	var selected_color = Color.GRAY
	for w in wire_data:
		if w.id == selected_wire_idx:
			selected_name = w.name
			selected_color = w.color
			break
			
	slot_btn.text = "Pin %d\n%s" % [slot_idx + 1, selected_name]
	var style = StyleBoxFlat.new()
	style.bg_color = selected_color
	slot_btn.add_theme_stylebox_override("normal", style)
	selected_wire_idx = -1

func _on_crimp_completed(_wire_data):
	for s in wire_slots:
		if s == -1:
			return
			
	Global.rj45_cable_built = true
	Global.rj45_cable_sequence = wire_slots.duplicate()
	
	var correct_seq = [0, 1, 2, 4, 5, 3, 6, 7]
	var is_correct = true
	for i in range(8):
		if wire_slots[i] != correct_seq[i]:
			is_correct = false
			break
	Global.rj45_cable_correct = is_correct
	Global.rj45_cable_tested = false
	
	crimp_panel.visible = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE
	
	if status_label:
		status_label.text = "Cable crimped! Go to the Cable Tester next."
	_update_dialogue_stage()

func _open_cable_tester():
	tester_panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	for child in tester_panel.get_children():
		if child is Button or child is HBoxContainer or child is Label or child is Panel:
			child.queue_free()
			
	var title = Label.new()
	title.text = "RJ45 CABLE TESTER"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 20)
	title.size = Vector2(500, 30)
	title.add_theme_font_size_override("font_size", 20)
	tester_panel.add_child(title)
	
	var screen = Panel.new()
	screen.position = Vector2(50, 70)
	screen.size = Vector2(400, 80)
	tester_panel.add_child(screen)
	var scr_style = StyleBoxFlat.new()
	scr_style.bg_color = Color.BLACK
	screen.add_theme_stylebox_override("panel", scr_style)
	
	var scr_text = Label.new()
	scr_text.text = "INSERT CABLE TO TEST..."
	if Global.rj45_cable_built:
		scr_text.text = "CABLE DETECTED.\nREADY TO TEST."
	scr_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scr_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	scr_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.add_child(scr_text)
	
	var led_container = HBoxContainer.new()
	led_container.position = Vector2(50, 180)
	led_container.size = Vector2(400, 60)
	led_container.alignment = BoxContainer.ALIGNMENT_CENTER
	tester_panel.add_child(led_container)
	
	var leds = []
	for i in range(8):
		var led = ColorRect.new()
		led.custom_minimum_size = Vector2(30, 30)
		led.color = Color.DARK_GRAY
		led_container.add_child(led)
		leds.append(led)
		
		var lbl = Label.new()
		lbl.text = str(i + 1)
		lbl.position = Vector2(10, 32)
		led.add_child(lbl)
		
	var start_btn = Button.new()
	start_btn.text = "START TEST"
	start_btn.position = Vector2(60, 280)
	start_btn.size = Vector2(180, 50)
	start_btn.disabled = not Global.rj45_cable_built
	tester_panel.add_child(start_btn)
	
	var close_btn = Button.new()
	close_btn.text = "Close"
	close_btn.position = Vector2(260, 280)
	close_btn.size = Vector2(180, 50)
	close_btn.pressed.connect(func():
		tester_panel.visible = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE
	)
	tester_panel.add_child(close_btn)
	
	start_btn.pressed.connect(func():
		start_btn.disabled = true
		scr_text.text = "TESTING..."
		
		var correct_seq = [0, 1, 2, 4, 5, 3, 6, 7]
		var sequence = Global.rj45_cable_sequence
		
		var is_ok = true
		for idx in range(8):
			await get_tree().create_timer(0.25).timeout
			if sequence[idx] == correct_seq[idx]:
				leds[idx].color = Color.GREEN
			else:
				leds[idx].color = Color.RED
				is_ok = false
				
		await get_tree().create_timer(0.3).timeout
		Global.rj45_cable_tested = true
		
		if is_ok:
			scr_text.text = "RESULT: PASS\nT568B STANDARD APPROVED."
			Global.rj45_cable_correct = true
			if status_label:
				status_label.text = "Cable tested correct! Connect it to the PC and Router."
		else:
			scr_text.text = "RESULT: FAIL\nWIRING FAULT DETECTED."
			Global.rj45_cable_correct = false
			if status_label:
				status_label.text = "Cable testing failed! Go back to the crimping workbench."
				
		_update_dialogue_stage()
		start_btn.disabled = false
	)

func _open_avr_panel():
	var ui_container = $UI.get_node_or_null("UIContainer")
	var parent_node = ui_container if ui_container else $UI
	
	var avr_pop = Panel.new()
	avr_pop.name = "AVRPanel"
	parent_node.add_child(avr_pop)
	# Truly center the panel: anchors at 0.5, offsets = ±half size
	avr_pop.anchor_left   = 0.5
	avr_pop.anchor_top    = 0.5
	avr_pop.anchor_right  = 0.5
	avr_pop.anchor_bottom = 0.5
	avr_pop.offset_left   = -200.0
	avr_pop.offset_top    = -125.0
	avr_pop.offset_right  =  200.0
	avr_pop.offset_bottom =  125.0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.1, 0.1, 0.12, 0.95)
	style.set_border_width_all(2)
	style.border_color = Color.DARK_GRAY
	avr_pop.add_theme_stylebox_override("panel", style)
	
	var title = Label.new()
	title.text = "PC POWER & NETWORK CONTROLS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.position = Vector2(0, 15)
	title.size = Vector2(400, 30)
	avr_pop.add_child(title)
	
	var avr_btn = Button.new()
	avr_btn.text = "AVR Power Switch: " + ("ON" if Global.avr_power_on else "OFF")
	avr_btn.position = Vector2(50, 60)
	avr_btn.size = Vector2(300, 45)
	avr_btn.pressed.connect(func():
		Global.avr_power_on = not Global.avr_power_on
		avr_btn.text = "AVR Power Switch: " + ("ON" if Global.avr_power_on else "OFF")
		_update_leds()
	)
	avr_pop.add_child(avr_btn)
	
	var conn_btn = Button.new()
	conn_btn.text = "Ethernet Cable: " + ("CONNECTED" if Global.pc_ethernet_connected else "DISCONNECTED")
	conn_btn.disabled = not Global.rj45_cable_built
	conn_btn.position = Vector2(50, 120)
	conn_btn.size = Vector2(300, 45)
	conn_btn.pressed.connect(func():
		Global.pc_ethernet_connected = not Global.pc_ethernet_connected
		conn_btn.text = "Ethernet Cable: " + ("CONNECTED" if Global.pc_ethernet_connected else "DISCONNECTED")
		_update_3d_cables()
		_update_leds()
		_update_dialogue_stage()
	)
	avr_pop.add_child(conn_btn)
	
	var close_btn = Button.new()
	close_btn.text = "Close"
	close_btn.position = Vector2(100, 185)
	close_btn.size = Vector2(200, 40)
	close_btn.pressed.connect(func():
		avr_pop.queue_free()
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE
	)
	avr_pop.add_child(close_btn)

func _show_dialogue_temp(text: String):
	dialogue_panel.visible = true
	dialogue_text.text = text
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _on_view_cpu_pressed():
	sit_panel.visible = false
	var tween = create_tween().set_parallel(true)
	tween.tween_property(spring_arm, "position", Vector3(0.0, 1.2, -2.0), 0.5)
	tween.tween_property(spring_arm, "rotation", Vector3(-0.4, PI, 0.0), 0.5)
	
	_set_parts_list_visible(true)
	_show_back_to_chair_button(true)

func _on_view_monitor_pressed():
	if not Global.avr_power_on:
		_show_dialogue_temp("You need to turn ON the AVR/UPS power switch first!")
		return
	if not Global.pc_ethernet_connected:
		_show_dialogue_temp("Connect the network cable between the PC and Router first!")
		return
	
	Global.view_mode = "sitting"
	Global.player_position = player_body.global_position
	get_tree().change_scene_to_file("res://scenes/monitor_interaction.tscn")

func _on_stand_up_pressed():
	sit_panel.visible = false
	is_sitting = false
	Global.view_mode = ""
	var tween = create_tween().set_parallel(true)
	tween.tween_property(spring_arm, "position", Vector3(0, 1.8, 0), 0.5)
	tween.tween_property(spring_arm, "rotation", Vector3(0, 0, 0), 0.5)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if not is_mobile else Input.MOUSE_MODE_VISIBLE

func _show_back_to_chair_button(should_show: bool):
	var ui_container = $UI.get_node_or_null("UIContainer")
	var parent_node = ui_container if ui_container else $UI
	var btn = parent_node.get_node_or_null("BackToChairBtn")
	if should_show:
		if not btn:
			btn = Button.new()
			btn.name = "BackToChairBtn"
			btn.text = "Back to Chair"
			btn.custom_minimum_size = Vector2(150, 40)
			btn.position = Vector2(320, 10)
			btn.pressed.connect(func():
				_show_back_to_chair_button(false)
				_set_parts_list_visible(false)
				var tween = create_tween().set_parallel(true)
				tween.tween_property(spring_arm, "position", Vector3(0.0, 1.8, -0.8), 0.5)
				tween.tween_property(spring_arm, "rotation", Vector3(-0.2, PI, 0.0), 0.5)
				sit_panel.visible = true
			)
			parent_node.add_child(btn)
		btn.visible = true
	else:
		if btn: btn.visible = false

func _set_parts_list_visible(show: bool):
	if parts_list_container:
		parts_list_container.get_parent().visible = show
	var parts_title_panel = $UI.get_node_or_null("Panel")
	if parts_title_panel:
		parts_title_panel.visible = show
