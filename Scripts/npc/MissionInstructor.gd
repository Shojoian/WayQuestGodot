# Scripts/npc/MissionInstructor.gd
# The instructor who stands in the room during a COC mission (Ms. Sophie, Sir John or Ma'am Marie).
# They stand on a free spot near the workstation, turn to face the player, and:
#   - when the player looks at them and presses Interact, they say what to do next (the objective
#     shown in the status bar) with a talking gesture,
#   - point at the workstation now and then while the player is working,
#   - cheer when the mission is finished.
extends Node3D
class_name MissionInstructor

const HEIGHT := 6.2          # world units (the room is about 3.5 units per metre)
const TALK_RANGE := 9.0
const WALK_SPEED := 5.5

const NAMES := {
	"sophie": "Ms. Sophie",
	"john": "Sir John",
	"marie": "Ma'am Marie",
}

var host: Node3D
var preset: String = "sophie"
var humanoid: LowPolyHumanoid
var _name_label: Label3D
var _point_timer: float = 25.0
var _walking: bool = false
var _path: Array[Vector3] = []


## Who teaches which COC block.
static func preset_for_quest(quest_id: int) -> String:
	if quest_id == 1:
		return "john"
	if quest_id == 2:
		return "marie"
	match quest_id / 10:
		2: return "john"
		3: return "marie"
		_: return "sophie"


func setup(host_node: Node3D, preset_name: String, anchor: Node3D) -> void:
	host = host_node
	preset = preset_name
	name = "MissionInstructor"
	host.add_child(self)
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree():
		return
	var spot := _find_spot(anchor)
	global_position = spot
	humanoid = LowPolyHumanoid.new()
	humanoid.apply_preset(StringName(preset))
	humanoid.body_height = HEIGHT * (humanoid.body_height / 1.75)
	add_child(humanoid)
	# They come in through the classroom door and walk to their spot instead of popping up there.
	_path = [Vector3(AmbientStudent.DOOR_X - 1.5, spot.y, AmbientStudent.DOOR_Z),
			Vector3(AmbientStudent.AISLE_X, spot.y, AmbientStudent.DOOR_Z),
			Vector3(AmbientStudent.AISLE_X, spot.y, spot.z), spot]
	global_position = Vector3(AmbientStudent.DOOR_X + 3.0, spot.y, AmbientStudent.DOOR_Z)
	rotation.y = atan2(-1.0, 0.0)
	humanoid.anim_player.speed_scale = WALK_SPEED / (humanoid.body_height * 1.06)
	humanoid.anim_player.play(&"walk")
	_walking = true
	_name_label = Label3D.new()
	_name_label.text = NAMES.get(preset, "Instructor")
	_name_label.font_size = 64
	_name_label.pixel_size = 0.01
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.modulate = Color(1, 1, 1, 1)
	_name_label.outline_size = 10
	_name_label.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_name_label.position.y = HEIGHT + 0.8
	add_child(_name_label)
	if not Global.mission_completed.is_connected(_on_mission_completed):
		Global.mission_completed.connect(_on_mission_completed)


func _walk(delta: float) -> void:
	var to := _path[0] - global_position
	to.y = 0.0
	var step := WALK_SPEED * delta
	if to.length() > step:
		rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 10.0 * delta))
		global_position += to.normalized() * step
		return
	global_position = _path[0]
	_path.remove_at(0)
	if not _path.is_empty():
		return
	# Arrived: stop, face the player and become solid.
	_walking = false
	humanoid.anim_player.speed_scale = 1.0
	humanoid.anim_player.play(&"idle")
	humanoid.look_target = host.get("player_body") as Node3D
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.9
	cap.height = HEIGHT
	col.shape = cap
	col.position.y = HEIGHT * 0.5
	body.add_child(col)
	add_child(body)


## A floor spot near `anchor` (the workstation) that is free, has a clear view of the player and
## does not stand in the player's way.
func _find_spot(anchor: Node3D) -> Vector3:
	var space := host.get_world_3d().direct_space_state
	var player := host.get("player_body") as CollisionObject3D
	var center := anchor.global_position if anchor else (player.global_position if player else Vector3.ZERO)
	var shape := CapsuleShape3D.new()
	shape.radius = 1.0
	shape.height = HEIGHT
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	if player:
		q.exclude = [player.get_rid()]
	var best := Vector3.INF
	var best_score := INF
	for radius in [7.0, 9.0, 11.0]:
		for i in 16:
			var a := TAU * float(i) / 16.0
			var p: Vector3 = center + Vector3(cos(a), 0.0, sin(a)) * float(radius)
			var down := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 6.0, p + Vector3.DOWN * 8.0)
			if player:
				down.exclude = [player.get_rid()]
			var hit := space.intersect_ray(down)
			if hit.is_empty():
				continue
			var floor_pos: Vector3 = hit["position"]
			q.transform = Transform3D(Basis.IDENTITY, floor_pos + Vector3.UP * (HEIGHT * 0.5 + 0.15))
			if not space.intersect_shape(q, 1).is_empty():
				continue
			if player:
				var see := PhysicsRayQueryParameters3D.create(floor_pos + Vector3.UP * 5.0, player.global_position)
				see.exclude = [player.get_rid()]
				if not space.intersect_ray(see).is_empty():
					continue
				var d := Vector2(floor_pos.x - player.global_position.x, floor_pos.z - player.global_position.z).length()
				if d < 5.0:
					continue           # never right next to / in front of the player at the start
				var score := absf(d - 9.0)
				if score < best_score:
					best_score = score
					best = floor_pos
		if best != Vector3.INF:
			return best
	return center + Vector3(6.0, 0.0, 0.0)


func _process(delta: float) -> void:
	if humanoid == null or host == null:
		return
	if _walking:
		_walk(delta)
		return
	_point_timer -= delta
	if _point_timer <= 0.0:
		_point_timer = randf_range(25.0, 45.0)
		if humanoid.anim_player.current_animation in ["idle", ""]:
			humanoid.anim_player.play(&"point")


func _input(event: InputEvent) -> void:      # before the host (its _input also takes Interact)
	if humanoid == null or _walking or not event.is_action_pressed("interact") or event.is_echo():
		return
	if get_tree().paused or host.get("is_assembly_mode") == true or host.get("is_crimping_mode") == true:
		return
	if not _player_looking_at_me():
		return
	_speak()
	get_viewport().set_input_as_handled()


func _player_looking_at_me() -> bool:
	var cam := host.get("player_camera") as Camera3D
	if cam == null:
		return false
	var head := global_position + Vector3.UP * (HEIGHT * 0.75)
	var to := head - cam.global_position
	if to.length() > TALK_RANGE:
		return false
	return (-cam.global_transform.basis.z).dot(to.normalized()) > 0.9


## Repeats the current objective (the status bar text) as the instructor's advice.
func _speak() -> void:
	var tip := ""
	var status := host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status and status.text.strip_edges() != "":
		tip = status.text.strip_edges()
	if tip == "":
		tip = "Follow the checklist one step at a time. Ask me again if you get stuck!"
	humanoid.anim_player.play(&"talk")
	if host.has_method("_coc_step_hint"):
		host.call("_coc_step_hint", "%s: %s" % [NAMES.get(preset, "Instructor"), tip.trim_prefix("⚠  ")])
	Global.play_click()


func _on_mission_completed(_quest_id: int) -> void:
	if humanoid and is_inside_tree():
		humanoid.anim_player.play(&"cheer")
