# Scripts/ui/profile_card.gd
# The signed-in player's card on the main menu: avatar with initials, name and class, level with an
# XP bar, three quick stats (quizzes, accuracy, points) and the Profile / Quizzes / Sign out actions.
# It collapses to just the avatar and level. The host decides where it sits and reacts to `toggled`.
extends PanelContainer
class_name ProfileCard

signal toggled(collapsed: bool)
signal profile_pressed
signal quizzes_pressed
signal bank_pressed
signal sign_out_pressed

const XP_PER_LEVEL := 100

var collapsed: bool = false
var _details: VBoxContainer
var _level_lbl: Label
var _xp_lbl: Label
var _bar: ProgressBar
var _chip_values: Array[Label] = []
var _collapse_btn: Button
var _mini_level: Label
var _bank_btn: Button


func _ready() -> void:
	name = "UserProfileCard"
	add_theme_stylebox_override("panel", UITheme.panel(18, Color(0.035, 0.07, 0.16, 0.88), Color(0.0, 0.85, 1.0, 0.4), 12))
	_build()
	refresh()
	if Global.has_signal("xp_updated") and not Global.xp_updated.is_connected(_on_xp):
		Global.xp_updated.connect(_on_xp)
	if QuizHistory.has_signal("changed") and not QuizHistory.changed.is_connected(refresh):
		QuizHistory.changed.connect(refresh)
	if not QuizInbox.changed.is_connected(refresh):
		QuizInbox.changed.connect(refresh)


func _build() -> void:
	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	add_child(root)

	# Header: avatar, name, class, collapse button
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	root.add_child(head)
	head.add_child(_avatar())
	var who := VBoxContainer.new()
	who.add_theme_constant_override("separation", 1)
	who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	who.alignment = BoxContainer.ALIGNMENT_CENTER
	head.add_child(who)
	var name_lbl := UITheme.label(Global.logged_in_full_name if Global.logged_in_full_name != "" else "Player", 16, Color.WHITE)
	name_lbl.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	name_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_lbl.custom_minimum_size.x = 120
	who.add_child(name_lbl)
	var cls := UITheme.label(_class_text(), 12, UITheme.MUTED)
	cls.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	who.add_child(cls)
	_mini_level = UITheme.label("", 12, UITheme.ACCENT)
	_mini_level.visible = false
	who.add_child(_mini_level)
	_collapse_btn = Button.new()
	_collapse_btn.text = "–"
	_collapse_btn.flat = true
	_collapse_btn.focus_mode = Control.FOCUS_NONE
	_collapse_btn.tooltip_text = "Collapse"
	_collapse_btn.add_theme_font_size_override("font_size", 18)
	_collapse_btn.pressed.connect(toggle)
	head.add_child(_collapse_btn)

	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 10)
	root.add_child(_details)

	# Level + XP bar
	var lvl_row := HBoxContainer.new()
	_details.add_child(lvl_row)
	_level_lbl = UITheme.label("Level 1", 14, UITheme.ACCENT)
	_level_lbl.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	_level_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lvl_row.add_child(_level_lbl)
	_xp_lbl = UITheme.label("", 12, UITheme.MUTED)
	lvl_row.add_child(_xp_lbl)
	_bar = ProgressBar.new()
	_bar.show_percentage = false
	_bar.custom_minimum_size.y = 8
	_bar.max_value = XP_PER_LEVEL
	_details.add_child(_bar)

	# Stats chips
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	_details.add_child(chips)
	for label in ["Quizzes", "Accuracy", "Points"]:
		var chip := PanelContainer.new()
		chip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		chip.add_theme_stylebox_override("panel", UITheme.panel(10, Color(1, 1, 1, 0.05), Color(1, 1, 1, 0.08), 6))
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		chip.add_child(col)
		var v := UITheme.label("0", 16, Color.WHITE)
		v.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(v)
		var l := UITheme.label(label, 10, UITheme.MUTED)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col.add_child(l)
		_chip_values.append(v)
		chips.add_child(chip)

	# Actions
	var profile_btn := Button.new()
	profile_btn.text = "👤  Open profile"
	profile_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(profile_btn, &"primary", 14)
	profile_btn.pressed.connect(func(): profile_pressed.emit())
	_details.add_child(profile_btn)
	_bank_btn = Button.new()
	_bank_btn.focus_mode = Control.FOCUS_NONE
	UITheme.button(_bank_btn, &"secondary", 13)
	_bank_btn.pressed.connect(func(): bank_pressed.emit())
	_details.add_child(_bank_btn)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	_details.add_child(row)
	var quiz_btn := Button.new()
	quiz_btn.text = "📝  Class quizzes"
	quiz_btn.focus_mode = Control.FOCUS_NONE
	quiz_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(quiz_btn, &"secondary", 13)
	quiz_btn.pressed.connect(func(): quizzes_pressed.emit())
	row.add_child(quiz_btn)
	var out_btn := Button.new()
	out_btn.text = "Sign out"
	out_btn.focus_mode = Control.FOCUS_NONE
	out_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UITheme.button(out_btn, &"ghost", 13)
	out_btn.add_theme_color_override("font_color", Color(1.0, 0.55, 0.55, 0.9))
	out_btn.pressed.connect(func(): sign_out_pressed.emit())
	row.add_child(out_btn)


