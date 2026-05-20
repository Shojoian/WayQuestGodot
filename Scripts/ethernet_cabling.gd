# ethernet_cabling.gd
extends Control

const PICKUP_SOUND = preload("res://Sounds/pickupitem.mp3")
const PLACE_SOUND = preload("res://Sounds/placing.mp3")

# Wire metadata containing color codes and translations
var wires_data = [
	{"id": 0, "name": "White-Orange", "color": Color(1.0, 0.65, 0.4), "stripe": Color.WHITE},
	{"id": 1, "name": "Orange",       "color": Color(1.0, 0.45, 0.0), "stripe": Color(1.0, 0.45, 0.0)},
	{"id": 2, "name": "White-Green",  "color": Color(0.4, 0.9, 0.4),  "stripe": Color.WHITE},
	{"id": 3, "name": "Blue",         "color": Color(0.2, 0.5, 1.0),  "stripe": Color(0.2, 0.5, 1.0)},
	{"id": 4, "name": "White-Blue",   "color": Color(0.6, 0.8, 1.0),  "stripe": Color.WHITE},
	{"id": 5, "name": "Green",        "color": Color(0.0, 0.8, 0.2),  "stripe": Color(0.0, 0.8, 0.2)},
	{"id": 6, "name": "White-Brown",  "color": Color(0.7, 0.5, 0.4),  "stripe": Color.WHITE},
	{"id": 7, "name": "Brown",        "color": Color(0.45, 0.25, 0.1), "stripe": Color(0.45, 0.25, 0.1)}
]

# Right-side slots mapped to T568A standard (Pin order 1 to 8)
var right_slots_order = [2, 5, 0, 3, 4, 1, 6, 7] 
# Correct connections map: Pin ID -> Slot Index
# Pin 0 (White-Orange) -> Slot 2 (White-Orange slot)
# Pin 1 (Orange)       -> Slot 5 (Orange slot)
# Pin 2 (White-Green)  -> Slot 0 (White-Green slot)
# Pin 3 (Blue)         -> Slot 3 (Blue slot)
# Pin 4 (White-Blue)   -> Slot 4 (White-Blue slot)
# Pin 5 (Green)        -> Slot 1 (Green slot)
# Pin 6 (White-Brown)  -> Slot 6 (White-Brown slot)
# Pin 7 (Brown)        -> Slot 7 (Brown slot)
var correct_slots = [2, 5, 0, 3, 4, 1, 6, 7]

# State variables
var connections = {} # left_pin_index (0..7) -> right_slot_index (0..7)
var active_drag_pin = -1
var drag_line: Line2D
var wire_lines = {} # left_pin_index -> Node3D/Line2D container

var viewport_container: SubViewportContainer
var sub_viewport: SubViewport
var camera3d: Camera3D

var rj45_3d_wires = {} # pin_idx -> StandardMaterial3D
var hub_3d_leds = {} # slot_idx -> StandardMaterial3D

# UI Node references
var main_container: Panel
var left_pins_container: VBoxContainer
var right_slots_container: VBoxContainer
var status_label: Label
var verify_button: Button
var reset_button: Button
var back_button: Button
var audio_player: AudioStreamPlayer

func _ready() -> void:
	# Add audio player
	audio_player = AudioStreamPlayer.new()
	add_child(audio_player)
	
	# Ensure cursor is visible for the UI
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	
	# Set landscape mode for this minigame screen
	Global.set_landscape()
	
	# Build the user interface
	_build_ui()
	
	# Create drag line
	drag_line = Line2D.new()
	drag_line.width = 5
	drag_line.default_color = Color(1.0, 1.0, 1.0, 0.8)
	drag_line.visible = false
	drag_line.z_index = 10
	add_child(drag_line)

func _play_sfx(stream: AudioStream):
	audio_player.stream = stream
	audio_player.play()

