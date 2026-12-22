extends SceneTree
## Regional freight, workshop power and the engine continue to work across a saved game.

const Sim = preload("res://scripts/sim/sim.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")
var failures := 0


func _initialize() -> void:
	_catalogue()
	_return_freight()
	_mine_to_foundry()
	_siding_pickup()
	_siding_overflow()
	_freight_in_transit()
	_empty_wagons()
	_reopened_order()
	_returnable_crates()
	_workshop_feed()
	_change_shift()
	_unused_materials()
	_recycling()
	_forest_reservations()
	_workshop_advice()
	_roster_names()
	_input_warnings()
	_first_motor_delivery()
	_charters()
	_acceptance_run()
	_motors_and_engine()
	_growing_customers()
	_telegrams()
	_worn_lanes()
	_building_supplies()
	_older_depot()
	if failures == 0:
		print("Campaign checks passed: catalogue, sprites, freight, recycling, motor retrofits, engine commissioning, growing customers, telegrams and older depots.")
	quit(1 if failures else 0)


func _catalogue() -> void:
	var sim := Sim.new()
	for item in sim.data.items:
		var recipe := sim.data.recipe_for(item)
		_expect(recipe != "" and not sim.data.facilities_for(recipe).is_empty(), "No producer for %s" % item)
		_expect(Bank.icon(item) != null, "No inventory icon for %s" % item)
	for facility in sim.data.facilities:
		var tiers: Array = sim.data.facilities[facility]["tiers"]
		for index in tiers.size():
			var model := "%s_t%d" % [facility, index + 1]
			_expect(Bank.frame_count(model) == 4, "Missing facing or tier for " + model)


func _return_freight() -> void:
	var sim := Sim.new()
	sim.new_game()
	_expect(not sim.cmd_set_route("orchard"), "The branch needs a siding before dispatch.")
	sim.flags["siding"] = true
	sim.flags["chapter1"] = true
	sim.flags["chapter2"] = true
	_expect(sim.branch_capacity() == 48, "The branch train can bring back 48 goods before upgrades.")
	sim.store().tier = 2
	var grove := sim._add_facility("orchard", Vector2i(55, 40), 0)
	grove.built = true
	grove.enabled = ["apples"]
	sim.cmd_set_staff(grove.id, 1)
	sim.stock["crates"] = 8
	sim.stock["apples"] = sim.store_capacity() - 2
	sim.siding_stock = {"ore": 60, "apples": 20}
	sim.cmd_set_target("apples", sim.store_capacity() + 20)
	_expect(sim.cmd_set_route("orchard"), "The dispatcher can give fruit first claim.")
	sim._requests()
	var orchard_door := sim.access_pos(grove)
	_expect(sim._best_source("crates", orchard_door, orchard_door, grove.id).is_empty(),
		"The packing shed waits for its allocated branch shipment of empties.")
	_expect(not sim._best_source("crates", orchard_door, orchard_door, 0).is_empty(),
		"The first orchard can receive its construction supplies before a packing shed is operating.")
	sim.day_time = 10.0
	sim.tick()
	_expect(sim.branch_cargo.get("crates", 0) + sim.stock["crates"] == 8 and sim.branch_cargo.has("crates"),
		"Empty crates enter the branch train from real stock.")
	_expect(Advisor.explain(sim, grove)["cause"].contains("branch train"), "The orchard can see its crates on the outbound train.")
	sim.day_time = 31.0
	sim.tick()
	_expect(sim._best_source("crates", orchard_door, orchard_door, grove.id).get("src") == ["siding", 0],
		"The grower collects its empty crates at the far-bank siding.")
	_expect(sim._best_source("crates", sim.access_pos(sim.store()), orchard_door, 0).is_empty(),
		"A western order cannot cart the grower's empty boxes back across the bridge.")
	_expect(sim.branch_cargo.get("apples", 0) == 2, "The return train respects available warehouse space.")
	_expect(sim.branch_cargo.get("ore", 0) == sim.branch_capacity() - 2, "Ore fills the unused wagon space.")
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()), "A regional train saves while loaded.")
	var original_load := restored.branch_cargo.duplicate()
	_expect(restored.route_mode == "orchard" and original_load == sim.branch_cargo, "The manifest survives a reload.")
	restored.day_time = 66.0
	restored.tick()
	_expect(restored.stock["apples"] == restored.store_capacity(), "Returning fruit is unloaded exactly once.")
	_expect(restored.branch_cargo.is_empty() and restored.branch_last_delivery == original_load, "The depot records the actual return cargo.")


func _iron_hills(rail: bool) -> Sim:
	var sim := Sim.new()
	sim.new_game()
	sim.chapter_done = true
	sim._open_bridge()
	sim.flags["chapter1"] = true
	if rail:
		sim.flags["siding"] = true
	return sim


