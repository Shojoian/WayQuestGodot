# Scripts/npc/LowPolyHumanoid.gd
# Procedural low-poly humanoid built from boxes on a joint hierarchy (Node3D pivots), with
# generated idle / walk / talk clips. No external assets needed, and the joints are real nodes,
# so items can be attached to `socket_r` / `socket_l` (hand sockets).
#
# Conventions: faces -Z, feet on y = 0, about 1.85 m tall before `body_height` scaling.
extends Node3D
class_name LowPolyHumanoid

@export var body_height: float = 1.75
@export var shirt_color: Color = Color(0.25, 0.55, 0.85)
@export var pants_color: Color = Color(0.2, 0.22, 0.3)
@export var skin_color: Color = Color(0.9, 0.72, 0.58)
@export var hair_color: Color = Color(0.2, 0.14, 0.1)
@export var shoes_color: Color = Color(0.12, 0.12, 0.14)
@export var inner_color: Color = Color(0.92, 0.92, 0.94)
enum HairStyle { SHORT, BOB }
@export var hair_style: HairStyle = HairStyle.SHORT
@export var glasses: bool = false
## Long jacket sleeves with a white cuff and a V-neck top showing underneath.
@export var blazer: bool = false
## Long sleeves without the blazer parts (e.g. a blouse).
@export var long_sleeves: bool = false
## Polo shirt collar, placket and chest pocket.
@export var polo_collar: bool = false
## Sailor-style collar and bow.
@export var sailor: bool = false
## Pleated skirt (uses `pants_color`) with bare legs and knee socks.
@export var skirt: bool = false
@export var belt: bool = false
## Collar / trim, cuff, bow and sock colours.
@export var accent_color: Color = Color(0.3, 0.35, 0.5)
@export var cuff_color: Color = Color(0.92, 0.92, 0.94)
@export var bow_color: Color = Color(0.62, 0.42, 0.4)
@export var sock_color: Color = Color(0.15, 0.17, 0.3)
@export var heels: bool = false
## Width multiplier for shoulders and hips (1.0 = default, 0.88 = slimmer).
@export_range(0.7, 1.3) var build: float = 1.0

var anim_player: AnimationPlayer
var socket_r: Marker3D
var socket_l: Marker3D

const REF_HEIGHT := 1.86

# Bone node paths (relative to this node) that the clips drive via `rotation`.
const BONES: Array[String] = [
	"Hips", "Hips/Spine", "Hips/Spine/Neck/Head",
	"Hips/Spine/ShoulderL", "Hips/Spine/ShoulderL/ForearmL", "Hips/Spine/ShoulderL/ForearmL/HandL",
	"Hips/Spine/ShoulderR", "Hips/Spine/ShoulderR/ForearmR", "Hips/Spine/ShoulderR/ForearmR/HandR",
	"Hips/ThighL", "Hips/ThighL/ShinL", "Hips/ThighL/ShinL/FootL",
	"Hips/ThighR", "Hips/ThighR/ShinR", "Hips/ThighR/ShinR/FootR",
]

# Standing pose (radians). Arms hang slightly away from the body.
const REST := {
	"Hips": Vector3.ZERO,
	"Hips/Spine": Vector3.ZERO,
	"Hips/Spine/Neck/Head": Vector3.ZERO,
	"Hips/Spine/ShoulderL": Vector3(0, 0, -0.08),
	"Hips/Spine/ShoulderL/ForearmL": Vector3(-0.1, 0, 0),
	"Hips/Spine/ShoulderL/ForearmL/HandL": Vector3.ZERO,
	"Hips/Spine/ShoulderR": Vector3(0, 0, 0.08),
	"Hips/Spine/ShoulderR/ForearmR": Vector3(-0.1, 0, 0),
	"Hips/Spine/ShoulderR/ForearmR/HandR": Vector3.ZERO,
	"Hips/ThighL": Vector3.ZERO,
	"Hips/ThighL/ShinL": Vector3.ZERO,
	"Hips/ThighL/ShinL/FootL": Vector3.ZERO,
	"Hips/ThighR": Vector3.ZERO,
	"Hips/ThighR/ShinR": Vector3.ZERO,
	"Hips/ThighR/ShinR/FootR": Vector3.ZERO,
}
const HIPS_Y := 0.95


