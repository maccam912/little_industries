extends Node2D
## Both passing loops join the existing main line. Projection is shared with the
## shuttle so wheels remain on the rail at each camera heading.
const Iso = preload("res://scripts/game/iso.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")

var view := 0
var east := 56.0


static func offset_at(x: float, siding_x: float) -> float:
	var depot_loop := smoothstep(23.0, 25.0, x) * (1.0 - smoothstep(31.0, 34.0, x))
	var mine_loop := smoothstep(siding_x - 5.0, siding_x - 2.0, x) * (1.0 - smoothstep(siding_x + 1.0, siding_x + 3.0, x))
	return 0.94 * maxf(depot_loop, mine_loop)


static func position_at(x: float, siding_x: float) -> Vector2:
	return Vector2(x, WorldGen.TRACK_Y + 0.5 + offset_at(x, siding_x))


func reproject(heading: int, siding_x: float) -> void:
	view = heading
	east = siding_x
	queue_redraw()


func _draw() -> void:
	for ends: Vector2 in [Vector2(23.0, 34.0), Vector2(east - 5.0, east + 3.0)]:
		var left := PackedVector2Array()
		var right := PackedVector2Array()
		var count := ceili((ends.y - ends.x) * 5.0)
		for i in range(count + 1):
			var x := lerpf(ends.x, ends.y, float(i) / count)
			var at := position_at(x, east)
			var along := (position_at(x + 0.04, east) - at).normalized()
			var cross := Vector2(-along.y, along.x)
			if i % 2 == 0:
				draw_line(Iso.project(at - cross * 0.40, view, 0.055), Iso.project(at + cross * 0.40, view, 0.055), Color("#684e39"), 3.2, true)
			left.append(Iso.project(at - cross * 0.30, view, 0.11))
			right.append(Iso.project(at + cross * 0.30, view, 0.11))
		for rail in [left, right]:
			draw_polyline(rail, Color("#454f50"), 2.1, true)
			draw_polyline(rail, Color("#abbaaf"), 1.0, true)
