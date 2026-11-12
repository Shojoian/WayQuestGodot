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
## Blender-made arm (assets/viewmodel/arm_fp.glb): skinned mesh, fingers curled by code from `grip`.
const ARM_GLB := "res://assets/viewmodel/arm_fp.glb"
var _skel: Skeleton3D
var _finger_bones: Array[int] = []
var _finger_tip_bones: Array[int] = []
var _thumb_bones: Array[int] = []       # [Thumb, ThumbTip]
## 0 = relaxed hand, 1 = fist closed around an item. Animated by the clips.
var grip: float = 0.0
var squeeze: float = 0.0
## 0..1: index finger out, other fingers curled (pressing a button).
var point: float = 0.0
## Where the glb arm is, set by the clips (Push, Throw...). _process puts the arm there every frame.
var arm_pos := Vector3.ZERO
var arm_rot := Vector3.ZERO
## How much of the clips' movement is used: a small motion of the hand and wrist, not the whole arm.
const HAND_ONLY_MOVE := 0.22
const HAND_ONLY_TURN := 0.6
## Working motion while a tool is in use: &"brush", &"wipe", &"spray", &"blow" or &"" (none).
var work_kind: StringName = &""
## Where the hand reaches while it works, added to the working motion (COC 4: up to the crosshair).
var work_reach := Vector3.ZERO
## How far the hand lies flat and open while it works (COC 4.9: palm down on the table).
var _work_open := 0.0
## Lifts the hand into view while it holds a tool (COC 4.4). Zero everywhere else.
var hold_raise := Vector3.ZERO
var _raise_now := Vector3.ZERO
var reach_move := Vector3(-0.15, 0.17, -0.22)
const REACH_SECONDS := 0.55
var _reach_time := 0.0
const FLAT_POS := Vector3(0.065, -0.13, -0.5)
const FLAT_ROT := Vector3(112.0, 0.0, 0.0)
var _work_amount: float = 0.0
var _work_phase: float = 0.0
var _work_squeeze: float = 0.0
## One-shot interaction clips. Each also returns to the resting clip when it ends.
const ACTION_CLIPS: Array[StringName] = [&"Use", &"Push", &"Insert", &"Plug", &"Pickup", &"Throw", &"Place", &"Twist", &"Pull", &"Open"]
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
	var work_pos := Vector3.ZERO
	var work_rot := Vector3.ZERO
	_work_amount = move_toward(_work_amount, 1.0 if work_kind != &"" else 0.0, delta * 6.0)
	_work_squeeze = 0.0
	_work_open = 0.0
	if _work_amount > 0.001:
		var w := _work_amount
		match work_kind:
			&"brush":          # short vertical strokes with a flick of the wrist
				_work_phase += delta * 15.0
				work_pos = Vector3(0.0, sin(_work_phase) * 0.04, sin(_work_phase * 0.5) * 0.02) * w
				work_rot = Vector3(sin(_work_phase) * 0.14, 0.0, sin(_work_phase + 0.8) * 0.05) * w
			&"wipe":           # side to side across the surface
				_work_phase += delta * 11.0
				work_pos = Vector3(sin(_work_phase) * 0.07, 0.0, sin(_work_phase * 0.5) * 0.015) * w
				work_rot = Vector3(0.0, sin(_work_phase) * 0.12, sin(_work_phase) * 0.18) * w
			&"wipe_circle":    # round and round, the wrist turning with the hand, like wiping a real surface
				_work_phase += delta * 9.0
				work_pos = Vector3(cos(_work_phase) * 0.06, sin(_work_phase) * 0.045, 0.0) * w
				work_rot = Vector3(sin(_work_phase) * 0.1, cos(_work_phase) * 0.1, sin(_work_phase) * 0.28) * w
			&"wipe_flat":      # palm down on the surface, round and round
				_work_phase += delta * 9.0
				_work_open = w
				work_pos = Vector3(cos(_work_phase) * 0.07, sin(_work_phase) * 0.05, 0.0) * w
				work_rot = Vector3(0.0, cos(_work_phase) * 0.05, sin(_work_phase) * 0.04) * w
			&"spray":          # a trigger pump every half second: finger squeeze and a small recoil
				_work_phase += delta * 12.0
				var pulse := maxf(0.0, sin(_work_phase))
				work_pos = Vector3(0.0, 0.0, pulse * 0.025) * w
				work_rot = Vector3(-pulse * 0.07, 0.0, 0.0) * w
				_work_squeeze = pulse * w
			&"blow":           # a steady squeeze with a light tremor
				_work_phase += delta * 40.0
				work_pos = Vector3(sin(_work_phase) * 0.004, sin(_work_phase * 1.3) * 0.004, 0.012) * w
				work_rot = Vector3(-0.04, 0.0, 0.0) * w
				_work_squeeze = w
	_raise_now = _raise_now.lerp(hold_raise, clampf(delta * 8.0, 0.0, 1.0))
	work_pos += work_reach * _work_amount + _raise_now
	if _reach_time > 0.0:
		_reach_time = maxf(0.0, _reach_time - delta)
		work_pos += reach_move * sin(PI * (1.0 - _reach_time / REACH_SECONDS))
	_sway_root.position = (bob + _sway_offset + _impulse + lowered + work_pos) * view_scale
	_sway_root.rotation = work_rot
	if _arm and _uses_glb():
		# arm_pos / arm_rot are what the clips animate (the rest pose when no clip moves the arm)
		# Only the hand moves: the clips' reach is kept small so the arm and sleeve stay where they rest.
		var rest_p := _rest_pos(1.0)
		var rest_r := _rest_rot(1.0)
		var hand_p := rest_p + (arm_pos - rest_p) * HAND_ONLY_MOVE
		var hand_r := rest_r + (arm_rot - rest_r) * HAND_ONLY_TURN
		_arm.position = hand_p.lerp(FLAT_POS * view_scale, _work_open)
		_arm.rotation_degrees = hand_r.lerp(FLAT_ROT, _work_open)
	_pose_fingers()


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

