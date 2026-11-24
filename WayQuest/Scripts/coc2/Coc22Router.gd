# Scripts/coc2/Coc22Router.gd
# COC 2.2 only: the router pages the job still needs. WAN (Static, with the ISP's details on the page)
# and Security (firewall on, remote management off, new admin password). The CMD check waits for both.
# COC_BaseScript creates this node in _apply_coc2_props and adds the pages in _render_waysbrowser_page.
extends Node

const ISP := {"ip": "203.0.113.10", "mask": "255.255.255.0", "gateway": "203.0.113.1", "dns": "8.8.8.8"}

var wan_done := false
var security_done := false
var _host: Node = null
var _wan_values := {"type": 0, "ip": "", "mask": "", "gateway": "", "dns": ""}
var _drafts := {}          # what is typed but not saved yet: kept when the player looks at another page
var _firewall := false
var _remote := true


func setup(host: Node) -> void:
	_host = host


## The RJ45 the player carries sits in the fist instead of floating by the camera.
func holding_cable() -> bool:
	var cm := _host.get_node_or_null("CableManager")
	return cm != null and cm.held_connector != null and is_instance_valid(cm.held_connector)


## The plug lies on the thumb and the hand is lifted above the dialog box (inside the fist none of it showed).
const PLUG_ON_THUMB := Vector3(-0.06, 0.02, 0.02)      # socket space
const PLUG_ENLARGE := 1.3
const PLUG_RAISE := Vector3(-0.04, 0.12, -0.02)

var _raised := false
var _plug_state := []
var _table2_shown := false

func _process(_delta: float) -> void:
	# The run to table 2 is the work of COC 2.1: it is there from the start
	if not _table2_shown:
		_table2_shown = true
		var socket: Node3D = _host.coc2_table2_cable()
		if socket:
			_host.show_coc2_table2_cable(socket)
	# Each end going in plays the same hand motion as inserting the USB drive
	var cm := _host.get_node_or_null("CableManager")
	var state := [cm.current_state if cm else 0, _host.rj45_main_router_plugged, _host.rj45_main_pc_plugged]
	if not _plug_state.is_empty() and state != _plug_state:
		_host._arm_action(&"Insert")
	_plug_state = state
	var arms = _host.get("_arms_node")
	if arms == null or not arms.has_method("hold_item"):
		return
	if not holding_cable():
		if _raised:
			_raised = false
			arms.hold_raise = Vector3.ZERO
			_host.coc_prompt_text = ""
		return
	_raised = true
	arms.hold_raise = PLUG_RAISE
	# The dialog box says which end is next, until the player aims at that socket
	if _host.hovered_server_button in ["ROUTER_RJ45_SOCKET", "PC_MAIN_RJ45_SOCKET"]:
		_host.coc_prompt_text = ""
	elif not _host.rj45_main_router_plugged:
		_host.coc_prompt_text = "Next: plug the cable into the router (Point A)."
	else:
		_host.coc_prompt_text = "Next: plug the other end into the PC socket (Point B)."
	var plug: Node3D = _host.get_node("CableManager").held_connector
	if plug.has_meta("coc22_in_hand"):
		return
	plug.set_meta("coc22_in_hand", true)
	arms.hold_item(plug, "lan_cable")
	plug.transform = Transform3D(plug.transform.basis * PLUG_ENLARGE, plug.position + PLUG_ON_THUMB)


func all_done() -> bool:
	return wan_done and security_done


## CMD asked before the router is finished: a short reminder instead of the result.
func blocked_message() -> String:
	if not wan_done:
		return "Set up the WAN page on the router first."
	return "Finish the Security page on the router first."


func add_pages(nav: VBoxContainer, body: PanelContainer) -> void:
	var wan_btn := Button.new()
	wan_btn.text = " WAN Setup "
	wan_btn.name = "PageWAN"
	nav.add_child(wan_btn)
	var sec_btn := Button.new()
	sec_btn.text = " Security "
	sec_btn.name = "PageSecurity"
	nav.add_child(sec_btn)
	wan_btn.pressed.connect(_show_wan.bind(body))
	sec_btn.pressed.connect(_show_security.bind(body))


func _page(body: PanelContainer, title: String) -> VBoxContainer:
	for c in body.get_children():
		c.queue_free()
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	body.add_child(v)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.add_theme_color_override("font_color", Color(1.0, 0.85, 0.2))
	v.add_child(t)
	v.add_child(HSeparator.new())
	return v


