extends "res://scripts/ui/panel_base.gd"
## Plans use ordinary construction jobs at the drawing office. A prototype consumes the
## listed materials, then its design remains available throughout the valley.

var _statuses := {}
var _starts := {}
var _materials := {}
var _chapter := 0
var _highlight := ""
var _current := ""


func _init(owner: Control, focus: Variant = null) -> void:
	super(owner)
	var plan: Dictionary = sim.data.contract_index.get(focus, {})
	if plan.get("type") == "research":
		_chapter = int(plan["chapter"])
		_highlight = plan["id"]


func save_ui_state() -> Dictionary:
	return {"chapter": _chapter, "highlight": _highlight}


func restore_ui_state(state: Dictionary) -> void:
	_chapter = state.get("chapter", 0)
	_highlight = state.get("highlight", "")


func signature() -> String:
	var result := [str(sim.chapter_number()), str(sim.count_facilities("drawing_office"))]
	for plan: Dictionary in sim.data.contracts:
		if plan["type"] == "research":
			var order: Sim.Order = sim.orders[plan["id"]]
			result.append("%d%d%d" % [int(order.unlocked), int(order.active), int(order.done)])
	return "|".join(result)


func build() -> void:
	_statuses.clear()
	_starts.clear()
	_materials.clear()
	_current = ""
	for site: Sim.Site in sim.sites.values():
		if site.kind == "research":
			_current = site.contract
			break
	if _chapter == 0:
		_chapter = sim.chapter_number()
	if sim.count_facilities("drawing_office") == 0:
		add_child(UI.label("Build the drawing office to assemble and test these plans.", "", 18, true))
		if sim.facility_unlocked("drawing_office"):
			var place := UI.button("Place drawing office", "Primary", "build")
			place.pressed.connect(game.begin_place.bind("drawing_office"))
			add_child(place)
	elif _current != "" and _current != _highlight:
		var work := UI.button("At the drawing office · " + sim.data.contract_index[_current]["title"], "", "locate", UI.SMALL_TAP)
		work.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		work.pressed.connect(game.open_panel.bind("engineering", _current))
		add_child(work)
	var choose := OptionButton.new()
	choose.custom_minimum_size.y = UI.SMALL_TAP
	for n in range(2, sim.data.chapters.size() + 1):
		var title: String = sim.data.chapters[n - 1]["title"]
		choose.add_item("%s · upcoming" % title if n > sim.chapter_number() else title, n)
	choose.select(choose.get_item_index(_chapter))
	choose.item_selected.connect(func(index: int): _select_chapter(choose.get_item_id(index)))
	add_child(choose)
	var branches := {}
	for plan: Dictionary in sim.data.contracts:
		if plan["type"] != "research" or int(plan["chapter"]) != _chapter:
			continue
		var branch: String = plan.get("branch", "Engineering")
		if not branches.has(branch):
			branches[branch] = []
		branches[branch].append(plan)
	var branch_order := branches.keys()
	if _highlight != "":
		var selected: Dictionary = sim.data.contract_index[_highlight]
		var branch: String = selected["branch"]
		if branches.has(branch):
			branch_order.erase(branch)
			branch_order.push_front(branch)
			branches[branch].erase(selected)
			branches[branch].push_front(selected)
	for branch in branch_order:
		section(String(branch).capitalize())
		for plan in branches[branch]:
			_plan_card(plan)


func _select_chapter(number: int) -> void:
	_chapter = number
	_highlight = ""
	_rebuild()


