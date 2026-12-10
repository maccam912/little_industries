extends "res://scripts/ui/panel_base.gd"
## The chapter, a map of the valley and the road so far.

const Minimap = preload("res://scripts/ui/minimap.gd")

var _stats: Label


func signature() -> String:
	return "%d%d" % [sim.goal_index, int(sim.chapter_done)]


func build() -> void:
	var chapter := UI.panel("Paper")
	var box := UI.vbox(4)
	box.add_child(UI.label("Chapter one", "InkMuted", 15))
	box.add_child(UI.label("The Timber Settlement", "InkTitle", 30))
	box.add_child(UI.label("The railway stops at the river. Turn the spruce forest into a working depot, grow Riverbend and build the bridge that carries the line onward.", "Ink", 17, true))
	chapter.add_child(box)
	add_child(chapter)
	var map := Minimap.new(game)
	map.custom_minimum_size = Vector2(0, 260)
	add_child(map)
	add_child(UI.label("Tap the map to look there.", "MutedLabel", 15))
	_stats = UI.label("", "", 17, true)
	add_child(_stats)
	section("Goals")
	for index in sim.data.goals.size():
		var goal: Dictionary = sim.data.goals[index]
		var row := UI.hbox(10)
		var done := index < sim.goal_index
		var current := index == sim.goal_index
		if done:
			row.add_child(UI.icon_image("check", 24, UI.SAGE))
		elif current:
			row.add_child(UI.icon_image("goal", 24, UI.BRASS))
		else:
			row.add_child(UI.icon_image("lock", 22, Color("#5F7670")))
		var title := UI.label(goal["title"], "Strong" if current else "", 17, true)
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if done:
			title.add_theme_color_override("font_color", UI.MUTED)
		elif not current:
			title.add_theme_color_override("font_color", Color("#7C918A"))
		row.add_child(title)
		add_child(row)
	var next := UI.panel("Card")
	var next_box := UI.vbox(2)
	next_box.add_child(UI.label("Next: The Iron Hills", "Title", 21))
	next_box.add_child(UI.label("Once the bridge opens, the line runs on to coal, iron and brick. That chapter is still being surveyed.", "MutedLabel", 16, true))
	next.add_child(next_box)
	add_child(next)


func update() -> void:
	var minutes := int(sim.time / 60.0)
	var sent := 0
	for item in sim.delivered_total:
		sent += sim.delivered_total[item]
	_stats.text = "Day %d · %d h %02d min played · %s earned · %d goods sent by rail" % [sim.day, minutes / 60, minutes % 60, UI.money(sim.earned_total), sent]
