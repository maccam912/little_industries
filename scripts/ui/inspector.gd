extends "res://scripts/ui/panel_base.gd"
## Inspect one building, Riverbend lot or the bridge: what it is doing, why, and the
## one action most worth taking.

const WorldGen = preload("res://scripts/sim/world_gen.gd")
const PRIORITIES := ["Low", "Normal", "High"]

var kind := ""
var target: Variant
var _status_box: VBoxContainer
var _last_status := {}
var _batch: ProgressBar
var _trace: Button
var _trace_item := ""
var _staff_value: Label
var _staff_note: Label
var _staff_less: Button
var _staff_more: Button
var _output: Label
var _busy: ProgressBar
var _buffers: Label
var _register: Label
var _jobs_toggle: Button
var _jobs_list: Label
var _motor_button: Button
var _motor_note: Label
var _upgrade: Button
var _upgrade_note: Label
var _site_rows: Array = []
var _site_id := 0
var _labour: ProgressBar
var _priority_buttons := []
var _pause: Button
var _demolish: Button
var _keep: Button
var _demolish_note: Label
var _demolish_armed := false
var _recipe_buttons := {}
var _burn_buttons := {}
var _burn_empty: Label


func _init(owner: Control, what: String, arg: Variant) -> void:
	super(owner)
	kind = what
	target = arg


func title() -> String:
	match kind:
		"facility":
			var facility: Sim.Facility = sim.facilities.get(target)
			return Advisor.facility_name(sim, facility) if facility else "Building"
		"lot":
			var contract := _lot_contract()
			if sim.lots_built[target]:
				return "Riverbend home" if target != 3 else "Riverbend schoolhouse"
			return contract.get("title", "Riverbend lot")
		"bridge":
			return "The railway bridge"
	return ""


func signature() -> String:
	match kind:
		"facility":
			var facility: Sim.Facility = sim.facilities.get(target)
			if facility == null:
				return "gone"
			var unlocked := []
			for recipe in sim.data.facilities[facility.type].get("recipes", []):
				unlocked.append(int(sim.recipe_unlocked(recipe)))
			return "%d/%d/%d/%s/%d/%d" % [facility.tier, int(facility.built), facility.site, str(unlocked), int(facility.motorized), sim.power_capacity()]
		"lot":
			var contract := _lot_contract()
			var order: Sim.Order = sim.orders.get(contract.get("id", ""))
			return "%d%s" % [int(sim.lots_built[target]), "" if order == null else "%d%d%d" % [int(order.unlocked), int(order.active), int(order.done)]]
		"bridge":
			var parts := [str(sim.bridge_stage)]
			for contract: Dictionary in sim.data.contracts:
				if contract["type"] == "project" and int(contract.get("chapter", 1)) == 1:
					var order: Sim.Order = sim.orders[contract["id"]]
					parts.append("%d%d" % [int(order.unlocked), int(order.active)])
			return "".join(parts)
	return ""


func build() -> void:
	_recipe_buttons.clear()
	_burn_buttons.clear()
	_burn_empty = null
	_priority_buttons.clear()
	_site_rows.clear()
	_last_status = {}
	_site_id = 0
	_batch = null
	_trace = null
	_upgrade = null
	_staff_value = null
	_output = null
	_register = null
	_motor_button = null
	_motor_note = null
	_pause = null
	_demolish = null
	_demolish_armed = false
	_labour = null
	match kind:
		"facility":
			_build_facility()
		"lot":
			_build_lot()
		"bridge":
			_build_bridge()


func update() -> void:
	match kind:
		"facility":
			_update_facility()
		"lot", "bridge":
			_update_site()


# --- Facility ------------------------------------------------------------------------------

