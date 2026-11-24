extends Node
## Spoken turn-by-turn directions.
##
## Uses the phone's own text-to-speech engine (DisplayServer.tts_speak, which on
## Android is the system TTS), so no audio has to be recorded per instruction
## and it works offline. When the TTSManager autoload has a neural voice key
## (openai_api_key / elevenlabs_api_key in api_keys.json) it speaks through that
## instead: natural voices, cached per sentence, needs internet the first time
## and falls back to the system engine on its own when offline.
##
## Needs project setting audio/general/text_to_speech = true.
##
## Recorded voice comes first: a sentence is split into clips named as in
## waynavi/voice/voice_lines.txt ("In 10 meters, arrive at Social Hall" ->
## in + meters_010 + arrive_at_social_hall). When every clip is in CLIP_DIR they
## play back to back; when any is missing the whole sentence uses TTS instead,
## so one sentence never mixes two voices.

const CFG_PATH := "user://waynavi.cfg"
const CLIP_DIR := "res://waynavi/voice/"
const CLIP_EXTS := ["mp3", "ogg", "wav"]

var enabled := true
var _voice := ""
var _ring: AudioStreamPlayer
var _clip_player: AudioStreamPlayer
var _clip_queue: Array[AudioStream] = []
var _clip_cache: Dictionary = {} # clip name -> AudioStream, or null when not recorded


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		enabled = bool(cfg.get_value("voice", "enabled", true))
	var g := get_node_or_null("/root/Global")
	if g != null and g.has_method("get_female_voice"):
		_voice = str(g.get_female_voice())
	if _voice == "":
		var voices := DisplayServer.tts_get_voices_for_language("en")
		if not voices.is_empty():
			_voice = voices[0]


func set_enabled(on: bool) -> void:
	enabled = on
	if not on:
		stop()
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	cfg.set_value("voice", "enabled", on)
	cfg.save(CFG_PATH)


## Speaks `text`. `interrupt` cuts off whatever is being said (a reroute
## must not wait behind an old instruction).
func say(text: String, interrupt: bool = false) -> void:
	if not enabled or text.strip_edges() == "":
		return
	var clips: Array[AudioStream] = []
	var missing := ""
	for n in clip_names(text):
		var s := _clip(n)
		if s == null:
			missing = n
			clips.clear()
			break
		clips.append(s)
	if OS.is_debug_build():
		print("[voice] ", text, "  (recorded)" if missing == "" else "  (phone voice, no clip: %s)" % missing)
	if not clips.is_empty():
		_play_clips(clips, interrupt)
		return
	var tts := get_node_or_null("/root/TTSManager")
	if tts != null and (str(tts.api_keys.get("openai_api_key", "")) != ""
			or str(tts.api_keys.get("elevenlabs_api_key", "")) != ""):
		tts.speak(text, "sophie")  # always interrupts
		return
	if interrupt:
		DisplayServer.tts_stop()
	DisplayServer.tts_speak(text, _voice, int(_speech_volume() * 100.0))


## The recorded clips a sentence is spoken from, in order.
static func clip_names(text: String) -> PackedStringArray:
	var t := text.strip_edges()
	var m := RegEx.create_from_string("^(After|In) (\\d+) meters?, (.+)$").search(t)
	if m != null:
		return PackedStringArray([m.get_string(1).to_lower(), "meters_%03d" % int(m.get_string(2)), clip_slug(m.get_string(3))])
	m = RegEx.create_from_string("^(.+) for (\\d+) meters?$").search(t)
	if m != null:
		return PackedStringArray([clip_slug(m.get_string(1)), "for", "meters_%03d" % int(m.get_string(2))])
	return PackedStringArray([clip_slug(t)])


## File name for a phrase: "Arrive at Principal's Office" -> arrive_at_principals_office
static func clip_slug(text: String) -> String:
	var s := RegEx.create_from_string("[^a-z0-9]+").sub(text.to_lower().replace("'", ""), "_", true)
	return s.lstrip("_").rstrip("_")


func _clip(clip_name: String) -> AudioStream:
	if not _clip_cache.has(clip_name):
		var stream: AudioStream = null
		for ext in CLIP_EXTS:
			var p: String = CLIP_DIR + clip_name + "." + ext
			if ResourceLoader.exists(p):
				stream = load(p)
				break
		_clip_cache[clip_name] = stream
	return _clip_cache[clip_name]


func _play_clips(clips: Array[AudioStream], interrupt: bool) -> void:
	if _clip_player == null:
		_clip_player = AudioStreamPlayer.new()
		add_child(_clip_player)
		_clip_player.finished.connect(_next_clip)
	if interrupt:
		DisplayServer.tts_stop()
		_clip_queue.clear()
		_clip_player.stop()
	_clip_player.volume_db = linear_to_db(_speech_volume())
	_clip_queue.append_array(clips)
	if not _clip_player.playing:
		_next_clip()


func _next_clip() -> void:
	if _clip_queue.is_empty():
		return
	_clip_player.stream = _clip_queue.pop_front()
	_clip_player.play()


func _speech_volume() -> float:
	var g := get_node_or_null("/root/Global")
	if g != null and "speech_volume" in g:
		return clampf(float(g.speech_volume), 0.0, 1.0)
	return 1.0


## The arrival chime on the SFX bus. Rings even with directions muted: it is a
## notification, not speech.
func ring() -> void:
	if _ring == null:
		_ring = AudioStreamPlayer.new()
		_ring.bus = &"SFX"
		_ring.stream = ring_stream()
		add_child(_ring)
	_ring.play()


## A short four-note chime, made here so the app ships no extra sound file.
static func ring_stream() -> AudioStreamWAV:
	const RATE := 22050
	const LENGTH_S := 1.6
	var notes := [[1318.5, 0.0], [1046.5, 0.18], [1318.5, 0.36], [1568.0, 0.54]]
	var n := int(RATE * LENGTH_S)
	var pcm := PackedByteArray()
	pcm.resize(n * 2)
	for i in n:
		var t := float(i) / RATE
		var s := 0.0
		for note in notes:
			var dt: float = t - float(note[1])
			if dt >= 0.0:
				var f: float = note[0]
				s += (sin(TAU * f * dt) + 0.3 * sin(TAU * 2.0 * f * dt)) * exp(-dt * 4.0)
		pcm.encode_s16(i * 2, int(clampf(s * 0.22, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.data = pcm
	return w


## Leaving WayNavi must not leave queued directions talking over the menus.
func _exit_tree() -> void:
	DisplayServer.tts_stop()


func stop() -> void:
	DisplayServer.tts_stop()
	_clip_queue.clear()
	if _clip_player != null:
		_clip_player.stop()
	var tts := get_node_or_null("/root/TTSManager")
	if tts != null:
		tts.stop()
