# Scripts/coc4/Coc4Job.gd
# COC 4.7 to 4.9 only: what the new maintenance jobs share, on top of the COC 3 job base. One PC per job,
# models the user placed in COC_Base (or a default table spot until they are saved), the clipboard
# and the restart screen. COC_BaseScript creates the job node in _apply_coc4_props.
extends "res://Scripts/coc3/Coc3Stage.gd"

const MODELS := "res://assets/MODELS2/"
const PARTS := "res://assets/PC_COMPONENTS MODELS/"
const PPE := preload("res://Scripts/coc4/Coc4Ppe.gd")
const LOOK := preload("res://Scripts/coc1/TrashLook.gd")

var job_pc := 1                  # 1 is PC_Main in COC_Base, 2 is PC 2 in ServerScene
var ppe: Node = null
var clip: Node3D = null


## After the hands have moved this frame, so what follows them stays with them.
func _ready() -> void:
	process_priority = 200


func setup_job(h: Node, mission: String, rows: Array, pc: int) -> void:
	setup_stage(h, mission, rows)
	job_pc = pc
	ppe = PPE.new()
	ppe.name = "Coc4Ppe"
	add_child(ppe)
	ppe.setup(h)


func next_pc() -> int:
	return job_pc


## Every form is as tall as what it holds, in the middle of the screen.
func open_window(node_name: String, title: String, size: Vector2) -> PanelContainer:
	var win := super.open_window(node_name, title, size)
	_fit_later(win)
	return win


func form(screen: Control, node_name: String, title: String, size: Vector2) -> VBoxContainer:
	var body := super.form(screen, node_name, title, size)
	_fit_later(screen.get_node(node_name) as Control)
	return body


func _fit_later(win: Control) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(win):
		return
	win.custom_minimum_size.y = 0.0
	win.size = Vector2(win.size.x, 0.0)
	win.position = ((win.get_parent() as Control).size - win.size) * 0.5


var booted := false
var _both_hands_time := 0.0
var _hand_low := 0.0


func step(delta: float) -> void:
	_hand_time = maxf(0.0, _hand_time - delta)
	_move_panel(delta)
	_move_follow(delta)
	if _carried or _hand_low > 0.0:
		# Down with the panel, then the empty hand comes back up gently
		_hand_low = (_panel_t - 1.0) * 0.8 if _carried and _panel_t > 1.0 else move_toward(_hand_low, 0.0, delta * 1.6)
		var right_arm := (host.get("_arms_node") as Node3D).get_node("Sway") as Node3D
		right_arm.position.y -= _hand_low
	if _both_hands_time > 0.0:
		_both_hands_time -= delta
		if _both_hands_time <= 0.0:
			remove_left_hand()
	if _left_arm:
		sync_left_hand()
		var sway := (host.get("_arms_node") as Node3D).get_node("Sway") as Node3D
		_left_arm.position = Vector3(-sway.position.x, sway.position.y, sway.position.z)     # reaches with the right one
	var arms = host.get("_arms_node")
	if arms:
		arms.reach_move.x = -0.03 if _left_arm else -0.15      # two hands stay apart


## Both gloved hands in view for a moment, while the gloves go on.
func show_both_hands() -> void:
	_both_hands_time = 2.2
	_left_hand_no_strap()


func holding() -> bool:
	return _both_hands_time > 0.0 or _carried != null or _hand_time > 0.0


var _hand_time := 0.0


## Plays a hand motion and keeps the hand in view while it runs.
func hand(kind: StringName) -> void:
	host._arm_action(kind)
	_hand_time = 0.9


## In front of the player, about where the hands are.
func near_hands() -> Vector3:
	return (host.player_camera as Camera3D).global_transform * Vector3(0.05, -0.22, -0.55)


## Takes `node` out of the fist so it can move on its own in the room.
func to_room(node: Node3D) -> void:
	if node.get_parent() == self:
		return
	var t := node.global_transform
	node.reparent(self, false)
	node.global_transform = t


var _table_cloth: Node3D = null


