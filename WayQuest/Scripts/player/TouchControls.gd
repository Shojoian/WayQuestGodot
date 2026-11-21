# Scripts/player/TouchControls.gd
# CanvasLayer overlay with the on-screen controls for touch devices.
#
#   LeftZone/Joystick  → move_* actions (analog)
#   LookPad            → look_* actions (analog)
#   JumpBtn / InteractBtn / UseToolBtn → TouchScreenButton.action (jump / interact / use_tool)
#   SprintBtn          → toggles `sprint_latched` on the FirstPersonController (signal)
#   StandUpBtn / PlacePartBtn → signals for context actions
#
# Everything feeds Godot's InputMap, so gameplay code never needs to know
# whether input came from a keyboard, a gamepad or a finger. Every control
# tracks its own touch index, so moving, looking and pressing work together.
extends CanvasLayer
class_name TouchControls

signal sprint_toggled(on: bool)
signal stand_up_pressed
signal place_part_pressed

const ICON_INTERACT := "res://assets/ui/m_interact.png"
const ICON_SIT := "res://assets/ui/m_sit.png"
const ICON_ADD := "res://assets/ui/m_add.png"
const ICON_REMOVE := "res://assets/ui/m_remove.png"

## Icons are scaled to fit this fraction of their button.
const ICON_FILL := 0.55

@onready var joystick: TouchJoystick = $LeftZone/Joystick
@onready var look_pad: TouchLookPad = $LookPad
@onready var buttons: Control = $ButtonCluster
@onready var jump_btn: TouchScreenButton = $ButtonCluster/JumpBtn
@onready var sprint_btn: TouchScreenButton = $ButtonCluster/SprintBtn
@onready var interact_btn: TouchScreenButton = $ButtonCluster/InteractBtn
@onready var use_tool_btn: TouchScreenButton = $ButtonCluster/UseToolBtn
@onready var stand_up_btn: TouchScreenButton = $ButtonCluster/StandUpBtn
@onready var place_part_btn: TouchScreenButton = $ButtonCluster/PlacePartBtn

var sprint_on: bool = false


## The buttons on the right: the navy disc of the WayQuest UI set (assets/ui/btn_touch.png), a little
## see-through, with white line icons. The disc's colour goes on self_modulate, so the icon stays white.
const BTN_WHITE := Color(1, 1, 1, 0.82)
const BTN_TINT := {"StandUpBtn": Color(1, 0.6, 0.6, 0.9), "PlacePartBtn": Color(0.6, 1, 0.7, 0.9)}
const KIT := preload("res://Scripts/ui/UiKit.gd")
const BTN_ICONS := {"JumpBtn": "m_jump", "SprintBtn": "m_sprint", "InteractBtn": "m_interact", "UseToolBtn": "m_tool", "StandUpBtn": "m_stand", "PlacePartBtn": "m_add"}


func _light_buttons() -> void:
	var disc := KIT.texture("btn_touch")
	for btn in _all_buttons():
		if disc:
			btn.texture_normal = disc
		btn.modulate = Color.WHITE
		btn.self_modulate = BTN_TINT.get(String(btn.name), BTN_WHITE)
		var icon := btn.get_node_or_null("Icon") as Sprite2D
		var pic := KIT.icon(BTN_ICONS.get(String(btn.name), ""))
		if icon and pic:
			icon.texture = pic
			icon.modulate = Color.WHITE
	var pad := joystick.get_node_or_null("Pad") as TextureRect
	if pad and KIT.texture("joy_base"):
		pad.texture = KIT.texture("joy_base")
		var nub := pad.get_node_or_null("Nub") as TextureRect
		if nub and KIT.texture("joy_knob"):
			nub.texture = KIT.texture("joy_knob")


func _ready() -> void:
	look_pad.blocker = is_over_button
	_light_buttons()
	for btn in _all_buttons():
		_fit_icon(btn)
		btn.pressed.connect(_on_btn_feedback.bind(btn, true))
		btn.released.connect(_on_btn_feedback.bind(btn, false))
	sprint_btn.pressed.connect(func(): set_sprint(not sprint_on))
	stand_up_btn.pressed.connect(func(): stand_up_pressed.emit())
	place_part_btn.pressed.connect(func(): place_part_pressed.emit())
	stand_up_btn.visible = false
	place_part_btn.visible = false
	_refresh_sprint_visual()


# ── Public API (used by pc_assembly.gd's set_mobile_show_* wrappers) ─────────

