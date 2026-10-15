# Scripts/player/ViewmodelArms.gd
# First-person arms/hands that follow the camera. Placeholder capsule arms are
# built in code; assign `model_scene` (a rigged .glb/.tscn) to swap in real ones.
#
# Animation clips the owner may request (names match pc_assembly._set_arms_visible):
#   Rest, Grab.R, Grab.L, Use      (placeholder clips are generated; a custom model
#                                    should ship an AnimationPlayer with the same names)
#
# Anti-clip: every surface is drawn unshaded, with no depth test and a high render
# priority, so the arms never poke into walls (same approach pc_assembly used).
# The node is `top_level` and copies the camera's *orthonormalized* transform each
# frame, so a non-uniformly scaled PlayerBody (as in pc_assembly scenes) can't skew it.
extends Node3D
class_name ViewmodelArms

@export var camera: Camera3D
@export var controller: FirstPersonController
## Optional replacement for the placeholder arms. Root node is placed at the camera.
@export var model_scene: PackedScene

@export_group("Look")
@export var skin_color: Color = Color(0.82, 0.62, 0.46)
@export var sleeve_color: Color = Color(0.16, 0.26, 0.52)
## Multiplies every offset/size; use ~0.8 under a PlayerBody scaled (0.8, y, 0.8).
@export var view_scale: float = 1.0

@export_group("Motion")
@export var bob_amount: float = 0.014
@export var bob_speed: float = 9.0
@export var sway_amount: float = 0.035
@export var sway_max: float = 0.06
@export var settle_speed: float = 10.0

var anim_player: AnimationPlayer
## Hand attachment points for held items (set by the placeholder model; for a custom
## `model_scene`, name nodes "SocketR" / "SocketL" and they are picked up automatically).
var right_socket: Marker3D
var left_socket: Marker3D

var _sway_root: Node3D
var _model: Node3D
var _arm: Node3D
## "right" or "left": the only hand that is drawn (set from Global.dominant_hand).
var dominant_hand: String = "right"
var _bob_time: float = 0.0
var _bob_ratio: float = 0.0
var _look_accum: Vector2 = Vector2.ZERO
var _sway_offset: Vector3 = Vector3.ZERO
var _impulse: Vector3 = Vector3.ZERO
var _resting_clip: StringName = &"Rest"
var _shown: bool = true
var _show_amount: float = 1.0       # 1 = in view, 0 = lowered out of view


func _ready() -> void:
	top_level = true
	process_priority = 100     # run after camera / player movement
	_sway_root = Node3D.new()
	_sway_root.name = "Sway"
	add_child(_sway_root)
	var g := get_node_or_null("/root/Global")
	if g and g.get("dominant_hand") != null:
		dominant_hand = "left" if str(g.get("dominant_hand")) == "left" else "right"
	if model_scene:
		_model = model_scene.instantiate() as Node3D
		_model.name = "Model"
		_sway_root.add_child(_model)
		anim_player = _find_anim_player(_model)
		right_socket = _model.find_child("SocketR", true, false) as Marker3D
		left_socket = _model.find_child("SocketL", true, false) as Marker3D
	else:
		_build_placeholder()
		_build_animations()
	_apply_overlay_materials(_sway_root)
	if camera == null:
		camera = get_viewport().get_camera_3d()
	if controller:
		_connect_controller()
	if anim_player:
		anim_player.animation_finished.connect(_on_anim_finished)
		play_clip(&"Rest")


## Convenience for owners that create the arms in code.
func setup(cam: Camera3D, ctrl: FirstPersonController) -> void:
	camera = cam
	controller = ctrl
	if is_inside_tree():
		_connect_controller()


func _connect_controller() -> void:
	if not controller.moved.is_connected(_on_moved):
		controller.moved.connect(_on_moved)
		controller.jumped.connect(_on_jumped)
		controller.landed.connect(_on_landed)
		controller.looked.connect(_on_looked)


