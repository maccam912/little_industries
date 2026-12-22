extends Node
## Plays the valley ambience and places short cues at the work that produced them.

const WorldGen = preload("res://scripts/sim/world_gen.gd")
const Sim = preload("res://scripts/sim/sim.gd")
const DIRECTORY := "res://assets/audio/"
const VOICES := 14
const DB_PER_TILE := 1.35
const SILENT_DB := -72.0
const FADE_DB_PER_SECOND := 90.0

## Cue settings: volume in dB and the shortest gap between two plays, in seconds. The
## volumes balance the measured loudness of each generated file, so work sounds sit
## softly under the valley and the freight's whistle carries.
const CUES := {
	"axe_chop": [-13.0, 0.16], "tree_fall": [-5.0, 0.6], "hammer": [-11.0, 0.14],
	"saw_hand": [-17.0, 0.5], "saw_steam": [-18.0, 0.7], "workshop": [-17.0, 0.5],
	"pick": [-5.0, 0.25], "chisel": [-10.0, 0.25], "mallet": [-9.0, 0.3], "steam_puff": [-22.0, 0.8],
	"drop_wood": [-17.0, 0.22], "drop_stone": [-16.0, 0.22], "load_wagon": [-12.0, 0.2],
	"train_whistle": [-10.0, 2.0], "train_arrive": [-7.0, 3.0], "train_depart": [-6.0, 3.0],
	"works_whistle": [-10.0, 2.5],
	"ui_tap": [-12.0, 0.04], "ui_open": [-13.0, 0.08], "ui_close": [-14.0, 0.08], "ui_place": [-7.0, 0.1],
	"ui_error": [-10.0, 0.2], "ui_turn": [-11.0, 0.1], "stamp": [-3.0, 0.1], "coins": [-8.0, 0.3],
	"paper": [-11.0, 0.5], "bell": [-8.0, 0.5], "build_done": [-6.0, 0.4], "demolish": [0.0, 0.3],
	"hire": [-8.0, 0.3], "celebration": [-3.0, 5.0],
	"hot_iron": [-10.0, 0.7], "furnace": [-2.0, 1.8], "rollers": [-16.0, 1.5],
	"grain_mill": [-15.0, 1.5], "fruit_press": [-1.0, 1.4], "loom": [-7.0, 1.1],
	"machine_lathe": [0.0, 1.6], "dynamo": [0.0, 1.8], "drop_iron": [-12.0, 0.3],
}
const UI_CUES := {
	"tap": "ui_tap", "select": "ui_tap", "open": "ui_open", "close": "ui_close", "turn": "ui_turn",
	"place": "ui_place", "error": "ui_error", "stamp": "stamp", "coin": "coins", "hire": "hire",
	"demolish": "demolish", "fanfare": "celebration",
}
const WORK_CUES := {
	"workshop": "workshop", "quarry": "pick", "stoneyard": "chisel", "framing": "mallet",
	"mine": "pick", "kiln": "furnace", "furnace": "furnace", "forge": "hot_iron",
	"rolling_mill": "rollers", "flour_mill": "grain_mill", "press": "fruit_press",
	"weaving_shed": "loom", "glassworks": "furnace", "wireworks": "rollers",
	"machine_shop": "machine_lathe", "electrical_works": "dynamo", "boiler_shop": "hot_iron",
	"engine_works": "machine_lathe", "recycling_plant": "furnace",
}
const STONE := ["stone", "blocks", "ore", "coal", "limestone", "copper_ore", "bricks"]
const METAL := ["iron", "billets", "steel", "rails", "axles", "wheelsets", "wheels", "fishplates",
	"fasteners", "plates", "bearings", "steel_beams", "motors", "boiler", "steel_gears", "tools",
	"tubes", "rivets", "rods", "brakes", "couplers", "copper", "pumps", "chassis", "turbines"]

class WorldVoice extends AudioStreamPlayer2D:
	var tile := Vector2.ZERO
	var base_db := 0.0
	var facility_id := 0

