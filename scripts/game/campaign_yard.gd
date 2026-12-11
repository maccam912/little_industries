extends RefCounted
## Map furniture and rail traffic added by the regional contracts. All positions
## and commissioning decisions originate in the simulation, including return cargo.
const Sim = preload("res://scripts/sim/sim.gd")
const Iso = preload("res://scripts/game/iso.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const Track = preload("res://scripts/game/branch_track.gd")
const RailTraffic = preload("res://scripts/sim/rail_traffic.gd")
const WorldGen = preload("res://scripts/sim/world_gen.gd")

var sim: Sim
var objects: Node2D
var flat: Node2D
var landmarks := {}
var street_lights := []
var region_focus := {}
var regional_contracts := {}
var branch_track: Node2D
var branch_engine: Node2D
var branch_wagon: Node2D
var branch_loads := []
var branch_heading := -1
var last_branch_tile := Vector2.ZERO
var last_smoke := 0.0


func _init(target: Sim, object_layer: Node2D, flat_layer: Node2D) -> void:
	sim = target
	objects = object_layer
	flat = flat_layer
	for contract: Dictionary in sim.data.contracts:
		var chapter := int(contract.get("chapter", 1))
		if contract["type"] == "project" and chapter > 1:
			if not regional_contracts.has(chapter):
				regional_contracts[chapter] = []
			regional_contracts[chapter].append(contract)


func _anchor(name: String, facing: int) -> Node2D:
	var node := Node2D.new()
	var sprite := Bank.make(name, facing)
	sprite.name = "Body"
	node.add_child(sprite)
	objects.add_child(node)
	return node


func refresh(view: int) -> void:
	if not sim.chapter_done:
		return
	var facing := Iso.facing(0, view)
	for chapter in range(2, 6):
		if chapter > sim.chapter_number():
			continue
		var stage := sim.project_stage(chapter)
		var selected := ""
		var active := false
		var last_complete := ""
		for contract: Dictionary in regional_contracts.get(chapter, []):
			var order: Sim.Order = sim.orders[contract["id"]]
			if order.done:
				last_complete = contract["id"]
			if order.active or (selected.is_empty() and order.unlocked and not order.done):
				selected = contract["id"]
				active = order.active
			if order.active:
				break
		region_focus[chapter] = selected if not selected.is_empty() else last_complete
		if not active and stage == 0 and selected.is_empty():
			continue
		if chapter == 5 and (stage == 0 or sim.locomotive_commissioned or sim.trial_service):
			if landmarks.has(chapter):
				landmarks[chapter].visible = false
			continue
		var at := sim.regional_site(chapter) + Vector2(0, -1.5)
		var model := "site_3" if active else "stakes"
		var rotation := facing
		if chapter == 5:
			for workshop: Sim.Facility in sim.facilities.values():
				if workshop.type == "engine_works" and workshop.built:
					at = sim.facility_center(workshop) + Iso.turn(Vector2(0.0, 0.66), workshop.rot)
					rotation = Iso.facing(workshop.rot, view)
					break
			# Erection bed, running gear, boiler, cab, then the complete locomotive.
			model = ["", "erection_bed", "engine_frames", "valley_engine_1", "valley_engine_2",
				"valley_engine_3", "valley_engine_4"][clampi(stage, 0, 6)]
		elif stage > 0:
			var family: String = {2: "siding", 3: "market", 4: "power"}[chapter]
			model = "region_%s_%d" % [family, stage]
			if chapter == 3 and stage == 2 and sim.flags.has("orchard_exchange"):
				model = "region_market_cider"
			if chapter == 4 and stage == 3 and sim.flags.has("lighting"):
				model = "region_power_lighting"
		var node: Node2D = landmarks.get(chapter)
		if node == null:
			node = _anchor(model, rotation)
			landmarks[chapter] = node
		var key := "%s/%d" % [model, rotation]
		if node.get_meta("frame", "") != key:
			Bank.apply(node.get_node("Body"), model, rotation)
			node.set_meta("frame", key)
		node.visible = true
		node.position = Iso.project(at, view)
	if sim.flags.has("lighting"):
		if street_lights.is_empty():
			for spot: Vector2 in [Vector2(37.5, 29.4), Vector2(41.4, 24.8), Vector2(40.6, 29.8)]:
				var lamp := _anchor("grid_lamp", facing)
				lamp.set_meta("tile", spot)
				street_lights.append(lamp)
		for lamp: Node2D in street_lights:
			Bank.apply(lamp.get_node("Body"), "grid_lamp", facing)
			lamp.position = Iso.project(lamp.get_meta("tile"), view)
	if sim.flags.has("siding") and branch_track == null:
		branch_track = Track.new()
		flat.add_child(branch_track)
		branch_engine = _anchor("branch_engine", facing)
		branch_wagon = _anchor("branch_hopper", facing)
		for i in 3:
			var cargo := Sprite2D.new()
			branch_wagon.add_child(cargo)
			branch_loads.append(cargo)
	if branch_track and branch_heading != view:
		branch_heading = view
		branch_track.reproject(view, sim.regional_site(2).x)
		Bank.apply(branch_engine.get_node("Body"), "branch_engine", facing)
		Bank.apply(branch_wagon.get_node("Body"), "branch_hopper", facing)


func tick_branch(view: int, delta: float, puffs: Node2D, engine_x: float) -> void:
	if not branch_engine:
		return
	var east := sim.regional_site(2).x
	var engine_tile := RailTraffic.branch_point(engine_x, east)
	var wagon_tile := RailTraffic.branch_point(engine_x - RailTraffic.BRANCH_WAGON_OFFSET, east)
	branch_engine.position = Iso.project(engine_tile, view)
	branch_wagon.position = Iso.project(wagon_tile, view)
	var load_items := []
	for item in sim.branch_cargo:
		if int(sim.branch_cargo[item]) > 0:
			load_items.append(item)
	var count := 0
	for amount in sim.branch_cargo.values():
		count += int(amount)
	var shown := mini(3, count)
	for i in branch_loads.size():
		var sprite: Sprite2D = branch_loads[i]
		sprite.visible = i < shown
		if sprite.visible:
			Bank.apply(sprite, "carry_" + str(load_items[i % load_items.size()]), Iso.facing(0, view))
			sprite.position = Iso.project(wagon_tile + Vector2((i - (shown - 1) * 0.5) * 0.35, 0), view, 0.62) - branch_wagon.position
	last_smoke -= delta
	if last_smoke <= 0 and engine_tile.distance_squared_to(last_branch_tile) > 0.012:
		puffs.add(Iso.project(engine_tile + Vector2(.49, 0), view, 1.04), Color(.88, .86, .78, .66), 3.4, Vector2(3, -17), 1.55)
		last_branch_tile = engine_tile
		last_smoke = 0.32


func hit(local: Vector2, hit_test: Callable) -> String:
	for chapter in landmarks:
		var node: Node2D = landmarks[chapter]
		if node.visible and hit_test.call(node.get_node("Body"), local):
			var contract_id: String = region_focus.get(chapter, "")
			if contract_id != "":
				return "project:" + contract_id
			return "railway"
	for node: Node2D in [branch_engine, branch_wagon]:
		if node and hit_test.call(node.get_node("Body"), local):
			return "railway"
	return ""
