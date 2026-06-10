extends Control

@onready var desktop = $Desktop
@onready var os_install_window = $Windows/OSInstall
@onready var ethernet_task_window = $Windows/EthernetTask
@onready var server_manager_window = $Windows/ServerManager
@onready var terminal_window = $Windows/Terminal
@onready var start_menu = $StartMenu

@onready var install_progress = $Windows/OSInstall/InstallProgress/ProgressBar
@onready var install_log = $Windows/OSInstall/InstallProgress/Log
@onready var install_timer = $OSInstallTimer

# UI paths
@onready var os_icon = $Desktop/Grid/OSIcon
@onready var net_icon = $Desktop/Grid/NetIcon
@onready var srv_icon = $Desktop/Grid/ServerIcon
@onready var term_icon = $Desktop/Grid/TermIcon
@onready var bin_icon = $Desktop/Grid/BinIcon
@onready var back_button = $Taskbar/HBox/BackButton
@onready var system_button = $Taskbar/HBox/StartBtn
@onready var clock_label = $Taskbar/HBox/Clock
@onready var notifications_container = $Notifications
@onready var selection_box = $Desktop/SelectionBox
@onready var context_menu = $ContextMenu

var click_sound_path = "res://Sounds/universfield-computer-mouse-click-02-383961.mp3"
var click_player: AudioStreamPlayer

# Ethernet minigame logic removed - now handled physically in 3D room

# OS Simulator UI Overlay references
var boot_overlay: Control = null
var boot_bg: TextureRect = null
var boot_label: Label = null
var center_message: Label = null
var loading_spinner: Label = null

var bios_container: VBoxContainer = null
var bios_item_list: ItemList = null

var install_container: VBoxContainer = null
var disk_selection_list: ItemList = null
var install_button: Button = null
var progress_bar: ProgressBar = null
var progress_label: Label = null
var restart_button: Button = null

var welcome_container: VBoxContainer = null
var username_input: LineEdit = null
var enter_button: Button = null
var welcome_title: Label = null
var stand_up_btn: Button = null
var fade_rect: ColorRect = null
var bsod_tween: Tween = null
var is_ssd_formatted: bool = false
var is_ssd_deleted: bool = false
var format_btn: Button = null
var delete_btn: Button = null
var install_status_lbl: Label = null
var sophie_guidance_box: PanelContainer = null

# USB Recovery / Startup Repair UI variables
var usb_menu_container: VBoxContainer = null
var repair_container: VBoxContainer = null
var repair_progress_bar: ProgressBar = null
var repair_progress_label: Label = null
var repair_status_label: Label = null
var repair_back_btn: Button = null

enum SIM_STAGE { NONE, BOOT, BIOS, USB_MENU, REPAIR_SCAN, REPAIR_FAIL, INSTALL_SELECT, WELCOME, RESTARTING, MAIN }
var sim_stage = SIM_STAGE.NONE
var is_in_boot_phase: bool = false

var spinner_chars = ["|", "/", "-", "\\"]
var spinner_index = 0
var spinner_time = 0.0

func _ready():
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	hide_all_windows()
	os_install_window.visible = true
	context_menu.visible = false
	
	_load_desktop_assets()
	
	os_icon.pressed.connect(func(): show_window(os_install_window))
	net_icon.pressed.connect(func(): show_window(ethernet_task_window))
	srv_icon.pressed.connect(func(): show_window(server_manager_window))
	$Desktop/Grid/TermIcon.pressed.connect(func(): show_window(terminal_window))
	$Desktop.gui_input.connect(_on_desktop_gui_input)
	back_button.pressed.connect(func(): _on_back_pressed(true))
	system_button.pressed.connect(_toggle_start_menu)
	
	$StartMenu/VBox/OSBtn.pressed.connect(func(): show_window(os_install_window))
	$StartMenu/VBox/NetBtn.pressed.connect(func(): show_window(ethernet_task_window))
	$StartMenu/VBox/SrvBtn.pressed.connect(func(): show_window(server_manager_window))
	$StartMenu/VBox/ShutdownBtn.pressed.connect(_on_start_menu_shutdown_pressed)
	
	# Programmatically add a Restart button to the Start Menu
	var restart_btn = Button.new()
	restart_btn.text = "Restart"
	restart_btn.alignment = HORIZONTAL_ALIGNMENT_CENTER
	$StartMenu/VBox.add_child(restart_btn)
	$StartMenu/VBox.move_child(restart_btn, $StartMenu/VBox/ShutdownBtn.get_index())
	restart_btn.pressed.connect(_on_start_menu_restart_pressed)
	
	$Windows/Terminal/LineEdit.text_submitted.connect(_on_terminal_submit)
	
	for win in $Windows.get_children():
		var close_btn = win.get_node_or_null("TitleBar/CloseBtn")
		if close_btn:
			close_btn.pressed.connect(func(): hide_window(win))
	
	setup_click_sound()
	setup_hover_effects()
	setup_window_dragging()
	setup_ethernet_status()
	setup_server_manager()
	setup_os_installer()
	_setup_mobile_exit_button()
	
	modulate.a = 0
	var fade_tween = create_tween()
	fade_tween.tween_property(self, "modulate:a", 1.0, 1.0)
	fade_tween.tween_callback(func():
		if Global.is_network_wired:
			notify("Network Link: ACTIVE (eth0 @ 1 Gbps)")
		else:
			notify("Network Link: DISCONNECTED (Check physical cabling)")
	)

	# Programmatically setup the Boot & OS simulation overlay
	_setup_boot_simulation()
	_style_desktop_icon_buttons()

func _load_desktop_assets():
	var bg_tex = _robust_load_texture("res://assets/monitor_bg.jpg")
	if bg_tex: 
		$Wallpaper.texture = bg_tex
	
	var wp_path = "C:/WINDOWS/web/wallpaper/Windows/img19.jpg"
	if FileAccess.file_exists(wp_path):
		var img = Image.load_from_file(wp_path)
		var tex = ImageTexture.create_from_image(img)
		$Wallpaper.texture = tex
	
	os_icon.get_node("VBox/Icon").texture = _robust_load_texture("res://assets/installer_icon.png")
	net_icon.get_node("VBox/Icon").texture = _robust_load_texture("res://assets/network_icon.png")
	srv_icon.get_node("VBox/Icon").texture = _robust_load_texture("res://assets/server_icon.png")
	term_icon.get_node("VBox/Icon").texture = _robust_load_texture("res://assets/terminal_icon.png")

func _robust_load_texture(path: String) -> Texture2D:
	if not path.is_empty() and (FileAccess.file_exists(path) or ResourceLoader.exists(path)):
		var res = load(path)
		if res is Texture2D: 
			return res
	
	var global_path = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(global_path):
		# Open as raw bytes first to avoid throwing engine-level hard errors in the console
		var file = FileAccess.open(global_path, FileAccess.READ)
		if file:
			var bytes = file.get_buffer(file.get_length())
			var img = Image.new()
			var err = ERR_FILE_CORRUPT
			
			var is_png = bytes.size() >= 4 and bytes[0] == 0x89 and bytes[1] == 0x50 and bytes[2] == 0x4E and bytes[3] == 0x47
			var is_jpg = bytes.size() >= 3 and bytes[0] == 0xFF and bytes[1] == 0xD8 and bytes[2] == 0xFF
			
			if is_png:
				err = img.load_png_from_buffer(bytes)
			elif is_jpg:
				err = img.load_jpg_from_buffer(bytes)
			else:
				if path.to_lower().ends_with(".png"):
					err = img.load_png_from_buffer(bytes)
				elif path.to_lower().ends_with(".jpg") or path.to_lower().ends_with(".jpeg"):
					err = img.load_jpg_from_buffer(bytes)
				else:
					err = img.load(global_path)
			
			if err == OK:
				return ImageTexture.create_from_image(img)
	
	return null


func _process(_delta):
	var t = Time.get_time_dict_from_system()
	clock_label.text = "%02d:%02d:%02d" % [t.hour, t.minute, t.second]
	if is_selecting: 
		_update_selection_box()

	if loading_spinner and loading_spinner.visible:
		spinner_time += _delta
		if spinner_time >= 0.1:
			spinner_time = 0.0
			spinner_index = (spinner_index + 1) % spinner_chars.size()
			loading_spinner.text = spinner_chars[spinner_index]

func notify(text: String):
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0.7)
	style.border_width_left = 4
	style.border_color = Color.CYAN
	panel.add_theme_stylebox_override("panel", style)
	
	var lbl = Label.new()
	lbl.text = " [!] " + text
	panel.add_child(lbl)
	
	notifications_container.add_child(panel)
	var tween = create_tween()
	tween.tween_interval(3.0)
	tween.tween_property(panel, "modulate:a", 0, 0.5)
	tween.tween_callback(panel.queue_free)

func setup_click_sound():
	click_player = AudioStreamPlayer.new()
	var stream = load(click_sound_path)
	if stream: 
		click_player.stream = stream
		add_child(click_player)

func play_click():
	if click_player: 
		click_player.play()

func setup_hover_effects():
	for icon in [os_icon, net_icon, srv_icon, term_icon, bin_icon]:
		if not is_instance_valid(icon): continue
		icon.mouse_entered.connect(func(): create_tween().tween_property(icon, "scale", Vector2(1.1, 1.1), 0.1))
		icon.mouse_exited.connect(func(): create_tween().tween_property(icon, "scale", Vector2(1.0, 1.0), 0.1))
		# Guard: pivot_offset needs a non-zero size to center correctly
		var sz = icon.custom_minimum_size
		if sz.x > 0 and sz.y > 0:
			icon.pivot_offset = sz / 2

func _on_desktop_gui_input(event):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				is_selecting = true
				selection_start = event.position
				selection_box.visible = true
				selection_box.size = Vector2.ZERO
				start_menu.visible = false
				context_menu.visible = false
			else: 
				is_selecting = false
				selection_box.visible = false
		
		if event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			context_menu.position = event.position
			context_menu.visible = true
			start_menu.visible = false
			play_click()

var is_selecting = false
var selection_start = Vector2.ZERO

func _update_selection_box():
	var mouse_pos = get_local_mouse_position()
	selection_box.position = Vector2(min(selection_start.x, mouse_pos.x), min(selection_start.y, mouse_pos.y))
	selection_box.size = (mouse_pos - selection_start).abs()