func _build_3d_scene():
	viewport_container = SubViewportContainer.new()
	viewport_container.anchors_preset = Control.PRESET_FULL_RECT
	viewport_container.stretch = true
	add_child(viewport_container)
	
	sub_viewport = SubViewport.new()
	sub_viewport.transparent_bg = true
	viewport_container.add_child(sub_viewport)
	
	camera3d = Camera3D.new()
	camera3d.position = Vector3(0, 0, 5)
	sub_viewport.add_child(camera3d)
	
	var light = DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-45, 45, 0)
	sub_viewport.add_child(light)
	
	# RJ45 Base (Left)
	var rj45_base = Node3D.new()
	rj45_base.position = Vector3(-3.2, -0.3, 0)
	sub_viewport.add_child(rj45_base)
	
	var plug = MeshInstance3D.new()
	var plug_mesh = BoxMesh.new()
	plug_mesh.size = Vector3(1.2, 3.2, 0.8)
	plug.mesh = plug_mesh
	var plug_mat = StandardMaterial3D.new()
	plug_mat.albedo_color = Color(0.7, 0.85, 1.0, 0.2)
	plug_mat.transparency = StandardMaterial3D.TRANSPARENCY_ALPHA
	plug.set_material_override(plug_mat)
	rj45_base.add_child(plug)
	
	for i in range(8):
		var wire = MeshInstance3D.new()
		var wire_mesh = BoxMesh.new()
		wire_mesh.size = Vector3(0.1, 0.1, 1.0)
		wire.mesh = wire_mesh
		var wire_mat = StandardMaterial3D.new()
		wire_mat.albedo_color = Color(0.2, 0.2, 0.2)
		wire.set_material_override(wire_mat)
		wire.position = Vector3(0, 1.3 - i * 0.37, 0)
		rj45_base.add_child(wire)
		rj45_3d_wires[i] = wire_mat
		
	# Hub Base (Right)
	var hub_base = Node3D.new()
	hub_base.position = Vector3(3.2, -0.3, 0)
	sub_viewport.add_child(hub_base)
	
	var chassis = MeshInstance3D.new()
	var chassis_mesh = BoxMesh.new()
	chassis_mesh.size = Vector3(2.0, 3.6, 1.0)
	chassis.mesh = chassis_mesh
	var chassis_mat = StandardMaterial3D.new()
	chassis_mat.albedo_color = Color(0.12, 0.14, 0.16)
	chassis.set_material_override(chassis_mat)
	hub_base.add_child(chassis)
	
	for i in range(8):
		var led = MeshInstance3D.new()
		var led_mesh = BoxMesh.new()
		led_mesh.size = Vector3(0.2, 0.1, 0.2)
		led.mesh = led_mesh
		var led_mat = StandardMaterial3D.new()
		led_mat.albedo_color = Color(0.1, 0.1, 0.1)
		led.set_material_override(led_mat)
		led.position = Vector3(-0.9, 1.3 - i * 0.37, 0.5)
		hub_base.add_child(led)
		hub_3d_leds[i] = led_mat

