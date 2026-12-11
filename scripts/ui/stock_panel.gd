extends "res://scripts/ui/panel_base.gd"
## Inventory targets by industry. Follow a product into its suppliers and freight reserve.

var _rows := {}
var _capacity: Label
var _chapter := 0


func signature() -> String:
	return "%d|%s" % [sim.chapter_number(), ",".join(_items())]


func _items() -> Array:
	var items := []
	for item in sim.data.item_order:
		if _chapter > 0 and int(sim.data.items[item].get("chapter", 1)) != _chapter:
			continue
		var recipe := sim.data.recipe_for(item)
		if sim.stock.get(item, 0) > 0 or (recipe != "" and sim.recipe_unlocked(recipe) and _made_anywhere(recipe)):
			items.append(item)
	return items


func _made_anywhere(recipe: String) -> bool:
	for type in sim.data.facilities_for(recipe):
		if sim.facility_unlocked(type):
			return true
	return false


func build() -> void:
	_rows.clear()
	if sim.chapter_number() > 1:
		if _chapter == 0:
			_chapter = sim.chapter_number()
		var choose := OptionButton.new()
		choose.custom_minimum_size.y = UI.SMALL_TAP
		for n in sim.chapter_number():
			choose.add_item(sim.data.chapters[n]["title"])
		choose.select(_chapter - 1)
		choose.item_selected.connect(func(index: int): _chapter = index + 1; _rebuild())
		add_child(choose)
	_capacity = UI.label("", "MutedLabel", 16, true)
	add_child(_capacity)
	for item in _items():
		var card := UI.panel("Card")
		var box := UI.vbox(4)
		var row := UI.hbox(8)
		row.add_child(UI.image(Bank.icon(item), Vector2(36, 36)))
		var name := UI.button(sim.data.items[item]["name"], "Flat", "", UI.SMALL_TAP)
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(name)
		var more_info := UI.icon_button("chevron", "Trace this product and manage its export reserve", "Flat", UI.SMALL_TAP)
		more_info.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(more_info)
		box.add_child(row)
		var stepper := UI.hbox(4)
		var amount := UI.label("", "Strong", 17, true)
		stepper.add_child(amount)
		stepper.add_child(UI.label("Target", "MutedLabel", 15))
		var less := UI.icon_button("minus", "Lower stock target", "", 48)
		less.pressed.connect(_step.bind(item, -5))
		stepper.add_child(less)
		var value := UI.label("", "Strong", 18)
		value.custom_minimum_size.x = 34
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		stepper.add_child(value)
		var more := UI.icon_button("plus", "Raise stock target", "", 48)
		more.pressed.connect(_step.bind(item, 5))
		stepper.add_child(more)
		box.add_child(stepper)
		var rates := UI.label("", "MutedLabel", 15, true)
		box.add_child(rates)
		card.add_child(box)
		add_child(card)
		_rows[item] = {"amount": amount, "rates": rates, "value": value, "less": less, "more": more}


func update() -> void:
	_capacity.text = "The warehouse holds %d of each good. A target keeps that much in stock alongside current orders." % sim.store_capacity()
	for item in _rows:
		var row: Dictionary = _rows[item]
		row["amount"].text = "%d in store" % sim.stock.get(item, 0)
		row["rates"].text = "Made %.1f/min · used %.1f/min · %d wanted" % [sim.rate_per_minute(sim.made_ring, item), sim.rate_per_minute(sim.used_ring, item), sim.demand(item)]
		row["value"].text = str(sim.targets.get(item, 0))
		row["less"].disabled = sim.targets.get(item, 0) <= 0
		row["more"].disabled = sim.targets.get(item, 0) >= Sim.MAX_TARGET


func _step(item: String, amount: int) -> void:
	sim.cmd_set_target(item, sim.targets.get(item, 0) + amount)
	game.command_feedback(true)
	update()
