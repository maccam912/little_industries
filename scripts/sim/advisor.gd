extends RefCounted
## Explains what a facility is doing in plain language: a headline, the cause and what to do.
## The same words appear on the inspector, the production list and the status bubbles' cards.

const Sim = preload("res://scripts/sim/sim.gd")
const STALLS := [Sim.Status.WAIT_INPUT, Sim.Status.NO_STAFF, Sim.Status.NO_RESOURCE]

enum Tone { GOOD, NOTE, WARN }
enum Supplier { BUILDING, OFF, PAUSED, EMPTY, STAFFED }


static func item_name(sim: Sim, item: String) -> String:
	return String(sim.data.items[item]["name"]).to_lower() if sim.data.items.has(item) else item


static func facility_name(sim: Sim, facility: Sim.Facility) -> String:
	var name: String = sim.data.facilities[facility.type]["name"]
	for other: Sim.Facility in sim.facilities.values():
		if other.type == facility.type and other.id != facility.id:
			return "%s No. %d" % [name, facility.id]
	return name


## A second Ada gets her own initial. Hiring more people later never changes
## an existing initial, and save files keep the original first names.
static func worker_name(sim: Sim, worker: Sim.Worker) -> String:
	var shared := false
	var earlier := 0
	for other: Sim.Worker in sim.workers:
		if other.name == worker.name and other.id != worker.id:
			shared = true
			if other.id < worker.id:
				earlier += 1
	if not shared:
		return worker.name
	var alphabet := "ABCDEFGHIJKLMNOPQRSTUVWXYZ"
	if earlier >= alphabet.length():
		return "%s %d" % [worker.name, worker.id]
	# Step through all 26 initials before repeating, starting at a different letter for each name.
	var initial := (worker.name.unicode_at(0) + 11 * earlier) % alphabet.length()
	return "%s %s." % [worker.name, alphabet[initial]]


static func producers(sim: Sim, item: String) -> Array:
	var names := []
	for recipe in sim.data.recipes_for(item):
		for type in sim.data.facilities_for(recipe):
			var name: String = sim.data.facilities[type]["name"]
			if not names.has(name):
				names.append(name)
	return names


## Seconds of each Stat kind in the rolling window, and their total.
static func shares(facility: Sim.Facility) -> Dictionary:
	var totals := {}
	var sum := 0.0
	for kind in facility.times.size():
		var value := 0.0
		for seconds in facility.times[kind]:
			value += seconds
		totals[kind] = value
		sum += value
	var out := {}
	for kind in totals:
		out[kind] = totals[kind] / sum if sum > 0.0 else 0.0
	return out


static func has_stalled(facility: Sim.Facility, delay: float = 4.0) -> bool:
	if facility.status == Sim.Status.NO_STAFF and not facility.staff.is_empty():
		return false
	var duration := facility.input_wait_for if facility.status == Sim.Status.WAIT_INPUT else facility.blocked_for
	return facility.built and not facility.paused and facility.status in STALLS and duration > delay