func _field(grid: GridContainer, label: String, value: String, field_name: String) -> LineEdit:
	var l := Label.new()
	l.text = label
	grid.add_child(l)
	var e := LineEdit.new()
	e.name = field_name
	e.text = _drafts.get(field_name, value)
	e.text_changed.connect(func(t): _drafts[field_name] = t)
	e.custom_minimum_size.x = 240
	grid.add_child(e)
	return e


func _message(v: VBoxContainer) -> Label:
	var m := Label.new()
	m.name = "Message"
	m.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	m.add_theme_font_size_override("font_size", 12)
	v.add_child(m)
	return m


func _result(m: Label, text: String, ok: bool) -> void:
	m.text = text
	m.add_theme_color_override("font_color", Color(0.3, 0.95, 0.4) if ok else Color(1.0, 0.4, 0.4))


func _show_wan(body: PanelContainer) -> void:
	if _host.is_coc2_2 and _host._too_early(5):
		return
	var v := _page(body, "Network → WAN Setup")
	var note := Label.new()
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.add_theme_font_size_override("font_size", 12)
	note.text = "ISP job sheet: Static IP %s, mask %s
Gateway %s, DNS %s" % [ISP["ip"], ISP["mask"], ISP["gateway"], ISP["dns"]]
	v.add_child(note)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	var l := Label.new()
	l.text = "Connection Type:"
	grid.add_child(l)
	var kind := OptionButton.new()
	kind.name = "WanType"
	kind.add_item("Dynamic IP (DHCP)")
	kind.add_item("Static IP")
	kind.add_item("PPPoE")
	kind.select(_drafts.get("WanType", _wan_values["type"]))
	kind.item_selected.connect(func(i): _drafts["WanType"] = i)
	grid.add_child(kind)
	var ip := _field(grid, "WAN IP Address:", _wan_values["ip"], "WanIP")
	var mask := _field(grid, "Subnet Mask:", _wan_values["mask"], "WanMask")
	var gw := _field(grid, "Default Gateway:", _wan_values["gateway"], "WanGateway")
	var dns := _field(grid, "DNS Server:", _wan_values["dns"], "WanDNS")
	var msg := _message(v)
	var save := Button.new()
	save.name = "SaveWAN"
	save.text = " Save Settings "
	save.custom_minimum_size = Vector2(140, 36)
	save.pressed.connect(func():
		_wan_values = {"type": kind.selected, "ip": ip.text.strip_edges(), "mask": mask.text.strip_edges(), "gateway": gw.text.strip_edges(), "dns": dns.text.strip_edges()}
		var ok: bool = kind.selected == 1 and _wan_values["ip"] == ISP["ip"] and _wan_values["mask"] == ISP["mask"] and _wan_values["gateway"] == ISP["gateway"] and _wan_values["dns"] == ISP["dns"]
		wan_done = ok
		_host._coc2_2_tasks_status[6] = ok
		_host._update_task_tracker_coc2_2()
		_result(msg, "✓ WAN settings applied. Internet link is up." if ok else "⚠️ Check the ISP job sheet: Static IP, with its address, mask, gateway and DNS.", ok)
	)
	v.add_child(save)


func _show_security(body: PanelContainer) -> void:
	if _host.is_coc2_2 and _host._too_early(6):
		return
	var v := _page(body, "Security → Firewall & Administration")
	var fw := CheckBox.new()
	fw.name = "Firewall"
	fw.text = " Enable SPI Firewall"
	fw.button_pressed = _firewall
	fw.toggled.connect(func(on): _firewall = on)
	v.add_child(fw)
	var remote := CheckBox.new()
	remote.name = "Remote"
	remote.text = " Allow remote management from the internet (WAN)"
	remote.button_pressed = _remote
	remote.toggled.connect(func(on): _remote = on)
	v.add_child(remote)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 16)
	v.add_child(grid)
	var pw := _field(grid, "New Admin Password:", "", "AdminPassword")
	pw.secret = true
	var msg := _message(v)
	var save := Button.new()
	save.name = "SaveSecurity"
	save.text = " Save Settings "
	save.custom_minimum_size = Vector2(140, 36)
	save.pressed.connect(func():
		_firewall = fw.button_pressed
		_remote = remote.button_pressed
		var new_pw := pw.text.strip_edges()
		var problem := ""
		if not _firewall:
			problem = "Turn the firewall on."
		elif _remote:
			problem = "Turn remote management off: nobody on the internet should reach this page."
		elif new_pw.length() < 8 or new_pw == "admin":
			problem = "Replace the default admin password with one of at least 8 characters."
		security_done = problem == ""
		_host._coc2_2_tasks_status[7] = security_done
		_host._update_task_tracker_coc2_2()
		_result(msg, "✓ Security settings applied." if security_done else "⚠️ " + problem, security_done)
	)
	v.add_child(save)