## The cloth sits on the dust at `point`, on a surface facing `up`, and goes round with the open hand,
## whose fingers rest on it. It keeps the same size on screen near and far.
func rub_cloth(point: Vector3, up: Vector3, active: bool, arms: Node, lift: float = 0.0) -> void:
	if not active:
		if _table_cloth:
			_table_cloth.visible = false
		return
	if _table_cloth == null:
		_table_cloth = Node3D.new()
		_table_cloth.name = "COC4_RubCloth"
		add_child(_table_cloth)
		var model := part_model(MODELS + "Microfiber_Cloth.glb", "Model")
		_table_cloth.add_child(model)
		fit(model, 1.0)
		model.position = -_world_box(model).get_center()
	var cam := (host.player_camera as Camera3D).global_transform
	var depth: float = (point - cam.origin).dot(-cam.basis.z)
	# Under the palm as the player sees it, so it goes round with the hand. `lift`: a wall is not always
	# square to the view, so the cloth stands off it instead of sinking in.
	var ray: Vector3 = (arms.right_socket as Node3D).global_position - cam.origin
	var facing := ray.dot(up)
	var plane := point + up * lift * depth
	var spot := plane
	if lift > 0.0:
		var view := host.player_camera as Camera3D
		spot = view.project_position(view.unproject_position((arms.right_socket as Node3D).global_position), depth * (1.0 - lift))
	elif absf(facing) > 0.01:
		spot = cam.origin + ray * ((plane - cam.origin).dot(up) / facing)
	var side := up.cross(Vector3.FORWARD if absf(up.z) < 0.9 else Vector3.RIGHT).normalized()
	_table_cloth.visible = true
	_table_cloth.global_transform = Transform3D(Basis(side, up, side.cross(up)).scaled(Vector3.ONE * 0.36 * (depth - lift * depth)), spot + up * 0.03)


func free_cloth() -> void:
	if _table_cloth:
		_table_cloth.queue_free()
		_table_cloth = null


var _carried: Node3D = null
var _carry_time := 0.0
const PANEL_STRAIGHT := 0.4      # how much of the path is the straight part at the case
var _panel_t := 0.0
var _panel_thin := 0
var _panel_goal := 1.0
var _panel_case := Transform3D()
var _panel_face := Basis()
var _panel_done := Callable()
var _follow: Node3D = null
var _follow_t := 0.0
var _follow_from := Transform3D()
var _follow_scale := 1.0
var _follow_spot := Vector3.ZERO
var _follow_through := false


## A big part comes into the space between both hands and stays there. `through`: the hands go through it.
func carry_two_hands(part: Node3D, size: float, spot := Vector3(0.0, -0.2, -0.62), through := false) -> void:
	_left_hand_no_strap()
	_follow = part
	_follow_spot = spot
	_follow_through = through
	_follow_t = 0.0
	_follow_from = part.global_transform
	_follow_scale = size


func _move_follow(delta: float) -> void:
	if _follow == null or not is_instance_valid(_follow):
		_follow = null
		return
	_follow_t = move_toward(_follow_t, 1.0, delta / 0.55)
	var cam := (host.player_camera as Camera3D).global_transform
	var held := cam * Transform3D(Basis(Vector3.UP, 0.3).scaled(Vector3.ONE * _follow_scale), _follow_spot)
	_follow.global_transform = _follow_from.interpolate_with(held, smoothstep(0.0, 1.0, _follow_t))
	if _follow_through and _follow_t >= 0.85:
		_follow_through = false
		draw_with_hands(_follow, true)


## On: drawn like a held item, so it and the hands pass through each other. Off again before it leaves them.
func draw_with_hands(node: Node, on: bool) -> void:
	if node is MeshInstance3D and (node as MeshInstance3D).mesh:
		var mi := node as MeshInstance3D
		for i in mi.mesh.get_surface_count():
			var src := mi.get_active_material(i) as BaseMaterial3D
			if src == null:
				continue
			var mat := src.duplicate() as BaseMaterial3D
			mat.use_z_clip_scale = false
			mat.render_priority = 0
			if on:
				ViewmodelArms.viewmodel_material(mat)
				mat.render_priority = 99
			mi.set_surface_override_material(i, mat)
	for child in node.get_children():
		draw_with_hands(child, on)


## The Main PC's own panel. The other PCs in the room have one too, so it is looked up under AssemblyArea.
func _main_panel() -> MeshInstance3D:
	var area := host.get_node_or_null("AssemblyArea")
	if area == null:
		return null
	for query in ["CasePanel", "TapaCase"]:
		var panel := area.find_child(query, true, false) as MeshInstance3D
		if panel:
			return panel
	return null


