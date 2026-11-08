extends Control

@export var target_node_path: NodePath = NodePath("../MarginContainer/VBoxContainer/Hero/LogoWrap/TitleLogo")
@export var ring_color: Color = Color(0.063, 0.725, 0.506, 0.15) # Emerald
@export var accent_color: Color = Color(0.204, 0.827, 0.6, 0.65)

var _time: float = 0.0

func _process(delta: float) -> void:
	_time += delta
	queue_redraw()

func _draw() -> void:
	var w = size.x
	var h = size.y
	var center = Vector2(w / 2.0, h * 0.35)
	
	var target = get_node_or_null(target_node_path)
	if is_instance_valid(target) and target is Control:
		center = target.global_position - global_position + (target.size / 2.0)
	
	# Concentric ambient harmonic pulse rings emanating directly from the logo center
	var ping_period = 3.6
	var ping_progress = fmod(_time, ping_period) / ping_period
	var ping_r = lerp(45.0, 180.0, ping_progress)
	var ping_alpha = (1.0 - ping_progress) * 0.22
	draw_arc(center, ping_r, 0, TAU, 64, Color(accent_color.r, accent_color.g, accent_color.b, ping_alpha), 1.4, true)

	# Secondary harmonic ping
	var ping2_progress = fmod(_time + 1.8, ping_period) / ping_period
	var ping2_r = lerp(45.0, 180.0, ping2_progress)
	var ping2_alpha = (1.0 - ping2_progress) * 0.15
	draw_arc(center, ping2_r, 0, TAU, 64, Color(accent_color.r, accent_color.g, accent_color.b, ping2_alpha), 1.0, true)
	
	# Subtle dashed ring around the logo card
	var dashed_r = 60.0
	var segments = 16
	var rot = _time * 0.25
	for i in range(segments):
		if i % 2 == 0:
			var start_ang = rot + i * (TAU / segments)
			var end_ang = start_ang + (0.5 * TAU / segments)
			draw_arc(center, dashed_r, start_ang, end_ang, 8, Color(accent_color.r, accent_color.g, accent_color.b, 0.25), 1.2, true)
