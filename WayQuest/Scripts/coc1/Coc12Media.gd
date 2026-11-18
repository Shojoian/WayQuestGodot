# Scripts/coc1/Coc12Media.gd
# COC 1.2 only: the customised installer pack. Once Rufus has made the USB bootable, the Drivers_Apps
# folder (driver and application installers) is copied onto it in File Explorer: select it, Copy,
# open WaysOS_BOOT (E:), Paste. COC 1.5 installs from this pack, so the USB can only be verified in
# This PC once it is there.
# COC_BaseScript creates this node in _setup_coc1_2_environment; no other mission or mode loads it.
extends Node

const PACK_FILES := [
	["Display_Driver_GPU.exe", "412 MB"],
	["Network_Driver_LAN.exe", "38 MB"],
	["Audio_Driver_HD.exe", "96 MB"],
	["WaysOffice_Setup.exe", "1.9 GB"],
	["WinArchiver_Setup.exe", "4 MB"],
]
var pack_copied := false

var _host: Node = null


func setup(host: Node) -> void:
	_host = host


## Desktop icon for COC 1.2, added next to This PC / Downloads / Rufus.
func add_desktop_icons(container: Control, root: Control) -> void:
	var pack_icon: Button = _host._create_pc2_desktop_icon("Drivers_Apps", "res://assets/installer_icon.png")
	container.add_child(pack_icon)
	pack_icon.pressed.connect(func(): _open_pack_window(root))


## This PC asks before verifying the USB. False (with a message) while the pack is missing.
func can_verify(root: Control) -> bool:
	if pack_copied:
		return true
	_host._show_free_toast("Copy the Drivers_Apps installer pack to the USB (E:) first, so COC 1.5 can install from it.", 3.5, root)
	return false


# ------------------------------------------------------------------------------
# Drivers_Apps installer pack, in the COC 1 File Explorer (Coc1Explorer)
# ------------------------------------------------------------------------------

# Open C:\Setup, select the Drivers_Apps folder (or Select all), Copy, go to WaysOS_BOOT (E:) and Paste.
const EXPLORER := preload("res://Scripts/coc1/Coc1Explorer.gd")
const EXPLORER_PLACES := {
	"pc": {"path": ["This PC"], "up": ""},
	"c": {"path": ["This PC", "Local Disk (C:)"], "up": "pc"},
	"setup": {"path": ["This PC", "Local Disk (C:)", "Setup"], "up": "c"},
	"pack": {"path": ["This PC", "Local Disk (C:)", "Setup", "Drivers_Apps"], "up": "setup"},
	"usb": {"path": ["This PC", "WaysOS_BOOT (E:)"], "up": "pc"},
	"usb_pack": {"path": ["This PC", "WaysOS_BOOT (E:)", "Drivers_Apps"], "up": "usb"},
}

var _clipboard: Array = []       # [place, names] after Copy
var _copying := false


## The items shown in a place: [name, type, size, place it opens ("" for a file)].
func explorer_items(place: String) -> Array:
	match place:
		"pc":
			return [["Local Disk (C:)", "Local Disk", "102 GB free of 120 GB", "c"], [usb_label(), "USB Drive", "14 GB", "usb"]]
		"c":
			return [["Program Files", "File folder", "", ""], ["Setup", "File folder", "", "setup"], ["Users", "File folder", "", ""], ["Windows", "File folder", "", ""]]
		"setup":
			return [["Drivers_Apps", "File folder", "", "pack"]]
		"pack", "usb_pack":
			var files := []
			for f in PACK_FILES:
				files.append([f[0], "Application", f[1], ""])
			return files
		"usb":
			if not _host._usb_is_bootable:
				return []
			var boot := [["boot", "File folder", "", ""], ["efi", "File folder", "", ""], ["sources", "File folder", "", ""], ["autorun.inf", "Setup Information", "1 KB", ""], ["bootmgr", "System file", "405 KB", ""], ["setup.exe", "Application", "92 KB", ""]]
			if pack_copied:
				boot.insert(3, ["Drivers_Apps", "File folder", "", "usb_pack"])
			return boot
	return []


