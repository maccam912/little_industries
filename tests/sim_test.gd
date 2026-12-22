extends SceneTree
## Headless checks of the simulation: a save survives the config text format and resumes
## exactly, and a scripted player finishes the chapter in about an hour.

const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_round_trip()
	_freight_staging()
	_workshop_rotation()
	_workshop_record()
	_logistics()
	_blocked_operator_haul()
	_clear_own_output()
	_full_rack()
	_chapter()
	if _failures == 0:
		print("Simulation checks passed: save round trip, workshop rotation and chapter balance.")
	quit(1 if _failures else 0)


func _freight_staging() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	for order: Sim.Order in sim.orders.values():
		order.active = false
	var logs: Sim.Order = sim.orders["s_logs"]
	logs.active = true
	sim.train_phase = Sim.Train.LOADING
	sim.train_t = 0.0
	# Cargo already aboard a standing order does not stop the next batch being staged
	# into the remaining wagon space.
	logs.loaded = 10
	logs.staged = 0
	var stage_qty := 0
	for request in sim._requests():
		if request["dst"] == ["stage", "s_logs"]:
			stage_qty += int(request["qty"])
	_expect(stage_qty == 10, "A loading standing order keeps staging its next freight (staged %d)." % stage_qty)
	# But it does not put a second batch of the same contract aboard this train.
	logs.staged = 10
	for request in sim._requests():
		_expect(request["dst"] != ["train", "s_logs"], "A standing order loads only its contract quantity per train.")
	# Special contracts carry progress across trains, so cargo aboard counts toward
	# the contract total and must not be staged again.
	logs.active = false
	logs.loaded = 0
	logs.staged = 0
	var special: Sim.Order = sim.orders["x_harvest"]
	special.active = true
	special.unlocked = true
	special.loaded = int(sim.data.contract_index["x_harvest"]["qty"])
	special.staged = 0
	var special_stage := 0
	for request in sim._requests():
		if request["dst"] == ["stage", "x_harvest"]:
			special_stage += int(request["qty"])
	_expect(special_stage == 0, "A special contract does not restage cargo already aboard this train (%d)." % special_stage)


func _workshop_rotation() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	sim.flags["gears"] = true
	sim.flags["furniture"] = true
	sim._refresh_unlocks()
	sim.cmd_set_order("s_furniture", false)
	var shop := sim._add_facility("workshop", Vector2i(31, 25), 0)
	shop.built = true
	sim.cmd_set_staff(shop.id, 1)
	for item in ["furniture", "gears", "crates"]:
		sim.cmd_set_recipe(shop.id, item, true)
	shop.inbuf["boards"] = 30
	sim.stock["crates"] = 8
	sim.cmd_set_target("crates", 10)
	sim.cmd_set_target("gears", 2)
	sim.cmd_set_target("furniture", 1)

	_expect(_next_product(sim) == "crates", "The first product gets its turn even when other stock is empty.")
	var restored := Sim.new()
	_expect(restored.load_state(sim.save_state()), "A workshop saves between batches.")
	_expect(_next_product(restored) == "gears", "Loading continues with the next product.")
	sim.tick()
	var legacy := sim.save_state()
	for facility in legacy["facilities"]:
		facility.erase("last_completed_recipe")
	var imported := Sim.new()
	_expect(imported.load_state(legacy), "Saves from before recipe rotation still load.")
	_expect(_next_product(imported) == "gears", "The workshop finishes a batch started in an older save.")
	_expect(_next_product(restored) == "crates", "A missing furniture beam lets the next crate go ahead.")
	restored.stock["beams"] = 2
	_expect(_next_product(restored) == "gears", "Gears get the next turn after crates.")
	_expect(_next_product(restored) == "furniture", "Haulers supply the beam when furniture comes around.")
	_expect(_next_product(restored) == "", "The workshop stops when every target is filled.")
	restored.cmd_set_target("gears", 3)
	restored.cmd_set_recipe(shop.id, "gears", false)
	_expect(_next_product(restored) == "", "Switched-off products skip their turn even below target.")
	restored.cmd_set_recipe(shop.id, "gears", true)
	_expect(_next_product(restored) == "gears", "Only goods below their target resume production.")


func _next_product(sim: Sim) -> String:
	for tick in 900:
		sim.events.clear()
		sim.tick()
		for event in sim.events:
			if event["type"] == "produce":
				return event["item"]
	return ""


