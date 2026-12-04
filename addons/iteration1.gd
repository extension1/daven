extends Node2D
# chunk generation/unloader holy moly this took 3 years and 15 tutorials
# now also does brick layers, relics, poison and fire. it has seen things

signal brick_broken(layer: TileMapLayer, cell: Vector2i)
signal brick_damaged(pos: Vector2, color: Color, destroyed: bool, gain: float, crit: bool)
signal relic_broken(pos: Vector2)
signal blast(pos: Vector2, radius: float, color: Color)
signal zapped(from: Vector2, to: Vector2)

const MAX_LAYER := 7
const RELIC_COORD := Vector2i(7, 0)
const RELIC_REGION := 22
const RELIC_CHANCE := 0.55
const MAX_STATUS := 160

# tile-as-HP: column 0 in the strip = 1 hp, column 6 = 7 hp. placeholders for now i have 0 time
const LAYER_ART := preload("res://placeholders/brick_layers.png")

const LAYER_COLORS: Array[Color] = [
	Color(0.45, 0.45, 0.52), Color(0.79, 0.50, 0.31), Color(0.62, 0.26, 0.26),
	Color(0.72, 0.66, 0.53), Color(0.65, 0.58, 0.47), Color(0.95, 0.76, 0.52),
	Color(0.86, 0.47, 0.36),
]

@export var hand_layer: TileMapLayer
@export var glow_layer: TileMapLayer
@export var target: Node2D

@export_group("Tiles")
@export var auto_detect_tiles: bool = true
@export var floor_source: int = 0
@export var floor_atlas: Vector2i = Vector2i(2, 27)
@export var floor_alt: int = 0

@export_group("Generation")
@export var world_seed: int = 1337
@export var chunk_size: int = 16
@export var load_radius: int = 2
@export var unload_radius: int = 4
@export var chunks_per_frame: int = 2
@export var floor_depth: int = 12
@export var debug_draw: bool = false
@export var noise_frequency: float = 0.08
@export_range(-1.0, 1.0) var hollow_threshold: float = 0.55
# fill the empty space next to the hand made column i thjink
@export var fill_beside_hand_map: bool = true
@export var spawn_cell: Vector2i = Vector2i(-1, -2)

@export_group("Difficulty")
@export var ring_size: float = 12.0 # tiles per extra layer of toughness
@export var value_growth: float = 1.25 # shards get x this much every ring

var brick_layer: TileMapLayer
var floor_layer: TileMapLayer
var noise := FastNoiseLite.new()
var depth_noise := FastNoiseLite.new()
var hand_rect := Rect2i()
var blocked_rect := Rect2i()
var floor_row: int = 0

var loaded: Dictionary = {}
var pending: Array[Vector2i] = []
var center_chunk := Vector2i(1 << 30, 1 << 30)
var refresh_timer: float = 0.0

var status: Dictionary = {} # cell -> poison / fire stuff
var relic_cells: Dictionary = {} # loaded relics, so they can sparkle
var _relic_spots: Dictionary = {} # region -> cell

func _ready() -> void:
	add_to_group("chunk_world")

	noise.seed = world_seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = noise_frequency
	depth_noise.seed = world_seed + 7
	depth_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	depth_noise.frequency = 0.15

	if hand_layer == null:
		hand_layer = get_parent().get_node_or_null("TileMapLayer") as TileMapLayer
	if glow_layer == null:
		glow_layer = get_parent().get_node_or_null("actual glowy bedrock") as TileMapLayer
	if hand_layer == null or glow_layer == null:
		push_error("ChunkWorld: couldnt find the actual bedrock layer, assign them in the inspector or something")
		set_process(false)
		return

	hand_rect = hand_layer.get_used_rect()
	var both: Rect2i = hand_rect.merge(glow_layer.get_used_rect())
	floor_row = both.end.y - 1
	blocked_rect = hand_rect if fill_beside_hand_map else both
	if auto_detect_tiles:
		_detect_floor_tile()
	queue_redraw()

	brick_layer = _make_brick_layer()
	floor_layer = _make_floor_layer()
	_restore_hand_map()
	_place_hand_relic()

