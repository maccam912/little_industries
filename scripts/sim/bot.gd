extends RefCounted
## A scripted player for balance runs. It plays through the same commands as the interface,
## roughly the way an attentive newcomer would: follow the goals, staff what is built,
## reinvest when there is money to spare.

const Sim = preload("res://scripts/sim/sim.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")

const ANCHORS := {
	"forestry": [Vector2i(25, 21), Vector2i(31, 21), Vector2i(17, 25), Vector2i(36, 21)],
	"sawmill": [Vector2i(21, 26), Vector2i(21, 30)],
	"workshop": [Vector2i(31, 25), Vector2i(17, 30)],
	"quarry": [Vector2i(27, 38), Vector2i(31, 40)],
	"stoneyard": [Vector2i(32, 38), Vector2i(21, 38)],
	"framing": [Vector2i(36, 38), Vector2i(17, 38)],
}
const UPGRADE_ORDER := ["warehouse", "sawmill", "forestry", "workshop", "quarry", "stoneyard", "framing"]

var sim: Sim
var notes := []
var hauler_share := 0.3
var quiet := false
var expand_busy_lines := false
## Optionally play the works with a single customer charter.
var preferred_charter := ""
## Seconds the player takes between decisions.
var reaction := 4.0
var _clock := 0.0
var _reaction := 0.0
var _dispatched := 0


func _init(target: Sim) -> void:
	sim = target


func step() -> void:
	_clock += Sim.DT
	if _clock < 1.0:
		return
	_clock = 0.0
	# A person takes a moment between decisions.
	_reaction -= 1.0
	if _reaction > 0.0:
		return
	var acted := false
	if sim.chapter_done:
		acted = _orders() or _grow() or _dispatch() or _recipes() or _motor() or _build() or _hire() or _upgrade() or _wagons()
	else:
		acted = _orders() or _grow() or _recipes() or _hire() or _build() or _upgrade() or _wagons()
	if acted:
		_reaction = reaction
	if expand_busy_lines and sim.chapter_done:
		_protect()
		if sim.day != _dispatched and sim.train_phase == Sim.Train.AWAY:
			_dispatched = sim.day
			_consign()
	_staff()


func _note(text: String) -> void:
	if quiet and not (text.begins_with("GOAL") or text.begins_with("---") or text.begins_with("  ")):
		return
	notes.append("%5.1f min  $%-5d %s" % [sim.time / 60.0, sim.money, text])


func _count(type: String) -> int:
	var count := 0
	for facility: Sim.Facility in sim.facilities.values():
		if facility.type == type:
			count += 1
	return count


## Money set aside for the next project. Extra benches, upgrades and wagons wait for it.
func _savings() -> int:
	if not sim.chapter_done:
		return 0
	var goal := 0
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if contract["type"] == "project" and order.unlocked and not order.active and not order.done:
			var cost := int(contract.get("cost", 0))
			goal = cost if goal == 0 else mini(goal, cost)
	return goal


func _wanted_count(type: String) -> int:
	if not sim.facility_unlocked(type):
		return 0
	match type:
		"forestry":
			if sim.flags.has("trusses") or sim.orders["p_piers"].active:
				return 3
			return 2 if sim.count_facilities("workshop") > 0 else 1
		"sawmill":
			return 2 if sim.flags.has("framing") or (sim.workers.size() >= 12 and sim.target_shortfall("boards") > 40) else 1
		"recycling_plant":
			# The bot never raises its targets, so it has no surplus worth burning.
			return 0
	return 1


## Add a second or third line once every bench of a kind has been flat out for a while.
func _expand(type: String, base: int) -> int:
	if not expand_busy_lines or not sim.chapter_done or base == 0:
		return base
	var have := _count(type)
	var cost := int(sim.data.facilities[type]["cost"])
	if have < base or sim.money < cost * 2 + 600 + _savings() or sim.free_workers() < 4:
		return base
	for facility: Sim.Facility in sim.facilities.values():
		if facility.type == type and (not facility.built or facility.site != 0 or facility.tier < 2 or Advisor.utilisation(facility) < 0.75):
			return base
	return mini(have + 1, 5 if type in ["forestry", "sawmill"] else 3)


