# Scripts/tools/HandHoldsRunner.gd
# In a COC mission: puts what the hand holds where it was saved with scenes/tools/HandPlacement.tscn.
# Runs after the mission's own hold code. It does nothing for an item with no saved placement.
extends Node

var _host: Node = null


func setup(host: Node) -> void:
	_host = host
	name = "HandHoldsRunner"
	process_priority = 300


func _process(_delta: float) -> void:
	if HandHolds.data().items.is_empty():
		return
	var held := HandHolds.find_held(_host)
	if not held.is_empty() and held[1] != null:
		HandHolds.place_node(_host, held[0], held[1])
