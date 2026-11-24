extends Control
# ═══════════════════════════════════════════════════════════════════════════════
# Realistic LAN Cable Tester
# Uses TESTER_1.png (Master) and TESTER_2.png (Remote) asset images.
# Player clicks each RJ45 plug to insert, then presses ON to run LED test.
# ═══════════════════════════════════════════════════════════════════════════════

signal test_completed(success: bool)
signal plugs_inserted

const TARGET_SEQUENCE = [
	"White_Orange", "Orange", "White_Green", "Blue",
	"White_Blue", "Green", "White_Brown", "Brown"
]

# ── LED overlay colors ────────────────────────────────────────────────────────
const C_OFF     = Color(0.0, 0.0, 0.0, 0.0)     # Transparent (shows base image)
const C_TESTING = Color(1.0, 0.95, 0.1, 0.85)    # Bright yellow
const C_PASS    = Color(0.1, 1.0,  0.3, 0.85)    # Green
const C_FAIL    = Color(1.0, 0.15, 0.1, 0.85)    # Red
const C_POWER   = Color(1.0, 0.1,  0.1, 0.85)    # Power indicator

# ── LED positions as fractions of tester image [x, y, w, h] ──────────────────
# Master unit (TESTER_1.png) — LEDs perfectly pixel-aligned
const M_LEDS = [
	[0.602, 0.2434, 0.039, 0.0109],   # 1
	[0.602, 0.2794, 0.039, 0.0109],   # 2
	[0.602, 0.3154, 0.039, 0.0109],   # 3
	[0.602, 0.3513, 0.039, 0.0109],   # 4
	[0.602, 0.3873, 0.039, 0.0109],   # 5
	[0.602, 0.4232, 0.039, 0.0109],   # 6
	[0.602, 0.4599, 0.039, 0.0109],   # 7
	[0.602, 0.4952, 0.039, 0.0109],   # 8
	[0.602, 0.5305, 0.039, 0.0109],   # G
]

# Remote unit (TESTER_2.png) — LEDs perfectly pixel-aligned
const R_LEDS = [
	[0.4854, 0.2995, 0.0283, 0.0085],   # 1
	[0.4854, 0.3307, 0.0283, 0.0085],   # 2
	[0.4854, 0.3626, 0.0283, 0.0085],   # 3
	[0.4854, 0.3939, 0.0283, 0.0085],   # 4
	[0.4854, 0.4258, 0.0283, 0.0085],   # 5
	[0.4854, 0.4570, 0.0283, 0.0085],   # 6
	[0.4854, 0.4876, 0.0283, 0.0085],   # 7
	[0.4854, 0.5189, 0.0283, 0.0085],   # 8
	[0.4854, 0.5501, 0.0283, 0.0085],   # G
]

# Power LED on master (the red dot)
const M_POWER_POS = [0.275, 0.358, 0.042, 0.028]

# ON button overlay area on master — expanded for responsiveness
const M_BUTTON_POS = [0.10, 0.60, 0.28, 0.10]

# Display sizes
const MAX_HEIGHT    = 380.0
var tester_height := MAX_HEIGHT
var plug_drop := 100.0          # from the plugs' starting place down to the tester
const TESTER_GAP    = 100.0

# ── State ─────────────────────────────────────────────────────────────────────
var slots_data_a: Array = []
var slots_data_b: Array = []

var _plug_a_inserted := false
var _plug_b_inserted := false
var _test_started := false

enum TesterState { WAITING_PLUGS, PLUGS_INSERTED, TESTING, DONE }
var _state: TesterState = TesterState.WAITING_PLUGS

# Drag & Drop variables
var _dragging_plug: String = ""
var _drag_offset: Vector2 = Vector2.ZERO
var _dragged_distance: float = 0.0

var start_x_pos_a: float
var start_y_pos_a: float
var start_x_pos_b: float
var start_y_pos_b: float

var _slot_x: float
var _slot_y: float
var _slot_w: float
var _slot_h: float

# ── Node references ──────────────────────────────────────────────────────────
var _master_container: Control
var _remote_container: Control
var _master_leds: Array = []     # Array of Panel (9: indices 0-7 = LEDs 1-8, index 8 = G)
var _remote_leds: Array = []
var _power_led: Panel
var _plug_a: Control
var _plug_b: Control
var _on_button: Control
var _physical_button: TextureRect
var _plug_a_pulse_tween: Tween
var _plug_b_pulse_tween: Tween

# ═══════════════════════════════════════════════════════════════════════════════
func _ready():
	add_to_group("lan_tester")
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	# Set/Validate starting state
	Global.cable_state = Global.CableState.CRIMPED
	_state = TesterState.WAITING_PLUGS
	
	_build_ui()
	_animate_entrance()

# ═══════════════════════════════════════════════════════════════════════════════
# UI CONSTRUCTION
# ═══════════════════════════════════════════════════════════════════════════════

