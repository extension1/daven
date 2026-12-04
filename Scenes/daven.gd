extends CharacterBody2D
# idk apparently comments are important. p.s: i had to use a bit of code from a tutorial for this cuz i couldnt for the love of me figure out the draw animation thingy

@onready var animated_sprite_2d: AnimatedSprite2D = $AnimatedSprite2D

const Fireball = preload("res://Scenes/fireball.gd")
const VariantData = preload("res://Scenes/variant_data.gd")
const TINT_SHADER = preload("res://Scenes/tint.gdshader")

const SPEED = 350
const SPIN_SPEED = 720

const SLOWMO_SCALE = 0.25
const MIN_PULL = 20.0

const RING_RADIUS = 68.0
const DOT_START = 60.0
const DOT_SPACING = 16.0
const PREVIEW_LEN = 320.0
const PREVIEW_BOUNCE_LEN = 160.0

enum State { NORMAL, AIMING, BOUNCING }

var state: State = State.NORMAL
var spin_dir: int = 1 # 1 = clockwise, -1 = counter-clockwise

var dragging: bool = false
var drag_start: Vector2 = Vector2.ZERO
var aim_vector: Vector2 = Vector2.ZERO

var preview_hit_point: Vector2 = Vector2.ZERO
var preview_bounce_end: Vector2 = Vector2.ZERO
var preview_has_bounce: bool = false

var input_locked: bool = false # menus set this
var spit_held: bool = false
var spit_timer: float = 0.0

var pierce_left: int = 0
var drill_left: int = 0
var carried: int = 0
var bonus: float = 1.0
var crit: bool = false

var _world: Node = null

func _ready() -> void:
	velocity = Vector2(-SPEED, 0)
	add_to_group("player")
	var mat := ShaderMaterial.new()
	mat.shader = TINT_SHADER
	animated_sprite_2d.material = mat
	Game.variant_changed.connect(_apply_variant)
	_apply_variant()
	_reset_pierce()

func _exit_tree() -> void:
	Game.set_slow("aim", 1.0)

func world() -> Node:
	if _world == null:
		_world = get_tree().get_first_node_in_group("chunk_world")
	return _world

func _color() -> Color:
	return VariantData.get_variant(Game.variant)["color"]

func _apply_variant() -> void:
	var data: Dictionary = VariantData.get_variant(Game.variant)
	animated_sprite_2d.material.set_shader_parameter("tint", data["color"])
	animated_sprite_2d.material.set_shader_parameter("amount", data["tint_amount"])
	_reset_pierce()
	queue_redraw()

# ---------- input ----------

func _unhandled_input(event: InputEvent) -> void:
	if input_locked:
		return
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if not event.pressed:
				spit_held = false
			elif state == State.AIMING:
				dragging = true
				drag_start = event.position
			else:
				spit_held = true
		elif event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
			recall_fireballs()
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode
		if key >= KEY_1 and key <= KEY_7:
			_pick_variant(key - KEY_1)
		elif key == KEY_Q:
			_cycle_variant(-1)
		elif key == KEY_E:
			_cycle_variant(1)
		elif key == KEY_F and Game.level("n2") > 0:
			Game.auto_spit = not Game.auto_spit
			Game.toast.emit("auto spit " + ("ON" if Game.auto_spit else "OFF"), Color.WHITE)

func _pick_variant(index: int) -> void:
	var id: String = VariantData.LIST[index]["id"]
	if Game.set_variant(id):
		Sfx.play("click")
	elif not Game.unlocked.has(id):
		Sfx.play("deny", -6.0)
		Game.toast.emit("haven't found that daven yet. look for relics", Color(0.8, 0.8, 0.8))

func _cycle_variant(step: int) -> void:
	var order: Array = []
	for v in VariantData.LIST:
		if Game.unlocked.has(v["id"]):
			order.append(v["id"])
	var at: int = order.find(Game.variant)
	if Game.set_variant(order[wrapi(at + step, 0, order.size())]):
		Sfx.play("click")

func _physics_process(delta: float) -> void:
	if not input_locked and Input.is_action_just_pressed("bounce"):
		if state == State.NORMAL:
			_set_state(State.AIMING)
		else:
			_set_state(State.NORMAL)

	match state:
		State.AIMING:
			# slow mo wow so cool yay
			_move_normal(delta)
			_process_aiming()
		State.BOUNCING:
			_move_bouncing(delta)
		State.NORMAL:
			_move_normal(delta)

	_process_spit(delta)
	_update_animation()

