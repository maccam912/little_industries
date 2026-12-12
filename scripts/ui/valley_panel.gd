extends "res://scripts/ui/panel_base.gd"
## Campaign itinerary and the working valley map.

const Minimap = preload("res://scripts/ui/minimap.gd")

var _stats: Label


func signature() -> String:
	return "%d/%d/%d/%d/%d" % [sim.goal_index, sim.chapter_number(), int(sim.campaign_complete()), int(sim.pending_trial or sim.trial_service), int(sim.flags.has("siding"))]


func build() -> void:
	var number: int = sim.chapter_number()
	var current: Dictionary = sim.data.chapters[number - 1]
	var chapter := UI.panel("Paper")
	var box := UI.vbox(5)
	box.add_child(UI.label("Chapter %d of %d" % [number, sim.data.chapters.size()], "InkMuted", 16))
	box.add_child(UI.label(current["title"], "InkTitle", 30, true))
	box.add_child(UI.label(current["complete_text"] if sim.campaign_complete() else current["blurb"], "Ink", 17, true))
	chapter.add_child(box)
	add_child(chapter)
	if number > 1:
		var research := UI.button("Engineering plans", "", "upgrade")
		research.pressed.connect(game.open_panel.bind("engineering"))
		add_child(research)
	if sim.flags.has("siding"):
		var finished: bool = sim.flags.has("engine")
		var engine := UI.button("Locomotive shed" if finished else "Branch freight", "Primary" if finished else "", "train")
		engine.pressed.connect(game.open_panel.bind("railway"))
		add_child(engine)
	var goal := sim.current_goal()
	if sim.pending_trial or sim.trial_service:
		var ride := UI.button("Ride the acceptance run", "Primary", "train")
		ride.pressed.connect(game._show_goal)
		add_child(ride)
	elif not goal.is_empty():
		section("Current work")
		add_child(UI.label(goal["title"], "Strong", 19, true))
		add_child(UI.label(goal["hint"], "MutedLabel", 16, true))
		if goal.get("focus", "") != "":
			var show := UI.button("Show me", "", "locate", UI.SMALL_TAP)
			show.pressed.connect(game._show_goal)
			add_child(show)
	var map := Minimap.new(game)
	map.custom_minimum_size = Vector2(0, 225)
	add_child(map)
	add_child(UI.label("Tap the map to look there.", "MutedLabel", 15))
	_stats = UI.label("", "MutedLabel", 16, true)
	add_child(_stats)
	section("The railway")
	for entry: Dictionary in sim.data.chapters:
		var n: int = entry["number"]
		var row := UI.hbox(10)
		var done: bool = n < number or sim.campaign_complete()
		var active: bool = n == number and not done
		row.add_child(UI.icon_image("check" if done else ("goal" if active else "lock"), 22, UI.SAGE if done else (UI.BRASS if active else UI.MUTED)))
		row.add_child(UI.label(entry["title"], "Strong" if active else "", 18, true))
		add_child(row)


func update() -> void:
	var real_label := "played since update" if game.partial_play_time else "played"
	var sent := 0
	for item in sim.delivered_total:
		sent += sim.delivered_total[item]
	_stats.text = "Day %d · %s valley time\n%s %s · %s earned · %d goods sent" % [sim.day, UI.duration(sim.time), UI.duration(game.play_seconds), real_label, UI.money(sim.earned_total), sent]
