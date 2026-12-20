# Scripts/random_quest/random_quest_manager.gd
# Random jobs for the Free Build room. A teacher or coworker (Sophie, John or Marie) walks in with a
# problem taken from the COC topics in data/random_quests.json. A marker with an animated fault
# (smoke, sparks, flicker, shake, overheat, blinking link light, swinging loose cable) appears at the
# PC / UPS / switch / workbench. The player walks to it, presses Interact, picks the right diagnosis
# and then does the repair: for real with the room's own systems (random_quest_repairs.gd) when the
# job has a "repair", else by holding a button while an animation plays. Points are saved
# to the quiz history (profile) and synced to the account like a pop quiz.
#
# Two ways to run:
#   dedicated = true   "Random Quests" mode: jobs come one after another.
#   dedicated = false  Free Build: a job turns up now and then, or on request from the Workshop.
extends Node
class_name RandomQuestManager

signal job_started(problem: Dictionary)
signal job_finished(result: Dictionary)

enum State { IDLE, ARRIVING, BRIEFING, FAULT, DIAGNOSE, REPAIR, DONE, WORK }

const REPAIRS := preload("res://Scripts/random_quest/random_quest_repairs.gd")
const DATA_PATH := "res://data/random_quests.json"
const FLOOR_Y := 2.665
const INSPECT_RANGE := 9.0           # Interact opens the job from about 2.5 m (it was 3.7 m)
const GIVER_SPEED := 6.5
## The diagnosis opens by itself when the player walks up to the fault marker.
const AUTO_INSPECT_RANGE := 7.0
const WORK_MARKER_RANGE := 8.0       # during a real repair the marker only shows from further away
const TALK_DISTANCE := 7.0           # the giver stops this far from the player (about 2 m), fully in view
const GIVER_HEIGHT := 6.2
## Every job is handed out once before any comes back; a new round skips this many of the last ones.
const ROUND_GAP := 8

const GIVERS := {
	"sophie": {"name": "Ms. Sophie", "role": "Teacher", "color": Color(0.2, 0.75, 1.0)},
	"john": {"name": "Sir John", "role": "Instructor", "color": Color(1.0, 0.75, 0.25)},
	"marie": {"name": "Ma'am Marie", "role": "Instructor", "color": Color(1.0, 0.5, 0.7)},
}

var host: Node3D
var dedicated: bool = false
var state: State = State.IDLE
var problem: Dictionary = {}
var jobs_done: int = 0
var points_total: int = 0

var _problems: Array = []
var _seen: Array = []                # job ids handed out in this round, oldest first
var _rng := RandomNumberGenerator.new()
var _next_job_in: float = 0.0
var _job_started_ms: int = 0
var _job_serial: int = 0             # counts the jobs, so a timer of an old job never ends a new one
## The graded attempt of this job: recorded at the first answer when it is wrong, else when it is fixed.
var _attempt: Dictionary = {}
var _shown_points: Dictionary = {}   # session_id -> points counted for a job the server has not answered yet
## The right diagnosis was given: opening the job again goes on with the repair.
var _diagnosed: bool = false
var _work: RefCounted                # the repair being done for real (State.WORK), see random_quest_repairs.gd
var _work_spot: Vector3 = Vector3.INF
## The choices are shown in a new random order each job: button i shows choices[_choice_order[i]].
var _choice_order: Array[int] = []
## The first choice the player picked (index into problem["choices"]). Only this one is graded.
var _first_pick: int = -1
var _last_points: int = 0
var _fix_progress: float = 0.0
var _holding: bool = false
var _reopen_cooldown: float = 0.0
var _time: float = 0.0
var _streak: int = 0
var _best_streak: int = 0
var _auto_armed: bool = true
## Phones: bigger text and buttons in the job card, speech and dialog.
var _touch: bool = false

var _giver: Node3D
var _giver_human: LowPolyHumanoid
var _giver_stand: Vector3
var _giver_spawn: Vector3
var _giver_route: Array[Vector3] = []     # waypoints still to pass on the way in
var _leave_route: Array[Vector3] = []
var _leaving: bool = false
var _beacon: Node3D
var _fx_nodes: Dictionary = {}
var _tool_prop: Node3D
var _prev_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_CAPTURED
var _was_paused: bool = false
var _brief_frozen: bool = false
var _brief_was_paused: bool = false
var _brief_mouse: Input.MouseMode = Input.MOUSE_MODE_CAPTURED

# HUD
var _hud: Control
var _card: PanelContainer
var _card_title: Label
var _card_line: Label
var _card_stats: Label
var _inspect_btn: Button
var _skip_btn: Button
var _next_btn: Button
var _path_dots: Array[MeshInstance3D] = []
var _path_active: bool = false
var _path_to: Vector3 = Vector3.ZERO
var _path_flow_offset: float = 0.0
var _speech: PanelContainer
var _speech_name: Label
var _speech_text: Label
var _speech_ok: Button
var _toast: Label
# Dialog
var _dialog: CanvasLayer
var _dlg_title: Label
var _dlg_text: Label
var _dlg_choices: VBoxContainer
var _dlg_feedback: Label
var _dlg_repair: VBoxContainer
var _dlg_bar: ProgressBar
var _dlg_hold: Button
var _dlg_fix_label: Label
var _dlg_close: Button
var _choice_buttons: Array[Button] = []


func setup(host_node: Node3D, is_dedicated: bool) -> void:
	host = host_node
	dedicated = is_dedicated
	FreeBuildWorkshop.ensure_actions()
	_rng.randomize()
	_touch = Global.is_mobile or OS.has_feature("mobile")
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load_problems()
	_load_seen()
	QuizSyncManager.sync_succeeded.connect(_on_synced)
	_build_hud()
	_next_job_in = 2.5 if dedicated else _rng.randf_range(90.0, 240.0)


func _exit_tree() -> void:
	TTSManager.stop()
	_end_work()
	_clear_path()
	if _brief_frozen:
		get_tree().paused = _brief_was_paused
	elif get_tree().paused and state in [State.DIAGNOSE, State.REPAIR]:
		get_tree().paused = _was_paused
	# The dialog is detached from the scene while closed, so it would otherwise leak on a scene change.
	if _dialog and is_instance_valid(_dialog) and _dialog.get_parent() == null:
		_dialog.free()
	_dialog = null


func _load_problems() -> void:
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_warning("RandomQuestManager: cannot open %s" % DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if parsed is Dictionary:
		for p in (parsed as Dictionary).get("problems", []):
			if p is Dictionary and p.has("id") and p.has("choices") and p.has("answer"):
				_problems.append(p)


## The jobs the account has already answered (QuizHistory), so a new visit goes on with the others.
func _load_seen() -> void:
	_seen = []
	if not Global.is_logged_in():
		return
	var known := _problems.map(func(p): return String(p["id"]))
	var done := QuizHistory.entries()
	done.reverse()                       # oldest first
	for e in done:
		for a in e.get("answers", []):
			if known.has(String(a.get("id", ""))):
				_mark_seen(String(a["id"]))


func _mark_seen(id: String) -> void:
	_seen.erase(id)
	_seen.append(id)
	if _seen.size() >= _problems.size():                # all of them: a new round
		_seen = _seen.slice(_seen.size() - mini(ROUND_GAP, _problems.size() - 1))


# --------------------------------------------------------------------------------------------------
# Public
func is_job_active() -> bool:
	return state != State.IDLE


## Starts a job now. `problem_id` forces a specific one (used by tests); empty = random.
func start_job(problem_id: String = "") -> bool:
	if state != State.IDLE or _problems.is_empty() or host == null:
		return false
	var chosen: Dictionary = {}
	if problem_id != "":
		for p in _problems:
			if String(p["id"]) == problem_id:
				chosen = p
	else:
		var pool: Array = _problems.filter(func(p): return not _seen.has(String(p["id"])))
		chosen = pool[_rng.randi() % pool.size()]
	if chosen.is_empty():
		return false
	problem = chosen
	_mark_seen(String(chosen["id"]))
	_job_serial += 1
	_attempt = {}
	_diagnosed = false
	_first_pick = -1
	_choice_order = []
	for i in (chosen.get("choices", []) as Array).size():
		_choice_order.append(i)
	_choice_order.shuffle()
	_fix_progress = 0.0
	_job_started_ms = Time.get_ticks_msec()
	var giver_key: String = String(chosen.get("giver", "sophie"))
	if not GIVERS.has(giver_key):
		giver_key = ["sophie", "john", "marie"][_rng.randi() % 3]
	problem["_giver"] = giver_key
	_spawn_giver(giver_key)
	state = State.ARRIVING
	_refresh_card()
	job_started.emit(problem)
	return true


# --------------------------------------------------------------------------------------------------
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"skip_job") and not event.is_echo() and (state in [State.ARRIVING, State.BRIEFING, State.FAULT] or (state == State.WORK and _is_calm())):
		skip_job()


