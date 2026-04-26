extends Node3D

@onready var assembly_area = $AssemblyArea
@onready var parts_list_container = get_node_or_null("UI/ScrollContainer/PartsList")
@onready var status_label = get_node_or_null("UI/StatusPanel/StatusLabel")
@onready var return_button = get_node_or_null("UI/ReturnButton")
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
		status_label.text = "LOADING PC MODEL..."
		status_label.modulate = Color.CYAN

	await get_tree().create_timer(1.0).timeout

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
