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

var is_os_installed = false
var selected_color_id = -1

# Ethernet Colors
var wires_data = [
	{"name": "White-Orange", "id": 0, "color": Color.ORANGE, "stripe": Color.WHITE},
	{"name": "Orange",       "id": 1, "color": Color.ORANGE, "stripe": Color.ORANGE},
	{"name": "White-Green",  "id": 2, "color": Color.GREEN,  "stripe": Color.WHITE},
	{"name": "Blue",        "id": 4, "color": Color.BLUE,   "stripe": Color.BLUE},
	{"name": "White-Blue",   "id": 5, "color": Color.BLUE,   "stripe": Color.WHITE},
	{"name": "Green",       "id": 3, "color": Color.GREEN,  "stripe": Color.GREEN},
	{"name": "White-Brown",  "id": 6, "color": Color.SADDLE_BROWN, "stripe": Color.WHITE},
	{"name": "Brown",       "id": 7, "color": Color.SADDLE_BROWN, "stripe": Color.SADDLE_BROWN}
]

var slots_a = [-1,-1,-1,-1,-1,-1,-1,-1]
var slots_b = [-1,-1,-1,-1,-1,-1,-1,-1]

func _ready():
	hide_all_windows()
	os_install_window.visible = true
	context_menu.visible = false
	
	_load_desktop_assets()
	
	os_icon.pressed.connect(func(): show_window(os_install_window))
	net_icon.pressed.connect(func():
		update_ethernet_status_ui()
		show_window(ethernet_task_window)
	)
	srv_icon.pressed.connect(func(): show_window(server_manager_window))
	$Desktop/Grid/TermIcon.pressed.connect(func(): show_window(terminal_window))
	$Desktop.gui_input.connect(_on_desktop_gui_input)
	back_button.pressed.connect(_on_back_pressed)
	system_button.pressed.connect(_toggle_start_menu)
	
	$StartMenu/VBox/OSBtn.pressed.connect(func(): show_window(os_install_window))
	$StartMenu/VBox/NetBtn.pressed.connect(func():
		update_ethernet_status_ui()
		show_window(ethernet_task_window)
	)
	$StartMenu/VBox/SrvBtn.pressed.connect(func(): show_window(server_manager_window))
	
	$Windows/Terminal/LineEdit.text_submitted.connect(_on_terminal_submit)
	
	for win in $Windows.get_children():
		var close_btn = win.get_node_or_null("TitleBar/CloseBtn")
		if close_btn:
			close_btn.pressed.connect(func(): hide_window(win))
	
	setup_click_sound()
	setup_hover_effects()
	setup_window_dragging()
	setup_ethernet_game()
	setup_server_manager()
	setup_os_installer()
	
	modulate.a = 0
	create_tween().tween_property(self, "modulate:a", 1.0, 1.0)

func _load_desktop_assets():
	var bg_tex = _robust_load_texture("res://assets/monitor_bg.png")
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
	if ResourceLoader.exists(path):
		var res = load(path)
		if res is Texture2D: 
			return res
	
	var global_path = ProjectSettings.globalize_path(path)
	if FileAccess.file_exists(global_path):
		var img = Image.load_from_file(global_path)
		if img: 
			return ImageTexture.create_from_image(img)
	
	return null

func _process(_delta):
	var t = Time.get_time_dict_from_system()
	clock_label.text = "%02d:%02d:%02d" % [t.hour, t.minute, t.second]
	if is_selecting: 
		_update_selection_box()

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

func _on_back_pressed():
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
		"exit": 
			hide_window(terminal_window)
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

func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F12 and install_stage == 0:
			play_click()
			_go_to_install_stage(1)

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
			is_os_installed = true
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

