# Scripts/ui/TouchTextRewriter.gd
# Phones only (Global adds it): keeps on-screen text in touch wording. Most mission instructions
# are written for keyboard and mouse ("Press [E] to ...", "click", "Exit Monitor [ESC]") and are set
# from hundreds of places, so instead of changing each one this node watches the labels and buttons
# that enter the tree and rewrites their text with InputPrompts whenever it changes.
extends Node

const InputPrompts := preload("res://Scripts/ui/InputPrompts.gd")
## Seconds between checks. Text set in between shows its keyboard wording for at most this long.
const INTERVAL := 0.15

var _tracked: Array = []        # [WeakRef, instance id]
var _seen: Dictionary = {}      # instance id -> the text it had after the last check
var _t: float = 0.0
var _hot: Dictionary = {}       # instance id -> WeakRef; labels already rewritten, checked every frame


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = 1000  # run after game scripts, so a prompt they rewrite each frame is fixed before drawing
	get_tree().node_added.connect(_on_node_added)
	for n in get_tree().root.find_children("*", "Control", true, false):
		_on_node_added(n)


func _on_node_added(n: Node) -> void:
	if n is Label or n is RichTextLabel or n is Button:
		_tracked.append([weakref(n), n.get_instance_id()])


func _process(delta: float) -> void:
	# Prompts set every frame ("Press E to ...") would flip back to keyboard wording between checks.
	for id in _hot.keys():
		var h = (_hot[id] as WeakRef).get_ref()
		if h == null:
			_hot.erase(id)
		elif (h as CanvasItem).is_visible_in_tree():
			_rewrite(h, id)
	_t += delta
	if _t < INTERVAL:
		return
	_t = 0.0
	var keep: Array = []
	for entry in _tracked:
		var n = (entry[0] as WeakRef).get_ref()
		if n == null:
			_seen.erase(entry[1])
			continue
		keep.append(entry)
		if (n as CanvasItem).is_visible_in_tree():
			_rewrite(n, entry[1])
	_tracked = keep


func _rewrite(n: Control, id: int) -> void:
	var text: String = n.get("text")
	if _seen.get(id) == text:
		return
	var out := InputPrompts.for_touch(text)
	if out != text:
		n.set("text", out)
		_hot[id] = weakref(n)
	_seen[id] = out
