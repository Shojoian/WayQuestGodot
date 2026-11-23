# Scripts/player/PartInHand.gd
# A PC part shown in the first-person hand(s) while the player places it (pc_assembly: Free Build, the
# tutorial and every assembly that drags parts; COC 1.1 keeps its own copy of this in Coc11Prep).
# A copy of the part's meshes goes in the fist (small parts) or is carried flat with a hand on each side
# edge (TWO_HANDS). Every part keeps its real proportions: one scale for all, set from the motherboard.
#   var hand := PartInHand.new(); host.add_child(hand); hand.setup(host)   # host: pc_assembly
#   hand.show_part_in_hand(part_name, source_node)   # "" empties the hand; call every frame (no-op if same)
#   hand.update_two_hands()                          # every frame, keeps both hands on a big part
extends Node3D
class_name PartInHand

## Parts in the hand keep their real proportions: every part is scaled by the same factor, set so the
## motherboard is this long (metres, hand space) next to the hand. Big parts are carried in both hands.
const MOTHERBOARD_IN_HANDS := 0.30
const TWO_HANDS := ["Motherboard", "PSU", "CasePanel"]
const SHOW_BACK := ["Motherboard"]   # turned round so the side with the components faces the player
const HAND_RAISE := Vector3(-0.06, 0.13, -0.02)   # ViewmodelArms.hold_raise for a part in one fist

var _host: Node = null
var _hand_part: Node3D = null    # copy of the part being placed, in the fist
var _hand_part_name := ""
var _hand_scale := 0.0           # hand-space metres per world unit (from the motherboard)
var _two_hand := {}              # while a big part is carried: {"half": half width, "centre": Vector3}
var _left_arm: Node3D = null     # mirrored copy of the arm for the second hand


func setup(host: Node) -> void:
	_host = host


func holding() -> bool:
	return _hand_part_name != ""


## Shows a copy of `source`'s meshes in the fist while the player places `part` ("" empties the hand).
func show_part_in_hand(part: String, source: Node3D) -> void:
	if part == _hand_part_name:
		return
	if _hand_part and is_instance_valid(_hand_part):
		if _hand_part.get_parent():
			_hand_part.get_parent().remove_child(_hand_part)   # out of the socket now, so a mirrored hand made this frame can't copy it
		_hand_part.queue_free()
	_hand_part = null
	_hand_part_name = part
	_end_two_hands()
	var arms = _host.get("_arms_node")
	if arms and is_instance_valid(arms):
		arms.hold_raise = Vector3.ZERO
	if part == "" or source == null:
		return
	_hand_part = Node3D.new()
	_hand_part.name = "PartInHand"
	var inv := source.global_transform.affine_inverse()
	var meshes: Array = source.find_children("*", "MeshInstance3D", true, false)
	if source is MeshInstance3D:
		meshes.append(source)
	for m in meshes:
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var copy := MeshInstance3D.new()
		copy.mesh = mi.mesh
		for i in mi.mesh.get_surface_count():
			copy.set_surface_override_material(i, _real_material(mi, i))
		copy.transform = inv * mi.global_transform
		_hand_part.add_child(copy)
	if _real_model() and _host.has_method("_apply_textures"):
		# Free Build / Random Quest: the model's own materials have no texture (pc_assembly puts the
		# textures on the parts in the PC), so the part in the hand was plain white. Same textures here.
		var screen = _host.get("screen_material")
		_host._apply_textures(_hand_part)
		_host.set("screen_material", screen)
	add_child(_hand_part)
	var vs: float = arms.view_scale if arms else 1.0
	var length := _real_length(part, source) * vs
	if part in TWO_HANDS and arms:
		_hold_two_hands(_hand_part, length, arms)
	else:
		var info := hold_in_hand(_hand_part, length / (0.15 * vs))   # hold_item makes the longest side 15 cm
		if not info.is_empty():
			# Flat parts (RAM, SSD, CPU) turn about the grip axis so their wide face looks at the camera
			# (socket Z runs into the screen in the grip pose), not their edge
			var in_socket: AABB = _hand_part.transform * arms._items_aabb(_hand_part)
			if in_socket.size.y < in_socket.size.z:
				_hand_part.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5)) * _hand_part.transform
			# Gripped near its lower end, so the fingers do not cover most of the part
			var box: AABB = arms._items_aabb(_hand_part)
			var axis: Vector3 = info["axis"]
			var along := absf(box.size.dot(axis.abs()))
			_hand_part.transform.origin += _hand_part.transform.basis * (axis * along * 0.3)
			arms.fit_grip(_hand_part)
			arms.hold_raise = HAND_RAISE * vs           # lift the fist into view, clear of the HUD


## Free Build: the place in the PC shows a blue hologram over the part; the hand holds the real model.
func _real_material(mi: MeshInstance3D, surface: int) -> Material:
	if not _real_model():
		return own_material(mi, surface)
	var own := mi.get_surface_override_material(surface)
	return own if own else mi.mesh.surface_get_material(surface)


## The part's own look on one surface. While it is being placed, its spot in the PC glows over the
## whole mesh (blue hologram, red "wrong part"): the hand was copying that glow and held a blue part.
static func own_material(mi: MeshInstance3D, surface: int) -> Material:
	var mo := mi.material_override as BaseMaterial3D
	if mo and mo.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED and mo.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED:
		var own := mi.get_surface_override_material(surface)
		return own if own else mi.mesh.surface_get_material(surface)
	return mi.get_active_material(surface)