static func explain(sim: Sim, facility: Sim.Facility) -> Dictionary:
	var def: Dictionary = sim.data.facilities[facility.type]
	if not facility.built:
		return _site(sim, facility)
	if def["kind"] == "store":
		return {"headline": "Storing goods", "cause": "Unassigned workers haul between here, your buildings and the platform.",
			"action": "", "tone": Tone.GOOD}
	if def["kind"] == "office":
		for site: Sim.Site in sim.sites.values():
			if site.kind == "research":
				return {"headline": "Proving " + sim.data.contract_index[site.contract]["title"],
					"cause": "The test crew is collecting parts and assembling the prototype.",
					"action": "Open engineering plans to see the deliveries.", "tone": Tone.GOOD}
		return {"headline": "Drawing tables ready", "cause": "The engineers can take on another prototype.",
			"action": "Choose a design in engineering plans.", "tone": Tone.NOTE}
	var making := ""
	if facility.recipe != "":
		making = item_name(sim, sim.data.recipes[facility.recipe]["outputs"].keys()[0])
	if facility.paused:
		return {"headline": "Paused", "cause": "The crew is standing by.", "action": "Resume to start work again.", "tone": Tone.NOTE}
	if def["kind"] == "recycler" and facility.status != Sim.Status.NO_STAFF:
		return _burning(sim, facility)
	if def["kind"] != "recycler" and facility.enabled.is_empty() and facility.progress <= 0.0 and facility.status != Sim.Status.UPGRADING:
		for recipe in def["recipes"]:
			if sim.recipe_unlocked(recipe):
				return {"headline": "No product selected", "cause": "All the recipes here are switched off.",
					"action": "Choose what to make under Products.", "tone": Tone.NOTE}
		return {"headline": "Waiting for plans", "cause": "No recipes are available here yet.", "action": "", "tone": Tone.NOTE}
	match facility.status:
		Sim.Status.UPGRADING:
			return {"headline": "Upgrading", "cause": "The crew is fitting the new equipment.", "action": "", "tone": Tone.NOTE}
		Sim.Status.PAUSED:
			return {"headline": "Ready to resume", "cause": "Work will resume when the clock starts.", "action": "", "tone": Tone.NOTE}
		Sim.Status.WORKING:
			if def["kind"] == "gather":
				return {"headline": "Felling timber", "cause": "Loggers are cutting mature trees nearby.", "action": "", "tone": Tone.GOOD}
			return {"headline": "Making " + making, "cause": "", "action": "", "tone": Tone.GOOD}
		Sim.Status.STAFF_AWAY:
			return {"headline": "Crew on the way", "cause": "The crew will start once they reach the bench.",
				"action": "", "tone": Tone.NOTE}
		Sim.Status.NO_STAFF:
			if not facility.staff.is_empty():
				return {"headline": "Crew assigned", "cause": "The crew will start once they arrive.", "action": "", "tone": Tone.NOTE}
			if facility.staff_target == 0:
				var action := "Tap + under Workers." if sim.free_workers() > 0 else "Move a worker from another building or hire someone."
				return {"headline": "No crew assigned", "cause": "", "action": action, "tone": Tone.WARN}
			return {"headline": "Waiting for a worker", "cause": "Every worker already has a post.",
				"action": "Hire someone, or take a worker from another building.", "tone": Tone.WARN}
		Sim.Status.TARGET_MET:
			return {"headline": "Stock targets met", "cause": "The crew can lend a hand elsewhere.",
				"action": "Take another order or raise a target in Stock.", "tone": Tone.NOTE}
		Sim.Status.NO_RESOURCE:
			return {"headline": "No grown trees in reach", "cause": "The loggers have cut everything within reach. Saplings take about five minutes to grow.",
				"action": "Build another camp beside untouched forest.", "tone": Tone.WARN}
		Sim.Status.OUTPUT_FULL:
			var pile: String = sim.data.recipes[facility.recipe]["outputs"].keys()[0] if facility.recipe != "" else ""
			for item in sim.full_racks(facility):
				pile = item
				if facility.reserved.get(item, 0) > 0:
					return {"headline": "No room for more " + item_name(sim, item), "cause": "A worker is collecting %s." % item_name(sim, item),
						"action": "", "item": item, "tone": Tone.NOTE}
			var headline := "No room for more " + item_name(sim, pile) if pile != "" else "Output yard full"
			var cause := "The crew needs room to set down the next batch."
			var action := "The crew can haul finished goods while they wait."
			if pile != "" and sim.store_room(pile) <= 0 and sim.siding_room(facility, pile) <= 0:
				cause = "The warehouse and this yard are both full of %s." % item_name(sim, pile)
				action = "Lower its target in Stock, or take an order that uses it."
				var info := {"headline": headline, "cause": cause, "action": action, "item": pile, "tone": Tone.NOTE}
				var plant := recycling_plant(sim)
				if plant:
					info["action"] += " The recycling plant can burn whatever is above the target."
					info["supplier"] = plant.id
				elif sim.facility_unlocked("recycling_plant"):
					info["action"] += " A recycling plant can burn whatever is above the target."
				elif sim.store().tier < sim.data.facilities[sim.store().type]["tiers"].size():
					info["action"] += " You can also upgrade the warehouse."
				return info
			return {"headline": headline, "cause": cause, "action": action, "item": pile, "tone": Tone.NOTE}
		Sim.Status.WAIT_INPUT:
			var item := facility.wait_item
			var name := item_name(sim, item)
			var stopped := has_stalled(facility)
			var delivery_tone := Tone.WARN if stopped else Tone.NOTE
			if facility.incoming.get(item, 0) > 0:
				return {"headline": "Waiting for " + name, "cause": "A hauler has the next delivery booked.",
					"action": "", "tone": delivery_tone}
			if (facility.type == "orchard" and item == "crates" and sim.flags.has("siding")
					and sim.route_mode != "ore" and sim.siding_stock.get(item, 0) == 0):
				if sim.branch_cargo.get(item, 0) > 0 and sim.branch_leg == 1:
					return {"headline": "Waiting for crates", "cause": "The branch train is bringing empty crates to the orchard.",
						"action": "Haulers can collect them at the siding.", "tone": Tone.NOTE}
				if sim.stock.get(item, 0) > sim.stock_reserved.get(item, 0):
					return {"headline": "Waiting for crates", "cause": "Empty crates are ready for the next branch train.",
						"action": "Choose Orchard service in Valley to send more per trip." if sim.route_mode == "mixed" else "", "tone": Tone.NOTE}
			if sim.branch_cargo.get(item, 0) > 0 and sim.branch_leg == 2 and sim.stock.get(item, 0) <= 0:
				return {"headline": "Waiting for " + name, "cause": "The incoming train is carrying the next load.",
					"action": "Haulers can collect the load when it reaches Riverbend.", "tone": Tone.NOTE}
			if sim.siding_stock.get(item, 0) > 0 and sim.stock.get(item, 0) <= 0 and sim._branch_takes(item):
				return {"headline": "Waiting for " + name, "cause": "The next load is at the Iron Hills siding.",
					"action": "Haulers can cross the bridge between trains.", "tone": Tone.NOTE}
			if sim.available(item) > 0:
				var action := "Raise this building’s priority." if facility.priority < 2 else "Free up a worker to haul."
				return {"headline": "Waiting for " + name, "cause": "The next delivery still needs a hauler.",
					"action": action if stopped else "", "tone": delivery_tone}
			return _supply_advice(sim, facility, item)
	return {"headline": "", "cause": "", "action": "", "tone": Tone.NOTE}


