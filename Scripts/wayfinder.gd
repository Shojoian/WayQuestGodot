class_name WayFinder
extends Node3D

## WayFinder
## Core navigation and data management for the WayQuest VR Experience.

# --- NODE REFERENCES ---
@export_group("Required Nodes")
@export var camera: Camera3D
@export var pano_sphere: MeshInstance3D
@export var pano_sphere_back: MeshInstance3D
@export var api_loader: HTTPRequest
@export var image_loader: HTTPRequest
@export var connection_loader: HTTPRequest
@export var schedule_loader: HTTPRequest

@export_group("UI References")
@export var location_label: Label
@export var loading_indicator: Label
@export var compass_label: Label
@export var node_count_label: Label
@export var map_panel: Control
@export var map_nodes_parent: Control
@export var current_location_pin: Label
@export var zoom_label: Label
@export var mini_map: Control # MiniMap instance
@export var campus_map: Control # CampusMap instance

@export_group("Search UI")
@export var search_panel: Control
@export var search_field: LineEdit
@export var search_results_list: Control
@export var search_details_panel: Control
@export var search_landmark_name: Label
@export var search_schedule_label: Label
@export var search_description_label: RichTextLabel
@export var search_view_3d_btn: Button
@export var search_results_count_label: Label

# Transition scene paths
const SELECT_MODES = "res://scenes/panoselectmodes.tscn"

# --- SETTINGS ---
@export_group("Settings")
@export var look_sensitivity := 0.15
@export var api_base_url := "https://wayquest.site/"
@export var pano_base_url := "https://wayquest.site/backend/panosphere.php?file="
var base_github_url: String:
	get: return pano_base_url
	set(v): pano_base_url = v
@export var hotspot_radius := 4.5
@export var hotspot_height := -1.5

@export_group("Zoom Settings")
@export var default_fov := 75.0
@export var min_fov := 20.0
@export var max_fov := 100.0
@export var zoom_step := 5.0
@export var pinch_zoom_sensitivity := 0.15

# --- DATA & CACHE ---
const HOTSPOT_SCENE = preload("res://scenes/hotspot.tscn")

var nodes_data := {}           # Stores all location metadata
var image_cache := {}          # Cache for downloaded textures
var connection_cache := {}     # Cache for connection data

# Prefetch state for seamless background neighbor loading
var prefetch_loader: HTTPRequest = null
var prefetch_queue: Array = []
var prefetch_busy: bool = false
var current_prefetch_path: String = ""
var current_nav_direction: int = 0  # 0 = Left/Right (Existing), 1 = Forward, -1 = Backward
var current_move_dir: Vector3 = Vector3.ZERO

# --- RUNTIME STATE ---
var loading_node_id := -1
var current_node_id := -1
var previous_node_id := -1
var connection_request_node_id := -1  # Tracks which node the connection HTTP request was made for
var yaw := 0.0
var pitch := 0.0
var is_dragging := false
var is_portrait := false
var map_open := false
var search_open := false
var map_node_buttons := {}
var selected_search_id := -1
var schedule_buttons_container: VBoxContainer = null
var hud_schedule_btn: Button = null
var show_schedule_popup_on_load := false
var active_schedule_popup: ColorRect = null

@export_group("Damping Settings")
@export var damping := 10.0
@export var turn_damping := 2.8
var target_yaw := 0.0
var target_pitch := 0.0

var hovered_hotspot: Area3D = null
var mouse_indicator: Node3D = null

# Zoom state
var target_fov := 75.0
var touch_points := {}
var touch_start_positions := {}
var last_pinch_distance := 0.0
var is_pinching := false
var zoom_controls: Control = null
var is_mobile := false

# Room view restriction — 180° horizontal clamp when node type is "room"
var is_room_view := false
var room_base_yaw := 0.0

# Street View transition state
var last_click_pos := Vector3.ZERO
var pano_orig_transform: Transform3D
var pano_back_orig_transform: Transform3D
var transition_tween: Tween
var fov_cone_node: Node2D = null

# --- QUEST MARKER STATE ---
var quest_marker_btn: Button = null
var quest_dialog: PanelContainer = null
var current_quest_node_data: Dictionary = {}

# --- ROUTE / FEEDBACK STATE ---
var route_navigator: RouteNavigator = null
var feedback_panel: FeedbackPanel = null
var route_line_big: Line2D = null
var destination_pin: PanelContainer = null
var destination_pin_label: Label = null

func _ready() -> void:
	api_base_url = Global.api_base_url
	pano_base_url = Global.pano_base_url
	_bind_nodes()
	_initialize_material()
	_setup_connections()
	
	# Initialize FOV Cone
	fov_cone_node = FOVCone.new()
	var map_texture_node = get_node_or_null("%MapTexture")
	if map_texture_node:
		map_texture_node.add_child(fov_cone_node)
		map_texture_node.move_child(fov_cone_node, 0)
	
	# Allow rotation (default portrait but sensor-based)
	Global.set_sensor()
	
	Global.register_buttons(self)
	
	# Detect mobile BEFORE _update_layout so the first layout pass is correct
	is_mobile = Global.is_mobile
	
	Global.orientation_changed.connect(_update_layout)
	_update_layout(Global.is_portrait)
	
	# Hide zoom buttons on mobile (pinch-to-zoom replaces them)
	if is_mobile and zoom_controls:
		zoom_controls.visible = false
	
	loading_indicator.text = "Connecting..."
	loading_indicator.visible = true
	
	# Initial rotation state
	target_yaw = camera.rotation_degrees.y
	target_pitch = camera.rotation_degrees.x
	yaw = target_yaw
	pitch = target_pitch
	
	# Initialize zoom
	target_fov = default_fov
	camera.fov = default_fov
	
	# Store original transforms to preserve mirrored Z-axis during transitions
	pano_orig_transform = pano_sphere.transform
	pano_back_orig_transform = pano_sphere_back.transform
	
	_setup_mouse_indicator()
	_setup_quest_marker()
	_setup_navigation_ui()
	
	fetch_all_nodes()

func _notification(what: int) -> void:
	# Restore landscape when this scene is removed (navigating to any other scene)
	if what == NOTIFICATION_PREDELETE:
		Global.set_landscape()

func _process(delta: float) -> void:
	# Room view: clamp to 180° horizontal before interpolation
	if is_room_view:
		target_yaw = clamp(target_yaw, room_base_yaw - 90.0, room_base_yaw + 90.0)
		target_pitch = clamp(target_pitch, -60.0, 60.0)
	
	# Smoothly interpolate rotation (slow, cinematic damping for turns, snappy for manual drag)
	var active_damping = damping if is_dragging else turn_damping
	yaw = lerp_angle(deg_to_rad(yaw), deg_to_rad(target_yaw), active_damping * delta)
	pitch = lerp(pitch, target_pitch, active_damping * delta)
	
	yaw = rad_to_deg(yaw)
	camera.rotation_degrees = Vector3(pitch, yaw, 0)
	
	if mini_map:
		mini_map.update_rotation(yaw)
	if campus_map and campus_map.has_method("update_player_rotation"):
		var rot_offset: float = mini_map.rotation_offset if mini_map else 178.0
		campus_map.update_player_rotation(-(yaw + rot_offset))
	
	if map_open and fov_cone_node:
		var normal_angle = wrapf(-yaw, 0.0, 360.0)
		fov_cone_node.angle = normal_angle + 90.0
		fov_cone_node.fov_width = camera.fov
		fov_cone_node.queue_redraw()
	
	# Smooth zoom interpolation
	camera.fov = lerp(camera.fov, target_fov, damping * delta)
	_update_zoom_label()
	
	_update_compass()
	_update_hotspot_hovers()
	_update_mouse_indicator()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()

func _update_hotspot_hovers():
	var screen_pos = get_viewport().get_mouse_position()
	var from = camera.project_ray_origin(screen_pos)
	var to = from + camera.project_ray_normal(screen_pos) * 50.0
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true
	
	var result = space_state.intersect_ray(query)
	var current_hotspot = null
	if result and result.collider.has_meta("target_node_id"):
		current_hotspot = result.collider
	
	if current_hotspot != hovered_hotspot:
		if hovered_hotspot:
			_set_hotspot_highlight(hovered_hotspot, false)
		hovered_hotspot = current_hotspot
		if hovered_hotspot:
			_set_hotspot_highlight(hovered_hotspot, true)

func _set_hotspot_highlight(hotspot: Area3D, highlighted: bool):
	var visuals = hotspot.get_node_or_null("Visuals")
	if visuals:
		_apply_highlight_recursive(visuals, highlighted)
	
	var label = hotspot.get_node_or_null("Label3D")
	if label and label is Label3D:
		var target_scale = Vector3.ONE if not highlighted else Vector3.ONE * 1.1
		var tween = create_tween()
		tween.tween_property(label, "scale", target_scale, 0.15).set_trans(Tween.TRANS_SINE)

func _apply_highlight_recursive(node: Node, highlighted: bool):
	if node is MeshInstance3D:
		var mat = node.get_active_material(0)
		if mat is StandardMaterial3D:
			var is_ring = "Ring" in node.name
			var base_alpha = 0.35 if is_ring else 0.85
			var high_alpha = 0.6 if is_ring else 1.0
			
			var default_color = Color(1.0, 0.45, 0.0, base_alpha) # High-contrast Neon Orange
			var hover_color = Color(0.0, 0.9, 1.0, high_alpha)    # Neon Cyan
			
			var target_color = default_color if not highlighted else hover_color
			var target_energy = 0.4 if not highlighted else 1.8
			
			var tween = create_tween()
			tween.set_parallel(true)
			tween.tween_property(mat, "albedo_color", target_color, 0.2)
			
			mat.emission_enabled = true
			var emission_color = Color(1.0, 0.45, 0.0) if not highlighted else Color(0.0, 0.9, 1.0)
			tween.tween_property(mat, "emission", emission_color, 0.2)
			tween.tween_property(mat, "emission_energy_multiplier", target_energy, 0.2)
	
	for child in node.get_children():
		_apply_highlight_recursive(child, highlighted)