func _ready() -> void:
	_build()
	_build_animations()
	scale = Vector3.ONE * (body_height / REF_HEIGHT)
	anim_player.playback_default_blend_time = 0.2
	anim_player.animation_finished.connect(_on_anim_finished)
	anim_player.play(&"idle")


# ── Optional behaviour for standalone use (no NPC / AnimationTree) ─────────────

## If set, the figure slowly turns (yaw only) to face this node.
var look_target: Node3D
## If set, the "talk" clip plays while this object's `is_typing` property is true
## (e.g. the tutorial teacher dialogue UI), and idle resumes afterwards.
var talk_source: Object
var turn_speed: float = 4.0


func _process(delta: float) -> void:
	if is_instance_valid(look_target):
		var to := look_target.global_position - global_position
		to.y = 0.0
		var parent := get_parent() as Node3D
		if to.length() > 0.05 and parent:
			# Forward is -Z; compensate for the parent's own yaw.
			var world_yaw := atan2(-to.x, -to.z)
			rotation.y = lerp_angle(rotation.y, world_yaw - parent.global_rotation.y, clampf(delta * turn_speed, 0.0, 1.0))
	if is_instance_valid(talk_source) and anim_player:
		var typing: bool = talk_source.get("is_typing") == true
		if typing and anim_player.current_animation != "talk":
			anim_player.play(&"talk")


func _on_anim_finished(anim_name: StringName) -> void:
	if anim_name in [&"talk", &"cheer", &"worry", &"point"]:
		anim_player.play(&"idle")


# ── Character presets ───────────────────────────────────────────────────────

## Applies a named look. Call before the node enters the tree. Presets match the 2D/3D
## characters in the game:
##   "sophie": tutorial instructor (dark shoulder-length bob, glasses, navy blazer, white top,
##             grey trousers, black heels)
##   "john":   quest 1 instructor (short swept black hair, glasses, tan skin, white polo,
##             grey-brown trousers with a belt, dark shoes)
##   "marie":  quest 2 instructor (dark bob, glasses, white sailor blouse with blue-grey collar,
##             bow, pleated blue-grey skirt, navy knee socks, brown loafers)
func apply_preset(preset: StringName) -> void:
	match preset:
		&"sophie":
			body_height = 1.68
			shirt_color = Color(0.13, 0.16, 0.27)       # navy blazer
			inner_color = Color(0.92, 0.92, 0.94)       # white V-neck top
			cuff_color = Color(0.92, 0.92, 0.94)
			pants_color = Color(0.28, 0.25, 0.23)
			skin_color = Color(0.82, 0.62, 0.46)
			hair_color = Color(0.24, 0.15, 0.11)
			shoes_color = Color(0.07, 0.07, 0.09)
			hair_style = HairStyle.BOB
			glasses = true
			blazer = true
			heels = true
			build = 0.88
		&"john":
			body_height = 1.74
			shirt_color = Color(0.93, 0.93, 0.95)       # white polo
			accent_color = Color(0.25, 0.28, 0.4)       # navy collar trim
			pants_color = Color(0.33, 0.29, 0.26)
			skin_color = Color(0.62, 0.42, 0.28)
			hair_color = Color(0.06, 0.06, 0.08)
			shoes_color = Color(0.09, 0.09, 0.12)
			hair_style = HairStyle.SHORT
			glasses = true
			polo_collar = true
			belt = true
			build = 0.96
		&"marie":
			body_height = 1.62
			shirt_color = Color(0.9, 0.91, 0.96)        # white sailor blouse
			accent_color = Color(0.55, 0.62, 0.76)      # blue-grey collar and cuffs
			cuff_color = Color(0.55, 0.62, 0.76)
			bow_color = Color(0.62, 0.42, 0.4)
			pants_color = Color(0.5, 0.58, 0.72)        # skirt colour
			sock_color = Color(0.15, 0.17, 0.3)
			skin_color = Color(0.85, 0.65, 0.5)
			hair_color = Color(0.11, 0.09, 0.09)
			shoes_color = Color(0.3, 0.16, 0.12)
			hair_style = HairStyle.BOB
			glasses = true
			long_sleeves = true
			sailor = true
			skirt = true
			build = 0.9


