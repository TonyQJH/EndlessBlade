extends SceneTree

## Run on a graphics device after importing the GLBs. Reimport the resulting
## WebP before launching the game. The index is stored by ID, not price.
const Art := preload("res://src/ui/gear_art.gd")
const SIDE := Art.CELL * 3

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The thumbnail baker needs a graphics device")
		quit(1)
		return
	var preview := EBItemPreview3D.new()
	preview.size = Vector2.ONE * SIDE
	root.add_child(preview)
	preview.set_process(false)
	preview._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview._viewport.find_world_3d().environment.glow_enabled = false
	await process_frame
	var keys := PackedStringArray(EBItemCatalog.all_items().keys())
	var rows := ceili(float(keys.size()) / Art.COLUMNS)
	var atlas := Image.create_empty(Art.CELL * Art.COLUMNS, Art.CELL * rows, false, Image.FORMAT_RGBA8)
	for i in keys.size():
		var id := keys[i]
		preview.show_item(id)
		if EBItemCatalog.get_item(id).slot == EBTypes.EquipSlot.WEAPON:
			preview._turntable.rotation.y = -0.1
			preview._turntable.rotation.z = -0.40
		else:
			preview._turntable.rotation.z = 0.0
		# Allow the render thread to upload each replacement mesh.
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := preview._viewport.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		var bounds := frame.get_used_rect()
		if not bounds.has_area() or bounds.size == frame.get_size():
			push_error("%s: silhouette %s in %s, corner %s" % [id, bounds, frame.get_size(), frame.get_pixel(0, 0)])
			quit(1)
			return
		var thumb := frame.get_region(bounds)
		var scale := (Art.CELL - 6.0) / maxi(bounds.size.x, bounds.size.y)
		thumb.resize(roundi(bounds.size.x * scale), roundi(bounds.size.y * scale), Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		var cell := Vector2i(i % Art.COLUMNS, i / Art.COLUMNS) * Art.CELL
		var offset := Vector2i((Vector2.ONE * Art.CELL - Vector2(thumb.get_size())) * 0.5)
		atlas.blit_rect(thumb, Rect2i(Vector2i.ZERO, thumb.get_size()), cell + offset)
	preview.free()
	var index := Resource.new()
	index.set_meta(&"items", keys)
	var dir := ProjectSettings.globalize_path(Art.TEXTURE.get_base_dir())
	if DirAccess.make_dir_recursive_absolute(dir) != OK or atlas.save_webp(Art.TEXTURE, true, 0.93) != OK or ResourceSaver.save(index, Art.INDEX) != OK:
		push_error("Could not write armory thumbnails")
		quit(1)
		return
	print("Baked %d equipment thumbnails (%s)" % [keys.size(), atlas.get_size()])
	quit()
