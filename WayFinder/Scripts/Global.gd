# Global.gd
extends Node

signal orientation_changed(is_portrait: bool)
@warning_ignore("unused_signal")
signal xp_updated(new_xp: int)


# We store the basis (orientation) instead of just degrees 
# to preserve the full 3D look/tilt
var saved_camera_basis: Basis = Basis.IDENTITY
var first_load: bool = true
var has_seen_intro: bool = false
var replay_intro: bool = false
var is_portrait: bool = true
var is_mobile: bool = false
var is_network_wired: bool = false
var is_rj45_crimped: bool = false
var is_tutorial_mode: bool = false
var selected_cable_type: String = ""

# --- SCENE TRANSITION OVERLAY ---
var fade_overlay: ColorRect = null
var fade_canvas: CanvasLayer = null

# --- GLOBAL WEB DATA CACHE & DISK CACHE ---
const CACHE_DIR: String = "user://image_cache/"
var nodes_data: Dictionary = {}
var image_cache: Dictionary = {}
var connection_cache: Dictionary = {}
var schedule_cache: Dictionary = {}
var is_preloaded: bool = false
var api_base_url: String = "https://wayquest.site/"
var pano_base_url: String = "https://wayquest.site/backend/panosphere.php?file="
var pano_cache_buster: String = ""

func get_pano_url(photo_path: String) -> String:
	var url := pano_base_url + photo_path
	if pano_cache_buster != "":
		url += "&cb=" + pano_cache_buster
	return url
var base_github_url: String:
	get: return pano_base_url
	set(v): pano_base_url = v

const MAX_MEMORY_TEXTURES: int = 6
var _texture_lru_keys: Array = []

func cache_texture_in_memory(photo_path: String, tex: Texture2D) -> void:
	if tex == null or photo_path == "":
		return
	image_cache[photo_path] = tex
	_texture_lru_keys.erase(photo_path)
	_texture_lru_keys.push_back(photo_path)
	while _texture_lru_keys.size() > MAX_MEMORY_TEXTURES:
		var oldest_key = _texture_lru_keys.pop_front()
		if oldest_key != photo_path:
			image_cache.erase(oldest_key)

func is_valid_image_bytes(bytes: PackedByteArray) -> bool:
	# Reject tiny responses (e.g. HTML error pages) and verify JPEG/PNG/WebP magic bytes.
	if bytes.size() < 4096:
		return false
	var is_jpg := bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF
	var is_png := bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47
	var is_webp := bytes.size() >= 12 and bytes.slice(0, 4).get_string_from_ascii() == "RIFF" and bytes.slice(8, 12).get_string_from_ascii() == "WEBP"
	return is_jpg or is_png or is_webp

func save_image_to_disk_cache(photo_path: String, bytes: PackedByteArray) -> bool:
	if photo_path == "" or not is_valid_image_bytes(bytes):
		return false
	var disk_path := CACHE_DIR + photo_path
	var parent_dir := disk_path.get_base_dir()
	if not DirAccess.dir_exists_absolute(parent_dir):
		DirAccess.make_dir_recursive_absolute(parent_dir)
	var tmp_path := disk_path + ".tmp"
	var f := FileAccess.open(tmp_path, FileAccess.WRITE)
	if not f:
		return false
	f.store_buffer(bytes)
	f.close()
	if DirAccess.rename_absolute(tmp_path, disk_path) != OK:
		DirAccess.remove_absolute(tmp_path)
		return false
	return true

func load_image_from_disk_cache(photo_path: String) -> Texture2D:
	if image_cache.has(photo_path):
		_texture_lru_keys.erase(photo_path)
		_texture_lru_keys.push_back(photo_path)
		return image_cache[photo_path]
	if not has_image_in_disk_cache(photo_path):
		return null
	var disk_path = CACHE_DIR + photo_path
	var image = Image.new()
	var err = image.load(disk_path)
	if err == OK:
		image.generate_mipmaps()
		var tex = ImageTexture.create_from_image(image)
		cache_texture_in_memory(photo_path, tex)
		return tex
	return null