func _detect_floor_tile() -> void:
	var lowest_y: int = -999999
	for cell in glow_layer.get_used_cells():
		if cell.y > lowest_y:
			lowest_y = cell.y
			floor_source = glow_layer.get_cell_source_id(cell)
			floor_atlas = glow_layer.get_cell_atlas_coords(cell)
			floor_alt = glow_layer.get_cell_alternative_tile(cell)

# builds the tileset in code so theres no fiddling in the editor
func _build_tileset() -> TileSet:
	var tiles := TileSet.new()
	tiles.tile_size = Vector2i(16, 16)
	tiles.add_physics_layer()
	tiles.set_physics_layer_collision_layer(0, 1)
	tiles.add_custom_data_layer()
	tiles.set_custom_data_layer_name(0, "breakable")
	tiles.set_custom_data_layer_type(0, TYPE_BOOL)

	var source := TileSetAtlasSource.new()
	source.texture = LAYER_ART
	source.texture_region_size = Vector2i(16, 16)
	tiles.add_source(source, 0)

	var box := PackedVector2Array([Vector2(-8, -8), Vector2(8, -8), Vector2(8, 8), Vector2(-8, 8)])
	for i in range(MAX_LAYER + 1):
		source.create_tile(Vector2i(i, 0))
		var data: TileData = source.get_tile_data(Vector2i(i, 0), 0)
		data.add_collision_polygon(0)
		data.set_collision_polygon_points(0, 0, box)
		data.set_custom_data("breakable", true)
	return tiles

func _make_brick_layer() -> TileMapLayer:
	var layer := TileMapLayer.new()
	layer.name = "GenBricks"
	layer.tile_set = _build_tileset()
	layer.transform = hand_layer.transform
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	layer.add_to_group("generated_bricks")
	# godot yells at me so this i guess
	hand_layer.add_sibling.call_deferred(layer)
	return layer

func _make_floor_layer() -> TileMapLayer:
	var layer := glow_layer.duplicate() as TileMapLayer
	layer.name = "GenFloor"
	layer.clear()
	glow_layer.add_sibling.call_deferred(layer)
	return layer

# punch the holes from the save file back into the hand made map
func _restore_hand_map() -> void:
	for cell in Game.changed_cells:
		if Game.changed_cells[cell] <= 0 and hand_layer.get_cell_source_id(cell) != -1:
			hand_layer.erase_cell(cell)

# one relic is always close to spawn so you actually find out they exist
func _place_hand_relic() -> void:
	if not Game.hand_relic_placed:
		var options: Array[Vector2i] = []
		for cell in hand_layer.get_used_cells():
			var dist: float = Vector2(cell - spawn_cell).length()
			if dist >= 4.0 and dist <= 7.0 and glow_layer.get_cell_source_id(cell) == -1:
				options.append(cell)
		if options.is_empty():
			return
		var rng := RandomNumberGenerator.new()
		rng.seed = world_seed
		Game.hand_relic = options[rng.randi() % options.size()]
		Game.hand_relic_placed = true

	if Game.changed_cells.get(Game.hand_relic, 1) > 0:
		hand_layer.erase_cell(Game.hand_relic)
		_set_relic(Game.hand_relic)

func _process(delta: float) -> void:
	if target == null:
		target = get_tree().get_first_node_in_group("player") as Node2D
		if target == null:
			return
	if not brick_layer.is_inside_tree() or not floor_layer.is_inside_tree():
		return

	refresh_timer -= delta
	if refresh_timer <= 0.0:
		refresh_timer = 0.2
		var cc := _cell_to_chunk(cell_at(target.global_position))
		if cc != center_chunk:
			center_chunk = cc
			_refresh_chunks()

	var budget := chunks_per_frame
	while budget > 0 and not pending.is_empty():
		_generate_chunk(pending.pop_front())
		budget -= 1

	_tick_status(delta)

