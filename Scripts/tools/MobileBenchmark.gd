# Scripts/tools/MobileBenchmark.gd
# A benchmark of the real scenes, for tuning the phone build. It opens each scene, turns the camera
# through a few views, and measures the frame rate, the frame time, how long the scripts take, draw
# calls and memory. Some runs switch one thing off (scripts, 3D resolution, outdoor scenery, the touch
# text rewriter) so the difference shows where the time goes.
#
# Start it on a phone over USB (nothing saves to progress):
#   adb shell am start -n com.example.wayquest/com.godot.game.GodotApp --esa command_line_params "--benchmark"
# Results: on screen, in logcat (adb logcat -s godot), and in user://benchmark.json.
extends Node

const WARMUP := 3.0
const MEASURE := 8.0
const BASE := "res://scenes/COC_1/COC_Base.tscn"
const SERVER := "res://scenes/ServerScene.tscn"

# [name, scene, mode, tweak]
const RUNS := [
	["menu", "res://scenes/panomenu.tscn", "", ""],
	["free_build", BASE, "free", ""],
	["free_build_scale_50", BASE, "free", "scale_50"],
	["free_build_scale_100", BASE, "free", "scale_100"],
	["free_build_3d_off", BASE, "free", "3d_off"],
	["free_build_ui_off", BASE, "free", "ui_off"],
	["free_build_physics_off", BASE, "free", "physics_off"],
	["free_build_glow_on", BASE, "free", "glow_on"],
	["free_build_room_lights_full", BASE, "free", "room_lights_full"],
	["free_build_full_shading", BASE, "free", "full_shading"],
	["free_build_scale_40", BASE, "free", "scale_40"],
	["free_build_scripts_off", BASE, "free", "scripts_off"],
	["free_build_no_text_rewriter", BASE, "free", "no_rewriter"],
	["free_build_no_outdoor", BASE, "free", "no_outdoor"],
	["free_build_outdoor_3d", BASE, "free", "outdoor_3d"],
	["free_build_post_off", BASE, "free", "post_off"],
	["free_build_shadows_off", BASE, "free", "shadows_off"],
	["free_build_lab_pcs_off", BASE, "free", "lab_pcs_off"],
	["coc_1_1", BASE, "mission:11", ""],
	["coc_1_1_scripts_off", BASE, "mission:11", "scripts_off"],
	["coc_4_4", BASE, "mission:44", ""],
	["coc_4_4_scripts_off", BASE, "mission:44", "scripts_off"],
	["server_3_1", SERVER, "mission:31", ""],
	["server_3_1_scripts_off", SERVER, "mission:31", "scripts_off"],
	["server_3_1_3d_off", SERVER, "mission:31", "3d_off"],
	["random_quest", BASE, "random", ""],
	["random_quest_scripts_off", BASE, "random", "scripts_off"],
	["random_quest_no_people", BASE, "random", "no_people"],
]
## Frames slower than these are the stutters a player feels (33 ms = a frame at 30 fps).
const HITCH_MS := 33.4
const BIG_HITCH_MS := 50.0
## Plain names for the report's list of what costs the most.
const SUSPECTS := {
	"scale_100": "full 3D resolution", "scale_50": "3D resolution at 50%", "scale_40": "3D resolution at 40%",
	"3d_off": "all 3D drawing", "ui_off": "the on-screen interface", "physics_off": "physics",
	"glow_on": "glow effect", "room_lights_full": "room lights at full reach", "full_shading": "full material shading",
	"scripts_off": "game scripts", "no_text_rewriter": "touch text rewriter", "no_outdoor": "everything outside the windows",
	"outdoor_3d": "outside as real 3D instead of pictures", "post_off": "edge smoothing and sharpening pass",
	"shadows_off": "light shadows", "lab_pcs_off": "the 8 lab PCs", "no_people": "people (classmates, walkers, quest giver)",
}

var _results: Array = []
var _layer: CanvasLayer
var _text: RichTextLabel
var _scroll: ScrollContainer
var _following := true
var _frames: PackedFloat32Array = PackedFloat32Array()
var _measuring := false
var _tuner: Node = null
var _running := false
var _cap := 60
var _abort := false
var _touched := false
var _notice: PanelContainer = null
var _notice_quiet_until := 0
var _notice_continue: Button = null
var _notice_exit: Button = null
## "current": the player's graphics setting, with the diagnostic runs.  "all": the main scenes at
## every level, Low to Ultra, and which level the device holds 60 fps at.
var mode := "current"
const ALL_SCENES := [["free_build", BASE, "free"], ["coc_1_1", BASE, "mission:11"], ["coc_4_4", BASE, "mission:44"], ["server_3_1", SERVER, "mission:31"], ["random_quest", BASE, "random"]]
const LEVEL_NAMES := ["Low", "Medium", "High", "Ultra"]
var _errors: Array = []        # [run, kind, text] from the engine's log while the benchmark runs
var _errors_run := "start"
var _logger: Logger = null


