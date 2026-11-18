# Scripts/coc4/Coc4Settings.gd
# COC 4.3 and 4.7 only: the same Settings and WaysUpdate windows as COC 1.5, and its real restart.
extends "res://Scripts/coc1/Coc15Setup.gd"

var on_restarted := Callable()


func _welcome_name() -> String:
	return "circuit\\student1"


func _refresh_host() -> void:
	pass


func _finish_after_restart(_root: Control) -> void:
	if on_restarted.is_valid():
		on_restarted.call()


## COC 4.3 goes to Windows Security from the same Update & Security page.
func _open_waysupdate(root: Control, at: Vector2 = Vector2(-1, -1)) -> void:
	if not _host.is_coc4_3:
		super._open_waysupdate(root, at)
		return
	var win := _light_window(root, "COC43_UpdateSecurity", "Settings", Vector2(660, 430), at)
	var body := win.get_meta("body") as VBoxContainer
	var split := HBoxContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 14)
	body.add_child(split)
	var side := VBoxContainer.new()
	side.custom_minimum_size.x = 190
	side.add_theme_constant_override("separation", 2)
	split.add_child(side)
	side.add_child(UI.label("  Update & Security", 13))
	for item in ["🔄  WaysUpdate", "🛡  Windows Security", "⬆  Backup", "🔧  Troubleshoot", "↺  Recovery"]:
		var picked: bool = "Security" in item
		var b := _flat_button(item, UI.TEXT, UI.SELECT if picked else Color(0, 0, 0, 0), 13)
		b.custom_minimum_size.y = 30
		side.add_child(b)
	var page := VBoxContainer.new()
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 8)
	split.add_child(page)
	page.add_child(UI.label("Windows Security", 20))
	var text := UI.label("Windows Security is your home to view and manage the security and health of your device.", 13)
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	page.add_child(text)
	var open := _flat_button("Open Windows Security", Color.WHITE, UI.ACCENT, 13)
	open.name = "OpenSecurity"
	open.alignment = HORIZONTAL_ALIGNMENT_CENTER
	open.custom_minimum_size = Vector2(190, 34)
	open.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	open.pressed.connect(func():
		win.queue_free()
		_host._open_coc4_3_windows_security_window(root)
	)
	page.add_child(open)
