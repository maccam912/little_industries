extends "res://scripts/ui/panel_base.gd"
## The freight, standing and special orders, Riverbend's builds and the bridge project,
## written on paper order slips.

var _freight: Label
var _space: Label
var _space_bar: ProgressBar
var _wagon: Button
var _last: Label
var _rows := []


func signature() -> String:
	var parts := [str(sim.wagons), str(sim.bridge_stage)]
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		parts.append("%d%d%d" % [int(order.unlocked), int(order.active), int(order.done)])
	return "".join(parts)


func build() -> void:
	_rows.clear()
	var freight := UI.panel("Card")
	var box := UI.vbox(6)
	var head := UI.hbox(8)
	head.add_child(UI.icon_image("train", 28, UI.BRASS))
	_freight = UI.label("", "Strong", 19)
	_freight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_freight)
	box.add_child(head)
	_space = UI.label("", "MutedLabel", 16, true)
	box.add_child(_space)
	_space_bar = UI.progress(0.0, "ProgressBrass", 8)
	box.add_child(_space_bar)
	var wagon_row := UI.hbox(8)
	_last = UI.label("", "MutedLabel", 16, true)
	_last.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wagon_row.add_child(_last)
	if sim.wagons < Sim.MAX_WAGONS:
		_wagon = UI.button("", "", "wagon", UI.SMALL_TAP)
		_wagon.pressed.connect(_add_wagon)
		wagon_row.add_child(_wagon)
	box.add_child(wagon_row)
	freight.add_child(box)
	add_child(freight)

	var standing := []
	var special := []
	var village := []
	var project := []
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if not order.unlocked or order.done:
			continue
		match contract["type"]:
			"standing":
				standing.append(contract)
			"project":
				project.append(contract)
			_:
				if contract.get("delivery", "") == "local":
					village.append(contract)
				else:
					special.append(contract)
	if not standing.is_empty():
		section("Standing orders", "Every freight takes these. A full order pays 15% more.")
		for contract in standing:
			add_child(_standing_slip(contract))
	if not special.is_empty():
		section("Special orders", "One-off orders for a big reward, delivered over several freights.")
		for contract in special:
			add_child(_special_slip(contract))
	if not village.is_empty():
		section("Riverbend", "New homes let you hire more workers.")
		for contract in village:
			add_child(_build_slip(contract))
	if not project.is_empty():
		section("Regional project", "The Valley Railway bridge, built in four phases.")
		for contract in project:
			add_child(_build_slip(contract))
	var done := 0
	for order: Sim.Order in sim.orders.values():
		if order.done:
			done += 1
	if done > 0:
		add_child(UI.label("%d orders completed." % done, "MutedLabel", 16))


func _slip(contract: Dictionary) -> Array:
	var slip := UI.panel("Paper")
	var box := UI.vbox(6)
	var head := UI.hbox(10)
	if contract.has("item"):
		head.add_child(UI.image(Bank.icon(contract["item"]), Vector2(40, 40)))
	elif contract["type"] == "project":
		head.add_child(UI.icon_image("bridge", 36, UI.INK))
	else:
		head.add_child(UI.icon_image("house", 36, UI.INK))
	var titles := UI.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UI.label(contract["title"], "InkTitle", 21, true))
	titles.add_child(UI.label(contract["client"], "InkMuted", 15))
	head.add_child(titles)
	box.add_child(head)
	slip.add_child(box)
	return [slip, box, head]


func _standing_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	var toggle := UI.button("", "PaperButton", "", UI.SMALL_TAP)
	toggle.custom_minimum_size.x = 78
	toggle.pressed.connect(_toggle.bind(contract["id"]))
	head.add_child(toggle)
	var terms := UI.label("%d %s a freight at %s each" % [contract["qty"], Advisor.item_name(sim, contract["item"]), UI.money(contract["price"])], "Ink", 17, true)
	box.add_child(terms)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	_rows.append({"kind": "standing", "contract": contract, "toggle": toggle, "bar": bar, "status": status})
	return parts[0]


func _special_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	head.add_child(UI.label("+" + UI.money(contract["reward"]), "Ink", 19))
	box.add_child(UI.label(contract["blurb"], "InkMuted", 16, true))
	var terms := "%d %s in total" % [contract["qty"], Advisor.item_name(sim, contract["item"])]
	if contract.has("wagons"):
		terms += ", and the railway adds a wagon"
	box.add_child(UI.label(terms, "Ink", 17, true))
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	var accept: Button = null
	if not order.active:
		accept = UI.button("Accept order", "Primary", "", UI.SMALL_TAP)
		accept.pressed.connect(_accept.bind(contract["id"]))
		box.add_child(accept)
	_rows.append({"kind": "special", "contract": contract, "bar": bar, "status": status, "accept": accept})
	return parts[0]


