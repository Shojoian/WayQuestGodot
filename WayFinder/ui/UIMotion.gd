class_name UIMotion
extends RefCounted
## Shared press and entrance motion for the menu screens.

static func add_press_feedback(buttons: Array) -> void:
	for btn: Button in buttons:
		btn.button_down.connect(func():
			Global.vibrate(15)
			btn.pivot_offset = btn.size / 2.0
			btn.create_tween().tween_property(btn, "scale", Vector2(0.97, 0.97), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT))
		btn.button_up.connect(func():
			btn.create_tween().tween_property(btn, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT))

static func fade_in(nodes: Array, step: float = 0.08) -> void:
	for i in nodes.size():
		var node: CanvasItem = nodes[i]
		node.modulate.a = 0.0
		node.create_tween().tween_property(node, "modulate:a", 1.0, 0.35).set_delay(0.06 + i * step).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
