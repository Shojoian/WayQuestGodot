# Scripts/npc/NPC.gd
# Base NPC: CharacterBody3D + NavigationAgent3D + a small FSM (Idle / Patrol / Talk)
# and an AnimationTree that blends idle <-> walk from the body's velocity.
#
# Models: put your rigged model under `Model`. If it contains an AnimationPlayer with
# clips named "idle", "walk" (and optionally "talk"), those are used. Otherwise a
# low-poly procedural humanoid with generated clips is built so the NPC works out of the box.
#
# Interaction contract (shared with FPPlayer): the NPC is in group "interactable"
# and implements interact(by: Node3D) and get_interact_prompt().
extends CharacterBody3D
class_name NPC

signal talk_started(listener: Node3D)
signal talk_finished

@export var npc_name: String = "Villager"
## Named look from LowPolyHumanoid.apply_preset: "" (use the colours below) or "sophie"
## (the tutorial instructor).
@export var character_preset: StringName = &""
@export_group("Movement")
@export var move_speed: float = 1.8
@export var acceleration: float = 8.0
@export var turn_speed: float = 8.0
@export var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
@export_group("Behaviour")
@export var patrol_points: Array[NodePath] = []
@export var idle_time_range: Vector2 = Vector2(2.0, 4.0)
@export var dialogue_lines: Array[String] = ["Hello there!", "Nice day for a walk, isn't it?"]
@export var teacher_ui_scene: PackedScene = preload("res://scenes/tutorial_teacher_ui.tscn")
@export_group("Placeholder look")
@export var body_color: Color = Color(0.25, 0.55, 0.85)
@export var skin_color: Color = Color(0.9, 0.72, 0.58)
@export var pants_color: Color = Color(0.2, 0.22, 0.3)
@export var hair_color: Color = Color(0.2, 0.14, 0.1)

@onready var nav: NavigationAgent3D = $NavigationAgent3D
@onready var state_machine: NPCStateMachine = $StateMachine
@onready var model: Node3D = $Model
@onready var interact_area: Area3D = $InteractArea

var anim_player: AnimationPlayer
## Set when the built-in low-poly body is used (null if you supplied your own model).
var humanoid: LowPolyHumanoid
var anim_tree: AnimationTree

var _patrol_index: int = -1
var _locomotion_blend: float = 0.0


func _ready() -> void:
	add_to_group("interactable")
	anim_player = _find_anim_player(model)
	if anim_player == null:
		anim_player = _build_placeholder()
	_build_animation_tree()
	state_machine.setup(self)


func _physics_process(delta: float) -> void:
	# Idle <-> walk blend follows horizontal speed (0 = standing, 1 = full walk speed).
	var speed_ratio := Vector2(velocity.x, velocity.z).length() / move_speed if move_speed > 0.0 else 0.0
	_locomotion_blend = lerpf(_locomotion_blend, clampf(speed_ratio, 0.0, 1.0), clampf(delta * 8.0, 0.0, 1.0))
	if anim_tree:
		anim_tree.set("parameters/locomotion/blend_position", _locomotion_blend)


# ── Interaction contract ────────────────────────────────────────────────────

func get_interact_prompt() -> String:
	return "Talk to %s" % npc_name


func interact(by: Node3D) -> void:
	if state_machine.is_in(&"talk"):
		return
	state_machine.transition_to(&"talk", {"listener": by})


# ── Helpers used by states ──────────────────────────────────────────────────

func has_patrol_points() -> bool:
	for path in patrol_points:
		if get_node_or_null(path) is Node3D:
			return true
	return false


func next_patrol_point() -> Node3D:
	var count := patrol_points.size()
	for i in count:
		_patrol_index = (_patrol_index + 1) % count
		var node := get_node_or_null(patrol_points[_patrol_index]) as Node3D
		if node:
			return node
	return null


## Moves along `dir` (world space, y ignored, length 0..1) and turns to face it.
func move_along(dir: Vector3, delta: float) -> void:
	dir.y = 0.0
	var target := dir.normalized() * move_speed if dir.length() > 0.001 else Vector3.ZERO
	var horizontal := Vector3(velocity.x, 0.0, velocity.z).lerp(target, clampf(delta * acceleration, 0.0, 1.0))
	velocity.x = horizontal.x
	velocity.z = horizontal.z
	if not is_on_floor():
		velocity.y -= gravity * delta
	else:
		velocity.y = 0.0
	if dir.length() > 0.001:
		face_point(global_position + dir, delta)
	move_and_slide()


func face_point(point: Vector3, delta: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length() < 0.01:
		return
	# Forward is -Z, so yaw = atan2(-x, -z).
	var target_yaw := atan2(-to.x, -to.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(delta * turn_speed, 0.0, 1.0))


func stop() -> void:
	velocity.x = 0.0
	velocity.z = 0.0


func play_talk() -> void:
	if anim_tree:
		anim_tree.set("parameters/talk/request", AnimationNodeOneShot.ONE_SHOT_REQUEST_FIRE)


# ── Animation setup ─────────────────────────────────────────────────────────

func _build_animation_tree() -> void:
	var tree := AnimationNodeBlendTree.new()

	var locomotion := AnimationNodeBlendSpace1D.new()
	locomotion.min_space = 0.0
	locomotion.max_space = 1.0
	var idle_node := AnimationNodeAnimation.new()
	idle_node.animation = &"idle"
	var walk_node := AnimationNodeAnimation.new()
	walk_node.animation = &"walk"
	locomotion.add_blend_point(idle_node, 0.0)
	locomotion.add_blend_point(walk_node, 1.0)
	tree.add_node(&"locomotion", locomotion)

	var final_node: StringName = &"locomotion"
	if anim_player.has_animation(&"talk"):
		var talk_clip := AnimationNodeAnimation.new()
		talk_clip.animation = &"talk"
		tree.add_node(&"talk_clip", talk_clip)
		var shot := AnimationNodeOneShot.new()
		shot.fadein_time = 0.15
		shot.fadeout_time = 0.2
		tree.add_node(&"talk", shot)
		tree.connect_node(&"talk", 0, &"locomotion")
		tree.connect_node(&"talk", 1, &"talk_clip")
		final_node = &"talk"
	tree.connect_node(&"output", 0, final_node)

	anim_tree = AnimationTree.new()
	anim_tree.name = "AnimationTree"
	add_child(anim_tree)
	anim_tree.tree_root = tree
	anim_tree.anim_player = anim_tree.get_path_to(anim_player)
	anim_tree.active = true


func _find_anim_player(root: Node) -> AnimationPlayer:
	var found := root.find_children("*", "AnimationPlayer", true, false)
	return found[0] as AnimationPlayer if not found.is_empty() else null


func _build_placeholder() -> AnimationPlayer:
	# Low-poly procedural humanoid with idle / walk / talk clips and hand sockets.
	humanoid = LowPolyHumanoid.new()
	humanoid.name = "Humanoid"
	humanoid.shirt_color = body_color
	humanoid.skin_color = skin_color
	humanoid.pants_color = pants_color
	humanoid.hair_color = hair_color
	if character_preset != &"":
		humanoid.apply_preset(character_preset)
	model.add_child(humanoid)
	return humanoid.anim_player
