# Scripts/coc3/Coc37Files.gd
# COC 3.7 only (quest 37): file server. On PC 1 install the role, make the user folders and set share and
# NTFS permissions by group; on PC 2, as student1, save a file in Students and get refused at Faculty.
# Wrong permissions warn and can be fixed. COC_BaseScript creates this node in _apply_coc3_props.
extends "res://Scripts/coc3/Coc3Stage.gd"

const EXPLORER := preload("res://Scripts/coc1/Coc1Explorer.gd")
const ROWS := [
	"PC 1: Server Manager > Add roles: File Server",
	"PC 1: Tools > File and Storage Services > New Folder: Students, then Faculty",
	"PC 1: Open Students: share it, Change and Modify",
	"PC 1: Open Faculty: share it, No Access and No Access",
	"Exit the screen and go to PC 2. File Explorer > Network > PC_1 > Students > New Text Document",
	"PC 2: Open Faculty and see Access Denied",
]
const SHARE_LEVELS := ["No Access", "Read", "Change", "Full Control"]
const NTFS_LEVELS := ["No Access", "Read", "Modify", "Full Control"]
const FOLDERS := ["Students", "Faculty"]

var role_done := false
var made := {}                  # folder name: true
var set_right := {}             # folder name: its permissions match the job
var file_saved := false
var refused_seen := false

var _manager: Node = null
var _client: Node = null


func setup(h: Node) -> void:
	setup_stage(h, "COC 3.7", ROWS)
	refresh_tracker()
	aim()
	open_pc.call_deferred(1)


func row_done(i: int) -> bool:
	return [role_done, made.size() == 2, set_right.get("Students", false), set_right.get("Faculty", false), file_saved, refused_seen][i]


func server_ready() -> bool:
	return role_done and made.size() == 2 and set_right.get("Students", false) and set_right.get("Faculty", false)


func next_pc() -> int:
	return 2 if server_ready() else 1


func idle_text() -> String:
	if not server_ready():
		return "Next: go to PC 1, the server, and set up the shared folders."
	return "Next: go to PC 2 and test the folders as student1."


func new_role() -> Array:
	return ["File Server", "A file server keeps shared folders in one place, with permissions for each group."]


func installed_roles() -> Array:
	return ["Web Server (IIS)"]


func on_role_installed() -> void:
	role_done = true
	_job_progress()


func tool_entries() -> Array:
	return [["ToolsFiles", "🗂 File and Storage Services", open_manager]]


func tool_visible(_id: String) -> bool:
	return role_done


func _job_progress() -> void:
	progress()
	finish_when_done(37, "COC 3.7 COMPLETED!", "Task: File Server & Permissions\nStatus: SUCCESS!\n\nInstalled the file server, created the user folders, set share and NTFS permissions by group, and proved them from PC 2 as student1.")


# ------------------------------------------------------------------------------
# PC 1
# ------------------------------------------------------------------------------

func open_manager() -> void:
	_manager = EXPLORER.open(pc_root(1), "COC37_Files", "File and Storage Services", {
		"places": {"shares": {"path": ["PC_1", "C:", "Shares"], "up": ""}},
		"items": func(_place: String) -> Array:
			var rows: Array = []
			for folder in FOLDERS:
				if made.has(folder):
					rows.append([folder, "File folder", "Shared" if set_right.get(folder, false) else "Not shared", "folder"])
			return rows,
		"on_open": func(_action: String, item_name: String): _open_props(item_name),
		"nav": [["NavShares", "  📁 Shares", "shares"]],
		"buttons": [["NewFolder", "New Folder", func(_ex): _open_new_folder(), true]],
		"start": "shares",
	})


func _refresh_folders() -> void:
	if _manager and is_instance_valid(_manager):
		_manager.refresh()


func _open_new_folder() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC37_NewFolder", "New Folder", Vector2(400, 220))
	var field := form_field(body, "Folder name in C:\\Shares:", "FolderName")
	var note := form_note(body)
	form_button(body, "Create", "FolderOK").pressed.connect(func():
		var folder := field.text.strip_edges().capitalize()
		if not folder in FOLDERS:
			note.text = "The job needs two folders: Students and Faculty."
			return
		made[folder] = true
		UI.success(screen.get_node("COC37_NewFolder"), "The folder %s was created." % folder)
		_refresh_folders()
		_job_progress()
	)


