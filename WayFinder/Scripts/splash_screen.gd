extends Control

# Duration constants (in seconds)
const FADE_IN_DURATION  : float = 0.6
const HOLD_DURATION     : float = 0.6
const FADE_OUT_DURATION : float = 0.3

@onready var logo_rect   : TextureRect = $LogoRect
@onready var bg_rect     : ColorRect   = $BG
@onready var shimmer_rect: ColorRect   = $ShimmerLayer

var loading_bar: ProgressBar
var status_label: Label
var spinner_icon: TextureRect

# Animations & loading completion flags
var animations_done: bool = false
var loading_done: bool = false

var _nodes_fetch_attempts: int = 0
const MAX_FETCH_ATTEMPTS: int = 3
const FETCH_RETRY_DELAY: float = 2.0

func _ready() -> void:
	# Load offline cache immediately so app has data from millisecond 0
	Global.load_json_caches()

	# Ask for GPS on first open, not only when WayNavi is opened.
	# Note: JNISingleton.has_method() always returns false in Godot 4 for Java plugin methods.
	if Engine.has_singleton("WayFinderSensors"):
		var sensors := Engine.get_singleton("WayFinderSensors")
		if sensors != null:
			sensors.call("requestLocationPermission")

	# Start fully invisible
	modulate.a = 0.0
	shimmer_rect.modulate.a = 0.0

	# 1. Create and style the loading bar dynamically at the bottom
	_setup_loading_bar()
	_setup_loading_spinner()

	# Wait one frame so the layout is resolved and logo_rect.size is correct
	await get_tree().process_frame

	# Set pivot to centre of the logo rect for the scale animation
	logo_rect.pivot_offset = logo_rect.size / 2.0
	logo_rect.scale = Vector2(0.92, 0.92)

	var tween := create_tween().set_parallel(false)

	# 1. Fade entire screen in (BG + logo + loading bar together)
	tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 2. Scale-up logo in parallel (subtle zoom 0.92 → 1.0)
	tween.parallel().tween_property(logo_rect, "scale", Vector2(1.0, 1.0), FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# 3. Shimmer sweep across logo after fade-in
	tween.tween_callback(_play_shimmer)

	# 4. Hold
	tween.tween_interval(HOLD_DURATION)

	# 5. When logo animations finish, raise the animations_done flag
	tween.tween_callback(func():
		animations_done = true
		_check_transition()
	)

	# Start preloading asynchronously in the background
	_start_preloading()

func _setup_loading_bar() -> void:
	loading_bar = ProgressBar.new()
	loading_bar.name = "LoadingBar"
	loading_bar.show_percentage = false
	loading_bar.value = 0.0
	add_child(loading_bar)
	
	# Layout / Anchors: Bottom Wide
	loading_bar.anchor_left = 0.0
	loading_bar.anchor_right = 1.0
	loading_bar.anchor_top = 1.0
	loading_bar.anchor_bottom = 1.0
	loading_bar.offset_left = 60
	loading_bar.offset_right = -60
	loading_bar.offset_top = -45
	loading_bar.offset_bottom = -37 # 8px height for a sleek look
	loading_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	loading_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	
	# StyleBox Flat Background (dark slate translucent bar)
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.02, 0.04, 0.1, 0.6)
	bg_style.border_width_left = 1
	bg_style.border_width_top = 1
	bg_style.border_width_right = 1
	bg_style.border_width_bottom = 1
	bg_style.border_color = Color(0.1, 0.25, 0.5, 0.3)
	bg_style.corner_radius_top_left = 4
	bg_style.corner_radius_top_right = 4
	bg_style.corner_radius_bottom_left = 4
	bg_style.corner_radius_bottom_right = 4
	
	# StyleBox Flat Fill (glowing neon teal/cyan)
	var fill_style = StyleBoxFlat.new()
	fill_style.bg_color = Color("64ffda")
	fill_style.corner_radius_top_left = 4
	fill_style.corner_radius_top_right = 4
	fill_style.corner_radius_bottom_left = 4
	fill_style.corner_radius_bottom_right = 4
	fill_style.shadow_color = Color("64ffda", 0.50)
	fill_style.shadow_size = 10
	
	loading_bar.add_theme_stylebox_override("background", bg_style)
	loading_bar.add_theme_stylebox_override("fill", fill_style)

	# Dynamic status label above the loading bar
	status_label = Label.new()
	status_label.name = "StatusLabel"
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.text = "Starting up..."
	add_child(status_label)
	
	status_label.anchor_left = 0.0
	status_label.anchor_right = 1.0
	status_label.anchor_top = 1.0
	status_label.anchor_bottom = 1.0
	status_label.offset_left = 60
	status_label.offset_right = -60
	status_label.offset_top = -80
	status_label.offset_bottom = -55
	status_label.grow_horizontal = Control.GROW_DIRECTION_BOTH
	status_label.grow_vertical = Control.GROW_DIRECTION_BEGIN
	
	status_label.add_theme_font_size_override("font_size", 12)
	status_label.add_theme_color_override("font_color", Color("64ffda", 0.85))

