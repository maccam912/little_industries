extends SceneTree
## Screenshots the real main scene after scripted play, for reviewing layout and art.
## Run windowed, for example:
##   godot --path . --resolution 540x960 --script res://tests/ui_shot.gd -- OUT.png MINUTES PANEL [DEPOT.cfg]
## PANEL is one of: title, intro, none, pause, settings, build, production, orders, stock, valley,
## workers, bridge, orders:CONTRACT, facility:TYPE, supply:ITEM, place:TYPE, lot:INDEX.

const Bot = preload("res://scripts/sim/bot.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://ui.png"
	var minutes := float(args[1]) if args.size() > 1 else 0.0
	var panel := args[2] if args.size() > 2 else "none"
	var data := root.get_node("LocalData")
	var sandbox := OS.get_temp_dir().path_join("li-shot-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(sandbox)
	data.directory = sandbox
	data.load_settings()
	var resume := args.size() > 3
	if resume and DirAccess.copy_absolute(args[3], sandbox.path_join("depot.cfg")) != OK:
		push_error("Cannot open the supplied depot.")
		quit(1)
		return
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var main := current_scene
	if panel != "title":
		main.get_node("%Continue" if resume else "%NewGame").pressed.emit()
		var game: Control = main.get_node("%GameScreen")
		if panel != "intro":
			game._close_modal()
		var bot := Bot.new(game.sim)
		bot.quiet = true
		for i in int(minutes * 600):
			game.sim.tick()
			bot.step()
			game.sim.events.clear()
		await _frames(4)
		var parts := panel.split(":")
		match parts[0]:
			"none", "intro":
				pass
			"pause":
				game.menu_requested.emit()
			"settings":
				game.menu_requested.emit()
				main._open_settings()
			"facility":
				for facility in game.sim.facilities.values():
					if facility.type == parts[1]:
						game.inspect_facility(facility.id, true)
						break
			"supply":
				game.open_panel("supply", parts[1])
			"place":
				game.begin_place(parts[1])
			"orders" when parts.size() > 1:
				game.open_panel("orders", parts[1])
			"lot":
				game.open_panel("lot", int(parts[1]))
			_:
				game.open_panel(parts[0])
	await _frames(45)
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("saved ", out, " ", image.get_size())
	for filename in DirAccess.get_files_at(sandbox):
		DirAccess.remove_absolute(sandbox.path_join(filename))
	DirAccess.remove_absolute(sandbox)
	var game: Control = main.get_node("%GameScreen")
	game.suspended = true
	game.audio.silence()
	main.queue_free()
	await create_timer(0.6).timeout
	quit()


func _frames(count: int) -> void:
	for i in count:
		await process_frame
