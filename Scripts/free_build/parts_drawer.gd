# Scripts/free_build/parts_drawer.gd
# Free Build "Parts drawer": a tab on the left edge that slides a drawer of PC parts out over the HUD,
# and a low-poly cabinet next to the workstation whose top drawer slides open in sync.
# Each part is a card (available / locked until its dependencies are installed / installed).
# Tapping an available card puts the part in the player's hand; tapping an installed card selects it
# so it can be removed again. Works only through the host's existing part methods.
extends Control
class_name FreeBuildPartsDrawer

var host: Node3D
var _tab: Button
var _drawer: PanelContainer
var _list: VBoxContainer
var _open: bool = false
var _tween: Tween
var _cabinet: Node3D
var _cabinet_drawer: Node3D
var _cabinet_tween: Tween
var _refresh_timer: float = 0.0
var _last_signature: String = ""

const DRAWER_W := 270.0
const TAB_W := 46.0
const TOP := 74.0
const FLOOR_Y := 2.67

const TYPE_ICONS := {
	"Motherboard": "🟩", "CPU": "🔲", "Cooler": "🌀", "RAM": "🟦", "PSU": "🔋",
	"Storage": "💽", "CasePanel": "🧱", "GPU": "🎮",
}


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"toggle_parts") and not event.is_echo() and visible:
		toggle()
		get_viewport().set_input_as_handled()


func setup(host_node: Node3D) -> void:
	FreeBuildWorkshop.ensure_actions()
	host = host_node
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	_place_cabinet.call_deferred()


func _build() -> void:
	_drawer = PanelContainer.new()
	_drawer.add_theme_stylebox_override("panel", UITheme.panel(0, UITheme.BG, Color(0.0, 0.85, 1.0, 0.5), 12))
	add_child(_drawer)
	_drawer.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	_drawer.offset_top = TOP
	_drawer.offset_bottom = -90
	_drawer.offset_left = -DRAWER_W
	_drawer.offset_right = 0
	_drawer.clip_contents = true

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_drawer.add_child(v)
	v.add_child(UITheme.label(("🗄  Parts drawer  %s" % FreeBuildWorkshop.key_hint(&"toggle_parts")).strip_edges(), 16, UITheme.ACCENT))
	var hint := UITheme.label("The PC starts built. Tap a part: you sit down at the workstation, where the parts list is on the left. Pick an installed part and press E to take it out; pick it again to put it back in.", 11, UITheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = DRAWER_W - 30
	v.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 5)
	scroll.add_child(_list)

	_tab = Button.new()
	_tab.text = "🗄"
	_tab.focus_mode = Control.FOCUS_NONE
	UITheme.button(_tab, &"secondary", 18)
	_tab.anchor_top = 0.0
	_tab.anchor_bottom = 0.0
	_tab.offset_left = 0
	_tab.offset_right = TAB_W
	_tab.offset_top = TOP
	_tab.offset_bottom = TOP + 54
	_tab.tooltip_text = "Parts drawer  %s" % FreeBuildWorkshop.key_hint(&"toggle_parts")
	_tab.pressed.connect(toggle)
	add_child(_tab)
	_refresh()


func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = 0.4
	if host == null:
		return
	# Hide the whole drawer while a popup/monitor is up or a quiz covers the screen.
	var busy: bool = host.get("is_crimping_mode") == true or host.get("is_chairs3_mode") == true
	# While seated the HUD already lists the parts on the left, so the drawer steps aside.
	visible = not busy and host.get("is_assembly_mode") != true
	if _open:
		_refresh()


func toggle() -> void:
	Global.play_click()
	set_open(not _open)


func set_open(value: bool) -> void:
	_open = value
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_drawer, "offset_left", 0.0 if _open else -DRAWER_W, 0.25)
	_tween.tween_property(_drawer, "offset_right", DRAWER_W if _open else 0.0, 0.25)
	_tween.tween_property(_tab, "offset_left", DRAWER_W + 6 if _open else 0.0, 0.25)
	_tween.tween_property(_tab, "offset_right", DRAWER_W + 6 + TAB_W if _open else TAB_W, 0.25)
	_tab.text = "✕" if _open else "🗄"
	_slide_cabinet(_open)
	if _open:
		_last_signature = ""
		_refresh()


