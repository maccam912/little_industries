extends SceneTree
## Plays the campaign with the scripted player and explains where the time goes: what each
## project waited for, the longest quiet spells, freight fill, idle cash and who was busy.
## Run: godot --headless --path . --script res://tests/pacing.gd -- MINUTES [DEPOT.cfg or -] [seed=N] [stop=CHAPTER] [save=DIR] [mail|mineral]
## save= keeps a depot at the start of each chapter, so one chapter can be tuned on its own.

const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")

## Things a player would notice and act on.
const BEATS := ["goal_done", "contract_done", "built", "upgraded", "lot_built", "bridge_stage", "motor_fitted",
	"regional_chapter_done", "order_new", "customer_grown", "telegram_filled"]

var sim: Sim
var unlocked := {}
var started := {}
var supplied := {}
var arrivals := {}
var beats := []
var hours := []


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var minutes := float(args[0]) if args.size() > 0 else 90.0
	var world_seed := 7
	var stop := 99
	var keep := ""
	for arg in args:
		if arg.begins_with("seed="):
			world_seed = int(arg.trim_prefix("seed="))
		elif arg.begins_with("stop="):
			stop = int(arg.trim_prefix("stop="))
		elif arg.begins_with("save="):
			keep = arg.trim_prefix("save=")
	sim = Sim.new()
	if args.size() > 1 and args[1].ends_with(".cfg"):
		var config := ConfigFile.new()
		if config.load(args[1]) != OK or not sim.load_state(config.get_value("depot", "sim", {})):
			push_error("Could not open %s" % args[1])
			quit(1)
			return
	else:
		sim.new_game(world_seed)
	var bot := Bot.new(sim)
	bot.quiet = true
	bot.expand_busy_lines = true
	for charter in ["mail", "mineral"]:
		if args.has(charter):
			bot.preferred_charter = charter
	var from := sim.time
	var limit := from + minutes * 60.0
	var next_hour := from + 1200.0
	var income := 0
	var fills := []
	var crew := {"working": 0.0, "hauling": 0.0, "building": 0.0, "waiting": 0.0}
	var chapter := sim.chapter_number()
	var chapter_from := from
	while sim.time < limit and not sim.campaign_complete() and sim.chapter_number() < stop:
		sim.tick()
		bot.step()
		for event in sim.events:
			if BEATS.has(event["type"]):
				beats.append([sim.time, event["type"], str(event.get("id", event.get("facility", "")))])
			if event["type"] == "contract_done":
				_project(event["id"])
			elif event["type"] == "train_left":
				income += event["total"]
				var load := 0
				for line in event["lines"]:
					load += line["qty"]
				fills.append(float(load) / sim.train_capacity())
		sim.events.clear()
		if roundi(sim.time * 10.0) % 10 == 0:
			_watch(crew)
		if chapter != sim.chapter_number():
			print("=== chapter %d took %.1f min (at %.1f)" % [chapter, (sim.time - chapter_from) / 60.0, sim.time / 60.0])
			chapter = sim.chapter_number()
			chapter_from = sim.time
			if keep != "":
				var depot := ConfigFile.new()
				depot.set_value("depot", "version", Sim.SAVE_VERSION)
				depot.set_value("depot", "view", 0)
				depot.set_value("depot", "sim", sim.save_state())
				DirAccess.make_dir_recursive_absolute(keep)
				if depot.save(keep.path_join("chapter-%d.cfg" % chapter)) != OK:
					push_error("Could not save the depot at chapter %d." % chapter)
		if sim.time >= next_hour:
			next_hour += 1200.0
			_hour(income, fills, crew)
			income = 0
			fills.clear()
			for key in crew:
				crew[key] = 0.0
	print("--- 20-minute ledger (income is freight only)")
	for line in hours:
		print(line)
	_quiet(from)
	print("RESULT %s at %.1f min | earned $%d | $%d in hand | crew %d | %d buildings" % [
		"campaign complete" if sim.campaign_complete() else "chapter %d" % sim.chapter_number(), sim.time / 60.0,
		sim.earned_total, sim.money, sim.workers.size(), sim.facilities.size()])
	quit()


