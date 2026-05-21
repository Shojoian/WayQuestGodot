extends TextureRect
# Attached to PlugVisual – becomes the unified draggable LAN cable after crimping.

var is_crimped := false
var is_plugged_in := false
var slots_data_a: Array = []
var slots_data_b: Array = []

var _dragging := false
var _drag_offset := Vector2.ZERO
var _original_position := Vector2.ZERO

func _ready():
	mouse_filter = Control.MOUSE_FILTER_IGNORE  # disabled until crimped

func enable_drag():
	is_crimped = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	mouse_default_cursor_shape = Control.CURSOR_MOVE

func _gui_input(event: InputEvent) -> void:
	if not is_crimped or is_plugged_in:
		return

	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging = true
			_drag_offset = global_position - get_global_mouse_position()
			z_index = 50
			_original_position = global_position
			accept_event()
		else:
			_dragging = false
			z_index = 0
			_try_plug_into_tester()
			accept_event()

func _process(_delta: float) -> void:
	if _dragging:
		global_position = get_global_mouse_position() + _drag_offset

func _try_plug_into_tester() -> void:
	var testers = get_tree().get_nodes_in_group("lan_tester")
	for tester in testers:
		if tester.port_hovered(get_global_mouse_position() + size / 2.0):
			is_plugged_in = true
			mouse_filter = Control.MOUSE_FILTER_IGNORE
			# Snap to the port position
			var snap_pos = tester.get_port_snap_position(size)
			var snap_tween = create_tween()
			snap_tween.tween_property(self, "global_position", snap_pos, 0.25) \
				.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			await snap_tween.finished
			tester.start_test(slots_data_a, slots_data_b)
			return
