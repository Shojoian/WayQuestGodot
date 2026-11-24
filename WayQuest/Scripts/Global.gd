# Global.gd
extends Node

signal orientation_changed(is_portrait: bool)
signal xp_updated(new_xp: int)


# We store the basis (orientation) instead of just degrees 
# to preserve the full 3D look/tilt
var saved_camera_basis: Basis = Basis.IDENTITY
var first_load: bool = true
var is_portrait: bool = false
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
var base_github_url: String = "https://raw.githubusercontent.com/MystPh/Panosphere/main/Panospheres/"

func save_image_to_disk_cache(photo_path: String, bytes: PackedByteArray) -> void:
	if not DirAccess.dir_exists_absolute(CACHE_DIR):
		DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	var disk_path = CACHE_DIR + photo_path
	var f = FileAccess.open(disk_path, FileAccess.WRITE)
	if f:
		f.store_buffer(bytes)

func load_image_from_disk_cache(photo_path: String) -> Texture2D:
	var disk_path = CACHE_DIR + photo_path
	if not FileAccess.file_exists(disk_path):
		return null
	var image = Image.new()
	var err = image.load(disk_path)
	if err == OK:
		return ImageTexture.create_from_image(image)
	return null

func has_image_in_disk_cache(photo_path: String) -> bool:
	return FileAccess.file_exists(CACHE_DIR + photo_path)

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
var api_base: String = "https://wayquest.site/api"  # Change to your server URL
var logged_in_user_id: int = -1
var logged_in_full_name: String = ""
var logged_in_role: String = ""  # grade7_student | seniorhigh_student | teacher | admin
var logged_in_grade_level: String = ""
var logged_in_section: String = ""
var logged_in_xp: int = 0:
	set(val):
		logged_in_xp = val
		xp_updated.emit(val)
		_save_auth()
var auth_token: String = ""

func is_logged_in() -> bool:
	return auth_token != "" and logged_in_user_id > 0

func is_senior_high() -> bool:
	return logged_in_role == "seniorhigh_student"

func is_grade7() -> bool:
	return logged_in_role == "grade7_student"

## Pilot test accounts ("test", server id 27): every mission open, and a quiz after every finished
## mission as on a new account. Progress, points and quiz results still save as for any student.
const TEST_ACCOUNT_IDS := [27]
func is_test_account() -> bool:
	return logged_in_user_id in TEST_ACCOUNT_IDS or (logged_in_user_id > 0 and logged_in_full_name.strip_edges().to_lower() == "test")


func is_teacher() -> bool:
	return logged_in_role == "teacher"

func is_admin() -> bool:
	return logged_in_role == "admin"

func clear_auth() -> void:
	logged_in_user_id = -1
	logged_in_full_name = ""
	logged_in_role = ""
	logged_in_grade_level = ""
	logged_in_section = ""
	logged_in_xp = 0
	auth_token = ""
	_save_auth()

func _save_auth() -> void:
	var f = FileAccess.open("user://auth.dat", FileAccess.WRITE)
	if f:
		var d = {
			"token": auth_token,
			"user_id": logged_in_user_id,
			"full_name": logged_in_full_name,
			"role": logged_in_role,
			"grade_level": logged_in_grade_level,
			"section": logged_in_section,
			"xp": logged_in_xp,
		}
		f.store_string(JSON.stringify(d))

func _load_auth() -> void:
	if not FileAccess.file_exists("user://auth.dat"): return
	var f = FileAccess.open("user://auth.dat", FileAccess.READ)
	if f:
		var txt = f.get_as_text().strip_edges()
		if txt.is_empty(): return
		var json = JSON.new()
		var err = json.parse(txt)
		if err == OK and json.data is Dictionary:
			var parsed = json.data
			auth_token          = parsed.get("token", "")
			logged_in_user_id   = int(parsed.get("user_id", -1))
			logged_in_full_name = parsed.get("full_name", "")
			logged_in_role      = parsed.get("role", "")
			logged_in_grade_level = parsed.get("grade_level", "")
			logged_in_section   = parsed.get("section", "")
			logged_in_xp        = int(parsed.get("xp", 0))

