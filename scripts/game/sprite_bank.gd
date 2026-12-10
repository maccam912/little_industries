extends RefCounted
## Loads the packed sprite atlases and sets Sprite2D nodes to named frames.

const MANIFEST := "res://assets/sprites/manifest.json"
const ICON_DIR := "res://assets/icons/items/"

static var _pages: Array[Texture2D] = []
static var _sprites := {}
static var _icons := {}


static func _ensure() -> void:
	if not _pages.is_empty():
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	if not parsed is Dictionary:
		push_error("The sprite manifest is missing. Run tools/pack_sprites.py.")
		return
	for page in parsed["pages"]:
		_pages.append(load("res://assets/sprites/" + page) as Texture2D)
	_sprites = parsed["sprites"]


static func has(name: String) -> bool:
	_ensure()
	return _sprites.has(name)


static func frame_count(name: String) -> int:
	_ensure()
	return _sprites[name].size() if _sprites.has(name) else 0


## Point `sprite` at a frame. The node's origin becomes the object's ground point.
static func apply(sprite: Sprite2D, name: String, frame: int = 0) -> void:
	_ensure()
	var frames: Array = _sprites.get(name, [])
	if frames.is_empty():
		sprite.texture = null
		return
	var entry: Array = frames[posmod(frame, frames.size())]
	sprite.texture = _pages[int(entry[0])]
	sprite.centered = false
	sprite.region_enabled = true
	sprite.region_rect = Rect2(entry[1], entry[2], entry[3], entry[4])
	var scale := 0.5 / float(entry[7])
	sprite.scale = Vector2(scale, scale)
	sprite.offset = -Vector2(entry[5], entry[6])


static func make(name: String, frame: int = 0) -> Sprite2D:
	var sprite := Sprite2D.new()
	apply(sprite, name, frame)
	return sprite


## A frame as a texture for interface thumbnails.
static func atlas(name: String, frame: int = 0) -> AtlasTexture:
	_ensure()
	var frames: Array = _sprites.get(name, [])
	if frames.is_empty():
		return null
	var entry: Array = frames[posmod(frame, frames.size())]
	var texture := AtlasTexture.new()
	texture.atlas = _pages[int(entry[0])]
	texture.region = Rect2(entry[1], entry[2], entry[3], entry[4])
	return texture


## The interface icon for an item.
static func icon(item: String) -> Texture2D:
	if not _icons.has(item):
		var path := ICON_DIR + item + ".png"
		_icons[item] = load(path) if ResourceLoader.exists(path) else null
	return _icons[item]
