extends "res://scripts/ui/panel_base.gd"
## Choose return freight, inspect the last delivery, and commission the valley's own engine.

var _routes := {}
var _timetable: Label
var _manifest: Label
var _last: Label
var _yard: Label
var _engine_name: LineEdit


func signature() -> String:
	return "%d/%d/%d" % [sim.chapter_number(), int(sim.locomotive_commissioned), int(sim.flags.has("engine"))]


func build() -> void:
	_routes.clear()
	if sim.flags.has("engine"):
		_engine_shed()
	var route := UI.panel("Paper")
	var dispatch := UI.vbox(5)
	var title := UI.hbox(8)
	title.add_child(UI.icon_image("train", 28, UI.INK))
	title.add_child(UI.label("Riverbend    –    Iron Hills", "InkTitle", 26, true))
	dispatch.add_child(title)
	_timetable = UI.label("", "Ink", 18, true)
	dispatch.add_child(_timetable)
	_manifest = UI.label("", "Ink", 17, true)
	_last = UI.label("", "InkMuted", 16, true)
	_yard = UI.label("", "InkMuted", 16, true)
	dispatch.add_child(_manifest)
	dispatch.add_child(_last)
	dispatch.add_child(_yard)
	route.add_child(dispatch)
	add_child(route)
	var branch_ride := UI.button("Ride the branch train", "", "train", UI.SMALL_TAP)
	branch_ride.pressed.connect(_ride.bind(true))
	add_child(branch_ride)
	section("What should we bring home?")
	var choices := {
		"mixed": ["Mixed freight", "Share the wagons evenly between goods at the siding."],
		"ore": ["Mineral wagons", "Load ore and coal first. Leave empty crates in Riverbend."],
	}
	if sim.chapter_number() >= 3:
		choices["orchard"] = ["Orchard service", "Take empty crates out, load apples first and fill spare space with minerals."]
	for mode in choices:
		var button := UI.button(choices[mode][0], "Segment", "wagon", UI.SMALL_TAP)
		button.toggle_mode = true
		button.pressed.connect(_set_route.bind(mode))
		add_child(button)
		add_child(UI.label(choices[mode][1], "MutedLabel", 16, true))
		_routes[mode] = button


func _engine_shed() -> void:
	var card := UI.panel("Paper")
	var box := UI.vbox(7)
	box.add_child(UI.label("Locomotive shed", "InkTitle", 26))
	var name_row := UI.hbox(8)
	_engine_name = LineEdit.new()
	_engine_name.text = sim.locomotive_name
	_engine_name.max_length = 32
	_engine_name.placeholder_text = "Locomotive name"
	_engine_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_engine_name.custom_minimum_size = Vector2(80, UI.SMALL_TAP)
	_engine_name.text_submitted.connect(func(_value: String): _name_engine())
	name_row.add_child(_engine_name)
	var rename := UI.button("Name", "PaperButton", "", UI.SMALL_TAP)
	rename.pressed.connect(_name_engine)
	name_row.add_child(rename)
	box.add_child(name_row)
	if sim.locomotive_commissioned:
		box.add_child(UI.label("In daily service · freight capacity %d" % sim.train_capacity(), "Ink", 17, true))
		var ride := UI.button("Ride with the engine", "Primary", "train", UI.SMALL_TAP)
		ride.pressed.connect(_ride)
		box.add_child(ride)
	else:
		var commission := UI.button("Put engine into service", "Primary", "train", UI.SMALL_TAP)
		commission.pressed.connect(_commission)
		box.add_child(commission)
	card.add_child(box)
	add_child(card)


func _name_engine() -> bool:
	var ok := sim.cmd_name_locomotive(_engine_name.text)
	_engine_name.text = sim.locomotive_name
	_engine_name.release_focus()
	if ok:
		game.command_feedback(true, "stamp")
	else:
		game.toast("Give the engine a name first.", "train")
	return ok


func _commission() -> void:
	if not _name_engine():
		return
	var ok := sim.cmd_commission_locomotive()
	game.command_feedback(ok, "fanfare")
	if ok:
		game.autosave_requested.emit()
	refresh()


func _ride(branch: bool = false) -> void:
	game.close_panel()
	game.world.follow_train(branch)
	game.toast("Ride along · drag the map to step off.", "train")


func _set_route(mode: String) -> void:
	game.command_feedback(sim.cmd_set_route(mode))
	update()


func _cargo(items: Dictionary) -> String:
	var list := []
	for item in items:
		if int(items[item]) > 0:
			list.append("%d %s" % [items[item], Advisor.item_name(sim, item)])
	return ", ".join(list)


func _timetable_text() -> String:
	var clock := sim.branch_clock
	match sim.branch_leg:
		1:
			return "Due at Iron Hills in " + UI.clock(Sim.RailTraffic.BRANCH_ARRIVAL - clock)
		2:
			if clock < Sim.RailTraffic.BRANCH_RETURN:
				return "At the siding · leaves for home in " + UI.clock(Sim.RailTraffic.BRANCH_RETURN - clock)
			return "Due back in Riverbend in " + UI.clock(Sim.RailTraffic.BRANCH_HOME - clock)
	var until_departure := Sim.RailTraffic.BRANCH_DEPARTURE - clock
	if sim.branch_leg == 3:
		until_departure = Sim.DAY_LENGTH - sim.day_time + Sim.RailTraffic.BRANCH_DEPARTURE
	return "Leaves Riverbend in " + UI.clock(until_departure)


func update() -> void:
	_timetable.text = _timetable_text()
	var cargo := _cargo(sim.branch_cargo)
	_manifest.text = "Aboard now · " + cargo if cargo != "" else "Empty wagons · room for %d" % sim.branch_capacity()
	var yard := _cargo(sim.siding_stock)
	_yard.text = "At the siding · " + yard if yard != "" else "The siding is clear."
	var last := _cargo(sim.branch_last_delivery)
	_last.text = "Last delivery · " + last
	_last.visible = last != ""
	for mode in _routes:
		_routes[mode].set_pressed_no_signal(mode == sim.route_mode)
