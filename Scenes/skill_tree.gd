extends Control
# the skill tree. five branches in a circle, dots around the icon = levels
# drawn by hand with _draw bc making 26 nodes in the editor sounded like pain :sob:

signal close_pressed

const SkillData = preload("res://Scenes/skill_data.gd")
const HUD = preload("res://Scenes/HUD.gd")

const NODE_RADIUS := 23.0
const FIRST := 78.0
const GAP := 57.0

var _positions: Dictionary = {} # id -> offset from the middle
var _colors: Dictionary = {}
var _icons: Dictionary = {}
var _hover: String = ""
var _scale: float = 1.0
var _center: Vector2 = Vector2.ZERO
var _time: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	visible = false

	_positions["greed"] = Vector2.ZERO
	_colors["greed"] = Color(1.0, 0.62, 0.2)
	for b in range(SkillData.BRANCHES.size()):
		var branch: Dictionary = SkillData.BRANCHES[b]
		var angle: float = -PI / 2.0 + TAU * b / SkillData.BRANCHES.size()
		for step in range(1, 6):
			var id: String = branch["key"] + str(step)
			_positions[id] = Vector2.from_angle(angle) * (FIRST + GAP * (step - 1))
			_colors[id] = branch["color"]
	for id in SkillData.SKILLS:
		_icons[id] = load("res://placeholders/icons/%s.png" % id)

	var close := Button.new()
	close.text = "close [TAB]"
	close.focus_mode = Control.FOCUS_NONE
	close.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	close.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	close.offset_top = 12
	close.offset_left = -12
	close.offset_right = -12
	close.pressed.connect(func() -> void: close_pressed.emit())
	add_child(close)

func _layout() -> void:
	_scale = minf(minf(size.x / 760.0, size.y / 668.0), 1.25)
	_center = size * 0.5 + Vector2(0, 28.0 * _scale)

func node_screen_pos(id: String) -> Vector2:
	_layout()
	return _center + _positions[id] * _scale

func _node_at(point: Vector2) -> String:
	for id in _positions:
		if point.distance_to(node_screen_pos(id)) <= (NODE_RADIUS + 5.0) * _scale:
			return id
	return ""

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		_hover = _node_at(event.position)
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		var id: String = _node_at(event.position)
		if id != "":
			_try_buy(id, event.shift_pressed)
	accept_event()

func _try_buy(id: String, buy_max: bool) -> void:
	var bought: int = 0
	while Game.buy(id):
		bought += 1
		if not buy_max or bought >= 50:
			break
	if bought > 0:
		Sfx.play("buy", -4.0, 0.05, 0)
		Game.save_game()
	else:
		Sfx.play("deny", -6.0)

func _process(delta: float) -> void:
	if not visible:
		return
	_time += delta / maxf(Engine.time_scale, 0.001)
	queue_redraw()

func _parent_id(id: String) -> String:
	var parent: String = SkillData.parent_of(id)
	if parent == "" and id != "greed":
		return "greed" # first ones hang off the middle
	return parent

func _draw() -> void:
	_layout()
	var font: Font = ThemeDB.fallback_font
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.09, 0.98))

	draw_string(font, Vector2(20, 38), "skill tree", HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color.WHITE)
	draw_string(font, Vector2(20, 66), "%s shards" % HUD.format_number(floorf(Game.shards)),
		HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1.0, 0.85, 0.4))
	draw_string(font, Vector2(20, size.y - 20), "click = buy    shift+click = buy as many as possible",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(1, 1, 1, 0.55))

	# lines first so they go under the circles
	for id in _positions:
		if id == "greed":
			continue
		var parent: String = _parent_id(id)
		var lit: bool = Game.level(id) > 0
		var line: Color = _colors[id] if lit else Color(0.35, 0.34, 0.4)
		draw_line(node_screen_pos(parent), node_screen_pos(id), line, 4.0 * _scale, true)

	for id in _positions:
		_draw_node(id)

	for branch in SkillData.BRANCHES:
		var tip: Vector2 = node_screen_pos(branch["key"] + "5")
		draw_string(font, tip + Vector2(NODE_RADIUS + 12.0, 6.0) * _scale, branch["name"],
			HORIZONTAL_ALIGNMENT_LEFT, -1, int(17 * _scale), branch["color"])

	if _hover != "":
		_draw_tooltip(_hover, font)

