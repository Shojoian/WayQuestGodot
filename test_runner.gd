# test_runner.gd
extends Node

func _ready() -> void:
	print("--- Running 3D Snapping & Dependency System Tests ---")
	var scene = load("res://scenes/pc_assembly.tscn")
	if not scene:
		print("ERROR: Scene pc_assembly.tscn not found.")
		get_tree().quit(1)
		return
	
	var inst = scene.instantiate()
	add_child(inst)
	print("Scene loaded in tree.")
	if not inst.is_node_ready():
		await inst.ready
	print("Scene is now ready.")
	
	# Simulate entering View CPU mode
	inst._on_view_cpu_pressed()
	print("Simulated 'View CPU' transition.")
	
	# Retrieve spawned nodes
	var draggable_motherboard = inst.get_node_or_null("Draggable_Motherboard")
	var draggable_cpu = inst.get_node_or_null("Draggable_CPU")
	
	if not draggable_motherboard or not draggable_cpu:
		print("ERROR: Draggable component nodes not found in scene tree.")
		get_tree().quit(1)
		return
	
	var motherboard_parent = inst.parts_map["Motherboard"].get_parent()
	var snap_zone_motherboard = motherboard_parent.get_node_or_null("SnapZone_Motherboard")
	if not snap_zone_motherboard:
		snap_zone_motherboard = inst.get_node_or_null("SnapZone_Motherboard")
	
	var cpu_parent = inst.parts_map["CPU"].get_parent()
	var snap_zone_cpu = cpu_parent.get_node_or_null("SnapZone_CPU")
	if not snap_zone_cpu:
		snap_zone_cpu = inst.get_node_or_null("SnapZone_CPU")
	
	if not snap_zone_motherboard or not snap_zone_cpu:
		print("ERROR: SnapZone nodes not found in scene tree.")
		get_tree().quit(1)
		return
		
	print("Found draggable components and snap zones.")

	# Access the state manager
	var asm = get_node_or_null("/root/AssemblyStateManager")
	if not asm:
		print("ERROR: AssemblyStateManager Autoload not found under root.")
		get_tree().quit(1)
		return

	# Test 1: Verify CPU snapping fails because Motherboard is not installed yet
	print("\n[TEST 1] Snapping CPU without Motherboard...")
	var cpu_snap_initial = snap_zone_cpu.try_snap_component(draggable_cpu)
	if cpu_snap_initial:
		print("ERROR: CPU snapped despite unsatisfied dependency (Motherboard missing)!")
		get_tree().quit(1)
		return
	print("SUCCESS: CPU snap failed correctly due to missing dependency.")

	# Test 2: Snap Motherboard
	print("\n[TEST 2] Snapping Motherboard...")
	var mb_snap = snap_zone_motherboard.try_snap_component(draggable_motherboard)
	if not mb_snap:
		print("ERROR: Motherboard failed to snap!")
		get_tree().quit(1)
		return
	print("SUCCESS: Motherboard snapped successfully.")
	
	# Verify state manager registration
	if not asm.call("is_part_installed", "Motherboard"):
		print("ERROR: Motherboard was not registered in AssemblyStateManager!")
		get_tree().quit(1)
		return
	print("SUCCESS: Motherboard registered in AssemblyStateManager.")

	# Test 3: Snap CPU now that Motherboard is installed
	print("\n[TEST 3] Snapping CPU after Motherboard installation...")
	var cpu_snap_secondary = snap_zone_cpu.try_snap_component(draggable_cpu)
	if not cpu_snap_secondary:
		print("ERROR: CPU failed to snap even though its dependency (Motherboard) is installed!")
		get_tree().quit(1)
		return
	print("SUCCESS: CPU snapped successfully after dependency satisfied.")

	# Verify state manager registration
	if not asm.call("is_part_installed", "CPU"):
		print("ERROR: CPU was not registered in AssemblyStateManager!")
		get_tree().quit(1)
		return
	print("SUCCESS: CPU registered in AssemblyStateManager.")

	print("\n--- All 3D PC Snapping & Dependency Tests Passed! ---")
	get_tree().quit(0)

func _dump_meshes(node: Node, indent: String) -> void:
	if node is MeshInstance3D:
		print(indent, node.name, " pos: ", node.position, " global_pos: ", node.global_position)
	for child in node.get_children():
		_dump_meshes(child, indent + "  ")