func _mine_to_foundry() -> void:
	for rail in [false, true]:
		var sim := _iron_hills(rail)
		if rail:
			sim.branch_leg = 3
			sim.day_time = 70.0  # Today's branch train has already returned.
			sim.store().tier = 3
		var mine := sim._add_facility("mine", Vector2i(54, 28), 0)
		var foundry := sim._add_facility("furnace", Vector2i(17, 34), 0)
		mine.built = true
		foundry.built = true
		mine.enabled = ["ore"]
		foundry.enabled = ["iron"]
		foundry.recipe = "iron"
		mine.outbuf["ore"] = sim.out_capacity(mine)
		foundry.inbuf["charcoal"] = 12
		var miner: Sim.Worker = sim.workers[0]
		miner.pos = sim.spot_pos(mine, 0)
		sim.cmd_set_staff(mine.id, 2)
		sim.cmd_set_staff(foundry.id, 1)
		sim.tick()
		_expect(mine.status == Sim.Status.OUTPUT_FULL and foundry.status == Sim.Status.WAIT_INPUT
				and sim.available("ore") == sim.out_capacity(mine) and sim.stock["ore"] == 0,
			"Ore can count toward global stock while the foundry has none.")
		_expect(miner.job.get("src") == ["out", mine.id] and miner.job.get("dst") == ["in", foundry.id],
			"A blocked miner takes ore straight to a starved foundry, with or without the train.")
		_expect(Advisor.explain(sim, mine)["cause"].contains("collecting iron ore"),
			"The mine reports the pickup while its yard is still full.")
		if rail:
			_expect(foundry.incoming.get("ore") == sim.carry_capacity() and sim.siding_incoming.get("ore", 0) > 0,
				"Once the foundry has a few batches booked, the remaining ore still goes by rail.")
		for tick in 900:
			sim.tick()
			if foundry.produced > 0:
				break
		_expect(foundry.produced > 0, "The foundry makes iron before the next branch service.")


func _siding_pickup() -> void:
	var sim := _iron_hills(true)
	var foundry := sim._add_facility("furnace", Vector2i(17, 34), 0)
	foundry.built = true
	foundry.enabled = ["iron"]
	foundry.recipe = "iron"
	foundry.staff_target = 1
	sim.siding_stock["ore"] = 20
	var hauler: Sim.Worker = sim.workers[0]
	var job := sim._find_job(hauler, null)
	_expect(job.get("src") == ["siding", 0] and job.get("dst") == ["in", foundry.id],
		"A hauler can collect ore from the siding for a foundry across the bridge.")
	if job.is_empty():
		return
	sim._start_job(hauler, job)
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()), "A cross-bridge pickup survives a reload.")
	restored.day_time = Sim.RailTraffic.BRANCH_ARRIVAL
	restored.branch_leg = 1
	restored._tick_branch()
	var booked := sim.carry_capacity()
	_expect(restored.siding_stock["ore"] == booked and restored.branch_cargo.get("ore") == 20 - booked,
		"The train leaves the hauler's reserved load on the siding.")


func _siding_overflow() -> void:
	var sim := _iron_hills(true)
	var mine := sim._add_facility("mine", Vector2i(54, 28), 0)
	mine.built = true
	mine.enabled = ["ore"]
	mine.outbuf["ore"] = sim.out_capacity(mine)
	sim.siding_stock["ore"] = 2 * sim.branch_capacity()
	var miner: Sim.Worker = sim.workers[0]
	miner.pos = sim.spot_pos(mine, 0)
	sim.cmd_set_staff(mine.id, 1)
	sim.tick()
	_expect(mine.status == Sim.Status.TARGET_MET and miner.job.get("src") == ["out", mine.id]
			and miner.job.get("dst") == ["store", 0],
		"A miner can take overflow to the warehouse even when global stock meets the target.")


func _motors_and_engine() -> void:
	var sim := Sim.new()
	sim.new_game()
	var mill := sim._add_facility("sawmill", Vector2i(20, 25), 0)
	mill.built = true
	var original_speed := sim.operating_speed(mill)
	_expect(not sim.cmd_retrofit(mill.id), "A retrofit needs power.")
	sim.flags["first_current"] = true
	_expect(sim.cmd_retrofit(mill.id) and sim.power_used() == 1, "Starting installation reserves a motor circuit.")
	var depot := Sim.new()
	_expect(depot.load_state(sim.save_state()), "A partially installed motor survives a reload.")
	mill = depot.facilities[mill.id]
	var site: Sim.Site = depot.sites[mill.site]
	_expect(site.needs == {"motors": 1}, "The mill needs a valley-made motor.")
	depot._give(["site", site.id], "motors", 1)
	depot._complete_site(site)
	_expect(mill.motorized and depot.operating_speed(mill) > original_speed and mill.tier == 1,
		"The original mill retains its identity and benefits from the retrofit.")
	_expect(not depot.cmd_retrofit(mill.id), "The same motor cannot be fitted twice.")
	_expect(not depot.cmd_commission_locomotive(), "The engine must first complete the trials.")
	depot.flags["engine"] = true
	var old_capacity := depot.train_capacity()
	_expect(depot.cmd_name_locomotive("  Juniper  ") and depot.locomotive_name == "Juniper", "The builder names the engine.")
	_expect(depot.cmd_commission_locomotive() and depot.train_capacity() > old_capacity, "Commissioning adds real freight capacity.")
	_expect(not depot.cmd_commission_locomotive(), "Repeated commissioning cannot add more capacity.")
	var final := Sim.new()
	_expect(final.load_state(depot.save_state()) and final.locomotive_name == "Juniper" and final.locomotive_commissioned,
		"The named engine remains on the roster.")


