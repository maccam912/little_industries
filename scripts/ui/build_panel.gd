extends "res://scripts/ui/panel_base.gd"
## Catalogue of available buildings. Regional buildings open alongside the current depot.

const STARTERS := ["forestry", "sawmill", "workshop", "quarry", "stoneyard", "framing"]

var highlight := ""
var _buttons := {}
var _prices := {}
var _chosen_chapter := 0


func _init(owner: Control, focus: Variant = null) -> void:
	super(owner)
	highlight = focus if focus is String else ""
	if highlight != "" and sim.data.facilities.has(highlight):
		_chosen_chapter = _chapter_of(highlight)


func _chapter_of(type: String) -> int:
	return int(sim.data.facilities[type].get("chapter", 1))


func save_ui_state() -> Dictionary:
	return {"chapter": _chosen_chapter}


func restore_ui_state(state: Dictionary) -> void:
	_chosen_chapter = state.chapter


func signature() -> String:
	var parts := [str(sim.facilities.size()), str(sim.chapter_number())]
	for type in sim.data.facilities:
		parts.append("%s/%d/%d" % [type, int(sim.facility_unlocked(type)), sim.count_facilities(type)])
	return ",".join(parts)


func build() -> void:
	_buttons.clear()
	_prices.clear()
	var chapter: int = sim.chapter_number()
	if _chosen_chapter == 0:
		_chosen_chapter = chapter
	if chapter > 1:
		var choose := OptionButton.new()
		choose.custom_minimum_size.y = UI.SMALL_TAP
		for index in chapter:
			choose.add_item(sim.data.chapters[index]["title"], index + 1)
		choose.select(_chosen_chapter - 1)
		choose.item_selected.connect(func(index: int): _choose_chapter(index + 1))
		add_child(choose)
	var types := STARTERS.duplicate()
	for type in sim.data.facilities:
		if sim.data.facilities[type].get("buildable", false) and not types.has(type):
			types.append(type)
	var first := highlight
	if first == "" and sim.current_goal().get("focus") == "build":
		first = sim.current_goal().check.get("facility", "")
	if types.has(first):
		types.erase(first)
		types.push_front(first)
	for type in types:
		if _chapter_of(type) == _chosen_chapter:
			_build_card(type, type == first)


func _choose_chapter(number: int) -> void:
	_chosen_chapter = number
	_rebuild()


func _build_card(type: String, recommended: bool) -> void:
	var def: Dictionary = sim.data.facilities[type]
	var unlocked := sim.facility_unlocked(type)
	var card := UI.panel("Card")
	if recommended and unlocked:
		card.add_theme_stylebox_override("panel", UI.box(UI.ENAMEL_LIGHT, 9, 12.0, UI.BRASS, 2))
	var box := UI.vbox(8)
	var row := UI.hbox(12)
	var picture := thumbnail("%s_t1" % type, 0, Vector2(88, 76))
	if not unlocked:
		picture.modulate = Color(0.56, 0.60, 0.60, 0.7)
	row.add_child(picture)
	var info := UI.vbox(3)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_child(UI.label(def["name"], "Title", 23, true))
	info.add_child(UI.label(def["blurb"], "MutedLabel", 16, true))
	var built := sim.count_facilities(type)
	if built > 0:
		info.add_child(UI.label("%d in service" % built, "MutedLabel", 15))
	for facility: Sim.Facility in sim.facilities.values():
		if facility.type == type and not facility.built:
			var site := UI.button("Visit building site", "Flat", "locate", UI.SMALL_TAP)
			site.pressed.connect(game.inspect_facility.bind(facility.id, true))
			info.add_child(site)
			break
	row.add_child(info)
	box.add_child(row)
	if unlocked:
		var cost := UI.hbox(8)
		var materials := []
		for item in def["materials"]:
			materials.append("%d %s" % [def["materials"][item], Advisor.item_name(sim, item)])
		var price := UI.vbox(1)
		price.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_prices[type] = UI.label("", "Strong", 18, true)
		price.add_child(_prices[type])
		if not materials.is_empty():
			price.add_child(UI.label("Crew brings " + ", ".join(materials), "MutedLabel", 16, true))
		cost.add_child(price)
		var place := UI.button("Place", "Primary" if recommended else "", "", UI.SMALL_TAP)
		place.custom_minimum_size.x = 82
		place.pressed.connect(game.begin_place.bind(type))
		cost.add_child(place)
		box.add_child(cost)
		_buttons[type] = place
	else:
		box.add_child(UI.label(_unlock_text(type), "MutedLabel", 16, true))
	card.add_child(box)
	add_child(card)


func update() -> void:
	for type in _buttons:
		var cost := int(sim.data.facilities[type]["cost"])
		var button: Button = _buttons[type]
		button.disabled = sim.money < cost
		var price: Label = _prices[type]
		price.text = UI.money(cost)
		if button.disabled:
			price.text += "  ·  %s short" % UI.money(cost - sim.money)
		price.add_theme_color_override("font_color", UI.CLAY if button.disabled else UI.PAPER)


func _unlock_text(type: String) -> String:
	var needs: Array = sim.data.facilities[type]["requires"]
	for goal: Dictionary in sim.data.goals:
		for flag in goal.get("grants", []):
			if needs.has(flag) and not sim.flags.has(flag):
				return "Opens after “%s”." % goal["title"]
	for contract: Dictionary in sim.data.contracts:
		for flag in contract.get("grants", []):
			if needs.has(flag) and not sim.flags.has(flag):
				return "Opens after “%s”." % contract["title"]
	return "Opens later in this chapter."
