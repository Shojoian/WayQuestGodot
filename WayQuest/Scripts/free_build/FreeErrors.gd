# Scripts/free_build/FreeErrors.gd
# Free Build only: PC 1 and PC 2 answer like real PCs when something is wrong.
#   - Network and IP: an address, mask, gateway or DNS server that is not valid, an address another PC
#     has, no DHCP server (169.254...), another subnet.
#   - Login and permission: a standard user doing administrator work (a wrong domain account is refused
#     by the sign-in window itself).
#   - Apps and services: a name the DNS server cannot give, a server that is off.
#   - Power and boot: no power from the UPS, a PC that was switched off without shutting down.
# The missions' windows are reused as they are: this looks at what was typed before their OK runs.
# FreePcs creates it; the server tools' own errors are in FreeServerJobs.
extends Node

const APIPA := "169.254.77.12"
const SERVER := "192.168.2.2"
## Command Prompt lines only an administrator may run (PC 2 is used by student1).
const ADMIN_ONLY := ["sfc", "chkdsk c: /f", "chkdsk /f", "net user", "net stop", "net start", "diskpart", "bcdedit", "dism"]
const NOT_SHUT_DOWN := "Recovery\n\nThe computer was not shut down correctly:\nit lost power while it was on.\n\nChecking the disk for errors..."

var stage: Node          # FreePcs
var host: Node
var _was_on := {1: false, 2: false}
var _lost_power := {1: false, 2: false}      # switched off without Shut Down: the next start says so


func setup(s: Node) -> void:
	stage = s
	host = s.host


# ------------------------------------------------------------------------------
# Network and IP
# ------------------------------------------------------------------------------

## The address a lab PC really has now: what was typed (PC 1), what DHCP gave (PC 2) or, when PC 2 asked
## and no DHCP server answered, the 169.254 address a PC gives itself.
func address(pc: int) -> String:
	if pc == 1:
		return Global.pc1_ip if Global.pc1_ip != "" else SERVER
	if Global.pc2_ip != "":
		return Global.pc2_ip
	return APIPA if Global.pc2_dhcp_enabled else "192.168.2.3"


## The two lab PCs are on one network: the same first three numbers (mask 255.255.255.0).
func same_network() -> bool:
	return address(1).get_basename() == address(2).get_basename() and address(1) != address(2)


static func valid_ip(text: String) -> bool:
	var parts := text.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		if not p.is_valid_int() or p.length() > 3 or int(p) < 0 or int(p) > 255 or p.begins_with("+") or p.begins_with("-"):
			return false
	return int(parts[0]) >= 1 and int(parts[0]) <= 223


static func valid_mask(text: String) -> bool:
	var bits := 0
	var parts := text.split(".")
	if parts.size() != 4:
		return false
	for p in parts:
		if not p.is_valid_int() or int(p) < 0 or int(p) > 255:
			return false
		bits = bits * 256 + int(p)
	# ones first, then zeros
	var inverse := 0xFFFFFFFF - bits
	return bits != 0 and (inverse & (inverse + 1)) == 0


## What Windows would say about these IPv4 settings ("" when they are fine). `other` is the address of
## the other lab PC.
static func ip_problem(ip: String, mask: String, gateway: String, dns: String, other: String) -> String:
	if ip == "":
		return "The adapter requires at least one IP address. Please enter one."
	if not valid_ip(ip):
		return "%s is not a valid IP address. Use four numbers from 0 to 255, such as 192.168.2.2." % ip
	if not valid_mask(mask):
		return "The subnet mask is not valid. For this network use 255.255.255.0."
	var last := int(ip.get_extension())
	if mask == "255.255.255.0" and last == 0:
		return "The IP address and subnet mask do not go together: %s is the address of the network itself." % ip
	if mask == "255.255.255.0" and last == 255:
		return "The IP address and subnet mask do not go together: %s is the broadcast address." % ip
	if gateway != "" and not valid_ip(gateway):
		return "%s is not a valid default gateway." % gateway
	if gateway != "" and mask == "255.255.255.0" and gateway.get_basename() != ip.get_basename():
		return "The default gateway is not on the same network segment (subnet) as the IP address."
	if dns != "" and not valid_ip(dns):
		return "%s is not a valid DNS server address." % dns
	if ip == other:
		return "IP address conflict: another computer on this network has the same IP address (%s)." % ip
	return ""


