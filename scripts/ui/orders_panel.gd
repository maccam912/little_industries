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

const STANDINGS := ["", "Regular customer", "Preferred supplier", "Trusted supplier", "Supplier by appointment"]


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


func save_ui_state() -> Dictionary:
	return {"group": _group, "highlight": _highlight}


func restore_ui_state(state: Dictionary) -> void:
	_group = state.get("group", "")
	_highlight = state.get("highlight", "")


func signature() -> String:
	var parts := [str(sim.wagons), str(sim.bridge_stage), str(sim.count_facilities("engine_works"))]
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		parts.append("%d%d%d" % [int(order.unlocked), int(order.active), int(order.done)])
		if contract["type"] == "standing":
			parts.append("%d%d" % [order.level, int(sim.growth_ready(order.id))])
		elif contract["type"] == "telegram" and order.unlocked:
			parts.append("%s%d" % [order.terms["title"], order.terms["qty"]])
	return "".join(parts)


func build() -> void:
	_rows.clear()
	_wagon = null
	var freight := UI.panel("Card")
	var box := UI.vbox(6)
	var head := UI.hbox(8)
	head.add_child(UI.icon_image("train", 28, UI.BRASS))
	_freight = UI.label("", "Title", 22, true)
	head.add_child(_freight)
	_last = UI.label("", "MutedLabel", 16)
	head.add_child(_last)
	box.add_child(head)
	_space = UI.label("", "MutedLabel", 16, true)
	box.add_child(_space)
	_space_bar = UI.progress(0.0, "ProgressBrass", 8)
	box.add_child(_space_bar)
	var wagon_row := UI.hbox(8)
	if sim.flags.has("siding"):
		var train := UI.button("Branch line", "", "train", UI.SMALL_TAP)
		train.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		train.pressed.connect(game.open_panel.bind("railway"))
		wagon_row.add_child(train)
	elif sim.wagons < Sim.MAX_WAGONS:
		wagon_row.add_child(UI.label("Haulers stack orders on the platform.", "MutedLabel", 16, true))
	if sim.wagons < Sim.MAX_WAGONS:
		_wagon = UI.button("", "", "wagon", UI.SMALL_TAP)
		_wagon.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_wagon.pressed.connect(_add_wagon)
		wagon_row.add_child(_wagon)
	box.add_child(wagon_row)
	freight.add_child(box)
	add_child(freight)

	var groups := {}
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		if not order.unlocked or order.done or contract["type"] == "research":
			continue
		var group := _group_for(contract)
		if not groups.has(group):
			groups[group] = []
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
		"Standing":
			add_child(UI.label("Fill a whole order on one train for a 15% bonus. Do it often enough and the customer will improve the terms.", "MutedLabel", 16, true))
			var bulk := HFlowContainer.new()
			bulk.add_theme_constant_override("h_separation", 6)
			bulk.add_theme_constant_override("v_separation", 4)
			var enable := UI.button("Enable all", "PaperButton", "", UI.SMALL_TAP)
			enable.tooltip_text = "Turn on every unlocked standing order"
			enable.pressed.connect(_set_all_standing.bind(true))
			bulk.add_child(enable)
			var disable := UI.button("Disable all", "PaperButton", "", UI.SMALL_TAP)
			disable.tooltip_text = "Pause every unlocked standing order"
			disable.pressed.connect(_set_all_standing.bind(false))
			bulk.add_child(disable)
			add_child(bulk)
		"Special":
			for contract: Dictionary in groups[_group]:
				if contract["type"] == "telegram":
					_add_slip(contract)
			if groups[_group].any(func(contract): return contract["type"] == "special"):
				add_child(UI.label("Send a little at a time. The last load earns the reward.", "MutedLabel", 16, true))
	# Keep the newest chapter within reach even in a valley with years of regular customers.
	var slips: Array = groups.get(_group, [])
	for chapter in range(sim.data.chapters.size(), 0, -1):
		for contract: Dictionary in slips:
			if int(contract.get("chapter", 1)) == chapter and contract["type"] != "telegram":
				_add_slip(contract)
	var done := 0
	for order: Sim.Order in sim.orders.values():
		if order.done:
			done += 1
	if done > 0:
		add_child(UI.label("%d orders completed." % done, "MutedLabel", 16))


func _add_slip(contract: Dictionary) -> void:
	var slip: Control
	match _group:
		"Standing": slip = _standing_slip(contract)
		"Special": slip = _telegram_slip(contract) if contract["type"] == "telegram" else _special_slip(contract)
		_: slip = _build_slip(contract)
	add_child(slip)
	if contract["id"] == _highlight:
		move_child(slip, 0)