var world: Node2D
var speed := 1.0
var _streams := {}
var _pool: Array[WorldVoice] = []
var _flat: Array[AudioStreamPlayer] = []
var _last := {}
var _valley: AudioStreamPlayer
var _river: AudioStreamPlayer
var _scheduled := []
var _now := 0.0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for i in VOICES:
		var player := WorldVoice.new()
		# The 2D player pans. We handle distance in tiles across all screen shapes and facings.
		player.max_distance = 100000.0
		player.attenuation = 0.0
		player.panning_strength = 0.7
		add_child(player)
		_pool.append(player)
	for i in 4:
		var player := AudioStreamPlayer.new()
		add_child(player)
		_flat.append(player)
	_valley = AudioStreamPlayer.new()
	_river = AudioStreamPlayer.new()
	add_child(_valley)
	add_child(_river)


func _exit_tree() -> void:
	silence()


## Stop and release every voice so no playback outlives the scene.
func silence() -> void:
	for child in get_children():
		if child is AudioStreamPlayer or child is AudioStreamPlayer2D:
			child.stop()
			child.stream = null


func setup(target: Node2D) -> void:
	world = target
	_scheduled.clear()
	_last.clear()
	for player in _pool:
		player.stop()


func _stream(cue: String) -> AudioStream:
	if not _streams.has(cue):
		var path := DIRECTORY + cue + ".mp3"
		_streams[cue] = load(path) if ResourceLoader.exists(path) else null
	return _streams[cue]


func play_ambience() -> void:
	for pair in [[_valley, "amb_valley"], [_river, "amb_river"]]:
		var player: AudioStreamPlayer = pair[0]
		var stream := _stream(pair[1])
		if stream == null or player.playing:
			continue
		if stream is AudioStreamMP3:
			stream.loop = true
		player.stream = stream
		player.volume_db = -60.0
		player.play()


func _process(delta: float) -> void:
	_now += delta
	if world == null or world.sim == null:
		return
	for player in _pool:
		if player.playing:
			_update_voice(player, delta)
	# The valley bed is always there; the river swells as the camera nears the water.
	var centre: Vector2 = world.focus
	var to_river := absf(centre.x - WorldGen.river_center(centre.y))
	var zoom_db := _zoom_db()
	var valley_target := -15.0
	var river_target := clampf(-9.0 - to_river * 1.1, -40.0, -9.0) + zoom_db * 0.6
	_valley.volume_db = move_toward(_valley.volume_db, valley_target, delta * 20.0)
	_river.volume_db = move_toward(_river.volume_db, river_target, delta * 20.0)
	if not _scheduled.is_empty():
		var time: float = world.sim.time
		for entry in _scheduled.duplicate():
			if time >= entry[0]:
				_scheduled.erase(entry)
				play_at(entry[1], entry[2])


func _zoom_db() -> float:
	return linear_to_db(world.zoom) * 0.85


func _volume_at(tile: Vector2, base_db: float) -> float:
	var distance: float = world.focus.distance_to(tile)
	return clampf(base_db + _zoom_db() - DB_PER_TILE * distance, SILENT_DB, 0.0)


func _update_voice(player: WorldVoice, delta: float) -> void:
	player.position = world.tile_to_screen(player.tile)
	var target := _volume_at(player.tile, player.base_db)
	if player.facility_id != 0:
		var facility: Sim.Facility = world.sim.facilities.get(player.facility_id)
		if speed <= 0.0 or facility == null or facility.status != Sim.Status.WORKING:
			target = SILENT_DB
	player.volume_db = move_toward(player.volume_db, target, FADE_DB_PER_SECOND * delta)
	if player.volume_db <= SILENT_DB:
		player.stop()


func _ready_to_play(cue: String, key: String = "") -> bool:
	if not CUES.has(cue) or _stream(cue) == null:
		return false
	var tag := key if key != "" else cue
	var gap: float = CUES[cue][1]
	if _now - float(_last.get(tag, -100.0)) < gap:
		return false
	_last[tag] = _now
	return true