func _move_normal(delta: float) -> void:
	if not is_on_floor():
		velocity += get_gravity() * delta

	var direction := 0.0 if input_locked else Input.get_axis("left", "right")
	if direction:
		velocity.x = direction * SPEED
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)

	move_and_slide()

func _move_bouncing(delta: float) -> void:
	animated_sprite_2d.rotation_degrees += SPIN_SPEED * spin_dir * delta
	# constant speed, always. upgrades just change what the constant is
	velocity = velocity.normalized() * Game.daven_speed(Game.variant)

	var col := move_and_collide(velocity * delta)
	if col and not check_breakable_tile(col):
		var normal: Vector2 = col.get_normal()
		velocity = velocity.bounce(normal)
		_wobble(normal)
		position += normal * 0.5 # unstick
		spin_dir *= -1 # flip spin direction on collision
		_reset_pierce()

# america

func _wobble(normal: Vector2) -> void:
	var speed: float = velocity.length()
	match Game.variant:
		"axis":
			velocity = _snap_axis(velocity)
			if randf() < 0.3:
				velocity = _snap_axis(velocity.rotated(PI / 2.0 * (1.0 if randf() < 0.5 else -1.0)))
			return
		"zoom":
			velocity = velocity.rotated(randf_range(-0.45, 0.45))
		_:
			velocity = velocity.rotated(randf_range(-0.03, 0.03))
	if velocity.dot(normal) < 0.0:
		velocity = velocity.bounce(normal)
	# stops daven from going side to side until the heat death of the universe
	if absf(velocity.y) < speed * 0.15:
		velocity.y = speed * 0.15 * (signf(velocity.y) if velocity.y != 0.0 else -1.0)
		velocity = velocity.normalized() * speed

func _snap_axis(v: Vector2) -> Vector2:
	if absf(v.x) >= absf(v.y):
		return Vector2(1.0 if v.x >= 0.0 else -1.0, 0.0) * v.length()
	return Vector2(0.0, 1.0 if v.y >= 0.0 else -1.0) * v.length()

func _set_state(new_state: State) -> void:
	if new_state == state:
		return
	if state == State.AIMING:
		_end_aiming()
	elif state == State.BOUNCING:
		animated_sprite_2d.rotation_degrees = 0.0

	state = new_state
	if state == State.AIMING:
		_begin_aiming()

func cancel_aim() -> void:
	if state == State.AIMING:
		_set_state(State.NORMAL)
	spit_held = false

func _begin_aiming() -> void:
	dragging = false
	spit_held = false
	aim_vector = Vector2.ZERO
	preview_has_bounce = false
	Game.set_slow("aim", SLOWMO_SCALE)
	queue_redraw()

func _end_aiming() -> void:
	Game.set_slow("aim", 1.0)
	dragging = false
	aim_vector = Vector2.ZERO
	preview_has_bounce = false
	queue_redraw()

func _aim_dir() -> Vector2:
	var dir: Vector2 = aim_vector.normalized()
	if Game.variant == "axis":
		dir = _snap_axis(dir)
	return dir

func _process_aiming() -> void:
	if dragging:
		var mouse_down: bool = Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)
		aim_vector = drag_start - get_viewport().get_mouse_position()

		if not mouse_down:
			if aim_vector.length() >= MIN_PULL:
				launch(_aim_dir())
				return

			dragging = false
			aim_vector = Vector2.ZERO
		elif aim_vector.length() >= MIN_PULL:
			_update_preview()

	queue_redraw()

func launch(dir: Vector2) -> void:
	if Game.variant == "zoom":
		dir = dir.rotated(randf_range(-0.2, 0.2)) # uncontrollable, like i said
	velocity = dir.normalized() * Game.daven_speed(Game.variant)
	spin_dir = 1 if dir.x >= 0 else -1
	_reset_pierce()
	_set_state(State.BOUNCING)

func _update_preview() -> void:
	var dir: Vector2 = _aim_dir()
	var hit: KinematicCollision2D = move_and_collide(dir * PREVIEW_LEN, true)
	if hit:
		preview_hit_point = hit.get_travel()
		var reflected: Vector2 = dir.bounce(hit.get_normal())
		preview_bounce_end = preview_hit_point + reflected * PREVIEW_BOUNCE_LEN
		preview_has_bounce = true
	else:
		preview_hit_point = dir * PREVIEW_LEN
		preview_has_bounce = false

