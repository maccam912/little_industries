extends Node2D
## A small paper token above a stalled building: what it waits for, or that it is full,
## unstaffed or out of trees. Words live in the inspector; this is a glance.

const Sim = preload("res://scripts/sim/sim.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")

const PAPER := Color("#F3E8CE")
const INK := Color("#182B2B")
const CLAY := Color("#E69A81")
const BRASS := Color("#F2BA72")

var status := -1
var item := ""
var _icon: Texture2D


func setup(new_status: int, new_item: String) -> void:
	if new_status == status and new_item == item:
		return
	status = new_status
	item = new_item
	_icon = Bank.icon(item) if item != "" else null
	queue_redraw()


func _draw() -> void:
	var ring := CLAY if status in [Sim.Status.WAIT_INPUT, Sim.Status.NO_RESOURCE] else BRASS
	draw_colored_polygon(PackedVector2Array([Vector2(-6, 10), Vector2(6, 10), Vector2(0, 21)]), INK)
	draw_circle(Vector2.ZERO, 18.5, INK, true, -1.0, true)
	draw_circle(Vector2.ZERO, 16.5, ring, true, -1.0, true)
	draw_circle(Vector2.ZERO, 13.5, PAPER, true, -1.0, true)
	if status == Sim.Status.NO_STAFF:
		draw_circle(Vector2(0, -5), 4.2, INK, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(-7, 9), Vector2(-5, 1), Vector2(5, 1), Vector2(7, 9)]), INK)
		return
	if _icon:
		var size := Vector2(22, 22) * Vector2(1.0, float(_icon.get_height()) / _icon.get_width())
		draw_texture_rect(_icon, Rect2(-size * 0.5, size), false)
	if status == Sim.Status.OUTPUT_FULL:
		draw_circle(Vector2(12, -12), 6.5, INK, true, -1.0, true)
		draw_colored_polygon(PackedVector2Array([Vector2(12, -16.5), Vector2(15.5, -10.5), Vector2(8.5, -10.5)]), BRASS)
	elif status == Sim.Status.NO_RESOURCE or status == Sim.Status.WAIT_INPUT:
		draw_circle(Vector2(12, -12), 6.5, INK, true, -1.0, true)
		draw_line(Vector2(8.5, -12), Vector2(15.5, -12), CLAY, 2.4, true)
