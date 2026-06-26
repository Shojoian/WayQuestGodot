# test_mainmenu_labels.gd
extends Node

func _ready() -> void:
	print("--- Running main menu label layout test ---")
	
	# Retrieve Global node dynamically to avoid compile-time identifier issue
	var global_node = get_node_or_null("/root/Global")
	if not global_node:
		printerr("ERROR: Global autoload node not found under root.")
		get_tree().quit(1)
		return
		
	# Set up mock login state
	global_node.auth_token = "mock_token"
	global_node.logged_in_user_id = 42
	global_node.logged_in_full_name = "Adrian Tamayo"
	global_node.logged_in_grade_level = "Grade 11"
	global_node.logged_in_section = "ICT"
	
	var scene = load("res://scenes/mainmenu.tscn")
	if not scene:
		printerr("ERROR: Scene mainmenu.tscn not found.")
		get_tree().quit(1)
		return
		
	var inst = scene.instantiate()
	get_tree().root.add_child(inst)
	
	if not inst.is_node_ready():
		await inst.ready
		
	# Find UserProfileCard
	var profile_card = inst.get_node_or_null("UserProfileCard")
	if not profile_card:
		printerr("ERROR: UserProfileCard not found in main menu scene.")
		get_tree().quit(1)
		return
		
	print("UserProfileCard found successfully.")
	
	# Find name label
	var root_hbox = profile_card.get_child(0)
	if not root_hbox or not root_hbox is HBoxContainer:
		printerr("ERROR: root_hbox not found or invalid type.")
		get_tree().quit(1)
		return
		
	var hbox = root_hbox.get_child(1) # collapse_btn is index 0, hbox is index 1
	if not hbox or not hbox is HBoxContainer:
		printerr("ERROR: hbox not found or invalid type.")
		get_tree().quit(1)
		return
		
	var vbox = hbox.get_child(1) # avatar is index 0, vbox is index 1
	if not vbox or not vbox is VBoxContainer:
		printerr("ERROR: vbox not found or invalid type.")
		get_tree().quit(1)
		return
		
	var name_lbl = vbox.get_child(0)
	var class_lbl = vbox.get_child(1)
	
	if not name_lbl or not name_lbl is Label:
		printerr("ERROR: name_lbl not found or invalid type.")
		get_tree().quit(1)
		return
		
	if not class_lbl or not class_lbl is Label:
		printerr("ERROR: class_lbl not found or invalid type.")
		get_tree().quit(1)
		return
		
	print("Found name_lbl and class_lbl successfully.")
	print("name_lbl text: ", name_lbl.text)
	print("name_lbl size_flags_horizontal: ", name_lbl.size_flags_horizontal)
	print("name_lbl text_overrun_behavior: ", name_lbl.text_overrun_behavior)
	print("class_lbl text: ", class_lbl.text)
	print("class_lbl size_flags_horizontal: ", class_lbl.size_flags_horizontal)
	print("class_lbl text_overrun_behavior: ", class_lbl.text_overrun_behavior)
	
	# Verify size flags and overrun behavior
	if name_lbl.size_flags_horizontal != Control.SIZE_EXPAND_FILL:
		printerr("ERROR: name_lbl.size_flags_horizontal is not SIZE_EXPAND_FILL")
		get_tree().quit(1)
		return
		
	if name_lbl.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
		printerr("ERROR: name_lbl.text_overrun_behavior is not OVERRUN_TRIM_ELLIPSIS")
		get_tree().quit(1)
		return
		
	if class_lbl.size_flags_horizontal != Control.SIZE_EXPAND_FILL:
		printerr("ERROR: class_lbl.size_flags_horizontal is not SIZE_EXPAND_FILL")
		get_tree().quit(1)
		return
		
	if class_lbl.text_overrun_behavior != TextServer.OVERRUN_TRIM_ELLIPSIS:
		printerr("ERROR: class_lbl.text_overrun_behavior is not OVERRUN_TRIM_ELLIPSIS")
		get_tree().quit(1)
		return
		
	print("SUCCESS: All label properties are correctly configured for overrun/truncation!")
	get_tree().quit(0)