func _acceptance_run() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.pending_trial = true
	sim.day_time = Sim.TRAIN_ARRIVES - Sim.DT
	sim.tick()
	_expect(sim.trial_service and not sim.pending_trial and sim.train_phase == Sim.Train.ARRIVING,
		"The works engine enters on a scheduled service.")
	_expect(not sim.cmd_commission_locomotive(), "A trial engine is still awaiting acceptance.")
	sim.flags["g:sawmill"] = true
	sim._refresh_unlocks()
	sim.cmd_set_order("s_boards", true)
	sim.cmd_prioritize_order("s_boards")
	sim.orders["s_boards"].staged = 12
	var resume := Sim.new()
	_expect(resume.load_state(sim.save_state()) and resume.trial_service and resume.priority_order == "s_boards",
		"A trial and its dispatch priority survive a save before loading.")
	for i in int((Sim.TRAIN_APPROACH + Sim.TRAIN_DWELL + Sim.TRAIN_LEAVE + 2.0) / Sim.DT):
		resume.tick()
	_expect(resume.campaign_complete() and not resume.trial_service, "Acceptance follows the real departure.")
	_expect(resume.delivered_total.get("boards", 0) > 0, "The trial hauls a paid consignment across the bridge.")
	_expect(resume.cmd_set_order("s_boards", false) and resume.priority_order.is_empty(),
		"Suspending a standing order releases its priority.")


func _charters() -> void:
	for chain: Array in [["x_mail_seats", "x_mail_parcels", "x_mail_service"],
			["x_mineral_running", "x_mineral_couplings", "x_mineral_service"]]:
		var sim := Sim.new()
		sim.new_game()
		sim.flags["chapter4"] = true
		sim.flags["c:p_erecting"] = true
		sim._refresh_unlocks()
		_expect(not sim.orders["p_frames"].unlocked, "The works still needs a railway charter.")
		for id: String in chain:
			_expect(sim.cmd_set_order(id, true), "The next charter consignment is available: " + id)
			var contract: Dictionary = sim.data.contract_index[id]
			sim.orders[id].loaded = int(contract["qty"]) - 1
			sim._depart()
			_expect(not sim.orders[id].done, "A partial consignment carries over to the next train.")
			sim.orders[id].loaded = 1
			sim._depart()
			_expect(sim.orders[id].done, "The railway receives the complete consignment.")
		_expect(sim.orders["p_frames"].unlocked and sim.flags.has("works_charter"),
			"One complete customer charter funds the locomotive frames.")


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)


func _freight_in_transit() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["g:sawmill"] = true
	sim._refresh_unlocks()
	sim.train_phase = Sim.Train.LOADING
	var order: Sim.Order = sim.orders["s_logs"]
	order.loaded = sim.train_capacity() - 2
	order.staged = 2
	order.reserved = 2
	var worker: Sim.Worker = sim.workers[0]
	worker.job = {"kind": "haul", "phase": 0, "src": ["stage", order.id], "dst": ["train", order.id], "item": "logs", "qty": 2}
	worker.timer = 1.0
	sim._tick_job(worker)
	sim.cmd_set_order(order.id, false)
	_expect(order.staged == 0 and order.loading == 2, "The last two units are in the loader's hands.")
	var copy := Sim.new()
	_expect(copy.load_state(sim.save_state()) and copy.orders[order.id].loading == 2, "A loader keeps its booked wagon space across a save.")
	for request in copy._requests():
		_expect(request["dst"] != ["stage", "s_boards"], "A cancelled order's loaded and in-transit goods still occupy the train.")
	worker = copy.workers[0]
	worker.timer = 1.0
	copy._tick_job(worker)
	_expect(copy.train_load() == copy.train_capacity() and copy.orders[order.id].loading == 0, "The remaining goods fit exactly once.")


func _returnable_crates() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["chapter2"] = true
	var worker: Sim.Worker = sim.workers[0]
	worker.at_post = true
	var orchard := sim._add_facility("orchard", Vector2i(54, 40), 0)
	orchard.built = true
	orchard.enabled = ["apples"]
	orchard.inbuf = {"crates": 4}
	orchard.staff = [worker.id]
	for tick in ceili(float(sim.data.recipes["apples"]["time"]) / Sim.DT):
		sim._tick_facility(orchard)
	_expect(orchard.outbuf.get("apples", 0) == 4 and orchard.inbuf["crates"] == 0, "Every packed apple crate uses one wooden box.")
	var press := sim._add_facility("press", Vector2i(21, 17), 0)
	press.built = true
	press.enabled = ["juice"]
	press.staff = [worker.id]
	press.inbuf = {"apples": 4, "barrels": 1}
	for tick in ceili(float(sim.data.recipes["juice"]["time"]) / Sim.DT):
		sim._tick_facility(press)
	_expect(press.outbuf == {"juice": 4, "crates": 4}, "The press returns all emptied boxes to the pickup yard.")
	_expect(sim.produced_total.get("crates", 0) == 0, "Returning a crate does not manufacture a new one.")
	sim.siding_stock["crates"] = 6
	sim.branch_cargo["crates"] = 8
	sim.stock["crates"] = 1
	sim.cmd_set_target("crates", 10)
	sim._compute_demand()
	_expect(sim.target_shortfall("crates") == 5 and sim.wanted("crates"),
		"Stock counts the press's returned boxes, but excludes boxes committed to the orchard.")


