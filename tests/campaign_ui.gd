extends SceneTree
## Exercise late-game controls and sheet widths in both supported orientations.
## An optional output directory captures the same fixtures with a windowed renderer.

const Sim = preload("res://scripts/sim/sim.gd")
const GameScreen = preload("res://scripts/game/game_screen.gd")
var failed := false
var capture := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not OS.get_cmdline_user_args().is_empty():
		capture = OS.get_cmdline_user_args()[0]
		DirAccess.make_dir_recursive_absolute(capture)
	for viewport_size in [Vector2i(540, 960), Vector2i(960, 540)]:
		root.content_scale_size = viewport_size
		root.size = viewport_size
		await _exercise(viewport_size)
	if not failed:
		print("Campaign UI checks passed in portrait and landscape.")
	quit(int(failed))


func _exercise(viewport_size: Vector2i) -> void:
	var sim := Sim.new()
	sim.new_game()
	var game := GameScreen.new()
	root.add_child(game)
	game.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	game.start(sim)
	game.set_process(false)
	var orientation := "portrait" if viewport_size.y > viewport_size.x else "landscape"
	sim.money = 80000
	sim.chapter_done = true
	sim.bridge_stage = 4
	sim.flags["chapter1"] = true
	sim.flags["siding"] = true
	for i in sim.data.goals.size():
		if sim.data.goals[i]["id"] == "p_mine_camp":
			sim.goal_index = i
			break
	sim._refresh_unlocks()
	var office := sim._add_facility("drawing_office", Vector2i(32, 19), 0)
	office.built = true
	game.inspect_facility(office.id, true)
	_press(game._sheet_content, "View engineering plans")
	_expect(game.panel_name == "engineering", "The drawing office opens engineering.")
	await _check_sheet(game, orientation + "-plans")
	_press(game._sheet_content, "Build prototype", true)
	_expect(not sim.sites.is_empty(), "A drawing-office prototype enters the logistics queue.")
	game.open_panel("orders", "p_mine_camp")
	await _check_sheet(game, orientation + "-project")
	_press(game._sheet_content, "Bricks")
	_expect(game.panel_name == "supply" and game.panel_arg == "bricks", "Project requirements trace to their real supplier.")
	game._sheet_content._set_reserve(1)
	_expect(sim.export_reserve.get("bricks") == 1, "A reserve set in the trace applies to standing freight.")
	game._previous_panel()
	_expect(game.panel_name == "orders", "Back returns to the highlighted order.")
	game.open_panel("orders", "s_logs")
	_press(game._sheet_content, "Load first")
	_expect(sim.priority_order == "s_logs", "An active standing order can claim wagon space first.")
	_press(game._sheet_content, "Release priority")
	_expect(sim.priority_order == "", "The dispatcher can release wagon space.")
	for chapter in range(2, 5):
		sim.flags["chapter%d" % chapter] = true
	sim.flags["engine"] = true
	sim.goal_index = sim.data.goals.size() - 1
	sim._refresh_unlocks()
	var charters := ["x_mail_service", "x_mineral_service"]
	_expect(game._goal_order(charters) == "x_mail_seats", "Show me finds the first available charter link.")
	sim.cmd_set_order("x_mineral_running", true)
	_expect(game._goal_order(charters) == "x_mineral_running", "Show me respects the active charter branch.")
	sim.flags["first_current"] = true
	var mill := sim._add_facility("sawmill", Vector2i(26, 28), 0)
	mill.built = true
	game.inspect_facility(mill.id)
	_press(game._sheet_content, "Fit a motor")
	_expect(mill.site != 0, "A motor order creates a retrofit at the existing sawmill.")
	sim._complete_site(sim.sites[mill.site])
	game._sheet_content.refresh()
	_press(game._sheet_content, "Remove motor")
	_expect(not mill.motorized and mill.outbuf.get("motors") == 1, "A removed motor is available for its next workshop.")
	game.open_panel("build")
	await _check_sheet(game, orientation + "-works")
	game.open_panel("stock")
	await _check_sheet(game, orientation + "-stock")
	await _trace_cargo(game, sim, orientation)
	game.open_panel("supply", "wheelsets")
	await _check_sheet(game, orientation + "-wheelsets")
	sim.pending_trial = true
	game._refresh_hud()
	_expect(game._goal_show.text == "Ride along", "The trial is reachable from the goal card.")
	game._show_goal()
	_expect(game.world.following_train and not game.world.following_branch, "The acceptance run tracks the new engine.")
	sim.pending_trial = false
	await game._show_chapter_complete(5)
	await create_timer(0.27).timeout
	var recap: Control = game._modal.find_children("*", "PanelContainer", true, false)[0]
	_expect(game.get_rect().encloses(recap.get_global_rect()), "The completion card fits " + orientation + ".")
	if capture != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join(orientation + "-finale.png"))
	_press(game._modal, "Visit the locomotive shed")
	await _check_sheet(game, orientation + "-railway")
	_press(game._sheet_content, "Orchard service")
	_expect(sim.route_mode == "orchard", "The branch dispatcher accepts an orchard consist.")
	game._sheet_content._engine_name.text = "River Star"
	_press(game._sheet_content, "Put engine into service")
	_expect(sim.locomotive_name == "River Star" and sim.locomotive_commissioned, "The first locomotive is named and commissioned.")
	_press(game._sheet_content, "Ride with the engine")
	_expect(game.panel_name == "" and game.world.following_train, "Ride closes the sheet and follows the locomotive.")
	game.world.stop_follow_train()
	sim._check_goals()
	game.open_panel("valley")
	await _check_sheet(game, orientation + "-valley")
	game.audio.silence()
	game.queue_free()
	await create_timer(0.4).timeout


