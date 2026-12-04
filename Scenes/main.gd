extends Node2D
# glue. makes the fireball folder + menus and hands out relic rewards

const Effects = preload("res://Scenes/effects.gd")
const SkillTree = preload("res://Scenes/skill_tree.gd")
const PauseMenu = preload("res://Scenes/pause_menu.gd")
const QTE = preload("res://Scenes/qte.gd")
const Ending = preload("res://Scenes/ending.gd")
const VariantData = preload("res://Scenes/variant_data.gd")
const HUD = preload("res://Scenes/HUD.gd")

const TITLE_SCENE := "res://Scenes/title.tscn"

@onready var hud: CanvasLayer = $overlay
@onready var daven: CharacterBody2D = $davenog

var chunks: Node
var effects: Node2D
var skill_tree: Control
var pause_menu: Control
var qte: Control
var ending: Control
var relic_queue: Array[Vector2] = []
var _current_relic: Vector2 = Vector2.ZERO

func _ready() -> void:
	Game.in_run = true
	Game.reset_time()
	get_tree().paused = false
	chunks = get_tree().get_first_node_in_group("chunk_world")

	var balls := Node2D.new()
	balls.name = "Balls"
	balls.add_to_group("balls_root")
	add_child(balls)

	effects = Effects.new()
	add_child(effects)

	var menus := CanvasLayer.new()
	menus.layer = 5
	add_child(menus)
	skill_tree = SkillTree.new()
	qte = QTE.new()
	pause_menu = PauseMenu.new()
	ending = Ending.new()
	for screen in [skill_tree, qte, pause_menu, ending]:
		menus.add_child(screen)

	hud.skills_pressed.connect(toggle_skills)
	hud.pause_pressed.connect(toggle_pause)
	skill_tree.close_pressed.connect(toggle_skills)
	pause_menu.resume_pressed.connect(toggle_pause)
	pause_menu.title_pressed.connect(_go_to_title)
	pause_menu.restart_pressed.connect(_restart)
	pause_menu.ending_preview_pressed.connect(_show_ending.bind(true))
	ending.keep_going_pressed.connect(_close_ending)
	ending.restart_pressed.connect(_restart)
	chunks.relic_broken.connect(_on_relic_broken)
	qte.finished.connect(_on_qte_finished)
	Game.ending_reached.connect(_show_ending.bind(false), CONNECT_DEFERRED)

func _exit_tree() -> void:
	Game.in_run = false
	Game.reset_time()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		toggle_skills()
	elif event.physical_keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		if skill_tree.visible:
			toggle_skills()
		else:
			toggle_pause()

# ---------- menus ----------

func toggle_skills() -> void:
	if pause_menu.visible or ending.visible or qte.active:
		return
	skill_tree.visible = not skill_tree.visible
	daven.input_locked = skill_tree.visible
	if skill_tree.visible:
		daven.cancel_aim()
		Sfx.play("open", -6.0)
	else:
		Sfx.play("close", -6.0)
		_next_relic()

func toggle_pause() -> void:
	if ending.visible:
		return
	var pausing: bool = not pause_menu.visible
	if pausing:
		daven.cancel_aim()
		pause_menu.open()
	else:
		pause_menu.visible = false
	get_tree().paused = pausing

func _show_ending(preview: bool) -> void:
	daven.cancel_aim()
	pause_menu.visible = false
	ending.open(preview)
	get_tree().paused = true

func _close_ending() -> void:
	ending.visible = false
	get_tree().paused = false

func _go_to_title() -> void:
	Game.save_game()
	get_tree().paused = false
	get_tree().change_scene_to_file(TITLE_SCENE)

func _restart() -> void:
	Game.new_game()
	get_tree().paused = false
	get_tree().reload_current_scene()

# ---------- relics ----------

func _on_relic_broken(pos: Vector2) -> void:
	relic_queue.append(pos)
	_next_relic.call_deferred()

func _next_relic() -> void:
	if qte.active or skill_tree.visible or relic_queue.is_empty():
		return
	_current_relic = relic_queue.pop_front()
	daven.cancel_aim()
	hud.clear_toast()
	qte.start()

func _on_qte_finished(success: bool) -> void:
	_give_relic_reward(success)
	Game.save_game()
	_next_relic.call_deferred()

func _give_relic_reward(success: bool) -> void:
	var value: float = chunks.value_for(chunks.cell_at(_current_relic))
	var bonus: float = (150.0 if success else 50.0) * value * Game.shard_mult()
	Game.add_shards(bonus)

	var message: String = ""
	var color: Color = Color(1.0, 0.85, 0.35)
	var locked: Array = Game.locked_variants()
	if not locked.is_empty():
		var id: String = locked.pick_random()
		Game.unlock_variant(id)
		if success:
			Game.level_up_ability(id)
		var data: Dictionary = VariantData.get_variant(id)
		var number: int = VariantData.LIST.find(data) + 1
		message = "found %s! press %d" % [data["name"], number]
		color = data["color"]
	else:
		# everyone is found already, so make one stronger instead
		var weak: Array = []
		for id in Game.unlocked:
			if int(Game.ability_levels.get(id, 0)) < Game.MAX_ABILITY:
				weak.append(id)
		if not weak.is_empty():
			var id: String = Game.variant if weak.has(Game.variant) else weak.pick_random()
			Game.level_up_ability(id)
			if success:
				Game.level_up_ability(id)
			var data: Dictionary = VariantData.get_variant(id)
			message = "%s powered up!" % data["name"]
			color = data["color"]
		else:
			message = "every daven is maxed. have some shards"
	Game.variant_changed.emit() # refreshes the bar
	Game.toast.emit("%s   (+%s)" % [message, HUD.format_number(floorf(bonus))], color)