## How each held thing is gripped. The hand is a fist around the item's long axis, so the long axis
## runs across the knuckles (hand-local X, pointing up on screen). `len` = length in metres,
## `grip` = where the fist sits along it (0 = bottom end, 1 = top end), `flip` swaps which model end
## is "up", `twist` turns the item about its own axis (degrees), `shift` nudges it (hand space).
const ITEM_SPECS := {
	"usb": {"len": 0.10, "grip": 0.30, "flip": false, "twist": 0.0},
	"lan_cable": {"len": 0.16, "grip": 0.30, "flip": false, "twist": 0.0},
	"Brush2": {"len": 0.24, "grip": 0.28, "flip": false, "twist": 0.0},
	"Brush": {"len": 0.24, "grip": 0.28, "flip": false, "twist": 0.0},
	"COC4_Brush": {"len": 0.24, "grip": 0.28, "flip": true, "twist": 0.0},
	"Cleaning_Spray": {"len": 0.21, "grip": 0.40, "flip": false, "twist": 0.0},
	"Air_Sprayer": {"len": 0.18, "grip": 0.40, "flip": false, "twist": 0.0},
	"Microfiber_Cloth": {"len": 0.16, "grip": 0.50, "flip": false, "twist": 0.0},
}
const DEFAULT_SPEC := {"len": 0.15, "grip": 0.40, "flip": false, "twist": 0.0}


## Bounds of every mesh under `node`, in `node`'s own space.
func _items_aabb(node: Node3D, xf: Transform3D = Transform3D.IDENTITY, acc: Array = []) -> AABB:
	for c in node.get_children():
		var n3 := c as Node3D
		if n3 == null:
			continue
		var cx := xf * n3.transform
		if n3 is MeshInstance3D and (n3 as MeshInstance3D).mesh and n3.visible:
			var b: AABB = cx * (n3 as MeshInstance3D).get_aabb()
			if acc.is_empty():
				acc.append(b)
			else:
				acc[0] = (acc[0] as AABB).merge(b)
		_items_aabb(n3, cx, acc)
	return acc[0] if not acc.is_empty() else AABB()


