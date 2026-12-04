extends Control
# esc menu. also where the cheats live bc waiting is for chumps

signal resume_pressed
signal title_pressed
signal restart_pressed
signal ending_preview_pressed

const VariantData = preload("res://Scenes/variant_data.gd")
const SkillData = preload("res://Scenes/skill_data.gd")

var _new_game: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.65)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(middle)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	middle.add_child(columns)

	var main_column := _column(columns, "paused")
	_button(main_column, "resume", func() -> void: resume_pressed.emit())
	_button(main_column, "save", func() -> void:
		Game.save_game()
		Sfx.play("buy"))
	var volume_label := Label.new()
	volume_label.text = "volume"
	main_column.add_child(volume_label)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.05
	slider.value = Game.volume
	slider.focus_mode = Control.FOCUS_NONE
	slider.value_changed.connect(func(value: float) -> void:
		Game.volume = value
		Game.apply_volume())
	main_column.add_child(slider)
	_new_game = _button(main_column, "new game", _on_new_game)
	_button(main_column, "save + title screen", func() -> void: title_pressed.emit())

	var cheats := _column(columns, "dev stuff")
	_button(cheats, "more shards", func() -> void:
		Game.add_shards(maxf(10000.0, Game.shards * 999.0)))
	_button(cheats, "find every daven", func() -> void:
		for v in VariantData.LIST:
			Game.unlock_variant(v["id"]))
	_button(cheats, "max the skill tree", _on_max_tree)
	_button(cheats, "drop a relic near me", _on_drop_relic)
	_button(cheats, "peek at the INF ending", func() -> void: ending_preview_pressed.emit())

func _column(parent: Control, title: String) -> VBoxContainer:
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(240, 0)
	column.add_theme_constant_override("separation", 10)
	parent.add_child(column)
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size", 28)
	column.add_child(label)
	return column

func _button(parent: Control, text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(0, 36)
	button.pressed.connect(action)
	button.pressed.connect(func() -> void: Sfx.play("click", -6.0))
	parent.add_child(button)
	return button

func open() -> void:
	_new_game.text = "new game"
	visible = true

func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		resume_pressed.emit()

# press twice so you dont delete everything by accident
func _on_new_game() -> void:
	if _new_game.text == "new game":
		_new_game.text = "sure? this deletes your save"
	else:
		restart_pressed.emit()

func _on_max_tree() -> void:
	for id in SkillData.SKILLS:
		var max_level: int = SkillData.SKILLS[id]["max"]
		Game.skills[id] = max_level if max_level > 0 else Game.level(id) + 5
	Game.skills_changed.emit()

func _on_drop_relic() -> void:
	var player := get_tree().get_first_node_in_group("player") as Node2D
	var chunks: Node = get_tree().get_first_node_in_group("chunk_world")
	if player and chunks and chunks.spawn_relic_near(player.global_position):
		Game.toast.emit("relic dropped nearby, go bonk it", Color(1.0, 0.85, 0.35))