func has_image_in_disk_cache(photo_path: String) -> bool:
	if photo_path == "":
		return false
	var disk_path = CACHE_DIR + photo_path
	if not FileAccess.file_exists(disk_path):
		return false
	var f = FileAccess.open(disk_path, FileAccess.READ)
	if not f:
		return false
	var sz = f.get_length()
	var header := f.get_buffer(12)
	f.close()
	var is_jpg := header.size() >= 3 and header[0] == 0xFF and header[1] == 0xD8 and header[2] == 0xFF
	var is_png := header.size() >= 4 and header[0] == 0x89 and header[1] == 0x50 and header[2] == 0x4E and header[3] == 0x47
	var is_webp := header.size() >= 12 and header.slice(0, 4).get_string_from_ascii() == "RIFF" and header.slice(8, 12).get_string_from_ascii() == "WEBP"
	if sz < 4096 or not (is_jpg or is_png or is_webp):
		DirAccess.remove_absolute(disk_path)
		return false
	return true

func save_json_caches() -> void:
	var f_nodes = FileAccess.open("user://nodes_cache.dat", FileAccess.WRITE)
	if f_nodes:
		f_nodes.store_string(JSON.stringify(nodes_data))
	
	var f_conns = FileAccess.open("user://connections_cache.dat", FileAccess.WRITE)
	if f_conns:
		f_conns.store_string(JSON.stringify(connection_cache))
		
	var f_schedules = FileAccess.open("user://schedules_cache.dat", FileAccess.WRITE)
	if f_schedules:
		f_schedules.store_string(JSON.stringify(schedule_cache))

var _bg_conn_http: HTTPRequest = null
var _bg_conn_queue: Array = []
var _bg_conn_busy: bool = false
var _bg_conn_current_id: int = -1
var synced_connections_session: Dictionary = {}

func sync_connections_in_background(force_refresh: bool = false) -> void:
	if _bg_conn_busy:
		return
	if force_refresh:
		for cached_id in connection_cache.keys():
			if not nodes_data.has(cached_id):
				connection_cache.erase(cached_id)
	_bg_conn_queue.clear()
	for nid in nodes_data:
		if force_refresh:
			if not synced_connections_session.has(nid):
				_bg_conn_queue.append(nid)
		elif not connection_cache.has(nid):
			_bg_conn_queue.append(nid)
	if _bg_conn_queue.is_empty():
		return
	_pump_bg_conn_sync()

func _pump_bg_conn_sync() -> void:
	if _bg_conn_queue.is_empty():
		_bg_conn_busy = false
		save_json_caches()
		return
	if not _bg_conn_http:
		_bg_conn_http = HTTPRequest.new()
		_bg_conn_http.name = "BgConnectionSync"
		_bg_conn_http.timeout = 10.0
		add_child(_bg_conn_http)
		_bg_conn_http.request_completed.connect(_on_bg_conn_received)
		
	_bg_conn_busy = true
	_bg_conn_current_id = _bg_conn_queue.pop_front()
	var url = api_base_url + "get_connections.php?from_node_id=" + str(_bg_conn_current_id)
	var err = _bg_conn_http.request(url)
	if err != OK:
		_bg_conn_busy = false
		_pump_bg_conn_sync()

