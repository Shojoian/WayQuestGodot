class_name RouteNavigator
extends PanelContainer

## RouteNavigator
## Turn-by-turn guidance over the preloaded node graph:
## shortest path, step list panel, voice prompts.

signal route_changed
signal voice_toggled(enabled: bool)
signal stop_requested
signal arrived(node_id: int)

const COLOR_ROUTE := Color(0.2, 0.9, 0.4)

var wayfinder: Node            # Must expose nodes_data and connection_cache
var route: Array[int] = []     # Remaining path; route[0] is the current node
var destination_id := -1
var prev_node_id := -1         # Node previously visited, used for corridor turn calculations
var voice_enabled := true

var _style: StyleBoxFlat
var _title: Label
var _step: Label
var _voice_btn: Button


# --- PATHFINDING (pure, testable) ---

## Dijkstra over `conns` ({node_id: [{to_node_id, ...}]}), edge cost = map distance.
## Returns [from_id, ..., to_id] or [] if unreachable.
static func find_path(conns: Dictionary, nodes: Dictionary, from_id: int, to_id: int) -> Array[int]:
	var dist := {from_id: 0.0}
	var prev := {}
	var open: Array[int] = [from_id]
	var done := {}
	while not open.is_empty():
		var best := 0
		for i in open.size():
			if dist[open[i]] < dist[open[best]]:
				best = i
		var u: int = open.pop_at(best)
		if u == to_id:
			break
		if done.has(u):
			continue
		done[u] = true
		for c in conns.get(u, []):
			var v := int(c["to_node_id"])
			var nd: float = dist[u] + edge_cost(nodes, u, v)
			if nd < dist.get(v, INF):
				dist[v] = nd
				prev[v] = u
				open.append(v)
	if not dist.has(to_id):
		return []
	var path: Array[int] = [to_id]
	while path[0] != from_id:
		path.push_front(prev[path[0]])
	return path

static func edge_cost(nodes: Dictionary, a: int, b: int) -> float:
	var pa := _map_pos(nodes, a)
	var pb := _map_pos(nodes, b)
	if pa == Vector2.ZERO or pb == Vector2.ZERO:
		return 1.0 # Unplaced node: treat as one step
	return maxf(pa.distance_to(pb), 1.0)

static func path_cost(nodes: Dictionary, path: Array[int]) -> float:
	var total := 0.0
	for i in range(1, path.size()):
		total += edge_cost(nodes, path[i - 1], path[i])
	return total

static func _map_pos(nodes: Dictionary, nid: int) -> Vector2:
	var d: Dictionary = nodes.get(nid, {})
	return Vector2(float(d.get("map_x", 0)), float(d.get("map_y", 0)))


# --- PUBLIC API ---

func is_active() -> bool:
	return destination_id != -1

func next_hop() -> int:
	return route[1] if route.size() > 1 else -1

func route_color() -> Color:
	return COLOR_ROUTE

func start_route(dest_id: int, from_id: int, announce: bool = true) -> void:
	destination_id = dest_id
	prev_node_id = -1
	_begin(from_id, "", announce)

func stop() -> void:
	route.clear()
	destination_id = -1
	prev_node_id = -1
	visible = false
	route_changed.emit()


func set_voice_enabled(on: bool) -> void:
	voice_enabled = on
	if is_instance_valid(_voice_btn):
		_voice_btn.text = "🔊" if voice_enabled else "🔇"

## Call whenever the user lands on a node (wayfinder._finalize_navigation).
func on_arrived(node_id: int) -> void:
	if not is_active():
		return
	if node_id == destination_id:
		_say("You have arrived at %s." % _name(node_id))
		stop()
		arrived.emit(node_id)
		return
	var idx := route.find(node_id)
	if idx == -1:
		_begin(node_id, "Finding a new way. ") # User went off-route
		return
	if route.size() > 0:
		prev_node_id = route[0]
	route = route.slice(idx)
	_refresh()
	_announce_step("")


# --- INTERNALS & DIRECTION LOGIC ---