## The error finder: every error and warning the engine reports during the runs, with the run it
## happened in (scripts, shaders, missing files, the GPU driver).
class BenchLogger extends Logger:
	var bench: Object
	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		var kind: String = ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"][clampi(error_type, 0, 3)]
		var text := (rationale if rationale != "" else code) + "  (" + file.get_file() + ":" + str(line) + " " + function + ")"
		bench.call_deferred("_add_error", kind, text)
	func _log_message(_message: String, _error: bool) -> void:
		pass


func _add_error(kind: String, text: String) -> void:
	_errors.append([_errors_run, kind, text])
var _tuner_scale := 1.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 2000
	add_child(_layer)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	bg.custom_minimum_size.x = 640
	bg.mouse_filter = Control.MOUSE_FILTER_PASS
	_layer.add_child(bg)
	var scroll := ScrollContainer.new()
	scroll.name = "ReportScroll"
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 16
	scroll.offset_top = 12
	scroll.offset_bottom = -80
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.scroll_deadzone = 12
	bg.add_child(scroll)
	_scroll = scroll
	_text = RichTextLabel.new()
	_text.fit_content = true
	_text.scroll_active = false
	_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_text.add_theme_font_size_override("normal_font_size", 18)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	scroll.add_child(_text)
	_run.call_deferred()


func _process(delta: float) -> void:
	if _measuring:
		_frames.append(delta * 1000.0)


func _log(s: String) -> void:
	print("[BENCH] ", s)
	_text.append_text(s + "\n")
	if _following and _scroll:
		_scroll.set_deferred("scroll_vertical", 1000000)


func _run() -> void:
	var g = get_node("/root/Global")
	g.benchmark_mode = true
	var quiz := get_node_or_null("/root/QuizScheduler")
	if quiz:
		quiz.set("enabled", false)
	var info := OS.get_memory_info()
	_log("WayQuest benchmark  %s %s  %s  %d cores  RAM %d MB  screen %s" % [OS.get_model_name(), OS.get_name(), RenderingServer.get_video_adapter_name(), OS.get_processor_count(), int(info.get("physical", 0) / 1048576), str(DisplayServer.screen_get_size())])
	var tuner := get_node_or_null("/root/LoadingScreen/MobileTuner")
	_tuner = tuner
	_log("tuner: %s" % ("tier %s, 3D scale %.2f, fps cap %d" % [tuner.tier, tuner.scale, Engine.max_fps] if tuner else "off (PC)"))
	_log("graphics setting: %s   window %s   3D %s" % [["Low", "Medium", "High", "Ultra"][clampi(int(g.graphics_quality), 0, 3)], str(get_tree().root.size), str(Vector2i(Vector2(get_tree().root.size) * get_tree().root.scaling_3d_scale))])
	# No frame cap while measuring, so the runs show how fast the device really goes; the tuner keeps
	# its settings but does not change the 3D resolution in the middle of a run.
	var cap := Engine.max_fps
	_cap = cap
	Engine.max_fps = 0
	if tuner:
		tuner.call("_apply_level")      # the level's own 3D scale, even when started before the tuner ran
		_tuner_scale = tuner.scale
		tuner.set("_settle", 1.0e9)
	RenderingServer.viewport_set_measure_render_time(get_tree().root.get_viewport_rid(), true)
	_logger = BenchLogger.new()
	_logger.bench = self
	OS.add_logger(_logger)
	_log("uncapped. ms per frame: frame = all, proc = game code, phys = physics, setup = render setup (CPU), rcpu/rgpu = drawing (CPU/GPU)")
	_log_device("start")
	_running = true
	await _warm_up()
	_log("mode: %s" % ("every graphics level, Low to Ultra" if mode == "all" else "the current graphics setting"))
	for run in _runs():
		if _abort:
			break
		await _one(run)
	_running = false
	if _notice:
		_notice.visible = false
	if _abort:
		_end_aborted()
		return
	Engine.max_fps = cap
	if tuner:
		tuner.set("scale", _tuner_scale)
		tuner.set("_settle", 0.0)
	if mode == "optimize":
		_pick_level()
	elif mode == "all":
		_levels_summary()
	else:
		_verdict()
	OS.remove_logger(_logger)
	_report_errors()
	_log("DONE. Save keeps this report on the device; Done closes it.")
	g.benchmark_mode = false
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")     # the report stays on screen until Done
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.position = Vector2(16, get_viewport().get_visible_rect().size.y - 70)
	_layer.add_child(row)
	var save := Button.new()
	save.name = "SaveBenchmark"
	save.text = "  Save  "
	save.custom_minimum_size = Vector2(160, 52)
	UITheme.button(save, &"primary", 16)
	save.pressed.connect(func():
		Global.play_click()
		save.text = "  Saved ✓  " if _save_report() else "  Could not save  ")
	row.add_child(save)
	var done := Button.new()
	done.name = "DoneBenchmark"
	done.text = "  Done  "
	done.custom_minimum_size = Vector2(160, 52)
	UITheme.button(done, &"secondary", 16)
	done.pressed.connect(func():
		Global.play_click()
		queue_free())
	row.add_child(done)
	_following = false      # the finished report stays where the reader scrolls it
	_text.mouse_filter = Control.MOUSE_FILTER_PASS


