extends Node2D
## Draws the simulation as it stands: the valley floor, forest, buildings, stock piles,
## workers, the freight train and the bridge. It reads the sim and never changes it.
## The node's own transform is the camera.

signal tapped(tile: Vector2, facility_id: int, lot: int, target: String)
signal camera_moved

const Iso = preload("res://scripts/game/iso.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")
const Puffs = preload("res://scripts/game/puffs.gd")
const CampaignYard = preload("res://scripts/game/campaign_yard.gd")
const RailTraffic = preload("res://scripts/sim/rail_traffic.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")
const Bubble = preload("res://scripts/game/bubble.gd")
const GROUND_SHADER = preload("res://shaders/ground.gdshader")

const MIN_ZOOM := 0.28
const MAX_ZOOM := 2.4
const MIN_FOCUS := Vector2(3, 3)
const MAX_FOCUS := Vector2(Sim.W - 3, Sim.H - 3)
const POSE_RATE := {"idle": 0.0, "walk": 7.5, "carry": 6.5, "push": 6.5, "work": 3.6}
const PLATFORM_LIFT := 0.26
const BRIDGE_CENTRE := Vector2(48.5, 36.5)

var sim: Sim
var view := 0
var zoom := 1.0
var focus := Vector2(29.0, 30.5)
## The portion of the map left exposed by an open sheet or placement controls.
var viewport_rect := Rect2(0, 0, 540, 960)
## Fraction of a tick elapsed since the last one, for smooth movement.
var alpha := 0.0
var speed := 1.0
var selected := 0
var selected_lot := -1
var show_grid := false:
	set(value):
		show_grid = value
		if _ground_material:
			_ground_material.set_shader_parameter("grid", 1.0 if value else 0.0)

var _ground: Polygon2D
var _ground_material: ShaderMaterial
var _dynamic_image: Image
var _dynamic_texture: ImageTexture
var _skirt: Node2D
var _flat: Node2D
var _objects: Node2D
var _overlay: Node2D
var annotations: Node2D
var _puffs: Puffs
var _selection: Line2D

var _props := []
var _trees := {}
var _tree_stage := {}
var _decor := {}
var _facility_nodes := {}
var _worker_nodes := {}
var _worker_phase := {}
var _previous := {}
var _previous_freight := RailTraffic.FREIGHT_HIDDEN_X
var _previous_branch := RailTraffic.BRANCH_DEPOT_X
var _bubbles := {}
var _piles := {}
var _lot_nodes := {}
var _bridge_nodes := []
var _bridge_stage := -1
var _train: Node2D
var _train_parts := []
var _campaign: CampaignYard
var following_train := false
var following_branch := false
var following_worker := 0
var _far_track_built := false
var _last_project_piles := {}
var _ground_chapter := 0
var _cached_wagon_loads := []
var _yard_clock := 0.0
var _refresh_clock := 0.0
var _smoke_clock := 0.0
var _rng := RandomNumberGenerator.new()

var _touches := {}
var _drag_from := Vector2.ZERO
var _drag_moved := false
var _mouse_down := false
var _pinch_distance := 0.0


func setup(target: Sim) -> void:
	sim = target
	cancel_gesture()
	_worker_phase.clear()
	selected = 0
	selected_lot = -1
	_previous.clear()
	_previous_freight = sim.freight_front()
	_previous_branch = sim.branch_x()
	_rng.seed = sim.seed_value
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for child in get_children():
		child.queue_free()
	_props.clear()
	_trees.clear()
	_tree_stage.clear()
	_decor.clear()
	_facility_nodes.clear()
	_worker_nodes.clear()
	_bubbles.clear()
	_piles.clear()
	_lot_nodes.clear()
	_bridge_nodes.clear()
	_bridge_stage = -1
	_far_track_built = false
	_ground_chapter = 0
	_last_project_piles.clear()
	stop_following()
	_yard_clock = 0.0

	_skirt = Node2D.new()
	add_child(_skirt)
	_build_ground()
	_flat = Node2D.new()
	add_child(_flat)
	_selection = Line2D.new()
	_selection.width = 2.5
	_selection.default_color = Color("#F2BA72")
	_selection.closed = true
	_selection.visible = false
	_flat.add_child(_selection)
	_objects = Node2D.new()
	_objects.y_sort_enabled = true
	add_child(_objects)
	_overlay = Node2D.new()
	add_child(_overlay)
	_puffs = Puffs.new()
	_overlay.add_child(_puffs)
	annotations = Node2D.new()
	_overlay.add_child(annotations)

	_campaign = CampaignYard.new(sim, _objects, _flat)
	_build_static_props()
	_build_trees()
	_build_train()
	_reproject()
	_update_camera()


# --- Camera ----------------------------------------------------------------------------------

func _update_camera() -> void:
	focus = focus.clamp(MIN_FOCUS, MAX_FOCUS)
	scale = Vector2(zoom, zoom)
	position = viewport_rect.get_center() - Iso.project(focus, view) * zoom
	camera_moved.emit()


func set_view(new_view: int) -> void:
	view = posmod(new_view, 4)
	_reproject()
	_update_camera()


func set_zoom(value: float, anchor: Vector2) -> void:
	stop_following()
	var before := screen_to_tile(anchor)
	zoom = clampf(value, MIN_ZOOM, MAX_ZOOM)
	_update_camera()
	var after := screen_to_tile(anchor)
	focus += before - after
	_update_camera()


func pan(screen_delta: Vector2) -> void:
	stop_following()
	var a := Iso.unproject(Vector2.ZERO, view)
	var b := Iso.unproject(screen_delta / zoom, view)
	focus -= b - a
	_update_camera()


func look_at_tile(tile: Vector2, new_zoom: float = -1.0) -> void:
	stop_following()
	focus = tile
	if new_zoom > 0.0:
		zoom = clampf(new_zoom, MIN_ZOOM, MAX_ZOOM)
	_update_camera()


func follow_train(branch: bool = false) -> void:
	following_worker = 0
	following_train = true
	following_branch = branch and sim.flags.has("siding")
	_update_train_camera()


func follow_worker(worker: Sim.Worker) -> void:
	look_at_tile(worker.pos, maxf(zoom, 1.5))
	following_worker = worker.id


func stop_following() -> void:
	following_train = false
	following_worker = 0


func _update_train_camera() -> void:
	var target: Vector2
	if following_branch:
		target = RailTraffic.branch_point(_branch_x(), sim.regional_site(2).x)
	else:
		var engine_x := _train_front()
		if sim.train_phase == Sim.Train.AWAY:
			engine_x = WorldGen.PLATFORM_RECT.get_center().x
		target = Vector2(clampf(engine_x, 3.0, float(Sim.W - 3)), RailTraffic.TRACK_Y)
	if target.distance_squared_to(focus) > 0.0001:
		focus = target
		_update_camera()


func screen_to_tile(point: Vector2) -> Vector2:
	return Iso.unproject((point - position) / zoom, view)


func tile_to_screen(tile: Vector2, z: float = 0.0) -> Vector2:
	return position + Iso.project(tile, view, z) * zoom


# --- Input -----------------------------------------------------------------------------------