func _build_ui():
	var vp = get_viewport_rect().size

	# ── Load textures ──
	var master_tex = load("res://assets/RJ45 Assets/TESTER_1.png")
	var remote_tex = load("res://assets/RJ45 Assets/TESTER_2.png")
	var rj45_tex   = load("res://assets/RJ45 Assets/rj45.png")

	# ── Calculate sizes from actual image aspect ratios ──
	var m_ratio = float(master_tex.get_width()) / float(master_tex.get_height())
	var r_ratio = float(remote_tex.get_width()) / float(remote_tex.get_height())
	var plug_part = r_ratio * (229.0 / 1024.0) / (141.0 / 320.0)      # a plug's height, as a part of the tester's
	if Global.mobile_ui != null:
		# Phones: zoomed out so the whole of it shows, the plugs to drag above and the labels below.
		plug_drop = 70.0
		tester_height = minf(MAX_HEIGHT, (vp.y - plug_drop - 104.0) / (1.0 + plug_part))
	var m_width = tester_height * m_ratio
	var r_width = tester_height * r_ratio

	var total_width = m_width + TESTER_GAP + r_width
	var start_x = (vp.x - total_width) / 2.0
	var start_y = (vp.y - tester_height) / 2.0 + 40.0  # offset down for plug space
	if Global.mobile_ui != null:
		start_y = 36.0 + tester_height * plug_part + plug_drop

	# ── MASTER UNIT ───────────────────────────────────────────────────────────
	_master_container = Control.new()
	_master_container.position = Vector2(start_x, start_y)
	_master_container.size = Vector2(m_width, tester_height)
	add_child(_master_container)

	# 1. Slot background (matching beige casing color)
	_slot_x = m_width * (231.0 / 1010.0)
	_slot_y = tester_height * (850.0 / 1557.0)
	_slot_w = m_width * (115.0 / 1010.0)
	_slot_h = tester_height * (50.0 / 1557.0)
	
	var slot_bg = ColorRect.new()
	slot_bg.color = Color(0.957, 0.937, 0.89) # Perfect casing beige
	slot_bg.position = Vector2(_slot_x, _slot_y)
	slot_bg.size = Vector2(_slot_w, _slot_h)
	slot_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_master_container.add_child(slot_bg)

	# 2. Physical sliding button (cropped grey knob from TESTER_BUTTON.png)
	_physical_button = TextureRect.new()
	var btn_atlas = AtlasTexture.new()
	btn_atlas.atlas = load("res://assets/RJ45 Assets/TESTER_BUTTON.png")
	btn_atlas.region = Rect2(60, 0, 58, 58) # Crop to the grey knob
	_physical_button.texture = btn_atlas
	_physical_button.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_physical_button.stretch_mode = TextureRect.STRETCH_SCALE
	_physical_button.size = Vector2(_slot_h, _slot_h) # Square knob matching slot height
	_physical_button.position = Vector2(_slot_x, _slot_y) # Start at OFF (left)
	_physical_button.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_master_container.add_child(_physical_button)

	# 3. Master background casing image (drawn on top of the slot bg and switch knob)
	var master_img = TextureRect.new()
	master_img.texture = master_tex
	master_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	master_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	master_img.position = Vector2.ZERO
	master_img.size = Vector2(m_width, tester_height)
	master_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_master_container.add_child(master_img)

	# Master LEDs (9 total: 1-8 + G)
	for i in range(M_LEDS.size()):
		var led = _create_led_overlay(m_width, tester_height, M_LEDS[i])
		_master_container.add_child(led)
		_master_leds.append(led)

	# Power LED
	_power_led = _create_led_overlay(m_width, tester_height, M_POWER_POS)
	_master_container.add_child(_power_led)

	# ON button (clickable overlay positioned directly over the switch slot)
	_on_button = Control.new()
	if Global.is_mobile:
		# Centered larger tap area for mobile touch devices
		var touch_w = max(_slot_w + 40.0, 80.0)
		var touch_h = max(_slot_h + 40.0, 80.0)
		_on_button.size = Vector2(touch_w, touch_h)
		_on_button.position = Vector2(_slot_x + _slot_w / 2.0 - touch_w / 2.0, _slot_y + _slot_h / 2.0 - touch_h / 2.0)
	else:
		_on_button.position = Vector2(_slot_x - 10.0, _slot_y - 10.0)
		_on_button.size = Vector2(_slot_w + 20.0, _slot_h + 20.0)
	_on_button.mouse_filter = Control.MOUSE_FILTER_STOP
	_on_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_on_button.gui_input.connect(_on_power_button_input)
	_on_button.modulate.a = 0.0   # Hidden until both plugs inserted
	_master_container.add_child(_on_button)

	# ON button highlight glow - upgraded to a rounded glowing panel
	var btn_highlight = Panel.new()
	btn_highlight.name = "Highlight"
	var hl_style = StyleBoxFlat.new()
	hl_style.bg_color = Color(0.0, 1.0, 0.3, 0.15) # Light translucent green
	hl_style.border_width_left = 1
	hl_style.border_width_top = 1
	hl_style.border_width_right = 1
	hl_style.border_width_bottom = 1
	hl_style.border_color = Color(0.0, 1.0, 0.3, 0.4)
	hl_style.corner_radius_top_left = 6
	hl_style.corner_radius_top_right = 6
	hl_style.corner_radius_bottom_left = 6
	hl_style.corner_radius_bottom_right = 6
	hl_style.shadow_color = Color(0.0, 1.0, 0.3, 0.25)
	hl_style.shadow_size = 6
	btn_highlight.add_theme_stylebox_override("panel", hl_style)
	btn_highlight.size = _on_button.size
	btn_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_on_button.add_child(btn_highlight)

	# ── REMOTE UNIT ───────────────────────────────────────────────────────────
	_remote_container = Control.new()
	_remote_container.position = Vector2(start_x + m_width + TESTER_GAP, start_y)
	_remote_container.size = Vector2(r_width, tester_height)
	add_child(_remote_container)

	var remote_img = TextureRect.new()
	remote_img.texture = remote_tex
	remote_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	remote_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	remote_img.position = Vector2.ZERO
	remote_img.size = Vector2(r_width, tester_height)
	remote_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_remote_container.add_child(remote_img)

	# Remote LEDs (9 total: 1-8 + G)
	for i in range(R_LEDS.size()):
		var led = _create_led_overlay(r_width, tester_height, R_LEDS[i])
		_remote_container.add_child(led)
		_remote_leds.append(led)

	# ── LABELS ────────────────────────────────────────────────────────────────
	var master_label = Label.new()
	master_label.text = "MASTER"
	master_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	master_label.add_theme_font_size_override("font_size", 16)
	master_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	master_label.position = Vector2(start_x, start_y + tester_height + 8)
	master_label.size = Vector2(m_width, 24)
	master_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(master_label)

	var remote_label = Label.new()
	remote_label.text = "REMOTE"
	remote_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	remote_label.add_theme_font_size_override("font_size", 16)
	remote_label.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	remote_label.position = Vector2(start_x + m_width + TESTER_GAP, start_y + tester_height + 8)
	remote_label.size = Vector2(r_width, 24)
	remote_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(remote_label)

	# ── RJ45 PLUGS (clickable, with blue cable jacket) ───────────────────────
	var plug_atlas = AtlasTexture.new()
	plug_atlas.atlas = rj45_tex
	plug_atlas.region = Rect2(248, 61, 141, 320) # Crop transparent margins perfectly

	# Plug A → above Master's top-center port (calibrated width and height with aspect ratio)
	var plug_w_a = m_width * (207.0 / 1010.0)
	var plug_h_a = plug_w_a / (141.0 / 320.0)

	_plug_a = _create_rj45_plug(plug_atlas, "End A", plug_w_a, plug_h_a)
	add_child(_plug_a)
	var port_a_cx = start_x + m_width * 0.50
	start_x_pos_a = port_a_cx - plug_w_a / 2.0
	start_y_pos_a = start_y - plug_h_a - plug_drop
	_plug_a.position = Vector2(start_x_pos_a, start_y_pos_a)
	_plug_a.gui_input.connect(func(event): _on_plug_gui_input(event, "A"))

	# Plug B → above Remote's top-center port (calibrated width and height with aspect ratio)
	var plug_w_b = r_width * (229.0 / 1024.0)
	var plug_h_b = plug_w_b / (141.0 / 320.0)

	_plug_b = _create_rj45_plug(plug_atlas, "End B", plug_w_b, plug_h_b)
	add_child(_plug_b)
	var port_b_cx = start_x + m_width + TESTER_GAP + r_width * 0.50
	start_x_pos_b = port_b_cx - plug_w_b / 2.0
	start_y_pos_b = start_y - plug_h_b - plug_drop
	_plug_b.position = Vector2(start_x_pos_b, start_y_pos_b)
	_plug_b.gui_input.connect(func(event): _on_plug_gui_input(event, "B"))

	# ── Instruction label ─────────────────────────────────────────────────────
	var instruction = Label.new()
	instruction.name = "InstructionLabel"
	instruction.text = "Drag or click each RJ45 connector to insert into the tester"
	instruction.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instruction.add_theme_font_size_override("font_size", 14)
	instruction.add_theme_color_override("font_color", Color(0.0, 0.85, 1.0, 0.9))
	instruction.position = Vector2(0, start_y + tester_height + 35)
	instruction.size = Vector2(vp.x, 24)
	instruction.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(instruction)

	# ── Cable Loop (connecting Plug A and Plug B dynamically) ──
	var cable_loop = Line2D.new()
	cable_loop.name = "CableLoop"
	cable_loop.width = plug_w_a * 0.75
	cable_loop.default_color = Color(0.15, 0.4, 0.8)
	add_child(cable_loop)
	move_child(cable_loop, 0)


