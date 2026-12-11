extends RefCounted
## Local steering for walkers sharing the simulation's tile paths.

const BUCKET_SIZE := 1.5
const NEIGHBOR_DISTANCE_SQUARED := BUCKET_SIZE * BUCKET_SIZE
const PERSONAL_SPACE := 0.48
const CART_SPACE := 0.09
const SHARED_GOAL_DISTANCE_SQUARED := 0.16
const STEERING_ANGLES := [PI / 6.0, -PI / 6.0, PI / 3.0, -PI / 3.0]

var _buckets: Dictionary[Vector2i, Array] = {}
var _worker_cells: Dictionary[int, Vector2i] = {}


func rebuild(workers: Array) -> void:
	_buckets.clear()
	_worker_cells.clear()
	for worker: Object in workers:
		update(worker)


func update(worker: Object) -> void:
	var cell := _bucket_at(worker.pos)
	if _worker_cells.has(worker.id):
		var previous: Vector2i = _worker_cells[worker.id]
		if previous == cell:
			return
		_buckets[previous].erase(worker)
	if not _buckets.has(cell):
		_buckets[cell] = []
	_buckets[cell].append(worker)
	_worker_cells[worker.id] = cell


func walk_step(worker: Object, target: Vector2, step: float, grid: AStarGrid2D,
		can_step: Callable = Callable()) -> Vector2:
	var start: Vector2 = worker.pos
	var direct := start.move_toward(target, step)
	var start_tile := Vector2i(start.floor())
	# The path may start in a building that was placed after the worker set out.
	# In that case _go() already points the worker at the nearest clear tile.
	if not grid.is_in_boundsv(start_tile) or grid.is_point_solid(start_tile):
		return direct if not can_step.is_valid() or can_step.call(direct) else start
	var direct_open := _step_allowed(start_tile, direct, grid, can_step)
	if direct == start:
		return start
	var final_waypoint: bool = worker.path_i == worker.path.size() - 1 and target == worker.path[worker.path_i]
	# Finish a clear arrival in one step. Steering away from workers beside the goal
	# can otherwise turn the last step into a series of ever smaller sidesteps.
	if final_waypoint and direct_open and direct == target:
		return direct
	var neighbors: Array[Object] = []
	var cell := _bucket_at(start)
	var final_approach := final_waypoint and start.distance_squared_to(target) <= SHARED_GOAL_DISTANCE_SQUARED
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 1, cell.x + 2):
			var bucket_cell := Vector2i(x, y)
			if not _buckets.has(bucket_cell):
				continue
			for peer: Object in _buckets[bucket_cell]:
				if peer == worker or start.distance_squared_to(peer.pos) > NEIGHBOR_DISTANCE_SQUARED:
					continue
				# Loading, work and access points can serve multiple workers at once.
				if final_approach and target.distance_squared_to(peer.pos) <= SHARED_GOAL_DISTANCE_SQUARED:
					continue
				neighbors.append(peer)
	var direct_pressure := _pressure(worker, direct - start, step, neighbors)
	if direct_open and is_zero_approx(direct_pressure):
		return direct
	var best := direct if direct_open else start
	var best_cost := direct.distance_to(target) + direct_pressure if direct_open else INF
	var to_target := target - start
	var distance := to_target.length()
	var direction := to_target / distance
	# Both walkers prefer their own right when the alternatives are equally clear.
	for angle: float in STEERING_ANGLES:
		var movement := direction.rotated(angle) * minf(step, distance * cos(angle))
		var point := start + movement
		if not _step_allowed(start_tile, point, grid, can_step):
			continue
		var cost := point.distance_to(target) + _pressure(worker, movement, step, neighbors)
		if cost < best_cost - 0.0001:
			best = point
			best_cost = cost
	return best


func _bucket_at(position: Vector2) -> Vector2i:
	return Vector2i((position / BUCKET_SIZE).floor())


func _step_allowed(from: Vector2i, point: Vector2, grid: AStarGrid2D, can_step: Callable) -> bool:
	var to := Vector2i(point.floor())
	if not grid.is_in_boundsv(to) or grid.is_point_solid(to):
		return false
	if to.x != from.x and to.y != from.y:
		if grid.is_point_solid(Vector2i(to.x, from.y)) or grid.is_point_solid(Vector2i(from.x, to.y)):
			return false
	return not can_step.is_valid() or can_step.call(point)


func _pressure(worker: Object, movement: Vector2, step: float, neighbors: Array[Object]) -> float:
	var total := 0.0
	var own_cart: bool = worker.anim == "push"
	for peer: Object in neighbors:
		var offset: Vector2 = peer.pos - worker.pos
		var peer_move := Vector2.ZERO
		if peer.path_i < peer.path.size() and peer.anim != "idle":
			var gap: Vector2 = peer.path[peer.path_i] - peer.pos
			peer_move = gap.limit_length(step)
		var space := PERSONAL_SPACE
		if own_cart:
			space += CART_SPACE
			offset -= movement.normalized() * 0.22
		if peer.anim == "push":
			space += CART_SPACE
			offset += peer.dir * 0.22
		var relative_move := peer_move - movement
		# Look ahead a few ticks. If already squeezed together, favor steps that clear space.
		var earliest := 0.75 if offset.length_squared() < space * space else 0.0
		var closest := clampf(-offset.dot(relative_move) / maxf(relative_move.length_squared(), 0.0001),
			earliest, 3.0)
		var overlap := maxf(space - (offset + relative_move * closest).length(), 0.0)
		total += overlap * (0.7 + 4.0 * overlap)
	return total
