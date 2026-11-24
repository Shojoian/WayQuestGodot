# Scripts/free_build/FreeInventory.gd
# Free Build only (not Random Quests): the parts cabinet and the 10-slot inventory.
# Everything starts in parts_cabinet or in the PC. The player walks to the cabinet, takes up to 10
# items, and equips them from the inventory. An item goes back by returning it at the cabinet.
# COC_BaseScript creates it in _create_free_build_pcs; it replaces the parts list, the tool bar and
# the old inventory there, so it uses the same part, tool and cable functions they use.
extends CanvasLayer

const SLOTS := 10
const HOLD_SECONDS := 0.45      # long press on a cabinet item: choose its inventory slot
const HOLD_SLIP := 14.0         # pixels the finger may move meanwhile (more is a scroll)
const ICONS := "res://assets/Icons/"
const OTHER_TOOLS := "res://assets/TOOLS/"
const PPE := preload("res://Scripts/coc4/Coc4Ppe.gd")
const STAGE := "FreePcs"
const CABINET_HEIGHT := 5.1
const FLOOR_Y := 2.67

const PARTS := {
	"Motherboard": ["Motherboard", "Motherboard_icon.png"],
	"CPU": ["CPU", "Cpu_Icon.png"],
	"CPUCooler": ["CPU Fan", "Cpu_Fan_Icon.png"],
	"RAM_000": ["RAM Stick 1", "Ram_Icon.png"],
	"RAM_001": ["RAM Stick 2", "Ram_Icon.png"],
	"PSU": ["Power Supply", "Psu_Icon.png"],
	"SSD": ["SSD", "Ssd_Icon.png"],
	"HDD": ["HDD", "Hdd_Icon.png"],
	"CasePanel": ["Side Panel", "Side_Panel_Icon.png"],
}
const TOOLS := {
	"Brush2": ["Brush", "Brush_Icon.png", "clean"],
	"Cleaning_Spray": ["Cleaning Spray", "Cleaning_Sprayer_Icon.png", "clean"],
	"Microfiber_Cloth": ["Microfiber Cloth", "Microfiber_Cloth_Icon.png", "clean"],
	"Air_Sprayer": ["Air Sprayer", "Air_Sprayer_Icon.png", "clean"],
	"Multimeter": ["Multimeter", "Multimeter_Icon.png", "hold", "res://assets/MODELS2/Multimeter.glb"],
	"Crimping_Tool": ["Crimping Tool", "Rj45_Crimping_Tool_Icon.png", "hold", OTHER_TOOLS + "CRIMPING_TOOL.glb"],
	"Thermal_Paste": ["Thermal Paste", "Thermal_Paster_Icon.png", "hold", OTHER_TOOLS + "ThermalPaste.glb"],
	"LAN_Cable": ["LAN Cable", "Lan_Cable_Icon.png", "cable"],
	"Gloves": ["Protective Gloves", "Protective_Glove_Icon.png", "wear"],
	"Mask": ["Face Mask", "Face_Mask_Icon.png", "wear"],
	"ESD_Strap": ["ESD Strap", "ESD_Anti_Static_Icon.png", "wear"],
}

static var bag: Array[String] = []     # stays through an activity
var equipped := ""
var worn: Array[String] = []
static var lan_type := ""          # "straight" or "crossover", for the cable in the bag
static var slot_of := {}           # item id: the inventory slot the player chose for it
static var pc_state := {}          # the PCs as the player left them, kept through an activity
var cabinet: Node3D = null

var _host: Node3D = null
var _root: Control = null
var _button: Button = null
var _window: PanelContainer = null
var _at_cabinet := false
var _picking_cable := false
var _placing := ""             # the cabinet item whose inventory slot is being chosen (long press)
var _scroll: ScrollContainer = null
var _note := ""
var _mouse_before := Input.MOUSE_MODE_CAPTURED
var _was_in := {}
var _ppe: Node = null