func _busy_platform() -> Sim:
	var sim := Sim.new()
	sim.new_game()
	sim.flags.merge({"g:sawmill": true, "firewood": true, "workshop": true, "furniture": true, "g:stoneyard": true,
		"c:p_foundations": true, "g:upgrade": true, "sleepers": true})
	sim._refresh_unlocks()
	return sim


func _empty_wagons() -> void:
	var sim := _busy_platform()
	sim.cmd_set_order("x_sleepers", true)
	sim.stock["sleepers"] = 8
	var haul := sim._find_job(sim.workers[0], null)
	_expect(haul.get("dst") == ["stage", "x_sleepers"],
		"An empty two-wagon freight can take sleepers even if earlier customers are still waiting for goods.")


func _reopened_order() -> void:
	var sim := _busy_platform()
	sim.train_phase = Sim.Train.LOADING
	var logs: Sim.Order = sim.orders["s_logs"]
	logs.staged = 8
	sim.cmd_set_order(logs.id, false)
	# The other orders filled all but one space while the logs were still on the platform.
	for id in ["s_boards", "s_firewood", "s_crates", "s_furniture", "s_blocks", "s_beams", "s_gears"]:
		sim.orders[id].loaded = mini(sim.train_capacity() - sim.train_load() - 1, int(sim.data.contract_index[id]["qty"]))
	sim.cmd_set_order(logs.id, true)
	var loader: Sim.Worker = sim.workers[0]
	var job := sim._find_job(loader, null)
	_expect(job.get("dst") == ["train", logs.id] and job.get("qty") == 1, "A reopened order can fill only the last wagon space.")
	sim._start_job(loader, job)
	_expect(sim._find_job(sim.workers[1], null).get("dst") != ["train", logs.id], "Another loader cannot book that space twice.")
	loader.timer = 1.0
	sim._tick_job(loader)
	loader.timer = 1.0
	sim._tick_job(loader)
	_expect(sim.train_load() == sim.train_capacity() and logs.staged == 7, "Excess cargo stays on the platform for the next train.")
	# A hauler taking unwanted cargo back to the warehouse never needs wagon space.
	sim.cmd_set_order(logs.id, false)
	sim.orders["s_boards"].loaded -= 1
	sim.orders["s_boards"].staged = 1
	sim._start_job(loader, {"kind": "haul", "phase": 0, "item": "logs", "qty": 4, "src": ["stage", logs.id], "dst": ["store", 0]})
	_expect(sim._find_job(sim.workers[1], null).get("dst") == ["train", "s_boards"], "A platform return leaves the last wagon slot free.")


func _change_shift() -> void:
	var sim := Sim.new()
	sim.new_game()
	var wanted_logs := sim.target_shortfall("logs")
	sim.cmd_set_order("s_logs", false)
	_expect(wanted_logs - sim.target_shortfall("logs") == 10, "Stock reacts to a suspended order while paused.")
	var mill := sim._add_facility("sawmill", Vector2i(20, 25), 0)
	var shop := sim._add_facility("workshop", Vector2i(31, 25), 0)
	mill.built = true
	shop.built = true
	for i in 3:
		var camp := sim._add_facility("forestry", Vector2i(20 + 4 * i, 20), 0)
		camp.built = true
		camp.enabled = ["logs"]
		sim.cmd_set_staff(camp.id, 1 if i == 2 else 2)
		sim._assign_staff()
	_expect(sim.cmd_set_staff(mill.id, 1) and mill.staff.size() == 1 and sim.free_workers() == 0,
		"Assigning the last hauler updates the roster even while the clock is paused.")
	_expect(not sim.cmd_set_staff(shop.id, 1), "Two buildings cannot claim the same worker between ticks.")
	_expect(sim.cmd_set_staff(mill.id, 0) and sim.cmd_set_staff(shop.id, 1) and shop.staff.size() == 1,
		"A released worker can change posts immediately.")