func usb_label() -> String:
	return "WaysOS_BOOT (E:)" if _host._usb_is_bootable else "USB Drive (E:)"


func _open_pack_window(root: Control) -> void:
	EXPLORER.open(root, "COC12_DriversApps", "File Explorer", {
		"places": EXPLORER_PLACES,
		"items": explorer_items,
		"on_open": func(_action: String, item_name: String): _host._show_free_toast("%s is not needed now: copy the installer pack to the USB." % item_name, 2.5, root),
		"nav": [["NavPC", "  🖥 This PC", "pc"], ["NavC", "      💽 Local Disk (C:)", "c"], ["NavSetup", "          📁 Setup", "setup"], ["NavUSB", "      🔌 WaysOS_BOOT (E:)", "usb"]],
		"buttons": [
			["CopyButton", "📋 Copy", func(ex): _copy(ex), false, func(ex): return not ex.selected.is_empty()],
			["PasteButton", "📥 Paste", func(ex): _paste(ex, root), false, func(ex): return not _clipboard.is_empty() and String(ex.place).begins_with("usb")],
		],
		"status": func(_ex): return ("📋 %d copied" % (_clipboard[1] as Array).size()) if not _clipboard.is_empty() else "",
		"multi": true,
		"start": "setup",
	})


func _copy(ex: Node) -> void:
	if ex.selected.is_empty():
		return
	_clipboard = [ex.place, (ex.selected as Array).duplicate()]
	GameAudio.play("tick", -6.0)
	ex.refresh()


func _paste(ex: Node, root: Control) -> void:
	if _clipboard.is_empty() or _copying:
		return
	if not _host._usb_is_bootable:
		_host._show_free_toast("Make the USB bootable first with Rufus. Formatting erases anything copied before it.", 3.5, root)
		return
	var from: String = _clipboard[0]
	var names: Array = _clipboard[1]
	var whole_folder: bool = from == "setup" and "Drivers_Apps" in names and ex.place == "usb"
	var all_files: bool = from == "pack" and names.size() == PACK_FILES.size() and ex.place == "usb_pack"
	if not (whole_folder or all_files):
		if from == "pack" and ex.place == "usb":
			_host._show_free_toast("COC 1.5 installs from E:\\Drivers_Apps. Copy the Drivers_Apps folder itself (in C:\\Setup) and paste it on E:.", 4.0, root)
		elif from == "pack":
			_host._show_free_toast("Select all %d installers before copying, so the pack is complete." % PACK_FILES.size(), 3.5, root)
		else:
			_host._show_free_toast("Copy the Drivers_Apps folder from C:\\Setup and paste it on WaysOS_BOOT (E:).", 3.5, root)
		return
	if pack_copied:
		_host._show_free_toast("The Drivers_Apps folder is already on the USB.", 2.5, root)
		return
	_copying = true
	var status := ex.win.find_child("Status", true, false) as Label
	var bar := ProgressBar.new()
	bar.name = "CopyBar"
	bar.custom_minimum_size.y = 14
	status.get_parent().add_child(bar)
	status.text = "Copying %d items to WaysOS_BOOT (E:)..." % PACK_FILES.size()
	var tw := create_tween()
	tw.tween_property(bar, "value", 100.0, 1.4)
	tw.tween_callback(func():
		_copying = false
		_mark_pack_copied(root)
		if is_instance_valid(bar):
			bar.queue_free()
		if is_instance_valid(ex):
			ex.refresh()
	)


func _mark_pack_copied(root: Control) -> void:
	if pack_copied:
		return
	pack_copied = true
	GameAudio.play("success", -8.0)
	_refresh_host()
	_host._show_free_toast("Installer pack copied to E:\\Drivers_Apps. Now verify the USB in This PC.", 3.5, root)


func _refresh_host() -> void:
	_host._update_task_tracker_coc1_2()
	_host._refresh_checklist_items_unified_active()
