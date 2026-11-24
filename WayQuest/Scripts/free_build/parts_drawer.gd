# Scripts/free_build/parts_drawer.gd
# Random Quests "Parts drawer": a tab on the left edge that slides a drawer of PC parts out over the
# HUD, and the parts_cabinet model in the room (the same one as Free Build).
# Each part is a card (available / locked until its dependencies are installed / installed).
# Tapping an available card puts the part in the player's hand; tapping an installed card selects it
# so it can be removed again. Works only through the host's existing part methods.
extends Control
class_name FreeBuildPartsDrawer

var host: Node3D
var _tab: Button
var _drawer: PanelContainer
var _list: Container
var _open: bool = false
var _tween: Tween
var _cabinet: Node3D
var _refresh_timer: float = 0.0
var _last_signature: String = ""

const DRAWER_W := 270.0
const TAB_W := 46.0
const TOP := 74.0
const PHONE_LEFT := 15.0        # phones: the tab and the backpack are icon buttons in Workshop's column
const PHONE_ICON := 56.0
const FLOOR_Y := 2.67

## The same pictures as Free Build's inventory (res://assets/Icons), by part.
const ICONS := "res://assets/Icons/"
const PART_ICONS := {
	"Motherboard": "Motherboard_icon.png", "CPU": "Cpu_Icon.png", "CPUCooler": "Cpu_Fan_Icon.png",
	"RAM_000": "Ram_Icon.png", "RAM_001": "Ram_Icon.png", "PSU": "Psu_Icon.png",
	"SSD": "Ssd_Icon.png", "HDD": "Hdd_Icon.png", "CasePanel": "Side_Panel_Icon.png",
}
const TYPE_ICONS := {
	"Motherboard": "Motherboard_icon.png", "CPU": "Cpu_Icon.png", "Cooler": "Cpu_Fan_Icon.png",
	"RAM": "Ram_Icon.png", "PSU": "Psu_Icon.png", "Storage": "Ssd_Icon.png", "CasePanel": "Side_Panel_Icon.png",
}
const ICON_PX := 30
const DRAWER_ICON := "Inventory_Icon2.png"      # the parts cabinet / drawer
var _tab_pic: TextureRect


## The pull tab's width: wider on phones (MobileUI) to match the finger-sized buttons.
func _tab_w() -> float:
	return PHONE_ICON if Global.mobile_ui else TAB_W


func _tab_x() -> float:
	return PHONE_LEFT if Global.mobile_ui else 0.0


## Phones: the backpack sat under the Run button on the right; it goes below the drawer's tab.
func _place_backpack() -> void:
	var bag := host.get_node_or_null("UI/InventoryButton") as Button
	if bag == null or bag.has_meta(&"phone_placed"):
		return
	bag.set_meta(&"phone_placed", true)
	bag.set_meta(&"mobile_ui_skip", true)
	bag.icon = load(ICONS + "Inventory_Icon.png") as Texture2D      # the other picture is black on navy
	bag.custom_minimum_size = Vector2(PHONE_ICON, PHONE_ICON)
	bag.set_anchors_preset(Control.PRESET_TOP_LEFT)
	bag.offset_left = PHONE_LEFT
	bag.offset_top = TOP + PHONE_ICON + 8.0
	bag.offset_right = PHONE_LEFT + PHONE_ICON
	bag.offset_bottom = bag.offset_top + PHONE_ICON


## Drawer width: phones show the parts as a 3-column grid of cards (mobile UI concept).
func _dw() -> float:
	return 470.0 if Global.mobile_ui else DRAWER_W


var _held_slot: HBoxContainer      # phones: "Holding: RAM" chip next to the title


