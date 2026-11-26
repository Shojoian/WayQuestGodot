# Scripts/ui/MobileTuner.gd
# Phones only (the "mobile" feature): draws each scene the way Settings > Graphics asks (3D
# resolution, shading, edge smoothing and sharpening, the outside as pictures...). It does not change
# the level by itself: Settings > Auto Optimize tests the phone once and picks it. Created by the
# LoadingScreen autoload; PCs never
# run it. For a desktop test, set the environment variable WAYQUEST_TUNE_TEST=low|mid|high.
extends Node

const PRESETS := {
	# 3D resolution, frame cap, mesh detail drop (pixels), lighter effects
	# min: how far the frame-rate watch may lower the 3D resolution (mid and high keep their look)
	"low": {"scale": 0.6, "fps": 30, "lod": 8.0, "light": true, "min": 0.5},
	"mid": {"scale": 0.75, "fps": 60, "lod": 4.0, "light": false, "min": 0.65},
	"high": {"scale": 0.9, "fps": 0, "lod": 2.0, "light": false, "min": 0.75},   # fps 0: the screen's own rate
}
## A strong phone runs as fast as its screen shows (90 or 120 Hz screens), never above it: frames a
## screen cannot show only heat the phone and drain the battery.
const MAX_SCREEN_FPS := 144


func _frame_cap(p: Dictionary) -> int:
	if int(p["fps"]) > 0:
		return int(p["fps"])
	var hz := roundi(DisplayServer.screen_get_refresh_rate())
	return clampi(hz if hz > 0 else 60, 60, MAX_SCREEN_FPS)
const MIN_SCALE := 0.5

## Settings > Graphics on a phone. Each level is what the phone draws at it; the frame-rate watch may
## lower the 3D resolution down to "min" when the phone cannot keep up, never below.
##   shading: vertex = light worked out per triangle corner, no normal map or specular (Low)
##            simple = per pixel without normal maps (Medium);  full = the materials as made
const LEVELS := [
	# Sized from the benchmark on a Snapdragon 695 (2400x1080): about 9 ms a frame that does not
	# shrink, then ~10 ms per million 3D pixels with vertex shading and ~16 ms with full shading.
	# fxaa: our own edge smoothing (mobile_fxaa.gdshader), ~2 ms; the built-in one needs Forward+.
	# sharpen: brings back the detail the smaller 3D picture loses when stretched (same pass, ~1 ms).
	# still: the 3D resolution while the camera and the fingers rest (sharper edges when the player
	# looks at a part); 0 = no change. Moving drops straight back to "scale". Off on every level: each
	# switch rebuilt the 3D buffers, a short freeze at every first step or tap (Debug 2, Poco X4 Pro / SD695).
	{"name": "Low", "scale": 0.5, "min": 0.45, "shading": "vertex", "glow": false, "adjust": false, "fxaa": false, "sharpen": 0.9, "still": 0.0},     # ~65 fps
	{"name": "Medium", "scale": 0.55, "min": 0.48, "shading": "vertex", "glow": false, "adjust": true, "fxaa": true, "sharpen": 0.9, "still": 0.0},  # ~55-60 fps
	{"name": "High", "scale": 0.5, "min": 0.45, "shading": "full", "glow": false, "adjust": true, "fxaa": true, "sharpen": 0.8, "still": 0.0},       # ~48-52 fps
	{"name": "Ultra", "scale": 0.55, "min": 0.48, "shading": "full", "glow": true, "adjust": true, "fxaa": true, "sharpen": 0.7, "still": 0.0},       # ~40 fps
]
const STILL_AFTER := 0.35       # seconds of no camera move and no touch before "still" counts
var _level := -1


func level() -> Dictionary:
	return LEVELS[clampi(int(Global.graphics_quality), 0, 3)]


## A low-end phone (by RAM and cores) keeps its own ceiling on top of the level.
func _ceiling() -> float:
	return 0.6 if tier == "low" else 1.0