func set_joystick_visible(v: bool) -> void:
	joystick.visible = v
	if not v:
		joystick.release()


func set_sprint(on: bool) -> void:
	if sprint_on == on:
		return
	sprint_on = on
	_refresh_sprint_visual()
	sprint_toggled.emit(on)


## name: "jump", "sprint", "interact", "use_tool", "stand_up", "place_part"
func show_button(btn_name: String, v: bool) -> void:
	var node: CanvasItem = null
	match btn_name:
		"jump": node = jump_btn
		"sprint": node = sprint_btn
		"interact": node = interact_btn
		"use_tool": node = use_tool_btn
		"stand_up": node = stand_up_btn
		"place_part": node = place_part_btn
	if node:
		node.visible = v


## Picks the Interact button icon from a context label ("Sit Down", "Install …", …).
func set_interact_label(label: String) -> void:
	var lower := label.to_lower()
	var icon_path := ICON_INTERACT
	if "sit down" in lower:
		icon_path = ICON_SIT
	elif "install" in lower or "place" in lower:
		icon_path = ICON_ADD
	elif "remove" in lower:
		icon_path = ICON_REMOVE
	var icon := interact_btn.get_node_or_null("Icon") as Sprite2D
	var text := interact_btn.get_node_or_null("Text") as Label
	var tex: Texture2D = load(icon_path) as Texture2D if ResourceLoader.exists(icon_path) else null
	if icon:
		icon.texture = tex
		_fit_icon(interact_btn)
	if text:
		# Only show a caption for labels that don't map to a known icon.
		var known := "sit down" in lower or "interact" in lower or "install" in lower \
				or "place" in lower or "remove" in lower or label == ""
		text.text = "" if known else label
		text.visible = not known


## True if `screen_pos` is over a visible button (the look pad ignores those touches).
func is_over_button(screen_pos: Vector2) -> bool:
	for btn in _all_buttons():
		if btn.is_visible_in_tree() and btn.texture_normal:
			var rect := Rect2(Vector2.ZERO, btn.texture_normal.get_size())
			if (btn.get_global_transform() * rect).has_point(screen_pos):
				return true
	return false


# ── Internals ───────────────────────────────────────────────────────────────

func _all_buttons() -> Array[TouchScreenButton]:
	var list: Array[TouchScreenButton] = [jump_btn, sprint_btn, interact_btn, use_tool_btn, stand_up_btn, place_part_btn]
	return list


func _fit_icon(btn: TouchScreenButton) -> void:
	var icon := btn.get_node_or_null("Icon") as Sprite2D
	if icon == null or icon.texture == null or btn.texture_normal == null:
		return
	var btn_size := btn.texture_normal.get_size()
	var tex_size := icon.texture.get_size()
	var s := minf(btn_size.x / tex_size.x, btn_size.y / tex_size.y) * ICON_FILL
	icon.scale = Vector2(s, s)
	icon.position = btn_size * 0.5


func _on_btn_feedback(btn: TouchScreenButton, down: bool) -> void:
	var base: Vector2 = btn.get_meta("base_scale", btn.scale)
	if not btn.has_meta("base_scale"):
		btn.set_meta("base_scale", base)
	# Scale around the centre: offset position by the size change.
	var size := btn.texture_normal.get_size() if btn.texture_normal else Vector2.ZERO
	var base_pos: Vector2 = btn.get_meta("base_pos", btn.position)
	if not btn.has_meta("base_pos"):
		btn.set_meta("base_pos", base_pos)
	var target_scale := base * (0.9 if down else 1.0)
	var target_pos := base_pos + size * (base - target_scale) * 0.5
	var t := btn.create_tween().set_parallel(true)
	t.tween_property(btn, "scale", target_scale, 0.08).set_trans(Tween.TRANS_SINE)
	t.tween_property(btn, "position", target_pos, 0.08).set_trans(Tween.TRANS_SINE)


func _refresh_sprint_visual() -> void:
	if sprint_btn:
		# On a navy disc a cyan tint barely shows: sprinting lights the disc and turns the icon cyan
		sprint_btn.self_modulate = Color(1.6, 1.8, 2.0, 0.95) if sprint_on else BTN_WHITE
		var icon := sprint_btn.get_node_or_null("Icon") as Sprite2D
		if icon:
			icon.modulate = Color(0.0, 0.85, 1.0) if sprint_on else Color.WHITE
