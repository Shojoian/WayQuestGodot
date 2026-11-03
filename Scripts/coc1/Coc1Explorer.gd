# Scripts/coc1/Coc1Explorer.gd
# COC 1 only: the File Explorer of the COC 1 PCs, in the light WaysOS style (Coc1Ui). One layout for
# every mission: Up, address bar and command buttons on top, Quick access on the left, the item list
# (Name, Type, Size) and a status line. Click selects, double-click (or Open) opens a folder or runs
# what the mission gives it. Used by This PC (COC 1.2 to 1.4), the COC 1.2 installer pack and COC 1.5.
#
#   var ex := Coc1Explorer.open(root, "ThisPCWindow", "This PC", {
#       "places": {"pc": {"path": ["This PC"], "up": ""}, ...},
#       "items": func(place) -> Array,        # [name, type, size, action]; action = place or anything
#       "on_open": func(action, name),        # actions that are not places
#       "on_enter": func(place),              # optional
#       "nav": [["NavPC", "🖥 This PC", "pc"], ...],
#       "buttons": [["Name", "Text", func(ex), accent, enabled_func(ex)], ...],   # after Open
#       "status": func(ex) -> String,         # optional extra status text
#       "multi": false,                       # true adds Select all
#       "start": "pc",
#   })
# The node lives inside its window and goes with it.
extends Node

const UI := preload("res://Scripts/coc1/Coc1Ui.gd")

var config := {}
var place := ""
var selected: Array = []
var win: PanelContainer = null


static func open(root: Control, window_name: String, title: String, cfg: Dictionary, size: Vector2 = Vector2(680, 420)) -> Node:
	var old := root.get_node_or_null(window_name) as Control
	var at := old.position if old else Vector2(-1, -1)
	var ex: Node = (load("res://Scripts/coc1/Coc1Explorer.gd") as GDScript).new()
	ex.name = "Explorer"
	ex.config = cfg
	ex.win = UI.light_window(root, window_name, title, size, at)
	ex.win.add_child(ex)
	ex._build()
	ex.go(String(cfg.get("start", (cfg["places"] as Dictionary).keys()[0])))
	return ex


func _build() -> void:
	var body := win.get_meta("body") as VBoxContainer
	body.add_theme_constant_override("separation", 6)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 6)
	body.add_child(bar)
	var up := UI.flat_button(" ⬆ ", UI.TEXT, UI.BUTTON_BG, 13)
	up.name = "Up"
	up.alignment = HORIZONTAL_ALIGNMENT_CENTER
	up.pressed.connect(func():
		var to: String = config["places"][place].get("up", "")
		if to != "":
			go(to)
	)
	bar.add_child(up)
	var address := UI.label("", 12)
	address.name = "Address"
	address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	address.clip_text = true
	var addr_sb := UI.flat(Color.WHITE)
	addr_sb.set_border_width_all(1)
	addr_sb.border_color = Color(0.75, 0.78, 0.82)
	addr_sb.content_margin_top = 5
	addr_sb.content_margin_bottom = 5
	address.add_theme_stylebox_override("normal", addr_sb)
	bar.add_child(address)

	# Command buttons
	var cmds := HBoxContainer.new()
	cmds.name = "Commands"
	cmds.add_theme_constant_override("separation", 6)
	body.add_child(cmds)
	var open_btn := UI.flat_button(" 📂 Open ", UI.TEXT, UI.BUTTON_BG, 12)
	open_btn.name = "Open"
	open_btn.pressed.connect(func():
		if selected.size() == 1:
			open_item(String(selected[0]))
	)
	cmds.add_child(open_btn)
	if config.get("multi", false):
		var all := UI.flat_button(" ☑ Select all ", UI.TEXT, UI.BUTTON_BG, 12)
		all.name = "SelectAllButton"
		all.pressed.connect(func():
			selected.clear()
			for it in items():
				selected.append(it[0])
			refresh()
		)
		cmds.add_child(all)
	for spec in config.get("buttons", []):
		var b := UI.flat_button(" %s " % spec[1], Color.WHITE if spec[3] else UI.TEXT, UI.ACCENT if spec[3] else UI.BUTTON_BG, 12)
		b.name = spec[0]
		var cb: Callable = spec[2]
		b.pressed.connect(func(): cb.call(self))
		cmds.add_child(b)

	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	var nav := VBoxContainer.new()
	nav.custom_minimum_size.x = 170
	split.add_child(nav)
	nav.add_child(UI.label("  ★ Quick access", 12, UI.DIM))
	for spec in config.get("nav", []):
		var nb := UI.flat_button(spec[1], UI.TEXT, Color(0, 0, 0, 0), 12)
		nb.name = spec[0]
		var to: String = spec[2]
		nb.pressed.connect(func(): go(to))
		nav.add_child(nb)
	split.add_child(VSeparator.new())
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(right)
	right.add_child(_row(["Name", "Type", "Size"], UI.DIM))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(scroll)
	var list := VBoxContainer.new()
	list.name = "List"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	var status := UI.label("", 11, UI.DIM)
	status.name = "Status"
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(status)


