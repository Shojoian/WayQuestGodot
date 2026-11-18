# Scripts/npc/AmbientStudent.gd
# A classmate sitting at one of the lab PCs. They type, wipe the case with a cloth or inspect a part,
# change what they are doing every half minute, make small noises now and then, and chat when the
# player looks at them and presses Interact (a tip, a piece of trivia or a random topic).
#
#   AmbientStudent.spawn_group(host, 3)      puts students at random lab PCs of the current room
extends Node3D
class_name AmbientStudent

const HEIGHT := 6.2                 # world units (about 3.5 per metre)
const TALK_RANGE := 7.0             # about 2 m: a classmate answers only when the player is next to them
const CHAIR_MODEL := "res://assets/chair.glb"
const CHAIR_SCALE := 3.0            # the same scale the room uses for the workstation chair
const CHAIR_BACK_SHIFT := 0.35      # centred under the hips
const SEAT_OFFSET := 2.4            # how far the chair stands from the PC origin, towards the aisle
const BENCH_PCS := [3, 4, 5, 6, 7, 8]    # pc_1 and pc_2 are used by the missions
const DOOR_X := 10.8                # the classroom door (every lab scene has it at this spot)
const DOOR_Z := 0.8
const AISLE_X := -2.5               # the aisle between the bench rows
const WALK_SPEED := 5.5             # world units per second (about 1.5 m/s)

const LOOKS := [
	{"shirt": Color(0.78, 0.25, 0.25), "pants": Color(0.2, 0.22, 0.3), "hair": Color(0.08, 0.06, 0.05), "skin": Color(0.86, 0.66, 0.5), "style": 0},
	{"shirt": Color(0.2, 0.55, 0.4), "pants": Color(0.25, 0.25, 0.28), "hair": Color(0.3, 0.18, 0.1), "skin": Color(0.7, 0.5, 0.36), "style": 1},
	{"shirt": Color(0.85, 0.7, 0.2), "pants": Color(0.18, 0.2, 0.32), "hair": Color(0.12, 0.1, 0.1), "skin": Color(0.92, 0.75, 0.6), "style": 0},
	{"shirt": Color(0.4, 0.3, 0.7), "pants": Color(0.3, 0.3, 0.34), "hair": Color(0.05, 0.05, 0.07), "skin": Color(0.62, 0.43, 0.3), "style": 1},
	{"shirt": Color(0.3, 0.6, 0.85), "pants": Color(0.22, 0.2, 0.2), "hair": Color(0.4, 0.28, 0.14), "skin": Color(0.88, 0.7, 0.55), "style": 0},
]
const ACTIVITIES := ["sit_type", "sit_clean", "sit_inspect", "sit_type", "sit_idle"]

var host: Node3D
var humanoid: LowPolyHumanoid
var activity: String = "sit_type"
var _prompt: Label3D
var _bubble: Label3D
var _bubble_time: float = 0.0
var _switch_in: float = 20.0
var _noise_in: float = 12.0
var _prop: Node3D
var _chatting: bool = false
var _walking: bool = false          # still on the way in from the door
var _wait: float = 0.0
var _path: Array[Vector3] = []
var _pc: Node3D
var _seat_yaw: float = 0.0
var _seat_pose: Vector3


## Seats `count` students at random bench PCs of the current room. Returns the students made.
## With `walk_in` they come through the door one after another and walk to their seat first.
static func spawn_group(host_node: Node3D, count: int, walk_in: bool = false) -> Array:
	var made: Array = []
	if DisplayServer.get_name() == "headless":
		return made
	var picks := BENCH_PCS.duplicate()
	picks.shuffle()
	for pc_index in picks:
		if made.size() >= count:
			break
		var pc := host_node.get_node_or_null("pc_%d" % pc_index) as Node3D
		if pc == null:
			continue
		var s := AmbientStudent.new()
		s.setup(host_node, pc, made.size(), walk_in)
		made.append(s)
	return made


