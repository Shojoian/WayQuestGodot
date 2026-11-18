extends Control

func _ready() -> void:
	%BtnBack.pressed.connect(_go_back)
	%BtnBackToMenu.pressed.connect(_go_back)
	%BtnWayfinder.pressed.connect(_start_quest.bind("wayfinder"))
	%BtnWayNavi.pressed.connect(_start_quest.bind("waynavi"))
	# The whole card is a tap target, not just the small chip.
	%CardWayfinder.gui_input.connect(_on_card_input.bind("wayfinder"))
	%CardWayNavi.gui_input.connect(_on_card_input.bind("waynavi"))

	UIMotion.add_press_feedback([%BtnBack, %BtnWayfinder, %BtnWayNavi, %BtnBackToMenu])
	UIMotion.fade_in([%CardWayfinder, %CardWayNavi], 0.1)

func _on_card_input(event: InputEvent, mode_type: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_start_quest(mode_type)

## Android Back (quit_on_go_back is off) does what the on-screen back does.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()

func _go_back() -> void:
	get_tree().change_scene_to_file("res://scenes/mainmenu.tscn")

func _start_quest(mode_type: String) -> void:
	Global.stop_music()
	if mode_type == "wayfinder":
		get_tree().change_scene_to_file("res://scenes/wayfinder.tscn")
	else:
		Global.clear_pano_spheres()
		get_tree().change_scene_to_file("res://waynavi/scenes/waynavi.tscn")
