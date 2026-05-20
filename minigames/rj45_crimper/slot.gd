extends Control

var current_wire: Node = null

func has_wire() -> bool:
	return current_wire != null
	
func assign_wire(wire: Node):
	current_wire = wire
	wire.current_slot = self

func remove_wire():
	current_wire = null