# --------------------------------------------------------------------------------------------------
func _refresh() -> void:
	var sm = host.call("get_state_manager") if host and host.has_method("get_state_manager") else null
	if sm == null:
		return
	var sig := ""
	for data in sm.inventory:
		sig += "%s:%d:%d;" % [data.part_name, int(sm.is_part_installed(data.part_name)), int(sm.are_dependencies_met(data.required_dependencies))]
	sig += str(host.get("selected_part_name")) + "|" + _held()
	if sig == _last_signature:
		return
	_last_signature = sig
	for c in _list.get_children():
		c.queue_free()
	var installed := 0
	for data in sm.inventory:
		var is_in: bool = sm.is_part_installed(data.part_name)
		var ready: bool = sm.are_dependencies_met(data.required_dependencies)
		if is_in:
			installed += 1
		_list.add_child(_card(data, is_in, ready))
	var done := UITheme.label("%d / %d installed" % [installed, sm.inventory.size()], 12, UITheme.MUTED)
	_list.add_child(done)


## The part in hand ("" if none).
func _held() -> String:
	return str(host.call("held_part_name")) if host and host.has_method("held_part_name") else ""


func _card(data: PCComponentData, is_in: bool, ready: bool) -> Button:
	var name_txt: String = host.call("_get_display_name", data.part_name) if host.has_method("_get_display_name") else data.part_name
	var icon: String = TYPE_ICONS.get(data.part_type, "📦")
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	if is_in:
		b.text = "%s  %s   ✓ installed" % [icon, name_txt]
		UITheme.button(b, &"secondary", 13)
		b.modulate = Color(0.6, 1.0, 0.7)
	elif not ready:
		b.text = "%s  %s   🔒 locked" % [icon, name_txt]
		b.tooltip_text = "Install first: " + ", ".join(PackedStringArray(_missing(data)))
		UITheme.button(b, &"secondary", 12)
		b.disabled = true
		b.modulate = Color(0.6, 0.6, 0.6)
	elif _held() == data.part_name:
		b.text = "✋  %s   in hand (tap to put back)" % name_txt
		UITheme.button(b, &"secondary", 12)
		b.modulate = Color(1.0, 0.9, 0.5)
	elif _held() != "":
		b.text = "%s  %s   wait: part in hand" % [icon, name_txt]
		UITheme.button(b, &"secondary", 12)
		b.modulate = Color(0.75, 0.75, 0.8)
	else:
		b.text = "%s  %s" % [icon, name_txt]
		UITheme.button(b, &"primary", 14)
	b.pressed.connect(_on_card.bind(data, is_in, ready))
	return b


func _missing(data: PCComponentData) -> Array[String]:
	var out: Array[String] = []
	var sm = host.call("get_state_manager")
	for d in data.required_dependencies:
		if not sm.is_part_installed(d):
			out.append(host.call("_get_display_name", d) if host.has_method("_get_display_name") else d)
	return out


func _on_card(data: PCComponentData, is_in: bool, ready: bool) -> void:
	Global.play_click()
	if not bool(host.get("is_assembly_mode")):
		# Parts are taken out and put in at the workstation: go there and sit, then do it.
		var why: String = str(host.call("_free_busy_reason", "seat")) if host.has_method("_free_busy_reason") else ""
		if why == "" and FreeBuildWorkshop.stand_at_chair(host) and host.has_method("enter_assembly_mode"):
			set_open(false)
			host.call("enter_assembly_mode")
			await get_tree().create_timer(0.7).timeout
			if is_instance_valid(host) and bool(host.get("is_assembly_mode")):
				var sm = host.call("get_state_manager")
				_on_card(data, sm.is_part_installed(data.part_name), sm.are_dependencies_met(data.required_dependencies))
			return
		_toast("Sit at the workstation chair (press E near it) to install parts." if why == "" else "One thing at a time: you are %s." % why)
		return
	if is_in:
		var cur: String = str(host.get("selected_part_name"))
		host.set("selected_part_name", "" if cur == data.part_name else data.part_name)
		host.call("update_hud")
		_toast("Selected %s. Press E to remove it." % data.part_name)
		return
	if not ready:
		return
	var held := _held()
	if held == data.part_name:
		host.call("return_held_part")
		_last_signature = ""
		_toast("Put %s back in the drawer." % data.part_name)
		return
	if held != "":
		_toast("Install %s, or tap it to put it back, before taking another part." % held)
		return
	host.set("selected_part_name", data.part_name)
	host.call("_spawn_single_draggable", data)
	host.call("update_hud")
	_last_signature = ""
	set_open(false)


func _toast(msg: String) -> void:
	if host.has_method("_show_free_toast"):
		host.call("_show_free_toast", msg, 2.6)


