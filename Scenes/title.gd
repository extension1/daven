extends Control
# title screen. the intro cutscene goes before this one day. thjat one day is NOT today.

const LOGO = preload("res://imgs/daven-removebg-preview (1).png")
const WALK_SHEET = preload("res://pixel_art_hedgehog/move/move.png")
const GAME_SCENE := "res://Scenes/main.tscn"

var _new_button: Button
var _hog: Sprite2D
var _time: float = 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	Game.reset_time()

	var back := ColorRect.new()
	back.color = Color(0.09, 0.07, 0.14)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)

	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	middle.offset_bottom = -60
	add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	middle.add_child(column)

	var logo := TextureRect.new()
	logo.texture = LOGO
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	column.add_child(logo)

	var title := Label.new()
	title.text = "da(y)ven"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(1.0, 0.75, 0.25))
	column.add_child(title)

	if Game.has_save():
		_button(column, "continue", _start)
	_new_button = _button(column, "new game", _on_new_game)
	_button(column, "quit", func() -> void: get_tree().quit())

	_hog = Sprite2D.new()
	_hog.texture = WALK_SHEET
	_hog.hframes = 6
	_hog.scale = Vector2(4, 4)
	_hog.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(_hog)

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(300, 42)
	button.focus_mode = Control.FOCUS_NONE
	button.pressed.connect(action)
	parent.add_child(button)
	return button

func _on_new_game() -> void:
	if Game.has_save() and _new_button.text == "new game":
		_new_button.text = "sure? this deletes your save"
		return
	Game.new_game()
	_start()

func _start() -> void:
	Sfx.play("click")
	get_tree().change_scene_to_file(GAME_SCENE)

# little guy walking along the bottom
func _process(delta: float) -> void:
	_time += delta
	_hog.frame = int(_time * 12.0) % 6
	_hog.position = Vector2(fposmod(_time * 120.0, size.x + 200.0) - 100.0, size.y - 52.0)
