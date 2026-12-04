extends Node2D
# *fancY* stuff here

const HUD = preload("res://Scenes/HUD.gd")
const STAR = preload("res://placeholders/particles/star_06.png")
const RING = preload("res://placeholders/particles/circle_02.png")
const BOOM = preload("res://placeholders/particles/scorch_01.png")
const SMOKE = preload("res://placeholders/particles/smoke_04.png")
const FLAME = preload("res://placeholders/particles/fire_01.png")

const POOL := 14
const MAX_POPUPS := 24

var world: Node
var _particles: Array[CPUParticles2D] = []
var _next: int = 0
var _popups: Array = []
var _bolts: Array = []
var _blasts: Array = []
var _time: float = 0.0
var _view: Rect2 = Rect2()

func _ready() -> void:
	z_index = 10
	for i in range(POOL):
		var p := CPUParticles2D.new()
		p.emitting = false
		p.one_shot = true
		p.explosiveness = 1.0
		p.lifetime = 0.45
		p.amount = 8
		p.spread = 180.0
		p.gravity = Vector2(0, 900)
		p.initial_velocity_min = 80.0
		p.initial_velocity_max = 260.0
		p.scale_amount_min = 5.0
		p.scale_amount_max = 10.0
		add_child(p)
		_particles.append(p)

	world = get_tree().get_first_node_in_group("chunk_world")
	world.brick_damaged.connect(_on_damaged)
	world.blast.connect(_on_blast)
	world.zapped.connect(_on_zapped)

# no point drawing stuff nobody can see
func _visible_at(pos: Vector2) -> bool:
	return _view.has_point(pos)

func _on_damaged(pos: Vector2, color: Color, destroyed: bool, gain: float, crit: bool) -> void:
	if not _visible_at(pos):
		return
	var p := _particles[_next]
	_next = (_next + 1) % POOL
	p.position = pos
	p.color = color
	p.amount = 8 if destroyed else 3
	p.restart()

	if gain > 0.0 and (destroyed or crit) and _popups.size() < MAX_POPUPS:
		_popups.append({
			"pos": pos, "t": 0.8, "crit": crit,
			"text": "+" + HUD.format_number(snappedf(gain, 0.1)) + ("!" if crit else ""),
		})

func _on_blast(pos: Vector2, radius: float, color: Color) -> void:
	if _visible_at(pos) and _blasts.size() < 12:
		_blasts.append({"pos": pos, "radius": radius, "color": color, "t": 0.35})

func _on_zapped(from: Vector2, to: Vector2) -> void:
	if _bolts.size() >= 40:
		return
	var points := PackedVector2Array([from])
	var side: Vector2 = (to - from).orthogonal().normalized()
	for i in range(1, 6):
		points.append(from.lerp(to, i / 6.0) + side * randf_range(-18.0, 18.0))
	points.append(to)
	_bolts.append({"points": points, "t": 0.18})

func _process(delta: float) -> void:
	_time += delta
	var inverse: Transform2D = get_viewport().get_canvas_transform().affine_inverse()
	_view = (inverse * get_viewport_rect()).grow(160.0)

	for list in [_popups, _bolts, _blasts]:
		for i in range(list.size() - 1, -1, -1):
			list[i]["t"] -= delta
			if list[i]["t"] <= 0.0:
				list.remove_at(i)
	for popup in _popups:
		popup["pos"].y -= 55.0 * delta
	queue_redraw()

func _stamp(texture: Texture2D, pos: Vector2, size: float, color: Color) -> void:
	draw_texture_rect(texture, Rect2(pos - Vector2.ONE * size * 0.5, Vector2.ONE * size), false, color)

func _draw() -> void:
	if world == null:
		return

	# poisoned and burning bricks
	for cell in world.status:
		var pos: Vector2 = world.cell_center(cell)
		if not _visible_at(pos):
			continue
		var wobble: float = sin(_time * 9.0 + cell.x * 3.1 + cell.y * 1.7)
		if world.status[cell]["kind"] == "fire":
			_stamp(FLAME, pos, 100.0 + wobble * 14.0, Color(1.0, 0.5, 0.1, 0.95))
		else:
			_stamp(SMOKE, pos, 96.0 + wobble * 8.0, Color(0.35, 1.0, 0.25, 0.75))

	# relics
	for cell in world.relic_cells:
		var pos: Vector2 = world.cell_center(cell)
		if not _visible_at(pos):
			continue
		var pulse: float = 0.5 + 0.5 * sin(_time * 4.0)
		_stamp(RING, pos, 110.0 + pulse * 30.0, Color(1.0, 0.85, 0.3, 0.55))
		_stamp(STAR, pos, 130.0 + pulse * 40.0, Color(1.0, 0.95, 0.6, 0.9))

	for blast in _blasts:
		var k: float = 1.0 - blast["t"] / 0.35
		var color: Color = blast["color"]
		color.a = 1.0 - k
		_stamp(RING, blast["pos"], blast["radius"] * 2.6 * k + 30.0, color)
		_stamp(BOOM, blast["pos"], blast["radius"] * 2.0, color)

	for bolt in _bolts:
		draw_polyline(bolt["points"], Color(1.0, 0.9, 0.2, 0.7), 7.0)
		draw_polyline(bolt["points"], Color(1.0, 1.0, 0.9), 2.0)

	var font: Font = ThemeDB.fallback_font
	for popup in _popups:
		var size: int = 30 if popup["crit"] else 20
		var color: Color = Color(1.0, 0.85, 0.2) if popup["crit"] else Color.WHITE
		color.a = clampf(popup["t"] * 2.0, 0.0, 1.0)
		var at: Vector2 = popup["pos"] - Vector2(80, 0)
		draw_string_outline(font, at, popup["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, size, 6, Color(0, 0, 0, color.a))
		draw_string(font, at, popup["text"], HORIZONTAL_ALIGNMENT_CENTER, 160, size, color)