func _process(delta: float) -> void:
	_time += delta
	_reopen_cooldown = maxf(0.0, _reopen_cooldown - delta)
	_animate_beacon(delta)
	_animate_path(delta)
	match state:
		State.IDLE:
			# The next giver comes in only once the last one has walked out (two givers at once, one
			# left behind in the room, otherwise)
			if _is_calm() and not _leaving:
				_next_job_in -= delta
				if _next_job_in <= 0.0:
					start_job()
		State.ARRIVING:
			_walk_giver(delta)
		State.BRIEFING, State.FAULT:
			_face_player()
			_update_inspect_prompt()
			if state == State.FAULT and _reopen_cooldown <= 0.0 and _is_calm():
				var d := _beacon_distance()
				if d > AUTO_INSPECT_RANGE + 2.0:
					_auto_armed = true               # walked away after "Not now": the next approach opens it again
				if (Input.is_action_just_pressed("interact") and _near_beacon()) or (_auto_armed and d < AUTO_INSPECT_RANGE):
					_auto_armed = false
					_open_dialog()
		State.REPAIR:
			_update_repair(delta)
		State.WORK:
			_update_work(delta)
		State.DONE:
			_walk_giver_away(delta)
	if _leaving and state != State.DONE:
		_walk_giver_away(delta)


func _is_calm() -> bool:
	if host == null:
		return false
	for flag in ["is_assembly_mode", "is_crimping_mode", "is_chairs3_mode", "is_dialogue_active"]:
		if host.get(flag) == true:
			return false
	for n in ["PauseMenuCanvas", "Quiz", "ResultsOverlay", "GoodJobPopup", "RandomQuestDialog"]:
		if host.has_node(n):
			return false
	return not get_tree().paused


func _player() -> Node3D:
	return host.get("player_body") as Node3D


func _beacon_distance() -> float:
	var pl := _player()
	return pl.global_position.distance_to(_beacon.global_position) if pl != null and _beacon != null else 999.0


func _near_beacon() -> bool:
	var pl := _player()
	return pl != null and _beacon != null and pl.global_position.distance_to(_beacon.global_position) < INSPECT_RANGE


# --------------------------------------------------------------------------------------------------
# Giver NPC
func _spawn_giver(key: String) -> void:
	if _giver and is_instance_valid(_giver):
		_giver.queue_free()                   # never two givers: a previous one still on its way out goes
	_leaving = false
	_leave_route = []
	_giver = Node3D.new()
	_giver.name = "RandomQuestGiver"
	host.add_child(_giver)
	_giver_human = LowPolyHumanoid.new()
	_giver_human.apply_preset(StringName(key))
	_giver_human.body_height = GIVER_HEIGHT * (_giver_human.body_height / 1.75)
	_giver.add_child(_giver_human)
	var pl := _player()
	var origin := pl.global_position if pl else Vector3.ZERO
	# Comes in through the classroom door, crosses to the aisle, then walks up to the player.
	var door_in := Vector3(AmbientStudent.DOOR_X - 1.5, FLOOR_Y, AmbientStudent.DOOR_Z)
	var aisle := Vector3(AmbientStudent.AISLE_X, FLOOR_Y, AmbientStudent.DOOR_Z)
	_giver_spawn = Vector3(AmbientStudent.DOOR_X + 3.0, FLOOR_Y, AmbientStudent.DOOR_Z)
	var entrance := _entrance()
	var extra: Array[Vector3] = []
	if entrance != Vector3.INF:
		# Entrance_to_Random_Quest in COC_Base: the giver appears there and leaves there
		_giver_spawn = entrance
		extra = _entrance_route(entrance)
		door_in = extra[0]
	# Down the aisle to the player's row; when the player stands in the aisle, stop a few steps short.
	var row_z := origin.z
	if absf(origin.x - AmbientStudent.AISLE_X) < TALK_DISTANCE:
		row_z = origin.z - signf(origin.z - AmbientStudent.DOOR_Z) * TALK_DISTANCE
	_giver_stand = Vector3(AmbientStudent.AISLE_X, FLOOR_Y, row_z)
	_giver_route = [door_in, aisle]
	if not extra.is_empty():
		_giver_route = extra
		_giver_route.append(aisle)
	_leave_route = []
	_giver.global_position = _giver_spawn
	var first := door_in - _giver_spawn
	_giver.rotation.y = atan2(-first.x, -first.z) if Vector2(first.x, first.z).length() > 0.1 else atan2(1.0, 0.0)   # facing the way in
	_giver_human.anim_player.speed_scale = GIVER_SPEED / (_giver_human.body_height * 1.06)
	_giver_human.anim_player.play(&"walk")
	_leaving = false


## A point with a clear line to the player and floor underneath, as far away as possible.
func _find_spawn(origin: Vector3) -> Vector3:
	var space := host.get_world_3d().direct_space_state
	var angles: Array = []
	var start := _rng.randf() * TAU
	for i in 16:
		angles.append(start + TAU * float(i) / 16.0)
	for radius in [16.0, 11.0, 7.0]:
		for a in angles:
			var q := Vector3(origin.x + cos(a) * radius, FLOOR_Y, origin.z + sin(a) * radius)
			var chest := Vector3(origin.x, origin.y, origin.z)
			var chest_q := Vector3(q.x, origin.y, q.z)
			var line := PhysicsRayQueryParameters3D.create(chest, chest_q)
			var pl := _player() as CollisionObject3D
			if pl:
				line.exclude = [pl.get_rid()]
			if not space.intersect_ray(line).is_empty():
				continue
			var down := PhysicsRayQueryParameters3D.create(q + Vector3.UP * 2.0, q + Vector3.DOWN * 3.0)
			var hit := space.intersect_ray(down)
			if hit.is_empty() or absf((hit["position"] as Vector3).y - FLOOR_Y) > 0.5:
				continue
			return q
	return Vector3(origin.x + 5.0, FLOOR_Y, origin.z + 5.0)


