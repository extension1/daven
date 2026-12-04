extends Node
# the brain. shards, upgrades, davens, saving. autoloaded as "Game"
# if something important is broken its probably in here most likely perhaps

signal skills_changed
signal variant_changed
signal toast(text: String, color: Color)
signal shake(amount: float)
signal ending_reached

const SkillData = preload("res://Scenes/skill_data.gd")
const VariantData = preload("res://Scenes/variant_data.gd")

const SAVE_PATH := "user://daven_save.json"
const FAST_SCALE := 5.0
const AUTOSAVE_EVERY := 20.0

const BASE_FIREBALLS := 2
const BASE_FIREBALL_SPEED := 520.0
const BASE_LAUNCH_SPEED := 600.0
const BASE_COOLDOWN := 0.45
const MAX_ABILITY := 5

var shards: float = 0.0
var total_broken: int = 0
var play_time: float = 0.0
var skills: Dictionary = {}
var unlocked: Array = ["og"]
var ability_levels: Dictionary = {}
var variant: String = "og"
var auto_spit: bool = true
var volume: float = 0.8
var ending_seen: bool = false

# world stuff so the holes stay there when you come back
var changed_cells: Dictionary = {} # Vector2i -> layers left (0 = gone)
var hand_relic: Vector2i = Vector2i.ZERO
var hand_relic_placed: bool = false

var in_run: bool = false
var fast_forward: bool = false
var _slow: Dictionary = {}

var shards_per_sec: float = 0.0
var _recent_gain: float = 0.0
var _rate_timer: float = 0.0
var _autosave_timer: float = 0.0

func _ready() -> void:
	load_game()
	apply_volume()

func _process(delta: float) -> void:
	if not in_run:
		return
	# real seconds, slow-mo shouldnt mess with the stats
	var real: float = delta / maxf(Engine.time_scale, 0.001)
	play_time += real

	_rate_timer += real
	if _rate_timer >= 1.0:
		var rate: float = _recent_gain / _rate_timer
		# inf - inf = nan and nan ruins everything forever
		if is_inf(rate) or is_inf(shards_per_sec):
			shards_per_sec = INF
		else:
			shards_per_sec = lerpf(shards_per_sec, rate, 0.5)
		_recent_gain = 0.0
		_rate_timer = 0.0

	_autosave_timer += real
	if _autosave_timer >= AUTOSAVE_EVERY:
		_autosave_timer = 0.0
		save_game()

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST and in_run:
		save_game()

# ---------- money ----------

func add_shards(amount: float) -> void:
	shards += amount
	_recent_gain += amount
	_check_ending()

func _check_ending() -> void:
	if is_inf(shards) and not ending_seen:
		ending_seen = true
		ending_reached.emit()

func shard_mult() -> float:
	return pow(2.0, level("greed"))

# ---------- skill tree ----------

func level(id: String) -> int:
	return int(skills.get(id, 0))

func cost_of(id: String) -> float:
	var data: Dictionary = SkillData.SKILLS[id]
	return floorf(data["cost"] * pow(data["growth"], level(id)))

func is_maxed(id: String) -> bool:
	var max_level: int = SkillData.SKILLS[id]["max"]
	return max_level > 0 and level(id) >= max_level

func is_open(id: String) -> bool:
	var parent: String = SkillData.parent_of(id)
	return parent == "" or level(parent) > 0

func can_buy(id: String) -> bool:
	if is_maxed(id) or not is_open(id):
		return false
	var cost: float = cost_of(id)
	return not is_inf(cost) and shards >= cost

func buy(id: String) -> bool:
	if not can_buy(id):
		return false
	shards -= cost_of(id)
	skills[id] = level(id) + 1
	skills_changed.emit()
	return true

# ---------- stats (upgrades turn into numbers here) ----------

func ability(id: String) -> int:
	return int(ability_levels.get(id, 0)) + level("d4")

func max_fireballs() -> int:
	return BASE_FIREBALLS + level("n1") + 2 * level("n3") + 5 * level("n5")

func fire_cooldown() -> float:
	return BASE_COOLDOWN * pow(0.85, level("s3"))

func _overclock() -> float:
	return 1.0 + 0.1 * level("s5")

func fireball_speed(id: String) -> float:
	var mult: float = 1.0 + 0.1 * level("s1") + 0.15 * level("s4")
	var v: Dictionary = VariantData.get_variant(id)
	# capped so they dont yeet through walls
	return minf(BASE_FIREBALL_SPEED * mult * _overclock() * v["speed"], 2200.0)

func daven_speed(id: String) -> float:
	var v: Dictionary = VariantData.get_variant(id)
	return minf(BASE_LAUNCH_SPEED * (1.0 + 0.08 * level("s2")) * _overclock() * v["speed"], 1800.0)

func _damage_mult() -> int:
	return 1 << level("d5")

func fireball_damage(id: String) -> int:
	var dmg: int = 1 + level("d1") + level("d3")
	if id == "og":
		@warning_ignore("integer_division")
		dmg += ability("og") / 2
	return dmg * _damage_mult()

func body_damage(id: String) -> int:
	var dmg: int = 1 + level("d2")
	if id == "og":
		@warning_ignore("integer_division")
		dmg += ability("og") / 2
	return dmg * _damage_mult()