func _panel_source() -> MeshInstance3D:
	var source := _main_panel()
	return source if source and source.mesh else null


## The panel, centred on its middle. `_panel_t`: 0 on the case, 1 in both hands, 2 below the view.
func _panel_copy(start: float) -> bool:
	var source := _panel_source()
	if source == null:
		return false
	var box := source.get_aabb()
	_carried = Node3D.new()
	_carried.name = "COC4_CarriedPanel"
	var copy := MeshInstance3D.new()
	copy.mesh = source.mesh
	copy.position = -box.get_center()
	copy.material_override = source.material_override
	for i in source.mesh.get_surface_count():
		copy.set_surface_override_material(i, source.get_active_material(i))
	_carried.add_child(copy)
	add_child(_carried)
	_panel_case = source.global_transform * Transform3D(Basis(), box.get_center())
	var long_axis := box.get_longest_axis_index()
	var thin_axis := box.get_shortest_axis_index()
	_panel_thin = thin_axis
	var size := _panel_size() / box.size[long_axis]
	var axes := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	axes[long_axis] = Vector3.UP * size
	axes[thin_axis] = Vector3.BACK * size
	axes[3 - long_axis - thin_axis] = Vector3.RIGHT * size
	_panel_face = Basis(axes[0], axes[1], axes[2])
	if _panel_face.determinant() < 0.0:
		_panel_face = Basis(-axes[0], axes[1], axes[2]) if long_axis != 0 and thin_axis != 0 else Basis(axes[0], -axes[1], axes[2]) if long_axis != 1 and thin_axis != 1 else Basis(axes[0], axes[1], -axes[2])
	_panel_t = start
	_left_hand_no_strap()
	return true


## From the case out to the spot where the panel lines up, on the side the panel faces.
func _panel_out() -> Vector3:
	var inside := node_pos("Dirt_PC_Case/MOTHERBOARD_Dirt", _panel_case.origin)
	var out: Vector3 = _panel_case.basis[_panel_thin].normalized()
	if out.dot(_panel_case.origin - inside) < 0.0:
		out = -out
	return out * 0.75


func _panel_hands(low: float) -> Transform3D:
	var cam := (host.player_camera as Camera3D).global_transform
	# The side panel's placement saved with the HandPlacement tool (CasePanel), on top of this hold
	var hold := HandHolds.entry("CasePanel")
	var e: Vector3 = hold["rot"]
	var turn := Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	var face: Basis = Basis.from_scale(Vector3.ONE * float(hold["size"])) * turn * _panel_face
	return cam * Transform3D(face, _panel_spot() + Vector3.DOWN * low + (hold["pos"] as Vector3))


func _move_panel_carried(delta: float) -> void:
	if _carried == null:
		return
	if _panel_t == 1.0 and _panel_goal == 1.0:
		if _carry_time > 0.0:
			_carry_time -= delta
		else:
			_panel_goal = 2.0
	_panel_t = move_toward(_panel_t, _panel_goal, delta / 0.95)
	if _panel_t <= PANEL_STRAIGHT:
		# Square to the case: it only moves straight in or out, it does not slide along it
		_carried.global_transform = Transform3D(_panel_case.basis, _panel_case.origin + _panel_out() * smoothstep(0.0, 1.0, _panel_t / PANEL_STRAIGHT))
	elif _panel_t <= 1.0:
		var lined_up := Transform3D(_panel_case.basis, _panel_case.origin + _panel_out())
		_carried.global_transform = lined_up.interpolate_with(_panel_hands(0.0), smoothstep(0.0, 1.0, (_panel_t - PANEL_STRAIGHT) / (1.0 - PANEL_STRAIGHT)))
	else:
		_carried.global_transform = _panel_hands((_panel_t - 1.0) * 0.8)
	if _panel_t == _panel_goal and (_panel_goal == 0.0 or _panel_goal == 2.0):
		_carried.queue_free()
		_carried = null
		if _follow == null:
			remove_left_hand()
		if _panel_done.is_valid():
			_panel_done.call()
			_panel_done = Callable()