func _choose_group(group: String) -> void:
	_group = group
	_highlight = ""
	_rebuild()
	# A pinned order can be taller than the screen. Bring the new tab into view.
	if get_parent() is ScrollContainer:
		get_parent().scroll_vertical = 0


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
	var level: int = sim.orders[contract["id"]].level
	titles.add_child(UI.label(contract["client"] + (" · " + STANDINGS[level] if level > 0 else ""), "InkMuted", 15, true))
	head.add_child(titles)
	box.add_child(head)
	slip.add_child(box)
	return [slip, box, head]


func _standing_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	var toggle := UI.button("On" if order.active else "Off", "" if order.active else "PaperButton", "", UI.SMALL_TAP)
	toggle.tooltip_text = "Pause these shipments" if order.active else "Resume these shipments"
	toggle.custom_minimum_size.x = 78
	toggle.pressed.connect(_toggle.bind(contract["id"]))
	head.add_child(toggle)
	var qty := sim.order_qty(contract)
	var price := sim.order_price(contract)
	var full := roundi(qty * price * Sim.FULL_ORDER_BONUS)
	var terms := UI.label("%d %s · %s each · %s for a full order" % [qty, Advisor.item_name(sim, contract["item"]), UI.money(price), UI.money(full)], "Ink", 17, true)
	box.add_child(terms)
	if sim.growth_ready(order.id):
		_growth_offer(box, contract)
	var priority := _freight_actions(box, contract)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	if order.level < Sim.GROWTH_MARKS.size() and not sim.growth_ready(order.id):
		box.add_child(_mark_row(order))
	_rows.append({"kind": "standing", "contract": contract, "priority": priority, "bar": bar, "status": status})
	return parts[0]


## One pip per full freight, stamped until the customer is ready to talk terms.
func _mark_row(order: Sim.Order) -> HBoxContainer:
	var row := UI.hbox(5)
	var needed: int = Sim.GROWTH_MARKS[order.level]
	var pips := []
	for n in needed:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(11, 11)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(pip)
		pips.append(pip)
	var note := UI.label("", "InkMuted", 15)
	row.add_child(note)
	_rows.append({"kind": "marks", "contract": sim.data.contract_index[order.id], "pips": pips, "note": note})
	return row


func _growth_offer(box: VBoxContainer, contract: Dictionary) -> void:
	var offer := sim.growth_terms(contract["id"])
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UI.box(Color("#F7DDAF"), 6, 10.0, UI.TIMBER, 1))
	var inner := UI.vbox(6)
	inner.add_child(UI.label("%s would like more. Which suits you?" % contract["client"], "Ink", 17, true))
	var choices := HFlowContainer.new()
	choices.add_theme_constant_override("h_separation", 6)
	choices.add_theme_constant_override("v_separation", 4)
	for choice in [["volume", "%d %s a freight" % [sim.order_qty(contract) + offer["qty"], Advisor.item_name(sim, contract["item"])], "Send more at the same price"],
			["rate", "%s each" % UI.money(sim.order_price(contract) + offer["price"]), "Send the same amount at a better price"]]:
		var button := UI.button(choice[1], "Primary", "", UI.SMALL_TAP)
		button.tooltip_text = choice[2]
		button.pressed.connect(_grow.bind(contract["id"], choice[0]))
		choices.add_child(button)
	inner.add_child(choices)
	card.add_child(inner)
	box.add_child(card)


func _grow(id: String, choice: String) -> void:
	game.command_feedback(sim.cmd_grow_order(id, choice), "stamp")
	refresh()


func _telegram_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	head.add_child(UI.label("+" + UI.money(contract["reward"]), "Ink", 19))
	box.add_child(UI.label("Telegram", "InkMuted", 14))
	box.move_child(box.get_child(-1), 0)
	box.add_child(UI.label(contract["blurb"], "Ink", 17, true))
	box.add_child(UI.label("%d %s · %s each as they ship · %s more if they all leave in time" % [contract["qty"],
		Advisor.item_name(sim, contract["item"]), UI.money(contract["price"]), UI.money(contract["reward"])], "Ink", 17, true))
	var limit := UI.label("", "InkMuted", 16, true)
	box.add_child(limit)
	var priority := _freight_actions(box, contract)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	var actions := HFlowContainer.new()
	actions.add_theme_constant_override("h_separation", 6)
	actions.add_theme_constant_override("v_separation", 4)
	var toggle := UI.button("Pause deliveries" if order.active else "Accept", "PaperButton" if order.active else "Primary", "", UI.SMALL_TAP)
	toggle.pressed.connect(_toggle.bind(order.id))
	actions.add_child(toggle)
	var decline := UI.button("Call it off" if order.active else "Turn it down", "PaperButton", "", UI.SMALL_TAP)
	decline.pressed.connect(_decline.bind(order.id))
	actions.add_child(decline)
	box.add_child(actions)
	_rows.append({"kind": "telegram", "contract": contract, "bar": bar, "status": status, "priority": priority, "limit": limit})
	return parts[0]


