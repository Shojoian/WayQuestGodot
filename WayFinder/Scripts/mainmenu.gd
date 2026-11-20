extends Control

const ICON_SFX_ON := preload("res://assets/icons/volume_up.svg")
const ICON_SFX_OFF := preload("res://assets/icons/volume_off.svg")

@onready var btn_start: Button = %BtnStart
@onready var btn_modes: Button = %BtnModes
@onready var btn_schedule: Button = %BtnSchedule
@onready var btn_settings: Button = %BtnSettings
@onready var btn_exit: Button = %BtnExit
@onready var btn_sfx: Button = %BtnSfx

func _ready() -> void:
	btn_start.pressed.connect(_on_start_pressed)
	btn_modes.pressed.connect(_on_modes_pressed)
	btn_schedule.pressed.connect(_on_schedule_pressed)
	btn_settings.pressed.connect(_on_settings_pressed)
	btn_exit.pressed.connect(_on_exit_pressed)
	btn_sfx.pressed.connect(_on_sfx_toggled)
	_refresh_sfx()

	UIMotion.add_press_feedback([btn_start, btn_modes, btn_schedule, btn_settings, btn_exit, btn_sfx])
	UIMotion.fade_in([%Hero, %MenuCard], 0.12)

func _on_start_pressed() -> void:
	Global.stop_music()
	Global.initial_nav_mode = "wayfinder"
	get_tree().change_scene_to_file("res://scenes/wayquest_nav.tscn")

func _on_modes_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/choosemode.tscn")

func _on_schedule_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/schedule.tscn")

func _on_settings_pressed() -> void:
	get_tree().change_scene_to_file("res://scenes/settings.tscn")

func _on_exit_pressed() -> void:
	get_tree().quit()

func _on_sfx_toggled() -> void:
	var idx := AudioServer.get_bus_index("SFX")
	if idx >= 0:
		AudioServer.set_bus_mute(idx, not AudioServer.is_bus_mute(idx))
	_refresh_sfx()

func _refresh_sfx() -> void:
	var idx := AudioServer.get_bus_index("SFX")
	var on := idx < 0 or not AudioServer.is_bus_mute(idx)
	btn_sfx.text = "SFX: On" if on else "SFX: Off"
	btn_sfx.icon = ICON_SFX_ON if on else ICON_SFX_OFF
