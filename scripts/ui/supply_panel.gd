extends "res://scripts/ui/panel_base.gd"
## Follow a component from an order, through its recipe, to a real workshop or shipment.

var item: String
var _amount: Label
var _jobs: Label
var _rates: Label
var _inputs := {}
var _workshops := {}
var _freight: Label
var _locate: Button
var _target := {}
var _reserve: Label
var _steps := {}


func _init(owner: Control, product: String) -> void:
	super(owner)
	item = product


func signature() -> String:
	var parts := [str(sim.flags.size())]
	for facility: Sim.Facility in sim.facilities.values():
		if _produces(facility.type):
			parts.append("%d/%d" % [facility.id, int(facility.built)])
	return ",".join(parts)


func _produces(type: String) -> bool:
	for recipe in sim.data.facilities[type].get("recipes", []):
		if sim.data.recipes[recipe]["outputs"].has(item):
			return true
	return false


func build() -> void:
	_inputs.clear()
	_workshops.clear()
	var card := UI.panel("Paper")
	var text := UI.vbox(2)
	_amount = UI.label("", "InkTitle", 22, true)
	_jobs = UI.label("", "InkMuted", 16, true)
	_rates = UI.label("", "InkMuted", 16, true)
	text.add_child(_amount)
	text.add_child(_jobs)
	text.add_child(_rates)
	_freight = UI.label("", "InkMuted", 16, true)
	text.add_child(_freight)
	text.add_child(UI.label(sim.data.items[item]["blurb"], "Ink", 16, true))
	card.add_child(text)
	add_child(card)
	_locate = UI.button("", "", "locate", UI.SMALL_TAP)
	_locate.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_locate.pressed.connect(_locate_cargo)
	add_child(_locate)
	_build_reserve()
	for recipe_id in sim.data.recipes_for(item):
		var recipe: Dictionary = sim.data.recipes[recipe_id]
		var inputs: Dictionary = recipe["inputs"]
		var quantity: int = recipe["outputs"][item]
		var unit: String = sim.data.items[item]["one"] if quantity == 1 else Advisor.item_name(sim, item)
		section(recipe["name"], "%d %s per batch" % [quantity, unit])
		if not sim.recipe_unlocked(recipe_id):
			for flag: String in recipe["requires"]:
				if sim.flags.has(flag):
					continue
				for contract: Dictionary in sim.data.contracts:
					if not contract.get("grants", []).has(flag):
						continue
					add_child(UI.label("This recipe opens after “%s”." % contract["title"], "MutedLabel", 16, true))
					if contract["type"] == "research" and int(contract["chapter"]) <= sim.chapter_number():
						var plans := UI.button("View engineering plans", "", "upgrade", UI.SMALL_TAP)
						plans.pressed.connect(game.open_panel.bind("engineering", contract["id"]))
						add_child(plans)
					break
		for type in sim.data.facilities_for(recipe_id):
			var found := false
			for facility: Sim.Facility in sim.facilities.values():
				if facility.type != type:
					continue
				found = true
				var station := UI.panel("Card")
				var details := UI.vbox(4)
				var status := UI.label("", "", 16, true)
				details.add_child(status)
				var inspect := UI.button("Inspect " + Advisor.facility_name(sim, facility), "", "locate", UI.SMALL_TAP)
				inspect.pressed.connect(game.inspect_facility.bind(facility.id, true))
				details.add_child(inspect)
				station.add_child(details)
				add_child(station)
				_workshops[status] = [facility.id, recipe_id]
			if not found and sim.facility_unlocked(type):
				var build_station := UI.button("Build " + String(sim.data.facilities[type]["name"]), "", "build", UI.SMALL_TAP)
				build_station.pressed.connect(game.open_panel.bind("build", type))
				add_child(build_station)
			elif not found:
				add_child(UI.label("%s opens later in the valley." % sim.data.facilities[type]["name"], "MutedLabel", 16, true))

		for component in inputs:
			var button := UI.button("", "", "", UI.SMALL_TAP)
			button.alignment = HORIZONTAL_ALIGNMENT_LEFT
			button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			button.pressed.connect(game.open_panel.bind("supply", component))
			add_child(button)
			_inputs[button] = [component, inputs[component], recipe_id]
		for container in recipe.get("returns", {}):
			add_child(UI.label("%d %s return to the output yard per batch." % [recipe["returns"][container], Advisor.item_name(sim, container)], "MutedLabel", 16, true))