# ---------- chunks ----------

func _cell_to_chunk(cell: Vector2i) -> Vector2i:
	return Vector2i(floori(float(cell.x) / chunk_size), floori(float(cell.y) / chunk_size))

func _chunk_dist(cc: Vector2i) -> int:
	return maxi(absi(cc.x - center_chunk.x), absi(cc.y - center_chunk.y))

func _refresh_chunks() -> void:
	var wanted: Array[Vector2i] = []
	for dx in range(-load_radius, load_radius + 1):
		for dy in range(-load_radius, load_radius + 1):
			var cc := center_chunk + Vector2i(dx, dy)
			if not loaded.has(cc) and not pending.has(cc):
				wanted.append(cc)
	wanted.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return (a - center_chunk).length_squared() < (b - center_chunk).length_squared())
	pending.append_array(wanted)

	for key in loaded.keys():
		var cc: Vector2i = key
		if _chunk_dist(cc) > unload_radius:
			_unload_chunk(cc)

func _generate_chunk(cc: Vector2i) -> void:
	if loaded.has(cc) or _chunk_dist(cc) > load_radius:
		return
	loaded[cc] = true
	var origin := cc * chunk_size
	for x in range(chunk_size):
		for y in range(chunk_size):
			var cell := origin + Vector2i(x, y)
			# bounding box no spawny area
			if cell.y >= floor_row + floor_depth or blocked_rect.has_point(cell):
				continue
			if glow_layer.get_cell_source_id(cell) != -1:
				continue
			if cell.y >= floor_row:
				floor_layer.set_cell(cell, floor_source, floor_atlas, floor_alt)
				continue

			var left: int = Game.changed_cells.get(cell, -1)
			if left == 0:
				continue
			if _is_relic_spot(cell):
				_set_relic(cell)
			elif left > 0:
				brick_layer.set_cell(cell, 0, Vector2i(left - 1, 0))
			elif noise.get_noise_2d(cell.x, cell.y) < hollow_threshold:
				brick_layer.set_cell(cell, 0, Vector2i(layer_for(cell) - 1, 0))

func _unload_chunk(cc: Vector2i) -> void:
	loaded.erase(cc)
	var origin := cc * chunk_size
	for x in range(chunk_size):
		for y in range(chunk_size):
			var cell := origin + Vector2i(x, y)
			# dont nuke the hand relic, it doesnt get regenerated
			if blocked_rect.has_point(cell):
				continue
			brick_layer.erase_cell(cell)
			floor_layer.erase_cell(cell)
			relic_cells.erase(cell)
			status.erase(cell)

# ---------- relics ----------

func _is_relic_spot(cell: Vector2i) -> bool:
	var region := Vector2i(floori(float(cell.x) / RELIC_REGION), floori(float(cell.y) / RELIC_REGION))
	if not _relic_spots.has(region):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(Vector3i(region.x, region.y, world_seed))
		var spot := Vector2i(1 << 30, 1 << 30)
		if rng.randf() < RELIC_CHANCE:
			spot = region * RELIC_REGION + Vector2i(
				rng.randi_range(2, RELIC_REGION - 3), rng.randi_range(2, RELIC_REGION - 3))
		_relic_spots[region] = spot
	return _relic_spots[region] == cell

func _set_relic(cell: Vector2i) -> void:
	brick_layer.set_cell(cell, 0, RELIC_COORD)
	relic_cells[cell] = true

# used by the dev button
func spawn_relic_near(pos: Vector2) -> bool:
	var origin: Vector2i = cell_at(pos)
	for attempt in range(80):
		var cell := origin + Vector2i(randi_range(-6, 6), randi_range(-6, 6))
		if Vector2(cell - origin).length() < 3.0 or _is_bedrock(cell):
			continue
		hand_layer.erase_cell(cell)
		_set_relic(cell)
		return true
	return false