func setup(host_node: Node3D, pc: Node3D, index: int, walk_in: bool = false) -> void:
	host = host_node
	name = "AmbientStudent_%d" % index
	host.add_child(self)
	var model := pc.get_node_or_null("DesignPCModel") as Node3D
	var center := pc.global_position
	# The bench rows run along z with the aisle in between (x = -2.5): students sit on the aisle side
	# of the bench and face the screen.
	var aisle_dir := 1.0 if center.x < -2.5 else -1.0         # from the PC towards the aisle
	var seat := Vector3(center.x + aisle_dir * SEAT_OFFSET, center.y, center.z)
	if model:
		seat.z = model.global_position.z
	_place_on_floor(seat)
	rotation.y = atan2(aisle_dir, 0.0)                         # facing the bench
	_build(index)
	_build_chair()
	_pc = pc
	_seat_yaw = rotation.y
	_seat_pose = humanoid.position
	if walk_in:
		_begin_walk_in(index)
	else:
		_sit_down()
	_switch_in = randf_range(15.0, 35.0)
	_noise_in = randf_range(8.0, 20.0)


## Starts outside the door, enters one after another, crosses to the aisle and walks to the seat.
func _begin_walk_in(index: int) -> void:
	var seat := global_position
	_path = [Vector3(DOOR_X - 1.5, seat.y, DOOR_Z), Vector3(AISLE_X, seat.y, DOOR_Z),
			Vector3(AISLE_X, seat.y, seat.z), seat]
	var start := Vector3(DOOR_X + 3.0, seat.y, DOOR_Z)
	# Random Quests: in through Entrance_to_Random_Quest (COC_Base), like the quest givers: a step into
	# the room, along the wall clear of the parts cabinet, then the same aisle as before.
	var entrance := host.find_child("Entrance_to_Random_Quest", true, false) as Node3D if Global.is_random_quest else null
	if entrance:
		var e := entrance.global_position
		var inside_x := e.x - RandomQuestManager.ENTRANCE_STEP_IN
		start = Vector3(e.x, seat.y, e.z)
		_path = [Vector3(inside_x, seat.y, e.z), Vector3(inside_x, seat.y, DOOR_Z), Vector3(AISLE_X, seat.y, DOOR_Z),
				Vector3(AISLE_X, seat.y, seat.z), seat]
	var chair := get_node_or_null("Chair")
	if chair:
		chair.reparent(host)             # the chair stays at the seat (before the student moves to the door)
	global_position = start
	humanoid.position = Vector3.ZERO
	_wait = index * 4.0 + randf_range(0.5, 2.0)
	visible = false
	_walking = true
	humanoid.anim_player.speed_scale = WALK_SPEED / (humanoid.body_height * 1.06)
	humanoid.anim_player.play(&"walk")


func _walk(delta: float) -> void:
	if _wait > 0.0:
		_wait -= delta
		return
	visible = true
	var to := _path[0] - global_position
	to.y = 0.0
	var step := WALK_SPEED * delta
	if to.length() <= step:
		global_position = _path[0]
		_path.remove_at(0)
		if _path.is_empty():
			_sit_down()
		return
	rotation.y = lerp_angle(rotation.y, atan2(-to.x, -to.z), minf(1.0, 10.0 * delta))
	global_position += to.normalized() * step


func _sit_down() -> void:
	_walking = false
	humanoid.anim_player.speed_scale = 1.0
	rotation.y = _seat_yaw
	humanoid.position = _seat_pose
	_build_collider()
	_power_on_screen(_pc)
	play_activity(ACTIVITIES[randi() % ACTIVITIES.size()])


