# Scripts/ui/InputPrompts.gd
# On phones and tablets, rewrites instructions written for keyboard and mouse ("press E",
# "press Space", "click") into touch wording ("tap the Interact button", "tap"). On desktop the text
# is returned unchanged. Use it for text that is shown, not spoken: recorded voice-over clips are
# looked up by their exact line, so TTS keeps the original wording.
#
#   const InputPrompts := preload("res://Scripts/ui/InputPrompts.gd")
#   label.text = InputPrompts.adapt("Press E to talk.")   # phone: "Tap the Interact button to talk."
extends RefCounted

static var _rules: Array = []


## `text` as it should read on this device.
static func adapt(text: String) -> String:
	if not Global.is_mobile:
		return text
	return for_touch(text)


## The touch wording of `text` on any device (adapt() uses it on phones; handy for tests).
static func for_touch(text: String) -> String:
	if _rules.is_empty():
		_build_rules()
	var out := text
	for rule in _rules:
		out = (rule[0] as RegEx).sub(out, rule[1], true)
	return out


static func _build_rules() -> void:
	# Key shortcuts in brackets, such as "(or press [1])" or "(or pressing [4] and [5])", have no
	# touch equivalent: drop the hint.
	_rule("\\s*\\(or press(?:ing)? [^)]*\\)", "")
	_rule("\\s*by pressing \\[I\\]", "")
	_both("or press \\[\\d-\\d\\] to equip", "and tap it in the tool bar to equip")
	_both("press \\[\\d-\\d\\] or (?:tap|click)", "tap")
	_rule("^1 2 3 4\\s+/\\s+Mouse wheel$", "Tap a tool")
	# BIOS (COC 1.3): on a phone the tabs and items are tapped, and the POST screen has a button.
	_rule("\\[←/→\\] Navigate Tabs.*\\[ESC\\] Exit", "Tap a tab to open it and an item to change it")
	_both("press \\[DEL\\] or \\[F2\\] \\(or tap the button\\)", "tap the button")
	_both("press \\[?DEL\\]?(?: or | / )\\[?F2\\]?", "tap Enter BIOS Setup")
	_both("press \\[?F10\\]? or select", "select")
	_both("press \\[?F10\\]? to", "use Save Changes and Reset (Save & Exit tab) to")
	_both("press \\[RIGHT ARROW\\] to navigate from \\w+ tab to (\\w+) tab", "tap the $1 tab")
	_both("press \\[RIGHT ARROW\\] for the", "tap the")
	_both("press any key or click", "tap")
	_both("press \\[ESC\\] to exit", "tap Exit to leave")
	# Interact: "press [color=yellow][E][/color]" in dialogue, "press [E]" / "press E" in objectives.
	_both("press \\[color=yellow\\]\\[E\\]\\[/color\\]", "tap the [color=yellow]Interact[/color] button")
	_both("press \\[E\\]", "tap the Interact button")
	_both("press E\\b", "tap the Interact button")
	_both("press Q to put it away", "tap it in your inventory to put it away")
	_both("keys 1-4 or the mouse wheel choose a tool", "tap a tool in the tool bar to choose it")
	# Space advances the dialogue; on a phone that is a tap on the dialogue box.
	_both("press Space or click", "tap")
	_both("press Space to proceed", "tap the dialogue to continue")
	_both("press Space", "tap the dialogue")
	_rule("\\s*\\(or hold the left mouse\\)", "")
	_both("hold the left mouse", "hold the Interact button")
	_both("right-click or click", "tap")
	_both("double-click", "double-tap")
	_both("left-click", "tap")
	_both("left click", "tap")
	_both("click\\b", "tap")
	# Key hints on buttons and labels: "Exit Monitor [ESC]", "Inventory [I]", "Run... [Win + R]",
	# "Stand Up (E)". On a phone the button itself is tapped.
	_rule("^\\[(?:ESC|Esc|Tab|TAB|E|F|I|L|P|Q|T|X|Win \\+ R)\\]\\s+", "")
	_rule("\\s*\\[(?:ESC|Esc|Tab|TAB|E|F|I|L|P|Q|T|X|Win \\+ R)\\]", "")
	_rule("\\s*\\((?:E|F|Esc|ESC)\\)", "")


## Adds the rule as written and with its first letter capitalised ("press" and "Press").
static func _both(pattern: String, replacement: String) -> void:
	_rule(pattern, replacement)
	_rule(pattern[0].to_upper() + pattern.substr(1), replacement[0].to_upper() + replacement.substr(1))


static func _rule(pattern: String, replacement: String) -> void:
	var re := RegEx.new()
	if re.compile(pattern) == OK:
		_rules.append([re, replacement])