func _workshop_record() -> void:
	var sim := Sim.new()
	sim.new_game()
	var mill := sim._add_facility("sawmill", Vector2i(20, 24), 0)
	mill.built = true
	sim._produce(mill, "beams", 2)
	var site := sim._add_site("project", Vector2(44, 35), {"beams": 3}, 20.0)
	site.contract = "p_foundations"
	site.incoming["beams"] = 3
	sim._give(["site", site.id], "beams", 2, mill.id)
	sim._give(["site", site.id], "beams", 1)
	var resume := Sim.new()
	_expect(resume.load_state(sim.save_state()), "A work record saves alongside a project in progress.")
	var saved: Sim.Facility = resume.facilities[mill.id]
	_expect(saved.made_items == {"beams": 2}, "The mill remembers its own production by product.")
	_expect(saved.contributions == {"p_foundations": {"beams": 2}},
			"The work record credits only the material supplied directly from that mill.")


func _round_trip() -> void:
	var original := Sim.new()
	original.new_game(7)
	var bot := Bot.new(original)
	bot.quiet = true
	_advance(original, bot, 6.0)
	var config := ConfigFile.new()
	config.set_value("depot", "sim", original.save_state())
	var restored_config := ConfigFile.new()
	_expect(restored_config.parse(config.encode_to_text()) == OK, "A saved depot parses back from text.")
	var restored := Sim.new()
	_expect(restored.load_state(restored_config.get_value("depot", "sim", {})), "A saved depot loads.")
	_expect(restored.facilities.size() == original.facilities.size(), "Loading keeps every building.")
	_expect(restored.workers.size() == original.workers.size(), "Loading keeps every worker.")
	for i in 2 * 600:
		original.tick()
		restored.tick()
		original.events.clear()
		restored.events.clear()
	_expect(original.money == restored.money, "A loaded depot earns exactly what the original does (%d vs %d)." % [original.money, restored.money])
	_expect(original.stock == restored.stock, "A loaded depot keeps the same stock.")
	var same_places := true
	for i in original.workers.size():
		if original.workers[i].pos.distance_to(restored.workers[i].pos) > 0.001:
			same_places = false
	_expect(same_places, "A loaded depot moves its workers exactly as the original does.")

	var broken := original.save_state()
	broken["version"] = 99
	_expect(not Sim.new().load_state(broken), "Saves from another version are refused.")


func _logistics() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	for order: Sim.Order in sim.orders.values():
		order.active = false
	var mill := sim._add_facility("sawmill", Vector2i(31, 25), 0)
	mill.built = true
	mill.enabled = ["boards"]
	mill.recipe = "boards"
	mill.staff_target = 1
	mill.inbuf["logs"] = 4
	sim.stock["logs"] = 20
	sim._compute_demand()
	var target := sim._input_want(mill, "logs")
	_expect(target >= 12, "Input buffers hold at least twelve batches.")
	var replenishment := {}
	for request in sim._requests():
		if request["dst"] == ["in", mill.id] and request["item"] == "logs":
			replenishment = request
			break
	_expect(replenishment.get("qty", 0) == target - 4,
		"A hauler replenishes the enlarged buffer before the bench is empty.")
	var full := sim._add_facility("sawmill", Vector2i(50, 20), 0)
	full.built = true
	full.outbuf = {"beams": sim.out_capacity(full)}
	sim._requests_valid = false
	var worker: Sim.Worker = sim.workers[0]
	worker.home = 0
	worker.pos = Vector2(40, 20)
	var job := sim._find_job(worker, null)
	_expect(job.get("dst") == ["in", mill.id],
		"Input replenishment comes before clearing a full output yard.")
	worker.pos = sim.access_pos(full)
	job = sim._find_job(worker, null)
	_expect(job.get("src") == ["out", full.id],
		"A free hauler takes the closest available job first.")


func _blocked_operator_haul() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	for order: Sim.Order in sim.orders.values():
		order.active = false
	var post := sim._add_facility("sawmill", Vector2i(20, 24), 0)
	post.built = true
	post.staff_target = 1
	post.outbuf["boards"] = sim.out_capacity(post)
	sim.stock["boards"] = sim.store_capacity()
	var mill := sim._add_facility("sawmill", Vector2i(31, 25), 0)
	mill.built = true
	mill.enabled = ["boards"]
	mill.recipe = "boards"
	mill.staff_target = 1
	sim.stock["logs"] = 20
	var worker: Sim.Worker = sim.workers[0]
	worker.home = post.id
	worker.at_post = true
	worker.pos = sim.access_pos(post)
	post.staff = [worker.id]
	post.status = Sim.Status.OUTPUT_FULL
	post.blocked_for = 2.0
	worker.think = 0.0
	sim._requests_valid = false
	sim._tick_operator(worker, post)
	_expect(worker.job.get("kind") == "haul" and worker.job.get("dst") == ["in", mill.id],
		"With no room for their output, a blocked operator hauls for another facility.")