func _watch(crew: Dictionary) -> void:
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.unlocked and not unlocked.has(order.id):
			unlocked[order.id] = sim.time
		if order.active and not started.has(order.id):
			started[order.id] = sim.time
		if order.active and order.site != 0 and not supplied.has(order.id) and sim._site_ready(sim.sites[order.site]):
			supplied[order.id] = sim.time
		if order.active and sim.sites.has(order.site):
			var site: Sim.Site = sim.sites[order.site]
			for item in site.needs:
				if int(site.delivered.get(item, 0)) >= int(site.needs[item]) and not arrivals.has([order.id, item]):
					arrivals[[order.id, item]] = sim.time
	for worker: Sim.Worker in sim.workers:
		var kind: String = worker.job.get("kind", "")
		if kind == "haul":
			crew["hauling"] += 1.0
		elif kind == "build":
			crew["building"] += 1.0
		elif kind == "gather" or worker.anim == "work":
			crew["working"] += 1.0
		else:
			crew["waiting"] += 1.0


func _project(id: String) -> void:
	var contract: Dictionary = sim.data.contract_index[id]
	if not started.has(id) or contract["type"] == "standing":
		return
	var open: float = unlocked.get(id, started[id])
	var ready: float = supplied.get(id, sim.time)
	# When each kind of goods was complete, slowest first: the top one is what the project really waited for.
	var waits := []
	for key in arrivals:
		if key[0] == id:
			waits.append([(arrivals[key] - started[id]) / 60.0, key[1]])
	waits.sort_custom(func(a, b): return a[0] > b[0])
	print("%7.1fm  %-20s saved up %5.1f  supplied %5.1f  built %4.1f  %s" % [sim.time / 60.0, id,
		(started[id] - open) / 60.0, (ready - started[id]) / 60.0, (sim.time - ready) / 60.0,
		", ".join(waits.map(func(wait): return "%s %.0f" % [wait[1], wait[0]]))])


func _hour(income: int, fills: Array, crew: Dictionary) -> void:
	var total := 0.0
	for key in crew:
		total += crew[key]
	var fill := 0.0
	for value in fills:
		fill += value
	hours.append("%6.0fm ch%d  $%-7d income/day $%-6d wagons %d filled %3d%%  crew %3d/%-3d work %2d%% haul %2d%% build %2d%% wait %2d%%  %d buildings, %d%% busy" % [
		sim.time / 60.0, sim.chapter_number(), sim.money, income / maxi(fills.size(), 1), sim.wagons, roundi(100.0 * fill / maxi(fills.size(), 1)),
		sim.workers.size(), sim.housing, roundi(100.0 * crew["working"] / total), roundi(100.0 * crew["hauling"] / total),
		roundi(100.0 * crew["building"] / total), roundi(100.0 * crew["waiting"] / total), sim.facilities.size(), _busy()])


func _busy() -> int:
	var share := 0.0
	var count := 0
	for facility: Sim.Facility in sim.facilities.values():
		if facility.built and sim.max_staff(facility) > 0:
			count += 1
			var sum := 0.0
			for kind in facility.times:
				for value in kind:
					sum += value
			for value in facility.times[Sim.Stat.WORK]:
				share += value / maxf(sum, 1.0)
	return roundi(100.0 * share / maxi(count, 1))


func _quiet(from: float) -> void:
	var gaps := []
	var last := from
	for beat in beats:
		gaps.append([beat[0] - last, last, beat[1] + " " + beat[2]])
		last = beat[0]
	gaps.append([sim.time - last, last, "(end)"])
	gaps.sort_custom(func(a, b): return a[0] > b[0])
	var line := []
	for gap in gaps.slice(0, 10):
		line.append("%.1f min from %.0f until %s" % [gap[0] / 60.0, gap[1] / 60.0, gap[2]])
	print("--- %d beats, one every %.1f min. Longest quiet spells:\n    %s" % [beats.size(), (sim.time - from) / 60.0 / maxi(beats.size(), 1), "\n    ".join(line)])