func setup(h: Node3D) -> void:
	_host = h
	if not Global.practice_returning:
		bag.clear()
		slot_of = {}
		lan_type = ""
		pc_state = {}
	elif not pc_state.is_empty():
		_restore_pcs.call_deferred()
	Global.practice_returning = false
	name = "FreeInventory"
	add_to_group(&"free_build_sheet")
	layer = 96
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_button = Button.new()
	_button.name = "InventoryButton"
	_button.tooltip_text = "Inventory [I]"
	_button.focus_mode = Control.FOCUS_NONE
	_button.position = Vector2(15, 78)
	_button.custom_minimum_size = Vector2(56, 56)
	UITheme.button(_button, &"secondary", 12)
	var picture := TextureRect.new()
	picture.texture = load(ICONS + "Inventory_Icon.png") as Texture2D
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button.add_child(picture)
	_button.pressed.connect(toggle)
	_root.add_child(_button)
	for t in ["Air_Sprayer", "Brush2", "Brush", "Cleaning_Spray", "Microfiber_Cloth"]:
		_host._hide_desk_tool_model(t)
		var desk := _host.find_child(t, true, false) as Node3D
		if desk:
			desk.visible = false
	_place_cabinet.call_deferred()
	_remember_installed()


func _sm() -> Variant:
	return _host.call("get_state_manager")


func _remember_installed() -> void:
	var sm = _sm()
	if sm == null:
		return
	for id in PARTS:
		_was_in[id] = sm.is_part_installed(id)


# ------------------------------------------------------------------------------
# The cabinet in the room
# ------------------------------------------------------------------------------

## The user's parts_cabinet in the scene; until it is saved there, a copy against the east wall.
func _place_cabinet() -> void:
	cabinet = _host.find_child("parts_cabinet", true, false) as Node3D
	if cabinet == null:
		cabinet = (load("res://assets/Classroom/parts_cabinet.glb") as PackedScene).instantiate() as Node3D
		_host.add_child(cabinet)
		cabinet.scale = Vector3.ONE * (CABINET_HEIGHT / 0.965)
		cabinet.global_position = _wall_spot()
		cabinet.rotation_degrees = Vector3(0, -90, 0)
	cabinet.name = "PartsCabinet"      # the Workshop's travel button looks it up by this name
	cabinet.visible = true
	var stage := _host.get_node_or_null(STAGE)
	if stage:
		stage.aim()


func _wall_spot() -> Vector3:
	var area := _host.get_node_or_null("AssemblyArea") as Node3D
	var origin: Vector3 = area.global_position if area else Vector3.ZERO
	var from := Vector3(origin.x, FLOOR_Y + 2.0, origin.z + 12.0)
	var ray := PhysicsRayQueryParameters3D.create(from, from + Vector3(60.0, 0, 0))
	var hit := _host.get_world_3d().direct_space_state.intersect_ray(ray)
	var wall_x: float = (hit["position"] as Vector3).x if not hit.is_empty() else origin.x + 14.0
	return Vector3(wall_x - 1.6, FLOOR_Y, from.z)


# ------------------------------------------------------------------------------
# Windows
# ------------------------------------------------------------------------------

func is_open() -> bool:
	return _window != null


## Only one Free Build panel at a time (see FreeActivities.close_sheet).
func close_sheet(except: Node = null) -> void:
	if except != self and is_open():
		close()


func toggle() -> void:
	if is_open():
		close()
	else:
		_open(false)


func open_cabinet() -> void:
	_open(true)


func _open(at_cabinet: bool) -> void:
	if is_open() or _host._any_monitor_open():
		return
	get_tree().call_group(&"free_build_sheet", &"close_sheet", self)
	Global.play_click()
	_at_cabinet = at_cabinet
	_picking_cable = false
	_placing = ""
	_note = ""
	_mouse_before = Input.get_mouse_mode()
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
	get_tree().paused = true
	_redraw()


func close() -> void:
	if _window:
		_window.queue_free()
		_window = null
	get_tree().paused = false
	Global.set_mouse_mode(_mouse_before)


func _input(event: InputEvent) -> void:
	if not is_open() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	if event.keycode == KEY_ESCAPE or event.keycode == KEY_I:
		close()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_Q and equipped != "":
		_unequip()