func _build_ui():
	_build_3d_scene()
	
	# 1. Background Panel (Dark slate with subtle neon borders)
	var bg = Panel.new()
	bg.anchors_preset = Control.PRESET_FULL_RECT
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.0, 0.0, 0.0, 0.0) # Transparent to see 3D
	bg.add_theme_stylebox_override("panel", bg_style)
	add_child(bg)
	
	# Glow accent at top
	var top_glow = ColorRect.new()
	top_glow.custom_minimum_size.y = 4
	top_glow.color = Color(0.18, 0.5, 1.0, 0.6)
	top_glow.anchors_preset = Control.PRESET_TOP_WIDE
	bg.add_child(top_glow)
	
	# Title Section
	var title = Label.new()
	title.text = "NETWORK HUB - CABLING WORKBENCH"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", Color(1.0, 1.0, 1.0))
	title.position = Vector2(0, 30)
	title.size = Vector2(get_viewport_rect().size.x, 40)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bg.add_child(title)
	
	var subtitle = Label.new()
	subtitle.text = "Target: Crossover Cable (T568B on RJ45 Plug -> T568A on Hub Port)"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 16)
	subtitle.add_theme_color_override("font_color", Color(0.6, 0.7, 0.8))
	subtitle.position = Vector2(0, 75)
	subtitle.size = Vector2(get_viewport_rect().size.x, 30)
	bg.add_child(subtitle)
	
	# Main Workspace (Glassmorphic central panel)
	main_container = Panel.new()
	main_container.size = Vector2(960, 480)
	main_container.position = (get_viewport_rect().size - main_container.size) / 2.0
	main_container.position.y += 20
	var mc_style = StyleBoxFlat.new()
	mc_style.bg_color = Color(0.0, 0.0, 0.0, 0.0) # Transparent
	mc_style.corner_radius_top_left = 12
	mc_style.corner_radius_top_right = 12
	mc_style.corner_radius_bottom_left = 12
	mc_style.corner_radius_bottom_right = 12
	mc_style.border_width_left = 1
	mc_style.border_width_top = 1
	mc_style.border_width_right = 1
	mc_style.border_width_bottom = 1
	mc_style.border_color = Color(0.24, 0.28, 0.36, 0.5)
	mc_style.shadow_color = Color(0, 0, 0, 0.3)
	mc_style.shadow_size = 16
	main_container.add_theme_stylebox_override("panel", mc_style)
	bg.add_child(main_container)
	
	# Left Side: RJ45 Plug Representation
	var rj45_panel = Panel.new()
	rj45_panel.size = Vector2(300, 420)
	rj45_panel.position = Vector2(40, 30)
	var rj45_style = StyleBoxEmpty.new()
	rj45_panel.add_theme_stylebox_override("panel", rj45_style)
	main_container.add_child(rj45_panel)
	
	var rj45_label = Label.new()
	rj45_label.text = "RJ45 PLUG (T568B)"
	rj45_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rj45_label.add_theme_font_size_override("font_size", 16)
	rj45_label.add_theme_color_override("font_color", Color(0.4, 0.7, 1.0))
	rj45_label.position = Vector2(0, 15)
	rj45_label.size = Vector2(300, 25)
	rj45_panel.add_child(rj45_label)
	
	left_pins_container = VBoxContainer.new()
	left_pins_container.position = Vector2(20, 50)
	left_pins_container.size = Vector2(260, 350)
	left_pins_container.add_theme_constant_override("separation", 10)
	rj45_panel.add_child(left_pins_container)
	
	# Populate Left Wires (T568B)
	for i in range(8):
		var w_data = wires_data[i]
		var pin_item = Button.new()
		pin_item.custom_minimum_size.y = 35
		pin_item.flat = true
		left_pins_container.add_child(pin_item)
		
		# Wire style inside the button
		var style_rect = Panel.new()
		style_rect.size = Vector2(260, 35)
		style_rect.mouse_filter = Control.MOUSE_FILTER_PASS
		var sr_style = StyleBoxFlat.new()
		sr_style.bg_color = Color(0.0, 0.0, 0.0, 0.25)
		sr_style.corner_radius_top_left = 6
		sr_style.corner_radius_top_right = 6
		sr_style.corner_radius_bottom_left = 6
		sr_style.corner_radius_bottom_right = 6
		sr_style.border_width_left = 12
		sr_style.border_color = w_data.color
		style_rect.add_theme_stylebox_override("panel", sr_style)
		pin_item.add_child(style_rect)
		
		# Label
		var lbl = Label.new()
		lbl.text = "Pin %d: %s" % [(i+1), w_data.name]
		lbl.position = Vector2(20, 5)
		lbl.add_theme_font_size_override("font_size", 14)
		style_rect.add_child(lbl)
		
		# Connection node (Visual drag handle)
		var handle = Panel.new()
		handle.size = Vector2(16, 16)
		handle.position = Vector2(245, 9)
		handle.name = "Handle"
		var h_style = StyleBoxFlat.new()
		h_style.bg_color = w_data.color
		h_style.corner_radius_top_left = 8
		h_style.corner_radius_top_right = 8
		h_style.corner_radius_bottom_left = 8
		h_style.corner_radius_bottom_right = 8
		h_style.border_width_left = 2
		h_style.border_width_top = 2
		h_style.border_width_right = 2
		h_style.border_width_bottom = 2
		h_style.border_color = Color.WHITE
		handle.add_theme_stylebox_override("panel", h_style)
		style_rect.add_child(handle)
		
		# Signals
		pin_item.button_down.connect(_on_pin_button_down.bind(i))
	
	# Right Side: Network Hub Port Representation
	var hub_chassis = Panel.new()
	hub_chassis.size = Vector2(380, 520)
	hub_chassis.position = Vector2(580, -20)
	var chassis_style = StyleBoxEmpty.new()
	hub_chassis.add_theme_stylebox_override("panel", chassis_style)
	main_container.add_child(hub_chassis)
	
	var hub_panel = Panel.new()
	hub_panel.size = Vector2(300, 420)
	hub_panel.position = Vector2(40, 50)
	var hub_style = StyleBoxEmpty.new()
	hub_panel.add_theme_stylebox_override("panel", hub_style)
	hub_chassis.add_child(hub_panel)
	
	var hub_label = Label.new()
	hub_label.text = "HUB PORT (T568A)"
	hub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hub_label.add_theme_font_size_override("font_size", 16)
	hub_label.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	hub_label.position = Vector2(0, 15)
	hub_label.size = Vector2(300, 25)
	hub_panel.add_child(hub_label)
	
	right_slots_container = VBoxContainer.new()
	right_slots_container.position = Vector2(20, 50)
	right_slots_container.size = Vector2(260, 350)
	right_slots_container.add_theme_constant_override("separation", 10)
	hub_panel.add_child(right_slots_container)
	
	# Populate Right Slots (T568A order)
	for i in range(8):
		var w_id = right_slots_order[i]
		var w_data = wires_data[w_id]
		
		# Slot Panel
		var slot_item = Panel.new()
		slot_item.custom_minimum_size.y = 35
		var s_style = StyleBoxFlat.new()
		s_style.bg_color = Color(0.05, 0.05, 0.07)
		s_style.corner_radius_top_left = 6
		s_style.corner_radius_top_right = 6
		s_style.corner_radius_bottom_left = 6
		s_style.corner_radius_bottom_right = 6
		s_style.border_width_right = 12
		s_style.border_color = Color(0.3, 0.3, 0.3) # Gray initially
		slot_item.add_theme_stylebox_override("panel", s_style)
		right_slots_container.add_child(slot_item)
		
		# Slot ID / Target text
		var lbl = Label.new()
		lbl.text = "Slot %d: [Target: %s]" % [(i+1), w_data.name]
		lbl.position = Vector2(25, 5)
		lbl.add_theme_font_size_override("font_size", 12)
		lbl.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
		slot_item.add_child(lbl)
		
		# Drag target handle (Visual hook circle)
		var handle = Panel.new()
		handle.size = Vector2(16, 16)
		handle.position = Vector2(-8, 9)
		handle.name = "Handle"
		var h_style = StyleBoxFlat.new()
		h_style.bg_color = Color(0.3, 0.3, 0.3)
		h_style.corner_radius_top_left = 8
		h_style.corner_radius_top_right = 8
		h_style.corner_radius_bottom_left = 8
		h_style.corner_radius_bottom_right = 8
		h_style.border_width_left = 2
		h_style.border_width_top = 2
		h_style.border_width_right = 2
		h_style.border_width_bottom = 2
		h_style.border_color = Color.WHITE
		handle.add_theme_stylebox_override("panel", h_style)
		slot_item.add_child(handle)
		
		# Active LED light
		var led = Panel.new()
		led.size = Vector2(8, 8)
		led.position = Vector2(244, 13)
		led.name = "LED"
		var led_style = StyleBoxFlat.new()
		led_style.bg_color = Color(0.2, 0.2, 0.2)
		led_style.corner_radius_top_left = 4
		led_style.corner_radius_top_right = 4
		led_style.corner_radius_bottom_left = 4
		led_style.corner_radius_bottom_right = 4
		led.add_theme_stylebox_override("panel", led_style)
		slot_item.add_child(led)
		
	# Wire drawing container overlay
	var overlay = Control.new()
	overlay.size = main_container.size
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_container.add_child(overlay)
	main_container.move_child(overlay, 1) # Put under panels but over base
	
	# Status bar at bottom
	status_label = Label.new()
	status_label.text = "Crossover Cable wiring required. Drag pins from RJ45 to matching colors on the Hub."
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	status_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.add_theme_font_size_override("font_size", 16)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	status_label.position = Vector2(0, 570)
	status_label.size = Vector2(get_viewport_rect().size.x, 40)
	bg.add_child(status_label)
	
	# Control Buttons at bottom
	var btn_container = HBoxContainer.new()
	btn_container.size = Vector2(600, 50)
	btn_container.position = Vector2((get_viewport_rect().size.x - 600) / 2.0, 620)
	btn_container.add_theme_constant_override("separation", 20)
	bg.add_child(btn_container)
	
	verify_button = Button.new()
	verify_button.text = "VERIFY"
	verify_button.custom_minimum_size = Vector2(180, 50)
	verify_button.pressed.connect(_on_verify_pressed)
	btn_container.add_child(verify_button)
	
	reset_button = Button.new()
	reset_button.text = "RESET WIRING"
	reset_button.custom_minimum_size = Vector2(180, 50)
	reset_button.pressed.connect(_on_reset_pressed)
	btn_container.add_child(reset_button)
	
	back_button = Button.new()
	back_button.text = "RETURN TO ROOM"
	back_button.custom_minimum_size = Vector2(180, 50)
	back_button.pressed.connect(_on_back_pressed)
	btn_container.add_child(back_button)
	
	# Micro-animations
	for btn in [verify_button, reset_button, back_button]:
		btn.mouse_entered.connect(func():
			var t = create_tween()
			t.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.1).set_trans(Tween.TRANS_BACK)
			btn.pivot_offset = btn.size / 2
		)
		btn.mouse_exited.connect(func():
			var t = create_tween()
			t.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.1).set_trans(Tween.TRANS_SINE)
		)