# ---------- asking the world stuff ----------

func cell_at(pos: Vector2) -> Vector2i:
	return hand_layer.local_to_map(hand_layer.to_local(pos))

func cell_center(cell: Vector2i) -> Vector2:
	return hand_layer.to_global(hand_layer.map_to_local(cell))

func tile_px() -> float:
	return hand_layer.tile_set.tile_size.x * hand_layer.global_scale.x

func _is_bedrock(cell: Vector2i) -> bool:
	return glow_layer.get_cell_source_id(cell) != -1 or floor_layer.get_cell_source_id(cell) != -1

func is_breakable(cell: Vector2i) -> bool:
	if _is_bedrock(cell):
		return false
	if brick_layer.get_cell_source_id(cell) != -1:
		return true
	var data: TileData = hand_layer.get_cell_tile_data(cell)
	return data != null and data.get_custom_data("breakable")

func is_wall(cell: Vector2i) -> bool:
	return _is_bedrock(cell) \
		or brick_layer.get_cell_source_id(cell) != -1 \
		or hand_layer.get_cell_source_id(cell) != -1

# how far outside the hand made map. 0 = inside
func dist_out(cell: Vector2i) -> float:
	var dx: int = maxi(maxi(hand_rect.position.x - cell.x, cell.x - (hand_rect.end.x - 1)), 0)
	var dy: int = maxi(maxi(hand_rect.position.y - cell.y, cell.y - (hand_rect.end.y - 1)), 0)
	return Vector2(dx, dy).length()

func layer_for(cell: Vector2i) -> int:
	var ring: float = dist_out(cell) / ring_size
	return clampi(1 + floori(ring + depth_noise.get_noise_2d(cell.x, cell.y) * 0.9), 1, MAX_LAYER)

# shards per layer you chip off. further = richer, this is where numbers go brr
func value_for(cell: Vector2i) -> float:
	return pow(value_growth, dist_out(cell) / ring_size)

func breakables_in_radius(center: Vector2i, radius: int) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for x in range(-radius, radius + 1):
		for y in range(-radius, radius + 1):
			var cell := center + Vector2i(x, y)
			if cell != center and is_breakable(cell):
				out.append(cell)
	return out

# ---------- breaking stuff ----------

# returns {removed, destroyed, leftover}
func damage_cell(cell: Vector2i, amount: int, bonus: float = 1.0, crit: bool = false) -> Dictionary:
	var result: Dictionary = {"removed": 0, "destroyed": false, "leftover": 0}
	if amount <= 0 or not is_breakable(cell):
		return result

	var layer: TileMapLayer = brick_layer if brick_layer.get_cell_source_id(cell) != -1 else hand_layer
	var relic: bool = layer == brick_layer and brick_layer.get_cell_atlas_coords(cell) == RELIC_COORD
	var hp: int = 1
	if layer == brick_layer and not relic:
		hp = brick_layer.get_cell_atlas_coords(cell).x + 1

	var removed: int = mini(hp, amount)
	var left: int = hp - removed
	result["removed"] = removed
	Game.changed_cells[cell] = left

	var pos: Vector2 = cell_center(cell)
	var gain: float = 0.0
	if not relic:
		gain = removed * value_for(cell) * Game.shard_mult() * bonus
		Game.add_shards(gain)
	var color: Color = Color(1.0, 0.85, 0.3) if relic else LAYER_COLORS[hp - 1]

	if left > 0:
		brick_layer.set_cell(cell, 0, Vector2i(left - 1, 0))
		Sfx.play("hit", -14.0)
	else:
		result["destroyed"] = true
		result["leftover"] = amount - removed
		layer.erase_cell(cell)
		notify_broken(layer, cell)
		Sfx.play("break", -10.0, 0.2)

	brick_damaged.emit(pos, color, left <= 0, gain, crit)
	if relic and left <= 0:
		relic_broken.emit(pos)
	return result