## Puts `container` (a node whose children are the item's meshes) in the fist and sizes, turns and
## places it from its mesh bounds. Returns {top, axis, scale} in container space (top = the "up"
## end, handy for a spray nozzle), or {} when there is no hand to use.
func hold_item(container: Node3D, key: String) -> Dictionary:
	if right_socket == null or not is_instance_valid(right_socket):
		return {}
	var spec: Dictionary = ITEM_SPECS.get(key, DEFAULT_SPEC)
	if container.get_parent() != right_socket:
		if container.get_parent():
			container.get_parent().remove_child(container)
		right_socket.add_child(container)
	container.transform = Transform3D.IDENTITY
	var box := _items_aabb(container)
	if box.size.length() < 0.00001:
		return {}
	var ax := 0
	if box.size.y >= box.size.x and box.size.y >= box.size.z:
		ax = 1
	elif box.size.z >= box.size.x and box.size.z >= box.size.y:
		ax = 2
	var a := Vector3.ZERO
	a[ax] = -1.0 if spec["flip"] else 1.0
	var length: float = box.size[ax]
	var grip_local := box.get_center() + a * ((float(spec["grip"]) - 0.5) * length)
	var up := Vector3(-1, 0, 0)
	var q := Quaternion(a, up) if a.dot(up) > -0.999 else Quaternion(Vector3.BACK, PI)
	q = Quaternion(up, deg_to_rad(float(spec["twist"]))) * q
	var s: float = float(spec["len"]) * view_scale / length
	var b := Basis(q).scaled(Vector3.ONE * s)
	container.transform = Transform3D(b, -(b * grip_local))
	_overlay_item(container)
	fit_grip(container)
	return {"top": box.get_center() + a * (length * 0.5), "axis": a, "scale": s}


## Puts `item` in a hand. `preset` is a key of GRIP_PRESETS; pass `grip` (a Dictionary with the
## same keys) to override. Returns false (item untouched) when there is no socket to use.
func attach_item(item: Node3D, preset: String = "", grip: Dictionary = {}) -> bool:
	if _uses_glb() and grip.is_empty() and ITEM_SPECS.has(preset):
		return not hold_item(item, preset).is_empty()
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
	if dominant_hand == "left" and not _uses_glb():
		item.transform = _mirror(item.transform)
	_overlay_item(item)
	fit_grip(item)
	return true


## How far the hand and held items are pulled towards the camera in depth (BaseMaterial3D z clip
## scale): they stay in front of walls and desks, but are depth-tested against each other, so the
## fingers hide the part of an item they close over and the item hides the fingers behind it.
const Z_CLIP := 0.08


static func viewmodel_material(mat: BaseMaterial3D) -> void:
	mat.no_depth_test = false
	mat.use_z_clip_scale = true
	mat.z_clip_scale = Z_CLIP


