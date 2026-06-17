extends SceneTree

func _init() -> void:
	var glb_path = "res://assets/PC_COMPONENTS MODELS/MOTHERBOARD.glb"
	var scene = load(glb_path)
	var inst = scene.instantiate()
	var comp_8 = inst.find_child("Componentes_8", true, false) as MeshInstance3D
	var orig_mesh = comp_8.mesh as ArrayMesh
	var arrays = orig_mesh.surface_get_arrays(0)
	var vertices = arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array
	var indices = arrays[Mesh.ARRAY_INDEX] as PackedInt32Array
	
	var num_vertices = vertices.size()
	var parent_arr = []
	parent_arr.resize(num_vertices)
	for i in range(num_vertices):
		parent_arr[i] = i
		
	var find = func(i: int, f_self) -> int:
		var p = parent_arr[i]
		if p == i:
			return i
		var root = f_self.call(p, f_self)
		parent_arr[i] = root
		return root
		
	var union = func(i: int, j: int, f_find, f_self) -> void:
		var root_i = f_find.call(i, f_find)
		var root_j = f_find.call(j, f_find)
		if root_i != root_j:
			parent_arr[root_i] = root_j
			
	for i in range(0, indices.size(), 3):
		var v0 = indices[i]
		var v1 = indices[i+1]
		var v2 = indices[i+2]
		union.call(v0, v1, find, find)
		union.call(v1, v2, find, find)
		
	var islands = {}
	for i in range(num_vertices):
		var root = find.call(i, find)
		if not islands.has(root):
			islands[root] = []
		islands[root].append(i)
		
	var island_list = []
	for root in islands:
		var vert_indices = islands[root]
		if vert_indices.size() < 50:
			continue
		var min_v = Vector3(99999, 99999, 99999)
		var max_v = Vector3(-99999, -99999, -99999)
		for idx in vert_indices:
			var v = vertices[idx]
			min_v.x = min(min_v.x, v.x)
			min_v.y = min(min_v.y, v.y)
			min_v.z = min(min_v.z, v.z)
			max_v.x = max(max_v.x, v.x)
			max_v.y = max(max_v.y, v.y)
			max_v.z = max(max_v.z, v.z)
		var center = (min_v + max_v) / 2.0
		island_list.append({
			"root": root,
			"size": vert_indices.size(),
			"min": min_v,
			"max": max_v,
			"center": center
		})
		
	island_list.sort_custom(func(a, b): return a["center"].y < b["center"].y)
	
	var file = FileAccess.open("d:/Projects/WayQuestGodot/islands_info.txt", FileAccess.WRITE)
	if file:
		file.store_line("Found %d large islands:" % island_list.size())
		for idx in range(island_list.size()):
			var island = island_list[idx]
			file.store_line("Island %d: size=%d center=%s min_y=%f max_y=%f min_z=%f max_z=%f" % [idx, island["size"], str(island["center"]), island["min"].y, island["max"].y, island["min"].z, island["max"].z])
		file.close()
		
	quit(0)