func _redraw() -> void:
	var scrolled := _scroll.scroll_vertical if is_instance_valid(_scroll) else 0
	if _window:
		# Out of the tree first: while the old one was still there the new window got another name, and
		# UiSkin, which goes by the name, left it in a different look.
		_root.remove_child(_window)
		_window.queue_free()
	_scroll = null
	_window = PanelContainer.new()
	_window.name = "FreeInventoryWindow"
	_window.add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG, Color(0.0, 0.85, 1.0, 0.5), 14))
	_window.set_anchors_preset(Control.PRESET_CENTER)
	_window.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_window.grow_vertical = Control.GROW_DIRECTION_BOTH
	_root.add_child(_window)
	var phone: bool = Global.mobile_ui != null
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	var head := HBoxContainer.new()
	var title := UITheme.label(_title(), 18, UITheme.ACCENT)
	if phone:
		# Phones: a full-screen sheet that scrolls, instead of the whole cabinet shrunk to fit.
		var sheet := PhoneStyle.card(18)
		sheet.content_margin_top = 2          # the title row sits in the drawn title band (47 px)
		_window.add_theme_stylebox_override("panel", sheet)
		_window.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_window.offset_left = 20
		_window.offset_right = -20
		_window.offset_top = 14
		_window.offset_bottom = -14
		var outer := VBoxContainer.new()
		outer.add_theme_constant_override("separation", 10)
		_window.add_child(outer)
		outer.add_child(head)
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		outer.add_child(scroll)
		_scroll = scroll
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(v)
		title.free()
		title = PhoneStyle.heading(_title(), 22)
	else:
		_window.add_child(v)
		v.add_child(head)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	var shut := Button.new()
	shut.name = "CloseInventory"
	shut.text = " ✕ "
	UITheme.button(shut, &"secondary", 13)
	if phone:
		shut.text = "✕"
		PhoneStyle.button(shut, &"default", 18)
		shut.set_meta(&"mobile_ui_skip", true)
		shut.custom_minimum_size = Vector2(64, 42)
	shut.focus_mode = Control.FOCUS_NONE
	shut.pressed.connect(close)
	head.add_child(shut)
	if _picking_cable:
		_cable_choice(v)
	else:
		if _at_cabinet:
			_cabinet_lists(v)
		v.add_child(UITheme.label("Inventory  %d / %d" % [bag.size(), SLOTS], 14))
		_bag_grid(v)
		var hint := "Click an item to equip it. Click it again to put it away."
		if _placing != "":
			hint = "Tap a glowing slot to put the %s there." % _item_name(_placing)
		elif _at_cabinet:
			hint = "Tap an item to take it, hold it to choose its inventory slot. Tap a slot to put it back."
		v.add_child(UITheme.label(hint, 12, UITheme.MUTED))
	if _note != "":
		var note := UITheme.label(_note, 13, Color(1.0, 0.75, 0.3))
		note.name = "InventoryNote"
		v.add_child(note)
	if phone:
		_scroll_to(scrolled)
		return
	_window.reset_size()
	var fit := minf(1.0, minf(_root.size.x * 0.96 / _window.size.x, _root.size.y * 0.94 / _window.size.y))
	_window.scale = Vector2.ONE * fit
	_window.position = (_root.size - _window.size * fit) * 0.5


## Phones: the sheet stays where it was when it is drawn again; while a slot is being chosen it moves
## down to the inventory by itself.
func _scroll_to(where: int) -> void:
	var scroll := _scroll
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_instance_valid(scroll):
		return
	scroll.scroll_vertical = where
	if _placing != "":
		var end := int(scroll.get_v_scroll_bar().max_value)
		create_tween().set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC).tween_property(scroll, "scroll_vertical", end, 0.4)


func _title() -> String:
	if _picking_cable:
		return "LAN Cable: pick a type"
	return "Parts Cabinet" if _at_cabinet else "Inventory"


func _cabinet_lists(v: VBoxContainer) -> void:
	v.add_child(UITheme.label("Parts", 14))
	var parts := _grid(5)
	v.add_child(parts)
	for id in PARTS:
		parts.add_child(_card(id, PARTS[id][0], PARTS[id][1]))
	v.add_child(UITheme.label("Tools", 14))
	var tools := _grid(6)
	v.add_child(tools)
	for id in TOOLS:
		tools.add_child(_card(id, TOOLS[id][0], TOOLS[id][1]))


func _grid(columns: int) -> GridContainer:
	var g := GridContainer.new()
	g.columns = columns
	g.add_theme_constant_override("h_separation", 6)
	g.add_theme_constant_override("v_separation", 6)
	return g


