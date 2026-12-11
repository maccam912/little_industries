extends RefCounted
## The economic simulation: terrain, facilities, workers, logistics, orders and the freight train.
## It has no scene or rendering dependencies. Advance it with tick() and read its state to draw it.

const GameData = preload("res://scripts/sim/game_data.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")

const DT := 0.1
const SAVE_VERSION := 2
const W := WorldGen.W
const H := WorldGen.H

const DAY_LENGTH := 180.0
const TRAIN_ARRIVES := 92.0
const TRAIN_APPROACH := 12.0
const TRAIN_DWELL := 58.0
const TRAIN_LEAVE := 14.0
const WAGON_CAPACITY := 40
const MAX_WAGONS := 5
const START_MONEY := 450
const START_WORKERS := 6
const START_HOUSING := 9
const MAX_TARGET := 200
const TREE_REGROW := 300.0
const STAT_SLOT := 10.0
const STAT_SLOTS := 12
const FULL_ORDER_BONUS := 1.15

enum Status { BUILDING, WORKING, WAIT_INPUT, OUTPUT_FULL, NO_STAFF, TARGET_MET, NO_RESOURCE, PAUSED, UPGRADING, STAFF_AWAY }
enum Train { AWAY, ARRIVING, LOADING, LEAVING }
## Seconds of each kind kept per facility: working, waiting for input, output full, short of staff, idle.
enum Stat { WORK, INPUT, OUTPUT, STAFF, IDLE }

const WORKER_NAMES := ["Ada", "Bram", "Cora", "Dag", "Elsie", "Finn", "Greta", "Hale", "Ines", "Jory", "Kit", "Lotte",
	"Milo", "Nell", "Odd", "Pia", "Quin", "Rhea", "Stig", "Tove", "Ulla", "Vern", "Wren", "Yann"]


class Facility:
	var id := 0
	var type := ""
	var tile := Vector2i.ZERO
	var rot := 0
	var tier := 1
	var built := false
	var staff_target := 0
	var staff := []
	var enabled := []
	var recipe := ""
	var last_completed_recipe := ""
	var progress := 0.0
	var inbuf := {}
	var incoming := {}
	var outbuf := {}
	var reserved := {}
	var priority := 1
	var paused := false
	var status := 0
	var wait_item := ""
	var blocked_for := 0.0
	var site := 0
	var produced := 0
	var times := []
	var made := []
	var trip := 6.0
	var starved := false


class Worker:
	var id := 0
	var name := ""
	var pos := Vector2.ZERO
	var home := 0
	var job := {}
	var path := PackedVector2Array()
	var path_i := 0
	var timer := 0.0
	var carry_item := ""
	var carry_qty := 0
	var anim := "idle"
	var dir := Vector2(0, 1)
	var think := 0.0
	var at_post := false
	var hurry := false


class Site:
	var id := 0
	var kind := ""
	var ref := 0
	var contract := ""
	var pos := Vector2.ZERO
	var needs := {}
	var delivered := {}
	var incoming := {}
	var labor := 0.0
	var labor_done := 0.0


class Order:
	var id := ""
	var unlocked := false
	var active := false
	var done := false
	var staged := 0
	var incoming := 0
	var reserved := 0
	var loaded := 0
	var progress := 0
	var filled := 0
	var site := 0
	var fresh := false


var data: GameData
var seed_value := 0
var time := 0.0
var day := 1
var day_time := 0.0
var money := 0
var housing := START_HOUSING
var wagons := 2
var train_phase := Train.AWAY
var train_t := 0.0
var train_day := 0
var bridge_stage := 0
var chapter_done := false
var goal_index := 0
var flags := {}
var lots_built := []
var stock := {}
var stock_reserved := {}
var store_incoming := {}
var targets := {}
var facilities := {}
var workers := []
var sites := {}
var orders := {}
var next_id := 1
var warehouse_id := 0

var terrain := PackedByteArray()
var reserved := PackedByteArray()
var tree_growth := PackedFloat32Array()
var tree_kind := PackedByteArray()
var tree_taken := {}
var solid := PackedByteArray()
var occupancy := PackedInt32Array()
var wear := PackedFloat32Array()

var produced_total := {}
var delivered_total := {}
var made_ring := {}
var used_ring := {}
var full_orders := 0
var earned_total := 0
var last_payout := {}
var stat_slot := 0
var stat_clock := 0.0

## Drained by the presentation each frame. Each entry is a Dictionary with a "type".
var events := []

var _astar := AStarGrid2D.new()
var _available := {}
var _demand := {}
var _requests_cache := []
var _requests_valid := false
var _second := 0.0
var _rng := RandomNumberGenerator.new()


# --- Setup ---------------------------------------------------------------------------------

func _init() -> void:
	data = GameData.new()


func new_game(new_seed: int = 7) -> void:
	seed_value = new_seed
	_rng.seed = new_seed * 977 + 13
	_load_world()
	money = START_MONEY
	for item in data.items:
		stock[item] = 0
		targets[item] = int(data.items[item]["target"])
	for contract: Dictionary in data.contracts:
		var order := Order.new()
		order.id = contract["id"]
		orders[order.id] = order
	lots_built = []
	for i in WorldGen.LOTS.size():
		lots_built.append(i == 0)
	_block_static()
	var store := _add_facility("warehouse", WorldGen.WAREHOUSE_TILE, 0)
	store.built = true
	warehouse_id = store.id
	for i in START_WORKERS:
		_spawn_worker(WorldGen.CAMPFIRE + Vector2(cos(i * 1.3), sin(i * 1.3)) * 0.9)
	_refresh_unlocks()
	for order: Order in orders.values():
		order.fresh = false


func _load_world() -> void:
	var world := WorldGen.generate(seed_value)
	terrain = world["terrain"]
	reserved = world["reserved"]
	tree_growth = world["tree_growth"]
	tree_kind = world["tree_kind"]
	solid = PackedByteArray()
	solid.resize(W * H)
	occupancy = PackedInt32Array()
	occupancy.resize(W * H)
	wear = PackedFloat32Array()
	wear.resize(W * H)
	_astar = AStarGrid2D.new()
	_astar.region = Rect2i(0, 0, W, H)
	_astar.cell_size = Vector2.ONE
	_astar.offset = Vector2(0.5, 0.5)
	_astar.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_astar.default_compute_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.default_estimate_heuristic = AStarGrid2D.HEURISTIC_OCTILE
	_astar.update()
	for y in H:
		for x in W:
			var kind := terrain[y * W + x]
			if kind == WorldGen.WATER or kind == WorldGen.ROCK:
				_astar.set_point_solid(Vector2i(x, y), true)


func _block_static() -> void:
	_set_rect_solid(Rect2i(WorldGen.STATION_TILE, Vector2i(2, 1)), true)
	_set_rect_solid(Rect2i(WorldGen.WELL_TILE, Vector2i.ONE), true)
	for i in WorldGen.LOTS.size():
		if lots_built[i]:
			var lot: Dictionary = WorldGen.LOTS[i]
			_set_rect_solid(Rect2i(lot["tile"], Vector2i(lot["size"], lot["size"] - 1)), true)
	if chapter_done:
		_open_bridge()


func _set_rect_solid(rect: Rect2i, value: bool) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			solid[y * W + x] = 1 if value else 0
			_astar.set_point_solid(Vector2i(x, y), value)


func _open_bridge() -> void:
	for x in range(WorldGen.RAILHEAD_X + 1, W):
		terrain[WorldGen.TRACK_Y * W + x] = WorldGen.TRACK


# --- Geometry ------------------------------------------------------------------------------

