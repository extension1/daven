extends CanvasLayer

# by the way, if you're changing anything, DO NOT move "overlay" above the "Bedrock" layer. It won't work if you do.

signal skills_pressed
signal pause_pressed

const VariantData = preload("res://Scenes/variant_data.gd")
const SkillData = preload("res://Scenes/skill_data.gd")
const TINT_SHADER = preload("res://Scenes/tint.gdshader")
const IDLE_SHEET = preload("res://pixel_art_hedgehog/idle/idle.png")

const smol_numbers: Array[String] = [
	"", "k", "m", "b", "t", "qd", "qi", "sx", "sp", "oc", "no"
]

const medium_numbers: Array[String] = [
	"", "u", "d", "t", "qa", "qi", "sx", "sp", "oc", "no"
]

const large_numbers: Array[String] = [
	"", "d", "vg", "tg", "qag", "qig", "sxg", "spg", "ocg", "nog", "ce"
]

@onready var counter: RichTextLabel = $HBoxContainer/RichTextLabel

var _stats: Label
var _toast: Label
var _hint: Label
var _skills_button: Button
var _variant_buttons: Array[Button] = []
var _hint_time: float = 30.0
var _toast_time: float = 0.0
var _slow_refresh: float = 0.0

func _ready() -> void:
	# space is the qte key, dont let it press buttons
	$HBoxContainer2/Button.focus_mode = Control.FOCUS_NONE
	counter.add_theme_font_size_override("normal_font_size", 30)
	counter.add_theme_constant_override("outline_size", 6)
	counter.add_theme_color_override("font_outline_color", Color.BLACK)
	counter.mouse_filter = Control.MOUSE_FILTER_IGNORE

	_build_stats()
	_build_top_buttons()
	_build_variant_bar()
	_build_texts()

	Game.toast.connect(show_toast)
	Game.variant_changed.connect(_refresh_variants)
	_refresh_variants()

# ---------- building the ui in code ----------

func _make_label(size: int) -> Label:
	var label := Label.new()
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_constant_override("outline_size", 5)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label

func _make_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	return button

func _build_stats() -> void:
	_stats = _make_label(15)
	_stats.position = Vector2(24, 68)
	add_child(_stats)

func _build_top_buttons() -> void:
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	row.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	row.offset_top = 12
	row.offset_right = -12
	row.offset_left = -12
	add_child(row)

	_skills_button = _make_button("skills [TAB]")
	_skills_button.pressed.connect(func() -> void: skills_pressed.emit())
	row.add_child(_skills_button)

	var pause := _make_button("pause [ESC]")
	pause.pressed.connect(func() -> void: pause_pressed.emit())
	row.add_child(pause)

func _build_variant_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	bar.offset_bottom = -10
	bar.offset_top = -10
	bar.add_theme_constant_override("separation", 6)
	add_child(bar)

	var frame := AtlasTexture.new()
	frame.atlas = IDLE_SHEET
	frame.region = Rect2(0, 0, 24, 24)

	for i in range(VariantData.LIST.size()):
		var data: Dictionary = VariantData.LIST[i]
		var button := _make_button("")
		button.custom_minimum_size = Vector2(62, 62)
		button.pressed.connect(_on_variant_pressed.bind(data["id"]))

		var icon := TextureRect.new()
		icon.name = "Icon"
		icon.texture = frame
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var mat := ShaderMaterial.new()
		mat.shader = TINT_SHADER
		mat.set_shader_parameter("tint", data["color"])
		mat.set_shader_parameter("amount", data["tint_amount"])
		icon.material = mat
		button.add_child(icon)

		var number := _make_label(13)
		number.name = "Number"
		number.position = Vector2(5, 1)
		number.text = str(i + 1)
		button.add_child(number)

		bar.add_child(button)
		_variant_buttons.append(button)