# ── Mesh construction ───────────────────────────────────────────────────────

func _build() -> void:
	var w := build
	var long_arms := blazer or long_sleeves
	var hips := _joint(self, "Hips", Vector3(0, HIPS_Y, 0))
	_box(hips, Vector3(0.34 * w, 0.2, 0.2), Vector3(0, 0.0, 0), pants_color)
	if belt:
		_box(hips, Vector3(0.355 * w, 0.035, 0.215), Vector3(0, 0.085, 0), Color(0.08, 0.07, 0.07))
	if skirt:
		# Pleated skirt: a flared box that stays with the hips while the legs swing under it.
		_box(hips, Vector3(0.4 * w, 0.26, 0.28), Vector3(0, -0.12, 0), pants_color)
		_box(hips, Vector3(0.42 * w, 0.03, 0.3), Vector3(0, -0.245, 0), pants_color.darkened(0.12))

	var spine := _joint(hips, "Spine", Vector3(0, 0.1, 0))
	_box(spine, Vector3(0.38 * w, 0.5, 0.22), Vector3(0, 0.25, 0), shirt_color)
	if blazer:
		# White top showing in the V of the jacket, plus a lighter lapel edge on each side.
		_box(spine, Vector3(0.13 * w, 0.3, 0.012), Vector3(0, 0.33, -0.112), inner_color)
		for sx in [-1, 1]:
			_box(spine, Vector3(0.035, 0.3, 0.016), Vector3(0.085 * w * sx, 0.33, -0.114), shirt_color.lightened(0.18))
	if polo_collar:
		_box(spine, Vector3(0.2 * w, 0.045, 0.14), Vector3(0, 0.505, -0.02), accent_color)
		_box(spine, Vector3(0.05 * w, 0.14, 0.012), Vector3(0, 0.43, -0.113), shirt_color.darkened(0.08))
		_box(spine, Vector3(0.05, 0.05, 0.014), Vector3(0.09 * w, 0.3, -0.113), shirt_color.darkened(0.06))  # chest pocket
	if sailor:
		# Square sailor collar over the shoulders, front V and a bow.
		_box(spine, Vector3(0.4 * w, 0.025, 0.25), Vector3(0, 0.505, 0.0), accent_color)
		_box(spine, Vector3(0.3 * w, 0.18, 0.02), Vector3(0, 0.42, 0.108), accent_color)
		_box(spine, Vector3(0.09, 0.07, 0.03), Vector3(0, 0.4, -0.12), bow_color)
		_box(spine, Vector3(0.03, 0.09, 0.025), Vector3(0, 0.32, -0.117), bow_color.darkened(0.1))

	var neck := _joint(spine, "Neck", Vector3(0, 0.52, 0))
	_box(neck, Vector3(0.08, 0.08, 0.08), Vector3(0, 0.02, 0), skin_color)
	var head := _joint(neck, "Head", Vector3(0, 0.05, 0))
	_part(head, "Head", skin_color)
	_part(head, "FaceWhite", Color(0.96, 0.96, 0.98))
	_part(head, "FaceDark", Color(0.1, 0.09, 0.11))
	_part(head, "Brows", hair_color.darkened(0.1))
	_build_hair(head)
	if glasses:
		var frame := Color(0.07, 0.07, 0.09)
		for sx in [-1, 1]:
			_box(head, Vector3(0.075, 0.055, 0.014), Vector3(0.052 * sx, 0.16, -0.118), frame)
			_box(head, Vector3(0.05, 0.03, 0.012), Vector3(0.052 * sx, 0.16, -0.121), Color(0.7, 0.85, 0.95, 1))
			_box(head, Vector3(0.012, 0.012, 0.2), Vector3(0.105 * sx, 0.16, -0.02), frame)
		_box(head, Vector3(0.03, 0.012, 0.014), Vector3(0, 0.17, -0.118), frame)

	for side in [-1, 1]:
		var tag := "L" if side < 0 else "R"
		var shoulder := _joint(spine, "Shoulder" + tag, Vector3(0.25 * w * side, 0.46, 0))
		var forearm: Node3D
		if long_arms:
			_box(shoulder, Vector3(0.11, 0.3, 0.11), Vector3(0, -0.14, 0), shirt_color)
			forearm = _joint(shoulder, "Forearm" + tag, Vector3(0, -0.29, 0))
			# Long sleeve down to the wrist, with a cuff and a little skin showing.
			_box(forearm, Vector3(0.1, 0.22, 0.1), Vector3(0, -0.11, 0), shirt_color)
			_box(forearm, Vector3(0.09, 0.015, 0.09), Vector3(0, -0.225, 0), cuff_color)
			_box(forearm, Vector3(0.075, 0.03, 0.075), Vector3(0, -0.255, 0), skin_color)
		else:
			# Short sleeve ending mid upper arm, bare skin below.
			_box(shoulder, Vector3(0.115, 0.16, 0.115), Vector3(0, -0.08, 0), shirt_color)
			_box(shoulder, Vector3(0.1, 0.15, 0.1), Vector3(0, -0.235, 0), skin_color)
			forearm = _joint(shoulder, "Forearm" + tag, Vector3(0, -0.29, 0))
			_box(forearm, Vector3(0.09, 0.26, 0.09), Vector3(0, -0.13, 0), skin_color)
		var hand := _joint(forearm, "Hand" + tag, Vector3(0, -0.27, 0))
		_part(hand, "Hand", skin_color)
		var socket := Marker3D.new()
		socket.name = "Socket" + tag
		socket.position = Vector3(0, -0.08, -0.02)
		hand.add_child(socket)
		if side < 0:
			socket_l = socket
		else:
			socket_r = socket

		var thigh := _joint(hips, "Thigh" + tag, Vector3(0.1 * w * side, -0.05, 0))
		var shin: Node3D
		if skirt:
			# Bare thighs and upper shins, navy knee socks.
			_box(thigh, Vector3(0.14 * w + 0.01, 0.42, 0.14), Vector3(0, -0.21, 0), skin_color)
			shin = _joint(thigh, "Shin" + tag, Vector3(0, -0.42, 0))
			_box(shin, Vector3(0.115, 0.14, 0.115), Vector3(0, -0.07, 0), skin_color)
			_box(shin, Vector3(0.12, 0.26, 0.12), Vector3(0, -0.27, 0), sock_color)
		else:
			_box(thigh, Vector3(0.15 * w + 0.01, 0.42, 0.15), Vector3(0, -0.21, 0), pants_color)
			shin = _joint(thigh, "Shin" + tag, Vector3(0, -0.42, 0))
			_box(shin, Vector3(0.12, 0.4, 0.12), Vector3(0, -0.2, 0), pants_color)
		var foot := _joint(shin, "Foot" + tag, Vector3(0, -0.4, 0))
		_part(foot, "Sole", Color(0.22, 0.22, 0.24))
		_part(foot, "Shoe", shoes_color)
		if heels:
			_box(foot, Vector3(0.05, 0.05, 0.05), Vector3(0, -0.02, 0.06), shoes_color.lightened(0.1))


