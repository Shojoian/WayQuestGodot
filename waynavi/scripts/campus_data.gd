class_name CampusData
extends RefCounted
## Loads a campus map dataset from one folder and turns it into a drawable 2D
## map plus a routable graph.
##
## Expected layout in `res://waynavi/data/` (the pieces are optional, together they must
## describe at least a map image or a pathway network):
##   map.png                 background map image (pixel space = image pixels)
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

var map_w := 0.0
var map_h := 0.0
var m_per_px := 0.0
var map_texture: Texture2D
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
	_load_image(dir + "/map.png")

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
		_finalize_labels()
	if docs.has("pathway_latest.geojson"):
		_parse_pathways_geojson(docs["pathway_latest.geojson"])
		if error != "":
			return false
		_add_admin_paths()
		_add_entrances()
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
		edges.append({
			"id": str(props.get("id", "")),
			"from": a,
			"to": b,
			"dist": float(props.get("distance_m", 0.0)),
			"a": Vector2(float(p0[0]), float(p0[1])),
			"b": Vector2(float(p1[0]), float(p1[1])),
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
		paths.append({
			"id": e["id"],
			"from": e["from"],
			"to": e["to"],
			"dist": e["dist"],
			"pts": PackedVector2Array([nodes[e["from"]]["pos"], nodes[e["to"]]["pos"]]),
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


## Nearest point on any current walkway to `p`: {q, from, to, d} ({} when none).
func _snap_to_walkway(p: Vector2) -> Dictionary:
	var best: Dictionary = {}
	for w in paths:
		if w.get("entrance", false):
			continue  # door links are not walkways the admin can start from
		var pp: PackedVector2Array = w["pts"]
		var q := Geometry2D.get_closest_point_to_segment(p, pp[0], pp[pp.size() - 1])
		var d := q.distance_to(p)
		if best.is_empty() or d < float(best["d"]):
			best = {"q": q, "from": str(w["from"]), "to": str(w["to"]), "d": d}
	return best


## Adds node `id` at the snapped point and joins it to both ends of that walkway.
func _join_walkway(id: String, snap: Dictionary, type: String) -> void:
	var q: Vector2 = snap["q"]
	nodes[id] = {"id": id, "type": type, "pos": q, "pois": PackedStringArray()}
	for end in [snap["from"], snap["to"]]:
		var ep: Vector2 = nodes[end]["pos"]
		paths.append({"id": "%s_%s" % [id, end], "from": id, "to": end,
			"dist": q.distance_to(ep) * metres_per_pixel(), "pts": PackedVector2Array([q, ep])})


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
		var a_snap := _snap_to_walkway(geo_to_px(float(a_ll[0]), float(a_ll[1])))
		if a_snap.is_empty():
			continue
		var b_px := geo_to_px(float(b_ll[0]), float(b_ll[1]))
		var b_snap := _snap_to_walkway(b_px)
		n += 1
		var a_id := "PATH%d_A" % n
		var b_id := "PATH%d_B" % n
		_join_walkway(a_id, a_snap, "waypoint")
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
	return JSON.stringify({"buildings": list, "paths": walks}, "  ")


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



## Node the app should start from when nothing else is known.
func default_start_node() -> String:
	var gate := ""
	for id in node_labels:
		var nm := str(node_labels[id]).to_lower()
		if nm.contains("entrance") or nm.contains("gate"):
			gate = str(id)
			break
	if gate != "":
		return gate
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
	var t: Variant = cfg.get("geo_to_pixel", null)
	if typeof(t) == TYPE_DICTIONARY:
		var xs: Array = t.get("x", [])
		var ys: Array = t.get("y", [])
		if xs.size() >= 3 and ys.size() >= 3:
			_gx = Vector3(float(xs[0]), float(xs[1]), float(xs[2]))
			_gy = Vector3(float(ys[0]), float(ys[1]), float(ys[2]))
			has_geo_transform = true


## Optional background image; the map pixel space then equals the image pixels.
func _load_image(path: String) -> void:
	if not FileAccess.file_exists(path):
		return
	var tex := load(path) as Texture2D
	if tex == null:
		return
	map_texture = tex
	if map_w <= 0.0:
		map_w = float(tex.get_width())
	if map_h <= 0.0:
		map_h = float(tex.get_height())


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
	for p in paths:
		var a := str(p["from"])
		var b := str(p["to"])
		if not nodes.has(a) or not nodes.has(b):
			continue
		var d: float = float(p["dist"])
		if d <= 0.0:
			d = (nodes[a]["pos"] as Vector2).distance_to(nodes[b]["pos"]) * metres_per_pixel()
		adj[a].append({"to": b, "dist": d, "path": p["id"]})
		adj[b].append({"to": a, "dist": d, "path": p["id"]})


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


## Dijkstra over the walkway graph; returns node ids from -> to (empty if none).
func shortest_path(from_id: String, to_id: String) -> Array:
	if not nodes.has(from_id) or not nodes.has(to_id):
		return []
	if from_id == to_id:
		return [from_id]
	var dist := {from_id: 0.0}
	var prev := {}
	var open: Array = [from_id]
	while not open.is_empty():
		var best := 0
		for i in range(1, open.size()):
			if float(dist[open[i]]) < float(dist[open[best]]):
				best = i
		var cur: String = open[best]
		open.remove_at(best)
		if cur == to_id:
			break
		for e in adj[cur]:
			var nxt: String = e["to"]
			var nd: float = float(dist[cur]) + float(e["dist"])
			if not dist.has(nxt) or nd < float(dist[nxt]) - 0.0001:
				dist[nxt] = nd
				prev[nxt] = cur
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
	return "%d h %02d min" % [mins / 60, mins % 60]