## Play a cue at a tile in the world.
func play_at(cue: String, tile: Vector2, key: String = "", extra_db: float = 0.0, facility_id: int = 0) -> void:
	if world == null or not CUES.has(cue):
		return
	var base_db: float = CUES[cue][0] + extra_db
	var volume := _volume_at(tile, base_db)
	if volume <= SILENT_DB:
		return
	var source_key := key if not key.is_empty() else "%s:%s" % [cue, Vector2i(tile.floor())]
	if not _ready_to_play(cue, source_key):
		return
	var stream := _stream(cue)
	if facility_id != 0:
		for active in _pool:
			if active.playing and active.facility_id == facility_id and active.stream == stream:
				return
	var player := _free_voice(volume)
	if player == null:
		return
	player.stream = stream
	player.tile = tile
	player.base_db = base_db
	player.facility_id = facility_id
	player.position = world.tile_to_screen(tile)
	player.volume_db = volume
	player.pitch_scale = _rng.randf_range(0.93, 1.07)
	player.play()


## Play a cue without a place: interface sounds and big moments.
func play(cue: String, extra_db: float = 0.0) -> void:
	if not _ready_to_play(cue):
		return
	var player: AudioStreamPlayer = null
	for candidate in _flat:
		if not candidate.playing:
			player = candidate
			break
	if player == null:
		player = _flat[0]
	player.stream = _stream(cue)
	player.volume_db = CUES[cue][0] + extra_db
	player.pitch_scale = _rng.randf_range(0.97, 1.03)
	player.play()


func ui(name: String) -> void:
	if UI_CUES.has(name):
		play(UI_CUES[name])


func whistle(works_engine: bool) -> void:
	play("works_whistle" if works_engine else "train_whistle")


func _free_voice(volume: float) -> WorldVoice:
	var quietest: WorldVoice = _pool[0]
	for player in _pool:
		if not player.playing:
			return player
		if player.volume_db < quietest.volume_db:
			quietest = player
	return quietest if volume > quietest.volume_db + 9.0 else null


func on_event(event: Dictionary) -> void:
	match event["type"]:
		"chop":
			play_at("axe_chop", event["pos"])
		"tree_fall":
			play_at("tree_fall", event["pos"])
		"hammer":
			play_at("hammer", event["pos"])
		"work":
			var key := "work:%d" % event["facility"]
			match event["kind"]:
				"sawmill":
					play_at("saw_steam" if event["tier"] >= 2 else "saw_hand", event["pos"], key, 0.0, event["facility"])
					if event["tier"] >= 2:
						play_at("steam_puff", event["pos"], key + "s", 0.0, event["facility"])
				_:
					if WORK_CUES.has(event["kind"]):
						play_at(WORK_CUES[event["kind"]], event["pos"], key, 0.0, event["facility"])
		"drop":
			if event["dst"] in ["store", "stage", "site"]:
				var cue := "drop_wood"
				if event["item"] in STONE:
					cue = "drop_stone"
				elif event["item"] in METAL:
					cue = "drop_iron"
				play_at(cue, event["pos"])
		"loaded":
			play_at("load_wagon", Vector2(28.0, 36.5))
		"train_coming":
			whistle(world.sim.locomotive_commissioned or world.sim.trial_service)
			_scheduled.append([world.sim.time + 5.5, "train_arrive", Vector2(27.0, 36.5)])
		"train_left":
			play_at("train_depart", Vector2(27.0, 36.5), "", 3.0)
			if event["total"] > 0:
				play("coins")
		"built", "upgraded", "lot_built":
			play_at("build_done", event["pos"], "", 2.0)
		"bridge_stage":
			play("bell")
			play_at("build_done", Vector2(48.5, 36.5), "", 4.0)
		"chapter_done":
			play("train_whistle")
		"goal_done":
			play("bell", -2.0)
		"contract_done":
			play("coins")
		"telegram_new":
			play("bell", -4.0)
		"customer_offer":
			play("paper")
		"telegram_filled":
			play("bell", -2.0)
		"order_new":
			if world.sim.time > 1.0:
				play("paper")
		"hired":
			play_at("hire", event["pos"], "", 4.0)
		"demolished":
			play("demolish")
		"wagon_added":
			play("coins")