static func rotate_offset(offset: Vector2, turns: int) -> Vector2:
	match posmod(turns, 4):
		1: return Vector2(-offset.y, offset.x)
		2: return -offset
		3: return Vector2(offset.y, -offset.x)
	return offset


func facility_size(facility: Facility) -> int:
	return data.facilities[facility.type]["size"]


func facility_center(facility: Facility) -> Vector2:
	return Vector2(facility.tile) + Vector2.ONE * facility_size(facility) * 0.5


func facility_point(facility: Facility, local: Variant) -> Vector2:
	return facility_center(facility) + rotate_offset(Vector2(local[0], local[1]), facility.rot)


func access_pos(facility: Facility) -> Vector2:
	return facility_point(facility, data.facilities[facility.type]["access"])


func spot_pos(facility: Facility, index: int) -> Vector2:
	var spots: Array = data.facilities[facility.type]["spots"]
	return facility_point(facility, spots[index % spots.size()])


func tier_def(facility: Facility) -> Dictionary:
	return data.facilities[facility.type]["tiers"][facility.tier - 1]


func store() -> Facility:
	return facilities[warehouse_id]


func carry_capacity() -> int:
	return int(tier_def(store())["carry"])


func walk_speed() -> float:
	return float(tier_def(store())["speed"])


func store_capacity() -> int:
	return int(tier_def(store())["capacity"])


## Whether a footprint tile is building mass. The yard rows at the front stay walkable.
static func _is_mass(size: int, local: Vector2, yard_rows: int) -> bool:
	return local.y < size * 0.5 - yard_rows


func _footprint(type: String, tile: Vector2i, rot: int) -> Array:
	var size: int = data.facilities[type]["size"]
	var yard_rows: int = int(data.facilities[type].get("yard_rows", 1))
	var cells := []
	for dy in size:
		for dx in size:
			var local := rotate_offset(Vector2(dx + 0.5 - size * 0.5, dy + 0.5 - size * 0.5), -rot)
			cells.append([tile + Vector2i(dx, dy), _is_mass(size, local, yard_rows)])
	return cells


func stage_pos(order_id: String) -> Vector2:
	var slot := 0
	for contract: Dictionary in data.contracts:
		if contract["id"] == order_id:
			break
		if contract.get("item", "") != "" and orders[contract["id"]].unlocked and not orders[contract["id"]].done:
			slot += 1
	var rect := WorldGen.PLATFORM_RECT
	return Vector2(rect.position.x + 0.6 + (slot % 8) * 0.95, rect.position.y + 0.5)


func wagon_x(index: int) -> float:
	return WorldGen.PLATFORM_RECT.end.x - 0.9 - index * 2.05


func load_pos(order_id: String) -> Vector2:
	var slot := 0
	for contract: Dictionary in data.contracts:
		if contract["id"] == order_id:
			break
		if contract.get("item", "") != "" and orders[contract["id"]].active:
			slot += 1
	return Vector2(wagon_x(slot % wagons), WorldGen.PLATFORM_RECT.end.y - 0.35)


func rest_pos(worker: Worker) -> Vector2:
	var angle := worker.id * 2.399
	return WorldGen.CAMPFIRE + Vector2(cos(angle), sin(angle)) * (0.75 + 0.25 * (worker.id % 3))


func lot_site_pos(lot_index: int) -> Vector2:
	var lot: Dictionary = WorldGen.LOTS[lot_index]
	return Vector2(lot["tile"]) + Vector2(lot["size"] * 0.5, lot["size"] - 0.4)


# --- Tick ----------------------------------------------------------------------------------

func tick() -> void:
	if events.size() > 600:
		events.clear()
	time += DT
	_tick_day()
	_compute_demand()
	_requests_valid = false
	for facility: Facility in facilities.values():
		_tick_facility(facility)
	_assign_staff()
	for worker: Worker in workers:
		_tick_worker(worker)
	stat_clock += DT
	if stat_clock >= STAT_SLOT:
		stat_clock -= STAT_SLOT
		_rotate_stats()
	_second += DT
	if _second >= 1.0:
		_second -= 1.0
		_grow_trees(1.0)
		_check_goals()


func _tick_day() -> void:
	day_time += DT
	if day_time >= DAY_LENGTH:
		day_time -= DAY_LENGTH
		day += 1
		events.append({"type": "day", "day": day})
	match train_phase:
		Train.AWAY:
			if day_time >= TRAIN_ARRIVES and train_day != day:
				train_day = day
				train_phase = Train.ARRIVING
				train_t = 0.0
				events.append({"type": "train_coming"})
		Train.ARRIVING:
			train_t += DT
			if train_t >= TRAIN_APPROACH:
				train_phase = Train.LOADING
				train_t = 0.0
				events.append({"type": "train_arrived"})
		Train.LOADING:
			train_t += DT
			if train_t >= TRAIN_DWELL:
				_depart()
		Train.LEAVING:
			train_t += DT
			if train_t >= TRAIN_LEAVE:
				train_phase = Train.AWAY
				train_t = 0.0


func seconds_to_train() -> float:
	if train_phase != Train.AWAY:
		return 0.0
	if train_day == day:
		return DAY_LENGTH - day_time + TRAIN_ARRIVES
	return maxf(TRAIN_ARRIVES - day_time, 0.0)


func train_capacity() -> int:
	return wagons * WAGON_CAPACITY


func train_load() -> int:
	var total := 0
	for order: Order in orders.values():
		total += order.loaded
	return total


func _depart() -> void:
	var total := 0
	var lines := []
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if order.loaded <= 0:
			continue
		var item: String = contract["item"]
		var pay := 0
		var full := false
		delivered_total[item] = delivered_total.get(item, 0) + order.loaded
		if contract["type"] == "standing":
			pay = order.loaded * int(contract["price"])
			full = order.loaded >= int(contract["qty"])
			if full:
				pay = roundi(pay * FULL_ORDER_BONUS)
				order.filled += 1
				full_orders += 1
		else:
			order.progress += order.loaded
			full = order.progress >= int(contract["qty"])
		lines.append({"id": order.id, "item": item, "qty": order.loaded, "pay": pay, "full": full})
		total += pay
		order.loaded = 0
		if contract["type"] == "special" and full:
			_complete_contract(contract)
	money += total
	earned_total += total
	last_payout = {"day": day, "total": total, "lines": lines}
	train_phase = Train.LEAVING
	train_t = 0.0
	events.append({"type": "train_left", "total": total, "lines": lines})


# --- Demand and recipes --------------------------------------------------------------------

func _compute_demand() -> void:
	_available.clear()
	_demand.clear()
	for item in stock:
		_available[item] = stock[item]
	# Stock still counts toward its target while a hauler takes it to the warehouse.
	for worker: Worker in workers:
		if worker.carry_qty > 0 and worker.job.get("kind") == "haul" and worker.job["dst"][0] == "store":
			_available[worker.carry_item] = _available.get(worker.carry_item, 0) + worker.carry_qty
	for facility: Facility in facilities.values():
		for item in facility.outbuf:
			_available[item] = _available.get(item, 0) + facility.outbuf[item]
		if facility.built and not facility.paused and facility.recipe != "" and facility.staff_target > 0:
			var inputs: Dictionary = data.recipes[facility.recipe]["inputs"]
			for item in inputs:
				var missing: int = _input_want(facility, item) - facility.inbuf.get(item, 0) - facility.incoming.get(item, 0)
				if missing > 0:
					_demand[item] = _demand.get(item, 0) + missing
	for site: Site in sites.values():
		for item in site.needs:
			var missing: int = site.needs[item] - site.delivered.get(item, 0) - site.incoming.get(item, 0)
			if missing > 0:
				_demand[item] = _demand.get(item, 0) + missing
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if order.active and contract.has("item"):
			var missing: int = order_need(contract) - order.staged - order.loaded - order.incoming
			if missing > 0:
				_demand[contract["item"]] = _demand.get(contract["item"], 0) + missing