func _unused_materials() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["furniture"] = true
	var shop := sim._add_facility("workshop", Vector2i(31, 25), 0)
	shop.built = true
	shop.enabled = ["crates", "furniture"]
	shop.inbuf = {"boards": 6, "beams": 2}
	shop.incoming = {"beams": 1}
	shop.recipe = "furniture"
	shop.progress = 0.5
	sim.cmd_set_staff(shop.id, 1)
	sim.cmd_set_recipe(shop.id, "furniture", false)
	sim._give(["in", shop.id], "beams", 1)
	_expect(shop.inbuf.get("beams", 0) == 0 and shop.outbuf.get("beams", 0) == 3 and shop.inbuf["boards"] == 6,
		"Disabling furniture releases unused and incoming beams for hauling but keeps shared boards.")
	_expect(shop.progress == 0.5 and shop.recipe == "furniture", "The current batch can finish.")
	for request in sim._requests():
		_expect(request["dst"] != ["in", shop.id] or request["item"] != "beams", "A final batch must not request more beams.")
	var site := sim._add_site("build", Vector2(25, 28), {"beams": 3}, 4.0)
	for tick in 300:
		sim.tick()
		if site.delivered.get("beams", 0) == 3:
			break
	_expect(site.delivered.get("beams", 0) == 3 and not sim.produced_total.has("beams"),
		"Haulers can supply a new build from the old bench without creating stock.")


func _total(sim: Sim, item: String) -> int:
	var total: int = sim.stock.get(item, 0)
	for facility: Sim.Facility in sim.facilities.values():
		total += facility.inbuf.get(item, 0) + facility.outbuf.get(item, 0)
		if facility.fire.get("item") == item:
			total += facility.fire["qty"]
	for worker: Sim.Worker in sim.workers:
		if worker.carry_item == item:
			total += worker.carry_qty
	return total


## A chapter 2 depot with a finished recycling plant and no orders or stock targets.
func _recycling_depot() -> Sim:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["chapter1"] = true
	for order: Sim.Order in sim.orders.values():
		order.active = false
	for item in sim.targets:
		sim.targets[item] = 0
	var tile: Array = sim.data.facilities["recycling_plant"]["preferred_tile"]
	sim.money = 1000
	var id := sim.cmd_place("recycling_plant", Vector2i(tile[0], tile[1]), 0)
	_expect(id != 0, "The recycling plant fits its suggested place.")
	sim._complete_site(sim.sites[sim.facilities[id].site])
	sim.cmd_set_staff(id, 2)
	return sim


func _recycling() -> void:
	var sim := _recycling_depot()
	var plant: Sim.Facility = Advisor.recycling_plant(sim)
	var forge := sim._add_facility("forge", Vector2i(17, 27), 0)
	forge.built = true
	var room := sim.out_capacity(forge)
	sim.stock["billets"] = sim.store_capacity()
	forge.outbuf["billets"] = room
	var all := sim.store_capacity() + room
	sim.cmd_set_target("billets", Sim.MAX_TARGET)
	sim.tick()
	_expect(not sim.cmd_set_scrap(plant.id, "billets", true), "Goods below their target can't be burned.")
	sim.cmd_set_target("billets", 6)
	_expect(sim.surplus("billets") == all - 6 and sim.cmd_set_scrap(plant.id, "billets", true), "Lowering a target frees the rest.")
	# A building site asks for some of the same goods while they burn.
	var site := sim._add_site("build", Vector2(25, 28), {"billets": 10}, 1000000.0)
	var money := sim.money
	var least := all
	var saved := {}
	for tick in 6000:
		sim.tick()
		least = mini(least, _total(sim, "billets") + site.delivered.get("billets", 0))
		if saved.is_empty() and plant.incoming.get("billets", 0) > 0 and not plant.fire.is_empty():
			saved = sim.save_state()
		if plant.scrap.is_empty() and plant.fire.is_empty():
			break
	_expect(least == 16 and site.delivered.get("billets") == 10, "The plant leaves the target and the builders' share, not %d." % least)
	_expect(plant.scrap.is_empty() and plant.burned == {"billets": all - 16}, "A cleared good comes off the list.")
	_expect(forge.outbuf["billets"] < room and sim.store_room("billets") > 0, "The yard and warehouse have room again.")
	var worth: int = (all - 16) * int(sim.data.items["billets"]["value"])
	_expect(sim.money - money == plant.salvage and plant.salvage > 0 and plant.salvage < worth * 0.15, "Scrap pays a little, never close to a sale.")
	for tick in 60:
		sim.tick()
	_expect(plant.status == Sim.Status.TARGET_MET and not Advisor.has_stalled(plant), "An idle plant raises no alarm.")

	var restored := Sim.new()
	_expect(not saved.is_empty() and restored.load_state(saved), "A depot saves with goods on the way to the fire.")
	var again: Sim.Facility = restored.facilities[plant.id]
	for tick in 6000:
		restored.tick()
		if again.scrap.is_empty() and again.fire.is_empty():
			break
	_expect(again.burned == {"billets": all - 16}, "The restored plant burns the same goods once.")

	# Changing your mind returns whatever is still waiting by the fire.
	sim.stock["boards"] = 40
	sim.tick()
	sim.cmd_set_scrap(plant.id, "boards", true)
	for tick in 1200:
		sim.tick()
		if plant.inbuf.get("boards", 0) > 0:
			break
	_expect(plant.inbuf.get("boards", 0) > 0, "The crew brings boards to the fire.")
	var kept := _total(sim, "boards") - int(plant.fire.get("qty", 0))
	sim.cmd_set_scrap(plant.id, "boards", false)
	for tick in 1200:
		sim.tick()
	_expect(sim.stock["boards"] == kept and plant.inbuf.get("boards", 0) == 0, "Unticked boards go back to the warehouse.")
	sim.cmd_set_staff(plant.id, 0)
	_expect(not Advisor.has_stalled(plant), "An empty plant with nothing ticked raises no alarm.")
	sim.cmd_set_scrap(plant.id, "boards", true)
	for tick in 60:
		sim.tick()
	_expect(plant.status == Sim.Status.NO_STAFF and Advisor.has_stalled(plant), "Ticked goods without a crew ask for one.")


