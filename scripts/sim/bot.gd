extends RefCounted
## A scripted player for balance runs. It plays through the same commands as the interface,
## roughly the way an attentive newcomer would: follow the goals, staff what is built,
## reinvest when there is money to spare.

const Sim = preload("res://scripts/sim/sim.gd")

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
## Seconds the player takes between decisions.
var reaction := 4.0
var _clock := 0.0
var _reaction := 0.0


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
	if _orders() or _recipes() or _hire() or _build() or _upgrade() or _wagons():
		_reaction = reaction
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


func _wanted_count(type: String) -> int:
	if not sim.facility_unlocked(type):
		return 0
	match type:
		"forestry":
			if sim.flags.has("trusses") or sim.orders["p_piers"].active:
				return 3
			return 2 if sim.count_facilities("workshop") > 0 else 1
		"sawmill":
			return 2 if sim.flags.has("framing") else 1
	return 1


func _build() -> bool:
	for type in ["forestry", "sawmill", "workshop", "quarry", "stoneyard", "framing"]:
		if _count(type) >= _wanted_count(type):
			continue
		var def: Dictionary = sim.data.facilities[type]
		if sim.money < int(def["cost"]) + 30:
			return false
		var spot := _find_spot(type, ANCHORS[type][mini(_count(type), ANCHORS[type].size() - 1)])
		if spot.x < 0:
			continue
		if sim.cmd_place(type, spot, 0) != 0:
			_note("build %s at %s" % [type, spot])
			return true
	return false


func _find_spot(type: String, anchor: Vector2i) -> Vector2i:
	for radius in 9:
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
		if contract["type"] == "standing" or sim.money < int(contract.get("cost", 0)):
			continue
		if sim.cmd_set_order(order.id, true):
			_note("accept %s" % order.id)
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
	for tier in [1, 2]:
		for type in UPGRADE_ORDER:
			for facility: Sim.Facility in sim.facilities.values():
				if facility.type != type or facility.tier != tier or sim.upgrade_error(facility) != "":
					continue
				var next: Dictionary = sim.data.facilities[type]["tiers"][tier]
				if not _can_make(next["materials"]) or sim.money < int(next["cost"]) + 120:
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
	if need > sim.train_capacity() and sim.money >= sim.wagon_cost() + 250 and sim.cmd_add_wagon():
		_note("add wagon %d" % sim.wagons)
		return true
	return false
