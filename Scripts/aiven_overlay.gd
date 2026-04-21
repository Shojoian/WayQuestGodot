class_name AivenOverlay
extends Control

## AivenOverlay
## Visualizes database health and connection status for the Aiven-hosted backend.

@onready var pulse_node: ColorRect = $Pulse
@onready var status_label: Label = $StatusLabel
@onready var detail_text: Label = $DetailText

var pulse_time := 0.0
var health := 1.0 # 0.0 to 1.0

func _process(delta: float) -> void:
	pulse_time += delta
	# Breathing effect for the pulse node
	var alpha = (sin(pulse_time * 2.0) + 1.0) * 0.5 * health
	pulse_node.modulate.a = 0.2 + alpha * 0.8
	
	if health < 0.3:
		pulse_node.color = Color.RED
		status_label.text = "DB: CRITICAL"
	elif health < 0.7:
		pulse_node.color = Color.YELLOW
		status_label.text = "DB: DEGRADED"
	else:
		pulse_node.color = Color(0.0, 1.0, 0.4) # Aiven Green-ish
		status_label.text = "DB: HEALTHY"

func set_health(val: float):
	health = clamp(val, 0.0, 1.0)

func set_details(text: String):
	detail_text.text = text
