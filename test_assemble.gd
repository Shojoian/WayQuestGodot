extends SceneTree

func _init():
	var scene = load("res://scenes/pc_assembly.tscn")
	if not scene:
		print("ERROR: Scene pc_assembly.tscn not found.")
		quit(1)
		return
	
	var inst = scene.instantiate()
	root.add_child(inst)
	print("Scene loaded.")
	
	# Simulate view CPU pressed
	inst._on_view_cpu_pressed()
	print("View CPU pressed.")
	
	# Verify that parts_list_container has children
	var container = inst.parts_list_container
	if not container:
		print("ERROR: parts_list_container is null.")
		quit(1)
		return
		
	print("Parts list container parent visible: ", container.get_parent().visible)
	print("Number of children in parts list: ", container.get_child_count())
	
	# List all child buttons
	for i in range(container.get_child_count()):
		var btn = container.get_child(i) as Button
		print("Button %d: '%s' | Disabled: %s" % [i, btn.text, btn.disabled])
		
	# Try to press the first enabled button
	var pressed_any = false
	for i in range(container.get_child_count()):
		var btn = container.get_child(i) as Button
		if not btn.disabled:
			print("Pressing button: ", btn.text)
			btn.pressed.emit()
			pressed_any = true
			break
			
	if pressed_any:
		print("After pressing, assembled parts: ", inst.assembled_parts)
		# Print button states again
		for i in range(container.get_child_count()):
			var btn = container.get_child(i) as Button
			print("Button %d: '%s' | Disabled: %s" % [i, btn.text, btn.disabled])
	else:
		print("No active button to press.")
		
	quit(0)
