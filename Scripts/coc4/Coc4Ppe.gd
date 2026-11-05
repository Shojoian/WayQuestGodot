# Scripts/coc4/Coc4Ppe.gd
# COC 4 only: what the player wears on a hardware job. Gloves recolour the hand part of the first-person
# arm, the mask is a thin edge at the bottom of the view, the ESD strap is the real model on the wrist
# and its cord clips onto the PC case (ground). The jobs add this node; it changes nothing elsewhere.
extends Node

const STRAP := "res://assets/MODELS2/ESD_wrist_strap.glb"
const GLOVE_COLOR := Color(0.44, 0.45, 0.48)
const MASK_COLOR := Color(0.62, 0.8, 0.92, 0.92)

var host: Node = null
var gloves := false
var mask := false
var strap := false
var clipped := false
var on_clip_off := Callable()    # the player walked too far and the clip came off
const CLIP_REACH := 5.5

var _bare := {}            # MeshInstance3D: its original mesh
var _mask_layer: CanvasLayer = null
var _cord: MeshInstance3D = null
var _clip: Node3D = null
var _ground := Vector3.ZERO


func setup(h: Node) -> void:
	host = h


func all_on() -> bool:
	return gloves and mask and strap


func wear_gloves() -> void:
	if gloves:
		return
	gloves = true
	var arm := _arm()
	if arm:
		for m in arm.find_children("*", "MeshInstance3D", true, false):
			_glove_mesh(m as MeshInstance3D)


## The arm is one painted mesh: only the skin held by the hand and finger bones changes colour.
func _glove_mesh(mi: MeshInstance3D) -> void:
	var src := mi.mesh as ArrayMesh
	if src == null:
		return
	var out := ArrayMesh.new()
	for s in src.get_surface_count():
		var arrays := src.surface_get_arrays(s)
		var colors = arrays[Mesh.ARRAY_COLOR]
		var bones = arrays[Mesh.ARRAY_BONES]
		var weights = arrays[Mesh.ARRAY_WEIGHTS]
		var count: int = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
		if colors == null or bones == null or count == 0:
			return
		var per: int = (bones as PackedInt32Array).size() / count
		for i in count:
			var c: Color = colors[i]
			if c.r <= c.b + 0.12:
				continue          # the sleeve
			var top := 0
			for k in per:
				if weights[i * per + k] > weights[i * per + top]:
					top = k
			if bones[i * per + top] != 0:     # bone 0 is the forearm
				colors[i] = GLOVE_COLOR
		arrays[Mesh.ARRAY_COLOR] = colors
		var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if per == 8 else 0
		out.add_surface_from_arrays(src.surface_get_primitive_type(s), arrays, [], {}, flags)
		out.surface_set_material(s, src.surface_get_material(s))
	_bare[mi] = src
	mi.mesh = out


func wear_mask() -> void:
	if mask:
		return
	mask = true
	_mask_layer = CanvasLayer.new()
	_mask_layer.name = "COC4_MaskEdge"
	_mask_layer.layer = 1
	add_child(_mask_layer)
	var edge := ColorRect.new()
	edge.color = MASK_COLOR
	edge.anchor_top = 1.0
	edge.anchor_right = 1.0
	edge.anchor_bottom = 1.0
	edge.offset_top = -12.0
	edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mask_layer.add_child(edge)


## Only the band goes on the wrist; the cord and the clip are drawn from the wrist to the case.
func wear_strap() -> void:
	if strap:
		return
	strap = true
	var arm := _arm()
	if arm == null:
		return
	var skeletons := arm.find_children("*", "Skeleton3D", true, false)
	var scene := load(STRAP) as PackedScene
	if skeletons.is_empty() or scene == null:
		return
	var joint := BoneAttachment3D.new()
	joint.name = "COC4_StrapJoint"
	joint.bone_name = "Hand"
	(skeletons[0] as Skeleton3D).add_child(joint)
	var model := scene.instantiate() as Node3D
	joint.add_child(model)
	for part in ["ESD_CoiledCord", "ESD_AlligatorClip"]:
		var hide_me := model.find_child(part, true, false) as Node3D
		if hide_me:
			hide_me.visible = false
	var size := 1.15
	model.scale = Vector3.ONE * size
	model.position = Vector3(0.09, -0.011, 0.0) * size + Vector3(0, 0.02, 0)     # the band's centre
	var arms = host.get("_arms_node")
	if arms:
		arms._apply_overlay_materials(model)