## Units of this order wanted on the next freight.
func order_need(contract: Dictionary) -> int:
	var order: Order = orders[contract["id"]]
	if contract["type"] == "standing":
		return int(contract["qty"])
	return maxi(int(contract["qty"]) - order.progress, 0)


func available(item: String) -> int:
	return _available.get(item, 0)


func demand(item: String) -> int:
	return _demand.get(item, 0)


func wanted(item: String) -> bool:
	return _available.get(item, 0) < targets.get(item, 0) + _demand.get(item, 0)


func recipe_unlocked(recipe: String) -> bool:
	return has_flags(data.recipes[recipe]["requires"])


func has_flags(required: Array) -> bool:
	for flag in required:
		if not flags.has(flag):
			return false
	return true


func _input_want(facility: Facility, item: String) -> int:
	var per_cycle: int = data.recipes[facility.recipe]["inputs"][item]
	return per_cycle * (3 + facility.tier)


func _inputs_obtainable(facility: Facility, recipe: Dictionary) -> bool:
	for item in recipe["inputs"]:
		var supplied: int = facility.inbuf.get(item, 0) + facility.incoming.get(item, 0)
		if supplied + available(item) < recipe["inputs"][item]:
			return false
	return true


func _choose_recipe(facility: Facility) -> void:
	var recipes: Array = data.facilities[facility.type]["recipes"]
	var start := recipes.find(facility.last_completed_recipe) + 1
	facility.recipe = ""
	for offset in recipes.size():
		var recipe_id: String = recipes[(start + offset) % recipes.size()]
		if not facility.enabled.has(recipe_id) or not recipe_unlocked(recipe_id):
			continue
		var recipe: Dictionary = data.recipes[recipe_id]
		var item: String = recipe["outputs"].keys()[0]
		if not wanted(item):
			continue
		# If every recipe is short of materials, request inputs for the first one due.
		if facility.recipe == "":
			facility.recipe = recipe_id
		if _inputs_obtainable(facility, recipe):
			facility.recipe = recipe_id
			return


# --- Facilities ----------------------------------------------------------------------------

func _stat(facility: Facility, kind: int) -> void:
	facility.times[kind][stat_slot] += DT


func out_total(facility: Facility) -> int:
	var total := 0
	for item in facility.outbuf:
		total += facility.outbuf[item]
	return total


func out_capacity(facility: Facility) -> int:
	return int(tier_def(facility).get("buffer", 12))


func _present_staff(facility: Facility) -> int:
	var count := 0
	for id in facility.staff:
		var worker := worker_by_id(id)
		if worker.at_post and worker.job.is_empty():
			count += 1
	return count


func _tick_facility(facility: Facility) -> void:
	var def: Dictionary = data.facilities[facility.type]
	if not facility.built:
		facility.status = Status.BUILDING
		return
	if def["kind"] == "store":
		facility.status = Status.WORKING
		return
	if facility.site != 0 and _site_ready(sites[facility.site]):
		facility.status = Status.UPGRADING
		_stat(facility, Stat.IDLE)
		return
	if facility.paused:
		facility.status = Status.PAUSED
		facility.blocked_for += DT
		_stat(facility, Stat.IDLE)
		return
	if facility.progress <= 0.0:
		_choose_recipe(facility)
	if facility.recipe == "":
		facility.status = Status.TARGET_MET
		facility.blocked_for += DT
		_stat(facility, Stat.IDLE)
		return
	if facility.staff.is_empty():
		facility.status = Status.NO_STAFF
		facility.blocked_for += DT
		_stat(facility, Stat.STAFF)
		return
	var recipe: Dictionary = data.recipes[facility.recipe]
	if def["kind"] == "gather":
		if out_total(facility) >= out_capacity(facility):
			facility.status = Status.OUTPUT_FULL
			facility.blocked_for += DT
			_stat(facility, Stat.OUTPUT)
		elif facility.starved:
			facility.status = Status.NO_RESOURCE
			facility.blocked_for += DT
			_stat(facility, Stat.INPUT)
		else:
			facility.status = Status.WORKING
			facility.blocked_for = 0.0
			_stat(facility, Stat.WORK)
		return
	if facility.progress <= 0.0:
		for item in recipe["inputs"]:
			if facility.inbuf.get(item, 0) < recipe["inputs"][item]:
				facility.status = Status.WAIT_INPUT
				facility.wait_item = item
				facility.blocked_for += DT
				_stat(facility, Stat.INPUT)
				return
		if out_total(facility) >= out_capacity(facility):
			facility.status = Status.OUTPUT_FULL
			facility.blocked_for += DT
			_stat(facility, Stat.OUTPUT)
			return
	var present := _present_staff(facility)
	if present == 0:
		facility.status = Status.STAFF_AWAY
		facility.blocked_for = 0.0
		_stat(facility, Stat.STAFF)
		return
	if facility.progress <= 0.0:
		for item in recipe["inputs"]:
			facility.inbuf[item] -= recipe["inputs"][item]
			_count(used_ring, item, recipe["inputs"][item])
		facility.progress = 0.0001
	facility.status = Status.WORKING
	facility.blocked_for = 0.0
	_stat(facility, Stat.WORK)
	facility.progress += DT * float(tier_def(facility)["speed"]) * present / float(recipe["time"])
	if facility.progress >= 1.0:
		facility.progress = 0.0
		facility.last_completed_recipe = facility.recipe
		for item in recipe["outputs"]:
			_produce(facility, item, recipe["outputs"][item])


func _produce(facility: Facility, item: String, amount: int) -> void:
	facility.outbuf[item] = facility.outbuf.get(item, 0) + amount
	facility.produced += amount
	facility.made[stat_slot] += amount
	produced_total[item] = produced_total.get(item, 0) + amount
	_count(made_ring, item, amount)
	events.append({"type": "produce", "facility": facility.id, "item": item, "pos": facility_center(facility)})


func _count(ring: Dictionary, item: String, amount: int) -> void:
	if not ring.has(item):
		var slots := []
		slots.resize(STAT_SLOTS)
		slots.fill(0)
		ring[item] = slots
	ring[item][stat_slot] += amount


func _rotate_stats() -> void:
	stat_slot = (stat_slot + 1) % STAT_SLOTS
	for facility: Facility in facilities.values():
		for kind in facility.times.size():
			facility.times[kind][stat_slot] = 0.0
		facility.made[stat_slot] = 0
	for ring in [made_ring, used_ring]:
		for item in ring:
			ring[item][stat_slot] = 0


## Seconds the rolling statistics currently cover.
func stat_window() -> float:
	return minf(time, (STAT_SLOTS - 1) * STAT_SLOT + stat_clock)


func rate_per_minute(ring: Dictionary, item: String) -> float:
	if not ring.has(item):
		return 0.0
	var total := 0
	for value in ring[item]:
		total += value
	return total * 60.0 / maxf(stat_window(), 1.0)


func _assign_staff() -> void:
	for facility: Facility in facilities.values():
		if not facility.built:
			continue
		var limit: int = mini(facility.staff_target, max_staff(facility))
		while facility.staff.size() > limit:
			var released := worker_by_id(facility.staff.pop_back())
			released.home = 0
			released.at_post = false
		while facility.staff.size() < limit:
			var recruit := _nearest_free_worker(facility_center(facility))
			if recruit == null:
				break
			recruit.home = facility.id
			recruit.at_post = false
			facility.staff.append(recruit.id)
			if recruit.job.is_empty():
				recruit.path = PackedVector2Array()
				recruit.path_i = 0


