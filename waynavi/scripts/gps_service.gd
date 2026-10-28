class_name GpsService
extends Node
## Works out where the device is and hands the map one WGS84 fix to draw.
##
## Sources, in the order `mode = "auto"` tries them:
##   manual - a fixed lat/lng from data/gps_config.json or --gps=LAT,LNG
##   device - the phone's own GPS / network fix through the WayFinderSensors
##            Android plugin. It asks for the location permission and gets
##            DEVICE_GRACE_S to answer before the sources below fill in; a
##            device fix then always replaces theirs
##   feed   - a URL polled for {"lat":..,"lng":..,"accuracy_m":..} (a phone bridge)
##   api    - IP geolocation over HTTP (ipapi.co, then ip-api.com)
##   demo   - a labelled spot at the campus gate, so the map stays usable when
##            the machine has no location at all
##
## A fix is a dictionary:
##   { valid, lat, lng, accuracy_m, source, place, at_ms }
## `place` is the city name for an IP fix, the reason for a demo fix.

signal fix_changed(fix: Dictionary)
signal status_changed(text: String)
## The phone turned; only the compass cares, so this is separate from fix_changed
## (which makes the app re-route).
signal heading_changed(deg: float)

const HeadingScript := preload("res://waynavi/scripts/device_heading.gd")
## Heading low-pass and GPS Kalman smoothing (see motion_filters.gd).
const Filters := preload("res://waynavi/scripts/motion_filters.gd")
## Smallest change of the *smoothed* heading worth a repaint.
const HEADING_EMIT_DEG := 0.4

const SOURCE_MANUAL := "manual"
const SOURCE_DEVICE := "device"
const SOURCE_FEED := "feed"
const SOURCE_API := "api"
const SOURCE_DEMO := "demo"
const SOURCE_NONE := "none"

const CONFIG_PATH := "res://waynavi/data/gps_config.json"
const DEMO_ACCURACY_M := 10.0
## An IP lookup resolves a city, not a doorway; say so in the accuracy.
const API_ACCURACY_M := 250.0
## In auto mode an IP fix farther than this from campus is not useful for
## walking around it, so the demo spot replaces it.
const OFF_CAMPUS_FALLBACK_M := 1500.0
const HTTP_TIMEOUT_S := 6.0
const PLUGIN_NAME := "WayFinderSensors"
## How long the phone gets to produce a first fix before IP / demo fill in.
const DEVICE_GRACE_S := 8.0
## A device fix older than this no longer counts as live.
const DEVICE_STALE_MS := 30000
## Re-publish a device fix only when it moved this far (each publish re-routes).
const DEVICE_MOVE_M := 2.0

const PROVIDERS := [
	{
		"key": "ipapi.co", "url": "https://ipapi.co/json/",
		"lat": "latitude", "lng": "longitude", "place": "city", "status": "",
	},
	{
		"key": "ip-api.com", "url": "http://ip-api.com/json/",
		"lat": "lat", "lng": "lon", "place": "city", "status": "status",
	},
]

var data: CampusData
## auto | manual | feed | api | demo
var mode := "auto"
var feed_url := ""
var feed_seconds := 2.0
var fallback_to_demo := true
var allow_api := true
var accuracy_m := DEMO_ACCURACY_M

