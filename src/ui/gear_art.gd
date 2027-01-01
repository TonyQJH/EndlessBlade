extends RefCounted

## Atlases baked from the 3D inspectors. No live viewport per row.
const TEXTURE := "res://assets/ui/armory.webp"
const INDEX := "res://assets/ui/armory.tres"
const PORTRAITS := "res://assets/ui/opponents.webp"
const PORTRAIT_INDEX := "res://assets/ui/opponents.tres"
const PORTRAIT_COLUMNS := 7
const CELL := 128
const COLUMNS := 16
static var _icons: Dictionary[String, AtlasTexture] = {}
static var _portraits: Dictionary[String, AtlasTexture] = {}

static func _load_sheet(cache: Dictionary, path: String, index: String, columns: int) -> void:
	if not ResourceLoader.exists(index) or not ResourceLoader.exists(path):
		return
	var atlas := load(path) as Texture2D
	var keys: PackedStringArray = load(index).get_meta(&"items")
	for i in keys.size():
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		@warning_ignore("integer_division")
		texture.region = Rect2((i % columns) * CELL, (i / columns) * CELL, CELL, CELL)
		texture.filter_clip = true
		cache[keys[i]] = texture

static func icon(item_id: String) -> AtlasTexture:
	if _icons.is_empty():
		_load_sheet(_icons, TEXTURE, INDEX, COLUMNS)
	return _icons.get(item_id)

static func portrait_icon(enemy_id: String) -> AtlasTexture:
	if _portraits.is_empty():
		_load_sheet(_portraits, PORTRAITS, PORTRAIT_INDEX, PORTRAIT_COLUMNS)
	return _portraits.get(enemy_id)

static func portrait(enemy_id: String, extent: float) -> TextureRect:
	return _image(portrait_icon(enemy_id), extent)

static func thumbnail(item_id: String, extent: float) -> TextureRect:
	return _image(icon(item_id), extent)

static func _image(texture: Texture2D, extent: float) -> TextureRect:
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2.ONE * extent
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = texture
	return image
