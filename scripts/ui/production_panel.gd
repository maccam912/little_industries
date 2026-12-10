extends "res://scripts/ui/panel_base.gd"
## Every building at a glance, with the depot's biggest problem and what to do about it.

var _advice: PanelContainer
var _crew: Label
var _rows := {}


func signature() -> String:
	var ids := []
	for facility: Sim.Facility in sim.facilities.values():
		ids.append("%d:%d:%d" % [facility.id, facility.tier, int(facility.built)])
	var tip := Advisor.bottleneck(sim)
	return ",".join(ids) + "|" + str(tip.get("facility", 0)) + String(tip.get("headline", ""))


func build() -> void:
	_rows.clear()
	var tip := Advisor.bottleneck(sim)
	if not tip.is_empty():
		_advice = status_card(tip)
		var show := UI.button("Show " + Advisor.facility_name(sim, sim.facilities[tip["facility"]]), "", "locate", UI.SMALL_TAP)
		show.pressed.connect(game.inspect_facility.bind(tip["facility"], true))
		_advice.get_child(0).add_child(show)
		add_child(_advice)
	elif sim.facilities.size() > 1:
		add_child(status_card({"headline": "Running smoothly", "cause": "No building has been held up for long.", "action": "", "tone": Advisor.Tone.GOOD}))
	_crew = UI.label("", "MutedLabel", 16, true)
	add_child(_crew)
	for facility: Sim.Facility in sim.facilities.values():
		var button := Button.new()
		button.theme_type_variation = "Flat"
		button.custom_minimum_size.y = 76
		button.pressed.connect(game.inspect_facility.bind(facility.id, true))
		var row := UI.hbox(10)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.set_anchors_preset(Control.PRESET_FULL_RECT)
		row.offset_left = 4
		row.offset_right = -4
		var sprite_name := "%s_t%d" % [facility.type, facility.tier] if facility.built else "site_%d" % sim.facility_size(facility)
		row.add_child(thumbnail(sprite_name, 0, Vector2(64, 60)))
		var info := UI.vbox(2)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_row := UI.hbox(6)
		name_row.add_child(UI.label(Advisor.facility_name(sim, facility), "Strong", 18))
		if facility.built:
			name_row.add_child(UI.label(sim.tier_def(facility)["name"], "MutedLabel", 15))
		info.add_child(name_row)
		var status := UI.label("", "", 16)
		status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		status.clip_text = true
		info.add_child(status)
		var bar := UI.progress(0.0, "ProgressSpruce", 6)
		info.add_child(bar)
		row.add_child(info)
		var staff := UI.label("", "", 17)
		staff.custom_minimum_size.x = 52
		staff.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(staff)
		row.add_child(UI.icon_image("chevron", 18, UI.MUTED))
		button.add_child(row)
		add_child(button)
		_rows[facility.id] = {"status": status, "bar": bar, "staff": staff}


func update() -> void:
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
	_crew.text = "%d workers: %d at buildings, %d carrying or building, %d free." % [sim.workers.size(), at_posts, hauling, resting]
	for id in _rows:
		var facility: Sim.Facility = sim.facilities.get(id)
		if facility == null:
			continue
		var row: Dictionary = _rows[id]
		var info := Advisor.explain(sim, facility)
		var label: Label = row["status"]
		label.text = info["headline"]
		label.add_theme_color_override("font_color", UI.CLAY if info["tone"] == Advisor.Tone.WARN else (UI.SAGE if info["tone"] == Advisor.Tone.GOOD else UI.MUTED))
		var bar: ProgressBar = row["bar"]
		bar.value = Advisor.utilisation(facility)
		bar.visible = facility.built and sim.max_staff(facility) > 0
		var staff: Label = row["staff"]
		staff.text = "%d/%d" % [facility.staff.size(), sim.max_staff(facility)] if facility.built and sim.max_staff(facility) > 0 else ""