## The level changed (Settings, or the first frame): resolution, effects and the materials of the
## scene that is open follow it straight away.
func _apply_level() -> void:
	_level = clampi(int(Global.graphics_quality), 0, 3)
	var l := level()
	_top_scale = minf(float(l["scale"]), _ceiling())
	scale = _top_scale
	_slow = 0
	_fast = 0
	_calm_environment()
	var scene := get_tree().current_scene
	if scene:
		for mi in scene.find_children("*", "MeshInstance3D", true, false):
			_shade(mi as MeshInstance3D)


func _min_scale() -> float:
	return minf(float(level()["min"]), _top_scale)
const CHECK_EVERY := 2.0

var tier := "mid"
var scale := 0.75
var _top_scale := 0.75
var _slow := 0
var _fast := 0
var _clock := 0.0
var _settle := 0.0
var _envs: Array = []
var _env_clock := 0.0
var keep_glow := false          # the benchmark turns these back on to measure what they cost
var keep_room_lights := false
var keep_outdoor := false       # true: the 3D campus outside stays 3D (no MobileBackdrop pictures)
var no_post := false            # the benchmark switches the smoothing and sharpening pass off to measure it
var _fxaa_layer: CanvasLayer = null
var _fxaa_mat: ShaderMaterial = null
var _cam_xf := Transform3D()
var _still := 0.0               # seconds the camera and the fingers have rested
var _boosted := false


## The edge smoothing: one full-screen rect on the lowest canvas layer, so it sees only the 3D picture.
func _fxaa(on: bool) -> void:
	if on and _fxaa_layer == null:
		_fxaa_layer = CanvasLayer.new()
		_fxaa_layer.name = "MobileFXAA"
		_fxaa_layer.layer = -128
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_fxaa_mat = ShaderMaterial.new()
		_fxaa_mat.shader = load("res://Scripts/ui/mobile_fxaa.gdshader")
		r.material = _fxaa_mat
		_fxaa_layer.add_child(r)
		add_child(_fxaa_layer)
	if _fxaa_layer and _fxaa_layer.visible != on:
		_fxaa_layer.visible = on


## Any finger on the screen counts as moving: dragging a part or turning the camera.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag or (event is InputEventMouseMotion and event.button_mask != 0):
		_still = 0.0
	# Long press = right click (the in-game computers' context menus: COC 3.3 "Users" folder...)
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed and _lp_index == -1:
			_lp_index = t.index
			_lp_pos = t.position
			_lp_time = 0.0
			_lp_fired = false
		elif not t.pressed and t.index == _lp_index:
			_lp_index = -1
	elif event is InputEventScreenDrag and (event as InputEventScreenDrag).index == _lp_index:
		if (event as InputEventScreenDrag).position.distance_to(_lp_pos) > LONG_PRESS_SLOP:
			_lp_index = -1          # a drag (scrolling, looking around), not a long press


const LONG_PRESS_SEC := 0.55
const LONG_PRESS_SLOP := 18.0
var _lp_index := -1
var _lp_pos := Vector2.ZERO
var _lp_time := 0.0
var _lp_fired := false


## The topmost interface element under a screen point that takes clicks (a phone has no hover to ask).
## Runs once per long press only.
func _control_at(p: Vector2) -> Control:
	var best: Control = null
	var best_layer := -100000
	var order := 0
	var best_order := -1
	for n in get_tree().root.find_children("*", "Control", true, false):
		order += 1
		var c := n as Control
		if c.mouse_filter != Control.MOUSE_FILTER_STOP or not c.is_visible_in_tree() or not c.get_global_rect().has_point(p):
			continue
		var layer := 0
		var a: Node = c.get_parent()
		while a:
			if a is CanvasLayer:
				layer = (a as CanvasLayer).layer
				break
			a = a.get_parent()
		if layer > best_layer or (layer == best_layer and order > best_order):
			best = c
			best_layer = layer
			best_order = order
	return best


## Only interface that reads its own clicks (the context-menu targets connect gui_input); never the
## HUD over the 3D room, where a held finger may be dragging a part.
func _listens_to_clicks(c: Control) -> bool:
	var n: Node = c
	for i in 3:
		if n == null or not (n is Control):
			return false
		if not n.get_signal_connection_list("gui_input").is_empty():
			return true
		n = n.get_parent()
	return false


