extends Control

signal crimping_completed(success: bool)

const TARGET_SEQUENCE = ["White_Orange", "Orange", "White_Green", "Blue", "White_Blue", "Green", "White_Brown", "Brown"]

var wire_scene    = preload("res://minigames/rj45_crimper/wire.tscn")
var tester_scene  = preload("res://minigames/rj45_crimper/tester.tscn")

@onready var plug_visual         = $Background/VBoxContainer/CenterContainer/PlugVisual
@onready var slot_container      = $Background/VBoxContainer/CenterContainer/PlugVisual/SlotContainer
@onready var crimp_button        = $Background/VBoxContainer/ButtonContainer/CrimpButton
@onready var wire_base_container = $Background/WireBaseContainer
@onready var inventory_margin    = $Background/VBoxContainer/MarginContainer2

var all_wires: Array = []
var crimped := false
var all_placed := false  # becomes true once all 8 wires are in slots

var current_end_phase: String = "A"
var slots_data_a: Array = []
var slots_data_b: Array = []
var phase_label: Label = null
var completed_plug_a: TextureRect = null

# ──────────────────────────────────────────────────────────────────────────────
func _update_phase_title():
	if not phase_label:
		phase_label = Label.new()
		phase_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		phase_label.add_theme_font_size_override("font_size", 22)
		phase_label.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0)) # Cyan glow
		phase_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
		phase_label.add_theme_constant_override("shadow_outline_size", 5)
		
		var vbox = $Background/VBoxContainer
		vbox.add_child(phase_label)
		vbox.move_child(phase_label, 0)

	if current_end_phase == "A":
		phase_label.text = "CRIMPING END A (1 of 2)"
		crimp_button.text = "Crimp End A"
	else:
		phase_label.text = "CRIMPING END B (2 of 2)"
		crimp_button.text = "Crimp & Test Cable"

# ──────────────────────────────────────────────────────────────────────────────
func _process(_delta):
	_update_cable_jacket_curve()

# ──────────────────────────────────────────────────────────────────────────────
func _update_cable_jacket_curve():
	var jacket = wire_base_container.get_node_or_null("CableJacket")
	if not jacket:
		return
	
	if current_end_phase == "B" and completed_plug_a:
		# Use get_global_transform() method (available on all CanvasItems, including Controls)
		# — it correctly accounts for pivot_offset, rotation, and scale.
		var plug_a_xform = completed_plug_a.get_global_transform()
		var wire_base_xform = wire_base_container.get_global_transform()
		
		# Target: bottom-center of End A plug (slightly past 300 to overshoot into the socket)
		var exit_a_global = plug_a_xform * Vector2(150, 310)
		var local_plug_a = wire_base_xform.affine_inverse() * exit_a_global
		
		# Direction of exit for End A (pointing "down" relative to End A's rotation)
		var exit_dir_a_global = (plug_a_xform * Vector2(150, 410)) - exit_a_global
		var exit_dir_a_local = (wire_base_xform.affine_inverse() * (exit_a_global + exit_dir_a_global)) - local_plug_a
		
		# Scale control point strength based on actual distance between start and end
		var dist = local_plug_a.length()
		var cp_strength = max(dist * 0.6, 150.0)
		
		# Build a beautiful Bezier loop
		var points = PackedVector2Array()
		var steps = 20
		var p0 = Vector2.ZERO
		var p3 = local_plug_a
		var p1 = p0 + Vector2(0, cp_strength)
		var p2 = p3 + exit_dir_a_local.normalized() * cp_strength
		
		for i in range(steps + 1):
			var t = float(i) / steps
			var q0 = p0.lerp(p1, t)
			var q1 = p1.lerp(p2, t)
			var q2 = p2.lerp(p3, t)
			var r0 = q0.lerp(q1, t)
			var r1 = q1.lerp(q2, t)
			points.append(r0.lerp(r1, t))
			
		jacket.points = points
	else:
		# Straight line going down off-screen
		jacket.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 800)])

