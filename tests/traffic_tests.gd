extends SceneTree
## Exercise pedestrian routes against moving and parked railway traffic.

const Sim = preload("res://scripts/sim/sim.gd")
const RailTraffic = preload("res://scripts/sim/rail_traffic.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")
const TRACK_CENTER := WorldGen.TRACK_Y + 0.5

var failures := 0


func _initialize() -> void:
	_bridge_head_on()
	_shared_destination()
	_sawmill_delivery()
	_bridge_departure()
	_branch_bridge(true)
	_branch_bridge(false)
	_restore_workers_on_bridge(6.8)
	_restore_workers_on_bridge(7.4)
	_freight_approach()
	_parked_freight()
	_passing_loop_refuge()
	if failures == 0:
		print("Traffic checks passed: pedestrian passing, bridge clearance, and freight loading.")
	quit(1 if failures else 0)


func _depot(bridge_open: bool = false) -> Sim:
	var sim := Sim.new()
	sim.new_game()
	sim.workers.clear()
	sim._workers_by_id.clear()
	if bridge_open:
		sim.chapter_done = true
		sim.bridge_stage = 4
		sim._open_bridge()
	return sim


func _walk(sim: Sim, from: Vector2, to: Vector2) -> Sim.Worker:
	var worker := sim._spawn_worker(from)
	worker.think = 1000.0
	sim._go(worker, to)
	return worker


func _finished(worker: Sim.Worker, destination: Vector2) -> bool:
	return worker.path_i >= worker.path.size() and worker.pos.distance_to(destination) < 0.56


func _on_bridge(worker: Sim.Worker) -> bool:
	var tile := Vector2i(worker.pos.floor())
	return tile.y == WorldGen.TRACK_Y and tile.x >= WorldGen.BRIDGE_X0 and tile.x <= WorldGen.BRIDGE_X1


func _bridge_head_on() -> void:
	var sim := _depot(true)
	var west := Vector2(44.5, TRACK_CENTER)
	var east := Vector2(52.5, TRACK_CENTER)
	var eastbound := _walk(sim, west, east)
	var westbound := _walk(sim, east, west)
	var closest := INF
	var used_walkable_ground := true
	for tick in 120:
		sim.tick()
		closest = minf(closest, eastbound.pos.distance_to(westbound.pos))
		for worker: Sim.Worker in sim.workers:
			var tile := Vector2i(worker.pos.floor())
			used_walkable_ground = used_walkable_ground and not sim._astar.is_point_solid(tile)
	_expect(closest > 0.20, "Opposing pedestrians make space for each other on the bridge.")
	_expect(used_walkable_ground, "Passing pedestrians stay on walkable tiles.")
	_expect(_finished(eastbound, east) and _finished(westbound, west), "Both pedestrians finish their crossing.")


func _shared_destination() -> void:
	var sim := _depot()
	var destination := Vector2(17.5, 25.5)
	var first := _walk(sim, destination, destination)
	var second := _walk(sim, Vector2(20.5, 25.5), destination)
	var third := _walk(sim, Vector2(17.5, 28.5), destination)
	for tick in 100:
		sim.tick()
	_expect(_finished(first, destination) and _finished(second, destination) and _finished(third, destination),
		"An occupied destination still accepts arriving workers.")


func _sawmill_delivery() -> void:
	var sim := _depot()
	var mill := sim._add_facility("sawmill", Vector2i(21, 26), 0)
	mill.built = true
	mill.enabled = ["boards"]
	var operator := sim._spawn_worker(sim.spot_pos(mill, 0))
	operator.think = 1000.0
	var target := sim.access_pos(mill)
	var hauler := _walk(sim, target + Vector2(0.45, 0.02), target)
	hauler.carry_item = "logs"
	hauler.carry_qty = 2
	hauler.job = {"kind": "haul", "phase": 1, "src": ["store", 0], "dst": ["in", mill.id], "item": "logs", "qty": 2}
	mill.incoming["logs"] = 2
	for tick in 16:
		sim.tick()
	_expect(hauler.job.is_empty() and mill.inbuf.get("logs", 0) == 2,
		"A cart delivers promptly with the sawyer standing beside the drop-off.")


