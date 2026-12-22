extends RefCounted
## The economic simulation: terrain, facilities, workers, logistics, orders and the freight train.
## It has no scene or rendering dependencies. Advance it with tick() and read its state to draw it.

const GameData = preload("res://scripts/sim/game_data.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")
const RailTraffic = preload("res://scripts/sim/rail_traffic.gd")

const DT := 0.1
const INPUT_BUFFER_CYCLES := 12
const INPUT_BUFFER_TIER_CYCLES := 4
const NEARBY_JOB_RADIUS := 5.0
const JOB_ROUTINE := 0
const JOB_OUTPUT := 1
const JOB_INPUT := 2
const JOB_URGENT := 3
const JOB_OWN_DELIVERY := 4
const JOB_OWN_STORAGE := 5
const JOB_OWN_URGENT_INPUT := 6
const SAVE_VERSION := 2
const W := WorldGen.W
const H := WorldGen.H

const DAY_LENGTH := 180.0
const TRAIN_ARRIVES := 92.0
const TRAIN_APPROACH := 12.0
const TRAIN_DWELL := 58.0
const TRAIN_LEAVE := 14.0
const WAGON_CAPACITY := 40
const MAX_WAGONS := 7
## Prices of the third wagon onward. The last ones are works of their own.
const WAGON_COSTS := [350, 600, 1400, 5000, 14000]
const START_MONEY := 450
const START_WORKERS := 6
const START_HOUSING := 9
const MAX_TARGET := 200
const TREE_REGROW := 300.0
const STAT_SLOT := 10.0
const STAT_SLOTS := 12
const FULL_ORDER_BONUS := 1.15
## Full freights a customer wants to see before offering better terms, one entry per offer.
const GROWTH_MARKS := [3, 6, 10, 15]
const GROWTH_QTY := 0.5
const GROWTH_PRICE := 0.15
## A firm, trodden lane is this much quicker to walk than rough grass.
const LANE_SPEED := 0.3
const LANE_STEPS := 4
const TELEGRAM_CHANCE := 0.7
const TELEGRAM_BONUS := 0.7

enum Status { BUILDING, WORKING, WAIT_INPUT, OUTPUT_FULL, NO_STAFF, TARGET_MET, NO_RESOURCE, PAUSED, UPGRADING, STAFF_AWAY }
enum Train { AWAY, ARRIVING, LOADING, LEAVING }
## Seconds of each kind kept per facility: working, waiting for input, output full, short of staff, idle.
enum Stat { WORK, INPUT, OUTPUT, STAFF, IDLE }

const WORKER_NAMES := ["Ada", "Bram", "Cora", "Dag", "Elsie", "Finn", "Greta", "Hale", "Ines", "Jory", "Kit", "Lotte",
	"Milo", "Nell", "Odd", "Pia", "Quin", "Rhea", "Stig", "Tove", "Ulla", "Vern", "Wren", "Yann"]


class Facility:
	var motorized := false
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
	var input_wait_for := 0.0
	var site := 0
	var produced := 0
	## Recorded production and direct deliveries, keyed by catalogue IDs.
	var made_items := {}
	var contributions := {}
	var times := []
	var made := []
	var trip := 6.0
	var starved := false
	## A recycling plant's ticked goods, the batch on the fire, and what it has burned and earned.
	var scrap := []
	var fire := {}
	var burned := {}
	var salvage := 0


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
	# Lifted off the platform and still in a loader's hands.
	var loading := 0
	var progress := 0
	var filled := 0
	var site := 0
	var fresh := false
	## Full freights since the customer last improved the terms, and how often they have.
	var marks := 0
	var level := 0
	var extra_qty := 0
	var extra_price := 0
	## A telegram's own contract fields, and the freights left to answer it.
	var terms := {}
	var freights := 0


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
var freight_eastbound := false
var bridge_stage := 0
var chapter_done := false
var goal_index := 0
var flags := {}
var export_reserve := {}
var priority_order := ""
var route_mode := "mixed"
var branch_cargo := {}
var branch_last_delivery := {}
var siding_stock := {}
var siding_reserved := {}
var siding_incoming := {}
var branch_leg := 0
var branch_clock: float:
	get: return day_time
var locomotive_name := "Riverbend No. 1"
var locomotive_commissioned := false
var pending_trial := false
var trial_service := false
var powered_batches := 0
var regional_sites := {}
var lots_built := []
var stock := {}
var stock_reserved := {}
var store_incoming := {}
var targets := {}
var facilities := {}
var workers := []
var _workers_by_id := {}
var sites := {}
var orders := {}
var next_id := 1
var warehouse_id := 0

var terrain := PackedByteArray()
var reserved := PackedByteArray()
var tree_growth := PackedFloat32Array()
var tree_kind := PackedByteArray()
var tree_taken := {}
var _saplings := {}
var solid := PackedByteArray()
var occupancy := PackedInt32Array()
var wear := PackedFloat32Array()

var produced_total := {}
var delivered_total := {}
var made_ring := {}
var used_ring := {}
var full_orders := 0
var telegrams_filled := 0
var best_freight := 0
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
# Rebuilt with open deliveries. A new reservation or finished job expires both lists.
var _outputs_by_item := {}
var _facilities_with_output: Array[Facility] = []
var _store_door := Vector2.ZERO
var _second := 0.0
var _rng := RandomNumberGenerator.new()
var _last_placement := []
var _last_placement_error := ""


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
	_compute_demand()


func _load_world() -> void:
	var world := WorldGen.generate(seed_value)
	terrain = world["terrain"]
	reserved = world["reserved"]
	tree_growth = world["tree_growth"]
	_index_saplings()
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
	_index_lanes()


## Walkers prefer lanes that earlier trips have worn in. The weight follows from the wear
## alone, so a loaded depot routes its crew exactly as before.
func _index_lanes() -> void:
	for y in H:
		for x in W:
			_astar.set_point_weight_scale(Vector2i(x, y), _lane_weight(wear[y * W + x]))


static func _lane_weight(worn: float) -> float:
	return 1.0 + LANE_SPEED * (1.0 - floorf(worn * LANE_STEPS) / LANE_STEPS)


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
	_last_placement.clear()
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			solid[y * W + x] = 1 if value else 0
			_astar.set_point_solid(Vector2i(x, y), value)


func _open_bridge() -> void:
	_last_placement.clear()
	for x in range(WorldGen.RAILHEAD_X + 1, W):
		terrain[WorldGen.TRACK_Y * W + x] = WorldGen.TRACK
		_astar.set_point_solid(Vector2i(x, WorldGen.TRACK_Y), false)
	_prepare_regional_sites()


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
	return int(tier_def(store())["carry"]) + (4 if flags.has("tipper") else 0)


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


# --- The regional railway and permanent works ----------------------------------------------

func chapter_number() -> int:
	for number in range(4, 0, -1):
		if flags.has("chapter%d" % number):
			return number + 1
	return 1


func campaign_complete() -> bool:
	return flags.has("engine")


func project_stage(chapter: int) -> int:
	if chapter == 1:
		return bridge_stage
	var count := 0
	for contract: Dictionary in data.contracts:
		if int(contract.get("chapter", 1)) == chapter and contract["type"] == "project" and flags.has("c:" + contract["id"]):
			count += 1
	return count


func _first_building(type: String) -> Facility:
	for facility: Facility in facilities.values():
		if facility.built and facility.type == type:
			return facility
	return null


func regional_site(chapter: int) -> Vector2:
	if chapter == 5:
		var works := _first_building("engine_works")
		if works:
			return access_pos(works)
	if regional_sites.has(chapter):
		return regional_sites[chapter]
	return _preferred_site(chapter)


func _preferred_site(chapter: int) -> Vector2:
	for contract: Dictionary in data.contracts:
		if contract.get("chapter", 1) == chapter and contract.has("location"):
			var location: Array = contract["location"]
			return Vector2(location[0], location[1])
	return WorldGen.BRIDGE_SITE


func _prepare_regional_sites() -> void:
	for chapter in [2, 3, 4]:
		if not regional_sites.has(chapter):
			var preferred := _preferred_site(chapter)
			# An old depot may already own the preferred lot. Find the nearest free clearing.
			for radius in 40:
				for dy in range(-radius, radius + 1):
					for dx in range(-radius, radius + 1):
						if maxi(absi(dx), absi(dy)) != radius:
							continue
						var candidate := preferred + Vector2(dx, dy)
						if _free_regional_lot(candidate, chapter):
							regional_sites[chapter] = candidate
							break
					if regional_sites.has(chapter):
						break
				if regional_sites.has(chapter):
					break
		if regional_sites.has(chapter):
			var tile := Vector2i(regional_sites[chapter].floor())
			for y in range(tile.y - 3, tile.y + 1):
				for x in range(tile.x - 1, tile.x + 2):
					var index := y * W + x
					reserved[index] = 1
					tree_growth[index] = -1.0
			var raised := project_stage(chapter) > 0
			if raised:
				_clear_project_site(chapter, true)
			else:
				for site: Site in sites.values():
					if site.kind == "regional" and int(data.contract_index[site.contract]["chapter"]) == chapter:
						_clear_project_site(chapter, false)
						break


func _clear_project_site(chapter: int, raised: bool) -> void:
	if not regional_sites.has(chapter):
		return
	var door := Vector2i(regional_sites[chapter].floor())
	for y in range(maxi(0, door.y - 5), mini(H, door.y + 3)):
		for x in range(maxi(0, door.x - 3), mini(W, door.x + 4)):
			var index := y * W + x
			if occupancy[index] == 0 and not tree_taken.has(index):
				tree_growth[index] = -1.0
	if raised:
		_set_rect_solid(Rect2i(door + Vector2i(-1, -3), Vector2i(3, 2)), true)
		_refresh_worker_paths()


