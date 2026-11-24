# Scripts/ui/hud_polish.gd
# Gives the in-game HUD one modern look without touching every script that builds a piece of it.
# Add it under the "UI" CanvasLayer; every half second it restyles HUD controls it knows by name
# (pause and inventory buttons, crosshair, status bar, parts list header, checklist...). Each node
# is restyled once (meta "hud_polished"), so controls created later are picked up too.
extends Node
class_name HudPolish

const ICON_SHADER_CODE := """
shader_type canvas_item;
// Turns the black UI icons white so they read on a dark glass background.
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	COLOR = vec4(vec3(1.0), c.a) * COLOR.a;
}
"""

var _ui: Node
var _acc: float = 0.0
var _host: Node
var _prompt: PanelContainer
var _prompt_label: Label
var _prompt_t: float = 0.0
var _icon_material: ShaderMaterial


func _ready() -> void:
	process_priority = 300       # after the scripts that write the status line: an unwritten one hid its box
	_ui = get_parent()
	var sh := Shader.new()
	sh.code = ICON_SHADER_CODE
	_icon_material = ShaderMaterial.new()
	_icon_material.shader = sh
	_scan()


func _process(delta: float) -> void:
	_acc += delta
	if _acc >= 0.5:
		_acc = 0.0
		_scan()
	_prompt_t += delta
	if _prompt_t >= 0.12:
		_prompt_t = 0.0
		_update_prompt()


## Small pill under the crosshair that says what Interact will do right now.
func _update_prompt() -> void:
	# An empty status bar is a blank rounded box at the bottom of the screen: hide it until it has text.
	if _ui and is_instance_valid(_ui):
		var sp := _ui.get_node_or_null("StatusPanel") as CanvasItem
		var sl := _ui.get_node_or_null("StatusPanel/StatusLabel") as Label
		if sp and sl:
			sp.modulate.a = 0.0 if sl.text.strip_edges() == "" else 1.0
			_fit(sl)
	if _host == null:
		_host = _ui.get_parent() if _ui else null
	if _host == null or not _host.has_method("_arm_action_for_interact"):
		return
	if _prompt == null:
		var column := VBoxContainer.new()
		column.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_ui.add_child(column)
		var top := Control.new()
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(top)
		var gap := Control.new()
		gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		gap.custom_minimum_size.y = 40
		column.add_child(gap)
		var row := CenterContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		column.add_child(row)
		var bottom := Control.new()
		bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
		column.add_child(bottom)
		_prompt = PanelContainer.new()
		_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_prompt.add_theme_stylebox_override("panel", UITheme.panel(16, Color(0.035, 0.07, 0.16, 0.85), Color(0.0, 0.85, 1.0, 0.5), 6))
		_prompt_label = UITheme.label("", 15, UITheme.TEXT)
		_prompt.add_child(_prompt_label)
		_prompt.visible = false
		row.add_child(_prompt)
	var text := ""
	var busy: bool = _host.get("is_assembly_mode") == true or _host.get("is_crimping_mode") == true or _host.get("is_chairs3_mode") == true or get_tree().paused
	if not busy:
		var key := "Tap Interact" if Global.is_mobile else "[E]"
		if _host.has_method("can_sit_at_chair") and _host.call("can_sit_at_chair"):
			text = "%s  Sit down" % key
		elif _host.get("is_near_power_button") == true and _host.get("_power_button_is_hovered") == true:
			text = "%s  Press the power button" % key
		else:
			match String(_host.call("_arm_action_for_interact")):
				"Push": text = "%s  Press" % key
				"Pickup": text = "%s  Pick up" % key
				"Insert": text = "%s  Insert the USB drive" % key
				"Plug": text = "%s  Plug in the cable" % key
	# COC 1-4 missions: the prompt goes in the status box at the bottom, not under the crosshair.
	if _host.has_method("_is_coc_mission") and _host.call("_is_coc_mission"):
		var mission_prompt := String(_host.get("coc_prompt_text"))
		_prompt.visible = false
		_show_in_status(mission_prompt if mission_prompt != "" else text)
		return
	# Free Build and Random Quests: nothing under the crosshair; the box at the bottom says it.
	if Global.is_free_build or Global.is_random_quest:
		var own := _ui.get_node_or_null("StatusPanel/StatusLabel") as Label
		_prompt.visible = false
		_show_in_status(text if own == null or own.text.strip_edges() == "" else "")
		return
	_prompt.visible = text != ""
	if text != "":
		_prompt_label.text = text


## Shows `text` in the status box over its usual line (which comes back when `text` is empty).
func _show_in_status(text: String) -> void:
	var sp := _ui.get_node_or_null("StatusPanel") as Control
	var sl := _ui.get_node_or_null("StatusPanel/StatusLabel") as Label
	if sp == null or sl == null:
		return
	var line := sp.get_node_or_null("InteractPrompt") as Label
	if line == null:
		line = Label.new()
		line.name = "InteractPrompt"
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART    # longer mission messages take two lines
		line.offset_left = 14
		line.offset_right = -14
		line.add_theme_color_override("font_color", UITheme.ACCENT)
		line.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
		line.add_theme_constant_override("outline_size", 3)
		sp.add_child(line)
	line.visible = text != ""
	line.text = text
	_fit(line)
	sl.self_modulate.a = 0.0 if text != "" else 1.0
	if text != "":
		sp.modulate.a = 1.0


