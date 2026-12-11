extends Control
## The depot in play: owns the simulation, advances it at the chosen speed, routes its
## events to the world, sound and interface, and hosts the HUD and panels.

signal menu_requested
signal autosave_requested

const Sim = preload("res://scripts/sim/sim.gd")
const Iso = preload("res://scripts/game/iso.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const WorldView = preload("res://scripts/game/world_view.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")
const Advisor = preload("res://scripts/sim/advisor.gd")
const UI = preload("res://scripts/ui/ui.gd")
const Audio = preload("res://scripts/game/audio_director.gd")
const BuildPanel = preload("res://scripts/ui/build_panel.gd")
const ProductionPanel = preload("res://scripts/ui/production_panel.gd")
const OrdersPanel = preload("res://scripts/ui/orders_panel.gd")
const StockPanel = preload("res://scripts/ui/stock_panel.gd")
const ValleyPanel = preload("res://scripts/ui/valley_panel.gd")
const EngineeringPanel = preload("res://scripts/ui/engineering_panel.gd")
const RailwayPanel = preload("res://scripts/ui/railway_panel.gd")
const SupplyPanel = preload("res://scripts/ui/supply_panel.gd")
const WorkersPanel = preload("res://scripts/ui/workers_panel.gd")
const Inspector = preload("res://scripts/ui/inspector.gd")

const SPEEDS := [0.0, 1.0, 2.0, 5.0]
const TABS := ["build", "production", "orders", "stock", "valley"]
const TAB_NAMES := {"build": "Build", "production": "Production", "orders": "Orders", "stock": "Stock", "valley": "Valley"}
const AUTOSAVE := 45.0

var sim: Sim
var world: WorldView
var audio: Audio
var speed_index := 1
var suspended := false
## The valley plays on its own behind the title.
var attract := false
var wide := false
var panel_name := ""
var panel_arg: Variant = null

var _accum := 0.0
var _refresh := 0.0
var _autosave := AUTOSAVE
var _margins := Vector4.ZERO
var _place_anchor := Vector2.ZERO
var _attract_t := 0.0

var _world_input: Control
var _hud: Control
var _top_bar: PanelContainer
var _money_label: Label
var _workers_button: Button
var _train_label: Label
var _train_icon: TextureRect
var _goal_card: PanelContainer
var _goal_title: Label
var _goal_progress: Label
var _goal_bar: ProgressBar
var _goal_hint: Label
var _goal_step: Label
var _goal_show: Button
var _toasts: VBoxContainer
var _nav: PanelContainer
var _tab_buttons := {}
var _tab_badges := {}
var _speed_buttons := []
var _view_box: Control
var _whistle: Button
var _end_ride: Button
var _speed_box: Control
var _sheet: PanelContainer
var _sheet_back: Button
var _panel_history := []
var _app_foreground := true
var play_seconds := 0.0
var partial_play_time := false
var _sheet_title: Label
var _sheet_body: ScrollContainer
var _sheet_content: Control
var _place_bar: PanelContainer
var _place_title: Label
var _place_note: Label
var _place_confirm: Button
var _modal: Control
var _pulse: Tween

var placing := ""
var place_rot := 0
var _ghost: Node2D
var _ghost_tile := Vector2i(-1, -1)


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	world = WorldView.new()
	add_child(world)
	world.tapped.connect(_on_world_tap)
	_world_input = Control.new()
	_world_input.set_anchors_preset(Control.PRESET_FULL_RECT)
	_world_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_world_input.gui_input.connect(_on_world_input)
	add_child(_world_input)
	_hud = Control.new()
	_hud.set_anchors_preset(Control.PRESET_FULL_RECT)
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_hud)
	audio = Audio.new()
	add_child(audio)
	_build_hud()
	resized.connect(_layout)


func start(new_sim: Sim, view: int = 0, camera: Dictionary = {}) -> void:
	_reset(new_sim)
	play_seconds = float(camera.get("play_seconds", 0.0))
	partial_play_time = bool(camera.get("partial_play_time", false))
	attract = false
	_world_input.mouse_filter = Control.MOUSE_FILTER_STOP
	_hud.visible = true
	world.set_view(view)
	if camera.has("focus"):
		world.look_at_tile(camera["focus"], float(camera.get("zoom", 1.0)))
	else:
		world.look_at_tile(Vector2(29.0, 31.0), 1.0)
	audio.setup(world)
	speed_index = 1
	_update_speed_buttons()
	close_panel()
	_layout()
	_refresh_hud()
	audio.play_ambience()


func start_attract(new_sim: Sim, view: int = 0) -> void:
	_reset(new_sim)
	attract = true
	_attract_t = 0.0
	_world_input.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.visible = false
	world.set_view(view)
	world.look_at_tile(WorldGen.DEPOT_CENTER, 0.8)
	audio.setup(world)
	speed_index = 1
	_layout()
	audio.play_ambience()


func _reset(new_sim: Sim) -> void:
	sim = new_sim
	_accum = 0.0
	_autosave = AUTOSAVE
	if placing != "":
		end_place()
	if _modal:
		_modal.queue_free()
		_modal = null
	for toast_card in _toasts.get_children():
		toast_card.queue_free()
	world.setup(sim)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_IN, NOTIFICATION_APPLICATION_RESUMED:
			_app_foreground = true
		NOTIFICATION_APPLICATION_FOCUS_OUT, NOTIFICATION_APPLICATION_PAUSED:
			_app_foreground = false


func set_hud_visible(shown: bool) -> void:
	_hud.visible = shown and not attract


func state() -> Dictionary:
	return {"sim": sim.save_state(), "view": world.view, "focus": world.focus, "zoom": world.zoom, "play_seconds": play_seconds, "partial_play_time": partial_play_time}


func set_safe_margins(margins: Vector4) -> void:
	_margins = margins
	_layout()


