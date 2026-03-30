extends Node3D

@onready var camera: Camera3D = $Camera3D
@onready var pano_sphere: MeshInstance3D = $PanoSphere
@onready var label: Label = $UI/LocationLabel
@onready var api_loader: HTTPRequest = $AivenLoader
@onready var image_loader: HTTPRequest = $ImageDownloader
@onready var connection_loader: HTTPRequest = $ConnectionLoader

# --- SETTINGS ---
var look_sensitivity := 0.15
# Ensure this matches your GitHub structure exactly (Raw URL + trailing slash)
var base_github_url = "https://raw.githubusercontent.com/MystPh/Panosphere/main/Panospheres/"

# --- DATA STORAGE ---
var nodes_data = {}
var loading_node_id = -1
var yaw := 0.0
var pitch := 0.0

func _ready() -> void:
	# 1. Connect all HTTP signals
	api_loader.request_completed.connect(_on_api_data_received)
	image_loader.request_completed.connect(_on_image_downloaded)
	connection_loader.request_completed.connect(_on_connections_received)
	
	# 2. Make sure the sphere is looking at the inside
	var mat = pano_sphere.get_active_material(0)
	if mat is StandardMaterial3D:
		mat.cull_mode = BaseMaterial3D.CULL_FRONT
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	
	# 3. Start by getting the nodes from Aiven
	api_loader.request("http://localhost/wayquest/api.php")

func _input(event: InputEvent) -> void:
	# 1. MOUSE LOOK LOGIC
	if event is InputEventMouseMotion and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		yaw -= event.relative.x * look_sensitivity
		pitch -= event.relative.y * look_sensitivity
		pitch = clamp(pitch, -85.0, 85.0)
		camera.rotation_degrees = Vector3(pitch, yaw, 0)
	
	# 2. CLICK HOTSPOT LOGIC
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		check_for_hotspot_click(event.position)

# --- DATABASE & IMAGE LOADING ---

func _on_api_data_received(_result, response_code, _headers, body):
	if response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json:
			for node in json:
				nodes_data[int(node["id"])] = node
			if json.size() > 0:
				load_location(json[0]["id"])
	else:
		label.text = "Error: Aiven API Offline (Code " + str(response_code) + ")"

func load_location(node_id):
	loading_node_id = int(node_id)
	var data = nodes_data[loading_node_id]
	
	# Clean up UI and old arrows
	label.text = "Fetching: " + data["display_name"] + "..."
	clear_hotspots()
	
	# Construct GitHub URL
	var full_url = base_github_url + data["photo_path"]
	print("Requesting Image: ", full_url)
	image_loader.request(full_url)
	
	# Request connections from Aiven via PHP
	var conn_url = "http://localhost/wayquest/get_connections.php?from_node_id=" + str(node_id)
	connection_loader.request(conn_url)

func _on_image_downloaded(_result, response_code, _headers, body):
	if response_code == 200:
		var image = Image.new()
		var error = image.load_jpg_from_buffer(body)
		if error != OK: error = image.load_png_from_buffer(body)
		
		if error == OK:
			var tex = ImageTexture.create_from_image(image)
			pano_sphere.get_active_material(0).albedo_texture = tex
			label.text = "Current: " + nodes_data[loading_node_id]["display_name"]
		else:
			label.text = "Error: Invalid Image Format"
	else:
		label.text = "GitHub Error: " + str(response_code)

# --- NAVIGATION (HOTSPOTS) ---

func _on_connections_received(_result, response_code, _headers, body):
	if response_code == 200:
		var connections = JSON.parse_string(body.get_string_from_utf8())
		if connections:
			for conn in connections:
				spawn_hotspot(conn["to_node_id"], conn["direction_angle"])

func spawn_hotspot(target_id, angle):
	var hotspot_scene = load("res://scenes/hotspot.tscn")
	if not hotspot_scene:
		print("Error: Could not find hotspot.tscn at res://scenes/")
		return
		
	var hotspot = hotspot_scene.instantiate()
	add_child(hotspot)
	
	# 1. Position in a circle
	var radius = 4.5
	var rad = deg_to_rad(float(angle))
	hotspot.position = Vector3(sin(rad) * radius, -1.5, cos(rad) * radius)
	
	# 2. Stable Rotation: Point the arrow based on the database angle
	hotspot.rotation.y = rad
	
	# 3. Save target ID
	hotspot.set_meta("target_node_id", target_id)

func check_for_hotspot_click(screen_pos):
	var from = camera.project_ray_origin(screen_pos)
	var to = from + camera.project_ray_normal(screen_pos) * 30.0
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true 
	
	var result = space_state.intersect_ray(query)
	
	if result:
		print("HIT SOMETHING: ", result.collider.name) # Check your output window!
		var hit_node = result.collider
		if hit_node.has_meta("target_node_id"):
			var next_id = hit_node.get_meta("target_node_id")
			print("Moving to Node: ", next_id)
			load_location(next_id)
		else:
			print("Hit an object, but it has no target_node_id meta!")
	else:
		print("RayCast missed. Nothing was clicked.")
		
func clear_hotspots():
	for child in get_children():
		if child.has_meta("target_node_id"):
			child.queue_free()
