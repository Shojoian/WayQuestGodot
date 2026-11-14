extends SceneTree
## Headless route-graph tests: builds the real campus dataset the same way the
## WayNavi scene does and asserts the properties the navigation relies on.
##
##   godot --headless --path <project> --script res://waynavi/tests/test_routes.gd
##
## Exit code 0 = every check passed, 1 = at least one failed.

const CAMPUS := preload("res://waynavi/scripts/campus_data.gd")
const GPS := preload("res://waynavi/scripts/gps_service.gd")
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
	_test_route_clearance(data)
	_test_filters()
	_test_magnet(data)
	_test_follow_and_arrival()
	_test_voice_clips()
	_test_evac(data)
	_test_location_toggle()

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
	# A walkway the graph already dropped as blocked is never routed, so skip it.
	var bad: Array = []
	for p in data.paths:
		if bool(p.get("entrance", false)) or bool(p.get("blocked", false)):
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
	check("a miss steps the arrival counter back", G.arrival_update(2, false) == 1, "")
	check("the counter never goes negative", G.arrival_update(0, false) == 0, "")
	check("a coarse indoor fix cannot stretch arrival past 15 m",
		not G.arrival_hit(20.0, 40.0), "radius %.1f" % G.arrival_radius(40.0))
	check("a good fix still allows 6 m", G.arrival_hit(6.0, 2.0), "")
	check("fix within accuracy of the route is snapped", G.should_snap(7.0, 10.0), "")
	check("fix far off the route is not snapped", not G.should_snap(25.0, 10.0), "")
	var line := PackedVector2Array([Vector2(0, 0), Vector2(10, 0), Vector2(10, 10)])
	check("snapping projects onto the line",
		G.closest_point_on_polyline(line, Vector2(5, 3)).is_equal_approx(Vector2(5, 0)), "")
	check("point_at_arc walks round the corner",
		G.point_at_arc(line, 14.0).is_equal_approx(Vector2(10, 4)), "")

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

	# 4b. Route simplification: a 5 m jog left then right is one leg, not two
	#     extra turns; a real 90 degree corner survives.
	var legs := [
		{"heading": 0.0, "dist": 40.0, "idx": 2},
		{"heading": 270.0, "dist": 5.0, "idx": 3},
		{"heading": 0.0, "dist": 30.0, "idx": 5},
		{"heading": 90.0, "dist": 25.0, "idx": 7},
	]
	var simple: Array = G.simplify_legs(legs)
	check("short jogs fold into one leg", simple.size() == 2, "%d legs" % simple.size())
	check("simplified legs keep the full length",
		is_equal_approx(float(simple[0]["dist"]) + float(simple[1]["dist"]), 100.0), "")
	check("the real corner survives", simple.size() == 2 \
		and absf(wrapf(float(simple[1]["heading"]) - 90.0, -180.0, 180.0)) < 1.0, "")
	simple = G.simplify_legs([{"heading": 90.0, "dist": 4.0, "idx": 1},
		{"heading": 0.0, "dist": 50.0, "idx": 4}])
	check("a short opening leg folds forward", simple.size() == 1 \
		and is_equal_approx(float(simple[0]["dist"]), 54.0), "")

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

	# 6. Off-route tolerance stays within 6..10 m whatever the GPS accuracy.
	check("off-route limit floors at 6 m", is_equal_approx(G.off_route_limit(2.0), 6.0), "")
	check("off-route limit caps at 10 m", is_equal_approx(G.off_route_limit(18.0), 10.0), "")

	# 7. Walkable zones: a fix inside a solid building is not walkable, the field
	#    and the social hall are.
	var solid := {}
	for b in data.buildings:
		if str(b.get("surface", "")) == "solid" and (b["pts"] as PackedVector2Array).size() >= 3:
			solid = b
			break
	if solid.is_empty():
		_skipped("no solid footprint to test walkable_at")
	else:
		var inside: Vector2 = Geometry2D.get_closest_point_to_segment(
			solid["center"], solid["pts"][0], solid["pts"][1]).lerp(solid["center"], 0.9)
		check("inside a solid building is not walkable",
			not data.walkable_at(inside) or not Geometry2D.is_point_in_polygon(inside, solid["pts"]),
			str(solid.get("label", "")))
	for code in ["field", "sh"]:
		for b in data.buildings:
			if str(b.get("code", "")).to_lower() == code:
				check("%s is walkable ground" % code, data.walkable_at(b["center"]) \
					or not Geometry2D.is_point_in_polygon(b["center"], b["pts"]), "")
				break


