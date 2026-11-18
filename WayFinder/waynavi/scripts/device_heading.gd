extends Node
## Where the compass gets a real heading: the phone's magnetometer.
##
## Stock Godot exposes no sensors, so the reading comes from the WayFinderSensors
## Android plugin (addons/wayfinder_sensors/) when that plugin is compiled into
## the export. If it is not there this reports `available == false` and the
## compass falls back to the destination bearing on its own.
##
## The plugin contract, so the Java side stays a drop-in:
##   singleton name  "WayFinderSensors"
##   startSensors()  begin listening to the rotation vector (idempotent)
##   stopSensors()   stop listening
##   getHeading()    degrees clockwise from north, or -1 while it has no reading
##
## `--heading-sim=DEG` fakes one so the device path can be exercised on a desktop.

const PLUGIN_NAME := "WayFinderSensors"

var available := false
## "plugin" | "sim" | "none"
var source := "none"
## Why a heading is missing, for the tooltip.
var detail := "no sensor plugin"

var _singleton: Object = null
var _sim_deg := -1.0
var _last_deg := -1.0


func setup(args: PackedStringArray = PackedStringArray()) -> void:
	for a in args:
		if a.begins_with("--heading-sim="):
			_sim_deg = fposmod(a.substr(14).to_float(), 360.0)
			available = true
			source = "sim"
			detail = "simulated heading"
			_last_deg = _sim_deg
	if available:
		return
	if Engine.has_singleton(PLUGIN_NAME):
		_singleton = Engine.get_singleton(PLUGIN_NAME)
		if _singleton != null:
			available = true
			source = "plugin"
			detail = "phone magnetometer"
			# Like the GPS side, do not gate on has_method(): Godot wraps a Java
			# plugin in a JNISingleton, which reports false for every Java method
			# even though they are callable. The singleton's presence is enough.
			_singleton.call("startSensors")


## Degrees clockwise from north, or -1 when the device has no reading yet.
func poll() -> float:
	if _sim_deg >= 0.0:
		return _sim_deg
	if _singleton == null:
		return -1.0
	var h := float(_singleton.call("getHeading"))
	if is_nan(h) or h < 0.0:
		return -1.0
	_last_deg = fposmod(h, 360.0)
	return _last_deg


## Android sensor accuracy: 0 unreliable, 1 low, 2 medium, 3 high; -1 unknown.
func accuracy() -> int:
	if _singleton == null:
		return -1
	return int(_singleton.call("getHeadingAccuracy"))


func last_heading() -> float:
	return _last_deg


func stop() -> void:
	if _singleton != null:
		_singleton.call("stopSensors")


func status_text() -> String:
	if not available:
		return "no sensor plugin"
	return detail