func _build_facility() -> void:
	var facility: Sim.Facility = sim.facilities.get(target)
	if facility == null:
		add_child(UI.label("This building has been cleared away.", "MutedLabel", 17))
		return
	var def: Dictionary = sim.data.facilities[facility.type]
	var head := UI.hbox(12)
	var sprite_name := "%s_t%d" % [facility.type, facility.tier] if facility.built else "site_%d" % def["size"]
	head.add_child(thumbnail(sprite_name, facility.rot, Vector2(110, 96)))
	var about := UI.vbox(4)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if facility.built:
		about.add_child(UI.label(sim.tier_def(facility)["name"], "Title", 23, true))
		if def["tiers"].size() > 1:
			about.add_child(UI.label("Tier %d of %d" % [facility.tier, def["tiers"].size()], "MutedLabel", 15))
		about.add_child(UI.label(sim.tier_def(facility)["effect"], "MutedLabel", 16, true))
	else:
		about.add_child(UI.label("Under construction", "Strong", 17))
		about.add_child(UI.label(def["blurb"], "MutedLabel", 15, true))
	head.add_child(about)
	add_child(head)

	if facility.built and def["kind"] == "office":
		var plans := UI.button("View engineering plans", "Primary", "upgrade")
		plans.pressed.connect(game.open_panel.bind("engineering"))
		add_child(plans)
	_status_box = UI.vbox(0)
	add_child(_status_box)

	if not facility.built or facility.site != 0:
		_site_block(sim.sites.get(facility.site))
	if facility.built and def["kind"] == "store":
		_store_block()
	if facility.built and def["kind"] == "recycler":
		_burn_block()
	if facility.built and sim.max_staff(facility) > 0:
		_work_controls()
		_staff_block()
	if facility.built and def["kind"] == "maker":
		_recipe_block(facility)
	if facility.built and sim.max_staff(facility) > 0:
		var output := UI.panel("Card")
		var box := UI.vbox(6)
		_output = UI.label("", "", 17, true)
		box.add_child(_output)
		var busy_row := UI.hbox(8)
		busy_row.add_child(UI.label("Busy", "MutedLabel", 15))
		_busy = UI.progress(0.0, "ProgressSpruce", 8)
		_busy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		busy_row.add_child(_busy)
		box.add_child(busy_row)
		_buffers = UI.label("", "MutedLabel", 15, true)
		box.add_child(_buffers)
		output.add_child(box)
		add_child(output)
	if facility.built and def["kind"] == "maker":
		_priority_block()
		if sim.power_capacity() > 0:
			_motor_block(facility)
	if facility.built and def["tiers"].size() > 1:
		_upgrade_block(facility)
	if facility.built and sim.max_staff(facility) > 0:
		_register_block()
	if facility.id != sim.warehouse_id:
		var tools := UI.hbox(8)
		_keep = UI.button("Keep", "", "", UI.SMALL_TAP)
		_keep.pressed.connect(_cancel_demolition)
		tools.add_child(_keep)
		_demolish = UI.button("Demolish", "Flat", "demolish", UI.SMALL_TAP)
		_demolish.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_demolish.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_demolish.add_theme_color_override("font_color", UI.CLAY)
		_demolish.add_theme_color_override("icon_normal_color", UI.CLAY)
		_demolish.pressed.connect(_demolish_pressed)
		tools.add_child(_demolish)
		add_child(tools)
		_demolish_note = UI.label("", "MutedLabel", 15, true)
		add_child(_demolish_note)


func _work_controls() -> void:
	var row := UI.hbox(8)
	_pause = UI.button("", "", "pause", UI.SMALL_TAP)
	_pause.pressed.connect(_toggle_pause)
	row.add_child(_pause)
	_trace = UI.button("", "", "stock", UI.SMALL_TAP)
	_trace.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_trace.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_trace.pressed.connect(_trace_product)
	row.add_child(_trace)
	add_child(row)


func _trace_product() -> void:
	if _trace_item.is_empty():
		game.open_panel("stock")
	else:
		game.open_panel("supply", _trace_item)