func _walk_giver(delta: float) -> void:
	if _giver == null:
		return
	var target := _giver_route[0] if not _giver_route.is_empty() else _giver_stand
	var to := target - _giver.global_position
	to.y = 0.0
	if to.length() < 0.5 and not _giver_route.is_empty():
		_giver_route.remove_at(0)
		return
	# On the last stretch, stop at talking distance from where the player is now (they may have moved)
	var pl := _player()
	var near_player := false
	if pl and _giver_route.is_empty():
		var gap := pl.global_position - _giver.global_position
		gap.y = 0.0
		near_player = gap.length() < TALK_DISTANCE
	if to.length() < 0.5 or near_player:
		_giver_human.look_target = _player()
		_giver_human.anim_player.speed_scale = 1.0
		_giver_human.anim_player.play(&"talk")
		GameAudio.voice(String(problem.get("_giver", "")))
		_enter_briefing()
		return
	var dir := to.normalized()
	_giver.global_position += dir * GIVER_SPEED * delta
	_giver.global_position.y = FLOOR_Y
	_giver.rotation.y = lerp_angle(_giver.rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 6.0, 0.0, 1.0))


func _walk_giver_away(delta: float) -> void:
	if _giver == null:
		return
	if _giver_human.anim_player.current_animation in ["cheer", "worry", "talk", "point"]:
		return
	if _giver_human.look_target != null:
		_giver_human.look_target = null
		_giver_human.anim_player.speed_scale = GIVER_SPEED / (_giver_human.body_height * 1.06)
		_giver_human.anim_player.play(&"walk")
	# The body turned to the player while talking (look_target turns the humanoid inside _giver):
	# straighten it, so the giver walks out facing the way they go and not backwards.
	_giver_human.rotation.y = lerp_angle(_giver_human.rotation.y, 0.0, clampf(delta * 8.0, 0.0, 1.0))
	if _leave_route.is_empty():          # back out the way they came: aisle, door, outside
		_leave_route = [Vector3(AmbientStudent.AISLE_X, FLOOR_Y, AmbientStudent.DOOR_Z)]
		var entrance := _entrance()
		if entrance != Vector3.INF:
			var back := _entrance_route(entrance)
			back.reverse()
			_leave_route.append_array(back)
		else:
			_leave_route.append(Vector3(AmbientStudent.DOOR_X - 1.5, FLOOR_Y, AmbientStudent.DOOR_Z))
		_leave_route.append(_giver_spawn)
	var to := _leave_route[0] - _giver.global_position
	to.y = 0.0
	if to.length() < 0.6 and _leave_route.size() > 1:
		_leave_route.remove_at(0)
		return
	if to.length() < 0.6:
		_giver.queue_free()
		_giver = null
		_giver_human = null
		_leaving = false
		return
	var dir := to.normalized()
	_giver.global_position += dir * GIVER_SPEED * delta
	_giver.rotation.y = lerp_angle(_giver.rotation.y, atan2(-dir.x, -dir.z), clampf(delta * 6.0, 0.0, 1.0))


## Where givers come in and go out: the Entrance_to_Random_Quest node in COC_Base, on the floor.
## Vector3.INF when the scene has none (then the classroom door is used).
func _entrance() -> Vector3:
	var e := host.find_child("Entrance_to_Random_Quest", true, false) as Node3D if host else null
	if e == null:
		return Vector3.INF
	return Vector3(e.global_position.x, FLOOR_Y, e.global_position.z)


## From the entrance to the cross aisle at the old door: a step into the room, then along the wall
## clear of the parts cabinet, so the giver never walks through the benches or the cabinet.
func _entrance_route(entrance: Vector3) -> Array[Vector3]:
	var inside_x := entrance.x - ENTRANCE_STEP_IN
	return [Vector3(inside_x, FLOOR_Y, entrance.z), Vector3(inside_x, FLOOR_Y, AmbientStudent.DOOR_Z)]
const ENTRANCE_STEP_IN := 3.5      # metres into the room; the parts cabinet reaches 2.5 m from the wall


func _face_player() -> void:
	pass   # LowPolyHumanoid.look_target already turns the giver


# --------------------------------------------------------------------------------------------------
# Briefing and fault
func _enter_briefing() -> void:
	state = State.BRIEFING
	var g: Dictionary = GIVERS[String(problem["_giver"])]
	_speech_name.text = "%s  ·  %s" % [g["name"], g["role"]]
	_speech_name.add_theme_color_override("font_color", g["color"])
	_speech_text.text = String(problem["intro"])
	_speech_ok.visible = true            # the last job's thank-you hid it
	_speech.visible = true
	_speech_ok.grab_focus.call_deferred()
	_look_at_giver()
	_freeze_for_briefing()
	var giver_key := String(problem.get("_giver", "sophie"))
	TTSManager.speak(String(problem.get("intro", "")), giver_key)
	_refresh_card()


## Turns the player to the giver, eyes on their face, so the briefing is not given to their back.
func _look_at_giver() -> void:
	var body := _player()
	var cam: Camera3D = host.get("player_camera") as Camera3D
	if body == null or _giver == null:
		return
	var d := _giver.global_position - body.global_position
	body.rotation.y = atan2(-d.x, -d.z)
	if cam:
		var face_y := _giver.global_position.y + GIVER_HEIGHT * 0.9
		var flat := Vector2(d.x, d.z).length()
		# Look a little below the face so it sits in the upper third, above the speech box
		var below := deg_to_rad(cam.fov) * 0.18
		cam.rotation.x = clampf(atan2(face_y - cam.global_position.y, flat) - below, -0.5, 0.5)


## While the giver talks the cursor is shown and the player cannot move (same as the repair dialog).
func _freeze_for_briefing() -> void:
	if _brief_frozen:
		return
	_brief_frozen = true
	_brief_was_paused = get_tree().paused
	_brief_mouse = Input.get_mouse_mode()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	for a in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"interact", &"use_tool"]:
		Input.action_release(a)
	if _giver:
		_giver.process_mode = Node.PROCESS_MODE_ALWAYS     # keeps talking and turning while the room is frozen
	get_tree().paused = true


func _unfreeze_after_briefing() -> void:
	if not _brief_frozen:
		return
	_brief_frozen = false
	if _giver:
		_giver.process_mode = Node.PROCESS_MODE_INHERIT
	get_tree().paused = _brief_was_paused
	if _brief_mouse == Input.MOUSE_MODE_CAPTURED and not Global.is_mobile:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)


func _on_speech_ok() -> void:
	Global.play_click()
	TTSManager.stop()
	_speech.visible = false
	_unfreeze_after_briefing()
	if state != State.BRIEFING:
		return
	state = State.FAULT
	_build_fault()
	var d := _beacon_distance()
	_auto_armed = (d > AUTO_INSPECT_RANGE)
	if _beacon:
		_draw_path_to(_beacon.global_position)
	if _giver_human:
		_giver_human.anim_player.play(&"point")
	_refresh_card()


func _anchor_node(target: String) -> Node3D:
	if target == "desk":
		var desk := host.find_child("TABLE_2", true, false) as Node3D
		if desk != null:
			return desk
		var spray := host.find_child("Cleaning_Spray", true, false) as Node3D
		if spray != null:
			return spray
	var node_name := {"pc": "AssemblyArea", "ups": "UPS_Main", "switch": "SERVER_SWITCH"}.get(target, "AssemblyArea") as String
	var n := host.find_child(node_name, true, false) as Node3D
	if n == null:
		n = host.find_child("AssemblyArea", true, false) as Node3D
	return n


## Where the fault marker stands for `anchor`: its origin, unless its model sits far from that origin.
## TABLE_2.glb is like that (origin about 50 units outside the room while the table stands next to
## the cleaning tools), so the marker goes on top of the visible model instead.
func _anchor_point(anchor: Node3D) -> Vector3:
	if anchor == null:
		return Vector3.ZERO
	var origin := anchor.global_position
	var box := AABB()
	var found := false
	for m in [anchor] + anchor.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		box = box.merge(b) if found else b
		found = true
	if not found:
		return origin
	var c := box.get_center()
	if Vector2(c.x - origin.x, c.z - origin.z).length() < 8.0:
		return origin
	return Vector3(c.x, box.end.y, c.z)


