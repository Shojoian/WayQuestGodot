class_name StudentSchedule
extends RefCounted
## Persistent student class schedule store (`user://student_schedule.json`).
## Stores room/building, optional subject, days of week, and start time so the
## student can tap any scheduled class to navigate there in GPS or 360° mode.

const SAVE_PATH := "user://student_schedule.json"
const DAY_NAMES := ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
const DAY_ORDER := ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

static var _cache: Array[Dictionary] = []
static var _loaded: bool = false


static func load_entries(force: bool = false) -> Array[Dictionary]:
	if _loaded and not force:
		return _cache.duplicate(true)
	_cache.clear()
	_loaded = true
	if not FileAccess.file_exists(SAVE_PATH):
		return []
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return []
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Array:
		for item in parsed:
			if item is Dictionary:
				_cache.append(_normalize_entry(item))
	_sort_entries(_cache)
	return _cache.duplicate(true)


static func save_entries(entries: Array[Dictionary]) -> void:
	var cleaned: Array[Dictionary] = []
	for item in entries:
		cleaned.append(_normalize_entry(item))
	_sort_entries(cleaned)
	_cache = cleaned.duplicate(true)
	_loaded = true
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(cleaned, "\t"))


static func add_entry(entry: Dictionary) -> Dictionary:
	var entries := load_entries()
	var norm := _normalize_entry(entry)
	if norm["id"] == "":
		norm["id"] = "%d_%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi() % 10000]
	entries.append(norm)
	save_entries(entries)
	return norm


static func update_entry(entry_id: String, updated: Dictionary) -> bool:
	var entries := load_entries()
	for i in entries.size():
		if str(entries[i].get("id", "")) == entry_id:
			var norm := _normalize_entry(updated)
			norm["id"] = entry_id
			entries[i] = norm
			save_entries(entries)
			return true
	return false


static func delete_entry(entry_id: String) -> bool:
	var entries := load_entries()
	for i in entries.size():
		if str(entries[i].get("id", "")) == entry_id:
			entries.remove_at(i)
			save_entries(entries)
			return true
	return false


static func import_pack(pack_items: Array, replace: bool = true) -> int:
	var entries: Array[Dictionary] = []
	if not replace:
		entries = load_entries()
	var added := 0
	var base_ts := int(Time.get_unix_time_from_system() * 1000.0)
	for i in pack_items.size():
		var raw: Variant = pack_items[i]
		if not (raw is Dictionary):
			continue
		var norm := _normalize_entry(raw)
		if norm["id"] == "":
			norm["id"] = "%d_%d_%d" % [base_ts, i, randi() % 1000]
		if not replace:
			var dup := false
			for ex in entries:
				if str(ex.get("building", "")).to_lower() == str(norm["building"]).to_lower() \
						and str(ex.get("room", "")).to_lower() == str(norm["room"]).to_lower() \
						and int(ex.get("hour", 0)) == int(norm["hour"]) \
						and int(ex.get("minute", 0)) == int(norm["minute"]) \
						and ex.get("days", []) == norm["days"]:
					dup = true
					break
			if dup:
				continue
		entries.append(norm)
		added += 1
	save_entries(entries)
	return added


static func format_time_12h(hour: int, minute: int) -> String:
	var h := clampi(hour, 0, 23)
	var m := clampi(minute, 0, 59)
	var suffix := "PM" if h >= 12 else "AM"
	var h12 := h % 12
	if h12 == 0:
		h12 = 12
	return "%d:%02d %s" % [h12, m, suffix]


static func format_days(days: Array) -> String:
	if days.is_empty():
		return "Every day"
	var ordered: Array[String] = []
	for d in DAY_ORDER:
		if days.has(d):
			ordered.append(d)
	if ordered.size() == 7:
		return "Every day"
	if ordered == ["Mon", "Tue", "Wed", "Thu", "Fri"]:
		return "Weekdays"
	if ordered == ["Sat", "Sun"]:
		return "Weekends"
	return ", ".join(ordered)