func _build_reserve() -> void:
	_steps.clear()
	_reserve = null
	# A reserve only limits recurring sales. Let old depots clear any other reserves.
	var relevant: bool = sim.export_reserve.get(item, 0) > 0
	for contract: Dictionary in sim.data.contracts:
		if contract["type"] == "standing" and contract["item"] == item:
			relevant = true
			break
	if not relevant:
		return
	var reserve := UI.hbox(6)
	reserve.add_child(UI.label("Keep back from standing orders", "MutedLabel", 16, true))
	for step in [-10, -1, 0, 1, 10]:
		if step == 0:
			_reserve = UI.label("", "Strong", 18)
			_reserve.custom_minimum_size.x = 36
			_reserve.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			reserve.add_child(_reserve)
			continue
		var button := UI.button(("+" if step > 0 else "−") + str(absi(step)), "", "", UI.SMALL_TAP)
		button.custom_minimum_size.x = UI.SMALL_TAP
		button.pressed.connect(_set_reserve.bind(step))
		reserve.add_child(button)
		_steps[step] = button
	add_child(reserve)


func _set_reserve(step: int) -> void:
	sim.cmd_set_reserve(item, int(sim.export_reserve.get(item, 0)) + step)
	game.command_feedback(true)
	update()


func _place(kind: String, description: String, tile := Vector2.ZERO) -> Dictionary:
	return {"kind": kind, "description": description, "tile": tile}


## Read the actual pools and jobs. A reserved pickup is separate from a load in a
## worker's hands, and siding stock stays distinct from goods already on the train.
func _cargo(product: String, bench: int = 0) -> Dictionary:
	var carried := 0
	var collectors := 0
	var for_bench := 0
	var collecting_for_bench := 0
	var carrier := {}
	var bench_load := {}
	var pickup := {}
	var name := Advisor.item_name(sim, product)
	for worker: Sim.Worker in sim.workers:
		var job := worker.job
		var hauling: bool = job.get("kind") == "haul" and job.get("item") == product
		var to_bench: bool = bench != 0 and hauling and job["dst"] == ["in", bench]
		if hauling and job.get("phase") == 0:
			collectors += 1
			if to_bench:
				collecting_for_bench += int(job["qty"])
				if pickup.is_empty():
					pickup = _pickup_location(job["src"])
		if worker.carry_item == product and worker.carry_qty > 0:
			carried += worker.carry_qty
			var load := _place("worker", "carried by %s" % Advisor.worker_name(sim, worker), worker.pos)
			load["worker"] = worker
			if carrier.is_empty():
				carrier = load
			if to_bench:
				for_bench += worker.carry_qty
				if bench_load.is_empty():
					bench_load = load
	var yards := 0
	var pile := {}
	for facility: Sim.Facility in sim.facilities.values():
		var count := int(facility.outbuf.get(product, 0))
		yards += count
		if count > 0 and pile.is_empty():
			pile = _pickup_location(["out", facility.id])
	var staged := 0
	var loaded := 0
	var platform := {}
	for contract: Dictionary in sim.data.contracts:
		if contract.get("item") == product:
			var order: Sim.Order = sim.orders[contract["id"]]
			staged += order.staged
			loaded += order.loaded
			if order.staged > 0 and platform.is_empty():
				platform = _place("platform", "freight platform", sim.stage_pos(order.id))
	var branch := int(sim.branch_cargo.get(product, 0))
	var siding := int(sim.siding_stock.get(product, 0))
	var warehouse := int(sim.stock.get(product, 0))
	var location := bench_load
	if location.is_empty(): location = pickup
	if location.is_empty(): location = carrier
	if location.is_empty() and branch > 0: location = _place("branch", "branch train")
	if location.is_empty(): location = pile
	if location.is_empty() and warehouse > 0: location = _pickup_location(["store", 0])
	if location.is_empty() and siding > 0: location = _pickup_location(["siding", 0])
	if location.is_empty(): location = platform
	if location.is_empty() and loaded > 0: location = _place("freight", "main-line freight")
	return {"warehouse": warehouse, "yards": yards, "carried": carried, "collectors": collectors,
		"branch": branch, "siding": siding, "staged": staged, "loaded": loaded, "for_bench": for_bench,
		"collecting_for_bench": collecting_for_bench, "location": location, "name": name}


func _pickup_location(source: Array) -> Dictionary:
	match source[0]:
		"out":
			var facility: Sim.Facility = sim.facilities.get(source[1])
			if facility:
				var definition: Dictionary = sim.data.facilities[facility.type]
				var tile := sim.facility_point(facility, definition.get("out_pile", definition["access"]))
				return _place("yard", Advisor.facility_name(sim, facility) + " output yard", tile)
		"store":
			return _place("store", "warehouse", sim.access_pos(sim.store()))
		"siding":
			return _place("siding", "Iron Hills siding", sim.regional_site(2))
	return {}


func _rail_loads(cargo: Dictionary) -> Array:
	var parts := []
	if cargo["branch"] > 0:
		var destination := "Riverbend" if sim.branch_leg == 2 else "Iron Hills"
		parts.append("%d aboard the branch train to %s" % [cargo["branch"], destination])
	if cargo["siding"] > 0:
		parts.append("%d at the Iron Hills siding" % cargo["siding"])
	return parts