func _build_fault() -> void:
	var anchor := _anchor_node(String(problem.get("target", "pc")))
	_beacon = Node3D.new()
	_beacon.name = "RandomQuestFault"
	_beacon.process_mode = Node.PROCESS_MODE_ALWAYS
	host.add_child(_beacon)
	var base := _anchor_point(anchor)
	_beacon.global_position = base + Vector3(0, 1.6, 0)
	_beacon.set_meta("base", _beacon.global_position)
	_fx_nodes = {}
	var kind := String(problem.get("fault", "smoke"))

	var mark := Label3D.new()
	mark.text = "⚠"
	mark.font_size = 96
	mark.pixel_size = 0.012
	mark.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	mark.no_depth_test = true
	mark.modulate = Color(1.0, 0.78, 0.15)
	mark.outline_size = 16
	mark.position = Vector3(0, 1.9, 0)
	mark.render_priority = 5
	_beacon.add_child(mark)
	_fx_nodes["mark"] = mark

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 0.9
	torus.outer_radius = 1.05
	ring.mesh = torus
	ring.material_override = _glow(Color(1.0, 0.7, 0.1))
	ring.position = Vector3(0, -0.5, 0)
	_beacon.add_child(ring)
	_fx_nodes["ring"] = ring

	var light := OmniLight3D.new()
	light.omni_range = 9.0
	light.light_energy = 1.2
	light.light_color = Color(1.0, 0.5, 0.2)
	_beacon.add_child(light)
	_fx_nodes["light"] = light

	match kind:
		"smoke":
			_fx_nodes["particles"] = _particles(Color(0.25, 0.25, 0.27, 0.8), 0.9, 40, Vector3(0, 1, 0), 1.4, 2.6)
		"sparks":
			var sp := _particles(Color(1.0, 0.85, 0.3), 0.14, 36, Vector3(0, 1, 0), 5.0, 1.0, 180.0)
			_fx_nodes["particles"] = sp
			light.light_color = Color(1.0, 0.85, 0.3)
		"overheat":
			_fx_nodes["particles"] = _particles(Color(1.0, 1.0, 1.0, 0.35), 0.7, 36, Vector3(0, 1, 0), 2.4, 1.6)
			light.light_color = Color(1.0, 0.25, 0.1)
			light.light_energy = 2.4
		"flicker":
			light.light_color = Color(0.5, 0.7, 1.0)
		"shake":
			_fx_nodes["particles"] = _particles(Color(0.75, 0.7, 0.62, 0.9), 0.18, 28, Vector3(0, -1, 0), 1.2, 1.4, 25.0)
		"blink":
			var led := MeshInstance3D.new()
			led.mesh = SphereMesh.new()
			(led.mesh as SphereMesh).radius = 0.35
			(led.mesh as SphereMesh).height = 0.7
			led.material_override = _glow(Color(1.0, 0.1, 0.1))
			led.position = Vector3(0, 0.6, 0)
			_beacon.add_child(led)
			_fx_nodes["led"] = led
		"unplug":
			var pivot := Node3D.new()
			pivot.position = Vector3(0, 1.2, 0)
			_beacon.add_child(pivot)
			var wire := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.07
			cyl.bottom_radius = 0.07
			cyl.height = 1.6
			wire.mesh = cyl
			wire.material_override = _glow(Color(0.2, 0.45, 1.0))
			wire.position = Vector3(0, -0.8, 0)
			pivot.add_child(wire)
			var plug := MeshInstance3D.new()
			var pm := BoxMesh.new()
			pm.size = Vector3(0.3, 0.3, 0.4)
			plug.mesh = pm
			plug.material_override = _glow(Color(0.9, 0.9, 0.95))
			plug.position = Vector3(0, -1.65, 0)
			pivot.add_child(plug)
			_fx_nodes["pivot"] = pivot
			_fx_nodes["particles"] = _particles(Color(1.0, 0.85, 0.3), 0.12, 20, Vector3(0, -1, 0), 3.0, 0.6, 120.0)
			(_fx_nodes["particles"] as Node3D).position = Vector3(0, -0.4, 0)


