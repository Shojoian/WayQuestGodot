extends Control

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

# ──────────────────────────────────────────────────────────────────────────────
func _ready():
	crimp_button.pressed.connect(_on_crimp_button_pressed)
	# Hide crimp button and zero its alpha so it fades in smoothly later
	crimp_button.modulate.a = 0.0
	crimp_button.hide()

	# Hide old single-tester-visuals row if it exists in the tscn
	if has_node("Background/VBoxContainer/MarginContainer"):
		$Background/VBoxContainer/MarginContainer.hide()

	# ── Phase 1: RJ45 connector is hidden; show only the slot placeholders ──
	plug_visual.modulate.a = 0.0   # invisible but occupies layout space
	# Defer pivot_offset and slot positioning until layout has resolved the node's size
	await get_tree().process_frame
	plug_visual.pivot_offset = plug_visual.size / 2.0

	# Number each slot placeholder (1–8) and style them in a wide-spaced layout (45px spacing)
	# so it's incredibly easy to drag/drop the thick wires into them on the first screen.
	var idx = 1
	var center_x = plug_visual.size.x / 2.0
	var wide_spacing = 45.0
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
		wire.relax_offset = Vector2((i - 3.5) * 35, -250)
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
	_phase2_zoom_out()


# ──────────────────────────────────────────────────────────────────────────────
# Phase 2 – Zoom out; then sequentially compress wires tightly together
# ──────────────────────────────────────────────────────────────────────────────
func _phase2_zoom_out():
	var cam = get_node_or_null("ZoomCamera")
	if cam:
		var vp_size = get_viewport_rect().size
		var zoom_anim = create_tween().set_parallel(true)
		zoom_anim.tween_property(cam, "zoom",     Vector2(1.0, 1.0),               0.8)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		zoom_anim.tween_property(cam, "position", Vector2(vp_size.x / 2.0, vp_size.y / 2.0), 0.8)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		await zoom_anim.finished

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
	_phase3_rj45_entrance()


# ──────────────────────────────────────────────────────────────────────────────
# Phase 3 – RJ45 connector fades/scales in; crimp button appears
# ──────────────────────────────────────────────────────────────────────────────
func _phase3_rj45_entrance():
	# Hide all slot number labels (they're inside the connector now)
	for slot in slot_container.get_children():
		if slot.has_method("hide_placeholder"):
			slot.hide_placeholder()

	# Try to load the wide-open texture if the user supplied it
	var wide_tex_path = "res://assets/RJ45 Assets/rj45_wide.png"
	if ResourceLoader.exists(wide_tex_path):
		plug_visual.texture = load(wide_tex_path)

	# Start slightly scaled down — then pop into place
	plug_visual.scale = Vector2(0.6, 0.6)
	plug_visual.pivot_offset = plug_visual.size / 2.0

	var entrance = create_tween().set_parallel(true)
	entrance.tween_property(plug_visual, "modulate:a", 1.0, 0.4)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	entrance.tween_property(plug_visual, "scale", Vector2(1.15, 1.15), 0.5)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	await entrance.finished

	# Show the crimp button and fade it in
	crimp_button.modulate.a = 0.0
	crimp_button.show()
	var btn_fade = create_tween()
	btn_fade.tween_property(crimp_button, "modulate:a", 1.0, 0.4)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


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

	# Enable dragging on the combined LAN cable (PlugVisual)
	plug_visual.slots_data = slot_order
	plug_visual.enable_drag()

	# ── Stage 3: Spawn LAN Tester on the right ────────────────────────────
	var tester = tester_scene.instantiate()
	$Background.add_child(tester)

	await get_tree().process_frame

	var viewport_size = get_viewport_rect().size
	tester.position = Vector2(viewport_size.x - tester.size.x - 40,
		viewport_size.y / 2.0 - tester.size.y / 2.0)

	tester.test_completed.connect(_on_test_completed)


func _on_test_completed(success: bool):
	if success:
		print("Minigame Complete! SUCCESS!")
		# TODO: emit a signal to the parent scene to award XP / progress story
	else:
		print("Minigame Failed! Resetting…")
		await get_tree().create_timer(2.5).timeout
		get_tree().reload_current_scene()
