# Scripts/npc/states/NPCPatrolState.gd
# Walks to the next patrol point along the NavigationAgent3D path, then goes idle.
extends NPCState
class_name NPCPatrolState

var _point_index: int = -1
## Safety net: give up on a point that can't be reached.
const MAX_SECONDS_PER_POINT := 25.0
var _elapsed: float = 0.0


func enter(_msg: Dictionary = {}) -> void:
	_elapsed = 0.0
	var target := npc.next_patrol_point()
	if target == null:
		transition_to(&"idle")
		return
	npc.nav.target_position = target.global_position


func physics_update(delta: float) -> void:
	# The navigation map needs a physics frame (and a baked mesh) before it can answer queries.
	var map := npc.nav.get_navigation_map()
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		npc.move_along(Vector3.ZERO, delta)
		return

	_elapsed += delta
	if npc.nav.is_navigation_finished() or _elapsed > MAX_SECONDS_PER_POINT:
		transition_to(&"idle")
		return

	var next_pos := npc.nav.get_next_path_position()
	var dir := next_pos - npc.global_position
	dir.y = 0.0
	npc.move_along(dir.normalized() if dir.length() > 0.01 else Vector3.ZERO, delta)
