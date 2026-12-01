class_name CampusData
extends RefCounted
## Loads a campus map dataset from one folder and turns it into a drawable 2D
## map plus a routable graph.
##
## Expected layout in `res://waynavi/data/` (the pieces are optional, together they must
## describe at least a map image or a pathway network):
##   map.jpg                 background map image (pixel space = image pixels)
##   map_config.json         { map_width, map_height, meters_per_pixel,
##                             geo_to_pixel: { x: [a,b,c], y: [a,b,c] } }
##   campus_complete.geojson campus outline, building polygons, pathways, nodes
##   office_mapping.json     display names for node ids
##
## Everything is expressed in "map pixels": the coordinate space of the map
## image. When the GeoJSON carries WGS84 coordinates, `geo_to_pixel` in
## map_config.json converts them, and `meters_per_pixel` turns pixels into the
## metres used for distances and ETAs.

const WALK_SPEED := 1.25  ## metres per second, a relaxed walking pace
## Building names downloaded from the WayQuest admin panel (WayFinder tab).
const NAMES_URL := "https://wayquest.site/backend/api_wayfinder.php?action=export&format=registry"
const NAMES_CACHE := "user://building_names.json"
## How each footprint behaves for walking; see the file's own comment.
const SURFACES_FILE := "surfaces.json"

## Route-line clearance. Several walkways were digitised hugging a wall (some
## under half a metre from it), so the drawn route looked as if it ran along or
## into the building. centre_route() pushes the line this far off solid walls,
## or to the middle of the gap when two walls are closer than twice this.
const WALL_CLEARANCE_M := 1.2
## Densify the route to this spacing before centring, so a long segment that
## only touches a wall in the middle still gets bent away from it.
const CENTRE_STEP_M := 1.0
## After centring, points that deviate less than this from a straight line are
## dropped again (keeps the polyline light without visibly changing it).
const CENTRE_SIMPLIFY_M := 0.15
## Shortcut links (_link_nearby_vertices) are not mapped walkways: they cost
## this much more than their length so a real walkway wins whenever the two
## are close, and they need this much room from any wall to be added at all.
const LINK_COST_SCALE := 1.25
const LINK_MIN_CLEARANCE_M := 0.8
## A route_from() start whose straight connector crosses a wall is skipped in
## favour of a clean one that is at most this much farther away.
const CONNECTOR_DETOUR_M := 30.0

var map_w := 0.0
var map_h := 0.0
var m_per_px := 0.0
var map_texture: Texture2D
## Credit line for the picture's source (e.g. "Imagery (c) Google"), from
## map_config.json. Empty when the dataset has none.
var attribution := ""
var has_geo_transform := false

var campus_poly := PackedVector2Array()
var buildings: Array[Dictionary] = []
var landmarks: Array[Dictionary] = []
## Footprints renamed from data/building_names.json (hand-made names).
var named_by_overlay_count := 0
## Registry entries whose pin is on no footprint: {name, pos, info}.
var extra_places: Array[Dictionary] = []
## Pathways drawn in the web admin: {id, name, a: [lat, lng], b: [lat, lng]}.
var admin_paths: Array = []
var base_paths_override: Array = []
var node_labels: Dictionary = {}
var paths: Array[Dictionary] = []
var nodes: Dictionary = {}
var offices: Array[Dictionary] = []
var adj: Dictionary = {}
var office_by_node: Dictionary = {}
var bounds := Rect2(Vector2.ZERO, Vector2(1, 1))
var error := ""

var _gx := Vector3.ZERO
var _gy := Vector3.ZERO
var _components: Array = []
## Bounding boxes of the footprints that block walking, for quick rejects.
var _wall_rects: Array = []


## Metres per pixel, falling back to 1 when the dataset does not state it.
func metres_per_pixel() -> float:
	return m_per_px if m_per_px > 0.0 else 1.0


func geo_to_px(lat: float, lng: float) -> Vector2:
	if not has_geo_transform:
		return Vector2.ZERO
	return Vector2(
		_gx.x * lng + _gx.y * lat + _gx.z,
		_gy.x * lng + _gy.y * lat + _gy.z)


## Inverse of geo_to_px: a map-pixel position back to (lat, lng). Returns
## Vector2.ZERO when the dataset carries no georeference.
func px_to_latlon(p: Vector2) -> Vector2:
	if not has_geo_transform:
		return Vector2.ZERO
	var det := _gx.x * _gy.y - _gx.y * _gy.x
	if absf(det) < 0.000000001:
		return Vector2.ZERO
	var dx := p.x - _gx.z
	var dy := p.y - _gy.z
	var lng := (dx * _gy.y - _gx.y * dy) / det
	var lat := (_gx.x * dy - dx * _gy.x) / det
	return Vector2(lat, lng)


## How far a map-pixel position sits from the mapped campus, in metres; 0 when
## it is inside the campus outline.
func distance_to_campus_m(p: Vector2) -> float:
	var d := INF
	if not campus_poly.is_empty():
		if Geometry2D.is_point_in_polygon(p, campus_poly):
			return 0.0
		for q in campus_poly:
			d = minf(d, q.distance_to(p))
	else:
		var r: Rect2 = bounds
		var c := Vector2(clampf(p.x, r.position.x, r.end.x), clampf(p.y, r.position.y, r.end.y))
		d = c.distance_to(p)
	if d == INF:
		return INF
	return d * metres_per_pixel()


const NAMES := ["latestmap.geojson", "campus_complete.geojson", "pathway_latest.geojson"]
const PX_PER_M := 4.0  ## auto-fit resolution when the dataset has no map image
const FIT_PAD_M := 12.0  ## empty margin around an auto-fitted map, in metres


func load_all(dir: String = "res://waynavi/data") -> bool:
	error = ""
	_load_config(dir + "/map_config.json")
	_load_image(dir)

	var docs := {}
	for n in NAMES:
		var p: String = dir + "/" + n
		if not FileAccess.file_exists(p):
			# exports drop .geojson (not a Godot resource type), so ship it as .json
			p = p.get_basename() + ".json"
			if not FileAccess.file_exists(p):
				continue
		var doc: Variant = _read_json(p)
		if typeof(doc) != TYPE_DICTIONARY:
			error = "Invalid JSON in " + p
			return false
		docs[n] = doc

	# No stated transform (and no map image) means the data is plain WGS84:
	# synthesise a pixel space that fits it, with a little margin.
	if not has_geo_transform and not docs.is_empty():
		_fit_projection(_geo_bounds(docs.values()))

	if docs.has("latestmap.geojson"):
		_parse_map_geojson(docs["latestmap.geojson"])
		if error != "":
			return false
		_apply_name_overlay(dir)
		_apply_surfaces(dir)
		_finalize_labels()
	if docs.has("pathway_latest.geojson"):
		_parse_pathways_geojson(docs["pathway_latest.geojson"])
		if error != "":
			return false
		_add_admin_paths()
		_add_entrances()
		_dedupe_nodes()
	if docs.has("campus_complete.geojson"):
		_parse_features(docs["campus_complete.geojson"])
		if error != "":
			return false

	var offices_path := dir + "/office_mapping.json"
	if FileAccess.file_exists(offices_path):
		var table: Variant = _read_json(offices_path)
		if typeof(table) != TYPE_DICTIONARY:
			error = "Invalid JSON in " + offices_path
			return false
		_parse_offices(table)
	elif not buildings.is_empty():
		_offices_from_buildings()

	if docs.is_empty() and map_texture == null:
		error = "No map data yet - put latestmap.json or map.png in " + dir
		return false

	_build_graph()
	_build_components()
	_name_nodes_from_landmarks()
	_update_bounds()
	if not campus_poly.is_empty() or not buildings.is_empty():
		if map_w <= 0.0:
			map_w = bounds.end.x
		if map_h <= 0.0:
			map_h = bounds.end.y
	elif map_texture != null:
		bounds = Rect2(Vector2.ZERO, Vector2(map_w, map_h))
	return error == ""


## Lat/lng bounds (Rect2(min_lng, min_lat, d_lng, d_lat)) over every feature.
func _geo_bounds(docs: Array) -> Rect2:
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for doc in docs:
		for f in doc.get("features", []):
			var g: Dictionary = f.get("geometry", {})
			var r := _coords_rect(g.get("coordinates", []))
			if r.position.x == INF:
				continue
			mn = mn.min(r.position)
			mx = mx.max(r.end)
	if mn.x == INF:
		return Rect2()
	return Rect2(mn, mx - mn)


## Bounds of a nested coordinate array (a position is [lng, lat]).
func _coords_rect(arr: Array) -> Rect2:
	if arr.size() >= 2 and typeof(arr[0]) != TYPE_ARRAY:
		var p := Vector2(float(arr[0]), float(arr[1]))
		return Rect2(p, Vector2.ZERO)
	var mn := Vector2(INF, INF)
	var mx := Vector2(-INF, -INF)
	for v in arr:
		if typeof(v) != TYPE_ARRAY:
			continue
		var r := _coords_rect(v)
		if r.position.x == INF:
			continue
		mn = mn.min(r.position)
		mx = mx.max(r.end)
	if mn.x == INF:
		return Rect2(Vector2(INF, INF), Vector2.ZERO)
	return Rect2(mn, mx - mn)


## Equirectangular fit: metres per pixel fixed, pixels centred on the data.
## The degrees-to-metres factors are the WGS84 ones at the campus latitude
## (~110.66 km/deg north-south, ~107.09 km/deg east-west here), so one pixel
## means the same number of metres in both axes and pixel lengths agree with
## the dataset's own distance_m values.
func _fit_projection(gb: Rect2) -> void:
	if gb.size.x <= 0.0 or gb.size.y <= 0.0:
		return
	var mid_lat := gb.position.y + gb.size.y * 0.5
	var phi := deg_to_rad(mid_lat)
	var m_per_deg_lat := 111132.954 - 559.822 * cos(2.0 * phi) + 1.175 * cos(4.0 * phi)
	var m_per_deg_lng := 111412.84 * cos(phi) - 93.5 * cos(3.0 * phi) + 0.118 * cos(5.0 * phi)
	m_per_px = 1.0 / PX_PER_M
	var kx := m_per_deg_lng / m_per_px
	var ky := m_per_deg_lat / m_per_px
	var pad_lng := FIT_PAD_M / m_per_deg_lng
	var pad_lat := FIT_PAD_M / m_per_deg_lat
	var lng0 := gb.position.x - pad_lng
	var lat1 := gb.position.y + gb.size.y + pad_lat
	_gx = Vector3(kx, 0.0, -kx * lng0)
	_gy = Vector3(0.0, -ky, ky * lat1)
	has_geo_transform = true
	map_w = (gb.size.x + 2.0 * pad_lng) * kx
	map_h = (gb.size.y + 2.0 * pad_lat) * ky


