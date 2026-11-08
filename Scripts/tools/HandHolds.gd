# Scripts/tools/HandHolds.gd
# The hand placements saved with scenes/tools/HandPlacement.tscn (assets/hand_holds.tres). Offsets on top
# of an item's normal hold, in camera space. Free Build (FreePcs) and every COC mission
# (HandHoldsRunner) read them. An item with no saved placement keeps its normal hold.
class_name HandHolds
extends Resource

const PATH := "res://assets/hand_holds.tres"

## The placements set with the tool. assets/hand_holds.tres, when it has the item, wins over these.
const PLACED := {
	"Air_Sprayer": {"pos": Vector3(-0.016, -0.018, 0), "rot": Vector3(-8, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"CPU": {"pos": Vector3(0, 0, 0), "rot": Vector3(0, 0, 0), "size": 0.99, "hand": Vector3(0, 0, 0)},
	"CPUCooler": {"pos": Vector3(0, 0.008, -0.01), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"CasePanel": {"pos": Vector3(0, 0, 0.026), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"Cleaning_Spray": {"pos": Vector3(0, -0.01, -0.026), "rot": Vector3(7, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"Crimping_Tool": {"pos": Vector3(-0.042, -0.06, 0.044), "rot": Vector3(-12, -8, 164), "size": 0.99, "hand": Vector3(0, 0, 0)},
	"HDD": {"pos": Vector3(0, -0.008, 0.016), "rot": Vector3(4, 0, 4), "size": 0.96, "hand": Vector3(0, 0, 0)},
	"LAN_Cable": {"pos": Vector3(0.036, 0, 0), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"Microfiber_Cloth": {"pos": Vector3(-0.018, 0, 0), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"Motherboard": {"pos": Vector3(0, 0.008, 0.062), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"Multimeter": {"pos": Vector3(-0.044, -0.036, 0), "rot": Vector3(4, 0, 31), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"PSU": {"pos": Vector3(-0.034, 0.018, -0.008), "rot": Vector3(0, 0, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"RAM_000": {"pos": Vector3(0, 0, 0.018), "rot": Vector3(0, 0, 0), "size": 0.9299999999999999, "hand": Vector3(0, 0, 0)},
	"RAM_001": {"pos": Vector3(-0.018, 0.06, 0), "rot": Vector3(-8, 0, -8), "size": 1.0, "hand": Vector3(0, 0, 0)},
	"SSD": {"pos": Vector3(0.018, -0.008, 0.01), "rot": Vector3(0, -8, 0), "size": 1.0, "hand": Vector3(0, 0, 0)},
}

@export var items := {}          # item id: {"pos", "rot" (degrees), "size", "hand"}

static var _live: HandHolds = null


static func data() -> HandHolds:
	if _live == null:
		_live = (ResourceLoader.load(PATH, "", ResourceLoader.CACHE_MODE_IGNORE) if ResourceLoader.exists(PATH) else HandHolds.new()) as HandHolds
		for id in PLACED:
			if not _live.items.has(id):
				_live.items[id] = PLACED[id]
	return _live


static func entry(id: String) -> Dictionary:
	return data().items.get(id, {"pos": Vector3.ZERO, "rot": Vector3.ZERO, "size": 1.0, "hand": Vector3.ZERO})


static func save() -> int:
	return ResourceSaver.save(data(), PATH)


## The node in the hand for what Free Build has equipped.
static func held_node(host: Node, id: String) -> Node3D:
	if id == "":
		return null
	if id == "LAN_Cable":
		return host.get("_held_lan_cable_mesh") as Node3D
	if host._active_cleaning_tool != "":
		return host.get("_viewmodel_node") as Node3D
	var stage: Node = host.get("_coc3_stage")
	if stage and stage.get("_in_fist"):
		return stage.get("_in_fist") as Node3D
	var view = host.get("_held_part_view")
	return view.get("_hand_part") as Node3D if view else null


const CLEANING := {"Air Sprayer": "Air_Sprayer", "Brush": "Brush2", "Cleaning Spray": "Cleaning_Spray", "Microfiber Cloth": "Microfiber_Cloth"}


## What a COC mission has in the hand right now: [item id, node], or [] for nothing that can be placed.
static func find_held(host: Node) -> Array:
	if bool(host.get("_tool_in_hand")) and CLEANING.has(host.get("_active_cleaning_tool")):
		return [CLEANING[host.get("_active_cleaning_tool")], host.get("_viewmodel_node")]
	for view in [host.get("_held_part_view"), host.get("_coc1_1_prep")]:
		if view and String(view.get("_hand_part_name")) != "":
			return [view.get("_hand_part_name"), view.get("_hand_part")]
	var prep = host.get("_coc1_1_prep")
	if prep and prep.get("held_tool") == "paste":
		return ["Thermal_Paste", prep.get("_paste_in_hand")]
	if bool(host.get("is_holding_lan_cable")) and host.get("_held_lan_cable_mesh"):
		return ["LAN_Cable", host.get("_held_lan_cable_mesh")]
	for stage in [host.get("_coc2_stage"), host.get("_coc3_stage")]:
		if stage == null:
			continue
		for spec in [["_meter_held", "Multimeter"], ["_lan_in_hand", "LAN_Cable"], ["_lan", "LAN_Cable"]]:
			if stage.get(spec[0]) != null and is_instance_valid(stage.get(spec[0])):
				return [spec[1], stage.get(spec[0])]
		var held = stage.get("_held")
		if held and is_instance_valid(held):
			if stage.get("fault") != null and String(stage.get("fault")) != "":
				return [stage.FAULTS[stage.get("fault")]["node"], held]
			if stage.get("has_cloth") == true:
				return ["Microfiber_Cloth", held]
	return []


## Called every frame, after the normal hold has been set.
static func place(host: Node, id: String) -> void:
	place_node(host, id, held_node(host, id))


static func place_node(host: Node, id: String, node: Node3D) -> void:
	if not data().items.has(id):
		return
	var arms: Node3D = host.get("_arms_node")
	if arms == null or node == null or arms.get("work_kind") == &"wipe_flat":
		return
	var hold: Dictionary = data().items[id]
	var sway := arms.get_node("Sway") as Node3D
	sway.position += hold["hand"]
	var view: Basis = (host.player_camera as Camera3D).global_transform.basis
	var parent := node.get_parent() as Node3D
	var parent_basis: Basis = parent.global_transform.basis.orthonormalized() if parent else Basis()
	var to_parent: Basis = parent_basis.inverse() * view
	# Code resets some holds every frame and leaves others alone, so the normal hold is read each time
	var base := node.transform
	var last: Transform3D = node.get_meta("hand_result", Transform3D())
	var before: Transform3D = node.get_meta("hand_base", base)
	if node.has_meta("hand_result"):
		if base.basis.is_equal_approx(last.basis):
			base.basis = before.basis
		if base.origin.is_equal_approx(last.origin):
			base.origin = before.origin
	var e: Vector3 = hold["rot"]
	var turn := Basis.from_euler(Vector3(deg_to_rad(e.x), deg_to_rad(e.y), deg_to_rad(e.z)))
	var placed := Transform3D((to_parent * turn * to_parent.inverse()) * base.basis.scaled(Vector3.ONE * float(hold["size"])), base.origin + to_parent * (hold["pos"] as Vector3))
	node.transform = placed
	node.set_meta("hand_base", base)
	node.set_meta("hand_result", placed)