## Someone is working at this PC, so its screen shows the desktop. The scene swaps the placeholder
## PC model for the "DesignPCModel" a moment after it loads, so wait for that one.
func _power_on_screen(pc: Node3D) -> void:
	var model: Node3D = null
	for i in 90:
		model = pc.get_node_or_null("DesignPCModel") as Node3D
		if model != null:
			break
		await get_tree().process_frame
		if not is_inside_tree():
			return
	if model == null:
		return
	var screen := model.find_child("Pantalla", true, false) as MeshInstance3D
	if screen == null:
		return
	var tex := load("res://assets/Screens/MAIN SCREEN.png") as Texture2D
	# Start from the model's own screen material (black while off) so the surface keeps its settings.
	var base := screen.get_active_material(0) as BaseMaterial3D
	var mat: BaseMaterial3D = base.duplicate() as BaseMaterial3D if base else StandardMaterial3D.new()
	mat.albedo_color = Color.WHITE
	mat.albedo_texture = tex
	mat.emission_enabled = true
	mat.emission = Color.WHITE
	mat.emission_texture = tex
	mat.emission_energy_multiplier = 0.9
	screen.set_surface_override_material(0, mat)


func _place_on_floor(seat: Vector3) -> void:
	var space := host.get_world_3d().direct_space_state
	# Start just above the bench top (the ceiling is far higher), so the first hit is the floor.
	var ray := PhysicsRayQueryParameters3D.create(seat + Vector3.UP * 0.5, seat + Vector3.DOWN * 14.0)
	var hit := space.intersect_ray(ray)
	global_position = hit["position"] if not hit.is_empty() else Vector3(seat.x, seat.y - 4.0, seat.z)


func _build(index: int) -> void:
	var look: Dictionary = LOOKS[(index + randi()) % LOOKS.size()]
	humanoid = LowPolyHumanoid.new()
	humanoid.body_height = HEIGHT
	humanoid.shirt_color = look["shirt"]
	humanoid.pants_color = look["pants"]
	humanoid.hair_color = look["hair"]
	humanoid.skin_color = look["skin"]
	humanoid.hair_style = LowPolyHumanoid.HairStyle.SHORT if int(look["style"]) == 0 else LowPolyHumanoid.HairStyle.BOB
	humanoid.build = randf_range(0.85, 1.0)
	humanoid.model_glb = LowPolyHumanoid.STUDENT_MODELS[(index + randi()) % LowPolyHumanoid.STUDENT_MODELS.size()]
	add_child(humanoid)
	# The hips drop to the seat; the humanoid's own scale maps its units to the room's.
	humanoid.position = Vector3(0, 0, 0.35)       # slightly forward of the chair back

	_prompt = Label3D.new()
	_prompt.text = preload("res://Scripts/ui/InputPrompts.gd").adapt("[E] Talk")     # phones: "Talk"
	_prompt.font_size = 56
	_prompt.pixel_size = 0.008
	_prompt.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_prompt.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_prompt.outline_size = 10
	_prompt.modulate = Color(0.5, 0.95, 1.0, 1.0)
	_prompt.position = Vector3(0, HEIGHT * 0.7 + 0.5, 0)
	_prompt.visible = false
	add_child(_prompt)

	_bubble = Label3D.new()
	_bubble.font_size = 44
	_bubble.pixel_size = 0.0075
	_bubble.width = 520.0
	_bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_bubble.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_bubble.outline_size = 12
	_bubble.modulate = Color(1, 1, 1, 1)
	_bubble.position = Vector3(0, HEIGHT * 0.7 + 1.5, 0)
	_bubble.visible = false
	add_child(_bubble)


## The same chair model as the workstation chair (assets/chair.glb), at the same scale and with
## no Area3D, so it can never be sat on or interacted with.
func _build_chair() -> void:
	var scene := load(CHAIR_MODEL) as PackedScene
	if scene == null:
		return
	var chair := scene.instantiate() as Node3D
	chair.name = "Chair"
	add_child(chair)
	var box := _local_aabb(chair)
	var k := CHAIR_SCALE
	chair.scale = Vector3.ONE * k
	var c := box.get_center()
	# Feet on the floor, centred under the student, a little behind the hips.
	chair.position = Vector3(-c.x * k, -box.position.y * k, -c.z * k + CHAIR_BACK_SHIFT)
	# The seat is the top of the chair: sit the student on it.
	if humanoid:
		humanoid.position.y = box.size.y * k - 1.67


