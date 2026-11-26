# Scripts/coc1/Coc1WindowDrag.gd
# COC 1 only: windows on the PC screen move like real ones. Long-press the title bar, then drag.
# COC_BaseScript calls attach_all() on the monitor overlays during COC 1 missions (11-16). A window is
# a panel sitting on the screen root (or straight on the overlay, like the alerts); its title bar is
# the row holding the close button (✕), or its first label when it has none. Full-screen pages, the
# Task Progress panel, Start menus and result cards stay put.
extends RefCounted

const LONG_PRESS_MS := 120
const GRAB_HEIGHT := 56.0            # the top of the window, title bar or not
const CLOSE_TEXTS := ["✕", "X", "×"]
const FIXED := ["Coc14Wizard", "Tracker", "StartMenu", "Completed", "Completion", "Toast", "Restart", "Taskbar"]


## Makes every not-yet-handled window under `overlay` draggable by its title bar.
static func attach_all(overlay: Node) -> void:
	var candidates: Array = []
	for top in overlay.get_children():
		if top is PanelContainer:
			candidates.append(top)          # alerts and dialogs placed on the overlay itself
		elif top is Control:
			for c in top.get_children():
				if c is PanelContainer:
					candidates.append(c)
	for win in candidates:
		if win.has_meta("coc1_draggable") or not (win as Control).visible:
			continue
		var skip := false
		for word in FIXED:
			if word in String(win.name):
				skip = true
		if skip:
			continue
		var screen := _screen_size(win)
		if win.size.x >= screen.x * 0.95 and win.size.y >= screen.y * 0.9:
			continue    # full-screen pages stay put
		var handle := _title_bar(win)
		if handle:
			make_draggable(win, handle)


## The row with the close button, else the first label (the window title).
static func _title_bar(win: Control) -> Control:
	for b in win.find_children("*", "Button", true, false):
		if (b as Button).text.strip_edges() in CLOSE_TEXTS:
			return b.get_parent() as Control
	for l in win.find_children("*", "Label", true, false):
		if (l as Label).text.strip_edges() != "":
			return l as Control
	return null


static func _screen_size(win: Control) -> Vector2:
	var parent := win.get_parent() as Control
	return parent.size if parent else win.get_viewport_rect().size


## Long-pressing `handle` and then moving drags `win`.
static func make_draggable(win: Control, handle: Control) -> void:
	win.set_meta("coc1_draggable", true)
	# Everything between the title and the window lets the press through to the window
	var n: Control = handle
	while n != null and n != win:
		if n.mouse_filter != Control.MOUSE_FILTER_PASS:
			n.mouse_filter = Control.MOUSE_FILTER_PASS
		n = n.get_parent() as Control
	# So do the title's own spacers and labels; only its buttons and fields keep their clicks
	for c in handle.find_children("*", "Control", true, false):
		if not (c is BaseButton or c is LineEdit):
			(c as Control).mouse_filter = Control.MOUSE_FILTER_PASS
	var state := {"down": false, "at": 0, "drag": false}
	win.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and (e as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			state["down"] = e.pressed and (e as InputEventMouseButton).position.y <= GRAB_HEIGHT
			state["drag"] = false
			state["at"] = Time.get_ticks_msec()
			if state["down"]:
				win.move_to_front()
		elif e is InputEventMouseMotion and state["down"]:
			if not state["drag"] and Time.get_ticks_msec() - int(state["at"]) >= LONG_PRESS_MS:
				state["drag"] = true
			if state["drag"]:
				move_by(win, (e as InputEventMouseMotion).relative)
	)


## Moves `win` by `delta`, keeping its title bar on the screen.
static func move_by(win: Control, delta: Vector2) -> void:
	var screen := _screen_size(win)
	var pos := win.position + delta
	pos.x = clampf(pos.x, 80.0 - win.size.x, screen.x - 80.0)
	pos.y = clampf(pos.y, 0.0, screen.y - 40.0)
	var moved := pos - win.position
	win.position = pos
	# A menu opened from the window moves with it (Server Manager > Tools, Debug 2: COC 3.6 and 3.7)
	if String(win.name).begins_with("ServerManager") and win.get_parent():
		for c in win.get_parent().get_children():
			if c is Control and c != win and c.name == &"ToolsMenuPopup":
				(c as Control).position += moved
