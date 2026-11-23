# Scripts/ui/PcIcons.gd
# The WaysOS app icons (assets/Icons/PC) for the simulated PCs, found by the name the app shows:
# Start menus, desktop icons, the taskbar, Server Tools and the Tools menus use them in place of emoji.
# An app without a picture keeps its emoji.
extends RefCounted

const DIR := "res://assets/Icons/PC/"

## App name as shown (a leading emoji is ignored) : picture file.
const BY_LABEL := {
	"Settings": "settings", "Control Panel": "control_panel", "System Properties": "system_properties",
	"System Protection": "system_protection", "Windows Security": "windows_security",
	"Registry Editor": "registry_editor", "Windows Administrative Tools": "admin_tools",
	"Device Manager": "device_manager", "Windows Update": "windows_update",
	"Backup and Restore": "backup_restore", "This PC": "this_pc", "File Explorer": "file_explorer",
	"Downloads": "downloads", "Browser / Downloads": "downloads",
	"Command Prompt": "command_prompt", "Command Prompt (cmd.exe)": "command_prompt",
	"Run": "run", "Run... [Win + R]": "run", "Shut Down": "shut_down", "Power": "shut_down",
	"Recycle Bin": "recycle_bin",
	"Network Connections": "network_connections", "Wi-Fi Settings": "wifi_settings",
	"WaysBrowser": "waysbrowser", "WayBrowser": "waysbrowser", "Router Admin (192.168.1.1)": "router_admin",
	"Printers": "printers",
	"Server Tools": "server_tools", "Server Manager": "server_manager", "Add Roles and Features": "add_roles",
	"Active Directory Users and Computers": "ad_users", "DHCP": "dhcp",
	"IIS Manager": "iis_manager", "Internet Information Services (IIS) Manager": "iis_manager",
	"DNS Manager": "dns_manager", "File and Storage Services": "file_storage",
	"Print Management": "print_management", "Group Policy Management": "group_policy",
	"Server Health": "server_health",
	"WaysStress": "waysstress", "Device Test": "device_test", "Maintenance Schedule": "maintenance_schedule",
	"Event Viewer": "event_viewer", "Disk Cleanup": "disk_cleanup",
	"Defragment and Optimize Drives": "defragment", "Windows Memory Diagnostic": "memory_diagnostic",
	"Rufus": "rufus", "Rufus / USB Tool": "rufus", "Software Suite": "waysoffice_setup",
	"WaysOffice Setup": "waysoffice_setup", "Drivers Folder": "file_explorer", "Drivers_Apps": "file_explorer",
	"Job Sheet": "job_sheet", "Complete Assessment": "job_sheet", "Job Report": "job_report",
	# Free Build Start menu folders
	"System": "admin_tools", "Network": "network_connections", "Files": "file_explorer",
}

static var _cache := {}


## The app's picture, or null when it has none (the caller keeps its emoji).
static func for_label(label: String) -> Texture2D:
	var file: String = BY_LABEL.get(name_of(label), "")
	if file == "":
		return null
	if not _cache.has(file):
		var path := DIR + file + ".png"
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]


## The name without a leading emoji or symbol: "🌐 IIS Manager" -> "IIS Manager".
static func name_of(label: String) -> String:
	var s := label.strip_edges()
	var i := 0
	while i < s.length() and (s.unicode_at(i) > 127 or s[i] == " " or s[i] == "\n"):
		i += 1
	return s.substr(i).strip_edges()


## Puts the app's picture on a list button and leaves only its name as text. False when it has none.
static func apply(b: Button, label: String, px: int = 22) -> bool:
	var tex := for_label(label)
	if tex == null:
		return false
	b.icon = tex
	b.expand_icon = false           # icon_max_width keeps it at px; expand would shrink it beside long names
	b.add_theme_constant_override("icon_max_width", px)
	b.text = "  " + name_of(label)
	return true


## A tile or a desktop-style button: the picture above the name (or the picture alone when `name` is false).
static func apply_tile(b: Button, label: String, px: int = 40, with_name: bool = true) -> bool:
	var tex := for_label(label)
	if tex == null:
		return false
	b.icon = tex
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", px)
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP if with_name else VERTICAL_ALIGNMENT_CENTER
	b.text = name_of(label) if with_name else ""
	if with_name:      # a little room above the picture, or it touches the tile's top edge
		for state in ["normal", "hover", "pressed", "focus", "disabled"]:
			var sb := b.get_theme_stylebox(state)
			if sb:
				sb = sb.duplicate()
				sb.content_margin_top = maxf(sb.content_margin_top, 12.0)
				b.add_theme_stylebox_override(state, sb)
	return true