func _process(delta: float) -> void:
	if camera == null or not is_instance_valid(camera):
		return
	# Orthonormalize: ignore any (non-uniform) scale inherited by the camera.
	global_transform = Transform3D(camera.global_transform.basis.orthonormalized(), camera.global_position)

	_bob_time += delta * bob_speed * clampf(_bob_ratio, 0.0, 1.8)
	var bob := Vector3(cos(_bob_time * 0.5) * 0.5, -absf(sin(_bob_time)), 0.0) * bob_amount * minf(_bob_ratio, 1.5)

	var sway_target := Vector3(-_look_accum.x, _look_accum.y, 0.0) * sway_amount
	sway_target = sway_target.limit_length(sway_max)
	_look_accum = Vector2.ZERO
	_sway_offset = _sway_offset.lerp(sway_target, clampf(delta * 14.0, 0.0, 1.0))
	_impulse = _impulse.lerp(Vector3.ZERO, clampf(delta * settle_speed, 0.0, 1.0))

	_show_amount = move_toward(_show_amount, 1.0 if _shown else 0.0, delta * 5.5)
	visible = _show_amount > 0.01
	# Hands slide down out of view when not needed and rise back when they are.
	var lowered := Vector3(0.0, -0.34, 0.1) * (1.0 - _show_amount)
	_sway_root.position = (bob + _sway_offset + _impulse + lowered) * view_scale


func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("use_tool") and anim_player and anim_player.has_animation("Use"):
		anim_player.play("Use")


## Where held items sit in the hand. All values are in the hand socket's local space
## (metres, degrees): the socket is at the centre of the palm, -Z is the direction the
## fingers point. Add an entry here (or pass your own `grip` to attach_item) per item.
const GRIP_PRESETS := {
	"usb": {"pos": Vector3(0.0, 0.004, -0.035), "rot": Vector3(-8, 90, 0), "scale": 0.027, "hand": "right"},
	"lan_cable": {"pos": Vector3(0.0, 0.0, -0.04), "rot": Vector3(-15, 180, 0), "scale": 0.2, "hand": "right"},
	"tool": {"pos": Vector3(0.0, 0.0, -0.03), "rot": Vector3(0, 0, 0), "scale": 0.2, "hand": "right"},
}

## Puts `item` in a hand. `preset` is a key of GRIP_PRESETS; pass `grip` (a Dictionary with the
## same keys) to override. Returns false (item untouched) when there is no socket to use.
func attach_item(item: Node3D, preset: String = "", grip: Dictionary = {}) -> bool:
	var cfg: Dictionary = grip if not grip.is_empty() else GRIP_PRESETS.get(preset, {})
	var socket := right_socket
	if socket == null or not is_instance_valid(socket):
		return false
	if item.get_parent():
		item.get_parent().remove_child(item)
	socket.add_child(item)
	var rot: Vector3 = cfg.get("rot", Vector3.ZERO)
	var basis := Basis.from_euler(Vector3(deg_to_rad(rot.x), deg_to_rad(rot.y), deg_to_rad(rot.z)))
	var s: float = cfg.get("scale", 1.0)
	item.transform = Transform3D(basis.scaled(Vector3.ONE * s), cfg.get("pos", Vector3.ZERO))
	if dominant_hand == "left":
		item.transform = _mirror(item.transform)
	_overlay_item(item)
	return true