func _set_mode(mode: String) -> void:
	var g = get_node("/root/Global")
	g.reset_mode_states()
	g.skip_mission_intro = true
	if mode == "free":
		g.is_free_build = true
	elif mode == "random":
		g.is_free_build = true
		g.is_random_quest = true
	elif mode.begins_with("mission:"):
		g.practice_mode = true          # nothing counts toward progress
		g.practice_guide = true
		g.active_simulator_quest = int(mode.substr(8))
		g.is_pc_quest_mode = true


func _one(run: Array) -> void:
	var name: String = run[0]
	_set_mode(run[2])
	var level_before := int(get_node("/root/Global").graphics_quality)
	if String(run[3]).begins_with("level:"):
		get_node("/root/Global").graphics_quality = int(String(run[3]).substr(6))
	_errors_run = name
	if run[3] == "full_shading" and _tuner:
		_tuner.set("keep_full_shading", true)
	if run[3] == "outdoor_3d" and _tuner:
		_tuner.set("keep_outdoor", true)
	var t0 := Time.get_ticks_msec()
	get_tree().change_scene_to_file(run[1])
	await get_tree().process_frame
	await get_tree().process_frame
	var load_ms := Time.get_ticks_msec() - t0
	get_tree().paused = false
	var root := get_tree().root
	var scale_before := root.scaling_3d_scale
	_tweak(run[3], true)
	await get_tree().create_timer(WARMUP if mode != "optimize" else 2.0, true, false, true).timeout
	get_tree().paused = false
	var cam := root.get_camera_3d()
	var start_yaw := cam.global_rotation.y if cam else 0.0
	_frames.clear()
	var script_ms := 0.0
	var phys_ms := 0.0
	var setup_ms := 0.0
	var rcpu := 0.0
	var rgpu := 0.0
	var vp_rid := root.get_viewport_rid()
	var draws := 0.0
	var prims := 0.0
	var samples := 0
	_measuring = true
	var t := 0.0
	var measure := MEASURE if mode != "optimize" else 4.0
	while t < measure and not _abort:
		# The camera keeps turning, one full circle over the run, like a player looking around
		if cam and is_instance_valid(cam):
			cam.global_rotation.y = start_yaw + t / measure * TAU
		await get_tree().process_frame
		t += root.get_process_delta_time()
		script_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys_ms += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		setup_ms += RenderingServer.get_frame_setup_time_cpu()
		rcpu += RenderingServer.viewport_get_measured_render_time_cpu(vp_rid)
		rgpu += RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		samples += 1
	_measuring = false
	get_node("/root/Global").graphics_quality = level_before
	if _tuner:
		_tuner.set("keep_full_shading", false)
		_tuner.set("keep_outdoor", false)
	# What was on screen, to check the run (adb shell run-as <package> ls files)
	var shot := get_viewport().get_texture().get_image()
	if shot:
		shot.resize(shot.get_width() / 3, shot.get_height() / 3)
		shot.save_jpg("user://bench_%s.jpg" % name, 0.7)
	_tweak(run[3], false)
	root.scaling_3d_scale = scale_before
	var sorted := _frames.duplicate()
	sorted.sort()
	var avg := 0.0
	for v in _frames:
		avg += v
	avg /= maxf(1.0, _frames.size())
	var p99: float = sorted[int(sorted.size() * 0.99)] if sorted.size() > 0 else 0.0
	var hitches := 0
	var big_hitches := 0
	for v in _frames:
		if v > HITCH_MS:
			hitches += 1
		if v > BIG_HITCH_MS:
			big_hitches += 1
	var dev := _device()
	var r := {
		"name": name,
		"load_ms": load_ms,
		"fps": snappedf(1000.0 / maxf(avg, 0.001), 0.1),
		"frame_ms": snappedf(avg, 0.1),
		"worst_1pct_ms": snappedf(p99, 0.1),
		"process_ms": snappedf(script_ms / maxf(1, samples), 0.1),
		"physics_ms": snappedf(phys_ms / maxf(1, samples), 0.1),
		"render_setup_ms": snappedf(setup_ms / maxf(1, samples), 0.1),
		"render_cpu_ms": snappedf(rcpu / maxf(1, samples), 0.1),
		"render_gpu_ms": snappedf(rgpu / maxf(1, samples), 0.1),
		"scale_3d": snappedf(root.scaling_3d_scale, 0.01),
		"draw_calls": int(draws / maxf(1, samples)),
		"primitives_k": int(prims / maxf(1, samples) / 1000.0),
		"video_mb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"static_mb": int(OS.get_static_memory_usage() / 1048576.0),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
		"objects_drawn": int(Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)),
		"texture_mb": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0),
		"hitches": hitches,
		"big_hitches": big_hitches,
		"frames": _frames.size(),
		"battery": dev.get("battery", -1),
		"battery_c": dev.get("battery_c", -1.0),
		"cpu_c": dev.get("cpu_c", -1.0),
		"gpu_c": dev.get("gpu_c", -1.0),
	}
	if _touched:
		r["touched"] = true      # someone touched the screen during this run: its numbers may be off
		_touched = false
	_results.append(r)
	_log("%-26s fps %5.1f frame %5.1f worst %5.1f stutters %d/%d | proc %4.1f phys %4.1f rcpu %4.1f | draws %3d tris %4dk scale %.2f vram %dMB load %dms | %s" % [name, r["fps"], r["frame_ms"], r["worst_1pct_ms"], hitches, big_hitches, r["process_ms"], r["physics_ms"], r["render_cpu_ms"], r["draw_calls"], r["primitives_k"], r["scale_3d"], r["video_mb"], load_ms, _device_text(dev)])