func _forest_reservations() -> void:
	var sim := Sim.new()
	sim.new_game()
	var camp := sim._add_facility("forestry", Vector2i(25, 21), 0)
	camp.built = true
	var logger: Sim.Worker = sim.workers[0]
	var cut := sim._find_tree(camp, logger)
	sim.tree_growth[cut] = 0.0
	logger.job = {"kind": "gather", "phase": 2, "facility": camp.id, "tile": cut}
	logger.carry_item = "logs"
	logger.carry_qty = 1
	var next := sim._find_tree(camp, sim.workers[1])
	sim.workers[1].job = {"kind": "gather", "phase": 0, "facility": camp.id, "tile": next}
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()) and restored.tree_taken.has(next) and not restored.tree_taken.has(cut),
		"Saving while carrying logs home keeps live reservations and leaves the sapling free to regrow.")


func _workshop_advice() -> void:
	var sim := Sim.new()
	sim.new_game()
	var first := sim._add_facility("sawmill", Vector2i(20, 25), 0)
	var second := sim._add_facility("sawmill", Vector2i(20, 29), 0)
	var shop := sim._add_facility("workshop", Vector2i(31, 25), 0)
	first.built = true
	second.built = true
	shop.built = true
	shop.enabled = ["crates"]
	shop.status = Sim.Status.WAIT_INPUT
	shop.wait_item = "boards"
	second.enabled = ["boards"]
	second.paused = true
	_expect(Advisor.facility_name(sim, first) != Advisor.facility_name(sim, second), "Two sawmills have distinct names.")
	_expect(Advisor.explain(sim, first)["headline"] == "No product selected", "Switching off all recipes does not claim that stock targets are met.")
	var advice := Advisor.explain(sim, shop)
	_expect(advice.get("supplier") == second.id and advice["cause"].contains("paused"), "Trace a paused supplier by ID, even with another sawmill.")
	sim.cmd_set_paused(second.id, false)
	_expect(Advisor.explain(sim, shop)["cause"].contains("no crew"), "An empty bench calls for a worker, not another mill.")
	second.status = Sim.Status.OUTPUT_FULL
	second.blocked_for = 20.0
	second.recipe = "firewood"
	second.outbuf = {"boards": 4, "firewood": 16}
	sim.store().tier = 3
	sim.stock["firewood"] = sim.store_capacity()
	advice = Advisor.explain(sim, second)
	_expect(advice.get("item") == "firewood" and not advice["action"].contains("upgrade"),
		"Full-yard guidance names the actual pile and respects the warehouse's final tier.")
	_expect(not Advisor.has_stalled(second), "A full output yard is logistics work, not a stalled alert.")
	_expect(advice["tone"] == Advisor.Tone.NOTE, "Output-full guidance stays informational.")


func _roster_names() -> void:
	var sim := Sim.new()
	sim.new_game()
	var first: Sim.Worker = sim.workers[0]
	_expect(Advisor.worker_name(sim, first) == first.name, "A small crew only needs first names.")
	while sim.workers.size() < 112:
		sim._spawn_worker(Vector2(21, 35))
	var names := {}
	for worker: Sim.Worker in sim.workers:
		names[Advisor.worker_name(sim, worker)] = true
	_expect(names.size() == sim.workers.size(), "Every worker is identifiable in a full valley roster.")
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()) and Advisor.worker_name(restored, restored.workers[0]) == Advisor.worker_name(sim, first),
		"Initials survive a reload without changing saved names.")


func _workshop_feed() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["chapter3"] = true
	var shop := sim._add_facility("wireworks", Vector2i(20, 25), 0)
	shop.built = true
	shop.enabled = ["coils"]
	shop.staff = [sim.workers[0].id]
	sim.workers[0].at_post = true
	shop.inbuf = {"linen": 1}
	shop.outbuf = {"wire": 4}
	shop.reserved = {"wire": 2}
	sim._tick_facility(shop)
	_expect(shop.status == Sim.Status.WAIT_INPUT and shop.outbuf["wire"] == 4, "The winder leaves a booked wire shipment alone.")
	shop.reserved.clear()
	for tick in ceili(float(sim.data.recipes["coils"]["time"]) / Sim.DT):
		sim._tick_facility(shop)
	_expect(shop.outbuf.get("coils", 0) == 2 and shop.outbuf["wire"] == 0, "A staffed wireworks can wind its own output without a warehouse trip.")
	var foundry := sim._add_facility("furnace", Vector2i(17, 25), 0)
	foundry.built = true
	foundry.enabled = ["coal_iron"]
	sim.flags["coal_heat"] = true
	shop.status = Sim.Status.WAIT_INPUT
	shop.wait_item = "iron"
	_expect(not String(Advisor.explain(sim, shop)["cause"]).contains("switched on"), "Supply advice recognizes the alternate coal-fired recipe.")


