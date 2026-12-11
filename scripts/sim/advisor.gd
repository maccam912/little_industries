extends RefCounted
## Explains what a facility is doing in plain language: a headline, the cause and what to do.
## The same words appear on the inspector, the production list and the status bubbles' cards.

const Sim = preload("res://scripts/sim/sim.gd")

enum Tone { GOOD, NOTE, WARN }


static func item_name(sim: Sim, item: String) -> String:
	return String(sim.data.items[item]["name"]).to_lower() if sim.data.items.has(item) else item


static func facility_name(sim: Sim, facility: Sim.Facility) -> String:
	return sim.data.facilities[facility.type]["name"]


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
	match facility.status:
		Sim.Status.UPGRADING:
			return {"headline": "Upgrading", "cause": "The crew is fitting the new equipment.", "action": "", "tone": Tone.NOTE}
		Sim.Status.PAUSED:
			return {"headline": "Paused", "cause": "You paused this building.", "action": "Resume it to start work again.", "tone": Tone.NOTE}
		Sim.Status.WORKING:
			if def["kind"] == "gather":
				return {"headline": "Felling timber", "cause": "Loggers are cutting mature trees nearby.", "action": "", "tone": Tone.GOOD}
			return {"headline": "Making " + making, "cause": "", "action": "", "tone": Tone.GOOD}
		Sim.Status.STAFF_AWAY:
			return {"headline": "Crew is fetching materials", "cause": "Everyone else is busy, so the crew carries its own stock.",
				"action": "Hire a worker to keep a hauler free.", "tone": Tone.NOTE}
		Sim.Status.NO_STAFF:
			if facility.staff_target == 0:
				return {"headline": "No one works here", "cause": "No workers are assigned.", "action": "Tap + under Workers.", "tone": Tone.WARN}
			return {"headline": "Waiting for a worker", "cause": "Every worker already has a post.",
				"action": "Hire someone, or take a worker from another building.", "tone": Tone.WARN}
		Sim.Status.TARGET_MET:
			return {"headline": "Idle: stock targets met", "cause": "Nothing it makes is needed right now.",
				"action": "Accept more orders, raise a stock target, or move its workers elsewhere.", "tone": Tone.NOTE}
		Sim.Status.NO_RESOURCE:
			return {"headline": "No grown trees in reach", "cause": "The loggers have cut everything within reach. Saplings take about five minutes to grow.",
				"action": "Build another camp beside untouched forest.", "tone": Tone.WARN}
		Sim.Status.OUTPUT_FULL:
			var cause := "Finished %s are piling up faster than they are collected." % making
			var action := "Hire workers to haul, or switch this building to another product."
			if sim.store_room(_main_output(sim, facility)) <= 0:
				cause = "The warehouse has no room left for %s." % making
				action = "Accept an order that uses them, or upgrade the warehouse."
			return {"headline": "Output yard full", "cause": cause, "action": action, "tone": Tone.WARN}
		Sim.Status.WAIT_INPUT:
			var item := facility.wait_item
			var name := item_name(sim, item)
			if sim.branch_cargo.get(item, 0) > 0 and sim.branch_leg == 2:
				return {"headline": "Waiting for " + name, "cause": "The incoming train is carrying the next load.",
					"action": "Haulers can collect the load when it reaches Riverbend.", "tone": Tone.NOTE}
			if sim.siding_stock.get(item, 0) > 0 and sim.stock.get(item, 0) <= 0:
				return {"headline": "Waiting for " + name, "cause": "The next load is at the Iron Hills siding.",
					"action": "Choose a freight priority in Valley Railway.", "tone": Tone.NOTE}
			if sim.available(item) > 0:
				return {"headline": "Waiting for " + name, "cause": "There are %s in stock, but every hauler is busy." % name,
					"action": "Hire a worker, or set this building's priority to High.", "tone": Tone.WARN}
			var makers := producers(sim, item)
			var built := false
			var enabled := false
			var paused := false
			var recipes := sim.data.recipes_for(item)
			for other: Sim.Facility in sim.facilities.values():
				if other.built and makers.has(facility_name(sim, other)):
					built = true
					for recipe in other.enabled:
						if recipes.has(recipe) and sim.recipe_unlocked(recipe):
							if other.paused:
								paused = true
							else:
								enabled = true
			if not built:
				return {"headline": "Waiting for " + name, "cause": "Nothing in the valley makes %s yet." % name,
					"action": "Build a %s." % " or ".join(makers), "tone": Tone.WARN}
			if not enabled:
				if paused:
					return {"headline": "Waiting for " + name, "cause": "The shop assigned to make it is paused.",
						"action": "Resume production at the %s." % makers[0], "tone": Tone.WARN}
				return {"headline": "Waiting for " + name, "cause": "No working shop has this recipe switched on.",
					"action": "Open the %s and choose a recipe for %s." % [makers[0], name], "tone": Tone.WARN}
			return {"headline": "Waiting for " + name, "cause": "Your %s cannot keep up." % " and ".join(makers),
				"action": "Give the %s more workers, upgrade it, or build another." % makers[0], "tone": Tone.WARN}
	return {"headline": "", "cause": "", "action": "", "tone": Tone.NOTE}


static func _main_output(sim: Sim, facility: Sim.Facility) -> String:
	if facility.recipe == "":
		return ""
	return sim.data.recipes[facility.recipe]["outputs"].keys()[0]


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
	var worst: Sim.Facility = null
	var worst_score := 0.25
	for facility: Sim.Facility in sim.facilities.values():
		if not facility.built or sim.data.facilities[facility.type]["kind"] == "store" or facility.paused:
			continue
		var share := shares(facility)
		var score: float = share.get(Sim.Stat.INPUT, 0.0) + share.get(Sim.Stat.OUTPUT, 0.0) + share.get(Sim.Stat.STAFF, 0.0) * 0.8
		if score > worst_score:
			worst_score = score
			worst = facility
	if worst == null:
		return {}
	var info := explain(sim, worst)
	if info["tone"] != Tone.WARN:
		var share := shares(worst)
		if share.get(Sim.Stat.INPUT, 0.0) >= share.get(Sim.Stat.OUTPUT, 0.0):
			info = {"headline": "%s often waits for materials" % facility_name(sim, worst),
				"cause": "It spent %d%% of the last two minutes waiting." % roundi(share[Sim.Stat.INPUT] * 100.0),
				"action": "Check what feeds it and add workers there.", "tone": Tone.WARN}
		else:
			info = {"headline": "%s's yard keeps filling up" % facility_name(sim, worst),
				"cause": "Its goods wait %d%% of the time to be collected." % roundi(share.get(Sim.Stat.OUTPUT, 0.0) * 100.0),
				"action": "Hire workers so someone is free to haul.", "tone": Tone.WARN}
	else:
		info = info.duplicate()
		info["headline"] = "%s: %s" % [facility_name(sim, worst), String(info["headline"]).to_lower()]
	info["facility"] = worst.id
	return info


## Share of the last two minutes spent working.
static func utilisation(facility: Sim.Facility) -> float:
	return shares(facility).get(Sim.Stat.WORK, 0.0)