# --- Time ------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if sim == null:
		return
	var running := not suspended and _modal == null
	if not suspended and not attract and _app_foreground:
		play_seconds += minf(delta, 0.25)
	var speed: float = SPEEDS[speed_index] if running else 0.0
	world.speed = speed
	audio.speed = speed
	if speed > 0.0:
		_accum += minf(delta, 0.1) * speed
		var steps := 0
		while _accum >= Sim.DT and steps < 80:
			world.before_tick()
			sim.tick()
			_accum -= Sim.DT
			steps += 1
			_drain_events()
	world.alpha = clampf(_accum / Sim.DT, 0.0, 1.0)
	_refresh -= delta
	if _refresh <= 0.0 and not attract:
		_refresh = 0.25
		_refresh_hud()
		if _sheet.visible and _sheet_content and _sheet_content.has_method("refresh"):
			_sheet_content.refresh()
	if placing != "":
		_update_ghost()
	if attract:
		_attract_t += delta
		var drift := Vector2(cos(_attract_t * 0.045), sin(_attract_t * 0.045)) * 4.0
		world.look_at_tile(WorldGen.DEPOT_CENTER + Vector2(1.5, 0.0) + drift, 0.8)
		return
	if running:
		_autosave -= delta
		if _autosave <= 0.0:
			_autosave = AUTOSAVE
			autosave_requested.emit()


func set_speed(index: int) -> void:
	speed_index = clampi(index, 0, SPEEDS.size() - 1)
	_update_speed_buttons()
	audio.ui("tap")


func _update_speed_buttons() -> void:
	for i in _speed_buttons.size():
		_speed_buttons[i].set_pressed_no_signal(i == speed_index)


func _unhandled_input(event: InputEvent) -> void:
	if sim == null or suspended or attract or _modal or not is_visible_in_tree():
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_SPACE:
				set_speed(1 if speed_index == 0 else 0)
			KEY_1:
				set_speed(1)
			KEY_2:
				set_speed(2)
			KEY_3:
				set_speed(3)
			KEY_Q:
				_rotate(-1)
			KEY_E:
				_rotate(1)
			KEY_R:
				if placing != "":
					_rotate_ghost()
			KEY_B:
				toggle_panel("build")
			KEY_P:
				toggle_panel("production")
			KEY_O:
				toggle_panel("orders")
			KEY_S:
				toggle_panel("stock")
			KEY_V:
				toggle_panel("valley")
			_:
				return
		get_viewport().set_input_as_handled()
	elif event is InputEventMagnifyGesture or event is InputEventPanGesture:
		world.handle_input(event)


func handle_back() -> bool:
	if _modal:
		return false
	if placing != "":
		end_place()
		return true
	if _sheet.visible:
		if _panel_history.is_empty():
			close_panel()
		else:
			_previous_panel()
		return true
	return false


# --- Events ----------------------------------------------------------------------------------

func _drain_events() -> void:
	if sim.events.is_empty():
		return
	var events := sim.events.duplicate()
	sim.events.clear()
	for event in events:
		world.show_event(event)
		audio.on_event(event)
		if not attract:
			_toast_event(event)


func _toast_event(event: Dictionary) -> void:
	match event["type"]:
		"goal_done":
			toast("Goal complete: %s" % event["title"], "goal", "+" + UI.money(event["reward"]) if event["reward"] > 0 else "")
			_pulse_goal()
		"order_new":
			var contract: Dictionary = sim.data.contract_index[event["id"]]
			if sim.time > 1.0:
				toast("New order: " + contract["title"], "orders")
		"train_coming":
			toast("The freight is coming. Goods on the platform will be loaded.", "train")
		"trial_arriving":
			toast("Your locomotive is arriving. Ride along from the goal card or Valley.", "train")
		"train_left":
			if sim.trial_service and placing == "" and not (world.following_train and not world.following_branch):
				world.look_at_tile(WorldView.BRIDGE_CENTRE, 0.9)
				if _sheet.visible:
					world.look_at_tile(WorldView.BRIDGE_CENTRE + _focus_offset())
			if event["total"] > 0:
				world.float_text(Vector2(28.0, 35.0), "+" + UI.money(event["total"]), UI.BRASS)
				toast("The freight paid %s" % UI.money(event["total"]), "coin")
		"contract_done":
			var contract: Dictionary = sim.data.contract_index[event["id"]]
			var reward := int(event["reward"])
			toast("%s: done" % contract["title"], "check", "+" + UI.money(reward) if reward > 0 else "")
			if contract.has("wagons"):
				toast("The railway added a wagon to your freight.", "wagon")
		"built":
			var facility: Sim.Facility = sim.facilities.get(event["facility"])
			if facility:
				toast("%s is ready" % Advisor.facility_name(sim, facility), "build")
		"upgraded":
			var facility: Sim.Facility = sim.facilities.get(event["facility"])
			if facility:
				toast("%s upgraded: %s" % [Advisor.facility_name(sim, facility), sim.tier_def(facility)["name"]], "upgrade")
		"lot_built":
			toast("A new home in Riverbend. More workers can live here.", "house")
		"hired":
			toast("%s joined the depot" % event["name"], "workers")
		"bridge_stage":
			var names := ["", "Foundations", "Piers", "Trusses", "Deck and track"]
			toast("Bridge: %s finished" % names[clampi(event["stage"], 0, 4)], "bridge")
			world.float_text(WorldView.BRIDGE_CENTRE, names[clampi(event["stage"], 0, 4)], UI.BRASS)
		"chapter_done":
			_show_chapter_complete(1)
		"regional_chapter_done":
			_show_chapter_complete(int(event["chapter"]))


func toast(text: String, icon_name: String = "", extra: String = "") -> void:
	var card := UI.panel("Paper")
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_theme_stylebox_override("panel", UI.box(UI.PAPER, 8, 10.0, Color("#CDBE9C"), 1))
	var row := UI.hbox(10)
	if icon_name != "":
		row.add_child(UI.icon_image(icon_name, 24, UI.INK))
	var words := UI.label(text, "Ink", 17, true)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(words)
	if extra != "":
		var bonus := UI.label(extra, "Ink", 18)
		bonus.add_theme_font_override("font", UI.bold_font())
		bonus.add_theme_color_override("font_color", Color("#8A5A1E"))
		row.add_child(bonus)
	card.add_child(row)
	_toasts.add_child(card)
	while _toasts.get_child_count() > 3:
		var old := _toasts.get_child(0)
		_toasts.remove_child(old)
		old.queue_free()
	card.modulate.a = 0.0
	var tween := card.create_tween()
	tween.tween_property(card, "modulate:a", 1.0, 0.2)
	tween.tween_interval(4.2)
	tween.tween_property(card, "modulate:a", 0.0, 0.5)
	tween.tween_callback(card.queue_free)