func _on_pin_button_down(pin_idx: int):
	# If already connected, clear it first
	if connections.has(pin_idx):
		_clear_connection(pin_idx)
	
	active_drag_pin = pin_idx
	drag_line.default_color = wires_data[pin_idx].color
	drag_line.visible = true
	_play_sfx(PICKUP_SOUND)

func _input(event: InputEvent) -> void:
	if active_drag_pin != -1 and (event is InputEventMouseMotion or event is InputEventScreenDrag):
		var start_pos = _get_pin_global_position(active_drag_pin)
		drag_line.clear_points()
		drag_line.add_point(start_pos)
		drag_line.add_point(get_local_mouse_position())
		
	elif active_drag_pin != -1 and (event is InputEventMouseButton or event is InputEventScreenTouch):
		if event.is_released():
			var slot_idx = _get_hovered_slot(get_local_mouse_position())
			if slot_idx != -1:
				_connect_pin_to_slot(active_drag_pin, slot_idx)
			else:
				_play_sfx(PLACE_SOUND)
			
			active_drag_pin = -1
			drag_line.visible = false
			drag_line.clear_points()

func _get_pin_global_position(pin_idx: int) -> Vector2:
	var item = left_pins_container.get_child(pin_idx)
	var handle = item.find_child("Handle")
	if handle:
		return handle.global_position + handle.size / 2.0
	return Vector2.ZERO