func _update_status(facility: Sim.Facility) -> void:
	var info := Advisor.explain(sim, facility)
	if info != _last_status:
		_last_status = info
		UI.clear(_status_box)
		var card := status_card(info)
		_batch = null
		var supplier: Sim.Facility = sim.facilities.get(info.get("supplier", 0))
		if supplier:
			var visit := UI.button("Visit " + Advisor.facility_name(sim, supplier), "", "locate", UI.SMALL_TAP)
			visit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			visit.pressed.connect(game.inspect_facility.bind(supplier.id, true))
			card.get_child(0).add_child(visit)
		if facility.status == Sim.Status.WORKING and not facility.paused and sim.data.facilities[facility.type]["kind"] in ["maker", "recycler"]:
			_batch = UI.progress(facility.progress, "ProgressBrass", 7)
			card.get_child(0).add_child(_batch)
		_status_box.add_child(card)
		_pass_pointer(_status_box)
	if _batch:
		_batch.value = facility.progress
	if _trace:
		_trace_item = info.get("item", "")
		if facility.status == Sim.Status.WAIT_INPUT:
			_trace_item = facility.wait_item
		elif _trace_item.is_empty() and facility.recipe != "" and (facility.progress > 0.0 or facility.enabled.has(facility.recipe)):
			_trace_item = sim.data.recipes[facility.recipe]["outputs"].keys()[0]
		_trace.text = "Check stock" if _trace_item.is_empty() else "Trace " + Advisor.item_name(sim, _trace_item)


func _store_block() -> void:
	var stock := UI.button("Check stock", "", "stock", UI.SMALL_TAP)
	stock.pressed.connect(game.open_panel.bind("stock"))
	add_child(stock)
	if sim.flags.has("tipper"):
		add_child(UI.label("With tippers, haulers carry %d at a time." % sim.carry_capacity(), "MutedLabel", 16, true))


func _staff_block() -> void:
	var card := UI.panel("Card")
	var box := UI.vbox(6)
	var row := UI.hbox(8)
	row.add_child(UI.icon_image("workers", 24, UI.PAPER))
	var title := UI.label("Workers", "Strong", 18)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	_staff_less = UI.icon_button("minus", "One fewer worker", "", 52)
	_staff_less.pressed.connect(_step_staff.bind(-1))
	row.add_child(_staff_less)
	_staff_value = UI.label("", "Strong", 20)
	_staff_value.custom_minimum_size.x = 48
	_staff_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(_staff_value)
	_staff_more = UI.icon_button("plus", "One more worker", "", 52)
	_staff_more.pressed.connect(_step_staff.bind(1))
	row.add_child(_staff_more)
	box.add_child(row)
	_staff_note = UI.label("", "MutedLabel", 15, true)
	box.add_child(_staff_note)
	card.add_child(box)
	add_child(card)


func _recipe_block(facility: Sim.Facility) -> void:
	var recipes := []
	var outputs := {}
	for id in sim.data.facilities[facility.type].get("recipes", []):
		var recipe: Dictionary = sim.data.recipes[id]
		if int(recipe.get("chapter", 1)) <= sim.chapter_number():
			recipes.append(id)
			var product: String = recipe["outputs"].keys()[0]
			outputs[product] = int(outputs.get(product, 0)) + 1
	if recipes.size() <= 1:
		return
	var card := UI.panel("Card")
	var box := UI.vbox(6)
	box.add_child(UI.label("Products", "Strong", 18))
	box.add_child(UI.label("The crew makes one batch of each ticked product in turn, skipping any at their target or out of room. The yard holds %d of each." % sim.out_capacity(facility), "MutedLabel", 15, true))
	var alternatives := []
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	for recipe in recipes:
		var item: String = sim.data.recipes[recipe]["outputs"].keys()[0]
		var button := UI.button("", "", "", UI.SMALL_TAP)
		button.toggle_mode = true
		button.text = sim.data.items[item]["name"]
		if outputs[item] > 1:
			var method: Dictionary = sim.data.recipes[recipe]
			button.text = method["name"]
			var inputs := []
			for ingredient in method["inputs"]:
				inputs.append("%d %s" % [method["inputs"][ingredient], Advisor.item_name(sim, ingredient)])
			var formula := "%s · %s → %d %s" % [method["name"], ", ".join(inputs), method["outputs"][item], Advisor.item_name(sim, item)]
			button.tooltip_text = formula
			if sim.recipe_unlocked(recipe):
				alternatives.append(formula)
		button.add_theme_constant_override("icon_max_width", 22)
		if not sim.recipe_unlocked(recipe):
			button.disabled = true
			button.icon = UI.icon("lock")
			button.tooltip_text = "Not discovered yet"
		else:
			button.button_pressed = facility.enabled.has(recipe)
			button.toggled.connect(_toggle_recipe.bind(recipe))
		var on := UI.box(UI.ENAMEL_DARK, 6, 10.0, UI.SAGE, 2)
		button.add_theme_stylebox_override("pressed", on)
		button.add_theme_stylebox_override("hover_pressed", on)
		flow.add_child(button)
		_recipe_buttons[recipe] = button
	box.add_child(flow)
	if not alternatives.is_empty():
		box.add_child(UI.label("\n".join(alternatives), "MutedLabel", 15, true))
	card.add_child(box)
	add_child(card)