## Up into both hands from below, for when the panel is already off and waits to go back on.
func carry_panel(seconds: float) -> void:
	if _carried:
		_panel_goal = 1.0
		_carry_time = seconds
	elif _panel_copy(2.0):
		_panel_goal = 1.0
		_carry_time = seconds


func _panel_spot() -> Vector3:
	return Vector3(0.0, -0.37, -0.37)    # between the wrists and the fingers, so the hands go through it


func _panel_size() -> float:
	return 0.63


var _placing := false
var _panel_over := false
var _place_t := 0.0
const PLACE_OUT := 0.6      # how far from the case it appears
var _taking := false
var _take_t := 0.0
var _take_seconds := 0.0


## No turning as it comes off: straight out from the case, fading, then up from below into the hands.
func take_panel(seconds: float) -> void:
	if _panel_copy(2.0):
		hand(&"Open")         # the side panel comes off the case
		_own_panel_materials()
		_panel_goal = 2.0
		_take_seconds = seconds
		_take_t = 0.0
		_taking = true


## The copy starts with the real panel's materials: fading them would fade the real one too.
func _own_panel_materials() -> void:
	var mesh := _carried.get_child(0) as MeshInstance3D
	for i in mesh.mesh.get_surface_count():
		var src := mesh.get_active_material(i)
		if src:
			mesh.set_surface_override_material(i, src.duplicate())


func _panel_alpha(alpha: float) -> void:
	var mesh := _carried.get_child(0) as MeshInstance3D
	for i in mesh.mesh.get_surface_count():
		var mat := mesh.get_surface_override_material(i) as BaseMaterial3D
		if mat:
			mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if alpha < 1.0 else BaseMaterial3D.TRANSPARENCY_DISABLED
			mat.albedo_color.a = alpha


## The panel does not turn as it goes on: it goes down with the hands, then fades in square to
## the case and comes straight in.
func place_panel(done: Callable) -> void:
	if _carried == null and not _panel_copy(1.5):
		done.call()
		return
	hand(&"Place")
	_panel_done = done
	_panel_t = maxf(_panel_t, 1.0)
	_place_t = 0.0
	_placing = true


## In the hands the panel is drawn like a held item, so it and the hands pass through each other.
func _panel_in_hands(on: bool) -> void:
	if _carried == null:
		_panel_over = false
		return
	if on == _panel_over:
		return
	_panel_over = on
	var mesh := _carried.get_child(0) as MeshInstance3D
	for i in mesh.mesh.get_surface_count():
		var src := mesh.get_active_material(i) as BaseMaterial3D
		if src == null:
			continue
		var mat := src.duplicate() as BaseMaterial3D
		mat.use_z_clip_scale = false
		mat.render_priority = 0
		if on:
			ViewmodelArms.viewmodel_material(mat)
			mat.render_priority = 99
		mesh.set_surface_override_material(i, mat)


func _move_panel(delta: float) -> void:
	if _taking:
		var along := _panel_out().normalized() * PLACE_OUT
		_take_t = move_toward(_take_t, 1.0, delta / 0.9)
		_carried.global_transform = Transform3D(_panel_case.basis, _panel_case.origin + along * smoothstep(0.0, 1.0, _take_t))
		_panel_alpha(minf(1.0, (1.0 - _take_t) / 0.4))
		if _take_t == 1.0:
			_taking = false
			_carried.global_transform = _panel_hands(0.8)
			_panel_alpha(1.0)
			_panel_goal = 1.0
			_carry_time = _take_seconds
		return
	if not _placing:
		_move_panel_carried(delta)
		_panel_in_hands(_panel_t >= 0.85)
		return
	var out := _panel_out().normalized()
	_panel_in_hands(_panel_t < 2.0)
	if _panel_t < 2.0:
		_panel_t = move_toward(_panel_t, 2.0, delta / 0.6)
		_carried.global_transform = _panel_hands((_panel_t - 1.0) * 0.8)
		return
	if _place_t == 0.0:
		_own_panel_materials()
	_place_t = move_toward(_place_t, 1.0, delta / 0.9)
	_carried.global_transform = Transform3D(_panel_case.basis, _panel_case.origin + out * PLACE_OUT * (1.0 - smoothstep(0.0, 1.0, _place_t)))
	_panel_alpha(minf(1.0, _place_t / 0.4))
	if _place_t == 1.0:
		_placing = false
		_carried.queue_free()
		_carried = null
		if _follow == null:
			remove_left_hand()
		_panel_done.call()
		_panel_done = Callable()


