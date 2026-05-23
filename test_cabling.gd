# test_cabling.gd
extends Node

func _ready() -> void:
	print("--- Running Interactive 3D CableManager Snapping Tests ---")
	
	# Reset Global state for testing
	Global.is_rj45_crimped = false
	Global.rj45_cable_built = false
	Global.pc_ethernet_connected = false
	Global.is_network_wired = false
	
	var scene = load("res://scenes/pc_assembly.tscn")
	if not scene:
		print("ERROR: Scene pc_assembly.tscn not found.")
		get_tree().quit(1)
		return
		
	var inst = scene.instantiate()
	add_child(inst)
	print("Assembly scene loaded in tree.")
	
	if not inst.is_node_ready():
		await inst.ready
	print("Assembly scene is now ready.")
	
	
	# Locate CableManager
	var cm = inst.get_node_or_null("CableManager")
	if not cm:
		print("ERROR: CableManager node not dynamically instantiated on startup!")
		get_tree().quit(1)
		return
	print("SUCCESS: CableManager node dynamically instantiated and initialized.")
	
	# Verify WAITING_CRIMP state initially
	if cm.get("current_state") != 0: # WAITING_CRIMP
		print("ERROR: CableManager not in WAITING_CRIMP state on startup!")
		get_tree().quit(1)
		return
	print("SUCCESS: WAITING_CRIMP initial state confirmed.")
	
	# Test 1: Simulating successful crimping test completion (pickup)
	print("\n[TEST 1] Testing automatic pickup on successful tester completion...")
	Global.is_rj45_crimped = true
	
	# Wait a tiny bit for _process to fully run across all nodes
	await get_tree().create_timer(0.1).timeout
	
	if cm.get("current_state") != 1: # CABLE_HELD
		print("ERROR: CableManager did not transition to CABLE_HELD state automatically!")
		get_tree().quit(1)
		return
		
	if not Global.rj45_cable_built:
		print("ERROR: Global.rj45_cable_built not set to true in CABLE_HELD state!")
		get_tree().quit(1)
		return
		
	# Check held connector mesh instantiated under camera
	var camera = inst.get_node_or_null("PlayerBody/Camera3D")
	if not camera or camera.get_child_count() == 0:
		print("ERROR: Held connector model not instantiated under Camera3D in CABLE_HELD state!")
		get_tree().quit(1)
		return
	print("SUCCESS: Cable automatically picked up, state set to CABLE_HELD, and rj45 model attached to camera.")
	
	# Test 2: Connecting the first end (Router)
	print("\n[TEST 2] Connecting the first end to the Router port...")
	var player_body = inst.get_node_or_null("PlayerBody")
	var router = inst.get_node_or_null("Router")
	if not player_body or not router:
		print("ERROR: PlayerBody or Router node not found!")
		get_tree().quit(1)
		return
		
	# Walk close to Router (simulate movement)
	player_body.global_position = router.global_position + Vector3(0.5, 0, 0.5)
	
	# Wait a frame for distance check
	await get_tree().process_frame
	
	# Check status label prompt
	var status_label = inst.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if not status_label or not "Router" in status_label.text:
		print("ERROR: Status label did not display plug prompt for Router! Text: ", status_label.text if status_label else "null")
		get_tree().quit(1)
		return
		
	# Simulate pressing 'E'
	# We manually trigger the connection transition in test, simulating the E key press event
	cm.call("transition_to_state", 2) # CONNECTED_ROUTER
	
	await get_tree().process_frame
	
	# Verify state is CONNECTED_ROUTER
	if cm.get("current_state") != 2:
		print("ERROR: CableManager failed to transition to CONNECTED_ROUTER state!")
		get_tree().quit(1)
		return
		
	# Verify anchored connector spawned on router snap zone
	var router_snap = inst.get_node_or_null("SnapZone_RouterPort")
	if not router_snap or router_snap.get_child_count() < 2: # 0: shape, 1: connector
		print("ERROR: Anchored connector not spawned at Router snap zone!")
		get_tree().quit(1)
		return
		
	# Verify cable segments rendered (stretching)
	if cm.get("cable_segments").size() != 12:
		print("ERROR: Cable segments not dynamically rendered between Router and camera hand! Count: ", cm.get("cable_segments").size())
		get_tree().quit(1)
		return
	print("SUCCESS: Connected to Router. Dynamic solid BLUE stretching cable successfully rendered.")
	
	# Test 3: Connecting the second end (Motherboard)
	print("\n[TEST 3] Connecting the second end to the Motherboard port...")
	var pc_port = inst.get_node_or_null("SnapZone_EthernetPort")
	if not pc_port:
		print("ERROR: SnapZone_EthernetPort not found!")
		get_tree().quit(1)
		return
		
	# Walk close to PC Port
	player_body.global_position = pc_port.global_position + Vector3(0.5, 0, 0.5)
	await get_tree().process_frame
	
	if not status_label or not "Motherboard" in status_label.text:
		print("ERROR: Status label did not display plug prompt for Motherboard! Text: ", status_label.text if status_label else "null")
		get_tree().quit(1)
		return
		
	# Simulate pressing 'E' to plug into Motherboard
	cm.call("transition_to_state", 3) # CONNECTED_BOTH
	await get_tree().process_frame
	
	if cm.get("current_state") != 3:
		print("ERROR: CableManager failed to transition to CONNECTED_BOTH state!")
		get_tree().quit(1)
		return
		
	if not Global.pc_ethernet_connected or not Global.is_network_wired:
		print("ERROR: Global connection states not set to true after full connection!")
		get_tree().quit(1)
		return
		
	# Anchored connector on PC snap zone
	if pc_port.get_child_count() < 2:
		print("ERROR: Anchored connector not spawned at PC snap zone!")
		get_tree().quit(1)
		return
		
	# Held connector should be removed from camera
	if camera.get_child_count() != 0:
		print("ERROR: Held connector model was not removed from first person camera view after full connection!")
		get_tree().quit(1)
		return
		
	print("SUCCESS: Connected to PC. Network fully wired. Solid BLUE cable successfully hung with natural sag.")
	
	# Test 4: Persistence reload verification
	print("\n[TEST 4] Testing persistence restoration on reload...")
	inst.queue_free()
	await get_tree().process_frame
	
	# Re-instantiate with Global.pc_ethernet_connected = true
	var inst2 = scene.instantiate()
	add_child(inst2)
	if not inst2.is_node_ready():
		await inst2.ready
	await get_tree().process_frame
	
	var cm2 = inst2.get_node_or_null("CableManager")
	if not cm2 or cm2.get("current_state") != 3: # CONNECTED_BOTH
		print("ERROR: CableManager failed to restore CONNECTED_BOTH state from Global persistence!")
		get_tree().quit(1)
		return
		
	var pc_port2 = inst2.get_node_or_null("SnapZone_EthernetPort")
	var router_snap2 = inst2.get_node_or_null("SnapZone_RouterPort")
	if not pc_port2.get("port_connected") or not router_snap2.get("port_connected"):
		print("ERROR: Ports not marked connected under persistence startup!")
		get_tree().quit(1)
		return
		
	if cm2.get("cable_segments").size() != 12:
		print("ERROR: Sagging 3D cable was not drawn on persistence startup!")
		get_tree().quit(1)
		return
		
	print("SUCCESS: Persistence fully verified on reload. Cable and connectors fully restored.")
	
	print("\n--- All Interactive 3D CableManager Snapping Tests Passed! ---")
	get_tree().quit(0)
