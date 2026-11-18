# Scripts/coc2/Coc2Kit.gd
# COC 2 only: what the COC 2 room steps share. Aim targets with a [E] prompt in the dialog box, a beacon
# over the next target, light WaysOS windows that pause the game, and items in the first-person hand.
# Coc21Job and Coc25Finish extend it; COC_BaseScript creates them in _apply_coc2_props, so no other
# mission or mode loads this.
extends Node

const UI := preload("res://Scripts/coc1/Coc1Ui.gd")
const REACH := 7.0             # about 2 m from the eyes (3.5 units a metre): within arm's reach and a step

var host: Node = null
var looked := ""                 # id of the target under the crosshair
var targets: Array = []          # [id, position, radius, prompt]

var _layer: CanvasLayer = null
var _root: Control = null
var _message := ""
var _message_time := 0.0
var _beacon: MeshInstance3D = null
var _flash_node: Node3D = null
var _flash_tween: Tween = null
var _left_arm: Node3D = null     # mirrored copy of the arm: a second hand while it is needed
var locked := false              # the mission's result is up: closing a window does not resume the game


func setup_kit(h: Node) -> void:
	host = h
	_layer = CanvasLayer.new()
	_layer.layer = 97      # over the COC 2 Task Progress panels (95)
	_layer.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(_root)
	_beacon = MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.16
	sphere.height = 0.32
	_beacon.mesh = sphere
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.0, 0.85, 1.0, 0.85)
	mat.emission_enabled = true
	mat.emission = Color(0.0, 0.85, 1.0)
	mat.emission_energy_multiplier = 2.0
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.no_depth_test = true
	_beacon.material_override = mat
	_beacon.visible = false
	add_child(_beacon)


## A node's position in the world, or `fallback` until that marker exists in the scene.
func marker(node_name: String, fallback: Vector3) -> Vector3:
	var n := host.get_node_or_null(NodePath(node_name)) as Node3D
	if n == null:
		n = host.find_child(node_name, true, false) as Node3D
	return n.global_position if n else fallback


func node_pos(path: String, fallback: Vector3 = Vector3.ZERO) -> Vector3:
	var n := host.get_node_or_null(NodePath(path)) as Node3D
	return n.global_position if n else fallback


## A message in the dialog box at the bottom for a few seconds.
func say(text: String, is_error: bool = false) -> void:
	_message = ("⚠ " + text) if is_error else text
	_message_time = 3.6
	if is_error:
		GameAudio.play("error", -10.0)


func show_beacon(pos: Vector3) -> void:
	_beacon.global_position = pos + Vector3(0, 0.7, 0)
	_beacon.visible = true


func hide_beacon() -> void:
	_beacon.visible = false


func _process(delta: float) -> void:
	if host == null:
		return
	_message_time = maxf(0.0, _message_time - delta)
	looked = "" if get_tree().paused else _find_looked()
	if _beacon.visible:
		_beacon.scale = Vector3.ONE * (1.0 + 0.15 * sin(Time.get_ticks_msec() * 0.005))
	var key := "Tap Interact: " if host._is_mobile() else "[E] "
	var text := ""
	for t in targets:
		if t[0] == looked:
			text = key + String(t[3])
	if text == "":
		text = idle_text()
	host.coc_prompt_text = _message if _message_time > 0.0 else text
	step(delta)


## What the dialog box says when nothing is under the crosshair: the next step of the job.
func idle_text() -> String:
	return ""


## Per-frame work of the mission step.
func step(_delta: float) -> void:
	pass


func _find_looked() -> String:
	var cam := host.player_camera as Camera3D
	if cam == null:
		return ""
	var origin := cam.global_position
	var forward := -cam.global_transform.basis.z
	var best := ""
	var best_t := REACH
	for entry in targets:
		var centre: Vector3 = entry[1]
		var to := centre - origin
		var t := to.dot(forward)
		if t <= 0.0 or t >= best_t:
			continue
		if (to - forward * t).length() < float(entry[2]):
			best = entry[0]
			best_t = t
	return best


## A light window that pauses the game until it closes.
func open_window(node_name: String, title: String, size: Vector2) -> PanelContainer:
	var win := UI.light_window(_root, node_name, title, size)
	win.process_mode = Node.PROCESS_MODE_ALWAYS
	plain_title(win)       # off the PC screen a form only closes through its own button
	get_tree().paused = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	win.tree_exited.connect(_on_window_closed)
	return win


func _on_window_closed() -> void:
	if not is_inside_tree() or locked:
		return
	for c in _root.get_children():
		if c.has_meta("coc15_light") and not c.is_queued_for_deletion():
			return
	get_tree().paused = false
	if not host._is_mobile() and not host.is_crimping_mode:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