func _bind_nodes():
	# Internal helper to ensure all @export nodes are assigned
	if not camera: camera = $Camera3D
	if not pano_sphere: pano_sphere = $PanoSphere
	if not pano_sphere_back: pano_sphere_back = $PanoSphereBack
	if not api_loader:
		api_loader = get_node_or_null("ApiLoader")
	if not image_loader: image_loader = $ImageDownloader
	if not connection_loader: connection_loader = $ConnectionLoader
	
	if not location_label: location_label = $UI/HUD/BottomBar/HBoxContainer/LocationLabel
	if not loading_indicator: loading_indicator = $UI/HUD/BottomBar/HBoxContainer/LoadingIndicator
	if not compass_label: compass_label = $UI/HUD/TopBar/HBoxContainer/CompassLabel
	if not node_count_label: node_count_label = $UI/HUD/TopBar/HBoxContainer/NodeCountLabel
	if not map_panel: map_panel = $UI/MapPanel
	if not campus_map: campus_map = get_node_or_null("UI/MapPanel/VBoxContainer/CampusMap")
	if not map_nodes_parent: map_nodes_parent = $UI/MapPanel/VBoxContainer/MapScrollContainer/MapAspectRatio/MapTexture/MapNodes
	if not current_location_pin: current_location_pin = $UI/MapPanel/VBoxContainer/MapScrollContainer/MapAspectRatio/MapTexture/CurrentPin
	if not zoom_label: zoom_label = get_node_or_null("UI/HUD/ZoomControls/ZoomLabel")
	zoom_controls = get_node_or_null("UI/HUD/ZoomControls")
	
	if not search_panel: search_panel = $UI/SearchPanel
	if not search_field: search_field = $UI/SearchPanel/VBox/SearchField
	if not search_results_list: search_results_list = $UI/SearchPanel/VBox/ResultsScroll/ResultsList
	if not search_details_panel: search_details_panel = $UI/SearchPanel/VBox/DetailsPanel
	if not search_landmark_name: search_landmark_name = $UI/SearchPanel/VBox/DetailsPanel/LandmarkName
	if not search_schedule_label: search_schedule_label = $UI/SearchPanel/VBox/DetailsPanel/ScheduleLabel
	if not search_description_label: search_description_label = $UI/SearchPanel/VBox/DetailsPanel/DescriptionLabel
	if not search_view_3d_btn: search_view_3d_btn = $UI/SearchPanel/VBox/DetailsPanel/ViewIn3DButton
	if not search_results_count_label: search_results_count_label = $UI/SearchPanel/VBox/ResultsLabel
	if not schedule_loader: schedule_loader = get_node_or_null("ScheduleLoader")

	# Programmatically create the container for schedule buttons
	if search_details_panel and search_schedule_label:
		var container_name = "ScheduleButtonsContainer"
		var container = search_details_panel.get_node_or_null(container_name)
		if not container:
			container = VBoxContainer.new()
			container.name = container_name
			container.add_theme_constant_override("separation", 6)
			search_details_panel.add_child(container)
			# Move it to be directly below search_schedule_label
			var label_index = search_schedule_label.get_index()
			search_details_panel.move_child(container, label_index + 1)
		schedule_buttons_container = container

	# Programmatically create the HUD Schedule button
	var bottom_hbox = get_node_or_null("UI/HUD/BottomBar/HBoxContainer")
	if bottom_hbox and location_label:
		var btn_name = "HUDScheduleButton"
		var btn = bottom_hbox.get_node_or_null(btn_name)
		if not btn:
			btn = Button.new()
			btn.name = btn_name
			btn.text = "📅 Schedule"
			btn.tooltip_text = "View schedule for the current location"
			
			# Style the button to match the premium theme
			var sb_normal = StyleBoxFlat.new()
			sb_normal.bg_color = Color(0.08, 0.22, 0.42, 0.9)
			sb_normal.border_width_left = 1
			sb_normal.border_width_top = 1
			sb_normal.border_width_right = 1
			sb_normal.border_width_bottom = 1
			sb_normal.border_color = Color(0.3, 0.6, 1, 0.7)
			sb_normal.corner_radius_top_left = 6
			sb_normal.corner_radius_top_right = 6
			sb_normal.corner_radius_bottom_left = 6
			sb_normal.corner_radius_bottom_right = 6
			sb_normal.set_content_margin_all(6)
			
			var sb_hover = sb_normal.duplicate()
			sb_hover.bg_color = Color(0.12, 0.32, 0.6, 1.0)
			
			btn.add_theme_stylebox_override("normal", sb_normal)
			btn.add_theme_stylebox_override("hover", sb_hover)
			btn.add_theme_stylebox_override("pressed", sb_normal)
			
			bottom_hbox.add_child(btn)
			# Move it to be just after LocationLabel
			var loc_index = location_label.get_index()
			bottom_hbox.move_child(btn, loc_index + 1)
			
		hud_schedule_btn = btn
		if not hud_schedule_btn.pressed.is_connected(_on_hud_schedule_pressed):
			hud_schedule_btn.pressed.connect(_on_hud_schedule_pressed)
			hud_schedule_btn.pressed.connect(Global.play_click)

func _initialize_material():
	if pano_sphere and pano_sphere.mesh is SphereMesh:
		pano_sphere.mesh.radial_segments = 128
		pano_sphere.mesh.rings = 64
	if pano_sphere_back and pano_sphere_back.mesh is SphereMesh:
		pano_sphere_back.mesh.radial_segments = 128
		pano_sphere_back.mesh.rings = 64

	var mat_front = StandardMaterial3D.new()
	mat_front.cull_mode = BaseMaterial3D.CULL_FRONT
	mat_front.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_front.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_front.render_priority = -1 
	mat_front.albedo_color = Color.BLACK # Start black to avoid white flash
	mat_front.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	pano_sphere.set_surface_override_material(0, mat_front)
	
	var mat_back = StandardMaterial3D.new()
	mat_back.cull_mode = BaseMaterial3D.CULL_FRONT
	mat_back.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_back.render_priority = -2 
	mat_back.albedo_color = Color.BLACK
	mat_back.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	pano_sphere_back.set_surface_override_material(0, mat_back)

func _setup_connections():
	if not api_loader.request_completed.is_connected(_on_api_data_received):
		api_loader.request_completed.connect(_on_api_data_received)
	if not image_loader.request_completed.is_connected(_on_image_downloaded):
		image_loader.request_completed.connect(_on_image_downloaded)
	if not connection_loader.request_completed.is_connected(_on_connections_received):
		connection_loader.request_completed.connect(_on_connections_received)
	
	# UI Buttons
	var map_btn = get_node_or_null("UI/HUD/TopBar/HBoxContainer/MapButton")
	if map_btn and not map_btn.pressed.is_connected(toggle_map):
		map_btn.pressed.connect(toggle_map)
	
	if mini_map and mini_map.has_signal("clicked"):
		if not mini_map.clicked.is_connected(open_map):
			mini_map.clicked.connect(open_map)
			mini_map.clicked.connect(Global.play_click)
	
	var back_btn = get_node_or_null("UI/HUD/TopBar/HBoxContainer/BackButton")
	if back_btn and not back_btn.pressed.is_connected(_go_back):
		back_btn.pressed.connect(_go_back)
	
	var close_btn = get_node_or_null("UI/MapPanel/VBoxContainer/MapHeader/CloseMapButton")
	if close_btn and not close_btn.pressed.is_connected(close_map):
		close_btn.pressed.connect(close_map)
	
	# Search UI
	var search_btn = get_node_or_null("UI/HUD/TopBar/HBoxContainer/SearchButton")
	if search_btn and not search_btn.pressed.is_connected(toggle_search):
		search_btn.pressed.connect(toggle_search)
	
	var close_search_btn = get_node_or_null("UI/SearchPanel/VBox/SearchHeader/CloseSearchButton")
	if close_search_btn and not close_search_btn.pressed.is_connected(close_search):
		close_search_btn.pressed.connect(close_search)
	
	if search_field and not search_field.text_changed.is_connected(_on_search_text_changed):
		search_field.text_changed.connect(_on_search_text_changed)
	if search_view_3d_btn and not search_view_3d_btn.pressed.is_connected(_on_search_view_3d_pressed):
		search_view_3d_btn.pressed.connect(_on_search_view_3d_pressed)
	if schedule_loader and not schedule_loader.request_completed.is_connected(_on_schedule_loaded):
		schedule_loader.request_completed.connect(_on_schedule_loaded)
	
	# Zoom buttons
	var zoom_in_btn = get_node_or_null("UI/HUD/ZoomControls/ZoomInButton")
	if zoom_in_btn and not zoom_in_btn.pressed.is_connected(zoom_in):
		zoom_in_btn.pressed.connect(zoom_in)
	var zoom_out_btn = get_node_or_null("UI/HUD/ZoomControls/ZoomOutButton")
	if zoom_out_btn and not zoom_out_btn.pressed.is_connected(zoom_out):
		zoom_out_btn.pressed.connect(zoom_out)
	var zoom_reset_btn = get_node_or_null("UI/HUD/ZoomControls/ZoomResetButton")
	if zoom_reset_btn and not zoom_reset_btn.pressed.is_connected(zoom_reset):
		zoom_reset_btn.pressed.connect(zoom_reset)


func _setup_mouse_indicator():
	if is_mobile: return
	
	mouse_indicator = HOTSPOT_SCENE.instantiate()
	add_child(mouse_indicator)
	mouse_indicator.visible = false
	
	# Disable collision so it doesn't block raycasts to real hotspots
	var col = mouse_indicator.get_node_or_null("CollisionShape3D")
	if col: col.disabled = true
	
	# Hide label for the dynamic indicator
	var label = mouse_indicator.get_node_or_null("Label3D")
	if label: label.visible = false
	
	# Visual tweak to distinguish it
	var visuals = mouse_indicator.get_node_or_null("Visuals")
	if visuals:
		visuals.scale = Vector3.ONE * 0.9 # Slightly larger than before
		_apply_highlight_recursive(visuals, true)
		# Ensure it's perfectly flat on the ground
		visuals.rotation_degrees.x = 0

# --- NETWORK LOGIC ---

func fetch_all_nodes():
	if Global.is_preloaded:
		nodes_data = Global.nodes_data
		image_cache = Global.image_cache
		connection_cache = Global.connection_cache
		
		node_count_label.text = str(nodes_data.size()) + " Locations"
		

		
		if map_panel and map_panel.visible:
			_spawn_map_nodes()
		if nodes_data.size() > 0:
			var first_id = nodes_data.keys()[0]
			load_location(first_id)
	else:
		api_loader.request(api_base_url + "api.php")


func _on_api_data_received(_result, response_code, _headers, body):
	if response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json:
			nodes_data.clear()
			for node in json:
				var nid = int(node["id"])
				nodes_data[nid] = node
				
			node_count_label.text = str(nodes_data.size()) + " Locations"
			

			
			if map_panel and map_panel.visible:
				_spawn_map_nodes()
			if nodes_data.size() > 0:
				var first_id = nodes_data.keys()[0]
				load_location(first_id)
	else:
		loading_indicator.text = "⚠ Connection Failed (%d)" % response_code


func _on_image_downloaded(_result, response_code, _headers, body):
	if response_code == 200:
		var image = Image.new()
		var error = image.load_jpg_from_buffer(body)
		if error != OK: error = image.load_png_from_buffer(body)

		if error == OK:
			image.generate_mipmaps()
			var tex = ImageTexture.create_from_image(image)
			var path = nodes_data[loading_node_id]["photo_path"]
			Global.cache_texture_in_memory(path, tex)
			image_cache = Global.image_cache
			Global.save_image_to_disk_cache(path, body)

			_apply_texture(tex)
		else:
			loading_indicator.text = "⚠ Image Format Error"
	else:
		loading_indicator.text = "⚠ Image Failed (%d)" % response_code

