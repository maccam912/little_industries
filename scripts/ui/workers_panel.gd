extends "res://scripts/ui/panel_base.gd"
## The crew: who works where, what everyone is doing, and hiring.

enum Group { EVERYONE, AT_BUILDINGS, HAULERS, RESTING }

var _beds: Label
var _hire: Button
var _hire_note: Label
var _housing: Button
var _housing_id := ""
var _group := Group.EVERYONE
var _empty: Label
var _rows := {}


func signature() -> String:
	return str(sim.workers.size())


func save_ui_state() -> Dictionary:
	return {"group": _group}


func restore_ui_state(state: Dictionary) -> void:
	_group = state.group


func build() -> void:
	_rows.clear()
	var card := UI.panel("Card")
	var box := UI.vbox(8)
	var head := UI.hbox(8)
	head.add_child(UI.icon_image("house", 26, UI.BRASS))
	_beds = UI.label("", "Strong", 19, true)
	head.add_child(_beds)
	box.add_child(head)
	_hire_note = UI.label("", "MutedLabel", 16, true)
	box.add_child(_hire_note)
	_hire = UI.button("", "Primary")
	_hire.pressed.connect(_hire_worker)
	box.add_child(_hire)
	_housing = UI.button("See the order", "Primary", "orders", UI.SMALL_TAP)
	_housing.pressed.connect(func(): game.open_panel("orders", _housing_id))
	box.add_child(_housing)
	card.add_child(box)
	add_child(card)
	var group := OptionButton.new()
	for option in ["Everyone", "Assigned to buildings", "Haulers and builders", "Between jobs"]:
		group.add_item(option)
	group.select(_group)
	group.custom_minimum_size.y = UI.SMALL_TAP
	group.item_selected.connect(_choose_group)
	add_child(group)
	add_child(UI.label("Tap a worker to follow them. Drag the map to stop.", "MutedLabel", 16, true))
	_empty = UI.label("", "MutedLabel", 17, true)
	add_child(_empty)
	for worker: Sim.Worker in sim.workers:
		var follow := UI.button("", "Flat", "", 68)
		follow.pressed.connect(_follow.bind(worker))
		var row := UI.hbox(6)
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var portrait := UI.image(null, Vector2(54, 54))
		row.add_child(portrait)
		var info := UI.vbox(1)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		var post := UI.label("", "Strong", 18)
		var doing := UI.label("", "MutedLabel", 16)
		for label in [post, doing]:
			label.clip_text = true
			label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			info.add_child(label)
		row.add_child(info)
		row.add_child(UI.icon_image("locate", 24, UI.SAGE))
		follow.add_child(row)
		add_child(follow)
		_rows[worker.id] = {"name": Advisor.worker_name(sim, worker), "post": post, "doing": doing,
			"portrait": portrait, "role": "", "button": follow}


func _choose_group(index: int) -> void:
	_group = index
	update()


func _matches(worker: Sim.Worker) -> bool:
	match _group:
		Group.AT_BUILDINGS: return worker.home != 0
		Group.HAULERS: return worker.home == 0
		Group.RESTING: return worker.home == 0 and worker.job.is_empty()
	return true


func _follow(worker: Sim.Worker) -> void:
	game.close_panel()
	game.world.follow_worker(worker)
	game.toast("Following %s · drag to stop" % Advisor.worker_name(sim, worker), "workers")


func _next_housing() -> Dictionary:
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract.id]
		if order.unlocked and not order.done and contract.get("housing", 0) > 0:
			return contract
	return {}


func update() -> void:
	_beds.text = "%d of %d beds taken  ·  %d haulers" % [sim.workers.size(), sim.housing, sim.free_workers()]
	var cost := sim.hire_cost()
	_hire.text = "Hire a worker · %s" % UI.money(cost)
	var full := sim.workers.size() >= sim.housing
	_hire.visible = not full
	_hire.disabled = full or sim.money < cost
	_housing.hide()
	if full:
		var contract := _next_housing()
		if contract.is_empty():
			_hire_note.text = "No empty beds. Move workers between buildings or free up a hauler by reducing a crew."
		else:
			_housing_id = contract.id
			_hire_note.text = "No empty beds. Finish “%s” to make room for %d more workers." % [contract.title, contract.housing]
			_housing.show()
	elif sim.money < cost:
		_hire_note.text = "You need %s more to hire." % UI.money(cost - sim.money)
	else:
		_hire_note.text = "New workers haul goods and help build until you assign them a post."
	var count := 0
	for worker: Sim.Worker in sim.workers:
		if not _rows.has(worker.id):
			continue
		var row: Dictionary = _rows[worker.id]
		row.button.visible = _matches(worker)
		if not row.button.visible:
			continue
		count += 1
		var facility: Sim.Facility = sim.facilities.get(worker.home)
		var role: String = sim.data.facilities[facility.type].role if facility else "hauler"
		if row.role != role:
			row.role = role
			row.portrait.texture = Bank.atlas("w_%s_idle_0" % role, 1)
		var post := Advisor.facility_name(sim, facility) if facility else "Hauler"
		row.post.text = "%s  ·  %s" % [row.name, post]
		row.doing.text = _activity(worker, facility)
		row.button.tooltip_text = "Follow " + row.name
	_empty.visible = count == 0
	_empty.text = "Everyone has a job." if _group == Group.RESTING else "No workers in this group yet."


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
	refresh()
