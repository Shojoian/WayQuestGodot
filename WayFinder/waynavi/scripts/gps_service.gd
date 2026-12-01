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
## The compass went unreliable (true) or recovered (false); the map asks the
## user to calibrate, since dead reckoning steers by it.
signal compass_unreliable(bad: bool)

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
## Position carried forward from steps and compass while the GPS is out.
const SOURCE_DR := "dead_reckoning"

## A phone fix with a worse accuracy radius than this is dropped once there is
## a position to keep: a poor satellite lock throws the dot tens of metres.
const MAX_ACC_M := 20.0
## No usable phone fix for this long and dead reckoning takes over.
const DR_AFTER_MS := 4000
## Dead-reckoned accuracy grows by this share of the distance walked blind.
const DR_DRIFT_FRAC := 0.08
## Earth's field is 25..65 uT; outside a wider band the magnetometer is
## disturbed (steel, a magnet) and the heading cannot be trusted.
const FIELD_MIN_UT := 15.0
const FIELD_MAX_UT := 80.0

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
## At 2 m a walker (about 1.3 m/s) was only redrawn every other fix.
const DEVICE_MOVE_M := 1.0
## How often the phone's latest fix is read. The phone reports once a second;
## reading only once a second as well added up to a second of delay.
const DEVICE_POLL_S := 0.25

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
var _status_text := "Finding you..."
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
var _loc_off := false
var _loc_poll_s := 0.0
var _fallback_done := false
var _grace_started := false
## Last time the phone delivered a fix good enough to use.
var _last_good_ms := 0
## The phone is delivering fixes, but all of them fail MAX_ACC_M.
var _weak := false
## Walking speed (m/s) and direction (deg, -1 unknown) from the last fixes.
var _speed_mps := 0.0
var _course_deg := -1.0
var _dr = Filters.DeadReckoner.new()
var _dr_active := false
var _dr_origin := Vector2.ZERO
var _dr_acc := 0.0
var _dr_shown := Vector2.ZERO
var _compass_bad := false
var _compass_check_s := 0.0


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
		_status("Finding you...")
		if _loc_running:
			_start_grace_timer()
		return
	_start_fallback()


func _start_grace_timer() -> void:
	if _grace_started or _fallback_done or _device_live():
		return
	_grace_started = true
	get_tree().create_timer(DEVICE_GRACE_S).timeout.connect(_start_fallback)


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
			_loc_poll_s = DEVICE_POLL_S
			_poll_device()
		if _fix.get("source", "") in [SOURCE_DEVICE, SOURCE_DR] \
				and Time.get_ticks_msec() - _last_good_ms > DR_AFTER_MS:
			_dead_reckon(delta)
	_compass_check_s -= delta
	if _compass_check_s <= 0.0:
		_compass_check_s = 1.0
		_check_compass()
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


## Walking direction while the walker is really moving (a fresh fix and at
## least 0.8 m/s), else -1: standing still, the compass is the better guide.
func moving_course() -> float:
	if _course_deg < 0.0 or _speed_mps < 0.8 or Time.get_ticks_msec() - _last_good_ms > 2500:
		return -1.0
	return _course_deg


## "dr" while dead reckoning, "weak" while poor fixes are being dropped, else "".
func signal_state() -> String:
	if _dr_active:
		return "dr"
	return "weak" if _weak else ""


## Carries the position forward on steps and heading while no good fix comes
## in. Steers by the compass, or the last walking direction without one.
func _dead_reckon(delta: float) -> void:
	if not _dr_active:
		_dr_active = true
		_dr.reset()
		_dr_shown = Vector2.ZERO
		_dr_origin = Vector2(float(_fix["lat"]), float(_fix["lng"]))
		_dr_acc = float(_fix.get("accuracy_m", accuracy_m))
		_status("GPS signal lost - your location may not be exact")
	var dir := _device_heading_deg if _device_heading_deg >= 0.0 else _course_deg
	var off: Vector2 = _dr.update(Input.get_accelerometer().length(), dir,
		_speed_mps, delta)
	# publish only on a visible move (each publish re-checks the route), but
	# always once so the UI learns it is on dead reckoning
	if _fix.get("source", "") == SOURCE_DR and off.distance_to(_dr_shown) < 1.0:
		return
	_dr_shown = off
	var lat := _dr_origin.x + off.y / Filters.PositionFilter.M_PER_DEG_LAT
	var lng := _dr_origin.y + off.x / (Filters.PositionFilter.M_PER_DEG_LAT
		* cos(deg_to_rad(_dr_origin.x)))
	_publish(lat, lng, _dr_acc + off.length() * DR_DRIFT_FRAC, SOURCE_DR, "dead reckoning")


## Asks for a calibration when the sensor itself says its heading is poor, or
## the magnetic field is far from Earth's (steel, a magnet in a phone case).
func _check_compass() -> void:
	var bad := false
	if _device != null:
		var level: int = _device.accuracy()
		bad = level >= 0 and level <= 1  # SENSOR_STATUS_UNRELIABLE / _LOW
	var field := Input.get_magnetometer().length()
	if field > 0.0 and (field < FIELD_MIN_UT or field > FIELD_MAX_UT):
		bad = true
	if bad != _compass_bad:
		_compass_bad = bad
		compass_unreliable.emit(bad)


## Short human label for the current fix, e.g. "GPS on | within 8 m".
func describe_fix() -> String:
	if not bool(_fix.get("valid", false)):
		return "No GPS location yet"
	var tag := "GPS on"
	match str(_fix.get("source", "")):
		SOURCE_DEMO:
			tag = "Test GPS"
		SOURCE_API:
			tag = "GPS rough"
		SOURCE_MANUAL:
			tag = "GPS set"
		SOURCE_DR:
			tag = "No GPS - guessing"
	var acc := float(_fix.get("accuracy_m", 0.0))
	if acc > 0.0:
		tag += " | within " + CampusData.format_distance(acc)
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
	if OS.request_permissions() or bool(_loc.call("hasLocationPermission")):
		_restart_location()
	return true