## One thing off for a run, to see what it costs.
func _tweak(what: String, on: bool) -> void:
	var scene := get_tree().current_scene
	match what:
		"scale_50", "scale_100", "scale_40":
			var s := ({"scale_50": 0.5, "scale_100": 1.0, "scale_40": 0.4}[what] as float) if on else _tuner_scale
			get_tree().root.scaling_3d_scale = s
			if _tuner:
				_tuner.set("scale", s)
		"3d_off":
			get_tree().root.disable_3d = on
		"ui_off":
			if scene:
				for layer in scene.find_children("*", "CanvasLayer", true, false):
					(layer as CanvasLayer).visible = not on
		"physics_off":
			PhysicsServer3D.set_active(not on)
		"glow_on":
			if _tuner:
				_tuner.set("keep_glow", on)
				_tuner.call("_calm_environment")
		"room_lights_full":
			if scene:
				for l in scene.find_children("*", "OmniLight3D", true, false):
					if String(l.get_parent().name) == "RoomUpgrade":
						l.omni_range = 19.0 if on else 10.0
						l.light_energy = 0.75 if on else 0.9
		"scripts_off":
			if scene:
				scene.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT
		"no_rewriter":
			var rw := get_node("/root/Global").find_child("*TouchText*", true, false)
			for c in get_node("/root/Global").get_children():
				if c.get_script() and String(c.get_script().resource_path).ends_with("TouchTextRewriter.gd"):
					rw = c
			if rw:
				rw.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_ALWAYS
		"no_outdoor":
			if scene:
				for n in scene.find_children("*Outdoor*", "Node3D", true, false):
					(n as Node3D).visible = not on
				var bd := scene.find_child("MobileBackdrop", true, false) as Node3D
				if bd:
					bd.visible = not on
		"post_off":
			if _tuner:
				_tuner.set("no_post", on)
		"shadows_off":
			if scene:
				for l in scene.find_children("*", "Light3D", true, false):
					if on:
						l.set_meta("bench_shadow", (l as Light3D).shadow_enabled)
						(l as Light3D).shadow_enabled = false
					elif l.has_meta("bench_shadow"):
						(l as Light3D).shadow_enabled = l.get_meta("bench_shadow")
		"lab_pcs_off":
			if scene:
				for i in range(1, 9):
					var pc := scene.find_child("pc_%d" % i, true, false) as Node3D
					if pc:
						pc.visible = not on
		"no_people":
			if scene:
				for n in scene.find_children("*", "Node3D", true, false):
					var nm := String(n.name)
					if n is LowPolyHumanoid or nm.begins_with("Walker") or nm == "RandomQuestGiver" or nm.begins_with("AmbientStudent"):
						(n as Node3D).visible = not on
						n.process_mode = Node.PROCESS_MODE_DISABLED if on else Node.PROCESS_MODE_INHERIT