func _avatar() -> Control:
	var initials := _initials(Global.logged_in_full_name)
	var hue := float(absi(Global.logged_in_full_name.hash()) % 360) / 360.0
	var circle := Panel.new()
	circle.custom_minimum_size = Vector2(54, 54)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color.from_hsv(hue, 0.55, 0.55)
	sb.set_corner_radius_all(27)
	sb.set_border_width_all(2)
	sb.border_color = UITheme.ACCENT
	sb.shadow_color = Color(0.0, 0.85, 1.0, 0.25)
	sb.shadow_size = 8
	circle.add_theme_stylebox_override("panel", sb)
	var l := UITheme.label(initials, 20, Color.WHITE)
	l.add_theme_font_override("font", load("res://assets/ui/font_bold.tres"))
	l.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	circle.add_child(l)
	return circle


func _initials(full_name: String) -> String:
	var parts := full_name.strip_edges().split(" ", false)
	if parts.is_empty():
		return "?"
	var s := parts[0].substr(0, 1)
	if parts.size() > 1:
		s += parts[parts.size() - 1].substr(0, 1)
	return s.to_upper()


func _class_text() -> String:
	var g := Global.logged_in_grade_level
	var sec := Global.logged_in_section
	if g != "" and sec != "":
		return "%s  ·  %s" % [g, sec]
	if g != "" or sec != "":
		return g if g != "" else sec
	match Global.logged_in_role:
		"grade7_student": return "Grade 7 Student"
		"seniorhigh_student": return "Senior High Student"
		"teacher": return "Teacher"
		"admin": return "Administrator"
	return "Guest"


func refresh() -> void:
	var xp: int = Global.logged_in_xp
	var level := 1 + xp / XP_PER_LEVEL
	var into := xp % XP_PER_LEVEL
	_level_lbl.text = "Level %d" % level
	_xp_lbl.text = "%d / %d XP" % [into, XP_PER_LEVEL]
	_bar.value = into
	_mini_level.text = "Lv %d  ·  %d XP" % [level, xp]
	var waiting := QuizInbox.count()
	_bank_btn.text = "🗂  Quiz Bank  (%d waiting)" % waiting if waiting > 0 else "🗂  Quiz Bank"
	var st: Dictionary = QuizHistory.stats()
	_chip_values[0].text = str(int(st.get("quizzes", 0)))
	_chip_values[1].text = "%d%%" % int(round(float(st.get("accuracy", 0.0)) * 100.0))
	_chip_values[2].text = str(int(st.get("points", 0)))


func _on_xp(_new_xp: int) -> void:
	refresh()
	# a little pop when XP changes
	pivot_offset = size * 0.5
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.04, 1.04), 0.12)
	tw.tween_property(self, "scale", Vector2.ONE, 0.18)


func toggle() -> void:
	set_collapsed(not collapsed)


func set_collapsed(value: bool) -> void:
	collapsed = value
	_details.visible = not collapsed
	_mini_level.visible = collapsed
	_collapse_btn.text = "+" if collapsed else "–"
	_collapse_btn.tooltip_text = "Expand" if collapsed else "Collapse"
	toggled.emit(collapsed)
