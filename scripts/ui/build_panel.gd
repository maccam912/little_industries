extends "res://scripts/ui/panel_base.gd"
## Choose a building to place. Locked buildings say which goal opens them.

const ORDER := ["forestry", "sawmill", "workshop", "quarry", "stoneyard", "framing"]

var highlight := ""
var _buttons := {}


func _init(owner: Control, focus: Variant = null) -> void:
	super(owner)
	highlight = focus if focus is String else ""


func signature() -> String:
	var parts := []
	for type in ORDER:
		parts.append("%s%d%d" % [type, int(sim.facility_unlocked(type)), sim.count_facilities(type)])
	return ",".join(parts)


func build() -> void:
	_buttons.clear()
	add_child(UI.label("Set buildings on open ground. Haulers carry the materials over and builders raise it.", "MutedLabel", 16, true))
	for type in ORDER:
		var def: Dictionary = sim.data.facilities[type]
		var unlocked := sim.facility_unlocked(type)
		var card := UI.panel("Card")
		if type == highlight and unlocked:
			card.add_theme_stylebox_override("panel", UI.box(UI.ENAMEL_LIGHT, 9, 12.0, UI.BRASS, 2))
		var row := UI.hbox(12)
		var picture := thumbnail("%s_t1" % type, 0, Vector2(96, 84))
		if not unlocked:
			picture.modulate = Color(0.5, 0.55, 0.55, 0.7)
		row.add_child(picture)
		var info := UI.vbox(4)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var title := UI.hbox(8)
		title.add_child(UI.label(def["name"], "Title", 23))
		var built := sim.count_facilities(type) + _under_construction(type)
		if built > 0:
			title.add_child(UI.label("%d built" % built, "MutedLabel", 15))
		info.add_child(title)
		info.add_child(UI.label(def["blurb"], "MutedLabel", 16, true))
		if unlocked:
			var cost := UI.hbox(12)
			var price := UI.hbox(4)
			price.add_child(UI.icon_image("coin", 22, UI.BRASS))
			price.add_child(UI.label(UI.money(int(def["cost"])), "Strong", 18))
			cost.add_child(price)
			var materials: Dictionary = def.get("materials", {})
			if not materials.is_empty():
				cost.add_child(materials_row(materials))
			info.add_child(cost)
		else:
			var locked := UI.hbox(6)
			locked.add_child(UI.icon_image("lock", 20, UI.MUTED))
			locked.add_child(UI.label(_unlock_text(type), "MutedLabel", 16, true))
			info.add_child(locked)
		row.add_child(info)
		if unlocked:
			var place := UI.button("Place", "Primary" if type == highlight else "", "")
			place.custom_minimum_size.x = 84
			place.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			place.pressed.connect(_place.bind(type))
			row.add_child(place)
			_buttons[type] = place
		card.add_child(row)
		add_child(card)


func update() -> void:
	for type in _buttons:
		var cost := int(sim.data.facilities[type]["cost"])
		var button: Button = _buttons[type]
		button.disabled = sim.money < cost
		button.tooltip_text = "" if not button.disabled else "You need %s" % UI.money(cost)


func _under_construction(type: String) -> int:
	var count := 0
	for facility: Sim.Facility in sim.facilities.values():
		if facility.type == type and not facility.built:
			count += 1
	return count


func _unlock_text(type: String) -> String:
	var needs: Array = sim.data.facilities[type]["requires"]
	for goal: Dictionary in sim.data.goals:
		for flag in goal.get("grants", []):
			if needs.has(flag):
				return "Opens when you complete: %s" % goal["title"]
	for contract: Dictionary in sim.data.contracts:
		for flag in contract.get("grants", []):
			if needs.has(flag):
				return "Opens with the bridge %s" % String(contract["title"]).to_lower()
	return "Opens later in the chapter"


func _place(type: String) -> void:
	game.begin_place(type)