func _card(id: String, text: String, icon: String) -> Button:
	var b := _tile("Take_" + id, text, icon, 104, 80)
	var inside := _installed(id)
	var bench = _host.get("_free_bench")
	if PARTS.has(id) and bench:
		# PC parts go straight into the hands and are fitted standing (FreeBench), not into the bag
		if bench.held_part() == id:
			_caption(b, "In your hands")
			b.disabled = true
			b.modulate = Color(0.55, 0.85, 1.0)
		elif inside:
			_caption(b, "In the PC")
			b.disabled = true
			b.modulate = Color(0.7, 0.95, 0.75)
		elif id in bag:
			_caption(b, "In inventory")
			b.disabled = true
			b.modulate = Color(0.55, 0.55, 0.6)
		else:
			b.pressed.connect(_tapped.bind(b, _take_part.bind(id)))
			_hold_to_place(b, id)
		return b
	if id in bag:
		_caption(b, "In inventory")
		b.disabled = true
		b.modulate = Color(0.55, 0.55, 0.6)
	elif inside:
		_caption(b, "In the PC: remove")
		b.modulate = Color(0.7, 0.95, 0.75)
		b.pressed.connect(_remove_from_pc.bind(id))
	else:
		b.pressed.connect(_tapped.bind(b, _take.bind(id)))
		if id != "LAN_Cable":          # a cable is a straight-through or a crossover first
			_hold_to_place(b, id)
	return b


## A tap, unless it was the end of a long press.
func _tapped(b: Button, run: Callable) -> void:
	if not b.has_meta(&"held_long"):
		run.call()


## Long press on a cabinet item: the sheet moves down to the inventory, its free slots glow and the
## player taps the one the item goes to.
func _hold_to_place(b: Button, id: String) -> void:
	b.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseMotion:
			b.set_meta(&"slip", float(b.get_meta(&"slip", 0.0)) + e.relative.length())
	)
	b.button_down.connect(func():
		b.set_meta(&"slip", 0.0)
		await get_tree().create_timer(HOLD_SECONDS, true, false, true).timeout
		if not is_instance_valid(b) or not b.button_pressed or float(b.get_meta(&"slip")) > HOLD_SLIP:
			return
		b.set_meta(&"held_long", true)
		Global.play_click()
		if bag.size() >= SLOTS:
			_note = "Your inventory is full. Put an item back first."
		else:
			_note = ""
			_placing = id
		_redraw()
	)


## What lies in each inventory slot ("" = free): the chosen slots first, the rest fill up in order.
func _slots() -> Array:
	var out := []
	out.resize(SLOTS)
	out.fill("")
	for id in bag:
		var at: int = slot_of.get(id, -1)
		if at >= 0 and out[at] == "":
			out[at] = id
	for id in bag:
		if not id in out:
			out[out.find("")] = id
	return out


func _place_in(slot: int) -> void:
	Global.play_click()
	if bag.size() < SLOTS and not _placing in bag:
		bag.append(_placing)
		slot_of[_placing] = slot
	_placing = ""
	_note = ""
	_redraw()


## A free slot that waits for the item being placed.
func _glowing_slot(slot: int, size: int) -> Button:
	var b := Button.new()
	b.name = "FreeSlot%d" % slot
	b.custom_minimum_size = Vector2(size, size)
	b.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed"]:
		var box := UITheme.panel(8, Color(0.0, 0.32, 0.42), Color(0.0, 0.95, 1.0), 10)
		box.set_border_width_all(3)
		b.add_theme_stylebox_override(st, box)
	var glow := b.create_tween().set_loops()
	glow.tween_property(b, "modulate", Color(1.5, 1.5, 1.5), 0.45)
	glow.tween_property(b, "modulate", Color(0.75, 0.75, 0.75), 0.45)
	b.pressed.connect(_place_in.bind(slot))
	return b


func _bag_grid(v: VBoxContainer) -> void:
	var g := _grid(10 if _at_cabinet else 5)
	v.add_child(g)
	var size := 64 if _at_cabinet else 108
	var lies := _slots()
	for i in SLOTS:
		if lies[i] != "":
			var id: String = lies[i]
			var b := _tile("Slot%d" % i, "" if _at_cabinet else _item_name(id), _item_icon(id), size, size)
			if id == equipped or id in worn:
				UITheme.button(b, &"primary", 11)
				if not _at_cabinet:
					_caption(b, "Worn" if id in worn else "In hand")
			b.pressed.connect(_put_back.bind(id) if _at_cabinet else _use.bind(id))
			b.tooltip_text = _item_name(id)
			g.add_child(b)
		elif _placing != "":
			g.add_child(_glowing_slot(i, size))
		else:
			var empty := Panel.new()
			empty.custom_minimum_size = Vector2(size, size)
			empty.add_theme_stylebox_override("panel", UITheme.panel(8, Color(0.06, 0.1, 0.18), Color(0.3, 0.45, 0.7, 0.4), 0))
			g.add_child(empty)


