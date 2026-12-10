extends SceneTree
## Renders the world after a stretch of scripted play and saves a screenshot.
## Run windowed: godot --path . --resolution 540x960 --script res://tests/render_shot.gd -- OUT.png MINUTES VIEW ZOOM FX FY

const Sim = preload("res://scripts/sim/sim.gd")
const Bot = preload("res://scripts/sim/bot.gd")
const WorldView = preload("res://scripts/game/world_view.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://shot.png"
	var minutes := float(args[1]) if args.size() > 1 else 10.0
	var view := int(args[2]) if args.size() > 2 else 0
	var zoom := float(args[3]) if args.size() > 3 else 1.0
	var sim := Sim.new()
	sim.new_game(7)
	var bot := Bot.new(sim)
	for i in int(minutes * 600):
		sim.tick()
		bot.step()
		sim.events.clear()
	var backdrop := ColorRect.new()
	backdrop.color = Color("#263C3C")
	backdrop.size = Vector2(4000, 4000)
	root.add_child(backdrop)
	var world := WorldView.new()
	root.add_child(world)
	world.screen_size = root.get_visible_rect().size
	world.setup(sim)
	world.view = view
	world.set_view(view)
	if args.size() > 5:
		world.look_at_tile(Vector2(float(args[4]), float(args[5])), zoom)
	else:
		world.look_at_tile(world.focus, zoom)
	for i in 50:
		sim.tick()
		bot.step()
		for event in sim.events:
			world.show_event(event)
		sim.events.clear()
		world.before_tick()
		await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	image.save_png(out)
	print("saved ", out, " ", image.get_size())
	quit()
