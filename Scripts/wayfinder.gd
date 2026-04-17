extends Node3D

@onready var camera: Camera3D = $Camera3D
@onready var pano_sphere: MeshInstance3D = $PanoSphere
@onready var label: Label = $UI/LocationLabel
@onready var api_loader: HTTPRequest = $AivenLoader
@onready var image_loader: HTTPRequest = $ImageDownloader
@onready var connection_loader: HTTPRequest = $ConnectionLoader

# PRELOAD the scene to avoid lag spikes
const HOTSPOT_SCENE = preload("res://scenes/hotspot.tscn")

# --- CACHE SYSTEM ---
var image_cache = {} 
var connection_cache = {} # NEW: Stores connection data for instant hotspot loading

# --- SETTINGS ---
var look_sensitivity := 0.15
var api_base_url = "http://wayquest.onrender.com/" 
var base_github_url = "https://raw.githubusercontent.com/MystPh/Panosphere/main/Panospheres/"

# --- DATA STORAGE ---
var nodes_data = {}
var loading_node_id = -1
var yaw := 0.0
var pitch := 0.0

func _ready() -> void:
	api_loader.request_completed.connect(_on_api_data_received)
	image_loader.request_completed.connect(_on_image_downloaded)
	connection_loader.request_completed.connect(_on_connections_received)
	
	var mat = pano_sphere.get_active_material(0)
	if mat is StandardMaterial3D:
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	
	api_loader.request(api_base_url + "api.php")

# --- SIGNAL CALLBACKS ---

func _on_api_data_received(_result, response_code, _headers, body):
	if response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json:
			for node in json:
				nodes_data[int(node["id"])] = node
			if json.size() > 0:
				load_location(json[0]["id"])

func _on_image_downloaded(_result, response_code, _headers, body):
	if response_code == 200:
		var image = Image.new()
		var error = image.load_jpg_from_buffer(body)
		if error != OK: error = image.load_png_from_buffer(body)
		
		if error == OK:
			var tex = ImageTexture.create_from_image(image)
			var path = nodes_data[loading_node_id]["photo_path"]
			image_cache[path] = tex
			
			pano_sphere.get_active_material(0).albedo_texture = tex
			label.text = nodes_data[loading_node_id]["display_name"]

func _on_connections_received(_result, response_code, _headers, body):
	if response_code == 200:
		var connections = JSON.parse_string(body.get_string_from_utf8())
		if connections:
			# Save to cache
			connection_cache[loading_node_id] = connections
			# Display them
			for conn in connections:
				spawn_hotspot(conn["to_node_id"], conn["direction_angle"])

# --- CORE LOGIC ---

func load_location(node_id):
	loading_node_id = int(node_id)
	var data = nodes_data[loading_node_id]
	
	# Rotate sphere immediately
	if data.has("heading") and data["heading"] != null:
		pano_sphere.rotation_degrees.y = -float(data["heading"])
	
	clear_hotspots()
	
	# 1. HANDLE IMAGE LOADING
	if image_cache.has(data["photo_path"]):
		pano_sphere.get_active_material(0).albedo_texture = image_cache[data["photo_path"]]
		label.text = data["display_name"]
	else:
		label.text = "Loading Texture..."
		image_loader.cancel_request() # Stop any previous image downloads
		image_loader.request(base_github_url + data["photo_path"])
	
	# 2. HANDLE HOTSPOT LOADING (The Fix for the Delay)
	if connection_cache.has(loading_node_id):
		# LOAD INSTANTLY FROM CACHE
		var cached_conns = connection_cache[loading_node_id]
		for conn in cached_conns:
			spawn_hotspot(conn["to_node_id"], conn["direction_angle"])
		print("Hotspots loaded from cache instantly.")
	else:
		# DOWNLOAD IF NOT IN CACHE
		connection_loader.cancel_request() # Stop previous connection requests
		connection_loader.request(api_base_url + "get_connections.php?from_node_id=" + str(node_id))

func spawn_hotspot(target_id, angle_deg):
	# Using the constant preloaded scene is much faster
	var hotspot = HOTSPOT_SCENE.instantiate()
	add_child(hotspot) 
	
	var radius = 4.5
	var angle = float(angle_deg)
	
	var rad = deg_to_rad(90.0 - angle)
	var x_pos = -cos(rad) * radius
	var z_pos = sin(rad) * radius 
	
	hotspot.position = Vector3(x_pos, -1.2, z_pos)
	hotspot.rotation.y = deg_to_rad(-angle) + PI
	hotspot.set_meta("target_node_id", target_id)

func clear_hotspots():
	for child in get_children():
		if child.has_meta("target_node_id"):
			child.queue_free()

# --- INPUT & INTERACTION ---

func _input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * look_sensitivity
		pitch = clamp(pitch - event.relative.y * look_sensitivity, -85.0, 85.0)
		camera.rotation_degrees = Vector3(pitch, yaw, 0)
	
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		check_for_hotspot_click(event.position)

func check_for_hotspot_click(screen_pos):
	var from = camera.project_ray_origin(screen_pos)
	var to = from + camera.project_ray_normal(screen_pos) * 50.0
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true 
	
	var result = space_state.intersect_ray(query)
	if result and result.collider.has_meta("target_node_id"):
		load_location(result.collider.get_meta("target_node_id"))