## Keeps a model that lies flat standing in the hand, its face to the player, whichever way the fist turns.
func stand_in_hand(node: Node3D, grip: Vector3, middle: Vector3, offset: Vector3) -> void:
	node.transform = node.get_meta("hand_base", node.transform)     # its size before a saved placement
	var socket := (node.get_parent() as Node3D).global_transform.basis
	var view: Basis = (host.player_camera as Camera3D).global_transform.basis
	var upright := Basis(Vector3.RIGHT, Vector3.BACK, Vector3.DOWN)     # the model lies with its face up
	var scale_now := node.transform.basis.get_scale()
	var stood := (socket.inverse() * view * upright).orthonormalized() * Basis.from_scale(scale_now)
	node.transform = Transform3D(stood, grip + socket.inverse() * view * offset - stood * middle)


## A big part: held in front, with the left hand on it too.
func hold_two_handed(part: Node3D, size: float = 1.5) -> void:
	_left_hand_no_strap()
	hold_in_hand(part, size)


## The second hand is a copy of the right arm: the strap stays on one wrist only.
func _left_hand_no_strap() -> void:
	add_left_hand()
	if _left_arm:
		var strap := _left_arm.find_child("COC4_StrapJoint", true, false)
		if strap:
			strap.queue_free()


## The closest target to the crosshair wins, so bins side by side are easy to tell apart.
func _find_looked() -> String:
	var cam := host.player_camera as Camera3D
	if cam == null:
		return ""
	var origin := cam.global_position
	var forward := -cam.global_transform.basis.z
	var best := ""
	var best_gap := 99.0
	for entry in targets:
		var to: Vector3 = entry[1] - origin
		var t := to.dot(forward)
		if t <= 0.0 or t >= REACH:
			continue
		var gap := (to - forward * t).length()
		if gap < float(entry[2]) and gap < best_gap:
			best = entry[0]
			best_gap = gap
	return best


func flash_target() -> Node3D:
	return null


## The job's only PC: PC 2 by its screen, PC_Main by its monitor.
func aim() -> void:
	targets = extra_targets()
	var screen := host.find_child("PC_2_SCREEN" if job_pc == 2 else "Pantalla", true, false) as Node3D
	if screen and pc_available():
		targets.append(["pc%d" % job_pc, _monitor_pos(screen), 1.1, "Access the monitor"])
	flash(flash_target())


## The middle of the screen itself, not the model's origin.
func _monitor_pos(screen: Node3D) -> Vector3:
	var box := _world_box(screen)
	if screen is MeshInstance3D:
		box = screen.global_transform * (screen as MeshInstance3D).get_aabb()
	return box.get_center() if box.size != Vector3.ZERO else screen.global_position


## The PC boots the first time its monitor opens after it was turned on.
func open_pc(pc: int) -> void:
	var first: bool = job_pc == 1 and not booted and not monitor_open()
	super.open_pc(pc)
	if first:
		booted = true
		_boot_screens(pc_root(1), [], _job_booted)


func _job_booted() -> void:
	progress()


func pc_available() -> bool:
	return true


func desktop_entries(_screen: Control) -> Array:
	return pc_entries()


func pc_entries() -> Array:
	return []


func open_cmd() -> void:
	var screen := pc_root(job_pc)
	host._open_cmd_terminal_overlay(screen, "Command Prompt", CMD_PROMPT, func(typed: String, output: RichTextLabel):
		output.append_text(_cmd_reply(typed) + "\n")
	)
	var dialog := screen.get_node_or_null("CMDWindowDialog")
	if dialog:
		var keyboard := dialog.find_child("VirtualKeyboard", true, false)
		if keyboard:
			keyboard.queue_free()


## A black screen with the spinner and a word in the middle, over everything on the PC.
func _word_screen(screen: Control, text: String) -> ColorRect:
	var black := ColorRect.new()
	black.name = "RestartScreen"
	black.color = Color.BLACK
	black.set_anchors_preset(Control.PRESET_FULL_RECT)
	black.z_index = 50
	screen.add_child(black)
	var box := VBoxContainer.new()
	box.name = "RestartingBox"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -130.0
	box.offset_right = 130.0
	box.offset_top = -60.0
	box.offset_bottom = 60.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	black.add_child(box)
	var spinner = RoundLoadingSpinner.new()
	spinner.custom_minimum_size = Vector2(56, 56)
	spinner.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(spinner)
	var word := UI.label(text, 18, Color.WHITE)
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(word)
	return black


