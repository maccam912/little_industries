extends "res://scripts/ui/panel_base.gd"
## The warehouse book. Trace a product or adjust the amount to keep beyond orders.

enum Filter { ALL, SHORT, FULL, RESERVED }
const STEPS := [1, 5, 10]

var _rows := {}
var _capacity: Label
var _filter := -1
var _step_size := 5
var _empty: Label
var _recycle: Button


func save_ui_state() -> Dictionary:
	return {"filter": _filter, "step": _step_size}


func restore_ui_state(state: Dictionary) -> void:
	_filter = state.get("filter", -1)
	_step_size = state.get("step", 5)


func signature() -> String:
	return "%d|%s" % [sim.chapter_number(), ",".join(_items())]


func _items() -> Array:
	var items := []
	for item in sim.data.item_order:
		if sim.stock.get(item, 0) > 0 or sim.demand(item) > 0 or sim.export_reserve.get(item, 0) > 0 or _can_make(item):
			items.append(item)
	return items


func _can_make(item: String) -> bool:
	for recipe in sim.data.recipes_for(item):
		if not sim.recipe_unlocked(recipe):
			continue
		for type in sim.data.facilities_for(recipe):
			if sim.facility_unlocked(type):
				return true
	return false


func build() -> void:
	_rows.clear()
	var filters := UI.hbox(8)
	var choose := OptionButton.new()
	choose.custom_minimum_size.y = UI.SMALL_TAP
	choose.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	choose.clip_text = true
	for option in ["All goods", "Still needed", "Warehouse full", "Freight reserves"]:
		choose.add_item(option)
	if sim.chapter_number() > 1:
		for n in sim.chapter_number():
			choose.add_item(sim.data.chapters[n]["title"])
	if _filter < 0:
		_filter = choose.item_count - 1 if sim.chapter_number() > 1 else Filter.ALL
	choose.select(_filter)
	choose.item_selected.connect(_select_filter)
	filters.add_child(choose)
	var steps := OptionButton.new()
	steps.custom_minimum_size.y = UI.SMALL_TAP
	steps.tooltip_text = "How much each tap changes the target"
	for amount in STEPS:
		steps.add_item("Step ±%d" % amount)
	steps.select(STEPS.find(_step_size))
	steps.item_selected.connect(func(index: int): _step_size = STEPS[index])
	filters.add_child(steps)
	add_child(filters)
	_capacity = UI.label("", "MutedLabel", 16, true)
	add_child(_capacity)
	_empty = UI.label("", "MutedLabel", 17, true)
	add_child(_empty)
	_recycle = UI.button("", "", "locate", UI.SMALL_TAP)
	_recycle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_recycle.pressed.connect(_open_recycling)
	add_child(_recycle)
	for item in _items():
		var card := UI.panel("Card")
		var box := UI.vbox(4)
		var row := UI.hbox(4)
		row.add_child(UI.image(Bank.icon(item), Vector2(36, 36)))
		var name := UI.button(sim.data.items[item]["name"], "Flat", "", UI.SMALL_TAP)
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		name.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(name)
		var needed := UI.label("", "Strong", 16)
		needed.add_theme_color_override("font_color", UI.BRASS)
		row.add_child(needed)
		var more_info := UI.icon_button("chevron", "Follow this product and set a freight reserve", "Flat", UI.SMALL_TAP)
		more_info.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(more_info)
		box.add_child(row)
		var stepper := UI.hbox(4)
		var amount := UI.label("", "Strong", 17, true)
		stepper.add_child(amount)
		stepper.add_child(UI.label("Target", "MutedLabel", 15))
		var less := UI.icon_button("minus", "Lower stock target", "", UI.SMALL_TAP)
		less.pressed.connect(_step.bind(item, -1))
		stepper.add_child(less)
		var value := UI.label("", "Strong", 18)
		value.custom_minimum_size.x = 34
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stepper.add_child(value)
		var more := UI.icon_button("plus", "Raise stock target", "", UI.SMALL_TAP)
		more.pressed.connect(_step.bind(item, 1))
		stepper.add_child(more)
		box.add_child(stepper)
		var rates := UI.label("", "MutedLabel", 15, true)
		box.add_child(rates)
		card.add_child(box)
		add_child(card)
		_rows[item] = {"card": card, "needed": needed, "amount": amount, "rates": rates, "value": value, "less": less, "more": more}


func _select_filter(index: int) -> void:
	_filter = index
	update()


func _matches(item: String, shortfall: int) -> bool:
	match _filter:
		Filter.ALL: return true
		Filter.SHORT: return shortfall > 0
		Filter.FULL: return sim.store_room(item) <= 0
		Filter.RESERVED: return sim.export_reserve.get(item, 0) > 0
	return int(sim.data.items[item].get("chapter", 1)) == _filter - Filter.size() + 1


func update() -> void:
	_capacity.text = "Room for %d of each good. Workshops fill orders and aim to keep your target in stock." % sim.store_capacity()
	var shown := 0
	for item in _rows:
		var row: Dictionary = _rows[item]
		var shortfall := sim.target_shortfall(item)
		row["card"].visible = _matches(item, shortfall)
		if not row["card"].visible:
			continue
		shown += 1
		row["needed"].text = "Need %d" % shortfall if shortfall else ("Full" if sim.store_room(item) <= 0 else "")
		row["amount"].text = "%d in store" % sim.stock.get(item, 0)
		var rates := "Made %.1f/min · used %.1f/min" % [sim.rate_per_minute(sim.made_ring, item), sim.rate_per_minute(sim.used_ring, item)]
		if sim.demand(item) > 0:
			rates += " · %d requested" % sim.demand(item)
		var reserve: int = sim.export_reserve.get(item, 0)
		if reserve > 0:
			rates += "\nKeep %d back from standing orders" % reserve
		var target: int = sim.targets.get(item, 0)
		if target > sim.store_capacity():
			rates += "\nAbove warehouse capacity. Extra stock waits in the workshop's yard."
		row["rates"].text = rates
		row["value"].text = str(target)
		row["less"].disabled = target <= 0
		row["more"].disabled = target >= Sim.MAX_TARGET
	_recycle.visible = _filter == Filter.FULL and shown > 0 and sim.facility_unlocked("recycling_plant")
	if _recycle.visible:
		var plant := Advisor.recycling_plant(sim)
		_recycle.text = "Burn the extra at the recycling plant" if plant else "Build a recycling plant to burn the extra"
		_recycle.icon = UI.icon("locate" if plant else "build")
	_empty.visible = shown == 0
	if shown == 0:
		match _filter:
			Filter.SHORT: _empty.text = "There's enough on hand for every request and target."
			Filter.FULL: _empty.text = "There's still room in the warehouse for every good."
			Filter.RESERVED: _empty.text = "Tap a product in All goods to keep some back from standing orders."
			_: _empty.text = "You'll find goods here as new workshops and recipes open."


func _open_recycling() -> void:
	var plant := Advisor.recycling_plant(sim)
	if plant:
		game.inspect_facility(plant.id, true)
	else:
		game.open_panel("build", "recycling_plant")


func _step(item: String, direction: int) -> void:
	sim.cmd_set_target(item, sim.targets.get(item, 0) + direction * _step_size)
	game.command_feedback(true)
	update()
