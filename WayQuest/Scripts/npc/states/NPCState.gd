# Scripts/npc/states/NPCState.gd
# Base class for NPC states. Add a subclass as a child of the NPC's StateMachine
# node; its node name (case-insensitive) is the key used by transition_to().
extends Node
class_name NPCState

var npc: NPC
var machine: NPCStateMachine


## Called when the state becomes active. `msg` carries optional data from the sender.
func enter(_msg: Dictionary = {}) -> void:
	pass


## Called right before another state takes over.
func exit() -> void:
	pass


## Called every physics frame while this state is active.
func physics_update(_delta: float) -> void:
	pass


func transition_to(state_name: StringName, msg: Dictionary = {}) -> void:
	machine.transition_to(state_name, msg)