static func get_next_class(now_dict: Dictionary = {}) -> Dictionary:
	var entries := load_entries()
	if entries.is_empty():
		return {}
	var dt := now_dict if not now_dict.is_empty() else Time.get_datetime_dict_from_system()
	var today_wd := int(dt.get("weekday", 1)) # 0=Sun..6=Sat
	var now_min := int(dt.get("hour", 8)) * 60 + int(dt.get("minute", 0))

	var best: Dictionary = {}
	var best_delta := 9999999

	for e in entries:
		var e_days: Array = e.get("days", [])
		var start_min := int(e.get("hour", 8)) * 60 + int(e.get("minute", 0))
		for offset in range(0, 8):
			var wd := (today_wd + offset) % 7
			var day_name: String = DAY_NAMES[wd]
			if not e_days.is_empty() and not e_days.has(day_name):
				continue
			var delta := offset * 1440 + (start_min - now_min)
			# Treat a class that started up to 20 minutes ago as "now / in progress".
			if offset == 0 and delta < -20:
				continue
			if delta < best_delta:
				best_delta = delta
				var status := "upcoming_later"
				var day_lbl := day_name
				if offset == 0:
					day_lbl = "Today"
					if delta <= 15:
						status = "now"
					else:
						status = "upcoming_today"
				elif offset == 1:
					day_lbl = "Tomorrow"
				best = {
					"entry": e,
					"status": status,
					"minutes_until": delta,
					"day_label": day_lbl,
				}
			break

	return best


static func format_countdown(minutes_until: int) -> String:
	if minutes_until < -1:
		return "Started %d min ago" % abs(minutes_until)
	if minutes_until <= 0:
		return "Starting now"
	if minutes_until < 60:
		return "In %d min" % minutes_until
	var h := minutes_until / 60
	var m := minutes_until % 60
	if minutes_until < 1440:
		return "In %dh %dm" % [h, m] if m > 0 else "In %dh" % h
	var d := minutes_until / 1440
	return "In 1 day" if d == 1 else "In %d days" % d


static func format_location(entry: Dictionary) -> String:
	var bld := str(entry.get("building", "")).strip_edges()
	var rm := str(entry.get("room", "")).strip_edges()
	var fl := int(entry.get("floor", 0))
	var fl_str := CampusData.format_floor_ordinal(fl) if fl > 0 else ""
	var parts: PackedStringArray = []
	if bld != "":
		parts.append(bld)
	if rm != "" and rm.to_lower() != bld.to_lower():
		parts.append(rm)
	if fl_str != "":
		parts.append(fl_str)
	return " · ".join(parts)


static func _normalize_entry(raw: Dictionary) -> Dictionary:
	var days_in: Array = raw.get("days", []) if raw.get("days") is Array else []
	var days_clean: Array[String] = []
	for d in DAY_ORDER:
		if days_in.has(d):
			days_clean.append(d)
	if days_clean.is_empty():
		days_clean = ["Mon", "Tue", "Wed", "Thu", "Fri"]
	var bld := str(raw.get("building", "")).strip_edges()
	var rm := str(raw.get("room", "")).strip_edges()
	if bld == "" and rm != "":
		bld = rm
		rm = ""
	return {
		"id": str(raw.get("id", "")).strip_edges(),
		"building": bld,
		"room": rm,
		"floor": maxi(0, int(raw.get("floor", 0))),
		"subject": str(raw.get("subject", "")).strip_edges(),
		"days": days_clean,
		"hour": clampi(int(raw.get("hour", 8)), 0, 23),
		"minute": clampi(int(raw.get("minute", 0)), 0, 59),
		"office_id": str(raw.get("office_id", "")).strip_edges(),
		"office_node": str(raw.get("office_node", "")).strip_edges(),
	}


static func _sort_entries(entries: Array[Dictionary]) -> void:
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ta := int(a.get("hour", 0)) * 60 + int(a.get("minute", 0))
		var tb := int(b.get("hour", 0)) * 60 + int(b.get("minute", 0))
		if ta != tb:
			return ta < tb
		return str(a.get("room", "")).naturalnocasecmp_to(str(b.get("room", ""))) < 0
	)
