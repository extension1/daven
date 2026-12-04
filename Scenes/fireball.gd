extends Node2D
# B A L L S

const VariantData = preload("res://Scenes/variant_data.gd")
const FIRE_TEX = preload("res://placeholders/particles/fire_01.png")
const GLOW_TEX = preload("res://placeholders/particles/circle_05.png")

const RADIUS := 14.0
const LEASH := 1600.0 # dont let them wander off into the unloaded void
const MINI_LIFE := 3.0
const BORED_AFTER := 2.0 # seconds without hitting anything

var variant: String = "og"
var velocity: Vector2 = Vector2.ZERO
var is_mini: bool = false
var life: float = MINI_LIFE
var world: Node = null
var daven: Node2D = null

var pierce_left: int = 0
var drill_left: int = 0
var carried: int = 0 # leftover damage going into the next brick
var bonus: float = 1.0
var crit: bool = false

var _bored: float = 0.0
var _flame: Sprite2D

func setup(variant_id: String, pos: Vector2, dir: Vector2, shooter: Node2D, chunk_world: Node, small: bool = false) -> void:
	variant = variant_id
	daven = shooter
	world = chunk_world
	is_mini = small
	global_position = pos
	if variant == "axis":
		dir = _snap_axis(dir)
	velocity = dir.normalized() * _speed()
	_reset_pierce()
	add_to_group("minis" if is_mini else "fireballs")
	_make_sprites()

func _make_sprites() -> void:
	var color: Color = VariantData.get_variant(variant)["color"]
	var size: float = 0.55 if is_mini else 1.0

	var glow := Sprite2D.new()
	glow.texture = GLOW_TEX
	glow.modulate = Color(color.r, color.g, color.b, 0.85)
	glow.scale = Vector2.ONE * 1.25 * size
	add_child(glow)

	_flame = Sprite2D.new()
	_flame.texture = FIRE_TEX
	_flame.modulate = color.lightened(0.55)
	_flame.scale = Vector2.ONE * 0.75 * size
	add_child(_flame)

func _speed() -> float:
	return Game.fireball_speed(variant) * (0.9 if is_mini else 1.0)

func _reset_pierce() -> void:
	pierce_left = 0 if is_mini else Game.fireball_pierce()
	drill_left = 0 if is_mini else Game.drill_count(variant)
	carried = 0

func _physics_process(delta: float) -> void:
	if world == null:
		return
	if is_mini:
		life -= delta
		if life <= 0.0:
			queue_free()
			return

	# speed upgrades apply to the ones already flying too
	velocity = velocity.normalized() * _speed()

	# small steps so it cant skip over a brick
	var steps: int = maxi(1, ceili(velocity.length() * delta / (RADIUS * 2.0)))
	for i in range(steps):
		_move(delta / steps, true)
		_move(delta / steps, false)

	_flame.rotation += 9.0 * delta
	_check_leash()

	_bored += delta
	if _bored > BORED_AFTER:
		_bored = 0.0
		_find_something()

# dug out a giant cave and now theres nothing to hit. go look for a brick
func _find_something() -> void:
	var origin: Vector2i = world.cell_at(global_position)
	var best: Vector2i = origin
	var best_dist: float = INF
	# look close first, then further out, the cave might be huge
	for reach in [12, 36]:
		for i in range(120):
			var cell := origin + Vector2i(randi_range(-reach, reach), randi_range(-reach, reach))
			var dist: float = Vector2(cell - origin).length_squared()
			if dist < best_dist and world.is_breakable(cell):
				best = cell
				best_dist = dist
		if best_dist != INF:
			break
	if best_dist == INF:
		return
	var dir: Vector2 = world.cell_center(best) - global_position
	if variant == "axis":
		dir = _snap_axis(dir)
	velocity = dir.normalized() * velocity.length()

