extends Node2D
## Both passing loops join the existing main line. Projection is shared with the
## shuttle so wheels remain on the rail at each camera heading.
const Iso = preload("res://scripts/game/iso.gd")
const RailTraffic = preload("res://scripts/sim/rail_traffic.gd")

var view := 0
var east := 56.0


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
			var at := RailTraffic.branch_point(x, east)
			var along := (RailTraffic.branch_point(x + 0.04, east) - at).normalized()
			var cross := Vector2(-along.y, along.x)
			if i % 2 == 0:
				draw_line(Iso.project(at - cross * 0.40, view, 0.055), Iso.project(at + cross * 0.40, view, 0.055), Color("#684e39"), 3.2, true)
			left.append(Iso.project(at - cross * 0.30, view, 0.11))
			right.append(Iso.project(at + cross * 0.30, view, 0.11))
		for rail in [left, right]:
			draw_polyline(rail, Color("#454f50"), 2.1, true)
			draw_polyline(rail, Color("#abbaaf"), 1.0, true)
