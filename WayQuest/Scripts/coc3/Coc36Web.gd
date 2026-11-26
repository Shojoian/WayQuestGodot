# Scripts/coc3/Coc36Web.gd
# COC 3.6 only (quest 36): DNS and web server. On PC 1 install the Web Server (IIS) role, add the website
# and its DNS record; on PC 2 prove it with nslookup and the browser. The test fails until the server
# side is really done, which is the lesson. COC_BaseScript creates this node in _apply_coc3_props.
extends "res://Scripts/coc3/Coc3Stage.gd"

const SITE := "CircuitSite"
const WEB_NAME := "www.circuit.local"
const SERVER_IP := "192.168.2.2"
const ROWS := [
	"PC 1: Server Manager > Add roles: Web Server (IIS)",
	"PC 1: Tools > IIS Manager > Add Website: CircuitSite, port 80, host www.circuit.local",
	"PC 1: Tools > DNS Manager > New Host: www, 192.168.2.2",
	"Exit the screen and go to PC 2. Start > Command Prompt: nslookup www.circuit.local",
	"PC 2: Start > WaysBrowser: www.circuit.local",
]

var iis_installed := false
var site_done := false
var dns_done := false
var lookup_done := false
var browse_done := false


func setup(h: Node) -> void:
	setup_stage(h, "COC 3.6", ROWS)
	refresh_tracker()
	aim()
	open_pc.call_deferred(1)


func row_done(i: int) -> bool:
	return [iis_installed, site_done, dns_done, lookup_done, browse_done][i]


func server_ready() -> bool:
	return iis_installed and site_done and dns_done


func next_pc() -> int:
	return 2 if server_ready() else 1


func idle_text() -> String:
	if not server_ready():
		return "Next: go to PC 1, the server, and finish the jobs in Server Manager."
	return "Next: go to PC 2 and test the website."


func new_role() -> Array:
	return ["Web Server (IIS)", "Web servers host websites. IIS answers requests from browsers on port 80."]


func on_role_installed() -> void:
	iis_installed = true
	_job_progress()


func tool_entries() -> Array:
	return [["ToolsIIS", "🌐 Internet Information Services (IIS) Manager", open_iis], ["ToolsDNS", "🧭 DNS Manager", open_dns]]


func tool_visible(id: String) -> bool:
	return id != "ToolsIIS" or iis_installed


func _job_progress() -> void:
	progress()
	finish_when_done(36, "COC 3.6 COMPLETED!", "Task: DNS & Web Server\nStatus: SUCCESS!\n\nInstalled IIS, added the website, added the DNS record for www.circuit.local, and proved both from PC 2 with nslookup and the browser.")


# ------------------------------------------------------------------------------
# PC 1: website and DNS record
# ------------------------------------------------------------------------------

func open_iis() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC36_IIS", "Internet Information Services (IIS) Manager", Vector2(620, 380))
	body.add_child(UI.label("PC_1  >  Sites", 13))
	_fill_sites(form_list(body, "SiteList"))
	form_button(body, "Add Website", "AddWebsite").pressed.connect(_open_add_site)


func _fill_sites(list: VBoxContainer) -> void:
	clear(list)
	list.add_child(UI.label("Default Web Site     Port 80     Stopped", 12, UI.DIM))
	if site_done:
		list.add_child(UI.label("%s     %s:80     Started" % [SITE, WEB_NAME], 12))


func _open_add_site() -> void:
	if too_early(1):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC36_AddSite", "Add Website", Vector2(460, 370))
	var site := form_field(body, "Site name:", "SiteName")
	var path := form_field(body, "Physical path:", "SitePath", "C:\\inetpub\\wwwroot")
	var port := form_field(body, "Port:", "SitePort")
	var web := form_field(body, "Host name:", "SiteHost")
	var note := form_note(body)
	form_button(body, "OK", "SiteOK").pressed.connect(func():
		if site.text.strip_edges().to_lower() != SITE.to_lower():
			note.text = "The job sheet calls this site CircuitSite."
		elif path.text.strip_edges() == "":
			note.text = "A website needs a folder for its files."
		elif port.text.strip_edges() != "80":
			note.text = "Web pages use port 80 here."
		elif web.text.strip_edges().to_lower() != WEB_NAME:
			note.text = "The host name is the address people will type: www.circuit.local"
		else:
			site_done = true
			UI.success(screen.get_node("COC36_AddSite"), "The CircuitSite website was added on port 80.")
			var list := screen.find_child("SiteList", true, false) as VBoxContainer
			if list:
				_fill_sites(list)
			_job_progress()
	)