## A plain reading of the runs: what limits the frame rate, and what each switch costs or saves.
func _verdict() -> void:
	var by := {}
	for r in _results:
		by[r["name"]] = r
	if not by.has("free_build"):
		return
	var base: Dictionary = by["free_build"]
	var ms: float = base["frame_ms"]
	_log("")
	_log("── RESULT (Free Build %.1f fps, %.1f ms a frame; 60 fps needs 16.7 ms) ──" % [base["fps"], ms])
	var gpu_pixels := by.has("free_build_scale_50") and float(by["free_build_scale_50"]["fps"]) > float(base["fps"]) * 1.2
	var cpu_ok := by.has("free_build_3d_off") and float(by["free_build_3d_off"]["fps"]) >= 60.0
	if cpu_ok and gpu_pixels:
		_log("Limit: the GPU, by pixels. Code and physics fit in a frame (3D off: %.0f fps)." % by["free_build_3d_off"]["fps"])
	elif cpu_ok:
		_log("Limit: the GPU, by geometry or draw calls. Code fits in a frame (3D off: %.0f fps)." % by["free_build_3d_off"]["fps"])
	else:
		_log("Limit: the CPU. Even with 3D off it runs %.0f fps." % (by["free_build_3d_off"]["fps"] if by.has("free_build_3d_off") else 0.0))
	_log("What each switch changes (ms a frame; minus = faster):")
	var rows := []
	for r in _results:
		if String(r["name"]).begins_with("free_build_"):
			rows.append([float(r["frame_ms"]) - ms, String(r["name"]).trim_prefix("free_build_"), r["fps"]])
	rows.sort_custom(func(a, b): return a[0] < b[0])
	for row in rows:
		_log("   %-18s %+6.1f ms   (%.1f fps)" % [row[1], row[0], row[2]])
	_culprits(rows, ms)
	_scene_breakdown(by)
	_stutter_report()


## The error finder's list: how many of each, then each different message once with where it came up.
func _report_errors() -> void:
	_log("")
	if _errors.is_empty():
		_log("── ERRORS: none during the runs ──")
		return
	var errs := _errors.filter(func(e): return e[1] != "WARNING")
	_log("── ERRORS: %d errors, %d warnings ──" % [errs.size(), _errors.size() - errs.size()])
	var seen := {}
	for e in _errors:
		var key: String = e[1] + e[2]
		if seen.has(key):
			seen[key][1] += 1
			continue
		seen[key] = [e, 1]
	for key in seen:
		var e: Array = seen[key][0]
		_log("   [%s] x%d in %s: %s" % [e[1], seen[key][1], e[0], e[2]])


func _runs() -> Array:
	if mode == "optimize":
		var quick := []
		for lv in 4:
			quick.append(["%s free_build" % LEVEL_NAMES[lv].to_lower(), BASE, "free", "level:%d" % lv])
		return quick
	if mode != "all":
		return RUNS
	var out := [["menu", "res://scenes/panomenu.tscn", "", ""]]
	for lv in 4:
		for s in ALL_SCENES:
			out.append(["%s %s" % [LEVEL_NAMES[lv].to_lower(), s[0]], s[1], s[2], "level:%d" % lv])
	return out