func _input_warnings() -> void:
	var sim := Sim.new()
	sim.new_game()
	var mill := sim._add_facility("sawmill", Vector2i(21, 26), 0)
	mill.built = true
	mill.enabled = ["boards"]
	mill.staff = [sim.workers[0].id]
	sim.workers[0].at_post = true
	sim.stock["logs"] = 8
	sim._compute_demand()
	# A previous delivery backlog and a long spell with stock targets met.
	sim.time = 60.0
	sim.stat_slot = 5
	mill.times[Sim.Stat.INPUT][0] = 30.0
	mill.status = Sim.Status.TARGET_MET
	mill.blocked_for = 20.0
	sim._tick_facility(mill)
	_expect(mill.status == Sim.Status.WAIT_INPUT and not Advisor.has_stalled(mill),
		"A new delivery wait does not inherit time spent idle.")
	_expect(Advisor.explain(sim, mill)["tone"] == Advisor.Tone.NOTE and Advisor.bottleneck(sim).is_empty(),
		"A short wait for logs already in stock is routine.")
	for tick in 45:
		sim._tick_facility(mill)
	_expect(Advisor.has_stalled(mill) and Advisor.explain(sim, mill)["tone"] == Advisor.Tone.WARN
		and Advisor.bottleneck(sim).get("facility") == mill.id, "A sustained delivery stoppage gets a production warning.")
	sim._give(["in", mill.id], "logs", 1)
	sim._tick_facility(mill)
	_expect(mill.status == Sim.Status.WORKING and Advisor.bottleneck(sim).is_empty(),
		"Production warnings clear when the sawmill resumes even with a backlog in its history.")


func _first_motor_delivery() -> void:
	var sim := Sim.new()
	sim.new_game()
	sim.flags["first_current"] = true
	var mill := sim._add_facility("sawmill", Vector2i(57, 57), 0)
	mill.built = true
	var works := sim._add_facility("electrical_works", Vector2i(3, 5), 0)
	works.built = true
	works.outbuf["motors"] = 1
	sim._add_site("regional", sim.access_pos(works) + Vector2.RIGHT, {"motors": 72}, 50.0)
	_expect(sim.cmd_retrofit(mill.id), "A distant mill books its first motor.")
	sim.workers[0].pos = sim.access_pos(works)
	var job := sim._find_job(sim.workers[0], null)
	_expect(job.get("dst") == ["site", mill.site], "The retrofit gets the first unbooked motor before a nearby bulk substation order.")


func _growing_customers() -> void:
	var sim := _busy_platform()
	var contract: Dictionary = sim.data.contract_index["s_boards"]
	var order: Sim.Order = sim.orders["s_boards"]
	var base := sim.order_qty(contract)
	_expect(not sim.cmd_grow_order(order.id, "volume"), "A customer has to see full freights before offering more.")
	for freight in Sim.GROWTH_MARKS[0]:
		order.loaded = base - 1
		sim._depart()
		_expect(order.marks == freight, "A short load earns no mark.")
		order.loaded = base
		sim._depart()
	_expect(sim.growth_ready(order.id), "Full freights bring the customer to the table.")
	_expect(sim.events.filter(func(event): return event["type"] == "customer_offer").size() == 1, "The offer is announced once.")
	var offer := sim.growth_terms(order.id)
	_expect(not sim.cmd_grow_order(order.id, "both") and sim.cmd_grow_order(order.id, "volume"), "The player picks one improvement.")
	_expect(sim.order_need(contract) == base + offer["qty"] and sim.order_price(contract) == int(contract["price"]),
		"A bigger order keeps its price and asks for more on the next freight.")
	order.loaded = base
	sim._depart()
	_expect(not sim.last_payout["lines"][0]["full"] and sim.last_payout["total"] == base * int(contract["price"]),
		"The old quantity no longer earns the full-order bonus.")
	order.marks = Sim.GROWTH_MARKS[1]
	_expect(sim.cmd_grow_order(order.id, "rate") and sim.order_price(contract) == int(contract["price"]) + offer["price"], "The next offer can raise the rate.")
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()) and restored.order_qty(restored.data.contract_index["s_boards"]) == base + offer["qty"]
			and restored.order_price(restored.data.contract_index["s_boards"]) == sim.order_price(contract), "Agreed terms survive a reload.")
	order.level = Sim.GROWTH_MARKS.size()
	order.marks = 99
	_expect(not sim.growth_ready(order.id), "A customer stops growing at the top of the ladder.")


## Wait out the odds of a wire arriving on any one night.
func _wire(sim: Sim) -> Sim.Order:
	for night in 60:
		sim._receive_telegram()
		for contract: Dictionary in sim.data.contracts:
			if contract["type"] == "telegram" and sim.orders[contract["id"]].unlocked:
				return sim.orders[contract["id"]]
	return null