## The text of the box at the bottom always fits in it: it wraps, and a long one is drawn smaller.
func _fit(l: Label) -> void:
	var box := (l.get_parent() as Control).size
	var key := "%s|%d|%d" % [l.text, int(box.x), int(box.y)]
	if String(l.get_meta(&"fit", "")) == key:
		return
	l.set_meta(&"fit", key)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if l.anchor_left == 0.0 and l.anchor_right == 1.0:
		l.offset_left = 30                 # clear of the drawn frame
		l.offset_right = -30
	var font := l.get_theme_font(&"font")
	var size := STATUS_FONT
	while size > STATUS_FONT_MIN and font.get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_CENTER, box.x - 72.0, size).y > box.y - 26.0:
		size -= 1
	l.add_theme_font_size_override("font_size", size)


const STATUS_FONT := 18
const STATUS_FONT_MIN := 12


func _scan() -> void:
	if _ui == null or not is_instance_valid(_ui):
		return
	for n in _ui.get_children():
		if n.has_meta("hud_polished"):
			continue
		var done := true
		match n.name:
			&"PauseButton":
				_pause_button(n as TextureButton)
			&"InventoryButton":
				_icon_button(n)
			&"Crosshair":
				_crosshair(n as Control)
			&"StatusPanel":
				_status_panel(n as Control)
			&"Panel":
				_list_header(n as Control)
			&"ChecklistButton", &"DropBtn", &"PartsListToggleBtn":
				if n is Button:
					UITheme.button(n, &"secondary", 13)
			&"ChecklistOverlayPanel":
				_glass(n)
			_:
				if String(n.name).begins_with("TaskTracker") or String(n.name).contains("Tracker"):
					_glass(n)
				else:
					done = false
		if done:
			n.set_meta("hud_polished", true)


func _glass(n: Node) -> void:
	if n is PanelContainer or n is Panel:
		(n as Control).add_theme_stylebox_override("panel", UITheme.panel(14, UITheme.BG, Color(0.3, 0.45, 0.7, 0.45), 12))


func _pause_button(btn: TextureButton) -> void:
	if btn == null:
		return
	btn.texture_normal = null
	var bg := Panel.new()
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UITheme.panel(40, Color(0.035, 0.07, 0.16, 0.82), Color(0.0, 0.85, 1.0, 0.55), 0)
	sb.shadow_size = 8
	bg.add_theme_stylebox_override("panel", sb)
	btn.add_child(bg)
	var bars := UITheme.label("❚❚", 20, UITheme.TEXT)
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	bars.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	btn.add_child(bars)
	btn.tooltip_text = "Pause (Esc)"


func _icon_button(n: Node) -> void:
	if n is Button:
		var b := n as Button
		for c in ["icon_normal_color", "icon_hover_color", "icon_pressed_color", "icon_focus_color"]:
			b.add_theme_color_override(c, Color.WHITE)
		UITheme.button(b, &"secondary", 14)
		return
	var btn := n as TextureButton
	if btn == null:
		return
	btn.material = _icon_material
	var bg := Panel.new()
	bg.show_behind_parent = true
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var sb := UITheme.panel(16, Color(0.035, 0.07, 0.16, 0.82), Color(0.0, 0.85, 1.0, 0.45), 0)
	sb.shadow_size = 8
	bg.add_theme_stylebox_override("panel", sb)
	btn.add_child(bg)
	btn.move_child(bg, 0)


func _crosshair(c: Control) -> void:
	if c == null:
		return
	for ch in c.get_children():
		(ch as CanvasItem).visible = false
	# A small dot with a dark ring: visible on bright and dark backgrounds.
	var ring := Panel.new()
	ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ring.position = Vector2(-5, -5)
	ring.size = Vector2(10, 10)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.95)
	sb.set_corner_radius_all(6)
	sb.set_border_width_all(2)
	sb.border_color = Color(0, 0, 0, 0.55)
	ring.add_theme_stylebox_override("panel", sb)
	c.add_child(ring)


func _status_panel(p: Control) -> void:
	if p == null:
		return
	var sb := UITheme.panel(22, Color(0.035, 0.07, 0.16, 0.88), Color(0.0, 0.85, 1.0, 0.4), 8)
	sb.shadow_size = 10
	p.add_theme_stylebox_override("panel", sb)
	var l := p.get_node_or_null("StatusLabel") as Label
	if l:
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
		l.add_theme_constant_override("outline_size", 3)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER


func _list_header(p: Control) -> void:
	if p == null or p.get_node_or_null("Label") == null:
		return
	# The "PC Parts List" panel behind the part buttons.
	p.add_theme_stylebox_override("panel", UITheme.panel(12, UITheme.BG, Color(0.3, 0.45, 0.7, 0.45), 8))
	var l := p.get_node("Label") as Label
	l.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	l.add_theme_font_size_override("font_size", 17)
	l.add_theme_color_override("font_color", UITheme.ACCENT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
