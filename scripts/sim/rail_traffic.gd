extends RefCounted
## World-space geometry shared by railway reservations and the rendered rolling stock.

const WorldGen = preload("res://scripts/sim/world_gen.gd")

const TRACK_Y := WorldGen.TRACK_Y + 0.5
const FREIGHT_OUTSIDE_X := -14.0
const FREIGHT_EXIT_X := 80.0
const FREIGHT_HIDDEN_X := -100.0
const LOCO_LENGTH := 2.55
const WAGON_PITCH := 2.05
const FREIGHT_STOP_X := WorldGen.PLATFORM_RECT.end.x + 0.1 + LOCO_LENGTH * 0.5
const BRANCH_DEPOT_X := 28.0
const BRANCH_WAGON_OFFSET := 1.91
const BRANCH_DEPARTURE := 10.0
const BRANCH_ARRIVAL := 31.0
const BRANCH_RETURN := 45.0
const BRANCH_HOME := 66.0


static func freight_arrival_x(progress: float) -> float:
	var approach := 1.0 - pow(1.0 - clampf(progress, 0.0, 1.0), 2.4)
	return lerpf(FREIGHT_OUTSIDE_X, FREIGHT_STOP_X, approach)


static func freight_departure_x(progress: float, bridge_open: bool) -> float:
	var departure := clampf(progress, 0.0, 1.0)
	var exit := FREIGHT_EXIT_X if bridge_open else FREIGHT_OUTSIDE_X
	return lerpf(FREIGHT_STOP_X, exit, departure * departure)


static func freight_part_x(front: float, index: int) -> float:
	if index == 0:
		return front - LOCO_LENGTH * 0.5
	return front - LOCO_LENGTH - 0.15 - (index - 0.5) * WAGON_PITCH


## Longitudinal edges including buffers and the optional mail van when it is counted.
static func freight_ends(front: float, wagon_count: int) -> Vector2:
	var rear := front - 2.85 if wagon_count == 0 else freight_part_x(front, wagon_count) - 0.95
	return Vector2(rear, front + 0.11)


static func freight_footprint(from_front: float, to_front: float, wagon_count: int) -> Rect2:
	var rear := freight_ends(minf(from_front, to_front), wagon_count).x
	var front := freight_ends(maxf(from_front, to_front), wagon_count).y
	return Rect2(rear, TRACK_Y - 0.44, front - rear, 0.88)


static func branch_engine_x(clock: float, siding_x: float) -> float:
	if clock < BRANCH_ARRIVAL:
		return lerpf(BRANCH_DEPOT_X, siding_x, smoothstep(BRANCH_DEPARTURE, BRANCH_ARRIVAL, clock))
	return lerpf(siding_x, BRANCH_DEPOT_X, smoothstep(BRANCH_RETURN, BRANCH_HOME, clock))


static func branch_point(x: float, siding_x: float) -> Vector2:
	var depot := smoothstep(23.0, 25.0, x) * (1.0 - smoothstep(31.0, 34.0, x))
	var mine := smoothstep(siding_x - 5.0, siding_x - 2.0, x) * (1.0 - smoothstep(siding_x + 1.0, siding_x + 3.0, x))
	return Vector2(x, TRACK_Y + 0.94 * maxf(depot, mine))


## The 2D sprites stay aligned with the map axis through the curved passing loops.
static func branch_footprint(from_engine: float, to_engine: float, siding_x: float, wagon: bool) -> Rect2:
	var offset := BRANCH_WAGON_OFFSET if wagon else 0.0
	var from_x := minf(from_engine, to_engine) - offset
	var to_x := maxf(from_engine, to_engine) - offset
	var half_length := 0.95 if wagon else 0.82
	var from_y := branch_point(from_x, siding_x).y
	var to_y := branch_point(to_x, siding_x).y
	var min_y := minf(from_y, to_y)
	var max_y := maxf(from_y, to_y)
	# Any extrema between the two poses occur where a passing loop levels out.
	if (from_x <= 31.0 and to_x >= 25.0) or (from_x <= siding_x + 1.0 and to_x >= siding_x - 2.0):
		max_y = TRACK_Y + 0.94
	if from_x <= 34.0 and to_x >= 34.0:
		min_y = TRACK_Y
	return Rect2(from_x - half_length, min_y - 0.40, to_x - from_x + 2.0 * half_length, max_y - min_y + 0.80)
