@tool
extends EditorScenePostImport

func _post_import(scene):
	_add_collisions(scene)
	return scene

func _add_collisions(node: Node):
	if node is MeshInstance3D:
		# This creates a perfect static trimesh collider for the mesh
		node.create_trimesh_collision()
		
	for child in node.get_children():
		_add_collisions(child)