# --------------------------------------------------------------------------------------------------
# 3D cabinet
## Waits for the room's colliders, then finds a free spot against the wall behind the workstation
## (clear of desks, chairs and the walking path) and builds the cabinet there.
func _place_cabinet() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	var area: Node3D = host.get_node_or_null("AssemblyArea") as Node3D
	if area == null or not is_inside_tree():
		return
	var space := host.get_world_3d().direct_space_state
	var origin := area.global_position
	# East wall: find it with a ray, then look for a free stretch of it near the workstation.
	var ray := PhysicsRayQueryParameters3D.create(Vector3(origin.x, FLOOR_Y + 3.0, origin.z), Vector3(origin.x + 60.0, FLOOR_Y + 3.0, origin.z))
	var hit := space.intersect_ray(ray)
	var wall_x: float = (hit["position"] as Vector3).x if not hit.is_empty() else origin.x + 14.0
	var player: Node3D = host.get("player_body") as Node3D
	var box := BoxShape3D.new()
	box.size = Vector3(3.0, 4.0, 5.2)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = box
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var best := Vector3.INF
	var best_d := 1e9
	var z := origin.z + 5.0
	while z <= origin.z + 40.0:
		q.transform = Transform3D(Basis.IDENTITY, Vector3(wall_x - 1.7, FLOOR_Y + 2.4, z))
		if space.intersect_shape(q, 1).is_empty():
			var d := absf(z - origin.z)
			if d < best_d:
				best_d = d
				best = Vector3(wall_x - 1.35, FLOOR_Y, z)
		z += 1.0
	if best == Vector3.INF:
		best = Vector3(wall_x - 1.35, FLOOR_Y, origin.z + 12.0)
	_build_cabinet(best)


func _build_cabinet(spot: Vector3) -> void:
	_cabinet = Node3D.new()
	_cabinet.name = "PartsCabinet"
	host.add_child(_cabinet)
	var wood := _mat(Color(0.42, 0.28, 0.17))
	var dark := _mat(Color(0.18, 0.18, 0.22))
	var metal := _mat(Color(0.75, 0.78, 0.82))
	_box(_cabinet, Vector3(1.5, 1.7, 0.8), Vector3(0, 0.85, 0), wood)               # carcass
	_box(_cabinet, Vector3(1.38, 0.2, 0.04), Vector3(0, 1.45, 0.41), dark)         # drawer fronts (static ones)
	_box(_cabinet, Vector3(1.38, 0.2, 0.04), Vector3(0, 0.45, 0.41), dark)
	_box(_cabinet, Vector3(1.38, 0.2, 0.04), Vector3(0, 0.15, 0.41), dark)
	for y in [1.45, 0.45, 0.15]:
		_box(_cabinet, Vector3(0.3, 0.04, 0.05), Vector3(0, y, 0.45), metal)
	# The sliding drawer (top-middle).
	_cabinet_drawer = Node3D.new()
	_cabinet_drawer.position = Vector3(0, 1.0, 0.0)
	_cabinet.add_child(_cabinet_drawer)
	_box(_cabinet_drawer, Vector3(1.38, 0.34, 0.04), Vector3(0, 0, 0.41), wood.duplicate())
	_box(_cabinet_drawer, Vector3(1.3, 0.04, 0.7), Vector3(0, -0.15, 0.05), dark)
	_box(_cabinet_drawer, Vector3(0.3, 0.04, 0.05), Vector3(0, 0.02, 0.45), metal)
	var lb := Label3D.new()
	lb.text = "PARTS"
	lb.font_size = 48
	lb.pixel_size = 0.004
	lb.position = Vector3(0, 1.62, 0.43)
	lb.modulate = Color(0.9, 0.95, 1.0)
	lb.no_depth_test = false
	lb.alpha_cut = Label3D.ALPHA_CUT_OPAQUE_PREPASS
	_cabinet.add_child(lb)
	_cabinet.scale = Vector3.ONE * 3.0
	# Against the east wall, drawers facing into the room (-X).
	_cabinet.global_position = spot
	_cabinet.rotation_degrees = Vector3(0, -90, 0)


func _slide_cabinet(opened: bool) -> void:
	if _cabinet_drawer == null:
		return
	if _cabinet_tween and _cabinet_tween.is_running():
		_cabinet_tween.kill()
	_cabinet_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_cabinet_tween.tween_property(_cabinet_drawer, "position:z", 0.55 if opened else 0.0, 0.35)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