func notify_broken(layer: TileMapLayer, cell: Vector2i) -> void:
	status.erase(cell)
	relic_cells.erase(cell)
	Game.total_broken += 1
	brick_broken.emit(layer, cell)

# whatever special thing each daven does when something of his hits a brick
func variant_effect(id: String, cell: Vector2i, damage: int, destroyed: bool, from_body: bool) -> void:
	var power: int = Game.ability(id)
	match id:
		"poison", "fire":
			if from_body:
				for side in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
					apply_status(cell + side, id, power)
			if not destroyed:
				apply_status(cell, id, power)
			elif not from_body:
				var near: Array[Vector2i] = breakables_in_radius(cell, 1)
				if not near.is_empty():
					apply_status(near.pick_random(), id, power)
		"boom":
			var radius: int = 2 if power >= 4 else 1
			@warning_ignore("integer_division")
			var splash: int = maxi(1, damage / 2 + power / 2)
			for other in breakables_in_radius(cell, radius):
				damage_cell(other, splash)
			blast.emit(cell_center(cell), (radius + 0.5) * tile_px(), Color(1.0, 0.45, 0.2))
			Sfx.play("boom", -12.0, 0.2, 120)
			if from_body:
				Game.shake.emit(6.0)
		"zap":
			var targets: Array[Vector2i] = breakables_in_radius(cell, 3)
			targets.shuffle()
			var from: Vector2 = cell_center(cell)
			for i in range(mini(2 + power, targets.size())):
				var to: Vector2 = cell_center(targets[i])
				zapped.emit(from, to)
				damage_cell(targets[i], damage)
				from = to
			if not targets.is_empty():
				Sfx.play("zap", -16.0, 0.3, 140)

func apply_status(cell: Vector2i, kind: String, power: int, spread: int = -1) -> void:
	if status.size() >= MAX_STATUS or status.has(cell) or not is_breakable(cell):
		return
	var burning: bool = kind == "fire"
	@warning_ignore("integer_division")
	var half: int = power / 2
	var interval: float = 0.4 if burning else 1.1
	status[cell] = {
		"kind": kind,
		"ticks": 2 if burning else 3 + half,
		"interval": interval,
		"timer": interval * randf_range(0.7, 1.3),
		"spread": spread if spread >= 0 else 2 + half,
		"chance": 0.45 + 0.05 * power if burning else 0.55,
		"power": power,
	}

func _tick_status(delta: float) -> void:
	for cell in status.keys():
		if not status.has(cell):
			continue
		var effect: Dictionary = status[cell]
		effect["timer"] -= delta
		if effect["timer"] > 0.0:
			continue
		if not is_breakable(cell):
			status.erase(cell)
			continue
		effect["timer"] = effect["interval"]
		effect["ticks"] -= 1
		if effect["spread"] > 0 and randf() < effect["chance"]:
			var near: Array[Vector2i] = breakables_in_radius(cell, 1)
			if not near.is_empty():
				apply_status(near.pick_random(), effect["kind"], effect["power"], effect["spread"] - 1)
		damage_cell(cell, 1)
		if effect["ticks"] <= 0:
			status.erase(cell)

func _draw() -> void:
	if not debug_draw or hand_layer == null:
		return
	var ts := Vector2(hand_layer.tile_set.tile_size)
	var top_left := to_local(hand_layer.to_global(Vector2(blocked_rect.position) * ts))
	var bottom_right := to_local(hand_layer.to_global(Vector2(blocked_rect.end) * ts))
	draw_rect(Rect2(top_left, bottom_right - top_left), Color.RED, false, 4.0)
	var floor_left := to_local(hand_layer.to_global(Vector2(hand_rect.position.x - 40, floor_row) * ts))
	var floor_right := to_local(hand_layer.to_global(Vector2(hand_rect.end.x + 40, floor_row) * ts))
	draw_line(floor_left, floor_right, Color.DEEP_SKY_BLUE, 4.0)