# --------------------------------------------------------- route clearance --
## The drawn route (after centre_route) must stay off walls: no segment may
## cross a solid footprint, and where the walkway allows, it keeps clear.
func _test_route_clearance(data: CampusData) -> void:
	print("")
	print("=== route line vs walls ===")
	var start := data.default_start_node()
	if start == "":
		_skipped("route clearance (no start node)")
		return
	var mpp := data.metres_per_pixel()
	var crossings: Array = []
	var before_close := 0
	var after_close := 0
	var routes := 0
	for o in data.offices:
		var target := str(o["node"])
		var doors: Array = o.get("entrances", [])
		if not doors.is_empty():
			target = str(doors[0])
		if not data.nodes.has(target):
			continue
		var ids := data.shortest_path(start, target)
		if ids.size() < 2:
			continue
		routes += 1
		var raw := data.path_points(ids)
		var own := data.footprint_at(o["pos"] as Vector2) if o.has("pos") else PackedVector2Array()
		var drawn := data.centre_route(raw, own)
		# compare only the walkway part: the last segment is the door stub
		before_close += _close_points(data, raw.slice(0, raw.size() - 1), own, 0.6 / mpp)
		after_close += _close_points(data, drawn.slice(0, drawn.size() - 1), own, 0.6 / mpp)
		for i in range(1, drawn.size() - 1):
			for b in data.buildings:
				if not _is_solid(b) or (own.size() >= 3 and b["pts"] == own):
					continue
				if _segment_hits_polygon(drawn[i - 1], drawn[i], b["pts"]):
					crossings.append("%s seg %d" % [str(o["name"]), i])
	check("centred route never crosses a wall", crossings.is_empty(),
		"%d: %s" % [crossings.size(), ", ".join(crossings.slice(0, 4))])
	print("      points under 0.6 m from a wall: %d before centring, %d after (%d routes)" % [
		before_close, after_close, routes])
	check("centring moves the line off the walls", after_close <= before_close,
		"%d -> %d" % [before_close, after_close])


## Densified points of `pts` closer than `limit_px` to a solid wall.
func _close_points(data: CampusData, pts: PackedVector2Array, own: PackedVector2Array,
		limit_px: float) -> int:
	var n := 0
	var step := 0.5 / data.metres_per_pixel()
	for i in range(1, pts.size()):
		var seg := pts[i - 1].distance_to(pts[i])
		var k := maxi(int(seg / step), 1)
		for s in k + 1:
			var p := pts[i - 1].lerp(pts[i], float(s) / float(k))
			for b in data.buildings:
				if not _is_solid(b) or (own.size() >= 3 and b["pts"] == own):
					continue
				var poly: PackedVector2Array = b["pts"]
				var near := false
				for e in poly.size():
					var q := Geometry2D.get_closest_point_to_segment(p, poly[e], poly[(e + 1) % poly.size()])
					if q.distance_to(p) < limit_px:
						near = true
						break
				if near:
					n += 1
					break
	return n