func _build_hair(head: Node3D) -> void:
	# Top of the head and the fringe / side parting.
	_box(head, Vector3(0.23, 0.07, 0.25), Vector3(0, 0.255, 0.005), hair_color)
	_box(head, Vector3(0.23, 0.06, 0.05), Vector3(0.0, 0.21, -0.12), hair_color)
	_box(head, Vector3(0.05, 0.08, 0.05), Vector3(-0.08, 0.17, -0.125), hair_color)
	if hair_style == HairStyle.BOB:
		# Shoulder-length bob: solid back and sides falling to just below the chin.
		_box(head, Vector3(0.24, 0.34, 0.07), Vector3(0, 0.07, 0.125), hair_color)
		for sx in [-1, 1]:
			_box(head, Vector3(0.04, 0.32, 0.22), Vector3(0.12 * sx, 0.1, 0.01), hair_color)
	else:
		_box(head, Vector3(0.22, 0.2, 0.06), Vector3(0, 0.15, 0.1), hair_color)
		# Swept-back quiff at the front.
		_box(head, Vector3(0.2, 0.05, 0.08), Vector3(0, 0.285, -0.07), hair_color)


func _joint(parent: Node3D, joint_name: String, pos: Vector3) -> Node3D:
	var j := Node3D.new()
	j.name = joint_name
	j.position = pos
	parent.add_child(j)
	return j


