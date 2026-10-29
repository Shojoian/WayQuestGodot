# Scripts/audio/GameAudio.gd
# Autoload "GameAudio": the game's own small sound set, generated in code (no audio files needed),
# plus the room ambience, NPC voices and the haptic cues (phone vibration, gamepad rumble).
#
#   GameAudio.play("notify")            one-shot effect on the SFX bus
#   GameAudio.voice("john")             a short NPC "voice" murmur for that character
#   GameAudio.vibrate(120)              phone / gamepad pulse (Settings: Vibration)
#   GameAudio.part_placed()             knock + camera shake when a part clicks in
# Ambience (room hum plus now and then a keyboard, a cough, a chair) starts by itself in every
# first-person scene and stops in menus. Settings: Ambient sound.
extends Node

const RATE := 22050

var _cache: Dictionary = {}
var _pool: Array[AudioStreamPlayer] = []
var _ambience: AudioStreamPlayer
var _music: AudioStreamPlayer          # soft classroom music while you are in a room
var _event_timer: float = 6.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_rng.randomize()
	Global.mission_completed.connect(_on_mission_completed)
	QuizInbox.arrived.connect(_on_quiz_arrived)
	if DisplayServer.get_name() == "headless":
		set_process(false)
		return
	for i in 8:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
		add_child(p)
		_pool.append(p)
	_ambience = AudioStreamPlayer.new()
	_ambience.bus = _pool[0].bus
	_ambience.volume_db = -27.0
	add_child(_ambience)
	_music = AudioStreamPlayer.new()
	_music.bus = &"Music" if AudioServer.get_bus_index(&"Music") >= 0 else _pool[0].bus
	_music.volume_db = -17.0
	var track := load("res://Sounds/classroombgm.mp3") as AudioStreamMP3
	if track:
		track.loop = true
		_music.stream = track
	add_child(_music)


func _process(delta: float) -> void:
	var scene := get_tree().current_scene
	var in_room: bool = scene != null and scene.get("player_camera") != null and Global.ambience_enabled
	if in_room and not get_tree().paused:
		if not _ambience.playing:
			_ambience.stream = _sound("hum")
			_ambience.play()
		if _music.stream and not _music.playing:
			_music.play()
		_event_timer -= delta
		if _event_timer <= 0.0:
			_event_timer = _rng.randf_range(7.0, 18.0)
			var pick: String = ["keys", "cough", "chair", "voice_low", "keys", "voice_mid"][_rng.randi() % 6]
			play(pick, -22.0, _rng.randf_range(0.92, 1.08))
	elif not get_tree().paused:
		if _ambience.playing:
			_ambience.stop()
		if _music.playing:
			_music.stop()


# ── Public API ──────────────────────────────────────────────────────────────

func play(sound: String, volume_db: float = -6.0, pitch: float = 1.0) -> void:
	if _pool.is_empty():
		return
	var stream := _sound(sound)
	if stream == null:
		return
	var voice_player: AudioStreamPlayer = _pool[0]
	for p in _pool:
		if not p.playing:
			voice_player = p
			break
	voice_player.stream = stream
	voice_player.volume_db = volume_db
	voice_player.pitch_scale = pitch
	voice_player.play()


## A short murmur for an NPC. `who` is "sophie", "john", "marie", or anything else for a student.
func voice(who: String = "") -> void:
	var kind := "voice_mid"
	match who:
		"john": kind = "voice_low"
		"sophie", "marie": kind = "voice_high"
	play(kind, -12.0, _rng.randf_range(0.93, 1.1))


func vibrate(ms: int = 100) -> void:
	if not Global.vibration_enabled:
		return
	if OS.has_feature("android") or OS.has_feature("ios"):
		Input.vibrate_handheld(ms)
	elif not Input.get_connected_joypads().is_empty():
		Input.start_joy_vibration(Input.get_connected_joypads()[0], 0.35, 0.35, float(ms) / 1000.0)


## Knock sound and a small camera shake when a part clicks into the PC.
func part_placed() -> void:
	play("place", -4.0, _rng.randf_range(0.95, 1.05))
	shake_camera(0.03, 0.18)