func show_window(win):
	play_click()
	win.visible = true
	win.scale = Vector2(0.8, 0.8)
	win.modulate.a = 0
	var tween = create_tween().set_parallel(true)
	tween.tween_property(win, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(win, "modulate:a", 1.0, 0.2)
	win.move_to_front()
	start_menu.visible = false

func hide_window(win):
	play_click()
	var tween = create_tween().set_parallel(true)
	tween.tween_property(win, "scale", Vector2(0.8, 0.8), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tween.tween_property(win, "modulate:a", 0.0, 0.2)
	tween.chain().tween_callback(func(): win.visible = false)

func setup_window_dragging():
	for win in $Windows.get_children():
		var titlebar = win.get_node_or_null("TitleBar")
		if titlebar: 
			titlebar.gui_input.connect(_on_window_gui_input.bind(win))

var dragging_window = null
var drag_offset = Vector2.ZERO

func _on_window_gui_input(event, win):
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				dragging_window = win
				drag_offset = win.global_position - get_global_mouse_position()
				win.move_to_front()
				play_click()
			else:
				dragging_window = null

	if event is InputEventMouseMotion and dragging_window == win:
		win.global_position = get_global_mouse_position() + drag_offset

	# Touch drag support for mobile
	if event is InputEventScreenTouch:
		if event.pressed:
			dragging_window = win
			drag_offset = win.global_position - event.position
			win.move_to_front()
			play_click()
		else:
			dragging_window = null

	if event is InputEventScreenDrag and dragging_window == win:
		win.global_position = event.position + drag_offset

func hide_all_windows():
	for child in $Windows.get_children(): 
		child.visible = false

func _toggle_start_menu():
	play_click()
	start_menu.visible = !start_menu.visible
	if start_menu.visible: 
		start_menu.move_to_front()

func _on_back_pressed(forced: bool = false):
	TTSManager.stop()
	
	# Quest 2 simulation exit controls
	if Global.is_simulator_mode and Global.active_simulator_quest == 2:
		if Global.usb_quest_state == 3 and not Global.is_os_installed:
			# Player attempts to leave while installation/setup is still ongoing
			show_sophie_guidance("Please go back and continue the installation. You are still in the middle of the WayOS installation process.", "sad", true)
			return
		elif Global.is_os_installed and not forced:
			# Reached desktop, but trying to exit via keyboard (Esc/E) instead of the UI buttons
			if sim_stage == SIM_STAGE.MAIN:
				show_sophie_guidance("Please click the 'DISCONNECT' button in the bottom-right corner of the taskbar to exit.", "default", true)
			else:
				show_sophie_guidance("Please click the 'DISCONNECT FROM TERMINAL' button to exit.", "default", true)
			return
		elif Global.is_os_installed and forced:
			# Clicked the proper on-screen buttons
			Global.quest2_completed = true
			
	if Global.is_simulator_mode:
		get_tree().change_scene_to_file("res://scenes/quest.tscn")
	elif Global.is_tutorial_mode:
		get_tree().change_scene_to_file("res://scenes/tutorial.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")

func _on_terminal_submit(text: String):
	var display = $Windows/Terminal/Display
	var input = $Windows/Terminal/LineEdit
	display.text += text + "\n"
	input.clear()
	
	var cmd = text.to_lower().strip_edges()
	match cmd:
		"help": 
			display.text += "Available: help, clear, status, neofetch, exit\n"
		"clear": 
			display.text = "root@wayquest:~# "
			return
		"neofetch": 
			display.text += "WayOS 1.0\nKernel: WayQuest-6.1\n"
		"status":
			display.text += "--- WAYOS SYSTEM STATUS ---\n"
			display.text += "OS Installation: Completed\n" if Global.is_os_installed else "OS Installation: Pending\n"
			if Global.is_network_wired:
				display.text += "Network Interface (eth0): CONNECTED (1 Gbps Link)\n"
			else:
				display.text += "Network Interface (eth0): DISCONNECTED\n  [!] Verify physical RJ45 connections on classroom Network Hub.\n"
			
			display.text += "\nActive Services:\n"
			var active_services = []
			var sm_container = $Windows/ServerManager/VBoxContainer
			for child in sm_container.get_children():
				if child is HBoxContainer:
					var chk = child.get_node_or_null("Check")
					var lbl = child.get_node_or_null("Label")
					if chk and chk.button_pressed and lbl:
						active_services.append(lbl.text)
			
			if active_services.size() > 0:
				for srv in active_services:
					display.text += "  - " + srv + " [RUNNING]\n"
			else:
				display.text += "  - None active. Use Server Manager to configure.\n"
		"exit": 
			hide_window(terminal_window)
		"poweroff", "shutdown":
			display.text += "Shutting down system...\n"
			# Add a black ColorRect overlay to turn screen off
			var black_rect = ColorRect.new()
			black_rect.color = Color.BLACK
			black_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			add_child(black_rect)
			
			var t = create_tween()
			t.tween_interval(1.2)
			t.tween_callback(func():
				if Global.is_simulator_mode:
					get_tree().change_scene_to_file("res://scenes/quest.tscn")
				elif Global.is_tutorial_mode:
					get_tree().change_scene_to_file("res://scenes/tutorial.tscn")
				else:
					get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")
			)
			return
		_: 
			display.text += "Unknown command.\n"
	
	display.text += "\nroot@wayquest:~# "
	display.scroll_to_line(display.get_line_count())

var install_stage = 0

func setup_os_installer():
	for child in os_install_window.get_children(): 
		if child is Control: 
			child.visible = false
	
	os_install_window.get_node("BootScreen").visible = true
	os_install_window.get_node("BootScreen/BootBtn").pressed.connect(func(): 
		play_click()
		_go_to_install_stage(1)
	)
	
	$Windows/OSInstall/DiskSetup/FormatBtn.pressed.connect(_on_format_disk)
	$Windows/OSInstall/DiskSetup/NextBtn.pressed.connect(_on_disk_next)
	$Windows/OSInstall/UserSetup/FinishBtn.pressed.connect(_on_install_finish)



func _go_to_install_stage(stage):
	install_stage = stage
	for child in os_install_window.get_children(): 
		if child is Control: 
			child.visible = false
	
	match stage:
		1: os_install_window.get_node("DiskSetup").visible = true
		2: 
			os_install_window.get_node("InstallProgress").visible = true
			install_progress.value = 0
			install_timer.start()
		3: os_install_window.get_node("UserSetup").visible = true
		4: 
			hide_window(os_install_window)
			Global.is_os_installed = true
			notify("System Ready.")

func _on_format_disk(): 
	play_click()
	notify("Disk Formatted.")

func _on_disk_next(): 
	play_click()
	_go_to_install_stage(2)

func _on_os_install_timer_timeout():
	install_progress.value += 10
	if install_progress.value >= 100: 
		install_timer.stop()
		_go_to_install_stage(3)

func _on_install_finish(): 
	play_click()
	_go_to_install_stage(4)

func setup_ethernet_status():
	var desc = ethernet_task_window.get_node_or_null("Description")
	if desc:
		if Global.is_network_wired:
			desc.text = "STATUS: Connected. Link speed: 1 Gbps."
			desc.add_theme_color_override("font_color", Color.GREEN)
			if is_instance_valid(net_icon):
				var icon_node = net_icon.get_node_or_null("VBox/Icon")
				if icon_node:
					icon_node.modulate = Color(0.6, 1.0, 0.6) # Neon green tint
		else:
			desc.text = "STATUS: Cable Disconnected. Please connect the physical RJ45 cable to the Network Hub in the classroom."
			desc.add_theme_color_override("font_color", Color.RED)
			if is_instance_valid(net_icon):
				var icon_node = net_icon.get_node_or_null("VBox/Icon")
				if icon_node:
					icon_node.modulate = Color(1.0, 0.5, 0.5) # Attention-grabbing red tint

func setup_server_manager():
	var container = $Windows/ServerManager/VBoxContainer
	for child in container.get_children():
		if child is HBoxContainer:
			var chk = child.get_node("Check")
			var lbl = child.get_node("Label")
			chk.toggled.connect(_on_srv_toggle.bind(lbl.text))
	
	var log_box = RichTextLabel.new()
	log_box.name = "SrvLog"
	log_box.custom_minimum_size.y = 120
	log_box.text = "Service Log Initialized\n"
	container.add_child(log_box)

func _on_srv_toggle(toggled_on, srv_name):
	play_click()
	var log_box = $Windows/ServerManager/VBoxContainer/SrvLog
	if not log_box: return
	
	if toggled_on:
		if Global.is_network_wired:
			log_box.text += "[SUCCESS] Started " + srv_name + " on eth0 (1 Gbps active link)\n"
		else:
			log_box.text += "[WARNING] Started " + srv_name + ", but network interface eth0 is DOWN!\n"
	else:
		log_box.text += "[INFO] Stopped " + srv_name + "\n"

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()

func _setup_boot_simulation() -> void:
	# Hide normal windows at startup
	hide_all_windows()
	$Desktop.visible = false
	$Taskbar.visible = false
	$StartMenu.visible = false
	
	# Create full screen overlay
	boot_overlay = Control.new()
	boot_overlay.name = "OS_Boot_Overlay"
	boot_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boot_overlay.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(boot_overlay)
	boot_overlay.move_to_front()
	
	# Solid black background behind textures
	var solid_bg = ColorRect.new()
	solid_bg.color = Color.BLACK
	solid_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	solid_bg.mouse_filter = Control.MOUSE_FILTER_PASS
	boot_overlay.add_child(solid_bg)
	
	# Background
	boot_bg = TextureRect.new()
	boot_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	boot_bg.stretch_mode = TextureRect.STRETCH_SCALE
	boot_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	boot_bg.mouse_filter = Control.MOUSE_FILTER_STOP # Must be STOP to capture gui_input clicks!
	boot_overlay.add_child(boot_bg)
	
	# Full screen black rect for transitions
	fade_rect = ColorRect.new()
	fade_rect.name = "FadeOverlay"
	fade_rect.color = Color(0, 0, 0, 0) # Start fully transparent
	fade_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	boot_overlay.add_child(fade_rect)
	
	# Enable mouse clicks to trigger BIOS
	boot_bg.gui_input.connect(func(ev):
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			if (sim_stage == SIM_STAGE.BOOT or sim_stage == SIM_STAGE.RESTARTING) and is_in_boot_phase:
				print("[Monitor Interaction] Left mouse click on boot background, entering BIOS")
				play_click()
				_transition_to_stage(SIM_STAGE.BIOS)
	)
	
	# Bottom center label for Boot Screen prompts
	boot_label = Label.new()
	boot_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boot_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	boot_label.offset_top = -120
	boot_label.offset_bottom = -70
	boot_label.add_theme_font_size_override("font_size", 24)
	boot_label.add_theme_color_override("font_color", Color.WHITE)
	boot_overlay.add_child(boot_label)
	
	# General center message label
	center_message = Label.new()
	center_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_message.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	center_message.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	center_message.grow_horizontal = Control.GROW_DIRECTION_BOTH
	center_message.grow_vertical = Control.GROW_DIRECTION_BOTH
	center_message.add_theme_font_size_override("font_size", 28)
	center_message.add_theme_color_override("font_color", Color.WHITE)
	boot_overlay.add_child(center_message)
	
	# Spinner label
	loading_spinner = Label.new()
	loading_spinner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading_spinner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	loading_spinner.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	loading_spinner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	loading_spinner.grow_vertical = Control.GROW_DIRECTION_BOTH
	loading_spinner.offset_top = 80
	loading_spinner.add_theme_font_size_override("font_size", 48)
	loading_spinner.add_theme_color_override("font_color", Color.WHITE)
	boot_overlay.add_child(loading_spinner)
	loading_spinner.visible = false
	
	# Setup sub-components programmatically
	_create_bios_ui()
	_create_usb_menu_ui()
	_create_repair_ui()
	_create_install_ui()
	_create_welcome_ui()
	
	# Initial Boot State
	if not Global.is_os_installed:
		_transition_to_stage(SIM_STAGE.BOOT)
	else:
		_transition_to_stage(SIM_STAGE.RESTARTING)

func _create_bios_ui() -> void:
	bios_container = VBoxContainer.new()
	bios_container.alignment = BoxContainer.ALIGNMENT_CENTER
	bios_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	bios_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bios_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	bios_container.custom_minimum_size = Vector2(750, 480)
	boot_overlay.add_child(bios_container)
	bios_container.visible = false
	
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.98) # Ultra dark blue-gray
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.0, 0.8, 1.0, 0.85) # High-contrast cyber cyan
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0.0, 0.4, 0.8, 0.2)
	style.shadow_size = 20
	panel.add_theme_stylebox_override("panel", style)
	bios_container.add_child(panel)
	
	var main_margin = MarginContainer.new()
	main_margin.add_theme_constant_override("margin_left", 24)
	main_margin.add_theme_constant_override("margin_right", 24)
	main_margin.add_theme_constant_override("margin_top", 20)
	main_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(main_margin)
	
	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 16)
	main_margin.add_child(inner_vbox)
	
	# Header layout: Title and Motherboard info
	var header_hbox = HBoxContainer.new()
	header_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	inner_vbox.add_child(header_hbox)
	
	var title = Label.new()
	title.text = "WAYQUEST UEFI SETUP UTILITY"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0)) # Bright Neon Cyan
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header_hbox.add_child(title)
	
	var bios_ver = Label.new()
	bios_ver.text = "Version 2.41.1280"
	bios_ver.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	bios_ver.add_theme_font_size_override("font_size", 12)
	bios_ver.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))
	header_hbox.add_child(bios_ver)
	
	# Separator line
	var sep = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.0, 0.8, 1.0, 0.3)
	inner_vbox.add_child(sep)
	
	# Specs box (Simulated system hardware)
	var specs_panel = PanelContainer.new()
	var specs_style = StyleBoxFlat.new()
	specs_style.bg_color = Color(0.08, 0.1, 0.16, 0.6)
	specs_style.corner_radius_top_left = 8
	specs_style.corner_radius_top_right = 8
	specs_style.corner_radius_bottom_left = 8
	specs_style.corner_radius_bottom_right = 8
	specs_style.content_margin_left = 12
	specs_style.content_margin_top = 10
	specs_style.content_margin_right = 12
	specs_style.content_margin_bottom = 10
	specs_panel.add_theme_stylebox_override("panel", specs_style)
	inner_vbox.add_child(specs_panel)
	
	var specs_grid = GridContainer.new()
	specs_grid.columns = 2
	specs_grid.add_theme_constant_override("h_separation", 30)
	specs_grid.add_theme_constant_override("v_separation", 6)
	specs_panel.add_child(specs_grid)
	
	var add_spec = func(label_text: String, val_text: String):
		var lbl = Label.new()
		lbl.text = label_text
		lbl.add_theme_color_override("font_color", Color(0.5, 0.6, 0.7))
		lbl.add_theme_font_size_override("font_size", 12)
		specs_grid.add_child(lbl)
		
		var val = Label.new()
		val.text = val_text
		val.add_theme_color_override("font_color", Color(0.9, 0.95, 1.0))
		val.add_theme_font_size_override("font_size", 12)
		specs_grid.add_child(val)
		
	add_spec.call("Processor (CPU):", "Intel(R) Core(TM) i7-12700K CPU @ 3.60GHz")
	add_spec.call("Total Installed Memory:", "16384 MB (DDR4 3200MHz Dual Channel)")
	
	# Main configuration split: Options & Sidebar instructions
	var main_hbox = HBoxContainer.new()
	main_hbox.add_theme_constant_override("separation", 20)
	main_hbox.size_flags_vertical = Control.SIZE_EXPAND_FILL
	inner_vbox.add_child(main_hbox)
	
	# Boot Priority List (Left Column)
	var left_vbox = VBoxContainer.new()
	left_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_vbox.add_theme_constant_override("separation", 8)
	main_hbox.add_child(left_vbox)
	
	var boot_title = Label.new()
	boot_title.text = "Boot Option Priorities:"
	boot_title.add_theme_font_size_override("font_size", 14)
	boot_title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2)) # Amber highlight
	left_vbox.add_child(boot_title)
	
	bios_item_list = ItemList.new()
	bios_item_list.custom_minimum_size = Vector2(0, 160)
	bios_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	
	# Clean flat design for ItemList
	var list_bg_style = StyleBoxFlat.new()
	list_bg_style.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	list_bg_style.border_width_left = 1
	list_bg_style.border_width_right = 1
	list_bg_style.border_width_top = 1
	list_bg_style.border_width_bottom = 1
	list_bg_style.border_color = Color(0.0, 0.8, 1.0, 0.3)
	list_bg_style.corner_radius_top_left = 8
	list_bg_style.corner_radius_top_right = 8
	list_bg_style.corner_radius_bottom_left = 8
	list_bg_style.corner_radius_bottom_right = 8
	bios_item_list.add_theme_stylebox_override("panel", list_bg_style)
	
	var list_selected_style = StyleBoxFlat.new()
	list_selected_style.bg_color = Color(0.0, 0.4, 0.6, 0.45)
	list_selected_style.border_width_left = 3
	list_selected_style.border_color = Color(0.0, 0.85, 1.0, 0.9) # Glowing cursor cyan
	bios_item_list.add_theme_stylebox_override("selected", list_selected_style)
	bios_item_list.add_theme_stylebox_override("selected_focus", list_selected_style)
	bios_item_list.add_theme_color_override("font_selected_color", Color.WHITE)
	bios_item_list.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	bios_item_list.add_theme_font_size_override("font_size", 13)
	
	left_vbox.add_child(bios_item_list)
	
	# Instruction Sidebar (Right Column)
	var right_panel = PanelContainer.new()
	right_panel.custom_minimum_size = Vector2(250, 0)
	var right_style = StyleBoxFlat.new()
	right_style.bg_color = Color(0.06, 0.08, 0.12, 0.6)
	right_style.corner_radius_top_left = 8
	right_style.corner_radius_top_right = 8
	right_style.corner_radius_bottom_left = 8
	right_style.corner_radius_bottom_right = 8
	right_style.border_width_left = 1
	right_style.border_color = Color(0.2, 0.3, 0.4, 0.3)
	right_panel.add_theme_stylebox_override("panel", right_style)
	main_hbox.add_child(right_panel)
	
	var right_margin = MarginContainer.new()
	right_margin.add_theme_constant_override("margin_left", 14)
	right_margin.add_theme_constant_override("margin_right", 14)
	right_margin.add_theme_constant_override("margin_top", 12)
	right_margin.add_theme_constant_override("margin_bottom", 12)
	right_panel.add_child(right_margin)
	
	var right_vbox = VBoxContainer.new()
	right_vbox.add_theme_constant_override("separation", 10)
	right_margin.add_child(right_vbox)
	
	var instr_title = Label.new()
	instr_title.text = "KEYS & ACTIONS"
	instr_title.add_theme_font_size_override("font_size", 12)
	instr_title.add_theme_color_override("font_color", Color(1.0, 0.8, 0.2))
	right_vbox.add_child(instr_title)
	
	var add_key_action = func(key_text: String, desc_text: String):
		var action_hbox = HBoxContainer.new()
		right_vbox.add_child(action_hbox)
		
		var k_lbl = Label.new()
		k_lbl.text = key_text
		k_lbl.custom_minimum_size = Vector2(60, 0)
		k_lbl.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
		k_lbl.add_theme_font_size_override("font_size", 11)
		action_hbox.add_child(k_lbl)
		
		var d_lbl = Label.new()
		d_lbl.text = desc_text
		d_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		d_lbl.add_theme_color_override("font_color", Color(0.7, 0.75, 0.85))
		d_lbl.add_theme_font_size_override("font_size", 11)
		action_hbox.add_child(d_lbl)
		
	add_key_action.call("[↑/↓]", "Select boot device priority")
	add_key_action.call("[F10]", "Save boot priority configuration & exit")
	add_key_action.call("[Mouse]", "Click option to select / save")
	
	var save_btn = Button.new()
	save_btn.name = "BIOS_Save_Button"
	save_btn.text = "Save & Exit (F10)"
	save_btn.custom_minimum_size = Vector2(180, 42)
	save_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	
	# Cyber cyan glowing button style
	var s_normal = StyleBoxFlat.new()
	s_normal.bg_color = Color(0.08, 0.3, 0.4, 0.95)
	s_normal.border_width_left = 2
	s_normal.border_width_top = 2
	s_normal.border_width_right = 2
	s_normal.border_width_bottom = 2
	s_normal.border_color = Color(0.0, 0.85, 1.0, 0.9)
	s_normal.corner_radius_top_left = 8
	s_normal.corner_radius_top_right = 8
	s_normal.corner_radius_bottom_left = 8
	s_normal.corner_radius_bottom_right = 8
	save_btn.add_theme_stylebox_override("normal", s_normal)
	save_btn.add_theme_stylebox_override("hover", s_normal)
	
	var s_pressed = s_normal.duplicate() as StyleBoxFlat
	s_pressed.bg_color = Color(0.12, 0.45, 0.6, 0.95)
	save_btn.add_theme_stylebox_override("pressed", s_pressed)
	save_btn.add_theme_color_override("font_color", Color.WHITE)
	save_btn.add_theme_font_size_override("font_size", 14)
	
	inner_vbox.add_child(save_btn)
	save_btn.pressed.connect(_on_bios_save_pressed)