func _move(dt: float, horizontal: bool) -> void:
	var amount: float = (velocity.x if horizontal else velocity.y) * dt
	if is_zero_approx(amount):
		return
	var axis: Vector2 = Vector2.RIGHT if horizontal else Vector2.DOWN
	var next: Vector2 = global_position + axis * amount
	var cell: Vector2i = world.cell_at(next + axis * signf(amount) * RADIUS)
	if not world.is_wall(cell) or _smack(cell):
		global_position = next
		return
	_bounce(horizontal)

# hit a thing. returns true if we go straight through it
func _smack(cell: Vector2i) -> bool:
	if not world.is_breakable(cell):
		return false
	_bored = 0.0

	var damage: int = carried
	if damage <= 0:
		var roll: Array = Game.roll_hit(1 if is_mini else Game.fireball_damage(variant))
		damage = roll[0]
		bonus = roll[1]
		crit = roll[2]

	var result: Dictionary = world.damage_cell(cell, damage, bonus, crit)
	if not is_mini:
		world.variant_effect(variant, cell, Game.fireball_damage(variant), result["destroyed"], false)
	if not result["destroyed"]:
		return false

	_maybe_split()
	if pierce_left > 0:
		var keep_all: bool = randf() < 0.1 * Game.level("p5")
		var left: int = damage if keep_all else result["leftover"]
		if left > 0:
			pierce_left -= 1
			carried = left + Game.level("p4")
			return true
	if drill_left > 0:
		drill_left -= 1
		carried = 0
		return true
	return false

func _maybe_split() -> void:
	if is_mini or randf() >= 0.04 * Game.level("n4"):
		return
	if get_tree().get_nodes_in_group("minis").size() >= 20:
		return
	var baby: Node2D = get_script().new()
	get_parent().add_child(baby)
	baby.setup(variant, global_position, Vector2.from_angle(randf() * TAU), daven, world, true)

func _bounce(horizontal: bool) -> void:
	if horizontal:
		velocity.x = -velocity.x
	else:
		velocity.y = -velocity.y
	_reset_pierce()

	var speed: float = velocity.length()
	var away: float = signf(velocity.x if horizontal else velocity.y)
	match variant:
		"axis":
			# straight lines only, but sometimes take a turn so it explores
			if randf() < 0.3:
				velocity = _snap_axis(velocity.rotated(PI / 2.0 * (1.0 if randf() < 0.5 else -1.0)))
			return
		"zoom":
			velocity = velocity.rotated(randf_range(-0.7, 0.7))
		_:
			velocity = velocity.rotated(randf_range(-0.05, 0.05))

	# the wobble shouldnt point it back into the wall
	if horizontal:
		velocity.x = absf(velocity.x) * away
	else:
		velocity.y = absf(velocity.y) * away
	# no perfectly flat bounces or it ping pongs forever
	if absf(velocity.y) < speed * 0.15:
		velocity.y = speed * 0.15 * (signf(velocity.y) if velocity.y != 0.0 else 1.0)
		velocity = velocity.normalized() * speed

func _check_leash() -> void:
	if daven == null:
		return
	# somehow inside bedrock = teleport home
	var here: Vector2i = world.cell_at(global_position)
	if world.is_wall(here) and not world.is_breakable(here):
		global_position = daven.global_position
		return

	var home: Vector2 = daven.global_position - global_position
	if home.length() > LEASH * 1.6:
		global_position = daven.global_position
	elif home.length() > LEASH and velocity.dot(home) < 0.0:
		var dir: Vector2 = home.normalized().rotated(randf_range(-0.2, 0.2))
		if variant == "axis":
			dir = _snap_axis(home)
		velocity = dir.normalized() * velocity.length()

func _snap_axis(v: Vector2) -> Vector2:
	if absf(v.x) >= absf(v.y):
		return Vector2(1.0 if v.x >= 0.0 else -1.0, 0.0) * v.length()
	return Vector2(0.0, 1.0 if v.y >= 0.0 else -1.0) * v.length()
