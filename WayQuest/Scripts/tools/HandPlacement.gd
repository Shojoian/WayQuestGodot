# Scripts/tools/HandPlacement.gd
# scenes/tools/HandPlacement.tscn: press F6 on it. It starts Free Build with the placement panel on top,
# so items are edited in the real hand, in the real room, while the game plays.
extends Node

const PANEL := preload("res://Scripts/tools/HandPlacementPanel.gd")
const ROOM := "res://scenes/COC_1/COC_Base.tscn"


func _ready() -> void:
	Global.reset_mode_states()
	Global.is_simulator_mode = false
	Global.is_tutorial_mode = false
	Global.practice_mode = false
	Global.is_free_build = true
	Global.is_random_quest = false
	get_tree().root.add_child.call_deferred(PANEL.new())
	get_tree().change_scene_to_file.call_deferred(ROOM)