## Hand-made parts (assets/characters/char_parts.glb, built in Blender): head, face details, hand, shoe.
const PARTS_GLB := "res://assets/characters/char_parts.glb"
static var _part_meshes: Dictionary = {}
static var _rbox_cache: Dictionary = {}


## Adds the Blender mesh `part_name` to `parent` (origin = the joint), tinted with `color`.
func _part(parent: Node3D, part_name: String, color: Color) -> MeshInstance3D:
	if _part_meshes.is_empty() and ResourceLoader.exists(PARTS_GLB):
		var scene := (load(PARTS_GLB) as PackedScene).instantiate()
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			_part_meshes[mi.name] = (mi as MeshInstance3D).mesh
		scene.free()
	var inst := MeshInstance3D.new()
	inst.name = part_name
	if _part_meshes.has(part_name):
		inst.mesh = _part_meshes[part_name]
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	inst.material_override = mat
	parent.add_child(inst)
	return inst


static func _axv(a: int, va: float, b: int, vb: float, c: int, vc: float) -> Vector3:
	var v := Vector3.ZERO
	v[a] = va
	v[b] = vb
	v[c] = vc
	return v


static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	# Godot's front faces are clockwise, so the geometric normal must point INTO the box (the box is
	# centred on the origin).
	if (b - a).cross(c - a).dot(a + b + c) > 0.0:
		var t := b
		b = c
		c = t
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


## A box with chamfered edges: catches the light along every edge, which reads as soft and toy-like.
static func _rounded_box(size: Vector3) -> ArrayMesh:
	var key := "%.3f,%.3f,%.3f" % [size.x, size.y, size.z]
	if _rbox_cache.has(key):
		return _rbox_cache[key]
	var h := size * 0.5
	var bev := clampf(minf(h.x, minf(h.y, h.z)) * 0.35, 0.0, 0.012)
	var i := h - Vector3.ONE * bev
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)      # flat shading: each chamfer face keeps its own normal
	var sg := [-1.0, 1.0]
	for a in 3:
		var b := (a + 1) % 3
		var c := (a + 2) % 3
		for sa in sg:
			# face
			var q: Array[Vector3] = []
			for sb_sc in [[-1.0, -1.0], [1.0, -1.0], [1.0, 1.0], [-1.0, 1.0]]:
				q.append(_axv(a, sa * h[a], b, sb_sc[0] * i[b], c, sb_sc[1] * i[c]))
			_tri(st, q[0], q[1], q[2])
			_tri(st, q[0], q[2], q[3])
			# edge strip towards axis b
			for sb in sg:
				var p0 := _axv(a, sa * h[a], b, sb * i[b], c, -i[c])
				var p1 := _axv(a, sa * h[a], b, sb * i[b], c, i[c])
				var p2 := _axv(a, sa * i[a], b, sb * h[b], c, i[c])
				var p3 := _axv(a, sa * i[a], b, sb * h[b], c, -i[c])
				_tri(st, p0, p1, p2)
				_tri(st, p0, p2, p3)
	# corners
	for sx in sg:
		for sy in sg:
			for sz in sg:
				_tri(st, Vector3(sx * h.x, sy * i.y, sz * i.z), Vector3(sx * i.x, sy * h.y, sz * i.z), Vector3(sx * i.x, sy * i.y, sz * h.z))
	st.generate_normals()
	var mesh := st.commit()
	_rbox_cache[key] = mesh
	return mesh


