extends HBoxContainer

func _can_drop_data(at_position, data):
	return data is TextureRect and data.has_method("_get_drag_data")

func _drop_data(at_position, data):
	var wire = data as Control
	wire.get_parent().remove_child(wire)
	add_child(wire)