func max_staff(facility: Facility) -> int:
	return int(tier_def(facility).get("staff", 0))


func free_workers() -> int:
	var count := 0
	for worker: Worker in workers:
		if worker.home == 0:
			count += 1
	return count


func _nearest_free_worker(pos: Vector2) -> Worker:
	var best: Worker = null
	var best_score := INF
	for worker: Worker in workers:
		if worker.home != 0:
			continue
		var score := worker.pos.distance_to(pos) + (0.0 if worker.job.is_empty() else 30.0)
		if score < best_score:
			best_score = score
			best = worker
	return best


func worker_by_id(id: int) -> Worker:
	for worker: Worker in workers:
		if worker.id == id:
			return worker
	return null


# --- Workers -------------------------------------------------------------------------------

func _spawn_worker(pos: Vector2) -> Worker:
	var worker := Worker.new()
	worker.id = next_id
	next_id += 1
	worker.name = WORKER_NAMES[(worker.id * 7 + seed_value) % WORKER_NAMES.size()]
	worker.pos = pos
	workers.append(worker)
	return worker


func _go(worker: Worker, target: Vector2) -> void:
	var from := Vector2i(worker.pos.floor()).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var to := Vector2i(target.floor()).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var points := PackedVector2Array()
	if from != to:
		var cells := _astar.get_point_path(from, to)
		for i in range(1, cells.size() - 1):
			points.append(cells[i])
	points.append(target)
	worker.path = points
	worker.path_i = 0
	worker.at_post = false


func _advance(worker: Worker) -> void:
	var speed := walk_speed() * (1.5 if worker.hurry else 1.0)
	var step := speed * DT
	while step > 0.0 and worker.path_i < worker.path.size():
		var target := worker.path[worker.path_i]
		var gap := target - worker.pos
		var distance := gap.length()
		if distance <= step:
			worker.pos = target
			step -= distance
			worker.path_i += 1
		else:
			worker.dir = gap / distance
			worker.pos += worker.dir * step
			step = 0.0
	var tile := Vector2i(worker.pos.floor())
	if tile.x >= 0 and tile.y >= 0 and tile.x < W and tile.y < H:
		var index := tile.y * W + tile.x
		wear[index] = minf(wear[index] + DT * 0.012, 1.0)
	if worker.job.get("kind", "") == "haul" and carry_capacity() > 2:
		worker.anim = "push"
	else:
		worker.anim = "carry" if worker.carry_qty > 0 else "walk"


func _tick_worker(worker: Worker) -> void:
	if worker.path_i < worker.path.size():
		_advance(worker)
		if worker.path_i < worker.path.size():
			# Workers heading for a rest keep an eye out for new work.
			if worker.job.is_empty() and worker.home == 0:
				worker.think -= DT
				if worker.think <= 0.0:
					worker.think = 0.5
					var found := _find_job(worker, null)
					if not found.is_empty():
						_start_job(worker, found)
			return
	if not worker.job.is_empty():
		_tick_job(worker)
		return
	if worker.home != 0:
		var facility: Facility = facilities.get(worker.home)
		if facility == null:
			worker.home = 0
			return
		_tick_operator(worker, facility)
		return
	worker.think -= DT
	if worker.think > 0.0:
		return
	worker.think = 0.4
	var job := _find_job(worker, null)
	if not job.is_empty():
		_start_job(worker, job)
		return
	var rest := rest_pos(worker)
	if worker.pos.distance_to(rest) > 0.25:
		_go(worker, rest)
	else:
		worker.anim = "idle"
		worker.dir = (WorldGen.CAMPFIRE - worker.pos).normalized()


func _tick_operator(worker: Worker, facility: Facility) -> void:
	var def: Dictionary = data.facilities[facility.type]
	# A crew raises its own upgrade once the materials are in.
	if facility.site != 0:
		var site: Site = sites[facility.site]
		if _site_ready(site) and site.labor_done < site.labor and _builders(site.id) < 3:
			_start_job(worker, {"kind": "build", "site": site.id})
			return
	var blocked := facility.status == Status.WAIT_INPUT or facility.status == Status.OUTPUT_FULL
	# With nothing to make, the crew lends the haulers a hand.
	var spare := facility.status == Status.TARGET_MET and facility.blocked_for > 4.0
	if (blocked and facility.blocked_for > 1.5) or spare:
		worker.think -= DT
		if worker.think <= 0.0:
			worker.think = 0.6
			var job := _find_job(worker, null if spare else facility)
			if not job.is_empty():
				_start_job(worker, job)
				return
	if def["kind"] == "gather" and facility.status in [Status.WORKING, Status.NO_RESOURCE]:
		worker.think -= DT
		if worker.think <= 0.0:
			var tile := _find_tree(facility, worker)
			if tile >= 0:
				facility.starved = false
				tree_taken[tile] = true
				worker.job = {"kind": "gather", "facility": facility.id, "tile": tile, "phase": 0}
				worker.timer = 0.0
				var tree := Vector2(tile % W + 0.5, tile / W + 0.5)
				var side := (worker.pos - tree).normalized() * 0.42
				_go(worker, tree + side)
				return
			facility.starved = true
			worker.think = 2.0
	var index := facility.staff.find(worker.id)
	var spot := spot_pos(facility, maxi(index, 0))
	if worker.pos.distance_to(spot) > 0.06:
		_go(worker, spot)
		return
	worker.at_post = true
	worker.dir = (facility_center(facility) - worker.pos).normalized()
	worker.anim = "work" if facility.status == Status.WORKING and def["kind"] == "maker" else "idle"
	if worker.anim == "work":
		worker.timer += DT
		if worker.timer >= 1.1:
			worker.timer = 0.0
			events.append({"type": "work", "facility": facility.id, "pos": worker.pos, "kind": facility.type, "tier": facility.tier})


func _find_tree(facility: Facility, worker: Worker) -> int:
	var radius: int = int(data.facilities[facility.type]["radius"])
	var centre := facility_center(facility)
	var best := -1
	var best_score := INF
	for y in range(maxi(int(centre.y) - radius, 0), mini(int(centre.y) + radius + 1, H)):
		for x in range(maxi(int(centre.x) - radius, 0), mini(int(centre.x) + radius + 1, W)):
			var index := y * W + x
			if tree_growth[index] < 1.0 or tree_taken.has(index):
				continue
			var spot := Vector2(x + 0.5, y + 0.5)
			var away := spot.distance_to(centre)
			if away > radius:
				continue
			var score := away + spot.distance_to(worker.pos) * 0.3
			if score < best_score:
				best_score = score
				best = index
	return best


func _start_job(worker: Worker, job: Dictionary) -> void:
	worker.job = job
	worker.timer = 0.0
	worker.at_post = false
	worker.hurry = job.get("hurry", false)
	_requests_valid = false
	match job["kind"]:
		"haul":
			_reserve(job["src"], job["item"], job["qty"])
			_promise(job["dst"], job["item"], job["qty"])
			_go(worker, _point(job["src"]))
		"build":
			var site: Site = sites[job["site"]]
			var count := _builders(site.id)
			_go(worker, site.pos + Vector2(-0.45 + 0.45 * (count % 3), 0.15 * (count % 2)))


func _builders(site_id: int) -> int:
	var count := 0
	for worker: Worker in workers:
		if worker.job.get("kind", "") == "build" and worker.job["site"] == site_id:
			count += 1
	return count