func _apply_texture(new_tex: Texture2D):
	if transition_tween and transition_tween.is_valid():
		transition_tween.kill()
	
	var mat_front = pano_sphere.get_active_material(0)
	var target_id = loading_node_id
	
	# --- FIRST LOAD: no previous scene, fade in smoothly ---
	if mat_front.albedo_texture == null:
		camera.position = Vector3.ZERO
		_finalize_navigation(target_id)
		mat_front.albedo_texture = new_tex
		mat_front.albedo_color = Color(1, 1, 1, 0)
		pano_sphere.visible = true
		if pano_sphere_back: pano_sphere_back.visible = false
		
		transition_tween = create_tween()
		transition_tween.tween_property(mat_front, "albedo_color:a", 1.0, 0.4)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		return
	
	var snap_fov = target_fov
	transition_tween = create_tween()

	# =========================================================================
	# 1. FORWARD MOVEMENT TRANSITION EFFECT (ARROWS REMAIN 100% FIXED IN PLACE)
	# =========================================================================
	if current_nav_direction == 1 and current_move_dir != Vector3.ZERO:
		camera.position = Vector3.ZERO
		var zoomed_in_fov = max(snap_fov - 8.0, min_fov)
		
		# Step 1: Smooth forward FOV surge towards the arrow (0.35s)
		# Camera position stays at Vector3.ZERO so arrow stays completely fixed in place
		transition_tween.tween_property(self, "target_fov", zoomed_in_fov, 0.35)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
		# Step 2: Swap texture at peak of surge and finalize navigation
		transition_tween.chain().tween_callback(func():
			mat_front.albedo_texture = new_tex
			mat_front.albedo_color = Color(1, 1, 1, 1)
			if pano_sphere_back: pano_sphere_back.visible = false
			camera.position = Vector3.ZERO
			_finalize_navigation(target_id)
		)
		
		# Step 3: Smoothly ease FOV back to normal view (0.40s)
		transition_tween.chain().tween_property(self, "target_fov", snap_fov, 0.40)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# =========================================================================
	# 2. BACKWARD MOVEMENT TRANSITION EFFECT (ARROWS REMAIN 100% FIXED IN PLACE)
	# =========================================================================
	elif current_nav_direction == -1 and current_move_dir != Vector3.ZERO:
		camera.position = Vector3.ZERO
		var pulled_fov = min(snap_fov + 6.0, max_fov)
		
		# Step 1: Smooth backward FOV pull (0.35s)
		transition_tween.tween_property(self, "target_fov", pulled_fov, 0.35)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
		# Step 2: Swap texture at peak of pull and finalize navigation
		transition_tween.chain().tween_callback(func():
			mat_front.albedo_texture = new_tex
			mat_front.albedo_color = Color(1, 1, 1, 1)
			if pano_sphere_back: pano_sphere_back.visible = false
			camera.position = Vector3.ZERO
			_finalize_navigation(target_id)
		)
		
		# Step 3: Smoothly ease FOV back to normal view (0.40s)
		transition_tween.chain().tween_property(self, "target_fov", snap_fov, 0.40)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# =========================================================================
	# 3. LEFT AND RIGHT MOVEMENTS (KEEP EXISTING TRANSITIONS AS THEY ARE)
	# =========================================================================
	else:
		camera.position = Vector3.ZERO
		var zoomed_in_fov = max(snap_fov - 6.0, min_fov)
		
		# Step 1: Smoothly push forward towards the arrow (0.12s)
		transition_tween.tween_property(self, "target_fov", zoomed_in_fov, 0.12)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		
		# Step 2: At peak of forward push, swap texture and finalize navigation
		transition_tween.chain().tween_callback(func():
			mat_front.albedo_texture = new_tex
			mat_front.albedo_color = Color(1, 1, 1, 1)
			if pano_sphere_back: pano_sphere_back.visible = false
			camera.position = Vector3.ZERO
			_finalize_navigation(target_id)
		)
		
		# Step 3: Smoothly ease FOV back to normal view (0.16s)
		transition_tween.chain().tween_property(self, "target_fov", snap_fov, 0.16)\
			.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _finalize_navigation(node_id: int):
	var data = nodes_data[node_id]
	current_node_id = node_id
	
	# 1. Update Rotation / Heading
	if data.has("heading") and data["heading"] != null:
		pano_sphere.rotation_degrees.y = -float(data["heading"])
	
	# 2. Update Metadata
	var node_type = data.get("type", data.get("node_type", "")).to_lower()
	is_room_view = (node_type == "room")
	
	# 3. Update UI
	location_label.text = data["display_name"]
	loading_indicator.visible = false
	if hud_schedule_btn:
		hud_schedule_btn.visible = (node_id != -1)
	
	# Advance active route (before hotspots so the next-hop arrow is marked)
	if route_navigator:
		route_navigator.on_arrived(node_id)
	
	# 4. Handle Hotspots & Automatically Align to Face the Next Arrow
	clear_hotspots()
	if connection_cache.has(node_id):
		var conns = connection_cache[node_id]
		for conn in conns:
			spawn_hotspot(conn["to_node_id"], conn["direction_angle"])
		_prefetch_neighbor_nodes(conns)
		_align_to_forward_path(node_id, previous_node_id)
	
	if is_room_view:
		room_base_yaw = target_yaw
	
	# Update MiniMap position & rotation
	var mx = float(data.get("map_x", 0))
	var my = float(data.get("map_y", 0))
	if mini_map:
		mini_map.update_player_position(mx, my)
		mini_map.update_rotation(yaw)
	if campus_map and campus_map.has_method("update_player_position"):
		campus_map.update_player_position(mx, my)
	if campus_map and campus_map.has_method("update_player_rotation"):
		var rot_offset: float = mini_map.rotation_offset if mini_map else 178.0
		campus_map.update_player_rotation(-(yaw + rot_offset))
	
	# 5. Update Quest Marker
	_update_quest_marker(data)

func _on_connections_received(_result, response_code, _headers, body):
	if response_code == 200:
		var connections = JSON.parse_string(body.get_string_from_utf8())
		if connections != null:
			# Use connection_request_node_id to avoid caching under the wrong key
			# if loading_node_id changed while the HTTP request was in flight
			var req_id = connection_request_node_id
			connection_cache[req_id] = connections
			# Only spawn hotspots if we're still on the node that was requested
			if req_id == current_node_id:
				for conn in connections:
					spawn_hotspot(conn["to_node_id"], conn["direction_angle"])
				_prefetch_neighbor_nodes(connections)
				_align_to_forward_path(current_node_id, previous_node_id)
	else:
		print("Hotspots failed: ", response_code)

func _align_to_forward_path(node_id: int, from_id: int) -> void:
	if not connection_cache.has(node_id):
		return
		
	var conns: Array = connection_cache[node_id]
	if conns.is_empty():
		return
		
	var target_angle: float = -999.0
	
	# 1. If an active route is guiding the player, face the next hop arrow!
	if route_navigator and route_navigator.is_active():
		var next_id = route_navigator.next_hop()
		if next_id != -1:
			for c in conns:
				if int(c.get("to_node_id", -1)) == next_id:
					target_angle = float(c.get("direction_angle", 0))
					break
					
	# 2. Otherwise, find forward connection(s) to automatically face the NEXT arrow!
	if target_angle == -999.0:
		var forward_conns: Array = []
		var back_angle: float = -999.0
		for c in conns:
			var to_id = int(c.get("to_node_id", -1))
			if from_id != -1 and to_id == from_id:
				back_angle = float(c.get("direction_angle", 0))
			else:
				forward_conns.append(c)
				
		if not forward_conns.is_empty():
			if forward_conns.size() == 1:
				# Exactly one forward connection along the path: turn and face this next arrow!
				target_angle = float(forward_conns[0].get("direction_angle", 0))
			else:
				# Multiple forward connections (e.g. fork or hallway intersection):
				if back_angle != -999.0:
					# Continue straight ahead in direction of travel (180 deg from entry)
					var ideal_forward = wrapf(back_angle + 180.0, 0.0, 360.0)
					var best_diff: float = 999.0
					var best_angle: float = float(forward_conns[0].get("direction_angle", 0))
					for fc in forward_conns:
						var a = float(fc.get("direction_angle", 0))
						var diff = absf(wrapf(a - ideal_forward, -180.0, 180.0))
						if diff < best_diff:
							best_diff = diff
							best_angle = a
					target_angle = best_angle
				else:
					target_angle = float(forward_conns[0].get("direction_angle", 0))
		elif back_angle != -999.0:
			# Dead end / only connection is back to entry: face into the room (opposite the door)
			target_angle = wrapf(back_angle + 180.0, 0.0, 360.0)
			
	if target_angle != -999.0:
		var rad = deg_to_rad(90.0 - target_angle)
		var look_dir = Vector3(-cos(rad), 0.0, sin(rad))
		if look_dir.length_squared() > 0.01:
			var target_transform = Transform3D.IDENTITY.looking_at(look_dir, Vector3.UP)
			var arrow_yaw = rad_to_deg(target_transform.basis.get_euler().y)
			target_yaw = wrapf(arrow_yaw, -180.0, 180.0)
			target_pitch = 0.0

func _prefetch_neighbor_nodes(conns: Array) -> void:
	prefetch_queue.clear()
	for conn in conns:
		var target_id = int(conn.get("to_node_id", -1))
		if nodes_data.has(target_id):
			var path = nodes_data[target_id].get("photo_path", "")
			if path != "" and not Global.has_image_in_disk_cache(path):
				if not prefetch_queue.has(path):
					prefetch_queue.append(path)
	_pump_prefetch()

func _pump_prefetch() -> void:
	if prefetch_busy or prefetch_queue.is_empty():
		return
	if not prefetch_loader:
		prefetch_loader = HTTPRequest.new()
		prefetch_loader.name = "PrefetchLoader"
		prefetch_loader.timeout = 25.0
		add_child(prefetch_loader)
		prefetch_loader.request_completed.connect(_on_prefetch_downloaded)
		
	var next_path = prefetch_queue.pop_front()
	if Global.has_image_in_disk_cache(next_path):
		_pump_prefetch()
		return
		
	prefetch_busy = true
	current_prefetch_path = next_path
	var url = pano_base_url + next_path
	var err = prefetch_loader.request(url)
	if err != OK:
		prefetch_busy = false
		current_prefetch_path = ""
		_pump_prefetch()

func _on_prefetch_downloaded(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	prefetch_busy = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		if body.size() > 4096 and current_prefetch_path != "":
			Global.save_image_to_disk_cache(current_prefetch_path, body)
			print("[Prefetch] Successfully cached neighbor photo: ", current_prefetch_path)
	current_prefetch_path = ""
	_pump_prefetch()


# --- MAP SYSTEM ---

func _shorten_name(full_name: String) -> String:
	if full_name.length() <= 10:
		return full_name
	return full_name.substr(0, 9) + "…"


func _update_map_highlight():
	for nid in map_node_buttons:
		var btn = map_node_buttons[nid]
		if nid == current_node_id:
			var stylebox_active = StyleBoxFlat.new()
			stylebox_active.bg_color = Color(0.15, 0.5, 0.9, 1.0)
			stylebox_active.border_width_left = 2
			stylebox_active.border_width_right = 2
			stylebox_active.border_width_top = 2
			stylebox_active.border_width_bottom = 2
			stylebox_active.border_color = Color(0.5, 0.85, 1.0, 1.0)
			stylebox_active.corner_radius_top_left = 4
			stylebox_active.corner_radius_top_right = 4
			stylebox_active.corner_radius_bottom_left = 4
			stylebox_active.corner_radius_bottom_right = 4
			btn.add_theme_stylebox_override("normal", stylebox_active)
		else:
			var stylebox_normal = StyleBoxFlat.new()
			stylebox_normal.bg_color = Color(0.1, 0.15, 0.25, 0.85)
			stylebox_normal.border_width_left = 1
			stylebox_normal.border_width_right = 1
			stylebox_normal.border_width_top = 1
			stylebox_normal.border_width_bottom = 1
			stylebox_normal.border_color = Color(0.3, 0.5, 0.8, 0.6)
			stylebox_normal.corner_radius_top_left = 4
			stylebox_normal.corner_radius_top_right = 4
			stylebox_normal.corner_radius_bottom_left = 4
			stylebox_normal.corner_radius_bottom_right = 4
			btn.add_theme_stylebox_override("normal", stylebox_normal)

func toggle_map():
	if map_open:
		close_map()
	else:
		open_map()

func open_map():
	map_open = true
	map_panel.visible = true
	if zoom_controls and not is_mobile: zoom_controls.visible = false
	if campus_map and campus_map.has_method("update_player_position") and nodes_data.has(current_node_id):
		var d = nodes_data[current_node_id]
		campus_map.update_player_position(float(d.get("map_x", 0)), float(d.get("map_y", 0)))
		var rot_offset: float = mini_map.rotation_offset if mini_map else 178.0
		campus_map.update_player_rotation(-(yaw + rot_offset))
	_spawn_map_nodes()
	_update_map_pin()

func close_map():
	map_open = false
	map_panel.visible = false
	if zoom_controls and not is_mobile: zoom_controls.visible = true

# --- SEARCH SYSTEM ---

func toggle_search():
	if search_open:
		close_search()
	else:
		open_search()

func open_search():
	close_map()
	search_open = true
	search_panel.visible = true
	if zoom_controls and not is_mobile: zoom_controls.visible = false
	search_field.grab_focus()
	_update_search_results(search_field.text)

func close_search():
	search_open = false
	search_panel.visible = false
	if zoom_controls and not is_mobile: zoom_controls.visible = true

func _on_search_text_changed(new_text: String):
	_update_search_results(new_text)

func _update_search_results(query: String):
	# Clear old results
	for child in search_results_list.get_children():
		child.queue_free()
	
	search_details_panel.visible = false
	
	if query.strip_edges() == "":
		search_results_count_label.text = "Type to search by name, schedule, or description..."
		return

	var results = []
	var q = query.to_lower()
	
	for nid in nodes_data:
		var data = nodes_data[nid]
		var disp_name = data.get("display_name", "").to_lower()
		var schedule = str(data.get("schedule", "")).to_lower()
		var description = str(data.get("description", "")).to_lower()
		
		if q in disp_name or q in schedule or q in description:
			results.append(nid)
	
	search_results_count_label.text = str(results.size()) + " Results Found"
	
	for nid in results:
		var data = nodes_data[nid]
		var btn = Button.new()
		btn.text = data.get("display_name", "Unknown Landmark")
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.custom_minimum_size.y = 56 if is_portrait else 40
		btn.add_theme_font_size_override("font_size", 16 if is_portrait else 13)
		btn.pressed.connect(_show_landmark_details.bind(nid))
		btn.pressed.connect(Global.play_click)
		
		# Consistent styling
		var sb = StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.15, 0.25, 0.6)
		sb.set_content_margin_all(8)
		btn.add_theme_stylebox_override("normal", sb)
		
		search_results_list.add_child(btn)