func set_auth_from_json(data: Dictionary) -> void:
	logged_in_user_id   = int(data.get("user_id", -1))
	logged_in_full_name = data.get("full_name", "")
	logged_in_role      = data.get("role", "")
	logged_in_grade_level = data.get("grade_level", "")
	logged_in_section   = data.get("section", "")
	logged_in_xp        = int(data.get("xp_points", 0))
	auth_token          = data.get("token", "")
	_save_auth()

enum CableState { UNCRIMPED, CRIMPED, INSERTED, TESTING }
var cable_state: CableState = CableState.UNCRIMPED

# --- PC SIMULATOR STATE VARIABLES ---
var pc_assembled_parts: Array = []
var rj45_cable_built: bool = false
var rj45_cable_sequence: Array = [-1, -1, -1, -1, -1, -1, -1, -1]
var rj45_cable_correct: bool = false
var rj45_cable_tested: bool = false
var pc_ethernet_connected: bool = false
var pc1_ip: String = ""
var pc1_subnet: String = ""
var pc1_dns: String = ""
var pc1_gateway: String = ""
var pc1_network_configured: bool = false
var pc1_ad_ds_installed: bool = false
var pc1_domain_controller_promoted: bool = false
var pc1_domain_name: String = ""
var pc1_ad_users: Array = []
var pc1_dhcp_installed: bool = false
var pc1_dhcp_authorized: bool = false
var pc1_dhcp_scope_configured: bool = false
var pc1_dhcp_scope_activated: bool = false
var pc1_dhcp_scopes: Array = []
var pc2_ip: String = ""
var pc2_dns: String = ""
var pc2_dhcp_enabled: bool = false
var pc2_domain_joined: bool = false
var pc2_logged_in_user: String = ""
var pc2_cmd_verified: bool = false
var avr_power_on: bool = false
var tutorial_step: int = 0
var tutorial_backup_global: Dictionary = {}
var tutorial_backup_asm_mgr: Dictionary = {}
var active_pano_spheres: Array = []
var view_mode: String = ""
var player_position: Vector3 = Vector3.ZERO

# --- OS / BIOS SIMULATION & SETTINGS STATE VARIABLES ---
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
## Which hand the first-person view shows: "right" or "left".
var dominant_hand: String = "right"
# Comfort and feedback options (Settings screen)
var view_bobbing: bool = true       # head bob while walking
var show_quest_intro: bool = false   # set when a quest is picked, so Quest 1/2 open with their briefing once
var skip_mission_intro: bool = false   # set by the automated tests so the briefing does not pause them
var camera_shake: bool = true       # small shake when placing a part / finishing a mission
var vibration_enabled: bool = true  # phone/gamepad rumble for notifications
var ambience_enabled: bool = true   # room ambience and background noises
var show_loading_tips: bool = true  # tips on the loading screen
## Phones: Settings > UI Size (0 Small, 1 Normal, 2 Large, 3 Largest). See MobileUI.gd.
var ui_size: int = 1
## Phones: Settings > Joystick lock. On: the joystick stays in its place. Off: it jumps to where the finger lands.
var joystick_lock: bool = true
## The MobileUI node on phones (null on PCs).
var mobile_ui: Node = null
var mouse_sensitivity: float = 0.003 # Range: 0.001 (slow) – 0.010 (fast)
var speech_volume: float = 1.0  # Range: 0.0 (mute) - 1.0 (max)
var music_volume: float = 0.6   # Range: 0.0 (mute) - 1.0 (max)
var sfx_volume: float = 0.8     # Range: 0.0 (mute) - 1.0 (max)
var is_fullscreen: bool = false
var is_borderless: bool = false