func _create_usb_menu_ui() -> void:
	usb_menu_container = VBoxContainer.new()
	usb_menu_container.alignment = BoxContainer.ALIGNMENT_CENTER
	usb_menu_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	usb_menu_container.offset_top += 75
	usb_menu_container.offset_bottom += 75
	usb_menu_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	usb_menu_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	usb_menu_container.custom_minimum_size = Vector2(650, 440)
	boot_overlay.add_child(usb_menu_container)
	usb_menu_container.visible = false
	
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.98) # Dark Slate Cobalt
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.0, 0.85, 1.0, 0.8) # Tech Cyan Glow
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 15
	panel.add_theme_stylebox_override("panel", style)
	usb_menu_container.add_child(panel)
	
	var main_margin = MarginContainer.new()
	main_margin.add_theme_constant_override("margin_left", 24)
	main_margin.add_theme_constant_override("margin_right", 24)
	main_margin.add_theme_constant_override("margin_top", 20)
	main_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(main_margin)
	
	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 20)
	main_margin.add_child(inner_vbox)
	
	# Title bar
	var title = Label.new()
	title.text = "WayOS Recovery Media Setup"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	inner_vbox.add_child(title)
	
	var sep = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.0, 0.8, 1.0, 0.3)
	inner_vbox.add_child(sep)
	
	var subtitle = Label.new()
	subtitle.text = "Please select an option to proceed with WayOS diagnostics or setup:"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	inner_vbox.add_child(subtitle)
	
	# Spacer
	var spacer = Control.new()
	spacer.custom_minimum_size = Vector2(0, 15)
	inner_vbox.add_child(spacer)
	
	var make_btn_style = func(bg: Color, border: Color) -> StyleBoxFlat:
		var s = StyleBoxFlat.new()
		s.bg_color = bg
		s.border_width_left = 2
		s.border_width_top = 2
		s.border_width_right = 2
		s.border_width_bottom = 2
		s.border_color = border
		s.corner_radius_top_left = 8
		s.corner_radius_top_right = 8
		s.corner_radius_bottom_left = 8
		s.corner_radius_bottom_right = 8
		return s
		
	var clean_install_btn = Button.new()
	clean_install_btn.text = "Begin Clean Installation"
	clean_install_btn.custom_minimum_size = Vector2(350, 48)
	clean_install_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	clean_install_btn.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.2, 0.3, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	clean_install_btn.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.3, 0.45, 0.95), Color(0.0, 1.0, 1.0, 0.95)))
	clean_install_btn.add_theme_color_override("font_color", Color.WHITE)
	clean_install_btn.add_theme_font_size_override("font_size", 15)
	inner_vbox.add_child(clean_install_btn)
	clean_install_btn.pressed.connect(func():
		play_click()
		_transition_to_stage(SIM_STAGE.INSTALL_SELECT)
	)
	
	var startup_repair_btn = Button.new()
	startup_repair_btn.text = "Launch Startup Repair (Troubleshoot)"
	startup_repair_btn.custom_minimum_size = Vector2(350, 48)
	startup_repair_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	startup_repair_btn.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.2, 0.3, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	startup_repair_btn.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.3, 0.45, 0.95), Color(0.0, 1.0, 1.0, 0.95)))
	startup_repair_btn.add_theme_color_override("font_color", Color.WHITE)
	startup_repair_btn.add_theme_font_size_override("font_size", 15)
	inner_vbox.add_child(startup_repair_btn)
	startup_repair_btn.pressed.connect(func():
		play_click()
		_transition_to_stage(SIM_STAGE.REPAIR_SCAN)
	)

