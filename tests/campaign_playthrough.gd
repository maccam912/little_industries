extends SceneTree
## Play through the campaign with the same build, order, staffing and research commands as a player.
## Arguments: maximum simulation minutes, depot.cfg (or "-"), checkpoint directory,
## optional "expand" to duplicate busy workshops and "mail" or "mineral" for a single charter.

const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var minutes := float(args[0]) if args.size() > 0 else 3000.0
	var directory := args[2] if args.size() > 2 else ""
	var sim := Sim.new()
	if args.size() > 1 and args[1] != "-":
		var config := ConfigFile.new()
		if config.load(args[1]) != OK or not sim.load_state(config.get_value("depot", "sim", {})):
			push_error("Could not resume %s" % args[1])
			quit(1)
			return
	else:
		sim.new_game(7)
	var bot := Bot.new(sim)
	bot.quiet = true
	bot.expand_busy_lines = args.has("expand")
	for charter in ["mail", "mineral"]:
		if args.has(charter):
			bot.preferred_charter = charter
	var last_report := sim.time
	var chapter := sim.chapter_number()
	var limit := sim.time + minutes * 60
	print("Starting chapter %d at %.1f simulation minutes" % [chapter, sim.time / 60.0])
	while sim.time < limit and not sim.campaign_complete():
		sim.tick()
		bot.step()
		for event in sim.events:
			if event["type"] == "contract_done" or event["type"] == "goal_done":
				print("%7.1fm %s %s" % [sim.time / 60.0, event["type"], event["id"]])
				if event["type"] == "contract_done" and event["id"] == "p_trials":
					_checkpoint(sim, directory, "awaiting-acceptance")
		sim.events.clear()
		if chapter != sim.chapter_number():
			chapter = sim.chapter_number()
			_checkpoint(sim, directory, "chapter-%d" % chapter)
			print("Reached chapter %d at %.1f simulation minutes" % [chapter, sim.time / 60.0])
		if sim.time - last_report > 3600.0:
			last_report = sim.time
			_report(sim)
	if sim.campaign_complete():
		if bot.preferred_charter != "" and not sim.flags.has(bot.preferred_charter + "_charter"):
			push_error("The selected railway charter did not earn its licence.")
			quit(1)
			return
		_checkpoint(sim, directory, "trials")
		var old_capacity := sim.train_capacity()
		if not sim.cmd_commission_locomotive() or sim.train_capacity() <= old_capacity:
			push_error("The works engine could not enter scheduled freight service.")
			quit(1)
			return
		# See the engine make a complete departure, including its final career objective.
		var departure := false
		for tick in int((Sim.DAY_LENGTH + Sim.TRAIN_DWELL) / Sim.DT):
			sim.tick()
			for event in sim.events:
				if event["type"] == "train_left":
					departure = true
			sim.events.clear()
			if departure and sim.current_goal().is_empty():
				break
		if not departure or not sim.current_goal().is_empty():
			push_error("The commissioned engine did not complete the campaign and its next freight departure.")
			quit(1)
			return
		print("Campaign completed at %.1f simulation minutes. %d workers, %d facilities, %d full orders." % [
			sim.time / 60.0, sim.workers.size(), sim.facilities.size(), sim.full_orders])
		_checkpoint(sim, directory, "locomotive")
		quit()
	else:
		_report(sim)
		_checkpoint(sim, directory, "unfinished")
		quit(1)


func _report(sim: Sim) -> void:
	print("%.1fm  $%d  crew %d/%d  %d buildings  goal %s" % [sim.time / 60.0, sim.money,
		sim.workers.size(), sim.housing, sim.facilities.size(), sim.current_goal().get("title", "")])
	for site: Sim.Site in sim.sites.values():
		var short := {}
		for item in site.needs:
			var amount := int(site.needs[item]) - int(site.delivered.get(item, 0))
			if amount > 0:
				short[item] = amount
		print("  ", site.kind, " ", site.contract, " needs ", short)


func _checkpoint(sim: Sim, directory: String, label: String) -> void:
	if directory.is_empty():
		return
	DirAccess.make_dir_recursive_absolute(directory)
	var config := ConfigFile.new()
	config.set_value("depot", "version", 2)
	config.set_value("depot", "sim", sim.save_state())
	config.set_value("depot", "view", 0)
	config.set_value("depot", "focus", Vector2(32, 31))
	config.set_value("depot", "zoom", 1.0)
	var path := directory.path_join(label + ".cfg")
	if config.save(path) != OK:
		push_error("Could not write checkpoint %s" % path)
