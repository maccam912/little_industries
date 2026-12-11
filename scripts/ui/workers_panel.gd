extends "res://scripts/ui/panel_base.gd"
## The crew: who works where, what everyone is doing, and hiring.

var _beds: Label
var _hire: Button
var _hire_note: Label
var _rows := {}


func signature() -> String:
	return str(sim.workers.size())


func build() -> void:
	_rows.clear()
	var card := UI.panel("Card")
	var box := UI.vbox(8)
	var head := UI.hbox(8)
	head.add_child(UI.icon_image("house", 26, UI.BRASS))
	_beds = UI.label("", "Strong", 19)
	head.add_child(_beds)
	box.add_child(head)
	_hire_note = UI.label("", "MutedLabel", 16, true)
	box.add_child(_hire_note)
	_hire = UI.button("", "Primary")
	_hire.pressed.connect(_hire_worker)
	box.add_child(_hire)
	card.add_child(box)
	add_child(card)
	add_child(UI.label("Workers without a post carry goods and put up buildings. Give a building more workers from its panel.", "MutedLabel", 16, true))
	for worker: Sim.Worker in sim.workers:
		var row := UI.hbox(10)
		row.custom_minimum_size.y = 46
		var dot := UI.icon_image("workers", 24, UI.SAGE)
		row.add_child(dot)
		var name := UI.label(worker.name, "Strong", 18)
		name.custom_minimum_size.x = 64
		row.add_child(name)
		var post := UI.label("", "MutedLabel", 15, true)
		post.custom_minimum_size.x = 95
		row.add_child(post)
		var doing := UI.label("", "", 16, true)
		doing.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(doing)
		add_child(row)
		_rows[worker.id] = {"post": post, "doing": doing, "dot": dot}


func update() -> void:
	_beds.text = "%d of %d beds taken" % [sim.workers.size(), sim.housing]
	var cost := sim.hire_cost()
	_hire.text = "Hire a worker · %s" % UI.money(cost)
	if sim.workers.size() >= sim.housing:
		_hire.disabled = true
		_hire_note.text = "Town housing is full. Regional projects in Orders add beds." if sim.chapter_number() > 1 else "Riverbend is full. Build a cottage from Orders to make room."
	elif sim.money < cost:
		_hire.disabled = true
		_hire_note.text = "You need %s to hire. Each new worker costs a little more." % UI.money(cost)
	else:
		_hire.disabled = false
		_hire_note.text = "New workers arrive by the station and start hauling right away."
	for worker: Sim.Worker in sim.workers:
		if not _rows.has(worker.id):
			continue
		var row: Dictionary = _rows[worker.id]
		var facility: Sim.Facility = sim.facilities.get(worker.home)
		row["post"].text = Advisor.facility_name(sim, facility) if facility else "Hauler"
		row["doing"].text = _activity(worker, facility)
		row["dot"].modulate = UI.BRASS if facility else UI.SAGE


func _activity(worker: Sim.Worker, facility: Sim.Facility) -> String:
	var job := worker.job
	match job.get("kind", ""):
		"haul":
			var item := Advisor.item_name(sim, job["item"])
			var where := _place(job["dst"])
			if job["phase"] == 0:
				return "fetching %s for %s" % [item, where]
			return "carrying %s to %s" % [item, where]
		"build":
			return "building"
		"gather":
			return "felling a tree" if job.get("phase", 0) < 2 else "bringing logs back"
	if facility:
		if worker.at_post:
			return "at work" if facility.status == Sim.Status.WORKING else "waiting at the bench"
		return "walking to work"
	if worker.path_i < worker.path.size():
		return "heading to the fire"
	return "resting by the fire"


func _place(endpoint: Array) -> String:
	match endpoint[0]:
		"in", "out":
			var facility: Sim.Facility = sim.facilities.get(endpoint[1])
			return "the " + Advisor.facility_name(sim, facility).to_lower() if facility else "a building"
		"site":
			var site: Sim.Site = sim.sites.get(endpoint[1])
			if site and sim.data.contract_index.has(site.contract):
				return sim.data.contract_index[site.contract]["title"]
			if site and site.kind == "village":
				return "Riverbend"
			return "a building site"
		"stage":
			return "the platform"
		"train":
			return "the freight"
	return "the warehouse"


func _hire_worker() -> void:
	game.command_feedback(sim.cmd_hire(), "hire")
	game.reopen()
