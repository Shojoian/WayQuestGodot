# Scripts/demo/FpNpcDemo.gd
# Demo level for the first-person player + patrolling NPC.
# The navigation mesh is baked at runtime from the NavRegion's children so the demo works
# without opening the editor. In your own levels, select the NavigationRegion3D and press
# "Bake NavigationMesh" in the editor instead (then this script is not needed).
extends Node3D

@onready var nav_region: NavigationRegion3D = $NavRegion


func _ready() -> void:
	nav_region.bake_navigation_mesh(false)