func _plan_card(plan: Dictionary) -> void:
	var order: Sim.Order = sim.orders[plan["id"]]
	var card := UI.panel("Paper" if not order.done else "Card")
	var ink := not order.done
	var box := UI.vbox(5)
	box.add_child(UI.label(plan["title"], "InkTitle" if ink else "Title", 24, true))
	box.add_child(UI.label(plan.get("effect", plan["blurb"]), "Ink" if ink else "", 17, true))
	for prior: Dictionary in sim.data.contracts:
		if prior["type"] != "research":
			continue
		for flag in prior.get("grants", []):
			if plan["requires"].has(flag):
				var link := UI.button("From “%s”" % prior["title"], "PaperButton" if ink else "Flat", "", UI.SMALL_TAP)
				link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				link.pressed.connect(game.open_panel.bind("engineering", prior["id"]))
				box.add_child(link)
				break
	if order.done:
		box.add_child(UI.label("Proven in the valley", "MutedLabel", 16, true))
	else:
		var materials := HFlowContainer.new()
		materials.add_theme_constant_override("h_separation", 6)
		materials.add_theme_constant_override("v_separation", 4)
		_materials[order.id] = {}
		for item in plan["needs"]:
			var trace := UI.button("%d %s" % [plan["needs"][item], Advisor.item_name(sim, item)], "PaperButton", "locate", UI.SMALL_TAP)
			trace.pressed.connect(game.open_panel.bind("supply", item))
			materials.add_child(trace)
			_materials[order.id][item] = trace
		box.add_child(materials)
		if order.active:
			var progress := UI.label("", "Ink", 16, true)
			box.add_child(progress)
			_statuses[plan["id"]] = progress
		elif order.unlocked and sim.count_facilities("drawing_office") > 0:
			var make := UI.button("", "Primary", "", UI.SMALL_TAP)
			make.pressed.connect(_begin.bind(plan["id"]))
			box.add_child(make)
			_starts[plan["id"]] = make
		elif not order.unlocked:
			var requirements := []
			for flag: String in plan.get("requires", []):
				if not sim.flags.has(flag):
					var name := _prerequisite(flag)
					if name != "":
						requirements.append(name)
			if not requirements.is_empty():
				box.add_child(UI.label("Requires " + ", ".join(requirements) + ".", "InkMuted", 16, true))
	for next: Dictionary in sim.data.contracts:
		if next["type"] != "research":
			continue
		for flag in plan.get("grants", []):
			if next["requires"].has(flag):
				var link := UI.button("Leads to “%s”" % next["title"], "PaperButton" if ink else "Flat", "", UI.SMALL_TAP)
				link.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				link.pressed.connect(game.open_panel.bind("engineering", next["id"]))
				box.add_child(link)
				break
	card.add_child(box)
	add_child(card)


func _prerequisite(flag: String) -> String:
	var id := flag.trim_prefix("c:")
	if sim.data.contract_index.has(id):
		return sim.data.contract_index[id]["title"]
	for other: Dictionary in sim.data.contracts:
		if other.get("grants", []).has(flag):
			return other["title"]
	for goal: Dictionary in sim.data.goals:
		if flag == "g:" + String(goal["id"]) or goal.get("grants", []).has(flag):
			return goal["title"]
	return ""


func _begin(id: String) -> void:
	game.command_feedback(sim.cmd_set_order(id, true), "stamp")
	refresh()


func update() -> void:
	for id in _starts:
		var button: Button = _starts[id]
		var cost := int(sim.data.contract_index[id].get("cost", 0))
		button.disabled = _current != "" or sim.money < cost
		if _current != "":
			button.text = "Drawing office busy"
		elif sim.money < cost:
			button.text = "Need %s more" % UI.money(cost - sim.money)
		else:
			button.text = "Build prototype" + (" · " + UI.money(cost) if cost else "")
	for id in _statuses:
		var site: Sim.Site = sim.sites.get(sim.orders[id].site)
		if site == null:
			continue
		for item in site.needs:
			_materials[id][item].text = "%d/%d %s" % [site.delivered.get(item, 0), site.needs[item], Advisor.item_name(sim, item)]
		if Advisor.site_missing(sim, site).is_empty():
			_statuses[id].text = "Testing prototype · %d%%" % roundi(100.0 * site.labor_done / maxf(site.labor, 1))
		else:
			_statuses[id].text = "Collecting parts · tap a part to trace it."
