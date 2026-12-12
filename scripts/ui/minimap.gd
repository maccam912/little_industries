extends Control
## A small top-down map of the valley in the current view's orientation.

const Sim = preload("res://scripts/sim/sim.gd")
const Iso = preload("res://scripts/game/iso.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")
const UI = preload("res://scripts/ui/ui.gd")

var game: Control
var _texture: ImageTexture
var _clock := 0.0


func _init(owner: Control) -> void:
	game = owner
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true


func _ready() -> void:
	_paint()


func _process(delta: float) -> void:
	_clock -= delta
	if _clock <= 0.0:
		_clock = 1.0
		_paint()
	queue_redraw()


func _paint() -> void:
	var sim: Sim = game.sim
	var image := Image.create_empty(Sim.W, Sim.H, false, Image.FORMAT_RGBA8)
	for y in Sim.H:
		for x in Sim.W:
			var i := y * Sim.W + x
			var color := Color("#8FA56B")
			match sim.terrain[i]:
				WorldGen.WATER: color = Color("#4F7C87")
				WorldGen.ROCK: color = Color("#8A8E88")
				WorldGen.TRACK: color = Color("#5E5A52")
				WorldGen.PLATFORM: color = Color("#A88E68")
			if sim.terrain[i] == WorldGen.GRASS:
				if sim.tree_growth[i] >= 0.5:
					color = Color("#3F6450")
				elif sim.wear[i] > 0.25:
					color = Color("#B49B72")
			if sim.occupancy[i] != 0:
				color = UI.BRASS
			image.set_pixel(x, y, color)
	for index in WorldGen.LOTS.size():
		if sim.lots_built[index]:
			var lot: Dictionary = WorldGen.LOTS[index]
			for dy in lot["size"]:
				for dx in lot["size"]:
					image.set_pixel(lot["tile"].x + dx, lot["tile"].y + dy, UI.CLAY)
	if _texture == null:
		_texture = ImageTexture.create_from_image(image)
	else:
		_texture.update(image)


func _map_transform() -> Transform2D:
	# Draw the valley as a diamond in the same orientation as the world view.
	var view: int = game.world.view
	# The diamond spans (W + H) * 2 units across and (W + H) units down.
	var scale_factor := minf(size.x / ((Sim.W + Sim.H) * 2.0), size.y / float(Sim.W + Sim.H)) * 0.96
	var centre := size * 0.5
	var x_axis := Iso.project(Iso.CENTRE + Vector2(1, 0), view) - Iso.project(Iso.CENTRE, view)
	var y_axis := Iso.project(Iso.CENTRE + Vector2(0, 1), view) - Iso.project(Iso.CENTRE, view)
	x_axis = x_axis / Iso.HALF_H * scale_factor
	y_axis = y_axis / Iso.HALF_H * scale_factor
	var origin := centre - x_axis * Sim.W * 0.5 - y_axis * Sim.H * 0.5
	return Transform2D(x_axis, y_axis, origin)


func _draw() -> void:
	draw_style_box(UI.box(UI.ENAMEL_DARK, 10, 0.0), Rect2(Vector2.ZERO, size))
	if _texture == null:
		return
	draw_set_transform_matrix(_map_transform())
	draw_texture_rect(_texture, Rect2(0, 0, Sim.W, Sim.H), false)
	var sim: Sim = game.sim
	for worker: Sim.Worker in sim.workers:
		draw_rect(Rect2(worker.pos - Vector2(0.6, 0.6), Vector2(1.2, 1.2)), UI.PAPER)
	var world: Node2D = game.world
	var area: Rect2 = world.viewport_rect
	var corners := [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y)]
	var outline := PackedVector2Array()
	for corner in corners:
		outline.append(world.screen_to_tile(corner))
	outline.append(outline[0])
	draw_polyline(outline, UI.BRASS, 0.6, true)
	draw_set_transform_matrix(Transform2D.IDENTITY)


func _gui_input(event: InputEvent) -> void:
	var pressed: bool = (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT) or \
		(event is InputEventScreenTouch and event.pressed)
	if pressed:
		var tile: Vector2 = _map_transform().affine_inverse() * event.position
		if Rect2(0, 0, Sim.W, Sim.H).has_point(tile):
			game.world.look_at_tile(tile)
			game.audio.ui("tap")
		accept_event()
