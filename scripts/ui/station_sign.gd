extends Control
## Title plaque with a miniature of the valley's railway made from the world sprites.

const UI = preload("res://scripts/ui/ui.gd")
const Bank = preload("res://scripts/game/sprite_bank.gd")
const Puffs = preload("res://scripts/game/puffs.gd")

var _steam := Puffs.new()
var _steam_clock := 0.0


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(_steam)
	var title := UI.label("Little Industries", "Heading", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.set_anchors_preset(Control.PRESET_TOP_WIDE)
	title.position.y = 157
	add_child(title)
	var line := UI.label("V A L L E Y    R A I L W A Y", "Strong", 16)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.add_theme_color_override("font_color", UI.BRASS)
	line.set_anchors_preset(Control.PRESET_TOP_WIDE)
	line.position.y = 238
	add_child(line)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_steam_clock -= delta
	if _steam_clock <= 0.0:
		_steam_clock = 0.38
		var stack := Vector2(size.x * 0.5, 86)
		_steam.add(stack, Color(UI.PAPER, 0.76), 6, Vector2(-23, -66), 1.85)


func _draw() -> void:
	var center := size.x * 0.5
	for tree in [[-129, 120, 1], [-86, 101, 3], [123, 122, 0], [168, 81, 2]]:
		var h: float = tree[1]
		_miniature("spruce_%d" % tree[2], Vector2(center + tree[0], 164), h)
	_miniature("station", Vector2(center + 48, 153), 132)
	_miniature("loco", Vector2(center - 28, 173), 144)
	var plate := Rect2(2, 152, size.x - 4, 130)
	draw_style_box(UI.enamel(UI.ENAMEL_DARK, 0, UI.TIMBER), plate)
	var trim := UI.box(Color.TRANSPARENT, 5, 0, UI.BRASS, 2)
	draw_style_box(trim, plate.grow(-6))
	for x in [20, size.x - 20]:
		for y in [171, 263]:
			draw_circle(Vector2(x, y), 3.2, UI.TIMBER, true, -1, true)
			draw_circle(Vector2(x, y - 1), 2.6, UI.BRASS, true, -1, true)
	for dir in [-1, 1]:
		draw_line(Vector2(center + 98 * dir, 250), Vector2(center + 174 * dir, 250), UI.TIMBER, 2)


func _miniature(sprite: String, base: Vector2, height: float) -> void:
	var picture := Bank.atlas(sprite)
	var width := height * picture.get_width() / picture.get_height()
	draw_texture_rect(picture, Rect2(base - Vector2(width * 0.5, height), Vector2(width, height)), false)
