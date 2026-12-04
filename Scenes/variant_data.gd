extends RefCounted
# the davens from other universes too lazy to type lore here gto read it on the readme or some
# speed = multiplier on both daven and his fireballs
# tint_amount 0 = normal brown hedgehog

const LIST: Array[Dictionary] = [
	{"id": "og", "name": "Daven", "desc": "he's just plain old him. what else do you need?",
		"color": Color(1.0, 0.62, 0.2), "tint_amount": 0.0, "speed": 1.0},
	{"id": "axis", "name": "Axiven", "desc": "oHMM YES I LIKE DIRECTIONS",
		"color": Color(0.3, 0.6, 1.0), "tint_amount": 0.85, "speed": 1.15},
	{"id": "poison", "name": "Venoven", "desc": "i mean like... poison is pretty self explanatory? i hope.",
		"color": Color(0.4, 0.95, 0.35), "tint_amount": 0.85, "speed": 0.95},
	{"id": "zoom", "name": "SPEEDven", "desc": "look man.... gotta go fast",
		"color": Color(1.0, 0.45, 0.8), "tint_amount": 0.85, "speed": 1.65},
	{"id": "boom", "name": "Explodiven", "desc": "megumin would like this guy",
		"color": Color(1.0, 0.2, 0.2), "tint_amount": 0.85, "speed": 0.9},
	{"id": "zap", "name": "Pikaven", "desc": "if the internet's resident electric mouse and a hedgehog had a baby",
		"color": Color(1.0, 0.95, 0.25), "tint_amount": 0.85, "speed": 1.05},
	{"id": "fire", "name": "Arsoven", "desc": "see, there's this cool thing called arson-",
		"color": Color(1.0, 0.38, 0.05), "tint_amount": 0.95, "speed": 1.0},
]

static func get_variant(id: String) -> Dictionary:
	for v in LIST:
		if v["id"] == id:
			return v
	return LIST[0]
