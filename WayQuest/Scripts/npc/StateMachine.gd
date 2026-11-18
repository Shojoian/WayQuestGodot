# Scripts/npc/StateMachine.gd
# Lightweight finite state machine. Every child that extends NPCState is a state.
extends Node
class_name NPCStateMachine

signal state_changed(old_state: StringName, new_state: StringName)

@export var initial_state: StringName = &"idle"

var current: NPCState
var current_name: StringName = &""
var _states: Dictionary = {}


func setup(owner_npc: NPC) -> void:
	for child in get_children():
		if child is NPCState:
			var state := child as NPCState
			state.npc = owner_npc
			state.machine = self
			_states[StringName(state.name.to_lower())] = state
	transition_to(initial_state)


func _physics_process(delta: float) -> void:
	if current:
		current.physics_update(delta)


func transition_to(state_name: StringName, msg: Dictionary = {}) -> void:
	var key := StringName(String(state_name).to_lower())
	if not _states.has(key):
		push_warning("NPCStateMachine: unknown state '%s'" % state_name)
		return
	var old := current_name
	if current:
		current.exit()
	current = _states[key]
	current_name = key
	current.enter(msg)
	state_changed.emit(old, key)


func is_in(state_name: StringName) -> bool:
	return current_name == StringName(String(state_name).to_lower())
