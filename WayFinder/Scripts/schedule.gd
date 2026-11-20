extends Control

var _schedule_view: ScheduleView

func _ready() -> void:
	_schedule_view = ScheduleView.new()
	_schedule_view.back_requested.connect(_go_back)
	_schedule_view.navigate_requested.connect(_on_navigate_requested)
	add_child(_schedule_view)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")


func _on_navigate_requested(entry: Dictionary, nav_mode: String) -> void:
	Global.stop_music()
	Global.clear_pano_spheres()
	Global.initial_nav_mode = "wayfinder" if nav_mode == "wayfinder" else "waynavi"
	Global.pending_nav_destination = entry.duplicate(true)
	get_tree().change_scene_to_file("res://scenes/wayquest_nav.tscn")