func _get_slot_global_position(slot_idx: int) -> Vector2:
	var item = right_slots_container.get_child(slot_idx)
	var handle = item.find_child("Handle")
	if handle:
		return handle.global_position + handle.size / 2.0
	return Vector2.ZERO

func _get_hovered_slot(mouse_pos: Vector2) -> int:
	for i in range(8):
		var item = right_slots_container.get_child(i)
		var item_rect = item.get_global_rect()
		if item_rect.has_point(get_global_mouse_position()):
			return i
	return -1

func _connect_pin_to_slot(pin_idx: int, slot_idx: int):
	# If slot is already taken, remove old connection
	for connected_pin in connections.keys():
		if connections[connected_pin] == slot_idx:
			_clear_connection(connected_pin)
			
	connections[pin_idx] = slot_idx
	_play_sfx(PLACE_SOUND)
	
	# Update Slot Visuals
	var slot_item = right_slots_container.get_child(slot_idx)
	var w_color = wires_data[pin_idx].color
	
	# Update 3D Models
	if rj45_3d_wires.has(pin_idx):
		rj45_3d_wires[pin_idx].albedo_color = w_color
	if hub_3d_leds.has(slot_idx):
		hub_3d_leds[slot_idx].albedo_color = w_color
		hub_3d_leds[slot_idx].emission_enabled = true
		hub_3d_leds[slot_idx].emission = w_color
	
	# Change border color of slot to matched color
	var s_style = slot_item.get_theme_stylebox("panel").duplicate()
	s_style.border_color = w_color
	slot_item.add_theme_stylebox_override("panel", s_style)
	
	# Light up slot LED
	var led = slot_item.find_child("LED")
	if led:
		var led_style = StyleBoxFlat.new()
		led_style.bg_color = w_color
		led_style.corner_radius_top_left = 4
		led_style.corner_radius_top_right = 4
		led_style.corner_radius_bottom_left = 4
		led_style.corner_radius_bottom_right = 4
		# Neon glow styling
		led_style.shadow_color = w_color
		led_style.shadow_size = 4
		led.add_theme_stylebox_override("panel", led_style)
		
	# Draw Glowing Cable Line
	_draw_glowing_cable(pin_idx, slot_idx)