# --- HUD -------------------------------------------------------------------------------------

func _build_hud() -> void:
	_top_bar = UI.panel("Bar")
	_hud.add_child(_top_bar)
	var top := UI.hbox(4)
	_top_bar.add_child(top)
	var money_box := UI.hbox(6)
	money_box.custom_minimum_size.x = 112
	money_box.add_child(UI.icon_image("coin", 26, UI.BRASS))
	_money_label = UI.label("$0", "Strong", 22)
	money_box.add_child(_money_label)
	top.add_child(money_box)
	_workers_button = UI.button("0/0", "Flat", "workers", UI.SMALL_TAP)
	_workers_button.tooltip_text = "Workers and hiring"
	_workers_button.pressed.connect(toggle_panel.bind("workers"))
	top.add_child(_workers_button)
	var train_button := Button.new()
	train_button.theme_type_variation = "Flat"
	train_button.custom_minimum_size = Vector2(0, UI.SMALL_TAP)
	train_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	train_button.tooltip_text = "Freight and orders"
	train_button.pressed.connect(toggle_panel.bind("orders"))
	var train_row := UI.hbox(6)
	train_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	train_row.set_anchors_preset(Control.PRESET_FULL_RECT)
	train_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_train_icon = UI.icon_image("train", 26, UI.PAPER)
	train_row.add_child(_train_icon)
	_train_label = UI.label("", "", 18)
	_train_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_train_label.clip_text = true
	_train_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_train_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_train_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	train_row.add_child(_train_label)
	train_button.add_child(train_row)
	top.add_child(train_button)
	var menu := UI.icon_button("menu", "Menu", "Flat", UI.SMALL_TAP)
	menu.pressed.connect(func(): menu_requested.emit())
	top.add_child(menu)

	_goal_card = UI.panel("Paper")
	_hud.add_child(_goal_card)
	var goal := UI.vbox(4)
	_goal_card.add_child(goal)
	var goal_head := UI.hbox(8)
	goal_head.add_child(UI.icon_image("goal", 22, Color("#8A5A1E")))
	_goal_step = UI.label("", "InkMuted", 15, true)
	goal_head.add_child(_goal_step)
	_goal_progress = UI.label("", "Ink", 16)
	_goal_progress.add_theme_font_override("font", UI.bold_font())
	goal_head.add_child(_goal_progress)
	goal.add_child(goal_head)
	_goal_title = UI.label("", "InkTitle", 22, true)
	goal.add_child(_goal_title)
	_goal_bar = UI.progress(0.0, "ProgressPaper", 6)
	goal.add_child(_goal_bar)
	var hint_row := UI.hbox(8)
	_goal_hint = UI.label("", "InkMuted", 16, true)
	_goal_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hint_row.add_child(_goal_hint)
	_goal_show = UI.button("Show me", "PaperButton", "", 44)
	_goal_show.add_theme_font_size_override("font_size", 16)
	_goal_show.pressed.connect(_show_goal)
	_goal_show.size_flags_vertical = Control.SIZE_SHRINK_END
	hint_row.add_child(_goal_show)
	goal.add_child(hint_row)

	_toasts = UI.vbox(6)
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(_toasts)

	_view_box = UI.panel("Bar")
	var view_row := UI.hbox(2)
	var left := UI.icon_button("rotate_left", "Turn the view left (Q)", "Flat", UI.SMALL_TAP)
	left.pressed.connect(_rotate.bind(-1))
	var right := UI.icon_button("rotate_right", "Turn the view right (E)", "Flat", UI.SMALL_TAP)
	right.pressed.connect(_rotate.bind(1))
	view_row.add_child(left)
	view_row.add_child(right)
	_whistle = UI.icon_button("train", "Sound the whistle", "Flat", UI.SMALL_TAP)
	_whistle.pressed.connect(func(): audio.whistle((sim.locomotive_commissioned or sim.trial_service) and not world.following_branch))
	_whistle.hide()
	view_row.add_child(_whistle)
	_end_ride = UI.icon_button("close", "End train ride", "Flat", UI.SMALL_TAP)
	_end_ride.pressed.connect(world.stop_follow_train)
	_end_ride.hide()
	view_row.add_child(_end_ride)
	_view_box.add_child(view_row)
	_hud.add_child(_view_box)

	_speed_box = UI.panel("Bar")
	var speed_row := UI.hbox(2)
	var group := ButtonGroup.new()
	group.allow_unpress = false
	for i in SPEEDS.size():
		var b: Button
		if i == 0:
			b = UI.icon_button("pause", "Pause (Space)", "Segment", UI.SMALL_TAP)
		else:
			b = UI.button("%d×" % int(SPEEDS[i]), "Segment", "", UI.SMALL_TAP)
			b.custom_minimum_size.x = UI.SMALL_TAP
			b.tooltip_text = "Speed %d× (%d)" % [int(SPEEDS[i]), i]
		b.toggle_mode = true
		b.button_group = group
		b.pressed.connect(set_speed.bind(i))
		speed_row.add_child(b)
		_speed_buttons.append(b)
	_speed_box.add_child(speed_row)
	_hud.add_child(_speed_box)

	_sheet = UI.panel("Sheet")
	_sheet.visible = false
	_sheet.mouse_filter = Control.MOUSE_FILTER_STOP
	var sheet_box := UI.vbox(10)
	var sheet_head := UI.hbox(8)
	_sheet_back = UI.button("Back", "Flat", "", UI.SMALL_TAP)
	_sheet_back.pressed.connect(_previous_panel)
	sheet_head.add_child(_sheet_back)
	_sheet_title = UI.label("", "Heading", 30, true)
	_sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_head.add_child(_sheet_title)
	var close := UI.icon_button("close", "Close", "Flat", UI.SMALL_TAP)
	close.pressed.connect(close_panel)
	sheet_head.add_child(close)
	sheet_box.add_child(sheet_head)
	_sheet_body = ScrollContainer.new()
	_sheet_body.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_sheet_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sheet_box.add_child(_sheet_body)
	_sheet.add_child(sheet_box)
	_hud.add_child(_sheet)

	_place_bar = UI.panel("Sheet")
	_place_bar.visible = false
	var place := UI.vbox(8)
	_place_title = UI.label("", "Title", 24)
	place.add_child(_place_title)
	_place_note = UI.label("", "MutedLabel", 17, true)
	place.add_child(_place_note)
	var place_row := UI.hbox(8)
	var turn := UI.button("Turn", "", "rotate_right")
	turn.pressed.connect(_rotate_ghost)
	place_row.add_child(turn)
	var cancel := UI.button("Cancel", "", "close")
	cancel.pressed.connect(end_place)
	place_row.add_child(cancel)
	_place_confirm = UI.button("Build", "Primary")
	_place_confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_place_confirm.pressed.connect(_confirm_place)
	place_row.add_child(_place_confirm)
	place.add_child(place_row)
	_place_bar.add_child(place)
	_hud.add_child(_place_bar)

	_nav = UI.panel("Bar")
	var nav_row := UI.hbox(2)
	var tabs := ButtonGroup.new()
	tabs.allow_unpress = true
	for tab in TABS:
		var holder := Control.new()
		holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		holder.custom_minimum_size.y = 64
		var b := Button.new()
		b.theme_type_variation = "Tab"
		b.toggle_mode = true
		b.button_group = tabs
		b.text = TAB_NAMES[tab]
		b.icon = UI.icon(tab)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		b.add_theme_constant_override("icon_max_width", 28)
		b.set_anchors_preset(Control.PRESET_FULL_RECT)
		b.focus_mode = Control.FOCUS_NONE
		b.pressed.connect(_on_tab.bind(tab, b))
		holder.add_child(b)
		var badge := Label.new()
		badge.add_theme_font_override("font", UI.bold_font())
		badge.add_theme_font_size_override("font_size", 13)
		badge.add_theme_color_override("font_color", UI.INK)
		badge.add_theme_stylebox_override("normal", UI.box(UI.BRASS, 9, 3.0))
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.anchor_left = 0.5
		badge.anchor_right = 0.5
		badge.offset_left = 8
		badge.offset_top = 2
		badge.custom_minimum_size = Vector2(20, 18)
		badge.visible = false
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		holder.add_child(badge)
		nav_row.add_child(holder)
		_tab_buttons[tab] = b
		_tab_badges[tab] = badge
	_nav.add_child(nav_row)
	_hud.add_child(_nav)


