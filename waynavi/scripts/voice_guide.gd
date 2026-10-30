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

const CFG_PATH := "user://waynavi.cfg"

var enabled := true
var _voice := ""
var _ring: AudioStreamPlayer


func _ready() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CFG_PATH) == OK:
		enabled = bool(cfg.get_value("voice", "enabled", true))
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
	if OS.is_debug_build():
		print("[voice] ", text)
	var tts := get_node_or_null("/root/TTSManager")
	if tts != null and (str(tts.api_keys.get("openai_api_key", "")) != ""
			or str(tts.api_keys.get("elevenlabs_api_key", "")) != ""):
		tts.speak(text, "sophie")  # always interrupts
		return
	if interrupt:
		DisplayServer.tts_stop()
	var vol := 100
	var g := get_node_or_null("/root/Global")
	if g != null and "speech_volume" in g:
		vol = int(clampf(float(g.speech_volume), 0.0, 1.0) * 100.0)
	DisplayServer.tts_speak(text, _voice, vol)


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
	var tts := get_node_or_null("/root/TTSManager")
	if tts != null:
		tts.stop()