func _clear_connection(pin_idx: int):
	if not connections.has(pin_idx): return
	
	var slot_idx = connections[pin_idx]
	connections.erase(pin_idx)
	
	# Reset Slot Visuals
	var slot_item = right_slots_container.get_child(slot_idx)
	var s_style = slot_item.get_theme_stylebox("panel").duplicate()
	s_style.border_color = Color(0.3, 0.3, 0.3)
	slot_item.add_theme_stylebox_override("panel", s_style)
	
	# Clear 3D Models
	if rj45_3d_wires.has(pin_idx):
		rj45_3d_wires[pin_idx].albedo_color = Color(0.2, 0.2, 0.2)
	if hub_3d_leds.has(slot_idx):
		hub_3d_leds[slot_idx].albedo_color = Color(0.1, 0.1, 0.1)
		hub_3d_leds[slot_idx].emission_enabled = false
	
	var led = slot_item.find_child("LED")
	if led:
		var led_style = StyleBoxFlat.new()
		led_style.bg_color = Color(0.2, 0.2, 0.2)
		led_style.corner_radius_top_left = 4
		led_style.corner_radius_top_right = 4
		led_style.corner_radius_bottom_left = 4
		led_style.corner_radius_bottom_right = 4
		led.add_theme_stylebox_override("panel", led_style)
		
	# Erase drawn wire
	if wire_lines.has(pin_idx):
		wire_lines[pin_idx].queue_free()
		wire_lines.erase(pin_idx)

