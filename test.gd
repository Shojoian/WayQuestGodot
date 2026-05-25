extends SceneTree

class Dummy:
	pass

func _init():
	print("Starting ternary test...")
	var parent_scene = Dummy.new()
	var val = parent_scene.get("Step").get("CONNECT_ETHERNET_ROUTER") if parent_scene.get("Step") else -1
	print("Ternary evaluated successfully, value is: ", val)
	quit(0)