# --- WAYSIMULATOR STATE VARIABLES ---
var is_simulator_mode: bool = false
## Free Build sandbox (COC_Base scene with every module available, no quest gating).
var is_free_build: bool = false
var practice_mode: bool = false      # a mission called from the Free Build Activity List
var practice_returning: bool = false # back from an activity: the Free Build inventory stays as it was
var benchmark_mode: bool = false    # Scripts/tools/MobileBenchmark.gd is running: no other scene change
var practice_guide: bool = true      # the activity shows its Task Progress panel (chosen in the Activity List)
## Random Quest mode: Free Build room, but with randomly generated jobs from Sophie, John and Marie.
var is_random_quest: bool = false

const PC_ASSEMBLY_SCENE := "res://scenes/pc_assembly.tscn"
## Free Build's own room, a copy of COC_Base.tscn: what is placed or moved in it stays out of the
## missions and Random Quest, which use COC_BASE_SCENE. Its name still ends in "COC_Base.tscn"
## because pc_assembly picks that room's behaviour by file name.
const FREE_BUILD_SCENE := "res://scenes/FreeBuild/FreeBuild_COC_Base.tscn"
const COC_BASE_SCENE := "res://scenes/COC_1/COC_Base.tscn"

## The scene that hosts the main PC workstation: the Free Build sandbox when that mode is active,
## otherwise the classic assembly scene. Monitor / cabling scenes return here.
func main_pc_scene_path() -> String:
	if is_free_build:
		return COC_BASE_SCENE if is_random_quest else FREE_BUILD_SCENE
	return PC_ASSEMBLY_SCENE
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

# ── Quest Progress Persistence ────────────────────────────────────────────────
var quest_progress: Dictionary = {} # Key: quest_id (int or str), Value: float percentage 0..100

func get_quest_progress(quest_id: int) -> float:
	if quest_progress.has(quest_id):
		return float(quest_progress[quest_id])
	if quest_progress.has(str(quest_id)):
		return float(quest_progress[str(quest_id)])
	return 0.0

## Fired every time a mission (COC quest or story quest) is finished, also on replays.
signal mission_completed(quest_id: int)
## True while mission_completed fires for a mission this device had already finished before.
var mission_finished_before: bool = false
var coc_mission_started_ms: int = 0

func update_quest_progress(quest_id: int, pct: float) -> void:
	if practice_mode:
		return      # a Free Build activity counts for nothing
	pct = clampf(pct, 0.0, 100.0)
	var current = get_quest_progress(quest_id)
	if pct > current:
		quest_progress[quest_id] = pct
		_save_quest_progress()
	if pct >= 100.0:
		mission_finished_before = current >= 100.0
		mission_completed.emit(quest_id)
		mission_finished_before = false

func _save_quest_progress() -> void:
	var f = FileAccess.open("user://quest_progress.dat", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(quest_progress))

func _load_quest_progress() -> void:
	if not FileAccess.file_exists("user://quest_progress.dat"): return
	var f = FileAccess.open("user://quest_progress.dat", FileAccess.READ)
	if f:
		var parsed = JSON.parse_string(f.get_as_text())
		if parsed is Dictionary:
			quest_progress = parsed

# ── Settings persistence ──────────────────────────────────────────────────────
func save_settings() -> void:
	var f = FileAccess.open("user://settings.dat", FileAccess.WRITE)
	if f:
		var d = {
			"graphics_quality":  graphics_quality,
			"mouse_sensitivity": mouse_sensitivity,
			"dominant_hand":     dominant_hand,
			"view_bobbing":      view_bobbing,
			"camera_shake":      camera_shake,
			"vibration_enabled": vibration_enabled,
			"ambience_enabled":  ambience_enabled,
			"show_loading_tips": show_loading_tips,
			"ui_size":           ui_size,
			"joystick_lock":     joystick_lock,
			"speech_volume":     speech_volume,
			"music_volume":      music_volume,
			"sfx_volume":        sfx_volume,
			"is_fullscreen":     is_fullscreen,
			"is_borderless":     is_borderless,
			"mobile_low_v1":     true,
		}
		f.store_string(JSON.stringify(d))

