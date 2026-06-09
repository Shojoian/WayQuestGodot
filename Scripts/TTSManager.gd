# Scripts/TTSManager.gd
extends Node

var audio_player: AudioStreamPlayer
var http_request: HTTPRequest
var api_keys: Dictionary = {}
var cache_dir: String = "user://tts_cache/"

# Active request tracking
var current_text_hash: String = ""
var current_raw_text: String = ""
var current_voice_type: String = ""
var is_request_active: bool = false

func _ready() -> void:
	# Initialize Audio Player
	audio_player = AudioStreamPlayer.new()
	audio_player.bus = &"SFX" # Speech respects SFX bus volume in Godot AudioServer
	add_child(audio_player)
	
	# Initialize HTTP Request
	http_request = HTTPRequest.new()
	add_child(http_request)
	http_request.request_completed.connect(_on_request_completed)
	
	# Load API Keys
	_load_api_keys()
	
	# Ensure Cache Directory Exists
	if not DirAccess.dir_exists_absolute(cache_dir):
		DirAccess.make_dir_recursive_absolute(cache_dir)
		print("[TTSManager] Created cache directory at: ", cache_dir)

func _load_api_keys() -> void:
	# Check for res://api_keys.json (bundled config)
	if FileAccess.file_exists("res://api_keys.json"):
		var file = FileAccess.open("res://api_keys.json", FileAccess.READ)
		if file:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				api_keys = parsed
				print("[TTSManager] Loaded API keys from res://api_keys.json")
			file.close()
			
	# Overwrite with user://api_keys.json if exists (local overrides)
	if FileAccess.file_exists("user://api_keys.json"):
		var file = FileAccess.open("user://api_keys.json", FileAccess.READ)
		if file:
			var parsed = JSON.parse_string(file.get_as_text())
			if parsed is Dictionary:
				for k in parsed:
					api_keys[k] = parsed[k]
				print("[TTSManager] Overlaid API keys from user://api_keys.json")
			file.close()

func speak(text: String, voice_type: String = "sophie") -> void:
	stop()
	
	# Clean text of BBCode tags
	var regex = RegEx.new()
	regex.compile("\\[.*?\\\\]|\\[.*?\\]") # Matches both [tag] and [/tag]
	var clean_text = regex.sub(text, "", true).strip_edges()
	if clean_text == "":
		return
		
	# Prepare cache tracking variables
	current_raw_text = clean_text
	current_voice_type = voice_type
	current_text_hash = (clean_text + "_" + voice_type).md5_text()
	var cache_path = cache_dir + current_text_hash + ".mp3"
	
	# 1. Check bundled resources first
	var res_path = "res://VoicOver/" + voice_type.to_lower() + "/" + current_text_hash + ".mp3"
	if FileAccess.file_exists(res_path):
		var file = FileAccess.open(res_path, FileAccess.READ)
		if file:
			var bytes = file.get_buffer(file.get_length())
			file.close()
			_play_raw_mp3(bytes, voice_type)
			return

	# 2. Check disk cache
	if FileAccess.file_exists(cache_path):
		var file = FileAccess.open(cache_path, FileAccess.READ)
		if file:
			var bytes = file.get_buffer(file.get_length())
			file.close()
			_play_raw_mp3(bytes, voice_type)
			return
			
	# 3. Fetch from API if online
	is_request_active = true
	var err = OK
	
	# Choose provider
	if api_keys.get("openai_api_key", "") != "":
		err = _request_openai(clean_text, voice_type)
	elif api_keys.get("elevenlabs_api_key", "") != "":
		err = _request_elevenlabs(clean_text, voice_type)
	else:
		err = _request_google_translate(clean_text)
		
	if err != OK:
		is_request_active = false
		print("[TTSManager] Failed to initiate API request, falling back to native TTS.")
		_fallback_native(clean_text, voice_type)

func stop() -> void:
	# Stop native TTS
	DisplayServer.tts_stop()
	
	# Stop custom player
	if audio_player and audio_player.playing:
		audio_player.stop()
		
	# Cancel active web request
	if is_request_active and http_request:
		http_request.cancel()
		is_request_active = false