## Phones: one part as a card of the mobile UI concept: picture, name and a state chip.
func _phone_card(data: PCComponentData, is_in: bool, ready: bool) -> Button:
	var name_txt: String = host.call("_get_display_name", data.part_name) if host.has_method("_get_display_name") else data.part_name
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.custom_minimum_size = Vector2(0, 120)
	var chip_text := "Tap to hold"
	var chip_color := PhoneStyle.ACCENT
	var border := Color(0.0, 0.85, 1.0, 0.4)
	if is_in:
		chip_text = "Installed"
		chip_color = PhoneStyle.GOOD
		border = Color(0.3, 1.0, 0.6, 0.7)
	elif not ready:
		var miss := _missing(data)
		chip_text = "Needs " + (miss[0] if miss.size() > 0 else "a part")
		chip_color = PhoneStyle.MUTED
		border = Color(0.62, 0.71, 0.81, 0.3)
		b.disabled = true
		b.modulate = Color(1, 1, 1, 0.5)
	elif _held() == data.part_name:
		chip_text = "In hand · tap to put back"
		chip_color = PhoneStyle.WARN
		border = Color(1.0, 0.8, 0.35, 0.7)
	elif _held() != "":
		chip_text = "Hands full"
		chip_color = PhoneStyle.MUTED
	var s := PhoneStyle._box(PhoneStyle.RAISED, border, 12)
	s.set_content_margin_all(10)
	var hover := s.duplicate() as StyleBoxFlat
	hover.bg_color = PhoneStyle.RAISED.lightened(0.08)
	for st in [["normal", s], ["hover", hover], ["pressed", s], ["disabled", s], ["focus", s]]:
		b.add_theme_stylebox_override(st[0], st[1])
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(col)
	var pic := TextureRect.new()
	pic.texture = _icon_for(data)
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.custom_minimum_size = Vector2(0, 46)
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(pic)
	var nm := PhoneStyle.label(name_txt, 14, PhoneStyle.TEXT, 600)
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(nm)
	var chip := PhoneStyle.chip(chip_text, chip_color, 12)
	chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	col.add_child(chip)
	b.pressed.connect(_on_card.bind(data, is_in, ready))
	return b


func _picture(file: String) -> TextureRect:
	var pic := TextureRect.new()
	pic.texture = load(ICONS + file) as Texture2D
	pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return pic


func _icon_for(data: PCComponentData) -> Texture2D:
	var file: String = PART_ICONS.get(data.part_name, TYPE_ICONS.get(data.part_type, ""))
	return load(ICONS + file) as Texture2D if file != "" else null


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
	_drawer.offset_left = -_dw()
	_drawer.offset_right = 0
	_drawer.clip_contents = true

	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_drawer.add_child(v)
	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 6)
	v.add_child(title)
	var title_pic := _picture(DRAWER_ICON)
	title_pic.custom_minimum_size = Vector2(24, 24)
	title.add_child(title_pic)
	title.add_child(UITheme.label(("Parts drawer  %s" % FreeBuildWorkshop.key_hint(&"toggle_parts")).strip_edges(), 16, UITheme.ACCENT))
	var hint := UITheme.label("The PC starts built. Tap a part: you sit down at the workstation, where the parts list is on the left. Pick an installed part and press E to take it out; pick it again to put it back in.", 11, UITheme.MUTED)
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size.x = _dw() - 30
	v.add_child(hint)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	if Global.mobile_ui:
		var grid := GridContainer.new()
		grid.columns = 3
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		_list = grid
		_drawer.add_theme_stylebox_override("panel", PhoneStyle.card(16))
		hint.visible = false                      # the cards' chips say what a tap does
		_held_slot = HBoxContainer.new()
		_held_slot.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_held_slot.alignment = BoxContainer.ALIGNMENT_END
		title.add_child(_held_slot)
	else:
		_list = VBoxContainer.new()
		_list.add_theme_constant_override("separation", 5)
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_list)

	_tab = Button.new()
	_tab.text = ""
	_tab.focus_mode = Control.FOCUS_NONE
	_tab_pic = _picture(DRAWER_ICON)
	_tab_pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_tab_pic.offset_left = 6
	_tab_pic.offset_top = 6
	_tab_pic.offset_right = -6
	_tab_pic.offset_bottom = -6
	_tab.add_child(_tab_pic)
	UITheme.button(_tab, &"secondary", 18)
	_tab.anchor_top = 0.0
	_tab.anchor_bottom = 0.0
	_tab.offset_left = _tab_x()
	_tab.offset_right = _tab_x() + _tab_w()
	_tab.offset_top = TOP
	_tab.offset_bottom = TOP + (PHONE_ICON if Global.mobile_ui else 54.0)
	_tab.tooltip_text = "Parts drawer  %s" % FreeBuildWorkshop.key_hint(&"toggle_parts")
	_tab.pressed.connect(toggle)
	add_child(_tab)
	if Global.mobile_ui:
		# Phones: drawer and tab on a layer above the touch controls, and the drawer runs to the bottom
		# of the screen, so the open drawer covers the joystick instead of mixing with it.
		_phone_layer = CanvasLayer.new()
		_phone_layer.layer = 39          # under the job's question (RandomQuestDialog, 40), which dims the screen
		add_child(_phone_layer)
		var holder := Control.new()
		holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_phone_layer.add_child(holder)
		_drawer.reparent(holder, false)
		_tab.reparent(holder, false)
		_drawer.offset_bottom = -12
	add_to_group(&"free_build_sheet")
	_refresh()