func cancel_gesture() -> void:
	_touches.clear()
	_mouse_down = false
	_drag_moved = false
	_pinch_distance = 0.0


func handle_input(event: InputEvent) -> bool:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_drag_from = event.position
				_drag_moved = false
			elif _touches.size() == 2:
				_pinch_distance = _touch_spread()
				_drag_moved = true
		elif _touches.has(event.index):
			_touches.erase(event.index)
			if _touches.is_empty() and not _drag_moved and not event.canceled:
				_tap(event.position)
			_pinch_distance = _touch_spread() if _touches.size() == 2 else 0.0
		return true
	if event is InputEventScreenDrag:
		if not _touches.has(event.index):
			return false
		var last: Vector2 = _touches[event.index]
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var spread := _touch_spread()
			if _pinch_distance > 0.0 and spread > 0.0:
				set_zoom(zoom * spread / _pinch_distance, _touch_centre())
			_pinch_distance = spread
			pan((event.position - last) * 0.5)
		else:
			if event.position.distance_to(_drag_from) > 12.0:
				_drag_moved = true
			if _drag_moved:
				pan(event.position - last)
		return true
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		match event.button_index:
			MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				if event.pressed:
					_mouse_down = true
					_drag_from = event.position
					_drag_moved = false
				elif _mouse_down:
					_mouse_down = false
					if not _drag_moved and event.button_index == MOUSE_BUTTON_LEFT:
						_tap(event.position)
				return true
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					set_zoom(zoom * 1.12, event.position)
				return true
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					set_zoom(zoom / 1.12, event.position)
				return true
	if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _mouse_down:
		if event.position.distance_to(_drag_from) > 6.0:
			_drag_moved = true
		if _drag_moved:
			pan(event.relative)
		return true
	if event is InputEventMagnifyGesture:
		set_zoom(zoom * event.factor, event.position)
		return true
	if event is InputEventPanGesture:
		pan(-event.delta * 12.0)
		return true
	return false


func _touch_spread() -> float:
	var points := _touches.values()
	return points[0].distance_to(points[1]) if points.size() >= 2 else 0.0


func _touch_centre() -> Vector2:
	var points := _touches.values()
	return (points[0] + points[1]) * 0.5 if points.size() >= 2 else viewport_rect.get_center()


func _tap(point: Vector2) -> void:
	var local := (point - position) / zoom
	var best_id := 0
	# A shortage token often sits over the roof of a different workshop.
	var distance := 24.0
	if annotations.visible and not show_grid:
		for id in _bubbles:
			var token: Node2D = _bubbles[id]
			var gap := point.distance_to(token.global_position)
			if gap < distance and sim.facilities.has(id):
				distance = gap
				best_id = id
	if best_id != 0:
		tapped.emit(Iso.unproject(local, view), best_id, -1, "")
		return
	var best_y := -INF
	for id in _facility_nodes:
		var node: Node2D = _facility_nodes[id]
		var sprite: Sprite2D = node.get_node("Body")
		if node.position.y > best_y and _sprite_hit(sprite, local):
			best_y = node.position.y
			best_id = id
	var tile := Iso.unproject(local, view)
	if best_id == 0:
		var cell := Vector2i(tile.floor())
		if cell.x >= 0 and cell.y >= 0 and cell.x < Sim.W and cell.y < Sim.H:
			best_id = sim.occupancy[cell.y * Sim.W + cell.x]
	if best_id != 0:
		tapped.emit(tile, best_id, -1, "")
		return
	for lot in _lot_nodes:
		var sprite: Sprite2D = _lot_nodes[lot].get_node("Body")
		if _sprite_hit(sprite, local):
			tapped.emit(tile, 0, lot, "")
			return
	var campaign_target := _campaign.hit(local, _sprite_hit)
	if campaign_target != "":
		tapped.emit(tile, 0, -1, campaign_target)
		return
	for node: Node2D in _bridge_nodes:
		if _sprite_hit(node.get_node("Body"), local):
			tapped.emit(tile, 0, -1, "bridge")
			return
	if tile.distance_to(BRIDGE_CENTRE) < 3.5:
		tapped.emit(tile, 0, -1, "bridge")
		return
	if Rect2(WorldGen.PLATFORM_RECT).grow(0.6).has_point(tile) or Rect2(Vector2(WorldGen.STATION_TILE), Vector2(2, 2)).has_point(tile):
		tapped.emit(tile, 0, -1, "platform")
		return
	tapped.emit(tile, 0, -1, "")


func _sprite_hit(sprite: Sprite2D, local: Vector2) -> bool:
	if sprite == null or sprite.texture == null or not sprite.is_visible_in_tree():
		return false
	var inside := sprite.get_global_transform().affine_inverse() * (get_global_transform() * local)
	return sprite.get_rect().has_point(inside) and sprite.is_pixel_opaque(inside)


# --- Ground ----------------------------------------------------------------------------------

func _build_ground() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = sim.seed_value + 5
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 3
	var noise_texture := NoiseTexture2D.new()
	noise_texture.width = 256
	noise_texture.height = 256
	noise_texture.seamless = true
	noise_texture.generate_mipmaps = true
	noise_texture.noise = noise

	_ground_material = ShaderMaterial.new()
	_ground_material.shader = GROUND_SHADER
	_ground_material.set_shader_parameter("terrain_map", _terrain_texture())
	_ground_material.set_shader_parameter("water_map", _water_texture())
	_ground_material.set_shader_parameter("noise_tex", noise_texture)
	_ground_material.set_shader_parameter("grid", 0.0)

	_dynamic_image = Image.create_empty(Sim.W, Sim.H, false, Image.FORMAT_RGBA8)
	_dynamic_texture = ImageTexture.create_from_image(_dynamic_image)
	_ground = Polygon2D.new()
	_ground.texture = _dynamic_texture
	_ground.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	_ground.material = _ground_material
	_ground.uv = PackedVector2Array([Vector2(0, 0), Vector2(Sim.W, 0), Vector2(Sim.W, Sim.H), Vector2(0, Sim.H)])
	add_child(_ground)
	_update_dynamic_map()


func _terrain_texture() -> ImageTexture:
	var rock := PackedFloat32Array()
	var forest := PackedFloat32Array()
	rock.resize(Sim.W * Sim.H)
	forest.resize(Sim.W * Sim.H)
	for i in Sim.W * Sim.H:
		rock[i] = 1.0 if sim.terrain[i] == WorldGen.ROCK else 0.0
		forest[i] = 1.0 if sim.tree_growth[i] >= 0.0 and sim.tree_kind[i] < 4 else 0.0
	rock = _blur(rock, 1)
	forest = _blur(forest, 2)
	var bytes := PackedByteArray()
	bytes.resize(Sim.W * Sim.H * 4)
	for i in Sim.W * Sim.H:
		var kind := sim.terrain[i]
		bytes[i * 4] = int(clampf(rock[i] * 1.4, 0.0, 1.0) * 255.0)
		bytes[i * 4 + 1] = int(clampf(forest[i] * 1.3, 0.0, 1.0) * 255.0)
		bytes[i * 4 + 2] = 255 if kind == WorldGen.TRACK else 0
		bytes[i * 4 + 3] = 255 if kind == WorldGen.PLATFORM else 0
	return ImageTexture.create_from_image(Image.create_from_data(Sim.W, Sim.H, false, Image.FORMAT_RGBA8, bytes))