## A finger held still on a piece of interface: the right click a mouse would give. Only over a Control
## (never the 3D room), and not on one that has its own long press.
func _long_press(delta: float) -> void:
	if _lp_index == -1 or _lp_fired:
		return
	_lp_time += delta
	if _lp_time < LONG_PRESS_SEC:
		return
	_lp_fired = true
	var over := _control_at(_lp_pos)
	if over == null or over.has_meta("has_long_press") or not _listens_to_clicks(over):
		return
	# Let go of the left press the tap started (released away from everything, so nothing is clicked)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(-10000, -10000)
	up.global_position = up.position
	get_viewport().push_input(up, true)       # _lp_pos is already in the game's coordinates
	for down in [true, false]:
		var rc := InputEventMouseButton.new()
		rc.button_index = MOUSE_BUTTON_RIGHT
		rc.pressed = down
		rc.button_mask = MOUSE_BUTTON_MASK_RIGHT if down else 0
		rc.position = _lp_pos
		rc.global_position = _lp_pos
		get_viewport().push_input(rc, true)


## The camera has not moved and no finger has touched for a moment: the player is looking at something.
func _rest_time(delta: float) -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_still = 0.0
		return 0.0
	var xf := cam.global_transform
	if not xf.is_equal_approx(_cam_xf) or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		# a held finger (touch arrives as the left button too) even when a game script took the event
		_cam_xf = xf
		_still = 0.0
	else:
		_still += delta
	return _still


# ------------------------------------------------------------------------------
# Per-pixel work: the benchmark on a Snapdragon 695 showed the GPU bound by pixels (3D off: 120 fps;
# 3D at 50% / 65% / 100% resolution: 30 / 21 / 12 fps), not by triangles or scripts.
# ------------------------------------------------------------------------------

## Glow (several full-screen blur passes a frame) and fog off. RoomUpgrade turns glow on after the
## scene loads, so this is checked again twice a second.
func _calm_environment() -> void:
	_envs = _envs.filter(func(e): return is_instance_valid(e))
	for we in _envs:
		var env: Environment = (we as WorldEnvironment).environment
		if env == null:
			continue
		var glow: bool = keep_glow or bool(level()["glow"])
		if env.glow_enabled != glow:
			env.glow_enabled = glow
		if env.fog_enabled:
			env.fog_enabled = false
		if env.volumetric_fog_enabled:
			env.volumetric_fog_enabled = false
		if not bool(level()["adjust"]) and env.adjustment_enabled:
			env.adjustment_enabled = false      # Low: no colour correction pass either
			env.set_meta("tuner_adjust_off", true)
		elif bool(level()["adjust"]) and env.has_meta("tuner_adjust_off"):
			env.adjustment_enabled = true      # back on at a higher level
			env.remove_meta("tuner_adjust_off")


## The four ceiling lights of the classroom (RoomUpgrade) each reached the whole room (19 m), so every
## pixel was lit five times. Shorter reach, a little brighter: about two lights a pixel.
func _room_light(l: OmniLight3D) -> void:
	if keep_room_lights:
		return
	l.omni_range = 10.0
	l.light_energy = 0.9


## The shading the current level asks for ("full" while the benchmark measures full shading).
func _shading() -> String:
	return "full" if keep_full_shading else String(level()["shading"])


var keep_full_shading := false      # the benchmark turns full shading back on to measure it
var _light_copies := {}             # original material: its light copy (shared, so one copy each)