func _draw() -> void:
	if state != State.AIMING:
		return

	draw_arc(Vector2.ZERO, RING_RADIUS, 0.0, TAU, 64, Color(1, 1, 1, 0.2), 2.0, true)

	if not dragging or aim_vector.length() < MIN_PULL:
		return

	var tint: Color = _color()
	var dir: Vector2 = _aim_dir()

	draw_arc(Vector2.ZERO, RING_RADIUS, 0.0, TAU, 64, tint, 4.0, true)

	_draw_dots(dir * DOT_START, preview_hit_point, tint, 1.0)

	if preview_has_bounce:
		draw_circle(preview_hit_point, 9.0, Color(tint.r, tint.g, tint.b, 0.3))
		draw_circle(preview_hit_point, 4.0, tint)
		_draw_dots(preview_hit_point, preview_bounce_end, tint, 0.5)

func _draw_dots(from: Vector2, to: Vector2, tint: Color, strength: float) -> void:
	var d: Vector2 = to - from
	var length: float = d.length()
	if length < 1.0:
		return
	var dir: Vector2 = d / length
	var dist: float = fposmod(float(Time.get_ticks_msec()) * 0.03, DOT_SPACING)
	while dist < length:
		var t: float = dist / length
		var alpha: float = lerpf(1.0, 0.25, t) * strength
		var radius: float = lerpf(4.0, 2.0, t)
		draw_circle(from + dir * dist, radius, Color(tint.r, tint.g, tint.b, alpha))
		dist += DOT_SPACING

# useless animation

func _update_animation() -> void:
	if state == State.BOUNCING or absf(velocity.x) > 1.0:
		animated_sprite_2d.play("Walk")
		if velocity.x < 0:
			animated_sprite_2d.flip_h = true
		elif velocity.x > 0:
			animated_sprite_2d.flip_h = false
	else:
		animated_sprite_2d.play("Idle")

# break tile yay

func _reset_pierce() -> void:
	pierce_left = Game.body_pierce()
	drill_left = Game.drill_count(Game.variant)
	carried = 0

# returns true if daven smashed straight through and shouldnt bounce
func check_breakable_tile(collision: KinematicCollision2D) -> bool:
	var chunks: Node = world()
	if chunks == null:
		return false

	var hit_pos: Vector2 = collision.get_position() - collision.get_normal()
	var cell: Vector2i = chunks.cell_at(hit_pos)
	if not chunks.is_breakable(cell):
		return false

	var damage: int = carried
	if damage <= 0:
		var roll: Array = Game.roll_hit(Game.body_damage(Game.variant))
		damage = roll[0]
		bonus = roll[1]
		crit = roll[2]

	var result: Dictionary = chunks.damage_cell(cell, damage, bonus, crit)
	chunks.variant_effect(Game.variant, cell, Game.body_damage(Game.variant), result["destroyed"], true)
	if not result["destroyed"]:
		return false

	# make the hole real NOW or he bonks into a brick thats already gone
	chunks.brick_layer.update_internals()
	chunks.hand_layer.update_internals()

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

# ---------- fireballs ----------

func _balls_root() -> Node:
	var root: Node = get_tree().get_first_node_in_group("balls_root")
	return root if root != null else get_parent()

func ball_count() -> int:
	return get_tree().get_nodes_in_group("fireballs").size()

func _process_spit(delta: float) -> void:
	spit_timer = maxf(spit_timer - delta, 0.0)
	if spit_held and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		spit_held = false
	if spit_timer > 0.0 or world() == null or ball_count() >= Game.max_fireballs():
		return

	if spit_held and state != State.AIMING:
		spit(get_global_mouse_position() - global_position)
	elif Game.auto_spit and Game.level("n2") > 0:
		spit(Vector2.from_angle(randf() * TAU))

func spit(dir: Vector2) -> void:
	if dir.length() < 1.0:
		dir = Vector2.UP
	var ball: Node2D = Fireball.new()
	_balls_root().add_child(ball)
	ball.setup(Game.variant, global_position + Vector2(0, 8), dir, self, world())
	spit_timer = Game.fire_cooldown()
	Sfx.play("shoot", -14.0)

func recall_fireballs() -> void:
	var balls: Array = get_tree().get_nodes_in_group("fireballs")
	if balls.is_empty():
		return
	for ball in balls:
		ball.remove_from_group("fireballs")
		ball.queue_free()
	Sfx.play("close", -6.0)
