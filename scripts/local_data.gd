extends Node

const DEPOT_FILE := "depot.cfg"
const SETTINGS_FILE := "settings.cfg"
const SAVE_VERSION := 2
const ORIENTATIONS := ["Portrait", "Landscape", "Turn with device"]

var directory := "user://"
var master_volume := 1.0
## 0 portrait, 1 landscape, 2 follow the device.
var orientation := 0


func _ready() -> void:
	load_settings()


func depot_exists() -> bool:
	return FileAccess.file_exists(directory.path_join(DEPOT_FILE))


## The saved depot: {sim, view, focus, zoom}, or an empty dictionary when there is none
## or it cannot be used.
func load_depot() -> Dictionary:
	var config := ConfigFile.new()
	if config.load(directory.path_join(DEPOT_FILE)) != OK:
		return {}
	if config.get_value("depot", "version", 0) != SAVE_VERSION:
		return {}
	var state: Variant = config.get_value("depot", "sim", null)
	var view: Variant = config.get_value("depot", "view", -1)
	if not state is Dictionary or not view is int or view < 0 or view > 3:
		return {}
	var focus: Variant = config.get_value("depot", "focus", Vector2(29, 31))
	var zoom: Variant = config.get_value("depot", "zoom", 1.0)
	return {
		"sim": state,
		"play_seconds": config.get_value("depot", "play_seconds", 0.0),
		"partial_play_time": config.get_value("depot", "partial_play_time", not config.has_section_key("depot", "play_seconds")),
		"view": view,
		"focus": focus if focus is Vector2 else Vector2(29, 31),
		"zoom": float(zoom) if (zoom is float or zoom is int) and is_finite(float(zoom)) else 1.0,
	}


func save_depot(state: Dictionary) -> Error:
	var config := ConfigFile.new()
	config.set_value("depot", "version", SAVE_VERSION)
	config.set_value("depot", "view", int(state.get("view", 0)))
	config.set_value("depot", "focus", state.get("focus", Vector2(29, 31)))
	config.set_value("depot", "zoom", float(state.get("zoom", 1.0)))
	config.set_value("depot", "sim", state["sim"])
	config.set_value("depot", "play_seconds", state.get("play_seconds", 0.0))
	config.set_value("depot", "partial_play_time", state.get("partial_play_time", false))
	return _write_config(config, DEPOT_FILE)


func load_settings() -> void:
	master_volume = 1.0
	orientation = 0
	var config := ConfigFile.new()
	if config.load(directory.path_join(SETTINGS_FILE)) == OK:
		var volume: Variant = config.get_value("audio", "master_volume", 1.0)
		if (volume is float or volume is int) and is_finite(float(volume)):
			master_volume = clampf(float(volume), 0.0, 1.0)
		var legacy := 1 if config.get_value("display", "landscape", false) == true else 0
		var saved: Variant = config.get_value("display", "orientation", legacy)
		orientation = clampi(saved, 0, ORIENTATIONS.size() - 1) if saved is int else 0
	_apply_settings()


func save_settings(volume: float, new_orientation: int) -> Error:
	var config := ConfigFile.new()
	config.set_value("audio", "master_volume", volume)
	config.set_value("display", "orientation", new_orientation)
	var result := _write_config(config, SETTINGS_FILE)
	if result == OK:
		master_volume = volume
		orientation = new_orientation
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
		match orientation:
			1:
				DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR_LANDSCAPE)
			2:
				DisplayServer.screen_set_orientation(DisplayServer.SCREEN_SENSOR)
			_:
				DisplayServer.screen_set_orientation(DisplayServer.SCREEN_PORTRAIT)
