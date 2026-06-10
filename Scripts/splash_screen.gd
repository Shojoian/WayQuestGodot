extends Control

# Duration constants (in seconds)
const FADE_IN_DURATION  : float = 1.2
const HOLD_DURATION     : float = 1.8
const FADE_OUT_DURATION : float = 1.0

@onready var logo_rect   : TextureRect = $LogoRect
@onready var bg_rect     : ColorRect   = $BG
@onready var shimmer_rect: ColorRect   = $ShimmerLayer

var loading_bar: ProgressBar
var status_label: Label
var spinner_icon: TextureRect

# Animations & loading completion flags
var animations_done: bool = false
var loading_done: bool = false

# Preloader task queue state
var task_queue: Array = []
var total_tasks: int = 0
var completed_tasks: int = 0
var active_requests: int = 0
var max_concurrent: int = 5
var http_pool: Array = []

var _nodes_fetch_attempts: int = 0
const MAX_FETCH_ATTEMPTS: int = 3
const FETCH_RETRY_DELAY: float = 3.0

func _ready() -> void:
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
	status_label.text = "Initializing connection..."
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
	var target := "res://scenes/panomenu.tscn" if Global.is_logged_in() else "res://scenes/panologin.tscn"
	Global.change_scene_smooth(target, 0.4, 0.4)

# --- PRELOADING LOGIC ---

func _start_preloading() -> void:
	status_label.text = "Connecting to WayQuest database..."
	
	_nodes_fetch_attempts += 1
	var nodes_req = HTTPRequest.new()
	nodes_req.timeout = 45.0
	add_child(nodes_req)
	nodes_req.request_completed.connect(func(result, response_code, headers, body):
		_on_nodes_fetched(nodes_req, result, response_code, headers, body)
	)
	nodes_req.request(Global.api_base_url + "api.php")