func load_settings() -> void:
	if not FileAccess.file_exists("user://settings.dat"): return
	var f = FileAccess.open("user://settings.dat", FileAccess.READ)
	if not f: return
	var parsed = JSON.parse_string(f.get_as_text())
	if not parsed is Dictionary: return

	graphics_quality  = int(parsed.get("graphics_quality",  graphics_quality))
	if is_mobile and not parsed.has("mobile_low_v1"):
		graphics_quality = 0      # saved before phones defaulted to Low: Low once, then the player's choice
	mouse_sensitivity = float(parsed.get("mouse_sensitivity", mouse_sensitivity))
	dominant_hand     = "left" if str(parsed.get("dominant_hand", dominant_hand)) == "left" else "right"
	view_bobbing      = bool(parsed.get("view_bobbing",       view_bobbing))
	camera_shake      = bool(parsed.get("camera_shake",       camera_shake))
	vibration_enabled = bool(parsed.get("vibration_enabled",  vibration_enabled))
	ambience_enabled  = bool(parsed.get("ambience_enabled",   ambience_enabled))
	show_loading_tips = bool(parsed.get("show_loading_tips",  show_loading_tips))
	ui_size           = clampi(int(parsed.get("ui_size",      ui_size)), 0, 3)
	joystick_lock     = bool(parsed.get("joystick_lock",      joystick_lock))
	if mobile_ui:
		mobile_ui.call("apply_size")
	speech_volume     = float(parsed.get("speech_volume",     speech_volume))
	music_volume      = float(parsed.get("music_volume",      music_volume))
	sfx_volume        = float(parsed.get("sfx_volume",        sfx_volume))
	is_fullscreen     = bool(parsed.get("is_fullscreen",      is_fullscreen))
	is_borderless     = bool(parsed.get("is_borderless",      is_borderless))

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
	# Automated test runs (WAYQUEST_TEST_NO_MOUSE=1): the window never takes the focus, so the
	# developer's mouse and keyboard stay on their own work. Never set in a real game.
	if _test_no_mouse and DisplayServer.get_name() != "headless":
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_NO_FOCUS, true)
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
	if is_mobile:
		graphics_quality = 0      # phones start on Low (Settings can raise it)
	# The drawn WayQuest UI set on panels, and line icons instead of emoji (PC and phone).
	add_child(preload("res://Scripts/ui/UiSkin.gd").new())
	if is_mobile:
		# Rewrites "Press [E]" / "click" / "[ESC]" style instructions into touch wording everywhere.
		add_child(preload("res://Scripts/ui/TouchTextRewriter.gd").new())
	# Bigger, finger-friendly UI on phones (WAYQUEST_MOBILE_UI=1 tries it on a PC, also headless).
	if (is_mobile and DisplayServer.get_name() != "headless") or OS.get_environment("WAYQUEST_MOBILE_UI") != "":
		mobile_ui = preload("res://Scripts/ui/MobileUI.gd").new()
		mobile_ui.name = "MobileUI"
		add_child(mobile_ui)

	# Default to landscape on mobile
	set_landscape()
	
	# Orientation detection — deferred so viewport is fully sized first
	get_viewport().size_changed.connect(check_orientation)
	call_deferred("check_orientation")
	call_deferred("load_settings")          # restores audio, graphics, sensitivity
	call_deferred("apply_graphics_settings", graphics_quality)
	call_deferred("_load_best_times")
	call_deferred("_load_quest_progress")
	# adb ... --esa command_line_params "--benchmark": the benchmark instead of the game
	if "--benchmark" in OS.get_cmdline_args() or "--benchmark" in OS.get_cmdline_user_args() or "--benchmark-all" in OS.get_cmdline_user_args():
		call_deferred("_start_benchmark")
	call_deferred("_load_auth")
	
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
	var size = get_viewport().get_visible_rect().size
	var new_portrait = size.x < size.y
	is_portrait = new_portrait
	orientation_changed.emit(is_portrait)

# --- ORIENTATION HELPERS ---

