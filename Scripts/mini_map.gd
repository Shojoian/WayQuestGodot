extends Control

## MiniMap
## Final stable version with Rotation-around-Player and Panning.

@export_group("References")
@export var map_texture: Texture2D
@export var player_icon_texture: Texture2D

@export_group("Scaling Settings")
@export var rotation_offset: float = 180.0
@export var db_min := Vector2(0, 0)
@export var db_max := Vector2(2000, 2000)

@onready var rotation_pivot: Node2D = %RotationPivot
@onready var map_container: Node2D = %MapContainer
@onready var map_sprite: Sprite2D = %MapSprite
@onready var player_icon: Sprite2D = %PlayerIcon
@onready var line_2d: Line2D = %Line2D

var current_node_pos := Vector2.ZERO

signal clicked

func _ready() -> void:
	# Ensure root Control node catches input
	mouse_filter = Control.MOUSE_FILTER_STOP
	
	# Recursively set mouse_filter to IGNORE on all child controls
	_set_ignore_mouse_recursive(self)

	if map_texture:
		map_sprite.texture = map_texture
		var tex_size = map_texture.get_size()
		db_max = tex_size
		# Good zoom level for a rotating map
		map_sprite.scale = Vector2(0.6, 0.6) 
		
	if player_icon_texture:
		player_icon.texture = player_icon_texture
		if player_icon_texture.resource_path.contains("MINI_MAP_ICON.png") or player_icon_texture.resource_path.contains("minimapiconv2.png"):
			player_icon.self_modulate = Color.WHITE
			player_icon.scale = Vector2(0.15, 0.15)
		else:
			player_icon.self_modulate = Color(1.0, 0.2, 0.4)
			player_icon.scale = Vector2(0.25, 0.25)
	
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
	if map_x == 0 and map_y == 0:
		player_icon.visible = false
		return
	
	player_icon.visible = true
	current_node_pos = Vector2(map_x, map_y)
	_update_panning(current_node_pos, false)

## Updates the map rotation around the center pivot.
func update_rotation(angle_degrees: float) -> void:
	rotation_pivot.rotation_degrees = angle_degrees + rotation_offset

func _update_panning(db_pos: Vector2, instant: bool) -> void:
	var target_map_pixels = _db_to_map_pixels(db_pos)
	
	# The container is moved by the NEGATIVE of the target pixel position
	var target_local_pos = -(target_map_pixels * map_sprite.scale)
	
	if instant:
		map_container.position = target_local_pos
	else:
		var tween = create_tween()
		tween.set_trans(Tween.TRANS_SINE)
		tween.set_ease(Tween.EASE_OUT)
		tween.tween_property(map_container, "position", target_local_pos, 0.5)

func _db_to_map_pixels(db_pos: Vector2) -> Vector2:
	var dx = db_max.x - db_min.x
	var dy = db_max.y - db_min.y
	
	# Standard mapping to keep alignment with the texture
	var nx = (db_pos.x - db_min.x) / dx if dx != 0 else 0.5
	var ny = (db_pos.y - db_min.y) / dy if dy != 0 else 0.5
	
	var tex_size = map_sprite.texture.get_size() if map_sprite.texture else Vector2(1, 1)
	return Vector2(nx * tex_size.x, ny * tex_size.y)

func draw_path(db_points: Array) -> void:
	line_2d.clear_points()
	for p in db_points:
		var map_p = _db_to_map_pixels(Vector2(p.x, p.y))
		line_2d.add_point(map_p)
