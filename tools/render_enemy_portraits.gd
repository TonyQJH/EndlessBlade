extends SceneTree

## Run with a graphics device after importing the character and helmet GLBs.
## One head-and-shoulders crop per profile; the roster never renders 35 rigs.
const Art := preload("res://src/ui/gear_art.gd")
const Preview := preload("res://src/ui/enemy_preview_3d.gd")

func _initialize() -> void:
	_bake.call_deferred()

func _bake() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("The portrait baker needs a graphics device")
		quit(1)
		return
	var preview := Preview.new()
	preview.size = Vector2.ONE * Art.CELL * 4
	root.add_child(preview)
	preview.set_process(false)
	preview._viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	preview._viewport.find_world_3d().environment.glow_enabled = false
	await process_frame
	var keys := PackedStringArray(EBEnemyCatalog.all_standard_enemy_ids() + EBEnemyCatalog.all_boss_ids())
	var rows := ceili(float(keys.size()) / Art.PORTRAIT_COLUMNS)
	var atlas := Image.create_empty(Art.PORTRAIT_COLUMNS * Art.CELL, rows * Art.CELL, false, Image.FORMAT_RGBA8)
	for i in keys.size():
		var id := keys[i]
		preview.show_enemy(EBEnemyCatalog.build_enemy(id))
		var rig := preview._rig
		rig.socket_weapon_r.hide()
		rig.socket_shield_l.hide()
		preview._turntable.rotation.y = 0.38
		var head := rig.to_global(rig._bone_local_xform("Head").origin)
		var style := EBAssetRegistry.enemy_visual_profile(id, rig.archetype)
		var trim := style.has("crest") or style.has("helmet")
		var aim := head + Vector3.UP * rig.rig_height * (0.05 if trim else 0.025)
		var span: float = {"brute": 0.65, "wraith": 0.53}.get(rig._model_key, 0.46 if trim else 0.40)
		preview._cam.size = rig.rig_height * span
		preview._cam.look_at_from_position(aim + Vector3(0, 0.18, 4.0), aim)
		await process_frame
		await RenderingServer.frame_post_draw
		var frame := preview._viewport.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		if not frame.get_used_rect().has_area():
			push_error("Empty portrait: " + id)
			quit(1)
			return
		frame.resize(Art.CELL, Art.CELL, Image.INTERPOLATE_LANCZOS)
		@warning_ignore("integer_division")
		var cell := Vector2i(i % Art.PORTRAIT_COLUMNS, i / Art.PORTRAIT_COLUMNS) * Art.CELL
		atlas.blit_rect(frame, Rect2i(Vector2i.ZERO, frame.get_size()), cell)
	preview.free()
	var index := Resource.new()
	index.set_meta(&"items", keys)
	if atlas.save_webp(Art.PORTRAITS, true, 0.94) != OK or ResourceSaver.save(index, Art.PORTRAIT_INDEX) != OK:
		push_error("Could not write opponent portraits")
		quit(1)
		return
	print("Baked %d opponent portraits (%s)" % [keys.size(), atlas.get_size()])
	quit()
