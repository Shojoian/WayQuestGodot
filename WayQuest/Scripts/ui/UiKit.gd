# Scripts/ui/UiKit.gd
# The game's drawn UI pieces (assets/ui/*.png, made from the "WayQuest UI" picture set): panels,
# buttons, touch buttons, checkboxes, sliders and line icons, as ready styles and textures.
# Panels and buttons are 9-sliced: their corners and edges keep their size, the middle stretches.
# Icons are white masks; tint them with modulate / icon colour.
#   const KIT := preload("res://Scripts/ui/UiKit.gd")
#   panel.add_theme_stylebox_override("panel", KIT.box(&"dialog"))
#   btn.icon = KIT.icon("settings")


const DIR := "res://assets/ui/"

## name: [file, left, top, right, bottom] (texture margins in pixels: the part that never stretches)
const BOXES := {
	&"dialog": ["panel_dialog", 22, 22, 22, 22],
	&"tracker": ["panel_tracker", 14, 32, 14, 14],
	&"window": ["panel_window", 16, 47, 16, 16],
	&"primary": ["btn_primary", 14, 14, 14, 14],
	&"secondary": ["btn_secondary", 12, 12, 12, 12],
	&"track": ["slider_track", 9, 8, 9, 8],
}

static var _cache := {}


static func texture(file: String) -> Texture2D:
	if not _cache.has(file):
		var path := DIR + file + ".png"
		_cache[file] = load(path) if ResourceLoader.exists(path) else null
	return _cache[file]


## A 9-sliced style from one of the BOXES. `margin` is the space between the edge and the content
## (-1 keeps the drawn edge as the margin); `tint` multiplies the picture (hover, pressed, disabled).
static func box(kind: StringName, margin: int = -1, tint: Color = Color.WHITE) -> StyleBox:
	var spec: Array = BOXES[kind]
	var tex := texture(spec[0])
	if tex == null:
		return StyleBoxEmpty.new()
	var s := StyleBoxTexture.new()
	s.texture = tex
	s.texture_margin_left = spec[1]
	s.texture_margin_top = spec[2]
	s.texture_margin_right = spec[3]
	s.texture_margin_bottom = spec[4]
	s.modulate_color = tint
	if margin >= 0:
		s.set_content_margin_all(margin)
	return s


## A line icon by name ("settings", "pause", "m_jump"...): white, to be tinted.
static func icon(name: String) -> Texture2D:
	var file := name if name.begins_with("m_") else "icon_" + name
	return texture(file)


## A small copy of a picture for theme icons that draw at their own size (checkbox, slider knob).
static func small(file: String, px: int) -> Texture2D:
	var key := "%s@%d" % [file, px]
	if not _cache.has(key):
		var tex := texture(file)
		if tex == null:
			return null
		var img := tex.get_image()
		img.resize(px, px, Image.INTERPOLATE_LANCZOS)
		_cache[key] = ImageTexture.create_from_image(img)
	return _cache[key]


## Gives a button the picture style of its kind: &"primary" (blue) or &"secondary" (navy). Hover,
## pressed and disabled are the same picture, lighter, darker or faded.
static func button(btn: Button, kind: StringName, margin_x: int = 18, margin_y: int = 8) -> void:
	var shapes := {
		"normal": Color.WHITE, "hover": Color(1.15, 1.15, 1.2), "pressed": Color(0.8, 0.8, 0.85),
		"hover_pressed": Color(0.8, 0.8, 0.85), "disabled": Color(0.7, 0.7, 0.75, 0.5),
	}
	for st in shapes:
		var s := box(kind, -1, shapes[st])
		s.content_margin_left = margin_x
		s.content_margin_right = margin_x
		s.content_margin_top = margin_y
		s.content_margin_bottom = margin_y
		btn.add_theme_stylebox_override(st, s)