## Blinks `node` in blue, the way the crimping chair does, to show the next thing to use.
func flash(node: Node3D) -> void:
	stop_flash()
	if node == null:
		return
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(0.12, 0.45, 1.0, 0.05)
	_set_overlay(node, mat)
	var light := OmniLight3D.new()
	light.name = "Coc2Flash"
	light.light_color = Color(0.15, 0.55, 1.0)
	light.light_energy = 0.1
	light.omni_range = 2.5
	light.position = Vector3(0, 0.4, 0)
	node.add_child(light)
	_flash_node = node
	_flash_tween = create_tween().set_loops()
	_flash_tween.tween_property(mat, "albedo_color", Color(0.2, 0.65, 1.0, 0.75), 0.7).set_trans(Tween.TRANS_SINE)
	_flash_tween.parallel().tween_property(light, "light_energy", 0.55, 0.7).set_trans(Tween.TRANS_SINE)
	_flash_tween.tween_property(mat, "albedo_color", Color(0.1, 0.4, 1.0, 0.05), 0.7).set_trans(Tween.TRANS_SINE)
	_flash_tween.parallel().tween_property(light, "light_energy", 0.08, 0.7).set_trans(Tween.TRANS_SINE)


func stop_flash() -> void:
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	_flash_tween = null
	if _flash_node and is_instance_valid(_flash_node):
		_set_overlay(_flash_node, null)
		var light := _flash_node.get_node_or_null("Coc2Flash")
		if light:
			light.queue_free()
	_flash_node = null


func _set_overlay(node: Node, mat: Material) -> void:
	if node is MeshInstance3D:
		(node as MeshInstance3D).material_overlay = mat
	for c in node.get_children():
		_set_overlay(c, mat)


## A form that can only be left through its own button: no minimize, maximize or close in the title bar.
func plain_title(win: Control) -> void:
	var bar := win.find_child("TitleBar", true, false)
	for i in range(1, bar.get_child_count()):
		(bar.get_child(i) as Control).visible = false


## Adds the left hand: a mirrored copy of the first-person arm.
func add_left_hand() -> void:
	var arms = host.get("_arms_node")
	if arms == null or _left_arm:
		return
	var arm := arms.get("_arm") as Node3D
	if arm == null:
		return
	_left_arm = Node3D.new()
	_left_arm.name = "COC2_LeftHand"
	_left_arm.transform = Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)), Vector3.ZERO)
	arms.add_child(_left_arm)     # not under Sway: the working motion belongs to the right hand only
	var copy := arm.duplicate()
	_left_arm.add_child(copy)
	var socket := copy.find_child("Socket", true, false)
	if socket:
		for held in socket.get_children():      # the left hand does not copy what the right one holds
			held.queue_free()


## Copies the right arm's pose onto the left hand (call it until the hand has taken its grip).
func sync_left_hand() -> void:
	var arms = host.get("_arms_node")
	if arms == null or _left_arm == null:
		return
	var arm := arms.get("_arm") as Node3D
	var model := arms.get_node("Sway/Model") as Node3D
	if arm and _left_arm.get_child_count() > 0:
		var copy := _left_arm.get_child(0) as Node3D
		copy.transform = model.transform * arm.transform
		# The fist is posed bone by bone on the right arm: the left one follows, so it really grips
		var right: Skeleton3D = arms.get("_skel")
		var skeletons := copy.find_children("*", "Skeleton3D", true, false)
		if right and not skeletons.is_empty():
			var left := skeletons[0] as Skeleton3D
			for i in mini(right.get_bone_count(), left.get_bone_count()):
				left.set_bone_pose_rotation(i, right.get_bone_pose_rotation(i))


func remove_left_hand() -> void:
	if _left_arm and is_instance_valid(_left_arm):
		_left_arm.queue_free()
	_left_arm = null


func body_of(win: Control) -> VBoxContainer:
	return win.get_meta("body") as VBoxContainer


func text_block(text: String, size: int = 13, color: Color = UI.TEXT) -> Label:
	var l := UI.label(text, size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


func action_button(text: String, accent: bool = true) -> Button:
	var b := UI.flat_button(" %s " % text, Color.WHITE if accent else UI.TEXT, UI.ACCENT if accent else UI.BUTTON_BG, 13)
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size.y = 36
	return b


## Puts `node` (its children are the meshes) in the first-person fist; hidden when there is no hand.
## Returns hold_item's info: the item's top end and long axis in its own space.
func hold_in_hand(node: Node3D, size: float = 1.0) -> Dictionary:
	var arms = host.get("_arms_node")
	if arms == null or not is_instance_valid(arms) or not arms.has_method("hold_item"):
		return {}
	var info: Dictionary = arms.hold_item(node, node.name)
	if not info.is_empty():
		node.transform = Transform3D(node.transform.basis.scaled(Vector3.ONE * size), node.transform.origin * size)
		_solid(node)
	return info


## Held items keep depth testing, so a solid tool does not show its inside through its front.
func _solid(node: Node) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var mat := mi.get_surface_override_material(i) as BaseMaterial3D
			if mat:
				mat.no_depth_test = false
	for c in node.get_children():
		_solid(c)


func _exit_tree() -> void:
	remove_left_hand()
	if host and is_instance_valid(host):
		host.coc_prompt_text = ""