func shake_camera(power: float = 0.05, seconds: float = 0.25) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var fp: Variant = scene.get("_fp")
	if fp != null and is_instance_valid(fp):
		fp.shake(power, seconds)


# ── Reactions ───────────────────────────────────────────────────────────────

func _on_quiz_arrived(_quiz: Dictionary) -> void:
	play("notify", -4.0)
	vibrate(90)
	get_tree().create_timer(0.18).timeout.connect(vibrate.bind(90))


func _on_mission_completed(_quest_id: int) -> void:
	play("success", -3.0)
	shake_camera(0.06, 0.45)
	vibrate(250)


# ── Sound library (built on first use) ──────────────────────────────────────

func _sound(sound: String) -> AudioStreamWAV:
	if _cache.has(sound):
		return _cache[sound]
	var s: PackedFloat32Array
	var loop := false
	match sound:
		"notify":
			s = _concat([_bell(880.0, 0.16), _bell(1320.0, 0.26)])
		"success":
			s = _mix([_bell(523.25, 0.5, 0.0), _bell(659.25, 0.5, 0.09), _bell(783.99, 0.5, 0.18), _bell(1046.5, 0.7, 0.27)])
		"error":
			s = _tone(150.0, 0.22, 7.0, 0.5, true)
		"tick":
			s = _tone(1800.0, 0.025, 90.0, 0.4)
		"toggle_on":
			s = _concat([_tone(620.0, 0.05, 25.0, 0.45), _tone(930.0, 0.07, 22.0, 0.45)])
		"toggle_off":
			s = _concat([_tone(930.0, 0.05, 25.0, 0.45), _tone(620.0, 0.07, 22.0, 0.45)])
		"place":
			s = _mix([_sweep(170.0, 60.0, 0.14, 18.0, 0.9), _noise(0.05, 70.0, 0.35, 0.25)])
		"whoosh":
			s = _noise(0.35, 6.0, 0.25, 0.6, true)
		"send":
			s = _concat([_tone(500.0, 0.05, 20.0, 0.4), _tone(750.0, 0.05, 20.0, 0.4), _tone(1000.0, 0.09, 16.0, 0.4)])
		"step":
			s = _mix([_sweep(95.0, 55.0, 0.09, 38.0, 0.7), _noise(0.07, 60.0, 0.4, 0.78)])
		"land":
			s = _mix([_sweep(120.0, 45.0, 0.2, 14.0, 0.9), _noise(0.1, 35.0, 0.45, 0.75)])
		"jump":
			s = _noise(0.14, 18.0, 0.22, 0.6, true)
		"keys":
			s = _keys()
		"cough":
			s = _concat([_noise(0.09, 22.0, 0.5, 0.5, true), _silence(0.07), _noise(0.12, 18.0, 0.45, 0.5, true)])
		"chair":
			s = _sweep(240.0, 150.0, 0.32, 5.0, 0.18, true)
		"voice_low":
			s = _voice(110.0)
		"voice_mid":
			s = _voice(150.0)
		"voice_high":
			s = _voice(215.0)
		"hum":
			s = _hum()
			loop = true
		_:
			return null
	var w := _wav(s, loop)
	_cache[sound] = w
	return w


static func _wav(samples: PackedFloat32Array, loop: bool = false) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = samples.size()
	return w


static func _count(seconds: float) -> int:
	return maxi(int(seconds * RATE), 1)


static func _silence(seconds: float) -> PackedFloat32Array:
	var a := PackedFloat32Array()
	a.resize(_count(seconds))
	return a


## A decaying sine (`decay` per second); `rough` adds odd harmonics for a buzzier tone.
static func _tone(freq: float, seconds: float, decay: float, vol: float, rough: bool = false) -> PackedFloat32Array:
	var n := _count(seconds)
	var a := PackedFloat32Array()
	a.resize(n)
	for i in n:
		var t := float(i) / RATE
		var v := sin(TAU * freq * t)
		if rough:
			v += sin(TAU * freq * 3.0 * t) * 0.35 + sin(TAU * freq * 5.0 * t) * 0.15
		a[i] = v * exp(-decay * t) * vol * minf(float(i) / 40.0, 1.0)
	return a


