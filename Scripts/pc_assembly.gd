extends Node3D

@onready var assembly_area = $AssemblyArea
@onready var parts_list_container = $UI/ScrollContainer/PartsList
@onready var status_label = $UI/StatusPanel/StatusLabel
@onready var return_button = $UI/ReturnButton
@onready var drop_btn = $UI/DropBtn
@onready var player_body = $PlayerBody
@onready var camera = $PlayerBody/Camera3D

var pc_model_path = "res://assets/computer-parts/source/Sketchfab_2016_09_29_11_20_37.glb"
var pc_instance: Node3D
var animation_player: AnimationPlayer
var parts_map = {} # Name -> Node

# Camera settings
var cam_speed = 5.0
var cam_rot_speed = 0.005
var cam_rotation = Vector3(-0.3, 0, 0)
var is_orbiting = false
var pc_scale = 0.2

# Audio
var walk_audio: AudioStreamPlayer3D
var sfx_player: AudioStreamPlayer

# Assembly Logic
var assembled_parts = []
var assembly_order = [
	"Placa", 
	"Microprocesador", 
	"RAM_000", 
	"RAM_001", 
	"DisipadorConVentilador", 
	"FuenteDePoderATX", 
	"SSD", 
	"HDD", 
	"TapaCase"
]

var translations = {
	"Placa": "Motherboard",
	"Microprocesador": "CPU",
	"RAM_000": "RAM Stick 1",
	"RAM_001": "RAM Stick 2",
	"SSD": "SSD Drive",
	"HDD": "HDD Drive",
	"TapaCase": "Case Cover",
	"FuenteDePoderATX": "Power Supply (PSU)",
	"DisipadorConVentilador": "CPU Cooler"
}

func _ready():
	Global.stop_music()
	setup_audio()
	load_pc_parts()
	
	return_button.pressed.connect(_on_back_pressed)
	drop_btn.visible = false
	
	var school = get_node_or_null("schoolroom1")
	if school:
		_generate_collisions(school)
	
	player_body.position = Vector3(0, 7.0, 3.0)

func setup_audio():
	var bgm = AudioStreamPlayer.new()
	bgm.stream = load("res://Sounds/classroombgm.mp3")
	bgm.volume_db = -10
	bgm.autoplay = true
	if bgm.stream: bgm.stream.loop = true
	add_child(bgm)
	
	walk_audio = AudioStreamPlayer3D.new()
	walk_audio.stream = load("res://Sounds/walking.mp3")
	player_body.add_child(walk_audio)
	
	sfx_player = AudioStreamPlayer.new()
	add_child(sfx_player)

func _process(delta):
	handle_camera_movement(delta)

func handle_camera_movement(delta):
	var input_dir = Vector3.ZERO
	if Input.is_key_pressed(KEY_W): input_dir.z += 1
	if Input.is_key_pressed(KEY_S): input_dir.z -= 1
	if Input.is_key_pressed(KEY_A): input_dir.x -= 1
	if Input.is_key_pressed(KEY_D): input_dir.x += 1
	
	if input_dir != Vector3.ZERO:
		var forward = -camera.global_transform.basis.z
		forward.y = 0; forward = forward.normalized()
		var right = camera.global_transform.basis.x
		right.y = 0; right = right.normalized()
		
		player_body.velocity = (forward * input_dir.z + right * input_dir.x).normalized() * cam_speed
		player_body.move_and_slide()
		if not walk_audio.playing: walk_audio.play()
	else:
		player_body.velocity = Vector3.ZERO
		if walk_audio.playing: walk_audio.stop()

func _input(event):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			check_picking()
		if event.button_index == MOUSE_BUTTON_RIGHT:
			is_orbiting = event.pressed
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_orbiting else Input.MOUSE_MODE_VISIBLE
			
	if event is InputEventMouseMotion and is_orbiting:
		cam_rotation.y -= event.relative.x * cam_rot_speed
		cam_rotation.x -= event.relative.y * cam_rot_speed
		cam_rotation.x = clamp(cam_rotation.x, -1.2, 1.2)
		camera.rotation = cam_rotation
	
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_back"):
		_on_back_pressed()


