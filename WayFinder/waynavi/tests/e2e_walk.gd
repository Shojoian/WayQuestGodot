extends Node
## End-to-end walk through the real WayNavi scene (autoloads and all): picks a
## destination, feeds the route's fixes one a second as phone GPS, and checks
## the walkway magnet, rerouting, the follow camera's auto-resume and the
## arrival popup.
##
##   godot --headless --path <project> res://waynavi/tests/e2e_walk.tscn
##
## Exit code 0 = every check passed, 1 = at least one failed.

const SCENE := "res://waynavi/scenes/waynavi.tscn"
const DEST := "Values Education Building"
## Route fixes from walk_route.gd (8 m apart, the door repeated at the end).
const WALK := [
	[15.8960075, 120.5845413], [15.8960762, 120.5845184], [15.8961449, 120.5845261],
	[15.8962145, 120.5845032], [15.8962841, 120.5844879], [15.8963537, 120.5844650],
	[15.8964224, 120.5844498], [15.8964901, 120.5844193], [15.8965569, 120.5843964],
	[15.8966246, 120.5843735], [15.8966913, 120.5843430], [15.8967552, 120.5843124],
	[15.8967896, 120.5843658], [15.8968353, 120.5843124], [15.8968945, 120.5842667],
	[15.8969431, 120.5842743],
]
const DOOR_WAIT_S := 6

var _pass := 0
var _fail := 0


func _ready() -> void:
	_run.call_deferred()


func _run() -> void:
	var nav: Control = (load(SCENE) as PackedScene).instantiate()
	get_tree().root.add_child(nav)
	await _wait(1.5)
	var data: CampusData = nav.data
	var office := {}
	for o in data.offices:
		if str(o["name"]).contains(DEST):
			office = o
			break
	check("destination exists", not office.is_empty(), DEST)
	_fix(nav, WALK[0])
	nav._select_office(office, false)
	_fix(nav, WALK[0])
	check("a route is drawn", nav._route_pts.size() > 1, "")
	check("magnet engaged on the start walkway", nav._magnet.engaged(), "")
	nav.map.start_follow()

	var off_route := 0
	var early := false
	for i in range(1, WALK.size()):
		await _wait(1.0)
		_fix(nav, WALK[i])
		if nav._magnet.engaged() and not nav._magnet_on_route():
			off_route += 1
		if nav._arrived and i < WALK.size() - 1:
			early = true
		if i == 5:
			# a finger pans the map mid-walk
			nav.map._user_camera()
			check("touch stops the follow camera", not nav.map.follow, "")
	check("walking the route never reads as the other walkway", off_route == 0,
		"%d fixes off route" % off_route)
	check("no false reroute on the walk", nav.map.route_color != CampusMapView.C_REROUTE, "")
	check("the follow camera resumed by itself", nav.map.follow and not nav.map.auto_rotate_paused, "")
	check("arrival did not fire before the door", not early, "")
	check("arrival waits at the door", not nav._arrived, "arrived on the first door fix")

	var waited := 0
	while not nav._arrived and waited < DOOR_WAIT_S:
		await _wait(1.0)
		waited += 1
	check("arrival fires after standing at the door", nav._arrived, "waited %d s" % waited)
	check("arrival took ~3 checks, not 1", waited >= 2, "after %d s" % waited)
	var popup: Control = nav.get_node_or_null("ArrivalPopup")
	check("arrival popup is shown", popup != null and popup.visible, "")
	var close: Button = null
	if popup != null:
		for b in popup.find_children("*", "Button", true, false):
			if (b as Button).text == "Close":
				close = b
	check("popup has a Close button", close != null, "")
	var ring: AudioStreamPlayer = null
	for c in nav._voice.get_children():
		if c is AudioStreamPlayer and c.bus == &"SFX": # the chime, not the recorded-voice player
			ring = c
	check("the ring sound played", ring != null and ring.stream != null, "")
	if close != null:
		close.pressed.emit()
		await _wait(0.2)
		check("Close dismisses the popup", nav.get_node_or_null("ArrivalPopup") == null, "")

	await _test_evac(nav)

	print("")
	print("=== e2e: %d passed, %d failed ===" % [_pass, _fail])
	get_tree().quit(0 if _fail == 0 else 1)


