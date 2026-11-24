# Scripts/player/TouchJoystick.gd
# On-screen movement stick. Claims exactly one touch index, so other fingers
# (look pad, action buttons) keep working at the same time.
# Output goes straight into the InputMap via Input.action_press(action, strength),
# so gameplay code reads it with Input.get_vector("move_left", ...) like a keyboard.
extends Control
class_name TouchJoystick

@export var action_left: StringName = &"move_left"
@export var action_right: StringName = &"move_right"
@export var action_up: StringName = &"move_forward"
@export var action_down: StringName = &"move_back"

## Pixels the nub can travel from the centre.
@export var radius: float = 80.0
## Below this fraction of `radius` the stick reports zero.
@export_range(0.0, 0.9) var deadzone: float = 0.12
## If true the pad jumps to where the finger lands inside this control (unless Settings > Joystick lock is on).
@export var floating: bool = true
## Locked: how far from the pad's centre a touch still takes the stick (times `radius`).
const LOCK_REACH := 1.8

@onready var _pad: TextureRect = $Pad
@onready var _nub: TextureRect = $Pad/Nub

var output: Vector2 = Vector2.ZERO
var _touch_index: int = -1
var _rest_offsets: Array[float] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nub.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pad.modulate.a = 0.55
	# Remember the anchored layout so release() can snap back after a floating touch.
	_rest_offsets = [_pad.offset_left, _pad.offset_top, _pad.offset_right, _pad.offset_bottom]
	_center_nub.call_deferred()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1 and get_global_rect().has_point(touch.position) and (not Global.joystick_lock or _near_pad(touch.position)):
			_touch_index = touch.index
			if floating and not Global.joystick_lock:
				_pad.position = (touch.position - global_position) - _pad.size * 0.5
			_pad.modulate.a = 0.9
			_update_stick(touch.position)
			get_viewport().set_input_as_handled()
		elif not touch.pressed and touch.index == _touch_index:
			release()
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_update_stick(drag.position)
			get_viewport().set_input_as_handled()


func _near_pad(at: Vector2) -> bool:
	return at.distance_to(_pad.global_position + _pad.size * 0.5) <= radius * LOCK_REACH


## Drops the stick back to centre and releases all move actions.
func release() -> void:
	_touch_index = -1
	output = Vector2.ZERO
	if _rest_offsets.size() == 4:
		_pad.offset_left = _rest_offsets[0]
		_pad.offset_top = _rest_offsets[1]
		_pad.offset_right = _rest_offsets[2]
		_pad.offset_bottom = _rest_offsets[3]
	_pad.modulate.a = 0.55
	_center_nub()
	_push_actions()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and _touch_index != -1:
		release()
	elif what == NOTIFICATION_EXIT_TREE:
		output = Vector2.ZERO
		_push_actions()


func _update_stick(screen_pos: Vector2) -> void:
	var center := _pad.global_position + _pad.size * 0.5
	var offset := (screen_pos - center).limit_length(radius)
	_nub.position = _pad.size * 0.5 + offset - _nub.size * 0.5
	var v := offset / radius
	output = Vector2.ZERO if v.length() < deadzone else v
	_push_actions()


func _center_nub() -> void:
	_nub.position = _pad.size * 0.5 - _nub.size * 0.5


func _push_actions() -> void:
	_set_axis(action_left, action_right, output.x)
	_set_axis(action_up, action_down, output.y)


static func _set_axis(neg: StringName, pos: StringName, value: float) -> void:
	if value < 0.0:
		Input.action_release(pos)
		Input.action_press(neg, -value)
	elif value > 0.0:
		Input.action_release(neg)
		Input.action_press(pos, value)
	else:
		Input.action_release(neg)
		Input.action_release(pos)