func check_picking():
	var ray_length = 25.0
	var viewport_size = get_viewport().get_visible_rect().size
	var center = viewport_size / 2.0
	var from = camera.project_ray_origin(center)
	var to = from + camera.project_ray_normal(center) * ray_length
	var query = PhysicsRayQueryParameters3D.create(from, to)
	var result = get_world_3d().direct_space_state.intersect_ray(query)
	
	if result:
		var collider = result.collider
		var node = collider.get_parent() if collider is StaticBody3D else collider
		if "Pantalla" in node.name or "Monitor" in node.name:
			if assembled_parts.size() >= assembly_order.size():
				get_tree().change_scene_to_file("res://scenes/monitor_interaction.tscn")
			else:
				status_label.text = "Finish building the PC before turning it on!"

func load_pc_parts():
	var pc_scene = load(pc_model_path)
	if not pc_scene: return
	pc_instance = pc_scene.instantiate()
	pc_instance.scale = Vector3(pc_scale, pc_scale, pc_scale)
	assembly_area.add_child(pc_instance)
	for child in pc_instance.get_children():
		if child is AnimationPlayer: 
			animation_player = child
			break
	
	# Optimization: Only map parts, don't generate heavy collisions at runtime
	_recursive_map_parts(pc_instance)

	_setup_ui()

func _recursive_map_parts(node):
	for child in node.get_children():
		if child is MeshInstance3D:
			parts_map[child.name] = child
			# Use convex collision instead of trimesh (much faster for mobile)
			if "Pantalla" in child.name or "Monitor" in child.name:
				child.create_convex_collision() 

			
			var is_assembly = false
			for p in assembly_order:
				if p in child.name: is_assembly = true; break
			
			if is_assembly: child.visible = false
			else: child.visible = true
		_recursive_map_parts(child)

func _setup_ui():
	_update_ui_list()

func _update_ui_list():
	for child in parts_list_container.get_children(): child.queue_free()
	var next_part = ""
	for p in assembly_order:
		if not p in assembled_parts: next_part = p; break
	
	for p_name in assembly_order:
		var btn = Button.new()
		btn.text = translations.get(p_name, p_name)
		if p_name in assembled_parts:
			btn.disabled = true; btn.modulate = Color.GREEN
		elif p_name == next_part:
			btn.pressed.connect(assemble_part.bind(p_name))
		else:
			btn.disabled = true
		parts_list_container.add_child(btn)
	
	if next_part == "":
		status_label.text = "PC FINISHED! CLICK THE MONITOR TO BOOT."
		status_label.modulate = Color.GOLD
	else:
		status_label.text = "Next: " + translations.get(next_part, next_part)

func assemble_part(part_name):
	if part_name in parts_map:
		parts_map[part_name].visible = true
		if animation_player and animation_player.has_animation(part_name):
			animation_player.play(part_name)
		play_sfx("res://Sounds/placing.mp3")
		assembled_parts.append(part_name)
		_update_ui_list()

func play_sfx(path):
	sfx_player.stream = load(path); sfx_player.play()

func _on_back_pressed():
	Global.start_music()
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")

func _generate_collisions(node: Node):
	for child in node.get_children():
		if child is MeshInstance3D:
			# Only generate collisions for objects that need them, or use convex
			# For a classroom, we might not even need runtime collisions if it's just a background
			# child.create_convex_collision() 
			pass

			for i in range(child.get_surface_override_material_count()):
				var mat = child.get_active_material(i)
				if mat is StandardMaterial3D:
					mat.albedo_color = mat.albedo_color.darkened(0.2) # Much less darkening
		_generate_collisions(child)
