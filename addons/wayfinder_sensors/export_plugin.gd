@tool
extends EditorPlugin

## WayFinder Sensors - packaging half of the Android compass plugin.
##
## The runtime half is a tiny Java library (android/plugin/, built into
## bin/wayfinder_sensors.aar) that reports the phone's compass heading. This
## script only tells the Android exporter to bundle that aar; without it the
## plugin never reaches the APK and the compass stays on its "to <destination>"
## mode.
##
## Requires an Android export preset with Gradle Build enabled (Godot 4.2+ v2
## plugins are packaged through Gradle).


var export_plugin: AndroidExportPlugin


func _enter_tree() -> void:
	export_plugin = AndroidExportPlugin.new()
	add_export_plugin(export_plugin)


func _exit_tree() -> void:
	remove_export_plugin(export_plugin)
	export_plugin = null


class AndroidExportPlugin extends EditorExportPlugin:
	var _plugin_name := "WayFinderSensors"

	func _supports_platform(platform: EditorExportPlatform) -> bool:
		return platform is EditorExportPlatformAndroid

	## Paths are relative to the project's addons directory.
	func _get_android_libraries(_platform: EditorExportPlatform, _debug: bool) -> PackedStringArray:
		return PackedStringArray(["wayfinder_sensors/bin/wayfinder_sensors.aar"])

	func _get_name() -> String:
		return _plugin_name
