extends SceneTree

const MAIN := "res://scenes/main.tscn"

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
	_press("NewGame")
	_expect(_visible("DepotScreen"), "New Game opens the depot.")
	_expect(data.load_depot() == {"view": 0}, "New Game immediately creates a save.")
	_press("RotateLeft")
	_expect(_label("ViewLabel").text == "Northwest", "Turning left wraps through the four views.")
	_press("DepotMenu")
	_press("SaveGame")
	_expect(_label("MenuStatus").text == "Depot saved.", "Save Game reports success.")
	_expect(data.load_depot() == {"view": 3}, "Save Game stores the current view.")

	_press("PauseSettings")
	_expect(_visible("SettingsScreen"), "Settings opens from the depot menu.")
	var volume := current_scene.get_node("%Volume") as HSlider
	volume.value = 37
	_press("ApplySettings")
	_expect(_visible("PauseScreen"), "Apply returns to the depot menu.")
	_expect(is_equal_approx(AudioServer.get_bus_volume_linear(0), 0.37), "Settings changes master audio.")
	_press("Resume")
	_press("RotateLeft")
	_press("DepotMenu")
	_press("ReturnToTitle")
	_expect(_visible("TitleScreen"), "Save & Return to Title opens the title screen.")

	data.master_volume = 1.0
	data.load_settings()
	if await _open_title():
		_expect(not _button("Continue").disabled, "Continue is available after reopening the scene.")
		_press("Continue")
		_expect(_label("ViewLabel").text == "Southwest", "Continue restores the saved view.")
		_press("DepotMenu")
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
		_expect(data.load_depot() == {"view": 2}, "Keeping the depot preserves its save.")
		_press("NewGame")
		_press("ReplaceDepot")
		_expect(data.load_depot() == {"view": 0}, "Replacing the depot resets the view.")
		_expect(is_equal_approx(data.master_volume, 0.37), "New Game preserves settings.")

	var unsupported := ConfigFile.new()
	unsupported.set_value("depot", "version", 99)
	unsupported.set_value("depot", "view", 0)
	_expect(unsupported.save(sandbox.path_join("depot.cfg")) == OK, "Test writes an unsupported save.")
	if await _open_title():
		_expect(_button("Continue").disabled, "Unsupported saves cannot be continued.")
		_expect(not _label("TitleStatus").text.is_empty(), "The title explains why Continue is unavailable.")

	_cleanup(sandbox)
	if _failures == 0:
		print("Smoke checks passed: title, depot, rotation, save, restore and settings.")
	quit(1 if _failures else 0)


func _open_title() -> bool:
	var error := change_scene_to_file(MAIN)
	_expect(error == OK, "The main scene loads.")
	if error == OK:
		await scene_changed
	return error == OK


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