## Every good has a button, shown while there is some to spare. The ones that have filled
## the warehouse come first.
func _burn_block() -> void:
	var card := UI.panel("Card")
	var box := UI.vbox(6)
	box.add_child(UI.label("Burn the extra", "Strong", 18))
	box.add_child(UI.label("Tick a good to burn what’s above its stock target. The crew stops there, and never touches goods an order or workshop has asked for.", "MutedLabel", 15, true))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 8)
	flow.add_theme_constant_override("v_separation", 8)
	var full := []
	var rest := []
	for item in sim.data.item_order:
		(full if sim.store_room(item) <= 0 else rest).append(item)
	for item in full + rest:
		var button := UI.button("", "", "", UI.SMALL_TAP)
		button.toggle_mode = true
		button.add_theme_constant_override("icon_max_width", 22)
		button.toggled.connect(_toggle_burn.bind(item))
		var on := UI.box(UI.ENAMEL_DARK, 6, 10.0, UI.BRASS, 2)
		button.add_theme_stylebox_override("pressed", on)
		button.add_theme_stylebox_override("hover_pressed", on)
		flow.add_child(button)
		_burn_buttons[item] = button
	box.add_child(flow)
	_burn_empty = UI.label("Nothing is above its target. Lower a target in Stock to free some up.", "", 16, true)
	box.add_child(_burn_empty)
	card.add_child(box)
	add_child(card)


func _toggle_burn(on: bool, item: String) -> void:
	game.command_feedback(sim.cmd_set_scrap(target, item, on))
	update()


func _update_burning(facility: Sim.Facility) -> void:
	var shown := 0
	for item in _burn_buttons:
		var button: Button = _burn_buttons[item]
		var ticked := facility.scrap.has(item)
		var spare := sim.surplus(item)
		button.visible = ticked or spare > 0
		if not button.visible:
			continue
		shown += 1
		button.text = "%s · %d" % [sim.data.items[item]["name"], spare]
		button.icon = UI.icon("check" if ticked else "plus")
		button.set_pressed_no_signal(ticked)
	_burn_empty.visible = shown == 0


func _priority_block() -> void:
	var row := UI.hbox(8)
	var label := UI.label("Delivery priority", "MutedLabel", 16)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	var holder := UI.panel("Bar")
	var segments := UI.hbox(2)
	var group := ButtonGroup.new()
	for i in PRIORITIES.size():
		var b := UI.button(PRIORITIES[i], "Segment", "", 48)
		b.toggle_mode = true
		b.button_group = group
		b.custom_minimum_size.x = 76
		b.pressed.connect(_set_priority.bind(i))
		segments.add_child(b)
		_priority_buttons.append(b)
	holder.add_child(segments)
	row.add_child(holder)
	add_child(row)


