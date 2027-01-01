extends "res://tests/test_play_loop.gd"

## A continuous native capture. Only the initial profile and selected weapon
## are staged; everything after the in point goes through viewport events.
const Gallery := preload("res://tests/render_m35.gd")

func _frames(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw

func _orbit(view: Control, frames: int, amplitude: float) -> void:
	var rect := view.get_global_rect()
	var start := rect.get_center()
	var previous := start
	_touch(start, true)
	for i in range(1, frames + 1):
		var t := float(i) / frames
		var drag := InputEventScreenDrag.new()
		drag.index = 1
		drag.position = start + Vector2.RIGHT * rect.size.x * amplitude * sin(TAU * t) * sin(PI * t)
		drag.relative = drag.position - previous
		previous = drag.position
		root.push_input(drag, true)
		await _frames(1)
	_touch(previous, false)

func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("A graphics device is required to record the armory")
		quit(1)
		return
	game = Main.new()
	game.save_manager = saves
	game._settings.muted = false
	root.add_child(game)
	game.set_physics_process(false)
	Gallery.gallery_profile(game.progression)
	game.player_rig.apply_player_loadout(game.progression.equipped)
	var original := game.progression.to_dict().duplicate(true)
	var menu := game.hud.armory_menu
	game.hud.menu_toggled.emit()
	menu.preview_alternative("wpn_crusher_mace")
	await _frames(24)
	print("Inspection in: ", Engine.get_frames_drawn())
	await _frames(72)
	_tap(menu._mode_buttons.item)
	await _frames(30)
	await _orbit(menu._store_preview, 86, 0.16)
	_check(menu._store_preview.is_visible_in_tree() and not menu._store_preview._auto_spin, "Manual item orbit")
	_tap(menu._mode_buttons["try"])
	await _frames(38)
	_tap(menu._full_view)
	await _frames(26)
	await _orbit(menu._char_preview, 138, 0.28)
	_check(menu._expanded and not menu._char_preview._auto_spin, "Full-screen costume orbit")
	await _frames(25)
	_tap(menu._full_view)
	await _frames(28)
	_tap(menu._format)
	await _frames(48)
	var weapons := menu._store_lists[EBTypes.EquipSlot.WEAPON]
	_tap(weapons.buttons.wpn_crimson_cleaver)
	await _frames(75)
	_check(weapons.listed and menu._selected_store_id == "wpn_crimson_cleaver", "Select a second weapon in text view")
	_tap(menu._tab_btns.stats)
	await _frames(36)
	for key in ["health", "attack", "magic"]:
		_tap(menu._stats.plus[key])
		await _frames(21)
	_check(menu._stats.draft.health == 1 and menu._stats.confirm.visible, "Uncommitted stat preview")
	await _frames(46)
	_tap(menu._tab_btns.codex)
	await _frames(30)
	_tap(menu._codex.play)
	await _frames(38)
	_check(menu._codex.preview.move_index >= 0, "Codex is demonstrating a strike")
	await _frames(118)
	print("Inspection out: ", Engine.get_frames_drawn())
	_check(game.progression.to_dict() == original and saves.writes.is_empty() and saves.deletes.is_empty(),
		"No charges, stat allocation or saves during the tour")
	game.sfx.muted = true
	game.free()
	await process_frame
	print("Inspection: %d checks, %d failed" % [checks, failed])
	quit(1 if failed else 0)
