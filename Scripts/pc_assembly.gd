extends Node3D

<<<<<<< Updated upstream
@onready var assembly_area = $AssemblyArea
@onready var parts_list_container = get_node_or_null("UI/ScrollContainer/PartsList")
@onready var status_label = get_node_or_null("UI/StatusPanel/StatusLabel")
@onready var return_button = get_node_or_null("UI/ReturnButton")
=======

@export var debug_mode: bool = false

var parts_map: Dictionary = {}
var is_assembly_mode: bool = false
var original_camera_transform: Transform3D
var original_player_transform: Transform3D

# Movement settings
@export var speed: float = 4.0
@export var sensitivity: float = 0.003

>>>>>>> Stashed changes
@onready var player_body: CharacterBody3D = $PlayerBody
@onready var camera: Camera3D = $PlayerBody/Camera3D

# Player spawns just inside the door, facing the room
const SPAWN_POSITION = Vector3(-22.455854, 6.0, 49.79885) # Exact room center

var pc_model_path = "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
var pc_instance: Node3D
var animation_player: AnimationPlayer
var parts_map = {}

const GRAVITY    = -9.8
const WALK_SPEED = 6.0
const RUN_SPEED  = 14.0
const CAM_ROT_SPEED = 0.004

<<<<<<< Updated upstream
var cam_rotation = Vector3(0, 0, 0)
var is_orbiting  = false
var pc_scale     = 0.4
=======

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
>>>>>>> Stashed changes

# Audio
var walk_audio: AudioStreamPlayer3D

<<<<<<< Updated upstream
# Assembly state
var assembled_parts = []
var assembly_order = ["Placa", "Microprocesador", "RAM_000", "RAM_001", "DisipadorConVentilador", "FuenteDePoderATX", "SSD", "HDD", "TapaCase"]
var translations = {
	"Placa": "Motherboard", "Microprocesador": "CPU",
	"RAM_000": "RAM Stick 1", "RAM_001": "RAM Stick 2",
	"SSD": "SSD Drive", "HDD": "HDD Drive", "TapaCase": "Case Cover",
	"FuenteDePoderATX": "Power Supply (PSU)", "DisipadorConVentilador": "CPU Cooler"
}
=======
	if rj45_area:
		rj45_area.body_entered.connect(_on_rj45_body_entered)
		rj45_area.body_exited.connect(_on_rj45_body_exited)
	
	# Automatically generate solid collisions for the room's walls and floor
	var room_node = get_node_or_null("schoolroom1")
	if room_node:
		_generate_collisions_recursive(room_node)
	
	# Auto-populate the inventory with all parts if it is empty so the player already has them
	var sm = get_state_manager()
	if sm and sm.inventory.is_empty():
		_prepopulate_inventory_for_testing()
			
	# In headless mode (testing), spawn all draggables right away
	if DisplayServer.get_name() == "headless":
		_spawn_all_draggables_for_headless()
	update_hud()
	
	# Initialize RJ45 port snap zones programmatically
	_setup_ethernet_cabling_zones()
	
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
			
	# Instantiate and attach our modular CableManager
	var cm_script = load("res://Scripts/CableManager.gd")
	if cm_script:
		var cm = Node3D.new()
		cm.name = "CableManager"
		cm.set_script(cm_script)
		add_child(cm)

>>>>>>> Stashed changes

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

# ─────────────────────────────────────────────
func _ready():
	print("PCAssembly: v3 - 3x Player + Running + Room Collision")
	is_mobile = OS.has_feature("android") or OS.has_feature("ios")

	Global.stop_music()
	_safe_setup_audio()

	if camera: camera.rotation = cam_rotation

	if return_button: return_button.pressed.connect(_on_back_pressed)
	if is_mobile: _setup_mobile_ui()

	# Safety floor centered on the room
	_add_safety_floor()

	# Generate room collision in script as a guaranteed fallback
	# (schoolroom1 is only 168KB — safe for mobile)
	_generate_room_collision()

	_start_safe_load()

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