func _create_repair_ui() -> void:
	repair_container = VBoxContainer.new()
	repair_container.alignment = BoxContainer.ALIGNMENT_CENTER
	repair_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	repair_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	repair_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	repair_container.custom_minimum_size = Vector2(650, 440)
	boot_overlay.add_child(repair_container)
	repair_container.visible = false
	
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.98) # Dark Slate Cobalt
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.0, 0.85, 1.0, 0.8) # Tech Cyan Glow
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 15
	panel.add_theme_stylebox_override("panel", style)
	repair_container.add_child(panel)
	
	var main_margin = MarginContainer.new()
	main_margin.add_theme_constant_override("margin_left", 24)
	main_margin.add_theme_constant_override("margin_right", 24)
	main_margin.add_theme_constant_override("margin_top", 20)
	main_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(main_margin)
	
	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 20)
	main_margin.add_child(inner_vbox)
	
	# Title bar
	var title = Label.new()
	title.text = "WayOS Startup Repair"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	inner_vbox.add_child(title)
	
	var sep = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.0, 0.8, 1.0, 0.3)
	inner_vbox.add_child(sep)
	
	repair_status_label = Label.new()
	repair_status_label.text = "Diagnosing PC... Scanning system files for errors."
	repair_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	repair_status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	repair_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	repair_status_label.add_theme_font_size_override("font_size", 14)
	repair_status_label.add_theme_color_override("font_color", Color.WHITE)
	inner_vbox.add_child(repair_status_label)
	
	repair_progress_bar = ProgressBar.new()
	repair_progress_bar.custom_minimum_size = Vector2(0, 32)
	
	var progress_bg = StyleBoxFlat.new()
	progress_bg.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	progress_bg.corner_radius_top_left = 6
	progress_bg.corner_radius_top_right = 6
	progress_bg.corner_radius_bottom_left = 6
	progress_bg.corner_radius_bottom_right = 6
	repair_progress_bar.add_theme_stylebox_override("background", progress_bg)
	
	var progress_fill = StyleBoxFlat.new()
	progress_fill.bg_color = Color(0.0, 0.85, 1.0, 0.9)
	progress_fill.corner_radius_top_left = 6
	progress_fill.corner_radius_top_right = 6
	progress_fill.corner_radius_bottom_left = 6
	progress_fill.corner_radius_bottom_right = 6
	repair_progress_bar.add_theme_stylebox_override("fill", progress_fill)
	inner_vbox.add_child(repair_progress_bar)
	
	repair_progress_label = Label.new()
	repair_progress_label.text = "Scanning directory structure..."
	repair_progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	repair_progress_label.add_theme_font_size_override("font_size", 13)
	repair_progress_label.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	inner_vbox.add_child(repair_progress_label)
	
	var make_btn_style = func(bg: Color, border: Color) -> StyleBoxFlat:
		var s = StyleBoxFlat.new()
		s.bg_color = bg
		s.border_width_left = 2
		s.border_width_top = 2
		s.border_width_right = 2
		s.border_width_bottom = 2
		s.border_color = border
		s.corner_radius_top_left = 8
		s.corner_radius_top_right = 8
		s.corner_radius_bottom_left = 8
		s.corner_radius_bottom_right = 8
		return s
		
	repair_back_btn = Button.new()
	repair_back_btn.text = "Back to Recovery Menu"
	repair_back_btn.custom_minimum_size = Vector2(250, 42)
	repair_back_btn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	repair_back_btn.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.2, 0.3, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	repair_back_btn.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.3, 0.45, 0.95), Color(0.0, 1.0, 1.0, 0.95)))
	repair_back_btn.add_theme_color_override("font_color", Color.WHITE)
	repair_back_btn.visible = false
	inner_vbox.add_child(repair_back_btn)
	repair_back_btn.pressed.connect(func():
		play_click()
		_transition_to_stage(SIM_STAGE.USB_MENU)
	)