func _on_bg_conn_received(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var conns = JSON.parse_string(body.get_string_from_utf8())
		if conns != null and _bg_conn_current_id != -1:
			connection_cache[_bg_conn_current_id] = conns
			synced_connections_session[_bg_conn_current_id] = true
	_bg_conn_busy = false
	_pump_bg_conn_sync()

signal photo_preload_progress(cached_count: int, total_count: int)

var _bg_photo_http: HTTPRequest = null
var _bg_photo_queue: Array[String] = []
var _bg_photo_busy: bool = false
var _bg_photo_current_path: String = ""
var bg_photo_failed_count: int = 0

func is_photo_preload_busy() -> bool:
	return _bg_photo_busy or not _bg_photo_queue.is_empty()

func get_photo_cache_counts() -> Vector2i:
	var seen := {}
	var cached := 0
	for node in nodes_data.values():
		var p := str(node.get("photo_path", ""))
		if p == "" or seen.has(p):
			continue
		seen[p] = true
		if has_image_in_disk_cache(p):
			cached += 1
	return Vector2i(cached, seen.size())

func clear_all_caches() -> void:
	pano_cache_buster = str(int(Time.get_unix_time_from_system()))
	image_cache.clear()
	_texture_lru_keys.clear()
	connection_cache.clear()
	synced_connections_session.clear()
	_bg_conn_queue.clear()
	_bg_conn_busy = false
	_bg_conn_current_id = -1
	if _bg_conn_http:
		_bg_conn_http.cancel_request()
	_bg_photo_queue.clear()
	_bg_photo_busy = false
	_bg_photo_current_path = ""
	if _bg_photo_http:
		_bg_photo_http.cancel_request()

	if DirAccess.dir_exists_absolute(CACHE_DIR):
		var dir := DirAccess.open(CACHE_DIR)
		if dir:
			dir.list_dir_begin()
			var fname := dir.get_next()
			while fname != "":
				if not dir.current_is_dir():
					dir.remove(fname)
				fname = dir.get_next()
			dir.list_dir_end()
	for cache_file in ["user://nodes_cache.dat", "user://connections_cache.dat"]:
		if FileAccess.file_exists(cache_file):
			DirAccess.remove_absolute(cache_file)

func preload_all_photos_in_background() -> void:
	if _bg_photo_busy:
		return
	bg_photo_failed_count = 0
	_bg_photo_queue.clear()
	for node in nodes_data.values():
		var p := str(node.get("photo_path", ""))
		if p != "" and not _bg_photo_queue.has(p) and not has_image_in_disk_cache(p):
			_bg_photo_queue.append(p)
	var counts := get_photo_cache_counts()
	photo_preload_progress.emit(counts.x, counts.y)
	if _bg_photo_queue.is_empty():
		return
	_pump_bg_photo_sync()

func _pump_bg_photo_sync() -> void:
	if _bg_photo_queue.is_empty():
		_bg_photo_busy = false
		_bg_photo_current_path = ""
		return
	if not _bg_photo_http:
		_bg_photo_http = HTTPRequest.new()
		_bg_photo_http.name = "BgPhotoSync"
		_bg_photo_http.timeout = 25.0
		add_child(_bg_photo_http)
		_bg_photo_http.request_completed.connect(_on_bg_photo_received)

	_bg_photo_busy = true
	_bg_photo_current_path = _bg_photo_queue.pop_front()
	var err = _bg_photo_http.request(get_pano_url(_bg_photo_current_path))
	if err != OK:
		bg_photo_failed_count += 1
		_bg_photo_busy = false
		_bg_photo_current_path = ""
		_pump_bg_photo_sync()

func _on_bg_photo_received(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200 or not save_image_to_disk_cache(_bg_photo_current_path, body):
		bg_photo_failed_count += 1
	var counts := get_photo_cache_counts()
	photo_preload_progress.emit(counts.x, counts.y)
	_bg_photo_busy = false
	_bg_photo_current_path = ""
	_pump_bg_photo_sync()

func load_json_caches() -> bool:
	if not FileAccess.file_exists("user://nodes_cache.dat"):
		return false
		
	var f_nodes = FileAccess.open("user://nodes_cache.dat", FileAccess.READ)
	if f_nodes:
		var parsed = JSON.parse_string(f_nodes.get_as_text())
		if parsed is Dictionary:
			nodes_data.clear()
			for k in parsed:
				nodes_data[int(k)] = parsed[k]
			
	var f_conns = FileAccess.open("user://connections_cache.dat", FileAccess.READ)
	if f_conns:
		var parsed = JSON.parse_string(f_conns.get_as_text())
		if parsed is Dictionary:
			connection_cache.clear()
			for k in parsed:
				connection_cache[int(k)] = parsed[k]
			
	var f_schedules = FileAccess.open("user://schedules_cache.dat", FileAccess.READ)
	if f_schedules:
		var parsed = JSON.parse_string(f_schedules.get_as_text())
		if parsed is Dictionary:
			schedule_cache.clear()
			for k in parsed:
				schedule_cache[int(k)] = parsed[k]
			
	return nodes_data.size() > 0

# --- AUTH / LOGIN STATE ---
# Removed login system

enum CableState { UNCRIMPED, CRIMPED, INSERTED, TESTING }
var cable_state: CableState = CableState.UNCRIMPED

# --- PC SIMULATOR STATE VARIABLES ---
var pc_assembled_parts: Array = []
var rj45_cable_built: bool = false
var rj45_cable_sequence: Array = [-1, -1, -1, -1, -1, -1, -1, -1]
var rj45_cable_correct: bool = false
var rj45_cable_tested: bool = false
var pc_ethernet_connected: bool = false
var avr_power_on: bool = false
var tutorial_step: int = 0
var tutorial_backup_global: Dictionary = {}
var tutorial_backup_asm_mgr: Dictionary = {}
var active_pano_spheres: Array = []
var view_mode: String = ""
var initial_nav_mode: String = "wayfinder"
var resume_cached_mode: bool = false
var cached_nav_session: Dictionary = {}
const NAV_SESSION_CACHE_PATH := "user://nav_session_cache.json"
var player_position: Vector3 = Vector3.ZERO

# --- OS / BIOS SIMULATION STATE VARIABLES ---
@warning_ignore("unused_signal")
signal os_installed_completed
var is_pc_power_on: bool = false
var usb_quest_state: int = 0 # 0: NOT_STARTED, 1: HAS_USB, 2: INSERTING, 3: INSERTED
var is_os_installed: bool = false
var quest2_completed: bool = false
var os_installed_disk: String = "" # "SSD" or "HDD"
var player_name: String = ""
var bios_boot_device: String = "SSD 128GB" # Default boot device
var seen_blue_screen_loop: bool = false
var shown_sophie_usb_dialog: bool = false
var shown_sophie_quest_welcome: bool = false
var saved_player_transform: Transform3D = Transform3D.IDENTITY
var has_saved_player_transform: bool = false
var q2_saved_sim_stage: int = -1 # -1: NOT_SAVED, other values map to SIM_STAGE
var q2_saved_ssd_formatted: bool = false
var q2_saved_ssd_deleted: bool = false
var graphics_quality: int = 2 # 0: Low, 1: Medium, 2: High, 3: Ultra
var mouse_sensitivity: float = 0.003 # Range: 0.001 (slow) – 0.010 (fast)
var speech_volume: float = 1.0  # Range: 0.0 (mute) - 1.0 (max)
var music_volume: float = 0.6   # Range: 0.0 (mute) - 1.0 (max)
var sfx_volume: float = 0.8     # Range: 0.0 (mute) - 1.0 (max)
var is_fullscreen: bool = false
var is_borderless: bool = false
var haptics_enabled: bool = true # Settings > Vibration Feedback
var high_contrast: bool = false  # Settings > High Contrast Mode (WayNavi map labels and pins)

# --- WAYSIMULATOR STATE VARIABLES ---
var is_simulator_mode: bool = false
var simulator_quest_type: String = "" # "rj45", "assembly", or "os"
var active_simulator_quest: int = 0
var quest_start_time_global: float = 0.0
var approached_quest_model: bool = false
var simulator_best_times: Dictionary = {} # Keys: quest type strings, Values: float seconds
var is_pc_quest_mode: bool = false

func get_best_time_str(quest_type: String) -> String:
	if not simulator_best_times.has(quest_type):
		return "--:--"
	var secs = simulator_best_times[quest_type]
	var minutes = int(secs / 60.0)
	var seconds = fmod(secs, 60.0)
	return "%02d:%05.2f" % [minutes, seconds]

func update_best_time(quest_type: String, elapsed: float) -> bool:
	## Returns true if this is a new record
	if not simulator_best_times.has(quest_type) or elapsed < simulator_best_times[quest_type]:
		simulator_best_times[quest_type] = elapsed
		_save_best_times()
		return true
	return false

func _save_best_times() -> void:
	var f = FileAccess.open("user://simulator_best_times.dat", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(simulator_best_times))

func _load_best_times() -> void:
	if not FileAccess.file_exists("user://simulator_best_times.dat"): return
	var f = FileAccess.open("user://simulator_best_times.dat", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			simulator_best_times = parsed

# ── Settings persistence ──────────────────────────────────────────────────────
func save_settings() -> void:
	var f = FileAccess.open("user://settings.dat", FileAccess.WRITE)
	if f:
		var d = {
			"graphics_quality":  graphics_quality,
			"mouse_sensitivity": mouse_sensitivity,
			"speech_volume":     speech_volume,
			"music_volume":      music_volume,
			"sfx_volume":        sfx_volume,
			"is_fullscreen":     is_fullscreen,
			"is_borderless":     is_borderless,
			"haptics_enabled":   haptics_enabled,
			"high_contrast":     high_contrast,
			"has_seen_intro":    has_seen_intro,
		}
		f.store_string(JSON.stringify(d))

func load_settings() -> void:
	if not FileAccess.file_exists("user://settings.dat"): return
	var f = FileAccess.open("user://settings.dat", FileAccess.READ)
	if not f: return
	var parsed = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary: return

	graphics_quality  = int(parsed.get("graphics_quality",  graphics_quality))
	mouse_sensitivity = float(parsed.get("mouse_sensitivity", mouse_sensitivity))
	speech_volume     = float(parsed.get("speech_volume",     speech_volume))
	music_volume      = float(parsed.get("music_volume",      music_volume))
	sfx_volume        = float(parsed.get("sfx_volume",        sfx_volume))
	is_fullscreen     = bool(parsed.get("is_fullscreen",      is_fullscreen))
	is_borderless     = bool(parsed.get("is_borderless",      is_borderless))
	haptics_enabled   = bool(parsed.get("haptics_enabled",    haptics_enabled))
	high_contrast     = bool(parsed.get("high_contrast",      high_contrast))
	has_seen_intro    = bool(parsed.get("has_seen_intro",     has_seen_intro))

	# Apply audio volumes immediately
	_apply_saved_audio()
	# Apply screen mode (desktop only)
	if not is_mobile and DisplayServer.get_name() != "headless":
		if is_fullscreen:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif is_borderless:
			DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)

# Apply stored audio levels to AudioServer buses
func _apply_saved_audio() -> void:
	var music_idx = AudioServer.get_bus_index("Music")
	if music_idx >= 0:
		if music_volume <= 0.01:
			AudioServer.set_bus_mute(music_idx, true)
		else:
			AudioServer.set_bus_mute(music_idx, false)
			AudioServer.set_bus_volume_db(music_idx, linear_to_db(music_volume))
	var sfx_idx = AudioServer.get_bus_index("SFX")
	if sfx_idx >= 0:
		if sfx_volume <= 0.01:
			AudioServer.set_bus_mute(sfx_idx, true)
		else:
			AudioServer.set_bus_mute(sfx_idx, false)
			AudioServer.set_bus_volume_db(sfx_idx, linear_to_db(sfx_volume))


# --- AUDIO SYSTEM ---
@onready var click_player: AudioStreamPlayer = AudioStreamPlayer.new()
@onready var bg_music_player: AudioStreamPlayer = AudioStreamPlayer.new()

var click_sound = preload("res://Sounds/universfield-computer-mouse-click-02-383961.mp3")
var bg_music = preload("res://Sounds/bgmusiclofi.mp3")

func _ready() -> void:
	# SFX player
	add_child(click_player)
	click_player.stream = click_sound
	click_player.bus = &"SFX"
	
	# BG Music player (looping)
	add_child(bg_music_player)
	bg_music_player.stream = bg_music
	bg_music_player.bus = &"Music"
	bg_music_player.volume_db = -6.0  # Slightly quieter since it's background
	# Enable looping on the stream
	if bg_music_player.stream is AudioStreamMP3:
		bg_music_player.stream.loop = true
	
	# Detect mobile — use OS feature tags only (reliable, set by Godot export template)
	is_mobile = OS.has_feature("android") or OS.has_feature("ios") or OS.has_feature("mobile")
	
	# Default to portrait on mobile
	set_portrait()
	
	# Orientation detection — deferred so viewport is fully sized first
	get_viewport().size_changed.connect(check_orientation)
	call_deferred("check_orientation")
	call_deferred("load_settings")          # restores audio, graphics, sensitivity
	call_deferred("apply_graphics_settings", graphics_quality)
	call_deferred("_load_best_times")
	
	# Create persistent scene transition overlay CanvasLayer
	fade_canvas = CanvasLayer.new()
	fade_canvas.layer = 99
	add_child(fade_canvas)
	
	fade_overlay = ColorRect.new()
	fade_overlay.name = "FadeOverlay"
	fade_overlay.color = Color(0.012, 0.025, 0.065, 1.0) # Matches the splash screen BG
	fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade_overlay.modulate.a = 0.0
	fade_canvas.add_child(fade_overlay)
	
	# Free stale panorama spheres when the scene changes
	get_tree().node_removed.connect(_on_node_removed)

func _on_node_removed(_node: Node) -> void:
	# Clean up any panorama spheres that belonged to the removed scene
	var valid_entries: Array = []
	for entry in active_pano_spheres:
		var sphere = entry.get("sphere")
		if is_instance_valid(sphere):
			valid_entries.append(entry)
	active_pano_spheres = valid_entries

## Frees and clears all tracked mobile panorama spheres immediately.
func clear_pano_spheres() -> void:
	for entry in active_pano_spheres:
		var sphere = entry.get("sphere")
		if is_instance_valid(sphere):
			sphere.queue_free()
	active_pano_spheres.clear()

func check_orientation() -> void:
	var win := get_window()
	var base := Vector2i(648, 1152)
	if win.content_scale_size != base:
		win.content_scale_size = base
	is_portrait = true
	orientation_changed.emit(true)

# --- ORIENTATION HELPERS ---

## Forces portrait mode on mobile.
func set_portrait() -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	is_portrait = true
	orientation_changed.emit(true)

## Restores portrait mode (locked to full portrait).
func set_landscape() -> void:
	set_portrait()

## Allows the screen to follow device rotation (locked to portrait).
func set_sensor() -> void:
	set_portrait()

func play_click() -> void:
	if click_player:
		click_player.play()

## Phone buzz for taps and arrivals; silent when Vibration Feedback is off.
func vibrate(ms: int) -> void:
	if is_mobile and haptics_enabled:
		Input.vibrate_handheld(ms)

func start_music() -> void:
	if bg_music_player and not bg_music_player.playing:
		bg_music_player.play()

func stop_music() -> void:
	if bg_music_player and bg_music_player.playing:
		# Fade out for a smooth transition
		var tween = create_tween()
		tween.tween_property(bg_music_player, "volume_db", -40.0, 0.8)
		tween.tween_callback(bg_music_player.stop)
		tween.tween_callback(func(): bg_music_player.volume_db = -6.0)

func register_buttons(root: Node) -> void:
	for child in root.get_children():
		if child is Button:
			if not child.pressed.is_connected(play_click):
				child.pressed.connect(play_click)
		if child.get_child_count() > 0:
			register_buttons(child)

func apply_graphics_settings(level: int) -> void:
	graphics_quality = level
	var vp = get_viewport()
	if not vp: return
	
	match level:
		0: # Low
			vp.scaling_3d_scale = 0.85
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.use_debanding = false
		1: # Medium
			vp.scaling_3d_scale = 1.00
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.use_debanding = true
		2: # High
			vp.scaling_3d_scale = 1.00
			vp.msaa_3d = Viewport.MSAA_4X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.use_debanding = true
		3: # Ultra
			vp.scaling_3d_scale = 1.00
			vp.msaa_3d = Viewport.MSAA_8X
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA
			vp.use_debanding = true
	print("[Graphics] Applied quality level: ", level)

func reset_mode_states() -> void:
	# Free any leftover panorama spheres from the previous scene
	clear_pano_spheres()
	
	is_network_wired = false
	is_rj45_crimped = false
	is_tutorial_mode = false
	selected_cable_type = ""
	cable_state = CableState.UNCRIMPED
	
	# PC Simulator / Cable states
	pc_assembled_parts.clear()
	rj45_cable_built = false
	rj45_cable_sequence = [-1, -1, -1, -1, -1, -1, -1, -1]
	rj45_cable_correct = false
	rj45_cable_tested = false
	pc_ethernet_connected = false
	avr_power_on = false
	tutorial_step = 0
	tutorial_backup_global.clear()
	tutorial_backup_asm_mgr.clear()
	view_mode = ""
	player_position = Vector3.ZERO
	
	# OS / BIOS simulation states
	is_pc_power_on = false
	usb_quest_state = 0
	is_os_installed = false
	quest2_completed = false
	os_installed_disk = ""
	player_name = ""
	bios_boot_device = "SSD 128GB"
	seen_blue_screen_loop = false
	shown_sophie_usb_dialog = false
	shown_sophie_quest_welcome = false
	saved_player_transform = Transform3D.IDENTITY
	has_saved_player_transform = false
	q2_saved_sim_stage = -1
	q2_saved_ssd_formatted = false
	q2_saved_ssd_deleted = false
	
	# Simulator/Quest state
	is_simulator_mode = false
	simulator_quest_type = ""
	active_simulator_quest = 0
	quest_start_time_global = 0.0
	approached_quest_model = false
	is_pc_quest_mode = false
	
	# Reset AssemblyStateManager autoload arrays
	var asm = get_node_or_null("/root/AssemblyStateManager")
	if asm:
		asm.inventory.clear()
		asm.installed_parts.clear()
	print("[Global] Reset all simulator and mode-specific state variables.")

func set_mouse_mode(mode: Input.MouseMode) -> void:
	if is_mobile and mode == Input.MOUSE_MODE_CAPTURED:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	else:
		Input.set_mouse_mode(mode)

func get_female_voice() -> String:
	var voices = DisplayServer.tts_get_voices()
	
	# Prioritized keywords for premium natural/human-sounding English female voices
	var premium_names = [
		"aria",
		"jenny",
		"samantha",
		"zira mobile",
		"hazel mobile",
		"zira",
		"hazel",
		"female"
	]
	
	# Priority 1: Match by premium names in English
	for key in premium_names:
		for voice in voices:
			var lang = str(voice.get("language", "")).to_lower()
			var vname = str(voice.get("name", "")).to_lower()
			if ("en" in lang) and (key in vname):
				return voice.get("id", "")
				
	# Priority 2: General English Female check
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		var gender = str(voice.get("gender", "")).to_lower()
		var vname = str(voice.get("name", "")).to_lower()
		if ("en" in lang) and (gender == "female" or "female" in vname):
			return voice.get("id", "")
			
	# Priority 3: Any English voice
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		if "en" in lang:
			return voice.get("id", "")
			
	# Fallback: First available voice
	if not voices.is_empty():
		return voices[0].get("id", "")
		
	return ""

func get_teenage_male_voice() -> String:
	var voices = DisplayServer.tts_get_voices()
	
	# Prioritized keywords for premium natural/youthful/friendly male voices
	var premium_names = [
		"guy",
		"natural male",
		"teenage male",
		"boy",
		"young male",
		"david",
		"mark",
		"george",
		"ravi",
		"male"
	]
	
	# Priority 1: Match by premium/specific male names in English
	for key in premium_names:
		for voice in voices:
			var lang = str(voice.get("language", "")).to_lower()
			var vname = str(voice.get("name", "")).to_lower()
			if ("en" in lang) and (key in vname):
				return voice.get("id", "")
				
	# Priority 2: General English Male check
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		var gender = str(voice.get("gender", "")).to_lower()
		var vname = str(voice.get("name", "")).to_lower()
		if ("en" in lang) and (gender == "male" or "male" in vname):
			return voice.get("id", "")
			
	# Priority 3: Any English voice
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		if "en" in lang:
			return voice.get("id", "")
			
	# Fallback: First available voice
	if not voices.is_empty():
		return voices[0].get("id", "")
		
	return ""

func get_teenage_female_voice() -> String:
	var voices = DisplayServer.tts_get_voices()
	
	# Prioritized keywords for premium natural/youthful/friendly female voices
	var premium_names = [
		"jenny",
		"aria",
		"samantha",
		"teenage female",
		"girl",
		"young female",
		"zira mobile",
		"hazel mobile",
		"zira",
		"hazel",
		"eva",
		"susan",
		"female"
	]
	
	# Priority 1: Match by premium/specific female names in English
	for key in premium_names:
		for voice in voices:
			var lang = str(voice.get("language", "")).to_lower()
			var vname = str(voice.get("name", "")).to_lower()
			if ("en" in lang) and (key in vname):
				return voice.get("id", "")
				
	# Priority 2: General English Female check
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		var gender = str(voice.get("gender", "")).to_lower()
		var vname = str(voice.get("name", "")).to_lower()
		if ("en" in lang) and (gender == "female" or "female" in vname):
			return voice.get("id", "")
			
	# Priority 3: Any English voice
	for voice in voices:
		var lang = str(voice.get("language", "")).to_lower()
		if "en" in lang:
			return voice.get("id", "")
			
	# Fallback: First available voice
	if not voices.is_empty():
		return voices[0].get("id", "")
		
	return ""

func setup_mobile_panorama(parent: Node, texture_path: String, radius: float = 100.0, rotation_vec: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	if not (is_mobile or OS.has_feature("mobile")):
		return null
		
	var camera: Camera3D = null
	for child in parent.get_children():
		if child is Camera3D:
			camera = child
			break
	if not camera:
		for child in parent.get_children():
			var cam = child.find_child("*", true, false)
			if cam is Camera3D:
				camera = cam
				break
	if not camera and parent is Camera3D:
		camera = parent
		
	if not camera:
		return null
		
	var sphere = MeshInstance3D.new()
	sphere.name = "MobilePanoramaSphere"
	sphere.scale = Vector3.ONE
	
	var sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	sphere_mesh.radial_segments = 128
	sphere_mesh.rings = 64
	sphere.mesh = sphere_mesh
	
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_FRONT
	material.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	
	var tex = load(texture_path)
	if tex:
		material.albedo_texture = tex
		
	sphere.material_override = material
	
	# Add to the current scene root to avoid inheriting any parent scale/rotation
	var target_parent = parent.get_tree().current_scene if parent.is_inside_tree() and parent.get_tree() else parent
	if not target_parent:
		target_parent = parent
	if target_parent.is_node_ready():
		target_parent.add_child(sphere)
		sphere.global_position = camera.global_position
	else:
		# The panorama is usually requested from a camera's _ready(), while the
		# scene root is still setting up its children: adding a child there fails
		# with "Parent node is busy setting up children", so wait a frame. The
		# per-frame sync in _process() puts it on the camera afterwards.
		target_parent.add_child.call_deferred(sphere)
		sphere.position = camera.position
	sphere.rotation = rotation_vec
	
	active_pano_spheres.append({"sphere": sphere, "camera": camera})
	return sphere

func _process(_delta: float) -> void:
	if active_pano_spheres.is_empty():
		return
	var valid_entries = []
	for entry in active_pano_spheres:
		var sphere = entry.get("sphere")
		var camera = entry.get("camera")
		if is_instance_valid(sphere) and is_instance_valid(camera) \
				and sphere.is_inside_tree() and camera.is_inside_tree():
			sphere.global_position = camera.global_position
			valid_entries.append(entry)
	active_pano_spheres = valid_entries

func change_scene_smooth(target_path: String, fade_out_time: float = 0.4, fade_in_time: float = 0.4) -> void:
	if not fade_overlay: return
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween = create_tween()
	await tween.tween_property(fade_overlay, "modulate:a", 1.0, fade_out_time)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).finished
	
	get_tree().change_scene_to_file(target_path)
	
	# Wait two frames so Godot loads the new scene environment and textures fully
	await get_tree().process_frame
	await get_tree().process_frame
	
	var tween_in = create_tween()
	await tween_in.tween_property(fade_overlay, "modulate:a", 0.0, fade_in_time)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN).finished
	
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE


func save_nav_session(session: Dictionary) -> void:
	cached_nav_session = session.duplicate(true)
	var f := FileAccess.open(NAV_SESSION_CACHE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(cached_nav_session))


func load_nav_session() -> Dictionary:
	if cached_nav_session.is_empty() and FileAccess.file_exists(NAV_SESSION_CACHE_PATH):
		var f := FileAccess.open(NAV_SESSION_CACHE_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			if parsed is Dictionary:
				cached_nav_session = parsed
	return cached_nav_session


func clear_nav_session() -> void:
	cached_nav_session = {}
	if FileAccess.file_exists(NAV_SESSION_CACHE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(NAV_SESSION_CACHE_PATH))
