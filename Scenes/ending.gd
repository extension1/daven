extends Control
# the only ending: you made the number so big the computer gave up

signal keep_going_pressed
signal restart_pressed

const HUD = preload("res://Scenes/HUD.gd")

var _stats: Label
var _restart: Button

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	visible = false

	var back := ColorRect.new()
	back.color = Color(0.02, 0.01, 0.05, 0.95)
	back.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var middle := CenterContainer.new()
	middle.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(middle)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 16)
	middle.add_child(column)

	_label(column, "INF", 110, Color(1.0, 0.7, 0.2))
	_label(column, "you broke the 64-bit float.\nthe universe cannot count your shards anymore.\ndaven is free (probably)", 22, Color.WHITE)
	_stats = _label(column, "", 16, Color(0.75, 0.75, 0.85))

	var keep := Button.new()
	keep.text = "keep bouncing"
	keep.focus_mode = Control.FOCUS_NONE
	keep.pressed.connect(func() -> void: keep_going_pressed.emit())
	column.add_child(keep)

	_restart = Button.new()
	_restart.text = "new game"
	_restart.focus_mode = Control.FOCUS_NONE
	_restart.pressed.connect(func() -> void:
		if _restart.text == "new game":
			_restart.text = "sure? this deletes your save"
		else:
			restart_pressed.emit())
	column.add_child(_restart)

func _label(parent: Control, text: String, size_px: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", size_px)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func open(preview: bool) -> void:
	var minutes: int = int(Game.play_time / 60.0)
	_stats.text = "%s bricks broken    %d min played%s" % [
		HUD.format_number(Game.total_broken), minutes, "    (just a preview)" if preview else ""]
	_restart.text = "new game"
	visible = true
	Sfx.play("ending")
