extends SceneTree
## Drives the real main scene headless: title, new game, building, view turns, panels,
## saving, settings, continuing and replacing a depot.

const MAIN := "res://scenes/main.tscn"
const Sim = preload("res://scripts/sim/sim.gd")

var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var data := root.get_node("LocalData")
	var sandbox := OS.get_temp_dir().path_join("little-industries-smoke-%d" % OS.get_process_id())
	if DirAccess.make_dir_absolute(sandbox) != OK:
		push_error("Could not create the smoke test data directory.")
		quit(1)
		return
	data.directory = sandbox
	data.load_settings()
	if not await _open_title():
		_cleanup(sandbox)
		quit(1)
		return

	_expect(_button("Continue").disabled, "Continue is unavailable on first launch.")
	_expect(_visible("GameScreen") and _game().attract, "The valley plays behind the title.")
	_check_work_audio(_game())
	_press("NewGame")
	var game := _game()
	_expect(not game.attract and game._modal != null, "New Game opens the depot with the chapter introduction.")
	var saved: Dictionary = data.load_depot()
	_expect(saved.get("view", -1) == 0 and saved.get("sim", {}).get("version", 0) == 2, "New Game immediately creates a save.")
	_expect(game.sim.time == 0.0, "The depot waits while the introduction is open.")
	game._close_modal()
	await _frames(12)
	_expect(game.sim.time > 0.0, "Time runs once the introduction is closed.")
	await _controls(game)

	var money: int = game.sim.money
	game.open_panel("build")
	_expect(game._sheet.visible and game.panel_name == "build", "Build opens its panel.")
	game.begin_place("forestry")
	_expect(game.placing == "forestry" and not game._place_confirm.disabled, "Placement starts on a valid spot.")
	var tile: Vector2i = game._ghost_origin()
	var trees: int = game.sim.trees_in_reach("forestry", tile)
	game.sim.tree_growth[tile.y * Sim.W + tile.x] = 1.0
	_expect(trees > 0 and game.sim.trees_in_reach("forestry", tile) == trees, "The camp preview excludes the trees cleared for its yard.")
	game._confirm_place()
	_expect(_count(game.sim, "forestry") == 1, "Confirming places a Forestry camp.")
	_expect(game.sim.money == money - 110, "Placing a building pays its cost.")
	_expect(game._goal_show.text == "Visit site", "The ticket follows construction progress.")
	var camp := _first(game.sim, "forestry")
	game._show_goal()
	_expect(game.panel_name == "facility" and game.panel_arg == camp, "Show me visits the existing construction site instead of suggesting another camp.")
	game.inspect_facility(camp)
	_expect(game.panel_name == "facility" and game._sheet_content.title() == "Forestry camp", "Inspecting a building opens its panel.")
	game.close_panel()
	game.world.look_at_tile(game.sim.facility_center(game.sim.facilities[game.sim.warehouse_id]), 1.0)
	await _frames(2)
	var store_point: Vector2 = game.world.tile_to_screen(game.sim.facility_center(game.sim.facilities[game.sim.warehouse_id]), 0.4)
	await _click(store_point)
	_expect(game.panel_name == "facility" and game.panel_arg == game.sim.warehouse_id, "Clicking a building opens its panel.")
	game.close_panel()
	var focus_before: Vector2 = game.world.focus
	await _drag(store_point, store_point + Vector2(140, 60))
	_expect(game.world.focus.distance_to(focus_before) > 1.0 and game.panel_name == "", "Dragging moves the map without selecting anything.")
	store_point = game.world.tile_to_screen(game.sim.facility_center(game.sim.facilities[game.sim.warehouse_id]), 0.4)
	await _touch(store_point)
	_expect(game.panel_name == "facility", "Tapping a building with a finger opens its panel.")
	for panel in ["production", "orders", "stock", "valley", "workers", "bridge"]:
		game.open_panel(panel)
		await _frames(2)
		_expect(game._sheet.visible and game.panel_name == panel, "The %s panel opens." % panel)
	game.close_panel()
	game.set_speed(3)
	await _frames(20)
	_expect(game.speed_index == 3, "The speed buttons change the pace.")
	game.set_speed(1)
	game._rotate(-1)
	_expect(game.world.view == 3, "Turning left wraps through the four views.")

	game.menu_requested.emit()
	_expect(_visible("PauseScreen") and game.suspended, "The menu pauses the depot.")
	var paused_at: float = game.sim.time
	await _frames(10)
	_expect(game.sim.time == paused_at, "No time passes while the menu is open.")
	_press("SaveGame")
	_expect(_label("MenuStatus").text == "Depot saved.", "Save Game reports success.")
	saved = data.load_depot()
	_expect(saved.get("view", -1) == 3, "Save Game stores the current view.")

	_press("PauseSettings")
	_expect(_visible("SettingsScreen"), "Settings opens from the depot menu.")
	var volume := current_scene.get_node("%Volume") as HSlider
	volume.value = 37
	_press("ApplySettings")
	_expect(_visible("PauseScreen"), "Apply returns to the depot menu.")
	_expect(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.37), "Settings changes master audio.")
	_press("Resume")
	_expect(not game.suspended, "Resume restarts the depot.")
	game._rotate(-1)
	game.menu_requested.emit()
	_press("ReturnToTitle")
	_expect(_visible("TitleScreen"), "Save & Return to Title opens the title screen.")

	data.master_volume = 1.0
	data.load_settings()
	if await _open_title():
		_expect(not _button("Continue").disabled, "Continue is available after reopening the scene.")
		_press("Continue")
		game = _game()
		_expect(game.world.view == 2, "Continue restores the saved view.")
		_expect(_count(game.sim, "forestry") == 1, "Continue restores the depot's buildings.")
		game.menu_requested.emit()
		_press("ReturnToTitle")
		_press("TitleSettings")
		var reopened_volume := current_scene.get_node("%Volume") as HSlider
		_expect(reopened_volume.value == 37, "Settings restores the saved value.")
		reopened_volume.value = 12
		_press("CancelSettings")
		_expect(is_equal_approx(data.master_volume, 0.37), "Cancel discards unapplied settings.")
		_press("NewGame")
		_expect(_visible("ConfirmScreen"), "New Game prompts before replacing a save.")
		_press("CancelReplace")
		_expect(data.load_depot().get("view", -1) == 2, "Keeping the depot preserves its save.")
		_press("NewGame")
		_press("ReplaceDepot")
		saved = data.load_depot()
		_expect(saved.get("view", -1) == 0 and saved["sim"]["facilities"].size() == 1, "Replacing the depot starts afresh.")
		_expect(is_equal_approx(data.master_volume, 0.37), "New Game preserves settings.")

	var unsupported := ConfigFile.new()
	unsupported.set_value("depot", "version", 1)
	unsupported.set_value("depot", "view", 0)
	_expect(unsupported.save(sandbox.path_join("depot.cfg")) == OK, "Test writes an old save.")
	if await _open_title():
		_expect(_button("Continue").disabled, "Unsupported saves cannot be continued.")
		_expect(not _label("TitleStatus").text.is_empty(), "The title explains why Continue is unavailable.")

	_cleanup(sandbox)
	# Let the audio thread release the ambience before the engine shuts down.
	current_scene.queue_free()
	await create_timer(0.8).timeout
	if _failures == 0:
		print("Smoke checks passed: title, new game, building, panels, views, menu, save, restore and settings.")
	quit(1 if _failures else 0)


