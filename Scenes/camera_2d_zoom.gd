extends Camera2D

var min_zoom: float = 0.3
var max_zoom: float = 2.0
var zoom_variable: float = 1.0
var zoom_speed: float = 8.0
var shake_strength: float = 0.0

func _ready() -> void:
	Game.shake.connect(_on_shake)

func _on_shake(amount: float) -> void:
	shake_strength = minf(maxf(shake_strength, amount), 10.0)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		zoom_variable *= 1.1
		print(zoom_variable)  ## debug
	elif event.is_action_pressed("zoom_out"):
		zoom_variable /= 1.1
		print(zoom_variable) ## debug
	# bugtesting so infinite zoom yayay
	zoom_variable = clampf(zoom_variable, min_zoom, max_zoom)

# smooth criminal
func _process(delta: float) -> void:
	# real seconds, otherwise zooming crawls while aiming
	var real: float = delta / maxf(Engine.time_scale, 0.001)
	var zoom_x = zoom.x
	var zoom_y = zoom.y
	var weight = clampf(zoom_speed * real, 0.0, 1.0)
	var smooth_x = lerpf(zoom_x,zoom_variable,weight)
	var smooth_y = lerpf(zoom_y,zoom_variable,weight)
	zoom = Vector2(smooth_x,smooth_y)

	# shaky shaky
	if shake_strength > 0.2:
		offset = Vector2(randf_range(-1.0, 1.0), randf_range(-1.0, 1.0)) * shake_strength
		shake_strength = lerpf(shake_strength, 0.0, clampf(10.0 * real, 0.0, 1.0))
	else:
		offset = Vector2.ZERO