## Low: lighting worked out at the corners of each triangle instead of at every pixel, with no normal
## map and no specular highlight. The pixel work is what limits the phone (benchmark), and this is
## the biggest cut of it. Unshaded and see-through materials are left as they are.
func _shade(mi: MeshInstance3D) -> void:
	if mi == null or mi.mesh == null:
		return
	var mode := _shading()
	if _in_hand(mi):
		# What the hand holds is right in front of the camera: light worked out only at the corners of
		# its few big triangles washed a motherboard out to white. Held things keep their full look.
		mode = "full"
	# The real material is worked out from what the mesh has now, every time: the game changes
	# materials after we shaded them (pc_assembly puts the parts' textures on a copy of our light
	# material), and going back to the material we saw first would lose those textures (white parts).
	var mo := mi.material_override
	if mo is BaseMaterial3D:
		var real_o := _real_material(mo)
		var o := _light_copy(real_o as BaseMaterial3D, mode)
		var want_o: Material = o if o else real_o
		if want_o != mo:
			mi.material_override = want_o
		return
	for i in mi.mesh.get_surface_count():
		var am := mi.get_active_material(i)
		if not (am is BaseMaterial3D):
			continue
		var real := _real_material(am)
		var c := _light_copy(real as BaseMaterial3D, mode)
		var want: Material = c if c else real
		if want != am:
			mi.set_surface_override_material(i, want)


var _our_copies := {}               # every light copy we made: true
var _restored := {}                 # game copy of a light copy: the same with full shading

## The material as the game means it, without our light shading:
##  - our own light copy -> the material it was made from
##  - a copy the game made of our light copy (maybe with its own texture or colour) -> that copy with
##    full shading again, keeping the game's changes
##  - anything else is already real.
func _real_material(m: Material) -> Material:
	if m == null or not m.has_meta("tuner_src"):
		return m
	if _our_copies.has(m):
		return m.get_meta("tuner_src")
	if _restored.has(m):
		return _restored[m]
	var src := m.get_meta("tuner_src") as BaseMaterial3D
	var r := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
	r.remove_meta("tuner_src")
	if src:
		r.shading_mode = src.shading_mode
		r.specular_mode = src.specular_mode
		r.rim_enabled = src.rim_enabled
		r.clearcoat_enabled = src.clearcoat_enabled
		r.anisotropy_enabled = src.anisotropy_enabled
		r.ao_enabled = src.ao_enabled
		r.heightmap_enabled = src.heightmap_enabled
		r.refraction_enabled = src.refraction_enabled
		r.subsurf_scatter_enabled = src.subsurf_scatter_enabled
		if not r.normal_enabled and src.normal_enabled:
			r.normal_enabled = true
			if r.normal_texture == null:
				r.normal_texture = src.normal_texture
	_restored[m] = r
	return r


## Held in the hand or carried with the camera (the first-person arms, parts and tools in hand).
func _in_hand(n: Node) -> bool:
	var cam := n.get_viewport().get_camera_3d() if n.is_inside_tree() and n.get_viewport() else null
	if cam and cam.is_ancestor_of(n):
		return true
	var p := n.get_parent()
	for i in 12:
		if p == null:
			return false
		var nm := String(p.name)
		if nm == "Sway" or nm.contains("Arms") or nm.contains("Viewmodel") or nm.contains("HandSocket"):
			return true
		p = p.get_parent()
	return false


func _light_copy(m: BaseMaterial3D, mode: String) -> BaseMaterial3D:
	if mode == "full" or m == null or m.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL or m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
		return null
	var key := [m, mode]
	if _light_copies.has(key):
		return _light_copies[key]
	var c := m.duplicate() as BaseMaterial3D
	c.normal_enabled = false
	_light_copies[key] = c
	_our_copies[c] = true
	c.set_meta("tuner_src", m)          # kept when the game duplicates the material with the part
	if mode == "simple":
		return c
	c.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX
	c.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	c.rim_enabled = false
	c.clearcoat_enabled = false
	c.anisotropy_enabled = false
	c.ao_enabled = false
	c.heightmap_enabled = false
	c.refraction_enabled = false
	c.subsurf_scatter_enabled = false
	return c


var _solid_copies := {}             # classroom material: its solid copy (_opaque_if_solid)


## Only the classroom model and its chairs: other transparent materials may be faded by the game.
func _in_classroom(n: Node) -> bool:
	var p := n.get_parent()
	for i in 10:
		if p == null:
			return false
		var nm := String(p.name)
		if nm == "schoolroom1_nochairs" or nm == "hay cher":
			return true
		p = p.get_parent()
	return false