func _controls(game: Control) -> void:
	var ticket_height: float = game._goal_card.size.y
	await _touch(game._goal_fold.get_global_rect().get_center())
	await _frames(4)
	_expect(game._goal_card.size.y < ticket_height and game._goal_show.visible, "Folding the ticket leaves Show me available.")
	await _touch(game._goal_fold.get_global_rect().get_center())
	await _touch(game._goal_show.get_global_rect().get_center())
	await _frames(5)
	_expect(game.panel_name == "build", "Show me opens the first building plan.")
	var focus: Vector2 = game.world.focus
	game._sheet_body.scroll_vertical = 120
	var scroll: int = game._sheet_body.scroll_vertical
	game.begin_place("forestry")
	var spot: Vector2i = game._ghost_origin()
	for turn in 4:
		game._rotate(1)
		_expect(game._ghost_origin() == spot, "Turning the view keeps the selected building site.")
	game.handle_back()
	await _frames(4)
	_expect(game.panel_name == "build" and game.world.focus.is_equal_approx(focus), "Cancel returns to the catalogue and the original view.")
	_expect(scroll > 0 and game._sheet_body.scroll_vertical == scroll, "Cancel restores the catalogue scroll position.")
	game.close_panel()
	game.set_speed(3)
	var pause: Button = game._speed_buttons[0]
	await _touch(pause.get_global_rect().get_center())
	_expect(game.speed_index == 0, "Pause stops the clock.")
	await _touch(pause.get_global_rect().get_center())
	_expect(game.speed_index == 3, "A second tap restores 5×.")
	game.set_speed(1)
	game.open_panel("workers")
	await create_timer(0.25).timeout
	var worker: Sim.Worker = game.sim.workers[0]
	var follow: Button = game._sheet_content._rows[worker.id].button
	await _touch(follow.get_global_rect().get_center())
	_expect(game.world.following_worker == worker.id and not game._sheet.visible, "Tap a worker to follow them.")
	game.world.pan(Vector2(0, 12))
	_expect(game.world.following_worker == 0, "Dragging stops worker tracking.")
	game._home()
	game.menu_requested.emit()
	_press("Watch")
	_expect(game.watching and not game._hud.visible and not game.world.annotations.visible, "Watch the valley hides the HUD and status bubbles.")
	await _touch(game.size * 0.5)
	_expect(not game.watching and game._hud.visible and game.world.annotations.visible and game.panel_name == "", "One tap brings back the controls without opening a building.")