func _local_aabb(root_node: Node3D) -> AABB:
	var inv := root_node.global_transform.affine_inverse()
	var out := AABB()
	var first := true
	for m in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var bb: AABB = inv * mi.global_transform * mi.get_aabb()
		out = bb if first else out.merge(bb)
		first = false
	return out


func _build_collider() -> void:
	var body := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.6, HEIGHT * 0.8, 1.9)
	col.shape = box
	col.position = Vector3(0, HEIGHT * 0.4, 0.5)
	body.add_child(col)
	add_child(body)


func play_activity(name_: String) -> void:
	activity = name_
	if humanoid == null or humanoid.anim_player == null:
		return
	humanoid.anim_player.play(StringName(name_))
	_set_prop(name_)


## The thing in their hands: a cloth when cleaning, a small green board when inspecting.
func _set_prop(name_: String) -> void:
	if _prop and is_instance_valid(_prop):
		_prop.queue_free()
		_prop = null
	var socket: Node3D = null
	if name_ == "sit_clean":
		socket = humanoid.socket_r
		_prop = _prop_box(Vector3(0.22, 0.03, 0.18), Color(0.95, 0.95, 0.9))
	elif name_ == "sit_inspect":
		socket = humanoid.socket_r
		_prop = _prop_box(Vector3(0.28, 0.02, 0.1), Color(0.1, 0.55, 0.25))
	if socket and _prop:
		socket.add_child(_prop)


func _prop_box(size: Vector3, color: Color) -> Node3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	bm.material = mat
	m.mesh = bm
	return m


func _process(delta: float) -> void:
	if humanoid == null or host == null:
		return
	if _walking:
		_walk(delta)
		return
	var looking := _player_looking_at_me() and not _chatting
	_prompt.visible = looking
	if _bubble_time > 0.0:
		_bubble_time -= delta
		if _player_distance() > TALK_RANGE * 2.0:
			_bubble_time = 0.0                # the player walked away: the chat stops
		if _bubble_time <= 0.0:
			_bubble.visible = false
			_chatting = false
			play_activity(activity if activity != "sit_talk" else "sit_type")
	_switch_in -= delta
	if _switch_in <= 0.0 and not _chatting:
		_switch_in = randf_range(18.0, 40.0)
		play_activity(ACTIVITIES[randi() % ACTIVITIES.size()])
	_noise_in -= delta
	if _noise_in <= 0.0:
		_noise_in = randf_range(10.0, 28.0)
		if _player_distance() < 22.0:
			GameAudio.play(["keys", "cough", "chair", "voice_mid"][randi() % 4], -24.0, randf_range(0.95, 1.1))


func _input(event: InputEvent) -> void:      # before the host (its _input also takes Interact)
	if humanoid == null or _walking or not event.is_action_pressed("interact") or event.is_echo():
		return
	if get_tree().paused or host.get("is_assembly_mode") == true or host.get("is_crimping_mode") == true:
		return
	if not _player_looking_at_me():
		return
	chat()
	get_viewport().set_input_as_handled()


func chat() -> void:
	_chatting = true
	humanoid.anim_player.play(&"sit_talk")
	if _prop and is_instance_valid(_prop):
		_prop.visible = false
	_bubble.text = NpcChatter.random_line()
	_bubble.visible = true
	_bubble_time = clampf(2.0 + _bubble.text.length() * 0.06, 4.0, 9.0)
	GameAudio.voice("student")
	if _prop and is_instance_valid(_prop):
		_prop.visible = true


func _player_distance() -> float:
	var cam := host.get("player_camera") as Camera3D
	return global_position.distance_to(cam.global_position) if cam else INF


func _player_looking_at_me() -> bool:
	var cam := host.get("player_camera") as Camera3D
	if cam == null:
		return false
	var head := global_position + Vector3.UP * (HEIGHT * 0.65)
	var to := head - cam.global_position
	if to.length() > TALK_RANGE:
		return false
	return (-cam.global_transform.basis.z).dot(to.normalized()) > 0.93