## All levels: each level's frame rate in every scene, and the highest level that holds 60 fps.
func _levels_summary() -> void:
	_log("")
	_log("── RESULT: frames a second at each graphics level (60 = smooth) ──")
	var head := "   %-8s" % "level"
	for s in ALL_SCENES:
		head += " %12s" % s[0]
	head += " %8s" % "lowest"
	_log(head)
	var best := -1
	for lv in 4:
		var line := "   %-8s" % LEVEL_NAMES[lv]
		var lowest := 9999.0
		for s in ALL_SCENES:
			var fps := 0.0
			for r in _results:
				if r["name"] == "%s %s" % [LEVEL_NAMES[lv].to_lower(), s[0]]:
					fps = r["fps"]
			lowest = minf(lowest, fps)
			line += " %12.1f" % fps
		line += " %8.1f" % lowest
		_log(line)
		if lowest >= 57.0:
			best = lv
	if best >= 0:
		_log("This device holds about 60 fps up to: %s." % LEVEL_NAMES[best])
	else:
		_log("No level holds 60 fps everywhere on this device; Low comes closest.")


## Save: the report as text and the numbers as JSON, in the app's cache folder (user://cache), where
## it can be read over USB:  adb shell run-as <package> cat files/cache/benchmark_report.txt
func _save_report() -> bool:
	DirAccess.make_dir_recursive_absolute("user://cache")
	var stamp := Time.get_datetime_string_from_system(false, true).replace(":", "-").replace(" ", "_")
	var text := _text.get_parsed_text()
	var data := {"device": OS.get_model_name(), "gpu": RenderingServer.get_video_adapter_name(), "mode": mode, "time": stamp, "runs": _results, "errors": _errors}
	var ok := true
	for p in ["user://cache/benchmark_report.txt", "user://cache/benchmark_%s.txt" % stamp]:
		var f := FileAccess.open(p, FileAccess.WRITE)
		if f == null:
			ok = false
			continue
		f.store_string(text)
		f.close()
	var j := FileAccess.open("user://cache/benchmark.json", FileAccess.WRITE)
	if j:
		j.store_string(JSON.stringify(data, "  "))
		j.close()
	else:
		ok = false
	return ok


# ------------------------------------------------------------------------------
# While it runs nothing in the game can be touched; a touch asks Continue or Exit
# ------------------------------------------------------------------------------

## The benchmark is the last node under the root, so it sees input first and keeps it from the game.
## The notice's buttons are checked here by position, since the game's interface gets nothing.
func _input(event: InputEvent) -> void:
	if not _running:
		return
	get_viewport().set_input_as_handled()
	var pressed := (event is InputEventScreenTouch or event is InputEventMouseButton or event is InputEventKey or event is InputEventJoypadButton) and event.is_pressed() and not event.is_echo()
	if not pressed:
		return
	if event is InputEventMouseButton and event.device == InputEvent.DEVICE_ID_EMULATION:
		return      # the copy of a touch the engine makes for the mouse: the touch itself counts
	if Time.get_ticks_msec() < _notice_quiet_until:
		return      # the finger that just pressed Continue
	if _notice and _notice.visible:
		if event is InputEventScreenTouch or event is InputEventMouseButton:
			var at: Vector2 = event.position
			if _notice_continue.get_global_rect().has_point(at):
				Global.play_click()
				_notice.visible = false
				_notice_quiet_until = Time.get_ticks_msec() + 400
			elif _notice_exit.get_global_rect().has_point(at):
				Global.play_click()
				_notice.visible = false
				_abort = true
		return
	_touched = true
	_show_notice()


func _show_notice() -> void:
	if _notice == null:
		_notice = PanelContainer.new()
		_notice.name = "BenchmarkNotice"
		_notice.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_notice.add_theme_stylebox_override("panel", UITheme.panel(14))
		_notice.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
		_notice.grow_horizontal = Control.GROW_DIRECTION_BOTH
		_notice.grow_vertical = Control.GROW_DIRECTION_BOTH
		_layer.add_child(_notice)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 12)
		v.custom_minimum_size.x = 460
		_notice.add_child(v)
		v.add_child(UITheme.label("Benchmark in progress", 18, UITheme.ACCENT))
		var msg := UITheme.label("Please don't touch the screen while the benchmark runs. It plays and measures the game by itself, and touching it can change the results.\n\nDo you want to continue the benchmark?", 14, UITheme.TEXT)
		msg.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		msg.custom_minimum_size.x = 460
		v.add_child(msg)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 12)
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(row)
		_notice_continue = Button.new()
		_notice_continue.name = "NoticeContinue"
		_notice_continue.text = "  Continue  "
		_notice_continue.custom_minimum_size = Vector2(180, 52)
		UITheme.button(_notice_continue, &"primary", 16)
		row.add_child(_notice_continue)
		_notice_exit = Button.new()
		_notice_exit.name = "NoticeExit"
		_notice_exit.text = "  Exit  "
		_notice_exit.custom_minimum_size = Vector2(180, 52)
		UITheme.button(_notice_exit, &"secondary", 16)
		row.add_child(_notice_exit)
		for b in [_notice_continue, _notice_exit]:
			b.mouse_filter = Control.MOUSE_FILTER_IGNORE      # pressed through _input
	_notice.visible = true


