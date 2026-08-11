# Scripts/monitorInteractionScript.gd
# Dedicated script file for monitor_interaction.tscn
extends "res://Scripts/monitor_interaction.gd"

# --- Server Tracking Helper Methods ---

func _log_activity_to_server(activity_type: String, elapsed_time: float) -> void:
	if not Global.is_logged_in():
		return
	if not tracking_http:
		return
		
	var body = (
		"token=" + Global.auth_token.uri_encode() +
		"&quest_type=" + activity_type.uri_encode() +
		"&time_seconds=" + str(elapsed_time).uri_encode()
	)
	var headers = ["Content-Type: application/x-www-form-urlencoded"]
	tracking_http.request(
		Global.api_base + "/exp_log.php",
		headers,
		HTTPClient.METHOD_POST,
		body
	)
	print("[Tracking] Logging activity: ", activity_type, " duration: ", elapsed_time)

func _on_tracking_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	print("[Tracking] Server response code: ", response_code)
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json is Dictionary and json.get("success", false):
			var new_xp = int(json.get("new_total_xp", Global.logged_in_xp))
			Global.logged_in_xp = new_xp
			print("[Tracking] Activity logging succeeded. New XP: ", Global.logged_in_xp)