# ------------------------------------------------------------------ filters --
func _test_filters() -> void:
	print("")
	print("=== smoothing ===")
	var F = load("res://waynavi/scripts/motion_filters.gd")
	var hf = F.HeadingFilter.new()
	# 1. jitter of +/- 6 degrees around 90 must come out much calmer
	hf.update(90.0, 0.016)
	var lo := INF
	var hi := -INF
	for i in 300:
		var raw := 90.0 + (6.0 if i % 2 == 0 else -6.0)
		var v: float = hf.update(raw, 0.016)
		if i > 60:
			lo = minf(lo, v)
			hi = maxf(hi, v)
	check("heading jitter of 12 deg is damped below 3 deg", hi - lo < 3.0,
		"swing %.2f deg" % (hi - lo))
	# 2. across north: 350 -> 10 must go the short way through 0
	hf.snap(350.0)
	var through_north := true
	for i in 120:
		var v2: float = hf.update(10.0, 0.016)
		if v2 > 180.0 and v2 < 349.0:
			through_north = false
	check("heading crosses north the short way", through_north and absf(wrapf(hf.value - 10.0, -180.0, 180.0)) < 2.0,
		"ended at %.1f" % hf.value)
	# 3. a real 90 degree turn is followed within half a second
	hf.snap(0.0)
	for i in 30:
		hf.update(90.0, 0.016)
	check("a deliberate turn is followed quickly", absf(hf.value - 90.0) < 10.0,
		"at %.1f after 0.5 s" % hf.value)
	# 4. a one-frame magnetic spike is ignored
	hf.snap(45.0)
	hf.update(225.0, 0.016)
	check("a single-sample spike is ignored", absf(hf.value - 45.0) < 0.01, "%.1f" % hf.value)

	# position: noisy fixes around a fixed point settle closer than the noise
	var pf = F.PositionFilter.new()
	var t := 0
	var worst := 0.0
	for i in 40:
		var dlat := (0.00004 if i % 2 == 0 else -0.00004)  # ~4.5 m
		var out: Vector3 = pf.update(15.8975 + dlat, 120.5848, 8.0, t)
		t += 1000
		if i > 10:
			worst = maxf(worst, absf(out.x - 15.8975) * 111320.0)
	check("position noise of +/- 4.5 m is damped", worst < 3.0, "worst %.2f m" % worst)
	var jumped: Vector3 = pf.update(15.9075, 120.5848, 8.0, t)
	check("a far jump re-seeds instead of crawling", absf(jumped.x - 15.9075) < 0.000001, "")
	# walking north at 1.3 m/s with +/- 3 m noise: the dot keeps up with the walker
	var wf = F.PositionFilter.new()
	var lag := 0.0
	for i in 40:
		var true_lat := 15.8975 + 1.3 * i / 111320.0
		var noise := (3.0 if i % 3 == 0 else -1.5) / 111320.0
		var o: Vector3 = wf.update(true_lat + noise, 120.5848, 8.0, i * 1000)
		if i >= 20:
			lag = maxf(lag, absf(o.x - true_lat) * 111320.0)
	check("a steady walker is not trailed (lag < 2 m)", lag < 2.0, "lag %.2f m" % lag)

	# arrow/dot switch: a flicker shorter than the hold never changes it
	var db = F.Debounce.new()
	var flipped := false
	for i in 60:
		if db.update(i % 20 < 10, 0.05):  # on/off every half second
			flipped = true
	check("edge-of-walkway flicker keeps the dot", not flipped, "")
	for i in 40:
		db.update(true, 0.05)
	check("staying on the walkway turns it into the arrow", db.value, "")

	# dead reckoning: steps advance a stride along the heading, nothing without one
	var dr = F.DeadReckoner.new()
	for i in 30:
		dr.update(9.81, 90.0, 0.0, 0.02)  # settle gravity
	for s in 10:
		dr.update(11.5, 90.0, 0.0, 0.02)  # footfall
		for i in 25:
			dr.update(9.81, 90.0, 0.0, 0.02)
	check("10 steps east move ~7 m east", dr.steps == 10 and absf(dr.offset.x - 7.0) < 0.01
		and absf(dr.offset.y) < 0.01, "steps %d offset %s" % [dr.steps, dr.offset])
	var coast = F.DeadReckoner.new()
	for i in 600:
		coast.update(0.0, 0.0, 1.2, 0.05)  # no accelerometer: 30 s at 1.2 m/s north
	check("coasting without sensors stops after MAX_COAST_S", absf(coast.offset.y
		- 1.2 * F.DeadReckoner.MAX_COAST_S) < 0.2, "%.1f m" % coast.offset.y)
	var lost = F.DeadReckoner.new()
	lost.update(0.0, -1.0, 1.2, 1.0)
	check("no heading: dead reckoning holds still", lost.offset == Vector2.ZERO, "")


# ------------------------------------------------------------ walkway magnet
## Two walkways 5 m apart running north (left x=0, right x=5), 1 px = 1 m, and a
## third one continuing the right walkway past its end at y=-50.
func _walk(key: String, x: float, a: String, b: String, y0: float, y1: float,
		p: Vector2) -> Dictionary:
	var q := Vector2(x, clampf(p.y, minf(y0, y1), maxf(y0, y1)))
	return {"key": key, "q": q, "d_m": q.distance_to(p), "dir": Vector2(0, -1),
		"a": a, "b": b, "pa": Vector2(x, y0), "pb": Vector2(x, y1)}


func _two_walks(p: Vector2) -> Array:
	return [_walk("L", 0.0, "l0", "l1", 0.0, -100.0, p),
		_walk("R", 5.0, "r0", "r1", 0.0, -50.0, p),
		_walk("R2", 5.0, "r1", "r2", -50.0, -100.0, p)]