func _show_landmark_details(nid: int):
	selected_search_id = nid
	var data = nodes_data[nid]
	
	search_landmark_name.text = data.get("display_name", "Unknown Landmark")
	search_description_label.text = str(data.get("description", "No description available."))
	search_details_panel.visible = true
	
	if Global.is_preloaded and Global.schedule_cache.has(nid):
		_display_schedule_data(Global.schedule_cache[nid])
	else:
		search_schedule_label.text = "📅 Loading schedule..."
		if schedule_buttons_container:
			for child in schedule_buttons_container.get_children():
				child.queue_free()
		
		# Fetch live schedule from backend
		if schedule_loader:
			schedule_loader.cancel_request()
			schedule_loader.request(api_base_url + "get_schedule.php?node_id=" + str(nid))
		else:
			search_schedule_label.text = "📅 Schedule: No schedule available"

func _on_schedule_loaded(_result, response_code, _headers, body):
	if response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json != null and json is Array:
			var nid = selected_search_id if selected_search_id != -1 else current_node_id
			if nid != -1:
				Global.schedule_cache[nid] = json
			_display_schedule_data(json)
			return
	
	_display_schedule_data([])

func _display_schedule_data(json: Array):
	if schedule_buttons_container:
		for child in schedule_buttons_container.get_children():
			child.queue_free()
			
	var landmark_name = "Unknown Location"
	var nid = selected_search_id if selected_search_id != -1 else current_node_id
	if nid != -1 and nodes_data.has(nid):
		landmark_name = nodes_data[nid].get("display_name", "Unknown Location")
		
	if json and json is Array and json.size() > 0:
		if show_schedule_popup_on_load:
			show_schedule_popup_on_load = false
			_open_weekly_schedule_popup(landmark_name, json)
			
		search_schedule_label.text = "📅 Weekly Class Program Available:"
		
		var open_btn = Button.new()
		open_btn.text = "📅 View Weekly Class Program Table"
		open_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
		open_btn.custom_minimum_size.y = 44
		open_btn.add_theme_font_size_override("font_size", 13)
		
		var sb_normal = StyleBoxFlat.new()
		sb_normal.bg_color = Color(0.08, 0.32, 0.18, 0.85)
		sb_normal.border_width_left = 3
		sb_normal.border_color = Color(0.3, 0.8, 0.4, 0.9)
		sb_normal.set_content_margin_all(8)
		sb_normal.corner_radius_top_left = 6
		sb_normal.corner_radius_top_right = 6
		sb_normal.corner_radius_bottom_left = 6
		sb_normal.corner_radius_bottom_right = 6
		
		var sb_hover = sb_normal.duplicate()
		sb_hover.bg_color = Color(0.12, 0.45, 0.25, 0.9)
		sb_hover.border_color = Color(0.5, 1.0, 0.6, 1.0)
		
		open_btn.add_theme_stylebox_override("normal", sb_normal)
		open_btn.add_theme_stylebox_override("hover", sb_hover)
		open_btn.add_theme_stylebox_override("pressed", sb_normal)
		
		var current_json = json
		open_btn.pressed.connect(func():
			_open_weekly_schedule_popup(landmark_name, current_json)
		)
		open_btn.pressed.connect(Global.play_click)
		
		if schedule_buttons_container:
			schedule_buttons_container.add_child(open_btn)
	else:
		if show_schedule_popup_on_load:
			show_schedule_popup_on_load = false
			_show_no_schedule_alert(landmark_name)
		search_schedule_label.text = "📅 No schedule available"

func _on_search_view_3d_pressed():
	if selected_search_id != -1:
		close_search()
		load_location(selected_search_id)

func _on_hud_schedule_pressed():
	if current_node_id != -1:
		var landmark_name = "Unknown Location"
		if nodes_data.has(current_node_id):
			landmark_name = nodes_data[current_node_id].get("display_name", "Unknown Location")
			
		if Global.is_preloaded and Global.schedule_cache.has(current_node_id):
			var json = Global.schedule_cache[current_node_id]
			if json and json is Array and json.size() > 0:
				_open_weekly_schedule_popup(landmark_name, json)
			else:
				_show_no_schedule_alert(landmark_name)
		else:
			show_schedule_popup_on_load = true
			if schedule_loader:
				schedule_loader.cancel_request()
				schedule_loader.request(api_base_url + "get_schedule.php?node_id=" + str(current_node_id))

func _on_schedule_item_pressed(nid: int):
	if nid != -1:
		close_search()
		load_location(nid)


func _parse_time_to_float(time_str: String) -> float:
	var parts = time_str.split("-")
	if parts.size() == 0: return 0.0
	var start_part = parts[0].strip_edges().to_upper()
	
	var is_pm = "PM" in start_part
	var is_nn = "NN" in start_part
	start_part = start_part.replace("AM", "").replace("PM", "").replace("NN", "").strip_edges()
	
	var time_parts = start_part.split(":")
	if time_parts.size() == 0: return 0.0
	
	var hour = float(time_parts[0])
	var minute = 0.0
	if time_parts.size() > 1:
		minute = float(time_parts[1])
		
	if hour == 12.0 and not is_pm and not is_nn:
		hour = 0.0
	elif hour != 12.0 and is_pm:
		hour += 12.0
		
	return hour + (minute / 60.0)

func _show_no_schedule_alert(location_name: String):
	if active_schedule_popup != null:
		active_schedule_popup.queue_free()
		
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.4)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	get_node("UI").add_child(overlay)
	active_schedule_popup = overlay
	
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			Global.play_click()
			overlay.queue_free()
			active_schedule_popup = null
	)
	
	var panel = PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -180
	panel.offset_right = 180
	panel.offset_top = -70
	panel.offset_bottom = 70
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.99, 0.95)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(1.0, 1.0, 1.0, 0.9)
	style.corner_radius_top_left = 12
	style.corner_radius_top_right = 12
	style.corner_radius_bottom_left = 12
	style.corner_radius_bottom_right = 12
	panel.add_theme_stylebox_override("panel", style)
	overlay.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	panel.add_child(margin)
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	margin.add_child(vbox)
	
	var label = Label.new()
	label.text = "📅 No Weekly Schedule\n\nThere is no class program scheduled for %s." % location_name
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 13)
	label.add_theme_color_override("font_color", Color(0.1, 0.12, 0.2))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(label)
	
	var btn = Button.new()
	btn.text = "OK"
	btn.custom_minimum_size = Vector2(80, 32)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.08, 0.22, 0.42, 0.9)
	sb.corner_radius_top_left = 4
	sb.corner_radius_top_right = 4
	sb.corner_radius_bottom_left = 4
	sb.corner_radius_bottom_right = 4
	btn.add_theme_stylebox_override("normal", sb)
	vbox.add_child(btn)
	
	btn.pressed.connect(func():
		Global.play_click()
		overlay.queue_free()
		active_schedule_popup = null
	)