## The first recycling plant ready for work, or null.
static func recycling_plant(sim: Sim) -> Sim.Facility:
	for facility: Sim.Facility in sim.facilities.values():
		if facility.built and sim.data.facilities[facility.type]["kind"] == "recycler":
			return facility
	return null


static func _burning(sim: Sim, facility: Sim.Facility) -> Dictionary:
	if facility.status == Sim.Status.WORKING:
		var left: int = facility.inbuf.get(facility.fire["item"], 0)
		return {"headline": "Burning " + item_name(sim, facility.fire["item"]),
			"cause": "%d on the fire%s." % [facility.fire["qty"], " and %d waiting" % left if left > 0 else ""],
			"action": "", "tone": Tone.GOOD}
	if facility.status == Sim.Status.STAFF_AWAY:
		for item in facility.incoming:
			if facility.incoming[item] > 0:
				return {"headline": "Fetching " + item_name(sim, item), "cause": "The crew is out collecting the next load.",
					"action": "", "tone": Tone.GOOD}
		return {"headline": "Crew on the way", "cause": "The crew will start once they reach the fire.", "action": "", "tone": Tone.NOTE}
	if not facility.scrap.is_empty():
		return {"headline": "Collecting %s next" % item_name(sim, facility.scrap[0]), "cause": "The crew fetches the goods, then burns them.",
			"action": "", "tone": Tone.NOTE}
	return {"headline": "Nothing to burn", "cause": "The crew can lend a hand elsewhere.",
		"action": "Tick a good below to clear the extra.", "tone": Tone.NOTE}


