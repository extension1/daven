extends RefCounted
# every upgrade lives here. change numbers here, not in 5 different files like a NERD (o7, technoblade)

# order matters man use your OCD in a good way
const BRANCHES: Array[Dictionary] = [
	{"key": "d", "name": "damage", "color": Color(0.92, 0.32, 0.28)},
	{"key": "s", "name": "speed", "color": Color(0.25, 0.72, 0.95)},
	{"key": "c", "name": "crit", "color": Color(0.96, 0.78, 0.2)},
	{"key": "n", "name": "count", "color": Color(0.45, 0.85, 0.35)},
	{"key": "p", "name": "pierce", "color": Color(0.75, 0.45, 0.95)},
]

# max = how many dots around the icon. max 0 means it never ends
const SKILLS: Dictionary = {
	"greed": {"name": "the cardinal sin of greed", "desc": "x2 shards. forever. ", "max": 0, "cost": 200.0, "growth": 3.4},

	"d1": {"name": "hah, made you flinch", "desc": "+1 fireball damage", "max": 3, "cost": 25.0, "growth": 2.5},
	"d2": {"name": "empty cranium", "desc": "+1 daven bonk damage", "max": 5, "cost": 300.0, "growth": 2.8},
	"d3": {"name": "balls.", "desc": "+1 fireball damage", "max": 3, "cost": 6000.0, "growth": 3.5},
	"d4": {"name": "lingering potion of harming", "desc": "+1 to every daven's special power", "max": 3, "cost": 150000.0, "growth": 4.0},
	"d5": {"name": "times two", "desc": "x2 ALL damage", "max": 3, "cost": 4000000.0, "growth": 10.0},

	"s1": {"name": "speedy balls", "desc": "+10% fireball speed", "max": 5, "cost": 25.0, "growth": 2.4},
	"s2": {"name": "coffee at 3am", "desc": "+8% daven launch speed", "max": 5, "cost": 300.0, "growth": 2.4},
	"s3": {"name": "SHPEED", "desc": "spit fireballs 15% faster", "max": 5, "cost": 5000.0, "growth": 2.8},
	"s4": {"name": "made organically", "desc": "+15% fireball speed", "max": 3, "cost": 100000.0, "growth": 3.5},
	"s5": {"name": "water cooling", "desc": "+10% speed on everything", "max": 3, "cost": 1500000.0, "growth": 6.0},

	"c1": {"name": "space + LMB", "desc": "+5% crit chance", "max": 5, "cost": 60.0, "growth": 2.5},
	"c2": {"name": "hit ur shots", "desc": "+5% crit chance", "max": 5, "cost": 900.0, "growth": 2.5},
	"c3": {"name": "headshot", "desc": "+1x crit damage (starts at 3x)", "max": 5, "cost": 8000.0, "growth": 3.0},
	"c4": {"name": "jackpot? hakari?", "desc": "crits give +50% shards", "max": 3, "cost": 120000.0, "growth": 4.0},
	"c5": {"name": "360 noscope", "desc": "20% of crits become 10x", "max": 3, "cost": 3000000.0, "growth": 8.0},

	"n1": {"name": "more balls", "desc": "one more fireball at once", "max": 5, "cost": 15.0, "growth": 3.0},
	"n2": {"name": "auto balls", "desc": "daven spits on his own (F toggles). idle gaming", "max": 1, "cost": 250.0, "growth": 1.0},
	"n3": {"name": "even more balls", "desc": "+2 fireballs", "max": 5, "cost": 6000.0, "growth": 3.2},
	"n4": {"name": "mitosis", "desc": "+4% a broken brick spawns a mini fireball", "max": 5, "cost": 60000.0, "growth": 3.0},
	"n5": {"name": "MOAR BALLS!", "desc": "+5 fireballs", "max": 3, "cost": 5000000.0, "growth": 10.0},

	"p1": {"name": "piercing I balls", "desc": "fireballs pierce +1 brick with leftover damage", "max": 5, "cost": 120.0, "growth": 2.8},
	"p2": {"name": "penetration", "desc": "daven pierces +1 brick with leftover damage", "max": 3, "cost": 900.0, "growth": 3.2},
	"p3": {"name": "J = delta v", "desc": "everything pierces +1 more, fireballs +2", "max": 3, "cost": 10000.0, "growth": 3.5},
	"p4": {"name": "p = m times v", "desc": "+1 damage every time you pierce", "max": 3, "cost": 90000.0, "growth": 4.0},
	"p5": {"name": "wall hacks?", "desc": "+10% chance a pierce loses no damage", "max": 3, "cost": 2000000.0, "growth": 5.0},
}

# what you need before you can buy this one
static func parent_of(id: String) -> String:
	if id == "greed":
		return ""
	var step: int = int(id.substr(1))
	if step <= 1:
		return ""
	return id.substr(0, 1) + str(step - 1)
