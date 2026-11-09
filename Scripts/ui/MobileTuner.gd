# Scripts/ui/MobileTuner.gd
# Phones only (the "mobile" feature): picks the graphics settings for the device during the first
# loading screen, then keeps watching the frame rate and lowers the 3D resolution when the phone
# struggles (and raises it again when there is room). Created by the LoadingScreen autoload; PCs never
# run it. For a desktop test, set the environment variable WAYQUEST_TUNE_TEST=low|mid|high.
extends Node

const PRESETS := {
	# 3D resolution, frame cap, mesh detail drop (pixels), lighter effects
	"low": {"scale": 0.6, "fps": 30, "lod": 8.0, "light": true},
	"mid": {"scale": 0.75, "fps": 60, "lod": 4.0, "light": false},
	"high": {"scale": 0.9, "fps": 60, "lod": 2.0, "light": false},
}
const MIN_SCALE := 0.5
const CHECK_EVERY := 2.0

var tier := "mid"
var scale := 0.75
var _top_scale := 0.75
var _slow := 0
var _fast := 0
var _clock := 0.0
var _settle := 0.0


static func should_run() -> bool:
	return OS.has_feature("mobile") or OS.has_environment("WAYQUEST_TUNE_TEST")


func _ready() -> void:
	name = "MobileTuner"
	process_mode = Node.PROCESS_MODE_ALWAYS
	tier = _detect_tier()
	_apply_preset()
	get_tree().node_added.connect(_on_node_added)
	print("[MobileTuner] tier %s, 3D scale %.2f, fps %d" % [tier, scale, Engine.max_fps])


## RAM and CPU cores decide; unknown values count as a mid phone.
func _detect_tier() -> String:
	var forced := OS.get_environment("WAYQUEST_TUNE_TEST")
	if PRESETS.has(forced):
		return forced
	var ram_gb := -1.0
	var info := OS.get_memory_info()
	if info.has("physical") and int(info["physical"]) > 0:
		ram_gb = float(info["physical"]) / 1073741824.0
	var cores := OS.get_processor_count()
	if (ram_gb > 0.0 and ram_gb < 3.5) or (cores > 0 and cores <= 4):
		return "low"
	if ram_gb > 0.0 and ram_gb >= 6.0 and cores >= 8:
		return "high"
	return "mid"


func _apply_preset() -> void:
	var p: Dictionary = PRESETS[tier]
	_top_scale = p["scale"]
	scale = _top_scale
	Engine.max_fps = p["fps"]
	var view := get_tree().root
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.mesh_lod_threshold = p["lod"]
	_set_scale(scale)


func _set_scale(s: float) -> void:
	scale = clampf(s, MIN_SCALE, 1.0)
	get_tree().root.scaling_3d_scale = scale


## Each new scene: lists scroll with a finger, and the heavy effects go on a low phone.
func _on_node_added(node: Node) -> void:
	if node is Control:
		_touch_scroll(node as Control)
	elif node is Node3D and INSIDE_CLOSED_CASE.has(String(node.name)) and _in_lab_pc(node):
		(node as Node3D).visible = false
	elif node is MeshInstance3D:
		_far_cut(node as MeshInstance3D)
	if not PRESETS[tier]["light"]:
		return
	_light_effects(node)


## The parts inside the closed cases of the room's lab PCs (pc_1 to pc_8): about 375k triangles a PC
## that no one can see, measured by the benchmark on a Snapdragon 695. The PC that is built
## (AssemblyArea) is not a lab PC and keeps them.
const INSIDE_CLOSED_CASE := ["Componentes", "Microprocesador", "FuenteDePoderATX", "HDD", "RAM_000", "RAM_001", "SSD", "DisipadorConVentilador"]


func _in_lab_pc(node: Node) -> bool:
	var p := node.get_parent()
	for i in 6:
		if p == null:
			return false
		var n := String(p.name)
		if n == "AssemblyArea":
			return false
		if n.begins_with("pc_") and n.substr(3).is_valid_int():
			return true
		p = p.get_parent()
	return false


## Small things are not drawn when they are far enough to be a few pixels on a phone screen: a plug,
## a connector, a mouse, a small tool. Their detailed models cost as much as a big one. Nothing that
## is already limited, nothing held in the hand (it is under the camera) or on a 2D layer.
const FAR_SMALL := 0.35       # metres, longest side
const FAR_SMALL_RANGE := 12.0
const FAR_MID := 0.8
const FAR_MID_RANGE := 18.0