## The strap's clip on the bare metal of the case, with its cord up to the wrist.
func clip_to(ground: Vector3) -> void:
	clipped = true
	_ground = ground
	_clip = (load(STRAP) as PackedScene).instantiate() as Node3D
	_clip.name = "COC4_GroundClip"
	add_child(_clip)
	for part in ["ESD_WristBand", "ESD_CoiledCord"]:
		var hide_me := _clip.find_child(part, true, false) as Node3D
		if hide_me:
			hide_me.visible = false
	_clip.scale = Vector3.ONE * 1.6
	_clip.global_position = ground
	var jaw := _clip.find_child("ESD_AlligatorClip", true, false) as MeshInstance3D
	if jaw:
		_clip.global_position += ground - (jaw.global_transform * jaw.get_aabb()).get_center()
	_cord = MeshInstance3D.new()
	_cord.name = "COC4_GroundCord"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.1, 0.32, 0.8)
	mat.roughness = 0.4
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cord.material_override = mat
	_cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_cord)


func unclip() -> void:
	clipped = false
	for n in [_cord, _clip]:
		if n and is_instance_valid(n):
			n.queue_free()
	_cord = null
	_clip = null


func _process(_delta: float) -> void:
	if _cord == null:
		return
	var cam := host.player_camera as Camera3D
	if cam and cam.global_position.distance_to(_ground) > CLIP_REACH:
		unclip()
		if on_clip_off.is_valid():
			on_clip_off.call()
		return
	_cord.visible = cam != null and not host._any_monitor_open()
	if not _cord.visible:
		return
	var wrist := cam.global_transform * Vector3(0.22, -0.3, -0.45)
	var points: Array[Vector3] = []
	for i in 13:
		var t := i / 12.0
		points.append(_ground.lerp(wrist, t) + Vector3(0, -0.25 * sin(t * PI), 0))
	host._build_dynamic_intermediate_cable_mesh(_cord, points)


func _arm() -> Node3D:
	var arms = host.get("_arms_node")
	if arms == null or not is_instance_valid(arms):
		return null
	return arms.get("_arm") as Node3D


## The small form at the toolbox. `kit` is the mission's script; `changed` runs after each item.
func open_form(kit: Node, changed: Callable) -> void:
	var win: PanelContainer = kit.open_window("COC4_PPE", "Personal Protective Equipment", Vector2(460, 220))
	var body: VBoxContainer = kit.body_of(win)
	body.add_child(kit.text_block("Wear these before you touch the inside of the PC.", 13))
	for spec in [["Gloves", "Anti-static gloves", gloves], ["Mask", "Dust mask", mask]]:
		var row := HBoxContainer.new()
		var name_label: Label = kit.UI.label(spec[1], 13)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(name_label)
		var b: Button = kit.action_button("Worn" if spec[2] else "Put On")
		b.name = "Wear" + String(spec[0])
		b.disabled = spec[2]
		var which: String = spec[0]
		b.pressed.connect(func():
			if which == "Gloves":
				wear_gloves()
				kit.show_both_hands()
			else:
				wear_mask()
			b.text = " Worn "
			b.disabled = true
			changed.call()
		)
		row.add_child(b)
		body.add_child(row)
	var done: Button = kit.action_button("Done", false)
	done.name = "PpeDone"
	done.pressed.connect(win.queue_free)
	body.add_child(done)


func _exit_tree() -> void:
	for mi in _bare:
		if is_instance_valid(mi):
			(mi as MeshInstance3D).mesh = _bare[mi]