func setup_ethernet_game():
	# Clear any old game elements or labels that might be in ethernet_task_window
	for child in ethernet_task_window.get_children():
		if child.name != "TitleBar" and child.name != "Title":
			child.visible = false # hide old elements to avoid conflict
			
	var status_container = VBoxContainer.new()
	status_container.name = "StatusContainer"
	status_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	status_container.offset_left = 30
	status_container.offset_top = 70
	status_container.offset_right = -30
	status_container.offset_bottom = -20
	ethernet_task_window.add_child(status_container)
	
	var status_lbl = Label.new()
	status_lbl.name = "StatusLabel"
	status_lbl.add_theme_font_size_override("font_size", 20)
	status_container.add_child(status_lbl)
	
	var details_box = RichTextLabel.new()
	details_box.name = "DetailsBox"
	details_box.custom_minimum_size.y = 200
	details_box.bbcode_enabled = true
	status_container.add_child(details_box)
	
	var ping_btn = Button.new()
	ping_btn.name = "PingBtn"
	ping_btn.text = "Test Connection (Ping Router)"
	ping_btn.custom_minimum_size.y = 45
	status_container.add_child(ping_btn)
	ping_btn.pressed.connect(_on_ping_pressed)
	
	update_ethernet_status_ui()

var active_wire = null
var active_wire_id = -1
var connections = {}

func update_ethernet_status_ui():
	var container = ethernet_task_window.get_node_or_null("StatusContainer")
	if not container: return
	
	var status_lbl = container.get_node("StatusLabel") as Label
	var details_box = container.get_node("DetailsBox") as RichTextLabel
	var ping_btn = container.get_node("PingBtn") as Button
	
	var avr_on = Global.avr_power_on
	var eth_conn = Global.pc_ethernet_connected
	var wire_ok = Global.rj45_cable_correct
	
	if avr_on and eth_conn and wire_ok:
		status_lbl.text = "STATUS: CONNECTED"
		status_lbl.modulate = Color.GREEN
		details_box.text = (
			"[color=cyan]Network Adapter Details:[/color]\n" +
			"  Device Name: Realtek PCIe GbE Family Controller\n" +
			"  Link Speed: 1.0 Gbps (Full Duplex)\n" +
			"  IPv4 Address: 192.168.1.100\n" +
			"  Subnet Mask: 255.255.255.0\n" +
			"  Default Gateway: 192.168.1.1 (Router)\n" +
			"  DNS Server: 8.8.8.8\n" +
			"  Status: Network interfaces fully operational."
		)
		ping_btn.disabled = false
	else:
		status_lbl.text = "STATUS: OFFLINE"
		status_lbl.modulate = Color.RED
		ping_btn.disabled = true
		
		var diagnostics = "[color=yellow]Diagnostics Report:[/color]\n"
		if not avr_on:
			diagnostics += "  [color=red]● Error: No power to the network switch/AVR.[/color]\n"
		if not eth_conn:
			diagnostics += "  [color=red]● Error: Ethernet cable is unplugged.[/color]\n"
		elif not wire_ok:
			diagnostics += "  [color=red]● Error: Cable detected but failed standard handshake (wiring fault).[/color]\n"
			
		diagnostics += "\n[color=gray]Please inspect physical hardware connections in the classroom environment.[/color]"
		details_box.text = diagnostics

func _on_ping_pressed():
	var container = ethernet_task_window.get_node_or_null("StatusContainer")
	if not container: return
	var details_box = container.get_node("DetailsBox") as RichTextLabel
	var ping_btn = container.get_node("PingBtn") as Button
	
	ping_btn.disabled = true
	details_box.text += "\n\n[color=yellow]Pinging default gateway (192.168.1.1) with 32 bytes of data...[/color]"
	await get_tree().create_timer(0.6).timeout
	details_box.text += "\n  Reply from 192.168.1.1: bytes=32 time=1ms TTL=64"
	await get_tree().create_timer(0.4).timeout
	details_box.text += "\n  Reply from 192.168.1.1: bytes=32 time=1ms TTL=64"
	await get_tree().create_timer(0.4).timeout
	details_box.text += "\n[color=green]Ping completed: 2 sent, 2 received, 0% loss.[/color]"
	ping_btn.disabled = false

func _on_pin_input(event, pin, idx): pass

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
	log_box.text += srv_name + " " + ("Up" if toggled_on else "Down") + "\n"



func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_on_back_pressed()