func _far_cut(mi: MeshInstance3D) -> void:
	if mi.visibility_range_end > 0.0 or mi.mesh == null or not mi.is_inside_tree():
		return
	var cam := mi.get_viewport().get_camera_3d() if mi.get_viewport() else null
	if cam and cam.is_ancestor_of(mi):
		return
	var box: AABB = mi.get_aabb()
	var s: Vector3 = mi.global_transform.basis.get_scale()
	var longest := maxf(box.size.x * absf(s.x), maxf(box.size.y * absf(s.y), box.size.z * absf(s.z)))
	if longest <= 0.0:
		return
	if longest < FAR_SMALL:
		mi.visibility_range_end = FAR_SMALL_RANGE
	elif longest < FAR_MID:
		mi.visibility_range_end = FAR_MID_RANGE


func _light_effects(node: Node) -> void:
	if not PRESETS[tier]["light"]:
		return
	if node is WorldEnvironment and (node as WorldEnvironment).environment:
		var env := (node as WorldEnvironment).environment
		env.glow_enabled = false
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.ssao_enabled = false
		env.ssr_enabled = false
	elif node is Light3D:
		(node as Light3D).shadow_enabled = false
	elif node is GPUParticles3D:
		(node as GPUParticles3D).amount_ratio = 0.5


## A phone has no mouse wheel: a list scrolls when the finger drags it. Buttons and cards inside a
## ScrollContainer stop the drag from reaching it, so they pass it on (a tap still presses them), and
## a short deadzone tells a tap from a drag. Text fields and sliders keep their own drags.
func _touch_scroll(c: Control) -> void:
	if c is ScrollContainer:
		var sc := c as ScrollContainer
		if sc.scroll_deadzone < 12:
			sc.scroll_deadzone = 12
		return
	if c.mouse_filter != Control.MOUSE_FILTER_STOP or c is LineEdit or c is TextEdit or c is Range or c is ItemList or c is Tree:
		return
	var p := c.get_parent()
	for i in 12:
		if p == null or not (p is Control):
			return
		if p is ScrollContainer:
			c.mouse_filter = Control.MOUSE_FILTER_PASS
			return
		p = p.get_parent()


## Called by the loading screen: a new scene gets a few seconds before the frame rate counts.
func scene_loading() -> void:
	_settle = 4.0
	_slow = 0
	_fast = 0


func _process(delta: float) -> void:
	# Global.apply_graphics_settings (Settings > Graphics, High by default) sets MSAA 4x and full
	# resolution, which a phone cannot carry: on a phone the tuner keeps these. A lower choice in
	# Settings still lowers the 3D resolution.
	var view := get_tree().root
	var want := scale
	if int(Global.graphics_quality) == 0:
		want = minf(want, 0.5)
	if not is_equal_approx(view.scaling_3d_scale, want):
		view.scaling_3d_scale = want
	if view.msaa_3d != Viewport.MSAA_DISABLED:
		view.msaa_3d = Viewport.MSAA_DISABLED      # on the Adreno 619 (SD695) MSAA made memory climb ~20 MB/s
	if view.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	if view.use_debanding:
		view.use_debanding = false
	if _settle > 0.0:
		_settle -= delta
		return
	_clock += delta
	if _clock < CHECK_EVERY:
		return
	_clock = 0.0
	if get_tree().paused:
		return
	var target := float(Engine.max_fps) if Engine.max_fps > 0 else 60.0
	var fps := Engine.get_frames_per_second()
	if fps < target * 0.75:
		_slow += 1
		_fast = 0
		if _slow >= 2 and scale > MIN_SCALE + 0.01:
			_slow = 0
			_set_scale(scale - 0.1)
			print("[MobileTuner] slow (%d fps): 3D scale %.2f" % [fps, scale])
	elif fps >= target * 0.95:
		_fast += 1
		_slow = 0
		if _fast >= 8 and scale < _top_scale - 0.01:
			_fast = 0
			_set_scale(minf(_top_scale, scale + 0.05))
	else:
		_slow = 0
		_fast = 0
