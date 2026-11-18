extends Control

## One APK, two apps. WayFinder and WayQuest are built from their own projects as
## apps/<Name>.pck (see build_apps.ps1). Opening one loads its pack over res:// and
## re-applies the parts of its project.godot (apps/<Name>.cfg) that a pack cannot.
## Both apps use the same file paths (Global.gd, splash_screen.tscn...), so only one
## can be loaded per run: to switch apps, close the app and open it again.

const APPS := ["WayFinder", "WayQuest"]
# Dev-only editor bridge; must not run in a shipped build.
const SKIP_AUTOLOADS := ["GodotAIBridgeRuntime"]
const ORIENTATIONS := {
	"landscape": DisplayServer.SCREEN_LANDSCAPE, "portrait": DisplayServer.SCREEN_PORTRAIT,
	"reverse_landscape": DisplayServer.SCREEN_REVERSE_LANDSCAPE, "reverse_portrait": DisplayServer.SCREEN_REVERSE_PORTRAIT,
	"sensor_landscape": DisplayServer.SCREEN_SENSOR_LANDSCAPE, "sensor_portrait": DisplayServer.SCREEN_SENSOR_PORTRAIT,
	"sensor": DisplayServer.SCREEN_SENSOR,
}

@onready var _status: Label = %Status


func _ready() -> void:
	%WayFinder.pressed.connect(_open.bind("WayFinder"))
	%WayQuest.pressed.connect(_open.bind("WayQuest"))
	# Testing hook: `godot --path WayLauncher -- --open=WayQuest`
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--open="):
			_open.call_deferred(arg.trim_prefix("--open="))


func _open(app: String) -> void:
	if app not in APPS:
		_status.text = "Unknown app: %s" % app
		return
	var cfg := ConfigFile.new()
	if cfg.load("res://apps/%s.cfg" % app) != OK:
		_status.text = "%s settings are missing from this build." % app
		return
	if not ProjectSettings.load_resource_pack("res://apps/%s.pck" % app):
		_status.text = "%s is missing from this build." % app
		return
	%WayFinder.disabled = true
	%WayQuest.disabled = true
	_apply_settings(cfg)
	_add_autoloads(cfg)
	# The apps' Exit buttons call get_tree().quit(); restarting instead brings the launcher back.
	OS.set_restart_on_exit(true)
	get_tree().change_scene_to_file(cfg.get_value("application", "run/main_scene"))


func _apply_settings(cfg: ConfigFile) -> void:
	# Mirror the app's settings so its own get_setting() calls see them.
	for section in cfg.get_sections():
		if section in ["autoload", "input", "editor_plugins"]:
			continue
		for key in cfg.get_section_keys(section):
			ProjectSettings.set_setting("%s/%s" % [section, key], cfg.get_value(section, key))

	# Settings the engine only reads at startup, applied by hand.
	var root := get_tree().root
	root.content_scale_size = Vector2i(
		cfg.get_value("display", "window/size/viewport_width", 1152),
		cfg.get_value("display", "window/size/viewport_height", 648))
	root.content_scale_aspect = {"keep": Window.CONTENT_SCALE_ASPECT_KEEP, "expand": Window.CONTENT_SCALE_ASPECT_EXPAND,
		"keep_width": Window.CONTENT_SCALE_ASPECT_KEEP_WIDTH, "keep_height": Window.CONTENT_SCALE_ASPECT_KEEP_HEIGHT,
		"ignore": Window.CONTENT_SCALE_ASPECT_IGNORE}.get(cfg.get_value("display", "window/stretch/aspect", "keep"), Window.CONTENT_SCALE_ASPECT_KEEP)
	var orientation = cfg.get_value("display", "window/handheld/orientation", DisplayServer.SCREEN_LANDSCAPE)
	DisplayServer.screen_set_orientation(ORIENTATIONS.get(orientation, DisplayServer.SCREEN_LANDSCAPE) if orientation is String else orientation)
	var fps = cfg.get_value("application", "run/max_fps.mobile" if OS.has_feature("mobile") else "run/max_fps", 0)
	Engine.max_fps = fps
	var theme_path: String = cfg.get_value("gui", "theme/custom", "")
	if theme_path:
		root.theme = load(theme_path)

	if cfg.has_section("input"):
		for action in cfg.get_section_keys("input"):
			var def: Dictionary = cfg.get_value("input", action)
			if InputMap.has_action(action):
				InputMap.erase_action(action)
			InputMap.add_action(action, def.get("deadzone", 0.2))
			for event in def.get("events", []):
				InputMap.action_add_event(action, event)


## Swaps the app's autoload scripts onto the placeholder nodes declared in project.godot.
## The nodes must stay the same objects: scripts reach them through the names Godot
## bound at startup, which cannot be added later.
func _add_autoloads(cfg: ConfigFile) -> void:
	var root := get_tree().root
	var used := []
	if cfg.has_section("autoload"):
		for autoload_name in cfg.get_section_keys("autoload"):
			if autoload_name in SKIP_AUTOLOADS:
				continue
			var node := root.get_node_or_null(NodePath(autoload_name))
			if node == null:
				push_error("WayLauncher: %s has no placeholder in WayLauncher/project.godot; add one." % autoload_name)
				continue
			var path := ResourceUID.ensure_path(cfg.get_value("autoload", autoload_name).trim_prefix("*"))
			# The script analyzer reads member types from this path.
			ProjectSettings.set_setting("autoload/" + autoload_name, "*" + path)
			root.remove_child(node)
			node.set_script(load(path))
			used.append(node)
	for child in root.get_children():
		if child != self and child.get_script() in [preload("res://launcher_autoloads/node_stub.gd"), preload("res://launcher_autoloads/canvas_layer_stub.gd")]:
			child.queue_free() # placeholder the other app needs
	# Re-add in the app's own order, ahead of the main scene, so _enter_tree/_ready run like real autoloads.
	for i in used.size():
		used[i].request_ready() # must come before add_child, or _ready is skipped (the placeholder already ran it)
		root.add_child(used[i])
		root.move_child(used[i], i)