func _motor_block(facility: Sim.Facility) -> void:
	var card := UI.panel("Card")
	var box := UI.vbox(5)
	box.add_child(UI.label("Electric drive", "Title", 22))
	_motor_note = UI.label("", "MutedLabel", 16, true)
	box.add_child(_motor_note)
	_motor_button = UI.button("Remove motor" if facility.motorized else "Fit a motor", "", "upgrade", UI.SMALL_TAP)
	_motor_button.pressed.connect(_change_drive)
	box.add_child(_motor_button)
	card.add_child(box)
	add_child(card)


func _change_drive() -> void:
	var facility: Sim.Facility = sim.facilities[target]
	var ok: bool = sim.cmd_remove_motor(target) if facility.motorized else sim.cmd_retrofit(target)
	game.command_feedback(ok, "place")
	refresh()


func _register_block() -> void:
	var paper := UI.panel("Paper")
	var box := UI.vbox(6)
	box.add_child(UI.label("Works register", "InkTitle", 22))
	_register = UI.label("", "Ink", 17, true)
	box.add_child(_register)
	_jobs_toggle = UI.button("Show deliveries", "PaperButton", "orders", UI.SMALL_TAP)
	_jobs_toggle.toggle_mode = true
	_jobs_toggle.toggled.connect(_toggle_deliveries)
	box.add_child(_jobs_toggle)
	_jobs_list = UI.label("", "InkMuted", 16, true)
	_jobs_list.hide()
	box.add_child(_jobs_list)
	paper.add_child(box)
	add_child(paper)


func _toggle_deliveries(open: bool) -> void:
	_jobs_list.visible = open
	_jobs_toggle.text = "Hide deliveries" if open else "Show deliveries"
	game.audio.ui("tap")
	update()


func _update_register(facility: Sim.Facility) -> void:
	var parts := []
	var recycler: bool = sim.data.facilities[facility.type]["kind"] == "recycler"
	var goods_here: Dictionary = facility.burned if recycler else facility.made_items
	var count := 0
	for item in goods_here:
		count += int(goods_here[item])
		parts.append("%d %s" % [goods_here[item], Advisor.item_name(sim, item)])
	var summary := "%d made here since opening" % facility.produced
	if recycler:
		summary = "%d burned here for %s" % [count, UI.money(facility.salvage)]
	if not parts.is_empty():
		summary += "\n" + "  ·  ".join(parts)
	_register.text = summary
	_jobs_toggle.visible = not facility.contributions.is_empty()
	if not _jobs_list.visible:
		return
	var lines := []
	for id in facility.contributions:
		var contract: Dictionary = sim.data.contract_index.get(id, {})
		if contract.is_empty():
			continue
		var goods: Dictionary = facility.contributions[id]
		var supplied := []
		for item in goods:
			supplied.append("%d %s" % [goods[item], Advisor.item_name(sim, item)])
		lines.append("%s · supplied %s" % [contract["title"], ", ".join(supplied)])
	_jobs_list.text = "\n".join(lines)


func _upgrade_block(facility: Sim.Facility) -> void:
	var tiers: Array = sim.data.facilities[facility.type]["tiers"]
	if facility.tier >= tiers.size():
		add_child(UI.label("Fully upgraded.", "MutedLabel", 16))
		return
	if facility.site != 0:
		return
	var next: Dictionary = tiers[facility.tier]
	var card := UI.panel("Card")
	var box := UI.vbox(6)
	var head := UI.hbox(8)
	head.add_child(UI.icon_image("upgrade", 24, UI.BRASS))
	head.add_child(UI.label("Next · %s" % next["name"], "Title", 22, true))
	box.add_child(head)
	box.add_child(UI.label(next["effect"], "", 17, true))
	box.add_child(materials_row(next["materials"]))
	box.add_child(UI.label("The building keeps its place and crew while the work is done.", "MutedLabel", 15, true))
	_upgrade_note = UI.label("", "MutedLabel", 15, true)
	_upgrade_note.add_theme_color_override("font_color", UI.CLAY)
	box.add_child(_upgrade_note)
	_upgrade = UI.button("Upgrade · %s" % UI.money(int(next["cost"])), "Primary")
	_upgrade.pressed.connect(_do_upgrade)
	box.add_child(_upgrade)
	card.add_child(box)
	add_child(card)