func _open_weekly_schedule_popup(landmark_name: String, json: Array):
	if active_schedule_popup != null:
		active_schedule_popup.queue_free()
		
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.5)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	get_node("UI").add_child(overlay)
	active_schedule_popup = overlay
	
	overlay.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
			Global.play_click()
			overlay.queue_free()
			active_schedule_popup = null
	)
	
	var panel = PanelContainer.new()
	panel.anchor_left = 0.05
	panel.anchor_right = 0.95
	panel.anchor_top = 0.1
	panel.anchor_bottom = 0.9
	panel.grow_horizontal = 2
	panel.grow_vertical = 2
	
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.96, 0.97, 0.99, 0.96)
	style.border_width_left = 2
	style.border_width_top = 2
	style.border_width_right = 2
	style.border_width_bottom = 2
	style.border_color = Color(1.0, 1.0, 1.0, 0.9)
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0, 0, 0, 0.25)
	style.shadow_size = 16
	panel.add_theme_stylebox_override("panel", style)
	overlay.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(margin)
	
	var main_vbox = VBoxContainer.new()
	main_vbox.add_theme_constant_override("separation", 12)
	margin.add_child(main_vbox)
	
	var header_hbox = HBoxContainer.new()
	main_vbox.add_child(header_hbox)
	
	var header_vbox = VBoxContainer.new()
	header_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(header_vbox)
	
	var school_label = Label.new()
	school_label.text = "DON RAMON E. COSTALES MEMORIAL NATIONAL HIGH SCHOOL"
	school_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	school_label.add_theme_font_size_override("font_size", 13)
	school_label.add_theme_color_override("font_color", Color(0.08, 0.15, 0.3))
	header_vbox.add_child(school_label)
	
	var dept_label = Label.new()
	dept_label.text = "Senior High School Department"
	dept_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dept_label.add_theme_font_size_override("font_size", 10)
	dept_label.add_theme_color_override("font_color", Color(0.35, 0.4, 0.45))
	header_vbox.add_child(dept_label)
	
	var prog_label = Label.new()
	prog_label.text = "📅 CLASS PROGRAM"
	prog_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prog_label.add_theme_font_size_override("font_size", 16)
	prog_label.add_theme_color_override("font_color", Color(0.1, 0.2, 0.4))
	header_vbox.add_child(prog_label)
	
	var loc_label = Label.new()
	loc_label.text = "Room/Location: %s" % landmark_name
	loc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loc_label.add_theme_font_size_override("font_size", 12)
	loc_label.add_theme_color_override("font_color", Color(0.15, 0.25, 0.35))
	header_vbox.add_child(loc_label)
	
	var close_btn = Button.new()
	close_btn.text = "✕"
	close_btn.custom_minimum_size = Vector2(36, 36)
	close_btn.flat = true
	close_btn.add_theme_font_size_override("font_size", 18)
	close_btn.add_theme_color_override("font_color", Color(0.2, 0.22, 0.25))
	close_btn.add_theme_color_override("font_hover_color", Color(0.8, 0.2, 0.2))
	close_btn.pressed.connect(func():
		Global.play_click()
		overlay.queue_free()
		active_schedule_popup = null
	)
	header_hbox.add_child(close_btn)
	
	var sep = HSeparator.new()
	sep.modulate = Color(0.75, 0.6, 0.4, 0.5)
	main_vbox.add_child(sep)
	
	var scroll = ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_vbox.add_child(scroll)
	
	var grid = GridContainer.new()
	grid.columns = 6
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 6)
	scroll.add_child(grid)
	
	var headers_list = ["TIME", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY"]
	for h in headers_list:
		var hp = PanelContainer.new()
		var hp_style = StyleBoxFlat.new()
		hp_style.bg_color = Color(0.75, 0.6, 0.4)
		hp_style.set_content_margin_all(8)
		hp_style.corner_radius_top_left = 6
		hp_style.corner_radius_top_right = 6
		hp_style.corner_radius_bottom_left = 6
		hp_style.corner_radius_bottom_right = 6
		hp.add_theme_stylebox_override("panel", hp_style)
		
		var l = Label.new()
		l.text = h
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.add_theme_font_size_override("font_size", 11)
		l.add_theme_color_override("font_color", Color.WHITE)
		hp.add_child(l)
		grid.add_child(hp)
		
	var standard_slots = [
		"7:40 AM - 8:40 AM",
		"8:40 AM - 9:40 AM",
		"9:40 AM - 10:00 AM",
		"10:00 AM - 11:00 AM",
		"11:00 AM - 12:00 NN",
		"12:00 NN - 1:00 PM",
		"1:00 PM - 2:00 PM",
		"2:00 PM - 3:00 PM",
		"3:00 PM - 4:00 PM",
		"4:00 PM - 5:00 PM"
	]
	
	var sorted_slots = []
	for s in standard_slots:
		sorted_slots.append(s)
	
	for entry in json:
		var time_r = str(entry.get("time_range", "")).strip_edges()
		if time_r != "" and not time_r in sorted_slots:
			sorted_slots.append(time_r)
			
	sorted_slots.sort_custom(func(a, b):
		return _parse_time_to_float(a) < _parse_time_to_float(b)
	)
	
	for slot in sorted_slots:
		var time_panel = PanelContainer.new()
		var tp_style = StyleBoxFlat.new()
		tp_style.bg_color = Color(0.85, 0.75, 0.6, 0.8)
		tp_style.set_content_margin_all(8)
		tp_style.corner_radius_top_left = 4
		tp_style.corner_radius_top_right = 4
		tp_style.corner_radius_bottom_left = 4
		tp_style.corner_radius_bottom_right = 4
		time_panel.add_theme_stylebox_override("panel", tp_style)
		
		var tl = Label.new()
		tl.text = slot
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", 10)
		tl.add_theme_color_override("font_color", Color(0.15, 0.2, 0.3))
		time_panel.add_child(tl)
		grid.add_child(time_panel)
		
		var is_health_break = slot == "9:40 AM - 10:00 AM" or "HEALTH BREAK" in slot.to_upper()
		var is_lunch_break = slot == "12:00 NN - 1:00 PM" or "LUNCH BREAK" in slot.to_upper()
		
		if is_health_break or is_lunch_break:
			var break_text = "HEALTH BREAK" if is_health_break else "LUNCH BREAK"
			for i in range(5):
				var break_panel = PanelContainer.new()
				var bp_style = StyleBoxFlat.new()
				bp_style.bg_color = Color(0.95, 0.88, 0.55, 0.8)
				bp_style.set_content_margin_all(6)
				bp_style.corner_radius_top_left = 4
				bp_style.corner_radius_top_right = 4
				bp_style.corner_radius_bottom_left = 4
				bp_style.corner_radius_bottom_right = 4
				break_panel.add_theme_stylebox_override("panel", bp_style)
				
				var bl = Label.new()
				bl.text = break_text
				bl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				bl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				bl.add_theme_font_size_override("font_size", 10)
				bl.add_theme_color_override("font_color", Color(0.4, 0.3, 0.0))
				break_panel.add_child(bl)
				grid.add_child(break_panel)
		else:
			var days_list = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday"]
			for day in days_list:
				var matching_entry = null
				for entry in json:
					var eday = str(entry.get("day_of_week", ""))
					var etime = str(entry.get("time_range", ""))
					if eday.to_lower() == day.to_lower() and etime.strip_edges() == slot.strip_edges():
						matching_entry = entry
						break
						
				if matching_entry:
					var subject = str(matching_entry.get("subject_name", "Class"))
					var teacher = str(matching_entry.get("teacher_name", ""))
					var grade = str(matching_entry.get("grade_level", ""))
					var section = str(matching_entry.get("section_name", ""))
					
					var shash = subject.hash()
					var colors = [
						Color(0.45, 0.65, 0.85, 0.85),
						Color(0.5, 0.75, 0.5, 0.85),
						Color(0.85, 0.7, 0.4, 0.85),
						Color(0.8, 0.55, 0.7, 0.85),
						Color(0.85, 0.5, 0.5, 0.85)
					]
					var bg_col = colors[abs(shash) % colors.size()]
					
					var cell_panel = PanelContainer.new()
					var cell_style = StyleBoxFlat.new()
					cell_style.bg_color = bg_col
					cell_style.corner_radius_top_left = 4
					cell_style.corner_radius_top_right = 4
					cell_style.corner_radius_bottom_left = 4
					cell_style.corner_radius_bottom_right = 4
					cell_style.border_width_left = 1
					cell_style.border_width_top = 1
					cell_style.border_width_right = 1
					cell_style.border_width_bottom = 1
					cell_style.border_color = Color(1, 1, 1, 0.5)
					cell_panel.add_theme_stylebox_override("panel", cell_style)
					
					var cl = Label.new()
					var cell_text = subject
					if teacher != "":
						cell_text += "\n" + teacher
					if grade != "" or section != "":
						cell_text += "\n" + (grade + " " + section).strip_edges()
					cl.text = cell_text
					cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					cl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					cl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
					cl.add_theme_font_size_override("font_size", 9)
					cl.add_theme_color_override("font_color", Color(0.08, 0.1, 0.15))
					
					cell_panel.custom_minimum_size = Vector2(130, 60)
					cell_panel.add_child(cl)
					grid.add_child(cell_panel)
				else:
					var vacant_panel = PanelContainer.new()
					var vp_style = StyleBoxFlat.new()
					vp_style.bg_color = Color(0.9, 0.85, 0.82, 0.3)
					vp_style.set_content_margin_all(6)
					vp_style.corner_radius_top_left = 4
					vp_style.corner_radius_top_right = 4
					vp_style.corner_radius_bottom_left = 4
					vp_style.corner_radius_bottom_right = 4
					vacant_panel.add_theme_stylebox_override("panel", vp_style)
					
					var vl = Label.new()
					vl.text = "VACANT"
					vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
					vl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
					vl.add_theme_font_size_override("font_size", 9)
					vl.add_theme_color_override("font_color", Color(0.5, 0.45, 0.4, 0.7))
					vacant_panel.add_child(vl)
					grid.add_child(vacant_panel)

# --- CORE LOGIC ---

func load_location(node_id, click_pos: Vector3 = Vector3.ZERO):
	last_click_pos = click_pos
	if current_node_id != -1 and current_node_id != int(node_id):
		previous_node_id = current_node_id
	loading_node_id = int(node_id)
	var data = nodes_data[loading_node_id]

	# Classify movement direction (Forward, Backward, Left/Right) relative to current camera heading
	var cam_forward = -camera.global_transform.basis.z
	cam_forward.y = 0.0
	cam_forward = cam_forward.normalized()
	
	var move_dir := Vector3.ZERO
	if click_pos != Vector3.ZERO:
		move_dir = Vector3(click_pos.x, 0.0, click_pos.z).normalized()
	elif current_node_id != -1 and connection_cache.has(current_node_id):
		for conn in connection_cache[current_node_id]:
			if int(conn.get("to_node_id", -1)) == loading_node_id:
				var angle = float(conn.get("direction_angle", 0))
				var rad = deg_to_rad(90.0 - angle)
				move_dir = Vector3(-cos(rad), 0.0, sin(rad)).normalized()
				break

	if move_dir != Vector3.ZERO and cam_forward.length_squared() > 0.01:
		var dot = cam_forward.dot(move_dir)
		if dot > 0.35:
			current_nav_direction = 1  # FORWARD
			current_move_dir = move_dir
		elif dot < -0.35:
			current_nav_direction = -1 # BACKWARD
			current_move_dir = move_dir
		else:
			current_nav_direction = 0  # LEFT / RIGHT (keep existing transition)
			current_move_dir = move_dir
	else:
		current_nav_direction = 0
		current_move_dir = Vector3.ZERO

	# Rotate character & camera to face the direction of the arrow pressed
	if click_pos != Vector3.ZERO:
		var look_dir = Vector3(click_pos.x, 0.0, click_pos.z)
		if look_dir.length_squared() > 0.01:
			var target_transform = Transform3D.IDENTITY.looking_at(look_dir, Vector3.UP)
			target_yaw = wrapf(rad_to_deg(target_transform.basis.get_euler().y), -180.0, 180.0)
			target_pitch = clamp(target_pitch * 0.3, -15.0, 15.0)
	elif current_node_id != -1 and current_node_id != loading_node_id:
		# If transitioning between directly connected nodes via UI/Map, align to that connection
		if connection_cache.has(current_node_id):
			for conn in connection_cache[current_node_id]:
				if int(conn.get("to_node_id", -1)) == loading_node_id:
					var angle = float(conn.get("direction_angle", 0))
					var rad = deg_to_rad(90.0 - angle)
					var look_dir = Vector3(-cos(rad), 0.0, sin(rad))
					var target_transform = Transform3D.IDENTITY.looking_at(look_dir, Vector3.UP)
					target_yaw = wrapf(rad_to_deg(target_transform.basis.get_euler().y), -180.0, 180.0)
					target_pitch = clamp(target_pitch * 0.3, -15.0, 15.0)
					break

	# 1. HANDLE IMAGE LOADING
	if image_cache.has(data["photo_path"]):
		_apply_texture(image_cache[data["photo_path"]])
	elif Global.has_image_in_disk_cache(data["photo_path"]):
		var cached_tex = Global.load_image_from_disk_cache(data["photo_path"])
		if cached_tex:
			image_cache = Global.image_cache
			_apply_texture(cached_tex)
		else:
			loading_indicator.text = "Loading..."
			loading_indicator.visible = true
			image_loader.cancel_request()
			image_loader.request(pano_base_url + data["photo_path"])
	else:
		loading_indicator.text = "⟳ Loading..."
		loading_indicator.visible = true
		image_loader.cancel_request()
		image_loader.request(pano_base_url + data["photo_path"])

	# 2. HANDLE HOTSPOT LOADING
	if not connection_cache.has(loading_node_id):
		connection_loader.cancel_request()
		connection_request_node_id = loading_node_id
		connection_loader.request(api_base_url + "get_connections.php?from_node_id=" + str(node_id))

func spawn_hotspot(target_id, angle_deg):
	var hotspot = HOTSPOT_SCENE.instantiate()
	add_child(hotspot)

	var radius = hotspot_radius
	var angle = float(angle_deg)

	# Restore the placement math you preferred
	var rad = deg_to_rad(90.0 - angle)
	var x_pos = -cos(rad) * radius
	var z_pos = sin(rad) * radius

	hotspot.position = Vector3(x_pos, hotspot_height, z_pos)
	
	# Make the arrow face away from the camera (0,0,0) towards the destination
	var look_target = hotspot.global_position + Vector3(x_pos, 0, z_pos)
	hotspot.look_at(look_target, Vector3.UP)
	
	hotspot.set_meta("target_node_id", target_id)
	hotspot.set_meta("direction_angle", angle_deg)

	# Set label on hotspot if it has one
	if hotspot.has_node("Label3D") and nodes_data.has(int(target_id)):
		hotspot.get_node("Label3D").text = _shorten_name(nodes_data[int(target_id)].get("display_name", "?"))
		hotspot.get_node("Label3D").visible = false
	
	# Apply neon orange base color immediately on spawn (don't wait for hover)
	var visuals = hotspot.get_node_or_null("Visuals")
	if visuals:
		_apply_highlight_recursive(visuals, false)
	_mark_route_hotspot(hotspot)

## Highlights the hotspot leading to the next route step (bigger arrow).
## Intermediate nodes do not display names; only the final destination shows its name.
func _mark_route_hotspot(hotspot: Node3D) -> void:
	var target_id := int(hotspot.get_meta("target_node_id"))
	var is_next := route_navigator != null and target_id == route_navigator.next_hop()
	var visuals = hotspot.get_node_or_null("Visuals")
	if visuals:
		visuals.scale = Vector3.ONE * (1.6 if is_next else 1.0)
	var label = hotspot.get_node_or_null("Label3D")
	if label:
		# Only show name if this hotspot leads directly to the final pin point (destination)
		var is_dest := route_navigator != null and target_id == route_navigator.destination_id
		label.visible = is_dest
		if is_dest:
			label.text = "🎯 " + _shorten_name(nodes_data.get(route_navigator.destination_id, {}).get("display_name", ""))
			label.modulate = route_navigator.route_color()
			label.outline_size = 12
		else:
			label.text = ""
			label.visible = false

func _refresh_route_visuals() -> void:
	for child in get_children():
		if child.has_meta("target_node_id") and not child.is_queued_for_deletion():
			_mark_route_hotspot(child)
	_draw_route_on_maps()

func _draw_route_on_maps() -> void:
	var pts: Array[Vector2] = []
	if route_navigator and route_navigator.is_active():
		for nid in route_navigator.route:
			var d: Dictionary = nodes_data.get(nid, {})
			var p := Vector2(float(d.get("map_x", 0)), float(d.get("map_y", 0)))
			if p != Vector2.ZERO:
				pts.append(p)
	var color: Color = route_navigator.route_color() if route_navigator else Color.WHITE
	if mini_map:
		mini_map.draw_path(pts, color)
	if campus_map and campus_map.has_method("draw_path"):
		campus_map.draw_path(pts, color)
	if route_line_big and map_nodes_parent:
		route_line_big.clear_points()
		route_line_big.default_color = color
		var map_size: Vector2 = map_nodes_parent.size
		if map_size.x > 0 and map_size.y > 0:
			var svg_size: Vector2 = mini_map.map_texture.get_size() if mini_map and mini_map.map_texture else Vector2(2000, 2000)
			for p: Vector2 in pts:
				var nx: float = p.x / svg_size.x
				var ny: float = p.y / svg_size.y
				route_line_big.add_point(Vector2(nx * map_size.x, ny * map_size.y))
	_update_destination_pin()

func _update_destination_pin() -> void:
	if not destination_pin:
		return
	if not route_navigator or not route_navigator.is_active():
		destination_pin.visible = false
		return
	
	var dest_id: int = route_navigator.destination_id
	if not nodes_data.has(dest_id):
		destination_pin.visible = false
		return
	
	var data: Dictionary = nodes_data[dest_id]
	var mx := float(data.get("map_x", 0))
	var my := float(data.get("map_y", 0))
	if mx == 0 and my == 0:
		destination_pin.visible = false
		return
	
	var map_size: Vector2 = map_nodes_parent.size
	if map_size.x <= 0 or map_size.y <= 0:
		destination_pin.visible = false
		return
	
	var svg_size: Vector2 = mini_map.map_texture.get_size() if mini_map and mini_map.map_texture else Vector2(2000, 2000)
	var nx := mx / svg_size.x
	var ny := my / svg_size.y
	var coord := Vector2(nx * map_size.x, ny * map_size.y)
	
	destination_pin.visible = true
	if destination_pin_label:
		destination_pin_label.text = data.get("display_name", "Destination")
	var sb = destination_pin.get_theme_stylebox("panel") as StyleBoxFlat
	if sb:
		sb.border_color = route_navigator.route_color()
	destination_pin.position = Vector2(coord.x - destination_pin.size.x * 0.5, coord.y - destination_pin.size.y - 12)

func clear_hotspots():
	for child in get_children():
		if child.has_meta("target_node_id"):
			child.queue_free()

# --- INPUT & INTERACTION ---

func _input(event: InputEvent) -> void:
	# Block input while the feedback form is open (typing must not trigger hotkeys)
	if feedback_panel and feedback_panel.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			feedback_panel.close()
		return
	
	# Block input when map, search, or weekly schedule is open
	if map_open or search_open or active_schedule_popup != null:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			if active_schedule_popup != null:
				active_schedule_popup.queue_free()
				active_schedule_popup = null
				Global.play_click()
			else:
				close_map()
				close_search()
		return

	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed and not is_dragging:
				check_for_hotspot_click(event.position)
		
		# PC Right-click rotation
		elif event.button_index == MOUSE_BUTTON_RIGHT:
			if event.pressed:
				is_dragging = true
			else:
				is_dragging = false
		# PC scroll wheel zoom
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			zoom_in()
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			zoom_out()

	if event is InputEventMouseMotion:
		if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT):
			is_dragging = true
			target_yaw -= event.relative.x * look_sensitivity
			target_pitch = clamp(target_pitch - event.relative.y * look_sensitivity, -85.0, 85.0)

	# --- MOBILE TOUCH SUPPORT (with pinch-to-zoom) ---
	if event is InputEventScreenTouch:
		if event.pressed:
			touch_points[event.index] = event.position
			touch_start_positions[event.index] = event.position
			if touch_points.size() == 2:
				var keys = touch_points.keys()
				last_pinch_distance = touch_points[keys[0]].distance_to(touch_points[keys[1]])
				is_pinching = true
			is_dragging = false
		else:
			var was_pinching = is_pinching
			var start_pos = touch_start_positions.get(event.index, event.position)
			var total_move = event.position.distance_to(start_pos)
			touch_points.erase(event.index)
			touch_start_positions.erase(event.index)
			if touch_points.size() < 2:
				is_pinching = false
			if touch_points.size() == 0 and not was_pinching and total_move < 15.0:
				check_for_hotspot_click(event.position)
			is_dragging = false

	if event is InputEventScreenDrag:
		touch_points[event.index] = event.position
		if is_pinching and touch_points.size() >= 2:
			var keys = touch_points.keys()
			var current_dist = touch_points[keys[0]].distance_to(touch_points[keys[1]])
			if last_pinch_distance > 0:
				var delta = current_dist - last_pinch_distance
				target_fov = clamp(target_fov - delta * pinch_zoom_sensitivity, min_fov, max_fov)
			last_pinch_distance = current_dist
		elif touch_points.size() == 1 and not is_pinching:
			var start_pos = touch_start_positions.get(event.index, event.position)
			var total_move = event.position.distance_to(start_pos)
			if total_move > 15.0:
				is_dragging = true
			target_yaw -= event.relative.x * look_sensitivity
			target_pitch = clamp(target_pitch - event.relative.y * look_sensitivity, -85.0, 85.0)

	if event is InputEventKey and event.pressed:
		match event.keycode:
			KEY_M:
				toggle_map()
			KEY_F:
				toggle_search()
			KEY_ESCAPE:
				if map_open:
					close_map()
				elif search_open:
					close_search()
				else:
					_go_back()
			KEY_UP, KEY_W:
				_navigate_forward_hotspot()
			KEY_DOWN, KEY_S:
				_navigate_backward_hotspot()
			KEY_LEFT, KEY_A:
				target_yaw += 35.0
			KEY_RIGHT, KEY_D:
				target_yaw -= 35.0