func _tick_job(worker: Worker) -> void:
	var job := worker.job
	match job["kind"]:
		"haul":
			worker.anim = "idle"
			worker.timer += DT
			if worker.timer < 0.35:
				return
			worker.timer = 0.0
			if job["phase"] == 0:
				var taken := _take(job["src"], job["item"], job["qty"])
				if taken < job["qty"]:
					_unpromise(job["dst"], job["item"], job["qty"] - taken)
				if taken <= 0:
					_finish_job(worker)
					return
				job["qty"] = taken
				job["phase"] = 1
				worker.carry_item = job["item"]
				worker.carry_qty = taken
				events.append({"type": "pickup", "pos": worker.pos, "item": job["item"]})
				_go(worker, _point(job["dst"]))
			else:
				_give(job["dst"], job["item"], job["qty"])
				events.append({"type": "drop", "pos": worker.pos, "item": job["item"], "dst": job["dst"][0]})
				worker.carry_item = ""
				worker.carry_qty = 0
				_finish_job(worker)
		"build":
			var site: Site = sites.get(job["site"])
			if site == null or not _site_ready(site):
				_finish_job(worker)
				return
			worker.anim = "work"
			worker.dir = Vector2(0, -1)
			site.labor_done += DT
			worker.timer += DT
			if worker.timer >= 0.9:
				worker.timer = 0.0
				events.append({"type": "hammer", "pos": worker.pos})
			if site.labor_done >= site.labor:
				_complete_site(site)
				_finish_job(worker)
		"gather":
			var facility: Facility = facilities.get(job["facility"])
			var tile: int = job["tile"]
			if job["phase"] == 0:
				job["phase"] = 1
				worker.timer = 0.0
				job["chop"] = 0.0
				worker.dir = (Vector2(tile % W + 0.5, tile / W + 0.5) - worker.pos).normalized()
			elif job["phase"] == 1:
				worker.anim = "work"
				worker.timer += DT
				job["chop"] += DT
				if job["chop"] >= 0.85:
					job["chop"] = 0.0
					events.append({"type": "chop", "pos": worker.pos})
				var speed := 1.0 if facility == null else float(tier_def(facility)["speed"])
				if worker.timer >= float(data.recipes["logs"]["time"]) / speed:
					tree_growth[tile] = 0.0
					tree_taken.erase(tile)
					events.append({"type": "tree_fall", "tile": tile, "pos": Vector2(tile % W + 0.5, tile / W + 0.5)})
					worker.carry_item = "logs"
					worker.carry_qty = 1 if facility == null else int(tier_def(facility)["yield"])
					job["phase"] = 2
					if facility == null:
						_go(worker, access_pos(store()))
					else:
						var centre := facility_center(facility)
						facility.trip = lerpf(facility.trip, worker.pos.distance_to(centre), 0.2)
						_go(worker, access_pos(facility))
			else:
				if facility == null:
					stock["logs"] += worker.carry_qty
				else:
					_produce(facility, "logs", worker.carry_qty)
				worker.carry_item = ""
				worker.carry_qty = 0
				_finish_job(worker)


func _finish_job(worker: Worker) -> void:
	worker.job = {}
	worker.timer = 0.0
	worker.think = 0.0
	worker.hurry = false
	worker.anim = "idle"
	_requests_valid = false


func _abort_job(worker: Worker) -> void:
	var job := worker.job
	if job.is_empty():
		return
	match job["kind"]:
		"haul":
			if job["phase"] == 0:
				_reserve(job["src"], job["item"], -job["qty"])
			_unpromise(job["dst"], job["item"], job["qty"])
		"gather":
			tree_taken.erase(job["tile"])
	if worker.carry_qty > 0:
		stock[worker.carry_item] = stock.get(worker.carry_item, 0) + worker.carry_qty
	worker.carry_item = ""
	worker.carry_qty = 0
	worker.path = PackedVector2Array()
	worker.path_i = 0
	_finish_job(worker)


# --- Logistics -----------------------------------------------------------------------------
# An endpoint is [kind, id]: "store", "out" and "in" (facility buffers), "site",
# "stage" (the platform, per order) and "train" (per order).

func _point(endpoint: Array) -> Vector2:
	match endpoint[0]:
		"store":
			return access_pos(store())
		"out", "in":
			var facility: Facility = facilities.get(endpoint[1])
			return access_pos(store()) if facility == null else access_pos(facility)
		"site":
			var site: Site = sites.get(endpoint[1])
			return access_pos(store()) if site == null else site.pos
		"stage":
			return stage_pos(endpoint[1])
		"train":
			return load_pos(endpoint[1])
	return access_pos(store())


func _reserve(endpoint: Array, item: String, amount: int) -> void:
	match endpoint[0]:
		"store":
			stock_reserved[item] = maxi(stock_reserved.get(item, 0) + amount, 0)
		"out":
			var facility: Facility = facilities.get(endpoint[1])
			if facility != null:
				facility.reserved[item] = maxi(facility.reserved.get(item, 0) + amount, 0)
		"stage":
			orders[endpoint[1]].reserved = maxi(orders[endpoint[1]].reserved + amount, 0)


func _promise(endpoint: Array, item: String, amount: int) -> void:
	match endpoint[0]:
		"store":
			store_incoming[item] = maxi(store_incoming.get(item, 0) + amount, 0)
		"in":
			var facility: Facility = facilities.get(endpoint[1])
			if facility != null:
				facility.incoming[item] = maxi(facility.incoming.get(item, 0) + amount, 0)
		"site":
			var site: Site = sites.get(endpoint[1])
			if site != null:
				site.incoming[item] = maxi(site.incoming.get(item, 0) + amount, 0)
		"stage":
			orders[endpoint[1]].incoming = maxi(orders[endpoint[1]].incoming + amount, 0)


func _unpromise(endpoint: Array, item: String, amount: int) -> void:
	_promise(endpoint, item, -amount)


func _take(endpoint: Array, item: String, amount: int) -> int:
	_reserve(endpoint, item, -amount)
	var taken := 0
	match endpoint[0]:
		"store":
			taken = mini(amount, stock.get(item, 0))
			stock[item] = stock.get(item, 0) - taken
		"out":
			var facility: Facility = facilities.get(endpoint[1])
			if facility != null:
				taken = mini(amount, facility.outbuf.get(item, 0))
				facility.outbuf[item] = facility.outbuf.get(item, 0) - taken
		"stage":
			var order: Order = orders[endpoint[1]]
			taken = mini(amount, order.staged)
			order.staged -= taken
	return taken


func _give(endpoint: Array, item: String, amount: int) -> void:
	_unpromise(endpoint, item, amount)
	match endpoint[0]:
		"in":
			var facility: Facility = facilities.get(endpoint[1])
			if facility != null:
				facility.inbuf[item] = facility.inbuf.get(item, 0) + amount
				return
		"site":
			var site: Site = sites.get(endpoint[1])
			if site != null:
				site.delivered[item] = site.delivered.get(item, 0) + amount
				return
		"stage":
			var order: Order = orders[endpoint[1]]
			if order.active:
				order.staged += amount
				return
		"train":
			var order: Order = orders[endpoint[1]]
			if train_phase == Train.LOADING:
				order.loaded += amount
				events.append({"type": "loaded", "order": order.id, "item": item})
			else:
				order.staged += amount
			return
	stock[item] = stock.get(item, 0) + amount


func store_room(item: String) -> int:
	return store_capacity() - stock.get(item, 0) - store_incoming.get(item, 0)


func _site_ready(site: Site) -> bool:
	for item in site.needs:
		if site.delivered.get(item, 0) < site.needs[item]:
			return false
	return true