## Draws the item like the hand (viewmodel_material): over the world, depth-sorted with the fingers.
func _overlay_item(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		if mi.material_override is BaseMaterial3D:
			var over := (mi.material_override as BaseMaterial3D).duplicate() as BaseMaterial3D
			viewmodel_material(over)
			over.render_priority = 99
			mi.material_override = over
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i)
			if src is BaseMaterial3D:
				var mat := (src as BaseMaterial3D).duplicate() as BaseMaterial3D
				viewmodel_material(mat)
				mat.render_priority = 99
				mi.set_surface_override_material(i, mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_overlay_item(child)


## Removes `item` from whichever hand holds it (it is not freed).
func detach_item(item: Node3D) -> void:
	if item.get_parent():
		item.get_parent().remove_child(item)
	if right_socket and right_socket.get_child_count() == 0:
		_grip_limit = 1.0


## How far the fingers may close (0..1 of the full fist); set by fit_grip from the held item.
var _grip_limit := 1.0
const PALM_Y := 0.012          # the palm surface above the socket, socket space (m, x view_scale)
const FIST_RADIUS := 0.016     # what a fully closed fist wraps (m, x view_scale)


## Fits the hand to `item` (already in the socket): moves it off the palm if it would sink in, and
## stops the fingers on its surface instead of closing through it.
func fit_grip(item: Node3D) -> void:
	if right_socket == null or item.get_parent() != right_socket:
		return
	var box: AABB = item.transform * _items_aabb(item)
	if box.size.length() < 0.00001:
		return
	var vs := view_scale
	var sink := box.end.y - PALM_Y * vs
	if sink > 0.0:
		item.position.y -= sink
	var r := maxf(box.size.y, box.size.z) * 0.5
	_grip_limit = clampf(1.0 - (r - FIST_RADIUS * vs) / (0.05 * vs), 0.3, 1.0)


## Shows or hides the hands with a short slide. Hidden hands cost nothing and block nothing.
func set_shown(on: bool, instant: bool = false) -> void:
	_shown = on
	if instant:
		_show_amount = 1.0 if on else 0.0
		visible = on


## Plays an interaction clip: &"Push" (point and press a button), &"Insert" (USB), &"Plug" (cable),
## &"Pickup" (reach and grab), &"Use". Falls back to Use when the clip does not exist.
## Starts or stops the working motion of the tool in the fist (&"" stops it).
## The arm stretches out to what the crosshair is on, and comes back.
func reach() -> void:
	_reach_time = REACH_SECONDS


func set_work(kind: StringName) -> void:
	work_kind = kind


func play_action(kind: StringName) -> void:
	if anim_player == null:
		return
	var clip := kind if anim_player.has_animation(kind) else &"Use"
	if anim_player.current_animation == String(clip) and anim_player.is_playing():
		return       # already doing it (the generic key-press guess and the real event can both ask)
	if anim_player.has_animation(clip):
		anim_player.play(clip)
		_action_ms = Time.get_ticks_msec()


var _action_ms := -100000
## True for a moment after a motion started: the generic guess for a key press leaves it alone.
func just_started_action() -> bool:
	return Time.get_ticks_msec() - _action_ms < 150


func is_action_playing() -> bool:
	return anim_player != null and anim_player.is_playing() and anim_player.current_animation in ACTION_CLIPS


func is_shown() -> bool:
	return _shown


## Plays a clip if it exists. `Use` is a one-shot that returns to the resting clip.
func play_clip(clip: StringName) -> void:
	if anim_player == null or not anim_player.has_animation(clip):
		return
	if not (clip in ACTION_CLIPS):
		_resting_clip = clip
	# `assigned_animation` keeps the clip name after a one-shot (Grab.R) finished and the arm is
	# holding its last pose; `current_animation` would be empty then and restart the clip every call.
	if anim_player.assigned_animation != String(clip):
		anim_player.play(clip)


func _on_anim_finished(anim_name: StringName) -> void:
	if anim_name in ACTION_CLIPS:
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
		if not _uses_glb():
			it.transform = _mirror(it.transform)
	if clip != "" and anim_player.has_animation(clip):
		anim_player.play(clip)
		anim_player.advance(anim_player.current_animation_length)


## Mirrors a transform left <-> right (flip across the YZ plane).
func _mirror(t: Transform3D) -> Transform3D:
	var m := Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1))
	return Transform3D(m * t.basis, m * t.origin)


func _uses_glb() -> bool:
	return _skel != null


func _make_arm_glb(arm_name: String, side: float) -> Node3D:
	var scene := (load(ARM_GLB) as PackedScene).instantiate() as Node3D
	var arm := Node3D.new()
	arm.name = arm_name
	_model.add_child(arm)
	arm.position = _rest_pos(side)
	arm.rotation_degrees = _rest_rot(side)
	arm_pos = _rest_pos(1.0)
	arm_rot = _rest_rot(1.0)
	# Mirroring the whole arm (negative X scale) gives the left hand; held items follow it.
	arm.scale = Vector3(side, 1.0, 1.0)
	scene.scale = Vector3.ONE * view_scale
	arm.add_child(scene)
	_skel = scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	_finger_bones.clear()
	_finger_tip_bones.clear()
	for i in 4:
		_finger_bones.append(_skel.find_bone("Finger%d" % i))
		_finger_tip_bones.append(_skel.find_bone("Finger%dTip" % i))
	_thumb_bones = [_skel.find_bone("Thumb"), _skel.find_bone("ThumbTip")]
	# Socket in the hollow of the curled fingers (arm-local metres, scaled with the arm).
	var hand := Node3D.new()
	hand.name = "Hand"
	arm.add_child(hand)
	var socket := Marker3D.new()
	socket.name = "Socket"
	socket.position = Vector3(0, -0.034, -0.105) * view_scale
	hand.add_child(socket)
	return arm