func _set_led_color(led: Panel, color: Color):
	var style = StyleBoxFlat.new()
	style.corner_radius_top_left = 3
	style.corner_radius_top_right = 3
	style.corner_radius_bottom_left = 3
	style.corner_radius_bottom_right = 3
	
	if color.a == 0.0:
		style.bg_color = Color(0.1, 0.1, 0.1, 0.4) # Dark transparent off state
		style.shadow_size = 0
	else:
		style.bg_color = color
		style.shadow_color = Color(color.r, color.g, color.b, 0.6)
		style.shadow_size = 5 # Beautiful soft neon glow!
		
	led.add_theme_stylebox_override("panel", style)


func _fade_led_color(led: Panel, target_color: Color, duration: float = 0.15):
	var current_style = led.get_theme_stylebox("panel") as StyleBoxFlat
	var start_color = current_style.bg_color if current_style else Color(0.1, 0.1, 0.1, 0.4)
	
	var tween = create_tween()
	var new_style = StyleBoxFlat.new()
	new_style.corner_radius_top_left = 3
	new_style.corner_radius_top_right = 3
	new_style.corner_radius_bottom_left = 3
	new_style.corner_radius_bottom_right = 3
	
	new_style.bg_color = start_color
	led.add_theme_stylebox_override("panel", new_style)
	
	tween.tween_property(new_style, "bg_color", target_color, duration)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		
	if target_color.a == 0.0:
		tween.parallel().tween_property(new_style, "shadow_size", 0, duration)
	else:
		new_style.shadow_color = Color(target_color.r, target_color.g, target_color.b, 0.6)
		tween.parallel().tween_property(new_style, "shadow_size", 5, duration)


