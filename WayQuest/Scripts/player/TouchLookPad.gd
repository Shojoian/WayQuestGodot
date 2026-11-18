# Scripts/player/TouchLookPad.gd
# Invisible drag area for camera look on touch screens. Claims one touch index
# and converts drag speed into look_* action strengths each frame, so the
# FirstPersonController handles it exactly like a gamepad right stick.
extends Control
class_name TouchLookPad

@export var action_left: StringName = &"look_left"
@export var action_right: StringName = &"look_right"
@export var action_up: StringName = &"look_up"
@export var action_down: StringName = &"look_down"

## Drag speed (px/s) that maps to full strength (= FirstPersonController.look_rate rad/s).
## Lower = more sensitive.
@export var full_speed_px: float = 1400.0
@export var invert_y: bool = false
## 0 = raw, closer to 1 = smoother but laggier.
@export_range(0.0, 0.95) var smoothing: float = 0.35

## Optional Callable(screen_pos: Vector2) -> bool; touches it returns true for are ignored
## (TouchControls uses it so presses on action buttons don't also turn the camera).
var blocker: Callable

var _touch_index: int = -1
var _accum: Vector2 = Vector2.ZERO
var _strength: Vector2 = Vector2.ZERO


## Settings > Sensitivity turns the touch look too: the default 0.003 keeps full_speed_px, a higher
## value needs a shorter, slower swipe for the same turn.
const DEFAULT_SENS := 0.003


func _full_speed() -> float:
	return full_speed_px * DEFAULT_SENS / clampf(float(Global.mouse_sensitivity), 0.0005, 0.05)


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed and _touch_index == -1 and get_global_rect().has_point(touch.position) \
				and not (blocker.is_valid() and blocker.call(touch.position)):
			_touch_index = touch.index
			_accum = Vector2.ZERO
			# Not marked handled: a tap on the look area may still be useful to other UI.
		elif not touch.pressed and touch.index == _touch_index:
			release()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_accum += drag.relative
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	if _touch_index == -1 or delta <= 0.0:
		return
	var target := (_accum / delta) / _full_speed()
	if invert_y:
		target.y = -target.y
	_accum = Vector2.ZERO
	_strength = _strength.lerp(target, 1.0 - smoothing)
	_push(_strength)


func release() -> void:
	_touch_index = -1
	_accum = Vector2.ZERO
	_strength = Vector2.ZERO
	_push(Vector2.ZERO)


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree() and _touch_index != -1:
		release()
	elif what == NOTIFICATION_EXIT_TREE:
		_push(Vector2.ZERO)


func _push(v: Vector2) -> void:
	TouchJoystick._set_axis(action_left, action_right, clampf(v.x, -1.0, 1.0))
	TouchJoystick._set_axis(action_up, action_down, clampf(v.y, -1.0, 1.0))