<<<<<<< Updated upstream
# ─────────────────────────────────────────────
func _process(delta):
	# Respawn if fallen
	if player_body and player_body.global_position.y < -20:
		player_body.velocity = Vector3.ZERO
		player_body.global_position = SPAWN_POSITION
=======
func _find_node_recursive(node: Node, target_name: String) -> Node:
	if node.name == target_name:
		return node
	for child in node.get_children():
		var res = _find_node_recursive(child, target_name)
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
>>>>>>> Stashed changes
		return

	# Gravity
	if player_body and not player_body.is_on_floor():
		player_body.velocity.y += GRAVITY * delta

	if is_mobile: _handle_mobile_movement(delta)
	else: _handle_desktop_movement(delta)

func _handle_desktop_movement(_delta):
	if not player_body or not camera: return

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
	if not player_body or not camera: return
	var v_y = player_body.velocity.y
	if input.length() > 0.05:
		var fwd = -camera.global_transform.basis.z
		fwd.y = 0; fwd = fwd.normalized()
		var right = camera.global_transform.basis.x
		right.y = 0; right = right.normalized()
		var horiz = (fwd * input.y + right * input.x).normalized() * speed
		player_body.velocity = Vector3(horiz.x, v_y, horiz.z)
		if is_instance_valid(walk_audio) and not walk_audio.playing: walk_audio.play()
	else:
		player_body.velocity = Vector3(0, v_y, 0)
		if is_instance_valid(walk_audio) and walk_audio.playing: walk_audio.stop()
	player_body.move_and_slide()

# ─────────────────────────────────────────────
func _start_safe_load():
	if status_label:
<<<<<<< Updated upstream
		status_label.text = "LOADING PC MODEL..."
		status_label.modulate = Color.CYAN

	await get_tree().create_timer(1.0).timeout
=======
		if is_near_chair:
			status_label.text = "Press [E] to Sit Down and Assemble PC"
		elif is_near_rj45 and not Global.is_rj45_crimped:
			status_label.text = "Press [E] to Sit Down and Crimp RJ45 Cable"
		elif not Global.is_rj45_crimped:
			status_label.text = "Approach the chair to assemble the PC"


func enter_assembly_mode() -> void:
	is_assembly_mode = true
	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	original_camera_transform = player_camera.transform
	original_player_transform = player_body.global_transform
>>>>>>> Stashed changes

	if not ResourceLoader.exists(pc_model_path):
		if status_label: status_label.text = "MODEL NOT FOUND"
		return

	var pc_scene = load(pc_model_path)
	await get_tree().process_frame

	if pc_scene: _finalize_pc_setup(pc_scene)
	else:
		if status_label: status_label.text = "LOAD FAILED"

func _finalize_pc_setup(pc_scene):
	pc_instance = pc_scene.instantiate()
	pc_instance.scale = Vector3(pc_scale, pc_scale, pc_scale)
	if assembly_area: assembly_area.add_child(pc_instance)

	for child in pc_instance.get_children():
		if child is AnimationPlayer:
			animation_player = child
			break

	_recursive_map_parts(pc_instance)
	_update_ui_list()
	if status_label:
		status_label.text = "READY - Assemble Your PC!"
		status_label.modulate = Color.WHITE

func _recursive_map_parts(node):
	for child in node.get_children():
		if child is MeshInstance3D:
			parts_map[child.name] = child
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
			var is_part = false
			for p in assembly_order:
				if p in child.name: is_part = true; break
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

