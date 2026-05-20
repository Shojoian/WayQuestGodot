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

func _ready():
	crimp_button.pressed.connect(_on_crimp_button_pressed)

	# Hide old single-tester-visuals row if it exists in the tscn
	if has_node("Background/VBoxContainer/MarginContainer"):
		$Background/VBoxContainer/MarginContainer.hide()

	# Spawn wires in a randomised order
	var colors = TARGET_SEQUENCE.duplicate()
	colors.shuffle()

	for i in range(colors.size()):
		var color_id = colors[i]
		var wire = wire_scene.instantiate()
		wire.color_id = color_id
		wire_base_container.add_child(wire)
		wire.position = Vector2((i - 3.5) * 30, 0)
		wire.set_texture_and_color(
			load("res://assets/RJ45 Assets/" + color_id + ".png"),
			color_id
		)
		wire.wire_dropped.connect(_on_wire_dropped)
		all_wires.append(wire)


func _on_wire_dropped(wire, drop_pos):
	var min_dist := 80.0
	var closest_slot = null

	for slot in slot_container.get_children():
		if not slot.has_wire():
			var slot_center = slot.global_position + slot.size / 2.0
			var dist = drop_pos.distance_to(slot_center)
			if dist < min_dist:
				min_dist = dist
				closest_slot = slot

	if closest_slot != null:
		closest_slot.assign_wire(wire)


func _on_crimp_button_pressed():
	if crimped:
		return

	# All 8 slots must be filled
	for slot in slot_container.get_children():
		if not slot.has_wire():
			print("Fill all 8 slots before crimping!")
			return

	crimped = true
	crimp_button.disabled = true

	# Lock wire tips during animation
	for wire in all_wires:
		wire.tip_handle.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# ── Stage 1: Slide wire jacket up into the RJ45 plug ──────────────────
	var plug_bottom_y = plug_visual.global_position.y + plug_visual.size.y - 30
	var anim = create_tween().set_parallel(true)
	anim.tween_property(wire_base_container, "global_position:y",
		plug_bottom_y, 0.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	anim.tween_property(inventory_margin, "modulate:a", 0.0, 0.45)
	anim.tween_property(crimp_button,     "modulate:a", 0.0, 0.45)

	await anim.finished

	# ── Stage 2: Reparent wire base under the plug → single object ──────────
	var saved_gpos = wire_base_container.global_position
	wire_base_container.get_parent().remove_child(wire_base_container)
	plug_visual.add_child(wire_base_container)
	wire_base_container.global_position = saved_gpos

	# Record the wire order placed in the slots
	var slot_order: Array = []
	for slot in slot_container.get_children():
		slot_order.append(slot.current_wire.color_id if slot.has_wire() else "")

	# Enable dragging on the combined LAN cable (PlugVisual)
	plug_visual.slots_data = slot_order
	plug_visual.enable_drag()

	# ── Stage 3: Spawn LAN Tester on the right ──────────────────────────────
	var tester = tester_scene.instantiate()
	$Background.add_child(tester)

	# Wait one frame so Godot resolves the tester's size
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
