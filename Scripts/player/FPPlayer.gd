# Scripts/player/FPPlayer.gd
# Standalone first-person player for new levels / the NPC demo. It wires the same
# reusable pieces pc_assembly.gd uses: FirstPersonController, ViewmodelArms and
# TouchControls. Input comes only from InputMap actions, so desktop and touch behave
# identically.
#
# Interaction contract: look at a node in group "interactable" within InteractRay range
# and press `interact`; the node's interact(by) is called. If it also has
# get_interact_prompt() the text is shown on screen.
extends CharacterBody3D
class_name FPPlayer

const TOUCH_CONTROLS_SCENE := preload("res://scenes/player/touch_controls.tscn")

@export var mouse_sensitivity: float = 0.0025
## Show on-screen touch controls even on desktop (for testing).
@export var force_touch_controls: bool = false

@onready var camera: Camera3D = $Camera3D
@onready var interact_ray: RayCast3D = $Camera3D/InteractRay
@onready var controller: FirstPersonController = $FPController
@onready var arms: ViewmodelArms = $ViewmodelArms
@onready var prompt_label: Label = $HUD/Prompt

var touch: TouchControls
var _target: Node


func _ready() -> void:
	controller.body = self
	controller.camera = camera
	arms.setup(camera, controller)
	if _wants_touch_controls():
		touch = TOUCH_CONTROLS_SCENE.instantiate() as TouchControls
		add_child(touch)
		touch.sprint_toggled.connect(func(on: bool): controller.sprint_latched = on)
		touch.show_button("stand_up", false)
		touch.show_button("place_part", false)
		touch.show_button("interact", false)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _physics_process(delta: float) -> void:
	controller.physics_step(delta)
	_update_target()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		controller.apply_look((event as InputEventMouseMotion).relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE and touch == null:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel") and touch == null:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed("interact") and is_instance_valid(_target):
		_target.call("interact", self)
		# Stop here so a dialogue that just opened doesn't also receive this same press.
		get_viewport().set_input_as_handled()


func _wants_touch_controls() -> bool:
	return force_touch_controls or OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()


func _update_target() -> void:
	var hit: Node = null
	if interact_ray.is_colliding():
		var collider := interact_ray.get_collider() as Node
		if collider and collider.is_in_group("interactable") and collider.has_method("interact"):
			hit = collider
	_target = hit
	if hit:
		prompt_label.text = ("[E]  " if touch == null else "") + (String(hit.call("get_interact_prompt")) if hit.has_method("get_interact_prompt") else "Interact")
	prompt_label.visible = hit != null
	if touch:
		touch.show_button("interact", hit != null)