## Curls the fingers of the glb arm from `grip` (and the short `squeeze` of the Use clip).
func _pose_fingers() -> void:
	if _skel == null:
		return
	var t := minf(clampf(grip, 0.0, 1.0), _grip_limit) * (1.0 - _work_open * 0.8)
	var tt_amt := maxf(t, clampf(point, 0.0, 1.0) * 0.8)       # the thumb tucks in while pointing
	for i in 4:
		var stagger := 4.0 * (1.5 - float(i)) * 0.5
		var base := lerpf(REST_CURL, GRIP_BASE, t) + stagger * t + (squeeze + _work_squeeze) * -22.0
		var tip := lerpf(REST_CURL, GRIP_TIP, t) + stagger * t + (squeeze + _work_squeeze) * -22.0
		if i == 0:
			base = lerpf(base, -4.0, clampf(point, 0.0, 1.0))
			tip = lerpf(tip, -2.0, clampf(point, 0.0, 1.0))
		else:
			base = lerpf(base, GRIP_BASE, clampf(point, 0.0, 1.0))
			tip = lerpf(tip, GRIP_TIP, clampf(point, 0.0, 1.0))
		_skel.set_bone_pose_rotation(_finger_bones[i], Quaternion(Vector3.RIGHT, deg_to_rad(base)))
		_skel.set_bone_pose_rotation(_finger_tip_bones[i], Quaternion(Vector3.RIGHT, deg_to_rad(tip)))
	# Thumb: swings in from its base to lie along the item; it stays straight (no bend at its tip joint).
	var th := _skel.get_bone_rest(_thumb_bones[0]).basis.get_rotation_quaternion()
	_skel.set_bone_pose_rotation(_thumb_bones[0], th * Quaternion(Vector3.RIGHT, deg_to_rad(lerpf(-4.0, -18.0, tt_amt))) * Quaternion(Vector3.BACK, deg_to_rad(lerpf(0.0, 16.0, tt_amt))))
	_skel.set_bone_pose_rotation(_thumb_bones[1], _skel.get_bone_rest(_thumb_bones[1]).basis.get_rotation_quaternion())


func _make_arm(arm_name: String, side: float) -> Node3D:
	if ResourceLoader.exists(ARM_GLB):
		return _make_arm_glb(arm_name, side)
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
	return Vector3(0.17 * side, -0.25, -0.42) * view_scale


func _grip_rot(side: float) -> Vector3:
	return Vector3(28.0, 10.0 * side, -82.0 * side)


const REST_CURL := -46.0
const GRIP_BASE := -92.0          # a closed fist: fingers wrap a 2 cm handle at the socket
const GRIP_TIP := -98.0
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