func _create_led_overlay(parent_w: float, parent_h: float, led_data) -> Panel:
	var led = Panel.new()
	led.position = Vector2(parent_w * led_data[0], parent_h * led_data[1])
	led.size = Vector2(parent_w * led_data[2], parent_h * led_data[3])
	led.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_set_led_color(led, C_OFF)
	return led


func _create_rj45_plug(tex: Texture2D, label_text: String, w: float, h: float) -> Control:
	var total_h = h + 80  # extra space for label/offset
	var container = Control.new()
	container.size = Vector2(w, total_h)
	container.mouse_filter = Control.MOUSE_FILTER_STOP
	container.mouse_default_cursor_shape = Control.CURSOR_DRAG

	# RJ45 connector image (add FIRST so CableJacket Line2D can draw on top of it)
	var img = TextureRect.new()
	img.texture = tex
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	img.size = Vector2(w, h)
	img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	img.flip_v = true # Flip vertically so pins face down / tab faces up (into port)
	container.add_child(img)

	# Blue cable jacket stub (drawn inside the boot so no gaps are visible)
	var cable = Line2D.new()
	cable.name = "CableJacket"
	cable.width = w * 0.75
	cable.default_color = Color(0.15, 0.4, 0.8)
	# Now that it's flipped, cable entry is at the top of the plug image
	cable.add_point(Vector2(w / 2.0, 15.0))       # starts inside the top cable boot
	cable.add_point(Vector2(w / 2.0, 45.0))       # extends a small distance into the boot
	container.add_child(cable)

	# Label
	var lbl = Label.new()
	lbl.text = label_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", 13)
	lbl.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0))
	lbl.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	lbl.add_theme_constant_override("shadow_outline_size", 3)
	lbl.position = Vector2(-10, -20)
	lbl.size = Vector2(w + 20, 20)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	container.add_child(lbl)

	return container


# ═══════════════════════════════════════════════════════════════════════════════
# ANIMATIONS
# ═══════════════════════════════════════════════════════════════════════════════

func _animate_entrance():
	modulate.a = 0.0
	var fade = create_tween()
	fade.tween_property(self, "modulate:a", 1.0, 0.5).set_trans(Tween.TRANS_SINE)

	# Pulse plugs to indicate interactivity
	_plug_a_pulse_tween = _start_plug_pulse(_plug_a)
	_plug_b_pulse_tween = _start_plug_pulse(_plug_b)


