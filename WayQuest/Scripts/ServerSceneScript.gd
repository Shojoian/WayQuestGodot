# Scripts/ServerSceneScript.gd
# Dedicated script for res://scenes/ServerScene.tscn
extends "res://Scripts/COC_BaseScript.gd"

# ServerSceneScript inherits all COC 3.1 quest logic, desktop UI, ncpa.cpl, CMD,
# task progress HUD, auto-equipped RJ45, and completion modal directly from COC_BaseScript.

func _ready() -> void:
	super._ready()

func set_task_state(task_index: int, is_completed: bool) -> void:
	if task_index >= 0 and task_index < _coc3_1_tasks_status.size():
		_coc3_1_tasks_status[task_index] = is_completed
		_refresh_checklist_items_unified_active()
		if has_method("_update_task_tracker_coc3_1"):
			call("_update_task_tracker_coc3_1")

func update_task_visual(task_index: int, is_completed: bool = true) -> void:
	set_task_state(task_index, is_completed)

func mark_task_completed(task_index: int) -> void:
	set_task_state(task_index, true)

func complete_quest(_quest_id: String) -> void:
	var root = null
	if pc1_monitor_overlay and is_instance_valid(pc1_monitor_overlay):
		root = pc1_monitor_overlay.get_node_or_null("PC1MonitorRoot")
	if not root and _monitor_overlay and is_instance_valid(_monitor_overlay):
		root = _monitor_overlay.get_node_or_null("PC2MonitorRoot")
	_show_coc3_1_completion_modal(root)

func show_quest_complete_modal(quest_title: String = "COC 3.1 — Set Static IP Address on PC 1") -> void:
	complete_quest(quest_title)