func _request_openai(text: String, voice_type: String) -> Error:
	var url = "https://api.openai.com/v1/audio/speech"
	var headers = [
		"Authorization: Bearer " + api_keys["openai_api_key"].strip_edges(),
		"Content-Type: application/json"
	]
	
	# Onyx or Echo are premium natural male voices. Nova is female.
	var voice = "nova"
	match voice_type.to_lower():
		"john":
			voice = "echo" # Clear youthful male voice
		"marie":
			voice = "shimmer" # Youthful female voice
		_:
			voice = "nova" # Professional female voice
			
	var payload = {
		"model": "tts-1",
		"input": text,
		"voice": voice
	}
	
	return http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func _request_elevenlabs(text: String, voice_type: String) -> Error:
	var voice_id = "21m00Tcm4TlvDq8ikWAM" # Rachel (Sophie - female)
	match voice_type.to_lower():
		"john":
			voice_id = "pNInz6obpgdq5T450xda" # Giovanni (John - male)
		"marie":
			voice_id = "EXAVITQu4vr4xnSDxMaL" # Bella (Marie - female)
			
	var url = "https://api.elevenlabs.io/v1/text-to-speech/" + voice_id
	var headers = [
		"xi-api-key: " + api_keys["elevenlabs_api_key"].strip_edges(),
		"Content-Type: application/json"
	]
	
	var payload = {
		"text": text,
		"model_id": "eleven_monolingual_v1"
	}
	
	return http_request.request(url, headers, HTTPClient.METHOD_POST, JSON.stringify(payload))

func _request_google_translate(text: String) -> Error:
	var url = "https://translate.google.com/translate_tts?ie=UTF-8&client=tw-ob&tl=en&q=" + text.uri_encode()
	var headers = [
		"User-Agent: Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/91.0.4472.124 Safari/537.36"
	]
	return http_request.request(url, headers, HTTPClient.METHOD_GET)

func _on_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	is_request_active = false
	if result != HTTPRequest.RESULT_SUCCESS or response_code != 200:
		print("[TTSManager] HTTP Request failed (code: %d). Falling back to native TTS." % response_code)
		_fallback_native(current_raw_text, current_voice_type)
		return
		
	# Save to local disk cache
	var cache_path = cache_dir + current_text_hash + ".mp3"
	var file = FileAccess.open(cache_path, FileAccess.WRITE)
	if file:
		file.store_buffer(body)
		file.close()
		
	_play_raw_mp3(body, current_voice_type)

func _play_raw_mp3(bytes: PackedByteArray, voice_type: String) -> void:
	var stream = AudioStreamMP3.new()
	stream.data = bytes
	
	audio_player.stream = stream
	
	# Pitch modulation for Google Translate single-voice engine
	# Lowers pitch for John (male student) to simulate a masculine voice
	# High-pitched slightly for Marie (female student)
	match voice_type.to_lower():
		"john":
			audio_player.pitch_scale = 0.82 # Shift down to sound male
		"marie":
			audio_player.pitch_scale = 1.08 # Shift up to sound younger female
		_:
			audio_player.pitch_scale = 1.00 # Standard teacher voice
			
	# Dynamically check speech volume from Global safely
	var speech_vol = 1.0
	var global = get_node_or_null("/root/Global")
	if global and "speech_volume" in global:
		speech_vol = global.speech_volume
		
	if speech_vol > 0.01:
		audio_player.volume_db = linear_to_db(speech_vol)
	else:
		audio_player.volume_db = -80.0
		
	audio_player.play()

func _fallback_native(text: String, voice_type: String) -> void:
	var voice_id = ""
	var pitch = 1.0
	var rate = 1.0
	
	# Dynamically check Global autoload methods and attributes safely (space-isolated environment safety)
	var global = get_node_or_null("/root/Global")
	
	if voice_type == "john":
		if global and global.has_method("get_teenage_male_voice"):
			voice_id = global.get_teenage_male_voice()
		pitch = 1.20
		rate = 1.0
	elif voice_type == "marie":
		if global and global.has_method("get_teenage_female_voice"):
			voice_id = global.get_teenage_female_voice()
		pitch = 1.15
		rate = 1.0
	else: # sophie / default
		if global and global.has_method("get_female_voice"):
			voice_id = global.get_female_voice()
		pitch = 1.05
		rate = 0.95
		
	var speech_vol = 1.0
	if global and "speech_volume" in global:
		speech_vol = global.speech_volume
		
	var volume = int(speech_vol * 100.0)
	DisplayServer.tts_speak(text, voice_id, volume, pitch, rate)