# ──────────────────────────────────────────────────────────────────────────────
func _ready():
	# Apply a frosted glass screen blur shader to the background
	var blur_shader = Shader.new()
	blur_shader.code = """
shader_type canvas_item;
uniform float lod : hint_range(0.0, 5.0) = 3.2;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;
void fragment() {
	vec4 color = textureLod(screen_texture, SCREEN_UV, lod);
	COLOR = mix(color, vec4(0.08, 0.09, 0.12, 0.5), 0.5);
}
"""
	var blur_mat = ShaderMaterial.new()
	blur_mat.shader = blur_shader
	$Background.material = blur_mat
	crimp_button.pressed.connect(_on_crimp_button_pressed)
	# Hide crimp button and zero its alpha so it fades in smoothly later
	crimp_button.modulate.a = 0.0
	crimp_button.hide()
	
	Global.cable_state = Global.CableState.UNCRIMPED

	# Hide old single-tester-visuals row if it exists in the tscn
	if has_node("Background/VBoxContainer/MarginContainer"):
		$Background/VBoxContainer/MarginContainer.hide()

	_update_phase_title()

	# ── Phase 1: RJ45 connector is hidden; show only the slot placeholders ──
	plug_visual.self_modulate.a = 0.0   # invisible but occupies layout space
	# Defer pivot_offset and slot positioning until layout has resolved the node's size
	await get_tree().process_frame
	plug_visual.pivot_offset = plug_visual.size / 2.0

	# Number each slot placeholder (1–8) and style them in a compressed layout (30px spacing)
	# so they are closer together and align better with the fanning wires.
	var idx = 1
	var center_x = plug_visual.size.x / 2.0
	var wide_spacing = 30.0
	var slots = slot_container.get_children()
	for i in range(slots.size()):
		var slot = slots[i]
		if slot.has_method("set_slot_number"):
			slot.set_slot_number(idx)
		slot.position = Vector2(center_x + (i - 3.5) * wide_spacing - 14.0, 133.0)
		idx += 1

	# ── Camera: start zoomed in so the slots appear big ──────────────────────
	var cam = Camera2D.new()
	cam.name = "ZoomCamera"
	var vp_size = get_viewport_rect().size
	cam.position = Vector2(vp_size.x / 2.0, vp_size.y / 2.0 + 40)
	cam.zoom = Vector2(1.6, 1.6)
	add_child(cam)
	cam.make_current()

	# ── Spawn wires in a randomised order ─────────────────────────────────────
	var colors = TARGET_SEQUENCE.duplicate()
	colors.shuffle()

	for i in range(colors.size()):
		var color_id = colors[i]
		var wire = wire_scene.instantiate()
		wire.color_id = color_id
		wire_base_container.add_child(wire)
		wire.position = Vector2(0, 0)
		wire.relax_offset = Vector2((i - 3.5) * 24, -250)
		wire.set_texture_and_color(
			load("res://assets/RJ45 Assets/" + color_id + ".png"),
			color_id
		)
		wire.wire_dropped.connect(_on_wire_dropped)
		all_wires.append(wire)

	# ── Cable jacket (thick blue outer sheath behind the thin wires) ──────────
	var jacket = Line2D.new()
	jacket.name = "CableJacket"
	jacket.width = 45.0
	jacket.default_color = Color(0.15, 0.4, 0.8)
	jacket.add_point(Vector2(0, 0))
	jacket.add_point(Vector2(0, 800))
	wire_base_container.add_child(jacket)
	wire_base_container.move_child(jacket, 0)


# ──────────────────────────────────────────────────────────────────────────────
func _on_wire_dropped(wire, drop_pos):
	var min_dist := 80.0
	var closest_slot = null

	for slot in slot_container.get_children():
		if not slot.has_wire():
			# Use the TOP-CENTER of each slot (the entrance to the RJ45 channels)
			var slot_top_center = slot.global_position + Vector2(slot.size.x / 2.0, 0.0)
			var dist = drop_pos.distance_to(slot_top_center)
			if dist < min_dist:
				min_dist = dist
				closest_slot = slot

	if closest_slot != null:
		closest_slot.assign_wire(wire)

	# Check if all 8 slots are now filled → trigger Phase 2
	if not all_placed:
		_check_all_slots_filled()


func _check_all_slots_filled():
	for slot in slot_container.get_children():
		if not slot.has_wire():
			return   # not done yet

	# All 8 filled!
	all_placed = true
	
	# Show the crimp button and fade it in
	crimp_button.modulate.a = 0.0
	crimp_button.show()
	var btn_fade = create_tween()
	btn_fade.tween_property(crimp_button, "modulate:a", 1.0, 0.4)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ──────────────────────────────────────────────────────────────────────────────
# Animations triggered on Crimp button click
# ──────────────────────────────────────────────────────────────────────────────
func _zoom_out_camera():
	var cam = get_node_or_null("ZoomCamera")
	if cam:
		var vp_size = get_viewport_rect().size
		var zoom_anim = create_tween().set_parallel(true)
		zoom_anim.tween_property(cam, "zoom",     Vector2(1.0, 1.0),               0.8)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		zoom_anim.tween_property(cam, "position", Vector2(vp_size.x / 2.0, vp_size.y / 2.0), 0.8)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await zoom_anim.finished