## Hold back goods a project is short of, and what goes into them, from the freight.
func _protect() -> void:
	var needed := {}
	for site: Sim.Site in sim.sites.values():
		for item in Advisor.site_missing(sim, site):
			needed[item] = true
			var recipe: String = sim.data.recipe_for(item)
			for ingredient in sim.data.recipes[recipe]["inputs"]:
				needed[ingredient] = true
	for contract: Dictionary in sim.data.contracts:
		if contract["type"] == "standing":
			var hold := 40 if needed.has(contract["item"]) else 0
			if int(sim.export_reserve.get(contract["item"], 0)) != hold:
				sim.cmd_set_reserve(contract["item"], hold)


## Once the wagons are oversubscribed, give the space to the goods worth most and let the
## cheapest customers wait.
func _consign() -> void:
	var room := sim.train_capacity()
	var regulars := []
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if not contract.has("item") or not order.unlocked or order.done:
			continue
		if contract["type"] == "standing":
			regulars.append(contract)
		elif order.active:
			room -= mini(sim.order_need(contract), roundi(sim.daily_capacity(contract["item"])))
	regulars.sort_custom(func(a, b): return sim.order_price(a) > sim.order_price(b))
	for contract: Dictionary in regulars:
		var active := room > 0
		room -= mini(sim.order_qty(contract), roundi(sim.daily_capacity(contract["item"])))
		if sim.orders[contract["id"]].active != active:
			sim.cmd_set_order(contract["id"], active)


func _build() -> bool:
	for type in sim.data.facilities:
		if not sim.data.facilities[type].get("buildable", false):
			continue
		if _count(type) >= _expand(type, _wanted_count(type)):
			continue
		var def: Dictionary = sim.data.facilities[type]
		if sim.money < int(def["cost"]) + 30:
			return false
		var preferred: Array = def.get("preferred_tile", [26, 22])
		var anchors: Array = ANCHORS.get(type, [Vector2i(preferred[0], preferred[1])])
		var spot := _find_spot(type, anchors[mini(_count(type), anchors.size() - 1)])
		if spot.x < 0:
			continue
		if sim.cmd_place(type, spot, 0) != 0:
			_note("build %s at %s" % [type, spot])
			return true
	return false


func _find_spot(type: String, anchor: Vector2i) -> Vector2i:
	for radius in (maxi(Sim.W, Sim.H) if sim.chapter_done else 9):
		for dy in range(-radius, radius + 1):
			for dx in range(-radius, radius + 1):
				if maxi(absi(dx), absi(dy)) != radius:
					continue
				var tile := anchor + Vector2i(dx, dy)
				if sim.placement_error(type, tile, 0) == "":
					return tile
	return Vector2i(-1, -1)


func _orders() -> bool:
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if not order.unlocked or order.done or order.active:
			continue
		if preferred_charter != "":
			var other := "x_mail_" if preferred_charter == "mineral" else "x_mineral_"
			if order.id.begins_with(other):
				continue
		if contract["type"] == "standing" or sim.money < int(contract.get("cost", 0)):
			continue
		if sim.cmd_set_order(order.id, true):
			_note("accept %s" % order.id)
			return true
	return false


## Take the bigger order where the line has slack to fill it, and the better rate elsewhere.
func _grow() -> bool:
	for contract: Dictionary in sim.data.contracts:
		if not sim.growth_ready(contract["id"]):
			continue
		var wanted := sim.order_qty(contract) + int(sim.growth_terms(contract["id"])["qty"])
		var volume := sim.daily_capacity(contract["item"]) > wanted * 1.25 and sim.wagons < Sim.MAX_WAGONS
		if sim.cmd_grow_order(contract["id"], "volume" if volume else "rate"):
			_note("grow %s by %s" % [contract["id"], "volume" if volume else "rate"])
			return true
	return false


func _recipes() -> bool:
	var changed := false
	for facility: Sim.Facility in sim.facilities.values():
		if not facility.built:
			continue
		for recipe in sim.data.facilities[facility.type].get("recipes", []):
			if sim.recipe_unlocked(recipe) and not facility.enabled.has(recipe):
				sim.cmd_set_recipe(facility.id, recipe, true)
				changed = true
	return changed