func items() -> Array:
	return (config["items"] as Callable).call(place)


func go(to: String) -> void:
	place = to
	selected.clear()
	if config.has("on_enter"):
		(config["on_enter"] as Callable).call(to)
	refresh()


## Opens a folder, or hands any other action to the mission (installers, drives that need care).
func open_item(item_name: String) -> void:
	for it in items():
		if it[0] != item_name:
			continue
		var action: String = it[3]
		if (config["places"] as Dictionary).has(action):
			go(action)
		elif config.has("on_open"):
			(config["on_open"] as Callable).call(action, item_name)
		return


func refresh() -> void:
	if not is_instance_valid(win):
		return
	(win.find_child("Address", true, false) as Label).text = "  " + "  ›  ".join(config["places"][place]["path"])
	(win.find_child("Up", true, false) as Button).disabled = String(config["places"][place].get("up", "")) == ""
	(win.find_child("Open", true, false) as Button).disabled = selected.size() != 1
	for spec in config.get("buttons", []):
		if spec.size() > 4:
			(win.find_child(spec[0], true, false) as Button).disabled = not (spec[4] as Callable).call(self)
	var list := win.find_child("List", true, false) as VBoxContainer
	for c in list.get_children():
		c.queue_free()
	var all := items()
	if all.is_empty():
		list.add_child(UI.label("  This folder is empty.", 12, UI.DIM))
	for it in all:
		var kind: String = it[1]
		var icon := "📁 " if kind == "File folder" else ("💽 " if kind == "Local Disk" else ("🔌 " if kind == "USB Drive" else "📄 "))
		var btn := UI.flat_button("", UI.TEXT, UI.SELECT if it[0] in selected else Color.WHITE, 12)
		btn.name = "Item_" + String(it[0]).replace(".", "_").replace(" ", "_").replace("(", "").replace(")", "").replace(":", "").replace("/", "")
		btn.custom_minimum_size.y = 28
		var row := _row([icon + it[0], it[1], it[2]], UI.TEXT)
		row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 6
		btn.add_child(row)
		list.add_child(btn)
		var item_name: String = it[0]
		btn.gui_input.connect(func(e: InputEvent):
			if e is InputEventMouseButton and e.pressed and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
				if (e as InputEventMouseButton).double_click:
					open_item.call_deferred(item_name)
				else:
					selected = [item_name]
					refresh.call_deferred()
		)
	var text := "%d item%s" % [all.size(), "" if all.size() == 1 else "s"]
	if not selected.is_empty():
		text += "     %d item%s selected" % [selected.size(), "" if selected.size() == 1 else "s"]
	if config.has("status"):
		var extra: String = (config["status"] as Callable).call(self)
		if extra != "":
			text += "     " + extra
	(win.find_child("Status", true, false) as Label).text = text


func _row(cols: Array, color: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var widths := [0, 120, 140]
	for i in cols.size():
		var l := UI.label(cols[i], 12, color)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.clip_text = true
		if i == 0:
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		else:
			l.custom_minimum_size.x = widths[i]
		row.add_child(l)
	return row
