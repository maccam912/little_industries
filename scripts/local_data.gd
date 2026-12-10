extends Node

const DEPOT_FILE := "depot.cfg"
const SETTINGS_FILE := "settings.cfg"
const SAVE_VERSION := 1

var directory := "user://"
var master_volume := 1.0
var landscape := false


func _ready() -> void:
	load_settings()


func depot_exists() -> bool:
	return FileAccess.file_exists(directory.path_join(DEPOT_FILE))


func load_depot() -> Dictionary:
	var config := ConfigFile.new()
	if config.load(directory.path_join(DEPOT_FILE)) != OK:
		return {}
	if config.get_value("depot", "version", 0) != SAVE_VERSION:
		return {}

	var view: Variant = config.get_value("depot", "view", -1)
	if view is int and view >= 0 and view < 4:
		return {"view": view}
	return {}


func save_depot(view: int) -> Error:
	var config := ConfigFile.new()
	config.set_value("depot", "version", SAVE_VERSION)
	config.set_value("depot", "view", view)
	return _write_config(config, DEPOT_FILE)


func load_settings() -> void:
	master_volume = 1.0
	landscape = false
	var config := ConfigFile.new()
	if config.load(directory.path_join(SETTINGS_FILE)) == OK:
		var volume: Variant = config.get_value("audio", "master_volume", 1.0)
		if (volume is float or volume is int) and is_finite(float(volume)):
			master_volume = clampf(float(volume), 0.0, 1.0)
		landscape = config.get_value("display", "landscape", false) == true
	_apply_settings()


func save_settings(volume: float, use_landscape: bool) -> Error:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", volume)
	config.set_value("display", "landscape", use_landscape)
	var result := _write_config(config, SETTINGS_FILE)
	if result == OK:
		master_volume = volume
		landscape = use_landscape
		_apply_settings()
	return result


func _write_config(config: ConfigFile, filename: String) -> Error:
	var destination := directory.path_join(filename)
	var temporary := destination + ".tmp"
	var result := config.save(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(temporary, destination)
	if result != OK and FileAccess.file_exists(temporary):
		DirAccess.remove_absolute(temporary)
	return result


func _apply_settings() -> void:
	AudioServer.set_bus_mute(0, is_zero_approx(master_volume))
	AudioServer.set_bus_volume_linear(0, maxf(master_volume, 0.001))
	if OS.has_feature("mobile") and DisplayServer.get_name() != "headless":
		if landscape:
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
		else:
			DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
