extends "res://scripts/ui/panel_base.gd"
## The freight, standing and special orders, Riverbend's builds and the bridge project,
## written on paper order slips.

var _freight: Label
var _space: Label
var _space_bar: ProgressBar
var _wagon: Button
var _last: Label
var _rows := []
var _group := ""
var _highlight := ""


func _init(owner: Control, focus: Variant = null) -> void:
	super(owner)
	if focus is String and sim.data.contract_index.has(focus):
		_highlight = focus
		_group = _group_for(sim.data.contract_index[focus])


func _group_for(contract: Dictionary) -> String:
	match contract["type"]:
		"project": return "Projects"
		"standing": return "Standing"
		"research": return "Engineering"
	return "Town" if contract.get("delivery", "") == "local" else "Special"



func signature() -> String:
	var parts := [str(sim.wagons), str(sim.bridge_stage)]
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		parts.append("%d%d%d" % [int(order.unlocked), int(order.active), int(order.done)])
	return "".join(parts)


func build() -> void:
	_rows.clear()
	_wagon = null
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

	if sim.flags.has("siding"):
		var train := UI.button("Branch freight and wagons", "", "train", UI.SMALL_TAP)
		train.pressed.connect(game.open_panel.bind("railway"))
		add_child(train)
	var groups := {}
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if not order.unlocked or order.done or contract["type"] == "research":
			continue
		var group := _group_for(contract)
		if not groups.has(group):
			groups[group] = []
		if contract["id"] == _highlight:
			groups[group].push_front(contract)
		else:
			groups[group].append(contract)
	if not groups.has(_group):
		_group = "Projects" if groups.has("Projects") else ("Standing" if groups.has("Standing") else "")
	if _group == "" and not groups.is_empty():
		_group = groups.keys()[0]
	if groups.size() > 1:
		var tabs := HFlowContainer.new()
		tabs.add_theme_constant_override("h_separation", 4)
		tabs.add_theme_constant_override("v_separation", 4)
		for tab in ["Projects", "Standing", "Special", "Town"]:
			if groups.has(tab):
				var button := UI.button(tab, "Segment", "", UI.SMALL_TAP)
				button.toggle_mode = true
				button.set_pressed_no_signal(tab == _group)
				button.pressed.connect(_choose_group.bind(tab))
				tabs.add_child(button)
		add_child(tabs)
	match _group:
		"Projects": section("Regional projects")
		"Standing": section("Standing orders", "A full order on a freight earns a 15% bonus.")
		"Special": section("Special orders", "Send these over as many freights as you need.")
		"Town": section("Town construction")
	for contract in groups.get(_group, []):
		var slip: Control
		match _group:
			"Standing": slip = _standing_slip(contract)
			"Special": slip = _special_slip(contract)
			_: slip = _build_slip(contract)
		add_child(slip)
		if contract["id"] == _highlight:
			move_child(slip, 0)
	var done := 0
	for order: Sim.Order in sim.orders.values():
		if order.done:
			done += 1
	if done > 0:
		add_child(UI.label("%d orders completed." % done, "MutedLabel", 16))


func _choose_group(group: String) -> void:
	_group = group
	_highlight = ""
	_rebuild()