func _layout() -> void:
	if _hud == null:
		return
	wide = size.x > size.y
	var area := Rect2(Vector2(_margins.x, _margins.y), size - Vector2(_margins.x + _margins.z, _margins.y + _margins.w))
	var pad := 8.0
	world.screen_size = size
	world._update_camera()

	var top_height := 60.0
	var nav_height := 72.0
	var sheet_width := minf(440.0, area.size.x * 0.46)
	# In landscape the sheet docks on the right and everything else keeps to its left.
	var left_end := area.end.x - pad
	if wide and _sheet.visible:
		left_end = area.end.x - sheet_width - pad * 2.0
	var left_width := left_end - (area.position.x + pad)

	var top_width := minf(left_width, 560.0)
	_top_bar.position = area.position + Vector2(pad, pad)
	_top_bar.size = Vector2(top_width, top_height)

	var nav_width := minf(left_width, 620.0) if wide else left_width
	_nav.position = Vector2(area.position.x + pad, area.end.y - nav_height - pad)
	_nav.size = Vector2(nav_width, nav_height)

	var goal_width := minf(top_width, 420.0) if not wide else 360.0
	_goal_card.position = _top_bar.position + Vector2(0, top_height + pad)
	_goal_card.size = Vector2(goal_width, 0)
	_goal_card.reset_size()
	_goal_card.size.x = goal_width

	var controls_y := _nav.position.y - UI.SMALL_TAP - 12 - pad
	_view_box.reset_size()
	_speed_box.reset_size()
	_view_box.position = Vector2(area.position.x + pad, controls_y)

	var sheet_rect: Rect2
	if wide:
		sheet_rect = Rect2(Vector2(area.end.x - sheet_width - pad, area.position.y + pad), Vector2(sheet_width, area.size.y - pad * 2.0))
		if _sheet.visible:
			_speed_box.position = Vector2(_nav.position.x + nav_width - _speed_box.size.x, controls_y)
		else:
			_speed_box.position = Vector2(area.end.x - _speed_box.size.x - pad, area.end.y - _speed_box.size.y - pad)
	else:
		var height := clampf(area.size.y * 0.56, 360.0, 620.0)
		sheet_rect = Rect2(Vector2(area.position.x + pad, _nav.position.y - height - pad), Vector2(area.size.x - pad * 2.0, height))
		_speed_box.position = Vector2(area.end.x - _speed_box.size.x - pad, controls_y)
	_sheet.position = sheet_rect.position
	_sheet.size = sheet_rect.size
	var place_width := area.size.x - pad * 2.0 if not wide else 440.0
	_place_note.custom_minimum_size.x = place_width - 30.0
	_place_title.custom_minimum_size.x = place_width - 30.0
	_place_bar.size = Vector2(place_width, 0)
	_place_bar.position = Vector2(area.end.x - place_width - pad, area.end.y - _place_bar.size.y - pad)
	# Where the ghost sits: the middle of the map left visible, independent of the bar's height.
	if wide:
		_place_anchor = area.get_center() + Vector2(0, top_height * 0.5)
	else:
		_place_anchor = Vector2(area.position.x + area.size.x * 0.5, (area.position.y + top_height + area.end.y - 170.0) * 0.5)

	var toast_width := minf(left_width, 420.0)
	_toasts.size = Vector2(toast_width, 0)
	if wide:
		_toasts.position = Vector2(area.position.x + pad + (left_width - toast_width) * 0.5, area.position.y + top_height + pad * 2.0)
		if _goal_card.visible and left_width - toast_width < goal_width * 2.0:
			_toasts.position.y = _goal_card.position.y + _goal_card.size.y + pad
	else:
		_toasts.position = Vector2(area.position.x + pad, _goal_card.position.y + _goal_card.size.y + pad)
	var covered := _sheet.visible or placing != ""
	_goal_card.visible = sim != null and not (covered and not wide) and sim.goal_index < sim.data.goals.size()
	_view_box.visible = not (_sheet.visible and not wide) and placing == ""
	_speed_box.visible = not (_sheet.visible and not wide) and placing == ""
	_nav.visible = placing == ""


