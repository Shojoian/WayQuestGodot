# Scripts/ui/LoadingScreen.gd
# Autoload "LoadingScreen": the screen between sessions. LoadingScreen.go("res://scenes/x.tscn")
# replaces get_tree().change_scene_to_file(): when a play scene is being entered or left it loads the
# next scene in the background behind a loading screen with a tip, then fades back to the game.
# Menu-to-menu changes stay instant. Settings: Loading tips.
extends CanvasLayer

const MIN_SECONDS := 1.1
const PLAY_SCENES := ["COC_Base", "ServerScene", "tutorial", "quest", "pc_assembly", "waysimulator", "monitor_interaction", "fp_npc_demo"]

const TIPS := [
	"Always power off and unplug a PC before opening the case.",
	"Touch a metal part of the case first to discharge static electricity.",
	"RAM clicks into its slot with a firm push on both ends. Never force it.",
	"A T568B cable has the same colour order at both ends. A crossover uses T568A on one end.",
	"Orange-white, orange, green-white, blue, blue-white, green, brown-white, brown: that is T568B.",
	"The CPU cooler needs thermal paste. A small pea-sized drop is enough.",
	"Hold the cleaning spray on the cloth, not on the parts.",
	"The 5S steps: Sort, Set in order, Shine, Standardize, Sustain.",
	"A UPS keeps the PC running for a short time when the power goes out.",
	"No display? Check the monitor cable and the power cable first.",
	"One long beep and no picture often points to a RAM problem. Reseat the modules.",
	"A bootable USB drive needs an ISO image, the right partition scheme and a format such as NTFS.",
	"Set the USB drive first in the boot order if the PC does not start the installer.",
	"Press E to interact, F to use a tool, T for the workshop in Free Build, Tab to show or hide the cursor.",
	"Look at the thing you want to use. The prompt under the crosshair tells you what E will do.",
	"Every finished mission ends with a short quiz. The questions never repeat until you have seen them all.",
	"A static IP address must be unique in the network. Two devices with the same address will clash.",
	"DHCP gives out IP addresses automatically, but only after its scope is activated.",
	"ping 127.0.0.1 tests the network software of the PC itself.",
	"Create a restore point before you install drivers or change system settings.",
	"A system image backs up the whole system. A file backup only saves the files you choose.",
	"Use the sprint key (Shift) to cross the room faster, and the mouse wheel to change tools.",
	"You can change the dominant hand, view bobbing and camera shake in Settings.",
	"Stuck? Look at the instructor and press E. They repeat what to do next.",
	"Compressed air should be used in short bursts, with the can held upright.",
	"Match the connector and the port: VGA is blue, HDMI is flat and wide, RJ45 has a clip.",
]

var _root: Control
var _col: VBoxContainer
var _tip: Label
var _bar: ProgressBar
var _title: Label
var _target := ""
var _loading := false
var _shown := false
var _tuner: Node = null       # phones only: graphics set for the device (MobileTuner)


func _ready() -> void:
	layer = 1000          # above every in-game layer (task trackers 105, pause menu 150, restart overlay 200)
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build()
	_root.visible = false
	var tuner_script := load("res://Scripts/ui/MobileTuner.gd")
	if tuner_script.should_run():
		_tuner = tuner_script.new()
		add_child(_tuner)


## Change to `path`. Same result as get_tree().change_scene_to_file(path), with a loading screen
## when a play scene is involved. (The scene is loaded on the main thread: threaded loading of the
## big first-person scenes can fail to resolve their script classes.)
func go(path: String) -> void:
	if _loading or Global.benchmark_mode:
		return
	if Global.practice_mode and path.contains("panoselectmodes"):
		FreeActivities.back_to_free_build(get_tree())
		return
	var tree := get_tree()
	if DisplayServer.get_name() == "headless" or not _is_play_transition(path):
		tree.change_scene_to_file(path)
		return
	_target = path
	_loading = true
	_show("Loading…")      # phones: the graphics come from Settings (Auto Optimize there), not from each load
	var scene := tree.current_scene
	if scene:
		scene.process_mode = Node.PROCESS_MODE_DISABLED     # no input reaches the old scene meanwhile
	tree.paused = false
	var fill := create_tween()
	fill.tween_property(_bar, "value", 85.0, MIN_SECONDS)
	await tree.create_timer(MIN_SECONDS).timeout
	fill.kill()
	_bar.value = 100.0
	await tree.process_frame           # let the full bar be drawn before the load blocks the thread
	await tree.process_frame
	var packed: PackedScene = null
	if _tuner:
		packed = await _load_in_background(path)
	if packed:
		tree.change_scene_to_packed(packed)
	else:
		tree.change_scene_to_file(path)
	_loading = false
	await tree.process_frame
	await tree.process_frame
	await tree.process_frame
	_hide(false)