func _glow(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = 1.8
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m


func _particles(color: Color, size: float, amount: int, dir: Vector3, speed: float, lifetime: float, spread: float = 18.0) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.direction = dir
	p.spread = spread
	p.initial_velocity_min = speed * 0.6
	p.initial_velocity_max = speed
	p.gravity = Vector3.ZERO if dir.y > 0.0 and speed < 4.0 else Vector3(0, -6.0, 0)
	p.scale_amount_min = size * 0.6
	p.scale_amount_max = size
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.radial_segments = 6
	mesh.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if color.a < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
	mesh.material = mat
	p.mesh = mesh
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	_beacon.add_child(p)
	return p


func _animate_beacon(delta: float) -> void:
	if _beacon == null or not is_instance_valid(_beacon):
		return
	var kind := String(problem.get("fault", ""))
	var mark := _fx_nodes.get("mark") as Node3D
	if mark:
		mark.position.y = 1.9 + 0.15 * sin(_time * 3.0)
	var ring := _fx_nodes.get("ring") as Node3D
	if ring:
		var s := 1.0 + 0.12 * sin(_time * 4.0)
		ring.scale = Vector3(s, s, s)
	var light := _fx_nodes.get("light") as OmniLight3D
	var fix_ratio := clampf(_fix_progress, 0.0, 1.0)
	match kind:
		"flicker":
			if light and fmod(_time, 0.07) < delta:
				light.light_energy = _rng.randf_range(0.0, 2.6)
		"blink":
			var led := _fx_nodes.get("led") as Node3D
			if led:
				led.visible = int(_time * 2.5) % 2 == 0
		"shake":
			var base: Vector3 = _beacon.get_meta("base", _beacon.global_position)
			_beacon.global_position = base + Vector3(_rng.randf_range(-0.12, 0.12), 0.0, _rng.randf_range(-0.12, 0.12)) * (1.0 - fix_ratio)
		"unplug":
			var pivot := _fx_nodes.get("pivot") as Node3D
			if pivot:
				pivot.rotation.z = 0.55 * sin(_time * 2.4) * (1.0 - fix_ratio * 0.8)
		"overheat":
			if light:
				light.light_energy = 1.6 + 1.0 * sin(_time * 5.0)
	if _tool_prop and is_instance_valid(_tool_prop):
		_animate_tool(delta)


# --------------------------------------------------------------------------------------------------
# Repair props
func _start_tool_prop() -> void:
	_clear_tool_prop()
	_tool_prop = Node3D.new()
	_tool_prop.position = Vector3(0, 0.9, 1.4)
	_beacon.add_child(_tool_prop)
	var kind := String(problem.get("fix_anim", "wrench"))
	var steel := _glow(Color(0.75, 0.8, 0.88))
	match kind:
		"wrench":
			_prop_box(Vector3(0.16, 1.1, 0.16), Vector3.ZERO, steel)
			_prop_box(Vector3(0.5, 0.2, 0.16), Vector3(0, 0.6, 0), steel)
		"cable":
			_prop_box(Vector3(0.14, 0.14, 1.2), Vector3.ZERO, _glow(Color(0.2, 0.5, 1.0)))
			_prop_box(Vector3(0.35, 0.3, 0.3), Vector3(0, 0, 0.7), _glow(Color(0.95, 0.95, 1.0)))
		"clean":
			_prop_box(Vector3(0.7, 0.12, 0.3), Vector3.ZERO, _glow(Color(0.55, 0.35, 0.2)))
			_prop_box(Vector3(0.7, 0.2, 0.08), Vector3(0, -0.15, 0), _glow(Color(0.95, 0.9, 0.6)))
		_:
			_prop_box(Vector3(0.5, 0.12, 0.5), Vector3.ZERO, _glow(Color(0.25, 0.8, 0.4)))
			_prop_box(Vector3(0.3, 0.08, 0.3), Vector3(0, 0.15, 0), _glow(Color(0.9, 0.85, 0.2)))


func _prop_box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	_tool_prop.add_child(mi)


func _animate_tool(_delta: float) -> void:
	if not _holding_or_working():
		return
	var kind := String(problem.get("fix_anim", "wrench"))
	match kind:
		"wrench":
			_tool_prop.rotation.z = sin(_time * 9.0) * 0.9
		"cable":
			_tool_prop.position.z = 1.4 + 0.5 * sin(_time * 6.0)
		"clean":
			_tool_prop.position.x = 0.8 * sin(_time * 8.0)
			_tool_prop.rotation.y = 0.3 * sin(_time * 8.0)
		_:
			_tool_prop.position.y = 0.9 + 0.35 * absf(sin(_time * 5.0))
			_tool_prop.rotation.y = _time * 2.0


func _holding_or_working() -> bool:
	return state == State.REPAIR


func _clear_tool_prop() -> void:
	if _tool_prop and is_instance_valid(_tool_prop):
		_tool_prop.queue_free()
	_tool_prop = null


func _clear_fault() -> void:
	_clear_path()
	_clear_tool_prop()
	if _beacon and is_instance_valid(_beacon):
		_beacon.queue_free()
	_beacon = null
	_fx_nodes = {}


func _success_burst() -> void:
	if _beacon == null:
		return
	var burst := CPUParticles3D.new()
	burst.one_shot = true
	burst.emitting = true
	burst.amount = 48
	burst.lifetime = 1.2
	burst.explosiveness = 1.0
	burst.direction = Vector3.UP
	burst.spread = 180.0
	burst.initial_velocity_min = 3.0
	burst.initial_velocity_max = 7.0
	burst.gravity = Vector3(0, -4.0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _glow(Color(0.3, 1.0, 0.5))
	burst.mesh = sm
	host.add_child(burst)
	burst.global_position = _beacon.global_position
	get_tree().create_timer(2.0).timeout.connect(burst.queue_free)


# --------------------------------------------------------------------------------------------------
# Dialog (diagnosis, then hold-to-repair)
func _open_dialog() -> void:
	if _dialog == null or state != State.FAULT:
		return
	state = State.DIAGNOSE
	_was_paused = get_tree().paused
	_prev_mouse_mode = Input.get_mouse_mode()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	for a in [&"move_forward", &"move_back", &"move_left", &"move_right", &"jump", &"sprint", &"interact", &"use_tool"]:
		Input.action_release(a)
	get_tree().paused = true
	_dialog.name = "RandomQuestDialog"
	if _dialog.get_parent() == null:
		host.add_child(_dialog)
	_dialog.visible = true
	var g: Dictionary = GIVERS[String(problem["_giver"])]
	_dlg_title.text = "⚠  %s   ·   %s" % [problem["title"], problem["coc"]]
	_dlg_text.text = "%s asks: %s" % [g["name"], problem["question"]]
	_dlg_feedback.text = "Your first answer decides the points." if _first_pick < 0 else ""
	_dlg_feedback.add_theme_color_override("font_color", Color(0.75, 0.85, 0.95, 0.8))
	_dlg_repair.visible = false
	_dlg_choices.visible = true
	_dlg_close.visible = true
	var choices: Array = problem.get("choices", []) as Array
	for i in _choice_buttons.size():
		var b: Button = _choice_buttons[i]
		if i < choices.size():
			b.visible = true
			b.disabled = false
			b.modulate = Color.WHITE
			var src: int = _choice_order[i] if i < _choice_order.size() else i
			b.text = "%s   %s" % ["ABCD"[i], String(choices[src])]
		else:
			b.visible = false
	if _diagnosed:                       # "Not now" during the repair: no second diagnosis
		_dlg_feedback.text = "You already found the problem. Finish the repair."
		_begin_repair()
	_refresh_card()


func _close_dialog(back_to_fault: bool) -> void:
	TTSManager.stop()
	if _dialog:
		_dialog.visible = false
		if _dialog.get_parent():
			_dialog.get_parent().remove_child(_dialog)
	get_tree().paused = _was_paused
	if _prev_mouse_mode == Input.MOUSE_MODE_CAPTURED and not Global.is_mobile:
		Global.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	_reopen_cooldown = 0.5
	_holding = false
	if back_to_fault and state in [State.DIAGNOSE, State.REPAIR]:
		state = State.FAULT
		_auto_armed = false
		_clear_tool_prop()
		if _beacon:
			_draw_path_to(_beacon.global_position)
	_refresh_card()


func _on_choice(index: int) -> void:
	if state != State.DIAGNOSE:
		return
	Global.play_click()
	var picked: int = _choice_order[index] if index < _choice_order.size() else index
	var right := picked == int(problem["answer"])
	if _first_pick < 0:
		_first_pick = picked
		if not right:
			_record_attempt()            # now, so skipping or leaving cannot hide it
			_refresh_card()              # this job pays nothing now
	var b: Button = _choice_buttons[index]
	if right:
		_diagnosed = true
		for c in _choice_buttons:
			c.disabled = true
		b.modulate = Color(0.5, 1.0, 0.6)
		_dlg_feedback.text = "✔  That is the diagnosis. Now fix it."
		_dlg_feedback.add_theme_color_override("font_color", Color(0.3, 1.0, 0.6))
		GameAudio.play("toggle_on", -6.0)
		_begin_repair()
	else:
		b.disabled = true
		b.modulate = Color(1.0, 0.45, 0.45)
		_dlg_feedback.text = "✘  Not quite, so this job earns no points. You can still fix it.  Hint: %s" % problem.get("hint", "")
		_dlg_feedback.add_theme_color_override("font_color", Color(1.0, 0.6, 0.5))
		GameAudio.play("error", -8.0)
		GameAudio.vibrate(60)
		var tw := create_tween()
		tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		tw.tween_property(b, "modulate", Color(1.0, 0.2, 0.2), 0.08)
		tw.tween_property(b, "modulate", Color(1.0, 0.45, 0.45), 0.12)
		if _giver_human:
			_giver_human.anim_player.play(&"worry")


func _begin_repair() -> void:
	_work = REPAIRS.make(host, problem, _touch)
	if _work != null:
		_start_work()
		return
	state = State.REPAIR
	_dlg_choices.visible = false
	_dlg_repair.visible = true
	_dlg_fix_label.text = "🔧  %s" % problem.get("fix_label", "Repair")
	_dlg_bar.value = clampf(_fix_progress, 0.0, 1.0) * 100.0
	_start_tool_prop()


## The repair is done in the room: the dialog closes and the card says what to do next.
func _start_work() -> void:
	state = State.WORK
	_close_dialog(false)
	_work_spot = Vector3.INF
	_work.call("start")
	_show_toast("✔  That is the diagnosis. Now do it: %s." % problem.get("fix_label", "repair it"), 4.0)
	_refresh_card()


func _update_work(delta: float) -> void:
	if _work == null or get_tree().paused:
		return
	var done: bool = _work.call("step", delta)
	if String(_work.get("message")) != "":
		_show_toast("⚠  " + String(_work.get("message")), 5.0)
		_work.set("message", "")
		GameAudio.play("error", -8.0)
	if done:
		_end_work()
		_complete_job()
		return
	_card_line.text = String(_work.call("text"))
	if _beacon:
		# Out of the way of the hands: the ring and the smoke covered what is being repaired
		_beacon.visible = _beacon_distance() > WORK_MARKER_RANGE and not bool(_work.call("hides_marker"))
	var to: Vector3 = _work.call("spot")
	if not to.is_equal_approx(_work_spot):
		_work_spot = to
		if to == Vector3.INF:
			_clear_path()
		else:
			_draw_path_to(to)


func _end_work() -> void:
	if _work:
		_work.call("stop")
	_work = null
	if _beacon and is_instance_valid(_beacon):
		_beacon.visible = true


func _update_repair(delta: float) -> void:
	var working := _holding or Input.is_action_pressed("interact")
	if _dialog == null or not _dialog.visible:
		return
	_dlg_hold.text = "Working…" if working else "🔧  Hold to repair"
	if working:
		var step: float = delta / (maxf(0.5, float(problem.get("fix_seconds", 2.5))) * 0.8)
		if int(_fix_progress * 8.0) != int((_fix_progress + step) * 8.0):
			GameAudio.play("tick", -14.0, 0.9 + _fix_progress * 0.4)
		_fix_progress += step
		_dlg_bar.value = clampf(_fix_progress, 0.0, 1.0) * 100.0
		if _fix_progress >= 1.0:
			_complete_job()


func _on_hold_down() -> void:
	_holding = true


func _on_hold_up() -> void:
	_holding = false


func _complete_job() -> void:
	state = State.DONE
	_holding = false
	_clear_path()
	if _dialog and _dialog.visible:
		_close_dialog(false)             # a real repair closed it before it began
	_success_burst()
	if _attempt.is_empty():
		_record_attempt()
	var pts: int = int(_attempt["points"])
	points_total += pts
	_last_points = pts
	jobs_done += 1
	_streak = _streak + 1 if _first_right() else 0
	_best_streak = maxi(_best_streak, _streak)
	GameAudio.play("success", -4.0)
	GameAudio.vibrate(80)
	var secs := (Time.get_ticks_msec() - _job_started_ms) / 1000.0
	var pts_text := ("+%d points" % pts) if pts > 0 else "Fixed, but no points (first diagnosis was wrong)"
	_show_toast("✅  %s   ·   %d s%s%s" % [pts_text, int(secs), ("   ·   🔥 streak x%d" % _streak) if _streak >= 2 else "", "\n(log in to save points)" if pts > 0 and not Global.is_logged_in() else ""], 4.0)
	if _speech and _giver_human:                       # the giver says thank you
		var g: Dictionary = GIVERS.get(String(problem.get("_giver", "")), {})
		_speech_name.text = "%s  ·  %s" % [g.get("name", ""), g.get("role", "")]
		var success_text := String(problem.get("success", ""))
		_speech_text.text = "Thank you! %s" % success_text
		_speech_ok.visible = false
		_speech.visible = true
		var giver_key := String(problem.get("_giver", "sophie"))
		TTSManager.speak("Thank you! " + success_text, giver_key)
		get_tree().create_timer(3.6).timeout.connect(func():
			if is_instance_valid(_speech) and state != State.BRIEFING:
				_speech.visible = false
				_speech_ok.visible = true)
	if _giver_human:
		_giver_human.anim_player.speed_scale = 1.0
		_giver_human.anim_player.play(&"cheer")
	var fading := _beacon
	if fading:
		var tw := create_tween().set_parallel(true)
		tw.tween_property(fading, "scale", Vector3.ZERO, 0.6)
		tw.chain().tween_callback(_end_fade.bind(fading.get_instance_id()))
	_refresh_card()
	job_finished.emit(_attempt)
	get_tree().create_timer(3.0).timeout.connect(_finish_job.bind(_job_serial))


## The marker of a finished job has shrunk away. After Next Job, _beacon may be the new job's already.
func _end_fade(id: int) -> void:
	if is_instance_valid(_beacon) and _beacon.get_instance_id() == id:
		_clear_fault()
		return
	var old := instance_from_id(id) as Node
	if old:
		old.queue_free()


## Only a right first diagnosis counts.
func _first_right() -> bool:
	return _first_pick == int(problem.get("answer", -1))


## Writes this job's one graded attempt to the profile and sends it. The server grades the letter (the
## first pick) and pays the graded job's fixed XP, so the points here match what the profile will show.
## Every job pays every time: earning points by playing on is what this mode is for.
func _record_attempt() -> void:
	var graded := _server_job(problem)
	var right := _first_right()
	_attempt = {
		"session_id": Crypto.new().generate_random_bytes(12).hex_encode(),
		"points": int(graded.get("points", 10)) if right else 0,
		"bonus": 0,
		"correct": 1 if right else 0,
		"total": 1,
		"time_seconds": (Time.get_ticks_msec() - _job_started_ms) / 1000.0,
		"finished_at": int(Time.get_unix_time_from_system()),
		"quiz_id": int(graded.get("quiz_id", 0)),
		"user_id": Global.logged_in_user_id,
		"answers": [{
			"id": String(problem["id"]),
			"db_id": int(graded.get("db_id", 0)),
			"letter": _server_letter(graded),
			"coc": String(problem["coc"]),
			"category": "Random Quest",
			"correct": right,
		}],
	}
	if right and problem.has("repair"):
		_attempt["target"] = int(_attempt["points"])      # sent again if the server pays less (QuizSyncManager._top_up)
	if Global.is_logged_in():
		_shown_points[_attempt["session_id"]] = int(_attempt["points"])
		QuizHistory.record(_attempt)
		QuizSyncManager.submit(_attempt)


## The server has paid a job: the card counts its XP, which can differ a little from the job's points.
func _on_synced(result: Dictionary, response: Dictionary) -> void:
	var sid := String(result.get("session_id", ""))
	if not _shown_points.has(sid) or not response.has("exp_earned"):
		return
	var earned := int(response["exp_earned"])
	points_total += earned - int(_shown_points[sid])
	_shown_points.erase(sid)
	if state == State.DONE and String(_attempt.get("session_id", "")) == sid:
		_last_points = earned
	_refresh_card()


## The job the server grades for `p`: itself, or the job named by its "grade_as". A job the server
## does not have yet names one of the same COC that it does have, so the job still counts on the
## account without changing the backend (the server's log then shows that job's title).
func _server_job(p: Dictionary) -> Dictionary:
	var twin := String(p.get("grade_as", ""))
	if twin != "":
		for q in _problems:
			if String(q["id"]) == twin:
				return q
	return p


## The letter sent to the server: the player's first pick for the job itself; for a stand-in job,
## its right letter when the first pick was right and a wrong one when it was not.
func _server_letter(graded: Dictionary) -> String:
	var right := int(graded["answer"])
	if String(graded["id"]) == String(problem["id"]):
		return "ABCD"[_first_pick if _first_pick >= 0 else right]
	return "ABCD"[right if _first_right() else (right + 1) % 4]


## `serial`: the job this ends (the timer of a job that Next Job already ended does nothing).
func _finish_job(serial: int = -1) -> void:
	if state != State.DONE or (serial >= 0 and serial != _job_serial):
		return
	_clear_path()
	_leaving = true
	state = State.IDLE
	_next_job_in = 1.5 if dedicated else _rng.randf_range(240.0, 480.0)
	problem = {}
	_refresh_card()


## "Next Job": also right after a job, while the giver is still saying thank you.
func _on_next_job() -> void:
	Global.play_click()
	if state == State.DONE:
		TTSManager.stop()
		_speech.visible = false
		_finish_job()
	start_job()


## "Skip job": drop the current job without points (a wrong answer already given stays recorded) and (in the dedicated mode) get a new one soon.
func skip_job() -> void:
	if state in [State.IDLE, State.DONE]:
		return
	Global.play_click()
	TTSManager.stop()
	_clear_path()
	if _dialog and _dialog.visible:
		_close_dialog(false)
	_end_work()
	_speech.visible = false
	_unfreeze_after_briefing()
	_clear_fault()
	_leaving = true
	state = State.IDLE
	_streak = 0
	_next_job_in = 1.5 if dedicated else _rng.randf_range(120.0, 300.0)
	problem = {}
	_refresh_card()


# --------------------------------------------------------------------------------------------------
# HUD
func _build_hud() -> void:
	var ui := host.get_node_or_null("UI")
	if ui == null:
		return
	_hud = Control.new()
	_hud.name = "RandomQuestHUD"
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(_hud)
	_hud.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var top_wrap := VBoxContainer.new()
	top_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_wrap.add_theme_constant_override("separation", 8)
	_hud.add_child(top_wrap)
	top_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_wrap.offset_top = 14
	_card = PanelContainer.new()
	_card.add_theme_stylebox_override("panel", UITheme.panel(12, UITheme.BG, Color(1.0, 0.75, 0.2, 0.6), 10))
	_card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card.custom_minimum_size = Vector2(340, 0)
	_card.visible = false
	if _touch:
		# Phones: the room is frozen while the giver talks; without this the card's Skip job button
		# (a phone has no X key) could not be tapped until the briefing was over.
		_card.process_mode = Node.PROCESS_MODE_ALWAYS
	top_wrap.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	var sides: HBoxContainer = null
	if _touch:
		# Phones: a low card, the job on the left and its buttons on the right, so the room stays in view.
		sides = HBoxContainer.new()
		sides.add_theme_constant_override("separation", 12)
		_card.add_child(sides)
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_theme_constant_override("separation", 0)
		sides.add_child(v)
	else:
		_card.add_child(v)
	var big := 1.25 if _touch else 1.0
	var vw := host.get_viewport().get_visible_rect().size.x if host else 1280.0
	_card.custom_minimum_size = Vector2(minf(340.0 * big, vw - 140.0), 0)
	if _touch:
		_card.custom_minimum_size.x = minf(470.0, vw - 440.0)      # clear of Workshop and Pause
	_card_title = UITheme.label("", int(15 * big), Color(1.0, 0.8, 0.3))
	v.add_child(_card_title)
	_card_line = UITheme.label("", int(12 * big), UITheme.TEXT)
	_card_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_card_line.custom_minimum_size.x = _card.custom_minimum_size.x - (170 if _touch else 20)
	v.add_child(_card_line)
	_card_stats = UITheme.label("", int(11 * big), UITheme.MUTED)
	v.add_child(_card_stats)
	var row: BoxContainer = VBoxContainer.new() if _touch else HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	if _touch:
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.custom_minimum_size.x = 130
		sides.add_child(row)
	else:
		row.add_theme_constant_override("separation", 8)
		v.add_child(row)
	_inspect_btn = Button.new()
	_inspect_btn.text = "🔍  Inspect  %s" % ("[E]" if not _touch else "")
	_inspect_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(_inspect_btn, &"primary", int(13 * big))
	_inspect_btn.custom_minimum_size.y = 44 if _touch else 0
	_inspect_btn.visible = false
	_inspect_btn.pressed.connect(func():
		if state == State.FAULT and _near_beacon() and _is_calm():
			Global.play_click()
			_open_dialog())
	row.add_child(_inspect_btn)
	_skip_btn = Button.new()
	_skip_btn.text = ("Skip job  %s" % FreeBuildWorkshop.key_hint(&"skip_job")).strip_edges()
	_skip_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(_skip_btn, &"ghost", int(12 * big))
	_skip_btn.custom_minimum_size.y = 40 if _touch else 0
	_skip_btn.pressed.connect(skip_job)
	row.add_child(_skip_btn)
	if _touch:
		for b in [_inspect_btn, _skip_btn]:
			b.set_meta(&"mobile_ui_skip", true)      # two of them fit in the low card
	_next_btn = Button.new()
	_next_btn.text = "Next Job  ▶"
	_next_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(_next_btn, &"primary", int(12 * big))
	_next_btn.custom_minimum_size.y = 52 if _touch else 0
	_next_btn.visible = false
	_next_btn.pressed.connect(_on_next_job)
	row.add_child(_next_btn)

	var bottom_wrap := VBoxContainer.new()
	bottom_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bottom_wrap.alignment = BoxContainer.ALIGNMENT_END
	_hud.add_child(bottom_wrap)
	bottom_wrap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_wrap.offset_bottom = -14 if _touch else -120          # phones: between the joystick and the buttons
	_speech = PanelContainer.new()
	_speech.process_mode = Node.PROCESS_MODE_ALWAYS      # its button must work while the game is frozen
	_speech.add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG, Color(0.0, 0.85, 1.0, 0.6), 14))
	_speech.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_speech.custom_minimum_size = Vector2(minf(560.0, vw - 32.0), 0)
	if _touch:
		_speech.custom_minimum_size.x = minf(540.0, vw - 500.0)
		_speech.visibility_changed.connect(_refresh_card)      # the job card waits while the giver talks
	_speech.visible = false
	bottom_wrap.add_child(_speech)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 6)
	_speech.add_child(sv)
	_speech_name = UITheme.label("", int(15 * big), UITheme.ACCENT)
	sv.add_child(_speech_name)
	_speech_text = UITheme.label("", int(14 * big), UITheme.TEXT)
	_speech_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_speech_text.custom_minimum_size.x = _speech.custom_minimum_size.x - 30
	sv.add_child(_speech_text)
	_speech_ok = Button.new()
	_speech_ok.text = "I'll take a look  ▶"
	_speech_ok.focus_mode = Control.FOCUS_ALL
	UITheme.button(_speech_ok, &"primary", int(14 * big))
	_speech_ok.custom_minimum_size.y = 56 if _touch else 0
	_speech_ok.pressed.connect(_on_speech_ok)
	if _touch:
		var answers := HBoxContainer.new()
		answers.add_theme_constant_override("separation", 8)
		sv.add_child(answers)
		_speech_ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		answers.add_child(_speech_ok)
		var pass_up := Button.new()
		pass_up.text = "Skip job"
		pass_up.focus_mode = Control.FOCUS_NONE
		UITheme.button(pass_up, &"ghost", 15)
		pass_up.custom_minimum_size = Vector2(110, 56)
		pass_up.pressed.connect(skip_job)
		answers.add_child(pass_up)
	else:
		sv.add_child(_speech_ok)

	_toast = UITheme.label("", int(15 * big), Color(0.5, 1.0, 0.7))
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_toast.custom_minimum_size.x = minf(520.0, vw - 32.0)
	_toast.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_toast.visible = false
	top_wrap.add_child(_toast)

	_build_dialog()