func _site_block(site: Sim.Site) -> void:
	if site == null:
		return
	_site_id = site.id
	var card := UI.panel("Card")
	var box := UI.vbox(6)
	box.add_child(UI.label("Upgrade materials" if site.kind == "upgrade" else "Materials on site", "Strong", 18))
	for item in site.needs:
		var row := UI.hbox(8)
		row.add_child(UI.image(Bank.icon(item), Vector2(30, 30)))
		var name := UI.button(sim.data.items[item]["name"], "Flat", "", UI.SMALL_TAP)
		name.alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.add_theme_font_size_override("font_size", 17)
		name.custom_minimum_size.x = 120
		name.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(name)
		var bar := UI.progress(0.0, "ProgressBrass", 8)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(bar)
		var count := UI.label("", "", 17)
		count.custom_minimum_size.x = 56
		count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(count)
		var trace := UI.icon_button("chevron", "Trace this material", "Flat", UI.SMALL_TAP)
		trace.pressed.connect(game.open_panel.bind("supply", item))
		row.add_child(trace)
		box.add_child(row)
		_site_rows.append({"item": item, "bar": bar, "count": count})
	var labour := UI.hbox(8)
	labour.add_child(UI.icon_image("build", 26, UI.PAPER))
	var name := UI.label("Building work", "", 17)
	name.custom_minimum_size.x = 120
	labour.add_child(name)
	_labour = UI.progress(0.0, "ProgressSpruce", 8)
	_labour.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	labour.add_child(_labour)
	labour.add_child(UI.spacer(56))
	box.add_child(labour)
	card.add_child(box)
	add_child(card)


func _update_facility() -> void:
	var facility: Sim.Facility = sim.facilities.get(target)
	if facility == null:
		return
	_update_status(facility)
	_update_site()
	if _staff_value:
		var cap := sim.max_staff(facility)
		_staff_value.text = "%d/%d" % [facility.staff.size(), cap]
		_staff_less.disabled = facility.staff_target <= 0
		var free := sim.free_workers()
		_staff_more.disabled = facility.staff_target >= cap or facility.staff_target >= facility.staff.size() + free
		var note := ""
		if facility.staff_target > facility.staff.size():
			note = "Waiting for a worker to fill the crew of %d. " % facility.staff_target
		if free > 0:
			note += "%d %s available for hauling." % [free, "worker" if free == 1 else "workers"]
		else:
			note += "No spare haulers. Tap the worker count above to hire."
		var tiers: Array = sim.data.facilities[facility.type]["tiers"]
		if facility.staff_target == cap and int(tiers.back().get("staff", 0)) > cap:
			note += " %s seats %d." % [tiers.back()["name"], tiers.back()["staff"]]
		_staff_note.text = note
	if _register:
		_update_register(facility)
	if _motor_note:
		var message: String = "Motor fitted." if facility.motorized else sim.retrofit_error(facility)
		var boost := 100 if sim.flags.has("efficient_drives") else 60
		_motor_note.text = "%s Grid %d/%d drives. A motor raises this building’s speed by %d%%." % [message, sim.power_used(), sim.power_capacity(), boost]
		_motor_button.disabled = facility.site != 0 if facility.motorized else message != ""
	if _output:
		var made := 0
		for value in facility.made:
			made += value
		var window := sim.stat_window()
		# These slots total every product made here, including earlier recipes.
		_busy.value = Advisor.utilisation(facility)
		var recycler: bool = sim.data.facilities[facility.type]["kind"] == "recycler"
		_output.text = "%d %s%s in the last %s · %d%% busy" % [made, "unit" if made == 1 else "units", " burned" if recycler else "",
			_span(window), roundi(_busy.value * 100)]
		var parts := []
		for item_id in facility.inbuf:
			if facility.inbuf[item_id] > 0:
				parts.append("%d %s waiting to be %s" % [facility.inbuf[item_id], Advisor.item_name(sim, item_id), "burned" if recycler else "used"])
		for item_id in facility.outbuf:
			if facility.outbuf[item_id] > 0:
				parts.append("%d %s ready to collect%s" % [facility.outbuf[item_id], Advisor.item_name(sim, item_id),
					" (no room for more)" if sim.rack_full(facility, item_id) else ""])
		_buffers.text = ", ".join(parts) + " in the yard." if not parts.is_empty() else "The yard is empty."
	if _burn_empty:
		_update_burning(facility)
	for recipe in _recipe_buttons:
		var button: Button = _recipe_buttons[recipe]
		var enabled := facility.enabled.has(recipe) and not button.disabled
		if not button.disabled:
			button.icon = UI.icon("check" if enabled else "plus")
		button.set_pressed_no_signal(enabled)
		var current: bool = recipe == facility.recipe and facility.status == Sim.Status.WORKING
		button.add_theme_color_override("font_color", UI.BRASS if current else UI.PAPER)
		button.add_theme_color_override("font_pressed_color", UI.BRASS if current else UI.PAPER)
	for i in _priority_buttons.size():
		_priority_buttons[i].set_pressed_no_signal(i == facility.priority)
	if _pause:
		_pause.text = "Resume" if facility.paused else "Pause"
		_pause.icon = UI.icon("play" if facility.paused else "pause")
	if _upgrade:
		var error := sim.upgrade_error(facility)
		_upgrade.disabled = error != ""
		_upgrade_note.text = error + "." if error != "" else ""
		_upgrade_note.visible = error != ""
	if _demolish:
		var reason: String = sim.demolition_error(facility)
		_demolish.disabled = reason != ""
		_demolish_note.text = reason
		_demolish_note.visible = reason != ""
		if _demolish.disabled:
			_demolish_armed = false
		var refund := int(sim.data.facilities[facility.type]["cost"]) / 2
		if not facility.built:
			refund = int(sim.data.facilities[facility.type]["cost"])
		_keep.visible = _demolish_armed
		_demolish.text = "Confirm demolition · %s back" % UI.money(refund) if _demolish_armed else "Demolish"


