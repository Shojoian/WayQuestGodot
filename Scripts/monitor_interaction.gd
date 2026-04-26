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
	net_icon.pressed.connect(func(): show_window(ethernet_task_window))
	srv_icon.pressed.connect(func(): show_window(server_manager_window))
	$Desktop/Grid/TermIcon.pressed.connect(func(): show_window(terminal_window))
	$Desktop.gui_input.connect(_on_desktop_gui_input)
	back_button.pressed.connect(_on_back_pressed)
	system_button.pressed.connect(_toggle_start_menu)
	
	$StartMenu/VBox/OSBtn.pressed.connect(func(): show_window(os_install_window))
	$StartMenu/VBox/NetBtn.pressed.connect(func(): show_window(ethernet_task_window))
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
	if active_wire: 
		_update_active_wire()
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

# Track touch/mouse held state for cross-platform wire cleanup
var _touch_held := false

func _input(event):
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F12 and install_stage == 0:
			play_click()
			_go_to_install_stage(1)
	# Track touch hold so _update_active_wire works on mobile
	if event is InputEventScreenTouch:
		_touch_held = event.pressed

func _update_active_wire():
	var area = ethernet_task_window.get_node("GameArea")
	active_wire.set_point_position(1, get_global_mouse_position() - area.global_position)
	# Release condition: mouse button released OR touch released
	var released = not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not _touch_held
	if released:
		var hit = false
		var r_vbox = area.get_child(1)
		for i in range(8):
			var pin = r_vbox.get_child(i)
			if pin.get_global_rect().has_point(get_global_mouse_position()):
				active_wire.set_point_position(1, pin.global_position + pin.size/2 - area.global_position)
				connections[i] = active_wire_id
				hit = true
				break
		if not hit:
			active_wire.queue_free()
		active_wire = null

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
	var game_area = Control.new()
	game_area.name = "GameArea"
	game_area.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game_area.offset_top = 40
	ethernet_task_window.add_child(game_area)
	
	var l_vbox = VBoxContainer.new()
	l_vbox.position = Vector2(50, 40)
	game_area.add_child(l_vbox)
	
	var r_vbox = VBoxContainer.new()
	r_vbox.position = Vector2(500, 40)
	game_area.add_child(r_vbox)
	
	var shuffled = wires_data.duplicate()
	shuffled.shuffle()
	
	for i in range(8):
		var src = _create_point(shuffled[i])
		src.gui_input.connect(_on_wire_source_input.bind(src, shuffled[i].id))
		l_vbox.add_child(src)
		
		var pin = _create_point(null)
		pin.gui_input.connect(_on_pin_input.bind(pin, i))
		r_vbox.add_child(pin)
	
	var v_btn = Button.new()
	v_btn.text = "VERIFY"
	v_btn.position = Vector2(250, 360)
	v_btn.pressed.connect(verify_cable)
	game_area.add_child(v_btn)

func _create_point(data):
	var b = Button.new()
	b.custom_minimum_size = Vector2(40, 30)
	if data:
		var s = ColorRect.new()
		s.color = data.stripe
		s.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		s.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(s)
		
		var l = ColorRect.new()
		l.color = data.color
		l.custom_minimum_size.y = 10
		l.position.y = 10
		l.anchor_right = 1.0
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(l)
	else:
		var bg = ColorRect.new()
		bg.color = Color.GRAY
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(bg)
	return b

var active_wire = null
var active_wire_id = -1
var connections = {}

func _on_wire_source_input(event, src, w_id):
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var area = ethernet_task_window.get_node("GameArea")
		var line = Line2D.new()
		line.width = 8
		line.default_color = wires_data.filter(func(w): return w.id == w_id)[0].color
		var start_pos = src.global_position + src.size/2 - area.global_position
		line.add_point(start_pos)
		line.add_point(start_pos)
		area.add_child(line)
		active_wire = line
		active_wire_id = w_id
		play_click()



func verify_cable():
	play_click()
	if connections.values() == [0,1,2,4,5,3,6,7]: 
		notify("Network Up!")
	else: 
		notify("Wiring Fault.")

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

func _on_pin_input(event, pin, idx): pass

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_back"):
		_on_back_pressed()
