# Scripts/npc/states/NPCTalkState.gd
# Faces the player and plays the NPC's dialogue lines through the existing
# tutorial teacher dialogue UI. Interact / click / tap advances; after the
# last line the NPC resumes its idle -> patrol loop.
extends NPCState
class_name NPCTalkState

var _ui: CanvasLayer
var _lines: Array[String] = []
var _line_index: int = 0
var _listener: Node3D


func enter(msg: Dictionary = {}) -> void:
	npc.stop()
	_listener = msg.get("listener", null) as Node3D
	_lines = npc.dialogue_lines.duplicate()
	_line_index = 0
	npc.play_talk()
	if _lines.is_empty() or npc.teacher_ui_scene == null:
		transition_to(&"idle")
		return
	_ui = npc.teacher_ui_scene.instantiate() as CanvasLayer
	npc.get_tree().root.add_child(_ui)
	_ui.dialogue_advanced.connect(_show_next_line)
	var name_label := _ui.get_node_or_null("Control/DialogueBox/Margin/VBox/NameLabel") as Label
	if name_label:
		name_label.text = npc.npc_name
	_show_next_line()
	npc.talk_started.emit(_listener)


func exit() -> void:
	if is_instance_valid(_ui):
		_ui.show_ui(false)
		var ui := _ui
		# Let the fade-out tween finish before freeing the layer.
		npc.get_tree().create_timer(0.4).timeout.connect(func(): if is_instance_valid(ui): ui.queue_free())
	_ui = null
	npc.talk_finished.emit()


func physics_update(delta: float) -> void:
	npc.move_along(Vector3.ZERO, delta)
	if is_instance_valid(_listener):
		npc.face_point(_listener.global_position, delta)


func _unhandled_input(event: InputEvent) -> void:
	if not machine.is_in(&"talk") or not is_instance_valid(_ui):
		return
	var advance := event.is_action_pressed("interact")
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		advance = advance or (mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT)
	elif event is InputEventScreenTouch:
		advance = advance or (event as InputEventScreenTouch).pressed
	if advance:
		_ui.advance()
		get_viewport().set_input_as_handled()


func _show_next_line() -> void:
	if _line_index >= _lines.size():
		transition_to(&"idle")
		return
	var pose := "hello" if _line_index == 0 else "default"
	_ui.display_message(_lines[_line_index], pose)
	_line_index += 1
	npc.play_talk()