## The part's longest side in hand space, from its size in the world (same factor for every part).
func _real_length(part: String, source: Node3D) -> float:
	if _hand_scale <= 0.0:
		var board = _host.parts_map.get("Motherboard")
		var board_len: float = _longest(global_aabb(board)) if board else 0.0
		_hand_scale = MOTHERBOARD_IN_HANDS / board_len if board_len > 0.0001 else 0.1
	var node = _host.parts_map.get(part)
	var world_len := _longest(global_aabb(node if node else source))
	return maxf(world_len * _hand_scale, 0.09)          # small parts stay big enough to see in the fist


func _longest(box: AABB) -> float:
	return maxf(box.size.x, maxf(box.size.y, box.size.z))


## Big parts: held flat in front of the camera, a hand on each side edge. The right arm is moved to the
## right edge every frame (update_two_hands) and a mirrored copy of it takes the left edge.
func _hold_two_hands(item: Node3D, length: float, arms: Node) -> void:
	var sway := arms.get_node("Sway") as Node3D
	item.get_parent().remove_child(item)
	sway.add_child(item)
	item.transform = Transform3D.IDENTITY
	var box: AABB = arms._items_aabb(item)
	if box.size.length() < 0.00001:
		return
	# Widest side across the screen, the next one up, the thinnest one facing the camera
	var order := [0, 1, 2]
	order.sort_custom(func(a, b): return box.size[a] > box.size[b])
	var cols := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	cols[order[0]] = Vector3.RIGHT
	cols[order[1]] = Vector3.UP
	cols[order[2]] = Vector3.BACK
	var b := Basis(cols[0], cols[1], cols[2])
	if b.determinant() < 0.0:
		cols[order[2]] = Vector3.FORWARD
		b = Basis(cols[0], cols[1], cols[2])
	if _hand_part_name in SHOW_BACK:
		b = Basis(Vector3.UP, PI) * b
	b = Basis(Vector3.RIGHT, deg_to_rad(-25.0)) * b.scaled(Vector3.ONE * (length / box.size[order[0]]))
	var vs: float = arms.view_scale
	var centre := Vector3(0.0, -0.15, -0.5) * vs - Vector3(0, 0, length * 0.25)
	item.transform = Transform3D(b, centre - b * box.get_center())
	arms._overlay_item(item)
	_two_hand = {"half": length * 0.5, "centre": centre}
	var arm := arms.get("_arm") as Node3D
	if arm:
		_left_arm = Node3D.new()
		_left_arm.name = "LeftHand"
		_left_arm.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)
		sway.add_child(_left_arm)
		_left_arm.add_child(arm.duplicate())
	update_two_hands()


## Keeps both hands on the edges of the big part being carried (call it every frame).
func update_two_hands() -> void:
	if _two_hand.is_empty():
		return
	var arms = _host.get("_arms_node")
	if arms == null or arms.right_socket == null:
		return
	var sway := arms.get_node("Sway") as Node3D
	var model := arms.get_node("Sway/Model") as Node3D
	var arm := arms.get("_arm") as Node3D
	var target: Vector3 = _two_hand["centre"] + Vector3(float(_two_hand["half"]) * 0.92, 0.0, 0.0)
	var socket: Vector3 = sway.global_transform.affine_inverse() * (arms.right_socket as Node3D).global_position
	model.position += target - socket
	if _left_arm and is_instance_valid(_left_arm) and arm and _left_arm.get_child_count() > 0:
		(_left_arm.get_child(0) as Node3D).transform = model.transform * arm.transform


func _end_two_hands() -> void:
	if _two_hand.is_empty():
		return
	_two_hand = {}
	var arms = _host.get("_arms_node")
	if arms and is_instance_valid(arms):
		(arms.get_node("Sway/Model") as Node3D).position = Vector3.ZERO
	if _left_arm and is_instance_valid(_left_arm):
		_left_arm.queue_free()
	_left_arm = null


## Puts `node` (a node whose children are the item's meshes) in the first-person fist, sized from
## its bounds (ViewmodelArms.hold_item) and then scaled by `size` around the grip. Returns hold_item's
## info ({} when there is no hand).
func hold_in_hand(node: Node3D, size: float = 1.0) -> Dictionary:
	node.scale = Vector3.ONE
	var arms = _host.get("_arms_node")
	if arms and is_instance_valid(arms) and arms.has_method("hold_item"):
		var info: Dictionary = arms.hold_item(node, node.name)
		if not info.is_empty():
			node.transform = Transform3D(node.transform.basis.scaled(Vector3.ONE * size), node.transform.origin * size)
			arms.fit_grip(node)
			return info
	return {}


static func global_aabb(root: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is VisualInstance3D:
			var b: AABB = (n as VisualInstance3D).global_transform * (n as VisualInstance3D).get_aabb()
			out = b if first else out.merge(b)
			first = false
		stack.append_array(n.get_children())
	return out


func _exit_tree() -> void:
	_end_two_hands()
	if _hand_part and is_instance_valid(_hand_part):
		_hand_part.queue_free()


## Free Build and Random Quest: the place in the PC shows a blue hologram while the part is out, so
## the hand takes the model's own materials (with their textures), not what the PC shows.
func _real_model() -> bool:
	return _host.get("_free_inventory") != null or Global.is_random_quest