## A bell: fundamental plus a bright partial, slow decay.
static func _bell(freq: float, seconds: float, delay: float = 0.0) -> PackedFloat32Array:
	var n := _count(seconds + delay)
	var a := PackedFloat32Array()
	a.resize(n)
	var start := _count(delay) if delay > 0.0 else 0
	for i in range(start, n):
		var t := float(i - start) / RATE
		var v := sin(TAU * freq * t) + 0.35 * sin(TAU * freq * 2.76 * t) * exp(-9.0 * t)
		a[i] = v * exp(-6.0 * t) * 0.3 * minf(float(i - start) / 30.0, 1.0)
	return a


static func _sweep(f0: float, f1: float, seconds: float, decay: float, vol: float, wobble: bool = false) -> PackedFloat32Array:
	var n := _count(seconds)
	var a := PackedFloat32Array()
	a.resize(n)
	var phase := 0.0
	for i in n:
		var t := float(i) / RATE
		var f := lerpf(f0, f1, t / seconds)
		if wobble:
			f += sin(t * 55.0) * 14.0
		phase += TAU * f / RATE
		a[i] = sin(phase) * exp(-decay * t) * vol * minf(float(i) / 40.0, 1.0)
	return a


## Noise burst through a one-pole low-pass. `smooth` 0..1 (higher = darker); `swell` = soft fade in/out.
func _noise(seconds: float, decay: float, vol: float, smooth: float, swell: bool = false) -> PackedFloat32Array:
	var n := _count(seconds)
	var a := PackedFloat32Array()
	a.resize(n)
	var y := 0.0
	for i in n:
		var x := _rng.randf_range(-1.0, 1.0)
		y = y * smooth + x * (1.0 - smooth)
		var env := exp(-decay * float(i) / RATE)
		if swell:
			env = sin(PI * float(i) / n)
		a[i] = y * env * vol * 1.8
	return a


func _keys() -> PackedFloat32Array:
	var parts: Array = []
	for i in 6:
		parts.append(_noise(0.012, 150.0, 0.55, 0.15))
		parts.append(_silence(_rng.randf_range(0.04, 0.16)))
	return _concat(parts)


## A made-up syllable string: a buzzing source with a vowel-like shape and a wobbling pitch.
func _voice(f0: float) -> PackedFloat32Array:
	var parts: Array = []
	for syl in _rng.randi_range(2, 3):
		var n := _count(_rng.randf_range(0.1, 0.17))
		var a := PackedFloat32Array()
		a.resize(n)
		var f := f0 * _rng.randf_range(0.9, 1.15)
		var form := _rng.randf_range(2.0, 6.0)        # which harmonic is boosted (the "vowel")
		var phase := 0.0
		for i in n:
			var t := float(i) / RATE
			phase += TAU * (f + sin(t * 30.0) * 4.0) / RATE
			var v := 0.0
			for h in range(1, 9):
				var w := exp(-pow(float(h) - form, 2.0) / 2.0)
				v += sin(phase * h) * w / float(h) * 2.0
			a[i] = v * sin(PI * float(i) / n) * 0.32
		parts.append(a)
		parts.append(_silence(_rng.randf_range(0.02, 0.07)))
	return _concat(parts)


## Two seconds of low machine hum (whole cycles, so the loop is seamless) with a faint air hiss.
func _hum() -> PackedFloat32Array:
	var n := _count(2.0)
	var a := PackedFloat32Array()
	a.resize(n)
	var y := 0.0
	for i in n:
		var t := float(i) / RATE
		y = y * 0.97 + _rng.randf_range(-1.0, 1.0) * 0.03
		a[i] = sin(TAU * 60.0 * t) * 0.5 + sin(TAU * 120.0 * t) * 0.25 + sin(TAU * 180.0 * t) * 0.08 + y * 2.2
	return a


static func _concat(parts: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for p in parts:
		out.append_array(p)
	return out


static func _mix(parts: Array) -> PackedFloat32Array:
	var n := 0
	for p in parts:
		n = maxi(n, (p as PackedFloat32Array).size())
	var out := PackedFloat32Array()
	out.resize(n)
	for p in parts:
		var arr := p as PackedFloat32Array
		for i in arr.size():
			out[i] += arr[i]
	return out
