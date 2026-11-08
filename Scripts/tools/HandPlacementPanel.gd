# Scripts/tools/HandPlacementPanel.gd
# The panel of scenes/tools/HandPlacement.tscn. Pick an item: it goes in the hand. Move the sliders: it
# moves at once. Save writes assets/hand_holds.tres, which Free Build reads.
extends CanvasLayer

const INVENTORY := preload("res://Scripts/free_build/FreeInventory.gd")
const STEP_POS := 0.002
const STEP_ROT := 1.0

var _list: ItemList = null
var _rows := Control.new()
var _status: Label = null
var _ids: Array[String] = []
var _id := ""
var _taken_part := ""
var _filling := false
var _sliders := {}


func _ready() -> void:
	name = "HandPlacementPanel"
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	for id in INVENTORY.PARTS:
		_ids.append(id)
	for id in INVENTORY.TOOLS:
		if INVENTORY.TOOLS[id][2] != "wear":
			_ids.append(id)
	_build()


func _host() -> Node:
	var scene := get_tree().current_scene
	return scene if scene and scene.get_node_or_null("FreeInventory") else null


func _inventory() -> Node:
	var scene := _host()
	return scene.get_node("FreeInventory") if scene else null


func _build() -> void:
	var box := PanelContainer.new()
	box.name = "Panel"
	box.add_theme_stylebox_override("panel", UITheme.panel(10, UITheme.BG, Color(0.0, 0.85, 1.0, 0.5), 10))
	box.anchor_left = 1.0
	box.anchor_right = 1.0
	box.anchor_bottom = 1.0
	box.offset_left = -330
	box.offset_right = -8
	box.offset_top = 8
	box.offset_bottom = -8
	add_child(box)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 3)
	box.add_child(v)
	v.add_child(UITheme.label("Hand Placement", 15, UITheme.ACCENT))
	v.add_child(UITheme.label("Tab: cursor on or off.  H: hide this panel", 11, UITheme.MUTED))
	var buttons := HBoxContainer.new()
	v.add_child(buttons)
	_button(buttons, "Save", "SaveHolds", save, &"primary")
	_button(buttons, "Reset to saved", "ResetItem", reset, &"secondary")
	_status = UITheme.label("Pick an item.", 12, UITheme.MUTED)
	_status.name = "Status"
	v.add_child(_status)
	_list = ItemList.new()
	_list.name = "Items"
	_list.custom_minimum_size.y = 150
	for id in _ids:
		_list.add_item(_name_of(id))
	_list.item_selected.connect(func(i): pick(_ids[i]))
	v.add_child(_list)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(rows)
	rows.add_child(UITheme.label("Item", 13))
	_row(rows, "pos.x", "Left / Right", -0.4, 0.4, STEP_POS)
	_row(rows, "pos.y", "Down / Up", -0.4, 0.4, STEP_POS)
	_row(rows, "pos.z", "Far / Near", -0.4, 0.4, STEP_POS)
	_row(rows, "rot.x", "Tilt", -180.0, 180.0, STEP_ROT)
	_row(rows, "rot.y", "Turn", -180.0, 180.0, STEP_ROT)
	_row(rows, "rot.z", "Lean", -180.0, 180.0, STEP_ROT)
	_row(rows, "size", "Size", 0.2, 3.0, 0.01)
	rows.add_child(UITheme.label("Hand (the item moves with it)", 13))
	_row(rows, "hand.x", "Left / Right", -0.4, 0.4, STEP_POS)
	_row(rows, "hand.y", "Down / Up", -0.4, 0.4, STEP_POS)
	_row(rows, "hand.z", "Far / Near", -0.4, 0.4, STEP_POS)


func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_H:
		var box := get_node("Panel") as Control
		box.visible = not box.visible


func _button(parent: Control, text: String, node_name: String, run: Callable, kind: StringName) -> void:
	var b := Button.new()
	b.name = node_name
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(b, kind, 13)
	b.pressed.connect(run)
	parent.add_child(b)


