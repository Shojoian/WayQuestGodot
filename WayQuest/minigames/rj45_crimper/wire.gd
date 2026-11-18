extends Node2D

@export var color_id: String = ""

var is_dragging = false
var base_position: Vector2
var tip_position: Vector2
var tip_y_offset: float = 12.0
var relax_offset: Vector2 = Vector2(0, -250)
var wire_width: float = 14.0:
	set(val):
		wire_width = val
		if has_node("Line2D"):
			$Line2D.width = val
		if has_node("Line2D/StripeLine2D"):
			$Line2D/StripeLine2D.width = val

var current_slot: Node = null

@onready var line_2d = $Line2D
@onready var stripe_line = $Line2D/StripeLine2D
@onready var tip_handle = $TipHandle
@onready var tip_visual = $TipHandle/TipVisual

signal wire_grabbed(wire)
signal wire_dropped(wire, global_pos)

var stripe_texture: ImageTexture

const WIRE_COLORS = {
	"White_Orange": {"base": Color("fdf1e6"), "stripe": Color("e65100")},
	"Orange": {"base": Color("e65100"), "stripe": null},
	"White_Green": {"base": Color("e6fde6"), "stripe": Color("008800")},
	"Blue": {"base": Color("0055a4"), "stripe": null},
	"White_Blue": {"base": Color("e6f0fd"), "stripe": Color("0055a4")},
	"Green": {"base": Color("008800"), "stripe": null},
	"White_Brown": {"base": Color("f5ece4"), "stripe": Color("6b4226")},
	"Brown": {"base": Color("6b4226"), "stripe": null}
}

func _ready():
	base_position = global_position
	# Start scattered above the base so they are visible and lower
	tip_position = base_position + Vector2(randf_range(-150, 150), -randf_range(100, 150))
	
	tip_handle.gui_input.connect(_on_tip_handle_gui_input)
	line_2d.width = wire_width
	stripe_line.width = wire_width
	
	# Procedurally generate a repeating slanted dash texture for the stripes
	var img = Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in range(32):
		for x in range(32):
			if (x + y) % 32 < 16:
				img.set_pixel(x, y, Color(1, 1, 1, 1))
			else:
				img.set_pixel(x, y, Color(1, 1, 1, 0))
				
	stripe_texture = ImageTexture.create_from_image(img)
	stripe_line.texture = stripe_texture
	stripe_line.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED

func set_texture_and_color(tex: Texture2D, cid: String):
	tip_visual.texture = tex
	if WIRE_COLORS.has(cid):
		var colors = WIRE_COLORS[cid]
		line_2d.default_color = colors.base
		if colors.stripe != null:
			stripe_line.default_color = colors.stripe
			stripe_line.show()
		else:
			stripe_line.hide()

func _process(delta):
	# Update base_position tracking
	base_position = global_position
	
	if is_dragging:
		tip_position = get_global_mouse_position()
	elif current_slot != null:
		tip_position = current_slot.global_position + Vector2(current_slot.size.x / 2.0, tip_y_offset)
	else:
		# Slowly drift towards a relaxed position floating above the base
		var target_relax = base_position + relax_offset
		tip_position = tip_position.lerp(target_relax, 5 * delta)
		
	update_curve()

func update_curve():
	var local_tip = to_local(tip_position)
	var local_base = Vector2.ZERO
	
	var points = PackedVector2Array()
	
	var dist_y = abs(local_tip.y - local_base.y)
	var control1 = local_base + Vector2(0, -dist_y * 0.5)
	var control2 = local_tip + Vector2(0, dist_y * 0.5)
	
	var steps = 25
	for i in range(steps + 1):
		var t = float(i) / steps
		points.append(_cubic_bezier(local_base, control1, control2, local_tip, t))
		
	line_2d.points = points
	stripe_line.points = points
	tip_handle.position = local_tip - tip_handle.size / 2.0

func _cubic_bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var q0 = p0.lerp(p1, t)
	var q1 = p1.lerp(p2, t)
	var q2 = p2.lerp(p3, t)
	var r0 = q0.lerp(q1, t)
	var r1 = q1.lerp(q2, t)
	return r0.lerp(r1, t)

func _on_tip_handle_gui_input(event):
	if tip_handle.mouse_filter == Control.MOUSE_FILTER_IGNORE:
		return
		
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			is_dragging = true
			if current_slot != null:
				current_slot.remove_wire()
				current_slot = null
			wire_grabbed.emit(self)
		else:
			is_dragging = false
			wire_dropped.emit(self, get_global_mouse_position())
