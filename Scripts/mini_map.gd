extends Control

## MiniMap
## Displays synchronized campus minimap with panning and directional arrow matching Location Map.

@export_group("References")
@export var map_texture: Texture2D
@export var player_icon_texture: Texture2D
@export_file("*.json") var data_path: String = "res://wayquest_map_data.json"

@export_group("Scaling Settings")
@export var rotation_offset: float = 178.0
@export var map_zoom: float = 1.0
@export var rotate_map: bool = false
@export var db_min := Vector2(0, 0)
@export var db_max := Vector2(2000, 2000)

@onready var rotation_pivot: Node2D = %RotationPivot
@onready var map_container: Node2D = %MapContainer
@onready var campus_drawer: Node2D = %CampusDrawer
@onready var player_arrow: Node2D = %PlayerArrow
@onready var player_icon: Node2D = %PlayerArrow
@onready var line_2d: Line2D = %Line2D

var map_size := Vector2(1024, 1024)
var current_node_pos := Vector2.ZERO
var _tween: Tween = null

signal clicked

func _bind_nodes_if_needed() -> void:
	if not rotation_pivot:
		rotation_pivot = get_node_or_null("%RotationPivot")
	if not map_container:
		map_container = get_node_or_null("%MapContainer")
	if not campus_drawer:
		campus_drawer = get_node_or_null("%CampusDrawer")
	if not player_arrow:
		player_arrow = get_node_or_null("%PlayerArrow")
		player_icon = player_arrow
	if not line_2d:
		line_2d = get_node_or_null("%Line2D")

func _ready() -> void:
	_bind_nodes_if_needed()
	mouse_filter = Control.MOUSE_FILTER_STOP
	_set_ignore_mouse_recursive(self)

	map_size = Vector2(1024, 1024) * map_zoom
	if campus_drawer and campus_drawer.has_method("setup"):
		campus_drawer.setup(map_size, data_path)
	
	_update_panning(current_node_pos, true)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		clicked.emit()

func _set_ignore_mouse_recursive(node: Node) -> void:
	if node is Control and node != self:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_set_ignore_mouse_recursive(child)

func update_player_position(map_x: float, map_y: float) -> void:
	_bind_nodes_if_needed()
	if player_arrow:
		if map_x == 0.0 and map_y == 0.0:
			player_arrow.visible = false
			return
		player_arrow.visible = true
	
	current_node_pos = Vector2(map_x, map_y)
	_update_panning(current_node_pos, false)

## Updates map and arrow orientation.
func update_rotation(angle_degrees: float) -> void:
	_bind_nodes_if_needed()
	var total_rot := -(angle_degrees + rotation_offset)
	if rotate_map:
		if rotation_pivot: rotation_pivot.rotation_degrees = -total_rot
		if player_arrow: player_arrow.rotation_degrees = 0.0
	else:
		if rotation_pivot: rotation_pivot.rotation_degrees = 0.0
		if player_arrow: player_arrow.rotation_degrees = total_rot

func _update_panning(db_pos: Vector2, instant: bool) -> void:
	_bind_nodes_if_needed()
	if not map_container:
		return
	var target_map_pixels = _db_to_map_pixels(db_pos)
	var target_local_pos = -target_map_pixels
	
	if instant:
		map_container.position = target_local_pos
	else:
		if is_inside_tree():
			if _tween and _tween.is_valid():
				_tween.kill()
			_tween = create_tween()
			_tween.set_trans(Tween.TRANS_SINE)
			_tween.set_ease(Tween.EASE_OUT)
			_tween.tween_property(map_container, "position", target_local_pos, 0.4)
		else:
			map_container.position = target_local_pos

func _db_to_map_pixels(db_pos: Vector2) -> Vector2:




	if db_pos.x > 1.0 or db_pos.y > 1.0:
		var mx := (db_pos.x / 2171.0) * 1024.0 - 983.6544
		var my := (db_pos.y / 1679.0) * 799.0 - 39.6304
		var px := 713.0 + (mx * 0.802252 - my * -0.454656)
		var py := 42.0 + (mx * -0.454656 + my * 0.802252)
		return Vector2((px / 1024.0) * map_size.x, (py / 1024.0) * map_size.y)
	return Vector2(db_pos.x * map_size.x, db_pos.y * map_size.y)

func draw_path(db_points: Array, color: Color = Color(0.15, 0.45, 1.0, 1.0)) -> void:
	_bind_nodes_if_needed()
	if not line_2d:
		return
	line_2d.clear_points()
	line_2d.default_color = color
	for p in db_points:
		var map_p = _db_to_map_pixels(Vector2(p.x, p.y))
		line_2d.add_point(map_p)