func get_direction_instruction() -> Dictionary:
	if route.size() <= 1:
		return {"text": "Arrived", "symbol": "🎯"}
	
	var curr_id: int = route[0]
	var next_id: int = route[1]
	
	# 1. Map corridor turn angle when coming from a previous node
	if prev_node_id != -1 and wayfinder and wayfinder.nodes_data:
		var p_prev: Vector2 = _map_pos(wayfinder.nodes_data, prev_node_id)
		var p_curr: Vector2 = _map_pos(wayfinder.nodes_data, curr_id)
		var p_next: Vector2 = _map_pos(wayfinder.nodes_data, next_id)
		if p_prev != Vector2.ZERO and p_curr != Vector2.ZERO and p_next != Vector2.ZERO:
			var v_in: Vector2 = p_curr - p_prev
			var v_out: Vector2 = p_next - p_curr
			if v_in.length_squared() > 0 and v_out.length_squared() > 0:
				var diff := wrapf(rad_to_deg(v_out.angle() - v_in.angle()), -180.0, 180.0)
				if diff > 30.0 and diff < 150.0:
					return {"text": "Turn right", "symbol": "↱"}
				elif diff < -30.0 and diff > -150.0:
					return {"text": "Turn left", "symbol": "↰"}
				elif absf(diff) <= 30.0:
					return {"text": "Go straight", "symbol": "↑"}
				else:
					return {"text": "Turn around", "symbol": "↶"}
	
	# 2. Camera-relative angle (for initial step or orientation check)
	if wayfinder and wayfinder.camera and wayfinder.connection_cache:
		var conns: Array = wayfinder.connection_cache.get(curr_id, [])
		for c in conns:
			if int(c.get("to_node_id", -1)) == next_id:
				var angle_deg: float = float(c.get("direction_angle", 0))
				var rad: float = deg_to_rad(90.0 - angle_deg)
				var x_pos: float = -cos(rad) * 4.5
				var z_pos: float = sin(rad) * 4.5
				var rel_vec: Vector2 = Vector2(x_pos, z_pos).rotated(deg_to_rad(-wayfinder.camera.rotation_degrees.y))
				var rel_angle: float = rad_to_deg(atan2(rel_vec.x, -rel_vec.y))
				if rel_angle > 25.0 and rel_angle < 155.0:
					return {"text": "Turn right", "symbol": "↱"}
				elif rel_angle < -25.0 and rel_angle > -155.0:
					return {"text": "Turn left", "symbol": "↰"}
				elif absf(rel_angle) <= 25.0:
					return {"text": "Go straight", "symbol": "↑"}
				else:
					return {"text": "Turn around", "symbol": "↶"}
	
	return {"text": "Go straight", "symbol": "↑"}

func _begin(from_id: int, prefix: String, announce: bool = true) -> void:
	route = find_path(wayfinder.connection_cache, wayfinder.nodes_data, from_id, destination_id)
	if route.is_empty():
		if announce:
			_say("Sorry, no path found from %s." % _name(from_id))
		stop()
		return
	destination_id = route.back()
	if route.size() == 1:
		on_arrived(from_id)
		return
	_refresh()
	if announce:
		_announce_step(prefix)

func _step_text() -> String:
	var dir_info := get_direction_instruction()
	return "%s  %s" % [dir_info["symbol"], dir_info["text"]]

func _announce_step(prefix: String) -> void:
	var dir_info := get_direction_instruction()
	_say(prefix + dir_info["text"])

func _say(text: String) -> void:
	if not voice_enabled:
		return
	var tts = get_node_or_null("/root/TTSManager")
	if tts:
		tts.speak(text)

func _name(nid: int) -> String:
	return str(wayfinder.nodes_data.get(nid, {}).get("display_name", "Unknown"))

func _refresh() -> void:
	visible = true
	_style.border_color = route_color()
	_style.bg_color = Color(0.059, 0.09, 0.165, 0.95)
	_title.text = "🧭 To: " + _name(destination_id)
	_step.text = _step_text()
	route_changed.emit()


# --- UI ---

func _ready() -> void:
	visible = false
	anchor_left = 0.5
	anchor_right = 0.5
	offset_left = -290
	offset_right = 290
	# docked above the bottom bar so it never covers the minimap
	anchor_top = 1.0
	anchor_bottom = 1.0
	offset_top = -136
	offset_bottom = -136
	grow_vertical = Control.GROW_DIRECTION_BEGIN
	grow_horizontal = Control.GROW_DIRECTION_BOTH

	_style = StyleBoxFlat.new()
	_style.set_border_width_all(2)
	_style.set_corner_radius_all(26)
	_style.set_content_margin_all(18)
	add_theme_stylebox_override("panel", _style)

	var vbox := VBoxContainer.new()
	add_child(vbox)

	var header := HBoxContainer.new()
	vbox.add_child(header)
	_title = Label.new()
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.add_theme_font_size_override("font_size", 20)
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header.add_child(_title)

	var repeat_btn := _make_btn("Repeat", "Repeat direction")
	repeat_btn.pressed.connect(func(): _announce_step(""))
	header.add_child(repeat_btn)

	_voice_btn = _make_btn("🔊", "Turn voice on or off")
	_voice_btn.pressed.connect(func():
		set_voice_enabled(not voice_enabled)
		voice_toggled.emit(voice_enabled))
	header.add_child(_voice_btn)

	var stop_btn := _make_btn("Stop", "Stop directions")
	stop_btn.pressed.connect(func():
		var tts = get_node_or_null("/root/TTSManager")
		if tts: tts.stop()
		stop()
		stop_requested.emit())
	header.add_child(stop_btn)

	_step = Label.new()
	_step.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_step.add_theme_font_size_override("font_size", 24)
	_step.add_theme_color_override("font_color", Color("f1f5f9"))
	vbox.add_child(_step)

func _make_btn(text: String, tip: String) -> Button:
	var b := Button.new()
	b.text = text
	b.tooltip_text = tip
	b.custom_minimum_size = Vector2(56, 56)
	b.add_theme_font_size_override("font_size", 16)
	b.pressed.connect(func():
		var g = get_node_or_null("/root/Global")
		if g and g.has_method("play_click"):
			g.play_click()
	)
	return b
