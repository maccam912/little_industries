extends "res://scripts/ui/panel_base.gd"
## What is in store, how fast it is made and used, and the stock targets buildings aim for.

var _rows := {}
var _capacity: Label


func signature() -> String:
	return ",".join(_items())


func _items() -> Array:
	var items := []
	for item in sim.data.item_order:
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
	add_child(UI.label("Buildings keep making a product until the store reaches its target, plus whatever orders and builds still need.", "MutedLabel", 16, true))
	_capacity = UI.label("", "MutedLabel", 16, true)
	add_child(_capacity)
	for item in _items():
		var card := UI.panel("Card")
		var row := UI.hbox(10)
		row.add_child(UI.image(Bank.icon(item), Vector2(44, 44)))
		var info := UI.vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var name_row := UI.hbox(8)
		name_row.add_child(UI.label(sim.data.items[item]["name"], "Strong", 18))
		var amount := UI.label("", "", 18)
		name_row.add_child(amount)
		info.add_child(name_row)
		var rates := UI.label("", "MutedLabel", 15)
		info.add_child(rates)
		var need := UI.label("", "MutedLabel", 15)
		need.add_theme_color_override("font_color", UI.BRASS)
		info.add_child(need)
		row.add_child(info)
		var target := UI.vbox(0)
		target.add_child(UI.label("Target", "MutedLabel", 14))
		var stepper := UI.hbox(2)
		var less := UI.icon_button("minus", "Lower the target", "", 48)
		less.pressed.connect(_step.bind(item, -5))
		var value := UI.label("", "Strong", 18)
		value.custom_minimum_size.x = 36
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		var more := UI.icon_button("plus", "Raise the target", "", 48)
		more.pressed.connect(_step.bind(item, 5))
		stepper.add_child(less)
		stepper.add_child(value)
		stepper.add_child(more)
		target.add_child(stepper)
		row.add_child(target)
		card.add_child(row)
		add_child(card)
		_rows[item] = {"amount": amount, "rates": rates, "need": need, "value": value}


func update() -> void:
	_capacity.text = "The warehouse holds %d of each item. Upgrade it to hold more." % sim.store_capacity()
	for item in _rows:
		var row: Dictionary = _rows[item]
		row["amount"].text = "%d in store" % sim.stock.get(item, 0)
		row["rates"].text = "Made %.0f/min · used %.0f/min" % [sim.rate_per_minute(sim.made_ring, item), sim.rate_per_minute(sim.used_ring, item)]
		var demand := sim.demand(item)
		row["need"].text = "%d wanted by orders and builds" % demand if demand > 0 else ""
		row["need"].visible = demand > 0
		row["value"].text = str(sim.targets.get(item, 0))


func _step(item: String, amount: int) -> void:
	sim.cmd_set_target(item, sim.targets.get(item, 0) + amount)
	game.command_feedback(true)
	update()