func open_dns() -> void:
	var screen := pc_root(1)
	var body := form(screen, "COC36_DNS", "DNS Manager", Vector2(620, 380))
	body.add_child(UI.label("PC_1  >  Forward Lookup Zones  >  circuit.local", 13))
	_fill_records(form_list(body, "RecordList"))
	form_button(body, "New Host (A)", "NewHost").pressed.connect(_open_new_host)


func _fill_records(list: VBoxContainer) -> void:
	clear(list)
	list.add_child(UI.label("(same as parent folder)     Name Server (NS)     pc1.circuit.local", 12, UI.DIM))
	list.add_child(UI.label("pc1     Host (A)     %s" % SERVER_IP, 12, UI.DIM))
	if dns_done:
		list.add_child(UI.label("www     Host (A)     %s" % SERVER_IP, 12))


func _open_new_host() -> void:
	if too_early(2):
		return
	var screen := pc_root(1)
	var body := form(screen, "COC36_NewHost", "New Host", Vector2(420, 280))
	var name_field := form_field(body, "Name (uses parent domain circuit.local):", "HostName")
	var ip := form_field(body, "IP address:", "HostIP")
	var note := form_note(body)
	form_button(body, "Add Host", "HostOK").pressed.connect(func():
		if name_field.text.strip_edges().to_lower() != "www":
			note.text = "Only the first part goes here: www. The zone adds circuit.local."
		elif ip.text.strip_edges() != SERVER_IP:
			note.text = "The website runs on the server, PC 1: 192.168.2.2"
		else:
			dns_done = true
			UI.success(screen.get_node("COC36_NewHost"), "The host record www.circuit.local was created.")
			var list := screen.find_child("RecordList", true, false) as VBoxContainer
			if list:
				_fill_records(list)
			_job_progress()
			if server_ready():
				host._show_free_toast("The server is ready. Leave this screen and test from PC 2.", 3.5, screen)
	)


# ------------------------------------------------------------------------------
# PC 2: the test
# ------------------------------------------------------------------------------

func pc2_entries() -> Array:
	return [["🌐", "WaysBrowser", func(): open_browser()], ["⬛", "Command Prompt", func(): open_cmd()]]


func open_browser() -> void:
	if too_early(4):
		return
	var screen := pc_root(2)
	host._open_waysbrowser_gui(screen)
	var address := screen.find_child("URLInput", true, false) as LineEdit
	if address:
		address.placeholder_text = "Type a web address"


func render_page(typed: String, panel: PanelContainer) -> bool:
	var url := typed.strip_edges().to_lower().trim_prefix("http://").trim_prefix("https://").trim_suffix("/")
	if url == "":
		return false
	var page := VBoxContainer.new()
	page.name = "BrowserPage"
	page.add_theme_constant_override("separation", 10)
	panel.add_child(page)
	if url == WEB_NAME and server_ready():
		page.add_child(UI.label("Circuit Technical School", 24))
		page.add_child(UI.label("Welcome to the school intranet.", 14))
		page.add_child(UI.label("Served by IIS on PC_1 (%s)" % SERVER_IP, 12, UI.DIM))
		if not browse_done:
			browse_done = true
			_job_progress()
		return true
	page.add_child(UI.label("This site can't be reached", 18))
	if url == WEB_NAME and not dns_done:
		page.add_child(UI.label("DNS could not find www.circuit.local. Check the record on the server.", 12, UI.DIM))
	elif url == WEB_NAME:
		page.add_child(UI.label("The name was found, but no website answered. Check IIS on the server.", 12, UI.DIM))
	elif url == SERVER_IP:
		page.add_child(UI.label("The site answers to its host name, not the address. Use www.circuit.local", 12, UI.DIM))
	else:
		page.add_child(UI.label("Check the address and try again.", 12, UI.DIM))
	return true


func run_cmd(line: String) -> String:
	if line == "nslookup " + WEB_NAME:
		if too_early(3):
			return "Finish the jobs on PC 1 first.\n"
		var out := "Server:  pc1.circuit.local\nAddress:  %s\n\n" % SERVER_IP
		if not dns_done:
			return out + "*** pc1.circuit.local can't find %s: Non-existent domain\n" % WEB_NAME
		if not lookup_done:
			lookup_done = true
			_job_progress()
		return out + "Name:    %s\nAddress:  %s\n" % [WEB_NAME, SERVER_IP]
	if line == "ping " + WEB_NAME:
		if dns_done:
			return "Reply from %s: bytes=32 time<1ms TTL=128\nReply from %s: bytes=32 time<1ms TTL=128\n" % [SERVER_IP, SERVER_IP]
		return "Ping request could not find host %s.\n" % WEB_NAME
	return ""
