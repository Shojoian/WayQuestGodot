# Scripts/player/FirstPersonController.gd
# Reusable first-person movement + look component.
#
# Add it as a child of the CharacterBody3D (name it "FPController") and point
# `body` / `camera` at the player nodes. The owning script stays in charge of
# *when* the player may move (popups, seated modes, etc.) and simply calls:
#   physics_step(delta)          every physics frame the player is free to walk
#   apply_look(mouse_relative)   from _input for captured mouse motion
#
# All input is read through InputMap actions so keyboard, gamepad and the
# on-screen TouchControls drive the exact same code path:
#   move_forward / move_back / move_left / move_right   (analog strength)
#   look_up / look_down / look_left / look_right        (analog strength)
#   jump, sprint
extends Node
class_name FirstPersonController

signal jumped
signal landed(impact_speed: float)
signal moved(speed_ratio: float)          # 0 = still, 1 = walking, >1 = sprinting
signal looked(relative: Vector2)          # radians applied this step (x = yaw, y = pitch)

@export var body: CharacterBody3D
@export var camera: Camera3D

@export_group("Movement")
@export var walk_speed: float = 4.0
@export var sprint_mult: float = 1.8
@export var acceleration: float = 60.0
@export var deceleration: float = 48.0
@export var jump_enabled: bool = true
@export var jump_velocity: float = 4.5
@export var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)

@export_group("Look")
## Radians per second at full stick / look-pad strength.
@export var look_rate: float = 4.0
@export_range(10.0, 90.0) var pitch_limit_deg: float = 89.0

@export_group("Head Bob")
@export var bob_enabled: bool = true
@export var bob_freq: float = 2.2
## World-space metres.
@export var bob_amp: float = 0.035

## Set by the mobile Sprint toggle. Acts like holding the sprint action.
var sprint_latched: bool = false

var is_sprinting: bool = false
var horizontal_speed: float = 0.0

var _bob_time: float = 0.0
var _shake_time: float = 0.0
var _step_t: float = 0.0
var _foot: int = 0
var _shake_len: float = 0.0
var _shake_power: float = 0.0
var _bob_offset: Vector3 = Vector3.ZERO
var _was_on_floor: bool = true
var _last_fall_speed: float = 0.0


func _ready() -> void:
	set_process(false)          # only runs while a shake is playing
	if body == null and get_parent() is CharacterBody3D:
		body = get_parent()
	if camera == null and body:
		camera = body.get_node_or_null("Camera3D") as Camera3D
		if camera == null:
			camera = body.find_child("Camera3D", true, false) as Camera3D


func physics_step(delta: float) -> void:
	if body == null:
		return

	look_step(delta)

	# get_vector(neg_x, pos_x, neg_y, pos_y): move_forward → y = -1 → local -Z (forward)
	var input_dir := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	is_sprinting = (Input.is_action_pressed("sprint") or sprint_latched) and input_dir != Vector2.ZERO
	var target_speed := walk_speed * (sprint_mult if is_sprinting else 1.0)

	var direction := (body.global_transform.basis * Vector3(input_dir.x, 0.0, input_dir.y))
	direction.y = 0.0
	direction = direction.normalized() * input_dir.length()

	var horizontal := Vector2(body.velocity.x, body.velocity.z)
	var target := Vector2(direction.x, direction.z) * target_speed
	var rate := acceleration if direction != Vector3.ZERO else deceleration
	horizontal = horizontal.move_toward(target, rate * delta)
	body.velocity.x = horizontal.x
	body.velocity.z = horizontal.y

	if body.is_on_floor():
		if jump_enabled and Input.is_action_just_pressed("jump"):
			body.velocity.y = jump_velocity
			jumped.emit()
			GameAudio.play("jump", -14.0)
	else:
		body.velocity.y -= gravity * delta
		_last_fall_speed = -body.velocity.y

	body.move_and_slide()

	var on_floor := body.is_on_floor()
	if on_floor and not _was_on_floor:
		landed.emit(maxf(_last_fall_speed, 0.0))
		if _last_fall_speed > 2.0:
			GameAudio.play("land", clampf(-18.0 + _last_fall_speed, -16.0, -6.0))
	_was_on_floor = on_floor

	horizontal_speed = Vector2(body.velocity.x, body.velocity.z).length()
	var ratio := horizontal_speed / walk_speed if walk_speed > 0.0 else 0.0
	moved.emit(ratio if on_floor else 0.0)
	_footsteps(delta, ratio if on_floor else 0.0)
	_update_head_bob(delta, ratio if on_floor else 0.0)