func _create_install_ui() -> void:
	install_container = VBoxContainer.new()
	install_container.alignment = BoxContainer.ALIGNMENT_CENTER
	install_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	install_container.offset_top += 75
	install_container.offset_bottom += 75
	install_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	install_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	install_container.custom_minimum_size = Vector2(650, 440)
	boot_overlay.add_child(install_container)
	install_container.visible = false
	
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.04, 0.05, 0.08, 0.98) # Dark Slate Cobalt
	style.border_width_left = 2
	style.border_width_right = 2
	style.border_width_top = 2
	style.border_width_bottom = 2
	style.border_color = Color(0.0, 0.85, 1.0, 0.8) # Tech Cyan Glow
	style.corner_radius_top_left = 16
	style.corner_radius_top_right = 16
	style.corner_radius_bottom_left = 16
	style.corner_radius_bottom_right = 16
	style.shadow_color = Color(0, 0, 0, 0.5)
	style.shadow_size = 15
	panel.add_theme_stylebox_override("panel", style)
	install_container.add_child(panel)
	
	var main_margin = MarginContainer.new()
	main_margin.add_theme_constant_override("margin_left", 24)
	main_margin.add_theme_constant_override("margin_right", 24)
	main_margin.add_theme_constant_override("margin_top", 20)
	main_margin.add_theme_constant_override("margin_bottom", 20)
	panel.add_child(main_margin)
	
	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 16)
	main_margin.add_child(inner_vbox)
	
	# Title bar
	var title = Label.new()
	title.text = "WayOS Setup Wizard"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	inner_vbox.add_child(title)
	
	var sep = ColorRect.new()
	sep.custom_minimum_size = Vector2(0, 2)
	sep.color = Color(0.0, 0.8, 1.0, 0.3)
	inner_vbox.add_child(sep)
	
	var subtitle = Label.new()
	subtitle.text = "Select a target storage partition for installation:"
	subtitle.add_theme_font_size_override("font_size", 13)
	subtitle.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0))
	inner_vbox.add_child(subtitle)
	
	disk_selection_list = ItemList.new()
	disk_selection_list.custom_minimum_size = Vector2(0, 120)
	
	var list_bg_style = StyleBoxFlat.new()
	list_bg_style.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	list_bg_style.border_width_left = 1
	list_bg_style.border_width_right = 1
	list_bg_style.border_width_top = 1
	list_bg_style.border_width_bottom = 1
	list_bg_style.border_color = Color(0.0, 0.8, 1.0, 0.3)
	list_bg_style.corner_radius_top_left = 8
	list_bg_style.corner_radius_top_right = 8
	list_bg_style.corner_radius_bottom_left = 8
	list_bg_style.corner_radius_bottom_right = 8
	disk_selection_list.add_theme_stylebox_override("panel", list_bg_style)
	
	var list_selected_style = StyleBoxFlat.new()
	list_selected_style.bg_color = Color(0.0, 0.4, 0.6, 0.45)
	list_selected_style.border_width_left = 3
	list_selected_style.border_color = Color(0.0, 0.85, 1.0, 0.9)
	disk_selection_list.add_theme_stylebox_override("selected", list_selected_style)
	disk_selection_list.add_theme_stylebox_override("selected_focus", list_selected_style)
	disk_selection_list.add_theme_color_override("font_selected_color", Color.WHITE)
	disk_selection_list.add_theme_color_override("font_color", Color(0.7, 0.8, 0.9))
	disk_selection_list.add_theme_font_size_override("font_size", 13)
	
	inner_vbox.add_child(disk_selection_list)
	
	install_status_lbl = Label.new()
	install_status_lbl.text = "Please select the SSD and click Format to prepare it."
	install_status_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	install_status_lbl.add_theme_font_size_override("font_size", 12)
	install_status_lbl.add_theme_color_override("font_color", Color.YELLOW)
	install_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner_vbox.add_child(install_status_lbl)
	
	# Buttons
	var btn_hbox = HBoxContainer.new()
	btn_hbox.alignment = BoxContainer.ALIGNMENT_CENTER
	btn_hbox.add_theme_constant_override("separation", 20)
	inner_vbox.add_child(btn_hbox)
	
	var make_btn_style = func(bg: Color, border: Color) -> StyleBoxFlat:
		var s = StyleBoxFlat.new()
		s.bg_color = bg
		s.border_width_left = 2
		s.border_width_top = 2
		s.border_width_right = 2
		s.border_width_bottom = 2
		s.border_color = border
		s.corner_radius_top_left = 8
		s.corner_radius_top_right = 8
		s.corner_radius_bottom_left = 8
		s.corner_radius_bottom_right = 8
		return s
		
	format_btn = Button.new()
	format_btn.text = "Format Partition"
	format_btn.custom_minimum_size = Vector2(180, 42)
	format_btn.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.2, 0.3, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	format_btn.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.3, 0.45, 0.95), Color(0.0, 1.0, 1.0, 0.95)))
	format_btn.add_theme_color_override("font_color", Color.WHITE)
	btn_hbox.add_child(format_btn)
	format_btn.pressed.connect(_on_format_pressed)
	
	delete_btn = Button.new()
	delete_btn.text = "Delete Partition"
	delete_btn.custom_minimum_size = Vector2(180, 42)
	delete_btn.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.2, 0.3, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	delete_btn.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.3, 0.45, 0.95), Color(0.0, 1.0, 1.0, 0.95)))
	delete_btn.add_theme_color_override("font_color", Color.WHITE)
	btn_hbox.add_child(delete_btn)
	delete_btn.pressed.connect(_on_delete_pressed)
	
	install_button = Button.new()
	install_button.text = "Begin WayOS Installation"
	install_button.custom_minimum_size = Vector2(220, 42)
	install_button.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.35, 0.2, 0.95), Color(0.0, 1.0, 0.5, 0.9)))
	install_button.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.12, 0.5, 0.28, 0.95), Color(0.0, 1.0, 0.6, 0.95)))
	install_button.add_theme_color_override("font_color", Color.WHITE)
	install_button.visible = true
	btn_hbox.add_child(install_button)
	install_button.pressed.connect(_on_install_os_pressed)
	
	progress_bar = ProgressBar.new()
	progress_bar.custom_minimum_size = Vector2(0, 32)
	progress_bar.visible = false
	
	# Premium cyan progress bar theme
	var progress_bg = StyleBoxFlat.new()
	progress_bg.bg_color = Color(0.06, 0.08, 0.12, 0.9)
	progress_bg.corner_radius_top_left = 6
	progress_bg.corner_radius_top_right = 6
	progress_bg.corner_radius_bottom_left = 6
	progress_bg.corner_radius_bottom_right = 6
	progress_bar.add_theme_stylebox_override("background", progress_bg)
	
	var progress_fill = StyleBoxFlat.new()
	progress_fill.bg_color = Color(0.0, 0.85, 1.0, 0.9)
	progress_fill.corner_radius_top_left = 6
	progress_fill.corner_radius_top_right = 6
	progress_fill.corner_radius_bottom_left = 6
	progress_fill.corner_radius_bottom_right = 6
	progress_bar.add_theme_stylebox_override("fill", progress_fill)
	
	inner_vbox.add_child(progress_bar)
	
	progress_label = Label.new()
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_label.add_theme_font_size_override("font_size", 13)
	progress_label.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	progress_label.visible = false
	inner_vbox.add_child(progress_label)
	
	restart_button = Button.new()
	restart_button.text = "Restart Workstation"
	restart_button.custom_minimum_size = Vector2(220, 42)
	restart_button.add_theme_stylebox_override("normal", make_btn_style.call(Color(0.08, 0.22, 0.35, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	restart_button.add_theme_stylebox_override("hover", make_btn_style.call(Color(0.08, 0.22, 0.35, 0.95), Color(0.0, 0.85, 1.0, 0.9)))
	restart_button.add_theme_color_override("font_color", Color.WHITE)
	restart_button.visible = false
	btn_hbox.add_child(restart_button)
	restart_button.pressed.connect(_on_install_restart_pressed)

func _create_welcome_ui() -> void:
	welcome_container = VBoxContainer.new()
	welcome_container.alignment = BoxContainer.ALIGNMENT_CENTER
	welcome_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	welcome_container.offset_top += 80
	welcome_container.offset_bottom += 80
	welcome_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	welcome_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	welcome_container.custom_minimum_size = Vector2(400, 320)
	boot_overlay.add_child(welcome_container)
	welcome_container.visible = false
	
	var panel = PanelContainer.new()
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0.03, 0.04, 0.07, 0.75) # Glassmorphic translucent dark background
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	style.border_color = Color(1.0, 1.0, 1.0, 0.15) # Thin glass border
	style.corner_radius_top_left = 20
	style.corner_radius_top_right = 20
	style.corner_radius_bottom_left = 20
	style.corner_radius_bottom_right = 20
	style.shadow_color = Color(0, 0, 0, 0.6)
	style.shadow_size = 25
	panel.add_theme_stylebox_override("panel", style)
	welcome_container.add_child(panel)
	
	var margin = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 30)
	margin.add_theme_constant_override("margin_bottom", 30)
	panel.add_child(margin)
	
	var inner_vbox = VBoxContainer.new()
	inner_vbox.add_theme_constant_override("separation", 20)
	margin.add_child(inner_vbox)
	
	var title = Label.new()
	title.name = "WelcomeTitle"
	title.text = "WELCOME TO WAYOS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 24)
	title.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0))
	inner_vbox.add_child(title)
	welcome_title = title
	
	username_input = LineEdit.new()
	username_input.placeholder_text = "Enter a username..."
	username_input.alignment = HORIZONTAL_ALIGNMENT_CENTER
	username_input.custom_minimum_size = Vector2(250, 42)
	
	# Styled line edit
	var le_style = StyleBoxFlat.new()
	le_style.bg_color = Color(0.05, 0.07, 0.1, 0.8)
	le_style.border_width_bottom = 2
	le_style.border_color = Color(0.2, 0.3, 0.4, 0.5)
	le_style.corner_radius_top_left = 6
	le_style.corner_radius_top_right = 6
	username_input.add_theme_stylebox_override("normal", le_style)
	
	var le_focus = le_style.duplicate() as StyleBoxFlat
	le_focus.border_color = Color(0.0, 0.85, 1.0, 0.9)
	username_input.add_theme_stylebox_override("focus", le_focus)
	
	username_input.add_theme_color_override("font_color", Color.WHITE)
	username_input.add_theme_font_size_override("font_size", 14)
	inner_vbox.add_child(username_input)
	
	enter_button = Button.new()
	enter_button.text = "Setup Profile"
	enter_button.custom_minimum_size = Vector2(180, 40)
	
	var btn_style = StyleBoxFlat.new()
	btn_style.bg_color = Color(0.08, 0.3, 0.4, 0.95)
	btn_style.border_width_left = 2
	btn_style.border_width_top = 2
	btn_style.border_width_right = 2
	btn_style.border_width_bottom = 2
	btn_style.border_color = Color(0.0, 0.85, 1.0, 0.9)
	btn_style.corner_radius_top_left = 8
	btn_style.corner_radius_top_right = 8
	btn_style.corner_radius_bottom_left = 8
	btn_style.corner_radius_bottom_right = 8
	enter_button.add_theme_stylebox_override("normal", btn_style)
	enter_button.add_theme_stylebox_override("hover", btn_style)
	enter_button.add_theme_color_override("font_color", Color.WHITE)
	inner_vbox.add_child(enter_button)
	enter_button.pressed.connect(_on_welcome_enter_pressed)

func _input(event):
	if event is InputEventKey and event.pressed:
		print("[Monitor Interaction Input] Key pressed: keycode=", event.keycode, 
			" (", OS.get_keycode_string(event.keycode), ") physical_keycode=", event.physical_keycode, 
			" (", OS.get_keycode_string(event.physical_keycode), ") sim_stage=", sim_stage)
			
		# Exiting the monitor view on pressing E (remain standing exactly in front of desk)
		if event.keycode == KEY_E or event.physical_keycode == KEY_E:
			if username_input and username_input.has_focus() and username_input.text.strip_edges() != "":
				# If typing the name (e.g. typing the 'e' in 'Marie'), let it type normally instead of exiting!
				pass
			else:
				print("[Monitor Interaction] E pressed. Exiting monitor view...")
				_on_back_pressed()
				return
			
		if sim_stage == SIM_STAGE.BOOT or sim_stage == SIM_STAGE.RESTARTING:
			if not is_in_boot_phase:
				print("[Monitor Interaction] BIOS key ignored: not in boot loading screen phase.")
				return
				
			# Boot loading stage: BIOS can only be entered by F12 or DEL keys
			var is_bios_key = event.keycode == KEY_F12 or event.keycode == KEY_DELETE or \
				event.physical_keycode == KEY_F12 or event.physical_keycode == KEY_DELETE
				
			if is_bios_key:
				print("[Monitor Interaction] BIOS access key matched. Transitioning to BIOS...")
				play_click()
				_transition_to_stage(SIM_STAGE.BIOS)
				
		elif sim_stage == SIM_STAGE.BIOS:
			if event.keycode == KEY_F10 or event.physical_keycode == KEY_F10:
				print("[Monitor Interaction] F10 pressed inside BIOS. Saving and exiting BIOS...")
				_on_bios_save_pressed()

func _transition_to_stage(stage: SIM_STAGE) -> void:
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	
	if is_instance_valid(fade_rect):
		fade_rect.mouse_filter = Control.MOUSE_FILTER_STOP
		fade_rect.move_to_front()
		
		var tween = create_tween()
		tween.tween_property(fade_rect, "color:a", 1.0, 0.25)
		tween.tween_callback(func():
			_perform_stage_switch(stage)
		)
		tween.tween_property(fade_rect, "color:a", 0.0, 0.25)
		tween.tween_callback(func():
			fade_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		)
	else:
		_perform_stage_switch(stage)