var _phone_layer: CanvasLayer = null


## Only one Free Build panel at a time (see FreeActivities.close_sheet).
func close_sheet(except: Node = null) -> void:
	if except != self and _open:
		set_open(false)


func _process(delta: float) -> void:
	_refresh_timer -= delta
	if _refresh_timer > 0.0:
		return
	_refresh_timer = 0.4
	if host == null:
		return
	# Hide the whole drawer while a popup/monitor is up or a quiz covers the screen.
	var busy: bool = host.get("is_crimping_mode") == true or host.get("is_chairs3_mode") == true
	var ws := host.get_node_or_null("UI/FreeBuildWorkshop")
	busy = busy or (ws != null and ws.is_open())           # its tab sat on the Workshop's title
	# While seated the HUD already lists the parts on the left, so the drawer steps aside.
	visible = not busy and host.get("is_assembly_mode") != true
	if _phone_layer:
		_phone_layer.visible = is_visible_in_tree()       # a CanvasLayer does not follow its parent's visibility
		_place_backpack()
	if _open:
		_refresh()


func toggle() -> void:
	Global.play_click()
	_hand(&"Open")
	if not _open:
		get_tree().call_group(&"free_build_sheet", &"close_sheet", self)
	set_open(not _open)


func set_open(value: bool) -> void:
	_open = value
	if _tween and _tween.is_running():
		_tween.kill()
	_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_drawer, "offset_left", 0.0 if _open else -_dw(), 0.25)
	_tween.tween_property(_drawer, "offset_right", _dw() if _open else 0.0, 0.25)
	_tween.tween_property(_tab, "offset_left", _dw() + 6 if _open else _tab_x(), 0.25)
	_tween.tween_property(_tab, "offset_right", _dw() + 6 + _tab_w() if _open else _tab_x() + _tab_w(), 0.25)
	_tab.text = "✕" if _open else ""
	_tab_pic.visible = not _open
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
		_list.add_child(_phone_card(data, is_in, ready) if Global.mobile_ui else _card(data, is_in, ready))
	var done := UITheme.label("%d / %d installed" % [installed, sm.inventory.size()], 12, UITheme.MUTED)
	if _held_slot:
		for c in _held_slot.get_children():
			c.queue_free()
		var held := _held()
		if held != "":
			var held_name: String = host.call("_get_display_name", held) if host.has_method("_get_display_name") else held
			_held_slot.add_child(PhoneStyle.chip("Holding: " + held_name, PhoneStyle.ACCENT))
		_held_slot.add_child(PhoneStyle.chip("%d / %d installed" % [installed, sm.inventory.size()], PhoneStyle.GOOD))
		done.queue_free()
		return
	_list.add_child(done)