## Interaction clips (glb arm): button push, USB insert, cable plug, pick-up.
func _add_action_clips(lib: AnimationLibrary, side: float) -> void:
	var vs := view_scale
	var rp := _rest_pos(side)
	var rr := _rest_rot(side)
	# The hand holds things where it rests (that look stays as it is): every motion starts and ends there.
	var gp := rp
	var gr := rr

	# Push: lift the hand, point with the index finger, jab forward twice, lower again.
	var push := _new_clip(1.0, false)
	var up := rp + Vector3(-0.08 * side, 0.12, -0.08) * vs
	var up_r := rr + Vector3(-14, -8 * side, 22 * side)
	var jab := up + Vector3(0, 0, -0.13) * vs
	var jab_r := up_r + Vector3(4, 0, 0)
	_key(push, ARM + ":position", [[0.0, rp], [0.22, up], [0.34, jab], [0.42, up + Vector3(0, 0, -0.04) * vs], [0.52, jab], [0.7, up], [1.0, rp]])
	_key(push, ARM + ":rotation_degrees", [[0.0, rr], [0.22, up_r], [0.34, jab_r], [0.52, jab_r], [0.7, up_r], [1.0, rr]])
	_key(push, ":point", [[0.0, 0.0], [0.2, 1.0], [0.7, 1.0], [1.0, 0.0]])
	_key(push, ":grip", [[0.0, 0.0], [1.0, 0.0]])
	_key(push, ":squeeze", [[0.0, 0.0], [1.0, 0.0]])
	lib.add_animation("Push", push)

	# Insert (USB): the item in the fist comes up to the port, turns slightly and slides in.
	var ins := _new_clip(1.3, false)
	var i1 := gp + Vector3(-0.10 * side, 0.12, -0.14) * vs
	var i1r := gr + Vector3(12, -6 * side, 18 * side)
	var i2 := i1 + Vector3(0, 0, -0.10) * vs
	var i3 := i2 + Vector3(0, -0.005, -0.05) * vs
	_key(ins, ARM + ":position", [[0.0, gp], [0.3, i1], [0.55, i2], [0.68, i3], [0.95, i3], [1.3, gp]])
	_key(ins, ARM + ":rotation_degrees", [[0.0, gr], [0.3, i1r], [0.55, i1r + Vector3(0, 0, 10 * side)], [0.68, i1r + Vector3(0, 0, 10 * side)], [1.3, gr]])
	_key(ins, ":grip", [[0.0, 1.0], [1.3, 1.0]])
	_key(ins, ":point", [[0.0, 0.0], [1.3, 0.0]])
	_key(ins, ":squeeze", [[0.0, 0.0], [1.3, 0.0]])
	lib.add_animation("Insert", ins)

	# Plug (cable): reach out, push the plug in, a small wiggle to seat it, pull the hand back.
	var plug := _new_clip(1.4, false)
	var p1 := gp + Vector3(-0.12 * side, 0.04, -0.18) * vs
	var p1r := gr + Vector3(6, -10 * side, 8 * side)
	var p2 := p1 + Vector3(0, 0, -0.12) * vs
	_key(plug, ARM + ":position", [[0.0, gp], [0.3, p1], [0.55, p2], [0.66, p2 + Vector3(0, 0, 0.02) * vs], [1.0, p2], [1.4, gp]])
	_key(plug, ARM + ":rotation_degrees", [[0.0, gr], [0.3, p1r], [0.55, p1r], [0.7, p1r + Vector3(0, 8 * side, 0)], [0.8, p1r + Vector3(0, -8 * side, 0)], [0.9, p1r + Vector3(0, 4 * side, 0)], [1.0, p1r], [1.4, gr]])
	_key(plug, ":grip", [[0.0, 1.0], [1.4, 1.0]])
	_key(plug, ":point", [[0.0, 0.0], [1.4, 0.0]])
	_key(plug, ":squeeze", [[0.0, 0.0], [1.4, 0.0]])
	lib.add_animation("Plug", plug)

	# Pickup: reach down and forward, close the fist, lift it to the carrying pose.
	var pick := _new_clip(0.8, false)
	var reach := rp + Vector3(-0.04 * side, -0.02, -0.16) * vs
	_key(pick, ARM + ":position", [[0.0, rp], [0.2, reach], [0.34, reach], [0.7, gp]])
	_key(pick, ARM + ":rotation_degrees", [[0.0, rr], [0.2, rr + Vector3(-10, 0, 0)], [0.34, rr + Vector3(-10, 0, 0)], [0.7, gr]])
	_key(pick, ":grip", [[0.0, 0.0], [0.2, 0.0], [0.36, 1.0], [0.8, 1.0]])
	_key(pick, ":point", [[0.0, 0.0], [0.8, 0.0]])
	_key(pick, ":squeeze", [[0.0, 0.0], [0.8, 0.0]])
	lib.add_animation("Pickup", pick)

	# Throw (into a bin): the fist comes up over the bin, a flick down and forward, the fingers open
	# to let go, and the hand goes back to rest.
	var throw := _new_clip(0.9, false)
	var t1 := gp + Vector3(-0.06 * side, 0.10, -0.06) * vs
	var t1r := gr + Vector3(-18, -4 * side, 10 * side)
	var t2 := gp + Vector3(-0.08 * side, -0.02, -0.20) * vs
	var t2r := gr + Vector3(22, -6 * side, 14 * side)
	_key(throw, ARM + ":position", [[0.0, gp], [0.22, t1], [0.4, t2], [0.52, t2], [0.9, rp]])
	_key(throw, ARM + ":rotation_degrees", [[0.0, gr], [0.22, t1r], [0.4, t2r], [0.52, t2r], [0.9, rr]])
	_key(throw, ":grip", [[0.0, 1.0], [0.36, 1.0], [0.46, 0.0], [0.9, 0.0]])
	_key(throw, ":point", [[0.0, 0.0], [0.9, 0.0]])
	_key(throw, ":squeeze", [[0.0, 0.0], [0.9, 0.0]])
	lib.add_animation("Throw", throw)

	# Place (set a thing down or into its place): the fist goes forward and down, opens, and comes back.
	var place := _new_clip(1.0, false)
	var pl1 := gp + Vector3(-0.08 * side, -0.05, -0.18) * vs
	var pl1r := gr + Vector3(14, -6 * side, 10 * side)
	_key(place, ARM + ":position", [[0.0, gp], [0.35, pl1], [0.6, pl1 + Vector3(0, -0.01, 0) * vs], [1.0, rp]])
	_key(place, ARM + ":rotation_degrees", [[0.0, gr], [0.35, pl1r], [0.6, pl1r], [1.0, rr]])
	_key(place, ":grip", [[0.0, 1.0], [0.4, 1.0], [0.58, 0.0], [1.0, 0.0]])
	_key(place, ":point", [[0.0, 0.0], [1.0, 0.0]])
	_key(place, ":squeeze", [[0.0, 0.0], [1.0, 0.0]])
	lib.add_animation("Place", place)

	# Twist (a screw or a knob): reach out, close on it and turn the wrist back and forth.
	var twist := _new_clip(1.3, false)
	var tw1 := rp + Vector3(-0.08 * side, 0.08, -0.15) * vs
	var tw1r := rr + Vector3(-8, -6 * side, 20 * side)
	var turn := Vector3(0, 0, 32 * side)
	_key(twist, ARM + ":position", [[0.0, rp], [0.25, tw1], [1.05, tw1], [1.3, rp]])
	_key(twist, ARM + ":rotation_degrees", [[0.0, rr], [0.25, tw1r], [0.45, tw1r + turn], [0.6, tw1r], [0.8, tw1r + turn], [0.95, tw1r], [1.3, rr]])
	_key(twist, ":grip", [[0.0, 0.0], [0.25, 0.7], [1.05, 0.7], [1.3, 0.0]])
	_key(twist, ":point", [[0.0, 0.0], [1.3, 0.0]])
	_key(twist, ":squeeze", [[0.0, 0.0], [1.3, 0.0]])
	lib.add_animation("Twist", twist)

	# Pull (unplug a cable, take a part out): reach, close the fist, a firm tug back, let go.
	var pull := _new_clip(1.0, false)
	var pu1 := rp + Vector3(-0.08 * side, 0.04, -0.18) * vs
	var pu1r := rr + Vector3(-6, -8 * side, 14 * side)
	var pu2 := pu1 + Vector3(0, 0.01, 0.10) * vs
	_key(pull, ARM + ":position", [[0.0, rp], [0.28, pu1], [0.4, pu1], [0.55, pu2], [0.7, pu2], [1.0, rp]])
	_key(pull, ARM + ":rotation_degrees", [[0.0, rr], [0.28, pu1r], [0.55, pu1r + Vector3(-6, 0, 0)], [1.0, rr]])
	_key(pull, ":grip", [[0.0, 0.0], [0.28, 0.0], [0.4, 1.0], [0.7, 1.0], [0.85, 0.0], [1.0, 0.0]])
	_key(pull, ":point", [[0.0, 0.0], [1.0, 0.0]])
	_key(pull, ":squeeze", [[0.0, 0.0], [1.0, 0.0]])
	lib.add_animation("Pull", pull)

	# Open (a door, a drawer, a case panel): reach to its edge, grab and swing it aside.
	var open := _new_clip(1.1, false)
	var o1 := rp + Vector3(-0.12 * side, 0.06, -0.17) * vs
	var o1r := rr + Vector3(-6, -10 * side, 16 * side)
	var o2 := o1 + Vector3(0.12 * side, 0.0, 0.06) * vs
	var o2r := o1r + Vector3(0, 18 * side, 0)
	_key(open, ARM + ":position", [[0.0, rp], [0.3, o1], [0.42, o1], [0.75, o2], [1.1, rp]])
	_key(open, ARM + ":rotation_degrees", [[0.0, rr], [0.3, o1r], [0.42, o1r], [0.75, o2r], [1.1, rr]])
	_key(open, ":grip", [[0.0, 0.0], [0.3, 0.0], [0.42, 0.8], [0.75, 0.8], [0.9, 0.0], [1.1, 0.0]])
	_key(open, ":point", [[0.0, 0.0], [1.1, 0.0]])
	_key(open, ":squeeze", [[0.0, 0.0], [1.1, 0.0]])
	lib.add_animation("Open", open)