func _dispatch() -> bool:
	if not sim.priority_order.is_empty():
		return false
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.active and contract["type"] in ["special", "telegram"] and contract.has("item") and sim.available(contract["item"]) > 0:
			return sim.cmd_prioritize_order(order.id)
	return false


func _motor() -> bool:
	if not sim.flags.has("first_current") or sim.power_used() >= sim.power_capacity():
		return false
	for type in ["sawmill", "furnace", "wireworks", "machine_shop", "electrical_works", "rolling_mill", "forge", "press"]:
		for facility: Sim.Facility in sim.facilities.values():
			if facility.type == type and sim.cmd_retrofit(facility.id):
				return true
	return false


func _min_haulers() -> int:
	return maxi(1, ceili(sim.workers.size() * hauler_share))


## Keep a share of the crew hauling. Put the rest wherever there is work and materials,
## and pull people back from benches that have been waiting a while.
func _staff() -> void:
	var neediest: Sim.Facility = null
	var neediest_key := INF
	var slackest: Sim.Facility = null
	for facility: Sim.Facility in sim.facilities.values():
		if not facility.built or sim.max_staff(facility) == 0:
			continue
		var busy := facility.status in [Sim.Status.WORKING, Sim.Status.STAFF_AWAY, Sim.Status.NO_STAFF]
		var waiting := facility.blocked_for > 40.0 and facility.status in [Sim.Status.TARGET_MET, Sim.Status.WAIT_INPUT, Sim.Status.NO_RESOURCE]
		if busy and facility.staff_target < sim.max_staff(facility):
			var key := facility.staff_target * 10.0 + (0.0 if sim.data.facilities[facility.type]["kind"] == "gather" else 1.0)
			if key < neediest_key:
				neediest_key = key
				neediest = facility
		if waiting and facility.staff_target > 1 and slackest == null:
			slackest = facility
	var spare := sim.free_workers() - _min_haulers()
	if slackest != null and (spare < 0 or neediest != null):
		sim.cmd_set_staff(slackest.id, slackest.staff_target - 1)
	elif neediest != null and (spare > 0 or (neediest.staff_target == 0 and sim.free_workers() > 0)):
		sim.cmd_set_staff(neediest.id, neediest.staff_target + 1)


func _hire() -> bool:
	if sim.workers.size() < sim.housing and sim.money >= sim.hire_cost() + 40 and sim.goal_index >= 2:
		if sim.cmd_hire():
			_note("hire worker %d" % sim.workers.size())
			return true
	return false


func _upgrade() -> bool:
	var types: Array = sim.data.facilities.keys() if sim.chapter_done else UPGRADE_ORDER
	var savings := _savings()
	for tier in [1, 2]:
		for type in types:
			if sim.data.facilities[type]["tiers"].size() <= tier:
				continue
			for facility: Sim.Facility in sim.facilities.values():
				if facility.type != type or facility.tier != tier or sim.upgrade_error(facility) != "":
					continue
				var next: Dictionary = sim.data.facilities[type]["tiers"][tier]
				if not _can_make(next["materials"]) or sim.money < int(next["cost"]) + 120 + savings:
					continue
				if sim.cmd_upgrade(facility.id):
					_note("upgrade %s to tier %d" % [type, tier + 1])
					return true
	return false


func _can_make(materials: Dictionary) -> bool:
	for item in materials:
		var recipe := sim.data.recipe_for(item)
		if recipe == "" or not sim.recipe_unlocked(recipe):
			return false
		var found := false
		for type in sim.data.facilities_for(recipe):
			if sim.count_facilities(type) > 0:
				found = true
		if not found:
			return false
	return true


func _wagons() -> bool:
	var need := 0
	for contract: Dictionary in sim.data.contracts:
		if contract.has("item") and sim.orders[contract["id"]].active:
			need += sim.order_need(contract)
	if need > sim.train_capacity() and sim.money >= sim.wagon_cost() + 250 + _savings() and sim.cmd_add_wagon():
		_note("add wagon %d" % sim.wagons)
		return true
	return false
