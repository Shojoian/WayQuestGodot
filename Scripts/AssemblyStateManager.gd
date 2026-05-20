# Scripts/AssemblyStateManager.gd
extends Node

const PCComponentData = preload("res://Scripts/PCComponentData.gd")

var inventory: Array = []
var installed_parts: Array[String] = []

func add_to_inventory(part) -> void:
	if part and not inventory.has(part):
		inventory.append(part)

func remove_from_inventory(part) -> void:
	inventory.erase(part)

func register_installed_part(part_name: String) -> void:
	if not installed_parts.has(part_name):
		installed_parts.append(part_name)

func is_part_installed(part_name: String) -> bool:
	return installed_parts.has(part_name)

func are_dependencies_met(dependencies: Array[String]) -> bool:
	for dep in dependencies:
		if not installed_parts.has(dep):
			return false
	return true