func _tile(node_name: String, text: String, icon: String, w: int, h: int) -> Button:
	var b := Button.new()
	b.name = node_name
	b.custom_minimum_size = Vector2(w, h)
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	UITheme.button(b, &"secondary", 11)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 4
	v.offset_right = -4
	v.offset_top = 3
	v.offset_bottom = -3
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_theme_constant_override("separation", 1)
	b.add_child(v)
	var picture := TextureRect.new()
	picture.texture = load(ICONS + icon) as Texture2D
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(picture)
	if text != "":
		var words := UITheme.label(text, 10)
		words.name = "Words"
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART     # long names ("Protective Gloves") go on two lines, not cut
		words.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.add_child(words)
	return b


func _caption(b: Button, text: String) -> void:
	var words := b.find_child("Words", true, false) as Label
	if words:
		words.text = text


func _cable_choice(v: VBoxContainer) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	for spec in [["straight", "Straight-Through", "PC to switch or router\nT568B on both ends"], ["crossover", "Crossover", "PC to PC\nT568A on one end, T568B on the other"]]:
		var b := Button.new()
		b.name = "Cable_" + spec[0]
		b.text = "%s\n%s" % [spec[1], spec[2]]
		b.custom_minimum_size = Vector2(260, 96)
		b.focus_mode = Control.FOCUS_NONE
		UITheme.button(b, &"primary", 13)
		b.pressed.connect(_pick_cable.bind(spec[0]))
		row.add_child(b)


# ------------------------------------------------------------------------------
# Taking and returning
# ------------------------------------------------------------------------------

func _item_name(id: String) -> String:
	if id == "LAN_Cable" and lan_type != "":
		return "LAN: Straight" if lan_type == "straight" else "LAN: Crossover"
	return PARTS[id][0] if PARTS.has(id) else TOOLS[id][0]


func _item_icon(id: String) -> String:
	return PARTS[id][1] if PARTS.has(id) else TOOLS[id][1]


func _installed(id: String) -> bool:
	var sm = _sm()
	return PARTS.has(id) and sm != null and sm.is_part_installed(id)


## A PC part from the cabinet: into the hands right away (FreeBench), the window closes.
func _take_part(id: String) -> void:
	Global.play_click()
	var why: String = _host.get("_free_bench").take_from_cabinet(id)
	if why != "":
		_note = why
		_redraw()
		return
	bag.erase(id)
	close()


func _take(id: String) -> void:
	Global.play_click()
	if bag.size() >= SLOTS:
		_note = "Your inventory is full. Put an item back first."
	elif id == "LAN_Cable":
		_picking_cable = true
	else:
		bag.append(id)
		_note = ""
	_redraw()


func _pick_cable(kind: String) -> void:
	Global.play_click()
	lan_type = kind
	bag.append("LAN_Cable")
	_picking_cable = false
	_redraw()


func _put_back(id: String) -> void:
	Global.play_click()
	_take_off(id)
	bag.erase(id)
	slot_of.erase(id)
	if id == "LAN_Cable":
		lan_type = ""
	_note = ""
	_redraw()


func _take_off(id: String) -> void:
	if id == equipped:
		_unequip()
	if id in worn:
		worn.erase(id)
		_dress()


## At the workstation: the part stays selected, and E takes it out of the PC.
func _remove_from_pc(id: String) -> void:
	var check: Dictionary = _host.can_remove_part_assembly(id)
	if not check["allowed"]:
		_note = "Cannot remove: %s" % check["reason"]
		_redraw()
		return
	close()
	if await _sit():
		_host.set("selected_part_name", id)
		_host.call("update_hud")
		_host._show_free_toast("Press E to remove the %s." % PARTS[id][0], 3.0)


func _sit() -> bool:
	if bool(_host.get("is_assembly_mode")):
		return true
	var why: String = _host._free_busy_reason("seat")
	if why != "" or not FreeBuildWorkshop.stand_at_chair(_host):
		_host._show_free_toast("One thing at a time: you are %s." % why, 3.0)
		return false
	_host.call("enter_assembly_mode")
	await get_tree().create_timer(0.7).timeout
	return bool(_host.get("is_assembly_mode"))


# ------------------------------------------------------------------------------
# Equipping
# ------------------------------------------------------------------------------