func _decline(id: String) -> void:
	game.command_feedback(sim.cmd_decline_telegram(id), "close")
	refresh()


func _special_slip(contract: Dictionary) -> PanelContainer:
	var parts := _slip(contract)
	var box: VBoxContainer = parts[1]
	var head: HBoxContainer = parts[2]
	var order: Sim.Order = sim.orders[contract["id"]]
	head.add_child(UI.label("+" + UI.money(contract["reward"]), "Ink", 19))
	box.add_child(UI.label(contract["blurb"], "InkMuted", 16, true))
	var terms := "%d %s in total" % [contract["qty"], Advisor.item_name(sim, contract["item"])]
	if contract.has("wagons"):
		terms += " · bonus wagon" if sim.wagons < Sim.MAX_WAGONS else " · already at the wagon limit"
	box.add_child(UI.label(terms, "Ink", 17, true))
	var priority := _freight_actions(box, contract)
	var bar := UI.progress(0.0, "ProgressPaper", 8)
	box.add_child(bar)
	var status := UI.label("", "InkMuted", 15, true)
	box.add_child(status)
	var label := "Resume deliveries" if order.progress + order.loaded + order.loading > 0 else "Accept order"
	var toggle := UI.button("Pause deliveries" if order.active else label, "PaperButton" if order.active else "Primary", "", UI.SMALL_TAP)
	toggle.pressed.connect(_toggle.bind(order.id))
	box.add_child(toggle)
	_rows.append({"kind": "special", "contract": contract, "bar": bar, "status": status, "priority": priority})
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
	var status := UI.label("", "InkMuted", 16, true)
	box.add_child(status)
	var needs := {}
	for item in contract["needs"]:
		var row := UI.hbox(8)
		row.add_child(UI.image(Bank.icon(item), Vector2(32, 32)))
		var source := _trace_button(item, sim.data.items[item]["name"], "chevron")
		source.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		source.alignment = HORIZONTAL_ALIGNMENT_LEFT
		source.icon_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(source)
		var qty := UI.label("×%d" % contract["needs"][item], "Ink", 17)
		row.add_child(qty)
		box.add_child(row)
		needs[item] = qty
	if contract["type"] == "project" and site:
		var locate := UI.button("Visit work site", "PaperButton", "locate", UI.SMALL_TAP)
		locate.pressed.connect(_visit_site.bind(site.pos))
		box.add_child(locate)
	var labour := UI.progress(0.0, "ProgressPaper", 8)
	labour.visible = site != null
	box.add_child(labour)
	var start: Button = null
	if not order.active and contract["type"] == "project" and int(contract.get("chapter", 1)) == 5 and sim.count_facilities("engine_works") == 0:
		var works := UI.button("Build locomotive works", "Primary", "build", UI.SMALL_TAP)
		var action: Callable = game.open_panel.bind("build", "engine_works")
		for facility: Sim.Facility in sim.facilities.values():
			if facility.type == "engine_works":
				works.text = "Visit locomotive works"
				action = game.inspect_facility.bind(facility.id, true)
				break
		works.pressed.connect(action)
		box.add_child(works)
		box.move_child(works, 2)
	elif not order.active:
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
	var wanted := 0
	var allocated := 0
	for contract: Dictionary in sim.data.contracts:
		var order: Sim.Order = sim.orders[contract["id"]]
		# A loader may have left the platform with a load before an order was paused.
		allocated += order.loaded + order.loading
		if order.active and contract.has("item"):
			wanted += sim.order_need(contract)
			allocated += order.staged + order.incoming
	var capacity := sim.train_capacity()
	var loaded := sim.train_load()
	_space.text = "%d wagons · %d/%d spaces claimed · %d ordered" % [sim.wagons, allocated, capacity, wanted]
	if sim.train_phase == Sim.Train.LOADING:
		_space.text = "%d/%d aboard · %d more set aside" % [loaded, capacity, allocated - loaded]
	if wanted > capacity:
		_space.text += "\nNot everything will fit. Choose “Load first” on a slip."
	_space_bar.value = float(loaded if sim.train_phase == Sim.Train.LOADING else allocated) / capacity
	_space_bar.theme_type_variation = "ProgressClay" if wanted > capacity and allocated >= capacity else "ProgressBrass"
	_last.visible = not sim.last_payout.is_empty()
	if _last.visible:
		_last.text = "Last sales · %s" % UI.money(sim.last_payout["total"])
	if _wagon:
		_wagon.text = "Add wagon · %s" % UI.money(sim.wagon_cost())
		_wagon.tooltip_text = "Add one wagon for %d more goods" % (capacity / sim.wagons)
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
			"marks":
				for n in row["pips"].size():
					row["pips"][n].add_theme_stylebox_override("panel", UI.box(UI.SPRUCE if n < order.marks else Color("#D9CBAA"), 6, 0.0, Color("#9A8C68"), 1))
				var left: int = Sim.GROWTH_MARKS[order.level] - order.marks
				row["note"].text = "%d more full order%s to better terms" % [left, "" if left == 1 else "s"]
			"standing", "special", "telegram":
				var qty := sim.order_qty(contract)
				if row.has("limit"):
					row["limit"].text = "Last freight" if order.freights == 1 else "%d freights left" % order.freights
				var ready := order.progress + order.loaded + order.loading + (order.staged if order.active else 0)
				row["bar"].visible = order.active or ready > 0
				row["bar"].value = float(ready) / qty
				row["status"].text = _shipping_note(order, contract)
				row["status"].visible = row["kind"] == "standing" or row["bar"].visible
			"build":
				var site: Sim.Site = sim.sites.get(order.site) if order.active else null
				var cost := int(contract.get("cost", 0))
				if row["start"]:
					row["start"].disabled = sim.money < cost
				if site:
					var missing := Advisor.site_missing(sim, site)
					row["labour"].value = site.labor_done / maxf(site.labor, 1.0)
					row["status"].text = "On site · tap a material to find its source." if not missing.is_empty() else "Building · %d%%" % roundi(100.0 * site.labor_done / maxf(site.labor, 1.0))
					for item in contract["needs"]:
						var delivered: int = site.delivered.get(item, 0)
						var required: int = contract["needs"][item]
						var incoming: int = site.incoming.get(item, 0)
						var note := "%d/%d" % [mini(delivered, required), required]
						if incoming > 0:
							note += "\n%d due" % incoming
						row["needs"][item].text = note
				elif not row["start"]:
					row["status"].text = "Once the works open, this phase costs %s." % UI.money(cost) if cost > 0 else "Begin this phase once the works open."
				elif cost > 0 and sim.money < cost:
					row["status"].text = "Save another %s to begin." % UI.money(cost - sim.money)
				else:
					row["status"].text = ""
				row["status"].visible = row["status"].text != ""