func _box(parent: Node3D, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = _rounded_box(size)
	mi.position = pos
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.9
	mi.material_override = mat
	parent.add_child(mi)
	return mi


# ── Animation ───────────────────────────────────────────────────────────────

func _build_animations() -> void:
	anim_player = AnimationPlayer.new()
	anim_player.name = "AnimationPlayer"
	add_child(anim_player)
	anim_player.root_node = anim_player.get_path_to(self)

	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", _make_clip(3.0, true, 12, _pose_idle))
	lib.add_animation(&"walk", _make_clip(1.0, true, 16, _pose_walk))
	lib.add_animation(&"talk", _make_clip(1.8, false, 18, _pose_talk))
	lib.add_animation(&"cheer", _make_clip(1.6, false, 20, _pose_cheer))
	lib.add_animation(&"worry", _make_clip(2.0, false, 20, _pose_worry))
	lib.add_animation(&"point", _make_clip(1.6, false, 16, _pose_point))
	# Seated work clips (a person at a desk): used by AmbientStudent.
	lib.add_animation(&"sit_idle", _make_clip(3.0, true, 12, _pose_sit_idle))
	lib.add_animation(&"sit_type", _make_clip(1.2, true, 12, _pose_sit_type))
	lib.add_animation(&"sit_clean", _make_clip(1.6, true, 16, _pose_sit_clean))
	lib.add_animation(&"sit_inspect", _make_clip(4.0, true, 16, _pose_sit_inspect))
	lib.add_animation(&"sit_talk", _make_clip(1.8, true, 18, _pose_sit_talk))
	anim_player.add_animation_library(&"", lib)


## Samples `pose(t) -> Dictionary{bone_path: Vector3 rotation, "hips_y": float}` into a clip.
## Every bone gets a track in every clip so AnimationTree blends cleanly.
func _make_clip(length: float, looped: bool, samples: int, pose: Callable) -> Animation:
	var anim := Animation.new()
	anim.length = length
	anim.loop_mode = Animation.LOOP_LINEAR if looped else Animation.LOOP_NONE
	var tracks := {}
	for bone in BONES:
		var t := anim.add_track(Animation.TYPE_VALUE)
		anim.track_set_path(t, "%s:rotation" % bone)
		anim.track_set_interpolation_type(t, Animation.INTERPOLATION_LINEAR)
		tracks[bone] = t
	var hips_t := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(hips_t, "Hips:position")
	for i in samples + 1:
		var time := length * float(i) / float(samples)
		var p: Dictionary = pose.call(time)
		for bone in BONES:
			anim.track_insert_key(tracks[bone], time, p.get(bone, REST[bone]))
		anim.track_insert_key(hips_t, time, Vector3(0, p.get("hips_y", HIPS_Y), 0))
	return anim


# ── Seated poses ────────────────────────────────────────────────────────────

## Hip height when sitting (the thighs lie flat, the shins hang down).
const SEAT_HIPS_Y := 0.53


## Legs bent for sitting, plus any arm/spine keys from `extra`.
func _seated(extra: Dictionary) -> Dictionary:
	var p := {
		"hips_y": SEAT_HIPS_Y,
		"Hips/ThighL": Vector3(1.5, 0, 0.04),
		"Hips/ThighL/ShinL": Vector3(-1.5, 0, 0),
		"Hips/ThighL/ShinL/FootL": Vector3(0.0, 0, 0),
		"Hips/ThighR": Vector3(1.5, 0, -0.04),
		"Hips/ThighR/ShinR": Vector3(-1.5, 0, 0),
		"Hips/ThighR/ShinR/FootR": Vector3(0.0, 0, 0),
		"Hips/Spine/ShoulderL": Vector3(0.35, 0, -0.1),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(1.3, 0, 0),
		"Hips/Spine/ShoulderR": Vector3(0.35, 0, 0.1),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(1.3, 0, 0),
	}
	p.merge(extra, true)
	return p


func _pose_sit_idle(t: float) -> Dictionary:
	var w := sin(t / 3.0 * TAU)
	return _seated({
		"Hips/Spine": Vector3(0.03 + 0.012 * w, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(0.02, 0.3 * sin(t / 3.0 * TAU), 0),
	})


## Typing / using the mouse: both hands forward, tiny alternating taps.
func _pose_sit_type(t: float) -> Dictionary:
	var ph := t / 1.2 * TAU
	return _seated({
		"Hips/Spine": Vector3(0.1, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(0.12, 0.05 * sin(ph * 0.5), 0),
		"Hips/Spine/ShoulderL": Vector3(0.95 + 0.04 * sin(ph), 0, -0.12),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(0.75 + 0.1 * sin(ph), 0, 0),
		"Hips/Spine/ShoulderR": Vector3(0.95 + 0.04 * sin(ph + PI), 0, 0.12),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(0.75 + 0.1 * sin(ph + PI), 0, 0),
	})


## Wiping the PC with a cloth: the right arm sweeps left and right while the left steadies the case.
func _pose_sit_clean(t: float) -> Dictionary:
	var ph := t / 1.6 * TAU * 2.0
	return _seated({
		"Hips/Spine": Vector3(0.22, 0.2 * sin(ph * 0.5), 0),
		"Hips/Spine/Neck/Head": Vector3(0.25, 0.1 * sin(ph * 0.5), 0),
		"Hips/Spine/ShoulderR": Vector3(1.35, 0, 0.1 + 0.45 * sin(ph)),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(0.35 + 0.15 * sin(ph + 1.0), 0, 0),
		"Hips/Spine/ShoulderL": Vector3(1.0, 0, -0.15),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(0.6, 0, 0),
	})


## Looking closely at a part held in both hands: leaning in, head tilting, turning it over.
func _pose_sit_inspect(t: float) -> Dictionary:
	var u := t / 4.0 * TAU
	return _seated({
		"Hips/Spine": Vector3(0.28, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(0.42 + 0.05 * sin(u * 2.0), 0.18 * sin(u), 0.1 * sin(u)),
		"Hips/Spine/ShoulderL": Vector3(1.15, 0, -0.35),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(1.05 + 0.08 * sin(u * 2.0), 0, 0),
		"Hips/Spine/ShoulderR": Vector3(1.15, 0, 0.35),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(1.05 - 0.08 * sin(u * 2.0), 0, 0),
		"Hips/Spine/ShoulderL/ForearmL/HandL": Vector3(0, 0.3 * sin(u), 0),
		"Hips/Spine/ShoulderR/ForearmR/HandR": Vector3(0, -0.3 * sin(u), 0),
	})


func _pose_sit_talk(t: float) -> Dictionary:
	var ph := t / 1.8 * TAU
	return _seated({
		"Hips/Spine": Vector3(0.02, 0.1 * sin(ph * 0.5), 0),
		"Hips/Spine/Neck/Head": Vector3(0.04 * sin(ph * 2.0), 0.15 * sin(ph * 0.5), 0),
		"Hips/Spine/ShoulderR": Vector3(0.9 + 0.35 * maxf(0.0, sin(ph)), 0, 0.3),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(1.0 + 0.4 * sin(ph * 2.0), 0, 0),
	})


func _pose_idle(t: float) -> Dictionary:
	var w := sin(t / 3.0 * TAU)
	return {
		"hips_y": HIPS_Y + 0.004 * w,
		"Hips/Spine": Vector3(0.015 * w, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(-0.01 * w, 0.06 * sin(t / 3.0 * TAU * 0.5), 0),
		"Hips/Spine/ShoulderL": Vector3(0, 0, -0.08 - 0.015 * w),
		"Hips/Spine/ShoulderR": Vector3(0, 0, 0.08 + 0.015 * w),
	}


func _pose_walk(t: float) -> Dictionary:
	var ph := t / 1.0 * TAU
	var swing := 0.55
	var l_thigh := swing * sin(ph)
	var r_thigh := -l_thigh
	# Knee bends while the leg swings forward through the middle of the step.
	var l_shin := -0.9 * maxf(0.0, cos(ph))
	var r_shin := -0.9 * maxf(0.0, -cos(ph))
	return {
		"hips_y": HIPS_Y + 0.025 * absf(cos(ph)) - 0.015,
		"Hips": Vector3(0, 0.05 * sin(ph), 0),
		"Hips/Spine": Vector3(0.05, -0.08 * sin(ph), 0),
		"Hips/Spine/Neck/Head": Vector3(-0.05, 0.05 * sin(ph), 0),
		"Hips/ThighL": Vector3(l_thigh, 0, 0),
		"Hips/ThighL/ShinL": Vector3(l_shin, 0, 0),
		"Hips/ThighL/ShinL/FootL": Vector3(-0.2 * sin(ph), 0, 0),
		"Hips/ThighR": Vector3(r_thigh, 0, 0),
		"Hips/ThighR/ShinR": Vector3(r_shin, 0, 0),
		"Hips/ThighR/ShinR/FootR": Vector3(0.2 * sin(ph), 0, 0),
		"Hips/Spine/ShoulderL": Vector3(0.5 * sin(ph), 0, -0.06),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(0.25 + 0.2 * maxf(0.0, -sin(ph)), 0, 0),
		"Hips/Spine/ShoulderR": Vector3(-0.5 * sin(ph), 0, 0.06),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(0.25 + 0.2 * maxf(0.0, sin(ph)), 0, 0),
	}


func _pose_talk(t: float) -> Dictionary:
	var u := t / 1.8
	var env := sin(clampf(u, 0.0, 1.0) * PI)            # 0 -> 1 -> 0 over the clip
	var nod := sin(u * TAU * 2.0)
	return {
		"hips_y": HIPS_Y,
		"Hips/Spine": Vector3(0.02, 0.1 * env, 0),
		"Hips/Spine/Neck/Head": Vector3(0.12 * nod * env, -0.1 * env, 0),
		"Hips/Spine/ShoulderL": Vector3(0, 0, -0.08),
		"Hips/Spine/ShoulderR": Vector3(1.0 * env, 0, 0.25 * env + 0.08),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(1.1 * env + 0.1, 0, 0),
		"Hips/Spine/ShoulderR/ForearmR/HandR": Vector3(0, 0, 0.35 * sin(u * TAU * 3.0) * env),
	}


## Both arms up and a little hop.
func _pose_cheer(t: float) -> Dictionary:
	var u := t / 1.6
	var env := sin(clampf(u, 0.0, 1.0) * PI)
	var hop := absf(sin(u * TAU * 2.0)) * env
	return {
		"hips_y": HIPS_Y + 0.05 * hop,
		"Hips/Spine": Vector3(-0.05 * env, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(-0.15 * env, 0, 0),
		"Hips/Spine/ShoulderL": Vector3(2.7 * env, 0, -0.35 * env - 0.08),
		"Hips/Spine/ShoulderL/ForearmL": Vector3(0.3 * env, 0, 0),
		"Hips/Spine/ShoulderR": Vector3(2.7 * env, 0, 0.35 * env + 0.08),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(0.3 * env, 0, 0),
	}


## Hand to the head, shaking it: "oh no".
func _pose_worry(t: float) -> Dictionary:
	var u := t / 2.0
	var env := sin(clampf(u, 0.0, 1.0) * PI)
	var shake := sin(u * TAU * 3.0) * env
	return {
		"hips_y": HIPS_Y,
		"Hips/Spine": Vector3(0.06 * env, 0, 0),
		"Hips/Spine/Neck/Head": Vector3(0.1 * env, 0.25 * shake, 0),
		"Hips/Spine/ShoulderL": Vector3(0, 0, -0.08),
		"Hips/Spine/ShoulderR": Vector3(1.6 * env, 0, 0.3 * env + 0.08),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(1.9 * env, 0, 0),
	}


## Right arm stretched out towards something, with a small nudge.
func _pose_point(t: float) -> Dictionary:
	var u := t / 1.6
	var env := clampf(sin(clampf(u, 0.0, 1.0) * PI) * 1.8, 0.0, 1.0)
	var nudge := sin(u * TAU * 2.0) * 0.08 * env
	return {
		"hips_y": HIPS_Y,
		"Hips/Spine": Vector3(0.03 * env, -0.12 * env, 0),
		"Hips/Spine/Neck/Head": Vector3(0.0, 0.1 * env, 0),
		"Hips/Spine/ShoulderL": Vector3(0, 0, -0.08),
		"Hips/Spine/ShoulderR": Vector3(1.5 * env + nudge, 0, 0.1 * env + 0.08),
		"Hips/Spine/ShoulderR/ForearmR": Vector3(0.1 * env, 0, 0),
	}