## Android blocks a listener registered while Location is off and never lets it
## resume, so turning Location on left the app stuck on the demo spot until a
## force close. The plugin outlives this scene, so only a new listener is safe.
func _restart_location() -> void:
	_loc.call("stopLocation")
	_loc_running = bool(_loc.call("startLocation"))


func _on_permission_result(permission: String, granted: bool) -> void:
	if not permission.ends_with("LOCATION") or _loc == null:
		return
	if granted:
		_loc_denied = false
		_restart_location()
		_start_grace_timer()
	elif not bool(_loc.call("hasLocationPermission")):
		_loc_denied = true
		_status("WayFinder is not allowed to use your location")
		_start_fallback()


## Every DEVICE_POLL_S: forwards a new phone fix, or says why there is none.
func _poll_device() -> void:
	var loc_on := bool(_loc.call("isLocationEnabled"))
	if loc_on and _loc_off:
		_restart_location()
	_loc_off = not loc_on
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
	var fix_ms := Time.get_ticks_msec() - age
	# A poor satellite lock jumps tens of metres; once there is a position to
	# keep, drop such fixes (dead reckoning bridges the gap if it lasts). Once no
	# good fix has come for DEVICE_STALE_MS the kept position is staler than a
	# rough fix, so rough ones are taken again (indoors, or reopened elsewhere).
	if acc > MAX_ACC_M and _pos_filter.has_estimate() \
			and Time.get_ticks_msec() - _last_good_ms < DEVICE_STALE_MS:
		if not _weak:
			_weak = true
			_status("GPS signal weak - skipped a reading that was off by up to %d m" % int(acc))
		return
	if _weak:
		_weak = false
		_status(describe_fix())
	if absi(fix_ms - _last_fix_ms) > 150:
		_last_good_ms = Time.get_ticks_msec()
	# Blend with the running estimate (accuracy-weighted Kalman step) so a
	# single noisy fix cannot throw the dot, the route start or the arrival
	# check several metres sideways. The fix time is the phone's, not ours.
	# The poll runs every second whether or not the phone has a new fix; the
	# same fix fed twice would make the filter overconfident, so reuse it.
	var prev_ms := _last_fix_ms
	var prev := Vector2(_smoothed.x, _smoothed.y)
	if absi(fix_ms - _last_fix_ms) > 150 or not _pos_filter.has_estimate():
		_last_fix_ms = fix_ms
		_smoothed = _pos_filter.update(lat, lng, acc, fix_ms)
		_track_motion(prev, prev_ms, fix_ms)
	var smoothed: Vector3 = _smoothed
	lat = smoothed.x
	lng = smoothed.y
	acc = smoothed.z
	if _dr_active:
		_dr_active = false  # a good fix is back: it replaces the estimate
		_status("GPS signal is back")
	elif _fix.get("source", "") == SOURCE_DEVICE and data != null:
		var moved := data.geo_to_px(lat, lng).distance_to(
			data.geo_to_px(float(_fix["lat"]), float(_fix["lng"]))) * data.metres_per_pixel()
		var acc_change := absf(acc - float(_fix.get("accuracy_m", acc)))
		if moved < DEVICE_MOVE_M and acc_change < DEVICE_MOVE_M:
			_fix["at_ms"] = Time.get_ticks_msec()
			return
	_publish(lat, lng, acc, SOURCE_DEVICE, str(_loc.call("getLocationProvider")))


## Walking speed and direction from consecutive smoothed fixes, for dead
## reckoning and the on-path arrow. Under 1 m of movement the direction is noise.
func _track_motion(prev: Vector2, prev_ms: int, now_ms: int) -> void:
	var dt := float(now_ms - prev_ms) / 1000.0
	if prev == Vector2.ZERO or dt <= 0.0 or dt > 10.0:
		return
	var m := Filters.PositionFilter.M_PER_DEG_LAT
	var d := Vector2((_smoothed.y - prev.y) * m * cos(deg_to_rad(prev.x)),
		(_smoothed.x - prev.x) * m)
	_speed_mps = lerpf(_speed_mps, d.length() / dt, 0.5)
	if d.length() >= 1.0:
		_course_deg = fposmod(rad_to_deg(atan2(d.x, d.y)), 360.0)


## True while the phone's own fix is current; IP / demo answers then stand down.
func _device_live() -> bool:
	return _fix.get("source", "") in [SOURCE_DEVICE, SOURCE_DR] \
		and Time.get_ticks_msec() - int(_fix.get("at_ms", 0)) < DEVICE_STALE_MS


# ---------------------------------------------------------------------- api --

func _ask_provider() -> void:
	_provider = 0
	_status("Finding you...")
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
	_status("Waiting for GPS...")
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
			var feed_acc := float(d.get("accuracy_m", accuracy_m))
			if feed_acc > MAX_ACC_M and _fix.get("source", "") == SOURCE_FEED:
				return  # poor lock: keep the last good feed fix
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
	if source not in [SOURCE_DEVICE, SOURCE_MANUAL, SOURCE_DR] and _device_live():
		return
	heading_deg = _effective_heading()
	_fix = {
		"valid": true, "lat": lat, "lng": lng, "accuracy_m": acc,
		"source": source, "place": place, "at_ms": Time.get_ticks_msec(),
		"heading_deg": heading_deg, "course_deg": _course_deg,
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