func _use(id: String) -> void:
	Global.play_click()
	if TOOLS.has(id) and TOOLS[id][2] == "wear":
		if id in worn:
			worn.erase(id)
		else:
			worn.append(id)
		_dress()
		_redraw()
		return
	if id == equipped:
		_unequip()
		_redraw()
		return
	if PARTS.has(id) and _host.get("_free_bench"):
		_stow_part()
		_take_part(id)                # from the inventory into the hands
		return
	_stow_part()
	_unequip()
	close()
	if PARTS.has(id):
		_equip_part(id)
	else:
		_equip_tool(id)


## A PC part in the hands goes into the inventory (or back to the cabinet when that is full): the
## hands are free for the item picked now.
func _stow_part() -> void:
	var bench = _host.get("_free_bench")
	if bench == null or not bench.holding():
		return
	var part: String = bench.let_go()
	if part in bag:
		return
	if bag.size() < SLOTS:
		bag.append(part)
	else:
		_host._show_free_toast("Inventory full: the %s went back to the cabinet." % PARTS[part][0], 3.0)


## The cable crimped at the table: into the inventory and into the hand.
func crimped(kind: String) -> void:
	if not "LAN_Cable" in bag:
		bag.append("LAN_Cable")
	lan_type = kind
	_equip_tool("LAN_Cable")


## Why no cable can be crimped now ("" when it can).
func crimp_refusal() -> String:
	if "LAN_Cable" in bag:
		return "You already have a LAN cable. Plug it in, or put it back in the parts cabinet, first."
	if bag.size() >= SLOTS:
		return "Your inventory is full. Put an item back in the parts cabinet first."
	return ""


func _equip_part(id: String) -> void:
	var sm = _sm()
	var data: PCComponentData = null
	for d in sm.inventory:
		if d.part_name == id:
			data = d
	if data == null:
		return
	if not sm.are_dependencies_met(data.required_dependencies):
		_host._show_free_toast("Install the part under it first.", 3.0)
		return
	if not await _sit():
		return
	equipped = id
	_host.set("selected_part_name", id)
	_host.call("_spawn_single_draggable", data)
	_host.call("update_hud")


func _equip_tool(id: String) -> void:
	var kind: String = TOOLS[id][2]
	if kind == "clean":
		_host._collected_tools.clear()
		_host._pickup_cleaning_tool(id)
		if _host._active_cleaning_tool != "":
			equipped = id
	elif kind == "hold":
		_host.get_node(STAGE).hold(id, TOOLS[id][3])
		equipped = id
	elif kind == "cable":
		_host._select_lan_cable(lan_type)
		equipped = id


func _unequip() -> void:
	if equipped == "":
		return
	var id := equipped
	equipped = ""
	if PARTS.has(id):
		if _host.call("held_part_name") == id:
			_host.call("return_held_part")
		return
	var kind: String = TOOLS[id][2]
	if kind == "clean":
		_host._unequip_active_tool()
		_host._collected_tools.clear()      # the number keys must not bring it back
	elif kind == "hold":
		_host.get_node(STAGE).hold("")
	elif kind == "cable":
		_host.set("is_holding_lan_cable", false)
		var mesh = _host.get("_held_lan_cable_mesh")
		if mesh:
			mesh.visible = false


## The held cable is now in the wall: it leaves the bag.
func cable_used() -> void:
	bag.erase("LAN_Cable")
	lan_type = ""
	if equipped == "LAN_Cable":
		equipped = ""


## A cable taken out comes back into the bag, or to the cabinet when the bag is full or holds a cable.
func cable_back(kind: String) -> void:
	if bag.size() < SLOTS and not "LAN_Cable" in bag:
		bag.append("LAN_Cable")
		lan_type = kind


## Gloves, mask and strap go on and off together: taking one off rebuilds the set.
func _dress() -> void:
	if _ppe:
		_ppe.get_parent().remove_child(_ppe)
		_ppe.queue_free()
		_ppe = null
	if worn.is_empty():
		return
	_ppe = PPE.new()
	_ppe.name = "FreePpe"
	_host.add_child(_ppe)
	_ppe.setup(_host)
	if "Gloves" in worn:
		_ppe.wear_gloves()
	if "Mask" in worn:
		_ppe.wear_mask()
	if "ESD_Strap" in worn:
		_ppe.wear_strap()