var _manual_lat := 0.0
var _manual_lng := 0.0
var _has_manual := false
## Compass heading in degrees clockwise from north, or -1 when unknown. Stock
## Godot has no magnetometer: this is the phone plugin when it is built in, and
## otherwise a feed, config or --gps-heading value.
var heading_deg := -1.0
## What the phone itself reports (plugin or --heading-sim), or -1.
var _device_heading_deg := -1.0
## Heading from the config / command line, used when the device has none.
var _fixed_heading_deg := -1.0
## Heading from the feed poll, used when the device has none.
var _feed_heading_deg := -1.0
var _device: Node
## Smooths the raw magnetometer so the compass does not shake.
var _heading_filter = Filters.HeadingFilter.new()
## Smooths the phone's position fixes so the blue dot does not hop.
var _pos_filter = Filters.PositionFilter.new()
var _last_fix_ms := -100000
var _smoothed := Vector3.ZERO
var _demo_px := Vector2.ZERO
var _demo_reason := ""
var _fix: Dictionary = {"valid": false, "source": SOURCE_NONE}
var _status_text := "Locating..."
var _http: HTTPRequest
var _feed_http: HTTPRequest
var _feed_timer: Timer
var _feed_busy := false
var _provider := 0
var _started := false
## The Android plugin's position half, or null on desktop / a non-plugin export.
var _loc: Object = null
var _loc_running := false
var _loc_denied := false
var _loc_poll_s := 0.0
var _fallback_done := false


## Begins looking for a fix. Safe to call once; later calls are ignored.
func start(campus: CampusData, args: PackedStringArray = PackedStringArray()) -> void:
	if _started:
		return
	_started = true
	data = campus
	_read_config()
	_read_args(args)
	_demo_px = _pick_demo_point()

	# The phone's magnetometer, if this export has the sensor plugin.
	_device = HeadingScript.new()
	_device.name = "DeviceHeading"
	add_child(_device)
	_device.setup(args)
	set_process(true)

	if _has_manual:
		_publish(_manual_lat, _manual_lng, accuracy_m, SOURCE_MANUAL, "fixed coordinates")
		return
	if mode == "auto" and _start_device():
		_status("Locating...")
		get_tree().create_timer(DEVICE_GRACE_S).timeout.connect(_start_fallback)
		return
	_start_fallback()


## The non-device sources, in `mode` order. Runs once: straight away without the
## plugin, or after DEVICE_GRACE_S when the phone has not produced a fix yet.
func _start_fallback() -> void:
	if _fallback_done or _device_live():
		return
	_fallback_done = true
	match mode:
		SOURCE_DEMO:
			_use_demo("demo mode")
		SOURCE_FEED:
			if feed_url == "":
				_use_demo("no feed URL configured")
			else:
				_start_feed()
		SOURCE_MANUAL:
			_use_demo("no coordinates in gps_config.json")
		_:
			if feed_url != "":
				_start_feed()
			elif allow_api:
				_ask_provider()
			else:
				_use_demo("IP lookup disabled")


## The last fix (never null; `valid` is false until one arrives).
func current() -> Dictionary:
	return _fix


## True when the phone itself is reporting a heading (sensor plugin or --heading-sim).
func has_device_heading() -> bool:
	return _device_heading_deg >= 0.0


func device_heading_source() -> String:
	if _device == null:
		return "none"
	return str(_device.source)


## Polls the phone compass every frame and runs it through the heading
## low-pass, so hand shake and magnetometer noise do not make the dial (or the
## direction cone) jitter. Only forwards changes big enough to see, and never
## re-routes: that is fix_changed's job.
func _process(delta: float) -> void:
	if _loc != null:
		_loc_poll_s -= delta
		if _loc_poll_s <= 0.0:
			_loc_poll_s = 1.0
			_poll_device()
	if _device == null or not _device.available:
		return
	var raw: float = _device.poll()
	if raw < 0.0:
		return
	var h: float = _heading_filter.update(raw, delta)
	if h < 0.0:
		return
	if _device_heading_deg >= 0.0 \
			and absf(wrapf(h - _device_heading_deg, -180.0, 180.0)) < HEADING_EMIT_DEG:
		return
	_device_heading_deg = h
	heading_deg = _effective_heading()
	if bool(_fix.get("valid", false)):
		_fix["heading_deg"] = heading_deg
	heading_changed.emit(heading_deg)


func status_text() -> String:
	return _status_text