func _setup_loading_spinner() -> void:
	spinner_icon = TextureRect.new()
	spinner_icon.name = "LoadingSpinner"
	var tex = load("res://assets/UI ICONS/loading.svg")
	if tex:
		spinner_icon.texture = tex
	spinner_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	spinner_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	spinner_icon.custom_minimum_size = Vector2(48, 48)
	
	add_child(spinner_icon)
	
	# Layout / Anchors: Bottom Right
	spinner_icon.anchor_left = 1.0
	spinner_icon.anchor_right = 1.0
	spinner_icon.anchor_top = 1.0
	spinner_icon.anchor_bottom = 1.0
	spinner_icon.offset_left = -80
	spinner_icon.offset_top = -80
	spinner_icon.offset_right = -32
	spinner_icon.offset_bottom = -32
	spinner_icon.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	spinner_icon.grow_vertical = Control.GROW_DIRECTION_BEGIN
	
	# Center pivot for rotation
	spinner_icon.pivot_offset = Vector2(24, 24)

func _process(delta: float) -> void:
	if is_instance_valid(spinner_icon):
		spinner_icon.rotation += delta * 4.0

func _play_shimmer() -> void:
	shimmer_rect.modulate.a = 0.0
	var st := create_tween()
	st.tween_property(shimmer_rect, "modulate:a", 0.30, 0.25)\
		.set_trans(Tween.TRANS_SINE)
	st.tween_property(shimmer_rect, "modulate:a", 0.0, 0.50)\
		.set_trans(Tween.TRANS_SINE)

func _go_to_next_scene() -> void:
	var target := "res://scenes/mainmenu.tscn"
	Global.change_scene_smooth(target, 0.4, 0.4)

# --- PRELOADING LOGIC ---

func _start_preloading() -> void:
	status_label.text = "Connecting to WayFinder..."
	
	_nodes_fetch_attempts += 1
	var nodes_req = HTTPRequest.new()
	nodes_req.timeout = 8.0
	add_child(nodes_req)
	nodes_req.request_completed.connect(func(result, response_code, headers, body):
		_on_nodes_fetched(nodes_req, result, response_code, headers, body)
	)
	nodes_req.request(Global.api_base_url + "api.php")

	var waynavi_req := HTTPRequest.new()
	waynavi_req.timeout = 8.0
	Global.add_child(waynavi_req)
	waynavi_req.request_completed.connect(func(res: int, code: int, _hdrs: PackedStringArray, body: PackedByteArray):
		if is_instance_valid(waynavi_req):
			waynavi_req.queue_free()
		if res != HTTPRequest.RESULT_SUCCESS or code != 200:
			return
		var text := CampusData.names_overlay_from_registry(body.get_string_from_utf8())
		if text == "":
			return
		if FileAccess.file_exists(CampusData.NAMES_CACHE) and FileAccess.get_file_as_string(CampusData.NAMES_CACHE) == text:
			return
		var f := FileAccess.open(CampusData.NAMES_CACHE, FileAccess.WRITE)
		if f != null:
			f.store_string(text)
			f.close()
	)
	if waynavi_req.request(CampusData.NAMES_URL + "&cb=" + str(int(Time.get_unix_time_from_system()))) != OK:
		waynavi_req.queue_free()

func _on_nodes_fetched(req: HTTPRequest, result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if is_instance_valid(req):
		req.queue_free()
		
	var success = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var raw = body.get_string_from_utf8()
		var json = JSON.parse_string(raw)
		if json != null and json is Array:
			Global.nodes_data.clear()
			for node in json:
				var nid = int(node["id"])
				Global.nodes_data[nid] = node
			success = true
			
	if success:
		status_label.text = "Loaded %d campus locations!" % Global.nodes_data.size()
		_finish_loading_success(true)
	else:
		if Global.nodes_data.size() > 0:
			status_label.text = "No internet: loaded %d saved locations" % Global.nodes_data.size()
			_finish_loading_success(false)
		elif _nodes_fetch_attempts < MAX_FETCH_ATTEMPTS:
			status_label.text = "Trying again (%d/%d)..." % [_nodes_fetch_attempts + 1, MAX_FETCH_ATTEMPTS]
			get_tree().create_timer(1.0).timeout.connect(func():
				if is_inside_tree():
					_start_preloading()
			)
		else:
			_finish_loading_failed("Offline")

func _finish_loading_success(force_conn_refresh: bool = false) -> void:
	status_label.text = "Ready!"
	loading_done = true
	Global.is_preloaded = true
	Global.save_json_caches()
	if loading_bar:
		var tween = create_tween()
		tween.tween_property(loading_bar, "value", 100.0, 0.2).set_trans(Tween.TRANS_SINE)
	_check_transition()
	# Sync connections and missing photos quietly in the background without blocking the UI
	Global.sync_connections_in_background(force_conn_refresh)
	if force_conn_refresh:
		Global.preload_all_photos_in_background()

func _finish_loading_failed(err_msg: String) -> void:
	status_label.text = "⚠ " + err_msg
	loading_done = true
	_check_transition()

func _check_transition() -> void:
	if animations_done and loading_done:
		var tween = create_tween()
		await tween.tween_property(loading_bar, "value", 100.0, 0.2).finished
		_go_to_next_scene()

func _unhandled_input(event: InputEvent) -> void:
	if (event is InputEventMouseButton and event.pressed) or (event is InputEventScreenTouch and event.pressed):
		if loading_done:
			_go_to_next_scene()
