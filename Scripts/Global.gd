# Global.gd
extends Node

signal orientation_changed(is_portrait: bool)

# We store the basis (orientation) instead of just degrees 
# to preserve the full 3D look/tilt
var saved_camera_basis: Basis = Basis.IDENTITY
var first_load: bool = true
var is_portrait: bool = false
var is_network_wired: bool = false
var is_rj45_crimped: bool = false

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
var view_mode: String = ""
var player_position: Vector3 = Vector3.ZERO

# --- OS / BIOS SIMULATION STATE VARIABLES ---
signal os_installed_completed
var is_pc_power_on: bool = false
var usb_quest_state: int = 0 # 0: NOT_STARTED, 1: HAS_USB, 2: INSERTING, 3: INSERTED
var is_os_installed: bool = false
var os_installed_disk: String = "" # "SSD" or "HDD"
var player_name: String = ""
var bios_boot_device: String = "SSD 128GB" # Default boot device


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
	
	# Default to landscape on mobile
	set_landscape()
	
	# Orientation detection — deferred so viewport is fully sized first
	get_viewport().size_changed.connect(check_orientation)
	call_deferred("check_orientation")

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