## Short human label for the current fix, e.g. "GPS live | +/- 8 m".
func describe_fix() -> String:
	if not bool(_fix.get("valid", false)):
		return "No GPS fix"
	var tag := "GPS live"
	match str(_fix.get("source", "")):
		SOURCE_DEMO:
			tag = "GPS demo"
		SOURCE_API:
			tag = "GPS approx"
		SOURCE_MANUAL:
			tag = "GPS fixed"
	var acc := float(_fix.get("accuracy_m", 0.0))
	if acc > 0.0:
		tag += " | +/- " + CampusData.format_distance(acc)
	if _demo_reason != "" and str(_fix.get("source", "")) == SOURCE_DEMO:
		tag += " (" + _demo_reason + ")"
	return tag


# ------------------------------------------------------------------ sources --

func _read_config() -> void:
	if not FileAccess.file_exists(CONFIG_PATH):
		return
	var doc: Variant = JSON.parse_string(FileAccess.get_file_as_string(CONFIG_PATH))
	if typeof(doc) != TYPE_DICTIONARY:
		return
	var cfg: Dictionary = doc
	mode = str(cfg.get("mode", mode)).strip_edges().to_lower()
	feed_url = str(cfg.get("feed_url", feed_url)).strip_edges()
	feed_seconds = float(cfg.get("feed_seconds", feed_seconds))
	fallback_to_demo = bool(cfg.get("fallback_to_demo", fallback_to_demo))
	allow_api = bool(cfg.get("api", allow_api))
	accuracy_m = float(cfg.get("accuracy_m", accuracy_m))
	var lat: Variant = cfg.get("lat", null)
	var lng: Variant = cfg.get("lng", null)
	if lat != null and lng != null:
		_manual_lat = float(lat)
		_manual_lng = float(lng)
		_has_manual = true
	var hdg: Variant = cfg.get("heading_deg", null)
	if hdg != null:
		_fixed_heading_deg = fposmod(float(hdg), 360.0)


func _read_args(args: PackedStringArray) -> void:
	for a in args:
		if a.begins_with("--gps="):
			var parts := a.substr(6).split(",")
			if parts.size() >= 2:
				_manual_lat = parts[0].to_float()
				_manual_lng = parts[1].to_float()
				_has_manual = true
		elif a.begins_with("--gps-mode="):
			mode = a.substr(11).strip_edges().to_lower()
		elif a.begins_with("--gps-feed="):
			feed_url = a.substr(11).strip_edges()
		elif a.begins_with("--gps-heading="):
			_fixed_heading_deg = fposmod(a.substr(14).to_float(), 360.0)


## Demo fixes stand on the campus gate the app would otherwise start from.
func _pick_demo_point() -> Vector2:
	if data == null:
		return Vector2.ZERO
	var node := data.default_start_node()
	if node != "" and data.nodes.has(node):
		return data.nodes[node]["pos"] as Vector2
	return data.bounds.get_center()


# ------------------------------------------------------------------- device --

## Hooks up the phone's position fix. False when this build has no plugin.
func _start_device() -> bool:
	if not Engine.has_singleton(PLUGIN_NAME):
		return false
	_loc = Engine.get_singleton(PLUGIN_NAME)
	if _loc == null:
		_loc = null
		return false
	# `has_method()` must not gate this: Godot hands a Java plugin over as a
	# JNISingleton, which reports false for every method the Java side exposes
	# even though they are all callable. Testing it here was what kept the app
	# on the demo spot with the plugin sitting right there in the APK. Presence
	# of the singleton is the only dependable signal; the calls prove the rest.
	print("[GPS] WayFinderSensors present (", _loc.get_method_list().size(), " methods)")
	get_tree().on_request_permissions_result.connect(_on_permission_result)
	# true when already granted; otherwise Android shows the prompt and the
	# answer arrives in _on_permission_result
	if OS.request_permissions():
		_loc_running = bool(_loc.call("startLocation"))
	return true