func _build_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	var reward := int(contract.get("reward", 0))
	if reward > 0:
		head.add_child(UI.label("+" + UI.money(reward), "Ink", 19))
	box.add_child(UI.label(contract["blurb"], "InkMuted", 16, true))
	if contract.has("housing"):
		box.add_child(UI.label("Room for %d more workers." % contract["housing"], "Ink", 17))
	var have := {}
	var site: Sim.Site = sim.sites.get(order.site) if order.active else null
	if site:
		have = site.delivered
	var needs := materials_row(contract["needs"], have if site else {}, true)
	box.add_child(needs)
	var labour := UI.progress(0.0, "ProgressPaper", 8)
	labour.visible = site != null
	box.add_child(labour)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	var start: Button = null
	if not order.active:
		var cost := int(contract.get("cost", 0))
		var label := "Start building" if contract["type"] != "project" else "Begin this phase"
		if cost > 0:
			label += " · " + UI.money(cost)
		start = UI.button(label, "Primary", "", UI.SMALL_TAP)
		start.pressed.connect(_accept.bind(contract["id"]))
		box.add_child(start)
	_rows.append({"kind": "build", "contract": contract, "needs": needs, "labour": labour, "status": status, "start": start})
	return parts[0]


func update() -> void:
	match sim.train_phase:
		Sim.Train.AWAY:
			_freight.text = "Next freight in %s" % UI.clock(sim.seconds_to_train())
		Sim.Train.ARRIVING:
			_freight.text = "The freight is pulling in"
		Sim.Train.LOADING:
			_freight.text = "Loading · leaves in %s" % UI.clock(Sim.TRAIN_DWELL - sim.train_t)
		Sim.Train.LEAVING:
			_freight.text = "The freight is leaving"
	var booked := 0
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.active and contract.has("item"):
			booked += mini(sim.order_need(contract), sim.train_capacity())
	var capacity := sim.train_capacity()
	_space.text = "%d wagons carry %d goods. Your active orders want %d." % [sim.wagons, capacity, booked]
	_space_bar.value = clampf(float(booked) / capacity, 0.0, 1.0)
	_space_bar.theme_type_variation = "ProgressClay" if booked > capacity else "ProgressBrass"
	if sim.last_payout.is_empty():
		_last.text = "Goods for active orders are stacked on the platform and loaded when the freight calls."
	else:
		_last.text = "Last freight paid %s." % UI.money(sim.last_payout["total"])
	if _wagon:
		_wagon.text = "Add wagon · %s" % UI.money(sim.wagon_cost())
		_wagon.disabled = sim.money < sim.wagon_cost()
	for row in _rows:
		var contract: Dictionary = row["contract"]
		var order: Sim.Order = sim.orders[contract["id"]]
		match row["kind"]:
			"standing":
				var toggle: Button = row["toggle"]
				toggle.text = "On" if order.active else "Off"
				toggle.add_theme_stylebox_override("normal", UI.box(UI.SPRUCE if order.active else UI.PAPER_DARK, 6, 8.0))
				toggle.add_theme_color_override("font_color", UI.PAPER if order.active else UI.INK)
				var qty := int(contract["qty"])
				var ready := order.staged + order.loaded
				row["bar"].value = clampf(float(ready) / qty, 0.0, 1.0)
				if not order.active:
					row["status"].text = "Switched off. Nothing will be sent."
				elif sim.train_phase == Sim.Train.LOADING:
					row["status"].text = "%d loaded, %d on the platform" % [order.loaded, order.staged]
				else:
					row["status"].text = "%d of %d ready on the platform" % [mini(ready, qty), qty]
			"special":
				var qty := int(contract["qty"])
				var sent := order.progress
				row["bar"].value = clampf(float(sent + order.staged + order.loaded) / qty, 0.0, 1.0)
				if order.active:
					row["status"].text = "%d sent, %d waiting on the platform" % [sent, order.staged + order.loaded]
				else:
					row["status"].text = "Not accepted yet"
			"build":
				var site: Sim.Site = sim.sites.get(order.site) if order.active else null
				var cost := int(contract.get("cost", 0))
				if row["start"]:
					row["start"].disabled = sim.money < cost
				if site:
					var missing := Advisor.site_missing(sim, site)
					row["labour"].value = site.labor_done / maxf(site.labor, 1.0)
					row["status"].text = "Haulers are bringing materials." if not missing.is_empty() else "Builders at work: %d%%" % roundi(100.0 * site.labor_done / maxf(site.labor, 1.0))
					var flow: HFlowContainer = row["needs"]
					var n := 0
					for item in contract["needs"]:
						if n < flow.get_child_count():
							var chip: HBoxContainer = flow.get_child(n)
							chip.get_child(1).text = "%d/%d" % [mini(site.delivered.get(item, 0), contract["needs"][item]), contract["needs"][item]]
						n += 1
				elif cost > 0 and sim.money < cost:
					row["status"].text = "The railway needs %s for the rails." % UI.money(cost)
				else:
					row["status"].text = ""


func _toggle(id: String) -> void:
	var order: Sim.Order = sim.orders[id]
	game.command_feedback(sim.cmd_set_order(id, not order.active))
	update()


func _accept(id: String) -> void:
	var ok := sim.cmd_set_order(id, true)
	game.command_feedback(ok, "stamp")
	if ok:
		game.reopen()


func _add_wagon() -> void:
	game.command_feedback(sim.cmd_add_wagon(), "coin")
	game.reopen()
