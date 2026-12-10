extends RefCounted
## The shared projection between tile space and the screen.
##
## Tile space: x runs down-right, y runs down-left and z is height, all in tiles.
## The four snap views turn the valley a quarter turn at a time around its centre.
## A tile is drawn 64 units wide and 32 tall. One tile of height rises 39.2 units.

const HALF_W := 32.0
const HALF_H := 16.0
const Z_UNIT := 39.19
const CENTRE := Vector2(32.0, 32.0)
const VIEW_NAMES := ["Northeast", "Southeast", "Southwest", "Northwest"]


static func turn(offset: Vector2, turns: int) -> Vector2:
	match posmod(turns, 4):
		1: return Vector2(-offset.y, offset.x)
		2: return -offset
		3: return Vector2(offset.y, -offset.x)
	return offset


static func project(tile: Vector2, view: int, z: float = 0.0) -> Vector2:
	var r := turn(tile - CENTRE, view)
	return Vector2((r.x - r.y) * HALF_W, (r.x + r.y) * HALF_H - z * Z_UNIT)


static func unproject(point: Vector2, view: int) -> Vector2:
	var a := point.x / HALF_W
	var b := point.y / HALF_H
	return CENTRE + turn(Vector2((a + b) * 0.5, (b - a) * 0.5), -view)


## The sprite facing for something placed with rotation `rot`, seen from `view`.
static func facing(rot: int, view: int) -> int:
	return posmod(rot + view, 4)


## The nearest of eight baked headings for a direction in tile space.
static func heading(direction: Vector2, view: int) -> int:
	var turned := turn(direction, view)
	if turned.length_squared() < 0.0001:
		return 1
	return posmod(roundi(turned.angle() / (PI / 4.0)), 8)