## Open deliveries: each is {dst, pos, item, qty, prio} with an optional fixed "src".
func _requests() -> Array:
	if _requests_valid:
		return _requests_cache
	var list := []
	for facility: Facility in facilities.values():
		if not facility.built or facility.paused or facility.recipe == "" or facility.staff_target == 0:
			continue
		var inputs: Dictionary = data.recipes[facility.recipe]["inputs"]
		for item in inputs:
			var have: int = facility.inbuf.get(item, 0) + facility.incoming.get(item, 0)
			var missing: int = _input_want(facility, item) - have
			if missing <= 0:
				continue
			# A facility's own needs come before the export platform.
			var prio := 60.0 + (facility.priority - 1) * 12.0
			if have < inputs[item]:
				prio += 14.0
			list.append({"dst": ["in", facility.id], "pos": access_pos(facility), "item": item, "qty": missing, "prio": prio})
	for site: Site in sites.values():
		# Work the player asked for outranks everything but loading the freight.
		var prio := 80.0 if site.kind in ["build", "upgrade"] else 78.0
		for item in site.needs:
			var missing: int = site.needs[item] - site.delivered.get(item, 0) - site.incoming.get(item, 0)
			if missing > 0:
				list.append({"dst": ["site", site.id], "pos": site.pos, "item": item, "qty": missing, "prio": prio})
	var room := train_capacity()
	for order: Order in orders.values():
		if order.active:
			room -= order.staged + order.incoming + order.loaded
	var soon := train_phase != Train.AWAY or (train_day != day and day_time > TRAIN_ARRIVES - 40.0)
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if not contract.has("item"):
			continue
		if order.active:
			var missing: int = mini(order_need(contract) - order.staged - order.loaded - order.incoming, room)
			if missing > 0:
				room -= missing
				list.append({"dst": ["stage", order.id], "pos": stage_pos(order.id), "item": contract["item"],
					"qty": missing, "prio": 57.0 if soon else 50.0})
			if train_phase == Train.LOADING and order.staged - order.reserved > 0:
				list.append({"dst": ["train", order.id], "pos": load_pos(order.id), "item": contract["item"],
					"qty": order.staged - order.reserved, "prio": 90.0, "src": ["stage", order.id], "hurry": true})
		elif order.staged - order.reserved > 0 and store_room(contract["item"]) > 0:
			# The order was switched off. Bring its goods back from the platform.
			list.append({"dst": ["store", 0], "pos": access_pos(store()), "item": contract["item"],
				"qty": mini(order.staged - order.reserved, store_room(contract["item"])), "prio": 35.0, "src": ["stage", order.id]})
	_requests_cache = list
	_requests_valid = true
	return list


func _best_source(item: String, dst_pos: Vector2, from: Vector2, skip_facility: int) -> Dictionary:
	var best := {}
	var best_cost := INF
	var in_store: int = stock.get(item, 0) - stock_reserved.get(item, 0)
	if in_store > 0:
		var pos := access_pos(store())
		best = {"src": ["store", 0], "pos": pos, "avail": in_store}
		best_cost = from.distance_to(pos) + pos.distance_to(dst_pos)
	for facility: Facility in facilities.values():
		if facility.id == skip_facility:
			continue
		var ready: int = facility.outbuf.get(item, 0) - facility.reserved.get(item, 0)
		if ready <= 0:
			continue
		var pos := access_pos(facility)
		var cost := from.distance_to(pos) + pos.distance_to(dst_pos)
		if cost < best_cost:
			best_cost = cost
			best = {"src": ["out", facility.id], "pos": pos, "avail": ready}
	return best


## The best job for a worker. `own` limits an operator to errands for their own facility
## while haulers are available.
func _find_job(worker: Worker, own: Facility) -> Dictionary:
	var best := {}
	var best_score := -INF
	var carry := carry_capacity()
	var only_own := own != null and free_workers() > 0
	for request in _requests():
		var dst: Array = request["dst"]
		if only_own and not (dst[0] == "in" and dst[1] == own.id):
			continue
		var source := {}
		if request.has("src"):
			var staged: int = orders[request["src"][1]].staged - orders[request["src"][1]].reserved
			source = {"src": request["src"], "pos": stage_pos(request["src"][1]), "avail": staged}
		else:
			source = _best_source(request["item"], request["pos"], worker.pos, dst[1] if dst[0] == "in" else 0)
		if source.is_empty() or source["avail"] <= 0:
			continue
		var limit := maxi(carry, 4) if dst[0] == "train" else carry
		var amount := mini(mini(request["qty"], source["avail"]), limit)
		var score: float = request["prio"] + 4.0 * amount / limit
		score -= 0.35 * (worker.pos.distance_to(source["pos"]) + source["pos"].distance_to(request["pos"]))
		if score > best_score:
			best_score = score
			best = {"kind": "haul", "item": request["item"], "qty": amount, "src": source["src"], "dst": dst,
				"phase": 0, "hurry": request.get("hurry", false)}
	if not only_own:
		for site: Site in sites.values():
			if not _site_ready(site) or site.labor_done >= site.labor or _builders(site.id) >= 3:
				continue
			var score := 85.0 - 0.35 * worker.pos.distance_to(site.pos)
			if score > best_score:
				best_score = score
				best = {"kind": "build", "site": site.id}
	# With nothing better to do, bring finished goods back to the store.
	var store_pos := access_pos(store())
	for facility: Facility in facilities.values():
		if only_own and facility.id != own.id:
			continue
		var full := out_total(facility) >= out_capacity(facility)
		for item in facility.outbuf:
			var ready: int = facility.outbuf[item] - facility.reserved.get(item, 0)
			var room := store_room(item)
			if ready <= 0 or room <= 0:
				continue
			var amount := mini(mini(ready, carry), room)
			var pos := access_pos(facility)
			var score := 26.0 + (32.0 if full else 0.0) + 6.0 * amount / carry
			score -= 0.35 * (worker.pos.distance_to(pos) + pos.distance_to(store_pos))
			if score > best_score:
				best_score = score
				best = {"kind": "haul", "item": item, "qty": amount, "src": ["out", facility.id], "dst": ["store", 0], "phase": 0}
	return best


# --- Sites, contracts and goals ------------------------------------------------------------

func _add_site(kind: String, pos: Vector2, needs: Dictionary, labor: float) -> Site:
	var site := Site.new()
	site.id = next_id
	next_id += 1
	site.kind = kind
	site.pos = pos
	site.needs = needs.duplicate()
	site.labor = labor
	sites[site.id] = site
	_requests_valid = false
	return site


func _complete_site(site: Site) -> void:
	sites.erase(site.id)
	_requests_valid = false
	match site.kind:
		"build":
			var facility: Facility = facilities[site.ref]
			facility.built = true
			facility.site = 0
			var def: Dictionary = data.facilities[facility.type]
			for recipe in def.get("recipes", []):
				if recipe_unlocked(recipe):
					facility.enabled.append(recipe)
					break
			# Leave at least one pair of hands free to haul.
			facility.staff_target = 1 if free_workers() > 1 else 0
			events.append({"type": "built", "facility": facility.id, "pos": facility_center(facility)})
		"upgrade":
			var facility: Facility = facilities[site.ref]
			facility.tier += 1
			facility.site = 0
			events.append({"type": "upgraded", "facility": facility.id, "pos": facility_center(facility), "tier": facility.tier})
		"village":
			var contract: Dictionary = data.contract_index[site.contract]
			var lot_index: int = int(contract["lot"])
			lots_built[lot_index] = true
			var lot: Dictionary = WorldGen.LOTS[lot_index]
			_set_rect_solid(Rect2i(lot["tile"], Vector2i(lot["size"], lot["size"] - 1)), true)
			housing += int(contract.get("housing", 0))
			events.append({"type": "lot_built", "lot": lot_index, "pos": Vector2(lot["tile"]) + Vector2.ONE * lot["size"] * 0.5})
			_complete_contract(contract)
		"project":
			var contract: Dictionary = data.contract_index[site.contract]
			bridge_stage = int(contract["phase"]) + 1
			events.append({"type": "bridge_stage", "stage": bridge_stage})
			_complete_contract(contract)
			if bridge_stage >= 4:
				chapter_done = true
				_open_bridge()
				events.append({"type": "chapter_done"})