func _on_nodes_fetched(req: HTTPRequest, result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if is_instance_valid(req):
		req.queue_free()
		
	print("[Preloader] Nodes fetch callback. result = ", result, ", response_code = ", response_code)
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
			
	if not success:
		if _nodes_fetch_attempts < MAX_FETCH_ATTEMPTS:
			status_label.text = "Connection failed, retrying (Attempt %d/%d)..." % [_nodes_fetch_attempts + 1, MAX_FETCH_ATTEMPTS]
			print("[Preloader] Connection failed. Retrying in ", FETCH_RETRY_DELAY, " seconds...")
			get_tree().create_timer(FETCH_RETRY_DELAY).timeout.connect(func():
				if is_inside_tree():
					_start_preloading()
			)
			return
			
		print("[Preloader] Failed to fetch nodes online. Trying local cache...")
		if Global.load_json_caches():
			print("[Preloader] Loaded nodes and connections from local JSON caches.")
			_preload_from_local_cache()
			return
		else:
			print("[Preloader] No local cache available.")
			_finish_loading_failed("Connection failed and no local cache found.")
			return

	# If online fetch succeeded, build the queue
	_build_task_queue()

func _preload_from_local_cache() -> void:
	status_label.text = "Server offline. Loading offline caches..."
	task_queue.clear()
	for nid in Global.nodes_data:
		var node = Global.nodes_data[nid]
		var path = node.get("photo_path", "")
		if path != "":
			task_queue.append({
				"type": "image",
				"url": "",
				"photo_path": path
			})
	
	total_tasks = task_queue.size()
	completed_tasks = 0
	
	if total_tasks == 0:
		_finish_loading_success()
		return
		
	# Process cached images frame-by-frame
	_process_disk_cache_queue()

func _process_disk_cache_queue() -> void:
	var index = 0
	for task in task_queue:
		var path = task["photo_path"]
		status_label.text = "Loading (Local): " + path
		if Global.has_image_in_disk_cache(path):
			var tex = Global.load_image_from_disk_cache(path)
			if tex:
				Global.image_cache[path] = tex
		completed_tasks += 1
		_update_progress()
		
		# Yield every 3 loaded images to keep UI responsive
		index += 1
		if index % 3 == 0:
			await get_tree().process_frame
			
	_finish_loading_success()

func _build_task_queue() -> void:
	task_queue.clear()
	
	var base_github_url = Global.base_github_url
	var api_base_url = Global.api_base_url
	
	# Prepare folders
	DirAccess.make_dir_recursive_absolute(Global.CACHE_DIR)
	
	# We will queue connections, schedules, and images
	for nid in Global.nodes_data:
		var node = Global.nodes_data[nid]
		
		# 1. Connection task
		task_queue.append({
			"type": "connection",
			"url": api_base_url + "get_connections.php?from_node_id=" + str(nid),
			"node_id": nid
		})
		
		# 2. Schedule task
		task_queue.append({
			"type": "schedule",
			"url": api_base_url + "get_schedule.php?node_id=" + str(nid),
			"node_id": nid
		})
		
		# 3. Image task
		var path = node.get("photo_path", "")
		if path != "":
			task_queue.append({
				"type": "image",
				"url": base_github_url + path,
				"photo_path": path
			})
			
	total_tasks = task_queue.size()
	completed_tasks = 0
	
	if total_tasks == 0:
		_finish_loading_success()
		return
		
	# Create pool of HTTPRequests
	for i in range(max_concurrent):
		var req = HTTPRequest.new()
		req.timeout = 20.0
		add_child(req)
		http_pool.append(req)
		
	_pump_queue()

func _pump_queue() -> void:
	if completed_tasks >= total_tasks:
		_finish_loading_success()
		return
		
	while active_requests < max_concurrent and task_queue.size() > 0:
		var task = task_queue.pop_front()
		
		# If it's an image and already cached on disk, load it locally and mark complete
		if task["type"] == "image" and Global.has_image_in_disk_cache(task["photo_path"]):
			var tex = Global.load_image_from_disk_cache(task["photo_path"])
			if tex:
				Global.image_cache[task["photo_path"]] = tex
			completed_tasks += 1
			_update_progress()
			# Defer slightly so we don't build a deep stack trace
			call_deferred("_pump_queue")
			continue
			
		# Find idle requestor
		var req = _get_idle_requestor()
		if req:
			active_requests += 1
			req.request_completed.connect(
				func(result, response_code, headers, body):
					_on_task_completed(req, task, result, response_code, headers, body)
			, CONNECT_ONE_SHOT)
			
			# Set status label
			match task["type"]:
				"image":
					status_label.text = "Downloading: " + task["photo_path"]
				"connection":
					status_label.text = "Syncing network: Node " + str(task["node_id"])
				"schedule":
					status_label.text = "Fetching schedule: Node " + str(task["node_id"])
			
			req.request(task["url"])
		else:
			# Put the task back in the queue and wait
			task_queue.push_front(task)
			break

func _get_idle_requestor() -> HTTPRequest:
	for req in http_pool:
		if not req.get_meta("busy", false):
			req.set_meta("busy", true)
			return req
	return null

func _on_task_completed(req: HTTPRequest, task: Dictionary, result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	req.set_meta("busy", false)
	active_requests -= 1
	
	var success = false
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		success = true
		match task["type"]:
			"connection":
				var conns = JSON.parse_string(body.get_string_from_utf8())
				if conns != null:
					Global.connection_cache[task["node_id"]] = conns
				else:
					success = false
			"schedule":
				var schedules = JSON.parse_string(body.get_string_from_utf8())
				if schedules != null:
					Global.schedule_cache[task["node_id"]] = schedules
				else:
					success = false
			"image":
				var img = Image.new()
				var err = img.load_jpg_from_buffer(body)
				if err != OK:
					err = img.load_png_from_buffer(body)
				if err == OK:
					var tex = ImageTexture.create_from_image(img)
					Global.image_cache[task["photo_path"]] = tex
					Global.save_image_to_disk_cache(task["photo_path"], body)
				else:
					success = false
					
	if not success:
		print("[Preloader] Task failed: ", task["type"], " url: ", task["url"])
		
	completed_tasks += 1
	_update_progress()
	_pump_queue()

func _update_progress() -> void:
	if total_tasks > 0:
		var pct = float(completed_tasks) / float(total_tasks) * 100.0
		var tween = create_tween()
		tween.tween_property(loading_bar, "value", pct, 0.15).set_trans(Tween.TRANS_SINE)

func _finish_loading_success() -> void:
	status_label.text = "Sync complete!"
	loading_done = true
	Global.is_preloaded = true
	Global.save_json_caches()
	_check_transition()

func _finish_loading_failed(err_msg: String) -> void:
	status_label.text = "⚠ Preload failed: " + err_msg
	# We still allow proceeding if they press the screen or after a delay,
	# but we let them know. We can treat loading as done so they can still try to play.
	loading_done = true
	_check_transition()

func _check_transition() -> void:
	if animations_done and loading_done:
		var tween = create_tween()
		await tween.tween_property(loading_bar, "value", 100.0, 0.2).finished
		_go_to_next_scene()