## The part in hand ("" if none).
func _held() -> String:
	return str(host.call("held_part_name")) if host and host.has_method("held_part_name") else ""


func _card(data: PCComponentData, is_in: bool, ready: bool) -> Button:
	var name_txt: String = host.call("_get_display_name", data.part_name) if host.has_method("_get_display_name") else data.part_name
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.clip_text = true
	b.icon = _icon_for(data)
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", ICON_PX)
	b.add_theme_constant_override("h_separation", 8)
	if is_in:
		b.text = "%s   ✓ installed" % name_txt
		UITheme.button(b, &"secondary", 13)
		b.modulate = Color(0.6, 1.0, 0.7)
	elif not ready:
		b.text = "%s   🔒 locked" % name_txt
		b.tooltip_text = "Install first: " + ", ".join(PackedStringArray(_missing(data)))
		UITheme.button(b, &"secondary", 12)
		b.disabled = true
		b.modulate = Color(0.6, 0.6, 0.6)
	elif _held() == data.part_name:
		b.text = "✋  %s   in hand (tap to put back)" % name_txt
		UITheme.button(b, &"secondary", 12)
		b.modulate = Color(1.0, 0.9, 0.5)
	elif _held() != "":
		b.text = "%s   wait: part in hand" % name_txt
		UITheme.button(b, &"secondary", 12)
		b.modulate = Color(0.75, 0.75, 0.8)
	else:
		b.text = name_txt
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
		_hand(&"Place")
		_last_signature = ""
		_toast("Put %s back in the drawer." % data.part_name)
		return
	if held != "":
		_toast("Install %s, or tap it to put it back, before taking another part." % held)
		return
	host.set("selected_part_name", data.part_name)
	host.call("_spawn_single_draggable", data)
	_hand(&"Pickup")
	host.call("update_hud")
	_last_signature = ""
	set_open(false)


func _toast(msg: String) -> void:
	if host.has_method("_show_free_toast"):
		host.call("_show_free_toast", msg, 2.6)


# --------------------------------------------------------------------------------------------------
# 3D cabinet
## Random Quests uses the same parts_cabinet model as Free Build: the one placed in COC_Base, or, if
## the scene has none, a copy on a free spot against the wall behind the workstation.
func _place_cabinet() -> void:
	await get_tree().physics_frame
	await get_tree().physics_frame
	if not is_inside_tree() or host == null:
		return
	_cabinet = host.find_child("parts_cabinet", true, false) as Node3D
	if _cabinet == null:
		var spot := _wall_spot()
		if spot == Vector3.INF:
			return
		_cabinet = (load(CABINET_MODEL) as PackedScene).instantiate() as Node3D
		host.add_child(_cabinet)
		_cabinet.scale = Vector3.ONE * (CABINET_HEIGHT / 0.965)
		_cabinet.global_position = spot
		_cabinet.rotation_degrees = Vector3(0, -90, 0)
	_cabinet.name = "PartsCabinet"      # the Workshop's travel button looks it up by this name
	_cabinet.visible = true


const CABINET_MODEL := "res://assets/Classroom/parts_cabinet.glb"
const CABINET_HEIGHT := 4.15          # the size it has in COC_Base (model is 0.965 m tall)


## A free stretch of the east wall near the workstation (clear of desks, chairs and the walking path).
func _wall_spot() -> Vector3:
	var area: Node3D = host.get_node_or_null("AssemblyArea") as Node3D
	if area == null:
		return Vector3.INF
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
	return best




## The first-person hand moves with the drawer (opening it, taking a part, putting one back).
func _hand(kind: StringName) -> void:
	if host and host.has_method("_arm_action"):
		host.call("_arm_action", kind)