func _trace_cargo(game: Control, sim: Sim, orientation: String) -> void:
	var works := sim._add_facility("stoneyard", Vector2i(39, 28), 0)
	works.built = true
	works.enabled = ["concrete", "blocks"]
	works.recipe = "concrete"
	works.status = Sim.Status.WAIT_INPUT
	works.wait_item = "coal"
	sim.branch_leg = 2
	sim.branch_cargo["coal"] = 3
	sim.siding_stock["coal"] = 5
	sim._compute_demand()
	game.open_panel("supply", "concrete")
	var panel: Control = game._sheet_content
	var status: Label = panel._workshops.keys()[0]
	_expect(status.text.contains("Waiting for coal") and status.text.contains("3 aboard") and status.text.contains("5 at the Iron Hills siding"), "A missing ingredient distinguishes siding stock from the branch load.")
	await _check_sheet(game, orientation + "-concrete")
	panel._locate.pressed.emit()
	_expect(game.world.following_train and game.world.following_branch, "Locate follows the branch service carrying the ingredient.")
	game.world.stop_follow_train()
	game.open_panel("supply", "concrete")
	panel = game._sheet_content
	status = panel._workshops.keys()[0]
	var worker: Sim.Worker = sim.workers[0]
	worker.carry_item = "coal"
	worker.carry_qty = 2
	worker.job = {"kind": "haul", "phase": 1, "item": "coal", "qty": 2, "src": ["store", 0], "dst": ["in", works.id]}
	panel.update()
	_expect(status.text.contains("2 being carried to this bench") and panel._target["kind"] == "worker", "The bench delivery takes precedence over an unassigned train load.")
	panel._locate.pressed.emit()
	_expect(game.world.focus.is_equal_approx(worker.pos), "Locate frames the actual carrier.")
	worker.job = {}
	worker.carry_qty = 0
	worker.carry_item = ""
	sim.branch_cargo.clear()
	game.open_panel("supply", "concrete")
	panel = game._sheet_content
	_expect(panel._target["kind"] == "siding" and panel._target["tile"] == sim.regional_site(2), "An unloaded siding stockpile has its own location.")
	var quarry := sim._add_facility("quarry", Vector2i(33, 25), 0)
	quarry.built = true
	quarry.outbuf["stone"] = 1
	works.wait_item = "stone"
	worker.job = {"kind": "haul", "phase": 0, "item": "stone", "qty": 1, "src": ["out", quarry.id], "dst": ["in", works.id]}
	panel.update()
	_expect(panel._target["kind"] == "yard" and panel._workshops.keys()[0].text.contains("1 assigned for pickup"), "A reserved pickup directs the player to the actual output pile.")
	worker.job = {}
	works.wait_item = "coal"
	sim.siding_stock.clear()
	sim.stock["coal"] = 2
	panel.update()
	_expect(panel._target["kind"] == "store" and panel._target["tile"] == sim.access_pos(sim.store()), "Warehouse stock can be located at its real store.")
	sim.stock["coal"] = 0
	sim.orders["s_logs"].staged = 2
	var platform: Dictionary = panel._cargo("logs")["location"]
	_expect(platform.get("kind") == "platform" and platform.get("tile") == sim.stage_pos("s_logs"), "A staged load points to that order's platform slot.")
	sim.orders["s_logs"].staged = 0
	works.recipe = "blocks"
	works.status = Sim.Status.WORKING
	game.open_panel("supply", "concrete")
	panel = game._sheet_content
	status = panel._workshops.keys()[0]
	_expect(status.text.contains(sim.data.recipes["blocks"]["name"]) and not status.text.contains("Waiting"), "The traced product reports another recipe actually running.")


func _press(node: Node, label: String, prefix: bool = false) -> void:
	for button: Node in node.find_children("*", "Button", true, false):
		if button is Button and (button.text.begins_with(label) if prefix else button.text == label):
			if not button.disabled:
				button.pressed.emit()
				return
	_expect(false, "Missing enabled control: " + label)


func _check_sheet(game: Control, label: String) -> void:
	await create_timer(0.22).timeout
	var available: float = game._sheet_body.size.x
	var minimum: float = game._sheet_content.get_combined_minimum_size().x
	_expect(minimum <= available + 1, "%s needs %.0f pixels in a %.0f-pixel sheet." % [label, minimum, available])
	_expect(game._sheet.get_rect().end.x <= game.size.x + 1, "%s must fit viewport %s, got %s." % [label, game.size, game._sheet.get_rect()])
	if capture != "" and DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture.path_join(label + ".png"))


func _expect(ok: bool, why: String) -> void:
	if not ok:
		failed = true
		push_error(why)