func _open_props(folder: String) -> void:
	if too_early(2 if folder == "Students" else 3):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC37_Props", "%s Properties" % folder, Vector2(470, 370))
	body.add_child(UI.label("C:\\Shares\\%s" % folder, 13))
	var share_on := form_check(body, "Share this folder", "ShareOn")
	var share := form_choice(body, "Share permission for the Students group:", "SharePerm", SHARE_LEVELS)
	var ntfs := form_choice(body, "NTFS permission for the Students group:", "NtfsPerm", NTFS_LEVELS)
	var note := form_note(body)
	form_button(body, "OK", "PropsOK").pressed.connect(func():
		var problem := _permission_problem(folder, share_on.button_pressed, SHARE_LEVELS[share.selected], NTFS_LEVELS[ntfs.selected])
		note.text = problem
		set_right[folder] = problem == ""
		if problem == "":
			UI.success(screen.get_node("COC37_Props"), "The sharing and permissions of %s are set." % folder)
			_refresh_folders()
			_job_progress()
	)


func _permission_problem(folder: String, shared: bool, share_level: String, ntfs_level: String) -> String:
	if not shared:
		return "The folder is not shared yet, so nobody can reach it over the network."
	if folder == "Faculty":
		if share_level != "No Access" or ntfs_level != "No Access":
			return "Students must not open Faculty: give the group No Access in both lists."
		return ""
	if share_level == "Full Control" or ntfs_level == "Full Control":
		return "Full Control also lets students change the permissions. Give only what they need."
	if share_level != "Change" or ntfs_level != "Modify":
		return "Students must save files here: Change on the share and Modify on NTFS."
	return ""


# ------------------------------------------------------------------------------
# PC 2
# ------------------------------------------------------------------------------

func pc2_entries() -> Array:
	return [["⬛", "Command Prompt", func(): open_cmd()]]


func open_files(screen: Control) -> bool:
	if screen.name != &"PC2MonitorRoot":
		return false
	if too_early(4):
		return true
	_client = EXPLORER.open(screen, "COC37_Explorer", "File Explorer", {
		"places": {
			"pc": {"path": ["This PC"], "up": ""},
			"c": {"path": ["This PC", "Local Disk (C:)"], "up": "pc"},
			"net": {"path": ["Network"], "up": ""},
			"server": {"path": ["Network", "PC_1"], "up": "net"},
			"students": {"path": ["Network", "PC_1", "Students"], "up": "server"},
			"faculty": {"path": ["Network", "PC_1", "Faculty"], "up": "server"},
		},
		"items": _client_items,
		"on_open": _client_open,
		"on_enter": func(place: String):
			if place == "faculty":
				host._show_free_toast("student1 should not see this. Fix the Faculty permissions on the server.", 3.5, screen),
		"nav": [["NavPC", "  🖥 This PC", "pc"], ["NavNet", "  🌐 Network", "net"]],
		"buttons": [["SaveFile", "New Text Document", func(ex): _save_file(ex), true, func(ex): return ex.place == "students" and not file_saved]],
		"start": "net",
	})
	return true


func _client_items(place: String) -> Array:
	match place:
		"pc":
			return [["Local Disk (C:)", "Local Disk", "96 GB free of 120 GB", "c"]]
		"c":
			return [["Program Files", "File folder", "", "file"], ["Users", "File folder", "", "file"], ["Windows", "File folder", "", "file"]]
		"net":
			return [["PC_1", "Computer", "", "server"]]
		"server":
			var students := "students" if set_right.get("Students", false) else "no_path"
			var faculty := "denied" if set_right.get("Faculty", false) else ("faculty" if made.has("Faculty") else "no_path")
			return [["Students", "Shared folder", "", students], ["Faculty", "Shared folder", "", faculty]]
		"students":
			var files := [["Welcome.txt", "Text Document", "1 KB", "file"]]
			if file_saved:
				files.append(["student1 notes.txt", "Text Document", "1 KB", "file"])
			return files
		"faculty":
			return [["Exam answers.xlsx", "Spreadsheet", "24 KB", "file"]]
	return []


func _client_open(action: String, item_name: String) -> void:
	var screen := pc_root(2)
	match action:
		"denied":
			if too_early(5):
				return
			_notice(screen, "You don't have permission to access \\\\PC_1\\%s.\nAsk your network administrator for access." % item_name)
			if not refused_seen:
				refused_seen = true
				_job_progress()
		"no_path":
			_notice(screen, "Windows cannot access \\\\PC_1\\%s.\nCheck the share and its permissions on the server." % item_name)
		_:
			host._show_free_toast("%s is not needed for this job." % item_name, 2.5, screen)


func _notice(screen: Control, text: String) -> void:
	var body := form(screen, "COC37_Message", "Network Error", Vector2(460, 190))
	var line := UI.label(text, 13)
	line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_child(line)
	form_button(body, "OK", "MessageOK").pressed.connect(func(): screen.get_node("COC37_Message").queue_free())


func _save_file(ex: Node) -> void:
	file_saved = true
	ex.refresh()
	_job_progress()