func _close_windows(screen: Control) -> void:
	for c in screen.get_children():
		if c is PanelContainer and c != _tracker:
			c.queue_free()


## Restarting, then the steps in `extra` ([kind, text]), then the boot, loading and welcome screens.
func restart_pc(extra: Array, then: Callable) -> void:
	var screen := pc_root(job_pc)
	_close_windows(screen)
	var black := _word_screen(screen, "Restarting")
	await get_tree().create_timer(2.5).timeout
	if is_instance_valid(screen):
		await _boot_screens(screen, extra, then)
	if is_instance_valid(black):
		black.queue_free()


func power_off_screen(then: Callable) -> void:
	var screen := pc_root(job_pc)
	_close_windows(screen)
	var black := _word_screen(screen, "Shutting down")
	await get_tree().create_timer(2.0).timeout
	if is_instance_valid(black):
		black.queue_free()
	then.call()


## The way a PC comes up: logo, loading, then the welcome screen with its Enter button.
func _boot_screens(screen: Control, extra: Array, then: Callable) -> void:
	var cover := ColorRect.new()
	cover.name = "BootScreen"
	cover.color = Color.BLACK
	cover.set_anchors_preset(Control.PRESET_FULL_RECT)
	cover.z_index = 60
	screen.add_child(cover)
	var picture := TextureRect.new()
	picture.set_anchors_preset(Control.PRESET_FULL_RECT)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_SCALE
	cover.add_child(picture)
	for e in extra:
		cover.color = Color(0.0, 0.2, 0.55)
		var page := UI.label(e[1], 18, Color.WHITE)
		page.set_anchors_preset(Control.PRESET_CENTER)
		page.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		page.offset_left = -300.0
		page.offset_right = 300.0
		page.offset_top = -70.0
		page.offset_bottom = 70.0
		cover.add_child(page)
		await get_tree().create_timer(3.0).timeout
		if not is_instance_valid(cover):
			return
		page.queue_free()
		cover.color = Color.BLACK
	var spinner = RoundLoadingSpinner.new()
	spinner.set_anchors_preset(Control.PRESET_CENTER)
	spinner.offset_left = -24
	spinner.offset_right = 24
	spinner.offset_top = 120
	spinner.offset_bottom = 168
	cover.add_child(spinner)
	for path in ["res://assets/Screens/BOOT SCREEN.png", "res://assets/Screens/LOADING SCREEN.png"]:
		picture.texture = load(path) as Texture2D
		await get_tree().create_timer(1.8).timeout
		if not is_instance_valid(cover):
			return
	spinner.queue_free()
	picture.texture = load("res://assets/Screens/WELCOME SCREEN.png") as Texture2D
	var box := VBoxContainer.new()
	box.name = "WelcomeBox"
	box.set_anchors_preset(Control.PRESET_CENTER)
	box.offset_left = -200.0
	box.offset_right = 200.0
	box.offset_top = 35.0
	box.offset_bottom = 150.0
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	cover.add_child(box)
	var who := UI.label("circuit\\student1", 28, Color.WHITE)
	who.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(who)
	var enter := Button.new()
	enter.text = "Enter"
	enter.custom_minimum_size = Vector2(120, 36)
	enter.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	enter.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	box.add_child(enter)
	await enter.pressed
	cover.queue_free()
	then.call()


# ------------------------------------------------------------------------------
# Room
# ------------------------------------------------------------------------------

## A height above the table, on its top.
func table_spot(x: float, z: float) -> Vector3:
	var table := host.get_node_or_null("TABLE_2") as Node3D
	var o := table.global_position if table else Vector3.ZERO
	var box := _world_box(table) if table else AABB(Vector3.ZERO, Vector3.ONE)
	return Vector3(box.get_center().x + x, box.end.y, box.get_center().z + z) if table else o


func _world_box(node: Node3D) -> AABB:
	var out := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if not mi.is_visible_in_tree():
			continue
		var b: AABB = mi.global_transform * mi.get_aabb()
		out = b if first else out.merge(b)
		first = false
	return out


