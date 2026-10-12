extends SceneTree

## Self-check for RouteNavigator pathfinding.
## Run: godot --headless --path . -s test_route_navigator.gd

func _init() -> void:
	# 1 -- 2 -- 3 (exit), plus a long detour 1 -- 4 -- 3
	var nodes := {
		1: {"map_x": 0.0001, "map_y": 0}, # non-zero so distance is used
		2: {"map_x": 100, "map_y": 0},
		3: {"map_x": 200, "map_y": 0},
		4: {"map_x": 100, "map_y": 500},
		5: {"map_x": 900, "map_y": 900},  # isolated
	}
	var conns := {
		1: [{"to_node_id": "2"}, {"to_node_id": 4}],
		2: [{"to_node_id": 3}, {"to_node_id": 1}],
		4: [{"to_node_id": 3}],
	}
	var p := RouteNavigator.find_path(conns, nodes, 1, 3)
	assert(p == [1, 2, 3], "shortest path picks short leg, got %s" % [p])
	assert(RouteNavigator.find_path(conns, nodes, 1, 1) == [1], "self path")
	assert(RouteNavigator.find_path(conns, nodes, 1, 5).is_empty(), "unreachable -> []")
	assert(RouteNavigator.find_path(conns, nodes, 3, 1).is_empty(), "directed edges respected")
	print("route_navigator self-check: OK")
	quit()
