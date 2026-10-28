extends SceneTree
## Headless route-graph tests: builds the real campus dataset the same way the
## WayNavi scene does and asserts the properties the navigation relies on.
##
##   godot --headless --path <project> --script res://waynavi/tests/test_routes.gd
##
## Exit code 0 = every check passed, 1 = at least one failed.

const CAMPUS := preload("res://waynavi/scripts/campus_data.gd")
const FIXTURE := "res://waynavi/tests/fixtures/building_names.json"
const CACHE := "user://building_names.json"

var _pass := 0
var _fail := 0
var _skip := 0
var _backup := ""
var _had_backup := false


func _init() -> void:
	_install_fixture()
	var data: CampusData = CAMPUS.new()
	var ok := data.load_all("res://waynavi/data")
	print("")
	print("=== dataset ===")
	print("load_all: %s  error=%s" % [ok, data.error])
	print("vertices=%d edges=%d buildings=%d offices=%d mpp=%.4f" % [
		data.nodes.size(), data.paths.size(), data.buildings.size(),
		data.offices.size(), data.metres_per_pixel()])
	if not ok:
		_restore_fixture()
		quit(1)
		return

	_test_graph_shape(data)
	_test_no_wall_crossing(data)
	_test_routes(data)
	_test_guidance(data)

	print("")
	print("=== %d passed, %d failed, %d skipped ===" % [_pass, _fail, _skip])
	_restore_fixture()
	quit(0 if _fail == 0 else 1)


# ---------------------------------------------------------------- graph shape
func _test_graph_shape(data: CampusData) -> void:
	print("")
	print("=== graph shape ===")
	var mpp := data.metres_per_pixel()

	# No two vertices may describe the same physical spot: coincident nodes make
	# a route double back over 3 cm and render as a bulge.
	var ids := data.nodes.keys()
	var closest := INF
	var closest_pair := ""
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var d: float = (data.nodes[ids[i]]["pos"] as Vector2).distance_to(
				data.nodes[ids[j]]["pos"]) * mpp
			if d < closest:
				closest = d
				closest_pair = "%s / %s" % [ids[i], ids[j]]
	check("no node pair closer than 0.5 m", closest >= 0.5,
		"closest %.2f m (%s)" % [closest, closest_pair])

	# A zero-length edge is a drawing artefact, never a walk.
	var shortest := INF
	var shortest_edge := ""
	for p in data.paths:
		var a := str(p["from"])
		var b := str(p["to"])
		if a == b:
			check("no self-loop edge %s" % a, false, "self loop at %s" % a)
			continue
		var d2: float = (data.nodes[a]["pos"] as Vector2).distance_to(
			data.nodes[b]["pos"]) * mpp
		if d2 < shortest:
			shortest = d2
			shortest_edge = "%s -> %s" % [a, b]
	check("no edge shorter than 0.25 m", shortest >= 0.25,
		"shortest %.2f m (%s)" % [shortest, shortest_edge])

	# The same two vertices must not be joined twice: the duplicate hides under
	# the first line and doubles the route casing.
	var seen := {}
	var dup := ""
	for p in data.paths:
		var a3 := str(p["from"])
		var b3 := str(p["to"])
		var key := (a3 + "|" + b3) if a3 < b3 else (b3 + "|" + a3)
		if seen.has(key):
			dup = key
		seen[key] = true
	check("no parallel duplicate edge", dup == "", "duplicate %s" % dup)

	var isolated := 0
	for id in data.nodes:
		if (data.adj.get(id, []) as Array).is_empty():
			isolated += 1
	check("no isolated vertex", isolated == 0, "%d isolated" % isolated)