func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.root_node = anim_player.get_path_to(self)
	anim_player.playback_default_blend_time = 0.15
	_build_animations_into(anim_player)


func _build_animations_into(player: AnimationPlayer) -> void:
	var side := 1.0 if _uses_glb() else _side()      # the glb arm is placed for the right side (_process)
	var lib := AnimationLibrary.new()
	var rp := _rest_pos(side)
	var rr := _rest_rot(side)
	var vs := view_scale

	# Rest: gentle breathing and relaxed, slightly curled fingers.
	var rest := _new_clip(2.4, true)
	_key(rest, ARM + ":position", [[0.0, rp], [1.2, rp + Vector3(0, 0.006, 0) * vs], [2.4, rp]])
	_key(rest, ARM + ":rotation_degrees", [[0.0, rr], [2.4, rr]])
	if _uses_glb():
		_key(rest, ":grip", [[0.0, 0.0], [2.4, 0.0]])
		_key(rest, ":squeeze", [[0.0, 0.0], [2.4, 0.0]])
	else:
		_curl_keys(rest, REST_CURL, REST_CURL, REST_CURL, REST_CURL, 2.4)
		_thumb_keys(rest, side, false, 2.4)
	lib.add_animation("Rest", rest)

	# Grab: the hand comes towards the middle and the fingers close around the item.
	var grab := _new_clip(0.3, false)
	var grab_to := rp if _uses_glb() else _grip_pos(side)       # glb: held where it rests
	var grab_rot := rr if _uses_glb() else _grip_rot(side)
	_key(grab, ARM + ":position", [[0.0, rp], [0.3, grab_to]])
	_key(grab, ARM + ":rotation_degrees", [[0.0, rr], [0.3, grab_rot]])
	if _uses_glb():
		_key(grab, ":grip", [[0.0, 0.0], [0.3, 1.0]])
		_key(grab, ":squeeze", [[0.0, 0.0], [0.3, 0.0]])
	else:
		_curl_keys(grab, REST_CURL, GRIP_BASE, REST_CURL, GRIP_TIP, 0.3)
		_thumb_keys(grab, side, true, 0.3)
	lib.add_animation("Grab.R", grab)
	lib.add_animation("Grab.L", grab.duplicate())

	# Use: the hand pushes forward and returns (one-shot) with a short finger squeeze.
	var use := _new_clip(0.35, false)
	var thrust := rp + Vector3(-0.07 * side, 0.05, -0.15) * vs
	_key(use, ARM + ":position", [[0.0, rp], [0.12, thrust], [0.35, rp]])
	_key(use, ARM + ":rotation_degrees", [[0.0, rr], [0.12, rr + Vector3(10, -6 * side, 18 * side)], [0.35, rr]])
	if _uses_glb():
		_key(use, ":grip", [[0.0, 0.0], [0.35, 0.0]])
		_key(use, ":squeeze", [[0.0, 0.0], [0.12, 1.0], [0.35, 0.0]])
	else:
		for i in 4:
			for sub in ["", "/Tip"]:
				_key(use, "%s/Hand/Finger%d%s:rotation_degrees" % [ARM, i, sub], [[0.0, Vector3(REST_CURL, 0, 0)], [0.12, Vector3(-60, 0, 0)], [0.35, Vector3(REST_CURL, 0, 0)]])
		_thumb_keys(use, side, false, 0.35)
	lib.add_animation("Use", use)

	if _uses_glb():
		_add_action_clips(lib, side)
	else:
		for k in [&"Push", &"Insert", &"Plug", &"Pickup", &"Throw", &"Place", &"Twist", &"Pull", &"Open"]:
			lib.add_animation(k, use.duplicate())

	player.add_animation_library("", lib)


