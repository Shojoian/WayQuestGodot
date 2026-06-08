extends Control

# Duration constants (in seconds)
const FADE_IN_DURATION  : float = 1.2
const HOLD_DURATION     : float = 1.8
const FADE_OUT_DURATION : float = 1.0

@onready var logo_rect   : TextureRect = $LogoRect
@onready var bg_rect     : ColorRect   = $BG
@onready var shimmer_rect: ColorRect   = $ShimmerLayer

var loading_bar: ProgressBar

func _ready() -> void:
	# Start fully invisible
	modulate.a = 0.0
	shimmer_rect.modulate.a = 0.0

	# 1. Create and style the loading bar dynamically at the bottom
	_setup_loading_bar()

	# Wait one frame so the layout is resolved and logo_rect.size is correct
	await get_tree().process_frame

	# Set pivot to centre of the logo rect for the scale animation
	logo_rect.pivot_offset = logo_rect.size / 2.0
	logo_rect.scale = Vector2(0.92, 0.92)

	var tween := create_tween().set_parallel(false)

	# 1. Fade entire screen in (BG + logo + loading bar together)
	tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 2. Scale-up logo in parallel (subtle zoom 0.92 → 1.0)
	tween.parallel().tween_property(logo_rect, "scale", Vector2(1.0, 1.0), FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# 3. Shimmer sweep across logo after fade-in
	tween.tween_callback(_play_shimmer)

	# 4. Hold
	tween.tween_interval(HOLD_DURATION)

	# 5. Load the next scene smoothly
	tween.tween_callback(_go_to_next_scene)

	# 7. Start the loading bar fill animation in parallel with an organic speed curve (runs during fade-in and hold)
	var bar_tween := create_tween().set_parallel(false)
	# Fast to 70%
	bar_tween.tween_property(loading_bar, "value", 70.0, 1.0)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	# Slow "processing" to 90%
	bar_tween.tween_property(loading_bar, "value", 90.0, 1.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	# Snap to 100%
	bar_tween.tween_property(loading_bar, "value", 100.0, 0.5)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func _setup_loading_bar() -> void:
	loading_bar = ProgressBar.new()
	loading_bar.name = "LoadingBar"
	loading_bar.show_percentage = false
	loading_bar.value = 0.0
	add_child(loading_bar)
	
	# Layout / Anchors: Bottom Wide
	loading_bar.anchors_preset = Control.PRESET_BOTTOM_WIDE
	loading_bar.offset_left = 60
	loading_bar.offset_right = -60
	loading_bar.offset_top = -45
	loading_bar.offset_bottom = -37 # 8px height for a sleek look
	loading_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	loading_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	
	# StyleBox Flat Background (dark slate translucent bar)
	var bg_style = StyleBoxFlat.new()
	bg_style.bg_color = Color(0.02, 0.04, 0.1, 0.6)
	bg_style.border_width_left = 1
	bg_style.border_width_top = 1
	bg_style.border_width_right = 1
	bg_style.border_width_bottom = 1
	bg_style.border_color = Color(0.1, 0.25, 0.5, 0.3)
	bg_style.corner_radius_top_left = 4
	bg_style.corner_radius_top_right = 4
	bg_style.corner_radius_bottom_left = 4
	bg_style.corner_radius_bottom_right = 4
	
	# StyleBox Flat Fill (glowing neon teal/cyan)
	var fill_style = StyleBoxFlat.new()
	fill_style.bg_color = Color("64ffda")
	fill_style.corner_radius_top_left = 4
	fill_style.corner_radius_top_right = 4
	fill_style.corner_radius_bottom_left = 4
	fill_style.corner_radius_bottom_right = 4
	fill_style.shadow_color = Color("64ffda", 0.50)
	fill_style.shadow_size = 10
	
	loading_bar.add_theme_stylebox_override("background", bg_style)
	loading_bar.add_theme_stylebox_override("fill", fill_style)

func _play_shimmer() -> void:
	shimmer_rect.modulate.a = 0.0
	var st := create_tween()
	st.tween_property(shimmer_rect, "modulate:a", 0.30, 0.25)\
		.set_trans(Tween.TRANS_SINE)
	st.tween_property(shimmer_rect, "modulate:a", 0.0, 0.50)\
		.set_trans(Tween.TRANS_SINE)

func _go_to_next_scene() -> void:
	var target := "res://scenes/panomenu.tscn" if Global.is_logged_in() else "res://scenes/panologin.tscn"
	Global.change_scene_smooth(target, 0.4, 0.4)