func _free_regional_lot(pos: Vector2, chapter: int) -> bool:
	var tile := Vector2i(pos.floor())
	if tile.x < 3 or tile.x >= W - 3 or tile.y < 5 or tile.y >= H - 2:
		return false
	if (chapter == 2) != (pos.x > WorldGen.BRIDGE_X1):
		return false
	for y in range(tile.y - 3, tile.y + 1):
		for x in range(tile.x - 1, tile.x + 2):
			var i := y * W + x
			if terrain[i] != WorldGen.GRASS or occupancy[i] != 0 or solid[i] != 0:
				return false
			if reserved[i] != 0 and not (chapter == 2 and y == WorldGen.TRACK_Y - 1):
				return false
	return true


func contract_site_pos(contract: Dictionary) -> Vector2:
	if contract["type"] == "research":
		var office := _first_building("drawing_office")
		return access_pos(office) if office else WorldGen.DEPOT_CENTER
	if contract.has("lot"):
		return lot_site_pos(int(contract["lot"]))
	return regional_site(int(contract.get("chapter", 1)))


func cmd_set_reserve(item: String, quantity: int) -> void:
	if data.items.has(item):
		export_reserve[item] = clampi(quantity, 0, MAX_TARGET)
		_requests_valid = false


func cmd_set_route(mode: String) -> bool:
	if not flags.has("siding") or mode not in ["mixed", "ore", "orchard"]:
		return false
	route_mode = mode
	return true


func branch_capacity() -> int:
	var capacity := 48 + (8 if flags.has("tipper") else 0)
	return capacity * (2 if flags.has("backhaul") else 1)


func branch_x() -> float:
	if branch_leg == 3:
		return RailTraffic.BRANCH_DEPOT_X
	return RailTraffic.branch_engine_x(branch_clock, regional_site(2).x)


func _branch_takes(item: String) -> bool:
	if not flags.has("siding"):
		return false
	return item in ["apples", "ore", "coal", "copper_ore"]


func _tick_branch() -> void:
	if branch_leg == 0 and branch_clock >= RailTraffic.BRANCH_DEPARTURE:
		branch_leg = 1
		if route_mode != "ore" and _first_building("orchard") != null:
			var allocation := branch_capacity() if route_mode == "orchard" else branch_capacity() / 2
			var needed := maxi(allocation - int(siding_stock.get("crates", 0)), 0)
			var ready := maxi(int(stock.get("crates", 0)) - int(stock_reserved.get("crates", 0)), 0)
			var empties := mini(needed, ready)
			if empties > 0:
				stock["crates"] -= empties
				branch_cargo["crates"] = empties
	elif branch_leg == 1 and branch_clock >= RailTraffic.BRANCH_ARRIVAL:
		branch_leg = 2
		if branch_cargo.has("crates"):
			siding_stock["crates"] = siding_stock.get("crates", 0) + branch_cargo["crates"]
		branch_cargo.clear()
		# A dedicated manifest fills from the chosen group first. Spare space accepts the other goods.
		var room := branch_capacity()
		var manifests := [["apples", "ore", "copper_ore", "coal"]]
		if route_mode == "ore":
			manifests = [["ore", "copper_ore", "coal"], ["apples"]]
		elif route_mode == "orchard":
			manifests = [["apples"], ["ore", "copper_ore", "coal"]]
		for manifest: Array in manifests:
			var loading := true
			while room > 0 and loading:
				loading = false
				for item in manifest:
					var ready: int = siding_stock.get(item, 0) - siding_reserved.get(item, 0)
					if room > 0 and ready > 0 and store_room(item) > 0:
						siding_stock[item] -= 1
						branch_cargo[item] = branch_cargo.get(item, 0) + 1
						room -= 1
						loading = true
	elif branch_leg == 2 and branch_clock >= RailTraffic.BRANCH_HOME:
		branch_leg = 3
		branch_last_delivery = branch_cargo.duplicate()
		for item in branch_cargo:
			stock[item] += branch_cargo[item]
		branch_cargo.clear()


func power_capacity() -> int:
	if not flags.has("first_current"):
		return 0
	return 2 + (4 if flags.has("substation") else 0) + (2 if flags.has("grid") else 0) + (4 if flags.has("feeders") else 0)


func power_used() -> int:
	var count := 0
	for facility: Facility in facilities.values():
		if facility.motorized or (facility.site != 0 and sites[facility.site].kind == "retrofit"):
			count += 1
	return count


func retrofit_error(facility: Facility) -> String:
	if not facility.built or data.facilities[facility.type]["kind"] != "maker":
		return "Choose a working production building"
	if facility.motorized:
		return "Motor already installed"
	if facility.site != 0:
		return "Finish the current construction first"
	if not flags.has("first_current"):
		return "Commission the powerhouse first"
	if power_used() >= power_capacity():
		return "All motor circuits are in use"
	return ""