func _telegrams() -> void:
	var sim := _busy_platform()
	var mill := sim._add_facility("sawmill", Vector2i(21, 26), 0)
	mill.built = true
	mill.enabled = ["boards"]
	_expect(_wire(sim) == null, "The wire stays quiet until Riverbend is established.")
	sim.flags["g:cottage"] = true
	_expect(_wire(sim) == null, "Nobody asks for goods the valley has never made.")
	sim.produced_total["boards"] = 50
	var order := _wire(sim)
	_expect(order != null, "A telegram arrives for something in production.")
	if order == null:
		return
	var contract: Dictionary = sim.data.contract_index[order.id]
	var qty := int(contract["qty"])
	_expect(contract["item"] == "boards" and qty > 0 and qty <= sim.daily_capacity("boards") * order.freights,
		"The request is within reach of the benches that make it.")
	_expect(_wire(sim) == order and sim.orders["t_2"].terms.is_empty(), "The first chapter handles one telegram at a time.")
	_expect(sim.cmd_set_order(order.id, true), "The player can accept it.")
	order.freights = 2
	order.loaded = qty - 1
	order.staged = 1
	sim._depart()
	_expect(order.unlocked and order.freights == 1 and sim.last_payout["total"] == (qty - 1) * int(contract["price"]), "Part of a telegram is paid for as it ships.")
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()), "A depot saves with a telegram half filled.")
	contract = restored.data.contract_index[order.id]
	_expect(int(contract["qty"]) == qty and restored.orders[order.id].progress == qty - 1, "The telegram's own terms are restored.")
	restored.orders[order.id].staged = 0
	restored.orders[order.id].loaded = 1
	restored._depart()
	_expect(restored.telegrams_filled == 1 and restored.last_payout["total"] == int(contract["price"]) + int(contract["reward"]), "The last crate in time earns the premium.")
	# The same wire left unfinished on the original depot.
	var money := sim.money
	sim._depart()
	_expect(not order.unlocked and sim.money == money, "A lapsed telegram costs nothing.")
	sim._clear_telegrams()
	_expect(not order.terms.is_empty(), "Its slot waits for the goods left on the platform.")
	var back := false
	for request in sim._requests():
		back = back or (request.get("src") == ["stage", order.id] and request["dst"] == ["store", 0])
	_expect(back, "Haulers bring the leftovers home.")
	order.staged = 0
	sim._clear_telegrams()
	_expect(order.terms.is_empty() and not sim.data.contract_index[order.id].has("item"), "Then the slot is free for the next wire.")
	order = _wire(sim)
	_expect(order != null and sim.cmd_decline_telegram(order.id) and not order.unlocked, "A telegram can be turned down.")
	for wire: Dictionary in sim.data.telegrams:
		_expect(sim.data.items.has(wire["item"]) and not String(wire["text"]).is_empty(), "Telegram “%s” asks for a real product." % wire["title"])


func _worn_lanes() -> void:
	var times := []
	for worn in [0.0, 1.0]:
		var sim := Sim.new()
		sim.new_game()
		sim.wear.fill(worn)
		sim._index_lanes()
		var walker: Sim.Worker = sim.workers[0]
		walker.pos = Vector2(34.5, 33.5)
		sim._go(walker, Vector2(40.5, 33.5))
		var ticks := 0
		while walker.path_i < walker.path.size() and ticks < 600:
			sim._advance(walker)
			ticks += 1
		times.append(ticks)
	_expect(times[1] < times[0] * 0.85, "A trodden lane is quicker than open grass (%d against %d ticks)." % [times[1], times[0]])


func _building_supplies() -> void:
	var sim := Sim.new()
	sim.new_game()
	var shop := sim._add_facility("workshop", Vector2i(31, 25), 0)
	shop.built = true
	shop.enabled = ["crates"]
	shop.recipe = "crates"
	shop.staff_target = 1
	sim.stock["boards"] = 4
	var yard := sim._add_site("build", Vector2(38, 38), {"boards": 10}, 10.0)
	sim.workers[0].pos = sim.access_pos(sim.store()) + Vector2(0, 6)
	_expect(sim._find_job(sim.workers[0], null).get("dst") == ["site", yard.id],
		"A new building gets the last boards ahead of an empty workbench.")


## Depots saved before customers could grow have neither marks nor telegram slots.
func _older_depot() -> void:
	var sim := _busy_platform()
	var state := sim.save_state()
	for field in ["telegrams_filled", "best_freight"]:
		state.erase(field)
	state["orders"] = state["orders"].filter(func(order): return not String(order["id"]).begins_with("t_"))
	for order in state["orders"]:
		for field in ["marks", "level", "extra_qty", "extra_price", "terms", "freights"]:
			order.erase(field)
	var restored := Sim.new()
	_expect(restored.load_state(state), "An older depot still loads.")
	_expect(restored.order_qty(restored.data.contract_index["s_logs"]) == 10 and restored.orders["t_1"].terms.is_empty(), "Its customers start on their original terms.")
	for tick in 1200:
		restored.tick()
	_expect(restored.time > 100.0, "The older depot keeps running.")
