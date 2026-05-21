extends Control
# The interactive LAN Tester device. Spawned after crimping.
# Player drags the finished LAN cable into the port to trigger the test.

signal test_completed(success: bool)

const TARGET_SEQUENCE = ["White_Orange", "Orange", "White_Green", "Blue", "White_Blue", "Green", "White_Brown", "Brown"]

const C_IDLE    = Color(0.15, 0.15, 0.15)
const C_TESTING = Color(1.0,  0.85, 0.0 )
const C_PASS    = Color(0.0,  0.9,  0.15)
const C_FAIL    = Color(0.9,  0.05, 0.05)

@onready var led_container : VBoxContainer = $Panel/VBox/LEDContainer
@onready var port_zone     : ColorRect     = $Panel/VBox/PortZone
@onready var port_label    : Label         = $Panel/VBox/PortZone/PortLabel

var _leds: Array = []
var _test_started := false

func _ready():
	add_to_group("lan_tester")

	# Build header row for the columns (End A & End B)
	var header = HBoxContainer.new()
	header.alignment = BoxContainer.ALIGNMENT_CENTER
	header.add_theme_constant_override("separation", 8)

	var empty_lbl = Control.new()
	empty_lbl.custom_minimum_size = Vector2(20, 0)
	header.add_child(empty_lbl)

	var lbl_a = Label.new()
	lbl_a.text = "A"
	lbl_a.add_theme_font_size_override("font_size", 11)
	lbl_a.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	lbl_a.custom_minimum_size = Vector2(35, 0)
	lbl_a.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(lbl_a)

	var lbl_b = Label.new()
	lbl_b.text = "B"
	lbl_b.add_theme_font_size_override("font_size", 11)
	lbl_b.add_theme_color_override("font_color", Color(0.7, 0.7, 0.7))
	lbl_b.custom_minimum_size = Vector2(35, 0)
	lbl_b.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(lbl_b)

	led_container.add_child(header)

	# Build 8 numbered LED rows, each containing a Master (End A) and Remote (End B) LED
	for i in range(8):
		var row = HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 8)

		var num = Label.new()
		num.text = str(i + 1)
		num.add_theme_font_size_override("font_size", 14)
		num.add_theme_color_override("font_color", Color(0.6, 0.6, 0.6, 1))
		num.custom_minimum_size = Vector2(20, 0)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_child(num)

		var led_a = ColorRect.new()
		led_a.custom_minimum_size = Vector2(35, 18)
		led_a.color = C_IDLE
		row.add_child(led_a)

		var led_b = ColorRect.new()
		led_b.custom_minimum_size = Vector2(35, 18)
		led_b.color = C_IDLE
		row.add_child(led_b)

		_leds.append({"a": led_a, "b": led_b})
		led_container.add_child(row)


	# Animate tester sliding in from right
	modulate.a = 0.0
	var fade = create_tween()
	fade.tween_property(self, "modulate:a", 1.0, 0.4)


# ── Port hit testing ────────────────────────────────────────────────────────

func port_hovered(point: Vector2) -> bool:
	var r = Rect2(port_zone.global_position, port_zone.size)
	return r.grow(20).has_point(point)

func get_port_snap_position(cable_size: Vector2) -> Vector2:
	# Snap the cable so its bottom-center aligns with port top-center
	var port_center_x = port_zone.global_position.x + port_zone.size.x / 2.0
	var port_top_y    = port_zone.global_position.y - cable_size.y + 30
	return Vector2(port_center_x - cable_size.x / 2.0, port_top_y)


# ── Test sequence ───────────────────────────────────────────────────────────

func start_test(slots_data_a: Array, slots_data_b: Array) -> void:
	if _test_started:
		return
	_test_started = true

	# Update port label to show connected state
	port_label.text = "● CONNECTED"
	port_label.add_theme_color_override("font_color", C_PASS)

	await get_tree().create_timer(0.5).timeout
	await _run_sequence(slots_data_a, slots_data_b)


func _run_sequence(slots_data_a: Array, slots_data_b: Array) -> void:
	var all_correct := true

	for i in range(8):
		var leds_dict = _leds[i]
		var led_a: ColorRect = leds_dict.a
		var led_b: ColorRect = leds_dict.b

		led_a.color = C_TESTING
		led_b.color = C_TESTING
		await get_tree().create_timer(0.35).timeout

		# Validate End A
		var correct_a = i < slots_data_a.size() and slots_data_a[i] == TARGET_SEQUENCE[i]
		if correct_a:
			led_a.color = C_PASS
		else:
			led_a.color = C_FAIL
			all_correct = false

		# Validate End B
		var correct_b = i < slots_data_b.size() and slots_data_b[i] == TARGET_SEQUENCE[i]
		if correct_b:
			led_b.color = C_PASS
		else:
			led_b.color = C_FAIL
			all_correct = false

		await get_tree().create_timer(0.15).timeout

	await get_tree().create_timer(1.2).timeout

	if all_correct:
		for _i in range(4):
			for row in _leds:
				row.a.color = C_IDLE
				row.b.color = C_IDLE
			await get_tree().create_timer(0.18).timeout
			for row in _leds:
				row.a.color = C_PASS
				row.b.color = C_PASS
			await get_tree().create_timer(0.18).timeout
		test_completed.emit(true)
	else:
		for _i in range(4):
			for row in _leds:
				row.a.color = C_IDLE
				row.b.color = C_IDLE
			await get_tree().create_timer(0.18).timeout
			for row in _leds:
				row.a.color = C_FAIL
				row.b.color = C_FAIL
			await get_tree().create_timer(0.18).timeout
		test_completed.emit(false)