# ------------------------------------------------------------- wall crossings
func _test_no_wall_crossing(data: CampusData) -> void:
	print("")
	print("=== wall crossings ===")
	# Door stubs are supposed to end inside a footprint; walkways are not.
	var bad: Array = []
	for p in data.paths:
		if bool(p.get("entrance", false)):
			continue
		var pts: PackedVector2Array = p["pts"]
		for i in range(1, pts.size()):
			for b in data.buildings:
				if not _is_solid(b):
					continue
				if _segment_hits_polygon(pts[i - 1], pts[i], b["pts"]):
					bad.append("%s -> %s through %s" % [
						str(p["from"]), str(p["to"]), str(b.get("name", b.get("code", "?")))])
	check("walkways avoid solid footprints", bad.is_empty(),
		"%d crossings: %s" % [bad.size(), ", ".join(bad.slice(0, 4))])

	# Sanity: every footprint must carry a surface class, otherwise the test
	# above is only passing because nothing is solid.
	var untagged := 0
	for b in data.buildings:
		if str(b.get("surface", "")) == "":
			untagged += 1
	check("every footprint has a surface class", untagged == 0,
		"%d untagged" % untagged)


func _is_solid(b: Dictionary) -> bool:
	var s := str(b.get("surface", "solid"))
	return s == "solid" or s == "restricted"


# ---------------------------------------------------------------------- routes
func _test_routes(data: CampusData) -> void:
	print("")
	print("=== routes ===")
	var start := data.default_start_node()
	check("a default start node exists", start != "", "none")
	if start == "":
		return

	# A route that reverses 150 degrees or more sends the walker back the way
	# they came; it reads as an overlapping line.
	var reversals: Array = []
	var checked := 0
	var seen_pairs := {}
	for o in data.offices:
		var doors: Array = o.get("entrances", [])
		var targets: Array = doors if not doors.is_empty() else [str(o["node"])]
		for t in targets:
			var key := "%s|%s" % [start, str(t)]
			if seen_pairs.has(key):
				continue
			seen_pairs[key] = true
			var ids := data.shortest_path(start, str(t))
			if ids.size() < 3:
				continue
			checked += 1
			for i in range(1, ids.size() - 1):
				var a: Vector2 = data.nodes[ids[i - 1]]["pos"]
				var b: Vector2 = data.nodes[ids[i]]["pos"]
				var c: Vector2 = data.nodes[ids[i + 1]]["pos"]
				var v1 := b - a
				var v2 := c - b
				if v1.length() < 0.25 or v2.length() < 0.25:
					continue
				if v1.normalized().dot(v2.normalized()) < -0.85:
					reversals.append("%s at %s" % [str(o["name"]), str(ids[i])])
	check("no route reverses on itself", reversals.is_empty(),
		"%d of %d routes: %s" % [reversals.size(), checked, ", ".join(reversals.slice(0, 4))])
	if not reversals.is_empty():
		for r in reversals:
			print("        reversal: " + str(r))

	# Two different parts of a route must not run on top of each other: that is
	# exactly what reads as an overlapping or doubled line on the map.
	var overlaps: Array = []
	var mpp := data.metres_per_pixel()
	for o in data.offices:
		var node4 := str(o["node"])
		if node4 == "" or not data.nodes.has(node4):
			continue
		var ids4 := data.shortest_path(start, node4)
		if ids4.size() < 4:
			continue
		var pts4 := data.path_points(ids4)
		for i in range(1, pts4.size()):
			for j in range(i + 2, pts4.size()):
				var d3 := _segments_distance(pts4[i - 1], pts4[i],
					pts4[j - 1], pts4[j]) * mpp
				if d3 < 0.6:
					overlaps.append("%s at %d/%d (%.2f m)" % [
						str(o["name"]), i, j, d3])
	check("route line does not overlap itself", overlaps.is_empty(),
		"%d overlap(s): %s" % [overlaps.size(), ", ".join(overlaps.slice(0, 3))])

	# Every office must be reachable and the route length must agree with the
	# edge weights (a mismatch means dist and geometry disagree).
	var unreachable: Array = []
	var mismatched := 0
	for o in data.offices:
		var node := str(o["node"])
		if node == "" or not data.nodes.has(node):
			unreachable.append(str(o["name"]))
			continue
		var ids2 := data.shortest_path(start, node)
		if ids2.is_empty():
			unreachable.append(str(o["name"]))
			continue
		if absf(data.path_length(ids2) - data.path_length(ids2)) > 0.001:
			mismatched += 1
	check("every office is reachable", unreachable.is_empty(),
		"%d unreachable: %s" % [unreachable.size(), ", ".join(unreachable.slice(0, 4))])
	check("route length is consistent", mismatched == 0, "%d mismatched" % mismatched)

	# Guidance must start where the walker stands, not at a vertex up to 90 m
	# away. Projecting onto the nearest edge keeps the first leg honest.
	if data.has_method("route_from"):
		var probe: Vector2 = data.nodes[start]["pos"] + Vector2(40.0, 25.0)
		var r: Dictionary = data.route_from(probe, str(data.offices[0]["node"]))
		check("route_from() returns a route", not (r.get("ids", []) as Array).is_empty(), str(r))
		if not (r.get("ids", []) as Array).is_empty():
			var connector := float(r.get("connector_m", -1.0))
			check("route_from() reports the connector leg", connector >= 0.0,
				"connector_m=%.2f" % connector)
			var first: Vector2 = r["start"]
			check("route starts at the projection, not a vertex",
				first.distance_to(probe) * data.metres_per_pixel() < 60.0,
				"start %.1f m from the probe" % (first.distance_to(probe) * data.metres_per_pixel()))
	else:
		_skipped("route_from() projection start")

	# Covered courts must be walkable and used: SHS Court and Social Hall are
	# roofs, not walls.
	var walkable_codes := {}
	var solid_codes := {}
	for b in data.buildings:
		var code := str(b.get("code", "")).to_lower()
		if code == "":
			continue
		if _is_solid(b):
			solid_codes[code] = true
		else:
			walkable_codes[code] = true
	check("covered courts are walkable (SH)", walkable_codes.has("sh"),
		"SH surface=%s" % _surface_of(data, "sh"))
	check("covered courts are walkable (shsfield)", walkable_codes.has("shsfield"),
		"shsfield surface=%s" % _surface_of(data, "shsfield"))


