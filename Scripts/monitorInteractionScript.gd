# Scripts/monitorInteractionScript.gd
# Dedicated script file for monitor_interaction.tscn
extends "res://Scripts/monitor_interaction.gd"

# --- Server Tracking Helper Methods ---

func _log_activity_to_server(activity_type: String, elapsed_time: float) -> void:
	# Queued and retried by QuizSyncManager, so a dropped connection never loses the XP.
	if not Global.is_logged_in():
		return
	QuizSyncManager.submit_activity(activity_type, elapsed_time)
	print("[Tracking] Logging activity: ", activity_type, " duration: ", elapsed_time)

func _on_tracking_request_completed(result: int, response_code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	print("[Tracking] Server response code: ", response_code)
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var json = JSON.parse_string(body.get_string_from_utf8())
		if json is Dictionary and json.get("success", false):
			var new_xp = int(json.get("new_total_xp", Global.logged_in_xp))
			Global.logged_in_xp = new_xp
			print("[Tracking] Activity logging succeeded. New XP: ", Global.logged_in_xp)
