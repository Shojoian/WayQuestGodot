extends Control

# Duration constants (in seconds)
const FADE_IN_DURATION  : float = 1.2
const HOLD_DURATION     : float = 1.8
const FADE_OUT_DURATION : float = 1.0

@onready var logo_rect   : TextureRect = $LogoRect
@onready var bg_rect     : ColorRect   = $BG
@onready var shimmer_rect: ColorRect   = $ShimmerLayer

func _ready() -> void:
	# Start fully invisible
	modulate.a = 0.0
	shimmer_rect.modulate.a = 0.0

	# Wait one frame so the layout is resolved and logo_rect.size is correct
	await get_tree().process_frame

	# Set pivot to centre of the logo rect for the scale animation
	logo_rect.pivot_offset = logo_rect.size / 2.0
	logo_rect.scale = Vector2(0.92, 0.92)

	var tween := create_tween().set_parallel(false)

	# 1. Fade entire screen in (BG + logo together)
	tween.tween_property(self, "modulate:a", 1.0, FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 2. Scale-up logo in parallel (subtle zoom 0.92 → 1.0)
	tween.parallel().tween_property(logo_rect, "scale", Vector2(1.0, 1.0), FADE_IN_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

	# 3. Shimmer sweep across logo after fade-in
	tween.tween_callback(_play_shimmer)

	# 4. Hold
	tween.tween_interval(HOLD_DURATION)

	# 5. Fade out to black
	tween.tween_property(self, "modulate:a", 0.0, FADE_OUT_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# 6. Load main menu
	tween.tween_callback(_go_to_main_menu)

func _play_shimmer() -> void:
	shimmer_rect.modulate.a = 0.0
	var st := create_tween()
	st.tween_property(shimmer_rect, "modulate:a", 0.30, 0.25)\
		.set_trans(Tween.TRANS_SINE)
	st.tween_property(shimmer_rect, "modulate:a", 0.0, 0.50)\
		.set_trans(Tween.TRANS_SINE)

func _go_to_main_menu() -> void:
	get_tree().change_scene_to_file("res://scenes/panomenu.tscn")
