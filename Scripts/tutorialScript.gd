# Scripts/tutorialScript.gd
# Dedicated script file for tutorial.tscn
extends "res://Scripts/tutorial.gd"

# --- Exclusive Tutorial Scene Helper & Interaction Methods ---

func _handle_server_room_click() -> bool:
	if hovered_server_button == "":
		return false
		
	match hovered_server_button:
		"POWER_BUTTON_UPS_Main":
			_toggle_ups_main()
			return true
		"POWER_BUTTON_MAIN_PC":
			_press_power_button()
			return true
		"USB_DESK":
			_pickup_usb_desk()
			return true
		"USB_PC":
			if usb_quest_state == USBQuestState.HAS_USB:
				_insert_usb()
				return true
			else:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "You must pick up the USB from the desk first!"
					status_label.modulate = Color(1.0, 0.4, 0.4)
				return true
		"ROUTER_RJ45_SOCKET":
			_interact_rj45_socket("router")
			return true
		"PC_MAIN_RJ45_SOCKET":
			_interact_rj45_socket("pc")
			return true
		"MAIN_PC_MONITOR":
			_interact_main_pc_monitor()
			return true

	if hovered_server_button.begins_with("POWER_BUTTON_UPS") and hovered_server_button != "POWER_BUTTON_UPS_Main":
		var ups_num = int(hovered_server_button.replace("POWER_BUTTON_UPS", ""))
		_toggle_ups("UPS" + str(ups_num), ups_num)
		return true
	elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_POWER_BUTTON"):
		var pc_num = int(hovered_server_button.split("_")[1])
		_toggle_pc("pc_" + str(pc_num), pc_num)
		return true
	elif hovered_server_button.begins_with("PC_") and hovered_server_button.ends_with("_SCREEN"):
		var pc_num = int(hovered_server_button.split("_")[1])
		if _get_pc_power(pc_num):
			if pc_num == 1:
				_start_pc1_screen_sequence()
			elif pc_num == 2:
				_start_pc2_screen_sequence()
			else:
				var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
				if status_label:
					status_label.text = "PC " + str(pc_num) + " is online."
					status_label.modulate = Color(0.4, 1.0, 0.4)
			return true
		else:
			var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
			if status_label:
				status_label.text = "PC " + str(pc_num) + " must be turned on first!"
				status_label.modulate = Color(1.0, 0.4, 0.4)
			return true
	else:
		match hovered_server_button:
			"SERVER_POWER_BUTTON":
				_toggle_server_switch()
				return true
			"LANCABLE_INSERT_TO_PC1":
				return _interact_lan_port(1, "switch")
			"LANCABLE_INSERT_TO_PC2":
				return _interact_lan_port(2, "switch")
			"PC1_LAN_CABLE_INSERT":
				return _interact_lan_port(1, "pc")
			"PC2_LAN_CABLE_INSERT":
				return _interact_lan_port(2, "pc")
	return false

func _pickup_usb_desk() -> void:
	if usb_quest_state != USBQuestState.NOT_STARTED:
		return
	usb_quest_state = USBQuestState.HAS_USB
	Global.usb_quest_state = 1
	var usb_desk = get_node_or_null("AssemblyArea/USB_Desk")
	if not usb_desk: usb_desk = get_node_or_null("AssemblyArea/USB")
	if usb_desk:
		usb_desk.visible = false
	var usb_pc = get_node_or_null("AssemblyArea/USB_PC")
	if usb_pc:
		usb_pc.visible = false
		
	_setup_held_usb_model()
	if _held_usb_mesh:
		_held_usb_mesh.visible = true
		
	var pickup_sfx = load("res://Sounds/pickupitem.mp3")
	if pickup_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = pickup_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	var status_label = get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status_label:
		status_label.text = "USB picked up! Go to the USB port on the PC to insert it."
		status_label.modulate = Color(0.3, 0.8, 1.0)

func pick_up_rj45_cable() -> void:
	Global.rj45_cable_built = true
	if has_node("rj46"):
		$rj46.visible = false
	
	var pickup_sfx = load("res://Sounds/pickupitem.mp3")
	if pickup_sfx:
		var ap = AudioStreamPlayer.new()
		ap.stream = pickup_sfx
		add_child(ap)
		ap.play()
		ap.finished.connect(ap.queue_free)
		
	var sm = get_state_manager()
	if sm:
		var data = PCComponentData.new()
		data.part_name = "RJ45 Cable"
		data.part_type = "Cable"
		var deps: Array[String] = ["CasePanel"]
		data.required_dependencies = deps
		sm.add_to_inventory(data)
		print("[Cabling] RJ45 Cable added to player inventory.")
		
	update_hud()

func _setup_chairs3_interaction(chairs3_node: Node3D) -> void:
	var mesh_pos = _get_mesh_global_position(chairs3_node)
	if mesh_pos != Vector3.ZERO:
		chairs3_global_pos = mesh_pos
		print("[PC Assembly] Using MeshInstance3D visual center for CHAIRS_3 at: ", chairs3_global_pos)
	else:
		chairs3_global_pos = chairs3_node.global_position
		print("[PC Assembly] Setting up interaction for CHAIRS_3 at: ", chairs3_global_pos)
	_disable_collisions_recursive(chairs3_node)

func _disable_collisions_recursive(node: Node) -> void:
	if node is CollisionShape3D:
		node.disabled = true
	for child in node.get_children():
		_disable_collisions_recursive(child)

func enter_chairs3_mode() -> void:
	is_chairs3_mode = true
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	original_camera_transform = player_camera.transform
	original_player_transform = player_body.global_transform
	player_body.velocity = Vector3.ZERO
	
	var col = player_body.get_node_or_null("CollisionShape3D")
	if col:
		col.disabled = true
	
	var sit_pos = chairs3_global_pos + Vector3(0, 1.2, 0)
	
	var tween = create_tween().set_parallel(true)
	tween.tween_property(player_body, "global_position", sit_pos, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(player_camera, "rotation:x", -0.2, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	await tween.finished
	_show_pc_parts_popup()

func exit_chairs3_mode() -> void:
	is_chairs3_mode = false
	Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	
	player_body.global_transform = original_player_transform
	player_camera.transform = original_camera_transform
	
	var col = player_body.get_node_or_null("CollisionShape3D")
	if col:
		col.disabled = false
	
	_close_pc_parts_popup()