func _bridge_departure() -> void:
	var sim := _depot(true)
	sim.train_day = sim.day
	sim.day_time = Sim.TRAIN_ARRIVES + Sim.TRAIN_APPROACH + Sim.TRAIN_DWELL + 5.6
	sim._depart()
	sim.train_t = 5.6
	sim.wagons = Sim.MAX_WAGONS
	sim.flags["mail_charter"] = true
	var west := Vector2(44.5, TRACK_CENTER)
	var east := Vector2(52.5, TRACK_CENTER)
	var eastbound := _walk(sim, west, east)
	var westbound := _walk(sim, east, west)
	var banks_clear := true
	for tick in 40:
		sim.tick()
		banks_clear = banks_clear and not _on_bridge(eastbound) and not _on_bridge(westbound)
	_expect(banks_clear and sim.train_t > 9.5,
		"Both banks hold from before the departure reaches the bridge through the engine passing it.")
	_finish_crossing(sim, eastbound, westbound, east, west, "Departing freight")


func _branch_bridge(outbound: bool) -> void:
	var sim := _depot(true)
	sim.flags["siding"] = true
	sim.day_time = 21.0 if outbound else 47.0
	sim.branch_leg = 1 if outbound else 2
	var west := Vector2(44.5, TRACK_CENTER)
	var east := Vector2(52.5, TRACK_CENTER)
	var eastbound := _walk(sim, west, east)
	var westbound := _walk(sim, east, west)
	var banks_clear := true
	for tick in 10:
		sim.tick()
		banks_clear = banks_clear and not _on_bridge(eastbound) and not _on_bridge(westbound)
	var service := "Outbound branch train" if outbound else "Returning branch train"
	_expect(banks_clear, service + " gets advance notice at both bridge entrances.")
	_finish_crossing(sim, eastbound, westbound, east, west, service)


func _finish_crossing(sim: Sim, eastbound: Sim.Worker, westbound: Sim.Worker, east: Vector2,
		west: Vector2, service: String) -> void:
	var train_cleared_people := true
	for tick in 240:
		sim.tick()
		train_cleared_people = train_cleared_people and _clear_of_trains(sim, eastbound) and _clear_of_trains(sim, westbound)
		if _finished(eastbound, east) and _finished(westbound, west):
			break
	_expect(train_cleared_people, service + " clears both pedestrians.")
	_expect(_finished(eastbound, east) and _finished(westbound, west), service + " lets both crossings resume.")


func _restore_workers_on_bridge(departure_time: float) -> void:
	var sim := _depot(true)
	sim.train_day = sim.day
	sim.day_time = Sim.TRAIN_ARRIVES + Sim.TRAIN_APPROACH + Sim.TRAIN_DWELL + departure_time
	sim._depart()
	sim.train_t = departure_time
	var east := Vector2(54.5, TRACK_CENTER - 1.0)
	var west := Vector2(43.5, TRACK_CENTER - 1.0)
	_walk(sim, Vector2(48.1, TRACK_CENTER), east)
	_walk(sim, Vector2(50.5, TRACK_CENTER), west)
	var legacy := sim.save_state()
	legacy.erase("freight_eastbound")
	legacy.erase("branch_delay")
	var restored := Sim.new()
	_expect(restored.load_state(legacy) and restored.freight_eastbound,
		"An older save restores an eastbound freight with pedestrians already on the bridge.")
	var eastbound: Sim.Worker = restored.workers[0]
	var westbound: Sim.Worker = restored.workers[1]
	var train_cleared_workers := true
	var freight_waited := false
	for tick in 240:
		var previous_t := restored.train_t
		restored.tick()
		train_cleared_workers = train_cleared_workers and _clear_of_trains(restored, eastbound) and _clear_of_trains(restored, westbound)
		if restored.train_phase == Sim.Train.LEAVING and is_equal_approx(previous_t, restored.train_t):
			freight_waited = true
	_expect(train_cleared_workers and freight_waited and restored.train_phase == Sim.Train.AWAY,
		"The freight waits for a restored crossing and then completes its run.")
	_expect(_finished(eastbound, east) and _finished(westbound, west), "Restored pedestrians clear the bridge in both directions.")


