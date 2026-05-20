extends Control

var current_wire: Node = null

@onready var placeholder: Panel = $Placeholder
@onready var number_label: Label = $NumberLabel

func _ready():
	# Style the placeholder panel dynamically to look super premium (glassmorphism/glow border)
	if placeholder:
		var style = StyleBoxFlat.new()
		style.bg_color = Color(1.0, 1.0, 1.0, 0.05) # very subtle glass background
		style.border_width_left = 1
		style.border_width_top = 1
		style.border_width_right = 1
		style.border_width_bottom = 1
		style.border_color = Color(0.0, 0.8, 1.0, 0.45) # glowing cyan border
		style.corner_radius_top_left = 6
		style.corner_radius_top_right = 6
		style.corner_radius_bottom_right = 6
		style.corner_radius_bottom_left = 6
		placeholder.add_theme_stylebox_override("panel", style)
		placeholder.show()

	# Style the number label to look like a glowing cyan digital guide
	if number_label:
		number_label.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0)) # Cyan glow color
		number_label.add_theme_font_size_override("font_size", 18)
		number_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
		number_label.add_theme_constant_override("shadow_outline_size", 5)
		number_label.show()

func has_wire() -> bool:
	return current_wire != null

func assign_wire(wire: Node):
	current_wire = wire
	wire.current_slot = self
	if placeholder:
		placeholder.hide()

func remove_wire():
	if current_wire != null:
		current_wire.current_slot = null
	current_wire = null
	if placeholder:
		placeholder.show()

func hide_placeholder():
	# Smoothly fade out the placeholder and number label when compressing
	var fade = create_tween().set_parallel(true)
	if placeholder:
		fade.tween_property(placeholder, "modulate:a", 0.0, 0.3)
	if number_label:
		fade.tween_property(number_label, "modulate:a", 0.0, 0.3)

func show_placeholder():
	if placeholder:
		placeholder.modulate.a = 1.0
		if current_wire == null:
			placeholder.show()
	if number_label:
		number_label.modulate.a = 1.0
		number_label.show()

func set_slot_number(n: int):
	if number_label:
		number_label.text = str(n)