func _complete_contract(contract: Dictionary) -> void:
	var order: Order = orders[contract["id"]]
	order.done = true
	order.active = false
	order.site = 0
	var reward := int(contract.get("reward", 0))
	money += reward
	earned_total += reward
	if contract.has("wagons"):
		wagons = mini(wagons + int(contract["wagons"]), MAX_WAGONS)
	flags["c:" + contract["id"]] = true
	for flag in contract.get("grants", []):
		flags[flag] = true
	events.append({"type": "contract_done", "id": contract["id"], "reward": reward})
	_refresh_unlocks()


func _refresh_unlocks() -> void:
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if order.unlocked or not has_flags(contract["requires"]):
			continue
		order.unlocked = true
		order.fresh = true
		if contract["type"] == "standing":
			order.active = true
		events.append({"type": "order_new", "id": order.id})


func current_goal() -> Dictionary:
	return data.goals[goal_index] if goal_index < data.goals.size() else {}


func count_facilities(type: String, min_tier: int = 1) -> int:
	var count := 0
	for facility: Facility in facilities.values():
		if facility.built and facility.type == type and facility.tier >= min_tier:
			count += 1
	return count


## Progress toward the current goal as [done, needed].
func goal_progress(goal: Dictionary) -> Array:
	var check: Dictionary = goal["check"]
	match check["type"]:
		"facility":
			return [mini(count_facilities(check["facility"]), 1), 1]
		"full_orders":
			return [mini(full_orders, int(check["count"])), int(check["count"])]
		"workers":
			return [mini(workers.size(), int(check["count"])), int(check["count"])]
		"delivered":
			var sent := 0
			for item in delivered_total:
				sent += delivered_total[item]
			return [mini(sent, int(check["count"])), int(check["count"])]
		"produced":
			return [mini(produced_total.get(check["item"], 0), int(check["count"])), int(check["count"])]
		"contract":
			return [1 if orders[check["contract"]].done else 0, 1]
		"tier":
			for facility: Facility in facilities.values():
				if facility.tier >= int(check["tier"]):
					return [1, 1]
			return [0, 1]
	return [0, 1]


func _check_goals() -> void:
	while goal_index < data.goals.size():
		var goal: Dictionary = data.goals[goal_index]
		var progress := goal_progress(goal)
		if progress[0] < progress[1]:
			return
		var reward := int(goal.get("reward", 0))
		money += reward
		earned_total += reward
		flags["g:" + goal["id"]] = true
		for flag in goal.get("grants", []):
			flags[flag] = true
		events.append({"type": "goal_done", "id": goal["id"], "title": goal["title"], "reward": reward})
		goal_index += 1
		_refresh_unlocks()


func _grow_trees(seconds: float) -> void:
	var step := seconds / TREE_REGROW
	for i in tree_growth.size():
		var growth := tree_growth[i]
		if growth >= 0.0 and growth < 1.0:
			tree_growth[i] = minf(growth + step, 1.0)


# --- Player commands -----------------------------------------------------------------------

func facility_unlocked(type: String) -> bool:
	return has_flags(data.facilities[type]["requires"])


## Why a facility cannot go here, or "" when it can.
func placement_error(type: String, tile: Vector2i, rot: int) -> String:
	var def: Dictionary = data.facilities[type]
	var size: int = def["size"]
	if tile.x < 0 or tile.y < 0 or tile.x + size > W or tile.y + size > H:
		return "Outside the valley"
	for cell in _footprint(type, tile, rot):
		var index: int = cell[0].y * W + cell[0].x
		if terrain[index] == WorldGen.WATER:
			return "Too wet to build on"
		if terrain[index] == WorldGen.ROCK:
			return "Solid rock"
		if terrain[index] != WorldGen.GRASS or reserved[index] == 1:
			return "Keep the railway and village clear"
		if occupancy[index] != 0 or solid[index] == 1:
			return "Something is already here"
	if def.get("needs_rock", false) and not _touches_rock(tile, size):
		return "Must touch the rock outcrop"
	var front := Vector2i((Vector2(tile) + Vector2.ONE * size * 0.5 + rotate_offset(Vector2(0.0, size * 0.5 + 0.5), rot)).floor())
	if front.x < 0 or front.y < 0 or front.x >= W or front.y >= H or _astar.is_point_solid(front):
		return "The yard needs open ground in front"
	return ""


func _touches_rock(tile: Vector2i, size: int) -> bool:
	for y in range(tile.y - 1, tile.y + size + 1):
		for x in range(tile.x - 1, tile.x + size + 1):
			if x >= 0 and y >= 0 and x < W and y < H and terrain[y * W + x] == WorldGen.ROCK:
				return true
	return false


func _add_facility(type: String, tile: Vector2i, rot: int) -> Facility:
	var facility := Facility.new()
	facility.id = next_id
	next_id += 1
	facility.type = type
	facility.tile = tile
	facility.rot = posmod(rot, 4)
	for kind in Stat.size():
		var slots := []
		slots.resize(STAT_SLOTS)
		slots.fill(0.0)
		facility.times.append(slots)
	facility.made.resize(STAT_SLOTS)
	facility.made.fill(0)
	facilities[facility.id] = facility
	for cell in _footprint(type, tile, rot):
		var index: int = cell[0].y * W + cell[0].x
		occupancy[index] = facility.id
		tree_growth[index] = -1.0
		tree_taken.erase(index)
		if cell[1]:
			solid[index] = 1
			_astar.set_point_solid(cell[0], true)
	return facility


func cmd_place(type: String, tile: Vector2i, rot: int) -> int:
	var def: Dictionary = data.facilities[type]
	if not def.get("buildable", false) or not facility_unlocked(type):
		return 0
	if money < int(def["cost"]) or placement_error(type, tile, rot) != "":
		return 0
	money -= int(def["cost"])
	var facility := _add_facility(type, tile, rot)
	var site := _add_site("build", access_pos(facility), def["materials"], float(def["labor"]))
	site.ref = facility.id
	facility.site = site.id
	events.append({"type": "placed", "facility": facility.id, "pos": facility_center(facility)})
	return facility.id


## Why an upgrade is unavailable, or "" when it can start.
func upgrade_error(facility: Facility) -> String:
	var tiers: Array = data.facilities[facility.type]["tiers"]
	if not facility.built:
		return "Still under construction"
	if facility.tier >= tiers.size():
		return "Fully upgraded"
	if facility.site != 0:
		return "Upgrade in progress"
	if money < int(tiers[facility.tier]["cost"]):
		return "Not enough money"
	return ""


