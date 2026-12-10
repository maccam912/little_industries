extends SceneTree
## Plays the first chapter with the scripted player and reports how the hour unfolds.
## Run: godot --headless --path . --script res://tests/balance.gd [-- minutes]

const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")


func _initialize() -> void:
	var minutes := 90.0
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		minutes = float(args[0])
	var sim := Sim.new()
	sim.new_game(7)
	var bot := Bot.new(sim)
	bot.quiet = not args.has("v")
	if args.size() > 1 and args[1].is_valid_float():
		bot.hauler_share = float(args[1])
	if args.size() > 2 and args[2].is_valid_float():
		bot.reaction = float(args[2])
	var ticks := int(minutes * 60.0 / Sim.DT)
	var finished := -1.0
	var verbose := args.has("v")
	var next_report := 300.0 if verbose else 600.0
	var income := 0
	for i in ticks:
		sim.tick()
		bot.step()
		for event in sim.events:
			match event["type"]:
				"goal_done":
					bot._note("GOAL %s (+$%d)" % [event["id"], event["reward"]])
				"contract_done":
					bot._note("CONTRACT %s (+$%d)" % [event["id"], event["reward"]])
				"train_left":
					income += event["total"]
				"chapter_done":
					finished = sim.time
		sim.events.clear()
		if sim.time >= next_report:
			next_report += 300.0 if verbose else 600.0
			bot._note("--- freight $%d in 5 min | workers %d/%d free %d | %s" % [income, sim.workers.size(), sim.housing, sim.free_workers(), _facilities(sim)])
			income = 0
			bot._note("    stock %s | staged %s" % [_stock(sim), _staged(sim)])
			if verbose:
				for site: Sim.Site in sim.sites.values():
					bot._note("    site %s %s needs %s got %s coming %s labour %.0f/%.0f" % [site.kind, site.contract, site.needs, site.delivered, site.incoming, site.labor_done, site.labor])
		if finished > 0.0 and sim.time > finished + 30.0:
			break
	for line in bot.notes:
		print(line)
	print("RESULT bridge %s, earned $%d, money $%d, workers %d" % [
		"finished at %.1f min" % (finished / 60.0) if finished > 0.0 else "NOT finished", sim.earned_total, sim.money, sim.workers.size()])
	quit()


func _lines(lines: Array) -> String:
	var parts := []
	for line in lines:
		parts.append("%s×%d%s" % [line["item"], line["qty"], "*" if line["full"] else ""])
	return " ".join(parts)


func _staged(sim: Sim) -> String:
	var parts := []
	for order: Sim.Order in sim.orders.values():
		if order.staged > 0:
			parts.append("%s %d" % [order.id, order.staged])
	return ", ".join(parts)


func _stock(sim: Sim) -> String:
	var parts := []
	for item in sim.stock:
		if sim.stock[item] > 0:
			parts.append("%s %d" % [item, sim.stock[item]])
	return ", ".join(parts)


func _facilities(sim: Sim) -> String:
	var parts := []
	for facility: Sim.Facility in sim.facilities.values():
		if facility.type == "warehouse":
			parts.append("wh%d" % facility.tier)
			continue
		var total := 0.0
		for kind in facility.times.size():
			for value in facility.times[kind]:
				total += value
		var work := 0.0
		for value in facility.times[Sim.Stat.WORK]:
			work += value
		parts.append("%s%d[%d]%d%%" % [facility.type.substr(0, 4), facility.tier, facility.staff.size(), roundi(100.0 * work / maxf(total, 1.0))])
	return " ".join(parts)
