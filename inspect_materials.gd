extends SceneTree

func _init() -> void:
	print("--- Inspecting Motherboard Materials ---")
	var glb_path = "res://assets/PC_COMPONENTS MODELS/MOTHERBOARD.glb"
	var scene = load(glb_path)
	if not scene:
		printerr("Failed to load MOTHERBOARD.glb")
		quit(1)
		return
		
	var inst = scene.instantiate()
	var parent = inst.find_child("Componentes", true, false)
	if not parent:
		printerr("Failed to find 'Componentes' node")
		quit(1)
		return
		
	for child in parent.get_children():
		if child is MeshInstance3D:
			var mat = child.get_active_material(0)
			var mat_name = mat.resource_name if mat else "None"
			print("%s: material='%s', vertices=%d" % [child.name, mat_name, child.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX].size() if child.mesh else 0])
			
	quit(0)
