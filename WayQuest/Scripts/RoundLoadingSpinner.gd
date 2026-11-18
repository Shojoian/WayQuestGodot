# Scripts/RoundLoadingSpinner.gd
class_name RoundLoadingSpinner
extends Control

@export var ring_color: Color = Color(1.0, 1.0, 1.0, 0.95)
@export var radius: float = 18.0
@export var dot_radius: float = 3.2
@export var speed: float = 3.8

var _time: float = 0.0

func _ready() -> void:
	custom_minimum_size = Vector2(radius * 2.5, radius * 2.5)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	queue_redraw()

func _draw() -> void:
	var center = size * 0.5
	var num_dots = 6

	# Subtle faint circular guide track for clear round shape
	draw_arc(center, radius, 0.0, TAU, 36, Color(ring_color.r, ring_color.g, ring_color.b, 0.12), 1.5, true)

	# Orbiting circular dots with smooth wave acceleration (classic OS boot spinner)
	for i in range(num_dots):
		var t = _time * speed - (float(i) * 0.18)
		var angle = t + sin(t) * 0.45
		var pos = center + Vector2(cos(angle), sin(angle)) * radius
		var alpha = clampf(1.0 - (float(i) / float(num_dots)) * 0.75, 0.2, 1.0)
		draw_circle(pos, dot_radius, Color(ring_color.r, ring_color.g, ring_color.b, ring_color.a * alpha), true, -1.0, true)