## Phones: the scene loads on a worker thread while this screen keeps drawing, so a slow phone does
## not freeze (Android closes apps that stop answering). null on any failure: the caller then loads
## it the usual way.
func _load_in_background(path: String) -> PackedScene:
	if ResourceLoader.load_threaded_request(path, "PackedScene", false) != OK:
		return null
	var tree := get_tree()
	var progress := []
	var waited := 0.0
	while true:
		var status := ResourceLoader.load_threaded_get_status(path, progress)
		if status == ResourceLoader.THREAD_LOAD_LOADED:
			break
		if status != ResourceLoader.THREAD_LOAD_IN_PROGRESS or waited > 180.0:
			return null
		if not progress.is_empty():
			_bar.value = 85.0 + 15.0 * float(progress[0])
		await tree.process_frame
		waited += tree.root.get_process_delta_time()
	return ResourceLoader.load_threaded_get(path) as PackedScene


func _is_play_transition(path: String) -> bool:
	for key in PLAY_SCENES:
		if path.contains(key):
			return true
	var scene := get_tree().current_scene
	if scene != null:
		var src := scene.scene_file_path
		for key in PLAY_SCENES:
			if src.contains(key):
				return true
	return false


func _show(title: String) -> void:
	# Never wider than the window, so the tip text cannot be cut off on narrow screens.
	var w := minf(560.0, get_viewport().get_visible_rect().size.x - 48.0)
	_col.offset_left = -w * 0.5
	_col.offset_right = w * 0.5
	_col.custom_minimum_size.x = w
	_tip.custom_minimum_size.x = w
	_title.text = title
	_tip.text = ""
	_tip.visible = Global.show_loading_tips
	if Global.show_loading_tips:
		var pool: Array = TIPS
		if Global.is_mobile:
			# Tips about keys and the mouse mean nothing on a phone.
			pool = TIPS.filter(func(t): return not (t.contains("Press E") or t.contains("key") or t.contains("mouse") or t.contains("(Shift)")))
		_tip.text = "TIP   " + String(pool[randi() % pool.size()])
	_bar.value = 0.0
	_root.modulate.a = 0.0
	_root.visible = true
	create_tween().tween_property(_root, "modulate:a", 1.0, 0.15)
	_shown = true


func _hide(immediate: bool) -> void:
	if not _shown:
		return
	_shown = false
	if immediate:
		_root.visible = false
		return
	var tw := create_tween()
	tw.tween_property(_root, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func(): _root.visible = false)


func _build() -> void:
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_root)

	var bg := ColorRect.new()
	bg.color = Color(0.03, 0.06, 0.12, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)

	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	col.custom_minimum_size = Vector2(560, 0)
	col.offset_left = -280
	col.offset_right = 280
	col.offset_top = -110
	col.offset_bottom = 110
	col.grow_horizontal = Control.GROW_DIRECTION_BOTH
	col.grow_vertical = Control.GROW_DIRECTION_BOTH
	col.add_theme_constant_override("separation", 18)
	_root.add_child(col)
	_col = col

	var logo := TextureRect.new()
	logo.texture = load("res://assets/LOGO.png")
	logo.custom_minimum_size = Vector2(0, 110)
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	col.add_child(logo)

	_title = Label.new()
	_title.text = "Loading…"
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color(0.8, 0.9, 1.0, 0.9))
	col.add_child(_title)

	_bar = ProgressBar.new()
	_bar.custom_minimum_size = Vector2(0, 10)
	_bar.show_percentage = false
	_bar.max_value = 100.0
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.0, 0.85, 1.0)
	fill.set_corner_radius_all(5)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.1, 0.16, 0.26)
	back.set_corner_radius_all(5)
	_bar.add_theme_stylebox_override("fill", fill)
	_bar.add_theme_stylebox_override("background", back)
	col.add_child(_bar)

	_tip = Label.new()
	_tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tip.custom_minimum_size = Vector2(560, 60)
	_tip.add_theme_font_size_override("font_size", 16)
	_tip.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95, 0.85))
	col.add_child(_tip)
