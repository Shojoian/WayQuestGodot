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
	["free_build_scripts_off", BASE, "free", "scripts_off"],
	["free_build_no_text_rewriter", BASE, "free", "no_rewriter"],
	["free_build_no_outdoor", BASE, "free", "no_outdoor"],
	["coc_1_1", BASE, "mission:11", ""],
	["coc_4_4", BASE, "mission:44", ""],
	["server_3_1", SERVER, "mission:31", ""],
	["random_quest", BASE, "random", ""],
]

var _results: Array = []
var _layer: CanvasLayer
var _text: RichTextLabel
var _frames: PackedFloat32Array = PackedFloat32Array()
var _measuring := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_layer = CanvasLayer.new()
	_layer.layer = 2000
	add_child(_layer)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	bg.custom_minimum_size.x = 640
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_layer.add_child(bg)
	_text = RichTextLabel.new()
	_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_text.offset_left = 16
	_text.offset_top = 12
	_text.add_theme_font_size_override("normal_font_size", 18)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.add_child(_text)
	_run.call_deferred()


func _process(delta: float) -> void:
	if _measuring:
		_frames.append(delta * 1000.0)


func _log(s: String) -> void:
	print("[BENCH] ", s)
	_text.append_text(s + "\n")


func _run() -> void:
	var g = get_node("/root/Global")
	g.benchmark_mode = true
	var quiz := get_node_or_null("/root/QuizScheduler")
	if quiz:
		quiz.set("enabled", false)
	var info := OS.get_memory_info()
	_log("WayQuest benchmark  %s %s  %s  %d cores  RAM %d MB  screen %s" % [OS.get_model_name(), OS.get_name(), RenderingServer.get_video_adapter_name(), OS.get_processor_count(), int(info.get("physical", 0) / 1048576), str(DisplayServer.screen_get_size())])
	var tuner := get_node_or_null("/root/LoadingScreen/MobileTuner")
	_log("tuner: %s" % ("tier %s, 3D scale %.2f, fps cap %d" % [tuner.tier, tuner.scale, Engine.max_fps] if tuner else "off (PC)"))
	for run in RUNS:
		await _one(run)
	var out := {"device": OS.get_model_name(), "gpu": RenderingServer.get_video_adapter_name(), "runs": _results}
	var f := FileAccess.open("user://benchmark.json", FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(out, "  "))
		f.close()
	_log("DONE. Saved user://benchmark.json")
	g.benchmark_mode = false
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")     # results stay on screen until Close
	var close := Button.new()
	close.name = "CloseBenchmark"
	close.text = "  Close results  "
	close.custom_minimum_size = Vector2(220, 52)
	close.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	close.position = Vector2(16, get_viewport().get_visible_rect().size.y - 70)
	UITheme.button(close, &"primary", 16)
	close.pressed.connect(queue_free)
	_layer.add_child(close)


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
	var t0 := Time.get_ticks_msec()
	get_tree().change_scene_to_file(run[1])
	await get_tree().process_frame
	await get_tree().process_frame
	var load_ms := Time.get_ticks_msec() - t0
	get_tree().paused = false
	var root := get_tree().root
	var scale_before := root.scaling_3d_scale
	_tweak(run[3], true)
	await get_tree().create_timer(WARMUP, true, false, true).timeout
	get_tree().paused = false
	var cam := root.get_camera_3d()
	var start_yaw := cam.global_rotation.y if cam else 0.0
	_frames.clear()
	var script_ms := 0.0
	var draws := 0.0
	var prims := 0.0
	var samples := 0
	_measuring = true
	var t := 0.0
	while t < MEASURE:
		# Four views: turn the camera a quarter each quarter of the run
		if cam and is_instance_valid(cam):
			cam.global_rotation.y = start_yaw + floorf(t / (MEASURE / 4.0)) * PI * 0.5
		await get_tree().process_frame
		t += root.get_process_delta_time()
		script_ms += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
		samples += 1
	_measuring = false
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
	var r := {
		"name": name,
		"load_ms": load_ms,
		"fps": snappedf(1000.0 / maxf(avg, 0.001), 0.1),
		"frame_ms": snappedf(avg, 0.1),
		"worst_1pct_ms": snappedf(p99, 0.1),
		"scripts_ms": snappedf(script_ms / maxf(1, samples), 0.1),
		"draw_calls": int(draws / maxf(1, samples)),
		"primitives_k": int(prims / maxf(1, samples) / 1000.0),
		"video_mb": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"static_mb": int(OS.get_static_memory_usage() / 1048576.0),
		"nodes": int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT)),
	}
	_results.append(r)
	_log("%-28s fps %5.1f  frame %5.1fms  worst %5.1fms  scripts %4.1fms  draws %4d  tris %4dk  vram %4dMB  mem %4dMB  load %dms" % [name, r["fps"], r["frame_ms"], r["worst_1pct_ms"], r["scripts_ms"], r["draw_calls"], r["primitives_k"], r["video_mb"], r["static_mb"], load_ms])


## One thing off for a run, to see what it costs.
func _tweak(what: String, on: bool) -> void:
	var scene := get_tree().current_scene
	match what:
		"scale_50":
			if on:
				get_tree().root.scaling_3d_scale = 0.5
				var tuner := get_node_or_null("/root/LoadingScreen/MobileTuner")
				if tuner:
					tuner.set("scale", 0.5)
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