## Exit: the settings the benchmark changed go back, and the game returns to the main menu.
func _end_aborted() -> void:
	Engine.max_fps = _cap
	if _tuner:
		_tuner.set("scale", _tuner_scale)
		_tuner.set("_settle", 0.0)
		_tuner.set("keep_full_shading", false)
		_tuner.set("keep_glow", false)
	if _logger:
		OS.remove_logger(_logger)
	get_tree().root.disable_3d = false
	PhysicsServer3D.set_active(true)
	print("[BENCH] stopped by the player")
	var g = get_node("/root/Global")
	g.benchmark_mode = false
	g.practice_mode = false
	get_tree().paused = false
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")
	queue_free()


# ------------------------------------------------------------------------------
# What the frame drop comes from
# ------------------------------------------------------------------------------

## The biggest costs in Free Build, in plain words: what switching each thing off saves.
func _culprits(rows: Array, base_ms: float) -> void:
	_log("")
	_log("── WHAT COSTS THE MOST (Free Build; turning it off saves) ──")
	var shown := 0
	for row in rows:
		var key: String = row[1]
		if float(row[0]) >= -0.3 or key.begins_with("scale_") or key == "3d_off":
			continue        # resolution and "3D off" are reference runs, not something to remove
		_log("   %d. %-44s %.1f ms  (%.0f fps -> %.0f fps)" % [shown + 1, SUSPECTS.get(key, key), -float(row[0]), 1000.0 / base_ms, row[2]])
		shown += 1
		if shown >= 5:
			break
	if shown == 0:
		_log("   nothing switched off saves more than 0.3 ms")
	var costs := []
	for row in rows:
		var key: String = row[1]
		if float(row[0]) > 0.3 and key in ["glow_on", "room_lights_full", "full_shading", "outdoor_3d", "scale_100"]:
			costs.append("%s +%.1f ms" % [SUSPECTS.get(key, key), row[0]])
	if not costs.is_empty():
		_log("   Already saved by the phone settings: " + ", ".join(PackedStringArray(costs)))


## Each scene against Free Build: is the extra time the scene's scripts, or what it draws?
func _scene_breakdown(by: Dictionary) -> void:
	_log("")
	_log("── EACH SCENE: where its frame time goes ──")
	for s in ["coc_1_1", "coc_4_4", "server_3_1", "random_quest"]:
		if not by.has(s):
			continue
		var r: Dictionary = by[s]
		var ms := float(r["frame_ms"])
		var line := "   %-13s %5.1f fps %5.1f ms" % [s, r["fps"], ms]
		if by.has(s + "_scripts_off"):
			line += " | its scripts %4.1f ms" % (ms - float(by[s + "_scripts_off"]["frame_ms"]))
		if by.has(s + "_3d_off"):
			line += " | its 3D %4.1f ms" % (ms - float(by[s + "_3d_off"]["frame_ms"]))
		if by.has(s + "_no_people"):
			line += " | people %4.1f ms" % (ms - float(by[s + "_no_people"]["frame_ms"]))
		_log(line)
		if by.has(s + "_scripts_off") and ms - float(by[s + "_scripts_off"]["frame_ms"]) > 2.0:
			_log("      -> the scripts of this scene are a culprit (more than 2 ms a frame)")


## Stutters: the runs where frames took longer than 33 ms (felt as a jerk), most first.
func _stutter_report() -> void:
	var list := []
	for r in _results:
		if int(r.get("hitches", 0)) > 0:
			list.append(r)
	list.sort_custom(func(a, b): return int(a["hitches"]) > int(b["hitches"]))
	_log("")
	if list.is_empty():
		_log("── STUTTERS: none (no frame over 33 ms) ──")
		return
	_log("── STUTTERS: frames over 33 ms / over 50 ms ──")
	for i in mini(6, list.size()):
		var r: Dictionary = list[i]
		_log("   %-26s %d / %d of %d frames" % [r["name"], r["hitches"], r["big_hitches"], r["frames"]])