func _entrance_rj45_plug():
	# Try to load the wide-open texture if the user supplied it
	var wide_tex_path = "res://assets/RJ45 Assets/rj45_wide.png"
	if ResourceLoader.exists(wide_tex_path):
		plug_visual.texture = load(wide_tex_path)

	# Start slightly scaled down — then pop into place
	plug_visual.scale = Vector2(0.6, 0.6)
	plug_visual.pivot_offset = plug_visual.size / 2.0

	var entrance = create_tween().set_parallel(true)
	entrance.tween_property(plug_visual, "self_modulate:a", 1.0, 0.4)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	entrance.tween_property(plug_visual, "scale", Vector2(1.15, 1.15), 0.5)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await entrance.finished


func _compress_wires():
	# ── Sequential wire compression animation (one by one) ───────────────────
	# Tightly draw the slot coordinates closer together (8.5px spacing)
	# so they perfectly line up and fit inside the RJ45 tracks.
	var compress_tween = create_tween().set_parallel(true)
	var slots = slot_container.get_children()
	var center_x = plug_visual.size.x / 2.0
	var tight_spacing = 8.5

	for i in range(slots.size()):
		var slot = slots[i]
		var target_x = center_x + (i - 3.5) * tight_spacing - 14.0
		var delay = i * 0.12 # beautiful staggered delay
		
		# Animate the slot position
		compress_tween.tween_property(slot, "position:x", target_x, 0.45)\
			.set_delay(delay)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			
		# At the same time, shrink the width of the wire to become thinner (14.0 -> 4.5 px)
		if slot.has_wire():
			compress_tween.tween_property(slot.current_wire, "wire_width", 4.5, 0.45)\
				.set_delay(delay)\
				.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			
		# Fade out the slot's grey placeholder/number labels during compression
		if slot.has_method("hide_placeholder"):
			compress_tween.tween_callback(slot.hide_placeholder).set_delay(delay + 0.15)

	# Wait for the staggered zipping animation to complete
	await get_tree().create_timer(slots.size() * 0.12 + 0.5).timeout


# ──────────────────────────────────────────────────────────────────────────────
func _on_crimp_button_pressed():
	if crimped:
		return

	# All 8 slots must be filled (safety guard)
	for slot in slot_container.get_children():
		if not slot.has_wire():
			print("Fill all 8 slots before crimping!")
			return

	crimped = true
	crimp_button.disabled = true

	# Lock wire tips during animation
	for wire in all_wires:
		wire.tip_handle.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# 1. Zoom out the camera
	await _zoom_out_camera()

	# 2. Fade/scale in the RJ45 plug
	await _entrance_rj45_plug()

	# 3. Run the sequential wire compression animation first!
	await _compress_wires()

	# Reparent wire base under the plug immediately so they render behind the plug and scale/move with it.
	var saved_gpos = wire_base_container.global_position
	wire_base_container.get_parent().remove_child(wire_base_container)
	plug_visual.add_child(wire_base_container)
	wire_base_container.global_position = saved_gpos
	wire_base_container.show_behind_parent = true

	# ── Stage 1: Slide wire jacket up into the RJ45 plug ──────────────────
	var plug_bottom_y = plug_visual.global_position.y + plug_visual.size.y - 105
	var anim = create_tween().set_parallel(true)

	anim.tween_property(wire_base_container, "global_position:y",
		plug_bottom_y, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	anim.tween_property(inventory_margin, "modulate:a", 0.0, 0.45)
	anim.tween_property(crimp_button,     "modulate:a", 0.0, 0.45)

	# ── Stage 1.5: Wires push one-by-one deep into the RJ45 socket holes ──
	for i in range(all_wires.size()):
		var wire = all_wires[i]
		var delay = i * 0.08
		# Push tips -95.0px upward so they enter and seat perfectly in the connector channels
		anim.tween_property(wire, "tip_y_offset", -95.0, 0.45) \
			.set_delay(delay) \
			.set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_IN)

	await anim.finished

	# ── Stage 1.8: RJ45 socket tightens (crimp) ───────────────────────────
	var tighten_anim = create_tween()
	# Small shake
	tighten_anim.tween_property(plug_visual, "position:y", plug_visual.position.y - 5, 0.05)
	tighten_anim.tween_property(plug_visual, "position:y", plug_visual.position.y + 5, 0.05)
	tighten_anim.tween_property(plug_visual, "position:y", plug_visual.position.y,     0.05)

	# Swap to normal (tight) texture during the crunch
	tighten_anim.tween_callback(func():
		var normal_tex = load("res://assets/RJ45 Assets/rj45.png")
		if normal_tex:
			plug_visual.texture = normal_tex
	)

	# Scale down to normal (connector closes/tightens)
	tighten_anim.tween_property(plug_visual, "scale", Vector2(1.0, 1.0), 0.25) \
		.set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

	await tighten_anim.finished

	# Record the wire order placed in the slots
	var slot_order: Array = []
	for slot in slot_container.get_children():
		slot_order.append(slot.current_wire.color_id if slot.has_wire() else "")

	if current_end_phase == "A":
		slots_data_a = slot_order
		await get_tree().create_timer(0.5).timeout
		_transition_to_end_b()
	else:
		slots_data_b = slot_order

		# Hide wires and slots in the completed End B plug (clean crimped look)
		for child in wire_base_container.get_children():
			if child.name != "CableJacket":
				child.hide()
		slot_container.hide()

		Global.cable_state = Global.CableState.CRIMPED
		await get_tree().create_timer(0.8).timeout

		# Show "Cable Test" button on the left side of the screen
		_show_cable_test_button()