# ------------------------------------------------------------------------------
# Every frame
# ------------------------------------------------------------------------------

func _process(_delta: float) -> void:
	if _host == null:
		return
	var ws := _host.get_node_or_null("UI/FreeBuildWorkshop")
	_button.visible = not _host._any_monitor_open() and not is_open() and not (ws and ws.is_open()) and not _host.is_crimping_mode
	layer = 98 if (Global.mobile_ui and is_open()) else 96     # phones: an open sheet covers the other buttons
	_hide_old_ui()
	_follow_parts()
	if equipped != "" and TOOLS.has(equipped) and TOOLS[equipped][2] == "clean" and _host._active_cleaning_tool == "":
		equipped = ""
		_host._collected_tools.clear()


## The old lists and the tool bar have no place here; the mission and Random Quest ones stay.
func _hide_old_ui() -> void:
	for path in ["UI/Panel", "UI/ScrollContainer", "UI/PartsListToggleBtn", "UI/RobloxHotbarHUD"]:
		var node := _host.get_node_or_null(path) as CanvasItem
		if node:
			node.visible = false
	var old_button = _host.get("inventory_button")
	if old_button:
		old_button.visible = false
	var status := _host.get_node_or_null("UI/StatusPanel/StatusLabel") as Label
	if status and status.text.begins_with("Pick an installed part"):
		status.text = "Open your inventory [I] to equip a part."


## A part in the PC leaves the bag; one taken out comes into the bag if there is room.
func _follow_parts() -> void:
	var sm = _sm()
	if sm == null or not pc_state.is_empty():
		return      # the PCs are not back as they were yet
	for id in PARTS:
		var inside: bool = sm.is_part_installed(id)
		if inside and id in bag:
			bag.erase(id)
			if equipped == id:
				equipped = ""
		elif not inside and _was_in.get(id, false):
			if _host._free_bench and _host._free_bench.held_part() == id:
				pass                      # it is in the hands
			elif bag.size() < SLOTS:
				bag.append(id)
			else:
				_host._show_free_toast("Inventory full: the %s went back to the cabinet." % PARTS[id][0], 3.0)
		_was_in[id] = inside
	if equipped != "" and PARTS.has(equipped) and _host.call("held_part_name") != equipped:
		equipped = ""


# ------------------------------------------------------------------------------
# The PCs through an activity, and Reset PCs
# ------------------------------------------------------------------------------

## Before an activity: parts out of the PC, power and cables, to have them back on the way back.
func remember_pcs() -> void:
	var sm = _sm()
	var out: Array[String] = []
	for id in PARTS:
		if sm and not sm.is_part_installed(id):
			out.append(id)
	var stage: Node = _host.get_node_or_null(STAGE)
	pc_state = {
		"out": out,
		"ups": bool(_host.get("ups_main_power_on")),
		"switch": bool(_host.get("server_switch_power_on")),
		"main": Global.is_pc_power_on,
		"pc1": bool(_host._get_pc_power(1)),
		"pc2": bool(_host._get_pc_power(2)),
		"link": stage._link.duplicate() if stage else {},
		"direct": stage._direct if stage else "",
		"main_ends": stage._main_ends.duplicate() if stage else {},
		"main_type": stage._main_type if stage else "",
		"printer_ends": stage._printer_ends.duplicate() if stage else {},
		"printer_type": stage._printer_type if stage else "",
		"paste": stage.paste_on if stage else false,
		"half": _half_cables(stage),
		"pair": int(_host.get("active_cable_pair_index")),
		"cable_type": String(_host.get("selected_lan_cable_type")),
		"dirt": (_host.get("_dirt_node_progress") as Dictionary).duplicate(),
		"dusty": bool(_host.get("_free_dust_on")),
		"equipped": equipped,
		"worn": worn.duplicate(),
	}


## Cable ends in a switch or lab PC port whose other end is still in the hand (or was put away).
func _half_cables(stage: Node) -> Dictionary:
	var out := {}
	if stage == null:
		return out
	for pc in [1, 2]:
		if stage._link.has(pc) or stage._direct != "":
			continue
		var at_switch: bool = _host.get("inserted_switch_pc%d" % pc)
		var at_pc: bool = _host.get("connected_pc%d_side" % pc)
		if at_switch or at_pc:
			out[pc] = {"switch": at_switch, "pc": at_pc}
	return out


