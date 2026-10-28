extends SceneTree
## Prints a walk plan for the Android emulator: the route from the campus default
## start to a named office, as `lat lng` fixes every STEP_M metres (the last
## point repeated, so the arrival check gets its three fixes while standing).
##
##   godot --headless --path <project> --script res://waynavi/tests/walk_route.gd \
##       -- "Values Education Building" [step_m]
##
## The first line of the output is a `#` comment describing the route, so a
## script can skip it and feed the rest to `adb emu geo fix <lng> <lat>`.

const CAMPUS := preload("res://waynavi/scripts/campus_data.gd")
const FIXTURE := "res://waynavi/tests/fixtures/building_names.json"
const CACHE := "user://building_names.json"


func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var want := "Values Education Building"
	var step_m := 8.0
	if args.size() > 0:
		want = str(args[0])
	if args.size() > 1:
		step_m = float(args[1])

	var backup := ""
	var had := FileAccess.file_exists(CACHE)
	if had:
		backup = FileAccess.get_file_as_string(CACHE)
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f != null:
		f.store_string(FileAccess.get_file_as_string(FIXTURE))
		f.close()

	var data: CampusData = CAMPUS.new()
	if not data.load_all("res://waynavi/data"):
		print("# load failed: " + data.error)
		_restore(backup, had)
		quit(1)
		return

	var office: Dictionary = {}
	for o in data.offices:
		if str(o["name"]).to_lower().contains(want.to_lower()):
			office = o
			break
	if office.is_empty():
		print("# no office matching " + want)
		_restore(backup, had)
		quit(1)
		return

	var start := data.default_start_node()
	var from: Vector2 = data.nodes[start]["pos"]
	var target := str(office["node"])
	var ents: Array = office.get("entrances", [])
	if not ents.is_empty():
		target = data.nearest_entrance(start, ents)
	var route := data.route_from(from, target)
	if route.is_empty():
		print("# no route from %s to %s" % [start, target])
		_restore(backup, had)
		quit(1)
		return

	# polyline the walker should follow: projection, then the graph vertices
	var line := PackedVector2Array([route["start"]])
	line.append_array(data.path_points(route["ids"]))
	var goal: Vector2 = data.nodes[target]["pos"]
	var total := float(route["total_m"])

	print("# start=%s goal=%s id=%s m=%.1f points=%d" % [
		start, target, str(office["name"]), total, line.size()])
	print("# door_px=%.1f,%.1f start_px=%.1f,%.1f" % [goal.x, goal.y, line[0].x, line[0].y])

	var acc := 0.0
	var next_at := 0.0
	for i in range(1, line.size()):
		var a := line[i - 1]
		var b := line[i]
		var seg := a.distance_to(b) * data.metres_per_pixel()
		while next_at <= acc + seg:
			var t := (next_at - acc) / maxf(seg, 0.0001)
			_emit(data, a.lerp(b, t))
			next_at += step_m
		acc += seg
	_emit(data, goal)
	for k in 3:
		_emit(data, goal)
	_restore(backup, had)
	quit(0)


func _emit(data: CampusData, px: Vector2) -> void:
	var ll := data.px_to_latlon(px)
	print("%.7f %.7f" % [ll.x, ll.y])


func _restore(backup: String, had: bool) -> void:
	if had:
		var g := FileAccess.open(CACHE, FileAccess.WRITE)
		if g != null:
			g.store_string(backup)
			g.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE))