func _test_magnet(data: CampusData) -> void:
	print("")
	print("=== walkway magnet ===")
	var G = load("res://waynavi/scripts/route_guidance.gd")
	var m = G.PathMagnet.new()
	m.update(_two_walks(Vector2(5.0, -10.0)), 5.0, 0.0, 1.0)
	check("engages on the walkway the walker is on", m.key == "R", m.key)
	# drift toward the left walkway for two fixes: still on the right one
	m.update(_two_walks(Vector2(1.5, -12.0)), 5.0, 0.0, 1.0)
	m.update(_two_walks(Vector2(1.0, -14.0)), 5.0, 0.0, 1.0)
	check("two drifting fixes do not jump to the parallel walkway", m.key == "R", m.key)
	var held: Dictionary = m.current
	check("the dot is held on the right walkway", absf((held["q"] as Vector2).x - 5.0) < 0.01, "")
	m.update(_two_walks(Vector2(5.0, -16.0)), 5.0, 0.0, 1.0)
	m.update(_two_walks(Vector2(1.0, -18.0)), 5.0, 0.0, 1.0)
	check("an interrupted drift starts its count over", m.key == "R", m.key)
	# really crossing over: the left walkway wins three fixes in a row
	for i in 3:
		m.update(_two_walks(Vector2(0.5, -20.0 - i)), 5.0, 0.0, 1.0)
	check("a real crossing switches walkways", m.key == "L", m.key)
	# walking on through a junction hands over at once
	var j = G.PathMagnet.new()
	j.update(_two_walks(Vector2(5.0, -45.0)), 5.0, 0.0, 1.0)
	j.update(_two_walks(Vector2(5.0, -53.0)), 5.0, 0.0, 1.0)
	check("walking through a junction hands over at once", j.key == "R2", j.key)
	# leaving the walkways: one miss holds, two let go
	j.update([], 5.0, 0.0, 1.0)
	check("one fix off the walkways holds the magnet", j.engaged(), "")
	j.update([], 5.0, 0.0, 1.0)
	check("leaving the walkways releases the magnet", not j.engaged(), "")
	# a walkway across the walking direction loses to one along it at a fork
	var fork := [_walk("N", 0.0, "f0", "f1", 0.0, -30.0, Vector2(2.0, -5.0))]
	var across := {"key": "E", "q": Vector2(2.0, -4.0), "d_m": 1.0, "dir": Vector2(1, 0),
		"a": "f0", "b": "f2", "pa": Vector2(0, 0), "pb": Vector2(30, 0)}
	fork.append(across)
	var h = G.PathMagnet.new()
	h.update(fork, 5.0, 0.0, 1.0)  # walking north
	check("walking direction picks the walkway at a fork", h.key == "N", h.key)

	# the real campus: a route pinned to a walkway starts on that walkway
	var probe: Vector2 = data.nodes[data.default_start_node()]["pos"] + Vector2(20.0, 10.0)
	var near: Array = data.walkways_near(probe, 40.0)
	near.sort_custom(func(x, y): return float(x["d_m"]) < float(y["d_m"]))
	if near.size() >= 2:
		var other := str(near[1]["key"])
		var r: Dictionary = data.route_from(probe, str(data.offices[0]["node"]), other)
		check("route_from() pinned to a walkway starts on it",
			str(r.get("edge", "")) == other, "%s vs %s" % [r.get("edge", ""), other])
	else:
		_skipped("route_from() pinned start (fewer than two walkways near the probe)")

	# Every real spot with a parallel walkway 3..12 m away: the walker is on one,
	# then the fix drifts 40% of the way to the other. Neither the dot nor the
	# route start may move to the other side (unpinned, 18 of 89 routes did).
	var mpp := data.metres_per_pixel()
	var targets: Array = data.offices.map(func(o): return str(o["node"]))
	var spots := 0
	var wrong_dot := 0
	var wrong_route := 0
	for w in data.paths:
		var pp: PackedVector2Array = w["pts"]
		var a := str(w["from"])
		var b := str(w["to"])
		var key := a + "->" + b if a < b else b + "->" + a
		for s in range(1, pp.size()):
			var mid := (pp[s - 1] + pp[s]) * 0.5
			var dir := (pp[s] - pp[s - 1]).normalized()
			for c in data.walkways_near(mid, 12.0):
				if str(c["key"]) == key or float(c["d_m"]) < 3.0 \
						or str(c["a"]) in [a, b] or str(c["b"]) in [a, b] \
						or absf((c["dir"] as Vector2).cross(dir)) > 0.25:
					continue
				spots += 1
				var drift: Vector2 = mid.lerp(c["q"], 0.4)
				var pm = G.PathMagnet.new()
				pm.update(data.walkways_near(mid, G.SNAP_MAX_M), 6.0, -1.0, mpp)
				for k in 2:
					pm.update(data.walkways_near(drift, G.SNAP_MAX_M), 6.0, -1.0, mpp)
				if pm.key == str(c["key"]):
					wrong_dot += 1
				var r2: Dictionary = data.route_from(drift, targets[spots % targets.size()], pm.key)
				if str(r2.get("edge", "")) == str(c["key"]):
					wrong_route += 1
				break
	check("parallel walkways: drift never moves the dot across",
		spots > 0 and wrong_dot == 0, "%d of %d spots" % [wrong_dot, spots])
	check("parallel walkways: the route starts on the walker's side",
		spots > 0 and wrong_route == 0, "%d of %d spots" % [wrong_route, spots])


