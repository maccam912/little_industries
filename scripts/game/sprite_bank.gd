extends RefCounted
## Loads the packed sprite atlases and sets Sprite2D nodes to named frames.

const SPRITES := "res://assets/sprites/"
const ICON_DIR := "res://assets/icons/items/"

static var _pages: Array[Texture2D] = []
static var _page_names := PackedStringArray()
static var _sprites := {}
static var _icons := {}
static var _facility_depth := {}
static var _depth_files := {}
static var _campaign_names := {}
static var _facility_meshes := {}


static func _ensure() -> void:
	if not _pages.is_empty():
		return
	for filename in ["manifest.json", "campaign_manifest.json"]:
		var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPRITES + filename))
		var first_page := _pages.size()
		for page in manifest["pages"]:
			_page_names.append(SPRITES + page)
			_pages.append(null)
		for sprite_name in manifest["sprites"]:
			var frames: Array = manifest["sprites"][sprite_name]
			for frame: Array in frames:
				frame[0] = first_page + int(frame[0])
			_sprites[sprite_name] = frames
			if filename == "campaign_manifest.json":
				_campaign_names[sprite_name] = true


static func _texture(index: int) -> Texture2D:
	if _pages[index] == null:
		_pages[index] = load(_page_names[index]) as Texture2D
	return _pages[index]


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
	sprite.texture = _texture(int(entry[0]))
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


## A load shares the eight-way heading of the cart or worker carrying it.
static func apply_load(sprite: Sprite2D, item: String, heading: int) -> void:
	var prefix := "carry_" if heading % 2 == 0 else "carry_diagonal_"
	apply(sprite, prefix + item, heading >> 1)


## Each mesh samples part of the original building at its original screen location.
## Its node sits at the ground depth of those walls, roofs or yard furnishings.
static func facility_layers(name: String, frame: int, body: Sprite2D) -> Array:
	var filename := "campaign_depth.json" if _campaign_names.has(name) else "facility_depth.json"
	if not _depth_files.has(filename):
		var depth: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(SPRITES + filename))
		_facility_depth.merge(depth)
		_depth_files[filename] = true
	if not _facility_depth.has(name):
		return []
	var key := "%s/%d" % [name, frame]
	if not _facility_meshes.has(key):
		var layers := []
		for layer: Array in _facility_depth[name][frame]:
			var depth := float(layer[0])
			var rects: Array = layer[1]
			var vertices := PackedVector2Array()
			var uv := PackedVector2Array()
			var indices := PackedInt32Array()
			for i in range(0, rects.size(), 4):
				var start := vertices.size()
				var a := Vector2(rects[i], rects[i + 1])
				var b := Vector2(rects[i + 2], rects[i + 3])
				for corner: Vector2 in [a, Vector2(b.x, a.y), b, Vector2(a.x, b.y)]:
					vertices.append((corner + body.offset) * body.scale - Vector2(0, depth))
					uv.append((body.region_rect.position + corner) / body.texture.get_size())
				indices.append_array(PackedInt32Array([start, start + 1, start + 2, start, start + 2, start + 3]))
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = vertices
			arrays[Mesh.ARRAY_TEX_UV] = uv
			arrays[Mesh.ARRAY_INDEX] = indices
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			layers.append([depth, mesh])
		_facility_meshes[key] = layers
	return _facility_meshes[key]


## A frame as a texture for interface thumbnails.
static func atlas(name: String, frame: int = 0) -> AtlasTexture:
	_ensure()
	var frames: Array = _sprites.get(name, [])
	if frames.is_empty():
		return null
	var entry: Array = frames[posmod(frame, frames.size())]
	var texture := AtlasTexture.new()
	texture.atlas = _texture(int(entry[0]))
	texture.region = Rect2(entry[1], entry[2], entry[3], entry[4])
	return texture


## The interface icon for an item.
static func icon(item: String) -> Texture2D:
	if not _icons.has(item):
		var path := ICON_DIR + item + ".png"
		_icons[item] = load(path) if ResourceLoader.exists(path) else null
	return _icons[item]