func _slip(contract: Dictionary) -> Array:
	var slip := UI.panel("Paper")
	var box := UI.vbox(6)
	var head := UI.hbox(10)
	if contract.has("item"):
		head.add_child(UI.image(Bank.icon(contract["item"]), Vector2(40, 40)))
	elif contract["type"] == "project":
		head.add_child(UI.icon_image("bridge" if int(contract.get("chapter", 1)) == 1 else "build", 36, UI.INK))
	else:
		head.add_child(UI.icon_image("house", 36, UI.INK))
	var titles := UI.vbox(0)
	titles.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	titles.add_child(UI.label(contract["title"], "InkTitle", 21, true))
	titles.add_child(UI.label(contract["client"], "InkMuted", 15, true))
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
	var priority := _freight_actions(box, contract)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	_rows.append({"kind": "standing", "contract": contract, "toggle": toggle, "priority": priority, "bar": bar, "status": status})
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
	var priority := _freight_actions(box, contract)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	var accept: Button = null
	if not order.active:
		accept = UI.button("Accept order", "Primary", "", UI.SMALL_TAP)
		accept.pressed.connect(_accept.bind(contract["id"]))
		box.add_child(accept)
	_rows.append({"kind": "special", "contract": contract, "bar": bar, "status": status, "accept": accept, "priority": priority})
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
	var site: Sim.Site = sim.sites.get(order.site) if order.active else null
	var needs := {}
	for item in contract["needs"]:
		var row := UI.hbox(8)
		var source := _trace_button(item)
		source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		source.text = sim.data.items[item]["name"]
		source.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(source)
		var qty := UI.label("×%d" % contract["needs"][item], "Ink", 17)
		row.add_child(qty)
		box.add_child(row)
		needs[item] = qty
	if contract["type"] == "project" and int(contract.get("chapter", 1)) == 5 and sim.count_facilities("engine_works") == 0:
		var build_works := UI.button("Build locomotive works", "PaperButton", "build", UI.SMALL_TAP)
		build_works.pressed.connect(game.open_panel.bind("build", "engine_works"))
		box.add_child(build_works)
	if contract["type"] == "project" and site:
		var locate := UI.button("Visit work site", "PaperButton", "locate", UI.SMALL_TAP)
		locate.pressed.connect(_visit_site.bind(site.pos))
		box.add_child(locate)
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
		box.move_child(start, 2)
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
			booked += sim.order_need(contract)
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
		if row.has("priority"):
			var first: Button = row["priority"]
			first.visible = order.active
			var preferred: bool = sim.priority_order == order.id
			first.text = "Release priority" if preferred else "Load first"
			first.set_pressed_no_signal(preferred)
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
				var needs_works: bool = contract["type"] == "project" and int(contract.get("chapter", 1)) == 5 and sim.count_facilities("engine_works") == 0
				if row["start"]:
					row["start"].disabled = sim.money < cost or needs_works
				if site:
					var missing := Advisor.site_missing(sim, site)
					row["labour"].value = site.labor_done / maxf(site.labor, 1.0)
					row["status"].text = "Haulers are bringing materials." if not missing.is_empty() else "Builders at work: %d%%" % roundi(100.0 * site.labor_done / maxf(site.labor, 1.0))
					for item in contract["needs"]:
						row["needs"][item].text = "%d/%d" % [mini(site.delivered.get(item, 0), contract["needs"][item]), contract["needs"][item]]
				elif needs_works:
					row["status"].text = "This job needs the locomotive assembly bay."
				elif cost > 0 and sim.money < cost:
					row["status"].text = "Starting this work costs %s." % UI.money(cost)
				else:
					row["status"].text = ""


func _freight_actions(box: VBoxContainer, contract: Dictionary) -> Button:
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 6)
	controls.add_theme_constant_override("v_separation", 4)
	var source := _trace_button(contract["item"])
	source.text = "Trace goods"
	controls.add_child(source)
	var priority := UI.button("Load first", "PaperButton", "train", UI.SMALL_TAP)
	priority.toggle_mode = true
	priority.tooltip_text = "Give this order first claim on wagon space."
	priority.pressed.connect(_prioritize.bind(contract["id"]))
	controls.add_child(priority)
	box.add_child(controls)
	return priority


func _prioritize(id: String) -> void:
	game.command_feedback(sim.cmd_prioritize_order(id))
	update()


func _trace_button(item: String) -> Button:
	var button := UI.button("Trace " + Advisor.item_name(sim, item), "PaperButton", "locate", UI.SMALL_TAP)
	button.pressed.connect(game.open_panel.bind("supply", item))
	return button


func _visit_site(tile: Vector2) -> void:
	game.close_panel()
	game.world.look_at_tile(tile, 1.0)


func _toggle(id: String) -> void:
	var order: Sim.Order = sim.orders[id]
	game.command_feedback(sim.cmd_set_order(id, not order.active))
	update()


func _accept(id: String) -> void:
	var ok := sim.cmd_set_order(id, true)
	game.command_feedback(ok, "stamp")
	if ok:
		refresh()


func _add_wagon() -> void:
	game.command_feedback(sim.cmd_add_wagon(), "coin")
	refresh()
