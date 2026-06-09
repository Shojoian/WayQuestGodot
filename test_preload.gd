# test_preload.gd
extends Node

func _ready() -> void:
	print("--- Running Preloading & Disk Caching Tests ---")
	
	# Verify Global Autoload exists
	var global = get_node_or_null("/root/Global")
	if not global:
		print("ERROR: Global Autoload not found.")
		get_tree().quit(1)
		return
	print("SUCCESS: Global Autoload is initialized.")
	
	# Override base URLs to local mock server
	global.api_base_url = "http://127.0.0.1:8000/"
	global.base_github_url = "http://127.0.0.1:8000/"
	
	# Clear disk caches to test fresh download
	_clear_local_caches()
	
	# 1. Load splash screen scene
	var splash_scene = load("res://scenes/splash_screen.tscn")
	if not splash_scene:
		print("ERROR: splash_screen.tscn not found.")
		get_tree().quit(1)
		return
		
	var splash = splash_scene.instantiate()
	add_child(splash)
	print("SUCCESS: Splash screen instantiated.")
	
	if not splash.is_node_ready():
		await splash.ready
		
	# Wait for preloader to connect online and start fetching
	print("Waiting for preloader online fetch...")
	
	# Let's poll until loading is done or timed out (max 30 seconds for cold boot)
	var time_spent = 0.0
	while not splash.loading_done and time_spent < 35.0:
		await get_tree().create_timer(1.0).timeout
		time_spent += 1.0
		print("Preload progress: ", splash.loading_bar.value, "% | Status: ", splash.status_label.text)
		
	if not splash.loading_done:
		print("ERROR: Preloader timed out online!")
		get_tree().quit(1)
		return
		
	print("SUCCESS: Preloader finished successfully.")
	
	# Verify cache structures are populated
	if global.nodes_data.size() == 0:
		print("ERROR: Global.nodes_data is empty after preloading!")
		get_tree().quit(1)
		return
	print("SUCCESS: Global.nodes_data contains ", global.nodes_data.size(), " nodes.")
	
	if global.connection_cache.size() == 0:
		print("ERROR: Global.connection_cache is empty after preloading!")
		get_tree().quit(1)
		return
	print("SUCCESS: Global.connection_cache contains ", global.connection_cache.size(), " connections.")
	
	if global.schedule_cache.size() == 0:
		print("ERROR: Global.schedule_cache is empty after preloading!")
		get_tree().quit(1)
		return
	print("SUCCESS: Global.schedule_cache contains ", global.schedule_cache.size(), " schedules.")

	if global.image_cache.size() == 0:
		print("ERROR: Global.image_cache is empty after preloading!")
		get_tree().quit(1)
		return
	print("SUCCESS: Global.image_cache contains ", global.image_cache.size(), " loaded textures.")
	
	# Verify images are cached on disk
	var first_node_id = global.nodes_data.keys()[0]
	var first_photo = global.nodes_data[first_node_id].get("photo_path", "")
	if first_photo != "":
		if not global.has_image_in_disk_cache(first_photo):
			print("ERROR: Image was not cached to disk: ", first_photo)
			get_tree().quit(1)
			return
		print("SUCCESS: Image exists in disk cache: ", first_photo)
		
		# Test loading from disk cache
		var cached_tex = global.load_image_from_disk_cache(first_photo)
		if not cached_tex:
			print("ERROR: Failed to load image from disk cache: ", first_photo)
			get_tree().quit(1)
			return
		print("SUCCESS: Loaded image texture from disk cache successfully.")
		
	# Verify JSON caches exist on disk
	if not FileAccess.file_exists("user://nodes_cache.dat"):
		print("ERROR: nodes_cache.dat was not written to user://")
		get_tree().quit(1)
		return
	print("SUCCESS: JSON cache nodes_cache.dat exists on disk.")

	# 2. Test Offline Loading (restoring from disk cache)
	print("Testing offline cache restoration...")
	# Reset Global caches
	global.nodes_data.clear()
	global.connection_cache.clear()
	global.schedule_cache.clear()
	global.is_preloaded = false
	
	# Call load_json_caches
	var restore_ok = global.load_json_caches()
	if not restore_ok:
		print("ERROR: Failed to load json caches from disk!")
		get_tree().quit(1)
		return
	print("SUCCESS: Restored json caches from disk. Nodes: ", global.nodes_data.size())
	
	# 3. Verify Wayfinder preloaded cache integration
	print("Verifying Wayfinder preloaded cache integration...")
	
	var wf_scene = load("res://scenes/wayfinder.tscn")
	if not wf_scene:
		print("ERROR: wayfinder.tscn not found.")
		get_tree().quit(1)
		return
		
	# Temporary set preloaded to true
	global.is_preloaded = true
	var wf = wf_scene.instantiate()
	add_child(wf)
	
	if not wf.is_node_ready():
		await wf.ready
		
	if wf.nodes_data.size() != global.nodes_data.size():
		print("ERROR: Wayfinder nodes_data size mismatch!")
		get_tree().quit(1)
		return
	print("SUCCESS: Wayfinder used preloaded nodes successfully.")
	
	if wf.image_cache.size() != global.image_cache.size():
		print("ERROR: Wayfinder image_cache size mismatch!")
		get_tree().quit(1)
		return
	print("SUCCESS: Wayfinder used preloaded images successfully.")
	
	print("\n--- All Preloading & Disk Caching Tests Passed! ---")
	_clear_local_caches()
	get_tree().quit(0)

func _clear_local_caches() -> void:
	var dir = DirAccess.open("user://")
	if dir:
		if dir.file_exists("nodes_cache.dat"): dir.remove("nodes_cache.dat")
		if dir.file_exists("connections_cache.dat"): dir.remove("connections_cache.dat")
		if dir.file_exists("schedules_cache.dat"): dir.remove("schedules_cache.dat")
	
	var cache_dir = DirAccess.open(Global.CACHE_DIR)
	if cache_dir:
		cache_dir.list_dir_begin()
		var file_name = cache_dir.get_next()
		while file_name != "":
			if not cache_dir.current_is_dir():
				cache_dir.remove(file_name)
			file_name = cache_dir.get_next()
		print("Cleared local image cache directory.")