func _span(seconds: float) -> String:
	if seconds < 90.0:
		return "second" if roundi(seconds) == 1 else "%d seconds" % roundi(seconds)
	return "%d minutes" % roundi(seconds / 60.0)


func _update_site() -> void:
	var site: Sim.Site = sim.sites.get(_site_id)
	if site == null:
		return
	for row in _site_rows:
		var need: int = site.needs[row["item"]]
		var have: int = mini(site.delivered.get(row["item"], 0), need)
		row["bar"].value = float(have) / maxf(need, 1)
		row["count"].text = "%d/%d" % [have, need]
	_labour.value = site.labor_done / maxf(site.labor, 1.0)


func _step_staff(step: int) -> void:
	var facility: Sim.Facility = sim.facilities.get(target)
	if facility:
		game.command_feedback(sim.cmd_set_staff(facility.id, facility.staff_target + step))
		update()


func _toggle_recipe(on: bool, recipe: String) -> void:
	sim.cmd_set_recipe(target, recipe, on)
	game.command_feedback(true)
	update()


func _set_priority(index: int) -> void:
	sim.cmd_set_priority(target, index)
	game.command_feedback(true)


func _toggle_pause() -> void:
	var facility: Sim.Facility = sim.facilities.get(target)
	if facility:
		sim.cmd_set_paused(facility.id, not facility.paused)
		game.command_feedback(true)
		update()


func _do_upgrade() -> void:
	var ok := sim.cmd_upgrade(target)
	game.command_feedback(ok, "place")
	if ok:
		game.toast("Upgrade started. Haulers are bringing the materials.", "upgrade")
		game.reopen()


func _cancel_demolition() -> void:
	_demolish_armed = false
	game.audio.ui("tap")
	update()


func _demolish_pressed() -> void:
	if not _demolish_armed:
		_demolish_armed = true
		game.audio.ui("tap")
		update()
		return
	var ok := sim.cmd_demolish(target)
	game.command_feedback(ok, "demolish")
	if ok:
		game.close_panel()