func _open_title() -> bool:
	var error := change_scene_to_file(MAIN)
	_expect(error == OK, "The main scene loads.")
	if error == OK:
		await scene_changed
	return error == OK


func _game() -> Control:
	return current_scene.get_node("%GameScreen")


func _check_work_audio(game: Control) -> void:
	# This title-screen depot is replaced immediately after the check.
	var workshop: Sim.Facility = game.sim._add_facility("workshop", Vector2i(31, 31), 0)
	workshop.built = true
	workshop.status = Sim.Status.WORKING
	var tile: Vector2 = game.sim.facility_center(workshop)
	game.world.look_at_tile(tile + Vector2(14, -14), 1.0)
	game.audio.on_event({"type": "work", "kind": "workshop", "facility": workshop.id, "pos": tile})
	var voice: AudioStreamPlayer2D = game.audio._pool[0]
	_expect(voice.playing, "A working facility beyond the screen edge can still be heard.")
	var far_db := voice.volume_db
	game.world.look_at_tile(tile, 1.0)
	game.audio._process(1.0)
	var near_db := voice.volume_db
	_expect(near_db > far_db + 12.0 and voice.position.is_equal_approx(game.world.tile_to_screen(tile)), "A playing cue follows its source and gets louder as the camera approaches.")
	game.world.look_at_tile(tile, 2.3)
	game.audio._process(1.0)
	_expect(voice.volume_db > near_db, "Zooming in further raises the level of a playing machine.")
	var close_db := voice.volume_db
	game.world.look_at_tile(tile + Vector2(14, -14), 1.0)
	game.audio._process(0.05)
	_expect(voice.volume_db < close_db and voice.volume_db > far_db, "A quick pan fades a machine through intermediate levels.")
	workshop.status = Sim.Status.WAIT_INPUT
	game.audio._process(1.0)
	_expect(not voice.playing, "A machine waiting for supplies fades to silence.")


func _count(sim: RefCounted, type: String) -> int:
	return sim.count_facilities(type) + sim.facilities.values().filter(func(f): return f.type == type and not f.built).size()


func _first(sim: RefCounted, type: String) -> int:
	for facility in sim.facilities.values():
		if facility.type == type:
			return facility.id
	return 0


func _click(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pressed
		event.position = point
		event.global_position = point
		root.push_input(event, true)
		await process_frame


func _drag(from: Vector2, to: Vector2) -> void:
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = from
	root.push_input(down, true)
	var last := from
	for step in range(1, 9):
		var motion := InputEventMouseMotion.new()
		motion.position = from.lerp(to, step / 8.0)
		motion.relative = motion.position - last
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		last = motion.position
		root.push_input(motion, true)
		await process_frame
	var up := down.duplicate()
	up.pressed = false
	up.position = to
	root.push_input(up, true)
	await process_frame


func _touch(point: Vector2) -> void:
	for pressed in [true, false]:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.pressed = pressed
		event.position = point
		root.push_input(event, true)
		await process_frame


func _frames(count: int) -> void:
	for i in count:
		await process_frame


func _cleanup(sandbox: String) -> void:
	for filename in DirAccess.get_files_at(sandbox):
		DirAccess.remove_absolute(sandbox.path_join(filename))
	DirAccess.remove_absolute(sandbox)


func _press(name: String) -> void:
	_button(name).pressed.emit()


func _button(name: String) -> Button:
	return current_scene.get_node("%" + name) as Button


func _label(name: String) -> Label:
	return current_scene.get_node("%" + name) as Label


func _visible(name: String) -> bool:
	return current_scene.get_node("%" + name).is_visible_in_tree()


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failures += 1
		push_error(message)