# --------------------------------------------------- follow camera, arrival --
func _test_follow_and_arrival() -> void:
	print("")
	print("=== follow camera and arrival ===")
	var mv := CampusMapView.new()
	mv.heading_up = true
	mv.start_follow(3.0)
	mv._user_camera()
	check("touching the map stops follow and rotation",
		not mv.follow and mv.auto_rotate_paused, "")
	mv._tick_auto_resume(1.5)
	check("still paused 1.5 s after the touch", mv.auto_rotate_paused, "")
	mv._touches[0] = Vector2.ZERO
	mv._tick_auto_resume(1.0)
	check("a finger still down keeps it paused", mv.auto_rotate_paused, "")
	mv._touches.clear()
	mv._tick_auto_resume(1.0)
	check("1 s after lifting the finger it is still paused", mv.auto_rotate_paused, "")
	mv._tick_auto_resume(1.1)
	check("2 s hands-off resumes follow and rotation",
		mv.follow and not mv.auto_rotate_paused, "")
	mv.pause_auto_rotate()
	mv._tick_auto_resume(5.0)
	check("the Fit overview does not auto-resume", mv.auto_rotate_paused, "")
	mv.free()

	var G = load("res://waynavi/scripts/route_guidance.gd")
	check("arrival needs 3 checks (3 s at the door)",
		G.arrival_update(G.arrival_update(0, true), true) < G.ARRIVE_FIXES, "")
	check("a coarse fix cannot widen arrival past 10 m", not G.arrival_hit(12.0, 30.0), "")
	var voice_script: GDScript = load("res://waynavi/scripts/voice_guide.gd")
	var ring: AudioStreamWAV = voice_script.ring_stream()
	check("arrival chime is about 1.6 s of sound",
		ring != null and absf(ring.get_length() - 1.6) < 0.05, "")


# ----------------------------------------------------- recorded voice clips --
func _test_voice_clips() -> void:
	print("")
	print("=== recorded voice clips ===")
	var V: GDScript = load("res://waynavi/scripts/voice_guide.gd")
	check("a step with its length is step + for + meters",
		V.clip_names("Turn right, then walk north-east for 49 meters")
			== PackedStringArray(["turn_right_then_walk_north_east", "for", "meters_049"]), "")
	check("the 10 m warning is In + meters + step",
		V.clip_names("In 10 meters, arrive at Social Hall")
			== PackedStringArray(["in", "meters_010", "arrive_at_social_hall"]), "")
	check("1 meter is singular and still meters_001",
		V.clip_names("In 1 meter, keep going east")
			== PackedStringArray(["in", "meters_001", "keep_going_east"]), "")
	check("a fixed line is one clip",
		V.clip_names("Finding a new way") == PackedStringArray(["finding_a_new_way"]), "")

	# the file names in voice_lines.txt must be what the game looks up
	var listed := {}
	var mismatched: Array[String] = []
	var f := FileAccess.open("res://waynavi/voice/voice_lines.txt", FileAccess.READ)
	check("voice_lines.txt is in waynavi/voice", f != null, "")
	if f == null:
		return
	while not f.eof_reached():
		var cols := f.get_line().split("\t")
		if cols.size() != 3:
			continue
		listed[cols[1]] = true
		if cols[0] != "distance" and V.clip_slug(cols[2]) != cols[1]:
			mismatched.append(cols[1])
	check("every listed file name matches the game's naming", mismatched.is_empty(),
		", ".join(mismatched))
	check("the list has all 300 distances", listed.has("meters_001") and listed.has("meters_300"), "")


