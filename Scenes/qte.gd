extends Control
# quick time event for relics. hit space when the circle lines up

signal finished(success: bool)

const DURATION := 1.6 # real seconds for the ring to close
const START_RADIUS := 200.0
const TARGET_RADIUS := 62.0
const WINDOW := 17.0
const RESULT_TIME := 0.8

var active: bool = false
var radius: float = START_RADIUS
var _elapsed: float = 0.0
var _result_left: float = 0.0
var _won: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false

func start() -> void:
	active = true
	visible = true
	radius = START_RADIUS
	_elapsed = 0.0
	_result_left = 0.0
	Game.set_slow("qte", 0.25)
	Sfx.play("relic")
	queue_redraw()

func _exit_tree() -> void:
	Game.set_slow("qte", 1.0)

func _input(event: InputEvent) -> void:
	if not active or _result_left > 0.0:
		return
	var key: bool = event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_SPACE
	var click: bool = event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT
	if key or click:
		get_viewport().set_input_as_handled()
		_resolve(absf(radius - TARGET_RADIUS) <= WINDOW)

func _process(delta: float) -> void:
	if not active:
		return
	var real: float = delta / maxf(Engine.time_scale, 0.001)

	if _result_left > 0.0:
		_result_left -= real
		if _result_left <= 0.0:
			active = false
			visible = false
			finished.emit(_won)
	else:
		_elapsed += real
		radius = lerpf(START_RADIUS, 0.0, _elapsed / DURATION)
		if radius < TARGET_RADIUS - WINDOW:
			_resolve(false) # too slow lol
	queue_redraw()

func _resolve(won: bool) -> void:
	_won = won
	_result_left = RESULT_TIME
	Game.set_slow("qte", 1.0)
	Sfx.play("win" if won else "deny")

func _draw() -> void:
	var middle: Vector2 = size * 0.5
	var font: Font = ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))

	var title: String = "RELIC!  press SPACE or click when the rings meet"
	var color: Color = Color(1.0, 0.85, 0.35)
	if _result_left > 0.0:
		title = "PERFECT!  bonus!" if _won else "meh. still counts"
		color = Color(0.5, 1.0, 0.45) if _won else Color(1.0, 0.55, 0.5)

	draw_arc(middle, TARGET_RADIUS, 0.0, TAU, 72, Color(1, 1, 1, 0.3), WINDOW * 2.0, true)
	draw_arc(middle, TARGET_RADIUS, 0.0, TAU, 72, Color.WHITE, 2.0, true)
	draw_arc(middle, maxf(radius, 2.0), 0.0, TAU, 72, color, 6.0, true)

	var at: Vector2 = Vector2(0, middle.y - START_RADIUS - 24.0)
	draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, 8, Color.BLACK)
	draw_string(font, at, title, HORIZONTAL_ALIGNMENT_CENTER, size.x, 26, color)