func _build_dialog() -> void:
	_dialog = CanvasLayer.new()
	_dialog.name = "RandomQuestDialog"
	_dialog.layer = 40
	_dialog.process_mode = Node.PROCESS_MODE_ALWAYS
	_dialog.visible = false
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	_dialog.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	dim.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel(16, UITheme.BG, Color(1.0, 0.75, 0.2, 0.7), 18))
	var big := 1.25 if _touch else 1.0
	var vw := host.get_viewport().get_visible_rect().size.x if host else 1280.0
	var dw := minf(560.0 * (1.1 if _touch else 1.0), vw - 32.0)
	panel.custom_minimum_size = Vector2(dw, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	_dlg_title = UITheme.label("", int(17 * big), Color(1.0, 0.8, 0.3))
	_dlg_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_title.custom_minimum_size.x = dw - 40
	v.add_child(_dlg_title)
	_dlg_text = UITheme.label("", int(15 * big), UITheme.TEXT)
	_dlg_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_text.custom_minimum_size.x = dw - 40
	v.add_child(_dlg_text)
	_dlg_choices = VBoxContainer.new()
	_dlg_choices.add_theme_constant_override("separation", 6)
	v.add_child(_dlg_choices)
	for i in 4:
		var b := Button.new()
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(dw - 40, 56.0 if _touch else UITheme.MIN_TOUCH)
		UITheme.button(b, &"secondary", int(14 * big))
		b.pressed.connect(_on_choice.bind(i))
		_dlg_choices.add_child(b)
		_choice_buttons.append(b)
	_dlg_feedback = UITheme.label("", int(13 * big), UITheme.MUTED)
	_dlg_feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_dlg_feedback.custom_minimum_size.x = dw - 40
	v.add_child(_dlg_feedback)
	_dlg_repair = VBoxContainer.new()
	_dlg_repair.add_theme_constant_override("separation", 8)
	_dlg_repair.visible = false
	v.add_child(_dlg_repair)
	_dlg_fix_label = UITheme.label("", int(15 * big), UITheme.TEXT)
	_dlg_repair.add_child(_dlg_fix_label)
	_dlg_bar = ProgressBar.new()
	_dlg_bar.custom_minimum_size = Vector2(dw - 40, 26)
	_dlg_bar.show_percentage = false
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.3, 1.0, 0.5)
	fill.set_corner_radius_all(6)
	var back := StyleBoxFlat.new()
	back.bg_color = Color(0.12, 0.16, 0.28)
	back.set_corner_radius_all(6)
	_dlg_bar.add_theme_stylebox_override("fill", fill)
	_dlg_bar.add_theme_stylebox_override("background", back)
	_dlg_repair.add_child(_dlg_bar)
	_dlg_hold = Button.new()
	_dlg_hold.text = "🔧  Hold to repair"
	_dlg_hold.focus_mode = Control.FOCUS_NONE
	_dlg_hold.custom_minimum_size = Vector2(dw - 40, 72 if _touch else 64)
	UITheme.button(_dlg_hold, &"primary", 18)
	_dlg_hold.button_down.connect(_on_hold_down)
	_dlg_hold.button_up.connect(_on_hold_up)
	_dlg_repair.add_child(_dlg_hold)
	_dlg_repair.add_child(UITheme.label("Keep holding the button until the bar is full." if _touch else "Keep holding the button (or the Interact key) until the bar is full.", 11, UITheme.MUTED))
	_dlg_close = Button.new()
	_dlg_close.text = "Not now"
	_dlg_close.focus_mode = Control.FOCUS_NONE
	UITheme.button(_dlg_close, &"ghost", int(12 * big))
	_dlg_close.custom_minimum_size.y = 48 if _touch else 0
	_dlg_close.pressed.connect(func():
		Global.play_click()
		_close_dialog(true))
	v.add_child(_dlg_close)


