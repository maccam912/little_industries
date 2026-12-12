extends "res://scripts/ui/panel_base.gd"
## A depot-wide view of the crew and workshops. Keep the rows in place while work changes.

enum Filter { ALL, STALLED, PAUSED, VACANCIES, CONSTRUCTION }

var _advice: VBoxContainer
var _last_tip := {}
var _crew: Label
var _rows := {}
var _choose: OptionButton
var _filter: int = Filter.ALL
var _empty: Label


func save_ui_state() -> Dictionary:
	return {"filter": _filter}


func restore_ui_state(state: Dictionary) -> void:
	_filter = state.get("filter", Filter.ALL)


func signature() -> String:
	var ids := [str(sim.chapter_number())]
	for facility: Sim.Facility in sim.facilities.values():
		ids.append("%d:%d:%d" % [facility.id, facility.tier, int(facility.built)])
	return ",".join(ids)


func build() -> void:
	_rows.clear()
	_last_tip = {}
	_choose = OptionButton.new()
	_choose.custom_minimum_size.y = UI.SMALL_TAP
	for option in ["All buildings", "Held up", "Paused", "Room for more crew", "Building or upgrading"]:
		_choose.add_item(option)
	if sim.chapter_number() > 1:
		for n in sim.chapter_number():
			_choose.add_item(sim.data.chapters[n]["title"])
	_choose.select(_filter)
	_choose.item_selected.connect(_select_filter)
	add_child(_choose)
	_advice = UI.vbox(0)
	add_child(_advice)
	_crew = UI.label("", "MutedLabel", 16, true)
	add_child(_crew)
	_empty = UI.label("", "MutedLabel", 17, true)
	add_child(_empty)
	for facility: Sim.Facility in sim.facilities.values():
		var button := UI.button("", "Flat", "", 76)
		button.pressed.connect(game.inspect_facility.bind(facility.id, true))
		var row := UI.hbox(8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 4
		row.offset_right = -4
		var sprite_name := "%s_t%d" % [facility.type, facility.tier] if facility.built else "site_%d" % sim.facility_size(facility)
		row.add_child(thumbnail(sprite_name, facility.rot, Vector2(64, 60)))
		var info := UI.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var heading := UI.label(Advisor.facility_name(sim, facility), "Title", 20)
		heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		heading.clip_text = true
		info.add_child(heading)
		var status := UI.label("", "", 16)
		status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status.clip_text = true
		info.add_child(status)
		var bar := UI.progress(0.0, "ProgressSpruce", 6)
		info.add_child(bar)
		row.add_child(info)
		var crew := UI.vbox(2)
		crew.alignment = BoxContainer.ALIGNMENT_CENTER
		crew.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var count := UI.hbox(4)
		count.alignment = BoxContainer.ALIGNMENT_END
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.add_child(UI.icon_image("workers", 18))
		var staff := UI.label("", "", 17)
		count.add_child(staff)
		crew.add_child(count)
		var busy := UI.label("", "MutedLabel", 15)
		busy.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		busy.custom_minimum_size.x = 68
		crew.add_child(busy)
		row.add_child(crew)
		var warning := UI.icon_image("warning", 18, UI.CLAY)
		var arrow := UI.icon_image("chevron", 18, UI.MUTED)
		row.add_child(warning)
		row.add_child(arrow)
		button.add_child(row)
		add_child(button)
		_rows[facility.id] = {"button": button, "status": status, "bar": bar, "staff": staff,
			"crew": crew, "busy": busy, "warning": warning, "arrow": arrow}


func _select_filter(index: int) -> void:
	_filter = index
	update()


func _matches(facility: Sim.Facility, stalled: bool) -> bool:
	match _filter:
		Filter.ALL:
			return true
		Filter.STALLED:
			return stalled
		Filter.PAUSED:
			return facility.paused
		Filter.VACANCIES:
			return facility.built and not facility.paused and facility.staff_target < sim.max_staff(facility)
		Filter.CONSTRUCTION:
			return facility.site != 0
	return int(sim.data.facilities[facility.type].get("chapter", 1)) == _filter - Filter.size() + 1


func _update_advice() -> void:
	var tip := Advisor.bottleneck(sim) if _filter == Filter.ALL else {}
	if tip == _last_tip:
		return
	_last_tip = tip
	UI.clear(_advice)
	if not tip.is_empty():
		var card := status_card(tip)
		var links := UI.hbox()
		for key in ["facility", "supplier"]:
			if not tip.has(key):
				continue
			var show := UI.button("Show " + Advisor.facility_name(sim, sim.facilities[tip[key]]), "", "locate", UI.SMALL_TAP)
			show.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			show.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			show.pressed.connect(game.inspect_facility.bind(tip[key], true))
			links.add_child(show)
		card.get_child(0).add_child(links)
		_advice.add_child(card)
		_pass_pointer(_advice)


func update() -> void:
	_update_advice()
	_advice.visible = not _last_tip.is_empty()
	var at_posts := 0
	var hauling := 0
	var resting := 0
	for worker: Sim.Worker in sim.workers:
		if worker.home != 0:
			at_posts += 1
		elif worker.job.is_empty():
			resting += 1
		else:
			hauling += 1
	_crew.text = "%d assigned  ·  %d hauling or building  ·  %d free" % [at_posts, hauling, resting]
	var held_up := 0
	var shown := 0
	for id in _rows:
		var facility: Sim.Facility = sim.facilities.get(id)
		if facility == null:
			continue
		var row: Dictionary = _rows[id]
		# Count the same sustained stoppages as the Production badge, including those
		# too recent to be the biggest bottleneck over the whole statistics window.
		var stalled := Advisor.has_stalled(facility, 8.0)
		held_up += int(stalled)
		row["button"].visible = _matches(facility, stalled)
		if not row["button"].visible:
			continue
		shown += 1
		var info := Advisor.explain(sim, facility)
		var label: Label = row["status"]
		label.text = info["headline"]
		label.add_theme_color_override("font_color", UI.CLAY if info["tone"] == Advisor.Tone.WARN else (UI.SAGE if info["tone"] == Advisor.Tone.GOOD else UI.MUTED))
		var bar: ProgressBar = row["bar"]
		bar.value = Advisor.utilisation(facility)
		bar.visible = facility.built and sim.max_staff(facility) > 0
		row["crew"].visible = bar.visible
		row["staff"].text = "%d/%d" % [facility.staff.size(), sim.max_staff(facility)]
		row["busy"].text = "%d%% busy" % roundi(bar.value * 100)
		row["warning"].visible = stalled
		row["arrow"].visible = not stalled
	var title := "Held up · %d" % held_up
	if title != _choose.get_item_text(Filter.STALLED):
		_choose.set_item_text(Filter.STALLED, title)
	_empty.visible = shown == 0
	if shown == 0:
		match _filter:
			Filter.STALLED: _empty.text = "No long waits at the workshops."
			Filter.PAUSED: _empty.text = "No buildings are paused."
			Filter.VACANCIES: _empty.text = "Every open workshop has a full crew."
			Filter.CONSTRUCTION: _empty.text = "The builders have no work lined up."
			_: _empty.text = "No buildings here yet. You'll find them in Build."