func _navigate_forward_hotspot() -> void:
	if transition_tween and transition_tween.is_valid() and transition_tween.is_running():
		return
	var forward = -camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	
	var best_hotspot: Node3D = null
	var best_dot: float = 0.2
	for child in get_children():
		if child.has_meta("target_node_id") and not child.is_queued_for_deletion():
			var dir = child.global_position.normalized()
			dir.y = 0.0
			dir = dir.normalized()
			var d = forward.dot(dir)
			if d > best_dot:
				best_dot = d
				best_hotspot = child
				
	if best_hotspot:
		load_location(best_hotspot.get_meta("target_node_id"), best_hotspot.global_position)

func _navigate_backward_hotspot() -> void:
	if transition_tween and transition_tween.is_valid() and transition_tween.is_running():
		return
	var forward = -camera.global_transform.basis.z
	forward.y = 0.0
	forward = forward.normalized()
	
	var best_hotspot: Node3D = null
	var best_dot: float = -0.2
	for child in get_children():
		if child.has_meta("target_node_id") and not child.is_queued_for_deletion():
			var dir = child.global_position.normalized()
			dir.y = 0.0
			dir = dir.normalized()
			var d = forward.dot(dir)
			if d < best_dot:
				best_dot = d
				best_hotspot = child
				
	if best_hotspot:
		load_location(best_hotspot.get_meta("target_node_id"), best_hotspot.global_position)
	else:
		target_yaw = wrapf(target_yaw + 180.0, -180.0, 180.0)

func _update_compass():
	var degrees: float = rad_to_deg(camera.rotation.y)
	var normal_angle: float = wrapf(-degrees, 0.0, 360.0)
	var direction: String = "N"
	if normal_angle > 22.5 and normal_angle <= 67.5: direction = "NE"
	elif normal_angle > 67.5 and normal_angle <= 112.5: direction = "E"
	elif normal_angle > 112.5 and normal_angle <= 157.5: direction = "SE"
	elif normal_angle > 157.5 and normal_angle <= 202.5: direction = "S"
	elif normal_angle > 202.5 and normal_angle <= 247.5: direction = "SW"
	elif normal_angle > 247.5 and normal_angle <= 292.5: direction = "W"
	elif normal_angle > 292.5 and normal_angle <= 337.5: direction = "NW"
	compass_label.text = "⊕ " + direction + "  " + ("%.0f" % normal_angle) + "°"

func check_for_hotspot_click(screen_pos):
	# Ignore clicks while a smooth transition is already active
	if transition_tween and transition_tween.is_valid() and transition_tween.is_running():
		return
		
	var from = camera.project_ray_origin(screen_pos)
	var to = from + camera.project_ray_normal(screen_pos) * 50.0
	var space_state = get_world_3d().direct_space_state
	var query = PhysicsRayQueryParameters3D.create(from, to)
	query.collide_with_areas = true

	var result = space_state.intersect_ray(query)
	if result and result.collider.has_meta("target_node_id"):
		load_location(result.collider.get_meta("target_node_id"), result.collider.global_position)
		return

	# If no direct hit, check ground click for "anywhere" teleport
	var from_origin = camera.project_ray_origin(screen_pos)
	var normal = camera.project_ray_normal(screen_pos)
	var plane = Plane(Vector3.UP, hotspot_height)
	var intersection = plane.intersects_ray(from_origin, normal)
	
	if intersection:
		var mouse_dir = intersection.normalized()
		mouse_dir.y = 0
		mouse_dir = mouse_dir.normalized()
		
		var best_hotspot = _get_nearest_hotspot(mouse_dir)
		if best_hotspot:
			load_location(best_hotspot.get_meta("target_node_id"), best_hotspot.global_position)

func _update_mouse_indicator():
	if not mouse_indicator or is_mobile or map_open or search_open or is_dragging:
		if mouse_indicator: mouse_indicator.visible = false
		return
	
	var screen_pos = get_viewport().get_mouse_position()
	
	# Don't show indicator if mouse is over UI
	# Simplified check: if it's in the top or bottom bar areas (based on HUD size)
	# But more robustly, we can check if the ray hits a hotspot first.
	# If we are ALREADY hovering a hotspot, hide the dynamic indicator to avoid overlap
	if hovered_hotspot:
		mouse_indicator.visible = false
		return

	var from = camera.project_ray_origin(screen_pos)
	var normal = camera.project_ray_normal(screen_pos)
	
	# Intersect with horizontal plane at hotspot_height
	var plane = Plane(Vector3.UP, hotspot_height)
	var intersection = plane.intersects_ray(from, normal)
	
	if intersection:
		mouse_indicator.visible = true
		mouse_indicator.global_position = intersection
		
		var mouse_dir = intersection.normalized()
		mouse_dir.y = 0
		mouse_dir = mouse_dir.normalized()
		
		var best_hotspot = _get_nearest_hotspot(mouse_dir)
		
		if best_hotspot:
			var look_dir = best_hotspot.position.normalized()
			mouse_indicator.look_at(mouse_indicator.global_position + look_dir, Vector3.UP)
		else:
			mouse_indicator.look_at(mouse_indicator.global_position + mouse_dir, Vector3.UP)
	else:
		mouse_indicator.visible = false