func _shipping_note(order: Sim.Order, contract: Dictionary) -> String:
	var parts := []
	if contract["type"] in ["special", "telegram"]:
		parts.append("%d/%d sent" % [order.progress, contract["qty"]])
	if order.loaded > 0:
		parts.append("%d aboard" % order.loaded)
	if order.loading > 0:
		parts.append("%d loading" % order.loading)
	if not order.active:
		if contract["type"] == "standing" or order.progress > 0:
			parts.push_front("Paused")
		return " · ".join(parts)
	if order.staged > 0:
		parts.append("%d on the platform" % order.staged)
	if order.incoming > 0:
		parts.append("%d due" % order.incoming)
	var reserve := int(sim.export_reserve.get(contract["item"], 0))
	if contract["type"] == "standing" and reserve > 0:
		parts.append("Reserve · %d" % reserve)
	if order.loaded + order.loading + order.staged + order.incoming == 0:
		parts.append("Waiting for " + Advisor.item_name(sim, contract["item"]))
	return " · ".join(parts)


func _freight_actions(box: VBoxContainer, contract: Dictionary) -> Button:
	var controls := HFlowContainer.new()
	controls.add_theme_constant_override("h_separation", 6)
	controls.add_theme_constant_override("v_separation", 4)
	var source := _trace_button(contract["item"], "Trace goods", "locate")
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


func _trace_button(item: String, label: String, icon: String) -> Button:
	var button := UI.button(label, "PaperButton", icon, UI.SMALL_TAP)
	button.pressed.connect(game.open_panel.bind("supply", item))
	return button


func _visit_site(tile: Vector2) -> void:
	game.close_panel()
	game.world.look_at_tile(tile, 1.0)


func _set_all_standing(active: bool) -> void:
	game.command_feedback(sim.cmd_set_all_standing(active), "stamp")
	refresh()


func _toggle(id: String) -> void:
	var order: Sim.Order = sim.orders[id]
	game.command_feedback(sim.cmd_set_order(id, not order.active), "stamp")
	refresh()


func _accept(id: String) -> void:
	var ok := sim.cmd_set_order(id, true)
	game.command_feedback(ok, "stamp")
	if ok:
		refresh()


func _add_wagon() -> void:
	game.command_feedback(sim.cmd_add_wagon(), "coin")
	refresh()
