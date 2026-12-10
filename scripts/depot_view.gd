extends Control

const FOOTPRINT := Vector2(10, 8)
const VIEWS := ["Northeast", "Southeast", "Southwest", "Northwest"]

var facing := 0:
	set(value):
		facing = posmod(value, VIEWS.size())
		queue_redraw()

var _half_tile := Vector2.ZERO


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	var scale_factor := minf(size.x / 21.0, size.y / 15.0)
	if scale_factor <= 0.0:
		return
	_half_tile = Vector2(scale_factor, scale_factor * 0.5)

	var surface := PackedVector2Array([
		_project(Vector2.ZERO),
		_project(Vector2(FOOTPRINT.x, 0)),
		_project(FOOTPRINT),
		_project(Vector2(0, FOOTPRINT.y)),
	])
	var thickness := Vector2(0, _half_tile.y * 0.55)
	for i in surface.size():
		var start := surface[i]
		var end := surface[(i + 1) % surface.size()]
		var wall_color := Color("#345348") if end.x > start.x else Color("#3E6256")
		draw_colored_polygon(PackedVector2Array([start, end, end + thickness, start + thickness]), wall_color)
	draw_colored_polygon(surface, Color("#537869"))

	var grid_color := Color("#698C7D")
	for x in range(1, int(FOOTPRINT.x)):
		draw_line(_project(Vector2(x, 0)), _project(Vector2(x, FOOTPRINT.y)), grid_color, 1.0, true)
	for y in range(1, int(FOOTPRINT.y)):
		draw_line(_project(Vector2(0, y)), _project(Vector2(FOOTPRINT.x, y)), grid_color, 1.0, true)

	# Keep the survey marker in world space so it moves with each view.
	var marker := _project(Vector2(1.5, 1.5))
	draw_circle(marker, 4.0, Color("#F2BA72"), true, -1.0, true)


func _project(tile: Vector2) -> Vector2:
	var offset := tile - FOOTPRINT * 0.5
	match facing:
		1: offset = Vector2(-offset.y, offset.x)
		2: offset = -offset
		3: offset = Vector2(offset.y, -offset.x)
	return size * 0.5 + Vector2(offset.x - offset.y, offset.x + offset.y) * _half_tile