func _on_permission_result(permission: String, granted: bool) -> void:
	if not permission.ends_with("LOCATION") or _loc == null:
		return
	if granted:
		_loc_denied = false
		_loc_running = bool(_loc.call("startLocation"))
	elif not bool(_loc.call("hasLocationPermission")):
		_loc_denied = true
		_status("Location permission denied")
		_start_fallback()


## Once a second: forwards a new phone fix, or says why there is none.
func _poll_device() -> void:
	if not _loc_running:
		# the permission can also be granted from the system settings later
		if not _loc_denied or bool(_loc.call("hasLocationPermission")):
			_loc_running = bool(_loc.call("startLocation"))
		if not _loc_running:
			return
	if not bool(_loc.call("hasLocation")):
		if not bool(_loc.call("isLocationEnabled")):
			_status("Turn on Location to use GPS")
		return
	var age := int(_loc.call("getFixAgeMs"))
	if age < 0 or age > DEVICE_STALE_MS:
		return
	var lat := float(_loc.call("getLatitude"))
	var lng := float(_loc.call("getLongitude"))
	var acc := float(_loc.call("getAccuracy"))
	if acc <= 0.0:
		acc = accuracy_m
	# Blend with the running estimate (accuracy-weighted Kalman step) so a
	# single noisy fix cannot throw the dot, the route start or the arrival
	# check several metres sideways. The fix time is the phone's, not ours.
	# The poll runs every second whether or not the phone has a new fix; the
	# same fix fed twice would make the filter overconfident, so reuse it.
	var fix_ms := Time.get_ticks_msec() - age
	if absi(fix_ms - _last_fix_ms) > 150 or not _pos_filter.has_estimate():
		_last_fix_ms = fix_ms
		_smoothed = _pos_filter.update(lat, lng, acc, fix_ms)
	var smoothed: Vector3 = _smoothed
	lat = smoothed.x
	lng = smoothed.y
	acc = smoothed.z
	if _fix.get("source", "") == SOURCE_DEVICE and data != null:
		var moved := data.geo_to_px(lat, lng).distance_to(
			data.geo_to_px(float(_fix["lat"]), float(_fix["lng"]))) * data.metres_per_pixel()
		var acc_change := absf(acc - float(_fix.get("accuracy_m", acc)))
		if moved < DEVICE_MOVE_M and acc_change < DEVICE_MOVE_M:
			_fix["at_ms"] = Time.get_ticks_msec()
			return
	_publish(lat, lng, acc, SOURCE_DEVICE, str(_loc.call("getLocationProvider")))


## True while the phone's own fix is current; IP / demo answers then stand down.
func _device_live() -> bool:
	return _fix.get("source", "") == SOURCE_DEVICE \
		and Time.get_ticks_msec() - int(_fix.get("at_ms", 0)) < DEVICE_STALE_MS


# ---------------------------------------------------------------------- api --

func _ask_provider() -> void:
	_provider = 0
	_status("Locating...")
	call_deferred("_next_provider")


func _next_provider() -> void:
	if not allow_api or data == null or _provider >= PROVIDERS.size():
		_use_demo("no IP location")
		return
	if _http == null:
		_http = HTTPRequest.new()
		_http.timeout = HTTP_TIMEOUT_S
		_http.request_completed.connect(_on_api_done)
		add_child(_http)
	var err := _http.request(str(PROVIDERS[_provider]["url"]))
	if err != OK:
		_provider += 1
		call_deferred("_next_provider")


