extends Control

const DepotView = preload("res://scripts/depot_view.gd")

enum Screen { TITLE, DEPOT, PAUSE, SETTINGS, CONFIRM }

@onready var title: Control = %TitleScreen
@onready var depot: Control = %DepotScreen
@onready var depot_view: DepotView = %DepotView
@onready var hud: Control = %DepotHud
@onready var menu: Control = %PauseScreen
@onready var settings: Control = %SettingsScreen
@onready var confirm: Control = %ConfirmScreen
@onready var continue_button: Button = %Continue
@onready var new_game_button: Button = %NewGame
@onready var title_status: Label = %TitleStatus
@onready var menu_status: Label = %MenuStatus
@onready var settings_status: Label = %SettingsStatus
@onready var view_label: Label = %ViewLabel
@onready var volume: HSlider = %Volume
@onready var volume_label: Label = %VolumeLabel
@onready var orientation: OptionButton = %Orientation

var _screen := Screen.TITLE
var _settings_return := Screen.TITLE
var _view := 0


func _ready() -> void:
	%Quit.visible = not OS.has_feature("mobile")
	%OrientationRow.visible = OS.has_feature("mobile")
	orientation.add_item("Portrait")
	orientation.add_item("Landscape")
	%Continue.pressed.connect(_continue_game)
	%NewGame.pressed.connect(_request_new_game)
	%TitleSettings.pressed.connect(_open_settings)
	%Quit.pressed.connect(get_tree().quit)
	%RotateLeft.pressed.connect(_rotate.bind(-1))
	%RotateRight.pressed.connect(_rotate.bind(1))
	%DepotMenu.pressed.connect(_show.bind(Screen.PAUSE))
	%Resume.pressed.connect(_show.bind(Screen.DEPOT))
	%SaveGame.pressed.connect(_save_game)
	%PauseSettings.pressed.connect(_open_settings)
	%ReturnToTitle.pressed.connect(_save_and_return)
	%ReplaceDepot.pressed.connect(_start_new_game)
	%CancelReplace.pressed.connect(_show.bind(Screen.TITLE))
	%ApplySettings.pressed.connect(_apply_settings)
	%CancelSettings.pressed.connect(_close_settings)
	volume.value_changed.connect(_update_volume_label)

	get_window().size_changed.connect(_update_layout)
	_update_layout.call_deferred()
	resized.connect(_update_safe_area)
	_return_to_title()


func _notification(what: int) -> void:
	if not is_node_ready():
		return
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()
	elif what == NOTIFICATION_APPLICATION_PAUSED and _depot_open():
		LocalData.save_depot(_view)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		_go_back()
		get_viewport().set_input_as_handled()


func _go_back() -> void:
	match _screen:
		Screen.DEPOT: _show(Screen.PAUSE)
		Screen.PAUSE: _show(Screen.DEPOT)
		Screen.SETTINGS: _close_settings()
		Screen.CONFIRM: _show(Screen.TITLE)


func _show(screen: Screen) -> void:
	_screen = screen
	title.visible = screen == Screen.TITLE
	depot.visible = screen == Screen.DEPOT or screen == Screen.PAUSE
	hud.visible = screen == Screen.DEPOT
	menu.visible = screen == Screen.PAUSE
	settings.visible = screen == Screen.SETTINGS
	confirm.visible = screen == Screen.CONFIRM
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
		Screen.DEPOT: %DepotMenu.grab_focus()
		Screen.PAUSE: %Resume.grab_focus()
		Screen.SETTINGS: volume.grab_focus()
		Screen.CONFIRM: %CancelReplace.grab_focus()


func _return_to_title() -> void:
	continue_button.disabled = LocalData.load_depot().is_empty()
	continue_button.theme_type_variation = &"" if continue_button.disabled else &"PrimaryButton"
	new_game_button.theme_type_variation = &"PrimaryButton" if continue_button.disabled else &""
	title_status.text = ""
	if continue_button.disabled and LocalData.depot_exists():
		title_status.text = "The saved depot could not be loaded."
	_show(Screen.TITLE)


func _continue_game() -> void:
	var data := LocalData.load_depot()
	if data.is_empty():
		_return_to_title()
		return
	_set_view(data["view"])
	_show(Screen.DEPOT)


func _request_new_game() -> void:
	if LocalData.depot_exists():
		_show(Screen.CONFIRM)
	else:
		_start_new_game()


func _start_new_game() -> void:
	if LocalData.save_depot(0) != OK:
		_return_to_title()
		title_status.text = "Could not create the depot save."
		return
	_set_view(0)
	_show(Screen.DEPOT)


func _rotate(step: int) -> void:
	_set_view(_view + step)


func _set_view(facing: int) -> void:
	depot_view.facing = facing
	_view = depot_view.facing
	view_label.text = DepotView.VIEWS[_view]


func _save_game() -> void:
	if LocalData.save_depot(_view) == OK:
		menu_status.text = "Depot saved."
	else:
		menu_status.text = "Could not save the depot."


func _save_and_return() -> void:
	if LocalData.save_depot(_view) == OK:
		_return_to_title()
	else:
		menu_status.text = "Could not save the depot."


func _depot_open() -> bool:
	return _screen == Screen.DEPOT or _screen == Screen.PAUSE or (
		_screen == Screen.SETTINGS and _settings_return == Screen.PAUSE
	)


func _open_settings() -> void:
	_settings_return = _screen
	volume.set_value_no_signal(LocalData.master_volume * 100.0)
	_update_volume_label(volume.value)
	orientation.select(int(LocalData.landscape))
	settings_status.text = ""
	_show(Screen.SETTINGS)


func _update_volume_label(value: float) -> void:
	volume_label.text = "%d%%" % roundi(value)


func _apply_settings() -> void:
	if LocalData.save_settings(volume.value / 100.0, orientation.selected == 1) == OK:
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