func _refresh_hud() -> void:
	if sim == null:
		return
	_money_label.text = UI.money(sim.money)
	_whistle.visible = world.following_train
	_end_ride.visible = world.following_train
	_view_box.reset_size()
	_workers_button.text = "%d/%d" % [sim.workers.size(), sim.housing]
	match sim.train_phase:
		Sim.Train.ARRIVING:
			_train_label.text = "Freight arriving"
			_train_icon.modulate = UI.BRASS
		Sim.Train.LOADING:
			_train_label.text = "Loading · leaves in %s" % UI.clock(Sim.TRAIN_DWELL - sim.train_t)
			_train_icon.modulate = UI.BRASS
		Sim.Train.LEAVING:
			_train_label.text = "Freight leaving"
			_train_icon.modulate = UI.PAPER
		_:
			_train_label.text = "Day %d · freight in %s" % [sim.day, UI.clock(sim.seconds_to_train())]
			_train_icon.modulate = UI.PAPER
	var goal := sim.current_goal()
	_goal_show.text = "Show me"
	if sim.pending_trial or sim.trial_service:
		_goal_card.visible = not (_sheet.visible or placing != "") or wide
		_goal_step.text = "The Locomotive Works"
		_goal_title.text = "Ride the acceptance run"
		_goal_hint.text = _trial_status()
		_goal_progress.text = ""
		_goal_bar.visible = false
		_goal_show.text = "Ride along"
		_goal_show.show()
	elif goal.is_empty():
		_goal_card.visible = false
	else:
		var progress := sim.goal_progress(goal)
		_goal_step.text = "Chapter %d · %s" % [sim.chapter_number(), sim.data.chapters[sim.chapter_number() - 1]["title"]]
		_goal_title.text = goal["title"]
		_goal_hint.text = goal["hint"]
		_goal_progress.text = ("%d/%d" % progress) if progress[1] > 1 else (("+" + UI.money(goal["reward"])) if goal["reward"] > 0 else "")
		_goal_bar.value = float(progress[0]) / maxf(progress[1], 1)
		_goal_bar.visible = progress[1] > 1
		_goal_show.visible = goal.get("focus", "") != ""
	var fresh := 0
	for order: Sim.Order in sim.orders.values():
		if order.fresh and order.unlocked and not order.done and sim.data.contract_index[order.id]["type"] != "research":
			fresh += 1
	_set_badge("orders", str(fresh) if fresh > 0 else "")
	var stalled := 0
	for facility: Sim.Facility in sim.facilities.values():
		if facility.built and facility.status in WorldView.PROBLEMS and facility.blocked_for > 8.0:
			stalled += 1
	_set_badge("production", str(stalled) if stalled > 0 else "")
	var focus: String = goal.get("focus", "") if not goal.is_empty() else ""
	_set_badge("build", "!" if focus == "build" and panel_name != "build" and sim.goal_index <= 1 else "")
	_layout_goal_card()


func _trial_status() -> String:
	var until_departure: float
	if sim.trial_service:
		match sim.train_phase:
			Sim.Train.ARRIVING: until_departure = Sim.TRAIN_APPROACH - sim.train_t + Sim.TRAIN_DWELL
			Sim.Train.LOADING: until_departure = Sim.TRAIN_DWELL - sim.train_t
			Sim.Train.LEAVING: return "The engine is crossing the Riverbend bridge with its first freight."
	else:
		var arrival := Sim.TRAIN_ARRIVES - sim.day_time
		if sim.train_day == sim.day:
			arrival += Sim.DAY_LENGTH
		until_departure = maxf(arrival, 0) + Sim.TRAIN_APPROACH + Sim.TRAIN_DWELL
	return "First freight departs in %s. Join the engine at the depot." % UI.clock(until_departure)


func _layout_goal_card() -> void:
	var width := _goal_card.size.x
	_goal_card.reset_size()
	_goal_card.size.x = width


func _set_badge(tab: String, text: String) -> void:
	var badge: Label = _tab_badges[tab]
	badge.visible = text != ""
	badge.text = text
	if tab == "production":
		badge.add_theme_stylebox_override("normal", UI.box(UI.CLAY, 9, 3.0))


func _pulse_goal() -> void:
	if _pulse:
		_pulse.kill()
	_goal_card.pivot_offset = _goal_card.size * 0.5
	_pulse = _goal_card.create_tween()
	_pulse.tween_property(_goal_card, "scale", Vector2(1.04, 1.04), 0.12)
	_pulse.tween_property(_goal_card, "scale", Vector2.ONE, 0.25)


func _show_goal() -> void:
	if sim.pending_trial or sim.trial_service:
		close_panel()
		world.follow_train()
		audio.ui("tap")
		return
	var goal := sim.current_goal()
	audio.ui("tap")
	match goal.get("focus", ""):
		"build":
			open_panel("build", goal["check"].get("facility", ""))
			if goal["id"] == "quarry":
				world.look_at_tile(WorldGen.ROCK_CENTER + Vector2(0, -4))
		"orders":
			var check: Dictionary = goal["check"]
			var target: String = check.get("contract", "")
			if check.has("contracts"):
				target = _goal_order(check["contracts"])
			open_panel("orders", target)
		"workers":
			open_panel("workers")
		"research":
			open_panel("engineering")
		"valley":
			var contract: Dictionary = sim.data.contract_index.get(goal["check"].get("contract", ""), {})
			if goal["check"]["type"] == "commissioned":
				open_panel("railway")
			elif contract.get("type") == "research":
				open_panel("engineering", contract["id"])
			else:
				open_panel("valley")
		"production", "stock":
			var item: String = goal["check"].get("item", "")
			if sim.data.items.has(item):
				open_panel("supply", item)
			else:
				open_panel(goal["focus"])