func _perform_stage_switch(stage: SIM_STAGE) -> void:
	sim_stage = stage
	
	if bsod_tween:
		bsod_tween.kill()
		bsod_tween = null
		
	# Reset background color in case it was set to blue by BSOD
	if is_instance_valid(boot_overlay):
		for child in boot_overlay.get_children():
			if child is ColorRect and child.name != "FadeOverlay":
				child.color = Color.BLACK
	
	bios_container.visible = false
	var save_btn = bios_container.find_child("BIOS_Save_Button", true, false) if bios_container else null
	if save_btn: save_btn.visible = false
	install_container.visible = false
	welcome_container.visible = false
	loading_spinner.visible = false
	center_message.text = ""
	boot_label.text = ""
	boot_label.add_theme_color_override("font_color", Color.WHITE)
	
	if usb_menu_container: usb_menu_container.visible = false
	if repair_container: repair_container.visible = false
	
	match stage:
		SIM_STAGE.BOOT, SIM_STAGE.RESTARTING:
			# Ensure any old BootRestartButton is hidden
			var old_btn = boot_overlay.get_node_or_null("BootRestartButton")
			if old_btn: old_btn.visible = false
			
			is_in_boot_phase = true
			boot_bg.texture = load("res://assets/Screens/BOOT SCREEN.png")
			center_message.text = ""
			boot_label.text = "F12 / DEL BIOS"
			boot_label.add_theme_color_override("font_color", Color.WHITE)
			loading_spinner.visible = false
			
			# BSOD check: If Quest 2 and OS is not installed and first boot priority is SSD/HDD (not USB)
			if Global.is_simulator_mode and Global.active_simulator_quest == 2 and not Global.is_os_installed:
				if not ("USB" in Global.bios_boot_device):
					Global.seen_blue_screen_loop = true
					_run_bsod_loop()
					return
					
			show_sophie_guidance("")
			
			var boot_tween = create_tween()
			boot_tween.tween_interval(3.0)
			boot_tween.tween_callback(func():
				if sim_stage != stage:
					return
					
				is_in_boot_phase = false
				boot_label.text = ""
				
				# Loading Screen
				boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
				center_message.text = "Starting"
				loading_spinner.visible = true
				
				var load_tween = create_tween()
				load_tween.tween_interval(2.0)
				load_tween.tween_callback(func():
					if sim_stage != stage:
						return
						
					loading_spinner.visible = false
					
					if "USB" in Global.bios_boot_device:
						if Global.usb_quest_state == 3:
							if Global.is_os_installed:
								_transition_to_stage(SIM_STAGE.INSTALL_SELECT)
							else:
								# Boot to OS Installer Recovery Menu
								_transition_to_stage(SIM_STAGE.USB_MENU)
						else:
							# USB is selected but not inserted physically!
							is_in_boot_phase = false
							boot_bg.texture = null
							center_message.text = "Reboot and Select proper Boot device\nor Insert Boot Media in selected Boot device and press a key"
							boot_label.text = "No bootable device found. Recovery USB is not inserted."
							boot_label.add_theme_color_override("font_color", Color.RED)
							show_sophie_guidance("The BIOS is configured to boot from USB, but the recovery USB is missing. Go back to the classroom, open your System Inventory [I], select 'Use' on the USB drive, and plug it in.", "hmm")
							_show_bios_restart_button()
					else:
						# Booting from SSD or HDD
						if Global.is_os_installed:
							# Boot to installed OS
							_transition_to_stage(SIM_STAGE.WELCOME)
						else:
							# SSD is selected but no OS is installed!
							is_in_boot_phase = false
							boot_bg.texture = null
							center_message.text = "An operating system wasn't found. Try disconnecting any drives that don't contain an operating system.\nPress Ctrl+Alt+Del to restart"
							boot_label.text = "No operating system found on target disk."
							boot_label.add_theme_color_override("font_color", Color.RED)
							show_sophie_guidance("There is no operating system on this drive yet. We need to boot from the recovery USB drive. Click 'Restart PC' and enter the BIOS to select USB.", "hmm")
							_show_bios_restart_button()
				)
			)
			
		SIM_STAGE.BIOS:
			boot_bg.texture = load("res://assets/Screens/BIOS SCREEN.png")
			bios_container.visible = true
			var sb = bios_container.find_child("BIOS_Save_Button", true, false) if bios_container else null
			if sb: sb.visible = true
			
			# Show Boot Manager with USB, SSD, HDD options
			if bios_item_list:
				bios_item_list.clear()
				bios_item_list.add_item("USB: WayOS 1.0 Recovery Drive")
				bios_item_list.add_item("SSD: WayFast 128GB SATA SSD")
				bios_item_list.add_item("HDD: WayStore 552GB SATA HDD")
				
				# Load the previously saved boot device, or fallback to SSD (index 1)
				var saved_device = Global.bios_boot_device
				if "SSD" in saved_device:
					bios_item_list.select(1)
				elif "HDD" in saved_device:
					bios_item_list.select(2)
				elif "USB" in saved_device:
					bios_item_list.select(0)
				else:
					bios_item_list.select(1)
			
			show_sophie_guidance("Select 'USB: WayOS 1.0 Recovery Drive' in the Boot Option Priorities below to boot from your installer USB, then click the 'Save & Exit' button at the bottom.", "default")
			
		SIM_STAGE.USB_MENU:
			boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
			if usb_menu_container: usb_menu_container.visible = true
			show_sophie_guidance("We've successfully booted from the recovery USB! Try running 'Startup Repair' to see if the system can diagnose and repair the corrupted boot files automatically.", "default")
			
		SIM_STAGE.REPAIR_SCAN:
			boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
			if repair_container: repair_container.visible = true
			if repair_status_label:
				repair_status_label.text = "Diagnosing PC... Scanning system files for corruptions."
				repair_status_label.add_theme_color_override("font_color", Color.WHITE)
			if repair_progress_bar:
				repair_progress_bar.visible = true
				repair_progress_bar.value = 0
			if repair_progress_label:
				repair_progress_label.visible = true
				repair_progress_label.text = "Initializing directory scan..."
			if repair_back_btn:
				repair_back_btn.visible = false
				
			show_sophie_guidance("Startup Repair is scanning the drive's system files for corruptions...", "default")
			
			var repair_tween = create_tween()
			repair_tween.tween_property(repair_progress_bar, "value", 100.0, 3.0)
			
			for i in range(1, 101):
				var t = float(i) / 100.0 * 3.0
				repair_tween.parallel().tween_callback(func():
					var pct = int(repair_progress_bar.value)
					var step_text = ""
					if pct < 30:
						step_text = "Scanning filesystem directory structure... %d%%" % pct
					elif pct < 60:
						step_text = "Checking system32/drivers/ system files... %d%%" % pct
					elif pct < 90:
						step_text = "Verifying kernel core binaries... %d%%" % pct
					else:
						step_text = "Analyzing boot sector master record... %d%%" % pct
					if repair_progress_label:
						repair_progress_label.text = step_text
				).set_delay(t)
				
			repair_tween.chain().tween_callback(func():
				_transition_to_stage(SIM_STAGE.REPAIR_FAIL)
			)
			
		SIM_STAGE.REPAIR_FAIL:
			boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
			if repair_container: repair_container.visible = true
			if repair_progress_bar:
				repair_progress_bar.visible = false
			if repair_progress_label:
				repair_progress_label.visible = false
			if repair_status_label:
				repair_status_label.text = "Startup Repair could not repair your PC.\n\nDiagnosis: Severe system file corruption was detected in '/system32/drivers/ntfs.sys'. The operating system filesystem is corrupted and cannot boot.\n\nRecommendation: Proceed with a clean installation of WayOS to rebuild the operating system partitions."
				repair_status_label.add_theme_color_override("font_color", Color(1.0, 0.4, 0.4))
			if repair_back_btn:
				repair_back_btn.visible = true
			
			show_sophie_guidance("Ah, the NTFS.sys system file corruption is too severe for the repair tool to fix. We need to go back and perform a clean reinstallation of WayOS instead.", "hmm")

		SIM_STAGE.INSTALL_SELECT:
			boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
			install_container.visible = true
			disk_selection_list.visible = true
			
			if Global.is_os_installed:
				if install_status_lbl:
					install_status_lbl.visible = true
					install_status_lbl.text = "WayOS is already installed. Please remove the USB drive or change the boot priority in BIOS to SSD."
					install_status_lbl.add_theme_color_override("font_color", Color.YELLOW)
				if format_btn: format_btn.visible = false
				if delete_btn: delete_btn.visible = false
				if install_button: install_button.visible = false
				if progress_bar: progress_bar.visible = false
				if progress_label: progress_label.visible = false
				if restart_button: restart_button.visible = true
				
				show_sophie_guidance("The operating system is already installed! But the PC booted back into the installer because USB is still the first boot device. Click 'Restart Workstation' and press [F12] or [DEL] to enter the BIOS and select SSD.", "hmm")
			else:
				if install_status_lbl:
					install_status_lbl.visible = true
					if is_ssd_formatted or is_ssd_deleted:
						install_status_lbl.text = "SSD partition prepared successfully. Select the partition and click Begin WayOS Installation."
						install_status_lbl.add_theme_color_override("font_color", Color.GREEN)
					else:
						install_status_lbl.text = "Please select 'Drive 0 Partition 2' and format or delete it to clear the corrupted filesystem."
						install_status_lbl.add_theme_color_override("font_color", Color.YELLOW)
				if format_btn:
					format_btn.visible = true
					format_btn.disabled = false
				if delete_btn:
					delete_btn.visible = true
					delete_btn.disabled = false
				if install_button:
					install_button.visible = true
				progress_bar.visible = false
				progress_label.visible = false
				restart_button.visible = false
				
				disk_selection_list.clear()
				disk_selection_list.add_item("Drive 0 Partition 1: System Reserved (100 MB) [Healthy]")
				
				if is_ssd_formatted:
					disk_selection_list.add_item("Drive 0 Partition 2: WayOS System (119.9 GB) [Formatted - Empty]")
				elif is_ssd_deleted:
					disk_selection_list.add_item("Drive 0 Unallocated Space (120.0 GB)")
				else:
					disk_selection_list.add_item("Drive 0 Partition 2: WayOS System (119.9 GB) [Corrupted Filesystem]")
					
				disk_selection_list.add_item("Drive 1 Partition 1: WayStore Data (552.0 GB) [Healthy]")
				disk_selection_list.select(1)
				
				if is_ssd_formatted or is_ssd_deleted:
					show_sophie_guidance("Perfect! The SSD partition has been cleaned. Select it and click 'Begin WayOS Installation' to install a fresh system.", "happy-pose")
				else:
					show_sophie_guidance("Select 'Drive 0 Partition 2: WayOS System (119.9 GB) [Corrupted Filesystem]' as your destination partition, then click 'Format Partition' or 'Delete Partition' to prepare it.", "default")
				
		SIM_STAGE.WELCOME:
			boot_bg.texture = load("res://assets/Screens/WELCOME SCREEN.png")
			welcome_container.visible = true
			
			if welcome_title:
				if Global.player_name != "":
					welcome_title.text = "Welcome " + Global.player_name
					username_input.visible = false
					enter_button.visible = false
					
					# HDD delay factor
					var delay = 1.0
					if Global.os_installed_disk == "HDD":
						delay += 1.0
						
					var t = create_tween()
					t.tween_interval(delay)
					t.tween_callback(func(): _transition_to_stage(SIM_STAGE.MAIN))
				else:
					welcome_title.text = "Welcome"
					username_input.visible = true
					username_input.text = ""
					enter_button.visible = true
					username_input.grab_focus()
			
			show_sophie_guidance("Type your desired username in the name field, then click 'Setup Profile' to set up your user account.", "default")
				
		SIM_STAGE.MAIN:
			Global.is_os_installed = true
			boot_overlay.visible = false
			$Desktop.visible = true
			$Taskbar.visible = true
			
			var main_tex = load("res://assets/Screens/MAIN SCREEN.png")
			if main_tex:
				$Wallpaper.texture = main_tex
				
			show_sophie_guidance("You have successfully reformatted and restored the PC! Returning to the classroom...", "good job-pose")
			Global.os_installed_completed.emit()
			
			back_button.visible = false
			if is_instance_valid(stand_up_btn):
				stand_up_btn.visible = false
				
			var t = create_tween()
			t.tween_interval(3.0)
			t.tween_callback(func():
				Global.quest2_completed = true
				get_tree().change_scene_to_file("res://scenes/quest.tscn")
			)
	
	_update_mobile_buttons_visibility()