func fireball_pierce() -> int:
	return level("p1") + 2 * level("p3")

func body_pierce() -> int:
	return level("p2") + level("p3")

func drill_count(id: String) -> int:
	# line daven's whole thing: goes THROUGH broken bricks even with no leftover
	if id != "axis":
		return 0
	@warning_ignore("integer_division")
	return 1 + ability("axis") / 2

func crit_chance() -> float:
	return 0.05 * (level("c1") + level("c2"))

# returns [damage, shard bonus multiplier, was it a crit]
func roll_hit(base: int) -> Array:
	if randf() >= crit_chance():
		return [base, 1.0, false]
	var mult: int = 3 + level("c3")
	if randf() < 0.2 * level("c5"):
		mult = 10
	return [base * mult, 1.0 + 0.5 * level("c4"), true]

# ---------- davens ----------

func locked_variants() -> Array:
	var out: Array = []
	for v in VariantData.LIST:
		if not unlocked.has(v["id"]):
			out.append(v["id"])
	return out

func unlock_variant(id: String) -> void:
	if unlocked.has(id):
		return
	unlocked.append(id)
	variant_changed.emit()

func set_variant(id: String) -> bool:
	if not unlocked.has(id) or variant == id:
		return false
	variant = id
	variant_changed.emit()
	return true

func level_up_ability(id: String) -> bool:
	var now: int = int(ability_levels.get(id, 0))
	if now >= MAX_ABILITY:
		return false
	ability_levels[id] = now + 1
	return true

# ---------- time ----------
# slow-mo (aiming, qte) and the gotta go fast button both want Engine.time_scale
# so only this function is allowed to touch it

func set_slow(key: String, factor: float) -> void:
	if factor >= 1.0:
		_slow.erase(key)
	else:
		_slow[key] = factor
	_apply_time_scale()

func set_fast(on: bool) -> void:
	fast_forward = on
	_apply_time_scale()

func reset_time() -> void:
	_slow.clear()
	fast_forward = false
	_apply_time_scale()

func _apply_time_scale() -> void:
	var slow: float = 1.0
	for factor in _slow.values():
		slow = minf(slow, factor)
	Engine.time_scale = slow * (FAST_SCALE if fast_forward else 1.0)
	Engine.max_physics_steps_per_frame = 16 if fast_forward else 8

# ---------- saving ----------

func apply_volume() -> void:
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(volume, 0.0001)))
	AudioServer.set_bus_mute(0, volume <= 0.001)

func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)

func save_game() -> void:
	var cells: Array = []
	for cell in changed_cells:
		cells.append([cell.x, cell.y, changed_cells[cell]])
	var data: Dictionary = {
		"version": 1,
		# json cant do infinity so it goes in as a string
		"shards": "inf" if is_inf(shards) else shards,
		"total_broken": total_broken,
		"play_time": play_time,
		"skills": skills,
		"unlocked": unlocked,
		"ability_levels": ability_levels,
		"variant": variant,
		"auto_spit": auto_spit,
		"volume": volume,
		"ending_seen": ending_seen,
		"hand_relic": [hand_relic.x, hand_relic.y, hand_relic_placed],
		"cells": cells,
	}
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("couldnt save, error %d" % FileAccess.get_open_error())
		return
	file.store_string(JSON.stringify(data, "", true, true))

func load_game() -> bool:
	if not has_save():
		return false
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not parsed is Dictionary:
		push_warning("save file is cooked, starting fresh")
		return false
	var data: Dictionary = parsed
	_clear()
	var raw: Variant = data.get("shards", 0.0)
	shards = INF if raw is String else float(raw)
	total_broken = int(data.get("total_broken", 0))
	play_time = float(data.get("play_time", 0.0))
	for id in data.get("skills", {}):
		if SkillData.SKILLS.has(id):
			skills[id] = int(data["skills"][id])
	for id in data.get("unlocked", []):
		if not unlocked.has(id):
			unlocked.append(id)
	for id in data.get("ability_levels", {}):
		ability_levels[id] = int(data["ability_levels"][id])
	variant = str(data.get("variant", "og"))
	if not unlocked.has(variant):
		variant = "og"
	auto_spit = bool(data.get("auto_spit", true))
	volume = float(data.get("volume", 0.8))
	ending_seen = bool(data.get("ending_seen", false))
	var relic: Array = data.get("hand_relic", [0, 0, false])
	hand_relic = Vector2i(int(relic[0]), int(relic[1]))
	hand_relic_placed = bool(relic[2])
	for entry in data.get("cells", []):
		changed_cells[Vector2i(int(entry[0]), int(entry[1]))] = int(entry[2])
	return true

func _clear() -> void:
	shards = 0.0
	total_broken = 0
	play_time = 0.0
	skills = {}
	unlocked = ["og"]
	ability_levels = {}
	variant = "og"
	auto_spit = true
	ending_seen = false
	changed_cells = {}
	hand_relic = Vector2i.ZERO
	hand_relic_placed = false
	shards_per_sec = 0.0
	_recent_gain = 0.0

# nuke it all
func new_game() -> void:
	_clear()
	reset_time()
	if has_save():
		DirAccess.remove_absolute(SAVE_PATH)