func _get_nearest_hotspot(direction: Vector3) -> Node:
	var best_hotspot = null
	var max_dot = -1.0
	
	var check_dir = direction.normalized()
	check_dir.y = 0
	check_dir = check_dir.normalized()
	
	for child in get_children():
		if child.has_meta("target_node_id") and child != mouse_indicator:
			var child_dir = child.position.normalized()
			child_dir.y = 0
			child_dir = child_dir.normalized()
			
			var dot = check_dir.dot(child_dir)
			# Minimum similarity threshold to prevent weird "snap-to-back" behavior
			if dot > 0.5 and dot > max_dot:
				max_dot = dot
				best_hotspot = child
				
	return best_hotspot

# --- QUEST MARKER SYSTEM ---

func _setup_quest_marker() -> void:
	var hud = get_node_or_null("UI/HUD")
	if not hud: return
	
	quest_marker_btn = Button.new()
	quest_marker_btn.name = "QuestMarkerBtn"
	quest_marker_btn.text = "❓"
	quest_marker_btn.visible = false
	quest_marker_btn.tooltip_text = "A quest is available here!"
	
	# Styling — large, golden, pulsing
	var font_size = 52 if not is_mobile else 72
	quest_marker_btn.add_theme_font_size_override("font_size", font_size)
	quest_marker_btn.custom_minimum_size = Vector2(100, 100) if not is_mobile else Vector2(140, 140)
	
	var sb = StyleBoxFlat.new()
	sb.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	sb.border_width_left = 0
	sb.border_width_right = 0
	sb.border_width_top = 0
	sb.border_width_bottom = 0
	quest_marker_btn.add_theme_stylebox_override("normal", sb)
	quest_marker_btn.add_theme_stylebox_override("hover", sb.duplicate())
	quest_marker_btn.add_theme_stylebox_override("pressed", sb.duplicate())
	
	# Anchor center-bottom of screen
	quest_marker_btn.anchor_left = 0.5
	quest_marker_btn.anchor_right = 0.5
	quest_marker_btn.anchor_top = 0.5
	quest_marker_btn.anchor_bottom = 0.5
	quest_marker_btn.offset_left = -60
	quest_marker_btn.offset_right = 60
	quest_marker_btn.offset_top = 40
	quest_marker_btn.offset_bottom = 140
	
	hud.add_child(quest_marker_btn)
	quest_marker_btn.pressed.connect(_on_quest_marker_pressed)
	
	# Pulse animation
	var tween = create_tween().set_loops()
	tween.tween_property(quest_marker_btn, "scale", Vector2(1.15, 1.15), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(quest_marker_btn, "scale", Vector2(1.0, 1.0), 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

func _setup_navigation_ui() -> void:
	var hud = get_node_or_null("UI/HUD")
	if not hud: return
	
	route_navigator = RouteNavigator.new()
	route_navigator.wayfinder = self
	hud.add_child(route_navigator)
	route_navigator.route_changed.connect(_refresh_route_visuals)
	
	feedback_panel = FeedbackPanel.new()
	feedback_panel.wayfinder = self
	$UI.add_child(feedback_panel) # Above HUD/map/search
	
	# Top bar: Emergency + Feedback (cloned from MapButton for consistent look)
	var top = get_node_or_null("UI/HUD/TopBar/HBoxContainer")
	var map_btn = get_node_or_null("UI/HUD/TopBar/HBoxContainer/MapButton")
	if top and map_btn:
		var emergency_btn: Button = map_btn.duplicate(0)
		emergency_btn.name = "EmergencyButton"
		emergency_btn.text = "🚨 Exit"
		emergency_btn.tooltip_text = "Emergency: route to the nearest exit"
		var sb: StyleBoxFlat = emergency_btn.get_theme_stylebox("normal").duplicate()
		sb.bg_color = Color(0.7, 0.1, 0.1, 0.95)
		emergency_btn.add_theme_stylebox_override("normal", sb)
		emergency_btn.pressed.connect(func():
			close_map()
			close_search()
			route_navigator.start_emergency(current_node_id))
		top.add_child(emergency_btn)
		top.move_child(emergency_btn, map_btn.get_index())
		
		var feedback_btn: Button = map_btn.duplicate(0)
		feedback_btn.name = "FeedbackButton"
		feedback_btn.text = "💬 Feedback"
		feedback_btn.tooltip_text = "Send feedback or suggestions"
		feedback_btn.pressed.connect(feedback_panel.open)
		top.add_child(feedback_btn)
		var back_btn = top.get_node_or_null("BackButton")
		if back_btn:
			top.move_child(feedback_btn, back_btn.get_index())
	
	# Search details: "Navigate Here" next to "View in 3D"
	if search_view_3d_btn:
		var nav_btn: Button = search_view_3d_btn.duplicate(0)
		nav_btn.text = "🧭 Navigate Here"
		nav_btn.pressed.connect(func():
			if selected_search_id != -1:
				close_search()
				route_navigator.start_route(selected_search_id, current_node_id))
		search_view_3d_btn.add_sibling(nav_btn)
	
	# Route line and destination pin on the big map
	if map_nodes_parent:
		route_line_big = Line2D.new()
		route_line_big.width = 6.0
		route_line_big.joint_mode = Line2D.LINE_JOINT_ROUND
		route_line_big.z_index = 2
		map_nodes_parent.add_sibling(route_line_big)
		
		destination_pin = PanelContainer.new()
		destination_pin.name = "DestinationPin"
		destination_pin.visible = false
		destination_pin.mouse_filter = Control.MOUSE_FILTER_IGNORE
		destination_pin.z_index = 4
		
		var pin_sb := StyleBoxFlat.new()
		pin_sb.bg_color = Color(0.06, 0.1, 0.18, 0.95)
		pin_sb.border_color = Color(0.2, 0.9, 0.4, 1.0)
		pin_sb.set_border_width_all(2)
		pin_sb.set_corner_radius_all(6)
		pin_sb.set_content_margin_all(6)
		destination_pin.add_theme_stylebox_override("panel", pin_sb)
		
		var pin_hbox := HBoxContainer.new()
		pin_hbox.add_theme_constant_override("separation", 4)
		destination_pin.add_child(pin_hbox)
		
		var pin_icon := Label.new()
		pin_icon.text = "📍"
		pin_icon.add_theme_font_size_override("font_size", 16)
		pin_hbox.add_child(pin_icon)
		
		destination_pin_label = Label.new()
		destination_pin_label.add_theme_font_size_override("font_size", 13)
		destination_pin_label.add_theme_color_override("font_color", Color(1, 1, 1))
		pin_hbox.add_child(destination_pin_label)
		
		map_nodes_parent.add_sibling(destination_pin)

func _set_hud_visible(v: bool) -> void:
	for node_path in ["UI/HUD/TopBar", "UI/HUD/BottomBar", "UI/HUD/MiniMap", "UI/HUD/ZoomControls"]:
		var node = get_node_or_null(node_path)
		if node:
			node.visible = v
	if route_navigator:
		route_navigator.visible = v and route_navigator.is_active()
	if not v and quest_marker_btn:
		quest_marker_btn.visible = false

func _update_quest_marker(data: Dictionary) -> void:
	if not quest_marker_btn: return
	var is_quest_str = str(data.get("is_quest", data.get("is_quest_node", 0))).to_lower()
	var quest_enabled = (is_quest_str == "1" or is_quest_str == "true")
	quest_marker_btn.visible = quest_enabled
	if quest_enabled:
		current_quest_node_data = data

func _on_quest_marker_pressed() -> void:
	Global.play_click()
	_show_quest_dialog()

func _show_quest_dialog() -> void:
	# Remove old dialog if it exists
	if quest_dialog and is_instance_valid(quest_dialog):
		quest_dialog.queue_free()
	
	_set_hud_visible(false)
	
	var overlay = ColorRect.new()
	overlay.color = Color(0, 0, 0, 0.6)
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	
	quest_dialog = PanelContainer.new()
	quest_dialog.name = "QuestDialog"
	
	# Panel style
	var panel_style = StyleBoxFlat.new()
	panel_style.bg_color = Color(0.06, 0.06, 0.14, 0.97)
	panel_style.border_width_left = 2
	panel_style.border_width_right = 2
	panel_style.border_width_top = 2
	panel_style.border_width_bottom = 2
	panel_style.border_color = Color(1.0, 0.82, 0.0, 0.9)
	panel_style.corner_radius_top_left = 16
	panel_style.corner_radius_top_right = 16
	panel_style.corner_radius_bottom_left = 16
	panel_style.corner_radius_bottom_right = 16
	panel_style.shadow_color = Color(0, 0, 0, 0.5)
	panel_style.shadow_size = 12
	quest_dialog.add_theme_stylebox_override("panel", panel_style)
	
	# Center the dialog
	quest_dialog.anchor_left = 0.5
	quest_dialog.anchor_right = 0.5
	quest_dialog.anchor_top = 0.5
	quest_dialog.anchor_bottom = 0.5
	var dlg_w = 420 if not is_portrait else 560
	quest_dialog.offset_left = -dlg_w / 2.0
	quest_dialog.offset_right = dlg_w / 2.0
	quest_dialog.offset_top = -240
	quest_dialog.offset_bottom = 240
	
	var vbox = VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	vbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	# Title
	var title = Label.new()
	title.text = "🎮  Choose Your Quest"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26 if not is_portrait else 32)
	title.add_theme_color_override("font_color", Color(1.0, 0.85, 0.1))
	vbox.add_child(title)
	
	# Subtitle
	var loc_name = current_quest_node_data.get("display_name", "this location")
	var subtitle = Label.new()
	subtitle.text = "📍 " + loc_name
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 14 if not is_portrait else 18)
	subtitle.add_theme_color_override("font_color", Color(0.7, 0.7, 0.8))
	vbox.add_child(subtitle)
	
	# Separator
	var sep = HSeparator.new()
	vbox.add_child(sep)
	
	# Quest buttons
	var quests = [
		{"type": "rj45", "icon": "🔌", "label": "Make RJ45 Cable", "desc": "Crimp an Ethernet cable using the T568B standard"},
		{"type": "assembly", "icon": "🖥️", "label": "Assemble a PC", "desc": "Build a computer by installing all components"},
		{"type": "os", "icon": "💿", "label": "Install an OS", "desc": "Boot from USB and install the operating system"}
	]
	
	for q in quests:
		var qbox = VBoxContainer.new()
		qbox.add_theme_constant_override("separation", 2)
		
		var qbtn = Button.new()
		var best = Global.get_best_time_str(q["type"])
		qbtn.text = q["icon"] + "  " + q["label"] + "   ⏱ " + best
		qbtn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		qbtn.add_theme_font_size_override("font_size", 18 if not is_portrait else 22)
		qbtn.custom_minimum_size.y = 60 if not is_portrait else 80
		
		var qstyle = StyleBoxFlat.new()
		qstyle.bg_color = Color(0.1, 0.15, 0.3, 0.9)
		qstyle.corner_radius_top_left = 10
		qstyle.corner_radius_top_right = 10
		qstyle.corner_radius_bottom_left = 10
		qstyle.corner_radius_bottom_right = 10
		qstyle.set_content_margin_all(12)
		var qstyle_hover = qstyle.duplicate()
		qstyle_hover.bg_color = Color(0.2, 0.35, 0.7, 0.95)
		qbtn.add_theme_stylebox_override("normal", qstyle)
		qbtn.add_theme_stylebox_override("hover", qstyle_hover)
		qbtn.add_theme_stylebox_override("pressed", qstyle)
		
		var qdesc = Label.new()
		qdesc.text = q["desc"]
		qdesc.add_theme_font_size_override("font_size", 12 if not is_portrait else 15)
		qdesc.add_theme_color_override("font_color", Color(0.6, 0.65, 0.75))
		qdesc.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		
		qbox.add_child(qbtn)
		qbox.add_child(qdesc)
		vbox.add_child(qbox)
		
		var _qt = q["type"]
		qbtn.pressed.connect(func(): _launch_quest(_qt))
		qbtn.pressed.connect(Global.play_click)
	
	# Separator
	var sep2 = HSeparator.new()
	vbox.add_child(sep2)
	
	# Close button
	var close_btn = Button.new()
	close_btn.text = "✕  Cancel"
	close_btn.add_theme_font_size_override("font_size", 14 if not is_portrait else 18)
	close_btn.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	var close_style = StyleBoxFlat.new()
	close_style.bg_color = Color(0.15, 0.1, 0.1, 0.7)
	close_style.corner_radius_top_left = 8
	close_style.corner_radius_top_right = 8
	close_style.corner_radius_bottom_left = 8
	close_style.corner_radius_bottom_right = 8
	close_btn.add_theme_stylebox_override("normal", close_style)
	close_btn.pressed.connect(func():
		Global.play_click()
		overlay.queue_free()
		_set_hud_visible(true)
		_update_quest_marker(current_quest_node_data)
	)
	vbox.add_child(close_btn)
	
	quest_dialog.add_child(vbox)
	overlay.add_child(quest_dialog)
	
	var hud = get_node_or_null("UI/HUD")
	if hud:
		hud.add_child(overlay)
	else:
		add_child(overlay)