## Each frame: the IPv4 windows that opened get their check in front of their OK.
func step() -> void:
	_watch_power()
	var one = host.get("pc1_ipv4_props_dialog")
	if one != null and is_instance_valid(one) and not one.has_meta("free_checked"):
		one.set_meta("free_checked", true)
		_guard(one, func() -> String:
			var f: Array = one.find_children("*", "LineEdit", true, false).map(func(e): return (e as LineEdit).text.strip_edges())
			return ip_problem(f[0], f[1], f[2], f[3], address(2)))
	var screen: Control = stage.pc_root(2)
	var two := screen.get_node_or_null("PC2IPv4PropsDialog") if screen else null
	if two != null and not two.has_meta("free_checked"):
		two.set_meta("free_checked", true)
		_guard(two, func() -> String:
			var dns: String = (two.find_children("*", "LineEdit", true, false)[0] as LineEdit).text.strip_edges()
			if dns != "" and not valid_ip(dns):
				return "%s is not a valid DNS server address." % dns
			if stage.link_ok(2) and not server_on():
				return "No DHCP server answered: PC 1, the server, is off."
			if stage.link_ok(2) and not stage.link_ok(1):
				return "No DHCP server answered: PC 1's network cable is unplugged."
			return "")


## The window's OK button runs `check` first: a problem is shown and the window stays as it is.
func _guard(window: Node, check: Callable) -> void:
	for b in window.find_children("*", "Button", true, false):
		var ok := b as Button
		if ok is CheckBox or ok.text.strip_edges() != "OK":
			continue
		for c in ok.pressed.get_connections():
			var original: Callable = c["callable"]
			ok.pressed.disconnect(original)
			ok.pressed.connect(func():
				var problem: String = check.call()
				if problem != "":
					GameAudio.play("error", -8.0)
					stage.jobs.show_error("Network Connections", problem)
				else:
					original.call()
			)


# ------------------------------------------------------------------------------
# Login and permission
# ------------------------------------------------------------------------------

## Command Prompt on PC 2 (student1): administrator work is refused. "" lets the line through.
func cmd_refusal(pc: int, line: String) -> String:
	if pc != 2:
		return ""
	for word in ADMIN_ONLY:
		if line == word or line.begins_with(word + " "):
			return "Access is denied. You must be an administrator running an elevated command prompt to do this.\n"
	return ""


# ------------------------------------------------------------------------------
# Apps and services
# ------------------------------------------------------------------------------

func server_on() -> bool:
	return host._get_pc_power(1)


## Why PC 2 cannot use PC 1's services by name now ("" when it can).
func name_problem() -> String:
	if not server_on():
		return "PC_1 did not answer. Check that the server is turned on."
	if not stage.link_ok(1):
		return "PC_1 did not answer. Check the server's network cable."
	if not same_network():
		return "PC_1 did not answer: PC 2 (%s) is not on the server's network (%s)." % [address(2), address(1)]
	if Global.pc2_dns != "" and Global.pc2_dns != address(1):
		return "The name could not be found: PC 2's DNS server is %s, not the server %s." % [Global.pc2_dns, address(1)]
	return ""


# ------------------------------------------------------------------------------
# Power and boot
# ------------------------------------------------------------------------------

## A lab PC that goes off without Shut Down (its UPS or its power button) was not shut down correctly.
func _watch_power() -> void:
	for pc in [1, 2]:
		var on: bool = host._get_pc_power(pc)
		if _was_on[pc] and not on and not stage.shutting_down == pc:
			_lost_power[pc] = true
		if on and stage.shutting_down == pc:
			stage.shutting_down = 0
		_was_on[pc] = on


## Pages shown before the boot screens (Coc4Job._boot_screens): the recovery message, once.
func boot_pages(pc: int) -> Array:
	if not _lost_power.get(pc, false):
		return []
	_lost_power[pc] = false
	return [["recovery", NOT_SHUT_DOWN]]


## Why a lab PC cannot be turned on ("" when it can).
func power_problem(pc: int) -> String:
	return "" if host._get_ups_power(pc) else "PC %d has no power. Turn on UPS%d first." % [pc, pc]