func _draw_node(id: String) -> void:
	var pos: Vector2 = node_screen_pos(id)
	var radius: float = NODE_RADIUS * _scale
	var color: Color = _colors[id]
	var open: bool = Game.is_open(id)
	var level: int = Game.level(id)
	var maxed: bool = Game.is_maxed(id)

	if Game.can_buy(id):
		var pulse: float = 0.5 + 0.5 * sin(_time * 5.0)
		draw_circle(pos, radius + 6.0 + 3.0 * pulse, Color(color.r, color.g, color.b, 0.22))

	var fill: Color = color.darkened(0.7) if open else Color(0.14, 0.13, 0.17)
	if maxed:
		fill = color.darkened(0.35)
	draw_circle(pos, radius, fill)
	draw_arc(pos, radius, 0.0, TAU, 48, color if open else Color(0.4, 0.4, 0.45), 2.0 * _scale, true)

	var icon_size: float = radius * 1.35
	var tint: Color = Color.WHITE if open else Color(0.45, 0.45, 0.5)
	draw_texture_rect(_icons[id], Rect2(pos - Vector2.ONE * icon_size * 0.5, Vector2.ONE * icon_size), false, tint)

	var max_level: int = SkillData.SKILLS[id]["max"]
	if max_level > 0:
		# one dot on the border for every level
		for i in range(max_level):
			var angle: float = PI / 2.0 + (i - (max_level - 1) / 2.0) * -0.42
			var dot: Vector2 = pos + Vector2.from_angle(angle) * radius
			draw_circle(dot, 4.6 * _scale, Color.BLACK)
			draw_circle(dot, 3.2 * _scale, Color(1.0, 0.9, 0.4) if i < level else Color(0.4, 0.38, 0.45))
	else:
		draw_string(ThemeDB.fallback_font, pos + Vector2(-30, radius + 15.0), "lv %d" % level,
			HORIZONTAL_ALIGNMENT_CENTER, 60, 14, Color(1.0, 0.9, 0.4))

func _draw_tooltip(id: String, font: Font) -> void:
	var data: Dictionary = SkillData.SKILLS[id]
	var max_level: int = data["max"]
	var third: String
	if Game.is_maxed(id):
		third = "MAXED"
	elif not Game.is_open(id):
		third = "get %s first" % SkillData.SKILLS[SkillData.parent_of(id)]["name"]
	else:
		third = "cost: %s shards" % HUD.format_number(Game.cost_of(id))
	var level_text: String = "level %d" % Game.level(id)
	if max_level > 0:
		level_text += " / %d" % max_level

	var width: float = 260.0
	var desc_size: Vector2 = font.get_multiline_string_size(data["desc"], HORIZONTAL_ALIGNMENT_LEFT, width - 20, 14)
	var box := Rect2(get_local_mouse_position() + Vector2(18, 12), Vector2(width, 82.0 + desc_size.y))
	# keep it on screen
	if box.end.x > size.x - 6:
		box.position.x -= width + 36
	if box.end.y > size.y - 6:
		box.position.y -= box.size.y + 24

	draw_rect(box, Color(0.1, 0.09, 0.14, 0.97))
	draw_rect(box, _colors[id], false, 2.0)
	var at: Vector2 = box.position + Vector2(10, 24)
	draw_string(font, at, data["name"], HORIZONTAL_ALIGNMENT_LEFT, width - 20, 18, _colors[id])
	draw_multiline_string(font, at + Vector2(0, 22), data["desc"], HORIZONTAL_ALIGNMENT_LEFT, width - 20, 14)
	at.y += 26 + desc_size.y
	draw_string(font, at, level_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.75, 0.75, 0.8))
	var third_color: Color = Color(0.6, 1.0, 0.5) if Game.can_buy(id) else Color(1.0, 0.6, 0.55)
	draw_string(font, at + Vector2(0, 20), third, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, third_color)