func _row(parent: Control, key: String, text: String, low: float, high: float, step: float) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	var words := UITheme.label(text, 11)
	words.custom_minimum_size.x = 80
	row.add_child(words)
	var slider := HSlider.new()
	slider.name = "Slider_" + key.replace(".", "_")
	slider.min_value = low
	slider.max_value = high
	slider.step = step
	slider.focus_mode = Control.FOCUS_NONE
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(slider)
	var number := SpinBox.new()
	number.min_value = low
	number.max_value = high
	number.step = step
	number.custom_minimum_size.x = 86
	row.add_child(number)
	slider.share(number)
	slider.value_changed.connect(_changed.bind(key))
	number.get_line_edit().text_submitted.connect(func(_t): number.get_line_edit().release_focus())
	_sliders[key] = slider


func _name_of(id: String) -> String:
	return INVENTORY.PARTS[id][0] if INVENTORY.PARTS.has(id) else INVENTORY.TOOLS[id][0]


## Puts the item in the hand. Parts start in the PC, so the part is taken out for as long as it is picked.
func pick(id: String) -> void:
	var inv := _inventory()
	if inv == null:
		return
	var host := _host()
	var sm = host.call("get_state_manager")
	inv._unequip()
	if _taken_part != "":
		sm.register_installed_part(_taken_part)
		inv._was_in[_taken_part] = true
		_taken_part = ""
	if bool(host.get("is_assembly_mode")) and not INVENTORY.PARTS.has(id):
		host.call("exit_assembly_mode")
		await get_tree().create_timer(0.7).timeout
	inv.bag.clear()
	if INVENTORY.PARTS.has(id):
		sm.installed_parts.erase(id)
		inv._was_in[id] = false
		_taken_part = id
	elif id == "LAN_Cable":
		inv.lan_type = "straight"
	inv.bag.append(id)
	_id = id
	_fill()
	_status.text = "Holding: " + _name_of(id)
	await inv._use(id)
	await get_tree().process_frame
	Global.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)


func _fill() -> void:
	_filling = true
	var hold := HandHolds.entry(_id)
	for key in _sliders:
		(_sliders[key] as HSlider).value = _value(hold, key)
	_filling = false


func _value(hold: Dictionary, key: String) -> float:
	if key == "size":
		return hold["size"]
	var parts := key.split(".")
	return (hold[parts[0]] as Vector3)["xyz".find(parts[1])]


func _changed(value: float, key: String) -> void:
	if _filling or _id == "":
		return
	var hold := HandHolds.entry(_id).duplicate()
	if key == "size":
		hold["size"] = value
	else:
		var parts := key.split(".")
		var v: Vector3 = hold[parts[0]]
		v["xyz".find(parts[1])] = value
		hold[parts[0]] = v
	HandHolds.data().items[_id] = hold
	_status.text = "Not saved yet."


func save() -> void:
	var failed := HandHolds.save()
	_status.text = "Saved. Free Build and the COCs use it now." if failed == OK else "Could not save (error %d)." % failed


## Back to the last saved placement of this item (the file, else the one in HandHolds.PLACED),
## or to the normal hold when it was never saved. Unsaved slider changes are dropped.
func reset() -> void:
	if _id == "":
		return
	var saved := {"pos": Vector3.ZERO, "rot": Vector3.ZERO, "size": 1.0, "hand": Vector3.ZERO}
	var on_disk: HandHolds = ResourceLoader.load(HandHolds.PATH, "", ResourceLoader.CACHE_MODE_IGNORE) as HandHolds if ResourceLoader.exists(HandHolds.PATH) else null
	if on_disk and on_disk.items.has(_id):
		saved = (on_disk.items[_id] as Dictionary).duplicate()
	elif HandHolds.PLACED.has(_id):
		saved = (HandHolds.PLACED[_id] as Dictionary).duplicate()
	HandHolds.data().items[_id] = saved
	_fill()
	_status.text = "Back to the saved placement."