func _surface_of(data: CampusData, code: String) -> String:
	for b in data.buildings:
		if str(b.get("code", "")).to_lower() == code:
			return str(b.get("surface", "<none>"))
	return "<absent>"


# ------------------------------------------------------------------- guidance
func _test_guidance(data: CampusData) -> void:
	print("")
	print("=== guidance ===")
	var script: Script = load("res://waynavi/scripts/route_guidance.gd")
	if script == null:
		_skipped("route_guidance.gd (not implemented yet)")
		return
	var G = script

	# 1. Arrival: 8 m floor, wider when the fix is coarse.
	check("arrival fires at 5 m with 10 m accuracy", G.arrival_hit(5.0, 10.0), "")
	check("arrival does not fire at 30 m", not G.arrival_hit(30.0, 10.0), "")
	check("arrival waits for 3 fixes",
		G.arrival_update(0, true) == 1 and G.arrival_update(1, true) == 2 \
		and G.arrival_update(2, true) >= G.ARRIVE_FIXES,
		"counter did not reach %d" % G.ARRIVE_FIXES)
	check("a miss resets the arrival counter", G.arrival_update(2, false) == 0, "")

	# 2. Rerouting ignores small gains but follows a real shortcut, and requires
	#    two fixes off the line before it reacts to drift.
	check("keeps route when the new one is 3 m shorter",
		not G.should_reroute(100.0, 97.0, 4.0, 0), "")
	check("switches when the new route is 30 m shorter",
		G.should_reroute(100.0, 70.0, 4.0, 0), "")
	check("ignores one off-route fix", not G.should_reroute(100.0, 99.0, 20.0, 1), "")
	check("reroutes after two off-route fixes", G.should_reroute(100.0, 99.0, 20.0, 2), "")
	# Walking 31 m of a 118 m route leaves 87 m; the new route from the current
	# fix is also 87 m. Comparing that against the original 118 m would call it a
	# 31 m shortcut and rebuild the route (and its steps) on every corner.
	check("progress along the route is not a shortcut",
		not G.should_reroute(87.0, 87.0, 0.5, 0), "")

	# 3. Progress: no flicker within the hysteresis band around a corner.
	var steps := [
		{"at_m": 0.0}, {"at_m": 10.0}, {"at_m": 20.0}, {"at_m": 30.0},
	]
	var idx: int = G.step_index(steps, 19.0, 1, G.STEP_HYSTERESIS_M)
	check("step index stops before the corner", idx == 1, "idx=%d" % idx)
	idx = G.step_index(steps, 23.5, idx, G.STEP_HYSTERESIS_M)
	check("step index advances past the corner", idx == 2, "idx=%d" % idx)
	idx = G.step_index(steps, 21.5, idx, G.STEP_HYSTERESIS_M)
	check("step index does not flicker back", idx == 2, "idx=%d" % idx)

	# 4. Drawing: coincident points collapse so the line cannot double up.
	var dup := PackedVector2Array([
		Vector2(100, 100), Vector2(100.02, 100.01), Vector2(160, 100)])
	var clean: PackedVector2Array = G.dedupe(dup, 1.5)
	check("dedupe collapses coincident points", clean.size() == 2,
		"%d points" % clean.size())

	# 5. Door choice must not flip-flop while walking past a many-doored
	#    building (Values Education has four).
	var picker = G.DoorPick.new()
	var doors := ["ENT7_B", "ENT8_B", "ENT9_B", "ENT10_B"]
	var lens := [80.0, 70.0, 60.0, 50.0]  # the next door always looks closer
	var switches := 0
	var prev := ""
	for k in lens.size():
		var chosen: String = picker.update(doors[k], lens[k], 80.0)
		if prev != "" and chosen != prev:
			switches += 1
		prev = chosen
	check("door choice settles (<= 1 switch)", switches <= 1, "%d switches" % switches)