func _on_api_done(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var doc: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(doc) == TYPE_DICTIONARY:
			var d: Dictionary = doc
			var p: Dictionary = PROVIDERS[_provider]
			var ok_key := str(p["status"])
			var good := ok_key == "" or str(d.get(ok_key, "")) == "success"
			if good and d.has(p["lat"]) and d.has(p["lng"]):
				_accept_api(float(d[p["lat"]]), float(d[p["lng"]]),
					str(d.get(p["place"], "")).strip_edges())
				return
	_provider += 1
	call_deferred("_next_provider")


func _accept_api(lat: float, lng: float, place: String) -> void:
	if data != null and fallback_to_demo:
		var off := data.distance_to_campus_m(data.geo_to_px(lat, lng))
		if off > OFF_CAMPUS_FALLBACK_M:
			var where := place if place != "" else "your network"
			_use_demo("%s is %s away" % [where, CampusData.format_distance(off)])
			return
	_publish(lat, lng, maxf(accuracy_m, API_ACCURACY_M), SOURCE_API, place)


# --------------------------------------------------------------------- feed --

func _start_feed() -> void:
	_status("Waiting for the GPS feed...")
	_feed_timer = Timer.new()
	_feed_timer.wait_time = maxf(feed_seconds, 0.5)
	_feed_timer.timeout.connect(_poll_feed)
	add_child(_feed_timer)
	_feed_timer.start()
	_poll_feed()


func _poll_feed() -> void:
	if _feed_busy or feed_url == "":
		return
	if _feed_http == null:
		_feed_http = HTTPRequest.new()
		_feed_http.timeout = HTTP_TIMEOUT_S
		_feed_http.request_completed.connect(_on_feed_done)
		add_child(_feed_http)
	_feed_busy = true
	if _feed_http.request(feed_url) != OK:
		_feed_busy = false


func _on_feed_done(result: int, code: int, _headers: PackedStringArray,
		body: PackedByteArray) -> void:
	_feed_busy = false
	var got := false
	if result == HTTPRequest.RESULT_SUCCESS and code == 200:
		var doc: Variant = JSON.parse_string(body.get_string_from_utf8())
		if typeof(doc) == TYPE_DICTIONARY:
			var d: Dictionary = doc
			if d.has("lat") and d.has("lng"):
				# a phone bridge may also report which way the phone is pointing
				_feed_heading_deg = fposmod(float(d["heading_deg"]), 360.0) if d.has("heading_deg") else -1.0
				_publish(float(d["lat"]), float(d["lng"]),
					float(d.get("accuracy_m", accuracy_m)), SOURCE_FEED,
					str(d.get("place", "")).strip_edges())
				got = true
	if not got and not bool(_fix.get("valid", false)):
		_use_demo("GPS feed unreachable")


# ------------------------------------------------------------------- output --

func _use_demo(reason: String) -> void:
	if _device_live():
		return
	_demo_reason = reason
	var ll := Vector2.ZERO
	if data != null and data.has_geo_transform:
		ll = data.px_to_latlon(_demo_px)
	if ll == Vector2.ZERO:
		_fix = {
			"valid": false, "lat": 0.0, "lng": 0.0, "accuracy_m": 0.0,
			"source": SOURCE_NONE, "place": reason, "at_ms": Time.get_ticks_msec(),
		}
		_status("No location available")
		fix_changed.emit(_fix.duplicate())
		return
	_publish(ll.x, ll.y, accuracy_m, SOURCE_DEMO, reason)


func _publish(lat: float, lng: float, acc: float, source: String, place: String) -> void:
	# a late IP / feed / demo answer must not pull the dot off the phone's fix
	if source != SOURCE_DEVICE and source != SOURCE_MANUAL and _device_live():
		return
	heading_deg = _effective_heading()
	_fix = {
		"valid": true, "lat": lat, "lng": lng, "accuracy_m": acc,
		"source": source, "place": place, "at_ms": Time.get_ticks_msec(),
		"heading_deg": heading_deg,
	}
	_status(describe_fix())
	fix_changed.emit(_fix.duplicate())


## The phone's own compass beats a feed value, which beats a fixed one.
func _effective_heading() -> float:
	if _device_heading_deg >= 0.0:
		return _device_heading_deg
	if _feed_heading_deg >= 0.0:
		return _feed_heading_deg
	return _fixed_heading_deg


func _status(text: String) -> void:
	_status_text = text
	status_changed.emit(text)
