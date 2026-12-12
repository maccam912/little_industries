extends SceneTree
## Exercise depot filters, workshop shortcuts and the single-depot history in both layouts.

const Sim = preload("res://scripts/sim/sim.gd")
const Game = preload("res://scripts/game/game_screen.gd")
const Production = preload("res://scripts/ui/production_panel.gd")
const Stock = preload("res://scripts/ui/stock_panel.gd")
var failed := false


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	for viewport_size in [Vector2i(540, 960), Vector2i(960, 540)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		var sim := Sim.new()
		sim.new_game()
		sim.flags.merge({"sawmill": true, "firewood": true, "chapter1": true})
		var game := Game.new()
		root.add_child(game)
		game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		game.start(sim)
		game.set_process(false)
		await _workshop(game, sim)
		await _stock(game, sim)
		game.audio.silence()
		game.queue_free()
		await create_timer(0.3).timeout
	if not failed:
		print("Workshop checks passed in portrait and landscape.")
	quit(int(failed))


func _workshop(game: Game, sim: Sim) -> void:
	var mill := sim._add_facility("sawmill", Vector2i(26, 28), 0)
	mill.built = true
	mill.enabled = ["boards", "firewood"]
	mill.recipe = "boards"
	mill.status = Sim.Status.WAIT_INPUT
	mill.wait_item = "logs"
	mill.input_wait_for = 10.0
	sim.cmd_set_staff(mill.id, 1)
	var idle := sim._add_facility("sawmill", Vector2i(33, 27), 1)
	idle.built = true
	sim.cmd_set_paused(idle.id, true)
	game.open_panel("production")
	var list: Production = game._sheet_content
	_choose(list._choose, Production.Filter.STALLED)
	_expect(list._rows[mill.id].button.visible and not list._rows[idle.id].button.visible, "Held up shows the stalled mill, excluding the paused one.")
	await create_timer(0.22).timeout
	await _click(list._rows[mill.id].button)
	var panel: Control = game._sheet_content
	_expect(game.panel_arg == mill.id and panel._trace.text == "Trace logs", "The inspector traces the missing input.")
	await _fits(game)
	await _click(panel._trace)
	_expect(game.panel_name == "supply" and game.panel_arg == "logs", "A missing ingredient leads to its supply chain.")
	game._previous_panel()
	game._previous_panel()
	_expect(game.panel_name == "production" and game._sheet_content._filter == Production.Filter.STALLED, "Back restores the production filter.")
	mill.status = Sim.Status.WORKING
	mill.progress = 0.4
	mill.made[0] = 5
	mill.produced = 5
	mill.made_items = {"boards": 2, "firewood": 3}
	mill.contributions = {"x_cottage1": {"boards": 2}}
	game.inspect_facility(mill.id)
	panel = game._sheet_content
	_expect(is_equal_approx(panel._batch.value, mill.progress) and panel._output.text.contains("5 units"), "A live batch and mixed output history are separate.")
	panel._jobs_toggle.button_pressed = true
	_expect(panel._jobs_list.visible and panel._jobs_list.text.contains("2 boards"), "The works register can show this mill's own deliveries.")
	panel._recipe_buttons["firewood"].button_pressed = false
	panel.refresh()
	_expect(not mill.enabled.has("firewood") and not panel._recipe_buttons["firewood"].button_pressed, "A switched-off recipe stays off.")
	panel._staff_more.pressed.emit()
	_expect(panel._staff_value.text == "2/2" and panel._staff_note.text.contains("Automated mill"), "The inspector shows staffing immediately and previews a larger crew.")
	panel._demolish.pressed.emit()
	await _fits(game)
	panel._keep.pressed.emit()
	_expect(not panel._demolish_armed and sim.facilities.has(mill.id), "Keeping a building cancels demolition.")
	var camp := sim._add_facility("forestry", Vector2i(35, 30), 0)
	var site := sim._add_site("build", sim.access_pos(camp), {}, 8.0)
	camp.site = site.id
	site.ref = camp.id
	site.labor_done = 4.0
	game._refresh_hud()
	_expect(game._goal_progress.text == "50%", "The ticket shows the builders' progress once materials are ready.")
	game.inspect_facility(camp.id)
	_expect(is_equal_approx(game._sheet_content._labour.value, 0.5), "A build without materials still shows labour progress.")
	game.close_panel()
	mill.status = Sim.Status.WAIT_INPUT
	sim.stock["logs"] = 0
	game.world._sync_facilities()
	game.world._tap(game.world._bubbles[mill.id].global_position)
	_expect(game.panel_arg == mill.id, "Tapping a shortage bubble goes to its own mill.")
	for button in game._sheet_content.find_children("*", "Button", true, false):
		if button.text == "Visit Forestry camp":
			button.pressed.emit()
			break
	_expect(game.panel_arg == camp.id, "The mill points to the camp supplying its logs.")
	game._previous_panel()
	_expect(game.panel_arg == mill.id and game.world.focus == sim.facility_center(mill), "Back from the camp refocuses the mill.")
	sim.money = 2000
	_expect(sim.cmd_upgrade(mill.id), "The mill can start an upgrade.")
	game.inspect_facility(mill.id)
	for button in game._sheet_content.find_children("*", "Button", true, false):
		if button.text == "Wooden gears":
			button.pressed.emit()
			break
	_expect(game.panel_name == "supply" and game.panel_arg == "gears", "Upgrade materials lead to their supply chain.")
	game.close_panel()
	var workshop := sim._add_facility("workshop", Vector2i(31, 34), 0)
	var yard := sim._add_site("build", sim.access_pos(workshop), {"boards": 14}, 10.0)
	workshop.site = yard.id
	yard.ref = workshop.id
	yard.delivered["boards"] = 3
	sim.goal_index = sim.data.goals.find_custom(func(goal): return goal.id == "crates")
	game._refresh_hud()
	_expect(game._goal_progress.text == "3/14" and game._goal_hint.text.contains("11 boards"), "The workshop ticket counts boards during construction and crates after it opens.")
	workshop.built = true
	workshop.site = 0
	sim.sites.erase(yard.id)
	game._refresh_hud()
	_expect(game._goal_progress.text == "0/5" and game._goal_title.text.contains("crates"), "Production counts start when the shop opens.")


func _stock(game: Game, sim: Sim) -> void:
	sim.stock["boards"] = sim.store_capacity()
	sim.cmd_set_reserve("boards", 2)
	sim._compute_demand()
	game.open_panel("stock")
	var panel: Stock = game._sheet_content
	var menus := panel.find_children("*", "OptionButton", true, false)
	_choose(menus[0], Stock.Filter.SHORT)
	_expect(panel._rows.logs.card.visible and not panel._rows.boards.card.visible, "Shortages include earlier chapters and exclude stocked goods.")
	_choose(menus[1], 0)
	var target: int = sim.targets.logs
	await _fits(game)
	await _click(panel._rows.logs.more)
	_expect(sim.targets.logs == target + 1 and panel._rows.logs.needed.text == "Need %d" % sim.target_shortfall("logs"), "Step one adjusts the live target by a single unit.")
	_choose(menus[0], Stock.Filter.RESERVED)
	_expect(panel._rows.boards.card.visible and not panel._rows.logs.card.visible, "Freight reserves find the right goods.")
	await _fits(game)
	game.open_panel("supply", "boards")
	game._previous_panel()
	panel = game._sheet_content
	_expect(panel._step_size == 1 and panel._filter == Stock.Filter.RESERVED, "Tracing goods keeps the stock filter and target step.")
	sim.cmd_set_reserve("boards", 0)
	panel.refresh()
	_expect(panel._empty.visible, "No remaining reserves produces an explanation.")


func _choose(menu: OptionButton, index: int) -> void:
	menu.select(index)
	menu.item_selected.emit(index)


func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		root.push_input(event, true)
		await process_frame


func _fits(game: Game) -> void:
	for i in 4:
		await process_frame
	_expect(game._sheet_content.get_combined_minimum_size().x <= game._sheet_body.size.x + 1,
		"%s fits the sheet at %s." % [game.panel_name, root.size])


func _expect(ok: bool, message: String) -> void:
	if not ok:
		failed = true
		push_error(message)