## The placed copy of a model from assets/MODELS2, or one set on the table at `fallback`, its longest
## side `length` long. Shown for this job.
func item(file: String, fallback: Vector3, length: float) -> Node3D:
	for m in host._coc4_models():
		if (m as Node3D).scene_file_path.get_file() == file:
			(m as Node3D).visible = true
			LOOK.apply(m)
			return m
	var scene := load(MODELS + file) as PackedScene
	var node := scene.instantiate() as Node3D
	node.name = "COC4_" + file.get_basename()
	LOOK.apply(node)
	add_child(node)
	fit(node, length)
	node.global_position = fallback
	return node


func fit(node: Node3D, length: float) -> void:
	var box := AABB()
	var first := true
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var b: AABB = (node.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first and box.get_longest_axis_size() > 0.0:
		node.scale = Vector3.ONE * (length / box.get_longest_axis_size())


## Sets `node` so the bottom middle of its model is at `spot`, whatever the model's own origin.
func set_on(node: Node3D, spot: Vector3) -> void:
	node.global_position = spot
	var box := _world_box(node)
	if box.size != Vector3.ZERO:
		node.global_position += spot - Vector3(box.get_center().x, box.position.y, box.get_center().z)


## A part with its pivot in the middle of the model, `length` long.
func centred_part(path: String, node_name: String, length: float) -> Node3D:
	var holder := Node3D.new()
	holder.name = node_name
	add_child(holder)
	var model := part_model(path, "Model")
	holder.add_child(model)
	fit(model, length)
	model.position = -_world_box(model).get_center()
	return holder


## A new copy of a part model, for the hand or the table.
func part_model(path: String, node_name: String) -> Node3D:
	var node := (load(path) as PackedScene).instantiate() as Node3D
	node.name = node_name
	LOOK.apply(node)
	return node


func show_lab_models() -> void:
	for m in host.coc1_only_models():
		(m as Node3D).visible = true


## Each bin by the node placed on it (RecycleBin, EWasteBin, GeneralBin), or the middle of its model.
func bin_pos(kind: String) -> Vector3:
	var placed: String = {"recycle": "RecycleBin", "ewaste": "EWasteBin", "general": "GeneralBin"}[kind]
	var spot := host.find_child(placed, true, false) as Node3D
	if spot:
		return spot.global_position
	var old: String = {"recycle": "Office_Bin_1_Recycle", "ewaste": "Office_Bin_2_EWaste", "general": "Office_Bin_3_General"}[kind]
	var bin := host.find_child(old, true, false) as Node3D
	if bin == null:
		return table_spot(0.0, 2.0)
	var box := _world_box(bin) if bin.get_child_count() > 0 else AABB()
	if bin is MeshInstance3D:
		box = bin.global_transform * (bin as MeshInstance3D).get_aabb()
	return Vector3(box.get_center().x, box.end.y, box.get_center().z)


## The strap on the table: ESD_wrist_strap.glb where the old placed strap stood.
func table_strap(fallback: Vector3) -> Node3D:
	var old := host.find_child("ESD_Strap", true, false) as Node3D
	var node := (load(PPE.STRAP) as PackedScene).instantiate() as Node3D
	node.name = "COC4_TableStrap"
	add_child(node)
	if old:
		old.visible = false
		node.global_transform = old.global_transform
	else:
		fit(node, 0.55)
		node.global_position = fallback
	return node


func toolbox_pos() -> Vector3:
	var boxes: Array = host.coc1_only_models("ToolBox.glb")
	return (boxes[0] as Node3D).global_position + Vector3(0, 0.4, 0) if not boxes.is_empty() else table_spot(1.6, 0.0)


func build_clipboard(title: String, sub: String) -> void:
	var spot := host.find_child("Clipboard_for_COC4", true, false) as Node3D
	if spot == null:
		spot = host.find_child("Clipboard_for_COC2", true, false) as Node3D
	clip = Node3D.new()
	clip.name = "COC4_Clipboard"
	add_child(clip)
	clip.global_position = spot.global_position if spot else table_spot(-1.0, 0.0)
	if spot:
		clip.global_rotation = spot.global_rotation
	clip.rotate_y(PI)
	for part in [[Vector3(0.52, 0.025, 0.72), Vector3(0, 0.0125, 0), Color(0.55, 0.38, 0.22)], [Vector3(0.44, 0.006, 0.6), Vector3(0, 0.028, 0.03), Color(0.96, 0.96, 0.93)], [Vector3(0.2, 0.03, 0.07), Vector3(0, 0.035, -0.31), Color(0.75, 0.76, 0.8)]]:
		var m := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = part[0]
		m.mesh = box
		m.position = part[1]
		var mat := StandardMaterial3D.new()
		mat.albedo_color = part[2]
		m.material_override = mat
		clip.add_child(m)
	for words in [[title, 48, Color(0.1, 0.15, 0.3), Vector3(0, 0.034, -0.08)], [sub, 40, Color(0.3, 0.32, 0.38), Vector3(0, 0.034, 0.14)]]:
		var l := Label3D.new()
		l.text = words[0]
		l.font_size = words[1]
		l.pixel_size = 0.0016
		l.modulate = words[2]
		l.outline_size = 0
		l.rotation.x = -PI * 0.5
		l.position = words[3]
		clip.add_child(l)


# ------------------------------------------------------------------------------
# Main PC
# ------------------------------------------------------------------------------

## Where the strap's clip goes on the case.
func clip_pos() -> Vector3:
	var spot := host.find_child("CLIP_ESD_STRAP", true, false) as Node3D
	if spot:
		return spot.global_position
	return node_pos("Dirt_PC_Case/Inner_Case_Dirt", node_pos("AssemblyArea/Side_Panel"))


## UPS_Main on or off, with its lights and the AssemblyArea light indicator.
func main_ups(on: bool) -> void:
	host.ups_main_power_on = on
	for pair in [["LIGHT_YELLOW_UPS2", not on], ["LIGHT_GREEN_UPS2", on], ["LIGHT_YELLOW_UPS_Main", not on], ["LIGHT_GREEN_UPS_Main", on]]:
		var led := host.get_node_or_null("UPS_Main/" + pair[0]) as Node3D
		if led:
			led.visible = pair[1]
	if on:
		host._set_light_indicator_color(Color.RED)
	else:
		var light := host.get_node_or_null("AssemblyArea/Light_Indecator") as Node3D
		if light:
			light.visible = false


func side_panel(on: bool) -> void:
	var panel := _main_panel()
	if panel:
		panel.visible = on
	var area := host.find_child("Side_Panel", true, false) as Node3D
	if area:
		area.visible = on


func power_cable(on: bool) -> void:
	var cables := host.find_child("ServerCables", true, false)
	var plug1 := cables.get_node_or_null("PLUG1_UPS_Main_Cable_Mesh") as Node3D if cables else null
	if plug1:
		plug1.visible = on
	if on:
		var elem := host.find_child("ElementosEstaticos", true, false) as MeshInstance3D
		if elem:
			elem.material_override = null
	else:
		host._setup_box_clipping_shader("power")


func pc_power(on: bool) -> void:
	Global.is_pc_power_on = on
	host._set_pc_power_visuals(on)
	host._set_light_indicator_color(Color.GREEN if on else Color.RED)


# ------------------------------------------------------------------------------
# Report parts
# ------------------------------------------------------------------------------

## A grey progress bar, like the rest of the form.
func grey_bar(bar: ProgressBar) -> ProgressBar:
	bar.add_theme_stylebox_override("fill", UI.flat(UI.ACCENT))
	bar.add_theme_stylebox_override("background", UI.flat(Color(0.88, 0.88, 0.9)))
	return bar


## Label and dropdown rows on a two-column grid. Returns the dropdowns.
func form_grid(body: VBoxContainer, items: Array) -> Array[OptionButton]:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.custom_minimum_size.y = mini(items.size() * 40, 320)
	body.add_child(scroll)
	var grid := GridContainer.new()
	grid.name = "Form"
	grid.columns = 2
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	var picks: Array[OptionButton] = []
	for spec in items:
		grid.add_child(UI.label(spec[0], 12))
		var o := OptionButton.new()
		o.name = "Field%d" % picks.size()
		o.add_item("Select...")
		for t in spec[1]:
			o.add_item(t)
		o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		UI._skin_button(o)
		UI._skin_popup(o.get_popup())
		grid.add_child(o)
		picks.append(o)
	return picks
