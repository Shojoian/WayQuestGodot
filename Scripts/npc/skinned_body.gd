# Scripts/npc/skinned_body.gd
# A skinned character model (assets/characters/<name>/<name>.glb: Sophie, John, Marie, students; all on
# the same Mixamo skeleton, 1.68 m tall, facing +Z) worn by a LowPolyHumanoid.
# The humanoid's procedural clips (idle, walk, talk, sit, cheer, ...) keep animating its joint
# nodes, now invisible; every frame the model's Mixamo bones copy them. Limbs copy the joints'
# directions (the model's rest pose is an A-pose, the joints' rest hangs straight down); hips,
# spine and head copy the joints' rotations. Face (models with blend shapes, e.g. Sophie): a soft
# smile, blinks, and the mouth moves while talking.
extends Node3D

const MODEL_HEIGHT := 1.68

var rig: Node3D                  # the LowPolyHumanoid (character space)
var skel: Skeleton3D
var _turns: Array = []           # [bone, joint]: joint rotation (character space) applied to the bone
var _limbs: Array = []           # [bone, from joint, to joint, child bone]: bone points along from->to
var _hips := -1
var _hips_y := 0.0                # the rig's standing hip height
var _face: MeshInstance3D
var _shape := {}                 # blend shape name prefix -> index
var _t := 0.0
var _next_blink := 2.5


func setup(humanoid: Node3D, ref_height: float, hips_y: float, glb: String) -> void:
	rig = humanoid
	_hips_y = hips_y
	var model: Node3D = (load(glb) as PackedScene).instantiate()
	add_child(model)
	# The rig is built REF_HEIGHT tall and scaled down; the model is in metres. It faces +Z, the rig -Z.
	scale = Vector3.ONE * (ref_height / MODEL_HEIGHT)
	rotation.y = PI
	skel = model.find_children("*", "Skeleton3D", true, false).front()
	for a in model.find_children("*", "AnimationPlayer", true, false):
		(a as AnimationPlayer).stop()
	_hips = skel.find_bone("Hips")
	_turns = [[_hips, "Hips"], [skel.find_bone("Spine"), "Hips/Spine"], [skel.find_bone("Head"), "Hips/Spine/Neck/Head"]]
	for side in ["Left", "Right"]:
		# the rig's L/R are the character's own left/right, like Mixamo's
		var t := "L" if side == "Left" else "R"
		_limbs.append([side + "Arm", "Hips/Spine/Shoulder" + t, "Hips/Spine/Shoulder%s/Forearm%s" % [t, t], side + "ForeArm"])
		_limbs.append([side + "ForeArm", "Hips/Spine/Shoulder%s/Forearm%s" % [t, t], "Hips/Spine/Shoulder%s/Forearm%s/Hand%s" % [t, t, t], side + "Hand"])
		_limbs.append([side + "UpLeg", "Hips/Thigh" + t, "Hips/Thigh%s/Shin%s" % [t, t], side + "Leg"])
		_limbs.append([side + "Leg", "Hips/Thigh%s/Shin%s" % [t, t], "Hips/Thigh%s/Shin%s/Foot%s" % [t, t, t], side + "Foot"])
	for l in _limbs:
		l[0] = skel.find_bone(l[0])
		l[3] = skel.find_bone(l[3])
	for m in model.find_children("*", "MeshInstance3D", true, false):
		var mesh := (m as MeshInstance3D).mesh
		if mesh is ArrayMesh and mesh.get_blend_shape_count() > 0:
			_face = m
			for i in mesh.get_blend_shape_count():
				_shape[String(mesh.get_blend_shape_name(i)).get_slice(" ", 0)] = i
	process_priority = 100       # after the humanoid's AnimationPlayer / AnimationTree


func _process(delta: float) -> void:
	if not is_instance_valid(rig) or skel == null:
		return
	_follow_rig()
	_animate_face(delta)


func _follow_rig() -> void:
	# character space -> skeleton space
	var to_skel := skel.global_transform.affine_inverse() * rig.global_transform
	var rot := to_skel.basis.orthonormalized()
	var rig_inv := rig.global_transform.affine_inverse()
	var hips_joint := rig.get_node("Hips") as Node3D
	var rest := skel.get_bone_rest(_hips)
	var lift := to_skel.basis * Vector3(0, hips_joint.position.y - _hips_y, 0)
	var up := skel.get_bone_parent(_hips)                   # some files have a root joint above the hips
	if up >= 0:
		lift = skel.get_bone_global_pose(up).basis.inverse() * lift
	skel.set_bone_pose_position(_hips, rest.origin + lift)
	for t in _turns:
		var joint := rig.get_node(t[1]) as Node3D
		var d := rot * (rig_inv.basis * joint.global_basis).orthonormalized() * rot.inverse()
		_set_global_basis(t[0], d * skel.get_bone_global_rest(t[0]).basis.orthonormalized())
	for l in _limbs:
		var a := rig.get_node(l[1]) as Node3D
		var b := rig.get_node(l[2]) as Node3D
		var want := (to_skel.basis * (rig_inv * b.global_position - rig_inv * a.global_position)).normalized()
		var parent := skel.get_bone_parent(l[0])
		var g0 := skel.get_bone_global_pose(parent).basis.orthonormalized() * skel.get_bone_rest(l[0]).basis.orthonormalized()
		var axis := (g0 * skel.get_bone_rest(l[3]).origin).normalized()
		_set_global_basis(l[0], Basis(Quaternion(axis, want)) * g0 if want != Vector3.ZERO else g0)


## Poses `bone` so its orientation in skeleton space is `global_basis` (its parent is already posed).
func _set_global_basis(bone: int, global_basis: Basis) -> void:
	var parent := skel.get_bone_parent(bone)
	var pb := skel.get_bone_global_pose(parent).basis.orthonormalized() if parent >= 0 else Basis.IDENTITY
	skel.set_bone_pose_rotation(bone, Quaternion((pb.inverse() * global_basis).orthonormalized()))


func _animate_face(delta: float) -> void:
	if _face == null:
		return
	_t += delta
	_set_shape("mouthSmile", 0.45)                           # the sheet's warm smile
	var ap: AnimationPlayer = rig.get("anim_player")
	var talking := ap != null and String(ap.current_animation).ends_with("talk")
	_set_shape("mouthOpen", 0.3 * absf(sin(_t * 11.0)) * absf(sin(_t * 3.1)) if talking else 0.0)
	var blink := 0.0
	if _t > _next_blink:
		blink = 1.0
		if _t > _next_blink + 0.12:
			_next_blink = _t + randf_range(2.5, 5.0)
	_set_shape("eyeBlinkLeft", blink)
	_set_shape("eyeBlinkRight", blink)


func _set_shape(prefix: String, value: float) -> void:
	if _shape.has(prefix):
		_face.set_blend_shape_value(_shape[prefix], value)