func cmd_retrofit(facility_id: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or retrofit_error(facility) != "":
		return false
	var site := _add_site("retrofit", access_pos(facility), {"motors": 1}, 24.0)
	site.ref = facility_id
	facility.site = site.id
	return true


func cmd_remove_motor(facility_id: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or not facility.motorized or facility.site != 0:
		return false
	facility.motorized = false
	facility.outbuf["motors"] = facility.outbuf.get("motors", 0) + 1
	_refresh_demand()
	return true


func operating_speed(facility: Facility) -> float:
	var speed := float(tier_def(facility)["speed"])
	if facility.motorized:
		speed *= 2.0 if flags.has("efficient_drives") else 1.6
	match facility.type:
		"forge", "rolling_mill":
			if flags.has("forge_dies"):
				speed *= 1.35
		"weaving_shed":
			if flags.has("flying_shuttle"):
				speed *= 1.4
		"furnace":
			if flags.has("flux"):
				speed *= 1.35
		"machine_shop", "boiler_shop", "engine_works":
			if flags.has("jigs"):
				speed *= 1.4
	return speed


func cmd_name_locomotive(text: String) -> bool:
	var clean := text.replace("\n", " ").replace("\r", " ").replace("\t", " ").strip_edges().left(32)
	if not campaign_complete() or clean.is_empty():
		return false
	locomotive_name = clean
	return true


func cmd_commission_locomotive() -> bool:
	if not campaign_complete() or locomotive_commissioned:
		return false
	locomotive_commissioned = true
	return true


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
		branch_leg = 0
		_clear_telegrams()
		_receive_telegram()
		events.append({"type": "day", "day": day})
	if flags.has("siding"):
		_tick_branch()
	match train_phase:
		Train.AWAY:
			if day_time >= TRAIN_ARRIVES and train_day != day:
				train_day = day
				train_phase = Train.ARRIVING
				train_t = 0.0
				trial_service = pending_trial
				pending_trial = false
				events.append({"type": "train_coming"})
				if trial_service:
					events.append({"type": "trial_arriving"})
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
				if trial_service:
					trial_service = false
					flags["engine"] = true
					_refresh_unlocks()
					events.append({"type": "regional_chapter_done", "chapter": 5})


func seconds_to_train() -> float:
	if train_phase != Train.AWAY:
		return 0.0
	if train_day == day:
		return DAY_LENGTH - day_time + TRAIN_ARRIVES
	return maxf(TRAIN_ARRIVES - day_time, 0.0)


func freight_front() -> float:
	return _freight_front_ahead(0.0)


func _freight_front_ahead(seconds: float) -> float:
	var elapsed := train_t + seconds
	match train_phase:
		Train.ARRIVING:
			return RailTraffic.freight_arrival_x(elapsed / TRAIN_APPROACH)
		Train.LOADING:
			return RailTraffic.freight_departure_x((elapsed - TRAIN_DWELL) / TRAIN_LEAVE, chapter_done)
		Train.LEAVING:
			return RailTraffic.freight_departure_x(elapsed / TRAIN_LEAVE, freight_eastbound)
	return RailTraffic.FREIGHT_HIDDEN_X


func train_capacity() -> int:
	return wagons * (WAGON_CAPACITY + (10 if flags.has("train_brakes") else 0) + (20 if locomotive_commissioned else 0))


func train_load() -> int:
	var total := 0
	for order: Order in orders.values():
		total += order.loaded
	return total


func _depart() -> void:
	var total := 0
	var lines := []
	var filled := []
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if order.loaded <= 0:
			continue
		var item: String = contract["item"]
		var pay := 0
		var full := false
		delivered_total[item] = delivered_total.get(item, 0) + order.loaded
		if contract["type"] == "standing":
			pay = order.loaded * order_price(contract)
			full = order.loaded >= order_qty(contract)
			if full:
				pay = roundi(pay * FULL_ORDER_BONUS)
				order.filled += 1
				full_orders += 1
				var offered := growth_ready(order.id)
				order.marks += 1
				if not offered and growth_ready(order.id):
					events.append({"type": "customer_offer", "id": order.id})
		elif contract["type"] == "telegram":
			pay = order.loaded * int(contract["price"])
			order.progress += order.loaded
			full = order.progress >= int(contract["qty"])
			if full:
				pay += int(contract["reward"])
				filled.append(contract)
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
	var record := total > best_freight
	best_freight = maxi(best_freight, total)
	last_payout = {"day": day, "total": total, "lines": lines, "record": record}
	freight_eastbound = chapter_done
	train_phase = Train.LEAVING
	train_t = 0.0
	events.append({"type": "train_left", "total": total, "lines": lines, "record": record})
	for contract: Dictionary in filled:
		telegrams_filled += 1
		events.append({"type": "telegram_filled", "id": contract["id"], "client": contract["client"], "reward": contract["reward"]})
		_close_telegram(orders[contract["id"]])
	_age_telegrams()


# --- Customers -----------------------------------------------------------------------------

## Whether a regular customer is waiting to hear how their order should grow.
func growth_ready(order_id: String) -> bool:
	var order: Order = orders[order_id]
	return (data.contract_index[order_id]["type"] == "standing" and order.unlocked and not order.done
			and order.level < GROWTH_MARKS.size() and order.marks >= GROWTH_MARKS[order.level])


## What each growth offer adds: {"qty": units a freight, "price": dollars a unit}.
func growth_terms(order_id: String) -> Dictionary:
	var contract: Dictionary = data.contract_index[order_id]
	return {"qty": maxi(roundi(int(contract["qty"]) * GROWTH_QTY), 2), "price": maxi(roundi(int(contract["price"]) * GROWTH_PRICE), 1)}


## Answer a customer's offer with a bigger order ("volume") or a better rate ("rate").
func cmd_grow_order(order_id: String, choice: String) -> bool:
	if not orders.has(order_id) or not growth_ready(order_id) or choice not in ["volume", "rate"]:
		return false
	var order: Order = orders[order_id]
	var offer := growth_terms(order_id)
	if choice == "volume":
		order.extra_qty += offer["qty"]
	else:
		order.extra_price += offer["price"]
	order.level += 1
	order.marks = 0
	order.fresh = false
	_refresh_demand()
	events.append({"type": "customer_grown", "id": order_id, "choice": choice})
	return true


## Units of an item a day's shift can turn out with full crews, when every bench divides
## its time evenly between the products it is set to make.
func daily_capacity(item: String) -> float:
	var total := 0.0
	for recipe_id in data.recipes_for(item):
		if not recipe_unlocked(recipe_id):
			continue
		var recipe: Dictionary = data.recipes[recipe_id]
		for facility: Facility in facilities.values():
			if not facility.built or not data.facilities[facility.type].get("recipes", []).has(recipe_id):
				continue
			if data.facilities[facility.type]["kind"] == "gather":
				# Loggers spend most of a trip walking, whatever the speed of the saw.
				total += max_staff(facility) * int(tier_def(facility)["yield"]) * DAY_LENGTH / 16.0
			elif facility.enabled.has(recipe_id):
				total += (int(recipe["outputs"][item]) * max_staff(facility) * operating_speed(facility)
						* DAY_LENGTH / float(recipe["time"]) / facility.enabled.size())
	return total


func telegram_slots() -> int:
	if not flags.has("g:cottage"):
		return 0
	return 1 if chapter_number() == 1 else (2 if chapter_number() < 4 else 3)


## A wire arrives overnight, for something the valley has already shown it can make.
func _receive_telegram() -> void:
	var open := 0
	var slot: Order = null
	var taken := {}
	for contract: Dictionary in data.contracts:
		if contract["type"] != "telegram":
			continue
		var order: Order = orders[contract["id"]]
		if not order.terms.is_empty():
			taken[order.terms["item"]] = true
			if order.unlocked:
				open += 1
		elif slot == null:
			slot = order
	if slot == null or open >= telegram_slots() or _rng.randf() > TELEGRAM_CHANCE:
		return
	var candidates := []
	for wire: Dictionary in data.telegrams:
		var item: String = wire["item"]
		if not taken.has(item) and produced_total.get(item, 0) >= 5 and daily_capacity(item) >= 3.0:
			# Newer goods come up more often, but nobody forgets the sawmill.
			for weight in 3 if int(data.items[item].get("chapter", 1)) == chapter_number() else 1:
				candidates.append(wire)
	if candidates.is_empty():
		return
	var wire: Dictionary = candidates[_rng.randi_range(0, candidates.size() - 1)]
	var freights := _rng.randi_range(2, 3)
	var share := _rng.randf_range(0.4, 0.75)
	var qty := roundi(minf(daily_capacity(wire["item"]) * share, train_capacity() * 0.4) * freights)
	qty = maxi(qty, 2) if qty < 12 else snappedi(qty, 5)
	var price := ceili(float(data.items[wire["item"]]["value"]) * 1.2)
	slot.terms = {"title": wire["title"], "client": wire["client"], "blurb": wire["text"], "item": wire["item"], "qty": qty,
		"price": price, "reward": maxi(snappedi(roundi(qty * price * TELEGRAM_BONUS), 5), 25), "chapter": chapter_number()}
	slot.freights = freights
	slot.unlocked = true
	slot.fresh = true
	slot.progress = 0
	_apply_telegram(slot)
	events.append({"type": "telegram_new", "id": slot.id})


## A telegram's contract is written fresh each time. Everything downstream reads the
## same fields it would for any other order.
func _apply_telegram(order: Order) -> void:
	var contract: Dictionary = data.contract_index[order.id]
	for field in ["title", "client", "blurb", "item", "qty", "price", "reward", "chapter"]:
		contract.erase(field)
	contract.merge(order.terms)


## Turning a wire down frees the operator for the next one.
func cmd_decline_telegram(order_id: String) -> bool:
	if not orders.has(order_id) or data.contract_index[order_id]["type"] != "telegram" or not orders[order_id].unlocked:
		return false
	_close_telegram(orders[order_id])
	_refresh_demand()
	return true


func _close_telegram(order: Order) -> void:
	order.unlocked = false
	order.active = false
	order.fresh = false
	if priority_order == order.id:
		priority_order = ""


## Each departure uses up one of the freights a telegram allowed. A lapsed wire costs
## nothing: goods already shipped were paid for and the rest go back to the warehouse.
func _age_telegrams() -> void:
	for contract: Dictionary in data.contracts:
		if contract["type"] != "telegram":
			continue
		var order: Order = orders[contract["id"]]
		if not order.unlocked:
			continue
		order.freights -= 1
		if order.freights <= 0:
			if order.active:
				events.append({"type": "telegram_lapsed", "id": order.id, "client": contract["client"], "progress": order.progress})
			_close_telegram(order)
	_refresh_demand()


## A slot is free again once nothing on the platform or in anyone's hands belongs to it.
func _clear_telegrams() -> void:
	for contract: Dictionary in data.contracts:
		if contract["type"] != "telegram":
			continue
		var order: Order = orders[contract["id"]]
		if order.unlocked or order.terms.is_empty() or order.staged + order.incoming + order.reserved + order.loading + order.loaded > 0:
			continue
		order.terms = {}
		order.progress = 0
		_apply_telegram(order)
		_requests_valid = false


# --- Demand and recipes --------------------------------------------------------------------

## Player commands may change stock or requests while the clock is paused.
func _refresh_demand() -> void:
	_requests_valid = false
	_compute_demand()


func _compute_demand() -> void:
	_available.clear()
	_demand.clear()
	for item in stock:
		_available[item] = stock[item]
	for pile in [siding_stock, branch_cargo]:
		for item in pile:
			_available[item] = _available.get(item, 0) + pile[item]
	# Stock still counts toward its target while a hauler takes it to the warehouse.
	for worker: Worker in workers:
		if worker.carry_qty > 0 and worker.job.get("kind") == "haul" and worker.job["dst"][0] in ["store", "siding"]:
			_available[worker.carry_item] = _available.get(worker.carry_item, 0) + worker.carry_qty
	for facility: Facility in facilities.values():
		for item in facility.outbuf:
			_available[item] = _available.get(item, 0) + facility.outbuf[item]
		if _wants_inputs(facility):
			var inputs: Dictionary = data.recipes[facility.recipe]["inputs"]
			for item in inputs:
				var missing: int = _input_want(facility, item) - facility.inbuf.get(item, 0) - facility.incoming.get(item, 0) - _yard_stock(facility, item)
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
			var missing := _order_stage_missing(contract)
			if missing > 0:
				_demand[contract["item"]] = _demand.get(contract["item"], 0) + missing


## The quantity a customer currently takes, including any growth they have agreed.
func order_qty(contract: Dictionary) -> int:
	return int(contract["qty"]) + orders[contract["id"]].extra_qty


func order_price(contract: Dictionary) -> int:
	return int(contract.get("price", 0)) + orders[contract["id"]].extra_price


## Units of this order wanted on the next freight.
func order_need(contract: Dictionary) -> int:
	if contract["type"] == "standing":
		return order_qty(contract)
	return maxi(int(contract["qty"]) - orders[contract["id"]].progress, 0)


## Units still to stage for an order. Standing orders refill the platform for
## the next freight while the current one is aboard; special contracts carry
## progress over, so their aboard and in-transit cargo still counts.
func _order_stage_missing(contract: Dictionary) -> int:
	var order: Order = orders[contract["id"]]
	var assigned: int = order.staged + order.incoming
	if contract["type"] != "standing":
		assigned += order.loaded + order.loading
	return maxi(order_need(contract) - assigned, 0)


func available(item: String) -> int:
	return _available.get(item, 0)


func demand(item: String) -> int:
	return _demand.get(item, 0)


func wanted(item: String) -> bool:
	return target_shortfall(item) > 0


## How many more units the workshops need to make for open requests and the stock target.
func target_shortfall(item: String) -> int:
	return maxi(int(targets.get(item, 0)) + demand(item) - _supply(item), 0)


func _supply(item: String) -> int:
	var supply: int = _available.get(item, 0)
	if item == "crates":
		# Boxes on the orchard side of the bridge are committed to the next crop.
		supply -= siding_stock.get(item, 0) + branch_cargo.get(item, 0)
	return supply


## Units nobody has a use for: beyond the stock target, the freight reserve and every open request.
func surplus(item: String) -> int:
	var spare := _supply(item) - demand(item) - maxi(int(targets.get(item, 0)), int(export_reserve.get(item, 0)))
	for worker: Worker in workers:
		var job := worker.job
		# A booked load still counts as stock until the hauler picks it up.
		if (job.get("kind") == "haul" and job["item"] == item and job["phase"] == 0
				and job["src"][0] in ["store", "out", "siding"] and not job["dst"][0] in ["store", "siding"]):
			spare -= job["qty"]
	return maxi(spare, 0)


func recipe_unlocked(recipe: String) -> bool:
	return has_flags(data.recipes[recipe]["requires"])


func has_flags(required: Array) -> bool:
	for flag in required:
		if not flags.has(flag):
			return false
	return true


func _input_want(facility: Facility, item: String) -> int:
	var per_cycle: int = data.recipes[facility.recipe]["inputs"][item]
	# Keep a deep bench buffer so a delivery can arrive before the next batch is due.
	return per_cycle * (INPUT_BUFFER_CYCLES + (facility.tier - 1) * INPUT_BUFFER_TIER_CYCLES)


func _wants_inputs(facility: Facility) -> bool:
	return facility.built and not facility.paused and facility.staff_target > 0 and facility.enabled.has(facility.recipe)


## Inputs for the batch in progress were consumed when work started. Haulers
## can collect leftovers that no other enabled recipe still needs.
func _release_unused_inputs(facility: Facility) -> void:
	for item in facility.inbuf:
		var count: int = facility.inbuf[item]
		if count <= 0:
			continue
		var needed := facility.scrap.has(item)
		for recipe in facility.enabled:
			if data.recipes[recipe]["inputs"].has(item):
				needed = true
				break
		if not needed:
			facility.inbuf[item] = 0
			facility.outbuf[item] = facility.outbuf.get(item, 0) + count
			_requests_valid = false


func _yard_stock(facility: Facility, item: String) -> int:
	return maxi(int(facility.outbuf.get(item, 0)) - int(facility.reserved.get(item, 0)), 0)


func _inputs_obtainable(facility: Facility, recipe: Dictionary) -> bool:
	for item in recipe["inputs"]:
		var supplied: int = facility.inbuf.get(item, 0) + facility.incoming.get(item, 0)
		if supplied + available(item) < recipe["inputs"][item]:
			return false
	return true


## Take the next recipe due that makes something wanted, has room for it and can get its
## materials. A product with a full rack loses its turn, so it never holds up the others.
func _choose_recipe(facility: Facility) -> void:
	var recipes: Array = data.facilities[facility.type]["recipes"]
	var start := recipes.find(facility.last_completed_recipe) + 1
	var best := -1
	facility.recipe = ""
	for offset in recipes.size():
		var recipe_id: String = recipes[(start + offset) % recipes.size()]
		if not facility.enabled.has(recipe_id) or not recipe_unlocked(recipe_id):
			continue
		var recipe: Dictionary = data.recipes[recipe_id]
		var requested := false
		for item in recipe["outputs"]:
			if wanted(item):
				requested = true
				break
		if not requested:
			continue
		# If every recipe is held up, request inputs for the first one due that has room.
		var rank := 0
		if _has_room(facility, recipe):
			rank = 2 if _inputs_obtainable(facility, recipe) else 1
		if rank > best:
			best = rank
			facility.recipe = recipe_id
		if rank == 2:
			return


# --- Facilities ----------------------------------------------------------------------------

func _stat(facility: Facility, kind: int) -> void:
	facility.times[kind][stat_slot] += DT


## Every product has a rack of its own in the output yard, and each holds this many.
func out_capacity(facility: Facility) -> int:
	return int(tier_def(facility).get("buffer", 12))


## Unused ingredients awaiting pickup don't occupy finished product racks.
func rack_full(facility: Facility, item: String) -> bool:
	return (data.facilities[facility.type]["products"].has(item)
			and int(facility.outbuf.get(item, 0)) >= out_capacity(facility))


## Whether a batch has somewhere to put a product the valley wants. By-products and
## returned containers stack beside the racks and never stop the main line.
func _has_room(facility: Facility, recipe: Dictionary) -> bool:
	for item in recipe["outputs"]:
		if wanted(item) and not rack_full(facility, item):
			return true
	return false


## Full racks worth clearing: the ones holding up wanted goods, or any at all once the
## crew has met its targets.
func full_racks(facility: Facility) -> Array:
	var racks := []
	for item in facility.outbuf:
		if rack_full(facility, item) and (facility.status == Status.TARGET_MET or wanted(item)):
			racks.append(item)
	return racks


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
	if def["kind"] in ["store", "office"]:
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
	if def["kind"] == "recycler":
		_tick_recycler(facility, def["burns"])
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
		if not _has_room(facility, recipe):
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
		if not _has_room(facility, recipe):
			facility.status = Status.OUTPUT_FULL
			facility.blocked_for += DT
			_stat(facility, Stat.OUTPUT)
			return
		for item in recipe["inputs"]:
			var short := maxi(int(recipe["inputs"][item]) - int(facility.inbuf.get(item, 0)), 0)
			if short > _yard_stock(facility, item):
				if facility.status != Status.WAIT_INPUT:
					facility.input_wait_for = 0.0
				facility.status = Status.WAIT_INPUT
				facility.wait_item = item
				facility.blocked_for += DT
				facility.input_wait_for += DT
				_stat(facility, Stat.INPUT)
				return
	var present := _present_staff(facility)
	if present == 0:
		facility.status = Status.STAFF_AWAY
		facility.blocked_for = 0.0
		_stat(facility, Stat.STAFF)
		return
	if facility.progress <= 0.0:
		for item in recipe["inputs"]:
			# Wire can go straight from the draw bench to the winding table. A load
			# already reserved by a hauler stays in the yard for its destination.
			var delivered := mini(int(facility.inbuf.get(item, 0)), int(recipe["inputs"][item]))
			facility.inbuf[item] = int(facility.inbuf.get(item, 0)) - delivered
			var from_yard: int = recipe["inputs"][item] - delivered
			if from_yard > 0:
				facility.outbuf[item] -= from_yard
			_count(used_ring, item, recipe["inputs"][item])
		facility.progress = 0.0001
	facility.status = Status.WORKING
	facility.blocked_for = 0.0
	_stat(facility, Stat.WORK)
	facility.progress += DT * operating_speed(facility) * present / float(recipe["time"])
	if facility.progress >= 1.0:
		facility.progress = 0.0
		facility.last_completed_recipe = facility.recipe
		if facility.motorized:
			powered_batches += 1
		for item in recipe["outputs"]:
			_produce(facility, item, recipe["outputs"][item])
		# Empty shipping containers re-enter the haul network. They keep their original
		# manufacturing history and do not count as newly produced joinery.
		for item in recipe.get("returns", {}):
			facility.outbuf[item] = facility.outbuf.get(item, 0) + recipe["returns"][item]


## Burn the ticked goods a batch at a time. The crew brings them in between batches, and
## each good comes off the list once only the stock the valley wants is left.
func _tick_recycler(facility: Facility, burns: Dictionary) -> void:
	for item in facility.scrap.duplicate():
		if surplus(item) <= 0 and facility.inbuf.get(item, 0) <= 0 and facility.incoming.get(item, 0) <= 0:
			facility.scrap.erase(item)
			events.append({"type": "burn_done", "facility": facility.id, "item": item})
	var next := ""
	for item in facility.inbuf:
		if facility.inbuf[item] > 0:
			next = item
			break
	if facility.fire.is_empty() and next == "":
		if facility.staff.is_empty() and not facility.scrap.is_empty():
			facility.status = Status.NO_STAFF
			facility.blocked_for += DT
			_stat(facility, Stat.STAFF)
		elif _count_values(facility.incoming) > 0:
			facility.status = Status.STAFF_AWAY
			facility.blocked_for = 0.0
			_stat(facility, Stat.STAFF)
		else:
			facility.status = Status.TARGET_MET
			facility.blocked_for += DT
			_stat(facility, Stat.IDLE)
		return
	if facility.staff.is_empty():
		facility.status = Status.NO_STAFF
		facility.blocked_for += DT
		_stat(facility, Stat.STAFF)
		return
	var present := _present_staff(facility)
	if present == 0:
		facility.status = Status.STAFF_AWAY
		facility.blocked_for = 0.0
		_stat(facility, Stat.STAFF)
		return
	if facility.fire.is_empty():
		var load := mini(facility.inbuf[next], int(burns["batch"]))
		facility.inbuf[next] -= load
		facility.fire = {"item": next, "qty": load}
		facility.progress = 0.0
		_count(used_ring, next, load)
	facility.status = Status.WORKING
	facility.blocked_for = 0.0
	_stat(facility, Stat.WORK)
	var qty: int = facility.fire["qty"]
	facility.progress += DT * operating_speed(facility) * present / (qty * float(burns["seconds"]))
	if facility.progress < 1.0:
		return
	var item: String = facility.fire["item"]
	var pay := maxi(1, roundi(int(data.items[item]["value"]) * qty * float(burns["payout"])))
	facility.progress = 0.0
	facility.fire = {}
	facility.made[stat_slot] += qty
	facility.burned[item] = facility.burned.get(item, 0) + qty
	facility.salvage += pay
	money += pay
	earned_total += pay
	events.append({"type": "burned", "facility": facility.id, "item": item, "qty": qty, "pay": pay, "pos": facility_center(facility)})


static func _count_values(buffer: Dictionary) -> int:
	var total := 0
	for item in buffer:
		total += int(buffer[item])
	return total


func _produce(facility: Facility, item: String, amount: int) -> void:
	facility.outbuf[item] = facility.outbuf.get(item, 0) + amount
	_requests_valid = false
	facility.produced += amount
	facility.made_items[item] = facility.made_items.get(item, 0) + amount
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
	return _workers_by_id.get(id)


# --- Workers -------------------------------------------------------------------------------

func _spawn_worker(pos: Vector2) -> Worker:
	var worker := Worker.new()
	worker.id = next_id
	next_id += 1
	worker.name = WORKER_NAMES[(worker.id * 7 + seed_value) % WORKER_NAMES.size()]
	worker.pos = pos
	workers.append(worker)
	_workers_by_id[worker.id] = worker
	return worker


func _go(worker: Worker, target: Vector2) -> void:
	var from := Vector2i(worker.pos.floor()).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var to := Vector2i(target.floor()).clamp(Vector2i.ZERO, Vector2i(W - 1, H - 1))
	var points := PackedVector2Array()
	if _astar.is_point_solid(from):
		from = _nearest_walkable(from)
		points.append(Vector2(from) + Vector2(0.5, 0.5))
	if _astar.is_point_solid(to):
		to = _nearest_walkable(to)
		target = Vector2(to) + Vector2(0.5, 0.5)
	if from != to:
		var cells := _astar.get_point_path(from, to)
		if cells.is_empty():
			_abort_job(worker)
			worker.path = PackedVector2Array()
			worker.path_i = 0
			worker.think = 3.0
			return
		for i in range(1, cells.size() - 1):
			points.append(cells[i])
	points.append(target)
	worker.path = points
	worker.path_i = 0
	worker.at_post = false


func _nearest_walkable(tile: Vector2i) -> Vector2i:
	for radius in range(1, 5):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				var cell := tile + Vector2i(dx, dy)
				if _astar.is_in_boundsv(cell) and not _astar.is_point_solid(cell):
					return cell
	return tile


func _refresh_worker_paths() -> void:
	# A construction crew may enclose a tile that was open when a worker set off.
	for worker: Worker in workers:
		for i in range(worker.path_i, worker.path.size()):
			if _astar.is_point_solid(Vector2i(worker.path[i].floor())):
				_go(worker, worker.path[-1])
				break


func _advance(worker: Worker) -> void:
	var speed := walk_speed() * (1.5 if worker.hurry else 1.0)
	var here := Vector2i(worker.pos.floor())
	if here.x >= 0 and here.y >= 0 and here.x < W and here.y < H:
		speed *= 1.0 + LANE_SPEED * wear[here.y * W + here.x]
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
		var before := wear[index]
		wear[index] = minf(before + DT * 0.012, 1.0)
		if floorf(before * LANE_STEPS) != floorf(wear[index] * LANE_STEPS):
			_astar.set_point_weight_scale(tile, _lane_weight(wear[index]))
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


func _clears_rack(job: Dictionary, facility: Facility, racks: Array) -> bool:
	return job.get("src") == ["out", facility.id] and racks.has(job["item"])


## The next load of ticked goods for a recycling plant. Its own crew does the fetching, so
## clearing out a surplus never takes haulers away from the workshops.
func _scrap_errand(worker: Worker, facility: Facility) -> Dictionary:
	if facility.paused or facility.scrap.is_empty():
		return {}
	var waiting := _count_values(facility.inbuf)
	if waiting + _count_values(facility.incoming) >= 2 * int(data.facilities[facility.type]["burns"]["batch"]):
		return {}
	if waiting > 0 or not facility.fire.is_empty():
		# Somebody has to stay and feed the fire.
		var tended := false
		for id in facility.staff:
			var other := worker_by_id(id)
			tended = tended or (other != worker and other.at_post and other.job.is_empty())
		if not tended:
			return {}
	# Another hauler may have picked up a load since the start of this tick.
	_compute_demand()
	_requests()
	for item in facility.scrap:
		var spare := surplus(item)
		if spare <= 0:
			continue
		var source := _best_source(item, access_pos(facility), worker.pos, facility.id)
		if not source.is_empty() and source["avail"] > 0:
			return {"kind": "haul", "item": item, "qty": mini(mini(source["avail"], spare), carry_capacity()),
				"src": source["src"], "dst": ["in", facility.id], "phase": 0}
	return {}


func _operator_errand(worker: Worker, facility: Facility) -> Dictionary:
	var recycler: bool = data.facilities[facility.type]["kind"] == "recycler"
	if not recycler and facility.status not in [Status.OUTPUT_FULL, Status.WAIT_INPUT, Status.TARGET_MET]:
		return {}
	worker.think -= DT
	if worker.think > 0.0:
		return {}
	if recycler:
		worker.think = 0.6
		var load := _scrap_errand(worker, facility)
		if not load.is_empty():
			return load
	# A stock target or missing input can mask a full rack. Check the actual
	# racks, since another worker may also have picked up a load this tick.
	var racks := full_racks(facility)
	if not racks.is_empty():
		worker.think = 0.6
		var booked := {}
		for id in facility.staff:
			var job := worker_by_id(id).job
			if _clears_rack(job, facility, racks) and job["phase"] == 0:
				booked[job["item"]] = booked.get(job["item"], 0) + job["qty"]
		# Keep coworkers at the bench if the pickup will make room to work.
		for item in booked:
			if facility.outbuf[item] - booked[item] < out_capacity(facility):
				return {}
		var errand := _find_job(worker, facility)
		if facility.status == Status.OUTPUT_FULL or _clears_rack(errand, facility, racks):
			return errand
	var waiting := facility.status == Status.WAIT_INPUT and facility.blocked_for > 1.5
	var spare := facility.status == Status.TARGET_MET and facility.blocked_for > 4.0
	if waiting or spare:
		worker.think = 0.6
		return _find_job(worker, null)
	return {}


func _tick_operator(worker: Worker, facility: Facility) -> void:
	var def: Dictionary = data.facilities[facility.type]
	# A crew raises its own upgrade once the materials are in.
	if facility.site != 0:
		var site: Site = sites[facility.site]
		if _site_ready(site) and site.labor_done < site.labor and _builders(site.id) < 3:
			_start_job(worker, {"kind": "build", "site": site.id})
			return
	var errand := _operator_errand(worker, facility)
	if not errand.is_empty():
		_start_job(worker, errand)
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
	worker.anim = "work" if facility.status == Status.WORKING and def["kind"] in ["maker", "recycler"] else "idle"
	if worker.anim == "work":
		worker.timer += DT
		if worker.timer >= 1.1:
			worker.timer = 0.0
			events.append({"type": "work", "facility": facility.id, "pos": worker.pos, "kind": facility.type, "tier": facility.tier})


## Count mature trees loggers could take after clearing a proposed camp's yard.
func trees_in_reach(type: String, tile: Vector2i) -> int:
	var size: int = data.facilities[type]["size"]
	var radius: int = data.facilities[type]["radius"]
	var footprint := Rect2i(tile, Vector2i.ONE * size)
	var centre := Vector2(tile) + Vector2.ONE * size * 0.5
	var count := 0
	for y in range(maxi(int(centre.y) - radius, 0), mini(int(centre.y) + radius + 1, H)):
		for x in range(maxi(int(centre.x) - radius, 0), mini(int(centre.x) + radius + 1, W)):
			if tree_growth[y * W + x] < 1.0 or footprint.has_point(Vector2i(x, y)):
				continue
			if _tree_in_range(x, y, centre, radius):
				count += 1
	return count


func _tree_in_range(x: int, y: int, centre: Vector2, radius: int) -> bool:
	var spot := Vector2(x + 0.5, y + 0.5)
	return (not tree_taken.has(y * W + x) and spot.distance_squared_to(centre) <= radius * radius
			and (chapter_done or spot.x <= WorldGen.river_center(spot.y)))


func _find_tree(facility: Facility, worker: Worker) -> int:
	var radius: int = int(data.facilities[facility.type]["radius"])
	var centre := facility_center(facility)
	var best := -1
	var best_score := INF
	for y in range(maxi(int(centre.y) - radius, 0), mini(int(centre.y) + radius + 1, H)):
		for x in range(maxi(int(centre.x) - radius, 0), mini(int(centre.x) + radius + 1, W)):
			var index := y * W + x
			if tree_growth[index] < 1.0 or not _tree_in_range(x, y, centre, radius):
				continue
			var spot := Vector2(x + 0.5, y + 0.5)
			var score := spot.distance_to(centre) + spot.distance_to(worker.pos) * 0.3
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
				if job["dst"][0] == "train":
					orders[job["dst"][1]].loading += taken
				worker.carry_item = job["item"]
				worker.carry_qty = taken
				events.append({"type": "pickup", "pos": worker.pos, "item": job["item"]})
				_go(worker, _point(job["dst"]))
			else:
				_give(job["dst"], job["item"], job["qty"], job["src"][1] if job["src"][0] == "out" else 0)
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
			if job["phase"] < 2 and tree_growth[tile] < 0.0:
				# A crew cleared the tree for a new yard while the logger was on the way.
				_abort_job(worker)
				return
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
					_saplings[tile] = true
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
			elif job["dst"][0] == "train":
				var order: Order = orders[job["dst"][1]]
				order.loading = maxi(0, order.loading - int(job["qty"]))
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
		"siding":
			return regional_site(2)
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
		"siding":
			siding_reserved[item] = maxi(siding_reserved.get(item, 0) + amount, 0)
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
		"siding":
			siding_incoming[item] = maxi(siding_incoming.get(item, 0) + amount, 0)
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
		"siding":
			taken = mini(amount, siding_stock.get(item, 0))
			siding_stock[item] = siding_stock.get(item, 0) - taken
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


func _give(endpoint: Array, item: String, amount: int, producer_id: int = 0) -> void:
	_unpromise(endpoint, item, amount)
	match endpoint[0]:
		"siding":
			siding_stock[item] = siding_stock.get(item, 0) + amount
			return
		"in":
			var facility: Facility = facilities.get(endpoint[1])
			if facility != null:
				facility.inbuf[item] = facility.inbuf.get(item, 0) + amount
				# The recipe might have been switched off while the cart was on its way.
				_release_unused_inputs(facility)
				return
		"site":
			var site: Site = sites.get(endpoint[1])
			if site != null:
				site.delivered[item] = site.delivered.get(item, 0) + amount
				if site.contract != "" and facilities.has(producer_id):
					var producer: Facility = facilities[producer_id]
					if producer.made_items.has(item):
						var delivery: Dictionary = producer.contributions.get(site.contract, {})
						delivery[item] = delivery.get(item, 0) + amount
						producer.contributions[site.contract] = delivery
				return
		"stage":
			var order: Order = orders[endpoint[1]]
			if order.active:
				order.staged += amount
				return
		"train":
			var order: Order = orders[endpoint[1]]
			order.loading = maxi(0, order.loading - amount)
			var loaded := clampi(train_capacity() - train_load(), 0, amount) if train_phase == Train.LOADING else 0
			order.staged += amount - loaded
			if loaded > 0:
				order.loaded += loaded
				events.append({"type": "loaded", "order": order.id, "item": item})
			return
	stock[item] = stock.get(item, 0) + amount


func store_room(item: String) -> int:
	return store_capacity() - stock.get(item, 0) - store_incoming.get(item, 0) - (branch_cargo.get(item, 0) if branch_leg == 2 else 0)


func siding_room(facility: Facility, item: String) -> int:
	if facility.tile.x <= WorldGen.BRIDGE_X1 or not _branch_takes(item):
		return 0
	return maxi(2 * branch_capacity() - int(siding_stock.get(item, 0)) - int(siding_incoming.get(item, 0)), 0)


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
	_outputs_by_item.clear()
	_facilities_with_output.clear()
	_store_door = access_pos(store())
	for facility: Facility in facilities.values():
		var has_output := false
		for item: String in facility.outbuf:
			if int(facility.outbuf[item]) <= int(facility.reserved.get(item, 0)):
				continue
			if not _outputs_by_item.has(item):
				_outputs_by_item[item] = []
			_outputs_by_item[item].append(facility)
			has_output = true
		if has_output:
			_facilities_with_output.append(facility)
		if not _wants_inputs(facility):
			continue
		var inputs: Dictionary = data.recipes[facility.recipe]["inputs"]
		for item in inputs:
			var have: int = facility.inbuf.get(item, 0) + facility.incoming.get(item, 0) + _yard_stock(facility, item)
			var missing: int = _input_want(facility, item) - have
			if missing <= 0:
				continue
			# A facility's own needs come before the export platform. Low or
			# empty benches become urgent deliveries ahead of routine freight.
			var rank := JOB_INPUT
			var prio := 60.0 + (facility.priority - 1) * 12.0
			if have <= 0:
				prio += 40.0
				rank = JOB_URGENT
			elif have < inputs[item] * 3:
				prio += 24.0
				rank = JOB_URGENT
			list.append({"dst": ["in", facility.id], "pos": access_pos(facility), "item": item, "qty": missing, "prio": prio, "rank": rank})
	for site: Site in sites.values():
		# Capital works draw materials ahead of routine freight. A civic project is large
		# enough to starve every bench, so it waits behind an empty one.
		var prio := 78.0
		# The depot's own jobs need a handful of parts and pay back from the day they open.
		# A hungry workshop must not eat the ten boards its new neighbour is waiting for.
		if site.kind in ["build", "retrofit"]:
			prio = 130.0
		elif site.kind in ["upgrade", "research"]:
			prio = 118.0
		for item in site.needs:
			var missing: int = site.needs[item] - site.delivered.get(item, 0) - site.incoming.get(item, 0)
			if missing > 0:
				list.append({"dst": ["site", site.id], "pos": site.pos, "item": item, "qty": missing, "prio": prio})
	var room := train_capacity()
	# A reopened order may still have cargo on the platform when other customers
	# have claimed its original wagon space. Count each assigned loader once.
	var loading_room := room
	for order: Order in orders.values():
		room -= order.loaded + order.loading
		loading_room -= order.loaded + order.loading
		if order.active:
			room -= order.staged + order.incoming
	if train_phase == Train.LOADING:
		for worker: Worker in workers:
			var job := worker.job
			if job.get("kind") == "haul" and job["phase"] == 0 and job["dst"][0] == "train":
				loading_room -= job["qty"]
	var soon := train_phase != Train.AWAY or (train_day != day and day_time > TRAIN_ARRIVES - 40.0)
	for contract: Dictionary in data.contracts:
		var order: Order = orders[contract["id"]]
		if not contract.has("item"):
			continue
		if order.active:
			var missing: int = mini(_order_stage_missing(contract), room)
			var dispatch_bonus := 27.0 if order.id == priority_order else 0.0
			if contract["type"] == "standing" and export_reserve.get(contract["item"], 0) > 0:
				missing = mini(missing, _saleable_stock(contract["item"]))
			if missing > 0:
				# _start_job books space for an actual pickup and expires this list.
				# An unfilled order on paper alone must never block ready goods.
				list.append({"dst": ["stage", order.id], "pos": stage_pos(order.id), "item": contract["item"],
					"qty": missing, "prio": (57.0 if soon else 50.0) + dispatch_bonus})
			var load_remaining := maxi(order_need(contract) - order.loaded - order.loading, 0)
			if train_phase == Train.LOADING and loading_room > 0 and order.staged - order.reserved > 0 and load_remaining > 0:
				list.append({"dst": ["train", order.id], "pos": load_pos(order.id), "item": contract["item"],
					"qty": mini(mini(loading_room, order.staged - order.reserved), load_remaining), "prio": 90.0 + dispatch_bonus, "src": ["stage", order.id],
					"src_pos": stage_pos(order.id), "hurry": true})
		elif order.staged - order.reserved > 0 and store_room(contract["item"]) > 0:
			# The order was switched off. Bring its goods back from the platform.
			list.append({"dst": ["store", 0], "pos": _store_door, "item": contract["item"],
				"qty": mini(order.staged - order.reserved, store_room(contract["item"])), "prio": 35.0,
				"src": ["stage", order.id], "src_pos": stage_pos(order.id)})
	_requests_cache = list
	_requests_valid = true
	return list


func _best_source(item: String, dst_pos: Vector2, from: Vector2, skip_facility: int, bulk_refill := false) -> Dictionary:
	var best := {}
	var best_cost := INF
	var east := dst_pos.x > WorldGen.BRIDGE_X1
	# A new orchard can still receive its construction boxes by road. Once the
	# packing shed is working, its eastbound empties follow the selected service.
	var uses_crate_train: bool = east and item == "crates" and skip_facility != 0 and facilities[skip_facility].type == "orchard" and flags.has("siding") and route_mode != "ore"
	var in_store: int = stock.get(item, 0) - stock_reserved.get(item, 0)
	if in_store > 0 and not uses_crate_train:
		var pos := _store_door
		best = {"src": ["store", 0], "pos": pos, "avail": in_store}
		best_cost = from.distance_to(pos) + pos.distance_to(dst_pos)
	# Let haulers cross the bridge for low benches and orders when the depot
	# runs dry. Leave routine buffer refills to the branch train.
	var branch_goods := dst_pos.x < WorldGen.BRIDGE_X0 and _branch_takes(item)
	var by_road := branch_goods and not bulk_refill and in_store <= 0
	var at_siding: int = siding_stock.get(item, 0) - siding_reserved.get(item, 0)
	if at_siding > 0 and (east or by_road):
		var pos := regional_site(2)
		var cost := from.distance_to(pos) + pos.distance_to(dst_pos)
		if cost < best_cost:
			best = {"src": ["siding", 0], "pos": pos, "avail": at_siding}
			best_cost = cost
	for facility: Facility in _outputs_by_item.get(item, []):
		if facility.id == skip_facility:
			continue
		if uses_crate_train and facility.tile.x <= WorldGen.BRIDGE_X1:
			continue
		var ready: int = facility.outbuf.get(item, 0) - facility.reserved.get(item, 0)
		if ready <= 0:
			continue
		if branch_goods and not by_road and facility.tile.x > WorldGen.BRIDGE_X1:
			continue
		var pos := access_pos(facility)
		var cost := from.distance_to(pos) + pos.distance_to(dst_pos)
		if cost < best_cost:
			best_cost = cost
			best = {"src": ["out", facility.id], "pos": pos, "avail": ready}
	return best


func _saleable_stock(item: String) -> int:
	var total: int = stock.get(item, 0) - stock_reserved.get(item, 0)
	for facility: Facility in facilities.values():
		total += int(facility.outbuf.get(item, 0)) - int(facility.reserved.get(item, 0))
	return maxi(total - int(export_reserve.get(item, 0)), 0)


## The best job for a worker. Free haulers take the closest job within a short
## radius. Otherwise urgent inputs and critical work come first, followed by
## routine input deliveries, urgent output clearing and ordinary jobs. Operators
## blocked by full racks supply low benches directly, then store their own products.
func _find_job(worker: Worker, clear_output: Facility) -> Dictionary:
	var candidates := []
	var carry := carry_capacity()
	var racks := full_racks(clear_output) if clear_output != null else []
	for request in _requests():
		var dst: Array = request["dst"]
		var source := {}
		if request.has("src"):
			var staged: int = orders[request["src"][1]].staged - orders[request["src"][1]].reserved
			source = {"src": request["src"], "pos": request["src_pos"], "avail": staged}
		else:
			source = _best_source(request["item"], request["pos"], worker.pos,
				dst[1] if dst[0] == "in" else 0, request.get("rank") == JOB_INPUT)
		if source.is_empty() or source["avail"] <= 0:
			continue
		var limit := maxi(carry, 4) if dst[0] == "train" else carry
		var amount := mini(mini(request["qty"], source["avail"]), limit)
		var rank := int(request.get("rank", JOB_ROUTINE))
		if dst[0] in ["site", "train"] or (dst[0] == "stage" and dst[1] == priority_order):
			rank = JOB_URGENT
		var score: float = request["prio"] + 4.0 * amount / limit
		score -= 0.35 * (worker.pos.distance_to(source["pos"]) + source["pos"].distance_to(request["pos"]))
		var candidate_distance := worker.pos.distance_to(source["pos"])
		candidates.append({"job": {"kind": "haul", "item": request["item"], "qty": amount, "src": source["src"], "dst": dst,
			"phase": 0, "hurry": request.get("hurry", false)}, "rank": rank, "score": score, "distance": candidate_distance})
	# Bring finished goods back to the store or branch siding.
	for facility: Facility in _facilities_with_output:
		var capacity := out_capacity(facility)
		var products: Dictionary = data.facilities[facility.type]["products"]
		for item in facility.outbuf:
			var ready: int = facility.outbuf[item] - facility.reserved.get(item, 0)
			if ready <= 0:
				continue
			var full := rack_full(facility, item)
			var near_full: bool = products.has(item) and facility.outbuf[item] >= capacity * 0.75
			var rank := JOB_OUTPUT if near_full else JOB_ROUTINE
			var siding_space := siding_room(facility, item)
			var via_rail := siding_space > 0
			var room := siding_space if via_rail else store_room(item)
			if room <= 0:
				continue
			var amount := mini(mini(ready, carry), room)
			var pos := access_pos(facility)
			var destination := regional_site(2) if via_rail else _store_door
			var score := 26.0 + 6.0 * amount / carry
			if full:
				score += 32.0
			elif near_full:
				score += 18.0
			score -= 0.35 * (worker.pos.distance_to(pos) + pos.distance_to(destination))
			var distance := worker.pos.distance_to(pos)
			candidates.append({"job": {"kind": "haul", "item": item, "qty": amount, "src": ["out", facility.id],
				"dst": ["siding" if via_rail else "store", 0], "phase": 0}, "rank": rank, "score": score, "distance": distance})
	if clear_output == null or candidates.is_empty():
		for site: Site in sites.values():
			if not _site_ready(site) or site.labor_done >= site.labor or _builders(site.id) >= 3:
				continue
			var distance := worker.pos.distance_to(site.pos)
			var score := 85.0 - 0.35 * distance
			candidates.append({"job": {"kind": "build", "site": site.id}, "rank": JOB_URGENT,
				"score": score, "distance": distance})
	var nearest := {}
	var nearest_distance := INF
	var best := {}
	var best_rank := -1
	var best_score := -INF
	for candidate in candidates:
		var distance: float = candidate["distance"]
		var rank: int = candidate["rank"]
		if clear_output != null:
			var job: Dictionary = candidate["job"]
			if _clears_rack(job, clear_output, racks):
				if job["dst"][0] == "in" and rank == JOB_URGENT:
					rank = JOB_OWN_URGENT_INPUT
				elif job["dst"][0] in ["store", "siding"]:
					rank = JOB_OWN_STORAGE
				else:
					rank = JOB_OWN_DELIVERY
		var score: float = candidate["score"]
		var nearer := nearest.is_empty() or distance < nearest_distance
		var tied := not nearest.is_empty() and is_equal_approx(distance, nearest_distance)
		var better_tie := tied and (rank > int(nearest["rank"]) or (rank == int(nearest["rank"]) and score > float(nearest["score"])))
		if worker.home == 0 and distance <= NEARBY_JOB_RADIUS and (nearer or better_tie):
			nearest = candidate
			nearest_distance = distance
		if rank > best_rank or (rank == best_rank and score > best_score):
			best = candidate
			best_rank = rank
			best_score = score
	if not nearest.is_empty():
		return nearest["job"]
	return best["job"] if not best.is_empty() else {}


# --- Sites, contracts and goals ------------------------------------------------------------

func _add_site(kind: String, pos: Vector2, needs: Dictionary, labor: float) -> Site:
	_last_placement.clear()
	var site := Site.new()
	site.id = next_id
	next_id += 1
	site.kind = kind
	site.pos = pos
	site.needs = needs.duplicate()
	site.labor = labor
	sites[site.id] = site
	_refresh_demand()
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
					if int(def.get("chapter", 1)) == 1:
						break
			# Leave at least one pair of hands free to haul.
			facility.staff_target = 1 if free_workers() > 1 and max_staff(facility) > 0 else 0
			events.append({"type": "built", "facility": facility.id, "pos": facility_center(facility)})
		"upgrade":
			var facility: Facility = facilities[site.ref]
			facility.tier += 1
			facility.site = 0
			events.append({"type": "upgraded", "facility": facility.id, "pos": facility_center(facility), "tier": facility.tier})
		"retrofit":
			var facility: Facility = facilities[site.ref]
			facility.motorized = true
			facility.site = 0
			events.append({"type": "motor_fitted", "facility": facility.id, "pos": facility_center(facility)})
		"research", "regional":
			var contract: Dictionary = data.contract_index[site.contract]
			if site.kind == "regional":
				_clear_project_site(int(contract["chapter"]), true)
			housing += int(contract.get("housing", 0))
			_complete_contract(contract)
			if contract.get("train_trial", false):
				pending_trial = true
			elif contract.has("finish_chapter"):
				events.append({"type": "regional_chapter_done", "chapter": int(contract["finish_chapter"])})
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
	if priority_order == order.id:
		priority_order = ""
	order.done = true
	order.active = false
	order.site = 0
	var reward := int(contract.get("reward", 0))
	money += reward
	earned_total += reward
	if contract.has("wagons"):
		wagons = mini(wagons + int(contract["wagons"]), MAX_WAGONS)
	flags["c:" + contract["id"]] = true
	var new_flags := []
	for flag in contract.get("grants", []):
		if not flags.has(flag):
			new_flags.append(flag)
		flags[flag] = true
	_enable_regional_recipes(new_flags)
	if new_flags.has("siding") and day_time >= 10.0:
		# The first service departs at the next timetable slot.
		branch_leg = 3
	events.append({"type": "contract_done", "id": contract["id"], "reward": reward})
	_refresh_unlocks()


func _enable_regional_recipes(new_flags: Array) -> void:
	if new_flags.is_empty():
		return
	for facility: Facility in facilities.values():
		for id in data.facilities[facility.type].get("recipes", []):
			var recipe: Dictionary = data.recipes[id]
			if int(recipe.get("chapter", 1)) == 1 or facility.enabled.has(id):
				continue
			for flag in new_flags:
				if recipe["requires"].has(flag) and recipe_unlocked(id) and facility.built:
					facility.enabled.append(id)
					break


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
		"any_contract", "all_contracts":
			var completed := 0
			for id in check["contracts"]:
				if orders[id].done:
					completed += 1
			if check["type"] == "any_contract":
				return [mini(1, completed), 1]
			return [completed, check["contracts"].size()]
		"commissioned":
			return [int(locomotive_commissioned), 1]
		"powered_batches":
			return [mini(powered_batches, int(check["count"])), int(check["count"])]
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
	for i in _saplings.keys():
		var growth := tree_growth[i]
		if growth >= 0.0:
			tree_growth[i] = minf(growth + step, 1.0)
		if growth < 0.0 or tree_growth[i] >= 1.0:
			_saplings.erase(i)


func _index_saplings() -> void:
	_saplings.clear()
	for i in tree_growth.size():
		if tree_growth[i] >= 0.0 and tree_growth[i] < 1.0:
			_saplings[i] = true


# --- Player commands -----------------------------------------------------------------------

func facility_unlocked(type: String) -> bool:
	return has_flags(data.facilities[type]["requires"])


## Why a facility cannot go here, or "" when it can.
func placement_error(type: String, tile: Vector2i, rot: int) -> String:
	var def: Dictionary = data.facilities[type]
	var size: int = def["size"]
	if tile.x < 0 or tile.y < 0 or tile.x + size > W or tile.y + size > H:
		return "Outside the valley"
	var east := tile.x > WorldGen.BRIDGE_X1
	if tile.x + size * 0.5 > WorldGen.river_center(tile.y + size * 0.5) and not chapter_done:
		return "Finish the bridge to reach the far bank"
	if not east and def.get("region", "") == "east":
		return "Build across the bridge in the Iron Hills"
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
	var candidate := [type, tile, rot]
	if _last_placement != candidate:
		_last_placement = candidate
		_last_placement_error = _blocked_by_placement(type, tile, rot, front)
	return _last_placement_error


func _blocked_by_placement(type: String, tile: Vector2i, rot: int, front: Vector2i) -> String:
	var depot := Vector2i(access_pos(store()).floor())
	var destinations := [front, Vector2i(WorldGen.BRIDGE_SITE.floor())]
	for facility: Facility in facilities.values():
		destinations.append(Vector2i(access_pos(facility).floor()))
	for site: Site in sites.values():
		destinations.append(Vector2i(site.pos.floor()))
	for chapter in regional_sites:
		destinations.append(Vector2i(regional_sites[chapter].floor()))
	for lot in WorldGen.LOTS.size():
		destinations.append(Vector2i(lot_site_pos(lot).floor()))
	# Imported depots can contain a yard isolated by older placement rules. Preserve
	# access to all yards that are reachable today and always check the proposed yard.
	var reachable := [front]
	for dest: Vector2i in destinations:
		if not reachable.has(dest) and not _astar.is_point_solid(dest) and not _astar.get_id_path(depot, dest).is_empty():
			reachable.append(dest)
	var mass := []
	for cell in _footprint(type, tile, rot):
		if cell[1]:
			mass.append(cell[0])
			_astar.set_point_solid(cell[0], true)
	var message := ""
	for dest: Vector2i in reachable:
		if _astar.is_point_solid(dest) or _astar.get_id_path(depot, dest).is_empty():
			message = "Leave a path from the warehouse to every yard"
			break
	for position: Vector2i in mass:
		_astar.set_point_solid(position, false)
	return message


func _touches_rock(tile: Vector2i, size: int) -> bool:
	for y in range(tile.y - 1, tile.y + size + 1):
		for x in range(tile.x - 1, tile.x + size + 1):
			if x >= 0 and y >= 0 and x < W and y < H and terrain[y * W + x] == WorldGen.ROCK:
				return true
	return false


func _add_facility(type: String, tile: Vector2i, rot: int) -> Facility:
	_last_placement.clear()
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
	_refresh_worker_paths()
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


func demolition_error(facility: Facility) -> String:
	if facility == null or facility.id == warehouse_id:
		return "The depot warehouse serves the whole valley"
	if facility.type == "drawing_office":
		for site: Site in sites.values():
			if site.kind == "research" and site.pos.is_equal_approx(access_pos(facility)):
				return "Finish the prototype on these drawing tables first"
	if facility.type == "engine_works" and not campaign_complete() and facility == _first_building("engine_works"):
		if project_stage(5) > 0 or orders["p_erecting"].active:
			return "The first engine is still in the erection bay"
	return ""


func cmd_demolish(facility_id: int) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if demolition_error(facility) != "":
		return false
	_last_placement.clear()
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
		elif site.kind == "upgrade":
			refund += int(def["tiers"][facility.tier]["cost"])
		sites.erase(site.id)
	if facility.motorized:
		stock["motors"] = stock.get("motors", 0) + 1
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
	_refresh_demand()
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
	# Keep the roster and the number of available haulers accurate while paused.
	_assign_staff()
	_refresh_demand()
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
		_refresh_demand()


func cmd_set_recipe(facility_id: int, recipe: String, enabled: bool) -> void:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or not data.facilities[facility.type].get("recipes", []).has(recipe):
		return
	if enabled and not facility.enabled.has(recipe) and recipe_unlocked(recipe):
		facility.enabled.append(recipe)
	elif not enabled:
		facility.enabled.erase(recipe)
		_release_unused_inputs(facility)
	_refresh_demand()


## Tick or untick a good for a recycling plant to burn down to its stock target.
func cmd_set_scrap(facility_id: int, item: String, burn: bool) -> bool:
	var facility: Facility = facilities.get(facility_id)
	if facility == null or data.facilities[facility.type]["kind"] != "recycler" or not data.items.has(item):
		return false
	if not burn:
		facility.scrap.erase(item)
		# Anything still waiting by the fire goes back to the warehouse.
		_release_unused_inputs(facility)
	elif not facility.scrap.has(item):
		if surplus(item) <= 0:
			return false
		facility.scrap.append(item)
	_refresh_demand()
	return true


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
	return WAGON_COSTS[clampi(wagons - 2, 0, WAGON_COSTS.size() - 1)]


func cmd_add_wagon() -> bool:
	if wagons >= MAX_WAGONS or money < wagon_cost():
		return false
	money -= wagon_cost()
	wagons += 1
	events.append({"type": "wagon_added"})
	return true


## Give one customer first call on available space at the platform and aboard the freight.
func cmd_prioritize_order(order_id: String) -> bool:
	var order: Order = orders.get(order_id)
	if order == null or not order.active or order.done or not data.contract_index[order_id].has("item"):
		return false
	priority_order = "" if priority_order == order_id else order_id
	_requests_valid = false
	return true


## Switch every unlocked standing order on or off, leaving other order types alone.
func cmd_set_all_standing(active: bool) -> bool:
	var found := false
	var changed := false
	for contract: Dictionary in data.contracts:
		if contract["type"] != "standing":
			continue
		var order: Order = orders[contract["id"]]
		if not order.unlocked or order.done:
			continue
		found = true
		if order.active == active:
			continue
		order.fresh = false
		order.active = active
		if not active and priority_order == order.id:
			priority_order = ""
		changed = true
	if changed:
		_refresh_demand()
	return found


## Switch a standing or freight order on or off, or begin a local build or project phase.
func cmd_set_order(order_id: String, active: bool) -> bool:
	var order: Order = orders.get(order_id)
	if order == null or not order.unlocked or order.done:
		return false
	var contract: Dictionary = data.contract_index[order_id]
	order.fresh = false
	if contract.has("item"):
		order.active = active
		if not active and priority_order == order_id:
			priority_order = ""
		_refresh_demand()
		return true
	if order.active or not active:
		return false
	if contract["type"] == "research":
		if _first_building("drawing_office") == null:
			return false
		for pending: Site in sites.values():
			if pending.kind == "research":
				return false
	if int(contract.get("chapter", 1)) == 5 and contract["type"] == "project" and _first_building("engine_works") == null:
		return false
	var cost := int(contract.get("cost", 0))
	if money < cost:
		return false
	money -= cost
	order.active = true
	var kind := "village"
	if contract["type"] == "project":
		kind = "regional" if int(contract.get("chapter", 1)) > 1 else "project"
	elif contract["type"] == "research":
		kind = "research"
	if kind == "regional":
		_clear_project_site(int(contract["chapter"]), false)
	var site := _add_site(kind, contract_site_pos(contract), contract["needs"], float(contract["labor"]))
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
	for key in ["seed_value", "time", "day", "day_time", "money", "housing", "wagons", "train_phase", "train_t", "freight_eastbound",
			"export_reserve", "priority_order", "route_mode", "branch_cargo", "branch_last_delivery", "siding_stock", "branch_leg",
			"locomotive_name", "locomotive_commissioned", "pending_trial", "trial_service", "regional_sites", "powered_batches",
			"train_day", "bridge_stage", "chapter_done", "goal_index", "flags", "lots_built", "stock",
			"targets", "next_id", "warehouse_id", "produced_total", "delivered_total", "made_ring", "used_ring",
			"full_orders", "telegrams_filled", "best_freight", "earned_total", "last_payout", "stat_slot", "stat_clock", "_second", "tree_growth", "tree_kind", "wear"]:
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
	_requests_valid = false
	seed_value = int(state.get("seed_value", 7))
	_load_world()
	for key in state:
		if key in ["version", "rng", "facilities", "workers", "sites", "orders", "seed_value"]:
			continue
		if key in self:
			set(key, state[key])
	_index_lanes()
	if not state.has("freight_eastbound"):
		freight_eastbound = chapter_done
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
		_release_unused_inputs(facility)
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
	_workers_by_id.clear()
	for packed in state["workers"]:
		var worker := Worker.new()
		_unpack(worker, packed)
		workers.append(worker)
		_workers_by_id[worker.id] = worker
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
			var order: Order = orders[packed["id"]]
			_unpack(order, packed)
			order.loading = 0
			if data.contract_index[order.id]["type"] == "telegram":
				_apply_telegram(order)
	tree_taken.clear()
	stock_reserved.clear()
	store_incoming.clear()
	siding_reserved.clear()
	siding_incoming.clear()
	for worker: Worker in workers:
		if worker.job.get("kind", "") == "gather" and worker.job["phase"] < 2:
			tree_taken[worker.job["tile"]] = true
		elif worker.job.get("kind", "") == "haul":
			if worker.job["phase"] == 1 and worker.job["dst"][0] == "train":
				orders[worker.job["dst"][1]].loading += worker.job["qty"]
			if worker.job["phase"] == 0 and worker.job["src"][0] == "siding":
				_reserve(worker.job["src"], worker.job["item"], worker.job["qty"])
			if worker.job["dst"][0] == "siding":
				_promise(worker.job["dst"], worker.job["item"], worker.job["qty"])
			if worker.job["phase"] == 0 and worker.job["src"][0] == "store":
				stock_reserved[worker.job["item"]] = stock_reserved.get(worker.job["item"], 0) + worker.job["qty"]
			if worker.job["dst"][0] == "store":
				store_incoming[worker.job["item"]] = store_incoming.get(worker.job["item"], 0) + worker.job["qty"]
	_block_static()
	if chapter_done and not state.has("regional_sites"):
		_enable_regional_recipes(["chapter1"])
	_index_saplings()
	_refresh_unlocks()
	_compute_demand()
	events.clear()
	return true