func _restore_pcs() -> void:
	var s := pc_state
	var sm = _sm()
	if sm:
		# The PC starts taken apart now: what was in it goes back in, what was out stays out
		var out: Array = s.get("out", [])
		for id in PARTS:
			var node = _host.parts_map.get(id)
			if id in out:
				sm.installed_parts.erase(id)
			elif not sm.is_part_installed(id):
				sm.register_installed_part(id)
			if node:
				node.visible = not (id in out)
	_host.set("ups_main_power_on", s.get("ups", false))
	if s.get("main", false):
		Global.is_pc_power_on = true
		_host.set("_main_pc_has_booted", true)
		_host._set_pc_power_visuals(true)
		_host._set_light_indicator_color(Color.GREEN)
	if s.get("switch", false) and not _host.get("server_switch_power_on"):
		_host.set("server_switch_power_on", true)      # the light blinks green by itself
	var stage: Node = _host.get_node_or_null(STAGE)
	if stage:
		for pc in [1, 2]:
			if s.get("pc%d" % pc, false):
				stage._set_lab_pc(pc, true)
		stage._no_cables()
		stage.restore_cables(s.get("link", {}), s.get("direct", ""))
		if not (s.get("printer_ends", {}) as Dictionary).is_empty():
			stage.restore_printer(s["printer_ends"], s.get("printer_type", ""))
		var ends: Dictionary = s.get("main_ends", {})
		if not ends.is_empty():
			stage.restore_main(ends, s.get("main_type", ""))
		if s.get("paste", false):
			stage.set_paste(true)
	var half: Dictionary = s.get("half", {})
	for pc in half:
		if half[pc]["switch"]:
			_host.set("inserted_switch_pc%d" % pc, true)
			_host._set_node_hierarchy_visible("SERVER_SWITCH/RJ45_TO_PC%d" % pc, true)
		if half[pc]["pc"]:
			_host.set("connected_pc%d_side" % pc, true)
			_host._set_node_hierarchy_visible("pc_%d/RJ45_TO_PC%d" % [pc, pc], true)
	if s.get("dusty", false):
		_host.set("_free_dust_on", true)        # the Workshop had made the PC dusty: the dust comes back
		_host._configure_dirt_pc_case_isolation()
		_restore_dirt(s.get("dirt", {}))
	pc_state = {}
	_remember_installed()
	# What the player wore and held
	worn.assign(s.get("worn", []))
	_dress()
	var held: String = s.get("equipped", "")
	if held != "" and held in bag:
		if PARTS.has(held):
			_equip_part(held)
		else:
			if held == "LAN_Cable":
				_host.set("selected_lan_cable_type", s.get("cable_type", lan_type))
			_equip_tool(held)
			if held == "LAN_Cable":
				_host.set("active_cable_pair_index", s.get("pair", 0))


## The dust as it was: each spot's progress and its see-through dirt layer.
func _restore_dirt(dirt: Dictionary) -> void:
	var progress: Dictionary = _host.get("_dirt_node_progress")
	var root := _host.find_child("Dirt_PC_Case", true, false)
	for k in dirt:
		var done: float = dirt[k]
		progress[k] = done
		var node: Node = root.get_node_or_null(NodePath(k)) if root else null
		if node == null:
			node = _host.find_child(k, true, false)
		if node == null:
			continue
		for c in node.get_children():
			if c is MeshInstance3D:
				var mat := (c as MeshInstance3D).material_override as StandardMaterial3D
				if mat:
					mat.albedo_color.a = clampf((100.0 - done) / 100.0 * 0.28, 0.0, 0.28)
				if done >= 100.0:
					(c as MeshInstance3D).visible = false


## Workshop > Reset PCs: every part back inside, cables out, the three PCs off. The bag keeps the rest.
func reset_pcs() -> void:
	Global.play_click()
	_unequip()
	var sm = _sm()
	if sm:
		for id in PARTS:
			if not sm.is_part_installed(id):
				sm.register_installed_part(id)
				var node = _host.parts_map.get(id)
				if node:
					node.visible = true
			bag.erase(id)
	var stage: Node = _host.get_node_or_null(STAGE)
	if stage:
		stage.unplug_all()
		for pc in [1, 2]:
			stage._set_lab_pc(pc, false)
	Global.is_pc_power_on = false
	_host._set_pc_power_visuals(false)
	_remember_installed()
	if is_open():
		_redraw()
	_host._show_free_toast("PCs reset: every part is back inside, cables out, power off.", 3.5)