## Walk a goal's prerequisites to the next order the player can actually take.
func _goal_order(final_orders: Array) -> String:
	var pending := final_orders.duplicate()
	var visited := {}
	var first := ""
	while not pending.is_empty():
		var id: String = pending.pop_front()
		if visited.has(id) or not sim.data.contract_index.has(id):
			continue
		visited[id] = true
		var order: Sim.Order = sim.orders[id]
		if order.done:
			continue
		if order.active:
			return id
		if order.unlocked:
			if first == "":
				first = id
			continue
		var contract: Dictionary = sim.data.contract_index[id]
		for flag: String in contract["requires"]:
			if not sim.flags.has(flag):
				if flag.begins_with("c:"):
					pending.append(flag.trim_prefix("c:"))
				else:
					for other: Dictionary in sim.data.contracts:
						if other.get("grants", []).has(flag):
							pending.append(other["id"])
	return first


func _rotate(step: int) -> void:
	world.set_view(world.view + step)
	audio.ui("turn")
	if placing != "":
		_update_ghost(true)


# --- Panels ----------------------------------------------------------------------------------

func _on_tab(tab: String, button: Button) -> void:
	if button.button_pressed:
		open_panel(tab)
	else:
		close_panel()


func toggle_panel(name: String, arg: Variant = null) -> void:
	if panel_name == name and _sheet.visible and arg == panel_arg:
		close_panel()
	else:
		open_panel(name, arg)


