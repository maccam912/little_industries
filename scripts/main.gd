extends Control
## Title, menus and settings around the game screen. The valley plays behind the title.

const Sim = preload("res://scripts/sim/sim.gd")
const GameScreen = preload("res://scripts/game/game_screen.gd")
const UI = preload("res://scripts/ui/ui.gd")

enum Screen { TITLE, GAME, PAUSE, SETTINGS, CONFIRM }

const NEW_GAME_SEED := 7

@onready var game: GameScreen = %GameScreen
@onready var shade: ColorRect = %Shade
@onready var title: Control = %TitleScreen
@onready var menu: Control = %PauseScreen
@onready var settings: Control = %SettingsScreen
@onready var confirm: Control = %ConfirmScreen
@onready var continue_button: Button = %Continue
@onready var new_game_button: Button = %NewGame
@onready var title_status: Label = %TitleStatus
@onready var menu_status: Label = %MenuStatus
@onready var settings_status: Label = %SettingsStatus
@onready var volume: HSlider = %Volume
@onready var volume_label: Label = %VolumeLabel
@onready var orientation: OptionButton = %Orientation

var _screen := Screen.TITLE
var _settings_return := Screen.TITLE
var _playing := false


func _ready() -> void:
	theme = UI.theme()
	for button: Button in %SafeArea.find_children("*", "Button", true, false):
		button.add_theme_font_size_override("font_size", 23)
	%Continue.icon = UI.icon("play")
	%NewGame.icon = UI.icon("build")
	%Resume.icon = UI.icon("play")
	%Watch.icon = UI.icon("valley")
	%DepotSummary.add_theme_stylebox_override("normal", UI.enamel(UI.ENAMEL_DARK, 9))
	%Quit.visible = not OS.has_feature("mobile")
	%OrientationRow.visible = OS.has_feature("mobile")
	for option in LocalData.ORIENTATIONS:
		orientation.add_item(option)
	%Continue.pressed.connect(_continue_game)
	%NewGame.pressed.connect(_request_new_game)
	%TitleSettings.pressed.connect(_open_settings)
	%Quit.pressed.connect(_quit)
	%Resume.pressed.connect(_show.bind(Screen.GAME))
	%Watch.pressed.connect(_watch_valley)
	%SaveGame.pressed.connect(_save_game)
	%PauseSettings.pressed.connect(_open_settings)
	%ReturnToTitle.pressed.connect(_save_and_return)
	%ReplaceDepot.pressed.connect(_start_new_game)
	%CancelReplace.pressed.connect(_show.bind(Screen.TITLE))
	%ApplySettings.pressed.connect(_apply_settings)
	%CancelSettings.pressed.connect(_close_settings)
	volume.value_changed.connect(_update_volume_label)
	game.menu_requested.connect(_show.bind(Screen.PAUSE))
	game.autosave_requested.connect(_autosave)
	get_tree().auto_accept_quit = false

	get_window().size_changed.connect(_update_layout)
	_update_layout()
	resized.connect(_update_safe_area)
	_return_to_title()


func _watch_valley() -> void:
	_show(Screen.GAME)
	game.watch_valley()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	match what:
		NOTIFICATION_WM_GO_BACK_REQUEST:
			_go_back()
		NOTIFICATION_APPLICATION_PAUSED, NOTIFICATION_APPLICATION_FOCUS_OUT:
			if _playing:
				_autosave()
		NOTIFICATION_WM_CLOSE_REQUEST:
			_quit()


func _quit() -> void:
	if _playing:
		_autosave()
	# Stop the sound first so the audio thread can release it before the engine exits.
	game.suspended = true
	game.audio.silence()
	game.audio.process_mode = Node.PROCESS_MODE_DISABLED
	await get_tree().create_timer(0.3).timeout
	get_tree().quit()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func _go_back() -> void:
	match _screen:
		Screen.GAME:
			if not game.handle_back():
				_show(Screen.PAUSE)
		Screen.PAUSE:
			_show(Screen.GAME)
		Screen.SETTINGS:
			_close_settings()
		Screen.CONFIRM:
			_show(Screen.TITLE)


func _show(screen: Screen) -> void:
	_screen = screen
	title.visible = screen == Screen.TITLE
	menu.visible = screen == Screen.PAUSE
	settings.visible = screen == Screen.SETTINGS
	confirm.visible = screen == Screen.CONFIRM
	shade.visible = screen != Screen.GAME
	shade.color.a = 0.23 if screen == Screen.TITLE else 0.52
	game.visible = true
	game.suspended = screen != Screen.GAME and _playing
	game.set_hud_visible(screen != Screen.TITLE and screen != Screen.CONFIRM and _playing)
	if screen == Screen.PAUSE:
		menu_status.text = ""

	if OS.has_feature("mobile"):
		return
	match screen:
		Screen.TITLE:
			if continue_button.disabled:
				new_game_button.grab_focus()
			else:
				continue_button.grab_focus()
		Screen.GAME:
			var focused := get_viewport().gui_get_focus_owner()
			if focused:
				focused.release_focus()
		Screen.PAUSE: %Resume.grab_focus()
		Screen.SETTINGS: volume.grab_focus()
		Screen.CONFIRM: %CancelReplace.grab_focus()


