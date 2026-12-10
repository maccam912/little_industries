extends Node
## Plays the valley's sound: two ambience beds and short cues placed where the work
## happens on screen. Cues fade with zoom, skip when off screen, and are rate-limited so
## fast speeds stay pleasant. Missing sound files are skipped, so the game runs without them.

const WorldGen = preload("res://scripts/sim/world_gen.gd")
const DIRECTORY := "res://assets/audio/"
const VOICES := 14

## Cue settings: volume in dB and the shortest gap between two plays, in seconds. The
## volumes balance the measured loudness of each generated file, so work sounds sit
## softly under the valley and the freight's whistle carries.
const CUES := {
	"axe_chop": [-13.0, 0.16], "tree_fall": [-5.0, 0.6], "hammer": [-11.0, 0.14],
	"saw_hand": [-17.0, 0.5], "saw_steam": [-18.0, 0.7], "workshop": [-17.0, 0.5],
	"pick": [-5.0, 0.25], "chisel": [-10.0, 0.25], "mallet": [-9.0, 0.3], "steam_puff": [-22.0, 0.8],
	"drop_wood": [-17.0, 0.22], "drop_stone": [-16.0, 0.22], "load_wagon": [-12.0, 0.2],
	"train_whistle": [-10.0, 2.0], "train_arrive": [-7.0, 3.0], "train_depart": [-6.0, 3.0],
	"ui_tap": [-12.0, 0.04], "ui_open": [-13.0, 0.08], "ui_close": [-14.0, 0.08], "ui_place": [-7.0, 0.1],
	"ui_error": [-10.0, 0.2], "ui_turn": [-11.0, 0.1], "stamp": [-3.0, 0.1], "coins": [-8.0, 0.3],
	"paper": [-11.0, 0.5], "bell": [-8.0, 0.5], "build_done": [-6.0, 0.4], "demolish": [0.0, 0.3],
	"hire": [-8.0, 0.3], "celebration": [-3.0, 5.0],
}
const UI_CUES := {
	"tap": "ui_tap", "select": "ui_tap", "open": "ui_open", "close": "ui_close", "turn": "ui_turn",
	"place": "ui_place", "error": "ui_error", "stamp": "stamp", "coin": "coins", "hire": "hire",
	"demolish": "demolish", "fanfare": "celebration",
}
const WORK_CUES := {"workshop": "workshop", "quarry": "pick", "stoneyard": "chisel", "framing": "mallet"}
const STONE := ["stone", "blocks"]

var world: Node2D
var speed := 1.0
var _streams := {}
var _pool: Array[AudioStreamPlayer2D] = []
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
		var player := AudioStreamPlayer2D.new()
		player.max_distance = 1500.0
		player.attenuation = 1.2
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
	# The valley bed is always there; the river swells as the camera nears the water.
	var centre: Vector2 = world.screen_to_tile(world.screen_size * 0.5)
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
	return 20.0 * log(clampf(world.zoom, 0.25, 1.3)) / log(10.0) * 0.85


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
func play_at(cue: String, tile: Vector2, key: String = "", extra_db: float = 0.0) -> void:
	if world == null:
		return
	var screen: Vector2 = world.tile_to_screen(tile)
	var bounds := Rect2(Vector2.ZERO, world.screen_size).grow(world.screen_size.x * 0.25)
	if not bounds.has_point(screen):
		return
	if not _ready_to_play(cue, key):
		return
	var player := _free_voice()
	if player == null:
		return
	player.stream = _stream(cue)
	player.position = screen
	player.volume_db = CUES[cue][0] + _zoom_db() + extra_db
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


func _free_voice() -> AudioStreamPlayer2D:
	for player in _pool:
		if not player.playing:
			return player
	return null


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
					play_at("saw_steam" if event["tier"] >= 2 else "saw_hand", event["pos"], key)
					if event["tier"] >= 2:
						play_at("steam_puff", event["pos"], key + "s")
				_:
					if WORK_CUES.has(event["kind"]):
						play_at(WORK_CUES[event["kind"]], event["pos"], key)
		"drop":
			if event["dst"] in ["store", "stage", "site"]:
				play_at("drop_stone" if event["item"] in STONE else "drop_wood", event["pos"])
		"loaded":
			play_at("load_wagon", Vector2(28.0, 36.5))
		"train_coming":
			play("train_whistle")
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
		"order_new":
			if world.sim.time > 1.0:
				play("paper")
		"hired":
			play_at("hire", event["pos"], "", 4.0)
		"demolished":
			play("demolish")
		"wagon_added":
			play("coins")