# --- Lots and the bridge -------------------------------------------------------------------

func _lot_contract() -> Dictionary:
	for contract: Dictionary in sim.data.contracts:
		if int(contract.get("lot", -1)) == target:
			return contract
	return {}


func _build_lot() -> void:
	var lot: Dictionary = WorldGen.LOTS[target]
	var contract := _lot_contract()
	var head := UI.hbox(12)
	head.add_child(thumbnail(lot["sprite"], 0, Vector2(110, 96)))
	var about := UI.vbox(4)
	about.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if sim.lots_built[target]:
		about.add_child(UI.label("Home to the depot's families.", "Strong", 17, true))
		about.add_child(UI.label("Every home in Riverbend adds beds, so you can hire more workers.", "MutedLabel", 16, true))
	elif not contract.is_empty():
		about.add_child(UI.label(contract["blurb"], "", 17, true))
	head.add_child(about)
	add_child(head)
	if sim.lots_built[target] or contract.is_empty():
		return
	var order: Sim.Order = sim.orders[contract["id"]]
	if not order.unlocked:
		add_child(UI.label("This plot opens later in the chapter.", "MutedLabel", 16))
		return
	add_child(UI.label("Room for %d more workers · reward %s" % [contract.get("housing", 0), UI.money(contract.get("reward", 0))], "Strong", 17))
	if order.active:
		_site_block(sim.sites.get(order.site))
	else:
		add_child(UI.label("Needs:", "MutedLabel", 15))
		add_child(materials_row(contract["needs"]))
		var start := UI.button("Start building", "Primary")
		start.pressed.connect(_start_contract.bind(contract["id"]))
		add_child(start)


func _build_bridge() -> void:
	var names := ["Survey", "Foundations", "Piers", "Trusses", "Deck and track"]
	add_child(UI.label("The Valley Railway will run on across the river once the bridge is finished. Each phase needs materials and builders.", "", 17, true))
	var stages := UI.vbox(6)
	for stage in range(1, 5):
		var row := UI.hbox(10)
		var done := sim.bridge_stage >= stage
		row.add_child(UI.icon_image("check" if done else ("goal" if sim.bridge_stage + 1 == stage else "lock"), 22,
			UI.SAGE if done else (UI.BRASS if sim.bridge_stage + 1 == stage else Color("#5F7670"))))
		row.add_child(UI.label(names[stage], "Strong" if sim.bridge_stage + 1 == stage else "", 18))
		stages.add_child(row)
	add_child(stages)
	for contract: Dictionary in sim.data.contracts:
		if contract["type"] != "project" or int(contract.get("chapter", 1)) != 1:
			continue
		var order: Sim.Order = sim.orders[contract["id"]]
		if order.done or not order.unlocked:
			continue
		var card := UI.panel("Paper")
		var box := UI.vbox(6)
		box.add_child(UI.label(contract["title"], "InkTitle", 24))
		box.add_child(UI.label(contract["blurb"], "InkMuted", 16, true))
		card.add_child(box)
		add_child(card)
		if order.active:
			_site_block(sim.sites.get(order.site))
		else:
			box.add_child(materials_row(contract["needs"], {}, true))
			var label := "Begin this phase"
			if int(contract.get("cost", 0)) > 0:
				label += " · " + UI.money(contract["cost"])
			var start := UI.button(label, "Primary")
			start.disabled = sim.money < int(contract.get("cost", 0))
			start.pressed.connect(_start_contract.bind(contract["id"]))
			box.add_child(start)
		return
	if sim.chapter_done:
		add_child(UI.label("The bridge is open. Trains now run on to the Iron Hills.", "Strong", 18, true))
	elif sim.bridge_stage == 0:
		add_child(UI.label("The railway will ask for the bridge once you can dress stone. Keep following the goals.", "MutedLabel", 16, true))


func _start_contract(id: String) -> void:
	var ok := sim.cmd_set_order(id, true)
	game.command_feedback(ok, "stamp")
	if ok:
		game.reopen()