## Draws the item on top of the world (so it can't clip into walls) but just under the hands,
## which use render priority 100, so the fingers close over it.
func _overlay_item(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is StandardMaterial3D:
				var mat := (src as StandardMaterial3D).duplicate() as StandardMaterial3D
				mat.no_depth_test = true
				mat.render_priority = 99
				mi.set_surface_override_material(i, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_overlay_item(child)


## Removes `item` from whichever hand holds it (it is not freed).
func detach_item(item: Node3D) -> void:
	if item.get_parent():
		item.get_parent().remove_child(item)


## Shows or hides the hands with a short slide. Hidden hands cost nothing and block nothing.
func set_shown(on: bool, instant: bool = false) -> void:
	_shown = on
	if instant:
		_show_amount = 1.0 if on else 0.0
		visible = on


func is_shown() -> bool:
	return _shown


## Plays a clip if it exists. `Use` is a one-shot that returns to the resting clip.
func play_clip(clip: StringName) -> void:
	if anim_player == null or not anim_player.has_animation(clip):
		return
	if clip != &"Use":
		_resting_clip = clip
	# `assigned_animation` keeps the clip name after a one-shot (Grab.R) finished and the arm is
	# holding its last pose; `current_animation` would be empty then and restart the clip every call.
	if anim_player.assigned_animation != String(clip):
		anim_player.play(clip)


func _on_anim_finished(anim_name: StringName) -> void:
	if anim_name == &"Use":
		play_clip(_resting_clip)


func _on_moved(speed_ratio: float) -> void:
	_bob_ratio = speed_ratio


func _on_jumped() -> void:
	_impulse += Vector3(0.0, 0.035, 0.015)


func _on_landed(impact_speed: float) -> void:
	_impulse += Vector3(0.0, -clampf(impact_speed * 0.01, 0.015, 0.09), 0.02)


func _on_looked(relative: Vector2) -> void:
	_look_accum += relative


# ── Placeholder model (low-poly arms with articulated fingers) ───────────────

## Hands are drawn a bit larger than life so they read clearly in a small viewmodel.
const HAND_SCALE := 1.3
const FINGER_X := [-0.0315, -0.0105, 0.0105, 0.0315]
const FINGER_LEN := [0.052, 0.062, 0.058, 0.046]


func _build_placeholder() -> void:
	_model = Node3D.new()
	_model.name = "Model"
	_sway_root.add_child(_model)
	_build_arm()


## Builds the one visible arm (the player's dominant hand). The other hand is simply not there.
func _build_arm() -> void:
	_arm = _make_arm("Arm", _side())
	right_socket = _arm.get_node("Hand/Socket") as Marker3D
	left_socket = right_socket       # one hand only: both names point at it


func _side() -> float:
	return -1.0 if dominant_hand == "left" else 1.0


## Switches to the left or right hand at runtime. Anything held moves to the new hand (mirrored).
func set_dominant(hand: String) -> void:
	hand = "left" if hand == "left" else "right"
	if hand == dominant_hand:
		return
	if _model == null or anim_player == null or _arm == null:
		dominant_hand = hand
		return
	var held: Array[Node3D] = []
	for c in right_socket.get_children():
		held.append(c as Node3D)
		right_socket.remove_child(c)
	dominant_hand = hand
	var clip: String = anim_player.assigned_animation
	_arm.free()
	_arm = null
	anim_player.stop()
	if anim_player.has_animation_library(&""):
		anim_player.remove_animation_library(&"")
	_build_arm()
	_build_animations_into(anim_player)
	_apply_overlay_materials(_arm)
	for it in held:
		right_socket.add_child(it)
		it.transform = _mirror(it.transform)
	if clip != "" and anim_player.has_animation(clip):
		anim_player.play(clip)
		anim_player.advance(anim_player.current_animation_length)


## Mirrors a transform left <-> right (flip across the YZ plane).
func _mirror(t: Transform3D) -> Transform3D:
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(m * t.basis, m * t.origin)


func _make_arm(arm_name: String, side: float) -> Node3D:
	var vs := view_scale
	var arm := Node3D.new()
	arm.name = arm_name
	_model.add_child(arm)
	arm.position = _rest_pos(side)
	arm.rotation_degrees = _rest_rot(side)

	# Sleeve + forearm, running from the elbow (far behind the camera) to the wrist.
	var sleeve := _box(arm, "Sleeve", Vector3(0.062, 0.058, 0.30) * vs, Vector3(0, 0, 0.17) * vs, sleeve_color)
	sleeve.set_meta("tint", sleeve_color)
	_box(arm, "Cuff", Vector3(0.07, 0.066, 0.03) * vs, Vector3(0, 0, 0.03) * vs, sleeve_color.lightened(0.25))
	_box(arm, "Wrist", Vector3(0.056, 0.046, 0.05) * vs, Vector3(0, 0, 0.0) * vs, skin_color)

	# Hand: palm, four fingers (two segments each) and a thumb on pivots.
	var hs := vs * HAND_SCALE
	var hand := Node3D.new()
	hand.name = "Hand"
	hand.position = Vector3(0, 0, -0.03) * hs
	arm.add_child(hand)
	_box(hand, "Palm", Vector3(0.082, 0.038, 0.074) * hs, Vector3(0, 0, -0.037) * hs, skin_color)
	for i in 4:
		var pivot := Node3D.new()
		pivot.name = "Finger%d" % i
		pivot.position = Vector3(FINGER_X[i], 0.002, -0.074) * hs
		pivot.rotation_degrees.x = REST_CURL
		hand.add_child(pivot)
		_box(pivot, "Bone", Vector3(0.0165, 0.017, FINGER_LEN[i]) * hs, Vector3(0, 0, -FINGER_LEN[i] * 0.5) * hs, skin_color)
		var tip := Node3D.new()
		tip.name = "Tip"
		tip.position = Vector3(0, 0, -FINGER_LEN[i]) * hs
		tip.rotation_degrees.x = REST_CURL
		pivot.add_child(tip)
		_box(tip, "Bone", Vector3(0.0155, 0.0155, FINGER_LEN[i] * 0.62) * hs, Vector3(0, 0, -FINGER_LEN[i] * 0.3) * hs, skin_color)
	var thumb := Node3D.new()
	thumb.name = "Thumb"
	thumb.position = Vector3(-0.045 * side, 0.004, -0.03) * hs
	thumb.rotation_degrees = _thumb_pose(side, false)
	hand.add_child(thumb)
	_box(thumb, "Bone", Vector3(0.024, 0.024, 0.062) * hs, Vector3(0, 0, -0.031) * hs, skin_color)

	# Socket sits in the hollow of the curled fingers, so a held item is inside the fist.
	var socket := Marker3D.new()
	socket.name = "Socket"
	socket.position = Vector3(0, -0.022, -0.052) * hs
	hand.add_child(socket)
	return arm


func _box(parent: Node3D, node_name: String, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.position = pos
	mi.set_meta("tint", color)
	parent.add_child(mi)
	return mi


## Poses are for the right hand; `side` mirrors them for the left. The forearm comes up from the
## bottom corner of the screen with the palm turned inwards, like a person's arm, not a hand
## reaching out flat.
func _rest_pos(side: float) -> Vector3:
	return Vector3(0.20 * side, -0.27, -0.40) * view_scale


func _rest_rot(side: float) -> Vector3:
	return Vector3(28.0, 16.0 * side, -34.0 * side)


func _grip_pos(side: float) -> Vector3:
	return Vector3(0.14 * side, -0.20, -0.41) * view_scale


func _grip_rot(side: float) -> Vector3:
	return Vector3(34.0, 20.0 * side, -30.0 * side)


const REST_CURL := -46.0
const GRIP_BASE := -72.0
const GRIP_TIP := -84.0
const THUMB_REST := Vector3(8.0, 30.0, -10.0)      # y and z flip for the left hand
const THUMB_GRIP := Vector3(-30.0, 22.0, -52.0)
const ARM := "Sway/Model/Arm"


func _thumb_pose(side: float, grip: bool) -> Vector3:
	var v := THUMB_GRIP if grip else THUMB_REST
	return Vector3(v.x, v.y * side, v.z * side)


func _thumb_keys(anim: Animation, side: float, grip: bool, time: float) -> void:
	_key(anim, ARM + "/Hand/Thumb:rotation_degrees", [[0.0, _thumb_pose(side, false)], [time, _thumb_pose(side, grip)]])


## Fingers: base joint base_a -> base_b, tip joint tip_a -> tip_b (reached at `time`).
func _curl_keys(anim: Animation, base_a: float, base_b: float, tip_a: float, tip_b: float, time: float) -> void:
	for i in 4:
		var stagger := 4.0 * (1.5 - float(i)) * 0.5      # the index curls a little less than the pinky
		_key(anim, "%s/Hand/Finger%d:rotation_degrees" % [ARM, i], [[0.0, Vector3(base_a, 0, 0)], [time, Vector3(base_b + stagger, 0, 0)]])
		_key(anim, "%s/Hand/Finger%d/Tip:rotation_degrees" % [ARM, i], [[0.0, Vector3(tip_a, 0, 0)], [time, Vector3(tip_b + stagger, 0, 0)]])


func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.root_node = anim_player.get_path_to(self)
	anim_player.playback_default_blend_time = 0.15
	_build_animations_into(anim_player)


func _build_animations_into(player: AnimationPlayer) -> void:
	var side := _side()
	var lib := AnimationLibrary.new()
	var rp := _rest_pos(side)
	var rr := _rest_rot(side)
	var vs := view_scale

	# Rest: gentle breathing and relaxed, slightly curled fingers.
	var rest := _new_clip(2.4, true)
	_key(rest, ARM + ":position", [[0.0, rp], [1.2, rp + Vector3(0, 0.006, 0) * vs], [2.4, rp]])
	_key(rest, ARM + ":rotation_degrees", [[0.0, rr], [2.4, rr]])
	_curl_keys(rest, REST_CURL, REST_CURL, REST_CURL, REST_CURL, 2.4)
	_thumb_keys(rest, side, false, 2.4)
	lib.add_animation("Rest", rest)

	# Grab: the hand comes towards the middle and the fingers close around the item.
	var grab := _new_clip(0.3, false)
	_key(grab, ARM + ":position", [[0.0, rp], [0.3, _grip_pos(side)]])
	_key(grab, ARM + ":rotation_degrees", [[0.0, rr], [0.3, _grip_rot(side)]])
	_curl_keys(grab, REST_CURL, GRIP_BASE, REST_CURL, GRIP_TIP, 0.3)
	_thumb_keys(grab, side, true, 0.3)
	lib.add_animation("Grab.R", grab)
	lib.add_animation("Grab.L", grab.duplicate())

	# Use: the hand pushes forward and returns (one-shot) with a short finger squeeze.
	var use := _new_clip(0.35, false)
	var thrust := rp + Vector3(-0.07 * side, 0.05, -0.15) * vs
	_key(use, ARM + ":position", [[0.0, rp], [0.12, thrust], [0.35, rp]])
	_key(use, ARM + ":rotation_degrees", [[0.0, rr], [0.12, rr + Vector3(10, -6 * side, 18 * side)], [0.35, rr]])
	for i in 4:
		for sub in ["", "/Tip"]:
			_key(use, "%s/Hand/Finger%d%s:rotation_degrees" % [ARM, i, sub], [[0.0, Vector3(REST_CURL, 0, 0)], [0.12, Vector3(-60, 0, 0)], [0.35, Vector3(REST_CURL, 0, 0)]])
	_thumb_keys(use, side, false, 0.35)
	lib.add_animation("Use", use)

	player.add_animation_library("", lib)


func _new_clip(length: float, looped: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	return a


func _key(anim: Animation, path: String, keys: Array) -> void:
	var t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(t, path)
	anim.track_set_interpolation_type(t, Animation.INTERPOLATION_CUBIC if keys.size() > 2 else Animation.INTERPOLATION_LINEAR)
	for k in keys:
		anim.track_insert_key(t, k[0], k[1])


# ── Materials / helpers ─────────────────────────────────────────────────────

func _apply_overlay_materials(node: Node) -> void:
	if node is MeshInstance3D and node.mesh:
		var mi := node as MeshInstance3D
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			var mat: StandardMaterial3D
			if src is StandardMaterial3D:
				mat = (src as StandardMaterial3D).duplicate()
			else:
				mat = StandardMaterial3D.new()
				mat.albedo_color = mi.get_meta("tint", skin_color)
			mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			mat.no_depth_test = true
			mat.render_priority = _priority_for(mi)
			mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		_apply_overlay_materials(child)


## Draw order inside the hand: palm / wrist / sleeve (98) < held item (99) < fingers and thumb (100),
## so fingers close over a held item while the back of the hand stays behind it.
func _priority_for(mi: MeshInstance3D) -> int:
	var n: Node = mi
	while n != null and n != _sway_root:
		if n.name.begins_with("Finger") or n.name == "Thumb":
			return 100
		n = n.get_parent()
	if mi.name in ["Palm", "Wrist", "Sleeve", "Cuff"]:
		return 98
	return 100


func _find_anim_player(root: Node) -> AnimationPlayer:
	var found := root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null
