# Scripts/npc/NpcChatter.gd
# What the classmates in the lab say when you talk to them: a tip, a piece of trivia or just a
# random topic. random_line() never gives the same line twice in a row.
class_name NpcChatter
extends RefCounted

const TIPS := [
	"Tip: always shut down and unplug the PC before you touch anything inside.",
	"Tip: touch the metal case first, so static does not fry the parts.",
	"Tip: RAM goes in with a firm, even push until both clips click.",
	"Tip: only a pea-sized drop of thermal paste on the CPU. More is not better.",
	"Tip: compressed air in short bursts, and keep the can upright.",
	"Tip: spray the cleaner on the cloth, never directly on the screen or the parts.",
	"Tip: for a T568B cable the colour order is the same at both ends.",
	"Tip: test every crimped cable with a cable tester before you trust it.",
	"Tip: no picture? Check the monitor cable and the power cable before blaming the PC.",
	"Tip: make a restore point before installing drivers.",
	"Tip: a static IP must be unique, or two devices will fight over it.",
	"Tip: ping 127.0.0.1 checks the PC's own network software.",
	"Tip: label your cables. Future you will say thanks.",
	"Tip: read the checklist on the left, one step at a time. Skipping ahead just makes more work.",
	"Tip: you can ask the instructor again. Look at them and press E.",
]

const TRIVIA := [
	"Did you know? The first computer mouse was made of wood, in 1964.",
	"Did you know? The first 1 GB hard drive in 1980 weighed over 200 kg.",
	"Did you know? \"Wi-Fi\" does not stand for anything. It is just a catchy name.",
	"Did you know? The first computer bug was a real moth stuck in a relay, in 1947.",
	"Did you know? An IP address like 192.168.1.1 is only used inside your own network.",
	"Did you know? A modern phone is more powerful than the computers that sent people to the Moon.",
	"Did you know? The QWERTY layout was made to stop old typewriters from jamming.",
	"Did you know? Ethernet was invented in 1973 and is still the main way to wire a network.",
	"Did you know? Cat6 cables can carry 10 gigabit per second over short distances.",
	"Did you know? The first website is still online. It was made at CERN in 1991.",
	"Did you know? One byte is 8 bits, and one letter usually takes one byte.",
	"Did you know? SSDs have no moving parts, so they are quiet and survive bumps better than hard drives.",
	"Did you know? The Windows key was added to keyboards in 1994.",
	"Did you know? CPU stands for Central Processing Unit. It is often called the brain of the PC.",
]

const TOPICS := [
	"I hope the canteen has adobo today. I am starving.",
	"Did you finish the homework for tomorrow? Me neither.",
	"This room is so cold. Who set the aircon to penguin mode?",
	"I want to build my own gaming PC one day. Saving up every week!",
	"My cousin says computer repair is a great side job. Maybe he is right.",
	"Sir John explains things so clearly. Ma'am Marie's quizzes are the tricky ones, though.",
	"I love the quiet hum of this room. Almost like a fridge.",
	"Last week I fixed my neighbour's PC. It was only a loose power cable!",
	"I always sit at this PC. It feels lucky.",
	"Break time soon. Do you want to go out to the field?",
	"My phone is at two percent again. Nobody has a charger?",
	"I tried reading the motherboard manual. It has more pages than my novel.",
	"Rain is coming, I think. My umbrella is in my other bag. Of course.",
	"Working with cables is relaxing, until they tangle.",
	"I scored well on the last quiz. The Quiz Bank is a good way to practise.",
]

static var _last: String = ""


## kind: "tip", "trivia", "topic" or "" for any.
static func random_line(kind: String = "") -> String:
	var pool: Array
	match kind:
		"tip": pool = TIPS
		"trivia": pool = TRIVIA
		"topic": pool = TOPICS
		_: pool = TIPS + TRIVIA + TOPICS
	var line: String = pool[randi() % pool.size()]
	var guard := 0
	while line == _last and guard < 6:
		line = pool[randi() % pool.size()]
		guard += 1
	_last = line
	return line