func _build_texts() -> void:
	_toast = _make_label(22)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_toast.offset_top = 76
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.modulate.a = 0.0
	add_child(_toast)

	_hint = _make_label(14)
	_hint.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_hint.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_hint.offset_left = 14
	_hint.offset_top = -86
	_hint.offset_bottom = -86
	_hint.text = "W: aim, then drag backwards and let go\nhold left click: spit fireballs    right click: recall\nA/D: walk    1-7 or Q/E: swap daven\nTAB: skills    ctrl+scroll: zoom"
	add_child(_hint)

# ---------- updating ----------

func _process(delta: float) -> void:
	var real: float = delta / maxf(Engine.time_scale, 0.001)

	var shown: String = format_number(Game.shards)
	if counter.text != shown:
		counter.text = shown

	if _toast_time > 0.0:
		_toast_time -= real
		_toast.modulate.a = clampf(_toast_time, 0.0, 1.0)
	if _hint_time > 0.0:
		_hint_time -= real
		_hint.modulate.a = clampf(_hint_time / 3.0, 0.0, 1.0)

	_slow_refresh -= real
	if _slow_refresh > 0.0:
		return
	_slow_refresh = 0.25

	var balls: int = get_tree().get_nodes_in_group("fireballs").size()
	var auto: String = ""
	if Game.level("n2") > 0:
		auto = "   auto spit %s [F]" % ("ON" if Game.auto_spit else "OFF")
	_stats.text = "%s shards/s\n%s bricks broken\nfireballs %d/%d%s" % [
		format_number(floorf(Game.shards_per_sec)), format_number(Game.total_broken),
		balls, Game.max_fireballs(), auto]

	var affordable: bool = false
	for id in SkillData.SKILLS:
		if Game.can_buy(id):
			affordable = true
			break
	_skills_button.text = "skills [TAB]  (!)" if affordable else "skills [TAB]"
	_skills_button.modulate = Color(1.0, 0.9, 0.4) if affordable else Color.WHITE

func show_toast(text: String, color: Color) -> void:
	_toast.text = text
	_toast.add_theme_color_override("font_color", color)
	_toast_time = 3.5
	_toast.modulate.a = 1.0

# so it doesnt sit on top of the qte text
func clear_toast() -> void:
	_toast_time = 0.0
	_toast.modulate.a = 0.0

func _refresh_variants() -> void:
	for i in range(_variant_buttons.size()):
		var data: Dictionary = VariantData.LIST[i]
		var button: Button = _variant_buttons[i]
		var found: bool = Game.unlocked.has(data["id"])
		var icon: TextureRect = button.get_node("Icon")
		icon.modulate = Color.WHITE if found else Color(0.0, 0.0, 0.0, 0.55)
		var level: int = Game.ability(data["id"])
		button.tooltip_text = "%s\n%s%s" % [data["name"], data["desc"], "\npower %d" % level if level > 0 else ""] if found else "??? (find a relic)"
		button.get_node("Number").text = str(i + 1) if found else "%d ?" % (i + 1)
		button.self_modulate = data["color"].lightened(0.2) if Game.variant == data["id"] else Color(1, 1, 1, 0.6)

func _on_variant_pressed(id: String) -> void:
	if Game.set_variant(id):
		Sfx.play("click")

func _on_button_toggled(toggled_on: bool) -> void:
	Game.set_fast(toggled_on)

static func format_number(value: float) -> String:
	if is_inf(value):
		return "INF"
	if abs(value) < 1000.0:
		return str(snapped(value, 0.01)).trim_suffix(".0")

	var tier: int = int(floor(log(abs(value)) / log(1000.0)))
	var scaled: float = value / pow(1000.0, tier)

	if abs(scaled) >= 999.995:
		scaled /= 1000.0
		tier += 1

	return "%.2f%s" % [scaled, _get_suffix(tier)]

static func _get_suffix(tier: int) -> String:
	if tier < smol_numbers.size():
		return smol_numbers[tier]

	var nindex: int = tier - 1
	var ones: int = nindex % 10
	@warning_ignore("integer_division")
	var tens: int = nindex / 10

	if tens == 1:
		return medium_numbers[ones] + "dc"
	if tens < large_numbers.size():
		return medium_numbers[ones] + large_numbers[tens]

	return "e" + str(tier * 3)