## Forces portrait mode on mobile. No-op on desktop.
func set_portrait() -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
	is_portrait = true
	orientation_changed.emit(true)

## Restores landscape mode on mobile. No-op on desktop.
func set_landscape() -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_LANDSCAPE)
	# Let check_orientation update is_portrait after the screen rotates
	call_deferred("check_orientation")

## Allows the screen to follow device rotation (Sensor mode).
func set_sensor() -> void:
	if OS.has_feature("android") or OS.has_feature("ios"):
		DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
	call_deferred("check_orientation")

func play_click() -> void:
	if click_player:
		click_player.play()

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
			vp.scaling_3d_scale = 0.50
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.use_debanding = false
		1: # Medium
			vp.scaling_3d_scale = 0.75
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
	set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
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
	is_free_build = false
	is_random_quest = false
	
	# Reset AssemblyStateManager autoload arrays
	var asm = get_node_or_null("/root/AssemblyStateManager")
	if asm:
		asm.inventory.clear()
		asm.installed_parts.clear()
	print("[Global] Reset all simulator and mode-specific state variables.")

## Test runs only (see _ready): the game never captures the mouse.
var _test_no_mouse := OS.get_environment("WAYQUEST_TEST_NO_MOUSE") != ""

func set_mouse_mode(mode: Input.MouseMode) -> void:
	if _test_no_mouse:
		Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	elif is_mobile and mode == Input.MOUSE_MODE_CAPTURED:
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
	
	var sphere_mesh = SphereMesh.new()
	sphere_mesh.radius = radius
	sphere_mesh.height = radius * 2.0
	sphere.mesh = sphere_mesh
	
	var material = StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_FRONT
	
	var tex = load(texture_path)
	if tex:
		material.albedo_texture = tex
		
	sphere.material_override = material
	
	# Add to the current scene root to avoid inheriting any parent scale/rotation
	var target_parent = parent.get_tree().current_scene if parent.is_inside_tree() and parent.get_tree() else parent
	if not target_parent:
		target_parent = parent
	# The scene is still setting up its children when the camera asks (its _ready): add it next frame.
	# top_level keeps it out of any parent transform, so its position is the camera position.
	sphere.top_level = true
	sphere.scale = Vector3.ONE
	sphere.position = camera.global_position
	sphere.rotation = rotation_vec
	target_parent.add_child.call_deferred(sphere)
	
	active_pano_spheres.append({"sphere": sphere, "camera": camera})
	return sphere

func _process(_delta: float) -> void:
	var valid_entries = []
	for entry in active_pano_spheres:
		var sphere = entry.get("sphere")
		var camera = entry.get("camera")
		if is_instance_valid(sphere) and is_instance_valid(camera):
			if sphere.is_inside_tree() and camera.is_inside_tree():
				sphere.global_position = camera.global_position
			valid_entries.append(entry)
	active_pano_spheres = valid_entries

func _start_benchmark(mode: String = "current") -> void:
	benchmark_mode = true
	var bench: Node = load("res://Scripts/tools/MobileBenchmark.gd").new()
	bench.name = "MobileBenchmark"
	bench.set("mode", mode if mode in ["all", "optimize"] else ("all" if "--benchmark-all" in OS.get_cmdline_user_args() else "current"))
	get_tree().root.add_child(bench)


func change_scene_smooth(target_path: String, fade_out_time: float = 0.4, fade_in_time: float = 0.4) -> void:
	if benchmark_mode: return      # the splash screen must not take over from the benchmark
	if not fade_overlay: return
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var tween = create_tween()
	await tween.tween_property(fade_overlay, "modulate:a", 1.0, fade_out_time)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).finished
	
	LoadingScreen.go(target_path)
	
	# Wait two frames so Godot loads the new scene environment and textures fully
	await get_tree().process_frame
	await get_tree().process_frame
	
	var tween_in = create_tween()
	await tween_in.tween_property(fade_overlay, "modulate:a", 0.0, fade_in_time)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN).finished
	
	fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