## Mouse look. `relative` is already multiplied by the caller's sensitivity (radians).
func apply_look(relative: Vector2) -> void:
	if body == null or camera == null:
		return
	body.rotate_y(-relative.x)
	camera.rotate_x(-relative.y)
	var limit := deg_to_rad(pitch_limit_deg)
	camera.rotation.x = clampf(camera.rotation.x, -limit, limit)
	looked.emit(relative)


## A footstep sound every half second at walking pace (faster and louder when sprinting).
func _footsteps(delta: float, ratio: float) -> void:
	if ratio < 0.05:
		_step_t = 0.0
		return
	_step_t -= delta
	if _step_t <= 0.0:
		var r := clampf(ratio, 0.6, 1.8)
		_step_t = 0.5 / r
		_foot = 1 - _foot
		GameAudio.play("step", -17.0 if r < 1.2 else -14.0, randf_range(0.9, 1.1) + 0.06 * _foot)


## Short camera shake (a knock when a part clicks in, a rumble when a mission is finished).
## It moves the camera frustum (h/v offset), so it never fights code that sets the camera position.
func shake(power: float = 0.05, seconds: float = 0.25) -> void:
	if camera == null or not Global.camera_shake:
		return
	_shake_power = maxf(power, _shake_power * (_shake_time / maxf(_shake_len, 0.001)))
	_shake_len = seconds
	_shake_time = seconds
	set_process(true)


func _process(delta: float) -> void:
	if camera == null or not is_instance_valid(camera):
		set_process(false)
		return
	if _shake_time > 0.0:
		_shake_time = maxf(_shake_time - delta, 0.0)
		var k := _shake_time / maxf(_shake_len, 0.001)
		camera.h_offset = randf_range(-1.0, 1.0) * _shake_power * k
		camera.v_offset = randf_range(-1.0, 1.0) * _shake_power * k
	else:
		camera.h_offset = 0.0
		camera.v_offset = 0.0
		_shake_power = 0.0
		set_process(false)


## Forgets the bob offset without moving the camera. Use when another system takes over the
## camera transform (seated / assembly modes) so a stale offset is never subtracted later.
func discard_bob() -> void:
	_bob_offset = Vector3.ZERO
	_bob_time = 0.0


## Removes the bob offset from the camera.
func reset_bob() -> void:
	if camera and _bob_offset != Vector3.ZERO:
		camera.position -= _bob_offset
	_bob_offset = Vector3.ZERO
	_bob_time = 0.0


## Applies stick / touch look-pad rotation. Called by physics_step; call it directly
## while movement is locked but looking around is still allowed (e.g. seated).
func look_step(delta: float) -> void:
	# get_axis (not get_vector) so the touch look-pad's raw strengths aren't dead-zoned.
	var look := Vector2(
		Input.get_axis("look_left", "look_right"),
		Input.get_axis("look_up", "look_down"))
	if look != Vector2.ZERO:
		apply_look(look * look_rate * delta)


func _update_head_bob(delta: float, speed_ratio: float) -> void:
	if camera == null:
		return
	var target := Vector3.ZERO
	if bob_enabled and Global.view_bobbing and speed_ratio > 0.05:
		_bob_time += delta * bob_freq * TAU * clampf(speed_ratio, 0.0, 1.8) * 0.5
		var world := Vector3(cos(_bob_time) * bob_amp * 0.5, absf(sin(_bob_time)) * bob_amp, 0.0)
		# The camera's parent may be non-uniformly scaled (e.g. PlayerBody in pc_assembly),
		# so convert the world-space bob into the parent's local units.
		var parent_scale := Vector3.ONE
		var parent := camera.get_parent() as Node3D
		if parent:
			parent_scale = parent.global_transform.basis.get_scale()
		target = Vector3(world.x / parent_scale.x, world.y / parent_scale.y, 0.0)
	var new_offset := _bob_offset.lerp(target, clampf(delta * 12.0, 0.0, 1.0))
	camera.position += new_offset - _bob_offset
	_bob_offset = new_offset