## Prefer a working supplier. If none can run, point at the specific shop to fix.
static func _supply_advice(sim: Sim, facility: Sim.Facility, item: String) -> Dictionary:
	var name := item_name(sim, item)
	var info := {"headline": "Waiting for " + name, "cause": "", "action": "", "tone": Tone.WARN}
	var supplier: Sim.Facility
	var best := -1
	for recipe in sim.data.recipes_for(item):
		for other: Sim.Facility in sim.facilities.values():
			if not sim.data.facilities_for(recipe).has(other.type):
				continue
			var rank := Supplier.BUILDING
			if other.built:
				rank = Supplier.OFF
				if other.enabled.has(recipe) and sim.recipe_unlocked(recipe):
					rank = Supplier.EMPTY if other.staff.is_empty() else Supplier.STAFFED
					if other.paused:
						rank = Supplier.PAUSED
			if rank > best:
				best = rank
				supplier = other
	if not supplier:
		info["cause"] = "Nothing in the valley makes %s yet." % name
		info["action"] = "Build a %s." % " or ".join(producers(sim, item))
		return info
	var shop := facility_name(sim, supplier)
	if supplier != facility:
		info["supplier"] = supplier.id
	match best:
		Supplier.BUILDING:
			info["cause"] = "%s is still under construction." % shop
			info["action"] = "Check which materials the builders still need."
		Supplier.OFF:
			info["cause"] = "No shop has this recipe switched on."
			info["action"] = "Choose %s under Products at %s." % [name, shop]
		Supplier.PAUSED:
			info["cause"] = "Production at %s is paused." % shop
			info["action"] = "Resume work there."
		Supplier.EMPTY:
			info["cause"] = "%s has no crew." % shop
			info["action"] = "Assign a worker there."
		Supplier.STAFFED:
			if supplier == facility:
				info["cause"] = "This shop also makes %s." % name
				info["action"] = "Keep the recipe on and raise its target in Stock."
			elif supplier.status == Sim.Status.WAIT_INPUT:
				info["cause"] = "%s needs %s first." % [shop, item_name(sim, supplier.wait_item)]
				info["action"] = "Follow that ingredient in Stock."
			elif supplier.status == Sim.Status.NO_RESOURCE:
				info["cause"] = "%s has no grown trees in reach." % shop
				info["action"] = "Wait for saplings to grow or open another camp."
			else:
				info["cause"] = "%s hasn’t caught up yet." % shop
				info["action"] = "Add a worker there." if supplier.staff.size() < sim.max_staff(supplier) else "Check the queue there or open another shop."
	return info


static func _site(sim: Sim, facility: Sim.Facility) -> Dictionary:
	var site: Sim.Site = sim.sites.get(facility.site)
	if site == null:
		return {"headline": "Under construction", "cause": "", "action": "", "tone": Tone.NOTE}
	var missing := site_missing(sim, site)
	if missing.is_empty():
		return {"headline": "Builders at work", "cause": "All materials are on site.", "action": "", "tone": Tone.GOOD}
	var parts := []
	for item in missing:
		parts.append("%d %s" % [missing[item], item_name(sim, item)])
	return {"headline": "Waiting for materials", "cause": "Still needs " + ", ".join(parts) + ".",
		"action": "Haulers bring them as they are made.", "tone": Tone.NOTE}


static func site_missing(sim: Sim, site: Sim.Site) -> Dictionary:
	var missing := {}
	for item in site.needs:
		var short: int = site.needs[item] - site.delivered.get(item, 0)
		if short > 0:
			missing[item] = short
	return missing


## The one thing most worth fixing in the whole depot, or an empty Dictionary.
static func bottleneck(sim: Sim) -> Dictionary:
	if sim.stat_window() < 30.0:
		return {}
	var worst := {}
	var worst_score := 0.25
	for facility: Sim.Facility in sim.facilities.values():
		if not has_stalled(facility):
			continue
		var share := shares(facility)
		var score: float = share.get(Sim.Stat.INPUT, 0.0) + share.get(Sim.Stat.OUTPUT, 0.0) + share.get(Sim.Stat.STAFF, 0.0) * 0.8
		if score > worst_score:
			var info := explain(sim, facility)
			if info["tone"] != Tone.WARN:
				continue
			worst_score = score
			info["headline"] = "%s: %s" % [facility_name(sim, facility), String(info["headline"]).to_lower()]
			info["facility"] = facility.id
			worst = info
	return worst


## Share of the last two minutes spent working.
static func utilisation(facility: Sim.Facility) -> float:
	return shares(facility).get(Sim.Stat.WORK, 0.0)