func _blur(values: PackedFloat32Array, radius: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(values.size())
	for y in Sim.H:
		for x in Sim.W:
			var total := 0.0
			var count := 0
			for dy in range(-radius, radius + 1):
				for dx in range(-radius, radius + 1):
					var nx := x + dx
					var ny := y + dy
					if nx >= 0 and ny >= 0 and nx < Sim.W and ny < Sim.H:
						total += values[ny * Sim.W + nx]
						count += 1
			out[y * Sim.W + x] = maxf(values[y * Sim.W + x] * 0.7, total / count)
	return out


func _water_texture() -> ImageTexture:
	var size := 256
	var bytes := PackedByteArray()
	bytes.resize(size * size)
	var step := float(Sim.W) / size
	for py in size:
		var y := (py + 0.5) * step
		var centre := WorldGen.river_center(y)
		var half := WorldGen.river_half_width(y)
		for px in size:
			var x := (px + 0.5) * step
			var inside := half - absf(x - centre)
			bytes[py * size + px] = int(clampf(0.5 + inside * 0.22, 0.0, 1.0) * 255.0)
	return ImageTexture.create_from_image(Image.create_from_data(size, size, false, Image.FORMAT_R8, bytes))


func _update_dynamic_map() -> void:
	var chapter := sim.chapter_number()
	if chapter != _ground_chapter:
		_ground_chapter = chapter
		_ground_material.set_shader_parameter("regional_chapter", float(chapter))
		_ground_material.set_shader_parameter("siding_location", sim.regional_site(2))
		_ground_material.set_shader_parameter("market_location", sim.regional_site(3))
	var bytes := PackedByteArray()
	bytes.resize(Sim.W * Sim.H * 4)
	for i in Sim.W * Sim.H:
		bytes[i * 4] = int(clampf(sim.wear[i] * 1.2, 0.0, 1.0) * 255.0)
		var id := sim.occupancy[i]
		if id != 0:
			var facility: Sim.Facility = sim.facilities.get(id)
			if facility != null:
				bytes[i * 4 + 1] = 255 if facility.built else 120
				bytes[i * 4 + 2] = 0 if facility.built else 255
	for index in WorldGen.LOTS.size():
		var lot: Dictionary = WorldGen.LOTS[index]
		var building := _lot_state(index)
		if building == "":
			continue
		for dy in lot["size"]:
			for dx in lot["size"]:
				var i: int = (lot["tile"].y + dy) * Sim.W + lot["tile"].x + dx
				bytes[i * 4 + 1] = 200 if building == "built" else 90
				bytes[i * 4 + 2] = 0 if building == "built" else 200
	_dynamic_image.set_data(Sim.W, Sim.H, false, Image.FORMAT_RGBA8, bytes)
	_dynamic_texture.update(_dynamic_image)


func _place_ground() -> void:
	var corners := [Vector2(0, 0), Vector2(Sim.W, 0), Vector2(Sim.W, Sim.H), Vector2(0, Sim.H)]
	var points := PackedVector2Array()
	for corner in corners:
		points.append(Iso.project(corner, view))
	_ground.polygon = points
	for child in _skirt.get_children():
		child.queue_free()
	# The valley sits on a block of earth like a tabletop model. Draw its two near faces.
	var lowest := 0
	for i in 4:
		if points[i].y > points[lowest].y:
			lowest = i
	var depth := Vector2(0, 70)
	for side in [-1, 1]:
		var other := posmod(lowest + side, 4)
		var a := points[lowest]
		var b := points[other]
		var face := Polygon2D.new()
		face.polygon = PackedVector2Array([a, b, b + depth, a + depth])
		var top := Color("#6E5B43") if b.x < a.x else Color("#806A4E")
		face.vertex_colors = PackedColorArray([top, top, top.darkened(0.45), top.darkened(0.45)])
		_skirt.add_child(face)
		var lip := Polygon2D.new()
		lip.polygon = PackedVector2Array([a, b, b + Vector2(0, 7), a + Vector2(0, 7)])
		lip.color = Color("#5D7446") if b.x < a.x else Color("#6B8550")
		_skirt.add_child(lip)
		_add_river_cut(corners[lowest], corners[other], a, b, depth)


## Where the river runs off the edge of the model, show it as a band of water on the face.
func _add_river_cut(tile_a: Vector2, tile_b: Vector2, a: Vector2, b: Vector2, depth: Vector2) -> void:
	if not is_equal_approx(tile_a.y, tile_b.y):
		return
	var edge_y := tile_a.y
	var centre := WorldGen.river_center(clampf(edge_y, 0.5, Sim.H - 0.5))
	var half := WorldGen.river_half_width(clampf(edge_y, 0.5, Sim.H - 0.5))
	var span := tile_b.x - tile_a.x
	var t0 := (centre - half - tile_a.x) / span
	var t1 := (centre + half - tile_a.x) / span
	var p0 := a.lerp(b, t0)
	var p1 := a.lerp(b, t1)
	var water := Polygon2D.new()
	water.polygon = PackedVector2Array([p0, p1, p1 + Vector2(0, 14), p0 + Vector2(0, 14)])
	water.color = Color("#4F7C87")
	_skirt.add_child(water)
	var fall := Polygon2D.new()
	fall.polygon = PackedVector2Array([p0 + Vector2(0, 14), p1 + Vector2(0, 14), p1 + depth, p0 + depth])
	fall.vertex_colors = PackedColorArray([Color("#6E9BA4"), Color("#6E9BA4"), Color("#3C5F6A"), Color("#3C5F6A")])
	_skirt.add_child(fall)


# --- Props -----------------------------------------------------------------------------------

## A drawn object fixed in tile space. `rot` is -1 for single-frame art.
func _add_prop(sprite_name: String, tile: Vector2, rot: int, layer: Node2D, z: float = 0.0) -> Node2D:
	var anchor := Node2D.new()
	var body := Bank.make(sprite_name, 0)
	body.name = "Body"
	anchor.add_child(body)
	layer.add_child(anchor)
	_props.append({"node": anchor, "tile": tile, "rot": rot, "name": sprite_name, "z": z})
	return anchor


func _build_static_props() -> void:
	for x in range(0, WorldGen.RAILHEAD_X + 1):
		_add_prop("track", Vector2(x + 0.5, WorldGen.TRACK_Y + 0.5), 0, _flat)
	var platform := WorldGen.PLATFORM_RECT
	_add_prop("platform", Vector2(platform.position) + Vector2(platform.size) * 0.5, 0, _flat)
	_add_prop("station", Vector2(WorldGen.STATION_TILE) + Vector2(1.0, 0.5), 0, _objects)
	_add_prop("buffer_stop", Vector2(WorldGen.RAILHEAD_X + 0.7, WorldGen.TRACK_Y + 0.5), 0, _objects).name = "BufferStop"
	_add_prop("campfire", WorldGen.CAMPFIRE, 0, _objects)
	_add_prop("well", Vector2(WorldGen.WELL_TILE) + Vector2(0.5, 0.5), 0, _objects)
	for spot in [Vector2(24.2, 34.2), Vector2(31.8, 34.2), Vector2(37.4, 29.6), Vector2(41.6, 27.2)]:
		_add_prop("lamp", spot, -1, _objects)
	# Rock faces and boulders on the outcrop.
	for y in Sim.H:
		for x in Sim.W:
			var i := y * Sim.W + x
			if sim.terrain[i] != WorldGen.ROCK:
				continue
			var tile := Vector2(x + 0.5, y + 0.5)
			var roll := _hash(i)
			if _rock_neighbours(x, y) >= 6:
				_add_prop("rock_%d" % (i % 3), tile + Vector2(roll - 0.5, _hash(i + 7) - 0.5) * 0.3, -1, _objects)
			elif roll < 0.5:
				_add_prop("boulder_%d" % (i % 3), tile + Vector2(roll - 0.25, _hash(i + 3) - 0.5) * 0.4, -1, _objects)
	# Grass tufts, flowers and bushes.
	for y in range(2, Sim.H - 2):
		for x in range(2, Sim.W - 2):
			var i := y * Sim.W + x
			if sim.terrain[i] != WorldGen.GRASS or sim.tree_growth[i] >= 0.0:
				continue
			if absi(y - WorldGen.TRACK_Y) <= 1 or Rect2i(WorldGen.PLATFORM_RECT).grow(1).has_point(Vector2i(x, y)):
				continue
			var roll := _hash(i * 3 + 1)
			var sprite_name := ""
			if roll < 0.035:
				sprite_name = "bush_%d" % (i % 2)
			elif roll < 0.07:
				sprite_name = "flowers_%d" % (i % 2)
			elif roll < 0.26:
				sprite_name = "tuft_%d" % (i % 2)
			if sprite_name == "":
				continue
			var tile := Vector2(x + _hash(i + 11), y + _hash(i + 13))
			_decor[i] = _add_prop(sprite_name, tile, -1, _objects)


func _rock_neighbours(x: int, y: int) -> int:
	var count := 0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var nx: int = x + dx
			var ny: int = y + dy
			if (dx != 0 or dy != 0) and nx >= 0 and ny >= 0 and nx < Sim.W and ny < Sim.H:
				if sim.terrain[ny * Sim.W + nx] == WorldGen.ROCK:
					count += 1
	return count


func _hash(i: int) -> float:
	var h := (i * 374761393 + sim.seed_value * 668265263) & 0x7fffffff
	h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff
	return float(h % 10007) / 10007.0


func _build_trees() -> void:
	for i in Sim.W * Sim.H:
		if sim.tree_growth[i] >= 0.0:
			_update_tree(i)


func _tree_sprite(i: int) -> String:
	var growth := sim.tree_growth[i]
	if growth < 0.0:
		return ""
	var broadleaf := sim.tree_kind[i] >= 4
	if growth < 0.18:
		return "stump"
	if growth < 0.5:
		return "sapling"
	if growth < 1.0:
		return "bush_%d" % (i % 2) if broadleaf else "spruce_young_%d" % (i % 2)
	if broadleaf:
		return "broadleaf_%d" % (sim.tree_kind[i] - 4)
	return "spruce_%d" % sim.tree_kind[i]


func _update_tree(i: int) -> void:
	var sprite_name := _tree_sprite(i)
	if _tree_stage.get(i, "") == sprite_name:
		return
	_tree_stage[i] = sprite_name
	var node: Node2D = _trees.get(i)
	if sprite_name == "":
		if node:
			node.queue_free()
			_trees.erase(i)
		return
	var tile := Vector2(i % Sim.W + 0.5, i / Sim.W + 0.5) + Vector2(_hash(i) - 0.5, _hash(i + 5) - 0.5) * 0.3
	if node == null:
		node = Node2D.new()
		var body := Sprite2D.new()
		body.name = "Body"
		node.add_child(body)
		_objects.add_child(node)
		_trees[i] = node
		node.set_meta("tile", tile)
	Bank.apply(node.get_node("Body"), sprite_name, 0)
	var flip := _hash(i + 17) < 0.5
	node.get_node("Body").flip_h = flip and not sprite_name.begins_with("stump")
	if flip and not sprite_name.begins_with("stump"):
		var sprite: Sprite2D = node.get_node("Body")
		sprite.offset.x = -sprite.region_rect.size.x - sprite.offset.x
	node.position = Iso.project(tile, view)


# --- Reprojection when the view turns ---------------------------------------------------------

func _reproject() -> void:
	_place_ground()
	for prop in _props:
		var node: Node2D = prop["node"]
		if not is_instance_valid(node):
			continue
		node.position = Iso.project(prop["tile"], view, prop["z"])
		if prop["rot"] >= 0:
			Bank.apply(node.get_node("Body"), prop["name"], Iso.facing(prop["rot"], view))
	for i in _trees:
		var node: Node2D = _trees[i]
		node.position = Iso.project(node.get_meta("tile"), view)
	for id in _facility_nodes:
		_facility_nodes[id].set_meta("key", "")
	for lot in _lot_nodes:
		_lot_nodes[lot].set_meta("key", "")
	_bridge_stage = -1
	_yard_clock = 0.0
	for key in _piles:
		_piles[key].set_meta("key", "")
	_update_selection()


# --- Per-frame sync --------------------------------------------------------------------------

## Blend workers and rail traffic between the same pair of simulation ticks.
func before_tick() -> void:
	_previous_freight = sim.freight_front()
	_previous_branch = sim.branch_x()
	for worker: Sim.Worker in sim.workers:
		_previous[worker.id] = worker.pos


func _process(delta: float) -> void:
	if sim == null:
		return
	_yard_clock -= delta
	if _yard_clock <= 0.0:
		_yard_clock = 0.14
		_sync_facilities()
		_sync_platform()
		_sync_lots()
		_sync_projects()
		_sync_bridge()
		_campaign.refresh(view)
		_cached_wagon_loads = _wagon_loads()
	_sync_workers(delta)
	_sync_train()
	_campaign.tick_branch(view, delta, _puffs, _branch_x())
	if following_train:
		_update_train_camera()
	_refresh_clock -= delta
	if _refresh_clock <= 0.0:
		_refresh_clock = 0.5
		_update_dynamic_map()
		_refresh_trees()
	_ambient(delta)


func _refresh_trees() -> void:
	for i in Sim.W * Sim.H:
		var growth := sim.tree_growth[i]
		if growth >= 0.0 or _trees.has(i):
			_update_tree(i)
	for i in _decor.keys():
		if sim.occupancy[i] != 0 or sim.wear[i] > 0.35:
			_decor[i].visible = false


func _sync_facilities() -> void:
	for id in _facility_nodes.keys():
		if not sim.facilities.has(id):
			_facility_nodes[id].queue_free()
			_facility_nodes.erase(id)
			if _bubbles.has(id):
				_bubbles[id].queue_free()
				_bubbles.erase(id)
			for side in ["in", "out", "stock"]:
				for n in 4:
					_drop_pile("%d:%s:%d" % [id, side, n])
			if selected == id:
				selected = 0
				_update_selection()
	for facility: Sim.Facility in sim.facilities.values():
		var node: Node2D = _facility_nodes.get(facility.id)
		if node == null:
			node = Node2D.new()
			node.y_sort_enabled = true
			var body := Sprite2D.new()
			body.name = "Body"
			node.add_child(body)
			var layers := Node2D.new()
			layers.name = "Layers"
			layers.y_sort_enabled = true
			node.add_child(layers)
			var retrofit := Sprite2D.new()
			retrofit.name = "Motor"
			retrofit.visible = false
			node.add_child(retrofit)
			var extra := Sprite2D.new()
			extra.name = "Extra"
			node.add_child(extra)
			_objects.add_child(node)
			_facility_nodes[facility.id] = node
			node.set_meta("key", "")
			if facility.id == selected:
				_update_selection()
		var size := sim.facility_size(facility)
		var facing := Iso.facing(facility.rot, view)
		var sprite_name := "%s_t%d" % [facility.type, facility.tier] if facility.built else "site_%d" % size
		var upgrading := facility.built and facility.site != 0
		var key := "%s/%d/%s/%s" % [sprite_name, facing, upgrading, facility.motorized]
		if node.get_meta("key") != key:
			node.set_meta("key", key)
			node.position = Iso.project(sim.facility_center(facility), view)
			Bank.apply(node.get_node("Body"), sprite_name, facing)
			_set_facility_layers(node, sprite_name, facing)
			var motor: Sprite2D = node.get_node("Motor")
			motor.visible = facility.motorized
			if motor.visible:
				Bank.apply(motor, "motor_retrofit", facing)
				motor.position = Iso.project(sim.facility_point(facility, [1.10, 0.52]), view) - node.position
			var extra: Sprite2D = node.get_node("Extra")
			extra.visible = upgrading
			if upgrading:
				Bank.apply(extra, "stakes", facing)
				extra.position = Iso.project(sim.access_pos(facility) + Iso.turn(Vector2(0.9, 0.2), facility.rot), view) - node.position
		node.modulate = Color(1.12, 1.1, 1.04) if facility.id == selected else Color.WHITE
		_sync_facility_piles(facility)
		_sync_bubble(facility, node)


func _set_facility_layers(node: Node2D, sprite_name: String, facing: int) -> void:
	var group: Node2D = node.get_node("Layers")
	var body: Sprite2D = node.get_node("Body")
	for child in group.get_children():
		group.remove_child(child)
		child.queue_free()
	var layers := Bank.facility_layers(sprite_name, facing, body)
	# Keep the complete silhouette available for pixel-accurate taps.
	body.self_modulate.a = 1.0 if layers.is_empty() else 0.0
	for layer: Array in layers:
		var part := MeshInstance2D.new()
		part.mesh = layer[1]
		part.texture = body.texture
		part.position.y = layer[0]
		group.add_child(part)


func _local_point(facility: Sim.Facility, key: String) -> Vector2:
	var def: Dictionary = sim.data.facilities[facility.type]
	return sim.facility_point(facility, def.get(key, def["access"]))


func _sync_facility_piles(facility: Sim.Facility) -> void:
	var facing := Iso.facing(facility.rot, view)
	if not facility.built and facility.site != 0 and sim.sites.has(facility.site):
		var site: Sim.Site = sim.sites[facility.site]
		_site_piles("%d:in" % facility.id, site, _local_point(facility, "in_pile"), facing)
		_drop_pile("%d:out:0" % facility.id)
		return
	if facility.type == "warehouse":
		# Show the biggest stocks in the yard so the store visibly fills up.
		var items := []
		for item in sim.stock:
			if sim.stock[item] > 0:
				items.append(item)
		items.sort_custom(func(a, b): return sim.stock[a] > sim.stock[b])
		var spots := [Vector2(-1.85, 1.3), Vector2(-1.85, 0.25), Vector2(1.85, 1.3), Vector2(1.85, 0.25)]
		for n in spots.size():
			var key := "%d:stock:%d" % [facility.id, n]
			if n < items.size():
				var tile := sim.facility_center(facility) + Iso.turn(spots[n], facility.rot)
				_show_pile(key, items[n], sim.stock[items[n]], tile, facing)
			else:
				_drop_pile(key)
		return
	if facility.site != 0 and sim.sites.has(facility.site):
		_site_piles("%d:in" % facility.id, sim.sites[facility.site], _local_point(facility, "in_pile"), facing)
	else:
		_show_buffer("%d:in:0" % facility.id, facility.inbuf, _local_point(facility, "in_pile"), facing)
	_show_buffer("%d:out:0" % facility.id, facility.outbuf, _local_point(facility, "out_pile"), facing)


func _site_piles(prefix: String, site: Sim.Site, tile: Vector2, facing: int) -> void:
	var n := 0
	for item in site.needs:
		var have: int = site.delivered.get(item, 0)
		var key := "%s:%d" % [prefix, n]
		if have > 0:
			_show_pile(key, item, have, tile + Vector2(0.0, -0.7 * n), facing)
		else:
			_drop_pile(key)
		n += 1
	while n < 4:
		_drop_pile("%s:%d" % [prefix, n])
		n += 1


func _show_buffer(key: String, buffer: Dictionary, tile: Vector2, facing: int) -> void:
	var best := ""
	var amount := 0
	for item in buffer:
		if buffer[item] > amount:
			amount = buffer[item]
			best = item
	if amount > 0:
		_show_pile(key, best, amount, tile, facing)
	else:
		_drop_pile(key)


func _pile_level(amount: int) -> int:
	return 1 if amount <= 3 else (2 if amount <= 9 else 3)


func _show_pile(key: String, item: String, amount: int, tile: Vector2, facing: int, z: float = 0.0) -> void:
	var node: Node2D = _piles.get(key)
	if node == null:
		node = Node2D.new()
		var body := Sprite2D.new()
		body.name = "Body"
		node.add_child(body)
		_objects.add_child(node)
		_piles[key] = node
		node.set_meta("key", "")
	var state := "%s/%d/%d/%s/%.2f" % [item, _pile_level(amount), facing, tile, z]
	if node.get_meta("key") != state:
		node.set_meta("key", state)
		Bank.apply(node.get_node("Body"), "pile_%s_%d" % [item, _pile_level(amount)], facing)
		node.position = Iso.project(tile, view)
		node.get_node("Body").position.y = -z * Iso.Z_UNIT


func _drop_pile(key: String) -> void:
	if _piles.has(key):
		_piles[key].queue_free()
		_piles.erase(key)


func _sync_bubble(facility: Sim.Facility, node: Node2D) -> void:
	var bubble: Bubble = _bubbles.get(facility.id)
	if not Advisor.has_stalled(facility):
		if bubble:
			bubble.queue_free()
			_bubbles.erase(facility.id)
		return
	if bubble == null:
		bubble = Bubble.new()
		annotations.add_child(bubble)
		_bubbles[facility.id] = bubble
	var item := ""
	match facility.status:
		Sim.Status.WAIT_INPUT:
			item = facility.wait_item
		Sim.Status.OUTPUT_FULL:
			for key in facility.outbuf:
				if facility.outbuf[key] > 0:
					item = key
		Sim.Status.NO_RESOURCE:
			item = "logs"
	bubble.setup(facility.status, item)
	bubble.scale = Vector2.ONE / clampf(zoom, 0.55, 1.5)
	var height := 2.1 if sim.facility_size(facility) >= 3 else 1.7
	bubble.position = node.position + Vector2(0, -height * Iso.Z_UNIT) + Vector2(0, sin(Time.get_ticks_msec() * 0.004 + facility.id) * 2.0)


func _sync_workers(delta: float) -> void:
	for id in _worker_nodes.keys():
		if sim.worker_by_id(id) == null:
			_worker_nodes[id].queue_free()
			_worker_nodes.erase(id)
	for worker: Sim.Worker in sim.workers:
		var node: Node2D = _worker_nodes.get(worker.id)
		if node == null:
			node = _make_worker_node()
			_worker_nodes[worker.id] = node
			_worker_phase[worker.id] = _rng.randf() * 4.0
		var from: Vector2 = _previous.get(worker.id, worker.pos)
		var tile := from.lerp(worker.pos, alpha) if from.distance_to(worker.pos) < 2.0 else worker.pos
		if following_worker == worker.id and not focus.is_equal_approx(tile):
			focus = tile
			_update_camera()
		var role := "hauler"
		if worker.home != 0 and sim.facilities.has(worker.home):
			role = sim.data.facilities[sim.facilities[worker.home].type]["role"]
		if worker.job.get("kind", "") == "build":
			role = "maker" if role == "hauler" else role
		var pose := worker.anim
		if not worker.walking and pose in ["walk", "carry"]:
			pose = "idle"
		var phase: float = _worker_phase[worker.id]
		if pose != "push" or worker.walking:
			phase += delta * speed * POSE_RATE.get(pose, 0.0)
		_worker_phase[worker.id] = phase
		var frames: int = 1 if pose == "idle" else (3 if pose == "work" else 4)
		var heading := Iso.heading(worker.dir, view)
		var lift := PLATFORM_LIFT if Rect2(WorldGen.PLATFORM_RECT).has_point(tile) else 0.0
		node.position = Iso.project(tile, view)
		var person: Node2D = node.get_node("Person")
		var body: Sprite2D = person.get_node("Body")
		Bank.apply(body, "w_%s_%s_%d" % [role, pose, int(phase) % frames], heading)
		body.position.y = -lift * Iso.Z_UNIT
		var load: Sprite2D = person.get_node("Load")
		var cart: Node2D = node.get_node("Cart")
		var direction := Iso.turn(Vector2.RIGHT.rotated(heading * PI / 4.0), -view)
		var screen_dir := Iso.project(tile + direction, view) - node.position
		if pose == "push":
			cart.visible = true
			var tier := 3 if sim.store().tier >= 3 else 2
			var cart_body: Sprite2D = cart.get_node("Body")
			Bank.apply(cart_body, "cart_t%d" % tier, heading)
			# The cart model is 0.46 tiles ahead of the worker, with its deck
			# centred another 0.10 tiles forward and 0.25 tiles above ground.
			var cart_tile := tile + direction * 0.56
			var cart_lift := PLATFORM_LIFT if Rect2(WorldGen.PLATFORM_RECT).has_point(cart_tile) else 0.0
			cart.position = screen_dir * 0.56
			cart_body.position = -screen_dir * 0.10 + Vector2(0, -cart_lift * Iso.Z_UNIT)
			var cart_load: Sprite2D = cart.get_node("Load")
			cart_load.visible = worker.carry_qty > 0
			if worker.carry_qty > 0:
				Bank.apply_load(cart_load, worker.carry_item, heading)
				cart_load.position = Vector2(0, -(cart_lift + 0.25) * Iso.Z_UNIT)
			load.visible = false
		else:
			cart.visible = false
			load.visible = worker.carry_qty > 0
			if load.visible:
				Bank.apply_load(load, worker.carry_item, heading)
				load.position = screen_dir * 0.2 + Vector2(0, -(lift + 0.42) * Iso.Z_UNIT)
				person.move_child(load, -1 if screen_dir.y >= -0.1 else 0)


func _make_worker_node() -> Node2D:
	var node := Node2D.new()
	node.y_sort_enabled = true
	var cart := Node2D.new()
	cart.name = "Cart"
	var cart_body := Sprite2D.new()
	cart_body.name = "Body"
	cart.add_child(cart_body)
	var cart_load := Sprite2D.new()
	cart_load.name = "Load"
	cart.add_child(cart_load)
	node.add_child(cart)
	var person := Node2D.new()
	person.name = "Person"
	node.add_child(person)
	var body := Sprite2D.new()
	body.name = "Body"
	person.add_child(body)
	var load := Sprite2D.new()
	load.name = "Load"
	person.add_child(load)
	_objects.add_child(node)
	return node


# --- Train, platform, village and bridge -----------------------------------------------------

func _build_train() -> void:
	_train = Node2D.new()
	_train.y_sort_enabled = true
	_objects.add_child(_train)
	_train_parts.clear()


## Draw at the same interpolated simulation time as the workers.
func _train_front() -> float:
	var front := sim.freight_front()
	if _previous_freight == RailTraffic.FREIGHT_HIDDEN_X or front == RailTraffic.FREIGHT_HIDDEN_X:
		return front
	return lerpf(_previous_freight, front, alpha)


func _branch_x() -> float:
	return lerpf(_previous_branch, sim.branch_x(), alpha)


func _sync_train() -> void:
	var wanted := 1 + sim.wagons + int(sim.flags.has("mail_charter"))
	while _train_parts.size() < wanted:
		var part := Node2D.new()
		var body := Sprite2D.new()
		body.name = "Body"
		part.add_child(body)
		var cargo := Node2D.new()
		cargo.name = "Cargo"
		part.add_child(cargo)
		_train.add_child(part)
		_train_parts.append(part)
	while _train_parts.size() > wanted:
		_train_parts.pop_back().queue_free()
	var front := _train_front()
	var visible_train := front > RailTraffic.FREIGHT_OUTSIDE_X - 1.0 and front < 90.0
	_train.visible = visible_train
	if not visible_train:
		return
	var facing := Iso.facing(0, view)
	var loaded := _cached_wagon_loads
	for index in _train_parts.size():
		var part: Node2D = _train_parts[index]
		var x := RailTraffic.freight_part_x(front, index)
		part.position = Iso.project(Vector2(x, RailTraffic.TRACK_Y), view)
		var model := "wagon"
		if index == 0:
			model = "valley_engine_4" if sim.locomotive_commissioned or sim.trial_service else "loco"
		elif index == sim.wagons + 1:
			model = "mail_van"
		elif index == sim.wagons and sim.flags.has("mineral_charter"):
			model = "mineral_hopper"
		if part.get_meta("model", "") != model or part.get_meta("facing", -1) != facing:
			Bank.apply(part.get_node("Body"), model, facing)
			part.set_meta("model", model)
			part.set_meta("facing", facing)
		var cargo: Node2D = part.get_node("Cargo")
		if index == 0:
			continue
		var load: Array = loaded[index - 1] if index - 1 < loaded.size() else []
		while cargo.get_child_count() < load.size():
			cargo.add_child(Sprite2D.new())
		for n in cargo.get_child_count():
			var sprite: Sprite2D = cargo.get_child(n)
			sprite.visible = n < load.size()
			if sprite.visible:
				Bank.apply(sprite, "carry_" + load[n], facing)
				var along := (n - (load.size() - 1) * 0.5) * 0.42
				var lift := 0.70 if model == "mineral_hopper" else 0.44
				sprite.position = Iso.project(Vector2(x + along, RailTraffic.TRACK_Y), view, lift) - part.position
	if sim.train_phase != Sim.Train.LOADING or _rng.randf() < 0.3:
		_smoke_from_loco(front)


## The goods stacked on each wagon, as a short list of item names to draw.
func _wagon_loads() -> Array:
	var loads := []
	for i in sim.wagons:
		loads.append([])
	var manifest: Array = []
	if sim.train_phase == Sim.Train.LEAVING:
		# Payment settles the order while the same freight is still visible on the train.
		manifest = sim.last_payout.get("lines", [])
	elif sim.train_phase == Sim.Train.LOADING:
		for contract: Dictionary in sim.data.contracts:
			var order: Sim.Order = sim.orders[contract["id"]]
			if order.loaded > 0 and contract.has("item"):
				manifest.append({"item": contract["item"], "qty": order.loaded})
	var slot := 0
	for line: Dictionary in manifest:
		var stacks := ceili(int(line["qty"]) / 8.0)
		for n in stacks:
			if slot >= sim.wagons * 3:
				break
			loads[slot % sim.wagons].append(line["item"])
			slot += 1
	return loads


func _smoke_from_loco(front: float) -> void:
	_smoke_clock -= get_process_delta_time() * speed
	if _smoke_clock > 0.0:
		return
	_smoke_clock = 0.12 if sim.train_phase != Sim.Train.LOADING else 0.5
	var stack := Vector2(RailTraffic.freight_part_x(front, 0) + 0.75, RailTraffic.TRACK_Y)
	_puffs.add(Iso.project(stack, view, 1.25), Color(0.93, 0.92, 0.88, 0.85), 5.0, Vector2(_rng.randf_range(-6, 6), -22), 2.2)


func _sync_platform() -> void:
	var used := {}
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.staged <= 0 or not contract.has("item"):
			continue
		var key := "stage:" + order.id
		used[key] = true
		_show_pile(key, contract["item"], order.staged, sim.stage_pos(order.id), Iso.facing(0, view), PLATFORM_LIFT)
	for key in _piles.keys():
		if key.begins_with("stage:") and not used.has(key):
			_drop_pile(key)


func _lot_state(index: int) -> String:
	if sim.lots_built[index]:
		return "built"
	for contract: Dictionary in sim.data.contracts:
		if int(contract.get("lot", -1)) != index:
			continue
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.active:
			return "site"
		if order.unlocked and not order.done:
			return "offered"
	return ""


func _sync_lots() -> void:
	for index in WorldGen.LOTS.size():
		var lot: Dictionary = WorldGen.LOTS[index]
		var state := _lot_state(index)
		var node: Node2D = _lot_nodes.get(index)
		if state == "":
			if node:
				node.queue_free()
				_lot_nodes.erase(index)
			continue
		var sprite_name: String = lot["sprite"] if state == "built" else ("site_%d" % lot["size"] if state == "site" else "stakes")
		var facing := Iso.facing(0, view)
		var centre: Vector2 = Vector2(lot["tile"]) + Vector2.ONE * lot["size"] * 0.5
		if node == null:
			node = Node2D.new()
			var body := Sprite2D.new()
			body.name = "Body"
			node.add_child(body)
			_objects.add_child(node)
			_lot_nodes[index] = node
			node.set_meta("key", "")
		var key := "%s/%d" % [sprite_name, facing]
		if node.get_meta("key") != key:
			node.set_meta("key", key)
			Bank.apply(node.get_node("Body"), sprite_name, facing)
			node.position = Iso.project(centre, view)
		node.get_node("Body").modulate = Color(1.12, 1.1, 1.04) if index == selected_lot else Color.WHITE
		if state == "site":
			for contract: Dictionary in sim.data.contracts:
				if int(contract.get("lot", -1)) == index and sim.orders[contract["id"]].site != 0:
					var site: Sim.Site = sim.sites.get(sim.orders[contract["id"]].site)
					if site:
						_site_piles("lot%d" % index, site, centre + Vector2(lot["size"] * 0.5 + 0.4, 0.3), facing)
		else:
			for n in 4:
				_drop_pile("lot%d:%d" % [index, n])


func _sync_projects() -> void:
	var current := {}
	for site: Sim.Site in sim.sites.values():
		if site.kind != "project":
			continue
		var key := "project%d" % site.id
		current[key] = site.needs.size()
		var contract: Dictionary = sim.data.contract_index[site.contract]
		var tile := Vector2(42.6, 34.6) if int(contract.get("chapter", 1)) == 1 else site.pos + Vector2(1.28, -0.24)
		_site_piles(key, site, tile, Iso.facing(0, view))
	for key in _last_project_piles:
		if not current.has(key):
			for i in _last_project_piles[key]:
				_drop_pile("%s:%d" % [key, i])
	_last_project_piles = current


func _sync_bridge() -> void:
	var stage := sim.bridge_stage
	if stage == _bridge_stage:
		return
	_bridge_stage = stage
	for node: Node2D in _bridge_nodes:
		node.get_parent().remove_child(node)
		node.queue_free()
	_bridge_nodes.clear()
	var facing := Iso.facing(0, view)
	var parts := [["bridge_s%d_back" % stage, Vector2.ZERO, _flat if stage >= 3 else _objects]]
	if stage >= 3:
		parts.append(["bridge_s%d_frontp" % stage, Vector2(0, 0.6), _objects])
		parts.append(["bridge_s%d_frontn" % stage, Vector2(0, -0.6), _objects])
	for part in parts:
		var anchor_tile: Vector2 = BRIDGE_CENTRE + part[1]
		var layer: Node2D = part[2]
		var node := Node2D.new()
		var body := Bank.make(part[0], facing)
		body.name = "Body"
		body.position = Iso.project(BRIDGE_CENTRE, view) - Iso.project(anchor_tile, view)
		node.add_child(body)
		node.position = Iso.project(anchor_tile, view)
		layer.add_child(node)
		# Keep the stone abutments below the land rails at both joints.
		if layer == _flat:
			layer.move_child(node, 0)
		_bridge_nodes.append(node)
	if sim.chapter_done and not _far_track_built:
		_far_track_built = true
		_ground_material.set_shader_parameter("terrain_map", _terrain_texture())
		for x in range(WorldGen.BRIDGE_X1 + 1, Sim.W):
			var tile := Vector2(x + 0.5, WorldGen.TRACK_Y + 0.5)
			var track := _add_prop("track", tile, 0, _flat)
			track.position = Iso.project(tile, view)
			Bank.apply(track.get_node("Body"), "track", facing)
		for prop in _props:
			if prop["name"] == "buffer_stop":
				prop["node"].visible = false


# --- Selection and effects -------------------------------------------------------------------

func select(facility_id: int, lot: int = -1) -> void:
	selected = facility_id
	selected_lot = lot
	_update_selection()


func _update_selection() -> void:
	if _selection == null:
		return
	var rect := Rect2()
	if selected != 0 and sim.facilities.has(selected):
		var facility: Sim.Facility = sim.facilities[selected]
		var size := sim.facility_size(facility)
		rect = Rect2(Vector2(facility.tile), Vector2(size, size))
	elif selected_lot >= 0:
		var lot: Dictionary = WorldGen.LOTS[selected_lot]
		rect = Rect2(Vector2(lot["tile"]), Vector2(lot["size"], lot["size"]))
	_selection.visible = rect.has_area()
	if _selection.visible:
		_selection.points = PackedVector2Array([
			Iso.project(rect.position, view), Iso.project(Vector2(rect.end.x, rect.position.y), view),
			Iso.project(rect.end, view), Iso.project(Vector2(rect.position.x, rect.end.y), view)])


## React to what the sim reported this frame.
func show_event(event: Dictionary) -> void:
	match event["type"]:
		"chop":
			_wood_chips(event["pos"])
		"tree_fall":
			_fell_tree(event["tile"])
		"hammer":
			_puffs.add(Iso.project(event["pos"] + Vector2(0, -0.35), view, 0.15), Color(0.78, 0.7, 0.56, 0.75), 3.5, Vector2(_rng.randf_range(-8, 8), -10), 0.6)
		"work":
			_work_effect(event)
		"built", "upgraded", "lot_built":
			_burst(event["pos"], Color("#F2BA72"))
			_refresh_clock = 0.0
		"bridge_stage":
			_burst(BRIDGE_CENTRE, Color("#F2BA72"))
		"placed", "demolished":
			_refresh_clock = 0.0


func _wood_chips(pos: Vector2) -> void:
	for n in 3:
		_puffs.add(Iso.project(pos, view, 0.45), Color(0.82, 0.66, 0.42, 1.0), 1.6,
			Vector2(_rng.randf_range(-26, 26), _rng.randf_range(-40, -18)), 0.5, 140.0)


func _fell_tree(tile_index: int) -> void:
	var node: Node2D = _trees.get(tile_index)
	if node == null:
		return
	var ghost := node.duplicate() as Node2D
	_objects.add_child(ghost)
	var direction := -1.0 if _hash(tile_index + int(sim.time)) < 0.5 else 1.0
	var tween := ghost.create_tween()
	tween.tween_property(ghost, "rotation", direction * 1.45, 0.75 / maxf(speed, 1.0)).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_property(ghost, "modulate:a", 0.0, 0.35 / maxf(speed, 1.0))
	tween.tween_callback(ghost.queue_free)
	_update_tree(tile_index)


func _work_effect(event: Dictionary) -> void:
	var kind: String = event["kind"]
	var pos: Vector2 = event["pos"]
	match kind:
		"sawmill", "workshop", "framing":
			_puffs.add(Iso.project(pos + Vector2(0, -0.4), view, 0.35), Color(0.86, 0.74, 0.52, 0.9), 2.2,
				Vector2(_rng.randf_range(-16, 16), -16), 0.6, 60.0)
		"kiln", "furnace", "forge", "rolling_mill", "glassworks", "boiler_shop":
			for i in 3:
				_puffs.add(Iso.project(pos, view, 0.41), Color("#eca463"), 1.6, Vector2(_rng.randf_range(-20, 20), -19), 0.38, 72.0)
		"flour_mill", "bakery", "weaving_shed":
			_puffs.add(Iso.project(pos, view, 0.42), Color(.91, .84, .66, .64), 3.4, Vector2(3, -8), .8)
		"quarry", "stoneyard", "mine":
			_puffs.add(Iso.project(pos + Vector2(0, -0.4), view, 0.3), Color(0.78, 0.78, 0.74, 0.8), 4.0,
				Vector2(_rng.randf_range(-10, 10), -9), 0.9)
	if kind in ["sawmill", "workshop", "quarry", "stoneyard", "framing"] and int(event.get("tier", 1)) >= 2 and _rng.randf() < 0.7:
		var facility: Sim.Facility = sim.facilities.get(event["facility"])
		if facility:
			var chimney := sim.facility_center(facility) + Iso.turn(Vector2(0.6, -0.6), facility.rot)
			_puffs.add(Iso.project(chimney, view, 2.0 if facility.tier == 2 else 2.4), Color(0.9, 0.9, 0.87, 0.7), 6.0,
				Vector2(_rng.randf_range(-5, 5), -18), 2.6)


func _burst(tile: Vector2, color: Color) -> void:
	var centre := Iso.project(tile, view, 0.6)
	for n in 14:
		var angle := n / 14.0 * TAU
		_puffs.add(centre, color, 3.0, Vector2(cos(angle), sin(angle) * 0.5) * 60.0 + Vector2(0, -30), 0.8, 80.0)


func _ambient(delta: float) -> void:
	if speed <= 0.0:
		return
	if _rng.randf() < delta * 3.0:
		_puffs.add(Iso.project(WorldGen.CAMPFIRE, view, 0.3), Color(0.86, 0.86, 0.84, 0.6), 3.0,
			Vector2(_rng.randf_range(-4, 4), -14), 2.0)
	for facility: Sim.Facility in sim.facilities.values():
		if not facility.built or facility.status != Sim.Status.WORKING or _rng.randf() >= delta * 1.6 * speed:
			continue
		var outlet: Vector3
		match facility.type:
			"furnace": outlet = Vector3(.66, -.49, 2.05)
			"kiln": outlet = Vector3(-.59, -.40, 1.36)
			"glassworks": outlet = Vector3(.72, -.43, 1.70)
			"forge": outlet = Vector3(.51, -.76, 2.07)
			"bakery": outlet = Vector3(.59, -.50, 1.70)
			"sawmill", "workshop", "quarry", "stoneyard", "framing", "forestry":
				if facility.tier < 2:
					continue
				outlet = Vector3(.6, -.6, 2.0 if facility.tier == 2 else 2.4)
			_: continue
		var chimney := sim.facility_center(facility) + Iso.turn(Vector2(outlet.x, outlet.y), facility.rot)
		_puffs.add(Iso.project(chimney, view, outlet.z), Color(.89, .88, .84, .58), 4.5,
			Vector2(_rng.randf_range(-5, 5), -16), 2.4)


## A floating note in the world, such as a payment.
func float_text(tile: Vector2, text: String, color: Color) -> void:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", 22)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color("#182B2B"))
	label.add_theme_constant_override("outline_size", 6)
	label.add_theme_font_override("font", preload("res://assets/fonts/BarlowCondensed-Bold.ttf"))
	label.position = Iso.project(tile, view, 1.4) - Vector2(60, 16)
	label.size = Vector2(120, 32)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.scale = Vector2.ONE / clampf(zoom, 0.6, 1.6)
	label.pivot_offset = label.size * 0.5
	annotations.add_child(label)
	var tween := label.create_tween()
	tween.tween_property(label, "position:y", label.position.y - 46.0, 1.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(label, "modulate:a", 0.0, 0.6).set_delay(1.2)
	tween.tween_callback(label.queue_free)
