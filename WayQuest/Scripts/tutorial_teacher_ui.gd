# Scripts/tutorial_teacher_ui.gd
extends CanvasLayer

signal dialogue_advanced
## Emitted when the UI is dismissed with show_ui(false) after having been shown.
signal dialogue_finished

const InputPrompts := preload("res://Scripts/ui/InputPrompts.gd")

@onready var sprite: TextureRect = $Control/TeacherSprite
@onready var dialogue_box: PanelContainer = $Control/DialogueBox
@onready var name_label: Label = $Control/DialogueBox/Margin/VBox/NameLabel
@onready var text_label: RichTextLabel = $Control/DialogueBox/Margin/VBox/DialogueText
@onready var next_indicator: Label = $Control/DialogueBox/NextIndicator

const POSES: Dictionary = {
	"hello": "res://assets/TutorialPoses/hello hey there-pose.png",
	"default": "res://assets/TutorialPoses/default face-pose.png",
	"default_body": "res://assets/TutorialPoses/default-pose.png",
	"hmm": "res://assets/TutorialPoses/hmm-pose.png",
	"sad": "res://assets/TutorialPoses/sad-pose.png",
	"yeah": "res://assets/TutorialPoses/yeah-pose.png",
	"thats_it": "res://assets/TutorialPoses/thats it-pose.png",
	"happy": "res://assets/TutorialPoses/happy-pose.png",
	"good_job": "res://assets/TutorialPoses/good job-pose.png"
}

var current_text: String = ""
var is_typing: bool = false
var typewriter_tween: Tween = null
var is_ui_visible: bool = false
var can_advance_manually: bool = true
## One click or tap reaches the game twice, as a mouse click and as a touch (the project emulates
## each from the other), so advance() acts at most once per frame.
var _last_advance_frame: int = -1

func _ready() -> void:
	# Hide on start
	$Control.modulate.a = 0
	$Control.visible = false
	next_indicator.visible = false
	
	dialogue_box.mouse_filter = Control.MOUSE_FILTER_PASS
	dialogue_box.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			advance()
	)
	# Start pulsing the next indicator
	_pulse_next_indicator()

func show_ui(active: bool) -> void:
	if active == is_ui_visible:
		return
	is_ui_visible = active
	$Control.visible = true
	
	var tween = create_tween()
	if active:
		# Slide and fade in
		$Control.modulate.a = 0
		dialogue_box.position.y += 30
		sprite.position.x -= 30
		
		tween.set_parallel(true)
		tween.tween_property($Control, "modulate:a", 1.0, 0.35).set_trans(Tween.TRANS_SINE)
		tween.tween_property(dialogue_box, "position:y", dialogue_box.position.y - 30, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tween.tween_property(sprite, "position:x", sprite.position.x + 30, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	else:
		# Fade out
		dialogue_finished.emit()
		TTSManager.stop()
		tween.tween_property($Control, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func(): $Control.visible = false)

func display_message(text: String, pose_name: String = "default") -> void:
	if not is_ui_visible:
		show_ui(true)
		
	# Speak the message text via female TTS
	_speak_tts(text)
		
	# Update pose sprite
	set_pose(pose_name)
	
	current_text = text
	text_label.text = InputPrompts.adapt(text)    # "tap" instead of "press E" / "click" on phones
	text_label.visible_ratio = 0.0
	next_indicator.visible = false
	is_typing = true
	
	# Clean up old tween
	if typewriter_tween:
		typewriter_tween.kill()
		
	# Animate text
	var char_count = text.length()
	# Standard speed: 30 chars per second
	var duration = max(0.4, float(char_count) * 0.025)
	
	typewriter_tween = create_tween()
	typewriter_tween.tween_property(text_label, "visible_ratio", 1.0, duration).set_trans(Tween.TRANS_LINEAR)
	typewriter_tween.tween_callback(_on_typing_finished)

func set_pose(pose_name: String) -> void:
	var path = pose_name if (pose_name.begins_with("res://") or pose_name.begins_with("user://")) else POSES.get(pose_name, POSES["default"])
	var tex = load(path)
	if not tex:
		printerr("[TeacherUI] Failed to load pose image: ", path)
		return
		
	if sprite.texture == tex:
		return
		
	# Smooth cross-fade transition
	var tween = create_tween()
	if sprite.texture:
		# Rapid fade out, swap, fade in
		tween.tween_property(sprite, "modulate:a", 0.0, 0.1).set_trans(Tween.TRANS_SINE)
		tween.tween_callback(func(): 
			sprite.texture = tex
		)
		tween.tween_property(sprite, "modulate:a", 1.0, 0.12).set_trans(Tween.TRANS_SINE)
	else:
		sprite.texture = tex
		sprite.modulate.a = 0
		tween.tween_property(sprite, "modulate:a", 1.0, 0.2).set_trans(Tween.TRANS_SINE)

func advance() -> void:
	var frame := Engine.get_process_frames()
	if frame == _last_advance_frame:
		return
	_last_advance_frame = frame
	if is_typing:
		# Instantly show all text
		if typewriter_tween:
			typewriter_tween.kill()
		text_label.visible_ratio = 1.0
		_on_typing_finished()
	else:
		if can_advance_manually:
			# Move to next dialogue line
			dialogue_advanced.emit()

func _on_typing_finished() -> void:
	is_typing = false
	next_indicator.visible = can_advance_manually
	if can_advance_manually:
		# Pulse it immediately
		next_indicator.modulate.a = 1.0

func set_can_advance(can_adv: bool) -> void:
	can_advance_manually = can_adv
	next_indicator.visible = can_adv and not is_typing

func _pulse_next_indicator() -> void:
	var pulse_tween = create_tween().set_loops()
	pulse_tween.tween_property(next_indicator, "modulate:a", 0.3, 0.6).set_trans(Tween.TRANS_SINE)
	pulse_tween.tween_property(next_indicator, "modulate:a", 1.0, 0.6).set_trans(Tween.TRANS_SINE)

func _speak_tts(raw_text: String) -> void:
	TTSManager.stop()
	
	var clean_text = _strip_bbcode(raw_text)
	
	# Determine voice type
	var voice_type = "sophie"
	if Global.is_tutorial_mode:
		voice_type = "sophie"
	elif Global.active_simulator_quest == 1:
		var speaker = name_label.text if (name_label and is_instance_valid(name_label)) else "John"
		if "john" in speaker.to_lower() or speaker == "Instructor: John":
			voice_type = "john"
	elif Global.active_simulator_quest == 2:
		var speaker = name_label.text if (name_label and is_instance_valid(name_label)) else "Marie"
		if "sophie" in speaker.to_lower():
			voice_type = "sophie"
		else:
			voice_type = "marie"
			
	TTSManager.speak(clean_text, voice_type)

func _strip_bbcode(source_text: String) -> String:
	var regex = RegEx.new()
	regex.compile("\\[.*?\\]")
	return regex.sub(source_text, "", true)

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		TTSManager.stop()