func _on_bios_save_pressed() -> void:
	play_click()
	var selected_items = bios_item_list.get_selected_items()
	if selected_items.size() > 0:
		var index = selected_items[0]
		var item_text = bios_item_list.get_item_text(index)
		Global.bios_boot_device = item_text
		print("[BIOS] Saved boot device: ", item_text)
		
	# Clear BIOS overlay UI elements
	bios_container.visible = false
	var save_btn = bios_container.find_child("BIOS_Save_Button", true, false) if bios_container else null
	if save_btn: save_btn.visible = false
	
	# Always restart to BOOT stage on Save & Exit
	_transition_to_stage(SIM_STAGE.BOOT)

func _on_format_pressed() -> void:
	var selected = disk_selection_list.get_selected_items()
	if selected.size() > 0:
		var idx = selected[0]
		if idx == 0:
			play_click()
			if install_status_lbl:
				install_status_lbl.text = "Error: System Reserved partition is locked. Please format the main system partition instead."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
		elif idx == 2:
			play_click()
			if install_status_lbl:
				install_status_lbl.text = "Warning: This partition contains important backup data (WayStore Data). Formatting it is blocked."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
		elif idx == 1:
			play_click()
			if format_btn: format_btn.disabled = true
			if delete_btn: delete_btn.disabled = true
			if install_button: install_button.disabled = true
			if install_status_lbl:
				install_status_lbl.text = "Formatting SSD partition..."
				install_status_lbl.add_theme_color_override("font_color", Color.CYAN)
			
			var t = create_tween()
			t.tween_interval(1.5)
			t.tween_callback(func():
				is_ssd_formatted = true
				is_ssd_deleted = false
				disk_selection_list.set_item_text(1, "Drive 0 Partition 2: WayOS System (119.9 GB) [Formatted - Empty]")
				if install_status_lbl:
					install_status_lbl.text = "SSD partition formatted successfully. Select the partition and click Begin WayOS Installation."
					install_status_lbl.add_theme_color_override("font_color", Color.GREEN)
				if format_btn: format_btn.disabled = false
				if delete_btn: delete_btn.disabled = false
				if install_button: install_button.disabled = false
				show_sophie_guidance("Perfect! The SSD partition has been formatted. Select it and click 'Begin WayOS Installation' to install a fresh system.", "happy-pose")
			)

func _on_delete_pressed() -> void:
	var selected = disk_selection_list.get_selected_items()
	if selected.size() > 0:
		var idx = selected[0]
		if idx == 0:
			play_click()
			if install_status_lbl:
				install_status_lbl.text = "Error: System Reserved partition is locked and cannot be deleted."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
		elif idx == 2:
			play_click()
			if install_status_lbl:
				install_status_lbl.text = "Warning: Deleting this backup partition will result in permanent data loss. Deletion is blocked."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
		elif idx == 1:
			play_click()
			if format_btn: format_btn.disabled = true
			if delete_btn: delete_btn.disabled = true
			if install_button: install_button.disabled = true
			if install_status_lbl:
				install_status_lbl.text = "Deleting SSD partition..."
				install_status_lbl.add_theme_color_override("font_color", Color.CYAN)
			
			var t = create_tween()
			t.tween_interval(1.5)
			t.tween_callback(func():
				is_ssd_formatted = false
				is_ssd_deleted = true
				disk_selection_list.set_item_text(1, "Drive 0 Unallocated Space (120.0 GB)")
				if install_status_lbl:
					install_status_lbl.text = "SSD partition deleted successfully. Select the unallocated space and click Begin WayOS Installation."
					install_status_lbl.add_theme_color_override("font_color", Color.GREEN)
				if format_btn: format_btn.disabled = false
				if delete_btn: delete_btn.disabled = false
				if install_button: install_button.disabled = false
				show_sophie_guidance("Perfect! The SSD partition has been deleted. Select the unallocated space and click 'Begin WayOS Installation' to install a fresh system.", "happy-pose")
			)

func _on_install_os_pressed() -> void:
	play_click()
	
	var selected_items = disk_selection_list.get_selected_items()
	if selected_items.size() > 0:
		var idx = selected_items[0]
		if idx == 0:
			if install_status_lbl:
				install_status_lbl.text = "Error: Cannot install operating system onto System Reserved partition."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
			return
		if idx == 2:
			if install_status_lbl:
				install_status_lbl.text = "Error: Installation onto backup storage is blocked to prevent data loss. Please select the SSD partition."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
			return
		if idx == 1 and not (is_ssd_formatted or is_ssd_deleted):
			if install_status_lbl:
				install_status_lbl.text = "Error: Selected partition contains a corrupted filesystem. You must format or delete the partition before installing."
				install_status_lbl.add_theme_color_override("font_color", Color.RED)
			return
			
		if idx == 1:
			Global.os_installed_disk = "SSD"
		else:
			Global.os_installed_disk = "HDD"
			
	if install_button: install_button.visible = false
	if disk_selection_list: disk_selection_list.visible = false
	if format_btn: format_btn.visible = false
	if delete_btn: delete_btn.visible = false
	if install_status_lbl: install_status_lbl.visible = false
	
	progress_bar.visible = true
	progress_label.visible = true
	progress_bar.value = 0
	progress_label.text = "Copying system files... 0%"
	
	var tween = create_tween()
	tween.tween_property(progress_bar, "value", 100.0, 3.0)\
		.set_trans(Tween.TRANS_LINEAR).set_ease(Tween.EASE_IN_OUT)
		
	for i in range(1, 101):
		var t = float(i) / 100.0 * 3.0
		tween.parallel().tween_callback(func():
			var pct = int(progress_bar.value)
			var status_text = "Installing WayOS..."
			if pct < 15:
				status_text = "Preparing drive partitions..."
			elif pct < 45:
				status_text = "Extracting system files..."
			elif pct < 75:
				status_text = "Installing core packages..."
			elif pct < 90:
				status_text = "Configuring system bootloader..."
			else:
				status_text = "Finishing installation..."
			progress_label.text = "%s %d%%" % [status_text, pct]
		).set_delay(t)
		
	tween.chain().tween_callback(func():
		progress_label.text = "Installation Completed. Rebooting in 3 seconds..."
		Global.is_os_installed = true
		if restart_button:
			restart_button.visible = false
		show_sophie_guidance("Operating system files have been installed successfully! The workstation will reboot automatically...", "happy-pose")
		
		var reboot_timer = get_tree().create_timer(3.0)
		reboot_timer.timeout.connect(func():
			_transition_to_stage(SIM_STAGE.RESTARTING)
		)
	)

func _on_install_restart_pressed() -> void:
	play_click()
	_transition_to_stage(SIM_STAGE.RESTARTING)

func _show_bios_restart_button():
	var existing = boot_overlay.get_node_or_null("BootRestartButton")
	if existing:
		existing.visible = true
		return
		
	var rst_btn = Button.new()
	rst_btn.name = "BootRestartButton"
	rst_btn.text = " Restart PC "
	rst_btn.custom_minimum_size = Vector2(160, 40)
	rst_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	rst_btn.offset_top = 100 # place it below the error message
	boot_overlay.add_child(rst_btn)
	
	var rst_style = StyleBoxFlat.new()
	rst_style.bg_color = Color(0.12, 0.16, 0.24, 0.9)
	rst_style.border_width_left = 2
	rst_style.border_width_top = 2
	rst_style.border_width_right = 2
	rst_style.border_width_bottom = 2
	rst_style.border_color = Color(0.0, 0.85, 1.0, 0.8)
	rst_style.corner_radius_top_left = 8
	rst_style.corner_radius_top_right = 8
	rst_style.corner_radius_bottom_left = 8
	rst_style.corner_radius_bottom_right = 8
	rst_btn.add_theme_stylebox_override("normal", rst_style)
	
	rst_btn.pressed.connect(func():
		play_click()
		rst_btn.visible = false
		_transition_to_stage(SIM_STAGE.BOOT)
	)

func _run_bsod_loop() -> void:
	if bsod_tween:
		bsod_tween.kill()
		
	is_in_boot_phase = true
	
	# 1. Boot screen: load for 4.0 seconds
	boot_bg.texture = load("res://assets/Screens/BOOT SCREEN.png")
	boot_label.text = "F12/DEL BIOS"
	center_message.text = ""
	loading_spinner.visible = false
	
	bsod_tween = create_tween()
	
	# Wait 4.0 seconds, then transition to Loading screen for 3.0 seconds
	bsod_tween.tween_interval(4.0)
	bsod_tween.tween_callback(func():
		is_in_boot_phase = false
		if sim_stage != SIM_STAGE.BOOT: return
		boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
		boot_label.text = ""
		center_message.text = "Starting"
		loading_spinner.visible = true
	)
	
	# Wait 3.0 seconds, then transition to Blue Screen for 3.0 seconds
	bsod_tween.tween_interval(3.0)
	bsod_tween.tween_callback(func():
		if sim_stage != SIM_STAGE.BOOT: return
		# Blue Screen of Death using the actual BLUE SCREEN.png texture!
		boot_bg.texture = load("res://assets/Screens/BLUE SCREEN.png")
		center_message.text = ""
		boot_label.text = ""
		loading_spinner.visible = false
	)
	
	# Wait 3.0 seconds, then restart!
	bsod_tween.tween_interval(3.0)
	bsod_tween.tween_callback(func():
		if sim_stage != SIM_STAGE.BOOT: return
		# Restart the loop!
		_run_bsod_loop()
	)

func _on_welcome_enter_pressed() -> void:
	play_click()
	var entered_name = username_input.text.strip_edges()
	if entered_name == "":
		entered_name = "User"
	Global.player_name = entered_name
	
	welcome_container.visible = false
	center_message.text = "Loading profile..."
	loading_spinner.visible = true
	
	var delay = 2.0
	if Global.os_installed_disk == "HDD":
		delay += 1.0
		
	var t = create_tween()
	t.tween_interval(delay)
	t.tween_callback(func():
		_transition_to_stage(SIM_STAGE.MAIN)
	)