func _clear_own_output() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	for order: Sim.Order in sim.orders.values():
		order.active = false
	var mill := sim._add_facility("sawmill", Vector2i(20, 24), 0)
	mill.built = true
	mill.enabled = ["boards"]
	mill.outbuf["boards"] = sim.out_capacity(mill)
	mill.inbuf["logs"] = 2
	sim.stock["logs"] = 20  # An urgent input delivery competes for the same crew.
	sim.cmd_set_staff(mill.id, 2)
	for worker: Sim.Worker in sim.workers:
		if worker.home == mill.id:
			worker.pos = sim.spot_pos(mill, mill.staff.find(worker.id))
			worker.at_post = true
		else:
			worker.think = 60.0  # Keep regular haulers out of this pickup.
	sim.tick()
	var load := sim.carry_capacity()
	_expect(mill.status == Sim.Status.OUTPUT_FULL and mill.reserved.get("boards") == load
			and sim.store_incoming.get("boards") == load and sim._present_staff(mill) == 1,
		"One operator immediately books their own full rack for storage ahead of input refills.")
	for tick in 20:
		sim.tick()
	_expect(mill.progress > 0.0 and sim.stock["boards"] == 0 and mill.outbuf["boards"] == sim.out_capacity(mill) - load,
		"The other sawyer starts the next batch while the boards are still on the road.")
	for tick in 200:
		sim.tick()
		if sim._present_staff(mill) == 2:
			break
	_expect(sim.stock["boards"] == load and sim.store_incoming.get("boards") == 0
			and mill.reserved.get("boards") == 0 and sim._present_staff(mill) == 2,
		"The sawyer delivers once and returns to the same bench.")


## A surplus nobody can store must not hold up the other goods a shop makes.
func _full_rack() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	sim.flags["chapter1"] = true
	for order: Sim.Order in sim.orders.values():
		order.active = false
	for item in sim.targets:
		sim.targets[item] = 0
	var forge := sim._add_facility("forge", Vector2i(20, 24), 0)
	forge.built = true
	forge.enabled = ["billets", "tools"]
	forge.inbuf = {"iron": 30, "boards": 10}
	var room := sim.out_capacity(forge)
	# The target outgrew the warehouse, so billets back up into the yard.
	sim.cmd_set_target("billets", Sim.MAX_TARGET)
	sim.cmd_set_target("tools", 4)
	sim.stock["billets"] = sim.store_capacity()
	forge.outbuf["billets"] = room
	sim.cmd_set_staff(forge.id, 1)
	_expect(_next_product(sim) == "tools", "A full rack of billets does not stop the smiths making tools.")
	_expect(_next_product(sim) == "tools" and forge.outbuf["billets"] == room, "Billets lose their turn while they have nowhere to go.")
	for tick in 5:
		sim.tick()
	_expect(forge.status == Sim.Status.OUTPUT_FULL and Advisor.explain(sim, forge)["item"] == "billets",
		"With the tools made, the forge names the product it has no room for.")
	sim.stock["billets"] = 0
	_expect(_next_product(sim) == "billets", "Billets resume once their rack is cleared.")

	# The waste from one product never stops the product itself.
	var mill := sim._add_facility("flour_mill", Vector2i(26, 24), 0)
	mill.built = true
	mill.enabled = ["flour"]
	mill.inbuf = {"wheat": 8}
	mill.outbuf["bran"] = sim.out_capacity(mill)
	sim.flags["chapter2"] = true
	sim.cmd_set_target("billets", 0)
	sim.cmd_set_target("flour", 4)
	sim.stock["bran"] = sim.store_capacity()
	sim.cmd_set_staff(mill.id, 1)
	_expect(_next_product(sim) == "flour", "Bran nobody wants does not stop the flour.")


func _chapter() -> void:
	var sim := Sim.new()
	sim.new_game(7)
	var bot := Bot.new(sim)
	bot.quiet = true
	var limit := 90.0 * 60.0
	while not sim.chapter_done and sim.time < limit:
		sim.tick()
		bot.step()
		sim.events.clear()
	var minutes := sim.time / 60.0
	for i in 20:
		sim.tick()
	_expect(sim.chapter_done, "The scripted player finishes the bridge within 90 minutes.")
	_expect(minutes >= 40.0 and minutes <= 75.0, "The chapter takes about an hour (%.1f minutes)." % minutes)
	_expect(sim.flags.has("g:deck"), "The deck objective completes with the bridge.")


func _advance(sim: Sim, bot: Bot, minutes: float) -> void:
	for i in int(minutes * 600):
		sim.tick()
		bot.step()
		sim.events.clear()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
