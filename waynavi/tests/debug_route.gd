extends SceneTree
const CAMPUS := preload("res://waynavi/scripts/campus_data.gd")
const FIXTURE := "res://waynavi/tests/fixtures/building_names.json"
const CACHE := "user://building_names.json"


func _init() -> void:
	var backup := ""
	var had := FileAccess.file_exists(CACHE)
	if had:
		backup = FileAccess.get_file_as_string(CACHE)
	var f := FileAccess.open(CACHE, FileAccess.WRITE)
	f.store_string(FileAccess.get_file_as_string(FIXTURE))
	f.close()

	var data: CampusData = CAMPUS.new()
	data.load_all("res://waynavi/data")
	var start := data.default_start_node()
	print("start=", start)
	for o in data.offices:
		if str(o["name"]) != "SPB":
			continue
		for d in o.get("entrances", []):
			var ids := data.shortest_path(start, str(d))
			print("door ", d, "  len=", data.path_length(ids))
			for i in ids.size():
				var p: Vector2 = data.nodes[ids[i]]["pos"]
				var extra := ""
				if i > 0 and i + 1 < ids.size():
					var a: Vector2 = data.nodes[ids[i - 1]]["pos"]
					var c: Vector2 = data.nodes[ids[i + 1]]["pos"]
					var v1 := (p - a).normalized()
					var v2 := (c - p).normalized()
					extra = "  dot=%.2f" % v1.dot(v2)
				print("   %-16s (%7.1f,%7.1f)%s" % [str(ids[i]), p.x, p.y, extra])

	# edges around W089 / W_DETOUR_1
	for id in ["W089", "W_DETOUR_1", "W_DETOUR_2"]:
		if not data.nodes.has(id):
			continue
		print("-- ", id, " neighbours:")
		for e in data.adj.get(id, []):
			print("   -> %-14s %.2f m via %s" % [str(e["to"]), float(e["dist"]), str(e["path"])])

	if had:
		var g := FileAccess.open(CACHE, FileAccess.WRITE)
		g.store_string(backup)
		g.close()
	quit(0)