## latestmap.geojson: building footprints exported as closed LineStrings (and a
## couple of Polygons), plus one Polygon tagged {Campus:"border"}.
## Feature names live in the properties: { "Building Name": "shortcode" }.
func _parse_map_geojson(geo: Dictionary) -> void:
	for f in geo.get("features", []):
		if typeof(f) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = f.get("geometry", {})
		var props: Dictionary = f.get("properties", {})
		var gtype := str(g.get("type", ""))
		var coords: Array = g.get("coordinates", [])
		var pts := PackedVector2Array()
		if gtype == "Polygon":
			if coords.is_empty():
				continue
			pts = _ring_to_px(coords[0])
		elif gtype == "LineString":
			if coords.size() < 2:
				continue
			var first: Array = coords[0]
			var last: Array = coords[coords.size() - 1]
			if not _same_point(first, last):
				# open lines are decoration, but a named one marks a place
				var lm_name := _feature_name(props)
				if lm_name != "":
					var lpts := PackedVector2Array()
					for c in coords:
						lpts.append(geo_to_px(float(c[1]), float(c[0])))
					landmarks.append({"name": lm_name, "pos": _polygon_center(lpts)})
				continue
			pts = _ring_to_px(coords)
		else:
			continue
		if pts.size() < 3:
			continue
		if gtype == "Polygon" and props.has("Campus"):
			campus_poly = pts
			continue
		if _polygon_area(pts) < 1.0:
			continue
		var bname := _feature_name(props)
		if _is_gate_name(bname):
			# gates are places to start from, not destinations
			landmarks.append({"name": bname, "pos": _polygon_center(pts)})
			continue
		buildings.append({
			"id": buildings.size() + 1,
			"sid": "B%02d" % (buildings.size() + 1),
			# map names ignored: building names come only from building_names.json (web admin)
			"name": "",
			"code": _feature_code(props),
			"area_m2": 0.0,
			"is_new": false,
			"pts": pts,
			"center": _polygon_center(pts),
		})


## pathway_latest.geojson: edges carry {id, from, to, distance_m, kind:"pathway"};
## the rest of the file is drawing leftovers (unnamed points and rings).
func _parse_pathways_geojson(geo: Dictionary) -> void:
	if not base_paths_override.is_empty():
		var idx := 0
		for bp in base_paths_override:
			if typeof(bp) != TYPE_DICTIONARY or typeof(bp.get("a")) != TYPE_ARRAY or typeof(bp.get("b")) != TYPE_ARRAY:
				continue
			var a_ll: Array = bp["a"]
			var b_ll: Array = bp["b"]
			if a_ll.size() < 2 or b_ll.size() < 2:
				continue
			var pa := geo_to_px(float(a_ll[0]), float(a_ll[1]))
			var pb := geo_to_px(float(b_ll[0]), float(b_ll[1]))
			var a_id := "BP_%d_%d" % [roundi(pa.x), roundi(pa.y)]
			var b_id := "BP_%d_%d" % [roundi(pb.x), roundi(pb.y)]
			if not nodes.has(a_id):
				nodes[a_id] = {"id": a_id, "type": "waypoint", "pos": pa, "pois": PackedStringArray()}
			if not nodes.has(b_id):
				nodes[b_id] = {"id": b_id, "type": "waypoint", "pos": pb, "pois": PackedStringArray()}
			if a_id == b_id:
				continue
			idx += 1
			var qa: Vector2 = nodes[a_id]["pos"]
			var qb: Vector2 = nodes[b_id]["pos"]
			paths.append({
				"id": "bp_%d" % idx,
				"from": a_id,
				"to": b_id,
				"dist": qa.distance_to(qb) * metres_per_pixel(),
				"pts": PackedVector2Array([qa, qb]),
			})
		return

	var edges: Array = []
	for f in geo.get("features", []):
		if typeof(f) != TYPE_DICTIONARY:
			continue
		var props: Dictionary = f.get("properties", {})
		if str(props.get("kind", "")) != "pathway":
			continue
		var a := str(props.get("from", ""))
		var b := str(props.get("to", ""))
		if a == "" or b == "" or a == b:
			continue
		var coords: Array = (f.get("geometry", {}) as Dictionary).get("coordinates", [])
		if coords.size() < 2:
			continue
		var p0: Array = coords[0]
		var p1: Array = coords[coords.size() - 1]
		# Keep every vertex, not just the chord: walkways bend around buildings,
		# and a straight line between the ends cuts the corner.
		var line := PackedVector2Array()
		for c in coords:
			if typeof(c) != TYPE_ARRAY or c.size() < 2:
				continue
			line.append(geo_to_px(float(c[1]), float(c[0])))
		if line.size() < 2:
			continue
		edges.append({
			"id": str(props.get("id", "")),
			"from": a,
			"to": b,
			"dist": float(props.get("distance_m", 0.0)),
			"a": Vector2(float(p0[0]), float(p0[1])),
			"b": Vector2(float(p1[0]), float(p1[1])),
			"pts": line,
		})
	if edges.is_empty():
		error = "pathway_latest.geojson has no pathway edges"
		return

	# A node id can show up as either endpoint, and a few edges store their
	# endpoints the wrong way round: take the most frequent position per id.
	var votes := {}
	for e in edges:
		for pair in [[e["from"], e["a"]], [e["to"], e["b"]]]:
			var id: String = pair[0]
			var ll: Vector2 = pair[1]
			var key := "%.6f,%.6f" % [ll.x, ll.y]
			if not votes.has(id):
				votes[id] = {}
			votes[id][key] = int(votes[id].get(key, 0)) + 1
	for id in votes:
		var best_key := ""
		var best_n := -1
		for k in votes[id]:
			if int(votes[id][k]) > best_n:
				best_n = int(votes[id][k])
				best_key = str(k)
		var parts := best_key.split(",")
		nodes[id] = {
			"id": id,
			"type": "waypoint",
			"pos": geo_to_px(float(parts[1]), float(parts[0])),
			"pois": PackedStringArray(),
		}

	for e in edges:
		var line2: PackedVector2Array = e.get("pts", PackedVector2Array())
		if line2.size() < 2:
			line2 = PackedVector2Array([nodes[e["from"]]["pos"], nodes[e["to"]]["pos"]])
		# the votes pick one position per id, so pin the ends to it
		line2[0] = nodes[e["from"]]["pos"]
		line2[line2.size() - 1] = nodes[e["to"]]["pos"]
		paths.append({
			"id": e["id"],
			"from": e["from"],
			"to": e["to"],
			"dist": e["dist"],
			"pts": line2,
		})


func _same_point(a: Array, b: Array) -> bool:
	# exported rings can be a few centimetres short of closing
	return absf(float(a[0]) - float(b[0])) < 1e-5 and absf(float(a[1]) - float(b[1])) < 1e-5


func _polygon_area(pts: PackedVector2Array) -> float:
	var a := 0.0
	var n := pts.size()
	for i in n:
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		a += p0.x * p1.y - p1.x * p0.y
	return absf(a) * 0.5


## The display name is the first real key of the properties object.
func _feature_name(props: Dictionary) -> String:
	for k in props.keys():
		var key := str(k).strip_edges()
		if key == "" or key == "Campus" or key == "fill-opacity" or key == "name":
			continue
		return key
	return str(props.get("name", "")).strip_edges()


func _feature_code(props: Dictionary) -> String:
	for k in props.keys():
		var key := str(k).strip_edges()
		if key == "" or key == "Campus" or key == "fill-opacity" or key == "name":
			continue
		return str(props[k]).strip_edges()
	return ""


func _is_gate_name(nm: String) -> bool:
	var l := nm.to_lower()
	return l.contains("entrance") or l.contains("gate")


## No office table: every building the database lists becomes a destination,
## under exactly the name stored there, pinned at its footprint centroid (or its
## own pin when it sits on no footprint) and routed to the nearest walkway node.
## Room names from the floor layout are searchable aliases.
func _offices_from_buildings() -> void:
	var places: Array = []
	for b in buildings:
		var nm := str(b.get("name", "")).strip_edges()
		if nm != "":
			places.append({"name": nm, "pos": b["center"], "info": b.get("info", {}),
				"sid": str(b.get("sid", "")), "area": _polygon_area(b["pts"]),
				"doors": b.get("entrance_nodes", PackedStringArray())})
	for p in extra_places:
		places.append({"name": p["name"], "pos": p["pos"], "info": p["info"], "sid": "", "area": 0.0,
			"doors": p.get("entrance_nodes", PackedStringArray())})
	var reach := 40.0 / metres_per_pixel()
	for p in places:
		var doors: PackedStringArray = p["doors"]
		# entrances set in the admin win; otherwise the closest walkway node
		var node := doors[0] if not doors.is_empty() else nearest_node(p["pos"], reach)
		if node == "":
			continue
		var info: Dictionary = p["info"]
		var rec := {
			"id": str(info.get("app_id", "")) if str(info.get("app_id", "")) != "" else str(p["sid"]),
			"name": p["name"],
			"node": node,
			"pos": p["pos"],
			"type": "building",
			"area": p["area"],
			"info": info,
			"alt": room_names(info),
			"entrances": Array(doors),
		}
		offices.append(rec)
		for key in (Array(doors) if not doors.is_empty() else [node]):
			if office_by_node.has(key):
				office_by_node[key]["names"].append(p["name"])
			else:
				office_by_node[key] = {"primary": rec, "names": [p["name"]]}
	offices.sort_custom(func(a, b): return str(a["name"]) < str(b["name"]))


