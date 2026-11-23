# Scripts/free_build/PracticeGuide.gd
# Free Build Activity List, "no guide": keeps the mission's Task Progress panel hidden. It lives on the
# PracticeBar layer (tree root), so it follows the activity through its scene changes and goes away
# with Exit Activity. Missions played from the Quests list never have it.
extends Node

const HEADER := "🎯 Task Progress"
const SCAN_EVERY := 0.4

var _panels: Array[Control] = []
var _scan_time := 0.0


func _ready() -> void:
	name = "PracticeGuide"
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(delta: float) -> void:
	if not Global.practice_mode or Global.practice_guide:
		return
	_scan_time -= delta
	if _scan_time <= 0.0:
		_scan_time = SCAN_EVERY
		_scan()
	for p in _panels:
		if is_instance_valid(p) and p.visible:
			p.visible = false      # the missions show it again when a step changes


func _scan() -> void:
	_panels = _panels.filter(func(p): return is_instance_valid(p))
	var scene := get_tree().current_scene
	if scene == null:
		return
	for label in scene.find_children("*", "Label", true, false):
		# contains, not begins_with: UiSkin takes the leading 🎯 off the headers, so they no longer start with it
		if not String((label as Label).text).contains(HEADER.trim_prefix("🎯 ")):
			continue
		var panel := _panel_of(label as Control)
		if panel and not panel in _panels and panel.find_children("*", "BaseButton", true, false).is_empty():
			_panels.append(panel)      # only the read-only panel: nothing a mission needs to press


## The panel the header sits in (the nearest one up).
func _panel_of(node: Control) -> Control:
	var n: Node = node.get_parent()
	while n and n is Control:
		if n is PanelContainer or n is Panel:
			return n
		n = n.get_parent()
	return null