## Classroom materials marked transparent though fully solid (alpha 1, no texture): drawn as solid,
## which looks the same and saves blending and overdraw.
func _opaque_if_solid(mi: MeshInstance3D) -> void:
	if mi.mesh == null or not _in_classroom(mi):
		return
	for i in mi.mesh.get_surface_count():
		var m := mi.get_active_material(i) as BaseMaterial3D
		if m == null or m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED:
			continue
		if m.albedo_color.a < 0.99 or m.albedo_texture != null:
			continue      # really see-through, or the texture may have holes
		# One solid copy per material, kept here: a copy owned only by the mesh was freed before the mesh
		# when the scene closed, and the renderer logged "Parameter material is null" for each.
		var solid: BaseMaterial3D = _solid_copies.get(m)
		if solid == null:
			solid = m.duplicate() as BaseMaterial3D
			solid.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
			_solid_copies[m] = solid
		mi.set_surface_override_material(i, solid)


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
	Engine.max_fps = _frame_cap(p)
	var view := get_tree().root
	view.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	view.msaa_3d = Viewport.MSAA_DISABLED
	view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	view.mesh_lod_threshold = p["lod"]
	_set_scale(scale)


func _set_scale(s: float) -> void:
	scale = clampf(s, _min_scale(), 1.0)
	get_tree().root.scaling_3d_scale = scale


## Each new scene: lists scroll with a finger, and the heavy effects go on a low phone.
func _on_node_added(node: Node) -> void:
	if String(node.name).contains("TaskProgress") or String(node.name).contains("TaskTracker"):
		_trackers.append(node)              # a panel, or the layer the mission puts its panel in
	if node is TouchControls:
		_touch_ui = node
	if node is Control:
		_touch_scroll(node as Control)
	elif node is OutdoorScenery and not keep_outdoor:
		# The campus outside the windows becomes pictures once it is built (MobileBackdrop.gd)
		var backdrop: Node = load("res://Scripts/ui/MobileBackdrop.gd").new()
		add_child(backdrop)
		backdrop.call("start", node)
	elif node is Node3D and INSIDE_CLOSED_CASE.has(String(node.name)) and _in_lab_pc(node):
		(node as Node3D).visible = false
	elif node is MeshInstance3D:
		_far_cut(node as MeshInstance3D)
		_opaque_if_solid(node as MeshInstance3D)
		_shade(node as MeshInstance3D)
	elif node is OmniLight3D and node.get_parent() and String(node.get_parent().name) == "RoomUpgrade":
		_room_light(node as OmniLight3D)
	elif node is WorldEnvironment:
		_envs.append(node)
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
const OUTDOOR_RANGE := 60.0     # metres from the player; Free Build without the outdoor scenery was 2.2 ms faster


func _in_outdoor(n: Node) -> bool:
	var p := n.get_parent()
	for i in 8:
		if p == null:
			return false
		if String(p.name) == "OutdoorScenery":
			return true
		p = p.get_parent()
	return false


