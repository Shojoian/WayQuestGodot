# Scripts/npc/states/NPCIdleState.gd
# Stands still for a random time, then starts patrolling (if patrol points exist).
extends NPCState
class_name NPCIdleState

var _time_left: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	npc.stop()
	_time_left = randf_range(npc.idle_time_range.x, npc.idle_time_range.y)


func physics_update(delta: float) -> void:
	npc.move_along(Vector3.ZERO, delta)
	_time_left -= delta
	if _time_left <= 0.0:
		if npc.has_patrol_points():
			transition_to(&"patrol")
		else:
			_time_left = randf_range(npc.idle_time_range.x, npc.idle_time_range.y)