func _draw_glowing_cable(pin_idx: int, slot_idx: int):
	# Erase existing if any
	if wire_lines.has(pin_idx):
		wire_lines[pin_idx].queue_free()
		
	var w_color = wires_data[pin_idx].color
	var start = _get_pin_global_position(pin_idx)
	var end = _get_slot_global_position(slot_idx)
	
	var wire_group = Control.new()
	wire_group.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(wire_group)
	wire_lines[pin_idx] = wire_group
	
	# Outer Thick Glow Line
	var glow_line = Line2D.new()
	glow_line.width = 10
	glow_line.default_color = Color(w_color.r, w_color.g, w_color.b, 0.35)
	glow_line.add_point(start)
	glow_line.add_point(end)
	glow_line.z_index = 8
	wire_group.add_child(glow_line)
	
	# Inner Solid Cable Line
	var core_line = Line2D.new()
	core_line.width = 5
	core_line.default_color = w_color
	core_line.add_point(start)
	core_line.add_point(end)
	core_line.z_index = 9
	wire_group.add_child(core_line)
	
	# Bright Core Glow Center Line
	var white_line = Line2D.new()
	white_line.width = 2
	white_line.default_color = Color(1.0, 1.0, 1.0, 0.9)
	white_line.add_point(start)
	white_line.add_point(end)
	white_line.z_index = 9
	wire_group.add_child(white_line)
	
	# Add micro-pulse animation to the outer glow width
	var t = create_tween().set_loops()
	t.tween_property(glow_line, "width", 14.0, 0.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(glow_line, "width", 9.0, 0.6).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(glow_line, "default_color:a", 0.5, 0.6).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(glow_line, "default_color:a", 0.25, 0.6).set_trans(Tween.TRANS_SINE)

func _on_reset_pressed():
	_play_sfx(PICKUP_SOUND)
	var keys = connections.keys().duplicate()
	for k in keys:
		_clear_connection(k)
	status_label.text = "Wiring reset. Connect the RJ45 pins to the Network Hub."
	status_label.add_theme_color_override("font_color", Color.WHITE)

func _on_back_pressed():
	_play_sfx(PICKUP_SOUND)
	get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")

func _on_verify_pressed():
	_play_sfx(PICKUP_SOUND)
	
	# Check if all 8 wires are connected
	if connections.size() < 8:
		status_label.text = "Cabling incomplete! You must connect all 8 wires."
		status_label.add_theme_color_override("font_color", Color.RED)
		_flash_unconnected()
		return
		
	# Verify correct crossover connections
	var correct = true
	for pin_idx in range(8):
		if connections.get(pin_idx) != correct_slots[pin_idx]:
			correct = false
			break
			
	if correct:
		Global.is_network_wired = true
		status_label.text = "SUCCESS: Crossover cable wiring verified! Network link established."
		status_label.add_theme_color_override("font_color", Color.GREEN)
		
		# Success animation
		var t = create_tween()
		t.tween_property(main_container, "modulate", Color.GREEN, 0.3)
		t.tween_property(main_container, "modulate", Color.WHITE, 0.3)
		t.tween_callback(func():
			get_tree().change_scene_to_file("res://scenes/pc_assembly.tscn")
		).set_delay(1.0)
	else:
		status_label.text = "WIRING FAULT: Cross-talk or incorrect layout detected. Check your T568A target pin colors!"
		status_label.add_theme_color_override("font_color", Color.RED)
		_flash_incorrect()

func _flash_unconnected():
	for i in range(8):
		if not connections.has(i):
			var pin_item = left_pins_container.get_child(i)
			var t = create_tween()
			t.tween_property(pin_item, "modulate", Color.RED, 0.15)
			t.tween_property(pin_item, "modulate", Color.WHITE, 0.15)
			t.tween_property(pin_item, "modulate", Color.RED, 0.15)
			t.tween_property(pin_item, "modulate", Color.WHITE, 0.15)

func _flash_incorrect():
	for pin_idx in range(8):
		if connections.get(pin_idx) != correct_slots[pin_idx]:
			# Flash this connection line group red
			if wire_lines.has(pin_idx):
				var wire_group = wire_lines[pin_idx]
				var t = create_tween()
				t.tween_property(wire_group, "modulate", Color.RED, 0.2)
				t.tween_property(wire_group, "modulate", Color.WHITE, 0.2)
				t.tween_property(wire_group, "modulate", Color.RED, 0.2)
				t.tween_property(wire_group, "modulate", Color.WHITE, 0.2)