func _new_clip(length: float, looped: bool) -> Animation:
	var a := Animation.new()
	a.length = length
	a.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	return a


func _key(anim: Animation, path: String, keys: Array) -> void:
	var t := anim.add_track(Animation.TYPE_VALUE)
	if _uses_glb():
		# The glb arm is placed by _process from arm_pos / arm_rot (it also lays the hand flat for
		# COC 4.9), so the clips move those instead of the node itself.
		if path == ARM + ":position":
			path = ":arm_pos"
		elif path == ARM + ":rotation_degrees":
			path = ":arm_rot"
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
			if mi.name in ["ArmMesh", "FingerMesh"]:
				mat.vertex_color_use_as_albedo = true
				mat.albedo_color = Color.WHITE
			viewmodel_material(mat)
			mat.render_priority = _priority_for(mi)
			mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		_apply_overlay_materials(child)


## Draw order inside the hand: palm / wrist / sleeve (98) < held item (99) < fingers and thumb (100),
## so fingers close over a held item while the back of the hand stays behind it.
func _priority_for(mi: MeshInstance3D) -> int:
	if mi.name == "ArmMesh":
		return 98          # held items (99) are drawn over the palm and forearm...
	if mi.name == "FingerMesh":
		return 100         # ...and the fingers and thumb close over the item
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