## Nearest point on any current walkway to `p`: {q, from, to, d, path, seg}
## ({} when none). Every segment is tested, so a bent walkway is not reduced to
## the straight line between its ends.
func _snap_to_walkway(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	for i in paths.size():
		var w: Dictionary = paths[i]
		if w.get("entrance", false):
			continue  # door links are not walkways the admin can start from
		var pp: PackedVector2Array = w["pts"]
		for s in range(1, pp.size()):
			var q := Geometry2D.get_closest_point_to_segment(p, pp[s - 1], pp[s])
			var d := q.distance_to(p)
			if best.is_empty() or d < float(best["d"]):
				best = {"q": q, "from": str(w["from"]), "to": str(w["to"]), "d": d,
					"path": i, "seg": s - 1}
	return best


## Adds node `id` at the snapped point and splits that walkway in two there, so
## the junction is a T and not a triangle with a zero-length side.
func _join_walkway(id: String, snap: Dictionary, type: String) -> void:
	var q: Vector2 = snap["q"]
	nodes[id] = {"id": id, "type": type, "pos": q, "pois": PackedStringArray()}
	var idx := int(snap.get("path", -1))
	if idx >= 0 and idx < paths.size():
		_split_path(idx, id, int(snap.get("seg", 0)), q)
		return
	for end in [snap["from"], snap["to"]]:
		var ep: Vector2 = nodes[end]["pos"]
		paths.append({"id": "%s_%s" % [id, end], "from": id, "to": end,
			"dist": q.distance_to(ep) * metres_per_pixel(), "pts": PackedVector2Array([q, ep])})


## Replaces path `idx` with `from -> id` and `id -> to`, carrying the polyline
## and splitting the stated length in proportion so totals stay unchanged.
func _split_path(idx: int, id: String, seg: int, q: Vector2) -> void:
	var w: Dictionary = paths[idx]
	var pp: PackedVector2Array = w["pts"]
	seg = clampi(seg, 0, pp.size() - 2)
	var left := PackedVector2Array()
	for i in range(0, seg + 1):
		left.append(pp[i])
	left.append(q)
	var right := PackedVector2Array([q])
	for i in range(seg + 1, pp.size()):
		right.append(pp[i])

	var total_px := _polyline_px(pp)
	var left_px := _polyline_px(left)
	var frac := clampf(left_px / maxf(total_px, 0.0001), 0.0, 1.0)
	var stated := float(w.get("dist", 0.0))
	if stated <= 0.0:
		stated = total_px * metres_per_pixel()
	var a := str(w["from"])
	var b := str(w["to"])
	paths.remove_at(idx)
	paths.append(_split_piece(w, a, id, left, stated * frac))
	paths.append(_split_piece(w, id, b, right, stated * (1.0 - frac)))


func _split_piece(src: Dictionary, from_id: String, to_id: String,
		pts: PackedVector2Array, dist: float) -> Dictionary:
	var out := {
		"id": "%s_%s" % [from_id, to_id],
		"from": from_id,
		"to": to_id,
		"dist": maxf(dist, 0.0),
		"pts": pts,
	}
	for key in ["admin", "entrance"]:
		if src.has(key):
			out[key] = src[key]
	return out


func _polyline_px(pts: PackedVector2Array) -> float:
	var total := 0.0
	for i in range(1, pts.size()):
		total += pts[i - 1].distance_to(pts[i])
	return total


## Collapses vertices that describe the same spot and drops the slivers and
## duplicate links that creates. Admin-path joins used to leave a node 3 cm from
## the walkway it joined, which drew as a doubled line with a blob on it.
func _dedupe_nodes() -> void:
	var tol := 0.5 / metres_per_pixel()
	var ids: Array = nodes.keys()
	var parent := {}
	for id in ids:
		parent[id] = id

	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := str(ids[i])
			var b := str(ids[j])
			if _find_root(parent, a) == _find_root(parent, b):
				continue
			var d: float = (nodes[a]["pos"] as Vector2).distance_to(nodes[b]["pos"])
			if d <= tol:
				_union(parent, a, b)

	# canonical id per group: a real walkway vertex beats a path end, which
	# beats a door-side point; ties go to the lexicographically smaller id
	var canonical := {}
	for id in ids:
		var root := _find_root(parent, str(id))
		if not canonical.has(root):
			canonical[root] = str(id)
			continue
		var cur := str(canonical[root])
		var cand := str(id)
		if _node_rank(cand) < _node_rank(cur):
			canonical[root] = cand
		elif _node_rank(cand) == _node_rank(cur) and cand < cur:
			canonical[root] = cand

	var id_remap := {}
	for id in ids:
		id_remap[str(id)] = canonical[_find_root(parent, str(id))]

	var merged := {}
	for id in ids:
		var keep := str(id_remap[str(id)])
		if keep != str(id):
			merged[str(id)] = keep
	for id in merged:
		nodes.erase(id)
	if not merged.is_empty():
		print("[campus] merged %d coincident vertices" % merged.size())

	# rewrite path endpoints, then drop self-loops and duplicate/sliver links
	var kept: Array[Dictionary] = []
	var seen := {}
	for p in paths:
		var a2 := str(id_remap.get(str(p["from"]), str(p["from"])))
		var b2 := str(id_remap.get(str(p["to"]), str(p["to"])))
		if a2 == b2:
			continue
		var mpp := metres_per_pixel()
		var plen := _polyline_px(p["pts"]) * mpp
		if plen < 0.25:
			continue
		var key := (a2 + "|" + b2) if a2 < b2 else (b2 + "|" + a2)
		if seen.has(key):
			# keep a door stub over the plain link it duplicates
			var prev_idx: int = int(seen[key])
			if bool(p.get("entrance", false)) and not bool(kept[prev_idx].get("entrance", false)):
				kept[prev_idx] = p
				kept[prev_idx]["from"] = a2
				kept[prev_idx]["to"] = b2
			continue
		p["from"] = a2
		p["to"] = b2
		seen[key] = kept.size()
		kept.append(p)
	paths = kept

	# door-node references must follow the merge
	for b in buildings:
		if b.has("entrance_nodes"):
			b["entrance_nodes"] = _remap_ids(b["entrance_nodes"], id_remap)
	for p in extra_places:
		if p.has("entrance_nodes"):
			p["entrance_nodes"] = _remap_ids(p["entrance_nodes"], id_remap)
	var labels := {}
	for id in node_labels:
		labels[str(id_remap.get(str(id), str(id)))] = node_labels[id]
	node_labels = labels


func _remap_ids(list: Variant, id_remap: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	for id in list:
		var v := str(id_remap.get(str(id), str(id)))
		if not out.has(v):
			out.append(v)
	return out


func _node_rank(id: String) -> int:
	if id.begins_with("ENT"):
		return 2
	if id.begins_with("PATH"):
		return 1
	return 0


func _find_root(parent: Dictionary, id: String) -> String:
	var cur := id
	while str(parent.get(cur, cur)) != cur:
		cur = str(parent[cur])
	return cur


func _union(parent: Dictionary, a: String, b: String) -> void:
	var ra := _find_root(parent, a)
	var rb := _find_root(parent, b)
	if ra == rb:
		return
	parent[ra] = rb


## Pathways from the web admin, in creation order (a later one may start on an
## earlier one, as the admin allows). A joins the nearest walkway; B joins one
## too when it was placed on it (within 1.5 m), otherwise it is a path end.
func _add_admin_paths() -> void:
	var join_px := 1.5 / metres_per_pixel()
	var n := 0
	for p in admin_paths:
		if typeof(p) != TYPE_DICTIONARY or typeof(p.get("a")) != TYPE_ARRAY or typeof(p.get("b")) != TYPE_ARRAY:
			continue
		var a_ll: Array = p["a"]
		var b_ll: Array = p["b"]
		if a_ll.size() < 2 or b_ll.size() < 2:
			continue
		var a_px := geo_to_px(float(a_ll[0]), float(a_ll[1]))
		var a_snap := _snap_to_walkway(a_px)
		var b_px := geo_to_px(float(b_ll[0]), float(b_ll[1]))
		n += 1
		var a_id := "PATH%d_A" % n
		var b_id := "PATH%d_B" % n
		if not a_snap.is_empty() and float(a_snap["d"]) <= join_px:
			_join_walkway(a_id, a_snap, "waypoint")
		else:
			nodes[a_id] = {"id": a_id, "type": "waypoint", "pos": a_px, "pois": PackedStringArray()}
		# Re-snap B after A's split because _join_walkway removes/appends in `paths`.
		var b_snap := _snap_to_walkway(b_px)
		if not b_snap.is_empty() and float(b_snap["d"]) <= join_px:
			_join_walkway(b_id, b_snap, "waypoint")
		else:
			nodes[b_id] = {"id": b_id, "type": "waypoint", "pos": b_px, "pois": PackedStringArray()}
		var qa: Vector2 = nodes[a_id]["pos"]
		var qb: Vector2 = nodes[b_id]["pos"]
		paths.append({"id": "%s_walk" % a_id, "from": a_id, "to": b_id,
			"dist": qa.distance_to(qb) * metres_per_pixel(), "pts": PackedVector2Array([qa, qb]),
			"admin": true})


## Entrances drawn in the web admin: each is a walkway point A and a door B on
## the building. A is snapped onto the nearest walkway here (so it lands on the
## app's own network), that walkway is joined at A, and a new path runs A -> B.
## The door nodes are stored on the building as "entrance_nodes".
func _add_entrances() -> void:
	var places: Array = []
	for b in buildings:
		places.append(b)
	for p in extra_places:
		places.append(p)
	var mpp := metres_per_pixel()
	var serial := 0
	for place in places:
		var info: Dictionary = place.get("info", {})
		var list: Variant = info.get("entrances", [])
		if typeof(list) != TYPE_ARRAY or list.is_empty() or str(place.get("name", "")) == "":
			continue
		var doors := PackedStringArray()
		for e in list:
			if typeof(e) != TYPE_DICTIONARY or typeof(e.get("a")) != TYPE_ARRAY or typeof(e.get("b")) != TYPE_ARRAY:
				continue
			var a_ll: Array = e["a"]
			var b_ll: Array = e["b"]
			if a_ll.size() < 2 or b_ll.size() < 2:
				continue
			var door := geo_to_px(float(b_ll[0]), float(b_ll[1]))
			var best := _snap_to_walkway(geo_to_px(float(a_ll[0]), float(a_ll[1])))
			if best.is_empty():
				continue
			serial += 1
			var a_id := "ENT%d_A" % serial
			var b_id := "ENT%d_B" % serial
			var q: Vector2 = best["q"]
			_join_walkway(a_id, best, "waypoint")
			nodes[b_id] = {"id": b_id, "type": "entrance", "pos": door, "pois": PackedStringArray()}
			paths.append({"id": "%s_door" % a_id, "from": a_id, "to": b_id,
				"dist": q.distance_to(door) * mpp, "pts": PackedVector2Array([q, door]), "entrance": true})
			doors.append(b_id)
		if not doors.is_empty():
			place["entrance_nodes"] = doors


## The entrance (door node) with the shortest walk from `from_id`; the first one
## when none is reachable.
func nearest_entrance(from_id: String, doors: Array) -> String:
	var best := str(doors[0])
	var best_len := INF
	for d in doors:
		var ids := shortest_path(from_id, str(d))
		if ids.is_empty():
			continue
		var l := path_length(ids)
		if l < best_len:
			best_len = l
			best = str(d)
	return best


## Non-empty room names from a registry floor layout (layout[floor][room]).
static func room_names(info: Dictionary) -> Array:
	var out: Array = []
	var grid: Variant = info.get("layout")
	if typeof(grid) != TYPE_ARRAY:
		return out
	for floor_rooms in grid:
		if typeof(floor_rooms) != TYPE_ARRAY:
			continue
		for r in floor_rooms:
			var s := str(r).strip_edges()
			if s != "" and not out.has(s):
				out.append(s)
	return out


## "3 floors · 4 rooms per floor" from registry info; "" when not filled in.
static func building_summary(info: Dictionary) -> String:
	var parts: PackedStringArray = []
	var cat := str(info.get("category", "")).strip_edges()
	if cat != "":
		parts.append(cat)
	var f: Variant = info.get("floors")
	var r: Variant = info.get("rooms")
	if f != null and int(f) > 0:
		parts.append("%d floor%s" % [int(f), "" if int(f) == 1 else "s"])
	if r != null and int(r) > 0:
		parts.append("%d room%s per floor" % [int(r), "" if int(r) == 1 else "s"])
	return " · ".join(parts)


## Returns floor rows ordered bottom-to-top (index 0 = Floor 1, index N-1 = top floor).
## Each entry: {floor: int, cells: Array[{room: String, span: int, empty: bool}]}.
## Adjacent identical non-empty room names on the same floor coalesce into a wider cell.
static func build_floor_rows(info: Dictionary) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	var grid: Variant = info.get("layout")
	if typeof(grid) == TYPE_ARRAY and not (grid as Array).is_empty():
		var floor_no := 0
		for floor_rooms in grid:
			floor_no += 1
			if typeof(floor_rooms) != TYPE_ARRAY:
				continue
			var cells: Array[Dictionary] = []
			for r in floor_rooms:
				var s := str(r).strip_edges()
				if s == "":
					cells.append({"room": "", "span": 1, "empty": true})
				elif not cells.is_empty() and not bool(cells[-1]["empty"]) and str(cells[-1]["room"]) == s:
					cells[-1]["span"] = int(cells[-1]["span"]) + 1
				else:
					cells.append({"room": s, "span": 1, "empty": false})
			if not cells.is_empty():
				rows.append({"floor": floor_no, "cells": cells})
		if not rows.is_empty():
			return rows

	var num_floors := int(info.get("floors", 0)) if info.get("floors") != null else 0
	var num_rooms := int(info.get("rooms", 0)) if info.get("rooms") != null else 0
	if num_floors > 0 and num_rooms > 0:
		var counter := 1
		for f_idx in range(1, num_floors + 1):
			var cells: Array[Dictionary] = []
			for _r_idx in range(num_rooms):
				cells.append({"room": str(counter), "span": 1, "empty": false})
				counter += 1
			rows.append({"floor": f_idx, "cells": cells})
	return rows


## Returns all unique non-empty rooms per floor as [{floor: int, room: String}].
static func rooms_with_floors(info: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for row in build_floor_rows(info):
		var floor_no := int(row["floor"])
		var seen: Dictionary = {}
		for cell in row["cells"]:
			if bool(cell.get("empty", false)):
				continue
			var s := str(cell.get("room", "")).strip_edges()
			if s != "" and not seen.has(s):
				seen[s] = true
				out.append({"floor": floor_no, "room": s})
	return out


static func _strip_room_prefix(s: String) -> String:
	var low := s.strip_edges().to_lower()
	for pfx in ["room ", "rm. ", "rm "]:
		if low.begins_with(pfx):
			return low.substr(pfx.length()).strip_edges()
	return low


## Finds which floor a room is on inside a building's registry layout.
## Returns {floor: int, room: String} or {} when no match is found.
static func find_room_floor(info: Dictionary, room_query: String) -> Dictionary:
	var q := room_query.strip_edges().to_lower()
	if q == "":
		return {}
	var rooms := rooms_with_floors(info)
	if rooms.is_empty():
		return {}
	var q_stripped := _strip_room_prefix(q)
	# 1. Exact match (with or without "Room " / "Rm " prefix)
	for item in rooms:
		var rn := str(item["room"]).to_lower()
		if rn == q or (q_stripped != "" and _strip_room_prefix(rn) == q_stripped):
			return item
	# 2. Prefix / substring match only for non-numeric queries >= 2 chars
	if not q_stripped.is_valid_int() and q_stripped.length() >= 2:
		for item in rooms:
			var rn := str(item["room"]).to_lower()
			if rn.begins_with(q) or _strip_room_prefix(rn).begins_with(q_stripped):
				return item
		for item in rooms:
			var rn := str(item["room"]).to_lower()
			if rn.contains(q) or _strip_room_prefix(rn).contains(q_stripped):
				return item
	return {}


static func format_floor_ordinal(floor_no: int) -> String:
	if floor_no <= 0:
		return ""
	var mod100 := floor_no % 100
	if mod100 >= 11 and mod100 <= 13:
		return "%dth Floor" % floor_no
	match floor_no % 10:
		1: return "%dst Floor" % floor_no
		2: return "%dnd Floor" % floor_no
		3: return "%drd Floor" % floor_no
		_: return "%dth Floor" % floor_no


const _SECTION_SUFFIXES := [
	"building", "buildings", "bldg", "bldg.",
	"classroom", "classrooms", "room", "rooms",
	"annex", "wing",
]


static func section_key_for_name(raw_name: String) -> String:
	var tokens := Array(raw_name.strip_edges().split(" ", false))
	while tokens.size() > 1:
		var last := str(tokens[-1]).to_lower()
		if last.is_valid_int() or _SECTION_SUFFIXES.has(last):
			tokens.pop_back()
		else:
			break
	return " ".join(PackedStringArray(tokens))


static func _min_room_number(info: Dictionary) -> int:
	var best := 999999
	for item in rooms_with_floors(info):
		var s := _strip_room_prefix(str(item.get("room", "")))
		if s.is_valid_int():
			best = mini(best, int(s))
	return best


static func room_range_subtitle(info: Dictionary) -> String:
	var nums: Array[int] = []
	var labels: Array[String] = []
	for item in rooms_with_floors(info):
		var raw := str(item.get("room", "")).strip_edges()
		if raw == "":
			continue
		var s := _strip_room_prefix(raw)
		if s.is_valid_int():
			nums.append(int(s))
		else:
			labels.append(raw)
	if nums.size() >= 2:
		nums.sort()
		return "Rooms %d–%d" % [nums[0], nums[-1]]
	if nums.size() == 1:
		return "Room %d" % nums[0]
	if not labels.is_empty():
		var head: Array[String] = []
		for i in mini(2, labels.size()):
			head.append(labels[i])
		return ", ".join(PackedStringArray(head))
	return ""


func section_offices_for(office: Dictionary) -> Array[Dictionary]:
	var key := section_key_for_name(str(office.get("name", ""))).to_lower()
	if key == "":
		return [office]
	var grouped := _collect_section_offices(key)
	if grouped.size() < 2:
		return [office]
	return grouped


func section_offices_by_key(section_name: String) -> Array[Dictionary]:
	var key := section_key_for_name(section_name).to_lower()
	if key == "":
		return []
	return _collect_section_offices(key)


func _collect_section_offices(key_lower: String) -> Array[Dictionary]:
	var matched: Array[Dictionary] = []
	var seen: Dictionary = {}
	for o in offices:
		var nm := str(o.get("name", "")).strip_edges()
		if section_key_for_name(nm).to_lower() != key_lower:
			continue
		var info: Dictionary = o.get("info", {}) if o.get("info") is Dictionary else {}
		if build_floor_rows(info).is_empty():
			continue
		var dedup_key := nm.to_lower() + "|" + JSON.stringify(info.get("layout", []))
		if seen.has(dedup_key):
			continue
		seen[dedup_key] = true
		matched.append(o)
	matched.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ma := _min_room_number(a.get("info", {}) if a.get("info") is Dictionary else {})
		var mb := _min_room_number(b.get("info", {}) if b.get("info") is Dictionary else {})
		if ma != mb:
			return ma < mb
		var na := str(a.get("name", ""))
		var nb := str(b.get("name", ""))
		if na != nb:
			return na < nb
		return str(a.get("id", "")) < str(b.get("id", "")))
	return matched


## Named non-footprint features ("Main Entrance" and friends) name the nearest
## bare waypoint, so the sheet can say where a walk starts.
func _name_nodes_from_landmarks() -> void:
	node_labels.clear()
	var reach := 12.0 / metres_per_pixel()
	for lm in landmarks:
		var id := nearest_node(lm["pos"], reach)
		if id == "" or node_labels.has(id) or office_by_node.has(id):
			continue
		node_labels[id] = str(lm["name"])


## Admin registry JSON -> building_names.json overlay text; "" when the reply
## is not a registry (so a broken response never wipes the cached names).
static func names_overlay_from_registry(json: String) -> String:
	var doc: Variant = JSON.parse_string(json)
	if typeof(doc) != TYPE_DICTIONARY or typeof(doc.get("buildings")) != TYPE_ARRAY:
		return ""
	var list: Array = []
	for b in doc["buildings"]:
		if typeof(b) != TYPE_DICTIONARY or not bool(b.get("is_active", true)):
			continue
		var nm := str(b.get("name", "")).strip_edges()
		if nm == "":
			continue
		var entry := {
			"name": nm,
			"info": {
				"app_id": str(b.get("app_id", "")),
				"category": str(b.get("category", "")),
				"floors": b.get("floors"),
				"rooms": b.get("rooms"),
				"layout": b.get("layout"),
				"entrances": b.get("entrances", []),
			},
		}
		# the pin the admin dropped on the map is the source of truth; the code is a fallback
		if b.get("lat") != null and b.get("lng") != null:
			entry["at"] = [float(b["lng"]), float(b["lat"])]
		var bcode := str(b.get("code", "")).strip_edges()
		if bcode != "":
			entry["code"] = bcode
		if entry.has("at") or entry.has("code"):
			list.append(entry)
	var walks: Array = []
	for p in doc.get("paths", []):
		if typeof(p) == TYPE_DICTIONARY and bool(p.get("is_active", true)) \
				and typeof(p.get("a")) == TYPE_ARRAY and typeof(p.get("b")) == TYPE_ARRAY:
			walks.append({"id": int(p.get("id", 0)), "name": str(p.get("name", "")), "a": p["a"], "b": p["b"]})
	var base_walks: Array = []
	for bp in doc.get("base_paths", []):
		if typeof(bp) == TYPE_DICTIONARY and typeof(bp.get("a")) == TYPE_ARRAY and typeof(bp.get("b")) == TYPE_ARRAY:
			base_walks.append({"a": bp["a"], "b": bp["b"]})
	var base_bldgs: Array = []
	for bb in doc.get("base_buildings", []):
		if typeof(bb) == TYPE_DICTIONARY and typeof(bb.get("pts")) == TYPE_ARRAY:
			base_bldgs.append({
				"sid": str(bb.get("sid", "")),
				"code": str(bb.get("code", "")),
				"name": str(bb.get("name", "")),
				"pts": bb["pts"],
			})
	return JSON.stringify({"buildings": list, "paths": walks, "base_paths": base_walks, "base_buildings": base_bldgs}, "  ")


## Hand-made names from the printed campus map (`data/building_names.json`).
## Entries match a footprint by `at` ([lng, lat]: the footprint containing it,
## else the nearest centroid within `radius` metres), then by `code` (export
## shortcode), then by `id`.
func _apply_name_overlay(dir: String) -> void:
	# names synced from the web admin (main.gd) win over the bundled file
	var p := NAMES_CACHE
	if not FileAccess.file_exists(p):
		p = dir + "/building_names.json"
	if not FileAccess.file_exists(p):
		return
	var doc: Variant = _read_json(p)
	if typeof(doc) != TYPE_DICTIONARY:
		return
	var walks: Variant = doc.get("paths", [])
	if typeof(walks) == TYPE_ARRAY:
		admin_paths = walks
	var base_walks: Variant = doc.get("base_paths", [])
	if typeof(base_walks) == TYPE_ARRAY:
		base_paths_override = base_walks
	var base_bldgs: Variant = doc.get("base_buildings", [])
	if typeof(base_bldgs) == TYPE_ARRAY and not (base_bldgs as Array).is_empty():
		var rebuilt: Array[Dictionary] = []
		var next_id := 1
		for bb in base_bldgs:
			if typeof(bb) != TYPE_DICTIONARY or typeof(bb.get("pts")) != TYPE_ARRAY:
				continue
			var pts := PackedVector2Array()
			for ll in bb["pts"]:
				if typeof(ll) == TYPE_ARRAY and (ll as Array).size() >= 2:
					pts.append(geo_to_px(float(ll[0]), float(ll[1])))
			while pts.size() >= 4 and pts[0].distance_to(pts[pts.size() - 1]) < 2.0:
				pts.remove_at(pts.size() - 1)
			if pts.size() < 3:
				continue
			rebuilt.append({
				"id": next_id,
				"code": str(bb.get("code", "")),
				"name": str(bb.get("name", "")),
				"area_m2": _polygon_area(pts) * pow(metres_per_pixel(), 2.0),
				"is_new": false,
				"pts": pts,
				"center": _polygon_center(pts),
			})
			next_id += 1
		if not rebuilt.is_empty():
			buildings = rebuilt
	var list: Variant = doc.get("buildings", [])
	if typeof(list) != TYPE_ARRAY:
		return
	for e in list:
		if typeof(e) != TYPE_DICTIONARY:
			continue
		var nm := str(e.get("name", "")).strip_edges()
		if nm == "":
			continue
		# `codes` renames every footprint sharing one of those shortcodes
		if e.has("codes"):
			var want_codes: Array = e["codes"]
			var hit := 0
			for b in buildings:
				var bc := str(b.get("code", "")).strip_edges().to_lower()
				for wc in want_codes:
					if bc == str(wc).strip_edges().to_lower():
						b["name"] = nm
						hit += 1
						break
			named_by_overlay_count += hit
			continue
		var target: Dictionary = {}
		if e.has("at"):
			var at: Array = e["at"]
			if at.size() >= 2:
				var want := geo_to_px(float(at[1]), float(at[0]))
				for b in buildings:
					if Geometry2D.is_point_in_polygon(want, b["pts"]):
						target = b
						break
				if target.is_empty():
					var best_d := float(e.get("radius", 15.0)) / metres_per_pixel()
					for b in buildings:
						var d: float = (b["center"] as Vector2).distance_to(want)
						if d <= best_d:
							best_d = d
							target = b
		if target.is_empty() and e.has("code"):
			var code := str(e["code"]).strip_edges().to_lower()
			for b in buildings:
				if str(b.get("code", "")).strip_edges().to_lower() == code:
					target = b
					break
		if target.is_empty() and e.has("id"):
			for b in buildings:
				if int(b["id"]) == int(e["id"]):
					target = b
					break
		if target.is_empty():
			# the database still lists it: keep it as a pin at its own spot
			if e.has("at") and (e["at"] as Array).size() >= 2:
				extra_places.append({
					"name": nm,
					"pos": geo_to_px(float(e["at"][1]), float(e["at"][0])),
					"info": e.get("info", {}),
				})
			continue
		target["name"] = nm
		target["info"] = e.get("info", {})
		# a footprint found by its pin keeps its own map code
		if e.has("code") and not e.has("at"):
			target["code"] = str(e["code"])
		named_by_overlay_count += 1


## A footprint shows the database name; one the database does not list stays
## blank (its map-export id would not match anything in the admin).
func _finalize_labels() -> void:
	for b in buildings:
		b["label"] = str(b.get("name", "")).strip_edges()
		if not b.has("sid"):
			b["sid"] = "B%d" % int(b["id"])


## Tags every footprint with a surface class. Anything unlisted is "solid", so a
## footprint added to the map later is an obstacle until somebody says otherwise.
func _apply_surfaces(dir: String) -> void:
	for b in buildings:
		b["surface"] = "solid"
	var path := dir + "/" + SURFACES_FILE
	if not FileAccess.file_exists(path):
		return
	var doc: Variant = _read_json(path)
	if typeof(doc) != TYPE_DICTIONARY:
		return
	var table: Variant = doc.get("_surfaces", {})
	if typeof(table) != TYPE_DICTIONARY:
		return
	for cls in table:
		if str(cls) == "solid" or typeof(table[cls]) != TYPE_ARRAY:
			continue
		for c in table[cls]:
			var want := str(c).strip_edges().to_lower()
			for b in buildings:
				if str(b.get("code", "")).strip_edges().to_lower() == want:
					b["surface"] = str(cls)


## True when a wall stands in the way: only solid and restricted footprints
## block. Covered courts and open ground are roofs and dirt, not barriers.
func is_walkable(b: Dictionary) -> bool:
	var s := str(b.get("surface", "solid"))
	return s != "solid" and s != "restricted"


## True when the polyline runs through a footprint nobody may walk through.
func edge_blocked(pts: PackedVector2Array) -> bool:
	for b in buildings:
		if is_walkable(b):
			continue
		if _polyline_hits_polygon(pts, b["pts"]):
			return true
	return false


func _polyline_hits_polygon(pts: PackedVector2Array, poly: PackedVector2Array) -> bool:
	if pts.size() < 2 or poly.size() < 3:
		return false
	for i in range(1, pts.size()):
		if _segment_hits_polygon(pts[i - 1], pts[i], poly):
			return true
	return false


func _segment_hits_polygon(a: Vector2, b: Vector2, poly: PackedVector2Array) -> bool:
	if Geometry2D.is_point_in_polygon(a, poly) or Geometry2D.is_point_in_polygon(b, poly):
		return true
	for i in poly.size():
		var c := poly[i]
		var d := poly[(i + 1) % poly.size()]
		if Geometry2D.segment_intersects_segment(a, b, c, d) != null:
			return true
	return false


## True when the polyline runs through a footprint marked "restricted". Those
## are never routed through, not even as a last resort.
func edge_restricted(pts: PackedVector2Array) -> bool:
	for b in buildings:
		if str(b.get("surface", "solid")) != "restricted":
			continue
		if _polyline_hits_polygon(pts, b["pts"]):
			return true
	return false


## Smallest footprint dictionary containing `p`, or an empty Dictionary when `p`
## is outside every mapped footprint.
func smallest_footprint_at(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_area := INF
	for b in buildings:
		var poly: PackedVector2Array = b["pts"]
		if poly.size() < 3 or not Geometry2D.is_point_in_polygon(p, poly):
			continue
		var a := _polygon_area(poly)
		if a < best_area:
			best_area = a
			best = b
	return best


## False when `p` lies inside a solid or restricted footprint (a wall GPS has
## pushed the walker into). The smallest containing footprint decides, so a
## shed standing in the field still counts as a building.
func walkable_at(p: Vector2) -> bool:
	var best := smallest_footprint_at(p)
	return best.is_empty() or is_walkable(best)


## The footprint (any surface) that contains `p`, or an empty array.
func footprint_at(p: Vector2) -> PackedVector2Array:
	for b in buildings:
		var poly: PackedVector2Array = b["pts"]
		if poly.size() >= 3 and Geometry2D.is_point_in_polygon(p, poly):
			return poly
	return PackedVector2Array()


## Smallest distance (px) between the segment a-b and any solid wall; 0 when
## the segment touches or crosses one.
func _segment_clearance_px(a: Vector2, b: Vector2) -> float:
	var best := INF
	for bld in buildings:
		if is_walkable(bld):
			continue
		var poly: PackedVector2Array = bld["pts"]
		if _segment_hits_polygon(a, b, poly):
			return 0.0
		for k in poly.size():
			var pair := Geometry2D.get_closest_points_between_segments(
				a, b, poly[k], poly[(k + 1) % poly.size()])
			best = minf(best, pair[0].distance_to(pair[1]))
	return best


func _ensure_wall_rects() -> void:
	if _wall_rects.size() == buildings.size():
		return
	_wall_rects.clear()
	for b in buildings:
		var poly: PackedVector2Array = b["pts"]
		var r := Rect2(poly[0], Vector2.ZERO) if poly.size() > 0 else Rect2()
		for q in poly:
			r = r.expand(q)
		_wall_rects.append(r)


## Distance (px) from `p` to the nearest solid wall within `reach` px, and the
## closest wall point: {d, q}. Footprints whose index is in `skip` are ignored.
## d is 0 when `p` is inside a wall, INF when no wall is within reach.
func _wall_hit(p: Vector2, reach: float, skip: Dictionary) -> Dictionary:
	_ensure_wall_rects()
	var best := {"d": INF, "q": p}
	for i in buildings.size():
		if skip.has(i) or is_walkable(buildings[i]):
			continue
		var r: Rect2 = _wall_rects[i]
		if not r.grow(reach).has_point(p):
			continue
		var poly: PackedVector2Array = buildings[i]["pts"]
		if Geometry2D.is_point_in_polygon(p, poly):
			return {"d": 0.0, "q": p}
		for k in poly.size():
			var q := Geometry2D.get_closest_point_to_segment(p, poly[k], poly[(k + 1) % poly.size()])
			var d := q.distance_to(p)
			if d < float(best["d"]):
				best = {"d": d, "q": q}
	return best


## Moves the route line off the walls it hugs so it runs along the middle of the
## walkway instead of along a building's edge.
##
## Every point closer than WALL_CLEARANCE_M to a solid footprint is pushed
## straight away from that wall until it has the clearance, or until it reaches
## the middle of the gap when another wall is close on the other side (a
## corridor between two buildings). A push never moves a point into a wall.
##
## The first and last points stay where they are (the walker and the door), and
## the push fades in over the first and last couple of metres so the line still
## meets them. The destination's own footprint is ignored, because the door
## stub is meant to touch it.
func centre_route(pts: PackedVector2Array, keep_out_of: PackedVector2Array = PackedVector2Array()) -> PackedVector2Array:
	if pts.size() < 2 or buildings.is_empty():
		return pts
	var mpp := metres_per_pixel()
	var clear_px := WALL_CLEARANCE_M / mpp
	var step_px := CENTRE_STEP_M / mpp
	var fade_px := 2.0 * clear_px

	var skip := {}
	for i in buildings.size():
		if keep_out_of.size() >= 3 and buildings[i]["pts"] == keep_out_of:
			skip[i] = true

	# densify, remembering the arc length of each point
	var dense := PackedVector2Array([pts[0]])
	var arcs := PackedFloat32Array([0.0])
	var total := 0.0
	for i in range(1, pts.size()):
		var a := pts[i - 1]
		var b := pts[i]
		var seg := a.distance_to(b)
		var n := maxi(int(ceil(seg / step_px)), 1)
		for k in range(1, n + 1):
			dense.append(a.lerp(b, float(k) / float(n)))
			arcs.append(total + seg * float(k) / float(n))
		total += seg
	if total <= 0.0:
		return pts

	var out := PackedVector2Array()
	for i in dense.size():
		var edge_w := clampf(minf(arcs[i], total - arcs[i]) / fade_px, 0.0, 1.0)
		out.append(_push_off_wall(dense[i], clear_px, edge_w, skip))
	# the walker and the door are never moved or simplified away
	out[0] = pts[0]
	out[out.size() - 1] = pts[pts.size() - 1]
	return _simplify(out, CENTRE_SIMPLIFY_M / mpp)


## One point of centre_route(): returns `p` moved up to `clear_px * weight`
## straight away from the nearest wall, stopping early at the middle of a gap.
func _push_off_wall(p: Vector2, clear_px: float, weight: float, skip: Dictionary) -> Vector2:
	if weight <= 0.0:
		return p
	var hit := _wall_hit(p, clear_px * 2.0, skip)
	var d := float(hit["d"])
	if d >= clear_px or d <= 0.0:
		return p  # already clear, or inside a wall (leave the data's choice)
	var away: Vector2 = p - (hit["q"] as Vector2)
	if away.length() < 0.0001:
		return p
	away = away.normalized()
	var probe := 0.1 / metres_per_pixel()
	var want := (clear_px - d) * weight
	var best := p
	var best_d := d
	var t := probe
	while t <= want + 0.0001:
		var c := p + away * t
		var dc := float(_wall_hit(c, clear_px * 2.0, skip)["d"])
		if dc <= 0.0 or dc < best_d - probe * 0.5:
			break  # the wall on the other side is getting closer: middle passed
		if dc >= best_d:
			best = c
			best_d = dc
		if dc >= clear_px:
			break
		t += probe
	return best


## Douglas-Peucker: drops points within `tol` of the line through their
## neighbours (the densified straight runs), keeps every real bend.
func _simplify(pts: PackedVector2Array, tol: float) -> PackedVector2Array:
	if pts.size() < 3:
		return pts
	var keep := PackedByteArray()
	keep.resize(pts.size())
	keep.fill(0)
	keep[0] = 1
	keep[pts.size() - 1] = 1
	var stack: Array = [[0, pts.size() - 1]]
	while not stack.is_empty():
		var span: Array = stack.pop_back()
		var a: int = span[0]
		var b: int = span[1]
		if b - a < 2:
			continue
		var worst := -1
		var worst_d := -1.0
		for i in range(a + 1, b):
			var q := Geometry2D.get_closest_point_to_segment(pts[i], pts[a], pts[b])
			var dd := q.distance_to(pts[i])
			if dd > worst_d:
				worst_d = dd
				worst = i
		if worst_d > tol:
			keep[worst] = 1
			stack.append([a, worst])
			stack.append([worst, b])
	var out := PackedVector2Array()
	for i in pts.size():
		if keep[i] == 1:
			out.append(pts[i])
	return out



## Node the app should start from when nothing else is known.
func default_start_node() -> String:
	var main_gate := ""
	var front_other := ""
	var any_gate := ""
	for id in node_labels:
		var nm := str(node_labels[id]).to_lower()
		if nm.contains("front gate"):
			return str(id)
		if main_gate == "" and (nm.contains("main gate") or nm.contains("main entrance")):
			main_gate = str(id)
		elif front_other == "" and (nm.contains("entrance") or nm.contains("gate")) and not nm.contains("back"):
			front_other = str(id)
		elif any_gate == "" and (nm.contains("entrance") or nm.contains("gate")):
			any_gate = str(id)
	if main_gate != "":
		return main_gate
	if front_other != "":
		return front_other
	if any_gate != "":
		return any_gate
	if nodes.has("N_G1"):
		return "N_G1"
	var best := ""
	var best_d := -1
	for id in adj:
		if adj[id].size() > best_d:
			best_d = adj[id].size()
			best = str(id)
	return best


func _update_bounds() -> void:
	var r := Rect2(Vector2.ZERO, Vector2.ZERO)
	var have := false
	if campus_poly.size() > 2:
		r = Rect2(campus_poly[0], Vector2.ZERO)
		for p in campus_poly:
			r = r.expand(p)
		have = true
	else:
		for b in buildings:
			for p in b["pts"]:
				r = r.expand(p) if have else Rect2(p, Vector2.ZERO)
				have = true
		for id in nodes:
			var p: Vector2 = nodes[id]["pos"]
			r = r.expand(p) if have else Rect2(p, Vector2.ZERO)
			have = true
	if have:
		bounds = r


func _read_json(path: String) -> Variant:
	if not FileAccess.file_exists(path):
		return null
	var text := FileAccess.get_file_as_string(path)
	return JSON.parse_string(text)


## Optional map metadata: pixel size, metres per pixel and the geo transform.
func _load_config(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var cfg: Variant = _read_json(path)
	if typeof(cfg) != TYPE_DICTIONARY:
		error = "Invalid JSON in " + path
		return
	map_w = float(cfg.get("map_width", map_w))
	map_h = float(cfg.get("map_height", map_h))
	m_per_px = float(cfg.get("meters_per_pixel", m_per_px))
	attribution = str(cfg.get("attribution", attribution))
	var t: Variant = cfg.get("geo_to_pixel", null)
	if typeof(t) == TYPE_DICTIONARY:
		var xs: Array = t.get("x", [])
		var ys: Array = t.get("y", [])
		if xs.size() >= 3 and ys.size() >= 3:
			_gx = Vector3(float(xs[0]), float(xs[1]), float(xs[2]))
			_gy = Vector3(float(ys[0]), float(ys[1]), float(ys[2]))
			has_geo_transform = true


## Optional background image; the map pixel space then equals the image pixels.
## JPEG is preferred for a photographic base: the baked campus satellite picture is
## ~1.1 MB as .jpg and ~6.6 MB as .png, and 2D drawing never needs an alpha channel.
const IMAGE_NAMES := ["map.jpg", "map.jpeg", "map.png", "map.webp"]


func _load_image(dir: String) -> void:
	for name in IMAGE_NAMES:
		var path: String = dir + "/" + name
		# An exported build packs only the imported texture, not the source
		# picture, so ask the resource loader: FileAccess does not see
		# `map.jpg` on Android even though the texture is there.
		if not ResourceLoader.exists(path):
			continue
		var tex := load(path) as Texture2D
		if tex == null:
			continue
		map_texture = tex
		if map_w <= 0.0:
			map_w = float(tex.get_width())
		if map_h <= 0.0:
			map_h = float(tex.get_height())
		return


func _parse_features(geo: Dictionary) -> void:
	var feats: Array = geo.get("features", [])
	if not feats.is_empty() and not has_geo_transform:
		error = "campus_complete.geojson holds lat/lng data, but data/map_config.json has no geo_to_pixel transform"
		return
	var min_pt := Vector2(INF, INF)
	var max_pt := Vector2(-INF, -INF)
	for f in feats:
		if typeof(f) != TYPE_DICTIONARY:
			continue
		var g: Dictionary = f.get("geometry", {})
		var props: Dictionary = f.get("properties", {})
		var gtype: String = str(g.get("type", ""))
		var kind: String = str(props.get("kind", ""))
		if gtype == "Polygon":
			var rings: Array = g.get("coordinates", [])
			if rings.is_empty():
				continue
			var pts := _ring_to_px(rings[0])
			if pts.size() < 3:
				continue
			if kind == "campus":
				campus_poly = pts
			else:
				buildings.append({
					"id": int(props.get("id", 0)),
					"name": str(props.get("name", "")),
					"area_m2": float(props.get("area_m2", 0.0)),
					"is_new": bool(props.get("isNew", false)),
					"pts": pts,
					"center": _polygon_center(pts),
				})
		elif gtype == "LineString":
			var coords: Array = g.get("coordinates", [])
			var line := PackedVector2Array()
			for c in coords:
				line.append(geo_to_px(float(c[1]), float(c[0])))
			if line.size() < 2:
				continue
			paths.append({
				"id": str(props.get("id", "")),
				"from": str(props.get("from", "")),
				"to": str(props.get("to", "")),
				"dist": float(props.get("distance_m", 0.0)),
				"pts": line,
			})
			for p in line:
				min_pt = min_pt.min(p)
				max_pt = max_pt.max(p)
		elif gtype == "Point":
			var c: Array = g.get("coordinates", [])
			if c.size() < 2:
				continue
			var pos := geo_to_px(float(c[1]), float(c[0]))
			var id := str(props.get("id", ""))
			if id == "":
				continue
			var pois := PackedStringArray()
			for p in props.get("poi", []):
				pois.append(str(p))
			nodes[id] = {
				"id": id,
				"type": str(props.get("type", "")),
				"pos": pos,
				"pois": pois,
			}
	if campus_poly.size() > 2:
		var r := Rect2(campus_poly[0], Vector2.ZERO)
		for p in campus_poly:
			r = r.expand(p)
		bounds = r


func _ring_to_px(ring: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for c in ring:
		pts.append(geo_to_px(float(c[1]), float(c[0])))
	if pts.size() > 1 and pts[0].distance_to(pts[pts.size() - 1]) < 0.01:
		pts.remove_at(pts.size() - 1)
	return pts


func _polygon_center(pts: PackedVector2Array) -> Vector2:
	# Area centroid of a simple polygon (falls back to the mean of its points).
	var a := 0.0
	var c := Vector2.ZERO
	var n := pts.size()
	for i in n:
		var p0 := pts[i]
		var p1 := pts[(i + 1) % n]
		var cross := p0.x * p1.y - p1.x * p0.y
		a += cross
		c += (p0 + p1) * cross
	if absf(a) < 0.0001:
		var mean := Vector2.ZERO
		for p in pts:
			mean += p
		return mean / float(maxi(n, 1))
	a *= 0.5
	return c / (6.0 * a)


func _parse_offices(table: Dictionary) -> void:
	var list: Array = table.get("offices", [])
	for o in list:
		var node_id := str(o.get("node_id", ""))
		if not nodes.has(node_id):
			continue
		if not bool(o.get("is_active", true)):
			continue
		var rec := {
			"id": str(o.get("office_id", "")),
			"name": str(o.get("display_name", "Unnamed")),
			"node": node_id,
			"pos": nodes[node_id]["pos"],
			"type": str(nodes[node_id]["type"]),
			"alt": [],
		}
		if office_by_node.has(node_id):
			# several office records can share one node ("Male Comfort Room" and
			# "Male Comfort Room (CR)"): keep a single pin, remember the alias.
			office_by_node[node_id]["names"].append(rec["name"])
			var prim: Dictionary = office_by_node[node_id]["primary"]
			if not prim["alt"].has(rec["name"]):
				prim["alt"].append(rec["name"])
			# prefer the plainest name for the pin label
			if str(rec["name"]).length() < str(prim["name"]).length():
				prim["alt"].erase(rec["name"])
				prim["alt"].append(prim["name"])
				prim["name"] = rec["name"]
			continue
		offices.append(rec)
		office_by_node[node_id] = {"primary": rec, "names": [rec["name"]]}
	offices.sort_custom(func(a, b): return str(a["name"]) < str(b["name"]))


func _build_graph() -> void:
	for id in nodes:
		adj[id] = []
	var blocked: Array[Dictionary] = []
	for p in paths:
		var a := str(p["from"])
		var b := str(p["to"])
		if not nodes.has(a) or not nodes.has(b):
			continue
		var d: float = float(p["dist"])
		if d <= 0.0:
			d = _polyline_px(p["pts"]) * metres_per_pixel()
			p["dist"] = d
		if not bool(p.get("entrance", false)) and edge_blocked(p["pts"]):
			p["blocked"] = true
			blocked.append(p)
			continue
		_add_edge(p, 1.0)

	# A wall may be the only thing joining part of the network. Never strand the
	# walker: fall back to the blocked edge at a heavy penalty and say so.
	if not blocked.is_empty() and _has_stranded_nodes():
		print("[campus] %d walkway(s) cross a wall but are the only link; keeping them penalised"
			% blocked.size())
		for p in blocked:
			# a restricted area stays closed even when that strands something
			if edge_restricted(p["pts"]):
				continue
			p.erase("blocked")
			_add_edge(p, 3.0)

	_link_nearby_vertices()


## Closes short gaps between vertices that the source data only connects the
## long way round. That hairpin is what made the route double back on itself.
## Gaps wider than `max_m`, or whose straight line crosses a wall, are left be.
func _link_nearby_vertices(max_m: float = 6.0, ratio: float = 2.5) -> void:
	var mpp := metres_per_pixel()
	var ids: Array = nodes.keys()
	var pairs: Array = []
	for i in ids.size():
		for j in range(i + 1, ids.size()):
			var a := str(ids[i])
			var b := str(ids[j])
			var straight := (nodes[a]["pos"] as Vector2).distance_to(nodes[b]["pos"]) * mpp
			if straight > 0.2 and straight <= max_m:
				pairs.append({"a": a, "b": b, "s": straight})
	if pairs.is_empty():
		return
	var added := 0
	var cache := {}
	for pr in pairs:
		var a2 := str(pr["a"])
		var b2 := str(pr["b"])
		var s2 := float(pr["s"])
		if not cache.has(a2):
			cache[a2] = _distances_from(a2)
		var via := float(cache[a2].get(b2, INF))
		if via <= s2 * ratio:
			continue
		# A link is open ground, not a mapped walkway: it must keep clear of
		# walls (squeezing past a corner is what read as "through the wall")
		# and it costs a little extra, so the drawn walkway wins when close.
		if _segment_clearance_px(nodes[a2]["pos"], nodes[b2]["pos"]) * mpp < LINK_MIN_CLEARANCE_M:
			continue
		var cost := s2 * LINK_COST_SCALE
		adj[a2].append({"to": b2, "dist": cost, "path": "link"})
		adj[b2].append({"to": a2, "dist": cost, "path": "link"})
		cache.erase(a2)
		cache.erase(b2)
		added += 1
	if added > 0:
		print("[campus] linked %d close vertex pairs that only had a hairpin route" % added)


func _distances_from(src: String) -> Dictionary:
	var dist := {src: 0.0}
	var open: Array = [src]
	while not open.is_empty():
		var best_i := 0
		for i in range(1, open.size()):
			if float(dist[open[i]]) < float(dist[open[best_i]]):
				best_i = i
		var cur: String = open[best_i]
		open.remove_at(best_i)
		for e in adj.get(cur, []):
			var nxt := str(e["to"])
			var nd := float(dist[cur]) + float(e["dist"])
			if not dist.has(nxt) or nd < float(dist[nxt]) - 0.0001:
				dist[nxt] = nd
				if not open.has(nxt):
					open.append(nxt)
	return dist


func _add_edge(p: Dictionary, weight_scale: float) -> void:
	var a := str(p["from"])
	var b := str(p["to"])
	var d := float(p["dist"]) * weight_scale
	adj[a].append({"to": b, "dist": d, "path": p["id"]})
	adj[b].append({"to": a, "dist": d, "path": p["id"]})


## True when removing the wall crossings left a door or an office unreachable.
func _has_stranded_nodes() -> bool:
	var start := default_start_node()
	if start == "" or not nodes.has(start):
		return false
	var seen := {start: true}
	var stack: Array = [start]
	while not stack.is_empty():
		var cur: String = stack.pop_back()
		for e in adj.get(cur, []):
			var nxt := str(e["to"])
			if not seen.has(nxt):
				seen[nxt] = true
				stack.append(nxt)
	for o in offices:
		if not seen.has(str(o["node"])):
			return true
		for d in o.get("entrances", []):
			if not seen.has(str(d)):
				return true
	return false


func _build_components() -> void:
	_components.clear()
	var seen := {}
	for id in nodes:
		if seen.has(id):
			continue
		var comp: Array = []
		var stack: Array = [id]
		seen[id] = true
		while not stack.is_empty():
			var cur: String = stack.pop_back()
			comp.append(cur)
			for e in adj[cur]:
				var nxt: String = e["to"]
				if not seen.has(nxt):
					seen[nxt] = true
					stack.append(nxt)
		_components.append(comp)


func can_walk_between(a: String, b: String) -> bool:
	if not nodes.has(a) or not nodes.has(b):
		return false
	for comp in _components:
		if comp.has(a) and comp.has(b):
			return true
	return false


## A* over the walkway graph, with the straight-line distance to the goal as
## the heuristic; returns node ids from -> to (empty if none).
func shortest_path(from_id: String, to_id: String) -> Array:
	if not nodes.has(from_id) or not nodes.has(to_id):
		return []
	if from_id == to_id:
		return [from_id]
	var TURN_PENALTY := 2.5
	var SHARP_TURN_PENALTY := 4.0
	var goal := nodes[to_id]["pos"] as Vector2
	var mpp := metres_per_pixel()
	var dist := {from_id: 0.0}
	var prev := {}
	var prev_node := {}
	var open: Array = [from_id]
	while not open.is_empty():
		var best := 0
		var best_f := INF
		for i in open.size():
			var f: float = float(dist[open[i]]) \
				+ (nodes[open[i]]["pos"] as Vector2).distance_to(goal) * mpp
			if f < best_f:
				best_f = f
				best = i
		var cur: String = open[best]
		open.remove_at(best)
		if cur == to_id:
			break
		for e in adj[cur]:
			var nxt: String = e["to"]
			var edge_dist := float(e["dist"])
			# Add turn penalty based on change in direction
			var cost := edge_dist
			if prev_node.has(cur):
				var pnode := str(prev_node[cur])
				var a := nodes[pnode]["pos"] as Vector2
				var b := nodes[cur]["pos"] as Vector2
				var c := nodes[nxt]["pos"] as Vector2
				var dir1 := (b - a).normalized()
				var dir2 := (c - b).normalized()
				var dot := clampf(dir1.dot(dir2), -1.0, 1.0)
				var angle := rad_to_deg(acos(dot))
				if angle > 60.0:
					cost += SHARP_TURN_PENALTY
				elif angle > 30.0:
					cost += TURN_PENALTY
			var nd: float = float(dist[cur]) + cost
			if not dist.has(nxt) or nd < float(dist[nxt]) - 0.0001:
				dist[nxt] = nd
				prev[nxt] = cur
				prev_node[nxt] = cur
				if not open.has(nxt):
					open.append(nxt)
	if not dist.has(to_id):
		return []
	var out: Array = [to_id]
	var cur2: String = to_id
	while cur2 != from_id:
		cur2 = str(prev[cur2])
		out.push_front(cur2)
	return out


func path_points(ids: Array) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in ids.size():
		pts.append(nodes[str(ids[i])]["pos"])
	return pts


func path_length(ids: Array) -> float:
	var total := 0.0
	for i in range(1, ids.size()):
		total += segment_length(str(ids[i - 1]), str(ids[i]))
	return total


func segment_length(a: String, b: String) -> float:
	for e in adj.get(a, []):
		if str(e["to"]) == b:
			return float(e["dist"])
	return (nodes[a]["pos"] as Vector2).distance_to(nodes[b]["pos"]) * metres_per_pixel()


## If the destination sits on an isolated stub of the graph, pick the closest
## node that the walker can actually reach so a route can still be drawn.
func nearest_reachable(to_id: String, from_id: String) -> String:
	if not nodes.has(to_id) or not nodes.has(from_id):
		return ""
	if can_walk_between(from_id, to_id):
		return to_id
	var target: Vector2 = nodes[to_id]["pos"]
	var best := ""
	var best_d := INF
	for comp in _components:
		if not comp.has(from_id):
			continue
		for id in comp:
			var d: float = (nodes[id]["pos"] as Vector2).distance_to(target)
			if d < best_d:
				best_d = d
				best = str(id)
	return best


func nearest_node(pos: Vector2, max_dist: float = INF) -> String:
	var best := ""
	var best_d := max_dist
	for id in nodes:
		var d: float = (nodes[id]["pos"] as Vector2).distance_to(pos)
		if d < best_d:
			best_d = d
			best = str(id)
	return best


## Closest point on the network to `pos` (a walker is rarely on a vertex):
## {q, dist_m, a, b, entrance}.
func nearest_point_on_graph(pos: Vector2) -> Dictionary:
	var best := {}
	var mpp := metres_per_pixel()
	for w in paths:
		var pp: PackedVector2Array = w["pts"]
		for s in range(1, pp.size()):
			var q := Geometry2D.get_closest_point_to_segment(pos, pp[s - 1], pp[s])
			var d := q.distance_to(pos) * mpp
			if best.is_empty() or d < float(best["dist_m"]):
				best = {"q": q, "dist_m": d, "a": str(w["from"]), "b": str(w["to"]),
					"entrance": bool(w.get("entrance", false))}
	return best


## Evacuation areas the WayFinder admin draws (public, read-only).
const EVAC_URL := "https://wayquest.site/backend/api_wayfinder.php?action=evacuation_areas"


## Parses the evacuation_areas reply into map space: [{id, name, center, poly}]
## with `poly` the four corners of a rectangle area (empty for a point area).
## Null when the reply is not the API's JSON (offline page, server error).
func evac_areas_from_json(text: String) -> Variant:
	var json := JSON.new()
	if json.parse(text) != OK:  # (parse_string would log an error for an HTML page)
		return null
	var d: Variant = json.data
	if not (d is Dictionary) or not bool(d.get("ok", false)) or not (d.get("areas") is Array):
		return null
	var out: Array = []
	for a in d["areas"]:
		if not (a is Dictionary) or not (a.get("center") is Dictionary):
			continue
		var c: Dictionary = a["center"]
		var poly := PackedVector2Array()
		var b: Variant = a.get("bounds")
		var corners: Variant = a.get("corners")
		if corners is Array and (corners as Array).size() >= 3:
			# the exact (possibly turned) shape the admin drew; bounds only box it
			for k in corners:
				if k is Dictionary:
					poly.append(geo_to_px(float(k.get("lat", 0.0)), float(k.get("lng", 0.0))))
		elif str(a.get("shape", "")) == "rect" and b is Dictionary:
			for corner in [["north", "west"], ["north", "east"], ["south", "east"], ["south", "west"]]:
				poly.append(geo_to_px(float(b[corner[0]]), float(b[corner[1]])))
		var nm := str(a.get("name", "")).strip_edges()
		out.append({"id": int(a.get("id", 0)), "name": nm if nm != "" else "Evacuation area",
			"center": geo_to_px(float(c.get("lat", 0.0)), float(c.get("lng", 0.0))), "poly": poly})
	return out


## Every walkway within `max_m` of `pos`, one entry per walkway at its closest
## point: {key, q, d_m, dir, a, b, pa, pb}. `key` is the "a->b" id (sorted ends)
## the route keeps for its edges, `dir` the unit direction of the closest
## segment. Feeds RouteGuidance.PathMagnet.
func walkways_near(pos: Vector2, max_m: float) -> Array:
	var out: Array = []
	var mpp := metres_per_pixel()
	for w in paths:
		var pp: PackedVector2Array = w["pts"]
		var best := {}
		for s in range(1, pp.size()):
			var q := Geometry2D.get_closest_point_to_segment(pos, pp[s - 1], pp[s])
			var d := q.distance_to(pos) * mpp
			if d <= max_m and (best.is_empty() or d < float(best["d_m"])):
				best = {"q": q, "d_m": d, "dir": (pp[s] - pp[s - 1]).normalized()}
		if best.is_empty():
			continue
		var a := str(w["from"])
		var b := str(w["to"])
		best["key"] = a + "->" + b if a < b else b + "->" + a
		best["a"] = a
		best["b"] = b
		best["pa"] = pp[0]
		best["pb"] = pp[pp.size() - 1]
		out.append(best)
	return out


## Best walking route from an arbitrary point (the walker's fix, not a vertex):
## {ids, start, start_node, connector_m, total_m}, empty when none.
## `connector_m` is the off-network gap from the point to `start`; the drawn
## line starts at `start` and runs to `ids[0]` and on through the graph.
## `on_edge` (a walkways_near key) pins the start to the walkway the walker is
## known to be on: otherwise a parallel walkway a few metres away could win on
## total length and the route would begin on the wrong side.
func route_from(pos: Vector2, target: String, on_edge: String = "") -> Dictionary:
	if not nodes.has(target):
		return {}
	var mpp := metres_per_pixel()
	var cands: Array = []
	for w in paths:
		var pp: PackedVector2Array = w["pts"]
		var a := str(w["from"])
		var b := str(w["to"])
		if on_edge != "" and on_edge != (a + "->" + b if a < b else b + "->" + a):
			continue
		for s in range(1, pp.size()):
			var q := Geometry2D.get_closest_point_to_segment(pos, pp[s - 1], pp[s])
			cands.append({"q": q, "d": q.distance_to(pos) * mpp, "a": a, "b": b})
	if cands.is_empty():
		return {} if on_edge == "" else route_from(pos, target)
	cands.sort_custom(func(x, y): return float(x["d"]) < float(y["d"]))

	# The nearest walkway can be on the far side of a wall, and the straight
	# connector to it would be drawn through the building. Prefer projections
	# the walker can reach without crossing a wall, as long as one exists not
	# much farther away. (Standing inside a building, its own walls are fine.)
	var own := footprint_at(pos)
	var clean: Array = []
	for c in cands:
		if float(c["d"]) > float(cands[0]["d"]) + CONNECTOR_DETOUR_M:
			break
		if not _connector_blocked(pos, c["q"], own):
			clean.append(c)
			if clean.size() >= 6:
				break
	if not clean.is_empty():
		cands = clean

	# The nearest edge can be the wrong side of a building; try the handful of
	# closest edges and keep the cheapest complete walk.
	var reach := float(cands[0]["d"]) + 5.0
	var best := {}
	var tried := 0
	for c in cands:
		if float(c["d"]) > reach or tried >= 6:
			break
		tried += 1
		var q: Vector2 = c["q"]
		for endpoint in [c["a"], c["b"]]:
			var ids := shortest_path(str(endpoint), target)
			if ids.is_empty():
				continue
			var tail: float = (nodes[endpoint]["pos"] as Vector2).distance_to(q) * mpp
			var total := float(c["d"]) + tail + path_length(ids)
			if best.is_empty() or total < float(best["total_m"]):
				var a := str(c["a"])
				var b := str(c["b"])
				best = {"ids": ids, "start": q, "start_node": str(endpoint),
					"connector_m": float(c["d"]), "total_m": total,
					"edge": a + "->" + b if a < b else b + "->" + a}
	if best.is_empty() and on_edge != "":
		return route_from(pos, target)
	return best


## True when the straight walk from `pos` to `q` crosses a solid footprint
## other than `own` (the one the walker is standing in).
func _connector_blocked(pos: Vector2, q: Vector2, own: PackedVector2Array) -> bool:
	if pos.distance_to(q) * metres_per_pixel() < 0.5:
		return false
	for b in buildings:
		if is_walkable(b):
			continue
		var poly: PackedVector2Array = b["pts"]
		if own.size() >= 3 and poly == own:
			continue
		# the projection lies on a walkway that may graze a footprint edge;
		# test the connector minus its last few centimetres
		var end := q.lerp(pos, minf(0.05 / maxf(pos.distance_to(q) * metres_per_pixel(), 0.0001), 1.0))
		if _segment_hits_polygon(pos, end, poly):
			return true
	return false


func nearest_office(pos: Vector2, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	for o in offices:
		var d: float = (o["pos"] as Vector2).distance_to(pos)
		if d < best_d:
			best_d = d
			best = o
	return best


func office_by_id(office_id: String) -> Dictionary:
	for o in offices:
		if str(o["id"]) == office_id:
			return o
	return {}


func office_for_node(node_id: String) -> Dictionary:
	if office_by_node.has(node_id):
		return office_by_node[node_id]["primary"]
	return {}


func label_for_node(node_id: String) -> String:
	if office_by_node.has(node_id):
		var names: Array = office_by_node[node_id]["names"]
		if names.size() > 1:
			return str(names[0])
		return str(names[0])
	if node_labels.has(node_id):
		return str(node_labels[node_id])
	if nodes.has(node_id):
		var pois: PackedStringArray = nodes[node_id]["pois"]
		if pois.size() > 0:
			return pois[0]
	return ""


func search(query: String, limit: int = 8) -> Array:
	var q := query.strip_edges().to_lower()
	if q == "":
		return []
	var scored: Array = []
	for o in offices:
		var best := -1
		var best_len := 9999
		var names: Array = [str(o["name"])]
		for a in o.get("alt", []):
			names.append(str(a))
		for n in names:
			var name := str(n).to_lower()
			var s := -1
			if name == q:
				s = 0
			elif name.begins_with(q):
				s = 1
			elif name.contains(q):
				s = 2
			else:
				# loose subsequence match so "sci1" still finds "Science Building 1"
				if _subsequence(q, name):
					s = 3
			if s >= 0 and (best < 0 or s < best or (s == best and name.length() < best_len)):
				best = s
				best_len = name.length()
		if best >= 0:
			scored.append({"score": best, "len": best_len, "office": o})
	if scored.is_empty():
		return []
	scored.sort_custom(func(a, b):
		if a["score"] != b["score"]:
			return a["score"] < b["score"]
		if a["len"] != b["len"]:
			return a["len"] < b["len"]
		return str(a["office"]["name"]) < str(b["office"]["name"]))
	var out: Array = []
	for i in mini(limit, scored.size()):
		out.append(scored[i]["office"])
	return out


func _subsequence(needle: String, hay: String) -> bool:
	var j := 0
	for i in hay.length():
		if j < needle.length() and hay[i] == needle[j]:
			j += 1
	return j == needle.length()


static func format_distance(metres: float) -> String:
	if metres < 10.0:
		return "%.0f m" % metres
	if metres < 1000.0:
		return "%d m" % int(round(metres))
	return "%.1f km" % (metres / 1000.0)


static func format_time(metres: float) -> String:
	var seconds := metres / WALK_SPEED
	if seconds < 60.0:
		return "under a minute"
	var mins := int(round(seconds / 60.0))
	if mins < 60:
		return "%d min" % mins
	return "%d h %02d min" % [int(mins / 60.0), mins % 60]