## Every scene once at the levels being measured, unmeasured: a fresh install compiles its shaders the
## first time each thing is drawn, and that should not land on the first runs.
func _warm_up() -> void:
	var scenes := [["free", BASE], ["mission:11", BASE], ["mission:44", BASE], ["mission:31", SERVER], ["random", BASE]]
	if mode == "optimize":
		scenes = [["free", BASE]]
	var g = get_node("/root/Global")
	var before := int(g.graphics_quality)
	var levels := [before]
	if mode == "all" or mode == "optimize":
		levels = [0, 2, 3]       # vertex shading, full shading, full shading with glow
	_log("warming up (shaders compile on the first look; not measured)...")
	var t0 := Time.get_ticks_msec()
	for lv in levels:
		for s in scenes:
			if _abort:
				break
			_set_mode(s[0])
			g.graphics_quality = lv
			_errors_run = "warm-up"
			get_tree().change_scene_to_file(s[1])
			await get_tree().process_frame
			await get_tree().process_frame
			get_tree().paused = false
			var cam := get_tree().root.get_camera_3d()
			var t := 0.0
			while t < 2.5 and not _abort:
				if cam and is_instance_valid(cam):
					cam.global_rotation.y += 0.08
				await get_tree().process_frame
				t += get_tree().root.get_process_delta_time()
	g.graphics_quality = before
	_log("warm-up done in %d s" % ((Time.get_ticks_msec() - t0) / 1000))


## Battery and temperatures, read from the system files when the phone lets the app read them.
func _device() -> Dictionary:
	var out := {}
	var cap := _read_sys("/sys/class/power_supply/battery/capacity")
	if cap != "":
		out["battery"] = int(cap)
	var temp := _read_sys("/sys/class/power_supply/battery/temp")
	if temp != "":
		out["battery_c"] = float(temp) / 10.0
	var status := _read_sys("/sys/class/power_supply/battery/status")
	if status != "":
		out["charging"] = status
	var cpu := -1.0
	var gpu := -1.0
	for i in 80:
		var kind := _read_sys("/sys/class/thermal/thermal_zone%d/type" % i).to_lower()
		if kind == "":
			if i > 5:
				break
			continue
		var v := float(_read_sys("/sys/class/thermal/thermal_zone%d/temp" % i))
		if v > 1000.0:
			v /= 1000.0
		if kind.contains("cpu"):
			cpu = maxf(cpu, v)
		elif kind.contains("gpu"):
			gpu = maxf(gpu, v)
	if cpu > 0.0:
		out["cpu_c"] = cpu
	if gpu > 0.0:
		out["gpu_c"] = gpu
	return out


func _read_sys(path: String) -> String:
	if not OS.has_feature("android"):
		return ""
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return ""
	var s := f.get_as_text().strip_edges()
	f.close()
	return s


func _device_text(d: Dictionary) -> String:
	var parts := []
	if d.has("battery"):
		parts.append("bat %d%%%s" % [d["battery"], " chg" if String(d.get("charging", "")).to_lower().begins_with("charg") else ""])
	if d.has("battery_c"):
		parts.append("%.0fC" % d["battery_c"])
	if d.has("cpu_c"):
		parts.append("cpu %.0fC" % d["cpu_c"])
	if d.has("gpu_c"):
		parts.append("gpu %.0fC" % d["gpu_c"])
	return " ".join(PackedStringArray(parts)) if not parts.is_empty() else "phone state n/a"


func _log_device(when: String) -> void:
	var d := _device()
	_log("phone at %s: %s" % [when, _device_text(d)])
	if d.has("battery") and int(d["battery"]) < 30 and not String(d.get("charging", "")).to_lower().begins_with("charg"):
		_log("   note: battery under 30%; some phones slow down then, so the numbers may come out lower")


## Auto Optimize (Settings): the highest graphics level that keeps the phone smooth, saved as the
## player's setting. Smooth = about 55 fps or more in Free Build with the camera turning.
const SMOOTH_FPS := 55.0


func _pick_level() -> void:
	var g = get_node("/root/Global")
	var best := 0
	_log("")
	_log("── AUTO OPTIMIZE ──")
	for lv in 4:
		var fps := 0.0
		for r in _results:
			if r["name"] == "%s free_build" % LEVEL_NAMES[lv].to_lower():
				fps = r["fps"]
		_log("   %-7s %5.1f fps%s" % [LEVEL_NAMES[lv], fps, "  smooth" if fps >= SMOOTH_FPS else ""])
		if fps >= SMOOTH_FPS:
			best = lv
	g.graphics_quality = best
	g.save_settings()
	_log("Graphics set to %s: the highest level this phone runs smoothly. You can still change it in Settings > Graphics." % LEVEL_NAMES[best])
