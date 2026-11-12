# Scripts/ui/MobileBackdrop.gd
# Phones only (MobileTuner): the 3D campus outside the classroom (OutdoorScenery: lawn, road, trees,
# school blocks, fence, lamp posts...) is photographed once when the scene opens, in six directions from
# the middle of the classroom, and shown as a large box of pictures around the room. The 3D campus is
# then hidden. From inside the room it looks the same through the windows, and the phone no longer
# draws it every frame (the benchmark measured the outdoor scenery at about 2.2 ms a frame).
# The people walking outside stay real 3D, so they still move. No lights live in the scenery.
extends Node

const LAYER_BIT := 19             # render layer 20, used only while photographing
const FACE_PX := 1024             # picture size of each side (sharp enough at the phone's 3D size)
const FLOOR_PX := 512             # the side looking down: only lawn under the windows
const BOX_HALF := 400.0           # how far the cameras see
const DIRS := [
	[Vector3.FORWARD, Vector3.UP], [Vector3.BACK, Vector3.UP],
	[Vector3.LEFT, Vector3.UP], [Vector3.RIGHT, Vector3.UP],
	[Vector3.DOWN, Vector3.FORWARD],
]      # no top side: above the walls the real sky shows, as before

var _scenery: Node3D


## Waits for the scenery to build itself, then photographs and replaces it.
func start(scenery: Node3D) -> void:
	_scenery = scenery
	if not scenery.is_node_ready():
		await scenery.ready
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(_scenery) or not _scenery.is_inside_tree():
		queue_free()
		return
	await _replace()
	queue_free()


func _is_walker(n: Node) -> bool:
	var p := n
	while p and p != _scenery:
		if String(p.name).begins_with("Walker"):
			return true
		p = p.get_parent()
	return false


func _replace() -> void:
	var still: Array[GeometryInstance3D] = []
	for g in _scenery.find_children("*", "GeometryInstance3D", true, false):
		if not _is_walker(g):
			still.append(g as GeometryInstance3D)
	if still.is_empty():
		return
	for g in still:
		g.set_layer_mask_value(LAYER_BIT + 1, true)
	var center := _eye_point()
	var shots: Array[Texture2D] = []
	var views: Array[SubViewport] = []
	for d in DIRS:
		var vp := SubViewport.new()
		var px := FLOOR_PX if d[0] == Vector3.DOWN else FACE_PX
		vp.size = Vector2i(px, px)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		vp.msaa_3d = Viewport.MSAA_DISABLED
		var cam := Camera3D.new()
		cam.fov = 90.0
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.far = BOX_HALF * 2.0
		cam.cull_mask = 1 << LAYER_BIT
		vp.add_child(cam)
		add_child(vp)
		cam.global_transform = _face_basis(d[0], d[1], center)
		cam.current = true
		views.append(vp)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	if not is_instance_valid(_scenery) or not _scenery.is_inside_tree():
		return       # the scene was left while the pictures were taken (a quick scene change)
	for vp in views:
		var img := vp.get_texture().get_image()
		if img == null or img.is_empty():
			for g in still:
				if is_instance_valid(g):
					g.set_layer_mask_value(LAYER_BIT + 1, false)
			return       # nothing was drawn: keep the 3D scenery
		img.generate_mipmaps()
		shots.append(ImageTexture.create_from_image(img))
		vp.queue_free()
	_build_box(center, shots)
	for g in still:
		if is_instance_valid(g):
			g.visible = false
			g.set_layer_mask_value(LAYER_BIT + 1, false)


## The middle of the classroom at the player's eye height.
func _eye_point() -> Vector3:
	var rect: Rect2 = _scenery.get("building") if _scenery.get("building") is Rect2 else Rect2(-17.2, -14.8, 28.2, 57.5)
	var ground: float = float(_scenery.get("ground_y")) if _scenery.get("ground_y") != null else 2.64
	var cam := get_viewport().get_camera_3d()
	var eye_y := cam.global_position.y if cam else ground + 5.5
	var c := rect.get_center()
	return Vector3(c.x, eye_y, c.y)


func _face_basis(dir: Vector3, up: Vector3, at: Vector3) -> Transform3D:
	return Transform3D(Basis.looking_at(dir, up), at)


## A box around the classroom: its sides about where the trees are, its floor the real ground. One
## material shows on it what the six cameras saw in each direction (mobile_backdrop.gdshader).
func _build_box(center: Vector3, shots: Array[Texture2D]) -> void:
	var rect: Rect2 = _scenery.get("building") if _scenery.get("building") is Rect2 else Rect2(-17.2, -14.8, 28.2, 57.5)
	var ground: float = float(_scenery.get("ground_y")) if _scenery.get("ground_y") != null else 2.64
	var area := rect.grow(SIDE_GAP)
	var mat := ShaderMaterial.new()
	mat.shader = load("res://Scripts/ui/mobile_backdrop.gdshader")
	var fwd := PackedVector3Array()
	var right := PackedVector3Array()
	var up := PackedVector3Array()
	for i in DIRS.size():
		var b := Basis.looking_at(DIRS[i][0], DIRS[i][1])
		fwd.append(-b.z)
		right.append(b.x)
		up.append(b.y)
		mat.set_shader_parameter("face%d" % i, shots[i])
	mat.set_shader_parameter("center", center)
	mat.set_shader_parameter("fwd", fwd)
	mat.set_shader_parameter("right", right)
	mat.set_shader_parameter("up", up)
	var box := Node3D.new()
	box.name = "MobileBackdrop"
	_scenery.get_parent().add_child(box)
	var mid_y := ground + WALL_H * 0.5
	var c := area.get_center()
	# [name, size, position, rotation]
	var sides := [
		["North", Vector2(area.size.x, WALL_H), Vector3(c.x, mid_y, area.position.y), Vector3.ZERO],
		["South", Vector2(area.size.x, WALL_H), Vector3(c.x, mid_y, area.end.y), Vector3(0, PI, 0)],
		["West", Vector2(area.size.y, WALL_H), Vector3(area.position.x, mid_y, c.y), Vector3(0, PI * 0.5, 0)],
		["East", Vector2(area.size.y, WALL_H), Vector3(area.end.x, mid_y, c.y), Vector3(0, -PI * 0.5, 0)],
		["Ground", area.size, Vector3(c.x, ground - FLOOR_DROP, c.y), Vector3(-PI * 0.5, 0, 0)],
	]
	for s in sides:
		var quad := QuadMesh.new()
		quad.size = s[1]
		var mi := MeshInstance3D.new()
		mi.name = s[0]
		mi.mesh = quad
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		box.add_child(mi)
		mi.global_position = s[2]
		mi.rotation = s[3]


const SIDE_GAP := 30.0      # the box sides stand this far out from the classroom walls (the tree band)
const WALL_H := 220.0       # above the box the real sky shows, as before
const FLOOR_DROP := 0.3     # just under the classroom floor, so the two never flicker