func _far_cut(mi: MeshInstance3D) -> void:
	if mi.visibility_range_end > 0.0 or mi.mesh == null or not mi.is_inside_tree():
		return
	if _in_outdoor(mi):
		mi.visibility_range_end = OUTDOOR_RANGE      # the scenery outside the windows: the far part is not drawn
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
		if sc.scroll_deadzone < 24:
			sc.scroll_deadzone = 24      # a finger moves a little during a tap (Debug 2)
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
	_long_press(delta)
	_env_clock -= delta
	if _env_clock <= 0.0:
		_env_clock = 0.5
		_calm_environment()
		_fit_trackers()
	# Global.apply_graphics_settings (Settings > Graphics, High by default) sets MSAA 4x and full
	# resolution, which a phone cannot carry: on a phone the tuner keeps these. A lower choice in
	# Settings still lowers the 3D resolution.
	if _level != clampi(int(Global.graphics_quality), 0, 3):
		_apply_level()      # Settings > Graphics changed
	var view := get_tree().root
	var want := scale
	# Resting camera: a sharper 3D picture (one jump up, one jump back, so the buffers are rebuilt twice
	# and not every frame). Not during the benchmark, whose camera always rests.
	var still := float(level()["still"])
	var rest := _rest_time(delta)
	_boosted = still > want and rest >= STILL_AFTER and not Global.benchmark_mode and not get_tree().paused
	if _boosted:
		want = still
	if not is_equal_approx(view.scaling_3d_scale, want):
		view.scaling_3d_scale = want
	if view.msaa_3d != Viewport.MSAA_DISABLED:
		view.msaa_3d = Viewport.MSAA_DISABLED      # on the Adreno 619 (SD695) MSAA made memory climb ~20 MB/s
	if view.screen_space_aa != Viewport.SCREEN_SPACE_AA_DISABLED:
		view.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED     # Forward+ only; ours is mobile_fxaa
	var fx := bool(level()["fxaa"])
	var sharp := float(level()["sharpen"])
	var smooth := (fx or sharp > 0.0) and not no_post and not view.disable_3d and get_viewport().get_camera_3d() != null
	_fxaa(smooth)
	if smooth:
		_fxaa_mat.set_shader_parameter("step", clampf(1.0 / maxf(want, 0.1), 1.0, 2.0))
		_fxaa_mat.set_shader_parameter("fxaa_on", fx)
		_fxaa_mat.set_shader_parameter("sharpen", sharp)
	if view.use_debanding:
		view.use_debanding = false
	if _boosted:
		_slow = 0       # the frame rate while resting is not the frame rate while playing
		_fast = 0
		_clock = 0.0
		return
	# No automatic drop of the 3D resolution while playing: the level from Settings > Graphics (or
	# Settings > Auto Optimize) is what the phone draws, so the picture never turns blurry by itself.


# ------------------------------------------------------------------------------
# Task Progress panels and the touch buttons
# ------------------------------------------------------------------------------

var _trackers: Array = []           # Task Progress panels seen (any mission builds its own)
var _touch_ui: Node = null          # the on-screen controls (TouchControls)

## A long Task Progress list in the top-right corner ran down over the touch buttons on the right
## (COC 4.8 / 4.9 have a dozen rows): it is scaled down from its top-right corner until it ends above them.
func _fit_trackers() -> void:
	_trackers = _trackers.filter(func(t): return is_instance_valid(t))
	if _trackers.is_empty():
		return
	var top_of_buttons := INF
	if _touch_ui and is_instance_valid(_touch_ui) and _touch_ui.get("visible") != false:
		for b in (_touch_ui as Node).find_children("*", "TouchScreenButton", true, false):
			var tb := b as TouchScreenButton
			if tb.is_visible_in_tree():
				top_of_buttons = minf(top_of_buttons, tb.get_global_transform_with_canvas().origin.y)
	var view_h := get_viewport().get_visible_rect().size.y
	var panels: Array = []
	for t in _trackers:
		var found: Array = [t] if t is Control else (t as Node).get_children().filter(func(k): return k is Control)
		for k: Control in found:
			if k.has_meta(&"mobile_ui_folded"):      # MobileUI fits these itself (smaller text, not a scale)
				if k.scale != Vector2.ONE:
					k.scale = Vector2.ONE
				continue
			if k.size.y > view_h * 0.9:      # a full-screen root: the panel is inside it
				panels.append_array(k.get_children().filter(func(q): return q is Control and q.size.y < view_h * 0.9))
			else:
				panels.append(k)
	for c: Control in panels:
		if not c.is_visible_in_tree() or c.size.y < 10.0:
			continue
		var top := c.get_global_rect().position.y
		var room := top_of_buttons - 12.0 - top
		var s := 1.0
		if room < c.size.y and c.get_global_rect().end.x > get_viewport().get_visible_rect().size.x * 0.6:
			s = clampf(room / c.size.y, 0.55, 1.0)
		if not is_equal_approx(c.scale.x, s):
			c.pivot_offset = Vector2(c.size.x, 0.0)
			c.scale = Vector2(s, s)