func _on_start_menu_shutdown_pressed() -> void:
	play_click()
	$StartMenu.visible = false
	
	boot_overlay.visible = true
	boot_overlay.move_to_front()
	boot_bg.texture = load("res://assets/Screens/LOADING SCREEN.png")
	center_message.text = "Shutting down..."
	loading_spinner.visible = true
	
	var delay = 2.0
	if Global.os_installed_disk == "HDD":
		delay += 1.0
		
	var t = create_tween()
	t.tween_interval(delay)
	t.tween_callback(func():
		center_message.text = ""
		loading_spinner.visible = false
		boot_bg.texture = null
		
		var black_color = ColorRect.new()
		black_color.color = Color.BLACK
		black_color.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		boot_overlay.add_child(black_color)
		
		Global.is_pc_power_on = false
		
		var disconnect_btn = Button.new()
		disconnect_btn.text = " DISCONNECT FROM TERMINAL "
		disconnect_btn.custom_minimum_size = Vector2(250, 50)
		disconnect_btn.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		boot_overlay.add_child(disconnect_btn)
		disconnect_btn.pressed.connect(func():
			play_click()
			_on_back_pressed(true)
		)
	)

func _on_start_menu_restart_pressed() -> void:
	play_click()
	$StartMenu.visible = false
	
	boot_overlay.visible = true
	boot_overlay.move_to_front()
	_transition_to_stage(SIM_STAGE.RESTARTING)

func show_sophie_guidance(text: String, _pose_name: String = "default", is_warning: bool = false) -> void:
	# If Quest 2 and it's a regular tutorial instruction, do not show it!
	if Global.is_simulator_mode and Global.active_simulator_quest == 2 and not is_warning:
		return
		
	if not Global.is_tutorial_mode and not (Global.is_simulator_mode and Global.active_simulator_quest == 2):
		return
		
	if text == "":
		if is_instance_valid(sophie_guidance_box):
			sophie_guidance_box.visible = false
		TTSManager.stop()
		return
		
	var text_lbl: Label = null
	if not is_instance_valid(sophie_guidance_box):
		sophie_guidance_box = PanelContainer.new()
		sophie_guidance_box.name = "SophieGuidanceBox"
		sophie_guidance_box.custom_minimum_size = Vector2(280, 160)
		
		# Set layout preset to center left on the screen
		sophie_guidance_box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_LEFT)
		sophie_guidance_box.size = Vector2(280, 160)
		sophie_guidance_box.offset_left = 40
		sophie_guidance_box.offset_right = 320
		sophie_guidance_box.offset_top = -80
		sophie_guidance_box.offset_bottom = 80
		sophie_guidance_box.grow_vertical = Control.GROW_DIRECTION_BOTH
		sophie_guidance_box.grow_horizontal = Control.GROW_DIRECTION_END
		
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.06, 0.08, 0.15, 0.92) # Dark translucent
		style.border_width_left = 2
		style.border_width_right = 2
		style.border_width_top = 2
		style.border_width_bottom = 2
		style.border_color = Color(0.0, 0.85, 1.0, 0.8) # Neon Cyan
		style.corner_radius_top_left = 12
		style.corner_radius_top_right = 12
		style.corner_radius_bottom_left = 12
		style.corner_radius_bottom_right = 12
		style.shadow_color = Color(0, 0, 0, 0.4)
		style.shadow_size = 8
		style.content_margin_left = 14
		style.content_margin_right = 14
		style.content_margin_top = 12
		style.content_margin_bottom = 12
		sophie_guidance_box.add_theme_stylebox_override("panel", style)
		
		add_child(sophie_guidance_box)
		
		# Vertical layout
		var vbox_main = VBoxContainer.new()
		vbox_main.add_theme_constant_override("separation", 10)
		vbox_main.alignment = BoxContainer.ALIGNMENT_CENTER
		sophie_guidance_box.add_child(vbox_main)
		
		# Name Label
		var name_lbl = Label.new()
		name_lbl.text = "Ms. Sophie"
		name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		name_lbl.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
		name_lbl.add_theme_font_size_override("font_size", 14)
		vbox_main.add_child(name_lbl)
		
		# Text Label
		text_lbl = Label.new()
		text_lbl.name = "DialogueText"
		text_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text_lbl.add_theme_font_size_override("font_size", 13)
		text_lbl.add_theme_color_override("font_color", Color.WHITE)
		vbox_main.add_child(text_lbl)
	else:
		# Use false for the third parameter (owned) so it looks up programmatically added nodes!
		text_lbl = sophie_guidance_box.find_child("DialogueText", true, false) as Label
		
	sophie_guidance_box.visible = true
	sophie_guidance_box.move_to_front()
	
	if text_lbl:
		text_lbl.text = text

	TTSManager.stop()
	var regex = RegEx.new()
	regex.compile("\\[.*?\\]")
	var clean_text = regex.sub(text, "", true)
	
	TTSManager.speak(clean_text, "sophie")
 
func _setup_mobile_exit_button() -> void:
	if not Global.is_mobile:
		return
		
	var cl = CanvasLayer.new()
	cl.name = "MobileExitMonitorLayer"
	cl.layer = 100
	add_child(cl)
	
	# Stand Up Button (Top Left)
	stand_up_btn = Button.new()
	stand_up_btn.name = "MobileStandUpButton"
	stand_up_btn.custom_minimum_size = Vector2(80, 80)
	stand_up_btn.pivot_offset = Vector2(80, 80) / 2.0
	var back_icon = load("res://assets/UI ICONS/Back Icon.png")
	if back_icon:
		stand_up_btn.icon = back_icon
		stand_up_btn.expand_icon = true
		stand_up_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stand_up_btn.text = ""
	else:
		stand_up_btn.text = "Back"
	
	stand_up_btn.anchor_left = 1.0
	stand_up_btn.anchor_right = 1.0
	stand_up_btn.anchor_top = 1.0
	stand_up_btn.anchor_bottom = 1.0
	stand_up_btn.offset_left = -100
	stand_up_btn.offset_top = -100
	stand_up_btn.offset_right = -20
	stand_up_btn.offset_bottom = -20
	
	var su_style = StyleBoxFlat.new()
	su_style.bg_color = Color.WHITE
	su_style.border_width_left = 2
	su_style.border_width_top = 2
	su_style.border_width_right = 2
	su_style.border_width_bottom = 2
	su_style.border_color = Color(0.0, 0.85, 1.0, 0.8)
	su_style.corner_radius_top_left = 40
	su_style.corner_radius_top_right = 40
	su_style.corner_radius_bottom_left = 40
	su_style.corner_radius_bottom_right = 40
	su_style.anti_aliasing = true
	stand_up_btn.add_theme_stylebox_override("normal", su_style)
	stand_up_btn.add_theme_stylebox_override("hover", su_style)
	
	var su_pressed = su_style.duplicate()
	su_pressed.bg_color = Color(0.9, 0.9, 0.9)
	stand_up_btn.add_theme_stylebox_override("pressed", su_pressed)
	
	stand_up_btn.icon_modulate = Color.BLACK
	stand_up_btn.add_theme_color_override("font_color", Color.BLACK)
	stand_up_btn.add_theme_font_size_override("font_size", 16)
	
	stand_up_btn.pressed.connect(func():
		play_click()
		_on_back_pressed(true)
	)
	
	cl.add_child(stand_up_btn)
	_update_mobile_buttons_visibility()
 
func _update_mobile_buttons_visibility() -> void:
	if not Global.is_mobile:
		return
		
	if is_instance_valid(stand_up_btn):
		stand_up_btn.visible = (sim_stage != SIM_STAGE.MAIN)

func _style_desktop_icon_buttons() -> void:
	var buttons = [os_icon, net_icon, srv_icon, term_icon, bin_icon]
	
	# Premium light silver-gray that contrasts perfectly with black icons
	var normal_color = Color(0.88, 0.9, 0.93, 1.0)
	var hover_color = Color(0.95, 0.97, 1.0, 1.0) # Bright glow white-blue
	var pressed_color = Color(0.78, 0.8, 0.83, 1.0)
	
	for btn in buttons:
		if not is_instance_valid(btn):
			continue
			
		# Disable flat mode so background style is drawn
		btn.flat = false
		
		# Set size to square to ensure perfect circular shape
		btn.custom_minimum_size = Vector2(100, 100)
		btn.size = Vector2(100, 100)
		
		# Create circular styles
		var style_normal = StyleBoxFlat.new()
		style_normal.bg_color = normal_color
		style_normal.corner_radius_top_left = 50
		style_normal.corner_radius_top_right = 50
		style_normal.corner_radius_bottom_left = 50
		style_normal.corner_radius_bottom_right = 50
		style_normal.shadow_color = Color(0, 0, 0, 0.15)
		style_normal.shadow_size = 4
		
		var style_hover = StyleBoxFlat.new()
		style_hover.bg_color = hover_color
		style_hover.corner_radius_top_left = 50
		style_hover.corner_radius_top_right = 50
		style_hover.corner_radius_bottom_left = 50
		style_hover.corner_radius_bottom_right = 50
		style_hover.shadow_color = Color(0.0, 0.5, 1.0, 0.25)
		style_hover.shadow_size = 6
		
		var style_pressed = StyleBoxFlat.new()
		style_pressed.bg_color = pressed_color
		style_pressed.corner_radius_top_left = 50
		style_pressed.corner_radius_top_right = 50
		style_pressed.corner_radius_bottom_left = 50
		style_pressed.corner_radius_bottom_right = 50
		style_pressed.shadow_size = 2
		
		btn.add_theme_stylebox_override("normal", style_normal)
		btn.add_theme_stylebox_override("hover", style_hover)
		btn.add_theme_stylebox_override("pressed", style_pressed)
		btn.add_theme_stylebox_override("focus", style_hover)
		
		# Override native button text color (for text-only BinIcon)
		btn.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05))
		btn.add_theme_color_override("font_hover_color", Color(0.05, 0.05, 0.05))
		btn.add_theme_color_override("font_pressed_color", Color(0.05, 0.05, 0.05))
		btn.add_theme_color_override("font_focus_color", Color(0.05, 0.05, 0.05))
		btn.add_theme_font_size_override("font_size", 11)
		
		# Align children VBox container
		var vbox = btn.get_node_or_null("VBox")
		if vbox:
			vbox.alignment = BoxContainer.ALIGNMENT_CENTER
			vbox.add_theme_constant_override("separation", 2)
			
		# Format Label child node (for other buttons)
		var lbl = btn.get_node_or_null("VBox/Label")
		if lbl:
			lbl.add_theme_color_override("font_color", Color(0.05, 0.05, 0.05)) # Deep black text
			lbl.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0)) # Remove dark shadow
			lbl.add_theme_font_size_override("font_size", 11) # Fit circle

