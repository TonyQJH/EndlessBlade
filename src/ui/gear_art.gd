extends RefCounted

## A single atlas baked from our own 3D inspector. No live viewport per row.
const TEXTURE := "res://assets/ui/armory.webp"
const INDEX := "res://assets/ui/armory.tres"
const CELL := 128
const COLUMNS := 16
static var _icons: Dictionary[String, AtlasTexture] = {}

static func icon(item_id: String) -> AtlasTexture:
	if _icons.is_empty() and ResourceLoader.exists(INDEX) and ResourceLoader.exists(TEXTURE):
		var atlas := load(TEXTURE) as Texture2D
		var keys: PackedStringArray = load(INDEX).get_meta(&"items")
		for i in keys.size():
			var texture := AtlasTexture.new()
			texture.atlas = atlas
			@warning_ignore("integer_division")
			texture.region = Rect2((i % COLUMNS) * CELL, (i / COLUMNS) * CELL, CELL, CELL)
			texture.filter_clip = true
			_icons[keys[i]] = texture
	return _icons.get(item_id)

static func thumbnail(item_id: String, extent: float) -> TextureRect:
	var image := TextureRect.new()
	image.custom_minimum_size = Vector2.ONE * extent
	image.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	image.texture = icon(item_id)
	return image