func _locate_cargo() -> void:
	update()
	if _target.is_empty():
		return
	var target := _target.duplicate()
	game.close_panel()
	match target["kind"]:
		"branch", "freight":
			game.world.follow_train(target["kind"] == "branch")
		"worker":
			game.world.follow_worker(target["worker"])
			game.world.float_text(target["tile"], target["description"], UI.BRASS)
		_:
			game.world.look_at_tile(target["tile"], 1.25)
			game.world.float_text(target["tile"], target["description"], UI.BRASS)
	game.audio.ui("select")


func update() -> void:
	var floor_qty := int(sim.export_reserve.get(item, 0))
	if _reserve:
		_reserve.text = str(floor_qty)
		for step in _steps:
			_steps[step].disabled = floor_qty <= 0 if step < 0 else floor_qty >= Sim.MAX_TARGET
	var cargo := _cargo(item)
	_amount.text = "%d in store · %d in output yards" % [cargo["warehouse"], cargo["yards"]]
	var on_foot := []
	if cargo["carried"] > 0: on_foot.append("%d carried by workers" % cargo["carried"])
	if cargo["collectors"] > 0: on_foot.append("%d collecting a load" % cargo["collectors"])
	_jobs.text = " · ".join(on_foot)
	_jobs.visible = not on_foot.is_empty()
	var rail := _rail_loads(cargo)
	if cargo["staged"] > 0: rail.append("%d on the freight platform" % cargo["staged"])
	if cargo["loaded"] > 0: rail.append("%d loaded on the main-line freight" % cargo["loaded"])
	_freight.text = " · ".join(rail)
	_freight.visible = not rail.is_empty()
	_rates.text = "Made %.1f/min · used %.1f/min" % [sim.rate_per_minute(sim.made_ring, item), sim.rate_per_minute(sim.used_ring, item)]
	for button: Button in _inputs:
		var component: String = _inputs[button][0]
		button.text = "%s ×%d   ·   %d in store" % [sim.data.items[component]["name"], _inputs[button][1], sim.stock.get(component, 0)]

	var waiting := {}
	var other_wait := {}
	for label: Label in _workshops:
		var facility: Sim.Facility = sim.facilities[_workshops[label][0]]
		var recipe_id: String = _workshops[label][1]
		var enabled := facility.enabled.has(recipe_id)
		var running_other := facility.recipe != "" and facility.recipe != recipe_id
		var detail: String = Advisor.explain(sim, facility)["headline"]
		if running_other:
			var method: String = sim.data.recipes[facility.recipe]["name"]
			if facility.status == Sim.Status.WORKING:
				detail = "Running “%s”." % method
			elif facility.status == Sim.Status.WAIT_INPUT:
				detail = "Current recipe · " + method
			else:
				detail += "\nCurrent recipe · " + method
			if not enabled: detail += " This recipe is switched off."
		elif facility.built and not enabled:
			detail = "This recipe is switched off here."
		if running_other and enabled and sim.rack_full(facility, item):
			detail += "\nThis yard has no room for more %s." % Advisor.item_name(sim, item)
		if enabled and facility.status == Sim.Status.WAIT_INPUT and facility.wait_item != "" and sim.data.recipes.has(facility.recipe):
			var ingredient := facility.wait_item
			var delivery := _cargo(ingredient, facility.id)
			var required := int(sim.data.recipes[facility.recipe]["inputs"].get(ingredient, 0))
			var status := "Waiting for %s · %d/%d at this bench." % [delivery["name"], facility.inbuf.get(ingredient, 0), required]
			var parts := _rail_loads(delivery)
			if delivery["for_bench"] > 0:
				parts.push_front("%d being carried to this bench" % delivery["for_bench"])
			if delivery["collecting_for_bench"] > 0:
				parts.push_front("%d assigned for pickup for this bench" % delivery["collecting_for_bench"])
			if delivery["for_bench"] == 0 and delivery["collecting_for_bench"] == 0:
				if delivery["warehouse"] > 0:
					parts.append("%d in the warehouse" % delivery["warehouse"])
				elif delivery["yards"] > 0:
					parts.append("%d in output yards" % delivery["yards"])
			if not parts.is_empty():
				status += "\n" + " · ".join(parts)
			detail = detail + "\n" + status if running_other else status
			if not delivery["location"].is_empty():
				if not running_other and waiting.is_empty(): waiting = delivery
				if running_other and other_wait.is_empty(): other_wait = delivery
		label.text = detail

	var subject := cargo
	if not waiting.is_empty():
		subject = waiting
	elif cargo["location"].is_empty():
		if not other_wait.is_empty():
			subject = other_wait
		else:
			for ingredient in _inputs.values():
				if not sim.recipe_unlocked(ingredient[2]):
					continue
				var delivery := _cargo(ingredient[0])
				if not delivery["location"].is_empty():
					subject = delivery
					break
	_target = subject["location"]
	_locate.visible = not _target.is_empty()
	if _locate.visible:
		var action := "Follow" if _target["kind"] in ["worker", "branch", "freight"] else "Locate"
		_locate.text = "%s %s · %s" % [action, subject["name"], _target["description"]]