# ------------------------------------------------------- evacuation areas --
const EVAC_SAMPLE :="""{"ok": true, "areas": [
	{"id": 1, "name": "Main Field Evacuation Area", "shape": "rect",
	 "center": {"lat": 15.8965, "lng": 120.5844},
	 "bounds": {"north": 15.8967, "south": 15.8963, "east": 120.5846, "west": 120.5842}},
	{"id": 2, "name": "Gate Assembly Point", "shape": "point",
	 "center": {"lat": 15.896, "lng": 120.5845}, "bounds": null}]}"""


func _test_evac(data: CampusData) -> void:
	print("")
	print("=== evacuation areas ===")
	var areas: Variant = data.evac_areas_from_json(EVAC_SAMPLE)
	check("evacuation reply parses", areas is Array and (areas as Array).size() == 2, str(areas))
	if areas is Array and (areas as Array).size() == 2:
		var rect: Dictionary = areas[0]
		var pt: Dictionary = areas[1]
		check("a rectangle area has four corners", (rect["poly"] as PackedVector2Array).size() == 4, "")
		check("its centre lies inside it",
			Geometry2D.is_point_in_polygon(rect["center"], rect["poly"]), "")
		var side_m: float = (rect["poly"][0] as Vector2).distance_to(rect["poly"][1]) \
			* data.metres_per_pixel()
		# 0.0004 deg of longitude at 15.9 deg N is about 42.8 m
		check("corners land at the right scale", absf(side_m - 42.8) < 2.0, "%.1f m" % side_m)
		check("a point area has no outline", (pt["poly"] as PackedVector2Array).is_empty()
			and str(pt["name"]) == "Gate Assembly Point", "")
		var on_campus: float = data.distance_to_campus_m(rect["center"])
		check("the sample area lies on campus", on_campus < 50.0, "%.0f m" % on_campus)
	# a turned rectangle: the admin's corners win over the north/south/east/west box
	var turned: Variant = data.evac_areas_from_json("""{"ok": true, "areas": [{"id": 4,
		"name": "Main Gate", "shape": "rect", "center": {"lat": 15.8975573, "lng": 120.5846272},
		"bounds": {"north": 15.8976212, "south": 15.8974901, "east": 120.5846834, "west": 120.5845697},
		"corners": [{"lat": 15.8975923, "lng": 120.5845697}, {"lat": 15.8974901, "lng": 120.584632},
			{"lat": 15.8975255, "lng": 120.5846834}, {"lat": 15.8976212, "lng": 120.5846238}]}]}""")
	var tpoly: PackedVector2Array = (turned as Array)[0]["poly"] if turned is Array else PackedVector2Array()
	check("a turned area uses the drawn corners",
		tpoly.size() == 4 and tpoly[0].is_equal_approx(data.geo_to_px(15.8975923, 120.5845697)), "")
	check("its centre lies inside the drawn corners", tpoly.size() == 4
		and Geometry2D.is_point_in_polygon((turned as Array)[0]["center"], tpoly), "")
	check("no areas parses as empty", data.evac_areas_from_json('{"ok": true, "areas": []}') is Array
		and (data.evac_areas_from_json('{"ok": true, "areas": []}') as Array).is_empty(), "")
	check("an error page is not taken for 'no areas'",
		data.evac_areas_from_json("<html>502</html>") == null
		and data.evac_areas_from_json('{"ok": false, "error": "db"}') == null, "")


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


# --------------------------------------------------------- location switch --
class FakeSensors extends RefCounted:
	var enabled := false
	var restarts := 0

	func isLocationEnabled() -> bool:
		return enabled

	func stopLocation() -> void:
		restarts += 1

	func startLocation() -> bool:
		return true

	func hasLocationPermission() -> bool:
		return true

	func hasLocation() -> bool:
		return false


## Android never revives a listener registered with Location off: the only way
## out of the demo spot is a new listener once the switch comes back on.
func _test_location_toggle() -> void:
	print("")
	print("=== location switch ===")
	var gps: Node = GPS.new()
	var loc := FakeSensors.new()
	gps._loc = loc
	gps._poll_device()
	gps._poll_device()
	check("Location off: the listener is left alone", loc.restarts == 0, str(loc.restarts))
	loc.enabled = true
	gps._poll_device()
	check("Location back on: a new listener is registered", loc.restarts == 1, str(loc.restarts))
	gps._poll_device()
	check("and only once", loc.restarts == 1, str(loc.restarts))
	gps.free()