## Evacuation areas: hidden until pressed, the empty-state dialog, the live
## server, and routing to the nearest one.
func _test_evac(nav: Node) -> void:
	nav._clear_route()
	_fix(nav, WALK[0])
	check("evacuation areas are hidden before the button", nav.map.evac_areas.is_empty(), "")
	var ok := HTTPRequest.RESULT_SUCCESS
	nav._on_evac_done(ok, 200, PackedStringArray(), '{"ok": true, "areas": []}'.to_utf8_buffer())
	var empty: Control = nav.get_node_or_null("EvacEmptyPopup")
	var said := ""
	if empty != null:
		for l in empty.find_children("*", "Label", true, false):
			said += (l as Label).text + " "
	check("no areas shows 'No evacuation areas have been added yet.'",
		said.contains("No evacuation areas have been added yet."), said)
	check("and nothing is drawn", nav.map.evac_areas.is_empty() and not nav._evac_on, "")
	nav._on_evac_done(ok, 500, PackedStringArray(), PackedByteArray())
	check("a server error does not crash or claim 'none'", nav.get_node_or_null("EvacEmptyPopup") == null
		and nav.get_node_or_null("Popup") != null, "")

	# the real server: press the button and wait for the reply
	nav._evac_btn.pressed.emit()
	var waited := 0.0
	while nav._evac_http != null and waited < 10.0:
		await _wait(0.25)
		waited += 0.25
	var live: Array = nav.map.evac_areas
	if nav.get_node_or_null("EvacEmptyPopup") != null:
		print("SKIP  live server has no evacuation areas yet")
	else:
		check("pressing the button loads the admin's areas from wayquest.site", not live.is_empty(),
			"waited %.1f s" % waited)
		check("the area keeps the admin's name", not live.is_empty()
			and str(live[0]["name"]).strip_edges() != "", "")
		var popup: Control = nav.get_node_or_null("EvacPopup")
		var find: Button = null
		if popup != null:
			for b in popup.find_children("*", "Button", true, false):
				if (b as Button).text == "Find nearest":
					find = b
		check("the areas dialog offers Find nearest", find != null, "")
		if find != null:
			find.pressed.emit()
			await _wait(0.3)
			check("Find nearest routes to an evacuation area", nav._route_pts.size() > 1
				and str(nav._dest.get("id", "")).begins_with("evac_"), str(nav._dest.get("name", "")))
			# walk to the end of that route and stand there
			var end_ll: Vector2 = nav.data.px_to_latlon(nav._route_pts[nav._route_pts.size() - 1])
			for k in 6:
				_fix(nav, [end_ll.x + k * 1e-9, end_ll.y])
				await _wait(1.0)
			var arrival: Control = nav.get_node_or_null("ArrivalPopup")
			var text := ""
			if arrival != null:
				for l in arrival.find_children("*", "Label", true, false):
					text += (l as Label).text + " "
			check("arriving shows the evacuation safety message",
				text.contains("You have successfully arrived at the evacuation area!")
				and text.contains("follow the instructions of the emergency staff")
				and text.contains("Be safe! Stay alert!"), text)
		nav._evac_btn.pressed.emit()
		check("pressing again hides the areas", nav.map.evac_areas.is_empty() and not nav._evac_on, "")


func _fix(nav: Node, ll: Array) -> void:
	nav._on_gps_fix({"valid": true, "lat": ll[0], "lng": ll[1], "accuracy_m": 6.0,
		"source": "device", "place": "e2e", "at_ms": Time.get_ticks_msec(),
		"heading_deg": -1.0, "course_deg": -1.0})


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func check(name: String, ok: bool, detail: String) -> void:
	if ok:
		_pass += 1
		print("PASS  " + name)
	else:
		_fail += 1
		print("FAIL  %s   [%s]" % [name, detail])