<<<<<<< Updated upstream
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
=======
func _input(event: InputEvent) -> void:
	if DisplayServer.get_name() == "headless" or is_crimping_mode:
		return
		
	# Mouse look: always enabled if captured, in both walking and assembly mode
	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		player_body.rotate_y(-event.relative.x * sensitivity)
		player_camera.rotate_x(-event.relative.y * sensitivity)
		player_camera.rotation.x = clamp(player_camera.rotation.x, -deg_to_rad(90), deg_to_rad(90))
		
	if not is_assembly_mode:
		if event is InputEventMouseButton and event.pressed:
			if Input.get_mouse_mode() == Input.MOUSE_MODE_VISIBLE:
				Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
			elif is_near_chair:
				enter_assembly_mode()
			elif is_near_rj45 and not Global.is_rj45_crimped:
				enter_crimping_mode()
				
		if event is InputEventKey and event.pressed and event.keycode == KEY_E:
			if is_near_chair:
				enter_assembly_mode()
			elif is_near_rj45 and not Global.is_rj45_crimped:
				enter_crimping_mode()

	else:
		# Hotkeys for equipping parts in assembly mode
		if event is InputEventKey and event.pressed:
			var key_idx = -1
			if event.keycode >= KEY_1 and event.keycode <= KEY_9:
				key_idx = event.keycode - KEY_1
				
			if key_idx >= 0:
				_equip_part_by_index(key_idx)
>>>>>>> Stashed changes

# ─────────────────────────────────────────────
func _input(event):
	if is_mobile: _handle_mobile_input(event); return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed: check_picking()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_orbiting = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_orbiting else Input.MOUSE_MODE_VISIBLE
	if event is InputEventMouseMotion and is_orbiting:
		_rotate_camera(event.relative)

func _rotate_camera(delta: Vector2):
	cam_rotation.y -= delta.x * CAM_ROT_SPEED
	cam_rotation.x -= delta.y * CAM_ROT_SPEED
	cam_rotation.x = clamp(cam_rotation.x, -1.2, 1.2)
	if camera: camera.rotation = cam_rotation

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
<<<<<<< Updated upstream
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
		if next_part == "": status_label.text = "PC DONE! Face the monitor."
		else: status_label.text = "Next: " + translations.get(next_part, next_part)

func assemble_part(part_name):
	if part_name in parts_map:
		parts_map[part_name].visible = true
		if is_instance_valid(animation_player) and animation_player.has_animation(part_name):
			animation_player.play(part_name)
		assembled_parts.append(part_name)
		_update_ui_list()

func _on_back_pressed():
	Global.start_music()
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")
=======
			_on_return_button_pressed()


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

func pick_up_rj45_cable() -> void:
	Global.rj45_cable_built = true
	if has_node("rj46"):
		$rj46.visible = false
	
	# Play pickup sound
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
		
	var pc_out_dir = snap_zone_pc.global_transform.basis.z.normalized()
	var router_out_dir = snap_zone_router.global_transform.basis.z.normalized()
	
	# Start and end wire at the back of both plugged-in RJ45 connectors
	# (Moved back to the mouth of the socket, where the back of the plug resides after insertion)
	var pos_a = snap_zone_pc.global_position
	var pos_b = snap_zone_router.global_position
	
	# We want the cable to hang down beautifully in a Bezier curve!
	var num_segments = 24
	var points = []
	
	var p0 = pos_a # PC
	var p3 = pos_b # Router
	
	# Push control points straight out from the sockets to prevent clipping and add a beautiful natural sag dip
	var p1 = p0 + pc_out_dir * 0.5 + Vector3(0, -0.3, 0)
	var p2 = p3 + router_out_dir * 0.5 + Vector3(0, -0.3, 0)
	
	for i in range(num_segments + 1):
		var t = float(i) / num_segments
		var pt = evaluate_bezier(p0, p1, p2, p3, t)
		points.append(pt)
		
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

func evaluate_bezier(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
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
		conn_pc.global_transform.basis = snap_zone_pc.global_transform.basis
		conn_pc.scale = Vector3(1.5, 1.5, 1.5)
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
		conn_router.global_transform.basis = snap_zone_router.global_transform.basis
		conn_router.scale = Vector3(1.5, 1.5, 1.5)
		snap_zone_router.set("port_connected", true)
>>>>>>> Stashed changes