func _launch_quest(quest_type: String) -> void:
	print("[WayFinder] Launching WaySimulator with quest type: ", quest_type)
	Global.simulator_quest_type = quest_type
	Global.is_simulator_mode = true
	if ResourceLoader.exists("res://scenes/waysimulator.tscn"):
		get_tree().change_scene_to_file("res://scenes/waysimulator.tscn")
	else:
		print("[WayFinder] WaySimulator scene is not available.")

func _go_back():
	print("WayFinder: Navigating back to Mode Selection...")
	get_tree().change_scene_to_file(SELECT_MODES)

# --- ZOOM FUNCTIONS ---

func zoom_in():
	target_fov = clamp(target_fov - zoom_step, min_fov, max_fov)

func zoom_out():
	target_fov = clamp(target_fov + zoom_step, min_fov, max_fov)

func zoom_reset():
	target_fov = default_fov

func _update_zoom_label():
	if zoom_label:
		var zoom_level = default_fov / camera.fov
		zoom_label.text = "%.1fx" % zoom_level

func _update_layout(is_portrait_in: bool) -> void:
	self.is_portrait = is_portrait_in
	var top_bar = get_node_or_null("UI/HUD/TopBar")
	var bottom_bar = get_node_or_null("UI/HUD/BottomBar")
	var title_label = get_node_or_null("UI/HUD/TopBar/HBoxContainer/TitleLabel")
	var mini_map_node = get_node_or_null("UI/HUD/MiniMap")
	
	print("[DEBUG Layout] _update_layout called. is_portrait: ", is_portrait_in)
	print("[DEBUG Layout] mini_map_node: ", mini_map_node)
	
	# CRITICAL: Ensure hidden overlay panels NEVER intercept touch/mouse events.
	# Setting anchor_top/bottom on an invisible PanelContainer makes it full-height,
	# silently swallowing all touch events below it.
	if map_panel:
		map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if search_panel:
		search_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	if is_portrait:
		# --- PORTRAIT (MOBILE) ---
		if top_bar: top_bar.custom_minimum_size.y = 100
		if bottom_bar: bottom_bar.custom_minimum_size.y = 130
		
		if title_label: title_label.visible = false

		
		# MiniMap: top-left in portrait
		if mini_map_node:
			mini_map_node.anchor_left   = 0.0
			mini_map_node.anchor_right  = 0.0
			mini_map_node.anchor_top    = 0.0
			mini_map_node.anchor_bottom = 0.0
			mini_map_node.offset_left   = 10
			mini_map_node.offset_top    = 110
			mini_map_node.offset_right  = 170
			mini_map_node.offset_bottom = 270
		
		# Buttons: Large touch targets
		for btn_path in ["UI/HUD/TopBar/HBoxContainer/MapButton", "UI/HUD/TopBar/HBoxContainer/SearchButton", "UI/HUD/TopBar/HBoxContainer/BackButton", "UI/HUD/TopBar/HBoxContainer/EmergencyButton", "UI/HUD/TopBar/HBoxContainer/FeedbackButton"]:
			var btn = get_node_or_null(btn_path)
			if btn:
				btn.custom_minimum_size = Vector2(120, 68)
				btn.add_theme_font_size_override("font_size", 18)
		
		# Zoom Buttons: Hidden on mobile
		if zoom_controls: zoom_controls.visible = false
		
		if location_label:
			location_label.add_theme_font_size_override("font_size", 26)
		
		target_fov = 85.0
		# Only adjust left/right anchors — do NOT set anchor_top/bottom on panels
		# because it resizes them even when invisible, blocking all touch input.
		if map_panel:
			map_panel.anchor_left = 0.03
			map_panel.anchor_right = 0.97
		if search_panel:
			search_panel.anchor_left = 0.03
			search_panel.anchor_right = 0.97
	else:
		# --- LANDSCAPE (DESKTOP / LANDSCAPE MOBILE) ---
		if top_bar: top_bar.custom_minimum_size.y = 64
		if bottom_bar: bottom_bar.custom_minimum_size.y = 80
		
		if title_label: title_label.visible = true

		
		# MiniMap: top-left, standard
		if mini_map_node:
			mini_map_node.anchor_left   = 0.0
			mini_map_node.anchor_right  = 0.0
			mini_map_node.anchor_top    = 0.0
			mini_map_node.anchor_bottom = 0.0
			mini_map_node.offset_left   = 20
			mini_map_node.offset_top    = 70
			mini_map_node.offset_right  = 220
			mini_map_node.offset_bottom = 270
		
		for btn_path in ["UI/HUD/TopBar/HBoxContainer/MapButton", "UI/HUD/TopBar/HBoxContainer/SearchButton", "UI/HUD/TopBar/HBoxContainer/BackButton", "UI/HUD/TopBar/HBoxContainer/EmergencyButton", "UI/HUD/TopBar/HBoxContainer/FeedbackButton"]:
			var btn = get_node_or_null(btn_path)
			if btn:
				btn.custom_minimum_size = Vector2(100, 44)
				btn.add_theme_font_size_override("font_size", 13)
		
		if location_label:
			location_label.add_theme_font_size_override("font_size", 20)
		
		if map_panel:
			map_panel.anchor_left  = 0.1
			map_panel.anchor_right = 0.9
		if search_panel:
			search_panel.anchor_left  = 0.1
			search_panel.anchor_right = 0.9


	


# ------------------------------------------------------------------------------
# INTERACTIVE MAP LOGIC
# ------------------------------------------------------------------------------


func _spawn_map_nodes():
	if not map_nodes_parent: return
	
	# Wait for UI layout to finish
	await get_tree().process_frame
	
	# Sync Aspect Ratio
	var map_texture_node = get_node_or_null("%MapTexture")
	var map_aspect_ratio = get_node_or_null("%MapAspectRatio")
	if map_texture_node and map_texture_node.texture and map_aspect_ratio:
		var tex_size = map_texture_node.texture.get_size()
		map_aspect_ratio.ratio = tex_size.x / tex_size.y
	
	for child in map_nodes_parent.get_children():
		child.queue_free()
	map_node_buttons.clear()
	
	# Ensure size is updated after ratio change
	await get_tree().process_frame
	
	var map_size = map_nodes_parent.size
	var svg_size = Vector2(2000, 2000)
	if mini_map and mini_map.map_texture:
		svg_size = mini_map.map_texture.get_size()
		
	for nid in nodes_data:
		var data = nodes_data[nid]
		var mx = float(data.get("map_x", 0))
		var my = float(data.get("map_y", 0))
		
		if mx != 0 or my != 0:
			var nx = mx / svg_size.x
			var ny = my / svg_size.y
			
			var dot = Button.new()
			dot.custom_minimum_size = Vector2(14, 14)
			
			# High-visibility style
			var style = StyleBoxFlat.new()
			style.bg_color = Color(0.0, 0.7, 1.0, 0.9)
			style.corner_radius_top_left = 7
			style.corner_radius_top_right = 7
			style.corner_radius_bottom_left = 7
			style.corner_radius_bottom_right = 7
			style.border_width_left = 1
			style.border_width_top = 1
			style.border_width_right = 1
			style.border_width_bottom = 1
			style.border_color = Color(1, 1, 1, 1)
			
			dot.add_theme_stylebox_override("normal", style)
			dot.add_theme_stylebox_override("hover", style.duplicate())
			dot.get_theme_stylebox("hover").bg_color = Color(1, 1, 1, 1)
			dot.add_theme_stylebox_override("pressed", style)
			
			map_nodes_parent.add_child(dot)
			dot.position = Vector2(nx * map_size.x - 7, ny * map_size.y - 7)
			dot.tooltip_text = data["display_name"]
			
			map_node_buttons[nid] = dot
			dot.pressed.connect(_on_map_node_pressed.bind(nid))
	
	_draw_route_on_maps()

func _on_map_node_pressed(node_id: int):
	var menu := PopupMenu.new()
	menu.add_separator(nodes_data[node_id].get("display_name", "Location"))
	menu.add_item("👁  View this place", 0)
	menu.add_item("🧭  Navigate here", 1)
	menu.id_pressed.connect(func(id: int):
		Global.play_click()
		if id == 0:
			close_map()
			load_location(node_id)
		else:
			route_navigator.start_route(node_id, current_node_id)
			_draw_route_on_maps())
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.popup(Rect2i(Vector2i(get_viewport().get_mouse_position()), Vector2i.ZERO))

func _update_map_pin():
	if not current_location_pin or not current_node_id: return
	if not nodes_data.has(current_node_id): return
	
	var data = nodes_data[current_node_id]
	var mx = float(data.get("map_x", 0))
	var my = float(data.get("map_y", 0))
	
	if mx == 0 and my == 0:
		current_location_pin.visible = false
		if fov_cone_node: fov_cone_node.visible = false
	else:
		current_location_pin.visible = true
		if fov_cone_node: fov_cone_node.visible = true
		
		var map_size = map_nodes_parent.size
		var svg_size = Vector2(2000, 2000)
		if mini_map and mini_map.map_texture:
			svg_size = mini_map.map_texture.get_size()
			
		var nx = mx / svg_size.x
		var ny = my / svg_size.y
		
		var coord = Vector2(nx * map_size.x, ny * map_size.y)
		current_location_pin.position = Vector2(coord.x - 16, coord.y - 32)
		if fov_cone_node:
			fov_cone_node.position = coord
	
	_update_destination_pin()

# Inner class for rendering the FOVCone
class FOVCone extends Node2D:
	var angle: float = 0.0
	var fov_width: float = 65.0
	var radius: float = 75.0
	var color: Color = Color(0.0, 0.7, 1.0, 0.25)
	var border_color: Color = Color(0.0, 0.7, 1.0, 0.7)
	
	func _draw() -> void:
		var points = PackedVector2Array()
		var colors = PackedColorArray()
		
		# Center point of the cone
		points.append(Vector2.ZERO)
		colors.append(color)
		
		var start_angle = angle - (fov_width / 2.0)
		var end_angle = angle + (fov_width / 2.0)
		var segments = 24
		
		for i in range(segments + 1):
			var a = deg_to_rad(start_angle + (end_angle - start_angle) * float(i) / segments)
			var p = Vector2(cos(a), sin(a)) * radius
			points.append(p)
			colors.append(color)
			
		draw_polygon(points, colors)
		
		# Outer border lines
		var left_rad = deg_to_rad(start_angle)
		var right_rad = deg_to_rad(end_angle)
		draw_line(Vector2.ZERO, Vector2(cos(left_rad), sin(left_rad)) * radius, border_color, 1.5, true)
		draw_line(Vector2.ZERO, Vector2(cos(right_rad), sin(right_rad)) * radius, border_color, 1.5, true)
		
		# Arc outline
		for i in range(segments):
			var a1 = deg_to_rad(start_angle + (end_angle - start_angle) * float(i) / segments)
			var a2 = deg_to_rad(start_angle + (end_angle - start_angle) * float(i + 1) / segments)
			draw_line(Vector2(cos(a1), sin(a1)) * radius, Vector2(cos(a2), sin(a2)) * radius, border_color, 1.5, true)
