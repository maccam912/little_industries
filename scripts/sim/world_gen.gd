extends RefCounted
## Lays out the valley: the river, the unfinished railway, the depot clearing, the forest,
## the rock outcrop and the Riverbend lots. Everything derives from the seed.

const W := 64
const H := 64

const GRASS := 0
const WATER := 1
const ROCK := 2
const TRACK := 3
const PLATFORM := 4

const TRACK_Y := 36
const RAILHEAD_X := 44
const BRIDGE_X0 := 45
const BRIDGE_X1 := 51
const PLATFORM_RECT := Rect2i(24, 34, 8, 2)
const STATION_TILE := Vector2i(22, 34)
const WAREHOUSE_TILE := Vector2i(26, 29)
const CAMPFIRE := Vector2(31.5, 31.5)
const BRIDGE_SITE := Vector2(44.5, 35.4)
const DEPOT_CENTER := Vector2(28.0, 32.0)
const VILLAGE_CENTER := Vector2(39.0, 28.5)
const ROCK_CENTER := Vector2(29.0, 45.0)
const WELL_TILE := Vector2i(38, 28)

## Riverbend lots. Lot 0 stands when the game begins. Doors face +y, toward the railway.
const LOTS := [
	{"tile": Vector2i(35, 30), "size": 2, "sprite": "cottage_b"},
	{"tile": Vector2i(39, 30), "size": 2, "sprite": "cottage_a"},
	{"tile": Vector2i(35, 26), "size": 2, "sprite": "cottage_a"},
	{"tile": Vector2i(39, 24), "size": 3, "sprite": "hall"},
	{"tile": Vector2i(43, 28), "size": 2, "sprite": "cottage_c"},
]


static func river_center(y: float) -> float:
	var meander := 48.5 + 1.7 * sin(y * 0.21) + 1.1 * sin(y * 0.093 + 1.3)
	var blend := smoothstep(2.0, 10.0, absf(y - (TRACK_Y + 0.5)))
	return lerpf(48.5, meander, blend)


static func river_half_width(y: float) -> float:
	return 2.35 + 0.35 * sin(y * 0.31 + 0.7)


static func generate(seed_value: int) -> Dictionary:
	var noise := FastNoiseLite.new()
	noise.seed = seed_value
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.085
	var rocks := FastNoiseLite.new()
	rocks.seed = seed_value + 71
	rocks.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	rocks.frequency = 0.21
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var terrain := PackedByteArray()
	terrain.resize(W * H)
	var reserved := PackedByteArray()
	reserved.resize(W * H)
	var tree_growth := PackedFloat32Array()
	tree_growth.resize(W * H)
	tree_growth.fill(-1.0)
	var tree_kind := PackedByteArray()
	tree_kind.resize(W * H)

	for y in H:
		for x in W:
			var i := y * W + x
			var centre := Vector2(x + 0.5, y + 0.5)
			var kind := GRASS
			if absf(centre.x - river_center(centre.y)) < river_half_width(centre.y):
				kind = WATER
			elif y == TRACK_Y and x <= RAILHEAD_X:
				kind = TRACK
			elif PLATFORM_RECT.has_point(Vector2i(x, y)):
				kind = PLATFORM
			else:
				var away := centre.distance_to(ROCK_CENTER)
				if away < 6.5 and rocks.get_noise_2d(x, y) * 0.5 + (1.0 - away / 5.2) > 0.36 and y > TRACK_Y + 4:
					kind = ROCK
			terrain[i] = kind
			if x < 2 or y < 2 or x >= W - 2 or y >= H - 2:
				reserved[i] = 1
			if absi(y - TRACK_Y) <= 1:
				reserved[i] = 1

	for tile in [STATION_TILE, STATION_TILE + Vector2i(1, 0), STATION_TILE + Vector2i(0, 1), STATION_TILE + Vector2i(1, 1)]:
		reserved[tile.y * W + tile.x] = 1
	for y in range(PLATFORM_RECT.position.y - 1, PLATFORM_RECT.end.y):
		for x in range(PLATFORM_RECT.position.x - 1, PLATFORM_RECT.end.x + 1):
			reserved[y * W + x] = 1
	for lot in LOTS:
		for dy in range(-1, lot["size"] + 1):
			for dx in range(-1, lot["size"] + 1):
				reserved[(lot["tile"].y + dy) * W + lot["tile"].x + dx] = 1
	reserved[WELL_TILE.y * W + WELL_TILE.x] = 1
	reserved[int(CAMPFIRE.y) * W + int(CAMPFIRE.x)] = 1
	for y in range(TRACK_Y - 3, TRACK_Y + 3):
		for x in range(BRIDGE_X0 - 4, BRIDGE_X0 + 1):
			reserved[y * W + x] = 1

	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			if terrain[i] != GRASS or reserved[i] == 1 and absi(y - TRACK_Y) <= 1:
				continue
			var centre := Vector2(x + 0.5, y + 0.5)
			var forest := maxf(smoothstep(26.0, 19.0, centre.y), smoothstep(16.0, 9.0, centre.x))
			forest = maxf(forest, smoothstep(45.0, 51.0, centre.y) * 0.9)
			if centre.x > river_center(centre.y) + 3.5:
				forest = maxf(forest, 0.8)
			forest -= smoothstep(13.5, 8.0, centre.distance_to(DEPOT_CENTER)) * 1.2
			forest -= smoothstep(8.0, 5.0, centre.distance_to(VILLAGE_CENTER)) * 1.2
			forest -= smoothstep(7.5, 5.0, centre.distance_to(ROCK_CENTER)) * 1.2
			forest -= smoothstep(4.2, 2.8, absf(centre.x - river_center(centre.y))) * 0.6
			forest -= smoothstep(3.0, 1.5, absf(centre.y - (TRACK_Y + 0.5))) * 1.5
			var chance := clampf(forest * 0.78 + noise.get_noise_2d(x, y) * 0.32, 0.0, 0.82)
			var lone := 0.018 if reserved[i] == 0 else 0.0
			var roll := rng.randf()
			if roll < chance:
				tree_growth[i] = 1.0 if rng.randf() < 0.86 else rng.randf_range(0.2, 0.9)
				tree_kind[i] = rng.randi_range(0, 3)
			elif roll < chance + lone:
				tree_growth[i] = 1.0
				tree_kind[i] = rng.randi_range(4, 5)
			else:
				rng.randf()
				rng.randi()

	return {
		"terrain": terrain, "reserved": reserved, "tree_growth": tree_growth, "tree_kind": tree_kind,
	}