func _freight_approach() -> void:
	var sim := _depot()
	sim.train_day = sim.day
	sim.day_time = Sim.TRAIN_ARRIVES + 2.7
	sim.train_phase = Sim.Train.ARRIVING
	sim.train_t = 2.7
	var target := Vector2(13.5, TRACK_CENTER + 2.0)
	var worker := _walk(sim, Vector2(13.5, TRACK_CENTER - 2.0), target)
	var train_cleared_worker := true
	for tick in 180:
		sim.tick()
		train_cleared_worker = train_cleared_worker and _clear_of_trains(sim, worker)
	_expect(train_cleared_worker and _finished(worker, target) and sim.train_phase == Sim.Train.LOADING,
		"A pedestrian crosses the approach track without passing through the freight.")


func _parked_freight() -> void:
	var sim := _depot()
	sim.train_day = sim.day
	sim.day_time = Sim.TRAIN_ARRIVES + Sim.TRAIN_APPROACH
	sim.train_phase = Sim.Train.LOADING
	var order: Sim.Order = sim.orders["s_logs"]
	order.staged = 4
	var loader := sim._spawn_worker(sim.stage_pos(order.id))
	sim._start_job(loader, {"kind": "haul", "phase": 0, "src": ["stage", order.id],
		"dst": ["train", order.id], "item": "logs", "qty": 4, "hurry": true})
	var target := Vector2(30.5, TRACK_CENTER + 2.0)
	var pedestrian := _walk(sim, Vector2(30.5, TRACK_CENTER - 2.0), target)
	var clear := true
	for tick in 150:
		sim.tick()
		clear = clear and _clear_of_trains(sim, loader) and _clear_of_trains(sim, pedestrian)
	_expect(clear and order.loaded == 4, "Loaders can reach parked freight while both workers clear its footprint.")
	_expect(_finished(pedestrian, target) and sim.train_phase == Sim.Train.LOADING,
		"A pedestrian routes around parked freight without waiting for departure.")


func _passing_loop_refuge() -> void:
	var sim := _depot(true)
	sim.flags["siding"] = true
	sim.train_day = sim.day
	sim.day_time = Sim.TRAIN_ARRIVES + Sim.TRAIN_APPROACH + 2.0
	sim.train_phase = Sim.Train.LOADING
	sim.train_t = 2.0
	# A delayed shuttle arrives beside the parked freight and a building wall.
	sim.branch_leg = 2
	sim.branch_delay = sim.day_time - 59.6
	sim._set_rect_solid(Rect2i(31, WorldGen.TRACK_Y + 2, 4, 1), true)
	var start := Vector2(32.04, WorldGen.TRACK_Y + 1.56)
	var worker := sim._spawn_worker(start)
	worker.think = 1000.0
	var clear := true
	for tick in 160:
		sim.tick()
		clear = clear and _clear_of_trains(sim, worker) and not sim._astar.is_point_solid(Vector2i(worker.pos.floor()))
	_expect(clear and worker.pos.distance_to(start) > 0.3 and sim.branch_leg == 3 and sim.train_phase == Sim.Train.LOADING,
		"A worker alongside the depot loop steps away from the returning shuttle between parked freight and a wall.")


func _clear_of_trains(sim: Sim, worker: Sim.Worker) -> bool:
	if sim.train_phase != Sim.Train.AWAY:
		var front := sim.freight_front()
		var wagons := sim.wagons + int(sim.flags.has("mail_charter"))
		if RailTraffic.freight_footprint(front, front, wagons).has_point(worker.pos):
			return false
	if sim.flags.has("siding"):
		var engine := sim.branch_x()
		var siding := sim.regional_site(2).x
		if RailTraffic.branch_footprint(engine, engine, siding, false).has_point(worker.pos):
			return false
		if RailTraffic.branch_footprint(engine, engine, siding, true).has_point(worker.pos):
			return false
	return true


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