func _update_inspect_prompt() -> void:
	if _inspect_btn:
		_inspect_btn.visible = state == State.FAULT and _near_beacon()
	if _card_line and state == State.FAULT:
		_card_line.text = "Walk to the ⚠ marker to inspect it." if not _near_beacon() else ("Tap Inspect." if _touch else "Press Interact (E) or click Inspect.")


func _refresh_card() -> void:
	if _card == null:
		return
	_card.visible = (state != State.IDLE or dedicated) and not (_touch and _speech != null and _speech.visible)
	_card_stats.text = "Jobs done: %d    Points: %d%s" % [jobs_done, points_total, ("    🔥 x%d" % _streak) if _streak >= 2 else ""]
	if not problem.is_empty() and state != State.DONE:
		# What this job pays, so the longer real repairs are worth taking; nothing after a wrong first answer
		var missed := _first_pick >= 0 and not _first_right()
		_card_stats.text += "    This job: %d points" % (0 if missed else int(_server_job(problem).get("points", 10)))
	match state:
		State.IDLE:
			_card_title.text = "🔧  Random Quests"
			_card_line.text = "Waiting for the next job…"
			_skip_btn.visible = false
			if _next_btn: _next_btn.visible = dedicated
		State.ARRIVING:
			var g: Dictionary = GIVERS[String(problem["_giver"])]
			_card_title.text = "🔧  %s" % problem["title"]
			_card_line.text = "%s is coming to see you…" % g["name"]
			_skip_btn.visible = true
			if _next_btn: _next_btn.visible = false
		State.BRIEFING:
			_card_title.text = "🔧  %s" % problem["title"]
			_card_line.text = "Listen to the problem."
			_skip_btn.visible = true
			if _next_btn: _next_btn.visible = false
		State.FAULT, State.DIAGNOSE, State.REPAIR, State.WORK:
			_card_title.text = "🔧  %s   (%s)" % [problem["title"], problem["coc"]]
			_skip_btn.visible = true
			if _next_btn: _next_btn.visible = false
		State.DONE:
			_card_title.text = "✅  Job done!"
			_card_line.text = ("+%d points earned" % _last_points) if _last_points > 0 else "No points: the first diagnosis was wrong"
			_skip_btn.visible = false
			if _next_btn: _next_btn.visible = dedicated
	if state != State.FAULT:
		_inspect_btn.visible = false


