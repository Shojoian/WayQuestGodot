extends Control

var current_wire: Node = null
var is_hovered: bool = false:
	set(val):
		if is_hovered != val:
			is_hovered = val
			_update_placeholder_style()

@onready var placeholder: Panel = $Placeholder
@onready var number_label: Label = $NumberLabel

func _ready():
	_update_placeholder_style()

	# Style the number label to look like a glowing cyan digital guide
	if number_label:
		number_label.add_theme_color_override("font_color", Color(0.0, 0.9, 1.0)) # Cyan glow color
		number_label.add_theme_font_size_override("font_size", 18)
		number_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
		number_label.add_theme_constant_override("shadow_outline_size", 5)
		number_label.show()

func has_wire() -> bool:
	return current_wire != null

func _update_placeholder_style():
	if not placeholder:
		return
	var style = StyleBoxFlat.new()
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_right = 6
	style.corner_radius_bottom_left = 6
	style.border_width_left = 1
	style.border_width_top = 1
	style.border_width_right = 1
	style.border_width_bottom = 1
	
	if has_wire():
		# Soft glass background with glowing green border for slotted wire
		style.bg_color = Color(1.0, 1.0, 1.0, 0.05)
		style.border_color = Color(0.0, 1.0, 0.4, 0.6)
	elif is_hovered:
		# Glowing gold glassmorphism stylebox
		style.bg_color = Color(1.0, 0.85, 0.0, 0.15)
		style.border_color = Color(1.0, 0.9, 0.0, 0.9)
		style.shadow_color = Color(1.0, 0.85, 0.0, 0.45)
		style.shadow_size = 5
	else:
		# Glowing cyan border when empty
		style.bg_color = Color(1.0, 1.0, 1.0, 0.05)
		style.border_color = Color(0.0, 0.8, 1.0, 0.45)
		
	placeholder.add_theme_stylebox_override("panel", style)
	placeholder.show()

func assign_wire(wire: Node):
	is_hovered = false
	current_wire = wire
	wire.current_slot = self
	_update_placeholder_style()

func remove_wire():
	if current_wire != null:
		current_wire.current_slot = null
	current_wire = null
	_update_placeholder_style()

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
		_update_placeholder_style()
	if number_label:
		number_label.modulate.a = 1.0
		number_label.show()

func set_slot_number(n: int):
	if number_label:
		number_label.text = str(n)
