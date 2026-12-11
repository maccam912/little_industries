extends SceneTree
## Regional freight, workshop power and the engine continue to work across a saved game.

const Sim = preload("res://scripts/sim/sim.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")
var failures := 0


func _initialize() -> void:
	_catalogue()
	_return_freight()
	_freight_in_transit()
	_returnable_crates()
	_workshop_feed()
	_input_warnings()
	_first_motor_delivery()
	_charters()
	_acceptance_run()
	_motors_and_engine()
	if failures == 0:
		print("Campaign checks passed: catalogue, sprites, freight, motor retrofits and engine commissioning.")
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
	var grove := sim._add_facility("orchard", Vector2i(55, 40), 0)
	grove.built = true
	sim.stock["crates"] = 8
	sim.stock["apples"] = sim.store_capacity() - 2
	sim.siding_stock = {"ore": 30, "apples": 20}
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