## Show the title over the valley: the saved depot if there is one, otherwise a fresh one.
func _return_to_title() -> void:
	_playing = false
	var saved := LocalData.load_depot()
	continue_button.disabled = saved.is_empty()
	title_status.text = ""
	title_status.hide()
	if continue_button.disabled and LocalData.depot_exists():
		_title_error("The saved depot could not be loaded.")
	var sim := Sim.new()
	if saved.is_empty() or not sim.load_state(saved["sim"]):
		sim = Sim.new()
		sim.new_game(NEW_GAME_SEED)
		if not saved.is_empty():
			continue_button.disabled = true
			_title_error("The saved depot could not be loaded.")
	continue_button.visible = not continue_button.disabled
	new_game_button.theme_type_variation = &"Primary" if continue_button.disabled else &""
	%DepotSummary.visible = continue_button.visible
	%DepotSummary.text = "Day %d  ·  %s" % [sim.day, sim.data.chapters[sim.chapter_number() - 1]["title"]]
	game.start_attract(sim, int(saved.get("view", 0)))
	_show(Screen.TITLE)


func _title_error(message: String) -> void:
	title_status.text = message
	title_status.show()


func _continue_game() -> void:
	var saved := LocalData.load_depot()
	var sim := Sim.new()
	if saved.is_empty() or not sim.load_state(saved["sim"]):
		_return_to_title()
		_title_error("The saved depot could not be loaded.")
		return
	_playing = true
	game.start(sim, saved["view"], saved)
	_show(Screen.GAME)


func _request_new_game() -> void:
	if LocalData.depot_exists():
		_show(Screen.CONFIRM)
	else:
		_start_new_game()


func _start_new_game() -> void:
	var sim := Sim.new()
	sim.new_game(NEW_GAME_SEED)
	_playing = true
	game.start(sim, 0)
	if LocalData.save_depot(game.state()) != OK:
		_return_to_title()
		_title_error("Could not create the depot save.")
		return
	_show(Screen.GAME)
	game.show_intro()


func _autosave() -> void:
	if _playing and LocalData.save_depot(game.state()) != OK:
		game.toast("Couldn’t save the depot. Free up space and try Save depot again.", "warning")


func _save_game() -> void:
	if LocalData.save_depot(game.state()) == OK:
		menu_status.text = "Depot saved."
	else:
		menu_status.text = "Could not save the depot."


func _save_and_return() -> void:
	if LocalData.save_depot(game.state()) == OK:
		_return_to_title()
	else:
		menu_status.text = "Could not save the depot."


func _open_settings() -> void:
	_settings_return = _screen
	volume.set_value_no_signal(LocalData.master_volume * 100.0)
	_update_volume_label(volume.value)
	orientation.select(LocalData.orientation)
	settings_status.text = ""
	_show(Screen.SETTINGS)


func _update_volume_label(value: float) -> void:
	volume_label.text = "%d%%" % roundi(value)


func _apply_settings() -> void:
	if LocalData.save_settings(volume.value / 100.0, orientation.selected) == OK:
		_close_settings()
	else:
		settings_status.text = "Could not save settings."


func _close_settings() -> void:
	_show(_settings_return)


func _update_layout() -> void:
	var window := get_window()
	var wide := window.size.x > window.size.y
	var reference_size := Vector2i(960, 540) if wide else Vector2i(540, 960)
	if window.content_scale_size != reference_size:
		window.content_scale_size = reference_size
	%TitleLayout.vertical = not wide
	%TitleLayout.add_theme_constant_override("separation", 34 if wide else 72)
	%SettingsActions.vertical = not wide
	_update_safe_area()


func _update_safe_area() -> void:
	if not OS.has_feature("mobile"):
		return
	var safe := DisplayServer.get_display_safe_area()
	var window_size := DisplayServer.window_get_size()
	if not safe.has_area() or window_size.x <= 0 or window_size.y <= 0:
		return
	var window := Rect2i(DisplayServer.window_get_position(), window_size)
	var visible_area := window.intersection(safe)
	if not visible_area.has_area():
		return
	var units_per_pixel := size / Vector2(window_size)
	var leading := Vector2(visible_area.position - window.position) * units_per_pixel
	var trailing := Vector2(window.end - visible_area.end) * units_per_pixel
	%SafeArea.offset_left = leading.x
	%SafeArea.offset_top = leading.y
	%SafeArea.offset_right = -trailing.x
	%SafeArea.offset_bottom = -trailing.y
	game.set_safe_margins(Vector4(leading.x, leading.y, trailing.x, trailing.y))