func _show_toast(msg: String, seconds: float) -> void:
	if _toast == null:
		return
	_toast.text = msg
	_toast.visible = true
	_toast.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_interval(seconds)
	tw.tween_property(_toast, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _toast.visible = false)


func _draw_path_to(target: Vector3) -> void:
	_clear_path()
	_path_active = true
	_path_to = target
	_path_flow_offset = 0.0
	var pl := _player()
	if pl == null or host == null:
		return
	var start := pl.global_position
	start.y = FLOOR_Y + 0.05
	var end := target
	end.y = start.y
	var dir := end - start
	var dist := dir.length()
	if dist < 1.0:
		return
	var dir_norm := dir.normalized()
	var step_dist := 0.8
	var num_dots := clampi(int(dist / step_dist), 0, 40)
	var sphere := SphereMesh.new()
	sphere.radius = 0.06
	sphere.height = 0.12
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.75, 0.2, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sphere.material = mat
	for i in num_dots:
		var mi := MeshInstance3D.new()
		mi.mesh = sphere
		mi.process_mode = Node.PROCESS_MODE_ALWAYS
		host.add_child(mi)
		mi.global_position = start + dir_norm * (i * step_dist)
		_path_dots.append(mi)


func _clear_path() -> void:
	_path_active = false
	for d in _path_dots:
		if is_instance_valid(d):
			d.queue_free()
	_path_dots.clear()


func _animate_path(delta: float) -> void:
	if not _path_active or _path_dots.is_empty():
		return
	_path_flow_offset += delta * 1.6
	if _path_flow_offset >= 0.8:
		_path_flow_offset = 0.0
	var pl := _player()
	if pl == null or _beacon == null or not is_instance_valid(_beacon):
		_clear_path()
		return
	var start := pl.global_position
	start.y = FLOOR_Y + 0.05
	var end := _path_to
	end.y = start.y
	var dir := end - start
	var dist := dir.length()
	if dist < 2.2:
		for d in _path_dots:
			if is_instance_valid(d):
				d.visible = false
		return
	for d in _path_dots:
		if is_instance_valid(d):
			d.visible = true
	var dir_norm := dir.normalized()
	var step_dist := 0.8
	for i in _path_dots.size():
		var d := _path_dots[i]
		if not is_instance_valid(d):
			continue
		var cur := (float(i) * step_dist) + _path_flow_offset
		var fade := 1.0
		if cur < 1.0:
			fade = cur
		elif cur > dist - 1.0:
			fade = dist - cur
		fade = clampf(fade, 0.0, 1.0)
		d.transparency = 1.0 - (0.85 * fade)
		d.global_position = start + dir_norm * cur