func open_panel(name: String, arg: Variant = null, back: bool = false) -> void:
	if placing != "":
		end_place()
	if not back and (name != panel_name or arg != panel_arg):
		if _sheet.visible and (name in ["supply", "engineering", "railway"] or (panel_name == "supply" and name == "facility")):
			_panel_history.append([panel_name, panel_arg, _sheet_body.scroll_vertical])
		else:
			_panel_history.clear()
	_sheet_back.visible = not _panel_history.is_empty()
	panel_name = name
	panel_arg = arg
	var content: Control
	match name:
		"build":
			content = BuildPanel.new(self, arg)
			_sheet_title.text = "Build"
		"production":
			content = ProductionPanel.new(self)
			_sheet_title.text = "Production"
		"orders":
			content = OrdersPanel.new(self, arg)
			_sheet_title.text = "Orders"
			for order: Sim.Order in sim.orders.values():
				order.fresh = false
		"stock":
			content = StockPanel.new(self)
			_sheet_title.text = "Stock"
		"valley":
			content = ValleyPanel.new(self)
			_sheet_title.text = "The Valley"
		"supply":
			content = SupplyPanel.new(self, arg)
			_sheet_title.text = sim.data.items[arg]["name"]
		"engineering":
			content = EngineeringPanel.new(self, arg)
			_sheet_title.text = "Engineering plans"
		"railway":
			content = RailwayPanel.new(self)
			_sheet_title.text = "Railway"
		"workers":
			content = WorkersPanel.new(self)
			_sheet_title.text = "Workers"
		"facility", "lot", "bridge", "platform":
			content = Inspector.new(self, name, arg)
			_sheet_title.text = content.title()
	if _sheet_content:
		_sheet_body.remove_child(_sheet_content)
		_sheet_content.queue_free()
	_sheet_content = content
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sheet_body.add_child(content)
	_sheet_body.scroll_vertical = 0
	var was_open := _sheet.visible
	_sheet.visible = true
	for tab in _tab_buttons:
		_tab_buttons[tab].set_pressed_no_signal(tab == name)
	if name != "facility":
		world.select(0)
	if name != "lot":
		world.select(world.selected, -1)
	_layout()
	if not was_open:
		audio.ui("open")
		var target := _sheet.position
		_sheet.position += Vector2(30, 0) if wide else Vector2(0, 40)
		_sheet.modulate.a = 0.0
		var tween := _sheet.create_tween().set_parallel()
		tween.tween_property(_sheet, "position", target, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		tween.tween_property(_sheet, "modulate:a", 1.0, 0.14)
	_refresh_hud()


## Rebuild the open panel, for example after a command changed what it shows.
func reopen() -> void:
	if _sheet.visible:
		var scroll := _sheet_body.scroll_vertical
		open_panel(panel_name, panel_arg)
		_sheet_body.set_deferred("scroll_vertical", scroll)


func _previous_panel() -> void:
	if _panel_history.is_empty():
		close_panel()
		return
	var previous: Array = _panel_history.pop_back()
	open_panel(previous[0], previous[1], true)
	if previous[0] == "facility":
		world.select(previous[1])
	_sheet_body.set_deferred("scroll_vertical", previous[2])


func close_panel() -> void:
	_panel_history.clear()
	if _sheet.visible:
		audio.ui("close")
	_sheet.visible = false
	panel_name = ""
	panel_arg = null
	for tab in _tab_buttons:
		_tab_buttons[tab].set_pressed_no_signal(false)
	world.select(0, -1)
	_layout()


func inspect_facility(id: int, focus: bool = false) -> void:
	var facility: Sim.Facility = sim.facilities.get(id)
	if facility == null:
		return
	open_panel("facility", id)
	world.select(id)
	if focus:
		world.look_at_tile(sim.facility_center(facility) + _focus_offset())


## Keep a focused object above the bottom sheet in portrait.
func _focus_offset() -> Vector2:
	if wide:
		return Iso.unproject(Vector2(220, 0) / world.zoom, world.view) - Iso.unproject(Vector2.ZERO, world.view)
	return Iso.unproject(Vector2(0, 190) / world.zoom, world.view) - Iso.unproject(Vector2.ZERO, world.view)


func _on_world_input(event: InputEvent) -> void:
	if world.handle_input(event):
		_world_input.accept_event()


func _on_world_tap(tile: Vector2, facility_id: int, lot: int, target: String) -> void:
	if placing != "":
		_move_ghost_to(tile)
		return
	if facility_id != 0:
		audio.ui("select")
		inspect_facility(facility_id)
	elif lot >= 0:
		audio.ui("select")
		open_panel("lot", lot)
		world.select(0, lot)
	elif target == "bridge":
		audio.ui("select")
		open_panel("bridge")
	elif target.begins_with("project:"):
		open_panel("orders", target.trim_prefix("project:"))
	elif target == "railway":
		open_panel("railway")
	elif target == "platform":
		audio.ui("select")
		open_panel("orders")
	elif _sheet.visible:
		close_panel()


# --- Placement -------------------------------------------------------------------------------

func begin_place(type: String) -> void:
	close_panel()
	placing = type
	place_rot = 0
	world.show_grid = true
	_ghost = Node2D.new()
	var footprint := Polygon2D.new()
	footprint.name = "Footprint"
	_ghost.add_child(footprint)
	var reach := Line2D.new()
	reach.name = "Reach"
	reach.width = 2.0
	reach.default_color = Color(UI.BRASS, 0.8)
	reach.closed = true
	_ghost.add_child(reach)
	var sprite := Sprite2D.new()
	sprite.name = "Body"
	sprite.modulate = Color(1, 1, 1, 0.72)
	_ghost.add_child(sprite)
	world._overlay.add_child(_ghost)
	_place_bar.visible = true
	_ghost_tile = Vector2i(-1, -1)
	_layout()
	var spot := _suggest_spot(type)
	if spot.x >= 0:
		var size: int = sim.data.facilities[type]["size"]
		_move_ghost_to(Vector2(spot) + Vector2.ONE * size * 0.5)
	_update_ghost(true)
	_layout()
	audio.ui("open")


## Move the camera so the ghost sits over a tile.
func _move_ghost_to(tile: Vector2) -> void:
	world.focus += tile - world.screen_to_tile(size_to_world_centre())
	world._update_camera()


## The nearest open spot to the view, near rock for a quarry and in thick forest for a
## forestry camp, so placement starts somewhere that works.
func _suggest_spot(type: String) -> Vector2i:
	var def: Dictionary = sim.data.facilities[type]
	var size: int = def["size"]
	var from: Vector2 = world.screen_to_tile(size_to_world_centre())
	if def.has("preferred_tile"):
		var preferred: Array = def["preferred_tile"]
		from = Vector2(preferred[0], preferred[1])
	elif def.get("needs_rock", false):
		from = WorldGen.ROCK_CENTER + Vector2(0, -3)
	var gather: bool = def.get("kind", "") == "gather"
	var best := Vector2i(-1, -1)
	var best_score := -INF
	var reach := 18
	for y in range(int(from.y) - reach, int(from.y) + reach + 1):
		for x in range(int(from.x) - reach, int(from.x) + reach + 1):
			var tile := Vector2i(x, y)
			var centre := Vector2(tile) + Vector2.ONE * size * 0.5
			var distance := centre.distance_to(from)
			if distance > reach:
				continue
			var score := -distance
			if gather:
				if (x + y) % 2 == 1:
					continue
				# Enough forest is enough: past that, closer to the depot wins.
				score += mini(_trees_in_reach(centre, float(def["radius"])), 45) * 0.4
			if score <= best_score:
				continue
			for turn in 4:
				var rot := (place_rot + turn) % 4
				if sim.placement_error(type, tile, rot) == "":
					best = tile
					best_score = score
					place_rot = rot
					break
	return best


func end_place() -> void:
	placing = ""
	world.show_grid = false
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	_place_bar.visible = false
	_layout()


func _rotate_ghost() -> void:
	place_rot = (place_rot + 1) % 4
	audio.ui("turn")
	_update_ghost(true)


func _ghost_origin() -> Vector2i:
	var size: int = sim.data.facilities[placing]["size"]
	var centre_screen := Vector2(size_to_world_centre())
	var tile := world.screen_to_tile(centre_screen)
	return Vector2i((tile - Vector2.ONE * size * 0.5).round())


func size_to_world_centre() -> Vector2:
	return _place_anchor


func _update_ghost(force: bool = false) -> void:
	if _ghost == null:
		return
	var tile := _ghost_origin()
	if tile == _ghost_tile and not force:
		return
	_ghost_tile = tile
	var def: Dictionary = sim.data.facilities[placing]
	var size: int = def["size"]
	var view := world.view
	var centre := Vector2(tile) + Vector2.ONE * size * 0.5
	_ghost.position = Iso.project(centre, view)
	var body: Sprite2D = _ghost.get_node("Body")
	Bank.apply(body, "%s_t1" % placing, Iso.facing(place_rot, view))
	var error := sim.placement_error(placing, tile, place_rot)
	var cost := int(def["cost"])
	if error == "" and sim.money < cost:
		error = "You need %s" % UI.money(cost)
	var footprint: Polygon2D = _ghost.get_node("Footprint")
	var corners := [Vector2(tile), Vector2(tile.x + size, tile.y), Vector2(tile) + Vector2(size, size), Vector2(tile.x, tile.y + size)]
	var points := PackedVector2Array()
	for corner in corners:
		points.append(Iso.project(corner, view) - _ghost.position)
	footprint.polygon = points
	footprint.color = Color(UI.SAGE, 0.5) if error == "" else Color(UI.CLAY, 0.55)
	body.modulate = Color(1, 1, 1, 0.78) if error == "" else Color(1.0, 0.75, 0.7, 0.6)
	var reach: Line2D = _ghost.get_node("Reach")
	reach.visible = def.get("kind", "") == "gather"
	var note := ""
	if reach.visible:
		var radius := float(def["radius"])
		var ring := PackedVector2Array()
		for n in 48:
			var angle := n / 48.0 * TAU
			ring.append(Iso.project(centre + Vector2(cos(angle), sin(angle)) * radius, view) - _ghost.position)
		reach.points = ring
		note = "%d grown trees in reach. " % _trees_in_reach(centre, radius)
	_place_title.text = "%s · %s" % [def["name"], UI.money(cost)]
	var materials: Dictionary = def.get("materials", {})
	if not materials.is_empty():
		var parts := []
		for item in materials:
			parts.append("%d %s" % [materials[item], Advisor.item_name(sim, item)])
		note += "Haulers will bring %s. " % ", ".join(parts)
	if error != "":
		note = error + "."
		_place_note.add_theme_color_override("font_color", UI.CLAY)
	else:
		_place_note.add_theme_color_override("font_color", UI.MUTED)
		note += "Drag the map to move it."
	_place_note.text = note
	_place_confirm.disabled = error != ""
	_place_confirm.text = "Build"
	_place_bar.size = Vector2(_place_bar.size.x, 0)
	_place_bar.position.y = self.size.y - _margins.w - _place_bar.size.y - 8.0


func _trees_in_reach(centre: Vector2, radius: float) -> int:
	var count := 0
	for y in range(maxi(int(centre.y - radius), 0), mini(int(centre.y + radius) + 1, Sim.H)):
		for x in range(maxi(int(centre.x - radius), 0), mini(int(centre.x + radius) + 1, Sim.W)):
			if sim.tree_growth[y * Sim.W + x] >= 1.0 and Vector2(x + 0.5, y + 0.5).distance_to(centre) <= radius:
				count += 1
	return count


func _confirm_place() -> void:
	var tile := _ghost_origin()
	var id := sim.cmd_place(placing, tile, place_rot)
	if id == 0:
		audio.ui("error")
		return
	audio.ui("place")
	var name: String = sim.data.facilities[placing]["name"]
	end_place()
	toast("%s: construction started. Haulers are bringing materials." % name, "build")
	world.select(id)
	_drain_events()


# --- Commands from panels --------------------------------------------------------------------

func command_feedback(ok: bool, sound: String = "tap") -> void:
	audio.ui(sound if ok else "error")
	_drain_events()
	_refresh_hud()


# --- Cards over the valley -------------------------------------------------------------------

func _open_modal(box: VBoxContainer) -> void:
	_modal = Control.new()
	_modal.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal)
	_modal.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.06, 0.1, 0.1, 0.55)
	_modal.add_child(shade)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var centre := CenterContainer.new()
	_modal.add_child(centre)
	centre.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var card := UI.panel("Paper")
	card.custom_minimum_size.x = minf(size.x - 40.0, 480.0)
	card.add_theme_stylebox_override("panel", UI.box(UI.PAPER, 10, 22.0, Color("#CDBE9C"), 1))
	card.add_child(box)
	centre.add_child(card)
	card.modulate.a = 0.0
	card.create_tween().tween_property(card, "modulate:a", 1.0, 0.25)