func _show_cable_test_button():
	var test_btn = Button.new()
	test_btn.name = "CableTestButton"
	test_btn.text = "  Cable Test  "
	test_btn.custom_minimum_size = Vector2(200, 55)
	test_btn.add_theme_font_size_override("font_size", 22)

	var vp = get_viewport_rect().size
	test_btn.position = Vector2(40, vp.y / 2.0 - 28)
	$Background.add_child(test_btn)

	# Fade in with a nice animation
	test_btn.modulate.a = 0.0
	var fade = create_tween()
	fade.tween_property(test_btn, "modulate:a", 1.0, 0.4) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	test_btn.pressed.connect(func():
		test_btn.queue_free()
		_start_cable_test()
	)


func _start_cable_test():
	# ── Fade out all crimping UI elements ──
	var fade_out = create_tween().set_parallel(true)
	fade_out.tween_property(plug_visual, "modulate:a", 0.0, 0.5)
	fade_out.tween_property(wire_base_container, "modulate:a", 0.0, 0.5)
	if completed_plug_a:
		fade_out.tween_property(completed_plug_a, "modulate:a", 0.0, 0.5)
	if phase_label:
		fade_out.tween_property(phase_label, "modulate:a", 0.0, 0.3)

	# Reset camera to default (no zoom)
	var cam = get_node_or_null("ZoomCamera")
	if cam:
		var vp_size = get_viewport_rect().size
		fade_out.tween_property(cam, "zoom", Vector2(1.0, 1.0), 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		fade_out.tween_property(cam, "position", Vector2(vp_size.x / 2.0, vp_size.y / 2.0), 0.6) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	await fade_out.finished

	# ── Spawn the new tester UI ──
	var tester = tester_scene.instantiate()
	tester.slots_data_a = slots_data_a
	tester.slots_data_b = slots_data_b
	$Background.add_child(tester)

	tester.test_completed.connect(_on_test_completed)


func _transition_to_end_b():
	current_end_phase = "B"
	_update_phase_title()
	
	var vp_size = get_viewport_rect().size
	
	# Duplicate the completed plug A visual with all its wires!
	completed_plug_a = plug_visual.duplicate()
	completed_plug_a.name = "CompletedPlugA"
	$Background.add_child(completed_plug_a)
	_make_static_visual(completed_plug_a)
	
	# Remove the jacket and hide all wires/slots from the completed plug A duplicate
	# so it looks like a cleanly crimped connector (only the RJ45 texture remains)
	var copy_wire_base = completed_plug_a.get_node_or_null("WireBaseContainer")
	if copy_wire_base:
		copy_wire_base.hide()
	var copy_slots = completed_plug_a.get_node_or_null("SlotContainer")
	if copy_slots:
		copy_slots.hide()
		
	completed_plug_a.pivot_offset = completed_plug_a.size / 2.0
	
	# Fade out the original plug and wires, while sliding/scaling completed_plug_a to the bottom-left
	var transition_tween = create_tween().set_parallel(true)
	transition_tween.tween_property(plug_visual, "self_modulate:a", 0.0, 0.5)
	transition_tween.tween_property(wire_base_container, "modulate:a", 0.0, 0.5)
	
	# Zoom camera back in to 1.6
	var cam = get_node_or_null("ZoomCamera")
	if cam:
		transition_tween.tween_property(cam, "zoom", Vector2(1.6, 1.6), 0.6)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		transition_tween.tween_property(cam, "position", Vector2(vp_size.x / 2.0, vp_size.y / 2.0 + 40), 0.6)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	
	# Slide completed_plug_a to its target global position (aligned with zoomed camera space)
	var target_pos = Vector2(vp_size.x * 0.25 - 75, vp_size.y - 180)
	transition_tween.tween_property(completed_plug_a, "global_position", target_pos, 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	transition_tween.tween_property(completed_plug_a, "scale", Vector2(0.5, 0.5), 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	transition_tween.tween_property(completed_plug_a, "rotation_degrees", -35.0, 0.6)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		
	await transition_tween.finished
	
	# Clean up the old wires
	for wire in all_wires:
		wire.queue_free()
	all_wires.clear()
	
	# Reset slots
	for slot in slot_container.get_children():
		slot.remove_wire()
		slot.show_placeholder()
		# Restore slot position to wide_spacing (30px)
		var i = slot.get_index()
		var center_x = plug_visual.size.x / 2.0
		slot.position = Vector2(center_x + (i - 3.5) * 30.0 - 14.0, 133.0)
	
	# Reparent wire_base_container back to Background
	if wire_base_container.get_parent() != $Background:
		wire_base_container.get_parent().remove_child(wire_base_container)
		$Background.add_child(wire_base_container)
	wire_base_container.show_behind_parent = false
	
	# Reset anchors and offsets for wire_base_container to default layout
	wire_base_container.anchor_left = 0.5
	wire_base_container.anchor_right = 0.5
	wire_base_container.anchor_top = 1.0
	wire_base_container.anchor_bottom = 1.0
	wire_base_container.offset_left = 0.0
	wire_base_container.offset_right = 0.0
	wire_base_container.offset_top = -100.0
	wire_base_container.offset_bottom = -100.0
	
	wire_base_container.modulate.a = 1.0
	
	# Reset plug visual properties
	plug_visual.self_modulate.a = 0.0
	plug_visual.scale = Vector2.ONE
	var wide_tex_path = "res://assets/RJ45 Assets/rj45_wide.png"
	if ResourceLoader.exists(wide_tex_path):
		plug_visual.texture = load(wide_tex_path)
	else:
		plug_visual.texture = load("res://assets/RJ45 Assets/rj45.png")
	
	# Spawn a fresh randomized set of wires
	var colors = TARGET_SEQUENCE.duplicate()
	colors.shuffle()
	for i in range(colors.size()):
		var color_id = colors[i]
		var wire = wire_scene.instantiate()
		wire.color_id = color_id
		wire_base_container.add_child(wire)
		wire.position = Vector2(0, 0)
		wire.relax_offset = Vector2((i - 3.5) * 24, -250)
		wire.set_texture_and_color(
			load("res://assets/RJ45 Assets/" + color_id + ".png"),
			color_id
		)
		wire.wire_dropped.connect(_on_wire_dropped)
		all_wires.append(wire)
	
	# Put jacket back to bottom depth
	var jacket = wire_base_container.get_node_or_null("CableJacket")
	if jacket:
		wire_base_container.move_child(jacket, 0)
	
	# Restore UI elements visibility/state
	inventory_margin.modulate.a = 1.0
	crimp_button.modulate.a = 0.0
	crimp_button.hide()
	crimp_button.disabled = false
	crimped = false
	all_placed = false


func _on_test_completed(success: bool):
	if success:
		print("Minigame Complete! SUCCESS!")
		crimping_completed.emit(true)
	else:
		print("Minigame Failed! Resetting…")
		crimping_completed.emit(false)


func _make_static_visual(node: Node):
	if node.has_method("set_process"): node.set_process(false)
	if node.has_method("set_physics_process"): node.set_physics_process(false)
	if node.has_method("set_process_internal"): node.set_process_internal(false)
	if node.has_method("set_process_input"): node.set_process_input(false)
	if node.has_method("set_process_unhandled_input"): node.set_process_unhandled_input(false)
	if node.has_method("set_process_unhandled_key_input"): node.set_process_unhandled_key_input(false)
	
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	
	node.set_script(null)
	
	for child in node.get_children():
		_make_static_visual(child)
