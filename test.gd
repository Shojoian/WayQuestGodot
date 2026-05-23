extends SceneTree

func _init():
	print("--- Printing schoolroom1_chartables.glb Full Tree ---")
	var glb = load("res://assets/Classroom/schoolroom1_chartables.glb")
	if glb:
		var inst = glb.instantiate()
		print_tree(inst, 0)
	else:
		print("ERROR: res://assets/Classroom/schoolroom1_chartables.glb not found")
	quit(0)

func print_tree(node: Node, depth: int):
	var indent = ""
	for i in range(depth):
		indent += "  "
	print(indent, node.name, " (", node.get_class(), ")")
	for child in node.get_children():
		print_tree(child, depth + 1)