func _close_modal() -> void:
	if _modal:
		_modal.queue_free()
		_modal = null
	audio.ui("close")


func show_intro() -> void:
	var box := UI.vbox(12)
	box.add_child(UI.label("Chapter one", "InkMuted", 17))
	box.add_child(UI.label("The Timber Settlement", "InkTitle", 38, true))
	box.add_child(UI.label("The Valley Railway ends at the river. Turn the spruce forest into a working depot, send goods out on the freight and raise the bridge that carries the line onward.", "Ink", 18, true))
	var touch := OS.has_feature("mobile") or DisplayServer.is_touchscreen_available()
	var looking := "Drag to look around, pinch to zoom and tap anything to see what it is doing." if touch else \
		"Drag to look around, scroll to zoom, Q and E turn the view. Click anything to see what it is doing."
	for line in [["goal", "Follow the goal card. Show me points the way."],
			["build", "Place buildings from Build. Your workers haul the materials and build on their own."],
			["train", "The freight calls once a day. Goods for your orders wait on the platform and are paid for when it leaves."],
			["locate", looking]]:
		var row := UI.hbox(12)
		var icon := UI.icon_image(line[0], 28, Color("#8A5A1E"))
		icon.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(icon)
		var text := UI.label(line[1], "Ink", 17, true)
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
		box.add_child(row)
	var begin := UI.button("Begin", "Primary")
	begin.pressed.connect(_close_modal)
	box.add_child(begin)
	_open_modal(box)


func _show_chapter_complete(number: int) -> void:
	var depot := sim
	var chapter: Dictionary = sim.data.chapters[number - 1]
	close_panel()
	var tile := WorldView.BRIDGE_CENTRE
	for contract: Dictionary in sim.data.contracts:
		if int(contract.get("finish_chapter", 0)) == number:
			tile = sim.contract_site_pos(contract)
			break
	world.look_at_tile(WorldView.BRIDGE_CENTRE if number == sim.data.chapters.size() else tile, 0.9)
	autosave_requested.emit()
	await get_tree().create_timer(1.2 if number == sim.data.chapters.size() else 2.0).timeout
	if _modal or attract or depot != sim:
		return
	var box := UI.vbox(10)
	var last := number == sim.data.chapters.size()
	box.add_child(UI.label("Campaign complete" if last else "Chapter %d complete" % number, "InkMuted", 17))
	box.add_child(UI.label(chapter["finale"], "InkTitle", 34, true))
	box.add_child(UI.label(chapter["complete_text"], "Ink", 17, true))
	var stats := UI.vbox(3)
	var clock_label := "Play time since update" if partial_play_time else "Play time"
	for line in [[clock_label, UI.duration(play_seconds)], ["Valley time", UI.duration(sim.time)], ["Earned", UI.money(sim.earned_total)],
			["Workers", str(sim.workers.size())], ["Orders filled", str(sim.full_orders)]]:
		var row := UI.hbox(8)
		row.add_child(UI.label(line[0], "InkMuted", 16))
		row.add_child(UI.spacer())
		row.add_child(UI.label(line[1], "Ink", 17))
		stats.add_child(row)
	box.add_child(stats)
	if last:
		var shed := UI.button("Visit the locomotive shed", "Primary", "train")
		shed.pressed.connect(func(): _close_modal(); open_panel("railway"))
		box.add_child(shed)
	var keep := UI.button("Keep building" if last else "Continue to " + String(sim.data.chapters[number]["title"]), "" if last else "Primary")
	keep.pressed.connect(_close_modal)
	box.add_child(keep)
	_open_modal(box)
	audio.ui("fanfare")