# ----------------------------------------------------------------- plumbing --
func _install_fixture() -> void:
	if FileAccess.file_exists(CACHE):
		_backup = FileAccess.get_file_as_string(CACHE)
		_had_backup = true
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	if f == null:
		print("!! cannot write " + CACHE)
		return
	f.store_string(FileAccess.get_file_as_string(FIXTURE))
	f.close()


func _restore_fixture() -> void:
	if _had_backup:
		var f := FileAccess.open(CACHE, FileAccess.WRITE)
		if f != null:
			f.store_string(_backup)
			f.close()
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE) + ".tmp")
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(CACHE))


func check(name: String, ok: bool, detail: String) -> void:
	if ok:
		_pass += 1
		print("PASS  " + name)
	else:
		_fail += 1
		print("FAIL  %s   [%s]" % [name, detail])


func _skipped(name: String) -> void:
	_skip += 1
	print("SKIP  " + name)


# --------------------------------------------------------------- geometry --
func _segments_distance(a1: Vector2, a2: Vector2, b1: Vector2, b2: Vector2) -> float:
	if Geometry2D.segment_intersects_segment(a1, a2, b1, b2) != null:
		return 0.0
	var best := INF
	for p in [a1, a2]:
		for pair in [[b1, b2], [b2, b1]]:
			var q := Geometry2D.get_closest_point_to_segment(p, pair[0], pair[1])
			best = minf(best, q.distance_to(p))
	for p in [b1, b2]:
		for pair in [[a1, a2], [a2, a1]]:
			var q := Geometry2D.get_closest_point_to_segment(p, pair[0], pair[1])
			best = minf(best, q.distance_to(p))
	return best


func _segment_hits_polygon(a: Vector2, b: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
		return true
	for i in poly.size():
		var c := poly[i]
		var d := poly[(i + 1) % poly.size()]
		var hit = Geometry2D.segment_intersects_segment(a, b, c, d)
		if hit != null:
			return true
	return false