func cmd_upgrade(facility_id: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or upgrade_error(facility) != "":
		return false
	var next: Dictionary = data.facilities[facility.type]["tiers"][facility.tier]
	money -= int(next["cost"])
	var site := _add_site("upgrade", access_pos(facility), next["materials"], float(next["labor"]))
	site.ref = facility.id
	facility.site = site.id
	events.append({"type": "upgrade_started", "facility": facility.id})
	return true


func cmd_demolish(facility_id: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or facility.id == warehouse_id:
		return false
	for worker: Worker in workers:
		var job: Dictionary = worker.job
		var doomed := [facility.id]
		if facility.site != 0:
			doomed.append(facility.site)
		var involved: bool = doomed.has(job.get("facility", 0)) or doomed.has(job.get("site", 0))
		for key in ["src", "dst"]:
			if job.has(key) and doomed.has(job[key][1]):
				involved = true
		if involved:
			_abort_job(worker)
		if worker.home == facility.id:
			worker.home = 0
			worker.at_post = false
	var def: Dictionary = data.facilities[facility.type]
	var refund := int(def["cost"]) / 2
	if facility.site != 0:
		var site: Site = sites[facility.site]
		for item in site.delivered:
			stock[item] = stock.get(item, 0) + site.delivered[item]
		if site.kind == "build":
			refund = int(def["cost"])
		else:
			refund += int(def["tiers"][facility.tier]["cost"])
		sites.erase(site.id)
	for buffer in [facility.inbuf, facility.outbuf]:
		for item in buffer:
			stock[item] = stock.get(item, 0) + buffer[item]
	money += refund
	for cell in _footprint(facility.type, facility.tile, facility.rot):
		var index: int = cell[0].y * W + cell[0].x
		occupancy[index] = 0
		if cell[1]:
			solid[index] = 0
			_astar.set_point_solid(cell[0], false)
	facilities.erase(facility.id)
	_requests_valid = false
	events.append({"type": "demolished", "facility": facility_id, "refund": refund})
	return true


func cmd_set_staff(facility_id: int, count: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or not facility.built:
		return false
	count = clampi(count, 0, max_staff(facility))
	if count > facility.staff.size() + free_workers():
		return false
	facility.staff_target = count
	return true


func cmd_set_priority(facility_id: int, priority: int) -> void:
	var facility: Facility = facilities.get(facility_id)
	if facility != null:
		facility.priority = clampi(priority, 0, 2)
		_requests_valid = false


func cmd_set_paused(facility_id: int, paused: bool) -> void:
	var facility: Facility = facilities.get(facility_id)
	if facility != null:
		facility.paused = paused


func cmd_set_recipe(facility_id: int, recipe: String, enabled: bool) -> void:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or not data.facilities[facility.type].get("recipes", []).has(recipe):
		return
	if enabled and not facility.enabled.has(recipe) and recipe_unlocked(recipe):
		facility.enabled.append(recipe)
	elif not enabled:
		facility.enabled.erase(recipe)


func cmd_set_target(item: String, amount: int) -> void:
	if targets.has(item):
		targets[item] = clampi(amount, 0, MAX_TARGET)


func hire_cost() -> int:
	return 70 + 25 * maxi(workers.size() - START_WORKERS, 0)


func cmd_hire() -> bool:
	if workers.size() >= housing or money < hire_cost():
		return false
	money -= hire_cost()
	var worker := _spawn_worker(Vector2(WorldGen.STATION_TILE) + Vector2(1.0, 1.5))
	events.append({"type": "hired", "pos": worker.pos, "name": worker.name})
	return true


func wagon_cost() -> int:
	return 350 + 250 * maxi(wagons - 2, 0)


func cmd_add_wagon() -> bool:
	if wagons >= MAX_WAGONS or money < wagon_cost():
		return false
	money -= wagon_cost()
	wagons += 1
	events.append({"type": "wagon_added"})
	return true


## Switch a standing or freight order on or off, or begin a local build or project phase.
func cmd_set_order(order_id: String, active: bool) -> bool:
	var order: Order = orders.get(order_id)
	if order == null or not order.unlocked or order.done:
		return false
	var contract: Dictionary = data.contract_index[order_id]
	order.fresh = false
	if contract.has("item"):
		order.active = active
		_requests_valid = false
		return true
	if order.active or not active:
		return false
	var cost := int(contract.get("cost", 0))
	if money < cost:
		return false
	money -= cost
	order.active = true
	var pos := WorldGen.BRIDGE_SITE if contract["type"] == "project" else lot_site_pos(int(contract["lot"]))
	var site := _add_site("project" if contract["type"] == "project" else "village", pos, contract["needs"], float(contract["labor"]))
	site.contract = order_id
	order.site = site.id
	events.append({"type": "order_started", "id": order_id})
	return true


# --- Save and restore ----------------------------------------------------------------------

static func _pack(object: Object) -> Dictionary:
	var packed := {}
	for property in object.get_property_list():
		if property["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var value: Variant = object.get(property["name"])
			if value is Array or value is Dictionary:
				value = value.duplicate(true)
			packed[property["name"]] = value
	return packed


static func _unpack(object: Object, packed: Dictionary) -> void:
	for key in packed:
		if key in object:
			object.set(key, packed[key])


func save_state() -> Dictionary:
	var state := {"version": SAVE_VERSION}
	for key in ["seed_value", "time", "day", "day_time", "money", "housing", "wagons", "train_phase", "train_t",
			"train_day", "bridge_stage", "chapter_done", "goal_index", "flags", "lots_built", "stock",
			"targets", "next_id", "warehouse_id", "produced_total", "delivered_total", "made_ring", "used_ring",
			"full_orders", "earned_total", "last_payout", "stat_slot", "stat_clock", "tree_growth", "tree_kind", "wear"]:
		var value: Variant = get(key)
		state[key] = value.duplicate(true) if value is Array or value is Dictionary else value
	state["rng"] = _rng.state
	state["facilities"] = facilities.values().map(_pack)
	state["workers"] = workers.map(_pack)
	state["sites"] = sites.values().map(_pack)
	state["orders"] = orders.values().map(_pack)
	return state


## Restores a saved depot. Returns false when the data cannot be used.
func load_state(state: Dictionary) -> bool:
	if state.get("version", 0) != SAVE_VERSION or not state.has("facilities"):
		return false
	seed_value = int(state.get("seed_value", 7))
	_load_world()
	for key in state:
		if key in ["version", "rng", "facilities", "workers", "sites", "orders", "seed_value"]:
			continue
		if key in self:
			set(key, state[key])
	_rng.state = int(state.get("rng", 1))
	for item in data.items:
		if not stock.has(item):
			stock[item] = 0
		if not targets.has(item):
			targets[item] = int(data.items[item]["target"])
	facilities.clear()
	for packed in state["facilities"]:
		var facility := Facility.new()
		_unpack(facility, packed)
		if not data.facilities.has(facility.type):
			return false
		facilities[facility.id] = facility
		for cell in _footprint(facility.type, facility.tile, facility.rot):
			var index: int = cell[0].y * W + cell[0].x
			occupancy[index] = facility.id
			if cell[1]:
				solid[index] = 1
				_astar.set_point_solid(cell[0], true)
	if not facilities.has(warehouse_id):
		return false
	workers.clear()
	for packed in state["workers"]:
		var worker := Worker.new()
		_unpack(worker, packed)
		workers.append(worker)
	sites.clear()
	for packed in state["sites"]:
		var site := Site.new()
		_unpack(site, packed)
		sites[site.id] = site
	orders.clear()
	for contract: Dictionary in data.contracts:
		var order := Order.new()
		order.id = contract["id"]
		orders[order.id] = order
	for packed in state["orders"]:
		if orders.has(packed.get("id", "")):
			_unpack(orders[packed["id"]], packed)
	tree_taken.clear()
	stock_reserved.clear()
	store_incoming.clear()
	for worker: Worker in workers:
		if worker.job.get("kind", "") == "gather":
			tree_taken[worker.job["tile"]] = true
		elif worker.job.get("kind", "") == "haul":
			if worker.job["phase"] == 0 and worker.job["src"][0] == "store":
				stock_reserved[worker.job["item"]] = stock_reserved.get(worker.job["item"], 0) + worker.job["qty"]
			if worker.job["dst"][0] == "store":
				store_incoming[worker.job["item"]] = store_incoming.get(worker.job["item"], 0) + worker.job["qty"]
	_block_static()
	_refresh_unlocks()
	_compute_demand()
	events.clear()
	return true