func _start_plug_pulse(plug: Control) -> Tween:
	var pulse = create_tween().set_loops()
	pulse.tween_property(plug, "modulate", Color(1.3, 1.3, 1.6, 1.0), 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(plug, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return pulse


# ═══════════════════════════════════════════════════════════════════════════════
# PLUG INSERTION
# ═══════════════════════════════════════════════════════════════════════════════

# ═══════════════════════════════════════════════════════════════════════════════
# PLUG INSERTION & DRAG AND DROP
# ═══════════════════════════════════════════════════════════════════════════════

func _on_plug_gui_input(event: InputEvent, end: String):
	if (end == "A" and _plug_a_inserted) or (end == "B" and _plug_b_inserted):
		return
		
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_dragging_plug = end
			var plug = _plug_a if end == "A" else _plug_b
			_drag_offset = plug.global_position - get_global_mouse_position()
			plug.z_index = 10
			_dragged_distance = 0.0
			
			# Stop pulse animation if active
			var pulse_tween = _plug_a_pulse_tween if end == "A" else _plug_b_pulse_tween
			if pulse_tween and pulse_tween.is_valid():
				pulse_tween.kill()
			plug.modulate = Color.WHITE
		else:
			if _dragging_plug == end:
				_dragging_plug = ""
				var plug = _plug_a if end == "A" else _plug_b
				plug.z_index = 0
				
				# If they barely moved the plug, treat it as a click and auto-insert!
				if _dragged_distance < 10.0:
					_insert_plug(end)
				else:
					_check_snap_on_release(end)


func _input(event: InputEvent):
	if _dragging_plug != "":
		if event is InputEventMouseMotion or event is InputEventScreenDrag:
			var plug = _plug_a if _dragging_plug == "A" else _plug_b
			plug.global_position = get_global_mouse_position() + _drag_offset
			_dragged_distance += event.relative.length()


func _check_snap_on_release(end: String):
	var plug = _plug_a if end == "A" else _plug_b
	var target_container = _master_container if end == "A" else _remote_container
	
	# Calculate port center in global coordinates
	var port_g_cx = target_container.global_position.x + target_container.size.x / 2.0
	var port_g_cy = target_container.global_position.y
	var port_gpos = Vector2(port_g_cx, port_g_cy)
	
	# Calculate plug center in global coordinates
	var plug_gpos = plug.global_position + plug.size / 2.0
	
	# If within 150 pixels of the port, snap it in!
	if plug_gpos.distance_to(port_gpos) < 150.0:
		_insert_plug(end)
	else:
		# Return to starting position with a smooth animation
		var start_y = start_y_pos_a if end == "A" else start_y_pos_b
		var start_x = start_x_pos_a if end == "A" else start_x_pos_b
		
		var tween = create_tween().set_parallel(true)
		tween.tween_property(plug, "position:y", start_y, 0.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		tween.tween_property(plug, "position:x", start_x, 0.4) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		
		# Restart the pulse animation
		if end == "A":
			_plug_a_pulse_tween = _start_plug_pulse(_plug_a)
		else:
			_plug_b_pulse_tween = _start_plug_pulse(_plug_b)


func _insert_plug(end: String):
	var plug: Control
	var target_container: Control
	var pulse_tween: Tween

	var plug_visible_h = 0.0
	var target_y = 0.0

	if end == "A":
		plug = _plug_a
		target_container = _master_container
		pulse_tween = _plug_a_pulse_tween
		_plug_a_inserted = true
		plug_visible_h = plug.get_child(0).size.y
		target_y = target_container.position.y + tester_height * (120.0 / 1557.0) - plug_visible_h
	else:
		plug = _plug_b
		target_container = _remote_container
		pulse_tween = _plug_b_pulse_tween
		_plug_b_inserted = true
		plug_visible_h = plug.get_child(0).size.y
		target_y = target_container.position.y + tester_height * (255.0 / 1536.0) - plug_visible_h

	# Stop pulse animation
	if pulse_tween and pulse_tween.is_valid():
		pulse_tween.kill()
	plug.modulate = Color.WHITE
	plug.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Bring plug to back (drawn behind tester casing)
	move_child(plug, 0)

	# Animate plug sliding down into the port (seated deep to eliminate any gaps)
	var target_x = target_container.position.x + target_container.size.x / 2.0 - plug.size.x / 2.0

	var tween = create_tween().set_parallel(true)
	# Overshoot slide
	tween.tween_property(plug, "position:y", target_y, 0.4) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(plug, "position:x", target_x, 0.4) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Scale punch for visual snap feedback
	tween.tween_property(plug, "scale", Vector2(1.08, 1.08), 0.15)
	
	await tween.finished
	
	# Bounce scale back to normal
	var bounce = create_tween()
	bounce.tween_property(plug, "scale", Vector2.ONE, 0.15) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await bounce.finished
	
	_check_both_inserted()


func _check_both_inserted():
	if not (_plug_a_inserted and _plug_b_inserted):
		return

	# State Machine: Both plugs are inserted
	Global.cable_state = Global.CableState.INSERTED
	_state = TesterState.PLUGS_INSERTED

	# Update instruction
	var instruction = get_node_or_null("InstructionLabel")
	if instruction:
		instruction.text = "Press the ON switch on the Master tester to begin"

	# Show and pulse the ON button
	var show_tween = create_tween()
	show_tween.tween_property(_on_button, "modulate:a", 1.0, 0.3)

	# Pulse the button highlight
	var highlight = _on_button.get_node("Highlight")
	highlight.modulate.a = 0.0
	var pulse = create_tween().set_loops()
	pulse.tween_property(highlight, "modulate:a", 1.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	pulse.tween_property(highlight, "modulate:a", 0.0, 0.5) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	plugs_inserted.emit()


# ═══════════════════════════════════════════════════════════════════════════════
# POWER BUTTON & TEST SEQUENCE
# ═══════════════════════════════════════════════════════════════════════════════

func _on_power_button_input(event: InputEvent):
	if not (_plug_a_inserted and _plug_b_inserted):
		return
	if _test_started:
		return
	if not (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed):
		return

	# State Machine: Testing
	Global.cable_state = Global.CableState.TESTING
	_state = TesterState.TESTING

	_test_started = true
	_on_button.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Stop highlight pulse
	var highlight = _on_button.get_node("Highlight")
	if highlight:
		highlight.modulate.a = 0.0
		highlight.hide()

	# Click sound & visual switch sliding feedback!
	Global.play_click()
	
	# Animate the switch sliding RIGHT to ON position!
	var btn_tween = create_tween()
	var btn_x_on = _slot_x + _slot_w - _physical_button.size.x
	btn_tween.tween_property(_physical_button, "position:x", btn_x_on, 0.25)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	
	# Turn on power LED with glow!
	_fade_led_color(_power_led, C_POWER, 0.15)

	# Update instruction
	var instruction = get_node_or_null("InstructionLabel")
	if instruction:
		instruction.text = "Testing cable continuity..."

	await btn_tween.finished
	await get_tree().create_timer(0.35).timeout
	await _run_test_sequence()


func _run_test_sequence():
	var t568a = ["White_Green", "Green", "White_Orange", "Blue", "White_Blue", "Orange", "White_Brown", "Brown"]
	var t568b = ["White_Orange", "Orange", "White_Green", "Blue", "White_Blue", "Green", "White_Brown", "Brown"]

	# Helper to count matches for a specific schema
	var get_schema_matches = func(schema_a: Array, schema_b: Array) -> int:
		var m = 0
		for i in range(8):
			var a_ok = i < slots_data_a.size() and slots_data_a[i] == schema_a[i]
			var b_ok = i < slots_data_b.size() and slots_data_b[i] == schema_b[i]
			if a_ok and b_ok:
				m += 1
		return m

	# Helper to count individual pin matches (across both sides, max 16) for closest match selection when failing
	var get_total_pin_matches = func(schema_a: Array, schema_b: Array) -> int:
		var m = 0
		for i in range(8):
			if i < slots_data_a.size() and slots_data_a[i] == schema_a[i]:
				m += 1
			if i < slots_data_b.size() and slots_data_b[i] == schema_b[i]:
				m += 1
		return m

	# The 4 valid configurations
	var schemas = [
		{"name": "Straight Through (T568B)", "a": t568b, "b": t568b},
		{"name": "Straight Through (T568A)", "a": t568a, "b": t568a},
		{"name": "Crossover Cable", "a": t568a, "b": t568b},
		{"name": "Crossover Cable", "a": t568b, "b": t568a}
	]

	# 1. First, check if there is a perfect match (match_count == 8)
	var perfect_schema = null
	if Global.is_tutorial_mode:
		var target_a = t568b
		var target_b = t568b
		if Global.selected_cable_type == "crossover":
			target_a = t568a
			target_b = t568b
		if get_schema_matches.call(target_a, target_b) == 8:
			perfect_schema = {
				"name": "Crossover Cable" if Global.selected_cable_type == "crossover" else "Straight Through (T568B)",
				"a": target_a,
				"b": target_b
			}
	else:
		for s in schemas:
			if get_schema_matches.call(s.a, s.b) == 8:
				perfect_schema = s
				break

	var expected_a = null
	var expected_b = null
	var cable_type_name = ""
	var all_correct = false

	if perfect_schema != null:
		# Declare pass!
		expected_a = perfect_schema.a
		expected_b = perfect_schema.b
		cable_type_name = perfect_schema.name
		all_correct = true
	else:
		if Global.is_tutorial_mode:
			if Global.selected_cable_type == "crossover":
				expected_a = t568a
				expected_b = t568b
				cable_type_name = "Crossover Cable"
			else:
				expected_a = t568b
				expected_b = t568b
				cable_type_name = "Straight Through (T568B)"
		else:
			# If match_count < 8, iterate through the 4 valid schemas and pick the one with the highest count of total pin matches.
			var best_schema = schemas[0]
			var max_pins = -1
			for s in schemas:
				var score = get_total_pin_matches.call(s.a, s.b)
				if score > max_pins:
					max_pins = score
					best_schema = s
			expected_a = best_schema.a
			expected_b = best_schema.b
			cable_type_name = best_schema.name
		all_correct = false

	# Sequential LED scan: test each pin 1-8
	for i in range(8):
		# Master LED i turns Yellow (Testing) with smooth fade
		_fade_led_color(_master_leds[i], C_TESTING, 0.15)
		
		# Find where the physical wire on Master slot i goes on Remote!
		var wire_color = slots_data_a[i] if i < slots_data_a.size() else ""
		var remote_pin = slots_data_b.find(wire_color) if wire_color != "" else -1
		
		# If connected to a Remote slot, light it up Yellow (Testing) with smooth fade
		if remote_pin != -1 and remote_pin < 8:
			_fade_led_color(_remote_leds[remote_pin], C_TESTING, 0.15)
			
		# Visual Latency: Player sweeps with 350ms of Yellow probe
		await get_tree().create_timer(0.35).timeout

		# Validate Master pin i
		var correct_a = i < slots_data_a.size() and slots_data_a[i] == expected_a[i]
		_fade_led_color(_master_leds[i], C_PASS if correct_a else C_FAIL, 0.15)

		# Validate Remote pin
		var expected_remote_pin = expected_b.find(expected_a[i])
		if remote_pin == expected_remote_pin and correct_a:
			_fade_led_color(_remote_leds[expected_remote_pin], C_PASS, 0.15)
		else:
			if remote_pin != -1 and remote_pin < 8:
				_fade_led_color(_remote_leds[remote_pin], C_FAIL, 0.15)

		# Visual Latency: evaluation delay (150ms)
		await get_tree().create_timer(0.15).timeout

	# Ground LED (G) — matches overall result
	await get_tree().create_timer(0.2).timeout
	_fade_led_color(_master_leds[8], C_PASS if all_correct else C_FAIL, 0.15)
	_fade_led_color(_remote_leds[8], C_PASS if all_correct else C_FAIL, 0.15)

	await get_tree().create_timer(1.0).timeout

	# Update instruction
	var instruction = get_node_or_null("InstructionLabel")
	if instruction:
		if all_correct:
			instruction.text = "PASS — " + cable_type_name + "!"
			instruction.add_theme_color_override("font_color", Color(0.1, 1.0, 0.3))
		else:
			instruction.text = "FAIL — Incorrect wiring detected"
			instruction.add_theme_color_override("font_color", Color(1.0, 0.2, 0.2))

	# ── Flash result 4 times ──────────────────────────────────────────────────
	var result_color = C_PASS if all_correct else C_FAIL
	for _j in range(4):
		for k in range(9):
			_set_led_color(_master_leds[k], C_OFF)
			_set_led_color(_remote_leds[k], C_OFF)
		await get_tree().create_timer(0.18).timeout
		for k in range(9):
			_set_led_color(_master_leds[k], result_color)
			_set_led_color(_remote_leds[k], result_color)
		await get_tree().create_timer(0.18).timeout

	# Set state to DONE
	_state = TesterState.DONE

	# Animate the switch sliding back to OFF (left)
	var reset_tween = create_tween().set_parallel(true)
	reset_tween.tween_property(_physical_button, "position:x", _slot_x, 0.25)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_fade_led_color(_power_led, C_OFF, 0.15)

	await get_tree().create_timer(0.5).timeout
	
	if all_correct:
		_show_test_finished_button()
	else:
		test_completed.emit(false)


func _show_test_finished_button() -> void:
	var btn = Button.new()
	btn.name = "TestFinishedButton"
	btn.text = "Test Finished"
	
	# Premium Font & Outlines
	var font_bold = load("res://FONTS/tt_bells_2/TT Bells Trial Bold.otf")
	if font_bold:
		btn.add_theme_font_override("font", font_bold)
	btn.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.75))
	btn.add_theme_constant_override("shadow_offset_x", 1)
	btn.add_theme_constant_override("shadow_offset_y", 1)
	btn.add_theme_constant_override("outline_size", 3)
	btn.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	
	# Set flat stylebox for normal, hover, pressed states - Emerald/Mint Green
	var style_normal = StyleBoxFlat.new()
	style_normal.bg_color = Color(0.05, 0.45, 0.25, 0.45) # emerald glass
	style_normal.corner_radius_top_left = 16
	style_normal.corner_radius_top_right = 16
	style_normal.corner_radius_bottom_left = 16
	style_normal.corner_radius_bottom_right = 16
	style_normal.border_width_left = 2
	style_normal.border_width_top = 2
	style_normal.border_width_right = 2
	style_normal.border_width_bottom = 2
	style_normal.border_color = Color(0.3, 0.85, 0.5, 0.6)
	style_normal.shadow_color = Color(0.0, 0.8, 0.3, 0.22) # glow
	style_normal.shadow_size = 12
	btn.add_theme_stylebox_override("normal", style_normal)
	
	var style_hover = StyleBoxFlat.new()
	style_hover.bg_color = Color(0.08, 0.55, 0.32, 0.6)
	style_hover.corner_radius_top_left = 16
	style_hover.corner_radius_top_right = 16
	style_hover.corner_radius_bottom_left = 16
	style_hover.corner_radius_bottom_right = 16
	style_hover.border_width_left = 2
	style_hover.border_width_top = 2
	style_hover.border_width_right = 2
	style_hover.border_width_bottom = 2
	style_hover.border_color = Color(0.5, 1.0, 0.7, 0.8)
	style_hover.shadow_color = Color(0.0, 0.8, 0.3, 0.35)
	style_hover.shadow_size = 16
	btn.add_theme_stylebox_override("hover", style_hover)
	
	var style_pressed = StyleBoxFlat.new()
	style_pressed.bg_color = Color(0.03, 0.35, 0.18, 0.75)
	style_pressed.corner_radius_top_left = 16
	style_pressed.corner_radius_top_right = 16
	style_pressed.corner_radius_bottom_left = 16
	style_pressed.corner_radius_bottom_right = 16
	style_pressed.border_width_left = 2
	style_pressed.border_width_top = 2
	style_pressed.border_width_right = 2
	style_pressed.border_width_bottom = 2
	style_pressed.border_color = Color(0.2, 0.7, 0.4, 0.8)
	style_pressed.shadow_color = Color(0.0, 0.8, 0.3, 0.15)
	style_pressed.shadow_size = 6
	btn.add_theme_stylebox_override("pressed", style_pressed)
	
	# Hover scaling / micro-animation
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.mouse_entered.connect(func():
		var t = create_tween()
		t.tween_property(btn, "scale", Vector2(1.05, 1.05), 0.12).set_trans(Tween.TRANS_SINE)
	)
	btn.mouse_exited.connect(func():
		var t = create_tween()
		t.tween_property(btn, "scale", Vector2(1.0, 1.0), 0.12).set_trans(Tween.TRANS_SINE)
	)
	btn.button_down.connect(func():
		var t = create_tween()
		t.tween_property(btn, "scale", Vector2(0.92, 0.92), 0.08).set_trans(Tween.TRANS_SINE)
	)
	btn.button_up.connect(func():
		var t = create_tween()
		var target_scale = Vector2(1.05, 1.05) if btn.is_hovered() else Vector2(1.0, 1.0)
		t.tween_property(btn, "scale", target_scale, 0.08).set_trans(Tween.TRANS_SINE)
	)
	
	# Positioning responsively at the bottom center
	btn.anchor_left = 0.5
	btn.anchor_right = 0.5
	btn.anchor_top = 1.0
	btn.anchor_bottom = 1.0
	btn.grow_horizontal = Control.GROW_DIRECTION_BOTH
	btn.grow_vertical = Control.GROW_DIRECTION_BEGIN
	
	if Global.is_mobile:
		btn.custom_minimum_size = Vector2(260, 72)
		btn.size = Vector2(260, 72)
		btn.add_theme_font_size_override("font_size", 22)
		btn.offset_left = -130
		btn.offset_right = 130
		btn.offset_top = -120
		btn.offset_bottom = -48
	else:
		btn.custom_minimum_size = Vector2(220, 56)
		btn.size = Vector2(220, 56)
		btn.add_theme_font_size_override("font_size", 18)
		btn.offset_left = -110
		btn.offset_right = 110
		btn.offset_top = -100
		btn.offset_bottom = -44
	
	btn.pivot_offset = btn.size / 2.0
	add_child(btn)
	
	# Fading in with standard elegant transition
	btn.modulate.a = 0.0
	var fade = create_tween()
	fade.tween_property(btn, "modulate:a", 1.0, 0.3).set_trans(Tween.TRANS_SINE)
	
	btn.pressed.connect(func():
		Global.play_click()
		test_completed.emit(true)
	)


# ═══════════════════════════════════════════════════════════════════════════════
# CABLE LOOP PROCESS & DYNAMIC RENDER
# ═══════════════════════════════════════════════════════════════════════════════

func _process(_delta: float) -> void:
	_update_cable_loop()


func _update_cable_loop() -> void:
	var loop = get_node_or_null("CableLoop")
	if not loop or not _plug_a or not _plug_b:
		return
		
	# Find entry points relative to Tester (parent)
	var local_entry_a = _plug_a.position + Vector2(_plug_a.size.x / 2.0, 15.0)
	var local_entry_b = _plug_b.position + Vector2(_plug_b.size.x / 2.0, 15.0)
	
	var p0 = local_entry_a
	var p3 = local_entry_b
	
	# Control points to make a beautiful arch/loop going upwards
	var dist = (p3 - p0).length()
	var cp_h = max(dist * 0.45, 120.0)
	
	var p1 = p0 - Vector2(0, cp_h)
	var p2 = p3 - Vector2(0, cp_h)
	
	var points = PackedVector2Array()
	var steps = 24
	for i in range(steps + 1):
		var t = float(i) / steps
		var q0 = p0.lerp(p1, t)
		var q1 = p1.lerp(p2, t)
		var q2 = p2.lerp(p3, t)
		var r0 = q0.lerp(q1, t)
		var r1 = q1.lerp(q2, t)
		points.append(r0.lerp(r1, t))
		
	loop.points = points
